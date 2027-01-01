#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""Writes src/third_party/temporal_rs/timezone_provider.normalizer_data.inc: the names of the tz database, and which of
them are other names for the same time zone.

  tools/zone_links.py SOURCES

SOURCES is the directory of the crate timezone_provider 0.2.3.
"""
import os
import re
import struct
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src', 'third_party', 'temporal_rs',
                   'timezone_provider.normalizer_data.inc')
# what a letter behind a backslash stands for in Rust
ESCAPES = {'n': 10, 'r': 13, 't': 9, '0': 0, '"': 34, "'": 39, '\\': 92}


def literals(text):
    """The byte strings of a Rust source."""
    for match in re.finditer(r'b"((?:[^"\\]|\\.)*)"', text, re.S):
        result = bytearray()
        # a byte as two digits, a letter behind a backslash, or a plain character
        for hexadecimal, escape, plain in re.findall(r'\\x(..)|\\(.)|([^\\])', match.group(1), re.S):
            if hexadecimal:
                result.append(int(hexadecimal, 16))
            else:
                result.append(ESCAPES[escape] if escape else ord(plain))
        yield bytes(result)


def strings(data):
    """A VarZeroVec: how many, where each but the first begins, and then the strings."""
    # numbers of two bytes, the lowest first
    count, = struct.unpack_from('<H', data)
    starts = [0, *struct.unpack_from('<%dH' % (count - 1), data, 2)]
    text = data[2 * count:]
    # each ends where the next one begins
    return [text[start:end].decode('ascii') for start, end in zip(starts, starts[1:] + [len(text)])]


def table(head, words):
    lines, line = [head], '   '
    for i, word in enumerate(words):
        word = ' %s%s' % (word, ',' if i < len(words) - 1 else ');')
        if len(line) + len(word) > 120:
            lines.append(line)
            line = '   '
        line += word
    return lines + [line]


def main():
    with open(os.path.join(sys.argv[1], 'src', 'data', 'iana_normalizer.rs.data'), encoding='utf-8') as file:
        text = file.read()
    # the version of the tz database that the names come from
    version = re.search(r'Borrowed\("(\w+)"\)', text).group(1)
    # the version, the pairs of numbers, and the names
    _, links, names = literals(text)
    names = strings(names)
    # which name stands for which other one
    links = dict(struct.iter_unpack('<2I', links))
    # anything else would mean that the file is read wrongly
    assert all(re.fullmatch(r'[\w/+-]+', name) for name in names)
    last = len(names) - 1
    lines = ['{ Written by tools/zone_links.py from timezone_provider 0.2.3, which has the tz database %s: do not change this'
             % version, '  by hand. }', '', 'const']
    lines += table('  kNames: array[0..%d] of PAnsiChar = (' % last, ["'%s'" % name for name in names])
    lines += ['  { which of them is the one that it is another name for, or itself }']
    lines += table('  kPrimary: array[0..%d] of Word = (' % last, [links.get(i, i) for i in range(len(names))])
    with open(OUT, 'w', encoding='utf-8') as file:
        file.write('\n'.join(lines) + '\n')


main()
