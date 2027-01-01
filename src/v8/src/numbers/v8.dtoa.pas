{ v8.dtoa - all digits of a number, and what toFixed, toExponential and toPrecision make of them. After Chromium 150's
  v8/src/numbers/conversions.cc, v8/src/base/numbers/bignum-dtoa.cc and fixed-dtoa.cc. Copyright 2011 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: there is one way for all of it, which works with all the digits that the number has. }
unit v8.dtoa;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { a Double has at most 767 digits }
  kMaxDecimalDigits = 1100;

type
  { 0.d1d2d3... * 10 ** Point. There are no zeros at either end, and 0 has no digits }
  TDecimal = record
    Count, Point: LongInt;
    { 0 to 9 }
    Digits: array[0..kMaxDecimalDigits - 1] of Byte;
  end;

{ of a number that is not below 0, and is finite }
procedure ExactDecimal(Value: Double; out D: TDecimal);
{ as few digits as it takes to get the number back }
procedure ShortestDecimal(Value: Double; out D: TDecimal);
{ leaves so many digits. What lies in the middle goes up }
procedure RoundDecimal(var D: TDecimal; Count: LongInt);

{ of finite numbers. Strings }
function DoubleToFixed(Value: Double; FractionDigits: LongInt): TTagged;
{ -1 for as many as it takes }
function DoubleToExponential(Value: Double; FractionDigits: LongInt): TTagged;
function DoubleToPrecision(Value: Double; Precision: LongInt): TTagged;

implementation

uses
  v8.string_, base.strings.string_number_conversions;

const
  { nine digits fit into 32 bits, and a product of two of them into 64 }
  kBase = 1000000000;

{ no zeros at the end, and 0 always looks the same }
procedure Trim(var D: TDecimal);
begin
  while (D.Count > 0) and (D.Digits[D.Count - 1] = 0) do
    Dec(D.Count);
  if D.Count = 0 then
    D.Point := 0;
end;

{ the number is a whole one times a power of 2, which has an exact decimal value }
procedure ExactDecimal(Value: Double; out D: TDecimal);
var
  Bits, Carry: QWord;
  Exponent, Length, I, J, Skip: LongInt;
  { nine digits in each, the lowest first }
  Parts: array[0..127] of LongWord;
  Text: array[0..8] of Byte;
  Factor, Part: LongWord;
begin
  D.Count := 0;
  D.Point := 0;
  if Value = 0 then
    Exit;
  Bits := PQWord(@Value)^;
  Exponent := LongInt(Bits shr 52 and $7FF);
  Bits := Bits and $FFFFFFFFFFFFF;
  { those very near to 0 have no hidden bit }
  if Exponent = 0 then
    Exponent := 1
  else
    Bits := Bits or QWord($10000000000000);
  Dec(Exponent, 1075);
  { the smallest whole number makes the least work }
  while not Odd(Bits) do
  begin
    Bits := Bits shr 1;
    Inc(Exponent);
  end;
  { cut into parts of nine digits }
  Length := 0;
  while Bits <> 0 do
  begin
    Parts[Length] := Bits mod kBase;
    Bits := Bits div kBase;
    Inc(Length);
  end;
  { with an exponent below 0 it is Bits * 5 ** n / 10 ** n }
  I := Abs(Exponent);
  while I > 0 do
  begin
    { as many at once as fit into 32 bits }
    if Exponent > 0 then
    begin
      J := 29;
      { 30 bits are more than nine digits, but the product still fits into 64 }
      if J > I then
        J := I;
      Factor := LongWord(1) shl J;
    end
    else
    begin
      J := 0;
      Factor := 1;
      { 5 to the 13th is the largest one that fits }
      while (J < I) and (J < 13) do
      begin
        Factor := Factor * 5;
        Inc(J);
      end;
    end;
    Dec(I, J);
    { multiplies all parts by it }
    Carry := 0;
    for J := 0 to Length - 1 do
    begin
      Carry := Carry + QWord(Parts[J]) * Factor;
      Parts[J] := Carry mod kBase;
      Carry := Carry div kBase;
    end;
    while Carry <> 0 do
    begin
      Parts[Length] := Carry mod kBase;
      Carry := Carry div kBase;
      Inc(Length);
    end;
  end;
  { from the highest part down to single digits }
  for I := Length - 1 downto 0 do
  begin
    Part := Parts[I];
    for J := 8 downto 0 do
    begin
      Text[J] := Part mod 10;
      Part := Part div 10;
    end;
    Skip := 0;
    { no zeros at the beginning of the number }
    if I = Length - 1 then
      while Text[Skip] = 0 do
        Inc(Skip);
    for J := Skip to 8 do
    begin
      D.Digits[D.Count] := Text[J];
      Inc(D.Count);
    end;
  end;
  { the point comes behind all digits }
  D.Point := D.Count;
  { and moves to the left, as each step was a multiplication by 10 }
  if Exponent < 0 then
    Inc(D.Point, Exponent);
  Trim(D);
end;

{ base finds the shortest text. This takes it apart again }
procedure ShortestDecimal(Value: Double; out D: TDecimal);
var
  S: RawByteString;
  I, E: LongInt;
  C: AnsiChar;
  WasPoint: Boolean;
begin
  D.Count := 0;
  D.Point := 0;
  if Value = 0 then
    Exit;
  { it may be 123.45, 0.00012 or 1.2e+30 }
  S := NumberToEcmaString(Value);
  WasPoint := False;
  I := 1;
  while I <= Length(S) do
  begin
    C := S[I];
    Inc(I);
    case C of
      '0'..'9':
        begin
          { zeros at the front are no digits }
          if (C <> '0') or (D.Count > 0) then
          begin
            D.Digits[D.Count] := Ord(C) - Ord('0');
            Inc(D.Count);
            if not WasPoint then
              Inc(D.Point);
          end
          { but behind the point they move it }
          else if WasPoint then
            Dec(D.Point);
        end;
      '.':
        WasPoint := True;
      'e':
        begin
          { the exponent moves it once more }
          Val(Copy(S, I, 10), E);
          Inc(D.Point, E);
          Break;
        end;
    end;
  end;
  Trim(D);
end;

{ the digits are exact, so this rounds only once }
procedure RoundDecimal(var D: TDecimal; Count: LongInt);
var
  I: LongInt;
  IsUp: Boolean;
begin
  if Count >= D.Count then
    Exit;
  { even the first digit is far behind the last place }
  if Count < 0 then
  begin
    D.Count := 0;
    D.Point := 0;
    Exit;
  end;
  { a half goes up, as the standard says for toFixed }
  IsUp := D.Digits[Count] >= 5;
  D.Count := Count;
  if IsUp then
  begin
    I := Count - 1;
    { 9 becomes 0, and carries on }
    while (I >= 0) and (D.Digits[I] = 9) do
      Dec(I);
    D.Count := I + 1;
    if I >= 0 then
      Inc(D.Digits[I])
    { all were 9: 999 becomes 1000 }
    else
    begin
      D.Digits[0] := 1;
      D.Count := 1;
      Inc(D.Point);
    end;
  end
  else
    Trim(D);
end;

{ places that the number does not have are 0 }
procedure AddDigits(var B: TStringBuilder; const D: TDecimal; First, Count: LongInt);
var
  I: LongInt;
begin
  for I := First to First + Count - 1 do
    if (I >= 0) and (I < D.Count) then
      B.AddChar(Ord('0') + D.Digits[I])
    else
      B.AddChar(Ord('0'));
end;

{ for toFixed: so many digits behind the point }
function DoubleToFixed(Value: Double; FractionDigits: LongInt): TTagged;
var
  D: TDecimal;
  B: TStringBuilder;
begin
  B.Init;
  { -0 gets no sign, but -0.0000001 does, as in V8 }
  if Value < 0 then
    B.AddChar(Ord('-'));
  ExactDecimal(Abs(Value), D);
  { counted from the first digit of the number }
  RoundDecimal(D, D.Point + FractionDigits);
  { what is before the point }
  if D.Point > 0 then
    AddDigits(B, D, 0, D.Point)
  else
    B.AddChar(Ord('0'));
  if FractionDigits > 0 then
  begin
    B.AddChar(Ord('.'));
    AddDigits(B, D, D.Point, FractionDigits);
  end;
  Result := B.Finish;
end;

{ as in 1.23e+4. Count is all digits }
procedure AddExponential(var B: TStringBuilder; const D: TDecimal; Count: LongInt);
var
  E: LongInt;
begin
  AddDigits(B, D, 0, 1);
  if Count > 1 then
  begin
    B.AddChar(Ord('.'));
    AddDigits(B, D, 1, Count - 1);
  end;
  { one digit is before the point, so it is one less }
  E := 0;
  if D.Count > 0 then
    E := D.Point - 1;
  B.AddChar(Ord('e'));
  if E < 0 then
    B.AddChar(Ord('-'))
  else
    B.AddChar(Ord('+'));
  { without zeros in front }
  E := Abs(E);
  if E >= 100 then
    B.AddChar(Ord('0') + E div 100);
  if E >= 10 then
    B.AddChar(Ord('0') + E div 10 mod 10);
  B.AddChar(Ord('0') + E mod 10);
end;

{ for toExponential }
function DoubleToExponential(Value: Double; FractionDigits: LongInt): TTagged;
var
  D: TDecimal;
  B: TStringBuilder;
begin
  B.Init;
  if Value < 0 then
    B.AddChar(Ord('-'));
  { as many as are needed }
  if FractionDigits < 0 then
  begin
    ShortestDecimal(Abs(Value), D);
    FractionDigits := D.Count - 1;
  end
  else
  begin
    ExactDecimal(Abs(Value), D);
    RoundDecimal(D, FractionDigits + 1);
  end;
  AddExponential(B, D, FractionDigits + 1);
  Result := B.Finish;
end;

{ for toPrecision: so many digits in all }
function DoubleToPrecision(Value: Double; Precision: LongInt): TTagged;
var
  D: TDecimal;
  B: TStringBuilder;
begin
  B.Init;
  if Value < 0 then
    B.AddChar(Ord('-'));
  ExactDecimal(Abs(Value), D);
  RoundDecimal(D, Precision);
  { 0 has one place before the point }
  if D.Count = 0 then
    D.Point := 1;
  { very small and very large ones are written with an exponent. The standard has these limits }
  if (D.Point < -5) or (D.Point > Precision) then
    AddExponential(B, D, Precision)
  { below 1: zeros and then the digits }
  else if D.Point <= 0 then
  begin
    B.AddAscii('0.');
    AddDigits(B, D, D.Point, Precision - D.Point);
  end
  else
  begin
    { the point is somewhere between them }
    AddDigits(B, D, 0, D.Point);
    if D.Point < Precision then
    begin
      B.AddChar(Ord('.'));
      AddDigits(B, D, D.Point, Precision - D.Point);
    end;
  end;
  Result := B.Finish;
end;

end.
