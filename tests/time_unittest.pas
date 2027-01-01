{ time_unittest - ported from base/time/time_unittest.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 telperion2025. BSD licence, see LICENSE.

  Left out, besides the tests for single other systems:
  - MaybeHighRes: there is no MaybeTimeTicksNowIgnoringOverride, for code that
    a signal has interrupted;
  - ConstexprAndTriviallyCopiable, DCheckEqCompiles, DoesNotMessUpFormattingFlags
    and DoesNotMakeStreamBad: they are about C++.
  ToStringOfAnySize is not the original's. }
unit time_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses SysUtils, Math, base.strings.string_view, base.numerics.clamped_math, blaise.time_zone, base.time.time,
  base.time.time_override, blaise.platform, blaise.testing;

{ a zone that never changes its clocks }
const
  kHonoluluTimeZone = 'HST10';
  kHonoluluOffsetHours = -10;

  { 15 October 2007, 12:45:00 PDT }
  kComparisonTimePdt = 1192477500;

type
  TTwoDeltas = array[0..1] of TTimeDelta;

{ what the C library's time() gives }
function SystemSeconds: Int64;
begin
  Result := PlatformTimeOfDay div 1000000;
end;

{ 15 October 2007, 12:45:00, here. In no zone are the clocks put back then }
function ComparisonTimeLocal: TTime;
var
  T: Ttm;
begin
  T := Default(Ttm);
  T.tm_min := 45;
  T.tm_hour := 12;
  T.tm_mday := 15;
  T.tm_mon := 10 - 1;
  T.tm_year := 2007 - 1900;
  Result := TTime.FromTimeT(mktime(T));
end;

function ComparisonTimePdt: TTime;
begin
  Result := TTime.FromTimeT(kComparisonTimePdt);
end;

{ two spans at once }
function Both(A, B: TTimeDelta): TTwoDeltas;
begin
  Result[0] := A;
  Result[1] := B;
end;

{ so that each kind of time can be compared }
procedure EXPECT_EQ(Wanted, Got: TTimeDelta); overload;
begin
  EXPECT_EQ(Wanted.ToInternalValue, Got.ToInternalValue);
end;

procedure EXPECT_EQ(Wanted, Got: TTime); overload;
begin
  EXPECT_EQ(Wanted.ToInternalValue, Got.ToInternalValue);
end;

procedure EXPECT_EQ(Wanted, Got: TTimeTicks); overload;
begin
  EXPECT_EQ(Wanted.ToInternalValue, Got.ToInternalValue);
end;

{ exactly the same, and not nearly }
procedure EXPECT_EQ(Wanted, Got: Double); overload;
begin
  EXPECT_TRUE(Wanted = Got);
end;

procedure TimeTestOutOfBounds_FromExplodedOutOfBoundsTime;
const
  kMin = Low(LongInt);
  kMax = High(LongInt);
  { year, month, day of the week, day, hour, minute, second, millisecond; and could there be such a time? }
  kDateTestData: array[0..17, 0..8] of LongInt = (
    { 31 February and 31 April }
    (2016, 2, 0, 31, 12, 30, 0, 0, 1),
    (2016, 4, 0, 31, 8, 43, 0, 0, 1),
    { one below 0 }
    (2016, -5, 0, 2, 4, 10, 0, 0, 0),
    (2016, 6, 0, -15, 2, 50, 0, 0, 0),
    (2016, 7, 0, 10, -11, 29, 0, 0, 0),
    (2016, 3, 0, 14, 10, -29, 0, 0, 0),
    (2016, 10, 0, 25, 7, 47, -30, 0, 0),
    (2016, 10, 0, 25, 7, 47, 20, -500, 0),
    { one too large }
    (2016, 7, 0, 10, 26, 29, 0, 0, 0),
    (2016, 3, 0, 14, 10, 78, 0, 0, 0),
    (2016, 10, 0, 25, 7, 47, 234, 0, 0),
    (2016, 10, 0, 25, 6, 31, 23, 1643, 0),
    { right, but TTime does not go that far }
    (9840633, 1, 0, 1, 1, 1, 0, 0, 1),
    (-9840633, 1, 0, 1, 1, 1, 0, 0, 1),
    { neither do the numbers themselves }
    (kMin, 1, 0, 1, 1, 1, 0, 0, 1),
    (kMax, 1, 0, 1, 1, 1, 0, 0, 1),
    (2016, kMin, 0, 1, 1, 1, 0, 0, 0),
    (2016, kMax, 0, 1, 1, 1, 0, 0, 0));
var
  i: LongInt;
  Exploded: TTime.TExploded;
  T: TTime;
begin
  { neither here nor in UTC }
  for i := 0 to High(kDateTestData) do
  begin
    Move(kDateTestData[i], Exploded, SizeOf(Exploded));
    EXPECT_EQ(kDateTestData[i, 8] = 1, Exploded.HasValidValues);
    EXPECT_FALSE(TTime.FromUTCExploded(Exploded, T));
    EXPECT_TRUE(T.is_null);
    EXPECT_FALSE(TTime.FromLocalExploded(Exploded, T));
    EXPECT_TRUE(T.is_null);
  end;
end;

procedure TimeTest_DeltaSinceWindowsEpoch;
var
  Delta, ConstexprDelta: TTimeDelta;
  Now, Actual, ShouldBeNull, ConstexprTime: TTime;
begin
  Delta := Microseconds(123);
  EXPECT_EQ(Delta, TTime.FromDeltaSinceWindowsEpoch(Delta).ToDeltaSinceWindowsEpoch);
  Now := TTime.Now;
  Actual := TTime.FromDeltaSinceWindowsEpoch(Now.ToDeltaSinceWindowsEpoch);
  EXPECT_EQ(Now, Actual);
  { Null times should remain null after a round-trip conversion. This is an
    important invariant for the common use case of serialization +
    deserialization. }
  ShouldBeNull := TTime.FromDeltaSinceWindowsEpoch(TTime.FromInternalValue(0).ToDeltaSinceWindowsEpoch);
  EXPECT_TRUE(ShouldBeNull.is_null);
  begin
    ConstexprTime := TTime.FromDeltaSinceWindowsEpoch(Microseconds(123));
    ConstexprDelta := ConstexprTime.ToDeltaSinceWindowsEpoch;
    EXPECT_TRUE(ConstexprDelta = Delta);
  end;
end;

{ seconds since 1970, as C counts them }
procedure TimeTest_TimeT;
begin
  EXPECT_EQ(10, TTime.FromInternalValue(0).FromTimeT(10).ToTimeT);
  EXPECT_EQ(10.0, TTime.FromInternalValue(0).FromTimeT(10).InSecondsFSinceUnixEpoch);
  { Conversions of 0 should stay 0. }
  EXPECT_EQ(0, TTime.FromInternalValue(0).ToTimeT);
  EXPECT_EQ(0, TTime.FromTimeT(0).ToInternalValue);
end;

{ the parts of a time must be as the C library has them }
procedure TimeTest_UTCTimeT;
var
  NowT1, NowT2: Int64;
  Tms: Ttm;
  OurTime1, OurTime2: TTime;
  Exploded: TTime.TExploded;
begin
  { C library time and exploded time. }
  NowT1 := SystemSeconds;
  gmtime_r(NowT1, Tms);
  { Convert to ours. }
  OurTime1 := TTime.FromTimeT(NowT1);
  OurTime1.UTCExplode(Exploded);
  { This will test both our exploding and our time_t -> Time conversion. }
  EXPECT_EQ(Tms.tm_year + 1900, Exploded.year);
  EXPECT_EQ(Tms.tm_mon + 1, Exploded.month);
  EXPECT_EQ(Tms.tm_mday, Exploded.day_of_month);
  EXPECT_EQ(Tms.tm_hour, Exploded.hour);
  EXPECT_EQ(Tms.tm_min, Exploded.minute);
  EXPECT_EQ(Tms.tm_sec, Exploded.second);
  { Convert exploded back to the time struct. }
  EXPECT_TRUE(TTime.FromUTCExploded(Exploded, OurTime2));
  EXPECT_TRUE(OurTime1 = OurTime2);
  NowT2 := OurTime2.ToTimeT;
  EXPECT_EQ(NowT1, NowT2);
end;

{ the same with the time zone of this computer }
procedure TimeTest_LocalTimeT;
var
  NowT1, NowT2: Int64;
  Tms: Ttm;
  OurTime1, OurTime2: TTime;
  Exploded: TTime.TExploded;
begin
  { C library time and exploded time. }
  NowT1 := SystemSeconds;
  localtime_r(NowT1, Tms);
  { Convert to ours. }
  OurTime1 := TTime.FromTimeT(NowT1);
  OurTime1.LocalExplode(Exploded);
  { This will test both our exploding and our time_t -> Time conversion. }
  EXPECT_EQ(Tms.tm_year + 1900, Exploded.year);
  EXPECT_EQ(Tms.tm_mon + 1, Exploded.month);
  EXPECT_EQ(Tms.tm_mday, Exploded.day_of_month);
  EXPECT_EQ(Tms.tm_hour, Exploded.hour);
  EXPECT_EQ(Tms.tm_min, Exploded.minute);
  EXPECT_EQ(Tms.tm_sec, Exploded.second);
  { Convert exploded back to the time struct. }
  EXPECT_TRUE(TTime.FromLocalExploded(Exploded, OurTime2));
  EXPECT_TRUE(OurTime1 = OurTime2);
  NowT2 := OurTime2.ToTimeT;
  EXPECT_EQ(NowT1, NowT2);
end;

{ milliseconds since 1970, as JavaScript counts them }
procedure TimeTest_JsTime;
var
  Epoch, T, Time: TTime;
  WindowsEpoch: Double;
begin
  Epoch := TTime.FromMillisecondsSinceUnixEpoch(0.0);
  EXPECT_EQ(Epoch, TTime.UnixEpoch);
  T := TTime.FromMillisecondsSinceUnixEpoch(700000.3);
  EXPECT_EQ(700.0003, T.InSecondsFSinceUnixEpoch);
  T := TTime.FromSecondsSinceUnixEpoch(800.73);
  EXPECT_EQ(800730.0, T.InMillisecondsFSinceUnixEpoch);
  { 1601-01-01 isn't round-trip with InMillisecondsFSinceUnixEpoch(). }
  WindowsEpoch := -11644473600000.0;
  Time := TTime.FromMillisecondsSinceUnixEpoch(WindowsEpoch);
  EXPECT_TRUE(Time.is_null);
  EXPECT_TRUE(WindowsEpoch <> Time.InMillisecondsFSinceUnixEpoch);
  EXPECT_EQ(WindowsEpoch, Time.InMillisecondsFSinceUnixEpochIgnoringNull);
end;

procedure TimeTest_FromTimeVal;
var
  Now, AlsoNow: TTime;
begin
  Now := TTime.Now;
  AlsoNow := TTime.FromTimeVal(Now.ToTimeVal);
  EXPECT_EQ(Now, AlsoNow);
end;

procedure TimeTest_FromExplodedWithMilliseconds;
var
  Now, Time: TTime;
  Exploded1, Exploded2: TTime.TExploded;
begin
  { Some platform implementations of FromExploded are liable to drop
    milliseconds if we aren't careful. }
  Now := TTime.NowFromSystemTime;
  Exploded1 := Default(TTime.TExploded);
  Now.UTCExplode(Exploded1);
  Exploded1.millisecond := 500;
  EXPECT_TRUE(TTime.FromUTCExploded(Exploded1, Time));
  Exploded2 := Default(TTime.TExploded);
  Time.UTCExplode(Exploded2);
  EXPECT_EQ(Exploded1.millisecond, Exploded2.millisecond);
end;

procedure TimeTest_ZeroIsSymmetric;
var
  ZeroTime: TTime;
begin
  ZeroTime := TTime.FromTimeT(0);
  EXPECT_EQ(0, ZeroTime.ToTimeT);
  EXPECT_EQ(0.0, ZeroTime.InSecondsFSinceUnixEpoch);
end;

{ to its parts and back }
procedure TimeTest_LocalExplode;
var
  A, B: TTime;
  Exploded: TTime.TExploded;
begin
  A := TTime.Now;
  A.LocalExplode(Exploded);
  EXPECT_TRUE(TTime.FromLocalExploded(Exploded, B));
  { The exploded structure doesn't have microseconds, and on Mac & Linux, the
    internal OS conversion uses seconds, which will cause truncation. So we
    can only make sure that the delta is within one second. }
  EXPECT_TRUE(A - B < Seconds(1));
end;

procedure TimeTest_UTCExplode;
var
  A, B: TTime;
  Exploded: TTime.TExploded;
begin
  A := TTime.Now;
  A.UTCExplode(Exploded);
  EXPECT_TRUE(TTime.FromUTCExploded(Exploded, B));
  { The exploded structure doesn't have microseconds, and on Mac & Linux, the
    internal OS conversion uses seconds, which will cause truncation. So we
    can only make sure that the delta is within one second. }
  EXPECT_TRUE(A - B < Seconds(1));
end;

procedure TimeTest_UTCMidnight;
var
  Exploded: TTime.TExploded;
begin
  TTime.Now.UTCMidnight.UTCExplode(Exploded);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
end;

procedure TimeTest_LocalMidnight;
var
  Exploded: TTime.TExploded;
begin
  TTime.Now.LocalMidnight.LocalExplode(Exploded);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
end;

procedure TimeTest_LocalExplodeIsLocal;
var
  ComparisonTimeUtc, TimeFromLocalExploded, TimeFromUtcExploded: TTime;
  UtcExploded, LocalExploded: TTime.TExploded;
begin
  { Set the default time zone to a zone with an offset different from UTC. }
  { the original sets the zone by its name, here it is by its rule: HST, ten hours behind }
  SetTimeZone(kHonoluluTimeZone);
  { The member contains useful values for this test, which uses it as UTC. }
  ComparisonTimeUtc := ComparisonTimeLocal;
  ComparisonTimeUtc.UTCExplode(UtcExploded);
  ComparisonTimeUtc.LocalExplode(LocalExploded);
  { The year, month, and day are the same because the (negative) offset is
    smaller than the hour in the test time. Similarly, there is no underflow
    for hour. }
  EXPECT_EQ(UtcExploded.year, LocalExploded.year);
  EXPECT_EQ(UtcExploded.month, LocalExploded.month);
  EXPECT_EQ(UtcExploded.day_of_week, LocalExploded.day_of_week);
  EXPECT_EQ(UtcExploded.day_of_month, LocalExploded.day_of_month);
  EXPECT_EQ(UtcExploded.hour + kHonoluluOffsetHours, LocalExploded.hour);
  EXPECT_EQ(UtcExploded.minute, LocalExploded.minute);
  EXPECT_EQ(UtcExploded.second, LocalExploded.second);
  EXPECT_EQ(UtcExploded.millisecond, LocalExploded.millisecond);
  EXPECT_TRUE(TTime.FromLocalExploded(LocalExploded, TimeFromLocalExploded));
  EXPECT_EQ(ComparisonTimeUtc, TimeFromLocalExploded);
  { Unexplode the local time using the non-local method.
    The resulting time should be offset hours earlier. }
  EXPECT_TRUE(TTime.FromUTCExploded(LocalExploded, TimeFromUtcExploded));
  EXPECT_EQ(ComparisonTimeUtc + Hours(kHonoluluOffsetHours), TimeFromUtcExploded);
  ResetTimeZone;
end;

procedure TimeTest_LocalMidnightIsLocal;
var
  ComparisonTimeUtc: TTime;
  UtcMidnightExploded, LocalMidnightUtcExploded, LocalMidnightExploded: TTime.TExploded;
begin
  { Set the default time zone to a zone with an offset different from UTC. }
  { the original sets the zone by its name, here it is by its rule: HST, ten hours behind }
  SetTimeZone(kHonoluluTimeZone);
  { The member contains useful values for this test, which uses it as UTC. }
  ComparisonTimeUtc := ComparisonTimeLocal;
  ComparisonTimeUtc.UTCMidnight.UTCExplode(UtcMidnightExploded);
  { Local midnight exploded in UTC will have an offset hour instead of 0. }
  ComparisonTimeUtc.LocalMidnight.UTCExplode(LocalMidnightUtcExploded);
  { The year, month, and day are the same because the (negative) offset is
    smaller than the hour in the test time and thus both midnights round down
    on the same day. }
  EXPECT_EQ(UtcMidnightExploded.year, LocalMidnightUtcExploded.year);
  EXPECT_EQ(UtcMidnightExploded.month, LocalMidnightUtcExploded.month);
  EXPECT_EQ(UtcMidnightExploded.day_of_week, LocalMidnightUtcExploded.day_of_week);
  EXPECT_EQ(UtcMidnightExploded.day_of_month, LocalMidnightUtcExploded.day_of_month);
  EXPECT_EQ(0, UtcMidnightExploded.hour);
  EXPECT_EQ(0 - kHonoluluOffsetHours, LocalMidnightUtcExploded.hour);
  EXPECT_EQ(0, LocalMidnightUtcExploded.minute);
  EXPECT_EQ(0, LocalMidnightUtcExploded.second);
  EXPECT_EQ(0, LocalMidnightUtcExploded.millisecond);
  { Local midnight exploded in local time will have no offset. }
  ComparisonTimeUtc.LocalMidnight.LocalExplode(LocalMidnightExploded);
  EXPECT_EQ(UtcMidnightExploded.year, LocalMidnightExploded.year);
  EXPECT_EQ(UtcMidnightExploded.month, LocalMidnightExploded.month);
  EXPECT_EQ(UtcMidnightExploded.day_of_week, LocalMidnightExploded.day_of_week);
  EXPECT_EQ(UtcMidnightExploded.day_of_month, LocalMidnightExploded.day_of_month);
  EXPECT_EQ(0, LocalMidnightExploded.hour);
  EXPECT_EQ(0, LocalMidnightExploded.minute);
  EXPECT_EQ(0, LocalMidnightExploded.second);
  EXPECT_EQ(0, LocalMidnightExploded.millisecond);
  ResetTimeZone;
end;

{ the time of now as text }
procedure TimeTest_ParseTimeTest1;
var
  CurrentTime: Int64;
  LocalTime: Ttm;
  Text: RawByteString;
  ParsedTime: TTime;
begin
  CurrentTime := SystemSeconds;
  localtime_r(CurrentTime, LocalTime);
  { as asctime writes it }
  Text := Format('%s %s %2d %.2d:%.2d:%.2d %d'#10, [DefaultFormatSettings.ShortDayNames[LocalTime.tm_wday + 1],
    DefaultFormatSettings.ShortMonthNames[LocalTime.tm_mon + 1], LocalTime.tm_mday, LocalTime.tm_hour,
    LocalTime.tm_min, LocalTime.tm_sec, LocalTime.tm_year + 1900]);
  EXPECT_TRUE(TTime.FromString(PAnsiChar(Text), ParsedTime));
  EXPECT_EQ(CurrentTime, ParsedTime.ToTimeT);
end;

procedure TimeTest_DayOfWeekSunday;
var
  Time: TTime;
  Exploded: TTime.TExploded;
begin
  EXPECT_TRUE(TTime.FromString('Sun, 06 May 2012 12:00:00 GMT', Time));
  Time.UTCExplode(Exploded);
  EXPECT_EQ(0, Exploded.day_of_week);
end;

procedure TimeTest_DayOfWeekWednesday;
var
  Time: TTime;
  Exploded: TTime.TExploded;
begin
  EXPECT_TRUE(TTime.FromString('Wed, 09 May 2012 12:00:00 GMT', Time));
  Time.UTCExplode(Exploded);
  EXPECT_EQ(3, Exploded.day_of_week);
end;

procedure TimeTest_DayOfWeekSaturday;
var
  Time: TTime;
  Exploded: TTime.TExploded;
begin
  EXPECT_TRUE(TTime.FromString('Sat, 12 May 2012 12:00:00 GMT', Time));
  Time.UTCExplode(Exploded);
  EXPECT_EQ(6, Exploded.day_of_week);
end;

{ the same moment, written in many ways }
procedure TimeTest_ParseTimeTest2;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('Mon, 15 Oct 2007 19:45:00 GMT', ParsedTime));
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ without a zone it is the time of this computer }
procedure TimeTest_ParseTimeTest3;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('15 Oct 07 12:45:00', ParsedTime));
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

procedure TimeTest_ParseTimeTest4;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('15 Oct 07 19:45 GMT', ParsedTime));
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ with the name of a zone }
procedure TimeTest_ParseTimeTest5;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('Mon Oct 15 12:45 PDT 2007', ParsedTime));
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

procedure TimeTest_ParseTimeTest6;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('Monday, Oct 15, 2007 12:45 PM', ParsedTime));
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

procedure TimeTest_ParseTimeTest7;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('10/15/07 12:45:00 PM', ParsedTime));
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

procedure TimeTest_ParseTimeTest8;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('15-OCT-2007 12:45pm', ParsedTime));
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ in Japan it is already the next day }
procedure TimeTest_ParseTimeTest9;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('16 Oct 2007 4:45-JST (Tuesday)', ParsedTime));
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ the day is in front, as there is no month 15 }
procedure TimeTest_ParseTimeTest10;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('15/10/07 12:45', ParsedTime));
  EXPECT_EQ(ParsedTime, ComparisonTimeLocal);
end;

procedure TimeTest_ParseTimeTest11;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('2007-10-15 12:45:00', ParsedTime));
  EXPECT_EQ(ParsedTime, ComparisonTimeLocal);
end;

procedure TimeTest_ParseTimeTestEpoch0;
var
  ParsedTime: TTime;
begin
  { time_t == epoch == 0 }
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 01:00:00 +0100 1970', ParsedTime));
  EXPECT_EQ(0, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 00:00:00 GMT 1970', ParsedTime));
  EXPECT_EQ(0, ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEpoch1;
var
  ParsedTime: TTime;
begin
  { time_t == 1 second after epoch == 1 }
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 01:00:01 +0100 1970', ParsedTime));
  EXPECT_EQ(1, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 00:00:01 GMT 1970', ParsedTime));
  EXPECT_EQ(1, ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEpoch2;
var
  ParsedTime: TTime;
begin
  { time_t == 2 seconds after epoch == 2 }
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 01:00:02 +0100 1970', ParsedTime));
  EXPECT_EQ(2, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 00:00:02 GMT 1970', ParsedTime));
  EXPECT_EQ(2, ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEpochNeg1;
var
  ParsedTime: TTime;
begin
  { time_t == 1 second before epoch == -1 }
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 00:59:59 +0100 1970', ParsedTime));
  EXPECT_EQ(-1, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Wed Dec 31 23:59:59 GMT 1969', ParsedTime));
  EXPECT_EQ(-1, ParsedTime.ToTimeT);
end;

{ -1 can also mean a mistake, so a time far away must not become -1 }
procedure TimeTest_ParseTimeTestEpochNotNeg1;
var
  ParsedTime: TTime;
begin
  EXPECT_TRUE(TTime.FromString('Wed Dec 31 23:59:59 GMT 2100', ParsedTime));
  EXPECT_TRUE(-1 <> ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEpochNeg2;
var
  ParsedTime: TTime;
begin
  { time_t == 2 seconds before epoch == -2 }
  EXPECT_TRUE(TTime.FromString('Thu Jan 01 00:59:58 +0100 1970', ParsedTime));
  EXPECT_EQ(-2, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Wed Dec 31 23:59:58 GMT 1969', ParsedTime));
  EXPECT_EQ(-2, ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEpoch1960;
var
  ParsedTime: TTime;
begin
  { time_t before Epoch, in 1960 }
  EXPECT_TRUE(TTime.FromString('Wed Jun 29 19:40:01 +0100 1960', ParsedTime));
  EXPECT_EQ(-299999999, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Wed Jun 29 18:40:01 GMT 1960', ParsedTime));
  EXPECT_EQ(-299999999, ParsedTime.ToTimeT);
  EXPECT_TRUE(TTime.FromString('Wed Jun 29 17:40:01 GMT 1960', ParsedTime));
  EXPECT_EQ(-300003599, ParsedTime.ToTimeT);
end;

procedure TimeTest_ParseTimeTestEmpty;
var
  ParsedTime: TTime;
begin
  EXPECT_FALSE(TTime.FromString('', ParsedTime));
end;

procedure TimeTest_ParseTimeTestInvalidString;
var
  ParsedTime: TTime;
begin
  EXPECT_FALSE(TTime.FromString('Monday morning 2000', ParsedTime));
end;

{ a time before 1970 must not be rounded to the wrong side }
procedure TimeTest_ExplodeBeforeUnixEpoch;
var
  KUnixEpochYear: LongInt;
  T: TTime;
  Exploded: TTime.TExploded;
begin
  KUnixEpochYear := 1970;
  { In case this changes (ha!). }
  T := TTime.UnixEpoch - Microseconds(1);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:59 999 milliseconds (and 999 microseconds). }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(59, Exploded.second);
  EXPECT_EQ(999, Exploded.millisecond);
  T := TTime.UnixEpoch - Microseconds(999);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:59 999 milliseconds (and 1 microsecond). }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(59, Exploded.second);
  EXPECT_EQ(999, Exploded.millisecond);
  T := TTime.UnixEpoch - Microseconds(1000);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:59 999 milliseconds. }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(59, Exploded.second);
  EXPECT_EQ(999, Exploded.millisecond);
  T := TTime.UnixEpoch - Microseconds(1001);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:59 998 milliseconds (and 999 microseconds). }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(59, Exploded.second);
  EXPECT_EQ(998, Exploded.millisecond);
  T := TTime.UnixEpoch - Milliseconds(1000);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:59. }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(59, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
  T := TTime.UnixEpoch - Milliseconds(1001);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1969-12-31 23:59:58 999 milliseconds. }
  EXPECT_EQ(KUnixEpochYear - 1, Exploded.year);
  EXPECT_EQ(12, Exploded.month);
  EXPECT_EQ(31, Exploded.day_of_month);
  EXPECT_EQ(23, Exploded.hour);
  EXPECT_EQ(59, Exploded.minute);
  EXPECT_EQ(58, Exploded.second);
  EXPECT_EQ(999, Exploded.millisecond);
  { Make sure we still handle at/after Unix epoch correctly. }
  T := TTime.UnixEpoch;
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-12-31 00:00:00 0 milliseconds. }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
  T := TTime.UnixEpoch + Microseconds(1);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-01-01 00:00:00 0 milliseconds (and 1 microsecond). }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
  T := TTime.UnixEpoch + Microseconds(999);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-01-01 00:00:00 0 milliseconds (and 999 microseconds). }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
  T := TTime.UnixEpoch + Microseconds(1000);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-01-01 00:00:00 1 millisecond. }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(0, Exploded.second);
  EXPECT_EQ(1, Exploded.millisecond);
  T := TTime.UnixEpoch + Milliseconds(1000);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-01-01 00:00:01. }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(1, Exploded.second);
  EXPECT_EQ(0, Exploded.millisecond);
  T := TTime.UnixEpoch + Milliseconds(1001);
  T.UTCExplode(Exploded);
  EXPECT_TRUE(Exploded.HasValidValues);
  { Should be 1970-01-01 00:00:01 1 millisecond. }
  EXPECT_EQ(KUnixEpochYear, Exploded.year);
  EXPECT_EQ(1, Exploded.month);
  EXPECT_EQ(1, Exploded.day_of_month);
  EXPECT_EQ(0, Exploded.hour);
  EXPECT_EQ(0, Exploded.minute);
  EXPECT_EQ(1, Exploded.second);
  EXPECT_EQ(1, Exploded.millisecond);
end;

{ the last time that there is, which also means never }
procedure TimeTest_Max;
var
  Max_: TTime;
begin
  Max_ := TTime.Max;
  EXPECT_TRUE(Max_.is_max);
  EXPECT_TRUE(Max_ = TTime.Max);
  EXPECT_TRUE(Max_ > TTime.Now);
  EXPECT_TRUE(Max_ > TTime.FromInternalValue(0));
  EXPECT_TRUE((TTime.Now - Max_).is_negative);
  EXPECT_TRUE((Max_ - TTime.Now).is_positive);
end;

{ endless stays endless, whichever way it goes }
procedure TimeTest_MaxConversions;
var
  T: TTime;
  Tval: TTimeVal_;
begin
  EXPECT_TRUE(High(Int64) = TTime.Max.ToInternalValue);
  T := TTime.FromSecondsSinceUnixEpoch(Infinity);
  EXPECT_TRUE(T.is_max);
  EXPECT_EQ(Infinity, T.InSecondsFSinceUnixEpoch);
  T := TTime.FromMillisecondsSinceUnixEpoch(Infinity);
  EXPECT_TRUE(T.is_max);
  EXPECT_EQ(Infinity, T.InMillisecondsFSinceUnixEpoch);
  T := TTime.FromTimeT(High(Int64));
  EXPECT_TRUE(T.is_max);
  EXPECT_EQ(High(Int64), T.ToTimeT);
  Tval.tv_sec := High(Int64);
  Tval.tv_usec := TTime.kMicrosecondsPerSecond - 1;
  T := TTime.FromTimeVal(Tval);
  EXPECT_TRUE(T.is_max);
  Tval := T.ToTimeVal;
  EXPECT_EQ(High(Int64), Tval.tv_sec);
  EXPECT_EQ(TTime.kMicrosecondsPerSecond - 1, Tval.tv_usec);
end;

procedure TimeTest_Min;
var
  Min_: TTime;
begin
  Min_ := TTime.Min;
  EXPECT_TRUE(Min_.is_min);
  EXPECT_TRUE(Min_ = TTime.Min);
  EXPECT_TRUE(Min_ < TTime.Now);
  EXPECT_TRUE(Min_ < TTime.FromInternalValue(0));
  EXPECT_TRUE((TTime.Now - Min_).is_positive);
  EXPECT_TRUE((Min_ - TTime.Now).is_negative);
  EXPECT_TRUE(not Min_.is_null);
end;

{ there are seconds that do not fit, and they end at the last ones that do }
procedure TimeTest_TimeTOverflow;
var
  MinPlusOne, MinPlusUnix, MinPlusUnixPlusOne: TTime;
begin
  EXPECT_EQ(High(Int64), TTime.Max.ToTimeT);
  EXPECT_EQ(Low(Int64), TTime.Min.ToTimeT);
  { 1970 is taken away from it, and there it stops at the end }
  MinPlusOne := TTime.FromInternalValue(0) + Microseconds(Low(Int64) + 1);
  EXPECT_FALSE(MinPlusOne.is_min);
  EXPECT_EQ(Low(Int64), MinPlusOne.ToTimeT);
  MinPlusUnix := TTime.FromInternalValue(0) + Microseconds(Low(Int64) + TTime.kTimeTToMicrosecondsOffset);
  EXPECT_FALSE(MinPlusUnix.is_min);
  EXPECT_EQ(Low(Int64), MinPlusUnix.ToTimeT);
  { the first that is far enough from it }
  MinPlusUnixPlusOne := TTime.FromInternalValue(0)
    + Microseconds(Low(Int64) + TTime.kTimeTToMicrosecondsOffset + 1);
  EXPECT_FALSE(MinPlusUnixPlusOne.is_min);
  EXPECT_TRUE(Low(Int64) <> MinPlusUnixPlusOne.ToTimeT);
end;

{ years with more than four digits, and all the other places where time ends for
  somebody }
procedure TimeTest_Explode_Y10KCompliance;
const
  kHalfYear = 365 div 2 * TTime.kMicrosecondsPerDay;
  { where 32 bits of seconds end }
  kYear2038 = TTime.kTimeTToMicrosecondsOffset + High(LongInt) * TTime.kMicrosecondsPerSecond;
  { 1 March 10000 at noon, after 1947 leap years }
  kMarch10000 = TTime.kTimeTToMicrosecondsOffset
    + ((10000 - 1970) * 365 + 1947 + 31 + 29) * TTime.kMicrosecondsPerDay + 12 * TTime.kMicrosecondsPerHour;
  { where the time of Windows ends, and that of ICU, which is a Double }
  kWindowsMax = High(Int64) div 10;
  kIcuMax = TTime.kTimeTToMicrosecondsOffset + (Int64(1) shl 53) * TTime.kMicrosecondsPerMillisecond + 999;

  procedure Check(Micros: Int64; Year, Month, DayOfWeek, DayOfMonth, Hour, Minute, Second, Millisecond: LongInt);
  var
    E: TTime.TExploded;
  begin
    TTime.FromDeltaSinceWindowsEpoch(Microseconds(Micros)).UTCExplode(E);
    EXPECT_TRUE(E.HasValidValues);
    EXPECT_EQ(Year, E.year);
    EXPECT_EQ(Month, E.month);
    EXPECT_EQ(DayOfWeek, E.day_of_week);
    EXPECT_EQ(DayOfMonth, E.day_of_month);
    EXPECT_EQ(Hour, E.hour);
    EXPECT_EQ(Minute, E.minute);
    EXPECT_EQ(Second, E.second);
    EXPECT_EQ(Millisecond, E.millisecond);
  end;

begin
  { a very long time ago }
  Check(Low(Int64), -290677, 12, 4, 23, 19, 59, 5, 224);
  { around 1 January 1601 }
  Check(-kHalfYear, 1600, 7, 1, 3, 0, 0, 0, 0);
  Check(0, 1601, 1, 1, 1, 0, 0, 0, 0);
  Check(kHalfYear, 1601, 7, 1, 2, 0, 0, 0, 0);
  { around 1 January 1970 }
  Check(TTime.kTimeTToMicrosecondsOffset - kHalfYear, 1969, 7, 4, 3, 0, 0, 0, 0);
  Check(TTime.kTimeTToMicrosecondsOffset, 1970, 1, 4, 1, 0, 0, 0, 0);
  Check(TTime.kTimeTToMicrosecondsOffset + kHalfYear, 1970, 7, 4, 2, 0, 0, 0, 0);
  { around 19 January 2038 }
  Check(kYear2038 - kHalfYear, 2037, 7, 2, 21, 3, 14, 7, 0);
  Check(kYear2038, 2038, 1, 2, 19, 3, 14, 7, 0);
  Check(kYear2038 + kHalfYear, 2038, 7, 2, 20, 3, 14, 7, 0);
  { around 1 March 10000 }
  Check(kMarch10000 - kHalfYear, 9999, 9, 3, 1, 12, 0, 0, 0);
  Check(kMarch10000, 10000, 3, 3, 1, 12, 0, 0, 0);
  Check(kMarch10000 + kHalfYear, 10000, 8, 3, 30, 12, 0, 0, 0);
  { around the end of Windows' time }
  Check(kWindowsMax - kHalfYear, 30828, 3, 4, 16, 2, 48, 5, 477);
  Check(kWindowsMax, 30828, 9, 4, 14, 2, 48, 5, 477);
  Check(kWindowsMax + kHalfYear, 30829, 3, 4, 15, 2, 48, 5, 477);
  { and of ICU's }
  Check(kIcuMax - kHalfYear, 287396, 4, 3, 13, 8, 59, 0, 992);
  Check(kIcuMax, 287396, 10, 3, 12, 8, 59, 0, 992);
  Check(kIcuMax + kHalfYear, 287397, 4, 3, 12, 8, 59, 0, 992);
  { a very long time from now }
  Check(High(Int64), 293878, 1, 4, 10, 4, 0, 54, 775);
end;

{ one year more than there is }
procedure TimeTest_FromExploded_MinMax;
var
  E: TTime.TExploded;
  T: TTime;
begin
  { There are only limits on some systems. Here it is TTime that ends }
  EXPECT_EQ(Low(LongInt), TTime.kExplodedMinYear);
  EXPECT_EQ(High(LongInt), TTime.kExplodedMaxYear);
  TTime.Max.UTCExplode(E);
  EXPECT_TRUE(TTime.FromUTCExploded(E, T));
  EXPECT_FALSE(T.is_null);
  Inc(E.year);
  EXPECT_FALSE(TTime.FromUTCExploded(E, T));
  EXPECT_TRUE(T.is_null);
end;

var
  OverrideTime: TTime;

{ a clock that goes on by a second each time it is asked }
function OverrideTimeNow: TTime;
begin
  OverrideTime := OverrideTime + Seconds(1);
  Result := OverrideTime;
end;

{ a test can put its own clock in place of the real one }
procedure TimeTest_NowOverride;
var
  BuildTime: TTime;
  Overrides: TScopedTimeClockOverrides;

  procedure ExpectReal(T: TTime);
  begin
    EXPECT_TRUE(BuildTime < T);
    EXPECT_TRUE(TTime.Max > T);
  end;

begin
  OverrideTime := TTime.UnixEpoch;
  { a time that has been, not long ago }
  EXPECT_TRUE(TTime.FromUTCString('1 Dec 2025 00:00:00', BuildTime));

  ExpectReal(TTime.Now);
  ExpectReal(TimeNowIgnoringOverride);
  ExpectReal(TTime.NowFromSystemTime);
  ExpectReal(TimeNowFromSystemTimeIgnoringOverride);

  Overrides := TScopedTimeClockOverrides.Create(OverrideTimeNow, nil, nil);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(1), TTime.Now);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(2), TTime.Now);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(3), TTime.NowFromSystemTime);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(4), TTime.NowFromSystemTime);
  { these still give the real time, and have not asked the other clock }
  ExpectReal(TimeNowIgnoringOverride);
  ExpectReal(TimeNowFromSystemTimeIgnoringOverride);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(5), TTime.Now);
  EXPECT_EQ(TTime.UnixEpoch + Seconds(6), TTime.NowFromSystemTime);
  Overrides.Free;

  ExpectReal(TTime.Now);
  ExpectReal(TimeNowIgnoringOverride);
  ExpectReal(TTime.NowFromSystemTime);
  ExpectReal(TimeNowFromSystemTimeIgnoringOverride);
end;

{ a sleep of 10 milliseconds is at least about as long }
procedure TimeTicks_Deltas;
var
  i: LongInt;
  Start: TTimeTicks;
  Delta: TTimeDelta;
begin
  for i := 1 to 50 do
  begin
    Start := TTimeTicks.Now;
    PlatformSleep(10000);
    Delta := TTimeTicks.Now - Start;
    { a clock and a sleep of different grain may differ by a little }
    EXPECT_TRUE(Delta.InMilliseconds >= 9);
    EXPECT_TRUE(Delta.InMicroseconds >= 9000);
    EXPECT_EQ(Delta.InSeconds, 0);
  end;
end;

{ a clock that can tell small steps apart }
procedure TimeTicks_HighRes;
const
  kTargetGranularityUs = 15000;
var
  Retries: LongInt;
  Start: TTimeTicks;
  Delta: TTimeDelta;
  Success: Boolean;
begin
  if not TTimeTicks.IsHighResolution then Exit;
  { more than once, since something else may run in between }
  Success := False;
  Retries := 100;
  while not Success and (Retries > 0) do
  begin
    Dec(Retries);
    Start := TTimeTicks.Now;
    { until a millisecond is over }
    repeat Delta := TTimeTicks.Now - Start until Delta.InMilliseconds <> 0;
    Success := Delta.InMicroseconds <= kTargetGranularityUs;
  end;
  EXPECT_TRUE(Success);
end;

{ this one is only as exact as it must be, but never goes ahead }
procedure TimeTicks_LowRes;
var
  Retries: LongInt;
  LowRes: TTimeTicks;
  Delta: TTimeDelta;
  Success: Boolean;
begin
  Success := False;
  Retries := 100;
  while not Success and (Retries > 0) do
  begin
    Dec(Retries);
    LowRes := TTimeTicks.LowResolutionNow;
    Delta := TTimeTicks.Now - LowRes;
    Success := Delta <= Milliseconds(64);
  end;
  EXPECT_TRUE(Success);
  EXPECT_TRUE(Delta >= Milliseconds(0));
end;

var
  OverrideTicks: TTimeTicks;

function OverrideTicksNow: TTimeTicks;
begin
  OverrideTicks := OverrideTicks + Seconds(1);
  Result := OverrideTicks;
end;

{ the same for the clock that is never set }
procedure TimeTicks_NowOverride;
var
  Overrides: TScopedTimeClockOverrides;

  procedure ExpectReal(T: TTimeTicks);
  begin
    EXPECT_TRUE(TTimeTicks.UnixEpoch < T);
    EXPECT_TRUE(TTimeTicks.Max > T);
  end;

begin
  OverrideTicks := TTimeTicks.Min;
  EXPECT_TRUE(TTimeTicks.Min < TTimeTicks.UnixEpoch);
  ExpectReal(TTimeTicks.Now);
  ExpectReal(TimeTicksNowIgnoringOverride);

  Overrides := TScopedTimeClockOverrides.Create(nil, OverrideTicksNow, nil);
  EXPECT_EQ(TTimeTicks.Min + Seconds(1), TTimeTicks.Now);
  EXPECT_EQ(TTimeTicks.Min + Seconds(2), TTimeTicks.Now);
  ExpectReal(TimeTicksNowIgnoringOverride);
  EXPECT_EQ(TTimeTicks.Min + Seconds(3), TTimeTicks.Now);
  Overrides.Free;

  ExpectReal(TTimeTicks.Now);
  ExpectReal(TimeTicksNowIgnoringOverride);
end;

{ and for the coarse one }
procedure TimeTicks_LowResolutionNowOverride;
var
  Overrides: TScopedTimeClockOverrides;

  procedure ExpectReal(T: TTimeTicks);
  begin
    EXPECT_TRUE(TTimeTicks.UnixEpoch < T);
    EXPECT_TRUE(TTimeTicks.Max > T);
  end;

begin
  OverrideTicks := TTimeTicks.Min;
  ExpectReal(TTimeTicks.LowResolutionNow);
  ExpectReal(TimeTicksLowResolutionNowIgnoringOverride);

  Overrides := TScopedTimeClockOverrides.Create(nil, nil, nil, nil, OverrideTicksNow);
  EXPECT_EQ(TTimeTicks.Min + Seconds(1), TTimeTicks.LowResolutionNow);
  EXPECT_EQ(TTimeTicks.Min + Seconds(2), TTimeTicks.LowResolutionNow);
  ExpectReal(TimeTicksLowResolutionNowIgnoringOverride);
  EXPECT_EQ(TTimeTicks.Min + Seconds(3), TTimeTicks.LowResolutionNow);
  Overrides.Free;

  ExpectReal(TTimeTicks.LowResolutionNow);
  ExpectReal(TimeTicksLowResolutionNowIgnoringOverride);
end;

var
  OverrideThreadTicks: TThreadTicks;

function OverrideThreadTicksNow: TThreadTicks;
begin
  OverrideThreadTicks := OverrideThreadTicks + Seconds(1);
  Result := OverrideThreadTicks;
end;

{ and for the one that counts the work of a thread }
procedure ThreadTicks_NowOverride;
var
  Initial: TThreadTicks;
  Overrides: TScopedTimeClockOverrides;

  procedure ExpectReal(T: TThreadTicks);
  begin
    EXPECT_TRUE(Initial <= T);
    EXPECT_TRUE(TThreadTicks.Max > T);
  end;

begin
  OverrideThreadTicks := TThreadTicks.Min;
  Initial := TThreadTicks.Now;
  ExpectReal(TThreadTicks.Now);
  ExpectReal(ThreadTicksNowIgnoringOverride);

  Overrides := TScopedTimeClockOverrides.Create(nil, nil, OverrideThreadTicksNow);
  EXPECT_TRUE(TThreadTicks.Min + Seconds(1) = TThreadTicks.Now);
  EXPECT_TRUE(TThreadTicks.Min + Seconds(2) = TThreadTicks.Now);
  ExpectReal(ThreadTicksNowIgnoringOverride);
  EXPECT_TRUE(TThreadTicks.Min + Seconds(3) = TThreadTicks.Now);
  Overrides.Free;

  ExpectReal(TThreadTicks.Now);
  ExpectReal(ThreadTicksNowIgnoringOverride);
end;

{ time that the processor has worked }
procedure ThreadTicks_ThreadNow;
var
  Start, Finish: TTimeTicks;
  StartThread, FinishThread: TThreadTicks;
begin
  if not TThreadTicks.IsSupported then Exit;
  TThreadTicks.WaitUntilInitialized;
  Start := TTimeTicks.Now;
  StartThread := TThreadTicks.Now;
  EXPECT_TRUE(StartThread > TThreadTicks.FromInternalValue(0));
  PlatformSleep(10000);
  FinishThread := TThreadTicks.Now;
  Finish := TTimeTicks.Now;
  EXPECT_TRUE((FinishThread - StartThread).InMicroseconds >= 0);
  { while it slept the processor did not work for it }
  EXPECT_TRUE((Finish - Start - (FinishThread - StartThread)).InMicroseconds >= 9000);
end;

{ the next beat after a time, if the beats began at Phase }
procedure TimeTicks_SnappedToNextTickBasic;
var
  Phase, Timestamp: TTimeTicks;
  Interval: TTimeDelta;
begin
  Phase := TTimeTicks.FromInternalValue(4000);
  Interval := Microseconds(1000);
  { Timestamp in previous interval. }
  Timestamp := TTimeTicks.FromInternalValue(3500);
  EXPECT_EQ(4000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp in next interval. }
  Timestamp := TTimeTicks.FromInternalValue(4500);
  EXPECT_EQ(5000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp multiple intervals before. }
  Timestamp := TTimeTicks.FromInternalValue(2500);
  EXPECT_EQ(3000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp multiple intervals after. }
  Timestamp := TTimeTicks.FromInternalValue(6500);
  EXPECT_EQ(7000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp on previous interval. }
  Timestamp := TTimeTicks.FromInternalValue(3000);
  EXPECT_EQ(3000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp on next interval. }
  Timestamp := TTimeTicks.FromInternalValue(5000);
  EXPECT_EQ(5000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  { Timestamp equal to phase. }
  Timestamp := TTimeTicks.FromInternalValue(4000);
  EXPECT_EQ(4000, Timestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
end;

procedure TimeTicks_SnappedToNextTickOverflow;
var
  Phase, BigTimestamp: TTimeTicks;
  Interval: TTimeDelta;
begin
  { int(big_timestamp / interval) < 0, so this causes a crash if the number of
    intervals elapsed is attempted to be stored in an int. }
  Phase := TTimeTicks.FromInternalValue(0);
  Interval := Microseconds(4000);
  BigTimestamp := TTimeTicks.FromInternalValue(8635916564000);
  EXPECT_EQ(8635916564000, BigTimestamp.SnappedToNextTick(Phase, Interval).ToInternalValue);
  EXPECT_EQ(8635916564000, BigTimestamp.SnappedToNextTick(BigTimestamp, Interval).ToInternalValue);
end;

var
  OverrideLiveTicks: TLiveTicks;

function OverrideLiveTicksNow: TLiveTicks;
begin
  OverrideLiveTicks := OverrideLiveTicks + Seconds(1);
  Result := OverrideLiveTicks;
end;

{ and for the clock that stands still while the computer sleeps }
procedure LiveTicks_NowOverride;
var
  Initial: TLiveTicks;
  Overrides: TScopedTimeClockOverrides;

  procedure ExpectReal(T: TLiveTicks);
  begin
    EXPECT_TRUE(Initial <= T);
    EXPECT_TRUE(T < TLiveTicks.Max);
  end;

begin
  OverrideLiveTicks := TLiveTicks.Min;
  Initial := TLiveTicks.Now;
  ExpectReal(TLiveTicks.Now);
  ExpectReal(LiveTicksNowIgnoringOverride);

  Overrides := TScopedTimeClockOverrides.Create(nil, nil, nil, OverrideLiveTicksNow);
  EXPECT_TRUE(TLiveTicks.Min + Seconds(1) = TLiveTicks.Now);
  EXPECT_TRUE(TLiveTicks.Min + Seconds(2) = TLiveTicks.Now);
  ExpectReal(LiveTicksNowIgnoringOverride);
  EXPECT_TRUE(TLiveTicks.Min + Seconds(3) = TLiveTicks.Now);
  Overrides.Free;

  ExpectReal(TLiveTicks.Now);
  ExpectReal(LiveTicksNowIgnoringOverride);
end;

{ from one unit to another }
procedure TimeDelta_FromAndIn;
begin
  { static_assert also checks that the contained expression is a constant
    expression, meaning all its components are suitable for initializing global
    variables. }
  EXPECT_TRUE(Days(2) = Hours(48));
  EXPECT_TRUE(Hours(3) = Minutes(180));
  EXPECT_TRUE(Minutes(2) = Seconds(120));
  EXPECT_TRUE(Seconds(2) = Milliseconds(2000));
  EXPECT_TRUE(Milliseconds(2) = Microseconds(2000));
  { with parts of them }
  EXPECT_TRUE(Seconds(2.3) = Milliseconds(2300));
  EXPECT_TRUE(Milliseconds(2.5) = Microseconds(2500));
  EXPECT_TRUE(Days(13).InDays = 13);
  EXPECT_TRUE(Hours(13).InHours = 13);
  EXPECT_TRUE(Minutes(13).InMinutes = 13);
  EXPECT_TRUE(Seconds(13).InSeconds = 13);
  EXPECT_EQ(13.0, Seconds(13).InSecondsF);
  EXPECT_TRUE(Milliseconds(13).InMilliseconds = 13);
  EXPECT_EQ(13.0, Milliseconds(13).InMillisecondsF);
  EXPECT_TRUE(Seconds(13.1).InSeconds = 13);
  EXPECT_EQ(13.1, Seconds(13.1).InSecondsF);
  EXPECT_TRUE(Milliseconds(13.3).InMilliseconds = 13);
  EXPECT_EQ(13.3, Milliseconds(13.3).InMillisecondsF);
  EXPECT_TRUE(Microseconds(13).InMicroseconds = 13);
  EXPECT_TRUE(Microseconds(13.3).InMicroseconds = 13);
  EXPECT_EQ(3.456, Milliseconds(3.45678).InMillisecondsF);
  { smaller than a microsecond is lost }
  EXPECT_TRUE(Nanoseconds(12345).InNanoseconds = 12000);
  EXPECT_TRUE(Nanoseconds(12345.678).InNanoseconds = 12000);
end;

{ on both sides of 0 }
procedure TimeDelta_InRoundsTowardsZero;
begin
  EXPECT_TRUE(Hours(23).InDays = 0);
  EXPECT_TRUE(Hours(-23).InDays = 0);
  EXPECT_TRUE(Minutes(59).InHours = 0);
  EXPECT_TRUE(Minutes(-59).InHours = 0);
  EXPECT_TRUE(Seconds(59).InMinutes = 0);
  EXPECT_TRUE(Seconds(-59).InMinutes = 0);
  EXPECT_TRUE(Milliseconds(999).InSeconds = 0);
  EXPECT_TRUE(Milliseconds(-999).InSeconds = 0);
  EXPECT_TRUE(Microseconds(999).InMilliseconds = 0);
  EXPECT_TRUE(Microseconds(-999).InMilliseconds = 0);
end;

{ down, also below 0 }
procedure TimeDelta_InDaysFloored;
begin
  EXPECT_TRUE(Hours(-25).InDaysFloored = -2);
  EXPECT_TRUE(Hours(-24).InDaysFloored = -1);
  EXPECT_TRUE(Hours(-23).InDaysFloored = -1);
  EXPECT_TRUE(Hours(-1).InDaysFloored = -1);
  EXPECT_TRUE(Hours(0).InDaysFloored = 0);
  EXPECT_TRUE(Hours(1).InDaysFloored = 0);
  EXPECT_TRUE(Hours(23).InDaysFloored = 0);
  EXPECT_TRUE(Hours(24).InDaysFloored = 1);
  EXPECT_TRUE(Hours(25).InDaysFloored = 1);
end;

procedure TimeDelta_InSecondsFloored;
begin
  EXPECT_TRUE(Seconds(13.1).InSecondsFloored = 13);
  EXPECT_TRUE(Seconds(13.9).InSecondsFloored = 13);
  EXPECT_TRUE(Seconds(13).InSecondsFloored = 13);
  EXPECT_TRUE(Milliseconds(1001).InSecondsFloored = 1);
  EXPECT_TRUE(Milliseconds(1000).InSecondsFloored = 1);
  EXPECT_TRUE(Milliseconds(999).InSecondsFloored = 0);
  EXPECT_TRUE(Milliseconds(1).InSecondsFloored = 0);
  EXPECT_TRUE(Milliseconds(0).InSecondsFloored = 0);
  EXPECT_TRUE(Milliseconds(-1).InSecondsFloored = -1);
  EXPECT_TRUE(Milliseconds(-1000).InSecondsFloored = -1);
  EXPECT_TRUE(Milliseconds(-1001).InSecondsFloored = -2);
end;

{ up, also below 0 }
procedure TimeDelta_InMillisecondsRoundedUp;
begin
  EXPECT_TRUE(Microseconds(-1001).InMillisecondsRoundedUp = -1);
  EXPECT_TRUE(Microseconds(-1000).InMillisecondsRoundedUp = -1);
  EXPECT_TRUE(Microseconds(-999).InMillisecondsRoundedUp = 0);
  EXPECT_TRUE(Microseconds(-1).InMillisecondsRoundedUp = 0);
  EXPECT_TRUE(Microseconds(0).InMillisecondsRoundedUp = 0);
  EXPECT_TRUE(Microseconds(1).InMillisecondsRoundedUp = 1);
  EXPECT_TRUE(Microseconds(999).InMillisecondsRoundedUp = 1);
  EXPECT_TRUE(Microseconds(1000).InMillisecondsRoundedUp = 1);
  EXPECT_TRUE(Microseconds(1001).InMillisecondsRoundedUp = 2);
end;

{ what does not fit becomes the largest that does }
procedure TimeDelta_InXXXOverflow;
var
  LargeDelta, LargeNegative: TTimeDelta;
begin
  LargeDelta := Microseconds(High(Int64) - 1);
  EXPECT_TRUE(not LargeDelta.is_max);
  EXPECT_TRUE(High(LongInt) = LargeDelta.InHours);
  EXPECT_TRUE(High(LongInt) = LargeDelta.InMinutes);
  EXPECT_TRUE(High(Int64) = LargeDelta.InNanoseconds);
  LargeNegative := Microseconds(Low(Int64) + 1);
  EXPECT_TRUE(not LargeNegative.is_min);
  EXPECT_TRUE(Low(LongInt) = LargeNegative.InHours);
  EXPECT_TRUE(Low(LongInt) = LargeNegative.InMinutes);
  EXPECT_TRUE(Low(Int64) = LargeNegative.InNanoseconds);
end;

{ seconds and nanoseconds, as Unix has them; there is nothing below 0 }
procedure TimeDelta_TimeSpecConversion;
var
  Delta: TTimeDelta;
  Spec: TTimeSpec_;
  ExpectedExtraMicroseconds: Int64;
begin
  Delta := Seconds(0);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 0);
  EXPECT_EQ(Spec.tv_nsec, 0);
  EXPECT_EQ(Delta, TTimeDelta.FromTimeSpec(Spec));
  Delta := Seconds(1);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 1);
  EXPECT_EQ(Spec.tv_nsec, 0);
  EXPECT_EQ(Delta, TTimeDelta.FromTimeSpec(Spec));
  Delta := Microseconds(1);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 0);
  EXPECT_EQ(Spec.tv_nsec, 1000);
  EXPECT_EQ(Delta, TTimeDelta.FromTimeSpec(Spec));
  Delta := Microseconds(TTime.kMicrosecondsPerSecond + 1);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 1);
  EXPECT_EQ(Spec.tv_nsec, 1000);
  EXPECT_EQ(Delta, TTimeDelta.FromTimeSpec(Spec));
  Delta := Milliseconds(10600) - Seconds(20);
  EXPECT_TRUE(Delta.is_negative);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 0);
  EXPECT_EQ(Spec.tv_nsec, 0);
  EXPECT_TRUE(Delta <> TTimeDelta.FromTimeSpec(Spec));
  Delta := TTimeDelta.Max;
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, TTimeDelta.Max.InSeconds);
  ExpectedExtraMicroseconds := TTimeDelta.Max.InMicroseconds mod TTime.kMicrosecondsPerSecond;
  EXPECT_EQ(Spec.tv_nsec, ExpectedExtraMicroseconds * TTime.kNanosecondsPerMicrosecond);
  EXPECT_EQ(Delta, TTimeDelta.FromTimeSpec(Spec));
  Delta := TTimeDelta.Min;
  EXPECT_TRUE(Delta.is_negative);
  Spec := Delta.ToTimeSpec;
  EXPECT_EQ(Spec.tv_sec, 0);
  EXPECT_EQ(Spec.tv_nsec, 0);
  EXPECT_TRUE(Delta <> TTimeDelta.FromTimeSpec(Spec));
end;

{ how far 1970 is from 1601 }
procedure TimeDelta_WindowsEpoch;
var
  Exploded: TTime.TExploded;
  T: TTime;
begin
  Exploded.year := 1970;
  Exploded.month := 1;
  Exploded.day_of_week := 0;
  { Should be unusued. }
  Exploded.day_of_month := 1;
  Exploded.hour := 0;
  Exploded.minute := 0;
  Exploded.second := 0;
  Exploded.millisecond := 0;
  EXPECT_TRUE(TTime.FromUTCExploded(Exploded, T));
  { Unix 1970 epoch. }
  EXPECT_EQ(11644473600000000, T.ToInternalValue);
  { We can't test 1601 epoch, since the system time functions on Linux
    only compute years starting from 1900. }
end;

{ how often in a second, which is a time as well }
procedure TimeDelta_Hz;
begin
  EXPECT_TRUE(Hertz(1) = Seconds(1));
  EXPECT_EQ(Hertz(0), TTimeDelta.Max);
  EXPECT_TRUE(Hertz(-1) = Seconds(-1));
  EXPECT_TRUE(Hertz(1000) = Milliseconds(1));
  EXPECT_TRUE(Hertz(0.5) = Seconds(2));
  EXPECT_TRUE(Hertz(Infinity) = Microseconds(0));
  EXPECT_TRUE(Seconds(1).ToHz = 1);
  EXPECT_TRUE(TTimeDelta.Max.ToHz = 0);
  EXPECT_TRUE(Seconds(-1).ToHz = -1);
  EXPECT_TRUE(Milliseconds(1).ToHz = 1000);
  EXPECT_TRUE(Seconds(2).ToHz = 0.5);
  EXPECT_EQ(Microseconds(0).ToHz, Infinity);
  { 60 Hz can't be represented exactly. }
  EXPECT_TRUE(Hertz(60) * 60 <> Seconds(1));
  EXPECT_TRUE(Hertz(60).ToHz <> 60);
  EXPECT_EQ(ClampRound(Hertz(60).ToHz), 60);
end;

{ how long, whichever way it goes }
procedure TimeDelta_Magnitude;
var
  Zero, One, NegativeOne, MaxInt64MinusOne, MinInt64PlusTwo: Int64;
begin
  Zero := 0;
  EXPECT_TRUE(Microseconds(Zero) = Microseconds(Zero).magnitude);
  One := 1;
  NegativeOne := -1;
  EXPECT_TRUE(Microseconds(One) = Microseconds(One).magnitude);
  EXPECT_TRUE(Microseconds(One) = Microseconds(NegativeOne).magnitude);
  MaxInt64MinusOne := High(Int64) - 1;
  MinInt64PlusTwo := Low(Int64) + 2;
  EXPECT_TRUE(Microseconds(MaxInt64MinusOne) = Microseconds(MaxInt64MinusOne).magnitude);
  EXPECT_TRUE(Microseconds(MaxInt64MinusOne) = Microseconds(MinInt64PlusTwo).magnitude);
  EXPECT_TRUE(TTimeDelta.Max = TTimeDelta.Min.magnitude);
end;

{ no time at all, for ever, and for ever backwards }
procedure TimeDelta_ZeroMinMax;
var
  Zero, Max_, Min_: TTimeDelta;
begin
  Zero := Default(TTimeDelta);
  EXPECT_TRUE(Zero.is_zero);
  Max_ := TTimeDelta.Max;
  EXPECT_TRUE(Max_.is_max);
  EXPECT_TRUE(Max_ = TTimeDelta.Max);
  EXPECT_TRUE(Max_ > Days(100 * 365));
  EXPECT_TRUE(Max_ > Zero);
  Min_ := TTimeDelta.Min;
  EXPECT_TRUE(Min_.is_min);
  EXPECT_TRUE(Min_ = TTimeDelta.Min);
  EXPECT_TRUE(Min_ < Days(-100 * 365));
  EXPECT_TRUE(Min_ < Zero);
end;

{ for ever stays for ever in all units }
procedure TimeDelta_MaxConversions;
var
  Max_: TTimeDelta;
  MaxInt, MinInt: Int64;
  MaxD, MinD: Double;
begin
  { static_assert also confirms constexpr works as intended. }
  Max_ := TTimeDelta.Max;
  EXPECT_TRUE(Max_.ToInternalValue = High(Int64));
  EXPECT_TRUE(Max_.InDays = High(LongInt));
  EXPECT_TRUE(Max_.InHours = High(LongInt));
  EXPECT_TRUE(Max_.InMinutes = High(LongInt));
  EXPECT_TRUE(Max_.InSecondsF = Infinity);
  EXPECT_TRUE(Max_.InSeconds = High(Int64));
  EXPECT_TRUE(Max_.InMillisecondsF = Infinity);
  EXPECT_TRUE(Max_.InMilliseconds = High(Int64));
  EXPECT_TRUE(Max_.InMillisecondsRoundedUp = High(Int64));
  EXPECT_TRUE(Days(High(Int64)).is_max);
  EXPECT_TRUE(Hours(High(Int64)).is_max);
  EXPECT_TRUE(Minutes(High(Int64)).is_max);
  MaxInt := High(Int64);
  MinInt := Low(Int64);
  EXPECT_TRUE(Seconds(MaxInt div TTime.kMicrosecondsPerSecond + 1).is_max);
  EXPECT_TRUE(Milliseconds(MaxInt div TTime.kMillisecondsPerSecond + 1).is_max);
  EXPECT_TRUE(Microseconds(MaxInt).is_max);
  EXPECT_TRUE(Seconds(MinInt div TTime.kMicrosecondsPerSecond - 1).is_min);
  EXPECT_TRUE(Milliseconds(MinInt div TTime.kMillisecondsPerSecond - 1).is_min);
  EXPECT_TRUE(Microseconds(MinInt).is_min);
  EXPECT_TRUE(Microseconds(Low(Int64)).is_min);
  EXPECT_TRUE(Seconds(Infinity).is_max);
  { Note that max_int/min_int will be rounded when converted to doubles - they
    can't be exactly represented. }
  MaxD := (MaxInt);
  MinD := (MinInt);
  EXPECT_TRUE(Seconds(MaxD / TTime.kMicrosecondsPerSecond + 1).is_max);
  EXPECT_TRUE(Microseconds(MaxD).is_max);
  EXPECT_TRUE(Milliseconds(Infinity).is_max);
  EXPECT_TRUE(Milliseconds(MaxD / TTime.kMillisecondsPerSecond * 2).is_max);
  EXPECT_TRUE(Seconds(MinD / TTime.kMicrosecondsPerSecond - 1).is_min);
  EXPECT_TRUE(Milliseconds(MinD / TTime.kMillisecondsPerSecond * 2).is_min);
end;

{ and so does the other end }
procedure TimeDelta_MinConversions;
var
  Min_: TTimeDelta;
begin
  Min_ := TTimeDelta.Min;
  EXPECT_TRUE(Min_.InDays = Low(LongInt));
  EXPECT_TRUE(Min_.InHours = Low(LongInt));
  EXPECT_TRUE(Min_.InMinutes = Low(LongInt));
  EXPECT_TRUE(Min_.InSecondsF = NegInfinity);
  EXPECT_TRUE(Min_.InSeconds = Low(Int64));
  EXPECT_TRUE(Min_.InMillisecondsF = NegInfinity);
  EXPECT_TRUE(Min_.InMilliseconds = Low(Int64));
  EXPECT_TRUE(Min_.InMillisecondsRoundedUp = Low(Int64));
end;

{ the last one before for ever }
procedure TimeDelta_FiniteMaxMin;
var
  FiniteMax, OneUnit, FiniteMin: TTimeDelta;
begin
  FiniteMax := TTimeDelta.FiniteMax;
  OneUnit := Microseconds(1);
  EXPECT_TRUE(FiniteMax + OneUnit = TTimeDelta.Max);
  EXPECT_TRUE(FiniteMax - OneUnit < FiniteMax);
  FiniteMin := TTimeDelta.FiniteMin;
  EXPECT_TRUE(FiniteMin - OneUnit = TTimeDelta.Min);
  EXPECT_TRUE(FiniteMin + OneUnit > FiniteMin);
end;

{ with all kinds of numbers, on both sides }
procedure TimeDelta_NumericOperators;
var
  D: Double;
  F: Single;
  I: LongInt;
  I64: Int64;
begin
  D := 0.5;
  EXPECT_TRUE(Milliseconds(500) = Milliseconds(1000) * D);
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / D));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) * D));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / D));
  EXPECT_TRUE(Milliseconds(500) = D * Milliseconds(1000));
  F := 0.5;
  EXPECT_TRUE(Milliseconds(500) = Milliseconds(1000) * F);
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / F));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) * F));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / F));
  EXPECT_TRUE(Milliseconds(500) = F * Milliseconds(1000));
  I := 2;
  EXPECT_TRUE(Milliseconds(2000) = Milliseconds(1000) * I);
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / I));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) * I));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / I));
  EXPECT_TRUE(Milliseconds(2000) = I * Milliseconds(1000));
  I64 := 2;
  EXPECT_TRUE(Milliseconds(2000) = Milliseconds(1000) * I64);
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / I64));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) * I64));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / I64));
  EXPECT_TRUE(Milliseconds(2000) = I64 * Milliseconds(1000));
  EXPECT_TRUE(Milliseconds(500) = Milliseconds(1000) * 0.5);
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / 0.5));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) * 0.5));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) / 0.5));
  EXPECT_TRUE(Milliseconds(500) = 0.5 * Milliseconds(1000));
  EXPECT_TRUE(Milliseconds(2000) = Milliseconds(1000) * 2);
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / 2));
  EXPECT_TRUE(Milliseconds(2000) = (Milliseconds(1000) * 2));
  EXPECT_TRUE(Milliseconds(500) = (Milliseconds(1000) / 2));
  EXPECT_TRUE(Milliseconds(2000) = 2 * Milliseconds(1000));
end;

{ spans with each other }
procedure TimeDelta_TimeDeltaOperators;
var
  ElevenSeconds, ThreeSeconds: TTimeDelta;
begin
  ElevenSeconds := Seconds(11);
  ThreeSeconds := Seconds(3);
  EXPECT_TRUE(Seconds(14) = ElevenSeconds + ThreeSeconds);
  EXPECT_TRUE(Seconds(14) = ThreeSeconds + ElevenSeconds);
  EXPECT_TRUE(Seconds(8) = ElevenSeconds - ThreeSeconds);
  EXPECT_TRUE(Seconds(-8) = ThreeSeconds - ElevenSeconds);
  EXPECT_EQ(11.0 / 3.0, ElevenSeconds / ThreeSeconds);
  EXPECT_EQ(3.0 / 11.0, ThreeSeconds / ElevenSeconds);
  EXPECT_TRUE(3 = ElevenSeconds.IntDiv(ThreeSeconds));
  EXPECT_TRUE(0 = ThreeSeconds.IntDiv(ElevenSeconds));
  EXPECT_TRUE(Seconds(2) = ElevenSeconds mod ThreeSeconds);
end;

{ whatever goes too far stays at the end, and does not come out on the other
  side }
procedure TimeDelta_Overflows;
var
  LargeDelta, LargeNegative, OneSecond: TTimeDelta;
  TimeNow: TTime;
  TicksNow: TTimeTicks;
begin
  { Some sanity checks. static_asserts used where possible to verify constexpr
    evaluation at the same time. }
  EXPECT_TRUE(TTimeDelta.Max.is_max);
  EXPECT_TRUE(TTimeDelta.Max.is_positive);
  EXPECT_TRUE((-TTimeDelta.Max).is_negative);
  EXPECT_TRUE(-TTimeDelta.Max = TTimeDelta.Min);
  EXPECT_TRUE(Microseconds(0) > -TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Min.is_min);
  EXPECT_TRUE(TTimeDelta.Min.is_negative);
  EXPECT_TRUE((-TTimeDelta.Min).is_positive);
  EXPECT_TRUE(-TTimeDelta.Min = TTimeDelta.Max);
  EXPECT_TRUE(Microseconds(0) < -TTimeDelta.Min);
  LargeDelta := TTimeDelta.Max - Milliseconds(1);
  LargeNegative := -LargeDelta;
  EXPECT_TRUE(Microseconds(0) > LargeNegative);
  EXPECT_TRUE(not LargeDelta.is_max);
  EXPECT_TRUE(not (-LargeNegative).is_min);
  { Test +, -, * and / operators. }
  OneSecond := Seconds(1);
  EXPECT_TRUE((LargeDelta + OneSecond).is_max);
  EXPECT_TRUE((LargeNegative + (-OneSecond)).is_min);
  EXPECT_TRUE((LargeNegative - OneSecond).is_min);
  EXPECT_TRUE((LargeDelta - (-OneSecond)).is_max);
  EXPECT_TRUE((LargeDelta * 2).is_max);
  EXPECT_TRUE((LargeDelta * -2).is_min);
  EXPECT_TRUE((LargeDelta / 0.5).is_max);
  EXPECT_TRUE((LargeDelta / -0.5).is_min);
  { Test math operators on Max() and Min() values
    Calculations that would overflow are saturated. }
  EXPECT_TRUE(TTimeDelta.Max + OneSecond = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Max * 7 = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.FiniteMax + OneSecond = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Min - OneSecond = TTimeDelta.Min);
  EXPECT_TRUE(TTimeDelta.Min * 7 = TTimeDelta.Min);
  EXPECT_TRUE(TTimeDelta.FiniteMin - OneSecond = TTimeDelta.Min);
  { Division is done by converting to double with Max()/Min() converted to
    +/- infinities. }
  EXPECT_TRUE(TTimeDelta.Max / OneSecond = Infinity);
  EXPECT_TRUE(TTimeDelta.Max / -OneSecond = NegInfinity);
  EXPECT_TRUE(TTimeDelta.Min / OneSecond = NegInfinity);
  EXPECT_TRUE(TTimeDelta.Min / -OneSecond = Infinity);
  EXPECT_TRUE(TTimeDelta.Max.IntDiv(OneSecond) = High(Int64));
  EXPECT_TRUE(TTimeDelta.Max.IntDiv(-OneSecond) = Low(Int64));
  EXPECT_TRUE(TTimeDelta.Min.IntDiv(OneSecond) = Low(Int64));
  EXPECT_TRUE(TTimeDelta.Min.IntDiv(-OneSecond) = High(Int64));
  EXPECT_TRUE(TTimeDelta.Max mod OneSecond = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Max mod -OneSecond = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Min mod OneSecond = TTimeDelta.Min);
  EXPECT_TRUE(TTimeDelta.Min mod -OneSecond = TTimeDelta.Min);
  { Division by zero. }
  EXPECT_TRUE((OneSecond / 0).is_max);
  EXPECT_TRUE((-OneSecond / 0).is_min);
  EXPECT_TRUE((TTimeDelta.Max / 0).is_max);
  EXPECT_TRUE((TTimeDelta.Min / 0).is_min);
  EXPECT_EQ(Infinity, OneSecond / Microseconds(0));
  EXPECT_EQ(NegInfinity, -OneSecond / Microseconds(0));
  EXPECT_EQ(Infinity, TTimeDelta.Max / Microseconds(0));
  EXPECT_EQ(NegInfinity, TTimeDelta.Min / Microseconds(0));
  EXPECT_TRUE(OneSecond.IntDiv(Microseconds(0)) = High(Int64));
  EXPECT_TRUE((-OneSecond).IntDiv(Microseconds(0)) = Low(Int64));
  EXPECT_TRUE(TTimeDelta.Max.IntDiv(Microseconds(0)) = High(Int64));
  EXPECT_TRUE(TTimeDelta.Min.IntDiv(Microseconds(0)) = Low(Int64));
  EXPECT_TRUE(OneSecond mod Microseconds(0) = OneSecond);
  EXPECT_TRUE(-OneSecond mod Microseconds(0) = -OneSecond);
  EXPECT_TRUE(TTimeDelta.Max mod Microseconds(0) = TTimeDelta.Max);
  EXPECT_TRUE(TTimeDelta.Min mod Microseconds(0) = TTimeDelta.Min);
  { Division by infinity. }
  EXPECT_TRUE(LargeDelta / TTimeDelta.Min = 0);
  EXPECT_TRUE(LargeDelta / TTimeDelta.Max = 0);
  EXPECT_TRUE(LargeNegative / TTimeDelta.Min = 0);
  EXPECT_TRUE(LargeNegative / TTimeDelta.Max = 0);
  EXPECT_TRUE(LargeDelta.IntDiv(TTimeDelta.Min) = 0);
  EXPECT_TRUE(LargeDelta.IntDiv(TTimeDelta.Max) = 0);
  EXPECT_TRUE(LargeNegative.IntDiv(TTimeDelta.Min) = 0);
  EXPECT_TRUE(LargeNegative.IntDiv(TTimeDelta.Max) = 0);
  EXPECT_TRUE(OneSecond mod TTimeDelta.Min = OneSecond);
  EXPECT_TRUE(OneSecond mod TTimeDelta.Max = OneSecond);
  { Test that double conversions overflow to infinity. }
  EXPECT_TRUE((LargeDelta + OneSecond).InSecondsF = Infinity);
  EXPECT_TRUE((LargeDelta + OneSecond).InMillisecondsF = Infinity);
  EXPECT_TRUE((LargeDelta + OneSecond).InMicrosecondsF = Infinity);
  { Test op=. }
  EXPECT_TRUE((TTimeDelta.FiniteMax + OneSecond).is_max);
  EXPECT_TRUE((TTimeDelta.FiniteMin + -OneSecond).is_min);
  EXPECT_TRUE((TTimeDelta.FiniteMin - OneSecond).is_min);
  EXPECT_TRUE((TTimeDelta.FiniteMax - -OneSecond).is_max);
  EXPECT_TRUE((TTimeDelta.FiniteMax * 2).is_max);
  EXPECT_TRUE((TTimeDelta.FiniteMin * 1.5).is_min);
  EXPECT_TRUE((TTimeDelta.FiniteMax / 0.5).is_max);
  EXPECT_TRUE((TTimeDelta.FiniteMin / 0.5).is_min);
  EXPECT_TRUE((Seconds(1) mod TTimeDelta.Max) = Seconds(1));
  EXPECT_TRUE((Seconds(1) mod Microseconds(0)) = Seconds(1));
  { Test operations with Time and TimeTicks. }
  EXPECT_TRUE((LargeDelta + TTime.Now).is_max);
  EXPECT_TRUE((LargeDelta + TTimeTicks.Now).is_max);
  EXPECT_TRUE((TTime.Now + LargeDelta).is_max);
  EXPECT_TRUE((TTimeTicks.Now + LargeDelta).is_max);
  TimeNow := TTime.Now;
  EXPECT_EQ(OneSecond, (TimeNow + OneSecond) - TimeNow);
  EXPECT_EQ(-OneSecond, (TimeNow - OneSecond) - TimeNow);
  TicksNow := TTimeTicks.Now;
  EXPECT_EQ(-OneSecond, (TicksNow - OneSecond) - TicksNow);
  EXPECT_EQ(OneSecond, (TicksNow + OneSecond) - TicksNow);
end;

{ up to the next multiple; its sign does not matter }
procedure TimeDelta_CeilToMultiple;
var
  Interval: TTimeDelta;
begin
  for Interval in Both(Seconds(10), Seconds(-10)) do
  begin
    EXPECT_EQ(Microseconds(0).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).CeilToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(9).CeilToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(10).CeilToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(15).CeilToMultiple(Interval), Seconds(20));
    EXPECT_EQ(Seconds(20).CeilToMultiple(Interval), Seconds(20));
    EXPECT_EQ(TTimeDelta.Max.CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-9).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-10).CeilToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-15).CeilToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-20).CeilToMultiple(Interval), Seconds(-20));
    EXPECT_EQ(TTimeDelta.Min.CeilToMultiple(Interval), TTimeDelta.Min);
  end;
  { the next multiple is for ever, or 0 }
  for Interval in Both(TTimeDelta.Max, TTimeDelta.Min) do
  begin
    EXPECT_EQ(Microseconds(0).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(9).CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(10).CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(15).CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(20).CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(TTimeDelta.Max.CeilToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-9).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-10).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-15).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-20).CeilToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(TTimeDelta.Min.CeilToMultiple(Interval), TTimeDelta.Min);
  end;
end;

{ down to the one before }
procedure TimeDelta_FloorToMultiple;
var
  Interval: TTimeDelta;
begin
  for Interval in Both(Seconds(10), Seconds(-10)) do
  begin
    EXPECT_EQ(Microseconds(0).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(9).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(10).FloorToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(15).FloorToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(20).FloorToMultiple(Interval), Seconds(20));
    EXPECT_EQ(TTimeDelta.Max.FloorToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).FloorToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-9).FloorToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-10).FloorToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-15).FloorToMultiple(Interval), Seconds(-20));
    EXPECT_EQ(Seconds(-20).FloorToMultiple(Interval), Seconds(-20));
    EXPECT_EQ(TTimeDelta.Min.FloorToMultiple(Interval), TTimeDelta.Min);
  end;
  for Interval in Both(TTimeDelta.Max, TTimeDelta.Min) do
  begin
    EXPECT_EQ(Microseconds(0).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(9).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(10).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(15).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(20).FloorToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(TTimeDelta.Max.FloorToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).FloorToMultiple(Interval), TTimeDelta.Min);
    EXPECT_EQ(Seconds(-9).FloorToMultiple(Interval), TTimeDelta.Min);
    EXPECT_EQ(Seconds(-10).FloorToMultiple(Interval), TTimeDelta.Min);
    EXPECT_EQ(Seconds(-15).FloorToMultiple(Interval), TTimeDelta.Min);
    EXPECT_EQ(Seconds(-20).FloorToMultiple(Interval), TTimeDelta.Min);
    EXPECT_EQ(TTimeDelta.Min.FloorToMultiple(Interval), TTimeDelta.Min);
  end;
end;

{ to the nearest one, and from the middle away from 0 }
procedure TimeDelta_RoundToMultiple;
var
  Interval: TTimeDelta;
begin
  for Interval in Both(Seconds(10), Seconds(-10)) do
  begin
    EXPECT_EQ(Microseconds(0).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(9).RoundToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(10).RoundToMultiple(Interval), Seconds(10));
    EXPECT_EQ(Seconds(15).RoundToMultiple(Interval), Seconds(20));
    EXPECT_EQ(Seconds(20).RoundToMultiple(Interval), Seconds(20));
    EXPECT_EQ(TTimeDelta.Max.RoundToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-9).RoundToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-10).RoundToMultiple(Interval), Seconds(-10));
    EXPECT_EQ(Seconds(-15).RoundToMultiple(Interval), Seconds(-20));
    EXPECT_EQ(Seconds(-20).RoundToMultiple(Interval), Seconds(-20));
    EXPECT_EQ(TTimeDelta.Min.RoundToMultiple(Interval), TTimeDelta.Min);
  end;
  for Interval in Both(TTimeDelta.Max, TTimeDelta.Min) do
  begin
    EXPECT_EQ(Microseconds(0).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(1).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(9).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(10).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(15).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(20).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(TTimeDelta.Max.RoundToMultiple(Interval), TTimeDelta.Max);
    EXPECT_EQ(Seconds(-1).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-9).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-10).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-15).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(Seconds(-20).RoundToMultiple(Interval), Microseconds(0));
    EXPECT_EQ(TTimeDelta.Min.RoundToMultiple(Interval), TTimeDelta.Min);
  end;
end;

{ a moment and a span: what goes too far stays at the end }
procedure TimeBase_AddSubDeltaSaturates;
var
  LargeTimeTicks, LargeNegativeTimeTicks: TTimeTicks;
begin
  LargeTimeTicks := TTimeTicks.FromInternalValue(High(Int64) - 1);
  LargeNegativeTimeTicks := TTimeTicks.FromInternalValue(Low(Int64) + 1);
  EXPECT_TRUE((LargeTimeTicks + TTimeDelta.Max).is_max);
  EXPECT_TRUE((LargeNegativeTimeTicks + TTimeDelta.Max).is_max);
  EXPECT_TRUE((LargeTimeTicks - TTimeDelta.Max).is_min);
  EXPECT_TRUE((LargeNegativeTimeTicks - TTimeDelta.Max).is_min);
  EXPECT_TRUE((TTimeTicks.FromInternalValue(0) + TTimeDelta.Max).is_max);
  EXPECT_TRUE((TTimeTicks.FromInternalValue(0) - TTimeDelta.Max).is_min);
  EXPECT_TRUE((TTimeTicks.Now + TTimeDelta.Max).is_max);
  EXPECT_TRUE((TTimeTicks.Now - TTimeDelta.Max).is_min);
  EXPECT_TRUE((LargeTimeTicks + TTimeDelta.Min).is_min);
  EXPECT_TRUE((LargeNegativeTimeTicks + TTimeDelta.Min).is_min);
  EXPECT_TRUE((LargeTimeTicks - TTimeDelta.Min).is_max);
  EXPECT_TRUE((LargeNegativeTimeTicks - TTimeDelta.Min).is_max);
  EXPECT_TRUE((TTimeTicks.FromInternalValue(0) + TTimeDelta.Min).is_min);
  EXPECT_TRUE((TTimeTicks.FromInternalValue(0) - TTimeDelta.Min).is_max);
  EXPECT_TRUE((TTimeTicks.Now + TTimeDelta.Min).is_min);
  EXPECT_TRUE((TTimeTicks.Now - TTimeDelta.Min).is_max);
end;

procedure TimeBase_AddSubInfinities;

  { for ever and minus for ever have no sum }
  procedure ExpectDeath(A: TTimeTicks; B: TTimeDelta; Minus: Boolean);

    procedure Calculate;
    begin
      if Minus then A := A - B else A := A + B;
    end;

  begin
    EXPECT_CHECK_DEATH(Calculate);
  end;

begin
  ExpectDeath(TTimeTicks.Min, TTimeDelta.Max, False);
  ExpectDeath(TTimeTicks.Max, TTimeDelta.Min, False);
  ExpectDeath(TTimeTicks.Min, TTimeDelta.Min, True);
  ExpectDeath(TTimeTicks.Max, TTimeDelta.Max, True);

  EXPECT_TRUE((TTimeTicks.Max + TTimeDelta.Max).is_max);
  EXPECT_TRUE((TTimeTicks.Min + TTimeDelta.Min).is_min);
  EXPECT_TRUE((TTimeTicks.Max - TTimeDelta.Min).is_max);
  EXPECT_TRUE((TTimeTicks.Min - TTimeDelta.Max).is_min);
end;

{ as text for people who read it }
procedure TimeDeltaLogging_EmptyIsZero;
var
  Zero: TTimeDelta;
begin
  Zero := Default(TTimeDelta);
  EXPECT_EQ('0 s', Zero.ToString);
end;

procedure TimeDeltaLogging_FiveHundredMs;
var
  FiveHundredMs: TTimeDelta;
begin
  FiveHundredMs := Milliseconds(500);
  EXPECT_EQ('0.5 s', FiveHundredMs.ToString);
end;

procedure TimeDeltaLogging_MinusTenSeconds;
var
  MinusTenSeconds: TTimeDelta;
begin
  MinusTenSeconds := Seconds(-10);
  EXPECT_EQ('-10 s', MinusTenSeconds.ToString);
end;

procedure TimeLogging_ChromeBirthdate;
var
  Birthdate: TTime;
begin
  EXPECT_TRUE(TTime.FromString('Tue, 02 Sep 2008 09:42:18 GMT', Birthdate));
  EXPECT_EQ('2008-09-02 09:42:18.000000 UTC', Birthdate.ToString);
end;

{ the last three digits are not lost }
procedure TimeLogging_Microseconds;
var
  Now_: TTime;
  Text: RawByteString;
begin
  Now_ := TTime.Now;
  { with 0 there would be nothing to see }
  if Now_.ToDeltaSinceWindowsEpoch.InMicroseconds mod TTime.kMicrosecondsPerMillisecond = 0 then
    Now_ := Now_ + Microseconds(1);
  Text := Now_.ToString;
  EXPECT_EQ(Now_.ToInternalValue mod 1000, StrToInt(Copy(Text, Pos('.', Text) + 4, 3)));
end;

{ bogo, as nobody can say when these began to count }
procedure TimeTicksLogging_ZeroTime;
var
  Zero: TTimeTicks;
begin
  Zero := Default(TTimeTicks);
  EXPECT_EQ('0 bogo-microseconds', Zero.ToString);
end;

procedure TimeTicksLogging_FortyYearsLater;
var
  FortyYearsLater: TTimeTicks;
begin
  FortyYearsLater := TTimeTicks.FromInternalValue(0) + Days(365.25 * 40);
  EXPECT_EQ('1262304000000000 bogo-microseconds', FortyYearsLater.ToString);
end;

procedure TimeDelta_ToStringOfAnySize;

  { as C++ writes a number, with six digits at most }
  procedure Expect(const Wanted: RawByteString; Micros: Int64);
  begin
    EXPECT_EQ(Wanted, Microseconds(Micros).ToString);
  end;

begin
  Expect('1e-06 s', 1);
  Expect('-9.9e-05 s', -99);
  Expect('0.0001 s', 100);
  Expect('0.000123 s', 123);
  Expect('1.23457 s', 1234567);
  Expect('1 s', 1000000);
  Expect('1000 s', 999999999);
  Expect('123457 s', 123456789000);
  Expect('999999 s', 999999000000);
  Expect('1e+06 s', 999999900000);
  Expect('1.23457e+07 s', 12345678000000);
  Expect('9.22337e+12 s', High(Int64) - 1);
  Expect('inf s', High(Int64));
  Expect('-inf s', Low(Int64));
end;

{ The clock of the system never goes back, and while the program sleeps for 20 milliseconds it goes on by at least as
  much. That it is not a minute shows that seconds and parts of them are put together rightly. }
procedure PlatformTest_Clock;
var
  First, Last, Now_: Int64;
  I: LongInt;
  GoesBack: Boolean;
begin
  First := PlatformMicros;
  Last := First;
  GoesBack := False;
  for I := 1 to 10000 do
  begin
    Now_ := PlatformMicros;
    if Now_ < Last then GoesBack := True;
    Last := Now_;
  end;
  EXPECT_FALSE(GoesBack);
  First := PlatformMicros;
  PlatformSleep(20000);
  Last := PlatformMicros;
  EXPECT_TRUE(Last - First >= 20000);
  EXPECT_TRUE(Last - First < 60000000);
end;

procedure RegisterTests;
begin
  TEST('TimeTestOutOfBounds', 'FromExplodedOutOfBoundsTime', @TimeTestOutOfBounds_FromExplodedOutOfBoundsTime);
  TEST('TimeTest', 'DeltaSinceWindowsEpoch', @TimeTest_DeltaSinceWindowsEpoch);
  TEST('TimeTest', 'TimeT', @TimeTest_TimeT);
  TEST('TimeTest', 'UTCTimeT', @TimeTest_UTCTimeT);
  TEST('TimeTest', 'LocalTimeT', @TimeTest_LocalTimeT);
  TEST('TimeTest', 'JsTime', @TimeTest_JsTime);
  TEST('TimeTest', 'FromTimeVal', @TimeTest_FromTimeVal);
  TEST('TimeTest', 'FromExplodedWithMilliseconds', @TimeTest_FromExplodedWithMilliseconds);
  TEST('TimeTest', 'ZeroIsSymmetric', @TimeTest_ZeroIsSymmetric);
  TEST('TimeTest', 'LocalExplode', @TimeTest_LocalExplode);
  TEST('TimeTest', 'UTCExplode', @TimeTest_UTCExplode);
  TEST('TimeTest', 'UTCMidnight', @TimeTest_UTCMidnight);
  TEST('TimeTest', 'LocalMidnight', @TimeTest_LocalMidnight);
  TEST('TimeTest', 'LocalExplodeIsLocal', @TimeTest_LocalExplodeIsLocal);
  TEST('TimeTest', 'LocalMidnightIsLocal', @TimeTest_LocalMidnightIsLocal);
  TEST('TimeTest', 'ParseTimeTest1', @TimeTest_ParseTimeTest1);
  TEST('TimeTest', 'DayOfWeekSunday', @TimeTest_DayOfWeekSunday);
  TEST('TimeTest', 'DayOfWeekWednesday', @TimeTest_DayOfWeekWednesday);
  TEST('TimeTest', 'DayOfWeekSaturday', @TimeTest_DayOfWeekSaturday);
  TEST('TimeTest', 'ParseTimeTest2', @TimeTest_ParseTimeTest2);
  TEST('TimeTest', 'ParseTimeTest3', @TimeTest_ParseTimeTest3);
  TEST('TimeTest', 'ParseTimeTest4', @TimeTest_ParseTimeTest4);
  TEST('TimeTest', 'ParseTimeTest5', @TimeTest_ParseTimeTest5);
  TEST('TimeTest', 'ParseTimeTest6', @TimeTest_ParseTimeTest6);
  TEST('TimeTest', 'ParseTimeTest7', @TimeTest_ParseTimeTest7);
  TEST('TimeTest', 'ParseTimeTest8', @TimeTest_ParseTimeTest8);
  TEST('TimeTest', 'ParseTimeTest9', @TimeTest_ParseTimeTest9);
  TEST('TimeTest', 'ParseTimeTest10', @TimeTest_ParseTimeTest10);
  TEST('TimeTest', 'ParseTimeTest11', @TimeTest_ParseTimeTest11);
  TEST('TimeTest', 'ParseTimeTestEpoch0', @TimeTest_ParseTimeTestEpoch0);
  TEST('TimeTest', 'ParseTimeTestEpoch1', @TimeTest_ParseTimeTestEpoch1);
  TEST('TimeTest', 'ParseTimeTestEpoch2', @TimeTest_ParseTimeTestEpoch2);
  TEST('TimeTest', 'ParseTimeTestEpochNeg1', @TimeTest_ParseTimeTestEpochNeg1);
  TEST('TimeTest', 'ParseTimeTestEpochNotNeg1', @TimeTest_ParseTimeTestEpochNotNeg1);
  TEST('TimeTest', 'ParseTimeTestEpochNeg2', @TimeTest_ParseTimeTestEpochNeg2);
  TEST('TimeTest', 'ParseTimeTestEpoch1960', @TimeTest_ParseTimeTestEpoch1960);
  TEST('TimeTest', 'ParseTimeTestEmpty', @TimeTest_ParseTimeTestEmpty);
  TEST('TimeTest', 'ParseTimeTestInvalidString', @TimeTest_ParseTimeTestInvalidString);
  TEST('TimeTest', 'ExplodeBeforeUnixEpoch', @TimeTest_ExplodeBeforeUnixEpoch);
  TEST('TimeTest', 'Max', @TimeTest_Max);
  TEST('TimeTest', 'MaxConversions', @TimeTest_MaxConversions);
  TEST('TimeTest', 'Min', @TimeTest_Min);
  TEST('TimeTest', 'TimeTOverflow', @TimeTest_TimeTOverflow);
  TEST('TimeTest', 'Explode_Y10KCompliance', @TimeTest_Explode_Y10KCompliance);
  TEST('TimeTest', 'FromExploded_MinMax', @TimeTest_FromExploded_MinMax);
  TEST('TimeTest', 'NowOverride', @TimeTest_NowOverride);
  TEST('TimeTicks', 'Deltas', @TimeTicks_Deltas);
  TEST('TimeTicks', 'HighRes', @TimeTicks_HighRes);
  TEST('TimeTicks', 'LowRes', @TimeTicks_LowRes);
  TEST('TimeTicks', 'NowOverride', @TimeTicks_NowOverride);
  TEST('TimeTicks', 'LowResolutionNowOverride', @TimeTicks_LowResolutionNowOverride);
  TEST('ThreadTicks', 'NowOverride', @ThreadTicks_NowOverride);
  TEST('ThreadTicks', 'ThreadNow', @ThreadTicks_ThreadNow);
  TEST('TimeTicks', 'SnappedToNextTickBasic', @TimeTicks_SnappedToNextTickBasic);
  TEST('TimeTicks', 'SnappedToNextTickOverflow', @TimeTicks_SnappedToNextTickOverflow);
  TEST('LiveTicks', 'NowOverride', @LiveTicks_NowOverride);
  TEST('TimeDelta', 'FromAndIn', @TimeDelta_FromAndIn);
  TEST('TimeDelta', 'InRoundsTowardsZero', @TimeDelta_InRoundsTowardsZero);
  TEST('TimeDelta', 'InDaysFloored', @TimeDelta_InDaysFloored);
  TEST('TimeDelta', 'InSecondsFloored', @TimeDelta_InSecondsFloored);
  TEST('TimeDelta', 'InMillisecondsRoundedUp', @TimeDelta_InMillisecondsRoundedUp);
  TEST('TimeDelta', 'InXXXOverflow', @TimeDelta_InXXXOverflow);
  TEST('TimeDelta', 'TimeSpecConversion', @TimeDelta_TimeSpecConversion);
  TEST('TimeDelta', 'WindowsEpoch', @TimeDelta_WindowsEpoch);
  TEST('TimeDelta', 'Hz', @TimeDelta_Hz);
  TEST('TimeDelta', 'Magnitude', @TimeDelta_Magnitude);
  TEST('TimeDelta', 'ZeroMinMax', @TimeDelta_ZeroMinMax);
  TEST('TimeDelta', 'MaxConversions', @TimeDelta_MaxConversions);
  TEST('TimeDelta', 'MinConversions', @TimeDelta_MinConversions);
  TEST('TimeDelta', 'FiniteMaxMin', @TimeDelta_FiniteMaxMin);
  TEST('TimeDelta', 'NumericOperators', @TimeDelta_NumericOperators);
  TEST('TimeDelta', 'TimeDeltaOperators', @TimeDelta_TimeDeltaOperators);
  TEST('TimeDelta', 'Overflows', @TimeDelta_Overflows);
  TEST('TimeDelta', 'CeilToMultiple', @TimeDelta_CeilToMultiple);
  TEST('TimeDelta', 'FloorToMultiple', @TimeDelta_FloorToMultiple);
  TEST('TimeDelta', 'RoundToMultiple', @TimeDelta_RoundToMultiple);
  TEST('TimeBase', 'AddSubDeltaSaturates', @TimeBase_AddSubDeltaSaturates);
  TEST('TimeBase', 'AddSubInfinities', @TimeBase_AddSubInfinities);
  TEST('TimeDeltaLogging', 'EmptyIsZero', @TimeDeltaLogging_EmptyIsZero);
  TEST('TimeDeltaLogging', 'FiveHundredMs', @TimeDeltaLogging_FiveHundredMs);
  TEST('TimeDeltaLogging', 'MinusTenSeconds', @TimeDeltaLogging_MinusTenSeconds);
  TEST('TimeLogging', 'ChromeBirthdate', @TimeLogging_ChromeBirthdate);
  TEST('TimeLogging', 'Microseconds', @TimeLogging_Microseconds);
  TEST('TimeTicksLogging', 'ZeroTime', @TimeTicksLogging_ZeroTime);
  TEST('TimeTicksLogging', 'FortyYearsLater', @TimeTicksLogging_FortyYearsLater);
  TEST('TimeDelta', 'ToStringOfAnySize', @TimeDelta_ToStringOfAnySize);
  TEST('PlatformTest', 'Clock', @PlatformTest_Clock);
end;

end.
