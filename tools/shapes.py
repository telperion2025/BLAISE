#!/usr/bin/env python3
"""shapes.py - random shapes, gradients and pictures, and how the real Chromium 150 draws them.

    tools/shapes.py            writes tests/skia_shapes_data.inc
    tools/shapes.py --check    only says whether it would still be the same

Every row is one kind of shape, twenty of it in cells of 40 by 40 pixels, on
pages of 800 by 600. tests/skia_shapes_unittest.pas draws them with the Pascal
version of Skia. A line of the table is what is drawn, and before it the CRC-32
of the red, green and blue bytes of the cell in Chromium's picture. Then comes a
page of gradients of CSS, each a box of 38 by 38 with a pixel around it, and one
of pictures of other sizes, each with pixels of its own.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""
import base64, math, random, struct, sys, zlib
import reference

TABLE = reference.TOP / 'tests/skia_shapes_data.inc'
FILLED = 'rect rrect oval triangle polygon quad cubic star'.split()
STROKED = 'rect rrect oval polygon quad cubic line polyline dashed'.split()
CELL, COLUMNS, ROWS = 40, 20, 15
CAPS, JOINS = ('butt', 'round', 'square'), ('miter', 'round', 'bevel')


def number(x):
    # the same digits in the page and in the table
    return repr(round(x, 3))


def numbers(points):
    return [number(c) for p in points for c in p]


class Shape:
    """one shape, as SVG and as a line of the table"""

    # where it is on the page follows from its number
    def __init__(self, r, kind, stroked, change, index):
        self.r, self.x, self.y = r, index % COLUMNS * CELL, index // COLUMNS * CELL
        self.name = 'c%d' % index
        self.svg, self.op, self.before = '', '', ''
        colour = [r.choice([0, 255, r.randrange(256)]) for _ in range(3)]
        # often solid
        alpha = r.choice([1, 1, 0.5, 0.25, 0.8])
        if kind == 'dashed':
            self.shape(r.choice(['rect', 'oval', 'cubic', 'line', 'polyline', 'rrect']), True)
        else:
            self.shape(kind, stroked)
        # crisp, turned or clipped, which are the methods below
        if change:
            getattr(self, change)()
        paint = '%d %d %d %s' % (*colour, alpha)
        css = '#%02x%02x%02x' % tuple(colour)
        if not stroked:
            self.svg += f' fill="{css}" fill-opacity="{alpha}"/>'
            self.op += 'F ' + paint
        else:
            self.stroke(css, alpha, paint, kind == 'dashed')

    # at least 3 pixels from the edge of its cell
    def point(self):
        return self.x + self.r.uniform(3, 37), self.y + self.r.uniform(3, 37)

    def shape(self, kind, stroked):
        r = self.r
        if kind == 'rect':
            x, y = self.point()
            w, h = r.uniform(0.3, self.x + 37 - x), r.uniform(0.3, self.y + 37 - y)
            # some lie exactly on pixels, where edges are drawn in another way
            if r.random() < .3:
                x, y, w, h = round(x), round(y), max(round(w), 1), max(round(h), 1)
            a = [number(v) for v in (x, y, w, h)]
            self.svg = '<rect x="%s" y="%s" width="%s" height="%s"' % tuple(a)
            self.op = 'R ' + ' '.join(a)
        elif kind == 'rrect':
            x, y = self.x + r.uniform(3, 15), self.y + r.uniform(3, 15)
            w, h = r.uniform(8, self.x + 37 - x), r.uniform(8, self.y + 37 - y)
            a = [number(v) for v in (x, y, w, h, r.uniform(1, w / 2), r.uniform(1, h / 2))]
            self.svg = '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" ry="%s"' % tuple(a)
            self.op = 'Q ' + ' '.join(a)
        elif kind == 'oval':
            a = [number(v) for v in (self.x + 20 + r.random(), self.y + 20 + r.random(),
                                     r.uniform(.5, 16), r.uniform(.5, 16))]
            self.svg = '<ellipse cx="%s" cy="%s" rx="%s" ry="%s"' % tuple(a)
            self.op = 'O ' + ' '.join(a)
        else:
            path = self.path(kind)
            # some fill only what is inside an odd number of times
            even_odd = not stroked and r.random() < .4
            self.svg = f'<path d="{path}"' + (' fill-rule="evenodd"' if even_odd else '')
            self.op = ('E ' if even_odd else 'W ') + path + ' ;'
        self.op += ' '

    def path(self, kind):
        r = self.r
        if kind in ('quad', 'cubic'):
            d = ['M'] + numbers([self.point()])
            for _ in range(r.randrange(1, 4)):
                if kind == 'quad':
                    d += ['Q'] + numbers([self.point() for _ in range(2)])
                else:
                    d += ['C'] + numbers([self.point() for _ in range(3)])
            # a half of them are closed
            return ' '.join(d + ['Z'] * (r.random() < .5))
        if kind == 'star':
            # five points, going round twice
            turn = r.random() * 6
            points = [(self.x + 20 + 17 * math.cos(turn + 4 * math.pi * i / 5),
                       self.y + 20 + 17 * math.sin(turn + 4 * math.pi * i / 5)) for i in range(5)]
        else:
            count = {'triangle': 3, 'line': 2, 'polygon': r.randrange(3, 8), 'polyline': r.randrange(3, 7)}[kind]
            points = [self.point() for _ in range(count)]
        d = ['M'] + numbers(points[:1])
        for p in points[1:]:
            d += ['L'] + numbers([p])
        return ' '.join(d + ['Z'] * (kind not in ('line', 'polyline')))

    def crisp(self):
        # without soft edges
        self.svg += ' shape-rendering="crispEdges"'
        self.op += 'N '

    def turned(self):
        # turned and made larger or smaller, about the middle of its cell
        r = self.r
        t, sx, sy = r.random() * 6.28, r.uniform(.4, 1.1), r.uniform(.4, 1.1)
        m = [round(v, 4) for v in (sx * math.cos(t), sx * math.sin(t), -sy * math.sin(t), sy * math.cos(t))]
        x, y = self.x + 20, self.y + 20
        # so that the middle stays where it is
        m += [round(x - m[0] * x - m[2] * y, 3), round(y - m[1] * x - m[3] * y, 3)]
        m = ' '.join(map(str, m))
        self.svg += f' transform="matrix({m})"'
        self.op += f'T {m} '

    # seen only through another shape
    def clipped(self):
        r = self.r
        d = ['M'] + numbers([self.point()])
        for _ in range(r.choice([2, 3, 5])):
            d += ['L'] + numbers([self.point()])
        if r.random() < .5:
            d += ['Q'] + numbers([self.point() for _ in range(2)])
        d = ' '.join(d + ['Z'])
        self.before = f'<clipPath id="{self.name}"><path d="{d}"/></clipPath>'
        self.svg += f' clip-path="url(#{self.name})"'
        self.op += f'K {d} ; '

    def stroke(self, css, alpha, paint, dashed):
        r = self.r
        # thinner than a pixel, exactly one, or thick
        width = number(r.choice([r.uniform(.1, 1.2), 1, r.uniform(1, 5), r.uniform(3, 9)]))
        cap, join, miter = r.randrange(3), r.randrange(3), r.choice([4, 1.2, 10])
        self.svg += (f' fill="none" stroke="{css}" stroke-opacity="{alpha}" stroke-width="{width}"'
                     f' stroke-linecap="{CAPS[cap]}" stroke-linejoin="{JOINS[join]}" stroke-miterlimit="{miter}"')
        self.op += f'S {paint} {width} {cap} {join} {miter}'
        if dashed:
            dashes = [round(r.uniform(.5, 7), 2) for _ in range(r.choice([2, 2, 4]))]
            # also with gaps as long as the dashes
            if r.random() < .3:
                dashes = [r.randrange(1, 5)] * 2
            phase, text = r.choice([0, round(r.uniform(-9, 9), 2)]), ' '.join(map(str, dashes))
            self.svg += f' stroke-dasharray="{text}" stroke-dashoffset="{phase}"'
            self.op += f' {len(dashes)} {text} {phase}'
        self.svg += '/>'


SPACES = 'srgb srgb-linear display-p3 a98-rgb prophoto-rgb rec2020 lab oklab xyz xyz-d50 xyz-d65'.split()
POLAR = 'hsl hwb lch oklch'.split()
HUES = ['', '', ' shorter hue', ' longer hue', ' increasing hue', ' decreasing hue']


class Gradient:
    """a gradient of CSS"""

    # all that may stand in one, each with some probability
    def __init__(self, r, kind, index):
        self.r, self.x, self.y = r, index % COLUMNS * CELL, index // COLUMNS * CELL
        r = self.r
        space = ''
        # often in another space of colours, which has other colours in between
        if r.random() < .45:
            space = 'in ' + (r.choice(SPACES) if r.random() < .5 else r.choice(POLAR) + r.choice(HUES))
        if kind == 'linear':
            head = [r.choice(['', 'to right', 'to left', 'to top', 'to top left', 'to bottom right', '90deg',
                              '0deg', '270deg', f'{r.randrange(-400, 400)}deg', '0.13turn', '45deg'])]
        elif kind == 'radial':
            head = [r.choice(['', 'circle', 'ellipse', 'closest-side', 'circle farthest-side',
                              'ellipse closest-corner', 'circle closest-corner', '15px', '10px 25px', '30% 40%'])]
        else:
            head = [r.choice(['', 'from 45deg', f'from {r.randrange(-300, 300)}deg'])]
        if kind != 'linear':
            # where its middle is
            head.append(r.choice(['', '', 'at left', 'at 30% 70%', 'at 10px 25px', 'at right 5px bottom 25%',
                                  'at calc(50% + 4px) top', 'at -10px 50%']))
        head = ' '.join(part for part in head + [space] if part)
        self.kind, self.anything = kind, r.random() < .6
        self.op = (r.choice(['', '', 'repeating-']) + kind + '-gradient(' + (head and head + ', ')
                   + ', '.join(self.stops()) + ')')

    def stops(self):
        r, count = self.r, self.r.choice([2, 2, 2, 3, 3, 4, 6])
        for i in range(count):
            place = r.random()
            if place < .3:
                # also outside of the box, and not in order
                place = ' %d%%' % r.randrange(-20 if r.random() < .3 else 0, 121)
            elif place < .42:
                place = ' ' + self.length()
            elif place < .47:
                place = f' {r.randrange(50)}% {r.randrange(50, 100)}%'
            elif place < .5:
                place = f' calc({r.randrange(50)}% + {self.length()})'
            else:
                place = ''
            yield self.colour() + place
            # a hint: where the middle between two colours is
            if i < count - 1 and r.random() < .15:
                yield f'{r.randrange(101)}%'

    def length(self):
        return f'{self.r.randrange(-90, 460)}deg' if self.kind == 'conic' else f'{self.r.randrange(-8, 45)}px'

    def colour(self):
        r, which = self.r, self.r.random()
        # often the smallest or the largest value
        part = lambda: r.choice([0, 255, r.randrange(256)])
        # a part of a colour may be missing
        maybe = lambda s: s if r.random() > .12 else 'none'
        unit = lambda most=1, least=0: str(round(r.uniform(least, most), 2))
        if which < .6 or not self.anything:
            alpha = f' / {r.choice([0, .5, .8])}' if r.random() < .25 else ''
            return f'rgb({part()} {part()} {part()}{alpha})'
        if which < .65:
            return r.choice(['transparent', 'currentcolor', 'red', 'teal', 'white', 'black'])
        if which < .7:
            space = r.choice([s for s in SPACES if 'lab' not in s])
            return f'color({space} {maybe(unit())} {maybe(unit())} {unit()})'
        if which < .76:
            return f'oklch({maybe(unit())} {maybe(unit(.4))} {maybe(str(r.randrange(360)))})'
        if which < .82:
            return f"lch({r.randrange(101)} {maybe(str(r.randrange(130)))} {r.randrange(360)} / {maybe('0.7')})"
        if which < .88:
            return f'hsl({maybe(str(r.randrange(360)))} {r.randrange(101)}% {r.randrange(101)}%)'
        if which < .94:
            return f'oklab({unit()} {unit(.3, -.3)} {maybe(unit(.3, -.3))})'
        return f'hwb({r.randrange(360)} {r.randrange(60)}% {r.randrange(60)}%)'


# with a single pixel, very long ones, and larger ones than the cell
SIZES = [(1, 1), (1, 9), (9, 1), (2, 2), (5, 5), (16, 16), (20, 30), (40, 30), (37, 81), (100, 64),
         (64, 64), (200, 150), (301, 17), (3, 200), (128, 128)]


class Picture:
    """a picture, drawn larger, smaller or as it is"""

    def __init__(self, r, how, index):
        self.x, self.y = index % COLUMNS * CELL, index // COLUMNS * CELL
        w, h = r.choice(SIZES if how != 'moved' else [s for s in SIZES if max(s) <= 40])
        # moved: one pixel of the picture is one on the page, perhaps between two
        if how == 'moved':
            x, y, width, height = r.choice([0, 1, 3]), r.choice([0, 2, 5]), w, h
            if r.random() < .5:
                x, y = x + round(r.random(), 2), y + round(r.random(), 2)
        else:
            # as large as it is, smaller, larger or anything, up to 36 pixels
            width, height = (round(min(36, max(1, r.choice([size, size / 2, size / 4, size * 2, r.uniform(1, 36)]))),
                                   r.choice([0, 1, 3])) for size in (w, h))
            # all of it stays in the cell
            x, y = (round(r.uniform(0, 38 - size), r.choice([0, 0, 1, 2, 3])) for size in (width, height))
        place = [number(v) for v in (self.x + x, self.y + y, width, height)]
        self.seed, self.smooth, self.holes = index + 1, r.randrange(3) > 0, r.randrange(2)
        url = 'data:image/png;base64,' + base64.b64encode(self.png(w, h)).decode()
        # the picture itself is in the page, so no file is needed
        self.svg = ('<image preserveAspectRatio="none" x="%s" y="%s" width="%s" height="%s"' % tuple(place)
                    + ' style="image-rendering:pixelated"' * (how == 'coarse') + f' href="{url}"/>')
        self.op = ' '.join(map(str, [self.seed, int(self.smooth), self.holes, w, h, *place, int(how == 'coarse')]))

    def png(self, width, height):
        """the same pixels as MakePicture of tests/skia_shapes_unittest.pas"""
        # numbers that look random, but are the same in Pascal
        state, rows = self.seed, []
        for y in range(height):
            row = [0]
            for x in range(width):
                state = (state * 1103515245 + 12345) % 2 ** 32
                rgb = [state >> shift & 255 for shift in (8, 16, 24)]
                # smooth ones show how colours are mixed, the others show each single pixel
                if self.smooth:
                    rgb = [abs((x * (c + self.seed % 7) * 5 + y * (self.seed % 5 + 1) * 9 + c * 90) % 510 - 255)
                           for c in range(3)]
                # every fourth pixel is not there
                row += [0] * 4 if self.holes and state >> 20 & 3 == 0 else rgb + [255]
            rows.append(bytes(row))
        chunks = [(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)),
                  (b'IDAT', zlib.compress(b''.join(rows))), (b'IEND', b'')]
        return b'\x89PNG\r\n\x1a\n' + b''.join(struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
                                                for t, d in chunks)


def lines_of(chromium, body, cells):
    """body as a page, and a line of the table for each cell"""
    # as a file, as this page is too long for an address
    page = reference.TOP / 'build/shapes.html'
    page.write_text('<!doctype html><body style="margin:0;background:white;color:#0a7">' + body)
    _, dot, picture = reference.pixels(chromium.page('file://' + str(page))[1])
    for cell in cells:
        # the sum of the cell alone, row by row
        crc = 0
        for y in range(cell.y, cell.y + CELL):
            crc = zlib.crc32(b''.join(bytes(picture[y][x * dot:x * dot + 3])
                                      for x in range(cell.x, cell.x + CELL)), crc)
        yield '%08x %s' % (crc, cell.op)


def array(name, lines):
    yield f'  {name}: array[0..{len(lines) - 1}] of AnsiString = ('
    for i, line in enumerate(lines):
        parts = [line[j:j + 110] for j in range(0, len(line), 110)]
        yield ' +\n'.join("    '%s'" % p for p in parts) + (',' if i + 1 < len(lines) else ');')


def table():
    # each kind alone, and then turned, crisp and clipped
    rows = [(kind, False, None) for kind in FILLED] + [(kind, True, None) for kind in STROKED]
    for change in ('turned', 'crisp', 'clipped'):
        rows += [(k, False, change) for k in FILLED if k not in ('triangle', 'quad')]
        rows += [(k, True, change) for k in STROKED if k not in ('oval', 'polygon', 'quad', 'polyline')]
    # the last page is filled up, so that each has all its rows
    rows += [rows[i % len(rows)] for i in range(-len(rows) % ROWS)]
    # always the same start, so always the same shapes
    r, chromium, lines = random.Random(150), reference.Chromium(reference.browser()), []
    for first in range(0, len(rows), ROWS):
        shapes = [Shape(r, *row, y * COLUMNS + x) for y, row in enumerate(rows[first:first + ROWS])
                  for x in range(COLUMNS)]
        lines += lines_of(chromium, '<svg width="800" height="600" style="display:block">\n'
                          + '\n'.join(s.before + s.svg for s in shapes) + '\n</svg>', shapes)
    # the three kinds take turns
    gradients = [Gradient(r, ('linear', 'radial', 'conic')[i % 3], i) for i in range(COLUMNS * ROWS)]
    boxes = '\n'.join(f'<div style="position:absolute;left:{g.x + 1}px;top:{g.y + 1}px;width:38px;height:38px;'
                      f'background:{g.op}"></div>' for g in gradients)
    pictures = [Picture(r, ('scaled', 'moved', 'coarse')[i % 3], i) for i in range(COLUMNS * ROWS)]
    drawn = '\n'.join(['<svg width="800" height="600" style="display:block">', *(p.svg for p in pictures), '</svg>'])
    return '\n'.join(['{ made by tools/shapes.py: random shapes, gradients and pictures, and the CRC-32 of '
                      'how Chromium 150 draws them }', 'const', *array('kShapes', lines),
                      *array('kGradients', list(lines_of(chromium, boxes, gradients))),
                      *array('kPictures', list(lines_of(chromium, drawn, pictures)))]) + '\n'


if __name__ == '__main__':
    text = table()
    if '--check' in sys.argv:
        if TABLE.read_text() != text:
            sys.exit(f'{TABLE} is not what tools/shapes.py makes')
        print('the shapes are as Chromium draws them')
    else:
        TABLE.write_text(text)
