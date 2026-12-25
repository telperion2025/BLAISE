#!/usr/bin/env python3
"""css.py - make the lists of CSS's words, units and properties that Blink has in
.json5 files, from the pinned Chromium:  tools/css.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE."""
import re, sys

from generate import HEAD, fetch, finish, json5, listing, write

# as Chromium's name_style_converter.py takes a name apart, for the names used here
TOKEN = re.compile(r'(MathML|HTML|CSS|SVG|RTC|XR|2D|[A-Z]?[a-z]+|[A-Z]+(?![a-z])|[0-9][Dd](?![a-z])|[0-9]+)')


def camel(name):
    return ''.join(t[0].upper() + t[1:] for t in TOKEN.findall(name))


def symbol(name):
    """-internal-x is kInternalX, and -webkit-x is kWebkitX"""
    return 'k' + camel(name)


# words that would be the same in Pascal as another
WORDS = {'crispedges': 'kCrispEdgesSVG', '-infinity': 'kMinusInfinity'}


def quoted(name):
    return "'" + name + "'"


def entries(path):
    """what the file lists, with the values that it leaves out"""
    whole = json5(fetch(path))
    defaults = {k: v.get('default') for k, v in whole['parameters'].items()}
    return [{**defaults, **(e if isinstance(e, dict) else {'name': e})} for e in whole['data']]


def by_name(names):
    """the places of the names, sorted by their bytes"""
    return sorted(range(len(names)), key=lambda i: names[i].encode())


# --- the words that values are made of

words = entries('core/css/css_value_keywords.json5')
names = [w['name'].lower() for w in words]
symbols = [WORDS.get(n) or symbol(w['name']) for n, w in zip(names, words)]
out = HEAD % 'css_value_keywords.json5'
out += '  TCSSValueID = (\n' + listing(['kInvalid'] + symbols) + ');\n\n'
out += 'const\n  kNumCSSValueKeywords = %d;\n' % (len(words) + 1)
out += '  kCSSValueNames: array[TCSSValueID] of PWideChar = (\n' + listing(["''"] + [quoted(w['name']) for w in words]) + ');\n'
write('core/css/blink.css_value_keywords.inc', out)
order = by_name(names)
out = HEAD % 'css_value_keywords.json5'
out += 'const\n  { sorted by name }\n  kCSSValuesByName: array[0..%d] of TCSSValueID = (\n' % (len(words) - 1)
out += listing(['TCSSValueID.' + symbols[i] for i in order]) + ');\n'
for mode, title in (('UASheet', 'only in the style sheets that come with the browser'),
                    ('QuirksOrUASheet', 'and only there and in quirks mode')):
    chosen = [s for s, w in zip(symbols, words)
              if (w['mode'] or ('UASheet' if w['name'].startswith('-internal-') else None)) == mode]
    out += '  { %s }\n  k%sValues: array[0..%d] of TCSSValueID = (\n' % (title, mode, len(chosen) - 1)
    out += listing(['TCSSValueID.' + s for s in chosen]) + ');\n'
write('core/css/blink.css_value_keywords_sorted.inc', out)

# --- units

units = entries('core/css/css_primitive_value_units.json5')
order = by_name([u['name'].lower() for u in units])
out = HEAD % 'css_primitive_value_units.json5'
out += 'const\n  { sorted by name }\n  kUnitsByName: array[0..%d] of TUnitName = (\n' % (len(units) - 1)
out += ',\n'.join('    (Name: %s; UnitType: TUnitType.%s)' % (quoted(units[i]['name'].lower()), units[i]['unit_type'])
                  for i in order) + ');\n'
write('core/css/blink.css_unit_type_names.inc', out)

# --- names of descriptors, what @font-face and its like have in place of properties

descriptors = entries('core/css/parser/at_rule_names.json5')
pairs = [(d['name'], symbol(d['name'])) for d in descriptors]
pairs += [(d['alias'], symbol(d['name'])) for d in descriptors if d['alias']]
pairs.sort()
out = HEAD % 'at_rule_names.json5'
out += '  TAtRuleDescriptorID = (\n' + listing(['kInvalid', 'kVariable'] + [symbol(d['name']) for d in descriptors]) + ');\n'
write('core/css/parser/blink.at_rule_descriptors.inc', out)
out = HEAD % 'at_rule_names.json5'
out += 'const\n  { sorted by name }\n  kDescriptorsByName: array[0..%d] of TDescriptorName = (\n' % (len(pairs) - 1)
out += ',\n'.join('    (Name: %s; ID: TAtRuleDescriptorID.%s)' % (quoted(n), s) for n, s in pairs) + ');\n'
out += '  kDescriptorProperties: array[TAtRuleDescriptorID] of TCSSPropertyID = (\n'
out += listing(['TCSSPropertyID.' + s for s in ['kInvalid', 'kVariable'] + [symbol(d['name']) for d in descriptors]]) + ');\n'
write('core/css/parser/blink.at_rule_descriptors_sorted.inc', out)

# --- properties

FEATURES = {f['name']: f for f in entries('platform/runtime_enabled_features.json5')}


def is_on(flag):
    """is this part of Blink on in a normal Chromium for Linux?"""
    if not flag:
        return True
    status = FEATURES[flag].get('status')
    if isinstance(status, dict):
        status = status.get('Linux', status.get('default'))
    if status == 'stable':
        return True
    return any(is_on(f) for f in FEATURES[flag].get('implied_by') or [])


properties = entries('core/css/css_properties.json5')
known = {p['name']: p for p in properties}
aliases = [p for p in properties if p['alias_for']]
shorthands = [p for p in properties if p['longhands']]
longhands = [p for p in properties if not p['alias_for'] and not p['longhands']]


def place(p):
    """the order that make_css_property_names.py gives them"""
    name = p['name'].removeprefix('-')
    visited = name.startswith(('internal-visited-', 'internal-forced-visited-'))
    return -(p['priority'] or 0), 0 if visited else 1, name


longhands.sort(key=place)
shorthands.sort(key=place)
for p in properties:
    p['id'] = symbol(p['name'])
    p['on'] = is_on(p['runtime_flag'])
    if p['alias_for']:
        p['id'] = 'kAlias' + camel(p['name'])


def group(p):
    g = p['logical_property_group']
    return g and (camel(g['name']), camel(g['resolver']))


all_ids = longhands + shorthands + aliases
out = HEAD % 'css_properties.json5'
out += '  TCSSPropertyID = (\n' + listing(['kInvalid', 'kVariable'] + [p['id'] for p in all_ids]) + ');\n\n'
groups = sorted({group(p)[0] for p in longhands + shorthands if group(p)})
sides = sorted({group(p)[1] for p in longhands + shorthands if group(p)})
out += '  { the properties of which one is another, once it is known how the text runs }\n'
out += '  TLogicalPropertyGroup = (\n' + listing(['kNone'] + ['k' + g for g in groups]) + ');\n'
out += '  TLogicalPropertySide = (\n' + listing(['kNone'] + ['k' + s for s in sides]) + ');\n\n'
out += 'const\n'
high = [p for p in longhands if (p['priority'] or 0) > 0]
for name, value in (('kFirstCSSProperty', longhands[0]), ('kLastHighPriorityCSSProperty', high[-1]),
                    ('kLastLonghand', longhands[-1]), ('kFirstShorthand', shorthands[0]),
                    ('kLastCSSProperty', shorthands[-1]), ('kFirstAlias', aliases[0])):
    out += '  %s = TCSSPropertyID.%s;\n' % (name, value['id'])
write('core/css/blink.css_property_names.inc', out)


def flags(p):
    result = []
    if not p['is_property']:
        result.append('kDescriptorOnly')
    if p['is_descriptor']:
        result.append('kDescriptor')
    if p['name'].startswith('-internal-'):
        result.append('kInternal')
    if not p['on']:
        result.append('kDisabled')
    for key, flag in (('inherited', 'kInherited'), ('affected_by_all', 'kAffectedByAll'),
                      ('interpolable', 'kInterpolable'), ('valid_for_first_letter', 'kValidForFirstLetter'),
                      ('valid_for_first_line', 'kValidForFirstLine'), ('valid_for_cue', 'kValidForCue'),
                      ('valid_for_marker', 'kValidForMarker'), ('valid_for_highlight', 'kValidForHighlight'),
                      ('valid_for_page_context', 'kValidForPageContext'), ('valid_for_keyframe', 'kValidForKeyframe'),
                      ('valid_for_position_try', 'kValidForPositionTry'), ('is_border', 'kBorder'),
                      ('is_background', 'kBackground'), ('is_border_radius', 'kBorderRadius'),
                      ('affected_by_zoom', 'kAffectedByZoom'), ('idempotent', 'kIdempotent'),
                      ('accepts_numeric_literal', 'kAcceptsNumericLiteral'), ('overlapping', 'kOverlapping'),
                      ('legacy_overlapping', 'kLegacyOverlapping'), ('layout_dependent', 'kLayoutDependent'),
                      ('includes_currentcolor', 'kIncludesCurrentColor')):
        if p[key]:
            result.append(flag)
    if p['surrogate_for']:
        result.append('kSurrogate')
    if p['visited_property_for']:
        result.append('kVisited')
    return ', '.join('TCSSPropertyFlag.' + f for f in result)


def reference(name):
    return 'TCSSPropertyID.' + (known[name]['id'] if name else 'kInvalid')


rows = ["    (Name: ''; Flags: []; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;\n"
        "      Side: TLogicalPropertySide.kNone; Separator: #32)",
        "    (Name: ''; Flags: [TCSSPropertyFlag.kInherited]; Other: TCSSPropertyID.kInvalid;\n"
        "      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32)"]
for p in longhands + shorthands + aliases:
    real = known[p['alias_for']] if p['alias_for'] else p
    other = p['alias_for'] or p['surrogate_for'] or p['visited_property_for'] or p['alternative_of']
    text = f"(Name: {quoted(p['name'])}; Flags: [{flags(real)}]; Other: {reference(other)};"
    text += ' Group: TLogicalPropertyGroup.k%s; Side: TLogicalPropertySide.k%s;' % (group(real) or ('None', 'None'))
    text += " Separator: %s)" % ('#32' if real['separator'] in (None, ' ') else quoted(real['separator']))
    rows.append(listing([text]).replace('\n    ', '\n      '))
out = HEAD % 'css_properties.json5'
out += 'const\n  kCSSProperties: array[TCSSPropertyID] of TCSSPropertyData = (\n' + ',\n'.join(rows) + ');\n\n'

# an alternative has the name of the other, and is taken instead of it if it is on
found = {}
for p in all_ids:
    if not p['alternative_of'] and p['on']:
        found[p['name']] = p
for p in all_ids:
    if p['alternative_of'] and p['on']:
        found[p['alternative_of']] = p
out += '  { sorted by name, with those only that are on }\n'
out += '  kCSSPropertiesByName: array[0..%d] of TPropertyName = (\n' % (len(found) - 1)
out += ',\n'.join(listing(['(Name: %s; ID: TCSSPropertyID.%s)' % (quoted(n), found[n]['id'])])
                  for n in sorted(found)) + ');\n\n'

lists, places = [], []
for p in shorthands:
    places.append((len(lists), len(p['longhands'])))
    lists += p['longhands']
out += '  { what the shorthands stand for, one after the other }\n'
out += '  kLonghands: array[0..%d] of TCSSPropertyID = (\n' % (len(lists) - 1)
out += listing([reference(n) for n in lists]) + ');\n'
out += '  { where those of each begin; the last is the end }\n'
out += '  kLonghandPlaces: array[0..%d] of Word = (\n' % len(shorthands)
out += listing([str(a) for a, b in places] + [str(len(lists))]) + ');\n'
write('core/css/blink.css_property_data.inc', out)

# --- the names of colours

colors = re.findall(r'^(\w+), 0x(\w{8})$', fetch('platform/color_data.gperf'), re.M)
out = HEAD % 'color_data.gperf'
out += 'const\n  { sorted by name }\n  kNamedColors: array[0..%d] of TNamedColor = (\n' % (len(colors) - 1)
out += listing(["(Name: '%s'; Value: $%s)" % (n, v.upper()) for n, v in sorted(colors)]) + ');\n'
write('platform/graphics/blink.color_names.inc', out)

finish("The lists of CSS's names are Chromium's.")
