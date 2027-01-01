{ base.strings.string_util - ported from base/strings/string_util.h and .cc,
  string_util_constants.cc and string_util_impl_helpers.h, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - What the original writes once for all kinds of character is in
    base.strings.string_util.inc, which is compiled for each of the two.
  - Left out: what serves C's own functions and strings that end with a zero
    (snprintf, strlcpy, IsWprintfFormatPortable, WriteInto), wchar_t, and
    EmptyString, for which '' does.
  - The std::optional<std::string_view> of RemovePrefix and RemoveSuffix is a
    view with HasValue. }
unit base.strings.string_util;

{$mode delphi}{$H+}{$implicitexceptions off}{$macro on}

interface

uses base.strings.string_view;

type
  { where something was, or is to be, trimmed. TrimStringT makes them from two
    bits: 1 is the beginning and 2 the end }
  TTrimPositions = (TRIM_NONE, TRIM_LEADING, TRIM_TRAILING, TRIM_ALL);
  { INSENSITIVE_ASCII takes A to Z and a to z for the same, and no other
    letters }
  TCompareCase = (SENSITIVE, INSENSITIVE_ASCII);
  TSizeArray = array of SizeInt;
  TStringArray = array of RawByteString;
  TStringArray16 = array of UnicodeString;

const
  { what C's isspace has, except in other languages }
  kWhitespaceASCII: RawByteString = #9#10#11#12#13' ';
  { as Unicode has it, for text that is shown }
  kWhitespaceUTF16: UnicodeString = #$0009#$000A#$000B#$000C#$000D#$0020#$0085#$00A0#$1680 +
    #$2000#$2001#$2002#$2003#$2004#$2005#$2006#$2007#$2008#$2009#$200A#$2028#$2029#$202F#$205F#$3000;
  { may stand at the beginning of a file to say that it is UTF-8 }
  kUtf8ByteOrderMark = #$EF#$BB#$BF;

{$define INTERFACE_PART}
{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{$I base.strings.string_util.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$I base.strings.string_util.inc}
{$undef INTERFACE_PART}

{ a space, or #9 to #13 }
function IsAsciiWhitespace(C: AnsiChar): Boolean; overload; inline;
function IsAsciiWhitespace(C: WideChar): Boolean; overload; inline;
{ any of kWhitespaceUTF16 }
function IsUnicodeWhitespace(C: WideChar): Boolean;
{ the one of the two that is right for the kind of character }
function IsWhitespace(C: AnsiChar): Boolean; overload; inline;
function IsWhitespace(C: WideChar): Boolean; overload; inline;
{ the codes that stand for no sign: 0 to 1F, 7F to 9F }
function IsUnicodeControl(C: WideChar): Boolean; inline;
{ 0 to 15 }
function HexDigitToInt(C: AnsiChar): Byte; overload;
function HexDigitToInt(C: WideChar): Byte; overload;

{ the same without looking at capital and small letters, for texts of two
  kinds }
function EqualsCaseInsensitiveASCII(const A: TStringView16; const B: TStringView): Boolean; overload;
function EqualsCaseInsensitiveASCII(const A: TStringView; const B: TStringView16): Boolean; overload;
{ Str has 16-bit units, but only ASCII is looked for }
function EqualsASCII(const Str: TStringView16; const Ascii: TStringView): Boolean;

{ at most ByteSize bytes, without half a character at the end }
function TruncateUTF8ToByteSize(const Input: TStringView; ByteSize: SizeInt): TStringView;

{ Trims white space as Unicode has it. The result says where there was any }
function TrimWhitespace(const Input: TStringView16; Positions: TTrimPositions; var Output: UnicodeString): TTrimPositions; overload;
function TrimWhitespace(const Input: TStringView16; Positions: TTrimPositions): TStringView16; overload;
{ the same for the white space of ASCII }
function TrimWhitespaceASCII(const Input: TStringView; Positions: TTrimPositions; var Output: RawByteString): TTrimPositions; overload;
function TrimWhitespaceASCII(const Input: TStringView; Positions: TTrimPositions): TStringView; overload;
{ see CollapseWhitespace }
function CollapseWhitespaceASCII(const Text: TStringView; TrimSequencesWithLineBreaks: Boolean): RawByteString;

{ is it right as UTF-8, and without the places that are never given to a
  character? }
function IsStringUTF8(const Str: TStringView): Boolean;
{ is it right as UTF-8? }
function IsStringUTF8AllowingNoncharacters(const Str: TStringView): Boolean;

implementation

uses base.strings.utf_string_conversion_utils;

{$define TView := TStringView}{$define CHAR := AnsiChar}{$define TText := RawByteString}
{ a bit in each unit that is set for everything beyond ASCII: units of 8 bits,
  and below of 16 }
{$define NonAsciiBits := QWord($8080808080808080)}
{$I base.strings.string_util.inc}
{$define TView := TStringView16}{$define CHAR := WideChar}{$define TText := UnicodeString}
{$define NonAsciiBits := QWord($FF80FF80FF80FF80)}
{$I base.strings.string_util.inc}

function IsAsciiWhitespace(C: AnsiChar): Boolean;
begin
  Result := C in [#9..#13, ' '];
end;

function IsAsciiWhitespace(C: WideChar): Boolean;
begin
  Result := (C = ' ') or ((C >= #9) and (C <= #13));
end;

function IsUnicodeWhitespace(C: WideChar): Boolean;
var I: LongInt;
begin
  for I := 1 to Length(kWhitespaceUTF16) do
    if kWhitespaceUTF16[I] = C then Exit(True);
  Result := False;
end;

function IsWhitespace(C: AnsiChar): Boolean;
begin
  Result := IsAsciiWhitespace(C);
end;

function IsWhitespace(C: WideChar): Boolean;
begin
  Result := IsUnicodeWhitespace(C);
end;

function IsUnicodeControl(C: WideChar): Boolean;
begin
  Result := (Ord(C) <= $1F) or ((Ord(C) >= $7F) and (Ord(C) <= $9F));
end;

function HexDigitToInt(C: AnsiChar): Byte;
begin
  { it must be a digit; HexDigitToInt does not say whether it was }
  case C of
    '0'..'9': Result := Ord(C) - Ord('0');
    'A'..'F': Result := Ord(C) - Ord('A') + 10;
    'a'..'f': Result := Ord(C) - Ord('a') + 10;
  else
    Assert(False);
    Result := 0;
  end;
end;

function HexDigitToInt(C: WideChar): Byte;
begin
  Assert(IsHexDigit(C));
  Result := HexDigitToInt(AnsiChar(Ord(C)));
end;

function EqualsCaseInsensitiveASCII(const A: TStringView16; const B: TStringView): Boolean;
var I: SizeInt;
begin
  if A.Len <> B.Len then Exit(False);
  for I := 0 to A.Len - 1 do
    { the numbers are compared, as the characters are of two kinds }
    if Ord(ToLowerASCII(A.Data[I])) <> Ord(ToLowerASCII(B.Data[I])) then Exit(False);
  Result := True;
end;

function EqualsCaseInsensitiveASCII(const A: TStringView; const B: TStringView16): Boolean;
begin
  Result := EqualsCaseInsensitiveASCII(B, A);
end;

function EqualsASCII(const Str: TStringView16; const Ascii: TStringView): Boolean;
var I: SizeInt;
begin
  if Str.Len <> Ascii.Len then Exit(False);
  for I := 0 to Str.Len - 1 do
    if Ord(Str.Data[I]) <> Ord(Ascii.Data[I]) then Exit(False);
  Result := True;
end;

function TruncateUTF8ToByteSize(const Input: TStringView; ByteSize: SizeInt): TStringView;
var I, Before: SizeInt;
begin
  if ByteSize > Input.Len then Exit(Input);
  { from the end, look for the last character that is complete within the
    limit }
  I := ByteSize - 1;
  while I >= 0 do
  begin
    Before := I;
    { Utf8Next has moved I behind the character, if it was a good one }
    if IsValidCharacter(Utf8Next(PByte(Input.Data), I, ByteSize)) then Exit(Input.Substr(0, I));
    { this byte is in the middle of one, or belongs to a broken one }
    I := Before - 1;
  end;
  Result := SV('');
end;

function TrimWhitespace(const Input: TStringView16; Positions: TTrimPositions; var Output: UnicodeString): TTrimPositions;
begin
  Result := TrimStringT(Input, SV(kWhitespaceUTF16), Positions, Output);
end;

function TrimWhitespace(const Input: TStringView16; Positions: TTrimPositions): TStringView16;
begin
  Result := TrimString(Input, SV(kWhitespaceUTF16), Positions);
end;

function TrimWhitespaceASCII(const Input: TStringView; Positions: TTrimPositions; var Output: RawByteString): TTrimPositions;
begin
  Result := TrimStringT(Input, SV(kWhitespaceASCII), Positions, Output);
end;

function TrimWhitespaceASCII(const Input: TStringView; Positions: TTrimPositions): TStringView;
begin
  Result := TrimString(Input, SV(kWhitespaceASCII), Positions);
end;

function CollapseWhitespaceASCII(const Text: TStringView; TrimSequencesWithLineBreaks: Boolean): RawByteString;
begin
  Result := CollapseWhitespace(Text, TrimSequencesWithLineBreaks);
end;

function IsStringUTF8(const Str: TStringView): Boolean;
var I: SizeInt;
begin
  I := 0;
  { I moves on in Utf8Next }
  while I < Str.Len do
    if not IsValidCharacter(Utf8Next(PByte(Str.Data), I, Str.Len)) then Exit(False);
  Result := True;
end;

function IsStringUTF8AllowingNoncharacters(const Str: TStringView): Boolean;
var I: SizeInt;
begin
  I := 0;
  while I < Str.Len do
    if not IsValidCodepoint(Utf8Next(PByte(Str.Data), I, Str.Len)) then Exit(False);
  Result := True;
end;

end.
