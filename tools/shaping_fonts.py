#!/usr/bin/env python3
"""shaping_fonts.py - make tests/shaping_fonts.inc: some letters of the fonts
that Chromium's own tests use:  tools/shaping_fonts.py [--check]
With --check it only says whether they are still the same. It needs
fonttools 4.69.1 and brotli (pip install). The fonts are packed with gzip.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import base64, gzip, io, sys, textwrap
from fontTools import subset
from fontTools.ttLib import TTFont
import reference

TARGET = reference.TOP / 'tests/shaping_fonts.inc'
MPLUS = 'third_party/blink/web_tests/external/wpt/fonts/mplus-1p-regular.woff'
LATIN = range(0x20, 0x7F)
# name, file, characters, and how it is packed besides
FONTS = [
    ('Arimo', 'Arimo-Regular.ttf', [*LATIN, 0xA0, 0xE9, 0x300, 0x301, 0x2010, 0x2014, 0x2019, 0x203C]),
    ('ArimoBold', 'Arimo-Bold.ttf', b'AVabc '),
    ('DejaVu', 'DejaVuSans.ttf', [0x20, 0x66, 0x69, 0x2603, *range(0x5D0, 0x5EB), 0x5B0, *range(0x621, 0x653), 0x200B,
                                   0x200D]),
    ('LohitDevanagari', 'Lohit-Devanagari.ttf', [0x20, 0x28, 0x29, 0x902, 0x915, 0x924, 0x926, 0x930, 0x93F, 0x940,
                                                 0x94D]),
    ('Mplus', MPLUS, [0x20, 0x3000, 0x3001, 0x3002, 0x300C, 0x300D, 0x3042, 0x3044, 0x30A2, 0x4E00, 0x56FD, 0x65D0,
                      0x65D3, 0x65E0, 0x65E5, 0x65E6, 0x6F22, 0xFF08, 0xFF09, 0xFF0C, 0xFF1A, 0xFF1B]),
    ('Ahem', 'Ahem.ttf', [*LATIN, 0xC9, 0x3000, 0x56FD]),
    ('BoldWoff', 'Arimo-Bold.ttf', b'AVabc ', 'woff'),
    ('BoldWoff2', 'Arimo-Bold.ttf', b'AVabc ', 'woff2'),
]


# the font with only these characters, but with all its rules for them
def small(file, characters, flavor):
    font = TTFont(reference.upstream(file) if '/' in file else reference.fonts() / file, recalcTimestamp=False)
    options = subset.Options(layout_features=['*'], hinting=False, notdef_outline=True, name_IDs=[1, 2, 4, 6],
                             name_languages=[0x409], recalc_timestamp=False, drop_tables=['DSIG', 'FFTM'])
    s = subset.Subsetter(options)
    s.populate(unicodes=list(characters))
    s.subset(font)
    # woff and woff2 are ways to pack a font
    font.flavor = flavor
    out = io.BytesIO()
    font.save(out)
    return out.getvalue()


def main():
    out = ['{ shaping_fonts - some letters of Arimo and Arimo Bold (Apache licence 2.0),',
           '  DejaVu Sans, Lohit Devanagari, M+ 1p and Ahem, for tests.',
           '  Made by tools/shaping_fonts.py; do not change it here. See THIRD-PARTY.md. }']
    for name, file, characters, *flavor in FONTS:
        # without a time in it, so that it is the same each time
        packed = gzip.compress(small(file, characters, *(flavor or [None])), 9, mtime=0)
        lines = textwrap.wrap(base64.b64encode(packed).decode(), 112)
        out.append(f'  k{name}: array[0..{len(lines) - 1}] of string[112] = (')
        out += [f"    '{l}'," for l in lines]
        # the last one has no comma behind it
        out[-1] = out[-1][:-1] + ');'
    text = '\n'.join(out) + '\n'
    if sys.argv[1:] == ['--check']:
        if TARGET.read_text() != text:
            sys.exit('shaping_fonts.py: tests/shaping_fonts.inc is not what this makes')
        print('The fonts for tests are the same.')
    else:
        TARGET.write_text(text)


if __name__ == '__main__':
    main()
