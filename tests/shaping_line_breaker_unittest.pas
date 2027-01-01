{ shaping_line_breaker_unittest - tests of blink.shaping_line_breaker.
  After Chromium 150's third_party/blink/renderer/platform/fonts/shaping/
  shaping_line_breaker_test.cc. Copyright 2017 The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  ShapeLineWithLucidaFont is with Arimo here. }
unit shaping_line_breaker_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, blink.atomic_string, blink.layout_unit, blink.text_direction, blink.layout_locale, blink.font,
  blink.shape_result, blink.harfbuzz_shaper, blink.shaping_line_breaker, blink.text_break_iterator, blaise.testing,
  shaping_fonts;

const
  kLtr = TTextDirection.kLtr;

{ divides a text into lines, and knows how to shape parts of it anew }
type
  TTestBreaker = class(TShapingLineBreaker)
  private
    FShaper: THarfBuzzShaper;
    FFont: TFont;
    FIterator: TLazyLineBreakIterator;
    FWhole: TShapeResult;
  protected
    function Shape(Start, End_: LongInt; const Options: TShapeOptions): TShapeResult; override;
  public
    { Whole is Text shaped, or a part of that }
    constructor Create(const Text: UnicodeString; BreakType: TLineBreakType = kBreakNormal; Whole: TShapeResult = nil);
    destructor Destroy; override;
    function Part(Start, End_: LongInt): TShapeResult;
    { the break of a line that begins at Start }
    function BreakOf(Start: LongInt; const Space: TLayoutUnit): LongInt;
    { and it must be as wide as Wanted }
    procedure Check(Start: LongInt; const Space: TLayoutUnit; Break: LongInt; Wanted: TShapeResult);
    function BreaksByNext: string;
    function BreaksByPrevious: string;
    property Iterator: TLazyLineBreakIterator read FIterator;
    property Whole: TShapeResult read FWhole;
  end;

constructor TTestBreaker.Create(const Text: UnicodeString; BreakType: TLineBreakType; Whole: TShapeResult);
begin
  { always the same font and language }
  FFont := CreateTestFont('Arimo', 12);
  FShaper := THarfBuzzShaper.Create(Text);
  FIterator := TLazyLineBreakIterator.Create(Text, TLayoutLocale.Get(TAtomicString.Create('en-US')), BreakType);
  if Whole = nil then Whole := FShaper.Shape(FFont, kLtr);
  FWhole := Whole;
  inherited Create(Whole, FIterator, nil, FFont);
end;

destructor TTestBreaker.Destroy;
begin
  FIterator.Free;
  inherited;
end;

{ asked for when a line does not end where the letters are independent }
function TTestBreaker.Shape(Start, End_: LongInt; const Options: TShapeOptions): TShapeResult;
begin
  Result := Part(Start, End_);
end;

function TTestBreaker.Part(Start, End_: LongInt): TShapeResult;
begin
  Result := FShaper.Shape(FFont, kLtr, Start, End_);
end;

{ where the line ends that begins at Start }
function TTestBreaker.BreakOf(Start: LongInt; const Space: TLayoutUnit): LongInt;
var Line: TShapeLineResult;
begin
  ShapeLine(Start, Space, Line);
  Result := Line.BreakOffset;
end;

procedure TTestBreaker.Check(Start: LongInt; const Space: TLayoutUnit; Break: LongInt; Wanted: TShapeResult);
var Line: TShapeLineResult; View: TShapeResultView;
begin
  View := ShapeLine(Start, Space, Line);
  EXPECT_EQ(Break, Line.BreakOffset);
  EXPECT_DOUBLE_EQ(Wanted.SnappedWidth.ToDouble, View.SnappedWidth.ToDouble);
end;

{ all places where a line can end, looking forwards }
function TTestBreaker.BreaksByNext: string;
var I, Count: LongInt; Last, Next: string;
begin
  Result := '';
  Last := '';
  Count := Length(FShaper.Text);
  for I := 0 to Count do
  begin
    Next := IntToStr(NextBreakOpportunity(I, 0, Count).Offset);
    if Next <> Last then Result := Result + Next + ' ';
    Last := Next;
  end;
end;

{ the same, looking backwards }
function TTestBreaker.BreaksByPrevious: string;
var I: LongInt; Last, Previous: string;
begin
  Result := '';
  Last := '0';
  for I := Length(FShaper.Text) downto 1 do
  begin
    Previous := IntToStr(PreviousBreakOpportunity(I, 0).Offset);
    if (Previous <> '0') and (Previous <> Last) then Result := Previous + ' ' + Result;
    Last := Previous;
  end;
end;

{ a line of just the right width, and one that is a little too narrow }
procedure ShapingLineBreakerTest_ShapeLineLatin;
const kBreaks: array[0..3] of LongInt = (4, 8, 13, 22);
var Breaker: TTestBreaker; Parts: array[0..3] of TShapeResult; I: LongInt; Width: TLayoutUnit;
begin
  Breaker := TTestBreaker.Create('Test run with multiple words and breaking opportunities.');
  for I := 0 to 3 do Parts[I] := Breaker.Part(0, kBreaks[I]);
  { all of it fits into one line }
  Breaker.Check(0, Breaker.Whole.SnappedWidth, 56, Breaker.Whole);
  { more room than needed, but not enough for the next word }
  Breaker.Check(0, Parts[3].SnappedWidth + 10, 22, Parts[3]);
  for I := 3 downto 1 do
  begin
    { just as much room as it needs, and a little less }
    Width := Parts[I].SnappedWidth;
    Breaker.Check(0, Width, kBreaks[I], Parts[I]);
    Breaker.Check(0, Width - 1, kBreaks[I - 1], Parts[I - 1]);
  end;
  Breaker.Check(0, Parts[0].SnappedWidth, 4, Parts[0]);
  { the first word is there in any case }
  Breaker.Check(0, Parts[0].SnappedWidth - 1, 4, Parts[0]);
  Breaker.Free;
end;

{ one line after the other }
procedure ShapingLineBreakerTest_ShapeLineLatinMultiLine;
var Breaker: TTestBreaker; Third: TLayoutUnit;
begin
  Breaker := TTestBreaker.Create('Line breaking test case.');
  EXPECT_EQ(18, Breaker.BreakOf(0, Breaker.Whole.SnappedWidth - 1));
  EXPECT_EQ(4, Breaker.BreakOf(0, Breaker.Part(0, 4).SnappedWidth));
  { up to the middle of the third word }
  Third := Breaker.Part(0, 16).SnappedWidth;
  EXPECT_EQ(13, Breaker.BreakOf(0, Third));
  EXPECT_EQ(24, Breaker.BreakOf(13, Third));
  Breaker.Free;
end;

{ lines may end within words here }
procedure ShapingLineBreakerTest_ShapeLineLatinBreakAll;
var Breaker: TTestBreaker; Middle: TShapeResult; Line: TShapeLineResult;
begin
  Breaker := TTestBreaker.Create('Testing break type-break all.', kBreakAll);
  Middle := Breaker.Part(0, 16);
  Breaker.Check(0, Middle.SnappedWidth, 16, Middle);
  EXPECT_TRUE(Breaker.ShapeLine(16, Breaker.Whole.SnappedWidth, Line).SnappedWidth <= Middle.SnappedWidth);
  EXPECT_EQ(29, Line.BreakOffset);
  Breaker.Free;
end;

{ with no room at all there is one word in each line }
procedure ShapingLineBreakerTest_ShapeLineZeroAvailableWidth;
var Breaker: TTestBreaker; Zero: TLayoutUnit;
begin
  Breaker := TTestBreaker.Create('Testing overflow line break.');
  Zero := LayoutUnit(0);
  EXPECT_EQ(7, Breaker.BreakOf(0, Zero));
  EXPECT_EQ(16, Breaker.BreakOf(8, Zero));
  EXPECT_EQ(21, Breaker.BreakOf(17, Zero));
  EXPECT_EQ(28, Breaker.BreakOf(22, Zero));
  Breaker.Free;
end;

{ only the first two letters are to be laid out }
procedure ShapingLineBreakerTest_ShapeLineRangeEndMidWord;
const kText = 'Mid word';
var Breaker: TTestBreaker; Part: TShapeResult;
begin
  Part := THarfBuzzShaper.Create(kText).Shape(CreateTestFont('Arimo', 12), kLtr, 0, 2);
  Breaker := TTestBreaker.Create(kText, kBreakNormal, Part);
  Breaker.Check(0, TLayoutUnit.Max, 2, Part);
  Breaker.Free;
end;

{ the space at the end of a line may hang over }
procedure ShapingLineBreakerTest_ShapeLineWithLucidaFont;
var Breaker: TTestBreaker; Part: TShapeResult;
begin
  Breaker := TTestBreaker.Create('Lorem ipsum, consexx porttitxx. xxx');
  Breaker.Iterator.BreakSpace := kAfterSpaceRun;
  Part := Breaker.Part(13, 31);
  Breaker.Check(13, Part.SnappedWidth, 31, Part);
  { with the space }
  Breaker.Check(13, Breaker.Part(13, 32).SnappedWidth, 31, Part);
  Breaker.Free;
end;

{ the bracket could become narrower at the end of a line, so it is shaped anew }
procedure ShapingLineBreakerTest_HanKerningCloseUnsafe;
const kText: UnicodeString = 'x'#$FF09#$3042;
var Breaker: TTestBreaker; Part: TShapeResult; Space: TLayoutUnit;
begin
  Part := THarfBuzzShaper.Create(kText).Shape(CreateTestFont('Arimo', 12), kLtr).SubRange(1, 3);
  { as if the bracket was only half as wide }
  Part.AddUnsafeToBreak([1]);
  Space := TLayoutUnit.FromFloatFloor(Part.PositionForOffset(1)) - 1;
  Breaker := TTestBreaker.Create(kText, kBreakNormal, Part);
  EXPECT_EQ(2, Breaker.BreakOf(1, Space));
  Breaker.Free;
end;

{ Without is for soft hyphens that are not looked at }
procedure CheckOpportunities(Backwards: Boolean);

  procedure Check(const Text: UnicodeString; const Wanted, Without: string);
  var Breaker: TTestBreaker; SoftHyphens: Boolean; Got: string;
  begin
    Breaker := TTestBreaker.Create(Text);
    { soft hyphens are places where a word may be divided }
    for SoftHyphens in Boolean do
    begin
      Breaker.Iterator.IsSoftHyphenEnabled := SoftHyphens;
      if Backwards then Got := Breaker.BreaksByPrevious else Got := Breaker.BreaksByNext;
      if SoftHyphens then EXPECT_EQ(Wanted, Got) else EXPECT_EQ(Without, Got);
    end;
    Breaker.Free;
  end;

begin
  Check('x y z', '2 4 5 ', '2 4 5 ');
  Check('y'#$00AD'z', '2 3 ', '3 ');
  Check(#$00AD'z', '1 2 ', '2 ');
  Check('y'#$00AD, '2 ', '2 ');
  Check(#$00AD#$00AD'z', '2 3 ', '3 ');
end;

procedure BreakOpportunityTest_Next;
begin
  CheckOpportunities(False);
end;

procedure BreakOpportunityTest_Previous;
begin
  CheckOpportunities(True);
end;

procedure RegisterTests;
begin
  UseTestFonts;
  TEST('BreakOpportunityTest', 'Next', BreakOpportunityTest_Next);
  TEST('BreakOpportunityTest', 'Previous', BreakOpportunityTest_Previous);
  TEST('ShapingLineBreakerTest', 'ShapeLineLatin', ShapingLineBreakerTest_ShapeLineLatin);
  TEST('ShapingLineBreakerTest', 'ShapeLineLatinMultiLine', ShapingLineBreakerTest_ShapeLineLatinMultiLine);
  TEST('ShapingLineBreakerTest', 'ShapeLineLatinBreakAll', ShapingLineBreakerTest_ShapeLineLatinBreakAll);
  TEST('ShapingLineBreakerTest', 'ShapeLineZeroAvailableWidth',
    ShapingLineBreakerTest_ShapeLineZeroAvailableWidth);
  TEST('ShapingLineBreakerTest', 'ShapeLineRangeEndMidWord', ShapingLineBreakerTest_ShapeLineRangeEndMidWord);
  TEST('ShapingLineBreakerTest', 'ShapeLineWithLucidaFont', ShapingLineBreakerTest_ShapeLineWithLucidaFont);
  TEST('ShapingLineBreakerTest', 'HanKerningCloseUnsafe', ShapingLineBreakerTest_HanKerningCloseUnsafe);
end;

end.
