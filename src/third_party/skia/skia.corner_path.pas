{ skia.corner_path - makes the corners of a path round. After src/effects/SkCornerPathEffect.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/skia.txt. }
unit skia.corner_path;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  skia.path;

{ only corners between lines, not those at curves }
function SkRoundCorners(const Src: TSkPath; Radius: Single): TSkPath;

implementation

uses
  skia.rect;

{ the way from A towards B that the corner at A takes. False if there is nothing left between the two corners }
function ComputeStep(const A, B: TSkPoint; Radius: Single; out Step: TSkPoint): Boolean;
var
  Distance, Part: Single;
begin
  { two corners share a side, so each takes no more than half of it }
  Step := TSkPoint.Make(B.X - A.X, B.Y - A.Y);
  Distance := SkDistance(A, B);
  Result := Distance > Radius * 2;
  if Result then
    Part := Radius / Distance
  else
    Part := 0.5;
  Step := TSkPoint.Make(Step.X * Part, Step.Y * Part);
end;

{ is the contour that begins with this verb closed? }
function IsClosedContour(const Verbs: TSkPathVerbArray; Index: LongInt): Boolean;
begin
  { to the next one, or to the end }
  Inc(Index);
  while (Index < Length(Verbs)) and not (Verbs[Index] in [kSkMove, kSkClose]) do
    Inc(Index);
  Result := (Index < Length(Verbs)) and (Verbs[Index] = kSkClose);
end;

{ takes a piece off both lines at each corner and puts a curve there }
function SkRoundCorners(const Src: TSkPath; Radius: Single): TSkPath;
var
  Dst: TSkPathBuilder;
  Iter: TSkPathIter;
  Index: LongInt;
  IsFirst, FollowsMove, FollowsLine, HasStarted: Boolean;
  Start, LastCorner, FirstStep, Step: TSkPoint;

  { a curve stays as it is }
  procedure BeginCurve(const P: TSkPoint);
  begin
    { where a contour starts with a curve, nothing is cut off its start }
    if not HasStarted then
      Dst.MoveTo(P);
    HasStarted := True;
    FirstStep := TSkPoint.Make(0, 0);
  end;

  procedure AddLine(const A, B: TSkPoint);
  var
    HasSpace: Boolean;
  begin
    { the line gets shorter on both ends, and the gap becomes a curve }
    HasSpace := ComputeStep(A, B, Radius, Step);
    if HasStarted then
      Dst.QuadTo(A.X, A.Y, A.X + Step.X, A.Y + Step.Y)
    else
      { where the first line starts depends on whether there is a corner }
      Dst.MoveTo(Start.X + Step.X, Start.Y + Step.Y);
    HasStarted := True;
    if HasSpace then
      Dst.LineTo(B.X - Step.X, B.Y - Step.Y);
    { kept, as the curve around it needs the next line too }
    LastCorner := B;
  end;

begin
  { nothing to round }
  if not (Radius > 0) then
    Exit(Src);
  IsFirst := True;
  FollowsMove := False;
  FollowsLine := False;
  HasStarted := True;
  Start := TSkPoint.Make(0, 0);
  LastCorner := Start;
  FirstStep := Start;
  Step := Start;
  Index := 0;
  { lines get corners, and curves stay }
  Iter := Src.Iter;
  while Iter.Next do
  begin
    case Iter.Verb of
      kSkMove:
        begin
          { the contour before was open, so it goes to its very end }
          if FollowsLine then
            Dst.LineTo(LastCorner);
          Start := Iter.Points[0];
          { in a closed one the first point is a corner as well }
          HasStarted := not IsClosedContour(Src.Verbs, Index);
          if HasStarted then
            Dst.MoveTo(Start);
        end;
      kSkLine:
        AddLine(Iter.Points[0], Iter.Points[1]);
      kSkQuad:
        begin
          BeginCurve(Iter.Points[0]);
          Dst.QuadTo(Iter.Points[1], Iter.Points[2]);
          LastCorner := Iter.Points[2];
        end;
      kSkConic:
        begin
          BeginCurve(Iter.Points[0]);
          Dst.ConicTo(Iter.Points[1], Iter.Points[2], Iter.Weight);
          LastCorner := Iter.Points[2];
        end;
      kSkCubic:
        begin
          BeginCurve(Iter.Points[0]);
          Dst.CubicTo(Iter.Points[1], Iter.Points[2], Iter.Points[3]);
          LastCorner := Iter.Points[3];
        end;
      kSkClose:
        begin
          { the line that closes it, unless it has no length }
          if not (Iter.Points[0] = Iter.Points[1]) then
            AddLine(Iter.Points[0], Iter.Points[1]);
          { the last corner is the first point }
          if (FirstStep.X <> 0) or (FirstStep.Y <> 0) then
            Dst.QuadTo(LastCorner.X, LastCorner.Y, LastCorner.X + FirstStep.X, LastCorner.Y + FirstStep.Y);
          Dst.Close;
          HasStarted := False;
        end;
    end;
    { the step of the first line is needed again at the end }
    if FollowsMove then
      FirstStep := Step;
    FollowsMove := Iter.Verb = kSkMove;
    FollowsLine := Iter.Verb = kSkLine;
    IsFirst := False;
    Inc(Index);
  end;
  { an open one ends where it ended before }
  if HasStarted and not IsFirst then
    Dst.LineTo(LastCorner);
  Result := Dst.Detach;
end;

end.
