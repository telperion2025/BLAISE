#!/usr/bin/env python3
"""pictures.py - does a page look as in Chromium 150, to the pixel?

    tools/pictures.py PROGRAM [-v] [--least N] [--save FOLDER] [--root FOLDER] [--scripts] [PAGE...]

PROGRAM is tests/page_picture.pas, compiled. Without a PAGE it takes all that
are in tests/pages, and compares them with tests/expected. For other pages,
which are named from the folder --root on, it asks Chromium, without scripts,
and keeps the answer in build/boxes. With --scripts they run on both sides, and
PROGRAM is tests/live_picture.pas.
-v also names the pages that are the same. --least leaves out differences in
colour that are smaller than N of 255. --save writes for each page that
differs one picture: Chromium's, ours, and in black where they differ.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""
import argparse, struct, sys, tempfile, zlib
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

# so that it works from any folder
sys.path.insert(0, str(Path(__file__).resolve().parent))
import layout, reference
from reference import TOP, WIDTH, HEIGHT


def rows_of(raw):
    """rows of red, green and blue from 4 bytes for each pixel"""
    rows = []
    for y in range(HEIGHT):
        line = raw[y * WIDTH * 4:(y + 1) * WIDTH * 4]
        row = bytearray(WIDTH * 3)
        # blue comes first there, and the fourth byte is not needed
        row[0::3], row[1::3], row[2::3] = line[2::4], line[1::4], line[0::4]
        rows.append(bytes(row))
    return rows


def write_png(path, width, rows):
    # each part has its length in front and a sum behind it
    def part(kind, body):
        return struct.pack('>I4s', len(body), kind) + body + struct.pack('>I', zlib.crc32(kind + body))
    # a 0 before each row: it is stored as it is. 1: fast is better than small here
    data = zlib.compress(b''.join(b'\0' + r for r in rows), 1)
    path.write_bytes(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', width, len(rows), 8, 2, 0, 0, 0)) +
                     part(b'IDAT', data) + part(b'IEND', b''))


def compare(old, new, least):
    """where the pixels differ, and the most that one does"""
    dots, most = [], 0
    for y, (a, b) in enumerate(zip(old, new)):
        if a != b:
            # 16 pixels at once, as nearly all are the same
            for x in (x for i in range(0, WIDTH, 16) if a[i * 3:i * 3 + 48] != b[i * 3:i * 3 + 48]
                      for x in range(i, min(i + 16, WIDTH))):
                p, q = a[x * 3:x * 3 + 3], b[x * 3:x * 3 + 3]
                if p != q:
                    # the largest difference of the three colours
                    far = max(abs(i - j) for i, j in zip(p, q))
                    if far >= least:
                        dots.append((x, y))
                        most = max(most, far)
    return dots, most


def judge(page, png, file, least, save):
    """what is wrong with a page, or ''"""
    # our picture is needed only once, and there are many
    ours = rows_of(file.read_bytes())
    file.unlink()
    _, n, theirs = reference.pixels(png)
    # without the part that says how solid each pixel is
    if n == 4:
        for y, line in enumerate(theirs):
            row = bytearray(WIDTH * 3)
            row[0::3], row[1::3], row[2::3] = line[0::4], line[1::4], line[2::4]
            theirs[y] = bytes(row)
    dots, most = compare(theirs, ours, least)
    if not dots:
        return ''
    if save:
        # white, and black where they differ
        where = [bytearray(b'\xff' * WIDTH * 3) for _ in range(HEIGHT)]
        for x, y in dots:
            where[y][x * 3:x * 3 + 3] = b'\0\0\0'
        # three pictures side by side
        write_png(save / (page.replace('/', '_') + '.png'), WIDTH * 3,
                  [a + b + bytes(c) for a, b, c in zip(theirs, ours, where)])
    return (f'{len(dots)} pixels, x {min(d[0] for d in dots)} to {max(d[0] for d in dots)}, '
            f'y {dots[0][1]} to {dots[-1][1]}, the most by {most}')


def check(program, root, pages, old, least=1, save=None):
    """what is wrong with each page, or ''. old has Chromium's pictures"""
    if save:
        save.mkdir(parents=True, exist_ok=True)
    result = {}
    # comparing takes long in Python, so three processes do it
    with tempfile.TemporaryDirectory() as folder, ProcessPoolExecutor(3) as pool:
        # a hundred at a time, as the pictures on the disk are large
        for i in range(0, len(pages), 100):
            some = pages[i:i + 100]
            said = layout.ask_blaise(program, root, some, folder)
            for page in some:
                # a text says that there is no picture
                if not isinstance(said[page], str):
                    file = Path(folder) / (page.replace('/', '_') + '.raw')
                    said[page] = pool.submit(judge, page, old[page], file, least, save)
            for page in some:
                result[page] = said[page] if isinstance(said[page], str) else said[page].result()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('program')
    parser.add_argument('-v', action='store_true')
    parser.add_argument('--least', type=int, default=1)
    parser.add_argument('--save', type=Path)
    parser.add_argument('--root', type=Path)
    parser.add_argument('--scripts', action='store_true')
    parser.add_argument('page', nargs='*')
    args = parser.parse_args()
    if args.page:
        root = args.root or Path('.')
        pages = args.page
        old = layout.ask_chromium(root, pages, '.png', args.scripts)
    else:
        root = TOP / 'tests/pages'
        pages = sorted(f.name for f in root.glob('*.html'))
        old = {p: (TOP / 'tests/expected' / (p[:-5] + '.png')).read_bytes() for p in pages}
    result = check(args.program, root, pages, old, args.least, args.save)
    for page, wrong in result.items():
        if wrong:
            print(f'FAIL {page}: {wrong}')
        elif args.v:
            print('ok  ', page)
    # how many texts are not empty
    bad = sum(map(bool, result.values()))
    print(f'{len(pages) - bad} of {len(pages)} pages look as in Chromium')
    sys.exit(bad > 0)


if __name__ == '__main__':
    main()
