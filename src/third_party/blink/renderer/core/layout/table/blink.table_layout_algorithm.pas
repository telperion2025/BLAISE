{ blink.table_layout_algorithm - lays out tables, their sections and their rows. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_layout_algorithm.*, table_section_layout_algorithm.* and
  table_row_layout_algorithm.*. Copyright 2020 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.

  What is different here:
  - A table is never split among columns or pages, so no header or footer is repeated.
  - Nothing for tables of MathML. }
unit blink.table_layout_algorithm;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.heap, blink.optional, blink.layout_unit, blink.writing_mode, blink.layout_geometry, blink.layout_object,
  blink.constraint_space, blink.layout_result, blink.length_utils, blink.block_node, blink.table_types,
  blink.table_borders;

type
  TTableLayoutAlgorithm = class(TLayoutAlgorithm)
  private type
    TCaption = record
      Box: TLayoutBox;
      Result: TLayoutResult;
      Margins: TBoxStrut;
    end;
  private
    FChildren: TTableChildren;
    FBorders: TTableBorders;
    FColumns: TTableColumns;
    FLocations: TTableColumnLocations;
    FSections: TArray<TTableSection>;
    FRows: TArray<TTableRow>;
    FCells: TArray<TCellBlockConstraint>;
    FCaptions: TArray<TCaption>;
    FCaptionsBlockSize: TLayoutUnit;
    { without what is around columns }
    FAssignable: TLayoutUnit;
    { that of the grid, with borders }
    FMinimalGridBlockSize: TLayoutUnit;
    procedure LayoutCaptions;
    procedure ComputeRows(const GridInlineSize, BorderSpacing: TLayoutUnit);
    function CreateSpaceData(const BorderSpacing: TLogicalSize): TTableSpaceData;
    function GenerateFragment(const BorderSpacing: TLogicalSize): TLayoutResult;
    function CreateFragmentData(const GridRect: TLogicalRect): TTableFragmentData;
  public
    procedure Trace(Visitor: TVisitor); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
    function ComputeCaptionBlockSize: TLayoutUnit;
  end;

  TTableSectionLayoutAlgorithm = class(TLayoutAlgorithm)
  public
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

  TTableRowLayoutAlgorithm = class(TLayoutAlgorithm)
  public
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

function InlineSizeOfTable(Table: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut): TLayoutUnit;
{ with their margins }
function CaptionBlockSizeOfTable(Table: TLayoutBox; Space: TConstraintSpace): TLayoutUnit;

implementation

uses
  blink.css_value_keywords, blink.computed_style, blink.length, blink.layout_style, blink.table_layout_utils;

type
  Kw = TCSSValueID;

function UnknownBlockSize(SizeType: TSizeType): TLayoutUnit;
begin
  Result := kIndefiniteSize;
end;

{ --- how wide it is --- }

function ComputeCaptionConstraint(Table: TLayoutBox; Space: TConstraintSpace; const Children: TTableChildren):
  TMinMaxSizes;
var
  I: SizeInt;
  Caption: TLayoutBox;
  CaptionSpace: TConstraintSpace;
begin
  Result := Default(TMinMaxSizes);
  for I := 0 to High(Children.Captions) do
  begin
    Caption := Children.Captions[I];
    CaptionSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Caption.Style.GetWritingDirection, True);
    SetOrthogonalFallbackInlineSizeIfNeeded(Table.Style, Caption, CaptionSpace);
    CaptionSpace.SetAvailableSize(kIndefiniteLogicalSize);
    CaptionSpace.SetPercentageSize(kIndefiniteLogicalSize);
    Result.Encompass(ComputeMinAndMaxContentContribution(Table.Style, Caption, CaptionSpace,
      Default(TMinMaxSizesFloatInput)).Sizes + ComputeMarginsFor(CaptionSpace, Caption.Style, Space.Mode).InlineSum);
  end;
end;

{ paddings and borders of the table, and what is between columns }
function ComputeUndistributableSpace(const Columns: TTableColumns; const BorderPadding, BorderSpacing: TLayoutUnit):
  TLayoutUnit;
var
  I: SizeInt;
  Count: LongInt;
begin
  Count := 0;
  for I := 0 to High(Columns) do
    if not Columns[I].IsMergeable then
      Inc(Count);
  if Count = 0 then
    Count := 1;
  Result := BorderPadding + BorderSpacing * (Count + 1);
end;

function ComputeAssignable(Table: TLayoutBox; Space: TConstraintSpace; const Columns: TTableColumns;
  const CaptionMin, Undistributable: TLayoutUnit; const BorderPadding: TBoxStrut): TLayoutUnit;
var
  IsFixedLayout: Boolean;
begin
  if Space.IsFixedInlineSize then
    Exit((Space.AvailableSize.InlineSize - Undistributable).ClampNegativeToZero);
  IsFixedLayout := Table.Style.IsFixedTableLayout;
  Result := MaxUnit(ComputeUsedInlineSizeForTableFragment(Space, Table, BorderPadding,
    ComputeGridInlineMinMax(Table, Columns, Undistributable, IsFixedLayout, True)), CaptionMin) - Undistributable;
end;

{ of a table without columns }
function ComputeEmptyTableInlineSize(Table: TLayoutBox; Space: TConstraintSpace; const Assignable, Undistributable,
  CaptionMin: TLayoutUnit; const BorderPadding: TBoxStrut; IsCollapsed: Boolean): TLayoutUnit;
begin
  if Space.IsFixedInlineSize or Space.IsInlineAutoBehaviorStretch or not Table.Style.LogicalWidth.IsAuto or
    not Table.Style.LogicalMinWidth.IsAuto then
    Result := Assignable + Undistributable
  else if not CaptionMin.IsZero then
    Result := MaxUnit(CaptionMin, BorderPadding.InlineSum)
  else if IsCollapsed then
    Result := LayoutUnit(0)
  else
    Result := Assignable + BorderPadding.InlineSum;
end;

{ ShrinksCollapsed: those with visibility: collapse take no room. False: there are some }
function ComputeLocations(const Columns: TTableColumns; const Sizes: TArray<TLayoutUnit>;
  const BorderSpacing: TLayoutUnit; ShrinksCollapsed: Boolean; out Locations: TTableColumnLocations): Boolean;
var
  I: SizeInt;
  Offset: TLayoutUnit;
  IsFirst: Boolean;
begin
  Result := True;
  Locations := nil;
  SetLength(Locations, Length(Columns));
  Offset := BorderSpacing;
  IsFirst := True;
  for I := 0 to High(Columns) do
  begin
    Result := Result and not Columns[I].IsCollapsed;
    Locations[I].IsCollapsed := (Columns[I].IsMergeable and Sizes[I].IsZero) or
      (ShrinksCollapsed and Columns[I].IsCollapsed);
    Locations[I].Size := LayoutUnit(0);
    if not Locations[I].IsCollapsed then
    begin
      if not IsFirst then
        Offset := Offset + BorderSpacing;
      IsFirst := False;
      Locations[I].Size := Sizes[I];
    end;
    Locations[I].Offset := Offset;
    Offset := Offset + Locations[I].Size;
  end;
end;

function SizeFromLocations(const Locations: TTableColumnLocations; const BorderPadding: TBoxStrut;
  const BorderSpacing: TLayoutUnit): TLayoutUnit;
begin
  Result := Locations[High(Locations)].Offset + Locations[High(Locations)].Size + BorderPadding.InlineSum +
    BorderSpacing;
end;

function InlineSizeOfTable(Table: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut): TLayoutUnit;
var
  Children: TTableChildren;
  Columns: TTableColumns;
  Locations: TTableColumnLocations;
  CaptionMin, Undistributable, Assignable, BorderSpacing: TLayoutUnit;
begin
  Children := TTableChildren.Of_(Table);
  Columns := ColumnConstraintsOf(Table, Children);
  CaptionMin := ComputeCaptionConstraint(Table, Space, Children).MinSize;
  BorderSpacing := Table.Style.TableBorderSpacing.InlineSize;
  Undistributable := ComputeUndistributableSpace(Columns, BorderPadding.InlineSum, BorderSpacing);
  Assignable := ComputeAssignable(Table, Space, Columns, CaptionMin, Undistributable, BorderPadding);
  if Columns = nil then
    Exit(ComputeEmptyTableInlineSize(Table, Space, Assignable, Undistributable, CaptionMin, BorderPadding,
      TableBordersOf(Table).IsCollapsed));
  ComputeLocations(Columns, DistributeTableInlineSizeToColumns(Assignable, Table.Style.IsFixedTableLayout, Columns),
    BorderSpacing, True, Locations);
  Result := MaxUnit(SizeFromLocations(Locations, BorderPadding, BorderSpacing), CaptionMin);
end;

function CaptionBlockSizeOfTable(Table: TLayoutBox; Space: TConstraintSpace): TLayoutUnit;
begin
  Result := TTableLayoutAlgorithm.Create(Table, Space,
    CalculateInitialFragmentGeometry(Space, Table)).ComputeCaptionBlockSize;
end;

{ --- TTableLayoutAlgorithm --- }

procedure TTableLayoutAlgorithm.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited;
  Visitor.Trace(FBorders);
  for I := 0 to High(FCaptions) do
    Visitor.Trace(FCaptions[I].Result);
end;

function TTableLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Children: TTableChildren;
  Columns: TTableColumns;
  CaptionMin: TLayoutUnit;
  Sizes: TMinMaxSizes;
  IsFixedLayout: Boolean;
begin
  IsFixedLayout := Style.IsFixedTableLayout;
  Children := TTableChildren.Of_(Box);
  Columns := ColumnConstraintsOf(Box, Children);
  CaptionMin := ComputeCaptionConstraint(Box, Space, Children).MinSize;
  Sizes := ComputeGridInlineMinMax(Box, Columns, ComputeUndistributableSpace(Columns, BorderPadding.InlineSum,
    Style.TableBorderSpacing.InlineSize), IsFixedLayout, False);
  Sizes.MinSize := MaxUnit(Sizes.MinSize, CaptionMin);
  Sizes.MaxSize := MaxUnit(Sizes.MaxSize, CaptionMin);
  if IsFixedLayout and Style.LogicalWidth.HasPercent then
    Sizes.MaxSize := kTableMaxInlineSize;
  Result := TMinMaxSizesResult.Create(Sizes);
end;

procedure TTableLayoutAlgorithm.LayoutCaptions;
var
  I: SizeInt;
  Caption: TCaption;
  CaptionSpace: TConstraintSpace;
  Size: TLogicalSize;
begin
  FCaptionsBlockSize := LayoutUnit(0);
  for I := 0 to High(FChildren.Captions) do
  begin
    Caption.Box := FChildren.Captions[I];
    Caption.Margins := ComputeMarginsFor(Caption.Box.Style, Builder.Size.InlineSize, Space.Mode);
    CaptionSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Caption.Box.Style.GetWritingDirection, True);
    SetOrthogonalFallbackInlineSizeIfNeeded(Style, Caption.Box, CaptionSpace);
    CaptionSpace.SetAvailableSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    CaptionSpace.SetPercentageSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    CaptionSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
    Caption.Result := LayoutBlockNode(Caption.Box, CaptionSpace);
    Size := Caption.Result.Fragment.LogicalSize(Space.Mode);
    ResolveInlineAutoMargins(Caption.Box.Style, Style, Builder.Size.InlineSize, Size.InlineSize, Caption.Margins);
    FCaptionsBlockSize := FCaptionsBlockSize + Size.BlockSize + Caption.Margins.BlockSum;
    Insert(Caption, FCaptions, Length(FCaptions));
  end;
end;

function TTableLayoutAlgorithm.ComputeCaptionBlockSize: TLayoutUnit;
begin
  FChildren := TTableChildren.Of_(Box);
  LayoutCaptions;
  Result := FCaptionsBlockSize;
end;

function TTableLayoutAlgorithm.Layout: TLayoutResult;
var
  BorderSpacing: TLogicalSize;
  CaptionMin, Undistributable, GridInlineSize: TLayoutUnit;
  Sizes: TArray<TLayoutUnit>;
begin
  BorderSpacing := Style.TableBorderSpacing;
  FChildren := TTableChildren.Of_(Box);
  FBorders := TableBordersOf(Box);
  FColumns := ColumnConstraintsOf(Box, FChildren);
  CaptionMin := ComputeCaptionConstraint(Box, Space, FChildren).MinSize;
  Undistributable := ComputeUndistributableSpace(FColumns, BorderPadding.InlineSum, BorderSpacing.InlineSize);
  FAssignable := ComputeAssignable(Box, Space, FColumns, CaptionMin, Undistributable, BorderPadding);
  Sizes := DistributeTableInlineSizeToColumns(FAssignable, Style.IsFixedTableLayout, FColumns);
  { rows are as high as they would be with the columns that are collapsed }
  ComputeLocations(FColumns, Sizes, BorderSpacing.InlineSize, False, FLocations);
  if FLocations = nil then
    GridInlineSize := ComputeEmptyTableInlineSize(Box, Space, FAssignable, Undistributable, CaptionMin, BorderPadding,
      FBorders.IsCollapsed)
  else
    GridInlineSize := SizeFromLocations(FLocations, BorderPadding, BorderSpacing.InlineSize);

  LayoutCaptions;
  ComputeRows(GridInlineSize - BorderPadding.InlineSum, BorderSpacing.BlockSize);
  ComputeLocations(FColumns, Sizes, BorderSpacing.InlineSize, True, FLocations);
  if FLocations = nil then
    BorderSpacing := Default(TLogicalSize);
  Result := GenerateFragment(BorderSpacing);
end;

{ GridInlineSize: without borders and paddings }
procedure TTableLayoutAlgorithm.ComputeRows(const GridInlineSize, BorderSpacing: TLayoutUnit);
var
  I: SizeInt;
  TotalMin, TableBlockSize, Intrinsic, Available: TLayoutUnit;
begin
  TotalMin := LayoutUnit(0);
  FMinimalGridBlockSize := LayoutUnit(0);
  for I := 0 to High(FChildren.Sections) do
  begin
    ComputeSectionMinimumRowBlockSizes(FChildren.Sections[I], GridInlineSize, not Style.LogicalHeight.IsAuto,
      FLocations, FBorders, BorderSpacing, I, FChildren.IsTBody[I], FSections, FRows, FCells);
    TotalMin := TotalMin + FSections[I].BlockSize;
  end;

  if Space.IsInitialBlockSizeIndefinite and not Space.IsFixedBlockSize then
    TableBlockSize := kIndefiniteSize
  else
  begin
    Intrinsic := kIndefiniteSize;
    if not Style.LogicalMinHeight.HasAuto and (ResolveMainBlockLength(Space, Style, BorderPadding, UnknownBlockSize,
      Style.LogicalMinHeight, TAutoLength.kAuto, kIndefiniteSize) <> kIndefiniteSize) then
      Intrinsic := BorderPadding.BlockSum;
    Available := kIndefiniteSize;
    if Space.AvailableSize.BlockSize <> kIndefiniteSize then
      Available := (Space.AvailableSize.BlockSize - FCaptionsBlockSize).ClampNegativeToZero;
    TableBlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, Intrinsic, GridInlineSize, Available);
  end;
  { in quirks mode a table without anything in it has no height }
  if (TableBlockSize <> kIndefiniteSize) and not (Box.View.Document.InQuirksMode and (FChildren.Sections = nil)) then
  begin
    FMinimalGridBlockSize := TableBlockSize;
    TableBlockSize := (TableBlockSize - BorderPadding.BlockSum).ClampNegativeToZero;
    if TableBlockSize > TotalMin then
      DistributeTableBlockSizeToSections(BorderSpacing, TableBlockSize, FSections, FRows);
  end;

  for I := 0 to High(FRows) do
  begin
    if not FRows[I].IsCollapsed then
      Continue;
    if not FMinimalGridBlockSize.IsZero then
    begin
      FMinimalGridBlockSize := FMinimalGridBlockSize - FRows[I].BlockSize;
      if Length(FRows) > 1 then
        FMinimalGridBlockSize := FMinimalGridBlockSize - BorderSpacing;
    end;
    FRows[I].BlockSize := LayoutUnit(0);
  end;
end;

function TTableLayoutAlgorithm.CreateSpaceData(const BorderSpacing: TLogicalSize): TTableSpaceData;
var
  RowIndex, I: LongInt;
  BlockSize: TLayoutUnit;
  Cell: TTableCellData;
begin
  Result := TTableSpaceData.Create;
  Result.Mode := Style.GetWritingDirection;
  Result.BorderSpacing := BorderSpacing;
  Result.IsTableBlockSizeSpecified := not Style.LogicalHeight.HasAuto;
  Result.HasCollapsedBorders := FBorders.IsCollapsed;
  Result.ColumnLocations := FLocations;
  Result.Sections := FSections;
  Result.Rows := FRows;
  SetLength(Result.Cells, Length(FCells));
  for RowIndex := 0 to High(FRows) do
    for I := FRows[RowIndex].StartCellIndex to FRows[RowIndex].StartCellIndex + FRows[RowIndex].CellCount - 1 do
    begin
      ComputeCellBlockSize(FCells[I], FRows, RowIndex, BorderSpacing.BlockSize, Result.IsTableBlockSizeSpecified,
        BlockSize, Cell.IsInitialBlockSizeIndefinite);
      Cell.Borders := FCells[I].Borders;
      Cell.RowspanBlockSize := kIndefiniteSize;
      if FCells[I].EffectiveRowspan > 1 then
        Cell.RowspanBlockSize := BlockSize;
      Cell.StartColumn := FCells[I].ColumnIndex;
      Cell.HasDescendantThatDependsOnPercentageBlockSize := FCells[I].HasDescendantThatDependsOnPercentageBlockSize;
      Result.Cells[I] := Cell;
    end;
end;

function TTableLayoutAlgorithm.CreateFragmentData(const GridRect: TLogicalRect): TTableFragmentData;
var
  Geometries: TArray<TTableColumnGeometry>;
  I, GroupIndex: LongInt;

  function GeometryOf(Column: TLayoutTableColumn; Start, Span: LongInt): TTableColumnGeometry;
  begin
    Result.Column := Column;
    Result.StartColumn := Start;
    Result.Span := Span;
    Result.InlineOffset := FLocations[Start].Offset - FLocations[0].Offset;
    Result.InlineSize := FLocations[Start + Span - 1].Offset + FLocations[Start + Span - 1].Size -
      FLocations[Start].Offset;
  end;

  procedure Enter(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    GroupIndex := Length(Geometries);
  end;

  procedure Visit(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    Insert(GeometryOf(Column, Start, Span), Geometries, Length(Geometries));
  end;

  procedure Leave(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    if Span > 0 then
      Insert(GeometryOf(Column, Start, Span), Geometries, GroupIndex);
  end;

begin
  Result := TTableFragmentData.Create;
  Result.GridRect := GridRect;
  Geometries := nil;
  GroupIndex := 0;
  VisitTableColumns(FChildren.Columns, Length(FLocations), Enter, Visit, Leave);
  Result.ColumnGeometries := Geometries;
  if FBorders.Edges = nil then
    Exit;
  Result.CollapsedBorders := FBorders;
  SetLength(Result.ColumnOffsets, Length(FLocations) + 1);
  for I := 0 to High(FLocations) do
    Result.ColumnOffsets[I] := FLocations[I].Offset;
  if FLocations <> nil then
    Result.ColumnOffsets[Length(FLocations)] := FLocations[High(FLocations)].Offset + FLocations[High(FLocations)].Size;
end;

function TTableLayoutAlgorithm.GenerateFragment(const BorderSpacing: TLogicalSize): TLayoutResult;
var
  SpaceData: TTableSpaceData;
  Offset, GridStart, GridSize, SpacingAfterLast, Inflation, Before: TLayoutUnit;
  First, Last: TOptionalUnit;
  I: SizeInt;

  procedure AddCaptions(Side: TCSSValueID);
  var
    I: SizeInt;
  begin
    for I := 0 to High(FCaptions) do
    begin
      if FCaptions[I].Box.Style.CaptionSide <> Side then
        Continue;
      Offset := Offset + FCaptions[I].Margins.BlockStart;
      Builder.AddResult(FCaptions[I].Result, TLogicalOffset.Create(FCaptions[I].Margins.InlineStart, Offset),
        FCaptions[I].Margins);
      Offset := Offset + FCaptions[I].Result.Fragment.LogicalSize(Space.Mode).BlockSize +
        FCaptions[I].Margins.BlockEnd;
    end;
  end;

  procedure AddSection(Section: TLayoutBox; Index: LongInt);
  var
    SectionSpace: TConstraintSpace;
    SectionResult: TLayoutResult;
    Available: TLogicalSize;
    Baseline: TOptionalUnit;
  begin
    Before := Offset;
    Offset := Offset + BorderSpacing.BlockSize;
    SectionSpace := TConstraintSpace.Create(Space.Mode.WritingMode, SpaceData.Mode, True);
    Available := TLogicalSize.Create((Builder.Size.InlineSize - BorderPadding.InlineSum -
      BorderSpacing.InlineSize * 2).ClampNegativeToZero, kIndefiniteSize);
    SectionSpace.SetPercentageSize(Available);
    if FSections[Index].RowCount = 0 then
    begin
      SectionSpace.SetIsFixedBlockSize(True);
      Available.BlockSize := FSections[Index].BlockSize;
    end;
    SectionSpace.SetAvailableSize(Available);
    SectionSpace.SetIsFixedInlineSize(True);
    SectionSpace.TableData := SpaceData;
    SectionSpace.TableIndex := Index;
    SectionResult := LayoutBlockNode(Section, SectionSpace);

    SpacingAfterLast := BorderSpacing.BlockSize;
    { there is nothing between those with no rows }
    if (SectionResult.Fragment.Children = nil) and (SectionResult.Fragment.OofDescendants = nil) then
      Offset := Before;
    Baseline := SectionResult.Box.FirstBaselineFor(SpaceData.Mode);
    if not First.HasValue and Baseline.HasValue then
      First := Offset + Baseline.Value;
    Baseline := SectionResult.Box.LastBaselineFor(SpaceData.Mode);
    if Baseline.HasValue then
      Last := Offset + Baseline.Value;
    Builder.AddResult(SectionResult, TLogicalOffset.Create(BorderPadding.InlineStart + BorderSpacing.InlineSize,
      Offset));
    Offset := Offset + SectionResult.Fragment.LogicalSize(SpaceData.Mode).BlockSize;
  end;

begin
  SpaceData := CreateSpaceData(BorderSpacing);
  Offset := LayoutUnit(0);
  SpacingAfterLast := LayoutUnit(0);
  AddCaptions(Kw.kTop);
  GridStart := Offset;
  Offset := Offset + BorderPadding.BlockStart;
  for I := 0 to High(FChildren.Sections) do
    AddSection(FChildren.Sections[I], I);
  GridSize := Offset + SpacingAfterLast + BorderPadding.BlockEnd - GridStart;
  Inflation := (FMinimalGridBlockSize - GridSize).ClampNegativeToZero;
  GridSize := GridSize + Inflation;
  Offset := GridStart + GridSize;
  AddCaptions(Kw.kBottom);

  Offset := Offset.ClampNegativeToZero;
  Builder.IntrinsicBlockSize := Offset - Inflation;
  if Space.IsFixedBlockSize then
  begin
    Offset := Space.AvailableSize.BlockSize;
    if Space.MinBlockSizeShouldEncompassIntrinsicSize then
      Offset := MaxUnit(Offset, Builder.IntrinsicBlockSize);
  end;
  Builder.Size.BlockSize := Offset;
  Builder.FirstBaseline := First;
  Builder.LastBaseline := Last;
  Builder.IsTablePart := True;
  Builder.HasCollapsedBorders := FBorders.IsCollapsed;
  Builder.TableData := CreateFragmentData(TLogicalRect.Create(LayoutUnit(0), GridStart, Builder.Size.InlineSize,
    GridSize));
  Result := Builder.Finish;
end;

{ --- TTableSectionLayoutAlgorithm --- }

function TTableSectionLayoutAlgorithm.Layout: TLayoutResult;
var
  Data: TTableSpaceData;
  FragmentData: TSectionFragmentData;
  Row: TLayoutObject;
  RowSpace: TConstraintSpace;
  RowResult: TLayoutResult;
  Offset: TLayoutUnit;
  Index: LongInt;
  IsFirst: Boolean;
begin
  Data := Space.TableData as TTableSpaceData;
  FragmentData := TSectionFragmentData.Create;
  FragmentData.StartRowIndex := Data.Sections[Space.TableIndex].StartRow;
  Insert(LayoutUnit(0), FragmentData.RowOffsets, 0);
  Index := FragmentData.StartRowIndex;
  Offset := LayoutUnit(0);
  IsFirst := True;
  Row := Box.FirstChild;
  while Row <> nil do
  begin
    if not Data.Rows[Index].IsCollapsed then
    begin
      if not IsFirst then
        Offset := Offset + Data.BorderSpacing.BlockSize;
      IsFirst := False;
    end;
    RowSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Data.Mode, True);
    RowSpace.SetAvailableSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    RowSpace.SetPercentageSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    RowSpace.SetIsFixedInlineSize(True);
    RowSpace.TableData := Data;
    RowSpace.TableIndex := Index;
    RowResult := LayoutBlockNode(TLayoutBox(Row), RowSpace);
    if not Builder.FirstBaseline.HasValue then
      Builder.FirstBaseline := Offset + RowResult.Box.FirstBaseline.ValueOr(LayoutUnit(0));
    Builder.LastBaseline := Offset + RowResult.Box.LastBaseline.ValueOr(LayoutUnit(0));
    Builder.AddResult(RowResult, TLogicalOffset.Create(LayoutUnit(0), Offset));
    Offset := Offset + RowResult.Fragment.LogicalSize(Data.Mode).BlockSize;
    Insert(Offset, FragmentData.RowOffsets, Length(FragmentData.RowOffsets));
    Inc(Index);
    Row := Row.NextSibling;
  end;
  Builder.IntrinsicBlockSize := Offset;
  if Space.IsFixedBlockSize then
    Builder.Size.BlockSize := Space.AvailableSize.BlockSize
  else
    Builder.Size.BlockSize := Offset;
  Builder.IsTablePart := True;
  if Data.HasCollapsedBorders and (Length(FragmentData.RowOffsets) > 1) then
    Builder.TableData := FragmentData;
  Result := Builder.Finish;
end;

function TTableSectionLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput):
  TMinMaxSizesResult;
begin
  { nobody asks: the table does all of it }
  Result := Default(TMinMaxSizesResult);
end;

{ --- TTableRowLayoutAlgorithm --- }

function TTableRowLayoutAlgorithm.Layout: TLayoutResult;
var
  Data: TTableSpaceData;
  Row: TTableRow;
  Baselines: TRowBaselineTabulator;
  Baseline: TOptionalUnit;

  { Adds: not only to find out the baseline }
  procedure PlaceCells(Adds: Boolean);
  var
    Cell: TLayoutObject;
    CellData: TTableCellData;
    CellResult: TLayoutResult;
    BlockSize: TLayoutUnit;
    HasRowspan: Boolean;
    Index: LongInt;
  begin
    Baselines := Default(TRowBaselineTabulator);
    Index := Row.StartCellIndex;
    Cell := Box.FirstChild;
    while Cell <> nil do
    begin
      CellData := Data.Cells[Index];
      HasRowspan := CellData.RowspanBlockSize <> kIndefiniteSize;
      if HasRowspan then
        BlockSize := CellData.RowspanBlockSize
      else
        BlockSize := Row.BlockSize;
      CellResult := LayoutBlockNode(TLayoutBox(Cell), CreateCellSpace(Data.Mode, TLayoutBox(Cell), CellData.Borders,
        Data.ColumnLocations, BlockSize, Builder.Size.InlineSize, Baseline, CellData.StartColumn,
        CellData.IsInitialBlockSizeIndefinite, Data.IsTableBlockSizeSpecified, Data.HasCollapsedBorders));
      if Adds then
        Builder.AddResult(CellResult, TLogicalOffset.Create(Data.ColumnLocations[CellData.StartColumn].Offset -
          Data.BorderSpacing.InlineSize, LayoutUnit(0)));
      Baselines.ProcessCell(CellResult.Box, Data.Mode, HasRowspan,
        CellData.HasDescendantThatDependsOnPercentageBlockSize);
      Inc(Index);
      Cell := Cell.NextSibling;
    end;
  end;

begin
  Data := Space.TableData as TTableSpaceData;
  Row := Data.Rows[Space.TableIndex];
  Baseline := Row.Baseline;
  if not Baseline.HasValue then
  begin
    { cells have to know their heights first }
    PlaceCells(False);
    Baseline := Baselines.ComputeBaseline(Row.BlockSize);
  end;
  PlaceCells(True);
  Builder.Size.BlockSize := Row.BlockSize;
  Builder.IntrinsicBlockSize := LayoutUnit(0);
  Builder.IsHiddenForPaint := Row.IsCollapsed;
  Builder.IsTablePart := True;
  Builder.SetBaselines(Baselines.ComputeBaseline(Row.BlockSize));
  Result := Builder.Finish;
end;

function TTableRowLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
begin
  Result := Default(TMinMaxSizesResult);
end;

end.
