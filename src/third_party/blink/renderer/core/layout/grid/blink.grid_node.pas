{ blink.grid_node - the items of a grid, and what is remembered of them.
  After Chromium 150's third_party/blink/renderer/core/layout/grid/grid_node.*, layout_grid.*,
  subgrid_min_max_sizes_cache.h and part of grid_layout_utils.h. Copyright 2019-2025 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Boxes are not added to or taken from a grid that has been laid out, so nothing has to be forgotten for that. }
unit blink.grid_node;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.layout_geometry, blink.computed_style, blink.layout_object, blink.grid_track_list,
  blink.grid_line_resolver, blink.grid_placement, blink.grid_track_collection, blink.grid_data;

type
  { kept in the box for as long as its style is the same }
  TGridCache = class(TGarbageCollected)
  private
    { the tracks and areas of the style, and where the items are }
    FTemplate: TGridTemplate;
    FPlacement: TGridPlacementData;
    { the tracks for which the sizes hold }
    FSubgridTracks: TGridTrackCollection;
    FSubgridSizes: TMinMaxSizes;
    FHasSubgridSizes: Boolean;
  public
    procedure Trace(Visitor: TVisitor); override;
    { of a subgrid in the direction in which it has tracks of its own. They hold as long as those in the other
      direction are the same }
    procedure SetSubgridSizes(const Sizes: TMinMaxSizes; Data: TGridLayoutData);
    procedure ForgetSubgridSizes;
    function AreSubgridSizesValidFor(Data: TGridLayoutData): Boolean;
    property Template: TGridTemplate read FTemplate;
    { nil if its items have no place yet }
    property Placement: TGridPlacementData read FPlacement;
    property SubgridSizes: TMinMaxSizes read FSubgridSizes;
    property HasSubgridSizes: Boolean read FHasSubgridSizes;
  end;

{ made when it is first asked for }
function GridCacheOf(Grid: TLayoutBox): TGridCache;

{ the items of Grid in their order, each with its place. Boxes with position: absolute are added to OofChildren.
  MustPlaceAgain: a place that is known already does not count. True afterwards if they were placed again }
function ConstructGridItems(Grid: TLayoutBox; LineResolver: TGridLineResolver; var MustPlaceAgain: Boolean;
  out OofChildren: TArray<TLayoutBox>; out HasNestedSubgrid: Boolean): TGridItems;

{ adds the items of the subgrids in it, and of those in them, whose sizes count for the tracks of Grid }
procedure AppendSubgriddedItems(Grid: TLayoutBox; Items: TGridItems);

implementation

uses
  blink.grid_area;

type
  Dir = TGridTrackDirection;

{ --- TGridCache --- }

procedure TGridCache.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FTemplate);
  Visitor.Trace(FPlacement);
  Visitor.Trace(FSubgridTracks);
end;

procedure TGridCache.SetSubgridSizes(const Sizes: TMinMaxSizes; Data: TGridLayoutData);
begin
  FSubgridSizes := Sizes;
  FSubgridTracks := Data.OnlySubgriddedCollection;
  FHasSubgridSizes := True;
end;

procedure TGridCache.ForgetSubgridSizes;
begin
  FHasSubgridSizes := False;
  FSubgridTracks := nil;
end;

function TGridCache.AreSubgridSizesValidFor(Data: TGridLayoutData): Boolean;
begin
  Result := FHasSubgridSizes and Data.OnlySubgriddedCollection.IsSame(FSubgridTracks);
end;

function GridCacheOf(Grid: TLayoutBox): TGridCache;
var
  LayoutGrid: TLayoutGrid;
begin
  { the cache begins empty }
  LayoutGrid := Grid as TLayoutGrid;
  if LayoutGrid.Cache = nil then
    LayoutGrid.Cache := TGridCache.Create;
  Result := TGridCache(LayoutGrid.Cache);
  { a new style: nothing that was known holds }
  if (Result.FTemplate = nil) or (Result.FTemplate.Style <> Grid.Style) then
  begin
    Result.FTemplate := TGridTemplate.Create(Grid.Style);
    Result.FPlacement := nil;
    Result.ForgetSubgridSizes;
  end;
end;

{ --- items --- }

{ RootStyle: of the grid whose tracks are sized. ParentStyle: of the one that the items are in }
function ConstructItems(Grid: TLayoutBox; LineResolver: TGridLineResolver; RootStyle, ParentStyle: TComputedStyle;
  MustConsiderForColumns, MustConsiderForRows: Boolean; var MustPlaceAgain: Boolean;
  out OofChildren: TArray<TLayoutBox>; out HasNestedSubgrid: Boolean): TGridItems;
var
  Cache: TGridCache;
  Child: TLayoutObject;
  Item: TGridItem;
  IsParentSubgrid, MustSort: Boolean;
  Styles: TArray<TComputedStyle>;
  I: LongInt;
begin
  HasNestedSubgrid := False;
  OofChildren := nil;
  Result := TGridItems.Create;
  Cache := GridCacheOf(Grid);
  { with lines from a parent in at least one direction }
  IsParentSubgrid := not LineResolver.HasStandaloneAxis(Dir.kForColumns) or
    not LineResolver.HasStandaloneAxis(Dir.kForRows);

  MustSort := False;
  Child := Grid.FirstChild;
  while Child <> nil do
  begin
    { what is out of the flow takes no place }
    if Child.IsOutOfFlow then
      Insert(TLayoutBox(Child), OofChildren, Length(OofChildren))
    else
    begin
      { a new item knows how it is aligned, but not where it is }
      Item := TGridItem.Create(Child as TLayoutBox, ParentStyle, RootStyle, MustConsiderForColumns,
        MustConsiderForRows);
      Item.IsParentSubgrid := IsParentSubgrid;
      { 0 is the initial value }
      MustSort := MustSort or (Child.Style.Order <> 0);
      HasNestedSubgrid := HasNestedSubgrid or Item.IsSubgrid;
      Result.Add(Item);
    end;
    Child := Child.NextSibling;
  end;
  if MustSort then
    Result.Sort;

  { the places are kept unless the lines are others }
  if MustPlaceAgain or (Cache.FPlacement = nil) or not LineResolver.IsSame(Cache.FPlacement.LineResolver) then
  begin
    MustPlaceAgain := True;
    { all are placed together, as each depends on those before }
    Styles := nil;
    SetLength(Styles, Result.Count);
    for I := 0 to High(Styles) do
      Styles[I] := Result[I].Box.Style;
    Cache.FPlacement := PlaceGridItems(LineResolver, Styles);
  end;
  for I := 0 to Result.Count - 1 do
    Result[I].Position := Cache.FPlacement.ItemPositions[I];
end;

function ConstructGridItems(Grid: TLayoutBox; LineResolver: TGridLineResolver; var MustPlaceAgain: Boolean;
  out OofChildren: TArray<TLayoutBox>; out HasNestedSubgrid: Boolean): TGridItems;
begin
  { only the directions with tracks of its own count here }
  Result := ConstructItems(Grid, LineResolver, Grid.Style, Grid.Style, LineResolver.HasStandaloneAxis(Dir.kForColumns),
    LineResolver.HasStandaloneAxis(Dir.kForRows), MustPlaceAgain, OofChildren, HasNestedSubgrid);
end;

{ from the lines of Subgrid to those of the grid that it is in }
procedure AdjustSubgriddedItemSpan(Subgrid, Item: TGridItem);
var
  Direction: TGridTrackDirection;
  Span: TGridSpan;
  Size: LongInt;
begin
  for Direction := Low(TGridTrackDirection) to High(TGridTrackDirection) do
  begin
    if not Subgrid.Axis[Direction].MustConsiderGridItemsForSizing then
      Continue;
    Span := Item.Span(Direction);
    { counted from the other end of the subgrid }
    if Subgrid.Axis[Direction].IsOppositeDirectionInRootGrid then
    begin
      Size := Subgrid.SpanSize(Direction);
      Span := TGridSpan.TranslatedDefinite(Size - Span.EndLine, Size - Span.StartLine);
    end;
    { the subgrid begins at that line }
    Span.Translate(Subgrid.StartLine(Direction));
    Item.Position.SetSpan(Span, Direction = Dir.kForColumns);
  end;
end;

procedure AppendSubgriddedItems(Grid: TLayoutBox; Items: TGridItems);
var
  Subgrid, Item: TGridItem;
  Subgridded: TGridItems;
  Unused: TArray<TLayoutBox>;
  UnusedFlag, MustPlaceAgain: Boolean;
  I, J: LongInt;
begin
  I := 0;
  { it grows on the way }
  while I < Items.Count do
  begin
    Subgrid := Items[I];
    Inc(I);
    { its items do not count for the tracks of this grid }
    if not Subgrid.Axis[Dir.kForColumns].MustConsiderGridItemsForSizing and
      not Subgrid.Axis[Dir.kForRows].MustConsiderGridItemsForSizing then
      Continue;
    MustPlaceAgain := False;
    { the items again, now seen from the grid around them }
    Subgridded := ConstructItems(Subgrid.Box, GridCacheOf(Subgrid.Box).FPlacement.LineResolver, Grid.Style,
      Subgrid.Box.Style, Subgrid.Axis[Dir.kForColumns].MustConsiderGridItemsForSizing,
      Subgrid.Axis[Dir.kForRows].MustConsiderGridItemsForSizing, MustPlaceAgain, Unused, UnusedFlag);
    Assert(not MustPlaceAgain);
    for J := 0 to Subgridded.Count - 1 do
    begin
      Item := Subgridded[J];
      Item.IsSubgriddedToParentGrid := True;
      { as the grid sees rows and columns }
      if not Subgrid.IsParallelWithRootGrid then
        Item.Position.Transpose;
      AdjustSubgriddedItemSpan(Subgrid, Item);
      { one that is a subgrid itself has its turn later }
      Items.Add(Item);
    end;
  end;
end;

end.
