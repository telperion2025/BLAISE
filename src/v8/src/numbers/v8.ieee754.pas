{ v8.ieee754 - functions of numbers, as scripts want them. After Chromium 150's v8/src/numbers/ieee754.* and
  v8/src/base/ieee754.*. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the original calls the functions of a C library. These work with pairs of numbers, so with
  about 105 bits, and round only once. }
unit v8.ieee754;

{$mode delphi}{$H+}{$implicitexceptions off}
{ on Intel's processors the compiler would work with 80 bits otherwise }
{$excessprecision off}{$minfpconstprec 64}

interface

{ X ** Y }
function Pow(X, Y: Double): Double;
{ X % Y, exact, with the sign of X }
function Modulo(X, Y: Double): Double;

function Exp(X: Double): Double;
{ e ** X - 1 }
function Expm1(X: Double): Double;
function Log(X: Double): Double;
{ of 1 + X }
function Log1p(X: Double): Double;
function Log2(X: Double): Double;
function Log10(X: Double): Double;
function Cbrt(X: Double): Double;
function Sin(X: Double): Double;
function Cos(X: Double): Double;
function Tan(X: Double): Double;
function Asin(X: Double): Double;
function Acos(X: Double): Double;
function Atan(X: Double): Double;
function Atan2(Y, X: Double): Double;
function Sinh(X: Double): Double;
function Cosh(X: Double): Double;
function Tanh(X: Double): Double;
function Asinh(X: Double): Double;
function Acosh(X: Double): Double;
function Atanh(X: Double): Double;

implementation

uses
  Math;

{ with two numbers of 53 bits one can calculate with about 105 }
type
  { the sum of the two. Low is at most half of what the last bit of High is worth }
  TPair = record
    High, Low: Double;
  end;

{ pairs hold the parts of a constant that one number cannot have }
const
  { the natural logarithm of 2 }
  kLn2: TPair = (High: 6.93147180559945286e-01; Low: 2.31904681384629956e-17);
  { 2 / pi, as a fraction }
  kTwoOverPi: array[0..39] of LongWord = (
    $A2F9836E, $4E441529, $FC2757D1, $F534DDC0, $DB629599, $3C439041, $FE5163AB, $DEBBC561, $B7246E3A, $424DD2E0,
    $06492EEA, $09D1921C, $FE1DEB1C, $B129A73E, $E88235F5, $2EBB4484, $E99C7026, $B45F7E41, $3991D639, $835339F4,
    $9C845F8B, $BDF9283B, $1FF897FF, $DE05980F, $EF2F118B, $5A0A6D1F, $6D367ECF, $27CB09B7, $4F463F66, $9E5FEA2D,
    $7527BAC7, $EBE5F17B, $3D0739F7, $8A5292EA, $6BFB5FB1, $1F8D5D08, $56033046, $FC7B6BAB, $F0CFBC20, $9AF4361D);
  kPi: TPair = (High: 3.141592653589793; Low: 1.2246467991473532e-16);
  kHalfPi: TPair = (High: 1.5707963267948966; Low: 6.123233995736766e-17);
  kLn10: TPair = (High: 2.302585092994046; Low: -2.1707562233822494e-16);
  kSignBit = QWord($8000000000000000);
  kHiddenBit = QWord($10000000000000);

function Pair(High, Low: Double): TPair; inline;
begin
  Result.High := High;
  Result.Low := Low;
end;

{ the sum with its error, if A is not smaller than B }
function QuickSum(A, B: Double): TPair; inline;
begin
  Result.High := A + B;
  Result.Low := B - (Result.High - A);
end;

{ the same for any two numbers. It takes some steps more }
function Sum(A, B: Double): TPair;
var
  Part: Double;
begin
  Result.High := A + B;
  Part := Result.High - A;
  Result.Low := (A - (Result.High - Part)) + (B - Part);
end;

{ the product with its error. Each number is cut into halves of 26 bits, whose products are exact }
function Product(A, B: Double): TPair;
var
  T, AHigh, ALow, BHigh, BLow: Double;
begin
  { by 2 ** 27 + 1 }
  T := A * 134217728.0 + A;
  AHigh := T - (T - A);
  ALow := A - AHigh;
  T := B * 134217728.0 + B;
  BHigh := T - (T - B);
  BLow := B - BHigh;
  Result.High := A * B;
  { what the rounded product lost }
  Result.Low := ((AHigh * BHigh - Result.High) + AHigh * BLow + ALow * BHigh) + ALow * BLow;
end;

{ the parts are added one by one, and the errors are carried along }
function Add(const A, B: TPair): TPair;
var
  S, T: TPair;
begin
  S := Sum(A.High, B.High);
  T := Sum(A.Low, B.Low);
  S := QuickSum(S.High, S.Low + T.High);
  Result := QuickSum(S.High, S.Low + T.Low);
end;

{ the product of the two low parts is too small to matter }
function Multiply(const A, B: TPair): TPair; overload;
begin
  Result := Product(A.High, B.High);
  Result := QuickSum(Result.High, Result.Low + (A.High * B.Low + A.Low * B.High));
end;

function Multiply(const A: TPair; B: Double): TPair; overload;
begin
  Result := Product(A.High, B);
  Result := QuickSum(Result.High, Result.Low + A.Low * B);
end;

{ a long division: three digits of 53 bits each }
function Divide(const A, B: TPair): TPair;
var
  Q1, Q2, Q3: Double;
  Rest: TPair;
begin
  { what is left after each digit gives the next one }
  Q1 := A.High / B.High;
  Rest := Add(A, Multiply(B, -Q1));
  Q2 := Rest.High / B.High;
  Rest := Add(Rest, Multiply(B, -Q2));
  Q3 := Rest.High / B.High;
  Result := Add(QuickSum(Q1, Q2), Pair(Q3, 0));
end;

{ 2 ** Exponent, which a Double can have without loss }
function PowerOfTwo(Exponent: LongInt): Double; inline;
begin
  { only the exponent is set }
  PQWord(@Result)^ := QWord(Exponent + 1023) shl 52;
end;

{ Value * 2 ** Exponent, rounded once }
function Scale(const Value: TPair; Exponent: LongInt): Double;
var
  Bits: QWord;
  Top: LongInt;
  Limit: Double;
  Rest: TPair;
begin
  Bits := PQWord(@Value.High)^;
  { which power of 2 the result has }
  Top := LongInt(Bits shr 52 and $7FF) - 1023 + Exponent;
  if Top > 1024 then
    Exit(Infinity);
  if Top >= -1022 then
    { in two steps, as 2 ** Exponent alone may be too much }
    Exit((Value.High + Value.Low) * PowerOfTwo(Exponent div 2) * PowerOfTwo(Exponent - Exponent div 2));
  { too small even for the smallest number }
  if Top < -1076 then
    Exit(0);
  { it has less bits than others. What is added has the last bit of the result as its own last bit }
  Limit := PowerOfTwo(52 - 1074 - Exponent);
  Rest := Sum(Limit, Value.High);
  Rest := QuickSum(Rest.High, Rest.Low + Value.Low);
  Result := (Rest.High - Limit) * PowerOfTwo(Exponent div 2) * PowerOfTwo(Exponent - Exponent div 2);
end;

{ X = Significand * 2 ** Exponent, with a significand from 0.7 to 1.42. X is above 0 }
procedure TakeApart(X: Double; out Significand: Double; out Exponent: LongInt);
var
  Bits: QWord;
begin
  Exponent := 0;
  Bits := PQWord(@X)^;
  { those near to 0 are multiplied by 2 ** 54 first }
  if Bits < kHiddenBit then
  begin
    X := X * 18014398509481984.0;
    Bits := PQWord(@X)^;
    Exponent := -54;
  end;
  Inc(Exponent, LongInt(Bits shr 52) - 1023);
  { with the exponent of 1 }
  PQWord(@Significand)^ := Bits and (kHiddenBit - 1) or QWord(1023) shl 52;
  { around 1 on both sides, since the logarithm is nearest to 0 there }
  if Significand > 1.4142135623730951 then
  begin
    Significand := Significand / 2;
    Inc(Exponent);
  end;
end;

{ the natural logarithm of (1 + Rest) * 2 ** Exponent }
function LogarithmOfRest(const Rest: TPair; Exponent: LongInt): TPair;
var
  S, Square, Series: TPair;
  I: LongInt;
begin
  { ln(m) = 2 * (s + s^3/3 + s^5/5 + ...), where s = (m - 1) / (m + 1) }
  S := Divide(Rest, Add(Rest, Pair(2, 0)));
  Square := Multiply(S, S);
  { begins with the smallest one, so that errors stay small }
  Series := Pair(0, 0);
  for I := 22 downto 0 do
    Series := Add(Multiply(Series, Square), Divide(Pair(1, 0), Pair(2 * I + 1, 0)));
  Series := Multiply(Series, S);
  { the exponent is a multiple of ln 2 }
  Result := Add(Multiply(kLn2, Exponent), Pair(Series.High * 2, Series.Low * 2));
end;

function Logarithm(Significand: Double; Exponent: LongInt): TPair; inline;
begin
  { m - 1 is exact for these }
  Result := LogarithmOfRest(Sum(Significand, -1), Exponent);
end;

{ e ** Value = (1 + the result) * 2 ** Exponent }
function Exponential(Value: TPair; out Exponent: LongInt): TPair;
var
  Whole: TPair;
  I: LongInt;
begin
  { e ** v = 2 ** n * (e ** (r / 256)) ** 256 }
  Exponent := Round(Value.High / kLn2.High);
  Value := Add(Value, Multiply(kLn2, -Exponent));
  { a small number needs less steps of the series }
  Value := Pair(Value.High / 256, Value.Low / 256);
  { without the 1, so that no bits are lost }
  Whole := Pair(0, 0);
  { the series x + x^2/2! + ..., from its end }
  for I := 12 downto 2 do
    Whole := Multiply(Divide(Add(Pair(1, 0), Whole), Pair(I, 0)), Value);
  Result := Add(Value, Multiply(Whole, Value));
  { squared eight times, which is to the 256th. (1 + a)^2 - 1 is 2a + a^2 }
  for I := 1 to 8 do
    Result := Add(Pair(Result.High * 2, Result.Low * 2), Multiply(Result, Result));
end;

{ X is above 0. Whole numbers are multiplied, and all else goes through logarithms }
function PositivePow(X, Y: Double): Double;
var
  Significand: Double;
  Exponent, Count, Bit: LongInt;
  Value, Power: TPair;
begin
  TakeApart(X, Significand, Exponent);
  { whole and small }
  if (Y = Trunc(Y)) and (Abs(Y) <= 64) then
  begin
    { exact while it has no more than 105 bits. So what lies in the middle of two numbers goes to the even one }
    Count := Abs(Trunc(Y));
    Value := Pair(1, 0);
    { square and multiply, bit by bit }
    for Bit := 6 downto 0 do
    begin
      Value := Multiply(Value, Value);
      if Count shr Bit and 1 <> 0 then
        Value := Multiply(Value, Significand);
    end;
    { 1 divided by it }
    if Y < 0 then
      Exit(Scale(Divide(Pair(1, 0), Value), -Exponent * Count));
    Exit(Scale(Value, Exponent * Count));
  end;
  { x ** y = e ** (y * ln x) }
  Value := Logarithm(Significand, Exponent);
  { too large or too small, whatever the rest is }
  if Abs(Value.High) * Abs(Y) > 800 then
    if (Value.High > 0) = (Y > 0) then
      Exit(Infinity)
    else
      Exit(0);
  Value := Multiply(Value, Y);
  Power := Exponential(Value, Exponent);
  Result := Scale(Add(Pair(1, 0), Power), Exponent);
end;

{ the cases that the standard names come first, and V8 has some of its own }
function Pow(X, Y: Double): Double;
var
  IsOdd: Boolean;
begin
  if IsNan(Y) then
    Exit(NaN);
  if Y = 0 then
    Exit(1);
  { the C library gives 1 for 1 ** Infinity, but JavaScript gives NaN }
  if IsNan(X) or (IsInfinite(Y) and (Abs(X) = 1)) then
    Exit(NaN);
  { these two are frequent, and exact this way }
  if Y = 2 then
    Exit(X * X);
  if Y = 0.5 then
    { the root of -Infinity would be NaN }
    if IsInfinite(X) then
      Exit(Infinity)
    else if X = 0 then
      { not -0 }
      Exit(0)
    else
      Exit(Sqrt(X));
  { grows without end, or goes to 0 }
  if IsInfinite(Y) then
    if (Abs(X) > 1) = (Y > 0) then
      Exit(Infinity)
    else
      Exit(0);
  { from 2 ** 53 on all are even }
  IsOdd := (Abs(Y) < 9007199254740992.0) and (Y = Int(Y)) and Odd(Trunc(Y));
  { a sign only stays with an odd power }
  if (X = 0) or IsInfinite(X) then
  begin
    if (X = 0) = (Y > 0) then
      Result := 0
    else
      Result := Infinity;
    if IsOdd and (PQWord(@X)^ and kSignBit <> 0) then
      Result := -Result;
    Exit;
  end;
  { the root of a negative number }
  if (X < 0) and (Y <> Int(Y)) then
    Exit(NaN);
  Result := PositivePow(Abs(X), Y);
  if (X < 0) and IsOdd then
    Result := -Result;
end;

{ for the % of scripts: the numbers are subtracted bit by bit, so nothing is rounded }
function Modulo(X, Y: Double): Double;
var
  A, B, Sign: QWord;
  ExponentA, ExponentB: LongInt;

  { bits as a whole number that always begins with the hidden bit }
  procedure Split(var Bits: QWord; out Exponent: LongInt);
  begin
    Exponent := Bits shr 52;
    if Exponent = 0 then
      Exponent := 1
    else
      Bits := Bits and (kHiddenBit - 1) or kHiddenBit;
    { those near to 0 are shifted until they do }
    while Bits and kHiddenBit = 0 do
    begin
      Bits := Bits shl 1;
      Dec(Exponent);
    end;
  end;

begin
  if IsNan(X) or IsNan(Y) or IsInfinite(X) or (Y = 0) then
    Exit(NaN);
  { nothing to be taken away }
  if IsInfinite(Y) or (X = 0) or (Abs(X) < Abs(Y)) then
    Exit(X);
  A := PQWord(@X)^;
  Sign := A and kSignBit;
  A := A and not kSignBit;
  B := PQWord(@Y)^ and not kSignBit;
  Split(A, ExponentA);
  Split(B, ExponentB);
  { a long division of which only the rest is kept }
  while ExponentA > ExponentB do
  begin
    if A >= B then
      Dec(A, B);
    A := A shl 1;
    Dec(ExponentA);
  end;
  if A >= B then
    Dec(A, B);
  { 0 gets the sign of X }
  if A <> 0 then
  begin
    { shifted back until it begins with the hidden bit }
    while A and kHiddenBit = 0 do
    begin
      A := A shl 1;
      Dec(ExponentA);
    end;
    if ExponentA > 0 then
      A := A and (kHiddenBit - 1) or QWord(ExponentA) shl 52
    else
      { the result is near to 0, and has no hidden bit }
      A := A shr (1 - ExponentA);
  end;
  PQWord(@Result)^ := A or Sign;
end;

{ --- exponentials and logarithms --- }

function Exp(X: Double): Double;
var
  Exponent: LongInt;
  Power: TPair;
begin
  if IsNan(X) then
    Exit(X);
  { beyond these the result cannot be written }
  if X > 710 then
    Exit(Infinity);
  if X < -746 then
    Exit(0);
  Power := Exponential(Pair(X, 0), Exponent);
  Result := Scale(Add(Pair(1, 0), Power), Exponent);
end;

{ for X near to 0, Exp(X) - 1 would have only few right bits }
function Expm1(X: Double): Double;
var
  Exponent: LongInt;
  Power: TPair;
begin
  { e ** x - 1 is x there }
  if IsNan(X) or (Abs(X) < 1e-20) then
    Exit(X);
  if X > 710 then
    Exit(Infinity);
  { the 1 is all that is left }
  if X < -50 then
    Exit(-1);
  Power := Exponential(Pair(X, 0), Exponent);
  { the result without the 1 is what was asked }
  if Exponent = 0 then
    Exit(Power.High + Power.Low);
  { the 1 is too small to matter, and PowerOfTwo could not take it }
  if Exponent > 200 then
    Exit(Scale(Add(Pair(1, 0), Power), Exponent));
  Power := Multiply(Add(Pair(1, 0), Power), PowerOfTwo(Exponent));
  Power := Add(Power, Pair(-1, 0));
  Result := Power.High + Power.Low;
end;

{ True if there is nothing to be calculated }
function IsSpecialLog(X: Double; out Value: Double): Boolean;
begin
  Result := True;
  if IsNan(X) or (X < 0) then
    Value := NaN
  else if X = 0 then
    Value := NegInfinity
  else if IsInfinite(X) then
    Value := X
  else
    Result := False;
end;

{ the logarithm with all its bits, for the ones below }
function LogarithmOf(X: Double): TPair;
var
  Significand: Double;
  Exponent: LongInt;
begin
  TakeApart(X, Significand, Exponent);
  Result := Logarithm(Significand, Exponent);
end;

const
  { how many parts the numbers from 1 to 2 are divided into for QuickLog }
  kLogParts = 128;

var
  { for each part, from sqrt(1/2) to sqrt(2): one divided by its middle, rounded, and the logarithm of the opposite }
  Inverses: array[kLogParts div 2..kLogParts * 2] of Double;
  LogsOfInverses: array[kLogParts div 2..kLogParts * 2] of TPair;
  HasInverses: Boolean;

procedure MakeInverses;
var
  I: LongInt;
  Value: TPair;
begin
  for I := Low(Inverses) to High(Inverses) do
  begin
    Inverses[I] := kLogParts / I;
    Value := Pair(0, 0);
    if I <> kLogParts then Value := LogarithmOf(Inverses[I]);
    LogsOfInverses[I] := Pair(-Value.High, -Value.Low);
  end;
  HasInverses := True;
end;

{ The logarithm with an error of less than its 2 ** -63th part, which is enough for nearly all numbers and takes a
  tenth of the time. X = m * 2 ** e, and m is near the middle c of a part. With r = m / c - 1, which is small:
  ln X = e * ln 2 + ln c + r - r ** 2 / 2 + r ** 3 / 3 - ... }
procedure QuickLog(X: Double; out Value: TPair);
var
  M, R, Rest: Double;
  Exponent, Part: LongInt;
  Quotient, Square, Sum1: TPair;
begin
  if not HasInverses then MakeInverses;
  TakeApart(X, M, Exponent);
  Part := Round(M * kLogParts);
  Quotient := Product(M, Inverses[Part]);
  { exact, as High is so near to 1 }
  Quotient := QuickSum(Quotient.High - 1, Quotient.Low);
  R := Quotient.High;
  Square := Product(R, R);
  { from the third power on 53 bits are enough }
  Rest := R * Square.High * (1 / 3 - R * (1 / 4 - R * (1 / 5 - R * (1 / 6 - R * (1 / 7 - R * (1 / 8 - R * (1 / 9 -
    R * (1 / 10)))))))) + (Quotient.Low - R * Quotient.Low - Square.Low / 2);
  Sum1 := Sum(R, -Square.High / 2);
  Value := Product(kLn2.High, Exponent);
  Value.Low := Value.Low + kLn2.Low * Exponent;
  Value := Add(Add(Value, LogsOfInverses[Part]), Pair(Sum1.High, Sum1.Low + Rest));
end;

{ Value is not quite exact, but maybe it is clear all the same which number is the nearest one to it. Then that is
  Nearest. Error is how far it may be off, as a part of it. }
function IsRounded(const Value: TPair; Error: Double; out Nearest: Double): Boolean;
var
  Most: Double;
begin
  Most := Abs(Value.High) * Error;
  Nearest := Value.High + (Value.Low + Most);
  Result := Nearest = Value.High + (Value.Low - Most);
end;

function Log(X: Double): Double;
var
  Value: TPair;
begin
  if IsSpecialLog(X, Result) then
    Exit;
  QuickLog(X, Value);
  if IsRounded(Value, 1 / QWord($8000000000000000), Result) then Exit;
  Value := LogarithmOf(X);
  Result := Value.High + Value.Low;
end;

{ 1 + X would lose bits of X }
function Log1p(X: Double): Double;
var
  Value: TPair;
  Significand: Double;
  Exponent: LongInt;
begin
  if Abs(X) < 1e-20 then
    Exit(X);
  { 1 more makes no difference }
  if X > 1e30 then
    Exit(Log(X));
  if IsSpecialLog(X + 1, Result) then
    Exit;
  { the sum is kept exactly }
  Value := Sum(1, X);
  TakeApart(Value.High, Significand, Exponent);
  { no exponent: X is the rest that is wanted }
  if Exponent = 0 then
    Value := Pair(X, 0)
  else
    { divided by the power of 2, and then without the 1 }
    Value := Add(Pair(Value.High * PowerOfTwo(-Exponent), Value.Low * PowerOfTwo(-Exponent)), Pair(-1, 0));
  Value := LogarithmOfRest(Value, Exponent);
  Result := Value.High + Value.Low;
end;

{ the exponent is the whole part, so powers of 2 are exact }
function Log2(X: Double): Double;
var
  Value: TPair;
  Significand: Double;
  Exponent: LongInt;
begin
  if IsSpecialLog(X, Result) then
    Exit;
  QuickLog(X, Value);
  if IsRounded(Divide(Value, kLn2), 1 / QWord($8000000000000000), Result) then Exit;
  TakeApart(X, Significand, Exponent);
  Value := Add(Pair(Exponent, 0), Divide(Logarithm(Significand, 0), kLn2));
  Result := Value.High + Value.Low;
end;

function Log10(X: Double): Double;
var
  Value: TPair;
begin
  if IsSpecialLog(X, Result) then
    Exit;
  QuickLog(X, Value);
  if IsRounded(Divide(Value, kLn10), 1 / QWord($8000000000000000), Result) then Exit;
  Value := Divide(LogarithmOf(X), kLn10);
  Result := Value.High + Value.Low;
end;

function Cbrt(X: Double): Double;
var
  Significand, Guess: Double;
  Exponent, Rest: LongInt;
  Value, Error: TPair;
begin
  if IsNan(X) or IsInfinite(X) or (X = 0) then
    Exit(X);
  TakeApart(Abs(X), Significand, Exponent);
  { the exponent must be a multiple of 3. 3000 makes it positive }
  Rest := (Exponent + 3000) mod 3;
  Significand := Significand * (1 shl Rest);
  Exponent := (Exponent - Rest) div 3;
  { a good guess, with all but the last bits }
  Guess := Pow(Significand, 1 / 3);
  { one step of Newton's method makes twice as many bits right }
  Value := Multiply(Product(Guess, Guess), Guess);
  Error := Add(Pair(Significand, 0), Pair(-Value.High, -Value.Low));
  Value := Add(Pair(Guess, 0), Divide(Error, Multiply(Product(Guess, Guess), 3)));
  Result := (Value.High + Value.Low) * PowerOfTwo(Exponent);
  if X < 0 then
    Result := -Result;
end;

{ --- circles --- }

{ takes away as many quarters of a circle as there are. The result is their number, but only the last two bits of it }
function TakeQuarters(X: Double; out Rest: TPair): LongInt;
var
  Bits: QWord;
  Exponent, First, I, Shift: LongInt;
  Factor: array[0..1] of QWord;
  Digits: array[0..9] of LongWord;
  Carry, T: QWord;
  IsNegative: Boolean;

  { 32 bits of 2 / pi from this one on. Before the first one all are 0 }
  function BitsAt(Position: LongInt): LongWord;
  var
    Index: LongInt;
  begin
    if Position <= -32 then
      Exit(0);
    if Position < 0 then
      Exit(kTwoOverPi[0] shr (-Position));
    Index := Position shr 5;
    Position := Position and 31;
    Result := kTwoOverPi[Index];
    if Position > 0 then
      Result := LongWord(Result shl Position) or kTwoOverPi[Index + 1] shr (32 - Position);
  end;

begin
  { less than an eighth of a circle: nothing to take away }
  Rest := Pair(X, 0);
  if Abs(X) <= 0.78539816339744828 then
    Exit(0);
  Bits := PQWord(@X)^;
  IsNegative := Bits and kSignBit <> 0;
  { X = Bits * 2 ** Exponent }
  Exponent := LongInt(Bits shr 52 and $7FF) - 1075;
  Bits := Bits and (kHiddenBit - 1) or kHiddenBit;
  Factor[0] := Bits and $FFFFFFFF;
  Factor[1] := Bits shr 32;
  { What comes before First only gives whole circles. The product has two bits before the point, and 64 more that are
    not wanted because of the factor }
  First := Exponent - 2;
  { eight digits of 2 / pi times two of X. The highest digits are the first ones }
  FillChar(Digits, SizeOf(Digits), 0);
  for I := 7 downto 0 do
  { the product, as on paper }
  begin
    T := QWord(BitsAt(First + I * 32));
    Carry := T * Factor[0] + Digits[I + 2];
    Digits[I + 2] := LongWord(Carry);
    Carry := Carry shr 32 + T * Factor[1] + Digits[I + 1];
    Digits[I + 1] := LongWord(Carry);
    if I > 0 then
      Digits[I] := LongWord(Carry shr 32);
  end;
  { now Digits[2] begins with the number of quarters modulo 4 }
  Result := Digits[2] shr 30;
  Digits[2] := Digits[2] and $3FFFFFFF;
  if Digits[2] and $20000000 <> 0 then
  begin
    { more than half of one: it is one more, and the rest is below 0 }
    Inc(Result);
    { the complement of all digits, which is 1 minus the fraction }
    Carry := 1;
    for I := 9 downto 2 do
    begin
      Carry := Carry + (not Digits[I]);
      Digits[I] := LongWord(Carry);
      Carry := Carry shr 32;
    end;
    Digits[2] := Digits[2] and $3FFFFFFF;
    Shift := -1;
  end
  else
    Shift := 1;
  { the fraction of a quarter, from the lowest digit on }
  Rest := Pair(0, 0);
  for I := 9 downto 2 do
    Rest := Add(Rest, Pair(Digits[I] * PowerOfTwo(-30 - 32 * (I - 2)), 0));
  { as an angle }
  Rest := Multiply(Rest, kHalfPi);
  { the sign of the rest: turned once by rounding up, and once if X is negative }
  if (Shift < 0) <> IsNegative then
    Rest := Pair(-Rest.High, -Rest.Low);
  { for a negative X, the quarters go the other way }
  if IsNegative then
    Result := -Result;
  Result := Result and 3;
end;

{ of at most a quarter of pi }
procedure SineAndCosine(const X: TPair; out Sine, Cosine: TPair);
var
  Square: TPair;
  I: LongInt;
begin
  Square := Multiply(X, X);
  Square := Pair(-Square.High, -Square.Low);
  Sine := Pair(0, 0);
  Cosine := Pair(0, 0);
  { without the 1, so that small angles keep all bits }
  for I := 13 downto 1 do
  begin
    Sine := Multiply(Divide(Add(Pair(1, 0), Sine), Pair(2 * I * (2 * I + 1), 0)), Square);
    Cosine := Multiply(Divide(Add(Pair(1, 0), Cosine), Pair(2 * I * (2 * I - 1), 0)), Square);
  end;
  Sine := Add(X, Multiply(Sine, X));
  Cosine := Add(Pair(1, 0), Cosine);
end;

const
  { how many parts an angle of one is divided into for QuickSine }
  kSineParts = 64;
  kMostSineParts = 51;

var
  { of the angles I / kSineParts }
  Sines, Cosines: array[0..kMostSineParts] of TPair;
  HasSines: Boolean;

procedure MakeSines;
var
  I: LongInt;
begin
  for I := 0 to High(Sines) do
    SineAndCosine(Pair(I / kSineParts, 0), Sines[I], Cosines[I]);
  HasSines := True;
end;

{ The sine of X and so many quarters of a circle, with an error of less than its 2 ** -63th part. That is enough for
  nearly all numbers, and charts ask for it a hundred thousand times. False if X is too large for the way in which the
  quarters are taken away here.
  The rest is c + d, where c is in the table and d is small:
  sin(c + d) = sin c + cos c * d - sin c * (1 - cos d) - cos c * (d - sin d) }
function QuickSine(X: Double; Quarters: LongInt; out Value: TPair): Boolean;
const
  { pi / 2 in parts of 33 bits, so that the product of a part with a count of 20 bits is exact }
  kHalfPi1: Double = 1.57079632673412561417;
  kHalfPi2: Double = 6.07710050630396597660e-11;
  kHalfPi3: Double = 2.02226624879595063154e-21;
  kMostQuarters = 500000;
var
  Count, Square, ByCosine, BySine: Double;
  Rest, Near, Slope: TPair;
  Part: LongInt;
  IsNegative: Boolean;
begin
  if Abs(X) <= 0.78539816339744828 then
    Rest := Pair(X, 0)
  else
  begin
    Count := X * 0.63661977236758134;
    if Abs(Count) > kMostQuarters then
      Exit(False);
    Part := Round(Count);
    Count := Part;
    Quarters := Quarters + Part;
    Rest := Sum(X - Count * kHalfPi1, -Count * kHalfPi2);
    Rest := QuickSum(Rest.High, Rest.Low - Count * kHalfPi3);
  end;
  if not HasSines then
    MakeSines;
  Quarters := Quarters and 3;
  { the table has only angles above 0; sin -x = -sin x, and cos -x = cos x }
  IsNegative := Rest.High < 0;
  if IsNegative then
    Rest := Pair(-Rest.High, -Rest.Low);
  Part := Round(Rest.High * kSineParts);
  Rest := QuickSum(Rest.High - Part / kSineParts, Rest.Low);
  if Odd(Quarters) then
  begin
    { the same for the cosine: cos(c + d) = cos c - sin c * d - cos c * (1 - cos d) + sin c * (d - sin d) }
    Near := Cosines[Part];
    Slope := Pair(-Sines[Part].High, -Sines[Part].Low);
  end
  else
  begin
    Near := Sines[Part];
    Slope := Cosines[Part];
  end;
  Square := Rest.High * Rest.High;
  { sin d - d and cos d - 1. For these 53 bits are enough }
  BySine := Rest.High * Square * (-1 / 6 + Square * (1 / 120 - Square * (1 / 5040)));
  ByCosine := Square * (-1 / 2 + Square * (1 / 24 - Square * (1 / 720 - Square * (1 / 40320))));
  Value := Product(Slope.High, Rest.High);
  Value.Low := Value.Low + Slope.Low * Rest.High + Slope.High * Rest.Low;
  Value := Add(Near, Value);
  Value := QuickSum(Value.High, Value.Low + (Slope.High * BySine + Near.High * ByCosine));
  if (Quarters >= 2) <> (IsNegative and not Odd(Quarters)) then
    Value := Pair(-Value.High, -Value.Low);
  Result := True;
end;

{ of X and so many quarters of a circle }
function SineOf(X: Double; Quarters: LongInt): Double;
var
  Rest, Sine, Cosine: TPair;
begin
  if IsNan(X) or IsInfinite(X) then
    Exit(NaN);
  if QuickSine(X, Quarters, Sine) and IsRounded(Sine, 1 / QWord($8000000000000000), Result) then
    Exit;
  Quarters := (TakeQuarters(X, Rest) + Quarters) and 3;
  SineAndCosine(Rest, Sine, Cosine);
  { in each second quarter the two are exchanged }
  if Odd(Quarters) then
    Sine := Cosine;
  Result := Sine.High + Sine.Low;
  { the lower half of the circle }
  if Quarters >= 2 then
    Result := -Result;
end;

function Sin(X: Double): Double;
begin
  { the sine of a small number is the number, with its sign if it is -0 }
  if Abs(X) < 1e-20 then
    Exit(X);
  Result := SineOf(X, 0);
end;

function Cos(X: Double): Double;
begin
  Result := SineOf(X, 1);
end;

function Tan(X: Double): Double;
var
  Rest, Sine, Cosine: TPair;
begin
  if Abs(X) < 1e-20 then
    Exit(X);
  if IsNan(X) or IsInfinite(X) then
    Exit(NaN);
  { a quarter further on it is -cos / sin }
  if Odd(TakeQuarters(X, Rest)) then
  begin
    SineAndCosine(Rest, Cosine, Sine);
    Cosine := Pair(-Cosine.High, -Cosine.Low);
  end
  else
    SineAndCosine(Rest, Sine, Cosine);
  Sine := Divide(Sine, Cosine);
  Result := Sine.High + Sine.Low;
end;

{ the angle of a point. Neither is below 0, and one is above it }
function Angle(const Y, X: TPair): TPair;
var
  T, Sine, Cosine, Square: TPair;
  Guess: Double;
  I: LongInt;
begin
  { above 45 degrees, from the other side }
  if Y.High > X.High then
  begin
    Result := Angle(X, Y);
    Exit(Add(kHalfPi, Pair(-Result.High, -Result.Low)));
  end;
  T := Divide(Y, X);
  if T.High >= 0.001 then
  begin
    { turns it by a guess, so that almost nothing is left }
    Guess := ArcTan(T.High);
    SineAndCosine(Pair(Guess, 0), Sine, Cosine);
    { t' = (t * cos - sin) / (cos + t * sin) }
    Result := Add(Multiply(T, Cosine), Pair(-Sine.High, -Sine.Low));
    T := Divide(Result, Add(Cosine, Multiply(T, Sine)));
  end
  else
    Guess := 0;
  Square := Multiply(T, T);
  Square := Pair(-Square.High, -Square.Low);
  Result := Pair(0, 0);
  { t - t^3/3 + t^5/5 ... }
  for I := 7 downto 1 do
    Result := Multiply(Add(Result, Divide(Pair(1, 0), Pair(2 * I + 1, 0))), Square);
  Result := Add(T, Multiply(Result, T));
  if Guess <> 0 then
    Result := Add(Pair(Guess, 0), Result);
end;

{ the angle of (1, X), with the sign of X }
function Atan(X: Double): Double;
var
  Value: TPair;
begin
  if IsNan(X) or (Abs(X) < 1e-20) then
    Exit(X);
  if Abs(X) > 1e20 then
    Result := kHalfPi.High
  else
  begin
    Value := Angle(Pair(Abs(X), 0), Pair(1, 0));
    Result := Value.High + Value.Low;
  end;
  if X < 0 then
    Result := -Result;
end;

{ the sign of 0 matters here, so the bits are asked }
function Atan2(Y, X: Double): Double;
var
  Value: TPair;
  A, B: Double;
  ExponentA, ExponentB, Exponent: LongInt;
  IsLeft: Boolean;
begin
  if IsNan(X) or IsNan(Y) then
    Exit(NaN);
  IsLeft := PQWord(@X)^ and kSignBit <> 0;
  if Y = 0 then
    if IsLeft then
      Result := kPi.High
    else
      Result := 0
  else if X = 0 then
    Result := kHalfPi.High
  else if IsInfinite(Y) then
    if not IsInfinite(X) then
      Result := kHalfPi.High
    { three eighths of a circle }
    else if IsLeft then
      Result := 2.356194490192345
    else
      Result := kHalfPi.High / 2
  else if IsInfinite(X) then
    if IsLeft then
      Result := kPi.High
    else
      Result := 0
  else
  begin
    { without exponents, since the quotient might overflow }
    TakeApart(Abs(Y), A, ExponentA);
    TakeApart(Abs(X), B, ExponentB);
    Exponent := ExponentA - ExponentB;
    { one of the two is so much larger that the other does not matter }
    if Exponent > 120 then
      Result := kHalfPi.High
    else if Exponent < -120 then
      if IsLeft then
        Result := kPi.High
      else
        Result := Scale(Divide(Pair(A, 0), Pair(B, 0)), Exponent)
    else
    begin
      Value := Angle(Pair(A * PowerOfTwo(Exponent), 0), Pair(B, 0));
      { mirrored }
      if IsLeft then
        Value := Add(kPi, Pair(-Value.High, -Value.Low));
      Result := Value.High + Value.Low;
    end;
  end;
  if PQWord(@Y)^ and kSignBit <> 0 then
    Result := -Result;
end;

{ the square root of 1 - X * X }
function OtherSide(X: Double): TPair;
var
  Square, Rest: TPair;
  Guess: Double;
begin
  Square := Multiply(Sum(1, -X), Sum(1, X));
  if Square.High <= 0 then
    Exit(Pair(0, 0));
  { a root, and what it lacks }
  Guess := Sqrt(Square.High);
  Rest := Product(Guess, Guess);
  Rest := Add(Square, Pair(-Rest.High, -Rest.Low));
  Result := QuickSum(Guess, Rest.High / (2 * Guess));
  { once more, for the last bits }
  Rest := Multiply(Result, Result);
  Rest := Add(Square, Pair(-Rest.High, -Rest.Low));
  Result := Add(Result, Pair(Rest.High / (2 * Guess), 0));
end;

{ the angle whose sine is X: the other side of the triangle is known }
function Asin(X: Double): Double;
var
  Value: TPair;
begin
  if IsNan(X) or (Abs(X) > 1) then
    Exit(NaN);
  if Abs(X) < 1e-20 then
    Exit(X);
  Value := Angle(Pair(Abs(X), 0), OtherSide(X));
  Result := Value.High + Value.Low;
  if X < 0 then
    Result := -Result;
end;

{ the same triangle, with the sides exchanged }
function Acos(X: Double): Double;
var
  Value: TPair;
begin
  if IsNan(X) or (Abs(X) > 1) then
    Exit(NaN);
  if X = 1 then
    Exit(0);
  Value := Angle(OtherSide(X), Pair(Abs(X), 0));
  if X < 0 then
    Value := Add(kPi, Pair(-Value.High, -Value.Low));
  Result := Value.High + Value.Low;
end;

{ --- hyperbolas. These are made from the others, and rounded at each step, as the original does --- }

{ (e ** x - e ** -x) / 2, in a way for each range of X }
function Sinh(X: Double): Double;
var
  Half, T: Double;
begin
  if IsNan(X) then
    Exit(X);
  Half := 0.5;
  if X < 0 then
    Half := -0.5;
  if Abs(X) < 22 then
  begin
    { so small that it is X itself }
    if Abs(X) < 3.725290298461914e-9 then
      Exit(X);
    T := Expm1(Abs(X));
    if Abs(X) < 1 then
      { for small ones, so that no bits are lost }
      Exit(Half * (2 * T - T * T / (T + 1)));
    Exit(Half * (T + T / (T + 1)));
  end;
  { e ** -x does not matter any more }
  if Abs(X) < 709.7822265625 then
    Exit(Half * Exp(Abs(X)));
  { e ** x would be too much, but half of it is not }
  if Abs(X) <= 710.4758600739439 then
  begin
    T := Exp(0.5 * Abs(X));
    Exit(Half * T * T);
  end;
  Result := X * Infinity;
end;

{ as Sinh, but never below 0 }
function Cosh(X: Double): Double;
var
  T: Double;
begin
  if IsNan(X) then
    Exit(X);
  X := Abs(X);
  { these are compared by their upper halves }
  if X < 0.3465735912322998 then
  begin
    T := Expm1(X);
    Exit(1 + T * T / (1 + T + (1 + T)));
  end;
  if X < 22 then
  { both parts matter }
  begin
    T := Exp(X);
    Exit(0.5 * T + 0.5 / T);
  end;
  if X < 709.78125 then
    Exit(0.5 * Exp(X));
  if X <= 710.4758600739439 then
  begin
    T := Exp(0.5 * X);
    Exit(0.5 * T * T);
  end;
  Result := Infinity;
end;

{ the original has it from the C library of the system. This is what glibc does, and nearly always the same }
function Tanh(X: Double): Double;
var
  T: Double;
begin
  if IsNan(X) or (Abs(X) < 2.7755575615628914e-17) then
    Exit(X);
  { 1 to the last bit }
  if Abs(X) >= 22 then
    Result := 1
  else if Abs(X) >= 1 then
  begin
    T := Expm1(2 * Abs(X));
    Result := 1 - 2 / (T + 2);
  end
  else
  begin
    T := Expm1(-2 * Abs(X));
    Result := -T / (T + 2);
  end;
  if X < 0 then
    Result := -Result;
end;

{ the logarithm of x + sqrt(x * x + 1), in a way for each range }
function Asinh(X: Double): Double;
var
  T: Double;
begin
  if IsNan(X) or IsInfinite(X) or (Abs(X) < 3.725290298461914e-9) then
    Exit(X);
  T := Abs(X);
  { the 1 does not matter there }
  if T >= 268435456.0 + 256 then
    Result := Log(T) + kLn2.High
  else if T >= 2.0000009536743164 then
    Result := Log(2 * T + 1 / (Sqrt(X * X + 1) + T))
  else
    Result := Log1p(T + X * X / (1 + Sqrt(1 + X * X)));
  if X < 0 then
    Result := -Result;
end;

{ only from 1 on }
function Acosh(X: Double): Double;
var
  T: Double;
begin
  if IsNan(X) or (X < 1) then
    Exit(NaN);
  if IsInfinite(X) then
    Exit(X);
  if X >= 268435456 then
    Exit(Log(X) + kLn2.High);
  if X = 1 then
    Exit(0);
  if X >= 2.0000009536743164 then
    Exit(Log(2 * X - 1 / (X + Sqrt(X * X - 1))));
  T := X - 1;
  Result := Log1p(T + Sqrt(2 * T + T * T));
end;

{ half the logarithm of (1 + x) / (1 - x) }
function Atanh(X: Double): Double;
var
  T, U: Double;
begin
  if IsNan(X) or (Abs(X) > 1) then
    Exit(NaN);
  T := Abs(X);
  if T = 1 then
    { infinite at -1 and 1 }
    Exit(X * Infinity);
  if T < 3.725290298461914e-9 then
    Exit(X);
  if T < 0.5 then
  begin
    U := T + T;
    Result := 0.5 * Log1p(U + U * T / (1 - T));
  end
  else
    Result := 0.5 * Log1p((T + T) / (1 - T));
  if X < 0 then
    Result := -Result;
end;

end.
