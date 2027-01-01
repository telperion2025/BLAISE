{ libm.singles - sines, logarithms, powers and so on of single numbers, wrong in the last bit
  just where those of the GNU C library are, on which Chromium runs under Linux. After Arm's
  optimized-routines (math/powf.c, logf.c, log2f.c, sinf.c, cosf.c, sincosf.h and their tables), which
  that library took over, and its own (2.39) sysdeps/ieee754/flt-32/s_atanf.c, e_atan2f.c,
  e_acosf.c, k_tanf.c, s_tanf.c and s_cbrtf.c. Copyright (c) 2017-2021 Arm Limited. Copyright
  (C) 1993 by Sun Microsystems, Inc. All rights reserved. Copyright (C) 1997-2024 Free Software
  Foundation, Inc. Pascal version copyright (c) 2026 Andrew Christison. See licences/libm.txt, and
  for CbrtF LGPL 2.1 or later, see licences/lgpl-2.1.txt.

  What is different here: no errors are reported, and the exceptions of the processor are not
  looked after. }
unit libm.singles;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}

interface

{ angles in radians }
function SinF(X: Single): Single;
function CosF(X: Single): Single;
function TanF(X: Single): Single;
function AcosF(X: Single): Single;
function AtanF(X: Single): Single;
function Atan2F(Y, X: Single): Single;
function LogF(X: Single): Single;
function Log2F(X: Single): Single;
function PowF(Base, Exponent: Single): Single;
function CbrtF(X: Single): Single;

implementation

uses Math;

const
  { the bits of infinity. With all of them set a number is infinite, or not a number }
  kInfinityBits = $7F800000;

{ the 32 bits a single number is made of }
function BitsOf(X: Single): LongWord; inline;
begin
  Result := PLongWord(@X)^;
end;

{ and the number that is made of these bits }
function SingleOf(Bits: LongWord): Single; inline;
begin
  Result := PSingle(@Bits)^;
end;

{ --- sine and cosine }

const
  { 2 / Pi times 2 ** 24, so that the quarter turns stand in the upper bits of a whole number }
  kTwoOverPi: Double = 10680707.430881744;
  kHalfPi: Double = 1.5707963267948966;
  { 2 Pi / 2 ** 64 }
  kPi63: Double = 3.4061215800865545e-19;

  { the series for the cosine: what each even power is multiplied by }
  kCosine: array[0..4] of Double = (1, -0.49999999725108224, 0.041666623324344516,
    -0.0013886763794376041, 2.4390450703564542e-05);
  { and that for the sine, without the first term, which is 1 }
  kSine: array[1..3] of Double = (-0.16666654943701084, 0.0083321781461388536, -0.00019517298981385725);

  { 4 / Pi, each eight bits further }
  kInversePi: array[0..23] of LongWord = (
    $A2, $A2F9, $A2F983, $A2F9836E, $F9836E4E, $836E4E44, $6E4E4415, $4E441529,
    $441529FC, $1529FC27, $29FC2757, $FC2757D1, $2757D1F5, $57D1F534, $D1F534DD, $F534DDC0,
    $34DDC0DB, $DDC0DB62, $C0DB6295, $DB629599, $6295993C, $95993C43, $993C4390, $3C439041);

{ X between -Pi / 4 and Pi / 4, and X2 its square }
function SinePart(X, X2: Double): Double; inline;
var X3, S1: Double;
begin
  X3 := X * X2;
  S1 := kSine[2] + X2 * kSine[3];
  Result := X + X3 * kSine[1] + X3 * X2 * S1;
end;

{ the cosine of an angle of which only the square X2 is needed }
function CosinePart(X2: Double): Double; inline;
var X4, C1, C2: Double;
begin
  X4 := X2 * X2;
  C2 := kCosine[3] + X2 * kCosine[4];
  C1 := kCosine[0] + X2 * kCosine[1];
  Result := C1 + X4 * kCosine[2] + X4 * X2 * C2;
end;

{ takes away as many quarter turns as there are }
function ReduceAngle(X: Single; out Quadrant: LongInt): Double;
var Bits, Part: LongWord; First: LongInt; Low, Middle, N: QWord;
begin
  { a small angle: one multiplication tells the number of quarter turns }
  if Abs(X) < 120 then
  begin
    Result := X;
    Quadrant := SarLongint(LongInt(Trunc(Result * kTwoOverPi)) + $800000, 24);
    Exit(Result - Quadrant * kHalfPi);
  end;
  { a large one: it is multiplied by a piece of 4 / Pi long enough for its size, in whole numbers }
  Bits := BitsOf(X);
  First := (Bits shr 26) and 15;
  Part := LongWord(((Bits and $FFFFFF) or $800000) shl ((Bits shr 23) and 7));
  Middle := (QWord(Part) * kInversePi[First + 8]) shr 32;
  Low := (Middle or (QWord(LongWord(Part * kInversePi[First])) shl 32)) + QWord(Part) * kInversePi[First + 4];
  { the upper two bits, rounded, are the quarter turns, and what is left is the angle }
  N := (Low + (QWord(1) shl 61)) shr 62;
  Low := Low - N shl 62;
  Result := Int64(Low) * kPi63;
  Quadrant := N;
  if X < 0 then
  begin
    Result := -Result;
    Quadrant := -Quadrant;
  end;
end;

{ of which it is this many quarter turns further }
function SineOf(X: Single; Turns: LongInt): Single;
var Rest, Value: Double; Quadrant: LongInt;
begin
  Rest := ReduceAngle(X, Quadrant);
  Quadrant := Quadrant + Turns;
  { an odd number of quarter turns makes a cosine of a sine }
  if Odd(Quadrant) then Value := CosinePart(Rest * Rest) else Value := SinePart(Rest, Rest * Rest);
  { and the second half of the turn has the other sign }
  if Quadrant and 2 <> 0 then Value := -Value;
  Result := Value;
end;

function SinF(X: Single): Single;
begin
  { neither infinity nor NaN has a sine }
  if BitsOf(X) and kInfinityBits = kInfinityBits then Exit(NaN);
  { 2 ** -12 }
  if Abs(X) < 0.000244140625 then Exit(X);
  Result := SineOf(X, 0);
end;

function CosF(X: Single): Single;
begin
  if BitsOf(X) and kInfinityBits = kInfinityBits then Exit(NaN);
  { and its cosine is 1 }
  if Abs(X) < 0.000244140625 then Exit(1);
  { the cosine is the sine one quarter turn further on }
  Result := SineOf(X, 1);
end;

{ --- tangent, and back }

const
  { of 0.5, 1, 1.5 and infinity, and how much is missing }
  kAtanHigh: array[0..3] of Single = (4.6364760399e-01, 7.8539812565e-01, 9.8279368877e-01, 1.5707962513e+00);
  kAtanLow: array[0..3] of Single = (5.0121582440e-09, 3.7748947079e-08, 3.4473217170e-08, 7.5497894159e-08);
  { the series for the tangent }
  kTangent: array[0..12] of Single = (3.3333334327e-01, 1.3333334029e-01, 5.3968254477e-02,
    2.1869488060e-02, 8.8632395491e-03, 3.5920790397e-03, 1.4562094584e-03, 5.8804126456e-04,
    2.4646313977e-04, 7.8179444245e-05, 7.1407252108e-05, -1.8558637748e-05, 2.5907305826e-05);
  { the series for the arc cosine: a fraction, this one is above the line }
  kArcCosine: array[0..5] of Single = (1.6666667163e-01, -3.2556581497e-01, 2.0121252537e-01,
    -4.0055535734e-02, 7.9153501429e-04, 3.4793309169e-05);
  { and this one below it }
  kArcCosineBelow: array[1..4] of Single = (-2.4033949375e+00, 2.0209457874e+00, -6.8828397989e-01,
    7.7038154006e-02);
  { the series for the arc tangent }
  kAtan: array[0..10] of Single = (3.3333334327e-01, -2.0000000298e-01, 1.4285714924e-01,
    -1.1111110449e-01, 9.0908870101e-02, -7.6918758452e-02, 6.6610731184e-02, -5.8335702866e-02,
    4.9768779427e-02, -3.6531571299e-02, 1.6285819933e-02);
  { half of Pi and all of it, and what the nearest single number of Pi leaves out }
  kHalfPiHigh: Single = 1.5707963705;
  kPiHigh: Single = 3.1415927410;
  kPiLow: Single = -8.7422776573e-08;

{ without the last twelve bits, so that a square is exact }
function Rough(X: Single): Single; inline;
begin
  Result := SingleOf(BitsOf(X) and $FFFFF000);
end;

{ of X + Rest, between -Pi / 4 and Pi / 4. IsInverse: -1 / it }
function TangentPart(X, Rest: Single; IsInverse: Boolean): Single;
var Z, W, R, V, S, A, T: Single; I, Which: LongInt; IsLarge, IsNegative: Boolean;
begin
  { 2 ** -13 }
  if Abs(X) < 0.0001220703125 then
    if IsInverse then Exit(Single(-1) / X) else Exit(X);
  if IsInverse then Which := -1 else Which := 1;
  IsNegative := X < 0;
  { near a quarter of Pi the series is not exact enough: so the angle is taken from Pi / 4 }
  IsLarge := BitsOf(X) and $7FFFFFFF >= $3F2CA140;
  if IsLarge then
  begin
    if IsNegative then
    begin
      X := -X;
      Rest := -Rest;
    end;
    X := Single(kAtanHigh[1] - X) + Single(kAtanLow[1] - Rest);
    Rest := 0;
    { what is left is so small that the tangent follows at once }
    if Abs(X) < 0.0001220703125 then
    begin
      Result := Which * Single(Single(1) - Single(2 * Which) * X);
      if IsNegative then Result := -Result;
      Exit;
    end;
  end;
  Z := X * X;
  W := Z * Z;
  { the series, its odd and its even terms each on their own }
  R := kTangent[11];
  V := kTangent[12];
  for I := 4 downto 0 do R := kTangent[2 * I + 1] + W * R;
  for I := 4 downto 0 do V := kTangent[2 * I + 2] + W * V;
  V := Z * V;
  S := Z * X;
  R := Rest + Z * Single(S * Single(R + V) + Rest);
  R := R + kTangent[0] * S;
  W := X + R;
  { back from Pi / 4 - X to X }
  if IsLarge then
  begin
    V := Which;
    Result := V - Single(2) * Single(X - Single(Single(W * W) / Single(W + V) - R));
    if IsNegative then Result := -Result;
    Exit;
  end;
  { the tangent itself is done }
  if not IsInverse then Exit(W);
  { -1 / it: a rough result that is exact in its bits, and then what it misses }
  Z := Rough(W);
  V := R - Single(Z - X);
  A := Single(-1) / W;
  T := Rough(A);
  S := Single(1) + T * Z;
  Result := T + A * Single(S + T * V);
end;

function TanF(X: Single): Single;
var Rest: Double; High: Single; Quadrant: LongInt;
begin
  if BitsOf(X) and kInfinityBits = kInfinityBits then Exit(NaN);
  { up to a quarter of Pi nothing is to be taken away }
  if BitsOf(X) and $7FFFFFFF <= $3F490FDA then Exit(TangentPart(X, 0, False));
  Rest := ReduceAngle(X, Quadrant);
  { the angle as two single numbers, of which the second is the small rest }
  High := Rest;
  Result := TangentPart(High, Rest - High, Odd(Quadrant));
end;

function AcosF(X: Single): Single;
var Z, S, Upper: Single;

  { the arc sine of the root of Z, less the root, for each of the root }
  function Series: Single;
  var P, Q: Single; I: LongInt;
  begin
    P := kArcCosine[5];
    for I := 4 downto 0 do P := kArcCosine[I] + Z * P;
    Q := kArcCosineBelow[4];
    for I := 3 downto 1 do Q := kArcCosineBelow[I] + Z * Q;
    Series := Single(Z * P) / Single(Single(1) + Z * Q);
  end;

begin
  { no angle has a cosine above 1 }
  if IsNan(X) or (Abs(X) > 1) then Exit(NaN);
  { the two ends }
  if X = 1 then Exit(0);
  if X = -1 then Exit(Single(2) * kAtanHigh[3] + Single(2) * kAtanLow[3]);
  { the middle: from a quarter turn, less the arc sine }
  if Abs(X) < 0.5 then
  begin
    if BitsOf(X) and $7FFFFFFF <= $32800000 then Exit(kAtanHigh[3] + kAtanLow[3]);
    Z := X * X;
    Exit(kAtanHigh[3] - Single(X - Single(kAtanLow[3] - X * Series)));
  end;
  { near -1: from half a turn, over the root of half the distance }
  if X < 0 then
  begin
    Z := Single(Single(1) + X) * Single(0.5);
    S := Sqrt(Z);
    Exit(Single(2) * kAtanHigh[3] - Single(2) * Single(S + Single(Series * S - kAtanLow[3])));
  end;
  { near 1: the same root, in two parts so that no bits are lost }
  Z := Single(Single(1) - X) * Single(0.5);
  S := Sqrt(Z);
  Upper := Rough(S);
  Result := Single(2) * Single(Upper + Single(Series * S + Single(Single(Z - Upper * Upper) / Single(S + Upper))));
end;

function AtanF(X: Single): Single;
var Bits: LongWord; Part, I: LongInt; Z, W, S1, S2, Size: Single;
begin
  Bits := BitsOf(X) and $7FFFFFFF;
  if Bits > kInfinityBits then Exit(X);
  { from 2 ** 25 on }
  if Bits >= $4C000000 then
  begin
    Size := kAtanHigh[3] + kAtanLow[3];
    if X < 0 then Size := -Size;
    Exit(Size);
  end;
  { the number is brought near 0 by the nearest of four known angles }
  Size := Abs(X);
  if Size < 0.4375 then
  begin
    { 2 ** -29 }
    if Bits < $31000000 then Exit(X);
    Part := -1;
    Size := X;
  end
  else if Size < 0.6875 then
  begin
    Part := 0;
    Size := Single(Single(2) * Size - Single(1)) / Single(Single(2) + Size);
  end
  else if Size < 1.1875 then
  begin
    Part := 1;
    Size := Single(Size - Single(1)) / Single(Size + Single(1));
  end
  else if Size < 2.4375 then
  begin
    Part := 2;
    Size := Single(Size - Single(1.5)) / Single(Single(1) + Single(1.5) * Size);
  end
  else
  begin
    Part := 3;
    Size := Single(-1) / Size;
  end;
  { the series, its even and its odd terms each on their own }
  Z := Size * Size;
  W := Z * Z;
  S1 := kAtan[10];
  S2 := kAtan[9];
  for I := 4 downto 0 do S1 := kAtan[2 * I] + W * S1;
  for I := 3 downto 0 do S2 := kAtan[2 * I + 1] + W * S2;
  S1 := Z * S1;
  S2 := W * S2;
  { no known angle was used }
  if Part < 0 then Exit(Size - Size * Single(S1 + S2));
  { the known angle and the rest }
  Result := kAtanHigh[Part] - Single(Single(Size * Single(S1 + S2) - kAtanLow[Part]) - Size);
  if X < 0 then Result := -Result;
end;

function Atan2F(Y, X: Single): Single;
var SizeX, SizeY: LongWord; Steps: LongInt; IsLeft, IsBelow: Boolean;
begin
  { the sizes without their signs, as bits: they can be compared like numbers }
  SizeX := BitsOf(X) and $7FFFFFFF;
  SizeY := BitsOf(Y) and $7FFFFFFF;
  { one of them is not a number }
  if (SizeX > kInfinityBits) or (SizeY > kInfinityBits) then Exit(X + Y);
  if X = 1 then Exit(AtanF(Y));
  IsLeft := BitsOf(X) shr 31 <> 0;
  IsBelow := BitsOf(Y) shr 31 <> 0;
  { on the level axis: 0 or half a turn }
  if SizeY = 0 then
  begin
    if not IsLeft then Exit(Y);
    Result := kPiHigh;
  end
  { on the upright one: a quarter turn }
  else if SizeX = 0 then Result := kHalfPiHigh
  { one or both without an end }
  else if SizeX = kInfinityBits then
  begin
    Result := 0;
    if SizeY = kInfinityBits then Result := kHalfPiHigh / Single(2);
    if IsLeft then
      if SizeY = kInfinityBits then Result := Single(3) * Result else Result := kPiHigh;
  end
  else if SizeY = kInfinityBits then Result := kHalfPiHigh
  else
  begin
    { how much larger one is than the other, in powers of two }
    Steps := SarLongint(LongInt(SizeY) - LongInt(SizeX), 23);
    { so steep that it is upright, or so flat that it is level }
    if Steps > 60 then Result := kHalfPiHigh + Single(0.5) * kPiLow
    else if IsLeft and (Steps < -60) then Result := 0
    else Result := AtanF(Abs(Single(Y / X)));
    { left of the origin: from half a turn back }
    if IsLeft then Result := kPiHigh - Single(Result - kPiLow);
  end;
  { below it: the angle is negative }
  if IsBelow then Result := -Result;
end;

{ --- logarithms, powers and roots }

type
  TInverseAndLog = record
    Inverse, Log: Double;
  end;

const
  { of sixteen numbers between 0.7 and 1.4, 1 / it and its logarithm to the base of 2 }
  kLogTable: array[0..15] of TInverseAndLog = (
    (Inverse: 1.3989071621465281; Log: -0.48430022186289673),
    (Inverse: 1.3403141896637998; Log: -0.42257122959194704),
    (Inverse: 1.286432210124115; Log: -0.36337543476735562),
    (Inverse: 1.2367150214269895; Log: -0.30651309567405577),
    (Inverse: 1.1906977166711752; Log: -0.25180720160537634),
    (Inverse: 1.1479821020556429; Log: -0.19910014943794563),
    (Inverse: 1.1082251448272158; Log: -0.14825100623281615),
    (Inverse: 1.0711297413057381; Log: -0.099133238073183916),
    (Inverse: 1.0364372789772831; Log: -0.051632812977629436),
    (Inverse: 1; Log: 0),
    (Inverse: 0.9492859795739057; Log: 0.075085319379430041),
    (Inverse: 0.89510494286090037; Log: 0.15987125980713107),
    (Inverse: 0.84768216203511026; Log: 0.23840466643176811),
    (Inverse: 0.80503148516920009; Log: 0.31288288605863257),
    (Inverse: 0.7664671008843108; Log: 0.38370422656453185),
    (Inverse: 0.73142860331632797; Log: 0.45121104893581498));
  { of the same, but its natural logarithm }
  kNaturalLog: array[0..15] of Double = (
    -0.33569133332882284, -0.29290405637740741, -0.25187265809373688, -0.21245868807117255,
    -0.17453945183745634, -0.1380057072319758, -0.10275976698545139, -0.068713924470205245,
    -0.035789138739822798, 0, 0.052045177429294959, 0.11081431298787942,
    0.16524952236951429, 0.21687389031699977, 0.26596350281213971, 0.31275566640735569);
  { the series for the natural logarithm, for the logarithm to 2 that PowF needs, and for Log2F }
  kNaturalSeries: array[0..2] of Double = (-0.25089342214237154, 0.33345676574406602, -0.49999974858021029);
  kLn2: Double = 0.69314718055994529;
  kLogSeries: array[0..4] of Double = (0.28845758110921399, -0.36092606229713164, 0.48089848147257702,
    -0.72134746750062906, 1.4426950408774342);
  kLog2Series: array[0..3] of Double = (-0.36051725506874704, 0.48112470787672912,
    -0.72134762998677693, 1.4426950186867042);
  { 2 ** (I / 32), without I shl 47 }
  kPowerTable: array[0..31] of QWord = (
    $3FF0000000000000, $3FEFD9B0D3158574, $3FEFB5586CF9890F, $3FEF9301D0125B51,
    $3FEF72B83C7D517B, $3FEF54873168B9AA, $3FEF387A6E756238, $3FEF1E9DF51FDEE1,
    $3FEF06FE0A31B715, $3FEEF1A7373AA9CB, $3FEEDEA64C123422, $3FEECE086061892D,
    $3FEEBFDAD5362A27, $3FEEB42B569D4F82, $3FEEAB07DD485429, $3FEEA47EB03A5585,
    $3FEEA09E667F3BCD, $3FEE9F75E8EC5F74, $3FEEA11473EB0187, $3FEEA589994CCE13,
    $3FEEACE5422AA0DB, $3FEEB737B0CDC5E5, $3FEEC49182A3F090, $3FEED503B23E255D,
    $3FEEE89F995AD3AD, $3FEEFF76F2FB5E47, $3FEF199BDD85529C, $3FEF3720DCEF9069,
    $3FEF5818DCFBA487, $3FEF7C97337B9B5F, $3FEFA4AFA2A490DA, $3FEFD0765B6E4540);
  { the series for 2 ** X, for the small rest that the table leaves }
  kPowerSeries: array[0..2] of Double = (0.055503615593415351, 0.2402284522445722, 0.69314718069162029);
  { added to a number it leaves only the bits for whole steps of 1 / 32 }
  kPowerShift: Double = 211106232532992;

{ of the bits of a number, whose exponent may be below 0 }
function Log2Of(Bits: LongWord): Double;
var Rest, Top: LongWord; I: LongInt; R, R2, Y: Double;
begin
  { split into a power of two and a number between 0.7 and 1.4 }
  Rest := Bits - $3F330000;
  I := (Rest shr 19) and 15;
  Top := Rest and $FF800000;
  { divided by the nearest number of the table, less 1: a rest near 0 }
  R := Double(SingleOf(Bits - Top)) * kLogTable[I].Inverse - 1;
  { the logarithm that the table has, and the power of two }
  Y := kLogTable[I].Log + SarLongint(LongInt(Top), 23);
  R2 := R * R;
  Result := (kLogSeries[0] * R + kLogSeries[1]) * (R2 * R2) +
    ((kLogSeries[2] * R + kLogSeries[3]) * R2 + (kLogSeries[4] * R + Y));
end;

function LogF(X: Single): Single;
var Bits, Rest, Top: LongWord; I: LongInt; R, R2, Y: Double;
begin
  { the numbers for which there is no need to calculate, or no result }
  if X = 1 then Exit(0);
  if X = 0 then Exit(NegInfinity);
  if IsNan(X) or (X < 0) then Exit(NaN);
  if IsInfinite(X) then Exit(X);
  Bits := BitsOf(X);
  { a very small number has fewer bits: it is made larger, and the power corrected }
  if Bits < $800000 then Bits := BitsOf(X * Single(8388608)) - 23 shl 23;
  Rest := Bits - $3F330000;
  I := (Rest shr 19) and 15;
  Top := Rest and $FF800000;
  { a rest near 0, as in Log2Of }
  R := Double(SingleOf(Bits - Top)) * kLogTable[I].Inverse - 1;
  Y := kNaturalLog[I] + SarLongint(LongInt(Top), 23) * kLn2;
  R2 := R * R;
  { the series }
  R2 := (kNaturalSeries[0] * R2 + (kNaturalSeries[1] * R + kNaturalSeries[2])) * R2 + (Y + R);
  Result := R2;
end;

function Log2F(X: Single): Single;
var Bits, Rest, Top: LongWord; I: LongInt; R, R2, Y: Double;
begin
  { the same exceptions as for LogF }
  if X = 0 then Exit(NegInfinity);
  if IsNan(X) or (X < 0) then Exit(NaN);
  if IsInfinite(X) then Exit(X);
  Bits := BitsOf(X);
  { very small numbers are made larger }
  if Bits < $800000 then Bits := BitsOf(X * Single(8388608)) - 23 shl 23;
  Rest := Bits - $3F330000;
  I := (Rest shr 19) and 15;
  Top := Rest and $FF800000;
  R := Double(SingleOf(Bits - Top)) * kLogTable[I].Inverse - 1;
  Y := kLogTable[I].Log + SarLongint(LongInt(Top), 23);
  R2 := R * R;
  R2 := (kLog2Series[0] * R2 + (kLog2Series[1] * R + kLog2Series[2])) * R2 + (kLog2Series[3] * R + Y);
  Result := R2;
end;

{ 2 to the power of X }
function PowerOfTwo(X: Double): Double;
var Shifted, R, S: Double; K, Bits: QWord;
begin
  { the nearest step of 1 / 32, and what is left }
  Shifted := X + kPowerShift;
  K := PQWord(@Shifted)^;
  R := X - (Shifted - kPowerShift);
  { the step from the table, with the whole power added to its exponent }
  Bits := kPowerTable[K and 31] + K shl 47;
  S := PDouble(@Bits)^;
  { the series for the rest, times the step }
  Result := ((kPowerSeries[0] * R + kPowerSeries[1]) * (R * R) + (kPowerSeries[2] * R + 1)) * S;
end;

function PowF(Base, Exponent: Single): Single;
var Bits: LongWord; IsWhole, IsOdd: Boolean; X, Value: Double;
begin
  { these are 1, even if the other is not a number }
  if (Exponent = 0) or (Base = 1) then Exit(1);
  if IsNan(Base) or IsNan(Exponent) then Exit(NaN);
  { to the power of infinity: larger or smaller than 1 is all that matters }
  if IsInfinite(Exponent) then
  begin
    if Abs(Base) = 1 then Exit(1);
    if (Abs(Base) > 1) = (Exponent > 0) then Exit(Infinity) else Exit(0);
  end;
  { from 2 ** 24 on all are even }
  IsWhole := (Abs(Exponent) >= 16777216) or (Frac(Exponent) = 0);
  IsOdd := IsWhole and (Abs(Exponent) < 16777216) and Odd(Trunc(Exponent));
  { 0 and infinity change places if the exponent is negative }
  if (Base = 0) or IsInfinite(Base) then
  begin
    if (Base = 0) = (Exponent > 0) then Result := 0 else Result := Infinity;
    { -0 and -infinity keep their sign if the exponent is odd }
    if IsOdd and (BitsOf(Base) shr 31 <> 0) then Result := -Result;
    Exit;
  end;
  { there is no root of a negative number }
  if (Base < 0) and not IsWhole then Exit(NaN);
  Bits := BitsOf(Base) and $7FFFFFFF;
  { one that is so small that it has fewer bits }
  if Bits < $800000 then Bits := (BitsOf(Base * Single(8388608)) and $7FFFFFFF) - 23 shl 23;
  { the logarithm times the exponent, and then back }
  X := Exponent * Log2Of(Bits);
  { more than a single number can hold, or less }
  if X > 128 then Result := Infinity
  else if X <= -150 then Result := 0
  else
  begin
    Value := PowerOfTwo(X);
    Result := Value;
  end;
  if (Base < 0) and IsOdd then Result := -Result;
end;

function CbrtF(X: Single): Single;
const
  { 2 ** (I / 3) }
  kFactors: array[-2..2] of Double = (0.62996052494743658, 0.79370052598409974, 1, 1.2599210498948732,
    1.5874010519681994);
var Size, U, Cube: Single; Bits: LongWord; Exponent: LongInt;
begin
  Bits := BitsOf(X) and $7FFFFFFF;
  { 0, infinity and NaN are their own roots }
  if (Bits = 0) or (Bits >= kInfinityBits) then Exit(X);
  Exponent := 0;
  { a very small number is made larger first }
  if Bits < $800000 then
  begin
    Bits := BitsOf(Abs(X) * Single(8388608));
    Exponent := -23;
  end;
  { from 0.5 to 1 }
  Exponent := Exponent + LongInt(Bits shr 23) - 126;
  Size := SingleOf(Bits and $7FFFFF or $3F000000);
  { a first guess by a parabola }
  U := 0.492659620528969547 + (0.697570460207922770 - 0.191502161678719066 * Size) * Size;
  Cube := U * U * U;
  { one step of Halley's method, and what is left of the exponent divided by 3 }
  Size := U * (Cube + 2 * Double(Size)) / (2 * Double(Cube) + Size) * kFactors[Exponent mod 3];
  { the rest of the exponent }
  Size := Size * SingleOf(LongWord(Exponent div 3 + 127) shl 23);
  if X < 0 then Result := -Size else Result := Size;
end;

end.
