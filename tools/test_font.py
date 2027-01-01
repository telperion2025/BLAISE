#!/usr/bin/env python3
"""test_font.py - make tests/font_data.inc: a font with boxes for letters, another
one of which the weight and the width can be set, and what HarfBuzz makes of
texts in them:  tools/test_font.py [--check]
With --check it only says whether they are still the same. It needs
fonttools 4.69.1, uharfbuzz 0.54.1 (HarfBuzz 14.2.0) and freetype-py 2.5.1 (pip install).
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import io, os, sys, textwrap
import freetype, uharfbuzz
from fontTools.feaLib.builder import addOpenTypeFeaturesFromString
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import newTable
from fontTools.ttLib.tables import otTables
from fontTools.ttLib.tables.TupleVariation import TupleVariation
from fontTools.varLib.varStore import OnlineVarStoreBuilder

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = ROOT + '/tests/font_data.inc'

# name, character, width, height
BOXES = [('space', 0x20, 250, 0), ('A', 0x41, 700, 700), ('V', 0x56, 680, 700), ('f', 0x66, 300, 720),
         ('i', 0x69, 240, 690), ('e', 0x65, 440, 460), ('one', 0x31, 500, 660), ('two', 0x32, 500, 670),
         ('fraction', 0x2044, 160, 660), ('acute', 0x301, 0, 640), ('dotbelow', 0x323, 0, 0),
         ('dottedcircle', 0x25CC, 560, 500), ('zwj', 0x200D, 0, 0), ('zwnj', 0x200C, 0, 0),
         ('beh', 0x628, 900, 300), ('alef', 0x627, 230, 700), ('lam', 0x644, 600, 710), ('fatha', 0x64E, 0, 860),
         ('ka', 0x915, 760, 620), ('ra', 0x930, 420, 610), ('ssa', 0x937, 640, 630), ('virama', 0x94D, 0, 0),
         ('signi', 0x93F, 260, 800), ('signaa', 0x93E, 250, 620), ('gaL', 0x1100, 900, 800), ('aV', 0x1161, 300, 800),
         ('gakT', 0x11A8, 0, 200), ('ga', 0xAC00, 920, 810), ('u5b57', 0x5B57, 1000, 880),
         ('u1f468', 0x1F468, 1200, 900), ('u1f467', 0x1F467, 1210, 900)]
# without a character of their own
MORE = [('fi', 560, 720), ('one.numr', 300, 700), ('two.dnom', 310, 300), ('A.sc', 500, 500), ('V.sc', 480, 500),
        ('beh.init', 310, 310), ('beh.medi', 320, 320), ('beh.fina', 910, 330), ('alef.fina', 240, 720),
        ('lam.init', 250, 730), ('lam.medi', 260, 740), ('lam.fina', 610, 750), ('lamalef', 620, 760),
        ('kssa', 800, 640), ('ka.half', 420, 640), ('reph', 0, 900), ('gaL.l', 500, 800), ('aV.v', 400, 800),
        ('gakT.t', 0, 210), ('family', 1300, 910), ('fraction.vert', 170, 200)]

FEATURES = '''
languagesystem DFLT dflt; languagesystem latn dflt; languagesystem latn TRK; languagesystem arab dflt;
languagesystem dev2 dflt; languagesystem hang dflt;
feature liga { script latn; language dflt; sub f i by fi; language TRK exclude_dflt; sub f i by f i; } liga;
feature numr { sub one by one.numr; } numr;
feature dnom { sub two by two.dnom; } dnom;
feature smcp { sub [A V] by [A.sc V.sc]; } smcp;
feature vert { sub fraction by fraction.vert; } vert;
feature ccmp { sub u1f468 zwj u1f467 by family; } ccmp;
feature init { script arab; sub [beh lam] by [beh.init lam.init]; } init;
feature medi { script arab; sub [beh lam] by [beh.medi lam.medi]; } medi;
feature fina { script arab; sub [beh lam alef] by [beh.fina lam.fina alef.fina]; } fina;
feature rlig { script arab; lookupflag IgnoreMarks; sub lam.init alef.fina by lamalef; } rlig;
feature akhn { script dev2; sub ka virama ssa by kssa; } akhn;
feature rphf { script dev2; sub ra virama by reph; } rphf;
feature half { script dev2; sub ka virama by ka.half; } half;
feature ljmo { script hang; sub gaL by gaL.l; } ljmo;
feature vjmo { script hang; sub aV by aV.v; } vjmo;
feature tjmo { script hang; sub gakT by gakT.t; } tjmo;
markClass [acute] <anchor -20 480> @ABOVE;
markClass [fatha] <anchor -10 600> @ABOVE;
markClass [dotbelow] <anchor -30 -10> @BELOW;
markClass [reph] <anchor 0 640> @ABOVE;
feature kern { pos A V -80; pos V A -75; pos [A.sc V.sc] [A.sc V.sc] -33; } kern;
feature mark {
  pos base [A V e] <anchor 350 700> mark @ABOVE <anchor 340 0> mark @BELOW;
  pos base [beh beh.init beh.medi beh.fina ka ssa kssa] <anchor 200 520> mark @ABOVE;
  pos ligature lamalef <anchor 400 770> mark @ABOVE ligComponent <anchor 100 765> mark @ABOVE;
} mark;
feature mkmk { markClass [acute] <anchor -20 480> @TOP; pos mark acute <anchor -20 830> mark @TOP; } mkmk;
'''.replace("sub f i by f i;", "sub f by f;")

# text, direction, script, language, size, features
CASES = [
    ('AVAVA', '', '', '', 1000, ''), ('AVAVA', '', '', '', 1000, '-kern'), ('AVA', '', '', '', 16 * 65536, ''),
    ('AVA', '', '', '', 1000, 'smcp'), ('AVAV', '', '', '', 1000, 'smcp[1:3]'), ('fie fi', '', '', '', 1000, ''),
    ('fi', '', '', 'tr', 1000, ''), ('f\u200ci', '', '', '', 1000, ''), ('f\u200di', '', '', '', 1000, ''),
    ('1\u20442', '', '', '', 1000, ''), ('A1\u204422', '', '', '', 1000, ''),
    ('A\u0301', '', '', '', 1000, ''), ('A\u0301\u0301V', '', '', '', 1000, ''), ('A\u0301\u0323', '', '', '', 1000, ''),
    ('\u00e9', '', '', '', 1000, ''), ('\u0301e', '', '', '', 1000, ''), ('AV', 'rtl', '', '', 1000, ''),
    ('A\u2044V', 'ttb', '', '', 1000, ''), ('A\U0001F600V', '', '', '', 1000, ''),
    ('\u0628\u0628\u0628', '', '', '', 1000, ''), ('\u0628\u0627\u0628', '', '', '', 1000, ''),
    ('\u0628\u200d', '', '', '', 1000, ''), ('\u0628\u064e\u0628\u064e', '', '', '', 1000, ''),
    ('\u0644\u0627', '', '', '', 1000, ''), ('\u0644\u064e\u0627\u064e', '', '', '', 1000, ''),
    ('\u0628\u0644\u0627', '', '', '', 1000, ''),
    ('\u0915\u093f', '', '', '', 1000, ''), ('\u0915\u094d\u0937\u093f', '', '', '', 1000, ''),
    ('\u0930\u094d\u0915\u093e', '', '', '', 1000, ''), ('\u0915\u094d\u0915\u093f', '', '', '', 1000, ''),
    ('\u0915\u094d\u200c\u0937', '', '', '', 1000, ''), ('\u093f', '', '', '', 1000, ''),
    ('\u0930\u094d\u0915\u094d\u0937\u093f', '', '', '', 1000, ''),
    ('\uac00', '', '', '', 1000, ''), ('\u1100\u1161', '', '', '', 1000, ''),
    ('\u1100\u1161\u11a8', '', '', '', 1000, ''), ('\uac01', '', '', '', 1000, ''),
    ('\U0001F468\u200d\U0001F467', '', '', '', 1000, ''), ('\u5b57\u5b57', 'ttb', '', '', 1000, ''),
]


def box(width, height):
    # a box; TrueType wants the points clockwise
    pen = TTGlyphPen(None)
    if height:
        pen.moveTo((20, -10))
        pen.lineTo((20, height))
        # a mark has no width, but its box needs one
        pen.lineTo((max(width, 60) - 20, height))
        pen.lineTo((max(width, 60) - 20, -10))
        pen.closePath()
    return pen.glyph()


def make_font():
    # 1000 units to the em
    builder = FontBuilder(1000, isTTF=True)
    # stands for what the font does not have
    glyphs = {'.notdef': box(500, 700)}
    widths = {'.notdef': 500}
    for name, _, width, height in BOXES:
        glyphs[name], widths[name] = box(width, height), width
    for name, width, height in MORE:
        glyphs[name], widths[name] = box(width, height), width
    # only curves, and no point on them: TrueType puts them in the middle
    pen = TTGlyphPen(None)
    pen.qCurveTo((30, 0), (30, 500), (530, 500), (530, 0), None)
    pen.closePath()
    glyphs['o'], widths['o'] = pen.glyph(), 560
    # two glyphs in one, the second half as big
    pen = TTGlyphPen(glyphs)
    pen.addComponent('o', (1, 0, 0, 1, 0, 0))
    pen.addComponent('A', (0.5, 0, 0, 0.5, 100, 520))
    glyphs['oacute'], widths['oacute'] = pen.glyph(), 560
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap({code: name for name, code, _, _ in BOXES} | {0x6F: 'o', 0xF3: 'oacute'})
    builder.setupGlyf(glyphs)
    table = builder.font['glyf']
    builder.setupHorizontalMetrics({n: (w, getattr(table[n], 'xMin', 0) if table[n].numberOfContours else 0)
                                    for n, w in widths.items()})
    builder.setupHorizontalHeader(ascent=900, descent=-250, lineGap=30)
    builder.setupNameTable({'familyName': 'Blaise Test', 'styleName': 'Regular'})
    builder.setupOS2(sTypoAscender=800, sTypoDescender=-200, sTypoLineGap=90, usWinAscent=950, usWinDescent=260,
                     sxHeight=460, sCapHeight=700, yStrikeoutPosition=300, yStrikeoutSize=50)
    builder.setupPost(underlinePosition=-100, underlineThickness=60, keepGlyphNames=False)
    # the rules above, as fonttools puts them into tables
    addOpenTypeFeaturesFromString(builder.font, FEATURES)
    # the same bytes each time
    builder.font['head'].created = builder.font['head'].modified = 0
    builder.font.recalcTimestamp = False
    out = io.BytesIO()
    builder.save(out)
    return out.getvalue()


VARIABLE_FEATURES = '''
languagesystem DFLT dflt; languagesystem latn dflt;
conditionset heavy { wght 700 900; } heavy;
variation rvrn heavy { sub V by V.heavy; } rvrn;
markClass acute <anchor (wght=400:0 wght=900:-40) 480> @ABOVE;
feature kern { pos A V (wght=100:-40 wght=400:-80 wght=900:-200); pos V A <0 0 (wdth=50:-30 wdth=100:-70) 0>; } kern;
feature mark { pos base A <anchor (wght=400:350 wght=900:420) (wght=400:700 wght=900:760)> mark @ABOVE; } mark;
'''

HEAVY, LIGHT, WIDE, BOTH = ({'wght': (0, 1, 1)}, {'wght': (-1, -1, 0)}, {'wdth': (0, 1, 1)},
                            {'wght': (0, 1, 1), 'wdth': (0, 1, 1)})
# only in the middle
SOME = {'wght': (0.25, 0.5, 0.75)}


def make_variable_font():
    builder = FontBuilder(1000, isTTF=True)
    glyphs = {'.notdef': box(500, 700), 'A': box(700, 700), 'V': box(680, 700), 'V.heavy': box(690, 710),
              # nothing in it differs with the weight but its place
              'acute': box(0, 640)}
    # eight points, of which two are not on the curve
    pen = TTGlyphPen(None)
    pen.moveTo((30, 0))
    pen.lineTo((30, 300))
    pen.qCurveTo((30, 500), (230, 500))
    pen.lineTo((330, 500))
    pen.qCurveTo((530, 500), (530, 300))
    pen.lineTo((530, 0))
    pen.closePath()
    glyphs['o'] = pen.glyph()
    pen = TTGlyphPen(glyphs)
    pen.addComponent('o', (1, 0, 0, 1, 0, 0))
    pen.addComponent('A', (0.5, 0, 0, 0.5, 100, 520))
    glyphs['oacute'] = pen.glyph()
    widths = {'.notdef': 500, 'A': 700, 'V': 680, 'V.heavy': 690, 'acute': 0, 'o': 560, 'oacute': 560}
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap({0x41: 'A', 0x56: 'V', 0x301: 'acute', 0x6F: 'o', 0xF3: 'oacute'})
    builder.setupGlyf(glyphs)
    table = builder.font['glyf']
    builder.setupHorizontalMetrics({n: (w, getattr(table[n], 'xMin', 0)) for n, w in widths.items()})
    builder.setupHorizontalHeader(ascent=900, descent=-250, lineGap=30)
    builder.setupNameTable({'familyName': 'Blaise Variable Test', 'styleName': 'Regular'})
    builder.setupOS2(sTypoAscender=800, sTypoDescender=-200, sTypoLineGap=90, usWinAscent=950, usWinDescent=260,
                     sxHeight=460, sCapHeight=700, yStrikeoutPosition=300, yStrikeoutSize=50)
    builder.setupPost(underlinePosition=-100, underlineThickness=60, keepGlyphNames=False)
    builder.setupFvar([('wght', 100, 400, 900, 'Weight'), ('wdth', 50, 100, 200, 'Width')],
                      [{'stylename': 'Black Wide', 'location': {'wght': 900, 'wdth': 200}}])
    # bends the scale: half way to the heaviest already counts for more
    avar = newTable('avar')
    avar.segments = {'wght': {-1: -1, 0: 0, 0.5: 0.625, 1: 1}, 'wdth': {-1: -1, 0: 0, 1: 1}}
    builder.font['avar'] = avar
    # of the four points behind those of the glyph only the second moves: the end of the glyph
    boxed = [(0, 0), (0, 0), (60, 0), (60, 0), (0, 0), (80, 0), (0, 0), (0, 0)]
    builder.setupGvar({
        '.notdef': [], 'V': [], 'V.heavy': [], 'acute': [],
        'A': [TupleVariation(HEAVY, boxed), TupleVariation(LIGHT, [(-x // 2, y) for x, y in boxed]),
              TupleVariation(WIDE, [(x * 3, y) for x, y in boxed]), TupleVariation(BOTH, [(7, 5)] * 4 + [(0, 0)] * 4)],
        # those that are None move with the others of their contour
        'o': [TupleVariation(HEAVY, [(-10, 0), None, None, (31, 45), None, None, None, (77, 3), (0, 0), (90, 0), (0, 0),
                                     (0, 0)]),
              TupleVariation(WIDE, [None, None, (0, 0), None, None, (301, -20), None, None, (0, 0), (310, 0), (0, 0),
                                    (0, 0)]),
              TupleVariation(SOME, [None, (3, 17)] + [None] * 6 + [None, None, None, None])],
        'oacute': [TupleVariation(HEAVY, [(0, 0), (21, 33), (0, 0), (90, 0), (0, 0), (0, 0)])]})
    addOpenTypeFeaturesFromString(builder.font, VARIABLE_FEATURES)
    # how far the widths change, and how far numbers for the whole font do
    for tag in 'HVAR', 'MVAR':
        store = OnlineVarStoreBuilder(['wght', 'wdth'])
        store.setSupports([HEAVY, LIGHT, WIDE])
        # both tables are built in the same way
        table = builder.font[tag] = newTable(tag)
        table.table = made = getattr(otTables, tag)()
        made.Version = 0x00010000
        if tag == 'HVAR':
            made.AdvWidthMap = otTables.VarIdxMap()
            made.AdvWidthMap.mapping = {n: store.storeDeltas({'A': [80, -40, 240], 'o': [90, 0, 310],
                                                             'oacute': [90, 0, 310]}.get(n, [0, 0, 0])) for n in glyphs}
            made.LsbMap = made.RsbMap = None
        else:
            made.Reserved, made.ValueRecordSize, made.ValueRecord = 0, 8, []
            for name, deltas in (('hasc', [20, 0, 0]), ('undo', [-15, 5, 0]), ('unds', [30, -20, 0]), ('xhgt', [44, 0, 0])):
                record = otTables.MetricsValueRecord()
                record.ValueTag, record.VarIdx = name, store.storeDeltas(deltas)
                made.ValueRecord.append(record)
            made.ValueRecordCount = len(made.ValueRecord)
        made.VarStore = store.finish()
    builder.font['head'].created = builder.font['head'].modified = 0
    builder.font.recalcTimestamp = False
    out = io.BytesIO()
    builder.save(out)
    return out.getvalue()


# text, weight, width, size
VARIABLE_CASES = [('AVA', 400, 100, 1000), ('AVA', 900, 100, 1000), ('AVA', 650, 100, 1000), ('AVA', 250, 50, 1000),
                  ('AVA', 650, 150, 16 * 65536), ('A\u0301', 400, 100, 1000), ('A\u0301', 720, 100, 16 * 65536),
                  ('o\u00f3V', 612, 133, 16 * 65536)]


# by HarfBuzz itself, at this weight and width
def shape_variable(face, case):
    text, weight, width, size = case
    buffer = uharfbuzz.Buffer()
    buffer.add_str(text)
    buffer.guess_segment_properties()
    font = uharfbuzz.Font(face)
    # how many units the em has in the answer
    font.scale = (size, size)
    font.set_variations({'wght': weight, 'wdth': width})
    uharfbuzz.shape(font, buffer, {}, shapers=['ot'])
    return shown(buffer)


# glyph, weight, width, size
OUTLINES = [(1, 400, 100, 1000), (1, 900, 100, 1000), (1, 250, 100, 1000), (1, 650, 150, 16), (5, 900, 100, 1000),
            (5, 400, 170, 1000), (5, 640, 121, 17), (6, 900, 100, 1000), (6, 640, 121, 17)]


def outline(data, case):
    """what FreeType makes of it, in 64ths of a pixel: the points, each with 1 if it is on the curve"""
    glyph, weight, width, size = case
    face = freetype.Face(io.BytesIO(data))
    face.set_var_design_coords([weight, width])
    face.set_char_size(size * 64)
    face.load_glyph(glyph, freetype.FT_LOAD_NO_HINTING | freetype.FT_LOAD_NO_BITMAP)
    return ' '.join(f'{x},{y},{t & 1}' for (x, y), t in zip(face.glyph.outline.points, face.glyph.outline.tags))


# for each glyph: its number, where in the text it comes from, how far aside, and how far to the next
def shown(buffer):
    return '|'.join(f'{i.codepoint},{i.cluster},{p.x_offset},{p.y_offset},{p.x_advance},{p.y_advance}'
                    for i, p in zip(buffer.glyph_infos, buffer.glyph_positions))


def shape(face, case):
    text, direction, script, language, size, features = case
    buffer = uharfbuzz.Buffer()
    buffer.add_str(text)
    if direction:
        buffer.direction = direction
    # what is not given it finds out from the text
    buffer.guess_segment_properties()
    if language:
        buffer.language = language
    font = uharfbuzz.Font(face)
    font.scale = (size, size)
    chosen = {}
    if features:
        # -kern, or smcp[1:3] for a part of the text
        tag, _, part = features.lstrip('-').partition('[')
        value = not features.startswith('-')
        chosen[tag] = [(*map(int, part[:-1].split(':')), int(value))] if part else value
    uharfbuzz.shape(font, buffer, chosen, shapers=['ot'])
    return shown(buffer)


# a font as numbers in Pascal
def bytes_of(name, data):
    return ([f'  {name}: array[0..{len(data) - 1}] of Byte = ('] +
            textwrap.wrap(', '.join(map(str, data)), 116, initial_indent='    ', subsequent_indent='    ') + ['  );'])


def main():
    data = make_font()
    lines = ['{ Made by tools/test_font.py; do not edit. A font with boxes for letters, and what HarfBuzz makes',
             '  of texts in it. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }']
    lines += bytes_of('kTestFont', data)
    lines += [f'  kShapingCases: array[0..{len(CASES) - 1}] of TShapingCase = (']
    face = uharfbuzz.Face(data)
    for n, case in enumerate(CASES):
        text, direction, _, language, size, features = case
        glyphs = shape(face, case)
        # lines must not get too long
        parts = [glyphs[i:i + 100] for i in range(0, len(glyphs), 100)]
        lines.append(f"    (Text: '{','.join('%X' % ord(c) for c in text)}'; Direction: '{direction}'; "
                     f"Language: '{language}'; Size: {size}; Features: '{features}';")
        lines.append('      Glyphs: ' + ' +\n        '.join(f"'{p}'" for p in parts) + ')' + ',' * (n < len(CASES) - 1))
    lines.append('  );')
    data = make_variable_font()
    face = uharfbuzz.Face(data)
    lines += bytes_of('kVariableFont', data)
    lines.append(f'  kVariableShapingCases: array[0..{len(VARIABLE_CASES) - 1}] of TVariableCase = (')
    for n, case in enumerate(VARIABLE_CASES):
        text, weight, width, size = case
        lines.append(f"    (Text: '{','.join('%X' % ord(c) for c in text)}'; Glyph: 0; Weight: {weight}; Width: {width}; "
                     f"Size: {size};")
        lines.append(f"      Expected: '{shape_variable(face, case)}')" + ',' * (n < len(VARIABLE_CASES) - 1))
    lines += ['  );', f'  kVariableOutlines: array[0..{len(OUTLINES) - 1}] of TVariableCase = (']
    for n, case in enumerate(OUTLINES):
        points = outline(data, case)
        parts = [points[i:i + 100] for i in range(0, len(points), 100)]
        lines.append("    (Text: ''; Glyph: %d; Weight: %d; Width: %d; Size: %d;" % case)
        lines.append('      Expected: ' + ' +\n        '.join(f"'{p}'" for p in parts) + ')' + ',' * (n < len(OUTLINES) - 1))
    text = '\n'.join(lines) + '\n  );\n'
    if '--check' in sys.argv:
        with open(TARGET, encoding='utf-8') as file:
            if file.read() != text:
                sys.exit(TARGET + ' is not what tools/test_font.py gives')
        return
    with open(TARGET, 'w', encoding='utf-8') as file:
        file.write(text)


main()
