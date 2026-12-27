{ temporal_rs.iso - dates and times of the ISO calendar. After temporal_rs 0.2.3's iso.rs, and timezone_provider 0.2.3's
  utils.rs and epoch_nanoseconds.rs. Copyright (c) the temporal_rs developers. Pascal version copyright (c) 2026
  telperion2025. MIT licence, see licences/temporal_rs.txt.
  What is different here: the difference of two times with dates needs a calendar, and is in temporal_rs.builtins. }
unit temporal_rs.iso;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.int128, temporal_rs.options, temporal_rs.duration;

type
  TIsoDate = record
    Year, Month, Day: LongInt;
    class function Create(Year, Month, Day: LongInt): TIsoDate; static;
    { which must exist, unless it may be changed to the nearest one that does. The limits are not looked at }
    class function Regulate(Year, Month, Day: LongInt; Overflow: TOverflow): TIsoDate; static;
    { the same, and within the limits }
    class function CreateWithOverflow(Year, Month, Day: LongInt; Overflow: TOverflow): TIsoDate; static;
    { the month and the day may be beyond the year and the month }
    class function Balance(Year, Month, Day: LongInt): TIsoDate; static;
    { the same, and fails far beyond the limits }
    class function TryBalance(Year, Month: LongInt; Day: Int64): TIsoDate; static;
    class function FromEpochDays(Days: Int64): TIsoDate; static;
    function ToEpochDays: Int64;
    function IsWithinLimits: Boolean;
    procedure CheckWithinLimits;
    procedure CheckDayRange;
    function IsValid: Boolean;
    { less than, equal to or greater than 0 }
    function Compare(const Other: TIsoDate): LongInt;
    function Add(const Duration: TDateDuration; Overflow: TOverflow): TIsoDate;
    function DifferenceTo(const Other: TIsoDate; LargestUnit: TUnit): TDateDuration;
    { at midnight, in UTC }
    function ToNanoseconds: TInt128;
  end;

  { the parts of a time that were given }
  TPartialTime = record
    Has: array[0..5] of Boolean;
    { from the hour to the nanosecond }
    Parts: array[0..5] of LongInt;
    procedure Clear;
    function IsEmpty: Boolean;
  end;

  TIsoTime = record
    Hour, Minute, Second, Millisecond, Microsecond, Nanosecond: LongInt;
    class function Unchecked(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond: LongInt): TIsoTime; static;
    class function Create(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond: LongInt; Overflow: TOverflow):
      TIsoTime; static;
    { Days are the ones that are left }
    class function Balance(Hour, Minute, Second, Millisecond: Int64; const Microsecond, Nanosecond: TInt128;
      out Days: Int64): TIsoTime; static;
    function With_(const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;
    function DifferenceTo(const Other: TIsoTime): TTimeDuration;
    { Options are resolved }
    function Round(const Options: TRoundingOptions; out Days: Int64): TIsoTime;
    function Add(const Time: TTimeDuration; out Days: Int64): TIsoTime;
    { of the second }
    function Fraction: LongInt;
    function ToNanoseconds: Int64;
  end;

  TIsoDateTime = record
    Date: TIsoDate;
    Time: TIsoTime;
    class function Unchecked(const Date: TIsoDate; const Time: TIsoTime): TIsoDateTime; static;
    { which must be within the limits }
    class function Create(const Date: TIsoDate; const Time: TIsoTime): TIsoDateTime; static;
    { what a clock shows that is Offset nanoseconds ahead of UTC }
    class function FromEpoch(const Ns: TInt128; Offset: Int64): TIsoDateTime; static;
    class function Balance(Year, Month, Day: LongInt; Hour, Minute, Second, Millisecond: Int64; const Microsecond,
      Nanosecond: TInt128): TIsoDateTime; static;
    function IsWithinLimits: Boolean;
    procedure CheckWithinLimits;
    { as if it were UTC }
    function ToNanoseconds: TInt128;
    function Round(const Options: TRoundingOptions): TIsoDateTime;
    function Compare(const Other: TIsoDateTime): LongInt;
  end;

const
  kMidnight: TIsoTime = (Hour: 0; Minute: 0; Second: 0; Millisecond: 0; Microsecond: 0; Nanosecond: 0);
  kNoon: TIsoTime = (Hour: 12; Minute: 0; Second: 0; Millisecond: 0; Microsecond: 0; Nanosecond: 0);

{ Month is 1 to 12 }
function IsoDaysInMonth(Year, Month: LongInt): LongInt;
function IsIsoLeapYear(Year: LongInt): Boolean;
{ Month may be 0, which is December of the year before }
function EpochDaysOf(Year, Month, Day: LongInt): Int64;
function IsValidIsoDate(Year, Month, Day: LongInt): Boolean;
function ConstrainIsoDay(Year, Month, Day: LongInt): LongInt;
function IsYearMonthWithinLimits(Year, Month: LongInt): Boolean;
{ fails if it is not }
procedure CheckInstant(const Ns: TInt128);
function IsValidInstant(const Ns: TInt128): Boolean;
{ rounds down }
function FloorDiv(A, B: Int64): Int64;
function FloorMod(A, B: Int64): Int64;

implementation

function FloorDiv(A, B: Int64): Int64;
begin
  Result := A div B;
  if (A < 0) and (Result * B <> A) then
    Dec(Result);
end;

function FloorMod(A, B: Int64): Int64;
begin
  Result := A mod B;
  if Result < 0 then
    Inc(Result, B);
end;

function IsIsoLeapYear(Year: LongInt): Boolean;
begin
  Result := (Year and 3 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0));
end;

function IsoDaysInMonth(Year, Month: LongInt): LongInt;
const
  kDays: array[1..12] of Byte = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
begin
  Result := kDays[Month];
  if (Month = 2) and IsIsoLeapYear(Year) then
    Result := 29;
end;

function EpochDaysOf(Year, Month, Day: LongInt): Int64;
var
  Y: Int64;
begin
  { years that begin in March have the leap day at their end }
  Y := Year;
  if Month <= 2 then
  begin
    Dec(Y);
    Inc(Month, 12);
  end;
  Result := 365 * Y + FloorDiv(Y, 4) - FloorDiv(Y, 100) + FloorDiv(Y, 400) + (153 * (Month - 3) + 2) div 5 + Day - 1 -
    719468;
end;

function IsValidIsoDate(Year, Month, Day: LongInt): Boolean;
begin
  Result := (Month >= 1) and (Month <= 12) and (Day >= 1) and (Day <= IsoDaysInMonth(Year, Month));
end;

function Clamp(X, Low_, High_: LongInt): LongInt;
begin
  if X < Low_ then
    Exit(Low_);
  if X > High_ then
    Exit(High_);
  Result := X;
end;

function ConstrainIsoDay(Year, Month, Day: LongInt): LongInt;
begin
  Result := Clamp(Day, 1, IsoDaysInMonth(Year, Month));
end;

function IsYearMonthWithinLimits(Year, Month: LongInt): Boolean;
begin
  Result := (Year >= -271821) and (Year <= 275760) and ((Year <> -271821) or (Month >= 4)) and
    ((Year <> 275760) or (Month <= 9));
end;

function IsValidInstant(const Ns: TInt128): Boolean;
begin
  Result := Ns.Abs <= kMaxInstant;
end;

procedure CheckInstant(const Ns: TInt128);
begin
  if not IsValidInstant(Ns) then
    FailRange(kInstantOutOfRange);
end;

procedure BalanceYearMonth(Year, Month: Int64; out Y, M: LongInt);
begin
  Year := Year + FloorDiv(Month - 1, 12);
  if Year > High(LongInt) then
    Year := High(LongInt);
  if Year < Low(LongInt) then
    Year := Low(LongInt);
  Y := LongInt(Year);
  M := LongInt(FloorMod(Month - 1, 12)) + 1;
end;

const
  kMaxEpochDays = 100000001;

{ --- TIsoDate --- }

class function TIsoDate.Create(Year, Month, Day: LongInt): TIsoDate;
begin
  Result.Year := Year;
  Result.Month := Month;
  Result.Day := Day;
end;

class function TIsoDate.Regulate(Year, Month, Day: LongInt; Overflow: TOverflow): TIsoDate;
begin
  if Overflow = TOverflow.kConstrain then
  begin
    Month := Clamp(Month, 1, 12);
    Day := ConstrainIsoDay(Year, Month, Day);
  end
  else if not IsValidIsoDate(Year, Month, Day) then
    FailRange('not a valid ISO date.');
  Result := Create(Year, Month, Day);
end;

class function TIsoDate.CreateWithOverflow(Year, Month, Day: LongInt; Overflow: TOverflow): TIsoDate;
begin
  Result := Regulate(Year, Month, Day, Overflow);
  Result.CheckWithinLimits;
end;

class function TIsoDate.FromEpochDays(Days: Int64): TIsoDate;
var
  Era, DayOfEra, YearOfEra, DayOfYear, M: Int64;
begin
  Days := Days + 719468;
  Era := FloorDiv(Days, 146097);
  DayOfEra := Days - Era * 146097;
  YearOfEra := (DayOfEra - DayOfEra div 1460 + DayOfEra div 36524 - DayOfEra div 146096) div 365;
  DayOfYear := DayOfEra - (365 * YearOfEra + YearOfEra div 4 - YearOfEra div 100);
  M := (5 * DayOfYear + 2) div 153;
  Result.Day := LongInt(DayOfYear - (153 * M + 2) div 5) + 1;
  Result.Year := LongInt(YearOfEra + Era * 400);
  if M < 10 then
    Result.Month := LongInt(M) + 3
  else
  begin
    Result.Month := LongInt(M) - 9;
    Inc(Result.Year);
  end;
end;

class function TIsoDate.TryBalance(Year, Month: LongInt; Day: Int64): TIsoDate;
var
  Days: Int64;
begin
  Days := EpochDaysOf(LongInt(Year + FloorDiv(Month, 12)), LongInt(FloorMod(Month, 12)), 1) + Day - 1;
  if Abs(Days) > kMaxEpochDays then
    FailRange('epoch days exceed maximum range.');
  Result := FromEpochDays(Days);
end;

class function TIsoDate.Balance(Year, Month, Day: LongInt): TIsoDate;
begin
  Result := FromEpochDays(EpochDaysOf(LongInt(Year + FloorDiv(Month, 12)), LongInt(FloorMod(Month, 12)), 1) + Day - 1);
end;

function TIsoDate.ToEpochDays: Int64;
begin
  Result := EpochDaysOf(Year, Month, Day);
end;

function TIsoDate.IsWithinLimits: Boolean;
begin
  Result := TIsoDateTime.Unchecked(Self, kNoon).IsWithinLimits;
end;

procedure TIsoDate.CheckWithinLimits;
begin
  if not IsWithinLimits then
    FailRange(kDateOutOfRange);
end;

procedure TIsoDate.CheckDayRange;
begin
  if Abs(ToEpochDays) > 100000000 then
    FailRange('Not in a valid ISO day range.');
end;

function TIsoDate.IsValid: Boolean;
begin
  Result := IsValidIsoDate(Year, Month, Day);
end;

function TIsoDate.Compare(const Other: TIsoDate): LongInt;
begin
  if Year <> Other.Year then
    Result := Ord(Year > Other.Year) * 2 - 1
  else if Month <> Other.Month then
    Result := Ord(Month > Other.Month) * 2 - 1
  else
    Result := Ord(Day > Other.Day) - Ord(Day < Other.Day);
end;

function TIsoDate.Add(const Duration: TDateDuration; Overflow: TOverflow): TIsoDate;
var
  Y, M: LongInt;
begin
  BalanceYearMonth(Year + Duration.Years, Month + Duration.Months, Y, M);
  Result := CreateWithOverflow(Y, M, Day, Overflow);
  Result := TryBalance(Result.Year, Result.Month, Result.Day + Duration.Days + 7 * Duration.Weeks);
end;

function TIsoDate.DifferenceTo(const Other: TIsoDate; LargestUnit: TUnit): TDateDuration;
var
  Sign, Years, Months, Candidate, Y, M: LongInt;
  Days, Weeks: Int64;

  { would this day be beyond Other? }
  function Surpasses(Year_, Month_: LongInt): Boolean;
  begin
    Result := Create(Year_, Month_, Day).Compare(Other) * Sign > 0;
  end;

begin
  Sign := Other.Compare(Self);
  if Sign = 0 then
    Exit(ZeroDateDuration);
  Years := 0;
  Months := 0;
  if LargestUnit >= TUnit.kMonth then
  begin
    Candidate := Other.Year - Year;
    if Candidate <> 0 then
      Dec(Candidate, Sign);
    while not Surpasses(Year + Candidate, Month) do
    begin
      Years := Candidate;
      Inc(Candidate, Sign);
    end;
    Candidate := Sign;
    BalanceYearMonth(Year + Years, Month + Candidate, Y, M);
    while not Surpasses(Y, M) do
    begin
      Months := Candidate;
      Inc(Candidate, Sign);
      BalanceYearMonth(Y, M + Sign, Y, M);
    end;
    if LargestUnit = TUnit.kMonth then
    begin
      Inc(Months, Years * 12);
      Years := 0;
    end;
  end;
  BalanceYearMonth(Year + Years, Month + Months, Y, M);
  Days := Other.ToEpochDays - CreateWithOverflow(Y, M, Day, TOverflow.kConstrain).ToEpochDays;
  Weeks := 0;
  if LargestUnit = TUnit.kWeek then
  begin
    Weeks := Days div 7;
    Days := Days mod 7;
  end;
  Result := TDateDuration.Create(Years, Months, Weeks, Days);
end;

function TIsoDate.ToNanoseconds: TInt128;
begin
  Result := TInt128(ToEpochDays) * kNsPerDay;
end;

{ --- TIsoTime --- }

procedure TPartialTime.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

function TPartialTime.IsEmpty: Boolean;
begin
  Result := not (Has[0] or Has[1] or Has[2] or Has[3] or Has[4] or Has[5]);
end;

class function TIsoTime.Unchecked(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond: LongInt): TIsoTime;
begin
  Result.Hour := Hour;
  Result.Minute := Minute;
  Result.Second := Second;
  Result.Millisecond := Millisecond;
  Result.Microsecond := Microsecond;
  Result.Nanosecond := Nanosecond;
end;

class function TIsoTime.Create(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond: LongInt;
  Overflow: TOverflow): TIsoTime;
var
  Constrained: TIsoTime;
begin
  Result := Unchecked(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond);
  Constrained := Unchecked(Clamp(Hour, 0, 23), Clamp(Minute, 0, 59), Clamp(Second, 0, 59), Clamp(Millisecond, 0, 999),
    Clamp(Microsecond, 0, 999), Clamp(Nanosecond, 0, 999));
  if (Overflow = TOverflow.kReject) and (CompareByte(Constrained, Result, SizeOf(Result)) <> 0) then
    FailRange('IsoTime is not valid');
  Result := Constrained;
end;

class function TIsoTime.Balance(Hour, Minute, Second, Millisecond: Int64; const Microsecond,
  Nanosecond: TInt128; out Days: Int64): TIsoTime;
var
  Micro, Quotient: TInt128;

  { what is left of X, and what goes over is added to Next }
  function Take(X: Int64; Size: LongInt; out Next: Int64): LongInt;
  begin
    Next := FloorDiv(X, Size);
    Result := LongInt(FloorMod(X, Size));
  end;

var
  Next: Int64;
begin
  Quotient := Nanosecond.DivEuclid(1000);
  Result.Nanosecond := LongInt((Nanosecond - Quotient * 1000).ToInt64);
  Micro := Microsecond + Quotient;
  Quotient := Micro.DivEuclid(1000);
  Result.Microsecond := LongInt((Micro - Quotient * 1000).ToInt64);
  Result.Millisecond := Take(Millisecond + Quotient.ToInt64, 1000, Next);
  Result.Second := Take(Second + Next, 60, Next);
  Result.Minute := Take(Minute + Next, 60, Next);
  Result.Hour := Take(Hour + Next, 24, Days);
end;

function TIsoTime.With_(const Partial: TPartialTime; Overflow: TOverflow): TIsoTime;

  function Part(Index, Own: LongInt): LongInt;
  begin
    if Partial.Has[Index] then
      Result := Partial.Parts[Index]
    else
      Result := Own;
  end;

begin
  Result := Create(Part(0, Hour), Part(1, Minute), Part(2, Second), Part(3, Millisecond), Part(4, Microsecond),
    Part(5, Nanosecond), Overflow);
end;

function TIsoTime.Fraction: LongInt;
begin
  Result := Millisecond * 1000000 + Microsecond * 1000 + Nanosecond;
end;

function TIsoTime.ToNanoseconds: Int64;
begin
  Result := (Int64(Hour) * 3600 + Minute * 60 + Second) * 1000000000 + Fraction;
end;

function TIsoTime.DifferenceTo(const Other: TIsoTime): TTimeDuration;
begin
  Result.Ns := Other.ToNanoseconds - ToNanoseconds;
end;

function TIsoTime.Round(const Options: TRoundingOptions; out Days: Int64): TIsoTime;
var
  Whole: TIsoTime;
  Quantity, Rounded: Int64;
begin
  { the units above keep what they are, and what the others are is rounded }
  Whole := kMidnight;
  if Options.SmallestUnit < TUnit.kHour then
    Whole.Hour := Hour;
  if Options.SmallestUnit < TUnit.kMinute then
    Whole.Minute := Minute;
  if Options.SmallestUnit < TUnit.kSecond then
    Whole.Second := Second;
  if Options.SmallestUnit < TUnit.kMillisecond then
    Whole.Millisecond := Millisecond;
  if Options.SmallestUnit < TUnit.kMicrosecond then
    Whole.Microsecond := Microsecond;
  Quantity := ToNanoseconds - Whole.ToNanoseconds;
  Rounded := RoundToIncrement(Quantity, Options.Length, Options.RoundingMode).ToInt64;
  Result := Whole.Add(TTimeDuration.Difference(Rounded, 0), Days);
end;

function TIsoTime.Add(const Time: TTimeDuration; out Days: Int64): TIsoTime;
begin
  Result := Balance(Hour, Minute, Second + Time.Seconds, Millisecond, Microsecond, Int64(Nanosecond) + Time.Subseconds,
    Days);
end;

{ --- TIsoDateTime --- }

class function TIsoDateTime.Unchecked(const Date: TIsoDate; const Time: TIsoTime): TIsoDateTime;
begin
  Result.Date := Date;
  Result.Time := Time;
end;

class function TIsoDateTime.Create(const Date: TIsoDate; const Time: TIsoTime): TIsoDateTime;
begin
  Result := Unchecked(Date, Time);
  Result.CheckWithinLimits;
end;

function TIsoDateTime.IsWithinLimits: Boolean;
begin
  Result := (Abs(Date.ToEpochDays) <= kMaxEpochDays) and (ToNanoseconds.Abs < kMaxInstant + kNsPerDay);
end;

procedure TIsoDateTime.CheckWithinLimits;
begin
  if not IsWithinLimits then
    FailRange('IsoDateTime not within a valid range.');
end;

class function TIsoDateTime.FromEpoch(const Ns: TInt128; Offset: Int64): TIsoDateTime;
var
  Local, Days: TInt128;
  Rest: Int64;
begin
  Local := Ns + Offset;
  Days := Local.DivEuclid(kNsPerDay);
  Result.Date := TIsoDate.FromEpochDays(Days.ToInt64);
  Result.Time := kMidnight.Add(TTimeDuration.Difference(Local, Days * kNsPerDay), Rest);
end;

class function TIsoDateTime.Balance(Year, Month, Day: LongInt; Hour, Minute, Second, Millisecond: Int64;
  const Microsecond, Nanosecond: TInt128): TIsoDateTime;
var
  Days: Int64;
begin
  Result.Time := TIsoTime.Balance(Hour, Minute, Second, Millisecond, Microsecond, Nanosecond, Days);
  Result.Date := TIsoDate.Balance(Year, Month, Day + LongInt(Days));
end;

function TIsoDateTime.ToNanoseconds: TInt128;
begin
  Result := Date.ToNanoseconds + Time.ToNanoseconds;
end;

function TIsoDateTime.Round(const Options: TRoundingOptions): TIsoDateTime;
var
  Days: Int64;
begin
  Result.Time := Time.Round(Options, Days);
  Result.Date := TIsoDate.TryBalance(Date.Year, Date.Month, Date.Day + Days);
  Result.CheckWithinLimits;
end;

function TIsoDateTime.Compare(const Other: TIsoDateTime): LongInt;
begin
  Result := Date.Compare(Other.Date);
  if Result = 0 then
    Result := Other.Time.DifferenceTo(Time).Sign;
end;

end.
