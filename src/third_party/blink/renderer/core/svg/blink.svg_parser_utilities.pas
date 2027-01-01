{ blink.svg_parser_utilities - the numbers in the attributes of SVG. After Chromium 150's
  third_party/blink/renderer/core/svg/svg_parser_utilities.*. Copyright (C) 2002, 2003 The Karbon Developers, 2006
  Alexander Kellett, Rob Buis, 2007-2013 Apple Inc. All rights reserved. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.svg_parser_utilities;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}{$pointermath on}

interface

type
  TSVGWhitespaceMode = (kDisallow, kAllowLeading, kAllowTrailing, kAllowLeadingAndTrailing);

  { a text and where one is in it. The text has to stay for as long as this }
  TSVGCursor = record
    Current, Stop: PWideChar;
    procedure Init(const Text: UnicodeString);
    function AtEnd: Boolean; inline;
    { these say whether there is anything after it }
    function SkipSpaces: Boolean;
    function SkipSpacesOrDelimiter(Delimiter: WideChar = ','): Boolean;
    { moves on only if it is Token that comes }
    function SkipToken(const Token: UnicodeString): Boolean;
    { moves on only if there is one }
    function ParseNumber(out Number: Single; Mode: TSVGWhitespaceMode = TSVGWhitespaceMode.kAllowLeadingAndTrailing):
      Boolean;
  end;

{ one or two numbers. If there is one, Y is the same }
function ParseNumberOptionalNumber(const Text: UnicodeString; out X, Y: Single): Boolean;

{ #9, #10, #12, #13 and the space }
function IsSVGSpace(C: WideChar): Boolean; inline;

implementation

uses Math;

function IsSVGSpace(C: WideChar): Boolean; inline;
begin
  case C of
    #32, #9, #10, #12, #13: Result := True;
    else Result := False;
  end;
end;

function IsDigit(C: WideChar): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

{ TSVGCursor }

{ The cursor points into Text, which must stay as long as the cursor is used. }
procedure TSVGCursor.Init(const Text: UnicodeString);
begin
  Current := PWideChar(Text);
  Stop := Current + Length(Text);
end;

function TSVGCursor.AtEnd: Boolean;
begin
  Result := Current = Stop;
end;

{ True if there is something left. }
function TSVGCursor.SkipSpaces: Boolean;
begin
  while (Current < Stop) and IsSVGSpace(Current^) do Inc(Current);
  Result := Current < Stop;
end;

{ Skips spaces with at most one comma among them. }
function TSVGCursor.SkipSpacesOrDelimiter(Delimiter: WideChar): Boolean;
begin
  if (Current < Stop) and not IsSVGSpace(Current^) and (Current^ <> Delimiter) then Exit(False);
  if SkipSpaces and (Current^ = Delimiter) then
  begin
    Inc(Current);
    SkipSpaces;
  end;
  Result := Current < Stop;
end;

{ True if the text goes on with Token, and then goes behind it. }
function TSVGCursor.SkipToken(const Token: UnicodeString): Boolean;
var I: SizeInt;
begin
  if Stop - Current < Length(Token) then Exit(False);
  for I := 1 to Length(Token) do
    if Current[I - 1] <> Token[I] then Exit(False);
  Inc(Current, Length(Token));
  Result := True;
end;

{ Reads a number. False if there is none, and then the cursor stays where it is. }
function TSVGCursor.ParseNumber(out Number: Single; Mode: TSVGWhitespaceMode): Boolean;
const
  { of ten }
  kMaxExponent = 38;
  kTenth: Single = 0.1;
var
  P, Start: PWideChar;
  Whole, Multiplier, Decimal, Fraction, Exponent: Single;
  IsNegative, IsExponentNegative: Boolean;
begin
  Number := 0;
  if Mode in [TSVGWhitespaceMode.kAllowLeading, TSVGWhitespaceMode.kAllowLeadingAndTrailing] then SkipSpaces;
  P := Current;
  IsNegative := (P < Stop) and (P^ = '-');
  if (P < Stop) and ((P^ = '+') or (P^ = '-')) then Inc(P);
  if (P = Stop) or not IsDigit(P^) and (P^ <> '.') then Exit(False);
  { from right to left, as it is rounded that way in Chromium }
  Start := P;
  while (P < Stop) and IsDigit(P^) do Inc(P);
  Whole := 0;
  Multiplier := 1;
  if P - Start > kMaxExponent + 1 then Exit(False);
  while Start < P do
  begin
    Dec(P);
    Whole := Whole + Multiplier * (Ord(P^) - Ord('0'));
    Multiplier := Multiplier * 10;
  end;
  if IsInfinite(Whole) then Exit(False);
  while (P < Stop) and IsDigit(P^) do Inc(P);
  Decimal := 0;
  if (P < Stop) and (P^ = '.') then
  begin
    Inc(P);
    if (P = Stop) or not IsDigit(P^) then Exit(False);
    Fraction := 1;
    while (P < Stop) and IsDigit(P^) do
    begin
      Fraction := Fraction * kTenth;
      Decimal := Decimal + (Ord(P^) - Ord('0')) * Fraction;
      Inc(P);
    end;
  end;
  Number := Whole + Decimal;
  if IsNegative then Number := -Number;
  { not the e of em or ex }
  if (Stop - P > 1) and ((P^ = 'e') or (P^ = 'E')) and (P[1] <> 'x') and (P[1] <> 'm') then
  begin
    Inc(P);
    IsExponentNegative := P^ = '-';
    if (P^ = '+') or (P^ = '-') then Inc(P);
    if (P = Stop) or not IsDigit(P^) then Exit(False);
    Exponent := 0;
    while (P < Stop) and IsDigit(P^) do
    begin
      { it is far too large long before }
      if Exponent < 1e6 then Exponent := Exponent * 10 + (Ord(P^) - Ord('0'));
      Inc(P);
    end;
    if IsExponentNegative then Exponent := -Exponent;
    if Exponent > kMaxExponent then Exit(False);
    if Exponent < -400 then Number := 0
    else if Exponent <> 0 then Number := Number * Single(Power(10, Double(Exponent)));
  end;
  if IsInfinite(Number) then Exit(False);
  Current := P;
  if Mode in [TSVGWhitespaceMode.kAllowTrailing, TSVGWhitespaceMode.kAllowLeadingAndTrailing] then
    SkipSpacesOrDelimiter;
  Result := True;
end;

{ One number, or two. One is for both. }
function ParseNumberOptionalNumber(const Text: UnicodeString; out X, Y: Single): Boolean;
var Cursor: TSVGCursor;
begin
  Cursor.Init(Text);
  if not Cursor.ParseNumber(X) then Exit(False);
  Y := X;
  Result := Cursor.AtEnd or Cursor.ParseNumber(Y) and Cursor.AtEnd;
end;

end.
