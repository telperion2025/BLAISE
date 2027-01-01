{ table_layout_utils_unittest - tests of blink.table_layout_utils and blink.table_borders. After Chromium 150's
  third_party/blink/renderer/core/layout/table/table_layout_utils_test.cc and layout_table_test.cc. Copyright 2013-2020
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out are OverflowViaOutline, OverflowWithCollapsedBorders and VisualOverflowCleared, which are about what is
  drawn outside of a table. Whole tables are compared with Chromium by tools/layout.py. }
unit table_layout_utils_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.layout_unit, blink.layout_geometry, blink.layout_object, blink.block_node,
  blink.table_types, blink.table_borders, blink.table_layout_utils, layout_test_page;

function MakeColumn(MinWidth, MaxWidth: Double; IsConstrained: Boolean = False): TTableColumn; overload;
begin
  Result := Default(TTableColumn);
  Result.MinInlineSize := LayoutUnit(MinWidth);
  Result.MaxInlineSize := LayoutUnit(MaxWidth);
  Result.IsConstrained := IsConstrained;
end;

{ a column that wants a part of the table }
function PercentColumn(MinWidth, MaxWidth, Percent: LongInt): TTableColumn;
begin
  Result := MakeColumn(MinWidth, MaxWidth);
  Result.Percent := Percent;
end;

function MakeRow(BlockSize: LongInt): TTableRow;
begin
  Result := Default(TTableRow);
  Result.BlockSize := LayoutUnit(BlockSize);
end;

function MakeRows(const BlockSizes: array of LongInt): TArray<TTableRow>;
var
  I: SizeInt;
begin
  SetLength(Result, Length(BlockSizes));
  for I := 0 to High(BlockSizes) do
    Result[I] := MakeRow(BlockSizes[I]);
end;

{ adds its row }
function MakeSection(var Rows: TArray<TTableRow>; BlockSize: LongInt; Percent: LongInt = -1): TTableSection;
begin
  Result := Default(TTableSection);
  Result.StartRow := Length(Rows);
  Result.RowCount := 1;
  Insert(MakeRow(10), Rows, Length(Rows));
  Result.BlockSize := LayoutUnit(BlockSize);
  if Percent >= 0 then
    Result.Percent := Percent;
  Result.IsConstrained := (Percent >= 0) or (BlockSize <> 0);
  Result.IsTBody := True;
end;

{ a cell over three columns gives them what it needs }
procedure DistributeColspanAutoPercent;
var
  Cell: TColspanCell;
  Columns: TTableColumns;
begin
  Cell := Default(TColspanCell);
  Cell.Span := 3;
  Cell.Constraint.Percent := 60;

  { over columns without a percentage, in proportion to their greatest width }
  Columns := [MakeColumn(0, 10), MakeColumn(0, 20), PercentColumn(0, 10, 30)];
  DistributeColspanCellAuto(Cell, LayoutUnit(0), Columns);
  EXPECT_DOUBLE_EQ(10, Columns[0].Percent.Value);
  EXPECT_DOUBLE_EQ(20, Columns[1].Percent.Value);

  { evenly over empty ones }
  Columns := [MakeColumn(0, 0), MakeColumn(0, 0), PercentColumn(0, 10, 10)];
  DistributeColspanCellAuto(Cell, LayoutUnit(0), Columns);
  EXPECT_DOUBLE_EQ(25, Columns[0].Percent.Value);
  EXPECT_DOUBLE_EQ(25, Columns[1].Percent.Value);
end;

{ 100 pixels for three columns }
procedure TestDistributeColspan(const Given: TTableColumns);
var
  Cell: TColspanCell;
  Columns: TTableColumns;
begin
  Cell := Default(TColspanCell);
  Cell.Span := 3;
  Cell.Constraint.MinInlineSize := LayoutUnit(100);
  Cell.Constraint.MaxInlineSize := LayoutUnit(100);
  Columns := Given;
  DistributeColspanCellAuto(Cell, LayoutUnit(0), Columns);
  EXPECT_EQ(25, Columns[0].MinInlineSize.Value.ToInt);
  EXPECT_EQ(25, Columns[1].MinInlineSize.Value.ToInt);
  EXPECT_EQ(50, Columns[2].MinInlineSize.Value.ToInt);
end;

procedure DistributeColspanAutoSizeUnconstrained;
begin
  TestDistributeColspan([MakeColumn(0, 10), MakeColumn(0, 10), MakeColumn(0, 20)]);
end;

procedure DistributeColspanAutoSizeConstrained;
begin
  TestDistributeColspan([MakeColumn(0, 10, True), MakeColumn(10, 10, True), MakeColumn(0, 20, True)]);
end;

{ if the columns together are as wide as the table, they stay as they are to the last 64th of a pixel }
procedure DistributeColspanAutoExactMaxSize;
var
  Columns: TTableColumns;
  Sizes: TArray<TLayoutUnit>;
  Sum: TLayoutUnit;
  I: LongInt;
begin
  { numbers that cannot be written exactly }
  Columns := [MakeColumn(0, 0.1), MakeColumn(3.33333, 22.123456), MakeColumn(3.33333, 33.789012),
    MakeColumn(0, 2000.345678)];
  Sum := LayoutUnit(0);
  for I := 0 to 3 do
    Sum := Sum + Columns[I].MaxInlineSize.Value;
  Sizes := DistributeTableInlineSizeToColumns(Sum, False, Columns);
  for I := 0 to 3 do
    EXPECT_EQ(Columns[I].MaxInlineSize.Value.RawValue, Sizes[I].RawValue);
end;

procedure TestGridInlineMinMax(const Columns: TTableColumns; IsLayoutPass: Boolean; ExpectedMin, ExpectedMax: LongInt);
var
  Sizes: TMinMaxSizes;
begin
  Sizes := ComputeGridInlineMinMax(TLayoutBox(BoxOf('target')), Columns, LayoutUnit(0), False, IsLayoutPass);
  EXPECT_EQ(ExpectedMin, Sizes.MinSize.ToInt);
  EXPECT_EQ(ExpectedMax, Sizes.MaxSize.ToInt);
end;

{ how wide a table can be, from its columns }
procedure TestComputeGridInlineMinMax;
var
  Columns: TTableColumns;
begin
  LoadPage('<div style="display: flex;"> <table id=target></table> <div>');

  { without percentages the sums }
  Columns := [MakeColumn(10, 100), MakeColumn(20, 200), MakeColumn(30, 300)];
  TestGridInlineMinMax(Columns, True, 60, 600);

  { 99 pixels are 10% of the table }
  Columns := [PercentColumn(10, 99, 10), MakeColumn(10, 10), MakeColumn(10, 10)];
  TestGridInlineMinMax(Columns, True, 30, 990);
  TestGridInlineMinMax(Columns, False, 30, 119);

  { 800 pixels are what 20% leave }
  Columns := [PercentColumn(10, 100, 10), PercentColumn(10, 10, 10), MakeColumn(10, 800)];
  TestGridInlineMinMax(Columns, True, 30, 1000);
end;

procedure ExpectRows(const Expected: array of LongInt; const Rows: TArray<TTableRow>);
var
  I: SizeInt;
begin
  for I := 0 to High(Expected) do
    EXPECT_EQ(Expected[I], Rows[I].BlockSize.ToInt);
end;

{ a cell over three rows makes them higher }
procedure DistributeRowspanCellToRows;
var
  Rows: TArray<TTableRow>;
begin
  { in proportion to their height }
  Rows := MakeRows([10, 20, 30]);
  DistributeExcessBlockSizeToRows(0, 3, LayoutUnit(300), True, LayoutUnit(0), kIndefiniteSize, Rows);
  ExpectRows([50, 100, 150], Rows);

  { those which are not empty get everything }
  Rows := MakeRows([0, 10, 0]);
  DistributeExcessBlockSizeToRows(0, 3, LayoutUnit(300), True, LayoutUnit(0), kIndefiniteSize, Rows);
  ExpectRows([0, 300, 0], Rows);

  { and if all are empty the last one }
  Rows := MakeRows([0, 0, 0]);
  DistributeExcessBlockSizeToRows(0, 3, LayoutUnit(300), True, LayoutUnit(0), kIndefiniteSize, Rows);
  ExpectRows([0, 0, 300], Rows);
end;

{ the one with a percentage gets half of it }
procedure DistributeSectionFixedBlockSizeToRows;
var
  Rows: TArray<TTableRow>;
begin
  Rows := MakeRows([100, 100, 100]);
  Rows[1].IsConstrained := True;
  Rows[1].Percent := 50;
  DistributeExcessBlockSizeToRows(0, 3, LayoutUnit(1000), False, LayoutUnit(0), LayoutUnit(1000), Rows);
  ExpectRows([250, 500, 250], Rows);
end;

procedure TestSections(Sections: TArray<TTableSection>; Rows: TArray<TTableRow>; TableSize, First, Second: LongInt);
begin
  DistributeTableBlockSizeToSections(LayoutUnit(0), LayoutUnit(TableSize), Sections, Rows);
  EXPECT_EQ(First, Sections[0].BlockSize.ToInt);
  EXPECT_EQ(Second, Sections[1].BlockSize.ToInt);
end;

{ thead, tbody and tfoot share the height that the table was given }
procedure TestDistributeTableBlockSizeToSections;
var
  Sections: TArray<TTableSection>;
  Rows: TArray<TTableRow>;
begin
  { empty ones grow only if no others can }
  Rows := nil;
  SetLength(Sections, 2);
  Sections[0] := MakeSection(Rows, 0);
  Sections[1] := MakeSection(Rows, 100);
  TestSections(Sections, Rows, 500, 400, 100);

  { up to their percentage }
  Rows := nil;
  Sections[0] := MakeSection(Rows, 100, 90);
  Sections[1] := MakeSection(Rows, 100);
  TestSections(Sections, Rows, 1000, 900, 100);
  Rows := nil;
  Sections[0] := MakeSection(Rows, 100, 30);
  Sections[1] := MakeSection(Rows, 100);
  TestSections(Sections, Rows, 1000, 300, 700);

  { those without a height of their own grow first }
  Rows := nil;
  Sections[0] := MakeSection(Rows, 100);
  Sections[0].IsConstrained := False;
  Sections[1] := MakeSection(Rows, 100);
  TestSections(Sections, Rows, 1000, 900, 100);
end;

{ --- layout_table_test --- }

{ top, right, bottom and left, in 64ths of a pixel }
procedure ExpectBorders(const Id: UnicodeString; Top, Right, Bottom, Left: Double);
var
  Border: TBoxStrut;
begin
  Border := TableBordersOf(TLayoutBox(BoxOf(Id))).TableBorder;
  EXPECT_EQ(LayoutUnit(Top).RawValue, Border.BlockStart.RawValue);
  EXPECT_EQ(LayoutUnit(Right).RawValue, Border.InlineEnd.RawValue);
  EXPECT_EQ(LayoutUnit(Bottom).RawValue, Border.BlockEnd.RawValue);
  EXPECT_EQ(LayoutUnit(Left).RawValue, Border.InlineStart.RawValue);
end;

{ of two borders at the same place only one is drawn; half of it belongs to the table }
procedure CollapsedBorders;
begin
  LoadPage('<style>table { border-collapse: collapse }</style>' +
    '<table id="table1" style="border-top: hidden; border-bottom: 8px solid; border-left: hidden; ' +
    'border-right: 10px solid"><tr><td>A</td><td>B</td></tr></table>' +
    '<table id="table2" style="border: 10px solid"><tr><td style="border: hidden">C</td>' +
    '<td style="border: hidden">D</td></tr></table>' +
    '<table id="table3" style="border: 10px solid">' +
    '<tr><td style="border-top: 15px solid; border-left: 21px solid">E</td>' +
    '<td style="border-right: 25px solid">F</td></tr>' +
    '<tr><td style="border: 30px solid">G</td><td style="border: 40px solid">H</td></tr></table>');
  ExpectBorders('table1', 0, 5, 4, 0);
  ExpectBorders('table2', 0, 0, 0, 0);
  ExpectBorders('table3', 7.5, 20, 20, 15);
end;

{ with very many columns, which must not take long }
procedure CollapsedBordersWithCol;
const
  kColumns = '<colgroup><col span="2000" style="border: 10px solid"><col span="2000" style="border: 20px solid">' +
    '</colgroup><tr>';
begin
  LoadPage('<style>table { border-collapse: collapse }</style><table id="table1" style="border: hidden">' + kColumns +
    '<td colspan="2000">A</td><td colspan="2000">B</td></tr></table>' +
    '<table id="table2" style="border: 10px solid">' + kColumns + '<td colspan="2000" style="border: hidden">C</td>' +
    '<td colspan="2000" style="border: hidden">D</td></tr></table>' +
    '<table id="table3">' + kColumns + '<td colspan="2000" style="border: 12px solid">E</td>' +
    '<td colspan="2000" style="border: 16px solid">F</td></tr></table>');
  ExpectBorders('table1', 0, 0, 0, 0);
  ExpectBorders('table2', 0, 0, 0, 0);
  ExpectBorders('table3', 10, 10, 10, 6);
end;

{ how wide the box with the id onlyTable is }
function TableWidth(const Html: UnicodeString): LongInt;
begin
  LoadPage('<style>#outer { width: 2000000px } table { border-collapse: collapse }</style><div id="outer">' + Html);
  { the table is that far within the page }
  Result := LayoutPage(LayoutView).Box.Children[0].Fragment.Children[0].Fragment.Children[0].Fragment.Children[0]
    .Fragment.Size.Width.ToInt;
end;

{ more than all of it is all of it }
procedure WidthPercentagesExceedHundred;
begin
  EXPECT_EQ(1000000, TableWidth('<table><tr><td width="100%"><div></div></td><td width="60%"><div></div></td></tr>'));
end;

procedure CloseToMaxWidth;
begin
  EXPECT_EQ(999999, TableWidth('<table width="999999px;"><tr><td><div></div></td></tr>'));
end;

procedure ExpectSections(const Expected: string; const Html: UnicodeString);
var
  Children: TTableChildren;
  Found: string;
  I: SizeInt;
begin
  LoadPage(Html);
  Children := TTableChildren.Of_(TLayoutBox(BoxOf('table')));
  Found := '';
  for I := 0 to High(Children.Sections) do
    Found := Found + ' ' + UTF8Encode(Children.Sections[I].Node.TextContent);
  EXPECT_EQ(Expected, Trim(Found));
end;

{ the head comes first and the foot last, wherever they are written }
procedure OutOfOrderHeadFootAndBody;
begin
  ExpectSections('head body foot', '<table id="table"><tfoot><tr><td>foot</td></tr></tfoot>' +
    '<thead><tr><td>head</td></tr></thead><tbody><tr><td>body</td></tr></tbody><table>');
end;

procedure RegisterTests;
const
  kUtils = 'TableLayoutUtilsTest';
  kTable = 'LayoutTableTest';
begin
  TEST(kUtils, 'DistributeColspanAutoPercent', DistributeColspanAutoPercent);
  TEST(kUtils, 'DistributeColspanAutoSizeUnconstrained', DistributeColspanAutoSizeUnconstrained);
  TEST(kUtils, 'DistributeColspanAutoSizeConstrained', DistributeColspanAutoSizeConstrained);
  TEST(kUtils, 'DistributeColspanAutoExactMaxSize', DistributeColspanAutoExactMaxSize);
  TEST(kUtils, 'ComputeGridInlineMinMax', TestComputeGridInlineMinMax);
  TEST(kUtils, 'DistributeRowspanCellToRows', DistributeRowspanCellToRows);
  TEST(kUtils, 'DistributeSectionFixedBlockSizeToRows', DistributeSectionFixedBlockSizeToRows);
  TEST(kUtils, 'DistributeTableBlockSizeToSections', TestDistributeTableBlockSizeToSections);
  TEST(kTable, 'CollapsedBorders', CollapsedBorders);
  TEST(kTable, 'CollapsedBordersWithCol', CollapsedBordersWithCol);
  TEST(kTable, 'WidthPercentagesExceedHundred', WidthPercentagesExceedHundred);
  TEST(kTable, 'CloseToMaxWidth', CloseToMaxWidth);
  TEST(kTable, 'OutOfOrderHeadFootAndBody', OutOfOrderHeadFootAndBody);
end;

end.
