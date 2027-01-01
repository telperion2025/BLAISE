#!/usr/bin/env python3
"""css.py - make the lists of CSS's words, units and properties that Blink has in
.json5 files, from the pinned Chromium:  tools/css.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import base64, re, sys

from generate import HEAD, fetch, finish, json5, listing, write

# as Chromium's name_style_converter.py takes a name apart, for the names used here
TOKEN = re.compile(r'(MathML|HTML|CSS|SVG|RTC|XR|2D|[A-Z]?[a-z]+|[A-Z]+(?![a-z])|[0-9][Dd](?![a-z])|[0-9]+)')


# the parts of a name, each with a large letter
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
    # a word alone is an entry too
    return [{**defaults, **(e if isinstance(e, dict) else {'name': e})} for e in whole['data']]


def by_name(names):
    """the places of the names, sorted by their bytes"""
    return sorted(range(len(names)), key=lambda i: names[i].encode())


# --- the words that values are made of

words = entries('core/css/css_value_keywords.json5')
names = [w['name'].lower() for w in words]
# in the order of Chromium's file, as numbers for them are compared
symbols = [WORDS.get(n) or symbol(w['name']) for n, w in zip(names, words)]
out = HEAD % 'css_value_keywords.json5'
out += '  TCSSValueID = (\n' + listing(['kInvalid'] + symbols) + ');\n\n'
out += 'const\n  kNumCSSValueKeywords = %d;\n' % (len(words) + 1)
out += '  kCSSValueNames: array[TCSSValueID] of PWideChar = (\n' + listing(["''"] + [quoted(w['name']) for w in words]) + ');\n'
write('core/css/blink.css_value_keywords.inc', out)
# looked up by halves, so they must be sorted
order = by_name(names)
out = HEAD % 'css_value_keywords.json5'
out += 'const\n  { sorted by name }\n  kCSSValuesByName: array[0..%d] of TCSSValueID = (\n' % (len(words) - 1)
out += listing(['TCSSValueID.' + symbols[i] for i in order]) + ');\n'
# words that a page itself may not use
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
# some have an old name as well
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
    # or on because something else is that needs it
    return any(is_on(f) for f in FEATURES[flag].get('implied_by') or [])


properties = entries('core/css/css_properties.json5')
known = {p['name']: p for p in properties}
# other names for the same, those that set several at once, and all others
aliases = [p for p in properties if p['alias_for']]
shorthands = [p for p in properties if p['longhands']]
longhands = [p for p in properties if not p['alias_for'] and not p['longhands']]


def place(p):
    """the order that make_css_property_names.py gives them"""
    name = p['name'].removeprefix('-')
    visited = name.startswith(('internal-visited-', 'internal-forced-visited-'))
    # the most urgent first, as others need them, and those for visited links in front
    return -(p['priority'] or 0), 0 if visited else 1, name


longhands.sort(key=place)
shorthands.sort(key=place)
for p in properties:
    p['id'] = symbol(p['name'])
    p['on'] = is_on(p['runtime_flag'])
    if p['alias_for']:
        p['id'] = 'kAlias' + camel(p['name'])


# margin-inline-start and margin-left are of one group, and each has a side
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
# those that must be known before the others, such as the size of the font
high = [p for p in longhands if (p['priority'] or 0) > 0]
for name, value in (('kFirstCSSProperty', longhands[0]), ('kLastHighPriorityCSSProperty', high[-1]),
                    ('kLastLonghand', longhands[-1]), ('kFirstShorthand', shorthands[0]),
                    ('kLastCSSProperty', shorthands[-1]), ('kFirstAlias', aliases[0])):
    out += '  %s = TCSSPropertyID.%s;\n' % (name, value['id'])
write('core/css/blink.css_property_names.inc', out)


# what is true of it, as a set in Pascal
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
        if p[key] or (key == 'overlapping' and p['legacy_overlapping']):
            result.append(flag)
    if p['surrogate_for']:
        result.append('kSurrogate')
    if p['visited_property_for']:
        result.append('kVisited')
    return ', '.join('TCSSPropertyFlag.' + f for f in result)


def reference(name):
    return 'TCSSPropertyID.' + (known[name]['id'] if name else 'kInvalid')


# the first two are no properties: nothing at all, and one that begins with two hyphens
rows = ["    (Name: ''; Flags: []; Other: TCSSPropertyID.kInvalid; Group: TLogicalPropertyGroup.kNone;\n"
        "      Side: TLogicalPropertySide.kNone; Separator: #32)",
        "    (Name: ''; Flags: [TCSSPropertyFlag.kInherited]; Other: TCSSPropertyID.kInvalid;\n"
        "      Group: TLogicalPropertyGroup.kNone; Side: TLogicalPropertySide.kNone; Separator: #32)"]
# an alias has all from the one that it stands for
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

# all in one list, and for each shorthand where its part begins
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

# --- what a computed style holds

# what is kept of each property: a word, a TLength, a TCSSValue, or a number. All else follows from the description
KINDS = {
    'border-bottom-width': 'number', 'border-left-width': 'number', 'border-right-width': 'number',
    'border-top-width': 'number', 'outline-width': 'number', 'outline-offset': 'number', 'perspective': 'value',
    '-webkit-border-horizontal-spacing': 'number', '-webkit-border-vertical-spacing': 'number',
    '-webkit-text-stroke-width': 'number', 'font-size': 'number', 'font-weight': 'number', 'font-stretch': 'number',
    'column-count': 'value', 'column-width': 'value', 'column-height': 'value', 'column-gap': 'length',
    'row-gap': 'length', 'cursor': 'value', 'line-height': 'length', 'text-indent': 'value', 'contain': 'value',
    'container-type': 'value', 'touch-action': 'value', 'scrollbar-gutter': 'value', 'stroke-dashoffset': 'value',
    'text-decoration-line': 'value', 'text-transform': 'value', 'display': None, '-internal-font-size-delta': None,
    'baseline-shift': 'value', '-webkit-text-decorations-in-effect': None, 'all': None, 'size': None,
    'text-underline-offset': 'length', 'ruby-position': 'keyword', 'image-orientation': 'value',
    'position-visibility': 'value', 'text-underline-position': 'value', 'text-emphasis-position': 'value',
    'paint-order': 'value', 'text-box-edge': 'value', 'grid-auto-flow': 'value',
    '-internal-align-content-block': 'keyword', '-internal-empty-line-height': 'keyword'}
# those that set parts of others
KINDS |= dict.fromkeys(
    ['-webkit-border-image', '-webkit-mask-box-image-outset', '-webkit-perspective-origin-x',
     '-webkit-perspective-origin-y', '-webkit-transform-origin-x', '-webkit-transform-origin-y',
     '-webkit-transform-origin-z', '-webkit-box-decoration-break'])
KINDS['-webkit-mask-box-image-outset'] = 'value'
KEYWORDS = """appearance white-space-collapse clip-rule fill-rule stroke-linecap stroke-linejoin text-justify
    scroll-behavior page-orientation font-kerning text-rendering font-variant-caps font-variant-position
    font-variant-emoji font-optical-sizing font-synthesis-weight font-synthesis-style font-synthesis-small-caps
    -webkit-font-smoothing text-spacing-trim""".split()

# what each has at the start, where Chromium's file does not say it as CSS
INITIAL = {
    '-webkit-border-horizontal-spacing': '0', '-webkit-border-vertical-spacing': '0', '-webkit-locale': 'auto',
    '-webkit-tap-highlight-color': 'rgba(0, 0, 0, 0.18)', '-webkit-text-stroke-width': '0',
    '-webkit-line-clamp': 'none',
    'accent-color': 'auto', 'align-content': 'normal', 'align-items': 'normal', 'align-self': 'auto',
    'animation-delay': '0s', 'animation-direction': 'normal', 'animation-duration': 'auto',
    'animation-iteration-count': '1', 'animation-play-state': 'running', 'animation-timing-function': 'ease',
    'animation-composition': 'replace', 'animation-timeline': 'auto', 'animation-range-start': 'normal',
    'animation-range-end': 'normal', 'appearance': 'none', 'aspect-ratio': 'auto', 'background-attachment': 'scroll',
    'background-blend-mode': 'normal', 'background-clip': 'border-box', 'background-color': 'transparent',
    'background-origin': 'padding-box', 'background-position-x': '0%', 'background-position-y': '0%',
    'background-repeat': 'repeat', 'background-size': 'auto', 'baseline-shift': '0', 'border-image-outset': '0',
    'border-image-repeat': 'stretch', 'border-image-slice': '100%', 'border-image-width': '1', 'clip': 'auto',
    'caret-color': 'auto', 'clip-rule': 'nonzero', 'color': 'black', 'color-scheme': 'normal', 'column-count': 'auto',
    'column-gap': 'normal', 'column-height': 'auto', 'column-width': 'auto', 'content': 'normal',
    'contain-intrinsic-height': 'none', 'contain-intrinsic-width': 'none', 'container-type': 'normal', 'cursor': 'auto',
    'cx': '0', 'cy': '0', 'dynamic-range-limit': 'no-limit', 'fill': 'black', 'fill-opacity': '1',
    'fill-rule': 'nonzero',
    'flex-basis': 'auto', 'flex-wrap': 'nowrap', 'flood-color': 'black', 'flood-opacity': '1',
    'font-family': 'initial', 'font-feature-settings': 'normal', 'font-kerning': 'auto',
    'font-language-override': 'normal', 'font-optical-sizing': 'auto', 'font-palette': 'normal', 'font-size': '16px',
    'font-size-adjust': 'none', 'font-stretch': 'normal', 'font-style': 'normal', 'font-synthesis-small-caps': 'auto',
    'font-synthesis-style': 'auto', 'font-synthesis-weight': 'auto', 'font-variant-alternates': 'normal',
    'font-variant-caps': 'normal', 'font-variant-east-asian': 'normal', 'font-variant-emoji': 'normal',
    'font-variant-ligatures': 'normal', 'font-variant-numeric': 'normal', 'font-variant-position': 'normal',
    'font-variation-settings': 'normal', 'font-weight': 'normal', '-webkit-font-smoothing': 'auto',
    'grid-auto-columns': 'auto', 'grid-auto-flow': 'row', 'grid-auto-rows': 'auto', 'grid-column-end': 'auto',
    'grid-column-start': 'auto', 'grid-row-end': 'auto', 'grid-row-start': 'auto', 'hyphenate-character': 'auto',
    'hyphenate-limit-chars': 'auto', 'image-orientation': 'from-image', 'initial-letter': 'normal',
    '-internal-align-content-block': 'normal',
    'interest-delay-end': 'normal', 'interest-delay-start': 'normal', 'justify-content': 'normal',
    'justify-items': 'legacy', 'justify-self': 'auto', 'letter-spacing': '0', 'lighting-color': 'white',
    'line-height': 'normal', 'list-style-type': 'disc', 'mask-clip': 'border-box', 'mask-composite': 'add',
    'mask-mode': 'match-source', 'mask-origin': 'border-box', 'mask-repeat': 'repeat', 'mask-size': 'auto',
    '-webkit-mask-position-x': '0%', '-webkit-mask-position-y': '0%', '-webkit-mask-box-image-outset': '0',
    '-webkit-mask-box-image-repeat': 'stretch', '-webkit-mask-box-image-slice': '0 fill',
    '-webkit-mask-box-image-width': 'auto', 'object-position': '50% 50%', 'offset-anchor': 'auto',
    'offset-distance': '0',
    'offset-position': 'normal', 'offset-rotate': 'auto', 'outline-offset': '0', 'overflow-clip-margin': '0px',
    'page': 'auto', 'page-orientation': 'upright', 'paint-order': 'normal', 'perspective-origin': '50% 50%',
    'position-anchor': 'normal', 'position-visibility': 'anchors-visible', 'quotes': 'auto', 'r': '0',
    'row-gap': 'normal', 'rx': 'auto', 'ry': 'auto', 'scroll-behavior': 'auto', 'scroll-snap-type': 'none',
    'scrollbar-color': 'auto', 'scrollbar-gutter': 'auto', 'shape-margin': '0', 'stop-color': 'black',
    'stop-opacity': '1',
    'stroke-dashoffset': '0', 'stroke-linecap': 'butt', 'stroke-linejoin': 'miter', 'stroke-miterlimit': '4',
    'stroke-opacity': '1', 'stroke-width': '1', 'tab-size': '8', 'text-align': 'start',
    'text-decoration-thickness': 'auto',
    'text-box-edge': 'auto', 'text-emphasis-position': 'over', 'text-indent': '0', 'text-justify': 'auto',
    'text-overflow': 'clip', 'text-rendering': 'auto', 'text-size-adjust': 'auto', 'text-spacing-trim': 'normal',
    'text-underline-offset': 'auto', 'text-underline-position': 'auto', 'touch-action': 'auto',
    'transform-origin': '50% 50%', 'transition-behavior': 'normal', 'transition-delay': '0s',
    'transition-duration': '0s',
    'transition-property': 'all', 'transition-timing-function': 'ease', 'vertical-align': 'baseline',
    'view-transition-group': 'normal', 'white-space-collapse': 'collapse', 'will-change': 'auto', 'word-spacing': '0',
    'x': '0', 'y': '0', 'flex-line-count': '1', 'column-fill': 'balance', 'orphans': '2', 'widows': '2',
    '-internal-empty-line-height': 'normal', 'scroll-timeline-axis': 'block', 'view-timeline-axis': 'block',
    'view-timeline-inset': 'auto', 'timeline-trigger-activation-range-start': 'normal',
    'timeline-trigger-activation-range-end': 'normal', 'timeline-trigger-active-range-start': 'auto',
    'timeline-trigger-active-range-end': 'auto', 'timeline-trigger-source': 'auto', 'z-index': 'auto',
    '-webkit-box-ordinal-group': '1', 'zoom': '1', 'opacity': '1', 'flex-shrink': '1'}
for name in ('width', 'height', 'min-width', 'min-height', 'top', 'right', 'bottom', 'left', 'scroll-padding-top',
             'scroll-padding-right', 'scroll-padding-bottom', 'scroll-padding-left'):
    INITIAL[name] = 'auto'
# the same for all sides and corners
for a in ('top', 'right', 'bottom', 'left'):
    INITIAL |= {'margin-' + a: '0', 'padding-' + a: '0', f'border-{a}-width': 'medium', f'border-{a}-color': 'currentcolor',
                'scroll-margin-' + a: '0'}
    for b in ('left', 'right'):
        INITIAL |= {f'border-{a}-{b}-radius': '0', f'corner-{a}-{b}-shape': 'round'}
for a in ('outline-color', 'text-decoration-color', 'text-emphasis-color', '-webkit-text-fill-color',
          '-webkit-text-stroke-color', 'column-rule-color', 'row-rule-color'):
    INITIAL[a] = 'currentcolor'
for a in ('column', 'row'):
    INITIAL |= {a + '-rule-style': 'none', a + '-rule-width': 'medium'}
    for b in ('cap', 'junction'):
        INITIAL |= {f'{a}-rule-inset-{b}-{c}': '0' for c in ('start', 'end')}
INITIAL['outline-width'] = 'medium'

# further fields that belong to no property alone: group, name, type
EXTRA = [
    ('Base', 'Display', 'TDisplay'), ('Base', 'OriginalDisplay', 'TDisplay'), ('Base', 'StyleType', 'TPseudoId'),
    ('Base', 'PseudoElementStyles', 'TPseudoIdFlags'), ('Base', 'IsLink', 'Boolean'),
    ('Base', 'IsInBlockifyingDisplay', 'Boolean'), ('Base', 'IsInInlinifyingDisplay', 'Boolean'),
    ('Base', 'IsFlexOrGridItem', 'Boolean'), ('Base', 'IsEnsuredInDisplayNone', 'Boolean'), ('Base',
    'ForcesStackingContext', 'Boolean'),
    ('Base', 'HasAuthorBackground', 'Boolean'), ('Base', 'HasAuthorBorder', 'Boolean'),
    ('Base', 'HasAuthorBorderRadius', 'Boolean'),
    # what an animation changes from frame to frame, see blink.css_animations
    ('Base', 'AnimatedKinds', 'TAnimatedKinds'),
    ('Base', 'AllowsZIndex', 'Boolean'), ('Box', 'HasAutoZIndex', 'Boolean'),
    ('Rare', 'OutlineStyleIsAuto', 'Boolean'), ('Base', 'EffectiveAppearance', 'TAppearance'),
    ('Base', 'IgnoresOverflowForBaseline', 'Boolean'),
    ('Base', 'BaselineEdge', 'TBaselineEdge'),
    # of an element of svg: dominant-baseline, but for words that mean another one. kInvalid elsewhere
    ('Svg', 'CssDominantBaseline', 'TCSSValueID'),
    ('Inherited', 'EffectiveZoom', 'Single'), ('Inherited', 'IsInsideLink', 'Boolean'),
    # is it in something that has the looks of appearance: base-select?
    ('Inherited', 'InBaseAppearance', 'Boolean'),
    ('Inherited', 'DarkColorScheme', 'Boolean'), ('Inherited', 'CurrentColor', 'TColor'),
    # font-size: 1 to 8 for xx-small to xxx-large, else 0; the size before zoom and before a smallest one
    ('Font', 'FontKeywordSize', 'LongInt'), ('Font', 'FontSpecifiedSize', 'Single'),
    ('Font', 'FontIsAbsoluteSize', 'Boolean'),
    ('Text', 'TextDecorations', 'TAppliedTextDecorations')]

TYPES = {'keyword': 'TCSSValueID', 'length': 'TLength', 'number': 'Single', 'integer': 'LongInt', 'value': 'TCSSValue'}


# how the value is kept, or None if there is no field for it
def kind(p):
    if p['name'] in KINDS:
        return KINDS[p['name']]
    if not p['is_property'] or not p['on'] or p['surrogate_for'] or p['visited_property_for'] or p['alternative_of']:
        return None
    # those that go with the way that the text runs are set as others are
    if p['name'].startswith('-internal-') or group(p) and re.search('Block|Inline|Start|End', group(p)[1]):
        return None
    if p['name'] in KEYWORDS or p['field_template'] in ('keyword', 'keyword_custom'):
        return 'keyword'
    if p['field_template'] == '<length>':
        return 'length'
    if p['field_template'] == 'primitive':
        if p['type_name'] == 'float':
            return 'number'
        if p['type_name'] in ('int', 'short', 'unsigned', 'unsigned short', 'uint16_t'):
            return 'integer'
    return 'value'


def style_group(p):
    """what is mostly set together is together, so that styles can share it"""
    if p['name'].startswith('font-') or p['name'] in ('text-rendering', 'text-spacing-trim', '-webkit-font-smoothing'):
        return 'Font'
    g = p['field_group'] or ''
    if p['inherited']:
        return 'SvgText' if g.startswith('svginherited') else 'Inherited' if g in ('', 'inherited') else 'Text'
    if p['name'].startswith(('grid-', 'flex-', 'order', 'align-', 'justify-', 'column-', 'row-', '-webkit-box-')):
        return 'Items'
    if p['name'].startswith(('animation-', 'transition-', 'timeline-', 'scroll-', 'view-', 'interest-', 'offset-')):
        return 'Motion'
    if g.startswith('svg') and p['name'] not in ('opacity', 'transform', 'transform-origin'):
        return 'Svg'
    if p['name'].startswith(('background-', 'mask-', '-webkit-mask-', 'border-image-')):
        return 'Background'
    if g in ('', 'box', 'surround'):
        return {'': 'Base', 'box': 'Box', 'surround': 'Surround'}[g]
    return 'Rare'


# groups that styles share as long as nothing in them differs
GROUPS = ['Base', 'Box', 'Surround', 'Background', 'Items', 'Rare', 'Motion', 'Svg', 'Inherited', 'Font', 'Text', 'SvgText']
fields = {g: [] for g in GROUPS}
kept = {}
# where each one is kept, and by which name
for p in longhands:
    if kind(p):
        # two have names in Blink that are not made from their own
        name = p['name_for_methods'] if (p['name_for_methods'] or '').lower() in ('floating', 'fontsize') else None
        name = name or camel(p['name'].removeprefix('-'))
        kept[p['name']] = (style_group(p), name, kind(p))
        fields[style_group(p)].append((name, TYPES[kind(p)]))
for g, name, type_name in EXTRA:
    fields[g].append((name, type_name))
# the largest first, so that there are no holes
SIZES = ['TLength', 'TCSSValue', 'TAppliedTextDecorations', 'TColor', 'TPseudoIdFlags', 'Single', 'LongInt', 'TCSSValueID',
         'TDisplay', 'TPseudoId', 'TAppearance', 'TBaselineEdge',
         'TAnimatedKinds', 'Boolean']
out = HEAD % 'css_properties.json5'
out += 'type\n  TStyleGroupID = (\n' + listing(['k' + g for g in GROUPS]) + ');\n'
# a record for each group
for g in GROUPS:
    out += '\n  TStyle%sData = record\n' % g
    for t in SIZES:
        names = [n for n, t2 in fields[g] if t2 == t]
        if names:
            out += listing(names[:-1] + [f'{names[-1]}:~{t};']).replace('~', ' ') + '\n'
    out += '  end;\n  PStyle%sData = ^TStyle%sData;\n' % (g, g)
write('core/style/blink.computed_style_groups.inc', out)

# for each field a function that reads it and a procedure that sets it
out = HEAD % 'css_properties.json5'
body = HEAD % 'css_properties.json5'
for g in GROUPS:
    out += '    { %s }\n' % {'SvgText': 'inherited: of the lines and letters of SVG', 'Svg': 'of SVG'}.get(g, g.lower())
    for n, t in fields[g]:
        out += f'    function {n}: {t}; inline;\n    procedure Set{n}({"const " if t == "TLength" else ""}Value: {t});\n'
        # writing first makes a copy of the group if other styles share it
        body += (f'function TComputedStyle.{n}: {t};\nbegin\n  Result := PStyle{g}Data(FGroups[TStyleGroupID.k{g}].Data).{n};\nend;\n\n'
                 f'procedure TComputedStyle.Set{n}({"const " if t == "TLength" else ""}Value: {t});\nbegin\n'
                 f'  PStyle{g}Data(ForWriting(TStyleGroupID.k{g})).{n} := Value;\nend;\n\n')
write('core/style/blink.computed_style_accessors.inc', out)
write('core/style/blink.computed_style_accessors_impl.inc', body)

# so that groups can be copied and let go of without looking at each field
out = HEAD % 'css_properties.json5'
out += "const\n  kGroupSizes: array[TStyleGroupID] of LongInt = (\n"
out += listing([f'SizeOf(TStyle{g}Data)' for g in GROUPS]) + ');\n\n'
for name, t in (('Lengths', ['TLength']), ('Pointers', ['TCSSValue', 'TAppliedTextDecorations'])):
    out += '  { how many of these there are in each: they come first }\n' if name == 'Lengths' else ''
    out += '  kGroup%s: array[TStyleGroupID] of LongInt = (\n' % name
    out += listing([str(sum(t2 in t for n, t2 in fields[g])) for g in GROUPS]) + ');\n\n'
out += '  { by property; those before the first and those without a field are kNoField }\n'
out += '  kStyleFields: array[TCSSPropertyID.kInvalid..kLastLonghand] of TStyleField = (\n'
none = '    (Kind: TStyleFieldKind.kNoField; Group: TStyleGroupID.kBase; Offset: 0; Initial: nil)'
rows = [none, none]
# for each property where its field is and what is in it at the start
for p in longhands:
    if p['name'] not in kept:
        rows.append(none)
        continue
    g, n, k = kept[p['name']]
    initial = INITIAL.get(p['name'])
    if initial is None:
        default = p['default_value']
        # what is no CSS there is a name in C++
        if k == 'keyword' and isinstance(default, str) and '::' not in default and default != 'None':
            initial = default
        # 1.0f becomes 1.0
        elif k in ('number', 'integer'):
            initial = str(default).rstrip('fu')
        else:
            initial = 'none'
    rows.append(f'    (Kind: TStyleFieldKind.k{k.capitalize()}; Group: TStyleGroupID.k{g};\n'
                f'      Offset: LongInt(PtrUInt(@TStyle{g}Data(nil^).{n})); Initial: {quoted(initial)})')
out += ',\n'.join(rows) + ');\n'
write('core/style/blink.computed_style_fields.inc', out)

# --- the names of colours

# one name and one number on each line
colors = re.findall(r'^(\w+), 0x(\w{8})$', fetch('platform/color_data.gperf'), re.M)
out = HEAD % 'color_data.gperf'
out += 'const\n  { sorted by name }\n  kNamedColors: array[0..%d] of TNamedColor = (\n' % (len(colors) - 1)
out += listing(["(Name: '%s'; Value: $%s)" % (n, v.upper()) for n, v in sorted(colors)]) + ');\n'
write('platform/graphics/blink.color_names.inc', out)

# --- the style sheets of the browser itself

SHEETS = [
    # as Chromium for Linux puts them together
    ('kHTMLSheet', ['html/resources/html.css', 'html/resources/input_multiple_fields.css', 'html/resources/linux.css']),
    ('kQuirksSheet', ['html/resources/quirks.css']), ('kSVGSheet', ['css/svg.css']),
    ('kMathMLSheet', ['css/mathml.css']),
    ('kPseudoElementSheet', ['css/marker.css', 'css/scroll_marker.css', 'css/scroll_button.css']),
    ('kMediaControlsSheet', ['modules/media_controls/resources/mediaControls.css'])]

# a sheet names its pictures by where they lie, and nothing lies beside it here
def with_pictures(text, folder):
    """the pictures that a sheet names, in the sheet itself"""
    def data(match):
        picture = fetch(folder + '/' + match[1]).encode()
        return 'url(data:image/svg+xml;base64,' + base64.b64encode(picture).decode() + ')'
    return re.sub(r"url\('?((?:\w+/)?\w+\.svg)'?\)", data, text)


def path_of(sheet):
    return sheet if sheet.startswith('modules/') else 'core/' + sheet


# the parts of the browser that the sheets ask for
wanted = set()
out = """{ Made by tools/css.py from Chromium 150.0.7871.323, html/resources/*.css,
  css/*.css and mediaControls.css. Do not change it by hand. Comments and spaces were taken out, and pictures put in.
  html.css and quirks.css: Copyright (C) 2000-2003 Lars Knoll, 2003-2011 Apple
  Inc. svg.css: Copyright (C) 2005, 2006 Apple Computer, Inc. They are under
  the LGPL 2 or later, see licences/lgpl-2.txt. mathml.css: Copyright (C) 2014
  Google Inc. The others: Copyright 2009 Google Inc., 2014-2025 The Chromium
  Authors. BSD licence, see LICENSE. }
"""
lengths = []
for name, paths in SHEETS:
    # the folder from which its pictures are named
    folder = path_of(paths[0]).rsplit('/', 1)[0]
    text = with_pictures(' '.join(fetch(path_of(path)) for path in paths), folder)
    # comments go, all blanks become one, and none is needed around braces and semicolons
    text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
    text = ' '.join(text.split())
    text = re.sub(r' ?([{};]) ?', r'\1', text)
    wanted |= set(re.findall(r'blink-feature\((\w+)\)', text))
    pieces = [text[i:i + 100] for i in range(0, len(text), 100)]
    out += '\nconst\n  %sText: array[0..%d] of PAnsiChar = (\n' % (name, len(pieces) - 1)
    out += ',\n'.join("    '" + piece.replace("'", "''") + "'" for piece in pieces) + ');\n'
write('core/css/blink.css_default_style_sheets.inc', out)

# --- the kinds of numbering that the browser knows

# these are written into a file of C++, not into a sheet
rules = re.findall(r'ua_rules.Set\((?:AtomicString\("([\w-]+)"\)|keywords::k(\w+)), R"CSS\((.*?)\)CSS"\);',
                   fetch('core/css/ua_counter_style_map.cc'), re.S)
out = HEAD % 'ua_counter_style_map.cc'
out += 'const\n  kUACounterStyles: array[0..%d] of TUACounterStyle = (\n' % (len(rules) - 1)
rows = []
# some are named by a text, others by a word of CSS: kLowerRoman is lower-roman
for name, keyword, text in rules:
    # a quotation mark of the other kind means the same, and needs no doubling in Pascal
    name = name or re.sub(r'(?<!^)([A-Z])', r'-\1', keyword).lower()
    text = ' '.join(text.split()).replace("'", '"')
    # the last one has no + behind it
    lines = [f"    (Name: '{name}'; Text:"] + [f"      '{text[i:i + 100]}' +" for i in range(0, len(text), 100)]
    rows.append('\n'.join(lines)[:-2] + ')')
out += ',\n'.join(rows) + ');\n'
write('core/css/blink.ua_counter_styles.inc', out)

out = HEAD % 'runtime_enabled_features.json5'
# only what the sheets ask for; there are several hundred
features = sorted(f for f in wanted if is_on(f))
out += 'const\n  { those that the style sheets of the browser ask for, and that are on }\n'
out += '  kBlinkFeatures: array[0..%d] of PWideChar = (\n' % (len(features) - 1)
out += listing([quoted(f) for f in features]) + ');\n'
write('core/css/parser/blink.blink_features.inc', out)

finish("The lists of CSS's names are Chromium's.")
