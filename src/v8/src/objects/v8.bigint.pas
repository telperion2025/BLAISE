{ v8.bigint - whole numbers of any size. After Chromium 150's v8/src/objects/bigint.* and v8/src/bigint/*. Copyright
  2017 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: digits have 32 bits. Numbers are multiplied as on paper, or by Karatsuba's method, and
  divided as on paper; a large one becomes a string by halves. V8 has faster ways for numbers of many thousand digits. }
unit v8.bigint;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.string_;

const
  kMaxBigIntBits = 1 shl 30;

function NewBigInt(Length: LongInt): TTagged;
function BigIntFromInt64(Value: Int64): TTagged;
function BigIntFromUInt64(Value: QWord): TTagged;
{ a whole number }
function BigIntFromDouble(Value: Double): TTagged;
{ digits only. The first sixteenth, eighth or half may have a prefix that is taken off before }
function BigIntFromDigits(const C: TChars; First, Last, Radix: LongInt): TTagged;
{ as Number.parse would read it: with spaces and prefixes. 0 if it is none }
function StringToBigInt(V: TTagged): TTagged;
function BigIntToString(V: TTagged; Radix: LongInt = 10): TTagged;
{ the nearest }
function BigIntToDouble(V: TTagged): Double;
{ the lowest 64 bits }
function BigIntAsUInt64(V: TTagged): QWord; overload;
function BigIntAsUInt64(V: TTagged; out IsLossless: Boolean): QWord; overload;
function BigIntAsInt64(V: TTagged; out IsLossless: Boolean): Int64;

function BigIntIsZero(V: TTagged): Boolean; inline;
function BigIntIsNegative(V: TTagged): Boolean; inline;
function BigIntEquals(A, B: TTagged): Boolean;
function BigIntCompare(A, B: TTagged): LongInt;
{ 2 if B is no number }
function BigIntCompareToDouble(A: TTagged; B: Double): LongInt;

{ These throw if the result is too large, or for a division by 0 }
function BigIntAdd(A, B: TTagged): TTagged;
function BigIntSubtract(A, B: TTagged): TTagged;
function BigIntMultiply(A, B: TTagged): TTagged;
function BigIntDivide(A, B: TTagged): TTagged;
function BigIntRemainder(A, B: TTagged): TTagged;
function BigIntExponentiate(A, B: TTagged): TTagged;
function BigIntNegate(A: TTagged): TTagged;
function BigIntAnd(A, B: TTagged): TTagged;
function BigIntOr(A, B: TTagged): TTagged;
function BigIntXor(A, B: TTagged): TTagged;
function BigIntNot(A: TTagged): TTagged;
function BigIntShiftLeft(A, B: TTagged): TTagged;
function BigIntShiftRight(A, B: TTagged): TTagged;
function BigIntAsIntN(Bits: QWord; A: TTagged): TTagged;
function BigIntAsUintN(Bits: QWord; A: TTagged): TTagged;

implementation

uses
  v8.roots, v8.heap, v8.isolate, v8.message_template, v8.char_predicates;

const
  kMaxLength = kMaxBigIntBits div 32;
  kKaratsubaThreshold = 40;

type
  PDigits = PLongWord;

{ of a digit in any base, or something larger }
function DigitValue(C: LongWord): LongInt;
begin
  case C of
    48..57: Result := C - 48;
    65..90: Result := C - 55;
    97..122: Result := C - 87;
  else
    Result := 99;
  end;
end;

function BigInt(V: TTagged): PBigInt; inline;
begin
  Result := At(V);
end;

procedure TooBig;
begin
  ThrowRangeError(TMessageTemplate.kBigIntTooBig);
end;

function NewBigInt(Length: LongInt): TTagged;
begin
  if Length > kMaxLength then
    TooBig;
  Result := AllocateRaw(Maps[TInstanceType.BIGINT], kBigIntHeaderSize + PtrUInt(Length) * 4);
  BigInt(Result).Length := Length;
end;

{ without zeros at the top }
function Normalize(V: TTagged): TTagged;
var
  P: PBigInt;
begin
  Result := V;
  P := At(V);
  while (P.Length > 0) and (P.Digits[P.Length - 1] = 0) do
    Dec(P.Length);
  if P.Length = 0 then
    P.IsNegative := False;
end;

function BigIntFromUInt64(Value: QWord): TTagged;
begin
  Result := NewBigInt(2);
  BigInt(Result).Digits[0] := LongWord(Value);
  BigInt(Result).Digits[1] := LongWord(Value shr 32);
  Result := Normalize(Result);
end;

function BigIntFromInt64(Value: Int64): TTagged;
begin
  if Value >= 0 then
    Exit(BigIntFromUInt64(Value));
  Result := BigIntFromUInt64(QWord(0) - QWord(Value));
  BigInt(Result).IsNegative := True;
end;

function BigIntFromDouble(Value: Double): TTagged;
var
  Bits, Mantissa: QWord;
  Exponent, Word_, Shift: LongInt;
  P: PBigInt;
begin
  if Value = 0 then
    Exit(NewBigInt(0));
  Bits := PQWord(@Value)^;
  Exponent := LongInt((Bits shr 52) and $7FF) - 1075;
  Mantissa := (Bits and QWord($FFFFFFFFFFFFF)) or QWord($10000000000000);
  if Exponent <= 0 then
  begin
    Result := BigIntFromUInt64(Mantissa shr (-Exponent));
    BigInt(Result).IsNegative := Value < 0;
    Exit;
  end;
  Word_ := Exponent div 32;
  Shift := Exponent and 31;
  Result := NewBigInt(Word_ + 3);
  P := BigInt(Result);
  P.Digits[Word_] := LongWord(Mantissa shl Shift);
  P.Digits[Word_ + 1] := LongWord((Mantissa shr (32 - Shift)));
  if Shift > 0 then
    P.Digits[Word_ + 2] := LongWord((Mantissa shr 32) shr (32 - Shift));
  P.IsNegative := Value < 0;
  Result := Normalize(Result);
end;

function BigIntIsZero(V: TTagged): Boolean;
begin
  Result := BigInt(V).Length = 0;
end;

function BigIntIsNegative(V: TTagged): Boolean;
begin
  Result := BigInt(V).IsNegative;
end;

{ --- without the sign --- }

function CompareDigits(A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt): LongInt;
var
  I: LongInt;
begin
  while (CountA > 0) and (A[CountA - 1] = 0) do
    Dec(CountA);
  while (CountB > 0) and (B[CountB - 1] = 0) do
    Dec(CountB);
  if CountA <> CountB then
  begin
    if CountA < CountB then
      Exit(-1);
    Exit(1);
  end;
  for I := CountA - 1 downto 0 do
    if A[I] <> B[I] then
    begin
      if A[I] < B[I] then
        Exit(-1);
      Exit(1);
    end;
  Result := 0;
end;

function CompareAbsolute(A, B: PBigInt): LongInt; inline;
begin
  Result := CompareDigits(@A.Digits[0], A.Length, @B.Digits[0], B.Length);
end;

{ Z has as many as the longer one, and what is over is the result. Z may be one of them }
function AddDigits(Z, A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt): LongWord;
var
  I: LongInt;
  Sum: QWord;
  T: PDigits;
begin
  if CountA < CountB then
  begin
    T := A;
    A := B;
    B := T;
    I := CountA;
    CountA := CountB;
    CountB := I;
  end;
  Sum := 0;
  for I := 0 to CountB - 1 do
  begin
    Sum := Sum + A[I] + B[I];
    Z[I] := LongWord(Sum);
    Sum := Sum shr 32;
  end;
  for I := CountB to CountA - 1 do
  begin
    Sum := Sum + A[I];
    Z[I] := LongWord(Sum);
    Sum := Sum shr 32;
  end;
  Result := LongWord(Sum);
end;

{ A is not less than B }
procedure SubtractDigits(Z, A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt);
var
  I: LongInt;
  Borrow, Value: Int64;
begin
  Borrow := 0;
  for I := 0 to CountA - 1 do
  begin
    Value := Int64(A[I]) - Borrow;
    if I < CountB then
      Value := Value - B[I];
    Borrow := Ord(Value < 0);
    Z[I] := LongWord(Value);
  end;
end;

{ Z has CountA + CountB digits, and is neither of them }
procedure MultiplySchoolbook(Z, A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt);
var
  I, J: LongInt;
  Carry, Factor: QWord;
begin
  FillDWord(Z^, CountA + CountB, 0);
  for I := 0 to CountA - 1 do
  begin
    Factor := A[I];
    if Factor = 0 then
      Continue;
    Carry := 0;
    for J := 0 to CountB - 1 do
    begin
      Carry := Carry + Factor * B[J] + Z[I + J];
      Z[I + J] := LongWord(Carry);
      Carry := Carry shr 32;
    end;
    Z[I + CountB] := LongWord(Carry);
  end;
end;

{ Z has to have room for what comes }
procedure AddInPlace(Z, A: PDigits; Count: LongInt);
var
  I: LongInt;
  Sum: QWord;
begin
  Sum := 0;
  for I := 0 to Count - 1 do
  begin
    Sum := Sum + Z[I] + A[I];
    Z[I] := LongWord(Sum);
    Sum := Sum shr 32;
  end;
  I := Count;
  while Sum <> 0 do
  begin
    Sum := Sum + Z[I];
    Z[I] := LongWord(Sum);
    Sum := Sum shr 32;
    Inc(I);
  end;
end;

procedure MultiplyDigits(Z, A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt);
var
  Half, I: LongInt;
  T: PDigits;
  Scratch, SumA, SumB, Middle: PDigits;
begin
  if CountA < CountB then
  begin
    T := A;
    A := B;
    B := T;
    I := CountA;
    CountA := CountB;
    CountB := I;
  end;
  if CountB < kKaratsubaThreshold then
  begin
    MultiplySchoolbook(Z, A, CountA, B, CountB);
    Exit;
  end;
  if CountB * 2 <= CountA then
  begin
    { pieces of the longer one, each as long as the shorter }
    FillDWord(Z^, CountA + CountB, 0);
    Scratch := GetMem(CountB * 2 * 4);
    I := 0;
    while I < CountA do
    begin
      Half := CountA - I;
      if Half > CountB then
        Half := CountB;
      MultiplyDigits(Scratch, A + I, Half, B, CountB);
      { what is above is still 0 }
      AddDigits(Z + I, Z + I, Half + CountB, Scratch, Half + CountB);
      Inc(I, CountB);
    end;
    FreeMem(Scratch);
    Exit;
  end;
  { (a1 x + a0) (b1 x + b0) = a1 b1 x x + ((a1 + a0) (b1 + b0) - a1 b1 - a0 b0) x + a0 b0 }
  Half := (CountA + 1) div 2;
  MultiplyDigits(Z, A, Half, B, Half);
  MultiplyDigits(Z + Half * 2, A + Half, CountA - Half, B + Half, CountB - Half);
  Scratch := GetMem((Half + 1) * 4 * 4);
  SumA := Scratch;
  SumB := Scratch + Half + 1;
  Middle := SumB + Half + 1;
  SumA[Half] := AddDigits(SumA, A, Half, A + Half, CountA - Half);
  SumB[Half] := AddDigits(SumB, B, Half, B + Half, CountB - Half);
  MultiplyDigits(Middle, SumA, Half + 1, SumB, Half + 1);
  SubtractDigits(Middle, Middle, Half * 2 + 2, Z, Half * 2);
  SubtractDigits(Middle, Middle, Half * 2 + 2, Z + Half * 2, CountA + CountB - Half * 2);
  I := Half * 2 + 2;
  while (I > 0) and (Middle[I - 1] = 0) do
    Dec(I);
  AddInPlace(Z + Half, Middle, I);
  FreeMem(Scratch);
end;

{ Q has CountA digits, or is nil }
function DivideSingle(Q, A: PDigits; CountA: LongInt; B: LongWord): LongWord;
var
  I: LongInt;
  Rest: QWord;
begin
  Rest := 0;
  for I := CountA - 1 downto 0 do
  begin
    Rest := Rest shl 32 or A[I];
    if Q <> nil then
      Q[I] := LongWord(Rest div B);
    Rest := Rest mod B;
  end;
  Result := LongWord(Rest);
end;

{ Knuth's algorithm D. A is not less than B, and B has two digits or more. Q has CountA - CountB + 1 digits and R CountB,
  or they are nil }
procedure DivideDigits(Q, R, A: PDigits; CountA: LongInt; B: PDigits; CountB: LongInt);
var
  U, V: PDigits;
  Shift, I, J: LongInt;
  Guess, Rest, Carry: QWord;
  Borrow: Int64;
begin
  U := GetMem((CountA + 1 + CountB) * 4);
  V := U + CountA + 1;
  Shift := 31 - BsrDWord(B[CountB - 1]);
  if Shift = 0 then
  begin
    Move(A^, U^, CountA * 4);
    U[CountA] := 0;
    Move(B^, V^, CountB * 4);
  end
  else
  begin
    U[CountA] := A[CountA - 1] shr (32 - Shift);
    for I := CountA - 1 downto 1 do
      U[I] := A[I] shl Shift or A[I - 1] shr (32 - Shift);
    U[0] := A[0] shl Shift;
    for I := CountB - 1 downto 1 do
      V[I] := B[I] shl Shift or B[I - 1] shr (32 - Shift);
    V[0] := B[0] shl Shift;
  end;
  for J := CountA - CountB downto 0 do
  begin
    Rest := QWord(U[J + CountB]) shl 32 or U[J + CountB - 1];
    Guess := Rest div V[CountB - 1];
    Rest := Rest mod V[CountB - 1];
    while (Guess shr 32 <> 0) or (QWord(LongWord(Guess)) * V[CountB - 2] > Rest shl 32 or U[J + CountB - 2]) do
    begin
      Dec(Guess);
      Rest := Rest + V[CountB - 1];
      if Rest shr 32 <> 0 then
        Break;
    end;
    Borrow := 0;
    Carry := 0;
    for I := 0 to CountB - 1 do
    begin
      Carry := Carry + Guess * V[I];
      Borrow := Int64(U[I + J]) - Int64(LongWord(Carry)) - Borrow;
      U[I + J] := LongWord(Borrow);
      Borrow := Ord(Borrow < 0);
      Carry := Carry shr 32;
    end;
    Borrow := Int64(U[J + CountB]) - Int64(Carry) - Borrow;
    U[J + CountB] := LongWord(Borrow);
    if Borrow < 0 then
    begin
      { one too many }
      Dec(Guess);
      Inc(U[J + CountB], AddDigits(U + J, U + J, CountB, V, CountB));
    end;
    if Q <> nil then
      Q[J] := LongWord(Guess);
  end;
  if R <> nil then
    if Shift = 0 then
      Move(U^, R^, CountB * 4)
    else
      for I := 0 to CountB - 1 do
        R[I] := U[I] shr Shift or U[I + 1] shl (32 - Shift);
  FreeMem(U);
end;

{ --- with it --- }

function BigIntEquals(A, B: TTagged): Boolean;
begin
  Result := (BigInt(A).IsNegative = BigInt(B).IsNegative) and (CompareAbsolute(BigInt(A), BigInt(B)) = 0);
end;

function BigIntCompare(A, B: TTagged): LongInt;
begin
  if BigInt(A).IsNegative <> BigInt(B).IsNegative then
  begin
    if BigInt(A).IsNegative then
      Exit(-1);
    Exit(1);
  end;
  Result := CompareAbsolute(BigInt(A), BigInt(B));
  if BigInt(A).IsNegative then
    Result := -Result;
end;

function BigIntCompareToDouble(A: TTagged; B: Double): LongInt;
var
  Bits: QWord;
  Whole: Double;
begin
  Bits := PQWord(@B)^;
  if (Bits shr 52) and $7FF = $7FF then
  begin
    if Bits shl 12 <> 0 then
      Exit(2);
    if B > 0 then
      Exit(-1);
    Exit(1);
  end;
  Whole := Int(B);
  Result := BigIntCompare(A, BigIntFromDouble(Whole));
  if Result = 0 then
    if B > Whole then
      Result := -1
    else if B < Whole then
      Result := 1;
end;

{ |A| + |B| or, if it is not less, |A| - |B| }
function AddAbsolute(A, B: TTagged; IsNegative: Boolean): TTagged;
var
  X, Y: PBigInt;
  Length: LongInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  Length := X.Length;
  if Y.Length > Length then
    Length := Y.Length;
  { one that is just as large as can be would not fit with one digit more, even if that is 0 }
  if Length = kMaxLength then
  begin
    Result := NewBigInt(Length);
    if AddDigits(@BigInt(Result).Digits[0], @X.Digits[0], X.Length, @Y.Digits[0], Y.Length) <> 0 then
      TooBig;
  end
  else
  begin
    Result := NewBigInt(Length + 1);
    BigInt(Result).Digits[Length] := AddDigits(@BigInt(Result).Digits[0], @X.Digits[0], X.Length, @Y.Digits[0],
      Y.Length);
  end;
  BigInt(Result).IsNegative := IsNegative;
  Result := Normalize(Result);
end;

function SubtractAbsolute(A, B: TTagged; IsNegative: Boolean): TTagged;
var
  X, Y: PBigInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  Result := NewBigInt(X.Length);
  SubtractDigits(@BigInt(Result).Digits[0], @X.Digits[0], X.Length, @Y.Digits[0], Y.Length);
  BigInt(Result).IsNegative := IsNegative;
  Result := Normalize(Result);
end;

function AddSigned(A, B: TTagged; IsNegativeB: Boolean): TTagged;
var
  IsNegativeA: Boolean;
begin
  IsNegativeA := BigInt(A).IsNegative;
  if IsNegativeA = IsNegativeB then
    Result := AddAbsolute(A, B, IsNegativeA)
  else if CompareAbsolute(BigInt(A), BigInt(B)) >= 0 then
    Result := SubtractAbsolute(A, B, IsNegativeA)
  else
    Result := SubtractAbsolute(B, A, IsNegativeB);
end;

function BigIntAdd(A, B: TTagged): TTagged;
begin
  Result := AddSigned(A, B, BigInt(B).IsNegative);
end;

function BigIntSubtract(A, B: TTagged): TTagged;
begin
  Result := AddSigned(A, B, not BigInt(B).IsNegative);
end;

function BigIntNegate(A: TTagged): TTagged;
var
  P: PBigInt;
begin
  P := BigInt(A);
  if P.Length = 0 then
    Exit(A);
  Result := NewBigInt(P.Length);
  Move(P.Digits[0], BigInt(Result).Digits[0], P.Length * 4);
  BigInt(Result).IsNegative := not P.IsNegative;
end;

function BigIntMultiply(A, B: TTagged): TTagged;
var
  X, Y: PBigInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  if X.Length = 0 then
    Exit(A);
  if Y.Length = 0 then
    Exit(B);
  Result := NewBigInt(X.Length + Y.Length);
  MultiplyDigits(@BigInt(Result).Digits[0], @X.Digits[0], X.Length, @Y.Digits[0], Y.Length);
  BigInt(Result).IsNegative := X.IsNegative <> Y.IsNegative;
  Result := Normalize(Result);
end;

function BigIntDivide(A, B: TTagged): TTagged;
var
  X, Y: PBigInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  if Y.Length = 0 then
    ThrowRangeError(TMessageTemplate.kBigIntDivZero);
  if CompareAbsolute(X, Y) < 0 then
    Exit(NewBigInt(0));
  Result := NewBigInt(X.Length - Y.Length + 1);
  if Y.Length = 1 then
    DivideSingle(@BigInt(Result).Digits[0], @X.Digits[0], X.Length, Y.Digits[0])
  else
    DivideDigits(@BigInt(Result).Digits[0], nil, @X.Digits[0], X.Length, @Y.Digits[0], Y.Length);
  BigInt(Result).IsNegative := X.IsNegative <> Y.IsNegative;
  Result := Normalize(Result);
end;

function BigIntRemainder(A, B: TTagged): TTagged;
var
  X, Y: PBigInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  if Y.Length = 0 then
    ThrowRangeError(TMessageTemplate.kBigIntDivZero);
  if CompareAbsolute(X, Y) < 0 then
    Exit(A);
  Result := NewBigInt(Y.Length);
  if Y.Length = 1 then
    BigInt(Result).Digits[0] := DivideSingle(nil, @X.Digits[0], X.Length, Y.Digits[0])
  else
    DivideDigits(nil, @BigInt(Result).Digits[0], @X.Digits[0], X.Length, @Y.Digits[0], Y.Length);
  BigInt(Result).IsNegative := X.IsNegative;
  Result := Normalize(Result);
end;

function BigIntExponentiate(A, B: TTagged): TTagged;
var
  X, Y: PBigInt;
  Exponent: LongWord;
  Base: TTagged;
begin
  X := BigInt(A);
  Y := BigInt(B);
  if Y.IsNegative then
    ThrowRangeError(TMessageTemplate.kMustBePositive, AsciiString('Exponent'));
  if Y.Length = 0 then
    Exit(BigIntFromInt64(1));
  if X.Length = 0 then
    Exit(A);
  if (X.Length = 1) and (X.Digits[0] = 1) then
  begin
    if X.IsNegative and (Y.Digits[0] and 1 = 0) then
      Exit(BigIntNegate(A));
    Exit(A);
  end;
  if (Y.Length > 1) or (Y.Digits[0] >= kMaxBigIntBits) then
    TooBig;
  Exponent := Y.Digits[0];
  if (X.Length = 1) and (X.Digits[0] = 2) then
  begin
    Result := NewBigInt(Exponent div 32 + 1);
    BigInt(Result).Digits[Exponent div 32] := LongWord(1) shl (Exponent and 31);
    BigInt(Result).IsNegative := X.IsNegative and (Exponent and 1 <> 0);
    Exit;
  end;
  Result := 0;
  Base := A;
  while True do
  begin
    if Exponent and 1 <> 0 then
      if Result = 0 then
        Result := Base
      else
        Result := BigIntMultiply(Result, Base);
    Exponent := Exponent shr 1;
    if Exponent = 0 then
      Break;
    Base := BigIntMultiply(Base, Base);
  end;
end;

{ --- bits, as if a negative number had ones without end above --- }

function BitOperation(A, B: TTagged; Which: LongInt): TTagged;
var
  X, Y, Z: PBigInt;
  I, Length: LongInt;
  DX, DY, DZ, CarryX, CarryY, CarryZ: LongWord;

  function Digit(P: PBigInt; I: LongInt; var Carry: LongWord): LongWord; inline;
  begin
    if I < P.Length then
      Result := P.Digits[I]
    else
      Result := 0;
    if P.IsNegative then
    begin
      Result := not Result + Carry;
      if (Carry = 1) and (Result <> 0) then
        Carry := 0;
    end;
  end;

begin
  X := BigInt(A);
  Y := BigInt(B);
  Length := X.Length;
  if Y.Length > Length then
    Length := Y.Length;
  if Length < kMaxLength then
    Inc(Length);
  Result := NewBigInt(Length);
  Z := BigInt(Result);
  case Which of
    0: Z.IsNegative := X.IsNegative and Y.IsNegative;
    1: Z.IsNegative := X.IsNegative or Y.IsNegative;
  else
    Z.IsNegative := X.IsNegative <> Y.IsNegative;
  end;
  CarryX := 1;
  CarryY := 1;
  CarryZ := 1;
  for I := 0 to Length - 1 do
  begin
    DX := Digit(X, I, CarryX);
    DY := Digit(Y, I, CarryY);
    case Which of
      0: DZ := DX and DY;
      1: DZ := DX or DY;
    else
      DZ := DX xor DY;
    end;
    if Z.IsNegative then
    begin
      DZ := not DZ + CarryZ;
      if (CarryZ = 1) and (DZ <> 0) then
        CarryZ := 0;
    end;
    Z.Digits[I] := DZ;
  end;
  Result := Normalize(Result);
end;

function BigIntAnd(A, B: TTagged): TTagged;
begin
  Result := BitOperation(A, B, 0);
end;

function BigIntOr(A, B: TTagged): TTagged;
begin
  Result := BitOperation(A, B, 1);
end;

function BigIntXor(A, B: TTagged): TTagged;
begin
  Result := BitOperation(A, B, 2);
end;

function BigIntNot(A: TTagged): TTagged;
begin
  { - A - 1 }
  Result := BigIntSubtract(BigIntNegate(A), BigIntFromInt64(1));
end;

function ShiftUp(A: TTagged; Count: LongWord): TTagged;
var
  X, Z: PBigInt;
  Words, Bits, I: LongInt;
begin
  X := BigInt(A);
  Words := Count div 32;
  Bits := Count and 31;
  if Int64(X.Length) + Words > kMaxLength then
    TooBig;
  if X.Length + Words = kMaxLength then
  begin
    if (Bits > 0) and (X.Digits[X.Length - 1] shr (32 - Bits) <> 0) then
      TooBig;
    Result := NewBigInt(X.Length + Words);
  end
  else
    Result := NewBigInt(X.Length + Words + 1);
  Z := BigInt(Result);
  if Bits = 0 then
    Move(X.Digits[0], Z.Digits[Words], X.Length * 4)
  else
    for I := 0 to X.Length - 1 do
    begin
      Z.Digits[Words + I] := Z.Digits[Words + I] or X.Digits[I] shl Bits;
      if Words + I + 1 < Z.Length then
        Z.Digits[Words + I + 1] := X.Digits[I] shr (32 - Bits);
    end;
  Z.IsNegative := X.IsNegative;
  Result := Normalize(Result);
end;

function ShiftDown(A: TTagged; Count: LongWord): TTagged;
var
  X, Z: PBigInt;
  Words, Bits, I: LongInt;
  HasRest: Boolean;
begin
  X := BigInt(A);
  if Count div 32 >= LongWord(X.Length) then
  begin
    if X.IsNegative then
      Exit(BigIntFromInt64(-1));
    Exit(NewBigInt(0));
  end;
  Words := Count div 32;
  Bits := Count and 31;
  Result := NewBigInt(X.Length - Words);
  Z := BigInt(Result);
  for I := 0 to Z.Length - 1 do
  begin
    Z.Digits[I] := X.Digits[Words + I] shr Bits;
    if (Bits > 0) and (Words + I + 1 < X.Length) then
      Z.Digits[I] := Z.Digits[I] or X.Digits[Words + I + 1] shl (32 - Bits);
  end;
  Z.IsNegative := X.IsNegative;
  HasRest := False;
  if X.IsNegative then
  begin
    { down, and not towards 0 }
    for I := 0 to Words - 1 do
      HasRest := HasRest or (X.Digits[I] <> 0);
    HasRest := HasRest or (X.Digits[Words] and ((LongWord(1) shl Bits) - 1) <> 0);
  end;
  Result := Normalize(Result);
  if HasRest then
    Result := BigIntSubtract(Result, BigIntFromInt64(1));
end;

function Shift(A, B: TTagged; IsLeft: Boolean): TTagged;
var
  Y: PBigInt;
begin
  Y := BigInt(B);
  if (Y.Length = 0) or (BigInt(A).Length = 0) then
    Exit(A);
  if Y.IsNegative then
    IsLeft := not IsLeft;
  if (Y.Length > 1) or (Y.Digits[0] > kMaxBigIntBits) then
  begin
    if IsLeft then
      TooBig;
    if BigInt(A).IsNegative then
      Exit(BigIntFromInt64(-1));
    Exit(NewBigInt(0));
  end;
  if IsLeft then
    Result := ShiftUp(A, Y.Digits[0])
  else
    Result := ShiftDown(A, Y.Digits[0]);
end;

function BigIntShiftLeft(A, B: TTagged): TTagged;
begin
  Result := Shift(A, B, True);
end;

function BigIntShiftRight(A, B: TTagged): TTagged;
begin
  Result := Shift(A, B, False);
end;

function PowerOfTwo(Bits: LongInt): TTagged;
begin
  Result := NewBigInt(Bits div 32 + 1);
  BigInt(Result).Digits[Bits div 32] := LongWord(1) shl (Bits and 31);
end;

function BigIntAsUintN(Bits: QWord; A: TTagged): TTagged;
var
  X, Z: PBigInt;
  Length, I: LongInt;
begin
  X := BigInt(A);
  if Bits = 0 then
    Exit(NewBigInt(0));
  if not X.IsNegative and (Bits >= QWord(X.Length) * 32) then
    Exit(A);
  if Bits > kMaxBigIntBits then
    TooBig;
  if X.IsNegative then
    Exit(BigIntAnd(A, BigIntSubtract(PowerOfTwo(Bits), BigIntFromInt64(1))));
  Length := (Bits + 31) div 32;
  Result := NewBigInt(Length);
  Z := BigInt(Result);
  for I := 0 to Length - 1 do
    if I < X.Length then
      Z.Digits[I] := X.Digits[I];
  if Bits and 31 <> 0 then
    Z.Digits[Length - 1] := Z.Digits[Length - 1] and ((LongWord(1) shl (Bits and 31)) - 1);
  Result := Normalize(Result);
end;

function BigIntAsIntN(Bits: QWord; A: TTagged): TTagged;
var
  X: PBigInt;
begin
  X := BigInt(A);
  if (Bits = 0) or (X.Length = 0) then
    Exit(NewBigInt(0));
  if Bits > QWord(X.Length) * 32 then
    Exit(A);
  Result := BigIntAsUintN(Bits, A);
  if BigInt(Result).Length = 0 then
    Exit;
  X := BigInt(Result);
  if (LongInt((Bits - 1) div 32) < X.Length) and
    (X.Digits[(Bits - 1) div 32] and (LongWord(1) shl ((Bits - 1) and 31)) <> 0) then
    Result := BigIntSubtract(Result, PowerOfTwo(Bits));
end;

{ --- conversions --- }

function BigIntAsUInt64(V: TTagged): QWord;
var
  P: PBigInt;
begin
  P := BigInt(V);
  Result := 0;
  if P.Length > 0 then
    Result := P.Digits[0];
  if P.Length > 1 then
    Result := Result or QWord(P.Digits[1]) shl 32;
  if P.IsNegative then
    Result := QWord(0) - Result;
end;

function BigIntAsUInt64(V: TTagged; out IsLossless: Boolean): QWord;
begin
  IsLossless := (BigInt(V).Length <= 2) and not BigInt(V).IsNegative;
  Result := BigIntAsUInt64(V);
end;

function BigIntAsInt64(V: TTagged; out IsLossless: Boolean): Int64;
begin
  Result := Int64(BigIntAsUInt64(V));
  IsLossless := (BigInt(V).Length <= 2) and ((Result = 0) or ((Result < 0) = BigInt(V).IsNegative));
end;

function BigIntToDouble(V: TTagged): Double;
var
  P: PBigInt;
  Top, I: LongInt;
  Mantissa, Bits: QWord;
  Exponent, Shift: LongInt;
  HasRest: Boolean;
begin
  P := BigInt(V);
  if P.Length = 0 then
    Exit(0);
  Top := P.Length - 1;
  Exponent := Top * 32 + LongInt(BsrDWord(P.Digits[Top]));
  if Exponent > 1023 then
  begin
    if P.IsNegative then
      Exit(NumberValue(MinusInfinityValue));
    Exit(NumberValue(InfinityValue));
  end;
  { the highest 64 bits }
  Shift := 31 - LongInt(BsrDWord(P.Digits[Top]));
  Mantissa := QWord(P.Digits[Top]) shl 32;
  if Top >= 1 then
    Mantissa := Mantissa or P.Digits[Top - 1];
  HasRest := False;
  if Shift > 0 then
  begin
    Mantissa := Mantissa shl Shift;
    if Top >= 2 then
    begin
      Mantissa := Mantissa or P.Digits[Top - 2] shr (32 - Shift);
      HasRest := LongWord(P.Digits[Top - 2] shl Shift) <> 0;
    end;
  end
  else if Top >= 2 then
    HasRest := P.Digits[Top - 2] <> 0;
  for I := 0 to Top - 3 do
    HasRest := HasRest or (P.Digits[I] <> 0);
  Bits := Mantissa and $7FF;
  Mantissa := Mantissa shr 11;
  if (Bits > $400) or ((Bits = $400) and (HasRest or (Mantissa and 1 <> 0))) then
  begin
    Inc(Mantissa);
    if Mantissa shr 53 <> 0 then
    begin
      Mantissa := Mantissa shr 1;
      Inc(Exponent);
      if Exponent > 1023 then
      begin
        if P.IsNegative then
          Exit(NumberValue(MinusInfinityValue));
        Exit(NumberValue(InfinityValue));
      end;
    end;
  end;
  Bits := (Mantissa and QWord($FFFFFFFFFFFFF)) or QWord(Exponent + 1023) shl 52;
  if P.IsNegative then
    Bits := Bits or QWord(1) shl 63;
  Result := PDouble(@Bits)^;
end;

function BigIntFromDigits(const C: TChars; First, Last, Radix: LongInt): TTagged;
var
  P: PBigInt;
  I, J, Used, PerPart, Length: LongInt;
  Part, Factor: LongWord;
  Carry: QWord;
  Half: LongInt;
  Low: TTagged;
begin
  while (First < Last) and (CharAt(C, First) = 48) do
    Inc(First);
  if Last - First > 4000 then
  begin
    { by halves }
    if (Last - First) * Int64(1) > Int64(kMaxBigIntBits) then
      TooBig;
    Half := (Last - First) div 2;
    Low := BigIntFromDigits(C, Last - Half, Last, Radix);
    Result := BigIntFromDigits(C, First, Last - Half, Radix);
    if Radix and (Radix - 1) = 0 then
      Exit(BigIntAdd(ShiftUp(Result, LongWord(Half) * BsrDWord(Radix)), Low));
    Exit(BigIntAdd(BigIntMultiply(Result, BigIntExponentiate(BigIntFromInt64(Radix), BigIntFromInt64(Half))), Low));
  end;
  Length := ((Last - First) * 6) div 32 + 1;
  Result := NewBigInt(Length);
  P := BigInt(Result);
  PerPart := 1;
  Factor := Radix;
  while QWord(Factor) * LongWord(Radix) <= $FFFFFFFF do
  begin
    Factor := Factor * LongWord(Radix);
    Inc(PerPart);
  end;
  Used := 0;
  I := First;
  while I < Last do
  begin
    J := 0;
    Part := 0;
    Factor := 1;
    while (I < Last) and (J < PerPart) do
    begin
      Part := Part * LongWord(Radix) + LongWord(DigitValue(CharAt(C, I)));
      Factor := Factor * LongWord(Radix);
      Inc(I);
      Inc(J);
    end;
    Carry := Part;
    for J := 0 to Used - 1 do
    begin
      Carry := Carry + QWord(P.Digits[J]) * Factor;
      P.Digits[J] := LongWord(Carry);
      Carry := Carry shr 32;
    end;
    if Carry <> 0 then
    begin
      P.Digits[Used] := LongWord(Carry);
      Inc(Used);
    end;
  end;
  Result := Normalize(Result);
end;

function StringToBigInt(V: TTagged): TTagged;
var
  C: TChars;
  First, Last, Radix, I: LongInt;
  IsNegative, HasSign: Boolean;
begin
  C := Chars(V);
  First := 0;
  Last := C.Length;
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, First)) do
    Inc(First);
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, Last - 1)) do
    Dec(Last);
  if First = Last then
    Exit(NewBigInt(0));
  IsNegative := CharAt(C, First) = 45;
  HasSign := IsNegative or (CharAt(C, First) = 43);
  if HasSign then
    Inc(First);
  Radix := 10;
  if (Last - First > 2) and (CharAt(C, First) = 48) and not HasSign then
  begin
    case CharAt(C, First + 1) or 32 of
      120: Radix := 16;
      111: Radix := 8;
      98: Radix := 2;
    end;
    if Radix <> 10 then
      Inc(First, 2);
  end;
  if First = Last then
    Exit(0);
  for I := First to Last - 1 do
    if DigitValue(CharAt(C, I)) >= Radix then
      Exit(0);
  Result := BigIntFromDigits(C, First, Last, Radix);
  if IsNegative then
    Result := BigIntNegate(Result);
end;

{ the digits of A, with zeros before them if there should be more }
procedure WriteDigits(A: TTagged; Radix, Minimum: LongInt; var Builder: TStringBuilder);
const
  kChars: array[0..35] of AnsiChar = '0123456789abcdefghijklmnopqrstuvwxyz';
var
  X: PBigInt;
  Work: PDigits;
  Text: PByte;
  Length, Count, PerPart, I, Room, Half: LongInt;
  Factor, Part: LongWord;
  Power, Quotient, Rest: TTagged;
begin
  X := BigInt(A);
  if X.Length > 200 then
  begin
    { the number of digits, rounded up }
    Room := Trunc(X.Length * 32 * Ln(2) / Ln(Radix)) + 2;
    Half := Room div 2;
    Power := BigIntExponentiate(BigIntFromInt64(Radix), BigIntFromInt64(Half));
    Quotient := BigIntDivide(A, Power);
    Rest := BigIntRemainder(A, Power);
    if BigIntIsZero(Quotient) then
    begin
      if Minimum > Half then
        for I := 1 to Minimum - Half do
          Builder.AddChar(48)
      else if Minimum < Half then
        Half := Minimum;
      WriteDigits(Rest, Radix, Half, Builder);
      Exit;
    end;
    WriteDigits(Quotient, Radix, Minimum - Half, Builder);
    WriteDigits(Rest, Radix, Half, Builder);
    Exit;
  end;
  Length := X.Length;
  Room := Length * 32 + 32;
  Work := GetMem(Length * 4 + 4 + Room);
  Text := PByte(Work) + Length * 4 + 4;
  Move(X.Digits[0], Work^, Length * 4);
  Count := 0;
  PerPart := 1;
  Factor := Radix;
  while QWord(Factor) * LongWord(Radix) <= $FFFFFFFF do
  begin
    Factor := Factor * LongWord(Radix);
    Inc(PerPart);
  end;
  while Length > 0 do
  begin
    Part := DivideSingle(Work, Work, Length, Factor);
    while (Length > 0) and (Work[Length - 1] = 0) do
      Dec(Length);
    for I := 1 to PerPart do
    begin
      if (Length = 0) and (Part = 0) then
        Break;
      Text[Count] := Ord(kChars[Part mod LongWord(Radix)]);
      Part := Part div LongWord(Radix);
      Inc(Count);
    end;
  end;
  while Minimum > Count do
  begin
    Builder.AddChar(48);
    Dec(Minimum);
  end;
  for I := Count - 1 downto 0 do
    Builder.AddChar(Text[I]);
  FreeMem(Work);
end;

function BigIntToString(V: TTagged; Radix: LongInt): TTagged;
var
  Builder: TStringBuilder;
  X: PBigInt;
begin
  X := BigInt(V);
  if X.Length = 0 then
    Exit(SingleCharacters[48]);
  { what cannot be a string need not be tried }
  if X.Length * 32 / (Ln(Radix) / Ln(2)) > kMaxStringLength then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
  Builder.Init(X.Length * 10 + 2);
  if X.IsNegative then
    Builder.AddChar(45);
  WriteDigits(V, Radix, 1, Builder);
  Result := Builder.Finish;
end;

end.
