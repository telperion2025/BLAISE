{ grid_layout_algorithm_unittest - after Chromium 150's
  third_party/blink/renderer/core/layout/grid/grid_layout_algorithm_test.cc. Copyright 2020 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The original stops before the grid is laid out; here its tracks are read from the result, which is the same. Ranges,
  areas and boxes are compared as one text each. The boxes are those directly in the grid, without the letters in them.
  Left out are the three tests of lines between items (GapGeometry). Whole pages are compared with Chromium by
  tools/layout.py. }
unit grid_layout_algorithm_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.heap, blink.layout_unit, blink.writing_mode, blink.layout_geometry,
  blink.layout_object, blink.constraint_space, blink.layout_style, blink.layout_result, blink.block_node,
  blink.grid_area, blink.grid_track_list, blink.grid_track_collection, blink.grid_data, blink.grid_node,
  blink.grid_track_sizing_algorithm, layout_test_page;

{ lays the box with this name out, with this much place }
function LayoutBox(const Id: UnicodeString; const Width, Height: TLayoutUnit): TLayoutResult;
var
  Space: TConstraintSpace;
begin
  Space := TConstraintSpace.Create(TWritingMode.kHorizontalTb, BoxOf(Id).Style.GetWritingDirection, True);
  Space.SetAvailableSize(TLogicalSize.Create(Width, Height));
  Space.SetPercentageSize(TLogicalSize.Create(Width, Height));
  Space.InlineAutoBehavior := TAutoSizeBehavior.kStretchImplicit;
  Result := LayoutBlockNode(BoxOf(Id) as TLayoutBox, Space);
end;

{ the tracks of a grid that has so much place }
function LayoutGrid(const Id: UnicodeString; Width, Height: LongInt): TGridLayoutData;
begin
  Result := LayoutBox(Id, LayoutUnit(Width), LayoutUnit(Height)).AlgorithmData as TGridLayoutData;
end;

{ after LayoutGrid }
function ItemsOf(const Id: UnicodeString; Data: TGridLayoutData): TGridItems;
var
  Grid: TLayoutBox;
  MustPlaceAgain, HasNestedSubgrid: Boolean;
  OofChildren: TArray<TLayoutBox>;
begin
  Grid := BoxOf(Id) as TLayoutBox;
  { it was laid out already, so the places are known }
  MustPlaceAgain := False;
  Result := ConstructGridItems(Grid, GridCacheOf(Grid).Placement.LineResolver, MustPlaceAgain, OofChildren,
    HasNestedSubgrid);
  CacheGridItemsProperties(Data.Tracks[TGridTrackDirection.kForColumns], Result);
  CacheGridItemsProperties(Data.Tracks[TGridTrackDirection.kForRows], Result);
end;

{ the numbers of the items in such tracks }
function ItemsWith(Data: TGridLayoutData; Direction: TGridTrackDirection; Wanted: TTrackSpanProperty): string;
var
  Items: TGridItems;
  I: LongInt;
begin
  Items := ItemsOf('grid', Data);
  Result := '';
  for I := 0 to Items.Count - 1 do
    if Wanted in Items[I].Axis[Direction].SpanProperties then
      Result := Result + I.ToString;
end;

{ the first line and the number of tracks of each range }
function RangesText(Tracks: TGridTrackCollection): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to Tracks.RangeCount - 1 do
    Result := Result + ' ' + Tracks.RangeStartLine(I).ToString + '+' + Tracks.RangeTrackCount(I).ToString;
  Result := Trim(Result);
end;

{ the size of each set, and how much it may grow to }
function SetsText(Tracks: TGridSizingTrackCollection): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to Tracks.SetCount - 1 do
    Result := Result + ' ' + Tracks.GetSetAt(I).BaseSize.ToInt.ToString + '/' +
      Tracks.GetSetAt(I).GrowthLimit.ToInt.ToString;
  Result := Trim(Result);
end;

{ columns and rows of each item, from line to line }
function AreasText(const Id: UnicodeString): string;

  function SpanText(const Span: TGridSpan): string;
  begin
    Result := Span.StartLine.ToString + '-' + Span.EndLine.ToString;
  end;

var
  Areas: TArray<TGridArea>;
  I: LongInt;
begin
  Areas := GridCacheOf(BoxOf(Id) as TLayoutBox).Placement.ItemPositions;
  Result := '';
  for I := 0 to High(Areas) do
    Result := Result + ' ' + SpanText(Areas[I].Columns) + '/' + SpanText(Areas[I].Rows);
  Result := Trim(Result);
end;

{ the tracks as the style names them }
function TracksOf(const Id: UnicodeString; Direction: TGridTrackDirection): TComputedGridTrackList;
begin
  Result := TGridTemplate.Create(BoxOf(Id).Style).TemplateTracks[Direction];
end;

{ each name with its line }
function LinesText(Lines: TNamedGridLines): string;
var
  Name: UnicodeString;
  Line: LongInt;
begin
  Result := '';
  for Name in ['a', 'b', 'c', 'd'] do
    for Line in Lines.Find(Name) do
      Result := Result + ' ' + string(Name) + Line.ToString;
  Result := Trim(Result);
end;

{ the size of the grid in a wide page, and place and size of what is in it }
function ItemsText: string;
var
  Fragment: TPhysicalFragment;
  I: SizeInt;
begin
  Fragment := LayoutBox('grid', LayoutUnit(1000), kIndefiniteSize).Box;
  Result := Fragment.Size.Width.ToString + 'x' + Fragment.Size.Height.ToString + ':';
  for I := 0 to High(Fragment.Children) do
    Result := Result + ' ' + Fragment.Children[I].Offset.Left.ToString + ',' +
      Fragment.Children[I].Offset.Top.ToString + ' ' + Fragment.Children[I].Fragment.Size.Width.ToString + 'x' +
      Fragment.Children[I].Fragment.Size.Height.ToString;
end;

{ the place an item has in rows of a known height, with the gaps between them }
procedure GridLayoutAlgorithmAvailableRowSizes;
var
  Data: TGridLayoutData;
  Unused: TLayoutUnit;
  Text: string;
  I: LongInt;
begin
  LoadPage('<style> #grid1{display: grid; grid-gap: 10px; grid-template-columns: 100px; grid-template-rows: auto ' +
    'auto ' +
    '100px 100px auto 100px}</style><div id="grid1"><div style="grid-row: 1/2; "></div><div style="grid-row: ' +
    '2/4; "></div><div style="grid-row: 3/5; "></div><div style="grid-row: 6/7; "></div><div style="grid-row: ' +
    '4/6; "></div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  Text := '';
  { from the rows, for each of the items }
  for I := 0 to ItemsOf('grid1', Data).Count - 1 do
    Text := Text + ItemsOf('grid1', Data)[I].CalculateAvailableSize(Data.Tracks[TGridTrackDirection.kForRows],
      Unused).ToInt.ToString + ' ';
  EXPECT_EQ('0 110 210 100 110 ', Text);
end;

{ tracks that are the same for all items are one range }
procedure GridLayoutAlgorithmRanges;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid; grid-template-columns: repeat(2, 100px 100px 200px 200px); ' +
    'grid-template-rows: repeat(1000, 100px)}</style><div id="grid1"><div id="cell1">Cell 1</div><div ' +
    'id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div id="cell4">Cell 4</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1 2+1 3+1 4+4', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  { a thousand rows cost no more than two }
  EXPECT_EQ('0+1 1+999', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ as many columns as there is room for }
procedure GridLayoutAlgorithmRangesWithAutoRepeater;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid; grid-template-columns: 5px repeat(auto-fit, 150px) repeat(3, 10px) 10px ' +
    '10px; grid-template-rows: repeat(20, 100px) 10px 10px}</style><div id="grid1"><div id="cell1">Cell ' +
    '1</div><div id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div id="cell4">Cell 4</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1 2+1 3+1 4+1 5+1 6+1', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+19 20+1 21+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ tracks that nobody described, because items are put there }
procedure GridLayoutAlgorithmRangesImplicit;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid} #cell1{grid-column: 1 / 2; grid-row: 1 / 2; width: 50px} ' +
    '#cell2{grid-column: ' +
    '2 / 3; grid-row: 1 / 2; width: 50px} #cell3{grid-column: 1 / 2; grid-row: 2 / 3; width: 50px} ' +
    '#cell4{grid-column: 2 / 5; grid-row: 2 / 3; width: 50px}</style><div id="grid1"><div id="cell1">Cell ' +
    '1</div><div id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div id="cell4">Cell 4</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1 2+2', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ the columns follow from the order of the items }
procedure GridLayoutAlgorithmRangesImplicitAutoColumns;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid} #cell1{grid-row: 1 / 2; width: 50px} #cell2{grid-row: 1 / 2; width: 50px} ' +
    '#cell3{grid-row: 2 / 3; width: 50px} #cell4{grid-row: 2 / 3; width: 50px}</style><div id="grid1"><div ' +
    'id="cell1">Cell 1</div><div id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div id="cell4">Cell ' +
    '4</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ the rows follow from the order of the items }
procedure GridLayoutAlgorithmRangesImplicitAutoRows;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid} #cell1{grid-column: 1 / 2; width: 50px} #cell2{grid-column: 2 / 3; width: ' +
    '50px} #cell3{grid-column: 1 / 2; width: 50px} #cell4{grid-column: 2 / 5; width: 50px}</style><div ' +
    'id="grid1"><div id="cell1">Cell 1</div><div id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div ' +
    'id="cell4">Cell 4</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1 2+2', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ one item has a place, and the others go around it }
procedure GridLayoutAlgorithmRangesImplicitMixed;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid1{display: grid} #cell1{grid-column: 2; grid-row: 1}</style><div id="grid1"><div ' +
    'id="cell1">Cell 1</div><div id="cell2">Cell 2</div><div id="cell3">Cell 3</div><div id="cell4">Cell ' +
    '4</div><div id="cell4">Cell 5</div></div>');
  Data := LayoutGrid('grid1', 100, 100);
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+1 2+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ one has a place, and the others take what is free }
procedure GridLayoutAlgorithmAutoGridPositions;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 400px; height: 400px; grid-template-columns: ' +
    '100px 100px; grid-template-rows: 100px 100px} .grid_item1{display: block; width: 100px; height: 100px; ' +
    'grid-row: 2; grid-column: 2} .grid_item2{display: block; width: 90px; height: 90px} .grid_item3{display: ' +
    'block; width: 80px; height: 80px} .grid_item4{display: block; width: 70px; height: 70px; grid-row: 1; ' +
    'grid-column: 1}</style><div id="wrapper"><div id="grid"><div class="grid_item1">1</div><div ' +
    'class="grid_item2">2</div><div class="grid_item3">3</div><div class="grid_item4">4</div></div></div>');
  LayoutGrid('grid', 500, 500);
  EXPECT_EQ('1-2/1-2 1-2/0-1 0-1/1-2 0-1/0-1',
    AreasText('grid'));
end;

{ with dense, small items fill gaps that were left before }
procedure GridLayoutAlgorithmAutoDense;
begin
  LoadPage('<style> #grid{display: grid; grid-auto-flow: dense; grid-template-columns: repeat(10, 40px); ' +
    'grid-template-rows: repeat(10, 40px)} .item{display: block; font: 40px/1 Ahem; border: 2px solid black; ' +
    'width: 100%; height: 100%} .auto-one{border: 2px solid red} .auto-both{border: 2px solid blue} ' +
    '.a{grid-column: 1 / 3; grid-row: 1 / 3} .b{grid-column: 4 / 8; grid-row: 1 / 4} .c{grid-column: 9 / 11; ' +
    'grid-row: 1 / 2} .d{grid-column: 1 / 3; grid-row: 4 / 6} .e{grid-column: 4 / 6; grid-row: 4 / 5} ' +
    '.f{grid-column: 7 / 10; grid-row: 5 / 6} .g{grid-column: 6 / 7; grid-row: 8 / 9} .h{grid-column: 6 / 8; ' +
    'grid-row-end: span 2} .i{grid-row: 4 / 5; grid-column-end: span 2} .j{grid-column: 6 / 7} ' +
    '.u{grid-column-end: span 5; grid-row-end: span 5} .v{grid-row-end: span 9} .w{grid-column-end: span 2; ' +
    'grid-row-end: span 3} .x{grid-row-end: span 5}</style><div id="wrapper"><div id="grid"><div class="item ' +
    'a">a</div><div class="item b">b</div><div class="item c">c</div><div class="item d">d</div><div ' +
    'class="item e">e</div><div class="item f">f</div><div class="item g">g</div><div class="auto-one item ' +
    'h">h</div><div class="auto-one item i">i</div><div class="auto-one item j">j</div><div class="auto-both ' +
    'item u">u</div><div class="auto-both item v">v</div><div class="auto-both item w">w</div><div ' +
    'class="auto-both item x">x</div><div class="auto-both item y">y</div><div class="auto-both item ' +
    'z">z</div></div></div>');
  LayoutGrid('grid', 500, 500);
  EXPECT_EQ('0-2/0-2 3-7/0-3 8-10/0-1 0-2/3-5 3-5/3-4 6-9/4-5 5-6/7-8 5-7/5-7 5-7/3-4 5-6/4-5 0-5/5-10 9-10/1-10 ' +
    '7-9/1-4 2-3/0-5 7-8/0-1 0-1/2-3',
    AreasText('grid'));
end;

{ lines counted from the end, and a number of tracks before a line }
procedure GridLayoutAlgorithmGridPositions;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid{display: grid; height: 200px; grid-template-columns: 200px; grid-template-rows: repeat(6, ' +
    '1fr)} #item2{grid-row: -2 / 4} #item3{grid-row: span 2 / 7}</style><div id="grid"><div ' +
    'id="item1"></div><div id="item2"></div><div id="item3"></div></div>');
  Data := LayoutGrid('grid', 500, 500);
  EXPECT_EQ('0+1 1+1', RangesText(Data.Tracks[TGridTrackDirection.kForColumns]));
  EXPECT_EQ('0+1 1+2 3+1 4+1 5+1', RangesText(Data.Tracks[TGridTrackDirection.kForRows]));
end;

{ sizes that are known without looking at the items, also in percent }
procedure GridLayoutAlgorithmResolveFixedTrackSizes;
var
  Data: TGridLayoutData;
begin
  LoadPage('<style> #grid{width: 100px; height: 200px; display: grid; grid-template-columns: 25px repeat(3, 20px) ' +
    'minmax(15px, 10%); grid-template-rows: minmax(0px, 100px) 25% repeat(2, minmax(10%, 35px))}</style><div ' +
    'id="grid"></div>');
  Data := LayoutGrid('grid', 100, 100);
  EXPECT_EQ('25/25 60/60 15/15', SetsText(Data.SizingCollection(TGridTrackDirection.kForColumns)));
  EXPECT_EQ('80/100 50/50 70/70', SetsText(Data.SizingCollection(TGridTrackDirection.kForRows)));
end;

{ which items lie in tracks whose size depends on what is in them, or on what is left over }
procedure GridLayoutAlgorithmDetermineGridItemsSpanningIntrinsicOrFlexTracks;
var
  Data: TGridLayoutData;
begin
  { a mixture of such tracks and fixed ones }
  LoadPage('<style> #grid{display: grid; grid-template-columns: repeat(2, min-content 1fr 2px 3px); ' +
    'grid-template-rows: max-content 1fr 50px fit-content(100px)} #item0{grid-column: 4 / 6; grid-row: -3 / -2} ' +
    '#item1{grid-column: 6 / 8; grid-row: -2 / -1} #item2{grid-column: 3 / 5; grid-row: -4 / -3} ' +
    '#item3{grid-column: 8 / 11; grid-row: -5 / -4}</style><div id="grid"><div id="item0"></div><div ' +
    'id="item1"></div><div id="item2"></div><div id="item3"></div></div>');
  Data := LayoutGrid('grid', 100, 100);
  EXPECT_EQ('013', ItemsWith(Data, TGridTrackDirection.kForColumns, TTrackSpanProperty.kHasIntrinsicTrack));
  EXPECT_EQ('1', ItemsWith(Data, TGridTrackDirection.kForColumns, TTrackSpanProperty.kHasFlexibleTrack));
  EXPECT_EQ('123', ItemsWith(Data, TGridTrackDirection.kForRows, TTrackSpanProperty.kHasIntrinsicTrack));
  EXPECT_EQ('2', ItemsWith(Data, TGridTrackDirection.kForRows, TTrackSpanProperty.kHasFlexibleTrack));
end;

{ from here on the finished boxes are compared }
procedure FixedSizePositioning;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 200px; height: 200px; grid-template-columns: ' +
    '100px 100px; grid-template-rows: 100px 100px} .grid_item{width: 100px; height: 100px}</style><div ' +
    'id="wrapper"><div id="grid"><div class="grid_item">1</div><div class="grid_item">2</div><div ' +
    'class="grid_item">3</div><div class="grid_item">4</div></div></div>');
  EXPECT_EQ('200x200: 0,0 100x100 100,0 100x100 0,100 100x100 100,100 100x100',
    ItemsText);
end;

{ rows and columns that are made as they are needed }
procedure FixedSizePositioningAutoRows;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 200px; height: 200px; grid-auto-columns: ' +
    '100px; grid-auto-rows: 100px} .grid_item{width: 100px; height: 100px} .cell2{width: 100px; height: 100px; ' +
    'grid-column: 2}</style><div id="wrapper"><div id="grid"><div class="grid_item">1</div><div ' +
    'class="cell2">2</div><div class="grid_item">3</div><div class="grid_item">4</div></div></div>');
  EXPECT_EQ('200x200: 0,0 100x100 100,0 100x100 0,100 100x100 100,100 100x100',
    ItemsText);
end;

{ the order in the page has nothing to do with the places }
procedure SpecifiedPositionsOutOfOrder;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 400px; height: 400px; grid-template-columns: ' +
    '100px 100px; grid-template-rows: 100px 100px} .grid_item1{display: block; width: 100px; height: 100px; ' +
    'grid-row: 2; grid-column: 2} .grid_item2{display: block; width: 90px; height: 90px; grid-row: 1; ' +
    'grid-column: 1} .grid_item3{display: block; width: 80px; height: 80px; grid-row: 1; grid-column: 2} ' +
    '.grid_item4{display: block; width: 70px; height: 70px; grid-row: 2; grid-column: 1}</style><div ' +
    'id="wrapper"><div id="grid"><div class="grid_item1">1</div><div class="grid_item2">2</div><div ' +
    'class="grid_item3">3</div><div class="grid_item4">4</div></div></div>');
  EXPECT_EQ('400x400: 100,100 100x100 0,0 90x90 100,0 80x80 0,100 70x70',
    ItemsText);
end;

{ a gap between the tracks }
procedure GridWithGap;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 200px; height: 200px; grid-template-columns: ' +
    '100px 100px; grid-template-rows: 100px 100px; grid-gap: 10px} .grid_item{width: 100px; height: ' +
    '100px}</style><div id="wrapper"><div id="grid"><div class="grid_item">1</div><div ' +
    'class="grid_item">2</div><div class="grid_item">3</div><div class="grid_item">4</div></div></div>');
  EXPECT_EQ('200x200: 0,0 100x100 110,0 100x100 0,110 100x100 110,110 100x100',
    ItemsText);
end;

{ a gap in percent of the size of the grid }
procedure GridWithPercentGap;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 100px; height: 50px; grid-column-gap: 50%; ' +
    'grid-row-gap: 75%; grid-template-columns: 100px 200px; grid-template-rows: 100px 100px} ' +
    '.grid-item-odd{width: 100px; height: 100px} .grid-item-even{width: 200px; height: 100px}</style><div ' +
    'id="wrapper"><div id="grid"><div class="grid-item-odd">1</div><div class="grid-item-even">2</div><div ' +
    'class="grid-item-odd">3</div><div class="grid-item-even">4</div></div></div>');
  EXPECT_EQ('100x50: 0,0 100x100 150,0 200x100 0,137.5 100x100 150,137.5 200x100',
    ItemsText);
end;

{ without a height it is as high as its rows and the gap }
procedure AutoSizedGridWithGap;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: auto; height: auto; grid-column-gap: 50px; ' +
    'grid-row-gap: 75px; grid-template-columns: 100px 200px; grid-template-rows: 100px 100px} ' +
    '.grid-item-odd{width: 100px; height: 100px} .grid-item-even{width: 200px; height: 100px}</style><div ' +
    'id="wrapper"><div id="grid"><div class="grid-item-odd">1</div><div class="grid-item-even">2</div><div ' +
    'class="grid-item-odd">3</div><div class="grid-item-even">4</div></div></div>');
  EXPECT_EQ('1000x275: 0,0 100x100 150,0 200x100 0,175 100x100 150,175 200x100',
    ItemsText);
end;

{ a gap in percent of a height that follows from the rows themselves }
procedure AutoSizedGridWithPercentageGap;
begin
  LoadPage('<style> #grid{display: grid; width: auto; height: auto; grid-template-columns: 100px 100px 100px; ' +
    'grid-template-rows: 100px 100px; gap: 5%}</style><div id="wrapper"><div ' +
    'id="grid"><div></div><div></div><div></div><div></div><div></div><div></div></div></div>');
  EXPECT_EQ('1000x200: 0,0 100x100 150,0 100x100 300,0 100x100 0,110 100x100 150,110 100x100 300,110 100x100',
    ItemsText);
end;

{ an item that fills its track does not cover the gap }
procedure ItemsSizeWithGap;
begin
  LoadPage('<style> body{font: 10px/1 Ahem} #grid{display: grid; width: 340px; height: 100px; grid-template-columns: ' +
    '100px 100px 100px; grid-template-rows: 100px; column-gap: 20px} .grid_item{width: 100%; height: 100%} ' +
    '#cell1{grid-row: 1 / 2; grid-column: 1 / 2} #cell2{grid-row: 1 / 2; grid-column: 2 / 3} #cell3{grid-row: 1 ' +
    '/ 2; grid-column: 3 / 4}</style><div id="wrapper"><div id="grid"><div class="grid_item" ' +
    'id="cell1">1</div><div class="grid_item" id="cell2">3</div><div class="grid_item" ' +
    'id="cell3">5</div></div></div>');
  EXPECT_EQ('340x100: 0,0 100x100 120,0 100x100 240,0 100x100',
    ItemsText);
end;

{ items that are taken out of the grid can still be placed at its lines }
procedure PositionedOutOfFlowItems;
begin
  LoadPage('<style> #grid{display: grid; grid: 100px 100px 100px / 100px 100px 100px; width: 300px; height: auto; ' +
    'padding: 5px; border: 5px solid black; position: relative} .absolute{position: absolute; width: 50px; ' +
    'height: 50px} .item{} #firstItem{grid-column-start: 2; grid-column-end: 3; grid-row-start: 2; ' +
    'grid-row-end: 3; align-self: center; justify-self: end} #secondItem{grid-column-start: auto; ' +
    'grid-column-end: 2; grid-row-start: 3; grid-row-end: auto; bottom: 30px} #thirdItem{left: 200px} ' +
    '#fourthItem{grid-column-start: 5; grid-column-end: 6} #fifthItem{grid-column-start: auto; grid-column-end: ' +
    '1; grid-row-start: 2; grid-row-end: 3} #sixthItem{grid-column-start: 4; grid-column-end: auto; ' +
    'grid-row-start: 2; grid-row-end: 3} #seventhItem{grid-column: -5 / 1; grid-row: 3 / -1} ' +
    '.descendant{grid-column: 3; grid-row: 3} #positioned{left: 0; top: 0}</style><div id="wrapper"><div ' +
    'id="grid"><div class="absolute" id="firstItem"></div><div class="absolute" id="secondItem"></div><div ' +
    'class="absolute" id="thirdItem"></div><div class="absolute" id="fourthItem"></div><div class="absolute" ' +
    'id="fifthItem"></div><div class="absolute" id="sixthItem"></div><div class="absolute" ' +
    'id="seventhItem"></div><div class="item"><div class="absolute descendant"></div></div><div ' +
    'class="item"><div class="absolute descendant" id="positioned"></div></div><div class="item"></div><div ' +
    'class="item"></div><div class="item"></div><div class="item"></div><div class="item"></div><div ' +
    'class="item"></div><div class="item"></div></div></div>');
  EXPECT_EQ('320x320: 10,10 100x100 110,10 100x100 210,10 100x100 10,110 100x100 110,110 100x100 210,110 100x100 ' +
    '10,210 ' +
    '100x100 110,210 100x100 210,210 100x100 10,10 50x50 210,210 50x50 160,135 50x50 5,235 50x50 205,5 50x50 ' +
    '5,5 50x50 5,110 50x50 310,110 50x50 5,210 50x50',
    ItemsText);
end;

{ a grid in a grid can use the tracks of the outer one }
procedure NGGridAxisType;
begin
  LoadPage('<style> #grid{display: grid} #subgrid{grid-template-columns: subgrid; grid-template-rows: subgrid ' +
    '[a]}</style><div id="grid"><div id="subgrid"></div></div>');
  EXPECT_FALSE(TracksOf('grid', TGridTrackDirection.kForColumns).IsSubgridded);
  EXPECT_FALSE(TracksOf('grid', TGridTrackDirection.kForRows).IsSubgridded);
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForColumns).IsSubgridded);
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForRows).IsSubgridded);
end;

{ names for the lines that it takes over }
procedure SubgridLineNameList;
begin
  LoadPage('<style> #grid{display: grid} #subgrid{grid-template-columns: subgrid; grid-template-rows: subgrid [a] ' +
    '[b] ' +
    '[c]}</style><div id="grid"><div id="subgrid"></div></div>');
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForColumns).IsSubgridded);
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForRows).IsSubgridded);
  EXPECT_EQ(0, TracksOf('subgrid', TGridTrackDirection.kForColumns).NamedLines.Count);
  EXPECT_EQ('a0 b1 c2', LinesText(TracksOf('subgrid', TGridTrackDirection.kForRows).NamedLines));
end;

{ names that are repeated, a certain number of times or as often as they fit }
procedure SubgridLineNameListWithRepeaters;
begin
  LoadPage('<style> #grid{display: grid} #subgrid{grid-template-columns: subgrid [a] repeat(auto-fill, [b] [c]) [d]; ' +
    'grid-template-rows: subgrid [a] repeat(2, [b] [c]) [d]}</style><div id="grid"><div ' +
    'id="subgrid"></div></div>');
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForColumns).IsSubgridded);
  EXPECT_TRUE(TracksOf('subgrid', TGridTrackDirection.kForRows).IsSubgridded);
  EXPECT_EQ('a0 d2', LinesText(TracksOf('subgrid', TGridTrackDirection.kForColumns).NamedLines));
  EXPECT_EQ('b0 c1', LinesText(TracksOf('subgrid', TGridTrackDirection.kForColumns).AutoRepeatNamedLines));
  EXPECT_EQ('a0 b1 b3 c2 c4 d5', LinesText(TracksOf('subgrid', TGridTrackDirection.kForRows).NamedLines));
end;

procedure RegisterTests;
begin
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmAvailableRowSizes', GridLayoutAlgorithmAvailableRowSizes);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRanges', GridLayoutAlgorithmRanges);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRangesWithAutoRepeater',
    GridLayoutAlgorithmRangesWithAutoRepeater);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRangesImplicit', GridLayoutAlgorithmRangesImplicit);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRangesImplicitAutoColumns',
    GridLayoutAlgorithmRangesImplicitAutoColumns);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRangesImplicitAutoRows',
    GridLayoutAlgorithmRangesImplicitAutoRows);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmRangesImplicitMixed', GridLayoutAlgorithmRangesImplicitMixed);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmAutoGridPositions', GridLayoutAlgorithmAutoGridPositions);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmAutoDense', GridLayoutAlgorithmAutoDense);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmGridPositions', GridLayoutAlgorithmGridPositions);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmResolveFixedTrackSizes',
    GridLayoutAlgorithmResolveFixedTrackSizes);
  TEST('GridLayoutAlgorithmTest', 'GridLayoutAlgorithmDetermineGridItemsSpanningIntrinsicOrFlexTracks',
    GridLayoutAlgorithmDetermineGridItemsSpanningIntrinsicOrFlexTracks);
  TEST('GridLayoutAlgorithmTest', 'FixedSizePositioning', FixedSizePositioning);
  TEST('GridLayoutAlgorithmTest', 'FixedSizePositioningAutoRows', FixedSizePositioningAutoRows);
  TEST('GridLayoutAlgorithmTest', 'SpecifiedPositionsOutOfOrder', SpecifiedPositionsOutOfOrder);
  TEST('GridLayoutAlgorithmTest', 'GridWithGap', GridWithGap);
  TEST('GridLayoutAlgorithmTest', 'GridWithPercentGap', GridWithPercentGap);
  TEST('GridLayoutAlgorithmTest', 'AutoSizedGridWithGap', AutoSizedGridWithGap);
  TEST('GridLayoutAlgorithmTest', 'AutoSizedGridWithPercentageGap', AutoSizedGridWithPercentageGap);
  TEST('GridLayoutAlgorithmTest', 'ItemsSizeWithGap', ItemsSizeWithGap);
  TEST('GridLayoutAlgorithmTest', 'PositionedOutOfFlowItems', PositionedOutOfFlowItems);
  TEST('GridLayoutAlgorithmTest', 'NGGridAxisType', NGGridAxisType);
  TEST('GridLayoutAlgorithmTest', 'SubgridLineNameList', SubgridLineNameList);
  TEST('GridLayoutAlgorithmTest', 'SubgridLineNameListWithRepeaters', SubgridLineNameListWithRepeaters);
end;

end.
