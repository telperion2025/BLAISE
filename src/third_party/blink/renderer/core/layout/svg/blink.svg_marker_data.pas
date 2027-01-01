{ blink.svg_marker_data - where the markers of a path go, and how they are turned. After Chromium 150's
  third_party/blink/renderer/core/layout/svg/svg_marker_data.*. Copyright (C) 2009 Dirk Schulze, 2011 Rob Buis.
  Copyright (C) Research In Motion Limited 2011. All rights reserved. Pascal version copyright (c) 2026 Andrew Christison.
  LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.svg_marker_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses
  gfx.geometry, blink.svg_path;

type
  TSVGMarkerType = (kStart, kMid, kEnd);

  { one marker: which one, and where }
  TSVGMarkerPosition = record
    MarkerType: TSVGMarkerType;
    Origin: TPointF;
    { in degrees }
    Angle: Single;
  end;
  TSVGMarkerPositions = array of TSVGMarkerPosition;

{ one for each end of a piece of the path }
function MarkerPositionsOf(const Segments: TSVGPathSegments): TSVGMarkerPositions;

implementation

uses
  libm.singles;

type
  { gets the path in absolute points, piece by piece }
  TMarkerDataBuilder = class(TSVGPathNormalizer)
  private
    FPositions: TSVGMarkerPositions;
    { how many there are, and which one began this part of the path }
    FCount, FLastMoveTo: LongInt;
    FLastCommand: TSVGPathSegType;
    { where the piece before ended, and where this part began }
    FOrigin, FSubPathStart: TPointF;
    { which way the line goes that ends in the origin, and which way the one after it }
    FInSlope, FOutSlope, FLastMoveToOutSlope: TPointF;
    { the angle at the last place, when it is known how the path goes on }
    procedure UpdateAngle(EndsSubPath: Boolean);
    { the last place, after which nothing comes }
    procedure Flush;
  protected
    procedure Consume(const Segment: TSVGPathSegment); override;
  public
    procedure EmitSegment(const Segment: TSVGPathSegment); override;
  end;

procedure TMarkerDataBuilder.EmitSegment(const Segment: TSVGPathSegment);
var
  S: TSVGPathSegment;
  Curves: TSVGPathSegments;
begin
  S := Segment;
  { this must be made absolute here, as it is taken apart below }
  if S.Command = TSVGPathSegType.kArcRel then
  begin
    S.Command := TSVGPathSegType.kArcAbs;
    S.TargetPoint := CurrentPoint + S.TargetPoint;
  end;
  { an arc has one marker, however many curves it is made of }
  if S.Command = TSVGPathSegType.kArcAbs then
  begin
    if DecomposeArc(S, Curves) and (Curves <> nil) then
    begin
      { one curve that begins and ends as the arc does }
      S := Curves[High(Curves)];
      S.Point1 := Curves[0].Point1;
    end
    else
      { an arc without a radius is a line }
      S.Command := TSVGPathSegType.kLineToAbs;
  end;
  inherited EmitSegment(S);
end;

function SlopeAngle(const Slope: TPointF): Double;
const
  kDegrees: Single = 180 / 3.1415927410125732;
begin
  { how steep it is, in degrees }
  Result := Single(Atan2F(Slope.Y, Slope.X) * kDegrees);
end;

function BisectingAngle(InAngle, OutAngle: Double): Double;
begin
  { it is the smaller of the two angles between them that is halved }
  if (InAngle - OutAngle > 180) or (InAngle - OutAngle <= -180) then
    InAngle := InAngle + 360;
  Result := (InAngle + OutAngle) / 2;
end;

procedure TMarkerDataBuilder.UpdateAngle(EndsSubPath: Boolean);
var
  Angle: Single;
begin
  { the path is closed: the first and the last place are the same corner }
  if FLastCommand = TSVGPathSegType.kClosePath then
  begin
    FOutSlope := FLastMoveToOutSlope;
    Angle := BisectingAngle(SlopeAngle(FInSlope), SlopeAngle(FOutSlope));
    FPositions[FLastMoveTo].Angle := Angle;
  end
  { there is no piece after it, so the piece before says it }
  else if EndsSubPath then
    Angle := SlopeAngle(FInSlope)
  { there is none before it }
  else if FLastCommand = TSVGPathSegType.kMoveToAbs then
    Angle := SlopeAngle(FOutSlope)
  else
    Angle := BisectingAngle(SlopeAngle(FInSlope), SlopeAngle(FOutSlope));
  FPositions[FCount - 1].Angle := Angle;
end;

procedure QuadTangents(const Start, Control, Stop: TPointF; out StartTangent, EndTangent: TPointF);
begin
  { from the end to the point that pulls the curve }
  StartTangent := Control - Start;
  EndTangent := Stop - Control;
  { if both are the same, the other end says how it goes }
  if StartTangent.IsZero then
    StartTangent := EndTangent
  else if EndTangent.IsZero then
    EndTangent := StartTangent;
end;

procedure TMarkerDataBuilder.Consume(const Segment: TSVGPathSegment);
var
  Position, StartTangent, EndTangent: TPointF;
  IsMove: Boolean;
begin
  if FCount = 0 then
    { as if it had been one, for the first }
    FLastCommand := TSVGPathSegType.kMoveToAbs;
  { where this piece ends }
  Position := Segment.TargetPoint;
  case Segment.Command of
    TSVGPathSegType.kCurveToCubicAbs:
      begin
        { a curve begins and ends in the direction of its points }
        StartTangent := Segment.Point1 - FOrigin;
        EndTangent := Position - Segment.Point2;
        if StartTangent.IsZero then
          QuadTangents(Segment.Point1, Segment.Point2, Position, StartTangent, EndTangent)
        else if EndTangent.IsZero then
          QuadTangents(FOrigin, Segment.Point1, Segment.Point2, StartTangent, EndTangent);
      end;
    TSVGPathSegType.kClosePath:
      begin
        { back to where this part began }
        Position := FSubPathStart;
        StartTangent := Position - FOrigin;
        { nothing is left to go: then it is as at the beginning }
        if (FLastCommand <> TSVGPathSegType.kMoveToAbs) and StartTangent.IsZero then
          StartTangent := FLastMoveToOutSlope;
        EndTangent := StartTangent;
      end;
  else
    { a line goes the same way at both ends }
    StartTangent := Position - FOrigin;
    EndTangent := StartTangent;
  end;
  FOutSlope := StartTangent;
  { kept for the angle where the path is closed }
  if FLastCommand = TSVGPathSegType.kMoveToAbs then
    FLastMoveToOutSlope := FOutSlope;
  IsMove := Segment.Command = TSVGPathSegType.kMoveToAbs;
  { now the angle of the place before can be known }
  if FCount > 0 then
    UpdateAngle(IsMove);
  FInSlope := EndTangent;
  FOrigin := Position;
  if IsMove then
  begin
    { a new part begins here }
    FSubPathStart := Position;
    FLastMoveTo := FCount;
  end;
  FLastCommand := Segment.Command;
  { grows in larger steps, as paths can be long }
  if FCount = Length(FPositions) then
    SetLength(FPositions, FCount * 2 + 8);
  if FCount = 0 then
    FPositions[FCount].MarkerType := TSVGMarkerType.kStart
  else
    FPositions[FCount].MarkerType := TSVGMarkerType.kMid;
  FPositions[FCount].Origin := FOrigin;
  FPositions[FCount].Angle := 0;
  Inc(FCount);
end;

procedure TMarkerDataBuilder.Flush;
begin
  { nothing comes after the last place }
  if FCount > 0 then
  begin
    UpdateAngle(True);
    FPositions[FCount - 1].MarkerType := TSVGMarkerType.kEnd;
  end;
  SetLength(FPositions, FCount);
end;

function MarkerPositionsOf(const Segments: TSVGPathSegments): TSVGMarkerPositions;
var
  Builder: TMarkerDataBuilder;
  I: LongInt;
begin
  Builder := TMarkerDataBuilder.Create;
  for I := 0 to High(Segments) do
    { the class above makes them absolute and simple first }
    Builder.EmitSegment(Segments[I]);
  Builder.Flush;
  Result := Builder.FPositions;
  Builder.Free;
end;

end.
