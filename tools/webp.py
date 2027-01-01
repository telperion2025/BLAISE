#!/usr/bin/env python3
"""webp.py - make the tables of the lossy decoder for WebP pictures from the libwebp
that the pinned Chromium has:  tools/webp.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import os, re, subprocess

from generate import ROOT, finish, listing, write

# the version of libwebp is written down only there
with open(ROOT + '/versions.sh') as f:
    COMMIT = re.search(r'^LIBWEBP=(\w+)', f.read(), re.M)[1]


def fetch(name):
    """a file of libwebp, without comments"""
    path = f'{ROOT}/upstream/libwebp-{COMMIT[:12]}/{name}'
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-all-errors', '-o', path + '.part',
                        f'https://raw.githubusercontent.com/webmproject/libwebp/{COMMIT}/src/{name}'], check=True)
        # the file gets its name only when all is in it
        os.rename(path + '.part', path)
    with open(path, encoding='utf-8') as f:
        return re.sub(r'/\*.*?\*/|//[^\n]*', '', f.read(), flags=re.S)


def table(source, name, target, sizes, kind='Byte'):
    """the numbers of an array in C, which may have several dimensions"""
    # all between the braces
    body = re.search(name + r'(?:\[\w+(?: - 1)?\])+ = (\{.*?\});', source, re.S)[1]
    values = re.findall(r'\d+', body)
    count = 1
    for size in sizes:
        count *= size
    # if the array has become another one, this is noticed
    assert len(values) == count, name

    # braces within braces become lines with brackets
    def rows(values, sizes):
        if len(sizes) == 1:
            return ['(' + ', '.join(values) + ')']
        # how many numbers each part has
        step = len(values) // sizes[0]
        inner = [rows(values[i:i + step], sizes[1:]) for i in range(0, len(values), step)]
        lines = [line for part in inner for line in part[:-1] + [part[-1] + ',']]
        lines[0] = '(' + lines[0]
        lines[-1] = lines[-1][:-1] + ')'
        return lines

    dimensions = ', '.join(f'0..{size - 1}' for size in sizes)
    head = f'  {target}: array[{dimensions}] of {kind} ='
    if len(sizes) == 1:
        return head + ' (\n' + listing(values) + ');\n'
    return head + '\n' + '\n'.join('    ' + line for line in rows(values, sizes)) + ';\n'


tree = fetch('dec/tree_dec.c')
quant = fetch('dec/quant_dec.c')
text = f'{{ Made by tools/webp.py from libwebp {COMMIT[:12]}, src/dec/tree_dec.c and quant_dec.c.\n' \
       '  Do not change it by hand. }\nconst\n'
text += '  { chances are in parts of 256. For coefficients: the kind of block, the band, what is around it }\n'
text += table(tree, 'CoeffsProba0', 'kFirstChances', (4, 8, 3, 11))
text += '  { that one of them is given anew }\n'
text += table(tree, r'CoeffsUpdateProba', 'kUpdateChances', (4, 8, 3, 11))
text += '  { how a small block is guessed, by how those above and on the left are }\n'
text += table(tree, 'kBModesProba', 'kModeChances', (10, 10, 9))
text += '  { by how much the numbers were divided }\n'
text += table(quant, 'kDcTable', 'kFirstSteps', (128,))
text += table(quant, 'kAcTable', 'kSteps', (128,), 'Word')
write('../../libwebp/webp.tables.inc', text)

finish("The tables are libwebp's.")
