{ skia.stroke - the outline of a thick line. After include/core/SkStrokeRec.h and
  src/core/SkStroke.*, SkStrokerPriv.* and SkStrokeRec.cpp of the Skia that is in Chromium
  150. Copyright 2006-2008 The Android Open Source Project; 2012 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - SkStrokeRec, which says how thick a line is, and SkStroke, which works out its outline,
    are one record. }
unit skia.stroke;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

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
    { its points }
    Quad: array[0..2] of TSkPoint;
    { the directions at both ends }
    TangentStart, TangentEnd: TSkVector;
    { the part of the line that it stands for }
    StartT, MidT, EndT: Single;
    { what is known of it so far }
    StartSet, EndSet, OppositeTangents: Boolean;
    function Init(AStart, AEnd: Single): Boolean;
    { the first half of Parent, and then the second }
    function InitWithStart(const Parent: TQuadConstruct): Boolean;
    function InitWithEnd(const Parent: TQuadConstruct): Boolean;
  end;

  { the two sides of the line }
  TStrokeSide = (kOuterSide, kInnerSide);
  { cut again, take a line, or take the curve }
  TCurveResult = (kSplitResult, kDegenerateResult, kQuadResult);
  { what a curve really is }
  TReduction = (kPointReduction, kLineReduction, kQuadReduction, kDegenerateReduction,
    kDegenerate2Reduction, kDegenerate3Reduction);
  { how sharp a corner is }
  TAngleKind = (kNearly180, kSharpAngle, kShallowAngle, kNearlyLine);

  { goes along a path and draws both of its sides }
  TPathStroker = class
  private
    { half of the width, and how exact it has to be }
    FRadius, FInvMiterLimit, FResScale, FInvResScale, FInvResScaleSquared: Single;
    { at a right angle to the line, as long as the radius or as 1 }
    FFirstNormal, FPrevNormal, FFirstUnitNormal, FPrevUnitNormal: TSkVector;
    { where the contour began, and where it is now }
    FFirstPt, FPrevPt, FFirstOuterPt: TSkPoint;
    FFirstOuterIndex, FSegmentCount: LongInt;
    FPrevIsLine, FCanIgnoreCenter: Boolean;
    { the ends and the corners }
    FCap: TSkStrokeCap;
    FJoin: TSkStrokeJoin;
    { the two sides, and the circles at sharp turns }
    FInner, FOuter, FCusper: TSkPathBuilder;
    FSide: TStrokeSide;
    { how often a curve was halved }
    FRecursionDepth: LongInt;
    FFoundTangents, FJoinCompleted: Boolean;
    { which of FOuter and FInner this side goes to }
    function Sink: PSkPathBuilder; inline;
    { the corner between two parts }
    procedure AddJoin(const BeforeUnit, Pivot, AfterUnit: TSkPoint; CurrIsLine: Boolean);
    { the end of an open line }
    procedure AddCap(const Pivot, Normal, Stop: TSkPoint; ExtendLast: Boolean);
    { what comes before a line or a curve, and what comes after it }
    function PreJoinTo(const P: TSkPoint; out Normal, UnitNormal: TSkVector; IsLine: Boolean): Boolean;
    procedure PostJoinTo(const P, Normal, UnitNormal: TSkPoint);
    { joins the two sides }
    procedure FinishContour(AClose, CurrIsLine: Boolean);
    { the direction at the end of a curve }
    procedure EndNormal(const Before, After, NormalAB, UnitAB: TSkPoint; out Normal, UnitNormal: TSkPoint);
    procedure CubicEndNormal(P: PSkPoint; const NormalAB, UnitAB: TSkPoint; out Normal, UnitNormal: TSkPoint);
    { begins one side of a curve }
    procedure StartSide(ASide: TStrokeSide; out Q: TQuadConstruct; StartT, EndT: Single);
    { the point beside the line, and the direction there }
    procedure SetRayPts(const TPt: TSkPoint; Along: TSkPoint; out OnPt, Tangent: TSkPoint);
    procedure ConicPerpRay(const C: TSkConic; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    procedure CubicPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    procedure QuadPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
    { fills in the ends }
    procedure CubicQuadEnds(P: PSkPoint; var Q: TQuadConstruct);
    { the point where the directions at both ends meet }
    function IntersectRay(var Q: TQuadConstruct; SetControl: Boolean): TCurveResult;
    function PtInQuadBounds(Quad: PSkPoint; const P: TSkPoint): Boolean;
    { is the curve near enough? }
    function StrokeCloseEnough(const Ray0, Ray1: TSkPoint; const Q: TQuadConstruct): TCurveResult;
    function CompareQuadCubic(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
    function CompareQuadConic(const C: TSkConic; var Q: TQuadConstruct): TCurveResult;
    function CompareQuadQuad(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
    { a line will do }
    function CubicMidOnLine(P: PSkPoint; const Q: TQuadConstruct): Boolean;
    { one side of a curve, in as many pieces as needed }
    function CubicStroke(P: PSkPoint; var Q: TQuadConstruct): Boolean;
    procedure ConicStroke(const C: TSkConic; var Q: TQuadConstruct);
    procedure QuadStroke(P: PSkPoint; var Q: TQuadConstruct);
    { there and back along a line, with a round end where it turns }
    procedure LineWithTurns(Turns: PSkPoint; Count: LongInt; const Last: TSkPoint);
    procedure PlainLineTo(const P: TSkPoint);
  public
    constructor Create(const Rec: TSkStrokeRec; Radius: Single; CanIgnoreCenter: Boolean);
    { the same calls as a path has }
    procedure MoveTo(const P: TSkPoint);
    procedure LineTo(const P: TSkPoint; const Iter: TClosingIter);
    procedure QuadTo(const P1, P2: TSkPoint);
    procedure ConicTo(const P1, P2: TSkPoint; Weight: Single);
    procedure CubicTo(const P1, P2, P3: TSkPoint);
    { the contour has no line yet }
    function HasOnlyMoveTo: Boolean;
    { all of its lines have no length }
    function IsCurrentContourEmpty: Boolean;
  end;

{ TClosingIter }

{ the path with a line at each close }
procedure TClosingIter.Init(const Src: TSkPath);
begin
  Inner := Src.Iter;
  MoveTo.SetXY(0, 0);
  Last := MoveTo;
  ClosePending := False;
end;

function TClosingIter.Next: Boolean;
var
  { no more than four points }
  Count: LongInt;
begin
  Result := True;
  if ClosePending then
  begin
    { the line was given out the last time, so now it really closes }
    ClosePending := False;
    { the next one is the close itself }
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
        { where the contour begins }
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
        { the close comes the next time }
        Last := MoveTo;
        ClosePending := True;
        Verb := kSkLine;
      end
      else
        Points[0] := MoveTo;
  else
    Count := kSkPointsOfVerb[Verb];
    { with the last point before it }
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

{ True if it has no direction }
function IsDegenerate(const V: TSkVector): Boolean;
begin
  Result := not (SkIsFinite(V.X, V.Y) and not V.IsZero);
end;

{ to the side, and as long as the radius }
function UnitToNormal(var UnitNormal: TSkVector; Radius: Single): TSkVector;
begin
  UnitNormal := UnitNormal.RotatedCCW;
  Result := UnitNormal * Radius;
end;

{ the square of the distance from a line }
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

{ the same with a direction instead of an end }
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
      { further apart than all pairs before }
      if Result < M then
      begin
        Outer1 := I;
        Outer2 := J;
        Result := M;
      end;
    end;
end;

{ True if a curve with four points is a line }
function CubicInLine(P: PSkPoint): Boolean;
var
  Most, Slop: Single;
  Outer1, Outer2, Mid1, Mid2: LongInt;
begin
  Most := FurthestPair(P, 4, Outer1, Outer2);
  { the two points that are not at the ends of the line }
  Mid1 := (1 + (2 shr Outer2)) shr Outer1;
  Mid2 := Outer1 xor Outer2 xor Mid1;
  { how far they may be off, for a line of this length }
  Slop := Most * Most * Single(0.00001);
  Result := (PointToLine(P[Mid1], P[Outer1], P[Outer2]) <= Slop) and
    (PointToLine(P[Mid2], P[Outer1], P[Outer2]) <= Slop);
end;

function QuadInLine(P: PSkPoint): Boolean;
var
  Most, Slop: Single;
  Outer1, Outer2, Mid: LongInt;
begin
  { with three points only one is in the middle }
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
  { which of its points are the same }
  AB := IsDegenerate(P[1] - P[0]);
  BC := IsDegenerate(P[2] - P[1]);
  CD := IsDegenerate(P[3] - P[2]);
  if AB and BC and CD then
    { all of them are the same }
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
      { not within the curve }
      Continue;
    SkEvalCubicAt(P, T[I], @Reduced[Found], nil, nil);
    { the ends are known already }
    if (Reduced[Found] <> P[0]) and (Reduced[Found] <> P[3]) then
      Inc(Found);
  end;
  if Found = 0 then
    Exit(kLineReduction);
  { how often it turns back }
  Result := TReduction(Ord(kQuadReduction) + Found);
end;

{ the same for a curve with a weight }
function CheckConicLinear(const C: TSkConic; out Reduced: TSkPoint): TReduction;
var
  AB, BC: Boolean;
  T: Single;
begin
  Reduced := C.Pts[0];
  AB := IsDegenerate(C.Pts[1] - C.Pts[0]);
  BC := IsDegenerate(C.Pts[2] - C.Pts[1]);
  { all three are the same }
  if AB and BC then
    Exit(kPointReduction);
  { only two points are left }
  if AB or BC then
    Exit(kLineReduction);
  { not in a line, so it is a real curve }
  if not QuadInLine(@C.Pts[0]) then
    Exit(kQuadReduction);
  { where it turns back }
  T := SkFindQuadMaxCurvature(@C.Pts[0]);
  if (T = 0) or SkIsNaN(T) then
    Exit(kLineReduction);
  { from there it goes back }
  Reduced := C.EvalAt(T);
  Result := kDegenerateReduction;
end;

{ and the same without a weight }
function CheckQuadLinear(P: PSkPoint; out Reduced: TSkPoint): TReduction;
var
  AB, BC: Boolean;
  T: Single;
begin
  Reduced := P[0];
  AB := IsDegenerate(P[1] - P[0]);
  BC := IsDegenerate(P[2] - P[1]);
  if AB and BC then
    { all three are the same }
    Exit(kPointReduction);
  if AB or BC then
    Exit(kLineReduction);
  if not QuadInLine(P) then
    Exit(kQuadReduction);
  T := SkFindQuadMaxCurvature(P);
  if (T = 0) or (T = 1) then
    Exit(kLineReduction);
  { from there it goes back }
  Reduced := SkEvalQuadAt(P, T);
  Result := kDegenerateReduction;
end;

{ without a root }
function PointsWithinDist(const A, B: TSkPoint; Limit: Single): Boolean;
begin
  Result := SkDistanceToSqd(A, B) <= Single(Limit * Limit);
end;

{ True if the curve turns back at its middle point }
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

{ which way it turns }
function IsClockwise(const Before, After: TSkVector): Boolean;
begin
  Result := Single(Before.X * After.Y) > Single(Before.Y * After.X);
end;

{ from the cosine of the angle }
function AngleKindOf(Dot: Single): TAngleKind;
begin
  if Dot >= 0 then
  begin
    { straight on }
    if SkNearlyZero(Single(1) - Dot) then
      Result := kNearlyLine
    else
      Result := kShallowAngle;
  end
  else if SkNearlyZero(Single(1) + Dot) then
    { straight back }
    Result := kNearly180
  else
    Result := kSharpAngle;
end;

{ the inner side of a corner }
procedure InnerJoin(Inner: PSkPathBuilder; const Pivot, After: TSkPoint);
begin
  { through the middle, so that nothing is left out when the line is thick }
  Inner^.LineTo(Pivot);
  Inner^.LineTo(Pivot - After);
end;

{ the outer side gets the shape of the corner }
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
  { the names are right if it turns clockwise }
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
    { so that the rest is the same for both }
    Before := -Before;
    After := -After;
  end;
  case FJoin of
    kSkBevelJoin:
      begin
        After := After * FRadius;
        { straight across }
        Outer^.LineTo(Pivot + After);
        InnerJoin(Inner, Pivot, After);
      end;
    kSkRoundJoin:
      begin
        if Clockwise then
          Dir := kSkPathCW
        else
          Dir := kSkPathCCW;
        { a part of a circle }
        Count := TSkConic.BuildUnitArc(Before, After, Dir,
          TSkMatrix.ScaleTranslate(FRadius, FRadius, Pivot.X, Pivot.Y), @Conics[0]);
        if Count > 0 then
        begin
          for I := 0 to Count - 1 do
            { one curve after the other }
            Outer^.ConicTo(Conics[I].Pts[1], Conics[I].Pts[2], Conics[I].W);
          InnerJoin(Inner, Pivot, After * FRadius);
        end;
      end;
    kSkMiterJoin:
      begin
        { a sharp corner, if it is not too long }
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
              { from the difference, as the sum would be nearly 0 }
              Mid.SetXY(After.Y - Before.Y, Before.X - After.X);
              if not Clockwise then
                Mid := -Mid;
            end
            else
              { through the middle of both }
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
          { on to the next line }
          Outer^.LineTo(Pivot + After);
        InnerJoin(Inner, Pivot, After);
      end;
  end;
end;

{ how a line ends }
procedure TPathStroker.AddCap(const Pivot, Normal, Stop: TSkPoint; ExtendLast: Boolean);
var
  Parallel, Center: TSkVector;
begin
  case FCap of
    kSkButtCap:
      { straight to the other side }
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
          { across, half the width further on }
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
  { to compare without a root }
  FInvResScaleSquared := FInvResScale * FInvResScale;
end;

{ the side that is drawn now }
function TPathStroker.Sink: PSkPathBuilder;
begin
  if FSide = kOuterSide then
    Result := @FOuter
  else
    Result := @FInner;
end;

{ nothing but a move }
function TPathStroker.HasOnlyMoveTo: Boolean;
begin
  Result := FSegmentCount = 0;
end;

{ no part of it has a length }
function TPathStroker.IsCurrentContourEmpty: Boolean;
begin
  Result := FInner.IsZeroLengthSincePoint(0) and FOuter.IsZeroLengthSincePoint(FFirstOuterIndex);
end;

{ False if there is no direction to go }
function TPathStroker.PreJoinTo(const P: TSkPoint; out Normal, UnitNormal: TSkVector;
  IsLine: Boolean): Boolean;
begin
  { the direction from here to P }
  if UnitNormal.SetNormalize((P.X - FPrevPt.X) * FResScale, (P.Y - FPrevPt.Y) * FResScale) then
    Normal := UnitToNormal(UnitNormal, FRadius)
  else
  begin
    if FCap = kSkButtCap then
      { without a cap a point is not to be seen }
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
    { each side begins on its own side of the line }
    FFirstOuterPt := FPrevPt + Normal;
    FOuter.MoveTo(FFirstOuterPt);
    FInner.MoveTo(FPrevPt - Normal);
  end
  else
    { a corner between this part and the last one }
    AddJoin(FPrevUnitNormal, FPrevPt, UnitNormal, IsLine);
  FPrevIsLine := IsLine;
  Result := True;
end;

{ ready for the next part }
procedure TPathStroker.PostJoinTo(const P, Normal, UnitNormal: TSkPoint);
begin
  FJoinCompleted := True;
  FPrevPt := P;
  FPrevUnitNormal := UnitNormal;
  FPrevNormal := Normal;
  { one part more }
  Inc(FSegmentCount);
end;

{ the end of a contour }
procedure TPathStroker.FinishContour(AClose, CurrIsLine: Boolean);
var
  Last: TSkPoint;
  Inside: TSkPath;
begin
  if FSegmentCount > 0 then
  begin
    { a closed one has no ends, but one corner more }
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
  { for the next contour }
  FInner.Reset;
  FSegmentCount := -1;
  FFirstOuterIndex := FOuter.PointCount;
end;

{ a new contour }
procedure TPathStroker.MoveTo(const P: TSkPoint);
begin
  if FSegmentCount > 0 then
    { the one before was left open }
    FinishContour(False, False);
  FSegmentCount := 0;
  FFirstPt := P;
  FPrevPt := P;
  FJoinCompleted := False;
end;

{ one line, with both of its sides }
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
  { to the first place where it turns }
  PlainLineTo(Turns[0]);
  Saved := FJoin;
  { round where it turns, whatever was asked for }
  FJoin := kSkRoundJoin;
  for I := 1 to Count - 1 do
    { from turn to turn }
    PlainLineTo(Turns[I]);
  PlainLineTo(Last);
  { as it was }
  FJoin := Saved;
end;

{ the direction at the end of a curve }
procedure TPathStroker.EndNormal(const Before, After, NormalAB, UnitAB: TSkPoint;
  out Normal, UnitNormal: TSkPoint);
var
  N, U: TSkPoint;
begin
  { from the last two points }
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

{ for four points it can be one of two }
procedure TPathStroker.CubicEndNormal(P: PSkPoint; const NormalAB, UnitAB: TSkPoint;
  out Normal, UnitNormal: TSkPoint);
var
  AB, CD: TSkVector;
  FlatAB, FlatCD: Boolean;
begin
  Normal := NormalAB;
  UnitNormal := UnitAB;
  { at the start and at the end }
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
  { to the side, at the end }
  if UnitNormal.SetNormalize(CD.X, CD.Y) then
    Normal := UnitToNormal(UnitNormal, FRadius);
end;

{ both sides are done one after the other }
procedure TPathStroker.StartSide(ASide: TStrokeSide; out Q: TQuadConstruct; StartT, EndT: Single);
begin
  FSide := ASide;
  FFoundTangents := False;
  Q := Default(TQuadConstruct);
  { the part of the curve that it is for }
  Q.Init(StartT, EndT);
end;

{ the curve beside the line at one place }
procedure TPathStroker.SetRayPts(const TPt: TSkPoint; Along: TSkPoint; out OnPt, Tangent: TSkPoint);
var
  Flip: Single;
begin
  if not Along.SetLength(FRadius) then
    { any direction is better than none }
    Along.SetXY(FRadius, 0);
  if FSide = kOuterSide then
    { which side of the line }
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

{ with four points there are more cases }
procedure TPathStroker.CubicPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
var
  Along: TSkVector;
  Chopped: array[0..6] of TSkPoint;
  From: PSkPoint;
begin
  { the place and the direction }
  SkEvalCubicAt(P, T, @TPt, @Along, nil);
  if Along.IsZero then
  begin
    From := P;
    { the point beside the start is the start itself }
    if SkNearlyZero(T) then
      Along := P[2] - P[0]
    else if SkNearlyZero(Single(1) - T) then
      { the same at the end }
      Along := P[3] - P[1]
    else
    begin
      { a cusp: the end of the first part says where to }
      SkChopCubicAt(P, @Chopped[0], T);
      Along := Chopped[3] - Chopped[2];
      if Along.IsZero then
      begin
        { the two points are the same, so one further back }
        Along := Chopped[3] - Chopped[1];
        From := @Chopped[0];
      end;
    end;
    if Along.IsZero then
      { the last resort }
      Along := From[3] - From[0];
  end;
  SetRayPts(TPt, Along, OnPt, Tangent);
end;

{ with three points }
procedure TPathStroker.QuadPerpRay(P: PSkPoint; T: Single; out TPt, OnPt, Tangent: TSkPoint);
var
  Along: TSkVector;
begin
  TPt := SkEvalQuadAt(P, T);
  Along := SkEvalQuadTangentAt(P, T);
  { the point in the middle lies on an end }
  if Along.IsZero then
    Along := P[2] - P[0];
  SetRayPts(TPt, Along, OnPt, Tangent);
end;

{ the ends of the curve beside the line }
procedure TPathStroker.CubicQuadEnds(P: PSkPoint; var Q: TQuadConstruct);
var
  Unused: TSkPoint;
begin
  if not Q.StartSet then
  begin
    { only once, as neighbours share them }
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
      { the point in the middle of the curve }
      Q.Quad[1] := Q.Quad[0] + Q.TangentStart * NumerA;
    Exit(kQuadResult);
  end;
  { they go away from each other }
  Q.OppositeTangents := ALen.Dot(BLen) < 0;
  Result := kDegenerateResult;
end;

{ a quick test, before the exact one }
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

{ the ends, the middle point, and then the test }
function TPathStroker.CompareQuadCubic(P: PSkPoint; var Q: TQuadConstruct): TCurveResult;
var
  OnLine, Beside, Unused: TSkPoint;
begin
  CubicQuadEnds(P, Q);
  { without a middle point there is no curve }
  Result := IntersectRay(Q, True);
  if Result <> kQuadResult then
    Exit;
  { where the middle should be }
  CubicPerpRay(P, Q.MidT, OnLine, Beside, Unused);
  Result := StrokeCloseEnough(Beside, OnLine, Q);
end;

{ the same with a weight }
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

{ the same with three points }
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

{ would a line be as good? }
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
        { it is a line }
        Sink^.LineTo(Q.Quad[2]);
        Exit;
      end;
    end
    else
      { they are the same for all halves }
      FFoundTangents := True;
  end;
  if FFoundTangents then
  begin
    { is it near enough now? }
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
  { too short to be halved }
  if not Half.InitWithStart(Q) then
  begin
    Sink^.LineTo(Q.Quad[2]);
    Dec(FRecursionDepth);
    Exit;
  end;
  { the first half }
  if not CubicStroke(P, Half) then
    Exit(False);
  if not Half.InitWithEnd(Q) then
  begin
    Sink^.LineTo(Q.Quad[2]);
    Dec(FRecursionDepth);
    Exit;
  end;
  { and the second one }
  if not CubicStroke(P, Half) then
    Exit(False);
  { back at the level before }
  Dec(FRecursionDepth);
end;

{ one side of a curve with a weight }
procedure TPathStroker.ConicStroke(const C: TSkConic; var Q: TQuadConstruct);
var
  Half: TQuadConstruct;
begin
  { near enough, a line, or cut again }
  case CompareQuadConic(C, Q) of
    kQuadResult:
      Sink^.QuadTo(Q.Quad[1], Q.Quad[2]);
    kDegenerateResult:
      Sink^.LineTo(Q.Quad[2]);
    kSplitResult:
      begin
        { not near enough, so both halves are done by themselves }
        Inc(FRecursionDepth);
        { deep enough }
        if FRecursionDepth > kQuadLimit then
        begin
          Sink^.LineTo(Q.Quad[2]);
          Exit;
        end;
        Half := Default(TQuadConstruct);
        Half.InitWithStart(Q);
        { the first half }
        ConicStroke(C, Half);
        Half.InitWithEnd(Q);
        { and the second one }
        ConicStroke(C, Half);
        Dec(FRecursionDepth);
      end;
  end;
end;

{ one side of a curve with three points }
procedure TPathStroker.QuadStroke(P: PSkPoint; var Q: TQuadConstruct);
var
  Half: TQuadConstruct;
begin
  { the same three cases }
  case CompareQuadQuad(P, Q) of
    kQuadResult:
      Sink^.QuadTo(Q.Quad[1], Q.Quad[2]);
    kDegenerateResult:
      Sink^.LineTo(Q.Quad[2]);
    kSplitResult:
      begin
        { not near enough, so both halves are done by themselves }
        Inc(FRecursionDepth);
        { deep enough }
        if FRecursionDepth > kQuadLimit then
        begin
          Sink^.LineTo(Q.Quad[2]);
          Exit;
        end;
        Half := Default(TQuadConstruct);
        Half.InitWithStart(Q);
        { the first half }
        QuadStroke(P, Half);
        Half.InitWithEnd(Q);
        { and the second one }
        QuadStroke(P, Half);
        Dec(FRecursionDepth);
      end;
  end;
end;

{ both sides of a curve }
procedure TPathStroker.ConicTo(const P1, P2: TSkPoint; Weight: Single);
var
  C: TSkConic;
  Reduced, NormalAB, UnitAB, NormalBC, UnitBC: TSkPoint;
  Q: TQuadConstruct;
begin
  C.SetPts(FPrevPt, P1, P2, Weight);
  { it may be a line in truth }
  case CheckConicLinear(C, Reduced) of
    kPointReduction, kLineReduction:
      PlainLineTo(P2);
    kDegenerateReduction:
      { a line that turns back once }
      LineWithTurns(@Reduced, 1, P2);
  else
    { the corner before it }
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
    { where it goes at its end }
    EndNormal(P1, P2, NormalAB, UnitAB, NormalBC, UnitBC);
    PostJoinTo(P2, NormalBC, UnitBC);
  end;
end;

{ the same with three points }
procedure TPathStroker.QuadTo(const P1, P2: TSkPoint);
var
  P: array[0..2] of TSkPoint;
  Reduced, NormalAB, UnitAB, NormalBC, UnitBC: TSkPoint;
  Q: TQuadConstruct;
begin
  P[0] := FPrevPt;
  P[1] := P1;
  P[2] := P2;
  { it may be a line in truth }
  case CheckQuadLinear(@P[0], Reduced) of
    kPointReduction, kLineReduction:
      PlainLineTo(P2);
    kDegenerateReduction:
      LineWithTurns(@Reduced, 1, P2);
  else
    { the corner before it }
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
    { where it goes at its end }
    EndNormal(P1, P2, NormalAB, UnitAB, NormalBC, UnitBC);
    PostJoinTo(P2, NormalBC, UnitBC);
  end;
end;

{ the same with four points }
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
  { it may be a line in truth }
  Kind := CheckCubicLinear(@P[0], @Reduced[0], Tangent);
  case Kind of
    kPointReduction, kLineReduction:
      PlainLineTo(P3);
    kDegenerateReduction..kDegenerate3Reduction:
      { a line that turns up to three times }
      LineWithTurns(@Reduced[0], Ord(Kind) - Ord(kQuadReduction), P3);
  else
    { the corner before it }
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
      { the next cut, or the end }
      if I < Count then
        NextT := T[I]
      else
        NextT := 1;
      StartSide(kOuterSide, Q, LastT, NextT);
      { one side of this part }
      CubicStroke(@P[0], Q);
      StartSide(kInnerSide, Q, LastT, NextT);
      { and the other side }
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

{ the other way round }
function Opposite(Dir: TSkPathDirection): TSkPathDirection;
begin
  if Dir = kSkPathCW then
    Result := kSkPathCCW
  else
    Result := kSkPathCW;
end;

{ a rectangle whose corners are cut off }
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
  { eight sides }
  Dst.AddPolygon(@P[0], 8, True);
end;

{ rectangles are so common that they have their own way }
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

{ no line at all }
class function TSkStrokeRec.Fill: TSkStrokeRec;
begin
  Result.Width := -1;
  Result.MiterLimit := kSkDefaultMiter;
  Result.ResScale := 1;
  Result.Cap := kSkButtCap;
  Result.Join := kSkMiterJoin;
  Result.StrokeAndFill := False;
end;

{ filled, whatever it was }
procedure TSkStrokeRec.SetFill;
begin
  Width := -1;
  StrokeAndFill := False;
end;

{ below 0 there is no line }
function TSkStrokeRec.IsFill: Boolean;
begin
  Result := Width < 0;
end;

{ 0 is the thinnest one }
function TSkStrokeRec.IsHairline: Boolean;
begin
  Result := Width = 0;
end;

{ the area that the line covers, as a path }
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
    { half of the width to each side }
    Stroker := TPathStroker.Create(Self, Width * Single(0.5), IgnoreCenter);
    { with a line at each close }
    Iter.Init(Src);
    LastIsLine := False;
    while Iter.Next do
      case Iter.Verb of
        kSkMove:
          { each part goes to the stroker }
          Stroker.MoveTo(Iter.Points[0]);
        kSkLine:
          begin
            Stroker.LineTo(Iter.Points[1], Iter);
            LastIsLine := True;
          end;
        kSkQuad:
          begin
            Stroker.QuadTo(Iter.Points[1], Iter.Points[2]);
            { the last part was a curve }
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
        { back to the start }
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
    { the last contour may be open }
    Stroker.FinishContour(False, LastIsLine);
    { all of it was collected there }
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

{ how far a line can reach beyond the path }
function TSkStrokeRec.InflationRadius: Single;
var
  Multiplier: Single;
begin
  { it is only filled }
  if Width < 0 then
    Exit(0);
  if Width = 0 then
    { the thinnest line has one pixel }
    Exit(1);
  { half of the width, if there are no sharp corners }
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
