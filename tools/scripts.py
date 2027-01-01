#!/usr/bin/env python3
"""scripts.py - make tests/scripts_data.inc: the scripts in tests/js, and what V8's d8 prints for them:
    tools/scripts.py [--check]
With --check it only says whether they are still the same. Scripts there may use what the language has, and print. The
time zone is New York's.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import os
import subprocess

import generate
import v8_shell

FOLDER = generate.ROOT + '/tests/js'
# V8 without its compilers, so that nothing depends on them
FLAGS = ['--jitless', '--no-wasm-jitless']


def quoted(data):
    """UTF-8 as a string of Pascal, in lines"""
    lines, line, plain = [], '', False
    # byte by byte, as all but plain ASCII is written as numbers
    for byte in data:
        if 32 <= byte < 127:
            piece = "''" if byte == 39 else chr(byte)
            line += piece if plain else "'" + piece
            plain = True
        else:
            line += "'" * plain + '#%d' % byte
            plain = False
        if len(line) > 105:
            lines.append(line + "'" * plain)
            line, plain = '', False
    # an empty text is two quotation marks
    if line or not lines:
        lines.append((line + "'" * plain) or "''")
    return ' +\n      '.join(lines)


def main():
    cases = []
    for name in sorted(os.listdir(FOLDER)):
        path = '%s/%s' % (FOLDER, name)
        with open(path, 'rb') as f:
            source = f.read()
        # the time zone matters for what the dates print
        printed = subprocess.run([v8_shell.shell(), *FLAGS, name], check=True, stdout=subprocess.PIPE, cwd=FOLDER,
                                 env={**os.environ, 'TZ': 'America/New_York'}).stdout
        cases.append("    (Name: '%s';\n      Source: %s;\n      Printed: %s)" %
                     (os.path.splitext(name)[0], quoted(source), quoted(printed)))
    generate.write('scripts_data.inc', '{ Made by tools/scripts.py from tests/js and what V8 makes of it; do not edit. }\n'
                   'const\n  kScripts: array[0..%d] of TScriptCase = (\n%s);\n' % (len(cases) - 1, ',\n'.join(cases)),
                   '../tests')
    generate.finish('the scripts are what V8 gives')


main()
