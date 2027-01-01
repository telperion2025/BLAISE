{ harfbuzz_shaper_unittest - tests of blink.harfbuzz_shaper.
  After Chromium 150's third_party/blink/renderer/platform/fonts/shaping/
  harfbuzz_shaper_test.cc. Copyright 2013 Google Inc.; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: SystemEmojiVS15, SystemEmojiVS16 and FontVariantEmojiTest, whose fonts
  are too large for here; SafeToBreakLatinDiscretionaryLigatures, as none of the
  fonts here has them; the ...IsRounded, as advances here are never rounded; and
  EmojiZWJSequence, NegativeLetterSpacingTo0, NegativeLetterSpacingToNegative,
  SubRange, PositionForOffsetMissingGlyph and UnorderedClusterIndex, which only
  look for crashes, are one test here: NoCrash. }
unit harfbuzz_shaper_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, Math, base.strings.string_view, icu.uscript, blink.atomic_string, blink.layout_unit, blink.length,
  blink.text_direction, blink.layout_locale, blink.font_description, blink.font, blink.shape_result_spacing,
  blink.shape_result, blink.harfbuzz_shaper, harfbuzz.unicode, blaise.testing, shaping_fonts;

const
  { fonts and names that the tests need again and again }
  kLtr = TTextDirection.kLtr;
  kRtl = TTextDirection.kRtl;
  kBothDirections: array[0..1] of TTextDirection = (TTextDirection.kLtr, TTextDirection.kRtl);
  kHello: UnicodeString = 'Hello World!';
  { Arabic, Thai, Han, Latin }
  kMixed: UnicodeString = 'بيةภ日b';
  kArabicWord: UnicodeString = 'بية';
  kLatn = 'Latn';
  kArab = 'Arab';
  kDeva = 'Deva';
  kHani = 'Hani';
  kZyyy = 'Zyyy';

{ Arimo has all the Latin letters that are needed here }
function Latin: TFont;
begin
  Result := CreateTestFont('Arimo', 12);
end;

function Arabic: TFont;
begin
  Result := CreateTestFont('DejaVu Sans', 12);
end;

function Devanagari: TFont;
begin
  Result := CreateTestFont('Lohit Devanagari', 12);
end;

function FontOf(const Description: TFontDescription): TFont;
begin
  Result := TFont.Create(Description, TFontSelector.Create);
end;

{ the whole text in one direction }
function ShapeText(const Text: UnicodeString; Font: TFont;
  Direction: TTextDirection = TTextDirection.kLtr): TShapeResult;
begin
  Result := THarfBuzzShaper.Create(Text).Shape(Font, Direction);
end;

{ widths are added up from many numbers, so they differ a little }
procedure EXPECT_NEAR(Wanted, Got, Tolerance: Double);
begin
  EXPECT_TRUE(Abs(Wanted - Got) <= Tolerance, FloatToStr(Got) + ' is not near ' + FloatToStr(Wanted));
end;

{ each run: its beginning, characters, glyphs and script }
function RunsOf(Result_: TShapeResult): string;
var I, J: LongInt; Tag: string;
begin
  Result := '';
  for I := 0 to Result_.PartCount - 1 do
  begin
    if I > 0 then Result := Result + ', ';
    Tag := '';
    for J := 3 downto 0 do Tag := Tag + Chr((LongWord(Result_.Runs[I].Script) shr (8 * J)) and $FF);
    Result := Result + Format('%d+%d %d %s', [Result_.Runs[I].StartIndex, Result_.Runs[I].NumCharacters,
      Result_.Runs[I].NumGlyphs, Tag]);
  end;
end;

{ the characters that the glyphs belong to }
function CharacterIndexes(Result_: TShapeResult): string;
var I, J: LongInt;
begin
  Result := '';
  for I := 0 to Result_.PartCount - 1 do
    for J := 0 to Result_.Runs[I].NumGlyphs - 1 do
      Result := Result + IntToStr(Result_.Runs[I].StartIndex + Result_.Runs[I].Glyphs[J].CharacterIndex) + ' ';
end;

{ the same character many times }
function Filled(C: WideChar; Count: LongInt): UnicodeString;
var I: LongInt;
begin
  SetLength(Result, Count);
  for I := 1 to Count do Result[I] := C;
end;

{ ---------------------------------------------------- which script --- }

{ one run, as the dot belongs to the letters before it }
procedure HarfBuzzShaperTest_ResolveCandidateRunsLatin;
begin
  EXPECT_EQ('0+8 8 Latn', RunsOf(ShapeText('ABC DEF.', Latin)));
end;

{ the dots belong to the letters after them }
procedure HarfBuzzShaperTest_ResolveCandidateRunsLeadingCommon;
begin
  EXPECT_EQ('0+8 8 Latn', RunsOf(ShapeText('... test', Latin)));
end;

{ a character with a selector that asks for another form of it }
procedure HarfBuzzShaperTest_ResolveCandidateRunsUnicodeVariants;

  procedure Check(const Text: UnicodeString; const Script: string);
  var R: TShapeResult; Run: TShapeResultRun;
  begin
    R := ShapeText(Text, Latin);
    EXPECT_EQ(1, R.PartCount);
    Run := R.Runs[0];
    EXPECT_EQ(Format('0+%d %d %s', [Length(Text), Run.NumGlyphs, Script]), RunsOf(R));
    { the selector has no glyph, or one that is not seen }
    if Run.NumGlyphs = 2 then
    begin
      EXPECT_EQ(Run.FontData.SpaceGlyph, Run.Glyphs[1].Glyph);
      EXPECT_EQ(0, Run.Glyphs[1].Advance);
    end
    else
      EXPECT_EQ(1, Run.NumGlyphs);
  end;

begin
  Check('0'#$FE0E, kZyyy);
  Check(#$203C#$FE0F, kZyyy);
  Check(#$4FAE#$FE00, kHani);
  Check(#$3402#$DB40#$DD00, kHani);
  { one that Unicode doesn't have }
  Check('A'#$DB40#$DDEF, kLatn);
end;

{ brackets belong to the script around them }
procedure HarfBuzzShaperTest_ResolveCandidateRunsDevanagariCommon;
begin
  EXPECT_EQ('0+6 4 Deva', RunsOf(ShapeText('क्र( )', Devanagari)));
end;

{ but the space before other letters does not }
procedure HarfBuzzShaperTest_ResolveCandidateRunsDevanagariCommonLatinCommon;
begin
  EXPECT_EQ('0+4 2 Deva, 4+3 3 Latn', RunsOf(ShapeText('क्र ab.', Devanagari)));
end;

procedure HarfBuzzShaperTest_ResolveCandidateRunsArabicThaiHanLatin;
begin
  EXPECT_EQ('0+3 3 Arab, 3+1 1 Thai, 4+1 1 Hani, 5+1 1 Latn', RunsOf(ShapeText(kMixed, Latin)));
end;

{ the second time must give the same as the first }
procedure HarfBuzzShaperTest_ResolveCandidateRunsArabicThaiHanLatinTwice;
var Shaper: THarfBuzzShaper; Font: TFont;
begin
  Font := Latin;
  Shaper := THarfBuzzShaper.Create(kMixed);
  EXPECT_EQ(4, Shaper.Shape(Font, kLtr).PartCount);
  EXPECT_EQ(4, Shaper.Shape(Font, kLtr).PartCount);
end;

procedure HarfBuzzShaperTest_ResolveCandidateRunsArabic;
begin
  EXPECT_EQ('0+3 3 Arab', RunsOf(ShapeText(kArabicWord, Latin, kRtl)));
end;

{ ------------------------------------------------ a part of a text --- }

{ three parts, which together are as wide as the whole }
procedure HarfBuzzShaperTest_ShapeLatinSegment;
var Shaper: THarfBuzzShaper; Font: TFont; First, Second, Third: TShapeResult;
begin
  Font := Latin;
  Shaper := THarfBuzzShaper.Create(kHello);
  First := Shaper.Shape(Font, kLtr, 0, 6);
  Second := Shaper.Shape(Font, kLtr, 6, 11);
  Third := Shaper.Shape(Font, kLtr, 11, 12);
  EXPECT_EQ('0+6 6 Latn', RunsOf(First));
  EXPECT_EQ('6+5 5 Latn', RunsOf(Second));
  EXPECT_EQ('11+1 1 Latn', RunsOf(Third));
  EXPECT_NEAR(ShapeText('Hello ', Font).Width, First.Width, 1);
  EXPECT_NEAR(ShapeText('World', Font).Width, Second.Width, 1);
  EXPECT_NEAR(ShapeText('!', Font).Width, Third.Width, 1);
  EXPECT_NEAR(Shaper.Shape(Font, kLtr).Width, First.Width + Second.Width + Third.Width, 1);
end;

procedure HarfBuzzShaperTest_ShapeArabicWithContext;
var Shaper: THarfBuzzShaper; Font: TFont;
begin
  Font := Arabic;
  Shaper := THarfBuzzShaper.Create('هي');
  { each has the form that joins it to the other }
  EXPECT_NEAR(Shaper.Shape(Font, kRtl).Width,
    Shaper.Shape(Font, kRtl, 0, 1).Width + Shaper.Shape(Font, kRtl, 1, 2).Width, 0.1);
end;

{ more than fit into one run }
procedure HarfBuzzShaperTest_ShapeTabulationCharacters;
const kCount = 32768 * 2 + 1;
var R: TShapeResult;
begin
  R := TShapeResult.CreateForTabulationCharacters(Latin, kLtr, TTabSize.Create(8, True), 0, 0, kCount);
  EXPECT_EQ(kCount, R.NumCharacters);
  EXPECT_EQ(kCount, R.NumGlyphs);
end;

{ the same in two parts, the second from Middle on }
procedure CheckInTwoParts(const Text: UnicodeString; Orientation: TFontOrientation; Middle: LongInt; Tolerance: Single);
var Description: TFontDescription; Font: TFont; Shaper: THarfBuzzShaper; Composite: TShapeResult;
begin
  Description := TestDescription('Arimo', 12);
  Description.Orientation := Orientation;
  Font := FontOf(Description);
  Shaper := THarfBuzzShaper.Create(Text);
  Composite := TShapeResult.Create(0, 0, kLtr);
  Shaper.Shape(Font, kLtr, 0, Middle).CopyRange(0, Middle, Composite);
  Shaper.Shape(Font, kLtr, Middle, Length(Text)).CopyRange(Middle, Length(Text), Composite);
  EXPECT_NEAR(Shaper.Shape(Font, kLtr).Width, Composite.Width, Tolerance);
end;

{ upright letters from top to bottom, cut between two scripts }
procedure HarfBuzzShaperTest_ShapeVerticalUpright;
begin
  CheckInTwoParts('日日日lllll', kFontVerticalUpright, 3, 0);
end;

{ cut between signs of one script }
procedure HarfBuzzShaperTest_ShapeVerticalUprightIdeograph;
begin
  CheckInTwoParts('日旦无旓旐', kFontVerticalUpright, 3, 0.1);
end;

{ only the signs are upright, and the letters lie on their side }
procedure HarfBuzzShaperTest_ShapeVerticalMixed;
begin
  CheckInTwoParts('日日日lllll', kFontVerticalMixed, 3, 0);
end;

{ from left to right }
procedure HarfBuzzShaperTest_ShapeResultCopyRangeSegmentGlyphBoundingBox;
begin
  CheckInTwoParts('THello worldL', kFontHorizontal, 6, 0);
end;

{ small capitals are written with a second size, which cuts the text once more }
procedure HarfBuzzShaperTest_RangeShapeSmallCaps;
var Description: TFontDescription; Font: TFont;

  procedure Check(const Text: UnicodeString; Start, End_: LongInt);
  begin
    EXPECT_EQ(End_ - Start, THarfBuzzShaper.Create(Text).Shape(Font, kLtr, Start, End_).NumCharacters);
  end;

begin
  Description := TestDescription('Arimo', 12);
  Description.VariantCaps := kSmallCaps;
  Font := FontOf(Description);
  Check('a aa', 2, 3);
  Check('aa a', 3, 4);
  Check('a aa', 1, 2);
  Check('aa aa aa aa aa aa aa aa aa aa', 21, 23);
  Check('aa aa aa aa aa aa aa aa aa aa', 27, 29);
end;

{ the font has no glyph for these }
procedure ShapeStringTest_MissingGlyph;

  procedure Check(const Text: UnicodeString);
  var R: TShapeResult;
  begin
    R := ShapeText(Text, Latin);
    EXPECT_EQ(0, R.StartIndex);
    EXPECT_EQ(Length(Text), R.EndIndex);
  end;

begin
  Check(#$FFF0);
  Check(#$FFF0'Hello');
  Check(#$00AD);
end;

{ ------------------------------------------------ more than a run can hold --- }

{ the text is First, Count times C, and Last. The run ends before Last }
procedure CheckMaxGlyphs(const First: UnicodeString; C: WideChar; Count: LongInt; const Last: UnicodeString;
  Font: TFont; const Script: string);
var Text: UnicodeString; R: TShapeResult; Direction: TTextDirection; N, M: LongInt;
begin
  Text := First + Filled(C, Count) + Last;
  N := Length(Text);
  M := Length(Last);
  for Direction in kBothDirections do
  begin
    R := ShapeText(Text, Font, Direction);
    EXPECT_EQ(N, R.NumCharacters);
    EXPECT_EQ(N, R.NumGlyphs);
    if Direction = kLtr then
      EXPECT_EQ(Format('0+%d %d %s, %d+%d %d %s', [N - M, N - M, Script, N - M, M, M, Script]), RunsOf(R))
    else
      { the last characters come first; there it is the glyphs of First that have no room }
      EXPECT_EQ(Format('%d+%d %d %s, 0+%d %d %s', [M, N - M, N - M, Script, M, M, Script]), RunsOf(R));
  end;
end;

{ a run holds 32768 glyphs, and here is one more }
procedure ShapeParameterTest_MaxGlyphsSimple;
begin
  CheckMaxGlyphs('', 'X', 32768, 'X', Latin, kLatn);
end;

{ the cut must not part a letter from its accent }
procedure ShapeParameterTest_MaxGlyphsClusterLatin;
begin
  { the accents have glyphs of their own }
  CheckMaxGlyphs('X'#$0300, 'X', 32769 - 4, 'Z'#$0300, Latin, kLatn);
end;

{ the same with one more, so that the cut would fall within }
procedure ShapeParameterTest_MaxGlyphsClusterLatin2;
begin
  CheckMaxGlyphs('X'#$0300, 'X', 32770 - 4, 'Z'#$0300, Latin, kLatn);
end;

procedure ShapeParameterTest_MaxGlyphsClusterDevanagari;
begin
  { the vowel comes before its letter; the original has one more sign, which our font puts on the vowel's glyph }
  CheckMaxGlyphs('रि', 'र', 32769 - 4, 'रि', Devanagari, kDeva);
end;

{ more accents on one letter than a run can hold: here some are lost }
procedure HarfBuzzShaperTest_OverlyLongGraphemeCluster;
begin
  EXPECT_EQ('0+35001 32768 Latn, 35001+1 1 Latn', RunsOf(ShapeText('e' + Filled(#$0301, 35000) + 'X', Latin)));
end;

{ signs that are not seen at both ends }
procedure ShapeParameterTest_ZeroWidthSpace;
const kText: UnicodeString = #$200B#$200B#$0627#$0631#$062F#$0648#$200B#$200B;
var Direction: TTextDirection; R: TShapeResult;
begin
  for Direction in kBothDirections do
  begin
    R := ShapeText(kText, Arabic, Direction);
    EXPECT_EQ(0, R.StartIndex);
    EXPECT_EQ(8, R.EndIndex);
  end;
end;

{ a wide space and a sign must not come from two fonts }
procedure HarfBuzzShaperTest_IdeographicSpace;
var Description: TFontDescription;
begin
  Description := TestDescription('Arimo', 12);
  Description.Locale := TLayoutLocale.Get(TAtomicString.Create('ja'));
  { both from one font }
  EXPECT_EQ(1, Length(ShapeText(#$3001#$3000, FontOf(Description)).GetRunFontData));
end;

{ -------------------------------------------------- letter-spacing --- }

{ the width with so much space added after each letter }
function WidthWithSpacing(const Text: UnicodeString; Spacing: Single): Single;
var Description: TFontDescription; Applied: TShapeResultSpacing; R: TShapeResult;
begin
  Description := TestDescription('Arimo', 12);
  Description.LetterSpacingLength := TLength.FromPixels(Spacing);
  Applied := TShapeResultSpacing.Create(Text);
  Applied.SetSpacing(Description);
  R := ShapeText(Text, Latin);
  R.ApplySpacing(Applied);
  Result := R.Width;
end;

{ five letters, each 5 closer }
procedure HarfBuzzShaperTest_NegativeLetterSpacing;
begin
  EXPECT_DOUBLE_EQ(5 * 5, ShapeText('Hello', Latin).Width - WidthWithSpacing('Hello', -5));
end;

{ none of these may crash: less space than a letter has, signs that belong
  together, parts of a text }
procedure HarfBuzzShaperTest_NoCrash;
const kEmoji: UnicodeString = #$270C#$200D#$D83C#$DFFF#$270C#$200D#$D83C#$DFFC;
var CharWidth: Single;
begin
  CharWidth := ShapeText('0', Latin).Width;
  WidthWithSpacing('00000', -CharWidth);
  WidthWithSpacing('00000', -2 * CharWidth);
  ShapeText(kEmoji, Latin);
  ShapeText('Hello world', Latin, kRtl).SubRange(4, 7);
  ShapeText('سلام', Arabic, kRtl).SubRange(2, 4).PositionForOffset(0);
  EXPECT_TRUE(ShapeText(#$1DDE#$A74A, Latin).PartCount >= 1);
end;

{ ------------------------------------- which character is where --- }

{ the glyphs of some characters in a text from right to left }
procedure GlyphDataRangeTest_Data;

  procedure Check(const Text: UnicodeString; Start, End_, StartGlyph, EndGlyph: LongInt);
  var Run: TShapeResultRun; Range: TGlyphDataRange;
  begin
    Run := ShapeText(Text, Arabic, kRtl).Runs[0];
    Range := Run.FindGlyphDataRange(Run.AllGlyphs, Start, End_);
    EXPECT_EQ(StartGlyph, Range.Start);
    EXPECT_EQ(EndGlyph, Range.Start + Range.Size);
  end;

const
  kJoiners: UnicodeString = #$0639#$200D#$200D#$0639#$200D#$200D#$0639;
begin
  { a letter and its vowel: two glyphs, both of character 0 }
  Check(#$05E9#$05B0, 0, 1, 0, 2);
  { their characters are 6 3 3 3 0 0 0 }
  Check(kJoiners, 0, 1, 4, 7);
  Check(kJoiners, 2, 5, 1, 4);
  Check(kJoiners, 4, 7, 0, 1);
end;

{ what is at a place on the line }
procedure OffsetForPositionTest_Data;
const
  kText: UnicodeString = '01234';
  { the position; the character there from left to right, and from right to left; the caret after a click; what fits
    on a line, of a text from left to right, with a line in each direction; and the same of one from right to left }
  kData: array[0..15, 0..8] of Single = (
    (-1, 0, 5, 0, 5, 0, 0, 5, 5), (0, 0, 5, 0, 5, 0, 0, 5, 5), (4, 0, 4, 0, 5, 0, 1, 5, 4), (6, 0, 4, 1, 4, 0, 1, 5, 4),
    (9.9, 0, 4, 1, 4, 0, 1, 5, 4), (10.1, 1, 3, 1, 4, 1, 2, 4, 3), (14, 1, 3, 1, 4, 1, 2, 4, 3),
    (16, 1, 3, 2, 3, 1, 2, 4, 3), (20.1, 2, 2, 2, 3, 2, 3, 3, 2), (24, 2, 2, 2, 3, 2, 3, 3, 2),
    (26, 2, 2, 3, 2, 2, 3, 3, 2), (44, 4, 0, 4, 1, 4, 5, 1, 0), (46, 4, 0, 5, 0, 4, 5, 1, 0),
    (50, 5, 0, 5, 0, 5, 5, 0, 0), (51, 5, 0, 5, 0, 5, 5, 0, 0), (60, 5, 0, 5, 0, 5, 5, 0, 0));
var I, First: LongInt; Whole, R: TShapeResult; Direction: TTextDirection;
begin
  for Direction in kBothDirections do
  begin
    { of two runs }
    First := IfThen(Direction = kLtr, 2, 3);
    Whole := ShapeText(kText, CreateTestFont('Ahem', 10), Direction);
    R := Whole.SubRange(0, First);
    Whole.CopyRange(First, 5, R);
    for I := 0 to High(kData) do
    begin
      EXPECT_EQ(Trunc(kData[I, 1 + Ord(Direction)]), R.OffsetForPosition(kData[I, 0]));
      EXPECT_EQ(Trunc(kData[I, 3 + Ord(Direction)]), R.CaretOffsetForHitTest(kData[I, 0], SV(kText)));
      EXPECT_EQ(Trunc(kData[I, 5 + 2 * Ord(Direction)]), R.OffsetToFit(kData[I, 0], kLtr));
      EXPECT_EQ(Trunc(kData[I, 6 + 2 * Ord(Direction)]), R.OffsetToFit(kData[I, 0], kRtl));
    end;
  end;
end;

{ where a character begins }
procedure HarfBuzzShaperTest_PositionForOffsetLatin;
var Shaper: THarfBuzzShaper; Font: TFont; R: TShapeResult;
begin
  Font := Latin;
  Shaper := THarfBuzzShaper.Create(kHello);
  R := Shaper.Shape(Font, kLtr);
  EXPECT_DOUBLE_EQ(0, R.PositionForOffset(0));
  EXPECT_NEAR(Shaper.Shape(Font, kLtr, 0, 5).Width, R.PositionForOffset(5), 1);
  EXPECT_NEAR(Shaper.Shape(Font, kLtr, 6, 11).Width, R.PositionForOffset(11) - R.PositionForOffset(6), 1);
  EXPECT_NEAR(R.Width, R.PositionForOffset(12), 0.1);
end;

{ from right to left, so the end is at the left }
procedure HarfBuzzShaperTest_PositionForOffsetArabic;
var R: TShapeResult;
begin
  R := ShapeText(kArabicWord, Arabic, kRtl);
  EXPECT_DOUBLE_EQ(0, R.PositionForOffset(3));
  EXPECT_NEAR(R.Width, R.PositionForOffset(0), 0.1);
end;

{ the caret of each place is found there again, by the table too }
procedure CheckPositions(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Cached: Boolean);
var R: TShapeResult; I: LongInt;
begin
  R := ShapeText(Text, Font, Direction);
  if Cached then R.EnsurePositionData;
  for I := 0 to Length(Text) do
    if Cached then EXPECT_EQ(I, R.CachedOffsetForPosition(R.CachedPositionForOffset(I)))
    else EXPECT_EQ(I, R.CaretOffsetForHitTest(R.PositionForOffset(I), SV(Text)));
end;

procedure HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetLatin;
begin
  CheckPositions(kHello, Latin, kLtr, False);
end;

procedure HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetArabic;
begin
  CheckPositions(kArabicWord, Arabic, kRtl, False);
end;

procedure HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetMixed;
begin
  CheckPositions(kMixed, Latin, kLtr, False);
end;

{ with a table, which is quicker if it is asked often }
procedure HarfBuzzShaperTest_CachedOffsetPositionMappingForOffsetLatin;
begin
  CheckPositions(kHello, Latin, kLtr, True);
end;

procedure HarfBuzzShaperTest_CachedOffsetPositionMappingArabic;
begin
  CheckPositions(kArabicWord, Arabic, kRtl, True);
end;

procedure HarfBuzzShaperTest_CachedOffsetPositionMappingMixed;
begin
  CheckPositions(kMixed, Latin, kLtr, True);
end;

{ two characters for the reader, of 3 and 2 }
function ClusterPositions(Direction: TTextDirection): TShapeResult;
begin
  Result := ShapeText('रिंती', Devanagari, Direction);
  Result.EnsurePositionData;
  EXPECT_TRUE(Result.CachedPositionForOffset(0) = Result.CachedPositionForOffset(1));
  EXPECT_TRUE(Result.CachedPositionForOffset(0) = Result.CachedPositionForOffset(2));
  EXPECT_TRUE(Result.CachedPositionForOffset(3) = Result.CachedPositionForOffset(4));
  EXPECT_TRUE(Result.CachedPositionForOffset(3) > 0);
end;

{ the vowel and its letter begin at the same place }
procedure HarfBuzzShaperTest_PositionForOffsetMultiGlyphClusterLtr;
begin
  EXPECT_TRUE(ClusterPositions(kLtr).CachedPositionForOffset(0) = 0);
end;

{ from right to left }
procedure HarfBuzzShaperTest_PositionForOffsetMultiGlyphClusterRtl;
var R: TShapeResult;
begin
  R := ClusterPositions(kRtl);
  EXPECT_TRUE(R.CachedPositionForOffset(3) < R.CachedPositionForOffset(0));
end;

{ -------------------------------------------------------- copies --- }

{ two parts and the whole of it: the parts know where they belong, and fit
  together again }
procedure CheckCopies(Whole, First, Second: TShapeResult; Point, Count: LongInt);
var Composite: TShapeResult;
begin
  EXPECT_EQ(Point, First.NumCharacters);
  EXPECT_EQ(0, First.StartIndex);
  EXPECT_EQ(Point, First.EndIndex);
  EXPECT_EQ(Count - Point, Second.NumCharacters);
  EXPECT_EQ(Point, Second.StartIndex);
  EXPECT_EQ(Count, Second.EndIndex);
  Composite := TShapeResult.Create(0, 0, Whole.Direction);
  First.CopyRange(0, Point, Composite);
  Second.CopyRange(0, Count, Composite);
  EXPECT_EQ(Count, Composite.NumCharacters);
  EXPECT_EQ(CharacterIndexes(Whole), CharacterIndexes(Composite));
end;

{ the same texts for two tests }
type
  TCopyRangeProc = procedure(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Point: LongInt);

procedure CopyRangeTests(Check: TCopyRangeProc);
begin
  Check('ABC', Latin, kLtr, 1);
  Check('ولي', Arabic, kRtl, 1);
  { three runs, and the point is in the second }
  Check('日Hello日日', Latin, kLtr, 3);
  Check('ولي AB بت', Arabic, kRtl, 5);
end;

{ the parts are copied from the whole }
procedure CheckSplit(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Point: LongInt);
var R, First, Second: TShapeResult;
begin
  R := ShapeText(Text, Font, Direction);
  First := TShapeResult.Create(0, 0, Direction);
  R.CopyRange(0, Point, First);
  Second := TShapeResult.Create(0, 0, Direction);
  R.CopyRange(Point, Length(Text), Second);
  CheckCopies(R, First, Second, Point, Length(Text));
end;

procedure ShapeResultCopyRangeTest_Split;
begin
  CopyRangeTests(CheckSplit);
end;

{ the parts are shaped by themselves }
procedure CheckShapeRange(const Text: UnicodeString; Font: TFont; Direction: TTextDirection; Point: LongInt);
var Shaper: THarfBuzzShaper;
begin
  Shaper := THarfBuzzShaper.Create(Text);
  CheckCopies(Shaper.Shape(Font, Direction), Shaper.Shape(Font, Direction, 0, Point),
    Shaper.Shape(Font, Direction, Point, Length(Text)), Point, Length(Text));
end;

procedure ShapeResultCopyRangeTest_ShapeRange;
begin
  CopyRangeTests(CheckShapeRange);
end;

{ cut at Ends and put together again }
procedure CheckCopyRangeInto(const Text: UnicodeString; const Ends: array of LongInt);
{ the widths and all places must be the same }
var R, Composite: TShapeResult; Start, End_, I: LongInt;
begin
  R := ShapeText(Text, Latin);
  Composite := TShapeResult.Create(0, 0, kLtr);
  Start := 0;
  for End_ in Ends do
  begin
    R.CopyRange(Start, End_, Composite);
    Start := End_;
  end;
  EXPECT_EQ(R.NumCharacters, Composite.NumCharacters);
  EXPECT_TRUE(R.SnappedWidth = Composite.SnappedWidth);
  EXPECT_NEAR(R.Width, Composite.Width, 0.1);
  for I := 0 to Length(Text) do EXPECT_NEAR(R.PositionForOffset(I), Composite.PositionForOffset(I), 0.001);
end;

procedure HarfBuzzShaperTest_ShapeResultCopyRangeIntoLatin;
begin
  CheckCopyRangeInto('Testing ShapeResult::createSubRun', [10, 20, 30, 33]);
end;

procedure HarfBuzzShaperTest_ShapeResultCopyRangeIntoArabicThaiHanLatin;
begin
  CheckCopyRangeInto('ب ية ภ日b', [4, 6, 8]);
end;

{ a part that begins in one run and ends in another }
procedure ShapeParameterTest_ShapeResultCopyRangeAcrossRuns;
var Direction: TTextDirection; Target: TShapeResult;
begin
  for Direction in kBothDirections do
  begin
    { of two of its three runs }
    Target := TShapeResult.Create(0, 0, Direction);
    ShapeText('日Hello日日', Latin, Direction).CopyRange(5, 7, Target);
    EXPECT_EQ(2, Target.NumCharacters);
  end;
end;

{ a part of the first run, and all of the second }
procedure ShapeParameterTest_ShapeResultCopyRangeContextMultiRuns;
var Direction: TTextDirection; R: TShapeResult;
begin
  for Direction in kBothDirections do
  begin
    R := ShapeText('Hello日日日日', Latin, Direction);
    EXPECT_EQ(2, R.SubRange(2, 4).NumCharacters);
    EXPECT_EQ(4, R.SubRange(5, 9).NumCharacters);
  end;
end;

{ --------------------------------------------- where it is safe to break --- }

{ for each character the next and the last place where the text can be cut
  without shaping it again }
procedure CheckSafe(Result_: TShapeResult; const Next, Previous: array of LongInt);
var I: LongInt;
begin
  for I := 0 to High(Next) do EXPECT_EQ(Next[I], Result_.NextSafeToBreakOffset(I));
  for I := 0 to High(Previous) do EXPECT_EQ(Previous[I], Result_.PreviousSafeToBreakOffset(I));
end;

{ the same must be true for a result that was copied together }
procedure CheckSafeLatin(const Next, Previous: array of LongInt);
var R, Copied: TShapeResult;
begin
  R := ShapeText('ffi ff', Arabic);
  CheckSafe(R, Next, Previous);
  Copied := TShapeResult.Create(0, 0, kLtr);
  R.CopyRange(0, 3, Copied);
  R.CopyRange(3, 6, Copied);
  CheckSafe(Copied, Next, Previous);
end;

{ ffi is one glyph, so there is no place within it }
procedure HarfBuzzShaperTest_SafeToBreakLatinCommonLigatures;
begin
  CheckSafeLatin([0, 3, 3, 3, 4, 6, 6], []);
end;

procedure HarfBuzzShaperTest_SafeToBreakPreviousLatinCommonLigatures;
begin
  CheckSafeLatin([], [0, 0, 0, 3, 4, 4, 6]);
end;

{ the same in Arabic, from right to left }
procedure HarfBuzzShaperTest_SafeToBreakArabicCommonLigatures;
begin
  CheckSafe(ShapeText('كسر الاختبار', Arabic, kRtl), [0, 3, 3, 3, 4, 5, 7, 7, 11, 11, 11, 11, 12],
    [0, 0, 0, 3, 4, 5, 5, 7, 7, 7, 7, 11, 12]);
end;

procedure HarfBuzzShaperTest_SafeToBreakU0635;
begin
  { they all hang together }
  CheckSafe(ShapeText('صصصصص', Arabic, kRtl), [0, 5, 5, 5, 5, 5], [0, 0, 0, 0, 0, 5]);
end;

{ runs of the characters 2, 3 to 5 and 8 to 9; 6 and 7 have none }
function CreateMissingRunResult(Direction: TTextDirection): TShapeResult;
begin
  Result := TShapeResult.Create(2, 8, Direction);
  Result.InsertRunForTesting(2, 1, Direction, [0]);
  Result.InsertRunForTesting(3, 3, Direction, [0, 1]);
  Result.InsertRunForTesting(8, 2, Direction, [0]);
end;

{ a gap in the runs, as if a font had failed }
procedure ShapeParameterTest_SafeToBreakMissingRun;
const
  kNext: array[2..9] of LongInt = (2, 3, 4, 6, 8, 8, 8, 10);
  kPrevious: array[2..9] of LongInt = (2, 3, 4, 4, 6, 6, 8, 8);
var Direction: TTextDirection; R: TShapeResult; I: LongInt;
begin
  for Direction in kBothDirections do
  begin
    R := CreateMissingRunResult(Direction);
    EXPECT_EQ(2, R.StartIndex);
    EXPECT_EQ(10, R.EndIndex);
    for I := 2 to 9 do
    begin
      EXPECT_EQ(kNext[I], R.NextSafeToBreakOffset(I));
      EXPECT_EQ(kPrevious[I], R.PreviousSafeToBreakOffset(I));
    end;
  end;
end;

procedure CheckRange(Result_: TShapeResultBase; Start, End_: LongInt);
begin
  EXPECT_EQ(Start, Result_.StartIndex);
  EXPECT_EQ(End_, Result_.EndIndex);
  EXPECT_EQ(End_ - Start, Result_.NumCharacters);
end;

{ parts of a result with a gap keep their numbers }
procedure ShapeParameterTest_CopyRangeMissingRun;
var Direction: TTextDirection; R: TShapeResult;
begin
  for Direction in kBothDirections do
  begin
    R := CreateMissingRunResult(Direction);
    CheckRange(R.SubRange(5, 9), 5, 9);
    { the end, and the beginning, have none }
    CheckRange(R.SubRange(5, 7), 5, 7);
    CheckRange(R.SubRange(7, 9), 7, 9);
  end;
end;

{ there is nothing at all, but still so many characters }
procedure ShapeParameterTest_CopyRangeNoRuns;
var Direction: TTextDirection; R: TShapeResult; Ranges: array[0..0] of TShapeRange;
begin
  for Direction in kBothDirections do
  begin
    R := TShapeResult.Create(0, 2, Direction);
    CheckRange(R.SubRange(0, 1), 0, 1);
    CheckRange(R.SubRange(1, 2), 1, 2);
    Ranges[0].Start := 0;
    Ranges[0].End_ := 1;
    Ranges[0].Target := TShapeResult.Create(0, 0, Direction);
    R.CopyRanges(Ranges);
    CheckRange(Ranges[0].Target, 0, 1);
  end;
end;

{ a view of a part does the same without copying }
procedure ShapeParameterTest_ShapeResultViewMissingRun;
var Direction: TTextDirection; R: TShapeResult;
begin
  for Direction in kBothDirections do
  begin
    R := CreateMissingRunResult(Direction);
    CheckRange(TShapeResultView.Create(R, 5, 9), 5, 9);
    CheckRange(TShapeResultView.Create(R, 5, 7), 5, 7);
    CheckRange(TShapeResultView.Create(R, 7, 9), 7, 9);
  end;
end;

{ ------------------------------------------------------- kerning --- }

{ does the font move letters closer together? Each place is compared }
function KerningIsHappening(Description: TFontDescription; const Text: UnicodeString): Boolean;
var Without, With_: TShapeResult; I: LongInt;
begin
  Description.Kerning := kNoneKerning;
  Without := ShapeText(Text, FontOf(Description));
  Description.Kerning := kAutoKerning;
  With_ := ShapeText(Text, FontOf(Description));
  Result := False;
  for I := 0 to Length(Text) - 1 do Result := Result or (Without.PositionForOffset(I) <> With_.PositionForOffset(I));
end;

{ A and V fit into each other, but only in a line from left to right }
procedure HarfBuzzShaperTest_KerningIsHappeningWorks;
var Description: TFontDescription;
begin
  Description := TestDescription('Arimo', 12);
  EXPECT_TRUE(KerningIsHappening(Description, 'AVOID'));
  EXPECT_FALSE(KerningIsHappening(Description, 'NOID'));
  Description.Orientation := kFontVerticalUpright;
  EXPECT_FALSE(KerningIsHappening(Description, 'AVOID'));
  EXPECT_FALSE(KerningIsHappening(Description, 'NOID'));
end;

procedure RegisterTests;
begin
  UseTestFonts;
  TEST('GlyphDataRangeTest', 'Data', GlyphDataRangeTest_Data);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsLatin', HarfBuzzShaperTest_ResolveCandidateRunsLatin);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsLeadingCommon',
    HarfBuzzShaperTest_ResolveCandidateRunsLeadingCommon);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsUnicodeVariants',
    HarfBuzzShaperTest_ResolveCandidateRunsUnicodeVariants);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsDevanagariCommon',
    HarfBuzzShaperTest_ResolveCandidateRunsDevanagariCommon);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsDevanagariCommonLatinCommon',
    HarfBuzzShaperTest_ResolveCandidateRunsDevanagariCommonLatinCommon);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsArabicThaiHanLatin',
    HarfBuzzShaperTest_ResolveCandidateRunsArabicThaiHanLatin);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsArabicThaiHanLatinTwice',
    HarfBuzzShaperTest_ResolveCandidateRunsArabicThaiHanLatinTwice);
  TEST('HarfBuzzShaperTest', 'ResolveCandidateRunsArabic', HarfBuzzShaperTest_ResolveCandidateRunsArabic);
  TEST('HarfBuzzShaperTest', 'ShapeLatinSegment', HarfBuzzShaperTest_ShapeLatinSegment);
  TEST('HarfBuzzShaperTest', 'ShapeArabicWithContext', HarfBuzzShaperTest_ShapeArabicWithContext);
  TEST('HarfBuzzShaperTest', 'ShapeTabulationCharacters', HarfBuzzShaperTest_ShapeTabulationCharacters);
  TEST('HarfBuzzShaperTest', 'ShapeVerticalUpright', HarfBuzzShaperTest_ShapeVerticalUpright);
  TEST('HarfBuzzShaperTest', 'ShapeVerticalUprightIdeograph', HarfBuzzShaperTest_ShapeVerticalUprightIdeograph);
  TEST('HarfBuzzShaperTest', 'RangeShapeSmallCaps', HarfBuzzShaperTest_RangeShapeSmallCaps);
  TEST('HarfBuzzShaperTest', 'ShapeVerticalMixed', HarfBuzzShaperTest_ShapeVerticalMixed);
  TEST('HarfBuzzShaperTest', 'IdeographicSpace', HarfBuzzShaperTest_IdeographicSpace);
  TEST('HarfBuzzShaperTest', 'NegativeLetterSpacing', HarfBuzzShaperTest_NegativeLetterSpacing);
  TEST('HarfBuzzShaperTest', 'NoCrash', HarfBuzzShaperTest_NoCrash);
  TEST('HarfBuzzShaperTest', 'PositionForOffsetLatin', HarfBuzzShaperTest_PositionForOffsetLatin);
  TEST('HarfBuzzShaperTest', 'PositionForOffsetArabic', HarfBuzzShaperTest_PositionForOffsetArabic);
  TEST('HarfBuzzShaperTest', 'CaretOffsetForHitTestMatchesPositionForOffsetLatin',
    HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetLatin);
  TEST('HarfBuzzShaperTest', 'CaretOffsetForHitTestMatchesPositionForOffsetArabic',
    HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetArabic);
  TEST('HarfBuzzShaperTest', 'CaretOffsetForHitTestMatchesPositionForOffsetMixed',
    HarfBuzzShaperTest_CaretOffsetForHitTestMatchesPositionForOffsetMixed);
  TEST('HarfBuzzShaperTest', 'CachedOffsetPositionMappingForOffsetLatin',
    HarfBuzzShaperTest_CachedOffsetPositionMappingForOffsetLatin);
  TEST('HarfBuzzShaperTest', 'CachedOffsetPositionMappingArabic',
    HarfBuzzShaperTest_CachedOffsetPositionMappingArabic);
  TEST('HarfBuzzShaperTest', 'CachedOffsetPositionMappingMixed',
    HarfBuzzShaperTest_CachedOffsetPositionMappingMixed);
  TEST('HarfBuzzShaperTest', 'PositionForOffsetMultiGlyphClusterLtr',
    HarfBuzzShaperTest_PositionForOffsetMultiGlyphClusterLtr);
  TEST('HarfBuzzShaperTest', 'PositionForOffsetMultiGlyphClusterRtl',
    HarfBuzzShaperTest_PositionForOffsetMultiGlyphClusterRtl);
  TEST('HarfBuzzShaperTest', 'ShapeResultCopyRangeIntoLatin', HarfBuzzShaperTest_ShapeResultCopyRangeIntoLatin);
  TEST('HarfBuzzShaperTest', 'ShapeResultCopyRangeIntoArabicThaiHanLatin',
    HarfBuzzShaperTest_ShapeResultCopyRangeIntoArabicThaiHanLatin);
  TEST('HarfBuzzShaperTest', 'ShapeResultCopyRangeSegmentGlyphBoundingBox',
    HarfBuzzShaperTest_ShapeResultCopyRangeSegmentGlyphBoundingBox);
  TEST('HarfBuzzShaperTest', 'SafeToBreakLatinCommonLigatures', HarfBuzzShaperTest_SafeToBreakLatinCommonLigatures);
  TEST('HarfBuzzShaperTest', 'SafeToBreakPreviousLatinCommonLigatures',
    HarfBuzzShaperTest_SafeToBreakPreviousLatinCommonLigatures);
  TEST('HarfBuzzShaperTest', 'SafeToBreakArabicCommonLigatures',
    HarfBuzzShaperTest_SafeToBreakArabicCommonLigatures);
  TEST('HarfBuzzShaperTest', 'SafeToBreakU0635', HarfBuzzShaperTest_SafeToBreakU0635);
  TEST('HarfBuzzShaperTest', 'KerningIsHappeningWorks', HarfBuzzShaperTest_KerningIsHappeningWorks);
  TEST('HarfBuzzShaperTest', 'OverlyLongGraphemeCluster', HarfBuzzShaperTest_OverlyLongGraphemeCluster);
  TEST('OffsetForPositionTest', 'Data', OffsetForPositionTest_Data);
  TEST('ShapeParameterTest', 'MaxGlyphsSimple', ShapeParameterTest_MaxGlyphsSimple);
  TEST('ShapeParameterTest', 'MaxGlyphsClusterLatin', ShapeParameterTest_MaxGlyphsClusterLatin);
  TEST('ShapeParameterTest', 'MaxGlyphsClusterLatin2', ShapeParameterTest_MaxGlyphsClusterLatin2);
  TEST('ShapeParameterTest', 'MaxGlyphsClusterDevanagari', ShapeParameterTest_MaxGlyphsClusterDevanagari);
  TEST('ShapeParameterTest', 'ZeroWidthSpace', ShapeParameterTest_ZeroWidthSpace);
  TEST('ShapeParameterTest', 'ShapeResultCopyRangeAcrossRuns', ShapeParameterTest_ShapeResultCopyRangeAcrossRuns);
  TEST('ShapeParameterTest', 'ShapeResultCopyRangeContextMultiRuns',
    ShapeParameterTest_ShapeResultCopyRangeContextMultiRuns);
  TEST('ShapeParameterTest', 'SafeToBreakMissingRun', ShapeParameterTest_SafeToBreakMissingRun);
  TEST('ShapeParameterTest', 'CopyRangeMissingRun', ShapeParameterTest_CopyRangeMissingRun);
  TEST('ShapeParameterTest', 'CopyRangeNoRuns', ShapeParameterTest_CopyRangeNoRuns);
  TEST('ShapeParameterTest', 'ShapeResultViewMissingRun', ShapeParameterTest_ShapeResultViewMissingRun);
  TEST('ShapeResultCopyRangeTest', 'Split', ShapeResultCopyRangeTest_Split);
  TEST('ShapeResultCopyRangeTest', 'ShapeRange', ShapeResultCopyRangeTest_ShapeRange);
  TEST('ShapeStringTest', 'MissingGlyph', ShapeStringTest_MissingGlyph);
end;

end.
