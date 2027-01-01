{ icu.ucase - upper and lower case of characters. Pascal version of the case
  mappings of ucase.cpp of ICU 78.3. Copyright (c) 1991 and later Unicode, Inc.;
  Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
  THIRD-PARTY.md.

  What is different here: the tables are made by tools/icutables.pas and are
  not ICU's own, and a context is always a text in UTF-16, not a function. }
unit icu.ucase;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses base.strings.utf_string_conversion_utils;

type
  { languages with rules of their own }
  TCaseLocale = (Root, Turkish, Lithuanian, Greek, Dutch, Armenian);

  { a character and what is around it: P[CpStart..CpLimit - 1] in
    P[Start..Limit - 1] }
  PCaseContext = ^TCaseContext;
  TCaseContext = record
    P: PWideChar;
    Start, Limit, CpStart, CpLimit: SizeInt;
    { of the search that is under way }
    Index, Dir: SizeInt;
  end;

const
  { the longest mapping of one character }
  UCASE_MAX_STRING_LENGTH = 31;

{ one character for one }
function u_tolower(C: UChar32): UChar32;
function u_toupper(C: UChar32): UChar32;
function u_totitle(C: UChar32): UChar32;
function u_foldCase(C: UChar32): UChar32;

{ The rules for a language such as tr, tr-TR or lit }
function ucase_getCaseLocale(const Locale: RawByteString): TCaseLocale;

{ These may give several characters. The result is not C if C is its own
  mapping; up to UCASE_MAX_STRING_LENGTH it is the length of the text S; or else
  it is a character }
function ucase_toFullLower(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
function ucase_toFullUpper(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
function ucase_toFullTitle(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
function ucase_toFullFolding(C: UChar32; out S: PWideChar): UChar32;

{ The next character of P[I..Limit - 1], or half of a surrogate pair }
function U16Next(P: PWideChar; var I: SizeInt; Limit: SizeInt): UChar32; inline;
function U16Prev(P: PWideChar; Start: SizeInt; var I: SizeInt): UChar32; inline;

implementation

uses icu.normalizer2, icu.uchar;

const
{$I icu.ucase_data.inc}

type
  TMapping = (Lower, Upper, Title, Fold);

  { what a character has to do with the dot of the i }
  TDotType = (NoDot, SoftDotted, Above, OtherAccent);

function CaseOf(C: UChar32): LongInt; inline;
begin
  { characters above the table are like the last one in it }
  if LongWord(C) >= kCaseCount then C := kCaseCount - 1;
  Result := kCaseBlocks[kCaseIndex[C shr kCaseShift] shl kCaseShift + C and (1 shl kCaseShift - 1)];
end;

function u_tolower(C: UChar32): UChar32;
begin
  Result := C + kCases[CaseOf(C), Ord(TMapping.Lower)];
end;

function u_toupper(C: UChar32): UChar32;
begin
  Result := C + kCases[CaseOf(C), Ord(TMapping.Upper)];
end;

function u_totitle(C: UChar32): UChar32;
begin
  Result := C + kCases[CaseOf(C), Ord(TMapping.Title)];
end;

function u_foldCase(C: UChar32): UChar32;
begin
  Result := C + kCases[CaseOf(C), Ord(TMapping.Fold)];
end;

function ucase_getCaseLocale(const Locale: RawByteString): TCaseLocale;
var Language: RawByteString; I: SizeInt;
begin
  { the letters before the first hyphen }
  I := 1;
  while (I <= Length(Locale)) and (Locale[I] in ['a'..'z', 'A'..'Z']) do Inc(I);
  if (I <= Length(Locale)) and not (Locale[I] in ['-', '_']) then Exit(TCaseLocale.Root);
  Language := LowerCase(Copy(Locale, 1, I - 1));
  { with the two letters of a language, and with the three }
  if (Language = 'tr') or (Language = 'tur') or (Language = 'az') or (Language = 'aze') then
    Result := TCaseLocale.Turkish
  else if (Language = 'el') or (Language = 'ell') then Result := TCaseLocale.Greek
  else if (Language = 'lt') or (Language = 'lit') then Result := TCaseLocale.Lithuanian
  else if (Language = 'nl') or (Language = 'nld') then Result := TCaseLocale.Dutch
  else if (Language = 'hy') or (Language = 'hye') then Result := TCaseLocale.Armenian
  else Result := TCaseLocale.Root;
end;

{ -------------------------------------------------------- the context --- }

function U16Next(P: PWideChar; var I: SizeInt; Limit: SizeInt): UChar32;
begin
  Result := Ord(P[I]);
  Inc(I);
  { a pair is one character }
  if (Result and $FC00 = $D800) and (I < Limit) and (Ord(P[I]) and $FC00 = $DC00) then
  begin
    Result := Result shl 10 + Ord(P[I]) - $35FDC00;
    Inc(I);
  end;
end;

function U16Prev(P: PWideChar; Start: SizeInt; var I: SizeInt): UChar32;
begin
  Dec(I);
  Result := Ord(P[I]);
  if (Result and $FC00 = $DC00) and (I > Start) and (Ord(P[I - 1]) and $FC00 = $D800) then
  begin
    Dec(I);
    Result := Ord(P[I]) shl 10 + Result - $35FDC00;
  end;
end;

{ Dir says where to begin and to go, and 0 to go on. -1 is the end }
function Next(var X: TCaseContext; Dir: SizeInt): UChar32;
begin
  { from the character back, or on from behind it }
  if Dir < 0 then X.Index := X.CpStart
  else if Dir > 0 then X.Index := X.CpLimit
  else Dir := X.Dir;
  X.Dir := Dir;
  Result := -1;
  if Dir < 0 then
  begin
    if X.Start < X.Index then Result := U16Prev(X.P, X.Start, X.Index);
  end
  else if X.Index < X.Limit then Result := U16Next(X.P, X.Index, X.Limit);
end;

function GetDotType(C: UChar32): TDotType;
begin
  { what the character does with a dot }
  if u_hasBinaryProperty(C, TBinaryProperty.SoftDotted) then Exit(TDotType.SoftDotted);
  case GetCombiningClass(C) of
    0: Result := TDotType.NoDot;
    230: Result := TDotType.Above;
  else
    Result := TDotType.OtherAccent;
  end;
end;

{ Is it followed by a cased letter, with only case-ignorable characters
  between them? Dir -1 asks for before it }
function IsFollowedByCasedLetter(Context: PCaseContext; Dir: SizeInt): Boolean;
var C: UChar32;
begin
  Result := False;
  if Context = nil then Exit;
  { marks between them do not count }
  C := Next(Context^, Dir);
  while C >= 0 do
  begin
    if not u_hasBinaryProperty(C, TBinaryProperty.CaseIgnorable) then
      Exit(u_hasBinaryProperty(C, TBinaryProperty.Cased));
    C := Next(Context^, 0);
  end;
end;

{ Is there a character with a soft dot before it, with no accent above
  between them? }
function IsPrecededBySoftDotted(Context: PCaseContext): Boolean;
var C: UChar32; T: TDotType;
begin
  Result := False;
  if Context = nil then Exit;
  C := Next(Context^, -1);
  while C >= 0 do
  begin
    T := GetDotType(C);
    if T <> TDotType.OtherAccent then Exit(T = TDotType.SoftDotted);
    C := Next(Context^, 0);
  end;
end;

{ Is there an I before it, with no accent above between them? }
function IsPrecededBy_I(Context: PCaseContext): Boolean;
var C: UChar32;
begin
  Result := False;
  if Context = nil then Exit;
  C := Next(Context^, -1);
  while C >= 0 do
  begin
    { a letter, or an accent above, ends the search }
    if C = Ord('I') then Exit(True);
    if GetDotType(C) <> TDotType.OtherAccent then Exit;
    C := Next(Context^, 0);
  end;
end;

{ Is there an accent above behind it? }
function IsFollowedByMoreAbove(Context: PCaseContext): Boolean;
var C: UChar32; T: TDotType;
begin
  Result := False;
  if Context = nil then Exit;
  C := Next(Context^, 1);
  while C >= 0 do
  begin
    T := GetDotType(C);
    if T <> TDotType.OtherAccent then Exit(T = TDotType.Above);
    C := Next(Context^, 0);
  end;
end;

{ Is there a dot above behind it, with no other accent above between them? }
function IsFollowedByDotAbove(Context: PCaseContext): Boolean;
var C: UChar32;
begin
  Result := False;
  if Context = nil then Exit;
  C := Next(Context^, 1);
  while C >= 0 do
  begin
    if C = $307 then Exit(True);
    if GetDotType(C) <> TDotType.OtherAccent then Exit;
    C := Next(Context^, 0);
  end;
end;

{ ------------------------------------------------------- the mappings --- }

function Map(C: UChar32; Which: TMapping; out S: PWideChar): UChar32;
var I, T: LongInt;
begin
  S := nil;
  I := CaseOf(C);
  { the character has no other case }
  if I = 0 then Exit(not C);
  { several characters }
  T := kCases[I, 4 + Ord(Which)];
  if T <> 0 then
  begin
    S := @kCaseTexts[T + 1];
    Exit(kCaseTexts[T]);
  end;
  { one character, given as how far away it is }
  Result := C + kCases[I, Ord(Which)];
  if Result = C then Result := not C;
end;

const
  { letters whose dot stays, and how they are written then }
  kDots: array[0..5] of record
    C: UChar32;
    S: UnicodeString;
  end = (
    (C: Ord('I'); S: 'i'#$0307),
    (C: Ord('J'); S: 'j'#$0307),
    (C: $12E; S: #$012F#$0307),
    (C: $CC; S: 'i'#$0307#$0300),
    (C: $CD; S: 'i'#$0307#$0301),
    (C: $128; S: 'i'#$0307#$0303));
  { Ech and yiwn is what the ligature is, but in Eastern Armenian it is ech and
    vew; each in upper case and in title case }
  kEchYiwn: array[Boolean, Boolean] of UnicodeString = ((#$0535#$0552, #$0535#$0582), (#$0535#$054E, #$0535#$057E));

function ucase_toFullLower(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
var I: LongInt;
begin
  S := nil;
  if C = $3A3 then
  begin
    { capital sigma at the end of a word }
    if not IsFollowedByCasedLetter(Context, 1) and IsFollowedByCasedLetter(Context, -1) then Exit($3C2);
  end
  else if Locale = TCaseLocale.Lithuanian then
  begin
    { the dot of an i stays when there are accents above it }
    for I := 0 to High(kDots) do
      if (kDots[I].C = C) and ((I > 2) or IsFollowedByMoreAbove(Context)) then
      begin
        S := PWideChar(kDots[I].S);
        Exit(Length(kDots[I].S));
      end;
  end
  else if Locale = TCaseLocale.Turkish then
    { i with and without a dot are two letters }
    case C of
      $130: Exit(Ord('i'));
      $307:
        { I and a dot above become i, so the dot goes }
        if IsPrecededBy_I(Context) then Exit(0);
      Ord('I'):
        if not IsFollowedByDotAbove(Context) then Exit($131);
    end;
  Result := Map(C, TMapping.Lower, S);
end;

function ToUpperOrTitle(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale;
  UpperNotTitle: Boolean): UChar32;
begin
  S := nil;
  if (Locale = TCaseLocale.Turkish) and (C = Ord('i')) then Exit($130);
  { the dot goes, as there is none on a capital letter }
  if (Locale = TCaseLocale.Lithuanian) and (C = $307) and IsPrecededBySoftDotted(Context) then Exit(0);
  { the ligature of ech and yiwn }
  if C = $587 then
  begin
    S := PWideChar(kEchYiwn[Locale = TCaseLocale.Armenian, not UpperNotTitle]);
    Exit(2);
  end;
  if UpperNotTitle then Result := Map(C, TMapping.Upper, S) else Result := Map(C, TMapping.Title, S);
end;

function ucase_toFullUpper(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
begin
  Result := ToUpperOrTitle(C, Context, S, Locale, True);
end;

function ucase_toFullTitle(C: UChar32; Context: PCaseContext; out S: PWideChar; Locale: TCaseLocale): UChar32;
begin
  Result := ToUpperOrTitle(C, Context, S, Locale, False);
end;

function ucase_toFullFolding(C: UChar32; out S: PWideChar): UChar32;
begin
  Result := Map(C, TMapping.Fold, S);
end;

end.
