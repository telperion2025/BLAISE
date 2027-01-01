{ icu_ubidi_unittest - tests of icu.ubidi. These are not ICU's own tests: 80000
  texts of characters of all classes are laid out, and what comes out must have
  the CRC that ICU 78.3 itself gives. Unicode's own test files are run by
  tests/unicode.sh.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit icu_ubidi_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.string_view, zlib.zutil, icu.ubidi, blaise.testing;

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

{ texts that run in both directions at once }
procedure RandomTexts;
const
  { letters of both directions, digits, signs, brackets and the codes that
    change the direction }
  Letters: array[0..59] of Word = (Ord('a'), Ord('b'), $5D0, $5D1, $627, $628, Ord('1'), Ord('2'), $661, $662, Ord('+'),
    Ord('-'), Ord('$'), Ord('%'), Ord(','), Ord('.'), Ord(':'), Ord(' '), Ord(' '), 9, Ord('!'), Ord('&'), Ord('('),
    Ord(')'), Ord('['), Ord(']'), Ord('('), Ord(')'), Ord('['), Ord(']'), $2329, $232A, $3008, $3009, $300, $5B0, $AD,
    $200B, $202A, $202B, $202C, $202D, $202E, $202C, $2066, $2067, $2068, $2069, $2069, $200E, $200F, 10, 13, $2029,
    $D802, $DC00, $D83D, $DE00, $5D0, Ord('x'));
  { the direction of the whole text: given, or found from its first letter }
  Levels: array[0..5] of Byte = (0, 1, UBIDI_DEFAULT_LTR, UBIDI_DEFAULT_RTL, 2, 7);
  { without explicit codes; all; many brackets; deep }
  Wanted: array[0..3] of string = ('98435DBE', '2281D661', '92DDBD4B', '84927CB5');
  WantedOrder = 'FE5981FE';
var
  Kind, T, I, K, N, Limit, Start, Count: SizeInt; S: UnicodeString; V: TNumbers; X: TUBiDi; Level: UBiDiLevel;
  Some: array of UBiDiLevel;
begin
  Seed := 1;
  X := TUBiDi.Create;
  for Kind := 0 to 3 do
  begin
    V := Default(TNumbers);
    for T := 1 to 20000 do
    begin
      { long ones only for the last kind }
      if Kind = 3 then N := 1 + Next(300) else N := 1 + Next(24);
      S := '';
      SetLength(S, N);
      for I := 1 to N do
      begin
        { which characters this kind of text may have }
        repeat
          if Kind = 2 then K := Next(34) else K := Next(60);
        until (Kind <> 0) or (K < 38) or (K > 48);
        S[I] := WideChar(Letters[K]);
        { many codes one within the other }
        if Kind = 3 then
        begin
          if Next(2) = 1 then S[I] := WideChar($202A + Next(2));
          if Next(5) = 0 then S[I] := WideChar($2066 + Next(4));
        end;
      end;
      { all that can be asked about the text }
      X.SetPara(SV(S), Levels[Next(6)]);
      V.Add(X.ParaLevel);
      V.Add(Ord(X.Direction));
      V.Add(X.CountParagraphs);
      for I := 0 to N - 1 do V.Add(X.GetLevelAt(I));
      { pieces with one direction, in the order in which they are written }
      I := 0;
      while I < N do
      begin
        X.GetLogicalRun(I, Limit, Level);
        V.Add(Limit);
        V.Add(Level);
        I := Limit;
      end;
      V.Add(X.CountRuns);
      { and in the order in which they are seen }
      for I := 0 to X.CountRuns - 1 do
      begin
        V.Add(Ord(X.GetVisualRun(I, Start, Count)));
        V.Add(Start);
        V.Add(Count);
      end;
      for K in X.GetVisualMap do V.Add(K);
    end;
    EXPECT_EQ(Wanted[Kind], V.Crc, 'kind ' + IntToStr(Kind));
  end;
  X.Free;
  { the order of a line from the levels alone }
  V := Default(TNumbers);
  for T := 1 to 20000 do
  begin
    Some := nil;
    SetLength(Some, 1 + Next(29));
    for I := 0 to High(Some) do Some[I] := Next(6);
    for K in ubidi_reorderVisual(Some) do V.Add(K);
  end;
  EXPECT_EQ(WantedOrder, V.Crc);
end;

{ an empty text, and one with only one direction }
procedure EdgeCases;
var X: TUBiDi; Limit: SizeInt; Level: UBiDiLevel;
begin
  X := TUBiDi.Create;
  X.SetPara(u(''), UBIDI_DEFAULT_RTL);
  EXPECT_EQ(1, X.ParaLevel);
  EXPECT_EQ(0, X.CountRuns);
  EXPECT_EQ(0, Length(X.GetVisualMap));
  X.SetPara(u('abc'), UBIDI_DEFAULT_RTL);
  EXPECT_EQ(0, X.ParaLevel);
  EXPECT_TRUE(X.Direction = TBiDiDirection.Ltr);
  EXPECT_EQ(1, X.CountRuns);
  X.GetLogicalRun(1, Limit, Level);
  EXPECT_EQ(3, Limit);
  EXPECT_EQ(0, Level);
  { the first letter decides, and digits are none }
  EXPECT_TRUE(ubidi_getBaseDirection(u('12 '#$05D0'a')) = TBiDiDirection.Rtl);
  EXPECT_TRUE(ubidi_getBaseDirection(u('12 a'#$05D0)) = TBiDiDirection.Ltr);
  EXPECT_TRUE(ubidi_getBaseDirection(u('12')) = TBiDiDirection.Mixed);
  X.Free;
end;

procedure RegisterTests;
begin
  TEST('IcuUbidiTest', 'RandomTexts', RandomTexts);
  TEST('IcuUbidiTest', 'EdgeCases', EdgeCases);
end;

end.
