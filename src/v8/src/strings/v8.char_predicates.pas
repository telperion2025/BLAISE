{ v8.char_predicates - what a character may be in a script. After Chromium 150's v8/src/strings/char-predicates.*.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: each of them says False to what is no character, such as the end of the script. }
unit v8.char_predicates;

{$mode delphi}{$H+}{$implicitexceptions off}
{$excessprecision off}{$minfpconstprec 64}

interface

{ only right for letters, but others never become letters by it }
function AsciiAlphaToLower(C: LongWord): LongWord; inline;
function IsDecimalDigit(C: LongWord): Boolean; inline;
function IsHexDigit(C: LongWord): Boolean; inline;
function IsOctalDigit(C: LongWord): Boolean; inline;
function IsNonOctalDecimalDigit(C: LongWord): Boolean; inline;
function IsBinaryDigit(C: LongWord): Boolean; inline;
{ -1 if it is no digit }
function HexValue(C: LongWord): LongInt;
{ \ is one too, as an escape sequence may begin or go on with it }
function IsIdentifierStart(C: LongWord): Boolean; inline;
function IsIdentifierPart(C: LongWord): Boolean; inline;
function IsWhiteSpace(C: LongWord): Boolean; inline;
function IsLineTerminator(C: LongWord): Boolean; inline;
{ those within a string: U+2028 and U+2029 may stand there }
function IsStringLiteralLineTerminator(C: LongWord): Boolean; inline;
function IsWhiteSpaceOrLineTerminator(C: LongWord): Boolean; inline;
function IsLeadSurrogate(C: LongWord): Boolean; inline;
function IsTrailSurrogate(C: LongWord): Boolean; inline;
function CombineSurrogatePair(Lead, Trail: LongWord): LongWord; inline;

implementation

uses
  icu.uchar;

{ what a character may be, as bits }
const
  kStart = 1;
  kPart = 2;
  kSpace = 4;

{ the answers for the characters that nearly all scripts consist of }
var
  Flags: array[0..255] of Byte;

function AsciiAlphaToLower(C: LongWord): LongWord;
begin
  Result := C or $20;
end;

function IsDecimalDigit(C: LongWord): Boolean;
begin
  Result := (C >= Ord('0')) and (C <= Ord('9'));
end;

function IsHexDigit(C: LongWord): Boolean;
begin
  Result := IsDecimalDigit(C) or (AsciiAlphaToLower(C) >= Ord('a')) and (AsciiAlphaToLower(C) <= Ord('f'));
end;

function IsOctalDigit(C: LongWord): Boolean;
begin
  Result := (C >= Ord('0')) and (C <= Ord('7'));
end;

function IsNonOctalDecimalDigit(C: LongWord): Boolean;
begin
  Result := (C = Ord('8')) or (C = Ord('9'));
end;

function IsBinaryDigit(C: LongWord): Boolean;
begin
  Result := (C = Ord('0')) or (C = Ord('1'));
end;

function HexValue(C: LongWord): LongInt;
begin
  if IsDecimalDigit(C) then
    Result := C - Ord('0')
  else if IsHexDigit(C) then
    Result := AsciiAlphaToLower(C) - Ord('a') + 10
  else
    Result := -1;
end;

{ what Unicode says, and the three characters that JavaScript adds }
function IsIdentifierStartSlow(C: LongWord): Boolean;
begin
  Result := (C <= $10FFFF) and u_hasBinaryProperty(C, TBinaryProperty.IDStart) or (C = Ord('$')) or
    (C = Ord('\')) or (C = Ord('_'));
end;

function IsIdentifierPartSlow(C: LongWord): Boolean;
begin
  Result := (C <= $10FFFF) and u_hasBinaryProperty(C, TBinaryProperty.IDContinue) or (C = Ord('$')) or
    { these two join characters or keep them apart, as some scripts of the world need }
    (C = Ord('\')) or (C = Ord('_')) or (C = $200C) or (C = $200D);
end;

function IsWhiteSpaceSlow(C: LongWord): Boolean;
begin
  { a tab, two old control characters, and the mark that may begin a file }
  Result := (C <= $10FFFF) and (u_charType(C) = TCharCategory.SpaceSeparator) or (C = 9) or (C = 11) or
    (C = 12) or (C = $FEFF);
end;

function IsIdentifierStart(C: LongWord): Boolean;
begin
  if C <= 255 then
    Result := Flags[C] and kStart <> 0
  else
    Result := IsIdentifierStartSlow(C);
end;

function IsIdentifierPart(C: LongWord): Boolean;
begin
  if C <= 255 then
    Result := Flags[C] and kPart <> 0
  else
    Result := IsIdentifierPartSlow(C);
end;

function IsWhiteSpace(C: LongWord): Boolean;
begin
  if C <= 255 then
    Result := Flags[C] and kSpace <> 0
  else
    Result := IsWhiteSpaceSlow(C);
end;

function IsLineTerminator(C: LongWord): Boolean;
begin
  Result := (C = 10) or (C = 13) or (C = $2028) or (C = $2029);
end;

function IsStringLiteralLineTerminator(C: LongWord): Boolean;
begin
  Result := (C = 10) or (C = 13);
end;

function IsWhiteSpaceOrLineTerminator(C: LongWord): Boolean;
begin
  Result := IsWhiteSpace(C) or IsLineTerminator(C);
end;

function IsLeadSurrogate(C: LongWord): Boolean;
begin
  Result := (C >= $D800) and (C <= $DBFF);
end;

function IsTrailSurrogate(C: LongWord): Boolean;
begin
  Result := (C >= $DC00) and (C <= $DFFF);
end;

{ characters above U+FFFF are written as two }
function CombineSurrogatePair(Lead, Trail: LongWord): LongWord;
begin
  Result := $10000 + (Lead - $D800) shl 10 + (Trail - $DC00);
end;

{ the slow functions are asked once for each }
procedure MakeFlags;
var
  C: LongInt;
begin
  for C := 0 to 255 do
    Flags[C] := Ord(IsIdentifierStartSlow(C)) * kStart + Ord(IsIdentifierPartSlow(C)) * kPart +
      Ord(IsWhiteSpaceSlow(C)) * kSpace;
end;

initialization
  MakeFlags;
end.
