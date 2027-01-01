{ v8.builtins_temporal - Temporal: dates, times and durations. After Chromium 150's
  v8/src/objects/js-temporal-objects.cc, v8/src/builtins/builtins-temporal.cc and InitializeTemporal of
  v8/src/init/bootstrapper.cc. Copyright 2021 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/v8.txt. What they do with dates is in third_party/temporal_rs.
  What is different here: all methods and getters are one function, and which one it is stands in a table. Temporal is
  made at once and not when a script first asks for it. The toLocaleString of a
  Duration does as toString. }
unit v8.builtins_temporal;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallTemporal;

implementation

{ the arithmetic is in temporal_rs. This unit turns values of scripts into records and back }
uses
  blaise.platform, icu.timezone, icu_calendar, ixdtf, temporal_rs.builtins, temporal_rs.calendar, temporal_rs.duration,
    timezone_provider.normalizer,
  temporal_rs.int128, temporal_rs.iso, temporal_rs.options, temporal_rs.parsers, temporal_rs.time_zone, v8.bigint,
  v8.builtins, v8.contexts, v8.date, v8.dictionary, v8.install, v8.isolate, v8.js_date_time_format,
  v8.js_duration_format, v8.js_objects, v8.map, v8.message_template,
  v8.object_, v8.objects, v8.option_utils, v8.roots, v8.string_;

type
  { in the order of the instance types and of the native slots }
  TKind = (kDuration, kInstant, kPlainDate, kPlainDateTime, kPlainMonthDay, kPlainTime, kPlainYearMonth,
    kZonedDateTime);
  TKinds = set of TKind;

  TMethod = (
    { of the constructors }
    kFrom, kFromEpochMilliseconds, kFromEpochNanoseconds, kCompare,
    { of Temporal.Now }
    kNowInstant, kNowTimeZoneId, kNow,
    { of the prototypes }
    kToPlainYearMonth, kToPlainMonthDay, kWith, kWithCalendar, kWithPlainTime, kWithTimeZone, kNegated, kAbs, kAdd,
    kSubtract, kUntil, kSince, kRound, kTotal, kEquals, kToPlainDateTime, kToZonedDateTime, kToLocaleString,
    kToString, kToJSON, kValueOf, kStartOfDay, kGetTimeZoneTransition, kToInstant, kToPlainDate, kToPlainTime,
    kToZonedDateTimeISO);

  TField = (kTimeZoneId, kCalendarId, kEra, kEraYear, kYear, kMonth, kMonthCode, kDay, kHour, kMinute, kSecond,
    kMillisecond, kMicrosecond, kNanosecond, kEpochMilliseconds, kEpochNanoseconds, kDayOfWeek, kDayOfYear,
    kWeekOfYear, kYearOfWeek, kHoursInDay, kDaysInWeek, kDaysInMonth, kDaysInYear, kMonthsInYear, kInLeapYear,
    kOffsetNanoseconds, kOffset,
    { of a duration }
    kYears, kMonths, kWeeks, kDays, kHours, kMinutes, kSeconds, kMilliseconds, kMicroseconds, kNanoseconds, kSign,
    kBlank);

  { what is running, for messages }
  TCall = record
    Kind: TKind;
    Method: TMethod;
  end;

  { the records that are kept in the objects }
  PDuration = ^TDuration;
  PInt128 = ^TInt128;
  PPlainDate = ^TPlainDate;
  PPlainDateTime = ^TPlainDateTime;
  PIsoTime = ^TIsoTime;
  PZonedDateTime = ^TZonedDateTime;

  { a text of bytes, for the parsers }
  TText = record
    P: PAnsiChar;
    Length: LongInt;
  end;

  TName = string[31];

{ names as a script sees them }
const
  kNames: array[TKind] of TName = ('Duration', 'Instant', 'PlainDate', 'PlainDateTime', 'PlainMonthDay', 'PlainTime',
    'PlainYearMonth', 'ZonedDateTime');
  { of the parameters of the constructors }
  kLengths: array[TKind] of LongInt = (0, 1, 3, 3, 2, 0, 2, 2);
  { these are in V8's messages as if they were objects }
  kArgumentNames: array[TKind] of TName = ('Duration', 'Instant', 'Date', 'DateTime', 'MonthDay', 'Time', 'YearMonth',
    'ZonedDateTime');
  { names of the methods, also for messages }
  kMethodNames: array[TMethod] of TName = ('from', 'fromEpochMilliseconds', 'fromEpochNanoseconds', 'compare',
    'instant', 'timeZoneId', '', 'toPlainYearMonth', 'toPlainMonthDay', 'with', 'withCalendar', 'withPlainTime',
    'withTimeZone', 'negated', 'abs', 'add', 'subtract', 'until', 'since', 'round', 'total', 'equals',
    'toPlainDateTime', 'toZonedDateTime', 'toLocaleString', 'toString', 'toJSON', 'valueOf', 'startOfDay',
    'getTimeZoneTransition', 'toInstant', 'toPlainDate', 'toPlainTime', 'toZonedDateTimeISO');
  { names of the getters, and of the fields of objects }
  kFieldNames: array[TField] of TName = ('timeZoneId', 'calendarId', 'era', 'eraYear', 'year', 'month', 'monthCode',
    'day', 'hour', 'minute', 'second', 'millisecond', 'microsecond', 'nanosecond', 'epochMilliseconds',
    'epochNanoseconds', 'dayOfWeek', 'dayOfYear', 'weekOfYear', 'yearOfWeek', 'hoursInDay', 'daysInWeek',
    'daysInMonth', 'daysInYear', 'monthsInYear', 'inLeapYear', 'offsetNanoseconds', 'offset', 'years', 'months',
    'weeks', 'days', 'hours', 'minutes', 'seconds', 'milliseconds', 'microseconds', 'nanoseconds', 'sign', 'blank');

  { the others know nothing of calendars }
  kWithCalendars = [TKind.kPlainDate, TKind.kPlainDateTime, TKind.kPlainMonthDay, TKind.kPlainYearMonth,
    TKind.kZonedDateTime];

  kIntegerOutOfRange = 'Integer out of range.';
  kFiniteInteger = 'Expected finite integer.';
  kRoundToMissing = 'Must specify a roundTo parameter.';
  kRoundToMustBeObject = 'roundTo must be an object.';
  kOptionMustBeObject = 'Option must be object:';

{ --- errors --- }

procedure FailType(Message: PAnsiChar);
begin
  ThrowTypeError(TMessageTemplate.kTemporal, AsciiString(Message));
end;

procedure FailRange(Message: PAnsiChar);
begin
  ThrowRangeError(TMessageTemplate.kTemporal, AsciiString(Message));
end;

{ of temporal_rs }
procedure ThrowTemporalError(Kind: temporal_rs.options.TErrorKind; Message: PAnsiChar);
begin
  { there is always something to say }
  if Message = nil then
    Message := 'Unspecified error.';
  { which kind of error a script gets }
  case Kind of
    temporal_rs.options.TErrorKind.kType: FailType(Message);
    temporal_rs.options.TErrorKind.kRange: FailRange(Message);
    temporal_rs.options.TErrorKind.kSyntax:
      ThrowError(v8.isolate.TErrorKind.kSyntaxError, TMessageTemplate.kTemporal, AsciiString(Message));
  { this would be a mistake in here }
  else
    ThrowError(v8.isolate.TErrorKind.kError, TMessageTemplate.kTemporalWithArg, AsciiString('Internal error:'),
      AsciiString(Message));
  end;
end;

{ Text ends with a #0 }
procedure Append(var Text: ShortString; const S: ShortString);
begin
  Text := Text + S;
  Text[Length(Text) + 1] := #0;
end;

{ as V8 calls the method in the messages about options, which is not always what it is }
function MethodText(const C: TCall; out Buffer: ShortString): PAnsiChar;
begin
  Buffer := 'Temporal.';
  if (C.Kind = TKind.kPlainDateTime) and (C.Method = TMethod.kToString) then
    Append(Buffer, 'DateTime')
  else if (C.Kind in [TKind.kPlainTime, TKind.kZonedDateTime]) and (C.Method = TMethod.kRound) then
    Append(Buffer, 'PlainDateTime')
  else if (C.Kind = TKind.kPlainMonthDay) and (C.Method = TMethod.kWith) then
    Append(Buffer, 'PlainYearMonth')
  else
    Append(Buffer, kNames[C.Kind]);
  { the first ones belong to the constructor, and have no prototype in their name }
  if C.Method >= TMethod.kToPlainYearMonth then
    Append(Buffer, '.prototype');
  if (C.Kind = TKind.kZonedDateTime) and (C.Method = TMethod.kUntil) then
    Append(Buffer, '.since')
  else
    Append(Buffer, '.' + kMethodNames[C.Method]);
  Result := @Buffer[1];
end;

{ --- objects: each has a BYTE_ARRAY with a record of temporal_rs --- }

{ both lists are in the same order }
function TypeOfKind(Kind: TKind): TInstanceType; inline;
begin
  Result := TInstanceType(Ord(TInstanceType.JS_TEMPORAL_DURATION) + Ord(Kind));
end;

{ False if V is not of Temporal }
function KindOf(V: TTagged; out Kind: TKind): Boolean;
var
  T: LongInt;
begin
  Kind := TKind.kDuration;
  if IsSmi(V) then
    Exit(False);
  { their types lie in one row }
  T := Ord(TypeOf(V)) - Ord(TInstanceType.JS_TEMPORAL_DURATION);
  Result := (T >= 0) and (T <= Ord(High(TKind)));
  if Result then
    Kind := TKind(T);
end;

{ True if V is of this one type }
function Is_(V: TTagged; Kind: TKind): Boolean; inline;
begin
  Result := HasType(V, TypeOfKind(Kind));
end;

{ the record in the object }
function Data(V: TTagged): Pointer; inline;
begin
  Result := @PByteArray(At(PJSPrimitiveWrapper(At(V)).Value)).Bytes;
end;

{ the record is copied into a list of bytes, which the collector does not look into }
function Wrap(Map: TTagged; const Value; Size: LongInt): TTagged;
var
  Bytes: TTagged;
begin
  Bytes := NewByteArray(Size);
  Move(Value, PByteArray(At(Bytes)).Bytes, Size);
  Result := NewJSObjectFromMap(Map);
  PJSPrimitiveWrapper(At(Result)).Value := Bytes;
end;

{ the map of new objects of this kind }
function MapOfKind(Kind: TKind): TTagged; inline;
begin
  Result := InitialMap(Native(TNativeSlot(Ord(TNativeSlot.sTemporalDuration) + Ord(Kind))));
end;

{ each of these makes the object for a record }
function NewDuration(const D: TDuration): TTagged;
begin
  Result := Wrap(MapOfKind(TKind.kDuration), D, SizeOf(D));
end;

{ the moment is only a number: nanoseconds since 1970 }
function NewInstant(const Ns: TInt128): TTagged;
begin
  Result := Wrap(MapOfKind(TKind.kInstant), Ns, SizeOf(Ns));
end;

{ or a PlainYearMonth or PlainMonthDay }
function NewDate(Kind: TKind; const D: TPlainDate): TTagged;
begin
  Result := Wrap(MapOfKind(Kind), D, SizeOf(D));
end;

{ one with a date, a time and a calendar }
function NewDateTime(const D: TPlainDateTime): TTagged;
begin
  Result := Wrap(MapOfKind(TKind.kPlainDateTime), D, SizeOf(D));
end;

{ only the time of day }
function NewTime(const T: TIsoTime): TTagged;
begin
  Result := Wrap(MapOfKind(TKind.kPlainTime), T, SizeOf(T));
end;

{ a moment with its time zone }
function NewZoned(const Z: TZonedDateTime): TTagged;
begin
  Result := Wrap(MapOfKind(TKind.kZonedDateTime), Z, SizeOf(Z));
end;

{ only ASCII comes from there }
function TextToString(const S: ShortString): TTagged;
begin
  Result := NewOneByteString(@S[1], Length(S));
end;

{ of a string. What is not ASCII becomes something that is nowhere allowed }
function TextOf(V: TTagged): TText;
var
  C: TChars;
  Bytes: TTagged;
  I: LongInt;
begin
  C := Chars(V);
  Result.Length := C.Length;
  if C.IsOneByte then
  begin
    { the bytes of the text itself, without a copy }
    Result.P := PAnsiChar(C.One);
    Exit;
  end;
  Bytes := NewByteArray(C.Length);
  Result.P := @PByteArray(At(Bytes)).Bytes;
  for I := 0 to C.Length - 1 do
    if Ord(C.Two[I]) < 128 then
      Result.P[I] := AnsiChar(Ord(C.Two[I]))
    else
      Result.P[I] := #255;
end;

{ '' if it is too long }
function ShortTextOf(V: TTagged): ShortString;
var
  T: TText;
begin
  T := TextOf(V);
  Result := '';
  if T.Length < 256 then
    { no name that is known is so long }
    SetString(Result, T.P, T.Length);
end;

{ --- numbers --- }

{ without a fraction, which is an error }
function ToIntegerIfIntegral(V: TTagged): Double;
begin
  Result := ToNumberValue(V);
  if not IsFinite(Result) or (Int(Result) <> Result) then
    FailRange(kFiniteInteger);
end;

{ High(Int64) cannot be written as a Double, so it has to be below the next one }
function FitsInt64(X: Double): Boolean; inline;
begin
  Result := (X >= -9223372036854775808.0) and (X < 9223372036854775808.0);
end;

{ for years and the like, which must be whole numbers }
function ToInt64IfIntegral(V: TTagged): Int64;
var
  X: Double;
begin
  X := ToIntegerIfIntegral(V);
  if not FitsInt64(X) then
    FailRange(kIntegerOutOfRange);
  Result := Trunc(X);
end;

{ what is behind the point is cut off }
function ToIntegerWithTruncation(V: TTagged): Double;
begin
  Result := ToNumberValue(V);
  if not IsFinite(Result) then
    FailRange(kFiniteInteger);
  Result := Int(Result);
end;

{ the same, with a value for undefined }
function ToIntegerOr(V: TTagged; Default_: Double): Double;
begin
  if V = UndefinedValue then
    Result := Default_
  else
    Result := ToIntegerWithTruncation(V);
end;

{ a month or a day, which begin with 1 }
function ToPositiveInteger(V: TTagged): Double;
begin
  Result := ToIntegerWithTruncation(V);
  if Result <= 0 then
    FailRange('Expected positive integer.');
end;

{ the number behind epochNanoseconds, which is too large for a Double }
function NanosecondsFromBigInt(V: TTagged): TInt128;
const
  kOutOfRange = 'Nanoseconds out of range.';
var
  B: PBigInt;
  I: LongInt;
  Halves: array[0..1] of QWord;
begin
  B := At(V);
  { more than 127 bits }
  if (B.Length > 4) or (B.Length = 4) and (B.Digits[3] shr 31 <> 0) then
    FailRange(kOutOfRange);
  Halves[0] := 0;
  Halves[1] := 0;
  for I := 0 to B.Length - 1 do
    { two halves of 32 bits each make one part }
    Halves[I div 2] := Halves[I div 2] or QWord(B.Digits[I]) shl (32 * (I and 1));
  Result.Lo := Halves[0];
  Result.Hi := Int64(Halves[1]);
  if B.IsNegative then
    Result := -Result;
  if not IsValidInstant(Result) then
    FailRange(kOutOfRange);
end;

function BigIntFromNanoseconds(const Ns: TInt128): TTagged;
var
  { in two steps, as there is no way for all 128 bits at once }
  Second: TInt128;
begin
  Second := 1000000000;
  Result := BigIntAdd(BigIntMultiply(BigIntFromInt64((Ns div Second).ToInt64), BigIntFromInt64(1000000000)),
    BigIntFromInt64((Ns mod Second).ToInt64));
end;

{ a second 60 is not known here }
function IsValidTime(const Parts: array of Double): Boolean;
const
  kLimits: array[0..5] of LongInt = (23, 59, 59, 999, 999, 999);
var
  I: LongInt;
begin
  for I := 0 to 5 do
    if (Parts[I] < 0) or (Parts[I] > kLimits[I]) then
      Exit(False);
  Result := True;
end;

{ before it is cut to LongInt }
function FitsInt32(X: Double): Boolean; inline;
begin
  Result := (X >= Low(LongInt)) and (X <= High(LongInt));
end;

{ the nearest number in the range }
function Clamp(X: Double; Min, Max: LongInt): LongInt;
begin
  if X <= Min then
    Result := Min
  else if X >= Max then
    Result := Max
  else
    Result := Trunc(X);
end;

{ of numbers without fractions }
function MakeIsoDate(Year, Month, Day: Double): TIsoDate;
begin
  if (Month < 1) or (Month > 12) or not FitsInt32(Year) or (Day < 1) or (Day > 31) or
    not IsValidIsoDate(Trunc(Year), Trunc(Month), Trunc(Day)) then
    FailRange('Invalid ISO date.');
  Result.Year := Trunc(Year);
  Result.Month := Trunc(Month);
  Result.Day := Trunc(Day);
end;

{ --- options --- }

{ the units in the order of TUnit, and then once more as plurals }
const
  kUnitNames: array[0..20] of PAnsiChar = ('nanosecond', 'microsecond', 'millisecond', 'second', 'minute', 'hour',
    'day', 'week', 'month', 'year', 'nanoseconds', 'microseconds', 'milliseconds', 'seconds', 'minutes', 'hours',
    'days', 'weeks', 'months', 'years', 'auto');

{ one option that is one of a few words }
function StringOption(const C: TCall; Options: TTagged; Name: PAnsiChar; const Values: array of PAnsiChar;
  Default_: LongInt): LongInt;
var
  Buffer: ShortString;
begin
  Result := GetStringOption(Options, Name, MethodText(C, Buffer), Values, Default_);
end;

{ options must be an object }
procedure CheckOptions(Options: TTagged; Name: PAnsiChar);
begin
  if not IsReceiver(Options) then
    ThrowTypeError(TMessageTemplate.kTemporalWithArg, AsciiString(kOptionMustBeObject), AsciiString(Name));
end;

{ Options may be undefined here and in the next two }
function GetOverflow(const C: TCall; Options: TTagged): TOverflow;
begin
  if Options = UndefinedValue then
    Exit(TOverflow.kConstrain);
  CheckOptions(Options, 'overflow');
  Result := TOverflow(StringOption(C, Options, 'overflow', ['constrain', 'reject'], 0));
end;

{ which of two moments is meant when the clocks are set back }
function GetDisambiguation(const C: TCall; Options: TTagged): TDisambiguation;
begin
  if Options = UndefinedValue then
    Exit(TDisambiguation.kCompatible);
  CheckOptions(Options, 'disambiguation');
  Result := TDisambiguation(StringOption(C, Options, 'disambiguation', ['compatible', 'earlier', 'later', 'reject'],
    0));
end;

{ what stands behind the time, as in +02:00, may not fit the zone. This says which one counts }
function GetOffsetOption(const C: TCall; Options: TTagged; Fallback: TOffsetDisambiguation): TOffsetDisambiguation;
begin
  if Options = UndefinedValue then
    Exit(Fallback);
  CheckOptions(Options, 'offset');
  Result := TOffsetDisambiguation(StringOption(C, Options, 'offset', ['use', 'prefer', 'ignore', 'reject'],
    Ord(Fallback)));
end;

{ how many digits are behind the seconds: auto or 0 to 9 }
function GetFractionalSecondDigits(Options: TTagged): LongInt;

  procedure Fail;
  begin
    ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, AsciiString('fractionalSecondDigits'));
  end;

var
  V: TTagged;
  X: Double;
begin
  V := GetOption(Options, 'fractionalSecondDigits');
  { auto, which leaves out zeros at the end }
  if V = UndefinedValue then
    Exit(kPrecisionAuto);
  if not IsNumber(V) then
  begin
    { the only text that is allowed. All others are numbers }
    if not StringIs(ToString(V), 'auto') then
      Fail;
    Exit(kPrecisionAuto);
  end;
  X := NumberValue(V);
  if IsNaN(X) or (X < 0) or (X >= 10) then
    Fail;
  Result := Trunc(X);
end;

{ kNone if there is none }
function GetUnit(const C: TCall; Options: TTagged; Name: PAnsiChar; IsRequired: Boolean = False): TUnit;
const
  kUnset = 21;
var
  I: LongInt;
begin
  if IsRequired then
    I := StringOption(C, Options, Name, kUnitNames, kRequired)
  { an error if it is missing }
  else
    I := StringOption(C, Options, Name, kUnitNames, kUnset);
  if I = kUnset then
    Result := TUnit.kNone
  else if I = 20 then
    Result := TUnit.kAuto
  else
    { each unit has a name for one and for many }
    Result := TUnit(Ord(TUnit.kNanosecond) + I mod 10);
end;

{ the hours are no use for a date, nor the years for a time }
procedure CheckUnit(Unit_: TUnit; Group: TUnitGroup; Extra: TUnit = TUnit.kNone);
begin
  if (Unit_ = TUnit.kNone) or (Unit_ = Extra) then
    Exit;
  { auto is only for the largest unit }
  if Unit_ = TUnit.kAuto then
    FailRange('Auto unit not allowed here');
  if (Group = TUnitGroup.kTime) and IsDateUnit(Unit_) or (Group = TUnitGroup.kDate) and not IsDateUnit(Unit_) then
    FailRange('Found date unit, expect time unit');
end;

{ for example 15 for each quarter of an hour }
function GetRoundingIncrement(Options: TTagged): LongInt;
var
  V: TTagged;
  X: Double;
begin
  V := GetOption(Options, 'roundingIncrement');
  if V = UndefinedValue then
    Exit(1);
  X := ToIntegerWithTruncation(V);
  { the rest is checked when the unit is known }
  if (X < 1) or (X > 1e9) then
    FailRange(kIntegerOutOfRange);
  Result := Trunc(X);
end;

{ how to round: up, down, or to the nearest one }
function GetRoundingMode(const C: TCall; Options: TTagged; Fallback: TRoundingMode): TRoundingMode;
begin
  { the first of the modes says that there is none }
  Result := TRoundingMode(1 + StringOption(C, Options, 'roundingMode', ['ceil', 'floor', 'expand', 'trunc', 'halfCeil',
    'halfFloor', 'halfExpand', 'halfTrunc', 'halfEven'], Ord(Fallback) - 1));
end;

function GetShowCalendar(const C: TCall; Options: TTagged): TDisplayCalendar;
begin
  Result := TDisplayCalendar(StringOption(C, Options, 'calendarName', ['auto', 'always', 'never', 'critical'], 0));
end;

function GetDifferenceSettings(const C: TCall; Options: TTagged): TRoundingOptions;
begin
  Options := GetOptionsObject(Options);
  { the order of these can be seen by getters }
  Result.LargestUnit := GetUnit(C, Options, 'largestUnit');
  Result.Increment := GetRoundingIncrement(Options);
  Result.RoundingMode := GetRoundingMode(C, Options, TRoundingMode.kTrunc);
  Result.SmallestUnit := GetUnit(C, Options, 'smallestUnit');
end;

{ --- calendars and time zones --- }

{ of a Temporal object that has one }
function ExtractCalendar(V: TTagged; out Calendar: TCalendarKind): Boolean;
var
  Kind: TKind;
begin
  Calendar := TCalendarKind.kIso;
  Result := KindOf(V, Kind) and (Kind in kWithCalendars);
  { three of them keep a date and a calendar in the same way }
  if Result then
    case Kind of
      TKind.kPlainDateTime: Calendar := PPlainDateTime(Data(V)).Calendar;
      TKind.kZonedDateTime: Calendar := PZonedDateTime(Data(V)).Calendar;
    else
      Calendar := PPlainDate(Data(V)).Calendar;
    end;
end;

function ToCalendar(V: TTagged): TCalendarKind;
const
  { a text with a date in it may name a calendar too }
  kVariants: array[0..3] of TParseVariant = (TParseVariant.kDateTime, TParseVariant.kTime, TParseVariant.kYearMonth,
    TParseVariant.kMonthDay);
var
  T: TText;
  Name: ShortString;
  R: TParseRecord;
  Error: PAnsiChar;
  I: LongInt;
begin
  if ExtractCalendar(V, Result) then
    Exit;
  if not IsString(V) then
    FailType('Calendar must be string or calendared Temporal object.');
  { the name itself, or a date with the calendar in brackets behind it }
  T := TextOf(V);
  Name := ShortTextOf(V);
  { tried as each kind of text }
  for I := 0 to High(kVariants) do
    if ReadIxdtf(T.P, T.Length, kVariants[I], R, Error) then
    begin
      { it can be read as a date, but names no calendar }
      if not R.HasCalendar then
        Exit(TCalendarKind.kIso);
      Name := '';
      if R.Calendar.Length < 256 then
        SetString(Name, R.Calendar.Text, R.Calendar.Length);
      Break;
    end;
  { a name, or what stood in the brackets }
  if not FindCalendar(Name, Result) then
    FailRange('Invalid calendar string');
end;

{ the calendar of an object: from Temporal, or its property }
function CalendarOfObject(V: TTagged): TCalendarKind;
var
  C: TTagged;
begin
  if ExtractCalendar(V, Result) then
    Exit;
  { it is asked for before all other fields }
  C := GetOption(V, 'calendar');
  if C = UndefinedValue then
    Result := TCalendarKind.kIso
  else
    Result := ToCalendar(C);
end;

{ of the constructors, which take only names }
function CalendarArgument(V: TTagged): TCalendarKind;
begin
  Result := TCalendarKind.kIso;
  { the calendar of ISO if nothing is given }
  if V = UndefinedValue then
    Exit;
  if not IsString(V) then
    FailType('Calendar must be string.');
  if not FindCalendar(ShortTextOf(V), Result) then
    ThrowRangeError(TMessageTemplate.kTemporalWithArg, AsciiString('Unknown calendar type'), V);
end;

{ a time zone from its name, an offset, or an object that has one }
function ToTimeZone(V: TTagged): TTimeZone;
var
  T: TText;
begin
  { it brings its own }
  if Is_(V, TKind.kZonedDateTime) then
    Exit(PZonedDateTime(Data(V)).Zone);
  if not IsString(V) then
    FailType('Time zone must be string or ZonedDateTime object.');
  T := TextOf(V);
  Result := TTimeZone.FromText(T.P, T.Length);
end;

function SystemTimeZone: TTimeZone;
{ without a known zone it is UTC }
begin
  Result := TTimeZone.Utc;
  if (LocalZone <> kNoZone) and (PrimaryName(LocalZone) <> PrimaryName(Result.Zone)) then
    Result.Zone := LocalZone;
end;

function SystemNanoseconds: TInt128;
begin
  { microseconds }
  Result := TInt128(PlatformTimeOfDay) * TInt128(1000);
end;

{ --- the fields of objects --- }

type
  { The numbers have no fractions, but may be large }
  TTimeFields = record
    Has: array[0..5] of Boolean;
    Parts: array[0..5] of Double;
    procedure Clear;
    function Regulate(Overflow: TOverflow): TPartialTime;
  end;

  TFieldGroup = (kDay, kMonth, kYear, kTime, kOffset, kTimeZone);
  TFieldGroups = set of TFieldGroup;
  TRequiredFields = (kNone, kPartial, kTimeZone);

  { all that can be given of a date and a time }
  TFields = record
    Calendar: TCalendarKind;
    HasDay, HasMonth, HasMonthCode, HasYear, HasEra, HasEraYear: Boolean;
    Day, Month, Year, EraYear: Double;
    MonthCode: TMonthCode;
    Era: ShortString;
    Time: TTimeFields;
    HasOffset: Boolean;
    Offset: Int64;
    HasZone: Boolean;
    Zone: TTimeZone;
    function RegulateDate(Overflow: TOverflow): TCalendarFields;
  end;

{ which fields a date has }
const
  kDateGroups = [TFieldGroup.kDay, TFieldGroup.kMonth, TFieldGroup.kYear];
  kTimeNames: array[0..5] of PAnsiChar = ('hour', 'minute', 'second', 'millisecond', 'microsecond', 'nanosecond');
  { the fields of times in the order of their names }
  kSortedTime: array[0..5] of LongInt = (0, 4, 3, 1, 5, 2);

{ no field is there yet }
procedure TTimeFields.Clear;
var
  I: LongInt;
begin
  for I := 0 to 5 do
  begin
    Has[I] := False;
    Parts[I] := 0;
  end;
end;

{ the numbers of the script as a time that can be used }
function TTimeFields.Regulate(Overflow: TOverflow): TPartialTime;
const
  kLimits: array[0..5] of LongInt = (23, 59, 59, 999, 999, 999);
var
  I: LongInt;
begin
  { an error, or the nearest one that there is }
  if (Overflow = TOverflow.kReject) and not IsValidTime(Parts) then
    FailRange('Invalid time provided');
  { only the fields that are there count later }
  for I := 0 to 5 do
  begin
    Result.Has[I] := Has[I];
    Result.Parts[I] := Clamp(Parts[I], 0, kLimits[I]);
  end;
end;

{ the same for the date }
function TFields.RegulateDate(Overflow: TOverflow): TCalendarFields;

  { throws or takes the nearest one, as Overflow says }
  function Regulated(Value: Double; Min, Max, MaxRejected: LongInt): LongInt;
  begin
    if (Overflow = TOverflow.kReject) and ((Value > MaxRejected) or (Value < Min)) then
      FailRange(kIntegerOutOfRange);
    Result := Clamp(Value, Min, Max);
  end;

var
  I: LongInt;
begin
  Result.Clear;
  { a day or month beyond 255 is an error, and otherwise at most 127 }
  if HasYear then
    Result.SetYear(Regulated(Year, Low(LongInt), High(LongInt), High(LongInt)));
  if HasMonth then
    if Overflow = TOverflow.kReject then
      Result.SetMonth(Regulated(Month, 0, 255, 255))
    else
      Result.SetMonth(Regulated(Month, -128, 127, 127));
  if HasDay then
    if Overflow = TOverflow.kReject then
      Result.SetDay(Regulated(Day, 0, 255, 255))
    else
      Result.SetDay(Regulated(Day, -128, 127, 127));
  { years of an era, as in Japan }
  if HasEraYear then
  begin
    Result.HasEraYear := True;
    Result.EraYear := Regulated(EraYear, Low(LongInt), High(LongInt), High(LongInt));
  end;
  { M05L and the like }
  if HasMonthCode then
    Result.SetMonthCode(MonthCode);
  { the era as a short text }
  if HasEra and (Era <> '') then
  begin
    if Length(Era) > 19 then
      FailRange('Invalid era code.');
    for I := 1 to Length(Era) do
      { no text of another language }
      if (Era[I] = #0) or (Era[I] > #127) then
        FailRange('Invalid era code.');
    Result.HasEra := True;
    { no era has such a long name }
    if Length(Era) > High(Result.Era) then
      Result.Era := '?'
    else
      Result.Era := Era;
  end;
end;

{ M and two digits, and an L for a leap month }
function ToMonthCode(V: TTagged): TMonthCode;
const
  kOutOfRange = 'Month code out of range.';
var
  S: ShortString;
begin
  if IsReceiver(V) then
    V := ToPrimitive(V, TPrimitiveHint.kString);
  if not IsString(V) then
    FailType(kOutOfRange);
  S := ShortTextOf(V);
  { M00 does not exist }
  if not (Length(S) in [3, 4]) or (S[1] <> 'M') or not (S[2] in ['0'..'9']) or not (S[3] in ['0'..'9']) or
    (Length(S) = 4) and (S[4] <> 'L') or (S = 'M00') then
    FailRange(kOutOfRange);
  { the two digits as a number }
  Result.Number := (Ord(S[2]) - 48) * 10 + Ord(S[3]) - 48;
  Result.IsLeap := Length(S) = 4;
end;

{ in nanoseconds }
function ToOffset(V: TTagged): Int64;
var
  T: TText;
  Parser: TIxdtfParser;
  Offset: TOffsetRecord;
begin
  if IsReceiver(V) then
    V := ToPrimitive(V, TPrimitiveHint.kString);
  if not IsString(V) then
    FailType('Offset must be string.');
  T := TextOf(V);
  { the parser of dates knows how to read it }
  Parser := TIxdtfParser.Create(T.P, T.Length);
  if not Parser.ParseOffset(Offset) then
    FailRange(Parser.Error);
  { as one number }
  Result := OffsetOf(Offset);
end;

{ They are read in the order of their names }
procedure PrepareFields(out F: TFields; Calendar: TCalendarKind; V: TTagged; Groups: TFieldGroups;
  Required: TRequiredFields);
var
  IsAny: Boolean;
  Value: TTagged;

  { reads one, and says if it was there }
  function Has(Group: TFieldGroup; Name: PAnsiChar): Boolean;
  begin
    Result := False;
    if not (Group in Groups) then
      Exit;
    { the getter of a script runs here }
    Value := GetOption(V, Name);
    Result := Value <> UndefinedValue;
    IsAny := IsAny or Result;
  end;

  { one field of the time }
  procedure ReadTime(I: LongInt);
  begin
    F.Time.Has[I] := Has(TFieldGroup.kTime, kTimeNames[I]);
    if F.Time.Has[I] then
      F.Time.Parts[I] := ToIntegerWithTruncation(Value);
  end;

begin
  { later it is an error if there was none }
  IsAny := False;
  F.Calendar := Calendar;
  F.Time.Clear;
  { day, era, eraYear, hour, microsecond, and so on }
  F.HasEra := False;
  F.HasEraYear := False;
  F.HasDay := Has(TFieldGroup.kDay, 'day');
  if F.HasDay then
    F.Day := ToPositiveInteger(Value);
  { most calendars have no eras }
  if CalendarHasEras(Calendar) then
  begin
    F.HasEra := Has(TFieldGroup.kYear, 'era');
    if F.HasEra then
    begin
      Value := ToString(Value);
      F.Era := ShortTextOf(Value);
      { there is no era with this name, which gives the right error later }
      if Chars(Value).Length > 255 then
        F.Era := #0;
    end;
    F.HasEraYear := Has(TFieldGroup.kYear, 'eraYear');
    if F.HasEraYear then
      F.EraYear := ToIntegerWithTruncation(Value);
  end;
  { the rest in the order of their names, as a script can see }
  ReadTime(0);
  ReadTime(4);
  ReadTime(3);
  ReadTime(1);
  { month and monthCode may both be there, and must then fit }
  F.HasMonth := Has(TFieldGroup.kMonth, 'month');
  if F.HasMonth then
    F.Month := ToPositiveInteger(Value);
  F.HasMonthCode := Has(TFieldGroup.kMonth, 'monthCode');
  if F.HasMonthCode then
    F.MonthCode := ToMonthCode(Value);
  ReadTime(5);
  F.HasOffset := Has(TFieldGroup.kOffset, 'offset');
  { the offset is read as a text }
  if F.HasOffset then
    F.Offset := ToOffset(Value);
  ReadTime(2);
  F.HasZone := Has(TFieldGroup.kTimeZone, 'timeZone');
  { the zone comes last }
  if F.HasZone then
    F.Zone := ToTimeZone(Value)
  { without a zone the others are no use }
  else if Required = TRequiredFields.kTimeZone then
    FailType('Must specify time zone.');
  F.HasYear := Has(TFieldGroup.kYear, 'year');
  if F.HasYear then
    F.Year := ToIntegerWithTruncation(Value);
  if (Required = TRequiredFields.kPartial) and not IsAny then
    FailType('Must specify at least one calendar field.');
end;

{ What is missing is not given if IsPartial, and otherwise 0 }
procedure ReadTimeFields(out F: TTimeFields; V: TTagged; IsPartial: Boolean);
var
  I, K: LongInt;
  Value: TTagged;
  IsAny: Boolean;
begin
  F.Clear;
  IsAny := False;
  { hour, microsecond, millisecond, and so on }
  for I in kSortedTime do
  begin
    Value := GetOption(V, kTimeNames[I]);
    F.Has[I] := Value <> UndefinedValue;
    if F.Has[I] then
    begin
      IsAny := True;
      F.Parts[I] := ToIntegerWithTruncation(Value);
    end;
  end;
  { an empty object is most probably a mistake }
  if not IsAny then
    FailType('Must specify at least one time field.');
  { those that are not there are 0, as if they had been given }
  if not IsPartial then
    for K := 0 to 5 do
      F.Has[K] := True;
end;

{ an object with some fields for with }
procedure CheckIsPartial(V: TTagged);
var
  Kind: TKind;
begin
  { a whole date would not say what is to be changed, and neither may the calendar be }
  if not IsReceiver(V) or KindOf(V, Kind) and not (Kind in [TKind.kDuration, TKind.kInstant]) or
    (GetOption(V, 'calendar') <> UndefinedValue) or (GetOption(V, 'timeZone') <> UndefinedValue) then
    FailType('Argument to with() must contain some date/time fields.');
end;

{ --- values from anything. Options may be kNoArgument if there are none to be read --- }

const
  { the fields of durations in the order of their names, as numbers from years to nanoseconds }
  kSortedDuration: array[0..9] of LongInt = (3, 4, 8, 7, 5, 1, 9, 6, 2, 0);

{ the two smallest may be larger than 64 bits }
type
  TDurationParts = record
    Large: array[0..7] of Int64;
    Small: array[8..9] of Double;
  end;

function DurationFromParts(const P: TDurationParts): TDuration;
begin
  Result := TDuration.Create(P.Large[0], P.Large[1], P.Large[2], P.Large[3], P.Large[4], P.Large[5], P.Large[6],
    P.Large[7], TInt128.FromDouble(P.Small[8]), TInt128.FromDouble(P.Small[9]));
end;

{ P has what stays if it is not given }
function ReadDuration(V: TTagged; var P: TDurationParts): TDuration;
var
  I: LongInt;
  Value: TTagged;
  X: Double;
  IsAny: Boolean;
begin
  if not IsReceiver(V) then
    FailType('Must provide a duration.');
  IsAny := False;
  { in the order of the names }
  for I in kSortedDuration do
  begin
    { the names stand in the table, one behind the other }
    Value := GetOption(V, @kFieldNames[TField(Ord(TField.kYears) + I)][1]);
    if Value = UndefinedValue then
      Continue;
    IsAny := True;
    X := ToIntegerIfIntegral(Value);
    { not cut off: a duration of 1.5 hours is an error }
    if I >= 8 then
      P.Small[I] := X
    else if FitsInt64(X) then
      P.Large[I] := Trunc(X)
    else
      FailRange('Duration field out of range.');
  end;
  { none of the ten was there }
  if not IsAny then
    FailType('Did not provide any valid Duration fields.');
  Result := DurationFromParts(P);
end;

{ a duration from an object, or a text like P1DT2H }
function ToDuration(V: TTagged): TDuration;
var
  P: TDurationParts;
  T: TText;
begin
  if Is_(V, TKind.kDuration) then
    Exit(PDuration(Data(V))^);
  if not IsReceiver(V) then
  begin
    if not IsString(V) then
      FailType('Duration argument must be Duration or string.');
    { the text by its own parser }
    T := TextOf(V);
    Exit(ParseDuration(T.P, T.Length));
  end;
  { what is not given is 0 }
  FillChar(P, SizeOf(P), 0);
  Result := ReadDuration(V, P);
end;

function ToInstant(V: TTagged): TInt128;
var
  T: TText;
begin
  if Is_(V, TKind.kInstant) then
    Exit(PInt128(Data(V))^);
  if Is_(V, TKind.kZonedDateTime) then
    Exit(PZonedDateTime(Data(V)).Ns);
  { an object is made text first }
  if IsReceiver(V) then
    V := ToPrimitive(V, TPrimitiveHint.kString);
  if not IsString(V) then
    FailType('Instant argument must be Instant or string.');
  T := TextOf(V);
  Result := InstantFromText(ParseInstant(T.P, T.Length));
end;

function ReadOverflow(const C: TCall; Options: TTagged): TOverflow;
begin
  { compare and the like have no options }
  if Options = kNoArgument then
    Result := TOverflow.kConstrain
  else
    Result := GetOverflow(C, Options);
end;

{ throws if V is neither }
procedure CheckObjectOrString(Kind: TKind; V: TTagged);
var
  Buffer: ShortString;
begin
  if IsReceiver(V) or IsString(V) then
    Exit;
  Buffer := kArgumentNames[Kind];
  if Kind = TKind.kPlainTime then
    Append(Buffer, '-like argument must be object or string')
  else
    Append(Buffer, ' argument must be object or string.');
  FailType(@Buffer[1]);
end;

{ a time from an object or a text }
function ToTime(const C: TCall; V, Options: TTagged): TIsoTime;
var
  F: TTimeFields;
  T: TText;
  Overflow: TOverflow;
begin
  CheckObjectOrString(TKind.kPlainTime, V);
  { a text: 10:30, or a date with a time }
  if IsString(V) then
  begin
    T := TextOf(V);
    Result := TimeOf(ParseTime(T.P, T.Length));
    { read also where it is of no use, as an error in it has to be told }
    ReadOverflow(C, Options);
    Exit;
  end;
  { the others have a time in them }
  if Is_(V, TKind.kPlainTime) or Is_(V, TKind.kPlainDateTime) or Is_(V, TKind.kZonedDateTime) then
  begin
    { the time of that object }
    if Is_(V, TKind.kPlainTime) then
      Result := PIsoTime(Data(V))^
    else if Is_(V, TKind.kPlainDateTime) then
      Result := PPlainDateTime(Data(V)).Iso.Time
    else
      Result := PZonedDateTime(Data(V)).DateTime.Time;
    ReadOverflow(C, Options);
    Exit;
  end;
  { an object with hour, minute and so on }
  ReadTimeFields(F, V, False);
  Overflow := ReadOverflow(C, Options);
  Result := PlainTimeFromPartial(F.Regulate(Overflow), Overflow);
end;

{ a date from an object or a text }
function ToDate(const C: TCall; V, Options: TTagged): TPlainDate;
var
  F: TFields;
  T: TText;
  R: TParseRecord;
  Overflow: TOverflow;
begin
  CheckObjectOrString(TKind.kPlainDate, V);
  { the options are read after the text is, and only for their errors }
  if IsString(V) then
  begin
    T := TextOf(V);
    R := temporal_rs.parsers.ParseDateTime(T.P, T.Length);
    ReadOverflow(C, Options);
    Exit(PlainDateFromText(R));
  end;
  { the others have a date in them }
  if Is_(V, TKind.kPlainDate) or Is_(V, TKind.kPlainDateTime) or Is_(V, TKind.kZonedDateTime) then
  begin
    { the date of that object }
    if Is_(V, TKind.kPlainDate) then
      Result := PPlainDate(Data(V))^
    else if Is_(V, TKind.kPlainDateTime) then
      Result := PlainDate(PPlainDateTime(Data(V)).Iso.Date, PPlainDateTime(Data(V)).Calendar)
    else
      Result := PlainDate(PZonedDateTime(Data(V)).DateTime.Date, PZonedDateTime(Data(V)).Calendar);
    ReadOverflow(C, Options);
    Exit;
  end;
  { an object with year, month and day }
  PrepareFields(F, CalendarOfObject(V), V, kDateGroups, TRequiredFields.kNone);
  Overflow := ReadOverflow(C, Options);
  Result := PlainDateFromPartial(F.Calendar, F.RegulateDate(Overflow), Overflow);
end;

{ a date and a time from an object or a text }
function ToDateTime(const C: TCall; V, Options: TTagged): TPlainDateTime;
var
  F: TFields;
  T: TText;
  R: TParseRecord;
  Overflow: TOverflow;
  D: TCalendarFields;
begin
  CheckObjectOrString(TKind.kPlainDateTime, V);
  if IsString(V) then
  begin
    T := TextOf(V);
    R := temporal_rs.parsers.ParseDateTime(T.P, T.Length);
    ReadOverflow(C, Options);
    Exit(PlainDateTimeFromText(R));
  end;
  { of a date alone the time is midnight }
  if Is_(V, TKind.kPlainDateTime) or Is_(V, TKind.kPlainDate) or Is_(V, TKind.kZonedDateTime) then
  begin
    ReadOverflow(C, Options);
    if Is_(V, TKind.kPlainDateTime) then
      Result := PPlainDateTime(Data(V))^
    else if Is_(V, TKind.kPlainDate) then
      { a date alone begins at midnight }
      Result := PlainDateTime(TIsoDateTime.Create(PPlainDate(Data(V)).Iso, kMidnight), PPlainDate(Data(V)).Calendar)
    else
      Result := PlainDateTime(PZonedDateTime(Data(V)).DateTime, PZonedDateTime(Data(V)).Calendar);
    Exit;
  end;
  PrepareFields(F, CalendarOfObject(V), V, kDateGroups + [TFieldGroup.kTime], TRequiredFields.kNone);
  Overflow := ReadOverflow(C, Options);
  D := F.RegulateDate(Overflow);
  Result := PlainDateTimeFromPartial(F.Calendar, D, F.Time.Regulate(Overflow), Overflow);
end;

{ or a PlainMonthDay }
function ToYearMonth(const C: TCall; Kind: TKind; V, Options: TTagged): TPlainDate;
var
  F: TFields;
  T: TText;
  R: TParseRecord;
  Overflow: TOverflow;
  Groups: TFieldGroups;
begin
  CheckObjectOrString(Kind, V);
  if IsString(V) then
  begin
    T := TextOf(V);
    if Kind = TKind.kPlainMonthDay then
      R := ParseMonthDay(T.P, T.Length)
    else
      R := ParseYearMonth(T.P, T.Length);
    ReadOverflow(C, Options);
    { these two keep a whole date too, where one part does not count }
    if Kind = TKind.kPlainMonthDay then
      Result := PlainMonthDayFromText(R)
    else
      Result := PlainYearMonthFromText(R);
    Exit;
  end;
  if Is_(V, Kind) then
  begin
    ReadOverflow(C, Options);
    Exit(PPlainDate(Data(V))^);
  end;
  { which fields it may have }
  Groups := kDateGroups;
  { a day is not even read }
  if Kind = TKind.kPlainYearMonth then
    Groups := [TFieldGroup.kYear, TFieldGroup.kMonth];
  PrepareFields(F, CalendarOfObject(V), V, Groups, TRequiredFields.kNone);
  { a text or an object cannot be a wrong one of these }
  Overflow := ReadOverflow(C, Options);
  if Kind = TKind.kPlainMonthDay then
    Result := PlainMonthDayFromPartial(F.Calendar, F.RegulateDate(Overflow), Overflow)
  else
    Result := PlainYearMonthFromPartial(F.Calendar, F.RegulateDate(Overflow), Overflow);
end;

{ a moment in a zone, from an object or a text with the zone in brackets }
function ToZoned(const C: TCall; V, Options: TTagged): TZonedDateTime;
var
  F: TFields;
  T: TText;
  R: TParseRecord;
  Overflow: TOverflow;
  Disambiguation: TDisambiguation;
  Offset: TOffsetDisambiguation;
  D: TCalendarFields;

  { the order can be seen by getters }
  procedure ReadOptions;
  begin
    { what holds when no options are given }
    Overflow := TOverflow.kConstrain;
    Disambiguation := TDisambiguation.kCompatible;
    Offset := TOffsetDisambiguation.kReject;
    { the caller has none, as in until or equals }
    if Options = kNoArgument then
      Exit;
    Disambiguation := GetDisambiguation(C, Options);
    Offset := GetOffsetOption(C, Options, TOffsetDisambiguation.kReject);
    Overflow := GetOverflow(C, Options);
  end;

begin
  CheckObjectOrString(TKind.kZonedDateTime, V);
  if IsString(V) then
  begin
    T := TextOf(V);
    R := ParseZonedDateTime(T.P, T.Length);
    { it must exist before the options are read }
    TTimeZone.FromRecord(R);
    CalendarOf(R);
    ReadOptions;
    Exit(ZonedDateTimeFromText(R, Disambiguation, Offset));
  end;
  { the same moment again }
  if Is_(V, TKind.kZonedDateTime) then
  begin
    ReadOptions;
    Exit(PZonedDateTime(Data(V))^);
  end;
  { all fields. Only the time zone must be there }
  PrepareFields(F, CalendarOfObject(V), V, kDateGroups + [TFieldGroup.kTime, TFieldGroup.kOffset,
    TFieldGroup.kTimeZone], TRequiredFields.kTimeZone);
  ReadOptions;
  { the date first, then the time }
  D := F.RegulateDate(Overflow);
  Result := ZonedDateTimeFromPartial(F.Calendar, F.Zone, D, F.Time.Regulate(Overflow), F.HasOffset, F.Offset, Overflow,
    Disambiguation, Offset);
end;

{ of options, which may be undefined }
function GetRelativeTo(Options: TTagged): TRelativeTo;
const
  kMustBeObjectOrString = 'relativeTo must be object or string.';
var
  V: TTagged;
  T: TText;
  F: TFields;
  D: TCalendarFields;
  Time: TPartialTime;
begin
  { nothing is given }
  Result := RelativeToNone;
  if Options = UndefinedValue then
    Exit;
  CheckOptions(Options, 'relativeTo');
  V := GetOption(Options, 'relativeTo');
  { without it only units of fixed length can be used }
  if V = UndefinedValue then
    Exit;
  if IsString(V) then
  begin
    T := TextOf(V);
    Exit(RelativeToFromText(T.P, T.Length));
  end;
  if not IsReceiver(V) then
    FailType(kMustBeObjectOrString);
  { a date if there is no time zone }
  Result.Kind := TRelativeKind.kPlainDate;
  if Is_(V, TKind.kZonedDateTime) then
  begin
    Result.Kind := TRelativeKind.kZonedDateTime;
    Result.Zoned := PZonedDateTime(Data(V))^;
  end
  else if Is_(V, TKind.kPlainDate) then
    Result.Date := PPlainDate(Data(V))^
  else if Is_(V, TKind.kPlainDateTime) then
    Result.Date := PlainDate(PPlainDateTime(Data(V)).Iso.Date, PPlainDateTime(Data(V)).Calendar)
  { any other object with fields }
  else
  begin
    PrepareFields(F, CalendarOfObject(V), V, kDateGroups + [TFieldGroup.kTime, TFieldGroup.kOffset,
      TFieldGroup.kTimeZone], TRequiredFields.kNone);
    D := F.RegulateDate(TOverflow.kConstrain);
    Time := F.Time.Regulate(TOverflow.kConstrain);
    { the zone decides which of the two it is }
    if not F.HasZone then
      Result.Date := PlainDateFromPartial(F.Calendar, D, TOverflow.kConstrain)
    else
    begin
      Result.Kind := TRelativeKind.kZonedDateTime;
      Result.Zoned := ZonedDateTimeFromPartial(F.Calendar, F.Zone, D, Time, F.HasOffset, F.Offset,
        TOverflow.kConstrain, TDisambiguation.kCompatible, TOffsetDisambiguation.kReject);
    end;
  end;
end;

{ --- getters --- }

{ of what has a date }
function DateField(const Iso: TIsoDate; Calendar: TCalendarKind; Field: TField): TTagged;
var
  D: TCalendarDate;
  Week, Year: LongInt;
begin
  case Field of
    { these are the same for all calendars }
    TField.kCalendarId: Exit(TextToString(kCalendarNames[Calendar]));
    TField.kDaysInWeek: Exit(Smi(7));
    TField.kDayOfWeek: Exit(Smi(DayOfWeek(Iso)));
    TField.kWeekOfYear, TField.kYearOfWeek:
    begin
      { other calendars have no such weeks }
      if Calendar <> TCalendarKind.kIso then
        Exit(UndefinedValue);
      WeekOfYear(Iso, Week, Year);
      if Field = TField.kYearOfWeek then
        Week := Year;
      Exit(Smi(Week));
    end;
  end;
  { for all others it has to be computed }
  D := DateInCalendar(Calendar, Iso);
  Result := UndefinedValue;
  { names as they are used in this calendar }
  case Field of
    TField.kEra:
      if D.HasEra then
        Result := TextToString(D.Era);
    TField.kEraYear:
      { undefined in calendars without eras }
      if D.HasEra then
        Result := Smi(D.EraYear);
    TField.kYear: Result := Smi(D.Year);
    TField.kMonth: Result := Smi(D.Month);
    TField.kMonthCode: Result := TextToString(D.MonthCode.Text);
    TField.kDay: Result := Smi(D.Day);
    TField.kDayOfYear: Result := Smi(D.DayOfYear);
    TField.kDaysInMonth: Result := Smi(D.DaysInMonth);
    TField.kDaysInYear: Result := Smi(D.DaysInYear);
    TField.kMonthsInYear: Result := Smi(D.MonthsInYear);
    TField.kInLeapYear: Result := ToBoolean_(D.IsInLeapYear);
  end;
end;

{ one part of a time }
function TimeField(const Time: TIsoTime; Field: TField): TTagged;
begin
  case Field of
    TField.kHour: Result := Smi(Time.Hour);
    TField.kMinute: Result := Smi(Time.Minute);
    TField.kSecond: Result := Smi(Time.Second);
    TField.kMillisecond: Result := Smi(Time.Millisecond);
    TField.kMicrosecond: Result := Smi(Time.Microsecond);
  else
    Result := Smi(Time.Nanosecond);
  end;
end;

{ one part of a duration }
function DurationField(const D: TDuration; Field: TField): TTagged;
begin
  case Field of
    TField.kYears: Result := NewNumberFromInt(D.Years);
    TField.kMonths: Result := NewNumberFromInt(D.Months);
    TField.kWeeks: Result := NewNumberFromInt(D.Weeks);
    TField.kDays: Result := NewNumberFromInt(D.Days);
    TField.kHours: Result := NewNumberFromInt(D.Hours);
    TField.kMinutes: Result := NewNumberFromInt(D.Minutes);
    TField.kSeconds: Result := NewNumberFromInt(D.Seconds);
    TField.kMilliseconds: Result := NewNumberFromInt(D.Milliseconds);
    { these two can be larger than an Int64 }
    TField.kMicroseconds: Result := NewNumber(D.Microseconds.ToDouble);
    TField.kNanoseconds: Result := NewNumber(D.Nanoseconds.ToDouble);
    TField.kSign: Result := Smi(D.Sign);
  else
    { blank: true if all is 0 }
    Result := ToBoolean_(D.Sign = 0);
  end;
end;

{ whole milliseconds of a moment }
function EpochMilliseconds(const Ns: TInt128): TTagged;
begin
  { always down, also before 1970 }
  Result := NewNumberFromInt(Ns.DivEuclid(1000000).ToInt64);
end;

{ one field of a moment in its zone }
function ZonedField(const Z: TZonedDateTime; Field: TField): TTagged;
begin
  case Field of
    TField.kTimeZoneId: Result := TextToString(Z.Zone.Identifier);
    TField.kEpochMilliseconds: Result := EpochMilliseconds(Z.Ns);
    TField.kEpochNanoseconds: Result := BigIntFromNanoseconds(Z.Ns);
    { mostly 24, but not on days when the clocks change }
    TField.kHoursInDay: Result := NewNumber(HoursInDay(Z));
    TField.kOffsetNanoseconds: Result := NewNumberFromInt(Z.Offset);
    TField.kOffset: Result := TextToString(FormatOffset(Z.Offset));
    { the clock in that zone }
    TField.kHour..TField.kNanosecond: Result := TimeField(Z.DateTime.Time, Field);
  else
    Result := DateField(Z.DateTime.Date, Z.Calendar, Field);
  end;
end;

{ Slots of the function: the kind and the number of the field or the method }
const
  kKindSlot = 0;
  kNumberSlot = 1;

{ throws if the receiver is of another type }
procedure CheckReceiver(const A: TArguments; Kind: TKind; const Name: ShortString);
var
  Buffer: ShortString;
begin
  if Is_(A.Receiver, Kind) then
    Exit;
  { the whole name of the method, for the message }
  Buffer := 'Temporal.' + kNames[Kind] + '.prototype.';
  Append(Buffer, Name);
  ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(@Buffer[1]), A.Receiver);
end;

{ all getters }
function GetField(const A: TArguments): TTagged;
var
  Kind: TKind;
  Field: TField;
  Name: ShortString;
  P: Pointer;
begin
  Kind := TKind(SmiValue(ClosureSlot(A.Callee, kKindSlot)^));
  Field := TField(SmiValue(ClosureSlot(A.Callee, kNumberSlot)^));
  if not Is_(A.Receiver, Kind) then
  begin
    { as V8 has them }
    if Field = TField.kYearOfWeek then
      Name := 'YearOfWeek'
    else if Field = TField.kTimeZoneId then
      Name := 'time_zone'
    else if (Field = TField.kEpochNanoseconds) and (Kind = TKind.kZonedDateTime) then
      Name := 'nanoseconds'
    else
      Name := kFieldNames[Field];
    CheckReceiver(A, Kind, Name);
  end;
  { the record behind the object }
  P := Data(A.Receiver);
  { each type has its own record }
  case Kind of
    TKind.kDuration: Result := DurationField(PDuration(P)^, Field);
    TKind.kInstant:
      if Field = TField.kEpochMilliseconds then
        Result := EpochMilliseconds(PInt128(P)^)
      else
        Result := BigIntFromNanoseconds(PInt128(P)^);
    TKind.kPlainTime: Result := TimeField(PIsoTime(P)^, Field);
    TKind.kPlainDateTime:
      { a time and a date are in it }
      if Field in [TField.kHour..TField.kNanosecond] then
        Result := TimeField(PPlainDateTime(P).Iso.Time, Field)
      else
        Result := DateField(PPlainDateTime(P).Iso.Date, PPlainDateTime(P).Calendar, Field);
    TKind.kZonedDateTime: Result := ZonedField(PZonedDateTime(P)^, Field);
  else
    { the types that are only a date }
    Result := DateField(PPlainDate(P).Iso, PPlainDate(P).Calendar, Field);
  end;
end;

{ --- methods. A.Receiver is what it should be --- }

function DurationTo(const D: TDuration): TTagged;
begin
  Result := TextToString(DurationToText(D, DefaultToStringOptions));
end;

{ what a method gets that takes an object or a string which is one of its options }
function OptionOrObject(V: TTagged; Name, Missing, NotObject: PAnsiChar): TTagged;
begin
  if V = UndefinedValue then
    FailType(Missing);
  if IsString(V) then
  begin
    { as if it had been written as an object }
    Result := NewObjectWithPrototype(NullValue);
    CreateDataProperty(Result, KeyOfName(InternalizeAscii(Name)), V, TShouldThrow.kThrowOnError);
    Exit;
  end;
  if not IsReceiver(V) then
    FailType(NotObject);
  Result := V;
end;

{ of all but durations }
function Round(const C: TCall; const A: TArguments): TTagged;
var
  RoundTo: TTagged;
  Options: TRoundingOptions;
begin
  { V8 has another message here }
  if (C.Kind = TKind.kInstant) and not IsReceiver(A[0]) and not IsString(A[0]) and (A[0] <> UndefinedValue) then
    ThrowTypeError(TMessageTemplate.kInvalidArgument);
  RoundTo := OptionOrObject(A[0], 'smallestUnit', kRoundToMissing, kRoundToMustBeObject);
  Options.LargestUnit := TUnit.kNone;
  Options.Increment := GetRoundingIncrement(RoundTo);
  Options.RoundingMode := GetRoundingMode(C, RoundTo, TRoundingMode.kHalfExpand);
  Options.SmallestUnit := GetUnit(C, RoundTo, 'smallestUnit', True);
  { these two have no day to go to }
  if C.Kind in [TKind.kInstant, TKind.kPlainTime] then
    CheckUnit(Options.SmallestUnit, TUnitGroup.kTime)
  else
    { to whole days is allowed for the others }
    CheckUnit(Options.SmallestUnit, TUnitGroup.kTime, TUnit.kDay);
  case C.Kind of
    TKind.kInstant: Result := NewInstant(InstantRound(PInt128(Data(A.Receiver))^, Options));
    TKind.kPlainTime: Result := NewTime(PlainTimeRound(PIsoTime(Data(A.Receiver))^, Options));
    TKind.kPlainDateTime: Result := NewDateTime(PlainDateTimeRound(PPlainDateTime(Data(A.Receiver))^, Options));
  else
    Result := NewZoned(ZonedDateTimeRound(PZonedDateTime(Data(A.Receiver))^, Options));
  end;
end;

{ it needs more options than the others, and is relative to something }
function RoundDuration(const C: TCall; const A: TArguments): TTagged;
var
  RoundTo: TTagged;
  Options: TRoundingOptions;
  RelativeTo: TRelativeTo;
begin
  RoundTo := OptionOrObject(A[0], 'smallestUnit', kRoundToMissing, kRoundToMustBeObject);
  { all options in the order of their names }
  Options.LargestUnit := GetUnit(C, RoundTo, 'largestUnit');
  RelativeTo := GetRelativeTo(RoundTo);
  Options.Increment := GetRoundingIncrement(RoundTo);
  Options.RoundingMode := GetRoundingMode(C, RoundTo, TRoundingMode.kHalfExpand);
  Options.SmallestUnit := GetUnit(C, RoundTo, 'smallestUnit');
  { only now, as no getter may be left out }
  CheckUnit(Options.SmallestUnit, TUnitGroup.kDateTime);
  Result := NewDuration(DurationRound(PDuration(Data(A.Receiver))^, Options, RelativeTo));
end;

{ duration.total(options): the whole duration as a number of one unit }
function Total(const C: TCall; const A: TArguments): TTagged;
var
  TotalOf: TTagged;
  RelativeTo: TRelativeTo;
  Unit_: TUnit;
begin
  TotalOf := OptionOrObject(A[0], 'unit', 'Must specify a totalOf parameter', 'totalOf must be an object.');
  RelativeTo := GetRelativeTo(TotalOf);
  Unit_ := GetUnit(C, TotalOf, 'unit', True);
  CheckUnit(Unit_, TUnitGroup.kDateTime);
  Result := NewNumber(DurationTotal(PDuration(Data(A.Receiver))^, Unit_, RelativeTo));
end;

{ what is not given stays as it is }
function WithDuration(const A: TArguments): TTagged;
var
  P: TDurationParts;
begin
  { the old values }
  with PDuration(Data(A.Receiver))^ do
  begin
    P.Large[0] := Years;
    P.Large[1] := Months;
    P.Large[2] := Weeks;
    P.Large[3] := Days;
    P.Large[4] := Hours;
    P.Large[5] := Minutes;
    P.Large[6] := Seconds;
    P.Large[7] := Milliseconds;
    P.Small[8] := Microseconds.ToDouble;
    P.Small[9] := Nanoseconds.ToDouble;
  end;
  Result := NewDuration(ReadDuration(A[0], P));
end;

{ of all but durations and instants }
function With_(const C: TCall; const A: TArguments): TTagged;
var
  F: TFields;
  D: TCalendarFields;
  Overflow: TOverflow;
  Groups: TFieldGroups;
  Disambiguation: TDisambiguation;
  Offset: TOffsetDisambiguation;
  Calendar: TCalendarKind;
  P: Pointer;
begin
  { an object of Temporal is not allowed here }
  CheckIsPartial(A[0]);
  P := Data(A.Receiver);
  { a time has no calendar }
  if C.Kind = TKind.kPlainTime then
  begin
    ReadTimeFields(F.Time, A[0], True);
    Overflow := GetOverflow(C, A[1]);
    Exit(NewTime(PlainTimeWith(PIsoTime(P)^, F.Time.Regulate(Overflow), Overflow)));
  end;
  { only fields that it has itself are read }
  Groups := kDateGroups;
  case C.Kind of
    TKind.kPlainYearMonth: Groups := [TFieldGroup.kYear, TFieldGroup.kMonth];
    TKind.kPlainDateTime: Groups := Groups + [TFieldGroup.kTime];
    TKind.kZonedDateTime: Groups := Groups + [TFieldGroup.kTime, TFieldGroup.kOffset];
  end;
  ExtractCalendar(A.Receiver, Calendar);
  PrepareFields(F, Calendar, A[0], Groups, TRequiredFields.kPartial);
  if C.Kind = TKind.kZonedDateTime then
  begin
    { the order of these can be seen by getters }
    Disambiguation := GetDisambiguation(C, A[1]);
    Offset := GetOffsetOption(C, A[1], TOffsetDisambiguation.kPrefer);
  end;
  { only after all fields are read }
  Overflow := GetOverflow(C, A[1]);
  D := F.RegulateDate(Overflow);
  case C.Kind of
    { each type puts the new fields together with its old ones }
    TKind.kPlainDate: Result := NewDate(C.Kind, PlainDateWith(PPlainDate(P)^, D, Overflow));
    TKind.kPlainMonthDay: Result := NewDate(C.Kind, PlainMonthDayWith(PPlainDate(P)^, D, Overflow));
    TKind.kPlainYearMonth: Result := NewDate(C.Kind, PlainYearMonthWith(PPlainDate(P)^, D, Overflow));
    TKind.kPlainDateTime:
      Result := NewDateTime(PlainDateTimeWith(PPlainDateTime(P)^, D, F.Time.Regulate(Overflow), Overflow));
  else
    Result := NewZoned(ZonedDateTimeWith(PZonedDateTime(P)^, D, F.Time.Regulate(Overflow), F.HasOffset, F.Offset,
      Overflow, Disambiguation, Offset));
  end;
end;

{ and subtract }
function Add(const C: TCall; const A: TArguments): TTagged;
var
  D: TDuration;
  Overflow: TOverflow;
  P: Pointer;
begin
  P := Data(A.Receiver);
  D := ToDuration(A[0]);
  { two durations: no calendar is needed }
  if C.Kind = TKind.kDuration then
    if C.Method = TMethod.kSubtract then
      Exit(NewDuration(PDuration(P).Subtract(D)))
    else
      Exit(NewDuration(PDuration(P).Add(D)));
  { adds the opposite }
  if C.Method = TMethod.kSubtract then
    D := D.Negated;
  if C.Kind = TKind.kInstant then
    Exit(NewInstant(InstantAdd(PInt128(P)^, D)));
  { a time goes round at midnight, so nothing can overflow }
  if C.Kind = TKind.kPlainTime then
    Exit(NewTime(PlainTimeAdd(PIsoTime(P)^, D)));
  Overflow := GetOverflow(C, A[1]);
  case C.Kind of
    TKind.kPlainDate: Result := NewDate(C.Kind, PlainDateAdd(PPlainDate(P)^, D, Overflow));
    TKind.kPlainYearMonth: Result := NewDate(C.Kind, PlainYearMonthAdd(PPlainDate(P)^, D, Overflow));
    TKind.kPlainDateTime: Result := NewDateTime(PlainDateTimeAdd(PPlainDateTime(P)^, D, Overflow));
  else
    Result := NewZoned(ZonedDateTimeAdd(PZonedDateTime(P)^, D, Overflow));
  end;
end;

{ until and since }
function Difference(const C: TCall; const A: TArguments): TTagged;
var
  Operation: TDifferenceOperation;
  P: Pointer;
  Instant: TInt128;
  Time: TIsoTime;
  Date: TPlainDate;
  DateTime: TPlainDateTime;
  Zoned: TZonedDateTime;

  { it would not be clear in which one to count }
  procedure Check(One, Two: TCalendarKind);
  begin
    if One <> Two then
      ThrowRangeError(TMessageTemplate.kMismatchedCalendars);
  end;

begin
  { until and since are the same with another sign }
  Operation := TDifferenceOperation.kUntil;
  if C.Method = TMethod.kSince then
    Operation := TDifferenceOperation.kSince;
  P := Data(A.Receiver);
  case C.Kind of
    TKind.kInstant:
    begin
      { the other one is read before the options are }
      Instant := ToInstant(A[0]);
      Result := NewDuration(InstantDifference(Operation, PInt128(P)^, Instant, GetDifferenceSettings(C, A[1])));
    end;
    TKind.kPlainTime:
    begin
      { kNoArgument, as there are no options for reading it }
      Time := ToTime(C, A[0], kNoArgument);
      Result := NewDuration(PlainTimeDifference(Operation, PIsoTime(P)^, Time, GetDifferenceSettings(C, A[1])));
    end;
    TKind.kPlainDate:
    begin
      Date := ToDate(C, A[0], kNoArgument);
      { before the options are read }
      Check(PPlainDate(P).Calendar, Date.Calendar);
      Result := NewDuration(PlainDateDifference(Operation, PPlainDate(P)^, Date, GetDifferenceSettings(C, A[1])));
    end;
    TKind.kPlainYearMonth:
    begin
      Date := ToYearMonth(C, C.Kind, A[0], kNoArgument);
      Check(PPlainDate(P).Calendar, Date.Calendar);
      { months have their own rule for the day }
      Result := NewDuration(PlainYearMonthDifference(Operation, PPlainDate(P)^, Date, GetDifferenceSettings(C,
        A[1])));
    end;
    TKind.kPlainDateTime:
    begin
      { with a date and a time }
      DateTime := ToDateTime(C, A[0], kNoArgument);
      Check(PPlainDateTime(P).Calendar, DateTime.Calendar);
      Result := NewDuration(PlainDateTimeDifference(Operation, PPlainDateTime(P)^, DateTime, GetDifferenceSettings(C,
        A[1])));
    end;
  else
    { zones may differ, but only if no days are asked for }
    Zoned := ToZoned(C, A[0], kNoArgument);
    Check(PZonedDateTime(P).Calendar, Zoned.Calendar);
    Result := NewDuration(ZonedDateTimeDifference(Operation, PZonedDateTime(P)^, Zoned, GetDifferenceSettings(C,
      A[1])));
  end;
end;

{ with calendars both the date and the calendar have to be the same }
function Equals(const C: TCall; const A: TArguments): TTagged;
var
  P: Pointer;
  IsSame: Boolean;
  Date: TPlainDate;
  DateTime: TPlainDateTime;
begin
  P := Data(A.Receiver);
  case C.Kind of
    TKind.kInstant: IsSame := ToInstant(A[0]) = PInt128(P)^;
    { as numbers, which is the shortest way }
    TKind.kPlainTime: IsSame := ToTime(C, A[0], kNoArgument).ToNanoseconds = PIsoTime(P).ToNanoseconds;
    TKind.kPlainDateTime:
    begin
      DateTime := ToDateTime(C, A[0], kNoArgument);
      { the calendar counts too }
      IsSame := (DateTime.Iso.Compare(PPlainDateTime(P).Iso) = 0) and
        (DateTime.Calendar = PPlainDateTime(P).Calendar);
    end;
    TKind.kZonedDateTime: IsSame := ZonedDateTimeEquals(PZonedDateTime(P)^, ToZoned(C, A[0], kNoArgument));
  { dates, months, and days of months }
  else
    if C.Kind = TKind.kPlainDate then
      Date := ToDate(C, A[0], kNoArgument)
    else
      Date := ToYearMonth(C, C.Kind, A[0], kNoArgument);
    IsSame := (Date.Iso.Compare(PPlainDate(P).Iso) = 0) and (Date.Calendar = PPlainDate(P).Calendar);
  end;
  Result := ToBoolean_(IsSame);
end;

{ the same date in another calendar }
function WithCalendar(const C: TCall; const A: TArguments): TTagged;
var
  Calendar: TCalendarKind;
  P: Pointer;
  Zoned: TZonedDateTime;
begin
  Calendar := ToCalendar(A[0]);
  P := Data(A.Receiver);
  case C.Kind of
    { the day itself does not change, only how it is told }
    TKind.kPlainDate: Result := NewDate(C.Kind, PlainDate(PPlainDate(P).Iso, Calendar));
    TKind.kPlainDateTime: Result := NewDateTime(PlainDateTime(PPlainDateTime(P).Iso, Calendar));
  else
    Zoned := PZonedDateTime(P)^;
    Zoned.Calendar := Calendar;
    Result := NewZoned(Zoned);
  end;
end;

{ midnight for undefined }
function ToTimeOrMidnight(const C: TCall; V: TTagged): TIsoTime;
begin
  if V = UndefinedValue then
    Result := kMidnight
  else
    Result := ToTime(C, V, kNoArgument);
end;

{ the same date with another time }
function WithPlainTime(const C: TCall; const A: TArguments): TTagged;
var
  P: Pointer;
  Time: TIsoTime;
begin
  P := Data(A.Receiver);
  Time := ToTimeOrMidnight(C, A[0]);
  { without a zone nothing can go wrong }
  if C.Kind = TKind.kPlainDateTime then
    Result := NewDateTime(PlainDateTime(TIsoDateTime.Create(PPlainDateTime(P).Iso.Date, Time),
      PPlainDateTime(P).Calendar))
  else
    { without a time it is the beginning of the day, which is not midnight everywhere }
    Result := NewZoned(ZonedDateTimeWithTime(PZonedDateTime(P)^, A[0] <> UndefinedValue, Time));
end;

function DateToZoned(const C: TCall; const A: TArguments): TTagged;
var
  Zone: TTimeZone;
  ZoneLike, TimeLike: TTagged;
  Time: TIsoTime;
begin
  TimeLike := UndefinedValue;
  { a zone, or an object with a zone and a time }
  if IsReceiver(A[0]) then
  begin
    { an object with timeZone, or an object that is a zone }
    ZoneLike := GetOption(A[0], 'timeZone');
    if ZoneLike = UndefinedValue then
      Zone := ToTimeZone(A[0])
    else
    begin
      Zone := ToTimeZone(ZoneLike);
      { this may be undefined }
      TimeLike := GetOption(A[0], 'plainTime');
    end;
  end
  else
    Zone := ToTimeZone(A[0]);
  Time := ToTimeOrMidnight(C, TimeLike);
  { without a time it is the first moment of that day }
  Result := NewZoned(PlainDateToZoned(PPlainDate(Data(A.Receiver))^, Zone, TimeLike <> UndefinedValue, Time));
end;

{ of a PlainMonthDay or a PlainYearMonth }
function MonthToDate(const C: TCall; const A: TArguments): TTagged;
var
  F: TFields;
  Calendar: TCalendarKind;
  P: PPlainDate;
  D: TCalendarFields;
begin
  { what is missing has to be given: the year here, and the day for a month of a year }
  if not IsReceiver(A[0]) then
    FailType('year argument must be an object.');
  P := Data(A.Receiver);
  Calendar := P.Calendar;
  { a day of a month: the year is missing }
  if C.Kind = TKind.kPlainMonthDay then
    PrepareFields(F, Calendar, A[0], [TFieldGroup.kYear], TRequiredFields.kNone)
  else
    { a month: the day is missing }
    PrepareFields(F, Calendar, A[0], [TFieldGroup.kDay], TRequiredFields.kNone);
  D := F.RegulateDate(TOverflow.kConstrain);
  if C.Kind = TKind.kPlainMonthDay then
    Result := NewDate(TKind.kPlainDate, PlainMonthDayToDate(P^, D))
  else
    Result := NewDate(TKind.kPlainDate, PlainYearMonthToDate(P^, D));
end;

{ toString, toJSON and toLocaleString }
function ToText(const C: TCall; const A: TArguments): TTagged;
var
  Options, ZoneLike: TTagged;
  T: TToStringOptions;
  ShowCalendar: TDisplayCalendar;
  ShowOffset: TDisplayOffset;
  ShowZone: TDisplayTimeZone;
  Zone: TTimeZone;
  P: Pointer;
  S: ShortString;
begin
  P := Data(A.Receiver);
  { what holds without options, as in toJSON }
  T := DefaultToStringOptions;
  ShowCalendar := TDisplayCalendar.kAuto;
  ShowOffset := TDisplayOffset.kAuto;
  ShowZone := TDisplayTimeZone.kAuto;
  { used only if one was asked for }
  Zone := TTimeZone.Utc;
  ZoneLike := UndefinedValue;
  { toJSON and toLocaleString read no options }
  if C.Method = TMethod.kToString then
  begin
    { in the order of their names }
    Options := GetOptionsObject(A[0]);
    { only types with a calendar have this option }
    if C.Kind in kWithCalendars then
      ShowCalendar := GetShowCalendar(C, Options);
    { these have no time, so no digits either }
    if not (C.Kind in [TKind.kPlainDate, TKind.kPlainMonthDay, TKind.kPlainYearMonth]) then
    begin
      T.Precision := GetFractionalSecondDigits(Options);
      if C.Kind = TKind.kZonedDateTime then
        ShowOffset := TDisplayOffset(StringOption(C, Options, 'offset', ['auto', 'never'], 0));
      { the text is cut and not rounded, unless somebody wants it }
      T.RoundingMode := GetRoundingMode(C, Options, TRoundingMode.kTrunc);
      T.SmallestUnit := GetUnit(C, Options, 'smallestUnit');
      if C.Kind = TKind.kZonedDateTime then
        { the zone in brackets }
        ShowZone := TDisplayTimeZone(StringOption(C, Options, 'timeZoneName', ['auto', 'never', 'critical'], 0))
      else if C.Kind = TKind.kInstant then
        { only an instant has no zone of its own }
        ZoneLike := GetOption(Options, 'timeZone');
      CheckUnit(T.SmallestUnit, TUnitGroup.kTime);
      if T.SmallestUnit = TUnit.kHour then
        if C.Kind = TKind.kZonedDateTime then
          FailRange('smallestUnit cannot be Hour.')
        else if C.Kind = TKind.kInstant then
          ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, AsciiString('smallestUnit'));
      if ZoneLike <> UndefinedValue then
        Zone := ToTimeZone(ZoneLike);
    end;
  end;
  { all text comes from temporal_rs }
  case C.Kind of
    TKind.kDuration: S := DurationToText(PDuration(P)^, T);
    TKind.kInstant: S := InstantToText(PInt128(P)^, ZoneLike <> UndefinedValue, Zone, T);
    TKind.kPlainDate: S := PlainDateToText(PPlainDate(P)^, ShowCalendar);
    TKind.kPlainDateTime: S := PlainDateTimeToText(PPlainDateTime(P)^, T, ShowCalendar);
    TKind.kPlainMonthDay: S := FormatMonthDay(PPlainDate(P).Iso, PPlainDate(P).Calendar, ShowCalendar);
    TKind.kPlainTime: S := PlainTimeToText(PIsoTime(P)^, T);
    TKind.kPlainYearMonth: S := FormatYearMonth(PPlainDate(P).Iso, PPlainDate(P).Calendar, ShowCalendar);
  else
    S := ZonedDateTimeToText(PZonedDateTime(P)^, T, ShowOffset, ShowZone, ShowCalendar);
  end;
  Result := TextToString(S);
end;

{ --- for Intl.DateTimeFormat --- }

{ the name of a calendar in ICU's data }
function NameInData(Calendar: TCalendarKind): ShortString;
begin
  case Calendar of
    TCalendarKind.kGregorian: Result := 'gregorian';
    TCalendarKind.kEthiopianAmeteAlem: Result := 'ethiopic-amete-alem';
  else
    Result := kCalendarNames[Calendar];
  end;
end;

{ milliseconds since 1970 of a date and a time, as if they were UTC }
function UtcMilliseconds(const Date: TIsoDate; const Time: TIsoTime): Double;
begin
  Result := TIsoDateTime.Unchecked(Date, Time).ToNanoseconds.DivEuclid(1000000).ToInt64;
end;

{ The hook of v8.js_date_time_format. A date without a time is taken at noon,
  and a time without a date on the first day of 1970. }
function ReadTemporal(V: TTagged; out R: TDateRecord; out Calendar: ShortString; out CanBeWritten: Boolean): Boolean;
const
  kPatterns: array[TKind] of TPatternKind = (TPatternKind.kDate, TPatternKind.kInstant, TPatternKind.kPlainDate,
    TPatternKind.kPlainDateTime, TPatternKind.kPlainMonthDay, TPatternKind.kPlainTime, TPatternKind.kPlainYearMonth,
    TPatternKind.kInstant);
var
  Kind: TKind;
  P: Pointer;
begin
  Calendar := '';
  Result := KindOf(V, Kind);
  if not Result then
    Exit;
  R.Kind := kPatterns[Kind];
  R.IsPlain := Kind <> TKind.kInstant;
  R.Time := 0;
  { a ZonedDateTime has a zone of its own, which the format may not know }
  CanBeWritten := not (Kind in [TKind.kDuration, TKind.kZonedDateTime]);
  P := Data(V);
  case Kind of
    TKind.kInstant: R.Time := PInt128(P).DivEuclid(1000000).ToInt64;
    TKind.kPlainTime: R.Time := UtcMilliseconds(TIsoDate.Create(1970, 1, 1), PIsoTime(P)^);
    TKind.kPlainDate, TKind.kPlainMonthDay, TKind.kPlainYearMonth:
      begin
        R.Time := UtcMilliseconds(PPlainDate(P).Iso, kNoon);
        Calendar := NameInData(PPlainDate(P).Calendar);
      end;
    TKind.kPlainDateTime:
      begin
        R.Time := UtcMilliseconds(PPlainDateTime(P).Iso.Date, PPlainDateTime(P).Iso.Time);
        Calendar := NameInData(PPlainDateTime(P).Calendar);
      end;
  end;
end;

{ the hook of v8.js_duration_format }
procedure ReadDurationRecord(V: TTagged; out R: TDurationRecord);
var
  D: TDuration;
begin
  D := ToDuration(V);
  R[TDurationUnit.kYears] := D.Years;
  R[TDurationUnit.kMonths] := D.Months;
  R[TDurationUnit.kWeeks] := D.Weeks;
  R[TDurationUnit.kDays] := D.Days;
  R[TDurationUnit.kHours] := D.Hours;
  R[TDurationUnit.kMinutes] := D.Minutes;
  R[TDurationUnit.kSeconds] := D.Seconds;
  R[TDurationUnit.kMilliseconds] := D.Milliseconds;
  R[TDurationUnit.kMicroseconds] := D.Microseconds.ToDouble;
  R[TDurationUnit.kNanoseconds] := D.Nanoseconds.ToDouble;
end;

{ toLocaleString(locales, options) }
function ToLocaleText(const C: TCall; const A: TArguments): TTagged;
const
  { what a type has of a date and a time }
  kPartsOf: array[TKind] of TDateParts = (TDateParts.kAny, TDateParts.kAny, TDateParts.kDate, TDateParts.kAny,
    TDateParts.kDate, TDateParts.kTime, TDateParts.kDate, TDateParts.kAny);
var
  Z: PZonedDateTime;
  Service: ShortString;
begin
  if C.Kind = TKind.kDuration then
    Exit(DurationToLocaleText(A.Receiver, A[0], A[1]));
  Service := 'Temporal.' + kNames[C.Kind] + '.prototype.toLocaleString'#0;
  if C.Kind <> TKind.kZonedDateTime then
    Exit(TemporalToLocaleText(A.Receiver, A[0], A[1], kPartsOf[C.Kind], kPartsOf[C.Kind], @Service[1]));
  Z := Data(A.Receiver);
  Result := ZonedToLocaleText(Z.Ns.DivEuclid(1000000).ToInt64, TextToString(Z.Zone.Identifier),
    NameInData(Z.Calendar), A[0], A[1], @Service[1]);
end;

{ with < and > dates would be compared as text, so it is better to throw }
procedure DoNotUse(Kind: TKind);
var
  Method, Instead: ShortString;
begin
  Method := 'Temporal.' + kNames[Kind];
  Append(Method, '.prototype.valueOf');
  Instead := 'use Temporal.' + kNames[Kind];
  Append(Instead, '.prototype.compare for comparison.');
  ThrowTypeError(TMessageTemplate.kDoNotUse, AsciiString(@Method[1]), AsciiString(@Instead[1]));
end;

{ when the clocks change next, or did last }
function Transition(const C: TCall; const A: TArguments): TTagged;
var
  Options: TTagged;
  Found: TZonedDateTime;
  IsNext: Boolean;
begin
  Options := OptionOrObject(A[0], 'direction', 'Must specify a direction parameter.',
    'directionParam must be object or string.');
  { it must be given }
  IsNext := StringOption(C, Options, 'direction', ['next', 'previous'], kRequired) = 0;
  if ZonedDateTimeTransition(PZonedDateTime(Data(A.Receiver))^, IsNext, Found) then
    Result := NewZoned(Found)
  else
    { many zones have no change any more }
    Result := NullValue;
end;

{ all methods }
function CallMethod(const A: TArguments): TTagged;
var
  C: TCall;
  P: Pointer;
  Iso: TIsoDateTime;
  Calendar: TCalendarKind;
  Zone: TTimeZone;
begin
  { which method it is stands in the function object }
  C.Kind := TKind(SmiValue(ClosureSlot(A.Callee, kKindSlot)^));
  C.Method := TMethod(SmiValue(ClosureSlot(A.Callee, kNumberSlot)^));
  { valueOf always throws, so that < and > cannot be used by mistake }
  if C.Method = TMethod.kValueOf then
    DoNotUse(C.Kind);
  { throws for a wrong receiver }
  CheckReceiver(A, C.Kind, kMethodNames[C.Method]);
  P := Data(A.Receiver);
  case C.Method of
    { those that need more have functions of their own }
    TMethod.kWith:
      { durations have rules of their own }
      if C.Kind = TKind.kDuration then
        Exit(WithDuration(A))
      else
        Exit(With_(C, A));
    TMethod.kWithCalendar: Exit(WithCalendar(C, A));
    TMethod.kWithPlainTime: Exit(WithPlainTime(C, A));
    { the others are short enough to be done right here }
    TMethod.kNegated: Exit(NewDuration(PDuration(P).Negated));
    TMethod.kAbs: Exit(NewDuration(PDuration(P).Abs));
    TMethod.kAdd, TMethod.kSubtract: Exit(Add(C, A));
    TMethod.kUntil, TMethod.kSince: Exit(Difference(C, A));
    TMethod.kRound:
      if C.Kind = TKind.kDuration then
        Exit(RoundDuration(C, A))
      else
        Exit(Round(C, A));
    TMethod.kTotal: Exit(Total(C, A));
    TMethod.kEquals: Exit(Equals(C, A));
    TMethod.kToLocaleString: Exit(ToLocaleText(C, A));
    TMethod.kToString, TMethod.kToJSON: Exit(ToText(C, A));
    TMethod.kGetTimeZoneTransition: Exit(Transition(C, A));
    { the first moment, which is not midnight everywhere }
    TMethod.kStartOfDay: Exit(NewZoned(ZonedDateTimeWithTime(PZonedDateTime(P)^, False, kMidnight)));
    { the zone is lost, but the moment stays }
    TMethod.kToInstant: Exit(NewInstant(PZonedDateTime(P).Ns));
    TMethod.kToZonedDateTimeISO:
    begin
      Zone := ToTimeZone(A[0]);
      Exit(NewZoned(ZonedDateTime(PInt128(P)^, Zone, TCalendarKind.kIso)));
    end;
    TMethod.kWithTimeZone:
    begin
      { the same moment on other clocks }
      Zone := ToTimeZone(A[0]);
      Exit(NewZoned(ZonedDateTime(PZonedDateTime(P).Ns, Zone, PZonedDateTime(P).Calendar)));
    end;
    TMethod.kToPlainYearMonth: Exit(NewDate(TKind.kPlainYearMonth, PlainDateToYearMonth(PPlainDate(P)^)));
    TMethod.kToPlainMonthDay: Exit(NewDate(TKind.kPlainMonthDay, PlainDateToMonthDay(PPlainDate(P)^)));
    TMethod.kToZonedDateTime:
    begin
      { a date needs a time for that }
      if C.Kind = TKind.kPlainDate then
        Exit(DateToZoned(C, A));
      Zone := ToTimeZone(A[0]);
      Exit(NewZoned(PlainDateTimeToZoned(PPlainDateTime(P)^, Zone, GetDisambiguation(C, A[1]))));
    end;
  end;
  { here the missing year or day is an argument }
  if (C.Method = TMethod.kToPlainDate) and (C.Kind in [TKind.kPlainMonthDay, TKind.kPlainYearMonth]) then
    Exit(MonthToDate(C, A));
  { what is left takes the date or the time }
  ExtractCalendar(A.Receiver, Calendar);
  case C.Kind of
    TKind.kPlainDate:
      { a date gets its time from the argument }
      Iso := TIsoDateTime.Create(PPlainDate(P).Iso, ToTimeOrMidnight(C, A[0]));
    TKind.kPlainDateTime: Iso := PPlainDateTime(P).Iso;
  else
    Iso := PZonedDateTime(P).DateTime;
  end;
  case C.Method of
    { and now the part that is wanted }
    TMethod.kToPlainDate: Result := NewDate(TKind.kPlainDate, PlainDate(Iso.Date, Calendar));
    TMethod.kToPlainTime: Result := NewTime(Iso.Time);
  else
    Result := NewDateTime(PlainDateTime(Iso, Calendar));
  end;
end;

{ --- functions of the constructors and of Temporal.Now --- }

{ from: a new object from a text or an object, for each type }
function From(const C: TCall; const A: TArguments): TTagged;
begin
  case C.Kind of
    TKind.kDuration: Result := NewDuration(ToDuration(A[0]));
    TKind.kInstant: Result := NewInstant(ToInstant(A[0]));
    TKind.kPlainDate: Result := NewDate(C.Kind, ToDate(C, A[0], A[1]));
    TKind.kPlainDateTime: Result := NewDateTime(ToDateTime(C, A[0], A[1]));
    TKind.kPlainTime: Result := NewTime(ToTime(C, A[0], A[1]));
    TKind.kZonedDateTime: Result := NewZoned(ToZoned(C, A[0], A[1]));
  else
    Result := NewDate(C.Kind, ToYearMonth(C, C.Kind, A[0], A[1]));
  end;
end;

{ compare: -1, 0 or 1, which can be given to sort }
function Compare(const C: TCall; const A: TArguments): TTagged;
var
  One, Two: TInt128;
  I: LongInt;
  Values: array[0..1] of TInt128;
  Durations: array[0..1] of TDuration;
begin
  if C.Kind = TKind.kDuration then
  begin
    { durations may need a date to begin with }
    Durations[0] := ToDuration(A[0]);
    Durations[1] := ToDuration(A[1]);
    Exit(Smi(DurationCompare(Durations[0], Durations[1], GetRelativeTo(A[2]))));
  end;
  { the first one completely before the second one, as this can be seen }
  for I := 0 to 1 do
    case C.Kind of
      TKind.kInstant: Values[I] := ToInstant(A[I]);
      TKind.kPlainDate: Values[I] := ToDate(C, A[I], kNoArgument).Iso.ToNanoseconds;
      TKind.kPlainDateTime: Values[I] := ToDateTime(C, A[I], kNoArgument).Iso.ToNanoseconds;
      TKind.kPlainTime: Values[I] := ToTime(C, A[I], kNoArgument).ToNanoseconds;
      TKind.kZonedDateTime: Values[I] := ToZoned(C, A[I], kNoArgument).Ns;
    else
      { by the date that they keep }
      Values[I] := ToYearMonth(C, C.Kind, A[I], kNoArgument).Iso.ToNanoseconds;
    end;
  One := Values[0];
  Two := Values[1];
  Result := Smi(CompareInt128(One, Two));
end;

{ of Temporal.Now }
function Now(Kind: TKind; ZoneLike: TTagged): TTagged;
var
  Zone: TTimeZone;
  Zoned: TZonedDateTime;
  Iso: TIsoDateTime;
begin
  { the zone of the computer }
  if ZoneLike = UndefinedValue then
    Zone := SystemTimeZone
  else
    Zone := ToTimeZone(ZoneLike);
  Zoned := ZonedDateTime(SystemNanoseconds, Zone, TCalendarKind.kIso);
  Iso := Zoned.DateTime;
  { the part of it that was asked for }
  case Kind of
    TKind.kZonedDateTime: Result := NewZoned(Zoned);
    TKind.kPlainDate: Result := NewDate(Kind, PlainDate(Iso.Date, TCalendarKind.kIso));
    TKind.kPlainTime: Result := NewTime(Iso.Time);
  else
    Result := NewDateTime(PlainDateTime(Iso, TCalendarKind.kIso));
  end;
end;

{ throws if it is too far away }
function InstantFromNanoseconds(const Ns: TInt128): TTagged;
begin
  CheckInstant(Ns);
  Result := NewInstant(Ns);
end;

{ all functions that are not methods }
function CallStatic(const A: TArguments): TTagged;
var
  C: TCall;
  X: Double;
begin
  C.Kind := TKind(SmiValue(ClosureSlot(A.Callee, kKindSlot)^));
  C.Method := TMethod(SmiValue(ClosureSlot(A.Callee, kNumberSlot)^));
  case C.Method of
    TMethod.kFrom: Result := From(C, A);
    TMethod.kFromEpochMilliseconds:
    begin
      { a fraction of a millisecond is an error }
      X := ToIntegerIfIntegral(A[0]);
      if not FitsInt64(X) then
        FailRange(kFiniteInteger);
      { milliseconds as nanoseconds }
      Result := InstantFromNanoseconds(TInt128(Trunc(X)) * TInt128(1000000));
    end;
    TMethod.kFromEpochNanoseconds: Result := InstantFromNanoseconds(NanosecondsFromBigInt(ToBigInt(A[0])));
    { for all types }
    TMethod.kCompare: Result := Compare(C, A);
    { Temporal.Now has no kind of its own }
    TMethod.kNowInstant: Result := NewInstant(SystemNanoseconds);
    TMethod.kNowTimeZoneId: Result := TextToString(SystemTimeZone.Identifier);
  else
    Result := Now(C.Kind, A[0]);
  end;
end;

{ of Date }
function DateToTemporalInstant(const A: TArguments): TTagged;
var
  Time: Double;
begin
  if not HasType(A.Receiver, TInstanceType.JS_DATE) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('Date.prototype.toTemporalInstant'),
      A.Receiver);
  { milliseconds }
  Time := NumberValue(PJSPrimitiveWrapper(At(A.Receiver)).Value);
  { a date that is none }
  if IsNan(Time) then
    ThrowRangeError(TMessageTemplate.kBigIntFromNumber, NaNValue);
  Result := NewInstant(TInt128(Trunc(Time)) * TInt128(1000000));
end;

{ --- constructors --- }

{ without new they throw }
procedure CheckNew(const A: TArguments; Name: PAnsiChar);
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kMethodInvokedOnWrongType, AsciiString(Name));
end;

{ new Temporal.Duration(years, months, ...) }
function DurationConstructor(const A: TArguments): TTagged;
var
  P: TDurationParts;
  I: LongInt;
  D: TDuration;
begin
  CheckNew(A, 'Temporal.Duration');
  { all fields are 0 at first }
  FillChar(P, SizeOf(P), 0);
  { all may be left out }
  for I := 0 to 9 do
    if A[I] <> UndefinedValue then
      if I < 8 then
        P.Large[I] := ToInt64IfIntegral(A[I])
      else
        P.Small[I] := ToIntegerIfIntegral(A[I]);
  { throws if signs are mixed or it is too long }
  D := DurationFromParts(P);
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), D, SizeOf(D));
end;

{ new Temporal.Instant(epochNanoseconds) }
function InstantConstructor(const A: TArguments): TTagged;
var
  Ns: TInt128;
begin
  CheckNew(A, 'Temporal.Instant');
  { only a BigInt will do }
  Ns := NanosecondsFromBigInt(ToBigInt(A[0]));
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), Ns, SizeOf(Ns));
end;

{ new Temporal.PlainDate(year, month, day, calendar) }
function DateConstructor(const A: TArguments): TTagged;
var
  Year, Month, Day: Double;
  D: TPlainDate;
begin
  CheckNew(A, 'Temporal.PlainDate');
  { numbers are read before anything is checked }
  Year := ToIntegerWithTruncation(A[0]);
  Month := ToIntegerWithTruncation(A[1]);
  Day := ToIntegerWithTruncation(A[2]);
  D.Calendar := CalendarArgument(A[3]);
  D.Iso := MakeIsoDate(Year, Month, Day);
  { it must exist: nothing is moved to the nearest day here }
  D.Iso := TIsoDate.CreateWithOverflow(D.Iso.Year, D.Iso.Month, D.Iso.Day, TOverflow.kReject);
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), D, SizeOf(D));
end;

{ of the six arguments from First on }
procedure ReadTimeArguments(const A: TArguments; First: LongInt; out Parts: array of Double);
var
  I: LongInt;
begin
  { those that are missing are 0 }
  for I := 0 to 5 do
    Parts[I] := ToIntegerOr(A[First + I], 0);
end;

{ throws if a part is out of range }
function MakeTime(const Parts: array of Double): TIsoTime;
begin
  if not IsValidTime(Parts) then
    FailRange('Invalid time');
  Result := TIsoTime.Unchecked(Trunc(Parts[0]), Trunc(Parts[1]), Trunc(Parts[2]), Trunc(Parts[3]), Trunc(Parts[4]),
    Trunc(Parts[5]));
end;

{ new Temporal.PlainDateTime(year, month, day, hour, ...) }
function DateTimeConstructor(const A: TArguments): TTagged;
var
  Year, Month, Day: Double;
  Parts: array[0..5] of Double;
  D: TPlainDateTime;
  Date: TIsoDate;
begin
  CheckNew(A, 'Temporal.PlainDateTime');
  Year := ToIntegerWithTruncation(A[0]);
  Month := ToIntegerWithTruncation(A[1]);
  Day := ToIntegerWithTruncation(A[2]);
  { the time may be left out }
  ReadTimeArguments(A, 3, Parts);
  D.Calendar := CalendarArgument(A[9]);
  Date := MakeIsoDate(Year, Month, Day);
  D.Iso := TIsoDateTime.Create(Date, MakeTime(Parts));
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), D, SizeOf(D));
end;

{ new Temporal.PlainMonthDay(month, day, calendar, year) }
function MonthDayConstructor(const A: TArguments): TTagged;
var
  Month, Day, Year: Double;
  D: TPlainDate;
begin
  { that is V8's message }
  CheckNew(A, 'Temporal.PlainYearMonth');
  Month := ToIntegerWithTruncation(A[0]);
  Day := ToIntegerWithTruncation(A[1]);
  D.Calendar := CalendarArgument(A[2]);
  { 1972 has a 29 February, and is what the standard takes }
  Year := ToIntegerOr(A[3], 1972);
  D.Iso := MakeIsoDate(Year, Month, Day);
  D := PlainMonthDay(D.Iso.Month, D.Iso.Day, D.Calendar, D.Iso.Year);
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), D, SizeOf(D));
end;

function TimeConstructor(const A: TArguments): TTagged;
var
  { the order of what is read can be seen by functions of the script }
  Parts: array[0..5] of Double;
  T: TIsoTime;
begin
  CheckNew(A, 'Temporal.PlainTime');
  ReadTimeArguments(A, 0, Parts);
  { all six are numbers now }
  T := MakeTime(Parts);
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), T, SizeOf(T));
end;

{ new Temporal.PlainYearMonth(year, month, calendar, day) }
function YearMonthConstructor(const A: TArguments): TTagged;
var
  Year, Month, Day: Double;
  D: TPlainDate;
begin
  CheckNew(A, 'Temporal.PlainYearMonth');
  Year := ToIntegerWithTruncation(A[0]);
  Month := ToIntegerWithTruncation(A[1]);
  D.Calendar := CalendarArgument(A[2]);
  { counts only for other calendars, where a month may begin on another day }
  Day := ToIntegerOr(A[3], 1);
  D.Iso := MakeIsoDate(Year, Month, Day);
  D := PlainYearMonth(D.Iso.Year, D.Iso.Month, D.Iso.Day, D.Calendar);
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), D, SizeOf(D));
end;

{ new Temporal.ZonedDateTime(epochNanoseconds, timeZone, calendar) }
function ZonedConstructor(const A: TArguments): TTagged;
var
  Ns: TInt128;
  T: TText;
  Zone: TTimeZone;
  Z: TZonedDateTime;
begin
  CheckNew(A, 'Temporal.ZonedDateTime');
  Ns := NanosecondsFromBigInt(ToBigInt(A[0]));
  { no object with a zone here, only its name }
  if not IsString(A[1]) then
    FailType('Time zone must be string');
  T := TextOf(A[1]);
  Zone := TTimeZone.FromIdentifier(T.P, T.Length);
  Z := ZonedDateTime(Ns, Zone, CalendarArgument(A[2]));
  Result := Wrap(DerivedMap(A.Callee, A.NewTarget), Z, SizeOf(Z));
end;

{ --- installing --- }

var
  { of RegisterBuiltin }
  FieldCode, MethodCode, StaticCode: LongInt;

function NewClosure(Code: LongInt; Name: TTagged; Length: LongInt; Kind: TKind; Number: LongInt): TTagged;
begin
  Result := NewBuiltinClosure(Code, Name, Length, 2);
  { the source text of these says that they are not of the script }
  Include(PSharedFunctionInfo(At(JSFunction(Result).Shared)).Flags, TSharedFlag.kIsNative);
  ClosureSlot(Result, kKindSlot)^ := Smi(Ord(Kind));
  ClosureSlot(Result, kNumberSlot)^ := Smi(Number);
end;

procedure InstallMethod(V: TTagged; Code: LongInt; const Name: TName; Length: LongInt; Kind: TKind; Method: TMethod);
var
  N: TTagged;
begin
  N := InternalizeAscii(PAnsiChar(RawByteString(Name)));
  AddProperty(V, KeyOfName(N), NewClosure(Code, N, Length, Kind, Ord(Method)), kDontEnum);
end;

{ getters without setters }
procedure InstallFields(V: TTagged; Kind: TKind; const Fields: array of TField);
var
  Field: TField;
begin
  for Field in Fields do
    AddProperty(V, KeyOfName(InternalizeAscii(PAnsiChar(RawByteString(kFieldNames[Field])))), NewAccessorPair(
      NewClosure(FieldCode, InternalizeAscii(PAnsiChar('get ' + RawByteString(kFieldNames[Field]))), 0, Kind,
      Ord(Field)), UndefinedValue), kDontEnum, True);
end;

{ the same for the methods }
procedure InstallMethods(V: TTagged; Kind: TKind; const Methods: array of TMethod);
var
  Method: TMethod;
  Length: LongInt;
begin
  for Method in Methods do
  begin
    { length, as the standard has it }
    Length := 0;
    if (Method in [TMethod.kWith, TMethod.kWithCalendar, TMethod.kWithTimeZone, TMethod.kAdd, TMethod.kSubtract,
      TMethod.kUntil, TMethod.kSince, TMethod.kRound, TMethod.kTotal, TMethod.kEquals, TMethod.kToZonedDateTime,
      TMethod.kGetTimeZoneTransition, TMethod.kToZonedDateTimeISO]) or
      (Method = TMethod.kToPlainDate) and (Kind in [TKind.kPlainMonthDay, TKind.kPlainYearMonth]) then
      Length := 1;
    InstallMethod(V, MethodCode, kMethodNames[Method], Length, Kind, Method);
  end;
end;

{ gives its prototype }
function InstallKind(Temporal: TTagged; Kind: TKind; Code: TBuiltin): TTagged;
var
  F: TTagged;
begin
  Result := NewPlainObject;
  F := InstallConstructor(Temporal, PAnsiChar(RawByteString(kNames[Kind])), Code, kLengths[Kind], Result,
    TypeOfKind(Kind), SizeOf(TJSPrimitiveWrapper), 0);
  SetNative(TNativeSlot(Ord(TNativeSlot.sTemporalDuration) + Ord(Kind)), F);
  { what Object.prototype.toString shows }
  InstallToStringTag(Result, PAnsiChar('Temporal.' + RawByteString(kNames[Kind])));
  InstallMethod(F, StaticCode, 'from', 1, Kind, TMethod.kFrom);
  { only an instant can be made from numbers }
  if Kind = TKind.kInstant then
  begin
    InstallMethod(F, StaticCode, 'fromEpochMilliseconds', 1, Kind, TMethod.kFromEpochMilliseconds);
    InstallMethod(F, StaticCode, 'fromEpochNanoseconds', 1, Kind, TMethod.kFromEpochNanoseconds);
  end;
  { without a year there is no earlier or later }
  if Kind <> TKind.kPlainMonthDay then
    InstallMethod(F, StaticCode, 'compare', 2, Kind, TMethod.kCompare);
end;

procedure InstallTemporal;
var
  Temporal, Now_, P: TTagged;
begin
  TemporalReader := ReadTemporal;
  DurationReader := ReadDurationRecord;
  { the numbers are the same for all pages, so this is done once }
  if FieldCode = 0 then
  begin
    FieldCode := RegisterBuiltin(GetField);
    MethodCode := RegisterBuiltin(CallMethod);
    StaticCode := RegisterBuiltin(CallStatic);
    OnTemporalError := ThrowTemporalError;
  end;
  { the object Temporal itself, which is no constructor }
  Temporal := NewPlainObject;
  InstallValue(Global, 'Temporal', Temporal);
  InstallToStringTag(Temporal, 'Temporal');

  { Temporal.Now }
  Now_ := NewPlainObject;
  InstallValue(Temporal, 'Now', Now_);
  InstallToStringTag(Now_, 'Temporal.Now');
  InstallMethod(Now_, StaticCode, 'instant', 0, TKind.kInstant, TMethod.kNowInstant);
  InstallMethod(Now_, StaticCode, 'timeZoneId', 0, TKind.kInstant, TMethod.kNowTimeZoneId);
  InstallMethod(Now_, StaticCode, 'plainDateTimeISO', 0, TKind.kPlainDateTime, TMethod.kNow);
  InstallMethod(Now_, StaticCode, 'zonedDateTimeISO', 0, TKind.kZonedDateTime, TMethod.kNow);
  InstallMethod(Now_, StaticCode, 'plainDateISO', 0, TKind.kPlainDate, TMethod.kNow);
  InstallMethod(Now_, StaticCode, 'plainTimeISO', 0, TKind.kPlainTime, TMethod.kNow);

  { a date }
  P := InstallKind(Temporal, TKind.kPlainDate, DateConstructor);
  InstallFields(P, TKind.kPlainDate, [TField.kEra, TField.kEraYear, TField.kCalendarId, TField.kYear, TField.kMonth,
    TField.kMonthCode, TField.kDay, TField.kDayOfWeek, TField.kDayOfYear, TField.kWeekOfYear, TField.kYearOfWeek,
    TField.kDaysInWeek, TField.kDaysInMonth, TField.kDaysInYear, TField.kMonthsInYear, TField.kInLeapYear]);
  InstallMethods(P, TKind.kPlainDate, [TMethod.kToPlainYearMonth, TMethod.kToPlainMonthDay, TMethod.kAdd,
    TMethod.kSubtract, TMethod.kWith, TMethod.kWithCalendar, TMethod.kUntil, TMethod.kSince, TMethod.kEquals,
    TMethod.kToPlainDateTime, TMethod.kToZonedDateTime, TMethod.kToString, TMethod.kToLocaleString, TMethod.kToJSON,
    TMethod.kValueOf]);

  { a time of day }
  P := InstallKind(Temporal, TKind.kPlainTime, TimeConstructor);
  InstallFields(P, TKind.kPlainTime, [TField.kHour, TField.kMinute, TField.kSecond, TField.kMillisecond,
    TField.kMicrosecond, TField.kNanosecond]);
  InstallMethods(P, TKind.kPlainTime, [TMethod.kAdd, TMethod.kSubtract, TMethod.kWith, TMethod.kUntil, TMethod.kSince,
    TMethod.kRound, TMethod.kEquals, TMethod.kToLocaleString, TMethod.kToString, TMethod.kToJSON, TMethod.kValueOf]);

  { a date with a time }
  P := InstallKind(Temporal, TKind.kPlainDateTime, DateTimeConstructor);
  InstallFields(P, TKind.kPlainDateTime, [TField.kCalendarId, TField.kEra, TField.kEraYear, TField.kYear,
    TField.kMonth, TField.kMonthCode, TField.kDay, TField.kHour, TField.kMinute, TField.kSecond, TField.kMillisecond,
    TField.kMicrosecond, TField.kNanosecond, TField.kDayOfWeek, TField.kDayOfYear, TField.kWeekOfYear,
    TField.kYearOfWeek, TField.kDaysInWeek, TField.kDaysInMonth, TField.kDaysInYear, TField.kMonthsInYear,
    TField.kInLeapYear]);
  InstallMethods(P, TKind.kPlainDateTime, [TMethod.kWith, TMethod.kWithCalendar, TMethod.kWithPlainTime, TMethod.kAdd,
    TMethod.kSubtract, TMethod.kUntil, TMethod.kSince, TMethod.kRound, TMethod.kEquals, TMethod.kToLocaleString,
    TMethod.kToJSON, TMethod.kToString, TMethod.kValueOf, TMethod.kToZonedDateTime, TMethod.kToPlainDate,
    TMethod.kToPlainTime]);

  { a moment with zone and calendar }
  P := InstallKind(Temporal, TKind.kZonedDateTime, ZonedConstructor);
  InstallFields(P, TKind.kZonedDateTime, [TField.kTimeZoneId, TField.kCalendarId, TField.kEra, TField.kEraYear,
    TField.kYear, TField.kMonth, TField.kMonthCode, TField.kDay, TField.kHour, TField.kMinute, TField.kSecond,
    TField.kMillisecond, TField.kMicrosecond, TField.kNanosecond, TField.kEpochMilliseconds, TField.kEpochNanoseconds,
    TField.kDayOfWeek, TField.kDayOfYear, TField.kWeekOfYear, TField.kYearOfWeek, TField.kHoursInDay,
    TField.kDaysInWeek, TField.kDaysInMonth, TField.kDaysInYear, TField.kMonthsInYear, TField.kInLeapYear,
    TField.kOffsetNanoseconds, TField.kOffset]);
  InstallMethods(P, TKind.kZonedDateTime, [TMethod.kWith, TMethod.kWithCalendar, TMethod.kWithPlainTime,
    TMethod.kWithTimeZone, TMethod.kAdd, TMethod.kSubtract, TMethod.kUntil, TMethod.kSince, TMethod.kRound,
    TMethod.kEquals, TMethod.kToLocaleString, TMethod.kToString, TMethod.kToJSON, TMethod.kValueOf,
    TMethod.kStartOfDay, TMethod.kGetTimeZoneTransition, TMethod.kToInstant, TMethod.kToPlainDate,
    TMethod.kToPlainTime, TMethod.kToPlainDateTime]);

  { a length of time }
  P := InstallKind(Temporal, TKind.kDuration, DurationConstructor);
  InstallFields(P, TKind.kDuration, [TField.kYears, TField.kMonths, TField.kWeeks, TField.kDays, TField.kHours,
    TField.kMinutes, TField.kSeconds, TField.kMilliseconds, TField.kMicroseconds, TField.kNanoseconds, TField.kSign,
    TField.kBlank]);
  InstallMethods(P, TKind.kDuration, [TMethod.kWith, TMethod.kNegated, TMethod.kAbs, TMethod.kAdd, TMethod.kSubtract,
    TMethod.kRound, TMethod.kTotal, TMethod.kToLocaleString, TMethod.kToString, TMethod.kToJSON, TMethod.kValueOf]);

  { a moment }
  P := InstallKind(Temporal, TKind.kInstant, InstantConstructor);
  InstallFields(P, TKind.kInstant, [TField.kEpochMilliseconds, TField.kEpochNanoseconds]);
  InstallMethods(P, TKind.kInstant, [TMethod.kAdd, TMethod.kSubtract, TMethod.kUntil, TMethod.kSince, TMethod.kRound,
    TMethod.kEquals, TMethod.kToLocaleString, TMethod.kToString, TMethod.kToJSON, TMethod.kValueOf,
    TMethod.kToZonedDateTimeISO]);

  { a month of a year }
  P := InstallKind(Temporal, TKind.kPlainYearMonth, YearMonthConstructor);
  InstallFields(P, TKind.kPlainYearMonth, [TField.kCalendarId, TField.kEra, TField.kEraYear, TField.kYear,
    TField.kMonth, TField.kMonthCode, TField.kDaysInYear, TField.kDaysInMonth, TField.kMonthsInYear,
    TField.kInLeapYear]);
  InstallMethods(P, TKind.kPlainYearMonth, [TMethod.kWith, TMethod.kAdd, TMethod.kSubtract, TMethod.kUntil,
    TMethod.kSince, TMethod.kEquals, TMethod.kToLocaleString, TMethod.kToString, TMethod.kToJSON, TMethod.kValueOf,
    TMethod.kToPlainDate]);

  { a day that comes each year }
  P := InstallKind(Temporal, TKind.kPlainMonthDay, MonthDayConstructor);
  InstallFields(P, TKind.kPlainMonthDay, [TField.kCalendarId, TField.kMonthCode, TField.kDay]);
  InstallMethods(P, TKind.kPlainMonthDay, [TMethod.kWith, TMethod.kEquals, TMethod.kToLocaleString, TMethod.kToString,
    TMethod.kToJSON, TMethod.kValueOf, TMethod.kToPlainDate]);

  { the way from the old Date to the new types }
  InstallFunction(FunctionPrototype(Native(TNativeSlot.sDateFunction)), 'toTemporalInstant', DateToTemporalInstant, 0);
end;

end.
