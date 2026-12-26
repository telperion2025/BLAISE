{ blink.table_types - the parts of a table, and what its columns, cells, rows and sections ask for. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_layout_algorithm_types.*, table_constraint_space_data.h,
  table_fragment_data.h, table_column_location.h, layout_table_column_visitor.h, table_child_iterator.* and the
  tabulator of table_layout_utils.*. Copyright 2020 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.

  What is different here:
  - The parts of a table are plain arrays, with the sections in the order in which they stand on the page. }
unit blink.table_types;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}{$excessprecision off}
{$scopedenums on}

interface

uses
  blink.heap, blink.optional, blink.layout_unit, blink.writing_mode, blink.computed_style, blink.layout_geometry,
  blink.layout_object, blink.constraint_space;

type
  TOptionalPercent = TOptional<Single>;

  { how wide one cell wants to be }
  TCellInlineConstraint = record
    MinInlineSize, MaxInlineSize: TLayoutUnit;
    { of the table, and what comes on top of it }
    Percent: TOptionalPercent;
    PercentBorderPadding: TLayoutUnit;
    { it has a width of its own }
    IsConstrained: Boolean;
    procedure Encompass(const Other: TCellInlineConstraint);
  end;
  TOptionalCellConstraint = TOptional<TCellInlineConstraint>;

  { one that is more than one column wide }
  TColspanCell = record
    Constraint: TCellInlineConstraint;
    StartColumn, Span: LongInt;
  end;

  TTableColumn = record
    MinInlineSize, MaxInlineSize: TOptionalUnit;
    Percent: TOptionalPercent;
    PercentBorderPadding: TLayoutUnit;
    IsConstrained, IsCollapsed, IsTableFixed: Boolean;
    { no cell begins in it: it is as if it were not there }
    IsMergeable: Boolean;
    procedure Encompass(const Cell: TOptionalCellConstraint);
    function ResolvePercentInlineSize(const TableSize: TLayoutUnit): TLayoutUnit;
    function IsFixed: Boolean;
  end;
  TTableColumns = TArray<TTableColumn>;

  { how high a cell wants to be }
  TCellBlockConstraint = record
    MinBlockSize: TLayoutUnit;
    Borders: TBoxStrut;
    ColumnIndex, EffectiveRowspan: LongInt;
    IsConstrained, HasDescendantThatDependsOnPercentageBlockSize: Boolean;
  end;

  TRowspanCell = record
    StartRow, EffectiveRowspan: LongInt;
    MinBlockSize: TLayoutUnit;
    { which one makes its rows higher first }
    function IsBefore(const Other: TRowspanCell): Boolean;
  end;

  TTableRow = record
    BlockSize: TLayoutUnit;
    StartCellIndex, CellCount: LongInt;
    Baseline: TOptionalUnit;
    Percent: TOptionalPercent;
    IsConstrained: Boolean;
    { a cell that is more than one row high begins in it }
    HasRowspanStart: Boolean;
    IsCollapsed: Boolean;
  end;

  TTableSection = record
    StartRow, RowCount: LongInt;
    BlockSize: TLayoutUnit;
    Percent: TOptionalPercent;
    IsConstrained, IsTBody, NeedsRedistribution: Boolean;
  end;

  TTableColumnLocation = record
    Offset, Size: TLayoutUnit;
    IsCollapsed: Boolean;
  end;
  TTableColumnLocations = TArray<TTableColumnLocation>;

  TTableChildren = record
    Captions, Columns, Sections: TArray<TLayoutBox>;
    { is it a body, or one that counts as one? }
    IsTBody: TArray<Boolean>;
    { the header comes first, wherever it is in the page, then the bodies, then the footer }
    class function Of_(Table: TLayoutBox): TTableChildren; static;
  end;

  { what a table tells its sections and rows }
  TTableCellData = record
    Borders: TBoxStrut;
    { kIndefiniteSize if it is in one row only }
    RowspanBlockSize: TLayoutUnit;
    StartColumn: LongInt;
    IsInitialBlockSizeIndefinite, HasDescendantThatDependsOnPercentageBlockSize: Boolean;
  end;

  TTableSpaceData = class(TGarbageCollected)
  public
    ColumnLocations: TTableColumnLocations;
    Sections: TArray<TTableSection>;
    Rows: TArray<TTableRow>;
    Cells: TArray<TTableCellData>;
    Mode: TWritingDirectionMode;
    BorderSpacing: TLogicalSize;
    IsTableBlockSizeSpecified, HasCollapsedBorders: Boolean;
  end;

  { --- what is drawn }
  { a column or a group of them. A group is before its columns }
  TTableColumnGeometry = record
    Column: TLayoutTableColumn;
    StartColumn, Span: LongInt;
    InlineOffset, InlineSize: TLayoutUnit;
  end;

  { of the fragment of a table }
  TTableFragmentData = class(TGarbageCollected)
  public
    { without captions }
    GridRect: TLogicalRect;
    ColumnGeometries: TArray<TTableColumnGeometry>;
    { a TTableBorders if they are shared, or nil }
    CollapsedBorders: TGarbageCollected;
    { where columns begin, and where the last one ends }
    ColumnOffsets: TArray<TLayoutUnit>;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of the fragment of a section, if borders are shared }
  TSectionFragmentData = class(TGarbageCollected)
  public
    StartRowIndex: LongInt;
    RowOffsets: TArray<TLayoutUnit>;
  end;

  { goes through the cells of a section and says in which column each one is }
  TColspanCellTabulator = record
  private type
    TCell = record
      ColumnStart, Span, RemainingRows: LongInt;
    end;
  private
    FCells: TArray<TCell>;
  public
    CurrentColumn: LongInt;
    procedure StartRow;
    procedure FindNextFreeColumn;
    procedure ProcessCell(Cell: TLayoutBox);
    procedure EndRow;
  end;

  { HasColumns: it is a group that has some of its own }
  TColumnVisitor = procedure(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt) is nested;

const
  { a million pixels }
  kTableMaxInlineSize: TLayoutUnit = (FValue: 64000000);

function CreateColumn(Style: TComputedStyle; const DefaultInlineSize: TOptionalUnit; IsTableFixed: Boolean):
  TTableColumn;
function CreateCellInlineConstraint(Cell: TLayoutBox; const TableMode: TWritingDirectionMode; IsFixedLayout: Boolean;
  const Border, Padding: TBoxStrut): TCellInlineConstraint;
function CreateSection(Section: TLayoutBox; StartRow, RowCount: LongInt; const BlockSize: TLayoutUnit;
  IsTBody: Boolean): TTableSection;

{ as many as colspan and rowspan say. rowspan="0" gives the most that there may be }
function CellColspan(Cell: TLayoutBox): LongInt; inline;
function CellRowspan(Cell: TLayoutBox): LongInt;

{ calls Enter for a group, then Visit for its columns, then Leave for the group. Enter has no Span yet }
procedure VisitTableColumns(const Columns: TArray<TLayoutBox>; ColumnCount: LongInt; Enter, Visit, Leave:
  TColumnVisitor);
{ of the columns that col and colgroup give, those which exist without any cell }
function ComputeMaximumNonMergeableColumnCount(const Columns: TArray<TLayoutBox>; IsFixedLayout: Boolean): LongInt;
{ adds what col and colgroup give }
procedure AddColumnElementConstraints(const Columns: TArray<TLayoutBox>; IsFixedLayout: Boolean;
  var Constraints: TTableColumns);
{ how many columns there must be for a cell }
function ComputeMaxColumn(CurrentColumn, Colspan: LongInt; IsFixedLayout: Boolean): LongInt; inline;

implementation

uses
  blink.computed_style_constants, blink.css_value_keywords, blink.qualified_name, blink.length, blink.layout_style,
  blink.length_utils, blink.block_node;

const
  kMaxRowSpan = 65534;

{ no value is less than any other }
function IsMore(const A, B: TOptionalPercent): Boolean;
begin
  Result := A.HasValue and (not B.HasValue or (A.Value > B.Value));
end;

{ --- TCellInlineConstraint --- }

procedure TCellInlineConstraint.Encompass(const Other: TCellInlineConstraint);
begin
  MinInlineSize := MaxUnit(MinInlineSize, Other.MinInlineSize);
  if IsConstrained = Other.IsConstrained then
    MaxInlineSize := MaxUnit(MaxInlineSize, Other.MaxInlineSize)
  else if IsConstrained then
    MaxInlineSize := MaxUnit(MaxInlineSize, Other.MinInlineSize)
  else
    MaxInlineSize := MaxUnit(MinInlineSize, Other.MaxInlineSize);
  IsConstrained := IsConstrained or Other.IsConstrained;
  if IsMore(Other.Percent, Percent) then
  begin
    Percent := Other.Percent;
    PercentBorderPadding := Other.PercentBorderPadding;
  end;
end;

{ --- TTableColumn --- }

procedure TTableColumn.Encompass(const Cell: TOptionalCellConstraint);
begin
  if not Cell.HasValue or (IsConstrained and IsTableFixed) then
    Exit;
  if not IsTableFixed then
    IsMergeable := False;
  if MinInlineSize.HasValue then
  begin
    if MinInlineSize.Value < Cell.Value.MinInlineSize then
      MinInlineSize := Cell.Value.MinInlineSize;
    if IsConstrained and not Cell.Value.IsConstrained then
      MaxInlineSize := MaxUnit(MaxInlineSize.Value, Cell.Value.MinInlineSize)
    else
      MaxInlineSize := MaxUnit(MaxInlineSize.ValueOr(LayoutUnit(0)), Cell.Value.MaxInlineSize);
  end
  else
  begin
    MinInlineSize := Cell.Value.MinInlineSize;
    MaxInlineSize := Cell.Value.MaxInlineSize;
  end;
  MaxInlineSize := MaxUnit(MinInlineSize.Value, MaxInlineSize.Value);
  if IsMore(Cell.Value.Percent, Percent) then
  begin
    Percent := Cell.Value.Percent;
    PercentBorderPadding := Cell.Value.PercentBorderPadding;
  end;
  IsConstrained := IsConstrained or Cell.Value.IsConstrained;
end;

function TTableColumn.ResolvePercentInlineSize(const TableSize: TLayoutUnit): TLayoutUnit;
begin
  Result := MaxUnit(MinInlineSize.ValueOr(LayoutUnit(0)),
    LayoutUnit(Percent.Value * TableSize / 100.0) + PercentBorderPadding);
end;

function TTableColumn.IsFixed: Boolean;
begin
  Result := IsConstrained and not Percent.HasValue and MaxInlineSize.HasValue;
end;

function TRowspanCell.IsBefore(const Other: TRowspanCell): Boolean;

  function IsEnclosed(const A, B: TRowspanCell): Boolean;
  begin
    Result := (A.StartRow >= B.StartRow) and
      (A.StartRow + A.EffectiveRowspan <= B.StartRow + B.EffectiveRowspan);
  end;

begin
  if (StartRow = Other.StartRow) and (EffectiveRowspan = Other.EffectiveRowspan) then
    Result := MinBlockSize > Other.MinBlockSize
  else if IsEnclosed(Self, Other) then
    Result := True
  else if IsEnclosed(Other, Self) then
    Result := False
  else
    Result := StartRow < Other.StartRow;
end;

{ --- the parts --- }

class function TTableChildren.Of_(Table: TLayoutBox): TTableChildren;
var
  Child: TLayoutObject;
  Header, Footer: TLayoutBox;
  Bodies: TArray<TLayoutBox>;
  I: SizeInt;

  procedure Add(Section: TLayoutBox; IsBody: Boolean);
  begin
    if Section = nil then
      Exit;
    Insert(Section, Result.Sections, Length(Result.Sections));
    Insert(IsBody, Result.IsTBody, Length(Result.IsTBody));
  end;

begin
  Result := Default(TTableChildren);
  Header := nil;
  Footer := nil;
  Bodies := nil;
  Child := Table.FirstChild;
  while Child <> nil do
  begin
    if Child.IsTableCaption then
      Insert(TLayoutBox(Child), Result.Captions, Length(Result.Captions))
    else if Child.IsTableColumn then
      Insert(TLayoutBox(Child), Result.Columns, Length(Result.Columns))
    else if (Child.Style.Display = TDisplay.kTableHeaderGroup) and (Header = nil) then
      Header := TLayoutBox(Child)
    else if (Child.Style.Display = TDisplay.kTableFooterGroup) and (Footer = nil) then
      Footer := TLayoutBox(Child)
    else
      Insert(TLayoutBox(Child), Bodies, Length(Bodies));
    Child := Child.NextSibling;
  end;
  Add(Header, False);
  for I := 0 to High(Bodies) do
    Add(Bodies[I], True);
  Add(Footer, False);
end;

procedure TTableFragmentData.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(ColumnGeometries) do
    Visitor.Trace(ColumnGeometries[I].Column);
  Visitor.Trace(CollapsedBorders);
end;

function CellColspan(Cell: TLayoutBox): LongInt;
begin
  Result := TLayoutTableCell(Cell).ColSpan;
end;

function CellRowspan(Cell: TLayoutBox): LongInt;
begin
  Result := TLayoutTableCell(Cell).RowSpan;
  if Result = 0 then
    Result := kMaxRowSpan;
end;

procedure TColspanCellTabulator.StartRow;
begin
  CurrentColumn := 0;
end;

procedure TColspanCellTabulator.FindNextFreeColumn;
var
  I: SizeInt;
begin
  for I := 0 to High(FCells) do
    if (FCells[I].ColumnStart <= CurrentColumn) and (FCells[I].ColumnStart + FCells[I].Span > CurrentColumn) then
      CurrentColumn := FCells[I].ColumnStart + FCells[I].Span;
end;

{ they are kept in the order of their columns }
procedure TColspanCellTabulator.ProcessCell(Cell: TLayoutBox);
var
  Entry: TCell;
  I: SizeInt;
begin
  Entry.ColumnStart := CurrentColumn;
  Entry.Span := CellColspan(Cell);
  Entry.RemainingRows := CellRowspan(Cell);
  CurrentColumn := CurrentColumn + Entry.Span;
  if Entry.RemainingRows <= 1 then
    Exit;
  I := Length(FCells);
  while (I > 0) and (FCells[I - 1].ColumnStart > Entry.ColumnStart) do
    Dec(I);
  Insert(Entry, FCells, I);
end;

procedure TColspanCellTabulator.EndRow;
var
  I, Count: SizeInt;
begin
  Count := 0;
  for I := 0 to High(FCells) do
  begin
    Dec(FCells[I].RemainingRows);
    if FCells[I].RemainingRows = 0 then
      Continue;
    FCells[Count] := FCells[I];
    Inc(Count);
  end;
  SetLength(FCells, Count);
end;

{ --- columns --- }

procedure VisitTableColumns(const Columns: TArray<TLayoutBox>; ColumnCount: LongInt; Enter, Visit, Leave:
  TColumnVisitor);
var
  Current, GroupStart, I: LongInt;
  Column, Child: TLayoutTableColumn;

  procedure VisitOne(Column: TLayoutTableColumn);
  var
    Span: LongInt;
  begin
    Span := Column.Span;
    if Span > ColumnCount - Current then
      Span := ColumnCount - Current;
    Visit(Column, False, False, Current, Span);
    Current := Current + Span;
  end;

begin
  Current := 0;
  for I := 0 to High(Columns) do
  begin
    if Current >= ColumnCount then
      Break;
    Column := TLayoutTableColumn(Columns[I]);
    if not Column.IsColumnGroup then
    begin
      VisitOne(Column);
      Continue;
    end;
    GroupStart := Current;
    Child := TLayoutTableColumn(Column.FirstChild);
    Enter(Column, True, Child <> nil, Current, 0);
    if Child = nil then
    begin
      if Column.Span > ColumnCount - Current then
        Current := ColumnCount
      else
        Current := Current + Column.Span;
    end;
    while (Child <> nil) and (Current < ColumnCount) do
    begin
      VisitOne(Child);
      Child := TLayoutTableColumn(Child.NextSibling);
    end;
    Leave(Column, True, Column.FirstChild <> nil, GroupStart, Current - GroupStart);
  end;
end;

procedure AddColumnElementConstraints(const Columns: TArray<TLayoutBox>; IsFixedLayout: Boolean;
  var Constraints: TTableColumns);
var
  OfGroup: TTableColumn;
  IsInGroup: Boolean;

  procedure Add(const Constraint: TTableColumn; Count: LongInt);
  var
    I: LongInt;
  begin
    for I := 1 to Count do
      Insert(Constraint, Constraints, Length(Constraints));
  end;

  procedure Enter(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    OfGroup := CreateColumn(Column.Style, TOptionalUnit.None, IsFixedLayout);
    IsInGroup := True;
  end;

  procedure Visit(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    if IsInGroup and not IsFixedLayout then
      Add(CreateColumn(Column.Style, OfGroup.MaxInlineSize, IsFixedLayout), Span)
    else
      Add(CreateColumn(Column.Style, TOptionalUnit.None, IsFixedLayout), Span);
  end;

  procedure Leave(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    if not HasColumns then
      Add(OfGroup, Span);
    IsInGroup := False;
  end;

begin
  IsInGroup := False;
  VisitTableColumns(Columns, High(LongInt), Enter, Visit, Leave);
end;

function ComputeMaximumNonMergeableColumnCount(const Columns: TArray<TLayoutBox>; IsFixedLayout: Boolean): LongInt;
var
  Constraints: TTableColumns;
begin
  Constraints := nil;
  AddColumnElementConstraints(Columns, IsFixedLayout, Constraints);
  Result := Length(Constraints);
  while (Result > 0) and Constraints[Result - 1].IsMergeable do
    Dec(Result);
end;

function ComputeMaxColumn(CurrentColumn, Colspan: LongInt; IsFixedLayout: Boolean): LongInt;
begin
  if IsFixedLayout then
    Result := CurrentColumn + Colspan
  else
    Result := CurrentColumn + 1;
end;

{ --- what styles say --- }

procedure InlineSizesFromStyle(Style: TComputedStyle; const BorderPadding: TLayoutUnit; IsParallel: Boolean;
  out Size, MinSize, MaxSize: TOptionalUnit; out Percent: TOptionalPercent);
var
  Length, MinLength, MaxLength: TLength;
  Both: TPixelsAndPercent;

  function BorderBox(const Fixed: TLength): TLayoutUnit;
  begin
    Result := LayoutUnit(Fixed.Pixels);
    if Style.BoxSizingIsBorderBox then
      Result := MaxUnit(Result, BorderPadding)
    else
      Result := Result + BorderPadding;
  end;

begin
  Size.Reset;
  MinSize.Reset;
  MaxSize.Reset;
  Percent.Reset;
  if IsParallel then
  begin
    Length := Style.LogicalWidth;
    MinLength := Style.LogicalMinWidth;
    MaxLength := Style.LogicalMaxWidth;
  end
  else
  begin
    Length := Style.LogicalHeight;
    MinLength := Style.LogicalMinHeight;
    MaxLength := Style.LogicalMaxHeight;
  end;
  if Length.IsFixed then
    Size := BorderBox(Length);
  if MinLength.IsFixed then
    MinSize := BorderBox(MinLength);
  if MaxLength.IsFixed then
  begin
    MaxSize := BorderBox(MaxLength);
    if MinSize.HasValue then
      MaxSize := MaxUnit(MinSize.Value, MaxSize.Value);
  end;
  if Length.IsPercent then
    Percent := Length.Percent
  else if Length.IsCalculated and not Length.GetCalculationValue.IsExpression then
  begin
    Both := Length.GetPixelsAndPercent;
    if Both.Pixels = 0 then
      Percent := Both.Percent;
  end;
  if Percent.HasValue and MaxLength.IsPercent and (MaxLength.Percent < Percent.Value) then
    Percent := MaxLength.Percent;
end;

function CreateColumn(Style: TComputedStyle; const DefaultInlineSize: TOptionalUnit; IsTableFixed: Boolean):
  TTableColumn;
var
  Size, MinSize, MaxSize: TOptionalUnit;
  Percent: TOptionalPercent;
begin
  InlineSizesFromStyle(Style, LayoutUnit(0), True, Size, MinSize, MaxSize, Percent);
  if not Size.HasValue then
    Size := DefaultInlineSize;
  if MinSize.HasValue and Size.HasValue then
    Size := MaxUnit(Size.Value, MinSize.Value);
  if Percent.HasValue and (Percent.Value = 0) then
    Percent.Reset;
  Result.MinInlineSize := MinSize.ValueOr(LayoutUnit(0));
  Result.MaxInlineSize := Size;
  Result.Percent := Percent;
  Result.PercentBorderPadding := LayoutUnit(0);
  Result.IsConstrained := Size.HasValue;
  Result.IsCollapsed := Style.Visibility = TCSSValueID.kCollapse;
  Result.IsTableFixed := IsTableFixed;
  Result.IsMergeable := not IsTableFixed and Size.ValueOr(LayoutUnit(0)).IsZero and not Percent.HasValue;
end;

function CreateCellInlineConstraint(Cell: TLayoutBox; const TableMode: TWritingDirectionMode; IsFixedLayout: Boolean;
  const Border, Padding: TBoxStrut): TCellInlineConstraint;
var
  Style: TComputedStyle;
  Size, MinSize, MaxSize: TOptionalUnit;
  Percent: TOptionalPercent;
  IsParallel: Boolean;
  Content: TMinMaxSizes;
  ContentMin, ContentMax: TLayoutUnit;

  function ContentSizes: TMinMaxSizes;
  var
    Space: TConstraintSpace;
    Window: TPhysicalSize;
  begin
    Space := TConstraintSpace.Create(TableMode.WritingMode, Style.GetWritingDirection, True);
    Space.SetTableCellBorders(Border, Style.GetWritingDirection, TableMode);
    Space.IsTableCell := True;
    if not IsParallel then
    begin
      Window := InitialContainingBlockSize(Cell);
      if TableMode.IsHorizontal then
        Space.OrthogonalFallbackInlineSize := Window.Height
      else
        Space.OrthogonalFallbackInlineSize := Window.Width;
    end;
    Space.SetAvailableSize(kIndefiniteLogicalSize);
    Result := ComputeMinMaxSizes(Cell, TableMode.WritingMode, TSizeType.kIntrinsic, Space).Sizes;
  end;

begin
  Style := Cell.Style;
  IsParallel := IsParallelWritingMode(TableMode.WritingMode, Style.GetWritingMode);
  InlineSizesFromStyle(Style, (Border + Padding).InlineSum, IsParallel, Size, MinSize, MaxSize, Percent);
  Content := ContentSizes;

  ContentMin := LayoutUnit(0);
  if not IsFixedLayout then
  begin
    ContentMin := MaxUnit(Content.MinSize, MinSize.ValueOr(LayoutUnit(0)));
    { nowrap keeps it as wide as it says, in quirks mode }
    if Size.HasValue and Cell.View.Document.InQuirksMode and (Cell.Element <> nil) and not Cell.IsPseudoElement and
      Cell.Element.HasAttribute(TQualifiedName(kNowrapAttr)) then
      ContentMin := MaxUnit(ContentMin, Size.Value);
  end;
  ContentMax := Size.ValueOr(Content.MaxSize);
  if MaxSize.HasValue then
  begin
    ContentMax := MinUnit(ContentMax, MaxSize.Value);
    ContentMin := MinUnit(ContentMin, MaxSize.Value);
  end;

  Result.MinInlineSize := ContentMin;
  Result.MaxInlineSize := MaxUnit(ContentMin, ContentMax);
  Result.Percent := Percent;
  Result.PercentBorderPadding := LayoutUnit(0);
  if IsFixedLayout and Percent.HasValue and not Style.BoxSizingIsBorderBox then
    Result.PercentBorderPadding := (Border + Padding).InlineSum;
  Result.IsConstrained := Size.HasValue;
end;

function CreateSection(Section: TLayoutBox; StartRow, RowCount: LongInt; const BlockSize: TLayoutUnit;
  IsTBody: Boolean): TTableSection;
var
  Height: TLength;
begin
  Height := Section.Style.LogicalHeight;
  Result.StartRow := StartRow;
  Result.RowCount := RowCount;
  Result.BlockSize := BlockSize;
  Result.Percent.Reset;
  if Height.IsPercent then
    Result.Percent := Height.Percent;
  Result.IsConstrained := Height.IsFixed or Height.IsPercent;
  Result.IsTBody := IsTBody;
  Result.NeedsRedistribution := False;
end;

end.
