{ v8.ieee754 - powers and remainders of numbers, as scripts want them. After Chromium 150's v8/src/numbers/ieee754.* and
  v8/src/base/ieee754.*. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt.
  What is different here: the original calls the functions of a C library. These work with pairs of numbers, so with
  about 105 bits, and round only once. }
unit v8.ieee754;

{$mode delphi}{$H+}
{ on Intel's processors the compiler would work with 80 bits otherwise }
{$excessprecision off}{$minfpconstprec 64}

interface

{ X ** Y }
function Pow(X, Y: Double): Double;
{ X % Y, exact, with the sign of X }
function Modulo(X, Y: Double): Double;

implementation

uses
  Math;

type
  { the sum of the two. Low is at most half of what the last bit of High is worth }
  TPair = record
    High, Low: Double;
  end;

const
  { the natural logarithm of 2 }
  kLn2: TPair = (High: 6.93147180559945286e-01; Low: 2.31904681384629956e-17);
  kSignBit = QWord($8000000000000000);
  kHiddenBit = QWord($10000000000000);

function Pair(High, Low: Double): TPair; inline;
begin
  Result.High := High;
  Result.Low := Low;
end;

function QuickSum(A, B: Double): TPair; inline;
begin
  Result.High := A + B;
  Result.Low := B - (Result.High - A);
end;

function Sum(A, B: Double): TPair;
var
  Part: Double;
begin
  Result.High := A + B;
  Part := Result.High - A;
  Result.Low := (A - (Result.High - Part)) + (B - Part);
end;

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
  Result.Low := ((AHigh * BHigh - Result.High) + AHigh * BLow + ALow * BHigh) + ALow * BLow;
end;

function Add(const A, B: TPair): TPair;
var
  S, T: TPair;
begin
  S := Sum(A.High, B.High);
  T := Sum(A.Low, B.Low);
  S := QuickSum(S.High, S.Low + T.High);
  Result := QuickSum(S.High, S.Low + T.Low);
end;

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

function Divide(const A, B: TPair): TPair;
var
  Q1, Q2, Q3: Double;
  Rest: TPair;
begin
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
  Top := LongInt(Bits shr 52 and $7FF) - 1023 + Exponent;
  if Top > 1024 then
    Exit(Infinity);
  if Top >= -1022 then
    { in two steps, as 2 ** Exponent alone may be too much }
    Exit((Value.High + Value.Low) * PowerOfTwo(Exponent div 2) * PowerOfTwo(Exponent - Exponent div 2));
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
  if Bits < kHiddenBit then
  begin
    X := X * 18014398509481984.0;
    Bits := PQWord(@X)^;
    Exponent := -54;
  end;
  Inc(Exponent, LongInt(Bits shr 52) - 1023);
  PQWord(@Significand)^ := Bits and (kHiddenBit - 1) or QWord(1023) shl 52;
  if Significand > 1.4142135623730951 then
  begin
    Significand := Significand / 2;
    Inc(Exponent);
  end;
end;

{ the natural logarithm }
function Logarithm(Significand: Double; Exponent: LongInt): TPair;
var
  S, Square, Series: TPair;
  I: LongInt;
begin
  { ln(m) = 2 * (s + s^3/3 + s^5/5 + ...), where s = (m - 1) / (m + 1) }
  S := Divide(Sum(Significand, -1), Sum(Significand, 1));
  Square := Multiply(S, S);
  Series := Pair(0, 0);
  for I := 22 downto 0 do
    Series := Add(Multiply(Series, Square), Divide(Pair(1, 0), Pair(2 * I + 1, 0)));
  Series := Multiply(Series, S);
  Result := Add(Multiply(kLn2, Exponent), Pair(Series.High * 2, Series.Low * 2));
end;

function PositivePow(X, Y: Double): Double;
var
  Significand: Double;
  Exponent, Count, I, Bit: LongInt;
  Value, Whole, Power: TPair;
begin
  TakeApart(X, Significand, Exponent);
  if (Y = Trunc(Y)) and (Abs(Y) <= 64) then
  begin
    { exact while it has no more than 105 bits. So what lies in the middle of two numbers goes to the even one }
    Count := Abs(Trunc(Y));
    Value := Pair(1, 0);
    for Bit := 6 downto 0 do
    begin
      Value := Multiply(Value, Value);
      if Count shr Bit and 1 <> 0 then
        Value := Multiply(Value, Significand);
    end;
    if Y < 0 then
      Exit(Scale(Divide(Pair(1, 0), Value), -Exponent * Count));
    Exit(Scale(Value, Exponent * Count));
  end;
  Value := Logarithm(Significand, Exponent);
  if Abs(Value.High) * Abs(Y) > 800 then
    if (Value.High > 0) = (Y > 0) then
      Exit(Infinity)
    else
      Exit(0);
  Value := Multiply(Value, Y);
  { e ** v = 2 ** n * (e ** (r / 256)) ** 256 }
  Exponent := Round(Value.High / kLn2.High);
  Value := Add(Value, Multiply(kLn2, -Exponent));
  Value := Pair(Value.High / 256, Value.Low / 256);
  { without the 1 until the end, so that no bits are lost }
  Whole := Pair(0, 0);
  for I := 12 downto 2 do
    Whole := Multiply(Divide(Add(Pair(1, 0), Whole), Pair(I, 0)), Value);
  Power := Add(Value, Multiply(Whole, Value));
  for I := 1 to 8 do
    Power := Add(Pair(Power.High * 2, Power.Low * 2), Multiply(Power, Power));
  Result := Scale(Add(Pair(1, 0), Power), Exponent);
end;

function Pow(X, Y: Double): Double;
var
  IsOdd: Boolean;
begin
  if IsNan(Y) then
    Exit(NaN);
  if Y = 0 then
    Exit(1);
  if IsNan(X) or (IsInfinite(Y) and (Abs(X) = 1)) then
    Exit(NaN);
  if Y = 2 then
    Exit(X * X);
  if Y = 0.5 then
    if IsInfinite(X) then
      Exit(Infinity)
    else if X = 0 then
      { not -0 }
      Exit(0)
    else
      Exit(Sqrt(X));
  if IsInfinite(Y) then
    if (Abs(X) > 1) = (Y > 0) then
      Exit(Infinity)
    else
      Exit(0);
  { from 2 ** 53 on all are even }
  IsOdd := (Abs(Y) < 9007199254740992.0) and (Y = Int(Y)) and Odd(Trunc(Y));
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
  if (X < 0) and (Y <> Int(Y)) then
    Exit(NaN);
  Result := PositivePow(Abs(X), Y);
  if (X < 0) and IsOdd then
    Result := -Result;
end;

function Modulo(X, Y: Double): Double;
var
  A, B, Sign: QWord;
  ExponentA, ExponentB: LongInt;

  procedure Split(var Bits: QWord; out Exponent: LongInt);
  begin
    Exponent := Bits shr 52;
    if Exponent = 0 then
      Exponent := 1
    else
      Bits := Bits and (kHiddenBit - 1) or kHiddenBit;
    while Bits and kHiddenBit = 0 do
    begin
      Bits := Bits shl 1;
      Dec(Exponent);
    end;
  end;

begin
  if IsNan(X) or IsNan(Y) or IsInfinite(X) or (Y = 0) then
    Exit(NaN);
  if IsInfinite(Y) or (X = 0) or (Abs(X) < Abs(Y)) then
    Exit(X);
  A := PQWord(@X)^;
  Sign := A and kSignBit;
  A := A and not kSignBit;
  B := PQWord(@Y)^ and not kSignBit;
  Split(A, ExponentA);
  Split(B, ExponentB);
  while ExponentA > ExponentB do
  begin
    if A >= B then
      Dec(A, B);
    A := A shl 1;
    Dec(ExponentA);
  end;
  if A >= B then
    Dec(A, B);
  if A <> 0 then
  begin
    while A and kHiddenBit = 0 do
    begin
      A := A shl 1;
      Dec(ExponentA);
    end;
    if ExponentA > 0 then
      A := A and (kHiddenBit - 1) or QWord(ExponentA) shl 52
    else
      A := A shr (1 - ExponentA);
  end;
  PQWord(@Result)^ := A or Sign;
end;

end.
