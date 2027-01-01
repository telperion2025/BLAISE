#!/usr/bin/env python3
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
"""Writes src/third_party/icu_calendar/icu_calendar_data.inc: the years of the Chinese, the Korean and the Umm al-Qura
calendar that icu_calendar has tables of.

  tools/calendars.py SOURCES

SOURCES is the directory of the crate icu_calendar 2.2.1.
"""
import datetime
import os
import re
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'src', 'third_party', 'icu_calendar',
                   'icu_calendar_data.inc')
EPOCH = datetime.date(1970, 1, 1).toordinal()
# the first day of the calendar which reckons with 30 years of 10631 days
HIJRA = 227015


def years(path):
    # the tests of the crate at the end of the file have such rows too
    with open(path, encoding='utf-8') as file:
        text = file.read().split('#[test]')[0]
    row = r'YearData::(?:try_)?new\((\d+), \[([ls, ]+)\], (?:(None|Some\(\d+\)), )?gregorian\((\d+), (\d+), (\d+)\)\)'
    # l is a long month of 30 days, s a short one of 29
    first = int(re.search(r'STARTING_YEAR: i32 = (\d+)', text).group(1))
    result = []
    for match in re.finditer(row, text):
        # the first day of the year in our calendar stands last
        year, lengths, leap, *day = match.groups()
        assert int(year) == first + len(result)
        # a bit for each long month
        months = sum(1 << i for i, length in enumerate(lengths.split(', ')) if length == 'l')
        leap = int(re.sub(r'\D', '', leap or '') or 0)
        result.append((int(year), months, leap, datetime.date(*map(int, day)).toordinal()))
    # no row may have been overlooked
    assert len(result) == len(re.findall(r'YearData::(?:try_)?new\(', text))
    return first, result


# the lines of a table in Pascal
def table(name, kind, first, values):
    lines = ['  kFirst%sYear = %d;' % (name, first), '  k%sYears: array[0..%d] of %s = (' % (name, len(values) - 1, kind)]
    line = '   '
    for i, value in enumerate(values):
        word = ' $%X%s' % (value, ',' if i < len(values) - 1 else ');')
        # as many numbers on a line as fit into 120 characters
        if len(line) + len(word) > 120:
            lines.append(line)
            line = '   '
        line += word
    return lines + [line, '']


def main():
    cal = os.path.join(sys.argv[1], 'src', 'cal')
    lines = ['{ Written by tools/calendars.py from the tables of icu_calendar 2.2.1: do not change this by hand. }', '',
             'const',
             '  { bits 0 to 12: which months have 30 days, not 29. 13 to 16: which one is the leap month, or 0. From 17: how',
             '    many days after the 19th of January the year begins }']
    for name, file in ('Chinese', 'china'), ('Korean', 'korea'), ('Qing', 'qing'):
        # the three countries' tables look the same
        first, rows = years(os.path.join(cal, 'east_asian_traditional', file + '_data.rs'))
        # all of a year in one number; the comment written above says which bits are what
        values = [months | leap << 13 | (day - datetime.date(year, 1, 19).toordinal()) << 17
                  for year, months, leap, day in rows]
        lines += table(name, 'LongWord', first, values)
    first, rows = years(os.path.join(cal, 'hijri', 'ummalqura_data.rs'))
    lines += ['  { bits 0 to 11: which months have 30 days, not 29. From 12: the day that the year begins on, less that which',
              '    it should on average, and 8 }']
    lines += table('UmmAlQura', 'Word', first,
                   # the average year of this calendar has 10631 / 30 days, so only the small difference is kept
                   [months | day - HIJRA - (year - 1) * 10631 // 30 + 8 << 12 for year, months, _, day in rows])
    # without the empty line at the end
    with open(OUT, 'w', encoding='utf-8') as file:
        file.write('\n'.join(lines[:-1]) + '\n')


main()
