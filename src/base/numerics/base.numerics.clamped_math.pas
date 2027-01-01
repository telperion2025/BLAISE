{ base.numerics.clamped_math - numbers that stop at the end of their range
  instead of starting again at the other. Ported from what is used of
  base/numerics/clamped_math.h, safe_conversions.h and their _impl.h, Chromium
  150.0.7871.323. Copyright 2017 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The functions are for Int64 and Double only.
  - A result of TClampedNumeric has the same kind as the number it comes from,
    also if the other number is of a wider kind. In the original it has the
    wider one. Numbers with a point are not here; they have infinity. }
unit base.numerics.clamped_math;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$scopedenums on}
{ whether T has a sign is known when it is compiled }
{$warn 6018 off}

interface

uses base.numerics.safe_conversions;

type
  { T is a whole number of any size }
  TClampedNumeric<T> = record
  private
    { always a number that is right, or an end of the range }
    FValue: T;
    { the value with a sign and 64 bits, in which everything is calculated }
    function Wide: TWideNumber; inline;
  public
    { a new one is 0 }
    class operator Initialize(var X: TClampedNumeric<T>);
    { what does not fit becomes the nearest that does }
    class operator Implicit(A: Int64): TClampedNumeric<T>;
    class operator Implicit(A: QWord): TClampedNumeric<T>;
    class operator Implicit(A: Double): TClampedNumeric<T>;
    { the number itself }
    function RawValue: T; inline;
    { the largest number, for the smallest one with a sign }
    function Abs: TClampedNumeric<T>;
    function Max(const B: TClampedNumeric<T>): TClampedNumeric<T>;
    function Min(const B: TClampedNumeric<T>): TClampedNumeric<T>;
    { For each of these there are four: with two clamped numbers, or with a
      plain one on either side. The result stops at the end of the range }
    class operator Add(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Add(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator Add(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
    class operator Add(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Subtract(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Subtract(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator Subtract(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
    class operator Subtract(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Multiply(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Multiply(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator Multiply(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
    class operator Multiply(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator IntDivide(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator IntDivide(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator IntDivide(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
    class operator IntDivide(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Modulus(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Modulus(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator Modulus(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
    class operator Modulus(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
    { of B only as many bits count as A has }
    class operator BitwiseAnd(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator BitwiseAnd(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator BitwiseOr(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator BitwiseOr(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    class operator BitwiseXor(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator BitwiseXor(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
    { 0 stays 0; anything else stops at the end of the range on its side }
    class operator LeftShift(const A: TClampedNumeric<T>; Shift: LongWord): TClampedNumeric<T>;
    { by more bits than there are it is 0, or -1 for a negative number }
    class operator RightShift(const A: TClampedNumeric<T>; Shift: LongWord): TClampedNumeric<T>;
    { all bits the other way round }
    class operator LogicalNot(const A: TClampedNumeric<T>): TClampedNumeric<T>;
    class operator Negative(const A: TClampedNumeric<T>): TClampedNumeric<T>;
  end;

{ where the result does not fit, these stop at the largest or the smallest
  Int64 }
function ClampAdd(A, B: Int64): Int64; inline;
function ClampSub(A, B: Int64): Int64; inline;
function ClampMul(A, B: Int64): Int64; overload;
function ClampMul(A: Int64; B: Double): Int64; overload;
{ by 0 it is the largest number, or the smallest }
function ClampDiv(A, B: Int64): Int64; overload;
function ClampDiv(A: Int64; B: Double): Int64; overload;
{ by 0 it is A }
function ClampMod(A, B: Int64): Int64;
function ClampNeg(A: Int64): Int64; inline;
function ClampAbs(A: Int64): Int64; inline;
{ to the nearest; a half goes away from 0 }
function ClampRound(A: Double): Int64;

{ saturated_cast<int64_t>: without what is behind the point. 0 for what is no number }
function SaturatedInt64(A: Double): Int64;
{ saturated_cast<int> }
function SaturatedInt(A: Int64): LongInt; inline;

implementation

uses base.numerics.checked_math;

{ ------------------------------------------------- TClampedNumeric --- }

function TClampedNumeric<T>.Wide: TWideNumber;
begin
  if T(-1) < T(0) then Result := base.numerics.safe_conversions.Wide(Int64(FValue))
  else Result := base.numerics.safe_conversions.Wide(QWord(FValue));
end;

class operator TClampedNumeric<T>.Initialize(var X: TClampedNumeric<T>);
begin
  X.FValue := T(0);
end;

class operator TClampedNumeric<T>.Implicit(A: Int64): TClampedNumeric<T>;
begin
  Result.FValue := saturated_cast<T>(A);
end;

class operator TClampedNumeric<T>.Implicit(A: QWord): TClampedNumeric<T>;
begin
  Result.FValue := saturated_cast<T>(A);
end;

class operator TClampedNumeric<T>.Implicit(A: Double): TClampedNumeric<T>;
begin
  Result.FValue := saturated_cast<T>(A);
end;

function TClampedNumeric<T>.RawValue: T;
begin
  Result := FValue;
end;

function TClampedNumeric<T>.Abs: TClampedNumeric<T>;
var R: TWideNumber;
begin
  R := Wide;
  R.Negative := False;
  Result.FValue := saturated_cast<T>(R);
end;

function TClampedNumeric<T>.Max(const B: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  if FValue > B.FValue then Result := Self else Result := B;
end;

function TClampedNumeric<T>.Min(const B: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  if FValue < B.FValue then Result := Self else Result := B;
end;

class operator TClampedNumeric<T>.Add(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  { whether it was too large does not matter here: then R is the largest there
    is, and saturated_cast makes the end of the range of it }
  Operate(TWideOperation.Plus, A.Wide, B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Add(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Plus, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Add(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Plus, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Add(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Plus, base.numerics.safe_conversions.Wide(A), B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Subtract(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Minus, A.Wide, B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Subtract(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Minus, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Subtract(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Minus, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Subtract(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Minus, base.numerics.safe_conversions.Wide(A), B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Multiply(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Times, A.Wide, B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Multiply(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Times, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Multiply(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Times, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Multiply(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Times, base.numerics.safe_conversions.Wide(A), B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.IntDivide(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Divided, A.Wide, B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.IntDivide(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Divided, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.IntDivide(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Divided, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.IntDivide(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Divided, base.numerics.safe_conversions.Wide(A), B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Modulus(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Modulo, A.Wide, B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Modulus(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Modulo, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Modulus(const A: TClampedNumeric<T>; B: QWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Modulo, A.Wide, base.numerics.safe_conversions.Wide(B), R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.Modulus(A: Int64; const B: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Modulo, base.numerics.safe_conversions.Wide(A), B.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.BitwiseAnd(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  { with 64 bits; T keeps the lowest of them }
  Result.FValue := T(QWord(A.FValue) and QWord(B.FValue));
end;

class operator TClampedNumeric<T>.BitwiseAnd(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
begin
  Result.FValue := T(QWord(A.FValue) and QWord(B));
end;

class operator TClampedNumeric<T>.BitwiseOr(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  Result.FValue := T(QWord(A.FValue) or QWord(B.FValue));
end;

class operator TClampedNumeric<T>.BitwiseOr(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
begin
  Result.FValue := T(QWord(A.FValue) or QWord(B));
end;

class operator TClampedNumeric<T>.BitwiseXor(const A, B: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  Result.FValue := T(QWord(A.FValue) xor QWord(B.FValue));
end;

class operator TClampedNumeric<T>.BitwiseXor(const A: TClampedNumeric<T>; B: Int64): TClampedNumeric<T>;
begin
  Result.FValue := T(QWord(A.FValue) xor QWord(B));
end;

class operator TClampedNumeric<T>.LeftShift(const A: TClampedNumeric<T>; Shift: LongWord): TClampedNumeric<T>;
var R: TWideNumber;
begin
  R := A.Wide;
  { 0 stays 0 }
  if R.Magnitude <> 0 then
    { divided instead of multiplied, so that the test itself cannot lose bits }
    if (Shift >= 64) or (R.Magnitude > High(QWord) shr Shift) then R.Magnitude := High(QWord)
    else R.Magnitude := R.Magnitude shl Shift;
  Result.FValue := saturated_cast<T>(R);
end;

class operator TClampedNumeric<T>.RightShift(const A: TClampedNumeric<T>; Shift: LongWord): TClampedNumeric<T>;
begin
  { SarInt64 looks only at the lowest 6 bits of Shift }
  if Shift > 63 then Shift := 63;
  { the bits that come in are like the sign }
  if A.Wide.Negative then Result.FValue := T(SarInt64(Int64(A.FValue), Shift))
  else if Shift >= SizeOf(T) * 8 then Result.FValue := T(0)
  else Result.FValue := T(QWord(A.FValue) shr Shift);
end;

class operator TClampedNumeric<T>.LogicalNot(const A: TClampedNumeric<T>): TClampedNumeric<T>;
begin
  Result.FValue := T(not QWord(A.FValue));
end;

class operator TClampedNumeric<T>.Negative(const A: TClampedNumeric<T>): TClampedNumeric<T>;
var R: TWideNumber;
begin
  Operate(TWideOperation.Minus, base.numerics.safe_conversions.Wide(Int64(0)), A.Wide, R);
  Result.FValue := saturated_cast<T>(R);
end;

{ ------------------------------------------------------- functions --- }

function ClampAdd(A, B: Int64): Int64;
begin
  Result := A + B;
  { both have the sign that the sum has not }
  if (A xor Result) and (B xor Result) < 0 then
    if A < 0 then Result := Low(Int64) else Result := High(Int64);
end;

function ClampSub(A, B: Int64): Int64;
begin
  Result := A - B;
  { the signs are different, and the result does not have the one of A }
  if (A xor B) and (A xor Result) < 0 then
    if A < 0 then Result := Low(Int64) else Result := High(Int64);
end;

function Magnitude(A: Int64): QWord; inline;
begin
  if A < 0 then Result := 0 - QWord(A) else Result := QWord(A);
end;

function ClampMul(A, B: Int64): Int64;
var
  X, Y, Most: QWord;
begin
  { most numbers are small, and then the product always fits }
  if (Int64(LongInt(A)) = A) and (Int64(LongInt(B)) = B) then Exit(A * B);
  if (A = 0) or (B = 0) then Exit(0);
  X := Magnitude(A);
  Y := Magnitude(B);
  { how far it may go: one further below 0 }
  Most := QWord(High(Int64));
  if (A < 0) <> (B < 0) then Inc(Most);
  { X * Y > Most, but without overflowing }
  if X > Most div Y then
    if (A < 0) <> (B < 0) then Exit(Low(Int64)) else Exit(High(Int64));
  X := X * Y;
  { back to a number with a sign. It is right for the smallest one too }
  if (A < 0) <> (B < 0) then X := 0 - X;
  Result := Int64(X);
end;

function ClampMul(A: Int64; B: Double): Int64;
begin
  Result := SaturatedInt64(Double(A) * B);
end;

function ClampDiv(A, B: Int64): Int64;
begin
  if B = 0 then
    if A < 0 then Exit(Low(Int64)) else Exit(High(Int64));
  { the smallest number divided by -1 does not fit; the processor of a PC even
    stops the program at it }
  if B = -1 then Exit(ClampNeg(A));
  Result := A div B;
end;

function ClampDiv(A: Int64; B: Double): Int64;
begin
  Result := SaturatedInt64(Double(A) / B);
end;

function ClampMod(A, B: Int64): Int64;
begin
  if B = 0 then Exit(A);
  { for the same reason }
  if B = -1 then Exit(0);
  Result := A mod B;
end;

function ClampNeg(A: Int64): Int64;
begin
  if A = Low(Int64) then Result := High(Int64) else Result := -A;
end;

function ClampAbs(A: Int64): Int64;
begin
  if A < 0 then Result := ClampNeg(A) else Result := A;
end;

function ClampRound(A: Double): Int64;
var
  Whole: Int64;
begin
  Whole := SaturatedInt64(A);
  { there is nothing behind the point from here on }
  if not (Abs(A) < 4503599627370496.0) then Exit(Whole);
  { how much was cut off, towards 0 }
  if Abs(A - Whole) >= 0.5 then
    if A < 0 then Dec(Whole) else Inc(Whole);
  Result := Whole;
end;

function SaturatedInt64(A: Double): Int64;
begin
  { 2^63, the first number that is too large. Trunc must not see those that do
    not fit }
  if A >= 9223372036854775808.0 then Result := High(Int64)
  else if A <= -9223372036854775808.0 then Result := Low(Int64)
  else if A <> A then Result := 0
  else Result := Trunc(A);
end;

function SaturatedInt(A: Int64): LongInt;
begin
  if A > High(LongInt) then Result := High(LongInt)
  else if A < Low(LongInt) then Result := Low(LongInt)
  else Result := A;
end;

end.
