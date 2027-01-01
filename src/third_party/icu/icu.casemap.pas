{ icu.casemap - upper and lower case of texts. Pascal version of casemap.h,
  edits.h and ustrcase.cpp of ICU 78.3. Copyright (c) 1991 and later Unicode,
  Inc.; Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
  THIRD-PARTY.md.

  What is different here: the result is a string of its own, not a buffer of
  the caller's. TEdits is a plain list of what was changed, not a compressed
  one, and has only what Chromium asks for. }
unit icu.casemap;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses base.strings.string_view;

type
  { a stretch of the old text, and how long it is in the new one. Stretches
    without a change are as long as they can be, the others are one character of
    the old text }
  TEdit = record
    OldLength, NewLength: SizeInt;
    Changed: Boolean;
  end;

  PEdits = ^TEdits;
  TEdits = record
  private
    FItems: array of TEdit;
    FCount, FChanges: SizeInt;
    function GetItem(I: SizeInt): TEdit;
    procedure Append(OldLength, NewLength: SizeInt; Changed: Boolean);
  public
    class operator Initialize(var X: TEdits);
    procedure Reset;
    procedure AddUnchanged(Length: SizeInt);
    procedure AddReplace(OldLength, NewLength: SizeInt);
    function HasChanges: Boolean;
    property Count: SizeInt read FCount;
    property Items[I: SizeInt]: TEdit read GetItem; default;
  end;

{ Locale is a language, such as tr or tr-TR; '' is for no language in particular }
function CaseMapToLower(const Locale: RawByteString; const S: TStringView16; Edits: PEdits = nil): UnicodeString;
function CaseMapToUpper(const Locale: RawByteString; const S: TStringView16; Edits: PEdits = nil): UnicodeString;
{ The first letter of each word becomes a capital, the others stay as they are;
  that is ICU's toTitle with U_TITLECASE_NO_LOWERCASE }
function CaseMapToTitle(const Locale: RawByteString; const S: TStringView16; Edits: PEdits = nil): UnicodeString;
{ to compare texts without regard to upper and lower case }
function CaseMapFold(const S: TStringView16; Edits: PEdits = nil): UnicodeString;

implementation

uses base.strings.utf_string_conversion_utils, icu.brkiter, icu.uchar, icu.ucase;

const
{$I icu.casemap_greek.inc}

{ ------------------------------------------------------------ TEdits --- }

class operator TEdits.Initialize(var X: TEdits);
begin
  X.FCount := 0;
  X.FChanges := 0;
end;

procedure TEdits.Reset;
begin
  FCount := 0;
  FChanges := 0;
end;

function TEdits.GetItem(I: SizeInt): TEdit;
begin
  Assert((I >= 0) and (I < FCount));
  Result := FItems[I];
end;

procedure TEdits.Append(OldLength, NewLength: SizeInt; Changed: Boolean);
begin
  if FCount = Length(FItems) then SetLength(FItems, 16 + 2 * FCount);
  FItems[FCount].OldLength := OldLength;
  FItems[FCount].NewLength := NewLength;
  FItems[FCount].Changed := Changed;
  Inc(FCount);
end;

procedure TEdits.AddUnchanged(Length: SizeInt);
begin
  if Length <= 0 then Exit;
  { one long stretch where nothing changes }
  if (FCount > 0) and not FItems[FCount - 1].Changed then
  begin
    Inc(FItems[FCount - 1].OldLength, Length);
    Inc(FItems[FCount - 1].NewLength, Length);
  end
  else
    Append(Length, Length, False);
end;

procedure TEdits.AddReplace(OldLength, NewLength: SizeInt);
begin
  { nothing came from nothing }
  if (OldLength = 0) and (NewLength = 0) then Exit;
  Inc(FChanges);
  Append(OldLength, NewLength, True);
end;

function TEdits.HasChanges: Boolean;
begin
  Result := FChanges <> 0;
end;

{ --------------------------------------------------------- the result --- }

type
  TOutput = record
    Text: UnicodeString;
    N: SizeInt;
    Edits: PEdits;
    constructor Create(Expected: SizeInt; AEdits: PEdits);
    procedure Need(Count: SizeInt);
    procedure Put(C: WideChar);
    procedure Unchanged(P: PWideChar; Length: SizeInt);
    { what one of the functions of icu.ucase gave for the character at P }
    procedure Mapped(M: UChar32; S, P: PWideChar; Length: SizeInt);
    function Finish: UnicodeString;
  end;

constructor TOutput.Create(Expected: SizeInt; AEdits: PEdits);
begin
  Text := '';
  SetLength(Text, Expected);
  N := 0;
  Edits := AEdits;
end;

procedure TOutput.Need(Count: SizeInt);
begin
  { room for more }
  if N + Count > Length(Text) then SetLength(Text, N + Count + Length(Text) shr 1 + 16);
end;

procedure TOutput.Put(C: WideChar);
begin
  Need(1);
  Inc(N);
  Text[N] := C;
end;

procedure TOutput.Unchanged(P: PWideChar; Length: SizeInt);
begin
  if Length <= 0 then Exit;
  Need(Length);
  { a stretch as it is }
  Move(P^, Text[N + 1], Length * SizeOf(WideChar));
  Inc(N, Length);
  if Edits <> nil then Edits.AddUnchanged(Length);
end;

procedure TOutput.Mapped(M: UChar32; S, P: PWideChar; Length: SizeInt);
var NewLength: SizeInt;
begin
  if M < 0 then
  begin
    { the character stays as it is }
    Unchanged(P, Length);
    Exit;
  end;
  if M <= UCASE_MAX_STRING_LENGTH then
  begin
    { a small number is the length of a text at S }
    NewLength := M;
    Need(NewLength);
    if NewLength > 0 then Move(S^, Text[N + 1], NewLength * SizeOf(WideChar));
  end
  else
  begin
    { anything else is the character itself }
    Need(2);
    NewLength := Utf16Write(M, @Text[N + 1]);
  end;
  Inc(N, NewLength);
  if Edits <> nil then Edits.AddReplace(Length, NewLength);
end;

function TOutput.Finish: UnicodeString;
begin
  SetLength(Text, N);
  Result := Text;
end;

{ ------------------------------------------------------- the mappings --- }

type
  TKind = (Lower, Upper, Fold);

function Convert(Kind: TKind; Locale: TCaseLocale; const S: TStringView16; Edits: PEdits): UnicodeString;
var
  Output: TOutput; Context: TCaseContext; I, Start, Limit, Plain: SizeInt; C, M: UChar32; Text, P: PWideChar;
begin
  if Edits <> nil then Edits.Reset;
  P := S.data;
  Limit := S.Len;
  Output := TOutput.Create(Limit, Edits);
  Context := Default(TCaseContext);
  { some letters depend on what is around them }
  Context.P := P;
  Context.Limit := Limit;
  { what is before Plain is written }
  Plain := 0;
  I := 0;
  while I < Limit do
  begin
    Start := I;
    C := U16Next(P, I, Limit);
    { the language makes a difference only to i, I and J of these }
    if (C < $80) and (Locale = TCaseLocale.Root) then
    begin
      { below 0: it stays as it is }
      M := not C;
      if Kind = TKind.Upper then
      begin
        if (C >= Ord('a')) and (C <= Ord('z')) then M := C - 32;
      end
      else if (C >= Ord('A')) and (C <= Ord('Z')) then M := C + 32;
    end
    else
    begin
      { with a language, or beyond ASCII: from the tables }
      Context.CpStart := Start;
      Context.CpLimit := I;
      case Kind of
        TKind.Lower: M := ucase_toFullLower(C, @Context, Text, Locale);
        TKind.Upper: M := ucase_toFullUpper(C, @Context, Text, Locale);
      else
        M := ucase_toFullFolding(C, Text);
      end;
    end;
    if M >= 0 then
    begin
      { what is before it, and then the new letter }
      Output.Unchanged(P + Plain, Start - Plain);
      Output.Mapped(M, Text, P + Start, I - Start);
      Plain := I;
    end;
  end;
  { the rest }
  Output.Unchanged(P + Plain, Limit - Plain);
  Result := Output.Finish;
end;

{ In Greek capital letters have no accents; but two dots stay, and come to an i
  or u behind a vowel that has lost its accent, as they are not one sound }
function GreekToUpper(const S: TStringView16; Edits: PEdits): UnicodeString;
const
  { the letter without accents, and what it had }
  UPPER_MASK = $3FF;
  HAS_VOWEL = $1000;
  HAS_YPOGEGRAMMENI = $2000;
  HAS_ACCENT = $4000;
  HAS_DIALYTIKA = $8000;
  HAS_COMBINING_DIALYTIKA = $10000;
  HAS_OTHER_GREEK_DIACRITIC = $20000;
  HAS_VOWEL_AND_ACCENT = HAS_VOWEL or HAS_ACCENT;
  HAS_VOWEL_AND_ACCENT_AND_DIALYTIKA = HAS_VOWEL_AND_ACCENT or HAS_DIALYTIKA;
  HAS_EITHER_DIALYTIKA = HAS_DIALYTIKA or HAS_COMBINING_DIALYTIKA;
  AFTER_CASED = 1;
  AFTER_VOWEL_WITH_COMBINING_ACCENT = 2;
  AFTER_VOWEL_WITH_PRECOMPOSED_ACCENT = 4;

  function GetLetterData(C: UChar32): LongWord;
  begin
    case C of
      $370..$3FF: Result := data0370[C - $370];
      $1F00..$1FFF: Result := data1F00[C - $1F00];
      { the sign for ohm }
      $2126: Result := $3A9 or HAS_VOWEL;
    else
      Result := 0;
    end;
  end;

  function GetDiacriticData(C: UChar32): LongWord;
  begin
    case C of
      { varia, tonos or oxia, perispomeni, and three that can look like it }
      $300, $301, $342, $302, $303, $311: Result := HAS_ACCENT;
      { dialytika }
      $308: Result := HAS_COMBINING_DIALYTIKA;
      { dialytika with tonos }
      $344: Result := HAS_COMBINING_DIALYTIKA or HAS_ACCENT;
      { ypogegrammeni, the iota subscript }
      $345: Result := HAS_YPOGEGRAMMENI;
      { macron, breve, comma above, reversed comma above, koronis }
      $304, $306, $313, $314, $343: Result := HAS_OTHER_GREEK_DIACRITIC;
    else
      Result := 0;
    end;
  end;

  function IsFollowedByCasedLetter(I: SizeInt): Boolean;
  var C: UChar32;
  begin
    while I < S.Len do
    begin
      { marks between them do not count }
      C := U16Next(S.data, I, S.Len);
      if not u_hasBinaryProperty(C, TBinaryProperty.CaseIgnorable) then
        Exit(u_hasBinaryProperty(C, TBinaryProperty.Cased));
    end;
    Result := False;
  end;

var
  Output: TOutput; I, Next, I2, NewLength: SizeInt; C, M: UChar32; State, NextState, Data, Diacritic, Upper: LongWord;
  Iotas: LongInt; Precomposed, AddTonos, Change: Boolean; Text, P: PWideChar;
begin
  if Edits <> nil then Edits.Reset;
  P := S.data;
  Output := TOutput.Create(S.Len, Edits);
  State := 0;
  I := 0;
  while I < S.Len do
  begin
    { the letter, and all marks behind it }
    Next := I;
    C := U16Next(P, Next, S.Len);
    NextState := 0;
    { whether a letter with two cases was before it }
    if u_hasBinaryProperty(C, TBinaryProperty.CaseIgnorable) then NextState := State and AFTER_CASED
    else if u_hasBinaryProperty(C, TBinaryProperty.Cased) then NextState := AFTER_CASED;
    Data := GetLetterData(C);
    { not Greek: as in any other language }
    if Data = 0 then
    begin
      M := ucase_toFullUpper(C, nil, Text, TCaseLocale.Greek);
      Output.Mapped(M, Text, P + I, Next - I);
      I := Next;
      State := NextState;
      Continue;
    end;
    Upper := Data and UPPER_MASK;
    { only the last vowel of a longer row would need to be known before, and
      that does not occur }
    if (Data and HAS_VOWEL <> 0) and ((Upper = $399) or (Upper = $3A5)) then
      if State and AFTER_VOWEL_WITH_PRECOMPOSED_ACCENT <> 0 then Data := Data or HAS_DIALYTIKA
      else if State and AFTER_VOWEL_WITH_COMBINING_ACCENT <> 0 then Data := Data or HAS_COMBINING_DIALYTIKA;
    { each becomes a capital iota behind the letter }
    Iotas := Ord(Data and HAS_YPOGEGRAMMENI <> 0);
    Precomposed := Data and HAS_ACCENT <> 0;
    { the marks go, but what they were is kept }
    while Next < S.Len do
    begin
      Diacritic := GetDiacriticData(Ord(P[Next]));
      if Diacritic = 0 then Break;
      Data := Data or Diacritic;
      if Diacritic and HAS_YPOGEGRAMMENI <> 0 then Inc(Iotas);
      Inc(Next);
    end;
    { the next i or u may need two dots }
    if Data and HAS_VOWEL_AND_ACCENT_AND_DIALYTIKA = HAS_VOWEL_AND_ACCENT then
      if Precomposed then NextState := NextState or AFTER_VOWEL_WITH_PRECOMPOSED_ACCENT
      else NextState := NextState or AFTER_VOWEL_WITH_COMBINING_ACCENT;
    AddTonos := False;
    if (Upper = $397) and (Data and HAS_ACCENT <> 0) and (Iotas = 0) and (State and AFTER_CASED = 0) and
      not IsFollowedByCasedLetter(Next) then
    begin
      { the word for "or" keeps its accent }
      if Precomposed then Upper := $389 else AddTonos := True;
    end
    { there are capitals with two dots, for these two letters }
    else if Data and HAS_DIALYTIKA <> 0 then
    begin
      if Upper = $399 then
      begin
        Upper := $3AA;
        Data := Data and not HAS_EITHER_DIALYTIKA;
      end
      else if Upper = $3A5 then
      begin
        Upper := $3AB;
        Data := Data and not HAS_EITHER_DIALYTIKA;
      end;
    end;

    { is it any different from what is there? }
    Change := (Ord(P[I]) <> Upper) or (Iotas > 0);
    I2 := I + 1;
    if Data and HAS_EITHER_DIALYTIKA <> 0 then
    begin
      Change := Change or (I2 >= Next) or (P[I2] <> #$0308);
      Inc(I2);
    end;
    if AddTonos then
    begin
      Change := Change or (I2 >= Next) or (P[I2] <> #$0301);
      Inc(I2);
    end;
    { how long the new text is }
    NewLength := I2 - I + Iotas;
    if not Change and (NewLength = Next - I) then Output.Unchanged(P + I, NewLength)
    else
    begin
      if Edits <> nil then Edits.AddReplace(Next - I, NewLength);
      { the letter, the two dots, the accent, and the iotas }
      Output.Put(WideChar(Upper));
      if Data and HAS_EITHER_DIALYTIKA <> 0 then Output.Put(#$0308);
      if AddTonos then Output.Put(#$0301);
      for Iotas := Iotas downto 1 do Output.Put(#$0399);
    end;
    I := Next;
    State := NextState;
  end;
  Result := Output.Finish;
end;

function CaseMapToLower(const Locale: RawByteString; const S: TStringView16; Edits: PEdits): UnicodeString;
begin
  Result := Convert(TKind.Lower, ucase_getCaseLocale(Locale), S, Edits);
end;

function CaseMapToUpper(const Locale: RawByteString; const S: TStringView16; Edits: PEdits): UnicodeString;
var L: TCaseLocale;
begin
  L := ucase_getCaseLocale(Locale);
  { Greek capitals have rules of their own }
  if L = TCaseLocale.Greek then Result := GreekToUpper(S, Edits)
  else Result := Convert(TKind.Upper, L, S, Edits);
end;

{ what a word can begin with. Private characters are mostly letters or numbers;
  letters that only change others count if there are two cases of them }
function IsLetterNumberOrSign(C: UChar32): Boolean;
begin
  case u_charType(C) of
    TCharCategory.UppercaseLetter..TCharCategory.TitlecaseLetter, TCharCategory.OtherLetter,
    TCharCategory.DecimalDigitNumber..TCharCategory.OtherNumber, TCharCategory.PrivateUseChar,
    TCharCategory.MathSymbol..TCharCategory.OtherSymbol: Result := True;
    TCharCategory.ModifierLetter: Result := u_hasBinaryProperty(C, TBinaryProperty.Cased);
  else
    Result := False;
  end;
end;

function CaseMapToTitle(const Locale: RawByteString; const S: TStringView16; Edits: PEdits): UnicodeString;
const
  ACUTE = $301;
var
  Output: TOutput; P: PWideChar;

  { In Dutch ij is one letter, with accents on both or on neither. The I before
    Start is written; returns up to where the rest of the letter is }
  function DutchIJ(C: UChar32; Start, Limit: SizeInt): SizeInt;
  var I, J, Before, Behind: SizeInt; WithAcute, SmallJ: Boolean; C2: UChar32;
  begin
    Result := Start;
    I := Start + 1;
    { how many units before and behind the j stay }
    Before := 0;
    Behind := 0;
    WithAcute := C <> Ord('I');
    C2 := Ord(P[Start]);
    { the accent of the i }
    if not WithAcute and (C2 = ACUTE) then
    begin
      WithAcute := True;
      Before := 1;
      if I = Limit then Exit;
      C2 := Ord(P[I]);
      Inc(I);
    end;
    { no j: it is an ordinary i }
    if (C2 <> Ord('j')) and (C2 <> Ord('J')) then Exit;
    SmallJ := C2 = Ord('j');
    if not SmallJ then Inc(Before);
    { the j must have the same accent }
    if WithAcute then
    begin
      if (I = Limit) or (Ord(P[I]) <> ACUTE) then Exit;
      Inc(I);
      if SmallJ then Behind := 1 else Inc(Before);
    end;
    if I < Limit then
    begin
      { another mark, so it is not that letter }
      J := I;
      if IsMark(U16Next(P, J, Limit)) then Exit;
    end;
    { only a small j changes }
    Output.Unchanged(P + Start, Before);
    if SmallJ then
    begin
      Output.Put('J');
      if Edits <> nil then Edits.AddReplace(1, 1);
    end;
    Output.Unchanged(P + Start + Before + Ord(SmallJ), Behind);
    Result := I;
  end;

var
  L: TCaseLocale; Words: TBreakIterator; Context: TCaseContext; From, Limit, Start, I: SizeInt; C, M: UChar32;
  Text: PWideChar;
begin
  L := ucase_getCaseLocale(Locale);
  if Edits <> nil then Edits.Reset;
  P := S.Data;
  Output := TOutput.Create(S.Len, Edits);
  { some letters depend on what is around them }
  Context := Default(TCaseContext);
  Context.P := P;
  Context.Limit := S.Len;
  { where words begin and end }
  Words := TBreakIterator.Create(TBreakRules.Word);
  Words.SetText(S);
  From := 0;
  repeat
    Limit := Words.Next;
    if Limit = UBRK_DONE then Break;
    { past what is no letter, number or sign }
    I := From;
    repeat
      Start := I;
      if I = Limit then Break;
      C := U16Next(P, I, Limit);
    until IsLetterNumberOrSign(C);
    Output.Unchanged(P + From, Start - From);
    if Start < Limit then
    begin
      { the first letter becomes a capital }
      Context.CpStart := Start;
      Context.CpLimit := I;
      M := ucase_toFullTitle(C, @Context, Text, L);
      Output.Mapped(M, Text, P + Start, I - Start);
      if M < 0 then M := not M;
      { i, or i with an accent }
      if (Start + 1 < Limit) and (L = TCaseLocale.Dutch) and ((M = Ord('I')) or (M = $CD)) then
        I := DutchIJ(M, Start + 1, Limit);
      { the rest of the word }
      Output.Unchanged(P + I, Limit - I);
    end;
    From := Limit;
  until False;
  Words.Free;
  Result := Output.Finish;
end;

function CaseMapFold(const S: TStringView16; Edits: PEdits): UnicodeString;
begin
  Result := Convert(TKind.Fold, TCaseLocale.Root, S, Edits);
end;

end.
