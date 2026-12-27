{ skia.stroke - the outline of a thick line. After include/core/SkStrokeRec.h and
  src/core/SkStroke.*, SkStrokerPriv.* and SkStrokeRec.cpp of the Skia that is in Chromium
  150. Copyright 2006-2008 The Android Open Source Project; 2012 Google Inc. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - SkStrokeRec, which says how thick a line is, and SkStroke, which works out its outline,
    are one record. }
unit skia.stroke;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix, skia.geometry, skia.rrect, skia.path, skia.scan_hair;

type
  TSkStrokeJoin = (kSkMiterJoin, kSkRoundJoin, kSkBevelJoin);

  TSkStrokeRec = record
    { less than 0: only filled. 0: as thin as can be }
    Width: Single;
    MiterLimit: Single;
    { how much larger it will be drawn }
    ResScale: Single;
    Cap: TSkStrokeCap;
    Join: TSkStrokeJoin;
    StrokeAndFill: Boolean;
    class function Fill: TSkStrokeRec; static;
    procedure SetFill; inline;
    function IsFill: Boolean; inline;
    function IsHairline: Boolean; inline;
    { False, and Dst as it was, when there is nothing to work out }
    function ApplyToPath(const Src: TSkPath; var Dst: TSkPathBuilder): Boolean;
    { how far it reaches beyond the line }
    function InflationRadius: Single;
  end;

const
  kSkDefaultMiter = 4;
  kSkSqrt2: Single = 1.41421356;

implementation

const
  kRoot2Over2: Single = 0.707106781;
  { how often a curve is halved at most }
  kCubicLimits: array[Boolean] of LongInt = (5 * 3, 24);
  kQuadLimit = 11 * 3;

type
  PSkPathBuilder = ^TSkPathBuilder;

  { a path with a line where a contour closes }
  TClosingIter = record
    Inner: TSkPathIter;
    MoveTo, Last: TSkPoint;
    ClosePending: Boolean;
    Points: array[0..3] of TSkPoint;
    Verb: TSkPathVerb;
    Weight: Single;
    procedure Init(const Src: TSkPath);
    function Next: Boolean;
  end;

  { a curve of three points beside a part of the line }
  TQuadConstruct = record
    Quad: array[0..2] of TSkPoint;
    TangentStart, TangentEnd: TSkVector;
    StartT, MidT, EndT: Single;
    StartSet, EndSet, OppositeTangents: Boolean;
    function Init(AStart, AEnd: Single): Boolean;
    function InitWithStart(const Parent: TQuadConstruct): Boolean;
    function InitWithEnd(const Parent: TQuadConstruct): Boolean;
  end;

  TStrokeSide = (kOuterSide, kInnerSide);
  TCurveResult = (kSplitResult, kDegenerateResult, kQuadResult);
  TReduction = (kPointReduction, kLineReduction, kQuadReduction, kDegenerateReduction,
    kDegenerate2Reduction, kDegenerate3Reduction);
  TAngleKind = (kNearly180, kSharpAngle, kShallowAngle, kNearlyLine);

  TPathStroker = class
  private
    FRadius, FInvMiterLimit, FResScale, FInvResScale, FInvResScaleSquared: Single;
    FFirstNormal, FPrevNormal, FFirstUnitNormal, FPrevUnitNormal: TSkVector;
    FFirstPt, FPrevPt, FFirstOuterPt: TSkPoint;
    FFirstOuterIndex, FSegmentCount: LongInt;
    FPrevIsLine, FCanIgnoreCenter: Boolean;
    FCap: TSkStrokeCap;
    FJoin: TSkStrokeJoin;
    FInner, FOuter, FCusper: TSkPathBuilder;
    FSide: TStrokeSide;
    FRecursionDepth: LongInt;
    FFoundTangents, FJoinCompleted: Boolean;
    { which of FOuter and FInner this side goes to }
    function Sink: PSkPathBuilder; inline;
    procedure AddJoin(const BeforeUnit, Pivot, AfterUnit: TSkPoint; CurrIsLine: Boolean);
    procedure AddCap(const Pivot, Normal, Stop: TSkPoint; ExtendLast: Boolean);
    function PreJoinTo(const P: TSkPoint; out Normal, UnitNormal: TSkVector; IsLine: Boolean): Boolean;
    procedure PostJoinTo(const P, Normal, UnitNormal: TSkPoint);
    procedure FinishContour(AClose, CurrIsLine: Boolean);
    procedure EndNormal(const Before, After, NormalAB, UnitAB: TSkPoint; out Normal, UnitNormal: TSkPoint);
    procedure CubicEndNormal(P: PSkPoint; const NormalAB, UnitAB: TSkPoint; out Normal, UnitNormal: TSkPoint);
    procedure StartSide(ASide: TStrokeSide; out Q: TQuadConstruct; StartT, EndT: Single);
    procedure SetRayPts(const TPt: TSkPoint; Along: TSkPoint; out OnPt, Tangent: TSkPoint);
    procedure ConicPerpRay(const C: TSkConic; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    procedure CubicPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    procedure QuadPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    procedure CubicQuadEnds(P: PSkPoint; var Q: TQuadConstruct);
    function IntersectRay(var Q: TQuadConstruct; SetControl: Boolean): TCurveResult;
    function PtInQuadBounds(Quad: PSkPoint; const P: TSkPoint): Boolean;
    function StrokeCloseEnough(const Ray0, Ray1: TSkPoint; const Q: TQuadConstruct): TCurveResult;
    function CompareQuadCubic(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
    function CompareQuadConic(const C: TSkConic; var Q: TQuadConstruct): TCurveResult;
    function CompareQuadQuad(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
    function CubicMidOnLine(P: PSkPoint; const Q: TQuadConstruct): Boolean;
    function CubicStroke(P: PSkPoint; var Q: TQuadConstruct): Boolean;
    procedure ConicStroke(const C: TSkConic; var Q: TQuadConstruct);
    procedure QuadStroke(P: PSkPoint; var Q: TQuadConstruct);
    { there and back along a line, with a round end where it turns }
    procedure LineWithTurns(Turns: PSkPoint; Count: LongInt; const Last: TSkPoint);
    procedure PlainLineTo(const P: TSkPoint);
  public
    constructor Create(const Rec: TSkStrokeRec; Radius: Single; CanIgnoreCenter: Boolean);
    procedure MoveTo(const P: TSkPoint);
    procedure LineTo(const P: TSkPoint; const Iter: TClosingIter);
    procedure QuadTo(const P1, P2: TSkPoint);
    procedure ConicTo(const P1, P2: TSkPoint; Weight: Single);
    procedure CubicTo(const P1, P2, P3: TSkPoint);
    function HasOnlyMoveTo: Boolean;
    function IsCurrentContourEmpty: Boolean;
  end;

{ TClosingIter }

procedure TClosingIter.Init(const Src: TSkPath);
begin
  Inner := Src.Iter;
  MoveTo.SetXY(0, 0);
  Last := MoveTo;
  ClosePending := False;
end;

function TClosingIter.Next: Boolean;
var
  Count: LongInt;
begin
  Result := True;
  if ClosePending then
  begin
    { the line was given out the last time, so now it really closes }
    ClosePending := False;
    Verb := kSkClose;
    Points[0] := MoveTo;
    Exit;
  end;
  if not Inner.Next then
    Exit(False);
  Verb := Inner.Verb;
  Weight := Inner.Weight;
  case Verb of
    kSkMove:
      begin
        MoveTo := Inner.Points[0];
        Points[0] := MoveTo;
        Last := MoveTo;
      end;
    kSkClose:
      { it doesn't end where it began, so a line goes there first }
      if Last <> MoveTo then
      begin
        Points[0] := Last;
        Points[1] := MoveTo;
        Last := MoveTo;
        ClosePending := True;
        Verb := kSkLine;
      end
      else
        Points[0] := MoveTo;
  else
    Count := kSkPointsOfVerb[Verb];
    Move(Inner.Points^, Points[0], (Count + 1) * SizeOf(TSkPoint));
    Last := Points[Count];
  end;
end;

{ whether anything but points on the spot follows in this contour }
function HasValidTangent(const Iter: TClosingIter): Boolean;
var
  Copy: TClosingIter;
  I: LongInt;
begin
  { a copy, so that the real one stays where it is }
  Copy := Iter;
  while Copy.Next do
  begin
    if Copy.Verb in [kSkMove, kSkClose] then
      Exit(False);
    for I := 1 to kSkPointsOfVerb[Copy.Verb] do
      if Copy.Points[0] <> Copy.Points[I] then
        Exit(True);
  end;
  Result := False;
end;

{ TQuadConstruct }

function TQuadConstruct.Init(AStart, AEnd: Single): Boolean;
begin
  StartT := AStart;
  { where it will be split if it has to be }
  MidT := (AStart + AEnd) * Single(0.5);
  EndT := AEnd;
  StartSet := False;
  EndSet := False;
  { too close together to be split again }
  Result := (StartT < MidT) and (MidT < EndT);
end;

function TQuadConstruct.InitWithStart(const Parent: TQuadConstruct): Boolean;
begin
  if not Init(Parent.StartT, Parent.MidT) then
    Exit(False);
  { it begins where the whole did }
  Quad[0] := Parent.Quad[0];
  TangentStart := Parent.TangentStart;
  StartSet := True;
  Result := True;
end;

function TQuadConstruct.InitWithEnd(const Parent: TQuadConstruct): Boolean;
begin
  if not Init(Parent.MidT, Parent.EndT) then
    Exit(False);
  { it ends where the whole did }
  Quad[2] := Parent.Quad[2];
  TangentEnd := Parent.TangentEnd;
  EndSet := True;
  Result := True;
end;

{ what a line, or a curve that is one, is like }

function IsDegenerate(const V: TSkVector): Boolean;
begin
  Result := not (SkIsFinite(V.X, V.Y) and not V.IsZero);
end;

function UnitToNormal(var UnitNormal: TSkVector; Radius: Single): TSkVector;
begin
  UnitNormal := UnitNormal.RotatedCCW;
  Result := UnitNormal * Radius;
end;

function PointToLine(const P, LineStart, LineEnd: TSkPoint): Single;
var
  Along, Ab0: TSkVector;
  T: Single;
begin
  Along := LineEnd - LineStart;
  Ab0 := P - LineStart;
  T := Along.Dot(Ab0) / Along.Dot(Along);
  { the nearest point is within the line, or it is one of its ends }
  if (T >= 0) and (T <= 1) then
    Result := SkDistanceToSqd(LineStart * (Single(1) - T) + LineEnd * T, P)
  else
    Result := SkDistanceToSqd(P, LineStart);
end;

function PointToTangentLine(const P, LineStart, Tangent: TSkPoint): Single;
var
  Ab0: TSkVector;
  T: Single;
begin
  Ab0 := P - LineStart;
  T := Tangent.Dot(Ab0) / Tangent.Dot(Tangent);
  if (T >= 0) and (T <= 1) then
    Result := SkDistanceToSqd(LineStart + Tangent * T, P)
  else
    Result := SkDistanceToSqd(P, LineStart);
end;

{ the two of the points that are furthest apart; the result is how far, along an axis }
function FurthestPair(P: PSkPoint; Count: LongInt; out Outer1, Outer2: LongInt): Single;
var
  I, J: LongInt;
  Diff: TSkVector;
  M: Single;
begin
  Result := -1;
  Outer1 := 0;
  Outer2 := 1;
  for I := 0 to Count - 2 do
    for J := I + 1 to Count - 1 do
    begin
      Diff := P[J] - P[I];
      M := SkMax(Abs(Diff.X), Abs(Diff.Y));
      if Result < M then
      begin
        Outer1 := I;
        Outer2 := J;
        Result := M;
      end;
    end;
end;

function CubicInLine(P: PSkPoint): Boolean;
var
  Most, Slop: Single;
  Outer1, Outer2, Mid1, Mid2: LongInt;
begin
  Most := FurthestPair(P, 4, Outer1, Outer2);
  { the two points that are not at the ends of the line }
  Mid1 := (1 + (2 shr Outer2)) shr Outer1;
  Mid2 := Outer1 xor Outer2 xor Mid1;
  Slop := Most * Most * Single(0.00001);
  Result := (PointToLine(P[Mid1], P[Outer1], P[Outer2]) <= Slop) and
    (PointToLine(P[Mid2], P[Outer1], P[Outer2]) <= Slop);
end;

function QuadInLine(P: PSkPoint): Boolean;
var
  Most, Slop: Single;
  Outer1, Outer2, Mid: LongInt;
begin
  Most := FurthestPair(P, 3, Outer1, Outer2);
  { the one that is left over }
  Mid := Outer1 xor Outer2 xor 3;
  Slop := Most * Most * Single(0.000005);
  Result := PointToLine(P[Mid], P[Outer1], P[Outer2]) <= Slop;
end;

{ Reduced has room for three points; Tangent is one that the line sets out for }
function CheckCubicLinear(P, Reduced: PSkPoint; out Tangent: TSkPoint): TReduction;
var
  AB, BC, CD: Boolean;
  T: array[0..2] of Single;
  I, Found: LongInt;
begin
  Tangent := P[1];
  AB := IsDegenerate(P[1] - P[0]);
  BC := IsDegenerate(P[2] - P[1]);
  CD := IsDegenerate(P[3] - P[2]);
  if AB and BC and CD then
    Exit(kPointReduction);
  { only one of the three parts goes anywhere }
  if Ord(AB) + Ord(BC) + Ord(CD) = 2 then
    Exit(kLineReduction);
  if not CubicInLine(P) then
  begin
    { the first control point is where it begins }
    if AB then
      Tangent := P[2];
    Exit(kQuadReduction);
  end;
  Found := 0;
  { where it turns back, somewhere along the line }
  for I := 0 to SkFindCubicMaxCurvature(P, @T[0]) - 1 do
  begin
    if (T[I] <= 0) or (T[I] >= 1) then
      Continue;
    SkEvalCubicAt(P, T[I], @Reduced[Found], nil, nil);
    if (Reduced[Found] <> P[0]) and (Reduced[Found] <> P[3]) then
      Inc(Found);
  end;
  if Found = 0 then
    Exit(kLineReduction);
  Result := TReduction(Ord(kQuadReduction) + Found);
end;

function CheckConicLinear(const C: TSkConic; out Reduced: TSkPoint): TReduction;
var
  AB, BC: Boolean;
  T: Single;
begin
  Reduced := C.Pts[0];
  AB := IsDegenerate(C.Pts[1] - C.Pts[0]);
  BC := IsDegenerate(C.Pts[2] - C.Pts[1]);
  if AB and BC then
    Exit(kPointReduction);
  if AB or BC then
    Exit(kLineReduction);
  { not in a line, so it is a real curve }
  if not QuadInLine(@C.Pts[0]) then
    Exit(kQuadReduction);
  { where it turns back }
  T := SkFindQuadMaxCurvature(@C.Pts[0]);
  if (T = 0) or SkIsNaN(T) then
    Exit(kLineReduction);
  Reduced := C.EvalAt(T);
  Result := kDegenerateReduction;
end;

function CheckQuadLinear(P: PSkPoint; out Reduced: TSkPoint): TReduction;
var
  AB, BC: Boolean;
  T: Single;
begin
  Reduced := P[0];
  AB := IsDegenerate(P[1] - P[0]);
  BC := IsDegenerate(P[2] - P[1]);
  if AB and BC then
    Exit(kPointReduction);
  if AB or BC then
    Exit(kLineReduction);
  if not QuadInLine(P) then
    Exit(kQuadReduction);
  T := SkFindQuadMaxCurvature(P);
  if (T = 0) or (T = 1) then
    Exit(kLineReduction);
  Reduced := SkEvalQuadAt(P, T);
  Result := kDegenerateReduction;
end;

function PointsWithinDist(const A, B: TSkPoint; Limit: Single): Boolean;
begin
  Result := SkDistanceToSqd(A, B) <= Single(Limit * Limit);
end;

function SharpAngle(P: PSkPoint): Boolean;
var
  Smaller, Larger, Swapped: TSkVector;
  SmallerLen, LargerLen: Single;
begin
  Smaller := P[1] - P[0];
  Larger := P[1] - P[2];
  SmallerLen := Smaller.LengthSqd;
  LargerLen := Larger.LengthSqd;
  { the shorter one first }
  if SmallerLen > LargerLen then
  begin
    Swapped := Smaller;
    Smaller := Larger;
    Larger := Swapped;
    LargerLen := SmallerLen;
  end;
  { as long as the other, so that only the direction counts }
  if not Smaller.SetLength(LargerLen) then
    Exit(False);
  Result := Smaller.Dot(Larger) > 0;
end;

function IntersectQuadRay(const Line0, Line1: TSkPoint; Quad: PSkPoint; Roots: PSingle): LongInt;
var
  Along: TSkVector;
  A, B, C: Single;
begin
  { how far each point is from the line, so that a root is where they meet }
  Along := Line1 - Line0;
  C := Along.Cross(Quad[0] - Line0);
  B := Along.Cross(Quad[1] - Line0);
  A := Along.Cross(Quad[2] - Line0);
  A := A + (C - Single(2) * B);
  B := B - C;
  Result := SkFindUnitQuadRoots(A, Single(2) * B, C, Roots);
end;

{ corners }

function IsClockwise(const Before, After: TSkVector): Boolean;
begin
  Result := Single(Before.X * After.Y) > Single(Before.Y * After.X);
end;

function AngleKindOf(Dot: Single): TAngleKind;
begin
  if Dot >= 0 then
  begin
    if SkNearlyZero(Single(1) - Dot) then
      Result := kNearlyLine
    else
      Result := kShallowAngle;
  end
  else if SkNearlyZero(Single(1) + Dot) then
    Result := kNearly180
  else
    Result := kSharpAngle;
end;

procedure InnerJoin(Inner: PSkPathBuilder; const Pivot, After: TSkPoint);
begin
  { through the middle, so that nothing is left out when the line is thick }
  Inner^.LineTo(Pivot);
  Inner^.LineTo(Pivot - After);
end;

procedure TPathStroker.AddJoin(const BeforeUnit, Pivot, AfterUnit: TSkPoint; CurrIsLine: Boolean);
var
  Outer, Inner, Swapped: PSkPathBuilder;
  Before, After, Mid: TSkVector;
  DotProd, SinHalfAngle: Single;
  Kind: TAngleKind;
  Clockwise, HasMiter: Boolean;
  Conics: array[0..kMaxConicsForArc - 1] of TSkConic;
  Dir: TSkPathDirection;
  Count, I: LongInt;
begin
  Outer := @FOuter;
  Inner := @FInner;
  Before := BeforeUnit;
  After := AfterUnit;
  { the outer side of the corner is on the left or on the right }
  Clockwise := IsClockwise(Before, After);
  DotProd := Before.Dot(After);
  Kind := AngleKindOf(DotProd);
  { nearly straight on, so there is no gap to fill }
  if (FJoin <> kSkBevelJoin) and (Kind = kNearlyLine) then
    Exit;
  if (FJoin = kSkMiterJoin) and (Kind = kNearly180) then
  begin
    { blunt, on the side where it is }
    After := After * FRadius;
    Outer^.LineTo(Pivot + After);
    InnerJoin(Inner, Pivot, After);
    Exit;
  end;
  { it turns the other way, so the sides change places }
  if not Clockwise then
  begin
    Swapped := Outer;
    Outer := Inner;
    Inner := Swapped;
    Before := -Before;
    After := -After;
  end;
  case FJoin of
    kSkBevelJoin:
      begin
        After := After * FRadius;
        Outer^.LineTo(Pivot + After);
        InnerJoin(Inner, Pivot, After);
      end;
    kSkRoundJoin:
      begin
        if Clockwise then
          Dir := kSkPathCW
        else
          Dir := kSkPathCCW;
        Count := TSkConic.BuildUnitArc(Before, After, Dir,
          TSkMatrix.ScaleTranslate(FRadius, FRadius, Pivot.X, Pivot.Y), @Conics[0]);
        if Count > 0 then
        begin
          for I := 0 to Count - 1 do
            Outer^.ConicTo(Conics[I].Pts[1], Conics[I].Pts[2], Conics[I].W);
          InnerJoin(Inner, Pivot, After * FRadius);
        end;
      end;
    kSkMiterJoin:
      begin
        HasMiter := True;
        if (DotProd = 0) and (FInvMiterLimit <= kRoot2Over2) then
          { a right angle, as rectangles have them }
          Mid := (Before + After) * FRadius
        else
        begin
          { how far out the point would be, from the angle }
          SinHalfAngle := Sqrt(Single((Single(1) + DotProd) * Single(0.5)));
          { too long, so the corner is cut off }
          if SinHalfAngle < FInvMiterLimit then
          begin
            HasMiter := False;
            CurrIsLine := False;
          end
          else
          begin
            if Kind = kSharpAngle then
            begin
              Mid.SetXY(After.Y - Before.Y, Before.X - After.X);
              if not Clockwise then
                Mid := -Mid;
            end
            else
              Mid := Before + After;
            { as far out as the two sides meet }
            Mid.SetLength(FRadius / SinHalfAngle);
          end;
        end;
        if HasMiter then
          { the last line gets longer, instead of adding one }
          if FPrevIsLine then
            Outer^.Points[Outer^.PointCount - 1] := Pivot + Mid
          else
            Outer^.LineTo(Pivot + Mid);
        After := After * FRadius;
        if not CurrIsLine then
          Outer^.LineTo(Pivot + After);
        InnerJoin(Inner, Pivot, After);
      end;
  end;
end;

procedure TPathStroker.AddCap(const Pivot, Normal, Stop: TSkPoint; ExtendLast: Boolean);
var
  Parallel, Center: TSkVector;
begin
  case FCap of
    kSkButtCap:
      FOuter.LineTo(Stop);
    kSkRoundCap:
      begin
        { two quarters of a circle }
        Center := Pivot + Normal.RotatedCW;
        FOuter.ConicTo(Center + Normal, Center, kRoot2Over2);
        FOuter.ConicTo(Center - Normal, Stop, kRoot2Over2);
      end;
    kSkSquareCap:
      begin
        Parallel := Normal.RotatedCW;
        { the last line gets longer, instead of adding one }
        if ExtendLast then
        begin
          FOuter.Points[FOuter.PointCount - 1] := Pivot + Normal + Parallel;
          FOuter.LineTo(Pivot - Normal + Parallel);
        end
        else
        begin
          FOuter.LineTo(Pivot + Normal + Parallel);
          FOuter.LineTo(Pivot - Normal + Parallel);
          FOuter.LineTo(Stop);
        end;
      end;
  end;
end;

{ TPathStroker }

constructor TPathStroker.Create(const Rec: TSkStrokeRec; Radius: Single; CanIgnoreCenter: Boolean);
begin
  FRadius := Radius;
  FResScale := Rec.ResScale;
  FCanIgnoreCenter := CanIgnoreCenter;
  FCap := Rec.Cap;
  FJoin := Rec.Join;
  if FJoin = kSkMiterJoin then
    { no corner is as short as this, so all are cut off }
    if Rec.MiterLimit <= 1 then
      FJoin := kSkBevelJoin
    else
      FInvMiterLimit := Single(1) / Rec.MiterLimit;
  FSegmentCount := -1;
  { how far off is still right, at the size it will be drawn in }
  FInvResScale := Single(1) / Single(Rec.ResScale * 4);
  FInvResScaleSquared := FInvResScale * FInvResScale;
end;

function TPathStroker.Sink: PSkPathBuilder;
begin
  if FSide = kOuterSide then
    Result := @FOuter
  else
    Result := @FInner;
end;

function TPathStroker.HasOnlyMoveTo: Boolean;
begin
  Result := FSegmentCount = 0;
end;

function TPathStroker.IsCurrentContourEmpty: Boolean;
begin
  Result := FInner.IsZeroLengthSincePoint(0) and FOuter.IsZeroLengthSincePoint(FFirstOuterIndex);
end;

function TPathStroker.PreJoinTo(const P: TSkPoint; out Normal, UnitNormal: TSkVector;
  IsLine: Boolean): Boolean;
begin
  if UnitNormal.SetNormalize((P.X - FPrevPt.X) * FResScale, (P.Y - FPrevPt.Y) * FResScale) then
    Normal := UnitToNormal(UnitNormal, FRadius)
  else
  begin
    if FCap = kSkButtCap then
      Exit(False);
    { square ends and round ones are drawn even of a line that goes nowhere }
    Normal.SetXY(FRadius, 0);
    UnitNormal.SetXY(1, 0);
  end;
  { the first part: there is no corner before it }
  if FSegmentCount = 0 then
  begin
    FFirstNormal := Normal;
    FFirstUnitNormal := UnitNormal;
    FFirstOuterPt := FPrevPt + Normal;
    FOuter.MoveTo(FFirstOuterPt);
    FInner.MoveTo(FPrevPt - Normal);
  end
  else
    AddJoin(FPrevUnitNormal, FPrevPt, UnitNormal, IsLine);
  FPrevIsLine := IsLine;
  Result := True;
end;

procedure TPathStroker.PostJoinTo(const P, Normal, UnitNormal: TSkPoint);
begin
  FJoinCompleted := True;
  FPrevPt := P;
  FPrevUnitNormal := UnitNormal;
  FPrevNormal := Normal;
  Inc(FSegmentCount);
end;

procedure TPathStroker.FinishContour(AClose, CurrIsLine: Boolean);
var
  Last: TSkPoint;
  Inside: TSkPath;
begin
  if FSegmentCount > 0 then
  begin
    if AClose then
    begin
      { the corner where it ends and begins }
      AddJoin(FPrevUnitNormal, FPrevPt, FFirstUnitNormal, CurrIsLine);
      FOuter.Close;
      if FCanIgnoreCenter then
      begin
        { with the sides one way round or the other, the larger one is the outline }
        Inside := FInner.Detach;
        if Inside.Bounds.Contains(FOuter.Snapshot.Bounds) then
        begin
          FOuter.Reset;
          FOuter.AddPath(Inside);
        end;
      end
      { the inner side goes round the other way, so that it leaves a hole }
      else if FInner.LastPoint(Last) then
      begin
        FOuter.MoveTo(Last);
        FOuter.ReversePathTo(FInner.Detach);
        FOuter.Close;
      end;
    end
    { one outline: out, round the end, back, and round the start }
    else if FInner.LastPoint(Last) then
    begin
      AddCap(FPrevPt, FPrevNormal, Last, CurrIsLine);
      FOuter.ReversePathTo(FInner.Detach);
      AddCap(FFirstPt, -FFirstNormal, FFirstOuterPt, FPrevIsLine);
      FOuter.Close;
    end;
    { the circles where the curves turn back sharply }
    if not FCusper.IsEmpty then
      FOuter.AddPath(FCusper.Detach);
  end;
  FInner.Reset;
  FSegmentCount := -1;
  FFirstOuterIndex := FOuter.PointCount;
end;

procedure TPathStroker.MoveTo(const P: TSkPoint);
begin
  if FSegmentCount > 0 then
    FinishContour(False, False);
  FSegmentCount := 0;
  FFirstPt := P;
  FPrevPt := P;
  FJoinCompleted := False;
end;

procedure TPathStroker.PlainLineTo(const P: TSkPoint);
var
  Normal, UnitNormal: TSkVector;
begin
  { too short to be seen }
  if SkPointsNearlyEqual(FPrevPt, P, kSkScalarNearlyZero * FInvResScale) and
    ((FCap = kSkButtCap) or FJoinCompleted) then
    Exit;
  if not PreJoinTo(P, Normal, UnitNormal, True) then
    Exit;
  FOuter.LineTo(P + Normal);
  FInner.LineTo(P - Normal);
  PostJoinTo(P, Normal, UnitNormal);
end;

procedure TPathStroker.LineTo(const P: TSkPoint; const Iter: TClosingIter);
begin
  { something longer will follow, so this one doesn't need an end }
  if (FCap <> kSkButtCap) and
    SkPointsNearlyEqual(FPrevPt, P, kSkScalarNearlyZero * FInvResScale) and HasValidTangent(Iter) then
    Exit;
  PlainLineTo(P);
end;

procedure TPathStroker.LineWithTurns(Turns: PSkPoint; Count: LongInt; const Last: TSkPoint);
var
  Saved: TSkStrokeJoin;
  I: LongInt;
begin
  PlainLineTo(Turns[0]);
  Saved := FJoin;
  { round where it turns, whatever was asked for }
  FJoin := kSkRoundJoin;
  for I := 1 to Count - 1 do
    PlainLineTo(Turns[I]);
  PlainLineTo(Last);
  FJoin := Saved;
end;

procedure TPathStroker.EndNormal(const Before, After, NormalAB, UnitAB: TSkPoint;
  out Normal, UnitNormal: TSkPoint);
var
  N, U: TSkPoint;
begin
  if U.SetNormalize((After.X - Before.X) * FResScale, (After.Y - Before.Y) * FResScale) then
    N := UnitToNormal(U, FRadius)
  else
  begin
    { no direction of its own, so it is the one before }
    N := NormalAB;
    U := UnitAB;
  end;
  Normal := N;
  UnitNormal := U;
end;

procedure TPathStroker.CubicEndNormal(P: PSkPoint; const NormalAB, UnitAB: TSkPoint;
  out Normal, UnitNormal: TSkPoint);
var
  AB, CD: TSkVector;
  FlatAB, FlatCD: Boolean;
begin
  Normal := NormalAB;
  UnitNormal := UnitAB;
  AB := P[1] - P[0];
  CD := P[3] - P[2];
  FlatAB := IsDegenerate(AB);
  FlatCD := IsDegenerate(CD);
  if FlatAB and FlatCD then
    Exit;
  { a control point on an end says nothing, so the other one is taken }
  if FlatAB then
    FlatAB := IsDegenerate(P[2] - P[0]);
  if FlatCD then
  begin
    CD := P[3] - P[1];
    FlatCD := IsDegenerate(CD);
  end;
  if FlatAB or FlatCD then
    Exit;
  if UnitNormal.SetNormalize(CD.X, CD.Y) then
    Normal := UnitToNormal(UnitNormal, FRadius);
end;

procedure TPathStroker.StartSide(ASide: TStrokeSide; out Q: TQuadConstruct; StartT, EndT: Single);
begin
  FSide := ASide;
  FFoundTangents := False;
  Q := Default(TQuadConstruct);
  Q.Init(StartT, EndT);
end;

procedure TPathStroker.SetRayPts(const TPt: TSkPoint; Along: TSkPoint; out OnPt, Tangent: TSkPoint);
var
  Flip: Single;
begin
  if not Along.SetLength(FRadius) then
    Along.SetXY(FRadius, 0);
  if FSide = kOuterSide then
    Flip := 1
  else
    Flip := -1;
  { to one side of the line, or to the other }
  OnPt.X := TPt.X + Flip * Along.Y;
  OnPt.Y := TPt.Y - Flip * Along.X;
  Tangent := Along;
end;

procedure TPathStroker.ConicPerpRay(const C: TSkConic; T: Single; out TPt, OnPt, Tangent: TSkPoint);
var
  Along: TSkVector;
begin
  TPt := C.EvalAt(T);
  Along := C.EvalTangentAt(T);
  { the curve stands still here, so its ends say where it goes }
  if Along.IsZero then
    Along := C.Pts[2] - C.Pts[0];
  SetRayPts(TPt, Along, OnPt, Tangent);
end;

procedure TPathStroker.CubicPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
var
  Along: TSkVector;
  Chopped: array[0..6] of TSkPoint;
  From: PSkPoint;
begin
  SkEvalCubicAt(P, T, @TPt, @Along, nil);
  if Along.IsZero then
  begin
    From := P;
    if SkNearlyZero(T) then
      Along := P[2] - P[0]
    else if SkNearlyZero(Single(1) - T) then
      Along := P[3] - P[1]
    else
    begin
      { a cusp: the end of the first part says where to }
      SkChopCubicAt(P, @Chopped[0], T);
      Along := Chopped[3] - Chopped[2];
      if Along.IsZero then
      begin
        Along := Chopped[3] - Chopped[1];
        From := @Chopped[0];
      end;
    end;
    if Along.IsZero then
      Along := From[3] - From[0];
  end;
  SetRayPts(TPt, Along, OnPt, Tangent);
end;

procedure TPathStroker.QuadPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
var
  Along: TSkVector;
begin
  TPt := SkEvalQuadAt(P, T);
  Along := SkEvalQuadTangentAt(P, T);
  if Along.IsZero then
    Along := P[2] - P[0];
  SetRayPts(TPt, Along, OnPt, Tangent);
end;

procedure TPathStroker.CubicQuadEnds(P: PSkPoint; var Q: TQuadConstruct);
var
  Unused: TSkPoint;
begin
  if not Q.StartSet then
  begin
    CubicPerpRay(P, Q.StartT, Unused, Q.Quad[0], Q.TangentStart);
    Q.StartSet := True;
  end;
  if not Q.EndSet then
  begin
    CubicPerpRay(P, Q.EndT, Unused, Q.Quad[2], Q.TangentEnd);
    Q.EndSet := True;
  end;
end;

{ where the tangents at the two ends meet }
function TPathStroker.IntersectRay(var Q: TQuadConstruct; SetControl: Boolean): TCurveResult;
var
  ALen, BLen, Ab0: TSkVector;
  Denom, NumerA, NumerB: Single;
begin
  ALen := Q.TangentStart;
  BLen := Q.TangentEnd;
  Denom := ALen.Cross(BLen);
  { they run side by side, so they never meet }
  if (Denom = 0) or not SkIsFinite(Denom) then
  begin
    Q.OppositeTangents := ALen.Dot(BLen) < 0;
    Exit(kDegenerateResult);
  end;
  Q.OppositeTangents := False;
  Ab0 := Q.Quad[0] - Q.Quad[2];
  NumerA := BLen.Cross(Ab0);
  NumerB := ALen.Cross(Ab0);
  if (NumerA >= 0) = (NumerB >= 0) then
  begin
    { the control point is beyond an end }
    if SkMax(PointToTangentLine(Q.Quad[0], Q.Quad[2], Q.TangentEnd),
      PointToTangentLine(Q.Quad[2], Q.Quad[0], Q.TangentStart)) <= FInvResScaleSquared then
      Result := kDegenerateResult
    else
      Result := kSplitResult;
    Exit;
  end;
  NumerA := NumerA / Denom;
  { not so large that taking 1 away changes nothing }
  if NumerA > Single(NumerA - 1) then
  begin
    if SetControl then
      Q.Quad[1] := Q.Quad[0] + Q.TangentStart * NumerA;
    Exit(kQuadResult);
  end;
  Q.OppositeTangents := ALen.Dot(BLen) < 0;
  Result := kDegenerateResult;
end;

function TPathStroker.PtInQuadBounds(Quad: PSkPoint; const P: TSkPoint): Boolean;
begin
  Result := not ((Single(P.X + FInvResScale) < SkMin(SkMin(Quad[0].X, Quad[1].X), Quad[2].X)) or
    (Single(P.X - FInvResScale) > SkMax(SkMax(Quad[0].X, Quad[1].X), Quad[2].X)) or
    (Single(P.Y + FInvResScale) < SkMin(SkMin(Quad[0].Y, Quad[1].Y), Quad[2].Y)) or
    (Single(P.Y - FInvResScale) > SkMax(SkMax(Quad[0].Y, Quad[1].Y), Quad[2].Y)));
end;

{ whether the curve is where it should be in the middle. Ray0 is the point it should go through,
  Ray1 the one on the line }
function TPathStroker.StrokeCloseEnough(const Ray0, Ray1: TSkPoint; const Q: TQuadConstruct): TCurveResult;
var
  Roots: array[0..1] of Single;
  OnQuad: TSkPoint;
  Error: Single;
begin
  Result := kSplitResult;
  if not PointsWithinDist(Ray0, SkEvalQuadAt(@Q.Quad[0], 0.5), FInvResScale) then
  begin
    { not even near the curve }
    if not PtInQuadBounds(@Q.Quad[0], Ray0) then
      Exit;
    if IntersectQuadRay(Ray0, Ray1, @Q.Quad[0], @Roots[0]) <> 1 then
      Exit;
    { not in the middle, but the curve goes through it at some other place }
    OnQuad := SkEvalQuadAt(@Q.Quad[0], Roots[0]);
    Error := FInvResScale * (Single(1) - Abs(Single(Roots[0] - Single(0.5))) * Single(2));
    if not PointsWithinDist(Ray0, OnQuad, Error) then
      Exit;
  end;
  { a curve that turns so sharply would not look right }
  if not SharpAngle(@Q.Quad[0]) then
    Result := kQuadResult;
end;

function TPathStroker.CompareQuadCubic(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
var
  OnLine, Beside, Unused: TSkPoint;
begin
  CubicQuadEnds(P, Q);
  Result := IntersectRay(Q, True);
  if Result <> kQuadResult then
    Exit;
  CubicPerpRay(P, Q.MidT, OnLine, Beside, Unused);
  Result := StrokeCloseEnough(Beside, OnLine, Q);
end;

function TPathStroker.CompareQuadConic(const C: TSkConic; var Q: TQuadConstruct): TCurveResult;
var
  OnLine, Beside, Unused: TSkPoint;
begin
  if not Q.StartSet then
  begin
    ConicPerpRay(C, Q.StartT, Unused, Q.Quad[0], Q.TangentStart);
    Q.StartSet := True;
  end;
  if not Q.EndSet then
  begin
    ConicPerpRay(C, Q.EndT, Unused, Q.Quad[2], Q.TangentEnd);
    Q.EndSet := True;
  end;
  Result := IntersectRay(Q, True);
  if Result <> kQuadResult then
    Exit;
  ConicPerpRay(C, Q.MidT, OnLine, Beside, Unused);
  Result := StrokeCloseEnough(Beside, OnLine, Q);
end;

function TPathStroker.CompareQuadQuad(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
var
  OnLine, Beside, Unused: TSkPoint;
begin
  if not Q.StartSet then
  begin
    QuadPerpRay(P, Q.StartT, Unused, Q.Quad[0], Q.TangentStart);
    Q.StartSet := True;
  end;
  if not Q.EndSet then
  begin
    QuadPerpRay(P, Q.EndT, Unused, Q.Quad[2], Q.TangentEnd);
    Q.EndSet := True;
  end;
  Result := IntersectRay(Q, True);
  if Result <> kQuadResult then
    Exit;
  QuadPerpRay(P, Q.MidT, OnLine, Beside, Unused);
  Result := StrokeCloseEnough(Beside, OnLine, Q);
end;

function TPathStroker.CubicMidOnLine(P: PSkPoint; const Q: TQuadConstruct): Boolean;
var
  OnLine, Beside, Unused: TSkPoint;
begin
  CubicPerpRay(P, Q.MidT, OnLine, Beside, Unused);
  Result := PointToLine(Beside, Q.Quad[0], Q.Quad[2]) < FInvResScaleSquared;
end;

{ the depth is not taken back where a limit was reached or a number was none, as in Skia }
function TPathStroker.CubicStroke(P: PSkPoint; var Q: TQuadConstruct): Boolean;
var
  Half: TQuadConstruct;
  R: TCurveResult;
begin
  Result := True;
  { the direction at both ends has to be found only once }
  if not FFoundTangents then
  begin
    CubicQuadEnds(P, Q);
    R := IntersectRay(Q, False);
    if R <> kQuadResult then
    begin
      if ((R = kDegenerateResult) or PointsWithinDist(Q.Quad[0], Q.Quad[2], FInvResScale)) and
        CubicMidOnLine(P, Q) then
      begin
        Sink^.LineTo(Q.Quad[2]);
        Exit;
      end;
    end
    else
      FFoundTangents := True;
  end;
  if FFoundTangents then
  begin
    R := CompareQuadCubic(P, Q);
    { near enough }
    if R = kQuadResult then
    begin
      Sink^.QuadTo(Q.Quad[1], Q.Quad[2]);
      Exit;
    end;
    { so flat that a line will do }
    if (R = kDegenerateResult) and not Q.OppositeTangents then
    begin
      Sink^.LineTo(Q.Quad[2]);
      Exit;
    end;
  end;
  if not Q.Quad[2].IsFinite then
    Exit(False);
  { not near enough, so both halves are done by themselves }
  Inc(FRecursionDepth);
  { this deep a line has to do }
  if FRecursionDepth > kCubicLimits[FFoundTangents] then
  begin
    Sink^.LineTo(Q.Quad[2]);
    Exit;
  end;
  Half := Default(TQuadConstruct);
  if not Half.InitWithStart(Q) then
  begin
    Sink^.LineTo(Q.Quad[2]);
    Dec(FRecursionDepth);
    Exit;
  end;
  if not CubicStroke(P, Half) then
    Exit(False);
  if not Half.InitWithEnd(Q) then
  begin
    Sink^.LineTo(Q.Quad[2]);
    Dec(FRecursionDepth);
    Exit;
  end;
  if not CubicStroke(P, Half) then
    Exit(False);
  Dec(FRecursionDepth);
end;

procedure TPathStroker.ConicStroke(const C: TSkConic; var Q: TQuadConstruct);
var
  Half: TQuadConstruct;
begin
  case CompareQuadConic(C, Q) of
    kQuadResult:
      Sink^.QuadTo(Q.Quad[1], Q.Quad[2]);
    kDegenerateResult:
      Sink^.LineTo(Q.Quad[2]);
    kSplitResult:
      begin
        { not near enough, so both halves are done by themselves }
        Inc(FRecursionDepth);
        if FRecursionDepth > kQuadLimit then
        begin
          Sink^.LineTo(Q.Quad[2]);
          Exit;
        end;
        Half := Default(TQuadConstruct);
        Half.InitWithStart(Q);
        ConicStroke(C, Half);
        Half.InitWithEnd(Q);
        ConicStroke(C, Half);
        Dec(FRecursionDepth);
      end;
  end;
end;

procedure TPathStroker.QuadStroke(P: PSkPoint; var Q: TQuadConstruct);
var
  Half: TQuadConstruct;
begin
  case CompareQuadQuad(P, Q) of
    kQuadResult:
      Sink^.QuadTo(Q.Quad[1], Q.Quad[2]);
    kDegenerateResult:
      Sink^.LineTo(Q.Quad[2]);
    kSplitResult:
      begin
        { not near enough, so both halves are done by themselves }
        Inc(FRecursionDepth);
        if FRecursionDepth > kQuadLimit then
        begin
          Sink^.LineTo(Q.Quad[2]);
          Exit;
        end;
        Half := Default(TQuadConstruct);
        Half.InitWithStart(Q);
        QuadStroke(P, Half);
        Half.InitWithEnd(Q);
        QuadStroke(P, Half);
        Dec(FRecursionDepth);
      end;
  end;
end;

procedure TPathStroker.ConicTo(const P1, P2: TSkPoint; Weight: Single);
var
  C: TSkConic;
  Reduced, NormalAB, UnitAB, NormalBC, UnitBC: TSkPoint;
  Q: TQuadConstruct;
begin
  C.SetPts(FPrevPt, P1, P2, Weight);
  case CheckConicLinear(C, Reduced) of
    kPointReduction, kLineReduction:
      PlainLineTo(P2);
    kDegenerateReduction:
      LineWithTurns(@Reduced, 1, P2);
  else
    if not PreJoinTo(P1, NormalAB, UnitAB, False) then
    begin
      PlainLineTo(P2);
      Exit;
    end;
    { first the one side, and then the other }
    StartSide(kOuterSide, Q, 0, 1);
    ConicStroke(C, Q);
    StartSide(kInnerSide, Q, 0, 1);
    ConicStroke(C, Q);
    EndNormal(P1, P2, NormalAB, UnitAB, NormalBC, UnitBC);
    PostJoinTo(P2, NormalBC, UnitBC);
  end;
end;

procedure TPathStroker.QuadTo(const P1, P2: TSkPoint);
var
  P: array[0..2] of TSkPoint;
  Reduced, NormalAB, UnitAB, NormalBC, UnitBC: TSkPoint;
  Q: TQuadConstruct;
begin
  P[0] := FPrevPt;
  P[1] := P1;
  P[2] := P2;
  case CheckQuadLinear(@P[0], Reduced) of
    kPointReduction, kLineReduction:
      PlainLineTo(P2);
    kDegenerateReduction:
      LineWithTurns(@Reduced, 1, P2);
  else
    if not PreJoinTo(P1, NormalAB, UnitAB, False) then
    begin
      PlainLineTo(P2);
      Exit;
    end;
    { first the one side, and then the other }
    StartSide(kOuterSide, Q, 0, 1);
    QuadStroke(@P[0], Q);
    StartSide(kInnerSide, Q, 0, 1);
    QuadStroke(@P[0], Q);
    EndNormal(P1, P2, NormalAB, UnitAB, NormalBC, UnitBC);
    PostJoinTo(P2, NormalBC, UnitBC);
  end;
end;

procedure TPathStroker.CubicTo(const P1, P2, P3: TSkPoint);
var
  P: array[0..3] of TSkPoint;
  Reduced: array[0..2] of TSkPoint;
  Tangent, NormalAB, UnitAB, NormalCD, UnitCD, Cusp: TSkPoint;
  Q: TQuadConstruct;
  Kind: TReduction;
  T: array[0..1] of Single;
  Count, I: LongInt;
  LastT, NextT, CuspT: Single;
begin
  P[0] := FPrevPt;
  P[1] := P1;
  P[2] := P2;
  P[3] := P3;
  Kind := CheckCubicLinear(@P[0], @Reduced[0], Tangent);
  case Kind of
    kPointReduction, kLineReduction:
      PlainLineTo(P3);
    kDegenerateReduction..kDegenerate3Reduction:
      LineWithTurns(@Reduced[0], Ord(Kind) - Ord(kQuadReduction), P3);
  else
    if not PreJoinTo(Tangent, NormalAB, UnitAB, False) then
    begin
      PlainLineTo(P3);
      Exit;
    end;
    { cut where it changes from left to right, as each part is simpler }
    Count := SkFindCubicInflections(@P[0], @T[0]);
    LastT := 0;
    for I := 0 to Count do
    begin
      if I < Count then
        NextT := T[I]
      else
        NextT := 1;
      StartSide(kOuterSide, Q, LastT, NextT);
      CubicStroke(@P[0], Q);
      StartSide(kInnerSide, Q, LastT, NextT);
      CubicStroke(@P[0], Q);
      LastT := NextT;
    end;
    CuspT := SkFindCubicCusp(@P[0]);
    { where it turns back sharply, a circle covers the gap }
    if CuspT > 0 then
    begin
      SkEvalCubicAt(@P[0], CuspT, @Cusp, nil, nil);
      FCusper.AddCircle(Cusp, FRadius);
    end;
    CubicEndNormal(@P[0], NormalAB, UnitAB, NormalCD, UnitCD);
    PostJoinTo(P3, NormalCD, UnitCD);
  end;
end;

{ rectangles }

function Opposite(Dir: TSkPathDirection): TSkPathDirection;
begin
  if Dir = kSkPathCW then
    Result := kSkPathCCW
  else
    Result := kSkPathCW;
end;

procedure AddBevel(var Dst: TSkPathBuilder; const R, Outer: TSkRect; Dir: TSkPathDirection);
var
  P: array[0..7] of TSkPoint;
  Swapped: TSkPoint;
  I: LongInt;
begin
  { eight points, as each corner is cut off }
  P[0].SetXY(R.Left, Outer.Top);
  P[1].SetXY(R.Right, Outer.Top);
  P[2].SetXY(Outer.Right, R.Top);
  P[3].SetXY(Outer.Right, R.Bottom);
  P[4].SetXY(R.Right, Outer.Bottom);
  P[5].SetXY(R.Left, Outer.Bottom);
  P[6].SetXY(Outer.Left, R.Bottom);
  P[7].SetXY(Outer.Left, R.Top);
  { the other way round }
  if Dir = kSkPathCCW then
    for I := 0 to 3 do
    begin
      Swapped := P[I];
      P[I] := P[7 - I];
      P[7 - I] := Swapped;
    end;
  Dst.AddPolygon(@P[0], 8, True);
end;

procedure StrokeRect(const Rec: TSkStrokeRec; const Src: TSkRect; Dir: TSkPathDirection;
  var Dst: TSkPathBuilder);
var
  Radius: Single;
  Sorted, Outer: TSkRect;
  Join: TSkStrokeJoin;
begin
  Dst.Reset;
  Radius := Rec.Width * Single(0.5);
  { mirrored once, so it goes the other way round }
  if (Src.Width < 0) xor (Src.Height < 0) then
    Dir := Opposite(Dir);
  Sorted := Src.MakeSorted;
  Outer := Sorted.MakeOutset(Radius, Radius);
  Join := Rec.Join;
  { a right angle needs more than this for a point }
  if (Join = kSkMiterJoin) and (Rec.MiterLimit < kSkSqrt2) then
    Join := kSkBevelJoin;
  case Join of
    kSkMiterJoin:
      Dst.AddRect(Outer, Dir);
    kSkBevelJoin:
      AddBevel(Dst, Sorted, Outer, Dir);
    kSkRoundJoin:
      Dst.AddRRect(TSkRRect.MakeRectXY(Outer, Radius, Radius), Dir);
  end;
  { the hole, which goes the other way round }
  if (Rec.Width < SkMin(Sorted.Width, Sorted.Height)) and not Rec.StrokeAndFill then
    Dst.AddRect(Sorted.MakeInset(Radius, Radius), Opposite(Dir));
end;

{ TSkStrokeRec }

class function TSkStrokeRec.Fill: TSkStrokeRec;
begin
  Result.Width := -1;
  Result.MiterLimit := kSkDefaultMiter;
  Result.ResScale := 1;
  Result.Cap := kSkButtCap;
  Result.Join := kSkMiterJoin;
  Result.StrokeAndFill := False;
end;

procedure TSkStrokeRec.SetFill;
begin
  Width := -1;
  StrokeAndFill := False;
end;

function TSkStrokeRec.IsFill: Boolean;
begin
  Result := Width < 0;
end;

function TSkStrokeRec.IsHairline: Boolean;
begin
  Result := Width = 0;
end;

function TSkStrokeRec.ApplyToPath(const Src: TSkPath; var Dst: TSkPathBuilder): Boolean;
var
  Stroker: TPathStroker;
  Iter: TClosingIter;
  R: TSkRect;
  Closed, IgnoreCenter, LastIsLine: Boolean;
  Dir: TSkPathDirection;
begin
  { too thin to have an outline, or only filled }
  if Width <= 0 then
    Exit(False);
  Result := True;
  if Src.IsRect(R, Closed, Dir) and Closed then
    StrokeRect(Self, R, Dir, Dst)
  else
  begin
    { with something convex the outer side is all that is needed }
    IgnoreCenter := StrokeAndFill and (Src.SegmentMask = kSkLineMask) and Src.IsLastContourClosed and
      Src.IsConvex;
    Stroker := TPathStroker.Create(Self, Width * Single(0.5), IgnoreCenter);
    Iter.Init(Src);
    LastIsLine := False;
    while Iter.Next do
      case Iter.Verb of
        kSkMove:
          Stroker.MoveTo(Iter.Points[0]);
        kSkLine:
          begin
            Stroker.LineTo(Iter.Points[1], Iter);
            LastIsLine := True;
          end;
        kSkQuad:
          begin
            Stroker.QuadTo(Iter.Points[1], Iter.Points[2]);
            LastIsLine := False;
          end;
        kSkConic:
          begin
            Stroker.ConicTo(Iter.Points[1], Iter.Points[2], Iter.Weight);
            LastIsLine := False;
          end;
        kSkCubic:
          begin
            Stroker.CubicTo(Iter.Points[1], Iter.Points[2], Iter.Points[3]);
            LastIsLine := False;
          end;
        kSkClose:
          { of a contour that goes nowhere the ends are drawn, if it has any }
          if (Cap <> kSkButtCap) and Stroker.HasOnlyMoveTo then
          begin
            Stroker.PlainLineTo(Stroker.FFirstPt);
            LastIsLine := True;
          end
          else if (Cap <> kSkButtCap) and Stroker.IsCurrentContourEmpty then
            LastIsLine := True
          else
            Stroker.FinishContour(True, LastIsLine);
      end;
    Stroker.FinishContour(False, LastIsLine);
    Dst := Stroker.FOuter;
    Stroker.Free;
    { the inside is added, in the same direction as the line }
    if StrokeAndFill and not IgnoreCenter then
      if Src.FirstDirection = kSkFirstCCW then
        Dst.ReverseAddPath(Src)
      else
        Dst.AddPath(Src);
  end;
  { the inside and the outside change places again }
  if Src.IsInverse then
    Dst.FillType := SkToggleInverse(Dst.FillType);
end;

function TSkStrokeRec.InflationRadius: Single;
var
  Multiplier: Single;
begin
  if Width < 0 then
    Exit(0);
  if Width = 0 then
    Exit(1);
  Multiplier := 1;
  if Join = kSkMiterJoin then
    { a point reaches out further than half of the width }
    Multiplier := SkMax(Multiplier, MiterLimit);
  if Cap = kSkSquareCap then
    { the corner of a square end }
    Multiplier := SkMax(Multiplier, kSkSqrt2);
  Result := Width / Single(2) * Multiplier;
end;

end.
