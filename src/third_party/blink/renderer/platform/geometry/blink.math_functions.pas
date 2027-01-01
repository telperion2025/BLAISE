{ blink.math_functions - what the functions of CSS's calc() work out: rounding to
  steps, angles in degrees, and random numbers. After Chromium 150's
  third_party/blink/renderer/platform/geometry/math_functions.h and .cc, with
  what they need of platform/wtf/math_extras.h and
  ui/gfx/geometry/sin_cos_degrees.h. Copyright 2022 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - TCalculationOperator is the only kind of operator that these take; it is
    from calculation_expression_node.h.
  - Fmod is written out, as Free Pascal's own loses digits when A is much
    larger than B. }
unit blink.math_functions;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$scopedenums on}{$excessprecision off}

interface

type
  TCalculationOperator = (
    kAdd, kSubtract,
    { a division becomes these two; kDivide is there only while a calculation is read }
    kMultiply, kInvert, kDivide,
    kMin, kMax, kClamp, kRoundNearest, kRoundUp, kRoundDown, kRoundToZero, kMod, kRem, kLog, kExp, kSqrt, kHypot,
    kAbs, kSign, kProgress, kContainerProgress, kCalcSize, kMediaProgress, kPow, kSin, kCos, kTan, kAsin, kAcos,
    kAtan, kAtan2, kRandom);

const
  { Free Pascal's MaxSingle and MaxDouble are rounded to two digits }
  kMaxFloat: Single = 3.4028234663852886e38;
  kMaxDouble: Double = 1.7976931348623157e308;

{ exact, with the sign of A }
function Fmod(A, B: Double): Double;
function SignBit(A: Double): Boolean; inline;
function CopySign(Value, Sign: Double): Double; inline;
{ A if one of them is no number, as in C++ }
function StdMin(A, B: Single): Single; overload; inline;
function StdMin(A, B: Double): Double; overload; inline;
function StdMax(A, B: Single): Single; overload; inline;
function StdMax(A, B: Double): Double; overload; inline;
{ never infinite; NaN stays }
function ClampToFloat(Value: Double): Single; overload;
function ClampToFloat(Value: Double; Lowest, Highest: Single): Single; overload;
{ the nearest whole number that fits; 0 for NaN }
function ClampToInteger(Value: Double): LongInt;
{ equal, where 0 and -0 are not, and NaN is equal to NaN }
function EqualsPreservingZeroSign(A, B: Single): Boolean; overload;
function EqualsPreservingZeroSign(A, B: Double): Boolean; overload;

{ as those of C++ for all numbers, with infinity or NaN where there is no answer. Exact where it is a power of 2 }
function StdLog(A: Double): Double;
function StdLog2(A: Double): Double;
function StdPow(Base, Exponent: Double): Double;
function StdHypot(A, B: Double): Double;

function Deg2rad(A: Double): Double; inline;
function Rad2deg(A: Double): Double; inline;
{ exact at the multiples of 90, and TanDegrees at those of 45 }
function SinDegrees(Degrees: Double): Double;
function CosDegrees(Degrees: Double): Double;
function TanDegrees(Degrees: Double): Double;

{ kSin to kTan take degrees, kAsin to kAtan2 return them. B is for kAtan2 only }
function EvaluateTrigonometricFunction(Op: TCalculationOperator; A: Double; B: Double = 0): Double;
{ kRoundNearest to kRem }
function EvaluateSteppedValueFunction(Op: TCalculationOperator; A, B: Double): Double; overload;
function EvaluateSteppedValueFunction(Op: TCalculationOperator; A, B: Single): Single; overload;
function EvaluateRoundDownFunction(A, B: Double): Double; overload;
function EvaluateSignFunction(A: Double): Double;
{ RandomBase is from 0 to 1 }
function ComputeCSSRandomValue(RandomBase, Min, Max: Double; HasStep: Boolean = False; Step: Double = 0): Double;

implementation

uses Math, base.numerics.safe_conversions;

{ the highest bit of a Double }
const kSignMask = QWord($8000000000000000);

function SignBit(A: Double): Boolean;
begin
  { as a whole number, below 0 means that this bit is set }
  Result := PInt64(@A)^ < 0;
end;

function CopySign(Value, Sign: Double): Double;
var Bits: QWord;
begin
  { the bits of the one with the sign of the other }
  Bits := (PQWord(@Value)^ and not kSignMask) or (PQWord(@Sign)^ and kSignMask);
  Result := PDouble(@Bits)^;
end;

function StdMin(A, B: Single): Single;
begin
  { with NaN the comparison is False, and A stays }
  if B < A then Result := B else Result := A;
end;

function StdMin(A, B: Double): Double;
begin
  if B < A then Result := B else Result := A;
end;

function StdMax(A, B: Single): Single;
begin
  if A < B then Result := B else Result := A;
end;

function StdMax(A, B: Double): Double;
begin
  if A < B then Result := B else Result := A;
end;

function ClampToFloat(Value: Double): Single;
begin
  Result := ClampToFloat(Value, -kMaxFloat, kMaxFloat);
end;

function ClampToFloat(Value: Double; Lowest, Highest: Single): Single;
begin
  { NaN fails both comparisons and goes through }
  if Value >= Highest then Result := Highest
  else if Value <= Lowest then Result := Lowest
  else Result := Value;
end;

function EqualsPreservingZeroSign(A, B: Single): Boolean;
begin
  { the same bits, or equal and not 0 }
  Result := (PLongWord(@A)^ = PLongWord(@B)^) or ((A = B) and (A <> 0));
end;

function EqualsPreservingZeroSign(A, B: Double): Boolean;
begin
  Result := (PQWord(@A)^ = PQWord(@B)^) or ((A = B) and (A <> 0));
end;

{ the two parts of A, which is not negative: A = Fraction * 2^Power. Fraction has its 53rd bit set }
procedure TakeApart(A: Double; out Fraction: QWord; out Power: LongInt);
var Bits: QWord;
begin
  Bits := PQWord(@A)^;
  Fraction := Bits and ((QWord(1) shl 52) - 1);
  { the exponent, since the sign is not set }
  Power := Bits shr 52;
  if Power <> 0 then Fraction := Fraction or (QWord(1) shl 52)
  else
  begin
    { a very small number has no hidden bit: it is shifted until it has one }
    Power := 1;
    while Fraction < QWord(1) shl 52 do
    begin
      Fraction := Fraction shl 1;
      Dec(Power);
    end;
  end;
end;

function Fmod(A, B: Double): Double;
var
  X, Y, Bits: QWord;
  PowerX, PowerY: LongInt;
begin
  { there is no rest }
  if IsNan(A) or IsNan(B) or IsInfinite(A) or (B = 0) then Exit(NaN);
  { nothing to take away }
  if IsInfinite(B) or (Abs(A) < Abs(B)) then Exit(A);
  if Abs(A) = Abs(B) then Exit(CopySign(0, A));
  TakeApart(Abs(A), X, PowerX);
  TakeApart(Abs(B), Y, PowerY);
  { a long division in which only the rest counts }
  while PowerX > PowerY do
  begin
    { the rest is always smaller than B after this }
    if X >= Y then X := X - Y;
    X := X shl 1;
    Dec(PowerX);
  end;
  if X >= Y then X := X - Y;
  if X = 0 then Exit(CopySign(0, A));
  { back to a fraction with 53 bits }
  while X < QWord(1) shl 52 do
  begin
    X := X shl 1;
    Dec(PowerX);
  end;
  { without the hidden bit }
  if PowerX > 0 then Bits := (X and ((QWord(1) shl 52) - 1)) or (QWord(PowerX) shl 52)
  { too small for one }
  else Bits := X shr (1 - PowerX);
  Result := CopySign(PDouble(@Bits)^, A);
end;

function Deg2rad(A: Double): Double;
begin
  Result := A * (Pi / 180);
end;

function Rad2deg(A: Double): Double;
begin
  Result := A * (180 / Pi);
end;

{ if Degrees is a multiple of Part, which one, from 0 on }
function IsMultiple(Degrees, Part: Double; Around: LongInt; out Which: LongInt): Boolean;
var N: Double;
begin
  Which := 0;
  { beyond this it would not fit into a LongInt, and nobody needs it }
  if not (Abs(Degrees) < 90000000) then Exit(False);
  N := Degrees / Part;
  Which := Trunc(N);
  Result := Which = N;
  { around the circle. This is also right below 0 }
  Which := Which and (Around - 1);
end;

function SinDegrees(Degrees: Double): Double;
{ at 0, 90, 180 and 270 }
const Values: array[0..3] of Double = (0, 1, 0, -1);
var Which: LongInt;
begin
  if IsMultiple(Degrees, 90, 4, Which) then Exit(Values[Which]);
  if IsNan(Degrees) or IsInfinite(Degrees) then Exit(NaN);
  Result := Sin(Deg2rad(Degrees));
end;

function CosDegrees(Degrees: Double): Double;
const Values: array[0..3] of Double = (1, 0, -1, 0);
var Which: LongInt;
begin
  if IsMultiple(Degrees, 90, 4, Which) then Exit(Values[Which]);
  if IsNan(Degrees) or IsInfinite(Degrees) then Exit(NaN);
  Result := Cos(Deg2rad(Degrees));
end;

function TanDegrees(Degrees: Double): Double;
var Which: LongInt;
begin
  if IsNan(Degrees) or IsInfinite(Degrees) then Exit(NaN);
  if not IsMultiple(Degrees, 45, 8, Which) then Exit(Tan(Deg2rad(Degrees)));
  { the eighths of a circle }
  case Which of
    1, 5: Result := 1;
    2: Result := Infinity;
    3, 7: Result := -1;
    6: Result := NegInfinity;
    else Result := 0;
  end;
end;

function EvaluateTrigonometricFunction(Op: TCalculationOperator; A, B: Double): Double;
begin
  Result := NaN;
  case Op of
    TCalculationOperator.kSin: Result := SinDegrees(A);
    TCalculationOperator.kCos: Result := CosDegrees(A);
    TCalculationOperator.kTan: Result := TanDegrees(A);
    TCalculationOperator.kAsin:
      if Abs(A) <= 1 then
        { with the sign of 0 }
        if A = 0 then Result := A else Result := Rad2deg(ArcSin(A));
    TCalculationOperator.kAcos:
      if Abs(A) <= 1 then Result := Rad2deg(ArcCos(A));
    TCalculationOperator.kAtan:
      if IsInfinite(A) then Result := CopySign(90, A)
      else if A = 0 then Result := A
      else if not IsNan(A) then Result := Rad2deg(ArcTan(A));
    TCalculationOperator.kAtan2:
      if IsNan(A) or IsNan(B) then Result := NaN
      { all of the special cases of C++ }
      else if A = 0 then
        { to the left, it is half a circle }
        if SignBit(B) then Result := CopySign(180, A) else Result := A
      else if IsInfinite(A) then
        if not IsInfinite(B) then Result := CopySign(90, A)
        else if B > 0 then Result := CopySign(45, A)
        else Result := CopySign(135, A)
      else if IsInfinite(B) then
        if B > 0 then Result := CopySign(0, A) else Result := CopySign(180, A)
      { up and to the right as in mathematics, now in degrees }
      else Result := Rad2deg(ArcTan2(A, B));
  end;
end;

{ the multiples of B at both sides of A. T is Single or Double: the sums are made with as many digits as in the
  original }
procedure GetNearestMultiples<T>(A, B: T; out Lower, Upper: T);
var
  C, Other: T;
  IsNegative: Boolean;
begin
  IsNegative := A < 0;
  { only for numbers above 0, as the sign is put back at the end }
  A := Abs(A);
  B := Abs(B);
  { how far the lower one is away }
  C := -Fmod(A, B);
  { the upper one is A - rest + B, whose sum depends on the order }
  Lower := A + C;
  { by size, so that nothing is lost when one is very small }
  if Abs(A) > Abs(C) then
  begin
    Other := A; A := C; C := Other;
  end;
  if Abs(A) > Abs(B) then
  begin
    Other := A; A := B; B := Other;
  end;
  if Abs(B) > Abs(C) then
  begin
    Other := B; B := C; C := Other;
  end;
  { the two smallest first }
  Upper := A + B;
  Upper := Upper + C;
  { the two change places }
  if IsNegative then
  begin
    Other := -Lower;
    Lower := -Upper;
    Upper := Other;
  end;
end;

{ as floor, but in steps of B }
function RoundDown<T>(A, B: T): T;
var Lower, Upper: T;
begin
  GetNearestMultiples<T>(A, B, Lower, Upper);
  if IsInfinite(A) or not IsInfinite(B) then Result := Lower
  { with an infinite step there are only 0 and the infinities }
  else if A = 0 then Result := A
  else if SignBit(A) then Result := NegInfinity
  else Result := 0;
end;

{ round(), mod() and rem() of CSS }
function Stepped<T>(Op: TCalculationOperator; A, B: T): T;
var
  Lower, Upper, Distance, Half, Other: T;
  IsRound, IsNegative: Boolean;
begin
  IsRound := Op in [TCalculationOperator.kRoundNearest..TCalculationOperator.kRoundToZero];
  { no steps, or nothing that could be told }
  if (B = 0) or (IsInfinite(A) and IsInfinite(B)) then Exit(NaN);
  { it is a multiple already }
  if IsRound and ((Fmod(A, B) = 0) or IsInfinite(A)) then Exit(A);
  if not IsRound and IsInfinite(A) then Exit(NaN);
  GetNearestMultiples<T>(A, B, Lower, Upper);
  Result := NaN;
  case Op of
    TCalculationOperator.kRoundNearest:
      begin
        if IsInfinite(B) then Exit(CopySign(0, A));
        IsNegative := A < 0;
        { the one nearer to 0 is taken as the lower one }
        if IsNegative then
        begin
          Other := Lower; Lower := Upper; Upper := Other;
        end;
        Distance := Abs(Fmod(A, B));
        Half := Abs(B) / 2;
        { halves go up, towards the larger number }
        if (Distance < Half) or (IsNegative and (Distance = Half)) then Result := Lower else Result := Upper;
      end;
    TCalculationOperator.kRoundUp:
      if not IsInfinite(B) then Result := Upper
      else if A = 0 then Result := A
      else if SignBit(A) then Result := CopySign(0, -1)
      else Result := Infinity;
    TCalculationOperator.kRoundDown: Result := RoundDown<T>(A, B);
    TCalculationOperator.kRoundToZero:
      if IsInfinite(B) then Result := CopySign(0, A)
      else if Abs(Upper) < Abs(Lower) then Result := Upper
      else Result := Lower;
    { mod has the sign of B, and rem that of A }
    TCalculationOperator.kMod:
      begin
        if IsInfinite(B) and (SignBit(A) <> SignBit(B)) then Exit(NaN);
        Result := Fmod(A, B);
        { the sign of 0 as well }
        if Result = 0 then Result := CopySign(0, B)
        else if SignBit(Result) <> SignBit(B) then Result := Result + B;
      end;
    TCalculationOperator.kRem: Result := Fmod(A, B);
  end;
end;

function EvaluateSteppedValueFunction(Op: TCalculationOperator; A, B: Double): Double;
begin
  Result := Stepped<Double>(Op, A, B);
end;

function EvaluateSteppedValueFunction(Op: TCalculationOperator; A, B: Single): Single;
begin
  Result := Stepped<Single>(Op, A, B);
end;

function EvaluateRoundDownFunction(A, B: Double): Double;
begin
  Result := RoundDown<Double>(A, B);
end;

function ClampToInteger(Value: Double): LongInt;
begin
  if IsNan(Value) then Result := 0
  else if Value >= High(LongInt) then Result := High(LongInt)
  else if Value <= Low(LongInt) then Result := Low(LongInt)
  { cut off }
  else Result := Trunc(Value);
end;

function StdLog(A: Double): Double;
begin
  if IsNan(A) or (A < 0) then Result := NaN
  else if A = 0 then Result := NegInfinity
  else if IsInfinite(A) then Result := A
  { all that Ln can do }
  else Result := Ln(A);
end;

function StdLog2(A: Double): Double;
var
  Mantissa: Double;
  Exponent: LongInt;
begin
  if IsNan(A) or (A <= 0) or IsInfinite(A) then Exit(StdLog(A));
  Frexp(A, Mantissa, Exponent);
  { a power of 2 has an exact logarithm }
  if Mantissa = 0.5 then Result := Exponent - 1 else Result := Exponent + Ln(Mantissa) / Ln(Double(2));
end;

function StdPow(Base, Exponent: Double): Double;
var IsOdd: Boolean;
begin
  if (Exponent = 0) or (Base = 1) then Exit(1);
  if IsNan(Base) or IsNan(Exponent) then Exit(NaN);
  { all that has no simple answer, one by one }
  if IsInfinite(Exponent) then
  begin
    if Abs(Base) = 1 then Result := 1
    else if (Abs(Base) > 1) = (Exponent > 0) then Result := Infinity
    else Result := 0;
    Exit;
  end;
  { from 2 to the 53rd on every number is even }
  IsOdd := (Abs(Exponent) < 9007199254740992) and (Frac(Exponent) = 0) and (Frac(Exponent / 2) <> 0);
  if (Base = 0) or IsInfinite(Base) then
  begin
    { 0 to a power below 0 is infinite as well }
    if (Base = 0) = (Exponent > 0) then Result := 0 else Result := Infinity;
    { the sign stays only with an odd one }
    if IsOdd and SignBit(Base) then Result := -Result;
  end
  { there is no such root }
  else if (Base < 0) and (Frac(Exponent) <> 0) then Result := NaN
  else if Exponent = 0.5 then Result := Sqrt(Base)
  else Result := Power(Base, Exponent);
end;

function StdHypot(A, B: Double): Double;
var T: Double;
begin
  A := Abs(A);
  B := Abs(B);
  if IsInfinite(A) or IsInfinite(B) then Exit(Infinity);
  { A is the larger one }
  if A < B then
  begin
    T := A;
    A := B;
    B := T;
  end;
  { over a wide range the squares neither overflow nor vanish }
  if (A = 0) or IsNan(A) or IsNan(B) then Result := A + B
  else if (A < 1e150) and (A > 1e-140) then Result := Sqrt(A * A + B * B)
  { with a quotient, so that no square gets too large }
  else Result := A * Sqrt(1 + Sqr(B / A));
end;

function EvaluateSignFunction(A: Double): Double;
begin
  { 0, -0 and NaN are their own signs }
  if (A = 0) or IsNan(A) then Result := A
  else if A > 0 then Result := 1
  else Result := -1;
end;

function ComputeCSSRandomValue(RandomBase, Min, Max: Double; HasStep: Boolean; Step: Double): Double;
var N, Index: LongInt;
begin
  { the limits may come in the wrong order }
  if Max < Min then Max := Min;
  if IsInfinite(Min) then Exit(Min);
  if IsInfinite(Max - Min) or IsNan(Min) or IsNan(Max) then Exit(NaN);
  { anywhere between them }
  if not HasStep then Exit(Min + RandomBase * (Max - Min));
  if IsInfinite(Step) then Exit(Min);
  if IsNan(Step) then Exit(NaN);
  { a step that is no step }
  if Step <= 0 then Exit(Min + RandomBase * (Max - Min));
  { how many steps fit in }
  N := saturated_cast<LongInt>((Max - Min) / Step);
  { each of the N + 1 values is as likely as the others }
  Index := saturated_cast<LongInt>(EvaluateRoundDownFunction(RandomBase * (Double(N) + 1), 1));
  Result := Min + Index * Step;
end;

end.
