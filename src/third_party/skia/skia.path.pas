{ skia.path - an outline of lines and curves, and what builds one. After
  include/core/SkPath.h, SkPathBuilder.h and SkPathIter.h and src/core/SkPath.cpp,
  SkPathBuilder.cpp, SkPathData.cpp, SkPathPriv.*, SkPathRaw.*, SkPathRawShapes.* and
  SkPathMakers.h of the Skia that is in Chromium 150. Copyright 2006 The Android Open Source
  Project; 2018-2025 Google LLC. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/skia.txt.

  What is different here:
  - a path is a record with its own arrays, which are never changed after it was made;
  - a path with a number in it that is none is empty, and `IsFinite` says that it is one;
  - whether a point is inside a path (hit testing), interpolation, arcs of SkArc, reading,
    writing and dumping are left out;
  - TSkPathRaw is a view of a path or a builder, good for as long as that one stays as it is. }
unit skia.path;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}
{$modeswitch nestedprocvars}

interface

uses base.content_hash, skia.rect, skia.matrix, skia.geometry, skia.rrect;

type
  { the verbs say what the points are for }
  TSkPathVerb = (kSkMove, kSkLine, kSkQuad, kSkConic, kSkCubic, kSkClose);
  PSkPathVerb = ^TSkPathVerb;
  { by turns, by odd and even, and the same for the outside }
  TSkPathFillType = (kSkWinding, kSkEvenOdd, kSkInverseWinding, kSkInverseEvenOdd);
  { which way it turns, if it always turns the same way }
  TSkPathConvexity = (kSkConvexDegenerate, kSkConvexCW, kSkConvexCCW, kSkConcave,
    kSkConvexityUnknown);
  { in which direction the first contour goes }
  TSkPathFirstDirection = (kSkFirstCW, kSkFirstCCW, kSkFirstUnknown);
  { shapes that are remembered, as they can be drawn faster }
  TSkPathShape = (kSkGeneralPath, kSkOvalPath, kSkRRectPath);
  { which of two arcs between the same points }
  TSkArcSize = (kSkSmallArc, kSkLargeArc);
  { a new contour, or a longer one }
  TSkAddPathMode = (kSkAppendPath, kSkExtendPath);

const
  { which kinds of line there are in a path: any of these }
  kSkLineMask = 1;
  kSkQuadMask = 2;
  kSkConicMask = 4;
  kSkCubicMask = 8;

  { points that belong to a verb, without the one before }
  kSkPointsOfVerb: array[TSkPathVerb] of Byte = (1, 1, 2, 2, 3, 0);

type
  TSkPathVerbArray = array of TSkPathVerb;
  TSkFloatArray = array of Single;

  { goes over the verbs. The points of a line or curve begin with the last one before it;
    those of a close are the line that closes }
  TSkPathIter = record
  private
    FPoints: PSkPoint;
    FVerb, FVerbsEnd: PSkPathVerb;
    FConic: PSingle;
    FClosing: array[0..1] of TSkPoint;
  public
    Points: PSkPoint;
    Verb: TSkPathVerb;
    Weight: Single;
    { a move at the end is left out }
    procedure Init(APoints: PSkPoint; AVerbs: PSkPathVerb; VerbCount: LongInt; AConics: PSingle);
    function Next: Boolean;
  end;

  { points, verbs and weights, which lie elsewhere }
  TSkPathRaw = record
    Points: PSkPoint;
    PointCount: LongInt;
    Verbs: PSkPathVerb;
    VerbCount: LongInt;
    Conics: PSingle;
    ConicCount: LongInt;
    Bounds: TSkRect;
    FillType: TSkPathFillType;
    Convexity: TSkPathConvexity;
    { which kinds of pieces it has, one bit for each }
    SegmentMask: Byte;
    class function Empty(AFillType: TSkPathFillType = kSkWinding): TSkPathRaw; static;
    function IsEmpty: Boolean; inline;
    function IsInverse: Boolean; inline;
    function IsConvex: Boolean; inline;
    function IsRect(out R: TSkRect): Boolean;
    { to go through it }
    function Iter: TSkPathIter;
  end;

  { the lines and curves only, every contour closed }
  TSkPathEdgeIter = record
  private
    FVerb, FVerbsEnd: PSkPathVerb;
    FPoint, FMoveTo: PSkPoint;
    FConic: PSingle;
    FScratch: array[0..1] of TSkPoint;
    FNeedsClose, FNextIsNew: Boolean;
    function CloseLine: Boolean;
  public
    { the line or curve that Next has found }
    Points: PSkPoint;
    Edge: TSkPathVerb;
    Weight: Single;
    IsNewContour: Boolean;
    { for the scan, which needs closed shapes }
    procedure Init(const Raw: TSkPathRaw);
    function Next: Boolean;
  end;

  PSkPath = ^TSkPath;
  { a path does not change any more }
  TSkPath = record
  private
    FPoints: TSkPointArray;
    FVerbs: TSkPathVerbArray;
    FConics: TSkFloatArray;
    FBounds: TSkRect;
    FConvexity: TSkPathConvexity;
    { one bit for each kind }
    FSegmentMask: Byte;
    FShape: TSkPathShape;
    FDirection: TSkPathDirection;
    FStart: Byte;
    { a number was too large, or no number at all }
    FFailed: Boolean;
    procedure SetupShape(AShape: TSkPathShape; ADirection: TSkPathDirection; AStart: LongInt);
  public
    { what counts as inside }
    FillType: TSkPathFillType;
    { soon to be thrown away, so not worth keeping }
    IsVolatile: Boolean;
    class operator Initialize(var P: TSkPath);
    class function Empty: TSkPath; static;
    procedure AddTo(var Hash: TContentHash);
    { the usual shapes }
    class function MakeRect(const R: TSkRect; Direction: TSkPathDirection = kSkPathCW;
      Start: LongInt = 0): TSkPath; static;
    class function MakeOval(const R: TSkRect; Direction: TSkPathDirection = kSkPathCW;
      Start: LongInt = 1): TSkPath; static;
    { Start -1: where Skia starts if it isn't told }
    class function MakeRRect(const R: TSkRRect; Direction: TSkPathDirection = kSkPathCW;
      Start: LongInt = -1): TSkPath; static;
    class function MakeLine(const A, B: TSkPoint): TSkPath; static;
    class function MakePolygon(Points: PSkPoint; Count: LongInt; Closed: Boolean): TSkPath; static;
    property Points: TSkPointArray read FPoints;
    property Verbs: TSkPathVerbArray read FVerbs;
    property ConicWeights: TSkFloatArray read FConics;
    { round all points, also those a curve only bends towards }
    property Bounds: TSkRect read FBounds;
    property SegmentMask: Byte read FSegmentMask;
    { round the shape itself }
    function TightBounds: TSkRect;
    function IsEmpty: Boolean; inline;
    function IsFinite: Boolean; inline;
    function IsInverse: Boolean; inline;
    procedure ToggleInverse;
    { looked for once, and then known }
    function Convexity: TSkPathConvexity;
    property KnownConvexity: TSkPathConvexity read FConvexity write FConvexity;
    function IsConvex: Boolean;
    { the direction of the first contour }
    function FirstDirection: TSkPathFirstDirection;
    function IsLine(out A, B: TSkPoint): Boolean;
    function IsRect(out R: TSkRect): Boolean; overload;
    function IsRect(out R: TSkRect; out Closed: Boolean; out Direction: TSkPathDirection): Boolean;
      overload;
    { True only if it was made as one }
    function IsOval(out R: TSkRect): Boolean;
    function IsRRect(out R: TSkRRect): Boolean;
    function IsLastContourClosed: Boolean;
    { a view for those who only read it }
    function Raw(ResolveConvexity: Boolean = False): TSkPathRaw;
    function Iter: TSkPathIter;
    { a new path }
    function Transform(const M: TSkMatrix): TSkPath;
    function Offset(DX, DY: Single): TSkPath;
  end;

  { puts a path together, verb by verb }
  TSkPathBuilder = record
  private
    FPoints: TSkPointArray;
    FVerbs: TSkPathVerbArray;
    FConics: TSkFloatArray;
    FPointCount, FVerbCount, FConicCount: LongInt;
    FSegmentMask: Byte;
    { where the contour began }
    FLastMove: LongInt;
    FShape: TSkPathShape;
    FDirection: TSkPathDirection;
    FStart: Byte;
    FConvexity: TSkPathConvexity;
    { may make the arrays longer }
    function GetPoint(Index: LongInt): TSkPoint; inline;
    procedure SetPoint(Index: LongInt; const P: TSkPoint);
    { a line needs a point to start from }
    procedure EnsureMove;
    procedure PushPoint(const P: TSkPoint); inline;
    procedure PushVerb(Verb: TSkPathVerb); inline;
    procedure PushConic(W: Single);
    { begins with a copy }
    procedure Assign(const Src: TSkPath);
    function Raw: TSkPathRaw;
  public
    FillType: TSkPathFillType;
    IsVolatile: Boolean;
    class operator Initialize(var B: TSkPathBuilder);
    procedure Reset;
    { makes room for so many more }
    procedure Reserve(ExtraPoints, ExtraVerbs, ExtraConics: LongInt);
    property PointCount: LongInt read FPointCount;
    property VerbCount: LongInt read FVerbCount;
    property Points[Index: LongInt]: TSkPoint read GetPoint write SetPoint;
    function IsEmpty: Boolean; inline;
    function IsFinite: Boolean;
    { where the pen is now }
    function LastPoint(out P: TSkPoint): Boolean;
    function LastVerb(out V: TSkPathVerb): Boolean;
    { True if all points since then are the same }
    function IsZeroLengthSincePoint(Start: LongInt): Boolean;
    { lifts the pen and puts it down there }
    procedure MoveTo(const P: TSkPoint); overload;
    procedure MoveTo(X, Y: Single); overload;
    { a straight line }
    procedure LineTo(const P: TSkPoint); overload;
    procedure LineTo(X, Y: Single); overload;
    { a curve with one point beside it }
    procedure QuadTo(const P1, P2: TSkPoint); overload;
    procedure QuadTo(X1, Y1, X2, Y2: Single); overload;
    { the same with a weight, for parts of circles }
    procedure ConicTo(const P1, P2: TSkPoint; W: Single);
    { a curve with two points beside it }
    procedure CubicTo(const P1, P2, P3: TSkPoint); overload;
    procedure CubicTo(X1, Y1, X2, Y2, X3, Y3: Single); overload;
    { back to where the contour began }
    procedure Close;
    { part of an oval; the angles in degrees }
    procedure ArcTo(const Oval: TSkRect; StartAngle, SweepAngle: Single; ForceMoveTo: Boolean); overload;
    { a round corner at P1, between the lines to it and from there to P2 }
    procedure ArcTo(const P1, P2: TSkPoint; Radius: Single); overload;
    { as SVG has them }
    procedure ArcTo(const Radii: TSkPoint; Angle: Single; Size: TSkArcSize; Sweep: TSkPathDirection;
      const EndPoint: TSkPoint); overload;
    { a part of an oval, as a new contour }
    procedure AddArc(const Oval: TSkRect; StartAngle, SweepAngle: Single);
    { whole shapes }
    procedure AddRaw(const Src: TSkPathRaw);
    procedure AddRect(const R: TSkRect; Direction: TSkPathDirection = kSkPathCW; Start: LongInt = 0);
    procedure AddOval(const R: TSkRect; Direction: TSkPathDirection = kSkPathCW; Start: LongInt = 1);
    procedure AddRRect(const R: TSkRRect; Direction: TSkPathDirection = kSkPathCW; Start: LongInt = -1);
    procedure AddCircle(const Center: TSkPoint; Radius: Single; Direction: TSkPathDirection = kSkPathCW);
    procedure AddPolygon(P: PSkPoint; Count: LongInt; Closed: Boolean);
    procedure AddPath(const Src: TSkPath; const M: TSkMatrix; Mode: TSkAddPathMode = kSkAppendPath); overload;
    procedure AddPath(const Src: TSkPath; DX: Single = 0; DY: Single = 0;
      Mode: TSkAddPathMode = kSkAppendPath); overload;
    { the last contour of Src backwards, to go on with }
    procedure ReversePathTo(const Src: TSkPath);
    procedure ReverseAddPath(const Src: TSkPath);
    procedure Offset(DX, DY: Single);
    procedure Transform(const M: TSkMatrix);
    function Snapshot: TSkPath; overload;
    function Snapshot(const M: TSkMatrix): TSkPath; overload;
    { the path, and the builder is empty again }
    function Detach: TSkPath; overload;
    function Detach(const M: TSkMatrix): TSkPath; overload;
  end;

function SkIsInverse(FillType: TSkPathFillType): Boolean; inline;
function SkIsEvenOdd(FillType: TSkPathFillType): Boolean; inline;
function SkToggleInverse(FillType: TSkPathFillType): TSkPathFillType; inline;
function SkIsConvex(C: TSkPathConvexity): Boolean; inline;
function SkComputeFirstDirection(const Raw: TSkPathRaw): TSkPathFirstDirection;
{ two rectangles, the second within the first }
function SkIsNestedFillRects(const Raw: TSkPathRaw; out Outer, Inner: TSkRect;
  out OuterDirection, InnerDirection: TSkPathDirection): Boolean;
{ what of the path is in front of the eye; False when that is all of it }
function SkPerspectiveClip(const Path: TSkPath; const M: TSkMatrix; out Clipped: TSkPath): Boolean;

implementation

uses Math, libm.singles, skia.edge_clipper;

const
  { the weight of a quarter of a circle }
  kRoot2Over2: Single = 0.707106781;
  kDirectionConvexity: array[TSkPathDirection] of TSkPathConvexity = (kSkConvexCW, kSkConvexCCW);
  kSegmentMasks: array[TSkPathVerb] of Byte = (0, kSkLineMask, kSkQuadMask, kSkConicMask,
    kSkCubicMask, 0);

{ all but the shape is filled }
function SkIsInverse(FillType: TSkPathFillType): Boolean;
begin
  Result := FillType >= kSkInverseWinding;
end;

{ by odd and even, not by turns }
function SkIsEvenOdd(FillType: TSkPathFillType): Boolean;
begin
  Result := Odd(Ord(FillType));
end;

function SkToggleInverse(FillType: TSkPathFillType): TSkPathFillType;
begin
  Result := TSkPathFillType(Ord(FillType) xor 2);
end;

{ convex shapes can be drawn faster }
function SkIsConvex(C: TSkPathConvexity): Boolean;
begin
  Result := C <= kSkConvexCCW;
end;

{ ---- going over a path ------------------------------------------------------------- }

procedure TSkPathIter.Init(APoints: PSkPoint; AVerbs: PSkPathVerb; VerbCount: LongInt; AConics: PSingle);
begin
  FPoints := APoints;
  FVerb := AVerbs;
  FVerbsEnd := AVerbs + VerbCount;
  FConic := AConics;
  { a move at the end draws nothing }
  if (VerbCount > 0) and (FVerbsEnd[-1] = kSkMove) then
    Dec(FVerbsEnd);
end;

{ the next verb and its points }
function TSkPathIter.Next: Boolean;
begin
  if FVerb >= FVerbsEnd then
    Exit(False);
  { what the points mean depends on it }
  Verb := FVerb^;
  Inc(FVerb);
  { only curves with a weight have one }
  Weight := -1;
  case Verb of
    kSkMove:
      begin
        { kept for the close that may follow }
        FClosing[1] := FPoints^;
        Points := FPoints;
        Inc(FPoints);
        Exit(True);
      end;
    kSkClose:
      begin
        { from the last point back to the first }
        FClosing[0] := FPoints[-1];
        Points := @FClosing[0];
        Exit(True);
      end;
    kSkConic:
      begin
        Weight := FConic^;
        Inc(FConic);
      end;
  end;
  { the last point before it is the first one here }
  Points := FPoints - 1;
  Inc(FPoints, kSkPointsOfVerb[Verb]);
  Result := True;
end;

{ each contour will be closed }
procedure TSkPathEdgeIter.Init(const Raw: TSkPathRaw);
begin
  FPoint := Raw.Points;
  FMoveTo := Raw.Points;
  FVerb := Raw.Verbs;
  FVerbsEnd := Raw.Verbs + Raw.VerbCount;
  FConic := Raw.Conics;
  FNeedsClose := False;
  FNextIsNew := False;
end;

{ the line back to the start }
function TSkPathEdgeIter.CloseLine: Boolean;
begin
  FScratch[0] := FPoint[-1];
  FScratch[1] := FMoveTo^;
  FNeedsClose := False;
  FNextIsNew := True;
  Points := @FScratch[0];
  Edge := kSkLine;
  IsNewContour := False;
  Result := True;
end;

function TSkPathEdgeIter.Next: Boolean;
var
  V: TSkPathVerb;
begin
  { until there is an edge to give }
  while FVerb < FVerbsEnd do
  begin
    V := FVerb^;
    Inc(FVerb);
    case V of
      kSkMove:
        begin
          { the contour before was left open }
          Result := FNeedsClose;
          if Result then
            CloseLine;
          FMoveTo := FPoint;
          Inc(FPoint);
          if Result then
            Exit;
          FNextIsNew := True;
        end;
      kSkClose:
        if FNeedsClose then
          Exit(CloseLine);
    else
      { the contour has something in it now }
      FNeedsClose := True;
      { begins with the last point before it }
      Points := FPoint - 1;
      Inc(FPoint, kSkPointsOfVerb[V]);
      { its weight lies elsewhere }
      if V = kSkConic then
      begin
        Weight := FConic^;
        Inc(FConic);
      end;
      IsNewContour := FNextIsNew;
      FNextIsNew := False;
      Edge := V;
      Exit(True);
    end;
  end;
  { the last contour may be open as well }
  Result := FNeedsClose and CloseLine;
end;

{ ---- rectangles -------------------------------------------------------------------- }

type
  TRectContour = record
    Rect: TSkRect;
    Closed: Boolean;
    Direction: TSkPathDirection;
    PointsConsumed, VerbsConsumed: LongInt;
  end;

function RectOf(const A, B: TSkPoint): TSkRect;
begin
  Result.SetLTRB(SkMin(A.X, B.X), SkMin(A.Y, B.Y), SkMax(A.X, B.X), SkMax(A.Y, B.Y));
end;

{ which way a line along an axis goes, 0 to 3; the opposite one differs by 2 }
function MakeDirection(const D: TSkVector): LongInt;
begin
  { along x or along y }
  Result := Ord(D.X <> 0);
  if (D.X > 0) or (D.Y > 0) then
    Result := Result or 2;
end;

{ just four corners }
function IsTrivialRect(P: PSkPoint; PointCount: LongInt; V: PSkPathVerb; VerbCount: LongInt;
  out C: TRectContour): Boolean;

  { at a right angle, and along the axes }
  function Orthogonal(const A, B: TSkVector): Boolean;
  begin
    Result := ((A.X = 0) <> (B.X = 0)) and ((A.Y = 0) <> (B.Y = 0));
  end;

var
  V0, V1, V2, V3: TSkVector;
begin
  { most rectangles are made like this }
  if (PointCount <> 4) or (VerbCount <> 5) or (V[0] <> kSkMove) or (V[1] <> kSkLine) or
    (V[2] <> kSkLine) or (V[3] <> kSkLine) or (V[4] <> kSkClose) then
    Exit(False);
  { the four sides }
  V0 := P[1] - P[0];
  V1 := P[2] - P[1];
  V2 := P[3] - P[2];
  V3 := P[0] - P[3];
  { each side along an axis, and at a right angle to the next }
  if ((V0.X = 0) = (V0.Y = 0)) or not (Orthogonal(V0, V1) and Orthogonal(V1, V2) and
    Orthogonal(V2, V3)) then
    Exit(False);
  C.Rect := TSkRect.MakeLTRB(P[0].X, P[0].Y, P[2].X, P[2].Y).MakeSorted;
  C.Closed := True;
  { which way the first corner turns }
  if SkCrossProduct(V0, V1) > 0 then
    C.Direction := kSkPathCW
  else
    C.Direction := kSkPathCCW;
  C.PointsConsumed := 4;
  C.VerbsConsumed := 5;
  Result := True;
end;

{ whether filling this contour gives a rectangle. Its sides can be of several lines, some may
  go back, and the last side may be missing. AllowPartial: more contours may follow }
function IsRectContour(PointsStart: PSkPoint; PointCount: LongInt; Verbs: PSkPathVerb;
  VerbCount: LongInt; SegmentMask: Byte; AllowPartial: Boolean; out C: TRectContour): Boolean;
var
  CurrVerb, Corners, NextDirection: LongInt;
  LineStart, LineEnd, FirstCorner, ThirdCorner, D: TSkPoint;
  FirstPoint, LastPoint, SavePoints, P: PSkPoint;
  Directions: array[0..4] of LongInt;
  ClosedOrMoved, AutoClose, InsertClose: Boolean;
  Verb: TSkPathVerb;
begin
  Result := False;
  { a rectangle has only lines }
  if (SegmentMask <> kSkLineMask) or (PointCount < 4) or (VerbCount < 4) then
    Exit;
  { the most common case }
  if IsTrivialRect(PointsStart, PointCount, Verbs, VerbCount, C) then
    Exit(True);
  CurrVerb := 0;
  Corners := 0;
  FirstPoint := nil;
  LastPoint := nil;
  SavePoints := nil;
  P := PointsStart;
  LineStart.SetXY(0, 0);
  FirstCorner.SetXY(0, 0);
  ThirdCorner.SetXY(0, 0);
  { no direction yet }
  FillChar(Directions, SizeOf(Directions), $FF);
  ClosedOrMoved := False;
  AutoClose := False;
  InsertClose := False;
  while (CurrVerb < VerbCount) and not (AllowPartial and AutoClose) do
  begin
    { a contour that was left open is closed first }
    if InsertClose then
      Verb := kSkClose
    else
      Verb := Verbs[CurrVerb];
    case Verb of
      kSkLine, kSkClose:
        begin
          if Verb = kSkClose then
          begin
            { the next contour would start here }
            SavePoints := P;
            AutoClose := True;
            InsertClose := False;
            LineEnd := FirstPoint^;
          end
          else
          begin
            { a side }
            LastPoint := P;
            LineEnd := P^;
            Inc(P);
          end;
          { which way it goes }
          D := LineEnd - LineStart;
          { the line has to go along an axis }
          if (D.X <> 0) and (D.Y <> 0) or not D.IsFinite then
            Exit;
          Inc(CurrVerb);
          { a line without a length changes nothing }
          if LineStart = LineEnd then
            Continue;
          NextDirection := MakeDirection(D);
          { the first side }
          if Corners = 0 then
          begin
            Directions[0] := NextDirection;
            Corners := 1;
            ClosedOrMoved := False;
            LineStart := LineEnd;
            Continue;
          end;
          { there is more after the end }
          if ClosedOrMoved then
            Exit;
          { the contour began in the middle of a side }
          if AutoClose and (NextDirection = Directions[0]) then
            Continue;
          ClosedOrMoved := AutoClose;
          if Directions[Corners - 1] = NextDirection then
          begin
            { further the same way }
            if (Corners = 3) and (Verb = kSkLine) then
              ThirdCorner := LineEnd;
            LineStart := LineEnd;
            Continue;
          end;
          Directions[Corners] := NextDirection;
          Inc(Corners);
          case Corners of
            2: FirstCorner := LineStart;
            3:
              begin
                { opposite sides have to go opposite ways }
                if (Directions[0] xor Directions[2]) <> 2 then
                  Exit;
                ThirdCorner := LineEnd;
              end;
            { the fourth side }
            4:
              if (Directions[1] xor Directions[3]) <> 2 then
                Exit;
          { more than four sides }
          else
            Exit;
          end;
          LineStart := LineEnd;
        end;
      { a new contour ends this one }
      kSkMove:
        begin
          if AllowPartial and not AutoClose and (Directions[0] >= 0) then
          begin
            InsertClose := True;
            { the close that is put in is counted, although it is not there }
            Dec(CurrVerb);
            Continue;
          end;
          if Corners = 0 then
            FirstPoint := P
          else
          begin
            { the side that would close it }
            D := FirstPoint^ - LastPoint^;
            { a slanted side }
            if (D.X <> 0) and (D.Y <> 0) then
              Exit;
          end;
          LineStart := P^;
          Inc(P);
          ClosedOrMoved := True;
          Inc(CurrVerb);
        end;
    { a curve }
    else
      Exit;
    end;
  end;
  { only three when the last side is missing }
  if (Corners < 3) or (Corners > 4) then
    Exit;
  { the last side has to go along an axis too }
  D := FirstPoint^ - LastPoint^;
  if (D.X <> 0) and (D.Y <> 0) then
    Exit;
  { two corners across from each other are enough }
  C.Rect := RectOf(FirstCorner, ThirdCorner);
  C.Closed := AutoClose;
  { the turn between the first two sides tells it }
  if Directions[0] = ((Directions[1] + 1) and 3) then
    C.Direction := kSkPathCW
  else
    C.Direction := kSkPathCCW;
  { where the next contour begins }
  if SavePoints <> nil then
    C.PointsConsumed := SavePoints - PointsStart
  else
    C.PointsConsumed := 0;
  C.VerbsConsumed := CurrVerb;
  Result := True;
end;

{ one rectangle in another, as borders are }
function SkIsNestedFillRects(const Raw: TSkPathRaw; out Outer, Inner: TSkRect;
  out OuterDirection, InnerDirection: TSkPathDirection): Boolean;
var
  A, B: TRectContour;
begin
  { two contours, and both of them rectangles }
  Result := IsRectContour(Raw.Points, Raw.PointCount, Raw.Verbs, Raw.VerbCount, Raw.SegmentMask, True, A) and
    IsRectContour(Raw.Points + A.PointsConsumed, Raw.PointCount - A.PointsConsumed,
      Raw.Verbs + A.VerbsConsumed, Raw.VerbCount - A.VerbsConsumed, Raw.SegmentMask, False, B);
  if not Result then
    Exit;
  { either of them may be the outer one }
  if A.Rect.Contains(B.Rect) then
  begin
    Outer := A.Rect;
    Inner := B.Rect;
    OuterDirection := A.Direction;
    InnerDirection := B.Direction;
  end
  { or the other way round }
  else if B.Rect.Contains(A.Rect) then
  begin
    Outer := B.Rect;
    Inner := A.Rect;
    OuterDirection := B.Direction;
    InnerDirection := A.Direction;
  end
  else
    { they only overlap }
    Result := False;
end;

{ the rectangle with round corners that a contour was made from }
function DeduceRRect(const Bounds: TSkRect; const P: TSkPointArray; const Verbs: TSkPathVerbArray): TSkRRect;
var
  Radii: TSkRadii;
  I, Index: LongInt;
  D1, D2: TSkVector;
  Corner: TSkRRectCorner;
begin
  FillChar(Radii, SizeOf(Radii), 0);
  Index := 0;
  for I := 0 to High(Verbs) do
  begin
    { each curve is a corner }
    if Verbs[I] = kSkConic then
    begin
      { the two arms of the corner }
      D1 := P[Index] - P[Index - 1];
      D2 := P[Index + 1] - P[Index];
      { which of the four it is }
      if P[Index].X = Bounds.Left then
      begin
        if P[Index].Y = Bounds.Top then
          Corner := kSkUpperLeft
        else
          Corner := kSkLowerLeft;
      end
      else if P[Index].Y = Bounds.Top then
        Corner := kSkUpperRight
      else
        Corner := kSkLowerRight;
      { the first arm goes along x or along y }
      if D1.X <> 0 then
        Radii[Corner].SetXY(Abs(D1.X), Abs(D2.Y))
      else if D1.Y = 0 then
        Radii[Corner].SetXY(Abs(D2.X), Abs(D2.Y))
      else
        Radii[Corner].SetXY(Abs(D2.X), Abs(D1.Y));
    end;
    Inc(Index, kSkPointsOfVerb[Verbs[I]]);
  end;
  Result := TSkRRect.MakeRectRadii(Bounds, Radii);
end;

{ ---- convex or not ----------------------------------------------------------------- }

type
  TDirectionChange = (kUnknownChange, kLeftChange, kRightChange, kStraightChange, kBackwardsChange,
    kInvalidChange);

  { is told all points, and says as soon as they cannot be round something convex }
  TConvexicator = record
    FirstPoint, LastPoint, FirstVector, LastVector: TSkPoint;
    Expected: TDirectionChange;
    FirstDirection: TSkPathFirstDirection;
    { goes back on the same line. Two times is still allowed }
    Reversals: LongInt;
    procedure Init;
    procedure SetMovePoint(const P: TSkPoint);
    function AddPoint(const P: TSkPoint): Boolean;
    function AddVector(const V: TSkVector): Boolean;
    function Close: Boolean;
  end;

{ nothing is known yet }
procedure TConvexicator.Init;
begin
  FillChar(Self, SizeOf(Self), 0);
  Expected := kInvalidChange;
  FirstDirection := kSkFirstUnknown;
end;

{ a new contour }
procedure TConvexicator.SetMovePoint(const P: TSkPoint);
begin
  FirstPoint := P;
  LastPoint := P;
  Expected := kInvalidChange;
end;

{ False when it can't be convex any more }
function TConvexicator.AddPoint(const P: TSkPoint): Boolean;
begin
  { nothing new }
  if LastPoint = P then
    Exit(True);
  { the first direction of all }
  if (FirstPoint = LastPoint) and (Expected = kInvalidChange) and LastVector.IsZero then
  begin
    LastVector := P - LastPoint;
    FirstVector := LastVector;
  end
  else if not AddVector(P - LastPoint) then
    Exit(False);
  LastPoint := P;
  Result := True;
end;

{ the direction from the last point to this one }
function TConvexicator.AddVector(const V: TSkVector): Boolean;
var
  Change: TDirectionChange;
  Cross: Single;
begin
  { which way it turns }
  Cross := SkCrossProduct(LastVector, V);
  if not SkIsFinite(Cross) then
    Exit(False);
  { straight on, or straight back }
  if Cross = 0 then
  begin
    if LastVector.Dot(V) < 0 then
    begin
      LastVector := V;
      Inc(Reversals);
      Exit(Reversals < 3);
    end;
    Exit(True);
  end;
  if Cross > 0 then
    { clockwise, as Y goes down }
    Change := kRightChange
  else
    Change := kLeftChange;
  { the first turn says which way all others have to go }
  if Expected = kInvalidChange then
  begin
    Expected := Change;
    if Change = kRightChange then
      FirstDirection := kSkFirstCW
    else
      FirstDirection := kSkFirstCCW;
  end
  else if Change <> Expected then
  begin
    { it turns the other way, so there is a dent }
    FirstDirection := kSkFirstUnknown;
    Exit(False);
  end;
  LastVector := V;
  Result := True;
end;

function TConvexicator.Close: Boolean;
begin
  Result := AddPoint(FirstPoint) and AddVector(FirstVector);
end;

{ going round something convex, each direction changes its sign twice }
function IsConcaveBySign(P: PSkPoint; Count: LongInt): Boolean;
var
  Curr, First, V: TSkPoint;
  DXes, DYes, LastSX, LastSY: LongInt;

  { False when it is known to be concave }
  function Step(const Next: TSkPoint): Boolean;
  var
    SX, SY: LongInt;
  begin
    V := Next - Curr;
    if not V.IsZero then
    begin
      { a broken number }
      if not V.IsFinite then
        Exit(False);
      SX := Ord(V.X < 0);
      SY := Ord(V.Y < 0);
      Inc(DXes, Ord(SX <> LastSX));
      Inc(DYes, Ord(SY <> LastSY));
      { too many turns }
      if (DXes > 3) or (DYes > 3) then
        Exit(False);
      LastSX := SX;
      LastSY := SY;
    end;
    Curr := Next;
    Result := True;
  end;

var
  I: LongInt;
begin
  { a triangle is always convex }
  if Count <= 3 then
    Exit(False);
  Curr := P[0];
  First := Curr;
  DXes := 0;
  DYes := 0;
  { no sign yet }
  LastSX := 2;
  LastSY := 2;
  for I := 1 to Count - 1 do
    if not Step(P[I]) then
      Exit(True);
  { and back to the start }
  Result := not Step(First);
end;

function ComputeConvexity(P: PSkPoint; PointCount: LongInt; V: PSkPathVerb; VerbCount: LongInt;
  Conics: PSingle): TSkPathConvexity;
var
  State: TConvexicator;
  Iter: TSkPathIter;
  Contours, I: LongInt;
  NeedsClose: Boolean;
begin
  { moves at the end draw nothing }
  while (VerbCount > 0) and (V[VerbCount - 1] = kSkMove) do
  begin
    Dec(VerbCount);
    Dec(PointCount);
  end;
  if VerbCount = 0 then
    Exit(kSkConvexDegenerate);
  Result := kSkConcave;
  { a quick look first }
  if IsConcaveBySign(P, PointCount) then
    Exit;
  Contours := 0;
  NeedsClose := False;
  State.Init;
  Iter.Init(P, V, VerbCount, Conics);
  { now each point in turn }
  while Iter.Next do
  begin
    { no line so far }
    if Contours = 0 then
    begin
      if Iter.Verb = kSkMove then
        State.SetMovePoint(Iter.Points[0])
      else
      begin
        { the first line or curve }
        Inc(Contours);
        NeedsClose := True;
      end;
    end;
    { its points, all of them }
    if Contours = 1 then
    begin
      { the contour ends here }
      if Iter.Verb in [kSkClose, kSkMove] then
      begin
        if not State.Close then
          Exit;
        NeedsClose := False;
        Inc(Contours);
      end
      else
        { all points of a curve, as it lies within them }
        for I := 1 to kSkPointsOfVerb[Iter.Verb] do
          if not State.AddPoint(Iter.Points[I]) then
            Exit;
    end
    else if Iter.Verb <> kSkMove then
      { a second contour }
      Exit;
  end;
  { left open, but filled as if it was closed }
  if NeedsClose and not State.Close then
    Exit;
  case State.FirstDirection of
    kSkFirstCW: Result := kSkConvexCW;
    kSkFirstCCW: Result := kSkConvexCCW;
  else
    if State.Reversals < 3 then
      Result := kSkConvexDegenerate;
  end;
end;

{ ---- which way round a path goes --------------------------------------------------- }

function CrossOf(const P0, P1, P2: TSkPoint): Single;
begin
  Result := SkCrossProduct(P1 - P0, P2 - P0);
  { too small to be seen in the short numbers }
  if Result = 0 then
    Result := (Double(P1.X) - Double(P0.X)) * (Double(P2.Y) - Double(P0.Y)) -
      (Double(P1.Y) - Double(P0.Y)) * (Double(P2.X) - Double(P0.X));
end;

{ the next point, in steps of Step, that is another one }
function FindOtherPoint(P: PSkPoint; Index, N, Step: LongInt): LongInt;
begin
  Result := Index;
  repeat
    Result := (Result + Step) mod N;
  until (Result = Index) or (P[Index] <> P[Result]);
end;

{ decided at the lowest point of all: there it is known which side is the inside }
function SkComputeFirstDirection(const Raw: TSkPathRaw): TSkPathFirstDirection;
var
  Verb, VerbsEnd: PSkPathVerb;
  P: PSkPoint;
  N, I, Index, Prev, Next, MinIndex, MaxIndex: LongInt;
  YMax, YMaxCross, Cross: Single;
begin
  { no point can be higher than this }
  YMax := Raw.Bounds.Top;
  YMaxCross := 0;
  P := Raw.Points;
  Verb := Raw.Verbs;
  VerbsEnd := Raw.Verbs + Raw.VerbCount;
  N := 0;
  { contour after contour }
  while Verb < VerbsEnd do
  begin
    { one contour after the other }
    Inc(P, N);
    N := 1;
    Inc(Verb);
    while (Verb < VerbsEnd) and (Verb^ <> kSkMove) do
    begin
      Inc(N, kSkPointsOfVerb[Verb^]);
      Inc(Verb);
    end;
    { less than a triangle }
    if N < 3 then
      Continue;
    Index := 0;
    { the lowest point of this contour }
    for I := 1 to N - 1 do
      if P[I].Y > P[Index].Y then
        Index := I;
    { another contour goes lower }
    if P[Index].Y < YMax then
      Continue;
    MinIndex := Index;
    MaxIndex := Index;
    if P[(Index + 1) mod N].Y = P[Index].Y then
    begin
      { a line along the bottom }
      I := Index + 1;
      while (I < N) and (P[I].Y = P[Index].Y) do
      begin
        if P[I].X < P[MinIndex].X then
          MinIndex := I
        else if P[I].X > P[MaxIndex].X then
          MaxIndex := I;
        Inc(I);
      end;
    end;
    { along the bottom its direction is enough }
    if MinIndex <> MaxIndex then
      Cross := MinIndex - MaxIndex
    else
    begin
      { the points before and after it that are somewhere else }
      Prev := FindOtherPoint(P, Index, N, N - 1);
      if Prev = Index then
        Continue;
      Next := FindOtherPoint(P, Index, N, 1);
      { which way it turns there }
      Cross := CrossOf(P[Prev], P[Index], P[Next]);
      if (Cross = 0) and (P[Prev].Y = P[Index].Y) and (P[Next].Y = P[Index].Y) then
        Cross := P[Index].X - P[Next].X;
    end;
    { this one reaches lower }
    if Cross <> 0 then
    begin
      YMax := P[Index].Y;
      YMaxCross := Cross;
    end;
  end;
  { no contour has an area }
  if YMaxCross = 0 then
    Result := kSkFirstUnknown
  else if YMaxCross > 0 then
    Result := kSkFirstCW
  else
    Result := kSkFirstCCW;
end;

{ ---- what is known of points ------------------------------------------------------- }

{ False when one of them is not a number. A move at the end does not count, unless it is all }
function TrimmedBounds(P: PSkPoint; PointCount: LongInt; V: PSkPathVerb; VerbCount: LongInt;
  out R: TSkRect): Boolean;
begin
  if (VerbCount > 1) and (V[VerbCount - 1] = kSkMove) then
  begin
    Dec(PointCount);
    { a broken number is never within bounds }
    if not P[PointCount].IsFinite then
    begin
      R.SetEmpty;
      Exit(False);
    end;
  end;
  Result := TSkRect.Bounds(P, PointCount, R);
end;

{ True if every line goes along an axis }
function AreAxisAligned(P: PSkPoint; Count: LongInt): Boolean;
var
  I: LongInt;
begin
  { each line has to go along an axis }
  for I := 1 to Count - 1 do
    if (P[I - 1].X <> P[I].X) and (P[I - 1].Y <> P[I].Y) then
      Exit(False);
  Result := True;
end;

{ what is known about the shape after the matrix }
function TransformConvexity(const M: TSkMatrix; P: PSkPoint; Count: LongInt;
  Convexity: TSkPathConvexity): TSkPathConvexity;
var
  Determinant: Single;
begin
  Result := Convexity;
  { nothing changes, or nothing was known }
  if M.IsIdentity or (Count = 0) or not SkIsConvex(Convexity) then
    Exit;
  { rounding may make something convex that is not along the axes a little concave }
  if not M.IsScaleTranslate or not AreAxisAligned(P, Count) then
    Exit(kSkConvexityUnknown);
  Determinant := M.ScaleX * M.ScaleY - M.SkewX * M.SkewY;
  { mirrored, so it goes the other way round }
  if Determinant < 0 then
  begin
    if Convexity = kSkConvexCW then
      Result := kSkConvexCCW
    else if Convexity = kSkConvexCCW then
      Result := kSkConvexCW;
  end
  { made flat }
  else if not (Determinant > 0) then
    Result := kSkConvexDegenerate;
end;

{ where an oval or a rectangle with round corners starts, and which way it goes, after M }
procedure TransformDirectionAndStart(const M: TSkMatrix; IsRRect: Boolean; var Direction: TSkPathDirection;
  var Start: Byte);
var
  InStart, Rm, AntiDiagonal, TopNegative, SameSign, New: LongInt;

  { the signs say how the shape was turned }
  procedure Look(A, B: Single);
  begin
    if A > 0 then
    begin
      TopNegative := 0;
      SameSign := Ord(B > 0);
    end
    else
    begin
      TopNegative := 2;
      SameSign := Ord(not (B > 0));
    end;
  end;

begin
  InStart := Start;
  Rm := 0;
  { there are two starts for each corner }
  if IsRRect then
  begin
    Rm := InStart and 1;
    InStart := InStart div 2;
  end;
  { not a quarter turn }
  if M.ScaleX <> 0 then
  begin
    AntiDiagonal := 0;
    Look(M.ScaleX, M.ScaleY);
  end
  else
  begin
    AntiDiagonal := 1;
    Look(M.SkewX, M.SkewY);
  end;
  { turned, but not mirrored }
  if SameSign <> AntiDiagonal then
  begin
    New := (InStart + 4 - (TopNegative or AntiDiagonal)) mod 4;
    if IsRRect then
      New := 2 * New + Rm;
  end
  else
  begin
    { mirrored, so it goes the other way round }
    if Direction = kSkPathCW then
      Direction := kSkPathCCW
    else
      Direction := kSkPathCW;
    New := (6 + (TopNegative or AntiDiagonal) - InStart) mod 4;
    if IsRRect then
      New := 2 * New + (1 - Rm);
  end;
  Start := New;
end;

{ ---- shapes ------------------------------------------------------------------------ }

type
  { a shape as a path, with room for its points }
  TRawShape = record
    Points: array[0..12] of TSkPoint;
    Raw: TSkPathRaw;
    procedure SetRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
    procedure SetOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
    procedure SetRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt);
  private
    procedure Fill(PointCount: LongInt; Verbs: PSkPathVerb; VerbCount, ConicCount: LongInt;
      const Bounds: TSkRect; Direction: TSkPathDirection; Mask: Byte);
  end;

  { points one after the other, one way or the other, round and round }
  TRing = record
    Points: array[0..7] of TSkPoint;
    Count, Current, Step: LongInt;
    procedure Init(ACount: LongInt; Direction: TSkPathDirection; Start: LongInt);
    procedure SetRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
    procedure SetOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
    procedure SetRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt);
    function Next: TSkPoint;
  end;

const
  { what these shapes are made of }
  kRectVerbs: array[0..4] of TSkPathVerb = (kSkMove, kSkLine, kSkLine, kSkLine, kSkClose);
  kOvalVerbs: array[0..5] of TSkPathVerb = (kSkMove, kSkConic, kSkConic, kSkConic, kSkConic, kSkClose);
  kRRectLineVerbs: array[0..9] of TSkPathVerb = (kSkMove, kSkLine, kSkConic, kSkLine, kSkConic,
    kSkLine, kSkConic, kSkLine, kSkConic, kSkClose);
  { the last line is what closes it }
  kRRectConicVerbs: array[0..8] of TSkPathVerb = (kSkMove, kSkConic, kSkLine, kSkConic, kSkLine,
    kSkConic, kSkLine, kSkConic, kSkClose);
  kQuarterWeights: array[0..3] of Single = (0.707106781, 0.707106781, 0.707106781, 0.707106781);

procedure TRing.Init(ACount: LongInt; Direction: TSkPathDirection; Start: LongInt);
begin
  Count := ACount;
  Current := Start mod ACount;
  { a step of all but one is the same as one back }
  if Direction = kSkPathCW then
    Step := 1
  else
    Step := ACount - 1;
end;

procedure TRing.SetRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
begin
  { four corners }
  Init(4, Direction, Start);
  Points[0].SetXY(R.Left, R.Top);
  Points[1].SetXY(R.Right, R.Top);
  Points[2].SetXY(R.Right, R.Bottom);
  Points[3].SetXY(R.Left, R.Bottom);
end;

procedure TRing.SetOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
begin
  Init(4, Direction, Start);
  { the middle of each side }
  Points[0].SetXY(R.CenterX, R.Top);
  Points[1].SetXY(R.Right, R.CenterY);
  Points[2].SetXY(R.CenterX, R.Bottom);
  Points[3].SetXY(R.Left, R.CenterY);
end;

procedure TRing.SetRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt);
var
  { the radius of each corner }
  Radii: TSkRadii;
  B: TSkRect;
begin
  Init(8, Direction, Start);
  B := R.Rect;
  Radii := R.Radii;
  { two on each side: where one corner ends and the next one begins }
  Points[0].SetXY(B.Left + Radii[kSkUpperLeft].X, B.Top);
  Points[1].SetXY(B.Right - Radii[kSkUpperRight].X, B.Top);
  Points[2].SetXY(B.Right, B.Top + Radii[kSkUpperRight].Y);
  Points[3].SetXY(B.Right, B.Bottom - Radii[kSkLowerRight].Y);
  Points[4].SetXY(B.Right - Radii[kSkLowerRight].X, B.Bottom);
  Points[5].SetXY(B.Left + Radii[kSkLowerLeft].X, B.Bottom);
  Points[6].SetXY(B.Left, B.Bottom - Radii[kSkLowerLeft].Y);
  Points[7].SetXY(B.Left, B.Top + Radii[kSkUpperLeft].Y);
end;

{ the next one, and after the last one the first }
function TRing.Next: TSkPoint;
begin
  Current := (Current + Step) mod Count;
  Result := Points[Current];
end;

{ the parts that all these shapes have }
procedure TRawShape.Fill(PointCount: LongInt; Verbs: PSkPathVerb; VerbCount, ConicCount: LongInt;
  const Bounds: TSkRect; Direction: TSkPathDirection; Mask: Byte);
begin
  Raw.Points := @Points[0];
  Raw.PointCount := PointCount;
  Raw.Verbs := Verbs;
  Raw.VerbCount := VerbCount;
  { round corners are quarters of an oval }
  Raw.Conics := @kQuarterWeights[0];
  Raw.ConicCount := ConicCount;
  Raw.Bounds := Bounds;
  Raw.FillType := kSkWinding;
  { known to be convex }
  Raw.Convexity := kDirectionConvexity[Direction];
  Raw.SegmentMask := Mask;
end;

{ four points }
procedure TRawShape.SetRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
var
  Ring: TRing;
  I: LongInt;
begin
  Ring.SetRect(R, Direction, Start);
  { the point at which it starts }
  Points[0] := Ring.Points[Ring.Current];
  for I := 1 to 3 do
    Points[I] := Ring.Next;
  Fill(4, @kRectVerbs[0], Length(kRectVerbs), 0, R, Direction, kSkLineMask);
end;

{ four curves }
procedure TRawShape.SetOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
var
  Middles, Corners: TRing;
  I: LongInt;
begin
  Middles.SetOval(R, Direction, Start);
  { the other way round it starts one corner further }
  Corners.SetRect(R, Direction, Start + Ord(Direction = kSkPathCCW));
  Points[0] := Middles.Points[Middles.Current];
  for I := 0 to 3 do
  begin
    { what the curve bends towards, and where it ends }
    Points[I * 2 + 1] := Corners.Next;
    Points[I * 2 + 2] := Middles.Next;
  end;
  Fill(9, @kOvalVerbs[0], Length(kOvalVerbs), 4, R, Direction, kSkConicMask);
end;

{ up to four lines and four curves }
procedure TRawShape.SetRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt);
var
  Ends, Corners: TRing;
  I: LongInt;
begin
  Ends.SetRRect(R, Direction, Start);
  { a curve bends towards a corner of the rectangle }
  Corners.SetRect(R.Rect, Direction, Start div 2 + Ord(Direction = kSkPathCCW));
  Points[0] := Ends.Points[Ends.Current];
  { begins with a curve, or with a line }
  if Odd(Start) = (Direction = kSkPathCW) then
  begin
    for I := 0 to 2 do
    begin
      Points[I * 3 + 1] := Corners.Next;
      Points[I * 3 + 2] := Ends.Next;
      Points[I * 3 + 3] := Ends.Next;
    end;
    { the last curve, as the close is the last line }
    Points[10] := Corners.Next;
    Points[11] := Ends.Next;
    Fill(12, @kRRectConicVerbs[0], Length(kRRectConicVerbs), 4, R.Rect, Direction, kSkLineMask or kSkConicMask);
  end
  else
  begin
    { a line, and then a curve }
    for I := 0 to 3 do
    begin
      Points[I * 3 + 1] := Ends.Next;
      Points[I * 3 + 2] := Corners.Next;
      Points[I * 3 + 3] := Ends.Next;
    end;
    Fill(13, @kRRectLineVerbs[0], Length(kRRectLineVerbs), 4, R.Rect, Direction, kSkLineMask or kSkConicMask);
  end;
end;

{ ---- TSkPathRaw -------------------------------------------------------------------- }

{ a path without anything }
class function TSkPathRaw.Empty(AFillType: TSkPathFillType): TSkPathRaw;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.FillType := AFillType;
  Result.Convexity := kSkConvexDegenerate;
end;

function TSkPathRaw.IsEmpty: Boolean;
begin
  Result := VerbCount = 0;
end;

{ filled outside }
function TSkPathRaw.IsInverse: Boolean;
begin
  Result := SkIsInverse(FillType);
end;

function TSkPathRaw.IsConvex: Boolean;
begin
  Result := SkIsConvex(Convexity);
end;

{ False if it is anything else }
function TSkPathRaw.IsRect(out R: TSkRect): Boolean;
var
  C: TRectContour;
begin
  Result := IsRectContour(Points, PointCount, Verbs, VerbCount, SegmentMask, False, C);
  if Result then
    R := C.Rect;
end;

{ from the beginning }
function TSkPathRaw.Iter: TSkPathIter;
begin
  Result.Init(Points, Verbs, VerbCount, Conics);
end;

{ ---- TSkPath ----------------------------------------------------------------------- }

function FailedPath(FillType: TSkPathFillType): TSkPath;
begin
  Result := TSkPath.Empty;
  Result.FillType := FillType;
  Result.FFailed := True;
end;

{ copies the points }
function MakePath(const Raw: TSkPathRaw): TSkPath;
begin
  Result := TSkPath.Empty;
  Result.FillType := Raw.FillType;
  { there is nothing to copy }
  if Raw.IsEmpty then
    Exit;
  { all three arrays }
  SetLength(Result.FPoints, Raw.PointCount);
  Move(Raw.Points^, Result.FPoints[0], Raw.PointCount * SizeOf(TSkPoint));
  SetLength(Result.FVerbs, Raw.VerbCount);
  Move(Raw.Verbs^, Result.FVerbs[0], Raw.VerbCount * SizeOf(TSkPathVerb));
  SetLength(Result.FConics, Raw.ConicCount);
  if Raw.ConicCount > 0 then
    Move(Raw.Conics^, Result.FConics[0], Raw.ConicCount * SizeOf(Single));
  { what is known goes with it }
  Result.FSegmentMask := Raw.SegmentMask;
  Result.FBounds := Raw.Bounds;
  Result.FConvexity := Raw.Convexity;
end;

{ the same path after a matrix }
function MakeTransformed(const Raw: TSkPathRaw; const M: TSkMatrix): TSkPath;
var
  Builder: TSkPathBuilder;
begin
  if Raw.IsEmpty then
    Exit(MakePath(Raw));
  { in perspective curves need other weights, so it is built again }
  if M.HasPerspective then
  begin
    Builder.AddRaw(Raw);
    Builder.Transform(M);
    Builder.FillType := Raw.FillType;
    Exit(Builder.Detach);
  end;
  Result := MakePath(Raw);
  M.MapPoints(@Result.FPoints[0], Raw.Points, Raw.PointCount);
  { the bounds can be mapped as well }
  if M.RectStaysRect then
  begin
    Result.FBounds := M.MapRect(Raw.Bounds);
    if not Result.FBounds.IsFinite then
      Exit(FailedPath(Raw.FillType));
  end
  { all points are looked at again }
  else if not TrimmedBounds(@Result.FPoints[0], Raw.PointCount, Raw.Verbs, Raw.VerbCount,
    Result.FBounds) then
    Exit(FailedPath(Raw.FillType));
  { a convex shape stays convex, if nothing got lost }
  Result.FConvexity := TransformConvexity(M, Raw.Points, Raw.PointCount, Raw.Convexity);
end;

{ every new path starts like this }
class operator TSkPath.Initialize(var P: TSkPath);
begin
  P.FBounds.SetEmpty;
  P.FConvexity := kSkConvexDegenerate;
  P.FSegmentMask := 0;
  P.FShape := kSkGeneralPath;
  P.FDirection := kSkPathCW;
  P.FStart := 0;
  P.FFailed := False;
  P.FillType := kSkWinding;
  P.IsVolatile := False;
end;

class function TSkPath.Empty: TSkPath;
var
  P: TSkPath;
begin
  { a new one is empty already }
  Result := P;
end;

{ remembers what shape it is }
procedure TSkPath.SetupShape(AShape: TSkPathShape; ADirection: TSkPathDirection; AStart: LongInt);
begin
  FConvexity := kDirectionConvexity[ADirection];
  FShape := AShape;
  FDirection := ADirection;
  FStart := AStart;
end;

{ the simplest one }
class function TSkPath.MakeRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt): TSkPath;
var
  Shape: TRawShape;
begin
  if not R.IsFinite then
    Exit(FailedPath(kSkWinding));
  Shape.SetRect(R, Direction, Start and 3);
  Result := MakePath(Shape.Raw);
  { it may have been upside down }
  Result.FBounds.Sort;
end;

{ four curves with a weight }
class function TSkPath.MakeOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt): TSkPath;
var
  Shape: TRawShape;
begin
  if not R.IsFinite then
    Exit(FailedPath(kSkWinding));
  Shape.SetOval(R, Direction, Start and 3);
  Result := MakePath(Shape.Raw);
  Result.FBounds.Sort;
  { it is known as an oval from now on }
  Result.SetupShape(kSkOvalPath, Direction, Start and 3);
end;

{ where a shape with round corners begins }
function RRectStart(Direction: TSkPathDirection; Start: LongInt): LongInt;
begin
  if Start >= 0 then
    Result := Start and 7
  else if Direction = kSkPathCW then
    Result := 6
  else
    Result := 7;
end;

{ the corners may have different radii }
class function TSkPath.MakeRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt): TSkPath;
var
  Shape: TRawShape;
begin
  { a rectangle, or an oval, is drawn faster }
  Start := RRectStart(Direction, Start);
  { the simpler shapes }
  if R.IsRect or R.IsEmpty then
    Exit(MakeRect(R.Rect, Direction, (Start + 1) div 2));
  if R.IsOval then
    Exit(MakeOval(R.Rect, Direction, Start div 2));
  if not R.IsValid then
    Exit(FailedPath(kSkWinding));
  { the general case }
  Shape.SetRRect(R, Direction, Start);
  TrimmedBounds(Shape.Raw.Points, Shape.Raw.PointCount, Shape.Raw.Verbs, Shape.Raw.VerbCount, Shape.Raw.Bounds);
  Result := MakePath(Shape.Raw);
  Result.SetupShape(kSkRRectPath, Direction, Start);
end;

{ just two points }
class function TSkPath.MakeLine(const A, B: TSkPoint): TSkPath;
var
  P: array[0..1] of TSkPoint;
begin
  P[0] := A;
  P[1] := B;
  Result := MakePolygon(@P[0], 2, False);
end;

{ lines through all of the points }
class function TSkPath.MakePolygon(Points: PSkPoint; Count: LongInt; Closed: Boolean): TSkPath;
var
  I: LongInt;
begin
  Result := Empty;
  { one point is no line }
  if (Count = 0) or (Count = 1) and not Closed then
    Exit;
  { one point for each verb }
  SetLength(Result.FPoints, Count);
  Move(Points^, Result.FPoints[0], Count * SizeOf(TSkPoint));
  SetLength(Result.FVerbs, Count + Ord(Closed));
  Result.FVerbs[0] := kSkMove;
  for I := 1 to Count - 1 do
    Result.FVerbs[I] := kSkLine;
  if Closed then
    Result.FVerbs[Count] := kSkClose;
  Result.FSegmentMask := kSkLineMask;
  { looked for only when somebody asks }
  Result.FConvexity := kSkConvexityUnknown;
  if not TSkRect.Bounds(Points, Count, Result.FBounds) then
    Result := FailedPath(kSkWinding);
end;

{ the points beside a curve are not on it }
function TSkPath.TightBounds: TSkRect;
var
  L, T, R, B: Single;
  Iter: TSkPathIter;
  Extrema: array[0..4] of TSkPoint;
  Ts: array[0..3] of Single;
  I, N: LongInt;
  Conic: TSkConic;
begin
  { no curves, so the points say it }
  if FSegmentMask = kSkLineMask then
    Exit(FBounds);
  { nothing is around nothing }
  if IsEmpty then
    Exit(TSkRect.MakeEmpty);
  { the first point is on it for sure }
  L := FPoints[0].X;
  T := FPoints[0].Y;
  R := L;
  B := T;
  Iter := Self.Iter;
  while Iter.Next do
  begin
    N := 0;
    { for each verb the points that can be furthest away }
    case Iter.Verb of
      kSkMove: Extrema[0] := Iter.Points[0];
      kSkLine: Extrema[0] := Iter.Points[1];
      kSkQuad:
        begin
          { where the curve turns back, along x and along y }
          N := SkFindQuadExtrema(Iter.Points[0].X, Iter.Points[1].X, Iter.Points[2].X, Ts[0]);
          Inc(N, SkFindQuadExtrema(Iter.Points[0].Y, Iter.Points[1].Y, Iter.Points[2].Y, Ts[N]));
          for I := 0 to N - 1 do
            Extrema[I] := SkEvalQuadAt(Iter.Points, Ts[I]);
          { and its end }
          Extrema[N] := Iter.Points[2];
        end;
      { in the same way }
      kSkConic:
        begin
          Conic.SetPts(Iter.Points, Iter.Weight);
          N := Ord(Conic.FindXExtrema(Ts[0]));
          Inc(N, Ord(Conic.FindYExtrema(Ts[N])));
          for I := 0 to N - 1 do
            Extrema[I] := Conic.EvalAt(Ts[I]);
          Extrema[N] := Iter.Points[2];
        end;
      { with up to two places for each direction }
      kSkCubic:
        begin
          N := SkFindCubicExtrema(Iter.Points[0].X, Iter.Points[1].X, Iter.Points[2].X, Iter.Points[3].X, @Ts[0]);
          Inc(N, SkFindCubicExtrema(Iter.Points[0].Y, Iter.Points[1].Y, Iter.Points[2].Y, Iter.Points[3].Y, @Ts[N]));
          for I := 0 to N - 1 do
            SkEvalCubicAt(Iter.Points, Ts[I], @Extrema[I], nil, nil);
          Extrema[N] := Iter.Points[3];
        end;
    else
      N := -1;
    end;
    { around all of them }
    for I := 0 to N do
    begin
      L := SkMin(Extrema[I].X, L);
      T := SkMin(Extrema[I].Y, T);
      R := SkMax(Extrema[I].X, R);
      B := SkMax(Extrema[I].Y, B);
    end;
  end;
  Result.SetLTRB(L, T, R, B);
end;

{ without verbs }
function TSkPath.IsEmpty: Boolean;
begin
  Result := FVerbs = nil;
end;

{ False if a number got too large }
function TSkPath.IsFinite: Boolean;
begin
  Result := not FFailed;
end;

function TSkPath.IsInverse: Boolean;
begin
  Result := SkIsInverse(FillType);
end;

{ inside and outside change places }
procedure TSkPath.ToggleInverse;
begin
  FillType := SkToggleInverse(FillType);
end;

{ looked for only once }
function TSkPath.Convexity: TSkPathConvexity;
begin
  { only found when someone asks }
  if FConvexity = kSkConvexityUnknown then
    FConvexity := ComputeConvexity(Pointer(FPoints), Length(FPoints), Pointer(FVerbs), Length(FVerbs),
      Pointer(FConics));
  Result := FConvexity;
end;

function TSkPath.IsConvex: Boolean;
begin
  Result := SkIsConvex(Convexity);
end;

function TSkPath.FirstDirection: TSkPathFirstDirection;
begin
  { known already of convex ones }
  case FConvexity of
    kSkConvexCW: Result := kSkFirstCW;
    kSkConvexCCW: Result := kSkFirstCCW;
    kSkConvexDegenerate: Result := kSkFirstUnknown;
  else
    { the long way }
    Result := SkComputeFirstDirection(Raw);
  end;
end;

{ one line and nothing else }
function TSkPath.IsLine(out A, B: TSkPoint): Boolean;
begin
  Result := (Length(FVerbs) = 2) and (FVerbs[1] = kSkLine);
  if Result then
  begin
    A := FPoints[0];
    B := FPoints[1];
  end;
end;

{ also if it was made line by line }
function TSkPath.IsRect(out R: TSkRect): Boolean;
begin
  Result := Raw.IsRect(R);
end;

{ with more about it }
function TSkPath.IsRect(out R: TSkRect; out Closed: Boolean; out Direction: TSkPathDirection): Boolean;
var
  C: TRectContour;
begin
  Result := IsRectContour(Pointer(FPoints), Length(FPoints), Pointer(FVerbs), Length(FVerbs), FSegmentMask,
    False, C);
  if not Result then
    Exit;
  R := C.Rect;
  Closed := C.Closed;
  Direction := C.Direction;
end;

{ only if it was made as an oval }
function TSkPath.IsOval(out R: TSkRect): Boolean;
begin
  Result := FShape = kSkOvalPath;
  if Result then
    R := FBounds;
end;

{ from the points, as the radii are not kept }
function TSkPath.IsRRect(out R: TSkRRect): Boolean;
begin
  Result := FShape = kSkRRectPath;
  if Result then
    R := DeduceRRect(FBounds, FPoints, FVerbs);
end;

{ True if it goes back to its start }
function TSkPath.IsLastContourClosed: Boolean;
begin
  Result := (FVerbs <> nil) and (FVerbs[High(FVerbs)] = kSkClose);
end;

{ no points are copied }
function TSkPath.Raw(ResolveConvexity: Boolean): TSkPathRaw;
begin
  Result.Points := Pointer(FPoints);
  Result.PointCount := Length(FPoints);
  Result.Verbs := Pointer(FVerbs);
  Result.VerbCount := Length(FVerbs);
  Result.Conics := Pointer(FConics);
  Result.ConicCount := Length(FConics);
  Result.Bounds := FBounds;
  Result.FillType := FillType;
  { only if the caller needs it }
  if ResolveConvexity then
    Result.Convexity := Convexity
  else
    Result.Convexity := FConvexity;
  Result.SegmentMask := FSegmentMask;
end;

{ verb by verb }
function TSkPath.Iter: TSkPathIter;
begin
  Result.Init(Pointer(FPoints), Pointer(FVerbs), Length(FVerbs), Pointer(FConics));
end;

{ the same path at another place, or another size }
function TSkPath.Transform(const M: TSkMatrix): TSkPath;
var
  Direction: TSkPathDirection;
  Start: Byte;
begin
  if FFailed or M.IsIdentity then
    Exit(Self);
  Result := MakeTransformed(Raw, M);
  Result.IsVolatile := IsVolatile;
  { still an oval, or a rectangle with round corners }
  if (FShape <> kSkGeneralPath) and Result.IsFinite and M.RectStaysRect and
    AreAxisAligned(Pointer(FPoints), Length(FPoints)) then
  begin
    Direction := FDirection;
    Start := FStart;
    TransformDirectionAndStart(M, FShape = kSkRRectPath, Direction, Start);
    Result.SetupShape(FShape, Direction, Start);
  end;
end;

{ the simplest matrix }
function TSkPath.Offset(DX, DY: Single): TSkPath;
begin
  Result := Transform(TSkMatrix.Translate(DX, DY));
end;

{ ---- in perspective ---------------------------------------------------------------- }

type
  { the points where A x + B y + C is not below 0 }
  THalfPlane = record
    A, B, C: Single;
    function Normalize: Boolean;
    function Eval(X, Y: Single): Single;
    { -1: all of it is outside, 1: inside, 0: both }
    function Test(const R: TSkRect): LongInt;
  end;

{ the direction gets the length 1 }
function THalfPlane.Normalize: Boolean;
var
  DA, DB, DC, Scale: Double;
begin
  DA := A;
  DB := B;
  DC := C;
  { how long it is }
  Scale := Sqrt(DA * DA + DB * DB);
  Result := Scale = 0;
  if not Result then
  begin
    Scale := 1 / Scale;
    DA := DA * Scale;
    DB := DB * Scale;
    { the distance is right now }
    DC := DC * Scale;
    { broken numbers make no plane }
    if SkIsFinite(DA) and SkIsFinite(DB) and SkIsFinite(DC) and ((DA <> 0) or (DB <> 0)) then
    begin
      A := DA;
      B := DB;
      C := DC;
      Exit(True);
    end;
  end;
  { all points are inside then }
  A := 0;
  B := 0;
  C := 1;
end;

{ the distance from the line, with a sign }
function THalfPlane.Eval(X, Y: Single): Single;
begin
  Result := A * X + B * Y + C;
end;

{ where a rectangle lies }
function THalfPlane.Test(const R: TSkRect): LongInt;
var
  Least, Most: TSkPoint;
  AtLeast, Sign: Single;
begin
  { the corners with the smallest and the largest result }
  if A >= 0 then
  begin
    Least.X := R.Left;
    Most.X := R.Right;
  end
  else
  begin
    Least.X := R.Right;
    Most.X := R.Left;
  end;
  if B >= 0 then
  begin
    Least.Y := R.Top;
    Most.Y := R.Bottom;
  end
  else
  begin
    Least.Y := R.Bottom;
    Most.Y := R.Top;
  end;
  { the signs of both }
  AtLeast := Eval(Least.X, Least.Y);
  Sign := AtLeast * Eval(Most.X, Most.Y);
  { the corners lie on different sides }
  if not (Sign > 0) then
    Result := 0
  else if AtLeast < 0 then
    Result := -1
  else
    Result := 1;
end;

{ cuts a path at a line }
function ClipToPlane(const Path: TSkPath; const Plane: THalfPlane; out Clipped: TSkPath): Boolean;
var
  M, Inverse: TSkMatrix;
  Rotated: TSkPath;
  Builder: TSkPathBuilder;
  Previous: TSkPoint;

  { what is left after the cut }
  procedure Consume(var Clipper: TSkEdgeClipper; NewContour: Boolean);
  var
    P: array[0..3] of TSkPoint;
    Verb: TSkPathVerb;
    AddLine: Boolean;
  begin
    AddLine := False;
    while Clipper.Next(@P[0], Verb) do
    begin
      { the first point of it }
      if NewContour then
      begin
        Builder.MoveTo(P[0]);
        Previous := P[0];
        NewContour := False;
      end;
      { where something was cut away, a line closes the gap }
      if AddLine or (P[0] <> Previous) then
        Builder.LineTo(P[0]);
      case Verb of
        kSkLine: Builder.LineTo(P[1]);
        kSkQuad: Builder.QuadTo(P[1], P[2]);
      else
        Builder.CubicTo(P[1], P[2], P[3]);
      end;
      { the next piece should begin here }
      Previous := P[kSkPointsOfVerb[Verb]];
      AddLine := True;
    end;
  end;

begin
  { turned so that the plane is what is below y = 0 }
  M := TSkMatrix.MakeAll(Plane.B, Plane.A, -Plane.A * Plane.C, -Plane.A, Plane.B, -Plane.B * Plane.C,
    0, 0, 1);
  if not M.Invert(Inverse) then
    Exit(False);
  Rotated := Path.Transform(Inverse);
  if not Rotated.IsFinite then
    Exit(False);
  Previous.SetXY(0, 0);
  { what is above is cut away }
  SkClipPath(Rotated.Raw, TSkRect.MakeLTRB(-kSkScalarMax, 0, kSkScalarMax, kSkScalarMax), False, Consume);
  Builder.FillType := Path.FillType;
  { turned back again }
  Clipped := Builder.Detach(M);
  Result := Clipped.IsFinite;
end;

function SkPerspectiveClip(const Path: TSkPath; const M: TSkMatrix; out Clipped: TSkPath): Boolean;
var
  Plane: THalfPlane;
begin
  if not M.HasPerspective then
    Exit(False);
  Plane.A := M[kMPersp0];
  Plane.B := M[kMPersp1];
  { a little in front of the eye }
  Plane.C := M[kMPersp2] - Single(1 / (1 shl 14));
  if Plane.Normalize then
    case Plane.Test(Path.Bounds) of
      1: Exit(False);
      0:
        begin
          if not ClipToPlane(Path, Plane, Clipped) then
            Clipped := TSkPath.Empty;
          Exit(True);
        end;
    end;
  { all of it is behind the eye }
  Clipped := TSkPath.Empty;
  Result := True;
end;

{ ---- TSkPathBuilder ---------------------------------------------------------------- }

{ every builder starts empty }
class operator TSkPathBuilder.Initialize(var B: TSkPathBuilder);
begin
  B.Reset;
end;

{ for another path }
procedure TSkPathBuilder.Reset;
begin
  FPoints := nil;
  FVerbs := nil;
  FConics := nil;
  FPointCount := 0;
  FVerbCount := 0;
  FConicCount := 0;
  FSegmentMask := 0;
  { no contour has begun }
  FLastMove := -1;
  FShape := kSkGeneralPath;
  FDirection := kSkPathCW;
  FStart := 0;
  FConvexity := kSkConvexityUnknown;
  FillType := kSkWinding;
  IsVolatile := False;
end;

{ to go on with a path that there is }
procedure TSkPathBuilder.Assign(const Src: TSkPath);
var
  I: LongInt;
begin
  Reset;
  FillType := Src.FillType;
  IsVolatile := Src.IsVolatile;
  if Src.IsEmpty then
    Exit;
  { all points and verbs }
  AddRaw(Src.Raw);
  FLastMove := FPointCount - 1;
  I := FVerbCount - 1;
  { back to where the last contour began }
  while (I >= 0) and (FVerbs[I] <> kSkMove) do
  begin
    Dec(FLastMove, kSkPointsOfVerb[FVerbs[I]]);
    Dec(I);
  end;
  FShape := Src.FShape;
  FDirection := Src.FDirection;
  FStart := Src.FStart;
end;

function Grown(Wanted: LongInt): LongInt; inline;
begin
  { half as much again, so that it is seldom made larger }
  Result := Wanted + Wanted div 2 + 8;
end;

{ saves copies if the number is known before }
procedure TSkPathBuilder.Reserve(ExtraPoints, ExtraVerbs, ExtraConics: LongInt);
begin
  if FPointCount + ExtraPoints > Length(FPoints) then
    SetLength(FPoints, FPointCount + ExtraPoints);
  if FVerbCount + ExtraVerbs > Length(FVerbs) then
    SetLength(FVerbs, FVerbCount + ExtraVerbs);
  if FConicCount + ExtraConics > Length(FConics) then
    SetLength(FConics, FConicCount + ExtraConics);
end;

{ the only places at which the arrays grow }
procedure TSkPathBuilder.PushPoint(const P: TSkPoint);
begin
  if FPointCount = Length(FPoints) then
    SetLength(FPoints, Grown(FPointCount));
  FPoints[FPointCount] := P;
  Inc(FPointCount);
end;

procedure TSkPathBuilder.PushVerb(Verb: TSkPathVerb);
begin
  if FVerbCount = Length(FVerbs) then
    SetLength(FVerbs, Grown(FVerbCount));
  FVerbs[FVerbCount] := Verb;
  Inc(FVerbCount);
  { so it is known which kinds there are }
  FSegmentMask := FSegmentMask or kSegmentMasks[Verb];
end;

{ weights have an array of their own }
procedure TSkPathBuilder.PushConic(W: Single);
begin
  if FConicCount = Length(FConics) then
    SetLength(FConics, Grown(FConicCount));
  FConics[FConicCount] := W;
  Inc(FConicCount);
end;

function TSkPathBuilder.GetPoint(Index: LongInt): TSkPoint;
begin
  Result := FPoints[Index];
end;

{ points can be moved later }
procedure TSkPathBuilder.SetPoint(Index: LongInt; const P: TSkPoint);
begin
  if Index >= FPointCount then
    Exit;
  FPoints[Index] := P;
  { it may not be the shape any more that it was }
  FShape := kSkGeneralPath;
end;

function TSkPathBuilder.IsEmpty: Boolean;
begin
  Result := FVerbCount = 0;
end;

{ no point is broken }
function TSkPathBuilder.IsFinite: Boolean;
begin
  Result := SkArePointsFinite(Pointer(FPoints), FPointCount);
end;

{ False if there is none }
function TSkPathBuilder.LastPoint(out P: TSkPoint): Boolean;
begin
  Result := FPointCount > 0;
  if Result then
    P := FPoints[FPointCount - 1];
end;

{ the same for verbs }
function TSkPathBuilder.LastVerb(out V: TSkPathVerb): Boolean;
begin
  Result := FVerbCount > 0;
  if Result then
    V := FVerbs[FVerbCount - 1];
end;

{ a contour without length }
function TSkPathBuilder.IsZeroLengthSincePoint(Start: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := Start + 1 to FPointCount - 1 do
    if FPoints[I] <> FPoints[Start] then
      Exit(False);
  Result := True;
end;

{ after a close the next line starts where that contour did }
procedure TSkPathBuilder.EnsureMove;
begin
  FShape := kSkGeneralPath;
  { each contour starts with a move }
  if FVerbCount = 0 then
    MoveTo(0, 0)
  { goes on where the closed one started }
  else if FVerbs[FVerbCount - 1] = kSkClose then
    MoveTo(FPoints[FLastMove].X, FPoints[FLastMove].Y);
end;

procedure TSkPathBuilder.MoveTo(const P: TSkPoint);
begin
  MoveTo(P.X, P.Y);
end;

procedure TSkPathBuilder.MoveTo(X, Y: Single);
begin
  { of two moves in a row only the last one counts }
  if (FVerbCount > 0) and (FVerbs[FVerbCount - 1] = kSkMove) then
  begin
    FPoints[FPointCount - 1].SetXY(X, Y);
    Exit;
  end;
  { where a close goes back to }
  FLastMove := FPointCount;
  PushPoint(TSkPoint.Make(X, Y));
  PushVerb(kSkMove);
  FShape := kSkGeneralPath;
  FConvexity := kSkConvexityUnknown;
end;

procedure TSkPathBuilder.LineTo(const P: TSkPoint);
begin
  LineTo(P.X, P.Y);
end;

{ the pen draws up to there }
procedure TSkPathBuilder.LineTo(X, Y: Single);
begin
  EnsureMove;
  PushPoint(TSkPoint.Make(X, Y));
  PushVerb(kSkLine);
end;

procedure TSkPathBuilder.QuadTo(const P1, P2: TSkPoint);
begin
  QuadTo(P1.X, P1.Y, P2.X, P2.Y);
end;

{ a parabola }
procedure TSkPathBuilder.QuadTo(X1, Y1, X2, Y2: Single);
begin
  EnsureMove;
  PushPoint(TSkPoint.Make(X1, Y1));
  PushPoint(TSkPoint.Make(X2, Y2));
  PushVerb(kSkQuad);
end;

{ a part of an ellipse }
procedure TSkPathBuilder.ConicTo(const P1, P2: TSkPoint; W: Single);
begin
  EnsureMove;
  PushPoint(P1);
  PushPoint(P2);
  { with a weight of 1 it is the simpler curve }
  if W = 1 then
    PushVerb(kSkQuad)
  else if SkIsFinite(W) then
  begin
    PushVerb(kSkConic);
    PushConic(W);
  end
  else
  begin
    { a broken weight leaves only lines }
    PushVerb(kSkLine);
    PushVerb(kSkLine);
  end;
end;

procedure TSkPathBuilder.CubicTo(const P1, P2, P3: TSkPoint);
begin
  CubicTo(P1.X, P1.Y, P2.X, P2.Y, P3.X, P3.Y);
end;

{ the curve that most programs draw with }
procedure TSkPathBuilder.CubicTo(X1, Y1, X2, Y2, X3, Y3: Single);
begin
  EnsureMove;
  PushPoint(TSkPoint.Make(X1, Y1));
  PushPoint(TSkPoint.Make(X2, Y2));
  PushPoint(TSkPoint.Make(X3, Y3));
  PushVerb(kSkCubic);
end;

{ closing twice changes nothing }
procedure TSkPathBuilder.Close;
begin
  if (FVerbCount > 0) and (FVerbs[FVerbCount - 1] <> kSkClose) then
  begin
    EnsureMove;
    PushVerb(kSkClose);
  end;
end;

{ ---- arcs -------------------------------------------------------------------------- }

const
  kSinCosNearlyZero: Single = 1 / 65536;
  kPi: Single = 3.14159265;

{ so that right angles are exact }
function SinSnapToZero(X: Single): Single;
begin
  Result := SinF(X);
  if Abs(Result) <= kSinCosNearlyZero then
    Result := 0;
end;

{ the same for the other one }
function CosSnapToZero(X: Single): Single;
begin
  Result := CosF(X);
  if Abs(Result) <= kSinCosNearlyZero then
    Result := 0;
end;

{ half a turn is pi }
function ToRadians(Degrees: Single): Single; inline;
const
  kFactor: Single = 3.14159265 / 180;
begin
  Result := Degrees * kFactor;
end;

{ a part of an oval, from one angle to another }
procedure TSkPathBuilder.ArcTo(const Oval: TSkRect; StartAngle, SweepAngle: Single; ForceMoveTo: Boolean);
var
  StartV, StopV, Single_: TSkPoint;
  Direction: TSkPathDirection;
  StopRad, Delta, EndAngle: Single;
  Conics: array[0..kMaxConicsForArc - 1] of TSkConic;
  M: TSkMatrix;
  I, Count: LongInt;

  procedure AddFirst(const P: TSkPoint);
  var
    Last: TSkPoint;
  begin
    { a new contour }
    if ForceMoveTo then
    begin
      MoveTo(P);
      Exit;
    end;
    { or a line to where the arc begins }
    Last := FPoints[FPointCount - 1];
    { no line to where it already is }
    if not (SkNearlyEqual(Last.X, P.X) and SkNearlyEqual(Last.Y, P.Y)) then
      LineTo(P);
  end;

begin
  if (Oval.Width < 0) or (Oval.Height < 0) then
    Exit;
  StartAngle := FMod(Double(StartAngle), 360);
  { without a contour one has to be started }
  if FVerbCount = 0 then
    ForceMoveTo := True;
  { nothing to go along }
  if (SweepAngle = 0) and ((StartAngle = 0) or (StartAngle = 360)) or
    (Oval.Width = 0) and (Oval.Height = 0) then
  begin
    if (SweepAngle = 0) and ((StartAngle = 0) or (StartAngle = 360)) then
      Single_.SetXY(Oval.Right, Oval.CenterY)
    else
      { by all rules this is a point }
      Single_.SetXY(Oval.Right, Oval.Top);
    if ForceMoveTo then
      MoveTo(Single_)
    else
      LineTo(Single_);
    Exit;
  end;
  { both ends on a circle of radius 1 }
  StartV.SetXY(CosSnapToZero(ToRadians(StartAngle)), SinSnapToZero(ToRadians(StartAngle)));
  StopRad := ToRadians(StartAngle + SweepAngle);
  StopV.SetXY(CosSnapToZero(StopRad), SinSnapToZero(StopRad));
  { nearly all the way round: the two must not be the same }
  if (StartV = StopV) and (Abs(SweepAngle) < 360) and (Abs(SweepAngle) > 359) then
  begin
    Delta := 1 / 512;
    if SweepAngle < 0 then
      Delta := -Delta;
    repeat
      StopRad := StopRad - Delta;
      StopV.SetXY(CosSnapToZero(StopRad), SinSnapToZero(StopRad));
    until StartV <> StopV;
  end;
  if SweepAngle > 0 then
    Direction := kSkPathCW
  else
    Direction := kSkPathCCW;
  { so short that only its end is left }
  if StartV = StopV then
  begin
    EndAngle := ToRadians(StartAngle + SweepAngle);
    Single_.SetXY(Oval.CenterX + Oval.Width / 2 * CosF(EndAngle),
      Oval.CenterY + Oval.Height / 2 * SinF(EndAngle));
    AddFirst(Single_);
    Exit;
  end;
  { the circle becomes the oval }
  M := TSkMatrix.Scale(Oval.Width * 0.5, Oval.Height * 0.5);
  M.PostTranslate(Oval.CenterX, Oval.CenterY);
  { at most five curves for all of it }
  Count := TSkConic.BuildUnitArc(StartV, StopV, Direction, M, @Conics[0]);
  { it is too short for a curve }
  if Count = 0 then
  begin
    AddFirst(M.MapPoint(StopV));
    Exit;
  end;
  AddFirst(Conics[0].Pts[0]);
  { one after the other }
  for I := 0 to Count - 1 do
    ConicTo(Conics[I].Pts[1], Conics[I].Pts[2], Conics[I].W);
end;

{ a round corner between two lines }
procedure TSkPathBuilder.ArcTo(const P1, P2: TSkPoint; Radius: Single);
var
  Start, After: TSkPoint;
  BX, BY, AX, AY, L, CosH, SinH: Double;
  Distance, Weight: Single;
begin
  EnsureMove;
  { a sharp corner }
  if Radius = 0 then
  begin
    LineTo(P1);
    Exit;
  end;
  { from here }
  Start := FPoints[FPointCount - 1];
  { the differences are of short numbers }
  BX := Single(P1.X - Start.X);
  BY := Single(P1.Y - Start.Y);
  { both directions are made as long as 1 }
  L := Sqrt(BX * BX + BY * BY);
  BX := BX / L;
  BY := BY / L;
  AX := Single(P2.X - P1.X);
  AY := Single(P2.Y - P1.Y);
  L := Sqrt(AX * AX + AY * AY);
  AX := AX / L;
  AY := AY / L;
  { the angle between the two lines }
  CosH := BX * AX + BY * AY;
  SinH := BX * AY - BY * AX;
  { there is no corner on a straight line }
  if not (SkIsFinite(BX) and SkIsFinite(BY) and SkIsFinite(AX) and SkIsFinite(AY)) or
    SkNearlyZero(Single(SinH)) then
  begin
    LineTo(P1);
    Exit;
  end;
  { how far from the corner the curve begins }
  Distance := Abs(Single(Radius * (1 - CosH) / SinH));
  After.SetXY(AX, AY);
  After.SetLength(Distance);
  LineTo(P1.X - Distance * BX, P1.Y - Distance * BY);
  { the weight comes from half of the angle }
  Weight := 0.5 + CosH * 0.5;
  Weight := Sqrt(Weight);
  { one curve is enough, as it is less than half a turn }
  ConicTo(P1, P1 + After, Weight);
end;

{ the numbers of svg: radii, angle, which one, and the end }
procedure TSkPathBuilder.ArcTo(const Radii: TSkPoint; Angle: Single; Size: TSkArcSize;
  Sweep: TSkPathDirection; const EndPoint: TSkPoint);
var
  Src, U, Mapped: array[0..1] of TSkPoint;
  RX, RY, RadiiScale, D, Factor, Theta1, Theta2, ThetaArc, ThetaWidth, T, StartTheta, EndTheta: Single;
  SinEnd, CosEnd, W: Single;
  M: TSkMatrix;
  Half, Middle, Delta, Center: TSkPoint;
  I, Segments: LongInt;
  ExpectIntegers: Boolean;

  function IsWhole(X: Single): Boolean;
  begin
    Result := X = SkFloor(X);
  end;

begin
  { the arc begins where the pen is }
  EnsureMove;
  Src[0] := FPoints[FPointCount - 1];
  Src[1] := EndPoint;
  { nothing to bend }
  if (Radii.X = 0) or (Radii.Y = 0) or (Src[0] = Src[1]) then
  begin
    LineTo(EndPoint);
    Exit;
  end;
  RX := Abs(Radii.X);
  RY := Abs(Radii.Y);
  Half := (Src[0] - Src[1]) * 0.5;
  M := TSkMatrix.RotateDeg(-Angle);
  Middle := M.MapPoint(Half);
  { radii that are too short to reach are made longer }
  RadiiScale := Middle.X * Middle.X / (RX * RX) + Middle.Y * Middle.Y / (RY * RY);
  if RadiiScale > 1 then
  begin
    RadiiScale := Sqrt(RadiiScale);
    RX := RX * RadiiScale;
    RY := RY * RadiiScale;
  end;
  { with this the oval is a circle of radius 1 }
  M := TSkMatrix.Scale(1 / RX, 1 / RY);
  M.PreConcat(TSkMatrix.RotateDeg(-Angle));
  M.MapPoints(@U[0], @Src[0], 2);
  Delta := U[1] - U[0];
  D := Delta.X * Delta.X + Delta.Y * Delta.Y;
  { how far the center is from the middle between both points }
  Factor := Sqrt(SkMax(1 / D - Single(0.25), 0));
  { there are two such centers }
  if (Sweep = kSkPathCCW) <> (Size = kSkLargeArc) then
    Factor := -Factor;
  Delta := Delta * Factor;
  Center := (U[0] + U[1]) * 0.5;
  Center.Offset(-Delta.Y, Delta.X);
  U[0] := U[0] - Center;
  U[1] := U[1] - Center;
  { the angles of both ends }
  Theta1 := Atan2F(U[0].Y, U[0].X);
  Theta2 := Atan2F(U[1].Y, U[1].X);
  ThetaArc := Theta2 - Theta1;
  { the way round that was asked for }
  if (ThetaArc < 0) and (Sweep = kSkPathCW) then
    ThetaArc := ThetaArc + kPi * 2
  else if (ThetaArc > 0) and (Sweep <> kSkPathCW) then
    ThetaArc := ThetaArc - kPi * 2;
  { very short ones come from rounding }
  if Abs(ThetaArc) < kPi / (1000 * 1000) then
  begin
    LineTo(EndPoint);
    Exit;
  end;
  M := TSkMatrix.RotateDeg(Angle);
  M.PreScale(RX, RY);
  { a third of a circle at most }
  Segments := SkCeilToInt(Abs(ThetaArc / (2 * kPi / 3)));
  ThetaWidth := ThetaArc / Segments;
  T := TanF(Single(0.5) * ThetaWidth);
  if not SkIsFinite(T) then
    Exit;
  StartTheta := Theta1;
  W := Sqrt(Single(0.5) + CosF(ThetaWidth) * Single(0.5));
  { a quarter of a circle between whole numbers is to have whole numbers }
  ExpectIntegers := SkNearlyZero(kPi / 2 - Abs(ThetaWidth)) and IsWhole(RX) and IsWhole(RY) and
    IsWhole(EndPoint.X) and IsWhole(EndPoint.Y);
  for I := 0 to Segments - 1 do
  begin
    EndTheta := StartTheta + ThetaWidth;
    SinEnd := SinSnapToZero(EndTheta);
    CosEnd := CosSnapToZero(EndTheta);
    U[1].SetXY(CosEnd, SinEnd);
    { where it ends, and then what it bends towards }
    U[1] := U[1] + Center;
    U[0] := U[1];
    U[0].Offset(T * SinEnd, -T * CosEnd);
    { and now on the ellipse }
    M.MapPoints(@Mapped[0], @U[0], 2);
    { the caller had whole numbers }
    if ExpectIntegers then
    begin
      Mapped[0].SetXY(SkRound(Mapped[0].X), SkRound(Mapped[0].Y));
      Mapped[1].SetXY(SkRound(Mapped[1].X), SkRound(Mapped[1].Y));
    end;
    ConicTo(Mapped[0], Mapped[1], W);
    StartTheta := EndTheta;
  end;
  { exactly where it was asked to end }
  FPoints[FPointCount - 1] := EndPoint;
end;

procedure TSkPathBuilder.AddArc(const Oval: TSkRect; StartAngle, SweepAngle: Single);
var
  Quarters, Whole, Start: Single;
  Direction: TSkPathDirection;
begin
  if Oval.IsEmpty or (SweepAngle = 0) then
    Exit;
  if Abs(SweepAngle) >= 360 then
  begin
    { all the way round, and from one of the four points of an oval }
    Quarters := StartAngle / 90;
    Whole := SkRound(Quarters);
    if SkNearlyEqual(Quarters - Whole, 0) then
    begin
      { ovals begin at the top, and arcs at the right }
      Start := FMod(Double(Whole) + 1, 4);
      if Start < 0 then
        Start := Start + 4;
      if SweepAngle > 0 then
        Direction := kSkPathCW
      else
        Direction := kSkPathCCW;
      AddOval(Oval, Direction, FloatToInt(Start));
      Exit;
    end;
  end;
  { all others }
  ArcTo(Oval, StartAngle, SweepAngle, True);
end;

{ ---- adding shapes ----------------------------------------------------------------- }

{ the points are copied }
procedure TSkPathBuilder.AddRaw(const Src: TSkPathRaw);
var
  Iter: TSkPathIter;
  P: PSkPoint;
begin
  Reserve(Src.PointCount, Src.VerbCount, Src.ConicCount);
  Iter := Src.Iter;
  while Iter.Next do
  begin
    P := Iter.Points;
    { each verb with its points }
    case Iter.Verb of
      kSkMove: MoveTo(P[0]);
      kSkLine: LineTo(P[1]);
      kSkQuad: QuadTo(P[1], P[2]);
      kSkConic: ConicTo(P[1], P[2], Iter.Weight);
      kSkCubic: CubicTo(P[1], P[2], P[3]);
      kSkClose: Close;
    end;
  end;
  { going over them leaves out a move at the end }
  if (Src.VerbCount > 0) and (Src.Verbs[Src.VerbCount - 1] = kSkMove) and
    ((FVerbCount = 0) or (FVerbs[FVerbCount - 1] <> kSkMove)) then
    MoveTo(Src.Points[Src.PointCount - 1]);
end;

{ as a contour of its own }
procedure TSkPathBuilder.AddRect(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
var
  Shape: TRawShape;
  WasEmpty: Boolean;
begin
  WasEmpty := FSegmentMask = 0;
  Shape.SetRect(R, Direction, Start);
  AddRaw(Shape.Raw);
  { nothing else is there, so its shape is known }
  if WasEmpty then
    FConvexity := kDirectionConvexity[Direction];
end;

{ four curves }
procedure TSkPathBuilder.AddOval(const R: TSkRect; Direction: TSkPathDirection; Start: LongInt);
var
  Shape: TRawShape;
  WasEmpty: Boolean;
begin
  WasEmpty := FSegmentMask = 0;
  Shape.SetOval(R, Direction, Start);
  AddRaw(Shape.Raw);
  { next to something else it is no longer just an oval }
  if not WasEmpty then
    Exit;
  { remembered, as ovals are drawn faster }
  FShape := kSkOvalPath;
  FDirection := Direction;
  FStart := Start mod 4;
  FConvexity := kDirectionConvexity[Direction];
end;

{ with round corners }
procedure TSkPathBuilder.AddRRect(const R: TSkRRect; Direction: TSkPathDirection; Start: LongInt);
var
  Shape: TRawShape;
  WasEmpty: Boolean;
begin
  Start := RRectStart(Direction, Start);
  { one of the simpler shapes }
  if R.IsRect or R.IsEmpty then
  begin
    AddRect(R.Rect, Direction, (Start + 1) div 2);
    Exit;
  end;
  if R.IsOval then
  begin
    AddOval(R.Rect, Direction, Start div 2);
    Exit;
  end;
  WasEmpty := FSegmentMask = 0;
  Shape.SetRRect(R, Direction, Start);
  AddRaw(Shape.Raw);
  { next to something else it is no longer just this shape }
  if not WasEmpty then
    Exit;
  { remembered as well }
  FShape := kSkRRectPath;
  FDirection := Direction;
  FStart := Start;
  FConvexity := kDirectionConvexity[Direction];
end;

{ an oval that is as wide as it is high }
procedure TSkPathBuilder.AddCircle(const Center: TSkPoint; Radius: Single; Direction: TSkPathDirection);
begin
  if Radius >= 0 then
    AddOval(TSkRect.MakeLTRB(Center.X - Radius, Center.Y - Radius, Center.X + Radius, Center.Y + Radius),
      Direction);
end;

{ lines through all points }
procedure TSkPathBuilder.AddPolygon(P: PSkPoint; Count: LongInt; Closed: Boolean);
var
  I: LongInt;
begin
  if Count = 0 then
    Exit;
  MoveTo(P[0]);
  for I := 1 to Count - 1 do
    LineTo(P[I]);
  { back to the first one }
  if Closed then
    Close;
end;

{ only moved }
procedure TSkPathBuilder.AddPath(const Src: TSkPath; DX, DY: Single; Mode: TSkAddPathMode);
begin
  AddPath(Src, TSkMatrix.Translate(DX, DY), Mode);
end;

{ all of another path, after a matrix }
procedure TSkPathBuilder.AddPath(const Src: TSkPath; const M: TSkMatrix; Mode: TSkAddPathMode);
var
  Kept: TSkPathFillType;
  Iter: TSkPathIter;
  Mapped: array[0..2] of TSkPoint;
  Last: TSkPoint;
  FirstVerb: Boolean;
  N, I: LongInt;
begin
  if Src.IsEmpty then
    Exit;
  { nothing is there yet, so Src is taken as it is }
  if ((Mode = kSkAppendPath) and (FVerbCount <= 1) or (FVerbCount = 0)) and M.IsIdentity then
  begin
    Kept := FillType;
    Assign(Src);
    FillType := Kept;
    Exit;
  end;
  FConvexity := kSkConvexityUnknown;
  if (Mode = kSkAppendPath) and not M.HasPerspective then
  begin
    { a move that nothing follows }
    if (FVerbCount > 0) and (FVerbs[FVerbCount - 1] = kSkMove) then
    begin
      Dec(FVerbCount);
      Dec(FPointCount);
    end;
    Reserve(Length(Src.FPoints), Length(Src.FVerbs), Length(Src.FConics));
    { all of the points at once }
    M.MapPoints(@FPoints[FPointCount], @Src.FPoints[0], Length(Src.FPoints));
    { the verbs stay the same }
    for I := 0 to High(Src.FVerbs) do
    begin
      if Src.FVerbs[I] = kSkMove then
        { where the contour began }
        FLastMove := FPointCount;
      Inc(FPointCount, kSkPointsOfVerb[Src.FVerbs[I]]);
      PushVerb(Src.FVerbs[I]);
    end;
    { and so do the weights }
    for I := 0 to High(Src.FConics) do
      PushConic(Src.FConics[I]);
    FShape := kSkGeneralPath;
    Exit;
  end;
  FirstVerb := True;
  Iter := Src.Iter;
  while Iter.Next do
  begin
    { how many points this verb has }
    N := kSkPointsOfVerb[Iter.Verb];
    if Iter.Verb = kSkMove then
      M.MapPoints(@Mapped[0], Iter.Points, 1)
    else if N > 0 then
      M.MapPoints(@Mapped[0], Iter.Points + 1, N);
    case Iter.Verb of
      kSkMove:
        if FirstVerb and (Mode = kSkExtendPath) and (FVerbCount > 0) then
        begin
          { goes on from the last contour, or starts where that one did if it was closed }
          EnsureMove;
          { a line between them, if there is a gap }
          if not LastPoint(Last) or (Last <> Mapped[0]) then
            LineTo(Mapped[0]);
        end
        else
          MoveTo(Mapped[0]);
      { all other verbs as they are }
      kSkLine: LineTo(Mapped[0]);
      kSkQuad: QuadTo(Mapped[0], Mapped[1]);
      kSkConic: ConicTo(Mapped[0], Mapped[1], Iter.Weight);
      kSkCubic: CubicTo(Mapped[0], Mapped[1], Mapped[2]);
      kSkClose: Close;
    end;
    { only the very first one can be joined }
    FirstVerb := False;
  end;
end;

{ the way back along a path, for the other side of a line }
procedure TSkPathBuilder.ReversePathTo(const Src: TSkPath);
var
  P: PSkPoint;
  I, Conic: LongInt;
begin
  if Src.IsEmpty then
    Exit;
  { from the last point to the first }
  P := @Src.FPoints[High(Src.FPoints)];
  Conic := Length(Src.FConics);
  { verb by verb from the end }
  for I := High(Src.FVerbs) downto 0 do
  begin
    Dec(P, kSkPointsOfVerb[Src.FVerbs[I]]);
    case Src.FVerbs[I] of
      { the contour is done }
      kSkMove: Exit;
      kSkLine: LineTo(P[0]);
      kSkQuad: QuadTo(P[1], P[0]);
      kSkConic:
        begin
          { the points in the other order }
          Dec(Conic);
          ConicTo(P[1], P[0], Src.FConics[Conic]);
        end;
      kSkCubic: CubicTo(P[2], P[1], P[0]);
    end;
  end;
end;

{ all contours in the other direction }
procedure TSkPathBuilder.ReverseAddPath(const Src: TSkPath);
var
  P: PSkPoint;
  I, Conic: LongInt;
  NeedMove, NeedClose: Boolean;
begin
  if Src.IsEmpty then
    Exit;
  { behind the last point }
  P := PSkPoint(@Src.FPoints[0]) + Length(Src.FPoints);
  Conic := Length(Src.FConics);
  NeedMove := True;
  NeedClose := False;
  for I := High(Src.FVerbs) downto 0 do
  begin
    { each contour starts where it ended }
    if NeedMove then
    begin
      Dec(P);
      MoveTo(P^);
      NeedMove := False;
    end;
    { to the first point of this verb }
    Dec(P, kSkPointsOfVerb[Src.FVerbs[I]]);
    case Src.FVerbs[I] of
      kSkMove:
        begin
          { it was closed, so it is closed again }
          if NeedClose then
          begin
            Close;
            NeedClose := False;
          end;
          NeedMove := True;
          { the point of the move is what the contour ended with }
          Inc(P);
        end;
      kSkLine: LineTo(P[0]);
      kSkQuad: QuadTo(P[1], P[0]);
      kSkConic:
        begin
          Dec(Conic);
          ConicTo(P[1], P[0], Src.FConics[Conic]);
        end;
      kSkCubic: CubicTo(P[2], P[1], P[0]);
      { closed at the end, once it is known where that is }
      kSkClose: NeedClose := True;
    end;
  end;
end;

{ only the points move }
procedure TSkPathBuilder.Offset(DX, DY: Single);
var
  I: LongInt;
begin
  for I := 0 to FPointCount - 1 do
    FPoints[I].Offset(DX, DY);
end;

{ in perspective a curve of four points is not one any more: it is cut first }
procedure SubdivideCubicTo(var Builder: TSkPathBuilder; P: PSkPoint; Level: LongInt);
var
  Halves: array[0..6] of TSkPoint;
begin
  { cut often enough }
  if Level = 0 then
  begin
    Builder.CubicTo(P[1], P[2], P[3]);
    Exit;
  end;
  { in the middle, and each half again }
  SkChopCubicAtHalf(P, @Halves[0]);
  SubdivideCubicTo(Builder, @Halves[0], Level - 1);
  SubdivideCubicTo(Builder, @Halves[3], Level - 1);
end;

{ changes all that is there so far }
procedure TSkPathBuilder.Transform(const M: TSkMatrix);
var
  Src, Clipped: TSkPath;
  Iter: TSkPathIter;
  P: PSkPoint;
begin
  if M.IsIdentity or IsEmpty then
    Exit;
  { curves change their weights then }
  if M.HasPerspective then
  begin
    { it is built again }
    Src := Detach;
    FillType := Src.FillType;
    { without what is behind the eye }
    if SkPerspectiveClip(Src, M, Clipped) then
      Src := Clipped;
    Iter := Src.Iter;
    while Iter.Next do
    begin
      P := Iter.Points;
      case Iter.Verb of
        kSkMove: MoveTo(P[0]);
        kSkLine: LineTo(P[1]);
        { a parabola becomes an ellipse or something else }
        kSkQuad: ConicTo(P[1], P[2], TSkConic.TransformW(P, 1, M));
        kSkConic: ConicTo(P[1], P[2], TSkConic.TransformW(P, Iter.Weight, M));
        { there are no curves of this kind with weights }
        kSkCubic: SubdivideCubicTo(Self, P, 2);
        kSkClose: Close;
      end;
    end;
  end
  else
  begin
    { the shape may be another one now }
    if not M.RectStaysRect or not AreAxisAligned(Pointer(FPoints), FPointCount) then
    begin
      FShape := kSkGeneralPath;
      if SkIsConvex(FConvexity) then
        FConvexity := kSkConvexityUnknown;
    end;
    { where it starts has changed }
    if FShape <> kSkGeneralPath then
      TransformDirectionAndStart(M, FShape = kSkRRectPath, FDirection, FStart);
  end;
  { the points themselves }
  M.MapPoints(Pointer(FPoints), Pointer(FPoints), FPointCount);
end;

{ a view of what is there now }
function TSkPathBuilder.Raw: TSkPathRaw;
begin
  Result.Points := Pointer(FPoints);
  Result.PointCount := FPointCount;
  Result.Verbs := Pointer(FVerbs);
  Result.VerbCount := FVerbCount;
  Result.Conics := Pointer(FConics);
  Result.ConicCount := FConicCount;
  Result.FillType := FillType;
  Result.Convexity := FConvexity;
  Result.SegmentMask := FSegmentMask;
end;

{ a path from what is there. The builder can go on }
function TSkPathBuilder.Snapshot: TSkPath;
begin
  Result := Snapshot(TSkMatrix.Identity);
end;

{ the same after a matrix }
function TSkPathBuilder.Snapshot(const M: TSkMatrix): TSkPath;
var
  R: TSkPathRaw;
begin
  R := Raw;
  { a broken number breaks the whole path }
  if TrimmedBounds(R.Points, R.PointCount, R.Verbs, R.VerbCount, R.Bounds) then
  begin
    Result := MakeTransformed(R, M);
    if (FShape <> kSkGeneralPath) and Result.IsFinite then
      Result.SetupShape(FShape, FDirection, FStart);
  end
  else
    { nobody can draw it, but nothing breaks either }
    Result := FailedPath(FillType);
  Result.IsVolatile := IsVolatile;
end;

{ a path, and the builder is empty again }
function TSkPathBuilder.Detach: TSkPath;
begin
  Result := Snapshot;
  Reset;
end;

function TSkPathBuilder.Detach(const M: TSkMatrix): TSkPath;
begin
  Result := Snapshot(M);
  Reset;
end;

procedure TSkPath.AddTo(var Hash: TContentHash);
begin
  Hash.Add(Ord(FillType));
  Hash.AddBytes(Pointer(FPoints), Length(FPoints) * SizeOf(TSkPoint));
  Hash.AddBytes(Pointer(FVerbs), Length(FVerbs) * SizeOf(TSkPathVerb));
  Hash.AddBytes(Pointer(FConics), Length(FConics) * SizeOf(Single));
end;

end.
