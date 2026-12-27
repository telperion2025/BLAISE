{ v8.date - from numbers of milliseconds to days, clocks and texts, and back. After Chromium 150's v8/src/date/date.cc and
  date.h, and ICUTimezoneCache of v8/src/objects/intl-objects.cc. Copyright 2012 the V8 project authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: how far the clock is ahead is not kept for the next time, since finding it is fast. }
unit v8.date;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$Q-}{$R-}
{$ifdef CPUX86_64}{$excessprecision off}{$minfpconstprec 64}{$endif}

interface

uses
  v8.objects;

const
  { days that a Date may be from 1970: 100,000,000 }
  kMaxTimeInMs = 8640000000000000;
  { of what the clock shows }
  kMaxTimeBeforeUtcInMs = kMaxTimeInMs + Int64(30) * 86400000;

type
  TDateFields = record
    { Month is 0 to 11, Weekday 0 for Sunday }
    Year, Month, Day, Weekday, Hour, Minute, Second, Millisecond: LongInt;
  end;

  TDateText = (kLocalDate, kLocalTime, kLocalDateAndTime, kUtcDateAndTime, kIsoDateAndTime,
    { as Americans write them }
    kLocaleDate, kLocaleTime, kLocaleDateAndTime);

{ --- the arithmetic of the standard. NaN if it cannot be --- }

{ these take what scripts give, so all values are possible. Months may be below 0 or above 11 }
function MakeDay(Year, Month, Date: Double): Double;
function MakeTime(Hour, Minute, Second, Millisecond: Double): Double;
function MakeDate(Day, Time: Double): Double;
{ without a fraction. NaN if it is too far away }
function TimeClip(Time: Double): Double;
function BreakDownTime(Time: Int64): TDateFields;

{ --- the zone in which this machine is --- }

{ of icu.timezone, or kNoZone }
function LocalZone: LongInt;
{ what its clocks show }
function ToLocal(Time: Int64): Int64;
function ToUtc(Time: Int64): Int64;
{ as in Europe/Berlin, instead of that of the machine. '' is UTC }
procedure SetLocalZone(Name: PAnsiChar);

{ now }
function CurrentTime: Int64;
function DateToString(Time: Double; Kind: TDateText): TTagged;
{ NaN if it is no date }
function ParseDateTime(V: TTagged): Double;

implementation

{ the zones come from the port of ICU }
uses
  blaise.platform, icu.timezone, v8.dateparser, v8.object_, v8.roots, v8.string_;

const
  { the machine is only asked when a date needs the zone }
  kUnknownYet = -2;

var
  Zone: LongInt = kUnknownYet;

function MakeDay(Year, Month, Date: Double): Double;
begin
  { larger numbers could not give a valid time in any case }
  if (Abs(Year) <= 1000000) and (Abs(Month) <= 10000000) and IsFinite(Date) then
    { the first day of that month, and then so many days on }
    Result := DayOfDate(Trunc(Year), Trunc(Month), 1) - 1 + DoubleToInteger(Date)
  else
    Result := NumberValue(NaNValue);
end;

function MakeTime(Hour, Minute, Second, Millisecond: Double): Double;
begin
  { each part loses its fraction, as in the standard }
  if IsFinite(Hour) and IsFinite(Minute) and IsFinite(Second) and IsFinite(Millisecond) then
    Result := DoubleToInteger(Hour) * Double(3600000) + DoubleToInteger(Minute) * Double(60000) +
      DoubleToInteger(Second) * Double(1000) + DoubleToInteger(Millisecond)
  else
    Result := NumberValue(NaNValue);
end;

function MakeDate(Day, Time: Double): Double;
begin
  if IsFinite(Day) and IsFinite(Time) then
    Result := Time + Day * Double(kMsPerDay)
  else
    Result := NumberValue(NaNValue);
end;

function TimeClip(Time: Double): Double;
begin
  { False for NaN too }
  if Abs(Time) <= kMaxTimeInMs then
    { never -0 }
    Result := Trunc(Time)
  else
    Result := NumberValue(NaNValue);
end;

{ a number of milliseconds since 1970 as a date with a clock }
function BreakDownTime(Time: Int64): TDateFields;
var
  Day: Int64;
  Rest: LongInt;
begin
  { rounded downwards, so that the rest is never below 0 }
  Day := FloorDiv(Time, kMsPerDay);
  Rest := Time - Day * kMsPerDay;
  DateOfDay(Day, Result.Year, Result.Month, Result.Day);
  { 1970 began with a Thursday }
  Result.Weekday := Day + 4 - FloorDiv(Day + 4, 7) * 7;
  Result.Hour := Rest div 3600000;
  Result.Minute := Rest div 60000 mod 60;
  Result.Second := Rest div 1000 mod 60;
  Result.Millisecond := Rest mod 1000;
end;

{ --- zones --- }

{ the name comes from the system, and its rules from ICU's tables }
procedure FindLocalZone;
var
  Name: RawByteString;
begin
  Name := PlatformTimeZone;
  Zone := kNoZone;
  if Name <> '' then
    Zone := FindTimeZone(PAnsiChar(Name), False);
end;

function LocalZone: LongInt;
begin
  if Zone = kUnknownYet then
    FindLocalZone;
  Result := Zone;
end;

procedure SetLocalZone(Name: PAnsiChar);
begin
  Zone := FindTimeZone(Name, False);
end;

{ how far the clock is ahead depends on the time, because of summer time }
function ToLocal(Time: Int64): Int64;
var
  Raw, Daylight: LongInt;
begin
  if LocalZone = kNoZone then
    Exit(Time);
  GetOffset(Zone, Time, Raw, Daylight);
  Result := Time + Raw + Daylight;
end;

{ the other way is not always clear: when clocks go back, one hour comes twice, and when they go forward, one is
  missing }
function ToUtc(Time: Int64): Int64;
var
  Raw, Daylight: LongInt;
begin
  if LocalZone = kNoZone then
    Exit(Time);
  { for both, what was valid before the change is taken, as the standard says }
  GetOffsetFromLocal(Zone, Time, TLocalOption.kFormer, TLocalOption.kFormer, Raw, Daylight);
  Result := Time - Raw - Daylight;
end;

function CurrentTime: Int64;
begin
  { microseconds }
  Result := PlatformTimeOfDay div 1000;
end;

{ --- texts --- }

{ not translated, since the standard has these texts }
const
  kWeekdays: array[0..6] of array[0..2] of AnsiChar = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  kMonths: array[0..11] of array[0..2] of AnsiChar = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep',
    'Oct', 'Nov', 'Dec');

{ of what is far away: one from 2008 on that begins with the same day of the week, and is as long. By that it is chosen
  what the zone is called }
function EquivalentTime(Time: Int64): Int64;
var
  Day: Int64;
  Year, Month, DayOfMonth, Weekday, Recent: LongInt;
begin
  Day := FloorDiv(Time, kMsPerDay);
  DateOfDay(Day, Year, Month, DayOfMonth);
  { the day of the week of January 1st }
  Weekday := DayOfDate(Year, 0, 1) + 4 - FloorDiv(DayOfDate(Year, 0, 1) + 4, 7) * 7;
  { any year that begins with a Sunday, once with and once without a February 29th }
  Recent := 1967;
  if MonthLength(Year, 1) = 29 then
    Recent := 1956;
  { the days of the week repeat every 28 years }
  Recent := Recent + Weekday * 12 mod 28;
  Recent := 2008 + (Recent + 3 * 28 - 2008) mod 28;
  Result := DayOfDate(Recent, Month, DayOfMonth) * kMsPerDay + Time - Day * kMsPerDay;
end;

{ the text while it is made. All are much shorter than this }
type
  TText = record
    Chars: array[0..255] of Byte;
    Length: LongInt;
    procedure Add(C: AnsiChar); overload; inline;
    procedure Add(S: PAnsiChar); overload;
    procedure AddShort(const S: array of AnsiChar);
    { with zeros in front, so that there are Width of them }
    procedure AddNumber(Value, Width: LongInt);
  end;

procedure TText.Add(C: AnsiChar);
begin
  Chars[Length] := Ord(C);
  Inc(Length);
end;

{ UTF-8, of which the characters are below U+0100 }
procedure TText.Add(S: PAnsiChar);
begin
  while (S^ <> #0) and (Length < 200) do
  begin
    if Ord(S^) in [$C2, $C3] then
    begin
      Add(AnsiChar((Ord(S^) and 3) shl 6 or Ord(S[1]) and 63));
      Inc(S);
    end
    else
      Add(S^);
    Inc(S);
  end;
end;

{ names of days and months, which have no zero at the end }
procedure TText.AddShort(const S: array of AnsiChar);
var
  I: LongInt;
begin
  for I := 0 to High(S) do
    Add(S[I]);
end;

procedure TText.AddNumber(Value, Width: LongInt);
var
  Digits: array[0..11] of AnsiChar;
  Count: LongInt;
begin
  { the digits come from the back }
  Count := 0;
  repeat
    Digits[Count] := AnsiChar(Ord('0') + Value mod 10);
    Inc(Count);
    Value := Value div 10;
  until Value = 0;
  while Count < Width do
  begin
    Add('0');
    Dec(Width);
  end;
  while Count > 0 do
  begin
    Dec(Count);
    Add(Digits[Count]);
  end;
end;

{ as in GMT+0100, or with a colon if IsLong. Offset is minutes }
procedure AddOffset(var T: TText; Offset: LongInt; HasColon: Boolean);
begin
  T.Add('GMT');
  if HasColon and (Offset = 0) then
    Exit;
  if Offset < 0 then
    T.Add('-')
  else
    T.Add('+');
  T.AddNumber(Abs(Offset) div 60, 2);
  if HasColon then
    T.Add(':');
  T.AddNumber(Abs(Offset) mod 60, 2);
end;

function DateToString(Time: Double; Kind: TDateText): TTagged;
var
  T: TText;
  Millis, Shown: Int64;
  D: TDateFields;
  Raw, Daylight, Ignored: LongInt;
  Name: PAnsiChar;

  procedure AddYear;
  begin
    if D.Year < 0 then
      T.Add('-');
    T.AddNumber(Abs(D.Year), 4);
  end;

  procedure AddClock;
  begin
    T.AddNumber(D.Hour, 2);
    T.Add(':');
    T.AddNumber(D.Minute, 2);
    T.Add(':');
    T.AddNumber(D.Second, 2);
  end;

  { as in Tue Mar 01 2022 }
  procedure AddDate;
  begin
    T.AddShort(kWeekdays[D.Weekday]);
    T.Add(' ');
    T.AddShort(kMonths[D.Month]);
    T.Add(' ');
    T.AddNumber(D.Day, 2);
    T.Add(' ');
    AddYear;
  end;

  { as in 14:30:00 GMT+0100 (Central European Standard Time) }
  procedure AddTime;
  begin
    AddClock;
    T.Add(' ');
    AddOffset(T, (Shown - Millis) div 60000, False);
    T.Add(' (');
    Raw := 0;
    Daylight := 0;
    Name := nil;
    { without a zone the clock shows UTC }
    if Zone <> kNoZone then
    begin
      { the names are only asked for times that all systems know }
      if (Millis < 0) or (Millis > Int64(High(LongInt)) * 1000) then
        Millis := EquivalentTime(Millis);
      GetOffset(Zone, Millis, Raw, Daylight);
      { as the zone is called now }
      if Daylight <> 0 then
        Name := TimeZoneLongName(Zone, TLongName.kDaylight, CurrentTime)
      else
        Name := TimeZoneLongName(Zone, TLongName.kStandard, CurrentTime);
      GetOffset(Zone, CurrentTime, Raw, Ignored);
    end;
    if Name <> nil then
      T.Add(Name)
    else
      { a zone without a name is shown by its offset }
      AddOffset(T, (Raw + Daylight) div 60000, True);
    T.Add(')');
  end;

  procedure AddAmericanDate;
  begin
    T.AddNumber(D.Month + 1, 1);
    T.Add('/');
    T.AddNumber(D.Day, 1);
    T.Add('/');
    { there was no year 0 }
    if D.Year <= 0 then
      T.AddNumber(1 - D.Year, 1)
    else
      T.AddNumber(D.Year, 1);
  end;

  { 0 to 23 as 12, 1 to 11, 12, 1 to 11 }
  procedure AddAmericanTime;
  begin
    T.AddNumber((D.Hour + 11) mod 12 + 1, 1);
    T.Add(':');
    T.AddNumber(D.Minute, 2);
    T.Add(':');
    T.AddNumber(D.Second, 2);
    if D.Hour < 12 then
      T.Add(' AM')
    else
      T.Add(' PM');
  end;

begin
  { the same in all of them. toISOString throws before }
  if IsNaN(Time) then
    Exit(AsciiString('Invalid Date'));
  T.Length := 0;
  Millis := Trunc(Time);
  Shown := Millis;
  if not (Kind in [TDateText.kUtcDateAndTime, TDateText.kIsoDateAndTime]) then
    { these show the clock of the machine }
    Shown := ToLocal(Millis);
  D := BreakDownTime(Shown);
  case Kind of
    TDateText.kLocalDate: AddDate;
    TDateText.kLocalTime: AddTime;
    TDateText.kLocalDateAndTime:
      begin
        AddDate;
        T.Add(' ');
        AddTime;
      end;
    TDateText.kUtcDateAndTime:
      begin
        T.AddShort(kWeekdays[D.Weekday]);
        T.Add(', ');
        T.AddNumber(D.Day, 2);
        T.Add(' ');
        T.AddShort(kMonths[D.Month]);
        T.Add(' ');
        AddYear;
        T.Add(' ');
        AddClock;
        T.Add(' GMT');
      end;
    TDateText.kIsoDateAndTime:
      begin
        { other years have six digits and a sign, so that they can be read again }
        if (D.Year >= 0) and (D.Year <= 9999) then
          T.AddNumber(D.Year, 4)
        else
        begin
          if D.Year < 0 then
            T.Add('-')
          else
            T.Add('+');
          T.AddNumber(Abs(D.Year), 6);
        end;
        T.Add('-');
        T.AddNumber(D.Month + 1, 2);
        T.Add('-');
        T.AddNumber(D.Day, 2);
        T.Add('T');
        AddClock;
        T.Add('.');
        T.AddNumber(D.Millisecond, 3);
        T.Add('Z');
      end;
    TDateText.kLocaleDate: AddAmericanDate;
    TDateText.kLocaleTime: AddAmericanTime;
    TDateText.kLocaleDateAndTime:
      begin
        AddAmericanDate;
        T.Add(', ');
        AddAmericanTime;
      end;
  end;
  Result := NewOneByteString(@T.Chars, T.Length);
end;

{ for Date.parse and new Date(text) }
function ParseDateTime(V: TTagged): Double;
var
  Parts: TDateParts;
begin
  if not ParseDate(Chars(V), Parts) then
    Exit(NumberValue(NaNValue));
  Result := MakeDate(MakeDay(Parts.Year, Parts.Month, Parts.Day), MakeTime(Parts.Hour, Parts.Minute, Parts.Second,
    Parts.Millisecond));
  { the text said how far its clock is ahead }
  if Parts.HasOffset then
    Result := Result - Double(Parts.Offset) * Double(1000)
  { it did not, so it is the clock of this machine }
  else if Abs(Result) <= kMaxTimeBeforeUtcInMs then
    Result := ToUtc(Trunc(Result))
  else
    Result := NumberValue(NaNValue);
  Result := TimeClip(Result);
end;

end.
