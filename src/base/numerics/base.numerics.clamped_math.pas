{ base.numerics.clamped_math - numbers that stop at the end of their range
  instead of starting again at the other. Ported from what is used of
  base/numerics/clamped_math.h, safe_conversions.h and their _impl.h, Chromium
  150.0.7871.323. Copyright 2017 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - The original has templates for all kinds of numbers, and a class with
    operators. These are functions, for Int64 and Double. }
unit base.numerics.clamped_math;

{$mode delphi}{$H+}{$Q-}{$R-}

interface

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
  if (Int64(LongInt(A)) = A) and (Int64(LongInt(B)) = B) then Exit(A * B);
  if (A = 0) or (B = 0) then Exit(0);
  X := Magnitude(A);
  Y := Magnitude(B);
  Most := QWord(High(Int64));
  if (A < 0) <> (B < 0) then Inc(Most);
  if X > Most div Y then
    if (A < 0) <> (B < 0) then Exit(Low(Int64)) else Exit(High(Int64));
  X := X * Y;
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
  if Abs(A - Whole) >= 0.5 then
    if A < 0 then Dec(Whole) else Inc(Whole);
  Result := Whole;
end;

function SaturatedInt64(A: Double): Int64;
begin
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
