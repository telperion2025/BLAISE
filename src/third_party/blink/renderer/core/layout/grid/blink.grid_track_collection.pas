{ blink.grid_track_collection - the tracks of a grid in one direction, kept in sets of those that are treated alike.
  After Chromium 150's third_party/blink/renderer/core/layout/grid/grid_track_collection.*. Copyright 2020 The
  Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Tracks are divided into ranges: between two lines that an item or a repeater begins or ends at nothing else does. The
  tracks of a range that have the same definition are one set, and get the same size.

  What is different here:
  - The gap comes from the caller of BuildSets.
  - Which tracks are collapsed is not kept, as only gap decorations need it. }
unit blink.grid_track_collection;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}

interface

uses
  blink.heap, blink.layout_unit, blink.layout_geometry, blink.grid_track_list;

type
  TTrackSpanProperty = (kHasAutoMinimumTrack, kHasFixedMaximumTrack, kHasFixedMinimumTrack, kHasFlexibleTrack,
    kHasIntrinsicTrack, kHasNonDefiniteTrack, kIsCollapsed, kIsDependentOnAvailableSize, kIsImplicit, kIsAutoRepeat);
  TTrackSpanProperties = set of TTrackSpanProperty;

  TGridRange = record
    BeginSetIndex, RepeaterIndex, RepeaterOffset, SetCount, StartLine, TrackCount: LongInt;
    Properties: TTrackSpanProperties;
    function IsCollapsed: Boolean; inline;
    function IsImplicit: Boolean; inline;
    function IsAutoRepeat: Boolean; inline;
  end;
  TGridRanges = array of TGridRange;

  { for each set the largest distance from its edge to a baseline }
  TGridTrackBaselines = class(TGarbageCollected)
  public
    { from the start, and from the end }
    Major, Minor: TArray<TLayoutUnit>;
    procedure Reset(SetCount: LongInt);
    function Copy: TGridTrackBaselines;
    function IsSame(Other: TGridTrackBaselines): Boolean;
  end;

  TGridRangeBuilder = class
  private type
    TBoundary = record
      Line: LongInt;
      { where to write the index of the range; may be nil }
      Cache: PLongInt;
    end;
    TBoundaries = array of TBoundary;
  private
    FAutoRepetitions, FStartOffset: LongInt;
    FMustSort: Boolean;
    FExplicit, FImplicit: TGridTrackList;
    FStartLines, FEndLines: TBoundaries;
    FCount: LongInt;
    procedure AddRange(StartLine, EndLine: LongInt; StartCache, EndCache: PLongInt);
    class procedure Sort(var Lines: TBoundaries; Low, High: LongInt); static;
  public
    constructor Create(ExplicitTracks, ImplicitTracks: TGridTrackList; AutoRepetitions: LongInt;
      StartOffset: LongInt = 0); overload;
    constructor Create(Template: TGridTemplate; Direction: TGridTrackDirection; AutoRepetitions, StartOffset: LongInt);
      overload;
    { FinalizeRanges writes to the two indexes }
    procedure EnsureTrackCoverage(StartLine, SpanLength: LongInt; StartRangeIndex, EndRangeIndex: PLongInt);
    function FinalizeRanges: TGridRanges;
  end;

  TGridTrackCollectionBase = class(TGarbageCollected)
  public
    function RangeCount: LongInt; virtual; abstract;
    function RangeStartLine(Index: LongInt): LongInt; virtual; abstract;
    function RangeTrackCount(Index: LongInt): LongInt; virtual; abstract;
    function RangeEndLine(Index: LongInt): LongInt;
    { the range that begins at the line, or has it within it }
    function RangeIndexFromGridLine(Line: LongInt): LongInt;
  end;

  TGridSetGeometry = record
    { where the tracks of the set before end, with their gaps }
    Offset: TLayoutUnit;
    { of the set before }
    TrackCount: LongInt;
  end;

  { where the tracks are, once that is known }
  TGridTrackCollection = class(TGridTrackCollectionBase)
  private
    FGutterSize: TLayoutUnit;
    FRanges: TGridRanges;
    FProperties: TTrackSpanProperties;
    FSets: array of TGridSetGeometry;
    FDirection: TGridTrackDirection;
    { for each set the last one before it whose size is not known, or kNoIndex; empty if all are }
    FLastIndefinite: array of LongInt;
    { what subgrids add at their edges and gaps }
    FGutterSizeDelta, FStartExtraMargin, FEndExtraMargin: TLayoutUnit;
    procedure AddSet(const Offset: TLayoutUnit; TrackCount: LongInt = 0);
  public
    constructor Create(Direction: TGridTrackDirection);
    function IsForSizing: Boolean; virtual;
    function IsSame(Other: TGridTrackCollection): Boolean;
    function RangeCount: LongInt; override;
    function RangeStartLine(Index: LongInt): LongInt; override;
    function RangeTrackCount(Index: LongInt): LongInt; override;
    function RangeSetCount(Index: LongInt): LongInt;
    function RangeBeginSetIndex(Index: LongInt): LongInt;
    function RangeProperties(Index: LongInt): TTrackSpanProperties;
    function EndLineOfImplicitGrid: LongInt;
    function IsGridLineWithinImplicitGrid(Line: LongInt): Boolean;
    function SetCount: LongInt;
    { also for the one after the last }
    function GetSetOffset(Index: LongInt): TLayoutUnit;
    function GetSetTrackCount(Index: LongInt): LongInt;
    { what items of a subgrid need more at the edges, because its margins, borders, paddings and gaps are in the
      tracks }
    function StartExtraMargin(SetIndex: LongInt = 0): TLayoutUnit;
    function EndExtraMargin(SetIndex: LongInt = kNoIndex): TLayoutUnit;
    procedure AdjustSetOffsets(SetIndex: LongInt; const Delta: TLayoutUnit);
    { without the last gap; indefinite if the size of one of them is }
    function CalculateSetSpanSize: TLayoutUnit; overload;
    function CalculateSetSpanSize(BeginSet, EndSet: LongInt): TLayoutUnit; overload;
    function CreateSubgridTrackCollection(BeginRange, EndRange: LongInt; const SubgridGutterSize: TLayoutUnit;
      const SubgridMargin, SubgridBorderPadding: TBoxStrut; SubgridDirection: TGridTrackDirection;
      IsOpposite: Boolean): TGridTrackCollection;
    function CreateSubgridBaselines(BeginRange, EndRange: LongInt; const SubgridGutterSize: TLayoutUnit;
      const SubgridMargin, SubgridBorderPadding: TBoxStrut; SubgridDirection: TGridTrackDirection;
      IsOpposite: Boolean; ParentBaselines: TGridTrackBaselines): TGridTrackBaselines;
    function HasFlexibleTrack: Boolean;
    function HasIndefiniteSet: Boolean;
    function HasIntrinsicTrack: Boolean;
    function HasNonDefiniteTrack: Boolean;
    function IsDependentOnAvailableSize: Boolean;
    property Direction: TGridTrackDirection read FDirection;
    property GutterSize: TLayoutUnit read FGutterSize;
  end;

  PGridSet = ^TGridSet;
  TGridSet = record
    TrackCount: LongInt;
    TrackSize: TGridTrackSize;
    { of all its tracks together }
    BaseSize, GrowthLimit, PlannedIncrease, FitContentLimit, ItemIncurredIncrease: TLayoutUnit;
    IsInfinitelyGrowable: Boolean;
    constructor Create(ATrackCount: LongInt); overload;
    constructor Create(ATrackCount: LongInt; const Definition: TGridTrackSize; IsAvailableSizeIndefinite: Boolean);
      overload;
    function FlexFactor: Single;
    procedure InitBaseSize(const NewSize: TLayoutUnit);
    procedure IncreaseBaseSize(const NewSize: TLayoutUnit);
    procedure IncreaseGrowthLimit(const NewLimit: TLayoutUnit);
    procedure EnsureGrowthLimitIsNotLessThanBaseSize;
  end;

  { the tracks while their sizes are worked out }
  TGridSizingTrackCollection = class(TGridTrackCollection)
  private
    FNonCollapsedTrackCount: LongInt;
    FSizedSets: array of TGridSet;
    procedure InitializeSets(const Available: TLayoutUnit);
  public
    constructor Create(const Ranges: TGridRanges;
      Direction: TGridTrackDirection = TGridTrackDirection.kForColumns);
    procedure Trace(Visitor: TVisitor); override;
    function IsForSizing: Boolean; override;
    { for as long as the sets are not built again }
    function GetSetAt(Index: LongInt): PGridSet; inline;
    function TotalTrackSize: TLayoutUnit;
    procedure BuildSets(ExplicitTracks, ImplicitTracks: TGridTrackList; const AvailableSize: TLayoutUnit;
      const Gutter: TLayoutUnit);
    procedure SetIndefiniteGrowthLimitsToBaseSize;
    { of the sets that do not depend on what is in them }
    procedure CacheDefiniteSetsGeometry;
    procedure CacheInitializedSetsGeometry(FirstSetOffset: TLayoutUnit);
    procedure FinalizeSetsGeometry(FirstSetOffset: TLayoutUnit; const Gutter: TLayoutUnit);
    property NonCollapsedTrackCount: LongInt read FNonCollapsedTrackCount;
  end;

implementation

uses
  Math, blink.length, blink.length_functions;

type
  Prop = TTrackSpanProperty;

{ --- TGridRange --- }

function TGridRange.IsCollapsed: Boolean;
begin
  Result := Prop.kIsCollapsed in Properties;
end;

function TGridRange.IsImplicit: Boolean;
begin
  Result := Prop.kIsImplicit in Properties;
end;

function TGridRange.IsAutoRepeat: Boolean;
begin
  Result := Prop.kIsAutoRepeat in Properties;
end;

{ --- TGridTrackBaselines --- }

procedure TGridTrackBaselines.Reset(SetCount: LongInt);
var
  I: LongInt;
begin
  SetLength(Major, SetCount);
  SetLength(Minor, SetCount);
  for I := 0 to SetCount - 1 do
  begin
    Major[I] := TLayoutUnit.Min;
    Minor[I] := TLayoutUnit.Min;
  end;
end;

function TGridTrackBaselines.Copy: TGridTrackBaselines;
begin
  Result := TGridTrackBaselines.Create;
  Result.Major := System.Copy(Major);
  Result.Minor := System.Copy(Minor);
end;

function TGridTrackBaselines.IsSame(Other: TGridTrackBaselines): Boolean;
var
  I: SizeInt;
begin
  Result := (Length(Major) = Length(Other.Major)) and (Length(Minor) = Length(Other.Minor));
  if not Result then
    Exit;
  for I := 0 to High(Major) do
    Result := Result and (Major[I] = Other.Major[I]) and (Minor[I] = Other.Minor[I]);
end;

{ --- TGridRangeBuilder --- }

constructor TGridRangeBuilder.Create(ExplicitTracks, ImplicitTracks: TGridTrackList;
  AutoRepetitions, StartOffset: LongInt);
var
  I, Line, TrackCount: LongInt;
begin
  FAutoRepetitions := AutoRepetitions;
  FStartOffset := StartOffset;
  FExplicit := ExplicitTracks;
  FImplicit := ImplicitTracks;
  Line := StartOffset;
  for I := 0 to FExplicit.RepeaterCount - 1 do
  begin
    TrackCount := FExplicit.RepeatCount(I, AutoRepetitions) * FExplicit.RepeatSize(I);
    if TrackCount = 0 then
      Continue;
    AddRange(Line, Line + TrackCount, nil, nil);
    Inc(Line, TrackCount);
  end;
end;

constructor TGridRangeBuilder.Create(Template: TGridTemplate; Direction: TGridTrackDirection;
  AutoRepetitions, StartOffset: LongInt);
var
  AreaEnd, Line: LongInt;
begin
  Create(Template.TemplateTracks[Direction].Tracks, Template.AutoTracks[Direction], AutoRepetitions, StartOffset);
  AreaEnd := StartOffset;
  if Template.Areas <> nil then
    if Direction = TGridTrackDirection.kForColumns then
      Inc(AreaEnd, Template.Areas.ColumnCount)
    else
      Inc(AreaEnd, Template.Areas.RowCount);
  Line := StartOffset;
  if FCount > 0 then
    Line := FEndLines[FCount - 1].Line;
  if Line < AreaEnd then
    AddRange(Line, AreaEnd, nil, nil);
end;

procedure TGridRangeBuilder.AddRange(StartLine, EndLine: LongInt; StartCache, EndCache: PLongInt);
begin
  if FCount = Length(FStartLines) then
  begin
    SetLength(FStartLines, FCount * 2 + 16);
    SetLength(FEndLines, FCount * 2 + 16);
  end;
  FStartLines[FCount].Line := StartLine;
  FStartLines[FCount].Cache := StartCache;
  FEndLines[FCount].Line := EndLine;
  FEndLines[FCount].Cache := EndCache;
  Inc(FCount);
end;

procedure TGridRangeBuilder.EnsureTrackCoverage(StartLine, SpanLength: LongInt;
  StartRangeIndex, EndRangeIndex: PLongInt);
begin
  FMustSort := True;
  AddRange(StartLine, StartLine + SpanLength, StartRangeIndex, EndRangeIndex);
end;

class procedure TGridRangeBuilder.Sort(var Lines: TBoundaries; Low, High: LongInt);
var
  I, J, Middle: LongInt;
  Kept: TBoundary;
begin
  while Low < High do
  begin
    Middle := Lines[Low + (High - Low) div 2].Line;
    I := Low;
    J := High;
    repeat
      while Lines[I].Line < Middle do
        Inc(I);
      while Lines[J].Line > Middle do
        Dec(J);
      if I <= J then
      begin
        Kept := Lines[I];
        Lines[I] := Lines[J];
        Lines[J] := Kept;
        Inc(I);
        Dec(J);
      end;
    until I > J;
    { the longer part goes on in this loop }
    if J - Low < High - I then
    begin
      Sort(Lines, Low, J);
      Low := I;
    end
    else
    begin
      Sort(Lines, I, High);
      High := J;
    end;
  end;
end;

function TGridRangeBuilder.FinalizeRanges: TGridRanges;
var
  Range: TGridRange;
  RangeCount, RepeaterCount, ExplicitLine, Repeater, StartLine, SetIndex, OpenCount: LongInt;
  NextRepeaterStart, StartIndex, EndIndex, NextLine, RepeaterSize, I: LongInt;
  IsInAutoFit: Boolean;
begin
  if FMustSort then
  begin
    Sort(FStartLines, 0, FCount - 1);
    Sort(FEndLines, 0, FCount - 1);
    FMustSort := False;
  end;
  Result := nil;
  RangeCount := 0;
  RepeaterCount := FExplicit.RepeaterCount;
  IsInAutoFit := False;
  ExplicitLine := FStartOffset;
  Repeater := -1;
  StartLine := 0;
  SetIndex := 0;
  { items and repeaters that the present range is in }
  OpenCount := 0;
  NextRepeaterStart := kNoIndex;
  if RepeaterCount > 0 then
    NextRepeaterStart := FStartOffset;
  StartIndex := 0;
  EndIndex := 0;
  while True do
  begin
    while (StartIndex < FCount) and (StartLine >= FStartLines[StartIndex].Line) do
    begin
      Inc(StartIndex);
      Inc(OpenCount);
    end;
    while (EndIndex < FCount) and (StartLine >= FEndLines[EndIndex].Line) do
    begin
      Inc(EndIndex);
      Dec(OpenCount);
    end;
    if EndIndex >= FCount then
      Break;
    { the range is up to the next line where something begins or ends }
    NextLine := FEndLines[EndIndex].Line;
    if StartIndex < FCount then
      NextLine := Min(NextLine, FStartLines[StartIndex].Line);

    while StartLine = NextRepeaterStart do
    begin
      ExplicitLine := NextRepeaterStart;
      Inc(Repeater);
      if Repeater = RepeaterCount then
      begin
        Repeater := -1;
        IsInAutoFit := False;
        NextRepeaterStart := kNoIndex;
        Break;
      end;
      IsInAutoFit := FExplicit.RepeatType[Repeater] = TGridRepeatType.kAutoFit;
      Inc(NextRepeaterStart, FExplicit.RepeatSize(Repeater) * FExplicit.RepeatCount(Repeater, FAutoRepetitions));
    end;

    Range := Default(TGridRange);
    RepeaterSize := 1;
    Range.StartLine := StartLine;
    Range.TrackCount := NextLine - StartLine;
    Range.BeginSetIndex := SetIndex;
    if FExplicit.IsSubgridded then
      Range.RepeaterIndex := kNoIndex
    else if Repeater >= 0 then
    begin
      RepeaterSize := FExplicit.RepeatSize(Repeater);
      Range.RepeaterIndex := Repeater;
      Range.RepeaterOffset := (StartLine - ExplicitLine) mod RepeaterSize;
      if FExplicit.RepeatType[Repeater] in [TGridRepeatType.kAutoFit, TGridRepeatType.kAutoFill] then
        Include(Range.Properties, Prop.kIsAutoRepeat);
    end
    else
    begin
      { before the lines that were asked for, or after them }
      Include(Range.Properties, Prop.kIsImplicit);
      if FImplicit.RepeaterCount = 0 then
        Range.RepeaterIndex := kNoIndex
      else
      begin
        RepeaterSize := FImplicit.RepeatSize(0);
        Range.RepeaterOffset := (StartLine + RepeaterSize - ExplicitLine mod RepeaterSize) mod RepeaterSize;
      end;
    end;

    I := StartIndex - 1;
    while (I >= 0) and (FStartLines[I].Line = StartLine) do
    begin
      if FStartLines[I].Cache <> nil then
        FStartLines[I].Cache^ := RangeCount;
      Dec(I);
    end;
    I := EndIndex;
    while (I < FCount) and (FEndLines[I].Line = NextLine) do
    begin
      if FEndLines[I].Cache <> nil then
        FEndLines[I].Cache^ := RangeCount;
      Inc(I);
    end;

    { nothing but the repeater itself: no item is in it }
    if IsInAutoFit and (OpenCount = 1) then
      Include(Range.Properties, Prop.kIsCollapsed)
    else
      Range.SetCount := Min(RepeaterSize, Range.TrackCount);
    Inc(StartLine, Range.TrackCount);
    Inc(SetIndex, Range.SetCount);
    if RangeCount = Length(Result) then
      SetLength(Result, RangeCount * 2 + 4);
    Result[RangeCount] := Range;
    Inc(RangeCount);
  end;
  SetLength(Result, RangeCount);
end;

{ --- TGridTrackCollectionBase --- }

function TGridTrackCollectionBase.RangeEndLine(Index: LongInt): LongInt;
begin
  Result := RangeStartLine(Index) + RangeTrackCount(Index);
end;

function TGridTrackCollectionBase.RangeIndexFromGridLine(Line: LongInt): LongInt;
var
  Lower, Upper, Center: LongInt;
begin
  Lower := 0;
  Upper := RangeCount;
  Assert((Upper > 0) and (Line < RangeEndLine(Upper - 1)));
  while Lower < Upper do
  begin
    Center := (Lower + Upper) shr 1;
    if Line < RangeStartLine(Center) then
      Upper := Center
    else if Line < RangeEndLine(Center) then
      Exit(Center)
    else
      Lower := Center + 1;
  end;
  Result := Lower;
end;

{ --- TGridTrackCollection --- }

constructor TGridTrackCollection.Create(Direction: TGridTrackDirection);
begin
  inherited Create;
  FDirection := Direction;
end;

procedure TGridTrackCollection.AddSet(const Offset: TLayoutUnit; TrackCount: LongInt);
var
  Item: TGridSetGeometry;
begin
  Item.Offset := Offset;
  Item.TrackCount := TrackCount;
  Insert(Item, FSets, Length(FSets));
end;

function TGridTrackCollection.IsForSizing: Boolean;
begin
  Result := False;
end;

function TGridTrackCollection.IsSame(Other: TGridTrackCollection): Boolean;
var
  I: SizeInt;
begin
  Result := (FGutterSize = Other.FGutterSize) and (FDirection = Other.FDirection) and
    (FGutterSizeDelta = Other.FGutterSizeDelta) and (FStartExtraMargin = Other.FStartExtraMargin) and
    (FEndExtraMargin = Other.FEndExtraMargin) and (Length(FLastIndefinite) = Length(Other.FLastIndefinite)) and
    (Length(FRanges) = Length(Other.FRanges)) and (Length(FSets) = Length(Other.FSets));
  if not Result then
    Exit;
  for I := 0 to High(FLastIndefinite) do
    if FLastIndefinite[I] <> Other.FLastIndefinite[I] then
      Exit(False);
  for I := 0 to High(FSets) do
    if (FSets[I].Offset <> Other.FSets[I].Offset) or (FSets[I].TrackCount <> Other.FSets[I].TrackCount) then
      Exit(False);
  for I := 0 to High(FRanges) do
    if (FRanges[I].BeginSetIndex <> Other.FRanges[I].BeginSetIndex) or
      (FRanges[I].RepeaterIndex <> Other.FRanges[I].RepeaterIndex) or
      (FRanges[I].RepeaterOffset <> Other.FRanges[I].RepeaterOffset) or
      (FRanges[I].SetCount <> Other.FRanges[I].SetCount) or
      (FRanges[I].StartLine <> Other.FRanges[I].StartLine) or
      (FRanges[I].TrackCount <> Other.FRanges[I].TrackCount) or
      (FRanges[I].Properties <> Other.FRanges[I].Properties) then
      Exit(False);
end;

function TGridTrackCollection.RangeCount: LongInt;
begin
  Result := Length(FRanges);
end;

function TGridTrackCollection.RangeStartLine(Index: LongInt): LongInt;
begin
  Result := FRanges[Index].StartLine;
end;

function TGridTrackCollection.RangeTrackCount(Index: LongInt): LongInt;
begin
  Result := FRanges[Index].TrackCount;
end;

function TGridTrackCollection.RangeSetCount(Index: LongInt): LongInt;
begin
  Result := FRanges[Index].SetCount;
end;

function TGridTrackCollection.RangeBeginSetIndex(Index: LongInt): LongInt;
begin
  Result := FRanges[Index].BeginSetIndex;
end;

function TGridTrackCollection.RangeProperties(Index: LongInt): TTrackSpanProperties;
begin
  Result := FRanges[Index].Properties;
end;

function TGridTrackCollection.EndLineOfImplicitGrid: LongInt;
begin
  if FRanges = nil then
    Result := 0
  else
    Result := RangeEndLine(High(FRanges));
end;

function TGridTrackCollection.IsGridLineWithinImplicitGrid(Line: LongInt): Boolean;
begin
  Result := Line <= EndLineOfImplicitGrid;
end;

function TGridTrackCollection.SetCount: LongInt;
begin
  if FRanges = nil then
    Result := 0
  else
    Result := FRanges[High(FRanges)].BeginSetIndex + FRanges[High(FRanges)].SetCount;
end;

function TGridTrackCollection.GetSetOffset(Index: LongInt): TLayoutUnit;
begin
  Result := FSets[Index].Offset;
end;

function TGridTrackCollection.GetSetTrackCount(Index: LongInt): LongInt;
begin
  Result := FSets[Index + 1].TrackCount;
end;

function TGridTrackCollection.StartExtraMargin(SetIndex: LongInt): TLayoutUnit;
begin
  if SetIndex > 0 then
    Result := FGutterSizeDelta / 2
  else
    Result := FStartExtraMargin;
end;

function TGridTrackCollection.EndExtraMargin(SetIndex: LongInt): TLayoutUnit;
begin
  if SetIndex < High(FSets) then
    Result := FGutterSizeDelta / 2
  else
    Result := FEndExtraMargin;
end;

procedure TGridTrackCollection.AdjustSetOffsets(SetIndex: LongInt; const Delta: TLayoutUnit);
var
  I: SizeInt;
begin
  for I := SetIndex to High(FSets) do
    FSets[I].Offset := FSets[I].Offset + Delta;
end;

function TGridTrackCollection.CalculateSetSpanSize: TLayoutUnit;
begin
  Result := CalculateSetSpanSize(0, SetCount);
end;

function TGridTrackCollection.CalculateSetSpanSize(BeginSet, EndSet: LongInt): TLayoutUnit;
var
  LastIndefinite: LongInt;
begin
  if BeginSet = EndSet then
    Exit(LayoutUnit(0));
  if FLastIndefinite <> nil then
  begin
    LastIndefinite := FLastIndefinite[EndSet];
    if (LastIndefinite <> kNoIndex) and (BeginSet <= LastIndefinite) then
      Exit(kIndefiniteSize);
  end;
  { a gap may be larger than what is there }
  Result := (FSets[EndSet].Offset - FSets[BeginSet].Offset - FGutterSize).ClampNegativeToZero;
end;

procedure SplitForSubgrid(Direction: TGridTrackDirection; const Margin, BorderPadding: TBoxStrut;
  out MarginStart, BorderPaddingStart, TotalStart, TotalEnd: TLayoutUnit);
begin
  if Direction = TGridTrackDirection.kForColumns then
  begin
    MarginStart := Margin.InlineStart;
    BorderPaddingStart := BorderPadding.InlineStart;
    TotalEnd := Margin.InlineEnd + BorderPadding.InlineEnd;
  end
  else
  begin
    MarginStart := Margin.BlockStart;
    BorderPaddingStart := BorderPadding.BlockStart;
    TotalEnd := Margin.BlockEnd + BorderPadding.BlockEnd;
  end;
  TotalStart := MarginStart + BorderPaddingStart;
end;

function TGridTrackCollection.CreateSubgridTrackCollection(BeginRange, EndRange: LongInt;
  const SubgridGutterSize: TLayoutUnit; const SubgridMargin, SubgridBorderPadding: TBoxStrut;
  SubgridDirection: TGridTrackDirection; IsOpposite: Boolean): TGridTrackCollection;
var
  BeginSet, EndSet, SetSpanSize, Line, SetIndex, I, Source, LastIndefinite: LongInt;
  Range: TGridRange;
  GutterDelta, MarginStart, BorderPaddingStart, TotalStart, TotalEnd, FirstOffset: TLayoutUnit;

  { where the I-th set of the subgrid begins, from its own edge }
  function OffsetOf(Index: LongInt): TLayoutUnit;
  begin
    if IsOpposite then
      Result := FirstOffset - FSets[EndSet - Index].Offset
    else
      Result := FSets[BeginSet + Index].Offset - FirstOffset;
  end;

  { how many tracks the set before has }
  function TrackCountOf(Index: LongInt): LongInt;
  begin
    if IsOpposite then
      Result := FSets[EndSet - Index + 1].TrackCount
    else
      Result := FSets[BeginSet + Index].TrackCount;
  end;

begin
  Result := TGridTrackCollection.Create(SubgridDirection);
  BeginSet := FRanges[BeginRange].BeginSetIndex;
  EndSet := FRanges[EndRange].BeginSetIndex + FRanges[EndRange].SetCount;
  Assert(BeginSet < EndSet);

  Line := 0;
  SetIndex := 0;
  SetLength(Result.FRanges, EndRange - BeginRange + 1);
  for I := 0 to EndRange - BeginRange do
  begin
    if IsOpposite then
      Range := FRanges[EndRange - I]
    else
      Range := FRanges[BeginRange + I];
    Range.BeginSetIndex := SetIndex;
    Range.StartLine := Line;
    Inc(SetIndex, Range.SetCount);
    Inc(Line, Range.TrackCount);
    Result.FProperties := Result.FProperties + Range.Properties;
    Result.FRanges[I] := Range;
  end;

  SetSpanSize := EndSet - BeginSet;
  GutterDelta := SubgridGutterSize - FGutterSize;
  SplitForSubgrid(SubgridDirection, SubgridMargin, SubgridBorderPadding, MarginStart, BorderPaddingStart, TotalStart,
    TotalEnd);
  Result.FGutterSize := SubgridGutterSize;
  Result.FGutterSizeDelta := GutterDelta + FGutterSizeDelta;
  if IsOpposite then
  begin
    Result.FStartExtraMargin := TotalStart + EndExtraMargin(EndSet);
    Result.FEndExtraMargin := TotalEnd + StartExtraMargin(BeginSet);
    FirstOffset := FSets[EndSet].Offset - MarginStart;
  end
  else
  begin
    Result.FStartExtraMargin := TotalStart + StartExtraMargin(BeginSet);
    Result.FEndExtraMargin := TotalEnd + EndExtraMargin(EndSet);
    FirstOffset := FSets[BeginSet].Offset + MarginStart;
  end;
  { half of the difference between the gaps goes to each side of one }
  Result.AddSet(BorderPaddingStart);
  for I := 1 to SetSpanSize - 1 do
    Result.AddSet(OffsetOf(I) + GutterDelta / 2, TrackCountOf(I));
  Result.AddSet(OffsetOf(SetSpanSize) + (GutterDelta - TotalEnd), TrackCountOf(SetSpanSize));

  if FLastIndefinite <> nil then
  begin
    SetLength(Result.FLastIndefinite, SetSpanSize + 1);
    LastIndefinite := kNoIndex;
    Result.FLastIndefinite[0] := LastIndefinite;
    for I := 0 to SetSpanSize - 1 do
    begin
      if IsOpposite then
        Source := EndSet - I - 1
      else
        Source := BeginSet + I;
      if FLastIndefinite[Source + 1] <> FLastIndefinite[Source] then
        LastIndefinite := I;
      Result.FLastIndefinite[I + 1] := LastIndefinite;
    end;
  end;
end;

function TGridTrackCollection.CreateSubgridBaselines(BeginRange, EndRange: LongInt;
  const SubgridGutterSize: TLayoutUnit; const SubgridMargin, SubgridBorderPadding: TBoxStrut;
  SubgridDirection: TGridTrackDirection; IsOpposite: Boolean; ParentBaselines: TGridTrackBaselines):
  TGridTrackBaselines;
var
  BeginSet, EndSet, SetSpanSize, I, Source: LongInt;
  HalfDelta, MarginStart, BorderPaddingStart, TotalStart, TotalEnd, MajorAdjust, MinorAdjust: TLayoutUnit;
  FromStart, FromEnd: TArray<TLayoutUnit>;
begin
  BeginSet := FRanges[BeginRange].BeginSetIndex;
  EndSet := FRanges[EndRange].BeginSetIndex + FRanges[EndRange].SetCount;
  Assert((BeginSet < EndSet) and (EndSet <= Length(ParentBaselines.Major)));
  SetSpanSize := EndSet - BeginSet;
  HalfDelta := (SubgridGutterSize - FGutterSize) / 2;
  SplitForSubgrid(SubgridDirection, SubgridMargin, SubgridBorderPadding, MarginStart, BorderPaddingStart, TotalStart,
    TotalEnd);
  FromStart := nil;
  FromEnd := nil;
  SetLength(FromStart, SetSpanSize);
  SetLength(FromEnd, SetSpanSize);
  for I := 0 to SetSpanSize - 1 do
  begin
    MajorAdjust := HalfDelta;
    MinorAdjust := HalfDelta;
    if I = 0 then
      MajorAdjust := TotalStart;
    if I = SetSpanSize - 1 then
      MinorAdjust := TotalEnd;
    if IsOpposite then
    begin
      Source := EndSet - I - 1;
      FromStart[I] := ParentBaselines.Major[Source] - MinorAdjust;
      FromEnd[I] := ParentBaselines.Minor[Source] - MajorAdjust;
    end
    else
    begin
      Source := BeginSet + I;
      FromStart[I] := ParentBaselines.Major[Source] - MajorAdjust;
      FromEnd[I] := ParentBaselines.Minor[Source] - MinorAdjust;
    end;
  end;
  Result := TGridTrackBaselines.Create;
  if IsOpposite then
  begin
    Result.Major := FromEnd;
    Result.Minor := FromStart;
  end
  else
  begin
    Result.Major := FromStart;
    Result.Minor := FromEnd;
  end;
end;

function TGridTrackCollection.HasFlexibleTrack: Boolean;
begin
  Result := Prop.kHasFlexibleTrack in FProperties;
end;

function TGridTrackCollection.HasIndefiniteSet: Boolean;
begin
  Result := (FLastIndefinite <> nil) and (FLastIndefinite[High(FLastIndefinite)] <> kNoIndex);
end;

function TGridTrackCollection.HasIntrinsicTrack: Boolean;
begin
  Result := Prop.kHasIntrinsicTrack in FProperties;
end;

function TGridTrackCollection.HasNonDefiniteTrack: Boolean;
begin
  Result := Prop.kHasNonDefiniteTrack in FProperties;
end;

function TGridTrackCollection.IsDependentOnAvailableSize: Boolean;
begin
  Result := Prop.kIsDependentOnAvailableSize in FProperties;
end;

{ --- TGridSet --- }

constructor TGridSet.Create(ATrackCount: LongInt);
begin
  Create(ATrackCount, TGridTrackSize.Automatic, False);
end;

constructor TGridSet.Create(ATrackCount: LongInt; const Definition: TGridTrackSize;
  IsAvailableSizeIndefinite: Boolean);
var
  Min, Max: TLength;
begin
  Self := Default(TGridSet);
  TrackCount := ATrackCount;
  FitContentLimit := kIndefiniteSize;
  TrackSize := Definition;
  { percentages of nothing become auto }
  if Definition.IsFitContent then
  begin
    if IsAvailableSizeIndefinite and Definition.FitContent.HasPercent then
      TrackSize := TGridTrackSize.Create(TLength.Create(TLengthType.kAuto), TLength.Create(TLengthType.kMaxContent));
    Exit;
  end;
  Min := Definition.Min;
  Max := Definition.Max;
  if Min.IsFlex or (IsAvailableSizeIndefinite and Min.HasPercent) then
    Min := TLength.Create(TLengthType.kAuto);
  if IsAvailableSizeIndefinite and Max.HasPercent then
    Max := TLength.Create(TLengthType.kAuto);
  TrackSize := TGridTrackSize.Create(Min, Max);
end;

function TGridSet.FlexFactor: Single;
begin
  Assert(TrackSize.HasFlexMax);
  Result := TrackSize.Max.Flex * TrackCount;
end;

procedure TGridSet.InitBaseSize(const NewSize: TLayoutUnit);
begin
  BaseSize := NewSize;
  EnsureGrowthLimitIsNotLessThanBaseSize;
end;

procedure TGridSet.IncreaseBaseSize(const NewSize: TLayoutUnit);
begin
  Assert(BaseSize <= NewSize);
  BaseSize := NewSize;
  EnsureGrowthLimitIsNotLessThanBaseSize;
end;

procedure TGridSet.IncreaseGrowthLimit(const NewLimit: TLayoutUnit);
begin
  Assert((GrowthLimit = kIndefiniteSize) or (GrowthLimit <= NewLimit));
  GrowthLimit := NewLimit;
end;

procedure TGridSet.EnsureGrowthLimitIsNotLessThanBaseSize;
begin
  if (GrowthLimit <> kIndefiniteSize) and (GrowthLimit < BaseSize) then
    GrowthLimit := BaseSize;
end;

{ --- TGridSizingTrackCollection --- }

constructor TGridSizingTrackCollection.Create(const Ranges: TGridRanges; Direction: TGridTrackDirection);
var
  I: SizeInt;
begin
  inherited Create(Direction);
  FRanges := Ranges;
  for I := 0 to High(Ranges) do
    if not Ranges[I].IsCollapsed then
      Inc(FNonCollapsedTrackCount, Ranges[I].TrackCount);
end;

procedure TGridSizingTrackCollection.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FSizedSets) do
    FSizedSets[I].TrackSize.Trace(Visitor);
end;

function TGridSizingTrackCollection.IsForSizing: Boolean;
begin
  Result := True;
end;

function TGridSizingTrackCollection.GetSetAt(Index: LongInt): PGridSet;
begin
  Result := @FSizedSets[Index];
end;

function TGridSizingTrackCollection.TotalTrackSize: TLayoutUnit;
var
  I: SizeInt;
begin
  Result := LayoutUnit(0);
  if FSizedSets = nil then
    Exit;
  for I := 0 to High(FSizedSets) do
    Result := Result + (FSizedSets[I].BaseSize + FGutterSize * FSizedSets[I].TrackCount);
  Result := Result - FGutterSize;
end;

procedure TGridSizingTrackCollection.CacheDefiniteSetsGeometry;
var
  Offset: TLayoutUnit;
  I: SizeInt;
begin
  Offset := LayoutUnit(0);
  FSets := nil;
  SetLength(FLastIndefinite, Length(FSizedSets) + 1);
  FLastIndefinite[0] := kNoIndex;
  AddSet(Offset);
  for I := 0 to High(FSizedSets) do
  begin
    if FSizedSets[I].TrackSize.IsDefinite then
    begin
      Offset := Offset + (FSizedSets[I].BaseSize + FGutterSize * FSizedSets[I].TrackCount);
      FLastIndefinite[I + 1] := FLastIndefinite[I];
    end
    else
      FLastIndefinite[I + 1] := I;
    AddSet(Offset, FSizedSets[I].TrackCount);
  end;
end;

procedure TGridSizingTrackCollection.CacheInitializedSetsGeometry(FirstSetOffset: TLayoutUnit);
var
  I: SizeInt;
begin
  FSets := nil;
  SetLength(FLastIndefinite, Length(FSizedSets) + 1);
  FLastIndefinite[0] := kNoIndex;
  AddSet(FirstSetOffset);
  for I := 0 to High(FSizedSets) do
  begin
    if FSizedSets[I].GrowthLimit = kIndefiniteSize then
      FLastIndefinite[I + 1] := I
    else
    begin
      FirstSetOffset := FirstSetOffset + (FSizedSets[I].GrowthLimit + FGutterSize * FSizedSets[I].TrackCount);
      FLastIndefinite[I + 1] := FLastIndefinite[I];
    end;
    AddSet(FirstSetOffset, FSizedSets[I].TrackCount);
  end;
end;

procedure TGridSizingTrackCollection.FinalizeSetsGeometry(FirstSetOffset: TLayoutUnit; const Gutter: TLayoutUnit);
var
  I: SizeInt;
begin
  FGutterSize := Gutter;
  FLastIndefinite := nil;
  FSets := nil;
  AddSet(FirstSetOffset);
  for I := 0 to High(FSizedSets) do
  begin
    FirstSetOffset := FirstSetOffset + (FSizedSets[I].BaseSize + FGutterSize * FSizedSets[I].TrackCount);
    AddSet(FirstSetOffset, FSizedSets[I].TrackCount);
  end;
end;

procedure TGridSizingTrackCollection.SetIndefiniteGrowthLimitsToBaseSize;
var
  I: SizeInt;
begin
  for I := 0 to High(FSizedSets) do
    if FSizedSets[I].GrowthLimit = kIndefiniteSize then
      FSizedSets[I].GrowthLimit := FSizedSets[I].BaseSize;
end;

procedure TGridSizingTrackCollection.BuildSets(ExplicitTracks, ImplicitTracks: TGridTrackList;
  const AvailableSize, Gutter: TLayoutUnit);
const
  { these come from the ranges, not from the sizes }
  kLasting = [Prop.kIsCollapsed, Prop.kIsImplicit, Prop.kIsAutoRepeat];

  function PropertiesOf(const Size: TGridTrackSize): TTrackSpanProperties;
  begin
    Result := [];
    if Size.HasAutoMin then
      Include(Result, Prop.kHasAutoMinimumTrack);
    if Size.HasFixedMin then
      Include(Result, Prop.kHasFixedMinimumTrack);
    if Size.HasFixedMax then
      Include(Result, Prop.kHasFixedMaximumTrack);
    if Size.HasFlexMax then
      Result := Result + [Prop.kHasFlexibleTrack, Prop.kIsDependentOnAvailableSize];
    if Size.HasIntrinsicMin or Size.HasIntrinsicMax then
      Include(Result, Prop.kHasIntrinsicTrack);
    if not Size.IsDefinite then
      Include(Result, Prop.kHasNonDefiniteTrack);
  end;

var
  Count, RepeaterSize, SetTrackCount, I: LongInt;
  R: SizeInt;
  Tracks: TGridTrackList;
  Definition: TGridTrackSize;

  procedure Add(const NewSet: TGridSet);
  begin
    FSizedSets[Count] := NewSet;
    Inc(Count);
    FRanges[R].Properties := FRanges[R].Properties + PropertiesOf(NewSet.TrackSize);
  end;

begin
  FGutterSize := Gutter;
  FProperties := FProperties * kLasting;
  { pointers to the old ones are of no use any more }
  FSizedSets := nil;
  SetLength(FSizedSets, SetCount);
  Count := 0;
  for R := 0 to High(FRanges) do
  begin
    FRanges[R].Properties := FRanges[R].Properties * kLasting;
    if FRanges[R].IsCollapsed then
      Continue;
    if FRanges[R].RepeaterIndex = kNoIndex then
      Add(TGridSet.Create(FRanges[R].TrackCount))
    else
    begin
      if FRanges[R].IsImplicit then
        Tracks := ImplicitTracks
      else
        Tracks := ExplicitTracks;
      RepeaterSize := Tracks.RepeatSize(FRanges[R].RepeaterIndex);
      for I := 0 to FRanges[R].SetCount - 1 do
      begin
        SetTrackCount := FRanges[R].TrackCount div RepeaterSize;
        if I < FRanges[R].TrackCount mod RepeaterSize then
          Inc(SetTrackCount);
        Definition := Tracks.RepeatTrackSize(FRanges[R].RepeaterIndex,
          (FRanges[R].RepeaterOffset + I) mod RepeaterSize);
        if Definition.HasPercentage then
          Include(FRanges[R].Properties, Prop.kIsDependentOnAvailableSize);
        Add(TGridSet.Create(SetTrackCount, Definition, AvailableSize = kIndefiniteSize));
      end;
    end;
    FProperties := FProperties + FRanges[R].Properties;
  end;
  InitializeSets(AvailableSize);
end;

procedure TGridSizingTrackCollection.InitializeSets(const Available: TLayoutUnit);
var
  I: SizeInt;
  Item: PGridSet;
begin
  for I := 0 to High(FSizedSets) do
  begin
    Item := @FSizedSets[I];
    if Item^.TrackSize.IsFitContent then
      Item^.FitContentLimit := MinimumValueForLength(Item^.TrackSize.FitContent, Available) * Item^.TrackCount;
    if Item^.TrackSize.HasFixedMax then
      Item^.GrowthLimit := MinimumValueForLength(Item^.TrackSize.Max, Available) * Item^.TrackCount
    else
      Item^.GrowthLimit := kIndefiniteSize;
    if Item^.TrackSize.HasFixedMin then
      Item^.InitBaseSize(MinimumValueForLength(Item^.TrackSize.Min, Available) * Item^.TrackCount)
    else
      Item^.InitBaseSize(LayoutUnit(0));
  end;
end;

end.
