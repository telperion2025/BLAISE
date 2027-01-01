#!/usr/bin/env python3
"""test262.py - run Test262, the tests of the JavaScript standard, with our d8 (tests/d8.pas), as V8 itself runs them:
    tools/test262.py --tests PATH [--shell PATH] [--results FILE] [--jobs N] [--timeout SECONDS] [--verbose] [NAME...]
    tools/test262.py --tests PATH --shell PATH --reference FILE [NAME...]
--tests is a copy of https://github.com/tc39/test262 of the revision in versions.sh. NAME is the beginning of names as in
built-ins/Array/. Most tests run twice, the second time as strict code: then "strict " is before their names.
--reference runs V8's d8 instead, without its compilers and with the features that are on in Chromium, and keeps in FILE
what passes there. Only those count after that, with --results FILE.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import argparse
import collections
import concurrent.futures
import json
import os
import re
import subprocess
import sys

# over each test stands what it needs and how it ends
RECORD = re.compile(r'/\*---(.*?)---\*/', re.S)
# the name of the error, in what the shell prints
THROWN = re.compile(r'^(?:\S*:\d+: |Uncaught )?(\w+)(?::|$)', re.M)


def field(record, name):
    """a list from what is written over a test, as [a, b] or below each other"""
    m = re.search(r'^%s:[ \t]*\[(.*?)\]' % name, record, re.M | re.S)
    if m:
        return [x.strip() for x in m[1].split(',') if x.strip()]
    m = re.search(r'^%s:[ \t]*\n((?:[ \t]*-.*\n?)+)' % name, record, re.M)
    return [x.strip().lstrip('-').strip() for x in m[1].strip().split('\n')] if m else []


class Test:
    def __init__(self, name, path, v8, harness):
        self.name = name
        # the ends of lines matter in some tests, so nothing changes them here
        with open(path, encoding='utf-8', errors='replace', newline='') as f:
            m = RECORD.search(f.read())
        record = re.sub(r'\r\n?', '\n', m[1]) if m else ''
        flags, includes, features = (field(record, x) for x in ('flags', 'includes', 'features'))
        negative = re.search(r'^negative:\s*\n((?:[ \t]+.*\n?)+)', record, re.M)
        # a test that must end with this error
        self.throws = re.search(r'type:\s*(\w+)', negative[1])[1] if negative else None
        self.is_async = 'async' in flags
        v8 += '/test/test262/'
        self.command = ['--ignore-unhandled-promises', '--no-arguments']
        if self.throws:
            self.command.append('--throws')
        # these use functions that only the shell has
        if 'IsHTMLDDA' in features or 'detachArrayBuffer.js' in includes:
            self.command.append('--allow-natives-syntax')
        if 'host-gc-required' in features:
            self.command.append('--expose-gc-as=v8GC')
        if 'CanBlockIsFalse' in flags:
            self.command.append('--no-can-block')
        # all but raw ones need the functions that compare
        if 'raw' not in flags:
            self.command += [harness + 'sta.js', harness + 'assert.js', v8 + 'harness-adapt.js']
        if name.startswith('built-ins/Atomics/'):
            self.command.append(v8 + 'harness-agent.js')
        if 'IsHTMLDDA' in features:
            self.command.append(v8 + 'harness-ishtmldda.js')
        # such a test ends only when it says so itself
        if self.is_async:
            self.command.append(v8 + 'harness-done.js')
        self.command += [(v8 if x == 'detachArrayBuffer.js' else harness) + x for x in includes]
        if 'module' in flags:
            self.command.append('--module')
        self.command.append(path)
        # what is a module or says so itself runs only once
        self.runs_sloppy = 'onlyStrict' not in flags
        self.runs_strict = not {'noStrict', 'module', 'raw'} & set(flags)


def run(shell, more_flags, test, is_strict, timeout):
    command = [shell, *more_flags, *(['--use-strict'] if is_strict else []), *test.command]
    try:
        done = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 'timeout', ''
    text = done.stdout.decode('utf-8', 'replace')
    # stopped by a signal
    if done.returncode < 0 or done.returncode > 128:
        return 'crash', text
    if done.returncode != 0:
        return 'fail', text
    if test.throws:
        # the right error, not just any
        return 'pass' if test.throws in THROWN.findall(text) else 'fail', text
    # it must have said that it is done, and not that it failed
    if test.is_async and ('Test262:AsyncTestComplete' not in text or 'Test262:AsyncTestFailure' in text):
        return 'fail', text
    return 'pass', text


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--root', default=os.environ.get('BLAISE_V8'), help='the source of V8, or BLAISE_V8')
    p.add_argument('--tests', required=True)
    p.add_argument('--shell', required=True)
    p.add_argument('--jobs', type=int, default=os.cpu_count())
    p.add_argument('--timeout', type=float, default=60)
    p.add_argument('--reference')
    p.add_argument('--results')
    p.add_argument('--verbose', action='store_true')
    p.add_argument('names', nargs='*')
    a = p.parse_args()
    top = os.path.abspath(a.tests) + '/test/'
    # a file with _FIXTURE in its name is only used by others
    names = sorted(os.path.relpath(os.path.join(d, f), top) for d, _, files in os.walk(top) for f in files
                   if f.endswith('.js') and '_FIXTURE' not in f)
    if a.names:
        names = [n for n in names if n.startswith(tuple(a.names))]
    known = {}
    if a.results or a.reference and os.path.exists(a.reference):
        with open(a.results or a.reference) as f:
            known = json.load(f)
    # what V8 does not pass itself says nothing about us
    if a.results:
        names = [n for n in names if known.get(n) == 'pass' or known.get('strict ' + n) == 'pass']
    runs = []
    for name in names:
        test = Test(name, top + name, os.path.abspath(a.root), os.path.abspath(a.tests) + '/harness/')
        # True counts as 1, so each is there once or not at all
        runs += [(name, test, False)] * test.runs_sloppy + [('strict ' + name, test, True)] * test.runs_strict
    if a.results:
        runs = [r for r in runs if known.get(r[0]) == 'pass']
    shell = os.path.abspath(a.shell)
    # V8 without its compilers, as BLAISE has none either
    flags = ['--jitless', '--no-wasm-jitless'] if a.reference else []
    counts, failed = collections.Counter(), False
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        results = pool.map(lambda r: run(shell, flags, r[1], r[2], a.timeout), runs)
        for (name, _, _), (result, text) in zip(runs, results):
            counts[result] += 1
            if a.reference:
                known[name] = result
            elif result != 'pass':
                failed = True
                # the first line mostly says what is wrong
                lines = [line for line in text.split('\n') if line.strip()]
                print('%s %s: %s' % (result, name, text if a.verbose else ' | '.join(lines[:1])[:200]), flush=True)
    if a.reference:
        with open(a.reference, 'w') as f:
            json.dump(known, f, indent=0, sort_keys=True)
    print(', '.join('%d %s' % (n, what) for what, n in sorted(counts.items())) or 'nothing to run')
    sys.exit(1 if failed else 0)


main()
