#!/usr/bin/env python3
"""names.py - make the lists of names that Blink has in .json5 files, and the
table of HTML's entities, from the pinned Chromium:  tools/names.py [--check]
With --check it only says whether they are still the same."""
import csv, io, json, os, re, subprocess, sys, textwrap

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLINK = 'third_party/blink/renderer/'
check = sys.argv[1:] == ['--check']
stale = False


def fetch(path):
    """the text of a file of Chromium"""
    where = subprocess.run([ROOT + '/tools/upstream.sh', BLINK + path], check=True, stdout=subprocess.PIPE, text=True)
    with open(os.path.join(ROOT, where.stdout.strip()), encoding='utf-8') as f:
        return f.read()


def write(name, text):
    global stale
    path = os.path.join(ROOT, 'src', BLINK, name)
    if check:
        with open(path, encoding='ascii') as f:
            if f.read() != text:
                stale = True
                print(name, 'is not what Chromium gives')
        return
    with open(path, 'w', encoding='ascii') as f:
        f.write(text)


def json5(text):
    """Blink's files use little of what JSON5 has over JSON"""
    text = re.sub(r'"(?:[^"\\]|\\.)*"|//[^\n]*', lambda m: '' if m[0].startswith('//') else m[0], text)
    text = re.sub(r'"(?:[^"\\]|\\.)*"|\b[A-Za-z_]\w*(?=\s*:)', lambda m: m[0] if m[0][0] == '"' else f'"{m[0]}"', text)
    return json.loads(re.sub(r',(\s*[\]}])', r'\1', text))


def names(path):
    data = json5(fetch(path))['data']
    return sorted({e if isinstance(e, str) else e['name'] for e in data})


# as Chromium's name_style_converter.py spells them
SPECIAL = {'html': 'HTML', 'iframe': 'IFrame', 'rtc': 'RTC', 'svg': 'SVG'}


def symbol(name):
    if name in SPECIAL:
        return SPECIAL[name]
    return ''.join(p[:1].upper() + p[1:] for p in re.split('[-:]', name))


def listing(items):
    return textwrap.fill(', '.join(items), 116, initial_indent='    ', subsequent_indent='    ', break_on_hyphens=False)


HEAD = '{ Made by tools/names.py from Chromium 150.0.7871.323, %s.\n  Do not change it by hand. }\n'

KINDS = [  # type, before the name, after it, where from
    ('THTMLTag', 'k', 'Tag', 'core/html/html_tag_names.json5'),
    ('TSVGTag', 'kSVG', 'Tag', 'core/svg/svg_tag_names.json5'),
    ('TMathMLTag', 'kMathML', 'Tag', 'core/mathml/mathml_tag_names.json5'),
    ('THTMLAttr', 'k', 'Attr', 'core/html/html_attribute_names.json5'),
    ('TSVGAttr', 'kSVG', 'Attr', 'core/svg/svg_attribute_names.json5'),
    ('TMathMLAttr', 'kMathML', 'Attr', 'core/mathml/mathml_attribute_names.json5'),
    ('TXLinkAttr', 'kXLink', 'Attr', 'core/svg/xlink_attribute_names.json5'),
]

types = HEAD % 'the files *_names.json5'
tables = ''
for kind, before, after, path in KINDS:
    all_names = names(path)
    unknown = before + 'Unknown' + after
    types += f'  {kind} = (\n' + listing([unknown] + [before + symbol(n) + after for n in all_names]) + ');\n'
    tables += f'  k{kind[1:]}Names: array[{kind}] of PWideChar = (\n' + listing(["''"] + [f"'{n}'" for n in all_names]) + ');\n'
write('core/dom/blink.qualified_name_lists.inc', types + '\nconst\n' + tables)


# Sorted by bytes; those that begin alike stand together, so the search only
# ever makes the range smaller.
entities = []
for name, value in csv.reader(io.StringIO(fetch('core/html/parser/html_entity_names.csv'))):
    codes = [int(c[2:], 16) for c in value.split()]
    entities.append((name.encode('ascii'), codes + [0] * (2 - len(codes))))
entities.sort()
out = HEAD % 'html_entity_names.csv'
out += f'const\n  kEntities: array[0..{len(entities) - 1}] of THTMLEntityTableEntry = (\n'
rows = [f"(Name: '{n.decode()}'; FirstValue: ${a:X}; SecondValue: ${b:X})" for n, (a, b) in entities]
out += ',\n'.join('    ' + r for r in rows) + ');\n'
write('core/html/parser/blink.html_entity_table.inc', out)

if check:
    if stale:
        sys.exit(1)
    print("The lists of names are Chromium's.")
