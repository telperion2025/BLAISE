{ characterdata - makes the table of blink.character: characterdata
  header-of-Chromium source-of-Chromium emoji-sequences emoji-zwj-sequences
  folder-for-the-table. tools/characters.sh fetches the files and starts it.
  After Chromium 150's third_party/blink/renderer/platform/text/
  character_property_data_generator.cc. Copyright 2016-2025 The Chromium
  Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.

  What a character is to Blink is in a table of two steps, like those of
  tools/icutables.pas: Index has the number of a block for each 64 characters.
  The bits of a value are those of blink.character.

  What is different here:
  - the pairs that may be a line's end are made with ICU's rules as they are
    here, which are Chromium's; the generator uses the ICU that it is built with. }
program characterdata;

{$mode delphi}{$H+}

uses SysUtils, Classes, icu.uchar, icu.uscript, icu.brkiter, base.strings.string_view;

const
  LastCode = $10FFFF;
  BlockSize = 64;
  CjkIdeographOrSymbol = 1; PotentialCustomElementNameChar = 2; BidiControl = 4; Hangul = 8;
  HanKerningShift = 4; SpacingShift = 8;
  { TEastAsianSpacingType }
  Narrow = 1; Conditional = 2; Wide = 3;
  FirstBreak = $21; LastBreak = $FF;

type
  TCodes = array of LongInt;

var
  Values: array[0..LastCode] of Word;
  Output_: TStringList;
  Header: string;

function ReadFile(const Name: string): string;
var S: TFileStream;
begin
  S := TFileStream.Create(Name, fmOpenRead);
  try
    SetLength(Result, S.Size);
    if S.Size > 0 then S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

{ the numbers and characters between the braces behind Name }
function List(const Name: string): TCodes;
var P, Q: SizeInt; S, Item: string; Items: TStringList; I: SizeInt;
begin
  P := Pos(Name + ' ', StringReplace(Header, #10, ' ', [rfReplaceAll]));
  if P = 0 then raise Exception.Create('no ' + Name);
  P := Pos('{', Header, P) + 1;
  Q := Pos('}', Header, P);
  S := '';
  { without the comments }
  while P < Q do
  begin
    if Copy(Header, P, 2) = '//' then P := Pos(#10, Header, P);
    S := S + Header[P];
    Inc(P);
  end;
  Items := TStringList.Create;
  try
    Items.Text := StringReplace(S, ',', #10, [rfReplaceAll]);
    Result := nil;
    for I := 0 to Items.Count - 1 do
    begin
      Item := Trim(Items[I]);
      if Item = '' then Continue;
      if Item[1] = '''' then Insert(Ord(Item[2]), Result, Length(Result))
      else Insert(StrToInt(Item), Result, Length(Result));
    end;
  finally
    Items.Free;
  end;
end;

procedure SetBit(const Name: string; HasArray: Boolean; Bit: Word);
var L: TCodes; I, C: LongInt;
begin
  L := List(Name + 'Ranges');
  for I := 0 to High(L) div 2 do
    for C := L[2 * I] to L[2 * I + 1] do Values[C] := Values[C] or Bit;
  if not HasArray then Exit;
  L := List(Name + 'Array');
  for C in L do Values[C] := Values[C] or Bit;
end;

{ the pictures that are part of a sequence of Kind }
procedure SetEmoji(const FileName, Kind: string);
var Lines, Codes: TStringList; I, J, P, C: LongInt; S: string;
begin
  Lines := TStringList.Create;
  Codes := TStringList.Create;
  try
    Lines.LoadFromFile(FileName);
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      P := Pos('#', S);
      if P > 0 then S := Copy(S, 1, P - 1);
      P := Pos(';', S);
      if (P = 0) or (Pos(Kind, S) = 0) then Continue;
      Codes.DelimitedText := Trim(Copy(S, 1, P - 1));
      for J := 0 to Codes.Count - 1 do
      begin
        C := StrToInt('$' + Codes[J]);
        if u_hasBinaryProperty(C, TBinaryProperty.ExtendedPictographic) then
          Values[C] := Values[C] or CjkIdeographOrSymbol;
      end;
    end;
  finally
    Codes.Free;
    Lines.Free;
  end;
end;

{ one of THanKerningCharType, or 0 }
function HanKerning(C: LongInt): Word;
var Cjk: Boolean; Category: TCharCategory;
begin
  Cjk := (ublock_getCode(C) = UBLOCK_CJK_SYMBOLS_AND_PUNCTUATION) or
    (u_eastAsianWidth(C) = TEastAsianWidth.Fullwidth);
  Category := u_charType(C);
  if Category = TCharCategory.StartPunctuation then
    if Cjk then Exit(1) else Exit(4);
  if Category = TCharCategory.EndPunctuation then
    if Cjk then Exit(2) else Exit(5);
  case C of
    $2018, $201C: Result := 9;
    $2019, $201D: Result := 10;
    $3000, $B7, $2027, $30FB: Result := 3;
    $3001, $3002, $FF0C, $FF0E: Result := 6;
    $FF1A: Result := 7;
    $FF1B: Result := 8;
    else Result := 0;
  end;
end;

function Spacing(C: LongInt): Word;
const
  Scripts: array[0..8] of UScriptCode = (USCRIPT_BOPOMOFO, USCRIPT_HAN, USCRIPT_HANGUL, USCRIPT_HIRAGANA,
    USCRIPT_KATAKANA, USCRIPT_KHITAN_SMALL_SCRIPT, USCRIPT_NUSHU, USCRIPT_TANGUT, USCRIPT_YI);
var
  Category: TCharCategory; Width: TEastAsianWidth; S: UScriptCode; Ideograph: Boolean;
begin
  Category := u_charType(C);
  if Category = TCharCategory.Unassigned then Exit(0);
  Width := u_eastAsianWidth(C);
  Ideograph := False;
  for S in Scripts do
    if (uscript_getScript(C) = S) or
      ((Width <> TEastAsianWidth.Narrow) and (Width <> TEastAsianWidth.Neutral) and uscript_hasScript(C, S)) then
      Ideograph := True;
  if (Width = TEastAsianWidth.Halfwidth) or (Category in [TCharCategory.DashPunctuation,
    TCharCategory.StartPunctuation, TCharCategory.EndPunctuation, TCharCategory.ConnectorPunctuation,
    TCharCategory.OtherPunctuation, TCharCategory.InitialPunctuation, TCharCategory.FinalPunctuation,
    TCharCategory.OtherNumber, TCharCategory.MathSymbol, TCharCategory.CurrencySymbol, TCharCategory.OtherSymbol])
    then Ideograph := False;
  if C = $3013 then Ideograph := True;
  if Ideograph then Exit(Wide);
  Result := 0;
  if Width in [TEastAsianWidth.Fullwidth, TEastAsianWidth.Halfwidth, TEastAsianWidth.Wide] then Exit;
  case Category of
    TCharCategory.OtherPunctuation:
      case C of
        $22, $27, $2A, $2F, $B7, $2020, $2021, $2026: ;
        else Result := Conditional;
      end;
    TCharCategory.UppercaseLetter..TCharCategory.DecimalDigitNumber: Result := Narrow;
    else ;
  end;
end;

procedure WriteWords(const Name, TypeName: string; const W: TCodes);
var I: SizeInt; Line, S: string;
begin
  Output_.Add(Format('  %s: array[0..%d] of %s = (', [Name, High(W), TypeName]));
  Line := '   ';
  for I := 0 to High(W) do
  begin
    S := ' ' + IntToStr(LongWord(W[I]));
    if I < High(W) then S := S + ',';
    if Length(Line) + Length(S) > 118 then
    begin
      Output_.Add(Line);
      Line := '   ';
    end;
    Line := Line + S;
  end;
  Output_.Add(Line + ');');
end;

procedure WriteValues;
var Index, Blocks: TCodes; C, B, I: LongInt; Same: Boolean;
begin
  Index := nil;
  Blocks := nil;
  C := 0;
  while C <= LastCode do
  begin
    B := 0;
    Same := False;
    while B < Length(Blocks) div BlockSize do
    begin
      Same := True;
      for I := 0 to BlockSize - 1 do
        if Blocks[B * BlockSize + I] <> Values[C + I] then
        begin
          Same := False;
          Break;
        end;
      if Same then Break;
      Inc(B);
    end;
    if not Same then
      for I := 0 to BlockSize - 1 do Insert(Values[C + I], Blocks, Length(Blocks));
    Insert(B, Index, Length(Index));
    Inc(C, BlockSize);
  end;
  WriteWords('CharacterIndex', 'Word', Index);
  WriteWords('CharacterValues', 'Word', Blocks);
end;

{ the character in the upper half and the selector in the lower one }
procedure WriteSequences(const Source: string);
var L: TCodes; P, Q: SizeInt; S: string;
begin
  L := nil;
  P := Pos('{\U', Source);
  while P > 0 do
  begin
    Q := Pos('}', Source, P);
    S := Copy(Source, P + 1, Q - P - 1);
    { ICU reads eight digits. Characters beyond U+FFFF have nine here, so that
      Chromium does not know their sequences either }
    if Length(S) = 20 then
      Insert(StrToInt('$' + Copy(S, 7, 4) + Copy(S, 17, 4)), L, Length(L));
    P := Pos('{\U', Source, Q);
  end;
  for Q := 1 to High(L) do
  begin
    P := Q;
    while (P > 0) and (LongWord(L[P - 1]) > LongWord(L[P])) do
    begin
      L[P] := L[P] xor L[P - 1];
      L[P - 1] := L[P] xor L[P - 1];
      L[P] := L[P] xor L[P - 1];
      Dec(P);
    end;
  end;
  WriteWords('StandardizedVariationSequences', 'LongWord', L);
end;

{ may a line end between A and B }
function PairMayBreak(It: TBreakIterator; A, B: LongInt): Boolean;
var S: UnicodeString;

  { what is put over the rules, the last one that speaks of the pair first }
  function OfAscii(out Break_: Boolean): Boolean;
  begin
    Result := True;
    Break_ := False;
    case Chr(A) of
      '$', '''', '(', '/', '0'..'9', '<', '@', 'A'..'Z', '[', '^'..'`', 'a'..'z', '{', #$7F: Exit;
      else ;
    end;
    case Chr(B) of
      ')', ',', '.', '/', ':', ';', '?', ']', '}', '!': Exit;
      '0'..'9', '$': if A = Ord('-') then Exit;
      '"', '''': if A = Ord('?') then Exit;
      else ;
    end;
    Break_ := (A = Ord('?')) or (A = Ord('-')) or (Chr(B) in ['(', '<', '[', '{']);
  end;

begin
  if (A < $80) and (B < $80) and OfAscii(Result) then Exit;
  S := WideChar(A) + WideChar(B);
  It.SetText(SV(S));
  Result := It.IsBoundary(1);
end;

procedure WriteBreaks;
const Row = (LastBreak - FirstBreak + 8) div 8;
var It: TBreakIterator; A, B, I: LongInt; L: TCodes;
begin
  L := nil;
  SetLength(L, (LastBreak - FirstBreak + 1) * Row);
  It := TBreakIterator.Create(LineBreakRules('en', TLineBreakStrictness.Default));
  try
    for A := FirstBreak to LastBreak do
      for B := FirstBreak to LastBreak do
        if PairMayBreak(It, A, B) then
        begin
          I := (A - FirstBreak) * Row + (B - FirstBreak) div 8;
          L[I] := L[I] or (1 shl ((B - FirstBreak) mod 8));
        end;
  finally
    It.Free;
  end;
  WriteWords('FastLineBreaks', 'Byte', L);
end;

var
  C: LongInt;
begin
  if ParamCount <> 5 then
  begin
    WriteLn(ErrOutput, 'usage: characterdata header source emoji-sequences emoji-zwj-sequences folder');
    Halt(1);
  end;
  Header := ReadFile(ParamStr(1));
  Output_ := TStringList.Create;
  for C := 0 to LastCode do
  begin
    Values[C] := HanKerning(C) shl HanKerningShift or Spacing(C) shl SpacingShift;
    if u_hasBinaryProperty(C, TBinaryProperty.EmojiPresentation) then
      Values[C] := Values[C] or CjkIdeographOrSymbol;
  end;
  SetEmoji(ParamStr(3), 'RGI_Emoji_Modifier_Sequence');
  SetEmoji(ParamStr(4), 'RGI_Emoji_ZWJ_Sequence');
  SetBit('kIsCjkIdeographOrSymbol', True, CjkIdeographOrSymbol);
  SetBit('kIsPotentialCustomElementNameChar', True, PotentialCustomElementNameChar);
  SetBit('kIsBidiControl', True, BidiControl);
  SetBit('kIsHangul', False, Hangul);
  Output_.Add('{ Made by tools/characters.sh - do not edit. }');
  Output_.Add('const');
  WriteValues;
  WriteSequences(ReadFile(ParamStr(2)));
  WriteBreaks;
  Output_.SaveToFile(ParamStr(5) + '/blink.character_data.inc');
end.
