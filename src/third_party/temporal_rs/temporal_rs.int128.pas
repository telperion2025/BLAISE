{ temporal_rs.int128 - whole numbers of 128 bits, which Rust has and Pascal does not: nanoseconds since 1970 need 74 of
  them. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  Sums and products wrap around, as nothing here comes near the limits. }
unit temporal_rs.int128;

{$mode delphi}{$H+}{$scopedenums on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { Hi * 2^64 + Lo }
  TInt128 = record
    Lo: QWord;
    Hi: Int64;
    class operator Implicit(A: Int64): TInt128;
    class operator Add(const A, B: TInt128): TInt128;
    class operator Subtract(const A, B: TInt128): TInt128;
    class operator Negative(const A: TInt128): TInt128;
    class operator Multiply(const A, B: TInt128): TInt128;
    { towards zero }
    class operator IntDivide(const A, B: TInt128): TInt128;
    { has the sign of A }
    class operator Modulus(const A, B: TInt128): TInt128;
    class operator Equal(const A, B: TInt128): Boolean;
    class operator NotEqual(const A, B: TInt128): Boolean;
    class operator LessThan(const A, B: TInt128): Boolean;
    class operator LessThanOrEqual(const A, B: TInt128): Boolean;
    class operator GreaterThan(const A, B: TInt128): Boolean;
    class operator GreaterThanOrEqual(const A, B: TInt128): Boolean;
    function Sign: LongInt;
    function Abs: TInt128;
    { with a remainder from 0 to B - 1 }
    function DivEuclid(const B: TInt128): TInt128;
    function RemEuclid(const B: TInt128): TInt128;
    function FitsInt64: Boolean;
    { the lower half }
    function ToInt64: Int64;
    { the nearest one }
    function ToDouble: Double;
    { towards zero, and at most the largest there is }
    class function FromDouble(X: Double): TInt128; static;
  end;

const
  kMaxInt128: TInt128 = (Lo: High(QWord); Hi: High(Int64));
  kMinInt128: TInt128 = (Lo: 0; Hi: Low(Int64));

function CompareInt128(const A, B: TInt128): LongInt;

implementation

class operator TInt128.Implicit(A: Int64): TInt128;
begin
  Result.Lo := QWord(A);
  { the upper half is all ones if it is less than 0 }
  Result.Hi := SarInt64(A, 63);
end;

class operator TInt128.Add(const A, B: TInt128): TInt128;
var
  Lo: QWord;
begin
  Lo := A.Lo + B.Lo;
  { one more if the lower half went over }
  Result.Hi := A.Hi + B.Hi + Ord(Lo < A.Lo);
  Result.Lo := Lo;
end;

class operator TInt128.Subtract(const A, B: TInt128): TInt128;
var
  Lo: QWord;
begin
  Lo := A.Lo - B.Lo;
  { one less if the lower half has to borrow }
  Result.Hi := A.Hi - B.Hi - Ord(A.Lo < B.Lo);
  Result.Lo := Lo;
end;

class operator TInt128.Negative(const A: TInt128): TInt128;
var
  Lo: QWord;
begin
  { all bits the other way round, and one more }
  Lo := not A.Lo + 1;
  Result.Hi := not A.Hi + Ord(Lo = 0);
  Result.Lo := Lo;
end;

procedure MultiplyWords(A, B: QWord; out Lo, Hi: QWord);
var
  A0, A1, B0, B1, Low_, Mid1, Mid2: QWord;
begin
  { in halves of 32 bits, whose products fit into 64 }
  A0 := LongWord(A);
  A1 := A shr 32;
  B0 := LongWord(B);
  B1 := B shr 32;
  Low_ := A0 * B0;
  { what goes over from one part is added to the next }
  Mid1 := A1 * B0 + Low_ shr 32;
  Mid2 := A0 * B1 + LongWord(Mid1);
  Hi := A1 * B1 + Mid1 shr 32 + Mid2 shr 32;
  Lo := Mid2 shl 32 or LongWord(Low_);
end;

class operator TInt128.Multiply(const A, B: TInt128): TInt128;
var
  Lo, Hi: QWord;
begin
  MultiplyWords(A.Lo, B.Lo, Lo, Hi);
  { of the products with an upper half only the lower 64 bits count }
  Result.Hi := Int64(Hi + A.Lo * QWord(B.Hi) + QWord(A.Hi) * B.Lo);
  Result.Lo := Lo;
end;

{ Hi * 2^64 + Lo by D. Hi is less than D }
function DivideWords(Hi, Lo, D: QWord; out Remainder: QWord): QWord;
var
  I: LongInt;
  Top: QWord;
begin
  { all of it fits into 64 bits }
  if Hi = 0 then
  begin
    Remainder := Lo mod D;
    Exit(Lo div D);
  end;
  { two steps, each with 32 bits of the lower half }
  if D <= High(LongWord) then
  begin
    Top := Hi shl 32 or Lo shr 32;
    Result := Top div D;
    Top := (Top - Result * D) shl 32 or LongWord(Lo);
    Remainder := Top mod D;
    Exit(Result shl 32 + Top div D);
  end;
  { one bit at a time, as with pen and paper }
  for I := 1 to 64 do
  begin
    { the bit that is shifted out still counts }
    Top := Hi shr 63;
    Hi := Hi shl 1 or Lo shr 63;
    Lo := Lo shl 1;
    if (Top <> 0) or (Hi >= D) then
    begin
      Hi := Hi - D;
      Lo := Lo or 1;
    end;
  end;
  Remainder := Hi;
  Result := Lo;
end;

function ShiftLeft(const A: TInt128; Count: LongInt): TInt128;
begin
  if Count = 0 then
    Exit(A);
  Result.Hi := A.Hi shl Count or Int64(A.Lo shr (64 - Count));
  Result.Lo := A.Lo shl Count;
end;

{ neither is less than 0 }
procedure DivideUnsigned(const A, B: TInt128; out Quotient, Remainder: TInt128);
var
  I: LongInt;
  Shifted: TInt128;
begin
  Quotient := 0;
  { the divisor fits into 64 bits: the upper half first, and then what is left with the lower }
  if B.Hi = 0 then
  begin
    Quotient.Hi := Int64(QWord(A.Hi) div B.Lo);
    Remainder.Hi := 0;
    Quotient.Lo := DivideWords(QWord(A.Hi) mod B.Lo, A.Lo, B.Lo, Remainder.Lo);
    Exit;
  end;
  Remainder := A;
  { The quotient has less than 64 bits: B * 2^I is taken away where it can be. }
  for I := BsrQWord(QWord(A.Hi) or 1) - BsrQWord(QWord(B.Hi)) downto 0 do
  begin
    Shifted := ShiftLeft(B, I);
    if Shifted <= Remainder then
    begin
      Remainder := Remainder - Shifted;
      Quotient.Lo := Quotient.Lo or QWord(1) shl I;
    end;
  end;
end;

class operator TInt128.IntDivide(const A, B: TInt128): TInt128;
var
  Quotient, Remainder: TInt128;
begin
  { without signs, which are put back in the end }
  DivideUnsigned(A.Abs, B.Abs, Quotient, Remainder);
  if (A.Hi xor B.Hi) < 0 then
    Result := -Quotient
  else
    Result := Quotient;
end;

class operator TInt128.Modulus(const A, B: TInt128): TInt128;
var
  Quotient, Remainder: TInt128;
begin
  DivideUnsigned(A.Abs, B.Abs, Quotient, Remainder);
  { what is left has the sign of the dividend }
  if A.Hi < 0 then
    Result := -Remainder
  else
    Result := Remainder;
end;

class operator TInt128.Equal(const A, B: TInt128): Boolean;
begin
  Result := (A.Lo = B.Lo) and (A.Hi = B.Hi);
end;

class operator TInt128.NotEqual(const A, B: TInt128): Boolean;
begin
  Result := (A.Lo <> B.Lo) or (A.Hi <> B.Hi);
end;

class operator TInt128.LessThan(const A, B: TInt128): Boolean;
begin
  Result := (A.Hi < B.Hi) or (A.Hi = B.Hi) and (A.Lo < B.Lo);
end;

class operator TInt128.LessThanOrEqual(const A, B: TInt128): Boolean;
begin
  Result := not (B < A);
end;

class operator TInt128.GreaterThan(const A, B: TInt128): Boolean;
begin
  Result := B < A;
end;

class operator TInt128.GreaterThanOrEqual(const A, B: TInt128): Boolean;
begin
  Result := not (A < B);
end;

function CompareInt128(const A, B: TInt128): LongInt;
begin
  { -1, 0 or 1 }
  Result := Ord(B < A) - Ord(A < B);
end;

function TInt128.Sign: LongInt;
begin
  if Hi < 0 then
    Exit(-1);
  Result := Ord((Hi <> 0) or (Lo <> 0));
end;

function TInt128.Abs: TInt128;
begin
  if Hi < 0 then
    Result := -Self
  else
    Result := Self;
end;

function TInt128.RemEuclid(const B: TInt128): TInt128;
begin
  Result := Self mod B;
  { a remainder is never less than 0 }
  if Result.Hi < 0 then
    Result := Result + B.Abs;
end;

function TInt128.DivEuclid(const B: TInt128): TInt128;
begin
  Result := Self div B;
  { it was rounded towards 0, and has to be one less or more }
  if (Self - Result * B).Hi < 0 then
    Result := Result - B.Sign;
end;

function TInt128.FitsInt64: Boolean;
begin
  { the upper half says nothing but the sign }
  Result := Hi = SarInt64(Int64(Lo), 63);
end;

function TInt128.ToInt64: Int64;
begin
  Result := Int64(Lo);
end;

function TInt128.ToDouble: Double;
var
  M: TInt128;
  Shift: LongInt;
  Lost: QWord;
  Power: QWord;
begin
  if FitsInt64 then
    { the processor can do it }
    Exit(Double(Int64(Lo)));
  { the sign is put back in the end }
  M := Abs;
  { the top 62 bits, the last of which says whether any below them is set: the conversion then rounds once }
  if M.Hi = 0 then
    Shift := 2
  else
    Shift := 66 - (63 - BsrQWord(QWord(M.Hi)));
  { how many bits are lost, and whether one of them is set }
  if Shift < 64 then
  begin
    Lost := M.Lo and (QWord(1) shl Shift - 1);
    M.Lo := M.Lo shr Shift or QWord(M.Hi) shl (64 - Shift);
  end
  else
  begin
    Lost := M.Lo or QWord(M.Hi) and (QWord(1) shl (Shift - 64) - 1);
    M.Lo := QWord(M.Hi) shr (Shift - 64);
  end;
  { 2^Shift, put together from its bits }
  Power := QWord(1023 + Shift) shl 52;
  Result := Double(Int64(M.Lo or Ord(Lost <> 0))) * PDouble(@Power)^;
  if Hi < 0 then
    Result := -Result;
end;

class function TInt128.FromDouble(X: Double): TInt128;
var
  Bits, Mantissa: QWord;
  Exponent: LongInt;
begin
  { its sign, its exponent and its digits }
  Bits := PQWord(@X)^;
  Exponent := LongInt(Bits shr 52 and $7FF) - 1075;
  Mantissa := Bits and (QWord(1) shl 52 - 1) or QWord(1) shl 52;
  Result := 0;
  { it is not a number, which becomes 0 }
  if (Exponent = 1024 - 52) and (Mantissa <> QWord(1) shl 52) then
    Exit;
  { too large: the largest or the smallest there is }
  if Exponent >= 127 - 52 then
  begin
    if Int64(Bits) < 0 then
      Exit(kMinInt128);
    Exit(kMaxInt128);
  end;
  { less than 1 }
  if Exponent <= -53 then
    Exit;
  { the bits after the point are lost }
  if Exponent <= 0 then
    Result.Lo := Mantissa shr (-Exponent)
  else if Exponent >= 64 then
    Result.Hi := Int64(Mantissa shl (Exponent - 64))
  else
  begin
    Result.Lo := Mantissa shl Exponent;
    Result.Hi := Int64(Mantissa shr (64 - Exponent));
  end;
  { the sign comes last }
  if Int64(Bits) < 0 then
    Result := -Result;
end;

end.
