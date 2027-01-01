{ base.strings.utf_string_conversions - ported from
  base/strings/utf_string_conversions.h and .cc, Chromium 150.0.7871.323.
  Copyright 2011 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: no conversions from and to std::wstring, which
  Pascal does not have. }
unit base.strings.utf_string_conversions;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view;

{ What is not right becomes U+FFFD; the ones with Output say whether there was
  any such thing }
function UTF8ToUTF16(const Src: TStringView; out Output: UnicodeString): Boolean; overload;
function UTF8ToUTF16(const Utf8: TStringView): UnicodeString; overload;
function UTF8ToUTF16(const Utf8: RawByteString): UnicodeString; overload;
function UTF16ToUTF8(const Src: TStringView16; out Output: RawByteString): Boolean; overload;
function UTF16ToUTF8(const Utf16: TStringView16): RawByteString; overload;
function UTF16ToUTF8(const Utf16: UnicodeString): RawByteString; overload;

{ only for text that is all ASCII }
function ASCIIToUTF16(const Ascii: TStringView): UnicodeString; overload;
function ASCIIToUTF16(const Ascii: RawByteString): UnicodeString; overload;
function UTF16ToASCII(const Utf16: TStringView16): RawByteString; overload;
function UTF16ToASCII(const Utf16: UnicodeString): RawByteString; overload;

implementation

uses base.strings.utf_string_conversion_utils, base.strings.string_util;

const
  { the sign that stands for what cannot be read, often drawn as a question
    mark }
  kErrorCodePoint = $FFFD;

function UTF8ToUTF16(const Src: TStringView; out Output: UnicodeString): Boolean;
var I, N: SizeInt; C: UChar32; P: PWideChar;
begin
  Result := True;
  { most texts are, and that is much quicker }
  if IsStringASCII(Src) then
  begin
    Output := ASCIIToUTF16(Src);
    Exit;
  end;
  SetLength(Output, Src.Len);           { never more units than bytes }
  P := PWideChar(Output);
  N := 0;
  I := 0;
  while I < Src.Len do
  begin
    C := Utf8Next(PByte(Src.Data), I, Src.Len);
    if not IsValidCodepoint(C) then
    begin
      Result := False;
      C := kErrorCodePoint;
    end;
    Inc(N, Utf16Write(C, P + N));
  end;
  { cut to what was used }
  SetLength(Output, N);
end;

function UTF16ToUTF8(const Src: TStringView16; out Output: RawByteString): Boolean;
var I, N: SizeInt; C: UChar32; P: PByte;
begin
  Result := True;
  if IsStringASCII(Src) then
  begin
    Output := UTF16ToASCII(Src);
    Exit;
  end;
  SetLength(Output, Src.Len * 3);       { nor more than three bytes for a unit }
  P := PByte(PAnsiChar(Output));
  N := 0;
  I := 0;
  while I < Src.Len do
  begin
    if not ReadUnicodeCharacter(Src, I, C) then
    begin
      Result := False;
      C := kErrorCodePoint;
    end;
    { ReadUnicodeCharacter stops at the last unit; this goes on to the next
      character }
    Inc(I);
    Inc(N, Utf8Write(C, P + N));
  end;
  SetLength(Output, N);
end;

function UTF8ToUTF16(const Utf8: TStringView): UnicodeString;
begin
  UTF8ToUTF16(Utf8, Result);
end;

function UTF8ToUTF16(const Utf8: RawByteString): UnicodeString;
begin
  UTF8ToUTF16(SV(Utf8), Result);
end;

function UTF16ToUTF8(const Utf16: TStringView16): RawByteString;
begin
  UTF16ToUTF8(Utf16, Result);
end;

function UTF16ToUTF8(const Utf16: UnicodeString): RawByteString;
begin
  UTF16ToUTF8(SV(Utf16), Result);
end;

function ASCIIToUTF16(const Ascii: TStringView): UnicodeString;
var I: SizeInt; P: PWideChar;
begin
  Assert(IsStringASCII(Ascii));
  Result := '';
  if Ascii.Len <= 0 then Exit;
  SetLength(Result, Ascii.Len);
  P := PWideChar(Result);
  { the numbers are the same in ASCII, only wider }
  for I := 0 to Ascii.Len - 1 do P[I] := WideChar(Ord(Ascii.Data[I]));
end;

function ASCIIToUTF16(const Ascii: RawByteString): UnicodeString;
begin
  Result := ASCIIToUTF16(SV(Ascii));
end;

function UTF16ToASCII(const Utf16: TStringView16): RawByteString;
var I: SizeInt; P: PAnsiChar;
begin
  Assert(IsStringASCII(Utf16));
  Result := '';
  if Utf16.Len <= 0 then Exit;
  SetLength(Result, Utf16.Len);
  P := PAnsiChar(Result);
  { and only narrower here }
  for I := 0 to Utf16.Len - 1 do P[I] := AnsiChar(Ord(Utf16.Data[I]));
end;

function UTF16ToASCII(const Utf16: UnicodeString): RawByteString;
begin
  Result := UTF16ToASCII(SV(Utf16));
end;

end.
