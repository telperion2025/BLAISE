{ blink.flex_layout_algorithm - lays out flex containers, and -webkit-box. After Chromium 150's
  third_party/blink/renderer/core/layout/flex/flex_layout_algorithm.* and flex_line.h. Copyright 2018-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A container is never split among columns or pages.
  - No scrollbars.
  - Lines between the items (row-rule, column-rule) are not known yet.
  - Along the main axis, or main, is along the lines of items. Across them is cross. }
unit blink.flex_layout_algorithm;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}{$excessprecision off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.writing_mode, blink.computed_style, blink.layout_geometry,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.length_utils, blink.block_node,
  blink.style_alignment, blink.flex_line_breaker;

type
  TFlexLayoutAlgorithm = class(TLayoutAlgorithm)
  private type
    { the items are asked for in three ways: to place them, for the width of a row, and for that of columns side by
      side }
    TPhase = (kLayout, kRowIntrinsicSize, kColumnWrapIntrinsicSize);

    { a value for each side as the container sees them }
    TFlexSides = record
      MainStart, MainEnd, CrossStart, CrossEnd: TLayoutUnit;
    end;

    TFlexLine = record
      { in the order in which they are placed }
      Items: TArray<LongInt>;
      { what is left along the line, and how thick the line is }
      MainFreeSpace, CrossSize: TLayoutUnit;
      { from the edge that the group is aligned to. Min if there is none }
      MajorBaseline, MinorBaseline: TLayoutUnit;
      { margins that are auto come before justify-content }
      AutoMarginCount: LongInt;
      { from the edge of the container }
      CrossOffset: TLayoutUnit;
    end;
    TFlexLines = TArray<TFlexLine>;
  private
    { the style, read once }
    FIsWebkitBox, FIsColumn, FIsWrapReverse, FIsReverse, FIsMultiLine, FIsHorizontalFlow: Boolean;
    { the thickness of the line is known before the items are, or some item has a percentage of a height }
    FIsCrossSizeDefinite, FHasColumnPercentFlexBasis: Boolean;
    { text-wrap: balance for flex boxes. 0 without it }
    FBalanceMinLineCount: LongInt;
    FChildPercentageSize: TLogicalSize;
    { between two items, and between two lines }
    FItemGap, FLineGap: TLayoutUnit;
    FItems: TFlexItems;
    { those with position: absolute, which are no items }
    FOofChildren: TArray<TLayoutBox>;
    { the height with borders, and for columns the widest word in any item }
    FTotalBlockSize, FLargestMinContribution: TLayoutUnit;

    { with -webkit-box-pack }
    function ResolvedJustifyContent: TContentAlignment;
    { with -webkit-box-align. What is start and end is turned to the lines here }
    function ResolvedAlignSelf(ChildStyle: TComputedStyle; IsOutOfFlow: Boolean = False): TItemPosition;
    { from top, right, bottom and left }
    function ToFlexSides(const Strut: TPhysicalBoxStrut): TFlexSides;
    function MainContentExtent(const SumHypotheticalSize: TLayoutUnit): TLayoutUnit;
    { from the edge that its group is aligned to, with the margin }
    function AscentFrom(const Item: TFlexItem; const Baseline, BlockSize: TLayoutUnit): TLayoutUnit;
    function BaselineAscent(const Item: TFlexItem; Fragment: TPhysicalBoxFragment): TLayoutUnit;
    function SynthesizedAscent(const Item: TFlexItem; const BlockSize: TLayoutUnit): TLayoutUnit;
    { is the item kept from getting smaller than its content? }
    function ShouldApplyAutoMinSize(Child: TLayoutBox): Boolean;

    { three kinds of room for an item: to ask how wide it wants to be, to find flex-basis, and to lay it out }
    function SpaceForIntrinsicInlineSize(Child: TLayoutBox; Alignment: TItemPosition): TConstraintSpace;
    function SpaceForFlexBasis(Child: TLayoutBox): TConstraintSpace;
    function SpaceForLayout(Child: TLayoutBox; Alignment: TItemPosition; IsInitialBlockSizeIndefinite: Boolean;
      const OverrideInlineSize, MainSize, LineCrossSize: TOptionalUnit): TConstraintSpace;

    { finds flex-basis, the limits, and how the item is aligned }
    function CreateItem(Child: TLayoutBox; IsOnlyChild: Boolean; Phase: TPhase): TFlexItem;
    procedure CreateItems(Phase: TPhase);
    { only for a container with a single line }
    function DefiniteLineCrossSize: TOptionalUnit;
    { TotalIntrinsicBlockSize: with borders and paddings }
    function PlaceItems(Phase: TPhase; out TotalIntrinsicBlockSize: TLayoutUnit): TFlexLines;
    { for row-reverse, column-reverse and wrap-reverse }
    procedure ApplyReversals(var Lines: TFlexLines);
    { now the size of the container is known }
    procedure GiveItemsFinalPositionAndSize(var Lines: TFlexLines);
    procedure HandleOutOfFlowItems;

    { how wide the container wants to be }
    function MinMaxSizesOfRow: TMinMaxSizesResult;
    function MinMaxSizesOfMultilineColumn: TMinMaxSizesResult;
  public
    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry); override;
    procedure Trace(Visitor: TVisitor); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

{ where the first item or line begins }
function InitialContentPositionOffset(const Data: TContentAlignment; const FreeSpace: TLayoutUnit; Count: LongInt;
  IsReverse: Boolean): TLayoutUnit;

implementation

uses
  blink.length, blink.dom, blink.qualified_name, blink.form_state, blink.css_value_keywords, blink.text_direction,
  blink.font_metrics,
  blink.layout_style,
  blink.baseline_utils, blink.layout_unit_diffuser, blink.table_layout_algorithm;

type
  Kw = TCSSValueID;

  { finds the baselines of the container }
  TBaselineAccumulator = record
    FontBaseline: TFontBaseline;
    { those of the first and the last line. Fallback: if nothing in the line is aligned to a baseline }
    FirstMajor, FirstMinor, FirstFallback, LastMajor, LastMinor, LastFallback: TOptionalUnit;
    procedure AddItem(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
      const BlockOffset: TLayoutUnit; IsFirstLine, IsLastLine: Boolean);
    procedure AddLine(const CrossOffset, CrossSize, MajorBaseline, MinorBaseline: TLayoutUnit; IsFirst,
      IsLast: Boolean);
    function FirstBaseline: TOptionalUnit;
    function LastBaseline: TOptionalUnit;
  end;

{ --- TBaselineAccumulator --- }

procedure TBaselineAccumulator.AddItem(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  const BlockOffset: TLayoutUnit; IsFirstLine, IsLastLine: Boolean);
begin
  { the first item that is there }
  if IsFirstLine and not FirstFallback.HasValue then
    FirstFallback := BlockOffset + FirstBaselineOrSynthesize(Fragment, Mode, FontBaseline);
  { the last one stays }
  if IsLastLine then
    LastFallback := BlockOffset + LastBaselineOrSynthesize(Fragment, Mode, FontBaseline);
end;

procedure TBaselineAccumulator.AddLine(const CrossOffset, CrossSize, MajorBaseline, MinorBaseline: TLayoutUnit;
  IsFirst, IsLast: Boolean);
begin
  { those of the major group are measured from the start, the others from the end }
  if MajorBaseline <> TLayoutUnit.Min then
  begin
    if IsFirst then
      FirstMajor := CrossOffset + MajorBaseline;
    if IsLast then
      LastMajor := CrossOffset + MajorBaseline;
  end;
  if MinorBaseline <> TLayoutUnit.Min then
  begin
    if IsFirst then
      FirstMinor := CrossOffset + CrossSize - MinorBaseline;
    if IsLast then
      LastMinor := CrossOffset + CrossSize - MinorBaseline;
  end;
end;

function TBaselineAccumulator.FirstBaseline: TOptionalUnit;
begin
  { aligned ones are before all others }
  if FirstMajor.HasValue then
    Result := FirstMajor
  else if FirstMinor.HasValue then
    Result := FirstMinor
  else
    Result := FirstFallback;
end;

function TBaselineAccumulator.LastBaseline: TOptionalUnit;
begin
  if LastMinor.HasValue then
    Result := LastMinor
  else if LastMajor.HasValue then
    Result := LastMajor
  else
    Result := LastFallback;
end;

{ --- free space --- }

function InitialContentPositionOffset(const Data: TContentAlignment; const FreeSpace: TLayoutUnit; Count: LongInt;
  IsReverse: Boolean): TLayoutUnit;
begin
  Result := LayoutUnit(0);
  case Data.Distribution of
    { the first item begins at the edge }
    TContentDistribution.kSpaceBetween:
      begin
        { a reversed line begins at the other edge }
        if IsReverse and not ((FreeSpace > 0) and (Count > 1)) then
          Result := FreeSpace;
        Exit;
      end;
    TContentDistribution.kSpaceAround:
      { half of what is between two items }
      if (FreeSpace > 0) and (Count > 0) then
        Exit(FreeSpace / (2 * Count))
      else
        { nothing to share: they are in the middle, and do not stick out at the start }
        Exit((FreeSpace / 2).ClampNegativeToZero);
    TContentDistribution.kSpaceEvenly:
      if (FreeSpace > 0) and (Count > 0) then
        Exit(FreeSpace / (Count + 1))
      else
        Exit((FreeSpace / 2).ClampNegativeToZero);
    TContentDistribution.kStretch:
      begin
        if IsReverse then
          Result := FreeSpace;
        Exit;
      end;
  end;
  { safe: does not stick out at the start }
  if (FreeSpace <= 0) and (Data.Overflow = TOverflowAlignment.kSafe) then
    Exit;
  case Data.Position of
    TContentPosition.kCenter: Result := FreeSpace / 2;
    TContentPosition.kStart: ;
    TContentPosition.kEnd: Result := FreeSpace;
    { flex-end goes round with the direction, end does not }
    TContentPosition.kFlexEnd:
      if not IsReverse then
        Result := FreeSpace;
  else
    if IsReverse then
      Result := FreeSpace;
  end;
end;

{ what goes between items or lines, in addition to gaps }
function ContentDistributionSpace(const Data: TContentAlignment; const FreeSpace: TLayoutUnit; Count: LongInt):
  TLayoutUnitDiffuser;
begin
  Result := Default(TLayoutUnitDiffuser);
  { one item alone has nothing beside it }
  if (FreeSpace <= 0) or (Count <= 1) then
    Exit;
  case Data.Distribution of
    { between: none at the edges. Evenly: also before the first and after the last. Around: half as much there }
    TContentDistribution.kSpaceBetween: Result := TLayoutUnitDiffuser.Create(FreeSpace, Count - 1);
    TContentDistribution.kSpaceEvenly: Result := TLayoutUnitDiffuser.Create(FreeSpace, Count + 1);
    TContentDistribution.kSpaceAround: Result := TLayoutUnitDiffuser.Create(FreeSpace, Count);
  end;
end;

{ --- TFlexLayoutAlgorithm --- }

constructor TFlexLayoutAlgorithm.Create(ABox: TLayoutBox; ASpace: TConstraintSpace;
  const AGeometry: TFragmentGeometry);
begin
  inherited;
  FIsWebkitBox := Style.IsDeprecatedFlexbox;
  FIsColumn := Style.IsColumnFlexbox;
  FIsWrapReverse := Style.IsWrapReverseFlexbox;
  FIsReverse := Style.IsReverseFlexbox;
  FIsMultiLine := Style.IsMultiLineFlexbox;
  { is the main axis from left to right on the page? }
  FIsHorizontalFlow := IsHorizontalWritingMode(Style.GetWritingMode) <> FIsColumn;
  { the width of a container is always known in layout }
  FIsCrossSizeDefinite := FIsColumn or (ChildAvailableSize.BlockSize <> kIndefiniteSize);
  FBalanceMinLineCount := Style.BalancedFlexLineCount;
  FChildPercentageSize := CalculateChildPercentageSize(Space, Box, ChildAvailableSize);
  { for a row, column-gap is between the items }
  FItemGap := Style.UsedColumnGap(FChildPercentageSize.InlineSize);
  FLineGap := Style.UsedRowGap(FChildPercentageSize.BlockSize);
  { for a column the two change places }
  if FIsColumn then
  begin
    FItemGap := FLineGap;
    FLineGap := Style.UsedColumnGap(FChildPercentageSize.InlineSize);
  end;
end;

procedure TFlexLayoutAlgorithm.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited;
  for I := 0 to High(FItems) do
    Visitor.Trace(FItems[I].Box);
  for I := 0 to High(FOofChildren) do
    Visitor.Trace(FOofChildren[I]);
end;

{ without left and right }
function TFlexLayoutAlgorithm.ResolvedJustifyContent: TContentAlignment;
var
  IsLeft, IsStart: Boolean;
begin
  { the old names of the property }
  if FIsWebkitBox then
  begin
    Result := Default(TContentAlignment);
    if Style.WebkitBoxPack = Kw.kCenter then
      Result.Position := TContentPosition.kCenter
    else if Style.WebkitBoxPack = Kw.kEnd then
      Result.Position := TContentPosition.kFlexEnd
    else
      Result.Position := TContentPosition.kFlexStart;
    if Style.WebkitBoxPack = Kw.kJustify then
      Result.Distribution := TContentDistribution.kSpaceBetween;
    Exit;
  end;

  Result := ToContentAlignment(Style.JustifyContent);
  { left and right are what is left to be done }
  if not (Result.Position in [TContentPosition.kLeft, TContentPosition.kRight]) then
    Exit;
  IsLeft := Result.Position = TContentPosition.kLeft;
  { along a row they depend on the direction of the text }
  if not FIsColumn then
    IsStart := IsLeft = Space.Mode.IsLtr
  { in a column left and right mean nothing, so it is start }
  else if Space.Mode.IsHorizontal then
    IsStart := True
  else
    IsStart := (Space.Mode.BlockStart = TPhysicalDirection.kLeft) = IsLeft;
  if IsStart then
    Result.Position := TContentPosition.kStart
  else
    Result.Position := TContentPosition.kEnd;
end;

function TFlexLayoutAlgorithm.ResolvedAlignSelf(ChildStyle: TComputedStyle; IsOutOfFlow: Boolean): TItemPosition;
var
  ChildSide, StartSide: TPhysicalDirection;
  ChildMode: TWritingDirectionMode;
begin
  { auto margins across the line take what is free, so the item does not stretch }
  if not IsOutOfFlow then
    if FIsHorizontalFlow then
    begin
      if ChildStyle.MarginTop.IsAuto or ChildStyle.MarginBottom.IsAuto then
        Exit(TItemPosition.kFlexStart);
    end
    else if ChildStyle.MarginLeft.IsAuto or ChildStyle.MarginRight.IsAuto then
      Exit(TItemPosition.kFlexStart);

  if FIsWebkitBox then
  begin
    if Style.WebkitBoxAlign = Kw.kBaseline then
      Result := TItemPosition.kBaseline
    else if Style.WebkitBoxAlign = Kw.kCenter then
      Result := TItemPosition.kCenter
    else if Style.WebkitBoxAlign = Kw.kStart then
      Result := TItemPosition.kFlexStart
    else if Style.WebkitBoxAlign = Kw.kEnd then
      Result := TItemPosition.kFlexEnd
    else
      Result := TItemPosition.kStretch;
    Exit;
  end;

  { without a word items stretch }
  Result := blink.style_alignment.ResolvedAlignSelf(ChildStyle, TItemPosition.kStretch, Style).Position;
  case Result of
    TItemPosition.kStart: Exit(TItemPosition.kFlexStart);
    TItemPosition.kEnd: Exit(TItemPosition.kFlexEnd);
    { the start of the item itself, which may run another way }
    TItemPosition.kSelfStart, TItemPosition.kSelfEnd:
      begin
        ChildMode := ChildStyle.GetWritingDirection;
        if FIsColumn then
          StartSide := Space.Mode.InlineStart
        else
          StartSide := Space.Mode.BlockStart;
        { the side of the child that lies along that axis }
        if ChildMode.IsHorizontal = (StartSide in [TPhysicalDirection.kLeft, TPhysicalDirection.kRight]) then
          ChildSide := ChildMode.InlineStart
        else
          ChildSide := ChildMode.BlockStart;
        if (ChildSide = StartSide) = (Result = TItemPosition.kSelfStart) then
          Exit(TItemPosition.kFlexStart);
        Exit(TItemPosition.kFlexEnd);
      end;
  end;
  { the lines go up, so the two edges change places }
  if FIsWrapReverse then
    if Result = TItemPosition.kFlexStart then
      Result := TItemPosition.kFlexEnd
    else if Result = TItemPosition.kFlexEnd then
      Result := TItemPosition.kFlexStart;
end;

{ for a column, main is down }
function TFlexLayoutAlgorithm.ToFlexSides(const Strut: TPhysicalBoxStrut): TFlexSides;
var
  Sides: TBoxStrut;
begin
  Sides := ToLogicalStrut(Strut, Space.Mode);
  if FIsColumn then
  begin
    Result.MainStart := Sides.BlockStart;
    Result.MainEnd := Sides.BlockEnd;
    Result.CrossStart := Sides.InlineStart;
    Result.CrossEnd := Sides.InlineEnd;
  end
  else
  begin
    Result.MainStart := Sides.InlineStart;
    Result.MainEnd := Sides.InlineEnd;
    Result.CrossStart := Sides.BlockStart;
    Result.CrossEnd := Sides.BlockEnd;
  end;
end;

{ the room for a line. Max if there is no end. SumHypotheticalSize: of the longest one, or kIndefiniteSize }
function TFlexLayoutAlgorithm.MainContentExtent(const SumHypotheticalSize: TLayoutUnit): TLayoutUnit;
var
  Intrinsic: TLayoutUnit;
begin
  { the length of a row is the width, which is known }
  if not FIsColumn then
    Exit(ChildAvailableSize.InlineSize);
  { a column without a height is as long as its longest line }
  Intrinsic := kIndefiniteSize;
  if SumHypotheticalSize <> kIndefiniteSize then
    Intrinsic := SumHypotheticalSize + BorderPadding.BlockSum;
  Result := ComputeBlockSizeForFragment(Space, Box, BorderPadding, Intrinsic, Builder.Size.InlineSize);
  if Result = kIndefiniteSize then
  begin
    { it may still end at max-height }
    Result := ComputeInitialMinMaxBlockSizes(Space, Box, BorderPadding).MaxSize;
    if Result = TLayoutUnit.Max then
      Exit;
  end;
  Result := (Result - BorderPadding.BlockSum).ClampNegativeToZero;
end;

function TFlexLayoutAlgorithm.AscentFrom(const Item: TFlexItem; const Baseline, BlockSize: TLayoutUnit): TLayoutUnit;
var
  Margins: TFlexSides;
begin
  Result := Baseline;
  { seen from the other edge }
  if FIsWrapReverse <> (Item.Alignment = TItemPosition.kLastBaseline) then
    Result := BlockSize - Result;
  Margins := ToFlexSides(Item.InitialMargins);
  if Item.BaselineGroup = TBaselineGroup.kMajor then
    Result := Margins.CrossStart + Result
  else
    Result := Margins.CrossEnd + Result;
end;

function TFlexLayoutAlgorithm.BaselineAscent(const Item: TFlexItem; Fragment: TPhysicalBoxFragment): TLayoutUnit;
var
  Baseline: TLayoutUnit;
begin
  { where the first or the last line of text stands }
  if Item.Alignment = TItemPosition.kLastBaseline then
    Baseline := LastBaselineOrSynthesize(Fragment, Item.BaselineMode, Style.GetFontBaseline)
  else
    Baseline := FirstBaselineOrSynthesize(Fragment, Item.BaselineMode, Style.GetFontBaseline);
  Result := AscentFrom(Item, Baseline, Fragment.LogicalSize(Item.BaselineMode).BlockSize);
end;

function TFlexLayoutAlgorithm.SynthesizedAscent(const Item: TFlexItem; const BlockSize: TLayoutUnit): TLayoutUnit;
begin
  { there was no layout, so the lower edge or the middle is taken }
  Result := AscentFrom(Item, SynthesizedBaseline(Style.GetFontBaseline, Item.BaselineMode.IsFlippedLines, BlockSize),
    BlockSize);
end;

function TFlexLayoutAlgorithm.ShouldApplyAutoMinSize(Child: TLayoutBox): Boolean;
begin
  { min-width: auto means 0 for those }
  if FIsWebkitBox or Child.Style.ContainsSize or Child.Style.IsScrollContainer then
    Exit(False);
  if FIsHorizontalFlow then
    Result := Child.Style.MinWidth.HasAuto
  else
    Result := Child.Style.MinHeight.HasAuto;
end;

{ --- spaces --- }

function TFlexLayoutAlgorithm.SpaceForIntrinsicInlineSize(Child: TLayoutBox; Alignment: TItemPosition):
  TConstraintSpace;
begin
  { without a width, as that is what is asked for }
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child, Result);
  Result.SetAvailableSize(TLogicalSize.Create(kIndefiniteSize, ChildAvailableSize.BlockSize));
  Result.SetPercentageSize(TLogicalSize.Create(kIndefiniteSize, FChildPercentageSize.BlockSize));
  { in a single row the item is as high as the container, which may give it a width by its ratio }
  if not FIsColumn and not FIsMultiLine and (Alignment = TItemPosition.kStretch) then
    Result.SetBlockAutoBehavior(TAutoSizeBehavior.kStretchExplicit);
end;

function TFlexLayoutAlgorithm.SpaceForFlexBasis(Child: TLayoutBox): TConstraintSpace;
begin
  { the room of the container, as percentages are of that }
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child, Result);
  Result.SetAvailableSize(ChildAvailableSize);
  Result.SetPercentageSize(FChildPercentageSize);
end;

function TFlexLayoutAlgorithm.SpaceForLayout(Child: TLayoutBox; Alignment: TItemPosition;
  IsInitialBlockSizeIndefinite: Boolean; const OverrideInlineSize, MainSize, LineCrossSize: TOptionalUnit):
  TConstraintSpace;
var
  Available, Percentage: TLogicalSize;
  Gaps: TLayoutUnit;
begin
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
  { its own formatting context, and painted in one go }
  SetOrthogonalFallbackInlineSizeIfNeeded(Style, Child, Result);
  Result.IsPaintedAtomically := True;
  Available := ChildAvailableSize;
  Percentage := FChildPercentageSize;
  { balanced lines share the container in equal parts from the start }
  if FBalanceMinLineCount > 0 then
  begin
    Gaps := FLineGap * (FBalanceMinLineCount - 1);
    if FIsColumn then
    begin
      if Available.InlineSize <> kIndefiniteSize then
        Available.InlineSize := (Available.InlineSize - Gaps) / FBalanceMinLineCount;
    end
    else if Available.BlockSize <> kIndefiniteSize then
      Available.BlockSize := (Available.BlockSize - Gaps) / FBalanceMinLineCount;
  end;

  { down is the main axis }
  if FIsColumn then
  begin
    { columns side by side: the width that was found before }
    if OverrideInlineSize.HasValue then
    begin
      Available.InlineSize := OverrideInlineSize.Value;
      Result.SetIsFixedInlineSize(True);
    end
    else if LineCrossSize.HasValue then
      Available.InlineSize := LineCrossSize.Value;
    { the size along the line is final }
    if MainSize.HasValue then
    begin
      Available.BlockSize := MainSize.Value;
      Result.SetIsFixedBlockSize(True);
    end;
  end
  else
  begin
    if LineCrossSize.HasValue then
      Available.BlockSize := LineCrossSize.Value;
    if MainSize.HasValue then
    begin
      Available.InlineSize := MainSize.Value;
      Result.SetIsFixedInlineSize(True);
    end;
  end;

  { fills the line across, if that is known by now }
  if (not FIsMultiLine and FIsCrossSizeDefinite or LineCrossSize.HasValue) and
    (Alignment = TItemPosition.kStretch) then
    if FIsColumn then
      Result.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchExplicit)
    else
      Result.SetBlockAutoBehavior(TAutoSizeBehavior.kStretchExplicit);
  { the item has the height of its content, so percentages in it cannot be worked out }
  if IsInitialBlockSizeIndefinite then
  begin
    Result.SetIsInitialBlockSizeIndefinite(True);
    if not MainSize.HasValue then
    begin
      Available.BlockSize := kIndefiniteSize;
      Percentage.BlockSize := kIndefiniteSize;
    end;
  end;
  Result.SetAvailableSize(Available);
  Result.SetPercentageSize(Percentage);
end;

{ --- items --- }

function TFlexLayoutAlgorithm.CreateItem(Child: TLayoutBox; IsOnlyChild: Boolean; Phase: TPhase): TFlexItem;
var
  Item: TFlexItem;
  ChildStyle: TComputedStyle;
  { of the child }
  ChildBorderPadding: TBoxStrut;
  PhysicalBorderPadding: TPhysicalBoxStrut;
  BasisSpace, ChildSpace: TConstraintSpace;
  Contributions: TMinMaxSizesResult;
  { do its lines run along the main axis? }
  IsMainInline, HasAspectRatio: Boolean;
  LayoutResult: TLayoutResult;
  FlexBasis, MainLength: TLength;
  AutoMinLength: TAutoLength;
  BaseBorderSize, AutoMinSize: TLayoutUnit;

  { the content's widths, worked out when needed }
  function SizesFunc(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := blink.block_node.ComputeMinMaxSizes(Child, ChildStyle.GetWritingMode, SizeType, ChildSpace);
  end;

  function InlineSize: TLayoutUnit;
  begin
    Result := CalculateInitialFragmentGeometry(ChildSpace, Child).BorderBoxSize.InlineSize;
  end;

  { the content's height. It may need a layout, which is done once }
  function BlockSizeFunc(SizeType: TSizeType): TLayoutUnit;
  var
    Size: TLayoutUnit;
  begin
    { an image knows without one }
    if Child.IsReplaced then
      Exit(ComputeReplacedSize(Child, ChildSpace, ChildBorderPadding, TReplacedSizeMode.kIgnoreBlockLengths)
        .BlockSize);
    { the width gives the height }
    if HasAspectRatio and (SizeType = TSizeType.kContent) then
    begin
      Size := InlineSize;
      if Size <> kIndefiniteSize then
        Exit(BlockSizeFromAspectRatio(ChildBorderPadding, ChildStyle.LogicalAspectRatio, ChildStyle.RatioIsOfBorderBox,
          Size));
    end;
    Result := CalculateIntrinsicBlockSizeIgnoringChildren(Child, ChildBorderPadding);
    if Result = kIndefiniteSize then
    begin
      if LayoutResult = nil then
        LayoutResult := LayoutBlockNode(Child, ChildSpace);
      Result := LayoutResult.IntrinsicBlockSize;
    end;
    { the limits of the width count for the height too }
    if HasAspectRatio then
      Result := ComputeTransferredMinMaxBlockSizes(ChildStyle.LogicalAspectRatio,
        ComputeMinMaxInlineSizes(BasisSpace, Child, ChildBorderPadding, TAutoLength.kAuto, SizesFunc, True,
        TFitContentMode.kNormal, kIndefiniteSize), ChildBorderPadding, ChildStyle.RatioIsOfBorderBox)
        .ClampSizeToMinAndMax(Result);
  end;

  { the same two, but remember that the size came from the content }
  function BasisSizesFunc(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Item.IsUsedFlexBasisIndefinite := True;
    Result := SizesFunc(SizeType);
  end;

  function BasisBlockSizeFunc(SizeType: TSizeType): TLayoutUnit;
  begin
    Item.IsUsedFlexBasisIndefinite := True;
    Result := BlockSizeFunc(SizeType);
  end;

  { one length along the main axis, whichever way the item runs }
  function ResolveMainLength(const Length: TLength; const AutoLength: TAutoLength): TLayoutUnit;
  begin
    if not IsMainInline then
      Exit(ResolveMainBlockLength(BasisSpace, ChildStyle, ChildBorderPadding, BasisBlockSizeFunc, Length, AutoLength,
        kIndefiniteSize));
    Result := ResolveMainInlineLength(BasisSpace, ChildStyle, ChildBorderPadding, BasisSizesFunc, Length, AutoLength);
    if Result = kIndefiniteSize then
      Result := BasisSizesFunc(TSizeType.kContent).Sizes.MaxSize;
  end;

  function ComputeBaseBorderSize: TLayoutUnit;
  var
    AutoSize: TAutoLength;
    Size: TLayoutUnit;
  begin
    AutoSize := TAutoLength.kAuto;
    { flex-basis: auto takes width or height }
    if FlexBasis.HasAuto then
    begin
      { these are not wider than the room in a -webkit-box }
      if FIsWebkitBox and ((Style.WebkitBoxOrient = Kw.kHorizontal) or
        (Style.WebkitBoxAlign <> Kw.kStretch)) then
        Size := ResolveMainLength(MainLength, TAutoLength.kFitContent)
      else
        Size := ResolveMainLength(MainLength, TAutoLength.kMaxContent);
      if not ChildStyle.BoxSizingIsBorderBox then
        Size := Size - Item.BorderPadding;
      AutoSize := TAutoLength.Create(Size);
    end;
    Result := ResolveMainLength(FlexBasis, AutoSize);
    { the caption is not in the height of a table }
    if not IsMainInline and not Item.IsUsedFlexBasisIndefinite and Child.IsTable then
      Result := Result + CaptionBlockSizeOfTable(Child, ChildSpace);
  end;

  { Max if it says nothing }
  function SpecifiedSizeSuggestion: TLayoutUnit;
  begin
    { no size is given }
    if MainLength.HasAuto then
      Exit(TLayoutUnit.Max);
    if IsMainInline then
      Result := ResolveMainInlineLength(BasisSpace, ChildStyle, ChildBorderPadding, SizesFunc, MainLength,
        TAutoLength.kAuto)
    else
      Result := ResolveMainBlockLength(BasisSpace, ChildStyle, ChildBorderPadding, BlockSizeFunc, MainLength,
        TAutoLength.kAuto, kIndefiniteSize);
    if Result = kIndefiniteSize then
      Result := TLayoutUnit.Max;
  end;

  { Max if it need not be known }
  function ContentSizeSuggestion(const Specified: TLayoutUnit): TLayoutUnit;
  var
    MinLength: TLength;
    Extent: TLayoutUnit;
  begin
    if FIsHorizontalFlow then
      MinLength := ChildStyle.MinWidth
    else
      MinLength := ChildStyle.MinHeight;
    { the content takes a layout for columns, so it is left out where the answer cannot matter }
    if MinLength.IsAuto and (Specified <= BaseBorderSize) then
    begin
      if Item.FlexShrink = 0 then
        Exit(TLayoutUnit.Max);
      { if it fits, it does not shrink }
      Extent := MainContentExtent(kIndefiniteSize);
      if (Extent <> TLayoutUnit.Max) and (Specified + Item.MainAxisMargins <= Extent) and
        (FIsMultiLine or IsOnlyChild) then
        Exit(TLayoutUnit.Max);
    end;
    { the longest word, or the whole height }
    if IsMainInline then
      Result := SizesFunc(TSizeType.kContent).Sizes.MinSize
    else
      Result := BlockSizeFunc(TSizeType.kContent);
    if not Child.IsReplaced and HasAspectRatio then
      if IsMainInline then
        Result := MaxUnit(Result, SizesFunc(TSizeType.kIntrinsic).Sizes.MinSize)
      else
        Result := MaxUnit(Result, BlockSizeFunc(TSizeType.kIntrinsic));
  end;

begin
  Item := Default(TFlexItem);
  ChildStyle := Child.Style;
  Item.Box := Child;
  { how the item shares what is free or missing }
  Item.FlexGrow := ChildStyle.FlexGrowIn(Style);
  Item.FlexShrink := ChildStyle.FlexShrinkIn(Style);
  Item.Alignment := ResolvedAlignSelf(ChildStyle);
  Item.IsHorizontalFlow := FIsHorizontalFlow;
  LayoutResult := nil;
  HasAspectRatio := ChildStyle.AspectRatioType <> TAspectRatioType.kAuto;

  { how wide columns side by side are depends on the widest item in each }
  if Phase = TPhase.kColumnWrapIntrinsicSize then
  begin
    ChildSpace := SpaceForIntrinsicInlineSize(Child, Item.Alignment);
    Contributions := ComputeMinAndMaxContentContribution(Style, Child, ChildSpace, Default(TMinMaxSizesFloatInput));
    Item.MaxContentContribution := Contributions.Sizes.MaxSize;
    FLargestMinContribution := MaxUnit(FLargestMinContribution, Contributions.Sizes.MinSize +
      ComputeMarginsFor(ChildSpace, ChildStyle, Space.Mode).InlineSum);
  end;

  { do lines of text in the item run along the main axis? }
  IsMainInline := IsHorizontalWritingMode(ChildStyle.GetWritingMode) = FIsHorizontalFlow;
  BasisSpace := SpaceForFlexBasis(Child);
  Item.InitialMargins := ComputePhysicalMargins(ChildStyle,
    BasisSpace.MarginPaddingPercentageSize.ClampIndefiniteToZero.ToPhysical(BasisSpace.Mode.WritingMode));
  ChildBorderPadding := ComputeBorders(BasisSpace, Child) + ComputePadding(BasisSpace, ChildStyle);
  PhysicalBorderPadding := ChildBorderPadding.ToPhysical(ChildStyle.GetWritingDirection);
  { what counts is along the main axis }
  if FIsHorizontalFlow then
  begin
    Item.AutoMarginCount := Ord(ChildStyle.MarginLeft.IsAuto) + Ord(ChildStyle.MarginRight.IsAuto);
    Item.BorderPadding := PhysicalBorderPadding.HorizontalSum;
    MainLength := ChildStyle.Width;
  end
  else
  begin
    Item.AutoMarginCount := Ord(ChildStyle.MarginTop.IsAuto) + Ord(ChildStyle.MarginBottom.IsAuto);
    Item.BorderPadding := PhysicalBorderPadding.VerticalSum;
    MainLength := ChildStyle.Height;
  end;
  ChildSpace := SpaceForLayout(Child, Item.Alignment, FIsColumn and not IsMainInline, Item.MaxContentContribution,
    TOptionalUnit.None, TOptionalUnit.None);

  { the size before it grows or shrinks }
  FlexBasis := ChildStyle.FlexBasis;
  if FIsColumn and FlexBasis.MayHavePercentDependence then
    FHasColumnPercentFlexBasis := True;
  BaseBorderSize := ComputeBaseBorderSize;
  Item.BaseContentSize := BaseBorderSize - Item.BorderPadding;

  { min-width: auto is the lesser of the given size and that of the content }
  AutoMinLength := TAutoLength.kAuto;
  if ShouldApplyAutoMinSize(Child) then
  begin
    AutoMinSize := SpecifiedSizeSuggestion;
    AutoMinSize := MinUnit(AutoMinSize, ContentSizeSuggestion(AutoMinSize));
    if not ChildStyle.BoxSizingIsBorderBox then
      AutoMinSize := AutoMinSize - Item.BorderPadding;
    AutoMinLength := TAutoLength.Create(AutoMinSize);
  end;
  if IsMainInline then
    Item.MinMaxSizes := ComputeMinMaxInlineSizes(BasisSpace, Child, ChildBorderPadding, AutoMinLength, SizesFunc,
      True, TFitContentMode.kNormal, kIndefiniteSize)
  else
    Item.MinMaxSizes := ComputeMinMaxBlockSizes(BasisSpace, Child, ChildBorderPadding, AutoMinLength, BlockSizeFunc,
      kIndefiniteSize);
  { from here on without borders and paddings }
  Item.MinMaxSizes := Item.MinMaxSizes - Item.BorderPadding;
  { the size within the limits decides in which line it goes }
  Item.HypotheticalContentSize := Item.MinMaxSizes.ClampSizeToMinAndMax(Item.BaseContentSize);
  Item.FlexedContentSize := Item.HypotheticalContentSize;

  { without a ratio that gives it a height }
  Item.IsInitialBlockSizeIndefinite := FIsColumn and not IsMainInline and
    (ChildAvailableSize.BlockSize = kIndefiniteSize) and Item.IsUsedFlexBasisIndefinite and
    (Child.IsReplaced or not HasAspectRatio or (InlineSize = kIndefiniteSize));
  { with which others it shares a baseline }
  Item.BaselineMode := TWritingDirectionMode.Create(DetermineBaselineWritingMode(Space.Mode,
    ChildStyle.GetWritingMode, not FIsColumn), TTextDirection.kLtr);
  Item.BaselineGroup := DetermineBaselineGroup(Space.Mode, Item.BaselineMode.WritingMode, not FIsColumn,
    Item.Alignment = TItemPosition.kLastBaseline, FIsWrapReverse);
  Result := Item;
end;

procedure TFlexLayoutAlgorithm.CreateItems(Phase: TPhase);
var
  Children: TArray<TLayoutBox>;
  Count: LongInt;
  I: SizeInt;
begin
  Children := FlexChildren(Box);
  SetLength(FItems, Length(Children));
  Count := 0;
  for I := 0 to High(Children) do
    { those with position: absolute are handled at the end }
    if Children[I].IsOutOfFlow then
    begin
      if Phase = TPhase.kLayout then
        Insert(Children[I], FOofChildren, Length(FOofChildren));
    end
    else
    begin
      FItems[Count] := CreateItem(Children[I], Length(Children) = 1, Phase);
      Inc(Count);
    end;
  SetLength(FItems, Count);
end;

{ --- lines --- }

{ no value: it comes from the items }
function TFlexLayoutAlgorithm.DefiniteLineCrossSize: TOptionalUnit;
var
  Size: TLayoutUnit;
begin
  Result := TOptionalUnit.None;
  { several lines are as thick as their items }
  if FIsMultiLine then
    Exit;
  if FIsColumn then
    Size := ChildAvailableSize.InlineSize
  else
    Size := ChildAvailableSize.BlockSize;
  if Size = kIndefiniteSize then
    Exit;
  { a height that may still grow with the content is not definite }
  if not FIsColumn then
  begin
    if (Style.AspectRatioType <> TAspectRatioType.kAuto) and not Style.IsScrollContainer and
      Style.LogicalMinHeight.HasAuto then
      Exit;
    if Style.LogicalMinHeight.HasContentOrIntrinsic or Style.LogicalMaxHeight.HasContentOrIntrinsic then
      Exit;
  end;
  Result := Size;
end;

function TFlexLayoutAlgorithm.PlaceItems(Phase: TPhase; out TotalIntrinsicBlockSize: TLayoutUnit): TFlexLines;
var
  Broken: TFlexLineBreakerResult;
  InnerSize, SumCrossSize, MajorDescent, MinorDescent, CrossSize, MarginBoxSize, Ascent, Descent: TLayoutUnit;
  Definite: TOptionalUnit;
  Line: TFlexLine;
  LineIndex, Start, Count, I: LongInt;
  LayoutResult: TLayoutResult;

  { how large the item is across the line }
  function CrossSizeOf(const Item: TFlexItem): TLayoutUnit;
  var
    ItemSpace: TConstraintSpace;
    ItemBorderPadding: TBoxStrut;
    IsMainInline: Boolean;
    Size: TLogicalSize;
  begin
    { now with its final size along the line }
    ItemSpace := SpaceForLayout(Item.Box, Item.Alignment, Item.IsInitialBlockSizeIndefinite,
      Item.MaxContentContribution, Item.FlexedBorderBoxSize, TOptionalUnit.None);
    ItemBorderPadding := ComputeBorders(ItemSpace, Item.Box) + ComputePadding(ItemSpace, Item.Box.Style);
    IsMainInline := IsHorizontalWritingMode(Item.Box.Style.GetWritingMode) = FIsHorizontalFlow;
    { no layout is needed for an image }
    if Item.Box.IsReplaced then
    begin
      Size := ComputeReplacedSize(Item.Box, ItemSpace, ItemBorderPadding);
      if IsMainInline then
        Exit(Size.BlockSize);
      Exit(Size.InlineSize);
    end;
    { its lines run across, so its width is asked for }
    if not IsMainInline then
      Exit(ComputeInlineSizeForFragment(ItemSpace, Item.Box, ItemBorderPadding));
    if Phase = TPhase.kColumnWrapIntrinsicSize then
      Exit(Item.MaxContentContribution.Value);
    { the height is only known after a layout }
    LayoutResult := LayoutBlockNode(Item.Box, ItemSpace);
    if FIsHorizontalFlow then
      Result := LayoutResult.Fragment.Size.Height
    else
      Result := LayoutResult.Fragment.Size.Width;
  end;

begin
  CreateItems(Phase);
  Broken := BreakFlexItemsIntoLines(FItems, MainContentExtent(kIndefiniteSize), FItemGap, FIsMultiLine,
    FBalanceMinLineCount);
  { now that the longest line is known, a column has its length too }
  InnerSize := MainContentExtent(Broken.MaxSumHypotheticalSize);
  Definite := DefiniteLineCrossSize;

  SumCrossSize := LayoutUnit(0);
  Start := 0;
  SetLength(Result, Length(Broken.Lines));
  for LineIndex := 0 to High(Result) do
  begin
    Count := Broken.Lines[LineIndex].Count;
    { grows and shrinks the items of the line }
    FlexLine(FItems, Start, Count, InnerSize, Broken.Lines[LineIndex].SumHypotheticalSize, FItemGap);
    Line := Default(TFlexLine);
    SetLength(Line.Items, Count);
    Line.MainFreeSpace := InnerSize - FItemGap * (Count - 1);
    Line.MajorBaseline := TLayoutUnit.Min;
    Line.MinorBaseline := TLayoutUnit.Min;
    MajorDescent := TLayoutUnit.Min;
    MinorDescent := TLayoutUnit.Min;
    for I := 0 to Count - 1 do
    begin
      Line.Items[I] := Start + I;
      Line.MainFreeSpace := Line.MainFreeSpace - FItems[Start + I].FlexedMarginBoxSize;
      Inc(Line.AutoMarginCount, FItems[Start + I].AutoMarginCount);
      { without a baseline only the size matters }
      if not (FItems[Start + I].Alignment in [TItemPosition.kBaseline, TItemPosition.kLastBaseline]) then
      begin
        if not Definite.HasValue then
          { not needed if the line has its thickness already }
          Line.CrossSize := MaxUnit(Line.CrossSize, CrossSizeOf(FItems[Start + I]) +
            FItems[Start + I].CrossAxisMargins);
        Continue;
      end;

      { with a baseline: how far does it reach to both sides? }
      LayoutResult := nil;
      CrossSize := CrossSizeOf(FItems[Start + I]);
      if LayoutResult <> nil then
        Ascent := BaselineAscent(FItems[Start + I], LayoutResult.Box)
      else
        Ascent := SynthesizedAscent(FItems[Start + I], CrossSize);
      Descent := CrossSize + FItems[Start + I].CrossAxisMargins - Ascent;
      { the two groups are measured from different edges }
      if FItems[Start + I].BaselineGroup = TBaselineGroup.kMajor then
      begin
        Line.MajorBaseline := MaxUnit(Line.MajorBaseline, Ascent);
        MajorDescent := MaxUnit(MajorDescent, Descent);
        MarginBoxSize := Line.MajorBaseline + MajorDescent;
      end
      else
      begin
        Line.MinorBaseline := MaxUnit(Line.MinorBaseline, Ascent);
        MinorDescent := MaxUnit(MinorDescent, Descent);
        MarginBoxSize := Line.MinorBaseline + MinorDescent;
      end;
      Line.CrossSize := MaxUnit(Line.CrossSize, MarginBoxSize);
    end;
    { a single line in a container with a height is as thick as that }
    Line.CrossSize := Definite.ValueOr(Line.CrossSize);
    SumCrossSize := SumCrossSize + Line.CrossSize;
    Result[LineIndex] := Line;
    Start := Start + Count;
  end;

  { the height that the content alone needs }
  TotalIntrinsicBlockSize := BorderPadding.BlockSum;
  if Result <> nil then
    if FIsColumn then
      TotalIntrinsicBlockSize := TotalIntrinsicBlockSize + Broken.MaxSumHypotheticalSize
    else
      TotalIntrinsicBlockSize := TotalIntrinsicBlockSize + SumCrossSize + FLineGap * (Length(Result) - 1);
  TotalIntrinsicBlockSize := ClampIntrinsicBlockSize(Space, Box, BorderPadding, TotalIntrinsicBlockSize,
    kIndefiniteSize);
end;

procedure TFlexLayoutAlgorithm.ApplyReversals(var Lines: TFlexLines);
var
  Line: TFlexLine;
  I, K, Item, Last: LongInt;
begin
  { swaps the lines, and then the items in each line }
  if FIsWrapReverse then
    for I := 0 to Length(Lines) div 2 - 1 do
    begin
      Line := Lines[I];
      Lines[I] := Lines[High(Lines) - I];
      Lines[High(Lines) - I] := Line;
    end;
  if FIsReverse then
    for I := 0 to High(Lines) do
    begin
      Last := High(Lines[I].Items);
      for K := 0 to (Last + 1) div 2 - 1 do
      begin
        Item := Lines[I].Items[K];
        Lines[I].Items[K] := Lines[I].Items[Last - K];
        Lines[I].Items[Last - K] := Item;
      end;
    end;
end;

procedure TFlexLayoutAlgorithm.GiveItemsFinalPositionAndSize(var Lines: TFlexLines);
var
  JustifyContent, AlignContent: TContentAlignment;
  CrossContentSize, CrossFreeSpace, LineOffset, MainFreeSpace, MainOffset, CrossOffset, CrossSpace: TLayoutUnit;
  Accumulator: TBaselineAccumulator;
  BetweenLines, BetweenItems, AutoMargins, Extra: TLayoutUnitDiffuser;
  LineIndex, I, Item: LongInt;
  ItemResult: TLayoutResult;
  ItemStyle: TComputedStyle;
  Size: TLogicalSize;
  Margins: TFlexSides;
  LogicalMargins: TBoxStrut;
  Offset: TLogicalOffset;

  { shares what is free among the margins that are auto }
  procedure ResolveAutoMargins;
  var
    IsAuto: array[TLogicalDirection] of Boolean;
    Side: TLogicalDirection;
    MainStart, MainEnd, CrossStart, CrossEnd: Boolean;
    MarginSpace: TLayoutUnit;
  begin
    { which of the four are auto? }
    for Side := Low(Side) to High(Side) do
      IsAuto[Side] := ItemStyle.MarginsFor(Space.Mode, Side).IsAuto;
    if FIsColumn then
    begin
      MainStart := IsAuto[TLogicalDirection.kBlockStart];
      MainEnd := IsAuto[TLogicalDirection.kBlockEnd];
      CrossStart := IsAuto[TLogicalDirection.kInlineStart];
      CrossEnd := IsAuto[TLogicalDirection.kInlineEnd];
    end
    else
    begin
      MainStart := IsAuto[TLogicalDirection.kInlineStart];
      MainEnd := IsAuto[TLogicalDirection.kInlineEnd];
      CrossStart := IsAuto[TLogicalDirection.kBlockStart];
      CrossEnd := IsAuto[TLogicalDirection.kBlockEnd];
    end;
    { across the line: they never get negative }
    MarginSpace := CrossSpace.ClampNegativeToZero;
    if CrossStart and CrossEnd then
      MarginSpace := MarginSpace / 2;
    if CrossStart then
      Margins.CrossStart := MarginSpace;
    if CrossEnd then
      Margins.CrossEnd := MarginSpace;
    { along the line: what is left was shared out before }
    if MainStart then
      Margins.MainStart := AutoMargins.Next;
    if MainEnd then
      Margins.MainEnd := AutoMargins.Next;
  end;

  { where the item is across its line }
  function OffsetInLine(const Line: TFlexLine; const FlexItem: TFlexItem): TLayoutUnit;
  var
    Free: TLayoutUnit;
  begin
    Free := CrossSpace;
    { safe alignment keeps the start in sight }
    if not FIsWebkitBox and (blink.style_alignment.ResolvedAlignSelf(ItemStyle, TItemPosition.kStretch, Style)
      .Overflow = TOverflowAlignment.kSafe) then
      Free := Free.ClampNegativeToZero;
    Result := LayoutUnit(0);
    case FlexItem.Alignment of
      TItemPosition.kCenter: Result := Free / 2;
      TItemPosition.kFlexEnd: Result := Free;
      { one that stretches and has a size of its own is at the start, which may be the other edge }
      TItemPosition.kStretch:
        if FIsWrapReverse then
          Result := Free;
      TItemPosition.kBaseline, TItemPosition.kLastBaseline:
        { the baselines of a group are put in one place }
        if FlexItem.BaselineGroup = TBaselineGroup.kMajor then
          Result := Line.MajorBaseline - BaselineAscent(FlexItem, ItemResult.Box)
        else
          Result := Free - (Line.MinorBaseline - BaselineAscent(FlexItem, ItemResult.Box));
    end;
  end;

begin
  if Lines = nil then
    Exit;
  JustifyContent := ResolvedJustifyContent;
  AlignContent := ToContentAlignment(Style.AlignContent);
  { what the lines may share across }
  if FIsColumn then
    CrossContentSize := (Builder.Size.InlineSize - BorderPadding.InlineSum).ClampNegativeToZero
  else
    CrossContentSize := (FTotalBlockSize - BorderPadding.BlockSum).ClampNegativeToZero;
  CrossFreeSpace := CrossContentSize;
  for I := 0 to High(Lines) do
    CrossFreeSpace := CrossFreeSpace - Lines[I].CrossSize;
  CrossFreeSpace := CrossFreeSpace - FLineGap * High(Lines);

  if not FIsMultiLine then
  begin
    { a single line is as wide as the container }
    Lines[High(Lines)].CrossSize := CrossContentSize;
    CrossFreeSpace := LayoutUnit(0);
  end
  { align-content: stretch makes all lines thicker by the same }
  else if (CrossFreeSpace >= 0) and (AlignContent.IsNormal or
    (AlignContent.Distribution = TContentDistribution.kStretch)) then
  begin
    Extra := TLayoutUnitDiffuser.Create(CrossFreeSpace, Length(Lines));
    for I := 0 to High(Lines) do
      Lines[I].CrossSize := Lines[I].CrossSize + Extra.Next;
    CrossFreeSpace := LayoutUnit(0);
  end;
  { otherwise what is free goes around the lines }
  BetweenLines := ContentDistributionSpace(AlignContent, CrossFreeSpace, Length(Lines));
  LineOffset := InitialContentPositionOffset(AlignContent, CrossFreeSpace, Length(Lines), FIsWrapReverse);
  if FIsColumn then
    LineOffset := LineOffset + BorderPadding.InlineStart
  else
    LineOffset := LineOffset + BorderPadding.BlockStart;

  Accumulator := Default(TBaselineAccumulator);
  Accumulator.FontBaseline := Style.GetFontBaseline;
  for LineIndex := 0 to High(Lines) do
  begin
    Lines[LineIndex].CrossOffset := LineOffset;
    { only in a row do baselines run along the line }
    if not FIsColumn then
      Accumulator.AddLine(LineOffset, Lines[LineIndex].CrossSize, Lines[LineIndex].MajorBaseline,
        Lines[LineIndex].MinorBaseline, LineIndex = 0, LineIndex = High(Lines));

    MainFreeSpace := Lines[LineIndex].MainFreeSpace;
    AutoMargins := Default(TLayoutUnitDiffuser);
    { margins that are auto take all that is free, and justify-content gets nothing }
    if (Lines[LineIndex].AutoMarginCount > 0) and (MainFreeSpace > 0) then
    begin
      AutoMargins := TLayoutUnitDiffuser.Create(MainFreeSpace, Lines[LineIndex].AutoMarginCount);
      MainFreeSpace := LayoutUnit(0);
    end;
    BetweenItems := ContentDistributionSpace(JustifyContent, MainFreeSpace, Length(Lines[LineIndex].Items));
    MainOffset := InitialContentPositionOffset(JustifyContent, MainFreeSpace, Length(Lines[LineIndex].Items),
      FIsReverse);
    { begins within the border and padding }
    if FIsColumn then
      MainOffset := MainOffset + BorderPadding.BlockStart
    else
      MainOffset := MainOffset + BorderPadding.InlineStart;

    for I := 0 to High(Lines[LineIndex].Items) do
    begin
      Item := Lines[LineIndex].Items[I];
      ItemStyle := FItems[Item].Box.Style;
      { the final layout. Often it is the same as before, and taken from what was kept }
      ItemResult := LayoutBlockNode(FItems[Item].Box, SpaceForLayout(FItems[Item].Box, FItems[Item].Alignment,
        FItems[Item].IsInitialBlockSizeIndefinite, TOptionalUnit.None, FItems[Item].FlexedBorderBoxSize,
        Lines[LineIndex].CrossSize));
      Size := ItemResult.Fragment.LogicalSize(Space.Mode);
      Margins := ToFlexSides(FItems[Item].InitialMargins);
      CrossSpace := Lines[LineIndex].CrossSize - Margins.CrossStart - Margins.CrossEnd;
      if FIsColumn then
        CrossSpace := CrossSpace - Size.InlineSize
      else
        CrossSpace := CrossSpace - Size.BlockSize;
      ResolveAutoMargins;
      { across, and then along the line }
      CrossOffset := LineOffset + OffsetInLine(Lines[LineIndex], FItems[Item]) + Margins.CrossStart;
      MainOffset := MainOffset + Margins.MainStart;
      { turned to the way the container runs }
      if FIsColumn then
      begin
        Offset := TLogicalOffset.Create(CrossOffset, MainOffset);
        LogicalMargins := TBoxStrut.Create(Margins.CrossStart, Margins.CrossEnd, Margins.MainStart, Margins.MainEnd);
      end
      else
      begin
        Offset := TLogicalOffset.Create(MainOffset, CrossOffset);
        LogicalMargins := TBoxStrut.Create(Margins.MainStart, Margins.MainEnd, Margins.CrossStart, Margins.CrossEnd);
      end;
      { the next item comes after this one, its margin and what goes between }
      MainOffset := MainOffset + FItems[Item].FlexedBorderBoxSize + Margins.MainEnd + BetweenItems.Next + FItemGap;
      Builder.AddResult(ItemResult, Offset, LogicalMargins);
      Accumulator.AddItem(ItemResult.Box, Space.Mode, Offset.BlockOffset, LineIndex = 0, LineIndex = High(Lines));
    end;
    LineOffset := LineOffset + Lines[LineIndex].CrossSize + BetweenLines.Next + FLineGap;
  end;
  { a slider stands on its lower edge }
  if (Box.Element <> nil) and (Box.Element.HTMLTag = kInputTag) and (GetInputType(Box.Element) = TInputType.kRange) then
    Exit;
  Builder.FirstBaseline := Accumulator.FirstBaseline;
  Builder.LastBaseline := Accumulator.LastBaseline;
end;

{ --- boxes with position: absolute --- }

{ where along an axis the box is }
type
  TAxisEdge = (kStart, kCenter, kEnd);

procedure TFlexLayoutAlgorithm.HandleOutOfFlowItems;
var
  I: SizeInt;
  Size: TLogicalSize;
  MainEdge, CrossEdge, InlineEdge, BlockEdge: TAxisEdge;
  JustifyContent: TContentAlignment;
  Alignment: TItemPosition;
  Position: TLogicalStaticPosition;

  function EdgeOf(IsEnd: Boolean): TAxisEdge;
  begin
    if IsEnd then
      Result := TAxisEdge.kEnd
    else
      Result := TAxisEdge.kStart;
  end;

begin
  { the content box counts, now that the height is known }
  if FOofChildren = nil then
    Exit;
  Size := ShrinkLogicalSize(TLogicalSize.Create(Builder.Size.InlineSize, FTotalBlockSize), BorderPadding);
  { as if it were the only item }
  JustifyContent := ResolvedJustifyContent;
  if JustifyContent.Position = TContentPosition.kFlexEnd then
    MainEdge := EdgeOf(not FIsReverse)
  else if (JustifyContent.Position = TContentPosition.kCenter) or (JustifyContent.Distribution in
    [TContentDistribution.kSpaceAround, TContentDistribution.kSpaceEvenly]) then
    MainEdge := TAxisEdge.kCenter
  { start and end do not go round with the direction, others do }
  else if JustifyContent.Position in [TContentPosition.kStart, TContentPosition.kEnd] then
    MainEdge := EdgeOf(JustifyContent.Position = TContentPosition.kEnd)
  else
    MainEdge := EdgeOf(FIsReverse);

  for I := 0 to High(FOofChildren) do
  begin
    Alignment := ResolvedAlignSelf(FOofChildren[I].Style, True);
    if Alignment = TItemPosition.kCenter then
      CrossEdge := TAxisEdge.kCenter
    else
      { stretch is at the start, which wrap-reverse turns round }
      CrossEdge := EdgeOf((Alignment in [TItemPosition.kFlexEnd, TItemPosition.kLastBaseline]) or
        FIsWrapReverse and (Alignment = TItemPosition.kStretch));
    if FIsColumn then
    begin
      InlineEdge := CrossEdge;
      BlockEdge := MainEdge;
    end
    else
    begin
      InlineEdge := MainEdge;
      BlockEdge := CrossEdge;
    end;

    { the point is at that edge, or in the middle, of the content box }
    Position := TLogicalStaticPosition.Create(TLogicalOffset.Create(BorderPadding.InlineStart,
      BorderPadding.BlockStart));
    case BlockEdge of
      TAxisEdge.kStart: Position.BlockEdge := TBlockEdge.kBlockStart;
      TAxisEdge.kCenter:
        begin
          Position.BlockEdge := TBlockEdge.kBlockCenter;
          Position.Offset.BlockOffset := Position.Offset.BlockOffset + Size.BlockSize / 2;
        end;
    else
      Position.BlockEdge := TBlockEdge.kBlockEnd;
      Position.Offset.BlockOffset := Position.Offset.BlockOffset + Size.BlockSize;
    end;
    case InlineEdge of
      TAxisEdge.kStart: Position.InlineEdge := TInlineEdge.kInlineStart;
      TAxisEdge.kCenter:
        begin
          Position.InlineEdge := TInlineEdge.kInlineCenter;
          Position.Offset.InlineOffset := Position.Offset.InlineOffset + Size.InlineSize / 2;
        end;
    else
      Position.InlineEdge := TInlineEdge.kInlineEnd;
      Position.Offset.InlineOffset := Position.Offset.InlineOffset + Size.InlineSize;
    end;
    { align-self is across the main axis }
    if FIsColumn then
      Position.AlignSelfDirection := TLogicalAlignmentDirection.kInline
    else
      Position.AlignSelfDirection := TLogicalAlignmentDirection.kBlock;
    Builder.AddOofCandidate(FOofChildren[I], Position);
  end;
end;

function TFlexLayoutAlgorithm.Layout: TLayoutResult;
var
  Lines: TFlexLines;
  Intrinsic: TLayoutUnit;
begin
  { lines first, then the height, then all the places }
  Lines := PlaceItems(TPhase.kLayout, Intrinsic);
  FTotalBlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, Intrinsic, Builder.Size.InlineSize);
  ApplyReversals(Lines);
  GiveItemsFinalPositionAndSize(Lines);
  Builder.IntrinsicBlockSize := Intrinsic;
  Builder.Size.BlockSize := FTotalBlockSize;
  { the item changes when the height does }
  if FHasColumnPercentFlexBasis then
    Builder.HasDescendantThatDependsOnPercentageBlockSize := True;
  HandleOutOfFlowItems;
  Result := Builder.Finish;
end;

{ --- min-content and max-content --- }

function TFlexLayoutAlgorithm.MinMaxSizesOfMultilineColumn: TMinMaxSizesResult;
var
  Lines: TFlexLines;
  Sizes: TMinMaxSizes;
  Unused: TLayoutUnit;
  I: SizeInt;
begin
  { each column is as wide as its widest item }
  FLargestMinContribution := LayoutUnit(0);
  Lines := PlaceItems(TPhase.kColumnWrapIntrinsicSize, Unused);
  Sizes := TMinMaxSizes.Create(FLargestMinContribution, LayoutUnit(0));
  for I := 0 to High(Lines) do
    Sizes.MaxSize := Sizes.MaxSize + Lines[I].CrossSize;
  if Lines <> nil then
    { the gaps between the columns }
    Sizes.MaxSize := Sizes.MaxSize + FLineGap * High(Lines);
  Result := TMinMaxSizesResult.Create(Sizes + BorderPadding.InlineSum, True);
end;

function TFlexLayoutAlgorithm.MinMaxSizesOfRow: TMinMaxSizesResult;
var
  Broken: TFlexLineBreakerResult;
  Sizes, LineSizes: TMinMaxSizes;
  LargestMin: TLayoutUnit;
  Contributions: TMinMaxSizesResult;
  DependsOnBlock: Boolean;
  LineIndex, I, Item: LongInt;

  { what an item contributes: if it can neither grow nor shrink to Contribution, the size that it has }
  function FinalContribution(const FlexItem: TFlexItem; const Contribution: TLayoutUnit): TLayoutUnit;
  var
    Base: TLayoutUnit;
  begin
    Base := FlexItem.BaseContentSize + FlexItem.BorderPadding;
    Result := Contribution;
    if not FlexItem.IsUsedFlexBasisIndefinite and ((Contribution > Base) and (FlexItem.FlexGrow = 0) or
      (Contribution < Base) and (FlexItem.FlexShrink = 0)) then
      Result := FlexItem.HypotheticalContentSize + FlexItem.BorderPadding;
  end;

begin
  { how the lines are broken only matters if they are balanced }
  CreateItems(TPhase.kRowIntrinsicSize);
  if FBalanceMinLineCount > 0 then
    Broken := BreakFlexItemsIntoLines(FItems, TLayoutUnit.Max, FItemGap, FIsMultiLine, FBalanceMinLineCount)
  else
  begin
    SetLength(Broken.Lines, 1);
    Broken.Lines[0].Count := Length(FItems);
  end;

  Sizes := Default(TMinMaxSizes);
  LargestMin := LayoutUnit(0);
  DependsOnBlock := False;
  Item := 0;
  for LineIndex := 0 to High(Broken.Lines) do
  begin
    LineSizes := Default(TMinMaxSizes);
    for I := 0 to Broken.Lines[LineIndex].Count - 1 do
    begin
      { what an item asks for, by its content }
      Contributions := ComputeMinAndMaxContentContribution(Style, FItems[Item].Box,
        SpaceForIntrinsicInlineSize(FItems[Item].Box, FItems[Item].Alignment), Default(TMinMaxSizesFloatInput));
      DependsOnBlock := DependsOnBlock or Contributions.DependsOnBlockConstraints;
      { with several lines the narrowest way is one item in each }
      if FIsMultiLine then
        LargestMin := MaxUnit(LargestMin, Contributions.Sizes.MinSize + FItems[Item].MainAxisMargins)
      else
        LineSizes.MinSize := LineSizes.MinSize + FinalContribution(FItems[Item], Contributions.Sizes.MinSize);
      LineSizes.MaxSize := LineSizes.MaxSize + FinalContribution(FItems[Item], Contributions.Sizes.MaxSize);
      LineSizes := LineSizes + FItems[Item].MainAxisMargins;
      Inc(Item);
    end;
    { gaps between the items }
    if Broken.Lines[LineIndex].Count > 0 then
      LineSizes := LineSizes + FItemGap * (Broken.Lines[LineIndex].Count - 1);
    Sizes.Encompass(LineSizes);
  end;
  if FIsMultiLine then
    Sizes.MinSize := LargestMin;
  { of several lines the longest word may be longer because of negative margins }
  Sizes.MaxSize := MaxUnit(Sizes.MaxSize, Sizes.MinSize);
  Sizes.Encompass(LayoutUnit(0));
  Result := TMinMaxSizesResult.Create(Sizes + BorderPadding.InlineSum, DependsOnBlock);
end;

function TFlexLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Children: TArray<TLayoutBox>;
  Sizes: TMinMaxSizes;
  Contributions: TMinMaxSizesResult;
  DependsOnBlock: Boolean;
  ChildSpace: TConstraintSpace;
  Margins: TLayoutUnit;
  I: SizeInt;
begin
  { a size that does not depend on the items }
  if CalculateMinMaxSizesIgnoringChildren(Box, BorderPadding, Result) then
    Exit;
  if not FIsColumn then
    Exit(MinMaxSizesOfRow);
  if FIsMultiLine then
    Exit(MinMaxSizesOfMultilineColumn);

  { one column: the widest item decides }
  Sizes := Default(TMinMaxSizes);
  DependsOnBlock := False;
  Children := FlexChildren(Box);
  for I := 0 to High(Children) do
  begin
    if Children[I].IsOutOfFlow then
      Continue;
    ChildSpace := SpaceForIntrinsicInlineSize(Children[I], ResolvedAlignSelf(Children[I].Style));
    Contributions := ComputeMinAndMaxContentContribution(Style, Children[I], ChildSpace,
      Default(TMinMaxSizesFloatInput));
    Margins := ComputeMarginsFor(ChildSpace, Children[I].Style, Space.Mode).InlineSum;
    DependsOnBlock := DependsOnBlock or Contributions.DependsOnBlockConstraints;
    Sizes.MinSize := MaxUnit(Sizes.MinSize, Contributions.Sizes.MinSize + Margins);
    Sizes.MaxSize := MaxUnit(Sizes.MaxSize, Contributions.Sizes.MaxSize + Margins);
  end;
  Sizes.MaxSize := MaxUnit(Sizes.MaxSize, Sizes.MinSize);
  Sizes.Encompass(LayoutUnit(0));
  Result := TMinMaxSizesResult.Create(Sizes + BorderPadding.InlineSum, DependsOnBlock);
end;

end.
