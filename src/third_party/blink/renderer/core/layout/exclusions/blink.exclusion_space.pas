{ blink.exclusion_space - where floats are, and what room is left beside and
  below them. After Chromium 150's third_party/blink/renderer/core/layout/
  exclusions/. Copyright 2016-2024 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - A TExclusionSpace is a value, and shares its contents until one of them gets
    another float. What was worked out goes to the new one, as in Chromium.
  - Which part of a line shape-outside takes comes from a descendant of
    TExclusionShapeData.
  - Nothing is kept about floats that were broken between columns or pages. }
unit blink.exclusion_space;

{$mode delphi}{$H+}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses blink.heap, blink.layout_unit, blink.layout_geometry;

type
  TFloatType = (kNone, kLeft, kRight);
  TClearType = (kNone, kLeft, kRight, kBoth);

  { of shape-outside }
  TExclusionShapeData = class abstract(TGarbageCollected)
  public
    { what of that line is taken, in the space of Rect. False if nothing is }
    function ExcludedSegment(const Rect: TBfcRect; const BfcBlockOffset, LineBlockSize: TLayoutUnit;
      out LogicalLeft, LogicalRight: TLayoutUnit): Boolean; virtual; abstract;
  end;

  { of a float or of initial-letter }
  TExclusionArea = class(TGarbageCollected)
  public
    Rect: TBfcRect;
    FloatType: TFloatType;
    IsForInitialLetterBox: Boolean;
    { begins no higher than all before it end }
    IsPastOtherExclusions: Boolean;
    { may be nil }
    ShapeData: TExclusionShapeData;
    constructor Create(const ARect: TBfcRect; AType: TFloatType; AShapeData: TExclusionShapeData = nil);
    constructor CreateForInitialLetterBox(const ARect: TBfcRect; AType: TFloatType);
    procedure Trace(Visitor: TVisitor); override;
    function IsSame(Other: TExclusionArea): Boolean;
  end;
  TExclusionAreas = TArray<TExclusionArea>;

  { of a line, from the left edge of the space }
  TLineLayoutOpportunity = record
    LineLeftOffset, LineRightOffset: TLayoutUnit;
    { without regard to shape-outside }
    FloatLineLeftOffset, FloatLineRightOffset: TLayoutUnit;
    BfcBlockOffset, LineBlockSize: TLayoutUnit;
    class function Create(const InlineSize: TLayoutUnit): TLineLayoutOpportunity; static;
    function AvailableInlineSize: TLayoutUnit;
    function AvailableFloatInlineSize: TLayoutUnit;
    function IsEqualToAvailableFloatInlineSize(const InlineSize: TLayoutUnit): Boolean;
  end;

  { a rectangle in which there is no float }
  TLayoutOpportunity = record
  private
    function ComputeLineLeftOffset(const SpaceLineOffset, LineBlockSize, BlockDelta: TLayoutUnit): TLayoutUnit;
    function ComputeLineRightOffset(const SpaceLineEnd, LineBlockSize, BlockDelta: TLayoutUnit): TLayoutUnit;
  public
    Rect: TBfcRect;
    { if one of them has a shape: then these floats have to be looked at for each line }
    HasShapeExclusions: Boolean;
    LineLeftShapes, LineRightShapes: TExclusionAreas;
    class function Create(const ARect: TBfcRect): TLayoutOpportunity; static;
    function IsBlockDeltaBelowShapes(const BlockDelta: TLayoutUnit): Boolean;
    { SpaceLineOffset and SpaceInlineSize are those of the block with the line }
    function ComputeLineLayoutOpportunity(const SpaceLineOffset, SpaceInlineSize, LineBlockSize,
      BlockDelta: TLayoutUnit): TLineLayoutOpportunity;
  end;
  TLayoutOpportunities = TArray<TLayoutOpportunity>;

  TExclusionSpaceData = class;

  TExclusionSpace = record
  private
    FData: TExclusionSpaceData;
  public
    procedure Trace(Visitor: TVisitor); inline;
    procedure Add(Exclusion: TExclusionArea);
    { the first one at or below Offset that has room for that, or that is as wide as is available }
    function FindLayoutOpportunity(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
      TLayoutOpportunity; overload;
    function FindLayoutOpportunity(const Offset: TBfcOffset; const AvailableInlineSize,
      MinimumInlineSize: TLayoutUnit): TLayoutOpportunity; overload;
    { from above to below, and at each height the narrow ones first }
    function AllLayoutOpportunities(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
      TLayoutOpportunities;
    { the lowest end of such floats, or Min }
    function ClearanceOffset(ClearType: TClearType): TLayoutUnit;
    function InitialLetterClearanceOffset(ClearType: TClearType): TLayoutUnit;
    function ClearanceOffsetIncludingInitialLetter(ClearType: TClearType): TLayoutUnit;
    { a later float may not be higher than that }
    function LastFloatBlockStart: TLayoutUnit;
    function IsEmpty: Boolean; inline;
    class operator Equal(const A, B: TExclusionSpace): Boolean;
  end;

  TShelfEdge = record
    BlockStart, BlockEnd: TLayoutUnit;
  end;
  TShelfEdges = TArray<TShelfEdge>;

  { from there downwards there is room without end between two sides }
  TShelf = record
    BlockOffset, LineLeft, LineRight: TLayoutUnit;
    LineLeftEdges, LineRightEdges: TShelfEdges;
    LineLeftShapes, LineRightShapes: TExclusionAreas;
    HasShapeExclusions: Boolean;
    class function Create(const ABlockOffset: TLayoutUnit): TShelf; static;
  end;

  { room that has floats on all sides }
  TClosedArea = record
    Opportunity: TLayoutOpportunity;
    LineLeftEdges, LineRightEdges: TShelfEdges;
  end;

  TDerivedGeometry = class(TGarbageCollected)
  private type
    { True if that was the last one }
    TVisit = function(const Opportunity: TLayoutOpportunity): Boolean is nested;
  private
    FShelves: TArray<TShelf>;
    FAreas: TArray<TClosedArea>;
    FBlockOffsetLimit: TLayoutUnit;
    FTrackShapeExclusions: Boolean;
    procedure InsertClosedArea(const Area: TClosedArea);
    procedure Iterate(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit; Visit: TVisit);
  public
    constructor Create(const BlockOffsetLimit: TLayoutUnit; TrackShapeExclusions: Boolean);
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Exclusion: TExclusionArea);
  end;

  TExclusionSpaceData = class(TGarbageCollected)
  private
    { by where they begin }
    FExclusions: TExclusionAreas;
    FLeftClearOffset, FRightClearOffset, FLastFloatBlockStart: TLayoutUnit;
    FInitialLetterLeftClearOffset, FInitialLetterRightClearOffset: TLayoutUnit;
    FTrackShapeExclusions: Boolean;
    FDerivedGeometry: TDerivedGeometry;
    constructor Create;
    { takes the derived geometry away from Other }
    constructor CreateFrom(Other: TExclusionSpaceData);
    procedure Add(Exclusion: TExclusionArea);
    function MaxClearOffset: TLayoutUnit;
    function DerivedGeometry(BlockOffsetLimit: TLayoutUnit): TDerivedGeometry;
  public
    procedure Trace(Visitor: TVisitor); override;
  end;

implementation

{ --- TExclusionArea --- }

constructor TExclusionArea.Create(const ARect: TBfcRect; AType: TFloatType; AShapeData: TExclusionShapeData);
begin
  Rect := ARect;
  FloatType := AType;
  ShapeData := AShapeData;
end;

constructor TExclusionArea.CreateForInitialLetterBox(const ARect: TBfcRect; AType: TFloatType);
begin
  Rect := ARect;
  FloatType := AType;
  IsForInitialLetterBox := True;
end;

procedure TExclusionArea.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(ShapeData);
  inherited;
end;

function TExclusionArea.IsSame(Other: TExclusionArea): Boolean;
begin
  Result := (Self = Other) or (FloatType = Other.FloatType) and
    (IsForInitialLetterBox = Other.IsForInitialLetterBox) and (Rect = Other.Rect) and (ShapeData = Other.ShapeData);
end;

{ --- TLineLayoutOpportunity --- }

class function TLineLayoutOpportunity.Create(const InlineSize: TLayoutUnit): TLineLayoutOpportunity;
begin
  Result := Default(TLineLayoutOpportunity);
  Result.LineRightOffset := InlineSize;
  Result.FloatLineRightOffset := InlineSize;
end;

function TLineLayoutOpportunity.AvailableInlineSize: TLayoutUnit;
begin
  Assert(LineRightOffset >= LineLeftOffset);
  Result := LineRightOffset - LineLeftOffset;
end;

function TLineLayoutOpportunity.AvailableFloatInlineSize: TLayoutUnit;
begin
  Assert(FloatLineRightOffset >= FloatLineLeftOffset);
  Result := FloatLineRightOffset - FloatLineLeftOffset;
end;

function TLineLayoutOpportunity.IsEqualToAvailableFloatInlineSize(const InlineSize: TLayoutUnit): Boolean;
begin
  Result := FloatLineLeftOffset + InlineSize = FloatLineRightOffset;
end;

{ --- TLayoutOpportunity --- }

function IntersectsExclusion(Exclusion: TExclusionArea; const BfcBlockOffset, LineBlockSize: TLayoutUnit): Boolean;
begin
  Result := (BfcBlockOffset < Exclusion.Rect.EndOffset.BlockOffset) and
    (BfcBlockOffset + LineBlockSize > Exclusion.Rect.StartOffset.BlockOffset);
end;

class function TLayoutOpportunity.Create(const ARect: TBfcRect): TLayoutOpportunity;
begin
  Result := Default(TLayoutOpportunity);
  Result.Rect := ARect;
end;

function TLayoutOpportunity.IsBlockDeltaBelowShapes(const BlockDelta: TLayoutUnit): Boolean;

  function IsBelow(const Shapes: TExclusionAreas): Boolean;
  var Exclusion: TExclusionArea;
  begin
    for Exclusion in Shapes do
      if Rect.StartOffset.BlockOffset + BlockDelta < Exclusion.Rect.EndOffset.BlockOffset then Exit(False);
    Result := True;
  end;

begin
  Assert(HasShapeExclusions);
  Result := IsBelow(LineLeftShapes) and IsBelow(LineRightShapes);
end;

function TLayoutOpportunity.ComputeLineLayoutOpportunity(const SpaceLineOffset, SpaceInlineSize, LineBlockSize,
  BlockDelta: TLayoutUnit): TLineLayoutOpportunity;
begin
  Result.LineLeftOffset := ComputeLineLeftOffset(SpaceLineOffset, LineBlockSize, BlockDelta);
  Result.LineRightOffset := ComputeLineRightOffset(SpaceLineOffset + SpaceInlineSize, LineBlockSize, BlockDelta);
  Result.FloatLineLeftOffset := Rect.StartOffset.LineOffset;
  Result.FloatLineRightOffset := Rect.EndOffset.LineOffset;
  Result.BfcBlockOffset := Rect.StartOffset.BlockOffset + BlockDelta;
  Result.LineBlockSize := LineBlockSize;
end;

function TLayoutOpportunity.ComputeLineLeftOffset(const SpaceLineOffset, LineBlockSize, BlockDelta: TLayoutUnit):
  TLayoutUnit;
var Exclusion: TExclusionArea; BfcBlockOffset, Left, Right: TLayoutUnit;
begin
  if not HasShapeExclusions or (LineLeftShapes = nil) then Exit(Rect.StartOffset.LineOffset);
  BfcBlockOffset := Rect.StartOffset.BlockOffset + BlockDelta;
  { it need not have to do with the rectangle, as this is about the floats }
  Result := SpaceLineOffset;
  for Exclusion in LineLeftShapes do
  begin
    if not IntersectsExclusion(Exclusion, BfcBlockOffset, LineBlockSize) then Continue;
    if Exclusion.ShapeData = nil then Result := MaxUnit(Result, Exclusion.Rect.EndOffset.LineOffset)
    else if Exclusion.ShapeData.ExcludedSegment(Exclusion.Rect, BfcBlockOffset, LineBlockSize, Left, Right) then
      Result := MaxUnit(Result, Right);
  end;
  Result := MinUnit(Result, Rect.EndOffset.LineOffset);
end;

function TLayoutOpportunity.ComputeLineRightOffset(const SpaceLineEnd, LineBlockSize, BlockDelta: TLayoutUnit):
  TLayoutUnit;
var Exclusion: TExclusionArea; BfcBlockOffset, Left, Right: TLayoutUnit;
begin
  if not HasShapeExclusions or (LineRightShapes = nil) then Exit(Rect.EndOffset.LineOffset);
  BfcBlockOffset := Rect.StartOffset.BlockOffset + BlockDelta;
  Result := SpaceLineEnd;
  for Exclusion in LineRightShapes do
  begin
    if not IntersectsExclusion(Exclusion, BfcBlockOffset, LineBlockSize) then Continue;
    if Exclusion.ShapeData = nil then Result := MinUnit(Result, Exclusion.Rect.StartOffset.LineOffset)
    else if Exclusion.ShapeData.ExcludedSegment(Exclusion.Rect, BfcBlockOffset, LineBlockSize, Left, Right) then
      Result := MinUnit(Result, Left);
  end;
  Result := MaxUnit(Result, Rect.StartOffset.LineOffset);
end;

{ --- TDerivedGeometry --- }

class function TShelf.Create(const ABlockOffset: TLayoutUnit): TShelf;
begin
  Result := Default(TShelf);
  Result.BlockOffset := ABlockOffset;
  Result.LineLeft := TLayoutUnit.Min;
  Result.LineRight := TLayoutUnit.Max;
end;

{ is there an exclusion somewhere between those? }
function HasSolidEdges(const Edges: TShelfEdges; const BlockStart, BlockEnd: TLayoutUnit): Boolean;
var Edge: TShelfEdge;
begin
  { the first shelf has none, and is solid }
  if Edges = nil then Exit(True);
  for Edge in Edges do
    if (Edge.BlockEnd > BlockStart) and (Edge.BlockStart < BlockEnd) then Exit(True);
  Result := False;
end;

{ those that go on below that }
function CollectSolidEdges(const Edges: TShelfEdges; const BlockOffset: TLayoutUnit): TShelfEdges;
var Edge: TShelfEdge;
begin
  Result := nil;
  for Edge in Edges do
    if Edge.BlockEnd > BlockOffset then Insert(Edge, Result, Length(Result));
end;

function Intersects(const Opportunity: TLayoutOpportunity; const Offset: TBfcOffset; const InlineSize: TLayoutUnit):
  Boolean;
begin
  Result := (Opportunity.Rect.EndOffset.LineOffset >= Offset.LineOffset) and
    (Opportunity.Rect.StartOffset.LineOffset <= Offset.LineOffset + InlineSize) and
    (Opportunity.Rect.EndOffset.BlockOffset > Offset.BlockOffset);
end;

{ the part of a closed area that is in that space }
function CutArea(const Other: TLayoutOpportunity; const Offset: TBfcOffset; const InlineSize: TLayoutUnit):
  TLayoutOpportunity;
begin
  Assert(Intersects(Other, Offset, InlineSize));
  Result := Other;
  Result.Rect := TBfcRect.Create(
    TBfcOffset.Create(MaxUnit(Other.Rect.StartOffset.LineOffset, Offset.LineOffset),
      MaxUnit(Other.Rect.StartOffset.BlockOffset, Offset.BlockOffset)),
    TBfcOffset.Create(MinUnit(Other.Rect.EndOffset.LineOffset, Offset.LineOffset + InlineSize),
      Other.Rect.EndOffset.BlockOffset));
end;

function CutShelf(const Shelf: TShelf; const Offset: TBfcOffset; const InlineSize: TLayoutUnit): TLayoutOpportunity;
var StartOffset: TBfcOffset;
begin
  StartOffset := TBfcOffset.Create(MaxUnit(Shelf.LineLeft, Offset.LineOffset),
    MaxUnit(Shelf.BlockOffset, Offset.BlockOffset));
  { a shelf may be narrower than nothing }
  Result := TLayoutOpportunity.Create(TBfcRect.Create(StartOffset, TBfcOffset.Create(
    MaxUnit(MinUnit(Shelf.LineRight, Offset.LineOffset + InlineSize), StartOffset.LineOffset), TLayoutUnit.Max)));
  if not Shelf.HasShapeExclusions then Exit;
  Result.HasShapeExclusions := True;
  Result.LineLeftShapes := Shelf.LineLeftShapes;
  Result.LineRightShapes := Shelf.LineRightShapes;
end;

constructor TDerivedGeometry.Create(const BlockOffsetLimit: TLayoutUnit; TrackShapeExclusions: Boolean);
begin
  FBlockOffsetLimit := BlockOffsetLimit;
  FTrackShapeExclusions := TrackShapeExclusions;
  { there is always one from the very top }
  FShelves := [TShelf.Create(TLayoutUnit.Min)];
end;

procedure TDerivedGeometry.Trace(Visitor: TVisitor);

  procedure TraceAreas(const Areas: TExclusionAreas);
  var Area: TExclusionArea;
  begin
    for Area in Areas do Visitor.Trace(Area);
  end;

var I: LongInt;
begin
  for I := 0 to High(FShelves) do
  begin
    TraceAreas(FShelves[I].LineLeftShapes);
    TraceAreas(FShelves[I].LineRightShapes);
  end;
  for I := 0 to High(FAreas) do
  begin
    TraceAreas(FAreas[I].Opportunity.LineLeftShapes);
    TraceAreas(FAreas[I].Opportunity.LineRightShapes);
  end;
  inherited;
end;

{ by where they begin }
procedure TDerivedGeometry.InsertClosedArea(const Area: TClosedArea);
var I: LongInt;
begin
  I := Length(FAreas);
  while (I > 0) and
    (FAreas[I - 1].Opportunity.Rect.StartOffset.BlockOffset > Area.Opportunity.Rect.StartOffset.BlockOffset) do Dec(I);
  Insert(Area, FAreas, I);
end;

procedure TDerivedGeometry.Add(Exclusion: TExclusionArea);
var
  I: LongInt;
  Copied, NewShelf: TShelf;
  Shelf: ^TShelf;
  Area: TClosedArea;
  Edge: TShelfEdge;
  EndOffset: TLayoutUnit;
  IsBetweenShelves, IsBelow, IsOverlapping: Boolean;
begin
  with Exclusion.Rect do
  begin
    Assert(StartOffset.BlockOffset >= FBlockOffsetLimit);
    if EndOffset.LineOffset <= StartOffset.LineOffset then Exit;
  end;
  EndOffset := Exclusion.Rect.EndOffset.BlockOffset;
  Edge.BlockStart := Exclusion.Rect.StartOffset.BlockOffset;
  Edge.BlockEnd := EndOffset;
  I := 0;
  while I < Length(FShelves) do
  begin
    Shelf := @FShelves[I];
    { the last one has nothing below it }
    IsBetweenShelves := (EndOffset >= Shelf.BlockOffset) and
      ((I = High(FShelves)) or (EndOffset < FShelves[I + 1].BlockOffset));
    if IsBetweenShelves then Copied := Shelf^;
    IsBelow := Exclusion.Rect.StartOffset.BlockOffset > Shelf.BlockOffset;
    if IsBelow then
    begin
      { a left one that touches the right side closes an area too, and so the other way round }
      with Exclusion.Rect do
        if Exclusion.FloatType = TFloatType.kLeft then
          IsOverlapping := (StartOffset.LineOffset <= Shelf.LineRight) and (EndOffset.LineOffset > Shelf.LineLeft)
        else
          IsOverlapping := (StartOffset.LineOffset < Shelf.LineRight) and (EndOffset.LineOffset >= Shelf.LineLeft);
      if IsOverlapping and HasSolidEdges(Shelf.LineLeftEdges, Shelf.BlockOffset, Edge.BlockStart) and
        HasSolidEdges(Shelf.LineRightEdges, Shelf.BlockOffset, Edge.BlockStart) then
      begin
        Area.Opportunity := TLayoutOpportunity.Create(TBfcRect.Create(
          TBfcOffset.Create(Shelf.LineLeft, Shelf.BlockOffset), TBfcOffset.Create(Shelf.LineRight, Edge.BlockStart)));
        if Shelf.HasShapeExclusions then
        begin
          Area.Opportunity.HasShapeExclusions := True;
          Area.Opportunity.LineLeftShapes := Shelf.LineLeftShapes;
          Area.Opportunity.LineRightShapes := Shelf.LineRightShapes;
        end;
        Area.LineLeftEdges := Shelf.LineLeftEdges;
        Area.LineRightEdges := Shelf.LineRightEdges;
        InsertClosedArea(Area);
      end;
    end;
    { it goes through the shelf, or is below: then the shelf gets narrower }
    if IsBelow or (EndOffset > Shelf.BlockOffset) then
    begin
      if Exclusion.FloatType = TFloatType.kLeft then
      begin
        if Exclusion.Rect.EndOffset.LineOffset >= Shelf.LineLeft then
        begin
          if Exclusion.Rect.EndOffset.LineOffset > Shelf.LineLeft then Shelf.LineLeftEdges := nil;
          Shelf.LineLeft := Exclusion.Rect.EndOffset.LineOffset;
          Insert(Edge, Shelf.LineLeftEdges, Length(Shelf.LineLeftEdges));
        end;
        if FTrackShapeExclusions then Insert(Exclusion, Shelf.LineLeftShapes, Length(Shelf.LineLeftShapes));
      end
      else
      begin
        if Exclusion.Rect.StartOffset.LineOffset <= Shelf.LineRight then
        begin
          if Exclusion.Rect.StartOffset.LineOffset < Shelf.LineRight then Shelf.LineRightEdges := nil;
          Shelf.LineRight := Exclusion.Rect.StartOffset.LineOffset;
          Insert(Edge, Shelf.LineRightEdges, Length(Shelf.LineRightEdges));
        end;
        if FTrackShapeExclusions then Insert(Exclusion, Shelf.LineRightShapes, Length(Shelf.LineRightShapes));
      end;
      if Exclusion.ShapeData <> nil then Shelf.HasShapeExclusions := True;
      { nothing is left of it, or it is the same as the one above }
      if (Shelf.LineLeft > Shelf.LineRight) or
        (I > 0) and (Shelf.LineLeft = FShelves[I - 1].LineLeft) and (Shelf.LineRight = FShelves[I - 1].LineRight) then
      begin
        Delete(FShelves, I, 1);
        Dec(I);
      end;
    end;
    if IsBetweenShelves then
    begin
      if EndOffset = Copied.BlockOffset then Exit;
      NewShelf := TShelf.Create(EndOffset);
      NewShelf.LineLeftEdges := CollectSolidEdges(Copied.LineLeftEdges, EndOffset);
      NewShelf.LineRightEdges := CollectSolidEdges(Copied.LineRightEdges, EndOffset);
      { some of these may be above, but that is found out for each line }
      NewShelf.LineLeftShapes := Copied.LineLeftShapes;
      NewShelf.LineRightShapes := Copied.LineRightShapes;
      NewShelf.HasShapeExclusions := Copied.HasShapeExclusions;
      if NewShelf.LineLeftEdges <> nil then NewShelf.LineLeft := Copied.LineLeft;
      if NewShelf.LineRightEdges <> nil then NewShelf.LineRight := Copied.LineRight;
      Insert(NewShelf, FShelves, I + 1);
      Exit;
    end;
    Inc(I);
  end;
end;

procedure TDerivedGeometry.Iterate(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit; Visit: TVisit);
var ShelfIndex, AreaIndex: LongInt; Shelf: ^TShelf; Area: ^TClosedArea; BlockStart, BlockEnd: TLayoutUnit;
begin
  ShelfIndex := 0;
  AreaIndex := 0;
  while (ShelfIndex < Length(FShelves)) or (AreaIndex < Length(FAreas)) do
  begin
    Shelf := @FShelves[ShelfIndex];
    if AreaIndex < Length(FAreas) then
    begin
      Area := @FAreas[AreaIndex];
      if not Intersects(Area.Opportunity, Offset, AvailableInlineSize) then
      begin
        Inc(AreaIndex);
        Continue;
      end;
      BlockStart := MaxUnit(Area.Opportunity.Rect.StartOffset.BlockOffset, Offset.BlockOffset);
      { of two at one height the closed area goes first }
      if BlockStart <= MaxUnit(Shelf.BlockOffset, Offset.BlockOffset) then
      begin
        BlockEnd := Area.Opportunity.Rect.EndOffset.BlockOffset;
        if HasSolidEdges(Area.LineLeftEdges, BlockStart, BlockEnd) and
          HasSolidEdges(Area.LineRightEdges, BlockStart, BlockEnd) and
          Visit(CutArea(Area.Opportunity, Offset, AvailableInlineSize)) then Exit;
        Inc(AreaIndex);
        Continue;
      end;
    end;
    if HasSolidEdges(Shelf.LineLeftEdges, Offset.BlockOffset, TLayoutUnit.Max) and
      HasSolidEdges(Shelf.LineRightEdges, Offset.BlockOffset, TLayoutUnit.Max) and
      Visit(CutShelf(Shelf^, Offset, AvailableInlineSize)) then Exit;
    Inc(ShelfIndex);
  end;
end;

{ --- TExclusionSpaceData --- }

constructor TExclusionSpaceData.Create;
begin
  FLeftClearOffset := TLayoutUnit.Min;
  FRightClearOffset := TLayoutUnit.Min;
  FLastFloatBlockStart := TLayoutUnit.Min;
  FInitialLetterLeftClearOffset := TLayoutUnit.Min;
  FInitialLetterRightClearOffset := TLayoutUnit.Min;
end;

constructor TExclusionSpaceData.CreateFrom(Other: TExclusionSpaceData);
begin
  FExclusions := Other.FExclusions;
  FLeftClearOffset := Other.FLeftClearOffset;
  FRightClearOffset := Other.FRightClearOffset;
  FLastFloatBlockStart := Other.FLastFloatBlockStart;
  FInitialLetterLeftClearOffset := Other.FInitialLetterLeftClearOffset;
  FInitialLetterRightClearOffset := Other.FInitialLetterRightClearOffset;
  FTrackShapeExclusions := Other.FTrackShapeExclusions;
  FDerivedGeometry := Other.FDerivedGeometry;
  Other.FDerivedGeometry := nil;
end;

procedure TExclusionSpaceData.Trace(Visitor: TVisitor);
var Exclusion: TExclusionArea;
begin
  for Exclusion in FExclusions do Visitor.Trace(Exclusion);
  Visitor.Trace(FDerivedGeometry);
  inherited;
end;

function TExclusionSpaceData.MaxClearOffset: TLayoutUnit;
begin
  Result := MaxUnit(MaxUnit(FLeftClearOffset, FRightClearOffset),
    MaxUnit(FInitialLetterLeftClearOffset, FInitialLetterRightClearOffset));
end;

procedure TExclusionSpaceData.Add(Exclusion: TExclusionArea);
var Start, Clear: TLayoutUnit; Place: LongInt;
begin
  if not FTrackShapeExclusions and (Exclusion.ShapeData <> nil) then
  begin
    FTrackShapeExclusions := True;
    FDerivedGeometry := nil;
  end;
  Start := Exclusion.Rect.StartOffset.BlockOffset;
  Exclusion.IsPastOtherExclusions := Start >= MaxClearOffset;
  Clear := Exclusion.Rect.EndOffset.BlockOffset;
  Place := Length(FExclusions);
  if Exclusion.IsForInitialLetterBox then
  begin
    if Exclusion.FloatType = TFloatType.kLeft then
      FInitialLetterLeftClearOffset := MaxUnit(FInitialLetterLeftClearOffset, Clear)
    else FInitialLetterRightClearOffset := MaxUnit(FInitialLetterRightClearOffset, Clear);
    { it may go before floats that are here already }
    while (Place > 0) and (FExclusions[Place - 1].Rect.StartOffset.BlockOffset > Start) do Dec(Place);
    if Place < Length(FExclusions) then FDerivedGeometry := nil;
  end
  else
  begin
    FLastFloatBlockStart := MaxUnit(FLastFloatBlockStart, Start);
    if Exclusion.FloatType = TFloatType.kLeft then FLeftClearOffset := MaxUnit(FLeftClearOffset, Clear)
    else FRightClearOffset := MaxUnit(FRightClearOffset, Clear);
  end;
  if FDerivedGeometry <> nil then FDerivedGeometry.Add(Exclusion);
  Insert(Exclusion, FExclusions, Place);
end;

function TExclusionSpaceData.DerivedGeometry(BlockOffsetLimit: TLayoutUnit): TDerivedGeometry;
var First, Last, Middle: LongInt;
begin
  if (FDerivedGeometry <> nil) and (BlockOffsetLimit >= FDerivedGeometry.FBlockOffsetLimit) then
    Exit(FDerivedGeometry);
  { the first that begins there or later }
  First := 0;
  Last := Length(FExclusions);
  while First < Last do
  begin
    Middle := (First + Last) div 2;
    if FExclusions[Middle].Rect.StartOffset.BlockOffset < BlockOffsetLimit then First := Middle + 1
    else Last := Middle;
  end;
  if First = 0 then BlockOffsetLimit := TLayoutUnit.Min
  else
  begin
    { all before one that is past all others can not matter }
    Dec(First);
    while (First > 0) and not FExclusions[First].IsPastOtherExclusions do Dec(First);
    BlockOffsetLimit := FExclusions[First].Rect.StartOffset.BlockOffset;
  end;
  FDerivedGeometry := TDerivedGeometry.Create(BlockOffsetLimit, FTrackShapeExclusions);
  for First := First to High(FExclusions) do FDerivedGeometry.Add(FExclusions[First]);
  Result := FDerivedGeometry;
end;

{ --- TExclusionSpace --- }

{ as if there were no floats }
function WholeOpportunity(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit): TLayoutOpportunity;
begin
  Result := TLayoutOpportunity.Create(TBfcRect.Create(Offset, TBfcOffset.Create(
    Offset.LineOffset + AvailableInlineSize.ClampNegativeToZero, TLayoutUnit.Max)));
end;

procedure TExclusionSpace.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FData);
end;

procedure TExclusionSpace.Add(Exclusion: TExclusionArea);
begin
  if FData = nil then FData := TExclusionSpaceData.Create else FData := TExclusionSpaceData.CreateFrom(FData);
  FData.Add(Exclusion);
end;

function TExclusionSpace.FindLayoutOpportunity(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
  TLayoutOpportunity;
begin
  Result := FindLayoutOpportunity(Offset, AvailableInlineSize, LayoutUnit(0));
end;

function TExclusionSpace.FindLayoutOpportunity(const Offset: TBfcOffset; const AvailableInlineSize,
  MinimumInlineSize: TLayoutUnit): TLayoutOpportunity;
var Found: TLayoutOpportunity;

  { it fits as well if all that is available is less than the least size }
  function Fits(const Opportunity: TLayoutOpportunity): Boolean;
  begin
    Result := (Opportunity.Rect.InlineSize >= MinimumInlineSize) or
      (Opportunity.Rect.InlineSize = AvailableInlineSize) and
      (Opportunity.Rect.StartOffset.LineOffset = Offset.LineOffset);
    if Result then Found := Opportunity;
  end;

begin
  if (FData = nil) or (Offset.BlockOffset >= FData.MaxClearOffset) then
    Exit(WholeOpportunity(Offset, AvailableInlineSize));
  Found := TLayoutOpportunity.Create(TBfcRect.Create(TBfcOffset.Create(TLayoutUnit.Min, TLayoutUnit.Min),
    TBfcOffset.Create(TLayoutUnit.Max, TLayoutUnit.Max)));
  FData.DerivedGeometry(Offset.BlockOffset).Iterate(Offset, AvailableInlineSize, Fits);
  Result := Found;
end;

function TExclusionSpace.AllLayoutOpportunities(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
  TLayoutOpportunities;
var All: TLayoutOpportunities;

  function Take(const Opportunity: TLayoutOpportunity): Boolean;
  begin
    Insert(Opportunity, All, Length(All));
    Result := False;
  end;

begin
  if (FData = nil) or (Offset.BlockOffset >= FData.MaxClearOffset) then
    Exit([WholeOpportunity(Offset, AvailableInlineSize)]);
  All := nil;
  FData.DerivedGeometry(Offset.BlockOffset).Iterate(Offset, AvailableInlineSize, Take);
  Result := All;
end;

function TExclusionSpace.ClearanceOffset(ClearType: TClearType): TLayoutUnit;
begin
  Result := TLayoutUnit.Min;
  if FData = nil then Exit;
  if ClearType in [TClearType.kLeft, TClearType.kBoth] then Result := FData.FLeftClearOffset;
  if ClearType in [TClearType.kRight, TClearType.kBoth] then Result := MaxUnit(Result, FData.FRightClearOffset);
end;

function TExclusionSpace.InitialLetterClearanceOffset(ClearType: TClearType): TLayoutUnit;
begin
  Result := TLayoutUnit.Min;
  if FData = nil then Exit;
  if ClearType in [TClearType.kLeft, TClearType.kBoth] then Result := FData.FInitialLetterLeftClearOffset;
  if ClearType in [TClearType.kRight, TClearType.kBoth] then
    Result := MaxUnit(Result, FData.FInitialLetterRightClearOffset);
end;

function TExclusionSpace.ClearanceOffsetIncludingInitialLetter(ClearType: TClearType): TLayoutUnit;
begin
  Result := MaxUnit(ClearanceOffset(ClearType), InitialLetterClearanceOffset(TClearType.kBoth));
end;

function TExclusionSpace.LastFloatBlockStart: TLayoutUnit;
begin
  if FData = nil then Result := TLayoutUnit.Min else Result := FData.FLastFloatBlockStart;
end;

function TExclusionSpace.IsEmpty: Boolean;
begin
  Result := (FData = nil) or (FData.FExclusions = nil);
end;

class operator TExclusionSpace.Equal(const A, B: TExclusionSpace): Boolean;
var I: LongInt;
begin
  if A.FData = B.FData then Exit(True);
  if A.IsEmpty or B.IsEmpty then Exit(A.IsEmpty and B.IsEmpty);
  if Length(A.FData.FExclusions) <> Length(B.FData.FExclusions) then Exit(False);
  for I := 0 to High(A.FData.FExclusions) do
    if not A.FData.FExclusions[I].IsSame(B.FData.FExclusions[I]) then Exit(False);
  Result := True;
end;

end.
