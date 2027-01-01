#!/usr/bin/env python3
"""css_values.py - ask the real Chromium 150 what it makes of the declarations in
tests/css_values_data.inc, and write it there.

    tools/css_values.py          writes the answers anew
    tools/css_values.py --check  only says whether they are still the same
    tools/css_values.py FILE     adds declarations: property, tab, value

Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import json, os, re, sys

# so that it works from any folder
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reference import TOP, Chromium, browser

TARGET = TOP / 'tests/css_values_data.inc'
HEAD = '''{ Made by tools/css_values.py; do not edit. Declarations, most of them from the css folder of the
  web-platform-tests project, and what Chromium 150 makes of them. Copyright (c) web-platform-tests
  contributors, BSD licence, see licences/web-platform-tests.txt. }
'''
# runs in the page. What Chromium does not understand leaves the style empty
ASK = '''(rows => {
  const style = document.createElement('div').style;
  return JSON.stringify(rows.map(([name, value]) => {
    style.cssText = name + ':' + value;
    const parts = [...style].map(p => p + (style.getPropertyPriority(p) ? '!' : '') + ':' + style.getPropertyValue(p));
    // when var() is not known yet, only the whole has a text
    if (parts.length && parts.every(p => p.endsWith(':'))) return '=' + style.getPropertyValue(name);
    return parts.sort().join(' | ');
  }));
})('''


def literal(text, used=0):
    """a Pascal expression in UTF-8, of lines that are not too long. Used: of the first line"""
    parts, line, quoted = [], '', False
    for byte in text.encode('utf-8'):
        # byte by byte, as all but plain ASCII is written as numbers
        if 32 <= byte < 127:
            char = chr(byte) if byte != 39 else "''"
            line += char if quoted else "'" + char
            quoted = True
        else:
            line += ("'" if quoted else '') + '#%d' % byte
            quoted = False
        if len(line) + used > 100:
            parts.append(line + ("'" if quoted else ''))
            line, quoted, used = '', False, 0
    # an empty text is two quotation marks
    if line or not parts:
        parts.append((line + ("'" if quoted else '')) or "''")
    return ' +\n      '.join(parts)


def read():
    """the pairs of property and value that there are"""
    if not TARGET.exists():
        return []
    data = TARGET.read_text(encoding='ascii')
    texts = []
    # the answers are not read, as they are asked for again
    for m in re.finditer(r"(?:Name|Value): ((?:'[^']*'|#\d+|[+\s])+);", data[len(HEAD):]):
        pieces = re.findall(r"'((?:[^']|'')*)'|#(\d+)", m[1])
        texts.append(b''.join(bytes([int(n)]) if n else s.replace("''", "'").encode() for s, n in pieces).decode('utf-8'))
    return list(zip(texts[::2], texts[1::2]))


def main():
    check = sys.argv[1:] == ['--check']
    # what is there already is asked again, together with what is new
    rows = read()
    if sys.argv[1:] and not check:
        with open(sys.argv[1], encoding='utf-8') as f:
            rows += [tuple(line.rstrip('\n').split('\t')) for line in f]
        # each only once, and always in the same order
        rows = sorted(set(rows))
    chromium = Chromium(browser())
    try:
        chromium.page('data:text/html,<!DOCTYPE html>')
        answers = []
        # in parts, as one question must not be too long
        for i in range(0, len(rows), 1000):
            ask = ASK + json.dumps(rows[i:i + 1000]) + ')'
            answers += json.loads(chromium.call('Runtime.evaluate', expression=ask)['result']['value'])
    finally:
        chromium.p.kill()
        chromium.p.wait()
    text = HEAD + '  kCSSValueTests: array[0..%d] of TCSSValueTest = (\n%s);\n' % (len(rows) - 1, ',\n'.join(
        '    (Name: %s; Value: %s;\n      Answer: %s)' % (literal(n), literal(v, len(n) + 12), literal(a)) for (n, v), a in zip(rows, answers)))
    if not check:
        TARGET.write_text(text, encoding='ascii')
    elif TARGET.read_text(encoding='ascii') != text:
        sys.exit('tests/css_values_data.inc is not what Chromium gives')
    print('%d declarations' % len(rows))


if __name__ == '__main__':
    main()
