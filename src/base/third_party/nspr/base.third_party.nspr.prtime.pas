{ base.third_party.nspr.prtime - reads a time that is written in one of many
  ways. Ported from base/third_party/nspr/prtime.h and .cc, Chromium
  150.0.7871.323, which are a part of Mozilla's NSPR. Portions are copyright
  (C) 2011 Google Inc; Pascal version copyright (c) 2026 Andrew Christison.

  This Source Code Form is subject to the terms of the Mozilla Public License,
  v. 2.0. If a copy of the MPL was not distributed with this file, You can
  obtain one at http://mozilla.org/MPL/2.0/.

  What is different here:
  - The names of months, days and zones are in a table, where the original
    compares their letters one by one.
  - PR_NormalizeTime takes no function that gives the zone: it is always UTC.
  - Localtime_r and mktime come from blaise.time_zone. }
unit base.third_party.nspr.prtime;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}

interface

type
  { microseconds since 1970 began, in UTC }
  PRTime = Int64;

  PRTimeParameters = record
    tp_gmt_offset: LongInt;    { seconds from UTC }
    tp_dst_offset: LongInt;    { and what summer time adds to it }
  end;

  { A time in its parts. What is given to PR_ImplodeTime may have parts that are
    too large or too small, such as the 32nd of a month }
  PRExplodedTime = record
    tm_usec: LongInt;
    tm_sec: LongInt;           { up to 61, for leap seconds }
    tm_min, tm_hour: LongInt;
    tm_mday: LongInt;          { from 1 }
    tm_month: LongInt;         { from 0 }
    tm_year: SmallInt;         { all of it, not from 1900 }
    tm_wday: ShortInt;         { from 0, which is Sunday }
    tm_yday: SmallInt;         { from 0 }
    tm_params: PRTimeParameters;
  end;

const
  PR_USEC_PER_SEC = 1000000;

{ as microseconds since 1970. The day of the week and of the year are not looked
  at }
function PR_ImplodeTime(const Exploded: PRExplodedTime): PRTime;
{ brings numbers that are too large or too small into their ranges, finds the
  day of the week and of the year, and makes it UTC }
procedure PR_NormalizeTime(var Time: PRExplodedTime);

{ Reads for example
    14 Apr 89 03:20:12
    14 Apr 89 03:20 GMT
    Fri, 17 Mar 89 4:01:33
    Mon Jan 16 16:12 PDT 1989
    Mon Jan 16 16:12 +0130 1989
    6 May 1992 16:41-JST (Wednesday)
    22-AUG-1993 10:59:12.82
    22-AUG-1993 10:59pm
    Friday, August 04, 1995 3:54 PM
    06/21/95 04:24:34 PM
    20/06/95 21:07
    95-06-08 19:32:48 EDT
    1995-06-17T23:11:25.342156Z
  DefaultToGmt says what a time without a zone is in: UTC, or the zone here }
function PR_ParseTimeString(Text: PAnsiChar; DefaultToGmt: Boolean; out Time: PRTime): Boolean;

implementation

uses blaise.time_zone;

const
  { the last day of each month in its year, after one more that is before it }
  lastDayOfMonth: array[Boolean, 0..12] of LongInt = (
    (-1, 30, 58, 89, 119, 150, 180, 211, 242, 272, 303, 333, 364),
    (-1, 30, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334, 365));

  { the days in each month }
  nDays: array[Boolean, 0..11] of LongInt = (
    (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31),
    (31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31));

{ from the beginning of 1970 to that of Year }
function DaysTo(Year: LongInt): LongInt;

  function CountDays(Y: LongInt): LongInt;
  begin
    { 365 for each year before Y, and one for each leap year among them }
    Result := (Y - 1) * 365 + (Y - 1) div 4 - (Y - 1) div 100 + (Y - 1) div 400;
  end;

begin
  Result := CountDays(Year) - CountDays(1970);
end;

function IsLeapYear(Year: LongInt): Boolean;
begin
  { every fourth, but not the hundreds, except for every fourth of those }
  Result := (Year mod 4 = 0) and (Year mod 100 <> 0) or (Year mod 400 = 0);
end;

function PR_ImplodeTime(const Exploded: PRExplodedTime): PRTime;
var
  T: PRExplodedTime;
begin
  { a copy, since what was given is not to be changed }
  T := Exploded;
  PR_NormalizeTime(T);
  { the parts are in range now, and the zone is gone }
  Result := Int64(DaysTo(T.tm_year)) * 86400 + T.tm_yday * 86400 + T.tm_hour * 3600 + T.tm_min * 60 + T.tm_sec;
  Result := Result * PR_USEC_PER_SEC + T.tm_usec;
end;

procedure PR_NormalizeTime(var Time: PRExplodedTime);

  { what is beyond Size goes to the next larger unit }
  procedure Carry(var Small, Large: LongInt; Size: LongInt);
  begin
    if (Small >= 0) and (Small < Size) then Exit;
    { div cuts towards 0, so a negative Small may leave a negative rest, which
      borrows one more below }
    Inc(Large, Small div Size);
    Small := Small mod Size;
    if Small < 0 then
    begin
      Inc(Small, Size);
      Dec(Large);
    end;
  end;

var
  Year: LongInt;
begin
  { what is ahead of UTC is subtracted. The seconds may be far out of their
    range then; Carry sees to it }
  Dec(Time.tm_sec, Time.tm_params.tp_gmt_offset + Time.tm_params.tp_dst_offset);
  Time.tm_params.tp_gmt_offset := 0;
  Time.tm_params.tp_dst_offset := 0;

  { leap seconds do not count }
  Carry(Time.tm_usec, Time.tm_sec, 1000000);
  Carry(Time.tm_sec, Time.tm_min, 60);
  Carry(Time.tm_min, Time.tm_hour, 60);
  Carry(Time.tm_hour, Time.tm_mday, 24);

  { the month and the year before the day }
  Year := Time.tm_year;
  Carry(Time.tm_month, Year, 12);
  Time.tm_year := Year;

  { a day before the first: the months before it have to be gone through one by
    one, since they have different lengths }
  while Time.tm_mday < 1 do
  begin
    Dec(Time.tm_month);
    if Time.tm_month < 0 then
    begin
      Time.tm_month := 11;
      Dec(Time.tm_year);
    end;
    Inc(Time.tm_mday, nDays[IsLeapYear(Time.tm_year), Time.tm_month]);
  end;
  { and a day after the last }
  while Time.tm_mday > nDays[IsLeapYear(Time.tm_year), Time.tm_month] do
  begin
    Dec(Time.tm_mday, nDays[IsLeapYear(Time.tm_year), Time.tm_month]);
    Inc(Time.tm_month);
    if Time.tm_month > 11 then
    begin
      Time.tm_month := 0;
      Inc(Time.tm_year);
    end;
  end;

  Time.tm_yday := Time.tm_mday + lastDayOfMonth[IsLeapYear(Time.tm_year), Time.tm_month];
  { 1 January 1970 was a Thursday, which is 4; tm_yday is 0 then }
  Time.tm_wday := (DaysTo(Time.tm_year) + Time.tm_yday + 4) mod 7;
  { mod keeps the sign, so before 1970 it may be below 0 }
  if Time.tm_wday < 0 then Inc(Time.tm_wday, 7);
end;

{ ---- reading ---- }

const
  { TIME_TOKEN. A month 0 becomes the one before TT_JAN, as in the original }
  TT_UNKNOWN = 0;
  TT_SUN = 1;
  TT_JAN = 8;
  TT_PST = 20; TT_PDT = 21; TT_MST = 22; TT_MDT = 23; TT_CST = 24; TT_CDT = 25; TT_EST = 26; TT_EDT = 27;
  TT_AST = 28; TT_NST = 29; TT_GMT = 30; TT_BST = 31; TT_MET = 32; TT_EET = 33; TT_JST = 34;

  { the names from TT_SUN on }
  kNames: array[TT_SUN..TT_JST] of array[0..2] of AnsiChar = ('sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat',
    'jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
    'pst', 'pdt', 'mst', 'mdt', 'cst', 'cdt', 'est', 'edt', 'ast', 'nst', 'gmt', 'bst', 'met', 'eet', 'jst');

  { minutes ahead of UTC, and those that summer time adds }
  kZones: array[TT_PST..TT_JST, 0..1] of LongInt = ((-8 * 60, 0), (-8 * 60, 60), (-7 * 60, 0), (-7 * 60, 60),
    (-6 * 60, 0), (-6 * 60, 60), (-5 * 60, 0), (-5 * 60, 60), (-4 * 60, 0), (-3 * 60 - 30, 0), (0, 0), (0, 60),
    (60, 0), (2 * 60, 0), (9 * 60, 0));

  kDigits = ['0'..'9'];
  kLetters = ['A'..'Z', 'a'..'z'];

type
  { what has been found; -1 is nothing yet }
  TFound = record
    dotw, month, zone: LongInt;
    zone_offset: LongInt;
    date, year: LongInt;
    hour, min, sec, usec: LongInt;
  end;

{ of up to nine digits at P }
function Number(P: PAnsiChar; Count: SizeInt): LongInt;
var
  i: SizeInt;
begin
  Result := 0;
  for i := 0 to Count - 1 do Result := Result * 10 + Ord(P[i]) - Ord('0');
end;

procedure SkipDigits(var P: PAnsiChar); inline;
begin
  while P^ in kDigits do Inc(P);
end;

{ year 0 to 69 is after 2000, and 70 to 99 before }
function FullYear(Year: LongInt): LongInt;
begin
  if Year < 70 then Result := Year + 2000
  else if Year < 100 then Result := Year + 1900
  else Result := Year;
end;

{ a word: by its first three letters, if there is none of its kind yet }
procedure ParseName(Rest: PAnsiChar; var F: TFound);
var
  i: LongInt;
  Second, Third: AnsiChar;
begin
  { "or 32" makes a small letter of a capital one }
  Second := #0;
  Third := #0;
  if Rest[1] in kLetters then
  begin
    Second := AnsiChar(Ord(Rest[1]) or 32);
    if Rest[2] in kLetters then Third := AnsiChar(Ord(Rest[2]) or 32);
  end;
  { UT is GMT too, but UTx is not }
  if (Rest^ in ['u', 'U']) and (Second = 't') and (Third = #0) then
  begin
    if F.zone = TT_UNKNOWN then F.zone := TT_GMT;
    Exit;
  end;
  { fewer than three letters are no name }
  if Third = #0 then Exit;
  for i := Low(kNames) to High(kNames) do
    if (kNames[i][1] = Second) and (kNames[i][2] = Third) and (Ord(kNames[i][0]) = Ord(Rest^) or 32) then
    begin
      { by its place in the table it is a zone, a month or a day of the week.
        Only the first of each kind counts }
      if i >= TT_PST then
      begin
        if F.zone = TT_UNKNOWN then F.zone := i;
      end
      else if i >= TT_JAN then
      begin
        if F.month = TT_UNKNOWN then F.month := i;
      end
      else if F.dotw = TT_UNKNOWN then F.dotw := i;
      Break;
    end;
end;

{ + or -, which stands before the hours from UTC, or is only a dash }
procedure ParseOffset(var Rest: PAnsiChar; var F: TFound);
var
  Finish: PAnsiChar;
  Offset: LongInt;
  Minus: Boolean;
begin
  Minus := Rest^ = '-';
  Inc(Rest);
  { there was one already; or something like PST+0300, which is not allowed }
  if (F.zone_offset <> -1) or (F.zone <> TT_UNKNOWN) and (F.zone <> TT_GMT) then Exit;
  Finish := Rest;
  SkipDigits(Finish);
  case Finish - Rest of
    { +0130 is hours and minutes }
    4: Offset := Number(Rest, 2) * 60 + Number(Rest + 2, 2);
    { +1 or +01 is hours only }
    1, 2: Offset := Number(Rest, Finish - Rest) * 60;
  else
    Exit;
  end;
  if Minus then Offset := -Offset;
  F.zone_offset := Offset;
  { from UTC, whatever a zone may have been called }
  F.zone := TT_GMT;
end;

{ hours, minutes and perhaps seconds; Finish is at the first colon }
procedure ParseClock(var Rest: PAnsiChar; Finish: PAnsiChar; var F: TFound);
var
  hour, min, sec, usec: LongInt;
  s: PAnsiChar;
  Digits: SizeInt;
begin
  { there was a time already, so this is something else }
  if (F.hour >= 0) and (F.min >= 0) then Exit;
  sec := -1;
  usec := -1;
  { from here on it may leave early, and then F is as it was }
  if Finish - Rest > 2 then Exit;
  hour := Number(Rest, Finish - Rest);

  { behind the colon the minutes, of one or two digits }
  Inc(Finish);
  Rest := Finish;
  SkipDigits(Finish);
  if (Finish = Rest) or (Finish - Rest > 2) then Exit;
  min := Number(Rest, Finish - Rest);

  Rest := Finish;
  { and the seconds, which may be missing }
  if Rest^ = ':' then Inc(Rest);
  Finish := Rest;
  SkipDigits(Finish);
  if Finish - Rest > 2 then Exit;
  if Finish > Rest then sec := Number(Rest, Finish - Rest);

  Rest := Finish;
  if Rest^ = '.' then
  begin
    Inc(Rest);
    Inc(Finish);
    SkipDigits(Finish);
    { six digits count; the others are only skipped }
    Digits := Finish - Rest;
    if Digits > 6 then Digits := 6;
    usec := Number(Rest, Digits);
    while Digits < 6 do
    begin
      usec := usec * 10;
      Inc(Digits);
    end;
    Rest := Finish;
  end;

  { the Z of ISO 8601 stands for UTC }
  if Rest^ = 'Z' then F.zone := TT_GMT
  else if hour <= 12 then
  begin
    { 12:05 am is 00:05, and 12:05 pm is 12:05 }
    s := Finish;
    while s^ in [' ', #9] do Inc(s);
    if (s[0] in ['p', 'P']) and (s[1] in ['m', 'M']) then
    begin
      if hour < 12 then Inc(hour, 12);
    end
    else if (hour = 12) and (s[0] in ['a', 'A']) and (s[1] in ['m', 'M']) then hour := 0;
  end;

  { all of it was right, so now it counts }
  F.hour := hour;
  F.min := min;
  F.sec := sec;
  F.usec := usec;
  Rest := Finish;
end;

{ 6/16/95, 16/6/95, 6-16-95, 16-6-95, 95-06-05 or 1995-06-22 }
procedure ParseDate(var Rest: PAnsiChar; var F: TFound);
var
  n1, n2, n3: LongInt;
  s, From: PAnsiChar;

  { a number of 1, 2, 4 or, when it may be, 5 digits; there is one digit at least }
  function Part(MaxDigits: SizeInt; out N: LongInt): Boolean;
  begin
    From := s;
    while (s^ in kDigits) and (s - From < MaxDigits) do Inc(s);
    N := Number(From, s - From);
    Result := (s > From) and (s - From <> 3);
  end;

  function Slash: Boolean;
  begin
    Result := s^ in ['/', '-'];
    if Result then Inc(s);
  end;

begin
  { not when there was a month by its name }
  if F.month <> TT_UNKNOWN then Exit;
  s := Rest;
  if not (Part(4, n1) and Slash and Part(2, n2) and Slash and Part(5, n3)) then Exit;
  { behind it comes no letter or digit, except for the T of ISO 8601 before a digit }
  if (s^ in kDigits + kLetters) and not ((s^ = 'T') and (s[1] in kDigits)) then Exit;

  { the first number says which order it is }
  if (n1 > 31) or (n1 = 0) then
  begin
    { it can only be the year }
    if (n2 > 12) or (n3 > 31) then Exit;
    F.year := FullYear(n1);
    F.month := n2 + TT_JAN - 1;
    F.date := n3;
  end
  { two numbers of which one can be the month; otherwise it is no date }
  else if (n1 <= 12) or (n2 <= 12) then
  begin
    F.year := FullYear(n3);
    if n1 > 12 then
    begin
      F.date := n1;
      F.month := n2 + TT_JAN - 1;
    end
    else
    begin
      { also when it might be the other way round }
      F.month := n1 + TT_JAN - 1;
      F.date := n2;
    end;
  end;
  { all of it was read }
  Rest := s;
end;

procedure ParseDigits(var Rest: PAnsiChar; var F: TFound);
var
  Finish: PAnsiChar;
  n: LongInt;
begin
  { what stands behind the digits says what they are }
  Finish := Rest + 1;
  SkipDigits(Finish);
  if Finish^ = ':' then ParseClock(Rest, Finish, F)
  else if (Finish^ in ['/', '-']) and (Finish[1] in kDigits) then ParseDate(Rest, F)
  else if not (Finish^ in kLetters) then
    case Finish - Rest of
      { three digits, and more than five, are nothing }
      4, 5: if F.year < 0 then F.year := Number(Rest, Finish - Rest);
      2:
        begin
          { a day if there is none yet and it can be one, or else a year }
          n := Number(Rest, 2);
          if (F.date < 0) and (n < 32) then F.date := n
          else if F.year < 0 then F.year := FullYear(n);
        end;
      1: if F.date < 0 then F.date := Number(Rest, 1);
    end;
end;

{ to the next token }
procedure SkipToken(Text: PAnsiChar; var Rest: PAnsiChar; const F: TFound);
begin
  { to the end of what was looked at: a space, a sign, a bracket, or the T
    before a time }
  while not (Rest^ in [#0, ' ', #9, ',', ';', '-', '+', '/', '(', ')', '[', ']'])
    and not ((Rest^ = 'T') and (Rest[1] in kDigits)) do Inc(Rest);
  { and over what only separates }
  repeat
    while Rest^ in [' ', #9, ',', ';', '/', '(', ')', '[', ']'] do Inc(Rest);
    { a dash is nothing if no year was there yet, as in 30-AUG-1966, or if no
      digit comes behind it }
    if (Rest^ <> '-') or not ((Rest > Text) and (Rest[-1] in kLetters) and (F.year < 0) or not (Rest[1] in kDigits))
      then Break;
    Inc(Rest);
  until False;
  { the T itself is no part of the time }
  if (Rest^ = 'T') and (Rest[1] in kDigits) then Inc(Rest);
end;

function PR_ParseTimeString(Text: PAnsiChar; DefaultToGmt: Boolean; out Time: PRTime): Boolean;

  function OrZero(N: LongInt): LongInt;
  begin
    if N = -1 then Result := 0 else Result := N;
  end;

var
  F: TFound;
  Rest: PAnsiChar;
  Iterations, DstOffset: LongInt;
  T: PRExplodedTime;
  Local: Ttm;
begin
  Time := 0;
  Result := False;
  if Text = nil then Exit;
  { -1 in every number; the three tokens are 0 when there is nothing }
  FillChar(F, SizeOf(F), $FF);
  F.dotw := TT_UNKNOWN;
  F.month := TT_UNKNOWN;
  F.zone := TT_UNKNOWN;
  DstOffset := 0;

  Rest := Text;
  Iterations := 0;
  while Rest^ <> #0 do
  begin
    Inc(Iterations);
    { so that a very long text cannot take for ever. The original has the same
      limit }
    if Iterations > 1001 then Exit;
    case Rest^ of
      'A'..'Z', 'a'..'z': ParseName(Rest, F);
      '+', '-': ParseOffset(Rest, F);
      '0'..'9': ParseDigits(Rest, F);
    { anything else is skipped }
    end;
    SkipToken(Text, Rest, F);
  end;

  { a zone by its name, and nothing like +0100 with it }
  if (F.zone <> TT_UNKNOWN) and (F.zone_offset = -1) then
  begin
    F.zone_offset := kZones[F.zone, 0];
    DstOffset := kZones[F.zone, 1];
  end;

  { without a day, a month and a year it is no time }
  if (F.month = TT_UNKNOWN) or (F.date = -1) or (F.year = -1) or (F.year > High(SmallInt)) then Exit;

  T := Default(PRExplodedTime);
  T.tm_usec := OrZero(F.usec);
  T.tm_sec := OrZero(F.sec);
  T.tm_min := OrZero(F.min);
  T.tm_hour := OrZero(F.hour);
  T.tm_mday := F.date;
  T.tm_month := F.month - TT_JAN;
  T.tm_year := F.year;
  if F.dotw <> TT_UNKNOWN then T.tm_wday := F.dotw - TT_SUN;
  { so that also 31 April is some day }
  PR_NormalizeTime(T);

  if (F.zone = TT_UNKNOWN) and DefaultToGmt then F.zone_offset := 0;
  { no zone in the text, and the caller did not want UTC: it is the time of the
    clock here }
  if F.zone_offset = -1 then
  begin
    if T.tm_year >= 1970 then
    begin
      Local := Default(Ttm);
      Local.tm_sec := T.tm_sec;
      Local.tm_min := T.tm_min;
      Local.tm_hour := T.tm_hour;
      Local.tm_mday := T.tm_mday;
      Local.tm_mon := T.tm_month;
      Local.tm_year := T.tm_year - 1900;
      { mktime knows when it is summer time here }
      Time := mktime(Local);
      { -1 is how mktime of the C library says that there is no such time }
      if Time <> -1 then
      begin
        Time := Time * PR_USEC_PER_SEC + T.tm_usec;
        Exit(True);
      end;
    end;
    { before 1970 it is taken to be as far from UTC as on the second day of 1970 }
    localtime_r(86400, Local);
    F.zone_offset := Local.tm_min + 60 * Local.tm_hour + 1440 * (Local.tm_mday - 2);
  end;

  T.tm_params.tp_gmt_offset := F.zone_offset * 60;
  T.tm_params.tp_dst_offset := DstOffset * 60;
  { PR_ImplodeTime takes the zone out }
  Time := PR_ImplodeTime(T);
  Result := True;
end;

end.
