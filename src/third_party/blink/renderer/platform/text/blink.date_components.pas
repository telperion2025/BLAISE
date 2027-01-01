{ blink.date_components - dates and times as the inputs of HTML write them, and the numbers that stand for them. After
  Chromium 150's platform/text/date_components.*. Copyright (C) 2010 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: a text becomes a number at once: milliseconds since the beginning of 1970, of a time those
  since midnight, and of a month how many there are since January 1970. A week is its Monday. }
unit blink.date_components;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}{$minfpconstprec 64}

interface

type
  TDateKind = (kDate, kMonth, kWeek, kTime, kDateTimeLocal);

const
  kMsPerDay = 86400000;

{ False if Text is none of that kind }
function ParseDateKind(Kind: TDateKind; const Text: UnicodeString; out Value: Double): Boolean;
{ as short as it can be, but for a T before the time. Empty if it cannot be written }
function DateKindText(Kind: TDateKind; Value: Double): UnicodeString;
{ days since the beginning of 1970, and back. Month is from 1 }
function DaysFromDate(Year, Month, Day: LongInt): Int64;
procedure DateFromDays(Days: Int64; out Year, Month, Day: LongInt);
{ years and months are numbers of months, of which the first day is meant }
function MonthsToMs(Months: Double): Double;
function MsToMonths(Ms: Double): Double;

implementation

uses
  SysUtils, Math;

const
  { Beyond this a date in JavaScript is not a number. }
  kMaximumMs = 8.64e15;
  kMaximumYear = 275760;

{ Counts with years that begin in March, so that the day that is there every four years is the last one of a year. 400
  of them always have the same number of days, 146097. }
function DaysFromDate(Year, Month, Day: LongInt): Int64;
var
  Era, YearOfEra, DayOfYear, DayOfEra: LongInt;
begin
  if Month <= 2 then
    Dec(Year);
  Era := Floor(Year / Double(400));
  YearOfEra := Year - Era * 400;
  { From March on the lengths of the months repeat: five of them have 153 days. }
  DayOfYear := (153 * ((Month + 9) mod 12) + 2) div 5 + Day - 1;
  DayOfEra := YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + DayOfYear;
  { 719468 days lie between the first of March of the year 0 and 1970. }
  Result := Int64(Era) * 146097 + DayOfEra - 719468;
end;

{ The same way back. }
procedure DateFromDays(Days: Int64; out Year, Month, Day: LongInt);
var
  Era: Int64;
  DayOfEra, YearOfEra, DayOfYear, M: LongInt;
begin
  Days := Days + 719468;
  Era := Days div 146097;
  if Days < 0 then
    Era := (Days - 146096) div 146097;
  DayOfEra := Days - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  M := (5 * DayOfYear + 2) div 153;
  Day := DayOfYear - (153 * M + 2) div 5 + 1;
  Month := (M + 2) mod 12 + 1;
  Year := YearOfEra + Era * 400 + Ord(Month <= 2);
end;

{ The first day of the month. }
function MonthsToMs(Months: Double): Double;
var
  M: LongInt;
begin
  M := Floor(Months);
  Result := DaysFromDate(1970 + Floor(M / Double(12)), M - Floor(M / Double(12)) * 12 + 1, 1) * Double(kMsPerDay);
end;

{ The month in which that moment is. }
function MsToMonths(Ms: Double): Double;
var
  Year, Month, Day: LongInt;
begin
  DateFromDays(Floor64(Ms / kMsPerDay), Year, Month, Day);
  Result := (Year - 1970) * 12 + Month - 1;
end;

{ The Monday of the first week of a year. That is the week in which the fourth of January is. }
function FirstWeek(Year: LongInt): Int64;
var
  Fourth: Int64;
begin
  Fourth := DaysFromDate(Year, 1, 4);
  { the first day of 1970 was a Thursday }
  Result := Fourth - ((Fourth + 3) mod 7 + 7) mod 7;
end;

{ Reads a text from left to right. P is where it is. }
function ParseDateKind(Kind: TDateKind; const Text: UnicodeString; out Value: Double): Boolean;
var
  P: LongInt;

  { Least digits or more, up to Most }
  function Number(Least, Most: LongInt; out N: LongInt): Boolean;
  var
    Count: LongInt;
  begin
    N := 0;
    Count := 0;
    while (Count < Most) and (P <= Length(Text)) and (Text[P] >= '0') and (Text[P] <= '9') do
    begin
      if N > 100000000 then
        Exit(False);
      N := N * 10 + Ord(Text[P]) - Ord('0');
      Inc(P);
      Inc(Count);
    end;
    Result := Count >= Least;
  end;

  { Goes on if there is this character. }
  function Take(C: WideChar): Boolean;
  begin
    Result := (P <= Length(Text)) and (Text[P] = C);
    if Result then
      Inc(P);
  end;

  { Hours and minutes, and maybe seconds with up to three digits behind the point. Ms: milliseconds since midnight. }
  function Time(out Ms: Double): Boolean;
  var
    H, M, S, Fraction, Start: LongInt;
  begin
    Ms := 0;
    if not Number(2, 2, H) or not Take(':') or not Number(2, 2, M) or (H > 23) or (M > 59) then
      Exit(False);
    S := 0;
    Fraction := 0;
    if Take(':') then
    begin
      if not Number(2, 2, S) or (S > 59) then
        Exit(False);
      if Take('.') then
      begin
        Start := P;
        if not Number(1, 3, Fraction) then
          Exit(False);
        while P - Start < 3 do
        begin
          Fraction := Fraction * 10;
          Inc(Start, -1);
        end;
      end;
    end;
    Ms := ((H * 60 + M) * 60 + S) * Double(1000) + Fraction;
    Result := True;
  end;

  { At least four digits. }
  function Year(out N: LongInt): Boolean;
  begin
    Result := Number(4, 6, N) and (N >= 1) and (N <= kMaximumYear);
  end;

  function Month(out Y, M: LongInt): Boolean;
  begin
    Result := Year(Y) and Take('-') and Number(2, 2, M) and (M >= 1) and (M <= 12);
  end;

  { A day that the month has. Ms: milliseconds since 1970. }
  function Date(out Ms: Double): Boolean;
  var
    Y, M, D: LongInt;
  begin
    Ms := 0;
    if not Month(Y, M) or not Take('-') or not Number(2, 2, D) or (D < 1) or (D > MonthDays[IsLeapYear(Y), M]) then
      Exit(False);
    Ms := DaysFromDate(Y, M, D) * Double(kMsPerDay);
    Result := True;
  end;

var
  Y, N: LongInt;
  Hours: Double;
begin
  Value := 0;
  P := 1;
  case Kind of
    TDateKind.kDate:
      Result := Date(Value);
    TDateKind.kMonth:
    begin
      Result := Month(Y, N);
      if Result then
        Value := (Y - 1970) * 12 + N - 1;
      if Result and (MonthsToMs(Value) > kMaximumMs) then
        Exit(False);
    end;
    { A year has 52 weeks or 53. }
    TDateKind.kWeek:
    begin
      Result := Year(Y) and Take('-') and Take('W') and Number(2, 2, N) and (N >= 1) and
        (N <= (FirstWeek(Y + 1) - FirstWeek(Y)) div 7);
      if Result then
        Value := (FirstWeek(Y) + (N - 1) * 7) * Double(kMsPerDay);
    end;
    TDateKind.kTime:
      Result := Time(Value);
  else
    { Date and time together, with a T or a space between them. }
    Result := Date(Value) and (Take('T') or Take(' ')) and Time(Hours);
    if Result then
      Value := Value + Hours;
  end;
  { Nothing may be left over. }
  Result := Result and (P > Length(Text)) and (Value <= kMaximumMs);
end;

{ A number with zeros in front. }
function Padded(N, Digits: LongInt): UnicodeString;
begin
  Result := UnicodeString(IntToStr(N));
  while Length(Result) < Digits do
    Result := '0' + Result;
end;

{ Seconds and their parts are only written if they are not zero. }
function TimeText(Ms: LongInt): UnicodeString;
begin
  Result := Padded(Ms div 3600000, 2) + ':' + Padded(Ms div 60000 mod 60, 2);
  if Ms mod 60000 = 0 then
    Exit;
  Result := Result + ':' + Padded(Ms div 1000 mod 60, 2);
  if Ms mod 1000 = 0 then
    Exit;
  Result := Result + '.' + Padded(Ms mod 1000, 3);
end;

{ Writes a date or a time as the inputs want it. }
function DateKindText(Kind: TDateKind; Value: Double): UnicodeString;
var
  Year, Month, Day: LongInt;
  Days: Int64;
  Rest: Double;
begin
  Result := '';
  if IsNan(Value) or IsInfinite(Value) or (Abs(Value) > kMaximumMs) then
    Exit;
  Value := Floor64(Value);
  if Kind = TDateKind.kMonth then
    Value := MonthsToMs(Value);
  Days := Floor64(Value / kMsPerDay);
  Rest := Value - Days * Double(kMsPerDay);
  if Kind = TDateKind.kTime then
    Exit(TimeText(Trunc(Rest)));
  DateFromDays(Days, Year, Month, Day);
  if (Year < 1) or (Year > kMaximumYear) then
    Exit;
  { The first days of a year may belong to the last week of the one before, and the last days to the next one. }
  if Kind = TDateKind.kWeek then
  begin
    if Days < FirstWeek(Year) then
      Dec(Year)
    else if Days >= FirstWeek(Year + 1) then
      Inc(Year);
    if Year < 1 then
      Exit;
    Exit(Padded(Year, 4) + '-W' + Padded((Days - FirstWeek(Year)) div 7 + 1, 2));
  end;
  Result := Padded(Year, 4) + '-' + Padded(Month, 2);
  if Kind = TDateKind.kMonth then
    Exit;
  Result := Result + '-' + Padded(Day, 2);
  if Kind = TDateKind.kDateTimeLocal then
    Result := Result + 'T' + TimeText(Trunc(Rest));
end;

end.
