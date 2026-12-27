{ skia.path_measure - how long a path is, and parts of it. After include/core/SkContourMeasure.h
  and SkPathMeasure.h and src/core/SkContourMeasure.cpp and SkPathMeasure.cpp of the Skia that
  is in Chromium 150. Copyright 2008-2018 The Android Open Source Project and Google Inc. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - one contour after the other is measured, and only the current one is kept. }
unit skia.path_measure;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix, skia.geometry, skia.path;

type
  { a stretch of a line or curve, up to Distance along the contour and T along the curve }
  TSkMeasureSegment = record
    Distance: Single;
    PtIndex: LongInt;
    TValue: LongInt;
    Kind: TSkPathVerb;
  end;

  TSkPathMeasure = record
  private
    FPath: TSkPath;
    FIter: TSkPathIter;
    { the move to the next contour was read already }
    FHasMove: Boolean;
    FDone: Boolean;
    FTolerance: Single;
    FForceClosed: Boolean;
    FSegments: array of TSkMeasureSegment;
    FSegmentCount: LongInt;
    FPoints: TSkPointArray;
    FPointCount: LongInt;
    FLength: Single;
    FIsClosed, FHasContour: Boolean;
    procedure AddSegment(Distance: Single; PtIndex, TValue: LongInt; Kind: TSkPathVerb);
    procedure AddPoint(const P: TSkPoint);
    function LineSegment(const P0, P1: TSkPoint; Distance: Single; PtIndex: LongInt): Single;
    function QuadSegments(P: PSkPoint; Distance: Single; MinT, MaxT, PtIndex, Depth: LongInt): Single;
    function ConicSegments(const C: TSkConic; Distance: Single; MinT: LongInt; const MinPt: TSkPoint;
      MaxT: LongInt; const MaxPt: TSkPoint; PtIndex, Depth: LongInt): Single;
    function CubicSegments(P: PSkPoint; Distance: Single; MinT, MaxT, PtIndex, Depth: LongInt): Single;
    function BuildSegments: Boolean;
    function DistanceToSegment(Distance: Single; out T: Single): LongInt;
    function PosAt(Segment: LongInt; T: Single): TSkPoint;
    function TangentAt(Segment: LongInt; T: Single): TSkVector;
    procedure SegmentTo(Segment: LongInt; StartT, StopT: Single; var Dst: TSkPathBuilder);
  public
    { on the first contour that is longer than nothing }
    procedure Init(const Path: TSkPath; ForceClosed: Boolean; ResScale: Single = 1);
    { of the current contour; 0 when there is none }
    property Length: Single read FLength;
    property IsClosed: Boolean read FIsClosed;
    function NextContour: Boolean;
    function PosTan(Distance: Single; out Position, Tangent: TSkPoint): Boolean;
    { turned as the line runs there, and moved there }
    function MatrixAt(Distance: Single; out M: TSkMatrix): Boolean;
    { adds the part from Start to Stop to Dst }
    function Segment(Start, Stop: Single; var Dst: TSkPathBuilder; StartWithMoveTo: Boolean): Boolean;
  end;

implementation

const
  kMaxTValue = $3FFFFFFF;
  kMaxRecursionDepth = 8;

function TOf(TValue: LongInt): Single;
begin
  Result := Single(TValue) * Single(Single(1) / Single(kMaxTValue));
end;

function Interp(A, B, T: Single): Single; inline;
begin
  Result := A + (B - A) * T;
end;

function TooFar(DX, DY, Tolerance: Single): Boolean; inline;
begin
  Result := SkMax(Abs(DX), Abs(DY)) > Tolerance;
end;

function SpanBigEnough(Span: LongInt): Boolean; inline;
begin
  Result := Span shr 10 <> 0;
end;

procedure TSkPathMeasure.AddSegment(Distance: Single; PtIndex, TValue: LongInt; Kind: TSkPathVerb);
begin
  if FSegmentCount = System.Length(FSegments) then
    SetLength(FSegments, FSegmentCount * 2 + 16);
  FSegments[FSegmentCount].Distance := Distance;
  FSegments[FSegmentCount].PtIndex := PtIndex;
  FSegments[FSegmentCount].TValue := TValue;
  FSegments[FSegmentCount].Kind := Kind;
  Inc(FSegmentCount);
end;

procedure TSkPathMeasure.AddPoint(const P: TSkPoint);
begin
  if FPointCount = System.Length(FPoints) then
    SetLength(FPoints, FPointCount * 2 + 16);
  FPoints[FPointCount] := P;
  Inc(FPointCount);
end;

function TSkPathMeasure.LineSegment(const P0, P1: TSkPoint; Distance: Single; PtIndex: LongInt): Single;
begin
  Result := Distance + SkDistance(P0, P1);
  if Result > Distance then
    AddSegment(Result, PtIndex, kMaxTValue, kSkLine);
end;

function TSkPathMeasure.QuadSegments(P: PSkPoint; Distance: Single;
  MinT, MaxT, PtIndex, Depth: LongInt): Single;
var
  Halves: array[0..4] of TSkPoint;
  HalfT: LongInt;
begin
  { cut in two for as long as it can be seen to bend }
  if (Depth < kMaxRecursionDepth) and SpanBigEnough(MaxT - MinT) and
    TooFar(P[1].X * Single(0.5) - Single((P[0].X + P[2].X) * Single(0.5)) * Single(0.5),
      P[1].Y * Single(0.5) - Single((P[0].Y + P[2].Y) * Single(0.5)) * Single(0.5), FTolerance) then
  begin
    HalfT := (MinT + MaxT) shr 1;
    SkChopQuadAtHalf(P, @Halves[0]);
    Distance := QuadSegments(@Halves[0], Distance, MinT, HalfT, PtIndex, Depth + 1);
    Exit(QuadSegments(@Halves[2], Distance, HalfT, MaxT, PtIndex, Depth + 1));
  end;
  { straight enough to be measured as a line }
  Result := Distance + SkDistance(P[0], P[2]);
  if Result > Distance then
    AddSegment(Result, PtIndex, MaxT, kSkQuad);
end;

function TSkPathMeasure.ConicSegments(const C: TSkConic; Distance: Single; MinT: LongInt;
  const MinPt: TSkPoint; MaxT: LongInt; const MaxPt: TSkPoint; PtIndex, Depth: LongInt): Single;
var
  HalfT: LongInt;
  HalfPt, Off: TSkPoint;
begin
  { the point in the middle of the curve }
  HalfT := (MinT + MaxT) shr 1;
  HalfPt := C.EvalAt(TOf(HalfT));
  if not HalfPt.IsFinite then
    Exit(Distance);
  { how far it is from the middle of the line }
  Off := HalfPt - (MinPt + MaxPt) * Single(0.5);
  if (Depth < kMaxRecursionDepth) and SpanBigEnough(MaxT - MinT) and TooFar(Off.X, Off.Y, FTolerance) then
  begin
    Distance := ConicSegments(C, Distance, MinT, MinPt, HalfT, HalfPt, PtIndex, Depth + 1);
    Exit(ConicSegments(C, Distance, HalfT, HalfPt, MaxT, MaxPt, PtIndex, Depth + 1));
  end;
  Result := Distance + SkDistance(MinPt, MaxPt);
  if Result > Distance then
    AddSegment(Result, PtIndex, MaxT, kSkConic);
end;

function TSkPathMeasure.CubicSegments(P: PSkPoint; Distance: Single;
  MinT, MaxT, PtIndex, Depth: LongInt): Single;
const
  kThird: Single = 1 / 3;
  kTwoThirds: Single = 2 / 3;
var
  Halves: array[0..6] of TSkPoint;
  HalfT: LongInt;
begin
  { the points of a straight one would be at a third and at two thirds }
  if (Depth < kMaxRecursionDepth) and SpanBigEnough(MaxT - MinT) and
    (TooFar(Interp(P[0].X, P[3].X, kThird) - P[1].X, Interp(P[0].Y, P[3].Y, kThird) - P[1].Y,
      FTolerance) or
    TooFar(Interp(P[0].X, P[3].X, kTwoThirds) - P[2].X, Interp(P[0].Y, P[3].Y, kTwoThirds) - P[2].Y,
      FTolerance)) then
  begin
    HalfT := (MinT + MaxT) shr 1;
    SkChopCubicAtHalf(P, @Halves[0]);
    Distance := CubicSegments(@Halves[0], Distance, MinT, HalfT, PtIndex, Depth + 1);
    Exit(CubicSegments(@Halves[3], Distance, HalfT, MaxT, PtIndex, Depth + 1));
  end;
  Result := Distance + SkDistance(P[0], P[3]);
  if Result > Distance then
    AddSegment(Result, PtIndex, MaxT, kSkCubic);
end;

{ the next contour of the path; False when there is nothing to it }
function TSkPathMeasure.BuildSegments: Boolean;
var
  PtIndex, I: LongInt;
  Distance, Before: Single;
  Close: Boolean;
  C: TSkConic;
begin
  PtIndex := -1;
  Distance := 0;
  Close := FForceClosed;
  FSegmentCount := 0;
  FPointCount := 0;
  FHasContour := False;
  FLength := 0;
  FIsClosed := False;
  while True do
  begin
    { it was read with the contour before }
    if FHasMove then
      FHasMove := False
    else if not FIter.Next then
    begin
      FDone := True;
      Break;
    end
    else if (FIter.Verb = kSkMove) and (PtIndex >= 0) then
    begin
      { the next contour begins here }
      FHasMove := True;
      Break;
    end;
    Before := Distance;
    case FIter.Verb of
      kSkMove:
        begin
          Inc(PtIndex);
          AddPoint(FIter.Points[0]);
          Continue;
        end;
      kSkLine:
        Distance := LineSegment(FIter.Points[0], FIter.Points[1], Distance, PtIndex);
      kSkQuad:
        Distance := QuadSegments(FIter.Points, Distance, 0, kMaxTValue, PtIndex, 0);
      kSkConic:
        begin
          C.SetPts(FIter.Points, FIter.Weight);
          Distance := ConicSegments(C, Distance, 0, C.Pts[0], kMaxTValue, C.Pts[2], PtIndex, 0);
        end;
      kSkCubic:
        Distance := CubicSegments(FIter.Points, Distance, 0, kMaxTValue, PtIndex, 0);
      kSkClose:
        begin
          Close := True;
          Continue;
        end;
    end;
    { what has no length is not kept }
    if Distance > Before then
    begin
      if FIter.Verb = kSkConic then
      begin
        { the weight goes among the points }
        AddPoint(TSkPoint.Make(FIter.Weight, 0));
        Inc(PtIndex);
      end;
      for I := 1 to kSkPointsOfVerb[FIter.Verb] do
      begin
        AddPoint(FIter.Points[I]);
        Inc(PtIndex);
      end;
    end;
  end;
  { there is nothing to measure }
  if not SkIsFinite(Distance) or (FSegmentCount = 0) then
    Exit(False);
  if Close then
  begin
    { the line that closes it counts as well }
    Before := Distance;
    Distance := LineSegment(FPoints[PtIndex], FPoints[0], Distance, PtIndex);
    if Distance > Before then
      AddPoint(FPoints[0]);
  end;
  FLength := Distance;
  FIsClosed := Close;
  FHasContour := True;
  Result := True;
end;

procedure TSkPathMeasure.Init(const Path: TSkPath; ForceClosed: Boolean; ResScale: Single);
begin
  FPath := Path;
  FIter := FPath.Iter;
  FHasMove := False;
  FDone := not Path.IsFinite;
  { half a pixel, as large as it will be drawn }
  FTolerance := Single(0.5) * Single(Single(1) / ResScale);
  FForceClosed := ForceClosed;
  NextContour;
end;

function TSkPathMeasure.NextContour: Boolean;
begin
  FLength := 0;
  FIsClosed := False;
  FHasContour := False;
  while not FDone do
    if BuildSegments then
      Exit(True);
  Result := False;
end;

function TSkPathMeasure.DistanceToSegment(Distance: Single; out T: Single): LongInt;
var
  Lo, Hi, Mid: LongInt;
  StartT, StartD: Single;
begin
  Lo := 0;
  Hi := FSegmentCount - 1;
  { the first piece that does not end before Distance }
  while Lo < Hi do
  begin
    Mid := (Hi + Lo) shr 1;
    if FSegments[Mid].Distance < Distance then
      Lo := Mid + 1
    else
      Hi := Mid;
  end;
  if (FSegments[Hi].Distance < Distance) and (Hi < FSegmentCount - 1) then
    Inc(Hi);
  StartT := 0;
  StartD := 0;
  if Hi > 0 then
  begin
    StartD := FSegments[Hi - 1].Distance;
    { pieces of the same curve go on from each other }
    if FSegments[Hi - 1].PtIndex = FSegments[Hi].PtIndex then
      StartT := TOf(FSegments[Hi - 1].TValue);
  end;
  { as far between the two T as Distance is between the two ends }
  T := StartT + (TOf(FSegments[Hi].TValue) - StartT) * (Distance - StartD) /
    (FSegments[Hi].Distance - StartD);
  Result := Hi;
end;

function TSkPathMeasure.PosAt(Segment: LongInt; T: Single): TSkPoint;
var
  P: PSkPoint;
  C: TSkConic;
begin
  P := @FPoints[FSegments[Segment].PtIndex];
  case FSegments[Segment].Kind of
    kSkLine:
      Result.SetXY(Interp(P[0].X, P[1].X, T), Interp(P[0].Y, P[1].Y, T));
    kSkQuad:
      Result := SkEvalQuadAt(P, T);
    kSkConic:
      begin
        { the weight is the second of its points }
        C.SetPts(P[0], P[2], P[3], P[1].X);
        Result := C.EvalAt(T);
      end;
  else
    SkEvalCubicAt(P, T, @Result, nil, nil);
  end;
end;

function TSkPathMeasure.TangentAt(Segment: LongInt; T: Single): TSkVector;
var
  P: PSkPoint;
  C: TSkConic;
begin
  P := @FPoints[FSegments[Segment].PtIndex];
  case FSegments[Segment].Kind of
    kSkLine:
      Result := P[1] - P[0];
    kSkQuad:
      Result := SkEvalQuadTangentAt(P, T);
    kSkConic:
      begin
        C.SetPts(P[0], P[2], P[3], P[1].X);
        Result := C.EvalTangentAt(T);
      end;
  else
    SkEvalCubicAt(P, T, nil, @Result, nil);
  end;
  Result.Normalize;
end;

function TSkPathMeasure.PosTan(Distance: Single; out Position, Tangent: TSkPoint): Boolean;
var
  T: Single;
  Segment: LongInt;
begin
  Position.SetXY(0, 0);
  Tangent.SetXY(0, 0);
  if not FHasContour or SkIsNaN(Distance) then
    Exit(False);
  { what lies beyond an end is taken as that end }
  Segment := DistanceToSegment(SkPin(Distance, 0, FLength), T);
  if SkIsNaN(T) then
    Exit(False);
  Position := PosAt(Segment, T);
  Tangent := TangentAt(Segment, T);
  Result := True;
end;

function TSkPathMeasure.MatrixAt(Distance: Single; out M: TSkMatrix): Boolean;
var
  Position, Tangent: TSkPoint;
begin
  Result := PosTan(Distance, Position, Tangent);
  if not Result then
    Exit;
  { the tangent has the length 1, so it is the cosine and the sine }
  M := TSkMatrix.SinCos(Tangent.Y, Tangent.X);
  M.PostTranslate(Position.X, Position.Y);
end;

procedure TSkPathMeasure.SegmentTo(Segment: LongInt; StartT, StopT: Single; var Dst: TSkPathBuilder);
var
  P, Part: PSkPoint;
  First, Second: array[0..6] of TSkPoint;
  C, Middle: TSkConic;
  Halves: array[0..1] of TSkConic;
  Last: TSkPoint;
begin
  if StartT = StopT then
  begin
    { a line that goes nowhere still has ends }
    if Dst.LastPoint(Last) then
      Dst.LineTo(Last);
    Exit;
  end;
  P := @FPoints[FSegments[Segment].PtIndex];
  case FSegments[Segment].Kind of
    kSkLine:
      if StopT = 1 then
        Dst.LineTo(P[1])
      else
        Dst.LineTo(PosAt(Segment, StopT));
    kSkQuad:
      begin
        Part := P;
        { what is before StartT is cut off }
        if StartT <> 0 then
        begin
          SkChopQuadAt(P, @First[0], StartT);
          Part := @First[2];
        end;
        if StopT <> 1 then
        begin
          { StopT has to count from the new start }
          if StartT <> 0 then
            StopT := (StopT - StartT) / (Single(1) - StartT);
          SkChopQuadAt(Part, @Second[0], StopT);
          Part := @Second[0];
        end;
        Dst.QuadTo(Part[1], Part[2]);
      end;
    kSkConic:
      begin
        C.SetPts(P[0], P[2], P[3], P[1].X);
        { all of it, its beginning, its end, or a part from the middle }
        if (StartT = 0) and (StopT = 1) then
          Dst.ConicTo(C.Pts[1], C.Pts[2], C.W)
        else if StartT = 0 then
        begin
          if C.ChopAt(StopT, @Halves[0]) then
            Dst.ConicTo(Halves[0].Pts[1], Halves[0].Pts[2], Halves[0].W);
        end
        else if StopT = 1 then
        begin
          if C.ChopAt(StartT, @Halves[0]) then
            Dst.ConicTo(Halves[1].Pts[1], Halves[1].Pts[2], Halves[1].W);
        end
        else
        begin
          C.ChopAt(StartT, StopT, Middle);
          Dst.ConicTo(Middle.Pts[1], Middle.Pts[2], Middle.W);
        end;
      end;
  else
    Part := P;
    { the same as for the curve with three points }
    if StartT <> 0 then
    begin
      SkChopCubicAt(P, @First[0], StartT);
      Part := @First[3];
    end;
    if StopT <> 1 then
    begin
      if StartT <> 0 then
        StopT := (StopT - StartT) / (Single(1) - StartT);
      SkChopCubicAt(Part, @Second[0], StopT);
      Part := @Second[0];
    end;
    Dst.CubicTo(Part[1], Part[2], Part[3]);
  end;
end;

function TSkPathMeasure.Segment(Start, Stop: Single; var Dst: TSkPathBuilder;
  StartWithMoveTo: Boolean): Boolean;
var
  First, Last, Index: LongInt;
  StartT, StopT: Single;
begin
  if not FHasContour then
    Exit(False);
  { no more than there is }
  if Start < 0 then
    Start := 0;
  if Stop > FLength then
    Stop := FLength;
  if not (Start <= Stop) then
    Exit(False);
  First := DistanceToSegment(Start, StartT);
  if not SkIsFinite(StartT) then
    Exit(False);
  Last := DistanceToSegment(Stop, StopT);
  if not SkIsFinite(StopT) then
    Exit(False);
  if StartWithMoveTo then
    Dst.MoveTo(PosAt(First, StartT));
  { all that is left of the curves before the last one }
  while FSegments[First].PtIndex < FSegments[Last].PtIndex do
  begin
    SegmentTo(First, StartT, 1, Dst);
    { on to the next line or curve }
    Index := FSegments[First].PtIndex;
    repeat
      Inc(First);
    until FSegments[First].PtIndex <> Index;
    StartT := 0;
  end;
  SegmentTo(First, StartT, StopT, Dst);
  Result := True;
end;

end.
