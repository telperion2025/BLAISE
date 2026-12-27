// all calendars, with days, additions and differences by chance
let s = 12345n; const R = n => { s = (s * 1103515245n + 12345n) % 2147483648n; return Number((s >> 12n) % BigInt(n)); };
const cals = ['iso8601','buddhist','chinese','coptic','dangi','ethiopic','ethioaa','gregory','hebrew','indian','islamic-civil','islamic-tbla','islamic-umalqura','japanese','persian','roc'];
const epoch = Temporal.PlainDate.from('1970-01-01');
const day = () => { const k = R(4); return k == 0 ? R(500000) * 390 - 97500000 : k == 1 ? R(500000) - 250000 : R(60000) - 20000; };
const T = f => { try { return f() } catch (e) { return 'error' } };
const ds = d => d.withCalendar('iso8601').since(epoch).days;
const units = ['day','week','month','year'];
for (const c of cals) {
 let sum = 0;
 for (let i = 0; i < 100; i++) {
  const a = day(), b = a + (R(2) ? R(3000) - 1500 : R(200000) - 100000);
  const d = epoch.add({days: a}).withCalendar(c);
  let o = [c, a, d.year, d.month, d.day, d.monthCode, d.daysInMonth, d.daysInYear, d.dayOfYear, d.monthsInYear, d.inLeapYear, d.era ?? '-', d.eraYear ?? 0].join(' ');
  const y = R(41) - 20, m = R(61) - 30, w = R(11) - 5, dd = R(201) - 100, g = R(2);
  const sg = x => g ? Math.abs(x) : -Math.abs(x);
  const f = R(2);
  o += ' | ' + T(() => ds(d.add({years: sg(y), months: sg(m), weeks: sg(w), days: sg(dd)}, {overflow: f ? 'reject' : 'constrain'})));
  const u = R(4);
  o += ' | ' + T(() => { const e = epoch.add({days: b}).withCalendar(c); const r = d.until(e, {largestUnit: units[u]}); return [r.years, r.months, r.weeks, r.days].join(' ') });
  const mc = R(14), l = R(4) == 0, q = 1 + R(31), yy = d.year + R(7) - 3;
  o += ' | ' + T(() => ds(Temporal.PlainDate.from({calendar: c, year: yy, monthCode: 'M' + String(mc).padStart(2, '0') + (l ? 'L' : ''), day: q}, {overflow: f ? 'reject' : 'constrain'})));
  o += ' | ' + T(() => { const x = Temporal.PlainMonthDay.from({calendar: c, monthCode: 'M' + String(mc).padStart(2, '0') + (l ? 'L' : ''), day: q}, {overflow: f ? 'reject' : 'constrain'}); return x.toString().slice(0, 10) });
  if (i < 8) print(o);
  for (const x of o) sum = (sum * 31 + x.charCodeAt(0)) % 1000000007;
 }
 print(c, sum);
}
