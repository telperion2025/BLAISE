#!/usr/bin/env python3
"""Runs the servers that the web platform tests for WebSockets need, until it is stopped: ports 8888 and, with TLS, 8889.

    tools/wpt_sockets.py WPT_FOLDER

All other answers come without a network from tests/wpt.pas and tools/wpt_handlers.py. The names of the hosts have to
lead to this computer: "python3 wpt make-hosts-file" in the folder of the tests writes the lines for /etc/hosts.

Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import pathlib
import sys
import threading


def main():
    root = pathlib.Path(sys.argv[1]).resolve()
    tools = root / "tools"
    others = tools / "third_party"
    sys.path[:0] = [str(others / name) for name in ("pywebsocket3", "six", "h2/src", "hpack/src", "hyperframe/src")]
    sys.path[:0] = [str(tools / "wptserve"), str(tools), str(root)]
    from pywebsocket3 import standalone
    from wptserve import stash

    certificates = tools / "certs"
    safe = ["--tls", "--private-key", str(certificates / "web-platform.test.key"),
            "--certificate", str(certificates / "web-platform.test.pem")]
    # some handlers keep something from one connection to the next
    with stash.StashServer(None, authkey=b"tests"):
        threads = []
        for port, more in ((8888, []), (8889, safe)):
            options, _ = standalone._parse_args_and_config(
                ["-p", str(port), "-d", str(root), "-w", str(root / "websockets" / "handlers")] + more)
            options.cgi_directories = []
            options.is_executable_method = None
            server = standalone.WebSocketServer(options)
            threads.append(threading.Thread(target=server.serve_forever))
            threads[-1].start()
        print("ready", flush=True)
        for thread in threads:
            thread.join()


if __name__ == "__main__":
    main()
