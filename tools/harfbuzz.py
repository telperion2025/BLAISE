#!/usr/bin/env python3
"""harfbuzz.py - make the tables that HarfBuzz generates from Unicode's and
OpenType's lists, and its machines for syllables, from the HarfBuzz that the
pinned Chromium has:  tools/harfbuzz.py [--check]
With --check it only says whether they are still the same.
Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE."""
import os, re, subprocess, sys

from generate import ROOT, finish, listing, write

# the version of HarfBuzz is written down only there
with open(ROOT + '/versions.sh') as f:
    COMMIT = re.search(r'^HARFBUZZ=(\w+)', f.read(), re.M)[1]
FOLDER = '../../harfbuzz/'
HEAD = f'{{ Made by tools/harfbuzz.py from HarfBuzz {COMMIT[:12]}, %s.\n  Do not change it by hand. }}\n'


def fetch(name):
    """a file of HarfBuzz, without comments"""
    path = f'{ROOT}/upstream/harfbuzz-{COMMIT[:12]}/{name}'
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        subprocess.run(['curl', '-fsSL', '--retry', '5', '--retry-all-errors', '-o', path + '.part',
                        f'https://raw.githubusercontent.com/harfbuzz/harfbuzz/{COMMIT}/src/{name}'], check=True)
        # the file gets its name only when all is in it
        os.rename(path + '.part', path)
    with open(path, encoding='utf-8') as f:
        text = f.read()
    # in a grammar # begins a comment
    if name.endswith('.rl'):
        text = re.sub(r'#(?!define|undef|include|if|endif)[^\n]*', '', text)
    return re.sub(r'/\*.*?\*/|//[^\n]*', '', text, flags=re.S)


def tag(name):
    """of four letters, as in a font"""
    return '$' + name.ljust(4).encode().hex().upper()


# the names in calls of HB_TAG, which come as four letters or as four characters
def tags(text):
    return [re.sub(r"[',]", '', m) for m in re.findall(r"HB_TAG\((.*?)\)", text)]


# what stands between two texts
def between(text, start, end='\n};'):
    text = text[text.index(start) + len(start):]
    return text[:text.index(end)]


# --- the names that fonts have for languages

source = fetch('hb-ot-tag-table.hh')
languages = []
# languages with codes of two and of three letters
for name in 'ot_languages2', 'ot_languages3':
    t = tags(between(source, f'LangTag {name}[] = {{'))
    # the language and its name take turns
    languages += zip(t[::2], t[1::2])
# those with more than one name have them in a list of their own
several = tags(between(source, 'ot_languages3_multi_values[] = {'))
for language, offset, count in re.findall(r"\{HB_TAG\((.*?)\),\s*(\d+),\s*(\d+)\}",
                                          between(source, 'ot_languages3_multi[] = {')):
    language = re.sub(r"[',]", '', language)
    languages += [(language, t) for t in several[int(offset):int(offset) + int(count)]]
# those that fonts have no name for
languages += [(t, None) for t in tags(between(source, 'ot_languages3_blocked[] = {'))]
languages = sorted(languages, key=lambda x: x[0])  # keeps the order of the names of one language

out = HEAD % 'src/hb-ot-tag-table.hh'
out += 'const\n  { a language of ISO 639 and a name for it, the preferred one first; 0: there is none }\n'
out += f'  kLanguageTags: array[0..{len(languages) - 1}, 0..1] of THbTag = (\n'
out += listing([f'({tag(a)}, {tag(b) if b else 0})' for a, b in languages]) + ');\n\n'

# rules for more than the language, in their order
rules = []
# the function that looks at more than the language
body = source[source.index('hb_ot_tags_from_complex_language'):]
body = body[:body.index('\n}\n')]
letter = None
# a part for each first letter of the language, and for the rules before those
for part in re.split(r'(?=\bcase \'\w\':)|(?=\n    if \()', body):
    m = re.match(r"case '(\w)':", part)
    if m:
        letter = m[1]
        continue
    found = tags(part)
    if not found:
        continue
    words = re.findall(r'"([^"]*)"', part)
    # before the first letter: rules for what stands anywhere behind the language
    if letter is None:
        rules.append(('kHasSubtag', '', words[0], found))
    elif 'strcmp' in part:
        rules.append(('kWhole', letter + words[0], '', found))
    elif 'strncmp' in part:
        rules.append(('kStartsAndHasSubtag', letter + words[0], words[1], found))
    else:
        assert 'lang_matches' in part
        rules.append(('kStarts', letter + words[0], '', found))
# none may have been overlooked
assert sum(len(r[3]) for r in rules) == len(tags(body))
out += '  kLanguageRules: array[0..%d] of TLanguageRule = (\n' % (len(rules) - 1)
out += ',\n'.join("    (Kind: %s; Start: '%s'; Subtag: '%s'; Tags: (%s))" %
                  # at most three names
                  (k, a, b, ', '.join((list(map(tag, t)) + ['0', '0', '0'])[:3])) for k, a, b, t in rules) + ');\n'
write(FOLDER + 'harfbuzz.tag_data.inc', out)


# --- tables of characters

def unpack(text, function, words=None):
    """HarfBuzz packs its tables; this is the packed function, run for every character"""
    # the arrays that the function uses, by their names
    arrays = {}
    for name, items in re.findall(r'static const uint\d+_t (\w+_u\d+)\[\d+\]\s*=\s*\{(.*?)\};', text, re.S):
        if name not in arrays:
            arrays[name] = [int(x) if x.isdigit() else words[x] for x in re.sub(r'\s', '', items).strip(',').split(',')]
    # up to which character the function calculates; all behind have one value
    m = re.search(function + r' \(unsigned u\)\s*\{\s*return u<(\d+)u \? \(uint8_t\)\((.*?)\) : (\w+);', text, re.S)
    limit, expression, default = int(m[1]), m[2], m[3]
    # a pointer into an array becomes a slice, and numbers lose the u of C
    expression = re.sub(r'(\w+_u8)\+(\d+)u,', r'\1[\2:],', expression)
    expression = re.sub(r'\b(\d+)u\b', r'\1', expression)
    # this one takes half a byte, so two values fit into each
    nibble = re.search(r'static inline uint8_t (\w+_b4)', text)[1]
    arrays[nibble] = lambda a, i: a[i >> 1] >> ((i & 1) << 2) & 15
    # the slices are made once, not for every character
    for i, piece in enumerate(sorted(set(re.findall(r'\w+\[\d+:\]', expression)))):
        arrays[f'part{i}'] = eval(piece, arrays)
        expression = expression.replace(piece, f'part{i}')
    # what is left of the expression reads the same in Python
    f = eval('lambda u: ' + expression, arrays)
    return [f(u) for u in range(limit)] + [int(default) if default.isdigit() else words[default]]


def runs(values):
    """(first character, value) wherever the value changes"""
    return [(u, v) for u, v in enumerate(values) if u == 0 or v != values[u - 1]]


# character and value in one number
def table(name, comment, items, bits):
    out = f'  {{ {comment} }}\n  {name}: array[0..{len(items) - 1}] of LongWord = (\n'
    return out + listing([f'${u << bits | v:X}' for u, v in items]) + ');\n'


# --- Arabic

source = fetch('hb-ot-shaper-arabic-table.hh')
out = HEAD % 'src/hb-ot-shaper-arabic-table.hh'
out += 'const\n'
out += table('kJoiningTypes', 'from which character on the type is this: the character, and three bits for the type',
             runs(unpack(source, '_hb_arabic_joining_joining_type', {'X': 7})), 3)
# four shapes for each letter
rows = re.findall(r'\{0x(\w+)u, 0x(\w+)u, 0x(\w+)u, 0x(\w+)u\}', between(source, 'shaping_table[][4] ='))
first, last = (int(re.search(r'SHAPING_TABLE_%s\s+0x(\w+)u' % w, source)[1], 16) for w in ('FIRST', 'LAST'))
assert len(rows) == last - first + 1
out += '  { the characters that Unicode has for the shapes of a letter: at the start, in the middle, at the end, alone }\n'
out += f'  kFirstShaped = ${first:04X};\n  kLastShaped = ${last:04X};\n'
out += '  kShapes: array[kFirstShaped..kLastShaped, 0..3] of Word = (\n'
out += listing(['(' + ', '.join('$' + x for x in r) + ')' for r in rows]) + ');\n'
for name, pascal, comment in (('ligature_3_table', 'kLigaturesOf3', 'ligatures: three characters and what they become'),
                              ('ligature_table', 'kLigaturesOf2', 'two characters and what they become'),
                              ('ligature_mark_table', 'kLigaturesOfMarks', 'two marks and what they become')):
    found = []
    # the first character, and then what may follow and what comes of it
    for start, items in re.findall(r'\{ 0x(\w+)u, \{(.*?)\n  \}\}', between(source, name + '[] ='), re.S):
        for parts, ligature in re.findall(r'\{ \{(.*?)\}, 0x(\w+)u\s*\}', items):
            found.append([start] + re.findall(r'0x(\w+)u', parts) + [ligature])
    out += f'  {{ {comment} }}\n  {pascal}: array[0..{len(found) - 1}, 0..{len(found[0]) - 1}] of Word = (\n'
    out += listing(['(' + ', '.join('$' + x for x in r) + ')' for r in found]) + ');\n'
write(FOLDER + 'harfbuzz.shaper_arabic_data.inc', out)


# --- machines that find syllables

class Machine:
    """a Ragel scanner: the longest match wins, and of two the first. Its grammar becomes a machine with as few states
    as there can be"""

    # the numbers for categories and the rules are taken from the grammar as text
    def __init__(self, name):
        text = fetch(f'hb-ot-shaper-{name}-machine.rl')
        self.types = re.findall(r'(\w+),', between(text, f'enum {name}_syllable_type_t {{', '\n}'))
        grammar = between(text[text.index('export '):], '', '}%%')
        self.categories = {n: int(v) for n, v in re.findall(r'export (\w+)\s*=\s*(\d+);', grammar)}
        self.rules = {n: e for n, e in re.findall(r'^(\w+)\s*=\s*([^;]+);', re.sub(r'export[^;]*;', '', grammar), re.M)}
        # the ways from each state with a character, and those without
        self.next, self.empty = [], []
        start = self.state()
        self.ends = {}
        # one line for each kind of syllable; the one that stands first wins
        for i, (e, kind) in enumerate(re.findall(r'^\s*([^;|\n]+(?:\|[^=\n]+)?)=> \{ found_syllable \((\w+)\)',
                                                 grammar, re.M)):
            a, b = self.parse(e)
            self.empty[start].append(a)
            self.ends[b] = (i, self.types.index(kind))
        self.determine(start)

    def state(self):
        self.next.append([])
        self.empty.append([])
        return len(self.next) - 1

    # each part becomes two states, a start and an end, with all ways between them
    def parse(self, text):
        self.tokens = re.findall(r'\w+|[|*+?().]', text)
        saved = self.tokens
        result = self.choice()
        assert not saved, text
        return result

    # one of several
    def choice(self):
        a, b = self.state(), self.state()
        while True:
            x, y = self.sequence()
            self.empty[a].append(x)
            self.empty[y].append(b)
            if not self.tokens or self.tokens[0] != '|':
                return a, b
            self.tokens.pop(0)

    # one after the other
    def sequence(self):
        a = b = self.state()
        while self.tokens and self.tokens[0] not in '|)':
            if self.tokens[0] == '.':
                self.tokens.pop(0)
                continue
            x, y = self.item()
            self.empty[b].append(x)
            b = y
        return a, b

    # one thing, perhaps with a sign behind it
    def item(self):
        token = self.tokens.pop(0)
        if token == '(':
            a, b = self.choice()
            assert self.tokens.pop(0) == ')'
        # a rule used within another one is read again at each place
        elif token in self.rules:
            saved = self.tokens
            a, b = self.parse(self.rules[token])
            self.tokens = saved
        else:
            a, b = self.state(), self.state()
            # None is a way for every character
            self.next[a].append((None if token == 'any' else self.categories[token], b))
        while self.tokens and self.tokens[0] in '*+?':
            sign = self.tokens.pop(0)
            x, y = self.state(), self.state()
            self.empty[x].append(a)
            self.empty[b].append(y)
            # * and ? may leave it out
            if sign != '+':
                self.empty[x].append(y)
            # * and + may do it again
            if sign != '?':
                self.empty[b].append(a)
            a, b = x, y
        return a, b

    # all states that can be reached without a character
    def closure(self, states):
        seen, todo = set(states), list(states)
        while todo:
            for s in self.empty[todo.pop()]:
                if s not in seen:
                    seen.add(s)
                    todo.append(s)
        return frozenset(seen)

    # a state of the new machine stands for several of the old one
    def determine(self, start):
        # one letter for all that the grammar does not name
        letters = sorted(set(self.categories.values())) + [None]
        numbers, order, moves = {}, [], []
        todo = [self.closure([start])]
        numbers[todo[0]] = 0
        order.append(todo[0])
        while len(moves) < len(order):
            here, row = order[len(moves)], []
            for letter in letters:
                there = self.closure([b for s in here for c, b in self.next[s] if c is None or c == letter])
                if there and there not in numbers:
                    numbers[there] = len(order)
                    order.append(there)
                row.append(numbers[there] if there else -1)
            moves.append(row)
        # of several ends the first in the grammar counts
        ends = [min((self.ends[s] for s in state if s in self.ends), default=(0, -1))[1] for state in order]
        # states that do the same are one
        group = {s: e for s, e in enumerate(ends)}
        group[-1] = -2
        while True:
            keys = {}
            # then also those from which the same character leads to different ones
            new = {s: keys.setdefault((group[s], tuple(group[t] for t in moves[s])), len(keys))
                   for s in range(len(order))}
            new[-1] = -1
            if len(set(new.values())) == len(set(group.values())):
                break
            group = new
        size = len(keys)
        self.moves, self.end = [None] * size, [None] * size
        for s in range(len(order)):
            self.moves[new[s]] = [new[t] for t in moves[s]]
            self.end[new[s]] = ends[s]
        assert new[0] == 0
        # columns that are the same are one
        columns = list(zip(*self.moves))
        self.columns = list(dict.fromkeys(columns))
        self.column_of = [self.columns.index(columns[letters.index(c) if c in letters else -1])
                          for c in range(max(self.categories.values()) + 2)]


# a name with a large first letter
def pascal(name):
    return name[0].upper() + name[1:]


def machine(m, name):
    out = f'  {{ the kinds of syllable }}\n'
    kinds = [t for t in m.types]
    # the beginning that all names have is left out
    prefix = os.path.commonprefix(kinds)
    prefix = prefix[:prefix.rindex('_') + 1]
    for i, kind in enumerate(kinds):
        out += f"  k{name}{''.join(map(pascal, kind[len(prefix):].split('_')))} = {i};\n"
    out += '  { the column of each category; the last is for all others }\n'
    out += f'  k{name}Columns: array[0..{len(m.column_of) - 1}] of Byte = (\n' + listing(map(str, m.column_of)) + ');\n'
    out += f'  {{ for each state a row with the next one; 255: there is none }}\n'
    out += f'  k{name}Moves: array[0..{len(m.moves) - 1}, 0..{len(m.columns) - 1}] of Byte = (\n'
    # 255 stands for none
    assert len(m.moves) < 255
    rows = ['(' + ', '.join(str(t if t >= 0 else 255) for t in (c[s] for c in m.columns)) + ')'
            for s in range(len(m.moves))]
    out += listing(rows) + ');\n  { the kind that ends in this state; 255: none }\n'
    out += f'  k{name}Ends: array[0..{len(m.end) - 1}] of Byte = (\n'
    return out + listing(str(e if e >= 0 else 255) for e in m.end) + ');\n'


indic, khmer, myanmar, use = map(Machine, ('indic', 'khmer', 'myanmar', 'use'))
categories = {}
# the three machines share their numbers
for m in indic, khmer, myanmar:
    for n, v in m.categories.items():
        assert categories.setdefault(n, v) == v
out = HEAD % 'src/hb-ot-shaper-indic-machine.rl, -khmer-machine.rl and -myanmar-machine.rl'
out += 'const\n  { what a character is in a syllable }\n'
out += ''.join(f'  kOt{pascal(n)} = {v};\n' for n, v in categories.items())
out += machine(indic, 'Indic') + machine(khmer, 'Khmer') + machine(myanmar, 'Myanmar')

source = fetch('hb-ot-shaper-indic-table.cc')
positions = re.findall(r'(\w+) = (\d+)', between(fetch('hb-ot-shaper-indic.hh'), 'enum ot_position_t {', '}'))
positions = {n: int(v) for n, v in positions}
words = {}
names = {**{'OT_' + n: v for n, v in categories.items()}, **positions}
# the table uses short names, which are defined above it
for short, full in re.findall(r'#define (_(?:OT|POS)_\w+)\s+(\w+)', source):
    words[short] = names[full]
# both in one number: what it is, and from bit 6 on where it goes
values = [words['_OT_' + a] | words['_POS_' + b] << 6 for a, b in
          re.findall(r'_\s*\(\s*(\w+),\s*(\w+)\)', between(source, '_hb_indic_values[', '};'))]
kinds = [values[i] for i in unpack(source, '_hb_indic_get_categories_index')]
out += '  { where in a syllable it goes }\n'
out += ''.join('  k' + ''.join(p.capitalize() for p in n.split('_')) + f' = {v};\n' for n, v in positions.items())
out += table('kIndicCategories', 'from which character on: the character, four bits for where it goes and six for what it is',
             runs(kinds), 10)
write(FOLDER + 'harfbuzz.shaper_indic_data.inc', out)

out = HEAD % 'src/hb-ot-shaper-use-machine.rl and hb-ot-shaper-use-table.hh'
out += 'const\n  { what a character is in a syllable }\n'
out += ''.join(f'  kUse{pascal(n)} = {v};\n' for n, v in use.categories.items())
out += machine(use, 'Use')
out += table('kUseCategories', 'from which character on: the character, and eight bits for what it is',
             runs(unpack(fetch('hb-ot-shaper-use-table.hh'), 'hb_use_get_category', use.categories)), 8)
write(FOLDER + 'harfbuzz.shaper_use_data.inc', out)


# --- vowels that would look like another one

scripts = dict(re.findall(r"HB_SCRIPT_(\w+)\s*=\s*HB_TAG\s*\((.*?)\)", fetch('hb-script-list.h')))
found = []
source = fetch('hb-ot-shaper-vowel-constraints.cc')
# one part for each script
for part in re.split(r'case HB_SCRIPT_', source)[1:]:
    script = re.sub(r"[',]", '', scripts[re.match(r'\w+', part)[0]])
    # a list of first characters, and what is asked about the next ones
    bodies = re.findall(r'\n\t  (case 0x[^\n]*)(.*?)(?=\n\t  case|\n\t\})', part, re.S)
    # or a single one
    bodies += [(f'case 0x{f}u', rest) for f, rest in re.findall(r'if \(0x(\w+)u == buffer->cur \(\)(.*?)\}', part, re.S)]
    # none may have been overlooked
    assert len(bodies) == part.count('matched = ') - part.count('matched = false')
    for firsts, body in bodies:
        # a few are about three characters
        third = re.search(r'0x(\w+)u == buffer->cur \(2\)', body)
        seconds = re.findall(r'case 0x(\w+)u', body) or re.findall(r'0x(\w+)u == buffer->cur \(1\)', body)
        assert seconds
        found += [(script, f, s, third[1] if third else '0')
                  for f in re.findall(r'case 0x(\w+)u', firsts) for s in seconds]
out = HEAD % 'src/hb-ot-shaper-vowel-constraints.cc'
out += 'const\n  { the script, two or three characters }\n'
out += f'  kVowelConstraints: array[0..{len(found) - 1}, 0..3] of LongWord = (\n'
out += listing([f'({tag(s)}, ${a}, ${b}, {"$" + c if c != "0" else 0})' for s, a, b, c in found]) + ');\n'
write(FOLDER + 'harfbuzz.vowel_constraints_data.inc', out)

finish('The tables are HarfBuzz\'s.')
