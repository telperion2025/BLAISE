{ blink.inline_layout_algorithm - one line: finds a place for it beside floats, fills it, and puts all in it where it
  belongs. After Chromium 150's third_party/blink/renderer/core/layout/inline/inline_layout_algorithm.* and
  line_box_fragment_builder.*. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, text-fit, text-box-trim, text-combine-upright, SVG and pages yet, and text-wrap: balance and
    pretty break lines as usual. }
unit blink.inline_layout_algorithm;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.font_metrics, blink.computed_style, blink.layout_geometry, blink.exclusion_space,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.fragment_builder, blink.floats_utils,
  blink.inline_item, blink.line_info, blink.inline_box_state, blink.line_breaker, blink.inline_node;

type
  { made for one line, and thrown away after it }
  TInlineLayoutAlgorithm = class
  private type
    { what becomes of a line at the end of what may be seen }
    TLineClampState = (kShow, kHide, kLineClampEllipsis, kTextOverflowEllipsis);
  private
    FBlock: TLayoutBlockFlow;
    FSpace: TConstraintSpace;
    { where the line before ended, or nil }
    FBreakToken: TInlineBreakToken;
    { what is handed from line to line }
    FContext: TInlineChildLayoutContext;
    FBuilder: TLineBoxFragmentBuilder;
    FStates: TInlineLayoutStateStack;
    { margins that are not used up yet, at the end }
    FEndMarginStrut: TMarginStrut;
    { how many lines may still be seen }
    FLinesUntilClamp: LongInt;
    function Style: TComputedStyle; inline;
    { which inlines are open at the beginning of the line }
    procedure PrepareBoxStates(Info: TLineInfo);
    function LineClampState(Info: TLineInfo): TLineClampState;
    function ApplyTextAlign(Info: TLineInfo): TLayoutUnit;
    { a block that stands in the line alone }
    procedure PlaceBlockInInline(Piece: TInlineItemResult; Line: TLogicalLineItems);
    { where a box with position: absolute would have been }
    procedure PlaceOutOfFlowObjects(Info: TLineInfo; const Metrics: TFontHeight; Line: TLogicalLineItems);
    { floats that belong to this line, or must go below it }
    procedure PlaceFloatingObjects(Info: TLineInfo; const Metrics: TFontHeight; const Opportunity:
      TLineLayoutOpportunity;
      Line: TLogicalLineItems);
    { all in the line gets its place }
    procedure CreateLine(const Opportunity: TLineLayoutOpportunity; Info: TLineInfo; Line: TLogicalLineItems);
    { room that a <br> wants below floats }
    procedure AddClearanceAfterLine(Info: TLineInfo);
    { finds the place of a float, and takes it out of the free room }
    function PositionedFloatAt(const OriginBfcBlockOffset: TLayoutUnit; Box: TLayoutObject;
      var ExclusionSpace: TExclusionSpace): TPositionedFloat;
    { those before all text }
    function PositionLeadingFloats(var ExclusionSpace: TExclusionSpace): TLeadingFloats;
    { what children want to be known further out }
    procedure PropagateChildrenData(Line: TLogicalLineItems);
  public
    constructor Create(Block: TLayoutBlockFlow; Space: TConstraintSpace; BreakToken: TInlineBreakToken;
      Context: TInlineChildLayoutContext);
    function Layout: TLayoutResult;
  end;

implementation

uses
  blink.optional, blink.text_direction, blink.writing_mode, blink.css_value_keywords, blink.computed_style_constants,
  blink.layout_style, blink.length_utils, blink.justification_utils, blink.initial_letter_utils, blink.line_truncator,
  blink.logical_line_builder;

type
  Kw = TCSSValueID;

constructor TInlineLayoutAlgorithm.Create(Block: TLayoutBlockFlow; Space: TConstraintSpace;
  BreakToken: TInlineBreakToken; Context: TInlineChildLayoutContext);
begin
  FBlock := Block;
  FSpace := Space;
  FBreakToken := BreakToken;
  FContext := Context;
  FBuilder := TLineBoxFragmentBuilder.Create(Block, Space);
end;

function TInlineLayoutAlgorithm.Style: TComputedStyle;
begin
  Result := FBlock.Style;
end;

procedure TInlineLayoutAlgorithm.PrepareBoxStates(Info: TLineInfo);
var
  Builder: TLogicalLineBuilder;
begin
  { those of the line before are still good, unless this is another try or that one had another style }
  if (FBreakToken <> nil) and not FBreakToken.UseFirstLineStyle then
  begin
    FStates := FContext.TakeBoxStates(Info.ItemsData, FBreakToken.Start.ItemIndex);
    if FStates <> nil then
      Exit;
  end;
  FStates := TInlineLayoutStateStack.Create;
  { the first line has none open }
  if FBreakToken = nil then
    Exit;
  { begins again from all tags before that place }
  Builder := TLogicalLineBuilder.Create(FBlock, FContext.Data, FSpace, FStates);
  Builder.RebuildBoxStates(Info, FBreakToken.Start.ItemIndex);
  Builder.Free;
end;

function TInlineLayoutAlgorithm.LineClampState(Info: TLineInfo): TLineClampState;
begin
  { enough lines were seen already }
  if FSpace.ClampsLines and (FSpace.LinesUntilClamp <= 0) then
    Result := TLineClampState.kHide
  else if Info.IsBlockInInline then
    { an ellipsis on the last line that may be seen }
    Result := TLineClampState.kShow
  else if FSpace.ClampsLines and (FSpace.LinesUntilClamp = 1) then
    Result := TLineClampState.kLineClampEllipsis
  { text-overflow: ellipsis }
  else if Info.HasOverflow and FBlock.ShouldTruncateOverflowingText then
    Result := TLineClampState.kTextOverflowEllipsis
  else
    Result := TLineClampState.kShow;
end;

{ how far from the left the line begins }
function TInlineLayoutAlgorithm.ApplyTextAlign(Info: TLineInfo): TLayoutUnit;
var
  SpaceLeft: TLayoutUnit;
  Align: TCSSValueID;
begin
  { spaces that hang over do not count }
  SpaceLeft := Info.AvailableWidth - Info.WidthForAlignment;
  Align := Info.TextAlign;
  { with justify there is no room left, unless the line cannot be stretched }
  if Align = Kw.kJustify then
  begin
    if ApplyJustification(SpaceLeft, Info) then
      Exit(LayoutUnit(0));
    Align := Kw.kStart;
  end;
  Result := LineOffsetForTextAlign(Align, Info.BaseDirection, SpaceLeft);
end;

procedure TInlineLayoutAlgorithm.PlaceBlockInInline(Piece: TInlineItemResult; Line: TLogicalLineItems);
var
  Child: TLayoutResult;
  Fragment: TPhysicalBoxFragment;
begin
  Child := Piece.LayoutResult;
  Fragment := Child.Box;
  FBuilder.IsBlockInInline := True;
  { as wide as the block is }
  FBuilder.Size.InlineSize := Fragment.LogicalSize(FSpace.Mode).InlineSize;
  { one without a height is as if it were not there }
  if not Child.IsSelfCollapsing then
    FStates.OnBlockInInline(Fragment.BaselineMetrics(FSpace.Mode, Default(TLineBoxStrut), Style.GetFontBaseline), Line);
  { for its margins and floats it is as if there were no line }
  FEndMarginStrut := Child.EndMarginStrut;
  FBuilder.ExclusionSpace := Child.ExclusionSpace;
  FBuilder.AdjoiningObjectTypes := Child.AdjoiningObjectTypes;
  FLinesUntilClamp := Child.LinesUntilClamp;
  { it may be drawn above the line }
  if Fragment.MayHaveDescendantAboveBlockStart then
    FBuilder.MayHaveDescendantAboveBlockStart := True;
  { the only thing in the line }
  Line.Add(TLogicalLineItem.CreateBox(Child, Default(TLogicalOffset), Piece.InlineSize, Piece.Item.BidiLevel));
end;

procedure TInlineLayoutAlgorithm.PlaceOutOfFlowObjects(Info: TLineInfo; const Metrics: TFontHeight;
  Line: TLogicalLineItems);
var
  Item: TLogicalLineItem;
  BlockLevelOffset: TLayoutUnit;
  Offset: TLogicalOffset;
  HasContentBefore, HasRtlBlockLevel: Boolean;
  I: LongInt;
begin
  { a block would be at the beginning of a line of its own }
  BlockLevelOffset := FSpace.BfcOffset.LineOffset - FBuilder.BfcLineOffset;
  { from right to left the beginning is on the other side }
  if FSpace.Mode.IsRtl then
    BlockLevelOffset := BlockLevelOffset + FSpace.AvailableSize.InlineSize;
  HasContentBefore := False;
  HasRtlBlockLevel := False;
  for Item in Line.Items do
  begin
    HasContentBefore := HasContentBefore or Item.HasInFlowFragment;
    if Item.OutOfFlowBox = nil then
      Continue;
    { on the upper side of the line, whatever is beside it }
    Offset.BlockOffset := -Metrics.Ascent;
    { it was inline before, so it stays where it was in the text }
    if IsDisplayInlineType(Item.OutOfFlowBox.Style.OriginalDisplay) then
    begin
      Offset.InlineOffset := Item.Rect.Offset.InlineOffset;
      FBuilder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kInlineOutOfFlow]);
    end
    else
    begin
      { it was a block: below the text before it, if there is any }
      Offset.InlineOffset := BlockLevelOffset;
      if Info.BaseDirection = TTextDirection.kRtl then
        HasRtlBlockLevel := True
      else if HasContentBefore then
        Offset.BlockOffset := Offset.BlockOffset + Metrics.LineHeight;
    end;
    Item.Rect.Offset := Offset;
  end;
  { from right to left the text before is on the right, so the line is gone through again }
  if not HasRtlBlockLevel then
    Exit;
  HasContentBefore := False;
  for I := Line.Count - 1 downto 0 do
  begin
    Item := Line.Items[I];
    if Item.OutOfFlowBox = nil then
      HasContentBefore := HasContentBefore or Item.HasInFlowFragment
    else if HasContentBefore and not IsDisplayInlineType(Item.OutOfFlowBox.Style.OriginalDisplay) then
      Item.Rect.Offset.BlockOffset := Item.Rect.Offset.BlockOffset + Metrics.LineHeight;
  end;
end;

{ the float may be too wide, and then goes down }
function TInlineLayoutAlgorithm.PositionedFloatAt(const OriginBfcBlockOffset: TLayoutUnit; Box: TLayoutObject;
  var ExclusionSpace: TExclusionSpace): TPositionedFloat;
var
  Unpositioned: TUnpositionedFloat;
begin
  Unpositioned := Default(TUnpositionedFloat);
  Unpositioned.Box := TLayoutBox(Box);
  Unpositioned.AvailableSize := FSpace.AvailableSize;
  { percentages of images count from another height in quirks mode }
  if Box.IsReplaced then
    Unpositioned.PercentageSize := FSpace.ReplacedChildPercentageSize
  else
    Unpositioned.PercentageSize := FSpace.PercentageSize;
  { it never goes above this }
  Unpositioned.OriginBfcOffset := TBfcOffset.Create(FSpace.BfcOffset.LineOffset, OriginBfcBlockOffset);
  Unpositioned.ParentSpace := FSpace;
  Unpositioned.ParentStyle := Style;
  Result := PositionFloat(Unpositioned, ExclusionSpace);
end;

procedure TInlineLayoutAlgorithm.PlaceFloatingObjects(Info: TLineInfo; const Metrics: TFontHeight;
  const Opportunity: TLineLayoutOpportunity; Line: TLogicalLineItems);
var
  Item: TLogicalLineItem;
  Positioned: TPositionedFloat;
  LineBfcBlockOffset, BlockOffset: TLayoutUnit;
begin
  { an empty line has no place of its own yet }
  if Info.IsEmptyLine then
    LineBfcBlockOffset := FSpace.ExpectedBfcBlockOffset
  else
    LineBfcBlockOffset := Info.BfcOffset.BlockOffset;
  for Item in Line.Items do
  begin
    if Item.UnpositionedFloat <> nil then
    begin
      { it had no room beside the text: now it goes below }
      Positioned := PositionedFloatAt(Opportunity.BfcBlockOffset + Metrics.LineHeight, Item.UnpositionedFloat,
        FBuilder.ExclusionSpace);
      Item.LayoutResult := Positioned.LayoutResult;
      Item.BfcOffset := Positioned.BfcOffset;
      Item.UnpositionedFloat := nil;
    end;
    { now those that have one: from the page to the line }
    if (Item.LayoutResult = nil) or not Item.Fragment.IsFloating then
      Continue;
    { the lines grow upwards here, so it is counted from below }
    if FSpace.Mode.IsFlippedLines then
      BlockOffset := LineBfcBlockOffset + Metrics.Descent - Item.BfcOffset.BlockOffset -
        Item.Fragment.LogicalSize(FSpace.Mode).BlockSize
    else
      BlockOffset := Item.BfcOffset.BlockOffset - LineBfcBlockOffset - Metrics.Ascent;
    Item.Rect.Offset := TLogicalOffset.Create(Item.BfcOffset.LineOffset - FBuilder.BfcLineOffset, BlockOffset);
  end;
end;

procedure TInlineLayoutAlgorithm.CreateLine(const Opportunity: TLineLayoutOpportunity; Info: TLineInfo;
  Line: TLogicalLineItems);
var
  AlignOffset, Position, InlineSize: TLayoutUnit;
  Builder: TLogicalLineBuilder;
  Metrics, KnownMetrics: TFontHeight;
  ClampState: TLineClampState;
  Item: TLogicalLineItem;
  Exclusion: TExclusionArea;
begin
  { left, right or in the middle }
  AlignOffset := ApplyTextAlign(Info);
  Builder := TLogicalLineBuilder.Create(FBlock, FContext.Data, FSpace, FStates);
  try
    { a block in the line needs the layout, which the other one does not know }
    Builder.OnBlockInInline := PlaceBlockInInline;
    Builder.CreateLine(Info, Line);

    { spaces that hang over do not count, and in text from right to left they are on the left }
    Position := LayoutUnit(0);
    if Info.BaseDirection = TTextDirection.kRtl then
      Position := -Info.HangWidth;
    InlineSize := FStates.ComputeInlinePositions(Line, Position, Info.IsBlockInInline);
    if not Info.HangWidth.IsZero then
    begin
      if Position.IsZero then
        InlineSize := InlineSize - Info.HangWidth;
      FBuilder.HasHanging := True;
    { so that the overflow is known to be of spaces }
    end;

    { a line that must be there has the height of its font }
    if Info.HasLineEvenIfEmpty then
      FStates.LineBoxState.EnsureTextMetrics(Info.LineStyle, FStates.LineBoxState.Font, Style.GetFontBaseline)
    { an initial letter does not make the line high }
    else if (Builder.InitialLetter <> nil) and FStates.LineBoxState.Metrics.IsEmpty then
      FStates.LineBoxState.Metrics := Default(TFontHeight);
    Metrics := FStates.LineBoxState.Metrics;

    ClampState := LineClampState(Info);
    { cut, and with an ellipsis }
    if ClampState in [TLineClampState.kLineClampEllipsis, TLineClampState.kTextOverflowEllipsis] then
      InlineSize := TruncateLine(Info, InlineSize, Line, FStates)
    { it is there, but not drawn }
    else if ClampState = TLineClampState.kHide then
    begin
      FBuilder.IsHiddenForPaint := True;
      for Item in Line.Items do
        Item.IsHiddenForPaint := True;
    end;
    { negative margins may lead below nothing }
    InlineSize := InlineSize.ClampNegativeToZero;

    { a block begins where its container does }
    if Info.IsBlockInInline then
      FBuilder.BfcLineOffset := FSpace.BfcOffset.LineOffset
    else
    begin
      FBuilder.BfcLineOffset := Info.BfcOffset.LineOffset + AlignOffset;
      { from right to left the indent is on the other side already }
      if Info.BaseDirection = TTextDirection.kLtr then
        FBuilder.BfcLineOffset := FBuilder.BfcLineOffset + Info.TextIndent;
    end;

    { the letter pushes the text of this line and the next ones aside }
    if Builder.InitialLetter <> nil then
    begin
      Exclusion := PostPlaceInitialLetterBox(Metrics, Builder.InitialLetter.Margins.ToBoxStrut(
        FSpace.Mode.IsFlippedLines), Line, TBfcOffset.Create(FBuilder.BfcLineOffset, Info.BfcOffset.BlockOffset), Info);
      FBuilder.ExclusionSpace.Add(Exclusion);
    end;
    KnownMetrics := Metrics;
    { a line without content has no height for others to count with }
    if Info.IsEmptyLine then
      KnownMetrics := Default(TFontHeight);
    if Builder.HasOutOfFlow then
      PlaceOutOfFlowObjects(Info, KnownMetrics, Line);
    if Builder.HasFloats then
      PlaceFloatingObjects(Info, KnownMetrics, Opportunity, Line);
    { all else that has position: relative }
    if Builder.HasRelative then
      for Item in Line.Items do
        if Item.LayoutResult <> nil then
          Item.Rect.Offset := Item.Rect.Offset + ComputeRelativeOffsetForInline(FSpace, Item.Fragment.Style);
  finally
    Builder.Free;
  end;

  { and inlines with it, that move all that is in them }
  FStates.ApplyRelativePositioning(FSpace, Line);
  FStates.CreateBoxFragments(FSpace, Line, Metrics.LineHeight, Info.IsBlockInInline);
  { the next line can go on from here }
  FContext.KeepBoxStates(FStates, Info.ItemsData, Info.EndItemIndex);

  if Info.UseFirstLineStyle then
    FBuilder.StyleVariant := TStyleVariant.kFirstLine;
  if Info.IsEmptyLine then
    Exit;
  { how high the line is over and under its baseline }
  if not Metrics.IsEmpty then
    FBuilder.Metrics := Metrics;
  { the block has its place at the upper side already }
  if Info.IsBlockInInline then
    Exit;
  { from the baseline to the upper side }
  if FBlock.IsInitialLetterBox then
  begin
    Metrics := AdjustInitialLetterInTextPosition(Line);
    if not Metrics.IsEmpty then
    begin
      FBuilder.Metrics := Metrics;
      Line.MoveInBlockDirection(Metrics.Ascent);
    end;
  end
  else if not FBlock.IsSVGText then
    { there everything is placed by itself }
    Line.MoveInBlockDirection(Metrics.Ascent);
  { the width is known last }
  FBuilder.Size.InlineSize := InlineSize;
end;

{ <br clear=left> and the like }
procedure TInlineLayoutAlgorithm.AddClearanceAfterLine(Info: TLineInfo);
var
  Item: TInlineItem;
  ClearType: TClearType;
  Before: TLayoutUnit;
  Offset: TBfcOffset;
begin
  { the line must end with a <br> }
  if Info.Results = nil then
    Exit;
  Item := Info.Results[High(Info.Results)].Item;
  if (Item.LayoutObject = nil) or not Item.LayoutObject.IsBR then
    Exit;
  ClearType := Item.Style.ClearType(Style.GetDirection);
  if ClearType = TClearType.kNone then
    Exit;
  { from the lower side of the line }
  Before := FBuilder.LineBoxBfcBlockOffset.Value + FBuilder.LineHeight;
  Offset := TBfcOffset.Create(LayoutUnit(0), Before);
  { as far as floats on that side reach }
  AdjustToClearance(FBuilder.ExclusionSpace.ClearanceOffset(ClearType), Offset);
  { the next line begins so much lower }
  FBuilder.ClearanceAfterLine := Offset.BlockOffset - Before;
end;

{ floats before all text: they do not depend on where the line is }
function TInlineLayoutAlgorithm.PositionLeadingFloats(var ExclusionSpace: TExclusionSpace): TLeadingFloats;
var
  Items: TInlineItems;
  Index: LongInt;
  Float: TLeadingFloat;
begin
  Result.Floats := nil;
  Items := FContext.Data.Items;
  Index := 0;
  { where this line begins }
  if FBreakToken <> nil then
    Index := FBreakToken.Start.ItemIndex;
  { up to the first thing that makes a line }
  while (Index < Length(Items)) and Items[Index].IsEmptyItem do
  begin
    if Items[Index].ItemType = TInlineItemType.kFloating then
    begin
      { the block must know that floats hang on its place }
      if Items[Index].LayoutObject.Style.FloatType(FSpace.Mode.Direction) = TFloatType.kLeft then
        FBuilder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kFloatLeft])
      else
        FBuilder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kFloatRight]);
      Float.ItemIndex := Index;
      Float.PositionedFloat := PositionedFloatAt(FSpace.ExpectedBfcBlockOffset, Items[Index].LayoutObject,
        ExclusionSpace);
      System.Insert(Float, Result.Floats, Length(Result.Floats));
    end;
    Inc(Index);
  end;
  { the line does not look at these again }
  Result.HandledIndex := Index;
end;

procedure TInlineLayoutAlgorithm.PropagateChildrenData(Line: TLogicalLineItems);
var
  I: LongInt;
  Item: TLogicalLineItem;
  ChildStyle: TComputedStyle;
begin
  I := 0;
  { what is in a box was handed on by the box }
  while I < Line.Count do
  begin
    Item := Line.Items[I];
    if Item.LayoutResult <> nil then
    begin
      ChildStyle := Item.Fragment.Style;
      { as it was before position: relative }
      FBuilder.PropagateFrom(Item.Fragment, Item.Rect.Offset - ComputeRelativeOffsetForInline(FSpace, ChildStyle),
        ComputeRelativeOffsetForOofInInline(FSpace, ChildStyle), nil);
      if Item.ChildrenCount > 0 then
        Inc(I, Item.ChildrenCount - 1);
    end
    { the box is given to the block, and not taken twice }
    else if Item.OutOfFlowBox <> nil then
    begin
      FBuilder.AddOofInlineCandidate(TLayoutBox(Item.OutOfFlowBox), Item.Rect.Offset, Item.ContainerMode,
        FBuilder.LineHeight);
      Item.OutOfFlowBox := nil;
    end;
    Inc(I);
  end;
  FBuilder.MoveOofCandidatesToDescendants;
end;

function TInlineLayoutAlgorithm.Layout: TLayoutResult;
var
  InitialExclusionSpace: TExclusionSpace;
  LeadingFloats: TLeadingFloats;
  { used only beside shapes }
  IsPushedByFloats, UsesNewSize: Boolean;
  BfcBlockOffset, LetterClearance: TLayoutUnit;
  ClearType: TClearType;
  Opportunities: TLayoutOpportunities;
  LineOpportunity: TLineLayoutOpportunity;
  { while the height of the line changes what room it has }
  PreviousLineBlockSize, LineBlockSize, BlockDelta, TotalBlockSize, NewSize, OldSize, BlockStartAdjust: TLayoutUnit;
  Index: LongInt;
  Info: TLineInfo;
  Breaker: TLineBreaker;
  Line: TLogicalLineItems;
  Block: TLayoutResult;

  { a new place to try, or a little further down }
  procedure StartAgain(const Delta: TLayoutUnit);
  begin
    BlockDelta := Delta;
    PreviousLineBlockSize := kIndefiniteSize;
    LineBlockSize := LayoutUnit(0);
  end;

begin
  InitialExclusionSpace := FSpace.ExclusionSpace;
  { all that would be so if the line stayed empty }
  FEndMarginStrut := FSpace.MarginStrut;
  FBuilder.AdjoiningObjectTypes := FSpace.AdjoiningObjectTypes;
  FLinesUntilClamp := FSpace.LinesUntilClamp;
  LeadingFloats := PositionLeadingFloats(InitialExclusionSpace);

  { the place that the line has if it has content }
  IsPushedByFloats := False;
  BfcBlockOffset := FSpace.ForcedBfcBlockOffset.ValueOr(FSpace.BfcOffset.BlockOffset + FSpace.MarginStrut.Sum);
  { clear on the block pushes it down }
  if FSpace.HasClearanceOffset and (BfcBlockOffset < FSpace.ClearanceOffset) then
  begin
    BfcBlockOffset := FSpace.ClearanceOffset;
    IsPushedByFloats := True;
  end;
  { only the first line looks out for an initial letter }
  if FContext.ItemsBuilder.IsEmpty then
  begin
    if FContext.Data.HasInitialLetterBox then
      ClearType := TClearType.kBoth
    else
      ClearType := Style.ClearType(FSpace.Mode.Direction);
    LetterClearance := FSpace.ExclusionSpace.InitialLetterClearanceOffset(ClearType);
    if LetterClearance > BfcBlockOffset then
    begin
      BfcBlockOffset := LetterClearance;
      IsPushedByFloats := True;
    end;
  end;

  { the places beside and below floats, from the upper side on }
  Opportunities := InitialExclusionSpace.AllLayoutOpportunities(
    TBfcOffset.Create(FSpace.BfcOffset.LineOffset, BfcBlockOffset), FSpace.AvailableSize.InlineSize);
  Line := nil;
  Index := 0;
  StartAgain(LayoutUnit(0));
  { the last one has room for all, so this ends by itself }
  while True do
  begin
    { each try begins from nothing }
    FBuilder.Reset;
    { floats of the last try are forgotten }
    FBuilder.ExclusionSpace := InitialExclusionSpace;
    LineOpportunity := Opportunities[Index].ComputeLineLayoutOpportunity(FSpace.BfcOffset.LineOffset,
      FSpace.AvailableSize.InlineSize, LineBlockSize, BlockDelta);
    { break the text for that width }
    Info := TLineInfo.Create;
    Breaker := TLineBreaker.Create(FBlock, FContext.Data, TLineBreakerMode.kContent, FSpace, LineOpportunity,
      LeadingFloats, FBreakToken, @FBuilder.ExclusionSpace);
    Breaker.NextLine(Info);
    Breaker.Free;
    { the letter is as wide as its ink }
    if FBlock.IsInitialLetterBox then
      Info.SetWidth(Info.AvailableWidth, CalculateInitialLetterBoxInlineSize(Info));

    { a block in the line has been laid out by now }
    Block := Info.BlockInInlineResult;
    if Block <> nil then
    begin
      { it needs to begin again, and so do all outside }
      if Block.Status <> TLayoutStatus.kSuccess then
        Exit(Block);
      if Block.IsPushedByFloats then
        FBuilder.IsPushedByFloats := True;
    end;
    { the line has content, so its place is final }
    if not Info.IsEmptyLine then
    begin
      if (Block <> nil) and Block.BfcBlockOffset.HasValue then
      begin
        FBuilder.BfcBlockOffset := Block.BfcBlockOffset;
        FBuilder.LineBoxBfcBlockOffset := Block.BfcBlockOffset;
      end
      else
      begin
        { a usual line }
        FBuilder.BfcBlockOffset := BfcBlockOffset;
        FBuilder.LineBoxBfcBlockOffset := Info.BfcOffset.BlockOffset;
        if IsPushedByFloats then
          FBuilder.IsPushedByFloats := True;
      end;
      { floats before this were placed for another offset }
      if (FBuilder.AdjoiningObjectTypes <> []) and (BfcBlockOffset <> FSpace.ExpectedBfcBlockOffset) then
        Exit(FBuilder.Abort(TLayoutStatus.kBfcBlockOffsetResolved));
    end;

    { a word is too long for this place: perhaps there is more room below }
    if Info.HasOverflow and not LineOpportunity.IsEqualToAvailableFloatInlineSize(FSpace.AvailableSize.InlineSize) and
      Style.ShouldWrapLine then
    begin
      { with a shape there may be room only a little further down }
      if Opportunities[Index].HasShapeExclusions and (BlockDelta < Opportunities[Index].Rect.BlockSize) and
        not Opportunities[Index].IsBlockDeltaBelowShapes(BlockDelta) then
      begin
        StartAgain(BlockDelta + LayoutUnit(1));
        Continue;
      end;
      { to the next place below }
      if Index < High(Opportunities) then
      begin
        StartAgain(LayoutUnit(0));
        Inc(Index);
        Continue;
      end;
    end;

    { the line fits here as far as its width goes }
    PrepareBoxStates(Info);
    Line := TLogicalLineItems.Create;
    CreateLine(LineOpportunity, Info, Line);

    { a letter that stands out moves the line down }
    BlockStartAdjust := MaxUnit(Info.InitialLetterBlockStartAdjustment, LayoutUnit(0));
    if not BlockStartAdjust.IsZero then
      FBuilder.LineBoxBfcBlockOffset := Info.BfcOffset.BlockOffset + BlockStartAdjust;
    { the height that needs room }
    TotalBlockSize := MaxUnit(Info.InitialLetterBoxBlockSize, FBuilder.LineHeight);

    { beside a shape a higher line may have less room }
    if Opportunities[Index].HasShapeExclusions and not Info.IsEmptyLine then
    begin
      { what room is there for the line as high as it is? }
      NewSize := Opportunities[Index].ComputeLineLayoutOpportunity(FSpace.BfcOffset.LineOffset,
        FSpace.AvailableSize.InlineSize, TotalBlockSize, BlockDelta).AvailableInlineSize;
      OldSize := LineOpportunity.AvailableInlineSize;
      { a line may go to and fro between two heights: then only the narrower one is taken }
      if PreviousLineBlockSize = TotalBlockSize then
        UsesNewSize := NewSize < OldSize
      else
        UsesNewSize := NewSize <> OldSize;
      if UsesNewSize then
      begin
        PreviousLineBlockSize := LineBlockSize;
        LineBlockSize := TotalBlockSize;
        Continue;
      end;
    end;
    { too high for the room between two floats }
    if (TotalBlockSize + BlockDelta > Opportunities[Index].Rect.BlockSize) and (Index < High(Opportunities)) then
    begin
      StartAgain(LayoutUnit(0));
      Inc(Index);
      Continue;
    end;

    { this is the line }
    FBuilder.BreakToken := Info.BreakToken;
    FBuilder.BaseDirection := Info.BaseDirection;
    { it lies in the margins of what is around it }
    if Info.IsEmptyLine then
    begin
      FBuilder.IsSelfCollapsing := True;
      FBuilder.IsEmptyLine := True;
      { the place may have been fixed from outside }
      if FSpace.ForcedBfcBlockOffset.HasValue then
      begin
        FBuilder.BfcBlockOffset := FSpace.ForcedBfcBlockOffset;
        FBuilder.LineBoxBfcBlockOffset := FSpace.ForcedBfcBlockOffset;
      end;
    end
    else
    begin
      { a line with content parts margins }
      AddClearanceAfterLine(Info);
      FBuilder.Size.BlockSize := FBuilder.LineHeight;
      if not Info.IsBlockInInline then
      begin
        { its height counts for those that come next }
        FEndMarginStrut := Default(TMarginStrut);
        if FSpace.ClampsLines then
          Dec(FLinesUntilClamp);
      end;
      FBuilder.ResetAdjoiningObjectTypes;
    end;
    Break;
  end;

  { all that the next line or block needs }
  FBuilder.EndMarginStrut := FEndMarginStrut;
  FBuilder.LinesUntilClamp := FLinesUntilClamp;
  PropagateChildrenData(Line);
  Result := FBuilder.ToLineBoxFragment;
  { kept, until the block knows where the line goes }
  FContext.ItemsBuilder.KeepLineItems(Result.Line, Line);
end;

end.
