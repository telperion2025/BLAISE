#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""Runs Speedometer 3.1, the measure that the makers of browsers agree on, in a browser.

  tools/speedometer.py [--iterations N] [--suites NAME,NAME] [--out FILE] [--wait SECONDS] BROWSER [ARGUMENT ...]

BROWSER is a program that takes an address as its last argument, for instance build/linux-x86_64/blaise. It needs a
display. The files of Speedometer come from its makers, at the revision that this Chromium names in its DEPS file, and
stay in upstream/. They are not changed: a server of our own hands them out, and puts a few lines at the end of the
script that shows the results, so that they are sent here as well.

What it prints is a line for each suite, in milliseconds (less is better), and the score (more is better).
"""
import argparse, functools, http.server, io, json, os, re, subprocess, sys, tarfile, threading, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REVISION = re.search(r"^SPEEDOMETER=(\w+)", open(os.path.join(ROOT, "versions.sh")).read(), re.M)[1]
FILES = os.path.join(ROOT, "upstream", "speedometer-" + REVISION[:12])

# What is put behind resources/main.mjs. The class with the results tells the page through these three methods
REPORT = """
{
    const tell = (what, data) => fetch("/blaise-report", {method: "POST", body: JSON.stringify({what, data})});
    const kind = Object.getPrototypeOf(window.benchmarkClient);
    const wrap = (name, then) => {
        const old = kind[name];
        kind[name] = function(...given) { const r = old.apply(this, given); then.apply(this, given); return r; };
    };
    wrap("didRunSuites", (values) => tell("iteration", values));
    wrap("didFinishLastIteration", (metrics) => tell("end", {
        score: metrics.Score.mean, spread: metrics.Score.percentDelta }));
    wrap("handleError", (error) => tell("error", String(error) + "\\n" + (error && error.stack)));
    window.addEventListener("error", (e) => tell("error", String(e.message)));
}
"""


def fetch():
    """The files of Speedometer, unpacked once"""
    if os.path.isdir(FILES):
        return
    url = "https://codeload.github.com/WebKit/Speedometer/tar.gz/" + REVISION
    data = urllib.request.urlopen(url).read()
    new = FILES + ".new"
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        archive.extractall(new, filter="data")
    # all of it is in one folder there
    os.rename(os.path.join(new, os.listdir(new)[0]), FILES)
    os.rmdir(new)


class Handler(http.server.SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    reports = None  # what the page has told, and something to wait for it with

    def log_message(self, *_):
        pass

    def do_GET(self):
        if self.path.split("?")[0] != "/resources/main.mjs":
            return super().do_GET()
        body = open(os.path.join(FILES, "resources", "main.mjs"), "rb").read() + REPORT.encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/javascript")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        told = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.send_response(204)
        self.end_headers()
        with self.reports["new"]:
            self.reports["list"].append(told)
            self.reports["new"].notify()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--iterations", type=int, default=3)
    parser.add_argument("--suites", default="", help="only these, with commas between them")
    parser.add_argument("--out", help="write everything that was measured there, as JSON")
    parser.add_argument("--wait", type=float, default=600, help="give up when nothing has been told for so many seconds")
    parser.add_argument("browser", nargs=argparse.REMAINDER)
    given = parser.parse_args()
    fetch()
    Handler.reports = {"list": [], "new": threading.Condition()}
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Handler, directory=FILES))
    # a browser that is closed at the end leaves connections behind, which would be reported among the results
    server.handle_error = lambda *_: None
    threading.Thread(target=server.serve_forever, daemon=True).start()
    address = "http://127.0.0.1:%d/?startAutomatically&iterationCount=%d" % (server.server_port, given.iterations)
    if given.suites:
        address += "&suites=" + given.suites
    browser = subprocess.Popen(given.browser + [address], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    iterations, end, seen = [], None, 0
    try:
        until = time.time() + given.wait
        while end is None:
            with Handler.reports["new"]:
                if len(Handler.reports["list"]) == seen:
                    Handler.reports["new"].wait(1)
                new = Handler.reports["list"][seen:]
            for report in new:
                seen += 1
                until = time.time() + given.wait
                if report["what"] == "iteration":
                    iterations.append(report["data"])
                    print("round %d: %.0f ms" % (len(iterations), report["data"]["total"]), file=sys.stderr, flush=True)
                elif report["what"] == "error":
                    print("error:", report["data"], file=sys.stderr, flush=True)
                else:
                    end = report["data"]
            if browser.poll() is not None:
                sys.exit("the browser ended with %d" % browser.returncode)
            if time.time() > until:
                sys.exit("nothing was heard for %d seconds" % given.wait)
    finally:
        browser.terminate()
        browser.wait()
    if given.out:
        json.dump({"iterations": iterations, "end": end}, open(given.out, "w"), indent=1)
    for name in iterations[0]["tests"]:
        times = sorted(i["tests"][name]["total"] for i in iterations)
        print("%-45s %9.1f" % (name, times[len(times) // 2]))
    print("%-45s %9.3f" % ("score", end["score"]))


main()
