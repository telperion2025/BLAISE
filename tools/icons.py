#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""icons.py - make the pictures that the browser brings along itself, from the
pinned Chromium:  tools/icons.py [--check]
With --check it only says whether they are still the same."""
import os, subprocess

from generate import HEAD, ROOT, finish, write

ICONS = [  # name, where from
    ('kBrokenImageIcon', 'third_party/blink/public/default_100_percent/blink/broken_image.png'),
]

out = HEAD % 'the pictures in third_party/blink/public'
out += 'const\n'
for name, path in ICONS:
    where = subprocess.run([ROOT + '/tools/upstream.sh', path], check=True, stdout=subprocess.PIPE, text=True)
    with open(os.path.join(ROOT, where.stdout.strip()), 'rb') as f:
        data = f.read()
    # twenty numbers on a line
    rows = [', '.join(f'${b:02X}' for b in data[i:i + 20]) for i in range(0, len(data), 20)]
    out += f'  {name}: array[0..{len(data) - 1}] of Byte = (\n' + ',\n'.join('    ' + r for r in rows) + ');\n'
write('core/loader/blink.icons.inc', out)

finish("The browser's own pictures are Chromium's.")
