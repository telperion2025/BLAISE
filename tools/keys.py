#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""keys.py - make the tables of the keys of a keyboard, from the pinned
Chromium:  tools/keys.py [--check]
With --check it only says whether they are still the same."""
import re

from generate import HEAD, fetch, finish, listing, write

KEYCODES = 'ui/events/keycodes/'
# the numbers of the X Window System for what a key means
KEYSYM = {name.replace('XK_', '', 1): int(value, 16) for name, value in re.findall(
    r'uint32_t ((?:XF86)?XK_\w+) =\s*(0x[0-9a-fA-F]+)', fetch('keysymdef.h', 'third_party/x11proto/'))}
# the names that scripts see for keys without a letter
DOM_KEY = dict(re.findall(r'^DOM_KEY_(?:MAP|UNI)\("([^"]+)",\s+(\w+)', fetch('dom/dom_key_data.inc', KEYCODES), re.M))
DOM_KEY = {constant: name for name, constant in DOM_KEY.items()}

out = HEAD % 'the files in ui/events/keycodes and third_party/x11proto' + '\nconst\n'

# where the keys are
codes = re.findall(r'^\s*DOM_CODE\((0x\w+), (0x\w+), 0x\w+, (0x\w+), (0x\w+),\s*"(\w+)"',
                   fetch('dom/dom_code_data.inc', KEYCODES), re.M)
rows = [f"(Usb: ${int(u, 16):X}; Evdev: ${int(e, 16):X}; Windows: ${int(w, 16):X}; Mac: ${int(m, 16):X}; Name: '{n}')"
        for u, e, w, m, n in codes if n]
out += '  { Where a key is, as KeyboardEvent.code has it, and its number on USB, in Linux, Windows and macOS. 0 stands\n'
out += '    for none in Linux and Windows, and $FFFF in macOS. }\n'
out += f'  kDomCodes: array[0..{len(rows) - 1}] of TDomCodeEntry = (\n' + ',\n'.join('    ' + r for r in rows) + ');\n\n'

# what they write
text = fetch('keysym_to_unicode.cc', KEYCODES)
chars = sorted({KEYSYM[name]: int(value, 16)
                for name, value in re.findall(r'\{XK_(\w+),\s*(0x[0-9a-fA-F]+)\}', text)}.items())
out += '  { Numbers of X that do not say themselves which character they mean, in rising order: the number, then the\n'
out += '    character. }\n'
out += f'  kKeySymToUnicode: array[0..{len(chars) - 1}, 0..1] of Word = (\n'
out += listing([f'(${a:X}, ${b:X})' for a, b in chars]) + ');\n\n'

# what the others do
text = fetch('keyboard_code_conversion_xkb.cc', KEYCODES)
body = text[text.index('DomKey NonPrintableXKeySymToDomKey('):]
body = body[:body.index('\n}\n')]
names, cases = {}, []
for line in body.split('\n'):
    if m := re.search(r'case XKB_KEY_(\w+):', line):
        cases.append(m[1])
    elif m := re.search(r'return DomKey::(\w+)(?:\((0x\w+)\))?;', line):
        for case in cases:
            if case in KEYSYM:
                if m[2]:
                    names[KEYSYM[case]] = ('Dead', int(m[2], 16))
                elif m[1] in DOM_KEY:
                    names[KEYSYM[case]] = (DOM_KEY[m[1]], 0)
        cases = []
rows = [f"(KeySym: ${k:X}; Dead: ${d:X}; Name: '{n}')" for k, (n, d) in sorted(names.items())]
out += '  { What a key means that writes nothing, as KeyboardEvent.key has it, in the rising order of the numbers of X. Dead is\n'
out += '    the accent that one of the dead keys puts on the next letter. }\n'
out += f'  kKeySymNames: array[0..{len(rows) - 1}] of TKeySymName = (\n' + ',\n'.join('    ' + r for r in rows) + ');\n'
write('ui.key_tables.inc', out, KEYCODES)

finish("The tables of the keys are Chromium's.")
