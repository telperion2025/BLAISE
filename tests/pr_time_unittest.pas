{ pr_time_unittest - ported from base/time/pr_time_unittest.cc, Chromium
  150.0.7871.323. Copyright 2011 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit pr_time_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.third_party.nspr.prtime, blaise.time_zone, blaise.platform, blaise.testing;

const
  { 15 October 2007, 12:45:00 PDT }
  ComparisonTimePdt = PRTime(1192477500) * PR_USEC_PER_SEC;
  { 2013-07-08T11:28:12.441381+02:00 }
  ComparisonTime2 = PRTime(1373275692441381);

{ the same moment depends on where the computer stands }
function LocalTime(Year, Month, Day, Hour, Minute, Second, Micros: LongInt): PRTime;
var
  T: Ttm;
begin
  T := Default(Ttm);
  T.tm_sec := Second;
  T.tm_min := Minute;
  T.tm_hour := Hour;
  T.tm_mday := Day;
  { months count from 0, and years from 1900 }
  T.tm_mon := Month - 1;
  T.tm_year := Year - 1900;
  Result := mktime(T) * PR_USEC_PER_SEC + Micros;
end;

{ at these the clocks are put back in no zone }
function ComparisonTimeLocal: PRTime;
begin
  Result := LocalTime(2007, 10, 15, 12, 45, 0, 0);
end;

function ComparisonTimeLocal2: PRTime;
begin
  Result := LocalTime(2013, 7, 8, 11, 28, 12, 441381);
end;

{ the time of now, written as text and read again }
procedure PRTimeTest_ParseTimeTest1;
var
  CurrentTime, ParsedTime: PRTime;
  T: Ttm;
  Text: RawByteString;
begin
  CurrentTime := PlatformTimeOfDay div PR_USEC_PER_SEC;
  localtime_r(CurrentTime, T);
  Text := Format('%s %s %2d %.2d:%.2d:%.2d %d'#10, [DefaultFormatSettings.ShortDayNames[T.tm_wday + 1],
    DefaultFormatSettings.ShortMonthNames[T.tm_mon + 1], T.tm_mday, T.tm_hour, T.tm_min, T.tm_sec, T.tm_year + 1900]);
  EXPECT_TRUE(PR_ParseTimeString(PAnsiChar(Text), False, ParsedTime));
  EXPECT_EQ(CurrentTime * PR_USEC_PER_SEC, ParsedTime);
end;

{ the usual way in mail and on the web }
procedure PRTimeTest_ParseTimeTest2;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('Mon, 15 Oct 2007 19:45:00 GMT', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ without a zone it is the time of this place }
procedure PRTimeTest_ParseTimeTest3;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('15 Oct 07 12:45:00', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

procedure PRTimeTest_ParseTimeTest4;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('15 Oct 07 19:45 GMT', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ the zone stands before the year, as Unix does it }
procedure PRTimeTest_ParseTimeTest5;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('Mon Oct 15 12:45 PDT 2007', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ with the name of the day and PM }
procedure PRTimeTest_ParseTimeTest6;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('Monday, Oct 15, 2007 12:45 PM', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ as Americans write it }
procedure PRTimeTest_ParseTimeTest7;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('10/15/07 12:45:00 PM', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ with a dot and no digits behind it }
procedure PRTimeTest_ParseTimeTest8;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('10/15/07 12:45:00. PM', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ with one digit behind the dot }
procedure PRTimeTest_ParseTimeTest9;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('10/15/07 12:45:00.0 PM', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ with the name of the month and lines between }
procedure PRTimeTest_ParseTimeTest10;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('15-OCT-2007 12:45pm', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal, ParsedTime);
end;

{ Japan is 9 hours ahead, so there it is the next day already }
procedure PRTimeTest_ParseTimeTest11;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('16 Oct 2007 4:45-JST (Tuesday)', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ ISO 8601, with the difference to Greenwich }
procedure PRTimeTest_ParseTimeTest12;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T11:28:12.441381+02:00', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2, ParsedTime);
end;

{ the same without the colon }
procedure PRTimeTest_ParseTimeTest13;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T11:28:12.441381+0200', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2, ParsedTime);
end;

{ more digits than there are microseconds, and only the hours of the
  difference }
procedure PRTimeTest_ParseTimeTest14;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T11:28:12.4413819+02', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2, ParsedTime);
end;

{ Z means Greenwich; one digit less makes it one microsecond less }
procedure PRTimeTest_ParseTimeTest15;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T09:28:12.44138Z', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2 - 1, ParsedTime);
end;

{ no zone at all, so it is the time of this place }
procedure PRTimeTest_ParseTimeTest16;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T11:28:12.441381', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimeLocal2, ParsedTime);
end;

{ all six digits, and Greenwich }
procedure PRTimeTest_ParseTimeTest17;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08T09:28:12.441381Z', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2, ParsedTime);
end;

{ a space in place of the T }
procedure PRTimeTest_ParseTimeTest18;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-08 09:28:12.441381Z', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTime2, ParsedTime);
end;

{ a year of three digits }
procedure PRTimeTest_ParseTimeTestInvalid1;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('201-07-08T09:28:12.441381Z', False, ParsedTime);
  EXPECT_FALSE(Good);
end;

{ a month of three digits }
procedure PRTimeTest_ParseTimeTestInvalid2;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-007-08T09:28:12.441381Z', False, ParsedTime);
  EXPECT_FALSE(Good);
end;

{ a day of three digits }
procedure PRTimeTest_ParseTimeTestInvalid3;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('2013-07-008T09:28:12.441381Z', False, ParsedTime);
  EXPECT_FALSE(Good);
end;

procedure PRTimeTest_ParseTimeTestOutOfRange;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  { Note the lack of timezone in the time string.  The year has to be 3001.
    The date has to be after 23:59:59, December 31, 3000, US Pacific Time, so
    we use January 2, 3001 to make sure it's after the magic maximum in any
    timezone. }
  Good := PR_ParseTimeString('Sun Jan  2 00:00:00 3001', False, ParsedTime);
  EXPECT_TRUE(Good);
end;

{ 60 seconds are one minute more }
procedure PRTimeTest_ParseTimeTestNotNormalized1;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('Mon Oct 15 12:44:60 PDT 2007', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

{ 36 hours are the next day at 12 }
procedure PRTimeTest_ParseTimeTestNotNormalized2;
var
  ParsedTime: PRTime;
  Good: Boolean;
begin
  Good := PR_ParseTimeString('Sun Oct 14 36:45 PDT 2007', False, ParsedTime);
  EXPECT_TRUE(Good);
  EXPECT_EQ(ComparisonTimePdt, ParsedTime);
end;

procedure RegisterTests;
begin
  TEST('PRTimeTest', 'ParseTimeTest1', @PRTimeTest_ParseTimeTest1);
  TEST('PRTimeTest', 'ParseTimeTest2', @PRTimeTest_ParseTimeTest2);
  TEST('PRTimeTest', 'ParseTimeTest3', @PRTimeTest_ParseTimeTest3);
  TEST('PRTimeTest', 'ParseTimeTest4', @PRTimeTest_ParseTimeTest4);
  TEST('PRTimeTest', 'ParseTimeTest5', @PRTimeTest_ParseTimeTest5);
  TEST('PRTimeTest', 'ParseTimeTest6', @PRTimeTest_ParseTimeTest6);
  TEST('PRTimeTest', 'ParseTimeTest7', @PRTimeTest_ParseTimeTest7);
  TEST('PRTimeTest', 'ParseTimeTest8', @PRTimeTest_ParseTimeTest8);
  TEST('PRTimeTest', 'ParseTimeTest9', @PRTimeTest_ParseTimeTest9);
  TEST('PRTimeTest', 'ParseTimeTest10', @PRTimeTest_ParseTimeTest10);
  TEST('PRTimeTest', 'ParseTimeTest11', @PRTimeTest_ParseTimeTest11);
  TEST('PRTimeTest', 'ParseTimeTest12', @PRTimeTest_ParseTimeTest12);
  TEST('PRTimeTest', 'ParseTimeTest13', @PRTimeTest_ParseTimeTest13);
  TEST('PRTimeTest', 'ParseTimeTest14', @PRTimeTest_ParseTimeTest14);
  TEST('PRTimeTest', 'ParseTimeTest15', @PRTimeTest_ParseTimeTest15);
  TEST('PRTimeTest', 'ParseTimeTest16', @PRTimeTest_ParseTimeTest16);
  TEST('PRTimeTest', 'ParseTimeTest17', @PRTimeTest_ParseTimeTest17);
  TEST('PRTimeTest', 'ParseTimeTest18', @PRTimeTest_ParseTimeTest18);
  TEST('PRTimeTest', 'ParseTimeTestInvalid1', @PRTimeTest_ParseTimeTestInvalid1);
  TEST('PRTimeTest', 'ParseTimeTestInvalid2', @PRTimeTest_ParseTimeTestInvalid2);
  TEST('PRTimeTest', 'ParseTimeTestInvalid3', @PRTimeTest_ParseTimeTestInvalid3);
  TEST('PRTimeTest', 'ParseTimeTestOutOfRange', @PRTimeTest_ParseTimeTestOutOfRange);
  TEST('PRTimeTest', 'ParseTimeTestNotNormalized1', @PRTimeTest_ParseTimeTestNotNormalized1);
  TEST('PRTimeTest', 'ParseTimeTestNotNormalized2', @PRTimeTest_ParseTimeTestNotNormalized2);
end;

end.
