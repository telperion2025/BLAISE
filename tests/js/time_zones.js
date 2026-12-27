// names of time zones, which of them are the same, and days on which clocks are set
const names = ['UTC', 'utc', 'Etc/UTC', 'Etc/GMT', 'GMT', 'GMT0', 'Etc/GMT+5', 'Etc/GMT-14', 'Zulu', 'Europe/London', 'GB',
  'Europe/Belfast', 'Europe/Jersey', 'Asia/Calcutta', 'asia/kolkata', 'America/New_York', 'US/Eastern', 'EST5EDT', 'EST',
  'America/Panama', 'Africa/Abidjan', 'Africa/Accra', 'Pacific/Apia', 'Antarctica/Troll', 'Asia/Kathmandu', 'Asia/Katmandu',
  'Australia/Lord_Howe', '+05:30', '-0800', '+00:00', '+01', 'EAT', 'PST', 'SystemV/AST4', 'Factory', 'Etc/Unknown',
  'Europe/Atlantis', '', '+24:00', '+01:30:15', '2020-01-01T00:00[Asia/Tokyo]', '2020-01-01T00:00Z', '2020-01-01T00:00+02:00',
  '2020-01-01'];
const zones = [];
for (const name of names)
  try {
    const z = new Temporal.PlainDateTime(2024, 7, 1).toZonedDateTime(name);
    zones.push(z);
    print(name, z.toString(), z.epochMilliseconds);
  } catch (e) { print(name, String(e)); }
for (const a of zones) {
  const same = zones.filter(b => b.withTimeZone('UTC').equals(a.withTimeZone('UTC')) && a.equals(b)).map(b => b.timeZoneId);
  if (same.length > 1) print(same.join(' '));
}
for (const name of ['America/New_York', 'Europe/Dublin', 'Australia/Lord_Howe', 'Asia/Tehran', 'Africa/Casablanca', 'Asia/Tokyo',
  'Pacific/Apia', 'America/St_Johns']) {
  for (const direction of ['next', 'previous']) {
    let z = Temporal.ZonedDateTime.from({ year: 2011, month: 12, day: 20, timeZone: name });
    const found = [];
    for (let i = 0; i < 6 && z; i++) { z = z.getTimeZoneTransition(direction); found.push(String(z)); }
    print(direction, found.join(' '));
  }
  for (const disambiguation of ['compatible', 'earlier', 'later', 'reject'])
    for (const time of ['2024-03-10T02:30', '2024-11-03T01:30', '2024-10-06T02:15', '2011-12-30T12:00'])
      try {
        const z = Temporal.PlainDateTime.from(time).toZonedDateTime(name, { disambiguation });
        print(disambiguation, z.toString(), z.hoursInDay, z.startOfDay().toString());
      } catch (e) { print(disambiguation, time, e.name); }
}
for (const text of ['2010-03-04T23:10:00+11:00[Antarctica/Casey]', '2010-03-05T00:45:00+11:00[Antarctica/Casey]',
  '2010-03-04T23:10:00+08:00[Antarctica/Casey]', '2010-03-05T00:45:00+08:00[Antarctica/Casey]'])
  for (const roundingMode of ['floor', 'halfExpand', 'ceil']) {
    const z = Temporal.ZonedDateTime.from(text);
    print(z.hoursInDay, z.startOfDay().toString(), z.round({ smallestUnit: 'day', roundingMode }).toString());
  }
for (const offset of ['use', 'ignore', 'prefer', 'reject'])
  for (const text of ['2024-07-01T12:00+01:00[America/New_York]', '2024-11-03T01:30-05:00[America/New_York]',
    '2024-07-01T12:00Z[America/New_York]', '2024-07-01T12:00[America/New_York]'])
    try { print(offset, Temporal.ZonedDateTime.from(text, { offset }).toString()); } catch (e) { print(offset, text, String(e)); }
print(Temporal.Now.timeZoneId());
