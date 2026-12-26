{ skia.corner_path - makes the corners of a path round. After src/effects/SkCornerPathEffect.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see licences/skia.txt. }
unit skia.corner_path;

{$mode delphi}{$H+}{$excessprecision off}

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
  Inc(Index);
  while (Index < Length(Verbs)) and not (Verbs[Index] in [kSkMove, kSkClose]) do
    Inc(Index);
  Result := (Index < Length(Verbs)) and (Verbs[Index] = kSkClose);
end;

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
    if not HasStarted then
      Dst.MoveTo(P);
    HasStarted := True;
    FirstStep := TSkPoint.Make(0, 0);
  end;

  procedure AddLine(const A, B: TSkPoint);
  var
    HasSpace: Boolean;
  begin
    HasSpace := ComputeStep(A, B, Radius, Step);
    if HasStarted then
      Dst.QuadTo(A.X, A.Y, A.X + Step.X, A.Y + Step.Y)
    else
      Dst.MoveTo(Start.X + Step.X, Start.Y + Step.Y);
    HasStarted := True;
    if HasSpace then
      Dst.LineTo(B.X - Step.X, B.Y - Step.Y);
    LastCorner := B;
  end;

begin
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
  Iter := Src.Iter;
  while Iter.Next do
  begin
    case Iter.Verb of
      kSkMove:
        begin
          if FollowsLine then
            Dst.LineTo(LastCorner);
          Start := Iter.Points[0];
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
          if not (Iter.Points[0] = Iter.Points[1]) then
            AddLine(Iter.Points[0], Iter.Points[1]);
          if (FirstStep.X <> 0) or (FirstStep.Y <> 0) then
            Dst.QuadTo(LastCorner.X, LastCorner.Y, LastCorner.X + FirstStep.X, LastCorner.Y + FirstStep.Y);
          Dst.Close;
          HasStarted := False;
        end;
    end;
    if FollowsMove then
      FirstStep := Step;
    FollowsMove := Iter.Verb = kSkMove;
    FollowsLine := Iter.Verb = kSkLine;
    IsFirst := False;
    Inc(Index);
  end;
  if HasStarted and not IsFirst then
    Dst.LineTo(LastCorner);
  Result := Dst.Detach;
end;

end.
