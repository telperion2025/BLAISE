{ temporal_rs.duration - lengths of time, as Temporal keeps them. After temporal_rs 0.2.3's builtins/core/duration.rs,
  duration/date.rs, duration/normalized.rs and primitive.rs. Copyright (c) the temporal_rs developers. Pascal version
  copyright (c) 2026 Andrew Christison. MIT licence, see licences/temporal_rs.txt.
  What needs a calendar is in temporal_rs.builtins. }
unit temporal_rs.duration;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  temporal_rs.int128, temporal_rs.options;

type
  TDateDuration = record
    Years, Months, Weeks, Days: Int64;
    { which must all have the same sign and be within the limits }
    class function Create(Years, Months, Weeks, Days: Int64): TDateDuration; static;
    class function Unchecked(Years, Months, Weeks, Days: Int64): TDateDuration; static;
    { -1, 0 or 1 }
    function Sign: LongInt;
    function Negated: TDateDuration;
  end;

  { of nanoseconds, at most 2^53 seconds }
  TTimeDuration = record
    Ns: TInt128;
    class function FromComponents(Hours, Minutes, Seconds, Milliseconds: Int64; const Microseconds,
      Nanoseconds: TInt128): TTimeDuration; static;
    { fails if it is too much }
    class function Checked(const Ns: TInt128; Message: PAnsiChar): TTimeDuration; static;
    class function Difference(const A, B: TInt128): TTimeDuration; static;
    function AddDays(Days: Int64): TTimeDuration;
    function Add(const Other: TInt128): TTimeDuration;
    function Subtract(const Other: TTimeDuration): TTimeDuration;
    function Sign: LongInt;
    function Seconds: Int64;
    function Subseconds: LongInt;
    function Round(const Length: TInt128; Mode: TRoundingMode): TTimeDuration;
    { as many of Unit_, with a fraction }
    function Total(Unit_: TUnit): Double;
    function RoundToDays(Increment: LongInt; Mode: TRoundingMode): Int64;
  end;

  TInternalDuration = record
    Date: TDateDuration;
    Time: TTimeDuration;
    { their signs must agree }
    class function Create(const Date: TDateDuration; const Time: TTimeDuration): TInternalDuration; static;
    class function Combine(const Date: TDateDuration; const Time: TTimeDuration): TInternalDuration; static;
    class function FromDate(const Date: TDateDuration): TInternalDuration; static;
    function Sign: LongInt;
    function ToDateDurationWithoutTime: TDateDuration;
  end;

  { None of them has a sign which another one has not }
  TDuration = record
    Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds: Int64;
    Microseconds, Nanoseconds: TInt128;
    class function Create(Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds: Int64;
      const Microseconds, Nanoseconds: TInt128): TDuration; static;
    class function FromInternal(const Record_: TInternalDuration; LargestUnit: TUnit): TDuration; static;
    class function FromDate(const Date: TDateDuration): TDuration; static;
    { the parts from years to nanoseconds }
    function PartSign(Index: LongInt): LongInt;
    function Sign: LongInt;
    function Negated: TDuration;
    function Abs: TDuration;
    function Date: TDateDuration;
    { without the days }
    function Time: TTimeDuration;
    function ToInternal: TInternalDuration;
    function ToInternalWith24HourDays: TInternalDuration;
    { the largest one which is not 0, or nanoseconds }
    function DefaultLargestUnit: TUnit;
    function Add(const Other: TDuration): TDuration;
    function Subtract(const Other: TDuration): TDuration;
    { hours below 24 and so on }
    function IsTimeWithinRange: Boolean;
    function Equals(const Other: TDuration): Boolean;
  end;

const
  kZeroTime: TTimeDuration = (Ns: (Lo: 0; Hi: 0));

function ZeroDateDuration: TDateDuration;
{ without rounding twice }
function DivideToDouble(const Numerator: TInt128; Denominator: Double): Double;
{ less than 2^32 years, months and weeks, less than 2^53 seconds of the others, and only one sign }
function IsValidDuration(Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds: Int64;
  const Microseconds, Nanoseconds: TInt128): Boolean;

implementation

const
  { 2^53 * 10^9 - 1 }
  kMaxTimeDuration: TInt128 = (Lo: QWord($3FFFFFFFFFFFFFFF); Hi: 488281);

function SignOf(X: Int64): LongInt; inline;
begin
  Result := Ord(X > 0) - Ord(X < 0);
end;

{ --- TDateDuration --- }

class function TDateDuration.Unchecked(Years, Months, Weeks, Days: Int64): TDateDuration;
begin
  Result.Years := Years;
  Result.Months := Months;
  Result.Weeks := Weeks;
  Result.Days := Days;
end;

class function TDateDuration.Create(Years, Months, Weeks, Days: Int64): TDateDuration;
begin
  if not IsValidDuration(Years, Months, Weeks, Days, 0, 0, 0, 0, 0, 0) then
    FailRange('Invalid DateDuration.');
  Result := Unchecked(Years, Months, Weeks, Days);
end;

function ZeroDateDuration: TDateDuration;
begin
  Result := TDateDuration.Unchecked(0, 0, 0, 0);
end;

function TDateDuration.Sign: LongInt;
begin
  { the first part that is not 0 has the sign of all }
  Result := SignOf(Years);
  if Result = 0 then
    Result := SignOf(Months);
  if Result = 0 then
    Result := SignOf(Weeks);
  if Result = 0 then
    Result := SignOf(Days);
end;

function TDateDuration.Negated: TDateDuration;
begin
  Result := Unchecked(-Years, -Months, -Weeks, -Days);
end;

{ --- TTimeDuration --- }

class function TTimeDuration.FromComponents(Hours, Minutes, Seconds, Milliseconds: Int64; const Microseconds,
  Nanoseconds: TInt128): TTimeDuration;
begin
  { all in nanoseconds }
  Result.Ns := TInt128(Hours) * 3600000000000 + TInt128(Minutes) * 60000000000 + TInt128(Seconds) * 1000000000 +
    TInt128(Milliseconds) * 1000000 + Microseconds * 1000 + Nanoseconds;
end;

class function TTimeDuration.Checked(const Ns: TInt128; Message: PAnsiChar): TTimeDuration;
begin
  { as far from 0 as it may be, on either side }
  if Ns.Abs > kMaxTimeDuration then
    FailRange(Message);
  Result.Ns := Ns;
end;

const
  kExceeds = 'TimeDuration exceeds maxTimeDuration.';

class function TTimeDuration.Difference(const A, B: TInt128): TTimeDuration;
begin
  Result := Checked(A - B, kExceeds);
end;

function TTimeDuration.AddDays(Days: Int64): TTimeDuration;
begin
  Result := Checked(Ns + TInt128(Days) * kNsPerDay, 'SubtractTimeDuration exceeded a valid Duration range.');
end;

function TTimeDuration.Add(const Other: TInt128): TTimeDuration;
begin
  Result := Checked(Ns + Other, kExceeds);
end;

function TTimeDuration.Subtract(const Other: TTimeDuration): TTimeDuration;
begin
  Result := Checked(Ns - Other.Ns, 'SubtractTimeDuration exceeded a valid TimeDuration range.');
end;

function TTimeDuration.Sign: LongInt;
begin
  Result := Ns.Sign;
end;

function TTimeDuration.Seconds: Int64;
begin
  Result := (Ns div 1000000000).ToInt64;
end;

function TTimeDuration.Subseconds: LongInt;
begin
  Result := LongInt((Ns mod 1000000000).ToInt64);
end;

function TTimeDuration.Round(const Length: TInt128; Mode: TRoundingMode): TTimeDuration;
begin
  Result := Checked(RoundToIncrement(Ns, Length, Mode), kExceeds);
end;

function TTimeDuration.Total(Unit_: TUnit): Double;
begin
  { months and years have no fixed length }
  TemporalAssert(NanosecondsOf(Unit_) <> 0);
  Result := DivideToDouble(Ns, NanosecondsOf(Unit_));
end;

function TTimeDuration.RoundToDays(Increment: LongInt; Mode: TRoundingMode): Int64;
begin
  Result := (RoundToIncrement(Ns, TInt128(Increment) * kNsPerDay, Mode) div kNsPerDay).ToInt64;
end;

{ A * B - Product, which is a Double too }
function ProductError(A, B, Product: Double): Double;
const
  kSplitter = 134217729.0;
var
  AHigh, ALow, BHigh, BLow, T: Double;
begin
  { each factor is split into two halves, whose products are exact }
  T := A * kSplitter;
  AHigh := T - (T - A);
  ALow := A - AHigh;
  T := B * kSplitter;
  BHigh := T - (T - B);
  BLow := B - BHigh;
  { what the four products have more than the rounded one }
  T := AHigh * BHigh - Product;
  T := T + AHigh * BLow;
  T := T + ALow * BHigh;
  Result := T + ALow * BLow;
end;

function DivideToDouble(const Numerator: TInt128; Denominator: Double): Double;
var
  High_, Low_, Q0, Product, Sum, One, Two, Error: Double;
begin
  High_ := Numerator.ToDouble;
  { nothing to divide }
  if Denominator = 1 then
    Exit(High_);
  { it is exact as a Double, so it is rounded only once }
  if Numerator.Abs < (Int64(1) shl 53 - 1) then
    Exit(High_ / Denominator);
  { with two Doubles, of which the second is what the first lacks }
  Low_ := (Numerator - TInt128.FromDouble(High_)).ToDouble;
  Q0 := High_ / Denominator;
  Product := Q0 * Denominator;
  Sum := High_ - Product;
  One := Sum - High_;
  Two := Sum + Product;
  Error := (High_ - Two) + (-Product - One) + Low_ - ProductError(Q0, Denominator, Product);
  Result := Q0 + (Sum + Error) / Denominator;
end;

{ --- TInternalDuration --- }

class function TInternalDuration.Combine(const Date: TDateDuration; const Time: TTimeDuration): TInternalDuration;
begin
  Result.Date := Date;
  Result.Time := Time;
end;

class function TInternalDuration.Create(const Date: TDateDuration; const Time: TTimeDuration): TInternalDuration;
begin
  { one of them forward and the other back }
  if Date.Sign * Time.Sign < 0 then
    FailRange('DateDuration and TimeDuration must agree if both are not zero.');
  Result := Combine(Date, Time);
end;

class function TInternalDuration.FromDate(const Date: TDateDuration): TInternalDuration;
begin
  Result := Combine(Date, kZeroTime);
end;

function TInternalDuration.Sign: LongInt;
begin
  Result := Date.Sign;
  if Result = 0 then
    Result := Time.Sign;
end;

function TInternalDuration.ToDateDurationWithoutTime: TDateDuration;
begin
  { only whole days are left of the time }
  Result := TDateDuration.Create(Date.Years, Date.Months, Date.Weeks, (Time.Ns div kNsPerDay).ToInt64);
end;

{ --- TDuration --- }

function IsValidDuration(Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds: Int64;
  const Microseconds, Nanoseconds: TInt128): Boolean;
const
  { more than this is too much, and less is no problem in what follows }
  kLimit: TInt128 = (Lo: 0; Hi: 1 shl 26);
  kMax32 = Int64($FFFFFFFF);
var
  Signs: array[Boolean] of Boolean;

  { which signs there are }
  procedure AddSign(Sign: LongInt);
  begin
    if Sign <> 0 then
      Signs[Sign > 0] := True;
  end;

  { far away from where 128 bits end }
  function IsBelow(const X: TInt128): Boolean;
  begin
    Result := (X > -kLimit) and (X < kLimit);
  end;

  { as JavaScript would have it, which knows only Doubles }
  function Rounded(X: Int64): TInt128;
  begin
    Result := TInt128.FromDouble(X);
  end;

var
  Total: TInt128;
begin
  { none has been seen yet }
  Signs[False] := False;
  Signs[True] := False;
  AddSign(SignOf(Years));
  AddSign(SignOf(Months));
  AddSign(SignOf(Weeks));
  AddSign(SignOf(Days));
  AddSign(SignOf(Hours));
  AddSign(SignOf(Minutes));
  AddSign(SignOf(Seconds));
  AddSign(SignOf(Milliseconds));
  AddSign(Microseconds.Sign);
  AddSign(Nanoseconds.Sign);
  { some parts go forward and others back }
  if Signs[False] and Signs[True] then
    Exit(False);
  { as many years, months and weeks as 32 bits can count }
  if (Years > kMax32) or (Years < -kMax32) or (Months > kMax32) or (Months < -kMax32) or (Weeks > kMax32) or
    (Weeks < -kMax32) then
    Exit(False);
  if not IsBelow(Microseconds) or not IsBelow(Nanoseconds) then
    Exit(False);
  { the rest together, in nanoseconds }
  Total := TInt128(Days) * kNsPerDay + TInt128(Hours) * 3600000000000 + TInt128(Minutes) * 60000000000 +
    Rounded(Seconds) * 1000000000 + Rounded(Milliseconds) * 1000000 +
    TInt128.FromDouble(Microseconds.ToDouble) * 1000 + TInt128.FromDouble(Nanoseconds.ToDouble);
  Result := Total.Abs <= kMaxTimeDuration;
end;

class function TDuration.Create(Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds: Int64;
  const Microseconds, Nanoseconds: TInt128): TDuration;
begin
  if not IsValidDuration(Years, Months, Weeks, Days, Hours, Minutes, Seconds, Milliseconds, Microseconds,
    Nanoseconds) then
    FailRange(kDurationNotValid);
  Result.Years := Years;
  Result.Months := Months;
  Result.Weeks := Weeks;
  Result.Days := Days;
  Result.Hours := Hours;
  Result.Minutes := Minutes;
  Result.Seconds := Seconds;
  { JavaScript gets these as Numbers, and must not find out that more was known }
  Result.Milliseconds := TInt128.FromDouble(Milliseconds).ToInt64;
  Result.Microseconds := TInt128.FromDouble(Microseconds.ToDouble);
  Result.Nanoseconds := TInt128.FromDouble(Nanoseconds.ToDouble);
end;

class function TDuration.FromInternal(const Record_: TInternalDuration; LargestUnit: TUnit): TDuration;
var
  Days, Hours, Minutes, Seconds, Milliseconds: Int64;
  Microseconds, Nanoseconds, Rest: TInt128;

  { what is in Rest, which counts units of the size below, in units that are Size of those. The rest is left in Less }
  function Next(out Less: TInt128; Size: LongInt; Unit_: TUnit): Boolean;
  begin
    Result := LargestUnit >= Unit_;
    Less := Rest;
    Rest := 0;
    { units above the largest are not filled: all stays in the one below }
    if Result then
    begin
      Rest := Less div Size;
      Less := Less - Rest * Size;
    end;
  end;

  function Next64(Size: LongInt; Unit_: TUnit): Int64;
  var
    Less: TInt128;
  begin
    Next(Less, Size, Unit_);
    Result := Less.ToInt64;
  end;

begin
  { from the smallest unit up, as far as the largest one goes }
  Rest := Record_.Time.Ns;
  Next(Nanoseconds, 1000, TUnit.kMicrosecond);
  Next(Microseconds, 1000, TUnit.kMillisecond);
  Milliseconds := Next64(1000, TUnit.kSecond);
  Seconds := Next64(60, TUnit.kMinute);
  Minutes := Next64(60, TUnit.kHour);
  Hours := Next64(24, TUnit.kDay);
  Days := Rest.ToInt64;
  { what is left are whole days }
  Result := Create(Record_.Date.Years, Record_.Date.Months, Record_.Date.Weeks, Record_.Date.Days + Days, Hours,
    Minutes, Seconds, Milliseconds, Microseconds, Nanoseconds);
end;

class function TDuration.FromDate(const Date: TDateDuration): TDuration;
begin
  Result.Years := Date.Years;
  Result.Months := Date.Months;
  Result.Weeks := Date.Weeks;
  Result.Days := Date.Days;
  Result.Hours := 0;
  Result.Minutes := 0;
  Result.Seconds := 0;
  Result.Milliseconds := 0;
  Result.Microseconds := 0;
  Result.Nanoseconds := 0;
end;

function TDuration.PartSign(Index: LongInt): LongInt;
begin
  case Index of
    0: Result := SignOf(Years);
    1: Result := SignOf(Months);
    2: Result := SignOf(Weeks);
    3: Result := SignOf(Days);
    4: Result := SignOf(Hours);
    5: Result := SignOf(Minutes);
    6: Result := SignOf(Seconds);
    7: Result := SignOf(Milliseconds);
    8: Result := Microseconds.Sign;
  else
    Result := Nanoseconds.Sign;
  end;
end;

function TDuration.Sign: LongInt;
var
  I: LongInt;
begin
  for I := 0 to 9 do
  begin
    Result := PartSign(I);
    if Result <> 0 then
      Exit;
  end;
end;

function TDuration.Negated: TDuration;
begin
  Result.Years := -Years;
  Result.Months := -Months;
  Result.Weeks := -Weeks;
  Result.Days := -Days;
  Result.Hours := -Hours;
  Result.Minutes := -Minutes;
  Result.Seconds := -Seconds;
  Result.Milliseconds := -Milliseconds;
  Result.Microseconds := -Microseconds;
  Result.Nanoseconds := -Nanoseconds;
end;

function TDuration.Abs: TDuration;
begin
  if Sign < 0 then
    Result := Negated
  else
    Result := Self;
end;

function TDuration.Date: TDateDuration;
begin
  Result := TDateDuration.Unchecked(Years, Months, Weeks, Days);
end;

function TDuration.Time: TTimeDuration;
begin
  Result := TTimeDuration.FromComponents(Hours, Minutes, Seconds, Milliseconds, Microseconds, Nanoseconds);
end;

function TDuration.ToInternal: TInternalDuration;
begin
  Result := TInternalDuration.Combine(Date, Time);
end;

function TDuration.ToInternalWith24HourDays: TInternalDuration;
begin
  Result := TInternalDuration.Create(TDateDuration.Unchecked(Years, Months, Weeks, 0), Time.AddDays(Days));
end;

function TDuration.DefaultLargestUnit: TUnit;
var
  I: LongInt;
begin
  { from years down, in the order of the units }
  for I := 0 to 9 do
    if PartSign(I) <> 0 then
      Exit(TUnit(Ord(TUnit.kYear) - I));
  Result := TUnit.kNanosecond;
end;

function TDuration.Add(const Other: TDuration): TDuration;
var
  Largest: TUnit;
begin
  Largest := LargerUnit(DefaultLargestUnit, Other.DefaultLargestUnit);
  { without a date nobody knows how long a month is }
  if IsCalendarUnit(Largest) then
    FailRange('Largest unit cannot be a calendar unit when adding two durations.');
  Result := FromInternal(TInternalDuration.Combine(ZeroDateDuration,
    { as if every day had 24 hours }
    ToInternalWith24HourDays.Time.Add(Other.ToInternalWith24HourDays.Time.Ns)), Largest);
end;

function TDuration.Subtract(const Other: TDuration): TDuration;
begin
  Result := Add(Other.Negated);
end;

function TDuration.IsTimeWithinRange: Boolean;
var
  A: TDuration;
begin
  A := Abs;
  Result := (A.Hours < 24) and (A.Minutes < 60) and (A.Seconds < 60) and (A.Milliseconds < 1000) and
    (A.Microseconds < 1000) and (A.Nanoseconds < 1000);
end;

function TDuration.Equals(const Other: TDuration): Boolean;
begin
  Result := (Years = Other.Years) and (Months = Other.Months) and (Weeks = Other.Weeks) and (Days = Other.Days) and
    (Hours = Other.Hours) and (Minutes = Other.Minutes) and (Seconds = Other.Seconds) and
    (Milliseconds = Other.Milliseconds) and (Microseconds = Other.Microseconds) and
    (Nanoseconds = Other.Nanoseconds);
end;

end.
