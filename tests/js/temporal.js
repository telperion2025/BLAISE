// dates, times and durations: texts, sums, differences, rounding and what is not allowed
const T = f => { try { const x = f(); return typeof x == 'object' && x ? x.toString() : String(x); } catch (e) { return String(e); } };
const { PlainDate, PlainTime, PlainDateTime, PlainYearMonth, PlainMonthDay, ZonedDateTime, Instant, Duration } = Temporal;
for (const type of [PlainDate, PlainTime, PlainDateTime, PlainYearMonth, PlainMonthDay, ZonedDateTime, Instant, Duration]) {
  for (const text of ['2024-02-29', '2023-02-29', '20240229', '2024-060', '2024-02', '--02-29', '02-29', '12:34', 'T1234', '12:34:60',
    '1234', '2024-02-29T12:34:56.123456789', '2024-02-29 12:34:56,5Z', '2024-02-29T12:34+05:30[Asia/Kolkata][u-ca=hebrew]',
    '2024-02-29[!u-ca=hebrew]', '2024-02-29T00:00[UTC][!foo=bar]', '+002024-02-29', '-000000-01-01', '-271821-04-19',
    '-271821-04-20', '+275760-09-13', '+275760-09-14', 'P1Y2M3W4DT5H6M7.008009001S', '-PT0.5H', 'PT1.5M', 'P1Y-2M', 'P', 'PT', '', 'x'])
    print(type.name, text, T(() => type.from(text)));
  print(type.name, T(() => type()), T(() => type.from()), T(() => type.from(null)), T(() => type.from({})), T(() => type.from(5)),
    T(() => +type.prototype), Object.getOwnPropertyNames(type).join(), Object.getOwnPropertyNames(type.prototype).join());
}
const modes = ['ceil', 'floor', 'expand', 'trunc', 'halfCeil', 'halfFloor', 'halfExpand', 'halfTrunc', 'halfEven'];
const start = PlainDateTime.from('2012-01-31T08:15:30.500600700');
for (const end of ['2012-02-01', '2013-01-31T08:15:30.5006007', '2011-12-31T23:59', '2010-02-28T12:30', '2019-07-15T03:00:00.000000001'])
  for (const [largestUnit, smallestUnit, roundingIncrement] of [['year', 'month', 1], ['month', 'week', 1], ['week', 'day', 2],
    ['day', 'hour', 6], ['hour', 'minute', 15], ['second', 'millisecond', 250], ['year', 'nanosecond', 1], ['year', 'year', 3]])
    print(end, largestUnit, smallestUnit, modes.map(roundingMode =>
      T(() => start.until(end, { largestUnit, smallestUnit, roundingIncrement, roundingMode }))).join(' '),
      T(() => start.since(end, { largestUnit, smallestUnit })));
for (const text of ['P1Y2M3W4DT5H6M7.008009001S', '-P400DT30H', 'PT100000000S', 'P11M30DT23H59M59.999999999S', '-PT0.5S']) {
  const d = Duration.from(text);
  for (const relativeTo of [undefined, '2020-01-31', '2024-03-09T03:00[America/New_York]'])
    for (const unit of ['year', 'month', 'week', 'day', 'hour', 'second', 'nanosecond'])
      print(text, relativeTo, unit, T(() => d.total({ unit, relativeTo })), T(() => d.round({ largestUnit: unit, relativeTo })),
        T(() => d.round({ smallestUnit: unit, relativeTo })));
  print(T(() => d.negated()), T(() => d.abs()), d.sign, d.blank, T(() => d.add('PT1H')), T(() => d.subtract({ days: 1 })),
    T(() => d.toString({ smallestUnit: 'second' })), T(() => d.toString({ fractionalSecondDigits: 2, roundingMode: 'ceil' })),
    JSON.stringify(d), T(() => Duration.compare(d, 'P1D', { relativeTo: '2020-01-01' })));
}
for (const [unit, increment] of [['day', 1], ['hour', 4], ['hour', 5], ['minute', 30], ['second', 1], ['microsecond', 500], ['nanosecond', 7]])
  for (const x of [start, start.toPlainTime(), start.toZonedDateTime('Europe/Paris'), start.toZonedDateTime('UTC').toInstant()])
    print(unit, increment, modes.map(roundingMode => T(() => x.round({ smallestUnit: unit, roundingIncrement: increment, roundingMode }))).join(' '));
for (const overflow of ['constrain', 'reject', 'other'])
  print(T(() => start.add({ months: 1 }, { overflow })), T(() => start.with({ month: 13 }, { overflow })),
    T(() => PlainTime.from({ hour: 25, minute: 3 }, { overflow })), T(() => PlainYearMonth.from({ year: 2020, month: 14 }, { overflow })),
    T(() => PlainMonthDay.from({ monthCode: 'M02', day: 30 }, { overflow })), T(() => PlainDate.from({ year: 2020, day: 1 }, { overflow })));
const d = PlainDate.from('2024-12-30');
print(d.dayOfWeek, d.dayOfYear, d.weekOfYear, d.yearOfWeek, d.daysInWeek, d.daysInMonth, d.daysInYear, d.monthsInYear, d.inLeapYear,
  d.monthCode, d.calendarId, d.era, d.eraYear, T(() => d.withCalendar('gregory').era), T(() => d.withCalendar('hebrew')),
  T(() => d.toPlainDateTime('12:00')), T(() => d.toZonedDateTime('Asia/Tokyo')), T(() => d.toPlainYearMonth()), T(() => d.toPlainMonthDay()),
  T(() => d < d), T(() => PlainDate.compare(d, '2025-01-01')), d.equals('2024-12-30'));
for (const calendarName of ['auto', 'always', 'never', 'critical'])
  print(d.toString({ calendarName }), d.withCalendar('hebrew').toString({ calendarName }));
print(T(() => new PlainDate(-271821, 4, 18)), T(() => new PlainDate(2020, 1.9, 1)), T(() => new Duration(1, -1)),
  T(() => new Duration(2 ** 32)), T(() => new Duration(0.5)), T(() => new Instant(864n * 10n ** 19n + 1n)), T(() => new Instant(5)),
  T(() => Instant.fromEpochMilliseconds(-1)), T(() => Instant.fromEpochNanoseconds(-1n)), T(() => new Date(0).toTemporalInstant()),
  T(() => new Date(NaN).toTemporalInstant()), T(() => new Date(NaN).toTemporalInstant.call(1)));
