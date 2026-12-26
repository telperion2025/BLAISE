{ blink.table_borders - which borders of a table's parts are drawn where they are shared. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_borders.*. Copyright 2020 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.table_borders;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.writing_mode, blink.css_value_keywords, blink.computed_style,
  blink.layout_geometry, blink.layout_object;

type
  TTableEdgeSide = (kTop, kRight, kBottom, kLeft, kDoNotFill);

  { one piece of a line between two cells. It is that side of a box with that style. nil: there is nothing }
  TTableEdge = record
    Style: TComputedStyle;
    Side: TTableEdgeSide;
    { boxes that come later are drawn above earlier ones }
    BoxOrder: LongInt;
    function BorderWidth: TLayoutUnit;
    { of a line that is shared }
    function BorderStyle: TCSSValueID;
  end;

  { For each row there are first all edges to the left and above the first cell, then those of the second one, and so
    on: |-|-|-| }
  TTableBorders = class(TGarbageCollected)
  private type
    TSection = record
      StartRow, RowCount: LongInt;
    end;
  private
    FEdges: TArray<TTableEdge>;
    FSections: TArray<TSection>;
    FEdgesPerRow, FLastColumnIndex: LongInt;
    FTableBorder: TBoxStrut;
    FIsCollapsed: Boolean;
    FMode: TWritingDirectionMode;
    function ClampColspan(Column, Colspan: LongInt): LongInt;
    function ClampRowspan(SectionIndex, Row, Rowspan: LongInt): LongInt;
    function GetCellBorders(Row, Column, Rowspan, Colspan: LongInt): TBoxStrut;
    procedure EnsureCellColumnFits(Column: LongInt);
    procedure EnsureCellRowFits(Row: LongInt);
    { Edge: the first one. Step: how far the next one is }
    procedure MergeEdges(Edge, Count, Step: LongInt; Source: TComputedStyle; BoxOrder: LongInt; Side: TTableEdgeSide);
    procedure MarkInnerBordersAsDoNotFill(StartRow, StartColumn, Rowspan, Colspan: LongInt);
    { SectionIndex: -1 unless it is a cell }
    procedure MergeBorders(StartRow, StartColumn, Rowspan, Colspan: LongInt; Source: TComputedStyle;
      BoxOrder: LongInt; SectionIndex: LongInt = -1);
    procedure Collapse(Table: TLayoutBox);
  public
    constructor Create(Table: TLayoutBox);
    procedure Trace(Visitor: TVisitor); override;
    { its own part of them, which is one half if they are shared }
    function CellBorder(Cell: TLayoutBox; Row, Column, SectionIndex: LongInt): TBoxStrut;
    function CellPaddingForMeasure(CellStyle: TComputedStyle): TBoxStrut;
    function CanPaint(Edge: LongInt): Boolean;
    property IsCollapsed: Boolean read FIsCollapsed;
    property TableBorder: TBoxStrut read FTableBorder;
    property Edges: TArray<TTableEdge> read FEdges;
    property EdgesPerRow: LongInt read FEdgesPerRow;
  end;

implementation

uses
  blink.layout_style, blink.constraint_space, blink.length_utils, blink.table_types;

type
  Kw = TCSSValueID;

{ of two lines of the same width, the one with the higher number is drawn }
function RankOf(Line: TCSSValueID): LongInt;
begin
  case Line of
    Kw.kHidden: Result := 1;
    Kw.kInset: Result := 2;
    Kw.kGroove: Result := 3;
    Kw.kOutset: Result := 4;
    Kw.kRidge: Result := 5;
    Kw.kDotted: Result := 6;
    Kw.kDashed: Result := 7;
    Kw.kSolid: Result := 8;
    Kw.kDouble: Result := 9;
  else
    Result := 0;
  end;
end;

function EdgeOf(Style: TComputedStyle; Side: TTableEdgeSide): TTableEdge;
begin
  Result.Style := Style;
  Result.Side := Side;
  Result.BoxOrder := 0;
end;

{ --- TTableEdge --- }

function TTableEdge.BorderWidth: TLayoutUnit;
var
  Widths: TPhysicalBoxStrut;
begin
  if Style = nil then
    Exit(LayoutUnit(0));
  Widths := Style.UsedBorderWidths;
  case Side of
    TTableEdgeSide.kTop: Result := Widths.Top;
    TTableEdgeSide.kRight: Result := Widths.Right;
    TTableEdgeSide.kBottom: Result := Widths.Bottom;
    TTableEdgeSide.kLeft: Result := Widths.Left;
  else
    Result := LayoutUnit(0);
  end;
end;

function TTableEdge.BorderStyle: TCSSValueID;
begin
  Result := Kw.kNone;
  if Style <> nil then
    case Side of
      TTableEdgeSide.kTop: Result := Style.BorderTopStyle;
      TTableEdgeSide.kRight: Result := Style.BorderRightStyle;
      TTableEdgeSide.kBottom: Result := Style.BorderBottomStyle;
      TTableEdgeSide.kLeft: Result := Style.BorderLeftStyle;
    end;
  if Result = Kw.kOutset then
    Result := Kw.kGroove
  else if Result = Kw.kInset then
    Result := Kw.kRidge;
end;

function IsMoreSpecific(const Source, Edge: TTableEdge): Boolean;
var
  SourceWidth, EdgeWidth: TLayoutUnit;
begin
  if Edge.Side = TTableEdgeSide.kDoNotFill then
    Exit(False);
  if (Edge.Style = nil) or (Source.BorderStyle = Kw.kHidden) then
    Exit(True);
  if Edge.BorderStyle = Kw.kHidden then
    Exit(False);
  SourceWidth := Source.BorderWidth;
  EdgeWidth := Edge.BorderWidth;
  if SourceWidth = EdgeWidth then
    Result := RankOf(Source.BorderStyle) > RankOf(Edge.BorderStyle)
  else
    Result := SourceWidth > EdgeWidth;
end;

{ --- TTableBorders --- }

constructor TTableBorders.Create(Table: TLayoutBox);
begin
  inherited Create;
  FLastColumnIndex := High(LongInt);
  FMode := Table.Style.GetWritingDirection;
  FIsCollapsed := Table.Style.BorderCollapse = Kw.kCollapse;
  if FIsCollapsed then
    Collapse(Table)
  else
    FTableBorder := ComputeBordersForInline(Table.Style);
end;

procedure TTableBorders.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(FEdges) do
    Visitor.Trace(FEdges[I].Style);
end;

{ first cells, then rows, sections, columns, groups of these and the table: what comes first stays if both are equal }
procedure TTableBorders.Collapse(Table: TLayoutBox);
var
  Children: TTableChildren;
  BoxOrder, ColumnCount, RowCount, RowIndex, I: LongInt;
  FoundSpans, IsFixed: Boolean;
  Section: TSection;
  Row: TLayoutObject;

  procedure Nothing(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
  end;

  procedure MergeColumn(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  var
    I: LongInt;
  begin
    for I := Start to Start + Span - 1 do
      MergeBorders(0, I, RowCount, 1, Column.Style, BoxOrder);
  end;

  procedure MergeGroup(Column: TLayoutTableColumn; IsGroup, HasColumns: Boolean; Start, Span: LongInt);
  begin
    MergeBorders(0, Start, RowCount, Span, Column.Style, BoxOrder);
  end;

  { Counts: finds out how many there are too. As soon as a cell has more than one row or column, all are merged in a
    second go }
  procedure MergeCells(Counts: Boolean);
  var
    Tabulator: TColspanCellTabulator;
    Cell: TLayoutObject;
    Box: TLayoutBox;
    I, Colspan: LongInt;
  begin
    RowIndex := 0;
    for I := 0 to High(Children.Sections) do
    begin
      Section.StartRow := RowIndex;
      Tabulator := Default(TColspanCellTabulator);
      Row := Children.Sections[I].FirstChild;
      while Row <> nil do
      begin
        Tabulator.StartRow;
        Cell := Row.FirstChild;
        while Cell <> nil do
        begin
          Box := TLayoutBox(Cell);
          Tabulator.FindNextFreeColumn;
          if Counts then
          begin
            Colspan := CellColspan(Box);
            FoundSpans := FoundSpans or (Colspan > 1) or (CellRowspan(Box) > 1);
            if ComputeMaxColumn(Tabulator.CurrentColumn, Colspan, IsFixed) > ColumnCount then
              ColumnCount := ComputeMaxColumn(Tabulator.CurrentColumn, Colspan, IsFixed);
          end;
          if not Counts or not FoundSpans then
          begin
            Inc(BoxOrder);
            if Counts then
              MergeBorders(RowIndex, Tabulator.CurrentColumn, 1, 1, Box.Style, BoxOrder)
            else
              MergeBorders(RowIndex, Tabulator.CurrentColumn, CellRowspan(Box), CellColspan(Box), Box.Style, BoxOrder,
                I);
          end;
          Tabulator.ProcessCell(Box);
          Cell := Cell.NextSibling;
        end;
        Tabulator.EndRow;
        Inc(RowIndex);
        Row := Row.NextSibling;
      end;
      if Counts then
      begin
        Section.RowCount := RowIndex - Section.StartRow;
        Insert(Section, FSections, Length(FSections));
      end;
    end;
  end;

begin
  Children := TTableChildren.Of_(Table);
  IsFixed := Table.Style.IsFixedTableLayout;
  BoxOrder := 0;
  FoundSpans := False;
  ColumnCount := ComputeMaximumNonMergeableColumnCount(Children.Columns, IsFixed);
  MergeCells(True);
  FLastColumnIndex := ColumnCount;
  RowCount := RowIndex;
  if FoundSpans then
    MergeCells(False);

  RowIndex := 0;
  for I := 0 to High(Children.Sections) do
  begin
    Row := Children.Sections[I].FirstChild;
    while Row <> nil do
    begin
      Inc(BoxOrder);
      MergeBorders(RowIndex, 0, 1, ColumnCount, Row.Style, BoxOrder);
      Inc(RowIndex);
      Row := Row.NextSibling;
    end;
  end;
  for I := 0 to High(Children.Sections) do
  begin
    Inc(BoxOrder);
    MergeBorders(FSections[I].StartRow, 0, FSections[I].RowCount, ColumnCount, Children.Sections[I].Style, BoxOrder);
  end;
  Inc(BoxOrder);
  VisitTableColumns(Children.Columns, ColumnCount, Nothing, MergeColumn, Nothing);
  Inc(BoxOrder);
  VisitTableColumns(Children.Columns, ColumnCount, Nothing, Nothing, MergeGroup);
  Inc(BoxOrder);
  MergeBorders(0, 0, RowCount, ColumnCount, Table.Style, BoxOrder);
  FTableBorder := GetCellBorders(0, 0, RowCount, ColumnCount);
end;

function TTableBorders.CanPaint(Edge: LongInt): Boolean;
var
  Line: TCSSValueID;
begin
  if (Edge >= Length(FEdges)) or (FEdges[Edge].Style = nil) then
    Exit(False);
  Line := FEdges[Edge].BorderStyle;
  Result := (Line <> Kw.kNone) and (Line <> Kw.kHidden) and not FEdges[Edge].BorderWidth.IsZero;
end;

function TTableBorders.ClampColspan(Column, Colspan: LongInt): LongInt;
begin
  Result := Colspan;
  if Result > FLastColumnIndex - Column then
    Result := FLastColumnIndex - Column;
end;

function TTableBorders.ClampRowspan(SectionIndex, Row, Rowspan: LongInt): LongInt;
var
  Rest: LongInt;
begin
  if Rowspan <= 1 then
    Exit(Rowspan);
  Rest := FSections[SectionIndex].RowCount - (Row - FSections[SectionIndex].StartRow);
  if Rowspan > Rest then
    Result := Rest
  else
    Result := Rowspan;
end;

{ one half of the widest line on each side }
function TTableBorders.GetCellBorders(Row, Column, Rowspan, Colspan: LongInt): TBoxStrut;
var
  First, I: LongInt;

  procedure Take(var Width: TLayoutUnit; Edge: LongInt);
  begin
    if CanPaint(Edge) then
      Width := MaxUnit(Width, FEdges[Edge].BorderWidth);
  end;

begin
  Result := Default(TBoxStrut);
  if (FEdgesPerRow = 0) or (Column * 2 >= FEdgesPerRow) or (Row >= Length(FEdges) div FEdgesPerRow) then
    Exit;
  First := Row * FEdgesPerRow + Column * 2;
  for I := 0 to Rowspan - 1 do
  begin
    Take(Result.InlineStart, First + I * FEdgesPerRow);
    if First + I * FEdgesPerRow >= Length(FEdges) then
      Break;
    Take(Result.InlineEnd, First + I * FEdgesPerRow + Colspan * 2);
  end;
  for I := 0 to Colspan - 1 do
  begin
    if (Column + I) * 2 + 1 >= FEdgesPerRow then
      Break;
    Take(Result.BlockStart, First + I * 2 + 1);
    Take(Result.BlockEnd, First + I * 2 + 1 + Rowspan * FEdgesPerRow);
  end;
  Result.InlineStart := Result.InlineStart / 2;
  Result.InlineEnd := Result.InlineEnd / 2;
  Result.BlockStart := Result.BlockStart / 2;
  Result.BlockEnd := Result.BlockEnd / 2;
end;

function TTableBorders.CellBorder(Cell: TLayoutBox; Row, Column, SectionIndex: LongInt): TBoxStrut;
begin
  if FIsCollapsed then
    Result := GetCellBorders(Row, Column, ClampRowspan(SectionIndex, Row, CellRowspan(Cell)),
      ClampColspan(Column, CellColspan(Cell)))
  else
    { the sides are those of the cell's own mode, as in Chromium }
    Result := ComputeBordersForInline(Cell.Style);
end;

function TTableBorders.CellPaddingForMeasure(CellStyle: TComputedStyle): TBoxStrut;
begin
  if CellStyle.MayHavePadding then
    Result := ComputePadding(TConstraintSpace.Create(FMode.WritingMode, FMode, False), CellStyle)
  else
    Result := Default(TBoxStrut);
end;

procedure TTableBorders.EnsureCellColumnFits(Column: LongInt);
var
  Grown: TArray<TTableEdge>;
  PerRow, I: LongInt;
begin
  PerRow := (Column + 2) * 2;
  if PerRow <= FEdgesPerRow then
    Exit;
  Grown := nil;
  if FEdgesPerRow = 0 then
    SetLength(Grown, PerRow)
  else
    SetLength(Grown, Length(FEdges) div FEdgesPerRow * PerRow);
  for I := 0 to High(FEdges) do
    Grown[I div FEdgesPerRow * PerRow + I mod FEdgesPerRow] := FEdges[I];
  FEdges := Grown;
  FEdgesPerRow := PerRow;
end;

procedure TTableBorders.EnsureCellRowFits(Row: LongInt);
begin
  if (Row + 2) * FEdgesPerRow > Length(FEdges) then
    SetLength(FEdges, (Row + 2) * FEdgesPerRow);
end;

procedure TTableBorders.MergeEdges(Edge, Count, Step: LongInt; Source: TComputedStyle; BoxOrder: LongInt;
  Side: TTableEdgeSide);
var
  New_: TTableEdge;
  I: LongInt;
begin
  New_ := EdgeOf(Source, Side);
  New_.BoxOrder := BoxOrder;
  if New_.BorderStyle = Kw.kNone then
    Exit;
  for I := 0 to Count - 1 do
    if IsMoreSpecific(New_, FEdges[Edge + I * Step]) then
      FEdges[Edge + I * Step] := New_;
end;

procedure TTableBorders.MergeBorders(StartRow, StartColumn, Rowspan, Colspan: LongInt; Source: TComputedStyle;
  BoxOrder: LongInt; SectionIndex: LongInt);
var
  HasInlineStart, HasInlineEnd, HasBlockStart, HasBlockEnd, MarksInner: Boolean;

  function SideOf(Direction: TPhysicalDirection): TTableEdgeSide;
  begin
    case Direction of
      TPhysicalDirection.kUp: Result := TTableEdgeSide.kTop;
      TPhysicalDirection.kRight: Result := TTableEdgeSide.kRight;
      TPhysicalDirection.kDown: Result := TTableEdgeSide.kBottom;
    else
      Result := TTableEdgeSide.kLeft;
    end;
  end;

  function HasLine(Direction: TPhysicalDirection): Boolean;
  begin
    Result := EdgeOf(Source, SideOf(Direction)).BorderStyle <> Kw.kNone;
  end;

begin
  if (Rowspan = 0) or (Colspan = 0) then
    Exit;
  Colspan := ClampColspan(StartColumn, Colspan);
  if SectionIndex >= 0 then
    Rowspan := ClampRowspan(SectionIndex, StartRow, Rowspan);
  MarksInner := (SectionIndex >= 0) and ((Rowspan > 1) or (Colspan > 1));
  if MarksInner then
  begin
    EnsureCellColumnFits(StartColumn + Colspan - 1);
    EnsureCellRowFits(StartRow + Rowspan - 1);
  end
  else
  begin
    HasInlineStart := HasLine(FMode.InlineStart);
    HasInlineEnd := HasLine(FMode.InlineEnd);
    HasBlockStart := HasLine(FMode.BlockStart);
    HasBlockEnd := HasLine(FMode.BlockEnd);
    if not HasInlineStart and not HasInlineEnd and not HasBlockStart and not HasBlockEnd then
      Exit;
    if HasInlineEnd or HasBlockStart or HasBlockEnd then
      EnsureCellColumnFits(StartColumn + Colspan - 1)
    else
      EnsureCellColumnFits(StartColumn);
    if HasInlineStart or HasInlineEnd or HasBlockEnd then
      EnsureCellRowFits(StartRow + Rowspan - 1)
    else
      EnsureCellRowFits(StartRow);
  end;
  MergeEdges(FEdgesPerRow * StartRow + StartColumn * 2 + 1, Colspan, 2, Source, BoxOrder, SideOf(FMode.BlockStart));
  MergeEdges(FEdgesPerRow * (StartRow + Rowspan) + StartColumn * 2 + 1, Colspan, 2, Source, BoxOrder,
    SideOf(FMode.BlockEnd));
  MergeEdges(FEdgesPerRow * StartRow + StartColumn * 2, Rowspan, FEdgesPerRow, Source, BoxOrder,
    SideOf(FMode.InlineStart));
  MergeEdges(FEdgesPerRow * StartRow + (StartColumn + Colspan) * 2, Rowspan, FEdgesPerRow, Source, BoxOrder,
    SideOf(FMode.InlineEnd));
  if MarksInner then
    MarkInnerBordersAsDoNotFill(StartRow, StartColumn, Rowspan, Colspan);
end;

procedure TTableBorders.MarkInnerBordersAsDoNotFill(StartRow, StartColumn, Rowspan, Colspan: LongInt);
var
  Row, Column: LongInt;

  procedure Mark(Edge: LongInt);
  begin
    if FEdges[Edge].Style = nil then
      FEdges[Edge].Side := TTableEdgeSide.kDoNotFill;
  end;

begin
  for Row := StartRow to StartRow + Rowspan - 1 do
    for Column := StartColumn to StartColumn + Colspan - 1 do
    begin
      if Column > StartColumn then
        Mark(Row * FEdgesPerRow + Column * 2);
      if Row > StartRow then
        Mark(Row * FEdgesPerRow + Column * 2 + 1);
    end;
end;

end.
