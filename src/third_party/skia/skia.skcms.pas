{ skia.skcms - how a space of colours is written, by a matrix and a curve, and
  how colours are taken from one to another. After modules/skcms/skcms.cc and
  include/core/SkColorSpace.h of the Skia that is in Chromium 150, and
  Chromium's own skia/ext/skcms_ext.cc. Copyright 2016, 2018 Google Inc.,
  Copyright 2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt and LICENSE.

  What is different here:
  - Only what works on single colours is here: no profiles, and of the curves
    only the kind that sRGB has.
  - skcms and skcms_ext both have the functions of the curves; skcms's are quick
    and a little wrong, and Blink uses them in one place. Here their names end
    in Approximate. }
unit skia.skcms;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}

interface

type
  TSkVector3 = record
    Vals: array[0..2] of Single;
    constructor Create(A, B, C: Single);
  end;

  TSkMatrix3x3 = record
    { first the row, then the column }
    Vals: array[0..2, 0..2] of Single;
  end;

  { C * X + F for X < D, and (A * X + B) ^ G + E from there }
  TSkTransferFunction = record
    G, A, B, C, D, E, F: Single;
  end;

const
  { SkNamedTransferFn }
  kSkTransferSRGB: TSkTransferFunction = (G: 2.4; A: 1 / 1.055; B: 0.055 / 1.055; C: 1 / 12.92; D: 0.04045; E: 0; F: 0);
  kSkTransfer2Dot2: TSkTransferFunction = (G: 2.2; A: 1; B: 0; C: 0; D: 0; E: 0; F: 0);
  kSkTransferLinear: TSkTransferFunction = (G: 1; A: 1; B: 0; C: 0; D: 0; E: 0; F: 0);
  kSkTransferRec2020: TSkTransferFunction = (G: 2.22222; A: 0.909672; B: 0.0903276; C: 0.222222; D: 0.0812429; E: 0;
    F: 0);
  kSkTransferProPhotoRGB: TSkTransferFunction = (G: 1.8; A: 1; B: 0; C: 0; D: 0; E: 0; F: 0);

  { SkNamedGamut: to XYZ with a white of D50 }
  kSkGamutSRGB: TSkMatrix3x3 = (Vals: (
    ($6FA2 / 65536, $6299 / 65536, $24A0 / 65536),
    ($38F5 / 65536, $B785 / 65536, $0F84 / 65536),
    ($0390 / 65536, $18DA / 65536, $B6CF / 65536)));
  { the same for each of the other spaces }
  kSkGamutAdobeRGB: TSkMatrix3x3 = (Vals: (
    ($9C18 / 65536, $348D / 65536, $2631 / 65536),
    ($4FA5 / 65536, $A02C / 65536, $102F / 65536),
    ($04FC / 65536, $0F95 / 65536, $BE9C / 65536)));
  kSkGamutDisplayP3: TSkMatrix3x3 = (Vals: (
    (0.515102, 0.291965, 0.157153),
    (0.241182, 0.692236, 0.0665819),
    (-0.00104941, 0.0418818, 0.784378)));
  kSkGamutRec2020: TSkMatrix3x3 = (Vals: (
    (0.673459, 0.165661, 0.125100),
    (0.279033, 0.675338, 0.0456288),
    (-0.00193139, 0.0299794, 0.797162)));
  { nothing changes }
  kSkGamutXYZ: TSkMatrix3x3 = (Vals: ((1, 0, 0), (0, 1, 0), (0, 0, 1)));

{ False if there is no inverse }
function InvertMatrix(const M: TSkMatrix3x3; out Inverse: TSkMatrix3x3): Boolean;
function ConcatMatrices(const A, B: TSkMatrix3x3): TSkMatrix3x3;
function ApplyMatrix(const M: TSkMatrix3x3; const V: TSkVector3): TSkVector3;
function ApplyInverseMatrix(const M: TSkMatrix3x3; const V: TSkVector3): TSkVector3;
function ApplyTransfer(const T: TSkTransferFunction; const V: TSkVector3): TSkVector3;
function ApplyInverseTransfer(const T: TSkTransferFunction; const V: TSkVector3): TSkVector3;

{ from XYZ with the white at (WX, WY) to that with D50, by Bradford's method }
function AdaptToXYZD50(WX, WY: Single): TSkMatrix3x3;
{ from colours with the primaries at these places to XYZ with D50 }
function PrimariesToXYZD50(RX, RY, GX, GY, BX, BY, WX, WY: Single): TSkMatrix3x3;

function EvaluateTransferApproximate(const T: TSkTransferFunction; X: Single): Single;
function InvertTransferApproximate(const T: TSkTransferFunction): TSkTransferFunction;

implementation

uses Math, libm.singles, blink.math_functions;

constructor TSkVector3.Create(A, B, C: Single);
begin
  Vals[0] := A;
  Vals[1] := B;
  Vals[2] := C;
end;

{ --- matrices }

function InvertMatrix(const M: TSkMatrix3x3; out Inverse: TSkMatrix3x3): Boolean;
var
  A00, A01, A02, A10, A11, A12, B0, B1, B2, B3, B4, B5, Determinant, Factor: Double;
  Row, Column: LongInt;
begin
  Inverse := kSkGamutXYZ;
  { with doubles, as much gets lost here }
  A00 := M.Vals[0, 0];
  A01 := M.Vals[1, 0];
  A02 := M.Vals[2, 0];
  A10 := M.Vals[0, 1];
  A11 := M.Vals[1, 1];
  A12 := M.Vals[2, 1];
  { the parts of which the determinant and the inverse are made }
  B0 := A00 * A11 - A01 * A10;
  B1 := A00 * A12 - A02 * A10;
  B2 := A01 * A12 - A02 * A11;
  B3 := M.Vals[0, 2];
  B4 := M.Vals[1, 2];
  B5 := M.Vals[2, 2];
  Determinant := B0 * B5 - B1 * B4 + B2 * B3;
  if Determinant = 0 then Exit(False);
  Factor := 1 / Determinant;
  { so near to 0 that the numbers do not fit }
  if IsNan(Factor) or (Abs(Factor) > kMaxFloat) then Exit(False);
  { divided once, and not nine times }
  B0 := B0 * Factor;
  B1 := B1 * Factor;
  B2 := B2 * Factor;
  B3 := B3 * Factor;
  B4 := B4 * Factor;
  B5 := B5 * Factor;
  { the rest is written out }
  Inverse.Vals[0, 0] := A11 * B5 - A12 * B4;
  Inverse.Vals[1, 0] := A02 * B4 - A01 * B5;
  Inverse.Vals[2, 0] := B2;
  Inverse.Vals[0, 1] := A12 * B3 - A10 * B5;
  Inverse.Vals[1, 1] := A00 * B5 - A02 * B3;
  Inverse.Vals[2, 1] := -B1;
  Inverse.Vals[0, 2] := A10 * B4 - A11 * B3;
  Inverse.Vals[1, 2] := A01 * B3 - A00 * B4;
  Inverse.Vals[2, 2] := B0;
  { none of the results may have got too large }
  for Row := 0 to 2 do
    for Column := 0 to 2 do
      if IsNan(Inverse.Vals[Row, Column]) or IsInfinite(Inverse.Vals[Row, Column]) then Exit(False);
  Result := True;
end;

{ A after B }
function ConcatMatrices(const A, B: TSkMatrix3x3): TSkMatrix3x3;
var Row, Column: LongInt;
begin
  for Row := 0 to 2 do
    for Column := 0 to 2 do
      { a row of A times a column of B }
      Result.Vals[Row, Column] := A.Vals[Row, 0] * B.Vals[0, Column] + A.Vals[Row, 1] * B.Vals[1, Column] +
        A.Vals[Row, 2] * B.Vals[2, Column];
end;

{ a colour through a matrix }
function ApplyMatrix(const M: TSkMatrix3x3; const V: TSkVector3): TSkVector3;
var Row: LongInt; Sum: TSkVector3;
begin
  for Row := 0 to 2 do
    Sum.Vals[Row] := M.Vals[Row, 0] * V.Vals[0] + M.Vals[Row, 1] * V.Vals[1] + M.Vals[Row, 2] * V.Vals[2];
  { kept apart, as V may be the same }
  Result := Sum;
end;

{ and the way back }
function ApplyInverseMatrix(const M: TSkMatrix3x3; const V: TSkVector3): TSkVector3;
var Inverse: TSkMatrix3x3; Found: Boolean;
begin
  { nothing would change }
  if CompareByte(M, kSkGamutXYZ, SizeOf(M)) = 0 then Exit(V);
  Found := InvertMatrix(M, Inverse);
  Assert(Found);
  Result := ApplyMatrix(Inverse, V);
end;

{ --- curves }

function EvaluateTransfer(const T: TSkTransferFunction; X: Single): Single;
var Sign, AbsX, Base: Single;
begin
  { below 0 the curve is the same, but turned round }
  if X < 0 then Sign := -1 else Sign := 1;
  AbsX := Abs(X);
  { the straight part, near black }
  if AbsX <= T.D then Exit(Sign * (T.C * AbsX + T.F));
  { rounding may lead to a little less than 0 }
  Base := StdMax(Single(T.A * AbsX + T.B), Single(0));
  if T.G = 1 then Exit(Sign * (Base + T.E));
  Result := Sign * (PowF(Base, T.G) + T.E);
end;

{ C, D and F of the inverse, and G, A, B and E but for the last step. AtD is what the upper part of T is at D, and
  Factor is A to the power of -G }
function StartInverse(const T: TSkTransferFunction; AtD, Factor: Single; out Inverse: TSkTransferFunction): Boolean;
var Lower: Single;
begin
  Inverse := Default(TSkTransferFunction);
  Lower := T.C * T.D + T.F;
  { the two parts do not meet, so there is no single inverse }
  if Abs(Lower - AtD) > 1 / 512 then Exit(False);
  Inverse.D := Lower;
  { the straight part has a length }
  if Inverse.D > 0 then
  begin
    Inverse.C := Single(1) / T.C;
    Inverse.F := -T.F / T.C;
  end;
  Inverse.G := Single(1) / T.G;
  Inverse.A := Factor;
  Inverse.B := -Factor * T.E;
  Inverse.E := -T.B / T.A;
  if Inverse.A < 0 then Exit(False);
  { the power must not get anything below 0 }
  if Inverse.A * Inverse.D + Inverse.B < 0 then Inverse.B := -Inverse.A * Inverse.D;
  Result := True;
end;

function InvertTransfer(const T: TSkTransferFunction; out Inverse: TSkTransferFunction): Boolean;
var AtOne, Sign: Single;
begin
  if not StartInverse(T, PowF(T.A * T.D + T.B, T.G) + T.E, PowF(T.A, -T.G), Inverse) then Exit(False);
  { so that 1 stays 1 there and back }
  AtOne := EvaluateTransfer(T, 1);
  if IsNan(AtOne) or IsInfinite(AtOne) then Exit(False);
  if AtOne < 0 then Sign := -1 else Sign := 1;
  AtOne := AtOne * Sign;
  { 1 is in the straight part, or in the curved one }
  if AtOne < Inverse.D then Inverse.F := Single(1) - Sign * Inverse.C * AtOne
  else Inverse.E := Single(1) - Sign * PowF(Inverse.A * AtOne + Inverse.B, Inverse.G);
  Result := True;
end;

{ the curve for each channel }
function ApplyTransfer(const T: TSkTransferFunction; const V: TSkVector3): TSkVector3;
begin
  Result := TSkVector3.Create(EvaluateTransfer(T, V.Vals[0]), EvaluateTransfer(T, V.Vals[1]),
    EvaluateTransfer(T, V.Vals[2]));
end;

{ back through the curve }
function ApplyInverseTransfer(const T: TSkTransferFunction; const V: TSkVector3): TSkVector3;
var Inverse: TSkTransferFunction; Found: Boolean;
begin
  { nothing would change }
  if CompareByte(T, kSkTransferLinear, SizeOf(T)) = 0 then Exit(V);
  Found := InvertTransfer(T, Inverse);
  Assert(Found);
  Result := ApplyTransfer(Inverse, V);
end;

{ --- spaces }

function AdaptToXYZD50(WX, WY: Single): TSkMatrix3x3;
const
  ToCones: TSkMatrix3x3 = (Vals: ((0.8951, 0.2664, -0.1614), (-0.7502, 1.7135, 0.0367), (0.0389, -0.0685, 1.0296)));
  FromCones: TSkMatrix3x3 = (Vals: ((0.9869929, -0.1470543, 0.1599627), (0.4323053, 0.5183603, 0.0492912),
    (-0.0085287, 0.0400428, 0.9684867)));
  D50: TSkVector3 = (Vals: (0.96422, 1, 0.82521));
var Source, Target: TSkVector3; I: LongInt;
begin
  Assert((WX >= 0) and (WX <= 1) and (WY >= 0) and (WY <= 1));
  { the two whites as the eye's three receptors see them }
  Source := ApplyMatrix(ToCones, TSkVector3.Create(WX / WY, 1, (Single(1) - WX - WY) / WY));
  Target := ApplyMatrix(ToCones, D50);
  Result := Default(TSkMatrix3x3);
  { each of the three is made stronger or weaker by itself }
  for I := 0 to 2 do Result.Vals[I, I] := Target.Vals[I] / Source.Vals[I];
  Result := ConcatMatrices(FromCones, ConcatMatrices(Result, ToCones));
end;

function PrimariesToXYZD50(RX, RY, GX, GY, BX, BY, WX, WY: Single): TSkMatrix3x3;
var Primaries, Inverse, Scale: TSkMatrix3x3; XYZ: TSkVector3; I: LongInt; Found: Boolean;
begin
  { the three numbers of each primary add up to 1 }
  Primaries.Vals[0, 0] := RX;
  Primaries.Vals[0, 1] := GX;
  Primaries.Vals[0, 2] := BX;
  Primaries.Vals[1, 0] := RY;
  Primaries.Vals[1, 1] := GY;
  Primaries.Vals[1, 2] := BY;
  Primaries.Vals[2, 0] := Single(1) - RX - RY;
  Primaries.Vals[2, 1] := Single(1) - GX - GY;
  Primaries.Vals[2, 2] := Single(1) - BX - BY;
  Found := InvertMatrix(Primaries, Inverse);
  Assert(Found);
  { how much of each primary makes this white }
  XYZ := ApplyMatrix(Inverse, TSkVector3.Create(WX / WY, 1, (Single(1) - WX - WY) / WY));
  Scale := Default(TSkMatrix3x3);
  for I := 0 to 2 do Scale.Vals[I, I] := XYZ.Vals[I];
  Result := ConcatMatrices(AdaptToXYZD50(WX, WY), ConcatMatrices(Primaries, Scale));
end;

{ --- the quick ones }

const
  { typed, as an untyped one would be a Double }
  kLogOffset: Single = 124.225514990;
  kLogFactor: Single = 1.498030302;
  kLogDividend: Single = 1.725879990;
  kLogDivisor: Single = 0.3520887068;
  kExpOffset: Single = 121.274057500;
  kExpFactor: Single = 1.490129070;
  kExpDividend: Single = 27.728023300;
  kExpDivisor: Single = 4.84252568;
  kMantissa: Single = 8388608;
  kOne: Single = 1;

{ from the bits of a number, without a call to the library }
function Log2Approximate(X: Single): Single;
var Bits: LongInt absolute X; M: Single; MantissaBits: LongInt absolute M; E: Single;
begin
  { the bits of a number are nearly its logarithm already }
  E := Single(Bits) * (kOne / kMantissa);
  { the same digits, but between 0.5 and 1 }
  MantissaBits := (Bits and $007FFFFF) or $3F000000;
  Result := E - kLogOffset - kLogFactor * M - kLogDividend / (kLogDivisor + M);
end;

function Exp2Approximate(X: Single): Single;
var Fraction, Value: Single; Bits: LongInt; BitsAsSingle: Single absolute Bits;
begin
  { too large or too small for a number of this kind }
  if X > 128 then Exit(Infinity);
  if X < -127 then Exit(0);
  Fraction := X - Single(Floor(X));
  Value := kMantissa * (X + kExpOffset - kExpFactor * Fraction + kExpDividend / (kExpDivisor - Fraction));
  if Value >= 2147483648 then Exit(Infinity);
  if Value < 0 then Exit(0);
  { the bits of the number that is looked for }
  Bits := Trunc(Value);
  Result := BitsAsSingle;
end;

function PowApproximate(X, Y: Single): Single;
begin
  if X <= 0 then Exit(0);
  if X = 1 then Exit(1);
  { a power is a product of logarithms }
  Result := Exp2Approximate(Log2Approximate(X) * Y);
end;

{ good enough for bytes, and much faster }
function EvaluateTransferApproximate(const T: TSkTransferFunction; X: Single): Single;
var Sign: Single;
begin
  { below 0 it is the same curve turned round }
  if X < 0 then Sign := -1 else Sign := 1;
  X := X * Sign;
  { the straight part, or the curved one }
  if X < T.D then Result := Sign * (T.C * X + T.F)
  else Result := Sign * (PowApproximate(T.A * X + T.B, T.G) + T.E);
end;

{ the curve that undoes this one }
function InvertTransferApproximate(const T: TSkTransferFunction): TSkTransferFunction;
var AtOne, Sign: Single; Found: Boolean;
begin
  Found := StartInverse(T, PowApproximate(T.A * T.D + T.B, T.G) + T.E, PowApproximate(T.A, -T.G), Result);
  Assert(Found);
  { so that 1 stays 1 there and back }
  AtOne := EvaluateTransferApproximate(T, 1);
  if AtOne < 0 then Sign := -1 else Sign := 1;
  AtOne := AtOne * Sign;
  if AtOne < Result.D then Result.F := Single(1) - Sign * Result.C * AtOne
  else Result.E := Single(1) - Sign * PowApproximate(Result.A * AtOne + Result.B, Result.G);
end;

end.
