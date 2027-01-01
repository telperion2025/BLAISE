#!/usr/bin/env python3
"""selector_matching.py - ask the real Chromium 150 which elements of the pages in tests/selectors
match the selectors in tests/selectors/selectors.txt, and write it to
tests/selector_matching_data.inc.

    tools/selector_matching.py          writes the answers anew
    tools/selector_matching.py --check  only says whether they are still the same

Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import json, sys, urllib.parse

from reference import TOP, Chromium, browser
from css_values import literal

TARGET = TOP / 'tests/selector_matching_data.inc'
FOLDER = TOP / 'tests/selectors'
HEAD = '''{ Made by tools/selector_matching.py; do not edit. Pages, and for each selector the numbers of the elements that
  match in Chromium 150, or a - if the selector is wrong. }
'''
# runs in the page. Elements are named by their numbers in it
ASK = '''(selectors => {
  const elements = [...document.getElementsByTagName('*')];
  return JSON.stringify(selectors.map(selector => {
    try {
      const found = new Set(document.querySelectorAll(selector));
      return elements.flatMap((e, i) => found.has(e) ? [i] : []).join(' ');
    } catch { return '-' }
  }));
})(%s)'''


def main():
    check = sys.argv[1:] == ['--check']
    selectors = (FOLDER / 'selectors.txt').read_text(encoding='utf-8').splitlines()
    pages = [(p.stem, p.read_text(encoding='utf-8')) for p in sorted(FOLDER.glob('*.html'))]
    chromium = Chromium(browser())
    try:
        answers = []
        for name, text in pages:
            # the page is in its address, so no server is needed
            chromium.page('data:text/html;charset=utf-8,' + urllib.parse.quote(text))
            ask = ASK % json.dumps(selectors)
            answers.append(json.loads(chromium.call('Runtime.evaluate', expression=ask)['result']['value']))
    # the browser goes also after a mistake
    finally:
        chromium.p.kill()
        chromium.p.wait()
    out = HEAD + '  kPages: array[0..%d] of AnsiString = (\n%s);\n' % (
        len(pages) - 1, ',\n'.join('    { %s }\n    ' % name + literal(text) for name, text in pages))
    out += '  kSelectorTests: array[0..%d] of TSelectorTest = (\n%s);\n' % (len(selectors) - 1, ',\n'.join(
        '    (Selector: %s; Answers: (\n      %s))' % (literal(s, 16), ',\n      '.join(literal(a[i]) for a in answers))
        for i, s in enumerate(selectors)))
    if not check:
        TARGET.write_text(out, encoding='ascii')
    elif TARGET.read_text(encoding='ascii') != out:
        sys.exit('tests/selector_matching_data.inc is not what Chromium gives')
    print('%d selectors, %d pages' % (len(selectors), len(pages)))


if __name__ == '__main__':
    main()
