{ v8.conversions - numbers as they are written in a script. After Chromium 150's v8/src/numbers/conversions.*.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: decimal numbers are read by base's function, which is exact. }
unit v8.conversions;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

{ whole numbers with 1, 3 or 4 bits in a digit. There is at least one, and nothing else }
function PowerOfTwoStringToDouble(Text: PWideChar; Length, BitsPerDigit: LongInt): Double;
{ only digits, with a point or an exponent }
function DecimalStringToDouble(Text: PWideChar; Length: LongInt): Double;
{ the lowest 32 bits of what is left without the fraction. 0 for infinity and no number }
function DoubleToInt32(Value: Double): LongInt;
{ a whole number in base 16, 8 or 2, beginning with 0x, 0o or 0b, in base 10. Others stay as they are }
function BigIntLiteralToDecimal(const Literal: UnicodeString): UnicodeString;

implementation

uses
  Math, base.strings.string_view, base.strings.string_number_conversions, v8.char_predicates;

{ there are at most 53 bits in a Double, so what is behind them only matters for rounding }
function PowerOfTwoStringToDouble(Text: PWideChar; Length, BitsPerDigit: LongInt): Double;
var
  Number: QWord;
  Exponent, I: LongInt;
  HasTail, IsAbove: Boolean;
begin
  Number := 0;
  Exponent := 0;
  HasTail := False;
  for I := 0 to Length - 1 do
    if Number shr 58 = 0 then
      Number := Number shl BitsPerDigit + HexValue(Ord(Text[I]))
    else
    begin
      { it has more bits already than a Double }
      Inc(Exponent, BitsPerDigit);
      HasTail := HasTail or (Text[I] <> '0');
    end;
  { to the nearest, and to the even one of two that are as near }
  IsAbove := False;
  { more than one bit too many }
  while Number shr 54 <> 0 do
  begin
    { all that was cut off before is only remembered as not 0 }
    HasTail := HasTail or IsAbove;
    IsAbove := Number and 1 <> 0;
    Number := Number shr 1;
    Inc(Exponent);
  end;
  { the last bit, whose value is a half }
  if Number shr 53 <> 0 then
  begin
    HasTail := HasTail or IsAbove;
    IsAbove := Number and 1 <> 0;
    Number := Number shr 1;
    Inc(Exponent);
  end;
  { above a half, or exactly a half and the number is odd }
  if IsAbove and (HasTail or (Number and 1 <> 0)) then
    Inc(Number);
  Result := Number;
  { the zeros that were cut off are multiplied back }
  if (Number <> 0) and (Exponent > 0) then
    { far above what a Double can have }
    if Exponent > 1100 then
      Result := Infinity
    else
      while Exponent > 0 do
      begin
        { a shift of an Int64 has at most 62 bits }
        I := Min(Exponent, 60);
        Result := Result * Double(Int64(1) shl I);
        Dec(Exponent, I);
      end;
end;

function DecimalStringToDouble(Text: PWideChar; Length: LongInt): Double;
var
  Digits: RawByteString;
  I: LongInt;
begin
  SetLength(Digits, Length);
  for I := 0 to Length - 1 do
    { only ASCII gets here }
    Digits[I + 1] := AnsiChar(Ord(Text[I]));
  { what is too large or too small gives infinity or 0, and False }
  StringToDouble(SV(Digits), Result);
end;

{ as in x | 0: cut off, and then modulo 2 to the 32nd }
function DoubleToInt32(Value: Double): LongInt;
var
  Bits, Significand: QWord;
  Exponent: LongInt;
begin
  Bits := PQWord(@Value)^;
  { the bits, with the one that is not written }
  Significand := Bits and QWord($FFFFFFFFFFFFF) or QWord($10000000000000);
  Exponent := LongInt(Bits shr 52 and $7FF) - 1075;
  { nothing is left in the lowest 32 bits }
  if (Exponent <= -53) or (Exponent >= 32) then
    Exit(0);
  { the fraction goes away }
  if Exponent < 0 then
    Significand := Significand shr -Exponent
  else
    Significand := Significand shl Exponent;
  { the two's complement }
  if Bits shr 63 <> 0 then
    Significand := not Significand + 1;
  Result := LongInt(LongWord(Significand and $FFFFFFFF));
end;

{ for the names of properties, as in an object with 0x10n as key }
function BigIntLiteralToDecimal(const Literal: UnicodeString): UnicodeString;
var
  { nine digits in each, the lowest first }
  Parts: array of LongWord;
  BitsPerDigit, I, J: LongInt;
  Carry: QWord;
  Digits: UnicodeString;
begin
  { as nearly always }
  if (Length(Literal) < 3) or (Literal[1] <> '0') then
    Exit(Literal);
  case Literal[2] of
    'x', 'X': BitsPerDigit := 4;
    'o', 'O': BitsPerDigit := 3;
    'b', 'B': BitsPerDigit := 1;
  else
    Exit(Literal);
  end;
  SetLength(Parts, 1);
  Parts[0] := 0;
  { each digit multiplies all by the base, and adds itself }
  for I := 3 to Length(Literal) do
  begin
    Carry := HexValue(Ord(Literal[I]));
    for J := 0 to High(Parts) do
    begin
      Carry := Carry + QWord(Parts[J]) shl BitsPerDigit;
      Parts[J] := Carry mod 1000000000;
      Carry := Carry div 1000000000;
    end;
    { one more part is needed }
    if Carry <> 0 then
    begin
      SetLength(Parts, Length(Parts) + 1);
      Parts[High(Parts)] := Carry;
    end;
  end;
  Result := NumberToString16(Parts[High(Parts)]);
  { all but the first need their zeros }
  for J := High(Parts) - 1 downto 0 do
  begin
    Digits := NumberToString16(Parts[J]);
    Result := Result + StringOfChar(WideChar('0'), 9 - Length(Digits)) + Digits;
  end;
end;

end.
