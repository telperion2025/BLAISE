#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""names.py - make the lists of names that Blink has in .json5 files, and the
table of HTML's entities, from the pinned Chromium:  tools/names.py [--check]
With --check it only says whether they are still the same."""
import csv, io, re

from generate import HEAD, fetch, finish, json5, listing, write


# all the names in one file, sorted, each only once
def names(path):
    data = json5(fetch(path))['data']
    # a name that has more to say about it is an object
    return sorted({e if isinstance(e, str) else e['name'] for e in data})


# as Chromium's name_style_converter.py spells them
SPECIAL = {'html': 'HTML', 'iframe': 'IFrame', 'rtc': 'RTC', 'svg': 'SVG'}


# the name as a part of a name in Pascal: accept-charset becomes AcceptCharset
def symbol(name):
    if name in SPECIAL:
        return SPECIAL[name]
    return ''.join(p[:1].upper() + p[1:] for p in re.split('[-:]', name))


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
    # the first one stands for all names that are not in the list
    unknown = before + 'Unknown' + after
    # one type with all names, and one table with their texts
    types += f'  {kind} = (\n' + listing([unknown] + [before + symbol(n) + after for n in all_names]) + ');\n'
    tables += f'  k{kind[1:]}Names: array[{kind}] of PWideChar = (\n' + listing(["''"] + [f"'{n}'" for n in all_names]) + ');\n'
write('core/dom/blink.qualified_name_lists.inc', types + '\nconst\n' + tables)


# Sorted by bytes; those that begin alike stand together, so the search only
# ever makes the range smaller.
entities = []
# an entity is one character or two
for name, value in csv.reader(io.StringIO(fetch('core/html/parser/html_entity_names.csv'))):
    codes = [int(c[2:], 16) for c in value.split()]
    # a 0 where there is no second one
    entities.append((name.encode('ascii'), codes + [0] * (2 - len(codes))))
entities.sort()
out = HEAD % 'html_entity_names.csv'
out += f'const\n  kEntities: array[0..{len(entities) - 1}] of THTMLEntityTableEntry = (\n'
rows = [f"(Name: '{n.decode()}'; FirstValue: ${a:X}; SecondValue: ${b:X})" for n, (a, b) in entities]
out += ',\n'.join('    ' + r for r in rows) + ');\n'
write('core/html/parser/blink.html_entity_table.inc', out)

finish("The lists of names are Chromium's.")
