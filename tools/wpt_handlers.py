#!/usr/bin/env python3
"""Answers for tests/wpt.pas what the web platform tests need a program for: handlers in *.py, *.asis files, and ?pipe=.

wpt_handlers.py FOLDER: FOLDER is a copy of web-platform-tests, whose own server code does the work. One request per line
comes in and one answer per line goes out, with tabs between the fields, those with * in base64: method, address*,
lines with headers*, body*; and status (0 if there is no answer), the milliseconds that a handler wanted to sleep, which
it does not do here, text of the status*, lines with headers*, body*.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""
import base64
import io
import os
import sys
import threading
import time
from http.client import HTTPMessage, parse_headers
from urllib.parse import urlsplit

ROOT = os.path.abspath(sys.argv[1])
sys.dont_write_bytecode = True
sys.path[:0] = [ROOT, os.path.join(ROOT, "tools")]
answers = os.fdopen(os.dup(1), "w")
os.dup2(2, 1)  # whatever handlers print is not an answer

import localpaths  # noqa: E402, F401
from wptserve import handlers, request as wpt_request, response as wpt_response  # noqa: E402
from wptserve.config import ConfigBuilder  # noqa: E402
from wptserve.utils import HTTPException  # noqa: E402

slept = [0.0]


def sleep(seconds):
    slept[0] += max(0.0, float(seconds))


time.sleep = sleep


class Stash:
    """As wptserve.stash.Stash, in this process alone."""
    data = {}
    lock = threading.RLock()

    def __init__(self, default_path):
        self.default_path = default_path

    def key(self, key, path):
        key = key.decode("latin-1") if isinstance(key, bytes) else str(key)
        path = path if path is not None else self.default_path
        path = path.decode("latin-1") if isinstance(path, bytes) else path
        return key, path

    def put(self, key, value, path=None):
        if value is None:
            raise ValueError("None is not a value")
        place = self.key(key, path)
        if place in self.data:
            raise RuntimeError("Tried to overwrite an existing stash value")
        self.data[place] = value

    def take(self, key, path=None):
        return self.data.pop(self.key(key, path), None)


class Router:
    doc_root = ROOT


class Server:
    router = Router()


class Handler:
    """What wptserve takes from the request handler of http.server."""
    protocol_version = "HTTP/1.1"
    client_address = ("127.0.0.1", 50000)

    def __init__(self, asked):
        method, address, headers, body = asked
        url = urlsplit(address)
        self.server = Server()
        self.server.scheme = url.scheme
        self.server.server_address = (url.hostname, url.port or {"http": 80, "https": 443}.get(url.scheme, 80))
        self.command = method
        self.path = url.path + ("?" + url.query if url.query else "")
        lines = [f"Host: {url.netloc}"] + [line for line in headers.split("\n") if line]
        if body or self.command in ("POST", "PUT"):
            lines.append(f"Content-Length: {len(body)}")
        self.headers = parse_headers(io.BytesIO(("\r\n".join(lines) + "\r\n\r\n").encode("latin-1")), HTTPMessage)
        self.raw_requestline = f"{self.command} {self.path} HTTP/1.1".encode("latin-1", "replace")
        self.rfile = io.BytesIO(body)
        self.wfile = io.BytesIO()
        self.request = self.connection = None
        self.close_connection = False

    def finish(self):
        pass

    def version_string(self):
        return "BaseHTTP/0.6"

    def date_time_string(self):
        return "Sun, 27 Dec 2026 12:00:00 GMT"


def make_config():
    with ConfigBuilder(None, browser_host="web-platform.test",
                       alternate_hosts={"alt": "not-web-platform.test"},
                       subdomains={"www", "www1", "www2", "天気の良い日", "élève"},
                       not_subdomains={"nonexistent"},
                       ports={"http": [8000, 8001], "https": [8443, 8444], "ws": [8888], "wss": [8889], "h2": [9000]},
                       doc_root=ROOT, ssl={"type": "none"}, check_subdomains=False) as config:
        return config


CONFIG = make_config()


def answer(asked):
    slept[0] = 0.0
    handler = Handler(asked)
    request = wpt_request.Request(handler)
    request.server._stash = Stash(request.url_parts.path)
    request.server.config = CONFIG
    response = wpt_response.Response(handler, request)
    path = request.url_parts.path
    try:
        try:
            if path.endswith(".py"):
                handlers.PythonScriptHandler(ROOT)(request, response)
            elif path.endswith(".asis"):
                handlers.AsIsHandler(ROOT)(request, response)
            else:
                handlers.FileHandler(ROOT)(request, response)
        except HTTPException as e:
            response.set_error(e.code, e)
        if not response.writer.content_written:
            response.write()
    except Exception as e:  # noqa: BLE001 - a handler that fails is an answer too
        print(f"{asked[1]}: {type(e).__name__}: {e}", file=sys.stderr)
        handler.wfile = io.BytesIO(b"HTTP/1.1 500 Internal Server Error\r\nContent-Type: text/plain\r\n\r\n")
    raw = handler.wfile.getvalue()
    if not raw:
        return 0, "", "", b""
    head, _, body = raw.partition(b"\r\n\r\n")
    if b"\r\n" not in head and b"\n\n" in raw:
        head, _, body = raw.partition(b"\n\n")
    lines = head.decode("latin-1").replace("\r\n", "\n").split("\n")
    first = lines[0].split(" ", 2)
    if len(first) < 2 or not first[1].isdigit():
        return 0, "", "", b""
    headers = [[part.strip() for part in line.split(":", 1)] for line in lines[1:] if ":" in line]
    if any(name.lower() == "transfer-encoding" and value.lower() == "chunked" for name, value in headers):
        whole, rest = b"", body
        while rest:
            size, _, rest = rest.partition(b"\r\n")
            try:
                count = int(size.split(b";")[0], 16)
            except ValueError:
                return 0, "", "", b""
            whole += rest[:count]
            rest = rest[count + 2:]
            if count == 0:
                break
        body = whole
    return int(first[1]), first[2] if len(first) > 2 else "", "\n".join(": ".join(pair) for pair in headers), body


def encoded(data):
    return base64.b64encode(data if isinstance(data, bytes) else data.encode("latin-1", "replace")).decode("ascii")


for line in sys.stdin:
    method, address, headers, body = line.rstrip("\n").split("\t")
    status, text, headers, body = answer((method, base64.b64decode(address).decode("latin-1"),
                                          base64.b64decode(headers).decode("latin-1"), base64.b64decode(body)))
    print(status, round(slept[0] * 1000), encoded(text), encoded(headers), encoded(body), sep="\t", file=answers,
          flush=True)
