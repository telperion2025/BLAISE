{ blink.canvas_path - the path that a canvas draws, and Path2D. After Chromium 150's
  third_party/blink/renderer/modules/canvas/canvas2d/canvas_path.*, path_2d.* and
  third_party/blink/renderer/platform/geometry/path_builder.cc. Copyright (C) 2006, 2007, 2009, 2010, 2011, 2012 Apple
  Inc., 2012, 2013 Adobe Systems Incorporated, The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE. What is different here:
  - A line or a circle alone is a path like all others, and is only recognised when it is drawn. }
unit blink.canvas_path;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.path, skia.rect, blink.affine_transform, blink.script_wrappable;

type
  { What Path2D and the contexts of a canvas have in common: a path and the methods that add to it. A context overrides
    the two functions about its transform. }
  TCanvasPath = class(TScriptWrappable)
  public
    Path: TSkPathBuilder;
    { with one that cannot be undone, points are taken as they end up }
    function IsTransformInvertible: Boolean; virtual;
    function Matrix: TAffineTransform; virtual;
    procedure MoveTo(X, Y: Double);
    procedure LineTo(X, Y: Double);
    { a line alone, which has nothing within }
    function IsLine(out A, B: TSkPoint): Boolean;
  end;

  TPath2D = class(TCanvasPath)
  public
    function IdlInterface: LongInt; override;
  end;

{ False if it is no number, or too large for a Single }
function AsSingle(Value: Double; out S: Single): Boolean;
{ the nearest that there is }
function ClampToSingle(Value: Double): Single;

procedure RegisterCanvasPaths;

implementation

uses
  Math, SysUtils, gfx.geometry, skia.geometry, skia.matrix, skia.rrect, blink.dom_geometry, blink.idl, blink.reflection,
  blink.svg_path, blink.v8_binding;

const
  kTwoPi: Single = 2 * Pi;
  kHalfPi: Single = Pi / 2;

{$Q-}{$R-}

{ Scripts have Double, Skia has Single. }
function AsSingle(Value: Double; out S: Single): Boolean;
begin
  S := 0;
  Result := not IsNan(Value) and (Abs(Value) <= MaxSingle);
  if Result then
    S := Value;
end;

{ Not a number is 0. }
function ClampToSingle(Value: Double): Single;
begin
  if IsNan(Value) then
    Result := 0
  else if Value > MaxSingle then
    Result := MaxSingle
  else if Value < -MaxSingle then
    Result := -MaxSingle
  else
    Result := Value;
end;

{ --- TCanvasPath --- }

function TCanvasPath.IsTransformInvertible: Boolean;
begin
  Result := True;
end;

function TCanvasPath.Matrix: TAffineTransform;
begin
  Result := TAffineTransform.Identity;
end;

{ Where a point goes in the path. The path of a context is in its own coordinates, but if these cannot be undone, all
  points are put where they would be seen. }
function Placed(P: TCanvasPath; X, Y: Single): TSkPoint;
var
  Q: TPointF;
begin
  if not P.IsTransformInvertible then
  begin
    Q := P.Matrix.MapPoint(TPointF.Create(X, Y));
    X := Q.X;
    Y := Q.Y;
  end;
  Result.X := X;
  Result.Y := Y;
end;

{ A number that is none makes the call do nothing, as in all of these methods. }
procedure TCanvasPath.MoveTo(X, Y: Double);
var
  FX, FY: Single;
begin
  if AsSingle(X, FX) and AsSingle(Y, FY) then
    Path.MoveTo(Placed(Self, FX, FY));
end;

{ The first line of a path only sets its start. }
procedure TCanvasPath.LineTo(X, Y: Double);
var
  FX, FY: Single;
begin
  if not AsSingle(X, FX) or not AsSingle(Y, FY) then
    Exit;
  if Path.IsEmpty then
    Path.MoveTo(Placed(Self, FX, FY));
  Path.LineTo(Placed(Self, FX, FY));
end;

{ One start and one line, so nothing else can be in it. }
function TCanvasPath.IsLine(out A, B: TSkPoint): Boolean;
var
  Verb: TSkPathVerb;
begin
  A := Default(TSkPoint);
  B := A;
  Result := (Path.VerbCount = 2) and (Path.PointCount = 2) and Path.LastVerb(Verb) and (Verb = kSkLine);
  if Result then
  begin
    A := Path.Points[0];
    B := Path.Points[1];
  end;
end;

function TPath2D.IdlInterface: LongInt;
begin
  Result := iPath2D;
end;

{ --- what scripts do with them --- }

{ The path that the script has called. }
function PathOf(C: TCall): TCanvasPath; inline;
begin
  Result := TCanvasPath(C.This);
end;

{ The arguments. False if one of them is no number. }
function TakeSingles(C: TCall; Count: LongInt; out S: array of Single): Boolean;
var
  I: LongInt;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if not AsSingle(C.Number(I), S[I]) then
      Result := False;
end;

{ A line that ends where it began becomes a point. }
procedure ClosePath(C: TCall);
var
  P: TCanvasPath;
  A, B: TSkPoint;
begin
  P := PathOf(C);
  if P.Path.IsEmpty then
    Exit;
  if P.IsLine(A, B) and (A.X = B.X) and (A.Y = B.Y) then
  begin
    P.Path.Reset;
    P.MoveTo(A.X, A.Y);
    Exit;
  end;
  P.Path.Close;
end;

procedure CallMoveTo(C: TCall);
begin
  PathOf(C).MoveTo(C.Number(0), C.Number(1));
end;

procedure CallLineTo(C: TCall);
begin
  PathOf(C).LineTo(C.Number(0), C.Number(1));
end;

{ Without a start, the curve starts at its first control point. }
procedure QuadraticCurveTo(C: TCall);
var
  P: TCanvasPath;
  S: array[0..3] of Single;
begin
  P := PathOf(C);
  if not TakeSingles(C, 4, S) then
    Exit;
  if P.Path.IsEmpty then
    P.Path.MoveTo(S[0], S[1]);
  P.Path.QuadTo(Placed(P, S[0], S[1]), Placed(P, S[2], S[3]));
end;

procedure BezierCurveTo(C: TCall);
var
  P: TCanvasPath;
  S: array[0..5] of Single;
begin
  P := PathOf(C);
  if not TakeSingles(C, 6, S) then
    Exit;
  if P.Path.IsEmpty then
    P.Path.MoveTo(S[0], S[1]);
  P.Path.CubicTo(Placed(P, S[0], S[1]), Placed(P, S[2], S[3]), Placed(P, S[4], S[5]));
end;

{ The error for a radius less than 0. }
procedure ThrowNegative(C: TCall; const What: UnicodeString; Radius: Single);
begin
  C.Throw(TDOMExceptionCode.kIndexSizeError, What + ' (' + NumberText(Radius) + ') is negative.');
end;

{ A round corner between the line to A and the one from there to B. If there is no corner, or no radius, it is a line. }
procedure CallArcTo(C: TCall);
var
  P: TCanvasPath;
  S: array[0..4] of Single;
  A, B, Current: TSkPoint;
begin
  P := PathOf(C);
  if not TakeSingles(C, 5, S) then
    Exit;
  if S[4] < 0 then
  begin
    ThrowNegative(C, 'The radius provided', S[4]);
    Exit;
  end;
  A := Placed(P, S[0], S[1]);
  B := Placed(P, S[2], S[3]);
  if not P.Path.LastPoint(Current) then
    P.Path.MoveTo(A)
  else if (A.X = Current.X) and (A.Y = Current.Y) or (A.X = B.X) and (A.Y = B.Y) or (S[4] = 0) then
    P.LineTo(S[0], S[1])
  else
    P.Path.ArcTo(A, B, S[4]);
end;

{ As fmod does it: with the sign of A. }
function Remainder(A, B: Single): Single;
begin
  Result := A - B * Int(Double(A) / B);
end;

{ The first angle from 0 to 2 pi, and the second moves with it. }
procedure CanonicalizeAngle(var StartAngle, EndAngle: Single);
var
  New, Delta: Single;
begin
  New := Remainder(StartAngle, kTwoPi);
  if New < 0 then
  begin
    New := New + kTwoPi;
    if New >= kTwoPi then
      New := New - kTwoPi;
  end;
  Delta := New - StartAngle;
  StartAngle := New;
  EndAngle := EndAngle + Delta;
end;

{ Once round at most, and in the right direction. }
function AdjustEndAngle(StartAngle, EndAngle: Single; Anticlockwise: Boolean): Single;
begin
  Result := EndAngle;
  if not Anticlockwise and (EndAngle - StartAngle >= kTwoPi) then
    Result := StartAngle + kTwoPi
  else if Anticlockwise and (StartAngle - EndAngle >= kTwoPi) then
    Result := StartAngle - kTwoPi
  else if not Anticlockwise and (StartAngle > EndAngle) then
    Result := StartAngle + (kTwoPi - Remainder(StartAngle - EndAngle, kTwoPi))
  else if Anticlockwise and (StartAngle < EndAngle) then
    Result := StartAngle - (kTwoPi - Remainder(EndAngle - StartAngle, kTwoPi));
end;

{ Angles in radians, both already put right. Skia wants degrees and how far it goes. }
procedure AddEllipse(var Path: TSkPathBuilder; X, Y, RadiusX, RadiusY, StartAngle, EndAngle: Single);
var
  Oval: TSkRect;
  From, Sweep, Half: Single;
begin
  Oval := TSkRect.MakeLTRB(X - RadiusX, Y - RadiusY, X + RadiusX, Y + RadiusY);
  From := StartAngle * 180 / Pi;
  Sweep := (EndAngle - StartAngle) * 180 / Pi;
  if Abs(Abs(Sweep) - 360) <= 1 / 4096 then
  begin
    { once round, which an arc alone cannot do }
    Half := 180;
    if Sweep < 0 then
      Half := -180;
    Path.ArcTo(Oval, From, Half, False);
    Path.ArcTo(Oval, From + Half, Half, False);
  end
  else
    Path.ArcTo(Oval, From, Sweep, False);
end;

{ context.arc(): part of a circle, with a line to its start. }
procedure Arc(C: TCall);
var
  P: TCanvasPath;
  S: array[0..4] of Single;
begin
  P := PathOf(C);
  if not TakeSingles(C, 5, S) then
    Exit;
  if S[2] < 0 then
  begin
    ThrowNegative(C, 'The radius provided', S[2]);
    Exit;
  end;
  if not P.IsTransformInvertible then
    Exit;
  { Only a point is left of it. }
  if (S[2] = 0) or (S[3] = S[4]) then
  begin
    P.LineTo(S[0] + S[2] * Cos(S[3]), S[1] + S[2] * Sin(S[3]));
    Exit;
  end;
  CanonicalizeAngle(S[3], S[4]);
  AddEllipse(P.Path, S[0], S[1], S[2], S[2], S[3], AdjustEndAngle(S[3], S[4], C.Flag(5)));
end;

{ One that is so thin that lines are all there is of it. It goes to each quarter on the way, as there it is farthest
  out. }
procedure DegenerateEllipse(P: TCanvasPath; X, Y, RadiusX, RadiusY, Rotation, StartAngle, EndAngle: Single;
  Anticlockwise: Boolean);

  procedure LineToAngle(Angle: Single);
  var
    DX, DY: Double;
  begin
    DX := RadiusX * Cos(Angle);
    DY := RadiusY * Sin(Angle);
    P.LineTo(X + DX * Cos(Rotation) - DY * Sin(Rotation), Y + DX * Sin(Rotation) + DY * Cos(Rotation));
  end;

var
  Angle: Single;
begin
  LineToAngle(StartAngle);
  if (RadiusX = 0) and (RadiusY = 0) or (StartAngle = EndAngle) then
    Exit;
  Angle := StartAngle - Remainder(StartAngle, kHalfPi);
  if not Anticlockwise then
  begin
    Angle := Angle + kHalfPi;
    while Angle < EndAngle do
    begin
      LineToAngle(Angle);
      Angle := Angle + kHalfPi;
    end;
  end
  else
    while Angle > EndAngle do
    begin
      LineToAngle(Angle);
      Angle := Angle - kHalfPi;
    end;
  LineToAngle(EndAngle);
end;

{ context.ellipse(): as an arc, but with two radii and turned. }
procedure Ellipse(C: TCall);
var
  P: TCanvasPath;
  S: array[0..6] of Single;
  Last: Single;
  M: TAffineTransform;
begin
  P := PathOf(C);
  if not TakeSingles(C, 7, S) then
    Exit;
  if S[2] < 0 then
    ThrowNegative(C, 'The major-axis radius provided', S[2])
  else if S[3] < 0 then
    ThrowNegative(C, 'The minor-axis radius provided', S[3]);
  if C.HasThrown or not P.IsTransformInvertible then
    Exit;
  CanonicalizeAngle(S[5], S[6]);
  Last := AdjustEndAngle(S[5], S[6], C.Flag(7));
  if (S[2] = 0) or (S[3] = 0) or (S[5] = Last) then
  begin
    DegenerateEllipse(P, S[0], S[1], S[2], S[3], S[4], S[5], Last, C.Flag(7));
    Exit;
  end;
  if S[4] = 0 then
  begin
    AddEllipse(P.Path, S[0], S[1], S[2], S[3], S[5], Last);
    Exit;
  end;
  { A turned one is added while the path is turned the other way, and then all is turned back. }
  M := TAffineTransform.Translation(S[0], S[1]);
  M.Rotate(S[4] * 180 / Pi);
  P.Path.Transform(M.Inverse.ToSkMatrix);
  AddEllipse(P.Path, 0, 0, S[2], S[3], S[5], Last);
  P.Path.Transform(M.ToSkMatrix);
end;

{ One without any size is only a point. }
procedure Rect(C: TCall);
var
  P: TCanvasPath;
  S: array[0..3] of Single;
begin
  P := PathOf(C);
  if not P.IsTransformInvertible or not TakeSingles(C, 4, S) then
    Exit;
  if (S[2] = 0) and (S[3] = 0) then
    P.MoveTo(S[0], S[1])
  else
    P.Path.AddRect(TSkRect.MakeLTRB(S[0], S[1], S[0] + S[2], S[1] + S[3]));
end;

{ context.roundRect(): with one to four radii, in the order that CSS has for border-radius. }
procedure RoundRect(C: TCall);
type
  TCorner = (kTopLeft, kTopRight, kBottomLeft, kBottomRight);
const
  { which radius each corner has, if there are so many }
  kWhich: array[1..4, TCorner] of Byte = ((0, 0, 0, 0), (0, 1, 1, 0), (0, 1, 1, 2), (0, 1, 3, 2));
var
  P: TCanvasPath;
  S: array[0..3] of Single;
  R: array[0..3] of TSkPoint;
  Corners: array[TCorner] of TSkPoint;
  Corner: TCorner;
  Radii: PIdlValue;
  Count, I: LongInt;
  Clockwise: Boolean;
  Skia: TSkRadii;

  { False if there is nothing to draw }
  { A number, or an object with x and y. False if there is nothing to draw, or after an error. }
  function TakeRadius(const V: TIdlValue; out Radius: TSkPoint): Boolean;
  begin
    Radius := Default(TSkPoint);
    if V.Kind = TIdlKind.kDictionary then
    begin
      Result := AsSingle(V.FieldNumber('x'), Radius.X) and AsSingle(V.FieldNumber('y'), Radius.Y);
      if not Result then
        Exit;
      if Radius.X < 0 then
        C.ThrowRange('X-radius value ' + NumberText(Radius.X) + ' is negative.')
      else if Radius.Y < 0 then
        C.ThrowRange('Y-radius value ' + NumberText(Radius.Y) + ' is negative.');
    end
    else
    begin
      Result := AsSingle(V.Number, Radius.X);
      Radius.Y := Radius.X;
      if Result and (Radius.X < 0) then
        C.ThrowRange('Radius value ' + NumberText(Radius.X) + ' is negative.');
    end;
    Result := Result and not C.HasThrown;
  end;

  { For a rectangle that is drawn from the right or from below. }
  procedure Swap(A, B: TCorner);
  var
    Q: TSkPoint;
  begin
    Q := Corners[A];
    Corners[A] := Corners[B];
    Corners[B] := Q;
  end;

begin
  P := PathOf(C);
  { One radius or a list. }
  Radii := C.Args[4];
  Count := 1;
  if Radii.Kind = TIdlKind.kSequence then
    Count := Length(Radii.Items);
  if (Count < 1) or (Count > 4) then
  begin
    C.ThrowRange(UnicodeString(IntToStr(Count)) + ' radii provided. Between one and four radii are necessary.');
    Exit;
  end;
  if not P.IsTransformInvertible or not TakeSingles(C, 4, S) then
    Exit;
  if Radii.Kind = TIdlKind.kSequence then
  begin
    for I := 0 to Count - 1 do
      if not TakeRadius(Radii.Items[I], R[I]) then
        Exit;
  end
  else if not TakeRadius(Radii^, R[0]) then
    Exit;
  { Without an area there are no corners. }
  if (S[2] = 0) or (S[3] = 0) then
  begin
    P.Path.AddRect(TSkRect.MakeLTRB(S[0], S[1], S[0] + S[2], S[1] + S[3]));
    Exit;
  end;
  for Corner := Low(TCorner) to High(TCorner) do
    Corners[Corner] := R[kWhich[Count, Corner]];
  { Negative sizes: the corners change places, and the path goes round the other way, which matters for the winding
    rule. }
  Clockwise := True;
  if S[2] < 0 then
  begin
    Clockwise := False;
    S[0] := S[0] + S[2];
    S[2] := -S[2];
    Swap(kTopLeft, kTopRight);
    Swap(kBottomLeft, kBottomRight);
  end;
  if S[3] < 0 then
  begin
    Clockwise := not Clockwise;
    S[1] := S[1] + S[3];
    S[3] := -S[3];
    Swap(kTopLeft, kBottomLeft);
    Swap(kTopRight, kBottomRight);
  end;
  Skia[kSkUpperLeft] := Corners[kTopLeft];
  Skia[kSkUpperRight] := Corners[kTopRight];
  Skia[kSkLowerRight] := Corners[kBottomRight];
  Skia[kSkLowerLeft] := Corners[kBottomLeft];
  if Clockwise then
    P.Path.AddRRect(TSkRRect.MakeRectRadii(TSkRect.MakeXYWH(S[0], S[1], S[2], S[3]), Skia), kSkPathCW, 0)
  else
    P.Path.AddRRect(TSkRRect.MakeRectRadii(TSkRect.MakeXYWH(S[0], S[1], S[2], S[3]), Skia), kSkPathCCW, 1);
  { What is drawn next begins at this corner. }
  P.Path.MoveTo(S[0], S[1]);
end;

{ new Path2D(): empty, a copy of another path, or a path as SVG writes it. }
procedure NewPath2D(C: TCall);
var
  P: TPath2D;
  Segments: TSVGPathSegments;
begin
  P := TPath2D.Create;
  if C.Has(0) then
    if C.Args[0].Obj <> nil then
      P.Path := TPath2D(C.Obj(0)).Path
    else
    begin
      ParseSVGPath(C.Text(0), Segments);
      P.Path.AddPath(BuildPath(Segments));
    end;
  C.Return(P);
end;

{ path.addPath(other, matrix) }
procedure AddPath(C: TCall);
var
  M: TDOMMatrix;
  A: TAffineTransform;
begin
  M := MatrixOf(C, C.Args[1]);
  if M = nil then
    Exit;
  A := TAffineTransform.From(M.Matrix);
  if IsNan(A.A + A.B + A.C + A.D + A.E + A.F) or IsInfinite(A.A + A.B + A.C + A.D + A.E + A.F) then
    Exit;
  TPath2D(C.This).Path.AddPath(TPath2D(C.Obj(0)).Path.Snapshot, A.ToSkMatrix);
end;

procedure RegisterCanvasPaths;
begin
  Method(CanvasPath_closePath, ClosePath);
  Method(CanvasPath_moveTo, CallMoveTo);
  Method(CanvasPath_lineTo, CallLineTo);
  Method(CanvasPath_quadraticCurveTo, QuadraticCurveTo);
  Method(CanvasPath_bezierCurveTo, BezierCurveTo);
  Method(CanvasPath_arcTo, CallArcTo);
  Method(CanvasPath_arc, Arc);
  Method(CanvasPath_ellipse, Ellipse);
  Method(CanvasPath_rect, Rect);
  Method(CanvasPath_roundRect, RoundRect);
  Method(Path2D_constructor, NewPath2D);
  Method(Path2D_addPath, AddPath);
end;

end.
