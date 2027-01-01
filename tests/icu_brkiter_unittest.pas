{ icu_brkiter_unittest - tests of icu.brkiter. These are not ICU's own tests:
  each kind of rules divides 5000 texts of letters from many scripts, and words
  and lines are found in 16000 texts of Thai, Lao, Burmese and Khmer words, and
  what comes out must have the CRC that ICU 78.3 itself gives with Chromium's
  data. Unicode's own test files are run by tests/unicode.sh.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit icu_brkiter_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.string_view, zlib.zutil, icu.brkiter, blaise.testing;

{ many numbers, of which only a checksum is compared }
type
  TNumbers = record
    A: array of LongInt;
    N: SizeInt;
    procedure Add(X: LongInt);
    function Crc: string;
  end;

procedure TNumbers.Add(X: LongInt);
begin
  { grows quickly, as there are a great many }
  if N = Length(A) then SetLength(A, 1024 + 2 * N);
  { the lowest byte first on all machines }
  A[N] := NtoLE(X);
  Inc(N);
end;

function TNumbers.Crc: string;
begin
  Result := IntToHex(crc32(0, PByte(A), N * SizeOf(LongInt)), 8);
end;

{ always the same random numbers, as the original had the same texts }
var
  Seed: LongWord;

function Next(N: LongWord): LongWord;
begin
  {$push}{$Q-}{$R-}
  Seed := LongWord(Seed * 1103515245 + 12345);
  {$pop}
  Result := Seed shr 8 mod N;
end;

{ all that the iterator has to say of the text }
procedure AskAll(B: TBreakIterator; const S: UnicodeString; var V: TNumbers);
var I: SizeInt;
begin
  B.SetText(SV(S));
  { all places from the front, and why the text may be cut there }
  I := B.First;
  while I <> UBRK_DONE do
  begin
    V.Add(I);
    V.Add(B.GetRuleStatus);
    I := B.Next;
  end;
  { the nearest places before and behind each character, also beyond the ends }
  for I := -1 to Length(S) + 1 do
  begin
    V.Add(B.Following(I));
    V.Add(B.Current);
    V.Add(B.Preceding(I));
    V.Add(B.Current);
    V.Add(Ord(B.IsBoundary(I)));
    V.Add(B.Current);
  end;
  { and backwards from the end }
  V.Add(B.Last);
  V.Add(B.Previous);
end;

{ letters of 34 scripts and kinds, mixed }
procedure RandomTexts;
const
  { from where, and how many }
  Letters: array[0..33, 0..1] of LongWord = (($20, 95), ($41, 58), ($30, 10), (9, 5), ($A0, 96), ($300, 112),
    ($3B1, 25), ($400, 96), ($5D0, 27), ($620, 74), ($900, 128), ($980, 128), ($1100, 256), ($AC00, 600), ($2010, 96),
    ($2070, 64), ($20A0, 32), ($2100, 80), ($2600, 256), ($1F1E6, 26), ($1F3F0, 16), ($1F466, 40), ($1F600, 80),
    ($FE00, 16), ($FF00, 96), ($1B05, 80), ($11000, 120), ($D800, 2048), ($E0020, 96), ($200B, 5), ($3000, 64),
    ($3040, 192), ($4E00, 300), ($20000, 100));
  { one checksum for each kind of rules }
  Wanted: array[TBreakRules] of string = ('324E9B14', '449E992B', '8964E910', 'CFAC830B', '0A98267B', '11FAE318',
    'DFB403E1',
    '90E6315E', '1366874F');
var
  Rules: TBreakRules; B: TBreakIterator; V: TNumbers; S: UnicodeString; T, I, N, G: SizeInt; C: LongWord;
begin
  Seed := 1;
  for Rules in TBreakRules do
  begin
    B := TBreakIterator.Create(Rules);
    V := Default(TNumbers);
    for T := 1 to 5000 do
    begin
      S := '';
      N := 1 + Next(40);
      G := 0;
      for I := 0 to N - 1 do
      begin
        { stays with the same script most of the time }
        if (I = 0) or (Next(3) = 0) then
          repeat
            G := Next(34);
            { words of Chinese and Japanese need the dictionary that is missing }
          until (Rules <> TBreakRules.Word) or (G < 30);
        C := Letters[G, 0] + Next(Letters[G, 1]);
        { one code unit or two }
        if C <= $FFFF then S := S + WideChar(C)
        else S := S + WideChar($D7C0 + C shr 10) + WideChar($DC00 + C and $3FF);
      end;
      AskAll(B, S, V);
    end;
    EXPECT_EQ(Wanted[Rules], V.Crc, 'rules ' + IntToStr(Ord(Rules)));
    B.Free;
  end;
end;

{ languages that write without spaces, so the words must be known }
procedure Dictionaries;
const
  { 40 words of each dictionary, in hexadecimal }
  Words: array[0..3] of RawByteString = (
      '0E170E230E2B0E14 0E2A0E490E2D0E21 0E2A0E150E35 0E090E010E320E08 0E1E0E25 0E2B0E220E01 ' +
      '0E230E360E490E07 0E2B0E380E07 0E2A0E350E14 0E020E480E320E21 0E2B0E220E310E19 0E010E250E2D0E19 ' +
      '0E420E1B0E250E35 0E230E320E15 0E170E480E320E19 0E2A0E200E320E27 0E160E490E270E22 0E140E380E480E22 ' +
      '0E400E1B0E230E22 0E230E320E280E35 0E2A0E010E380E13 0E420E1B0E010E33 0E410E080E070E230E390E1B ' +
      '0E2D0E310E130E110E30 0E190E200E320E250E310E22 0E1E0E340E250E360E01 0E190E230E340E280E270E23 ' +
      '0E440E2D0E2D0E2D0E2A 0E2D0E230E230E160E010E230E300E270E35 0E010E230E300E400E2A0E350E220E19 ' +
      '0E040E320E400E1A0E230E230E32 0E190E340E220E320E22 0E020E190E340E290E100E200E320E150E32 ' +
      '0E250E330E410E020E490E07 0E010E320E0D0E080E190E1A0E380E230E35 0E220E350E220E270E19 ' +
      '0E400E2D0E400E220E480E190E150E4C 0E2D0E200E340E0A0E340E15 0E400E070E350E480E220E2B0E39 ' +
      '0E2D0E310E010E290E230E420E2A0E200E13',
      '0EC10EAB0E99 0EAD0EB90EC8 0E8D0EC80EB3 0EA70EC80EB2 0E8A0EB00E990EB5 0E820EB00EC10EA1 ' +
      '0E940EA30EB50EA1 0EC00E970E94 0E9A0EB10EC90E99 0E9C0EB50E81 0EAD0EB30EA10EB2 0EC20EAD0EC8 ' +
      '0EA10EB20E950EB8 0EAB0EBC0EBB0E81 0EC00E9B0EC8 0EAA0EB80EC90E8D 0EC10EA70EC80E99 0EA50EC90EB20EA7 ' +
      '0EC00EAD0E810EB2 0EC20E810E87 0EAB0EB10EC80E99 0EC10EDC0EC8 0E9B0EB00EA50EB00EAA0EB00E950EB40E81 ' +
      '0EA50EB90E810EAB0EBB0EA70EAA0EB20EA7 0E810EB20E990EAE0EB10E9A0EC30E8A0EC9 ' +
      '0E9E0EB20EAB0EB80E8D0EB80E94 0EC40EAA0E8D0EB00EAA0EB20E94 0E950EBB0E810E950EB20E94 ' +
      '0EA50EB10E870EA50EB20E94 0EC00EAD0E810EBB0EA70E940ECD 0EC20E810EAA0EB30E9E0EB5 ' +
      '0EC10EAD0E940EC10EA50E94 0E880EB00EC10E880EC90E87 0E9A0EB10E990E940EB20E990EC30E88 ' +
      '0EC20E840EA70EB40EAA0EB20E99 0E9D0EB20E950EB50E99 0E9E0EB90E940E940EB50E87 0E8A0EB20EC20E9F0E99 ' +
      '0E820EB50EC90EC00E9C0EB40EC90E87 0EC00E820EB70EC80EAD0E99',
      '10211006103D1031 101B103E101A103A 1002102F 1016102F101E103A 100110361037 10191031101B101A ' +
      '1006102F1036 1000102C1038 1015100A1010103A 1019103E102F101C 1019103B103E 1005101C101A103A ' +
      '1000103C10361006 101F1015103A 101F10311037 1000103C103D1031 1018102D1010103A 10251015101B102C ' +
      '101E102F1010103A 1015103C10321037 101E1004102D102F 10141031101B102C 101E1009103A1007102C101C102E ' +
      '1014102C1038100A1031102C1004103A1038 1000103C1000103A101E102C1038 1016102D102F1004103A ' +
      '10001015103A101C103110381015102B1038 1001103D1015103A101C1000103A 10051015103A101E102E1038 ' +
      '10211015103C1005103A10011036 101E10321015101C102F1015103A 1000103B1031102C1000103A10011000103A ' +
      '1010103D1014103A10381011102D102F1038 101B102F1015103A10161019103A1038 ' +
      '1015103B103610371014103E10361037 1021101B1000103A101E10311005102C 10151014103A10381000103C103D ' +
      '100810311038101D101A103A101E100A103A 1000103C1031102C1000103A101E100A103A ' +
      '1019100A103A10381015102F1015103A',
      '179A179B17C41780 179B17D2179417BE 178F17C01793 179C17C1179A17B7 179C17C1178517B6 17A21792179817CC ' +
      '179D17B8178F179B 178817BA1780 17B11787178F17B8 179817C8179117C8 179F17D2179A17C7 179617C7 ' +
      '179A179017B6 17A017B617A017C5 179817A017B9179F 179A179317C4179B 179A17C617A017C2 178017B71780 ' +
      '179F17C1179A 179A179C17B7179B 178017C61796178F 179C17C11780 179F17D2179617C3178A17BE1798 ' +
      '179F17C11796179F179317D21790179C17C8 17A017911799178017D0178E17D2178E ' +
      '178617D2179B17C0178F17B1178017B6179F 178117BC1785179417A117BC1785 17A017B6178F17CB179417B6178917CB ' +
      '179F17D2179B17B91780178217D2179A17C3 179417D2179A17B61780178A17A017BE1799 179A17BD1798179A17B9178F ' +
      '1796179617B6178017CB1796179617B61793 17A2179817C4178017D21781 1796179317D2179B17BC178F ' +
      '179F17D2178A17B8179017B6 17A217B617A017B7179317A017C41785 1794178417D2179C17B91780 ' +
      '17AC179417D2179A179C178F17D2178F17B7 179B17C417801782179A17BB 178017B6179B17CB178217D2179317B6');
  Letters: array[0..3, 0..1] of LongWord = (($E01, 91), ($E81, 95), ($1000, 160), ($1780, 106));
  { what else could stand between the words }
  Others: array[0..13] of Word = (Ord(' '), Ord('a'), Ord('1'), $200D, $200C, $300, $E01, $E81, $1019, $1780, $E2F,
    $E46,
    Ord('.'), 10);
  Wanted: array[0..3] of string = ('648CCF55', '1A03798B', 'C2BFD7F1', '5F585F53');
var
  Kind, T, I, J: SizeInt; Q: LongWord; ByWord, ByLine: TBreakIterator; V: TNumbers; S, W: UnicodeString;
  Hex: TStringArray; List: array of UnicodeString;
begin
  Seed := 1;
  ByWord := TBreakIterator.Create(TBreakRules.Word);
  ByLine := TBreakIterator.Create(TBreakRules.LineNormal);
  for Kind := 0 to 3 do
  begin
    { the words from their numbers }
    Hex := string(Words[Kind]).Split([' ']);
    List := nil;
    SetLength(List, Length(Hex));
    for I := 0 to High(Hex) do
      for J := 0 to Length(Hex[I]) div 4 - 1 do
        List[I] := List[I] + WideChar(StrToInt('$' + Copy(Hex[I], 4 * J + 1, 4)));
    V := Default(TNumbers);
    for T := 1 to 4000 do
    begin
      S := '';
      for I := 0 to Next(25) do
      begin
        { mostly words, sometimes a letter alone, and seldom something else }
        Q := Next(12);
        if Q < 8 then W := List[Next(Length(List))]
        else if Q < 11 then W := WideChar(Letters[Kind, 0] + Next(Letters[Kind, 1]))
        else W := WideChar(Others[Next(14)]);
        S := S + W;
      end;
      AskAll(ByWord, S, V);
      AskAll(ByLine, S, V);
    end;
    EXPECT_EQ(Wanted[Kind], V.Crc, 'language ' + IntToStr(Kind));
  end;
  ByWord.Free;
  ByLine.Free;
end;

{ which rules belong to a language, and to how strict the page wants them }
procedure Languages;
begin
  EXPECT_TRUE(LineBreakRules('en', TLineBreakStrictness.Default) = TBreakRules.LineNormal);
  EXPECT_TRUE(LineBreakRules('ja', TLineBreakStrictness.Default) = TBreakRules.LineNormal);
  EXPECT_TRUE(LineBreakRules('zh-Hant', TLineBreakStrictness.Default) = TBreakRules.LineNormalCj);
  EXPECT_TRUE(LineBreakRules('ja', TLineBreakStrictness.Loose) = TBreakRules.LineLooseCj);
  EXPECT_TRUE(LineBreakRules('de', TLineBreakStrictness.Loose) = TBreakRules.LineLoose);
  EXPECT_TRUE(LineBreakRules('KO-KR', TLineBreakStrictness.Normal) = TBreakRules.LineNormalCj);
  EXPECT_TRUE(LineBreakRules('ja', TLineBreakStrictness.Strict) = TBreakRules.Line);
  EXPECT_TRUE(SentenceBreakRules('el-GR') = TBreakRules.SentenceEl);
  EXPECT_TRUE(SentenceBreakRules('') = TBreakRules.Sentence);
end;

procedure RegisterTests;
begin
  TEST('IcuBrkiterTest', 'RandomTexts', RandomTexts);
  TEST('IcuBrkiterTest', 'Dictionaries', Dictionaries);
  TEST('IcuBrkiterTest', 'Languages', Languages);
end;

end.
