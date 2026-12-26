{ v8.conversions - numbers as they are written in a script. After Chromium 150's v8/src/numbers/conversions.*.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt.

  What is different here: decimal numbers are read by base's function, which is exact. }
unit v8.conversions;

{$mode delphi}{$H+}{$pointermath on}

interface

{ whole numbers with 1, 3 or 4 bits in a digit. There is at least one, and nothing else }
function PowerOfTwoStringToDouble(Text: PWideChar; Length, BitsPerDigit: LongInt): Double;
{ only digits, with a point or an exponent }
function DecimalStringToDouble(Text: PWideChar; Length: LongInt): Double;

implementation

uses
  Math, base.strings.string_view, base.strings.string_number_conversions, v8.char_predicates;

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
  while Number shr 54 <> 0 do
  begin
    HasTail := HasTail or IsAbove;
    IsAbove := Number and 1 <> 0;
    Number := Number shr 1;
    Inc(Exponent);
  end;
  if Number shr 53 <> 0 then
  begin
    HasTail := HasTail or IsAbove;
    IsAbove := Number and 1 <> 0;
    Number := Number shr 1;
    Inc(Exponent);
  end;
  if IsAbove and (HasTail or (Number and 1 <> 0)) then
    Inc(Number);
  Result := Number;
  if (Number <> 0) and (Exponent > 0) then
    if Exponent > 1100 then
      Result := Infinity
    else
      while Exponent > 0 do
      begin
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
    Digits[I + 1] := AnsiChar(Ord(Text[I]));
  { what is too large or too small gives infinity or 0, and False }
  StringToDouble(SV(Digits), Result);
end;

end.
