#!/usr/bin/env python3
"""harfbuzz_shape.py - run HarfBuzz's own tests for shaping, some 6,000, with
tests/harfbuzz_shape.pas:  tools/harfbuzz_shape.py PROGRAM [-v] [WORDS...]
-v shows the tests that fail, WORDS chooses the files whose names have one of
them. The tests come from the HarfBuzz that the pinned Chromium has.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import argparse, collections, os, re, shlex, struct, subprocess, sys, tarfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# the version of HarfBuzz is written down only there
with open(ROOT + '/versions.sh') as f:
    COMMIT = re.search(r'^HARFBUZZ=(\w+)', f.read(), re.M)[1]
FOLDER = f'{ROOT}/upstream/harfbuzz-tests-{COMMIT[:12]}'
# as HarfBuzz numbers them
FLAGS = {'bot': 1, 'eot': 2, 'preserve_default_ignorables': 4, 'remove_default_ignorables': 8,
         'unsafe_to_concat': 32, 'safe_to_insert_tatweel': 64}


# the tests, once; they are not part of this repository
def fetch():
    if os.path.exists(FOLDER):
        return
    os.makedirs(FOLDER + '.part', exist_ok=True)
    archive = FOLDER + '.tar.gz'
    subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-all-errors', '-o', archive,
                    'https://codeload.github.com/harfbuzz/harfbuzz/tar.gz/' + COMMIT], check=True)
    # of the whole source only the fonts and the tests
    with tarfile.open(archive) as tar:
        for member in tar:
            m = re.match(r'[^/]+/test/shape/data/([\w-]+/(?:fonts|tests)/[^/]+)$', member.name)
            if m and member.isfile():
                member.name = m[1]
                tar.extract(member, FOLDER + '.part', filter='data')
    os.remove(archive)
    # the folder gets its name only when all is in it
    os.rename(FOLDER + '.part', FOLDER)


# --- the names of glyphs, which most tests have

# names that every font may use by their numbers
MAC_NAMES = '''.notdef .null nonmarkingreturn space exclam quotedbl numbersign dollar percent ampersand quotesingle
parenleft parenright asterisk plus comma hyphen period slash zero one two three four five six seven eight nine colon
semicolon less equal greater question at A B C D E F G H I J K L M N O P Q R S T U V W X Y Z bracketleft backslash
bracketright asciicircum underscore grave a b c d e f g h i j k l m n o p q r s t u v w x y z braceleft bar braceright
asciitilde Adieresis Aring Ccedilla Eacute Ntilde Odieresis Udieresis aacute agrave acircumflex adieresis atilde aring
ccedilla eacute egrave ecircumflex edieresis iacute igrave icircumflex idieresis ntilde oacute ograve ocircumflex
odieresis otilde uacute ugrave ucircumflex udieresis dagger degree cent sterling section bullet paragraph germandbls
registered copyright trademark acute dieresis notequal AE Oslash infinity plusminus lessequal greaterequal yen mu
partialdiff summation product pi integral ordfeminine ordmasculine Omega ae oslash questiondown exclamdown logicalnot
radical florin approxequal Delta guillemotleft guillemotright ellipsis nonbreakingspace Agrave Atilde Otilde OE oe
endash emdash quotedblleft quotedblright quoteleft quoteright divide lozenge ydieresis Ydieresis fraction currency
guilsinglleft guilsinglright fi fl daggerdbl periodcentered quotesinglbase quotedblbase perthousand Acircumflex
Ecircumflex Aacute Edieresis Egrave Iacute Icircumflex Idieresis Igrave Oacute Ocircumflex apple Ograve Uacute
Ucircumflex Ugrave dotlessi circumflex tilde macron breve dotaccent ring cedilla hungarumlaut ogonek caron Lslash
lslash Scaron scaron Zcaron zcaron brokenbar Eth eth Yacute yacute Thorn thorn minus multiply onesuperior twosuperior
threesuperior onehalf onequarter threequarters franc Gbreve gbreve Idotaccent Scedilla scedilla Cacute cacute Ccaron
ccaron dcroat'''.split()


# the first strings of every CFF font
CFF_NAMES = '''.notdef space exclam quotedbl numbersign dollar percent ampersand quoteright parenleft parenright asterisk plus comma
hyphen period slash zero one two three four five six seven eight nine colon semicolon less equal greater question at A
B C D E F G H I J K L M N O P Q R S T U V W X Y Z bracketleft backslash bracketright asciicircum underscore quoteleft
a b c d e f g h i j k l m n o p q r s t u v w x y z braceleft bar braceright asciitilde exclamdown cent sterling
fraction yen florin section currency quotesingle quotedblleft guillemotleft guilsinglleft guilsinglright fi fl endash
dagger daggerdbl periodcentered paragraph bullet quotesinglbase quotedblbase quotedblright guillemotright ellipsis
perthousand questiondown grave acute circumflex tilde macron breve dotaccent dieresis ring cedilla hungarumlaut ogonek
caron emdash AE ordfeminine Lslash Oslash OE ordmasculine ae dotlessi lslash oslash oe germandbls onesuperior
logicalnot mu trademark Eth onehalf plusminus Thorn onequarter divide brokenbar degree thorn threequarters twosuperior
registered minus eth multiply threesuperior copyright Aacute Acircumflex Adieresis Agrave Aring Atilde Ccedilla Eacute
Ecircumflex Edieresis Egrave Iacute Icircumflex Idieresis Igrave Ntilde Oacute Ocircumflex Odieresis Ograve Otilde
Scaron Uacute Ucircumflex Udieresis Ugrave Yacute Ydieresis Zcaron aacute acircumflex adieresis agrave aring atilde
ccedilla eacute ecircumflex edieresis egrave iacute icircumflex idieresis igrave ntilde oacute ocircumflex odieresis
ograve otilde scaron uacute ucircumflex udieresis ugrave yacute ydieresis zcaron exclamsmall Hungarumlautsmall
dollaroldstyle dollarsuperior ampersandsmall Acutesmall parenleftsuperior parenrightsuperior twodotenleader
onedotenleader zerooldstyle oneoldstyle twooldstyle threeoldstyle fouroldstyle fiveoldstyle sixoldstyle sevenoldstyle
eightoldstyle nineoldstyle commasuperior threequartersemdash periodsuperior questionsmall asuperior bsuperior
centsuperior dsuperior esuperior isuperior lsuperior msuperior nsuperior osuperior rsuperior ssuperior tsuperior ff
ffi ffl parenleftinferior parenrightinferior Circumflexsmall hyphensuperior Gravesmall Asmall Bsmall Csmall Dsmall
Esmall Fsmall Gsmall Hsmall Ismall Jsmall Ksmall Lsmall Msmall Nsmall Osmall Psmall Qsmall Rsmall Ssmall Tsmall Usmall
Vsmall Wsmall Xsmall Ysmall Zsmall colonmonetary onefitted rupiah Tildesmall exclamdownsmall centoldstyle Lslashsmall
Scaronsmall Zcaronsmall Dieresissmall Brevesmall Caronsmall Dotaccentsmall Macronsmall figuredash hypheninferior
Ogoneksmall Ringsmall Cedillasmall questiondownsmall oneeighth threeeighths fiveeighths seveneighths onethird
twothirds zerosuperior foursuperior fivesuperior sixsuperior sevensuperior eightsuperior ninesuperior zeroinferior
oneinferior twoinferior threeinferior fourinferior fiveinferior sixinferior seveninferior eightinferior nineinferior
centinferior dollarinferior periodinferior commainferior Agravesmall Aacutesmall Acircumflexsmall Atildesmall
Adieresissmall Aringsmall AEsmall Ccedillasmall Egravesmall Eacutesmall Ecircumflexsmall Edieresissmall Igravesmall
Iacutesmall Icircumflexsmall Idieresissmall Ethsmall Ntildesmall Ogravesmall Oacutesmall Ocircumflexsmall Otildesmall
Odieresissmall OEsmall Oslashsmall Ugravesmall Uacutesmall Ucircumflexsmall Udieresissmall Yacutesmall Thornsmall
Ydieresissmall 001.000 001.001 001.002 001.003 Black Bold Book Light Medium Regular Roman Semibold'''.split()


# the tables of a font, by their names
def tables(data, index):
    offset = 0
    # not a font of a kind that is read here
    if data[:4] not in (b'\0\1\0\0', b'OTTO', b'true', b'ttcf'):
        return {}
    # a file with several fonts: where this one begins
    if data[:4] == b'ttcf':
        offset, = struct.unpack_from('>L', data, 12 + index * 4)
    count, = struct.unpack_from('>H', data, offset + 4)
    found = {}
    for i in range(count):
        tag, _, start, length = struct.unpack_from('>4sLLL', data, offset + 12 + i * 16)
        found[tag] = data[start:start + length]
    return found


def cff_index(cff, offset):
    """the items and where it ends"""
    count, = struct.unpack_from('>H', cff, offset)
    if count == 0:
        return [], offset + 2
    # how many bytes each offset has
    size = cff[offset + 2]
    offsets = [int.from_bytes(cff[offset + 3 + i * size:][:size], 'big') for i in range(count + 1)]
    base = offset + 2 + (count + 1) * size
    return [cff[base + a:base + b] for a, b in zip(offsets, offsets[1:])], base + offsets[-1]


# the names of the glyphs in a font with CFF outlines
def cff_names(cff):
    # four lists in a row: names of fonts, their descriptions, strings, and subroutines
    _, end = cff_index(cff, cff[2])
    dicts, end = cff_index(cff, end)
    strings, _ = cff_index(cff, end)
    # only numbers of the kind that offsets have matter
    top, stack, i, is_cid, charset, glyphs = dicts[0], [], 0, False, 0, 0
    while i < len(top):
        b = top[i]
        i += 1
        # a command, which uses the numbers in front of it
        if b <= 21:
            if b == 12:
                # this one says that glyphs have numbers in place of names
                is_cid |= top[i] == 30
                i += 1
            # where the names of the glyphs are
            elif b == 15:
                charset = stack[-1]
            # where the glyphs are; here only their number is needed
            elif b == 17:
                glyphs = stack[-1]
            stack = []
        elif b == 28:
            stack.append(struct.unpack_from('>h', top, i)[0])
            i += 2
        elif b == 29:
            stack.append(struct.unpack_from('>l', top, i)[0])
            i += 4
        # a decimal number, half a byte for each digit, up to a digit of 15
        elif b == 30:
            while top[i] & 15 != 15:
                i += 1
            i += 1
            stack.append(0)
        # small numbers take one byte, larger ones two
        elif b <= 246:
            stack.append(b - 139)
        elif b <= 250:
            stack.append((b - 247) * 256 + top[i] + 108)
            i += 1
        else:
            stack.append(-(b - 251) * 256 - top[i] - 108)
            i += 1
    # no names, or one of the three lists that are not written into the font
    if is_cid or charset <= 2:
        return []
    count, = struct.unpack_from('>H', cff, glyphs)
    # the first glyph is always .notdef
    numbers, kind, i = [0], cff[charset], charset + 1
    while len(numbers) < count:
        first, = struct.unpack_from('>H', cff, i)
        left = 0
        i += 2
        # rows of names that follow each other, with the length in one byte or in two
        if kind:
            left = int.from_bytes(cff[i:i + kind], 'big')
            i += kind
        numbers += range(first, first + left + 1)
    strings = CFF_NAMES + [s.decode('latin-1') for s in strings]
    return [strings[n] if n < len(strings) else None for n in numbers[:count]]


# the names of a font are kept, as many tests use the same one
def names(path, index, cache={}):
    """for each glyph its name, as far as it is known"""
    if (path, index) in cache:
        return cache[path, index]
    with open(path, 'rb') as file:
        found = tables(file.read(), index)
    result, post = [], found.get(b'post', b'')
    # exactly the names of the list above
    if post[:4] == b'\0\1\0\0':
        result = list(MAC_NAMES)
    # numbers, below 258 of that list, and from there on of strings in the font
    elif post[:4] == b'\0\2\0\0' and len(post) >= 34:
        count, = struct.unpack_from('>H', post, 32)
        numbers = struct.unpack_from(f'>{count}H', post, 34)
        strings, i = [], 34 + count * 2
        while i < len(post):
            strings.append(post[i + 1:i + 1 + post[i]].decode('latin-1'))
            i += 1 + post[i]
        for n in numbers:
            n -= 258
            result.append(MAC_NAMES[n + 258] if n < 0 else strings[n] if n < len(strings) else None)
    elif b'CFF ' in found:
        result = cff_names(found[b'CFF '])
    cache[path, index] = result
    return result


# --- the tests

# HarfBuzz doesn't run these either: they want other answers than it gives
DISABLED = '''CMAP-3 SHARAN-1 SHBALI-1 SHBALI-2 SHKNDA-2 SHKNDA-3 SHLANA-1 SHLANA-10 SHLANA-2 SHLANA-3 SHLANA-4 SHLANA-5
SHLANA-6 SHLANA-7 SHLANA-8 SHLANA-9'''.split()


# a font that is made to be broken: HarfBuzz checks its table and drops what is wrong, and the port reads on as HarfBuzz
# does in Rust, which has an answer of its own there. And the height of a glyph in vertical text after its settings have
# changed its outline, which Chromium doesn't leave to HarfBuzz: the port's test program reads it as it is without them
KNOWN = {'in-house/harfbust.tests': 1, 'in-house/vertical.tests': 1}


# the words behind a test are those of HarfBuzz's own program
def options(text):
    parser = argparse.ArgumentParser(exit_on_error=False, add_help=False, allow_abbrev=False)
    for name in FLAGS:
        parser.add_argument('--' + name.replace('_', '-'), action='store_true')
    for name in 'no-glyph-names no-positions no-clusters no-advances ned single-par show-flags show-extents'.split():
        parser.add_argument('--' + name, action='store_true')
    for name in 'font-funcs shaper shapers direction script language unicodes-before unicodes-after'.split():
        parser.add_argument('--' + name, default='')
    parser.add_argument('--features', action='append', default=[])
    parser.add_argument('--variations', action='append', default=[])
    parser.add_argument('--font-size', type=int, default=0)
    parser.add_argument('--face-index', type=int, default=0)
    parser.add_argument('--cluster-level', type=int, default=0)
    return parser.parse_known_args(shlex.split(text))


# U+0061,U+0062 becomes 61,62
def characters(text):
    return ','.join('%X' % int(c.strip().removeprefix('U+'), 16) for c in text.split(',')) if text else '-'


def feature(text):
    """as in CSS or in HarfBuzz's own way: -liga, kern=0, aalt[3:5]=2"""
    m = re.fullmatch(r'''\s*([+-]?)["']?([ -~]{1,4}?)["']?\s*(?:\[(\d*)([:;]?)(\d*)\])?(?:\s*=\s*(\w+)|\s+(\w+))?\s*''', text)
    sign, tag, start, colon, end, value, value2 = m.groups()
    value = value or value2 or ('off' if sign == '-' else 'on')
    value = {'on': 1, 'off': 0}[value] if value in ('on', 'off') else int(value)
    first = int(start) if start else 0
    # up to which letter: all, a given one, or only the first one named
    last = 0xFFFFFFFF if start is None else int(end) if end else 0xFFFFFFFF if colon else first + 1
    return f'{tag:4},{value},{first},{last}'


# one line for the port's program, with a tab between its parts
def request(font, o):
    return '\t'.join(map(str, [font, o.face_index, o.font_size, o.direction or '-', o.script or '-', o.language or '-',
                               o.cluster_level, sum(bit for name, bit in FLAGS.items() if getattr(o, name)),
                               ','.join(v.replace(' ', '') for v in o.variations) or '-',
                               characters(o.unicodes_before), characters(o.text), characters(o.unicodes_after)] +
                              [feature(f) for part in o.features for f in part.split(',') if f.strip()]))


def shown(answer, font, o):
    """as HarfBuzz's program shows it"""
    glyph_names = [] if o.no_glyph_names else names(font, o.face_index)
    out, pen_x, pen_y = [], 0, 0
    for item in answer.split('|') if answer else []:
        # what the program gives for each glyph
        glyph, cluster, x, y, dx, dy, flags = map(int, item.split(','))
        # a glyph without a name is called by its number
        name = glyph_names[glyph] if glyph < len(glyph_names) and glyph_names[glyph] else f'gid{glyph}'
        s = str(glyph) if o.no_glyph_names else name
        if not o.no_clusters and not o.ned:
            s += f'={cluster}'
        if not o.no_positions:
            # where it is, not how far on the next one is
            if o.ned or o.no_advances:
                x += pen_x
                y += pen_y
                pen_x += dx
                pen_y += dy
            # left out if it is where one expects it
            if x or y:
                s += f'@{x},{y}'
            if not o.ned and not o.no_advances:
                s += f'+{dx}' + (f',{dy}' if dy else '')
        if o.show_flags and flags:
            s += f'#{flags:X}'
        out.append(s)
    return '[' + '|'.join(out) + ']'


# the lists that say which character has which glyph
def character_tables(found):
    """for what platforms there are some, and whether one is for symbols"""
    cmap = found.get(b'cmap', bytes(4))
    kinds = [struct.unpack_from('>HH', cmap, 4 + i * 8) for i in range(struct.unpack_from('>H', cmap, 2)[0])]
    return {platform for platform, _ in kinds}, (3, 0) in kinds


def why_not(font, o, unknown):
    """what the port doesn't have, or None"""
    if not os.path.exists(font):
        return 'fonts of macOS'
    with open(font, 'rb') as file:
        found = tables(file.read(), o.face_index)
    if o.show_extents or unknown:
        return 'options'
    if o.shaper not in ('', 'ot'):
        return 'another shaper'
    if not found:
        return "Apple's own kind of file"
    kinds, symbols = character_tables(found)
    if kinds == {1}:
        return 'only a Macintosh table of characters'
    # the place where the font says for which characters it was made
    if symbols and found[b'OS/2'][62] in (0xB2, 0xB3):
        return 'old Arabic fonts with characters of their own'
    if b'morx' in found or b'mort' in found or b'kerx' in found or b'trak' in found:
        return "Apple's tables"
    return None


def main():
    args = sys.argv[1:]
    verbose = '-v' in args
    program, *words = [a for a in args if a != '-v']
    # loads the tests if they are not there yet
    fetch()
    tests, left_out = [], collections.Counter()
    for suite in sorted(os.listdir(FOLDER)):
        for name in sorted(os.listdir(f'{FOLDER}/{suite}/tests')):
            if not name.endswith('.tests') or words and not any(w in name for w in words):
                # all files, or those whose names have one of the words
                continue
            skip = 'HarfBuzz leaves it out, too' if name[:-6] in DISABLED else None
            with open(f'{FOLDER}/{suite}/tests/{name}', encoding='utf-8') as file:
                for line in file:
                    line = line.strip()
                    # what follows is for these; ot is HarfBuzz's own
                    m = re.match(r'@shapers?=([\w,]+)', line)
                    if m:
                        skip = None if 'ot' in m[1].split(',') else 'another shaper'
                    if not line or line[0] in '#@':
                        continue
                    # the font, how HarfBuzz's program is called, the characters, and what must come out
                    font, text, unicodes, expected = line.split(';', 3)
                    if expected == '*':
                        left_out['no answer to compare with'] += 1
                        continue
                    font = os.path.normpath(f'{FOLDER}/{suite}/tests/{font.split("@")[0]}')
                    o, unknown = options(text)
                    o.text = unicodes
                    reason = skip or why_not(font, o, unknown)
                    if reason:
                        left_out[reason] += 1
                        continue
                    tests.append((f'{suite}/{name}', font, o, expected, line))
    # all tests in one run, one line for each
    answers = subprocess.run([program], input=''.join(request(t[1], t[2]) + '\n' for t in tests), text=True,
                             stdout=subprocess.PIPE).stdout.split('\n')
    failed = collections.Counter()
    # if the program stopped early, the others have an empty answer
    for (name, font, o, expected, line), answer in zip(tests, answers + [''] * len(tests)):
        got = answer if answer.startswith('error') else shown(answer, font, o)
        if got != expected:
            failed[name] += 1
            if verbose:
                print(f'{name}: {line}\n  {got}')
    for name, count in failed.items():
        print(f'{count:5} {name}')
    print(f'{len(tests)} tests, {sum(failed.values())} failed; left out: ' +
          ', '.join(f'{count} ({reason})' for reason, count in left_out.items()))
    # only more mistakes than are known count
    failed.subtract(KNOWN)
    if all(count <= 0 for count in failed.values()):
        print('no others than those known')
    else:
        sys.exit(1)


main()
