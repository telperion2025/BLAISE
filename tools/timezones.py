#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""timezones.py - makes src/third_party/icu/icu.timezone_data.inc from the files of ICU that tools/icu.sh fetches:
    tools/timezones.py DIRECTORY OUTPUT
tools/icu.sh calls it."""
import datetime
import os
import re
import sys

# a text in quotation marks, a sign, or a word
TOKEN = re.compile(r'"((?:[^"\\]|\\.)*)"|([{},])|(:?[^\s{},"]+)')


def tokens(path):
    text = open(path, encoding='utf-8-sig').read()
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    text = re.sub(r'//[^\n]*', '', text)
    for m in TOKEN.finditer(text):
        if m.group(1) is not None:
            yield 'text', m.group(1)
        elif m.group(2):
            yield m.group(2), None
        else:
            yield 'word', m.group(3)


def resource(path):
    """A resource bundle: tables become dictionaries, everything else becomes lists of strings."""
    items = list(tokens(path))
    at = 0

    # what stands in braces; within it there may be more of them
    def braces():
        nonlocal at
        at += 1  # {
        table, items_ = {}, []
        while items[at][0] != '}':
            kind, value = items[at]
            if kind == ',':
                at += 1
            elif kind == '{':
                items_.append(braces())
            # :intvector and its like only say what kind of list comes
            elif value.startswith(':') and items[at + 1][0] == '{':
                at += 1
                items_.append(braces())
            elif items[at + 1][0] == '{':
                at += 1
                # a name may have its kind behind a colon
                table[value.split(':')[0] if kind == 'word' else value] = braces()
            else:
                items_.append(value)
                at += 1
        at += 1
        # with names it is a table, without them a list
        return table or items_

    # behind the name of the whole file
    at = 1
    return braces()


def numbers(value):
    return [int(v) for v in value or []]


# the largest number of 32 bits stands for a time that never comes
def minutes(text):
    when = datetime.datetime.strptime(text, '%Y-%m-%d %H:%M')
    return min(int((when - datetime.datetime(1970, 1, 1)).total_seconds() // 60), 2**31 - 1)


class Output:
    def __init__(self):
        self.lines = []

    # as many on a line as fit
    def array(self, name, kind, values, write=str):
        self.lines.append('  %s: array[0..%d] of %s = (' % (name, len(values) - 1, kind))
        line = '    '
        for i, value in enumerate(values):
            text = write(value) + (',' if i < len(values) - 1 else ');')
            if len(line) + len(text) > 118:
                self.lines.append(line.rstrip())
                line = '    '
            line += text + ' '
        self.lines.append(line.rstrip())


# all but plain ASCII as numbers
def quoted(text):
    if text is None:
        return 'nil'
    parts, plain = [], ''
    for byte in text.encode('utf-8'):
        if 32 <= byte < 127:
            plain += "''" if byte == 39 else chr(byte)
        else:
            if plain:
                parts.append("'%s'" % plain)
                plain = ''
            parts.append('#%d' % byte)
    if plain:
        parts.append("'%s'" % plain)
    return ''.join(parts)


def main():
    # the files with the times, with the other names, with the names by year, and with the English words
    source, target = sys.argv[1:]
    zones = resource(os.path.join(source, 'zoneinfo64.txt'))
    types = resource(os.path.join(source, 'timezoneTypes.txt'))
    meta = resource(os.path.join(source, 'metaZones.txt'))['metazoneInfo']
    english = resource(os.path.join(source, 'en.txt'))['zoneStrings']
    names, data = zones['Names'], zones['Zones']
    # looked up by halves later, so they must be sorted
    assert len(names) == len(data) and names == sorted(names)
    rules = sorted(zones['Rules'])

    # a zone that is only another name has the number of the real one
    links = [int(d[0]) if isinstance(d, list) else i for i, d in enumerate(data)]
    records, transitions, offsets, types_of = [], [], [], []
    # what each has goes into long lists that all share, and the zone says where its part begins
    for d in data:
        if isinstance(d, list):
            records.append((0,) * 9)
            continue
        # times before 1901 and after 2038 do not fit into 32 bits, and have two numbers
        pre, middle, post = (numbers(d.get(k)) for k in ('transPre32', 'trans', 'transPost32'))
        # for each time which offset begins then
        kinds = bytes.fromhex(d['typeMap'][0]) if 'typeMap' in d else b''
        assert len(kinds) == len(pre) // 2 + len(middle) + len(post) // 2
        # the rule by which it goes on for ever
        final = 'finalRule' in d
        records.append((len(transitions), len(pre) // 2, len(middle), len(post) // 2, len(offsets), len(types_of),
                        rules.index(d['finalRule'][0]) if final else -1,
                        int(d['finalRaw'][0]) if final else 0, int(d['finalYear'][0]) if final else 0))
        transitions += pre + middle + post
        offsets += numbers(d['typeOffsets'])
        types_of += kinds

    # what they are called: by the names that CLDR keeps
    known, alias = types['typeMap']['timezone'], types['typeAlias']['timezone']
    metazones = sorted(k[5:] for k in english if k.startswith('meta:'))

    # under which name CLDR knows it: its own, or the one that it stands for
    def cldr(i):
        for name in (names[i], names[links[i]]):
            key = name.replace('/', ':')
            if key in known:
                return key
            if key in alias:
                return alias[key][0].replace('/', ':')
        return None

    uses, first, own, own_index = [], [0], [], []
    texts = []

    # the long names: always, in winter and in summer
    def three(entry):
        texts.extend((entry.get('lg', [None])[0], entry.get('ls', [None])[0], entry.get('ld', [None])[0]))

    for name in metazones:
        three(english['meta:' + name])
    keys = [cldr(i) for i in range(len(names))]
    index = {}
    for key in keys:
        if key in index or key is None:
            continue
        index[key] = len(first) - 1
        # which names were used, and from when to when
        for use in meta.get(key, []):
            # without times it was always this one
            start, stop = (use[1], use[2]) if len(use) > 1 else ('1970-01-01 00:00', '9999-12-31 23:59')
            if use[0] in metazones:
                uses.append((metazones.index(use[0]), minutes(start), minutes(stop)))
        first.append(len(uses))
        entry = english.get(key, {})
        # a few zones have a name of their own
        if any(k in entry for k in ('lg', 'ls', 'ld')):
            own_index.append(len(texts) // 3)
            three(entry)
        else:
            own_index.append(0)

    out = Output()
    out.lines += ['{ Made by tools/timezones.py from the files of ICU: the zones of tz %s, and what they are called in' %
                  zones['TZVersion'][0], '  English. Do not change it by hand. }',
                  "  kTimeZoneVersion = '%s';" % zones['TZVersion'][0], '  kZoneCount = %d;' % len(names)]
    out.array('kZoneNames', 'PAnsiChar', names, quoted)
    # two letters for each zone, or none for those that belong to no country
    out.lines.append('  { the country of each, in two letters }')
    regions = ''.join(r if len(r) == 2 else '  ' for r in zones['Regions'])
    assert len(regions) == 2 * len(names)
    out.lines += ['  kZoneRegions: PAnsiChar =']
    rows = [regions[i:i + 110] for i in range(0, len(regions), 110)]
    out.lines += ["    '%s'%s" % (r, ' +' if r is not rows[-1] else ';') for r in rows]
    out.lines.append('  { the one that has its data }')
    out.array('kZoneLinks', 'Word', links)
    out.array('kZones', 'TZone', records, lambda r: '(Transitions: %d; Before32: %d; Count32: %d; After32: %d; Offsets: '
              '%d; Types: %d; Rule: %d; FinalOffset: %d; FinalYear: %d)' % r)
    out.lines.append('  { seconds since 1970 began. Those that are too large have two }')
    out.array('kTransitions', 'LongInt', transitions)
    out.lines.append('  { seconds: of the zone, and how much summer time adds }')
    out.array('kTypeOffsets', 'LongInt', offsets)
    out.array('kTransitionTypes', 'Byte', types_of)
    out.array('kRules', 'TZoneRule', [numbers(zones['Rules'][r]) for r in rules],
              lambda r: '(%s)' % ', '.join(map(str, r)))
    out.lines.append('  { 1 more than the number in the next two, or 0 }')
    out.array('kZoneKeys', 'Word', [0 if k is None else index[k] + 1 for k in keys])
    out.lines.append('  { where in kMetazoneUses it begins. The next one says where it ends }')
    out.array('kFirstMetazoneUse', 'Word', first)
    out.lines.append('  { its own names in kLongNames, or 0 }')
    out.array('kOwnNames', 'Byte', own_index)
    out.lines.append('  { minutes since 1970 began }')
    out.array('kMetazoneUses', 'TMetazoneUse', uses, lambda u: '(Metazone: %d; Start: %d; Stop: %d)' % u)
    out.lines.append('  { three for each: always, in winter and in summer }')
    out.array('kLongNames', 'PAnsiChar', texts, quoted)
    with open(os.path.join(target, 'icu.timezone_data.inc'), 'w') as f:
        f.write('\n'.join(out.lines) + '\n')

    # What Windows calls the zones. 001 is the world: the one that is meant if the country is not known.
    windows = resource(os.path.join(source, 'windowsZones.txt'))['mapTimezones']
    out = Output()
    out.lines = ['{ Made by tools/timezones.py from the files of ICU: what Windows calls the zones, and what others call',
                 '  them. Do not change it by hand. }', 'const']
    rows = ["    ('%s', '%s')" % (name, zones['001'][0]) for name, zones in sorted(windows.items())]
    out.lines.append('  kWindowsZones: array[0..%d, 0..1] of RawByteString = (' % (len(rows) - 1))
    with open(os.path.join(target, 'blaise.windows_zones.inc'), 'w') as f:
        f.write('\n'.join(out.lines) + '\n' + ',\n'.join(rows) + ');\n')


main()
