{ Which characters names in CSS have, and how names and strings are written out.
  After Chromium 150's third_party/blink/renderer/core/css/css_markup.h and .cc
  and core/css/parser/css_parser_idioms.h.
  Copyright (C) 2003-2012 Apple Inc. All rights reserved. Copyright 2014-2016
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE and licences/blink-apple.txt. }
unit blink.css_markup;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.string_view;

const
  kEndOfFileMarker = WideChar(#0);

function IsCSSNewLine(C: WideChar): Boolean; inline;
{ what a name may begin with, and what it may have }
function IsNameStartCodePoint(C: WideChar): Boolean; inline;
function IsNameCodePoint(C: WideChar): Boolean; inline;
{ a backslash that begins an escape }
function TwoCharsAreValidEscape(First, Second: WideChar): Boolean; inline;

{ a name without escapes; and several of them with a space between }
function IsCSSTokenizerIdentifier(const S: TStringView): Boolean;
function IsCSSTokenizerIdentSequence(const S: TStringView): Boolean;
{ puts the name at the end of AppendTo }
procedure SerializeIdentifier(const Identifier: UnicodeString; var AppendTo: UnicodeString;
  SkipStartChecks: Boolean = False); overload;
function SerializeIdentifier(const Identifier: UnicodeString): UnicodeString; overload;
procedure SerializeString(const S: UnicodeString; var AppendTo: UnicodeString); overload;
function SerializeString(const S: UnicodeString): UnicodeString; overload;

implementation

uses blink.string_functions;

function IsCSSNewLine(C: WideChar): Boolean;
begin
  Result := (C = #13) or (C = #10) or (C = #12);
end;

{ What a name may begin with. Everything beyond ASCII is allowed. }
function IsNameStartCodePoint(C: WideChar): Boolean;
begin
  Result := IsAsciiAlpha(C) or (C = '_') or not IsAscii(C);
end;

function IsNameCodePoint(C: WideChar): Boolean;
begin
  Result := IsNameStartCodePoint(C) or IsAsciiDigit(C) or (C = '-');
end;

{ A backslash before a line end is no escape. }
function TwoCharsAreValidEscape(First, Second: WideChar): Boolean;
begin
  Result := (First = '\') and not IsCSSNewLine(Second);
end;

{ Can it be written as a name without escapes? }
function IsCSSTokenizerIdentifier(const S: TStringView): Boolean;
var
  I: LongInt;
begin
  I := 0;
  if (S.Length > 0) and (S[0] = '-') then Inc(I);
  if (I = S.Length) or not IsNameStartCodePoint(S[I]) then Exit(False);
  for I := I + 1 to S.Length - 1 do
    if not IsNameCodePoint(S[I]) then Exit(False);
  Result := True;
end;

{ Several names, as those of a font family. }
function IsCSSTokenizerIdentSequence(const S: TStringView): Boolean;
var
  I, Start: LongInt;
begin
  Start := 0;
  for I := 0 to S.Length do
    if (I = S.Length) or (S[I] = ' ') then
    begin
      if not IsCSSTokenizerIdentifier(S.Substring(Start, I - Start)) then Exit(False);
      Start := I + 1;
    end;
  Result := True;
end;

{ The escape by number. The space at the end belongs to it. }
procedure SerializeAsCodePoint(C: LongInt; var AppendTo: UnicodeString);
const
  kDigits: array[0..15] of WideChar = '0123456789abcdef';
begin
  AppendTo := AppendTo + '\';
  if C > 15 then AppendTo := AppendTo + kDigits[C shr 4];
  AppendTo := AppendTo + kDigits[C and 15] + ' ';
end;

{ https://drafts.csswg.org/cssom/#serialize-an-identifier }
procedure SerializeIdentifier(const Identifier: UnicodeString; var AppendTo: UnicodeString; SkipStartChecks: Boolean);
var
  I: SizeInt;
  C: LongInt;
  IsFirst, IsSecond, FirstIsHyphen: Boolean;
begin
  IsFirst := not SkipStartChecks;
  IsSecond := False;
  FirstIsHyphen := False;
  I := 1;
  while I <= Length(Identifier) do
  begin
    C := NextCodePoint(Identifier, I);
    if C = 0 then
      AppendTo := AppendTo + kReplacementCharacter
    else if (C <= $1F) or (C = $7F) or
      ((C >= $30) and (C <= $39) and (IsFirst or (IsSecond and FirstIsHyphen))) then
      SerializeAsCodePoint(C, AppendTo)
    else if (C = $2D) and IsFirst and (I > Length(Identifier)) then
      AppendTo := AppendTo + '\-'
    else if (C >= $80) or IsNameCodePoint(WideChar(C)) then
      AppendCodePoint(AppendTo, C)
    else
      AppendTo := AppendTo + '\' + WideChar(C);
    IsSecond := IsFirst;
    if IsFirst then FirstIsHyphen := C = $2D;
    IsFirst := False;
  end;
end;

function SerializeIdentifier(const Identifier: UnicodeString): UnicodeString;
begin
  Result := '';
  SerializeIdentifier(Identifier, Result);
end;

{ https://drafts.csswg.org/cssom/#serialize-a-string }
procedure SerializeString(const S: UnicodeString; var AppendTo: UnicodeString);
var
  C: WideChar;
begin
  AppendTo := AppendTo + '"';
  for C in S do
    if (C <= #$1F) or (C = #$7F) then
      SerializeAsCodePoint(Ord(C), AppendTo)
    else if (C = '"') or (C = '\') then
      AppendTo := AppendTo + '\' + C
    else
      AppendTo := AppendTo + C;
  AppendTo := AppendTo + '"';
end;

function SerializeString(const S: UnicodeString): UnicodeString;
begin
  Result := '';
  SerializeString(S, Result);
end;

end.
