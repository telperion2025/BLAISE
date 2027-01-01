{ blink.grid_placement - in which rows and columns the items of a grid go. After Chromium 150's
  third_party/blink/renderer/core/layout/grid/grid_placement.*, and GridPlacementData of grid_data.h. Copyright 2021
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The major direction is the one in which the grid grows: rows, unless grid-auto-flow is column. Items that say where
  they go are placed first. A cursor then goes through the grid, and looks for room for the others. }
unit blink.grid_placement;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.computed_style, blink.grid_area, blink.grid_track_list, blink.grid_line_resolver;

type
  TGridPlacementData = class(TGarbageCollected)
  public
    { kept to see if the places still hold }
    LineResolver: TGridLineResolver;
    { of all items in the order in which they were given }
    ItemPositions: TArray<TGridArea>;
    { lines before the first that was asked for }
    StartOffset: array [TGridTrackDirection] of LongInt;
    constructor Create(ALineResolver: TGridLineResolver);
    procedure Trace(Visitor: TVisitor); override;
    function ExplicitGridTrackCount(Direction: TGridTrackDirection): LongInt;
  end;

function PlaceGridItems(LineResolver: TGridLineResolver; const ItemStyles: TArray<TComputedStyle>):
  TGridPlacementData;

{ for one with position: absolute. kNoIndex if the grid has no such line, or it says nothing. EndLineOfGrid: the last
  one that there is }
procedure ResolveOutOfFlowGridLines(LineResolver: TGridLineResolver; ItemStyle: TComputedStyle;
  Direction: TGridTrackDirection; StartOffset, EndLineOfGrid: LongInt; out StartLine, EndLine: LongInt);

implementation

uses
  Math, blink.hash_map;

type
  { may the cursor go anywhere, or is one of the lines fixed? }
  TMovement = (kAuto, kForceMajorLine, kForceMinorLine);

  { lines in the major and in the minor direction. The major one counts first }
  TPosition = record
    MajorLine, MinorLine: LongInt;
    class operator LessThan(const A, B: TPosition): Boolean;
    class operator LessThanOrEqual(const A, B: TPosition): Boolean;
  end;

  { a rectangle that is taken }
  TPlacedItem = class(TGarbageCollected)
  public
    Start, End_: TPosition;
    { in a list, from the first that begins to the last }
    Previous, Next: TPlacedItem;
    { the last line of its last row }
    function EndOnPreviousMajorLine: TPosition;
  end;
  TPlacedItems = TArray<TPlacedItem>;

  { in the order in which they begin }
  TPlacedList = record
    First, Last: TPlacedItem;
    { Before: nil for the end }
    procedure InsertBefore(Item, Before: TPlacedItem);
  end;

  TCursor = record
  { goes over the items in their order, and knows which are in its way }
  private
    { those that the line of the cursor goes through; the one that ends first is the first }
    FOverlapping: TPlacedItems;
    { may the next step go right to where an item ends? }
    FMovesToItemEnd: Boolean;
    { the first item that begins after the cursor }
    FNext: TPlacedItem;
    FPosition: TPosition;
    { to the next row, or further if nothing ends before }
    procedure MoveToNextMajorLine(AllowMinorMovement: Boolean);
    { drops the ones above, and adds those that begin here }
    procedure UpdateOverlapping;
  public
    constructor Create(FirstItem: TPlacedItem);
    { to the first place at or after this one with room for that }
    procedure MoveToFit(MajorSpan, MinorSpan, MinorEnd: LongInt; Movement: TMovement);
    procedure MoveToMajorLine(Line: LongInt);
    procedure MoveToMinorLine(Line: LongInt);
    { the cursor goes on after an item that was put there }
    procedure ItemWasPlaced(Item: TPlacedItem);
    property MajorLine: LongInt read FPosition.MajorLine;
    property MinorLine: LongInt read FPosition.MinorLine;
    property Next: TPlacedItem read FNext;
  end;

  TPlacement = class
  private
    FData: TGridPlacementData;
    { dense: gaps are filled with later items }
    FIsDense: Boolean;
    FMajor, FMinor: TGridTrackDirection;
    { how wide the grid is in the minor direction }
    FMinorEnd: LongInt;
    FPlaced: TPlacedList;
    { indexes of ItemPositions }
    FLocked, FNotLocked: TArray<LongInt>;
    function SpanOf(Index: LongInt; Direction: TGridTrackDirection): TGridSpan;
    { gives a place in one direction }
    procedure SetSpan(Index: LongInt; Direction: TGridTrackDirection; StartLine, Size: LongInt);
    function NewPlacedItem(Index: LongInt): TPlacedItem;
    procedure PlaceAtCursor(Index: LongInt; var Cursor: TCursor);
    { where the grid ends by its template }
    function IntrinsicEndLine(Direction: TGridTrackDirection): LongInt;
    { a subgrid does not grow }
    procedure ClampMinorEndToSubgrid;
    procedure ClampToSubgrid(Direction: TGridTrackDirection);
    { places all that say where they go }
    procedure PlaceDefiniteItems(const Styles: TArray<TComputedStyle>);
    { those that say their row but not their column }
    procedure PlaceLockedItems;
    procedure PlaceItem(Index: LongInt; var Cursor: TCursor);
  public
    constructor Create(LineResolver: TGridLineResolver);
    procedure Run(const Styles: TArray<TComputedStyle>);
  end;

{ --- TGridPlacementData --- }

constructor TGridPlacementData.Create(ALineResolver: TGridLineResolver);
begin
  inherited Create;
  LineResolver := ALineResolver;
end;

procedure TGridPlacementData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(LineResolver);
end;

function TGridPlacementData.ExplicitGridTrackCount(Direction: TGridTrackDirection): LongInt;
begin
  Result := LineResolver.ExplicitGridTrackCount(Direction);
end;

{ --- TPosition, TPlacedItem and TPlacedList --- }

class operator TPosition.LessThan(const A, B: TPosition): Boolean;
begin
  if A.MajorLine <> B.MajorLine then
    Result := A.MajorLine < B.MajorLine
  else
    Result := A.MinorLine < B.MinorLine;
end;

class operator TPosition.LessThanOrEqual(const A, B: TPosition): Boolean;
begin
  Result := not (B < A);
end;

function TPlacedItem.EndOnPreviousMajorLine: TPosition;
begin
  Result.MajorLine := End_.MajorLine - 1;
  Result.MinorLine := End_.MinorLine;
end;

procedure TPlacedList.InsertBefore(Item, Before: TPlacedItem);
begin
  { between its neighbours, or at the end }
  Item.Next := Before;
  if Before = nil then
  begin
    Item.Previous := Last;
    Last := Item;
  end
  else
  begin
    Item.Previous := Before.Previous;
    Before.Previous := Item;
  end;
  if Item.Previous = nil then
    First := Item
  else
    Item.Previous.Next := Item;
end;

{ stable }
procedure SortByStart(var Items: TPlacedItems);

  procedure Merge(var Source, Target: TPlacedItems; Low, High: LongInt);
  var
    Middle, I, J, K: LongInt;
  begin
    if Low >= High then
      Exit;
    Middle := (Low + High) div 2;
    Merge(Target, Source, Low, Middle);
    Merge(Target, Source, Middle + 1, High);
    I := Low;
    J := Middle + 1;
    for K := Low to High do
      { of two that are equal the left one goes first }
      if (J > High) or ((I <= Middle) and (Source[I].Start <= Source[J].Start)) then
      begin
        Target[K] := Source[I];
        Inc(I);
      end
      else
      begin
        Target[K] := Source[J];
        Inc(J);
      end;
  end;

var
  Other: TPlacedItems;
begin
  { the two change places at each level }
  Other := Copy(Items);
  Merge(Other, Items, 0, High(Items));
end;

{ --- TCursor --- }

constructor TCursor.Create(FirstItem: TPlacedItem);
begin
  FOverlapping := nil;
  FMovesToItemEnd := True;
  FNext := FirstItem;
  FPosition.MajorLine := 0;
  FPosition.MinorLine := 0;
end;

procedure TCursor.MoveToFit(MajorSpan, MinorSpan, MinorEnd: LongInt; Movement: TMovement);
var
  NextMinor, LastStart: LongInt;
  AllowMinorMovement: Boolean;

  { no more room in this row, or the column is fixed and taken }
  function NeedsNextMajorLine: Boolean;
  begin
    Result := (NextMinor > LastStart) or (not AllowMinorMovement and (NextMinor <> FPosition.MinorLine));
  end;

  { True if the cursor may stay. Otherwise it is moved, and all is looked at again }
  function FitsHere: Boolean;
  begin
    if NeedsNextMajorLine then
      MoveToNextMajorLine(AllowMinorMovement)
    else if FPosition.MinorLine = NextMinor then
      Exit(True)
    else
      MoveToMinorLine(NextMinor);
    Result := False;
  end;

var
  Item: TPlacedItem;
  I: SizeInt;
begin
  Assert(MinorSpan <= MinorEnd);
  { with a fixed column only the rows change }
  AllowMinorMovement := Movement <> TMovement.kForceMinorLine;
  LastStart := MinorEnd;
  { the last column in which it could begin. A fixed row may make the grid wider }
  if Movement <> TMovement.kForceMajorLine then
    Dec(LastStart, MinorSpan);
  if FPosition.MinorLine > LastStart then
    MoveToNextMajorLine(AllowMinorMovement);
  while True do
  begin
    UpdateOverlapping;
    NextMinor := FPosition.MinorLine;
    { goes past all that are in the way in this row }
    for I := 0 to High(FOverlapping) do
      if (NextMinor < FOverlapping[I].End_.MinorLine) and
        (FOverlapping[I].Start.MinorLine < NextMinor + MinorSpan) then
      begin
        NextMinor := FOverlapping[I].End_.MinorLine;
        if NeedsNextMajorLine then
          Break;
      end;
    if not FitsHere then
      Continue;

    { there is room at this line; is there further on? }
    Item := FNext;
    { the item is several rows high: is something further down in the way? }
    while Item <> nil do
    begin
      if (NextMinor < Item.End_.MinorLine) and (FPosition.MajorLine < Item.End_.MajorLine) and
        (Item.Start.MajorLine < FPosition.MajorLine + MajorSpan) and
        (Item.Start.MinorLine < NextMinor + MinorSpan) then
      begin
        NextMinor := Item.End_.MinorLine;
        if NeedsNextMajorLine then
          Break;
      end;
      { these begin later still }
      if Item.Start.MajorLine >= FPosition.MajorLine + MajorSpan then
        Break;
      Item := Item.Next;
    end;
    if FitsHere then
      Break;
  end;
end;

procedure TCursor.UpdateOverlapping;
var
  LastPosition: TPosition;
  Place: LongInt;
begin
  { those that end above the cursor are done with }
  while FOverlapping <> nil do
  begin
    LastPosition := FOverlapping[0].EndOnPreviousMajorLine;
    if FPosition < LastPosition then
      Break;
    if FPosition.MajorLine = LastPosition.MajorLine then
      FMovesToItemEnd := False;
    Delete(FOverlapping, 0, 1);
  end;
  { the ones that began since the last time }
  while (FNext <> nil) and (FNext.Start <= FPosition) do
  begin
    LastPosition := FNext.EndOnPreviousMajorLine;
    if FPosition.MajorLine <= LastPosition.MajorLine then
      FMovesToItemEnd := False;
    if FPosition < LastPosition then
    begin
      { sorted by their end, so that the first is the next to go }
      Place := Length(FOverlapping);
      while (Place > 0) and (FNext.End_ < FOverlapping[Place - 1].End_) do
        Dec(Place);
      Insert(FNext, FOverlapping, Place);
    end;
    FNext := FNext.Next;
  end;
end;

procedure TCursor.MoveToMajorLine(Line: LongInt);
begin
  Assert(FPosition.MajorLine <= Line);
  FPosition.MajorLine := Line;
end;

procedure TCursor.MoveToMinorLine(Line: LongInt);
begin
  { a line further back is in the next row }
  if Line < FPosition.MinorLine then
    Inc(FPosition.MajorLine);
  FPosition.MinorLine := Line;
end;

procedure TCursor.MoveToNextMajorLine(AllowMinorMovement: Boolean);
begin
  Inc(FPosition.MajorLine);
  { nothing ends before the first of these does }
  if FMovesToItemEnd and (FOverlapping <> nil) then
    FPosition.MajorLine := FOverlapping[0].End_.MajorLine;
  if AllowMinorMovement then
    FPosition.MinorLine := 0;
  FMovesToItemEnd := True;
end;

procedure TCursor.ItemWasPlaced(Item: TPlacedItem);
begin
  Assert(Item.Next = FNext);
  FNext := Item;
  MoveToMinorLine(Item.End_.MinorLine);
  UpdateOverlapping;
end;

{ --- TPlacement --- }

constructor TPlacement.Create(LineResolver: TGridLineResolver);
begin
  FData := TGridPlacementData.Create(LineResolver);
  FIsDense := IsGridAutoFlowDense(LineResolver.Template.Style);
  { rows, unless it grows by columns }
  FMajor := TGridTrackDirection.kForRows;
  if IsGridAutoFlowColumn(LineResolver.Template.Style) then
    FMajor := TGridTrackDirection.kForColumns;
  FMinor := OtherDirection(FMajor);
end;

function TPlacement.SpanOf(Index: LongInt; Direction: TGridTrackDirection): TGridSpan;
begin
  Result := FData.ItemPositions[Index].Span(Direction = TGridTrackDirection.kForColumns);
end;

procedure TPlacement.SetSpan(Index: LongInt; Direction: TGridTrackDirection; StartLine, Size: LongInt);
begin
  FData.ItemPositions[Index].SetSpan(TGridSpan.TranslatedDefinite(StartLine, StartLine + Size),
    Direction = TGridTrackDirection.kForColumns);
end;

function TPlacement.NewPlacedItem(Index: LongInt): TPlacedItem;
begin
  Result := TPlacedItem.Create;
  { its two corners from the spans }
  Result.Start.MajorLine := SpanOf(Index, FMajor).StartLine;
  Result.Start.MinorLine := SpanOf(Index, FMinor).StartLine;
  Result.End_.MajorLine := SpanOf(Index, FMajor).EndLine;
  Result.End_.MinorLine := SpanOf(Index, FMinor).EndLine;
end;

procedure TPlacement.PlaceAtCursor(Index: LongInt; var Cursor: TCursor);
var
  Item: TPlacedItem;
begin
  Item := NewPlacedItem(Index);
  { the list stays sorted, as the cursor knows where it is }
  FPlaced.InsertBefore(Item, Cursor.Next);
  Cursor.ItemWasPlaced(Item);
end;

function TPlacement.IntrinsicEndLine(Direction: TGridTrackDirection): LongInt;
begin
  Result := FData.StartOffset[Direction] + FData.ExplicitGridTrackCount(Direction);
end;

procedure TPlacement.ClampMinorEndToSubgrid;
begin
  if not FData.LineResolver.HasStandaloneAxis(FMinor) then
    FMinorEnd := Min(FMinorEnd, IntrinsicEndLine(FMinor));
end;

procedure TPlacement.ClampToSubgrid(Direction: TGridTrackDirection);
var
  Size, Offset, I, StartLine, EndLine: LongInt;
  Span: TGridSpan;
begin
  Size := FData.LineResolver.SubgridSpanSize(Direction);
  { no subgrid in that direction }
  if Size = kNoIndex then
    Exit;
  Offset := FData.StartOffset[Direction];
  for I := 0 to High(FData.ItemPositions) do
  begin
    Span := SpanOf(I, Direction);
    if not Span.IsTranslatedDefinite then
      Continue;
    { what is outside comes to the edge, and has at least one track }
    StartLine := EnsureRange(Span.StartLine - Offset, 0, Size - 1);
    EndLine := EnsureRange(Span.EndLine - Offset, 1, Size);
    SetSpan(I, Direction, StartLine, EndLine - StartLine);
  end;
  FData.StartOffset[Direction] := 0;
end;

procedure TPlacement.PlaceDefiniteItems(const Styles: TArray<TComputedStyle>);
var
  I: LongInt;
  Direction: TGridTrackDirection;
  Span: TGridSpan;
  Items: TPlacedItems;
begin
  SetLength(FData.ItemPositions, Length(Styles));
  { where does each want to be? }
  for I := 0 to High(Styles) do
    for Direction := Low(Direction) to High(Direction) do
    begin
      Span := FData.LineResolver.ResolveGridPositionsFromStyle(Styles[I], Direction);
      { a line before the first one makes the grid begin earlier }
      if Span.IsUntranslatedDefinite then
        FData.StartOffset[Direction] := Max(FData.StartOffset[Direction], -Span.StartLine);
      FData.ItemPositions[I].SetSpan(Span, Direction = TGridTrackDirection.kForColumns);
    end;

  FMinorEnd := IntrinsicEndLine(FMinor);
  Items := nil;
  for I := 0 to High(FData.ItemPositions) do
  begin
    { all lines are counted from the new beginning }
    for Direction := Low(Direction) to High(Direction) do
    begin
      Span := SpanOf(I, Direction);
      if Span.IsIndefinite then
        Continue;
      Span.Translate(FData.StartOffset[Direction]);
      FData.ItemPositions[I].SetSpan(Span, Direction = TGridTrackDirection.kForColumns);
    end;
    { of one that is still to be placed, EndLine is how many it takes }
    FMinorEnd := Max(FMinorEnd, SpanOf(I, FMinor).EndLine);
    ClampMinorEndToSubgrid;
    { no row, or a row but no column, or both }
    if SpanOf(I, FMajor).IsIndefinite then
      Insert(I, FNotLocked, Length(FNotLocked))
    else if SpanOf(I, FMinor).IsIndefinite then
      Insert(I, FLocked, Length(FLocked))
    else
      Insert(NewPlacedItem(I), Items, Length(Items));
  end;
  { all have their place }
  if (FLocked = nil) and (FNotLocked = nil) then
    Exit;
  SortByStart(Items);
  for I := 0 to High(Items) do
    FPlaced.InsertBefore(Items[I], nil);
end;

procedure TPlacement.PlaceLockedItems;
var
  { where the last item of a row ended }
  Ends: THashMap<LongInt, LongInt>;
  I, Index, MajorLine, Size: LongInt;
  Cursor: TCursor;
begin
  for I := 0 to High(FLocked) do
  begin
    Index := FLocked[I];
    Size := Min(SpanOf(Index, FMinor).SpanSize, FMinorEnd);
    MajorLine := SpanOf(Index, FMajor).StartLine;
    Cursor := TCursor.Create(FPlaced.First);
    Cursor.MoveToMajorLine(MajorLine);
    { not dense: only after the last one of that row }
    if not FIsDense and Ends.Contains(MajorLine) then
      Cursor.MoveToMinorLine(Ends.At(MajorLine));
    Cursor.MoveToFit(SpanOf(Index, FMajor).SpanSize, Size, FMinorEnd, TMovement.kForceMajorLine);
    if not FIsDense then
      Ends.Set_(MajorLine, Cursor.MinorLine + Size);
    { the grid may become wider by it }
    FMinorEnd := Max(FMinorEnd, Cursor.MinorLine + Size);
    ClampMinorEndToSubgrid;
    SetSpan(Index, FMinor, Cursor.MinorLine, Size);
    PlaceAtCursor(Index, Cursor);
  end;
end;

procedure TPlacement.PlaceItem(Index: LongInt; var Cursor: TCursor);
var
  MajorSize, MinorSize: LongInt;
begin
  MajorSize := SpanOf(Index, FMajor).SpanSize;
  { both are to be found }
  if SpanOf(Index, FMinor).IsIndefinite then
  begin
    MinorSize := Min(SpanOf(Index, FMinor).SpanSize, FMinorEnd);
    Cursor.MoveToFit(MajorSize, MinorSize, FMinorEnd, TMovement.kAuto);
    SetSpan(Index, FMinor, Cursor.MinorLine, MinorSize);
  end
  else
  begin
    { the column is given, so only a row is looked for }
    Cursor.MoveToMinorLine(SpanOf(Index, FMinor).StartLine);
    Cursor.MoveToFit(MajorSize, SpanOf(Index, FMinor).SpanSize, FMinorEnd, TMovement.kForceMinorLine);
  end;
  SetSpan(Index, FMajor, Cursor.MajorLine, MajorSize);
  PlaceAtCursor(Index, Cursor);
end;

procedure TPlacement.Run(const Styles: TArray<TComputedStyle>);
var
  Cursor: TCursor;
  I: LongInt;
begin
  PlaceDefiniteItems(Styles);
  if (FLocked <> nil) or (FNotLocked <> nil) then
  begin
    PlaceLockedItems;
    ClampToSubgrid(TGridTrackDirection.kForColumns);
    ClampToSubgrid(TGridTrackDirection.kForRows);
    { the cursor stays where it is, so that items come in their order }
    Cursor := TCursor.Create(FPlaced.First);
    for I := 0 to High(FNotLocked) do
    begin
      PlaceItem(FNotLocked[I], Cursor);
      { dense: begins at the top each time }
      if FIsDense then
        Cursor := TCursor.Create(FPlaced.First);
    end;
  end;
  ClampToSubgrid(TGridTrackDirection.kForColumns);
  ClampToSubgrid(TGridTrackDirection.kForRows);
end;

function PlaceGridItems(LineResolver: TGridLineResolver; const ItemStyles: TArray<TComputedStyle>):
  TGridPlacementData;
var
  Placement: TPlacement;
begin
  Placement := TPlacement.Create(LineResolver);
  try
    Placement.Run(ItemStyles);
    Result := Placement.FData;
  finally
    Placement.Free;
  end;
end;

procedure ResolveOutOfFlowGridLines(LineResolver: TGridLineResolver; ItemStyle: TComputedStyle;
  Direction: TGridTrackDirection; StartOffset, EndLineOfGrid: LongInt; out StartLine, EndLine: LongInt);
var
  Span: TGridSpan;
begin
  StartLine := kNoIndex;
  EndLine := kNoIndex;
  Span := LineResolver.ResolveGridPositionsFromStyle(ItemStyle, Direction);
  if Span.IsIndefinite then
    Exit;
  { a line outside of the grid counts as auto }
  if (Span.StartLine + StartOffset >= 0) and (Span.StartLine + StartOffset <= EndLineOfGrid) and
    not GridTrackStart(ItemStyle, Direction).IsAuto then
    StartLine := Span.StartLine + StartOffset;
  if (Span.EndLine + StartOffset >= 0) and (Span.EndLine + StartOffset <= EndLineOfGrid) and
    not GridTrackEnd(ItemStyle, Direction).IsAuto then
    EndLine := Span.EndLine + StartOffset;
end;

initialization
  { nobody else knows this class }
  AddLayoutClasses([TPlacedItem]);
end.
