#!/usr/bin/env python3
"""cff_test_font.py - make tests/cff_font_data.inc: three small fonts with CFF
and CFF2 outlines and what FreeType draws for their glyphs:
tools/cff_test_font.py [--check]
With --check it only says whether they are still the same. It needs
fonttools 4.69.1 and freetype-py 2.5.1 (pip install).
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import io, os, sys, textwrap
import freetype
from fontTools.cffLib import FDArrayIndex, FDSelect, FontDict, PrivateDict, SubrsIndex
from fontTools.fontBuilder import FontBuilder
from fontTools.misc.psCharStrings import T2CharString

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TARGET = ROOT + '/tests/cff_font_data.inc'

# what a subroutine is called by: its number less 107
SUBROUTINES = ['50 60 70 -80 90 100 rrcurveto return', '-30 hlineto -106 callgsubr return']
GLOBAL_SUBROUTINES = ['10 20 rlineto return', '-107 callgsubr 33 vlineto return']

# the first number of some is the width
NAMED = {
    '.notdef': '500 0 hmoveto 400 hlineto 700 vlineto -400 hlineto endchar',
    'A': '20 -10 rmoveto 660 710 -660 hlineto endchar',
    'acute': '120 480 rmoveto 100 160 rlineto -60 20 rlineto -80 -170 rlineto endchar',
    # a letter that is put together of the two above
    'Aacute': '700 210 170 65 194 endchar',
    'lines': '12 30 40 rmoveto 100 0 20 200 -50 70.5 rlineto 60 -70 80 -90 hlineto 11 22 -33 44 -55 vlineto '
             '300 vmoveto 90 90 -90 vlineto 200 hmoveto 60 25 -90 hlineto endchar',
    'curves': '50 60 rmoveto 10 90 40 50 80 5 -20 30 60 70 25 -5 rrcurveto '
              '15 35 45 25 -65 30 75 -85 95 rcurveline 5 -10 20 -20 7 80 9 60 11 -30 rlinecurve endchar',
    'level': '100 100 rmoveto 13 60 30 40 50 20 -10 70 25 hhcurveto 17 60 30 40 50 -20 -10 70 25 vvcurveto endchar',
    'round': '300 hmoveto 60 40 30 50 hvcurveto 50 -40 30 -60 vhcurveto -60 -40 -30 -50 -50 40 -30 60 5 hvcurveto '
             '200 vmoveto 60 40 30 50 -20 10 30 -7 hvcurveto 10 vmoveto 60 40 30 50 6 vhcurveto endchar',
    'flex': '40 300 rmoveto 50 0 40 20 30 5 40 -5 50 -20 60 0 50 flex 20 30 40 25 10 20 30 hflex '
            '10 5 40 20 30 25 35 40 -20 15 hflex1 9 8 40 20 30 25 35 40 -20 15 77 flex1 '
            '1 8 4 20 3 25 3 40 -2 15 77 flex1 endchar',
    'hints': '-20 10 400 20 hstemhm 30 40 200 50 100 60 vstemhm hintmask 11111000 50 50 rmoveto 300 hlineto '
             'cntrmask 10000000 400 vlineto hintmask 01000000 -300 hlineto endchar',
    'more_hints': '600 10 20 30 40 50 60 70 80 hstemhm 1 2 3 4 5 6 7 8 9 10 hintmask 1010101010000000 '
                  '50 hmoveto 30 60 rlineto 40 -10 hlineto endchar',
    'called': '100 100 rmoveto -107 callsubr -106 callsubr 700 3 div hlineto endchar',
    # a contour without a move, one of only a point, one that ends where it began, and points that are there twice
    'odd': '100 hlineto 80 vlineto 200 200 rmoveto 5 5 rmoveto 90 0 0 80 -90 0 0 -80 rlineto 40 50 rmoveto '
           '0 0 30 0 0 0 0 60 rlineto endchar',
    'fractions': '10.25 20.75 rmoveto 100.125 -3.0625 7.5 88.875 rlineto -0.25 40.5 -30.125 22.375 -60.625 1.5 '
                 'rrcurveto endchar',
    'empty': '250 endchar',
}
# which character shows which glyph
CODES = {0x41: 'A', 0xC1: 'Aacute', 0x301: 'acute'}

CID = {'.notdef': NAMED['.notdef'], 'cid00001': NAMED['curves'], 'cid00002': NAMED['called'],
       'cid00003': NAMED['round'], 'cid00004': NAMED['flex'], 'cid00005': NAMED['called']}
# which of the four parts of the font a glyph is in
PARTS = [0, 0, 1, 1, 2, 3]
# how each part makes points from its numbers, if not in the usual way
MATRICES = [None, [0.0005, 0, 0, 0.0005, 0, 0], [0.001, 0.0001, 0.00025, 0.0012, 0, 0],
            [0.001, 0, 0, 0.001, 0.03, -0.04]]

VARIED = {
    '.notdef': '0 hmoveto 400 hlineto 700 vlineto -400 hlineto',
    # each number, what is added to it if the font is heavy, light, or half heavy, and how many numbers
    'A': '20 -10 -8 4 2 0 0 0 2 blend rmoveto 660 710 80 -40 3 20 0 -5 2 blend -660 -80 40 -3 1 blend hlineto',
    'o': '300 -20 11.5 0 1 blend hmoveto 60 40 30 50 9 -9 1 8 -8 2 7 -7 3 6 -6 4 4 blend hvcurveto '
         '50 -40 30 -60 vhcurveto -107 callsubr',
    'late': '0 vsindex 100 200 30 0 0 1 blend rmoveto -107 callsubr -107 callgsubr',
}
# for which weights each of the changes counts, and how much
HEAVY, LIGHT, HALF = {'wght': (0, 1, 1)}, {'wght': (-1, -1, 0)}, {'wght': (0, 0.5, 1)}


# words, numbers and the bits behind the masks, as fonttools wants them
def program(text):
    out = []
    words = iter(text.split())
    for word in words:
        if word in ('hintmask', 'cntrmask'):
            # bits by eights into bytes
            bits = next(words)
            out += [word, bytes(int(bits[i:i + 8], 2) for i in range(0, len(bits), 8))]
        # a name of a command, also one that ends with a 1
        elif word[-1].isalpha() or word[-1] == '1' and word[0].isalpha():
            out.append(word)
        else:
            out.append(float(word) if '.' in word else int(word))
    return out


def charstrings(texts):
    return {name: T2CharString(program=program(text)) for name, text in texts.items()}


def subroutines(texts, private, common):
    index = SubrsIndex()
    for text in texts:
        index.append(T2CharString(program=program(text), private=private, globalSubrs=common))
    return index


# all that a font needs besides the outlines
def begin(names, codes, family):
    builder = FontBuilder(1000, isTTF=False)
    builder.setupGlyphOrder(list(names))
    builder.setupCharacterMap(codes)
    builder.setupHorizontalMetrics({name: (600, 0) for name in names})
    builder.setupHorizontalHeader(ascent=900, descent=-250)
    builder.setupNameTable({'familyName': family, 'styleName': 'Regular'})
    builder.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=950, usWinDescent=260)
    return builder


def finish(builder):
    builder.setupPost(keepGlyphNames=False)
    # the same bytes each time
    builder.font['head'].created = builder.font['head'].modified = 0
    builder.font.recalcTimestamp = builder.font.recalcBBoxes = False
    out = io.BytesIO()
    builder.save(out)
    return out.getvalue()


def make_named():
    builder = begin(NAMED, CODES, 'Blaise CFF Test')
    builder.setupCFF('BlaiseCFF', {}, charstrings(NAMED), {})
    # the subroutines are not among what fonttools can be given at once
    top = builder.font['CFF '].cff.topDictIndex[0]
    for item in subroutines(GLOBAL_SUBROUTINES, top.Private, top.GlobalSubrs):
        top.GlobalSubrs.append(item)
    top.Private.Subrs = subroutines(SUBROUTINES, top.Private, top.GlobalSubrs)
    return finish(builder)


def make_cid():
    """with several parts, each with its own subroutines and its own matrix"""
    builder = begin(CID, {0x41 + i: name for i, name in enumerate(list(CID)[1:])}, 'Blaise CID Test')
    builder.setupCFF('BlaiseCID', {}, charstrings(CID), {})
    top = builder.font['CFF '].cff.topDictIndex[0]
    for item in subroutines(GLOBAL_SUBROUTINES, top.Private, top.GlobalSubrs):
        top.GlobalSubrs.append(item)
    # this makes it a font whose glyphs have numbers instead of names
    top.ROS = ('Adobe', 'Identity', 0)
    top.CIDCount = len(CID)
    parts = FDArrayIndex()
    parts.strings, parts.GlobalSubrs = None, top.GlobalSubrs
    for number, matrix in enumerate(MATRICES):
        part = FontDict()
        part.FontName = f'Part{number}'
        part.Private = PrivateDict()
        # in the second part they are in another order
        part.Private.Subrs = subroutines(SUBROUTINES[:1] * 2 if number == 1 else SUBROUTINES, part.Private,
                                         top.GlobalSubrs)
        if matrix:
            part.FontMatrix = matrix
        parts.append(part)
    # the matrices of the parts are to be used alone
    del top.Private, top.FontMatrix
    top.FDArray = top.CharStrings.fdArray = parts
    top.FDSelect = top.CharStrings.fdSelect = FDSelect()
    top.FDSelect.gidArray = PARTS
    top.CharStrings.private = None
    # for each glyph the part whose subroutines it uses
    for name, part in zip(CID, PARTS):
        code = top.CharStrings[name]
        code.private, code.fdSelectIndex = parts[part].Private, part
    return finish(builder)


def make_varied():
    builder = begin(VARIED, {0x41: 'A', 0x6F: 'o'}, 'Blaise CFF2 Test')
    builder.setupFvar([('wght', 100, 400, 900, 'Weight')],
                      [{'stylename': 'Light', 'location': {'wght': 200}},
                       {'stylename': 'Regular', 'location': {'wght': 400}},
                       {'stylename': 'Bold', 'location': {'wght': 700}}])
    builder.setupCFF2(charstrings(VARIED), regions=[HEAVY, LIGHT, HALF])
    table = builder.font['CFF2'].cff
    private = table.topDictIndex[0].FDArray[0].Private
    # with numbers that change with the weight
    table.GlobalSubrs.append(T2CharString(program=program('10 20 40 0 0 5 5 5 2 blend rlineto'), private=private))
    private.Subrs = subroutines(['50 60 70 -80 90 100 12 -12 6 1 blend rrcurveto'], private, table.GlobalSubrs)
    return finish(builder)


# weight, size
PLAIN = [(0, 1000), (0, 13), (0, 7)]
WEIGHTS = [(400, 1000), (900, 1000), (100, 13), (650, 1000), (777, 17)]
FONTS = [('kNamedCffFont', make_named, NAMED, PLAIN), ('kCidCffFont', make_cid, CID, PLAIN),
         ('kVariedCffFont', make_varied, VARIED, WEIGHTS)]


def outline(data, glyph, weight, size):
    """what FreeType makes of it, in 64ths of a pixel: the points, each with 1 if it is on the curve"""
    face = freetype.Face(io.BytesIO(data))
    if weight:
        # for the font that can be of any weight
        face.set_var_design_coords([weight])
    face.set_char_size(size * 64)
    # the points as they are in the font, not moved to fit the pixels
    face.load_glyph(glyph, freetype.FT_LOAD_NO_HINTING | freetype.FT_LOAD_NO_BITMAP)
    return ' '.join(f'{x},{y},{t & 1}' for (x, y), t in zip(face.glyph.outline.points, face.glyph.outline.tags))


def main():
    lines = ['{ Made by tools/cff_test_font.py; do not edit. Three fonts, and what FreeType draws for their glyphs.',
             '  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }']
    cases = []
    for number, (name, make, glyphs, looks) in enumerate(FONTS):
        data = make()
        lines += [f'  {name}: array[0..{len(data) - 1}] of Byte = (']
        lines += textwrap.wrap(', '.join(map(str, data)), 116, initial_indent='    ', subsequent_indent='    ')
        lines.append('  );')
        # every glyph in every size and weight
        cases += [(number, glyph, *look, outline(data, glyph, *look)) for look in looks for glyph in range(len(glyphs))]
    lines.append(f'  kCffOutlines: array[0..{len(cases) - 1}] of TCffCase = (')
    for n, (*case, points) in enumerate(cases):
        parts = [points[i:i + 100] for i in range(0, len(points), 100)] or ['']
        # no line gets too long
        lines.append('    (Font: %d; Glyph: %d; Weight: %d; Size: %d;' % tuple(case))
        text = ' +\n        '.join(f"'{p}'" for p in parts)
        lines.append(f"      Expected: {text})" + ',' * (n < len(cases) - 1))
    text = '\n'.join(lines) + '\n  );\n'
    if '--check' in sys.argv:
        with open(TARGET, encoding='utf-8') as file:
            if file.read() != text:
                sys.exit(TARGET + ' is not what tools/cff_test_font.py gives')
        return
    with open(TARGET, 'w', encoding='utf-8') as file:
        file.write(text)


main()
