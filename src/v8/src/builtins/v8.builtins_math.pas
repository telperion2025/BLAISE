{ v8.builtins_math - Math. After Chromium 150's v8/src/builtins/math.tq, builtins-math-gen.cc and
  v8/src/numbers/math-random.cc. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_math;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallMath;

implementation

uses
  blaise.platform, v8.builtins, v8.dictionary, v8.ieee754, v8.install, v8.isolate, v8.iterator, v8.js_array_buffer,
  v8.js_objects, v8.message_template, v8.messages, v8.object_, v8.objects, v8.roots, v8.string_;

type
  TFunctionOfOne = function(X: Double): Double;

{ most of them take one number and give one }
function Apply(const A: TArguments; F: TFunctionOfOne): TTagged; inline;
begin
  Result := NewNumber(F(ToNumberValue(A[0])));
end;

function MathAbs(const A: TArguments): TTagged;
var
  X: Double;
begin
  if IsSmi(A[0]) and (LongInt(A[0]) >= 0) then
    Exit(A[0]);
  X := ToNumberValue(A[0]);
  { the highest bit is the sign }
  PQWord(@X)^ := PQWord(@X)^ and $7FFFFFFFFFFFFFFF;
  Result := NewNumber(X);
end;

{ Math.acos and the others like it: the argument is made a number, and the work is done in the unit for
  mathematics }
function MathAcos(const A: TArguments): TTagged;
begin
  Result := Apply(A, Acos);
end;

function MathAcosh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Acosh);
end;

function MathAsin(const A: TArguments): TTagged;
begin
  Result := Apply(A, Asin);
end;

function MathAsinh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Asinh);
end;

function MathAtan(const A: TArguments): TTagged;
begin
  Result := Apply(A, Atan);
end;

function MathAtanh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Atanh);
end;

{ Math.atan2(y, x), the angle of a point }
function MathAtan2(const A: TArguments): TTagged;
var
  Y: Double;
begin
  { both are converted, in this order, before anything is computed }
  Y := ToNumberValue(A[0]);
  Result := NewNumber(Atan2(Y, ToNumberValue(A[1])));
end;

{ to a whole number. The sign of 0 stays }
type
  TRounding = (kDown, kUp, kToZero, kNearest);

function RoundTo(V: TTagged; Rounding: TRounding): TTagged;
var
  X, Whole: Double;
begin
  if IsSmi(V) then
    Exit(V);
  X := ToNumberValue(V);
  { from 2 ** 52 on there are no fractions any more }
  if not (Abs(X) < 4503599627370496.0) or (X = 0) then
    Exit(NewNumber(X));
  Whole := Int(X);
  case Rounding of
    TRounding.kDown:
      if Whole > X then
        Whole := Whole - 1;
    TRounding.kUp:
      if Whole < X then
        Whole := Whole + 1;
    TRounding.kNearest:
      { .5 always goes up, also below 0 }
      if X - Whole >= 0.5 then
        Whole := Whole + 1
      else if X - Whole < -0.5 then
        Whole := Whole - 1;
  end;
  { it was between -1 and 0 }
  if (Whole = 0) and (X < 0) then
    Exit(MinusZeroValue);
  Result := NewNumber(Whole);
end;

{ Math.ceil(x), up to the next whole number }
function MathCeil(const A: TArguments): TTagged;
begin
  Result := RoundTo(A[0], TRounding.kUp);
end;

{ Math.floor(x), down to the next whole number }
function MathFloor(const A: TArguments): TTagged;
begin
  Result := RoundTo(A[0], TRounding.kDown);
end;

{ Math.round(x): a half goes up, also below 0 }
function MathRound(const A: TArguments): TTagged;
begin
  Result := RoundTo(A[0], TRounding.kNearest);
end;

{ Math.trunc(x) takes the fraction away }
function MathTrunc(const A: TArguments): TTagged;
begin
  Result := RoundTo(A[0], TRounding.kToZero);
end;

{ Math.cbrt(x), the third root }
function MathCbrt(const A: TArguments): TTagged;
begin
  Result := Apply(A, Cbrt);
end;

{ Math.expm1(x), exp(x) - 1 without loss for a small x }
function MathExpm1(const A: TArguments): TTagged;
begin
  Result := Apply(A, Expm1);
end;

{ Math.clz32(x), how many zeros come before the first 1 in 32 bits }
function MathClz32(const A: TArguments): TTagged;
var
  X: LongWord;
begin
  X := ToUInt32(A[0]);
  { a number without any 1 has 32 of them }
  if X = 0 then
    Result := Smi(32)
  else
    Result := Smi(31 - BsrDWord(X));
end;

function MathCos(const A: TArguments): TTagged;
begin
  Result := Apply(A, Cos);
end;

function MathCosh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Cosh);
end;

function MathExp(const A: TArguments): TTagged;
begin
  Result := Apply(A, Exp);
end;

{ Math.fround(x), the nearest number with 32 bits }
function MathFround(const A: TArguments): TTagged;
var
  X: Single;
begin
  X := ToNumberValue(A[0]);
  Result := NewNumber(X);
end;

{ Math.f16round(x), the nearest number with 16 bits }
function MathF16round(const A: TArguments): TTagged;
begin
  Result := NewNumber(Float16ToDouble(DoubleToFloat16(ToNumberValue(A[0]))));
end;

{ Math.hypot(a, b, c), the root of the sum of the squares }
function MathHypot(const A: TArguments): TTagged;
var
  X, Largest, Sum, Error, Y, T: Double;
  I: LongInt;
  HasNaN: Boolean;
  Values: TTagged;
begin
  if A.Count = 0 then
    Exit(Smi(0));
  { all are converted first }
  Values := NewFixedArray(A.Count);
  Largest := 0;
  HasNaN := False;
  for I := 0 to A.Count - 1 do
  begin
    X := Abs(ToNumberValue(A[I]));
    { it is not decided yet, as Infinity counts more than NaN }
    if IsNaN(X) then
      HasNaN := True
    else if X > Largest then
      Largest := X;
    FixedArray(Values).Items[I] := NewNumber(X);
  end;
  if not IsFinite(Largest) then
    Exit(InfinityValue);
  if HasNaN then
    Exit(NaNValue);
  { it would be divided by it }
  if Largest = 0 then
    Exit(Smi(0));
  if A.Count = 1 then
    Exit(NewNumber(Largest));
  { what is lost when they are added is taken along }
  Sum := 0;
  Error := 0;
  for I := 0 to A.Count - 1 do
  begin
    { each square is added together with what was lost before }
    X := NumberValue(FixedArray(Values).Items[I]) / Largest;
    Y := X * X - Error;
    T := Sum + Y;
    Error := (T - Sum) - Y;
    Sum := T;
  end;
  Result := NewNumber(Sqrt(Sum) * Largest);
end;

{ Math.imul(a, b), a product as in C, with 32 bits }
function MathImul(const A: TArguments): TTagged;
var
  X: LongInt;
begin
  X := ToInt32(A[0]);
  { only the lower 32 bits count }
  Result := NewNumberFromInt(LongInt(X * ToInt32(A[1])));
end;

function MathLog(const A: TArguments): TTagged;
begin
  Result := Apply(A, Log);
end;

{ Math.log1p(x), log(1 + x) without loss for a small x }
function MathLog1p(const A: TArguments): TTagged;
begin
  Result := Apply(A, Log1p);
end;

{ to the base of 2 }
function MathLog2(const A: TArguments): TTagged;
begin
  Result := Apply(A, Log2);
end;

{ to the base of 10 }
function MathLog10(const A: TArguments): TTagged;
begin
  Result := Apply(A, Log10);
end;

{ Math.max(a, b, c) }
function MathMax(const A: TArguments): TTagged;
var
  I: LongInt;
  X, Best: Double;
begin
  { without any number the answer is -Infinity }
  Best := NumberValue(MinusInfinityValue);
  for I := 0 to A.Count - 1 do
  begin
    X := ToNumberValue(A[I]);
    { NaN stays once it is there, and 0 is more than -0 }
    if IsNaN(X) or (X > Best) or ((X = 0) and (Best = 0) and IsMinusZero(Best)) then
      if not IsNaN(Best) then
        Best := X;
  end;
  Result := NewNumber(Best);
end;

{ Math.min(a, b, c) }
function MathMin(const A: TArguments): TTagged;
var
  I: LongInt;
  X, Best: Double;
begin
  { without any number the answer is Infinity }
  Best := NumberValue(InfinityValue);
  for I := 0 to A.Count - 1 do
  begin
    { all are converted, even after a NaN, as a script can see it }
    X := ToNumberValue(A[I]);
    if IsNaN(X) or (X < Best) or ((X = 0) and (Best = 0) and IsMinusZero(X)) then
      if not IsNaN(Best) then
        Best := X;
  end;
  Result := NewNumber(Best);
end;

{ Math.pow(x, y), the same as x ** y }
function MathPow(const A: TArguments): TTagged;
var
  X: Double;
begin
  X := ToNumberValue(A[0]);
  Result := NewNumber(Pow(X, ToNumberValue(A[1])));
end;

{ the state of the random numbers. It is never 0 as a whole }
var
  RandomState: array[0..1] of QWord;

{ xorshift128+ }
function MathRandom(const A: TArguments): TTagged;
var
  S0, S1: QWord;
begin
  { 0 would stay 0 for ever, so it is filled when it is used first }
  while (RandomState[0] = 0) and (RandomState[1] = 0) do
    if not PlatformRandom(@RandomState, SizeOf(RandomState)) then
      { if the system has nothing to give, the time has to do }
      RandomState[0] := QWord(PlatformTimeOfDay) * QWord($9E3779B97F4A7C15) or 1;
  S1 := RandomState[0];
  S0 := RandomState[1];
  RandomState[0] := S0;
  S1 := S1 xor S1 shl 23;
  S1 := S1 xor S1 shr 17;
  S1 := S1 xor S0;
  S1 := S1 xor S0 shr 26;
  RandomState[1] := S1;
  { 53 bits, which is as much as a number holds }
  Result := NewNumber(Int64((S0 + S1) shr 11) / 9007199254740992.0);
end;

{ Math.sign(x) }
function MathSign(const A: TArguments): TTagged;
var
  X: Double;
begin
  X := ToNumberValue(A[0]);
  if X > 0 then
    Result := Smi(1)
  else if X < 0 then
    Result := Smi(-1)
  { 0, -0 and NaN stay as they are }
  else
    Result := NewNumber(X);
end;

function MathSin(const A: TArguments): TTagged;
begin
  Result := Apply(A, Sin);
end;

function MathSinh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Sinh);
end;

{ Math.sqrt(x). The processor does this exactly }
function MathSqrt(const A: TArguments): TTagged;
begin
  Result := NewNumber(Sqrt(ToNumberValue(A[0])));
end;

function MathTan(const A: TArguments): TTagged;
begin
  Result := Apply(A, Tan);
end;

function MathTanh(const A: TArguments): TTagged;
begin
  Result := Apply(A, Tanh);
end;

const
  { 2 ** -1074 is the lowest bit. There is room for 2 ** 53 of the largest numbers }
  kSumWords = 68;

type
  { a sum without any loss. The words are one number, below 0 if the highest bit is 1 }
  TPreciseSum = record
    Words: array[0..kSumWords - 1] of LongWord;
    IsNaN, HasInfinity, HasMinusInfinity, HasOther: Boolean;
    procedure Init;
    procedure Add(X: Double);
    function Value: Double;
  end;

{ the sum of nothing. All flags are off }
procedure TPreciseSum.Init;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

{ adds a number without rounding anything }
procedure TPreciseSum.Add(X: Double);
var
  Bits: QWord;
  Exponent, I, J: LongInt;
  Parts: array[0..2] of LongWord;
  Carry: Int64;
  IsNegative: Boolean;
begin
  { the bits of the number: sign, exponent and fraction }
  Bits := PQWord(@X)^;
  { -0 changes nothing, not even an empty sum }
  if Bits = QWord($8000000000000000) then
    Exit;
  HasOther := True;
  IsNegative := Bits shr 63 <> 0;
  Exponent := Bits shr 52 and $7FF;
  Bits := Bits and $FFFFFFFFFFFFF;
  { no number, but infinite or NaN }
  if Exponent = $7FF then
  begin
    if Bits <> 0 then
      IsNaN := True
    else if IsNegative then
      HasMinusInfinity := True
    else
      HasInfinity := True;
    Exit;
  end;
  { a very small number has no hidden 1 }
  if Exponent = 0 then
    Exponent := 1
  else
    Bits := Bits or QWord($10000000000000);
  Dec(Exponent);
  { the word, and the place in it }
  I := Exponent shr 5;
  Exponent := Exponent and 31;
  Parts[0] := LongWord(Bits shl Exponent);
  Bits := Bits shr (32 - Exponent);
  Parts[1] := LongWord(Bits);
  Parts[2] := LongWord(Bits shr 32);
  Carry := 0;
  J := 0;
  { further words only change if something is carried }
  while (I < kSumWords) and ((J < 3) or (Carry <> 0)) do
  begin
    Carry := Carry + Words[I];
    if J < 3 then
      if IsNegative then
        Carry := Carry - Parts[J]
      else
        Carry := Carry + Parts[J];
    Words[I] := LongWord(Carry);
    { -1, 0 or 1 }
    Carry := SarInt64(Carry, 32);
    Inc(I);
    Inc(J);
  end;
end;

{ the sum, rounded once to the nearest number }
function TPreciseSum.Value: Double;
var
  I, Top, First: LongInt;
  Bits, Carry: QWord;
  IsNegative: Boolean;

  { one bit of the sum, counted from the lowest }
  function BitAt(Index: LongInt): LongInt;
  begin
    Result := 0;
    if Index >= 0 then
      Result := Words[Index shr 5] shr (Index and 31) and 1;
  end;

  { is there any 1 below this place? It says whether a half is exactly a half }
  function HasBitsBelow(Index: LongInt): Boolean;
  var
    J: LongInt;
  begin
    for J := 0 to Index - 1 do
      if BitAt(J) <> 0 then
        Exit(True);
    Result := False;
  end;

begin
  { one minus the other has no value }
  if IsNaN or (HasInfinity and HasMinusInfinity) then
    Exit(NumberValue(NaNValue));
  if HasInfinity then
    Exit(NumberValue(InfinityValue));
  if HasMinusInfinity then
    Exit(NumberValue(MinusInfinityValue));
  { nothing was added, or only -0 }
  if not HasOther then
    Exit(NumberValue(MinusZeroValue));
  IsNegative := Words[kSumWords - 1] shr 31 <> 0;
  { turns it round, so that only the sign is left of it }
  if IsNegative then
  begin
    Carry := 1;
    for I := 0 to kSumWords - 1 do
    begin
      Carry := Carry + LongWord(not Words[I]);
      Words[I] := LongWord(Carry);
      Carry := Carry shr 32;
    end;
  end;
  { the highest bit that is 1 }
  Top := kSumWords * 32 - 1;
  while (Top >= 0) and (BitAt(Top) = 0) do
    Dec(Top);
  if Top < 0 then
    Exit(0);
  { as many as a number holds }
  First := Top - 52;
  if First < 0 then
    First := 0;
  Bits := 0;
  for I := Top downto First do
    Bits := Bits shl 1 or QWord(BitAt(I));
  { more than half goes up, and exactly half to the even one }
  if (BitAt(First - 1) = 1) and (Odd(Bits) or HasBitsBelow(First - 1)) then
    Inc(Bits);
  { the highest bit adds 1 to the exponent, also when there was a carry }
  Bits := Bits + QWord(First) shl 52;
  { too large for a number }
  if Bits > QWord($7FF0000000000000) then
    Bits := QWord($7FF0000000000000);
  if IsNegative then
    Bits := Bits or QWord($8000000000000000);
  Result := PDouble(@Bits)^;
end;

function MathSumPrecise(const A: TArguments): TTagged;
var
  Sum: TPreciseSum;

  { adds a value of the iterator. Texts are not converted here }
  procedure Add(V: TTagged);
  begin
    if not IsNumber(V) then
      ThrowTypeError(TMessageTemplate.kIsNotNumber, InternalizeAscii('Iterator value'), ObjectTypeOf(V));
    Sum.Add(NumberValue(V));
  end;

begin
  if IsNullOrUndefined(A[0]) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined, AsciiString('Math.sumPrecise'));
  { it has to be something that can be gone through. A length is not enough here }
  if GetMethod(ToObject(A[0]), KeyOfName(Sym[yIterator])) = UndefinedValue then
    ThrowTypeError(TMessageTemplate.kNotIterable, ToObject(A[0]));
  Sum.Init;
  ForEachIn(A[0], Add);
  Result := NewNumber(Sum.Value);
end;

{ Math is no class but an object with functions }
procedure InstallMath;
var
  V: TTagged;
begin
  V := NewPlainObject;
  InstallValue(Global, 'Math', V);
  InstallFunction(V, 'abs', MathAbs, 1);
  InstallFunction(V, 'acos', MathAcos, 1);
  InstallFunction(V, 'acosh', MathAcosh, 1);
  InstallFunction(V, 'asin', MathAsin, 1);
  InstallFunction(V, 'asinh', MathAsinh, 1);
  InstallFunction(V, 'atan', MathAtan, 1);
  InstallFunction(V, 'atanh', MathAtanh, 1);
  InstallFunction(V, 'atan2', MathAtan2, 2);
  InstallFunction(V, 'ceil', MathCeil, 1);
  InstallFunction(V, 'cbrt', MathCbrt, 1);
  InstallFunction(V, 'expm1', MathExpm1, 1);
  InstallFunction(V, 'clz32', MathClz32, 1);
  InstallFunction(V, 'cos', MathCos, 1);
  InstallFunction(V, 'cosh', MathCosh, 1);
  InstallFunction(V, 'exp', MathExp, 1);
  InstallFunction(V, 'floor', MathFloor, 1);
  InstallFunction(V, 'fround', MathFround, 1);
  InstallFunction(V, 'hypot', MathHypot, 2);
  InstallFunction(V, 'imul', MathImul, 2);
  InstallFunction(V, 'log', MathLog, 1);
  InstallFunction(V, 'log1p', MathLog1p, 1);
  InstallFunction(V, 'log2', MathLog2, 1);
  InstallFunction(V, 'log10', MathLog10, 1);
  InstallFunction(V, 'max', MathMax, 2);
  InstallFunction(V, 'min', MathMin, 2);
  InstallFunction(V, 'pow', MathPow, 2);
  InstallFunction(V, 'random', MathRandom, 0);
  InstallFunction(V, 'round', MathRound, 1);
  InstallFunction(V, 'sign', MathSign, 1);
  InstallFunction(V, 'sin', MathSin, 1);
  InstallFunction(V, 'sinh', MathSinh, 1);
  InstallFunction(V, 'sqrt', MathSqrt, 1);
  InstallFunction(V, 'tan', MathTan, 1);
  InstallFunction(V, 'tanh', MathTanh, 1);
  InstallFunction(V, 'trunc', MathTrunc, 1);
  { the constants can neither be changed nor removed }
  InstallConstant(V, 'E', NewNumber(2.7182818284590452354));
  InstallConstant(V, 'LN10', NewNumber(2.302585092994046));
  InstallConstant(V, 'LN2', NewNumber(0.6931471805599453));
  InstallConstant(V, 'LOG10E', NewNumber(0.4342944819032518));
  InstallConstant(V, 'LOG2E', NewNumber(1.4426950408889634));
  InstallConstant(V, 'PI', NewNumber(3.1415926535897932));
  InstallConstant(V, 'SQRT1_2', NewNumber(0.7071067811865476));
  InstallConstant(V, 'SQRT2', NewNumber(1.4142135623730951));
  InstallFunction(V, 'f16round', MathF16round, 1);
  InstallFunction(V, 'sumPrecise', MathSumPrecise, 1);
  InstallToStringTag(V, 'Math');
end;

end.
