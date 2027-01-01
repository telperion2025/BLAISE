{ blink.table_layout_algorithm - lays out tables, their sections and their rows. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_layout_algorithm.*, table_section_layout_algorithm.* and
  table_row_layout_algorithm.*. Copyright 2020 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A table is never split among columns or pages, so no header or footer is repeated.
  - Nothing for tables of MathML. }
unit blink.table_layout_algorithm;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.heap, blink.optional, blink.layout_unit, blink.writing_mode, blink.layout_geometry, blink.layout_object,
  blink.constraint_space, blink.layout_result, blink.length_utils, blink.block_node, blink.table_types,
  blink.table_borders;

type
  TTableLayoutAlgorithm = class(TLayoutAlgorithm)
  private type
    { a caption that is laid out }
    TCaption = record
      Box: TLayoutBox;
      Result: TLayoutResult;
      Margins: TBoxStrut;
    end;
  private
    { its captions, columns and sections }
    FChildren: TTableChildren;
    FBorders: TTableBorders;
    { how wide each column wants to be, and where it is at last }
    FColumns: TTableColumns;
    FLocations: TTableColumnLocations;
    { all sections, rows and cells, one after the other }
    FSections: TArray<TTableSection>;
    FRows: TArray<TTableRow>;
    FCells: TArray<TCellBlockConstraint>;
    FCaptions: TArray<TCaption>;
    FCaptionsBlockSize: TLayoutUnit;
    { without what is around columns }
    FAssignable: TLayoutUnit;
    { that of the grid, with borders }
    FMinimalGridBlockSize: TLayoutUnit;
    { they are as wide as the table }
    procedure LayoutCaptions;
    { the height of each row }
    procedure ComputeRows(const GridInlineSize, BorderSpacing: TLayoutUnit);
    { what sections and rows need to know }
    function CreateSpaceData(const BorderSpacing: TLogicalSize): TTableSpaceData;
    { puts all in its place }
    function GenerateFragment(const BorderSpacing: TLogicalSize): TLayoutResult;
    { for those who draw the table }
    function CreateFragmentData(const GridRect: TLogicalRect): TTableFragmentData;
  public
    procedure Trace(Visitor: TVisitor); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
    { only for tables that are measured }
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
  { with height: auto nothing is known before its layout }
  Result := kIndefiniteSize;
end;

{ --- how wide it is --- }

{ a table is never narrower than its captions }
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
    { the widest of them, with margins }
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
    { columns that are not really there have no gap }
    if not Columns[I].IsMergeable then
      Inc(Count);
  if Count = 0 then
    Count := 1;
  { one gap more than there are columns }
  Result := BorderPadding + BorderSpacing * (Count + 1);
end;

{ the width that columns share }
function ComputeAssignable(Table: TLayoutBox; Space: TConstraintSpace; const Columns: TTableColumns;
  const CaptionMin, Undistributable: TLayoutUnit; const BorderPadding: TBoxStrut): TLayoutUnit;
var
  IsFixedLayout: Boolean;
begin
  { a flex box or a grid has said how wide the table is }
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
  { it has a width from somewhere }
  if Space.IsFixedInlineSize or Space.IsInlineAutoBehaviorStretch or not Table.Style.LogicalWidth.IsAuto or
    not Table.Style.LogicalMinWidth.IsAuto then
    Result := Assignable + Undistributable
  { only the caption gives it one }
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
      { a column without cells, or with visibility: collapse }
      (ShrinksCollapsed and Columns[I].IsCollapsed);
    Locations[I].Size := LayoutUnit(0);
    if not Locations[I].IsCollapsed then
    begin
      { the gap belongs to columns that are seen }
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
  { to the end of the last column }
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
  { the same steps as in Layout, but only for the width }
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
  { a collapsed column makes the table narrower, but not than its caption }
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
  { the caption counts only with its smallest width }
  CaptionMin := ComputeCaptionConstraint(Box, Space, Children).MinSize;
  Sizes := ComputeGridInlineMinMax(Box, Columns, ComputeUndistributableSpace(Columns, BorderPadding.InlineSum,
    Style.TableBorderSpacing.InlineSize), IsFixedLayout, False);
  Sizes.MinSize := MaxUnit(Sizes.MinSize, CaptionMin);
  Sizes.MaxSize := MaxUnit(Sizes.MaxSize, CaptionMin);
  { with table-layout: fixed a percentage takes all that there is }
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
    { margins are of the table and not of what is around it }
    Caption.Margins := ComputeMarginsFor(Caption.Box.Style, Builder.Size.InlineSize, Space.Mode);
    CaptionSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Caption.Box.Style.GetWritingDirection, True);
    SetOrthogonalFallbackInlineSizeIfNeeded(Style, Caption.Box, CaptionSpace);
    CaptionSpace.SetAvailableSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    CaptionSpace.SetPercentageSize(TLogicalSize.Create(Builder.Size.InlineSize, kIndefiniteSize));
    { it fills the width of the table }
    CaptionSpace.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
    Caption.Result := LayoutBlockNode(Caption.Box, CaptionSpace);
    Size := Caption.Result.Fragment.LogicalSize(Space.Mode);
    { a narrow one can be put in the middle }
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
  { border-spacing }
  BorderSpacing := Style.TableBorderSpacing;
  FChildren := TTableChildren.Of_(Box);
  { what does not depend on the width of the table comes first }
  FBorders := TableBordersOf(Box);
  FColumns := ColumnConstraintsOf(Box, FChildren);
  CaptionMin := ComputeCaptionConstraint(Box, Space, FChildren).MinSize;
  Undistributable := ComputeUndistributableSpace(FColumns, BorderPadding.InlineSum, BorderSpacing.InlineSize);
  { now how wide it is, and with that each column }
  FAssignable := ComputeAssignable(Box, Space, FColumns, CaptionMin, Undistributable, BorderPadding);
  Sizes := DistributeTableInlineSizeToColumns(FAssignable, Style.IsFixedTableLayout, FColumns);
  { rows are as high as they would be with the columns that are collapsed }
  ComputeLocations(FColumns, Sizes, BorderSpacing.InlineSize, False, FLocations);
  if FLocations = nil then
    GridInlineSize := ComputeEmptyTableInlineSize(Box, Space, FAssignable, Undistributable, CaptionMin, BorderPadding,
      FBorders.IsCollapsed)
  else
    GridInlineSize := SizeFromLocations(FLocations, BorderPadding, BorderSpacing.InlineSize);

  { captions need the width, and rows need the height that captions leave }
  LayoutCaptions;
  ComputeRows(GridInlineSize - BorderPadding.InlineSum, BorderSpacing.BlockSize);
  ComputeLocations(FColumns, Sizes, BorderSpacing.InlineSize, True, FLocations);
  { without columns there are no gaps }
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
  { as high as cells want to be }
  for I := 0 to High(FChildren.Sections) do
  begin
    ComputeSectionMinimumRowBlockSizes(FChildren.Sections[I], GridInlineSize, not Style.LogicalHeight.IsAuto,
      FLocations, FBorders, BorderSpacing, I, FChildren.IsTBody[I], FSections, FRows, FCells);
    TotalMin := TotalMin + FSections[I].BlockSize;
  end;

  { nothing says how high the table is }
  if Space.IsInitialBlockSizeIndefinite and not Space.IsFixedBlockSize then
    TableBlockSize := kIndefiniteSize
  else
  begin
    Intrinsic := kIndefiniteSize;
    { min-height can be known even if height is not }
    if not Style.LogicalMinHeight.HasAuto and (ResolveMainBlockLength(Space, Style, BorderPadding, UnknownBlockSize,
      Style.LogicalMinHeight, TAutoLength.kAuto, kIndefiniteSize) <> kIndefiniteSize) then
      Intrinsic := BorderPadding.BlockSum;
    Available := kIndefiniteSize;
    if Space.AvailableSize.BlockSize <> kIndefiniteSize then
      { a height that the table shall fill includes its captions }
      Available := (Space.AvailableSize.BlockSize - FCaptionsBlockSize).ClampNegativeToZero;
    TableBlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, Intrinsic, GridInlineSize, Available);
  end;
  { in quirks mode a table without anything in it has no height }
  if (TableBlockSize <> kIndefiniteSize) and not (Box.View.Document.InQuirksMode and (FChildren.Sections = nil)) then
  begin
    FMinimalGridBlockSize := TableBlockSize;
    TableBlockSize := (TableBlockSize - BorderPadding.BlockSum).ClampNegativeToZero;
    { there is more room than rows need }
    if TableBlockSize > TotalMin then
      DistributeTableBlockSizeToSections(BorderSpacing, TableBlockSize, FSections, FRows);
  end;

  { rows with visibility: collapse had to be measured, but now they go }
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
  { all that is found out so far, in one object }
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
  { each cell with the height of its rows }
  for RowIndex := 0 to High(FRows) do
    for I := FRows[RowIndex].StartCellIndex to FRows[RowIndex].StartCellIndex + FRows[RowIndex].CellCount - 1 do
    begin
      ComputeCellBlockSize(FCells[I], FRows, RowIndex, BorderSpacing.BlockSize, Result.IsTableBlockSizeSpecified,
        BlockSize, Cell.IsInitialBlockSizeIndefinite);
      Cell.Borders := FCells[I].Borders;
      { only cells with several rows have a height that is not that of the row }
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

  { where a column is, from the first one on }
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
    { a group is put before its columns, but its width is known only after them }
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
  { there are no shared borders }
  if FBorders.Edges = nil then
    Exit;
  Result.CollapsedBorders := FBorders;
  { where each line between columns is }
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

  { those above or below the table }
  procedure AddCaptions(Side: TCSSValueID);
  var
    I: SizeInt;
  begin
    for I := 0 to High(FCaptions) do
    begin
      { the other side }
      if FCaptions[I].Box.Style.CaptionSide <> Side then
        Continue;
      { one after the other, with margins }
      Offset := Offset + FCaptions[I].Margins.BlockStart;
      Builder.AddResult(FCaptions[I].Result, TLogicalOffset.Create(FCaptions[I].Margins.InlineStart, Offset),
        FCaptions[I].Margins);
      Offset := Offset + FCaptions[I].Result.Fragment.LogicalSize(Space.Mode).BlockSize +
        FCaptions[I].Margins.BlockEnd;
    end;
  end;

  { one section, below all others }
  procedure AddSection(Section: TLayoutBox; Index: LongInt);
  var
    SectionSpace: TConstraintSpace;
    SectionResult: TLayoutResult;
    Available: TLogicalSize;
    Baseline: TOptionalUnit;
  begin
    { kept, in case the section is empty }
    Before := Offset;
    Offset := Offset + BorderSpacing.BlockSize;
    SectionSpace := TConstraintSpace.Create(Space.Mode.WritingMode, SpaceData.Mode, True);
    { a section is as wide as all columns together }
    Available := TLogicalSize.Create((Builder.Size.InlineSize - BorderPadding.InlineSum -
      BorderSpacing.InlineSize * 2).ClampNegativeToZero, kIndefiniteSize);
    SectionSpace.SetPercentageSize(Available);
    { without rows it has the height of its style }
    if FSections[Index].RowCount = 0 then
    begin
      SectionSpace.SetIsFixedBlockSize(True);
      Available.BlockSize := FSections[Index].BlockSize;
    end;
    SectionSpace.SetAvailableSize(Available);
    SectionSpace.SetIsFixedInlineSize(True);
    { it gets its rows from the table }
    SectionSpace.TableData := SpaceData;
    SectionSpace.TableIndex := Index;
    SectionResult := LayoutBlockNode(Section, SectionSpace);

    SpacingAfterLast := BorderSpacing.BlockSize;
    { there is nothing between those with no rows }
    if (SectionResult.Fragment.Children = nil) and (SectionResult.Fragment.OofDescendants = nil) then
      Offset := Before;
    { the baseline of a table is that of its first row }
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
  { captions, the grid, and captions again }
  AddCaptions(Kw.kTop);
  GridStart := Offset;
  Offset := Offset + BorderPadding.BlockStart;
  for I := 0 to High(FChildren.Sections) do
    AddSection(FChildren.Sections[I], I);
  GridSize := Offset + SpacingAfterLast + BorderPadding.BlockEnd - GridStart;
  { height or min-height may be more than what sections fill }
  Inflation := (FMinimalGridBlockSize - GridSize).ClampNegativeToZero;
  GridSize := GridSize + Inflation;
  Offset := GridStart + GridSize;
  AddCaptions(Kw.kBottom);

  { negative margins of captions }
  Offset := Offset.ClampNegativeToZero;
  Builder.IntrinsicBlockSize := Offset - Inflation;
  { the height is given from outside }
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
  { all is known already, and only needs places }
  Data := Space.TableData as TTableSpaceData;
  FragmentData := TSectionFragmentData.Create;
  FragmentData.StartRowIndex := Data.Sections[Space.TableIndex].StartRow;
  { the first row begins at the top }
  Insert(LayoutUnit(0), FragmentData.RowOffsets, 0);
  Index := FragmentData.StartRowIndex;
  Offset := LayoutUnit(0);
  IsFirst := True;
  Row := Box.FirstChild;
  while Row <> nil do
  begin
    { a row that is collapsed has no gap either }
    if not Data.Rows[Index].IsCollapsed then
    begin
      if not IsFirst then
        Offset := Offset + Data.BorderSpacing.BlockSize;
      IsFirst := False;
    end;
    { rows know their height themselves }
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
    { the lines between rows }
    Insert(Offset, FragmentData.RowOffsets, Length(FragmentData.RowOffsets));
    Inc(Index);
    Row := Row.NextSibling;
  end;
  Builder.IntrinsicBlockSize := Offset;
  { only for a section without rows }
  if Space.IsFixedBlockSize then
    Builder.Size.BlockSize := Space.AvailableSize.BlockSize
  else
    Builder.Size.BlockSize := Offset;
  Builder.IsTablePart := True;
  { needed only to draw shared borders }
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
      { it reaches into rows below }
      if HasRowspan then
        BlockSize := CellData.RowspanBlockSize
      else
        BlockSize := Row.BlockSize;
      CellResult := LayoutBlockNode(TLayoutBox(Cell), CreateCellSpace(Data.Mode, TLayoutBox(Cell), CellData.Borders,
        Data.ColumnLocations, BlockSize, Builder.Size.InlineSize, Baseline, CellData.StartColumn,
        CellData.IsInitialBlockSizeIndefinite, Data.IsTableBlockSizeSpecified, Data.HasCollapsedBorders));
      if Adds then
        { the gap before the first column belongs to the table }
        Builder.AddResult(CellResult, TLogicalOffset.Create(Data.ColumnLocations[CellData.StartColumn].Offset -
          Data.BorderSpacing.InlineSize, LayoutUnit(0)));
      { each may change the baseline }
      Baselines.ProcessCell(CellResult.Box, Data.Mode, HasRowspan,
        CellData.HasDescendantThatDependsOnPercentageBlockSize);
      Inc(Index);
      Cell := Cell.NextSibling;
    end;
  end;

begin
  Data := Space.TableData as TTableSpaceData;
  Row := Data.Rows[Space.TableIndex];
  { usually known from measuring }
  Baseline := Row.Baseline;
  if not Baseline.HasValue then
  begin
    { cells have to know their heights first }
    PlaceCells(False);
    Baseline := Baselines.ComputeBaseline(Row.BlockSize);
  end;
  PlaceCells(True);
  { its height is known from the start }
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
