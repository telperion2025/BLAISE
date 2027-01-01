{ icu_uchar_unittest - tests of icu.uchar, icu.uscript, icu.ucase and
  icu.casemap. These are not ICU's own tests: every character is asked, and
  what comes out must have the CRC that ICU 78.3 itself gives (of the last two properties: its file ppucd.txt). A CRC is that of
  the results as 32-bit numbers, the lowest byte first.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit icu_uchar_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, zlib.zutil, icu.uchar, icu.uscript, icu.ucase, icu.casemap, icu.normalizer2,
  blaise.testing;

{ many numbers, of which only a checksum is compared }
type
  TNumbers = record
    A: array of LongInt;
    N: SizeInt;
    procedure Add(X: LongInt);
    function Crc: string;
  end;
  { a question about one character }
  TProperty = function(C: LongInt): LongInt;

procedure TNumbers.Add(X: LongInt);
begin
  if N = Length(A) then SetLength(A, 1024 + 2 * N);
  { the lowest byte first on all machines }
  A[N] := NtoLE(X);
  Inc(N);
end;

function TNumbers.Crc: string;
begin
  Result := IntToHex(crc32(0, PByte(A), N * SizeOf(LongInt)), 8);
end;

{ asks for every character that there is, and compares the checksum }
procedure Check(const Name, Wanted: string; F: TProperty);
var V: TNumbers; C: LongInt;
begin
  V := Default(TNumbers);
  SetLength(V.A, $110000);
  for C := 0 to $10FFFF do V.Add(F(C));
  EXPECT_EQ(Wanted, V.Crc, Name);
end;

{ yes or no for each character }
procedure BinaryProperties;
const
  Wanted: array[TBinaryProperty] of string = (
    '5B7A70A0', '84AF9306', 'AD175819', '4F1DC513', '89E106D6', 'C26597E2', '7D4D3E17', '6EF43609',
    'FBF33602', '453711E2', 'F4C790AD', 'A8515CFF', 'D329F4DB', 'E5F463E1', 'D9088E88', '50403B02',
    'FC5E8DB3', '21A58AD6', '3A5FF1F1', 'ACCB13DB', '7609B42C', 'C971EB7A', '681D96AA', '4DAA25DA',
    '3C38F6B4', 'F8CBC19C', '07B4241B', '6EEC6041', '2E0B6CA9', 'A443B4FC');
var V: TNumbers; P: TBinaryProperty; C: LongInt;
begin
  for P in TBinaryProperty do
  begin
    V := Default(TNumbers);
    SetLength(V.A, $110000);
    for C := 0 to $10FFFF do V.Add(Ord(u_hasBinaryProperty(C, P)));
    EXPECT_EQ(Wanted[P], V.Crc, 'property ' + IntToStr(Ord(P)));
  end;
end;

{ from here on the functions only make a number of the answer }
function TheCharType(C: LongInt): LongInt;
begin
  Result := Ord(u_charType(C));
end;

function TheCharDirection(C: LongInt): LongInt;
begin
  Result := Ord(u_charDirection(C));
end;

function TheJoiningType(C: LongInt): LongInt;
begin
  Result := Ord(ubidi_getJoiningType(C));
end;

function TheLineBreak(C: LongInt): LongInt;
begin
  Result := Ord(u_lineBreak(C));
end;

function TheDecompositionType(C: LongInt): LongInt;
begin
  Result := Ord(u_decompositionType(C));
end;

function TheEastAsianWidth(C: LongInt): LongInt;
begin
  Result := Ord(u_eastAsianWidth(C));
end;

function TheBracketType(C: LongInt): LongInt;
begin
  Result := Ord(u_bidiPairedBracketType(C));
end;

function TheOrientation(C: LongInt): LongInt;
begin
  Result := Ord(u_verticalOrientation(C));
end;

function TheBlock(C: LongInt): LongInt;
begin
  Result := ublock_getCode(C);
end;

function TheCcc(C: LongInt): LongInt;
begin
  Result := GetCombiningClass(C);
end;

function TheMirror(C: LongInt): LongInt;
begin
  Result := u_charMirror(C);
end;

function TheBracket(C: LongInt): LongInt;
begin
  Result := u_getBidiPairedBracket(C);
end;

function TheIs(C: LongInt): LongInt;
begin
  Result := Ord(u_isalpha(C)) + 2 * Ord(u_isalnum(C)) + 4 * Ord(u_isupper(C)) + 8 * Ord(u_islower(C)) +
    16 * Ord(u_ispunct(C)) + 32 * Ord(u_isprint(C));
end;

function TheTolower(C: LongInt): LongInt;
begin
  Result := u_tolower(C);
end;

function TheToupper(C: LongInt): LongInt;
begin
  Result := u_toupper(C);
end;

function TheTotitle(C: LongInt): LongInt;
begin
  Result := u_totitle(C);
end;

function TheFoldCase(C: LongInt): LongInt;
begin
  Result := u_foldCase(C);
end;

function TheScript(C: LongInt): LongInt;
begin
  Result := uscript_getScript(C);
end;

{ what kind of character, which direction, where a line may end and so on }
procedure EnumeratedProperties;
begin
  Check('charType', 'A81270B1', TheCharType);
  Check('charDirection', '65EC87E8', TheCharDirection);
  Check('joiningType', '587BD114', TheJoiningType);
  Check('lineBreak', 'D6BFEE2C', TheLineBreak);
  Check('decompositionType', '7E1E1EC2', TheDecompositionType);
  Check('eastAsianWidth', 'A9A82541', TheEastAsianWidth);
  Check('bracketType', 'AA37FCA5', TheBracketType);
  Check('orientation', '4C9294FB', TheOrientation);
  Check('block', 'FF5F0151', TheBlock);
  Check('ccc', '7CF377D8', TheCcc);
end;

{ the mirror image, the other bracket, and is it a letter, a digit or a sign }
procedure Classes;
begin
  Check('mirror', 'F8C68B4E', TheMirror);
  Check('bracket', '2B22F173', TheBracket);
  Check('is', '0BFDE3F6', TheIs);
end;

{ small and capital letters, one for one }
procedure SimpleCase;
begin
  Check('tolower', '24A1594D', TheTolower);
  Check('toupper', '6D43BFC0', TheToupper);
  Check('totitle', '536194C6', TheTotitle);
  Check('foldCase', '886FACD7', TheFoldCase);
end;

{ the script of a character, or several for some }
procedure Scripts;
var V: TNumbers; C: LongInt; E: TArray<UScriptCode>; S: UScriptCode; Names: RawByteString;
begin
  Check('script', 'E6CB17BB', TheScript);
  V := Default(TNumbers);
  for C := 0 to $10FFFF do
  begin
    E := uscript_getScriptExtensions(C);
    V.Add(Length(E));
    for S in E do V.Add(S);
  end;
  { the names of all scripts, short and long }
  EXPECT_EQ('1FFEB5AE', V.Crc);
  Names := '';
  for C := 0 to 212 do Names := Names + uscript_getShortName(C) + ' ' + uscript_getName(C) + ';';
  EXPECT_EQ('D387AA9D', IntToHex(crc32(0, PByte(Names), Length(Names)), 8));
  EXPECT_EQ('', uscript_getName(213));
  EXPECT_EQ('', uscript_getShortName(-1));
  { this sign is used in both Japanese scripts }
  EXPECT_TRUE(uscript_hasScript($30FC, USCRIPT_KATAKANA));
  EXPECT_TRUE(uscript_hasScript($30FC, USCRIPT_HIRAGANA));
  EXPECT_FALSE(uscript_hasScript($30FC, USCRIPT_LATIN));
  EXPECT_TRUE(uscript_hasScript(Ord('A'), USCRIPT_LATIN));
end;

{ 20000 texts of characters that have rules of their own, for each language }
procedure WholeTexts;
{ letters whose capitals depend on their neighbours, the language, or are several letters }
const
  Letters: array[0..59] of Word = (Ord('I'), Ord('i'), Ord('J'), Ord('j'), $12E, $12F, $CC, $CD, $128, $130, $131, $307,
    $301, $323, $3A3, $3C3, $3C2, $391, $3B1, $3AC, $389, $397, $3B7, $3AE, $399, $3B9, $3CA, $390, $3CD, $308, $344,
    $345, $342, $1F80, $1FB3, $1F27, $2126, $587, $DF, $1E9E, $FB03, $149, $1C5, $1C6, Ord('a'), Ord('Z'), Ord(' '),
    Ord('.'), Ord(''''), Ord('-'), $AD, $D801, $DC00, $DC28, $10A0, $10D0, $13A0, $AB70, $5D0, $3042);
  { the languages with rules of their own, and one that only looks like Turkish }
  Locales: array[0..7] of string = ('', 'tr', 'az-AZ', 'lt', 'el', 'hy', 'nl', 'tra');
  { lower, upper, title, folded }
  Wanted: array[0..7, 0..3] of string = (
    ('E011D1A0', 'DEEA7832', 'B12DB9A2', '9711859D'),
    ('2AE858EE', '3587AADB', '2C6E27B7', ''),
    ('18B33980', 'D4B39831', '07739AE0', ''),
    ('1A665F5C', '7A5B4ADF', 'A8B89184', ''),
    ('2C2FA203', 'F0116DE4', '4B88019D', ''),
    ('A8811ACC', '7281C3D0', 'F647F1E2', ''),
    ('3EFD071E', 'D00B9527', '1C77FEFB', ''),
    ('6FE6F6D5', '27DE628B', '35F83726', ''));
var Seed: LongWord;

  { always the same random numbers, as the original had the same texts }
  function Next(N: LongWord): LongWord;
  begin
    {$push}{$Q-}{$R-}
    Seed := LongWord(Seed * 1103515245 + 12345);
    {$pop}
    Result := Seed shr 8 mod N;
  end;

  { language K, and M for small, capital, title or folded }
  procedure Check(K, M: LongInt);
  var T, I: LongInt; S, R: UnicodeString; C: WideChar; Edits: TEdits; V: TNumbers;
  begin
    V := Default(TNumbers);
    for T := 1 to 20000 do
    begin
      S := '';
      SetLength(S, 1 + Next(15));
      for I := 1 to Length(S) do
        { titles in Dutch have a rule for ij, with accents too }
        if (M <> 2) or (K <> 6) or (Next(2) = 0) then S[I] := WideChar(Letters[Next(60)])
        else if Next(6) < 4 then S[I] := WideChar(Letters[Next(4)])
        else S[I] := WideChar(Letters[7 + Next(6)]);
      case M of
        0: R := CaseMapToLower(Locales[K], SV(S), @Edits);
        1: R := CaseMapToUpper(Locales[K], SV(S), @Edits);
        2: R := CaseMapToTitle(Locales[K], SV(S), @Edits);
      else
        R := CaseMapFold(SV(S), @Edits);
      { what comes out, and which parts have changed }
      end;
      V.Add(Length(R));
      for C in R do V.Add(Ord(C));
      for I := 0 to Edits.Count - 1 do
      begin
        V.Add(Edits[I].OldLength);
        V.Add(Edits[I].NewLength);
        V.Add(Ord(Edits[I].Changed));
      end;
    end;
    EXPECT_EQ(Wanted[K, M], V.Crc, Locales[K] + ' ' + IntToStr(M));
  end;

var K: LongInt;
begin
  Seed := 1;
  for K := 0 to 7 do
  begin
    Check(K, 0);
    Check(K, 1);
    { folding does not depend on the language }
    if K = 0 then Check(K, 3);
  end;
  Seed := 1;
  for K := 0 to 7 do Check(K, 2);
end;

procedure RegisterTests;
begin
  TEST('IcuUcharTest', 'BinaryProperties', BinaryProperties);
  TEST('IcuUcharTest', 'EnumeratedProperties', EnumeratedProperties);
  TEST('IcuUcharTest', 'Classes', Classes);
  TEST('IcuUcharTest', 'SimpleCase', SimpleCase);
  TEST('IcuUcharTest', 'Scripts', Scripts);
  TEST('IcuUcharTest', 'WholeTexts', WholeTexts);
end;

end.
