#!/usr/bin/env python3
"""net_tests.py - make tests/net_data.inc and tests/hpack_data.inc, the tables of Chromium's tests for net/, from the pinned Chromium.
    tools/net_tests.py [--check]
With --check it only says whether they are still the same. Every table becomes an array of rows of texts, as it stands in
the original: 'true' and '5' are texts as well, and an inner list is one text with #1 between its parts. What a row
means stands in the tests in Pascal.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import re

import generate

# the file, where the table begins, and its name here
TABLES = [
    ('net/http/http_util_unittest.cc', [
        ('LocateEndOfHeaders)', 'LocateEndOfHeadersTests'),
        ('LocateEndOfAdditionalHeaders)', 'LocateEndOfAdditionalHeadersTests'),
        ('AssembleRawHeaders)', 'AssembleRawHeadersTests'),
        ('RequestUrlSanitize)', 'RequestUrlSanitizeTests'),
        ('ParseContentType)', 'ParseContentTypeTests'),
        ('ParseContentRangeHeader)', 'ParseContentRangeHeaderTests'),
        ('ParseContentEncoding)', 'ParseContentEncodingTests')]),
    ('net/http/http_response_headers_unittest.cc', [
        (name + '[]', name[1:]) for name in (
            'kResponseHeadersTests', 'kMimeTypeTests', 'kRequiresValidationTests', 'kUpdateTests',
            'kEnumerateHeaderTests', 'kIsRedirectTests', 'kContentLengthTests', 'kGetInt64HeaderValueTests',
            'kContentRangeTests', 'kKeepAliveTests', 'kStrongValidatorsTest', 'kRemoveHeaderTests',
            'kRemoveHeadersTests', 'kReplaceStatusTests', 'kMaxAgeTests', 'kGetCurrentAgeTests',
            'kBuilderStatusLineTests', 'kBuilderHeadersTests')]),
    ('net/cookies/cookie_util_unittest.cc', [
        ('TestCookieDateParsing)', 'CookieDateParsingTests')]),
]
TOKEN = re.compile(r'''\s+|//[^\n]*|/\*.*?\*/|(?P<text>"(?:[^"\\]|\\.)*")|(?P<other>[{},()]|'(?:[^'\\]|\\.)*'|[^\s"{},()/]+|/)''',
                   re.S)
ESCAPES = {'n': 10, 't': 9, 'r': 13, '0': 0, 'v': 11, 'f': 12, 'b': 8, 'a': 7}


def unescape(text):
    def one(match):
        what = match[1]
        if what[0] == 'x':
            return chr(int(what[1:], 16))
        return chr(ESCAPES.get(what, ord(what)))
    return re.sub(r'\\(x[0-9A-Fa-f]+|.)', one, text[1:-1], flags=re.S)


def flat(value):
    return value if isinstance(value, str) else '\1'.join(flat(part) for part in value)


class Table:
    """reads the lists between { and }"""

    def __init__(self, text, pos):
        self.text = text
        self.pos = text.index('{', pos)

    def token(self):
        while True:
            match = TOKEN.match(self.text, self.pos)
            self.pos = match.end()
            if match['text']:
                return 'text', unescape(match['text'])
            if match['other']:
                return 'other', match['other']

    def read(self):
        """behind a {: everything up to its }"""
        values, value, depth = [], None, 0
        while True:
            kind, token = self.token()
            if kind == 'other' and depth == 0 and token in ('}', ','):
                if value is not None:
                    values.append(value)
                value = None
                if token == '}':
                    return values
            elif kind == 'other' and token == '{' and depth == 0:
                value = self.read()
            else:
                if kind == 'other':
                    depth += (token == '(') - (token == ')')
                if re.fullmatch(r'\d+ll', token):
                    token = token[:-2]
                value = (value or '') + token


def literal(text):
    if not text:
        return "''"
    result, inside = '', False
    for char in text:
        plain = ' ' <= char <= '~'
        if plain != inside:
            result += "'"
            inside = plain
        result += char.replace("'", "''") if plain else '#%d' % ord(char)
    return result + "'" * inside


def lines(text):
    """a text on several lines of the source, cut behind the ends of its lines"""
    pieces = []
    for part in re.findall(r'[^\n\r]{1,60}[\n\r\0]*|[\n\r\0]+', text) or ['']:
        if pieces and len(pieces[-1] + part) < 75:
            pieces[-1] += part
        else:
            pieces.append(part)
    return ' +\n      '.join(literal(piece) for piece in pieces)


def table(name, rows):
    width = max(len(row) for row in rows)
    rows = [row + [''] * (width - len(row)) for row in rows]
    return '  %s: array[0..%d, 0..%d] of RawByteString = (\n%s);\n' % (
        name, len(rows) - 1, width - 1, ',\n'.join(
            '    (' + ',\n     '.join(lines(flat(value)) for value in row) + ')' for row in rows))


def make():
    parts = ['{ Made by tools/net_tests.py from the tests in net/ of Chromium 150.0.7871.323; do not edit.\n'
             '  Copyright The Chromium Authors. BSD licence, see LICENSE. }\nconst\n']
    for path, tables in TABLES:
        text = generate.fetch(path, '')
        parts.append('  { ---- %s ---- }\n' % path)
        for begin, name in tables:
            pos = text.index(begin)
            if begin.endswith(')'):
                pos = re.compile(r'\] = |to_array<\w+>\(').search(text, pos).end()
            reader = Table(text, pos)
            reader.token()
            parts.append(table(name, reader.read()))
    return ''.join(parts)


HPACK_TEST = 'net/third_party/quiche/src/quiche/http2/hpack/decoder/hpack_decoder_test.cc'


def hpack():
    """the examples of RFC 7541: the block as hexadecimal digits, what it says, and how large the table is then"""
    text = generate.fetch(HPACK_TEST, '')
    parts = ['{ Made by tools/net_tests.py from the tests of QUICHE in Chromium 150.0.7871.323; do not edit.\n'
             '  Copyright 2014 The Chromium Authors. BSD licence, see LICENSE. }\nconst\n']
    for name in ('C3_RequestExamples', 'C4_RequestExamplesWithHuffmanEncoding', 'C5_ResponseExamples',
                 'C6_ResponseExamplesWithHuffmanEncoding'):
        begin = text.index('HpackDecoderTest, ' + name)
        body = text[begin:text.index('\n}\n', begin)]
        blocks = re.findall(r'HpackExampleToStringOrDie\(R"\((.*?)\)"\)', body, re.S)
        lists = re.findall(r'ElementsAreArray\(\{(.*?)\}\)\)', body, re.S)
        sizes = re.findall(r'ASSERT_EQ\((\d+)u, current_header_table_size', body)
        rows = []
        for block, entries, size in zip(blocks, lists, sizes, strict=True):
            digits = ''.join(line.split('|')[0] for line in block.split('\n'))
            headers = ''
            for entry in re.findall(r'HpackHeaderEntry\{(.*?)\}', entries, re.S):
                key, value = re.match(r'\s*"([^"]*)",(.*)', entry, re.S).groups()
                headers += key + ': ' + ''.join(re.findall(r'"([^"]*)"', value)) + '\n'
            rows.append([re.sub(r'\s', '', digits), headers, size])
        parts.append(table(name, rows))
    return ''.join(parts)


generate.write('../tests/net_data.inc', make(), '')
generate.write('../tests/hpack_data.inc', hpack(), '')
generate.finish("the tables of Chromium's tests for net/ are the same")
