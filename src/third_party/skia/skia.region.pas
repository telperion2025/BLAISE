{ skia.region - the outline of several rectangles together. After src/core/SkRegion.cpp and SkRegion_path.cpp of the
  Skia that is in Chromium 150. Copyright 2006 and 2011 The Android Open Source Project. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see licences/skia.txt.
  What is different here: there is no class for regions. A region is a list of rectangles in the order of Skia's own:
  bands from top to bottom, in each from left to right, with nothing in common and as few as there can be. }
unit skia.region;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, skia.path, skia.rect;

{ goes round what lies in any of the rectangles, holes the other way round. Empty ones do not count }
function SkBoundaryPath(const Rects: array of TRect): TSkPath;

{ what a region has outside of R, and what it has within }
function SkRegionWithout(const Region: TSkIRects; const R: TSkIRect): TSkIRects;
function SkRegionWithin(const Region: TSkIRects; const R: TSkIRect): TSkIRects;

implementation

type
  TInterval = record
    Left, Right: LongInt;
  end;
  TIntervals = TArray<TInterval>;

  { everything between two heights }
  TBand = record
    Top, Bottom: LongInt;
    Parts: TIntervals;
  end;

  { one side of a rectangle, going up or down }
  TEdge = record
    X, Y0, Y1: LongInt;
    { whether it was joined with others }
    HasY0Link, HasY1Link, IsTaken: Boolean;
    { the side that comes after it on the way round }
    Next: LongInt;
    function Top: LongInt;
    function ComesBefore(const E: TEdge): Boolean;
  end;

{ it can go both ways }
function TEdge.Top: LongInt;
begin
  if Y0 < Y1 then
    Result := Y0
  else
    Result := Y1;
end;

{ from left to right, and then from top to bottom }
function TEdge.ComesBefore(const E: TEdge): Boolean;
begin
  if X = E.X then
    Result := Top < E.Top
  else
    Result := X < E.X;
end;

{ --- the rectangles, cut into bands }

{ all heights at which a rectangle begins or ends, in order }
function HeightsOf(const Rects: array of TRect): TArray<LongInt>;

  procedure Add(Y: LongInt);
  var
    I: LongInt;
  begin
    { to its place in the order }
    I := Length(Result);
    while (I > 0) and (Result[I - 1] > Y) do
      Dec(I);
    { each height only once }
    if (I = 0) or (Result[I - 1] <> Y) then
      Insert(Y, Result, I);
  end;

var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to High(Rects) do
    { empty ones have no part in it }
    if not Rects[I].IsEmpty then
    begin
      Add(Rects[I].Y);
      Add(Rects[I].Bottom);
    end;
end;

{ what the rectangles cover there. Parts that touch are one }
function IntervalsAt(const Rects: array of TRect; Top, Bottom: LongInt): TIntervals;
var
  I, J, First: LongInt;
  Part: TInterval;
begin
  Result := nil;
  for I := 0 to High(Rects) do
  begin
    { not at this height }
    if Rects[I].IsEmpty or (Rects[I].Y > Top) or (Rects[I].Bottom < Bottom) then
      Continue;
    Part.Left := Rects[I].X;
    Part.Right := Rects[I].Right;
    { all that end before this one }
    First := 0;
    while (First < Length(Result)) and (Result[First].Right < Part.Left) do
      Inc(First);
    { it grows over all that it touches }
    J := First;
    while (J < Length(Result)) and (Result[J].Left <= Part.Right) do
    begin
      { it begins further left }
      if Result[J].Left < Part.Left then
        Part.Left := Result[J].Left;
      { it ends further right }
      if Result[J].Right > Part.Right then
        Part.Right := Result[J].Right;
      Inc(J);
    end;
    { one takes the place of all of them }
    Delete(Result, First, J - First);
    Insert(Part, Result, First);
  end;
end;

{ True if both have the same pieces }
function AreEqual(const A, B: TIntervals): Boolean;
var
  I: LongInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 0 to High(A) do
    if (A[I].Left <> B[I].Left) or (A[I].Right <> B[I].Right) then
      Exit(False);
  Result := True;
end;

{ cut at each height, so that a band is the same from top to bottom }
function BandsOf(const Rects: array of TRect): TArray<TBand>;
var
  Heights: TArray<LongInt>;
  I: LongInt;
  Band: TBand;
begin
  Result := nil;
  Heights := HeightsOf(Rects);
  for I := 1 to High(Heights) do
  begin
    Band.Top := Heights[I - 1];
    Band.Bottom := Heights[I];
    { what is there between the two heights }
    Band.Parts := IntervalsAt(Rects, Band.Top, Band.Bottom);
    { nothing at all }
    if Band.Parts = nil then
      Continue;
    { the same as in the band above, so it only gets higher }
    if (Result <> nil) and (Result[High(Result)].Bottom = Band.Top)
      and AreEqual(Result[High(Result)].Parts, Band.Parts) then
      Result[High(Result)].Bottom := Band.Bottom
    else
      Insert(Band, Result, Length(Result));
  end;
end;

{ empty ones are left out }
procedure Add(var Rects: TArray<TRect>; Left, Top, Right, Bottom: LongInt);
begin
  if (Left < Right) and (Top < Bottom) then
    Insert(TRect.Create(Left, Top, Right - Left, Bottom - Top), Rects, Length(Rects));
end;

{ no two of the result overlap }
function RegionOf(const Rects: array of TRect): TSkIRects;
var
  Band: TBand;
  Part: TInterval;
begin
  Result := nil;
  for Band in BandsOf(Rects) do
    for Part in Band.Parts do
      Insert(TSkIRect.MakeLTRB(Part.Left, Band.Top, Part.Right, Band.Bottom), Result, Length(Result));
end;

{ all of Region that is not in R }
function SkRegionWithout(const Region: TSkIRects; const R: TSkIRect): TSkIRects;
var
  Pieces: TArray<TRect>;
  Rect, Both: TSkIRect;
begin
  Pieces := nil;
  for Rect in Region do
  begin
    { what this one shares with R }
    Both := Rect;
    { nothing is taken from this one }
    if not Both.Intersect(R) then
    begin
      Add(Pieces, Rect.Left, Rect.Top, Rect.Right, Rect.Bottom);
      Continue;
    end;
    { what is left above, to the left, to the right and below }
    Add(Pieces, Rect.Left, Rect.Top, Rect.Right, Both.Top);
    Add(Pieces, Rect.Left, Both.Top, Both.Left, Both.Bottom);
    Add(Pieces, Both.Right, Both.Top, Rect.Right, Both.Bottom);
    Add(Pieces, Rect.Left, Both.Bottom, Rect.Right, Rect.Bottom);
  end;
  Result := RegionOf(Pieces);
end;

{ all of Region that is in R }
function SkRegionWithin(const Region: TSkIRects; const R: TSkIRect): TSkIRects;
var
  Pieces: TArray<TRect>;
  Rect, Both: TSkIRect;
begin
  Pieces := nil;
  for Rect in Region do
  begin
    Both := Rect;
    if Both.Intersect(R) then
      Add(Pieces, Both.Left, Both.Top, Both.Right, Both.Bottom);
  end;
  { put in order again }
  Result := RegionOf(Pieces);
end;

{ --- and their upright sides, put together }

function EdgesOf(const Bands: TArray<TBand>): TArray<TEdge>;

  { a left side goes up, a right one down }
  procedure Add(X, Y0, Y1: LongInt);
  var
    I: LongInt;
    Edge: TEdge;
  begin
    Edge := Default(TEdge);
    Edge.X := X;
    Edge.Y0 := Y0;
    Edge.Y1 := Y1;
    { to its place in the order }
    I := Length(Result);
    while (I > 0) and Edge.ComesBefore(Result[I - 1]) do
      Dec(I);
    Insert(Edge, Result, I);
  end;

var
  I, J: LongInt;
begin
  Result := nil;
  for I := 0 to High(Bands) do
    for J := 0 to High(Bands[I].Parts) do
    begin
      { up on the left, and down on the right }
      Add(Bands[I].Parts[J].Left, Bands[I].Bottom, Bands[I].Top);
      { so the inside is always on the same side }
      Add(Bands[I].Parts[J].Right, Bands[I].Top, Bands[I].Bottom);
    end;
end;

{ finds the sides at the same height to the right of this one that come before and after it }
procedure FindLinks(var Edges: TArray<TEdge>; Index: LongInt);
var
  I: LongInt;
begin
  { the side that ends where this one starts }
  if not Edges[Index].HasY0Link then
    for I := Index + 1 to High(Edges) do
      if not Edges[I].HasY1Link and (Edges[I].Y1 = Edges[Index].Y0) then
      begin
        Edges[I].Next := Index;
        Edges[I].HasY1Link := True;
        Break;
      end;
  { the side that starts where this one ends }
  if not Edges[Index].HasY1Link then
    for I := Index + 1 to High(Edges) do
      if not Edges[I].HasY0Link and (Edges[I].Y0 = Edges[Index].Y1) then
      begin
        Edges[Index].Next := I;
        { no other one may use it }
        Edges[I].HasY0Link := True;
        Break;
      end;
  Edges[Index].HasY0Link := True;
  Edges[Index].HasY1Link := True;
end;

{ from side to side until it is back }
procedure AddContour(var Edges: TArray<TEdge>; First: LongInt; var Path: TSkPathBuilder);
var
  Last, This: LongInt;
begin
  Last := First;
  This := Edges[First].Next;
  { begins here }
  Path.MoveTo(Edges[Last].X, Edges[Last].Y0);
  { it is not taken a second time }
  Edges[Last].IsTaken := True;
  repeat
    { across to the next side, unless it goes straight on }
    if (Edges[Last].X <> Edges[This].X) or (Edges[Last].Y1 <> Edges[This].Y0) then
    begin
      { to the end of this side }
      Path.LineTo(Edges[Last].X, Edges[Last].Y1);
      { and to the start of the next one }
      Path.LineTo(Edges[This].X, Edges[This].Y0);
    end;
    Last := This;
    This := Edges[This].Next;
    Edges[Last].IsTaken := True;
  until This = First;
  { the last side }
  Path.LineTo(Edges[Last].X, Edges[Last].Y1);
  Path.Close;
end;

{ the line round all of them together }
{ The outline of a list has the rectangle of the list and those of all that is in it, often thousands. What lies within
  the largest one changes nothing, and is left out before the work begins that grows with the square of their number. }
function WithoutCovered(const Rects: array of TRect): TArray<TRect>;
var
  I, Largest, Count: LongInt;
  Area, Most: Int64;
begin
  Largest := -1;
  Most := 0;
  for I := 0 to High(Rects) do
    if not Rects[I].IsEmpty then
    begin
      Area := Int64(Rects[I].Width) * Rects[I].Height;
      if Area > Most then
      begin
        Most := Area;
        Largest := I;
      end;
    end;
  Result := nil;
  if Largest < 0 then
    Exit;
  SetLength(Result, Length(Rects));
  Count := 0;
  for I := 0 to High(Rects) do
    if (I = Largest) or (Rects[I].X < Rects[Largest].X) or (Rects[I].Y < Rects[Largest].Y) or
      (Rects[I].Right > Rects[Largest].Right) or (Rects[I].Bottom > Rects[Largest].Bottom) then
    begin
      Result[Count] := Rects[I];
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

function SkBoundaryPath(const Rects: array of TRect): TSkPath;
var
  Bands: TArray<TBand>;
  Edges: TArray<TEdge>;
  Path: TSkPathBuilder;
  I: LongInt;
begin
  Bands := BandsOf(WithoutCovered(Rects));
  { there is nothing to go round }
  if Bands = nil then
    Exit(TSkPath.Empty);
  { a single rectangle }
  if (Length(Bands) = 1) and (Length(Bands[0].Parts) = 1) then
    Exit(TSkPath.MakeRect(TSkRect.MakeLTRB(Bands[0].Parts[0].Left, Bands[0].Top, Bands[0].Parts[0].Right,
      Bands[0].Bottom)));
  Edges := EdgesOf(Bands);
  for I := 0 to High(Edges) do
    FindLinks(Edges, I);
  { each side belongs to one contour only }
  for I := 0 to High(Edges) do
    if not Edges[I].IsTaken then
      AddContour(Edges, I, Path);
  Result := Path.Detach;
end;

end.
