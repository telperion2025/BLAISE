#!/usr/bin/env python3
"""layout.py - are the boxes of a page where Chromium 150 has them?

    tools/layout.py PROGRAM [-v] [--root FOLDER] [PAGE...]

PROGRAM is tests/page_boxes.pas, compiled. Without a PAGE it takes all that
are in tests/pages, and compares them with tests/expected. For other pages,
which are named from FOLDER on, it asks Chromium, without scripts, and keeps
the answer in build/boxes. -v shows all boxes that are elsewhere.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import argparse, functools, hashlib, http.server, json, subprocess, sys, threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import reference
from reference import TOP


def ask_chromium(root, pages):
    """the boxes of each page, as tests/expected has them"""
    folder = TOP / 'build' / 'boxes'
    folder.mkdir(parents=True, exist_ok=True)
    files = {}
    for page in pages:
        text = (root / page).read_bytes()
        files[page] = folder / (hashlib.sha256(page.encode() + b'\n' + text).hexdigest()[:24] + '.json')
    missing = [p for p in pages if not files[p].exists()]
    if missing:
        ahem = reference.upstream(reference.AHEM)

        class Pages(http.server.SimpleHTTPRequestHandler):
            # we have no reader for XML
            extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, '.xht': 'text/html'}

            def translate_path(self, path):
                found = super().translate_path(path)
                return str(ahem) if path.endswith('/Ahem.ttf') and not Path(found).exists() else found

            def log_message(self, *a):
                pass

        web = http.server.ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Pages, directory=root))
        threading.Thread(target=web.serve_forever, daemon=True).start()
        c = reference.Chromium(reference.browser())
        try:
            for page in missing:
                boxes = c.page(f'http://127.0.0.1:{web.server_address[1]}/{page}', scripts=False)[0]
                files[page].write_text('[\n' + ',\n'.join(json.dumps(b) for b in boxes) + '\n]\n')
        finally:
            c.p.kill()
            c.p.wait()
    return {p: json.loads(files[p].read_text()) for p in pages}


def ask_blaise(program, root, pages):
    """the same, or a text with what went wrong"""
    command = [program, root, TOP / 'tests/fonts.txt', reference.fonts(), reference.upstream(reference.AHEM)]

    def ask(some):
        try:
            p = subprocess.run([*command, *some], capture_output=True, text=True, timeout=20 + 2 * len(some))
            out, status = p.stdout, p.returncode
        except subprocess.TimeoutExpired as e:
            out, status = (e.stdout or b'').decode(), 'it takes too long'
        result, name = {}, None
        for line in out.splitlines():
            if line.startswith('# '):
                name = line[2:]
                result[name] = []
            elif line.startswith('['):
                result[name].append(json.loads(line))
            else:
                result[name] = line
        if status:
            # the last one made it stop
            stopped = name or some[0]
            result[stopped] = f'stopped: {status}'
            rest = some[some.index(stopped) + 1:]
            if rest:
                result.update(ask(rest))
        return result

    parts = [pages[i:i + 25] for i in range(0, len(pages), 25)]
    with ThreadPoolExecutor(4) as pool:
        return {k: v for r in pool.map(ask, parts) for k, v in r.items()}


def differences(old, new):
    if isinstance(new, str):
        return [new]
    if [b[:2] for b in old] != [b[:2] for b in new]:
        return ['the elements are others']
    return [f'{a} is {b[2:]}' for a, b in zip(old, new) if any(abs(x - y) > 0.0001 for x, y in zip(a[2:], b[2:]))]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('program')
    parser.add_argument('-v', action='store_true')
    parser.add_argument('--root', type=Path)
    parser.add_argument('page', nargs='*')
    args = parser.parse_args()
    if args.page:
        root = args.root or Path('.')
        pages = args.page
        old = ask_chromium(root, pages)
    else:
        root = TOP / 'tests/pages'
        pages = sorted(f.name for f in root.glob('*.html'))
        old = {p: json.loads((TOP / 'tests/expected' / (p[:-5] + '.json')).read_text()) for p in pages}
    new = ask_blaise(args.program, root, pages)
    bad = 0
    for page in pages:
        wrong = differences(old[page], new[page])
        bad += bool(wrong)
        if wrong:
            print('FAIL', page, *(wrong if args.v else wrong[:3]), sep='\n     ')
        elif args.v:
            print('ok  ', page)
    print(f'{len(pages) - bad} of {len(pages)} pages have all boxes where Chromium has them')
    sys.exit(bad > 0)


if __name__ == '__main__':
    main()
