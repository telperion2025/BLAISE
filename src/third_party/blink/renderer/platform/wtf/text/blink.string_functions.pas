{ blink.string_functions - what Blink does with a WTF::String, for a
  UnicodeString. Ported from platform/wtf/text/ascii_ctype.h, wtf_string.h,
  string_impl.h, string_view.h and core/html/parser/html_parser_idioms.h of
  Blink, Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll, 2005-2013
  Apple Inc. and 2010 Google Inc.; Pascal version copyright (c) 2026
  Andrew Christison. GNU LGPL 2 or later, see licences/lgpl-2.txt.

  Positions in a string are counted from 1, as Pascal does. }
unit blink.string_functions;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses base.strings.string_view;

const
  kReplacementCharacter = WideChar($FFFD);

function IsAscii(C: WideChar): Boolean; inline;
function IsAsciiAlpha(C: WideChar): Boolean; inline;
function IsAsciiDigit(C: WideChar): Boolean; inline;
function IsAsciiAlphanumeric(C: WideChar): Boolean; inline;
function IsAsciiHexDigit(C: WideChar): Boolean; inline;
function IsAsciiUpper(C: WideChar): Boolean; inline;
function IsAsciiLower(C: WideChar): Boolean; inline;
function ToAsciiLower(C: WideChar): WideChar; inline;
function ToAsciiUpper(C: WideChar): WideChar; inline;
{ C must be a hexadecimal digit }
function ToAsciiHexValue(C: WideChar): LongInt; inline;

{ space, tab, line feed, form feed and carriage return }
function IsHTMLSpace(C: WideChar): Boolean; inline;
{ the same without the space }
function IsHTMLSpecialWhitespace(C: WideChar): Boolean; inline;
function IsAllHTMLSpaces(const S: UnicodeString): Boolean;
function StripLeadingAndTrailingHTMLSpaces(const S: UnicodeString): UnicodeString;

{ without spaces at both ends, and with one for several in between. All spaces of Unicode count, but for those that do
  not break a line }
function SimplifyWhiteSpace(const S: UnicodeString): UnicodeString;

function HasAsciiUpper(const S: UnicodeString): Boolean;
function ToAsciiLowerString(const S: UnicodeString): UnicodeString;
function ToAsciiUpperString(const S: UnicodeString): UnicodeString;

function EqualIgnoringAsciiCase(const A, B: UnicodeString): Boolean; overload;
function EqualIgnoringAsciiCase(A, B: PWideChar; Len: SizeInt): Boolean; overload;
function StartsWith(const S, Prefix: UnicodeString): Boolean;
function StartsWithIgnoringAsciiCase(const S, Prefix: UnicodeString): Boolean;
function EndsWith(const S, Suffix: UnicodeString): Boolean;
function EndsWithIgnoringAsciiCase(const S, Suffix: UnicodeString): Boolean;
function ContainsIgnoringAsciiCase(const S, Part: UnicodeString): Boolean;

{ puts a character of Unicode at the end }
procedure AppendCodePoint(var S: UnicodeString; C: LongInt);
{ the character of Unicode at I, which goes on to the next }
function NextCodePoint(const S: UnicodeString; var I: SizeInt): LongInt;
{ the one at I, counted from 0. The second half of a pair is a character by itself }
function CodePointAt(const Text: TStringView16; I: SizeInt): LongInt;
{ the first and the second half of a pair, and the character that both are }
function IsLead(C: LongInt): Boolean; inline;
function IsTrail(C: LongInt): Boolean; inline;
function Supplementary(Lead, Trail: LongInt): LongInt; inline;

{ String::Number: so many digits of it that count, no zeros at the end }
function NumberToText(Value: Double; Precision: LongInt = 6): UnicodeString;

{ no character is above U+00FF }
function IsLatin1Text(const Text: TStringView16): Boolean;

implementation

uses base.strings.string_number_conversions;

function IsAscii(C: WideChar): Boolean;
begin
  Result := Ord(C) < 128;
end;

{ Setting this bit makes small letters of capitals. Anything below "a" becomes a very large number. }
function IsAsciiAlpha(C: WideChar): Boolean;
begin
  Result := LongWord((Ord(C) or $20) - Ord('a')) < 26;
end;

function IsAsciiDigit(C: WideChar): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsAsciiAlphanumeric(C: WideChar): Boolean;
begin
  Result := IsAsciiDigit(C) or IsAsciiAlpha(C);
end;

function IsAsciiHexDigit(C: WideChar): Boolean;
begin
  Result := IsAsciiDigit(C) or (LongWord((Ord(C) or $20) - Ord('a')) < 6);
end;

function IsAsciiUpper(C: WideChar): Boolean;
begin
  Result := (C >= 'A') and (C <= 'Z');
end;

function IsAsciiLower(C: WideChar): Boolean;
begin
  Result := (C >= 'a') and (C <= 'z');
end;

function ToAsciiLower(C: WideChar): WideChar;
begin
  if IsAsciiUpper(C) then Result := WideChar(Ord(C) or $20) else Result := C;
end;

function ToAsciiUpper(C: WideChar): WideChar;
begin
  if IsAsciiLower(C) then Result := WideChar(Ord(C) - $20) else Result := C;
end;

{ C must be a hexadecimal digit. }
function ToAsciiHexValue(C: WideChar): LongInt;
begin
  if C < 'A' then Result := Ord(C) - Ord('0') else Result := (Ord(C) - Ord('A') + 10) and $F;
end;

{ What HTML calls a space: these five and no others. }
function IsHTMLSpace(C: WideChar): Boolean;
begin
  Result := (C <= ' ') and ((C = ' ') or (C = #10) or (C = #9) or (C = #13) or (C = #12));
end;

function IsHTMLSpecialWhitespace(C: WideChar): Boolean;
begin
  Result := (C <= #13) and ((C = #10) or (C = #9) or (C = #13) or (C = #12));
end;

function IsAllHTMLSpaces(const S: UnicodeString): Boolean;
var I: SizeInt;
begin
  for I := 1 to Length(S) do
    if not IsHTMLSpace(S[I]) then Exit(False);
  Result := True;
end;

{ Without the spaces at both ends. }
function StripLeadingAndTrailingHTMLSpaces(const S: UnicodeString): UnicodeString;
var First, Last: SizeInt;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and IsHTMLSpace(S[First]) do Inc(First);
  while (Last >= First) and IsHTMLSpace(S[Last]) do Dec(Last);
  if (First = 1) and (Last = Length(S)) then Result := S else Result := Copy(S, First, Last - First + 1);
end;

{ Also turns each run of spaces within into a single one. }
function SimplifyWhiteSpace(const S: UnicodeString): UnicodeString;
var C: WideChar; Count: SizeInt; IsPending: Boolean;
begin
  SetLength(Result, Length(S));
  Count := 0;
  IsPending := False;
  for C in S do
    case Ord(C) of
      9..13, 32, $1680, $2000..$200A, $2028, $205F, $3000: IsPending := Count > 0;
    else
      if IsPending then
      begin
        Inc(Count);
        Result[Count] := ' ';
        IsPending := False;
      end;
      Inc(Count);
      Result[Count] := C;
    end;
  SetLength(Result, Count);
end;

function HasAsciiUpper(const S: UnicodeString): Boolean;
var I: SizeInt;
begin
  for I := 1 to Length(S) do
    if IsAsciiUpper(S[I]) then Exit(True);
  Result := False;
end;

{ Only the letters A to Z change, as HTML and CSS want it. If there are none, the text is not copied. }
function ToAsciiLowerString(const S: UnicodeString): UnicodeString;
var I: SizeInt;
begin
  Result := S;
  if not HasAsciiUpper(S) then Exit;
  UniqueString(Result);
  for I := 1 to Length(S) do Result[I] := ToAsciiLower(S[I]);
end;

function ToAsciiUpperString(const S: UnicodeString): UnicodeString;
var I: SizeInt;
begin
  Result := S;
  UniqueString(Result);
  for I := 1 to Length(S) do Result[I] := ToAsciiUpper(S[I]);
end;

function EqualIgnoringAsciiCase(A, B: PWideChar; Len: SizeInt): Boolean;
var I: SizeInt;
begin
  for I := 0 to Len - 1 do
    if (A[I] <> B[I]) and (ToAsciiLower(A[I]) <> ToAsciiLower(B[I])) then Exit(False);
  Result := True;
end;

function EqualIgnoringAsciiCase(const A, B: UnicodeString): Boolean;
begin
  Result := (Length(A) = Length(B)) and EqualIgnoringAsciiCase(PWideChar(A), PWideChar(B), Length(A));
end;

function StartsWith(const S, Prefix: UnicodeString): Boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and
    (CompareByte(PWideChar(S)^, PWideChar(Prefix)^, Length(Prefix) * 2) = 0);
end;

function StartsWithIgnoringAsciiCase(const S, Prefix: UnicodeString): Boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and EqualIgnoringAsciiCase(PWideChar(S), PWideChar(Prefix), Length(Prefix));
end;

function EndsWith(const S, Suffix: UnicodeString): Boolean;
var Skip: SizeInt;
begin
  Skip := Length(S) - Length(Suffix);
  Result := (Skip >= 0) and (CompareByte(PWideChar(S)[Skip], PWideChar(Suffix)^, Length(Suffix) * 2) = 0);
end;

function EndsWithIgnoringAsciiCase(const S, Suffix: UnicodeString): Boolean;
var Skip: SizeInt;
begin
  Skip := Length(S) - Length(Suffix);
  Result := (Skip >= 0) and EqualIgnoringAsciiCase(PWideChar(S) + Skip, PWideChar(Suffix), Length(Suffix));
end;

function ContainsIgnoringAsciiCase(const S, Part: UnicodeString): Boolean;
var I: SizeInt;
begin
  for I := 0 to Length(S) - Length(Part) do
    if EqualIgnoringAsciiCase(PWideChar(S) + I, PWideChar(Part), Length(Part)) then Exit(True);
  Result := False;
end;

{ Adds a character, in two halves if it is beyond $FFFF. }
procedure AppendCodePoint(var S: UnicodeString; C: LongInt);
begin
  if C < $10000 then S := S + WideChar(C)
  else S := S + WideChar($D7C0 + C shr 10) + WideChar($DC00 or (C and $3FF));
end;

{ The character at I, and I moves behind it. A half without its other half counts as a character. }
function NextCodePoint(const S: UnicodeString; var I: SizeInt): LongInt;
begin
  Result := Ord(S[I]);
  Inc(I);
  if (Result and $FC00 = $D800) and (I <= Length(S)) and (Ord(S[I]) and $FC00 = $DC00) then
  begin
    Result := (Result - $D800) shl 10 + (Ord(S[I]) - $DC00) + $10000;
    Inc(I);
  end;
end;

{ The first half of a character beyond $FFFF. }
function IsLead(C: LongInt): Boolean;
begin
  Result := C and $FFFFFC00 = $D800;
end;

{ The second half of such a character. }
function IsTrail(C: LongInt): Boolean;
begin
  Result := C and $FFFFFC00 = $DC00;
end;

{ The character that two halves make. }
function Supplementary(Lead, Trail: LongInt): LongInt;
begin
  Result := (Lead - $D800) shl 10 + (Trail - $DC00) + $10000;
end;

function CodePointAt(const Text: TStringView16; I: SizeInt): LongInt;
begin
  Result := Ord(Text.Data[I]);
  if IsLead(Result) and (I + 1 < Text.Len) and IsTrail(Ord(Text.Data[I + 1])) then
    Result := Supplementary(Result, Ord(Text.Data[I + 1]));
end;

{ As a number is written in CSS and SVG, with so many digits at most. }
function NumberToText(Value: Double; Precision: LongInt): UnicodeString;
begin
  Result := UnicodeString(NumberToPrecisionString(Value, Precision));
end;

function IsLatin1Text(const Text: TStringView16): Boolean;
var I: LongInt;
begin
  for I := 0 to Text.Len - 1 do
    if Text.Data[I] > #$FF then Exit(False);
  Result := True;
end;

end.
