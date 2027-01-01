#!/usr/bin/env python3
"""sites.py - do real pages look as in Chromium 150?

    tools/sites.py PROGRAM [--boxes | --scripts] [-v] [--save FOLDER] [WORD...]

PROGRAM is tests/page_picture.pas, compiled, or with --boxes page_boxes.pas.
With --scripts the pages run theirs, and PROGRAM is tests/live_picture.pas.
The pages are those that tests/sites.txt names: repositories on GitHub, each
at a fixed commit. They are fetched once with all that they show, into
build/sites, and not kept here, as they are other people's. With WORDs only
the pages whose names contain one are looked at. The window is 1200 wide and
3000 high; both programs read PAGE_SIZE. -v and --save are as in pictures.py.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""
import argparse, os, re, sys, urllib.error, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

# before reference is loaded, which reads it
os.environ.setdefault('PAGE_SIZE', '1200x3000')
sys.path.insert(0, str(Path(__file__).resolve().parent))
import layout, pictures
from reference import TOP

# the elements that may show something from another file, and the attributes in them
IN_PAGE = re.compile(r'''<(link|script|img|image|use|source|input|iframe|frame|embed|object|body|table|td|th|tr|base)\b([^>]*)>''', re.I)
VALUE = re.compile(r'''([\w:-]+)\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)''')
IN_STYLE = re.compile(r'''url\(\s*("[^"]*"|'[^']*'|[^)\s]*)\s*\)|@import\s+("[^"]*"|'[^']*')''', re.I)
SHOWN = {'src', 'poster', 'data', 'background'}


def asked_for(name, data):
    """the addresses of what a page or style sheet shows"""
    text = data.decode('latin-1')
    found, base = [], ''
    # read roughly and not as a browser would: a file too many does no harm
    if name.endswith(('.html', '.htm')):
        for tag, rest in IN_PAGE.findall(text):
            values = {k.lower(): v.strip('"\'') for k, v in VALUE.findall(rest)}
            if tag.lower() == 'base':
                base = values.get('href', '')
            elif tag.lower() == 'link' and 'stylesheet' in values.get('rel', '').lower() or tag.lower() in ('image', 'use'):
                found += [v for k, v in values.items() if k in ('href', 'xlink:href')]
            # what is shown whatever the element is
            found += [v for k, v in values.items() if k in SHOWN]
            # several pictures of one, for screens that differ
            found += [c.split()[0] for c in re.split(r',\s+', values.get('srcset', '')) if c.split()]
    if name.endswith(('.html', '.htm', '.css', '.svg')):
        found += [(a or b).strip('"\'') for a, b in IN_STYLE.findall(text)]
    # a page can say from where its addresses count
    return [urllib.parse.urljoin(base, f.replace('&amp;', '&').strip()) for f in found]


def fetch(folder, start, name, data=None):
    """one file, and then those it asks for. What is not there leaves an empty file NAME.none"""
    done, todo = set(), [name]
    while todo:
        name = todo.pop()
        if name in done:
            continue
        done.add(name)
        file, none = folder / name, folder / (name + '.none')
        # also what is not there is remembered, so that it is asked for only once
        if not file.is_file() and not none.exists():
            file.parent.mkdir(parents=True, exist_ok=True)
            try:
                file.write_bytes(urllib.request.urlopen(start + urllib.parse.quote(name), timeout=60).read())
            except urllib.error.HTTPError as e:
                if e.code != 404:
                    raise
                none.touch()
        # only pages, style sheets and drawings ask for more
        if not file.is_file() or not name.endswith(('.html', '.htm', '.css', '.svg')):
            continue
        for address in asked_for(name, file.read_bytes()):
            # a made-up host, to see which addresses stay on the site
            whole = urllib.parse.urlsplit(urllib.parse.urljoin('http://page.test/' + urllib.parse.quote(name), address))
            path = urllib.parse.unquote(whole.path).lstrip('/')
            if whole.netloc == 'page.test' and path and not path.endswith('/') and len(path) < 250:
                todo.append(path)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('program')
    parser.add_argument('--boxes', action='store_true')
    parser.add_argument('--scripts', action='store_true')
    parser.add_argument('-v', action='store_true')
    parser.add_argument('--save', type=Path)
    parser.add_argument('word', nargs='*')
    args = parser.parse_args()
    sites, count, bad = {}, 0, 0
    for line in open(TOP / 'tests/sites.txt'):
        # empty lines and those that begin with a sign are not addresses
        if line.strip() and line[0] != '#' and (not args.word or any(w in line for w in args.word)):
            where, commit, page = line.split()
            # all pages of one site together
            sites.setdefault((where, commit), []).append(page)
    jobs = []
    with ThreadPoolExecutor(8) as pool:
        for (where, commit), pages in sites.items():
            for page in pages:
                jobs.append(pool.submit(fetch, TOP / 'build/sites' / where / commit[:12],
                                        f'https://raw.githubusercontent.com/{where}/{commit}/', page))
    # a mistake in one of them shows only here
    for j in jobs:
        j.result()
    for (where, commit), pages in sites.items():
        root = TOP / 'build/sites' / where / commit[:12]
        if args.boxes:
            wrong = layout.check(args.program, root, pages)
        else:
            old = layout.ask_chromium(root, pages, '.png', args.scripts)
            wrong = pictures.check(args.program, root, pages, old, 1, args.save and args.save / where.replace('/', '_'))
        for page, text in wrong.items():
            count += 1
            bad += bool(text)
            if text or args.v:
                print(('FAIL ' if text else 'ok   ') + where + ' ' + page + (': ' + text if text else ''), flush=True)
    print(f'{count - bad} of {count} pages are as in Chromium')
    sys.exit(bad > 0)


if __name__ == '__main__':
    main()
