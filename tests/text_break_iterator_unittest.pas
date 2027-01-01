{ text_break_iterator_unittest - tests of blink.text_break_iterator,
  blink.character_break_iterator and blink.hyphenation. After Chromium 150's
  text_break_iterator_test.cc and character_break_iterator_test.cc in third_party/
  blink/renderer/platform/text. Copyright 2015-2025 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: Pooled... (the pools are not seen from outside), Phrase (there is no
  model of Japanese phrases), WordBreakSwedish (icu.brkiter's own tests have it),
  and those of hyphenation_test.cc that need a dictionary. }
unit text_break_iterator_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, base.strings.string_view, icu.brkiter, blink.atomic_string, blink.layout_locale,
  blink.character_break_iterator, blink.text_break_iterator, blink.hyphenation, blaise.testing;

{ the places as text, so that they can be compared }
function Joined(const Numbers: array of LongInt): string;
var N: LongInt;
begin
  Result := '';
  for N in Numbers do Result := Result + ' ' + IntToStr(N);
end;

procedure Append(var List: TArray<LongInt>; Value: LongInt);
begin
  Insert(Value, List, Length(List));
end;

{ each position asked by itself }
procedure TestIsBreakable(Iterator: TLazyLineBreakIterator; const Expected: array of LongInt);
var I: LongInt; Found: TArray<LongInt>;
begin
  Found := nil;
  for I := 0 to Length(Iterator.Text) do
    if Iterator.IsBreakable(I) then Append(Found, I);
  EXPECT_EQ(Joined(Expected), Joined(Found));
end;

{ from one to the next }
procedure TestNextBreakOpportunity(Iterator: TLazyLineBreakIterator; const Expected: array of LongInt);
var I: LongInt; Found: TArray<LongInt>;
begin
  Found := nil;
  I := 0;
  while I <= Length(Iterator.Text) do
  begin
    I := Iterator.NextBreakOpportunity(I);
    Append(Found, I);
    Inc(I);
  end;
  EXPECT_EQ(Joined(Expected), Joined(Found));
end;

{ both ways must find the same }
procedure MatchLineBreaks(const Text: UnicodeString; const Expected: array of LongInt;
  BreakType: TLineBreakType = kBreakNormal; BreakSpace: TBreakSpaceType = kAfterSpaceRun);
var Iterator: TLazyLineBreakIterator;
begin
  Iterator := TLazyLineBreakIterator.Create(Text, nil, BreakType);
  Iterator.BreakSpace := BreakSpace;
  TestIsBreakable(Iterator, Expected);
  TestNextBreakOpportunity(Iterator, Expected);
  Iterator.Free;
end;

{ a line may end where there is no text }
procedure BreakTypeTest_EmptyString;
var BreakType: TLineBreakType; Iterator: TLazyLineBreakIterator;
begin
  for BreakType in TLineBreakType do
  begin
    Iterator := TLazyLineBreakIterator.Create('', nil, BreakType);
    EXPECT_TRUE(Iterator.IsBreakable(0));
    Iterator.Free;
  end;
end;

{ before the long sound a line may not begin, if one is strict }
procedure TextBreakIteratorTest_Strictness;
var Iterator: TLazyLineBreakIterator;
begin
  { in Japanese }
  Iterator := TLazyLineBreakIterator.Create('あーあ', TLayoutLocale.Get(TAtomicString.Create('ja')));
  EXPECT_EQ(1, Iterator.NextBreakOpportunity(0));
  Iterator.Strictness := TLineBreakStrictness.Strict;
  EXPECT_EQ(2, Iterator.NextBreakOpportunity(0));
  Iterator.Locale := nil;
  Iterator.Strictness := TLineBreakStrictness.Default;
  EXPECT_EQ(1, Iterator.NextBreakOpportunity(0));
  Iterator.Free;
end;

{ after the blanks }
procedure TextBreakIteratorTest_Basic;
begin
  MatchLineBreaks('a b  c', [2, 5, 6]);
end;

{ the program itself divides at the ends of lines; here they are like blanks }
procedure TextBreakIteratorTest_Newline;
begin
  MatchLineBreaks('a'#10'b'#10#10'c'#10' d', [2, 5, 8, 9]);
end;

procedure TextBreakIteratorTest_Tab;
begin
  MatchLineBreaks('a'#9'b'#9#9'c', [2, 5, 6]);
end;

{ brackets stay with their word }
procedure TextBreakIteratorTest_LatinPunctuation;
const S: UnicodeString = '(ab) cd.';
begin
  MatchLineBreaks(S, [5, 8]);
  { between any letters, but not before a closing bracket }
  MatchLineBreaks(S, [2, 5, 6, 8], kBreakAll);
  { anywhere at all }
  MatchLineBreaks(S, [1, 2, 3, 4, 5, 6, 7, 8], kBreakCharacter);
  { words stay together }
  MatchLineBreaks(S, [5, 8], kKeepAll);
end;

{ between any two, as Chinese has no blanks }
procedure TextBreakIteratorTest_Chinese;
const S: UnicodeString = '標準萬國碼';
begin
  MatchLineBreaks(S, [1, 2, 3, 4, 5]);
  MatchLineBreaks(S, [1, 2, 3, 4, 5], kBreakAll);
  MatchLineBreaks(S, [1, 2, 3, 4, 5], kBreakCharacter);
  MatchLineBreaks(S, [5], kKeepAll);
end;

{ with brackets of its own and with letters from the west }
procedure TextBreakIteratorTest_ChineseMixed;
const S: UnicodeString = '標（準）萬ab國.碼';
begin
  MatchLineBreaks(S, [1, 4, 5, 7, 9, 10]);
  MatchLineBreaks(S, [1, 4, 5, 6, 7, 9, 10], kBreakAll);
  MatchLineBreaks(S, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], kBreakCharacter);
  MatchLineBreaks(S, [1, 4, 9, 10], kKeepAll);
end;

{ a blank is always a place, in whatever way words are kept }
procedure TextBreakIteratorTest_ChineseSpaces;
const S: UnicodeString = '標  萬  a  國';
begin
  MatchLineBreaks(S, [3, 6, 9, 10]);
  MatchLineBreaks(S, [3, 6, 9, 10], kBreakAll);
  MatchLineBreaks(S, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10], kBreakCharacter);
  MatchLineBreaks(S, [3, 6, 9, 10], kKeepAll);
end;

{ a family made of four people is one sign }
procedure TextBreakIteratorTest_KeepEmojiZwjFamilyIsolate;
var S: UnicodeString; BreakType: TLineBreakType;
begin
  S := #$D83D#$DC68#$200D#$D83D#$DC69#$200D#$D83D#$DC67#$200D#$D83D#$DC66;
  for BreakType in [kBreakNormal, kBreakAll, kBreakCharacter, kKeepAll] do MatchLineBreaks(S, [11], BreakType);
end;

{ a hand with the color of its skin }
procedure TextBreakIteratorTest_KeepEmojiModifierSequenceIsolate;
var BreakType: TLineBreakType;
begin
  for BreakType in [kBreakNormal, kBreakAll, kBreakCharacter, kKeepAll] do
    MatchLineBreaks(#$261D#$D83C#$DFFB, [3], BreakType);
end;

{ the same with words around it }
procedure TextBreakIteratorTest_KeepEmojiZwjSequence;
var S: UnicodeString;
begin
  S := 'abc '#$D83D#$DC69#$200D#$D83D#$DC69#$200D#$D83D#$DC67#$200D#$D83D#$DC67' def';
  MatchLineBreaks(S, [4, 16, 19]);
  MatchLineBreaks(S, [1, 2, 4, 16, 17, 18, 19], kBreakAll);
  MatchLineBreaks(S, [1, 2, 3, 4, 15, 16, 17, 18, 19], kBreakCharacter);
  MatchLineBreaks(S, [4, 16, 19], kKeepAll);
end;

procedure TextBreakIteratorTest_KeepEmojiModifierSequence;
var S: UnicodeString;
begin
  S := 'abc '#$261D#$D83C#$DFFB' def';
  MatchLineBreaks(S, [4, 8, 11]);
  MatchLineBreaks(S, [1, 2, 4, 8, 9, 10, 11], kBreakAll);
  MatchLineBreaks(S, [1, 2, 3, 4, 7, 8, 9, 10, 11], kBreakCharacter);
  MatchLineBreaks(S, [4, 8, 11], kKeepAll);
end;

{ at the end of the text there is always a place }
procedure BreakTypeTest_NextBreakOpportunityAtEnd;
var BreakType: TLineBreakType; Iterator: TLazyLineBreakIterator;
begin
  for BreakType in TLineBreakType do
  begin
    Iterator := TLazyLineBreakIterator.Create('1', nil, BreakType);
    EXPECT_EQ(1, Iterator.NextBreakOpportunity(1));
    Iterator.Free;
  end;
end;

{ how many characters belong to the first letter }
procedure TextBreakIteratorTest_LengthOfGraphemeCluster;

  procedure Check(Expected: LongInt; const Text: UnicodeString);
  begin
    EXPECT_EQ(Expected, LengthOfGraphemeCluster(SV(Text)));
  end;

begin
  Check(0, '');
  Check(1, 'a');
  Check(1, #10);
  Check(1, #13);
  Check(1, 'abc');
  Check(2, #13#10);
  Check(1, #10#13);
  Check(2, #13#10#13);
  { a letter with a mark above it }
  Check(2, 'g'#$0308);
  { a syllable of Korean made of three parts }
  Check(3, #$1100#$1161#$11A8);
  Check(2, #$0BA8#$0BBF);
  Check(1, #$0308'g');
  Check(2, #13#10'bc');
  Check(2, 'g'#$0308'bc');
end;

{ which letter each character belongs to }
procedure TextBreakIteratorTest_GraphemesClusterListTest;

  procedure Check(const Expected: array of LongInt; const Text: UnicodeString);
  begin
    EXPECT_EQ(Joined(Expected), Joined(GraphemesClusterList(SV(Text))));
  end;

var S: UnicodeString;
begin
  S := 'hello';
  Check([0, 1, 2, 3, 4], S);
  EXPECT_EQ(' 0 1', Joined(GraphemesClusterList(SV(PWideChar(S) + 2, 2))));
  Check([0, 1, 2, 3, 4, 4, 5], 'voila'#$0300'!');
  Check([0, 1, 1, 1, 1, 2], 'di'#$0303#$031C#$0337'!');
  { a flag, made of two letters }
  Check([0, 0, 0, 0], #$D83C#$DDE8#$D83C#$DDE6);
  Check([0, 0, 0, 0, 0, 0], #$D83C#$DFF3#$FE0F#$200D#$D83C#$DF08);
  { without the joiner }
  Check([0, 0, 1, 1], #$D83C#$DFF3#$D83C#$DF08);
  Check([0, 0], #$0645#$064E);
end;

procedure TextBreakIteratorTest_BreakAllEthiopic;
begin
  { after the sign between the words, not before it }
  MatchLineBreaks(#$1260#$1361#$1260#$1361#$1260, [2, 4, 5], kBreakAll);
end;

{ if one is not strict, a line may end before a hyphen }
procedure TextBreakIteratorTest_BreakAllLooseHyphen;
var Iterator: TLazyLineBreakIterator;
begin
  Iterator := TLazyLineBreakIterator.Create('aa'#$2010'a', nil, kBreakAll);
  Iterator.Strictness := TLineBreakStrictness.Loose;
  TestIsBreakable(Iterator, [1, 2, 3, 4]);
  TestNextBreakOpportunity(Iterator, [1, 2, 3, 4]);
  Iterator.Free;
end;

{ places within words, which can be switched off }
procedure TextBreakIteratorTest_SoftHyphen;
var Iterator: TLazyLineBreakIterator;
begin
  Iterator := TLazyLineBreakIterator.Create('xy'#$00AD'xy'#$00AD'xy xy'#$00AD'xy');
  TestNextBreakOpportunity(Iterator, [3, 6, 9, 12, 14]);
  Iterator.IsSoftHyphenEnabled := False;
  TestNextBreakOpportunity(Iterator, [9, 14]);
  Iterator.Free;
end;

{ also before letters with accents }
procedure TextBreakIteratorTest_HyphenMinusBeforeHighLatin;
begin
  MatchLineBreaks('Lorem-úpsum', [6, 11]);
  MatchLineBreaks('Lorem-èpsum', [6, 11]);
end;

{ --- not in the original --- }

{ each blank is a place of its own }
procedure TextBreakIteratorTest_BreakSpaces;
begin
  MatchLineBreaks('a  b', [2, 3, 4], kBreakNormal, kAfterEverySpace);
end;

{ what comes before the offset does not count }
procedure TextBreakIteratorTest_StartOffset;
var Iterator: TLazyLineBreakIterator;
begin
  Iterator := TLazyLineBreakIterator.Create('標準 a標', TLayoutLocale.Get(TAtomicString.Create('zh')));
  Iterator.StartOffset := 1;
  EXPECT_EQ(3, Iterator.NextBreakOpportunity(1));
  EXPECT_EQ(4, Iterator.NextBreakOpportunity(4));
  EXPECT_EQ(3, Iterator.PreviousBreakOpportunity(3, 1));
  EXPECT_EQ(1, Iterator.PreviousBreakOpportunity(2, 1));
  Iterator.Free;
end;

type
  { knows one word, example, which is divided as ex-am-ple }
  TExample = class(THyphenation)
  public
    function LastHyphenLocation(const Word: TStringView16; BeforeIndex: LongInt): LongInt; override;
  end;

function TExample.LastHyphenLocation(const Word: TStringView16; BeforeIndex: LongInt): LongInt;
var Location: LongInt;
begin
  for Location in TArray<LongInt>.Create(4, 2) do
    if (Location < BeforeIndex) and (Location >= MinPrefixLength) and (Word.Len - Location >= MinSuffixLength) then
      Exit(Location);
  Result := 0;
end;

{ 0 means the usual: 2 letters at least on each side, and 5 for the word }
procedure HyphenationTest_SetLimits;
var H: THyphenation;

  procedure Check(APrefix, ASuffix, AWord, Prefix, Suffix, Word: LongInt);
  begin
    H.SetLimits(APrefix, ASuffix, AWord);
    EXPECT_EQ(Prefix, H.MinPrefixLength);
    EXPECT_EQ(Suffix, H.MinSuffixLength);
    EXPECT_EQ(Word, H.MinWordLength);
  end;

begin
  H := TExample.Create;
  Check(0, 0, 0, 2, 2, 5);
  Check(0, 0, 6, 2, 2, 6);
  Check(3, 12, 0, 3, 12, 15);
  Check(3, 0, 0, 3, 3, 6);
  Check(0, 12, 0, 2, 12, 14);
end;

{ the places from the last to the first, and the first one behind each place }
procedure HyphenationTest_Limits;
var H: THyphenation; Example: UnicodeString;

  procedure Check(APrefix, ASuffix: LongInt; const Locations, First: array of LongInt);
  var I: LongInt; Found: TArray<LongInt>;
  begin
    H.SetLimits(APrefix, ASuffix, 0);
    EXPECT_EQ(Joined(Locations), Joined(H.HyphenLocations(SV(Example))));
    Found := nil;
    for I := 0 to 6 do Append(Found, H.FirstHyphenLocation(SV(Example), I));
    EXPECT_EQ(Joined(First), Joined(Found));
  end;

begin
  Example := 'example';
  H := TExample.Create;
  Check(0, 0, [4, 2], [2, 2, 4, 4, 0, 0, 0]);
  Check(2, 3, [4, 2], [2, 2, 4, 4, 0, 0, 0]);
  Check(3, 0, [4], [4, 4, 4, 4, 0, 0, 0]);
  Check(0, 4, [2], [2, 2, 0, 0, 0, 0, 0]);
  Check(3, 4, [], [0, 0, 0, 0, 0, 0, 0]);
end;

procedure RegisterTests;
begin
  TEST('BreakTypeTest', 'EmptyString', BreakTypeTest_EmptyString);
  TEST('BreakTypeTest', 'NextBreakOpportunityAtEnd', BreakTypeTest_NextBreakOpportunityAtEnd);
  TEST('HyphenationTest', 'SetLimits', HyphenationTest_SetLimits);
  TEST('HyphenationTest', 'Limits', HyphenationTest_Limits);
  TEST('TextBreakIteratorTest', 'Strictness', TextBreakIteratorTest_Strictness);
  TEST('TextBreakIteratorTest', 'Basic', TextBreakIteratorTest_Basic);
  TEST('TextBreakIteratorTest', 'Newline', TextBreakIteratorTest_Newline);
  TEST('TextBreakIteratorTest', 'Tab', TextBreakIteratorTest_Tab);
  TEST('TextBreakIteratorTest', 'LatinPunctuation', TextBreakIteratorTest_LatinPunctuation);
  TEST('TextBreakIteratorTest', 'Chinese', TextBreakIteratorTest_Chinese);
  TEST('TextBreakIteratorTest', 'ChineseMixed', TextBreakIteratorTest_ChineseMixed);
  TEST('TextBreakIteratorTest', 'ChineseSpaces', TextBreakIteratorTest_ChineseSpaces);
  TEST('TextBreakIteratorTest', 'KeepEmojiZwjFamilyIsolate', TextBreakIteratorTest_KeepEmojiZwjFamilyIsolate);
  TEST('TextBreakIteratorTest', 'KeepEmojiModifierSequenceIsolate',
    TextBreakIteratorTest_KeepEmojiModifierSequenceIsolate);
  TEST('TextBreakIteratorTest', 'KeepEmojiZwjSequence', TextBreakIteratorTest_KeepEmojiZwjSequence);
  TEST('TextBreakIteratorTest', 'KeepEmojiModifierSequence', TextBreakIteratorTest_KeepEmojiModifierSequence);
  TEST('TextBreakIteratorTest', 'LengthOfGraphemeCluster', TextBreakIteratorTest_LengthOfGraphemeCluster);
  TEST('TextBreakIteratorTest', 'GraphemesClusterListTest', TextBreakIteratorTest_GraphemesClusterListTest);
  TEST('TextBreakIteratorTest', 'BreakAllEthiopic', TextBreakIteratorTest_BreakAllEthiopic);
  TEST('TextBreakIteratorTest', 'BreakAllLooseHyphen', TextBreakIteratorTest_BreakAllLooseHyphen);
  TEST('TextBreakIteratorTest', 'SoftHyphen', TextBreakIteratorTest_SoftHyphen);
  TEST('TextBreakIteratorTest', 'HyphenMinusBeforeHighLatin', TextBreakIteratorTest_HyphenMinusBeforeHighLatin);
  TEST('TextBreakIteratorTest', 'BreakSpaces', TextBreakIteratorTest_BreakSpaces);
  TEST('TextBreakIteratorTest', 'StartOffset', TextBreakIteratorTest_StartOffset);
end;

end.
