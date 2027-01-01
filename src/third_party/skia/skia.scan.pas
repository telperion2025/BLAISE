{ skia.scan - fills a path: finds which pixels lie between its sides, row by row, and hands
  them to a blitter. FillPath takes whole pixels, AntiFillPath works out how much of each
  pixel is covered, by the area between the sides and not by samples. After
  src/core/SkScan_Path.cpp, SkScan_AAAPath.cpp, SkScan_AntiPath.cpp and SkScanPriv.h of the
  Skia that is in Chromium 150. Copyright 2006 The Android Open Source Project; 2016 Google
  Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - the clip is always one rectangle. What a clip of another form needs is in
    skia.raster_clip.
  SK_LEGACY_ALPHA_RUNS is Skia's own switch: the way of a slightly older Skia, the one
  in the build of Chromium that tests/page_picture is compared with. }
unit skia.scan;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.path, skia.blitter;

procedure SkFillPath(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TSkBlitter);
{ ForceRuns: Blitter gets every row once, from left to right and from top to bottom }
procedure SkAntiFillPath(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TSkBlitter;
  ForceRuns: Boolean = False);
procedure SkFillTriangle(P: PSkPoint; const Clip: TSkIRect; Blitter: TSkBlitter);

implementation

uses skia.edge;

{ ---- the list of sides ------------------------------------------------------------- }

procedure RemoveEdge(Edge: PSkEdge); overload; inline;
begin
  { its neighbours know each other now }
  Edge^.Prev^.Next := Edge^.Next;
  Edge^.Next^.Prev := Edge^.Prev;
end;

{ the same for the sides with fractions }
procedure RemoveEdge(Edge: PSkAnalyticEdge); overload; inline;
begin
  Edge^.Prev^.Next := Edge^.Next;
  Edge^.Next^.Prev := Edge^.Prev;
end;

{ put in between After and the one that follows it }
procedure InsertEdgeAfter(Edge, After: PSkEdge); overload; inline;
begin
  Edge^.Prev := After;
  Edge^.Next := After^.Next;
  After^.Next^.Prev := Edge;
  After^.Next := Edge;
end;

procedure InsertEdgeAfter(Edge, After: PSkAnalyticEdge); overload; inline;
begin
  Edge^.Prev := After;
  Edge^.Next := After^.Next;
  After^.Next^.Prev := Edge;
  After^.Next := Edge;
end;

{ from Prev backwards, the first side that is not to the right of X }
function BackwardStart(Prev: PSkEdge; X: TSkFixed): PSkEdge; overload; inline;
begin
  while (Prev^.Prev <> nil) and (Prev^.X > X) do
    Prev := Prev^.Prev;
  Result := Prev;
end;

function BackwardStart(Prev: PSkAnalyticEdge; X: TSkFixed): PSkAnalyticEdge; overload; inline;
begin
  while (Prev^.Prev <> nil) and (Prev^.X > X) do
    Prev := Prev^.Prev;
  Result := Prev;
end;

{ a side that has crossed others goes back to its place }
procedure MoveBackward(Edge: PSkEdge); overload;
var
  Prev: PSkEdge;
begin
  Prev := BackwardStart(Edge^.Prev, Edge^.X);
  { it is still in the right place }
  if Prev^.Next <> Edge then
  begin
    { out of the list, and in again further left }
    RemoveEdge(Edge);
    InsertEdgeAfter(Edge, Prev);
  end;
end;

procedure MoveBackward(Edge: PSkAnalyticEdge); overload;
var
  Prev: PSkAnalyticEdge;
begin
  Prev := BackwardStart(Edge^.Prev, Edge^.X);
  if Prev^.Next <> Edge then
  begin
    RemoveEdge(Edge);
    InsertEdgeAfter(Edge, Prev);
  end;
end;

{ ---- whole pixels ------------------------------------------------------------------ }

type
  { fills what is not filled }
  TInverseBlitter = class(TSkBlitter)
  private
    { all that is drawn is told to this one }
    FBlitter: TSkBlitter;
    { what was not filled since here is filled later }
    FFirstX, FLastX, FPrevX: LongInt;
  public
    { a new row }
    constructor Create(Blitter: TSkBlitter; const Clip: TSkIRect);
    procedure StartRow;
    { from the last piece to the right edge }
    procedure EndRow(Y: LongInt);
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
  end;

constructor TInverseBlitter.Create(Blitter: TSkBlitter; const Clip: TSkIRect);
begin
  inherited Create;
  FBlitter := Blitter;
  { it fills up to here if nothing comes }
  FFirstX := Clip.Left;
  FLastX := Clip.Right;
end;

procedure TInverseBlitter.StartRow;
begin
  FPrevX := FFirstX;
end;

procedure TInverseBlitter.EndRow(Y: LongInt);
begin
  { there is something left at the end }
  if FLastX > FPrevX then
    FBlitter.BlitH(FPrevX, Y, FLastX - FPrevX);
end;

procedure TInverseBlitter.BlitH(X, Y, Width: LongInt);
begin
  { all before this piece }
  if X > FPrevX then
    FBlitter.BlitH(FPrevX, Y, X - FPrevX);
  { and it goes on behind it }
  FPrevX := X + Width;
end;

procedure TInverseBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
begin
  Assert(False, 'only whole pixels come here');
end;

{ sides that begin in this row }
procedure InsertNewEdges(NewEdge: PSkEdge; Y: LongInt); overload;
var
  Prev, Start, Next, After: PSkEdge;
begin
  { none begins in this row }
  if NewEdge^.FirstY <> Y then
    Exit;
  Prev := NewEdge^.Prev;
  { already in the right order }
  if Prev^.X <= NewEdge^.X then
    Exit;
  Start := BackwardStart(Prev, NewEdge^.X);
  repeat
    Next := NewEdge^.Next;
    { looks for its place, going right from Start }
    while Start^.Next <> NewEdge do
    begin
      After := Start^.Next;
      if After^.X >= NewEdge^.X then
      begin
        RemoveEdge(NewEdge);
        InsertEdgeAfter(NewEdge, Start);
        Break;
      end;
      Start := After;
    end;
    { the next one can't be further left }
    Start := NewEdge;
    NewEdge := Next;
  until NewEdge^.FirstY <> Y;
end;

{ row by row from the top, for any shape }
procedure WalkEdges(PrevHead: PSkEdge; FillType: TSkPathFillType; Blitter: TSkBlitter;
  Inverse: TInverseBlitter; StartY, StopY, RightClip: LongInt);
var
  Y, WindingMask, W, Left, X, Width: LongInt;
  Edge, Next: PSkEdge;
  PrevX, NewX: TSkFixed;
  GoesOn: Boolean;
begin
  Y := StartY;
  Left := 0;
  { whether every second side ends the inside, or all of them are counted }
  if SkIsEvenOdd(FillType) then
    WindingMask := 1
  else
    WindingMask := -1;
  repeat
    { how often the line has gone round so far }
    W := 0;
    Edge := PrevHead^.Next;
    PrevX := PrevHead^.X;
    if Inverse <> nil then
      Inverse.StartRow;
    { all sides that cross this row }
    while Edge^.FirstY <= Y do
    begin
      { rounded, so a pixel counts when its middle is inside }
      X := SkFixedRoundToInt(Edge^.X);
      if W and WindingMask = 0 then
        Left := X;
      Inc(W, Edge^.Winding);
      if W and WindingMask = 0 then
      begin
        Width := X - Left;
        if Width > 0 then
          Blitter.BlitH(Left, Y, Width);
      end;
      Next := Edge^.Next;
      { the side ends in this row, but a curve may go on with its next piece }
      if Edge^.LastY = Y then
      begin
        GoesOn := Edge^.HasNextSegment and Edge^.NextSegment;
        if not GoesOn then
          RemoveEdge(Edge);
      end
      else
      begin
        Edge^.X := LongInt(Edge^.X + Edge^.DxDy);
        GoesOn := True;
      end;
      if GoesOn then
      begin
        { it may have crossed others }
        NewX := Edge^.X;
        { it went past the one before, so the order changes }
        if NewX < PrevX then
          MoveBackward(Edge)
        else
          PrevX := NewX;
      end;
      Edge := Next;
    end;
    { inside up to the clip }
    if W and WindingMask <> 0 then
    begin
      Width := RightClip - Left;
      if Width > 0 then
        Blitter.BlitH(Left, Y, Width);
    end;
    if Inverse <> nil then
      Inverse.EndRow(Y);
    { one row down }
    Inc(Y);
    if Y >= StopY then
      Break;
    { there may be new ones in this row }
    InsertNewEdges(Edge, Y);
  until False;
end;

{ False when the side ends here }
function UpdateEdge(Edge: PSkEdge; LastY: LongInt): Boolean;
begin
  if LastY <> Edge^.LastY then
    Exit(True);
  Result := Edge^.HasNextSegment and Edge^.NextSegment;
end;

{ there is always one side at the left and one at the right }
procedure WalkSimpleEdges(PrevHead: PSkEdge; Blitter: TSkBlitter; StartY, StopY: LongInt);
var
  LeftE, RightE, Edge: PSkEdge;
  Top, Bottom, Count, L, R, T: LongInt;
  Left, DLeft, Right, DRight: TSkFixed;
begin
  { the two that begin first }
  LeftE := PrevHead^.Next;
  { they are sorted }
  RightE := LeftE^.Next;
  Edge := RightE^.Next;
  { where both of them are }
  Top := SkMax(LeftE^.FirstY, RightE^.FirstY);
  if Top < StartY then
    Exit;
  { a piece in which both sides stay the same }
  while Top < StopY do
  begin
    { until one of the two sides ends }
    Bottom := SkMin(SkMin(LeftE^.LastY, RightE^.LastY), StopY - 1);
    if Top > Bottom then
      Exit;
    Left := LeftE^.X;
    DLeft := LeftE^.DxDy;
    Right := RightE^.X;
    DRight := RightE^.DxDy;
    Count := Bottom - Top + 1;
    { both go straight down, so it is a rectangle }
    if (DLeft = 0) and (DRight = 0) then
    begin
      { to whole pixels }
      L := SkFixedRoundToInt(Left);
      R := SkFixedRoundToInt(Right);
      if L > R then
      begin
        { left and right have changed places }
        T := L; L := R; R := T;
      end;
      { nothing if both round to the same pixel }
      if L < R then
        Blitter.BlitRect(L, Top, R - L, Count);
      { on below it }
      Top := Bottom + 1;
    end
    else
      repeat
        L := SkFixedRoundToInt(Left);
        R := SkFixedRoundToInt(Right);
        { the sides have crossed }
        if L > R then
        begin
          T := L; L := R; R := T;
        end;
        { the pixels of this row }
        if L < R then
          Blitter.BlitH(L, Top, R - L);
        Left := LongInt(Left + DLeft);
        Right := LongInt(Right + DRight);
        { on to the next row }
        Inc(Top);
        Dec(Count);
      until Count = 0;
    LeftE^.X := Left;
    RightE^.X := Right;
    { the next side takes the place of one that has ended }
    if not UpdateEdge(LeftE, Bottom) then
    begin
      if Edge^.FirstY >= StopY then
        Exit;
      { the next one in the order begins here }
      LeftE := Edge;
      Edge := Edge^.Next;
      { there is a gap, so this shape is no simple one }
      if LeftE^.FirstY <> Top then
        Exit;
    end;
    { the same at the right }
    if not UpdateEdge(RightE, Bottom) then
    begin
      if Edge^.FirstY >= StopY then
        Exit;
      RightE := Edge;
      Edge := Edge^.Next;
      if RightE^.FirstY <> Top then
        Exit;
    end;
  end;
end;

{ for sorting: from the top down, and then from left to right }
function EdgeLess(A, B: Pointer): Boolean;
var
  EdgeA: PSkEdge absolute A;
  EdgeB: PSkEdge absolute B;
begin
  { from top to bottom, and then from left to right }
  if EdgeA^.FirstY <> EdgeB^.FirstY then
    Result := EdgeA^.FirstY < EdgeB^.FirstY
  else
    Result := EdgeA^.X < EdgeB^.X;
end;

{ in order, with Head before them and Tail after them }
procedure SortEdges(List: PPointer; Count: LongInt; var Head, Tail: TSkEdge);
var
  I: LongInt;
begin
  SkQSort(List, Count, EdgeLess);
  for I := 1 to Count - 1 do
  begin
    PSkEdge(List[I - 1])^.Next := List[I];
    PSkEdge(List[I])^.Prev := List[I - 1];
  end;
  { stand for the ends of the list, so that nothing has to be asked for there }
  Head := Default(TSkEdge);
  { further up and further left than all others }
  Head.Next := List[0];
  Head.FirstY := kSkMinS32;
  Head.X := kSkMinS32;
  PSkEdge(List[0])^.Prev := @Head;
  Tail := Default(TSkEdge);
  Tail.Prev := List[Count - 1];
  { further down than all others }
  Tail.FirstY := kSkMaxS32;
  PSkEdge(List[Count - 1])^.Next := @Tail;
end;

{ whole rows, as wide as the clip }
procedure BlitClippedRows(const Clip: TSkIRect; StartY, StopY: LongInt; Blitter: TSkBlitter);
var
  R: TSkIRect;
begin
  R := Clip;
  R.Top := SkMax(R.Top, StartY);
  R.Bottom := SkMin(R.Bottom, StopY);
  if not R.IsEmpty then
    Blitter.BlitRect(R.Left, R.Top, R.Width, R.Height);
end;

{ all sides, sorted, and then row by row }
procedure DoFillPath(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TSkBlitter;
  StartY, StopY: LongInt; ContainedInClip: Boolean);
var
  Builder: TSkEdgeBuilder;
  Head, Tail: TSkEdge;
  Inverse: TInverseBlitter;
begin
  { nothing has to be cut }
  if ContainedInClip then
    Builder.BuildEdges(Raw, nil)
  else
    Builder.BuildEdges(Raw, @Clip);
  if Builder.Count = 0 then
  begin
    { turned inside out, nothing is everything }
    if Raw.IsInverse then
      BlitClippedRows(Clip, StartY, StopY, Blitter);
    Exit;
  end;
  SortEdges(@Builder.List[0], Builder.Count, Head, Tail);
  if not ContainedInClip then
  begin
    { only rows that can be seen }
    StartY := SkMax(StartY, Clip.Top);
    StopY := SkMin(StopY, Clip.Bottom);
  end;
  if Raw.IsInverse then
  begin
    Inverse := TInverseBlitter.Create(Blitter, Clip);
    { it fills what is between the pieces }
    WalkEdges(@Head, Raw.FillType, Inverse, Inverse, StartY, StopY, Clip.Right);
    Inverse.Free;
  end
  { something convex has only two sides in each row }
  else if Raw.IsConvex and (Builder.Count >= 2) then
    WalkSimpleEdges(@Head, Blitter, StartY, StopY)
  else
    WalkEdges(@Head, Raw.FillType, Blitter, nil, StartY, StopY, Clip.Right);
end;

{ for shapes turned inside out: all that is above and below them }
procedure BlitAbove(Blitter: TSkBlitter; const R, Clip: TSkIRect);
var
  T: TSkIRect;
begin
  { as wide as the clip, up to the shape }
  T := TSkIRect.MakeLTRB(Clip.Left, Clip.Top, Clip.Right, R.Top);
  if not T.IsEmpty then
    Blitter.BlitRect(T.Left, T.Top, T.Width, T.Height);
end;

procedure BlitBelow(Blitter: TSkBlitter; const R, Clip: TSkIRect);
var
  T: TSkIRect;
begin
  { as wide as the clip, from the shape on }
  T := TSkIRect.MakeLTRB(Clip.Left, R.Bottom, Clip.Right, Clip.Bottom);
  if not T.IsEmpty then
    Blitter.BlitRect(T.Left, T.Top, T.Width, T.Height);
end;

{ a rectangle in one call }
procedure BlitAll(Blitter: TSkBlitter; const R: TSkIRect);
begin
  Blitter.BlitRect(R.Left, R.Top, R.Width, R.Height);
end;

type
  { what a shape within Bounds needs so that nothing is drawn outside of Clip }
  TClipper = record
  private
    FOwned: TSkRectClipBlitter;
  public
    { nil when nothing is to be drawn }
    Blitter: TSkBlitter;
    { whether nothing has to be cut off }
    Contained: Boolean;
    { decides how much help the clip needs }
    procedure Init(ABlitter: TSkBlitter; const Clip, Bounds: TSkIRect;
      SkipRejectTest: Boolean = False; PreClipped: Boolean = False);
    { frees what Init has made }
    procedure Done;
  end;

procedure TClipper.Init(ABlitter: TSkBlitter; const Clip, Bounds: TSkIRect; SkipRejectTest,
  PreClipped: Boolean);
begin
  { nil: nothing can be seen }
  FOwned := nil;
  Blitter := nil;
  Contained := False;
  { far away from the clip }
  if not SkipRejectTest and not TSkIRect.Intersects(Clip, Bounds) then
    Exit;
  Blitter := ABlitter;
  if not PreClipped and Clip.Contains(Bounds) then
    { the shape can be drawn as it is }
    Contained := True
  else if PreClipped or (Clip.Left > Bounds.Left) or (Clip.Right < Bounds.Right) then
  begin
    { only cut at the sides, as rows are cut elsewhere }
    FOwned := TSkRectClipBlitter.Create(ABlitter, Clip);
    Blitter := FOwned;
  end;
end;

procedure TClipper.Done;
begin
  FOwned.Free;
end;

const
  { a little more than half a pixel, so that nothing a side can reach is left out }
  kRoundBias = 0.5 + 1.5 / 64;

{ whole pixels, and rather one too many }
function ConservativeRound(const R: TSkRect): TSkIRect;
begin
  Result.Left := DoubleSaturateToInt(SkCeil(Double(R.Left) - kRoundBias));
  Result.Top := DoubleSaturateToInt(SkCeil(Double(R.Top) - kRoundBias));
  Result.Right := DoubleSaturateToInt(SkFloor(Double(R.Right) + kRoundBias));
  Result.Bottom := DoubleSaturateToInt(SkFloor(Double(R.Bottom) + kRoundBias));
end;

{ any shape, without smooth edges }
procedure SkFillPath(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TSkBlitter);
const
  { more does not fit into 16 bits }
  kLimit = 32767 shr 1;
  kLarge = 1 shl 29;
var
  C, R: TSkIRect;
  Bounds, Large: TSkRect;
  PreClipped: Boolean;
  Clipper: TClipper;
begin
  C := Clip;
  { what is further away does not fit into the numbers used here }
  if C.IsEmpty or not C.Intersect(TSkIRect.MakeLTRB(-kLimit, -kLimit, kLimit, kLimit)) then
    Exit;
  Bounds := Raw.Bounds;
  Large := TSkRect.MakeLTRB(-kLarge, -kLarge, kLarge, kLarge);
  { too large to be cut by itself }
  PreClipped := not Large.Contains(Bounds);
  if PreClipped and not Bounds.Intersect(Large) then
    Bounds.SetEmpty;
  R := ConservativeRound(Bounds);
  if R.IsEmpty then
  begin
    { an empty shape turned inside out is all }
    if Raw.IsInverse then
      BlitAll(Blitter, C);
    Exit;
  end;
  Clipper.Init(Blitter, C, R, Raw.IsInverse, PreClipped);
  if Clipper.Blitter <> nil then
  begin
    if Raw.IsInverse then
      { the rows above it }
      BlitAbove(Clipper.Blitter, R, C);
    DoFillPath(Raw, C, Clipper.Blitter, R.Top, R.Bottom, Clipper.Contained);
    if Raw.IsInverse then
      { and those below it }
      BlitBelow(Clipper.Blitter, R, C);
  end;
  Clipper.Done;
end;

{ a triangle has only three sides, so it can go a short way }
procedure SkFillTriangle(P: PSkPoint; const Clip: TSkIRect; Blitter: TSkBlitter);
const
  kLimit = 32767 shr 1;
var
  Bounds: TSkRect;
  R: TSkIRect;
  Path: TSkPath;
  Clipper: TClipper;
  ClipRect: PSkIRect;
  Edges: array[0..2] of TSkEdge;
  List: array[0..2] of Pointer;
  Head, Tail: TSkEdge;
  I, Count, StartY, StopY: LongInt;
begin
  { no picture, or a broken number }
  if Clip.IsEmpty or not TSkRect.Bounds(P, 3, Bounds) then
    Exit;
  { too large for the simple way }
  if not TSkRect.MakeLTRB(-kLimit, -kLimit, kLimit, kLimit).Contains(Bounds) then
  begin
    { as any other shape }
    Path := TSkPath.MakePolygon(P, 3, True);
    SkFillPath(Path.Raw(True), Clip, Blitter);
    Exit;
  end;
  R := ConservativeRound(Bounds);
  { it is somewhere else }
  if R.IsEmpty or not TSkIRect.Intersects(R, Clip) then
    Exit;
  Clipper.Init(Blitter, Clip, R);
  if Clipper.Contained then
    ClipRect := nil
  else
    ClipRect := @Clip;
  Count := 0;
  { the three sides }
  for I := 0 to 2 do
    { a side that begins and ends in the same row is left out }
    if Edges[Count].SetLine(P[I], P[(I + 1) mod 3], ClipRect) then
    begin
      List[Count] := @Edges[Count];
      Inc(Count);
    end;
  { with one alone there is no area }
  if Count >= 2 then
  begin
    SortEdges(@List[0], Count, Head, Tail);
    StartY := R.Top;
    StopY := R.Bottom;
    if ClipRect <> nil then
    begin
      StartY := SkMax(StartY, Clip.Top);
      StopY := SkMin(StopY, Clip.Bottom);
    end;
    { made for shapes with just two sides in each row }
    WalkSimpleEdges(@Head, Clipper.Blitter, StartY, StopY);
  end;
  Clipper.Done;
end;

{ ---- how much of a pixel is covered: collecting it --------------------------------- }

procedure AddAlpha(var Alpha: Byte; Delta: Byte); inline;
begin
  Alpha := TSkAlphaRuns.CatchOverflow(Alpha + Delta);
end;

procedure SafelyAddAlpha(var Alpha: Byte; Delta: Byte); inline;
begin
  Alpha := SkMin(255, Alpha + Delta);
end;

type
  { a row can be reached several times; what comes is added to what is there }
  TAdditiveBlitter = class(TSkBlitter)
  public
    { for what needs no adding }
    function RealBlitter: TSkBlitter; virtual; abstract;
    procedure AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt); virtual; abstract;
    procedure AddOne(X, Y: LongInt; Alpha: Byte); virtual; abstract;
    procedure AddRun(X, Y, Width: LongInt; Alpha: Byte); virtual; abstract;
    { where the row begins, if there is a mask. X = 0 }
    function MaskRow(Y: LongInt): PByte; virtual;
    procedure FlushIfYChanged(Y, NextY: TSkFixed); virtual;
    { hands on all that is left }
    procedure Finish; virtual; abstract;
    { these two are never used for it }
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
  end;

{ only one of the two kinds has a mask }
function TAdditiveBlitter.MaskRow(Y: LongInt): PByte;
begin
  Result := nil;
end;

{ only the other kind has rows to finish }
procedure TAdditiveBlitter.FlushIfYChanged(Y, NextY: TSkFixed);
begin
end;

procedure TAdditiveBlitter.BlitH(X, Y, Width: LongInt);
begin
  Assert(False, 'is for the real blitter');
end;

{ the parts are added in another way }
procedure TAdditiveBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
begin
  Assert(False, 'is for the real blitter');
end;

type
  { a small shape: all of it is collected }
  TMaskAdditiveBlitter = class(TAdditiveBlitter)
  private const
    kMaxWidth = 32;
    kMaxStorage = 1024;
  private
    FReal: TSkBlitter;
    FMask: TSkMask;
    FClip: TSkIRect;
    { one byte before and one after, as sides can touch them }
    FStorage: array[0..kMaxStorage + 1] of Byte;
  public
    { for small shapes only }
    class function CanHandle(const R: TSkIRect): Boolean; static;
    constructor Create(Blitter: TSkBlitter; const Bounds, Clip: TSkIRect);
    function RealBlitter: TSkBlitter; override;
    procedure AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt); override;
    { all of these add to what is there }
    procedure AddOne(X, Y: LongInt; Alpha: Byte); override;
    procedure AddRun(X, Y, Width: LongInt; Alpha: Byte); override;
    { so that others can write into it }
    function MaskRow(Y: LongInt): PByte; override;
    procedure Finish; override;
    { and these replace it }
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); override;
  end;

class function TMaskAdditiveBlitter.CanHandle(const R: TSkIRect): Boolean;
begin
  { it has to fit into the memory of this object }
  Result := (R.Width <= kMaxWidth) and (Int64((R.Width + 3) and not 3) * R.Height <= kMaxStorage);
end;

constructor TMaskAdditiveBlitter.Create(Blitter: TSkBlitter; const Bounds, Clip: TSkIRect);
begin
  inherited Create;
  FReal := Blitter;
  { one byte is left free in front }
  FMask.Image := @FStorage[1];
  FMask.Bounds := Bounds;
  FMask.RowBytes := Bounds.Width;
  FMask.Format := kSkMaskA8;
  { what can be seen of it }
  FClip := Bounds;
  if not FClip.Intersect(Clip) then
    FClip.SetEmpty;
end;

function TMaskAdditiveBlitter.RealBlitter: TSkBlitter;
begin
  { all of it goes through the mask }
  Result := Self;
end;

procedure TMaskAdditiveBlitter.Finish;
begin
  { the mask is drawn in one go }
  FReal.BlitMask(FMask, FClip);
end;

function TMaskAdditiveBlitter.MaskRow(Y: LongInt): PByte;
begin
  { so that X can be used as it is }
  Result := FMask.Row(Y) - FMask.Bounds.Left;
end;

procedure TMaskAdditiveBlitter.AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt);
begin
  Assert(False, 'these are added to the mask itself');
end;

procedure TMaskAdditiveBlitter.AddOne(X, Y: LongInt; Alpha: Byte);
begin
  { more of this pixel }
  AddAlpha(MaskRow(Y)[X], Alpha);
end;

procedure TMaskAdditiveBlitter.AddRun(X, Y, Width: LongInt; Alpha: Byte);
var
  Row: PByte;
  I: LongInt;
begin
  { more of several pixels }
  Row := MaskRow(Y) + X;
  for I := 0 to Width - 1 do
    AddAlpha(Row[I], Alpha);
end;

procedure TMaskAdditiveBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Row: PByte;
  I: LongInt;
begin
  if Alpha = 0 then
    Exit;
  { one column of the mask }
  Row := MaskRow(Y) + X;
  for I := 1 to Height do
  begin
    Row^ := Alpha;
    { one row down }
    Inc(Row, FMask.RowBytes);
  end;
end;

procedure TMaskAdditiveBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  Row: PByte;
  I: LongInt;
begin
  { full pixels }
  Row := MaskRow(Y) + X;
  for I := 1 to Height do
  begin
    FillChar(Row^, Width, 255);
    Inc(Row, FMask.RowBytes);
  end;
end;

procedure TMaskAdditiveBlitter.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
begin
  { the two sides, and what is between them }
  BlitV(X, Y, Height, LeftAlpha);
  BlitV(X + 1 + Width, Y, Height, RightAlpha);
  BlitRect(X + 1, Y, Width, Height);
end;

type
  { a row at a time, as runs of pixels }
  TRunAdditiveBlitter = class(TAdditiveBlitter)
  private
    FReal: TSkBlitter;
    FY, FWidth, FLeft, FTop: LongInt;
    FRunStorage: array of SmallInt;
    FAlphaStorage: array of Byte;
    FRuns: TSkAlphaRuns;
    FOffsetX: LongInt;
    procedure Flush;
    procedure CheckY(Y: LongInt); inline;
    { each of the pixels its own run }
    procedure Split(X, Len: LongInt);
    { to the place in the row; False when nothing of it is there }
    function CutOff(var X, Len: LongInt): Boolean;
  public
    constructor Create(Blitter: TSkBlitter; const Bounds, Clip: TSkIRect; IsInverse: Boolean);
    function RealBlitter: TSkBlitter; override;
    procedure AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt); override;
    procedure AddOne(X, Y: LongInt; Alpha: Byte); override;
    procedure AddRun(X, Y, Width: LongInt; Alpha: Byte); override;
    procedure FlushIfYChanged(Y, NextY: TSkFixed); override;
    procedure Finish; override;
  end;

  { the same, for shapes whose parts may lie over each other }
  TSafeRunAdditiveBlitter = class(TRunAdditiveBlitter)
  public
    procedure AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt); override;
    procedure AddOne(X, Y: LongInt; Alpha: Byte); override;
    procedure AddRun(X, Y, Width: LongInt; Alpha: Byte); override;
  end;

constructor TRunAdditiveBlitter.Create(Blitter: TSkBlitter; const Bounds, Clip: TSkIRect;
  IsInverse: Boolean);
var
  R: TSkIRect;
begin
  inherited Create;
  FReal := Blitter;
  { no more than can be seen }
  R := Clip;
  { turned inside out it fills all of the clip }
  if not IsInverse and not R.Intersect(Bounds) then
    R.SetEmpty;
  FLeft := R.Left;
  FWidth := R.Width;
  FTop := R.Top;
  { no row has begun }
  FY := FTop - 1;
  { one more for the end }
  SetLength(FRunStorage, FWidth + 1);
  SetLength(FAlphaStorage, FWidth + 2);
  FRuns.Runs := @FRunStorage[0];
  FRuns.Alpha := @FAlphaStorage[0];
  FRuns.Reset(FWidth);
end;

function TRunAdditiveBlitter.RealBlitter: TSkBlitter;
begin
  { full rows can go there directly }
  Result := FReal;
end;

{ draws the row that was collected }
procedure TRunAdditiveBlitter.Flush;
var
  X: LongInt;
begin
  { there is no row yet }
  if FY < FTop then
    Exit;
  X := 0;
  while FRuns.Runs[X] <> 0 do
  begin
    { nearly all is all, and nearly nothing is nothing }
    if FRuns.Alpha[X] > 247 then
      FRuns.Alpha[X] := 255
    else if FRuns.Alpha[X] < 8 then
      FRuns.Alpha[X] := 0;
    { to the next run }
    Inc(X, FRuns.Runs[X]);
  end;
  if not FRuns.IsEmpty then
  begin
    { only if something is in it }
    FReal.BlitAntiH(FLeft, FY, FRuns.Alpha, FRuns.Runs);
    FRuns.Reset(FWidth);
    FOffsetX := 0;
  end;
  FY := FTop - 1;
end;

procedure TRunAdditiveBlitter.Finish;
begin
  Flush;
end;

{ parts of the same row are added up }
procedure TRunAdditiveBlitter.FlushIfYChanged(Y, NextY: TSkFixed);
begin
  if SkFixedFloorToInt(Y) <> SkFixedFloorToInt(NextY) then
    Flush;
end;

{ another row begins }
procedure TRunAdditiveBlitter.CheckY(Y: LongInt);
begin
  if Y <> FY then
  begin
    Flush;
    FY := Y;
  end;
end;

{ runs of one pixel each, so that each can have its own alpha }
procedure TRunAdditiveBlitter.Split(X, Len: LongInt);
var
  I, J, N: LongInt;
begin
  I := X;
  while I < X + Len do
  begin
    N := FRuns.Runs[I];
    for J := I + 1 to I + N - 1 do
    begin
      FRuns.Runs[J] := 1;
      { they all begin with the same one }
      FRuns.Alpha[J] := FRuns.Alpha[I];
    end;
    FRuns.Runs[I] := 1;
    Inc(I, N);
  end;
end;

{ what lies outside is left out, or False if nothing is left }
function TRunAdditiveBlitter.CutOff(var X, Len: LongInt): Boolean;
begin
  { it begins to the left of the row }
  if X < 0 then
  begin
    Inc(Len, X);
    X := 0;
  end;
  Len := SkMin(Len, FWidth - X);
  Result := Len > 0;
  { further to the left than the last one, so it is looked for from the start }
  if Result and (X < FOffsetX) then
    FOffsetX := 0;
end;

procedure TRunAdditiveBlitter.AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt);
var
  I: LongInt;
begin
  CheckY(Y);
  Dec(X, FLeft);
  { those to the left of the row are passed over }
  if X < 0 then
    Dec(Alphas, X);
  if not CutOff(X, Len) then
    Exit;
  { cut, so that runs begin and end where these do }
  FOffsetX := FRuns.Add(X, 0, Len, 0, 0, FOffsetX);
  { one run for each of them }
  Split(X, Len);
  for I := 0 to Len - 1 do
    AddAlpha(FRuns.Alpha[X + I], Alphas[I]);
end;

{ a single pixel }
procedure TRunAdditiveBlitter.AddOne(X, Y: LongInt; Alpha: Byte);
begin
  CheckY(Y);
  { as seen from the left edge }
  Dec(X, FLeft);
  if X < FOffsetX then
    { it lies before the last one, so the search begins anew }
    FOffsetX := 0;
  if (X >= 0) and (X < FWidth) then
    { added as the start of a run }
    FOffsetX := FRuns.Add(X, 0, 1, 0, Alpha, FOffsetX);
end;

{ many pixels with the same alpha }
procedure TRunAdditiveBlitter.AddRun(X, Y, Width: LongInt; Alpha: Byte);
begin
  CheckY(Y);
  Dec(X, FLeft);
  if CutOff(X, Width) then
    FOffsetX := FRuns.Add(X, 0, Width, 0, Alpha, FOffsetX);
end;

{ as above, but never more than 255 }
procedure TSafeRunAdditiveBlitter.AddAlphas(X, Y: LongInt; Alphas: PByte; Len: LongInt);
var
  I: LongInt;
begin
  CheckY(Y);
  Dec(X, FLeft);
  if X < 0 then
    Dec(Alphas, X);
  if not CutOff(X, Len) then
    Exit;
  FOffsetX := FRuns.Add(X, 0, Len, 0, 0, FOffsetX);
  Split(X, Len);
  for I := 0 to Len - 1 do
    { pixel by pixel }
    SafelyAddAlpha(FRuns.Alpha[X + I], Alphas[I]);
end;

procedure TSafeRunAdditiveBlitter.AddOne(X, Y: LongInt; Alpha: Byte);
begin
  CheckY(Y);
  Dec(X, FLeft);
  if X < FOffsetX then
    FOffsetX := 0;
  if (X >= 0) and (X < FWidth) then
  begin
    { the run is made first, and then the alpha is added }
    FOffsetX := FRuns.Add(X, 0, 1, 0, 0, FOffsetX);
    SafelyAddAlpha(FRuns.Alpha[X], Alpha);
  end;
end;

procedure TSafeRunAdditiveBlitter.AddRun(X, Y, Width: LongInt; Alpha: Byte);
var
  I: LongInt;
begin
  CheckY(Y);
  Dec(X, FLeft);
  if not CutOff(X, Width) then
    Exit;
  FOffsetX := FRuns.Add(X, 0, Width, 0, 0, FOffsetX);
  I := X;
  while I < X + Width do
  begin
    SafelyAddAlpha(FRuns.Alpha[I], Alpha);
    { to the next run }
    Inc(I, FRuns.Runs[I]);
  end;
end;

{ ---- how much of a pixel is covered: one row --------------------------------------- }

{ the area of a shape one row high with these two widths, no more than a pixel }
function TrapezoidToAlpha(L1, L2: TSkFixed): Byte; inline;
begin
  Result := Byte(LongInt(L1 + L2) div 2 shr 8);
end;

{ a triangle A wide that goes down B for one to the side }
function PartialTriangleToAlpha(A, B: TSkFixed): Byte; inline;
begin
  Result := Byte(LongInt(Asr32(A, 11) * Asr32(A, 11) * Asr32(B, 11)) shr 8);
end;

{ as much of Alpha as the height says }
function PartialAlpha(Alpha: Byte; PartialHeight: TSkFixed): Byte; inline;
begin
  Result := Byte(SkFixedRoundToInt(Alpha * PartialHeight));
end;

{ both between 0 and 255 }
function ScaleAlpha(Alpha, FullAlpha: Byte): Byte; inline;
begin
  Result := (Alpha * FullAlpha) shr 8;
end;

{ from 0 to 1 to a byte }
function FixedToAlpha(F: TSkFixed): Byte; inline;
begin
  Result := PartialAlpha(255, F);
end;

{ two numbers change places }
procedure SwapFixed(var A, B: TSkFixed); inline;
var
  T: TSkFixed;
begin
  T := A;
  A := B;
  B := T;
end;

{ where two pieces of a side cross, more or less }
function ApproximateIntersection(L1, R1, L2, R2: TSkFixed): TSkFixed;
begin
  if L1 > R1 then
    SwapFixed(L1, R1);
  if L2 > R2 then
    SwapFixed(L2, R2);
  { the middle of what they share }
  Result := LongInt(SkMax(L1, L2) + SkMin(R1, R2)) div 2;
end;

{ the part of each pixel that is above a line from (L, 0) to (R, 1). L is within the first one }
procedure ComputeAlphaAboveLine(Alphas: PByte; L, R, DY: TSkFixed; FullAlpha: Byte);
var
  N, I: LongInt;
  First, Last, FirstH, Alpha16: TSkFixed;
begin
  { how many pixels the line goes through }
  N := SkFixedCeilToInt(R);
  if N = 0 then
    Exit;
  { all within one pixel }
  if N = 1 then
  begin
    Alphas[0] := ScaleAlpha(Byte(LongInt((N shl 17) - L - R) shr 9), FullAlpha);
    Exit;
  end;
  { how much of the first and of the last pixel it crosses }
  First := kSkFixed1 - L;
  Last := R - (N - 1) shl 16;
  FirstH := SkFixedMul(First, DY);
  { a triangle in the first one }
  Alphas[0] := Byte(Asr32(SkFixedMul(First, FirstH), 9));
  { from there it grows by the same amount for each pixel }
  Alpha16 := SatAdd32(FirstH, Asr32(DY, 1));
  for I := 1 to N - 2 do
  begin
    Alphas[I] := Byte(Asr32(Alpha16, 8));
    Alpha16 := SatAdd32(Alpha16, DY);
  end;
  { all of the last one but a triangle }
  Alphas[N - 1] := Byte(FullAlpha - PartialTriangleToAlpha(Last, DY));
end;

procedure ComputeAlphaBelowLine(Alphas: PByte; L, R, DY: TSkFixed; FullAlpha: Byte);
var
  N, I: LongInt;
  First, Last, LastH, Alpha16: TSkFixed;
begin
  { how many pixels the line goes through }
  N := SkFixedCeilToInt(R);
  if N = 0 then
    Exit;
  if N = 1 then
  begin
    Alphas[0] := ScaleAlpha(TrapezoidToAlpha(L, R), FullAlpha);
    Exit;
  end;
  First := kSkFixed1 - L;
  Last := R - (N - 1) shl 16;
  LastH := SkFixedMul(Last, DY);
  { a triangle in the last one }
  Alphas[N - 1] := Byte(Asr32(SkFixedMul(Last, LastH), 9));
  { to the left it grows by the same amount for each pixel }
  Alpha16 := SatAdd32(LastH, Asr32(DY, 1));
  for I := N - 2 downto 1 do
  begin
    Alphas[I] := Byte(Asr32(Alpha16, 8));
    Alpha16 := SatAdd32(Alpha16, DY);
  end;
  { all of the first one but a triangle }
  Alphas[0] := Byte(FullAlpha - PartialTriangleToAlpha(First, DY));
end;

type
  { where a row goes }
  TRowTarget = record
    Blitter: TAdditiveBlitter;
    { nil unless there is a mask }
    MaskRow: PByte;
    FullAlpha: Byte;
    { whether every pixel has to be added }
    NoRealBlitter: Boolean;
    procedure One(X, Y: LongInt; Alpha: Byte);
    procedure Two(X, Y: LongInt; A1, A2: Byte);
    procedure Full(X, Y, Len: LongInt);
    procedure Row(Y: LongInt; UL, UR, LL, LR, LDY, RDY: TSkFixed);
    { what is between two sides: UL and UR where they are at the top of the row, LL and LR at
      its bottom; LDY and RDY how steep they are }
    procedure Trapezoid(Y: LongInt; UL, UR, LL, LR, LDY, RDY: TSkFixed);
  end;

procedure TRowTarget.One(X, Y: LongInt; Alpha: Byte);
begin
  if MaskRow <> nil then
  begin
    { nothing else reaches this pixel, so nothing has to be added }
    if (FullAlpha = 255) and not NoRealBlitter then
      MaskRow[X] := Alpha
    else
      SafelyAddAlpha(MaskRow[X], ScaleAlpha(Alpha, FullAlpha));
  end
  else if (FullAlpha = 255) and not NoRealBlitter then
    { at once, as nothing else will come to it }
    Blitter.RealBlitter.BlitV(X, Y, 1, Alpha)
  else
    { or it is added up first }
    Blitter.AddOne(X, Y, ScaleAlpha(Alpha, FullAlpha));
end;

{ two pixels side by side }
procedure TRowTarget.Two(X, Y: LongInt; A1, A2: Byte);
begin
  if MaskRow <> nil then
  begin
    { each by itself }
    SafelyAddAlpha(MaskRow[X], A1);
    SafelyAddAlpha(MaskRow[X + 1], A2);
  end
  else if (FullAlpha = 255) and not NoRealBlitter then
    Blitter.RealBlitter.BlitAntiH2(X, Y, A1, A2)
  else
  begin
    Blitter.AddOne(X, Y, A1);
    Blitter.AddOne(X + 1, Y, A2);
  end;
end;

{ pixels from side to side }
procedure TRowTarget.Full(X, Y, Len: LongInt);
var
  I: LongInt;
begin
  if MaskRow <> nil then
  begin
    for I := 0 to Len - 1 do
      { a row with only a part of its height adds a part }
      SafelyAddAlpha(MaskRow[X + I], FullAlpha);
  end
  else if (FullAlpha = 255) and not NoRealBlitter then
    Blitter.RealBlitter.BlitH(X, Y, Len)
  else
    Blitter.AddRun(X, Y, Len, FullAlpha);
end;

{ a difference, but never below 0 }
function LessNotBelowZero(A, B: Byte): Byte; inline;
begin
  if A > B then
    Result := A - B
  else
    Result := 0;
end;

{ the pixels that a slanted side goes through }
procedure TRowTarget.Row(Y: LongInt; UL, UR, LL, LR, LDY, RDY: TSkFixed);
const
  { up to this length no memory has to be asked for }
  kQuickLen = 31;
var
  L, R, Len, I, IUL, ILL, IUR, ILR: LongInt;
  Quick: array[0..(kQuickLen + 1) * 2 - 1] of Word;
  Alphas, Temp: PByte;
  Runs: PSmallInt;
  First, Second: TSkFixed;
begin
  { the first pixel and the last one }
  L := SkFixedFloorToInt(UL);
  R := SkFixedCeilToInt(LR);
  Len := R - L;
  if Len = 1 then
  begin
    { all of it lies within one pixel }
    One(L, Y, TrapezoidToAlpha(LongInt(UR - UL), LongInt(LR - LL)));
    Exit;
  end;
  { a short row needs no memory of its own }
  if Len <= kQuickLen then
    Alphas := @Quick[0]
  else
    GetMem(Alphas, (Len + 1) * 4);
  Temp := Alphas + Len + 1;
  Runs := PSmallInt(Alphas + (Len + 1) * 2);
  { at first all is covered, and then the outside is taken away }
  for I := 0 to Len - 1 do
  begin
    Runs[I] := 1;
    Alphas[I] := FullAlpha;
  end;
  Runs[Len] := 0;

  { what is to the left of the left side goes }
  IUL := L;
  ILL := SkFixedCeilToInt(LL);
  { the side goes through two pixels only }
  if IUL + 2 = ILL then
  begin
    First := SkIntToFixed(IUL) + kSkFixed1 - UL;
    { the parts that lie in the first and in the second pixel }
    Second := LL - UL - First;
    Alphas[0] := LessNotBelowZero(Alphas[0], Byte(FullAlpha - PartialTriangleToAlpha(First, LDY)));
    Alphas[1] := LessNotBelowZero(Alphas[1], PartialTriangleToAlpha(Second, LDY));
  end
  else
  begin
    { more pixels, one after the other }
    ComputeAlphaBelowLine(Temp, UL - SkIntToFixed(IUL), LL - SkIntToFixed(IUL), LDY, FullAlpha);
    for I := 0 to ILL - L - 1 do
      Alphas[I] := LessNotBelowZero(Alphas[I], Temp[I]);
  end;

  { and to the right of the right one }
  IUR := SkFixedFloorToInt(UR);
  ILR := R;
  if IUR + 2 = ILR then
  begin
    First := SkIntToFixed(IUR) + kSkFixed1 - UR;
    Second := LR - UR - First;
    Alphas[Len - 2] := LessNotBelowZero(Alphas[Len - 2], PartialTriangleToAlpha(First, RDY));
    { less what the right side cuts off }
    Alphas[Len - 1] := LessNotBelowZero(Alphas[Len - 1],
      Byte(FullAlpha - PartialTriangleToAlpha(Second, RDY)));
  end
  else
  begin
    { all pixels from here on }
    ComputeAlphaAboveLine(Temp + (IUR - L), UR - SkIntToFixed(IUR), LR - SkIntToFixed(IUR), RDY,
      FullAlpha);
    for I := IUR - L to ILR - L - 1 do
      Alphas[I] := LessNotBelowZero(Alphas[I], Temp[I]);
  end;

  if MaskRow <> nil then
  begin
    { into the mask }
    for I := 0 to Len - 1 do
      SafelyAddAlpha(MaskRow[L + I], Alphas[I]);
  end
  else if (FullAlpha = 255) and not NoRealBlitter then
    { drawn at once }
    Blitter.RealBlitter.BlitAntiH(L, Y, Alphas, Runs)
  else
    { or added up first }
    Blitter.AddAlphas(L, Y, Alphas, Len);
  if Len > kQuickLen then
    FreeMem(Alphas);
end;

{ the area between two sides within one row: U is above, L is below }
procedure TRowTarget.Trapezoid(Y: LongInt; UL, UR, LL, LR, LDY, RDY: TSkFixed);
var
  JoinLeft, JoinRight, First, Second: TSkFixed;
  Len: LongInt;
begin
  { they have crossed, so there is nothing between them }
  if UL > UR then
    Exit;
  { the sides cross within the row }
  if LL > LR then
  begin
    LL := ApproximateIntersection(UL, LL, UR, LR);
    LR := LL;
  end;
  if (UL = UR) and (LL = LR) then
    Exit;
  if UL > LL then
    SwapFixed(UL, LL);
  if UR > LR then
    SwapFixed(UR, LR);
  { between these two all pixels are covered }
  JoinLeft := SkFixedCeilToFixed(LL);
  JoinRight := SkFixedFloorToFixed(UR);
  if JoinLeft > JoinRight then
  begin
    Row(Y, UL, UR, LL, LR, LDY, RDY);
    Exit;
  end;
  { in the middle there are pixels that are covered from side to side }
  if UL < JoinLeft then
  begin
    { how many pixels the left side goes through }
    Len := SkFixedCeilToInt(LongInt(JoinLeft - UL));
    { one pixel }
    if Len = 1 then
      One(Asr32(UL, 16), Y, TrapezoidToAlpha(JoinLeft - UL, JoinLeft - LL))
    { two of them }
    else if Len = 2 then
    begin
      First := JoinLeft - kSkFixed1 - UL;
      Second := LL - UL - First;
      Two(Asr32(UL, 16), Y, PartialTriangleToAlpha(First, LDY),
        Byte(FullAlpha - PartialTriangleToAlpha(Second, LDY)));
    end
    else
      { more of them }
      Row(Y, UL, JoinLeft, LL, JoinLeft, LDY, kSkMaxS32);
  end;
  if JoinLeft < JoinRight then
    Full(SkFixedFloorToInt(JoinLeft), Y, SkFixedFloorToInt(LongInt(JoinRight - JoinLeft)));
  { the pixels that the right side goes through }
  if LR > JoinRight then
  begin
    { the same at the right side }
    Len := SkFixedCeilToInt(LongInt(LR - JoinRight));
    if Len = 1 then
      One(Asr32(JoinRight, 16), Y, TrapezoidToAlpha(UR - JoinRight, LR - JoinRight))
    else if Len = 2 then
    begin
      First := JoinRight + kSkFixed1 - UR;
      Second := LR - UR - First;
      Two(Asr32(JoinRight, 16), Y, Byte(FullAlpha - PartialTriangleToAlpha(First, RDY)),
        PartialTriangleToAlpha(Second, RDY));
    end
    else
      { as above }
      Row(Y, JoinRight, UR, JoinRight, LR, kSkMaxS32, RDY);
  end;
end;

{ ---- how much of a pixel is covered: from row to row ------------------------------- }

function AnalyticEdgeLess(A, B: Pointer): Boolean;
var
  EdgeA: PSkAnalyticEdge absolute A;
  EdgeB: PSkAnalyticEdge absolute B;
begin
  { from top to bottom, and then from left to right }
  if EdgeA^.UpperY <> EdgeB^.UpperY then
    Result := EdgeA^.UpperY < EdgeB^.UpperY
  else if EdgeA^.X <> EdgeB^.X then
    Result := EdgeA^.X < EdgeB^.X
  else
    { those that go further left come first }
    Result := EdgeA^.DX < EdgeB^.DX;
end;

{ can a whole row be done at once without a visible error? }
function IsSmoothEnough(Edge, Next: PSkAnalyticEdge): Boolean; overload;
begin
  if Edge^.CurveCount <> 0 then
    Result := Edge^.IsCurveSmooth
  else
    { nearly the same direction, and long enough }
    Result := (SkAbs32(SatSub32(Next^.DX, Edge^.DX)) <= kSkFixed1)
      and (LongInt(Next^.LowerY - Next^.UpperY) >= kSkFixed1);
end;

{ whether the rest of the row may be filled as if both sides went on }
function IsSmoothEnough(Left, Right, Edge: PSkAnalyticEdge; StopY: LongInt): Boolean; overload;
var
  Next, T: PSkAnalyticEdge;
begin
  if Edge^.UpperY >= SkIntToFixed(StopY) then
    Exit(False);
  { only the left side ends here }
  if LongInt(Left^.LowerY + kSkFixed1) < Right^.LowerY then
    Exit(IsSmoothEnough(Left, Edge));
  if Left^.LowerY > LongInt(Right^.LowerY + kSkFixed1) then
    Exit(IsSmoothEnough(Right, Edge));
  { both of them end, so two others have to follow }
  Next := Edge^.Next;
  if Next^.UpperY >= SkIntToFixed(StopY) then
    Exit(False);
  if Next^.UpperX < Edge^.UpperX then
  begin
    T := Edge;
    Edge := Next;
    Next := T;
  end;
  Result := IsSmoothEnough(Left, Edge) and IsSmoothEnough(Right, Next);
end;

{ both sides go straight down }
procedure FillUpright(Blitter: TAdditiveBlitter; Left, Right, Y, Bottom: TSkFixed);
var
  FullLeft, FullRight, FullTop, FullBottom: LongInt;
  PartLeft, PartRight, PartTop, PartBottom, Width: TSkFixed;
begin
  { the whole pixels in between, and what is left on both sides }
  FullLeft := SkFixedCeilToInt(Left);
  FullRight := SkFixedFloorToInt(Right);
  PartLeft := SkIntToFixed(FullLeft) - Left;
  PartRight := Right - SkIntToFixed(FullRight);
  FullTop := SkFixedCeilToInt(Y);
  FullBottom := SkFixedFloorToInt(Bottom);
  PartTop := SkIntToFixed(FullTop) - Y;
  PartBottom := Bottom - SkIntToFixed(FullBottom);
  { it begins and ends in the same row }
  if FullTop > FullBottom then
  begin
    Dec(PartTop, kSkFixed1 - PartBottom);
    PartBottom := 0;
  end;
  if FullRight >= FullLeft then
  begin
    { only the lower part of the first row }
    if PartTop > 0 then
    begin
      if PartLeft > 0 then
        Blitter.AddOne(FullLeft - 1, FullTop - 1, FixedToAlpha(SkFixedMul(PartTop, PartLeft)));
      Blitter.AddRun(FullLeft, FullTop - 1, FullRight - FullLeft, FixedToAlpha(PartTop));
      if PartRight > 0 then
        Blitter.AddOne(FullRight, FullTop - 1, FixedToAlpha(SkFixedMul(PartTop, PartRight)));
      Blitter.FlushIfYChanged(Y, Y + PartTop);
    end;
    { all whole rows at once }
    if (FullBottom > FullTop) and ((FullRight > FullLeft) or (FixedToAlpha(PartLeft) > 0)
      or (FixedToAlpha(PartRight) > 0)) then
      Blitter.RealBlitter.BlitAntiRect(FullLeft - 1, FullTop, FullRight - FullLeft,
        FullBottom - FullTop, FixedToAlpha(PartLeft), FixedToAlpha(PartRight));
    { only the upper part of the last row }
    if PartBottom > 0 then
    begin
      if PartLeft > 0 then
        Blitter.AddOne(FullLeft - 1, FullBottom, FixedToAlpha(SkFixedMul(PartBottom, PartLeft)));
      Blitter.AddRun(FullLeft, FullBottom, FullRight - FullLeft, FixedToAlpha(PartBottom));
      if PartRight > 0 then
        Blitter.AddOne(FullRight, FullBottom, FixedToAlpha(SkFixedMul(PartBottom, PartRight)));
    end;
    Exit;
  end;
  { both sides are within one pixel }
  Width := Right - Left;
  if Width <= 0 then
    Exit;
  { a first row that is covered in part }
  if PartTop > 0 then
  begin
    Blitter.AddRun(FullLeft - 1, FullTop - 1, 1, FixedToAlpha(SkFixedMul(PartTop, Width)));
    Blitter.FlushIfYChanged(Y, Y + PartTop);
  end;
  { full rows }
  if FullBottom > FullTop then
    Blitter.RealBlitter.BlitV(FullLeft - 1, FullTop, FullBottom - FullTop, FixedToAlpha(Width));
  { a last row that is covered in part }
  if PartBottom > 0 then
    Blitter.AddRun(FullLeft - 1, FullBottom, 1, FixedToAlpha(SkFixedMul(PartBottom, Width)));
end;

{ for shapes with one side on the left and one on the right }
procedure WalkConvexEdges(PrevHead: PSkAnalyticEdge; Blitter: TAdditiveBlitter;
  StopY: LongInt; LeftBound, RightBound: TSkFixed);
const
  { to a sixteenth of a pixel }
  kSnapDigit = kSkFixed1 shr 4;
  kSnapHalf = kSnapDigit shr 1;
  kSnapMask = -kSnapDigit;
var
  LeftE, RightE, Edge, T: PSkAnalyticEdge;
  Y, PrevY, Bottom, Left, DLeft, Right, DRight: TSkFixed;
  Count: LongInt;
  Target: TRowTarget;

  { on to the next side when this one has ended; False when there is none }
  function Advance(var E: PSkAnalyticEdge): Boolean;
  begin
    while E^.LowerY <= Y do
      if not E^.Update then
      begin
        { there are no more sides in reach }
        if SkFixedFloorToInt(Edge^.UpperY) >= StopY then
          Exit(False);
        { the next one in the order }
        E := Edge;
        Edge := Edge^.Next;
      end;
    Result := True;
  end;

  { a row or a part of it, to NextY }
  procedure DoRow(NextY: TSkFixed; DL, DR: TSkFixed; FullAlpha: Byte);
  var
    NextLeft, NextRight: TSkFixed;
  begin
    { rounding must not lead beyond the bounds }
    NextLeft := SkPin(SatAdd32(Left, DL), LeftBound + kSnapHalf, RightBound + kSnapHalf);
    NextRight := SkPin(SatAdd32(Right, DR), LeftBound + kSnapHalf, RightBound + kSnapHalf);
    { where this row is }
    Target.MaskRow := Blitter.MaskRow(Asr32(Y, 16));
    Target.FullAlpha := FullAlpha;
    { what lies between the two sides }
    Target.Trapezoid(Asr32(Y, 16), Left and kSnapMask, Right and kSnapMask,
      NextLeft and kSnapMask, NextRight and kSnapMask, LeftE^.DY, RightE^.DY);
    { a row that is done can be drawn }
    Blitter.FlushIfYChanged(Y, NextY);
    Left := NextLeft;
    Right := NextRight;
    Y := NextY;
  end;

var
  NextY: TSkFixed;
begin
  Target.Blitter := Blitter;
  Target.NoRealBlitter := False;
  { the two that begin first }
  LeftE := PrevHead^.Next;
  RightE := LeftE^.Next;
  Edge := RightE^.Next;
  { where both of them are }
  Y := SkMax(LeftE^.UpperY, RightE^.UpperY);
  repeat
{$ifdef SK_LEGACY_ALPHA_RUNS}
    if not Advance(LeftE) or not Advance(RightE) then
      Exit;
{$else}
    while (LeftE^.LowerY <= Y) or (RightE^.LowerY <= Y) do
    begin
      if not Advance(LeftE) or not Advance(RightE) then
        Exit;
      { between two pieces of the shape there may be a gap }
      PrevY := Y;
      Y := SkMax(Y, SkMax(LeftE^.UpperY, RightE^.UpperY));
      Blitter.FlushIfYChanged(PrevY, Y);
    end;
{$endif}
    { beyond the last row }
    if SkFixedFloorToInt(Y) >= StopY then
      Exit;
    { both at the same height }
    LeftE^.GoY(Y);
    RightE^.GoY(Y);
    { which one is to the left is only known here }
    if (LeftE^.X > RightE^.X) or ((LeftE^.X = RightE^.X) and (LeftE^.DX > RightE^.DX)) then
    begin
      T := LeftE;
      LeftE := RightE;
      RightE := T;
    end;
    { as far as both of them go }
    Bottom := SkMin(LeftE^.LowerY, RightE^.LowerY);
    if IsSmoothEnough(LeftE, RightE, Edge, StopY) then
      Bottom := SkFixedCeilToFixed(Bottom);
    Bottom := SkMin(Bottom, SkIntToFixed(StopY));
    { never beyond the bounds of the shape }
    Left := SkPin(LeftE^.X, LeftBound, RightBound);
    DLeft := LeftE^.DX;
    Right := SkPin(RightE^.X, LeftBound, RightBound);
    DRight := RightE^.DX;
    { a rectangle, which is much faster }
    if (DLeft = 0) and (DRight = 0) then
    begin
      FillUpright(Blitter, Left, Right, Y, Bottom);
      Y := Bottom;
    end
    else
    begin
      { half of a step more, so that cutting off is rounding }
      Inc(Left, kSnapHalf);
      Inc(Right, kSnapHalf);
      Count := SkFixedCeilToInt(Bottom) - SkFixedFloorToInt(Y);
      if Count > 1 then
      begin
        { the rest of a row that has begun }
        if Y and $FFFF <> 0 then
        begin
          Dec(Count);
          NextY := SkFixedCeilToFixed(Y + 1);
          DoRow(NextY, SkFixedMul(DLeft, NextY - Y), SkFixedMul(DRight, NextY - Y),
            PartialAlpha(255, NextY - Y));
        end;
        { whole rows }
        while Count > 1 do
        begin
          Dec(Count);
          DoRow(LongInt(Y + kSkFixed1), DLeft, DRight, 255);
        end;
      end;
      { the last row, or the part of it that is reached }
      DoRow(Bottom, SkFixedMul(DLeft, Bottom - Y), SkFixedMul(DRight, Bottom - Y),
        PartialAlpha(255, Bottom - Y));
      Dec(Left, kSnapHalf);
      Dec(Right, kSnapHalf);
    end;
    { the next piece goes on from here }
    LeftE^.X := Left;
    RightE^.X := Right;
    LeftE^.Y := Y;
    RightE^.Y := Y;
  until False;
end;

{ remembers the next height at which something happens }
procedure UpdateNextNextY(Y, NextY: TSkFixed; var NextNextY: TSkFixed); inline;
begin
  if (Y > NextY) and (Y < NextNextY) then
    NextNextY := Y;
end;

const
  { a quarter of a pixel }
  kCrossingStep = kSkFixed1 shr 2;

{ when two sides cross before the next row they are looked at again soon }
procedure CheckIntersection(Edge: PSkAnalyticEdge; NextY: TSkFixed; var NextNextY: TSkFixed); inline;
begin
  { there is a side on the left of it }
  if (Edge^.Prev^.Prev <> nil)
    and (LongInt(Edge^.Prev^.X + Edge^.Prev^.DX) > LongInt(Edge^.X + Edge^.DX)) then
    NextNextY := NextY + kCrossingStep;
end;

{ the same with the side on the right }
procedure CheckIntersectionForward(Edge: PSkAnalyticEdge; NextY: TSkFixed;
  var NextNextY: TSkFixed); inline;
begin
  if (Edge^.Next^.Next <> nil)
    and (LongInt(Edge^.X + Edge^.DX) > LongInt(Edge^.Next^.X + Edge^.Next^.DX)) then
    NextNextY := NextY + kCrossingStep;
end;

{ sides that begin at this height }
procedure InsertNewEdges(NewEdge: PSkAnalyticEdge; Y: TSkFixed; var NextNextY: TSkFixed); overload;
var
  Start, Next, After: PSkAnalyticEdge;
begin
  { it begins later }
  if NewEdge^.UpperY > Y then
  begin
    UpdateNextNextY(NewEdge^.UpperY, Y, NextNextY);
    Exit;
  end;
  { already in the right order }
  if NewEdge^.Prev^.X <= NewEdge^.X then
  begin
    while NewEdge^.UpperY <= Y do
    begin
      CheckIntersection(NewEdge, Y, NextNextY);
      UpdateNextNextY(NewEdge^.LowerY, Y, NextNextY);
      NewEdge := NewEdge^.Next;
    end;
    UpdateNextNextY(NewEdge^.UpperY, Y, NextNextY);
    Exit;
  end;
  { to its place in the order }
  Start := BackwardStart(NewEdge^.Prev, NewEdge^.X);
  repeat
    Next := NewEdge^.Next;
    while Start^.Next <> NewEdge do
    begin
      After := Start^.Next;
      { it belongs before this one }
      if After^.X >= NewEdge^.X then
      begin
        RemoveEdge(NewEdge);
        InsertEdgeAfter(NewEdge, Start);
        Break;
      end;
      Start := After;
    end;
    { it may cross one of its new neighbours }
    CheckIntersection(NewEdge, Y, NextNextY);
    CheckIntersectionForward(NewEdge, Y, NextNextY);
    { it ends here }
    UpdateNextNextY(NewEdge^.LowerY, Y, NextNextY);
    Start := NewEdge;
    NewEdge := Next;
  until NewEdge^.UpperY > Y;
  { the next one begins here }
  UpdateNextNextY(NewEdge^.UpperY, Y, NextNextY);
end;

{ do two sides share a pixel? }
function EdgesTooClose(Prev, Next: PSkAnalyticEdge; LowerY: TSkFixed): Boolean; overload;
begin
  Result := (Next <> nil) and (Prev <> nil) and (Next^.UpperY < LowerY)
    and (LongInt(Prev^.X + kSkFixed1) >= LongInt(Next^.X - SkAbs32(Next^.DX)));
end;

{ is this pixel used by the piece before? }
function EdgesTooClose(PrevRight: LongInt; UL, LL: TSkFixed): Boolean; overload;
begin
  Result := (PrevRight > SkFixedFloorToInt(UL)) or (PrevRight > SkFixedFloorToInt(LL));
end;

{ for shapes of every kind: concave ones, and such with holes }
procedure WalkAnalyticEdges(PrevHead, NextTail: PSkAnalyticEdge; FillType: TSkPathFillType;
  Blitter: TAdditiveBlitter; StartY, StopY: LongInt; LeftClip, RightClip: TSkFixed;
  ForceRuns, SkipIntersect: Boolean);
var
  Y, NextY, NextNextY, PrevX, NewX, Left, LeftDY, Right, NextLeft, NextRight: TSkFixed;
  Edge, LeftE, Next: PSkAnalyticEdge;
  WindingMask, Width, W, PrevRight, YShift: LongInt;
  IsInverse, InInterval, WasInInterval: Boolean;
  Target: TRowTarget;
begin
  Target.Blitter := Blitter;
  { the ends of the list stand for the sides of the clip }
  PrevHead^.X := LeftClip;
  PrevHead^.UpperX := LeftClip;
  NextTail^.X := RightClip;
  NextTail^.UpperX := RightClip;
  Y := SkMax(PrevHead^.Next^.UpperY, SkIntToFixed(StartY));
  NextNextY := kSkMaxS32;
  Edge := PrevHead^.Next;
  { all sides that have begun by now }
  while Edge^.UpperY <= Y do
  begin
    { where it is at this height }
    Edge^.GoY(Y);
    UpdateNextNextY(Edge^.LowerY, Y, NextNextY);
    Edge := Edge^.Next;
  end;
  UpdateNextNextY(Edge^.UpperY, Y, NextNextY);

  { how the inside is found }
  if SkIsEvenOdd(FillType) then
    WindingMask := 1
  else
    WindingMask := -1;
  IsInverse := SkIsInverse(FillType);
  { turned inside out, all above the shape is filled }
  if IsInverse and (SkIntToFixed(StartY) <> Y) then
  begin
    { as wide as the clip }
    Width := SkFixedFloorToInt(LongInt(RightClip - LeftClip));
    if SkFixedFloorToInt(Y) <> StartY then
    begin
      { full rows }
      Blitter.RealBlitter.BlitRect(SkFixedFloorToInt(LeftClip), StartY, Width,
        SkFixedFloorToInt(Y) - StartY);
      StartY := SkFixedFloorToInt(Y);
    end;
    Target.MaskRow := Blitter.MaskRow(StartY);
    { and a part of the last one }
    Target.FullAlpha := FixedToAlpha(Y - SkIntToFixed(StartY));
    Target.NoRealBlitter := False;
    Target.Full(SkFixedFloorToInt(LeftClip), StartY, Width);
  end;

  repeat
    { a new row, or a part of one }
    W := 0;
    InInterval := IsInverse;
    PrevX := PrevHead^.X;
    { to the next row, or to where something changes before it }
    NextY := SkMin(NextNextY, SkFixedCeilToFixed(LongInt(Y + 1)));
    Edge := PrevHead^.Next;
    LeftE := PrevHead;
    Left := LeftClip;
    LeftDY := 0;
    PrevRight := SkFixedFloorToInt(LeftClip);
    NextNextY := kSkMaxS32;
    { a quarter of a row, a half or a whole one }
    YShift := 0;
    if (NextY - Y) and (kSkFixed1 shr 2) <> 0 then
    begin
      YShift := 2;
      NextY := Y + kSkFixed1 shr 2;
    end
    else if (NextY - Y) and (kSkFixed1 shr 1) <> 0 then
      YShift := 1;
    { how much of the row this is }
    Target.FullAlpha := FixedToAlpha(NextY - Y);
    Target.MaskRow := Blitter.MaskRow(SkFixedFloorToInt(Y));
    while Edge^.UpperY <= Y do
    begin
      { it goes round once more, or once less }
      Inc(W, Edge^.Winding);
      WasInInterval := InInterval;
      { whether what follows is inside }
      InInterval := (W and WindingMask = 0) = IsInverse;
      { the right side of what is covered }
      if WasInInterval and not InInterval then
      begin
        Right := Edge^.X;
        Edge^.GoY(NextY, YShift);
        NextLeft := SkMax(LeftClip, LeftE^.X);
        Right := SkMin(RightClip, Right);
        NextRight := SkMin(RightClip, Edge^.X);
        { when two parts may touch the same pixel they have to be added }
        Target.NoRealBlitter := ForceRuns or ((Target.FullAlpha = 255)
          and (EdgesTooClose(PrevRight, Left, LeftE^.X) or EdgesTooClose(Edge, Edge^.Next, NextY)));
        Target.Trapezoid(Asr32(Y, 16), Left, Right, NextLeft, NextRight, LeftDY, Edge^.DY);
        PrevRight := SkFixedCeilToInt(SkMax(Right, Edge^.X));
      end
      else
      begin
        { the left side of what is covered }
        if InInterval and not WasInInterval then
        begin
          Left := SkMax(Edge^.X, LeftClip);
          LeftDY := Edge^.DY;
          LeftE := Edge;
        end;
        Edge^.GoY(NextY, YShift);
      end;
      Next := Edge^.Next;
      { a curve goes on with its next piece }
      while (Edge^.LowerY <= NextY) and (Edge^.CurveCount <> 0) do
      begin
        Edge^.KeepContinuous;
        if not Edge^.Update then
          Break;
      end;
      { this side is done }
      if Edge^.LowerY <= NextY then
        RemoveEdge(Edge)
      else
      begin
        { there is more of it }
        UpdateNextNextY(Edge^.LowerY, NextY, NextNextY);
        NewX := Edge^.X;
        { it went past the one before, so the order changes }
        if NewX < PrevX then
          MoveBackward(Edge)
        else
          PrevX := NewX;
        if not SkipIntersect then
          CheckIntersection(Edge, NextY, NextNextY);
      end;
      Edge := Next;
    end;
    { inside up to the clip }
    if InInterval then
    begin
      { the last piece of the row }
      Target.NoRealBlitter := ForceRuns or ((Target.FullAlpha = 255)
        and EdgesTooClose(LeftE^.Prev, LeftE, NextY));
      Target.Trapezoid(Asr32(Y, 16), Left, RightClip, SkMax(LeftClip, LeftE^.X), RightClip,
        LeftDY, 0);
    end;
    if ForceRuns then
      Blitter.FlushIfYChanged(Y, NextY);
    { on to the next height }
    Y := NextY;
    if Y >= SkIntToFixed(StopY) then
      Break;
    { there may be new sides }
    InsertNewEdges(Edge, Y, NextNextY);
  until False;
end;

{ all sides, sorted, and then row by row }
procedure FillAnalytic(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TAdditiveBlitter;
  StartY, StopY: LongInt; ContainedInClip, ForceRuns: Boolean);
var
  Builder: TSkEdgeBuilder;
  Head, Tail: TSkAnalyticEdge;
  List: ^PSkAnalyticEdge;
  I: LongInt;
  LeftBound, RightBound: TSkFixed;
  R: TSkIRect;
begin
  if ContainedInClip then
    Builder.BuildAnalyticEdges(Raw, nil)
  else
    { the clip cuts the sides before they are used }
    Builder.BuildAnalyticEdges(Raw, @Clip);
  if Builder.Count = 0 then
  begin
    { turned inside out, nothing is everything }
    if Raw.IsInverse then
      BlitClippedRows(Clip, StartY, StopY, Blitter.RealBlitter);
    Exit;
  end;
  List := @Builder.List[0];
  SkQSort(PPointer(List), Builder.Count, AnalyticEdgeLess);
  { each one knows the ones before and after it }
  for I := 1 to Builder.Count - 1 do
  begin
    List[I - 1]^.Next := List[I];
    List[I]^.Prev := List[I - 1];
  end;
  { stand for the ends of the list }
  Head := Default(TSkAnalyticEdge);
  { further up and further left than all others }
  Head.Next := List[0];
  Head.UpperY := kSkMinS32;
  Head.LowerY := kSkMinS32;
  Head.X := kSkMinS32;
  Head.UpperX := kSkMinS32;
  Head.DY := kSkMaxS32;
  List[0]^.Prev := @Head;
  Tail := Default(TSkAnalyticEdge);
  { further down than all others }
  Tail.Prev := List[Builder.Count - 1];
  Tail.UpperY := kSkMaxS32;
  Tail.LowerY := kSkMaxS32;
  Tail.X := kSkMaxS32;
  Tail.UpperX := kSkMaxS32;
  Tail.DY := kSkMaxS32;
  List[Builder.Count - 1]^.Next := @Tail;

  if not ContainedInClip then
  begin
    { only rows that can be seen }
    StartY := SkMax(StartY, Clip.Top);
    StopY := SkMin(StopY, Clip.Bottom);
  end;
  { as wide as it may get }
  LeftBound := SkIntToFixed(Clip.Left);
  RightBound := SkIntToFixed(Clip.Right);
  if Blitter is TMaskAdditiveBlitter then
  begin
    { sides rounded outwards must not leave the mask }
    R := Raw.Bounds.RoundOut;
    LeftBound := SkMax(LeftBound, SkIntToFixed(R.Left));
    RightBound := SkMin(RightBound, SkIntToFixed(R.Right));
  end;
  if not Raw.IsInverse and Raw.IsConvex and (Builder.Count >= 2) then
    WalkConvexEdges(@Head, Blitter, StopY, LeftBound, RightBound)
  else
    WalkAnalyticEdges(@Head, @Tail, Raw.FillType, Blitter, StartY, StopY, LeftBound, RightBound,
      ForceRuns, Raw.PointCount > LongInt((StopY - StartY) * 2));
end;

{ whether Raw is a rectangle, and drawn }
function TryBlitFatAntiRect(Blitter: TSkBlitter; const Raw: TSkPathRaw; const Clip: TSkIRect): Boolean;
var
  R: TSkRect;
begin
  if not Raw.IsRect(R) then
    Exit(False);
  if not R.Intersect(TSkRect.Make(Clip)) then
    Exit(True);
  { too narrow to have whole pixels between its sides }
  if R.RoundOut.Width < 3 then
    Exit(False);
  Blitter.BlitFatAntiRect(R);
  Result := True;
end;

function SafeRoundOut(const R: TSkRect): TSkIRect;
const
  { edges are stepped along in quarters of a pixel }
  kLimit = kSkMaxS32 shr 2;
begin
  Result := R.RoundOut;
  Result.Intersect(TSkIRect.MakeLTRB(-kLimit, -kLimit, kLimit, kLimit));
end;

{ any shape, with smooth edges }
procedure SkAntiFillPath(const Raw: TSkPathRaw; const Clip: TSkIRect; Blitter: TSkBlitter;
  ForceRuns: Boolean);
const
  kMaxCoord = 32767;
var
  R, Clipped, C: TSkIRect;
  Clipper: TClipper;
  Target: TAdditiveBlitter;
  Contained: Boolean;
begin
  if Clip.IsEmpty then
    Exit;
  { whole pixels around it }
  R := SafeRoundOut(Raw.Bounds);
  if R.IsEmpty then
  begin
    if Raw.IsInverse then
      { turned inside out, nothing is everything }
      BlitAll(Blitter, Clip);
    Exit;
  end;
  if Raw.IsInverse then
    { it fills the clip }
    Clipped := Clip
  else if not Clipped.Intersect(R, Clip) then
    Exit;
  { too far away to be exact, so whole pixels have to do }
  if (Clipped.Left < -8192) or (Clipped.Top < -8192) or (Clipped.Right > 8191)
    or (Clipped.Bottom > 8191) then
  begin
    SkFillPath(Raw, Clip, Blitter);
    Exit;
  end;
  C := Clip;
  { numbers with 16 bits before the point end there }
  if ((C.Right > kMaxCoord) or (C.Bottom > kMaxCoord))
    and not C.Intersect(TSkIRect.MakeWH(kMaxCoord, kMaxCoord)) then
    C.SetEmpty;
  Clipper.Init(Blitter, C, R);
  if Clipper.Blitter = nil then
  begin
    if Raw.IsInverse then
      BlitAll(Blitter, C);
    Exit;
  end;
  if Raw.IsInverse then
    { the rows above it }
    BlitAbove(Clipper.Blitter, R, C);
  Contained := C.Contains(R);
  Target := nil;
  { a small shape is collected as a mask }
  if TMaskAdditiveBlitter.CanHandle(R) and not Raw.IsInverse and not ForceRuns then
  begin
    if not TryBlitFatAntiRect(Clipper.Blitter, Raw, C) then
      Target := TMaskAdditiveBlitter.Create(Clipper.Blitter, R, C);
  end
  { the parts of something convex never lie over each other }
  else if not Raw.IsInverse and Raw.IsConvex then
    { the parts can be added without a check }
    Target := TRunAdditiveBlitter.Create(Clipper.Blitter, R, C, False)
  else
    Target := TSafeRunAdditiveBlitter.Create(Clipper.Blitter, R, C, Raw.IsInverse);
  if Target <> nil then
  begin
    { fills it }
    FillAnalytic(Raw, C, Target, R.Top, R.Bottom, Contained, ForceRuns);
    { what is left is drawn now }
    Target.Finish;
    Target.Free;
  end;
  if Raw.IsInverse then
    { the rows below it }
    BlitBelow(Clipper.Blitter, R, C);
  Clipper.Done;
end;

end.
