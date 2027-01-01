{ layout_geometry_unittest - tests of blink.layout_geometry, blink.writing_mode
  and blink.exclusion_space. After Chromium 150's exclusion_space_test.cc,
  static_position_test.cc, writing_mode_converter_test.cc, box_strut_test.cc,
  logical_rect_test.cc and physical_rect_test.cc in third_party/blink/renderer/
  core/layout, and writing_direction_mode_test.cc and physical_size_test.cc in
  platform. Copyright 2014-2024 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: what is about functions that nothing here needs, and in exclusion_
  space_test.cc the reuse of an exclusion space of a former layout, which there
  is none of. }
unit layout_geometry_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses SysUtils, blaise.testing, blink.layout_unit, blink.text_direction, blink.writing_mode, blink.layout_geometry,
  blink.exclusion_space;

{ --- ExclusionSpaceTest --- }

{ a place in a box in which pictures float }
function At(LineOffset, BlockOffset: LongInt): TBfcOffset;
begin
  Result := TBfcOffset.Create(LayoutUnit(LineOffset), LayoutUnit(BlockOffset));
end;

{ a picture at the side, which text flows around }
procedure AddFloat(var Space: TExclusionSpace; Left, Top, Right, Bottom: LongInt; FloatType: TFloatType);
begin
  Space.Add(TExclusionArea.Create(TBfcRect.Create(At(Left, Top), At(Right, Bottom)), FloatType));
end;

{ a large first letter, which works in the same way but keeps its own list }
procedure AddInitialLetter(var Space: TExclusionSpace; Left, Top, Right, Bottom: LongInt; FloatType: TFloatType);
begin
  Space.Add(TExclusionArea.CreateForInitialLetterBox(TBfcRect.Create(At(Left, Top), At(Right, Bottom)), FloatType));
end;

{ from the upper left corner to the lower right one; max has no end }
function Text(const Opportunity: TLayoutOpportunity): string;

  function Side(const Value: TLayoutUnit): string;
  begin
    if Value = TLayoutUnit.Max then Result := 'max' else Result := FloatToStr(Value.ToFloat);
  end;

begin
  with Opportunity.Rect do
    Result := Side(StartOffset.LineOffset) + ',' + Side(StartOffset.BlockOffset) + ' ' + Side(EndOffset.LineOffset) +
      ',' + Side(EndOffset.BlockOffset);
end;

{ all free places from here on, for this width }
function All(const Space: TExclusionSpace; LineOffset, BlockOffset, InlineSize: LongInt): string;
var Opportunity: TLayoutOpportunity;
begin
  Result := '';
  for Opportunity in Space.AllLayoutOpportunities(At(LineOffset, BlockOffset), LayoutUnit(InlineSize)) do
  begin
    if Result <> '' then Result := Result + '; ';
    Result := Result + Text(Opportunity);
  end;
end;

{ nothing is in the way, so there is one place without an end }
procedure ExclusionSpaceTest_Empty;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  EXPECT_EQ('0,0 100,max', All(Space, 0, 0, 100));
  EXPECT_EQ('-30,-100 20,max', All(Space, -30, -100, 50));
  EXPECT_EQ('30,100 80,max', All(Space, 30, 100, 50));
end;

{ above it, beside it and below it }
procedure ExclusionSpaceTest_SingleExclusion;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 10, 20, 60, 90, TFloatType.kLeft);
  EXPECT_EQ('0,0 100,20; 60,0 100,max; 0,90 100,max', All(Space, 0, 0, 100));
  EXPECT_EQ('-10,-100 90,20; 60,-100 90,max; -10,90 90,max', All(Space, -10, -100, 100));
  EXPECT_EQ('10,10 60,20; 60,10 60,max; 10,90 60,max', All(Space, 10, 10, 50));
  { a little narrower, and the places are narrower too }
  EXPECT_EQ('10,10 59,20; 60,10 60,max; 10,90 59,max', All(Space, 10, 10, 49));
end;

{ one at the left and below it one at the right }
procedure ExclusionSpaceTest_TwoExclusions;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 150, 75, TFloatType.kLeft);
  AddFloat(Space, 100, 75, 400, 150, TFloatType.kRight);
  EXPECT_EQ('150,0 400,75; 0,75 100,max; 0,150 400,max', All(Space, 0, 0, 400));
end;

{ a place needs something solid at its side, or it is left out }
procedure ExclusionSpaceTest_SolidEdges;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 20, 15, TFloatType.kLeft);
  AddFloat(Space, 65, 0, 85, 15, TFloatType.kRight);
  AddFloat(Space, 10, 25, 30, 40, TFloatType.kLeft);
  AddFloat(Space, 50, 25, 70, 35, TFloatType.kRight);
  EXPECT_EQ('20,0 65,25; 30,0 50,max; 0,15 80,25; 30,35 80,max; 0,40 80,max', All(Space, 0, 0, 80));
end;

{ one that lies below others, but reaches further out }
procedure ExclusionSpaceTest_OverlappingWithShelf;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 20, 15, TFloatType.kLeft);
  AddFloat(Space, 65, 0, 85, 15, TFloatType.kRight);
  AddFloat(Space, 70, 25, 90, 35, TFloatType.kRight);
  EXPECT_EQ('20,0 65,max; 0,15 80,25; 0,15 70,max; 0,35 80,max', All(Space, 0, 0, 80));
end;

{ one that is put in after others that lie lower }
procedure ExclusionSpaceTest_InsertBetweenShelves;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 30, 10, TFloatType.kLeft);
  AddFloat(Space, 65, 0, 85, 35, TFloatType.kRight);
  AddFloat(Space, 10, 15, 30, 25, TFloatType.kLeft);
  EXPECT_EQ('30,15 60,max; 30,25 60,max; 30,35 60,max', All(Space, 30, 15, 30));
end;

{ the letter is 64 high, and the text beside it has several lines }
procedure ExclusionSpaceTest_InitialLetterBasic;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddInitialLetter(Space, 9, 9, 73, 73, TFloatType.kLeft);
  EXPECT_EQ('73,32 309,max; 9,73 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('73,55 309,max; 9,73 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('9,78 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('9,101 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  { where a box can begin that must not be beside the letter }
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  { there is none at the right }
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ with pictures before the letter }
procedure ExclusionSpaceTest_InitialLetterDirectionRight;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 9, 9, 59, 59, TFloatType.kLeft);
  EXPECT_EQ('59,9 309,max', Text(Space.FindLayoutOpportunity(At(9, 9), LayoutUnit(300), LayoutUnit(100))));
  AddFloat(Space, 209, 9, 309, 59, TFloatType.kLeft);
  EXPECT_EQ('309,9 309,max; 9,59 309,max', All(Space, 9, 9, 300));
  AddInitialLetter(Space, 117, 9, 182, 73, TFloatType.kLeft);
  EXPECT_EQ('309,32 309,max; 182,59 309,max; 9,73 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('309,55 309,max; 182,59 309,max; 9,73 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('9,78 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('9,101 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ the picture lies below the first line, and has no height }
procedure ExclusionSpaceTest_InitialLetterFloatLeft1;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 9, 59, 59, 59, TFloatType.kLeft);
  AddInitialLetter(Space, 59, 9, 73, 73, TFloatType.kLeft);
  EXPECT_EQ('73,32 309,max; 73,59 309,max; 9,73 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('73,55 309,max; 73,59 309,max; 9,73 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('9,78 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('9,101 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ two such pictures }
procedure ExclusionSpaceTest_InitialLetterFloatLeft2;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 9, 59, 59, 59, TFloatType.kLeft);
  AddFloat(Space, 59, 59, 159, 59, TFloatType.kLeft);
  AddInitialLetter(Space, 159, 9, 223, 73, TFloatType.kLeft);
  { the lines of text are 23 apart }
  EXPECT_EQ('223,32 309,max; 223,59 309,max; 9,73 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('223,55 309,max; 223,59 309,max; 9,73 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('9,78 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('9,101 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ the second picture must begin below the first one }
procedure ExclusionSpaceTest_InitialLetterFloatLeft2ClearLeft;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 9, 59, 59, 59, TFloatType.kLeft);
  AddFloat(Space, 9, 59, 109, 109, TFloatType.kLeft);
  AddInitialLetter(Space, 109, 9, 223, 73, TFloatType.kLeft);
  EXPECT_EQ('223,32 309,max; 109,73 309,max; 9,109 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('223,55 309,max; 109,73 309,max; 9,109 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('109,78 309,max; 9,109 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('109,101 309,max; 9,109 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ there is room for the second picture beside the first one }
procedure ExclusionSpaceTest_InitialLetterFloatLeftAndRight;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 9, 59, 59, 59, TFloatType.kLeft);
  EXPECT_EQ('9,9 309,59', Text(Space.FindLayoutOpportunity(At(9, 9), LayoutUnit(300), LayoutUnit(100))));
  AddFloat(Space, 9, 59, 109, 109, TFloatType.kLeft);
  EXPECT_EQ('9,9 309,59; 109,9 309,max; 9,109 309,max', All(Space, 9, 9, 300));
  AddInitialLetter(Space, 59, 9, 123, 73, TFloatType.kLeft);
  EXPECT_EQ('123,32 309,max; 109,73 309,max; 9,109 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('123,55 309,max; 109,73 309,max; 9,109 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('109,78 309,max; 9,109 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('109,101 309,max; 9,109 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ the picture comes after a line end, so it lies below the letter }
procedure ExclusionSpaceTest_InitialLetterFloatLeftAfterBreak;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddInitialLetter(Space, 9, 9, 223, 73, TFloatType.kLeft);
  EXPECT_EQ('223,32 309,max; 9,73 309,max', All(Space, 9, 32, 300));
  EXPECT_EQ('9,73 309,max', Text(Space.FindLayoutOpportunity(At(9, 73), LayoutUnit(300), LayoutUnit(50))));
  { only now, when the letter is already there }
  AddFloat(Space, 9, 73, 59, 123, TFloatType.kLeft);
  EXPECT_EQ('223,55 309,max; 59,73 309,max; 9,123 309,max', All(Space, 9, 55, 300));
  EXPECT_EQ('59,78 309,max; 9,123 309,max', All(Space, 9, 78, 300));
  EXPECT_EQ('59,101 309,max; 9,123 309,max', All(Space, 9, 101, 300));
  EXPECT_EQ('9,124 309,max', All(Space, 9, 124, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(73));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ pictures that leave no room, so the letter goes below them }
procedure ExclusionSpaceTest_InitialLetterFloatRight2;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 259, 9, 309, 59, TFloatType.kLeft);
  EXPECT_EQ('9,59 309,max', Text(Space.FindLayoutOpportunity(At(9, 9), LayoutUnit(300), LayoutUnit(200))));
  AddFloat(Space, 59, 9, 259, 59, TFloatType.kLeft);
  { this one has no width }
  EXPECT_EQ('309,9 309,max; 9,59 309,max', All(Space, 9, 9, 300));
  AddInitialLetter(Space, 9, 59, 73, 123, TFloatType.kLeft);
  EXPECT_EQ('73,82 309,max; 9,123 309,max', All(Space, 9, 82, 300));
  EXPECT_EQ('73,105 309,max; 9,123 309,max', All(Space, 9, 105, 300));
  EXPECT_EQ('9,128 309,max', All(Space, 9, 128, 300));
  EXPECT_EQ('9,151 309,max', All(Space, 9, 151, 300));
  EXPECT_EQ('9,174 309,max', All(Space, 9, 174, 300));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kBoth) = LayoutUnit(123));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kLeft) = LayoutUnit(123));
  EXPECT_TRUE(Space.InitialLetterClearanceOffset(TClearType.kRight) = TLayoutUnit.Min);
end;

{ the picture is as wide as the whole box }
procedure ExclusionSpaceTest_ZeroInlineSizeOpportunity;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 100, 10, TFloatType.kLeft);
  EXPECT_EQ('100,0 100,max; 0,10 100,max', All(Space, 0, 0, 100));
end;

{ wider than the box, at the left and at the right }
procedure ExclusionSpaceTest_NegativeInlineSizeOpportunityLeft;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 120, 10, TFloatType.kLeft);
  EXPECT_EQ('120,0 120,max; 0,10 100,max', All(Space, 0, 0, 100));
end;

procedure ExclusionSpaceTest_NegativeInlineSizeOpportunityRight;
var Space: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, -20, 0, 100, 10, TFloatType.kRight);
  EXPECT_EQ('0,0 0,max; 0,10 100,max', All(Space, 0, 0, 100));
end;

{ two of them that began as one stay apart }
procedure ExclusionSpaceTest_Copies;
var Space, Other: TExclusionSpace;
begin
  Space := Default(TExclusionSpace);
  AddFloat(Space, 0, 0, 30, 10, TFloatType.kLeft);
  Other := Space;
  EXPECT_TRUE(Space = Other);
  AddFloat(Other, 65, 0, 100, 20, TFloatType.kRight);
  EXPECT_FALSE(Space = Other);
  EXPECT_EQ('30,0 100,max; 0,10 100,max', All(Space, 0, 0, 100));
  EXPECT_EQ('30,0 65,max; 0,10 65,max; 0,20 100,max', All(Other, 0, 0, 100));
  { now the first one has the same again }
  AddFloat(Space, 65, 0, 100, 20, TFloatType.kRight);
  EXPECT_TRUE(Space = Other);
  EXPECT_TRUE(Space.ClearanceOffset(TClearType.kLeft) = 10);
  EXPECT_TRUE(Space.ClearanceOffset(TClearType.kBoth) = 20);
end;

{ --- StaticPositionTest --- }

{ a place that a box would have had, kept until its real place is known }
procedure StaticPositionTest_Convert;

  procedure Check(InlineOffset, BlockOffset: LongInt; InlineEdge: TInlineEdge; BlockEdge: TBlockEdge;
    AlignSelf: TLogicalAlignmentDirection; Left, Top: LongInt; Horizontal: THorizontalEdge; Vertical: TVerticalEdge;
    IsHorizontal: Boolean; Mode: TWritingMode; Direction: TTextDirection);
  var Converter: TWritingModeConverter; Position: TPhysicalStaticPosition; Back: TLogicalStaticPosition;
  begin
    { a box of 100 by 100 }
    Converter := TWritingModeConverter.Create(TWritingDirectionMode.Create(Mode, Direction),
      TPhysicalSize.Create(LayoutUnit(100), LayoutUnit(100)));
    Position := TLogicalStaticPosition.Create(TLogicalOffset.Create(LayoutUnit(InlineOffset),
      LayoutUnit(BlockOffset)), InlineEdge, BlockEdge, AlignSelf).ToPhysical(Converter);
    EXPECT_TRUE((Position.Offset.Left = Left) and (Position.Offset.Top = Top));
    EXPECT_TRUE(Position.HorizontalEdge = Horizontal);
    EXPECT_TRUE(Position.VerticalEdge = Vertical);
    EXPECT_EQ(IsHorizontal, Position.AlignSelfIsHorizontal);
    { and back again, which must give what it began with }
    Back := TLogicalStaticPosition.FromPhysical(Position, Converter);
    EXPECT_TRUE((Back.Offset.InlineOffset = InlineOffset) and (Back.Offset.BlockOffset = BlockOffset));
    EXPECT_TRUE(Back.InlineEdge = InlineEdge);
    EXPECT_TRUE(Back.BlockEdge = BlockEdge);
    EXPECT_TRUE(Back.AlignSelfDirection = AlignSelf);
  end;

begin
  { the lines from left to right, then from right to left, and after that the
    ways to write from top to bottom }
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 20, 30,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, False, TWritingMode.kHorizontalTb, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 20, 30,
    THorizontalEdge.kRight, TVerticalEdge.kTop, False, TWritingMode.kHorizontalTb, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 20, 30,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, False, TWritingMode.kHorizontalTb, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 20, 30,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, True, TWritingMode.kHorizontalTb, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 20, 30,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kTop, True, TWritingMode.kHorizontalTb,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 20, 30,
    THorizontalEdge.kLeft, TVerticalEdge.kVerticalCenter, True, TWritingMode.kHorizontalTb,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 80, 30,
    THorizontalEdge.kRight, TVerticalEdge.kTop, False, TWritingMode.kHorizontalTb, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 80, 30,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, False, TWritingMode.kHorizontalTb, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 80, 30,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, False, TWritingMode.kHorizontalTb, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 80, 30,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kHorizontalTb, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 80, 30,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kTop, True, TWritingMode.kHorizontalTb,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 80, 30,
    THorizontalEdge.kRight, TVerticalEdge.kVerticalCenter, True, TWritingMode.kHorizontalTb,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 70, 20,
    THorizontalEdge.kRight, TVerticalEdge.kTop, True, TWritingMode.kVerticalRl, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 70, 20,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, True, TWritingMode.kVerticalRl, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 70, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, True, TWritingMode.kVerticalRl, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 70, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, False, TWritingMode.kVerticalRl, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 70, 20,
    THorizontalEdge.kRight, TVerticalEdge.kVerticalCenter, False, TWritingMode.kVerticalRl,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 70, 20,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kTop, False, TWritingMode.kVerticalRl,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 70, 80,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, True, TWritingMode.kVerticalRl, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 70, 80,
    THorizontalEdge.kRight, TVerticalEdge.kTop, True, TWritingMode.kVerticalRl, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 70, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kVerticalRl, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 70, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, False, TWritingMode.kVerticalRl, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 70, 80,
    THorizontalEdge.kRight, TVerticalEdge.kVerticalCenter, False, TWritingMode.kVerticalRl,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 70, 80,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kBottom, False, TWritingMode.kVerticalRl,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, True, TWritingMode.kVerticalLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kVerticalLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kRight, TVerticalEdge.kTop, True, TWritingMode.kVerticalLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, False, TWritingMode.kVerticalLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kVerticalCenter, False, TWritingMode.kVerticalLr,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kTop, False, TWritingMode.kVerticalLr,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kVerticalLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, True, TWritingMode.kVerticalLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, True, TWritingMode.kVerticalLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kRight, TVerticalEdge.kTop, False, TWritingMode.kVerticalLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kVerticalCenter, False, TWritingMode.kVerticalLr,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kBottom, False, TWritingMode.kVerticalLr,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kSidewaysLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, True, TWritingMode.kSidewaysLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 30, 80,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, True, TWritingMode.kSidewaysLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kRight, TVerticalEdge.kTop, False, TWritingMode.kSidewaysLr, TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kLeft, TVerticalEdge.kVerticalCenter, False, TWritingMode.kSidewaysLr,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 30, 80,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kBottom, False, TWritingMode.kSidewaysLr,
    TTextDirection.kLtr);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kTop, True, TWritingMode.kSidewaysLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kBottom, True, TWritingMode.kSidewaysLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kBlock, 30, 20,
    THorizontalEdge.kRight, TVerticalEdge.kTop, True, TWritingMode.kSidewaysLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineEnd, TBlockEdge.kBlockEnd, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kRight, TVerticalEdge.kBottom, False, TWritingMode.kSidewaysLr, TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineCenter, TBlockEdge.kBlockStart, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kLeft, TVerticalEdge.kVerticalCenter, False, TWritingMode.kSidewaysLr,
    TTextDirection.kRtl);
  Check(20, 30, TInlineEdge.kInlineStart, TBlockEdge.kBlockCenter, TLogicalAlignmentDirection.kInline, 30, 20,
    THorizontalEdge.kHorizontalCenter, TVerticalEdge.kTop, False, TWritingMode.kSidewaysLr,
    TTextDirection.kRtl);
end;

{ --- WritingModeConverterTest --- }

procedure WritingModeConverterTest_ConvertLogicalOffsetToPhysicalOffset;

  procedure Check(Mode: TWritingMode; Direction: TTextDirection; Left, Top: LongInt);
  var Offset: TPhysicalOffset;
  begin
    { a box of 300 by 400, and in it one of 5 by 65 }
    Offset := TWritingModeConverter.Create(TWritingDirectionMode.Create(Mode, Direction),
      TPhysicalSize.Create(LayoutUnit(300), LayoutUnit(400))).ToPhysical(
      TLogicalOffset.Create(LayoutUnit(20), LayoutUnit(30)), TPhysicalSize.Create(LayoutUnit(5), LayoutUnit(65)));
    EXPECT_TRUE((Offset.Left = Left) and (Offset.Top = Top));
  end;

begin
  { from the right the width of the inner box counts too }
  Check(TWritingMode.kHorizontalTb, TTextDirection.kLtr, 20, 30);
  Check(TWritingMode.kHorizontalTb, TTextDirection.kRtl, 275, 30);
  Check(TWritingMode.kVerticalRl, TTextDirection.kLtr, 265, 20);
  Check(TWritingMode.kVerticalRl, TTextDirection.kRtl, 265, 315);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kLtr, 265, 20);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kRtl, 265, 315);
  Check(TWritingMode.kVerticalLr, TTextDirection.kLtr, 30, 20);
  Check(TWritingMode.kVerticalLr, TTextDirection.kRtl, 30, 315);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kLtr, 30, 315);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kRtl, 30, 20);
end;

procedure WritingModeConverterTest_ConvertPhysicalOffsetToLogicalOffset;

  procedure Check(Mode: TWritingMode; Direction: TTextDirection; InlineOffset, BlockOffset: LongInt);
  var Offset: TLogicalOffset;
  begin
    Offset := TWritingModeConverter.Create(TWritingDirectionMode.Create(Mode, Direction),
      TPhysicalSize.Create(LayoutUnit(300), LayoutUnit(400))).ToLogical(
      TPhysicalOffset.Create(LayoutUnit(20), LayoutUnit(30)), TPhysicalSize.Create(LayoutUnit(5), LayoutUnit(65)));
    EXPECT_TRUE((Offset.InlineOffset = InlineOffset) and (Offset.BlockOffset = BlockOffset));
  end;

begin
  Check(TWritingMode.kHorizontalTb, TTextDirection.kLtr, 20, 30);
  Check(TWritingMode.kHorizontalTb, TTextDirection.kRtl, 275, 30);
  Check(TWritingMode.kVerticalRl, TTextDirection.kLtr, 30, 275);
  Check(TWritingMode.kVerticalRl, TTextDirection.kRtl, 305, 275);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kLtr, 30, 275);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kRtl, 305, 275);
  Check(TWritingMode.kVerticalLr, TTextDirection.kLtr, 30, 20);
  Check(TWritingMode.kVerticalLr, TTextDirection.kRtl, 305, 20);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kLtr, 305, 20);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kRtl, 30, 20);
end;

{ --- WritingDirectionModeTest --- }

{ the side of a line at which the tops of the letters are }
function LineOver(Mode: TWritingMode): TPhysicalDirection;
begin
  Result := TWritingDirectionMode.Create(Mode, TTextDirection.kLtr).LineOver;
end;

function LineUnder(Mode: TWritingMode): TPhysicalDirection;
begin
  Result := TWritingDirectionMode.Create(Mode, TTextDirection.kLtr).LineUnder;
end;

procedure WritingDirectionModeTest_LineOver;
begin
  EXPECT_TRUE(TPhysicalDirection.kUp = LineOver(TWritingMode.kHorizontalTb));
  EXPECT_TRUE(TPhysicalDirection.kRight = LineOver(TWritingMode.kVerticalRl));
  EXPECT_TRUE(TPhysicalDirection.kRight = LineOver(TWritingMode.kVerticalLr));
  EXPECT_TRUE(TPhysicalDirection.kRight = LineOver(TWritingMode.kSidewaysRl));
  EXPECT_TRUE(TPhysicalDirection.kLeft = LineOver(TWritingMode.kSidewaysLr));
end;

procedure WritingDirectionModeTest_LineUnder;
begin
  EXPECT_TRUE(TPhysicalDirection.kDown = LineUnder(TWritingMode.kHorizontalTb));
  EXPECT_TRUE(TPhysicalDirection.kLeft = LineUnder(TWritingMode.kVerticalRl));
  EXPECT_TRUE(TPhysicalDirection.kLeft = LineUnder(TWritingMode.kVerticalLr));
  EXPECT_TRUE(TPhysicalDirection.kLeft = LineUnder(TWritingMode.kSidewaysRl));
  EXPECT_TRUE(TPhysicalDirection.kRight = LineUnder(TWritingMode.kSidewaysLr));
end;

{ is the left side the end of a line, or the top the end of the page? }
procedure WritingDirectionModeTest_IsFlippedXY;

  procedure Check(Mode: TWritingMode; Direction: TTextDirection; X, Y: Boolean);
  begin
    EXPECT_EQ(X, TWritingDirectionMode.Create(Mode, Direction).IsFlippedX);
    EXPECT_EQ(Y, TWritingDirectionMode.Create(Mode, Direction).IsFlippedY);
  end;

begin
  Check(TWritingMode.kHorizontalTb, TTextDirection.kLtr, False, False);
  Check(TWritingMode.kHorizontalTb, TTextDirection.kRtl, True, False);
  Check(TWritingMode.kVerticalRl, TTextDirection.kLtr, True, False);
  Check(TWritingMode.kVerticalRl, TTextDirection.kRtl, True, True);
  Check(TWritingMode.kVerticalLr, TTextDirection.kLtr, False, False);
  Check(TWritingMode.kVerticalLr, TTextDirection.kRtl, False, True);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kLtr, True, False);
  Check(TWritingMode.kSidewaysRl, TTextDirection.kRtl, True, True);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kLtr, False, True);
  Check(TWritingMode.kSidewaysLr, TTextDirection.kRtl, False, False);
end;

{ --- struts, rectangles, sizes --- }

procedure GeometryUnitsTest_ConvertPhysicalStrutToLogical;

  procedure Check(Mode: TWritingMode; Direction: TTextDirection; InlineStart, BlockStart: LongInt);
  var Strut: TBoxStrut;
  begin
    { at the top 15, right 10, bottom 20 and left 5 }
    Strut := ToLogicalStrut(TPhysicalBoxStrut.Create(LayoutUnit(15), LayoutUnit(10), LayoutUnit(20), LayoutUnit(5)),
      TWritingDirectionMode.Create(Mode, Direction));
    EXPECT_TRUE((Strut.InlineStart = InlineStart) and (Strut.BlockStart = BlockStart));
  end;

begin
  Check(TWritingMode.kHorizontalTb, TTextDirection.kLtr, 5, 15);
  Check(TWritingMode.kHorizontalTb, TTextDirection.kRtl, 10, 15);
  Check(TWritingMode.kVerticalLr, TTextDirection.kLtr, 15, 5);
  Check(TWritingMode.kVerticalLr, TTextDirection.kRtl, 20, 5);
  Check(TWritingMode.kVerticalRl, TTextDirection.kLtr, 15, 10);
  Check(TWritingMode.kVerticalRl, TTextDirection.kRtl, 20, 10);
end;

procedure GeometryUnitsTest_ConvertLogicalStrutToPhysical;
var Mode: TWritingDirectionMode; Strut: TBoxStrut;
begin
  Strut := TBoxStrut.Create(LayoutUnit(5), LayoutUnit(10), LayoutUnit(15), LayoutUnit(20));
  { there and back again, for all ways to write }
  for Mode.WritingMode in TWritingMode do
    for Mode.Direction in TTextDirection do EXPECT_TRUE(ToLogicalStrut(Strut.ToPhysical(Mode), Mode) = Strut);
end;

{ the larger one of each side }
procedure PhysicalBoxStrutTest_Unite;
var Strut: TPhysicalBoxStrut;
begin
  Strut := TPhysicalBoxStrut.Create(LayoutUnit(10), LayoutUnit(10), LayoutUnit(10), LayoutUnit(10));
  Strut.Unite(TPhysicalBoxStrut.Create(LayoutUnit(10), LayoutUnit(11), LayoutUnit(0), TLayoutUnit.Max));
  EXPECT_TRUE(Strut = TPhysicalBoxStrut.Create(LayoutUnit(10), LayoutUnit(11), LayoutUnit(10), TLayoutUnit.Max));
end;

procedure LogicalRectUniteTest_Data;

  function Rect(X, Y, W, H: LongInt): TLogicalRect;
  begin
    Result := TLogicalRect.Create(LayoutUnit(X), LayoutUnit(Y), LayoutUnit(W), LayoutUnit(H));
  end;

  procedure Check(A: TLogicalRect; const B, Expected: TLogicalRect; const Name: string);
  begin
    A.Unite(B);
    EXPECT_TRUE((A.Offset = Expected.Offset) and (A.Size = Expected.Size), Name);
  end;

var Empty: TLogicalRect;
begin
  Empty := Default(TLogicalRect);
  { an empty one does not change the other }
  Check(Empty, Empty, Empty, 'empty');
  Check(Empty, Rect(1, 2, 3, 4), Rect(1, 2, 3, 4), 'a empty');
  Check(Rect(1, 2, 3, 4), Empty, Rect(1, 2, 3, 4), 'b empty');
  Check(Rect(100, 50, 300, 200), Rect(200, 50, 200, 200), Rect(100, 50, 300, 200), 'a larger');
  Check(Rect(200, 50, 200, 200), Rect(100, 50, 300, 200), Rect(100, 50, 300, 200), 'b larger');
  { too large for the numbers, so they stop at the largest }
  Check(Rect(-1000, 0, 200, 200), Rect(33554402, 500, 30, 100), Rect(0, 0, 99999999, 600), 'saturated width');
  Check(Rect(0, -1000, 200, 200), Rect(0, 33554402, 100, 30), Rect(0, 0, 200, 99999999), 'saturated height');
end;

function Size(Width, Height: LongInt): TPhysicalSize;
begin
  Result := TPhysicalSize.Create(LayoutUnit(Width), LayoutUnit(Height));
end;

{ fits into the size without changing the proportions }
procedure PhysicalSizeTest_FitToAspectRatioShrink;
var Reference: TPhysicalSize;
begin
  EXPECT_TRUE(Size(2000, 1000).FitToAspectRatio(Size(50000, 40000), False) = Size(1250, 1000));
  EXPECT_TRUE(Size(1000, 2000).FitToAspectRatio(Size(50000, 40000), False) = Size(1000, 800));
  { exactly these proportions, which must not lose anything by rounding }
  Reference := TPhysicalSize.Create(LayoutUnit(350), LayoutUnit(350).MulDiv(LayoutUnit(696), LayoutUnit(1140)));
  EXPECT_TRUE(Reference.FitToAspectRatio(Size(1140, 696), False) = Reference);
end;

{ covers the size without changing the proportions }
procedure PhysicalSizeTest_FitToAspectRatioGrow;
var Reference: TPhysicalSize;
begin
  EXPECT_TRUE(Size(2000, 1000).FitToAspectRatio(Size(50000, 40000), True) = Size(2000, 1600));
  EXPECT_TRUE(Size(1000, 2000).FitToAspectRatio(Size(50000, 40000), True) = Size(2500, 2000));
  Reference := TPhysicalSize.Create(LayoutUnit(350), LayoutUnit(350).MulDiv(LayoutUnit(696), LayoutUnit(1140)));
  EXPECT_TRUE(Reference.FitToAspectRatio(Size(1140, 696), True) = Reference);
end;

procedure RegisterTests;
begin
  TEST('ExclusionSpaceTest', 'Empty', ExclusionSpaceTest_Empty);
  TEST('ExclusionSpaceTest', 'SingleExclusion', ExclusionSpaceTest_SingleExclusion);
  TEST('ExclusionSpaceTest', 'TwoExclusions', ExclusionSpaceTest_TwoExclusions);
  TEST('ExclusionSpaceTest', 'SolidEdges', ExclusionSpaceTest_SolidEdges);
  TEST('ExclusionSpaceTest', 'OverlappingWithShelf', ExclusionSpaceTest_OverlappingWithShelf);
  TEST('ExclusionSpaceTest', 'InsertBetweenShelves', ExclusionSpaceTest_InsertBetweenShelves);
  TEST('ExclusionSpaceTest', 'InitialLetterBasic', ExclusionSpaceTest_InitialLetterBasic);
  TEST('ExclusionSpaceTest', 'InitialLetterDirectionRight', ExclusionSpaceTest_InitialLetterDirectionRight);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatLeft1', ExclusionSpaceTest_InitialLetterFloatLeft1);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatLeft2', ExclusionSpaceTest_InitialLetterFloatLeft2);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatLeft2ClearLeft', ExclusionSpaceTest_InitialLetterFloatLeft2ClearLeft);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatLeftAndRight', ExclusionSpaceTest_InitialLetterFloatLeftAndRight);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatLeftAfterBreak', ExclusionSpaceTest_InitialLetterFloatLeftAfterBreak);
  TEST('ExclusionSpaceTest', 'InitialLetterFloatRight2', ExclusionSpaceTest_InitialLetterFloatRight2);
  TEST('ExclusionSpaceTest', 'ZeroInlineSizeOpportunity', ExclusionSpaceTest_ZeroInlineSizeOpportunity);
  TEST('ExclusionSpaceTest', 'NegativeInlineSizeOpportunityLeft', ExclusionSpaceTest_NegativeInlineSizeOpportunityLeft);
  TEST('ExclusionSpaceTest', 'NegativeInlineSizeOpportunityRight',
    ExclusionSpaceTest_NegativeInlineSizeOpportunityRight);
  TEST('ExclusionSpaceTest', 'Copies', ExclusionSpaceTest_Copies);
  TEST('StaticPositionTest', 'Convert', StaticPositionTest_Convert);
  TEST('WritingModeConverterTest', 'ConvertLogicalOffsetToPhysicalOffset',
    WritingModeConverterTest_ConvertLogicalOffsetToPhysicalOffset);
  TEST('WritingModeConverterTest', 'ConvertPhysicalOffsetToLogicalOffset',
    WritingModeConverterTest_ConvertPhysicalOffsetToLogicalOffset);
  TEST('WritingDirectionModeTest', 'LineOver', WritingDirectionModeTest_LineOver);
  TEST('WritingDirectionModeTest', 'LineUnder', WritingDirectionModeTest_LineUnder);
  TEST('WritingDirectionModeTest', 'IsFlippedXY', WritingDirectionModeTest_IsFlippedXY);
  TEST('GeometryUnitsTest', 'ConvertPhysicalStrutToLogical', GeometryUnitsTest_ConvertPhysicalStrutToLogical);
  TEST('GeometryUnitsTest', 'ConvertLogicalStrutToPhysical', GeometryUnitsTest_ConvertLogicalStrutToPhysical);
  TEST('PhysicalBoxStrutTest', 'Unite', PhysicalBoxStrutTest_Unite);
  TEST('LogicalRectUniteTest', 'Data', LogicalRectUniteTest_Data);
  TEST('PhysicalSizeTest', 'FitToAspectRatioShrink', PhysicalSizeTest_FitToAspectRatioShrink);
  TEST('PhysicalSizeTest', 'FitToAspectRatioGrow', PhysicalSizeTest_FitToAspectRatioGrow);
end;

end.
