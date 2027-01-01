{ icu.uts46 - names of computers in any language, as Unicode's Technical
  Standard #46 has them: "Bücher.example" is "xn--bcher-kva.example" for the
  net. Ported from uts46.cpp, ICU 78.3. Copyright (c) 2016 and later Unicode,
  Inc., 2010-2015 International Business Machines Corporation and others;
  Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
  THIRD-PARTY.md.

  What is different here:
  - Of the options there are CHECK_BIDI and CHECK_CONTEXTJ. It is always
    nontransitional: ß stays ß.
  - Each label is looked at in the same way; there is no quicker one for those
    that are ASCII. }
unit icu.uts46;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses base.strings.string_view;

type
  TIdnaOption = (
    { scripts from right to left must not make it ambiguous }
    CHECK_BIDI,
    { U+200C and U+200D only where they can be seen }
    CHECK_CONTEXTJ);
  TIdnaOptions = set of TIdnaOption;

  TIdnaError = (EMPTY_LABEL, LABEL_TOO_LONG, DOMAIN_NAME_TOO_LONG, LEADING_HYPHEN, TRAILING_HYPHEN, HYPHEN_3_4,
    LEADING_COMBINING_MARK, DISALLOWED, PUNYCODE, LABEL_HAS_DOT, INVALID_ACE_LABEL, BIDI, CONTEXTJ);
  TIdnaErrors = set of TIdnaError;

{ There is always a result; what is wrong in it is U+FFFD }
function NameToASCII(const Name: TStringView16; Options: TIdnaOptions; out Errors: TIdnaErrors): UnicodeString;
{ for people to read }
function NameToUnicode(const Name: TStringView16; Options: TIdnaOptions; out Errors: TIdnaErrors): UnicodeString;

implementation

uses base.strings.utf_string_conversion_utils, icu.uchar, icu.normalizer2, icu.punycode;

const
  { with one of these, the others mean nothing }
  SevereErrors = [TIdnaError.LEADING_COMBINING_MARK, TIdnaError.DISALLOWED, TIdnaError.PUNYCODE,
    TIdnaError.LABEL_HAS_DOT, TIdnaError.INVALID_ACE_LABEL];

type
  TInfo = record
    Options: TIdnaOptions;
    ToASCII: Boolean;
    Errors: TIdnaErrors;
    { of the label that is looked at }
    LabelErrors: TIdnaErrors;
    { there is something from right to left in it; and it is all right }
    IsBiDi, IsOkBiDi: Boolean;
  end;

{ the character at I, which goes behind it }
function Next(const S: UnicodeString; var I: SizeInt): UChar32;
begin
  { strings count from 1, and views from 0 }
  Dec(I);
  ReadUnicodeCharacter(SV(S), I, Result);
  Inc(I, 2);
end;

{ the one before I, which goes to it }
function Previous(const S: UnicodeString; var I: SizeInt): UChar32;
var J: SizeInt;
begin
  Dec(I);
  { the second half of a surrogate pair }
  if (I > 1) and (Ord(S[I]) and $FC00 = $DC00) then Dec(I);
  J := I;
  Result := Next(S, J);
end;

{ the rule of RFC 5893 }
procedure CheckLabelBiDi(const Text: UnicodeString; var Info: TInfo);
type
  D = TCharDirection;
const
  RToL = [D.RightToLeft, D.RightToLeftArabic];
  Numbers = [D.EuropeanNumber, D.ArabicNumber];
  Neutral = [D.EuropeanNumberSeparator, D.CommonNumberSeparator, D.EuropeanNumberTerminator, D.OtherNeutral,
    D.BoundaryNeutral, D.DirNonSpacingMark];
var I, J: SizeInt; First, Last, Dir: TCharDirection; All: TCharDirections;
begin
  { 1: it begins with a letter }
  I := 1;
  First := u_charDirection(Next(Text, I));
  if not (First in [D.LeftToRight] + RToL) then Info.IsOkBiDi := False;
  { the last one that is not a mark }
  Last := First;
  J := Length(Text) + 1;
  while J > I do
  begin
    Dir := u_charDirection(Previous(Text, J));
    if Dir <> D.DirNonSpacingMark then
    begin
      Last := Dir;
      Break;
    end;
  end;
  { 3 and 6: it ends with one, or with a number }
  if First = D.LeftToRight then
  begin
    if not (Last in [D.LeftToRight, D.EuropeanNumber]) then Info.IsOkBiDi := False;
  end
  else if not (Last in RToL + Numbers) then Info.IsOkBiDi := False;
  { all directions that are in it }
  All := [First, Last];
  while I < J do Include(All, u_charDirection(Next(Text, I)));
  if First = D.LeftToRight then
  begin
    { 5: what may be in it }
    if All - [D.LeftToRight, D.EuropeanNumber] - Neutral <> [] then Info.IsOkBiDi := False;
  end
  else
  begin
    { 2 }
    if All - RToL - Numbers - Neutral <> [] then Info.IsOkBiDi := False;
    { 4: only one kind of numbers }
    if Numbers <= All then Info.IsOkBiDi := False;
  end;
  { all of that only counts if one label of the name goes from right to left }
  if All * (RToL + [D.ArabicNumber]) <> [] then Info.IsBiDi := True;
end;

{ appendix A.1 and A.2 of RFC 5892 }
function IsLabelOkContextJ(const Text: UnicodeString): Boolean;
var I, J: SizeInt; C: UChar32; JoiningType: TJoiningType;
begin
  Result := False;
  for I := 1 to Length(Text) do
  begin
    if (Text[I] <> #$200C) and (Text[I] <> #$200D) then Continue;
    { there must be something before it }
    if I = 1 then Exit;
    J := I;
    C := Previous(Text, J);
    { behind a virama both are right }
    if GetCombiningClass(C) = 9 then Continue;
    if Text[I] = #$200D then Exit;
    { and U+200C also between two letters that would join }
    repeat
      JoiningType := ubidi_getJoiningType(C);
      if JoiningType in [TJoiningType.LeftJoining, TJoiningType.DualJoining] then Break;
      if (JoiningType <> TJoiningType.Transparent) or (J = 1) then Exit;
      C := Previous(Text, J);
    until False;
    { the same behind it }
    J := I + 1;
    repeat
      if J > Length(Text) then Exit;
      JoiningType := ubidi_getJoiningType(Next(Text, J));
      if JoiningType in [TJoiningType.RightJoining, TJoiningType.DualJoining] then Break;
      if JoiningType <> TJoiningType.Transparent then Exit;
    until False;
  end;
  Result := True;
end;

{ It cannot be read, and must not look as if it could }
function MarkBadACELabel(const Text: UnicodeString; var Info: TInfo): UnicodeString;
var I: SizeInt; IsASCII, OnlyLDH: Boolean;
begin
  Result := Text;
  IsASCII := True;
  OnlyLDH := True;
  { is there anything but letters, digits and hyphens behind the xn--? }
  for I := 5 to Length(Text) do
    if Text[I] > #$7F then
    begin
      IsASCII := False;
      OnlyLDH := False;
    end
    else if not (AnsiChar(Ord(Text[I])) in ['a'..'z', 'A'..'Z', '0'..'9', '-']) then OnlyLDH := False;
  { it looks like a name that can be used, so something is added }
  if OnlyLDH then Result := Result + #$FFFD
  else if Info.ToASCII and IsASCII and (Length(Text) > 63) then Include(Info.LabelErrors, TIdnaError.LABEL_TOO_LONG);
end;

function ProcessLabel(const Text: UnicodeString; var Info: TInfo): UnicodeString;
var S, Encoded: UnicodeString; I: SizeInt; WasPunycode, HasJoiner, HasNonAscii: Boolean;
begin
  { what was written with Punycode already is read first }
  S := Text;
  WasPunycode := Copy(Text, 1, 4) = 'xn--';
  if WasPunycode then
  begin
    { nothing behind it, or nothing but ASCII in it }
    if (Length(Text) = 4) or ((Length(Text) > 5) and (Text[Length(Text)] = '-')) then
    begin
      Include(Info.LabelErrors, TIdnaError.INVALID_ACE_LABEL);
      Exit(MarkBadACELabel(Text, Info));
    end;
    if not FromPunycode(SV(Text).Substr(4), S) then
    begin
      Include(Info.LabelErrors, TIdnaError.PUNYCODE);
      Exit(MarkBadACELabel(Text, Info));
    end;
    { and it must be what would have come out of it }
    if not IsNormalized(TNormalizer2.UTS46, SV(S)) or (Copy(S, 1, 4) = 'xn--') then
    begin
      Include(Info.LabelErrors, TIdnaError.INVALID_ACE_LABEL);
      Exit(MarkBadACELabel(Text, Info));
    end;
  end;
  { two dots in a row }
  if S = '' then
  begin
    Include(Info.LabelErrors, TIdnaError.EMPTY_LABEL);
    Exit(S);
  end;
  { where a hyphen may not be }
  if Copy(S, 3, 2) = '--' then Include(Info.LabelErrors, TIdnaError.HYPHEN_3_4);
  if S[1] = '-' then Include(Info.LabelErrors, TIdnaError.LEADING_HYPHEN);
  if S[Length(S)] = '-' then Include(Info.LabelErrors, TIdnaError.TRAILING_HYPHEN);
  HasJoiner := False;
  HasNonAscii := False;
  for I := 1 to Length(S) do
    { anything that may not be in a name }
    case S[I] of
      '.':
        begin
          Include(Info.LabelErrors, TIdnaError.LABEL_HAS_DOT);
          S[I] := #$FFFD;
        end;
      #$FFFD:
        begin
          Include(Info.LabelErrors, TIdnaError.DISALLOWED);
          HasNonAscii := True;
        end;
      #$200C, #$200D:
        begin
          HasJoiner := True;
          HasNonAscii := True;
        end;
    else
      if S[I] > #$7F then HasNonAscii := True;
    end;
  { it begins with a mark, which would go to the dot before it }
  I := 1;
  if IsMark(Next(S, I)) then
  begin
    Include(Info.LabelErrors, TIdnaError.LEADING_COMBINING_MARK);
    S := #$FFFD + Copy(S, I, MaxInt);
  end;
  { the other rules only make sense without the worst mistakes }
  if Info.LabelErrors * SevereErrors = [] then
  begin
    if (TIdnaOption.CHECK_BIDI in Info.Options) and (not Info.IsBiDi or Info.IsOkBiDi) then CheckLabelBiDi(S, Info);
    if (TIdnaOption.CHECK_CONTEXTJ in Info.Options) and HasJoiner and not IsLabelOkContextJ(S) then
      Include(Info.LabelErrors, TIdnaError.CONTEXTJ);
    { for the net: back to Punycode }
    if Info.ToASCII then
    begin
      if WasPunycode then S := Text
      else if HasNonAscii then
        if ToPunycode(SV(S), Encoded) then S := 'xn--' + Encoded
        { ICU has another way of saying this }
        else Include(Info.LabelErrors, TIdnaError.PUNYCODE);
      { 63 is as long as a label may be }
      if Length(S) > 63 then Include(Info.LabelErrors, TIdnaError.LABEL_TOO_LONG);
    end;
  end
  { it cannot be right, so it stays as it was written }
  else if WasPunycode then
  begin
    Include(Info.LabelErrors, TIdnaError.INVALID_ACE_LABEL);
    Exit(MarkBadACELabel(Text, Info));
  end;
  Result := S;
end;

function Process(const Name: TStringView16; Options: TIdnaOptions; ToASCII: Boolean; out Errors: TIdnaErrors): UnicodeString;
var Info: TInfo; Mapped: UnicodeString; I, First: SizeInt; IsASCII: Boolean;
begin
  Result := '';
  if Name.Empty then
  begin
    Errors := [TIdnaError.EMPTY_LABEL];
    Exit;
  end;
  Info.Options := Options;
  Info.ToASCII := ToASCII;
  Info.Errors := [];
  Info.LabelErrors := [];
  Info.IsBiDi := False;
  Info.IsOkBiDi := True;
  { capitals become small letters, and all that looks the same becomes the
    same }
  Mapped := Normalize(TNormalizer2.UTS46, Name);
  { half a pair of surrogates }
  I := 1;
  while I <= Length(Mapped) do
  begin
    if Ord(Mapped[I]) and $F800 = $D800 then
      if (Mapped[I] < #$DC00) and (I < Length(Mapped)) and (Ord(Mapped[I + 1]) and $FC00 = $DC00) then Inc(I)
      else Mapped[I] := #$FFFD;
    Inc(I);
  end;
  First := 1;
  { label by label }
  for I := 1 to Length(Mapped) + 1 do
    if (I > Length(Mapped)) or (Mapped[I] = '.') then
    begin
      { it may end with a dot }
      if (I <= Length(Mapped)) or (First = 1) or (First < I) then
        Result := Result + ProcessLabel(Copy(Mapped, First, I - First), Info);
      if I <= Length(Mapped) then Result := Result + '.';
      Info.Errors := Info.Errors + Info.LabelErrors;
      Info.LabelErrors := [];
      First := I + 1;
    end;
  { whether it goes from right to left is only known at the end }
  if Info.IsBiDi and not Info.IsOkBiDi and (Info.Errors * SevereErrors = []) then Include(Info.Errors, TIdnaError.BIDI);
  { 253 is as long as a name may be, without the dot at its end }
  if ToASCII and (Length(Result) >= 254) and ((Length(Result) > 254) or (Result[254] <> '.')) then
  begin
    IsASCII := True;
    for I := 1 to Length(Result) do
      if Result[I] > #$7F then IsASCII := False;
    if IsASCII then Include(Info.Errors, TIdnaError.DOMAIN_NAME_TOO_LONG);
  end;
  Errors := Info.Errors;
end;

function NameToASCII(const Name: TStringView16; Options: TIdnaOptions; out Errors: TIdnaErrors): UnicodeString;
begin
  Result := Process(Name, Options, True, Errors);
end;

function NameToUnicode(const Name: TStringView16; Options: TIdnaOptions; out Errors: TIdnaErrors): UnicodeString;
begin
  Result := Process(Name, Options, False, Errors);
end;

end.
