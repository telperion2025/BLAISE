{ blaise.time_zone - what the clocks show here, and when they showed it. It
  stands for localtime_r, gmtime_r, mktime and timegm of the C library, which
  Chromium uses, and has their names.

  The place is what the environment's TZ says, or else /etc/localtime. TZ is
  the name of a file in /usr/share/zoneinfo such as Europe/Lisbon, or a rule
  such as CET-1CEST,M3.5.0,M10.5.0/3. With neither all is UTC. The files are
  described by RFC 9636, the rules by POSIX.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.time_zone;

{$mode delphi}{$H+}{$Q-}{$R-}

interface

type
  { struct tm }
  Ttm = record
    tm_sec, tm_min, tm_hour, tm_mday: LongInt;
    tm_mon: LongInt;       { from 0 }
    tm_year: LongInt;      { from 1900 }
    tm_wday, tm_yday: LongInt;
    tm_isdst: LongInt;     { mktime and timegm do not look at it: they find out }
  end;

{ of so many seconds since 1970 began, which must be in years that a LongInt has }
procedure gmtime_r(Seconds: Int64; out T: Ttm);
procedure localtime_r(Seconds: Int64; out T: Ttm);
{ and back. The numbers may be too large or too small, such as the 31st of
  April; wday and yday do not count }
function timegm(const T: Ttm): Int64;
{ When clocks are put back, they show some times twice: this is the first. When
  they are put forward, they leave some out: it is as if they had not been yet }
function mktime(const T: Ttm): Int64;

{ use another place from now on, as if TZ had this. False, and UTC, when there
  is no such one. Not while other threads use this unit }
function SetTimeZone(const Name: RawByteString): Boolean;
{ and the one that the program started with }
procedure ResetTimeZone;

implementation

uses blaise.platform;

type
  TOffset = record
    East: LongInt;         { seconds ahead of UTC }
    Summer: Boolean;
  end;

  TRuleDay = record
    Kind: AnsiChar;        { M: a weekday in a week of a month; J: a day of the year, but never
                             29 February; N: a day of the year from 0 }
    Month, Week, Day: LongInt;
    Time: LongInt;         { seconds from midnight, also below 0 or beyond the day }
  end;

  TRule = record
    There, Changes: Boolean;
    Winter, Summer: TOffset;
    First, Last: TRuleDay; { of summer time }
  end;

  TPlace = record
    Times: array of Int64;      { when the clocks were changed, }
    Kinds: array of Byte;       { and to which of these }
    Offsets: array of TOffset;
    Rule: TRule;                { after the last of these times }
  end;

const
  kZoneInfo = '/usr/share/zoneinfo/';
  kDay = 86400;
  kNoOffset: TOffset = (East: 0; Summer: False);

var
  Place: TPlace;

{ ---- days ---- }

function IsLeapYear(Year: Int64): Boolean; inline;
begin
  Result := (Year mod 4 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0));
end;

function FloorDiv(A, B: Int64): Int64; inline;
begin
  Result := A div B;
  if A mod B < 0 then Dec(Result);
end;

{ from 1 January 1970 to the first day of a month, which counts from 0. The
  years are taken to begin in March, so that the odd day is at their end }
function DaysToMonth(Year: Int64; Month: LongInt): Int64;
var
  Era, YearOfEra: Int64;
begin
  Dec(Month, 2);
  if Month < 0 then
  begin
    Inc(Month, 12);
    Dec(Year);
  end;
  Era := FloorDiv(Year, 400);
  YearOfEra := Year - Era * 400;
  Result := Era * 146097 + YearOfEra * 365 + YearOfEra div 4 - YearOfEra div 100 + (153 * Month + 2) div 5 - 719468;
end;

procedure gmtime_r(Seconds: Int64; out T: Ttm);
var
  Days, Era, Year: Int64;
  Rest, DayOfEra, YearOfEra, DayOfYear, Month: LongInt;
begin
  Days := FloorDiv(Seconds, kDay);
  Rest := Seconds - Days * kDay;
  T.tm_hour := Rest div 3600;
  T.tm_min := Rest div 60 mod 60;
  T.tm_sec := Rest mod 60;
  T.tm_wday := (Days + 4) mod 7;
  if T.tm_wday < 0 then Inc(T.tm_wday, 7);

  Inc(Days, 719468);
  Era := FloorDiv(Days, 146097);
  DayOfEra := Days - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  Month := (5 * DayOfYear + 2) div 153;
  T.tm_mday := DayOfYear - (153 * Month + 2) div 5 + 1;
  Year := Era * 400 + YearOfEra;
  if Month < 10 then T.tm_mon := Month + 2
  else
  begin
    T.tm_mon := Month - 10;
    Inc(Year);
  end;
  T.tm_year := Year - 1900;
  T.tm_yday := Days - 719468 - DaysToMonth(Year, 0);
  T.tm_isdst := 0;
end;

function timegm(const T: Ttm): Int64;
var
  Years: Int64;
begin
  Years := FloorDiv(T.tm_mon, 12);
  Result := DaysToMonth(Int64(T.tm_year) + 1900 + Years, T.tm_mon - Years * 12) + T.tm_mday - 1;
  Result := Result * kDay + Int64(T.tm_hour) * 3600 + Int64(T.tm_min) * 60 + T.tm_sec;
end;

{ ---- rules ---- }

function ParseRule(const S: RawByteString; out R: TRule): Boolean;
var
  i: LongInt;

  function Here: AnsiChar;
  begin
    if i <= Length(S) then Result := S[i] else Result := #0;
  end;

  function Next(C: AnsiChar): Boolean;
  begin
    Result := Here = C;
    if Result then Inc(i);
  end;

  { three letters or more, or what is between < and > }
  function Name: Boolean;
  var
    From: LongInt;
  begin
    if Next('<') then
    begin
      From := i;
      while Here in ['A'..'Z', 'a'..'z', '0'..'9', '+', '-'] do Inc(i);
      Exit((i - From >= 3) and Next('>'));
    end;
    From := i;
    while Here in ['A'..'Z', 'a'..'z'] do Inc(i);
    Result := i - From >= 3;
  end;

  function Number(Min, Max: LongInt; out N: LongInt): Boolean;
  var
    From: LongInt;
  begin
    From := i;
    N := 0;
    while (Here in ['0'..'9']) and (N <= Max) do
    begin
      N := N * 10 + Ord(Here) - Ord('0');
      Inc(i);
    end;
    Result := (i > From) and (N >= Min) and (N <= Max);
  end;

  { [+-]hh[:mm[:ss]] }
  function Time(out Seconds: LongInt): Boolean;
  var
    Minus: Boolean;
    N: LongInt;
  begin
    Minus := Next('-');
    if not Minus then Next('+');
    if not Number(0, 167, N) then Exit(False);
    Seconds := N * 3600;
    if Next(':') then
    begin
      if not Number(0, 59, N) then Exit(False);
      Inc(Seconds, N * 60);
      if Next(':') then
      begin
        if not Number(0, 59, N) then Exit(False);
        Inc(Seconds, N);
      end;
    end;
    if Minus then Seconds := -Seconds;
    Result := True;
  end;

  function Day(out D: TRuleDay): Boolean;
  begin
    D := Default(TRuleDay);
    D.Time := 2 * 3600;
    if Next('M') then
    begin
      D.Kind := 'M';
      Result := Number(1, 12, D.Month) and Next('.') and Number(1, 5, D.Week) and Next('.') and Number(0, 6, D.Day);
    end
    else if Next('J') then
    begin
      D.Kind := 'J';
      Result := Number(1, 365, D.Day);
    end
    else
    begin
      D.Kind := 'N';
      Result := Number(0, 365, D.Day);
    end;
    if Result and Next('/') then Result := Time(D.Time);
  end;

  { what is said there is how far west it is }
  function Offset(out O: TOffset): Boolean;
  begin
    Result := Time(O.East) and (Abs(O.East) < 25 * 3600);
    O.East := -O.East;
  end;

begin
  R := Default(TRule);
  i := 1;
  if not Name or not Offset(R.Winter) then Exit(False);
  if i <= Length(S) then
  begin
    R.Changes := True;
    if not Name then Exit(False);
    R.Summer.East := R.Winter.East + 3600;
    if (Here <> ',') and (Here <> #0) and not Offset(R.Summer) then Exit(False);
    R.Summer.Summer := True;
    if i > Length(S) then
    begin
      { it does not say when: as in the United States }
      R.First.Kind := 'M';
      R.First.Month := 3;
      R.First.Week := 2;
      R.First.Time := 2 * 3600;
      R.Last := R.First;
      R.Last.Month := 11;
      R.Last.Week := 1;
    end
    else if not (Next(',') and Day(R.First) and Next(',') and Day(R.Last)) then Exit(False);
  end;
  R.There := i > Length(S);
  Result := R.There;
end;

{ when a rule's day has come, by the clock of the place, as if that were UTC }
function DayInYear(const D: TRuleDay; Year: Int64): Int64;
var
  Weekday: LongInt;
  NextMonth: Int64;
begin
  case D.Kind of
    'M':
      begin
        Result := DaysToMonth(Year, D.Month - 1);
        Weekday := (Result + 4) mod 7;
        if Weekday < 0 then Inc(Weekday, 7);
        Inc(Result, (D.Day - Weekday + 7) mod 7 + (D.Week - 1) * 7);
        { the fifth is the last, also when there are four }
        if D.Month = 12 then NextMonth := DaysToMonth(Year + 1, 0) else NextMonth := DaysToMonth(Year, D.Month);
        if Result >= NextMonth then Dec(Result, 7);
      end;
    'J':
      begin
        Result := DaysToMonth(Year, 0) + D.Day - 1;
        if (D.Day >= 60) and IsLeapYear(Year) then Inc(Result);
      end;
  else
    Result := DaysToMonth(Year, 0) + D.Day;
  end;
  Result := Result * kDay + D.Time;
end;

function RuleAt(const R: TRule; Seconds: Int64): TOffset;
var
  T: Ttm;
  First, Last: Int64;
  InSummer: Boolean;
begin
  if not R.Changes then Exit(R.Winter);
  gmtime_r(Seconds + R.Winter.East, T);
  First := DayInYear(R.First, Int64(T.tm_year) + 1900) - R.Winter.East;
  Last := DayInYear(R.Last, Int64(T.tm_year) + 1900) - R.Summer.East;
  if First < Last then InSummer := (Seconds >= First) and (Seconds < Last)
  else InSummer := (Seconds >= First) or (Seconds < Last);
  if InSummer then Result := R.Summer else Result := R.Winter;
end;

{ ---- files ---- }

function ParseFile(const S: RawByteString; out P: TPlace): Boolean;
const
  kHeader = 44;
var
  Wide: LongInt;     { bytes of a time }
  At, TimeCount, KindCount, CharCount, LeapCount, StandardCount, UtcCount, i: Int64;

  function Big(Where: Int64; Bytes: LongInt): Int64;
  var
    k: LongInt;
  begin
    Result := ShortInt(S[Where]);
    for k := 1 to Bytes - 1 do Result := Result shl 8 or Ord(S[Where + k]);
  end;

  { sizes, from the header that is at At. False when the file is not that long }
  function Header(TimeSize: LongInt; out Size: Int64): Boolean;
  begin
    Size := 0;
    if (Length(S) - At + 1 < kHeader) or (Copy(S, At, 4) <> 'TZif') then Exit(False);
    UtcCount := LongWord(Big(At + 20, 4));
    StandardCount := LongWord(Big(At + 24, 4));
    LeapCount := LongWord(Big(At + 28, 4));
    TimeCount := LongWord(Big(At + 32, 4));
    KindCount := LongWord(Big(At + 36, 4));
    CharCount := LongWord(Big(At + 40, 4));
    Size := kHeader + TimeCount * (TimeSize + 1) + KindCount * 6 + CharCount + LeapCount * (TimeSize + 4)
      + StandardCount + UtcCount;
    Result := Length(S) - At + 1 >= Size;
  end;

var
  Size: Int64;
  Footer: RawByteString;
begin
  P := Default(TPlace);
  At := 1;
  Wide := 4;
  if not Header(4, Size) then Exit(False);
  { since the second edition the same comes again, with more bits }
  if S[5] >= '2' then
  begin
    Wide := 8;
    Inc(At, Size);
    if not Header(8, Size) then Exit(False);
  end;
  if (KindCount = 0) or (KindCount > 256) then Exit(False);

  SetLength(P.Times, TimeCount);
  SetLength(P.Kinds, TimeCount);
  SetLength(P.Offsets, KindCount);
  for i := 0 to TimeCount - 1 do
  begin
    P.Times[i] := Big(At + kHeader + i * Wide, Wide);
    P.Kinds[i] := Ord(S[At + kHeader + TimeCount * Wide + i]);
    if (P.Kinds[i] >= KindCount) or ((i > 0) and (P.Times[i] <= P.Times[i - 1])) then Exit(False);
  end;
  for i := 0 to KindCount - 1 do
  begin
    P.Offsets[i].East := Big(At + kHeader + TimeCount * (Wide + 1) + i * 6, 4);
    P.Offsets[i].Summer := S[At + kHeader + TimeCount * (Wide + 1) + i * 6 + 4] <> #0;
    if Abs(P.Offsets[i].East) > 26 * 3600 then Exit(False);
  end;

  if Wide = 8 then
  begin
    { a rule between two line feeds, or nothing between them }
    Footer := Copy(S, At + Size, MaxInt);
    if (Length(Footer) < 2) or (Footer[1] <> #10) then Exit(False);
    Delete(Footer, 1, 1);
    SetLength(Footer, Pos(#10, Footer) - 1);
    if (Footer <> '') and not ParseRule(Footer, P.Rule) then Exit(False);
  end;
  Result := True;
end;

{ ---- the place ---- }

function OffsetAt(Seconds: Int64): TOffset;
var
  Low_, High_, Middle: SizeInt;
begin
  if Place.Offsets = nil then
  begin
    if Place.Rule.There then Exit(RuleAt(Place.Rule, Seconds));
    Exit(kNoOffset);
  end;
  High_ := Length(Place.Times);
  if (High_ = 0) or (Seconds >= Place.Times[High_ - 1]) then
  begin
    if Place.Rule.There then Exit(RuleAt(Place.Rule, Seconds));
    if High_ = 0 then Exit(Place.Offsets[0]);
    Exit(Place.Offsets[Place.Kinds[High_ - 1]]);
  end;
  { how many of the times have been }
  Low_ := 0;
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_) div 2;
    if Place.Times[Middle] <= Seconds then Low_ := Middle + 1 else High_ := Middle;
  end;
  if Low_ = 0 then Result := Place.Offsets[0]
  else Result := Place.Offsets[Place.Kinds[Low_ - 1]];
end;

procedure localtime_r(Seconds: Int64; out T: Ttm);
var
  Offset: TOffset;
begin
  Offset := OffsetAt(Seconds);
  gmtime_r(Seconds + Offset.East, T);
  T.tm_isdst := Ord(Offset.Summer);
end;

function mktime(const T: Ttm): Int64;
var
  Shown: Int64;
  Before, After: LongInt;
begin
  Shown := timegm(T);
  Before := OffsetAt(Shown - kDay).East;
  Result := Shown - Before;
  After := OffsetAt(Result).East;
  if (After <> Before) and (OffsetAt(Shown - After).East = After) then Result := Shown - After;
end;

function SetTimeZone(const Name: RawByteString): Boolean;
var
  S, Path: RawByteString;
begin
  Place := Default(TPlace);
  S := Name;
  if Copy(S, 1, 1) = ':' then Delete(S, 1, 1);
  if S = '' then Exit(True);
  if S[1] = '/' then Path := S else Path := kZoneInfo + S;
  if PlatformFile(Path, 1 shl 20, S) and ParseFile(S, Place) then Exit(True);
  Place := Default(TPlace);
  Result := ParseRule(Name, Place.Rule);
  if not Result then Place := Default(TPlace);
end;

procedure ResetTimeZone;
var
  TZ: PAnsiChar;
begin
  TZ := PlatformEnv('TZ');
  if TZ = nil then SetTimeZone('/etc/localtime') else SetTimeZone(TZ);
end;

initialization
  ResetTimeZone;
end.
