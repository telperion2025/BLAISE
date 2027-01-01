{ blink.grid_layout_utils - small parts of the layout of grids: where tracks are, how often they are repeated, and the
  baselines of items. After Chromium 150's third_party/blink/renderer/core/layout/grid/grid_layout_utils.* and
  grid_baseline_accumulator.h, and AlignmentOffset of core/layout/layout_utils.cc. Copyright 2025-2026 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Tracks in repeat(auto-fill) and repeat(auto-fit) always have a size of their own: only grid-lanes allow others. }
unit blink.grid_layout_utils;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.layout_unit, blink.optional, blink.writing_mode, blink.font_metrics, blink.layout_geometry,
  blink.computed_style, blink.layout_object, blink.constraint_space, blink.layout_result, blink.grid_area,
  blink.grid_track_list, blink.grid_track_collection, blink.grid_data;

type
  { finds the baselines of the grid }
  TGridBaselineAccumulator = record
  private
    FFontBaseline: TFontBaseline;
    { from the first to the last row in which an item is }
    FFirstSet, FLastSet: LongInt;
    { which rows have a baseline, and where it is }
    FFirstMajorSet, FFirstMinorSet, FLastMajorSet, FLastMinorSet: LongInt;
    FFirstMajor, FFirstMinor, FLastMajor, FLastMinor: TLayoutUnit;
    { those of the first and the last item, in case that no row has one }
    FFirstFallback, FLastFallback: TOptionalUnit;
    FFirstPosition, FLastPosition: TGridArea;
  public
    constructor Create(FontBaseline: TFontBaseline);
    { notes the rows of the item, and its own baseline }
    procedure AddItem(Item: TGridItem; Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
      const BlockOffset: TLayoutUnit);
    { once all items are there }
    procedure AddRows(Rows: TGridTrackCollection; Baselines: TGridTrackBaselines);
    function FirstBaseline: TOptionalUnit;
    function LastBaseline: TOptionalUnit;
  end;

{ --- sizes }

{ where Available is not known, the limits of the grid's size without borders and paddings }
procedure ComputeAvailableSizes(Box: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut;
  const Available: TLogicalSize; var MinAvailable, MaxAvailable: TLogicalSize);
{ of repeat(auto-fill) or repeat(auto-fit): as many as there is room for }
function CalculateAutomaticRepetitions(Tracks: TGridTrackList; const GutterSize: TLayoutUnit; Available, MinAvailable,
  MaxAvailable: TLayoutUnit): LongInt;
{ the same in a subgrid, where it is names of lines that are repeated }
function CalculateAutomaticRepetitionsForSubgrid(Tracks: TGridTrackList; SpanSize: LongInt): LongInt;

{ --- where an item is in its area. Baseline: how far down it is if it is aligned by that }
function AlignmentOffset(const ContainerSize, Size, MarginStart, MarginEnd, BaselineOffset: TLayoutUnit;
  Edge: TAxisEdge; IsOverflowSafe: Boolean): TLayoutUnit;

{ --- baselines of items. Mode: Item.Axis[Direction].BaselineWritingDirection }
{ from the edge that the item is aligned to }
function GetLogicalBaseline(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  FontBaseline: TFontBaseline; IsLastBaseline: Boolean): TLayoutUnit;
{ from the edge as well, if the item has no baseline of its own }
function GetSynthesizedLogicalBaseline(Item: TGridItem; const BlockSize: TLayoutUnit; Direction: TGridTrackDirection):
  TLayoutUnit;
{ of the tracks that it is in. Min if there is none }
function GetTrackBaseline(Item: TGridItem; Data: TGridLayoutData; Direction: TGridTrackDirection): TLayoutUnit;
{ adds it to those of its tracks }
procedure StoreItemBaseline(Item: TGridItem; Fragment: TPhysicalBoxFragment; const ExtraMargin: TLayoutUnit;
  Data: TGridLayoutData; Direction: TGridTrackDirection);
{ how far the item goes down or in, so that its baseline is at the common one }
function ComputeBaselineOffset(Item: TGridItem; Data: TGridLayoutData; Fragment: TPhysicalBoxFragment;
  const ContainerMode: TWritingDirectionMode; Direction: TGridTrackDirection; const AvailableSize: TLayoutUnit):
  TLayoutUnit;

{ --- position: absolute }
{ where it would be if it were the only item in an area of ContainerSize. Position.Offset: that of the area }
procedure AlignmentOffsetForOutOfFlow(InlineEdge, BlockEdge: TAxisEdge; const ContainerSize: TLogicalSize;
  var Position: TLogicalStaticPosition);
{ is that in a grid area, and not in the whole grid? }
function IsPlacedWithinGridArea(Grid: TLayoutObject; ItemStyle: TComputedStyle): Boolean;
{ the area of the item. On sides for which it names no line, that of PaddingBox }
function OutOfFlowContainingRect(Grid: TLayoutBox; Data: TGridLayoutData; ItemStyle: TComputedStyle;
  const PaddingBox: TLogicalRect): TLogicalRect;

implementation

uses
  Math, blink.length, blink.length_functions, blink.length_utils, blink.layout_style, blink.baseline_utils,
  blink.grid_placement, blink.grid_node;

type
  Dir = TGridTrackDirection;

{ --- sizes --- }

procedure ComputeAvailableSizes(Box: TLayoutBox; Space: TConstraintSpace; const BorderPadding: TBoxStrut;
  const Available: TLogicalSize; var MinAvailable, MaxAvailable: TLogicalSize);

  { the content is not known yet }
  function UnknownSizes(SizeType: TSizeType): TMinMaxSizesResult;
  begin
    Result := TMinMaxSizesResult.Create(TMinMaxSizes.Create(kIndefiniteSize));
  end;

  { takes off border and padding. Max stays without end }
  procedure SetLimits(const Sizes: TMinMaxSizes; const Sum: TLayoutUnit; var MinSize, MaxSize: TLayoutUnit);
  begin
    MinSize := (Sizes.MinSize - Sum).ClampNegativeToZero;
    MaxSize := Sizes.MaxSize;
    if MaxSize <> TLayoutUnit.Max then
      MaxSize := (MaxSize - Sum).ClampNegativeToZero;
  end;

begin
  if Available.InlineSize = kIndefiniteSize then
    SetLimits(ComputeMinMaxInlineSizes(Space, Box, BorderPadding, TAutoLength.kAuto, UnknownSizes),
      BorderPadding.InlineSum, MinAvailable.InlineSize, MaxAvailable.InlineSize);
  if Available.BlockSize = kIndefiniteSize then
    SetLimits(ComputeInitialMinMaxBlockSizes(Space, Box, BorderPadding), BorderPadding.BlockSum,
      MinAvailable.BlockSize, MaxAvailable.BlockSize);
end;

function CalculateAutomaticRepetitions(Tracks: TGridTrackList; const GutterSize: TLayoutUnit; Available, MinAvailable,
  MaxAvailable: TLayoutUnit): LongInt;
var
  AutoSize, OtherSize, RepeaterSize, Contribution: TLayoutUnit;
  I, J: LongInt;
  IsAuto: Boolean;
  Track: TGridTrackSize;
begin
  { without a size there may be a smallest one, which they must fill. With a largest one they must fit in that }
  if Available = kIndefiniteSize then
    Available := MinAvailable
  else
    { with a size there is no smallest one }
    MaxAvailable := Available;

  AutoSize := LayoutUnit(0);
  OtherSize := LayoutUnit(0);
  for I := 0 to Tracks.RepeaterCount - 1 do
  begin
    { how much one round of the repetition takes, and how much all the rest }
    IsAuto := Tracks.RepeatType[I] in [TGridRepeatType.kAutoFill, TGridRepeatType.kAutoFit];
    RepeaterSize := LayoutUnit(0);
    for J := 0 to Tracks.RepeatSize(I) - 1 do
    begin
      Track := Tracks.RepeatTrackSize(I, J);
      { a track that goes by its content cannot be counted }
      if Track.IsDefinitionIntrinsic then
        Exit(0);
      Contribution := LayoutUnit(0);
      { the larger of the two sizes, if both are fixed }
      if Track.HasFixedMax then
        Contribution := MinimumValueForLength(Track.Max, Available);
      if Track.HasFixedMin then
        if Track.HasFixedMax then
          Contribution := MaxUnit(Contribution, MinimumValueForLength(Track.Min, Available))
        else
          Contribution := MinimumValueForLength(Track.Min, Available);
      { otherwise there might be endlessly many }
      if IsAuto then
        Contribution := MaxUnit(Contribution, LayoutUnit(1));
      RepeaterSize := RepeaterSize + Contribution + GutterSize;
    end;
    if IsAuto then
      AutoSize := RepeaterSize
    else
      { other repetitions are there as often as they say }
      OtherSize := OtherSize + RepeaterSize * Tracks.RepeatCount(I, 0);
  end;
  { there is one gap less than there are tracks }
  OtherSize := OtherSize - GutterSize;

  { those that fit, or those that are needed to fill it }
  if MaxAvailable <> TLayoutUnit.Max then
    Result := ((MaxAvailable - OtherSize) / AutoSize).Floor
  else
    Result := ((Available - OtherSize) / AutoSize).Ceil;
  { there is always one }
  if Result <= 0 then
    Result := 1;
end;

function CalculateAutomaticRepetitionsForSubgrid(Tracks: TGridTrackList; SpanSize: LongInt): LongInt;
begin
  { no room for even one repetition }
  if (Tracks.NonAutoRepeatLineCount > SpanSize) or (Tracks.AutoRepeatTrackCount > SpanSize) then
    Exit(0);
  { a subgrid has one line more than tracks }
  Result := (SpanSize - Tracks.NonAutoRepeatLineCount + 1) div Tracks.AutoRepeatTrackCount;
end;

{ --- offsets --- }

function AlignmentOffset(const ContainerSize, Size, MarginStart, MarginEnd, BaselineOffset: TLayoutUnit;
  Edge: TAxisEdge; IsOverflowSafe: Boolean): TLayoutUnit;
var
  FreeSpace: TLayoutUnit;
begin
  { what is left beside the item and its margins }
  FreeSpace := ContainerSize - Size - MarginStart - MarginEnd;
  if IsOverflowSafe then
    FreeSpace := FreeSpace.ClampNegativeToZero;
  case Edge of
    TAxisEdge.kStart: Result := MarginStart;
    TAxisEdge.kCenter: Result := MarginStart + FreeSpace / 2;
    TAxisEdge.kEnd: Result := MarginStart + FreeSpace;
  { aligned by the baseline }
  else
    Result := BaselineOffset;
  end;
end;

{ how far the first Count tracks of a range reach, with their gaps }
function TrackOffsetInRange(Tracks: TGridTrackCollection; BeginSet, SetCount, Count: LongInt): TLayoutUnit;
var
  I, TracksOfSet, InSet: LongInt;
  Size: TLayoutUnit;
begin
  { collapsed tracks have no sets and no size }
  if (SetCount = 0) or (Count = 0) then
    Exit(LayoutUnit(0));
  Result := Tracks.GutterSize * Count;
  { the sets come in turn }
  for I := 0 to SetCount - 1 do
  begin
    TracksOfSet := Tracks.GetSetTrackCount(BeginSet + I);
    { the size of all tracks of the set together }
    Size := (Tracks.GetSetOffset(BeginSet + I + 1) - Tracks.GetSetOffset(BeginSet + I) -
      Tracks.GutterSize * TracksOfSet).ClampNegativeToZero;
    { how many of the first Count are in this set }
    InSet := Count div SetCount;
    if Count mod SetCount > I then
      Inc(InSet);
    { what cannot be divided goes to the first tracks }
    Result := Result + TLayoutUnit.FromRawValue(Min(InSet, Size.RawValue mod TracksOfSet) +
      InSet * (Size.RawValue div TracksOfSet));
  end;
end;

{ ToEnd: to the end of the track before, not to the beginning of the one after the gap }
function TrackOffset(Tracks: TGridTrackCollection; Range, Count: LongInt; ToEnd: Boolean): TLayoutUnit;
var
  BeginSet, SetCount: LongInt;
begin
  BeginSet := Tracks.RangeBeginSetIndex(Range);
  SetCount := Tracks.RangeSetCount(Range);
  { the end of the range is known without counting }
  if Count = Tracks.RangeTrackCount(Range) then
    Result := Tracks.GetSetOffset(BeginSet + SetCount)
  else
    Result := Tracks.GetSetOffset(BeginSet) + TrackOffsetInRange(Tracks, BeginSet, SetCount, Count);
  if ToEnd and ((SetCount > 0) or (Range > 0)) then
    Result := Result - Tracks.GutterSize;
end;

{ where an area begins that starts at Line }
function TrackStartOffset(Tracks: TGridTrackCollection; Line: LongInt): TLayoutUnit;
var
  Range, Count: LongInt;
begin
  if Tracks.RangeCount = 0 then
    Exit(Tracks.GetSetOffset(0));
  { a line at the very end has no range that begins there }
  if Line < Tracks.EndLineOfImplicitGrid then
    Range := Tracks.RangeIndexFromGridLine(Line)
  else
    Range := Tracks.RangeCount - 1;
  { at the end of the grid there is no gap after it }
  Count := Line - Tracks.RangeStartLine(Range);
  Result := TrackOffset(Tracks, Range, Count, (Count = Tracks.RangeTrackCount(Range)) and
    (Range = Tracks.RangeCount - 1));
end;

function TrackEndOffset(Tracks: TGridTrackCollection; Line: LongInt): TLayoutUnit;
var
  Range: LongInt;
begin
  if Tracks.RangeCount = 0 then
    Exit(Tracks.GetSetOffset(0));
  { no track is before the first line }
  if Line = 0 then
    Exit(TrackOffset(Tracks, 0, 0, False));
  { the track before that line }
  Range := Tracks.RangeIndexFromGridLine(Line - 1);
  Result := TrackOffset(Tracks, Range, Line - Tracks.RangeStartLine(Range), True);
end;

{ --- baselines --- }

function GetLogicalBaseline(Fragment: TPhysicalBoxFragment; const Mode: TWritingDirectionMode;
  FontBaseline: TFontBaseline; IsLastBaseline: Boolean): TLayoutUnit;
begin
  { the last one is measured from the lower edge }
  if IsLastBaseline then
    Result := Fragment.LogicalSize(Mode).BlockSize - LastBaselineOrSynthesize(Fragment, Mode, FontBaseline)
  else
    Result := FirstBaselineOrSynthesize(Fragment, Mode, FontBaseline);
end;

function GetSynthesizedLogicalBaseline(Item: TGridItem; const BlockSize: TLayoutUnit; Direction: TGridTrackDirection):
  TLayoutUnit;
begin
  Result := SynthesizedBaseline(Item.ParentGridFontBaseline,
    Item.Axis[Direction].BaselineWritingDirection.IsFlippedLines, BlockSize);
  if Item.Axis[Direction].IsLastBaselineSpecified then
    Result := BlockSize - Result;
end;

{ which of the sets that it is in }
function BaselineSetOf(const Axis: TGridItemAxis): LongInt;
begin
  { the first set for major, the last one for minor }
  if Axis.BaselineGroup = TBaselineGroup.kMajor then
    Result := Axis.SetIndices.First
  else
    Result := Axis.SetIndices.Last - 1;
end;

function GetTrackBaseline(Item: TGridItem; Data: TGridLayoutData; Direction: TGridTrackDirection): TLayoutUnit;
begin
  Result := Data.BaselineOf(Direction, Item.Axis[Direction].BaselineGroup, BaselineSetOf(Item.Axis[Direction]));
end;

procedure StoreItemBaseline(Item: TGridItem; Fragment: TPhysicalBoxFragment; const ExtraMargin: TLayoutUnit;
  Data: TGridLayoutData; Direction: TGridTrackDirection);
begin
  Data.AddBaseline(Direction, Item.Axis[Direction].BaselineGroup, BaselineSetOf(Item.Axis[Direction]), ExtraMargin +
    GetLogicalBaseline(Fragment, Item.Axis[Direction].BaselineWritingDirection, Item.ParentGridFontBaseline,
    Item.Axis[Direction].IsLastBaselineSpecified));
end;

function ComputeBaselineOffset(Item: TGridItem; Data: TGridLayoutData; Fragment: TPhysicalBoxFragment;
  const ContainerMode: TWritingDirectionMode; Direction: TGridTrackDirection; const AvailableSize: TLayoutUnit):
  TLayoutUnit;
var
  Axis: PGridItemAxis;
begin
  Axis := @Item.Axis[Direction];
  if not Axis^.IsBaselineAligned then
    Exit(LayoutUnit(0));
  { how far its own baseline is from the common one }
  Result := GetTrackBaseline(Item, Data, Direction) - GetLogicalBaseline(Fragment, Axis^.BaselineWritingDirection,
    Item.ParentGridFontBaseline, Axis^.IsLastBaselineSpecified);
  if Axis^.BaselineGroup = TBaselineGroup.kMajor then
    Exit;
  { it is from the end }
  if Direction = Dir.kForColumns then
    Result := AvailableSize - Result - Fragment.LogicalSize(ContainerMode).InlineSize
  else
    Result := AvailableSize - Result - Fragment.LogicalSize(ContainerMode).BlockSize;
end;

{ --- TGridBaselineAccumulator --- }

constructor TGridBaselineAccumulator.Create(FontBaseline: TFontBaseline);
begin
  FFontBaseline := FontBaseline;
  { nothing is known at first }
  FFirstSet := kNoIndex;
  FLastSet := kNoIndex;
  FFirstMajorSet := kNoIndex;
  FFirstMinorSet := kNoIndex;
  FLastMajorSet := kNoIndex;
  FLastMinorSet := kNoIndex;
  FFirstFallback := TOptionalUnit.None;
  FLastFallback := TOptionalUnit.None;
end;

procedure TGridBaselineAccumulator.AddItem(Item: TGridItem; Fragment: TPhysicalBoxFragment;
  const Mode: TWritingDirectionMode; const BlockOffset: TLayoutUnit);
var
  A: TGridArea;
  Sets: TGridItemIndices;
begin
  A := Item.Position;
  { the first in the order of rows, and in them of columns }
  if not FFirstFallback.HasValue or (A.Rows.StartLine < FFirstPosition.Rows.StartLine) or
    (A.Rows.StartLine = FFirstPosition.Rows.StartLine) and
    (A.Columns.StartLine < FFirstPosition.Columns.StartLine) then
  begin
    FFirstPosition := A;
    FFirstFallback := BlockOffset + FirstBaselineOrSynthesize(Fragment, Mode, FFontBaseline);
  end;
  { the last one, by where they end }
  if not FLastFallback.HasValue or (A.Rows.EndLine > FLastPosition.Rows.EndLine) or
    (A.Rows.EndLine = FLastPosition.Rows.EndLine) and (A.Columns.EndLine >= FLastPosition.Columns.EndLine) then
  begin
    FLastPosition := A;
    FLastFallback := BlockOffset + LastBaselineOrSynthesize(Fragment, Mode, FFontBaseline);
  end;
  Sets := Item.Axis[Dir.kForRows].SetIndices;
  if (FFirstSet = kNoIndex) or (Sets.First < FFirstSet) then
    FFirstSet := Sets.First;
  if (FLastSet = kNoIndex) or (Sets.Last - 1 > FLastSet) then
    FLastSet := Sets.Last - 1;
end;

procedure TGridBaselineAccumulator.AddRows(Rows: TGridTrackCollection; Baselines: TGridTrackBaselines);
var
  I: LongInt;
begin
  for I := 0 to Rows.SetCount - 1 do
  begin
    { from above, and from below in the same row }
    if Baselines.Major[I] <> TLayoutUnit.Min then
    begin
      FLastMajorSet := I;
      { the last one stays, the first one is kept }
      FLastMajor := Rows.GetSetOffset(I) + Baselines.Major[I];
      if FFirstMajorSet = kNoIndex then
      begin
        FFirstMajorSet := I;
        FFirstMajor := FLastMajor;
      end;
    end;
    if Baselines.Minor[I] <> TLayoutUnit.Min then
    begin
      FLastMinorSet := I;
      FLastMinor := Rows.GetSetOffset(I) + Rows.CalculateSetSpanSize(I, I + 1) - Baselines.Minor[I];
      if FFirstMinorSet = kNoIndex then
      begin
        FFirstMinorSet := I;
        FFirstMinor := FLastMinor;
      end;
    end;
  end;
end;

function TGridBaselineAccumulator.FirstBaseline: TOptionalUnit;
begin
  { only a baseline of the first row in use counts, otherwise that of the first item }
  if (FFirstMajorSet <> kNoIndex) and (FFirstMajorSet = FFirstSet) then
    Result := FFirstMajor
  else if (FFirstMinorSet <> kNoIndex) and (FFirstMinorSet = FFirstSet) then
    Result := FFirstMinor
  else
    Result := FFirstFallback;
end;

function TGridBaselineAccumulator.LastBaseline: TOptionalUnit;
begin
  if (FLastMinorSet <> kNoIndex) and (FLastMinorSet = FLastSet) then
    Result := FLastMinor
  else if (FLastMajorSet <> kNoIndex) and (FLastMajorSet = FLastSet) then
    Result := FLastMajor
  else
    Result := FLastFallback;
end;

{ --- position: absolute --- }

procedure AlignmentOffsetForOutOfFlow(InlineEdge, BlockEdge: TAxisEdge; const ContainerSize: TLogicalSize;
  var Position: TLogicalStaticPosition);
begin
  { the point is at that edge, or in the middle, of the area }
  case InlineEdge of
    TAxisEdge.kStart, TAxisEdge.kFirstBaseline:
      Position.InlineEdge := TInlineEdge.kInlineStart;
    TAxisEdge.kCenter:
      begin
        Position.InlineEdge := TInlineEdge.kInlineCenter;
        Position.Offset.InlineOffset := Position.Offset.InlineOffset + ContainerSize.InlineSize / 2;
      end;
  else
    Position.InlineEdge := TInlineEdge.kInlineEnd;
    Position.Offset.InlineOffset := Position.Offset.InlineOffset + ContainerSize.InlineSize;
  end;
  { the same downwards }
  case BlockEdge of
    TAxisEdge.kStart, TAxisEdge.kFirstBaseline:
      Position.BlockEdge := TBlockEdge.kBlockStart;
    TAxisEdge.kCenter:
      begin
        Position.BlockEdge := TBlockEdge.kBlockCenter;
        Position.Offset.BlockOffset := Position.Offset.BlockOffset + ContainerSize.BlockSize / 2;
      end;
  else
    Position.BlockEdge := TBlockEdge.kBlockEnd;
    Position.Offset.BlockOffset := Position.Offset.BlockOffset + ContainerSize.BlockSize;
  end;
end;

function IsPlacedWithinGridArea(Grid: TLayoutObject; ItemStyle: TComputedStyle): Boolean;
begin
  { all four are auto: then it is in the whole grid }
  Result := Grid.IsGrid and not (GridTrackStart(ItemStyle, Dir.kForColumns).IsAuto and
    GridTrackEnd(ItemStyle, Dir.kForColumns).IsAuto and GridTrackStart(ItemStyle, Dir.kForRows).IsAuto and
    GridTrackEnd(ItemStyle, Dir.kForRows).IsAuto);
end;

function OutOfFlowContainingRect(Grid: TLayoutBox; Data: TGridLayoutData; ItemStyle: TComputedStyle;
  const PaddingBox: TLogicalRect): TLogicalRect;
var
  Placement: TGridPlacementData;

  { nothing for a side that says auto }
  procedure FindLines(Direction: TGridTrackDirection; out StartLine, EndLine: LongInt);
  begin
    ResolveOutOfFlowGridLines(Placement.LineResolver, ItemStyle, Direction, Placement.StartOffset[Direction],
      Data.Tracks[Direction].EndLineOfImplicitGrid, StartLine, EndLine);
  end;

var
  StartLine, EndLine: LongInt;
begin
  Placement := GridCacheOf(Grid).Placement;
  Result := PaddingBox;
  { each side that has a line is moved there }
  FindLines(Dir.kForColumns, StartLine, EndLine);
  if StartLine <> kNoIndex then
    Result.ShiftInlineStartEdgeTo(TrackStartOffset(Data.Tracks[Dir.kForColumns], StartLine));
  if EndLine <> kNoIndex then
    Result.ShiftInlineEndEdgeTo(TrackEndOffset(Data.Tracks[Dir.kForColumns], EndLine));
  FindLines(Dir.kForRows, StartLine, EndLine);
  if StartLine <> kNoIndex then
    Result.ShiftBlockStartEdgeTo(TrackStartOffset(Data.Tracks[Dir.kForRows], StartLine));
  if EndLine <> kNoIndex then
    Result.ShiftBlockEndEdgeTo(TrackEndOffset(Data.Tracks[Dir.kForRows], EndLine));
end;

end.
