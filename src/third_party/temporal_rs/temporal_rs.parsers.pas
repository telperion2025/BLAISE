{ temporal_rs.parsers - what Temporal reads from text and how it writes it. After temporal_rs 0.2.3's parsers.rs.
  Copyright (c) the temporal_rs developers. Pascal version copyright (c) 2026 telperion2025. MIT licence, see
  licences/temporal_rs.txt. }
unit temporal_rs.parsers;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.int128, temporal_rs.options, temporal_rs.duration, temporal_rs.iso, ixdtf, icu_calendar;

type
  TParseVariant = (kYearMonth, kMonthDay, kDateTime, kTime);

{ These give False if there is an error, and which. A date that is read is one that exists }
function ReadIxdtf(Text: PAnsiChar; Length: LongInt; Variant: TParseVariant; out R: TParseRecord;
  out Error: PAnsiChar): Boolean;
{ the date and the time without Z }
function ReadDateTime(Text: PAnsiChar; Length: LongInt; out R: TParseRecord; out Error: PAnsiChar): Boolean;
function ReadZonedDateTime(Text: PAnsiChar; Length: LongInt; out R: TParseRecord; out Error: PAnsiChar): Boolean;

{ These fail if there is an error }
function ParseDateTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseZonedDateTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseInstant(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseYearMonth(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseMonthDay(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
function ParseDuration(Text: PAnsiChar; Length: LongInt): TDuration;
{ a calendar's name, or what a date or a time says about it }
function ParseCalendar(Text: PAnsiChar; Length: LongInt): TCalendarKind;

{ of what was read }
function TimeOf(const R: TParseRecord): TIsoTime;
function CalendarOf(const R: TParseRecord): TCalendarKind;
{ in nanoseconds }
function OffsetOf(const Offset: TOffsetRecord): Int64;

function FormatDate(const Date: TIsoDate): ShortString;
{ Digits as in temporal_rs.options }
function FormatTime(const Time: TIsoTime; Digits: LongInt): ShortString;
{ as in +01:00, with seconds if it has any }
function FormatOffset(Offset: Int64): ShortString;
{ rounded to minutes }
function FormatOffsetMinutes(Offset: Int64): ShortString;
function FormatCalendar(Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
function FormatYearMonth(const Date: TIsoDate; Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
function FormatMonthDay(const Date: TIsoDate; Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
function FormatDuration(const Duration: TDuration; Digits: LongInt): ShortString;

implementation

function MakeSlice(Text: PAnsiChar; Length: LongInt): TSlice;
begin
  Result.Text := Text;
  Result.Length := Length;
end;

{ --- reading --- }

function ReadIxdtf(Text: PAnsiChar; Length: LongInt; Variant: TParseVariant; out R: TParseRecord;
  out Error: PAnsiChar): Boolean;
var
  Parser: TIxdtfParser;

  function Wrong(Message: PAnsiChar): Boolean;
  begin
    Error := Message;
    Result := False;
  end;

begin
  Error := nil;
  Parser := TIxdtfParser.Create(Text, Length);
  case Variant of
    TParseVariant.kYearMonth: Result := Parser.ParseYearMonth(R);
    TParseVariant.kMonthDay: Result := Parser.ParseMonthDay(R);
    TParseVariant.kDateTime: Result := Parser.ParseDateTime(R);
  else
    Result := Parser.ParseTime(R);
  end;
  if not Result then
    Exit(Wrong(Parser.Error));
  if (R.Offset.Kind = TOffsetKind.kFull) and (R.Offset.Fraction.Digits > 0) and
    not R.Offset.Fraction.HasNanoseconds then
    Exit(Wrong(kFractionalTimeMoreThanNineDigits));
  if (Variant in [TParseVariant.kYearMonth, TParseVariant.kMonthDay]) and R.HasCalendar and
    not SliceEquals(R.Calendar, 'iso8601', True) then
    Exit(Wrong('YearMonth/MonthDay formats only allowed for ISO calendar.'));
  if R.HasCriticalDuplicate then
    Exit(Wrong('Duplicate calendar value with critical flag found.'));
  if (Variant <> TParseVariant.kTime) and not R.HasDate then
    Exit(Wrong('DateTime strings must contain a Date value.'));
  if R.HasDate then
  begin
    if Variant = TParseVariant.kMonthDay then
      R.Year := 1972;
    if Variant = TParseVariant.kYearMonth then
      R.Day := 1;
    if not IsValidIsoDate(R.Year, R.Month, R.Day) then
      Exit(Wrong('DateTime strings must contain a valid ISO date.'));
  end;
end;

function ReadDateTime(Text: PAnsiChar; Length: LongInt; out R: TParseRecord; out Error: PAnsiChar): Boolean;
begin
  Result := ReadIxdtf(Text, Length, TParseVariant.kDateTime, R, Error);
  if Result and (R.Offset.Kind = TOffsetKind.kZ) then
  begin
    Error := 'UTC designator is not valid for DateTime parsing.';
    Result := False;
  end;
end;

function ReadZonedDateTime(Text: PAnsiChar; Length: LongInt; out R: TParseRecord; out Error: PAnsiChar): Boolean;
begin
  Result := ReadIxdtf(Text, Length, TParseVariant.kDateTime, R, Error);
  if Result and (R.ZoneKind = TTimeZoneRecordKind.kNone) then
  begin
    Error := 'Time zone annotation is required for parsing a zoned date time.';
    Result := False;
  end;
end;

function ParseDateTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
var
  Error: PAnsiChar;
begin
  if not ReadDateTime(Text, Length, Result, Error) then
    FailRange(Error);
end;

function ParseZonedDateTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
var
  Error: PAnsiChar;
begin
  if not ReadZonedDateTime(Text, Length, Result, Error) then
    FailRange(Error);
end;

function ParseInstant(Text: PAnsiChar; Length: LongInt): TParseRecord;
var
  Error: PAnsiChar;
begin
  if not ReadIxdtf(Text, Length, TParseVariant.kDateTime, Result, Error) then
    FailRange(Error);
  if not Result.HasDate or not Result.HasTime or (Result.Offset.Kind = TOffsetKind.kNone) then
    FailRange('Required fields missing from Instant string.');
end;

{ this, or a date with a time }
function ParseVariantOrDateTime(Text: PAnsiChar; Length: LongInt; Variant: TParseVariant): TParseRecord;
var
  Error, OtherError: PAnsiChar;
begin
  if ReadIxdtf(Text, Length, Variant, Result, Error) then
  begin
    if Result.Offset.Kind = TOffsetKind.kZ then
      FailRange('UTC designator is not valid for plain date/time parsing.');
  end
  else if not ReadDateTime(Text, Length, Result, OtherError) then
    FailRange(Error);
end;

function ParseYearMonth(Text: PAnsiChar; Length: LongInt): TParseRecord;
begin
  Result := ParseVariantOrDateTime(Text, Length, TParseVariant.kYearMonth);
end;

function ParseMonthDay(Text: PAnsiChar; Length: LongInt): TParseRecord;
begin
  Result := ParseVariantOrDateTime(Text, Length, TParseVariant.kMonthDay);
end;

function ParseTime(Text: PAnsiChar; Length: LongInt): TParseRecord;
begin
  Result := ParseVariantOrDateTime(Text, Length, TParseVariant.kTime);
  if not Result.HasTime then
    FailRange('PlainTime can only be parsed from strings with a time component.');
end;

function ParseDuration(Text: PAnsiChar; Length: LongInt): TDuration;
const
  kLengths: array[0..2] of LongInt = (3600, 60, 1);
var
  Parser: TIxdtfParser;
  R: TDurationRecord;
  Ns: Int64;
  Minutes, Seconds: Int64;
begin
  Parser := TIxdtfParser.Create(Text, Length);
  if not Parser.ParseDuration(R) then
    FailRange(Parser.Error);
  Ns := 0;
  if R.Fraction.Digits > 0 then
  begin
    if not R.Fraction.HasNanoseconds then
      FailRange(kFractionalTimeMoreThanNineDigits);
    Ns := Int64(R.Fraction.ToNanoseconds) * kLengths[R.FractionUnit];
  end;
  Minutes := Int64(R.Minutes);
  Seconds := Int64(R.Seconds);
  if R.FractionUnit = 0 then
  begin
    Minutes := Ns div 60000000000;
    Ns := Ns mod 60000000000;
  end;
  if R.FractionUnit <= 1 then
  begin
    Seconds := Ns div 1000000000;
    Ns := Ns mod 1000000000;
  end;
  Result := TDuration.Create(Int64(R.Years) * R.Sign, Int64(R.Months) * R.Sign, Int64(R.Weeks) * R.Sign,
    Int64(R.Days) * R.Sign, Int64(R.Hours) * R.Sign, Minutes * R.Sign, Seconds * R.Sign, Ns div 1000000 * R.Sign,
    Ns div 1000 mod 1000 * R.Sign, Ns mod 1000 * R.Sign);
end;

{ Only the first bytes of a long one: there is none that long }
function NameOf(const Slice: TSlice): ShortString;
begin
  if Slice.Length > 255 then
    Exit('?');
  SetLength(Result, Slice.Length);
  Move(Slice.Text^, Result[1], Slice.Length);
end;

function ParseCalendar(Text: PAnsiChar; Length: LongInt): TCalendarKind;
const
  kVariants: array[0..3] of TParseVariant = (TParseVariant.kDateTime, TParseVariant.kTime, TParseVariant.kYearMonth,
    TParseVariant.kMonthDay);
var
  R: TParseRecord;
  Error: PAnsiChar;
  I: LongInt;
begin
  for I := 0 to High(kVariants) do
    if ReadIxdtf(Text, Length, kVariants[I], R, Error) then
      Exit(CalendarOf(R));
  if not FindCalendar(NameOf(MakeSlice(Text, Length)), Result) then
    FailRange('unknown calendar');
end;

function TimeOf(const R: TParseRecord): TIsoTime;
var
  Ns, Second: LongInt;
begin
  if not R.HasTime then
    Exit(kMidnight);
  Ns := 0;
  if R.Fraction.Digits > 0 then
  begin
    if not R.Fraction.HasNanoseconds then
      FailRange(kFractionalTimeMoreThanNineDigits);
    Ns := R.Fraction.ToNanoseconds;
  end;
  { There are no leap seconds }
  Second := R.Second;
  if Second > 59 then
    Second := 59;
  Result := TIsoTime.Create(R.Hour, R.Minute, Second, Ns div 1000000, Ns div 1000 mod 1000, Ns mod 1000,
    TOverflow.kReject);
end;

function CalendarOf(const R: TParseRecord): TCalendarKind;
begin
  if not R.HasCalendar then
    Exit(TCalendarKind.kIso);
  if not FindCalendar(NameOf(R.Calendar), Result) then
    FailRange('unknown calendar');
end;

function OffsetOf(const Offset: TOffsetRecord): Int64;
var
  Ns: LongInt;
begin
  Ns := 0;
  if Offset.Kind = TOffsetKind.kZ then
    Exit(0);
  if (Offset.Kind = TOffsetKind.kFull) and (Offset.Fraction.Digits > 0) then
  begin
    if not Offset.Fraction.HasNanoseconds then
      FailRange(kFractionalTimeMoreThanNineDigits);
    Ns := Offset.Fraction.ToNanoseconds;
  end;
  Result := (Int64(Offset.Hour) * 3600 + Offset.Minute * 60) * 1000000000;
  if Offset.Kind = TOffsetKind.kFull then
    Inc(Result, Int64(Offset.Second) * 1000000000 + Ns);
  Result := Result * Offset.Sign;
end;

{ --- writing --- }

function Digits(Value: QWord; Count: LongInt): ShortString;
var
  I: LongInt;
begin
  SetLength(Result, Count);
  for I := Count downto 1 do
  begin
    Result[I] := Chr(48 + Value mod 10);
    Value := Value div 10;
  end;
end;

function Number(Value: QWord): ShortString;
begin
  Str(Value, Result);
end;

{ of a second, with the point. All that are not zero at the end, unless their number is given }
function Fraction(Ns, Count: LongInt): ShortString;
begin
  if (Count = 0) or (Count = kPrecisionAuto) and (Ns = 0) then
    Exit('');
  Result := '.' + Digits(Ns, 9);
  if Count > 0 then
    SetLength(Result, Count + 1)
  else
    while Result[Length(Result)] = '0' do
      SetLength(Result, Length(Result) - 1);
end;

function FormatYear(Year: LongInt): ShortString;
begin
  if (Year >= 0) and (Year <= 9999) then
    Result := Digits(Year, 4)
  else if Year < 0 then
    Result := '-' + Digits(-Year, 6)
  else
    Result := '+' + Digits(Year, 6);
end;

function FormatDate(const Date: TIsoDate): ShortString;
begin
  Result := FormatYear(Date.Year) + '-' + Digits(Date.Month, 2) + '-' + Digits(Date.Day, 2);
end;

function FormatTime(const Time: TIsoTime; Digits: LongInt): ShortString;
begin
  Result := temporal_rs.parsers.Digits(Time.Hour, 2) + ':' + temporal_rs.parsers.Digits(Time.Minute, 2);
  if Digits <> kPrecisionMinute then
    Result := Result + ':' + temporal_rs.parsers.Digits(Time.Second, 2) + Fraction(Time.Fraction, Digits);
end;

function FormatOffset(Offset: Int64): ShortString;
var
  Seconds: LongInt;
begin
  Result := '+';
  if Offset < 0 then
    Result := '-';
  Offset := Abs(Offset);
  Seconds := LongInt(Offset div 1000000000);
  Result := Result + Digits(Seconds div 3600, 2) + ':' + Digits(Seconds div 60 mod 60, 2);
  if Offset mod 60000000000 <> 0 then
    Result := Result + ':' + Digits(Seconds mod 60, 2) + Fraction(LongInt(Offset mod 1000000000), kPrecisionAuto);
end;

function FormatOffsetMinutes(Offset: Int64): ShortString;
const
  kMinute = Int64(60000000000);
var
  Minutes: Int64;
begin
  Minutes := (Abs(Offset) + kMinute div 2) div kMinute;
  if Offset < 0 then
    Minutes := -Minutes;
  Result := FormatOffset(Minutes * kMinute);
end;

function FormatCalendar(Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
begin
  if (Show = TDisplayCalendar.kNever) or (Show = TDisplayCalendar.kAuto) and (Calendar = TCalendarKind.kIso) then
    Exit('');
  Result := '[';
  if Show = TDisplayCalendar.kCritical then
    Result := '[!';
  Result := Result + 'u-ca=' + kCalendarNames[Calendar] + ']';
end;

function ShowsWholeDate(Calendar: TCalendarKind; Show: TDisplayCalendar): Boolean;
begin
  Result := (Show in [TDisplayCalendar.kAlways, TDisplayCalendar.kCritical]) or (Calendar <> TCalendarKind.kIso);
end;

function FormatYearMonth(const Date: TIsoDate; Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
begin
  Result := FormatYear(Date.Year) + '-' + Digits(Date.Month, 2);
  if ShowsWholeDate(Calendar, Show) then
    Result := Result + '-' + Digits(Date.Day, 2);
  Result := Result + FormatCalendar(Calendar, Show);
end;

function FormatMonthDay(const Date: TIsoDate; Calendar: TCalendarKind; Show: TDisplayCalendar): ShortString;
begin
  Result := Digits(Date.Month, 2) + '-' + Digits(Date.Day, 2);
  if ShowsWholeDate(Calendar, Show) then
    Result := FormatYear(Date.Year) + '-' + Result;
  Result := Result + FormatCalendar(Calendar, Show);
end;

function FormatDuration(const Duration: TDuration; Digits: LongInt): ShortString;
var
  D: TDuration;
  Time: TTimeDuration;
  Text: ShortString;

  procedure Add(Value: Int64; Letter: AnsiChar);
  begin
    if Value <> 0 then
      Text := Text + Number(Value) + Letter;
  end;

begin
  Result := 'P';
  if Duration.Sign < 0 then
    Result := '-P';
  D := Duration.Abs;
  Text := '';
  Add(D.Years, 'Y');
  Add(D.Months, 'M');
  Add(D.Weeks, 'W');
  Add(D.Days, 'D');
  Result := Result + Text;
  Text := '';
  Time := TTimeDuration.FromComponents(0, 0, D.Seconds, D.Milliseconds, D.Microseconds, D.Nanoseconds);
  Add(D.Hours, 'H');
  Add(D.Minutes, 'M');
  if (Time.Sign <> 0) or (Digits >= 0) or (Result = 'P') and (Text = '') then
    Text := Text + Number(Time.Seconds) + Fraction(Time.Subseconds, Digits) + 'S';
  if Text <> '' then
    Result := Result + 'T' + Text;
end;

end.
