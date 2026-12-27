{ string_unittest - tests of v8.string_. After Chromium 150's v8/test/cctest/test-strings.cc and
  v8/test/unittests/strings/unicode-unittest.cc, whose blocks are built by chance as here; what goes through scripts
  there is in the tests that run scripts. }
unit string_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, v8.objects, v8.heap, v8.roots, v8.isolate, v8.string_;

{ random numbers that are the same each time }
var
  Seed: LongWord;

{ the memory of V8 with the objects that are always there }
procedure SetUp;
begin
  InitializeStacks;
  { only once }
  if UndefinedValue = 0 then
    InitializeRoots;
  Seed := 12345;
end;

{ a number below Count }
function Next(Count: LongInt): LongInt;
begin
  Seed := LongWord(QWord(Seed) * 1103515245 + 12345);
  Result := LongInt((Seed shr 8) mod LongWord(Count));
end;

{ strings of all kinds, each with what it should be }
procedure Traverse;
const
  kCount = 400;
var
  V: TTagged;
  Strings: TTagged;
  Expected: array of UnicodeString;
  I, J, K, First, Last, Bad: LongInt;
  C: TChars;
begin
  SetUp;
  Strings := NewFixedArray(kCount);
  SetLength(Expected, kCount);
  { short ones first, and then others that are made of them }
  for I := 0 to kCount - 1 do
  begin
    if I < 40 then
    begin
      SetLength(Expected[I], Next(40));
      for J := 1 to Length(Expected[I]) do
        { half of them have letters above 255, which need two bytes each }
        if I and 1 = 0 then
          Expected[I][J] := WideChar(32 + Next(200))
        else
          Expected[I][J] := WideChar(32 + Next(5000));
      V := StringFromUnicode(Expected[I]);
    end
    else
    begin
      J := Next(I);
      K := Next(I);
      { a part of one, or two of them together }
      if (Next(3) = 0) or (Length(Expected[J]) > 100000) then
      begin
        First := Next(Length(Expected[J]) + 1);
        Last := First + Next(Length(Expected[J]) - First + 1);
        V := SubString(FixedArray(Strings).Items[J], First, Last);
        Expected[I] := Copy(Expected[J], First + 1, Last - First);
      end
      else
      begin
        V := Concat(FixedArray(Strings).Items[J], FixedArray(Strings).Items[K]);
        Expected[I] := Expected[J] + Expected[K];
      end;
      { some of them become unique, so that each text is there once }
      if Next(10) = 0 then
        Internalize(V);
    end;
    FixedArray(Strings).Items[I] := V;
    { moves the objects, and the strings must stay the same }
    if I mod 50 = 0 then
      CollectGarbage;
  end;
  Bad := 0;
  for K := 0 to 1 do
  begin
    { the second time after they were put in one piece }
    for I := 0 to kCount - 1 do
      if ToUnicodeString(FixedArray(Strings).Items[I]) <> Expected[I] then
        Inc(Bad);
    { and now in one piece each }
    for I := 0 to kCount - 1 do
    begin
      C := Chars(FixedArray(Strings).Items[I]);
      if C.Length <> Length(Expected[I]) then
        Inc(Bad)
      else
        for J := 0 to C.Length - 1 do
          if CharAt(C, J) <> Ord(Expected[I][J + 1]) then
          begin
            Inc(Bad);
            Break;
          end;
    end;
    CollectGarbage;
  end;
  EXPECT_EQ(Bad, 0);
  for I := 0 to kCount - 1 do
  begin
    { any two: equal or not, and which comes first }
    J := Next(kCount);
    if StringEquals(FixedArray(Strings).Items[I], FixedArray(Strings).Items[J]) <> (Expected[I] = Expected[J]) then
      Inc(Bad);
    { the hash depends on the letters only, and not on how the string is made }
    if (HashOf(FixedArray(Strings).Items[I]) <> HashOf(StringFromUnicode(Expected[I]))) then
      Inc(Bad);
    if Internalize(FixedArray(Strings).Items[I]) <> Internalize(StringFromUnicode(Expected[I])) then
      Inc(Bad);
    K := CompareStrings(FixedArray(Strings).Items[I], FixedArray(Strings).Items[J]);
    { the other way round must give the opposite }
    if (K < 0) <> (CompareStrings(FixedArray(Strings).Items[J], FixedArray(Strings).Items[I]) > 0) then
      Inc(Bad);
  end;
  EXPECT_EQ(Bad, 0);
end;

{ made of 100,000 parts, each within the next, which must not need as much stack }
procedure DeepAscii;
var
  V, W: TTagged;
  I: LongInt;
begin
  SetUp;
  V := AsciiString('A deep string');
  W := V;
  for I := 1 to 100000 do
  begin
    V := Concat(V, StringFromCharCode(65 + I mod 26));
    W := Concat(StringFromCharCode(65 + I mod 26), W);
  end;
  EXPECT_EQ(StringLength(V), 100013);
  { the last part }
  EXPECT_EQ(CharCodeAt(V, 100012), 65 + 100000 mod 26);
  { here the first ones are the last that were added }
  EXPECT_EQ(CharCodeAt(W, 0), 65 + 100000 mod 26);
  EXPECT_EQ(CharCodeAt(W, 100000), 65);
end;

{ with half a pair, which becomes the character for what cannot be written }
procedure Utf8Conversion;
var
  V: TTagged;
begin
  SetUp;
  V := StringFromUnicode(UnicodeString(#$61#$E9#$20AC#$D83D#$DE00#$D800#$62));
  EXPECT_TRUE(ToUtf8(V) = #$61#$C3#$A9#$E2#$82#$AC#$F0#$9F#$98#$80#$EF#$BF#$BD#$62, 'as UTF-8');
  EXPECT_TRUE(ToUtf8(StringFromUtf8(#$61#$C3#$A9#$F0#$9F#$98#$80)) = #$61#$C3#$A9#$F0#$9F#$98#$80, 'and back');
  { the whole character, or its second half }
  EXPECT_EQ(CodePointAt(Chars(V), 3), $1F600);
  EXPECT_EQ(CodePointAt(Chars(V), 4), $DE00);
  EXPECT_EQ(CodePointAt(Chars(V), 5), $D800);
end;

{ which texts are numbers of an array: without a 0 in front, and not too large }
procedure ArrayIndexes;

  procedure Check(const Text: RawByteString; IsIndex: Boolean; Value: LongWord = 0);
  var
    Index: LongWord;
  begin
    EXPECT_EQ(AsArrayIndex(AsciiString(PAnsiChar(Text)), Index), IsIndex);
    if IsIndex then
      EXPECT_EQ(Index, Value);
  end;

begin
  SetUp;
  Check('0', True, 0);
  Check('7', True, 7);
  Check('00', False);
  Check('01', False);
  Check('', False);
  Check('-1', False);
  Check('1.5', False);
  Check('999999999', True, 999999999);
  { larger than a small number }
  Check('1073741824', True, 1073741824);
  Check('4294967294', True, 4294967294);
  { the length of an array can be this, so no place in it can }
  Check('4294967295', False);
  Check('4294967296', False);
  Check('9999999999', False);
  Check('12345678901', False);
end;

{ a string made of many pieces, some of 8 bits and some of 16 }
procedure Builder;
var
  B: TStringBuilder;
  I: LongInt;
  Expected: UnicodeString;
begin
  SetUp;
  B.Init;
  Expected := '';
  for I := 0 to 300 do
  begin
    B.AddAscii('ab');
    B.AddCodePoint(I * 300);
    Expected := Expected + 'ab';
    if I * 300 >= $10000 then
      { above 16 bits it takes two characters }
      Expected := Expected + WideChar($D7C0 + (I * 300) shr 10) + WideChar($DC00 + (I * 300) and $3FF)
    else
      Expected := Expected + WideChar(I * 300);
    { only a part of it }
    B.AddPart(AsciiString('0123456789'), 2, 5);
    Expected := Expected + '234';
  end;
  EXPECT_TRUE(ToUnicodeString(B.Finish) = Expected, 'all in order');
  B.Init;
  EXPECT_TRUE(B.Finish = EmptyString, 'nothing');
  B.AddChar(65);
  EXPECT_TRUE(B.Finish = SingleCharacters[65], 'one');
end;

{ where one text stands in the other }
procedure Searching;
var
  Text, Pattern: TChars;
begin
  SetUp;
  Text := Chars(AsciiString('abcabcabd'));
  Pattern := Chars(AsciiString('abd'));
  EXPECT_EQ(FindString(Text, Pattern, 0), 6);
  { there is none from here on }
  EXPECT_EQ(FindString(Text, Pattern, 7), -1);
  { one kind of string in the other }
  Pattern := Chars(StringFromUnicode('ab'));
  EXPECT_EQ(FindString(Text, Pattern, 1), 3);
  { the last one, which begins at this place or before it }
  EXPECT_EQ(FindLastString(Text, Pattern, 100), 6);
  EXPECT_EQ(FindLastString(Text, Pattern, 5), 3);
  { nothing is found everywhere, also at the end }
  EXPECT_EQ(FindString(Text, Chars(EmptyString), 9), 9);
  { with 16 bits }
  Text := Chars(StringFromUnicode(UnicodeString(#$100'b'#$100'c')));
  EXPECT_EQ(FindString(Text, Chars(AsciiString('c')), 0), 3);
  EXPECT_EQ(FindString(Text, Chars(StringFromUnicode(UnicodeString(#$100'c'))), 0), 2);
end;

procedure RegisterTests;
begin
  TEST('StringsTest', 'Traverse', Traverse);
  TEST('StringsTest', 'DeepAscii', DeepAscii);
  TEST('StringsTest', 'Utf8Conversion', Utf8Conversion);
  TEST('StringsTest', 'ArrayIndexes', ArrayIndexes);
  TEST('StringsTest', 'Builder', Builder);
  TEST('StringsTest', 'Searching', Searching);
end;

end.
