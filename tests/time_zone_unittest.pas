{ time_zone_unittest - tests of blaise.time_zone. What they want is what the C
  library of GNU gives.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit time_zone_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, blaise.time_zone, blaise.testing;

{ what the clocks show, and in summer time a star }
function Shown(Seconds: Int64): RawByteString;
var
  T: Ttm;
begin
  localtime_r(Seconds, T);
  Result := Format('%d-%.2d-%.2d %.2d:%.2d:%.2d %d %d', [T.tm_year + 1900, T.tm_mon + 1, T.tm_mday, T.tm_hour,
    T.tm_min, T.tm_sec, T.tm_wday, T.tm_yday]);
  if T.tm_isdst > 0 then Result := Result + '*';
end;

{ and back }
function At(Year, Month, Day, Hour, Minute: LongInt): Int64;
var
  T: Ttm;
begin
  T := Default(Ttm);
  T.tm_year := Year - 1900;
  T.tm_mon := Month - 1;
  T.tm_mday := Day;
  T.tm_hour := Hour;
  T.tm_min := Minute;
  Result := mktime(T);
end;

{ a rule says how far from UTC, and when summer time begins and ends }
procedure Rules;
begin
  { the last Sunday of March and of October }
  EXPECT_TRUE(SetTimeZone('CET-1CEST,M3.5.0,M10.5.0/3'));
  EXPECT_EQ('2026-03-29 01:59:59 0 87', Shown(1774745999));
  EXPECT_EQ('2026-03-29 03:00:00 0 87*', Shown(1774746000));
  EXPECT_EQ('2026-10-25 02:59:59 0 297*', Shown(1792889999));
  EXPECT_EQ('2026-10-25 02:00:00 0 297', Shown(1792890000));

  { summer is around the new year, and there are minutes }
  EXPECT_TRUE(SetTimeZone('AAA-10:30BBB-11,M10.1.0,M4.1.0'));
  EXPECT_EQ('2026-01-01 11:00:00 4 0*', Shown(1767225600));
  EXPECT_EQ('2026-07-01 10:30:00 3 181', Shown(1782864000));

  { a number for a name; a time below 0 }
  EXPECT_TRUE(SetTimeZone('<-02>2<-01>,M3.5.0/-1,M10.5.0/0'));
  EXPECT_EQ('2026-03-28 22:59:59 6 86', Shown(1774745999));
  EXPECT_EQ('2026-03-29 00:00:00 0 87*', Shown(1774746000));

  { days of the year, with and without 29 February }
  EXPECT_TRUE(SetTimeZone('AAA0BBB,J60/0,59/0'));
  EXPECT_EQ('2024-02-28 23:59:59 3 58', Copy(Shown(1709164799), 1, 24));
  EXPECT_TRUE(SetTimeZone('AAA0BBB,J60/0,J61/0'));
  EXPECT_EQ('2024-03-01 01:00:00 5 60*', Shown(1709251200));
  EXPECT_TRUE(SetTimeZone('AAA0BBB,59/0,J61/0'));
  EXPECT_EQ('2024-02-29 01:00:00 4 59*', Shown(1709164800));

  EXPECT_TRUE(SetTimeZone('IST-5:30'));
  EXPECT_EQ('1970-01-01 05:30:00 4 0', Shown(0));
  EXPECT_TRUE(SetTimeZone(''));
  EXPECT_EQ('1970-01-01 00:00:00 4 0', Shown(0));
  EXPECT_EQ('1969-12-31 23:59:59 3 364', Shown(-1));
  ResetTimeZone;
end;

{ names that nobody has, and rules with a mistake; none may read a file outside
  of the folder }
procedure Refused;
const
  kWrong: array[0..11] of RawByteString = ('No/Such/Place', '../../../etc/passwd', 'AB1', 'ABC', 'ABC25:60', 'ABC1DEF,',
    'ABC1DEF,M3.5.0', 'ABC1DEF,M13.1.0,M10.5.0', 'ABC1DEF,M3.6.0,M10.5.0', 'ABC1DEF,J0,J366', 'ABC1DEF,M3.5.0,M10.5.0x',
    '<AB1');
var
  Name: RawByteString;
begin
  for Name in kWrong do
  begin
    EXPECT_FALSE(SetTimeZone(Name), Name);
    { it is UTC then }
    EXPECT_EQ('1970-01-01 00:00:00 4 0', Shown(0), Name);
  end;
  ResetTimeZone;
end;

{ from what the clocks show to the seconds, where an hour comes twice or never }
procedure WhenClocksChange;
begin
  EXPECT_TRUE(SetTimeZone('EST5EDT,M3.2.0,M11.1.0'));
  EXPECT_EQ(1783447200, At(2026, 7, 7, 14, 0));
  { half past one comes twice on 1 November: this is the first }
  EXPECT_EQ(1793511000, At(2026, 11, 1, 1, 30));
  EXPECT_EQ('2026-11-01 01:30:00 0 304*', Shown(1793511000));
  { and half past two never on 8 March: it becomes half past three }
  EXPECT_EQ(1772955000, At(2026, 3, 8, 2, 30));
  EXPECT_EQ('2026-03-08 03:30:00 0 66*', Shown(1772955000));
  { the 0th of January, and the 14th month }
  EXPECT_EQ(At(2025, 12, 31, 12, 0), At(2026, 1, 0, 12, 0));
  EXPECT_EQ(At(2027, 2, 1, 12, 0), At(2026, 14, 1, 12, 0));
  ResetTimeZone;
end;

{ all days of 800 years, there and back }
procedure EveryDay;
var
  Day: Int64;
  T, Before: Ttm;
  Good: Boolean;
begin
  Good := True;
  gmtime_r(-146098 * 86400, Before);
  for Day := -146097 to 146097 do
  begin
    gmtime_r(Day * 86400, T);
    { the next day of the week, and either the next day of the month or the
      first of the next one }
    Good := Good and (timegm(T) = Day * 86400) and (T.tm_wday = (Before.tm_wday + 1) mod 7);
    if T.tm_mday > 1 then
      Good := Good and (T.tm_mday = Before.tm_mday + 1) and (T.tm_mon = Before.tm_mon) and (T.tm_yday = Before.tm_yday + 1)
    else if T.tm_mon > 0 then
      Good := Good and (T.tm_mon = Before.tm_mon + 1) and (T.tm_yday = Before.tm_yday + 1)
    else
      Good := Good and (T.tm_year = Before.tm_year + 1) and (T.tm_yday = 0) and (Before.tm_mon = 11);
    Before := T;
  end;
  EXPECT_TRUE(Good);
end;

procedure RegisterTests;
begin
  TEST('TimeZoneTest', 'Rules', @Rules);
  TEST('TimeZoneTest', 'Refused', @Refused);
  TEST('TimeZoneTest', 'WhenClocksChange', @WhenClocksChange);
  TEST('TimeZoneTest', 'EveryDay', @EveryDay);
end;

end.
