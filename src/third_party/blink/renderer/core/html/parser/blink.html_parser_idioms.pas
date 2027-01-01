{ blink.html_parser_idioms - reads numbers as HTML does it in attributes. After
  Chromium 150's
  third_party/blink/renderer/core/html/parser/html_parser_idioms.* and
  core/html/html_dimension.*. Copyright (C) 2010 Apple Inc. All rights
  reserved. Copyright (C) 2014-2025 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt.

  What is different here:
  - Only what attributes of the style and of controls need. }
unit blink.html_parser_idioms;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

type
  THTMLDimensionType = (kRelative, kPercentage, kAbsolute);

  { as in width="50%" }
  THTMLDimension = record
    Value: Double;
    Kind: THTMLDimensionType;
  end;

{ These take spaces before the number, and anything after it. False if there is none, or if it is too large }
function ParseHTMLInteger(const Text: UnicodeString; out Value: LongInt): Boolean;
function ParseHTMLNonNegativeInteger(const Text: UnicodeString; out Value: LongWord): Boolean;
{ the number that it begins with, or Fallback }
function ParseHTMLFloatingPointNumber(const Text: UnicodeString; const Fallback: Double): Double;
function ParseDimensionValue(const Text: UnicodeString; out Dimension: THTMLDimension): Boolean;

implementation

uses Math, blink.string_functions;

{ Reads a number after the rules of HTML: spaces before it and anything after it do not matter. }
function ReadInteger(const Text: UnicodeString; Lowest, Highest: Int64; out Value: Int64): Boolean;
var
  I, First: SizeInt;
  IsNegative: Boolean;
begin
  Value := 0;
  I := 1;
  while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
  IsNegative := (I <= Length(Text)) and (Text[I] = '-');
  if (I <= Length(Text)) and ((Text[I] = '-') or (Text[I] = '+')) then Inc(I);
  First := I;
  while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do
  begin
    Value := Value * 10 + Ord(Text[I]) - Ord('0');
    if Value > High(LongWord) then Exit(False);
    Inc(I);
  end;
  if IsNegative then Value := -Value;
  Result := (I > First) and (Value >= Lowest) and (Value <= Highest);
end;

function ParseHTMLInteger(const Text: UnicodeString; out Value: LongInt): Boolean;
var Found: Int64;
begin
  Value := 0;
  Result := ReadInteger(Text, Low(LongInt), High(LongInt), Found);
  if Result then Value := Found;
end;

function ParseHTMLNonNegativeInteger(const Text: UnicodeString; out Value: LongWord): Boolean;
var Found: Int64;
begin
  Value := 0;
  Result := ReadInteger(Text, 0, High(LongWord), Found);
  if Result then Value := Found;
end;

{ The same for one with a fraction and an exponent. Fallback is for when there is none. }
function ParseHTMLFloatingPointNumber(const Text: UnicodeString; const Fallback: Double): Double;
var
  I, First, Digits: SizeInt;
  Code: LongInt;

  procedure SkipDigits;
  begin
    while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do
    begin
      Inc(I);
      Inc(Digits);
    end;
  end;

var AtExponent: SizeInt;
begin
  Result := Fallback;
  I := 1;
  while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
  First := I;
  if (I <= Length(Text)) and ((Text[I] = '+') or (Text[I] = '-')) then Inc(I);
  Digits := 0;
  SkipDigits;
  if (I <= Length(Text)) and (Text[I] = '.') then
  begin
    Inc(I);
    SkipDigits;
  end;
  if Digits = 0 then Exit;
  if (I <= Length(Text)) and ((Text[I] = 'e') or (Text[I] = 'E')) then
  begin
    AtExponent := I;
    Inc(I);
    if (I <= Length(Text)) and ((Text[I] = '+') or (Text[I] = '-')) then Inc(I);
    Digits := 0;
    SkipDigits;
    if Digits = 0 then I := AtExponent;
  end;
  Val(RawByteString(Copy(Text, First, I - First)), Result, Code);
  if (Code <> 0) or IsInfinite(Result) or IsNan(Result) then Result := Fallback;
end;

{ Of width="50", "50%" or "50*". False if it does not begin with a digit. }
function ParseDimensionValue(const Text: UnicodeString; out Dimension: THTMLDimension): Boolean;
var
  I, First: SizeInt;
  Code: LongInt;
begin
  Dimension := Default(THTMLDimension);
  I := 1;
  while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
  First := I;
  while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do Inc(I);
  if I = First then Exit(False);
  if (I <= Length(Text)) and (Text[I] = '.') then
  begin
    Inc(I);
    while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do Inc(I);
  end;
  Val(RawByteString(Copy(Text, First, I - First)), Dimension.Value, Code);
  { a point at the end is no error here }
  if Code <> 0 then Val(RawByteString(Copy(Text, First, I - First - 1)), Dimension.Value, Code);
  if Code <> 0 then Exit(False);
  Dimension.Kind := THTMLDimensionType.kAbsolute;
  if I <= Length(Text) then
    if Text[I] = '%' then Dimension.Kind := THTMLDimensionType.kPercentage
    else if Text[I] = '*' then Dimension.Kind := THTMLDimensionType.kRelative;
  Result := True;
end;

end.
