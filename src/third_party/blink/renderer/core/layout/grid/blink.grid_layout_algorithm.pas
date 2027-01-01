{ blink.grid_layout_algorithm - lays out grids. After Chromium 150's
  third_party/blink/renderer/core/layout/grid/grid_layout_algorithm.* and parts of grid_layout_utils.* and grid_node.cc.
  Copyright 2020-2025 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A subgrid has the tracks of the grid that it is in, and its items count for the sizes of those. So a grid with all
  subgrids in it is a tree, and the sizes of all are worked out together, by an algorithm for each of them.

  What is different here:
  - A grid is never split among columns or pages.
  - No scrollbars.
  - Lines between the tracks (row-rule, column-rule) are not known yet.
  - A grid without items is not made higher for editing. }
unit blink.grid_layout_algorithm;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.heap, blink.layout_unit, blink.optional, blink.computed_style, blink.layout_geometry, blink.layout_object,
  blink.constraint_space, blink.layout_result, blink.length_utils, blink.block_node, blink.grid_area,
  blink.grid_track_list, blink.grid_line_resolver, blink.grid_track_collection, blink.grid_data,
  blink.grid_track_sizing_algorithm;

type
  TGridTrackDirections = set of TGridTrackDirection;

  TGridLayoutAlgorithm = class(TLayoutAlgorithm)
  private type
    { what is to be done with a subgrid: the algorithm for it, its part of the tree, and itself as an item }
    TSubgridProc = procedure(Algorithm: TGridLayoutAlgorithm; const Subtree: TGridSizingSubtree;
      const Subgrid: TSubgriddedItem) is nested;
  private
    { what tracks can fill. Min and Max are its limits where it is not known }
    FAvailableSize, FMinAvailableSize, FMaxAvailableSize: TLogicalSize;
    { with contain: size }
    FContainIntrinsicBlockSize: TOptionalUnit;

    { once the height is known all three are the same }
    procedure SetAvailableBlockSize(const BlockSize: TLayoutUnit);
    { the height with contain: size, or with nothing in the grid }
    function ComputeIntrinsicBlockSizeIgnoringChildren: TLayoutUnit;
    { how often repeat(auto-fill) is repeated }
    function ComputeAutomaticRepetitions(const SubgridSpan: TGridSpan; Direction: TGridTrackDirection): LongInt;
    { nil for a grid that is no subgrid }
    function BuildGridLineResolver(const SubgridArea: TGridArea; Parent: TGridLineResolver): TGridLineResolver;

    { divides the tracks into ranges by the items, without sizes }
    procedure BuildSizingCollection(LineResolver: TGridLineResolver; Items: TGridItems; Data: TGridLayoutData;
      Direction: TGridTrackDirection);
    { gives the tracks their first sizes, or takes those of the parent }
    procedure InitializeTrackCollection(const Subgrid: TSubgriddedItem; Data: TGridLayoutData;
      Direction: TGridTrackDirection);
    function CreateSubgridTrackCollection(const Subgrid: TSubgriddedItem; Direction: TGridTrackDirection):
      TGridTrackCollection;
    { the baselines of the parent as they are seen from the subgrid }
    function CreateSubgridBaselines(const Subgrid: TSubgriddedItem; Direction: TGridTrackDirection;
      ParentBaselines: TGridTrackBaselines): TGridTrackBaselines;
    { adds this grid to the tree, and all that are in it }
    procedure BuildSizingSubtree(LineResolver: TGridLineResolver; Tree: TGridSizingTree; const Subgrid: TSubgriddedItem;
      MustPlaceAgain, IgnoreChildren: Boolean; out OofChildren: TArray<TLayoutBox>);
    function BuildSizingTree(IgnoreChildren: Boolean; out OofChildren: TArray<TLayoutBox>): TGridSizingTree;
    { calls Proc for each subgrid that is directly in this grid }
    procedure ForEachSubgrid(const Subtree: TGridSizingSubtree; Proc: TSubgridProc;
      MayComputeMinMaxSizes: Boolean = True);

    { begins with the sizes that do not depend on any item }
    procedure InitializeTrackSizes(const Subtree: TGridSizingSubtree; const Subgrid: TSubgriddedItem;
      Directions: TGridTrackDirections);
    procedure InitializeTree(Tree: TGridSizingTree; Directions: TGridTrackDirections);
    { one direction of one grid }
    procedure ComputeUsedTrackSizes(const Subtree: TGridSizingSubtree; Direction: TGridTrackDirection;
      Constraint: TSizingConstraint);
    { NeedsAdditionalPass: nil if nobody asks }
    procedure CompleteTrackSizing(const Subtree: TGridSizingSubtree; const Subgrid: TSubgriddedItem;
      Direction: TGridTrackDirection; Constraint: TSizingConstraint; NeedsAdditionalPass: PBoolean);
    procedure CompleteTree(Tree: TGridSizingTree; Direction: TGridTrackDirection; Constraint: TSizingConstraint;
      NeedsAdditionalPass: PBoolean = nil);
    { lays out the items to find where their baselines are }
    procedure ComputeGridItemBaselines(LayoutTree: TGridLayoutTree; const Subtree: TGridSizingSubtree;
      Direction: TGridTrackDirection; IsTrackSizing: Boolean);
    { with both directions once all sizes are known }
    procedure ComputeBaselineAlignment(LayoutTree: TGridLayoutTree; const Subtree: TGridSizingSubtree;
      const Subgrid: TSubgriddedItem; Directions: TGridTrackDirections);
    { how much an item asks for, with its margins }
    function ContributionSizeForGridItem(const Subtree: TGridSizingSubtree; Kind: TGridItemContributionType;
      Direction: TGridTrackDirection; Item: TGridItem): TLayoutUnit;
    { min-content or max-content of a subgrid }
    function ComputeSubgridIntrinsicSize(const Subtree: TGridSizingSubtree; Direction: TGridTrackDirection;
      Constraint: TSizingConstraint): TLayoutUnit;

    { FixedSize: what the item must have, or kIndefiniteSize }
    function CreateSpace(Item: TGridItem; const AreaSize, FixedSize: TLogicalSize; LayoutSubtree: TGridLayoutSubtree):
      TConstraintSpace;
    { when the tracks are known }
    function CreateSpaceForLayout(const Item: TSubgriddedItem; LayoutSubtree: TGridLayoutSubtree;
      out Area: TLogicalRect): TConstraintSpace;
    { FixedInlineSize: along its own lines, or kIndefiniteSize }
    function CreateSpaceForMeasure(const Item: TSubgriddedItem; Direction: TGridTrackDirection;
      const FixedInlineSize: TLayoutUnit): TConstraintSpace;

    { finds the items and all tracks of this grid }
    function ComputeGridGeometry(out Items: TGridItems; out IntrinsicBlockSize: TLayoutUnit;
      out OofChildren: TArray<TLayoutBox>): TGridLayoutSubtree;
    procedure PlaceItems(Items: TGridItems; LayoutSubtree: TGridLayoutSubtree);
    { those with position: absolute, whose place may be an area too }
    procedure PlaceOutOfFlowItems(Data: TGridLayoutData; const BlockSize: TLayoutUnit;
      const OofChildren: TArray<TLayoutBox>);
  public
    constructor Create(ABox: TLayoutBox; ASpace: TConstraintSpace; const AGeometry: TFragmentGeometry); override;
    function Layout: TLayoutResult; override;
    function ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult; override;
  end;

implementation

uses
  blink.length, blink.writing_mode, blink.css_value_keywords, blink.layout_style, blink.baseline_utils,
  blink.grid_node, blink.grid_layout_utils;

type
  Dir = TGridTrackDirection;

const
  kBothDirections = [Dir.kForColumns, Dir.kForRows];

{ --- subgrids --- }

{ in the lines of the grid that the subgrid is in, but with its own directions }
function SubgriddedAreaInParent(const Subgrid: TSubgriddedItem): TGridArea;
begin
  Result := TGridArea.Create(TGridSpan.Indefinite, TGridSpan.Indefinite);
  { the grid at the top is no subgrid }
  if not Subgrid.IsSubgrid then
    Exit;
  { only where the lines come from the parent }
  if Subgrid.Item.Axis[Dir.kForColumns].HasSubgriddedAxis then
    Result.Columns := Subgrid.Item.Position.Columns;
  if Subgrid.Item.Axis[Dir.kForRows].HasSubgriddedAxis then
    Result.Rows := Subgrid.Item.Position.Rows;
  { rows of the parent are columns of the subgrid }
  if not Subgrid.Item.IsParallelWithRootGrid then
    Result.Transpose;
end;

{ --- the size of a subgrid in the direction in which it has tracks of its own }

function SubgridMinMaxSizes(Box: TLayoutBox; const Subtree: TGridSizingSubtree; Space: TConstraintSpace):
  TMinMaxSizesResult;
var
  Cache: TGridCache;
  Algorithm: TGridLayoutAlgorithm;
  Sizes: TMinMaxSizes;
begin
  { kept as long as the tracks from the parent are the same }
  Cache := GridCacheOf(Box);
  if not Cache.HasSubgridSizes then
  begin
    Algorithm := TGridLayoutAlgorithm.Create(Box, Space, CalculateInitialFragmentGeometry(Space, Box, True));
    Sizes.MinSize := Algorithm.ComputeSubgridIntrinsicSize(Subtree, Dir.kForColumns, TSizingConstraint.kMinContent);
    Sizes.MaxSize := Algorithm.ComputeSubgridIntrinsicSize(Subtree, Dir.kForColumns, TSizingConstraint.kMaxContent);
    Cache.SetSubgridSizes(Sizes, Subtree.LayoutData);
  end;
  Result := TMinMaxSizesResult.Create(Cache.SubgridSizes);
end;

function SubgridIntrinsicBlockSize(Box: TLayoutBox; const Subtree: TGridSizingSubtree; Space: TConstraintSpace):
  TLayoutUnit;
var
  Cache: TGridCache;
  Algorithm: TGridLayoutAlgorithm;
begin
  Cache := GridCacheOf(Box);
  if not Cache.HasSubgridSizes then
  begin
    { the same for the height, where both are one number }
    Algorithm := TGridLayoutAlgorithm.Create(Box, Space, CalculateInitialFragmentGeometry(Space, Box, True));
    Cache.SetSubgridSizes(TMinMaxSizes.Create(Algorithm.ComputeSubgridIntrinsicSize(Subtree, Dir.kForRows,
      TSizingConstraint.kMaxContent)), Subtree.LayoutData);
  end;
  Result := Cache.SubgridSizes.MaxSize;
end;

{ Subtree: that of the subgrid. None if its min-content and max-content cannot be known yet }
function InitialGeometryForSubgrid(Subgrid: TGridItem; Space: TConstraintSpace; const Subtree: TGridSizingSubtree):
  TFragmentGeometry;
var
  NeedsSizes: Boolean;

  function SizesOfTracks(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := SubgridMinMaxSizes(Subgrid.Box, Subtree, Space);
  end;

  { somebody asked for the size of the content, which is not known here }
  function NoteThatSizesAreNeeded(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    NeedsSizes := True;
    Result := TMinMaxSizesResult.Create(Default(TMinMaxSizes));
  end;

begin
  { it has columns of its own, so its width may go by them }
  if not Subgrid.Axis[Subgrid.RelativeDirectionInSubgrid(Dir.kForColumns)].HasSubgriddedAxis and
    not Subtree.IsNull then
    Exit(CalculateInitialFragmentGeometry(Space, Subgrid.Box, SizesOfTracks));
  { tries without, and only if the width depends on the content it is left open }
  NeedsSizes := False;
  Result := CalculateInitialFragmentGeometry(Space, Subgrid.Box, NoteThatSizesAreNeeded);
  if NeedsSizes then
    Result := CalculateInitialFragmentGeometry(Space, Subgrid.Box, True);
end;

{ the sizes that subgrids remember do not hold if their other tracks have changed, or those of a subgrid in them.
  True if that is so }
function ForgetInvalidSubgridSizes(Box: TLayoutBox; const Subtree: TGridSizingSubtree;
  Direction: TGridTrackDirection): Boolean;
var
  Next: TGridSizingSubtree;
  Items: TGridItems;
  Cache: TGridCache;
  I: LongInt;
begin
  Result := False;
  { first those that are in it }
  Next := Subtree.FirstChild;
  if not Next.IsNull then
  begin
    Items := Subtree.Items;
    for I := 0 to Items.OwnCount - 1 do
      if Items[I].IsSubgrid then
      begin
        if ForgetInvalidSubgridSizes(Items[I].Box, Next, Items[I].RelativeDirectionInSubgrid(Direction)) then
          Result := True;
        Next := Next.NextSibling;
      end;
  end;
  { only one with tracks in one direction and none in the other remembers sizes }
  if not Subtree.LayoutData.IsSubgridWithStandaloneAxis(Direction) then
    Exit;
  Cache := GridCacheOf(Box);
  if not Result then
    Result := Cache.HasSubgridSizes and not Cache.AreSubgridSizesValidFor(Subtree.LayoutData);
  if Result then
    Cache.ForgetSubgridSizes;
end;

{ tracks of the grid must have room for what a subgrid adds at its edges, even if it has no items there }
procedure AccommodateSubgridExtraMargins(const Subtree: TGridSizingSubtree; Tracks: TGridSizingTrackCollection);

  { a track with a fixed size does not grow for it }
  procedure Accommodate(const ExtraMargin: TLayoutUnit; SetIndex: LongInt);
  var
    Current: PGridSet;
  begin
    Current := Tracks.GetSetAt(SetIndex);
    if Current^.TrackSize.HasIntrinsicMin and (Current^.BaseSize < ExtraMargin) then
      Current^.IncreaseBaseSize(ExtraMargin);
  end;

var
  Items: TGridItems;
  Item: TGridItem;
  SubgridTracks: TGridTrackCollection;
  StartMargin, EndMargin, Swap: TLayoutUnit;
  Sets: TGridItemIndices;
  I: LongInt;
begin
  Items := Subtree.Items;
  for I := 0 to Items.Count - 1 do
  begin
    Item := Items[I];
    { only subgrids over tracks that go by their content }
    if not Item.Axis[Tracks.Direction].MustConsiderGridItemsForSizing or
      not (TTrackSpanProperty.kHasIntrinsicTrack in Item.Axis[Tracks.Direction].SpanProperties) then
      Continue;
    SubgridTracks := Subtree.SubtreeOf(Item).LayoutData.Tracks[Item.RelativeDirectionInSubgrid(Tracks.Direction)];
    StartMargin := SubgridTracks.StartExtraMargin;
    EndMargin := SubgridTracks.EndExtraMargin;
    { seen from the parent the two ends are the other way round }
    if Item.Axis[Tracks.Direction].IsOppositeDirectionInRootGrid then
    begin
      Swap := StartMargin;
      StartMargin := EndMargin;
      EndMargin := Swap;
    end;
    Sets := Item.Axis[Tracks.Direction].SetIndices;
    { one set has to hold both, two have one each }
    if Sets.First < Sets.Last - 1 then
    begin
      Accommodate(StartMargin, Sets.First);
      Accommodate(EndMargin, Sets.Last - 1);
    end
    else
      Accommodate(StartMargin + EndMargin, Sets.First);
  end;
end;

{ how far the subgrid's edge and gaps move the baseline of an item }
function GetExtraMarginForBaseline(const Margins: TBoxStrut; const Item: TSubgriddedItem;
  Direction: TGridTrackDirection; Mode: TWritingMode): TLayoutUnit;
var
  Tracks: TGridTrackCollection;
  Sets: TGridItemIndices;
begin
  Tracks := Item.Tracks(Direction, Mode);
  Sets := Item.Item.Axis[Tracks.Direction].SetIndices;
  if Item.Item.Axis[Direction].BaselineGroup = TBaselineGroup.kMajor then
    Result := Tracks.StartExtraMargin(Sets.First)
  else
    Result := Tracks.EndExtraMargin(Sets.Last);
  { the margin on the side that the baseline is measured from }
  if Item.Item.Axis[Direction].IsLastBaselineSpecified then
    Result := Result + Margins.BlockEnd
  else
    Result := Result + Margins.BlockStart;
end;

{ --- TGridLayoutAlgorithm --- }

constructor TGridLayoutAlgorithm.Create(ABox: TLayoutBox; ASpace: TConstraintSpace;
  const AGeometry: TFragmentGeometry);
begin
  inherited;
  FAvailableSize := ChildAvailableSize;
  FMinAvailableSize := FAvailableSize;
  FMaxAvailableSize := FAvailableSize;
  { a height that is not known may still have limits }
  ComputeAvailableSizes(Box, Space, BorderPadding, FAvailableSize, FMinAvailableSize, FMaxAvailableSize);
  { with contain: size the height is known before }
  if (FAvailableSize.BlockSize = kIndefiniteSize) and Box.ShouldApplyBlockSizeContainment then
  begin
    FContainIntrinsicBlockSize := ComputeIntrinsicBlockSizeIgnoringChildren;
    SetAvailableBlockSize(ComputeBlockSizeForFragment(Space, Box, BorderPadding, FContainIntrinsicBlockSize.Value,
      Builder.Size.InlineSize));
  end;
end;

procedure TGridLayoutAlgorithm.SetAvailableBlockSize(const BlockSize: TLayoutUnit);
begin
  FAvailableSize.BlockSize := (BlockSize - BorderPadding.BlockSum).ClampNegativeToZero;
  FMinAvailableSize.BlockSize := FAvailableSize.BlockSize;
  FMaxAvailableSize.BlockSize := FAvailableSize.BlockSize;
end;

function TGridLayoutAlgorithm.ComputeIntrinsicBlockSizeIgnoringChildren: TLayoutUnit;
var
  Tree: TGridSizingTree;
  Unused: TArray<TLayoutBox>;
begin
  { contain-intrinsic-size says it }
  Result := IntrinsicContentSizeByContainment(Box, False);
  if Result = kIndefiniteSize then
  begin
    { the tracks still count }
    Tree := BuildSizingTree(True, Unused);
    InitializeTree(Tree, [Dir.kForRows]);
    CompleteTree(Tree, Dir.kForRows, TSizingConstraint.kLayout);
    Result := Tree.LayoutData.Tracks[Dir.kForRows].CalculateSetSpanSize;
  end;
  Result := Result + BorderPadding.BlockSum;
end;

{ --- the tree of the grid and its subgrids --- }

function TGridLayoutAlgorithm.ComputeAutomaticRepetitions(const SubgridSpan: TGridSpan;
  Direction: TGridTrackDirection): LongInt;
var
  Tracks: TGridTrackList;
  Gutter: TLayoutUnit;
begin
  { only templates with auto-fill or auto-fit need it }
  Tracks := GridCacheOf(Box).Template.TemplateTracks[Direction].Tracks;
  if not Tracks.HasAutoRepeater then
    Exit(0);
  { in a subgrid the names of lines are repeated, as often as it has room for them }
  if Tracks.IsSubgridded then
  begin
    if SubgridSpan.IsIndefinite then
      Exit(0);
    Exit(CalculateAutomaticRepetitionsForSubgrid(Tracks, SubgridSpan.SpanSize));
  end;
  { gaps count as well }
  Gutter := CalculateGutterSize(Style, FAvailableSize, Direction, LayoutUnit(0));
  if Direction = Dir.kForColumns then
    Result := CalculateAutomaticRepetitions(Tracks, Gutter, FAvailableSize.InlineSize, FMinAvailableSize.InlineSize,
      FMaxAvailableSize.InlineSize)
  else
    Result := CalculateAutomaticRepetitions(Tracks, Gutter, FAvailableSize.BlockSize, FMinAvailableSize.BlockSize,
      FMaxAvailableSize.BlockSize);
end;

function TGridLayoutAlgorithm.BuildGridLineResolver(const SubgridArea: TGridArea; Parent: TGridLineResolver):
  TGridLineResolver;
var
  Columns, Rows: LongInt;
begin
  Columns := ComputeAutomaticRepetitions(SubgridArea.Columns, Dir.kForColumns);
  Rows := ComputeAutomaticRepetitions(SubgridArea.Rows, Dir.kForRows);
  if Parent <> nil then
    Result := TGridLineResolver.CreateForSubgrid(GridCacheOf(Box).Template, Parent, SubgridArea, Columns, Rows)
  else
    Result := TGridLineResolver.Create(GridCacheOf(Box).Template, Columns, Rows);
end;

procedure TGridLayoutAlgorithm.BuildSizingCollection(LineResolver: TGridLineResolver; Items: TGridItems;
  Data: TGridLayoutData; Direction: TGridTrackDirection);
var
  Cache: TGridCache;
  StartOffset, I: LongInt;
  Ranges: TGridRangeBuilder;
  Axis: PGridItemAxis;
  MustCreateBaselines: Boolean;
begin
  { lines before the first one move all others }
  Cache := GridCacheOf(Box);
  StartOffset := 0;
  if Cache.Placement <> nil then
    StartOffset := Cache.Placement.StartOffset[Direction];
  MustCreateBaselines := False;
  Ranges := TGridRangeBuilder.Create(Cache.Template, Direction, LineResolver.AutoRepetitions(Direction), StartOffset);
  try
    { each item begins and ends a range }
    for I := 0 to Items.Count - 1 do
    begin
      Axis := @Items[I].Axis[Direction];
      { baselines are only kept if an item asks for them }
      if Axis^.IsConsideredForSizing and Axis^.IsBaselineSpecified then
        MustCreateBaselines := True;
      if Items[I].MustCachePlacementIndices(Direction) then
        Ranges.EnsureTrackCoverage(Items[I].StartLine(Direction), Items[I].SpanSize(Direction),
          @Axis^.RangeIndices.First, @Axis^.RangeIndices.Last);
    end;
    { the numbers of the ranges go into the items }
    Data.SetTrackCollection(TGridSizingTrackCollection.Create(Ranges.FinalizeRanges, Direction));
  finally
    Ranges.Free;
  end;
  if MustCreateBaselines then
    Data.Baselines[Direction] := TGridTrackBaselines.Create;
end;

function TGridLayoutAlgorithm.CreateSubgridTrackCollection(const Subgrid: TSubgriddedItem;
  Direction: TGridTrackDirection): TGridTrackCollection;
var
  InParent: TGridTrackDirection;
  Tracks: TGridTrackCollection;
  Ranges: TGridItemIndices;
begin
  { the direction in the parent, and there the ranges that the subgrid is in }
  InParent := Subgrid.Item.RelativeDirectionInSubgrid(Direction);
  Tracks := Subgrid.ParentData.Tracks[InParent];
  Ranges := Subgrid.Item.Axis[InParent].RangeIndices;
  Result := Tracks.CreateSubgridTrackCollection(Ranges.First, Ranges.Last, CalculateGutterSize(Style, FAvailableSize,
    Direction, Tracks.GutterSize), ComputeMarginsForSelf(Space, Style), BorderPadding, Direction,
    Subgrid.Item.Axis[InParent].IsOppositeDirectionInRootGrid);
end;

function TGridLayoutAlgorithm.CreateSubgridBaselines(const Subgrid: TSubgriddedItem; Direction: TGridTrackDirection;
  ParentBaselines: TGridTrackBaselines): TGridTrackBaselines;
var
  InParent: TGridTrackDirection;
  Tracks: TGridTrackCollection;
  Ranges: TGridItemIndices;
begin
  InParent := Subgrid.Item.RelativeDirectionInSubgrid(Direction);
  Tracks := Subgrid.ParentData.Tracks[InParent];
  Ranges := Subgrid.Item.Axis[InParent].RangeIndices;
  Result := Tracks.CreateSubgridBaselines(Ranges.First, Ranges.Last, CalculateGutterSize(Style, FAvailableSize,
    Direction, Tracks.GutterSize), ComputeMarginsForSelf(Space, Style), BorderPadding, Direction,
    Subgrid.Item.Axis[InParent].IsOppositeDirectionInRootGrid, ParentBaselines);
end;

procedure TGridLayoutAlgorithm.InitializeTrackCollection(const Subgrid: TSubgriddedItem; Data: TGridLayoutData;
  Direction: TGridTrackDirection);
var
  Template: TGridTemplate;
  Available: TLayoutUnit;
begin
  if Data.HasSubgriddedAxis(Direction) then
  begin
    Data.SetTrackCollection(CreateSubgridTrackCollection(Subgrid, Direction));
    Exit;
  end;
  { its own tracks: from the template, and for those outside it from grid-auto-rows and the like }
  Template := GridCacheOf(Box).Template;
  if Direction = Dir.kForColumns then
    Available := FAvailableSize.InlineSize
  else
    Available := FAvailableSize.BlockSize;
  Data.SizingCollection(Direction).BuildSets(Template.TemplateTracks[Direction].Tracks, Template.AutoTracks[Direction],
    Available, CalculateGutterSize(Style, FAvailableSize, Direction, LayoutUnit(0)));
end;

procedure TGridLayoutAlgorithm.BuildSizingSubtree(LineResolver: TGridLineResolver; Tree: TGridSizingTree;
  const Subgrid: TSubgriddedItem; MustPlaceAgain, IgnoreChildren: Boolean; out OofChildren: TArray<TLayoutBox>);
var
  Items: TGridItems;
  Data: TGridLayoutData;
  HasNestedSubgrid: Boolean;
  Area: TGridArea;
  IsStandalone: array [TGridTrackDirection] of Boolean;
  Direction: TGridTrackDirection;
  I: LongInt;
  Nested: TSubgriddedItem;
  NestedSpace: TConstraintSpace;
  Algorithm: TGridLayoutAlgorithm;
  UnusedArea: TLogicalRect;
  Unused: TArray<TLayoutBox>;
begin
  Tree.AddGrid(Box);
  Data := TGridLayoutData.Create;
  HasNestedSubgrid := False;
  OofChildren := nil;
  { the tracks still count }
  if IgnoreChildren then
    Items := TGridItems.Create
  else
    Items := ConstructGridItems(Box, LineResolver, MustPlaceAgain, OofChildren, HasNestedSubgrid);

  { in which directions does it have its own tracks? }
  Area := SubgriddedAreaInParent(Subgrid);
  IsStandalone[Dir.kForColumns] := Area.Columns.IsIndefinite;
  IsStandalone[Dir.kForRows] := Area.Rows.IsIndefinite;
  for Direction := Dir.kForColumns to Dir.kForRows do
    if IsStandalone[Direction] then
      BuildSizingCollection(LineResolver, Items, Data, Direction);
  { the usual case ends here }
  if not HasNestedSubgrid then
  begin
    Tree.SetGridData(Box, Items, Data);
    Exit;
  end;

  { what is known of the tracks already is enough to begin with the subgrids }
  for Direction := Dir.kForColumns to Dir.kForRows do
    InitializeTrackCollection(Subgrid, Data, Direction);
  for Direction := Dir.kForColumns to Dir.kForRows do
    if IsStandalone[Direction] then
      Data.SizingCollection(Direction).CacheDefiniteSetsGeometry;
  for I := 0 to Items.OwnCount - 1 do
  begin
    { only subgrids go into the tree }
    if not Items[I].IsSubgrid then
      Continue;
    Items[I].ComputeSetIndices(Data.Tracks[Dir.kForColumns]);
    Items[I].ComputeSetIndices(Data.Tracks[Dir.kForRows]);
    { the area that the subgrid gets, as far as it is known }
    Nested := TSubgriddedItem.Create(Items[I], Data, Space.Mode.WritingMode);
    NestedSpace := CreateSpaceForLayout(Nested, nil, UnusedArea);
    Algorithm := TGridLayoutAlgorithm.Create(Items[I].Box, NestedSpace, InitialGeometryForSubgrid(Items[I], NestedSpace,
      TGridSizingSubtree.None));
    { the same for the subgrid, which adds all that are in it }
    Algorithm.BuildSizingSubtree(Algorithm.BuildGridLineResolver(SubgriddedAreaInParent(Nested), LineResolver), Tree,
      Nested, MustPlaceAgain, False, Unused);
    { there will be other ranges, as the items of the subgrid are added }
    Items[I].ResetPlacementIndices;
  end;
  { now with the items of all subgrids }
  AppendSubgriddedItems(Box, Items);
  for Direction := Dir.kForColumns to Dir.kForRows do
    if IsStandalone[Direction] then
      BuildSizingCollection(LineResolver, Items, Data, Direction);
  Tree.SetGridData(Box, Items, Data);
end;

function TGridLayoutAlgorithm.BuildSizingTree(IgnoreChildren: Boolean; out OofChildren: TArray<TLayoutBox>):
  TGridSizingTree;
begin
  Result := TGridSizingTree.Create;
  BuildSizingSubtree(BuildGridLineResolver(SubgriddedAreaInParent(TSubgriddedItem.None), nil), Result,
    TSubgriddedItem.None, False, IgnoreChildren, OofChildren);
end;

procedure TGridLayoutAlgorithm.ForEachSubgrid(const Subtree: TGridSizingSubtree; Proc: TSubgridProc;
  MayComputeMinMaxSizes: Boolean);
var
  Next, ForSizes: TGridSizingSubtree;
  Items: TGridItems;
  Nested: TSubgriddedItem;
  NestedSpace: TConstraintSpace;
  UnusedArea: TLogicalRect;
  I: LongInt;
begin
  { nodes and items are gone through together }
  Next := Subtree.FirstChild;
  if Next.IsNull then
    Exit;
  Items := Subtree.Items;
  for I := 0 to Items.OwnCount - 1 do
  begin
    if not Items[I].IsSubgrid then
      Continue;
    { the space may have changed since the last time, so it is made again }
    Nested := TSubgriddedItem.Create(Items[I], Subtree.LayoutData, Space.Mode.WritingMode);
    NestedSpace := CreateSpaceForLayout(Nested, nil, UnusedArea);
    if MayComputeMinMaxSizes then
      ForSizes := Next
    else
      ForSizes := TGridSizingSubtree.None;
    Proc(TGridLayoutAlgorithm.Create(Items[I].Box, NestedSpace, InitialGeometryForSubgrid(Items[I], NestedSpace,
      ForSizes)), Next, Nested);
    Next := Next.NextSibling;
  end;
end;

{ --- the sizes of the tracks --- }

{ in the terms of the subgrid }
function DirectionsInSubgrid(const Subgrid: TSubgriddedItem; Directions: TGridTrackDirections): TGridTrackDirections;
var
  Direction: TGridTrackDirection;
begin
  Result := [];
  for Direction in Directions do
    Include(Result, Subgrid.Item.RelativeDirectionInSubgrid(Direction));
end;

procedure TGridLayoutAlgorithm.InitializeTrackSizes(const Subtree: TGridSizingSubtree; const Subgrid: TSubgriddedItem;
  Directions: TGridTrackDirections);

  procedure InitializeSubgrid(Algorithm: TGridLayoutAlgorithm; const NestedTree: TGridSizingSubtree;
    const Nested: TSubgriddedItem);
  begin
    Algorithm.InitializeTrackSizes(NestedTree, Nested, DirectionsInSubgrid(Nested, Directions));
  end;

var
  Items: TGridItems;
  Data: TGridLayoutData;
  Direction: TGridTrackDirection;
  Tracks: TGridSizingTrackCollection;
  Geometry: TFirstSetGeometry;
  I: LongInt;
begin
  Items := Subtree.Items;
  Data := Subtree.LayoutData;
  for Direction in Directions do
  begin
    { begins again from the definitions }
    InitializeTrackCollection(Subgrid, Data, Direction);
    if Data.HasSubgriddedAxis(Direction) then
    begin
      { its tracks are those of the parent }
      for I := 0 to Items.OwnCount - 1 do
        Items[I].ComputeSetIndices(Data.Tracks[Direction]);
      Continue;
    end;
    Tracks := Data.SizingCollection(Direction);
    CacheGridItemsProperties(Tracks, Items);
    if not Tracks.HasNonDefiniteTrack then
    begin
      { all is known }
      Geometry := ComputeFirstSetGeometry(Tracks, Style, FAvailableSize, BorderPadding);
      Tracks.FinalizeSetsGeometry(Geometry.StartOffset, Geometry.GutterSize);
    end
    { places for the first pass, from growth limits }
    else if Direction = Dir.kForColumns then
      Tracks.CacheInitializedSetsGeometry(BorderPadding.InlineStart)
    else
      Tracks.CacheInitializedSetsGeometry(BorderPadding.BlockStart);
    { how many sets there are is known now }
    if Data.HasBaselines(Direction) then
      Data.ResetBaselines(Direction, Tracks.SetCount);
  end;
  ForEachSubgrid(Subtree, InitializeSubgrid, False);
end;

procedure TGridLayoutAlgorithm.InitializeTree(Tree: TGridSizingTree; Directions: TGridTrackDirections);
begin
  InitializeTrackSizes(TGridSizingSubtree.Create(Tree), TSubgriddedItem.None, Directions);
end;

procedure TGridLayoutAlgorithm.ComputeUsedTrackSizes(const Subtree: TGridSizingSubtree;
  Direction: TGridTrackDirection; Constraint: TSizingConstraint);

  function ContributionSize(Kind: TGridItemContributionType; Item: TGridItem): TLayoutUnit;
  begin
    Result := ContributionSizeForGridItem(Subtree, Kind, Direction, Item);
  end;

var
  Tracks: TGridSizingTrackCollection;
begin
  Tracks := Subtree.LayoutData.SizingCollection(Direction);
  { what an earlier pass found is thrown away }
  InitializeTrackCollection(TSubgriddedItem.None, Subtree.LayoutData, Direction);
  { before the items, as they are to find that room already }
  AccommodateSubgridExtraMargins(Subtree, Tracks);
  TGridTrackSizingAlgorithm.Create(Style, FAvailableSize, FMinAvailableSize, Constraint).ComputeUsedTrackSizes(
    ContributionSize, Tracks, Subtree.Items);
end;

procedure TGridLayoutAlgorithm.CompleteTrackSizing(const Subtree: TGridSizingSubtree; const Subgrid: TSubgriddedItem;
  Direction: TGridTrackDirection; Constraint: TSizingConstraint; NeedsAdditionalPass: PBoolean);

  procedure CompleteSubgrid(Algorithm: TGridLayoutAlgorithm; const NestedTree: TGridSizingSubtree;
    const Nested: TSubgriddedItem);
  begin
    Algorithm.CompleteTrackSizing(NestedTree, Nested, Nested.Item.RelativeDirectionInSubgrid(Direction), Constraint,
      NeedsAdditionalPass);
  end;

var
  Data: TGridLayoutData;
  Items: TGridItems;
  Tracks: TGridSizingTrackCollection;
  Geometry: TFirstSetGeometry;
  MustCheckItems: Boolean;
  { for items whose width depends on the height of their rows: the sets, and that height before }
  Sets: TArray<TGridItemIndices>;
  Heights: TArray<TLayoutUnit>;
  I: LongInt;
begin
  Data := Subtree.LayoutData;
  { where all tracks have fixed sizes nothing is left to do }
  if Data.Tracks[Direction].HasNonDefiniteTrack then
    if Data.HasSubgriddedAxis(Direction) then
      { those of the parent are known now }
      Data.SetTrackCollection(CreateSubgridTrackCollection(Subgrid, Direction))
    else
    begin
      ComputeUsedTrackSizes(Subtree, Direction, Constraint);
      Tracks := Data.SizingCollection(Direction);
      { one more pass is asked for only once }
      MustCheckItems := (Direction = Dir.kForRows) and (NeedsAdditionalPass <> nil) and not NeedsAdditionalPass^;
      Sets := nil;
      Heights := nil;
      if MustCheckItems then
      begin
        { remembers the heights that items were measured with }
        Items := Subtree.Items;
        for I := 0 to Items.OwnCount - 1 do
          if Items[I].IsSizingDependentOnBlockSize then
          begin
            Insert(Items[I].Axis[Dir.kForRows].SetIndices, Sets, Length(Sets));
            Insert(Tracks.CalculateSetSpanSize(Sets[High(Sets)].First, Sets[High(Sets)].Last), Heights,
              Length(Heights));
          end;
      end;
      Geometry := ComputeFirstSetGeometry(Tracks, Style, FAvailableSize, BorderPadding);
      Tracks.FinalizeSetsGeometry(Geometry.StartOffset, Geometry.GutterSize);
      { was any of them wrong? }
      for I := 0 to High(Sets) do
        if Tracks.CalculateSetSpanSize(Sets[I].First, Sets[I].Last) <> Heights[I] then
        begin
          NeedsAdditionalPass^ := True;
          Break;
        end;
    end;
  ForEachSubgrid(Subtree, CompleteSubgrid);
end;

procedure TGridLayoutAlgorithm.CompleteTree(Tree: TGridSizingTree; Direction: TGridTrackDirection;
  Constraint: TSizingConstraint; NeedsAdditionalPass: PBoolean);
var
  Subtree: TGridSizingSubtree;
begin
  Subtree := TGridSizingSubtree.Create(Tree);
  ForgetInvalidSubgridSizes(Box, Subtree, Direction);
  { baselines first, as they make items need more room }
  ComputeBaselineAlignment(Tree.FinalizeTree, Subtree, TSubgriddedItem.None, [Direction]);
  CompleteTrackSizing(Subtree, TSubgriddedItem.None, Direction, Constraint, NeedsAdditionalPass);
end;

function TGridLayoutAlgorithm.ComputeSubgridIntrinsicSize(const Subtree: TGridSizingSubtree;
  Direction: TGridTrackDirection; Constraint: TSizingConstraint): TLayoutUnit;
begin
  { what its own tracks add up to }
  ComputeUsedTrackSizes(Subtree, Direction, Constraint);
  Result := Subtree.LayoutData.SizingCollection(Direction).TotalTrackSize;
  if Direction = Dir.kForColumns then
    Result := Result + BorderPadding.InlineSum
  else
    Result := Result + BorderPadding.BlockSum;
end;

{ --- baselines --- }

procedure TGridLayoutAlgorithm.ComputeGridItemBaselines(LayoutTree: TGridLayoutTree;
  const Subtree: TGridSizingSubtree; Direction: TGridTrackDirection; IsTrackSizing: Boolean);
var
  Data: TGridLayoutData;
  Items: TGridItems;
  Item: TGridItem;
  Axis: PGridItemAxis;
  Subgridded: TSubgriddedItem;
  LayoutSubtree: TGridLayoutSubtree;
  ItemSpace: TConstraintSpace;
  UnusedArea: TLogicalRect;
  Fragment: TPhysicalBoxFragment;
  Mode: TWritingDirectionMode;
  I: LongInt;
begin
  Data := Subtree.LayoutData;
  if not Data.HasBaselines(Direction) then
    Exit;
  { begins again without any }
  Data.ResetBaselines(Direction, Data.SizingCollection(Direction).SetCount);
  Items := Subtree.Items;
  { also items of subgrids }
  for I := 0 to Items.Count - 1 do
  begin
    Item := Items[I];
    Axis := @Item.Axis[Direction];
    { only items that ask for a baseline }
    if not Axis^.IsBaselineSpecified or not Axis^.IsConsideredForSizing then
      Continue;
    LayoutSubtree := nil;
    if Item.IsSubgrid then
    begin
      { one that cannot be laid out yet does not count }
      LayoutSubtree := TGridLayoutSubtree.Create(LayoutTree, Subtree.IndexOfSubgrid(Item));
      if LayoutSubtree.HasUnresolvedGeometry then
        Continue;
    end;
    { its area is in the tracks of the subgrid }
    if Item.IsSubgriddedToParentGrid then
      Subgridded := Subtree.LookupSubgriddedItem(Item)
    else
      Subgridded := TSubgriddedItem.Create(Item, Data, Space.Mode.WritingMode);
    { while sizes are looked for, the size in this direction is open }
    if IsTrackSizing then
      ItemSpace := CreateSpaceForMeasure(Subgridded, Direction, kIndefiniteSize)
    else
      ItemSpace := CreateSpaceForLayout(Subgridded, LayoutSubtree, UnusedArea);
    { nor one whose lines are as long as a track of unknown size }
    if CalculateInitialFragmentGeometry(ItemSpace, Item.Box).BorderBoxSize.InlineSize = kIndefiniteSize then
      Continue;
    Fragment := LayoutBlockNode(Item.Box, ItemSpace).Box;
    Mode := Axis^.BaselineWritingDirection;
    { a baseline that is made up may not work with this item }
    Item.SetAlignmentFallback(Direction, not Fragment.FirstBaselineFor(Mode).HasValue);
    if Axis^.IsBaselineAligned then
      StoreItemBaseline(Item, Fragment, GetExtraMarginForBaseline(ComputeMarginsFor(ItemSpace, Item.Box.Style, Mode),
        Subgridded, Direction, Space.Mode.WritingMode), Data, Direction);
  end;
end;

procedure TGridLayoutAlgorithm.ComputeBaselineAlignment(LayoutTree: TGridLayoutTree;
  const Subtree: TGridSizingSubtree; const Subgrid: TSubgriddedItem; Directions: TGridTrackDirections);

  procedure AlignSubgrid(Algorithm: TGridLayoutAlgorithm; const NestedTree: TGridSizingSubtree;
    const Nested: TSubgriddedItem);
  begin
    Algorithm.ComputeBaselineAlignment(LayoutTree, NestedTree, Nested, DirectionsInSubgrid(Nested, Directions));
  end;

var
  Data: TGridLayoutData;
  Direction: TGridTrackDirection;
  ParentBaselines: TGridTrackBaselines;
begin
  Data := Subtree.LayoutData;
  { a subgrid gets them from its parent, others from their items }
  for Direction in Directions do
    if Data.HasSubgriddedAxis(Direction) then
    begin
      ParentBaselines := Subgrid.ParentData.Baselines[Subgrid.Item.RelativeDirectionInSubgrid(Direction)];
      if ParentBaselines <> nil then
        Data.Baselines[Direction] := CreateSubgridBaselines(Subgrid, Direction, ParentBaselines);
    end
    else
      ComputeGridItemBaselines(LayoutTree, Subtree, Direction, Directions <> kBothDirections);
  ForEachSubgrid(Subtree, AlignSubgrid);
end;

{ --- how much an item asks for --- }

function TGridLayoutAlgorithm.ContributionSizeForGridItem(const Subtree: TGridSizingSubtree;
  Kind: TGridItemContributionType; Direction: TGridTrackDirection; Item: TGridItem): TLayoutUnit;
var
  Subgridded: TSubgriddedItem;
  ItemStyle: TComputedStyle;
  ItemSpace: TConstraintSpace;
  { is the direction that of the item's own lines? }
  IsParallel: Boolean;
  BaselineShim, MarginSum: TLayoutUnit;
  Axis: PGridItemAxis;
  Tracks: TGridTrackCollection;
  Sets: TGridItemIndices;

  { to have its baseline where those of the other items are, it needs more room }
  procedure CalculateBaselineShim(const Baseline: TLayoutUnit);
  var
    TrackBaseline: TLayoutUnit;
  begin
    { none of the others has one }
    TrackBaseline := GetTrackBaseline(Item, Subtree.LayoutData, Direction);
    if TrackBaseline <> TLayoutUnit.Min then
      BaselineShim := TrackBaseline - Baseline - GetExtraMarginForBaseline(ComputeMarginsFor(ItemSpace, ItemStyle,
        Axis^.BaselineWritingDirection), Subgridded, Direction, Space.Mode.WritingMode);
  end;

  function ItemSizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    { a subgrid is as wide as its tracks }
    if Item.IsSubgrid then
      Result := SubgridMinMaxSizes(Item.Box, Subtree.SubtreeOf(Item), ItemSpace)
    else
      Result := blink.block_node.ComputeMinMaxSizes(Item.Box, ItemStyle.GetWritingMode, SizeType, ItemSpace);
  end;

  function MinOrMaxContentSize(IsMin: Boolean): TLayoutUnit;
  var
    Sizes: TMinMaxSizesResult;
  begin
    { with width, min-width and max-width of the item }
    Sizes := ComputeMinAndMaxContentContributionForSelf(Item.Box, ItemSpace, ItemSizes);
    { its width comes from a height, by a ratio or by columns of text }
    if Item.IsParallelWithRootGrid and Sizes.DependsOnBlockConstraints then
      Item.IsSizingDependentOnBlockSize := True;
    if IsMin then
      Result := Sizes.Sizes.MinSize
    else
      Result := Sizes.Sizes.MaxSize;
    { a made up baseline, as there is no box yet }
    if Axis^.IsBaselineAligned then
      CalculateBaselineShim(GetSynthesizedLogicalBaseline(Item, Result, Direction));
    Result := Result + BaselineShim;
  end;

  function BlockContributionSize: TLayoutUnit;
  var
    Fragment: TPhysicalBoxFragment;
  begin
    { a subgrid is as high as its rows }
    if Item.IsSubgrid then
      Exit(ComputeBlockSizeForFragment(ItemSpace, Item.Box, ComputeBorders(ItemSpace, Item.Box) +
        ComputePadding(ItemSpace, ItemStyle), SubgridIntrinsicBlockSize(Item.Box, Subtree.SubtreeOf(Item), ItemSpace),
        ItemSpace.AvailableSize.InlineSize));
    { it is laid out across the columns, so rows decide how wide they get }
    if Direction = Dir.kForColumns then
      Item.IsSizingDependentOnBlockSize := True;
    { rows as high as its lines are long are not known yet: it gets what it likes }
    if ItemSpace.AvailableSize.InlineSize = kIndefiniteSize then
      Fragment := LayoutBlockNode(Item.Box, CreateSpaceForMeasure(Subgridded, Direction,
        MinOrMaxContentSize(False))).Box
    else
      Fragment := LayoutBlockNode(Item.Box, ItemSpace).Box;
    { the real baseline of the box }
    if Axis^.IsBaselineAligned then
      CalculateBaselineShim(GetLogicalBaseline(Fragment, Axis^.BaselineWritingDirection, Item.ParentGridFontBaseline,
        Axis^.IsLastBaselineSpecified));
    Result := Fragment.LogicalSize(Axis^.BaselineWritingDirection).BlockSize + BaselineShim;
  end;

  { along its lines there is min and max, across them only a height }
  function ContentSize(IsMin: Boolean): TLayoutUnit;
  begin
    if IsParallel then
      Result := MinOrMaxContentSize(IsMin)
    else
      Result := BlockContributionSize;
  end;

  function SizesForMinLength(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    if not Item.IsSubgrid then
      Result := blink.block_node.ComputeMinMaxSizes(Item.Box, ItemStyle.GetWritingMode, SizeType, ItemSpace)
    { columns that come from the parent need nothing }
    else if Subtree.SubtreeOf(Item).LayoutData.IsSubgridWithStandaloneAxis(Dir.kForColumns) then
      Result := SubgridMinMaxSizes(Item.Box, Subtree.SubtreeOf(Item), ItemSpace)
    else
      Result := TMinMaxSizesResult.Create(Default(TMinMaxSizes));
  end;

  { the least that it can live with }
  function IntrinsicMinimum: TLayoutUnit;
  var
    MainLength, MinLength: TLength;
    ItemBorderPadding: TBoxStrut;
    LeastSize, MaxSize: TLayoutUnit;
  begin
    if IsParallel then
    begin
      MainLength := ItemStyle.LogicalWidth;
      MinLength := ItemStyle.LogicalMinWidth;
    end
    else
    begin
      MainLength := ItemStyle.LogicalHeight;
      MinLength := ItemStyle.LogicalMinHeight;
    end;
    { a size that does not depend on the area counts as it is }
    if MainLength.IsMaxContent then
      Exit(ContentSize(False));
    if MainLength.IsMinContent or MainLength.IsFixed then
      Exit(ContentSize(True));

    { the size depends on that of the area, so only the minimum counts }
    ItemBorderPadding := ComputeBorders(ItemSpace, Item.Box) + ComputePadding(ItemSpace, ItemStyle);
    if not MinLength.HasAuto or ItemStyle.IsScrollContainer or
      not (TTrackSpanProperty.kHasAutoMinimumTrack in Axis^.SpanProperties) or
      (TTrackSpanProperty.kHasFlexibleTrack in Axis^.SpanProperties) and (Item.SpanSize(Direction) > 1) then
    begin
      if IsParallel then
        Result := ResolveMinInlineLength(ItemSpace, ItemStyle, ItemBorderPadding, SizesForMinLength, MinLength,
          TAutoLength.kAuto)
      else
        Result := ResolveInitialMinBlockLength(ItemSpace, ItemStyle, ItemBorderPadding, MinLength, kIndefiniteSize);
      Exit;
    end;
    { otherwise it is min-content, but not more than tracks with a fixed size can hold }
    Result := ContentSize(True);
    MaxSize := Tracks.CalculateSetSpanSize(Sets.First, Sets.Last);
    if MaxSize = kIndefiniteSize then
      Exit;
    LeastSize := MarginSum + BaselineShim;
    if IsParallel then
      LeastSize := LeastSize + ItemBorderPadding.InlineSum
    else
      LeastSize := LeastSize + ItemBorderPadding.BlockSum;
    Result := MinUnit(Result + MarginSum, MaxUnit(MaxSize, LeastSize)) - MarginSum;
  end;

var
  Mode: TWritingMode;
  Margins: TBoxStrut;
begin
  Mode := Space.Mode.WritingMode;
  Axis := @Item.Axis[Direction];
  ItemStyle := Item.Box.Style;
  IsParallel := (Direction = Dir.kForColumns) = Item.IsParallelWithRootGrid;
  if Item.IsSubgriddedToParentGrid then
    Subgridded := Subtree.LookupSubgriddedItem(Item)
  else
    Subgridded := TSubgriddedItem.Create(Item, Subtree.LayoutData, Mode);
  ItemSpace := CreateSpaceForMeasure(Subgridded, Direction, kIndefiniteSize);
  BaselineShim := LayoutUnit(0);

  { the tracks that it is directly in give the margins of the subgrid }
  Tracks := Subgridded.Tracks(Direction, Mode);
  Sets := Subgridded.Item.Axis[Tracks.Direction].SetIndices;
  Margins := ComputeMarginsFor(ItemSpace, ItemStyle, Space.Mode);
  if Direction = Dir.kForColumns then
    MarginSum := Margins.InlineSum
  else
    MarginSum := Margins.BlockSum;
  { all that belongs to the item but not to its box }
  MarginSum := MarginSum + Tracks.StartExtraMargin(Sets.First) + Tracks.EndExtraMargin(Sets.Last);

  case Kind of
    TGridItemContributionType.kForIntrinsicMinimums:
      Result := IntrinsicMinimum;
    TGridItemContributionType.kForContentBasedMinimums, TGridItemContributionType.kForIntrinsicMaximums:
      Result := ContentSize(True);
  else
    Result := ContentSize(False);
  end;
  Result := (Result + MarginSum).ClampNegativeToZero;
end;

{ --- the space for an item --- }

function TGridLayoutAlgorithm.CreateSpace(Item: TGridItem; const AreaSize, FixedSize: TLogicalSize;
  LayoutSubtree: TGridLayoutSubtree): TConstraintSpace;
var
  Available: TLogicalSize;
begin
  { each item has its own formatting context, and is painted in one go }
  Result := TConstraintSpace.Create(Space.Mode.WritingMode, Item.Box.Style.GetWritingDirection, True, False);
  Result.IsPaintedAtomically := True;
  Available := AreaSize;
  if FixedSize.InlineSize <> kIndefiniteSize then
  begin
    Available.InlineSize := FixedSize.InlineSize;
    Result.SetIsFixedInlineSize(True);
  end;
  if FixedSize.BlockSize <> kIndefiniteSize then
  begin
    Available.BlockSize := FixedSize.BlockSize;
    Result.SetIsFixedBlockSize(True);
  end;
  Result.SetAvailableSize(Available);
  Result.GridSubtree := LayoutSubtree;
  { percentages are of the whole area, also when the size is fixed }
  Result.SetPercentageSize(AreaSize);
  { stretch or not, for both directions }
  Result.SetInlineAutoBehavior(Item.Axis[Dir.kForColumns].AutoBehavior);
  Result.SetBlockAutoBehavior(Item.Axis[Dir.kForRows].AutoBehavior);
end;

function TGridLayoutAlgorithm.CreateSpaceForLayout(const Item: TSubgriddedItem; LayoutSubtree: TGridLayoutSubtree;
  out Area: TLogicalRect): TConstraintSpace;
var
  FixedSize, Shrunk: TLogicalSize;
begin
  { the area from its first line to its last }
  Area.Size.InlineSize := Item.Item.CalculateAvailableSize(Item.Tracks(Dir.kForColumns, Space.Mode.WritingMode),
    Area.Offset.InlineOffset);
  Area.Size.BlockSize := Item.Item.CalculateAvailableSize(Item.Tracks(Dir.kForRows, Space.Mode.WritingMode),
    Area.Offset.BlockOffset);
  FixedSize := kIndefiniteLogicalSize;
  if Item.IsSubgrid then
  begin
    { it fills its area where it has no tracks of its own }
    Shrunk := ShrinkLogicalSize(Area.Size, ComputeMarginsFor(Item.Item.Box.Style, Area.Size.InlineSize, Space.Mode));
    if Item.Item.Axis[Dir.kForColumns].HasSubgriddedAxis then
      FixedSize.InlineSize := Shrunk.InlineSize;
    if Item.Item.Axis[Dir.kForRows].HasSubgriddedAxis then
      FixedSize.BlockSize := Shrunk.BlockSize;
  end;
  Result := CreateSpace(Item.Item, Area.Size, FixedSize, LayoutSubtree);
end;

function TGridLayoutAlgorithm.CreateSpaceForMeasure(const Item: TSubgriddedItem; Direction: TGridTrackDirection;
  const FixedInlineSize: TLayoutUnit): TConstraintSpace;
var
  AreaSize, FixedSize: TLogicalSize;
  UnusedOffset: TLayoutUnit;
  Mode: TWritingMode;
begin
  { only in the other direction something is known }
  Mode := Space.Mode.WritingMode;
  AreaSize := kIndefiniteLogicalSize;
  { rows for the width of a column, and columns for the height of a row }
  if Direction = Dir.kForColumns then
    AreaSize.BlockSize := Item.Item.CalculateAvailableSize(Item.Tracks(Dir.kForRows, Mode), UnusedOffset)
  else
    AreaSize.InlineSize := Item.Item.CalculateAvailableSize(Item.Tracks(Dir.kForColumns, Mode), UnusedOffset);
  { a subgrid fills the area where that is known }
  if Item.IsSubgrid then
    FixedSize := ShrinkLogicalSize(AreaSize, ComputeMarginsFor(Item.Item.Box.Style, AreaSize.InlineSize, Space.Mode))
  else
    FixedSize := kIndefiniteLogicalSize;
  { the size that was found for it along its own lines }
  if FixedInlineSize <> kIndefiniteSize then
    if IsParallelWritingMode(Item.Item.Box.Style.GetWritingMode, Mode) then
      FixedSize.InlineSize := FixedInlineSize
    else
      FixedSize.BlockSize := FixedInlineSize;
  Result := CreateSpace(Item.Item, AreaSize, FixedSize, nil);
end;

{ --- layout --- }

function TGridLayoutAlgorithm.ComputeGridGeometry(out Items: TGridItems; out IntrinsicBlockSize: TLayoutUnit;
  out OofChildren: TArray<TLayoutBox>): TGridLayoutSubtree;

  function IntrinsicBlockSizeOf(Data: TGridLayoutData): TLayoutUnit;
  begin
    { with contain: size the content does not matter }
    if FContainIntrinsicBlockSize.HasValue then
      Exit(FContainIntrinsicBlockSize.Value);
    { rows with gaps, border and padding }
    Result := ClampIntrinsicBlockSize(Space, Box, BorderPadding, Data.Tracks[Dir.kForRows].CalculateSetSpanSize +
      BorderPadding.BlockSum, kIndefiniteSize);
  end;

  { do percentages have another meaning now that the height is known? }
  function HeightChangesTracks(Rows: TGridTrackCollection): Boolean;
  begin
    Result := Style.RowGap.HasPercent or Rows.IsDependentOnAvailableSize or Space.IsInitialBlockSizeIndefinite and
      (ComputeBlockSizeForFragment(Space, Box, BorderPadding, kIndefiniteSize, Builder.Size.InlineSize) <>
      kIndefiniteSize);
  end;

var
  MustPlaceAgain, NeedsAdditionalPass, Unused, HasAutoMinSize: Boolean;
  Tree: TGridSizingTree;
  Data: TGridLayoutData;
  Rows: TGridSizingTrackCollection;
  Geometry: TFirstSetGeometry;
begin
  if Space.GridSubtree <> nil then
  begin
    { a subgrid gets all from the grid around it }
    Result := Space.GridSubtree as TGridLayoutSubtree;
    { the place of each is remembered from the grid around it }
    MustPlaceAgain := False;
    Items := ConstructGridItems(Box, GridCacheOf(Box).Placement.LineResolver, MustPlaceAgain, OofChildren, Unused);
    CacheGridItemsProperties(Result.LayoutData.Tracks[Dir.kForColumns], Items);
    CacheGridItemsProperties(Result.LayoutData.Tracks[Dir.kForRows], Items);
    IntrinsicBlockSize := IntrinsicBlockSizeOf(Result.LayoutData);
    Exit;
  end;

  { all grids in one tree, first without sizes }
  Tree := BuildSizingTree(False, OofChildren);
  InitializeTree(Tree, kBothDirections);
  NeedsAdditionalPass := False;
  { columns first, since the height of most items depends on their width }
  CompleteTree(Tree, Dir.kForColumns, TSizingConstraint.kLayout, @NeedsAdditionalPass);
  CompleteTree(Tree, Dir.kForRows, TSizingConstraint.kLayout, @NeedsAdditionalPass);
  Data := Tree.LayoutData;
  IntrinsicBlockSize := IntrinsicBlockSizeOf(Data);

  { with an aspect-ratio and min-height: auto the grid may become higher }
  HasAutoMinSize := (Style.AspectRatioType <> TAspectRatioType.kAuto) and Style.IsOverflowVisibleOrClip and
    Style.LogicalMinHeight.HasAuto;
  { the height is known only now }
  if (FAvailableSize.BlockSize = kIndefiniteSize) or HasAutoMinSize then
  begin
    SetAvailableBlockSize(ComputeBlockSizeForFragment(Space, Box, BorderPadding, IntrinsicBlockSize,
      Builder.Size.InlineSize));
    Rows := Data.SizingCollection(Dir.kForRows);
    if HeightChangesTracks(Rows) then
      NeedsAdditionalPass := True;
    { the tracks stay, but align-content may move them }
    if not NeedsAdditionalPass then
    begin
      Geometry := ComputeFirstSetGeometry(Rows, Style, FAvailableSize, BorderPadding);
      Rows.FinalizeSetsGeometry(Geometry.StartOffset, Geometry.GutterSize);
    end;
  end;
  { a second time with what the first one found. There is no third }
  if NeedsAdditionalPass then
  begin
    InitializeTree(Tree, [Dir.kForColumns]);
    CompleteTree(Tree, Dir.kForColumns, TSizingConstraint.kLayout);
    InitializeTree(Tree, [Dir.kForRows]);
    CompleteTree(Tree, Dir.kForRows, TSizingConstraint.kLayout);
  end;
  { baselines may depend on all sizes }
  ComputeBaselineAlignment(Tree.FinalizeTree, TGridSizingSubtree.Create(Tree), TSubgriddedItem.None, kBothDirections);
  Items := Tree.Items;
  Result := TGridLayoutSubtree.Create(Tree.FinalizeTree);
end;

procedure TGridLayoutAlgorithm.PlaceItems(Items: TGridItems; LayoutSubtree: TGridLayoutSubtree);
var
  Data: TGridLayoutData;
  Baselines: TGridBaselineAccumulator;
  NextSubgrid, ItemSubtree: TGridLayoutSubtree;
  Item: TGridItem;
  ItemSpace: TConstraintSpace;
  Area: TLogicalRect;
  Margins: TBoxStrut;
  ItemResult: TLayoutResult;
  Size: TLogicalSize;
  Relative: TLogicalOffset;
  Columns, Rows: PGridItemAxis;
  I: LongInt;
begin
  Data := LayoutSubtree.LayoutData;
  Baselines := TGridBaselineAccumulator.Create(Style.GetFontBaseline);
  { subgrids are in the same order as the items are }
  NextSubgrid := LayoutSubtree.FirstChild;
  for I := 0 to Items.OwnCount - 1 do
  begin
    Item := Items[I];
    ItemSubtree := nil;
    if Item.IsSubgrid then
    begin
      ItemSubtree := NextSubgrid;
      NextSubgrid := NextSubgrid.NextSibling;
    end;
    { now with the final size of the area }
    ItemSpace := CreateSpaceForLayout(TSubgriddedItem.Create(Item, Data, Space.Mode.WritingMode), ItemSubtree, Area);
    Margins := ComputeMarginsFor(ItemSpace, Item.Box.Style, Space.Mode);
    ItemResult := LayoutBlockNode(Item.Box, ItemSpace);
    Size := ItemResult.Box.LogicalSize(Space.Mode);
    Columns := @Item.Axis[Dir.kForColumns];
    Rows := @Item.Axis[Dir.kForRows];
    { where in its area: along the lines, and then down }
    Area.Offset.InlineOffset := Area.Offset.InlineOffset + AlignmentOffset(Area.Size.InlineSize, Size.InlineSize,
      Margins.InlineStart, Margins.InlineEnd, ComputeBaselineOffset(Item, Data, ItemResult.Box, Space.Mode,
      Dir.kForColumns, Area.Size.InlineSize), Columns^.Alignment, Columns^.IsOverflowSafe);
    Area.Offset.BlockOffset := Area.Offset.BlockOffset + AlignmentOffset(Area.Size.BlockSize, Size.BlockSize,
      Margins.BlockStart, Margins.BlockEnd, ComputeBaselineOffset(Item, Data, ItemResult.Box, Space.Mode,
      Dir.kForRows, Area.Size.BlockSize), Rows^.Alignment, Rows^.IsOverflowSafe);
    { position: relative moves it without changing anything else }
    Relative := Default(TLogicalOffset);
    if Item.Box.Style.Position = TCSSValueID.kRelative then
      Relative := ComputeRelativeOffset(Item.Box.Style, Space.Mode, Area.Size);
    Builder.AddResult(ItemResult, Area.Offset, Margins, Relative, nil);
    Baselines.AddItem(Item, ItemResult.Box, Space.Mode, Area.Offset.BlockOffset);
  end;
  { the baseline of the grid is that of its first row, if an item asks for one there }
  if Data.HasBaselines(Dir.kForRows) then
    Baselines.AddRows(Data.Tracks[Dir.kForRows], Data.Baselines[Dir.kForRows]);
  Builder.FirstBaseline := Baselines.FirstBaseline;
  Builder.LastBaseline := Baselines.LastBaseline;
end;

procedure TGridLayoutAlgorithm.PlaceOutOfFlowItems(Data: TGridLayoutData; const BlockSize: TLayoutUnit;
  const OofChildren: TArray<TLayoutBox>);
var
  Size: TLogicalSize;
  Border: TBoxStrut;
  ContentBox, PaddingBox, Area: TLogicalRect;
  Item: TGridItem;
  Position: TLogicalStaticPosition;
  I: SizeInt;
begin
  { the whole box, now that it has a height }
  Size := TLogicalSize.Create(Builder.Size.InlineSize, BlockSize);
  Border := Builder.Geometry.Border;
  ContentBox := TLogicalRect.Create(TLogicalOffset.Create(BorderPadding.InlineStart, BorderPadding.BlockStart),
    ShrinkLogicalSize(Size, BorderPadding));
  PaddingBox := TLogicalRect.Create(TLogicalOffset.Create(Border.InlineStart, Border.BlockStart),
    ShrinkLogicalSize(Size, Border));
  { each is seen as an item of its own }
  for I := 0 to High(OofChildren) do
  begin
    Item := TGridItem.Create(OofChildren[I], Style, Style);
    { for both positions, as Chromium has it }
    if Box.CanContainAbsolute then
      Area := OutOfFlowContainingRect(Box, Data, Item.Box.Style, PaddingBox)
    else
      Area := ContentBox;
    Position := TLogicalStaticPosition.Create(Area.Offset);
    AlignmentOffsetForOutOfFlow(Item.Axis[Dir.kForColumns].Alignment, Item.Axis[Dir.kForRows].Alignment, Area.Size,
      Position);
    Builder.AddOofCandidate(Item.Box, Position);
  end;
end;

function TGridLayoutAlgorithm.Layout: TLayoutResult;
var
  LayoutSubtree: TGridLayoutSubtree;
  Data: TGridLayoutData;
  Items: TGridItems;
  Columns, Rows: TGridTrackCollection;
  Intrinsic, BlockSize: TLayoutUnit;
  OofChildren: TArray<TLayoutBox>;
begin
  { all sizes, then the items at their places }
  LayoutSubtree := ComputeGridGeometry(Items, Intrinsic, OofChildren);
  Data := LayoutSubtree.LayoutData;
  PlaceItems(Items, LayoutSubtree);
  { the final height, with height, min-height and max-height }
  BlockSize := ComputeBlockSizeForFragment(Space, Box, BorderPadding, Intrinsic, Builder.Size.InlineSize);
  { all tracks can be scrolled to, not only the items }
  if Style.IsScrollContainer then
  begin
    Columns := Data.Tracks[Dir.kForColumns];
    Rows := Data.Tracks[Dir.kForRows];
    Builder.InflowBounds := TLogicalRect.Create(Columns.GetSetOffset(0), Rows.GetSetOffset(0),
      Columns.CalculateSetSpanSize, Rows.CalculateSetSpanSize);
  end;
  Builder.MayHaveDescendantAboveBlockStart := False;
  { percentages in it are of the areas, not of the grid }
  Builder.HasDescendantThatDependsOnPercentageBlockSize := False;
  Builder.IntrinsicBlockSize := Intrinsic;
  Builder.Size.BlockSize := BlockSize;
  if OofChildren <> nil then
    PlaceOutOfFlowItems(Data, BlockSize, OofChildren);
  { what has position: absolute further down may ask for an area too }
  Builder.AlgorithmData := Data;
  Result := Builder.Finish;
end;

{ --- min-content and max-content --- }

function TGridLayoutAlgorithm.ComputeMinMaxSizes(const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Tree: TGridSizingTree;
  DependsOnBlock: Boolean;

  function HasBlockSizeDependentItem: Boolean;
  var
    I: LongInt;
  begin
    for I := 0 to Tree.Items.Count - 1 do
      if Tree.Items[I].IsSizingDependentOnBlockSize then
        Exit(True);
    Result := False;
  end;

  function TotalColumnSize(Constraint: TSizingConstraint): TLayoutUnit;
  var
    NeedsAdditionalPass: Boolean;
  begin
    { the tree is used twice, so it begins again }
    InitializeTree(Tree, kBothDirections);
    NeedsAdditionalPass := False;
    CompleteTree(Tree, Dir.kForColumns, Constraint, @NeedsAdditionalPass);
    { did a column depend on a row? }
    if NeedsAdditionalPass or HasBlockSizeDependentItem then
    begin
      { the rows may change the columns }
      DependsOnBlock := True;
      CompleteTree(Tree, Dir.kForRows, Constraint, @NeedsAdditionalPass);
      if NeedsAdditionalPass then
      begin
        InitializeTree(Tree, [Dir.kForColumns]);
        CompleteTree(Tree, Dir.kForColumns, Constraint);
      end;
    end;
    Result := Tree.LayoutData.Tracks[Dir.kForColumns].CalculateSetSpanSize;
  end;

var
  Fixed: TLayoutUnit;
  Sizes: TMinMaxSizes;
  Unused: TArray<TLayoutBox>;
begin
  { contain: inline-size says it, or it is a subgrid whose tracks are known }
  Fixed := IntrinsicContentSizeByContainment(Box, True);
  if (Fixed = kIndefiniteSize) and (Space.GridSubtree <> nil) then
    Fixed := TGridLayoutSubtree(Space.GridSubtree).LayoutData.Tracks[Dir.kForColumns].CalculateSetSpanSize;
  if Fixed <> kIndefiniteSize then
    Exit(TMinMaxSizesResult.Create(TMinMaxSizes.Create(Fixed + BorderPadding.InlineSum)));

  { otherwise the columns are sized as if there were no width }
  Tree := BuildSizingTree(Box.ShouldApplyInlineSizeContainment, Unused);
  DependsOnBlock := False;
  Sizes.MinSize := TotalColumnSize(TSizingConstraint.kMinContent);
  Sizes.MaxSize := TotalColumnSize(TSizingConstraint.kMaxContent);
  Result := TMinMaxSizesResult.Create(Sizes + BorderPadding.InlineSum, DependsOnBlock);
end;

end.
