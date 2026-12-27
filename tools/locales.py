#!/usr/bin/env python3
"""locales.py - takes what BLAISE needs to know about languages, countries, currencies, units, dates and the order of
words out of the icudtl.dat that comes with Chromium, and packs it for the program:
    tools/locales.py [--check]
It writes src/third_party/icu/icu.uresbund_data.inc. With --check it only says whether that is still the same."""
import base64
import collections
import gzip
import hashlib
import os
import re
import struct
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUTPUT = ROOT + '/src/third_party/icu/icu.uresbund_data.inc'
# the file that all this was made from
SUM = 'bd8c145abdf3f8383276ce01dfa4ae48709bef9fef1c0711eb7c3fab4f6eb7c2'
# what other units have in a form of their own, or what nothing asks for
LEFT_OUT_FOLDERS = ('brkitr', 'translit', 'rbnf')
LEFT_OUT = ('zoneinfo64.res', 'windowsZones.res', 'icustd.res', 'icuver.res', 'ulayout.icu', 'uemoji.icu',
            'cnvalias.icu')
# as many characters as one string of the table holds: 84 bytes
WIDTH = 112


def items(path):
    """the names and contents of the files in icudtl.dat"""
    data = open(path, 'rb').read()
    if hashlib.sha256(data).hexdigest() != SUM:
        sys.exit('This is not the icudtl.dat of the pinned Chromium.')
    start = struct.unpack_from('<H', data, 0)[0]
    count = struct.unpack_from('<I', data, start)[0]
    entries = [struct.unpack_from('<II', data, start + 4 + 8 * i) for i in range(count)]
    ends = [offset for _, offset in entries[1:]] + [len(data) - start]
    for (name, offset), end in zip(entries, ends):
        name = data[start + name:data.index(0, start + name)].decode()
        # without the icudt78l/ in front
        yield name.split('/', 1)[1], data[start + offset:start + end]


def group_of(name):
    """Files that are used together are packed together. icu.uresbund has the same rule."""
    folder, _, file = name.rpartition('/')
    language = re.match(r'[a-z]{2,3}(?=[_.])', file)
    language = language[0] if language and file.endswith('.res') else ''
    # the order of the characters is large, and seldom needed
    if folder == 'coll':
        return 'coll' + (language if language in ('zh', 'ko', 'ja') else '')
    # English is always there, together with what all languages share
    return '' if language == 'en' else language


def main():
    browser = subprocess.run([sys.executable, ROOT + '/tools/reference.py', '--browser'], check=True,
                             stdout=subprocess.PIPE, text=True).stdout.strip()
    groups = collections.defaultdict(list)
    for name, content in items(os.path.dirname(browser) + '/icudtl.dat'):
        folder, _, file = name.rpartition('/')
        if folder in LEFT_OUT_FOLDERS or file in LEFT_OUT or not file.endswith(('.res', '.icu')):
            continue
        groups[group_of(name)].append((name, content))

    lines, table = [], []
    for group in sorted(groups):
        # first a list of what is in it: where each starts and how long its name is
        head = struct.pack('<I', len(groups[group]))
        body = b''
        size = 4 + sum(5 + len(name) for name, _ in groups[group])
        size += -size % 16
        for name, content in groups[group]:
            head += struct.pack('<IB', size + len(body), len(name)) + name.encode()
            # the contents want to begin at a multiple of 16
            body += content + bytes(-len(content) % 16)
        blob = head + bytes(size - len(head)) + body
        # without the time, so that it is always the same
        text = base64.b64encode(gzip.compress(blob, 9, mtime=0)).decode()
        first = len(lines)
        lines += [text[i:i + WIDTH] for i in range(0, len(text), WIDTH)]
        table.append((group, first, len(lines) - first))

    out = ['{ icu.uresbund - what Chromium knows about languages, countries, currencies, units, dates and order.',
           "  Made by tools/locales.py from Chromium's icudtl.dat; do not change it here.",
           '  Copyright (c) 1991 and later Unicode, Inc. Unicode licence, see THIRD-PARTY.md. }',
           '  kGroups: array[0..%d] of TGroup = (' % (len(table) - 1)]
    out += ["    (Name: '%s'; First: %d; Count: %d)%s" % (name, first, count, ',' if i + 1 < len(table) else ');')
            for i, (name, first, count) in enumerate(table)]
    out.append('  kPacked: array[0..%d] of string[%d] = (' % (len(lines) - 1, WIDTH))
    out += ["    '%s'%s" % (line, ',' if i + 1 < len(lines) else ');') for i, line in enumerate(lines)]
    text = '\n'.join(out) + '\n'
    if '--check' in sys.argv:
        if open(OUTPUT, encoding='utf-8').read() != text:
            sys.exit('icu.uresbund_data.inc is not what this makes.')
        print("The data about languages are Chromium's.")
    else:
        open(OUTPUT, 'w', encoding='utf-8').write(text)


main()
