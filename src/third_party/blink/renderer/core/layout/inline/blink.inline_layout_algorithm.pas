{ blink.inline_layout_algorithm - one line: finds a place for it beside floats, fills it, and puts all in it where it
  belongs. After Chromium 150's third_party/blink/renderer/core/layout/inline/inline_layout_algorithm.* and
  line_box_fragment_builder.*. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, text-fit, text-box-trim, text-combine-upright, SVG and pages yet, and text-wrap: balance and
    pretty break lines as usual. }
unit blink.inline_layout_algorithm;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.font_metrics, blink.computed_style, blink.layout_geometry, blink.exclusion_space,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.fragment_builder, blink.floats_utils,
  blink.inline_item, blink.line_info, blink.inline_box_state, blink.line_breaker, blink.inline_node;

type
  TInlineLayoutAlgorithm = class
  private type
    TLineClampState = (kShow, kHide, kLineClampEllipsis, kTextOverflowEllipsis);
  private
    FBlock: TLayoutBlockFlow;
    FSpace: TConstraintSpace;
    FBreakToken: TInlineBreakToken;
    FContext: TInlineChildLayoutContext;
    FBuilder: TLineBoxFragmentBuilder;
    FStates: TInlineLayoutStateStack;
    FEndMarginStrut: TMarginStrut;
    FLinesUntilClamp: LongInt;
    function Style: TComputedStyle; inline;
    procedure PrepareBoxStates(Info: TLineInfo);
    function LineClampState(Info: TLineInfo): TLineClampState;
    function ApplyTextAlign(Info: TLineInfo): TLayoutUnit;
    procedure PlaceBlockInInline(Piece: TInlineItemResult; Line: TLogicalLineItems);
    procedure PlaceOutOfFlowObjects(Info: TLineInfo; const Metrics: TFontHeight; Line: TLogicalLineItems);
    procedure PlaceFloatingObjects(Info: TLineInfo; const Metrics: TFontHeight; const Opportunity:
      TLineLayoutOpportunity;
      Line: TLogicalLineItems);
    procedure CreateLine(const Opportunity: TLineLayoutOpportunity; Info: TLineInfo; Line: TLogicalLineItems);
    procedure AddClearanceAfterLine(Info: TLineInfo);
    function PositionedFloatAt(const OriginBfcBlockOffset: TLayoutUnit; Box: TLayoutObject;
      var ExclusionSpace: TExclusionSpace): TPositionedFloat;
    function PositionLeadingFloats(var ExclusionSpace: TExclusionSpace): TLeadingFloats;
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
  if FBreakToken = nil then
    Exit;
  Builder := TLogicalLineBuilder.Create(FBlock, FContext.Data, FSpace, FStates);
  Builder.RebuildBoxStates(Info, FBreakToken.Start.ItemIndex);
  Builder.Free;
end;

function TInlineLayoutAlgorithm.LineClampState(Info: TLineInfo): TLineClampState;
begin
  if FSpace.ClampsLines and (FSpace.LinesUntilClamp <= 0) then
    Result := TLineClampState.kHide
  else if Info.IsBlockInInline then
    Result := TLineClampState.kShow
  else if FSpace.ClampsLines and (FSpace.LinesUntilClamp = 1) then
    Result := TLineClampState.kLineClampEllipsis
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
  SpaceLeft := Info.AvailableWidth - Info.WidthForAlignment;
  Align := Info.TextAlign;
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
  FBuilder.Size.InlineSize := Fragment.LogicalSize(FSpace.Mode).InlineSize;
  if not Child.IsSelfCollapsing then
    FStates.OnBlockInInline(Fragment.BaselineMetrics(FSpace.Mode, Default(TLineBoxStrut), Style.GetFontBaseline), Line);
  { for its margins and floats it is as if there were no line }
  FEndMarginStrut := Child.EndMarginStrut;
  FBuilder.ExclusionSpace := Child.ExclusionSpace;
  FBuilder.AdjoiningObjectTypes := Child.AdjoiningObjectTypes;
  FLinesUntilClamp := Child.LinesUntilClamp;
  if Fragment.MayHaveDescendantAboveBlockStart then
    FBuilder.MayHaveDescendantAboveBlockStart := True;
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
  if FSpace.Mode.IsRtl then
    BlockLevelOffset := BlockLevelOffset + FSpace.AvailableSize.InlineSize;
  HasContentBefore := False;
  HasRtlBlockLevel := False;
  for Item in Line.Items do
  begin
    HasContentBefore := HasContentBefore or Item.HasInFlowFragment;
    if Item.OutOfFlowBox = nil then
      Continue;
    Offset.BlockOffset := -Metrics.Ascent;
    if IsDisplayInlineType(Item.OutOfFlowBox.Style.OriginalDisplay) then
    begin
      Offset.InlineOffset := Item.Rect.Offset.InlineOffset;
      FBuilder.AddAdjoiningObjectTypes([TAdjoiningObjectType.kInlineOutOfFlow]);
    end
    else
    begin
      Offset.InlineOffset := BlockLevelOffset;
      if Info.BaseDirection = TTextDirection.kRtl then
        HasRtlBlockLevel := True
      else if HasContentBefore then
        Offset.BlockOffset := Offset.BlockOffset + Metrics.LineHeight;
    end;
    Item.Rect.Offset := Offset;
  end;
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

function TInlineLayoutAlgorithm.PositionedFloatAt(const OriginBfcBlockOffset: TLayoutUnit; Box: TLayoutObject;
  var ExclusionSpace: TExclusionSpace): TPositionedFloat;
var
  Unpositioned: TUnpositionedFloat;
begin
  Unpositioned := Default(TUnpositionedFloat);
  Unpositioned.Box := TLayoutBox(Box);
  Unpositioned.AvailableSize := FSpace.AvailableSize;
  if Box.IsReplaced then
    Unpositioned.PercentageSize := FSpace.ReplacedChildPercentageSize
  else
    Unpositioned.PercentageSize := FSpace.PercentageSize;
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
    if (Item.LayoutResult = nil) or not Item.Fragment.IsFloating then
      Continue;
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
  AlignOffset := ApplyTextAlign(Info);
  Builder := TLogicalLineBuilder.Create(FBlock, FContext.Data, FSpace, FStates);
  try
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
    end;

    if Info.HasLineEvenIfEmpty then
      FStates.LineBoxState.EnsureTextMetrics(Info.LineStyle, FStates.LineBoxState.Font, Style.GetFontBaseline)
    else if (Builder.InitialLetter <> nil) and FStates.LineBoxState.Metrics.IsEmpty then
      FStates.LineBoxState.Metrics := Default(TFontHeight);
    Metrics := FStates.LineBoxState.Metrics;

    ClampState := LineClampState(Info);
    if ClampState in [TLineClampState.kLineClampEllipsis, TLineClampState.kTextOverflowEllipsis] then
      InlineSize := TruncateLine(Info, InlineSize, Line, FStates)
    else if ClampState = TLineClampState.kHide then
    begin
      FBuilder.IsHiddenForPaint := True;
      for Item in Line.Items do
        Item.IsHiddenForPaint := True;
    end;
    InlineSize := InlineSize.ClampNegativeToZero;

    if Info.IsBlockInInline then
      FBuilder.BfcLineOffset := FSpace.BfcOffset.LineOffset
    else
    begin
      FBuilder.BfcLineOffset := Info.BfcOffset.LineOffset + AlignOffset;
      if Info.BaseDirection = TTextDirection.kLtr then
        FBuilder.BfcLineOffset := FBuilder.BfcLineOffset + Info.TextIndent;
    end;

    if Builder.InitialLetter <> nil then
    begin
      Exclusion := PostPlaceInitialLetterBox(Metrics, Builder.InitialLetter.Margins.ToBoxStrut(
        FSpace.Mode.IsFlippedLines), Line, TBfcOffset.Create(FBuilder.BfcLineOffset, Info.BfcOffset.BlockOffset), Info);
      FBuilder.ExclusionSpace.Add(Exclusion);
    end;
    KnownMetrics := Metrics;
    if Info.IsEmptyLine then
      KnownMetrics := Default(TFontHeight);
    if Builder.HasOutOfFlow then
      PlaceOutOfFlowObjects(Info, KnownMetrics, Line);
    if Builder.HasFloats then
      PlaceFloatingObjects(Info, KnownMetrics, Opportunity, Line);
    if Builder.HasRelative then
      for Item in Line.Items do
        if Item.LayoutResult <> nil then
          Item.Rect.Offset := Item.Rect.Offset + ComputeRelativeOffsetForInline(FSpace, Item.Fragment.Style);
  finally
    Builder.Free;
  end;

  FStates.ApplyRelativePositioning(FSpace, Line);
  FStates.CreateBoxFragments(FSpace, Line, Metrics.LineHeight, Info.IsBlockInInline);
  FContext.KeepBoxStates(FStates, Info.ItemsData, Info.EndItemIndex);

  if Info.UseFirstLineStyle then
    FBuilder.StyleVariant := TStyleVariant.kFirstLine;
  if Info.IsEmptyLine then
    Exit;
  if not Metrics.IsEmpty then
    FBuilder.Metrics := Metrics;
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
  if Info.Results = nil then
    Exit;
  Item := Info.Results[High(Info.Results)].Item;
  if (Item.LayoutObject = nil) or not Item.LayoutObject.IsBR then
    Exit;
  ClearType := Item.Style.ClearType(Style.GetDirection);
  if ClearType = TClearType.kNone then
    Exit;
  Before := FBuilder.LineBoxBfcBlockOffset.Value + FBuilder.LineHeight;
  Offset := TBfcOffset.Create(LayoutUnit(0), Before);
  AdjustToClearance(FBuilder.ExclusionSpace.ClearanceOffset(ClearType), Offset);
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
  if FBreakToken <> nil then
    Index := FBreakToken.Start.ItemIndex;
  while (Index < Length(Items)) and Items[Index].IsEmptyItem do
  begin
    if Items[Index].ItemType = TInlineItemType.kFloating then
    begin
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
  Result.HandledIndex := Index;
end;

procedure TInlineLayoutAlgorithm.PropagateChildrenData(Line: TLogicalLineItems);
var
  I: LongInt;
  Item: TLogicalLineItem;
  ChildStyle: TComputedStyle;
begin
  I := 0;
  while I < Line.Count do
  begin
    Item := Line.Items[I];
    if Item.LayoutResult <> nil then
    begin
      ChildStyle := Item.Fragment.Style;
      FBuilder.PropagateFrom(Item.Fragment, Item.Rect.Offset - ComputeRelativeOffsetForInline(FSpace, ChildStyle),
        ComputeRelativeOffsetForOofInInline(FSpace, ChildStyle), nil);
      if Item.ChildrenCount > 0 then
        Inc(I, Item.ChildrenCount - 1);
    end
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

  procedure StartAgain(const Delta: TLayoutUnit);
  begin
    BlockDelta := Delta;
    PreviousLineBlockSize := kIndefiniteSize;
    LineBlockSize := LayoutUnit(0);
  end;

begin
  InitialExclusionSpace := FSpace.ExclusionSpace;
  FEndMarginStrut := FSpace.MarginStrut;
  FBuilder.AdjoiningObjectTypes := FSpace.AdjoiningObjectTypes;
  FLinesUntilClamp := FSpace.LinesUntilClamp;
  LeadingFloats := PositionLeadingFloats(InitialExclusionSpace);

  IsPushedByFloats := False;
  BfcBlockOffset := FSpace.ForcedBfcBlockOffset.ValueOr(FSpace.BfcOffset.BlockOffset + FSpace.MarginStrut.Sum);
  if FSpace.HasClearanceOffset and (BfcBlockOffset < FSpace.ClearanceOffset) then
  begin
    BfcBlockOffset := FSpace.ClearanceOffset;
    IsPushedByFloats := True;
  end;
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

  Opportunities := InitialExclusionSpace.AllLayoutOpportunities(
    TBfcOffset.Create(FSpace.BfcOffset.LineOffset, BfcBlockOffset), FSpace.AvailableSize.InlineSize);
  Line := nil;
  Index := 0;
  StartAgain(LayoutUnit(0));
  { the last one has room for all, so this ends by itself }
  while True do
  begin
    FBuilder.Reset;
    FBuilder.ExclusionSpace := InitialExclusionSpace;
    LineOpportunity := Opportunities[Index].ComputeLineLayoutOpportunity(FSpace.BfcOffset.LineOffset,
      FSpace.AvailableSize.InlineSize, LineBlockSize, BlockDelta);
    Info := TLineInfo.Create;
    Breaker := TLineBreaker.Create(FBlock, FContext.Data, TLineBreakerMode.kContent, FSpace, LineOpportunity,
      LeadingFloats, FBreakToken, @FBuilder.ExclusionSpace);
    Breaker.NextLine(Info);
    Breaker.Free;
    if FBlock.IsInitialLetterBox then
      Info.SetWidth(Info.AvailableWidth, CalculateInitialLetterBoxInlineSize(Info));

    Block := Info.BlockInInlineResult;
    if Block <> nil then
    begin
      if Block.Status <> TLayoutStatus.kSuccess then
        Exit(Block);
      if Block.IsPushedByFloats then
        FBuilder.IsPushedByFloats := True;
    end;
    if not Info.IsEmptyLine then
    begin
      if (Block <> nil) and Block.BfcBlockOffset.HasValue then
      begin
        FBuilder.BfcBlockOffset := Block.BfcBlockOffset;
        FBuilder.LineBoxBfcBlockOffset := Block.BfcBlockOffset;
      end
      else
      begin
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
      if Opportunities[Index].HasShapeExclusions and (BlockDelta < Opportunities[Index].Rect.BlockSize) and
        not Opportunities[Index].IsBlockDeltaBelowShapes(BlockDelta) then
      begin
        StartAgain(BlockDelta + LayoutUnit(1));
        Continue;
      end;
      if Index < High(Opportunities) then
      begin
        StartAgain(LayoutUnit(0));
        Inc(Index);
        Continue;
      end;
    end;

    PrepareBoxStates(Info);
    Line := TLogicalLineItems.Create;
    CreateLine(LineOpportunity, Info, Line);

    BlockStartAdjust := MaxUnit(Info.InitialLetterBlockStartAdjustment, LayoutUnit(0));
    if not BlockStartAdjust.IsZero then
      FBuilder.LineBoxBfcBlockOffset := Info.BfcOffset.BlockOffset + BlockStartAdjust;
    TotalBlockSize := MaxUnit(Info.InitialLetterBoxBlockSize, FBuilder.LineHeight);

    { beside a shape a higher line may have less room }
    if Opportunities[Index].HasShapeExclusions and not Info.IsEmptyLine then
    begin
      NewSize := Opportunities[Index].ComputeLineLayoutOpportunity(FSpace.BfcOffset.LineOffset,
        FSpace.AvailableSize.InlineSize, TotalBlockSize, BlockDelta).AvailableInlineSize;
      OldSize := LineOpportunity.AvailableInlineSize;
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
    if (TotalBlockSize + BlockDelta > Opportunities[Index].Rect.BlockSize) and (Index < High(Opportunities)) then
    begin
      StartAgain(LayoutUnit(0));
      Inc(Index);
      Continue;
    end;

    FBuilder.BreakToken := Info.BreakToken;
    FBuilder.BaseDirection := Info.BaseDirection;
    if Info.IsEmptyLine then
    begin
      FBuilder.IsSelfCollapsing := True;
      FBuilder.IsEmptyLine := True;
      if FSpace.ForcedBfcBlockOffset.HasValue then
      begin
        FBuilder.BfcBlockOffset := FSpace.ForcedBfcBlockOffset;
        FBuilder.LineBoxBfcBlockOffset := FSpace.ForcedBfcBlockOffset;
      end;
    end
    else
    begin
      AddClearanceAfterLine(Info);
      FBuilder.Size.BlockSize := FBuilder.LineHeight;
      if not Info.IsBlockInInline then
      begin
        FEndMarginStrut := Default(TMarginStrut);
        if FSpace.ClampsLines then
          Dec(FLinesUntilClamp);
      end;
      FBuilder.ResetAdjoiningObjectTypes;
    end;
    Break;
  end;

  FBuilder.EndMarginStrut := FEndMarginStrut;
  FBuilder.LinesUntilClamp := FLinesUntilClamp;
  PropagateChildrenData(Line);
  Result := FBuilder.ToLineBoxFragment;
  FContext.ItemsBuilder.KeepLineItems(Result.Line, Line);
end;

end.
