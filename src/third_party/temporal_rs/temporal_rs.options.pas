{ temporal_rs.options - errors, options and rounding of Temporal. After temporal_rs 0.2.3's error.rs, options.rs,
  options/increment.rs and rounding.rs. Copyright (c) the temporal_rs developers. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/temporal_rs.txt.
  What is different here: an error does not become a result which each caller hands on. Fail does not return. }
unit temporal_rs.options;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  temporal_rs.int128;

type
  TErrorKind = (kGeneric, kType, kRange, kSyntax, kAssert);

var
  { It has to leave whatever is running, and must not return. Functions here have no strings to give back }
  OnTemporalError: procedure(Kind: TErrorKind; Message: PAnsiChar);

const
  kInstantOutOfRange = 'Instant nanoseconds are not within a valid epoch range.';
  kIntermediateDateTimeOutOfRange = 'Intermediate ISO datetime was not within a valid range.';
  kZonedDateTimeOutOfDayBounds = 'ZonedDateTime is outside the expected day bounds';
  kLargestUnitCannotBeDateUnit = 'Largest unit cannot be a date unit';
  kDateOutOfRange = 'Date is not within ISO date time limits.';
  kDurationNotValid = 'Duration was not valid.';
  kNumberNotFinite = 'number value is not a finite value.';
  kFractionalDigitsPrecisionInvalid = 'Invalid fractionalDigits precision value';
  kSmallestUnitIsRequired = 'smallestUnit is required';
  kSmallestUnitNotTimeUnit = 'smallestUnit must be a valid time unit.';
  kSmallestUnitLargerThanLargestUnit = 'smallestUnit was larger than largestunit in DifferenceeSettings';
  kUnitNotDate = 'Unit was not part of the date unit group.';
  kUnitNotTime = 'Unit was not part of the time unit group.';
  kUnitRequired = 'Unit is required';
  kUnitNoAutoDuringComparison = '''auto'' units are not allowed during comparison';
  kRoundToUnitInvalid = 'Invalid roundTo unit provided.';
  kCalendarMismatch = 'Calendar must be the same for operations involving two calendared types.';
  kTimeZoneMismatch = 'Timezones must be the same if unit is a day unit.';
  kEmptyFieldsIsInvalid = 'fields cannot be empty';
  kParserNeedsDate = 'Could not find a valid DateRecord node during parsing.';
  kFractionalTimeMoreThanNineDigits = 'Fractional time exceeds nine digits.';
  kOffsetNeedsDisambiguation = 'Offsets could not be determined without disambiguation';

procedure Fail(Kind: TErrorKind; Message: PAnsiChar);
procedure FailRange(Message: PAnsiChar);
{ for what cannot happen }
procedure TemporalAssert(Condition: Boolean);

const
  kMsPerDay = 86400000;
  kNsPerDay = Int64(86400000000000);
  { 10^8 days }
  kMaxInstant: TInt128 = (Lo: QWord($60162F516F000000); Hi: 468);

type
  { kNone is for one that was not given }
  TUnit = (kNone, kAuto, kNanosecond, kMicrosecond, kMillisecond, kSecond, kMinute, kHour, kDay, kWeek, kMonth, kYear);
  TUnitGroup = (kDate, kTime, kDateTime);
  TRoundingMode = (kNone, kCeil, kFloor, kExpand, kTrunc, kHalfCeil, kHalfFloor, kHalfExpand, kHalfTrunc, kHalfEven);
  TUnsignedRoundingMode = (kInfinity, kZero, kHalfInfinity, kHalfZero, kHalfEven);
  TOverflow = (kConstrain, kReject);
  TDisambiguation = (kCompatible, kEarlier, kLater, kReject);
  TOffsetDisambiguation = (kUse, kPrefer, kIgnore, kReject);
  TDisplayCalendar = (kAuto, kAlways, kNever, kCritical);
  TDisplayOffset = (kAuto, kNever);
  TDisplayTimeZone = (kAuto, kNever, kCritical);
  TDifferenceOperation = (kUntil, kSince);

const
  { of the digits of a second: or how many }
  kPrecisionAuto = -1;
  kPrecisionMinute = -2;

type
  { Increment is 0 if none was given. It is at most 10^9 }
  TRoundingOptions = record
    LargestUnit, SmallestUnit: TUnit;
    RoundingMode: TRoundingMode;
    Increment: LongInt;
    { with an increment that divides Dividend, and is smaller unless IsInclusive }
    procedure ValidateIncrement(Dividend: Int64; IsInclusive: Boolean);
    { the length of Increment times SmallestUnit in nanoseconds }
    function Length: TInt128;
    function IsNoop: Boolean;
  end;

  TToStringOptions = record
    Precision: LongInt;
    SmallestUnit: TUnit;
    RoundingMode: TRoundingMode;
    { all of them are given in what comes back }
    function Resolve(out Digits: LongInt): TRoundingOptions;
  end;

function DefaultToStringOptions: TToStringOptions;
function RoundingOptions(Largest, Smallest: TUnit; Mode: TRoundingMode; Increment: LongInt): TRoundingOptions;
{ These give options in which nothing is left out }
function ResolveDifference(const Options: TRoundingOptions; Operation: TDifferenceOperation; Group: TUnitGroup;
  FallbackLargest, FallbackSmallest: TUnit): TRoundingOptions;
function ResolveDateTimeRounding(const Options: TRoundingOptions): TRoundingOptions;
function ResolveTimeRounding(const Options: TRoundingOptions): TRoundingOptions;
function ResolveInstantRounding(const Options: TRoundingOptions): TRoundingOptions;

{ the unit must be of this group, Extra, or not given }
procedure ValidateUnit(Group: TUnitGroup; Unit_, Extra: TUnit);
{ 0 if there is none }
function MaximumRoundingIncrement(Unit_: TUnit): LongInt;
{ 0 for units that differ in length }
function NanosecondsOf(Unit_: TUnit): Int64;
function IsCalendarUnit(Unit_: TUnit): Boolean; inline;
function IsDateUnit(Unit_: TUnit): Boolean; inline;
function LargerUnit(A, B: TUnit): TUnit;

function UnsignedRoundingMode(Mode: TRoundingMode; IsPositive: Boolean): TUnsignedRoundingMode;
{ Dividend / Divisor to R1 or R2, between which it is }
function ApplyRounding(Mode: TUnsignedRoundingMode; const Dividend, Divisor, R1, R2: TInt128): TInt128;
{ to a multiple of Increment }
function RoundToIncrement(const Number, Increment: TInt128; Mode: TRoundingMode): TInt128;
{ the same, but numbers less than 0 are rounded in the same direction as others }
function RoundAsIfPositive(const Number, Increment: TInt128; Mode: TRoundingMode): TInt128;

implementation

procedure Fail(Kind: TErrorKind; Message: PAnsiChar);
begin
  { this should not come back }
  if Assigned(OnTemporalError) then
    OnTemporalError(Kind, Message);
  { nobody can deal with the error, so the program ends }
  RunError(217);
end;

procedure FailRange(Message: PAnsiChar);
begin
  Fail(TErrorKind.kRange, Message);
end;

procedure TemporalAssert(Condition: Boolean);
begin
  if not Condition then
    Fail(TErrorKind.kAssert, 'Internal assertion failed');
end;

{ --- units --- }

procedure ValidateUnit(Group: TUnitGroup; Unit_, Extra: TUnit);
begin
  { a value that is allowed here besides those of the group }
  if Unit_ = Extra then
    Exit;
  case Group of
    TUnitGroup.kDate:
      if (Unit_ <> TUnit.kNone) and not IsDateUnit(Unit_) then
        FailRange(kUnitNotDate);
    TUnitGroup.kTime:
      if (Unit_ <> TUnit.kNone) and ((Unit_ < TUnit.kNanosecond) or (Unit_ > TUnit.kHour)) then
        FailRange(kUnitNotTime);
    TUnitGroup.kDateTime:
      if Unit_ = TUnit.kAuto then
        FailRange(kUnitNoAutoDuringComparison);
  end;
end;

function MaximumRoundingIncrement(Unit_: TUnit): LongInt;
begin
  case Unit_ of
    { how many of them the next unit has }
    TUnit.kHour: Result := 24;
    TUnit.kMinute, TUnit.kSecond: Result := 60;
    TUnit.kMillisecond, TUnit.kMicrosecond, TUnit.kNanosecond: Result := 1000;
  else
    Result := 0;
  end;
end;

function NanosecondsOf(Unit_: TUnit): Int64;
begin
  case Unit_ of
    TUnit.kDay: Result := kNsPerDay;
    TUnit.kHour: Result := 3600000000000;
    TUnit.kMinute: Result := 60000000000;
    TUnit.kSecond: Result := 1000000000;
    TUnit.kMillisecond: Result := 1000000;
    TUnit.kMicrosecond: Result := 1000;
    TUnit.kNanosecond: Result := 1;
  else
    Result := 0;
  end;
end;

function IsCalendarUnit(Unit_: TUnit): Boolean;
begin
  { their length depends on the date }
  Result := Unit_ >= TUnit.kWeek;
end;

function IsDateUnit(Unit_: TUnit): Boolean;
begin
  { the order of the units makes this possible }
  Result := Unit_ >= TUnit.kDay;
end;

function LargerUnit(A, B: TUnit): TUnit;
begin
  if A > B then
    Result := A
  else
    Result := B;
  { neither of them is a real unit }
  if Result <= TUnit.kAuto then
    Fail(TErrorKind.kAssert, kUnitNoAutoDuringComparison);
end;

{ --- options --- }

function RoundingOptions(Largest, Smallest: TUnit; Mode: TRoundingMode; Increment: LongInt): TRoundingOptions;
begin
  Result.LargestUnit := Largest;
  Result.SmallestUnit := Smallest;
  Result.RoundingMode := Mode;
  Result.Increment := Increment;
end;

function DefaultToStringOptions: TToStringOptions;
begin
  Result.Precision := kPrecisionAuto;
  Result.SmallestUnit := TUnit.kNone;
  Result.RoundingMode := TRoundingMode.kNone;
end;

procedure TRoundingOptions.ValidateIncrement(Dividend: Int64; IsInclusive: Boolean);
begin
  if Increment > Dividend - Ord(not IsInclusive) then
    FailRange('roundingIncrement exceeds maximum');
  { only what divides the next unit without a rest }
  if Dividend mod Increment <> 0 then
    FailRange('dividend is not divisible by roundingIncrement');
end;

function TRoundingOptions.Length: TInt128;
begin
  Result := TInt128(NanosecondsOf(SmallestUnit)) * Increment;
  { a unit without a fixed length makes no sense here }
  TemporalAssert(Result <> 0);
end;

function TRoundingOptions.IsNoop: Boolean;
begin
  Result := (SmallestUnit = TUnit.kNanosecond) and (Increment = 1);
end;

function TToStringOptions.Resolve(out Digits: LongInt): TRoundingOptions;
const
  kPowers: array[0..2] of LongInt = (1, 10, 100);
begin
  Result.LargestUnit := TUnit.kAuto;
  Result.SmallestUnit := SmallestUnit;
  Result.RoundingMode := RoundingMode;
  { digits are cut off, unless something else was asked for }
  if RoundingMode = TRoundingMode.kNone then
    Result.RoundingMode := TRoundingMode.kTrunc;
  Result.Increment := 1;
  Digits := Precision;
  { the unit decides how many digits there are, and only then the number that was given }
  case SmallestUnit of
    TUnit.kMinute: Digits := kPrecisionMinute;
    TUnit.kSecond: Digits := 0;
    TUnit.kMillisecond: Digits := 3;
    TUnit.kMicrosecond: Digits := 6;
    TUnit.kNanosecond: Digits := 9;
    TUnit.kNone:
      case Precision of
        kPrecisionAuto: Result.SmallestUnit := TUnit.kNanosecond;
        0: Result.SmallestUnit := TUnit.kSecond;
        1..9:
          begin
            { three digits for each unit, and what is missing by the increment }
            Result.SmallestUnit := TUnit(Ord(TUnit.kSecond) - (Precision + 2) div 3);
            Result.Increment := kPowers[(9 - Precision) mod 3];
          end;
      else
        FailRange(kFractionalDigitsPrecisionInvalid);
      end;
  else
    FailRange(kSmallestUnitNotTimeUnit);
  end;
end;

function ResolveDifference(const Options: TRoundingOptions; Operation: TDifferenceOperation; Group: TUnitGroup;
  FallbackLargest, FallbackSmallest: TUnit): TRoundingOptions;
begin
  ValidateUnit(Group, Options.LargestUnit, TUnit.kAuto);
  Result := Options;
  { what is not given is filled in }
  if Result.Increment = 0 then
    Result.Increment := 1;
  if Result.RoundingMode = TRoundingMode.kNone then
    Result.RoundingMode := TRoundingMode.kTrunc;
  { it is calculated the other way round, so up and down change places }
  if Operation = TDifferenceOperation.kSince then
    case Result.RoundingMode of
      TRoundingMode.kCeil: Result.RoundingMode := TRoundingMode.kFloor;
      TRoundingMode.kFloor: Result.RoundingMode := TRoundingMode.kCeil;
      TRoundingMode.kHalfCeil: Result.RoundingMode := TRoundingMode.kHalfFloor;
      TRoundingMode.kHalfFloor: Result.RoundingMode := TRoundingMode.kHalfCeil;
    end;
  if Result.SmallestUnit = TUnit.kNone then
    Result.SmallestUnit := FallbackSmallest;
  ValidateUnit(Group, Options.SmallestUnit, TUnit.kNone);
  { no largest unit: the usual one, but not smaller than the smallest }
  if Result.LargestUnit <= TUnit.kAuto then
    if Result.SmallestUnit > FallbackLargest then
      Result.LargestUnit := Result.SmallestUnit
    else
      Result.LargestUnit := FallbackLargest;
  if Result.LargestUnit < Result.SmallestUnit then
    FailRange(kSmallestUnitLargerThanLargestUnit);
  { units with a next one cannot take more than that has }
  if MaximumRoundingIncrement(Result.SmallestUnit) <> 0 then
    Result.ValidateIncrement(MaximumRoundingIncrement(Result.SmallestUnit), False);
end;

{ the increment and the mode }
function WithDefaults(const Options: TRoundingOptions): TRoundingOptions;
begin
  Result := Options;
  Result.LargestUnit := TUnit.kAuto;
  if Result.Increment = 0 then
    Result.Increment := 1;
  if Result.RoundingMode = TRoundingMode.kNone then
    Result.RoundingMode := TRoundingMode.kHalfExpand;
end;

procedure ValidateRequiredTimeUnit(Unit_, Extra: TUnit);
begin
  if Unit_ = TUnit.kNone then
    FailRange(kUnitRequired);
  ValidateUnit(TUnitGroup.kTime, Unit_, Extra);
end;

function ResolveDateTimeRounding(const Options: TRoundingOptions): TRoundingOptions;
begin
  Result := WithDefaults(Options);
  ValidateRequiredTimeUnit(Options.SmallestUnit, TUnit.kDay);
  { only one day at a time }
  if Options.SmallestUnit = TUnit.kDay then
    Result.ValidateIncrement(1, True)
  else
    Result.ValidateIncrement(MaximumRoundingIncrement(Options.SmallestUnit), False);
end;

function ResolveTimeRounding(const Options: TRoundingOptions): TRoundingOptions;
begin
  if Options.SmallestUnit = TUnit.kNone then
    FailRange(kSmallestUnitIsRequired);
  Result := WithDefaults(Options);
  { a day or more is no time }
  if MaximumRoundingIncrement(Options.SmallestUnit) = 0 then
    FailRange(kSmallestUnitNotTimeUnit);
  Result.ValidateIncrement(MaximumRoundingIncrement(Options.SmallestUnit), False);
end;

function ResolveInstantRounding(const Options: TRoundingOptions): TRoundingOptions;
begin
  Result := WithDefaults(Options);
  ValidateRequiredTimeUnit(Options.SmallestUnit, TUnit.kNone);
  if NanosecondsOf(Options.SmallestUnit) = 0 then
    FailRange(kRoundToUnitInvalid);
  { it must divide the day without a rest }
  Result.ValidateIncrement(kNsPerDay div NanosecondsOf(Options.SmallestUnit), True);
end;

{ --- rounding --- }

function UnsignedRoundingMode(Mode: TRoundingMode; IsPositive: Boolean): TUnsignedRoundingMode;
const
  kModes: array[TRoundingMode, Boolean] of TUnsignedRoundingMode = (
    (TUnsignedRoundingMode.kZero, TUnsignedRoundingMode.kZero),
    (TUnsignedRoundingMode.kZero, TUnsignedRoundingMode.kInfinity),
    (TUnsignedRoundingMode.kInfinity, TUnsignedRoundingMode.kZero),
    (TUnsignedRoundingMode.kInfinity, TUnsignedRoundingMode.kInfinity),
    (TUnsignedRoundingMode.kZero, TUnsignedRoundingMode.kZero),
    (TUnsignedRoundingMode.kHalfZero, TUnsignedRoundingMode.kHalfInfinity),
    (TUnsignedRoundingMode.kHalfInfinity, TUnsignedRoundingMode.kHalfZero),
    (TUnsignedRoundingMode.kHalfInfinity, TUnsignedRoundingMode.kHalfInfinity),
    (TUnsignedRoundingMode.kHalfZero, TUnsignedRoundingMode.kHalfZero),
    (TUnsignedRoundingMode.kHalfEven, TUnsignedRoundingMode.kHalfEven));
begin
  Result := kModes[Mode, IsPositive];
end;

{ Order is how Dividend compares with the middle of R1 and R2 }
function Choose(Mode: TUnsignedRoundingMode; Order: LongInt; const R1, R2: TInt128): TInt128;
var
  TakesSecond: Boolean;
begin
  { always down, or always up }
  if (Mode = TUnsignedRoundingMode.kZero) or (Mode = TUnsignedRoundingMode.kInfinity) then
    TakesSecond := Mode = TUnsignedRoundingMode.kInfinity
  { the nearer one }
  else if Order <> 0 then
    TakesSecond := Order > 0
  { just in the middle }
  else
    case Mode of
      TUnsignedRoundingMode.kHalfZero: TakesSecond := False;
      TUnsignedRoundingMode.kHalfInfinity: TakesSecond := True;
    else
      { the even one of the two }
      TakesSecond := R1.DivEuclid(R2 - R1).RemEuclid(2) <> 0;
    end;
  if TakesSecond then
    Result := R2
  else
    Result := R1;
end;

function ApplyRounding(Mode: TUnsignedRoundingMode; const Dividend, Divisor, R1, R2: TInt128): TInt128;
begin
  { nothing to round }
  if Dividend = R1 * Divisor then
    Exit(R1);
  { is it nearer to the one or to the other? }
  Result := Choose(Mode, CompareInt128(Dividend - R1 * Divisor, R2 * Divisor - Dividend), R1, R2);
end;

function RoundMagnitude(const Number, Increment: TInt128; Mode: TUnsignedRoundingMode): TInt128;
var
  Rest: TInt128;
begin
  Result := Number.DivEuclid(Increment);
  Rest := Number - Result * Increment;
  { nothing to round }
  if Rest <> 0 then
    Result := Choose(Mode, CompareInt128(Rest * 2, Increment), Result, Result + 1);
end;

function RoundToIncrement(const Number, Increment: TInt128; Mode: TRoundingMode): TInt128;
begin
  { without the sign, for which the mode may have to change }
  Result := RoundMagnitude(Number.Abs, Increment, UnsignedRoundingMode(Mode, Number.Hi >= 0)) * Increment;
  if Number.Hi < 0 then
    Result := -Result;
end;

function RoundAsIfPositive(const Number, Increment: TInt128; Mode: TRoundingMode): TInt128;
begin
  Result := RoundMagnitude(Number, Increment, UnsignedRoundingMode(Mode, True)) * Increment;
end;

end.
