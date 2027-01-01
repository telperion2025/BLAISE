{ base.strings.utf_string_conversion_utils - ported from
  base/strings/utf_string_conversion_utils.h and .cc and the parts of
  base/third_party/icu/icu_utf.h that it needs, Chromium 150.0.7871.323.
  Copyright 2011 The Chromium Authors; the UTF macros copyright (C) 1999-2016
  International Business Machines Corporation and others (Unicode licence,
  see THIRD-PARTY.md); Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is different here: there are no strings of 32-bit wchar_t, and nothing
  is reserved before writing. }
unit base.strings.utf_string_conversion_utils;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view;

type
  { a code point, or -1 for something that is none }
  UChar32 = LongInt;

const
  CBU_SENTINEL = -1;

{ may it be there at all? Surrogates may not }
function IsValidCodepoint(CodePoint: UChar32): Boolean; inline;
{ the same without the places that Unicode will never give to a character }
function IsValidCharacter(CodePoint: UChar32): Boolean; inline;

{ npos when the text is not right. Counts no further than Limit }
function CountUnicodeCharacters(const Text: TStringView; Limit: SizeInt = npos): SizeInt;

{ Reads one character. CharIndex moves to its LAST unit, so that a loop that
  adds one goes on correctly. False when it is not right }
function ReadUnicodeCharacter(const Src: TStringView; var CharIndex: SizeInt; out CodePoint: UChar32): Boolean; overload;
function ReadUnicodeCharacter(const Src: TStringView16; var CharIndex: SizeInt; out CodePoint: UChar32): Boolean; overload;

{ adds one, and returns how many units it took }
function WriteUnicodeCharacter(CodePoint: UChar32; var Output: RawByteString): SizeInt; overload;
function WriteUnicodeCharacter(CodePoint: UChar32; var Output: UnicodeString): SizeInt; overload;

{ CBU8_NEXT: the code point at I, or CBU_SENTINEL; I goes to the next one, and
  over no more of a broken one than can belong to it }
function Utf8Next(S: PByte; var I: SizeInt; Length: SizeInt): UChar32;
{ into a buffer with room for 4 bytes, or 2 units; how many it took }
function Utf8Write(CodePoint: UChar32; Dest: PByte): SizeInt;
function Utf16Write(CodePoint: UChar32; Dest: PWideChar): SizeInt; inline;

implementation

function IsValidCodepoint(CodePoint: UChar32): Boolean;
begin
  { D800 to DFFF only occur in pairs in UTF-16, and stand for nothing by
    themselves }
  Result := ((CodePoint >= 0) and (CodePoint < $D800)) or ((CodePoint >= $E000) and (CodePoint <= $10FFFF));
end;

function IsValidCharacter(CodePoint: UChar32): Boolean;
begin
  { FDD0 to FDEF, and the last two of every 65536, will never be characters }
  Result := ((CodePoint >= 0) and (CodePoint < $D800)) or ((CodePoint >= $E000) and (CodePoint < $FDD0)) or
    ((CodePoint > $FDEF) and (CodePoint <= $10FFFF) and (CodePoint and $FFFE <> $FFFE));
end;

const
  { which second bytes may follow a first one: bit (second shr 5) for three
    bytes, bit (first and 7) at (second shr 4) for four }
  LEAD3_T1_BITS: array[0..15] of Byte =
    ($20, $30, $30, $30, $30, $30, $30, $30, $30, $30, $30, $30, $30, $10, $30, $30);
  LEAD4_T1_BITS: array[0..15] of Byte =
    (0, 0, 0, 0, 0, 0, 0, 0, $1E, $0F, $0F, $0F, 0, 0, 0, 0);

function Utf8Next(S: PByte; var I: SizeInt; Length: SizeInt): UChar32;
var C, T: LongWord;
begin
  C := S[I];
  Inc(I);
  { ASCII is one byte }
  if C < $80 then Exit(C);
  Result := CBU_SENTINEL;
  { a first byte, and then the text is over }
  if I = Length then Exit;
  if C >= $E0 then
  begin
    { E0 to EF: three bytes. The table refuses what could be written shorter,
      and surrogates }
    if C < $F0 then
    begin
      C := C and $0F;
      T := S[I];
      if LEAD3_T1_BITS[C] and (1 shl (T shr 5)) = 0 then Exit;
      T := T and $3F;
    end
    else
    begin
      { F0 to F4: four bytes. The table refuses what could be written shorter,
        and what is above 10FFFF }
      Dec(C, $F0);
      T := S[I];
      if (C > 4) or (LEAD4_T1_BITS[T shr 4] and (1 shl C) = 0) then Exit;
      C := (C shl 6) or (T and $3F);
      Inc(I);
      if I = Length then Exit;
      { xor $80 turns 80 to BF, which all other bytes have to be, into 0 to 3F }
      T := S[I] xor $80;
      if T > $3F then Exit;
    end;
    C := (C shl 6) or T;
    Inc(I);
    if I = Length then Exit;
  end
  else
  begin
    { 80 to BF cannot be the first, and with C0 and C1 it could have been one
      byte }
    if C < $C2 then Exit;
    C := C and $1F;
  end;
  { the last byte is the same for all lengths }
  T := S[I] xor $80;
  if T > $3F then Exit;
  Inc(I);
  Result := (C shl 6) or T;
end;

function Utf8Write(CodePoint: UChar32; Dest: PByte): SizeInt;
begin
  { the first byte says how many there are, and has the highest bits; each of
    the others has six }
  if CodePoint <= $7F then
  begin
    Dest[0] := CodePoint;
    Exit(1);
  end;
  if CodePoint <= $7FF then
  begin
    Dest[0] := (CodePoint shr 6) or $C0;
    Dest[1] := (CodePoint and $3F) or $80;
    Exit(2);
  end;
  if CodePoint <= $FFFF then
  begin
    Dest[0] := (CodePoint shr 12) or $E0;
    Dest[1] := ((CodePoint shr 6) and $3F) or $80;
    Dest[2] := (CodePoint and $3F) or $80;
    Exit(3);
  end;
  Dest[0] := (CodePoint shr 18) or $F0;
  Dest[1] := ((CodePoint shr 12) and $3F) or $80;
  Dest[2] := ((CodePoint shr 6) and $3F) or $80;
  Dest[3] := (CodePoint and $3F) or $80;
  Result := 4;
end;

function Utf16Write(CodePoint: UChar32; Dest: PWideChar): SizeInt;
begin
  if CodePoint <= $FFFF then
  begin
    Dest[0] := WideChar(CodePoint);
    Exit(1);
  end;
  { the higher ten bits, and the $10000 that is not written taken off: $D800 -
    ($10000 shr 10) is $D7C0 }
  Dest[0] := WideChar((CodePoint shr 10) + $D7C0);
  { the lower ten bits }
  Dest[1] := WideChar((CodePoint and $3FF) or $DC00);
  Result := 2;
end;

function CountUnicodeCharacters(const Text: TStringView; Limit: SizeInt): SizeInt;
var I: SizeInt; Unused: UChar32;
begin
  Result := 0;
  I := 0;
  while (Result < Limit) and (I < Text.Len) do
  begin
    if not ReadUnicodeCharacter(Text, I, Unused) then Exit(npos);
    Inc(Result);
    { ReadUnicodeCharacter stops at the last byte of the character }
    Inc(I);
  end;
end;

function ReadUnicodeCharacter(const Src: TStringView; var CharIndex: SizeInt; out CodePoint: UChar32): Boolean;
begin
  CodePoint := CBU_SENTINEL;
  if (CharIndex < 0) or (CharIndex >= Src.Len) then Exit(False);
  CodePoint := Utf8Next(PByte(Src.Data), CharIndex, Src.Len);
  { the caller wants the last byte, and Utf8Next gives the one behind it }
  Dec(CharIndex);
  Result := IsValidCodepoint(CodePoint);
end;

function ReadUnicodeCharacter(const Src: TStringView16; var CharIndex: SizeInt; out CodePoint: UChar32): Boolean;
var C, D: LongWord;
begin
  CodePoint := CBU_SENTINEL;
  if (CharIndex < 0) or (CharIndex >= Src.Len) then Exit(False);
  C := Ord(Src.Data[CharIndex]);
  { D800 to DFFF: one half of a pair }
  if C and $F800 = $D800 then
  begin
    { the second half came first, or there is nothing behind the first }
    if (C and $400 <> 0) or (CharIndex >= Src.Len - 1) then Exit(False);
    D := Ord(Src.Data[CharIndex + 1]);
    if D and $FC00 <> $DC00 then Exit(False);
    { the ten bits of each, with everything that is added to them in UTF-16
      taken off at once }
    CodePoint := (C shl 10) + D - ((LongWord($D800) shl 10) + $DC00 - $10000);
    Inc(CharIndex);
  end
  else CodePoint := C;
  Result := IsValidCodepoint(CodePoint);
end;

function WriteUnicodeCharacter(CodePoint: UChar32; var Output: RawByteString): SizeInt;
var B: array[0..3] of Byte; N: SizeInt;
begin
  Result := Utf8Write(CodePoint, @B);
  N := Length(Output);
  SetLength(Output, N + Result);
  { strings count from 1 }
  Move(B, Output[N + 1], Result);
end;

function WriteUnicodeCharacter(CodePoint: UChar32; var Output: UnicodeString): SizeInt;
var B: array[0..1] of WideChar; N: SizeInt;
begin
  Result := Utf16Write(CodePoint, @B);
  N := Length(Output);
  SetLength(Output, N + Result);
  { two bytes for each unit }
  Move(B, Output[N + 1], Result * 2);
end;

end.
