{ skia.edge - the sides of a shape as it is filled: each line, and each curve that only goes
  down, with what is needed to step along it. There are two kinds: those for filling whole
  pixels, and "analytic" ones that know how much of a pixel is covered. After
  src/core/SkEdge.*, SkAnalyticEdge.* and SkEdgeBuilder.* and src/base/SkTSort.h of the Skia
  that is in Chromium 150. Copyright 2006 The Android Open Source Project; 2016 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - one record holds a line or either kind of curve;
  - what 1 divided by a number is, is worked out and not looked up.
  The reference build is a little older than the pinned Skia, where upright sides that were
  cut off at a clip are no longer joined when the shape is convex. So it may differ slightly
  in a pixel or two at the side of a clip. }
unit skia.edge;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}
{$modeswitch nestedprocvars}

interface

uses skia.rect, skia.path;

type
  TSkEdgeKind = (kSkLineEdge, kSkQuadEdge, kSkCubicEdge);

  PSkEdge = ^TSkEdge;
  { for whole pixels: which rows, and where the side is in each }
  TSkEdge = record
  private
    FKind: TSkEdgeKind;
    FSegmentCount, FCurveShift, FCubicShift: Byte;
    { where the curve is, how fast it goes, how much faster it gets, and that again }
    FAtX, FAtY, FD1X, FD1Y, FD2X, FD2Y, FD3X, FD3Y: TSkFixed;
    FLastX, FLastY: TSkFixed;
    function UpdateLine(AX, AY, BX, BY: TSkFixed): Boolean;
    function NextQuad: Boolean;
    function NextCubic: Boolean;
  public
    Next, Prev: PSkEdge;
    X, DxDy: TSkFixed;
    FirstY, LastY: LongInt;
    { 1 downwards, -1 if it was turned round }
    Winding: LongInt;
    { False when it is within one row }
    function SetLine(const P0, P1: TSkPoint; Clip: PSkIRect = nil): Boolean;
    function SetQuad(P: PSkPoint): Boolean;
    function SetCubic(P: PSkPoint): Boolean;
    function HasNextSegment: Boolean; inline;
    function NextSegment: Boolean;
    property Kind: TSkEdgeKind read FKind;
  end;

  { for smooth edges: how much of each pixel is covered }
  PSkAnalyticEdge = ^TSkAnalyticEdge;
  TSkAnalyticEdge = record
  private
    FCurveShift, FCubicShift: Byte;
    FAtX, FAtY, FD1X, FD1Y, FD2X, FD2Y, FD3X, FD3Y: TSkFixed;
    { the last point of the curve }
    FLastX, FLastY: TSkFixed;
    { where the piece before it ended, on a quarter of a row }
    FSnappedX, FSnappedY: TSkFixed;
    function UpdateLine(X0, Y0, X1, Y1, Slope: TSkFixed): Boolean;
    function UpdateQuad: Boolean;
    function UpdateCubic: Boolean;
  public
    Next, Prev: PSkAnalyticEdge;
    { X at Y; the side goes from UpperY, where X is UpperX, to LowerY }
    X, DX, UpperX, Y, UpperY, LowerY: TSkFixed;
    { how far down it goes for one to the side, without the sign }
    DY: TSkFixed;
    Kind: TSkEdgeKind;
    { segments left: below 0 for curves of four points }
    CurveCount: LongInt;
    Winding: LongInt;
    function SetLine(const P0, P1: TSkPoint): Boolean;
    function SetQuad(P: PSkPoint): Boolean;
    function SetCubic(P: PSkPoint): Boolean;
    procedure GoY(AY: TSkFixed); overload; inline;
    procedure GoY(AY: TSkFixed; YShift: LongInt); overload; inline;
    { on to the next segment, if there is one }
    function Update: Boolean;
    { the curve goes on from where the segment is now }
    procedure KeepContinuous;
    { whether the curve turns so little that a row may be filled as if it went on straight }
    function IsCurveSmooth: Boolean;
  end;

  { the sides of a path }
  TSkEdgeBuilder = record
  private const
    kBlock = 64;
  private type
    PBlock = ^TBlock;
    { edges lie in blocks, so that they never move in memory }
    TBlock = record
      Next: PBlock;
      Edges: array[0..kBlock - 1] of TSkEdge;
    end;
    PAnalyticBlock = ^TAnalyticBlock;
    TAnalyticBlock = record
      Next: PAnalyticBlock;
      Edges: array[0..kBlock - 1] of TSkAnalyticEdge;
    end;
  private
    FAnalytic, FCanCullToTheRight: Boolean;
    FBlocks: PBlock;
    FAnalyticBlocks: PAnalyticBlock;
    FUsed: LongInt;
    procedure Push(Edge: Pointer);
    function NewEdge: PSkEdge;
    function NewAnalyticEdge: PSkAnalyticEdge;
    { one for each kind of piece }
    procedure AddLine(const P0, P1: TSkPoint);
    procedure AddQuad(P: PSkPoint);
    procedure AddCubic(P: PSkPoint);
    procedure Build(const Raw: TSkPathRaw; Clip: PSkIRect);
  { all of them, to be sorted by their first row }
  public
    List: array of Pointer;
    Count: LongInt;
    class operator Initialize(var B: TSkEdgeBuilder);
    class operator Finalize(var B: TSkEdgeBuilder);
    { cut off at Clip, unless that is nil. The convexity of the path has to be known }
    procedure BuildEdges(const Raw: TSkPathRaw; Clip: PSkIRect);
    procedure BuildAnalyticEdges(const Raw: TSkPathRaw; Clip: PSkIRect);
  end;

  TSkPointerLess = function(A, B: Pointer): Boolean;

{ sorts just as Skia does: things that are alike may change places }
procedure SkQSort(List: PPointer; Count: LongInt; Less: TSkPointerLess);

{ to a quarter of a pixel }
function SkSnapY(Y: TSkFixed): TSkFixed; inline;

implementation

uses skia.geometry, skia.edge_clipper;

const
  kMaxCoeffShift = 6;
  { how many bits after the point places have downwards when only part of a pixel is covered }
  kAccuracy = 2;

{ ---- sorting ----------------------------------------------------------------------- }

procedure InsertionSort(List: PPointer; Count: LongInt; Less: TSkPointerLess);
var
  I, Hole: LongInt;
  Moved: Pointer;
begin
  for I := 1 to Count - 1 do
  begin
    { it is in order already }
    if not Less(List[I], List[I - 1]) then
      Continue;
    Moved := List[I];
    { the ones before it move up until its place is found }
    Hole := I;
    { all larger ones go one place up }
    repeat
      List[Hole] := List[Hole - 1];
      Dec(Hole);
    until (Hole = 0) or not Less(Moved, List[Hole - 1]);
    List[Hole] := Moved;
  end;
end;

procedure SwapPointers(var A, B: Pointer); inline;
var
  Keep: Pointer;
begin
  Keep := A;
  A := B;
  B := Keep;
end;

{ takes at most so many steps, even for lists in a bad order }
procedure HeapSort(List: PPointer; Count: LongInt; Less: TSkPointerLess);
var
  I, Root, Child, Bottom: LongInt;
  X: Pointer;
begin
  { counted from 1 }
  for I := Count shr 1 downto 1 do
  begin
    Root := I;
    X := List[Root - 1];
    Child := Root * 2;
    while Child <= Count do
    begin
      { the larger one of the two below }
      if (Child < Count) and Less(List[Child - 1], List[Child]) then
        Inc(Child);
      if not Less(X, List[Child - 1]) then
        Break;
      List[Root - 1] := List[Child - 1];
      Root := Child;
      Child := Root * 2;
    end;
    List[Root - 1] := X;
  end;
  { then the largest goes to the end, one after the other }
  for Bottom := Count - 1 downto 1 do
  begin
    SwapPointers(List[0], List[Bottom]);
    { all the way down, and up again }
    X := List[0];
    Root := 1;
    Child := 2;
    while Child <= Bottom do
    begin
      if (Child < Bottom) and Less(List[Child - 1], List[Child]) then
        Inc(Child);
      List[Root - 1] := List[Child - 1];
      Root := Child;
      Child := Root * 2;
    end;
    Child := Root shr 1;
    while (Child >= 1) and Less(List[Child - 1], X) do
    begin
      List[Root - 1] := List[Child - 1];
      Root := Child;
      Child := Root shr 1;
    end;
    List[Root - 1] := X;
  end;
end;

{ the smaller ones to the front, and the others behind }
function Partition(List: PPointer; Count, Middle: LongInt; Less: TSkPointerLess): LongInt;
var
  I: LongInt;
  Pivot: Pointer;
begin
  { all that are less come before Pivot }
  Pivot := List[Middle];
  SwapPointers(List[Middle], List[Count - 1]);
  Result := 0;
  for I := 0 to Count - 2 do
    if Less(List[I], Pivot) then
    begin
      SwapPointers(List[I], List[Result]);
      Inc(Result);
    end;
  { Pivot goes between the two parts }
  SwapPointers(List[Result], List[Count - 1]);
end;

procedure IntroSort(Depth: LongInt; List: PPointer; Count: LongInt; Less: TSkPointerLess);
var
  Before: LongInt;
begin
  while Count > 32 do
  begin
    { a bad order would take very long, so another way is used }
    if Depth = 0 then
    begin
      HeapSort(List, Count, Less);
      Exit;
    end;
    Dec(Depth);
    Before := Partition(List, Count, (Count - 1) shr 1, Less);
    { the first part by a call, the second by going on here }
    IntroSort(Depth, List, Before, Less);
    Inc(List, Before + 1);
    Dec(Count, Before + 1);
  end;
  { the last few are sorted the simple way }
  InsertionSort(List, Count, Less);
end;

procedure SkQSort(List: PPointer; Count: LongInt; Less: TSkPointerLess);
var
  Depth: LongInt;
begin
  if Count <= 1 then
    Exit;
  Depth := 0;
  if Count > 2 then
    { twice as deep as halves would need }
    Depth := 2 * (BsrDWord(Count - 2) + 1);
  IntroSort(Depth, List, Count, Less);
end;

{ ---- what both kinds need ---------------------------------------------------------- }

{ C's <<: what is too large falls off }
function Shl32(X: LongInt; Shift: LongInt): LongInt; inline;
begin
  Result := LongInt(LongWord(X) shl Shift);
end;

function SkSnapY(Y: TSkFixed): TSkFixed;
begin
  { half a step more for rounding, then the bits below are cleared }
  Result := LongInt((LongWord(Y) + (kSkFixed1 shr (kAccuracy + 1))) and not LongWord($3FFF));
end;

procedure Swap32(var A, B: LongInt); inline;
var
  Keep: LongInt;
begin
  Keep := A;
  A := B;
  B := Keep;
end;

{ without a root, as it need not be exact }
function CheapDistance(DX, DY: TSkFDot6): TSkFDot6;
begin
  { the longer side and half of the shorter one }
  DX := SkAbs32(DX);
  DY := SkAbs32(DY);
  if DX > DY then
    Result := DX + DY shr 1
  else
    Result := DY + DX shr 1;
end;

{ how often a curve that is so far from a line has to be halved. ShiftAA: how much larger
  the numbers are than they would be without smoothing }
function DiffToShift(DX, DY: TSkFDot6; ShiftAA: LongInt): LongInt;
var
  Distance: LongInt;
begin
  Distance := CheapDistance(DX, DY);
  { down to a whole number, with one bit to spare }
  Distance := Asr32(LongInt(Distance + (1 shl (2 + ShiftAA))), 3 + ShiftAA);
  if Distance = 0 then
    Result := 0
  else
    { each halving makes the distance a quarter }
    Result := (BsrDWord(LongWord(Distance)) + 1) shr 1;
end;

function ToFixedDiv2(Value: TSkFDot6): TSkFixed; inline;
begin
  Result := Shl32(Value, 9);
end;

{ the larger of the distances to a line at one third and at two thirds }
function CubicDeltaFromLine(A, B, C, D: TSkFDot6): TSkFDot6;
var
  OneThird, TwoThird: TSkFDot6;
begin
  OneThird := Asr32(LongInt((A * 8 - B * 15 + 6 * C + D) * 19), 9);
  TwoThird := Asr32(LongInt((A + 6 * B - C * 15 + D * 8) * 19), 9);
  Result := SkMax(SkAbs32(OneThird), SkAbs32(TwoThird));
end;

{ ---- TSkEdge ----------------------------------------------------------------------- }

function TSkEdge.UpdateLine(AX, AY, BX, BY: TSkFixed): Boolean;
var
  X0, Y0, X1, Y1: TSkFDot6;
  Top, Bottom: LongInt;
begin
  Y0 := SkFixedToFDot6(AY);
  Y1 := SkFixedToFDot6(BY);
  Top := SkFDot6Round(Y0);
  Bottom := SkFDot6Round(Y1);
  { no middle of a row lies between the two }
  if Top = Bottom then
    Exit(False);
  X0 := SkFixedToFDot6(AX);
  X1 := SkFixedToFDot6(BX);
  DxDy := SkFDot6Div(LongInt(X1 - X0), LongInt(Y1 - Y0));
  { at the middle of the first row }
  X := SkFDot6ToFixed(LongInt(X0 + SkFixedMul(DxDy, LongInt(Shl32(Top, 6) + 32 - Y0))));
  FirstY := Top;
  LastY := Bottom - 1;
  Result := True;
end;

{ a line, which is counted from the top down }
function TSkEdge.SetLine(const P0, P1: TSkPoint; Clip: PSkIRect): Boolean;
var
  X0, Y0, X1, Y1: TSkFDot6;
  Top, Bottom: LongInt;
begin
  { with 6 bits behind the point }
  X0 := SkFloatToFDot6(P0.X);
  Y0 := SkFloatToFDot6(P0.Y);
  X1 := SkFloatToFDot6(P1.X);
  Y1 := SkFloatToFDot6(P1.Y);
  { all sides go down, and Winding remembers how it was }
  Winding := 1;
  if Y0 > Y1 then
  begin
    Swap32(X0, X1);
    Swap32(Y0, Y1);
    Winding := -1;
  end;
  Top := SkFDot6Round(Y0);
  Bottom := SkFDot6Round(Y1);
  if Top = Bottom then
    Exit(False);
  { all of it is above or below the clip }
  if (Clip <> nil) and ((Top >= Clip^.Bottom) or (Bottom <= Clip^.Top)) then
    Exit(False);
  DxDy := SkFDot6Div(LongInt(X1 - X0), LongInt(Y1 - Y0));
  X := SkFDot6ToFixed(LongInt(X0 + SkFixedMul(DxDy, LongInt(Shl32(Top, 6) + 32 - Y0))));
  FirstY := Top;
  LastY := Bottom - 1;
  FKind := kSkLineEdge;
  FSegmentCount := 0;
  FCurveShift := 0;
  { the rows above the clip are skipped at once }
  if (Clip <> nil) and (Top < Clip^.Top) then
  begin
    X := LongInt(X + LongInt(DxDy * (Clip^.Top - Top)));
    FirstY := Clip^.Top;
  end;
  Result := True;
end;

{ a curve becomes a few lines, one after the other }
function TSkEdge.SetQuad(P: PSkPoint): Boolean;
var
  X0, Y0, X1, Y1, X2, Y2: TSkFDot6;
  Shift: LongInt;
  A, B: TSkFixed;
begin
  X0 := SkFloatToFDot6(P[0].X);
  Y0 := SkFloatToFDot6(P[0].Y);
  X1 := SkFloatToFDot6(P[1].X);
  Y1 := SkFloatToFDot6(P[1].Y);
  X2 := SkFloatToFDot6(P[2].X);
  Y2 := SkFloatToFDot6(P[2].Y);
  Winding := 1;
  { the same for a curve: the middle point stays }
  if Y0 > Y2 then
  begin
    Swap32(X0, X2);
    Swap32(Y0, Y2);
    Winding := -1;
  end;
  if SkFDot6Round(Y0) = SkFDot6Round(Y2) then
    Exit(False);
  { how far the middle is from a straight line says how many pieces are needed }
  Shift := DiffToShift(Asr32(LongInt(2 * X1 - X0 - X2), 2), Asr32(LongInt(2 * Y1 - Y0 - Y2), 2), 0);
  Shift := SkPin(Shift, 1, kMaxCoeffShift);
  FKind := kSkQuadEdge;
  FSegmentCount := 1 shl Shift;
  { the numbers of the curve are halved, so that they fit; this makes up for it }
  FCurveShift := Shift - 1;
  { the curve as a sum: each step adds D1, and D1 changes by D2 }
  A := ToFixedDiv2(LongInt(X0 - X1 - X1 + X2));
  B := SkFDot6ToFixed(LongInt(X1 - X0));
  FD1X := LongInt(B + Asr32(A, Shift));
  FD2X := Asr32(A, Shift - 1);
  A := ToFixedDiv2(LongInt(Y0 - Y1 - Y1 + Y2));
  B := SkFDot6ToFixed(LongInt(Y1 - Y0));
  FD1Y := LongInt(B + Asr32(A, Shift));
  FD2Y := Asr32(A, Shift - 1);
  { the last point is kept, so that rounding does not add up }
  FAtX := SkFDot6ToFixed(X0);
  FAtY := SkFDot6ToFixed(Y0);
  FLastX := SkFDot6ToFixed(X2);
  FLastY := SkFDot6ToFixed(Y2);
  Result := NextQuad;
end;

{ the next of these lines that is as high as a row }
function TSkEdge.NextQuad: Boolean;
var
  Count: LongInt;
  OldX, OldY, NewX, NewY: TSkFixed;
begin
  Count := FSegmentCount;
  NewX := FAtX;
  { pieces that are within a row are skipped }
  NewY := FAtY;
  repeat
    OldX := NewX;
    OldY := NewY;
    Dec(Count);
    if Count > 0 then
    begin
      { one step along the curve }
      NewX := LongInt(OldX + Asr32(FD1X, FCurveShift));
      FD1X := LongInt(FD1X + FD2X);
      NewY := LongInt(OldY + Asr32(FD1Y, FCurveShift));
      FD1Y := LongInt(FD1Y + FD2Y);
    end
    else
    begin
      { the last piece ends exactly at the last point }
      NewX := FLastX;
      NewY := FLastY;
    end;
    Result := UpdateLine(OldX, OldY, NewX, NewY);
  until (Count <= 0) or Result;
  FAtX := NewX;
  FAtY := NewY;
  FSegmentCount := Count;
end;

{ the same for curves with four points }
function TSkEdge.SetCubic(P: PSkPoint): Boolean;
var
  X0, Y0, X1, Y1, X2, Y2, X3, Y3: TSkFDot6;
  Shift, UpShift, DownShift: LongInt;

  { how the curve changes from piece to piece }
  procedure SetForwards(V0, V1, V2, V3: TSkFDot6; out D1, D2, D3: TSkFixed);
  var
    A, B, C: TSkFixed;
  begin
    { the parts of the curve with t three times, twice and once }
    A := Shl32(LongInt(V3 + 3 * (V1 - V2) - V0), UpShift);
    B := Shl32(LongInt(3 * (V0 - 2 * V1 + V2)), UpShift);
    C := Shl32(LongInt(3 * (V1 - V0)), UpShift);
    D1 := LongInt(Asr32(A, 2 * Shift) + Asr32(B, Shift) + C);
    D3 := Asr32(LongInt(3 * A), Shift - 1);
    D2 := LongInt(D3 + 2 * B);
  end;

begin
  X0 := SkFloatToFDot6(P[0].X);
  Y0 := SkFloatToFDot6(P[0].Y);
  X1 := SkFloatToFDot6(P[1].X);
  Y1 := SkFloatToFDot6(P[1].Y);
  X2 := SkFloatToFDot6(P[2].X);
  Y2 := SkFloatToFDot6(P[2].Y);
  X3 := SkFloatToFDot6(P[3].X);
  Y3 := SkFloatToFDot6(P[3].Y);
  Winding := 1;
  { always from the top to the bottom }
  if Y0 > Y3 then
  begin
    Swap32(X0, X3);
    Swap32(X1, X2);
    Swap32(Y0, Y3);
    Swap32(Y1, Y2);
    Winding := -1;
  end;
  { all of it is within a row }
  if SkFDot6Round(Y0) = SkFDot6Round(Y3) then
    Exit(False);
  { one more, since the distance is only measured in two places }
  Shift := DiffToShift(CubicDeltaFromLine(X0, X1, X2, X3), CubicDeltaFromLine(Y0, Y1, Y2, Y3), 2) + 1;
  Shift := SkMin(Shift, kMaxCoeffShift);
  { the largest shift up that keeps the numbers within 32 bits }
  UpShift := 6;
  DownShift := Shift + UpShift - 10;
  if DownShift < 0 then
  begin
    DownShift := 0;
    UpShift := 10 - Shift;
  end;
  FKind := kSkCubicEdge;
  FSegmentCount := 1 shl Shift;
  FCurveShift := Shift;
  FCubicShift := DownShift;
  SetForwards(X0, X1, X2, X3, FD1X, FD2X, FD3X);
  SetForwards(Y0, Y1, Y2, Y3, FD1Y, FD2Y, FD3Y);
  FAtX := SkFDot6ToFixed(X0);
  FAtY := SkFDot6ToFixed(Y0);
  FLastX := SkFDot6ToFixed(X3);
  FLastY := SkFDot6ToFixed(Y3);
  Result := NextCubic;
end;

{ the next line of it }
function TSkEdge.NextCubic: Boolean;
var
  Count: LongInt;
  OldX, OldY, NewX, NewY: TSkFixed;
begin
  Count := FSegmentCount;
  NewX := FAtX;
  NewY := FAtY;
  { as with the other curve, but D2 changes as well }
  repeat
    OldX := NewX;
    OldY := NewY;
    Dec(Count);
    if Count > 0 then
    begin
      NewX := LongInt(OldX + Asr32(FD1X, FCubicShift));
      FD1X := LongInt(FD1X + Asr32(FD2X, FCurveShift));
      FD2X := LongInt(FD2X + FD3X);
      NewY := LongInt(OldY + Asr32(FD1Y, FCubicShift));
      FD1Y := LongInt(FD1Y + Asr32(FD2Y, FCurveShift));
      FD2Y := LongInt(FD2Y + FD3Y);
    end
    else
    begin
      NewX := FLastX;
      NewY := FLastY;
    end;
    { rounding may make it go up a little }
    if NewY < OldY then
      NewY := OldY;
    Result := UpdateLine(OldX, OldY, NewX, NewY);
  until (Count <= 0) or Result;
  FAtX := NewX;
  FAtY := NewY;
  FSegmentCount := Count;
end;

{ True as long as the curve has pieces left }
function TSkEdge.HasNextSegment: Boolean;
begin
  Result := FSegmentCount <> 0;
end;

{ a line has no next one }
function TSkEdge.NextSegment: Boolean;
begin
  case FKind of
    kSkQuadEdge: Result := NextQuad;
    kSkCubicEdge: Result := NextCubic;
  else
    Result := False;
  end;
end;

{ ---- TSkAnalyticEdge --------------------------------------------------------------- }

const
  { below this a division is done by way of 1 / B }
  kInverseLimit = 1024;

{ 1 / X, as a fixed number: X has 6 bits after the point }
function QuickInverse(X: TSkFDot6): TSkFixed; inline;
begin
  if X = 0 then
    Result := 0
  else
    Result := (1 shl 22) div X;
end;

function QuickDiv(A, B: TSkFDot6): TSkFixed;
var
  AbsB: TSkFDot6;
begin
  { only where the numbers are small enough for it }
  AbsB := SkAbs32(B);
  if (AbsB >= 8) and (AbsB < kInverseLimit) and (SkAbs32(A) < 1 shl 12) then
    Result := Asr32(LongInt(A * QuickInverse(B)), 6)
  else
    Result := SkFDot6Div(A, B);
end;

{ DY of a side }
function SteepnessOf(DX, DY: TSkFDot6; Slope: TSkFixed; Steep: TSkFDot6): TSkFixed;
begin
  if (DX = 0) or (Slope = 0) then
    Result := kSkMaxS32
  else if Steep < kInverseLimit then
    Result := QuickInverse(Steep)
  else
    Result := SkAbs32(QuickDiv(DY, DX));
end;

procedure TSkAnalyticEdge.GoY(AY: TSkFixed);
begin
  { the next row is the most common step }
  if AY = LongInt(Y + kSkFixed1) then
  begin
    X := SatAdd32(X, DX);
    Y := AY;
  end
  else if AY <> Y then
  begin
    { any other place is worked out from the top, so that errors do not add up }
    X := PinToS32(UpperX + SarInt64(Int64(DX) * LongInt(AY - UpperY), 16));
    Y := AY;
  end;
end;

{ one step of a whole, a half or a quarter of a row }
procedure TSkAnalyticEdge.GoY(AY: TSkFixed; YShift: LongInt);
begin
  Y := AY;
  X := SatAdd32(X, Asr32(DX, YShift));
end;

function ToFixedAccurately(V: Single): TSkFixed; inline;
begin
  Result := Asr32(SkFDot6ToFixed(SkFloatToFDot6(V * (1 shl kAccuracy))), kAccuracy);
end;

{ like SetLine above, but parts of a row count too }
function TSkAnalyticEdge.SetLine(const P0, P1: TSkPoint): Boolean;
var
  X0, Y0, X1, Y1: TSkFixed;
  FDotX, FDotY: TSkFDot6;
begin
  X0 := ToFixedAccurately(P0.X);
  { places downwards are rounded to a quarter of a pixel }
  Y0 := SkSnapY(ToFixedAccurately(P0.Y));
  X1 := ToFixedAccurately(P1.X);
  Y1 := SkSnapY(ToFixedAccurately(P1.Y));
  Winding := 1;
  if Y0 > Y1 then
  begin
    Swap32(X0, X1);
    Swap32(Y0, Y1);
    Winding := -1;
  end;
  { too flat to cover anything }
  FDotY := SkFixedToFDot6(LongInt(Y1 - Y0));
  if FDotY = 0 then
    Exit(False);
  FDotX := SkFixedToFDot6(LongInt(X1 - X0));
  { how far to the side for one row }
  DX := QuickDiv(FDotX, FDotY);
  X := X0;
  UpperX := X0;
  Y := Y0;
  UpperY := Y0;
  LowerY := Y1;
  { the slope itself is what is compared here, not that with 6 bits after the point }
  DY := SteepnessOf(FDotX, FDotY, DX, SkAbs32(DX));
  Kind := kSkLineEdge;
  CurveCount := 0;
  FCurveShift := 0;
  Result := True;
end;

function TSkAnalyticEdge.UpdateLine(X0, Y0, X1, Y1, Slope: TSkFixed): Boolean;
var
  FDotX, FDotY: TSkFDot6;
begin
  { the snapping may have turned it round }
  if Y0 > Y1 then
  begin
    Swap32(X0, X1);
    Swap32(Y0, Y1);
    Winding := -Winding;
  end;
  { the slope from what is left after the rounding }
  FDotX := SkFixedToFDot6(LongInt(X1 - X0));
  FDotY := SkFixedToFDot6(LongInt(Y1 - Y0));
  if FDotY = 0 then
    Exit(False);
  X := X0;
  DX := Slope;
  UpperX := X0;
  Y := Y0;
  UpperY := Y0;
  LowerY := Y1;
  DY := SteepnessOf(FDotX, FDotY, Slope, SkAbs32(SkFixedToFDot6(Slope)));
  Result := True;
end;

{ the next piece of the curve }
function TSkAnalyticEdge.Update: Boolean;
begin
  { the sign says which curve it is }
  if CurveCount < 0 then
    Result := UpdateCubic
  else if CurveCount > 0 then
    Result := UpdateQuad
  else
    Result := False;
end;

procedure TSkAnalyticEdge.KeepContinuous;
begin
  { the next piece starts where this one has been drawn to }
  if Kind = kSkQuadEdge then
  begin
    FSnappedX := X;
    FSnappedY := Y;
  end
  else if Kind = kSkCubicEdge then
  begin
    FAtX := X;
    FSnappedY := Y;
  end;
end;

{ then steps can be larger }
function TSkAnalyticEdge.IsCurveSmooth: Boolean;
begin
  { its direction changes by less than half with each step }
  if CurveCount < 0 then
    Result := (SkAbs32(FD1X) shr 1 >= Asr32(SkAbs32(FD2X), FCurveShift))
      and (SkAbs32(FD1Y) shr 1 >= Asr32(SkAbs32(FD2Y), FCurveShift))
      and (Asr32(LongInt(FD1Y - Asr32(FD2Y, FCurveShift)), FCubicShift) >= kSkFixed1)
  else
    Result := (SkAbs32(FD1X) shr 1 >= SkAbs32(FD2X)) and (SkAbs32(FD1Y) shr 1 >= SkAbs32(FD2Y))
      and (Asr32(LongInt(FD1Y - FD2Y), FCurveShift) >= kSkFixed1);
end;

{ a curve of three points }
function TSkAnalyticEdge.SetQuad(P: PSkPoint): Boolean;
const
  kScale: Single = 1 shl (kAccuracy + 6);
var
  X0, Y0, X1, Y1, X2, Y2: TSkFDot6;
  Shift: LongInt;
  A, B: TSkFixed;
begin
  { with more bits than usual, as part of a pixel counts }
  X0 := FloatToInt(P[0].X * kScale);
  Y0 := FloatToInt(P[0].Y * kScale);
  X1 := FloatToInt(P[1].X * kScale);
  Y1 := FloatToInt(P[1].Y * kScale);
  X2 := FloatToInt(P[2].X * kScale);
  Y2 := FloatToInt(P[2].Y * kScale);
  Winding := 1;
  { from the top to the bottom }
  if Y0 > Y2 then
  begin
    Swap32(X0, X2);
    Swap32(Y0, Y2);
    Winding := -1;
  end;
  if SkFDot6Round(Y0) = SkFDot6Round(Y2) then
    Exit(False);
  { again the number of pieces from how much it turns }
  Shift := DiffToShift(Asr32(LongInt(Shl32(X1, 1) - X0 - X2), 2),
    Asr32(LongInt(Shl32(Y1, 1) - Y0 - Y2), 2), kAccuracy);
  Shift := SkPin(Shift, 1, kMaxCoeffShift);
  Kind := kSkQuadEdge;
  CurveCount := 1 shl Shift;
  FCurveShift := Shift - 1;
  { the numbers for the steps, as above, but taken back by those bits }
  A := ToFixedDiv2(LongInt(X0 - X1 - X1 + X2));
  B := SkFDot6ToFixed(LongInt(X1 - X0));
  FD1X := Asr32(LongInt(B + Asr32(A, Shift)), kAccuracy);
  FD2X := Asr32(Asr32(A, Shift - 1), kAccuracy);
  A := ToFixedDiv2(LongInt(Y0 - Y1 - Y1 + Y2));
  B := SkFDot6ToFixed(LongInt(Y1 - Y0));
  FD1Y := Asr32(LongInt(B + Asr32(A, Shift)), kAccuracy);
  FD2Y := Asr32(Asr32(A, Shift - 1), kAccuracy);
  FAtX := Asr32(SkFDot6ToFixed(X0), kAccuracy);
  FAtY := SkSnapY(Asr32(SkFDot6ToFixed(Y0), kAccuracy));
  FLastX := Asr32(SkFDot6ToFixed(X2), kAccuracy);
  FLastY := SkSnapY(Asr32(SkFDot6ToFixed(Y2), kAccuracy));
  FSnappedX := FAtX;
  FSnappedY := FAtY;
  Result := UpdateQuad;
end;

{ the next piece that has a height }
function TSkAnalyticEdge.UpdateQuad: Boolean;
var
  Count: LongInt;
  OldX, OldY, NewX, NewY, NewSnappedX, NewSnappedY, StepY, Slope: TSkFixed;

  { from where the last piece ended }
  procedure FindSlope(ToY: TSkFixed);
  var
    DiffY: TSkFDot6;
  begin
    DiffY := SkFixedToFDot6(LongInt(ToY - FSnappedY));
    { no height, so no slope }
    if DiffY = 0 then
      Slope := kSkMaxS32
    else
      Slope := QuickDiv(SkFixedToFDot6(LongInt(NewX - FSnappedX)), DiffY);
  end;

begin
  Result := False;
  Count := CurveCount;
  NewX := FAtX;
  NewY := FAtY;
  repeat
    OldX := NewX;
    OldY := NewY;
    Dec(Count);
    if Count > 0 then
    begin
      { how far down this step goes }
      StepY := Asr32(FD1Y, FCurveShift);
      NewX := LongInt(OldX + Asr32(FD1X, FCurveShift));
      NewY := LongInt(OldY + StepY);
      if (SkAbs32(StepY) >= kSkFixed1 * 2) and (Int64(SkAbs32(FD1Y)) shl 6 > SkAbs32(FD1X)) then
      begin
        { a long and steep step: to a whole row }
        FindSlope(NewY);
        NewSnappedY := SkMin(FLastY, SkFixedRoundToFixed(NewY));
        NewSnappedX := LongInt(NewX - SkFixedMul(Slope, LongInt(NewY - NewSnappedY)));
      end
      else
      begin
        NewSnappedY := SkMin(FLastY, SkSnapY(NewY));
        NewSnappedX := NewX;
        FindSlope(NewSnappedY);
      end;
      FD1X := LongInt(FD1X + FD2X);
      FD1Y := LongInt(FD1Y + FD2Y);
    end
    { the last piece }
    else
    begin
      NewX := FLastX;
      NewY := FLastY;
      NewSnappedY := NewY;
      NewSnappedX := NewX;
      FindSlope(NewY);
    end;
    { pieces without height are skipped }
    if Slope < kSkMaxS32 then
      Result := UpdateLine(FSnappedX, FSnappedY, NewSnappedX, NewSnappedY, Slope);
  until (Count <= 0) or Result;
  FAtX := NewX;
  FAtY := NewY;
  FSnappedX := NewSnappedX;
  FSnappedY := NewSnappedY;
  CurveCount := Count;
end;

{ a curve of four points }
function TSkAnalyticEdge.SetCubic(P: PSkPoint): Boolean;
const
  kScale: Single = 1 shl (kAccuracy + 6);
var
  X0, Y0, X1, Y1, X2, Y2, X3, Y3: TSkFDot6;
  Shift, UpShift, DownShift: LongInt;

  procedure SetForwards(V0, V1, V2, V3: TSkFDot6; out D1, D2, D3: TSkFixed);
  var
    B, C, D: TSkFixed;
  begin
    { the parts of the curve with t once, twice and three times }
    B := Shl32(LongInt(3 * (V1 - V0)), UpShift);
    C := Shl32(LongInt(3 * (V0 - V1 - V1 + V2)), UpShift);
    D := Shl32(LongInt(V3 + 3 * (V1 - V2) - V0), UpShift);
    D1 := Asr32(LongInt(B + Asr32(C, Shift) + Asr32(D, 2 * Shift)), kAccuracy);
    D := Asr32(LongInt(3 * D), Shift - 1);
    D2 := Asr32(LongInt(2 * C + D), kAccuracy);
    D3 := Asr32(D, kAccuracy);
  end;

begin
  X0 := FloatToInt(P[0].X * kScale);
  Y0 := FloatToInt(P[0].Y * kScale);
  X1 := FloatToInt(P[1].X * kScale);
  Y1 := FloatToInt(P[1].Y * kScale);
  X2 := FloatToInt(P[2].X * kScale);
  Y2 := FloatToInt(P[2].Y * kScale);
  X3 := FloatToInt(P[3].X * kScale);
  Y3 := FloatToInt(P[3].Y * kScale);
  Winding := 1;
  { turned so that it goes down }
  if Y0 > Y3 then
  begin
    Swap32(X0, X3);
    Swap32(X1, X2);
    Swap32(Y0, Y3);
    Swap32(Y1, Y2);
    Winding := -1;
  end;
  if SkFDot6Round(Y0) = SkFDot6Round(Y3) then
    Exit(False);
  { the same as for whole pixels }
  Shift := DiffToShift(CubicDeltaFromLine(X0, X1, X2, X3), CubicDeltaFromLine(Y0, Y1, Y2, Y3), 2) + 1;
  Shift := SkMin(Shift, kMaxCoeffShift);
  UpShift := 6;
  DownShift := Shift + UpShift - 10;
  if DownShift < 0 then
  begin
    DownShift := 0;
    UpShift := 10 - Shift;
  end;
  Kind := kSkCubicEdge;
  { below 0, so that it is known as one of four points }
  CurveCount := -(1 shl Shift);
  FCurveShift := Shift;
  FCubicShift := DownShift;
  SetForwards(X0, X1, X2, X3, FD1X, FD2X, FD3X);
  SetForwards(Y0, Y1, Y2, Y3, FD1Y, FD2Y, FD3Y);
  FAtX := Asr32(SkFDot6ToFixed(X0), kAccuracy);
  FAtY := SkSnapY(Asr32(SkFDot6ToFixed(Y0), kAccuracy));
  FSnappedY := FAtY;
  FLastX := Asr32(SkFDot6ToFixed(X3), kAccuracy);
  FLastY := SkSnapY(Asr32(SkFDot6ToFixed(Y3), kAccuracy));
  Result := UpdateCubic;
end;

{ the next piece of it }
function TSkAnalyticEdge.UpdateCubic: Boolean;
var
  Count: LongInt;
  OldX, OldY, NewX, NewY, NewSnappedY, Slope: TSkFixed;
  DiffY: TSkFDot6;
begin
  Count := CurveCount;
  NewX := FAtX;
  NewY := FAtY;
  repeat
    OldX := NewX;
    OldY := NewY;
    { counts up to 0 }
    Inc(Count);
    if Count < 0 then
    begin
      NewX := LongInt(OldX + Asr32(FD1X, FCubicShift));
      FD1X := LongInt(FD1X + Asr32(FD2X, FCurveShift));
      FD2X := LongInt(FD2X + FD3X);
      NewY := LongInt(OldY + Asr32(FD1Y, FCubicShift));
      FD1Y := LongInt(FD1Y + Asr32(FD2Y, FCurveShift));
      FD2Y := LongInt(FD2Y + FD3Y);
    end
    { this is the last one }
    else
    begin
      NewX := FLastX;
      NewY := FLastY;
    end;
    { rounding may make it go up a little }
    if NewY < OldY then
      NewY := OldY;
    NewSnappedY := SkSnapY(NewY);
    { beyond the end, so this is the last piece }
    if FLastY < NewSnappedY then
    begin
      NewSnappedY := FLastY;
      Count := 0;
    end;
    { with places that are rounded, or the pieces would not meet }
    DiffY := SkFixedToFDot6(LongInt(NewSnappedY - FSnappedY));
    if DiffY = 0 then
      Slope := kSkMaxS32
    else
      Slope := SkFDot6Div(SkFixedToFDot6(LongInt(NewX - OldX)), DiffY);
    Result := UpdateLine(OldX, FSnappedY, NewX, NewSnappedY, Slope);
    FSnappedY := NewSnappedY;
  until (Count >= 0) or Result;
  FAtX := NewX;
  FAtY := NewY;
  CurveCount := Count;
end;

{ ---- two upright sides at the same place ------------------------------------------- }

type
  TCombine = (kNoCombine, kPartialCombine, kTotalCombine);

function CombineVertical(Edge, Last: PSkEdge; CanCullToTheRight: Boolean): TCombine;
begin
  Result := kNoCombine;
  { only two upright lines at the same place }
  if (Last^.Kind <> kSkLineEdge) or (Last^.DxDy <> 0) or (Edge^.X <> Last^.X) then
    Exit;
  { in the same direction they become one line }
  if Edge^.Winding = Last^.Winding then
  begin
    if Edge^.LastY + 1 = Last^.FirstY then
      Last^.FirstY := Edge^.FirstY
    else if Edge^.FirstY = Last^.LastY + 1 then
      Last^.LastY := Edge^.LastY
    else
      Exit;
    Exit(kPartialCombine);
  end;
  { a convex shape needs both its sides, even if they are at the same place }
{$ifndef SK_LEGACY_ALPHA_RUNS}
  if not CanCullToTheRight then
    Exit;
{$endif}
  if Edge^.FirstY = Last^.FirstY then
  begin
    { they cancel each other }
    if Edge^.LastY = Last^.LastY then
      Exit(kTotalCombine);
    { what is left of the longer one }
    if Edge^.LastY < Last^.LastY then
      Last^.FirstY := Edge^.LastY + 1
    else
    begin
      Last^.FirstY := Last^.LastY + 1;
      Last^.LastY := Edge^.LastY;
      Last^.Winding := Edge^.Winding;
    end;
    Exit(kPartialCombine);
  end;
  { the same at the bottom }
  if Edge^.LastY = Last^.LastY then
  begin
    if Edge^.FirstY > Last^.FirstY then
      Last^.LastY := Edge^.FirstY - 1
    else
    begin
      Last^.LastY := Last^.FirstY - 1;
      Last^.FirstY := Edge^.FirstY;
      Last^.Winding := Edge^.Winding;
    end;
    Exit(kPartialCombine);
  end;
end;

{ two upright lines at the same place can be one, or none }
function CombineAnalyticVertical(Edge, Last: PSkAnalyticEdge; CanCullToTheRight: Boolean): TCombine;

  { a hundredth of a pixel is no difference }
  function Alike(A, B: TSkFixed): Boolean;
  begin
    { less than one step of the rounded places }
    Result := SkAbs32(LongInt(A - B)) < $100;
  end;

begin
  Result := kNoCombine;
  if (Last^.Kind <> kSkLineEdge) or (Last^.DX <> 0) or (Edge^.X <> Last^.X) then
    Exit;
  { the same direction, one below the other }
  if Edge^.Winding = Last^.Winding then
  begin
    if Edge^.LowerY = Last^.UpperY then
    begin
      Last^.UpperY := Edge^.UpperY;
      Last^.Y := Last^.UpperY;
    end
    else if Alike(Edge^.UpperY, Last^.LowerY) then
      Last^.LowerY := Edge^.LowerY
    else
      Exit;
    Exit(kPartialCombine);
  end;
{$ifndef SK_LEGACY_ALPHA_RUNS}
  if not CanCullToTheRight then
    Exit;
{$endif}
  if Alike(Edge^.UpperY, Last^.UpperY) then
  begin
    { opposite directions, and as long as each other }
    if Alike(Edge^.LowerY, Last^.LowerY) then
      Exit(kTotalCombine);
    { the part that only one of them has stays }
    if Edge^.LowerY < Last^.LowerY then
    begin
      Last^.UpperY := Edge^.LowerY;
      Last^.Y := Last^.UpperY;
    end
    else
    begin
      Last^.UpperY := Last^.LowerY;
      Last^.Y := Last^.UpperY;
      Last^.LowerY := Edge^.LowerY;
      Last^.Winding := Edge^.Winding;
    end;
    Exit(kPartialCombine);
  end;
  { the same bottom }
  if Alike(Edge^.LowerY, Last^.LowerY) then
  begin
    if Edge^.UpperY > Last^.UpperY then
      Last^.LowerY := Edge^.UpperY
    else
    begin
      Last^.LowerY := Last^.UpperY;
      Last^.UpperY := Edge^.UpperY;
      Last^.Y := Last^.UpperY;
      Last^.Winding := Edge^.Winding;
    end;
    Exit(kPartialCombine);
  end;
end;

{ ---- TSkEdgeBuilder ---------------------------------------------------------------- }

class operator TSkEdgeBuilder.Initialize(var B: TSkEdgeBuilder);
begin
  B.FBlocks := nil;
  B.FAnalyticBlocks := nil;
  { as if full, so that the first one makes a block }
  B.FUsed := kBlock;
  B.Count := 0;
end;

class operator TSkEdgeBuilder.Finalize(var B: TSkEdgeBuilder);
var
  Next: PBlock;
  NextAnalytic: PAnalyticBlock;
begin
  { blocks are freed one after the other }
  while B.FBlocks <> nil do
  begin
    Next := B.FBlocks^.Next;
    FreeMem(B.FBlocks);
    B.FBlocks := Next;
  end;
  while B.FAnalyticBlocks <> nil do
  begin
    NextAnalytic := B.FAnalyticBlocks^.Next;
    FreeMem(B.FAnalyticBlocks);
    B.FAnalyticBlocks := NextAnalytic;
  end;
end;

{ at the end of the list }
procedure TSkEdgeBuilder.Push(Edge: Pointer);
begin
  { more room each time, so that it is seldom made larger }
  if Count = Length(List) then
    SetLength(List, Count * 2 + 16);
  List[Count] := Edge;
  Inc(Count);
end;

{ room for one; it is taken when FUsed is counted on }
function TSkEdgeBuilder.NewEdge: PSkEdge;
var
  Block: PBlock;
begin
  { the block is full }
  if FUsed = kBlock then
  begin
    GetMem(Block, SizeOf(TBlock));
    Block^.Next := FBlocks;
    FBlocks := Block;
    FUsed := 0;
  end;
  Result := @FBlocks^.Edges[FUsed];
end;

{ the same for the other kind }
function TSkEdgeBuilder.NewAnalyticEdge: PSkAnalyticEdge;
var
  Block: PAnalyticBlock;
begin
  if FUsed = kBlock then
  begin
    GetMem(Block, SizeOf(TAnalyticBlock));
    Block^.Next := FAnalyticBlocks;
    FAnalyticBlocks := Block;
    FUsed := 0;
  end;
  Result := @FAnalyticBlocks^.Edges[FUsed];
end;

{ upright lines may go together with the one before }
procedure TSkEdgeBuilder.AddLine(const P0, P1: TSkPoint);
var
  Edge: PSkEdge;
  Analytic: PSkAnalyticEdge;
  Combine: TCombine;
begin
  { an upright line may be put together with the one before }
  Combine := kNoCombine;
  if FAnalytic then
  begin
    Analytic := NewAnalyticEdge;
    if not Analytic^.SetLine(P0, P1) then
      Exit;
    if (Analytic^.DX = 0) and (Count > 0) then
      Combine := CombineAnalyticVertical(Analytic, List[Count - 1], FCanCullToTheRight);
    { it was not needed, so its place is used for the next one }
    if Combine = kNoCombine then
      Push(Analytic);
  end
  else
  begin
    { the other way of counting }
    Edge := NewEdge;
    if not Edge^.SetLine(P0, P1) then
      Exit;
    if (Edge^.DxDy = 0) and (Count > 0) then
      Combine := CombineVertical(Edge, List[Count - 1], FCanCullToTheRight);
    if Combine = kNoCombine then
      Push(Edge);
  end;
  if Combine = kNoCombine then
    Inc(FUsed)
  { both are gone }
  else if Combine = kTotalCombine then
    Dec(Count);
end;

{ a curve that only goes down }
procedure TSkEdgeBuilder.AddQuad(P: PSkPoint);
var
  Edge: PSkEdge;
  Analytic: PSkAnalyticEdge;
begin
  if FAnalytic then
  begin
    Analytic := NewAnalyticEdge;
    { it lies within one row }
    if not Analytic^.SetQuad(P) then
      Exit;
    Push(Analytic);
  end
  else
  begin
    Edge := NewEdge;
    if not Edge^.SetQuad(P) then
      Exit;
    Push(Edge);
  end;
  Inc(FUsed);
end;

{ the same with four points }
procedure TSkEdgeBuilder.AddCubic(P: PSkPoint);
var
  Edge: PSkEdge;
  Analytic: PSkAnalyticEdge;
begin
  if FAnalytic then
  begin
    Analytic := NewAnalyticEdge;
    if not Analytic^.SetCubic(P) then
      Exit;
    Push(Analytic);
  end
  else
  begin
    Edge := NewEdge;
    if not Edge^.SetCubic(P) then
      Exit;
    Push(Edge);
  end;
  Inc(FUsed);
end;

{ all pieces of the path become edges }
procedure TSkEdgeBuilder.Build(const Raw: TSkPathRaw; Clip: PSkIRect);
var
  Finite: Boolean;

  { what the clipper has made of one piece }
  procedure Consume(var Clipper: TSkEdgeClipper; NewContour: Boolean);
  var
    P: array[0..3] of TSkPoint;
    Verb: TSkPathVerb;
  begin
    while Clipper.Next(@P[0], Verb) do
    begin
      { cutting may give numbers that are none }
      if not SkArePointsFinite(@P[0], kSkPointsOfVerb[Verb] + 1) then
      begin
        Finite := False;
        Exit;
      end;
      { a clipped curve can become lines }
      case Verb of
        kSkLine: AddLine(P[0], P[1]);
        kSkQuad: AddQuad(@P[0]);
      else
        AddCubic(@P[0]);
      end;
    end;
  end;

  { a curve that is not cut }
  procedure HandleQuad(P: PSkPoint);
  var
    Mono: array[0..4] of TSkPoint;
    I: LongInt;
  begin
    { cut where it turns, so that each part only goes down }
    for I := 0 to SkChopQuadAtYExtrema(P, @Mono[0]) do
      AddQuad(@Mono[I * 2]);
  end;

var
  Iter: TSkPathEdgeIter;
  Lines: array[0..kSkMaxClippedLines] of TSkPoint;
  Mono: array[0..9] of TSkPoint;
  Quads: TSkAutoConicToQuads;
  ClipRect: TSkRect;
  I: LongInt;
begin
  Count := 0;
  { a convex shape is filled between two sides, so the right one has to be there }
  FCanCullToTheRight := not Raw.IsConvex;
  Iter.Init(Raw);
  { only what is within the clip is needed }
  if Clip <> nil then
  begin
    ClipRect := TSkRect.Make(Clip^);
    { only lines: simpler and faster }
    if Raw.SegmentMask = kSkLineMask then
    begin
      while Iter.Next do
        for I := 0 to SkClipLine(Iter.Points, ClipRect, @Lines[0], FCanCullToTheRight) - 1 do
          AddLine(Lines[I], Lines[I + 1]);
      Exit;
    end;
    Finite := True;
    SkClipPath(Raw, ClipRect, FCanCullToTheRight, Consume);
    { a shape with bad numbers is not drawn }
    if not Finite then
      Count := 0;
    Exit;
  end;
  while Iter.Next do
    case Iter.Edge of
      kSkLine: AddLine(Iter.Points[0], Iter.Points[1]);
      kSkQuad: HandleQuad(Iter.Points);
      kSkConic:
        begin
          { parts of circles are turned into simpler curves }
          Quads.ComputeQuads(Iter.Points, Iter.Weight, 0.25);
          for I := 0 to Quads.Count - 1 do
            HandleQuad(@Quads.Pts[I * 2]);
        end;
    else
      { up to three parts of such a curve }
      for I := 0 to SkChopCubicAtYExtrema(Iter.Points, @Mono[0]) do
        AddCubic(@Mono[I * 3]);
    end;
end;

{ for whole pixels }
procedure TSkEdgeBuilder.BuildEdges(const Raw: TSkPathRaw; Clip: PSkIRect);
begin
  FAnalytic := False;
  Build(Raw, Clip);
end;

{ for smooth edges }
procedure TSkEdgeBuilder.BuildAnalyticEdges(const Raw: TSkPathRaw; Clip: PSkIRect);
begin
  FAnalytic := True;
  Build(Raw, Clip);
end;

end.
