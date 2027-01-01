{ v8.bigint - whole numbers of any size. After Chromium 150's v8/src/objects/bigint.* and v8/src/bigint/*. Copyright
  2017 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: digits have 32 bits. Numbers are multiplied as on paper, or by Karatsuba's method, and
  divided as on paper; a large one becomes a string by halves. V8 has faster ways for numbers of many thousand digits. }
unit v8.bigint;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.string_;

const
  { the most bits that a BigInt may have. V8 has the same limit }
  kMaxBigIntBits = 1 shl 30;

{ room for that many digits, all of them 0, and not negative }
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
  { the same limit, counted in digits }
  kMaxLength = kMaxBigIntBits div 32;
  { with fewer digits than this the method on paper is faster than Karatsuba's }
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

{ a script sees this as a RangeError }
procedure TooBig;
begin
  ThrowRangeError(TMessageTemplate.kBigIntTooBig);
end;

function NewBigInt(Length: LongInt): TTagged;
begin
  if Length > kMaxLength then
    TooBig;
  { the memory comes back filled with zeros, so that the digits need no loop }
  Result := AllocateRaw(Maps[TInstanceType.BIGINT], kBigIntHeaderSize + PtrUInt(Length) * 4);
  BigInt(Result).Length := Length;
end;

{ without zeros at the top }
function Normalize(V: TTagged): TTagged;
var
  P: PBigInt;
begin
  Result := V;
  { the length gets smaller in place. The digits that are left over stay unused at the end of the cell }
  P := At(V);
  while (P.Length > 0) and (P.Digits[P.Length - 1] = 0) do
    Dec(P.Length);
  { there is only one zero, and it has no sign }
  if P.Length = 0 then
    P.IsNegative := False;
end;

function BigIntFromUInt64(Value: QWord): TTagged;
begin
  Result := NewBigInt(2);
  { the lowest digit is first }
  BigInt(Result).Digits[0] := LongWord(Value);
  BigInt(Result).Digits[1] := LongWord(Value shr 32);
  Result := Normalize(Result);
end;

function BigIntFromInt64(Value: Int64): TTagged;
begin
  if Value >= 0 then
    Exit(BigIntFromUInt64(Value));
  { the subtraction also works for the smallest Int64, which has no positive partner }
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
  { a Double is Mantissa * 2 ** Exponent. 1075 is 1023 for the bias and 52 for the places of the mantissa }
  Exponent := LongInt((Bits shr 52) and $7FF) - 1075;
  { the first bit of the mantissa is not stored, so it is put back }
  Mantissa := (Bits and QWord($FFFFFFFFFFFFF)) or QWord($10000000000000);
  if Exponent <= 0 then
  begin
    { the lowest bits that go are 0, because the value is whole }
    Result := BigIntFromUInt64(Mantissa shr (-Exponent));
    BigInt(Result).IsNegative := Value < 0;
    Exit;
  end;
  { whole digits to move up by, and then the bits that are left }
  Word_ := Exponent div 32;
  Shift := Exponent and 31;
  { the 53 bits of the mantissa may touch three digits }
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
  { digits that are 0 at the top say nothing }
  while (CountA > 0) and (A[CountA - 1] = 0) do
    Dec(CountA);
  while (CountB > 0) and (B[CountB - 1] = 0) do
    Dec(CountB);
  { without them the longer number is the larger one }
  if CountA <> CountB then
  begin
    if CountA < CountB then
      Exit(-1);
    Exit(1);
  end;
  { or else the first digit from the top that differs decides }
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
  { A becomes the longer one }
  if CountA < CountB then
  begin
    T := A;
    A := B;
    B := T;
    I := CountA;
    CountA := CountB;
    CountB := I;
  end;
  { the upper half of Sum is what is carried to the next digit }
  Sum := 0;
  for I := 0 to CountB - 1 do
  begin
    Sum := Sum + A[I] + B[I];
    Z[I] := LongWord(Sum);
    Sum := Sum shr 32;
  end;
  { the shorter one has ended, so only the carry is added }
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
    { 1 if this digit had to borrow from the next one }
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
  { the products are added up in place, so it has to be 0 at first }
  FillDWord(Z^, CountA + CountB, 0);
  for I := 0 to CountA - 1 do
  begin
    Factor := A[I];
    { a digit that is 0 would add nothing }
    if Factor = 0 then
      Continue;
    Carry := 0;
    for J := 0 to CountB - 1 do
    begin
      { this cannot overflow: the largest product and two more digits just fit into 64 bits }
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
  { the carry may run on through the digits above }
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
  { A becomes the longer one }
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
  { a0 b0 goes into the lower half of the result, and a1 b1 into the upper half }
  MultiplyDigits(Z, A, Half, B, Half);
  MultiplyDigits(Z + Half * 2, A + Half, CountA - Half, B + Half, CountB - Half);
  Scratch := GetMem((Half + 1) * 4 * 4);
  SumA := Scratch;
  SumB := Scratch + Half + 1;
  Middle := SumB + Half + 1;
  { the sums may have one digit more than a half }
  SumA[Half] := AddDigits(SumA, A, Half, A + Half, CountA - Half);
  SumB[Half] := AddDigits(SumB, B, Half, B + Half, CountB - Half);
  MultiplyDigits(Middle, SumA, Half + 1, SumB, Half + 1);
  { what is left in the middle after this is a1 b0 + a0 b1 }
  SubtractDigits(Middle, Middle, Half * 2 + 2, Z, Half * 2);
  SubtractDigits(Middle, Middle, Half * 2 + 2, Z + Half * 2, CountA + CountB - Half * 2);
  { zeros at the top are left out, so that AddInPlace stays within the result }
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
    { the rest moves up by one digit, and the next digit comes in behind it }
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
  { one block for both: the dividend with one digit more, and the divisor }
  U := GetMem((CountA + 1 + CountB) * 4);
  V := U + CountA + 1;
  { both are moved up until the highest bit of the divisor is set. Only then the guess below is good enough }
  Shift := 31 - BsrDWord(B[CountB - 1]);
  if Shift = 0 then
  begin
    Move(A^, U^, CountA * 4);
    U[CountA] := 0;
    Move(B^, V^, CountB * 4);
  end
  else
  begin
    { what the shift pushes out at the top goes into the extra digit }
    U[CountA] := A[CountA - 1] shr (32 - Shift);
    for I := CountA - 1 downto 1 do
      U[I] := A[I] shl Shift or A[I - 1] shr (32 - Shift);
    U[0] := A[0] shl Shift;
    for I := CountB - 1 downto 1 do
      V[I] := B[I] shl Shift or B[I - 1] shr (32 - Shift);
    V[0] := B[0] shl Shift;
  end;
  { one digit of the result each time, from the top }
  for J := CountA - CountB downto 0 do
  begin
    { the first two digits divided by the first one give a guess that is never too small }
    Rest := QWord(U[J + CountB]) shl 32 or U[J + CountB - 1];
    Guess := Rest div V[CountB - 1];
    Rest := Rest mod V[CountB - 1];
    { the second digit of the divisor tells whether the guess is too large }
    while (Guess shr 32 <> 0) or (QWord(LongWord(Guess)) * V[CountB - 2] > Rest shl 32 or U[J + CountB - 2]) do
    begin
      Dec(Guess);
      Rest := Rest + V[CountB - 1];
      if Rest shr 32 <> 0 then
        Break;
    end;
    { subtract the guess times the divisor }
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
    { the rest was moved up as well, and has to come down again }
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
  { of two negative numbers the one with more digits is the smaller one }
  if BigInt(A).IsNegative then
    Result := -Result;
end;

function BigIntCompareToDouble(A: TTagged; B: Double): LongInt;
var
  Bits: QWord;
  Whole: Double;
begin
  Bits := PQWord(@B)^;
  { infinite, or no number at all }
  if (Bits shr 52) and $7FF = $7FF then
  begin
    if Bits shl 12 <> 0 then
      Exit(2);
    if B > 0 then
      Exit(-1);
    Exit(1);
  end;
  { compare the whole part first. The fraction only matters if that is the same }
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
  { the same signs: the sizes are added, and the sign stays }
  if IsNegativeA = IsNegativeB then
    Result := AddAbsolute(A, B, IsNegativeA)
  { different signs: the smaller size is taken from the larger one, whose sign wins }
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
  { A - B is A + (-B), and no copy of B has to be made for that }
  Result := AddSigned(A, B, not BigInt(B).IsNegative);
end;

function BigIntNegate(A: TTagged): TTagged;
var
  P: PBigInt;
begin
  P := BigInt(A);
  { there is no negative zero }
  if P.Length = 0 then
    Exit(A);
  Result := NewBigInt(P.Length);
  { a new one is made, because the old one may be in use elsewhere }
  Move(P.Digits[0], BigInt(Result).Digits[0], P.Length * 4);
  BigInt(Result).IsNegative := not P.IsNegative;
end;

function BigIntMultiply(A, B: TTagged): TTagged;
var
  X, Y: PBigInt;
begin
  X := BigInt(A);
  Y := BigInt(B);
  { 0 times anything is 0 }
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
  { the result is rounded towards 0 }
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
  { the rest has the sign of the dividend, as with ordinary numbers }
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
  { the result would be a fraction }
  if Y.IsNegative then
    ThrowRangeError(TMessageTemplate.kMustBePositive, AsciiString('Exponent'));
  if Y.Length = 0 then
    Exit(BigIntFromInt64(1));
  if X.Length = 0 then
    Exit(A);
  { 1 stays 1, and -1 only changes its sign. This works for any exponent, however large }
  if (X.Length = 1) and (X.Digits[0] = 1) then
  begin
    if X.IsNegative and (Y.Digits[0] and 1 = 0) then
      Exit(BigIntNegate(A));
    Exit(A);
  end;
  { everything else would be too large with such an exponent }
  if (Y.Length > 1) or (Y.Digits[0] >= kMaxBigIntBits) then
    TooBig;
  Exponent := Y.Digits[0];
  { a power of 2 is a single bit }
  if (X.Length = 1) and (X.Digits[0] = 2) then
  begin
    Result := NewBigInt(Exponent div 32 + 1);
    BigInt(Result).Digits[Exponent div 32] := LongWord(1) shl (Exponent and 31);
    BigInt(Result).IsNegative := X.IsNegative and (Exponent and 1 <> 0);
    Exit;
  end;
  Result := 0;
  { square and multiply: each bit of the exponent decides if this power is a part of the result }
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

{ Which is 0 for and, 1 for or, 2 for xor }
function BitOperation(A, B: TTagged; Which: LongInt): TTagged;
var
  X, Y, Z: PBigInt;
  I, Length: LongInt;
  DX, DY, DZ, CarryX, CarryY, CarryZ: LongWord;

  { one digit as in two's complement. A negative number is turned over, and 1 is added at the bottom }
  function Digit(P: PBigInt; I: LongInt; var Carry: LongWord): LongWord; inline;
  begin
    if I < P.Length then
      Result := P.Digits[I]
    else
      Result := 0;
    if P.IsNegative then
    begin
      Result := not Result + Carry;
      { the 1 goes on only while the digits are 0 after it was added }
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
  { one digit more for the sign }
  if Length < kMaxLength then
    Inc(Length);
  Result := NewBigInt(Length);
  Z := BigInt(Result);
  { the sign is found with the same operation, as if it were one more bit }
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
    { a negative result is turned back into a size with a sign }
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
  { at the limit there is no room for a spare digit, so check whether one would be needed }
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
    { each digit is spread over two digits of the result }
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
  { nothing is left. A negative number is rounded down to -1 }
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
  { bits that were lost make a negative number one smaller }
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
  { a shift by 0, or a shift of 0 }
  if (Y.Length = 0) or (BigInt(A).Length = 0) then
    Exit(A);
  { a negative count shifts the other way }
  if Y.IsNegative then
    IsLeft := not IsLeft;
  { so far that the result is known without doing it }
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

{ 2 ** Bits }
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
  { it fits already }
  if not X.IsNegative and (Bits >= QWord(X.Length) * 32) then
    Exit(A);
  if Bits > kMaxBigIntBits then
    TooBig;
  { a negative number is taken as two's complement, and the lowest bits of that are kept }
  if X.IsNegative then
    Exit(BigIntAnd(A, BigIntSubtract(PowerOfTwo(Bits), BigIntFromInt64(1))));
  { a positive one only has to be cut off }
  Length := (Bits + 31) div 32;
  Result := NewBigInt(Length);
  Z := BigInt(Result);
  for I := 0 to Length - 1 do
    if I < X.Length then
      Z.Digits[I] := X.Digits[I];
  { the bits above in the last digit go too }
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
  { first as without a sign }
  Result := BigIntAsUintN(Bits, A);
  if BigInt(Result).Length = 0 then
    Exit;
  X := BigInt(Result);
  { if the highest bit is set it stands for a negative number }
  if (LongInt((Bits - 1) div 32) < X.Length) and
    (X.Digits[(Bits - 1) div 32] and (LongWord(1) shl ((Bits - 1) and 31)) <> 0) then
    Result := BigIntSubtract(Result, PowerOfTwo(Bits));
end;

{ --- conversions --- }

function BigIntAsUInt64(V: TTagged): QWord;
var
  P: PBigInt;
begin
  { the sign is put in after the two lowest digits were joined }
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
  { the sign is only right if the highest bit of the 64 is not in use for the size }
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
  { the place of the highest bit is the exponent }
  Top := P.Length - 1;
  Exponent := Top * 32 + LongInt(BsrDWord(P.Digits[Top]));
  { larger than any Double }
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
  { whether anything but 0 is below these 64 bits }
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
  { the lowest eleven bits do not fit into a Double }
  Bits := Mantissa and $7FF;
  Mantissa := Mantissa shr 11;
  { up if they are more than a half, or exactly a half and the result would be odd }
  if (Bits > $400) or ((Bits = $400) and (HasRest or (Mantissa and 1 <> 0))) then
  begin
    Inc(Mantissa);
    { the mantissa became 2 ** 53, so that it needs one bit less and one more in the exponent }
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
  { put sign, exponent and mantissa together }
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
  { zeros at the front say nothing }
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
    { with a power of two as the base the halves only have to be shifted }
    if Radix and (Radix - 1) = 0 then
      Exit(BigIntAdd(ShiftUp(Result, LongWord(Half) * BsrDWord(Radix)), Low));
    Exit(BigIntAdd(BigIntMultiply(Result, BigIntExponentiate(BigIntFromInt64(Radix), BigIntFromInt64(Half))), Low));
  end;
  { 6 bits for a digit are enough for any base up to 36 }
  Length := ((Last - First) * 6) div 32 + 1;
  Result := NewBigInt(Length);
  P := BigInt(Result);
  { as many digits of the text at once as fit into 32 bits }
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
    { what is there times the factor, plus the new part }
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
  { 45 is the minus sign, and 43 the plus sign }
  IsNegative := CharAt(C, First) = 45;
  HasSign := IsNegative or (CharAt(C, First) = 43);
  if HasSign then
    Inc(First);
  Radix := 10;
  { a prefix like 0x is only allowed without a sign }
  if (Last - First > 2) and (CharAt(C, First) = 48) and not HasSign then
  begin
    { x, o or b, small or large }
    case CharAt(C, First + 1) or 32 of
      120: Radix := 16;
      111: Radix := 8;
      98: Radix := 2;
    end;
    if Radix <> 10 then
      Inc(First, 2);
  end;
  { there was a sign or a prefix and nothing else }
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
  { a large number is cut in two near the middle of its text, as dividing it digit by digit would take too long }
  if X.Length > 200 then
  begin
    { the number of digits, rounded up }
    Room := Trunc(X.Length * 32 * Ln(2) / Ln(Radix)) + 2;
    Half := Room div 2;
    Power := BigIntExponentiate(BigIntFromInt64(Radix), BigIntFromInt64(Half));
    Quotient := BigIntDivide(A, Power);
    Rest := BigIntRemainder(A, Power);
    { the estimate was too large, and there is only the lower half }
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
  { even with base 2 the text needs no more than one byte for each bit }
  Room := Length * 32 + 32;
  Work := GetMem(Length * 4 + 4 + Room);
  Text := PByte(Work) + Length * 4 + 4;
  Move(X.Digits[0], Work^, Length * 4);
  Count := 0;
  { how many digits of the text one division can give }
  PerPart := 1;
  Factor := Radix;
  while QWord(Factor) * LongWord(Radix) <= $FFFFFFFF do
  begin
    Factor := Factor * LongWord(Radix);
    Inc(PerPart);
  end;
  while Length > 0 do
  begin
    { the rest of the division is the lowest part of the text }
    Part := DivideSingle(Work, Work, Length, Factor);
    while (Length > 0) and (Work[Length - 1] = 0) do
      Dec(Length);
    for I := 1 to PerPart do
    begin
      { the last part is written without zeros before it }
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
  { the digits were found from the last to the first }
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
