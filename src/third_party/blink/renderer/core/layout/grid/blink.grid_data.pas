{ blink.grid_data - the items of a grid, its tracks in both directions, and those of the subgrids in it. After Chromium
  150's third_party/blink/renderer/core/layout/grid/grid_data.h, grid_item.*, grid_sizing_tree.* and grid_subtree.h.
  Copyright 2020-2023 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  An item of a subgrid also is an item of the grid around it, in the directions in which the subgrid has no tracks of
  its own. A sizing tree has all grids of which the sizes depend on each other. Its nodes are in the order of the
  document, and each knows how many are in it. }
unit blink.grid_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.hash_map, blink.layout_unit, blink.writing_mode, blink.font_metrics, blink.computed_style,
  blink.grid_area, blink.grid_track_list, blink.layout_object, blink.constraint_space, blink.baseline_utils,
  blink.grid_track_collection;

type
  { where an item is in its area, in one direction }
  TAxisEdge = (kStart, kCenter, kEnd, kFirstBaseline, kLastBaseline);

  { of sets or ranges }
  TGridItemIndices = record
    First, Last: LongInt;
  end;

  { the tracks in both directions, with their baselines }
  TGridLayoutData = class(TGarbageCollected)
  private
    FTracks: array [TGridTrackDirection] of TGridTrackCollection;
    FBaselines: array [TGridTrackDirection] of TGridTrackBaselines;
    { nil where nothing is known yet }
    function GetTracks(Direction: TGridTrackDirection): TGridTrackCollection;
    function GetBaselines(Direction: TGridTrackDirection): TGridTrackBaselines;
    procedure SetBaselines(Direction: TGridTrackDirection; Value: TGridTrackBaselines);
  public
    procedure Trace(Visitor: TVisitor); override;
    { with baselines of its own }
    function Copy: TGridLayoutData;
    function IsSame(Other: TGridLayoutData): Boolean;
    { or there are none yet }
    function HasSubgriddedAxis(Direction: TGridTrackDirection): Boolean;
    { it has tracks of its own in that direction, but not in the other }
    function IsSubgridWithStandaloneAxis(Direction: TGridTrackDirection): Boolean;
    function SizingCollection(Direction: TGridTrackDirection): TGridSizingTrackCollection;
    { puts it where its own direction says }
    procedure SetTrackCollection(Tracks: TGridTrackCollection);
    { for a subgrid with only one of them }
    function OnlySubgriddedCollection: TGridTrackCollection;
    function HasIndefiniteSet: Boolean;
    function HasBaselines(Direction: TGridTrackDirection): Boolean;
    { all sets begin without a baseline }
    procedure ResetBaselines(Direction: TGridTrackDirection; SetCount: LongInt);
    { Min if there is none }
    function BaselineOf(Direction: TGridTrackDirection; Group: TBaselineGroup; SetIndex: LongInt): TLayoutUnit;
    { the largest is kept }
    procedure AddBaseline(Direction: TGridTrackDirection; Group: TBaselineGroup; SetIndex: LongInt;
      const Value: TLayoutUnit);
    property Tracks[Direction: TGridTrackDirection]: TGridTrackCollection read GetTracks;
    property Baselines[Direction: TGridTrackDirection]: TGridTrackBaselines read GetBaselines write SetBaselines;
  end;

  { an item in one direction of the grid whose tracks are sized. That may be one around its own }
  TGridItemAxis = record
    { it is a subgrid without tracks of its own in this direction }
    HasSubgriddedAxis: Boolean;
    { its size counts for the tracks }
    IsConsideredForSizing: Boolean;
    { it is a subgrid; its items are sized in place of it }
    MustConsiderGridItemsForSizing: Boolean;
    { the item runs the other way than the grid does }
    IsOppositeDirectionInRootGrid: Boolean;
    { with safe alignment an item never sticks out at the start }
    IsOverflowSafeSpecified, HasFallbackAlignment: Boolean;
    SpecifiedAlignment, FallbackAlignment: TAxisEdge;
    { what a size of auto means: fill the area, or be as large as the content }
    AutoBehavior: TAutoSizeBehavior;
    { where its baseline is measured from, and along which lines }
    BaselineGroup: TBaselineGroup;
    BaselineWritingMode: TWritingMode;
    { of all tracks that it is in }
    SpanProperties: TTrackSpanProperties;
    SetIndices, RangeIndices: TGridItemIndices;
    { the one that is asked for, unless there is a fallback }
    function Alignment: TAxisEdge;
    function IsOverflowSafe: Boolean;
    function IsBaselineAligned: Boolean;
    function IsBaselineSpecified: Boolean;
    function IsLastBaselineSpecified: Boolean;
    { lines go from left to right, as only what is up and down matters }
    function BaselineWritingDirection: TWritingDirectionMode;
    { the places in the tracks are to be found again }
    procedure ResetIndices;
  end;
  PGridItemAxis = ^TGridItemAxis;

  TGridItem = class(TGarbageCollected)
  public
    { the box, and between which lines it is }
    Box: TLayoutBox;
    Position: TGridArea;
    Axis: array [TGridTrackDirection] of TGridItemAxis;
    { of the grid that it is in, and of the one whose tracks are sized }
    IsParallelWithRootGrid, IsParentSubgrid, IsSubgriddedToParentGrid: Boolean;
    { a column that depends on the height of a row makes the sizes be worked out twice }
    IsSizingDependentOnBlockSize: Boolean;
    { of the grid it is in, for a baseline that nothing gives }
    ParentGridFontBaseline: TFontBaseline;
    { the last two: are the items of this one to be sized in place of it, if it is a subgrid? }
    constructor Create(ABox: TLayoutBox; ParentStyle, RootStyle: TComputedStyle; MustConsiderForColumns: Boolean =
      False; MustConsiderForRows: Boolean = False);
    procedure Trace(Visitor: TVisitor); override;
    { without tracks of its own in at least one direction }
    function IsSubgrid: Boolean;
    { between which lines it is in that direction }
    function Span(Direction: TGridTrackDirection): TGridSpan;
    function StartLine(Direction: TGridTrackDirection): LongInt;
    function EndLine(Direction: TGridTrackDirection): LongInt;
    function SpanSize(Direction: TGridTrackDirection): LongInt;
    function MustCachePlacementIndices(Direction: TGridTrackDirection): Boolean;
    { of this subgrid: which of its directions is that one of the root grid? The other way round it is the same }
    function RelativeDirectionInSubgrid(Direction: TGridTrackDirection): TGridTrackDirection;
    { without a baseline of its own, one whose height depends on the tracks cannot say how high they are }
    procedure SetAlignmentFallback(Direction: TGridTrackDirection; HasSynthesizedBaseline: Boolean);
    procedure ResetPlacementIndices;
    procedure ComputeSetIndices(Tracks: TGridTrackCollection);
    { kIndefiniteSize if that is not known yet }
    function CalculateAvailableSize(Tracks: TGridTrackCollection; out StartOffset: TLayoutUnit): TLayoutUnit;
  end;

  TGridItems = class(TGarbageCollected)
  private
    { more room than items, so that adding is cheap }
    FItems: TArray<TGridItem>;
    FCount, FOwnCount: LongInt;
    function GetItem(Index: LongInt): TGridItem;
  public
    procedure Trace(Visitor: TVisitor); override;
    { its own before those of subgrids }
    procedure Add(Item: TGridItem);
    { by the property order }
    procedure Sort;
    { with those of its subgrids }
    property Count: LongInt read FCount;
    property OwnCount: LongInt read FOwnCount;
    property Items[Index: LongInt]: TGridItem read GetItem; default;
  end;

  { an item, and the tracks of the grid that it is directly in }
  TSubgriddedItem = record
    Item: TGridItem;
    ParentData: TGridLayoutData;
    ParentWritingMode: TWritingMode;
    { where the grid runs another way than the one that asks, columns and rows change places }
    constructor Create(AItem: TGridItem; AParentData: TGridLayoutData; AParentWritingMode: TWritingMode);
    class function None: TSubgriddedItem; static;
    function IsSubgrid: Boolean;
    { Direction is that of a grid with ContainerMode }
    function Tracks(Direction: TGridTrackDirection; ContainerMode: TWritingMode): TGridTrackCollection;
  end;

  { one node of a tree and all below it }
  TGridSubtreePlace = record
    Root, ParentEnd: LongInt;
    class function None: TGridSubtreePlace; static;
    class function Create(ARoot, AParentEnd: LongInt): TGridSubtreePlace; static;
    function IsNull: Boolean; inline;
  end;

  { all tracks when their sizes are known }
  TGridLayoutTree = class(TGarbageCollected)
  private type
    TNode = record
      Data: TGridLayoutData;
      SubtreeSize: LongInt;
      { sizes in it are not known yet }
      HasUnresolvedGeometry: Boolean;
    end;
  private
    FNodes: TArray<TNode>;
  { a node comes before all that are in it }
  public
    procedure Trace(Visitor: TVisitor); override;
  end;

  { what a subgrid gets with its constraint space }
  TGridLayoutSubtree = class(TConstraintSpaceData)
  private
    FTree: TGridLayoutTree;
    FPlace: TGridSubtreePlace;
  public
    constructor Create(Tree: TGridLayoutTree; Root: LongInt = 0);
    constructor CreateAt(Tree: TGridLayoutTree; const Place: TGridSubtreePlace);
    procedure Trace(Visitor: TVisitor); override;
    { the same tree with the same numbers, though maybe another object }
    function IsSame(Other: TConstraintSpaceData): Boolean; override;
    { nil if there is none }
    function FirstChild: TGridLayoutSubtree;
    function NextSibling: TGridLayoutSubtree;
    function HasUnresolvedGeometry: Boolean;
    function LayoutData: TGridLayoutData;
  end;

  TGridSizingTree = class(TGarbageCollected)
  private type
    { a grid with its items while sizes are worked out }
    TNode = record
      Items: TGridItems;
      Data: TGridLayoutData;
      SubtreeSize: LongInt;
      WritingMode: TWritingMode;
    end;
    { which item of which node }
    TItemPlace = record
      ItemIndex, GridIndex: LongInt;
    end;
  private
    FNodes: TArray<TNode>;
    { from a box to its node, and from an item to where it is }
    FIndexOfGrid: THashMap<TLayoutBox, LongInt>;
    FPlaceOfItem: THashMap<TLayoutBox, TItemPlace>;
  public
    procedure Trace(Visitor: TVisitor); override;
    { before anything that is in it }
    procedure AddGrid(Box: TLayoutBox);
    { after that }
    procedure SetGridData(Box: TLayoutBox; Items: TGridItems; Data: TGridLayoutData);
    { those of the grid at the top }
    function Items: TGridItems;
    function LayoutData: TGridLayoutData;
    { makes the tree that goes into the constraint spaces }
    function FinalizeTree: TGridLayoutTree;
  end;

  { a node, and with it all subgrids in it }
  TGridSizingSubtree = record
  private
    FTree: TGridSizingTree;
    FPlace: TGridSubtreePlace;
  public
    class function Create(Tree: TGridSizingTree; Root: LongInt = 0): TGridSizingSubtree; static;
    class function None: TGridSizingSubtree; static;
    function IsNull: Boolean;
    function FirstChild: TGridSizingSubtree;
    function NextSibling: TGridSizingSubtree;
    { where an item from a subgrid really is }
    function LookupSubgriddedItem(Item: TGridItem): TSubgriddedItem;
    { for one that is an item of this node }
    function IndexOfSubgrid(Subgrid: TGridItem): LongInt;
    function SubtreeOf(Subgrid: TGridItem): TGridSizingSubtree;
    function Items: TGridItems;
    function LayoutData: TGridLayoutData;
  end;

{ is that a direction of ParentStyle's grid, and where in it is the side of an item? }
function ItemAxisEdge(const ItemMode: TWritingDirectionMode; Side: TPhysicalDirection): TAxisEdge;

implementation

uses
  blink.text_direction, blink.css_value, blink.css_value_keywords, blink.length, blink.layout_style,
  blink.style_alignment;

type
  Dir = TGridTrackDirection;

const
  kNoIndices: TGridItemIndices = (First: kNoIndex; Last: kNoIndex);

{ --- TGridLayoutData --- }

function TGridLayoutData.GetTracks(Direction: TGridTrackDirection): TGridTrackCollection;
begin
  Result := FTracks[Direction];
end;

function TGridLayoutData.GetBaselines(Direction: TGridTrackDirection): TGridTrackBaselines;
begin
  Result := FBaselines[Direction];
end;

procedure TGridLayoutData.SetBaselines(Direction: TGridTrackDirection; Value: TGridTrackBaselines);
begin
  FBaselines[Direction] := Value;
end;

procedure TGridLayoutData.Trace(Visitor: TVisitor);
var
  Direction: TGridTrackDirection;
begin
  for Direction := Low(Direction) to High(Direction) do
  begin
    Visitor.Trace(FTracks[Direction]);
    Visitor.Trace(FBaselines[Direction]);
  end;
end;

function TGridLayoutData.Copy: TGridLayoutData;
var
  Direction: TGridTrackDirection;
begin
  Result := TGridLayoutData.Create;
  for Direction := Low(Direction) to High(Direction) do
  begin
    { tracks are shared, since they do not change any more }
    Result.FTracks[Direction] := FTracks[Direction];
    if FBaselines[Direction] <> nil then
      Result.FBaselines[Direction] := FBaselines[Direction].Copy;
  end;
end;

function TGridLayoutData.IsSame(Other: TGridLayoutData): Boolean;
var
  Direction: TGridTrackDirection;
begin
  for Direction := Low(Direction) to High(Direction) do
  begin
    { the same object is the usual case }
    if FTracks[Direction] <> Other.FTracks[Direction] then
      if (FTracks[Direction] = nil) or (Other.FTracks[Direction] = nil) or
        not FTracks[Direction].IsSame(Other.FTracks[Direction]) then
        Exit(False);
    if FBaselines[Direction] <> Other.FBaselines[Direction] then
      if (FBaselines[Direction] = nil) or (Other.FBaselines[Direction] = nil) or
        not FBaselines[Direction].IsSame(Other.FBaselines[Direction]) then
        Exit(False);
  end;
  Result := True;
end;

function TGridLayoutData.HasSubgriddedAxis(Direction: TGridTrackDirection): Boolean;
begin
  { tracks that are being sized are its own }
  Result := (FTracks[Direction] = nil) or not FTracks[Direction].IsForSizing;
end;

function TGridLayoutData.IsSubgridWithStandaloneAxis(Direction: TGridTrackDirection): Boolean;
var
  Other: TGridTrackDirection;
begin
  Other := OtherDirection(Direction);
  Result := not HasSubgriddedAxis(Direction) and (FTracks[Other] <> nil) and HasSubgriddedAxis(Other);
end;

function TGridLayoutData.SizingCollection(Direction: TGridTrackDirection): TGridSizingTrackCollection;
begin
  Assert(not HasSubgriddedAxis(Direction));
  Result := TGridSizingTrackCollection(FTracks[Direction]);
end;

procedure TGridLayoutData.SetTrackCollection(Tracks: TGridTrackCollection);
begin
  FTracks[Tracks.Direction] := Tracks;
end;

function TGridLayoutData.OnlySubgriddedCollection: TGridTrackCollection;
begin
  if HasSubgriddedAxis(Dir.kForColumns) then
    Result := FTracks[Dir.kForColumns]
  else
    Result := FTracks[Dir.kForRows];
end;

function TGridLayoutData.HasIndefiniteSet: Boolean;
begin
  Result := ((FTracks[Dir.kForColumns] <> nil) and FTracks[Dir.kForColumns].HasIndefiniteSet) or
    ((FTracks[Dir.kForRows] <> nil) and FTracks[Dir.kForRows].HasIndefiniteSet);
end;

function TGridLayoutData.HasBaselines(Direction: TGridTrackDirection): Boolean;
begin
  Result := FBaselines[Direction] <> nil;
end;

procedure TGridLayoutData.ResetBaselines(Direction: TGridTrackDirection; SetCount: LongInt);
begin
  if FBaselines[Direction] = nil then
    FBaselines[Direction] := TGridTrackBaselines.Create;
  FBaselines[Direction].Reset(SetCount);
end;

function TGridLayoutData.BaselineOf(Direction: TGridTrackDirection; Group: TBaselineGroup; SetIndex: LongInt):
  TLayoutUnit;
begin
  { no list, or it is not that long }
  if (FBaselines[Direction] = nil) or (SetIndex >= Length(FBaselines[Direction].Major)) then
    Result := TLayoutUnit.Min
  else if Group = TBaselineGroup.kMajor then
    Result := FBaselines[Direction].Major[SetIndex]
  else
    Result := FBaselines[Direction].Minor[SetIndex];
end;

procedure TGridLayoutData.AddBaseline(Direction: TGridTrackDirection; Group: TBaselineGroup; SetIndex: LongInt;
  const Value: TLayoutUnit);
begin
  { only one that is further from the edge counts }
  if Value <= BaselineOf(Direction, Group, SetIndex) then
    Exit;
  if Group = TBaselineGroup.kMajor then
    FBaselines[Direction].Major[SetIndex] := Value
  else
    FBaselines[Direction].Minor[SetIndex] := Value;
end;

{ --- TGridItemAxis --- }

function TGridItemAxis.Alignment: TAxisEdge;
begin
  if HasFallbackAlignment then
    Result := FallbackAlignment
  else
    Result := SpecifiedAlignment;
end;

function TGridItemAxis.IsOverflowSafe: Boolean;
begin
  Result := HasFallbackAlignment or IsOverflowSafeSpecified;
end;

function TGridItemAxis.IsBaselineAligned: Boolean;
begin
  Result := Alignment in [TAxisEdge.kFirstBaseline, TAxisEdge.kLastBaseline];
end;

function TGridItemAxis.IsBaselineSpecified: Boolean;
begin
  Result := SpecifiedAlignment in [TAxisEdge.kFirstBaseline, TAxisEdge.kLastBaseline];
end;

function TGridItemAxis.IsLastBaselineSpecified: Boolean;
begin
  Result := SpecifiedAlignment = TAxisEdge.kLastBaseline;
end;

function TGridItemAxis.BaselineWritingDirection: TWritingDirectionMode;
begin
  Result := TWritingDirectionMode.Create(BaselineWritingMode, TTextDirection.kLtr);
end;

procedure TGridItemAxis.ResetIndices;
begin
  SetIndices := kNoIndices;
  RangeIndices := kNoIndices;
end;

{ --- TGridItem --- }

function ItemAxisEdge(const ItemMode: TWritingDirectionMode; Side: TPhysicalDirection): TAxisEdge;
begin
  { the first side on either axis is a start }
  if (Side = ItemMode.InlineStart) or (Side = ItemMode.BlockStart) then
    Result := TAxisEdge.kStart
  else
    Result := TAxisEdge.kEnd;
end;

procedure AlignItem(var Axis: TGridItemAxis; Direction: TGridTrackDirection; Box: TLayoutBox;
  ParentStyle, RootStyle: TComputedStyle);
var
  Style: TComputedStyle;
  RootMode: TWritingDirectionMode;
  Alignment: TSelfAlignment;
  StartSide, EndSide: TLogicalDirection;
  IsStartAuto, IsEndAuto: Boolean;

  { self-start and self-end go by the item, all others by the grid }
  function Edge: TAxisEdge;
  begin
    case Alignment.Position of
      TItemPosition.kSelfStart:
        if Direction = Dir.kForColumns then
          Result := ItemAxisEdge(Style.GetWritingDirection, RootMode.InlineStart)
        else
          Result := ItemAxisEdge(Style.GetWritingDirection, RootMode.BlockStart);
      TItemPosition.kSelfEnd:
        if Direction = Dir.kForColumns then
          Result := ItemAxisEdge(Style.GetWritingDirection, RootMode.InlineEnd)
        else
          Result := ItemAxisEdge(Style.GetWritingDirection, RootMode.BlockEnd);
      TItemPosition.kCenter:
        Result := TAxisEdge.kCenter;
      TItemPosition.kEnd, TItemPosition.kFlexEnd:
        Result := TAxisEdge.kEnd;
      TItemPosition.kBaseline:
        Result := TAxisEdge.kFirstBaseline;
      TItemPosition.kLastBaseline:
        Result := TAxisEdge.kLastBaseline;
      { left and right by the direction of the text }
      TItemPosition.kLeft:
        if RootMode.IsLtr then
          Result := TAxisEdge.kStart
        else
          Result := TAxisEdge.kEnd;
      TItemPosition.kRight:
        if RootMode.IsRtl then
          Result := TAxisEdge.kStart
        else
          Result := TAxisEdge.kEnd;
    else
      { stretch and normal begin at the start }
      Result := TAxisEdge.kStart;
    end;
  end;

begin
  Style := Box.Style;
  if Axis.HasSubgriddedAxis then
  begin
    { a subgrid is as large as its tracks }
    Axis.AutoBehavior := TAutoSizeBehavior.kStretchImplicit;
    Axis.IsOverflowSafeSpecified := True;
    Axis.SpecifiedAlignment := TAxisEdge.kStart;
    Exit;
  end;
  RootMode := RootStyle.GetWritingDirection;
  { a grid that runs across the one with the tracks swaps justify-self and align-self }
  if (Direction = Dir.kForColumns) = IsParallelWritingMode(RootMode.WritingMode, ParentStyle.GetWritingMode) then
    Alignment := ResolvedJustifySelf(Style, TItemPosition.kNormal, ParentStyle)
  else
    Alignment := ResolvedAlignSelf(Style, TItemPosition.kNormal, ParentStyle);
  Axis.AutoBehavior := TAutoSizeBehavior.kFitContent;
  Axis.IsOverflowSafeSpecified := Alignment.Overflow = TOverflowAlignment.kSafe;

  { margins that are auto come before any alignment }
  if Style.MayHaveMargin and not Box.IsOutOfFlow then
  begin
    if Direction = Dir.kForColumns then
    begin
      StartSide := TLogicalDirection.kInlineStart;
      EndSide := TLogicalDirection.kInlineEnd;
    end
    else
    begin
      StartSide := TLogicalDirection.kBlockStart;
      EndSide := TLogicalDirection.kBlockEnd;
    end;
    IsStartAuto := Style.MarginsFor(RootMode, StartSide).IsAuto;
    IsEndAuto := Style.MarginsFor(RootMode, EndSide).IsAuto;
    if IsStartAuto or IsEndAuto then
    begin
      Axis.IsOverflowSafeSpecified := True;
      { what is free goes to the margins, so the side without one is where the item is }
      if IsStartAuto and IsEndAuto then
        Axis.SpecifiedAlignment := TAxisEdge.kCenter
      else if IsStartAuto then
        Axis.SpecifiedAlignment := TAxisEdge.kEnd
      else
        Axis.SpecifiedAlignment := TAxisEdge.kStart;
      Exit;
    end;
  end;

  { an image keeps its size, unless it is told to stretch }
  if Alignment.Position = TItemPosition.kStretch then
    Axis.AutoBehavior := TAutoSizeBehavior.kStretchExplicit
  else if (Alignment.Position = TItemPosition.kNormal) and not Box.IsReplaced then
    Axis.AutoBehavior := TAutoSizeBehavior.kStretchImplicit;
  Axis.SpecifiedAlignment := Edge;
end;

constructor TGridItem.Create(ABox: TLayoutBox; ParentStyle, RootStyle: TComputedStyle;
  MustConsiderForColumns, MustConsiderForRows: Boolean);
var
  Template: array [TGridTrackDirection] of Boolean;
  Direction: TGridTrackDirection;
  Item: PGridItemAxis;
  RootMode: TWritingDirectionMode;
  Style: TComputedStyle;

  { is it the word subgrid? }
  function IsSubgridded(Value: TCSSValue): Boolean;
  begin
    Result := ConvertGridTrackList(Value).IsSubgridded;
  end;

begin
  inherited Create;
  Box := ABox;
  Style := Box.Style;
  ParentGridFontBaseline := ParentStyle.GetFontBaseline;
  { the places are found later }
  Position := TGridArea.Create(TGridSpan.Indefinite, TGridSpan.Indefinite);
  RootMode := RootStyle.GetWritingDirection;
  IsParallelWithRootGrid := IsParallelWritingMode(RootMode.WritingMode, Style.GetWritingMode);

  { one that is contained cannot be a subgrid, as nothing in it may matter outside }
  Template[Dir.kForColumns] := False;
  Template[Dir.kForRows] := False;
  if Box.IsGrid and not Box.ShouldApplyLayoutContainment and not Box.ShouldApplyPaintContainment and
    not Style.IsSizeContainer then
  begin
    Template[Dir.kForColumns] := IsSubgridded(Style.GridTemplateColumns);
    Template[Dir.kForRows] := IsSubgridded(Style.GridTemplateRows);
  end;
  for Direction := Low(Direction) to High(Direction) do
  begin
    Item := @Axis[Direction];
    Item^.ResetIndices;
    { its columns may be the rows of the grid with the tracks }
    if IsParallelWithRootGrid then
      Item^.HasSubgriddedAxis := Template[Direction]
    else
      Item^.HasSubgriddedAxis := Template[OtherDirection(Direction)];
    AlignItem(Item^, Direction, Box, ParentStyle, RootStyle);
    { rows for an item whose lines run along the other axis have their baselines there }
    Item^.BaselineWritingMode := DetermineBaselineWritingMode(RootMode, Style.GetWritingMode,
      Direction = Dir.kForRows);
    Item^.BaselineGroup := DetermineBaselineGroup(RootMode, Item^.BaselineWritingMode, Direction = Dir.kForRows,
      Item^.SpecifiedAlignment = TAxisEdge.kLastBaseline);
  end;
  { does its start lie at the end of the grid? }
  Axis[Dir.kForColumns].IsOppositeDirectionInRootGrid :=
    ItemAxisEdge(Style.GetWritingDirection, RootMode.InlineStart) = TAxisEdge.kEnd;
  Axis[Dir.kForRows].IsOppositeDirectionInRootGrid :=
    ItemAxisEdge(Style.GetWritingDirection, RootMode.BlockStart) = TAxisEdge.kEnd;
  { of a subgrid the items count, and not itself }
  if MustConsiderForColumns then
  begin
    Axis[Dir.kForColumns].MustConsiderGridItemsForSizing := Axis[Dir.kForColumns].HasSubgriddedAxis;
    Axis[Dir.kForColumns].IsConsideredForSizing := not Axis[Dir.kForColumns].HasSubgriddedAxis;
  end;
  if MustConsiderForRows then
  begin
    Axis[Dir.kForRows].MustConsiderGridItemsForSizing := Axis[Dir.kForRows].HasSubgriddedAxis;
    Axis[Dir.kForRows].IsConsideredForSizing := not Axis[Dir.kForRows].HasSubgriddedAxis;
  end;
end;

procedure TGridItem.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Box);
end;

function TGridItem.IsSubgrid: Boolean;
begin
  Result := Axis[Dir.kForColumns].HasSubgriddedAxis or Axis[Dir.kForRows].HasSubgriddedAxis;
end;

function TGridItem.Span(Direction: TGridTrackDirection): TGridSpan;
begin
  Result := Position.Span(Direction = Dir.kForColumns);
end;

function TGridItem.StartLine(Direction: TGridTrackDirection): LongInt;
begin
  Result := Span(Direction).StartLine;
end;

function TGridItem.EndLine(Direction: TGridTrackDirection): LongInt;
begin
  Result := Span(Direction).EndLine;
end;

function TGridItem.SpanSize(Direction: TGridTrackDirection): LongInt;
begin
  Result := Span(Direction).SpanSize;
end;

function TGridItem.MustCachePlacementIndices(Direction: TGridTrackDirection): Boolean;
begin
  { one that only counts in the other direction needs no places here }
  Result := not IsSubgriddedToParentGrid or Axis[Direction].IsConsideredForSizing or
    Axis[Direction].MustConsiderGridItemsForSizing;
end;

function TGridItem.RelativeDirectionInSubgrid(Direction: TGridTrackDirection): TGridTrackDirection;
begin
  if IsParallelWithRootGrid then
    Result := Direction
  else
    Result := OtherDirection(Direction);
end;

procedure TGridItem.SetAlignmentFallback(Direction: TGridTrackDirection; HasSynthesizedBaseline: Boolean);
var
  Item: PGridItemAxis;
  Style: TComputedStyle;
  DependsOnTracks: Boolean;
begin
  Item := @Axis[Direction];
  if not Item^.IsBaselineSpecified then
    Exit;
  Item^.HasFallbackAlignment := False;
  { only a made up baseline is a problem, and only if the tracks go by their content }
  if not HasSynthesizedBaseline or
    (Item^.SpanProperties * [TTrackSpanProperty.kHasIntrinsicTrack, TTrackSpanProperty.kHasFlexibleTrack] = []) then
    Exit;
  Style := Box.Style;
  { is it the height or the width of the item? }
  if IsParallelWithRootGrid = (Direction = Dir.kForRows) then
    DependsOnTracks := Style.LogicalHeight.HasPercentOrStretch or Style.LogicalMinHeight.HasPercentOrStretch or
      Style.LogicalMaxHeight.HasPercentOrStretch
  else
    DependsOnTracks := Style.LogicalWidth.HasPercentOrStretch or Style.LogicalMinWidth.HasPercentOrStretch or
      Style.LogicalMaxWidth.HasPercentOrStretch;
  if not DependsOnTracks then
    Exit;
  Item^.HasFallbackAlignment := True;
  { it goes to the edge that its baselines are measured from }
  if Item^.BaselineGroup = TBaselineGroup.kMajor then
    Item^.FallbackAlignment := TAxisEdge.kStart
  else
    Item^.FallbackAlignment := TAxisEdge.kEnd;
end;

procedure TGridItem.ResetPlacementIndices;
begin
  Axis[Dir.kForColumns].ResetIndices;
  Axis[Dir.kForRows].ResetIndices;
end;

procedure TGridItem.ComputeSetIndices(Tracks: TGridTrackCollection);
var
  Item: PGridItemAxis;
begin
  Item := @Axis[Tracks.Direction];
  { the ranges need to be looked for only once }
  if Item^.RangeIndices.First = kNoIndex then
  begin
    Item^.RangeIndices.First := Tracks.RangeIndexFromGridLine(StartLine(Tracks.Direction));
    Item^.RangeIndices.Last := Tracks.RangeIndexFromGridLine(EndLine(Tracks.Direction) - 1);
  end;
  Item^.SetIndices.First := Tracks.RangeBeginSetIndex(Item^.RangeIndices.First);
  { the one after the last }
  Item^.SetIndices.Last := Tracks.RangeBeginSetIndex(Item^.RangeIndices.Last) +
    Tracks.RangeSetCount(Item^.RangeIndices.Last);
end;

function TGridItem.CalculateAvailableSize(Tracks: TGridTrackCollection; out StartOffset: TLayoutUnit): TLayoutUnit;
var
  Sets: TGridItemIndices;
begin
  Sets := Axis[Tracks.Direction].SetIndices;
  StartOffset := Tracks.GetSetOffset(Sets.First);
  Result := Tracks.CalculateSetSpanSize(Sets.First, Sets.Last);
  { far too large for a layout unit }
  if Result.MightBeSaturated then
    Result := LayoutUnit(0);
end;

{ --- TGridItems --- }

function TGridItems.GetItem(Index: LongInt): TGridItem;
begin
  Assert(Index < FCount);
  Result := FItems[Index];
end;

procedure TGridItems.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  for I := 0 to FCount - 1 do
    Visitor.Trace(FItems[I]);
end;

procedure TGridItems.Add(Item: TGridItem);
begin
  { items of subgrids may only come after all others }
  if not Item.IsSubgriddedToParentGrid then
  begin
    Assert(FOwnCount = FCount);
    Inc(FOwnCount);
  end;
  { grows to twice the size, so that adding stays cheap }
  if FCount = Length(FItems) then
    SetLength(FItems, FCount * 2 + 8);
  FItems[FCount] := Item;
  Inc(FCount);
end;

procedure TGridItems.Sort;
var
  I, Place: LongInt;
  Item: TGridItem;
begin
  { one after the other to its place, as most are in order already. Those with the same order stay as they are }
  for I := 1 to FCount - 1 do
  begin
    Item := FItems[I];
    Place := I;
    while (Place > 0) and (FItems[Place - 1].Box.Style.Order > Item.Box.Style.Order) do
    begin
      FItems[Place] := FItems[Place - 1];
      Dec(Place);
    end;
    FItems[Place] := Item;
  end;
end;

{ --- TSubgriddedItem --- }

constructor TSubgriddedItem.Create(AItem: TGridItem; AParentData: TGridLayoutData; AParentWritingMode: TWritingMode);
begin
  Item := AItem;
  ParentData := AParentData;
  ParentWritingMode := AParentWritingMode;
end;

class function TSubgriddedItem.None: TSubgriddedItem;
begin
  Result := TSubgriddedItem.Create(nil, nil, TWritingMode.kHorizontalTb);
end;

function TSubgriddedItem.IsSubgrid: Boolean;
begin
  Result := (Item <> nil) and Item.IsSubgrid;
end;

function TSubgriddedItem.Tracks(Direction: TGridTrackDirection; ContainerMode: TWritingMode): TGridTrackCollection;
begin
  { the parent's columns are the rows of a container that runs across it }
  if IsParallelWritingMode(ContainerMode, ParentWritingMode) then
    Result := ParentData.Tracks[Direction]
  else
    Result := ParentData.Tracks[OtherDirection(Direction)];
end;

{ --- TGridSubtreePlace --- }

class function TGridSubtreePlace.None: TGridSubtreePlace;
begin
  Result.Root := kNoIndex;
  Result.ParentEnd := kNoIndex;
end;

class function TGridSubtreePlace.Create(ARoot, AParentEnd: LongInt): TGridSubtreePlace;
begin
  { no node is there }
  if ARoot >= AParentEnd then
    Exit(TGridSubtreePlace.None);
  Result.Root := ARoot;
  Result.ParentEnd := AParentEnd;
end;

function TGridSubtreePlace.IsNull: Boolean;
begin
  Result := Root = kNoIndex;
end;

{ --- TGridLayoutTree and TGridLayoutSubtree --- }

procedure TGridLayoutTree.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(FNodes) do
    Visitor.Trace(FNodes[I].Data);
end;

constructor TGridLayoutSubtree.Create(Tree: TGridLayoutTree; Root: LongInt);
begin
  CreateAt(Tree, TGridSubtreePlace.Create(Root, Root + Tree.FNodes[Root].SubtreeSize));
end;

constructor TGridLayoutSubtree.CreateAt(Tree: TGridLayoutTree; const Place: TGridSubtreePlace);
begin
  inherited Create;
  FTree := Tree;
  FPlace := Place;
end;

procedure TGridLayoutSubtree.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FTree);
end;

function TGridLayoutSubtree.IsSame(Other: TConstraintSpaceData): Boolean;
var
  Subtree: TGridLayoutSubtree;
  I, Size: LongInt;
begin
  if not (Other is TGridLayoutSubtree) then
    Exit(False);
  Subtree := TGridLayoutSubtree(Other);
  { the node, and how many are below it }
  Size := FTree.FNodes[FPlace.Root].SubtreeSize;
  if Size <> Subtree.FTree.FNodes[Subtree.FPlace.Root].SubtreeSize then
    Exit(False);
  for I := 0 to Size - 1 do
    if not FTree.FNodes[FPlace.Root + I].Data.IsSame(Subtree.FTree.FNodes[Subtree.FPlace.Root + I].Data) then
      Exit(False);
  Result := True;
end;

function TGridLayoutSubtree.FirstChild: TGridLayoutSubtree;
var
  Place: TGridSubtreePlace;
begin
  { the first child is right after its parent }
  Place := TGridSubtreePlace.Create(FPlace.Root + 1, FPlace.Root + FTree.FNodes[FPlace.Root].SubtreeSize);
  if Place.IsNull then
    Result := nil
  else
    Result := TGridLayoutSubtree.CreateAt(FTree, Place);
end;

function TGridLayoutSubtree.NextSibling: TGridLayoutSubtree;
var
  Place: TGridSubtreePlace;
begin
  { the next one is after all that is below this node }
  Place := TGridSubtreePlace.Create(FPlace.Root + FTree.FNodes[FPlace.Root].SubtreeSize, FPlace.ParentEnd);
  if Place.IsNull then
    Result := nil
  else
    Result := TGridLayoutSubtree.CreateAt(FTree, Place);
end;

function TGridLayoutSubtree.HasUnresolvedGeometry: Boolean;
begin
  Result := FTree.FNodes[FPlace.Root].HasUnresolvedGeometry;
end;

function TGridLayoutSubtree.LayoutData: TGridLayoutData;
begin
  Result := FTree.FNodes[FPlace.Root].Data;
end;

{ --- TGridSizingTree --- }

procedure TGridSizingTree.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  { the boxes in the maps are those of the items }
  for I := 0 to High(FNodes) do
  begin
    Visitor.Trace(FNodes[I].Items);
    Visitor.Trace(FNodes[I].Data);
  end;
end;

procedure TGridSizingTree.AddGrid(Box: TLayoutBox);
begin
  Assert(not FIndexOfGrid.Contains(Box));
  FIndexOfGrid.Insert(Box, Length(FNodes));
  SetLength(FNodes, Length(FNodes) + 1);
  FNodes[High(FNodes)].SubtreeSize := 1;
end;

procedure TGridSizingTree.SetGridData(Box: TLayoutBox; Items: TGridItems; Data: TGridLayoutData);
var
  I, Index: LongInt;
  Place: TItemPlace;
begin
  Index := FIndexOfGrid.At(Box);
  Place.GridIndex := Index;
  { the children are in the tree already, so the size of each is known }
  for I := 0 to Items.OwnCount - 1 do
  begin
    if Items[I].IsSubgrid then
      Inc(FNodes[Index].SubtreeSize, FNodes[FIndexOfGrid.At(Items[I].Box)].SubtreeSize);
    { in a direction that is not its own it counts for a grid around this one }
    if (Data.HasSubgriddedAxis(Dir.kForColumns) and not Items[I].Axis[Dir.kForColumns].HasSubgriddedAxis) or
      (Data.HasSubgriddedAxis(Dir.kForRows) and not Items[I].Axis[Dir.kForRows].HasSubgriddedAxis) then
    begin
      Place.ItemIndex := I;
      FPlaceOfItem.Insert(Items[I].Box, Place);
    end;
  end;
  FNodes[Index].Items := Items;
  FNodes[Index].Data := Data;
  FNodes[Index].WritingMode := Box.Style.GetWritingMode;
end;

function TGridSizingTree.Items: TGridItems;
begin
  Result := FNodes[0].Items;
end;

function TGridSizingTree.LayoutData: TGridLayoutData;
begin
  Result := FNodes[0].Data;
end;

function TGridSizingTree.FinalizeTree: TGridLayoutTree;
var
  I, J, SubtreeEnd: LongInt;
  Data: TGridLayoutData;
begin
  Result := TGridLayoutTree.Create;
  SetLength(Result.FNodes, Length(FNodes));
  { from the last to the first, so that children are done before their parent }
  for I := High(FNodes) downto 0 do
  begin
    Data := FNodes[I].Data;
    { baselines are worked out again in the same place }
    if Data.HasBaselines(Dir.kForColumns) or Data.HasBaselines(Dir.kForRows) then
      Data := Data.Copy;
    Result.FNodes[I].Data := Data;
    Result.FNodes[I].SubtreeSize := FNodes[I].SubtreeSize;
    Result.FNodes[I].HasUnresolvedGeometry := Data.HasIndefiniteSet;
    { a grid is unresolved if any subgrid in it is }
    SubtreeEnd := I + FNodes[I].SubtreeSize;
    J := I + 1;
    while (J < SubtreeEnd) and not Result.FNodes[I].HasUnresolvedGeometry do
    begin
      Result.FNodes[I].HasUnresolvedGeometry := Result.FNodes[J].HasUnresolvedGeometry;
      Inc(J, FNodes[J].SubtreeSize);
    end;
  end;
end;

{ --- TGridSizingSubtree --- }

class function TGridSizingSubtree.Create(Tree: TGridSizingTree; Root: LongInt): TGridSizingSubtree;
begin
  Result.FTree := Tree;
  Result.FPlace := TGridSubtreePlace.Create(Root, Root + Tree.FNodes[Root].SubtreeSize);
end;

class function TGridSizingSubtree.None: TGridSizingSubtree;
begin
  Result.FTree := nil;
  Result.FPlace := TGridSubtreePlace.None;
end;

function TGridSizingSubtree.IsNull: Boolean;
begin
  Result := FPlace.IsNull;
end;

function TGridSizingSubtree.FirstChild: TGridSizingSubtree;
begin
  Result.FTree := FTree;
  Result.FPlace := TGridSubtreePlace.Create(FPlace.Root + 1, FPlace.Root + FTree.FNodes[FPlace.Root].SubtreeSize);
end;

function TGridSizingSubtree.NextSibling: TGridSizingSubtree;
begin
  Result.FTree := FTree;
  Result.FPlace := TGridSubtreePlace.Create(FPlace.Root + FTree.FNodes[FPlace.Root].SubtreeSize, FPlace.ParentEnd);
end;

function TGridSizingSubtree.LookupSubgriddedItem(Item: TGridItem): TSubgriddedItem;
var
  Place: TGridSizingTree.TItemPlace;
begin
  { only items that count in another grid are in the map }
  Assert(FTree.FPlaceOfItem.Contains(Item.Box));
  Place := FTree.FPlaceOfItem.At(Item.Box);
  Result := TSubgriddedItem.Create(FTree.FNodes[Place.GridIndex].Items[Place.ItemIndex],
    FTree.FNodes[Place.GridIndex].Data, FTree.FNodes[Place.GridIndex].WritingMode);
end;

function TGridSizingSubtree.IndexOfSubgrid(Subgrid: TGridItem): LongInt;
begin
  Assert(FTree.FIndexOfGrid.Contains(Subgrid.Box));
  Result := FTree.FIndexOfGrid.At(Subgrid.Box);
end;

function TGridSizingSubtree.SubtreeOf(Subgrid: TGridItem): TGridSizingSubtree;
begin
  Result := TGridSizingSubtree.Create(FTree, IndexOfSubgrid(Subgrid));
end;

function TGridSizingSubtree.Items: TGridItems;
begin
  Result := FTree.FNodes[FPlace.Root].Items;
end;

function TGridSizingSubtree.LayoutData: TGridLayoutData;
begin
  Result := FTree.FNodes[FPlace.Root].Data;
end;

end.
