{ base.strings.string_number_conversions - ported from
  base/strings/string_number_conversions.h and .cc and
  string_number_conversions_internal.h, Chromium 150.0.7871.323.
  Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The original has third_party/double-conversion for doubles. Here they are
    converted with whole numbers as long as it takes, which is always exact
    and gives the same text, but is slower.
  - All the integers are parsed by one function that is told the limits.
  - What gives the bytes of hexadecimal text gives them in a string. }
unit base.strings.string_number_conversions;

{$mode delphi}{$H+}{$implicitexceptions off}{$macro on}

interface

uses base.strings.string_view;

{ Whole numbers have only digits, and a - if they are below 0 }
function NumberToString(Value: LongInt): RawByteString; overload;
function NumberToString(Value: LongWord): RawByteString; overload;
function NumberToString(Value: Int64): RawByteString; overload;
function NumberToString(Value: QWord): RawByteString; overload;
{ as few digits as it takes to get the same number back; with an exponent
  below 1e-6 and from 1e12 on }
function NumberToString(Value: Double): RawByteString; overload;
{ as JavaScript writes it: with an exponent below 1e-6 and from 1e21 on }
function NumberToEcmaString(Value: Double): RawByteString;
{ Digits of it that count, zeros at the end taken away unless there is an
  exponent. That there is below 1e-6 and when the number has more digits before
  the point }
function NumberToPrecisionString(Value: Double; Digits: LongInt): RawByteString;
{ the same as text of 16-bit units }
function NumberToString16(Value: LongInt): UnicodeString; overload;
function NumberToString16(Value: LongWord): UnicodeString; overload;
function NumberToString16(Value: Int64): UnicodeString; overload;
function NumberToString16(Value: QWord): UnicodeString; overload;
function NumberToString16(Value: Double): UnicodeString; overload;
{ so many digits behind the point, a half rounded up. '' from 1e60 on }
function NumberToStringWithFixedPrecision(Value: Double; Digits: LongInt): RawByteString;
function NumberToString16WithFixedPrecision(Value: Double; Digits: LongInt): UnicodeString;

{ These are strict: False when there is anything but the number, white space in
  front included, or when it does not fit. Even then Output gets what there
  was:
  - what could be read up to the first thing that does not belong there;
  - the largest or smallest number when it does not fit;
  - 0 when there is nothing. }
{$define INTERFACE_PART}
{$define TView := TStringView}
{$I base.strings.string_number_conversions.inc}
{$define TView := TStringView16}
{$I base.strings.string_number_conversions.inc}
{$undef INTERFACE_PART}

{ to capital and to small letters }
function HexEncode(const Bytes: TStringView): RawByteString;
function HexEncodeLower(const Bytes: TStringView): RawByteString;
procedure AppendHexEncodedByte(B: Byte; var Output: RawByteString; UpperCase: Boolean = True);

{ like StringToInt and so on; 0x may stand in front }
function HexStringToInt(const Input: TStringView; out Output: LongInt): Boolean;
function HexStringToUInt(const Input: TStringView; out Output: LongWord): Boolean;
function HexStringToInt64(const Input: TStringView; out Output: Int64): Boolean;
function HexStringToUInt64(const Input: TStringView; out Output: QWord): Boolean;
{ two digits for a byte and nothing else. When it is not right, what could be
  read until then is in Output }
function HexStringToString(const Input: TStringView; out Output: RawByteString): Boolean;
{ only if it fills exactly so many bytes }
function HexStringToSpan(const Input: TStringView; Output: PByte; Size: SizeInt): Boolean;

implementation

uses base.bit_cast, base.strings.string_util, base.strings.utf_string_conversions;

{ what a digit stands for in this base, or -1 if it is none }
function CharToDigit(C, Base_: LongWord): LongInt; inline;
begin
  if (C >= Ord('0')) and (C <= Ord('9')) then Result := C - Ord('0')
  else if (C >= Ord('a')) and (C <= Ord('z')) then Result := C - Ord('a') + 10
  else if (C >= Ord('A')) and (C <= Ord('Z')) then Result := C - Ord('A') + 10
  else Exit(-1);
  { a digit, but not in this base }
  if LongWord(Result) >= Base_ then Result := -1;
end;

{ ---------------------------------------------------------- long numbers --- }

const
  { D and 10^k below stay under 3700 bits }
  BIG_WORDS = 128;

type
  { a whole number: N words, the lowest first, the highest not 0 }
  TBig = record
    N: LongInt;
    W: array[0..BIG_WORDS - 1] of LongWord;
  end;

{ A becomes V }
procedure BigSet(out A: TBig; V: QWord);
begin
  A.N := 0;
  { 32 bits at a time, the lowest first }
  while V <> 0 do
  begin
    A.W[A.N] := LongWord(V);
    Inc(A.N);
    V := V shr 32;
  end;
end;

{ A * M + C }
procedure BigMulAdd(var A: TBig; M, C: LongWord);
var I: LongInt; T: QWord;
begin
  { T has what is carried on to the next word }
  T := C;
  for I := 0 to A.N - 1 do
  begin
    T := T + QWord(A.W[I]) * M;
    A.W[I] := LongWord(T);
    T := T shr 32;
  end;
  if T <> 0 then
  begin
    CHECK(A.N < BIG_WORDS);
    A.W[A.N] := LongWord(T);
    Inc(A.N);
  end;
end;

{ A * 10^K, nine zeros at a time, which are as many as fit in a word }
procedure BigMulPow10(var A: TBig; K: LongInt);
const Pow: array[0..8] of LongWord = (1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000);
begin
  while K >= 9 do
  begin
    BigMulAdd(A, 1000000000, 0);
    Dec(K, 9);
  end;
  if K > 0 then BigMulAdd(A, Pow[K], 0);
end;

{ A * 2^K }
procedure BigShl(var A: TBig; K: LongInt);
var I, Words, Bits: LongInt; T: LongWord;
begin
  if (K = 0) or (A.N = 0) then Exit;
  { whole words, and what is left of the bits }
  Words := K shr 5;
  Bits := K and 31;
  CHECK(A.N + Words < BIG_WORDS);
  if Bits <> 0 then
  begin
    A.W[A.N] := 0;
    { from the highest word down, so that each is read before it is written }
    for I := A.N downto 1 do
    begin
      T := A.W[I - 1] shr (32 - Bits);
      A.W[I] := (A.W[I] shl Bits) or T;
    end;
    A.W[0] := A.W[0] shl Bits;
    { the additional word is only needed if something was moved into it }
    if A.W[A.N] <> 0 then Inc(A.N);
  end;
  if Words > 0 then
  begin
    CHECK(A.N + Words <= BIG_WORDS);
    for I := A.N - 1 downto 0 do A.W[I + Words] := A.W[I];
    for I := 0 to Words - 1 do A.W[I] := 0;
    Inc(A.N, Words);
  end;
end;

{ how many bits it takes to write it; 0 for 0 }
function BigBits(const A: TBig): LongInt;
begin
  if A.N = 0 then Exit(0);
  Result := (A.N - 1) * 32 + LongInt(BsrDWord(A.W[A.N - 1])) + 1;
end;

{ -1 if A is below B, 0 if they are equal, 1 if it is above }
function BigCompare(const A, B: TBig): LongInt;
var I: LongInt;
begin
  { the highest word is never 0, so the longer one is the larger }
  if A.N <> B.N then if A.N < B.N then Exit(-1) else Exit(1);
  for I := A.N - 1 downto 0 do
    if A.W[I] <> B.W[I] then if A.W[I] < B.W[I] then Exit(-1) else Exit(1);
  Result := 0;
end;

{ A - B, which must not be below 0 }
procedure BigSub(var A: TBig; const B: TBig);
var I: LongInt; T: Int64;
begin
  T := 0;
  for I := 0 to A.N - 1 do
  begin
    T := T + A.W[I];
    if I < B.N then T := T - B.W[I];
    A.W[I] := LongWord(T and $FFFFFFFF);
    { SarInt64 keeps the sign: -1 is what was borrowed from the next word }
    T := SarInt64(T, 32);
  end;
  while (A.N > 0) and (A.W[A.N - 1] = 0) do Dec(A.N);
end;

{ A + B }
procedure BigAdd(var A: TBig; const B: TBig);
var I: LongInt; T: QWord;
begin
  T := 0;
  I := 0;
  while (I < A.N) or (I < B.N) or (T <> 0) do
  begin
    CHECK(I < BIG_WORDS);
    if I < A.N then T := T + A.W[I];
    if I < B.N then T := T + B.W[I];
    A.W[I] := LongWord(T);
    T := T shr 32;
    Inc(I);
  end;
  if I > A.N then A.N := I;
end;

{ A div B, which must be below 10; A becomes A mod B }
function BigDigit(var A: TBig; const B: TBig): LongInt;
begin
  Result := 0;
  { it is done ten times at most, so counting is quicker than dividing }
  while BigCompare(A, B) >= 0 do
  begin
    BigSub(A, B);
    Inc(Result);
  end;
end;

{ ------------------------------------------------------ text to a double --- }

const
  INFINITY_BITS = QWord($7FF0000000000000);
  { more digits than these cannot change anything, except by being there }
  MAX_SIGNIFICANT = 772;

{ the double nearest to the Count digits, times 10^Exponent; the even one of
  two that are as near }
function DigitsToDouble(const Digits: array of Byte; Count, Exponent: LongInt): Double;
const
  Exact: array[0..22] of Double = (1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14,
    1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22);
var
  Num, Den: TBig; I, S, P, C: LongInt; Q, Bits: QWord;
begin
  { zeros at the end are only an exponent }
  while (Count > 0) and (Digits[Count - 1] = 0) do
  begin
    Dec(Count);
    Inc(Exponent);
  end;
  { too small for any double, or too large for all }
  if (Count = 0) or (Count + Exponent < -325) then Exit(0);
  if Count + Exponent > 310 then Exit(BitsToDouble(INFINITY_BITS));
  if (Count <= 15) and (Abs(Exponent) <= 22) then
  begin
    { both are exact, so there is one rounding }
    Q := 0;
    for I := 0 to Count - 1 do Q := Q * 10 + Digits[I];
    Result := Int64(Q);
    if Exponent >= 0 then Exit(Result * Exact[Exponent]) else Exit(Result / Exact[-Exponent]);
  end;
  BigSet(Num, 0);
  for I := 0 to Count - 1 do BigMulAdd(Num, 10, Digits[I]);
  BigSet(Den, 1);
  if Exponent >= 0 then BigMulPow10(Num, Exponent) else BigMulPow10(Den, -Exponent);
  { so that it is Num / Den * 2^S, and Den <= Num < 2 * Den }
  S := BigBits(Num) - BigBits(Den);
  if S >= 0 then BigShl(Den, S) else BigShl(Num, -S);
  if BigCompare(Num, Den) < 0 then
  begin
    BigShl(Num, 1);
    Dec(S);
  end;
  { so many bits fit }
  P := 53;
  { below 2^-1022 a double has fewer bits, one less for each power of two }
  if S < -1022 then P := 53 + S + 1022;
  if P < 0 then Exit(0);
  Q := 0;
  { one bit after the other, as in a long division by hand }
  for I := 1 to P do
  begin
    Q := Q shl 1;
    if BigCompare(Num, Den) >= 0 then
    begin
      BigSub(Num, Den);
      Q := Q or 1;
    end;
    BigShl(Num, 1);
  end;
  { Num / Den is now twice what is left over: compared with 1, it says whether
    that is more than a half }
  C := BigCompare(Num, Den);
  if (C > 0) or ((C = 0) and Odd(Q)) then Inc(Q);
  { a carry goes on into the exponent, which is just right }
  if S < -1022 then Bits := Q else Bits := (QWord(S + 1022) shl 52) + Q;
  if Bits > INFINITY_BITS then Bits := INFINITY_BITS;
  Result := BitsToDouble(Bits);
end;

{ ------------------------------------------------------ a double to text --- }

{ Value = F * 2^E, without its sign }
procedure Split(Value: Double; out F: QWord; out E: LongInt);
var Bits: QWord;
begin
  Bits := DoubleToBits(Value);
  F := Bits and (QWord(1) shl 52 - 1);
  { 1023 is 2^0, and F has another 52 bits behind its point }
  E := (Bits shr 52) and $7FF;
  { exponent 0 is for the smallest numbers, which have no hidden bit; all others
    have a 1 in front that is not stored }
  if E = 0 then E := 1 else F := F or (QWord(1) shl 52);
  Dec(E, 1075);
end;

{ about log10(F * 2^E), at most one too small }
function EstimateLog10(F: QWord; E: LongInt): LongInt;
var X: Double;
begin
  { 0.30103 is log10(2). BsrQWord is the place of the highest bit }
  X := (E + LongInt(BsrQWord(F))) * 0.30102999566398114 - 1e-10;
  Result := Trunc(X);
  if X > Result then Inc(Result);
end;

{ the digits of a Value above 0, as if there were a point in front of them,
  times 10^Point. For the fewest that give the same number back (Steele and
  White, Dragon4): Low and High are half the way to the numbers beside it }
procedure ShortestDigits(Value: Double; out Digits: RawByteString; out Point: LongInt);
var
  F: QWord; E, D, C: LongInt; Num, Den, Low, High, T: TBig;
  Even, Uneven, IsLow, IsHigh: Boolean;
begin
  Split(Value, F, E);
  Even := not Odd(F);
  { the number below a power of 2 is only half as far away }
  Uneven := (F = QWord(1) shl 52) and (E > -1074);
  { Value = Num / Den, and Low / Den and High / Den are the distances. All are
    doubled, so that a half is a whole number too }
  BigSet(Num, F);
  BigSet(Den, 1);
  BigSet(Low, 1);
  if E >= 0 then
  begin
    BigShl(Num, E + 1);
    BigShl(Den, 1);
    BigShl(Low, E);
  end
  else
  begin
    BigShl(Num, 1);
    BigShl(Den, 1 - E);
  end;
  High := Low;
  if Uneven then
  begin
    BigShl(Num, 1);
    BigShl(Den, 1);
    BigShl(High, 1);
  end;
  { bring Num / Den to about 1, so that dividing gives one digit after the
    other }
  Point := EstimateLog10(F, E);
  if Point >= 0 then BigMulPow10(Den, Point)
  else
  begin
    BigMulPow10(Num, -Point);
    BigMulPow10(Low, -Point);
    BigMulPow10(High, -Point);
  end;
  { now Num / Den may be below 1 or not; the highest of the numbers that round
    to Value decides }
  T := Num;
  BigAdd(T, High);
  C := BigCompare(T, Den);
  if (C > 0) or (Even and (C = 0)) then Inc(Point)
  else
  begin
    BigMulAdd(Num, 10, 0);
    BigMulAdd(Low, 10, 0);
    BigMulAdd(High, 10, 0);
  end;
  Digits := '';
  { each time one more digit, until what there is lies nearer to Value than to
    any other double }
  repeat
    D := BigDigit(Num, Den);
    C := BigCompare(Num, Low);
    IsLow := (C < 0) or (Even and (C = 0));
    T := Num;
    BigAdd(T, High);
    C := BigCompare(T, Den);
    IsHigh := (C > 0) or (Even and (C = 0));
    if IsLow or IsHigh then Break;
    Digits := Digits + AnsiChar(Ord('0') + D);
    BigMulAdd(Num, 10, 0);
    BigMulAdd(Low, 10, 0);
    BigMulAdd(High, 10, 0);
  until False;
  if IsLow and IsHigh then
  begin
    { either would do: the nearer one }
    BigShl(Num, 1);
    { is the rest more than a half? }
    C := BigCompare(Num, Den);
    IsHigh := (C > 0) or ((C = 0) and Odd(D));
  end;
  if IsHigh then Inc(D);
  { 10 cannot be: then it would have ended one digit before }
  Digits := Digits + AnsiChar(Ord('0') + D);
end;

{ '' for what is no number, as there are no symbols for it }
function IsSpecial(Value: Double): Boolean;
begin
  Result := DoubleToBits(Value) and INFINITY_BITS = INFINITY_BITS;
end;

{ also for -0, which is not < 0 }
function IsNegative(Value: Double): Boolean;
begin
  Result := DoubleToBits(Value) shr 63 <> 0;
end;

{ Digits with the point after so many of them; with an exponent below 1e-6 and
  when more than Limit would be before the point }
function PlacePoint(const Digits: RawByteString; Point, Limit: LongInt; Negative: Boolean): RawByteString;
begin
  { written as d.ddde+x: the first digit, a point, the others and the exponent }
  if (Point - 1 < -6) or (Point > Limit) then
  begin
    Result := Digits[1];
    if Length(Digits) > 1 then Result := Result + '.' + Copy(Digits, 2, MaxInt);
    Result := Result + 'e';
    if Point > 0 then Result := Result + '+';
    Result := Result + NumberToString(Point - 1);
  end
  { zeros between the point and the digits }
  else if Point <= 0 then Result := '0.' + StringOfChar(AnsiChar('0'), -Point) + Digits
  { zeros between the digits and the point }
  else if Point >= Length(Digits) then Result := Digits + StringOfChar(AnsiChar('0'), Point - Length(Digits))
  { the point is among the digits }
  else Result := Copy(Digits, 1, Point) + '.' + Copy(Digits, Point + 1, MaxInt);
  if Negative then Result := '-' + Result;
end;

function NumberToString(Value: Double): RawByteString;
var Digits: RawByteString; Point: LongInt;
begin
  if IsSpecial(Value) then Exit('');
  if Value = 0 then
  begin
    Digits := '0';
    Point := 1;
  end
  else ShortestDigits(Abs(Value), Digits, Point);
  Result := PlacePoint(Digits, Point, 12, IsNegative(Value));
end;

{ what JavaScript calls the numbers that are none }
function SpecialName(Value: Double): RawByteString;
begin
  if Value <> Value then Result := 'NaN'
  else if Value < 0 then Result := '-Infinity'
  else Result := 'Infinity';
end;

function NumberToEcmaString(Value: Double): RawByteString;
var Digits: RawByteString; Point: LongInt;
begin
  if IsSpecial(Value) then Exit(SpecialName(Value));
  { also for -0, which JavaScript writes without its sign }
  if Value = 0 then Exit('0');
  ShortestDigits(Abs(Value), Digits, Point);
  Result := PlacePoint(Digits, Point, 21, Value < 0);
end;

function NumberToPrecisionString(Value: Double; Digits: LongInt): RawByteString;
var
  F: QWord; E, I, Point: LongInt; Num, Den: TBig; Text: RawByteString;
begin
  if IsSpecial(Value) then Exit(SpecialName(Value));
  if Value = 0 then Exit('0');
  Split(Value, F, E);
  { Value = Num / Den }
  BigSet(Num, F);
  BigSet(Den, 1);
  if E >= 0 then BigShl(Num, E) else BigShl(Den, -E);
  { as in ShortestDigits, until it is from 1 to 10 }
  Point := EstimateLog10(F, E);
  if Point >= 0 then BigMulPow10(Den, Point) else BigMulPow10(Num, -Point);
  if BigCompare(Num, Den) >= 0 then Inc(Point) else BigMulAdd(Num, 10, 0);
  Text := StringOfChar(AnsiChar('0'), Digits);
  for I := 1 to Digits do
  begin
    Text[I] := AnsiChar(Ord('0') + BigDigit(Num, Den));
    if I < Digits then BigMulAdd(Num, 10, 0);
  end;
  { the rest, a half rounded up }
  BigShl(Num, 1);
  if BigCompare(Num, Den) >= 0 then
  begin
    { round up: nines become zeros, and the first digit that is none becomes one
      more }
    I := Digits;
    while (I > 0) and (Text[I] = '9') do
    begin
      Text[I] := '0';
      Dec(I);
    end;
    if I > 0 then Inc(Text[I])
    else
    begin
      { it was all nines: 9.99 has become 10.0 }
      Text[1] := '1';
      Inc(Point);
    end;
  end;
  if (Point - 1 >= -6) and (Point <= Digits) then
  begin
    { zeros at the end say nothing when there is no exponent }
    I := Digits;
    while (I > 1) and (Text[I] = '0') do Dec(I);
    SetLength(Text, I);
  end;
  Result := PlacePoint(Text, Point, Digits, Value < 0);
end;

function NumberToStringWithFixedPrecision(Value: Double; Digits: LongInt): RawByteString;
var
  F: QWord; E, I: LongInt; Num: TBig; Part: LongWord; T: QWord; Text: RawByteString;
begin
  { the original gives up from 1e60 on, too }
  if IsSpecial(Value) or (Abs(Value) >= 1e60) or (Digits < 0) or (Digits > 60) then Exit('');
  { Value * 10^Digits as a whole number, a half rounded up }
  Split(Value, F, E);
  BigSet(Num, F);
  BigMulPow10(Num, Digits);
  if E >= 0 then BigShl(Num, E)
  else
  begin
    { + 2^(-E-1), and then the lowest -E bits away }
    E := -E;
    { so small that nothing is left of it, even after rounding }
    if E - 1 > BigBits(Num) then BigSet(Num, 0)
    else
    begin
      { a 1 at bit E - 1, which is a half of what will be the last digit, is
        added }
      T := QWord(1) shl ((E - 1) and 31);
      I := (E - 1) shr 5;
      while T <> 0 do
      begin
        { the word may be beyond the end }
        while Num.N <= I do
        begin
          Num.W[Num.N] := 0;
          Inc(Num.N);
        end;
        T := T + Num.W[I];
        Num.W[I] := LongWord(T);
        T := T shr 32;
        Inc(I);
      end;
      { and now all of it moves down by E bits: whole words, and then the rest }
      Part := E shr 5;
      E := E and 31;
      for I := 0 to Num.N - 1 do
      begin
        { the word that comes here, with the lowest bits of the one above it }
        T := 0;
        if I + LongInt(Part) < Num.N then T := Num.W[I + LongInt(Part)];
        if I + LongInt(Part) + 1 < Num.N then T := T or (QWord(Num.W[I + LongInt(Part) + 1]) shl 32);
        Num.W[I] := LongWord(T shr E);
      end;
      while (Num.N > 0) and (Num.W[Num.N - 1] = 0) do Dec(Num.N);
    end;
  end;
  Text := '';
  while Num.N > 0 do
  begin
    { nine digits at a time }
    T := 0;
    { divided by 10^9, from the highest word down; what is left over in T is the
      next nine digits }
    for I := Num.N - 1 downto 0 do
    begin
      T := (T shl 32) or Num.W[I];
      Num.W[I] := LongWord(T div 1000000000);
      T := T mod 1000000000;
    end;
    while (Num.N > 0) and (Num.W[Num.N - 1] = 0) do Dec(Num.N);
    for I := 1 to 9 do
    begin
      Text := AnsiChar(Ord('0') + T mod 10) + Text;
      T := T div 10;
    end;
  end;
  { the last nine digits may begin with zeros }
  I := 1;
  while (I <= Length(Text)) and (Text[I] = '0') do Inc(I);
  Text := Copy(Text, I, MaxInt);
  { at least one digit before the point }
  if Length(Text) <= Digits then Text := StringOfChar(AnsiChar('0'), Digits + 1 - Length(Text)) + Text;
  Result := Copy(Text, 1, Length(Text) - Digits);
  if Digits > 0 then Result := Result + '.' + Copy(Text, Length(Text) - Digits + 1, Digits);
  if IsNegative(Value) then Result := '-' + Result;
end;

{ ------------------------------------------------------------ whole ones --- }

function NumberToString(Value: QWord): RawByteString;
var B: array[1..20] of AnsiChar; I: LongInt;
begin
  { from the last digit to the first }
  I := 21;
  repeat
    Dec(I);
    B[I] := AnsiChar(Ord('0') + Value mod 10);
    Value := Value div 10;
  until Value = 0;
  Result := '';
  SetLength(Result, 21 - I);
  Move(B[I], Result[1], 21 - I);
end;

function NumberToString(Value: Int64): RawByteString;
begin
  { 0 - Value is right for the smallest one, too }
  {$push}{$Q-}{$R-}
  if Value < 0 then Result := '-' + NumberToString(QWord(0 - Value))
  {$pop}
  else Result := NumberToString(QWord(Value));
end;

function NumberToString(Value: LongInt): RawByteString;
begin
  Result := NumberToString(Int64(Value));
end;

function NumberToString(Value: LongWord): RawByteString;
begin
  Result := NumberToString(QWord(Value));
end;

function NumberToString16(Value: LongInt): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToString(Value));
end;

function NumberToString16(Value: LongWord): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToString(Value));
end;

function NumberToString16(Value: Int64): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToString(Value));
end;

function NumberToString16(Value: QWord): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToString(Value));
end;

function NumberToString16(Value: Double): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToString(Value));
end;

function NumberToString16WithFixedPrecision(Value: Double; Digits: LongInt): UnicodeString;
begin
  Result := ASCIIToUTF16(NumberToStringWithFixedPrecision(Value, Digits));
end;

{$define TView := TStringView}
{$I base.strings.string_number_conversions.inc}
{$define TView := TStringView16}
{$I base.strings.string_number_conversions.inc}

{ -------------------------------------------------------- hexadecimal ----- }

procedure AppendHexEncodedByte(B: Byte; var Output: RawByteString; UpperCase: Boolean);
const
  Upper: array[0..15] of AnsiChar = '0123456789ABCDEF';
  Lower: array[0..15] of AnsiChar = '0123456789abcdef';
begin
  { the higher half of the byte is the first digit }
  if UpperCase then Output := Output + Upper[B shr 4] + Upper[B and 15]
  else Output := Output + Lower[B shr 4] + Lower[B and 15];
end;

function Encoded(const Bytes: TStringView; UpperCase: Boolean): RawByteString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to Bytes.Len - 1 do AppendHexEncodedByte(Ord(Bytes.Data[I]), Result, UpperCase);
end;

function HexEncode(const Bytes: TStringView): RawByteString;
begin
  Result := Encoded(Bytes, True);
end;

function HexEncodeLower(const Bytes: TStringView): RawByteString;
begin
  Result := Encoded(Bytes, False);
end;

function HexStringToInt(const Input: TStringView; out Output: LongInt): Boolean;
var V: QWord;
begin
  { High(LongInt), and one more below 0 }
  Result := StringToNumber(Input, 16, High(LongInt), QWord(1) shl 31, V);
  Output := LongInt(LongWord(V));
end;

function HexStringToUInt(const Input: TStringView; out Output: LongWord): Boolean;
var V: QWord;
begin
  Result := StringToNumber(Input, 16, High(LongWord), 0, V);
  Output := LongWord(V);
end;

function HexStringToInt64(const Input: TStringView; out Output: Int64): Boolean;
begin
  Result := StringToNumber(Input, 16, High(Int64), QWord(1) shl 63, QWord(Output));
end;

function HexStringToUInt64(const Input: TStringView; out Output: QWord): Boolean;
begin
  Result := StringToNumber(Input, 16, High(QWord), 0, Output);
end;

function HexToBytes(const Input: TStringView; Output: PByte; out Written: SizeInt): Boolean;
var I: SizeInt; H, L: LongInt;
begin
  Written := 0;
  { a byte has two digits, and there must be one byte at least }
  if (Input.Len <= 0) or Odd(Input.Len) then Exit(False);
  for I := 0 to Input.Len div 2 - 1 do
  begin
    H := CharToDigit(Ord(Input.Data[I * 2]), 16);
    L := CharToDigit(Ord(Input.Data[I * 2 + 1]), 16);
    if (H < 0) or (L < 0) then Exit(False);
    Output[I] := H shl 4 or L;
    Inc(Written);
  end;
  Result := True;
end;

function HexStringToString(const Input: TStringView; out Output: RawByteString): Boolean;
var Written: SizeInt;
begin
  Output := '';
  SetLength(Output, Input.Len div 2);
  Result := HexToBytes(Input, Pointer(Output), Written);
  { only what was right }
  SetLength(Output, Written);
end;

function HexStringToSpan(const Input: TStringView; Output: PByte; Size: SizeInt): Boolean;
var Written: SizeInt;
begin
  Result := (Input.Len div 2 = Size) and HexToBytes(Input, Output, Written);
end;

end.
