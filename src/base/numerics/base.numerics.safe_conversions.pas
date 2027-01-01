{ base.numerics.safe_conversions - from one kind of number to another, where the
  value may not fit. Ported from base/numerics/safe_conversions.h and its
  _impl.h, wrapping_math.h and angle_conversions.h, Chromium 150.0.7871.323.
  Copyright 2014 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The kind to convert to is a parameter as in the original:
    checked_cast<LongInt>(X). What it comes from is Int64, QWord or Double.
  - strict_cast and StrictNumeric are not here. They let the compiler refuse
    what might not fit, for which Free Pascal has warnings.
  - saturated_cast always gives the ends of the range, and 0 for NaN; the
    original can be given other values. }
unit base.numerics.safe_conversions;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

type
  { any whole number from -(2^64 - 1) to 2^64 - 1. 0 is never negative }
  TWideNumber = record
    { below 0? Then Magnitude is how far }
    Negative: Boolean;
    Magnitude: QWord;
  end;

function Wide(A: Int64): TWideNumber; overload; inline;
function Wide(A: QWord): TWideNumber; overload; inline;

{ in all of these T is a whole number of any size }
function IsValueInRangeForNumericType<T>(A: Int64): Boolean; overload;
function IsValueInRangeForNumericType<T>(A: QWord): Boolean; overload;
function IsValueInRangeForNumericType<T>(A: Double): Boolean; overload;
function IsValueInRangeForNumericType<T>(const A: TWideNumber): Boolean; overload;

{ ends the program if it does not fit }
function checked_cast<T>(A: Int64): T; overload;
function checked_cast<T>(A: QWord): T; overload;
function checked_cast<T>(A: Double): T; overload;

{ the nearest that fits }
function saturated_cast<T>(A: Int64): T; overload;
function saturated_cast<T>(A: QWord): T; overload;
function saturated_cast<T>(A: Double): T; overload;
function saturated_cast<T>(const A: TWideNumber): T; overload;
{ infinity, if it is too large }
function saturated_cast_float(A: Double): Single;

{ To whole numbers, down, up, and to the nearest, where a half goes away from 0 }
function ClampFloor<T>(A: Double): T; overload;
function ClampCeil<T>(A: Double): T; overload;
function ClampRound<T>(A: Double): T; overload;
function ClampFloor(A: Double): LongInt; overload;
function ClampCeil(A: Double): LongInt; overload;
function ClampRound(A: Double): LongInt; overload;

{ the same without changing the kind }
function FloorOf(A: Double): Double;
function CeilOf(A: Double): Double;
function RoundOf(A: Double): Double;
{ only for what is known to fit; without what is behind the point }
function TruncateTo<T>(A: Double): T;

{ also right for the smallest number }
function SafeUnsignedAbs(A: Int64): QWord; inline;

{ they start again at the other end }
function WrappingAdd<T>(A, B: T): T;
function WrappingSub<T>(A, B: T): T;

function DegToRad(Deg: Double): Double; inline;
function RadToDeg(Rad: Double): Double; inline;

{ of T: how many bits, whether it has a sign, and the ends of its range }
function IntegerBitsPlusSign<T>: LongInt; inline;
function IsSignedType<T>: Boolean; inline;
{ the smallest that a T can be, and the largest }
function LowestOf<T>: T;
function HighestOf<T>: T;

implementation

uses base.strings.string_view;

function IntegerBitsPlusSign<T>: LongInt;
begin
  { the sign is one of the bits }
  Result := SizeOf(T) * 8;
end;

function IsSignedType<T>: Boolean;
begin
  { without a sign, -1 is the largest number there is }
  Result := T(-1) < T(0);
end;

function LowestOf<T>: T;
begin
  { 0 for those without a sign }
  Result := T(QWord(Ord(T(-1) < T(0))) shl (SizeOf(T) * 8 - 1));
end;

function HighestOf<T>: T;
begin
  { all bits, without the one of the sign }
  Result := T(High(QWord) shr (64 - SizeOf(T) * 8 + Ord(T(-1) < T(0))));
end;

function Wide(A: Int64): TWideNumber;
begin
  Result.Negative := A < 0;
  { 0 minus it, as a number without a sign, is right for the smallest Int64 too,
    whose size no Int64 can have }
  if A < 0 then Result.Magnitude := 0 - QWord(A) else Result.Magnitude := QWord(A);
end;

function Wide(A: QWord): TWideNumber;
begin
  Result.Negative := False;
  Result.Magnitude := A;
end;

{ --------------------------------------------------- does it fit? --- }

function IsValueInRangeForNumericType<T>(const A: TWideNumber): Boolean;
var Limit: QWord; IsSigned: Boolean;
begin
  { in a variable, or the compiler warns that it is known already }
  IsSigned := T(-1) < T(0);
  if IsSigned then
  begin
    { below 0 there is one number more than above: -128 to 127 for 8 bits }
    Limit := QWord(1) shl (SizeOf(T) * 8 - 1);
    if A.Negative then Result := A.Magnitude <= Limit else Result := A.Magnitude < Limit;
  end
  else
  begin
    Limit := High(QWord) shr (64 - SizeOf(T) * 8);
    Result := not A.Negative and (A.Magnitude <= Limit);
  end;
end;

function IsValueInRangeForNumericType<T>(A: Int64): Boolean;
begin
  Result := IsValueInRangeForNumericType<T>(Wide(A));
end;

function IsValueInRangeForNumericType<T>(A: QWord): Boolean;
begin
  Result := IsValueInRangeForNumericType<T>(Wide(A));
end;

function IsValueInRangeForNumericType<T>(A: Double): Boolean;
var Limit: Double;
begin
  { what is behind the point does not count, so -0.9 fits everywhere }
  if A < 0 then A := CeilOf(A) else A := FloorOf(A);
  { the first power of 2 that is too large }
  Limit := 2.0 * Double(Int64(1) shl (SizeOf(T) * 8 - 2)) * (2 - Ord(T(-1) < T(0)));
  { for one without a sign the lower limit is 0. A NaN is in no range, as no
    comparison with it is true }
  Result := (A < Limit) and (A >= -Limit * Ord(T(-1) < T(0)));
end;

{ --------------------------------------------------------- casts --- }

function checked_cast<T>(A: Int64): T;
begin
  CHECK(IsValueInRangeForNumericType<T>(A));
  { it fits, so nothing is lost by cutting the bits off }
  Result := T(A);
end;

function checked_cast<T>(A: QWord): T;
begin
  CHECK(IsValueInRangeForNumericType<T>(A));
  Result := T(A);
end;

function TruncateTo<T>(A: Double): T;
begin
  { Trunc gives an Int64 }
  if A >= 9223372036854775808.0 then Result := T(QWord(Trunc(A - 9223372036854775808.0)) + QWord(1) shl 63)
  else Result := T(Trunc(A));
end;

function checked_cast<T>(A: Double): T;
begin
  CHECK(IsValueInRangeForNumericType<T>(A));
  Result := TruncateTo<T>(A);
end;

function saturated_cast<T>(const A: TWideNumber): T;
begin
  { the end of the range on its own side }
  if not IsValueInRangeForNumericType<T>(A) then
    if A.Negative then Result := LowestOf<T> else Result := HighestOf<T>
  { the bits of the negative number, of which T keeps the lowest }
  else if A.Negative then Result := T(0 - A.Magnitude)
  else Result := T(A.Magnitude);
end;

function saturated_cast<T>(A: Int64): T;
begin
  Result := saturated_cast<T>(Wide(A));
end;

function saturated_cast<T>(A: QWord): T;
begin
  Result := saturated_cast<T>(Wide(A));
end;

function saturated_cast<T>(A: Double): T;
begin
  { a NaN is the only number that is not the same as itself }
  if A <> A then Result := T(0)
  else if IsValueInRangeForNumericType<T>(A) then Result := TruncateTo<T>(A)
  else if A < 0 then Result := LowestOf<T>
  else Result := HighestOf<T>;
end;

function saturated_cast_float(A: Double): Single;
begin
  { a Single has a larger step and a smaller range; what is beyond it becomes
    infinity }
  Result := A;
end;

{ ---------------------------------------------------- whole numbers --- }

{ from here on a Double has nothing behind the point }
function HasNoFraction(A: Double): Boolean; inline;
begin
  { 2^52. Written with "not", so that it is also True for NaN }
  Result := not (Abs(A) < 4503599627370496.0);
end;

function FloorOf(A: Double): Double;
begin
  if HasNoFraction(A) then Exit(A);
  { Trunc goes towards 0, which is up for a negative number }
  Result := Trunc(A);
  if Result > A then Result := Result - 1;
end;

function CeilOf(A: Double): Double;
begin
  if HasNoFraction(A) then Exit(A);
  Result := Trunc(A);
  if Result < A then Result := Result + 1;
end;

function RoundOf(A: Double): Double;
begin
  if HasNoFraction(A) then Exit(A);
  Result := Trunc(A);
  { how much Trunc took away }
  if Abs(A - Result) >= 0.5 then
    if A < 0 then Result := Result - 1 else Result := Result + 1;
end;

function ClampFloor<T>(A: Double): T;
begin
  { first the whole number, and then what fits }
  Result := saturated_cast<T>(FloorOf(A));
end;

function ClampCeil<T>(A: Double): T;
begin
  Result := saturated_cast<T>(CeilOf(A));
end;

function ClampRound<T>(A: Double): T;
begin
  Result := saturated_cast<T>(RoundOf(A));
end;

{ as LongInt, which is what is needed most }
function ClampFloor(A: Double): LongInt;
begin
  Result := saturated_cast<LongInt>(FloorOf(A));
end;

function ClampCeil(A: Double): LongInt;
begin
  Result := saturated_cast<LongInt>(CeilOf(A));
end;

function ClampRound(A: Double): LongInt;
begin
  Result := saturated_cast<LongInt>(RoundOf(A));
end;

{ ------------------------------------------------------------ others --- }

function SafeUnsignedAbs(A: Int64): QWord;
begin
  { as in Wide }
  if A < 0 then Result := 0 - QWord(A) else Result := QWord(A);
end;

function WrappingAdd<T>(A, B: T): T;
begin
  { calculated with 64 bits, of which T keeps the lowest }
  Result := T(QWord(A) + QWord(B));
end;

function WrappingSub<T>(A, B: T): T;
begin
  Result := T(QWord(A) - QWord(B));
end;

function DegToRad(Deg: Double): Double;
begin
  Result := Deg * Pi / 180;
end;

function RadToDeg(Rad: Double): Double;
begin
  Result := Rad * 180 / Pi;
end;

end.
