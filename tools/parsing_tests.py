#!/usr/bin/env python3
"""parsing_tests.py - make tests/parsing_data.inc, V8's own tests of which scripts
are right and which are wrong, from the pinned V8:  tools/parsing_tests.py [--check]
With --check it only says whether they are still the same.
It needs cpp, the preprocessor of C. Left out are those with features that this
version of V8 has switched off: decorators, import.source and import.defer.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import re
import subprocess

import generate

SOURCE = 'test/unittests/parser/parsing-unittest.cc'
# these go through one list of modules: its name, and whether they are right
MODULES = {'BasicImportExportParsing': True, 'NamespaceExportParsing': True, 'ImportExportParsingErrors': False,
           'BasicImportAttributesParsing': True, 'ImportAttributesParsingErrors': False}
# their scripts are put together when they run; tests/parsing_unittest.pas has them
PUT_TOGETHER = ('TooManyArguments', 'ObjectRestNegativeTestSlow')
# a string in C++, also of the raw kind, in which nothing has a special meaning
STRING = r'(?:R"(?:JS)?\((?:[^)]|\)(?!(?:JS)?"))*\)(?:JS)?"|"(?:[^"\\\n]|\\.)*")'
# several strings behind each other are one
ELEMENT = r'(?:%s\s*)+|\{|\}|nullptr|\w+|,' % STRING


def unquoted(strings):
    """the bytes of C++ strings that stand one behind the other, up to a 0"""
    parts = re.findall(STRING, strings)
    # a raw one gets its backslashes doubled, so that all can be read in the same way below
    text = ''.join(p[p.index('(') + 1:p.rindex(')')].replace('\\', '\\\\') if p[0] == 'R' else p[1:-1] for p in parts)
    text = re.sub(r'\\(x[0-9a-fA-F]+|[0-7]{1,3}|u[0-9a-fA-F]{4}|.)|([^\\]+)', one, text)
    return text.encode('latin-1').split(b'\0')[0]


# a piece of plain text, or what stands behind a backslash
def one(match):
    code, plain = match.groups()
    if plain:
        # the bytes of UTF-8, each kept as one character
        return plain.encode('utf-8').decode('latin-1')
    if code[0] == 'x':
        return chr(int(code[1:], 16))
    if code[0] == 'u':
        return chr(int(code[1:], 16)).encode('utf-8').decode('latin-1')
    if code[0] in '01234567':
        return chr(int(code, 8))
    return {'n': '\n', 't': '\t', 'r': '\r', 'v': '\v', 'f': '\f', 'b': '\b', 'a': '\a'}.get(code, code)


def elements(text):
    """what stands in the braces of an array"""
    result, stack = [], []
    for part in re.findall(ELEMENT, text):
        # what is outside waits on the stack until the inner braces are closed
        if part == '{':
            stack.append(result)
            result = []
        elif part == '}':
            inner, result = result, stack.pop()
            result.append(tuple(inner))
        elif part[-1] == '"' or '"' in part:
            result.append(unquoted(part))
        elif part != ',':
            result.append(None if part == 'nullptr' else part)
    return list(result[0])


# the lists end with a nullptr
def without_end(items):
    end = next(i for i, item in enumerate(items) if item is None or item[:1] == (None,))
    return tuple(items[:end])


def quoted(data):
    """a Pascal string of these bytes"""
    # all that is not plain ASCII is written as numbers
    out = re.sub(r"[^\x20-\x7e]+|'", lambda m: "''" if m.group() == "'" else
                 "'" + ''.join('#%d' % ord(c) for c in m.group()) + "'", data.decode('latin-1'))
    # empty strings beside the numbers go away, but not doubled quotation marks
    out = re.sub(r"(?<!')''(?=#)|(?<=\d)''(?!')", '', "'" + out + "'") if '#' in out else "'" + out + "'"
    return out


text = generate.fetch(SOURCE, 'v8/')
# no other files are needed
text = re.sub(r'^#include.*$', '', text, flags=re.M)
# the preprocessor puts in the macros, so that only plain calls are left
text = subprocess.run(['cpp', '-P', '-undef', '-nostdinc', '-'], input=text.encode(), stdout=subprocess.PIPE,
                      check=True).stdout.decode()

# this test has a function of its own for two calls
text = re.sub(r'SyntaxErrorTest\((\w+, \w+)\);', r'RunParserSyncTest(\1, kError); '
              r'RunParserSyncTest(\1, kError, nullptr, 0, nullptr, 0, nullptr, 0, true);', text)

contexts, statements, tests = {}, {}, []
# one test after the other
for part in re.split(r'^TEST_F\(ParsingTest, ', text, flags=re.M)[1:]:
    name = part[:part.index(')')]
    if 'FLAG_SCOPE' in part or re.match('Import(Call)?(Source|Defer)', name) or name in PUT_TOGETHER:
        continue
    arrays = {}
    # in the order in which they stand there, as inner ones may have the same name
    for match in re.finditer(r'(?:const|constexpr) (?:char\*|ParserFlag) (?:const )?(\w+)\[\](?:\[2\])?\s*=?\s*'
                             r'(\{(?:%s|[^"{}]|\{(?:%s|[^"{}])*\})*\})|Run(Module)?ParserSyncTest\(([^;]*)\);'
                             % (STRING, STRING), part):
        array, content, is_module, arguments = match.groups()
        if array:
            arrays[array] = elements(content)
            if array in ('kSources', 'kErrorSources') and name in MODULES:
                # these do not name their list in a call that could be found below
                tests.append((name, ((b'', b''),), tuple(arrays[array]), MODULES[name], True, None))
            continue
        arguments = [a.strip() for a in arguments.split(',')]
        if arguments[0] not in arrays:
            # the names of parameters
            continue
        # an argument that is missing is an empty list
        flags = [arrays.get(a, []) for a in arguments[3:]] + [[]] * 6
        # whether the words with % are allowed: only with them, only without, or both
        natives = True if 'kAllowNatives' in flags[2] else False if 'kAllowNatives' in flags[4] else None
        # where both are right there is nothing to test
        if arguments[2] != 'kSuccessOrError':
            tests.append((name, without_end(arrays[arguments[0]]), without_end(arrays[arguments[1]]),
                          arguments[2] == 'kSuccess', bool(is_module) or 'true' in arguments[9:10], natives))


def place(items, table):
    """where they are in the list of all, which the same ones are only once in"""
    if items not in table:
        table[items] = sum(len(i) for i in table)
    # not there yet: its place is behind all others
    return table[items]


out = '''{ Made by tools/parsing_tests.py; do not edit. V8's tests of which scripts are right, from
  v8/%s. Copyright 2012 the V8 project authors.
  BSD licence, see licences/v8.txt. }
''' % SOURCE
rows = []
for name, context, statement, is_right, is_module, natives in tests:
    rows.append("    (Name: '%s'; Context: %d; ContextCount: %d; Statement: %d;\n"
                '      StatementCount: %d; IsRight: %s; IsModule: %s; Natives: %s)'
                % (name, place(context, contexts), len(context), place(statement, statements), len(statement), is_right,
                   is_module, {None: 'TNatives.kBoth', True: 'TNatives.kYes', False: 'TNatives.kNo'}[natives]))
rows = ',\n'.join(rows)


def wrapped(line):
    # lines in Pascal should not be longer than 120 characters
    """no line of more than 120 characters"""
    out = ''
    while len(line) > 118:
        cut = 112
        # not within an escape, a doubled quote or a number
        while not re.match(r"[\w ;,(){}=.]{3}$", line[cut - 2:cut + 1]) or line[:cut].count("'") % 2 == 0:
            cut -= 1
        out += line[:cut] + "' +\n"
        line = "      '" + line[cut:]
    return out + line


def listing(name, kind, items):
    return '  %s: array[0..%d] of %s = (\n%s);\n' % (name, len(items) - 1, kind, ',\n'.join(items))


pairs = [p for c in contexts for p in c]
lines = [s for c in statements for s in c]
out += 'const\n' + listing('kContexts', 'TParsingContext', [wrapped('    (%s, %s)' % (quoted(a), quoted(b)))
                                                            for a, b in pairs])
out += listing('kStatements', 'RawByteString', [wrapped('    ' + quoted(s)) for s in lines])
out += '  kTests: array[0..%d] of TParsingTest = (\n%s);\n' % (len(tests) - 1, rows)
generate.write('../tests/parsing_data.inc', out, '')
generate.finish('%d tests with %d scripts' % (len(tests), sum(len(t[1]) * len(t[2]) for t in tests)))
