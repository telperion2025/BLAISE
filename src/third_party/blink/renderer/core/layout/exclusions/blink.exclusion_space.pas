{ blink.exclusion_space - where floats are, and what room is left beside and
  below them. After Chromium 150's third_party/blink/renderer/core/layout/
  exclusions/. Copyright 2016-2024 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A TExclusionSpace is a value, and shares its contents until one of them gets
    another float. What was worked out goes to the new one, as in Chromium.
  - Which part of a line shape-outside takes comes from a descendant of
    TExclusionShapeData.
  - Nothing is kept about floats that were broken between columns or pages. }
unit blink.exclusion_space;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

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
    { with its margins, in the space of the formatting context }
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
    { the same place, the same side and the same shape }
    function IsSame(Other: TExclusionArea): Boolean;
  end;
  { one after the other, as they were added }
  TExclusionAreas = TArray<TExclusionArea>;

  { of a line, from the left edge of the space }
  TLineLayoutOpportunity = record
    LineLeftOffset, LineRightOffset: TLayoutUnit;
    { without regard to shape-outside }
    FloatLineLeftOffset, FloatLineRightOffset: TLayoutUnit;
    BfcBlockOffset, LineBlockSize: TLayoutUnit;
    class function Create(const InlineSize: TLayoutUnit): TLineLayoutOpportunity; static;
    { between the two sides, with shapes }
    function AvailableInlineSize: TLayoutUnit;
    { the same if all floats were rectangles }
    function AvailableFloatInlineSize: TLayoutUnit;
    function IsEqualToAvailableFloatInlineSize(const InlineSize: TLayoutUnit): Boolean;
  end;

  { a rectangle in which there is no float }
  TLayoutOpportunity = record
  private
    function ComputeLineLeftOffset(const SpaceLineOffset, LineBlockSize, BlockDelta: TLayoutUnit): TLayoutUnit;
    function ComputeLineRightOffset(const SpaceLineEnd, LineBlockSize, BlockDelta: TLayoutUnit): TLayoutUnit;
  public
    { it may go down without end }
    Rect: TBfcRect;
    { if one of them has a shape: then these floats have to be looked at for each line }
    HasShapeExclusions: Boolean;
    LineLeftShapes, LineRightShapes: TExclusionAreas;
    class function Create(const ARect: TBfcRect): TLayoutOpportunity; static;
    { are all shapes above a line that begins so far down in it? }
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
    { the space gets data of its own. Copies that were made before stay as they
      are }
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

  { a stretch of a side where a float really is }
  TShelfEdge = record
    BlockStart, BlockEnd: TLayoutUnit;
  end;
  TShelfEdges = TArray<TShelfEdge>;

  { from there downwards there is room without end between two sides }
  TShelf = record
    { from the bottom of a float downwards. Min and Max: no float on that side }
    BlockOffset, LineLeft, LineRight: TLayoutUnit;
    { where floats touch those sides. A side without any is open }
    LineLeftEdges, LineRightEdges: TShelfEdges;
    LineLeftShapes, LineRightShapes: TExclusionAreas;
    HasShapeExclusions: Boolean;
    class function Create(const ABlockOffset: TLayoutUnit): TShelf; static;
  end;

  { room that has floats on all sides }
  TClosedArea = record
    Opportunity: TLayoutOpportunity;
    { a side that no float touches may have been closed by one that is above the
      room asked for }
    LineLeftEdges, LineRightEdges: TShelfEdges;
  end;

  TDerivedGeometry = class(TGarbageCollected)
  private type
    { True if that was the last one }
    TVisit = function(const Opportunity: TLayoutOpportunity): Boolean is nested;
  private
    { from above to below }
    FShelves: TArray<TShelf>;
    FAreas: TArray<TClosedArea>;
    { what is above that was left out, so nobody may ask for it }
    FBlockOffsetLimit: TLayoutUnit;
    FTrackShapeExclusions: Boolean;
    { keeps the order }
    procedure InsertClosedArea(const Area: TClosedArea);
    { gives the room in the order from above to below, until Visit has enough }
    procedure Iterate(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit; Visit: TVisit);
  public
    constructor Create(const BlockOffsetLimit: TLayoutUnit; TrackShapeExclusions: Boolean);
    procedure Trace(Visitor: TVisitor); override;
    { changes shelves, and closes areas }
    procedure Add(Exclusion: TExclusionArea);
  end;

  TExclusionSpaceData = class(TGarbageCollected)
  { what is below belongs to one version of the space, and is not changed once
    there is a later one }
  private
    { by where they begin }
    FExclusions: TExclusionAreas;
    { the lowest edge on either side, for clear }
    FLeftClearOffset, FRightClearOffset, FLastFloatBlockStart: TLayoutUnit;
    FInitialLetterLeftClearOffset, FInitialLetterRightClearOffset: TLayoutUnit;
    { only pages with shape-outside need the lists of shapes }
    FTrackShapeExclusions: Boolean;
    { worked out when somebody asks for room. Only the newest version has it }
    FDerivedGeometry: TDerivedGeometry;
    constructor Create;
    { takes the derived geometry away from Other }
    constructor CreateFrom(Other: TExclusionSpaceData);
    procedure Add(Exclusion: TExclusionArea);
    { below that there are no floats at all }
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
  { the same one is the usual case, so it is asked for first }
  Result := (Self = Other) or (FloatType = Other.FloatType) and
    (IsForInitialLetterBox = Other.IsForInitialLetterBox) and (Rect = Other.Rect) and (ShapeData = Other.ShapeData);
end;

{ --- TLineLayoutOpportunity --- }

class function TLineLayoutOpportunity.Create(const InlineSize: TLayoutUnit): TLineLayoutOpportunity;
begin
  { a line without floats }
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

{ do they have some height in common? Those that only touch do not }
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

{ then a line can use the whole width of the rectangle }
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
  { the sides with regard to shapes, then without }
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
    { a float beside another line }
    if not IntersectsExclusion(Exclusion, BfcBlockOffset, LineBlockSize) then Continue;
    { without a shape it is its whole rectangle }
    if Exclusion.ShapeData = nil then Result := MaxUnit(Result, Exclusion.Rect.EndOffset.LineOffset)
    else if Exclusion.ShapeData.ExcludedSegment(Exclusion.Rect, BfcBlockOffset, LineBlockSize, Left, Right) then
      Result := MaxUnit(Result, Right);
  end;
  { it is never narrower than nothing }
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
  { touching sides count here, as the room may have no width }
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

{ a shelf has no end, so the room goes down to Max }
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

{ begins empty, and floats are added one by one }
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
  { most come last, so the search begins there }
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
    { floats come from above to below, so none begins above the limit }
    Assert(StartOffset.BlockOffset >= FBlockOffsetLimit);
    { one without width keeps nothing out }
    if EndOffset.LineOffset <= StartOffset.LineOffset then Exit;
  end;
  { goes through all shelves. Each may end here, get narrower, or be split in
    two }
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
    { as it was before the float, for the part that is below it }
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
      { with floats on both sides there is room that ends here }
      if IsOverlapping and HasSolidEdges(Shelf.LineLeftEdges, Shelf.BlockOffset, Edge.BlockStart) and
        HasSolidEdges(Shelf.LineRightEdges, Shelf.BlockOffset, Edge.BlockStart) then
      begin
        { its room is from the shelf down to the float }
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
        { the area does not change any more, as later floats are lower }
        InsertClosedArea(Area);
      end;
    end;
    { it goes through the shelf, or is below: then the shelf gets narrower }
    if IsBelow or (EndOffset > Shelf.BlockOffset) then
    begin
      { it moves the side of the shelf, unless another float is there already }
      if Exclusion.FloatType = TFloatType.kLeft then
      begin
        if Exclusion.Rect.EndOffset.LineOffset >= Shelf.LineLeft then
        begin
          { the edges before it are further out, so they do not touch any more }
          if Exclusion.Rect.EndOffset.LineOffset > Shelf.LineLeft then Shelf.LineLeftEdges := nil;
          Shelf.LineLeft := Exclusion.Rect.EndOffset.LineOffset;
          Insert(Edge, Shelf.LineLeftEdges, Length(Shelf.LineLeftEdges));
        end;
        { lines have to look at it even if it does not move the side }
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
    { the float ends between two shelves, so a new one begins there }
    if IsBetweenShelves then
    begin
      { the shelf at that height is there already }
      if EndOffset = Copied.BlockOffset then Exit;
      NewShelf := TShelf.Create(EndOffset);
      NewShelf.LineLeftEdges := CollectSolidEdges(Copied.LineLeftEdges, EndOffset);
      NewShelf.LineRightEdges := CollectSolidEdges(Copied.LineRightEdges, EndOffset);
      { some of these may be above, but that is found out for each line }
      NewShelf.LineLeftShapes := Copied.LineLeftShapes;
      NewShelf.LineRightShapes := Copied.LineRightShapes;
      NewShelf.HasShapeExclusions := Copied.HasShapeExclusions;
      { a side that no float touches any more is open again }
      if NewShelf.LineLeftEdges <> nil then NewShelf.LineLeft := Copied.LineLeft;
      if NewShelf.LineRightEdges <> nil then NewShelf.LineRight := Copied.LineRight;
      Insert(NewShelf, FShelves, I + 1);
      { all shelves further down are below the float }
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
  { there are always shelves left, since they go on for ever }
  while (ShelfIndex < Length(FShelves)) or (AreaIndex < Length(FAreas)) do
  begin
    Shelf := @FShelves[ShelfIndex];
    { areas and shelves are gone through together, by where they begin }
    if AreaIndex < Length(FAreas) then
    begin
      Area := @FAreas[AreaIndex];
      { above the place, or beside it }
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
        { the float at its side may be above the place that is asked for. Then a
          larger room comes later }
        if HasSolidEdges(Area.LineLeftEdges, BlockStart, BlockEnd) and
          HasSolidEdges(Area.LineRightEdges, BlockStart, BlockEnd) and
          Visit(CutArea(Area.Opportunity, Offset, AvailableInlineSize)) then Exit;
        Inc(AreaIndex);
        Continue;
      end;
    end;
    { the same for a shelf }
    if HasSolidEdges(Shelf.LineLeftEdges, Offset.BlockOffset, TLayoutUnit.Max) and
      HasSolidEdges(Shelf.LineRightEdges, Offset.BlockOffset, TLayoutUnit.Max) and
      Visit(CutShelf(Shelf^, Offset, AvailableInlineSize)) then Exit;
    Inc(ShelfIndex);
  end;
end;

{ --- TExclusionSpaceData --- }

constructor TExclusionSpaceData.Create;
begin
  { Min: nothing to be below of }
  FLeftClearOffset := TLayoutUnit.Min;
  FRightClearOffset := TLayoutUnit.Min;
  FLastFloatBlockStart := TLayoutUnit.Min;
  FInitialLetterLeftClearOffset := TLayoutUnit.Min;
  FInitialLetterRightClearOffset := TLayoutUnit.Min;
end;

constructor TExclusionSpaceData.CreateFrom(Other: TExclusionSpaceData);
begin
  { the list is shared as long as nobody changes it }
  FExclusions := Other.FExclusions;
  FLeftClearOffset := Other.FLeftClearOffset;
  FRightClearOffset := Other.FRightClearOffset;
  FLastFloatBlockStart := Other.FLastFloatBlockStart;
  FInitialLetterLeftClearOffset := Other.FInitialLetterLeftClearOffset;
  FInitialLetterRightClearOffset := Other.FInitialLetterRightClearOffset;
  FTrackShapeExclusions := Other.FTrackShapeExclusions;
  { only one can have it, as it changes with each float }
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
  { the first shape: what was worked out before did not keep lists }
  if not FTrackShapeExclusions and (Exclusion.ShapeData <> nil) then
  begin
    FTrackShapeExclusions := True;
    FDerivedGeometry := nil;
  end;
  { is it below all that is here? Then others do not matter beside it }
  Start := Exclusion.Rect.StartOffset.BlockOffset;
  Exclusion.IsPastOtherExclusions := Start >= MaxClearOffset;
  Clear := Exclusion.Rect.EndOffset.BlockOffset;
  Place := Length(FExclusions);
  { those of initial letters are kept apart, as clear does not see them }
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
    { no later float may begin higher }
    FLastFloatBlockStart := MaxUnit(FLastFloatBlockStart, Start);
    if Exclusion.FloatType = TFloatType.kLeft then FLeftClearOffset := MaxUnit(FLeftClearOffset, Clear)
    else FRightClearOffset := MaxUnit(FRightClearOffset, Clear);
  end;
  { the new float is added to what is known, instead of beginning again }
  if FDerivedGeometry <> nil then FDerivedGeometry.Add(Exclusion);
  Insert(Exclusion, FExclusions, Place);
end;

function TExclusionSpaceData.DerivedGeometry(BlockOffsetLimit: TLayoutUnit): TDerivedGeometry;
var First, Last, Middle: LongInt;
begin
  { is what is known good enough for that height? }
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
    { a line there cannot be beside those that end above }
    while (First > 0) and not FExclusions[First].IsPastOtherExclusions do Dec(First);
    BlockOffsetLimit := FExclusions[First].Rect.StartOffset.BlockOffset;
  end;
  { begins again with the floats that matter }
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
  { a new version, which takes what was worked out from the old one }
  if FData = nil then FData := TExclusionSpaceData.Create else FData := TExclusionSpaceData.CreateFrom(FData);
  FData.Add(Exclusion);
end;

function TExclusionSpace.FindLayoutOpportunity(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
  TLayoutOpportunity;
begin
  Result := FindLayoutOpportunity(Offset, AvailableInlineSize, LayoutUnit(0));
end;

{ the usual question of lines and floats }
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
  { below all floats, or there are none }
  if (FData = nil) or (Offset.BlockOffset >= FData.MaxClearOffset) then
    Exit(WholeOpportunity(Offset, AvailableInlineSize));
  { cannot be left, since the last shelf is as wide as all there is }
  Found := TLayoutOpportunity.Create(TBfcRect.Create(TBfcOffset.Create(TLayoutUnit.Min, TLayoutUnit.Min),
    TBfcOffset.Create(TLayoutUnit.Max, TLayoutUnit.Max)));
  { stops at the first one that fits }
  FData.DerivedGeometry(Offset.BlockOffset).Iterate(Offset, AvailableInlineSize, Fits);
  Result := Found;
end;

function TExclusionSpace.AllLayoutOpportunities(const Offset: TBfcOffset; const AvailableInlineSize: TLayoutUnit):
  TLayoutOpportunities;
var All: TLayoutOpportunities;

  { takes all, and never says that it is enough }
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
  { initial letters of both sides count, whatever clear says }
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
  { the same version, which is nearly always so }
  if A.FData = B.FData then Exit(True);
  if A.IsEmpty or B.IsEmpty then Exit(A.IsEmpty and B.IsEmpty);
  if Length(A.FData.FExclusions) <> Length(B.FData.FExclusions) then Exit(False);
  for I := 0 to High(A.FData.FExclusions) do
    if not A.FData.FExclusions[I].IsSame(B.FData.FExclusions[I]) then Exit(False);
  Result := True;
end;

end.
