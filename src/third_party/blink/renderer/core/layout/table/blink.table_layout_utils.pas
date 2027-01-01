{ blink.table_layout_utils - how wide the columns of a table are, and how high its rows and sections. After Chromium
  150's third_party/blink/renderer/core/layout/table/table_layout_utils.* and table_node.*. Copyright 2020 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.table_layout_utils;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}{$excessprecision off}

interface

uses
  blink.heap, blink.layout_unit, blink.writing_mode, blink.layout_geometry, blink.layout_object,
  blink.constraint_space, blink.layout_result, blink.fragment_builder, blink.table_types, blink.table_borders;

type
  { what the cells of a row say about its baseline }
  TRowBaselineTabulator = record
  private
    { how far cells go up and down from it, and what else can be taken }
    FAscent, FDescent, FFallbackDescent: TOptionalUnit;
    FAscentDependsOnPercentage, FFallbackDependsOnPercentage: Boolean;
  public
    { Mode: that of the table }
    procedure ProcessCell(Cell: TPhysicalBoxFragment; const Mode: TWritingDirectionMode; IsRowspanned,
      DependsOnPercentageBlockSize: Boolean);
    { at least as high as that }
    function ComputeRowBlockSize(const MaxCellBlockSize: TLayoutUnit): TLayoutUnit;
    function ComputeBaseline(const RowBlockSize: TLayoutUnit): TLayoutUnit;
    { it is known only when cells have their final height }
    function DependsOnPercentageBlockDescendant: Boolean;
  end;

{ both are found out once for each table }
function TableBordersOf(Table: TLayoutBox): TTableBorders;
function ColumnConstraintsOf(Table: TLayoutBox; const Children: TTableChildren): TTableColumns;

{ how wide the table is without captions. IsLayoutPass: this is not about min-content and max-content }
function ComputeGridInlineMinMax(Table: TLayoutBox; const Columns: TTableColumns; const Undistributable: TLayoutUnit;
  IsFixedLayout, IsLayoutPass: Boolean): TMinMaxSizes;
{ shares the width of the table among its columns }
function DistributeTableInlineSizeToColumns(const Assignable: TLayoutUnit; IsFixedLayout: Boolean;
  const Columns: TTableColumns): TArray<TLayoutUnit>;

{ makes columns as wide as a cell that is in more than one of them, for table-layout: auto }
procedure DistributeColspanCellAuto(const Cell: TColspanCell; const BorderSpacing: TLayoutUnit;
  var Columns: TTableColumns);

{ IsRowspan: because of a cell that is more than one row high. PercentageBlockSize: kIndefiniteSize if there is none }
procedure DistributeExcessBlockSizeToRows(Start, Count: LongInt; const Desired: TLayoutUnit; IsRowspan: Boolean;
  const BorderSpacing, PercentageBlockSize: TLayoutUnit; var Rows: TArray<TTableRow>);
{ measures all cells of a section, and adds it, its rows and cells to those there are }
procedure ComputeSectionMinimumRowBlockSizes(Section: TLayoutBox; const CellPercentageInlineSize: TLayoutUnit;
  IsTableBlockSizeSpecified: Boolean; const Locations: TTableColumnLocations; Borders: TTableBorders;
  const BorderSpacing: TLayoutUnit; SectionIndex: LongInt; IsTBody: Boolean; var Sections: TArray<TTableSection>;
  var Rows: TArray<TTableRow>; var Cells: TArray<TCellBlockConstraint>);
{ makes sections and rows higher }
procedure DistributeTableBlockSizeToSections(const BorderSpacing, TableBlockSize: TLayoutUnit;
  var Sections: TArray<TTableSection>; var Rows: TArray<TTableRow>);
{ and that of a cell, which may be in more than one of them }
procedure ComputeCellBlockSize(const Cell: TCellBlockConstraint; const Rows: TArray<TTableRow>; RowIndex: LongInt;
  const BorderSpacing: TLayoutUnit; IsTableBlockSizeSpecified: Boolean; out BlockSize: TLayoutUnit;
  out IsInitialBlockSizeIndefinite: Boolean);

{ the room for a cell. CellBlockSize: kIndefiniteSize to measure it }
function CreateCellSpace(const Mode: TWritingDirectionMode; Cell: TLayoutBox; const Borders: TBoxStrut;
  const Locations: TTableColumnLocations; const CellBlockSize, PercentageInlineSize: TLayoutUnit;
  const AlignmentBaseline: TOptionalUnit; StartColumn: LongInt; IsInitialBlockSizeIndefinite,
  IsTableBlockSizeSpecified, HasCollapsedBorders: Boolean): TConstraintSpace;
{ moves what is in a cell up or down. ContentBlockSize: how high it would be by itself }
procedure FinalizeTableCellLayout(Builder: TBoxFragmentBuilder; const ContentBlockSize: TLayoutUnit);

implementation

{ kept with the table until something in it changes }
uses
  blink.optional, blink.css_value_keywords, blink.computed_style, blink.length, blink.layout_style, blink.length_utils,
  blink.block_layout_algorithm, blink.block_node;

type
  TUnits = TArray<TLayoutUnit>;
  TIndexes = TArray<LongInt>;

  { what is found out about a table before it is laid out }
  TTableGrid = class(TGarbageCollected)
  public
    Borders: TTableBorders;
    HasColumns: Boolean;
    Columns: TTableColumns;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TTableGrid.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Borders);
end;

function GridOf(Table: TLayoutBox): TTableGrid;
begin
  { made when it is asked for the first time }
  if TLayoutTable(Table).Grid = nil then
    TLayoutTable(Table).Grid := TTableGrid.Create;
  Result := TLayoutTable(Table).Grid as TTableGrid;
end;

function TableBordersOf(Table: TLayoutBox): TTableBorders;
var
  Grid: TTableGrid;
begin
  Grid := GridOf(Table);
  if Grid.Borders = nil then
    Grid.Borders := TTableBorders.Create(Table);
  Result := Grid.Borders;
end;

{ --- sharing something out --- }

{ a part of Whole, as large as Weight is of Total. If all weigh nothing they get the same }
function PartOf(const Whole, Weight, Total: TLayoutUnit; Count: LongInt): TLayoutUnit;
begin
  if Total > LayoutUnit(0) then
    Result := Whole.MulDiv(Weight, Total)
  else
    Result := Whole / Count;
end;

procedure AddIndex(var Indexes: TIndexes; Index: LongInt);
begin
  Insert(Index, Indexes, Length(Indexes));
end;

{ for table-layout: auto, among the columns from Start on. A column is at least as wide as its longest word. If there
  is more room, first those with a percentage grow, then those with a width of their own, then the others.
  TreatAsConstrained: columns with a width grow too if there are no others }
function DistributeInlineSizeAuto(Target: TLayoutUnit; const Columns: TTableColumns; Start, Count: LongInt;
  TreatAsConstrained: Boolean): TUnits;
type
  { what a column says of its width }
  TKind = (kIgnored, kPercent, kFixed, kAuto);
  { the widths the table would have, each larger than the one before }
  TGuess = (kMinGuess, kPercentageGuess, kSpecifiedGuess, kMaxGuess, kAboveMax);
var
  { one for each column }
  Kinds: TArray<TKind>;
  Percents: TUnits;
  Counts: array[TKind] of LongInt;
  { what each guess comes to, and how much more it is than the one before }
  Sizes, Increases: array[TGuess] of TLayoutUnit;
  Totals: array[TKind] of TLayoutUnit;
  TotalPercent: Single;
  { the target is between this guess and the one before }
  Guess: TGuess;
  { what is still to be shared out, and the last column that got something }
  Rest: TLayoutUnit;
  I, Last: LongInt;

  { the longest word }
  function MinOf(Index: LongInt): TLayoutUnit;
  begin
    Result := Columns[Start + Index].MinInlineSize.ValueOr(LayoutUnit(0));
  end;

  { all without breaking a line }
  function MaxOf(Index: LongInt): TLayoutUnit;
  begin
    Result := Columns[Start + Index].MaxInlineSize.ValueOr(LayoutUnit(0));
  end;

  { grows columns of that kind by a part of Whole }
  procedure Grow(Kind: TKind; const Whole, Weight, Total: TLayoutUnit; Index: LongInt);
  var
    Delta: TLayoutUnit;
  begin
    { its part of all that is to be shared }
    Delta := PartOf(Whole, Weight, Total, Counts[Kind]);
    Rest := Rest - Delta;
    Result[Index] := Result[Index] + Delta;
    Last := Index;
  end;

var
  Kind: TKind;
  Whole: TLayoutUnit;
  Growing: TKind;
begin
  Result := nil;
  Kinds := nil;
  Percents := nil;
  SetLength(Result, Count);
  SetLength(Kinds, Count);
  SetLength(Percents, Count);
  TotalPercent := 0;
  for Guess := Low(TGuess) to High(TGuess) do
  begin
    Sizes[Guess] := LayoutUnit(0);
    Increases[Guess] := LayoutUnit(0);
  end;
  for Kind := Low(TKind) to High(TKind) do
  begin
    Counts[Kind] := 0;
    Totals[Kind] := LayoutUnit(0);
  end;

  for I := 0 to Count - 1 do
  begin
    { a column that no cell begins in }
    if Columns[Start + I].IsMergeable then
      Kinds[I] := kIgnored
    { a percentage counts more than a width }
    else if Columns[Start + I].Percent.HasValue then
      Kinds[I] := kPercent
    else if Columns[Start + I].IsConstrained then
      Kinds[I] := kFixed
    else
      Kinds[I] := kAuto;
    Inc(Counts[Kinds[I]]);
    if Kinds[I] = kIgnored then
      Continue;
    { at first each column has its smallest width }
    Sizes[kMinGuess] := Sizes[kMinGuess] + MinOf(I);
    if Kinds[I] = kPercent then
    begin
      TotalPercent := TotalPercent + Columns[Start + I].Percent.Value;
      { what its percentage comes to }
      Percents[I] := Columns[Start + I].ResolvePercentInlineSize(Target);
      Sizes[kPercentageGuess] := Sizes[kPercentageGuess] + Percents[I];
      Sizes[kSpecifiedGuess] := Sizes[kSpecifiedGuess] + Percents[I];
      Sizes[kMaxGuess] := Sizes[kMaxGuess] + Percents[I];
      Increases[kPercentageGuess] := Increases[kPercentageGuess] + (Percents[I] - MinOf(I));
      Continue;
    end;
    { the others are weighed by their largest width }
    Totals[Kinds[I]] := Totals[Kinds[I]] + MaxOf(I);
    Sizes[kPercentageGuess] := Sizes[kPercentageGuess] + MinOf(I);
    Sizes[kMaxGuess] := Sizes[kMaxGuess] + MaxOf(I);
    { columns with a width grow before those without }
    if Kinds[I] = kFixed then
    begin
      Sizes[kSpecifiedGuess] := Sizes[kSpecifiedGuess] + MaxOf(I);
      Increases[kSpecifiedGuess] := Increases[kSpecifiedGuess] + (MaxOf(I) - MinOf(I));
    end
    else
    begin
      Sizes[kSpecifiedGuess] := Sizes[kSpecifiedGuess] + MinOf(I);
      Increases[kMaxGuess] := Increases[kMaxGuess] + (MaxOf(I) - MinOf(I));
    end;
  end;

  { the table is never narrower than all smallest widths }
  Target := MaxUnit(Target, Sizes[kMinGuess]);
  Guess := kMinGuess;
  { the first guess that is wide enough }
  while (Guess <> kAboveMax) and (Sizes[Guess] < Target) do
    Inc(Guess);
  Last := -1;
  Rest := LayoutUnit(0);

  { there is more room than any column wants }
  if Guess = kAboveMax then
  begin
    Whole := Target - Sizes[kMaxGuess];
    { columns without a width take all of it }
    if Counts[kAuto] > 0 then
      Growing := kAuto
    else if (Counts[kFixed] > 0) and TreatAsConstrained then
      Growing := kFixed
    else if Counts[kPercent] > 0 then
      Growing := kPercent
    else
      Exit;
    Rest := Whole;
    for I := 0 to Count - 1 do
      { each by its percentage }
      if Growing = kPercent then
      begin
        if Kinds[I] <> kPercent then
          Continue;
        Result[I] := Percents[I];
        { 0% gives nothing to share by }
        if TotalPercent <> 0 then
        begin
          Result[I] := Result[I] + LayoutUnit(Whole * Columns[Start + I].Percent.Value / TotalPercent);
          Rest := Rest - LayoutUnit(Whole * Columns[Start + I].Percent.Value / TotalPercent);
          Last := I;
        end
        else
          Grow(kPercent, Whole, LayoutUnit(0), LayoutUnit(0), I);
      end
      else
      begin
        case Kinds[I] of
          kPercent: Result[I] := Percents[I];
          kFixed, kAuto: Result[I] := MaxOf(I);
        end;
        { all others stay with what they want }
        if Kinds[I] = Growing then
          Grow(Growing, Whole, MaxOf(I), Totals[Growing], I);
      end;
    { Chromium loses what is left over if the first column is the only one that grows }
    if (Growing = kPercent) and (Last = 0) then
      Last := -1;
  end
  else
  begin
    { between two guesses only one kind of column grows }
    if Guess > kMinGuess then
      Whole := Target - Sizes[Pred(Guess)];
    { at that point nothing is left over }
    if (Guess > kMinGuess) and not ((Guess = kMaxGuess) and (Target = Sizes[kMaxGuess])) then
      Rest := Whole;
    for I := 0 to Count - 1 do
    begin
      if Kinds[I] = kIgnored then
        Continue;
      { all have at least this }
      Result[I] := MinOf(I);
      case Guess of
        kPercentageGuess:
          if Kinds[I] = kPercent then
            Grow(kPercent, Whole, Percents[I] - MinOf(I), Increases[Guess], I);
        kSpecifiedGuess:
          if Kinds[I] = kPercent then
            Result[I] := Percents[I]
          else if Kinds[I] = kFixed then
            Grow(kFixed, Whole, MaxOf(I) - MinOf(I), Increases[Guess], I);
        kMaxGuess:
          if Kinds[I] = kPercent then
            Result[I] := Percents[I]
          else if (Kinds[I] = kFixed) or (Target = Sizes[kMaxGuess]) then
            Result[I] := MaxOf(I)
          else
            Grow(kAuto, Whole, MaxOf(I) - MinOf(I), Increases[Guess], I);
      end;
    end;
  end;
  { rounding leaves some, which goes to the last one }
  if Last >= 0 then
    Result[Last] := Result[Last] + Rest;
end;

{ for table-layout: fixed. First those with a width, then those with a percentage; the others get the same each }
function DistributeInlineSizeFixed(const Target: TLayoutUnit; const Columns: TTableColumns): TUnits;
var
  PercentCount, AutoCount, FixedCount, ZeroCount, ShareCount, I, Last: LongInt;
  TotalPercent, TotalFixed, TargetFixed, Assigned, Rest: TLayoutUnit;
  Scale: Single;
  HasScale: Boolean;

  function MaxOf(const Column: TTableColumn): TLayoutUnit;
  begin
    Result := Column.MaxInlineSize.ValueOr(LayoutUnit(0));
  end;

  { it has a width that is not 0 }
  function IsFixed(const Column: TTableColumn): Boolean;
  begin
    Result := Column.IsFixed and not MaxOf(Column).IsZero;
  end;

  { it says that it is 0 wide }
  function IsZero(const Column: TTableColumn): Boolean;
  begin
    Result := Column.IsConstrained and Column.MaxInlineSize.HasValue and MaxOf(Column).IsZero;
  end;

begin
  Result := nil;
  SetLength(Result, Length(Columns));
  PercentCount := 0;
  AutoCount := 0;
  FixedCount := 0;
  ZeroCount := 0;
  TotalPercent := LayoutUnit(0);
  TotalFixed := LayoutUnit(0);
  Assigned := LayoutUnit(0);
  { counts of each kind, and what they ask for }
  for I := 0 to High(Columns) do
    if Columns[I].Percent.HasValue then
    begin
      Inc(PercentCount);
      TotalPercent := TotalPercent + Columns[I].ResolvePercentInlineSize(Target);
    end
    else if IsFixed(Columns[I]) then
    begin
      Inc(FixedCount);
      TotalFixed := TotalFixed + MaxOf(Columns[I]);
    end
    else if IsZero(Columns[I]) then
      Inc(ZeroCount)
    else
      Inc(AutoCount);

  Last := -1;
  { those with a width get it }
  if FixedCount > 0 then
  begin
    Scale := 1;
    HasScale := True;
    TargetFixed := (Target - TotalPercent).ClampNegativeToZero;
    { if there is no column without a width they are stretched, and if there is no room they are pressed }
    if ((TotalFixed < TargetFixed) and (AutoCount = 0)) or (TotalFixed > Target) then
    begin
      HasScale := not TotalFixed.IsZero;
      if HasScale then
        Scale := TargetFixed.ToFloat / TotalFixed;
    end;
    for I := 0 to High(Columns) do
    begin
      if not IsFixed(Columns[I]) then
        Continue;
      Last := I;
      if HasScale then
        Result[I] := LayoutUnit(Scale * MaxOf(Columns[I]))
      else
        { all are 0, so there is nothing to scale }
        Result[I] := LayoutUnit(Target.ToFloat / FixedCount);
      Assigned := Assigned + Result[I];
    end;
  end;
  { nothing is left for the others }
  if Assigned >= Target then
    Exit;

  { then the percentages, in the same way }
  if PercentCount > 0 then
  begin
    Scale := 1;
    HasScale := True;
    Rest := Target - Assigned;
    if ((TotalPercent < Rest) and (AutoCount = 0)) or (TotalPercent > Rest) then
    begin
      HasScale := not TotalPercent.IsZero;
      if HasScale then
        Scale := Rest.ToFloat / TotalPercent;
    end;
    for I := 0 to High(Columns) do
    begin
      if not Columns[I].Percent.HasValue then
        Continue;
      Last := I;
      if HasScale then
        Result[I] := LayoutUnit(Scale * Columns[I].ResolvePercentInlineSize(Target))
      else
        Result[I] := LayoutUnit((Target - Assigned).ToFloat / PercentCount);
      Assigned := Assigned + Result[I];
    end;
  end;

  { those with width: 0 get something only if all have it }
  Rest := Target - Assigned;
  if ZeroCount = Length(Columns) then
    ShareCount := ZeroCount
  else
    ShareCount := AutoCount;
  for I := 0 to High(Columns) do
  begin
    { these have something already }
    if Columns[I].Percent.HasValue or IsFixed(Columns[I]) or
      (IsZero(Columns[I]) and (ZeroCount <> Length(Columns))) then
      Continue;
    Last := I;
    Result[I] := LayoutUnit(Rest.ToFloat / ShareCount);
    Assigned := Assigned + Result[I];
  end;
  { what rounding left over goes to the last one }
  if Last >= 0 then
    Result[Last] := Result[Last] + (Target - Assigned);
end;

function DistributeTableInlineSizeToColumns(const Assignable: TLayoutUnit; IsFixedLayout: Boolean;
  const Columns: TTableColumns): TArray<TLayoutUnit>;
begin
  if IsFixedLayout then
    Result := DistributeInlineSizeFixed(Assignable, Columns)
  else
    Result := DistributeInlineSizeAuto(Assignable, Columns, 0, Length(Columns), True);
end;

{ --- cells that are more than one column wide --- }

function InnerBorderSpacing(const Cell: TColspanCell; const BorderSpacing: TLayoutUnit; const Columns: TTableColumns;
  Span: LongInt; out EffectiveSpan: LongInt): TLayoutUnit;
var
  I: LongInt;
begin
  EffectiveSpan := 0;
  for I := Cell.StartColumn to Cell.StartColumn + Span - 1 do
    { gaps between columns that are not really there do not count }
    if not Columns[I].IsMergeable then
      Inc(EffectiveSpan);
  { the cell lies over these gaps, so they are part of its width }
  if EffectiveSpan > 1 then
    Result := BorderSpacing * (EffectiveSpan - 1)
  else
    Result := LayoutUnit(0);
end;

procedure DistributeColspanCellFixed(const Cell: TColspanCell; const BorderSpacing: TLayoutUnit;
  var Columns: TTableColumns);
var
  Inner, CellMin, CellMax, NewMin, NewMax: TLayoutUnit;
  Span, I, Last: LongInt;
begin
  { what is between the columns is taken off }
  Inner := InnerBorderSpacing(Cell, BorderSpacing, Columns, Cell.Span, Span);
  CellMin := LayoutUnit(0);
  if Cell.Constraint.IsConstrained then
    CellMin := (Cell.Constraint.MinInlineSize - Inner).ClampNegativeToZero;
  CellMax := (Cell.Constraint.MaxInlineSize - Inner).ClampNegativeToZero;
  { all columns get the same part }
  NewMin := LayoutUnit(CellMin.ToFloat / Span);
  NewMax := LayoutUnit(CellMax.ToFloat / Span);
  Last := -1;
  for I := Cell.StartColumn to Cell.StartColumn + Cell.Span - 1 do
  begin
    if Columns[I].IsMergeable then
      Continue;
    Last := I;
    CellMin := CellMin - NewMin;
    CellMax := CellMax - NewMax;
    { a cell in one column says it better, so that stays }
    if not Columns[I].MinInlineSize.HasValue then
    begin
      Columns[I].IsConstrained := Columns[I].IsConstrained or Cell.Constraint.IsConstrained;
      Columns[I].MinInlineSize := NewMin;
    end;
    if not Columns[I].MaxInlineSize.HasValue then
    begin
      Columns[I].IsConstrained := Columns[I].IsConstrained or Cell.Constraint.IsConstrained;
      Columns[I].MaxInlineSize := NewMax;
    end;
    { the percentage is shared too }
    if not Columns[I].Percent.HasValue and not Columns[I].IsConstrained and Cell.Constraint.Percent.HasValue then
      Columns[I].Percent := Cell.Constraint.Percent.Value / Span;
  end;
  { what rounding left over }
  if Last >= 0 then
  begin
    Columns[Last].MinInlineSize := Columns[Last].MinInlineSize.Value + CellMin;
    Columns[Last].MaxInlineSize := Columns[Last].MaxInlineSize.Value + CellMax;
  end;
end;

procedure DistributeColspanCellAuto(const Cell: TColspanCell; const BorderSpacing: TLayoutUnit;
  var Columns: TTableColumns);
var
  Inner, CellMin, CellMax, NonPercentMax: TLayoutUnit;
  Span, NonPercentCount, I, Last: LongInt;
  Surplus, PercentSum: Single;
  Sizes: TUnits;
begin
  { a table without columns }
  if Columns = nil then
    Exit;
  Span := Cell.Span;
  { it ends with the last column }
  if Span > Length(Columns) - Cell.StartColumn then
    Span := Length(Columns) - Cell.StartColumn;
  Last := Cell.StartColumn + Span - 1;
  Inner := InnerBorderSpacing(Cell, BorderSpacing, Columns, Span, NonPercentCount);
  CellMin := (Cell.Constraint.MinInlineSize - Inner).ClampNegativeToZero;
  CellMax := (Cell.Constraint.MaxInlineSize - Inner).ClampNegativeToZero;

  { from here on all have a number }
  for I := Cell.StartColumn to Last do
  begin
    Columns[I].MinInlineSize := Columns[I].MinInlineSize.ValueOr(LayoutUnit(0));
    Columns[I].MaxInlineSize := Columns[I].MaxInlineSize.ValueOr(LayoutUnit(0));
  end;
  { how much of its percentage do the columns have already? }
  if Cell.Constraint.Percent.HasValue then
  begin
    PercentSum := 0;
    NonPercentCount := 0;
    NonPercentMax := LayoutUnit(0);
    for I := Cell.StartColumn to Last do
      if Columns[I].IsMergeable then
        Continue
      else if Columns[I].Percent.HasValue then
        PercentSum := PercentSum + Columns[I].Percent.Value
      else
      begin
        Inc(NonPercentCount);
        NonPercentMax := NonPercentMax + Columns[I].MaxInlineSize.Value;
      end;
    { the rest goes to those without one, by how wide they want to be }
    Surplus := Cell.Constraint.Percent.Value - PercentSum;
    if Surplus > 0 then
      for I := Cell.StartColumn to Last do
        if Columns[I].Percent.HasValue or Columns[I].IsMergeable then
          Continue
        else if not NonPercentMax.IsZero then
          Columns[I].Percent := Surplus * Columns[I].MaxInlineSize.Value / NonPercentMax
        else
          Columns[I].Percent := Surplus / NonPercentCount;
  end;

  { the smallest width of the cell is spread like that of a table }
  Sizes := DistributeInlineSizeAuto(CellMin, Columns, Cell.StartColumn, Span, True);
  for I := 0 to Span - 1 do
    Columns[Cell.StartColumn + I].MinInlineSize := MaxUnit(Columns[Cell.StartColumn + I].MinInlineSize.Value, Sizes[I]);
  { and so is the largest one }
  Sizes := DistributeInlineSizeAuto(CellMax, Columns, Cell.StartColumn, Span, Cell.Constraint.IsConstrained);
  for I := Cell.StartColumn to Last do
    Columns[I].MaxInlineSize := MaxUnit(MaxUnit(Columns[I].MinInlineSize.Value, Columns[I].MaxInlineSize.Value),
      Sizes[I - Cell.StartColumn]);
end;

{ --- the columns --- }

procedure AddSectionInlineConstraints(Section: TLayoutBox; IsFixedLayout, IsFirstSection: Boolean;
  const Mode: TWritingDirectionMode; Borders: TTableBorders; SectionIndex: LongInt; var RowIndex: LongInt;
  var Cells: TArray<TOptionalCellConstraint>; var ColspanCells: TArray<TColspanCell>);
var
  Tabulator: TColspanCellTabulator;
  Row, Child: TLayoutObject;
  Cell: TLayoutBox;
  Colspan, MaxColumn, Column: LongInt;
  Constraint: TCellInlineConstraint;
  ColspanCell: TColspanCell;
begin
  Tabulator := Default(TColspanCellTabulator);
  Row := Section.FirstChild;
  while Row <> nil do
  begin
    { row by row }
    Tabulator.StartRow;
    Child := Row.FirstChild;
    while Child <> nil do
    begin
      Cell := TLayoutBox(Child);
      { a cell from above may be in this column }
      Tabulator.FindNextFreeColumn;
      Column := Tabulator.CurrentColumn;
      Colspan := CellColspan(Cell);
      MaxColumn := ComputeMaxColumn(Column, Colspan, IsFixedLayout);
      { table-layout: fixed needs all columns that a cell lies over }
      if MaxColumn > Length(Cells) then
        SetLength(Cells, MaxColumn);
      { with fixed only the first row says how wide columns are }
      if not IsFixedLayout or (IsFirstSection and (Row = Section.FirstChild)) then
      begin
        Constraint := CreateCellInlineConstraint(Cell, Mode, IsFixedLayout,
          Borders.CellBorder(Cell, RowIndex, Column, SectionIndex), Borders.CellPaddingForMeasure(Cell.Style));
        { kept, as they are looked at after all others }
        if Colspan > 1 then
        begin
          ColspanCell.Constraint := Constraint;
          ColspanCell.StartColumn := Column;
          ColspanCell.Span := Colspan;
          Insert(ColspanCell, ColspanCells, Length(ColspanCells));
        end
        { the widest cell of the column counts }
        else if Cells[Column].HasValue then
          Cells[Column].Ptr.Encompass(Constraint)
        else
          Cells[Column] := Constraint;
      end;
      Tabulator.ProcessCell(Cell);
      Child := Child.NextSibling;
    end;
    Inc(RowIndex);
    Tabulator.EndRow;
    Row := Row.NextSibling;
  end;
end;

{ narrow ones first, and from the left }
procedure SortColspanCells(var Cells: TArray<TColspanCell>);
var
  I, J: SizeInt;
  Cell: TColspanCell;
begin
  { there are few of them, so a simple way is enough }
  for I := 1 to High(Cells) do
  begin
    Cell := Cells[I];
    J := I;
    while (J > 0) and ((Cells[J - 1].Span > Cell.Span) or
      ((Cells[J - 1].Span = Cell.Span) and (Cells[J - 1].StartColumn > Cell.StartColumn))) do
    begin
      Cells[J] := Cells[J - 1];
      Dec(J);
    end;
    Cells[J] := Cell;
  end;
end;

{ a cell must have at least one column that can grow }
procedure EnsureDistributableColumnExists(const Cell: TColspanCell; var Columns: TTableColumns);
var
  I: LongInt;
begin
  { the first that is not collapsed }
  for I := Cell.StartColumn to Cell.StartColumn + Cell.Span - 1 do
    if (I < Length(Columns)) and not Columns[I].IsCollapsed then
    begin
      Columns[I].IsMergeable := False;
      Exit;
    end;
  Columns[Cell.StartColumn].IsMergeable := False;
end;

procedure ApplyCellConstraints(const Cells: TArray<TOptionalCellConstraint>; const BorderSpacing: TLayoutUnit;
  IsFixedLayout: Boolean; var ColspanCells: TArray<TColspanCell>; var Columns: TTableColumns);
var
  DefaultColumn: TTableColumn;
  Count, I: SizeInt;
  TotalPercent: Single;
begin
  Count := Length(Columns);
  { cells make more columns than col elements do }
  if Count < Length(Cells) then
  begin
    DefaultColumn := Default(TTableColumn);
    DefaultColumn.IsTableFixed := IsFixedLayout;
    DefaultColumn.IsMergeable := not IsFixedLayout;
    SetLength(Columns, Length(Cells));
    for I := Count to High(Columns) do
      Columns[I] := DefaultColumn;
  end
  else
  begin
    { columns that no cell is in go away, if they say nothing }
    while (Count > Length(Cells)) and Columns[Count - 1].IsMergeable do
      Dec(Count);
    SetLength(Columns, Count);
  end;

  for I := 0 to High(ColspanCells) do
    { so that the cells below find a column to widen }
    EnsureDistributableColumnExists(ColspanCells[I], Columns);
  { first cells that are in one column }
  for I := 0 to High(Cells) do
    Columns[I].Encompass(Cells[I]);
  { then the others, as they need to know what these ask for }
  SortColspanCells(ColspanCells);
  for I := 0 to High(ColspanCells) do
    if IsFixedLayout then
      DistributeColspanCellFixed(ColspanCells[I], BorderSpacing, Columns)
    else
      DistributeColspanCellAuto(ColspanCells[I], BorderSpacing, Columns);

  { all percentages together are at most 100 }
  TotalPercent := 0;
  for I := 0 to High(Columns) do
  begin
    if Columns[I].Percent.HasValue then
    begin
      { the first ones win if it is too much }
      if not IsFixedLayout and (Columns[I].Percent.Value + TotalPercent > 100.0) then
        Columns[I].Percent := 100.0 - TotalPercent;
      TotalPercent := TotalPercent + Columns[I].Percent.Value;
    end;
    { from here on all have a number }
    Columns[I].MinInlineSize := Columns[I].MinInlineSize.ValueOr(LayoutUnit(0));
    Columns[I].MaxInlineSize := Columns[I].MaxInlineSize.ValueOr(LayoutUnit(0));
  end;
  { with fixed all of them are made smaller }
  if IsFixedLayout and (TotalPercent > 100.0) then
    for I := 0 to High(Columns) do
      if Columns[I].Percent.HasValue then
        Columns[I].Percent := Columns[I].Percent.Value * 100.0 / TotalPercent;
end;

function ColumnConstraintsOf(Table: TLayoutBox; const Children: TTableChildren): TTableColumns;
var
  Grid: TTableGrid;
  IsFixedLayout, IsFirstSection: Boolean;
  Cells: TArray<TOptionalCellConstraint>;
  ColspanCells: TArray<TColspanCell>;
  RowIndex, I: LongInt;
begin
  Grid := GridOf(Table);
  { asked several times in one layout }
  if Grid.HasColumns then
    Exit(Grid.Columns);
  IsFixedLayout := Table.Style.IsFixedTableLayout;
  Cells := nil;
  ColspanCells := nil;
  Result := nil;
  { first what col elements say }
  AddColumnElementConstraints(Children.Columns, IsFixedLayout, Result);
  IsFirstSection := True;
  RowIndex := 0;
  { an empty section is not the first }
  for I := 0 to High(Children.Sections) do
    if Children.Sections[I].FirstChild <> nil then
    begin
      AddSectionInlineConstraints(Children.Sections[I], IsFixedLayout, IsFirstSection, Table.Style.GetWritingDirection,
        TableBordersOf(Table), I, RowIndex, Cells, ColspanCells);
      IsFirstSection := False;
    end;
  ApplyCellConstraints(Cells, Table.Style.TableBorderSpacing.InlineSize, IsFixedLayout, ColspanCells, Result);
  Grid.Columns := Result;
  Grid.HasColumns := True;
end;

{ within others that ask how wide it would like to be, percentages would make it as wide as can be }
function AllowsColumnPercentages(Table: TLayoutBox; IsLayoutPass: Boolean): Boolean;
var
  Block: TLayoutBlock;
begin
  { width: max-content }
  if Table.Style.LogicalWidth.HasMaxContent then
    Exit(False);
  if IsLayoutPass then
    Exit(True);
  { the boxes that it is in, up to the page }
  Block := Table.ContainingBlock;
  while (Block <> nil) and not (Block is TLayoutView) do
  begin
    { these ask for the width without a limit }
    if Block.IsTableCell or Block.IsFlexibleBox or Block.IsGrid then
      Exit(False);
    Block := Block.ContainingBlock;
  end;
  Result := True;
end;

function ComputeGridInlineMinMax(Table: TLayoutBox; const Columns: TTableColumns; const Undistributable: TLayoutUnit;
  IsFixedLayout, IsLayoutPass: Boolean): TMinMaxSizes;
var
  PercentMax, NonPercentSum, FromPercent: TLayoutUnit;
  PercentSum: Single;
  I: SizeInt;
  Column: TTableColumn;
begin
  Result := Default(TMinMaxSizes);
  PercentMax := LayoutUnit(0);
  NonPercentSum := LayoutUnit(0);
  PercentSum := 0;
  { all columns together }
  for I := 0 to High(Columns) do
  begin
    Column := Columns[I];
    { a fixed column cannot get smaller }
    if IsFixedLayout and Column.IsFixed then
      Result.MinSize := Result.MinSize + Column.MaxInlineSize.Value
    else
      Result.MinSize := Result.MinSize + Column.MinInlineSize.Value;
    if Column.Percent.HasValue and (Column.Percent.Value > 0) then
    begin
      { so wide the table must be for this percentage to be enough }
      if Column.MaxInlineSize.Value > LayoutUnit(0) then
        PercentMax := MaxUnit(PercentMax, LayoutUnit(100.0 / Column.Percent.Value *
          (Column.MaxInlineSize.Value - Column.PercentBorderPadding)));
    end
    else
      NonPercentSum := NonPercentSum + Column.MaxInlineSize.Value;
    Result.MaxSize := Result.MaxSize + Column.MaxInlineSize.Value;
    if Column.Percent.HasValue then
      PercentSum := PercentSum + Column.Percent.Value;
  end;
  { more cannot be }
  if PercentSum > 100.0 then
    PercentSum := 100;
  if (PercentSum > 0) and AllowsColumnPercentages(Table, IsLayoutPass) then
  begin
    FromPercent := LayoutUnit(0);
    { the other columns must fit into what percentages leave over }
    if not NonPercentSum.IsZero then
      { nothing is left for them, so the table cannot be wide enough }
      if PercentSum = 100.0 then
        FromPercent := kTableMaxInlineSize
      else
        FromPercent := LayoutUnit((100.0 / (100.0 - PercentSum)) * NonPercentSum);
    Result.MaxSize := MaxUnit(MaxUnit(Result.MaxSize, FromPercent), PercentMax);
  end;
  { never less than the smallest }
  Result.MaxSize := MaxUnit(Result.MinSize, Result.MaxSize);
  Result := Result + Undistributable;
end;

{ --- rows --- }

procedure DistributeExcessBlockSizeToRows(Start, Count: LongInt; const Desired: TLayoutUnit; IsRowspan: Boolean;
  const BorderSpacing, PercentageBlockSize: TLayoutUnit; var Rows: TArray<TTableRow>);
var
  WithRowspan, PercentRows, FreeRows, EmptyRows, NonEmptyRows, FreeEmptyRows: TIndexes;
  Total, PercentDeficit, FreeTotal, Whole, Part, Rest, Delta: TLayoutUnit;
  I, ConstrainedCount: LongInt;
  IsEmpty, IsConstrained: Boolean;

  { how much a row with a percentage still wants }
  function DeficitOf(const Row: TTableRow): TLayoutUnit;
  begin
    Result := (LayoutUnit(Row.Percent.Value * PercentageBlockSize / 100.0) - Row.BlockSize).ClampNegativeToZero;
  end;

  { by how high they are now }
  procedure GrowInProportion(const Indexes: TIndexes; const Sum: TLayoutUnit);
  var
    I: LongInt;
  begin
    Rest := Whole;
    for I in Indexes do
    begin
      Delta := Whole.MulDiv(Rows[I].BlockSize, Sum);
      Rows[I].BlockSize := Rows[I].BlockSize + Delta;
      Rest := Rest - Delta;
    end;
    { what rounding left over goes to the last }
    I := Indexes[High(Indexes)];
    Rows[I].BlockSize := Rows[I].BlockSize + Rest;
  end;

  { the same for all }
  procedure GrowEqually(const Indexes: TIndexes);
  var
    I: LongInt;
  begin
    Rest := Whole;
    Delta := Whole / Length(Indexes);
    for I in Indexes do
    begin
      Rows[I].BlockSize := Rows[I].BlockSize + Delta;
      Rest := Rest - Delta;
    end;
    I := Indexes[High(Indexes)];
    Rows[I].BlockSize := (Rows[I].BlockSize + Rest).ClampNegativeToZero;
  end;

begin
  if Count = 0 then
    Exit;
  WithRowspan := nil;
  PercentRows := nil;
  FreeRows := nil;
  EmptyRows := nil;
  NonEmptyRows := nil;
  FreeEmptyRows := nil;
  ConstrainedCount := 0;
  Total := LayoutUnit(0);
  PercentDeficit := LayoutUnit(0);
  FreeTotal := LayoutUnit(0);
  { sorts the rows into kinds }
  for I := Start to Start + Count - 1 do
  begin
    Total := Total + Rows[I].BlockSize;
    { the cell that asks lies over the beginning of another such cell }
    if IsRowspan and (I <> Start) and Rows[I].HasRowspanStart then
      AddIndex(WithRowspan, I);
    IsEmpty := Rows[I].BlockSize.IsZero;
    { a percentage counts only if the height is known }
    if Rows[I].Percent.HasValue and (Rows[I].Percent.Value <> 0) and (PercentageBlockSize <> kIndefiniteSize) then
    begin
      Delta := DeficitOf(Rows[I]);
      if not Delta.IsZero then
      begin
        AddIndex(PercentRows, I);
        PercentDeficit := PercentDeficit + Delta;
        IsEmpty := False;
      end;
    end;
    { it has a height of its own }
    IsConstrained := Rows[I].IsConstrained and
      (not Rows[I].Percent.HasValue or (PercentageBlockSize <> kIndefiniteSize));
    if IsEmpty then
    begin
      AddIndex(EmptyRows, I);
      if not IsConstrained then
        AddIndex(FreeEmptyRows, I);
    end
    else
    begin
      { rows with something in them }
      AddIndex(NonEmptyRows, I);
      if IsConstrained then
        Inc(ConstrainedCount)
      else
      begin
        AddIndex(FreeRows, I);
        FreeTotal := FreeTotal + Rows[I].BlockSize;
      end;
    end;
  end;

  { what is to be shared, without the gaps }
  Whole := (Desired - BorderSpacing * (Count - 1)) - Total;
  if Whole <= LayoutUnit(0) then
    Exit;

  { first those with a percentage, until they have it }
  if PercentRows <> nil then
  begin
    Part := MinUnit(PercentDeficit, Whole);
    Rest := Part;
    for I in PercentRows do
    begin
      Delta := Part.MulDiv(DeficitOf(Rows[I]), PercentDeficit);
      Rows[I].BlockSize := Rows[I].BlockSize + Delta;
      Total := Total + Delta;
      Whole := Whole - Delta;
      Rest := Rest - Delta;
    end;
    I := PercentRows[High(PercentRows)];
    Rows[I].BlockSize := Rows[I].BlockSize + Rest;
    Whole := Whole - Rest;
    if Whole <= LayoutUnit(0) then
      Exit;
  end;
  { then those where another such cell begins }
  if WithRowspan <> nil then
    GrowEqually(WithRowspan)
  { then those without a height of their own }
  else if FreeRows <> nil then
    GrowInProportion(FreeRows, FreeTotal)
  { all are empty: the last one gets all of it }
  else if IsRowspan and (Length(EmptyRows) = Count) then
  begin
    I := EmptyRows[High(EmptyRows)];
    Rows[I].BlockSize := Rows[I].BlockSize + Whole;
  end
  { there are empty rows, and all others have a height }
  else if not IsRowspan and (EmptyRows <> nil) and (Length(EmptyRows) + ConstrainedCount = Count) then
  begin
    if FreeEmptyRows <> nil then
      GrowEqually(FreeEmptyRows)
    else
      GrowEqually(EmptyRows);
  end
  { at last all that are not empty }
  else if NonEmptyRows <> nil then
    GrowInProportion(NonEmptyRows, Total);
end;

{ measures its cells }
function ComputeMinimumRowBlockSize(Row: TLayoutBox; const CellPercentageInlineSize: TLayoutUnit;
  IsTableBlockSizeSpecified: Boolean; const Locations: TTableColumnLocations; Borders: TTableBorders;
  { with itself }
  RemainingRows: LongInt; RowIndex, SectionIndex: LongInt; IsSectionCollapsed: Boolean;
  var Cells: TArray<TCellBlockConstraint>; var RowspanCells: TArray<TRowspanCell>;
  var Tabulator: TColspanCellTabulator): TTableRow;
var
  Mode: TWritingDirectionMode;
  Baselines: TRowBaselineTabulator;
  Child: TLayoutObject;
  Cell: TLayoutBox;
  Space: TConstraintSpace;
  CellResult: TLayoutResult;
  Constraint: TCellBlockConstraint;
  RowspanCell: TRowspanCell;
  Height: TLength;
  CellSize, MaxSize, BorderPadding: TLayoutUnit;
begin
  Mode := Row.Style.GetWritingDirection;
  Result := Default(TTableRow);
  Result.StartCellIndex := Length(Cells);
  Baselines := Default(TRowBaselineTabulator);
  MaxSize := LayoutUnit(0);
  Child := Row.FirstChild;
  { one cell after the other }
  while Child <> nil do
  begin
    Cell := TLayoutBox(Child);
    Tabulator.FindNextFreeColumn;
    Constraint.ColumnIndex := Tabulator.CurrentColumn;
    Constraint.Borders := Borders.CellBorder(Cell, RowIndex, Constraint.ColumnIndex, SectionIndex);
    Constraint.EffectiveRowspan := CellRowspan(Cell);
    { it ends with the section }
    if Constraint.EffectiveRowspan > RemainingRows then
      Constraint.EffectiveRowspan := RemainingRows;
    { a layout to find out how high its content is }
    Space := CreateCellSpace(Mode, Cell, Constraint.Borders, Locations, kIndefiniteSize, CellPercentageInlineSize,
      TOptionalUnit.None, Constraint.ColumnIndex, True, IsTableBlockSizeSpecified, Borders.IsCollapsed);
    CellResult := LayoutBlockNode(Cell, Space);
    { which side is the height in the table }
    if IsParallelWritingMode(Mode.WritingMode, Cell.Style.GetWritingMode) then
      Height := Cell.Style.LogicalHeight
    else
      Height := Cell.Style.LogicalWidth;
    { so high the cell must be }
    Constraint.MinBlockSize := CellResult.Fragment.LogicalSize(Mode).BlockSize;
    Constraint.IsConstrained := Height.IsFixed;
    { it may be higher when it gets its final height }
    Constraint.HasDescendantThatDependsOnPercentageBlockSize :=
      CellResult.HasDescendantThatDependsOnPercentageBlockSize;
    Tabulator.ProcessCell(Cell);
    Insert(Constraint, Cells, Length(Cells));
    Baselines.ProcessCell(CellResult.Box, Mode, Constraint.EffectiveRowspan > 1,
      Constraint.HasDescendantThatDependsOnPercentageBlockSize);

    { the cell and what its style says }
    CellSize := Constraint.MinBlockSize;
    if Height.IsFixed then
    begin
      BorderPadding := (Constraint.Borders + ComputePadding(Space, Cell.Style)).BlockSum;
      { in quirks mode borders and paddings are part of it }
      if Cell.View.Document.InQuirksMode or Cell.Style.BoxSizingIsBorderBox then
        CellSize := MaxUnit(CellSize, MaxUnit(BorderPadding, LayoutUnit(Height.Pixels)))
      else
        CellSize := MaxUnit(CellSize, BorderPadding + LayoutUnit(Height.Pixels));
    end;
    { these are looked at when all rows are known }
    if Constraint.EffectiveRowspan > 1 then
    begin
      Result.HasRowspanStart := True;
      RowspanCell.StartRow := RowIndex;
      RowspanCell.EffectiveRowspan := Constraint.EffectiveRowspan;
      RowspanCell.MinBlockSize := CellSize;
      Insert(RowspanCell, RowspanCells, Length(RowspanCells));
    end
    else
    begin
      Result.IsConstrained := Result.IsConstrained or Height.IsFixed or Height.IsPercent;
      { the largest percentage of any cell }
      if Height.IsPercent and (Height.Percent > Result.Percent.ValueOr(0)) then
        Result.Percent := Height.Percent
      else if Height.IsPercent and not Result.Percent.HasValue then
        Result.Percent := 0;
      { the highest cell makes the row }
      MaxSize := MaxUnit(MaxSize, CellSize);
    end;
    Child := Child.NextSibling;
  end;

  { the row itself can have a height }
  Height := Row.Style.LogicalHeight;
  if Height.IsPercent then
  begin
    Result.IsConstrained := True;
    if Height.Percent > Result.Percent.ValueOr(0) then
      Result.Percent := Height.Percent
    else
      Result.Percent := Result.Percent.ValueOr(0);
  end
  else if Height.IsFixed then
  begin
    Result.IsConstrained := True;
    MaxSize := MaxUnit(MaxSize, LayoutUnit(Height.Pixels));
  end;
  Result.CellCount := Length(Cells) - Result.StartCellIndex;
  { cells that are aligned by their baselines may need more }
  Result.BlockSize := Baselines.ComputeRowBlockSize(MaxSize);
  { else the final height is needed first }
  if not Baselines.DependsOnPercentageBlockDescendant then
    Result.Baseline := Baselines.ComputeBaseline(Result.BlockSize);
  Result.IsCollapsed := IsSectionCollapsed or (Row.Style.Visibility = TCSSValueID.kCollapse);
end;

procedure SortRowspanCells(var Cells: TArray<TRowspanCell>);
var
  I, J: SizeInt;
  Cell: TRowspanCell;
begin
  for I := 1 to High(Cells) do
  begin
    Cell := Cells[I];
    J := I;
    while (J > 0) and Cell.IsBefore(Cells[J - 1]) do
    begin
      Cells[J] := Cells[J - 1];
      Dec(J);
    end;
    Cells[J] := Cell;
  end;
end;

procedure ComputeSectionMinimumRowBlockSizes(Section: TLayoutBox; const CellPercentageInlineSize: TLayoutUnit;
  IsTableBlockSizeSpecified: Boolean; const Locations: TTableColumnLocations; Borders: TTableBorders;
  const BorderSpacing: TLayoutUnit; SectionIndex: LongInt; IsTBody: Boolean; var Sections: TArray<TTableSection>;
  var Rows: TArray<TTableRow>; var Cells: TArray<TCellBlockConstraint>);
var
  Start, Count, I: LongInt;
  Row: TLayoutObject;
  Entry: TTableRow;
  RowspanCells: TArray<TRowspanCell>;
  Tabulator: TColspanCellTabulator;
  BlockSize: TLayoutUnit;
  TotalPercent: Single;
  Height: TLength;
begin
  Start := Length(Rows);
  Count := 0;
  Row := Section.FirstChild;
  while Row <> nil do
  begin
    { how many rows there are, for cells that reach too far }
    Inc(Count);
    Row := Row.NextSibling;
  end;
  RowspanCells := nil;
  Tabulator := Default(TColspanCellTabulator);
  BlockSize := LayoutUnit(0);
  TotalPercent := 0;
  Row := Section.FirstChild;
  for I := 0 to Count - 1 do
  begin
    { measures all rows }
    Tabulator.StartRow;
    Entry := ComputeMinimumRowBlockSize(TLayoutBox(Row), CellPercentageInlineSize, IsTableBlockSizeSpecified, Locations,
      Borders, Count - I, Start + I, SectionIndex, Section.Style.Visibility = TCSSValueID.kCollapse, Cells,
      RowspanCells, Tabulator);
    if Entry.Percent.HasValue then
    begin
      { all of them together are at most 100 }
      if Entry.Percent.Value > 100.0 - TotalPercent then
        Entry.Percent := 100.0 - TotalPercent;
      TotalPercent := TotalPercent + Entry.Percent.Value;
    end;
    Insert(Entry, Rows, Length(Rows));
    BlockSize := BlockSize + Entry.BlockSize;
    Tabulator.EndRow;
    Row := Row.NextSibling;
  end;
  { cells that are more than one row high. As in Chromium what they add is not in the height of the section yet }
  SortRowspanCells(RowspanCells);
  for I := 0 to High(RowspanCells) do
    DistributeExcessBlockSizeToRows(RowspanCells[I].StartRow, RowspanCells[I].EffectiveRowspan,
      RowspanCells[I].MinBlockSize, True, BorderSpacing, kIndefiniteSize, Rows);
  { the gaps between rows }
  if Count > 1 then
    BlockSize := BlockSize + BorderSpacing * (Count - 1);
  { a height of the section is shared among its rows }
  Height := Section.Style.LogicalHeight;
  if Height.IsFixed and (LayoutUnit(Height.Pixels) > BlockSize) then
  begin
    BlockSize := LayoutUnit(Height.Pixels);
    DistributeExcessBlockSizeToRows(Start, Count, BlockSize, False, BorderSpacing, BlockSize, Rows);
  end;
  Insert(CreateSection(Section, Start, Count, BlockSize, IsTBody), Sections, Length(Sections));
end;

procedure DistributeTableBlockSizeToSections(const BorderSpacing, TableBlockSize: TLayoutUnit;
  var Sections: TArray<TTableSection>; var Rows: TArray<TTableRow>);
type
  TKind = (kAuto, kFixed, kPercent);
  TKindData = record
    Indexes: TIndexes;
    Size: TLayoutUnit;
  end;
  TKinds = array[TKind] of TKindData;
var
  { all sections, and only the bodies }
  All, Bodies: TKinds;
  Kind: TKind;
  Growing: TKindData;
  Available, MinimumGuess, PercentGuess, Whole, Difference, Rest, Delta: TLayoutUnit;
  I, Last: LongInt;

  function PercentSizeOf(const Section: TTableSection): TLayoutUnit;
  begin
    { but never less than it has }
    if Section.Percent.HasValue then
      Result := MaxUnit(Section.BlockSize, LayoutUnit(Section.Percent.Value * Available / 100.0))
    else
      Result := Section.BlockSize;
  end;

  function ToGrow(const Kinds: TKinds): TKindData;
  begin
    { those without a height grow first }
    if Kinds[kAuto].Indexes <> nil then
      Result := Kinds[kAuto]
    else if Kinds[kFixed].Indexes <> nil then
      Result := Kinds[kFixed]
    else
      Result := Kinds[kPercent];
  end;

  procedure Add(var Data: TKindData; Index: LongInt; const Size: TLayoutUnit);
  begin
    { an index of -1 only adds the size }
    if Index >= 0 then
      AddIndex(Data.Indexes, Index);
    Data.Size := Data.Size + Size;
  end;

begin
  if Sections = nil then
    Exit;
  { without the gaps }
  Available := (TableBlockSize - BorderSpacing * (Length(Sections) + 1)).ClampNegativeToZero;
  All := Default(TKinds);
  Bodies := Default(TKinds);
  MinimumGuess := LayoutUnit(0);
  PercentGuess := LayoutUnit(0);
  { as with columns: how high all would be }
  for I := 0 to High(Sections) do
  begin
    MinimumGuess := MinimumGuess + Sections[I].BlockSize;
    PercentGuess := PercentGuess + PercentSizeOf(Sections[I]);
    { which kind it is }
    if Sections[I].Percent.HasValue then
      Kind := kPercent
    else if Sections[I].IsConstrained then
      Kind := kFixed
    else
      Kind := kAuto;
    Delta := LayoutUnit(0);
    { those with a percentage are counted when they have it }
    if Kind <> kPercent then
      Delta := Sections[I].BlockSize;
    Add(All[Kind], I, Delta);
    if Sections[I].IsTBody then
      Add(Bodies[Kind], I, Delta);
  end;
  { there is nothing to share }
  if Available <= MinimumGuess then
    Exit;

  { first those with a percentage }
  if (All[kPercent].Indexes <> nil) and (PercentGuess > MinimumGuess) then
  begin
    { as much as they want, or as there is }
    Whole := MinUnit(PercentGuess, Available) - MinimumGuess;
    Difference := PercentGuess - MinimumGuess;
    Rest := Whole;
    for I in All[kPercent].Indexes do
    begin
      Delta := Whole.MulDiv(PercentSizeOf(Sections[I]) - Sections[I].BlockSize, Difference);
      Sections[I].BlockSize := Sections[I].BlockSize + Delta;
      { its rows have to grow too }
      Sections[I].NeedsRedistribution := True;
      Rest := Rest - Delta;
      MinimumGuess := MinimumGuess + Delta;
      Add(All[kPercent], -1, Sections[I].BlockSize);
      if Sections[I].IsTBody then
        Add(Bodies[kPercent], -1, Sections[I].BlockSize);
    end;
    Last := All[kPercent].Indexes[High(All[kPercent].Indexes)];
    Sections[Last].BlockSize := Sections[Last].BlockSize + Rest;
    MinimumGuess := MinimumGuess + Rest;
    Add(All[kPercent], -1, Rest);
    if Sections[Last].IsTBody then
      Add(Bodies[kPercent], -1, Rest);
  end;

  { headers and footers grow only if there is no body }
  Growing := ToGrow(Bodies);
  if Growing.Indexes = nil then
    Growing := ToGrow(All);
  Whole := Available - MinimumGuess;
  { all that is left }
  if Whole > LayoutUnit(0) then
  begin
    Rest := Whole;
    for I in Growing.Indexes do
    begin
      Delta := PartOf(Whole, Sections[I].BlockSize, Growing.Size, Length(Growing.Indexes));
      Sections[I].BlockSize := Sections[I].BlockSize + Delta;
      Sections[I].NeedsRedistribution := True;
      Rest := Rest - Delta;
    end;
    { what rounding left over }
    Last := Growing.Indexes[High(Growing.Indexes)];
    Sections[Last].BlockSize := Sections[Last].BlockSize + Rest;
  end;
  { and then the rows in them }
  for I := 0 to High(Sections) do
    if Sections[I].NeedsRedistribution then
      DistributeExcessBlockSizeToRows(Sections[I].StartRow, Sections[I].RowCount, Sections[I].BlockSize, False,
        BorderSpacing, Sections[I].BlockSize, Rows);
end;

{ --- cells --- }

procedure ComputeCellBlockSize(const Cell: TCellBlockConstraint; const Rows: TArray<TTableRow>; RowIndex: LongInt;
  const BorderSpacing: TLayoutUnit; IsTableBlockSizeSpecified: Boolean; out BlockSize: TLayoutUnit;
  out IsInitialBlockSizeIndefinite: Boolean);
var
  I: LongInt;
begin
  BlockSize := LayoutUnit(0);
  if not Rows[RowIndex].IsCollapsed then
    { the rows that it is in, with the gaps between them }
    for I := RowIndex to RowIndex + Cell.EffectiveRowspan - 1 do
    begin
      if Rows[I].IsCollapsed then
        Continue;
      BlockSize := BlockSize + Rows[I].BlockSize;
      if I <> RowIndex then
        BlockSize := BlockSize + BorderSpacing;
    end;
  { percentages in it count only if something says how high it is }
  IsInitialBlockSizeIndefinite := not Cell.IsConstrained and
    not (IsTableBlockSizeSpecified and (BlockSize > Cell.MinBlockSize));
end;

function CreateCellSpace(const Mode: TWritingDirectionMode; Cell: TLayoutBox; const Borders: TBoxStrut;
  const Locations: TTableColumnLocations; const CellBlockSize, PercentageInlineSize: TLayoutUnit;
  const AlignmentBaseline: TOptionalUnit; StartColumn: LongInt; IsInitialBlockSizeIndefinite,
  IsTableBlockSizeSpecified, HasCollapsedBorders: Boolean): TConstraintSpace;
var
  EndColumn, I: LongInt;
  Window: TPhysicalSize;
begin
  EndColumn := StartColumn + CellColspan(Cell) - 1;
  { cells end with the last column }
  if EndColumn > High(Locations) then
    EndColumn := High(Locations);
  { a cell is a formatting context of its own }
  Result := TConstraintSpace.Create(Mode.WritingMode, Cell.Style.GetWritingDirection, True);
  Result.IsTableCell := True;
  { text runs the other way in it, so the window limits its lines }
  if not IsParallelWritingMode(Mode.WritingMode, Cell.Style.GetWritingMode) then
  begin
    Window := InitialContainingBlockSize(Cell);
    if Mode.IsHorizontal then
      Result.OrthogonalFallbackInlineSize := Window.Height
    else
      Result.OrthogonalFallbackInlineSize := Window.Width;
  end;
  { as wide as its columns, with the gaps between them }
  Result.SetAvailableSize(TLogicalSize.Create(Locations[EndColumn].Offset + Locations[EndColumn].Size -
    Locations[StartColumn].Offset, CellBlockSize));
  Result.SetIsFixedInlineSize(True);
  { with a height this is the final layout }
  if CellBlockSize <> kIndefiniteSize then
    Result.SetIsFixedBlockSize(True);
  { how percentages in it work }
  Result.SetIsInitialBlockSizeIndefinite(IsInitialBlockSizeIndefinite);
  Result.SetPercentageSize(TLogicalSize.Create(PercentageInlineSize, kIndefiniteSize));
  { half of the shared borders, or its own }
  Result.SetTableCellBorders(Borders, Cell.Style.GetWritingDirection, Mode);
  Result.SetTableCellAlignmentBaseline(AlignmentBaseline);
  Result.TableCellColumnIndex := StartColumn;
  Result.IsRestrictedBlockSizeTableCell := IsTableBlockSizeSpecified or Cell.Style.LogicalHeight.IsFixed;
  { all of its columns are collapsed }
  Result.IsHiddenForPaint := True;
  for I := StartColumn to EndColumn do
    if not Locations[I].IsCollapsed then
      Result.IsHiddenForPaint := False;
  Result.IsTableCellWithCollapsedBorders := HasCollapsedBorders;
  { only cells with borders of their own can be hidden }
  Result.HideTableCellIfEmpty := not HasCollapsedBorders and (Cell.Style.EmptyCells = TCSSValueID.kHide);
end;

procedure TRowBaselineTabulator.ProcessCell(Cell: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  IsRowspanned, DependsOnPercentageBlockSize: Boolean);
var
  Baseline: TOptionalUnit;
  Size: TLayoutUnit;
begin
  Baseline := Cell.FirstBaselineFor(Mode);
  { only cells with something in them have a baseline }
  if (ComputeContentAlignment(Cell.Style, True) = TBlockContentAlignment.kBaseline) and Baseline.HasValue and
    ((Cell.Children <> nil) or (Cell.OofDescendants <> nil)) then
  begin
    FAscentDependsOnPercentage := FAscentDependsOnPercentage or DependsOnPercentageBlockSize;
    { the furthest above it }
    FAscent := MaxUnit(FAscent.ValueOr(TLayoutUnit.Min), Baseline.Value);
    { with several rows it does not say how far this one goes below }
    if IsRowspanned then
      FDescent := FDescent.ValueOr(LayoutUnit(0))
    else
    begin
      Size := Cell.LogicalSize(Mode).BlockSize;
      FDescent := MaxUnit(FDescent.ValueOr(TLayoutUnit.Min), Size - Baseline.Value);
    end;
  end;
  { without such a cell it is the lowest edge of their content }
  if not FAscent.HasValue then
  begin
    FFallbackDependsOnPercentage := FFallbackDependsOnPercentage or DependsOnPercentageBlockSize;
    FFallbackDescent := MinUnit(FFallbackDescent.ValueOr(TLayoutUnit.Max),
      ToLogicalStrut(Cell.Border + Cell.Padding, Mode).BlockEnd);
  end;
end;

function TRowBaselineTabulator.ComputeRowBlockSize(const MaxCellBlockSize: TLayoutUnit): TLayoutUnit;
begin
  { as high as the highest cell, or as all baselines need }
  Result := MaxCellBlockSize;
  if FAscent.HasValue then
    Result := MaxUnit(Result, FAscent.Value + FDescent.Value);
end;

function TRowBaselineTabulator.ComputeBaseline(const RowBlockSize: TLayoutUnit): TLayoutUnit;
begin
  if FAscent.HasValue then
    Result := FAscent.Value
  else if FFallbackDescent.HasValue then
    { the lowest edge of the content is as good as a baseline }
    Result := (RowBlockSize - FFallbackDescent.Value).ClampNegativeToZero
  else
    Result := LayoutUnit(0);
end;

function TRowBaselineTabulator.DependsOnPercentageBlockDescendant: Boolean;
begin
  if FAscent.HasValue then
    { only what is used matters }
    Result := FAscentDependsOnPercentage
  else
    Result := FFallbackDescent.HasValue and FFallbackDependsOnPercentage;
end;

procedure FinalizeTableCellLayout(Builder: TBoxFragmentBuilder; const ContentBlockSize: TLayoutUnit);
var
  Alignment: TBlockContentAlignment;
  Free: TLayoutUnit;
  HasChildren: Boolean;
begin
  HasChildren := Builder.Children <> nil;
  { its background is not drawn either }
  Builder.IsHiddenForPaint := Builder.Space.IsHiddenForPaint or
    (Builder.Space.HideTableCellIfEmpty and not HasChildren);
  Builder.HasCollapsedBorders := Builder.Space.IsTableCellWithCollapsedBorders;
  Builder.IsTablePart := True;
  Builder.TableCellColumnIndex := Builder.Space.TableCellColumnIndex;

  Alignment := ComputeContentAlignment(Builder.Style, True);
  { how much room is above and below its content }
  Free := Builder.Size.BlockSize - ContentBlockSize;
  { safe: content that is too high begins at the top }
  if Alignment in [TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kSafeEnd] then
    Free := Free.ClampNegativeToZero;
  case Alignment of
    TBlockContentAlignment.kBaseline:
      begin
        { an empty cell has its lower edge as baseline }
        if not Builder.FirstBaseline.HasValue or Builder.Box.ShouldApplyLayoutContainment then
          Builder.SetBaselines(ContentBlockSize - Builder.BorderPadding.BlockEnd);
        { all baselines of the row are at the same height }
        if HasChildren and Builder.Space.TableCellAlignmentBaseline.HasValue then
          Builder.MoveChildrenInDirection(Builder.Space.TableCellAlignmentBaseline.Value -
            Builder.FirstBaseline.Value, True);
      end;
    TBlockContentAlignment.kSafeCenter, TBlockContentAlignment.kUnsafeCenter:
      Builder.MoveChildrenInDirection(Free / 2, True);
    TBlockContentAlignment.kSafeEnd, TBlockContentAlignment.kUnsafeEnd: Builder.MoveChildrenInDirection(Free, True);
  end;
end;

initialization
  { nobody else knows this class }
  AddLayoutClasses([TTableGrid]);
end.
