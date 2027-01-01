#!/usr/bin/env python3
"""mjsunit.py - run V8's own tests of scripts, test/mjsunit, with our d8 (tests/d8.pas):
    tools/mjsunit.py [--shell PATH] [--jobs N] [--timeout SECONDS] [--results FILE] [--verbose] [NAME...]
    tools/mjsunit.py --reference FILE [--jobs N] [NAME...]
NAME is the beginning of names as in es6/ or array-. --reference runs V8's d8 instead, without its compilers, and keeps
in FILE which tests pass there: only those count, so that --results needs that file to be there already.
--results FILE is that file. Tests of WebAssembly, of other threads and of machine code are left out.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import argparse
import collections
import concurrent.futures
import json
import os
import re
import subprocess
import sys

import v8_shell

# a test says at its top how it wants to be run
FLAGS = re.compile(r'^\s*//\s*Flags:(.*)$', re.M)
FILES = re.compile(r'^\s*//\s*Files:(.*)$', re.M)
ENVIRONMENT = re.compile(r'^\s*//\s*Environment Variables:(.*)$', re.M)
NO_HARNESS = re.compile(r'^// NO HARNESS$', re.M)
# what our shell does not have at all
LEFT_OUT = re.compile(r'\bWebAssembly\b|\bnew Worker\b|\bWasm\w*Builder\b')
FOLDERS_LEFT_OUT = ('wasm/', 'tools/', 'bugs/', 'asm/', 'sandbox/')
# V8 without its compilers, as BLAISE has none either
REFERENCE = ['--flag-processing-mode=ignore-contradictions', '--jitless', '--no-wasm-jitless']


class Test:
    def __init__(self, root, name):
        self.name = name
        self.path = os.path.join(root, 'test/mjsunit', name)
        with open(self.path, encoding='utf-8', errors='replace') as f:
            source = f.read()
        self.flags = ' '.join(FLAGS.findall(source)).split()
        self.files = ' '.join(FILES.findall(source)).split()
        # written as NAME=value
        self.environment = dict(v.split('=', 1) for v in ' '.join(ENVIRONMENT.findall(source)).split())
        # nearly all need the functions that compare, which are in this file
        self.harness = [] if NO_HARNESS.search(source) else ['test/mjsunit/mjsunit.js']
        self.is_left_out = bool(LEFT_OUT.search(source)) or name.startswith(FOLDERS_LEFT_OUT)
        self.is_module = name.endswith('.mjs') or '--module' in self.flags


def run(shell, more_flags, root, test, timeout):
    files = test.harness + test.files + [test.path]
    command = [shell, '--test', *test.flags, *more_flags, *files]
    # before the name of the test, which stands last
    if test.is_module and '--module' not in command:
        command.insert(-1, '--module')
    try:
        done = subprocess.run(command, cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout,
                              env={**os.environ, **test.environment})
    except subprocess.TimeoutExpired:
        return 'timeout', ''
    text = done.stdout.decode('utf-8', 'replace')
    if done.returncode == 0:
        return 'pass', text
    # a program that was stopped by a signal has crashed; a test that fails ends with a small number
    return ('crash' if done.returncode < 0 or done.returncode > 128 else 'fail'), text


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--root', default=os.environ.get('BLAISE_V8'), help='the source of V8, or BLAISE_V8')
    p.add_argument('--shell')
    p.add_argument('--jobs', type=int, default=os.cpu_count())
    p.add_argument('--timeout', type=float, default=60)
    p.add_argument('--reference')
    p.add_argument('--results')
    p.add_argument('--verbose', action='store_true')
    p.add_argument('names', nargs='*')
    a = p.parse_args()
    top = os.path.join(a.root, 'test/mjsunit')
    # all scripts in there but the tools for the tests themselves
    names = sorted(os.path.relpath(os.path.join(d, f), top) for d, _, files in os.walk(top) for f in files
                   if f.endswith(('.js', '.mjs')) and not f.startswith('mjsunit'))
    if a.names:
        names = [n for n in names if n.startswith(tuple(a.names))]
    tests = [t for t in (Test(a.root, n) for n in names) if not t.is_left_out]
    # what V8 itself gave for each test
    known = {}
    if a.results or a.reference and os.path.exists(a.reference):
        with open(a.results or a.reference) as f:
            known = json.load(f)
    # goes on where the last run ended
    if a.reference:
        tests = [t for t in tests if t.name not in known]
        shell, flags = v8_shell.shell(), REFERENCE
    else:
        shell, flags = os.path.abspath(a.shell), []
        if known:
            # what V8 does not pass here says nothing about us
            tests = [t for t in tests if known.get(t.name) == 'pass']
    counts, failed = collections.Counter(), []
    with concurrent.futures.ThreadPoolExecutor(a.jobs) as pool:
        for test, (result, text) in zip(tests, pool.map(lambda t: run(shell, flags, a.root, t, a.timeout), tests)):
            counts[result] += 1
            # kept every 200 tests, as this takes long
            if a.reference:
                known[test.name] = result
                if sum(counts.values()) % 200 == 0:
                    with open(a.reference, 'w') as f:
                        json.dump(known, f, indent=0, sort_keys=True)
            elif result != 'pass':
                failed.append(test.name)
                # the first line mostly says what is wrong
                lines = [line for line in text.split('\n') if line.strip()]
                print('%s %s: %s' % (result, test.name, text if a.verbose else ' | '.join(lines[:1])[:200]), flush=True)
    if a.reference:
        with open(a.reference, 'w') as f:
            json.dump(known, f, indent=0, sort_keys=True)
    print(', '.join('%d %s' % (n, what) for what, n in sorted(counts.items())) or 'nothing to run')
    sys.exit(1 if failed else 0)


main()
