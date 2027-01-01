#!/usr/bin/env python3
"""html5lib.py - make tests/html5lib_data.inc, the tests for reading HTML of the
web-platform-tests, from the pinned Chromium:  tools/html5lib.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import os, re, subprocess, sys, urllib.parse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOLDER = 'third_party/blink/web_tests/external/wpt/html/syntax/parsing/'
NAMES = '''
adoption01 adoption02 blocks comments01 doctype01 domjs-unsafe entities01 entities02 html5test-com inbody01
innerHTML_adoption01 innerHTML_foreign-fragment innerHTML_math innerHTML_svg innerHTML_template innerHTML_tests4
innerHTML_tests6 innerHTML_tests7 innerHTML_tests_innerHTML_1 innerHTML_webkit02 isindex main-element
menuitem-element namespace-sensitivity pending-spec-changes-plain-text-unsafe pending-spec-changes plain-text-unsafe
quirks01 ruby scriptdata01 scripted_adoption01 scripted_ark scripted_webkit01 search-element tables01 template
tests1 tests10 tests11 tests12 tests14 tests15 tests16 tests17 tests18 tests19 tests2 tests20 tests21 tests22
tests23 tests24 tests25 tests26 tests3 tests5 tests6 tests7 tests8 tests9 tricky01 webkit01 webkit02
'''.split()

# a test in one of these pages: its number, the text, the tree and perhaps the element around it
TEST = re.compile(r'"([0-9a-f]{40})":\[async_test\(.*?\), ?"([^"]*)", ?"([^"]*)"(?:, ?[\'"]([^\'"]*)[\'"])?\]')


def literal(text):
    """a Pascal expression of lines that are not too long"""
    # byte by byte, as all but plain ASCII is written as numbers
    parts, line = [], ''
    quoted = False
    for byte in text.encode('utf-8', 'surrogatepass'):
        if 32 <= byte < 127:
            char = chr(byte) if byte != 39 else "''"
            piece = char if quoted else "'" + char
            quoted = True
        else:
            piece = ("'" if quoted else '') + '#%d' % byte
            quoted = False
        line += piece
        if len(line) > 100:
            parts.append(line + ("'" if quoted else ''))
            line, quoted = '', False
    if line or not parts:
        parts.append((line + ("'" if quoted else '')) or "''")
    return ' +\n      '.join(parts)


def main():
    check = sys.argv[1:] == ['--check']
    out = []
    # all the files at once
    where = subprocess.run([ROOT + '/tools/upstream.sh'] + [FOLDER + 'html5lib_%s.html' % name for name in NAMES],
                           check=True, stdout=subprocess.PIPE, text=True).stdout.split()
    for name, path in zip(NAMES, where):
        with open(os.path.join(ROOT, path), encoding='utf-8') as file:
            source = file.read()
        # the order in which the page runs them
        order = re.findall(r"[0-9a-f]{40}", re.search(r'var order = \[(.*?)\]', source, re.S).group(1))
        tests = {m[0]: m[1:] for m in TEST.findall(source)}
        # none may have been overlooked
        if set(order) != set(tests):
            sys.exit('%s: %d tests wanted, %d found' % (name, len(order), len(tests)))
        for number, key in enumerate(order, 1):
            data, tree, container = tests[key]
            out.append("    (Name: '%s %d'; Container: '%s';\n      Input: %s;\n      Tree: %s)" % (
                name, number, container, literal(urllib.parse.unquote(data)), literal(urllib.parse.unquote(tree))))
    text = ('{ Made by tools/html5lib.py; do not edit. The tests of the web-platform-tests project for reading\n'
            '  HTML, which come from html5lib. Copyright (c) web-platform-tests contributors and\n'
            '  (c) 2006-2013 James Graham, Geoffrey Sneddon and others. BSD and MIT licences, see\n'
            '  licences/web-platform-tests.txt and licences/html5lib-tests.txt. }\n'
            '  kHtml5libTests: array[0..%d] of THtml5libTest = (\n%s);\n' % (len(out) - 1, ',\n'.join(out)))
    target = ROOT + '/tests/html5lib_data.inc'
    if check:
        with open(target, encoding='ascii') as file:
            if file.read() != text:
                sys.exit('tests/html5lib_data.inc is not what Chromium gives')
    else:
        with open(target, 'w', encoding='ascii') as file:
            file.write(text)
    print('%d tests' % len(out))


main()
