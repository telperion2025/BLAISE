{ blink.constraint_space - what a box is told when it is laid out: the room there is, and what floats and margins
  come from above. After Chromium 150's third_party/blink/renderer/core/layout/constraint_space.h,
  constraint_space_builder.h and line_clamp_data.h. Copyright 2017 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The space is its own builder: it is made for a child, filled in, and not changed after that.
  - Nothing about pages and columns, text-box-trim, margin-trim, or the parts of line-clamp that are switched off
    in Chromium 150.
  - No guess at the place in the formatting context from an earlier layout. It only saves time. }
unit blink.constraint_space;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.writing_mode, blink.layout_geometry, blink.exclusion_space;

type
  TOptionalUnit = TOptional<TLayoutUnit>;

  { what auto is as a size: stretched only if there is no ratio, stretched in any case, or as the content needs }
  TAutoSizeBehavior = (kFitContent, kStretchImplicit, kStretchExplicit);
  { which baseline is asked for. An inline-block gives its last one }
  TBaselineAlgorithmType = (kDefault, kInlineBlock);
  { what in a box moves with it as long as its place is not known }
  TAdjoiningObjectType = (kFloatLeft, kFloatRight, kInlineOutOfFlow);
  TAdjoiningObjectTypes = set of TAdjoiningObjectType;
  { margins and paddings in percent: nearly always both are of the width }
  TDecorationPercentageResolutionType = (kContainingBlockInlineSize, kContainingBlockSize);

  { one yes or no for each side }
  TLogicalBoxSides = record
    InlineStart, InlineEnd, BlockStart, BlockEnd: Boolean;
  end;

  { how far a bracket in a formula has to reach above and below the line }
  TMathTargetStretchBlockSizes = record
    Ascent, Descent: TLayoutUnit;
  end;

  { what only one kind of layout knows }
  TConstraintSpaceData = class abstract(TGarbageCollected)
  public
    function IsSame(Other: TConstraintSpaceData): Boolean; virtual; abstract;
  end;

  TConstraintSpace = class(TGarbageCollected)
  private
    { that of the box, not that of its container }
    FMode: TWritingDirectionMode;
    FIsInParallelFlow, FAdjustInlineSize: Boolean;
    { the first one turns width and height round if the box is turned, the second allows a fallback for that }
    function AdjustedSize(const Size: TLogicalSize): TLogicalSize;
  public
    { the width for a box that runs across its container, if the container has no height }
    OrthogonalFallbackInlineSize: TLayoutUnit;
    UsesOrthogonalFallbackInlineSize: Boolean;

    { how large the box may be, and what percentages are of. kIndefiniteSize where it is not known }
    AvailableSize, PercentageSize: TLogicalSize;
    { for images and the like, if it is another height. Otherwise kIndefiniteSize }
    ReplacedChildPercentageBlockSize: TLayoutUnit;
    DecorationPercentageType: TDecorationPercentageResolutionType;
    { the size is given by the container, whatever the style says. The last one: percentages in it cannot be worked
      out }
    IsFixedInlineSize, IsFixedBlockSize, IsInitialBlockSizeIndefinite: Boolean;
    InlineAutoBehavior, BlockAutoBehavior: TAutoSizeBehavior;
    { a flex item in a column is at least as high as its content }
    MinBlockSizeShouldEncompassIntrinsicSize: Boolean;
    { stretch goes over those margins }
    IgnoreMarginsForStretch: TLogicalBoxSides;

    IsNewFormattingContext: Boolean;
    { a part of its container: no borders, margins or sizes of its own }
    IsAnonymous: Boolean;
    { it is painted as if it had a stacking context }
    IsPaintedAtomically, IsHiddenForPaint: Boolean;
    UseFirstLineStyle: Boolean;
    BaselineAlgorithmType: TBaselineAlgorithmType;

    { --- floats and margins from above. Only within the same formatting context }
    BfcOffset: TBfcOffset;
    { the place is known, from an earlier layout. This one is right }
    ForcedBfcBlockOffset: TOptionalUnit;
    { margins above that wait to be joined }
    MarginStrut: TMarginStrut;
    { the floats so far }
    ExclusionSpace: TExclusionSpace;
    AdjoiningObjectTypes: TAdjoiningObjectTypes;
    { some block around it is pushed down by those floats }
    AncestorHasClearancePastAdjoiningFloats: Boolean;
    IsPushedByFloats: Boolean;
    { Min if there is none }
    ClearanceOffset: TLayoutUnit;
    { of ruby in the line before }
    BlockStartAnnotationSpace: TLayoutUnit;
    { text ends after that many lines }
    ClampsLines: Boolean;
    LinesUntilClamp: LongInt;

    { --- tables }
    IsTableCell, IsTableCellChild, IsTableCellWithCollapsedBorders: Boolean;
    { the height of the cell is given, and what scrolls in it is as low as it may be }
    IsRestrictedBlockSizeTableCell, IsRestrictedBlockSizeTableCellChild: Boolean;
    HideTableCellIfEmpty: Boolean;
    TableCellBorders: TBoxStrut;
    { cells in a row are moved so that their first lines are at one height }
    TableCellAlignmentBaseline: TOptionalUnit;
    TableCellColumnIndex: LongInt;
    { what rows and sections get from their table }
    TableData: TGarbageCollected;
    TableIndex: LongInt;

    { what a subgrid gets from its grid }
    GridSubtree: TConstraintSpaceData;

    { --- MathML }
    TargetStretchInlineSize: TLayoutUnit;
    HasTargetStretchBlockSizes: Boolean;
    TargetStretchBlockSizes: TMathTargetStretchBlockSizes;

    { all sizes and offsets that are set are those of the container's writing mode. AdjustInlineSize: with a fallback
      if they are not known }
    constructor Create(ContainerMode: TWritingMode; const Mode: TWritingDirectionMode; IsNewFc: Boolean;
      AdjustInlineSize: Boolean = True);
    { for a layout that differs in a few things }
    constructor Copy(Source: TConstraintSpace);
    procedure Trace(Visitor: TVisitor); override;

    { and what percentages are of }
    procedure SetAvailableSize(const Size: TLogicalSize);
    procedure SetPercentageSize(const Size: TLogicalSize);
    procedure SetReplacedChildPercentageSize(const Size: TLogicalSize);
    procedure SetIsFixedInlineSize(Value: Boolean);
    procedure SetIsFixedBlockSize(Value: Boolean);
    procedure SetIsInitialBlockSizeIndefinite(Value: Boolean);
    procedure SetInlineAutoBehavior(Value: TAutoSizeBehavior);
    procedure SetBlockAutoBehavior(Value: TAutoSizeBehavior);
    procedure SetIgnoreMarginsForStretch(ContainerMode: TWritingMode; OverIsStart, UnderIsEnd: Boolean);
    { these do nothing for a new formatting context }
    procedure SetMarginStrut(const Value: TMarginStrut);
    procedure SetBfcOffset(const Value: TBfcOffset);
    procedure SetClearanceOffset(const Value: TLayoutUnit);
    procedure SetExclusionSpace(const Value: TExclusionSpace);
    procedure SetAdjoiningObjectTypes(Value: TAdjoiningObjectTypes);
    procedure SetTableCellBorders(const Borders: TBoxStrut; const CellMode, TableMode: TWritingDirectionMode);
    procedure SetTableCellAlignmentBaseline(const Value: TOptionalUnit);

    function HasClearanceOffset: Boolean; inline;
    function ExpectedBfcBlockOffset: TLayoutUnit;
    { margins and paddings in percent are of this }
    function MarginPaddingPercentageSize: TLogicalSize;
    function ReplacedChildPercentageSize: TLogicalSize;
    function ReplacedChildPercentageResolutionBlockSize: TLayoutUnit;
    function IsInlineAutoBehaviorStretch: Boolean; inline;
    function IsBlockAutoBehaviorStretch: Boolean; inline;
    { would a box be laid out in the same way? }
    function IsSame(Other: TConstraintSpace): Boolean;

    property Mode: TWritingDirectionMode read FMode;
    property IsInParallelFlow: Boolean read FIsInParallelFlow;
  end;

const
  kAdjoiningFloatBoth = [TAdjoiningObjectType.kFloatLeft, TAdjoiningObjectType.kFloatRight];

function IsSameUnit(const A, B: TOptionalUnit): Boolean;

implementation

function IsSameUnit(const A, B: TOptionalUnit): Boolean;
begin
  Result := (A.HasValue = B.HasValue) and (not A.HasValue or (A.Value = B.Value));
end;

{ what is not zero to begin with is set here }
constructor TConstraintSpace.Create(ContainerMode: TWritingMode; const Mode: TWritingDirectionMode; IsNewFc,
  AdjustInlineSize: Boolean);
begin
  inherited Create;
  FMode := Mode;
  FIsInParallelFlow := IsParallelWritingMode(ContainerMode, Mode.WritingMode);
  FAdjustInlineSize := AdjustInlineSize;
  OrthogonalFallbackInlineSize := kIndefiniteSize;
  ReplacedChildPercentageBlockSize := kIndefiniteSize;
  TargetStretchInlineSize := kIndefiniteSize;
  IsNewFormattingContext := IsNewFc;
  ClearanceOffset := TLayoutUnit.Min;
  TableIndex := -1;
end;

constructor TConstraintSpace.Copy(Source: TConstraintSpace);
begin
  { every field has to be here, and in IsSame }
  inherited Create;
  FMode := Source.FMode;
  FIsInParallelFlow := Source.FIsInParallelFlow;
  FAdjustInlineSize := Source.FAdjustInlineSize;
  OrthogonalFallbackInlineSize := Source.OrthogonalFallbackInlineSize;
  UsesOrthogonalFallbackInlineSize := Source.UsesOrthogonalFallbackInlineSize;
  AvailableSize := Source.AvailableSize;
  PercentageSize := Source.PercentageSize;
  ReplacedChildPercentageBlockSize := Source.ReplacedChildPercentageBlockSize;
  DecorationPercentageType := Source.DecorationPercentageType;
  IsFixedInlineSize := Source.IsFixedInlineSize;
  IsFixedBlockSize := Source.IsFixedBlockSize;
  IsInitialBlockSizeIndefinite := Source.IsInitialBlockSizeIndefinite;
  InlineAutoBehavior := Source.InlineAutoBehavior;
  BlockAutoBehavior := Source.BlockAutoBehavior;
  MinBlockSizeShouldEncompassIntrinsicSize := Source.MinBlockSizeShouldEncompassIntrinsicSize;
  IgnoreMarginsForStretch := Source.IgnoreMarginsForStretch;
  IsNewFormattingContext := Source.IsNewFormattingContext;
  IsAnonymous := Source.IsAnonymous;
  IsPaintedAtomically := Source.IsPaintedAtomically;
  IsHiddenForPaint := Source.IsHiddenForPaint;
  UseFirstLineStyle := Source.UseFirstLineStyle;
  BaselineAlgorithmType := Source.BaselineAlgorithmType;
  BfcOffset := Source.BfcOffset;
  ForcedBfcBlockOffset := Source.ForcedBfcBlockOffset;
  MarginStrut := Source.MarginStrut;
  ExclusionSpace := Source.ExclusionSpace;
  AdjoiningObjectTypes := Source.AdjoiningObjectTypes;
  AncestorHasClearancePastAdjoiningFloats := Source.AncestorHasClearancePastAdjoiningFloats;
  IsPushedByFloats := Source.IsPushedByFloats;
  ClearanceOffset := Source.ClearanceOffset;
  BlockStartAnnotationSpace := Source.BlockStartAnnotationSpace;
  ClampsLines := Source.ClampsLines;
  LinesUntilClamp := Source.LinesUntilClamp;
  IsTableCell := Source.IsTableCell;
  IsTableCellChild := Source.IsTableCellChild;
  IsTableCellWithCollapsedBorders := Source.IsTableCellWithCollapsedBorders;
  IsRestrictedBlockSizeTableCell := Source.IsRestrictedBlockSizeTableCell;
  IsRestrictedBlockSizeTableCellChild := Source.IsRestrictedBlockSizeTableCellChild;
  HideTableCellIfEmpty := Source.HideTableCellIfEmpty;
  TableCellBorders := Source.TableCellBorders;
  TableCellAlignmentBaseline := Source.TableCellAlignmentBaseline;
  TableCellColumnIndex := Source.TableCellColumnIndex;
  TableData := Source.TableData;
  TableIndex := Source.TableIndex;
  GridSubtree := Source.GridSubtree;
  TargetStretchInlineSize := Source.TargetStretchInlineSize;
  HasTargetStretchBlockSizes := Source.HasTargetStretchBlockSizes;
  TargetStretchBlockSizes := Source.TargetStretchBlockSizes;
end;

procedure TConstraintSpace.Trace(Visitor: TVisitor);
begin
  ExclusionSpace.Trace(Visitor);
  Visitor.Trace(TableData);
  Visitor.Trace(GridSubtree);
end;

{ from the container's inline and block size to those of this box }
function TConstraintSpace.AdjustedSize(const Size: TLogicalSize): TLogicalSize;
begin
  if FIsInParallelFlow then
    Exit(Size);
  { turned: the width of the container is the height for this box }
  Result := TLogicalSize.Create(Size.BlockSize, Size.InlineSize);
  { the height of a container is often not known, but a line needs some length }
  if FAdjustInlineSize and (Result.InlineSize = kIndefiniteSize) then
  begin
    Result.InlineSize := OrthogonalFallbackInlineSize;
    UsesOrthogonalFallbackInlineSize := True;
  end;
end;

procedure TConstraintSpace.SetAvailableSize(const Size: TLogicalSize);
begin
  AvailableSize := AdjustedSize(Size);
  PercentageSize := AvailableSize;
end;

procedure TConstraintSpace.SetPercentageSize(const Size: TLogicalSize);
begin
  PercentageSize := AdjustedSize(Size);
end;

procedure TConstraintSpace.SetReplacedChildPercentageSize(const Size: TLogicalSize);
begin
  ReplacedChildPercentageBlockSize := Size.BlockSize;
end;

procedure TConstraintSpace.SetIsFixedInlineSize(Value: Boolean);
begin
  if FIsInParallelFlow then
    IsFixedInlineSize := Value
  else
    IsFixedBlockSize := Value;
end;

procedure TConstraintSpace.SetIsFixedBlockSize(Value: Boolean);
begin
  if FIsInParallelFlow then
    IsFixedBlockSize := Value
  else
    IsFixedInlineSize := Value;
end;

procedure TConstraintSpace.SetIsInitialBlockSizeIndefinite(Value: Boolean);
begin
  if FIsInParallelFlow then
    IsInitialBlockSizeIndefinite := Value;
end;

procedure TConstraintSpace.SetInlineAutoBehavior(Value: TAutoSizeBehavior);
begin
  if FIsInParallelFlow then
    InlineAutoBehavior := Value
  else
    BlockAutoBehavior := Value;
end;

procedure TConstraintSpace.SetBlockAutoBehavior(Value: TAutoSizeBehavior);
begin
  if FIsInParallelFlow then
    BlockAutoBehavior := Value
  else
    InlineAutoBehavior := Value;
end;

{ the sides are where the container's blocks begin and end }
procedure TConstraintSpace.SetIgnoreMarginsForStretch(ContainerMode: TWritingMode; OverIsStart, UnderIsEnd: Boolean);

  procedure Ignore(Side: TPhysicalDirection);
  begin
    if Side = FMode.InlineStart then
      IgnoreMarginsForStretch.InlineStart := True
    else if Side = FMode.InlineEnd then
      IgnoreMarginsForStretch.InlineEnd := True
    else if Side = FMode.BlockStart then
      IgnoreMarginsForStretch.BlockStart := True
    else
      IgnoreMarginsForStretch.BlockEnd := True;
  end;

var
  Container: TWritingDirectionMode;
begin
  Container := TWritingDirectionMode.Create(ContainerMode, FMode.Direction);
  if OverIsStart then
    Ignore(Container.BlockStart);
  if UnderIsEnd then
    Ignore(Container.BlockEnd);
end;

procedure TConstraintSpace.SetMarginStrut(const Value: TMarginStrut);
begin
  if not IsNewFormattingContext then
    MarginStrut := Value;
end;

procedure TConstraintSpace.SetBfcOffset(const Value: TBfcOffset);
begin
  if not IsNewFormattingContext then
    BfcOffset := Value;
end;

procedure TConstraintSpace.SetClearanceOffset(const Value: TLayoutUnit);
begin
  if not IsNewFormattingContext then
    ClearanceOffset := Value;
end;

procedure TConstraintSpace.SetExclusionSpace(const Value: TExclusionSpace);
begin
  if not IsNewFormattingContext then
    ExclusionSpace := Value;
end;

procedure TConstraintSpace.SetAdjoiningObjectTypes(Value: TAdjoiningObjectTypes);
begin
  if not IsNewFormattingContext then
    AdjoiningObjectTypes := Value;
end;

procedure TConstraintSpace.SetTableCellBorders(const Borders: TBoxStrut; const CellMode,
  TableMode: TWritingDirectionMode);
begin
  TableCellBorders := ToLogicalStrut(Borders.ToPhysical(TableMode), CellMode);
end;

procedure TConstraintSpace.SetTableCellAlignmentBaseline(const Value: TOptionalUnit);
begin
  if FIsInParallelFlow then
    TableCellAlignmentBaseline := Value;
end;

function TConstraintSpace.HasClearanceOffset: Boolean;
begin
  Result := ClearanceOffset <> TLayoutUnit.Min;
end;

{ where to put floats as long as the place is not sure }
function TConstraintSpace.ExpectedBfcBlockOffset: TLayoutUnit;
begin
  if ForcedBfcBlockOffset.HasValue then
    Result := ForcedBfcBlockOffset.Value
  else
    Result := BfcOffset.BlockOffset;
end;

{ both are of the width, in general }
function TConstraintSpace.MarginPaddingPercentageSize: TLogicalSize;
var
  Size: TLayoutUnit;
begin
  if DecorationPercentageType = TDecorationPercentageResolutionType.kContainingBlockSize then
    Exit(PercentageSize);
  Size := LayoutUnit(0);
  { the width of the container, whichever way this box is turned }
  if FIsInParallelFlow then
    Size := PercentageSize.InlineSize
  else if PercentageSize.BlockSize <> kIndefiniteSize then
    Size := PercentageSize.BlockSize;
  Result := TLogicalSize.Create(Size, Size);
end;

function TConstraintSpace.ReplacedChildPercentageResolutionBlockSize: TLayoutUnit;
begin
  Result := ReplacedChildPercentageBlockSize;
  { most of the time it is the same as for all others }
  if Result = kIndefiniteSize then
    Result := PercentageSize.BlockSize;
end;

function TConstraintSpace.ReplacedChildPercentageSize: TLogicalSize;
begin
  Result := TLogicalSize.Create(PercentageSize.InlineSize, ReplacedChildPercentageResolutionBlockSize);
end;

function TConstraintSpace.IsInlineAutoBehaviorStretch: Boolean;
begin
  Result := InlineAutoBehavior <> TAutoSizeBehavior.kFitContent;
end;

function TConstraintSpace.IsBlockAutoBehaviorStretch: Boolean;
begin
  Result := BlockAutoBehavior <> TAutoSizeBehavior.kFitContent;
end;

function IsSameData(A, B: TConstraintSpaceData): Boolean;
begin
  Result := (A = B) or ((A <> nil) and (B <> nil) and A.IsSame(B));
end;

function TConstraintSpace.IsSame(Other: TConstraintSpace): Boolean;

  function SameSides(const A, B: TLogicalBoxSides): Boolean;
  begin
    Result := (A.InlineStart = B.InlineStart) and (A.InlineEnd = B.InlineEnd) and (A.BlockStart = B.BlockStart) and
      (A.BlockEnd = B.BlockEnd);
  end;

begin
  { the cheap comparisons come first }
  Result := (AvailableSize = Other.AvailableSize) and (PercentageSize = Other.PercentageSize) and
    (FMode = Other.FMode) and (FIsInParallelFlow = Other.FIsInParallelFlow) and
    (UsesOrthogonalFallbackInlineSize = Other.UsesOrthogonalFallbackInlineSize) and
    (ReplacedChildPercentageBlockSize = Other.ReplacedChildPercentageBlockSize) and
    (DecorationPercentageType = Other.DecorationPercentageType) and
    (IsFixedInlineSize = Other.IsFixedInlineSize) and (IsFixedBlockSize = Other.IsFixedBlockSize) and
    (IsInitialBlockSizeIndefinite = Other.IsInitialBlockSizeIndefinite) and
    (InlineAutoBehavior = Other.InlineAutoBehavior) and (BlockAutoBehavior = Other.BlockAutoBehavior) and
    (MinBlockSizeShouldEncompassIntrinsicSize = Other.MinBlockSizeShouldEncompassIntrinsicSize) and
    SameSides(IgnoreMarginsForStretch, Other.IgnoreMarginsForStretch) and
    (IsNewFormattingContext = Other.IsNewFormattingContext) and (IsAnonymous = Other.IsAnonymous) and
    (IsPaintedAtomically = Other.IsPaintedAtomically) and (IsHiddenForPaint = Other.IsHiddenForPaint) and
    (UseFirstLineStyle = Other.UseFirstLineStyle) and (BaselineAlgorithmType = Other.BaselineAlgorithmType) and
    (BfcOffset = Other.BfcOffset) and IsSameUnit(ForcedBfcBlockOffset, Other.ForcedBfcBlockOffset) and
    (MarginStrut = Other.MarginStrut) and (AdjoiningObjectTypes = Other.AdjoiningObjectTypes) and
    (AncestorHasClearancePastAdjoiningFloats = Other.AncestorHasClearancePastAdjoiningFloats) and
    (IsPushedByFloats = Other.IsPushedByFloats) and (ClearanceOffset = Other.ClearanceOffset) and
    (BlockStartAnnotationSpace = Other.BlockStartAnnotationSpace) and (ClampsLines = Other.ClampsLines) and
    (LinesUntilClamp = Other.LinesUntilClamp);
  { then those for tables, grids and formulas }
  Result := Result and (IsTableCell = Other.IsTableCell) and (IsTableCellChild = Other.IsTableCellChild) and
    (IsTableCellWithCollapsedBorders = Other.IsTableCellWithCollapsedBorders) and
    (IsRestrictedBlockSizeTableCell = Other.IsRestrictedBlockSizeTableCell) and
    (IsRestrictedBlockSizeTableCellChild = Other.IsRestrictedBlockSizeTableCellChild) and
    (HideTableCellIfEmpty = Other.HideTableCellIfEmpty) and (TableCellBorders = Other.TableCellBorders) and
    IsSameUnit(TableCellAlignmentBaseline, Other.TableCellAlignmentBaseline) and
    (TableCellColumnIndex = Other.TableCellColumnIndex) and (TableData = Other.TableData) and
    (TableIndex = Other.TableIndex) and IsSameData(GridSubtree, Other.GridSubtree) and
    (TargetStretchInlineSize = Other.TargetStretchInlineSize) and
    (HasTargetStretchBlockSizes = Other.HasTargetStretchBlockSizes) and
    (TargetStretchBlockSizes.Ascent = Other.TargetStretchBlockSizes.Ascent) and
    (TargetStretchBlockSizes.Descent = Other.TargetStretchBlockSizes.Descent);
  { floats at last, as they take longest to compare }
  Result := Result and (ExclusionSpace = Other.ExclusionSpace);
end;

end.
