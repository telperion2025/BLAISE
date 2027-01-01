{ blink.grid_track_sizing_algorithm - how wide the columns of a grid are, and how high its rows.
  After Chromium 150's third_party/blink/renderer/core/layout/grid/grid_track_sizing_algorithm.*. Copyright 2025 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A set (tracks with the same definition between the same lines) grows from its base size to its growth limit: first
  by what the items in it need, then by what is left of the grid's size, then the fr tracks, then the auto ones.

  What is different here:
  - Sizes for display: grid-lanes are not worked out here.
  - Where items are equal in what they are sorted by, they keep their order. In Chromium that holds only for few of
    them, as its sort is not a stable one. }
unit blink.grid_track_sizing_algorithm;

{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}{$modeswitch nestedprocvars}{$excessprecision off}{$Q-}{$R-}

interface

uses
  blink.layout_unit, blink.layout_geometry, blink.computed_style, blink.style_alignment, blink.grid_track_list,
  blink.grid_track_collection, blink.grid_data;

type
  { the steps in which items ask for space }
  TGridItemContributionType = (kForIntrinsicMinimums, kForContentBasedMinimums, kForMaxContentMinimums,
    kForIntrinsicMaximums, kForMaxContentMaximums, kForFreeSpace);

  { for real, or to find how wide the grid wants to be }
  TSizingConstraint = (kLayout, kMaxContent, kMinContent);

  { asks how much room an item needs in that step }
  TContributionSizeFunc = function(ContributionType: TGridItemContributionType; Item: TGridItem): TLayoutUnit is nested;

  { how large gaps are, and where the first track begins }
  TFirstSetGeometry = record
    GutterSize, StartOffset: TLayoutUnit;
  end;

  TGridTrackSizingAlgorithm = record
  private
    FAvailableSize, FMinAvailableSize: TLogicalSize;
    FConstraint: TSizingConstraint;
    { justify-content and align-content }
    FAlignment: array [TGridTrackDirection] of TContentAlignment;
    { grows tracks until the content fits }
    procedure ResolveIntrinsicTrackSizes(ContributionSize: TContributionSizeFunc; Tracks: TGridSizingTrackCollection;
      Items: TGridItems);
    { shares what is left, up to the growth limits }
    procedure MaximizeTracks(Tracks: TGridSizingTrackCollection);
    { with stretch the auto tracks take the rest }
    procedure StretchAutoTracks(Tracks: TGridSizingTrackCollection);
    { finds how large 1fr is }
    procedure ExpandFlexibleTracks(ContributionSize: TContributionSizeFunc; Tracks: TGridSizingTrackCollection;
      Items: TGridItems);
    { what is left of the grid }
    function DetermineFreeSpace(Tracks: TGridSizingTrackCollection): TLayoutUnit;
  public
    constructor Create(ContainerStyle: TComputedStyle; const AvailableSize, MinAvailableSize: TLogicalSize;
      Constraint: TSizingConstraint);
    { all steps one after the other. The result is in the base sizes of the sets }
    procedure ComputeUsedTrackSizes(ContributionSize: TContributionSizeFunc; Tracks: TGridSizingTrackCollection;
      Items: TGridItems);
  end;

{ which sets each item is in, and what kinds of tracks }
procedure CacheGridItemsProperties(Tracks: TGridTrackCollection; Items: TGridItems);

{ gap: normal is the gap of the grid around it, or 0 }
function CalculateGutterSize(ContainerStyle: TComputedStyle; const AvailableSize: TLogicalSize;
  Direction: TGridTrackDirection; const ParentGutterSize: TLayoutUnit): TLayoutUnit;

{ align-content and justify-content move the first track, or make the gaps wider }
function ComputeFirstSetGeometry(Tracks: TGridSizingTrackCollection; ContainerStyle: TComputedStyle;
  const ContainerAvailableSize: TLogicalSize; const BorderScrollbarPadding: TBoxStrut): TFirstSetGeometry;

implementation

uses
  Math, blink.length, blink.length_functions, blink.layout_style, blink.text_direction;

const
  kFloatEpsilon: Single = 1.1920928955078125e-7;

type
  { lists of items and of sets }
  TItemList = array of TGridItem;
  TSetList = array of PGridSet;
  { is a limit that became finite in the step before still to be passed? }
  TInfinitelyGrowableBehavior = (kEnforce, kIgnore);

{ a layout unit as the number that it is made of }
function Raw(const Value: TLayoutUnit): Single; inline;
begin
  Result := Value.RawValue;
end;

function NearlyEqual(A, B: Single): Boolean;
begin
  Result := Abs(A - B) < kFloatEpsilon;
end;

{ grows ahead, so that adding is cheap }
procedure Add(var List: TItemList; var Count: LongInt; Item: TGridItem);
begin
  if Count = Length(List) then SetLength(List, Count * 2 + 8);
  List[Count] := Item;
  Inc(Count);
end;

type
  TKeyFunc = function(Item: TGridItem): LongInt is nested;

{ from the smallest key to the largest; those with the same one keep their order }
procedure SortByKey(var List: TItemList; Count: LongInt; Key: TKeyFunc);
var
  Keys, MergedKeys: array of LongInt;
  Merged: TItemList;
  Width, Left, Middle, Right, A, B, I: LongInt;
begin
  Keys := nil;
  SetLength(Keys, Count);
  { the keys are worked out once }
  for I := 0 to Count - 1 do Keys[I] := Key(List[I]);
  MergedKeys := nil;
  SetLength(MergedKeys, Count);
  Merged := nil;
  SetLength(Merged, Count);
  { merge sort: from pairs to longer and longer parts }
  Width := 1;
  while Width < Count do
  begin
    Left := 0;
    while Left < Count do
    begin
      Middle := Min(Left + Width, Count);
      Right := Min(Left + 2 * Width, Count);
      A := Left;
      B := Middle;
      for I := Left to Right - 1 do
        { of equal ones the left goes first }
        if (B = Right) or ((A < Middle) and (Keys[A] <= Keys[B])) then
        begin
          Merged[I] := List[A];
          MergedKeys[I] := Keys[A];
          Inc(A);
        end
        else
        begin
          Merged[I] := List[B];
          MergedKeys[I] := Keys[B];
          Inc(B);
        end;
      Left := Right;
    end;
    { back, for the next round }
    for I := 0 to Count - 1 do
    begin
      List[I] := Merged[I];
      Keys[I] := MergedKeys[I];
    end;
    Width := Width * 2;
  end;
end;

procedure CacheGridItemsProperties(Tracks: TGridTrackCollection; Items: TGridItems);
var
  Direction: TGridTrackDirection;
  Spanning: TItemList;
  SpanningCount: LongInt;

  function StartLineOf(Item: TGridItem): LongInt;
  begin
    Result := Item.StartLine(Direction);
  end;

  { for the items in more than one range: does one of them have it? }
  procedure CacheProperty(Kind: TTrackSpanProperty);
  var
    Range, I: LongInt;
    Item: TGridItem;
  begin
    { items and ranges are both sorted, so one pass is enough }
    Range := 0;
    for I := 0 to SpanningCount - 1 do
    begin
      Item := Spanning[I];
      while (Range < Tracks.RangeCount) and ((Tracks.RangeEndLine(Range) <= Item.StartLine(Direction)) or
        not (Kind in Tracks.RangeProperties(Range))) do Inc(Range);
      { no item after this one starts earlier }
      if Range = Tracks.RangeCount then Exit;
      { a range ends no later than an item that it begins in }
      if Tracks.RangeEndLine(Range) <= Item.EndLine(Direction) then
        Include(Item.Axis[Direction].SpanProperties, Kind);
    end;
  end;

var
  I: LongInt;
  Item: TGridItem;
  Axis: PGridItemAxis;
begin
  Direction := Tracks.Direction;
  Spanning := nil;
  SpanningCount := 0;
  for I := 0 to Items.Count - 1 do
  begin
    Item := Items[I];
    if not Item.MustCachePlacementIndices(Direction) then Continue;
    Axis := @Item.Axis[Direction];
    Item.ComputeSetIndices(Tracks);
    Axis.SpanProperties := [];
    { within one range: just what that range is }
    if Axis.RangeIndices.First = Axis.RangeIndices.Last then
      Axis.SpanProperties := Tracks.RangeProperties(Axis.RangeIndices.First)
    else
      Add(Spanning, SpanningCount, Item);
  end;
  if SpanningCount = 0 then Exit;
  { for more than one all ranges in between have to be looked at }
  SortByKey(Spanning, SpanningCount, StartLineOf);
  CacheProperty(TTrackSpanProperty.kHasFlexibleTrack);
  CacheProperty(TTrackSpanProperty.kHasIntrinsicTrack);
  CacheProperty(TTrackSpanProperty.kHasAutoMinimumTrack);
  CacheProperty(TTrackSpanProperty.kHasFixedMinimumTrack);
  CacheProperty(TTrackSpanProperty.kHasFixedMaximumTrack);
end;

function CalculateGutterSize(ContainerStyle: TComputedStyle; const AvailableSize: TLogicalSize;
  Direction: TGridTrackDirection; const ParentGutterSize: TLayoutUnit): TLayoutUnit;
var
  Gap: TLength;
  Available: TLayoutUnit;
begin
  { column-gap or row-gap }
  if Direction = TGridTrackDirection.kForColumns then
  begin
    Gap := ContainerStyle.ColumnGap;
    Available := AvailableSize.InlineSize;
  end
  else
  begin
    Gap := ContainerStyle.RowGap;
    Available := AvailableSize.BlockSize;
  end;
  if Gap.IsAuto then Exit(ParentGutterSize);
  Result := MinimumValueForLength(Gap, Available.ClampIndefiniteToZero);
end;

function ComputeFirstSetGeometry(Tracks: TGridSizingTrackCollection; ContainerStyle: TComputedStyle;
  const ContainerAvailableSize: TLogicalSize; const BorderScrollbarPadding: TBoxStrut): TFirstSetGeometry;
var
  Available, FreeSpace, TrackSpace: TLayoutUnit;
  Alignment: TContentAlignment;
  TrackCount: LongInt;
  IsLtr: Boolean;
begin
  { without alignment: the gap as it is, and the first track at the edge }
  Result.GutterSize := Tracks.GutterSize;
  if Tracks.Direction = TGridTrackDirection.kForColumns then
  begin
    Result.StartOffset := BorderScrollbarPadding.InlineStart;
    Available := ContainerAvailableSize.InlineSize;
    Alignment := ToContentAlignment(ContainerStyle.JustifyContent);
  end
  else
  begin
    Result.StartOffset := BorderScrollbarPadding.BlockStart;
    Available := ContainerAvailableSize.BlockSize;
    Alignment := ToContentAlignment(ContainerStyle.AlignContent);
  end;
  if (Available = kIndefiniteSize) or Alignment.IsNormal then Exit;

  { the distributions fall back to start when there is nothing to share }
  FreeSpace := Available - Tracks.TotalTrackSize;
  if Alignment.Overflow = TOverflowAlignment.kSafe then FreeSpace := FreeSpace.ClampNegativeToZero;
  TrackCount := Tracks.NonCollapsedTrackCount;
  case Alignment.Distribution of
    { all goes between the tracks }
    TContentDistribution.kSpaceBetween:
      begin
        if (TrackCount < 2) or (FreeSpace < 0) then Exit;
        Result.GutterSize := Result.GutterSize + FreeSpace / (TrackCount - 1);
        Exit;
      end;
    { half as much at both ends as in between }
    TContentDistribution.kSpaceAround:
      begin
        if FreeSpace < 0 then Exit;
        { no track: the middle }
        if TrackCount < 1 then
        begin
          Result.StartOffset := Result.StartOffset + FreeSpace / 2;
          Exit;
        end;
        TrackSpace := FreeSpace / TrackCount;
        Result.StartOffset := Result.StartOffset + TrackSpace / 2;
        Result.GutterSize := Result.GutterSize + TrackSpace;
        Exit;
      end;
    { the same everywhere }
    TContentDistribution.kSpaceEvenly:
      begin
        if FreeSpace < 0 then Exit;
        TrackSpace := FreeSpace / (TrackCount + 1);
        Result.StartOffset := Result.StartOffset + TrackSpace;
        Result.GutterSize := Result.GutterSize + TrackSpace;
        Exit;
      end;
  end;

  { left and right go with the direction of the text }
  IsLtr := ContainerStyle.GetDirection = TTextDirection.kLtr;
  case Alignment.Position of
    TContentPosition.kLeft:
      if not IsLtr then Result.StartOffset := Result.StartOffset + FreeSpace;
    TContentPosition.kRight:
      if IsLtr then Result.StartOffset := Result.StartOffset + FreeSpace;
    TContentPosition.kCenter:
      Result.StartOffset := Result.StartOffset + FreeSpace / 2;
    TContentPosition.kEnd, TContentPosition.kFlexEnd:
      Result.StartOffset := Result.StartOffset + FreeSpace;
  end;
end;

{ what an item asks for in each step }

function DefiniteGrowthLimit(const Item: TGridSet): TLayoutUnit;
begin
  Result := Item.GrowthLimit;
  { an infinite one counts as the base size }
  if Result = kIndefiniteSize then Result := Item.BaseSize;
end;

{ is it the growth limit that grows, and not the base size? }
function IsDistributionForGrowthLimits(Kind: TGridItemContributionType): Boolean; inline;
begin
  Result := Kind in [TGridItemContributionType.kForIntrinsicMaximums,
    TGridItemContributionType.kForMaxContentMaximums];
end;

procedure GrowAffectedSizeByPlannedIncrease(Kind: TGridItemContributionType; Item: PGridSet);
begin
  Item.IsInfinitelyGrowable := False;
  { it did not take part }
  if Item.PlannedIncrease = kIndefiniteSize then Exit;
  if not IsDistributionForGrowthLimits(Kind) then
  begin
    { a base size that grows takes its limit along }
    Item.IncreaseBaseSize(Item.BaseSize + Item.PlannedIncrease);
    Exit;
  end;
  { limits that become finite now may still grow in the next step }
  if Kind = TGridItemContributionType.kForIntrinsicMaximums then
    Item.IsInfinitelyGrowable := Item.GrowthLimit = kIndefiniteSize;
  Item.IncreaseGrowthLimit(DefiniteGrowthLimit(Item^) + Item.PlannedIncrease);
end;

function IsContributionAppliedToSet(const Item: TGridSet; Kind: TGridItemContributionType): Boolean;
begin
  { only tracks whose definition says so grow in a step }
  case Kind of
    TGridItemContributionType.kForIntrinsicMinimums: Result := Item.TrackSize.HasIntrinsicMin;
    TGridItemContributionType.kForContentBasedMinimums: Result := Item.TrackSize.HasMinOrMaxContentMin;
    TGridItemContributionType.kForMaxContentMinimums: Result := Item.TrackSize.HasMaxContentMin;
    TGridItemContributionType.kForIntrinsicMaximums: Result := Item.TrackSize.HasIntrinsicMax;
    TGridItemContributionType.kForMaxContentMaximums: Result := Item.TrackSize.HasMaxContentOrAutoMax;
  else
    { free space is for all }
    Result := True;
  end;
end;

function ShouldUsedSizeGrowBeyondLimit(const Item: TGridSet; Kind: TGridItemContributionType): Boolean;
begin
  { those that go by the content may pass the limit if they have to }
  case Kind of
    TGridItemContributionType.kForIntrinsicMinimums, TGridItemContributionType.kForContentBasedMinimums:
      Result := Item.TrackSize.HasIntrinsicMax;
    TGridItemContributionType.kForMaxContentMinimums:
      Result := Item.TrackSize.HasMaxContentOrAutoMax;
  else
    Result := False;
  end;
end;

{ how much it may still grow; kIndefiniteSize is without end }
function GrowthPotentialForSet(const Item: TGridSet; Kind: TGridItemContributionType;
  Behavior: TInfinitelyGrowableBehavior = TInfinitelyGrowableBehavior.kEnforce): TLayoutUnit;
begin
  if Kind = TGridItemContributionType.kForFreeSpace then Exit(Item.GrowthLimit - Item.BaseSize);
  { base sizes grow up to the limit }
  if not IsDistributionForGrowthLimits(Kind) then
  begin
    if Item.GrowthLimit = kIndefiniteSize then Exit(kIndefiniteSize);
    Exit(Item.GrowthLimit - (Item.BaseSize + Item.ItemIncurredIncrease));
  end;
  { a limit that is finite does not grow any more }
  if (Behavior = TInfinitelyGrowableBehavior.kEnforce) and (Item.GrowthLimit <> kIndefiniteSize) and
    not Item.IsInfinitelyGrowable then Exit(LayoutUnit(0));
  { fit-content() stops both }
  if Item.FitContentLimit <> kIndefiniteSize then
    Exit((Item.FitContentLimit - DefiniteGrowthLimit(Item) - Item.ItemIncurredIncrease).ClampNegativeToZero);
  Result := kIndefiniteSize;
end;

{ Shares ExtraSpace out to the sets: equally by the number of tracks, or by their flex factors if FlexFactorSum is not
  0. What is left when all are at their limits goes to BeyondLimit, if that is not nil. How much each one gets is in
  its ItemIncurredIncrease }
procedure DistributeExtraSpaceToSets(ExtraSpace: TLayoutUnit; FlexFactorSum: Single; Kind: TGridItemContributionType;
  ToGrow, BeyondLimit: TSetList);
var
  IsEqual: Boolean;
  { whichever of the two is shared by }
  TrackSum: LongInt;
  RatioSum: Single;

  { that with the least to grow comes first, so that what it does not take is shared by the others }
  procedure SortByGrowthPotential;
  var
    I, J: LongInt;
    Item: PGridSet;
    Potential, Other: TLayoutUnit;
  begin
    { a simple sort, as there are few sets in one item }
    for I := 1 to High(ToGrow) do
    begin
      Item := ToGrow[I];
      Potential := GrowthPotentialForSet(Item^, Kind, TInfinitelyGrowableBehavior.kIgnore);
      { without end: stays behind all others }
      if Potential = kIndefiniteSize then Continue;
      J := I;
      while J > 0 do
      begin
        Other := GrowthPotentialForSet(ToGrow[J - 1]^, Kind, TInfinitelyGrowableBehavior.kIgnore);
        if (Other <> kIndefiniteSize) and (Other <= Potential) then Break;
        ToGrow[J] := ToGrow[J - 1];
        Dec(J);
      end;
      ToGrow[J] := Item;
    end;
  end;

  function ExtraSpaceShare(const Item: TGridSet; const Potential: TLayoutUnit): TLayoutUnit;
  var
    Tracks: LongInt;
    Ratio, Product: Single;
  begin
    if Potential = 0 then Exit(LayoutUnit(0));
    Tracks := Item.TrackCount;
    { by tracks: what is left, divided by the tracks that are left }
    if IsEqual then
    begin
      if Tracks = TrackSum then Result := ExtraSpace
      else Result := TLayoutUnit.FromRawValue(LongInt(LongWord(LongWord(ExtraSpace.RawValue) * LongWord(Tracks)) div
        LongWord(TrackSum)));
    end
    else
    begin
      { by flex factors, in floating point like Chromium }
      Ratio := Min(Item.FlexFactor, RatioSum);
      if NearlyEqual(Ratio, RatioSum) then
      begin
        { the last one takes all that is left }
        Tracks := TrackSum;
        Result := ExtraSpace;
      end
      else
      begin
        Product := Raw(ExtraSpace) * Ratio;
        Product := Product / RatioSum;
        Result := TLayoutUnit.FromRawValue(Trunc(Product));
      end;
      { the next one shares the rest among the rest }
      RatioSum := RatioSum - Ratio;
    end;
    { what it cannot take is left for the others }
    if Potential <> kIndefiniteSize then Result := MinUnit(Result, Potential);
    Dec(TrackSum, Tracks);
    ExtraSpace := ExtraSpace - Result;
  end;

  function PotentialBeyondLimits(const Item: TGridSet): TLayoutUnit;
  begin
    { a base size grows on without a limit. A growth limit still has that of fit-content() }
    if not IsDistributionForGrowthLimits(Kind) then Exit(kIndefiniteSize);
    Result := GrowthPotentialForSet(Item, Kind, TInfinitelyGrowableBehavior.kIgnore);
  end;

var
  Item: PGridSet;
begin
  if ExtraSpace = kIndefiniteSize then
  begin
    { all that they can take }
    for Item in ToGrow do Item.ItemIncurredIncrease := GrowthPotentialForSet(Item^, Kind);
    Exit;
  end;

  { without factors all tracks count the same }
  IsEqual := NearlyEqual(FlexFactorSum, 0);
  TrackSum := 0;
  { those that cannot grow do not share }
  for Item in ToGrow do
  begin
    Item.ItemIncurredIncrease := LayoutUnit(0);
    if GrowthPotentialForSet(Item^, Kind) <> 0 then Inc(TrackSum, Item.TrackCount);
  end;
  RatioSum := FlexFactorSum;
  if ((TrackSum > 0) or IsDistributionForGrowthLimits(Kind)) and IsEqual then SortByGrowthPotential;

  for Item in ToGrow do
  begin
    if TrackSum = 0 then Break;
    Item.ItemIncurredIncrease := ExtraSpaceShare(Item^, GrowthPotentialForSet(Item^, Kind));
  end;

  { is something left when all are full? }
  if (BeyondLimit = nil) or (ExtraSpace = 0) then Exit;
  TrackSum := 0;
  for Item in BeyondLimit do
    if PotentialBeyondLimits(Item^) <> 0 then Inc(TrackSum, Item.TrackCount);
  for Item in BeyondLimit do
  begin
    if TrackSum = 0 then Break;
    Item.ItemIncurredIncrease := Item.ItemIncurredIncrease + ExtraSpaceShare(Item^, PotentialBeyondLimits(Item^));
  end;
end;

{ for the items from First to Last }
procedure IncreaseTrackSizesToAccommodateGridItems(ContributionSize: TContributionSizeFunc; const Items: TItemList;
  First, Last: LongInt; Kind: TGridItemContributionType; IsSpanningFlexTrack: Boolean;
  Tracks: TGridSizingTrackCollection);
var
  Direction: TGridTrackDirection;
  I, S: LongInt;
  Item: TGridItem;
  Current: PGridSet;
  ToGrow, BeyondLimit: TSetList;
  FlexFactorSum: Single;
  Spanned, ExtraSpace: TLayoutUnit;
begin
  { indefinite: this set took no part yet }
  for S := 0 to Tracks.SetCount - 1 do Tracks.GetSetAt(S).PlannedIncrease := kIndefiniteSize;
  Direction := Tracks.Direction;
  for I := First to Last do
  begin
    Item := Items[I];
    ToGrow := nil;
    BeyondLimit := nil;
    FlexFactorSum := 0;
    { how large its tracks are already, with the gaps in between }
    Spanned := Tracks.GutterSize * (Item.SpanSize(Direction) - 1);
    for S := Item.Axis[Direction].SetIndices.First to Item.Axis[Direction].SetIndices.Last - 1 do
    begin
      Current := Tracks.GetSetAt(S);
      if IsDistributionForGrowthLimits(Kind) then Spanned := Spanned + DefiniteGrowthLimit(Current^)
      else Spanned := Spanned + Current.BaseSize;
      { an item in fr tracks makes only those grow }
      if IsSpanningFlexTrack and not Current.TrackSize.HasFlexMax then Continue;
      if not IsContributionAppliedToSet(Current^, Kind) then Continue;
      { it takes part, though maybe with nothing }
      if Current.PlannedIncrease = kIndefiniteSize then Current.PlannedIncrease := LayoutUnit(0);
      if IsSpanningFlexTrack then FlexFactorSum := FlexFactorSum + Current.FlexFactor;
      Insert(Current, ToGrow, Length(ToGrow));
      if ShouldUsedSizeGrowBeyondLimit(Current^, Kind) then Insert(Current, BeyondLimit, Length(BeyondLimit));
    end;
    if ToGrow = nil then Continue;
    { what the item needs more than that }
    ExtraSpace := (ContributionSize(Kind, Item) - Spanned).ClampNegativeToZero;
    if ExtraSpace = 0 then Continue;
    { fr tracks share by their factors, others equally }
    if not IsSpanningFlexTrack or NearlyEqual(FlexFactorSum, 0) then
    begin
      { none of them may go beyond its limit: then all do }
      if BeyondLimit = nil then DistributeExtraSpaceToSets(ExtraSpace, 0, Kind, ToGrow, ToGrow)
      else DistributeExtraSpaceToSets(ExtraSpace, 0, Kind, ToGrow, BeyondLimit);
    end
    else
      DistributeExtraSpaceToSets(ExtraSpace, FlexFactorSum, Kind, ToGrow, nil);
    { items of one group do not add up: the largest increase counts }
    for Current in ToGrow do
      Current.PlannedIncrease := MaxUnit(Current.ItemIncurredIncrease, Current.PlannedIncrease);
  end;
  { all sets grow at once, when the whole group is done }
  for S := 0 to Tracks.SetCount - 1 do GrowAffectedSizeByPlannedIncrease(Kind, Tracks.GetSetAt(S));
end;

constructor TGridTrackSizingAlgorithm.Create(ContainerStyle: TComputedStyle; const AvailableSize,
  MinAvailableSize: TLogicalSize; Constraint: TSizingConstraint);
begin
  FAvailableSize := AvailableSize;
  FMinAvailableSize := MinAvailableSize;
  FConstraint := Constraint;
  FAlignment[TGridTrackDirection.kForColumns] := ToContentAlignment(ContainerStyle.JustifyContent);
  FAlignment[TGridTrackDirection.kForRows] := ToContentAlignment(ContainerStyle.AlignContent);
end;

procedure TGridTrackSizingAlgorithm.ComputeUsedTrackSizes(ContributionSize: TContributionSizeFunc;
  Tracks: TGridSizingTrackCollection; Items: TGridItems);
begin
  { first by the content of the items }
  if Tracks.HasIntrinsicTrack then ResolveIntrinsicTrackSizes(ContributionSize, Tracks, Items);
  Tracks.SetIndefiniteGrowthLimitsToBaseSize;
  { then up to the limits, then fr, then auto }
  MaximizeTracks(Tracks);
  if Tracks.HasFlexibleTrack then ExpandFlexibleTracks(ContributionSize, Tracks, Items);
  StretchAutoTracks(Tracks);
end;

procedure TGridTrackSizingAlgorithm.ResolveIntrinsicTrackSizes(ContributionSize: TContributionSizeFunc;
  Tracks: TGridSizingTrackCollection; Items: TGridItems);
var
  Direction: TGridTrackDirection;
  List: TItemList;
  Count, I, First, Last: LongInt;
  Kind: TGridItemContributionType;
  Axis: PGridItemAxis;

  { those in fr tracks come last }
  function KeyOf(Item: TGridItem): LongInt;
  begin
    if TTrackSpanProperty.kHasFlexibleTrack in Item.Axis[Direction].SpanProperties then Result := High(LongInt)
    else Result := Item.SpanSize(Direction);
  end;

begin
  Direction := Tracks.Direction;
  List := nil;
  Count := 0;
  { only items in tracks that go by their content }
  for I := 0 to Items.Count - 1 do
  begin
    Axis := @Items[I].Axis[Direction];
    if (TTrackSpanProperty.kHasIntrinsicTrack in Axis.SpanProperties) and Axis.IsConsideredForSizing then
      Add(List, Count, Items[I]);
  end;
  SortByKey(List, Count, KeyOf);

  { items with the same number of tracks are treated together, the fewest first }
  First := 0;
  while (First < Count) and (KeyOf(List[First]) <> High(LongInt)) do
  begin
    Last := First;
    { the last one with as many tracks }
    while (Last + 1 < Count) and (KeyOf(List[Last + 1]) = KeyOf(List[First])) do Inc(Last);
    { each step begins with what the one before found }
    for Kind := TGridItemContributionType.kForIntrinsicMinimums to TGridItemContributionType.kForMaxContentMaximums do
      IncreaseTrackSizesToAccommodateGridItems(ContributionSize, List, First, Last, Kind, False, Tracks);
    First := Last + 1;
  end;
  { then all in fr tracks together. Those have no growth limits to be found }
  if First < Count then
    for Kind := TGridItemContributionType.kForIntrinsicMinimums to TGridItemContributionType.kForMaxContentMinimums do
      IncreaseTrackSizesToAccommodateGridItems(ContributionSize, List, First, Count - 1, Kind, True, Tracks);
end;

procedure TGridTrackSizingAlgorithm.MaximizeTracks(Tracks: TGridSizingTrackCollection);
var
  FreeSpace: TLayoutUnit;
  ToGrow: TSetList;
  I: LongInt;
  Item: PGridSet;
begin
  { nothing left, or endless room, for which all go to their limits }
  FreeSpace := DetermineFreeSpace(Tracks);
  if FreeSpace = 0 then Exit;
  ToGrow := nil;
  SetLength(ToGrow, Tracks.SetCount);
  for I := 0 to High(ToGrow) do ToGrow[I] := Tracks.GetSetAt(I);
  DistributeExtraSpaceToSets(FreeSpace, 0, TGridItemContributionType.kForFreeSpace, ToGrow, nil);
  for Item in ToGrow do Item.IncreaseBaseSize(Item.BaseSize + Item.ItemIncurredIncrease);
end;

procedure TGridTrackSizingAlgorithm.StretchAutoTracks(Tracks: TGridSizingTrackCollection);
var
  Direction: TGridTrackDirection;
  ToGrow: TSetList;
  I: LongInt;
  Item: PGridSet;
  FreeSpace: TLayoutUnit;
begin
  Direction := Tracks.Direction;
  { only for stretch, which is what normal does }
  if (FAlignment[Direction].Distribution <> TContentDistribution.kStretch) and
    ((FAlignment[Direction].Distribution <> TContentDistribution.kDefault) or
    (FAlignment[Direction].Position <> TContentPosition.kNormal)) then Exit;
  ToGrow := nil;
  { only auto tracks, whatever their minimum }
  for I := 0 to Tracks.SetCount - 1 do
  begin
    Item := Tracks.GetSetAt(I);
    if Item.TrackSize.HasAutoMax and not Item.TrackSize.IsFitContent then Insert(Item, ToGrow, Length(ToGrow));
  end;
  if ToGrow = nil then Exit;
  FreeSpace := DetermineFreeSpace(Tracks);
  if FreeSpace = kIndefiniteSize then
  begin
    { up to the grid's smallest size }
    if Direction = TGridTrackDirection.kForColumns then FreeSpace := FMinAvailableSize.InlineSize
    else FreeSpace := FMinAvailableSize.BlockSize;
    FreeSpace := FreeSpace - Tracks.TotalTrackSize;
  end;
  if FreeSpace <= 0 then Exit;
  DistributeExtraSpaceToSets(FreeSpace, 0, TGridItemContributionType.kForFreeSpace, ToGrow, ToGrow);
  for Item in ToGrow do Item.IncreaseBaseSize(Item.BaseSize + Item.ItemIncurredIncrease);
end;

procedure TGridTrackSizingAlgorithm.ExpandFlexibleTracks(ContributionSize: TContributionSizeFunc;
  Tracks: TGridSizingTrackCollection; Items: TGridItems);

  { that whose base size is the most for its flex factor comes first }
  procedure SortByBaseSizeForFlexFactor(List: TSetList);
  var
    I, J: LongInt;
    Item: PGridSet;
    A, B: Single;
  begin
    for I := 1 to High(List) do
    begin
      Item := List[I];
      J := I;
      while J > 0 do
      begin
        { compares without dividing }
        A := Raw(Item.BaseSize) * List[J - 1].FlexFactor;
        B := Raw(List[J - 1].BaseSize) * Item.FlexFactor;
        if not (A > B) then Break;
        List[J] := List[J - 1];
        Dec(J);
      end;
      List[J] := Item;
    end;
  end;

  { the size of 1fr if the sets from First to Last - 1 fill Leftover. In parts of a pixel as TLayoutUnit has them }
  function FindFrSize(First, Last: LongInt; Leftover: TLayoutUnit): Single;
  var
    Flexible: TSetList;
    Item: PGridSet;
    FlexFactorSum, A, B: Single;
    TotalTracks, I, Current, Next: LongInt;
  begin
    Result := 0;
    Flexible := nil;
    FlexFactorSum := 0;
    TotalTracks := 0;
    { fixed tracks and gaps take their part first }
    for I := First to Last - 1 do
    begin
      Item := Tracks.GetSetAt(I);
      if Item.TrackSize.HasFlexMax and not NearlyEqual(Item.FlexFactor, 0) then
      begin
        { the rest is for the fr ones }
        FlexFactorSum := FlexFactorSum + Item.FlexFactor;
        Insert(Item, Flexible, Length(Flexible));
      end
      else
        Leftover := Leftover - Item.BaseSize;
      Inc(TotalTracks, Item.TrackCount);
    end;
    if Flexible = nil then Exit;
    Leftover := Leftover - Tracks.GutterSize * (TotalTracks - 1);
    if Leftover < 0 then Exit;
    SortByBaseSizeForFlexFactor(Flexible);
    { those whose base size is more than their share count as inflexible }
    Current := 0;
    while (Leftover > 0) and (Current < Length(Flexible)) do
    begin
      { factors that are less than 1 together leave some room free }
      if FlexFactorSum < 1 then FlexFactorSum := 1;
      Next := Current;
      { all that are larger than their share already }
      while Next < Length(Flexible) do
      begin
        A := Flexible[Next].FlexFactor * Raw(Leftover);
        B := Raw(Flexible[Next].BaseSize) * FlexFactorSum;
        if not (A < B) then Break;
        Inc(Next);
      end;
      { the rest can share by their factors }
      if Current = Next then Exit(Raw(Leftover) / FlexFactorSum);
      { they keep their size, and the others begin again }
      for I := Current to Next - 1 do
      begin
        FlexFactorSum := FlexFactorSum - Flexible[I].FlexFactor;
        Leftover := Leftover - Flexible[I].BaseSize;
      end;
      Current := Next;
    end;
  end;

var
  Direction: TGridTrackDirection;
  FreeSpace, Expanded: TLayoutUnit;
  FrSize, Factor, Share, LeftoverSize: Single;
  I: LongInt;
  Axis: PGridItemAxis;
  Item: PGridSet;
begin
  FreeSpace := DetermineFreeSpace(Tracks);
  { nothing to share }
  if FreeSpace = 0 then Exit;
  Direction := Tracks.Direction;
  FrSize := 0;
  { the grid has a size: fr fill it }
  if FreeSpace <> kIndefiniteSize then
  begin
    if Direction = TGridTrackDirection.kForColumns then
      FrSize := FindFrSize(0, Tracks.SetCount, FAvailableSize.InlineSize)
    else
      FrSize := FindFrSize(0, Tracks.SetCount, FAvailableSize.BlockSize);
  end
  else
  begin
    { as large as the items need }
    for I := 0 to Items.Count - 1 do
    begin
      Axis := @Items[I].Axis[Direction];
      if not (TTrackSpanProperty.kHasFlexibleTrack in Axis.SpanProperties) or not Axis.IsConsideredForSizing then
        Continue;
      FrSize := Max(FrSize, FindFrSize(Axis.SetIndices.First, Axis.SetIndices.Last,
        ContributionSize(TGridItemContributionType.kForMaxContentMaximums, Items[I])));
    end;
    { and at least what each has already }
    for I := 0 to Tracks.SetCount - 1 do
    begin
      Item := Tracks.GetSetAt(I);
      if not Item.TrackSize.HasFlexMax then Continue;
      { a factor below 1 counts as 1 }
      Factor := Item.TrackCount;
      Factor := Max(Item.FlexFactor, Factor);
      FrSize := Max(Single(Raw(Item.BaseSize) / Factor), FrSize);
    end;
  end;

  { what rounding takes from one set goes to the next }
  LeftoverSize := 0;
  for I := 0 to Tracks.SetCount - 1 do
  begin
    Item := Tracks.GetSetAt(I);
    if not Item.TrackSize.HasFlexMax then Continue;
    Share := FrSize * Item.FlexFactor;
    { what was lost before is added }
    Share := Share + LeftoverSize;
    Factor := Share + kFloatEpsilon;
    { to a layout unit, with a little more against rounding down }
    Expanded := TLayoutUnit.FromRawValueWithClamp(Double(Factor));
    { a track does not get smaller }
    if not Expanded.MightBeSaturated and (Expanded >= Item.BaseSize) then
    begin
      Item.IncreaseBaseSize(Expanded);
      LeftoverSize := Max(Single(Share - Raw(Expanded)), Single(0));
    end;
  end;
end;

{ kIndefiniteSize if there is no end to it }
function TGridTrackSizingAlgorithm.DetermineFreeSpace(Tracks: TGridSizingTrackCollection): TLayoutUnit;
var
  Constraint: TSizingConstraint;
begin
  Constraint := FConstraint;
  { heights are always worked out for real }
  if Tracks.Direction = TGridTrackDirection.kForRows then Constraint := TSizingConstraint.kLayout;
  case Constraint of
    TSizingConstraint.kLayout:
      begin
        if Tracks.Direction = TGridTrackDirection.kForColumns then Result := FAvailableSize.InlineSize
        else Result := FAvailableSize.BlockSize;
        if Result <> kIndefiniteSize then Result := (Result - Tracks.TotalTrackSize).ClampNegativeToZero;
      end;
    { max-content has room without end, min-content has none }
    TSizingConstraint.kMaxContent:
      Result := kIndefiniteSize;
  else
    Result := LayoutUnit(0);
  end;
end;

end.
