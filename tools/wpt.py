#!/usr/bin/env python3
"""Runs web platform tests in the program of tests/wpt.pas and compares what they find with the real Chromium.

    tools/wpt.py PROGRAM WPT_FOLDER REFERENCE.json [--out FILE] [--jobs N] [--missing] [PREFIX ...]

REFERENCE.json is what wptrunner writes with --log-wptreport. For every test file the share counts of the subtests that
Chromium passes and that pass here; the result is the average over the files, so that a file with thousands of subtests
counts as much as one with a single one. PREFIX limits it to tests whose addresses begin so. --missing lists what does
not pass.

Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import argparse
import collections
import concurrent.futures
import json
import os
import pathlib
import subprocess

TOP = pathlib.Path(__file__).resolve().parent.parent

NAMES = {0: "PASS", 1: "FAIL", 2: "TIMEOUT", 3: "NOTRUN", 4: "PRECONDITION_FAILED"}


def wanted(reference, prefixes):
    """What Chromium passes: {address: set of subtests}. A test without a harness has the subtest ''."""
    tests = {}
    for result in json.load(open(reference, encoding="utf-8"))["results"]:
        address = result["test"]
        if prefixes and not any(address.startswith(prefix) for prefix in prefixes):
            continue
        passes = {s["name"] for s in result["subtests"] if s["status"] == "PASS"}
        if passes and result["status"] in ("OK", "TIMEOUT", "ERROR"):
            tests[address] = passes
    return tests


def environment():
    """with the fonts that Chromium's own tests use, if tools/reference.py has fetched them"""
    fonts = sorted((TOP / "build").glob("fonts-*"))
    driver = {"BLAISE_WPT_DRIVER": str(TOP / "tests" / "wpt_driver.js"),
              "BLAISE_WPT_HANDLERS": str(TOP / "tools" / "wpt_handlers.py")}
    if not fonts:
        return {**os.environ, **driver}
    return {**os.environ, **driver, "BLAISE_FONTS": str(fonts[0]), "BLAISE_FONT_LIST": str(TOP / "tests" / "fonts.txt")}


def run(program, folder, address, timeout):
    # what has .https in its name wants a safe address
    origin = "https://web-platform.test:8443" if ".https." in address else "http://web-platform.test:8000"
    try:
        done = subprocess.run([program, folder, origin + address], capture_output=True,
                              timeout=timeout, env=environment())
    except subprocess.TimeoutExpired:
        return {"state": "slow", "subtests": {}}
    lines = done.stdout.decode("utf-8", "replace").rstrip("\n").split("\n")
    try:
        found = json.loads(lines[-1])
    except (ValueError, IndexError):
        error = done.stderr.decode("utf-8", "replace").strip().splitlines()
        return {"state": "crash", "message": " | ".join(error[:6]), "subtests": {}}
    state = {0: "ok", 1: "error", 2: "timeout", 3: "precondition", -1: "no result"}[found["status"]]
    return {"state": state, "message": found["message"],
            # several may have the same name
            "count": len(found["subtests"]),
            "subtests": {name: [NAMES[status], message] for name, status, message in found["subtests"]}}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("program")
    parser.add_argument("folder")
    parser.add_argument("reference")
    parser.add_argument("prefixes", nargs="*")
    parser.add_argument("--out")
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--timeout", type=float, default=20)
    parser.add_argument("--missing", action="store_true")
    options = parser.parse_args()
    tests = wanted(options.reference, options.prefixes)
    with concurrent.futures.ThreadPoolExecutor(options.jobs) as pool:
        found = dict(zip(tests, pool.map(
            lambda address: run(options.program, options.folder, address, options.timeout), tests)))
    share = subtests = passed = 0
    states = collections.Counter()
    folders = collections.defaultdict(list)
    for address, names in tests.items():
        result = found[address]
        good = sum(result["subtests"].get(name, [""])[0] == "PASS" for name in names)
        result["share"] = good / len(names)
        share += result["share"]
        subtests += len(names)
        passed += good
        states[result["state"]] += 1
        folders["/".join(address.split("/")[1:3])].append(result["share"])
        if options.missing and good < len(names):
            print(f"{address}: {good} of {len(names)}, {result['state']} {result.get('message') or ''}"[:300])
            for name in sorted(names):
                status = result["subtests"].get(name)
                if status is None or status[0] != "PASS":
                    print("    " + f"{name[:100]!r}: {status[0] + ' ' + str(status[1]) if status else 'not there'}"[:260])
    for folder, shares in sorted(folders.items()):
        print(f"{100 * sum(shares) / len(shares):6.1f} % of {len(shares):4} files in {folder}")
    print(f"{100 * share / max(1, len(tests)):.2f} % of {len(tests)} files; {passed} of {subtests} subtests; "
          + ", ".join(f"{count} {state}" for state, count in states.most_common()))
    if options.out:
        with open(options.out, "w", encoding="utf-8") as out:
            json.dump(found, out, indent=0)


if __name__ == "__main__":
    main()
