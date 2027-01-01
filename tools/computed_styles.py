#!/usr/bin/env python3
"""computed_styles.py - ask the real Chromium 150 what the computed styles of the elements of the
pages in tests/styles are, and of elements with the declarations in tests/styles/declarations.txt,
and write it to tests/computed_styles_data.inc.

    tools/computed_styles.py          writes the answers anew
    tools/computed_styles.py --check  only says whether they are still the same

Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import html, json, sys, urllib.parse

from reference import TOP, Chromium, browser
from css_values import literal

TARGET = TOP / 'tests/computed_styles_data.inc'
FOLDER = TOP / 'tests/styles'
HEAD = '''{ Made by tools/computed_styles.py; do not edit. Pages, and what the computed values of their elements are in
  Chromium 150. All values are given for the first element. Then for each element follows an empty line and the values
  that are not as those of the first. The first is hidden, so nothing is laid out. }
'''
# runs in the page. An element that is not the first gives only what is not as in the first
ASK = '''(() => {
  document.documentElement.setAttribute('style', 'display: none');
  const base = getComputedStyle(document.documentElement);
  const names = [...base].filter(name => !name.startsWith('--'));
  return JSON.stringify([...document.getElementsByTagName('*')].map((element, i) => {
    const style = getComputedStyle(element);
    return names.filter(name => !i || style.getPropertyValue(name) !== base.getPropertyValue(name))
      .map(name => name + ': ' + style.getPropertyValue(name)).join('\\n');
  }));
})()'''


def main():
    check = sys.argv[1:] == ['--check']
    declarations = (FOLDER / 'declarations.txt').read_text(encoding='utf-8').splitlines()
    pages = [(p.stem, p.read_text(encoding='utf-8')) for p in sorted(FOLDER.glob('*.html'))]
    pages.append(('declarations', '<!DOCTYPE html>' + '\n'.join(
        # a page with one element for each declaration
        '<div style="%s"></div>' % html.escape(d) for d in declarations)))
    chromium = Chromium(browser())
    parts = []
    try:
        for name, text in pages:
            # the page is in its address, so no server is needed
            chromium.page('data:text/html;charset=utf-8,' + urllib.parse.quote(text))
            answer = json.loads(chromium.call('Runtime.evaluate', expression=ASK)['result']['value'])
            parts.append('    { %s }\n    (Html: %s;\n    Styles: %s)' % (
                name, literal(text), literal('\n\n'.join(answer))))
    finally:
        # the browser goes also after a mistake
        chromium.p.kill()
        chromium.p.wait()
    out = HEAD + '  kPages: array[0..%d] of TStyledPage = (\n%s);\n' % (len(pages) - 1, ',\n'.join(parts))
    if not check:
        TARGET.write_text(out, encoding='ascii')
    elif TARGET.read_text(encoding='ascii') != out:
        sys.exit('tests/computed_styles_data.inc is not what Chromium gives')
    print('%d pages, %d declarations' % (len(pages), len(declarations)))


if __name__ == '__main__':
    main()
