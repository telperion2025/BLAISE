{ shape_result_unittest - tests of blink.shape_result and blink.shape_result_spacing.
  After Chromium 150's shape_result_run_test.cc, shape_result_test.cc,
  shape_result_view_test.cc and shape_result_spacing_test.cc in third_party/blink/
  renderer/platform/fonts/shaping. Copyright 2015-2025 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: CaretPositionForOffsets, CaretOffsetForHitTest and ExpandRange, whose
  numbers are those of other fonts (tools/text.py compares with Chromium);
  ShapeResultCursorTest, as there is no such class here; and
  ComputeInkBoundsWithNonZeroOffset, which the original does not run. }
unit shape_result_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses SysUtils, Math, base.strings.string_view, icu.uscript, gfx.geometry, blink.layout_unit, blink.length,
  blink.text_direction, blink.font_description, blink.font, blink.simple_font_data, blink.run_segmenter,
  blink.justification_opportunity, blink.shape_result_spacing, blink.shape_result, blink.harfbuzz_shaper,
  harfbuzz.unicode, blaise.testing, shaping_fonts;

{ which character a letter's shape belongs to, which shape, and how far it goes }
type
  TGlyphInfo = record
    CharacterIndex: LongInt;
    Glyph: Word;
    Advance: Single;
  end;
  TGlyphInfos = array of TGlyphInfo;

{ a short name, as there are so many of these }
function V(X, Y: Single): TVector2dF;
begin
  Result := TVector2dF.Create(X, Y);
end;

{ what ForEachGlyph says of each }
function GlyphsOf(Result_: TShapeResultBase): TGlyphInfos;
var List: TGlyphInfos;

  procedure Add(CharacterIndex: LongInt; Glyph: TGlyph; const Offset: TGlyphOffset; TotalAdvance: Single;
    IsHorizontal: Boolean; Rotation: TCanvasRotationInVertical; FontData: TSimpleFontData);
  begin
    SetLength(List, Length(List) + 1);
    List[High(List)].CharacterIndex := CharacterIndex;
    List[High(List)].Glyph := Glyph;
    List[High(List)].Advance := TotalAdvance;
  end;

begin
  List := nil;
  Result_.ForEachGlyph(0, Add);
  Result := List;
end;

{ Count glyphs of A are those of B from From on. Their places may differ by where the first one is }
function SameGlyphs(const A, B: TGlyphInfos; From, Count: LongInt): Boolean;
var I: LongInt;
begin
  Result := (Length(A) >= Count) and (Length(B) >= From + Count);
  if not Result then Exit;
  for I := 0 to Count - 1 do
    Result := Result and (A[I].Glyph = B[From + I].Glyph)
      and (Abs((A[I].Advance - A[0].Advance) - (B[From + I].Advance - B[From].Advance)) < 0.0001);
end;

{ a font with Latin letters }
function Latin: TFont;
begin
  Result := CreateTestFont('Arimo', 12);
end;

{ a font with Arabic letters }
function Arabic: TFont;
begin
  Result := CreateTestFont('DejaVu Sans', 12);
end;

{ from text to the shapes of its letters }
function ShapeText(const Text: UnicodeString; Font: TFont;
  Direction: TTextDirection = TTextDirection.kLtr): TShapeResult;
begin
  Result := THarfBuzzShaper.Create(Text).Shape(Font, Direction);
end;

{ a result to which others can be added }
function Empty(Direction: TTextDirection): TShapeResult;
begin
  Result := TShapeResult.Create(0, 0, Direction);
end;

{ a part, and where it is to go }
function Range(Start, End_: LongInt; Direction: TTextDirection): TShapeRange;
begin
  Result.Start := Start;
  Result.End_ := End_;
  Result.Target := Empty(Direction);
end;

{ ------------------------------------------------ ShapeResultRunTest --- }

{ a piece of text in one font, without real letters }
function CreateTestRun(NumGlyphs, NumCharacters: LongInt): TShapeResultRun;
begin
  Result := TShapeResultRun.Create(Latin.PrimaryFont, kHbLtr, kRegularRotation, HbTag('Latn'), 0, NumGlyphs,
    NumCharacters);
end;

{ most letters are where they belong, so there is a list of offsets only if it is
  needed }
procedure ShapeResultRunTest_GlyphDataCopyConstructor;
var Run, Other: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Other := TShapeResultRun.CreateCopy(Run);
  EXPECT_EQ(0, Length(Other.Offsets));
  Run.SetOffsetAt(0, V(1, 1));
  EXPECT_EQ(2, Length(Run.Offsets));
  Other := TShapeResultRun.CreateCopy(Run);
  EXPECT_EQ(2, Length(Other.Offsets));
  EXPECT_TRUE(Other.Offsets[0] = V(1, 1));
end;

{ the same when only a part is copied }
procedure ShapeResultRunTest_GlyphDataCopyFromRange;
var Run, Other: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Other := CreateTestRun(2, 2);
  Other.CopyFromRange(Run, Run.AllGlyphs);
  EXPECT_EQ(0, Length(Other.Offsets));
  Run.SetOffsetAt(0, V(1, 1));
  Other := CreateTestRun(2, 2);
  Other.CopyFromRange(Run, Run.AllGlyphs);
  EXPECT_EQ(2, Length(Other.Offsets));
  EXPECT_TRUE(Other.Offsets[0] = V(1, 1));
end;

{ for text from right to left }
procedure ShapeResultRunTest_GlyphDataReverse;
var Run: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Run.ReverseGlyphs;
  EXPECT_EQ(0, Length(Run.Offsets));
  Run.SetOffsetAt(0, V(1, 1));
  Run.ReverseGlyphs;
  EXPECT_TRUE(Run.Offsets[0] = V(0, 0));
  EXPECT_TRUE(Run.Offsets[1] = V(1, 1));
end;

{ added to what is there }
procedure ShapeResultRunTest_GlyphDataAddOffsetHeightAt;
var Run: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Run.AddOffsetHeightAt(1, 1.5);
  EXPECT_TRUE(Run.Offsets[1] = V(0, 1.5));
  Run.AddOffsetHeightAt(1, 2.0);
  EXPECT_TRUE(Run.Offsets[1] = V(0, 3.5));
end;

procedure ShapeResultRunTest_GlyphDataAddOffsetWidthAt;
var Run: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Run.AddOffsetWidthAt(1, 1.5);
  EXPECT_TRUE(Run.Offsets[1] = V(1.5, 0));
  Run.AddOffsetWidthAt(1, 2.0);
  EXPECT_TRUE(Run.Offsets[1] = V(3.5, 0));
end;

{ an offset of 0 needs no list }
procedure ShapeResultRunTest_GlyphDataSetAt;
var Run: TShapeResultRun;
begin
  Run := CreateTestRun(2, 2);
  Run.SetOffsetAt(0, V(0, 0));
  EXPECT_EQ(0, Length(Run.Offsets));
  Run.SetOffsetAt(1, V(1, 1));
  EXPECT_TRUE(Run.Offsets[1] = V(1, 1));
end;

{ cuts off the end }
procedure ShapeResultRunTest_GlyphDataShrink;
var Run: TShapeResultRun;
begin
  Run := CreateTestRun(3, 3);
  Run.Shrink(2);
  EXPECT_EQ(2, Run.NumGlyphs);
  Run.Shrink(1);
  EXPECT_EQ(1, Run.NumGlyphs);
  EXPECT_EQ(0, Length(Run.Offsets));
  Run := CreateTestRun(3, 3);
  Run.SetOffsetAt(0, V(1, 0));
  Run.SetOffsetAt(1, V(2, 0));
  Run.SetOffsetAt(2, V(3, 0));
  Run.Shrink(2);
  EXPECT_EQ(2, Run.NumGlyphs);
  EXPECT_EQ(2, Length(Run.Offsets));
  EXPECT_TRUE(Run.Offsets[1] = V(2, 0));
  { it is that short already }
  Run.Shrink(2);
  EXPECT_EQ(2, Length(Run.Offsets));
  Run.Shrink(1);
  EXPECT_EQ(1, Length(Run.Offsets));
  EXPECT_TRUE(Run.Offsets[0] = V(1, 0));
end;

{ --------------------------------------------------- ShapeResultTest --- }

{ CopyRanges gives the same as SubRange. Bounds are where the ranges begin and end }
procedure TestCopyRanges(Result_: TShapeResult; const Bounds: array of LongInt; Direction: TTextDirection);
var Ranges: array of TShapeRange; I: LongInt; Glyphs, Reference: TGlyphInfos;
begin
  SetLength(Ranges, Length(Bounds) div 2);
  for I := 0 to High(Ranges) do Ranges[I] := Range(Bounds[I * 2], Bounds[I * 2 + 1], Direction);
  Result_.CopyRanges(Ranges);
  for I := 0 to High(Ranges) do
  begin
    { what was copied, and what should be there }
    Glyphs := GlyphsOf(Ranges[I].Target);
    Reference := GlyphsOf(Result_.SubRange(Ranges[I].Start, Ranges[I].End_));
    EXPECT_EQ(Ranges[I].End_ - Ranges[I].Start, Length(Glyphs));
    EXPECT_EQ(Length(Glyphs), Length(Reference));
    EXPECT_TRUE(SameGlyphs(Glyphs, Reference, 0, Length(Glyphs)));
  end;
end;

{ parts that follow each other }
const
  kLatinRanges: array[0..7] of LongInt = (0, 10, 10, 20, 20, 30, 30, 38);
  kArabicRanges: array[0..7] of LongInt = (0, 4, 4, 7, 7, 10, 10, 15);
  kLatinText: UnicodeString = 'Testing ShapeResultIterator::CopyRange';
  kArabicText: UnicodeString = 'نصاختبارالعربية';

{ Latin letters in one piece }
procedure ShapeResultTest_CopyRangeLatin;
begin
  TestCopyRanges(ShapeText(kLatinText, Latin), kLatinRanges, TTextDirection.kLtr);
end;

{ several results behind each other }
function ShapeParts(const Text: UnicodeString; const Ends: array of LongInt; Font: TFont;
  Direction: TTextDirection): TShapeResult;
var Start, End_: LongInt;
begin
  Result := Empty(Direction);
  Start := 0;
  for End_ in Ends do
  begin
    ShapeText(Copy(Text, Start + 1, End_ - Start), Font, Direction).CopyRange(0, End_ - Start, Result);
    Start := End_;
  end;
end;

{ in several pieces, which end elsewhere than the parts }
procedure ShapeResultTest_CopyRangeLatinMultiRun;
begin
  TestCopyRanges(ShapeParts(kLatinText, [5, 7, 32, 38], Latin, TTextDirection.kLtr), kLatinRanges, TTextDirection.kLtr);
end;

{ some of the text is in no part }
procedure ShapeResultTest_CopyRangeLatinMultiRunWithHoles;
begin
  TestCopyRanges(ShapeParts('Testing copying a range with holes', [5, 7, 32, 34], Latin, TTextDirection.kLtr),
    [4, 17, 20, 23, 25, 31], TTextDirection.kLtr);
end;

{ the same from right to left }
procedure ShapeResultTest_CopyRangeArabic;
begin
  TestCopyRanges(ShapeText(kArabicText, Arabic, TTextDirection.kRtl), kArabicRanges, TTextDirection.kRtl);
end;

procedure ShapeResultTest_CopyRangeArabicMultiRun;
begin
  TestCopyRanges(ShapeParts(kArabicText, [2, 9, 15], Arabic, TTextDirection.kRtl), kArabicRanges, TTextDirection.kRtl);
end;

{ may a line begin here without shaping the text again? }
procedure IsStartSafeToBreakDataTest_IsStartSafeToBreakData;

  procedure Check(Expected: Boolean; const Text: UnicodeString; Direction: TTextDirection = TTextDirection.kLtr;
    Start: LongInt = 0; End_: LongInt = 0);
  var R: TShapeResult;
  begin
    R := ShapeText(Text, Latin, Direction);
    if End_ <> 0 then R := R.SubRange(Start, End_);
    EXPECT_EQ(Expected, R.IsStartSafeToBreak);
  end;

begin
  Check(True, 'XX');
  Check(True, 'XX', TTextDirection.kRtl);
  Check(True, 'XX', TTextDirection.kLtr, 1, 2);
  Check(True, 'XX', TTextDirection.kRtl, 1, 2);
  { A and V are nearer to each other than others }
  Check(False, 'AV', TTextDirection.kLtr, 1, 2);
  Check(False, 'AV', TTextDirection.kRtl, 1, 2);
  { in the middle of what is one character for the reader }
  Check(False, ' '#$06D7, TTextDirection.kLtr, 1, 2);
  Check(False, ' '#$06D7, TTextDirection.kRtl, 1, 2);
  Check(False, ' '#$06D7'.', TTextDirection.kLtr, 1, 3);
  Check(False, ' '#$06D7'.', TTextDirection.kRtl, 1, 3);
end;

{ first all of these places are safe, and then they are not }
procedure CheckAddUnsafe(Result_: TShapeResult; const Offsets: array of LongInt);
var Offset: LongInt;
begin
  for Offset in Offsets do EXPECT_EQ(Offset, Result_.NextSafeToBreakOffset(Offset));
  Result_.AddUnsafeToBreak(Offsets);
  Result_.EnsurePositionData;
  for Offset in Offsets do
  begin
    EXPECT_TRUE(Result_.NextSafeToBreakOffset(Offset) <> Offset);
    EXPECT_TRUE(Result_.CachedNextSafeToBreakOffset(Offset) <> Offset);
  end;
end;

{ the Japanese letter needs another font }
procedure ShapeResultTest_AddUnsafeToBreakLtr;
begin
  { two runs }
  CheckAddUnsafe(ShapeText('ABCあDEFG', Latin), [2, 5]);
end;

procedure ShapeResultTest_AddUnsafeToBreakRtl;
begin
  CheckAddUnsafe(ShapeText('אבגדהו', Arabic, TTextDirection.kRtl), [2, 5]);
end;

{ the text begins with something that is not shaped }
procedure ShapeResultTest_AddUnsafeToBreakRange;
var Text: UnicodeString;
begin
  Text := '0ABCあDEFG';
  CheckAddUnsafe(THarfBuzzShaper.Create(Text).Shape(Latin, TTextDirection.kLtr, 1, Length(Text)), [2, 5, 7]);
end;

{ the box around all that is black }
procedure ShapeResultTest_ComputeInkBoundsWithZeroOffset;
var R: TShapeResult; Bounds: TRectF;
begin
  R := ShapeText('abc', Latin);
  EXPECT_EQ(0, Length(R.Runs[0].Offsets));
  Bounds := R.ComputeInkBounds;
  EXPECT_FALSE(Bounds.IsEmpty);
  { above the baseline, and hardly wider than the text }
  EXPECT_TRUE((Bounds.Y < -8) and (Bounds.Y > -10) and (Bounds.X >= 0) and (Bounds.Width < R.Width + 1));
end;

{ a little room between Chinese and Latin letters }
procedure TextAutoSpaceResultText_AddAutoSpacingToIdeograph;

  procedure Check(const Text: UnicodeString; const Places: array of LongInt);
  var R: TShapeResult; Offsets: array of TOffsetWithSpacing; Before: array of Single; I, J: LongInt; Sum: Single;
  begin
    R := ShapeText(Text, Latin);
    SetLength(Before, Length(Text));
    { where the letters were before }
    for I := 0 to High(Before) do Before[I] := R.PositionForOffset(I);
    SetLength(Offsets, Length(Places));
    for I := 0 to High(Places) do
    begin
      Offsets[I].Offset := Places[I];
      Offsets[I].Spacing := 0.1 * (I + 1);
    { each one gets another width }
    end;
    R.ApplyTextAutoSpacing(Offsets);
    Sum := 0;
    J := 0;
    for I := 0 to High(Before) do
    begin
      { all that is behind moves as well }
      if (J < Length(Offsets)) and (Offsets[J].Offset = I) then
      begin
        Sum := Sum + Offsets[J].Spacing;
        Inc(J);
      end;
      EXPECT_TRUE(Abs(R.PositionForOffset(I) - Before[I] - Sum) < 1e-4);
    end;
  end;

begin
  Check('Abcあああ', [3]);
  Check('ああ123あああ', [2, 5]);
  Check('ああ123ああ', [2, 5]);
  Check('ああ123ああ', [1, 2, 3, 4, 5, 6, 7]);
end;

{ more room between the letters, and between the words }
procedure ApplyTestSpacing(const Text: UnicodeString; WordSpacing: Single; out Spacing: TShapeResultSpacing);
var Description: TFontDescription;
begin
  Description := TestDescription('DejaVu Sans', 12);
  Description.LetterSpacingLength := TLength.FromPixels(5);
  Description.WordSpacingLength := TLength.FromPixels(WordSpacing);
  Spacing := TShapeResultSpacing.Create(Text);
  EXPECT_TRUE(Spacing.SetSpacing(Description));
  ShapeText(Text, Arabic, TTextDirection.kRtl).ApplySpacing(Spacing);
end;

{ Arabic letters are joined, so there is room only at the spaces }
procedure ShapeResultTest_LetterSpacingAppliedToSpacesInCursiveScripts;
var Spacing: TShapeResultSpacing;
begin
  ApplyTestSpacing('خطَّيَّ النَّصَّ', 20, Spacing);
  EXPECT_TRUE(Spacing.IsLetterSpacingApplied);
  EXPECT_TRUE(Spacing.IsWordSpacingApplied);
end;

{ a single word has no place for it }
procedure ShapeResultTest_LetterSpacingNotAppliedWithinCursiveWord;
var Spacing: TShapeResultSpacing;
begin
  ApplyTestSpacing('خطَّيَّ', 0, Spacing);
  EXPECT_FALSE(Spacing.IsLetterSpacingApplied);
end;

{ goes through what a reader takes for one character }
procedure ShapeResultTest_ForEachGraphemeClustersBoundsCheck;
var R: TShapeResult; Text: UnicodeString; Called: string;

  procedure Add(CharacterIndex: LongInt; TotalAdvance: Single; Graphemes: LongInt; ClusterAdvance: Single;
    Rotation: TCanvasRotationInVertical);
  begin
    Called := Called + IntToStr(CharacterIndex);
  end;

begin
  { the last characters have no glyphs }
  Text := '0123456789';
  R := TShapeResult.Create(0, 10, TTextDirection.kLtr);
  { a piece without any glyphs }
  R.InsertRunForTesting(0, 10, TTextDirection.kLtr, []);
  Called := '';
  R.ForEachGraphemeClusters(SV(Text), 0, 0, 8, 0, Add);
  EXPECT_EQ('01234567', Called);
  { the same for a part of a result }
  Called := '';
  TShapeResultView.Create(R).ForEachGraphemeClusters(SV(Text), 0, 0, 8, 0, Add);
  EXPECT_EQ('01234567', Called);
end;

{ --- not in the original: a click in the middle of the font's letters --- }

procedure CheckHitTest(Result_: TShapeResult; const Text: UnicodeString; const Offsets: array of LongInt);
var I: LongInt; X: Single;
begin
  for I := 0 to High(Offsets) - 1 do
  begin
    { where the cursor stands before this letter }
    X := Result_.CaretPositionForOffset(Offsets[I], SV(Text));
    EXPECT_EQ(Offsets[I], Result_.CaretOffsetForHitTest(X, SV(Text)));
    { a little nearer to the next one }
    X := X * 0.4 + Result_.CaretPositionForOffset(Offsets[I + 1], SV(Text)) * 0.6;
    EXPECT_EQ(Offsets[I + 1], Result_.CaretOffsetForHitTest(X, SV(Text)));
  end;
end;

procedure CaretOffsetForHitTestTest_CaretOffsetForHitTest;
const kFathas: UnicodeString = 'مَ1مَمَ2مَمَمَ3';
begin
  { ff is one glyph }
  CheckHitTest(ShapeText('0ff1ff23fff4', Latin), '0ff1ff23fff4', [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
  { a letter and its vowel are one character for the reader }
  CheckHitTest(ShapeText(kFathas, Arabic, TTextDirection.kRtl), kFathas, [0, 2, 3, 5, 7, 8, 10, 12, 14, 15]);
end;

{ ----------------------------------------------- ShapeResultViewTest --- }

{ a view shows a part of a result and copies nothing }
const
  kSentence: UnicodeString = 'Test run with multiple words and breaking opportunities.';

function S(Source: TShapeResultBase; Start, End_: LongInt): TShapeResultSegment;
begin
  Result := TShapeResultSegment.Create(Source, Start, End_);
end;

{ one part }
procedure ShapeResultViewTest_LatinSingleView;
var R: TShapeResult; Glyphs: TGlyphInfos;

  procedure Check(Start, End_: LongInt);
  var View: TShapeResultView;
  begin
    View := TShapeResultView.Create([S(R, Start, End_)]);
    EXPECT_EQ(Start, View.StartIndex);
    EXPECT_EQ(End_ - Start, View.NumCharacters);
    EXPECT_EQ(End_ - Start, View.NumGlyphs);
    EXPECT_EQ(End_ - Start, Length(GlyphsOf(View)));
    EXPECT_TRUE(SameGlyphs(GlyphsOf(View), Glyphs, Start, End_ - Start));
  end;

begin
  R := ShapeText(kSentence, Latin);
  Glyphs := GlyphsOf(R);
  Check(0, 22);
  Check(14, 41);
  Check(33, 56);
end;

{ the same from right to left }
procedure ShapeResultViewTest_ArabicSingleView;
var R, Reference: TShapeResult; View: TShapeResultView;
begin
  R := ShapeText('عربى نص', Arabic, TTextDirection.kRtl);
  View := TShapeResultView.Create([S(R, 0, 4)]);
  EXPECT_EQ(0, View.StartIndex);
  EXPECT_EQ(4, View.NumCharacters);
  EXPECT_EQ(4, View.NumGlyphs);
  Reference := ShapeText('عربى', Arabic, TTextDirection.kRtl);
  EXPECT_TRUE(SameGlyphs(GlyphsOf(View), GlyphsOf(Reference), 0, 4));
  { what comes first in the text is on the right }
  EXPECT_TRUE(SameGlyphs(GlyphsOf(View), GlyphsOf(R), 3, 4));
  View := TShapeResultView.Create([S(R, 4, 7)]);
  EXPECT_EQ(4, View.StartIndex);
  EXPECT_EQ(3, View.NumCharacters);
  EXPECT_EQ(3, View.NumGlyphs);
end;

{ where a line can end; the view must know it as the result does }
procedure ShapeResultViewTest_PreviousSafeToBreak;
const
  kStart = 59;
  kEnd = 118;
  kText: UnicodeString = '(ב) הבל אמר על דברי הבל ה' + 'עולם, וסמך הֲבֵל אל ה' + 
    'בלים ואם לא ימצא מהשמות שהם על משקל ארץ ' + 'שישתנה חוץ מֵחֲדַר מִשְׁכָּבְךָ (שמות ז׳:כ״ח)';
var R, Part: TShapeResult; View: TShapeResultView; Offset: LongInt;
begin
  R := THarfBuzzShaper.Create(kText).Shape(Arabic, TTextDirection.kRtl, 51, 131);
  View := TShapeResultView.Create(R, kStart, kEnd);
  Part := View.CreateShapeResult;
  Part.EnsurePositionData;
  for Offset := kEnd downto kStart + 1 do
    EXPECT_EQ(Part.CachedPreviousSafeToBreakOffset(Offset), View.PreviousSafeToBreakOffset(Offset));
end;

{ a view of these parts, and a result to which they were copied, are as Text shaped by itself }
procedure CheckComposite(const Segments: array of TShapeResultSegment; const Text: UnicodeString; ExactGlyphs: Boolean);
var View: TShapeResultView; Copied, Reference: TShapeResult; Segment: TShapeResultSegment;
begin
  View := TShapeResultView.Create(Segments);
  Copied := Empty(TTextDirection.kLtr);
  for Segment in Segments do TShapeResult(Segment.Source).CopyRange(Segment.StartIndex, Segment.EndIndex, Copied);
  Reference := ShapeText(Text, Latin);
  EXPECT_EQ(Length(Text), View.NumCharacters);
  EXPECT_EQ(Length(Text), Copied.NumCharacters);
  EXPECT_EQ(Reference.NumGlyphs, View.NumGlyphs);
  EXPECT_TRUE(SameGlyphs(GlyphsOf(View), GlyphsOf(Copied), 0, View.NumGlyphs));
  if ExactGlyphs then EXPECT_TRUE(SameGlyphs(GlyphsOf(View), GlyphsOf(Reference), 0, View.NumGlyphs));
  EXPECT_DOUBLE_EQ(Copied.Width, View.Width);
end;

{ several parts, some of them twice or in another order }
procedure ShapeResultViewTest_LatinMultiRun;
var R: TShapeResult;
begin
  R := ShapeParts('hello world!', [5, 7, 11, 12], Latin, TTextDirection.kLtr);
  EXPECT_TRUE(SameGlyphs(GlyphsOf(R), GlyphsOf(ShapeText('hello world!', Latin)), 0, 12));
  CheckComposite([S(R, 0, 8), S(R, 7, 8), S(R, 10, 11), S(R, 5, 8), S(R, 9, 12)], 'hello wood wold!', True);
end;

procedure ShapeResultViewTest_LatinCompositeView;
var R: TShapeResult;
begin
  R := ShapeText(kSentence, Latin);
  { spaces and capital letters come nearer to each other in the text by itself }
  CheckComposite([S(R, 14, 23), S(R, 33, 55), S(R, 4, 5), S(R, 0, 4)], 'multiple breaking opportunities Test', False);
end;

{ with Chinese letters, which come from another font }
procedure ShapeResultViewTest_MixedScriptsCompositeView;
begin
  CheckComposite([S(ShapeText('Test with multiple 日国 ', Latin), 0, 22), S(ShapeText('and 漢一.', Latin), 0, 7)],
    'Test with multiple 日国 and 漢一.', True);
end;

{ leaves out the end }
procedure ShapeResultViewTest_TrimEndOfView;
var View: TShapeResultView;
begin
  View := TShapeResultView.Create(ShapeText('12345678901234567890', Latin), 5, 20);
  EXPECT_EQ(15, View.NumCharacters);
  EXPECT_EQ(15, View.NumGlyphs);
  { a view of the view }
  View := TShapeResultView.Create(View, 5, 19);
  EXPECT_EQ(14, View.NumCharacters);
  EXPECT_EQ(14, View.NumGlyphs);
end;

{ it must not look for places outside the view }
procedure ShapeResultViewTest_PreviousSafeOffsetInsideView;
var R: TShapeResult;
begin
  R := ShapeText('Blah bla test something. ', Latin);
  EXPECT_EQ(14, TShapeResultView.Create(R, 9, 14).PreviousSafeToBreakOffset(14));
  EXPECT_EQ(24, TShapeResultView.Create(R, 9, 25).PreviousSafeToBreakOffset(24));
end;

{ two characters, together and each alone }
procedure CheckViewsOfTwo(Result_: TShapeResult);

  procedure Check(Start, End_: LongInt);
  var View: TShapeResultView;
  begin
    View := TShapeResultView.Create(Result_, Start, End_);
    EXPECT_EQ(End_ - Start, View.NumCharacters);
    EXPECT_EQ(End_ - Start, View.NumGlyphs);
  end;

begin
  Check(0, 2);
  Check(0, 1);
  Check(1, 2);
end;

{ spaces have no letters, but they have a width }
procedure ShapeResultViewTest_SpacesInLTR;
begin
  CheckViewsOfTwo(TShapeResult.CreateForSpaces(Latin, TTextDirection.kLtr, 0, 2, 8));
end;

procedure ShapeResultViewTest_SpacesInRTL;
begin
  CheckViewsOfTwo(TShapeResult.CreateForSpaces(Latin, TTextDirection.kRtl, 0, 2, 8));
end;

{ the same for tabulators, whose width depends on where they are }
procedure ShapeResultViewTest_TabulationCharactersInLTR;
begin
  CheckViewsOfTwo(TShapeResult.CreateForTabulationCharacters(Latin, TTextDirection.kLtr, TTabSize.Create(8, True), 0, 0,
    2));
end;

procedure ShapeResultViewTest_TabulationCharactersInRTL;
begin
  CheckViewsOfTwo(TShapeResult.CreateForTabulationCharacters(Latin, TTextDirection.kRtl, TTabSize.Create(8, True), 0, 0,
    2));
end;

{ ------------------------------------------------- ShapeResultSpacingTest --- }

{ between how many letters there could be more room, to fill the line }
function ExpansionOpportunityCount(const Text: UnicodeString): LongInt;
var Spacing: TShapeResultSpacing;
begin
  Spacing := TShapeResultSpacing.Create(Text);
  { so much room is to be divided }
  Spacing.BeginExpansionSetup(42 shl 16);
  Spacing.CountOpportunities(kJustifyAuto, SV(Text), TTextDirection.kLtr);
  Spacing.EndExpansionSetup;
  Result := Spacing.ExpansionOpportunityCount;
end;

{ a place without width }
procedure ShapeResultSpacingTest_ExpansionOppotunityCountZws;
begin
  EXPECT_EQ(0, ExpansionOpportunityCount(#$200B));
end;

{ between two Japanese letters, with a sign between them that nobody sees }
procedure ShapeResultSpacingTest_ExpansionOppotunityCountBidiControlAndCjk;
begin
  EXPECT_EQ(1, ExpansionOpportunityCount(#$3042#$2066#$3043));
end;

procedure RegisterTests;
begin
  UseTestFonts;
  TEST('CaretOffsetForHitTestTest', 'CaretOffsetForHitTest', CaretOffsetForHitTestTest_CaretOffsetForHitTest);
  TEST('IsStartSafeToBreakDataTest', 'IsStartSafeToBreakData', IsStartSafeToBreakDataTest_IsStartSafeToBreakData);
  TEST('ShapeResultRunTest', 'GlyphDataCopyConstructor', ShapeResultRunTest_GlyphDataCopyConstructor);
  TEST('ShapeResultRunTest', 'GlyphDataCopyFromRange', ShapeResultRunTest_GlyphDataCopyFromRange);
  TEST('ShapeResultRunTest', 'GlyphDataReverse', ShapeResultRunTest_GlyphDataReverse);
  TEST('ShapeResultRunTest', 'GlyphDataAddOffsetHeightAt', ShapeResultRunTest_GlyphDataAddOffsetHeightAt);
  TEST('ShapeResultRunTest', 'GlyphDataAddOffsetWidthAt', ShapeResultRunTest_GlyphDataAddOffsetWidthAt);
  TEST('ShapeResultRunTest', 'GlyphDataSetAt', ShapeResultRunTest_GlyphDataSetAt);
  TEST('ShapeResultRunTest', 'GlyphDataShrink', ShapeResultRunTest_GlyphDataShrink);
  TEST('ShapeResultSpacingTest', 'ExpansionOppotunityCountZws', ShapeResultSpacingTest_ExpansionOppotunityCountZws);
  TEST('ShapeResultSpacingTest', 'ExpansionOppotunityCountBidiControlAndCjk',
    ShapeResultSpacingTest_ExpansionOppotunityCountBidiControlAndCjk);
  TEST('ShapeResultTest', 'CopyRangeLatin', ShapeResultTest_CopyRangeLatin);
  TEST('ShapeResultTest', 'CopyRangeLatinMultiRun', ShapeResultTest_CopyRangeLatinMultiRun);
  TEST('ShapeResultTest', 'CopyRangeLatinMultiRunWithHoles', ShapeResultTest_CopyRangeLatinMultiRunWithHoles);
  TEST('ShapeResultTest', 'CopyRangeArabic', ShapeResultTest_CopyRangeArabic);
  TEST('ShapeResultTest', 'CopyRangeArabicMultiRun', ShapeResultTest_CopyRangeArabicMultiRun);
  TEST('ShapeResultTest', 'AddUnsafeToBreakLtr', ShapeResultTest_AddUnsafeToBreakLtr);
  TEST('ShapeResultTest', 'AddUnsafeToBreakRtl', ShapeResultTest_AddUnsafeToBreakRtl);
  TEST('ShapeResultTest', 'AddUnsafeToBreakRange', ShapeResultTest_AddUnsafeToBreakRange);
  TEST('ShapeResultTest', 'ComputeInkBoundsWithZeroOffset', ShapeResultTest_ComputeInkBoundsWithZeroOffset);
  TEST('ShapeResultTest', 'LetterSpacingAppliedToSpacesInCursiveScripts',
    ShapeResultTest_LetterSpacingAppliedToSpacesInCursiveScripts);
  TEST('ShapeResultTest', 'LetterSpacingNotAppliedWithinCursiveWord',
    ShapeResultTest_LetterSpacingNotAppliedWithinCursiveWord);
  TEST('ShapeResultTest', 'ForEachGraphemeClustersBoundsCheck', ShapeResultTest_ForEachGraphemeClustersBoundsCheck);
  TEST('ShapeResultViewTest', 'LatinSingleView', ShapeResultViewTest_LatinSingleView);
  TEST('ShapeResultViewTest', 'ArabicSingleView', ShapeResultViewTest_ArabicSingleView);
  TEST('ShapeResultViewTest', 'PreviousSafeToBreak', ShapeResultViewTest_PreviousSafeToBreak);
  TEST('ShapeResultViewTest', 'LatinMultiRun', ShapeResultViewTest_LatinMultiRun);
  TEST('ShapeResultViewTest', 'LatinCompositeView', ShapeResultViewTest_LatinCompositeView);
  TEST('ShapeResultViewTest', 'MixedScriptsCompositeView', ShapeResultViewTest_MixedScriptsCompositeView);
  TEST('ShapeResultViewTest', 'TrimEndOfView', ShapeResultViewTest_TrimEndOfView);
  TEST('ShapeResultViewTest', 'PreviousSafeOffsetInsideView', ShapeResultViewTest_PreviousSafeOffsetInsideView);
  TEST('ShapeResultViewTest', 'SpacesInLTR', ShapeResultViewTest_SpacesInLTR);
  TEST('ShapeResultViewTest', 'SpacesInRTL', ShapeResultViewTest_SpacesInRTL);
  TEST('ShapeResultViewTest', 'TabulationCharactersInLTR', ShapeResultViewTest_TabulationCharactersInLTR);
  TEST('ShapeResultViewTest', 'TabulationCharactersInRTL', ShapeResultViewTest_TabulationCharactersInRTL);
  TEST('TextAutoSpaceResultText', 'AddAutoSpacingToIdeograph', TextAutoSpaceResultText_AddAutoSpacingToIdeograph);
end;

end.
