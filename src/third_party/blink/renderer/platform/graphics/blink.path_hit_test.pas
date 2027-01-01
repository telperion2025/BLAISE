{ blink.path_hit_test - whether a point is within a path or on its line. For Path::Contains and Path::StrokeContains of
  platform/geometry/path.* of Blink, Chromium 150.0.7871.323, which ask Skia's SkPath::contains. Copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.
  What is different here: Skia solves the equations of curves; here they are followed in many short steps. A point on
  the edge is always within. }
unit blink.path_hit_test;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  skia.matrix, skia.paint, skia.path, skia.rect;

function PathContains(const Path: TSkPath; const P: TSkPoint; IsEvenOdd: Boolean): Boolean;
{ Matrix is the one that the path is drawn with }
function StrokeContains(const Path: TSkPath; const P: TSkPoint; const Paint: TSkPaint; const Matrix: TSkMatrix):
  Boolean;

implementation

uses
  skia.draw;

const
  kSteps = 64;

{ Is the point inside the shape? A ray is sent from it to the side, and each line of the path that crosses the ray
  counts one up or one down, by its direction. In the end 0 means outside; with the rule "even-odd" only the number of
  crossings matters. Curves are cut into 64 straight pieces. }
function PathContains(const Path: TSkPath; const P: TSkPoint; IsEvenOdd: Boolean): Boolean;
var
  Winding: LongInt;
  IsOnEdge, IsStarted: Boolean;
  X, Y: Double;

  procedure Line(AX, AY, BX, BY: Double);
  var
    Side: Double;
  begin
    { The line is above or below the ray all the way. }
    if (Y < AY) and (Y < BY) or (Y > AY) and (Y > BY) then
      Exit;
    { On which side of the line the point is: the sign tells, and 0 means on it. }
    Side := (BX - AX) * (Y - AY) - (BY - AY) * (X - AX);
    if (Side = 0) and not ((X < AX) and (X < BX)) and not ((X > AX) and (X > BX)) then
      IsOnEdge := True;
    { One end counts and the other does not, so that a ray through a corner of two lines crosses only once. }
    if (AY <= Y) and (BY > Y) and (Side > 0) then
      Inc(Winding)
    else if (AY > Y) and (BY <= Y) and (Side < 0) then
      Dec(Winding);
  end;

var
  Iter: TSkPathIter;
  Q: PSkPoint;
  I: LongInt;
  T, U, W, LastX, LastY, NextX, NextY: Double;
  Start, Last: TSkPoint;
begin
  if Path.IsEmpty or not Path.IsFinite or not Path.Bounds.IsFinite then
    Exit(False);
  { an edge of it still counts }
  if (P.X < Path.Bounds.Left) or (P.X > Path.Bounds.Right) or (P.Y < Path.Bounds.Top) or (P.Y > Path.Bounds.Bottom) then
    Exit(False);
  X := P.X;
  Y := P.Y;
  Start := TSkPoint.Make(0, 0);
  Last := Start;
  Winding := 0;
  IsOnEdge := False;
  IsStarted := False;
  Iter := Path.Iter;
  while Iter.Next do
  begin
    Q := Iter.Points;
    case Iter.Verb of
      kSkMove:
        begin
          { what is within an open line is within it as well }
          if IsStarted then
            Line(Last.X, Last.Y, Start.X, Start.Y);
          IsStarted := True;
          Start := Q[0];
        end;
      kSkLine: Line(Q[0].X, Q[0].Y, Q[1].X, Q[1].Y);
      kSkQuad, kSkConic, kSkCubic:
        begin
          LastX := Q[0].X;
          LastY := Q[0].Y;
          for I := 1 to kSteps do
          begin
            T := I / kSteps;
            U := 1 - T;
            if Iter.Verb = kSkCubic then
            begin
              NextX := U * U * U * Q[0].X + 3 * U * U * T * Q[1].X + 3 * U * T * T * Q[2].X + T * T * T * Q[3].X;
              NextY := U * U * U * Q[0].Y + 3 * U * U * T * Q[1].Y + 3 * U * T * T * Q[2].Y + T * T * T * Q[3].Y;
            end
            else
            begin
              W := 1;
              if Iter.Verb = kSkConic then
                W := Iter.Weight;
              NextX := (U * U * Q[0].X + 2 * U * T * W * Q[1].X + T * T * Q[2].X) / (U * U + 2 * U * T * W + T * T);
              NextY := (U * U * Q[0].Y + 2 * U * T * W * Q[1].Y + T * T * Q[2].Y) / (U * U + 2 * U * T * W + T * T);
            end;
            Line(LastX, LastY, NextX, NextY);
            LastX := NextX;
            LastY := NextY;
          end;
        end;
      kSkClose: Line(Last.X, Last.Y, Start.X, Start.Y);
    end;
    case Iter.Verb of
      kSkMove: Last := Q[0];
      kSkLine: Last := Q[1];
      kSkQuad, kSkConic: Last := Q[2];
      kSkCubic: Last := Q[3];
      kSkClose: Last := Start;
    end;
  end;
  Line(Last.X, Last.Y, Start.X, Start.Y);
  if IsEvenOdd then
    Result := Odd(Winding)
  else
    Result := Winding <> 0;
  Result := Result or IsOnEdge;
end;

{ isPointInStroke(): the line with its width is a shape too. Skia works out its outline, and then it is the same
  question. An outline that overlaps itself is still full, therefore never even-odd. }
function StrokeContains(const Path: TSkPath; const P: TSkPoint; const Paint: TSkPaint; const Matrix: TSkMatrix):
  Boolean;
var
  Outline: TSkPath;
begin
  Result := SkFillPathWithPaint(Path, Paint, Outline, nil, Matrix) and PathContains(Outline, P, False);
end;

end.
