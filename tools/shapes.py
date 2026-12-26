#!/usr/bin/env python3
"""shapes.py - random shapes, and how the real Chromium 150 fills them.

    tools/shapes.py            writes tests/skia_shapes_data.inc
    tools/shapes.py --check    only says whether it would still be the same

Every row is one kind of shape, twenty of it in cells of 40 by 40 pixels, on
pages of 800 by 600. tests/skia_shapes_unittest.pas draws them with the Pascal
version of Skia. A line of the table is what is drawn, and before it the CRC-32
of the red, green and blue bytes of the cell in Chromium's picture.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import math, random, sys, zlib
import reference

TABLE = reference.TOP / 'tests/skia_shapes_data.inc'
FILLED = 'rect rrect oval triangle polygon quad cubic star'.split()
STROKED = 'rect rrect oval polygon quad cubic line polyline dashed'.split()
CELL, COLUMNS, ROWS = 40, 20, 15
CAPS, JOINS = ('butt', 'round', 'square'), ('miter', 'round', 'bevel')


def number(x):
    return repr(round(x, 3))


def numbers(points):
    return [number(c) for p in points for c in p]


class Shape:
    """one shape, as SVG and as a line of the table"""

    def __init__(self, r, kind, stroked, change, index):
        self.r, self.x, self.y = r, index % COLUMNS * CELL, index // COLUMNS * CELL
        self.name = 'c%d' % index
        self.svg, self.op, self.before = '', '', ''
        colour = [r.choice([0, 255, r.randrange(256)]) for _ in range(3)]
        alpha = r.choice([1, 1, 0.5, 0.25, 0.8])
        if kind == 'dashed':
            self.shape(r.choice(['rect', 'oval', 'cubic', 'line', 'polyline', 'rrect']), True)
        else:
            self.shape(kind, stroked)
        if change:
            getattr(self, change)()
        paint = '%d %d %d %s' % (*colour, alpha)
        css = '#%02x%02x%02x' % tuple(colour)
        if not stroked:
            self.svg += f' fill="{css}" fill-opacity="{alpha}"/>'
            self.op += 'F ' + paint
        else:
            self.stroke(css, alpha, paint, kind == 'dashed')

    def point(self):
        return self.x + self.r.uniform(3, 37), self.y + self.r.uniform(3, 37)

    def shape(self, kind, stroked):
        r = self.r
        if kind == 'rect':
            x, y = self.point()
            w, h = r.uniform(0.3, self.x + 37 - x), r.uniform(0.3, self.y + 37 - y)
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
            return ' '.join(d + ['Z'] * (r.random() < .5))
        if kind == 'star':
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
        self.svg += ' shape-rendering="crispEdges"'
        self.op += 'N '

    def turned(self):
        r = self.r
        t, sx, sy = r.random() * 6.28, r.uniform(.4, 1.1), r.uniform(.4, 1.1)
        m = [round(v, 4) for v in (sx * math.cos(t), sx * math.sin(t), -sy * math.sin(t), sy * math.cos(t))]
        x, y = self.x + 20, self.y + 20
        m += [round(x - m[0] * x - m[2] * y, 3), round(y - m[1] * x - m[3] * y, 3)]
        m = ' '.join(map(str, m))
        self.svg += f' transform="matrix({m})"'
        self.op += f'T {m} '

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
        width = number(r.choice([r.uniform(.1, 1.2), 1, r.uniform(1, 5), r.uniform(3, 9)]))
        cap, join, miter = r.randrange(3), r.randrange(3), r.choice([4, 1.2, 10])
        self.svg += (f' fill="none" stroke="{css}" stroke-opacity="{alpha}" stroke-width="{width}"'
                     f' stroke-linecap="{CAPS[cap]}" stroke-linejoin="{JOINS[join]}" stroke-miterlimit="{miter}"')
        self.op += f'S {paint} {width} {cap} {join} {miter}'
        if dashed:
            dashes = [round(r.uniform(.5, 7), 2) for _ in range(r.choice([2, 2, 4]))]
            if r.random() < .3:
                dashes = [r.randrange(1, 5)] * 2
            phase, text = r.choice([0, round(r.uniform(-9, 9), 2)]), ' '.join(map(str, dashes))
            self.svg += f' stroke-dasharray="{text}" stroke-dashoffset="{phase}"'
            self.op += f' {len(dashes)} {text} {phase}'
        self.svg += '/>'


def table():
    rows = [(kind, False, None) for kind in FILLED] + [(kind, True, None) for kind in STROKED]
    for change in ('turned', 'crisp', 'clipped'):
        rows += [(k, False, change) for k in FILLED if k not in ('triangle', 'quad')]
        rows += [(k, True, change) for k in STROKED if k not in ('oval', 'polygon', 'quad', 'polyline')]
    rows += [rows[i % len(rows)] for i in range(-len(rows) % ROWS)]
    r, chromium, lines = random.Random(150), reference.Chromium(reference.browser()), []
    page = reference.TOP / 'build/shapes.html'
    for first in range(0, len(rows), ROWS):
        shapes = [Shape(r, *row, y * COLUMNS + x) for y, row in enumerate(rows[first:first + ROWS])
                  for x in range(COLUMNS)]
        page.write_text('<!doctype html><body style="margin:0;background:white">'
                        '<svg width="800" height="600" style="display:block">\n'
                        + '\n'.join(s.before + s.svg for s in shapes) + '\n</svg>')
        _, dot, picture = reference.pixels(chromium.page('file://' + str(page))[1])
        for s in shapes:
            crc = 0
            for y in range(s.y, s.y + CELL):
                for x in range(s.x, s.x + CELL):
                    crc = zlib.crc32(picture[y][x * dot:x * dot + 3], crc)
            lines.append('%08x %s' % (crc, s.op))
    out = ['{ made by tools/shapes.py: random shapes, and the CRC-32 of how Chromium 150 draws them }', 'const',
           f'  kShapes: array[0..{len(lines) - 1}] of AnsiString = (']
    for i, line in enumerate(lines):
        parts = [line[j:j + 110] for j in range(0, len(line), 110)]
        out.append(' +\n'.join("    '%s'" % p for p in parts) + (',' if i + 1 < len(lines) else ');'))
    return '\n'.join(out) + '\n'


if __name__ == '__main__':
    text = table()
    if '--check' in sys.argv:
        if TABLE.read_text() != text:
            sys.exit(f'{TABLE} is not what tools/shapes.py makes')
        print('the shapes are as Chromium draws them')
    else:
        TABLE.write_text(text)
