{ cc.scroll_offset_animation_curve - how fast a page moves while it is scrolled: slowly at first, then faster, and slowly
  again at the end. After Chromium 150's cc/animation/scroll_offset_animation_curve.*,
  scroll_offset_animation_curve_factory.cc and the numbers for it in cc/base/features.cc. Copyright 2013-2025 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/chromium.txt.

  When somebody turns the wheel again while the page still moves, it gets a new target. The curve then
    goes on as fast as
  it was at that moment, so that nobody sees a jerk.

  What is different here:
  - Times are seconds as Double and not base::TimeDelta. Infinity stands for its maximum.
  - A curve that has stood still for a while and gets a new target begins at that moment. Chromium counts from the first
    start, so that it would be over at once.
  - The straight line, which Chromium scrolls by while the middle button of the mouse is down, is left out. }
unit cc.scroll_offset_animation_curve;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  gfx.geometry, gfx.cubic_bezier;

type
  { who scrolls }
  TScrollType = (kMouseWheel, kKeyboard, kProgrammatic);

  TScrollOffsetAnimationCurve = record
  private
    FInitial, FTarget: TPointF;
    FType: TScrollType;
    FTiming: TCubicBezier;
    { how long it takes from its start, and when it got its last target }
    FDuration, FLastRetarget: Double;
    procedure SetTiming(Slope: Double = 0);
    function SegmentDuration(const Delta: TPointF; DelayedBy: Double): Double;
    function Velocity(Time: Double): Double;
  public
    class function Create(const Initial, Target: TPointF; AType: TScrollType): TScrollOffsetAnimationCurve; static;
    { where it is, Time seconds after its start }
    function ValueAt(Time: Double): TPointF;
    { it goes on from where it is at Time, but to another place }
    procedure UpdateTarget(Time: Double; const Target: TPointF);
    { the page was moved for another reason, such as something that came above of what is seen }
    procedure Adjust(const By: TPointF);
    property Target: TPointF read FTarget;
    property Duration: Double read FDuration;
  end;

implementation

uses
  Math;

const
  { All durations are in sixtieths of a second. }
  kDurationDivisor = 60.0;
  kConstantDuration = 9.0;
  { A wheel that is turned far should not feel slow: the longer the way, the less time it gets. }
  kInverseDeltaRampStart = 120.0;
  kInverseDeltaRampEnd = 480.0;
  kInverseDeltaMinDuration = 6.0;
  kInverseDeltaMaxDuration = 12.0;
  kInverseDeltaSlope = (kInverseDeltaMinDuration - kInverseDeltaMaxDuration) /
    (kInverseDeltaRampEnd - kInverseDeltaRampStart);
  kInverseDeltaOffset = kInverseDeltaMaxDuration - kInverseDeltaRampStart * kInverseDeltaSlope;
  { of what scripts scroll, in seconds }
  kLongestOfScript = 1.5;
  kEpsilon = 0.01;

{ the longer one of both ways, with its sign }
function LongerWay(const Delta: TPointF): Double;
begin
  if Abs(Delta.X) > Abs(Delta.Y) then Result := Delta.X else Result := Delta.Y;
end;

{ Slope: how fast it is at its beginning. 0 for one that begins at rest }
procedure TScrollOffsetAnimationCurve.SetTiming(Slope: Double);
begin
  Slope := EnsureRange(Slope, -1000.0, 1000.0);
  if FType = TScrollType.kProgrammatic then FTiming := TCubicBezier.Create(0.4, 0.4 * Slope, 0, 1)
  else FTiming := TCubicBezier.Create(0.42, 0.42 * Slope, 0.58, 1);
end;

function TScrollOffsetAnimationCurve.SegmentDuration(const Delta: TPointF; DelayedBy: Double): Double;
begin
  case FType of
    TScrollType.kMouseWheel:
      Result := EnsureRange(kInverseDeltaOffset + Abs(LongerWay(Delta)) * kInverseDeltaSlope,
        Double(kInverseDeltaMinDuration), Double(kInverseDeltaMaxDuration));
    TScrollType.kProgrammatic: Result := Min(Sqrt(Abs(LongerWay(Delta))), kLongestOfScript * kDurationDivisor);
    else Result := kConstantDuration;
  end;
  Result := Max(0.0, Result / kDurationDivisor - DelayedBy);
end;

class function TScrollOffsetAnimationCurve.Create(const Initial, Target: TPointF; AType: TScrollType):
  TScrollOffsetAnimationCurve;
begin
  Result.FInitial := Initial;
  Result.FTarget := Target;
  Result.FType := AType;
  Result.FLastRetarget := 0;
  Result.SetTiming;
  Result.FDuration := Result.SegmentDuration(Target - Initial, 0);
end;

function TScrollOffsetAnimationCurve.ValueAt(Time: Double): TPointF;
var
  Duration, Progress: Double;
begin
  Duration := FDuration - FLastRetarget;
  Time := Time - FLastRetarget;
  if (Duration <= 0) or (Time >= Duration) then Exit(FTarget);
  if Time <= 0 then Exit(FInitial);
  Progress := FTiming.Solve(Time / Duration);
  Result := TPointF.Create(FInitial.X + (FTarget.X - FInitial.X) * Progress,
    FInitial.Y + (FTarget.Y - FInitial.Y) * Progress);
end;

{ in pixels for each second }
function TScrollOffsetAnimationCurve.Velocity(Time: Double): Double;
var
  Duration: Double;
begin
  Duration := FDuration - FLastRetarget;
  Result := FTiming.Slope((Time - FLastRetarget) / Duration) * LongerWay(FTarget - FInitial) / Duration;
end;

{ If it is fast already and the new target is near, there is less time than usual, or it would shoot beyond it and come
  back. }
function VelocityBasedDurationBound(Velocity: Double; const NewDelta: TPointF): Double;
var
  Way: Double;
begin
  Way := LongerWay(NewDelta);
  if Abs(Way) < kEpsilon then Exit(0);
  if Abs(Velocity) < kEpsilon then Exit(Infinity);
  { with some more for getting slower at the end }
  Result := Way / Velocity * 2.5;
  { it goes the other way now }
  if Result < 0 then Result := Infinity;
end;

procedure TScrollOffsetAnimationCurve.UpdateTarget(Time: Double; const Target: TPointF);
var
  Current: TPointF;
  Delta: TPointF;
  DelayedBy, Duration, Speed: Double;
begin
  DelayedBy := Max(0.0, FLastRetarget - Time);
  Time := Max(Time, FLastRetarget);
  { nearly the same one: a new curve would only take longer }
  if Abs(LongerWay(FTarget - Target)) < kEpsilon then
  begin
    FTarget := Target;
    Exit;
  end;
  Current := ValueAt(Time);
  Delta := Target - Current;
  if Abs(LongerWay(Delta)) < kEpsilon then
  begin
    FLastRetarget := Time;
    FDuration := Time;
    FTarget := Target;
    Exit;
  end;
  if FDuration <= FLastRetarget then
  begin
    FDuration := FLastRetarget + SegmentDuration(Delta, DelayedBy);
    FInitial := Current;
    FTarget := Target;
    SetTiming;
    Exit;
  end;
  Speed := Velocity(Time);
  Duration := Min(SegmentDuration(Delta, DelayedBy), VelocityBasedDurationBound(Speed, Delta));
  if Duration < kEpsilon then
  begin
    FTarget := Target;
    FDuration := Time;
    FLastRetarget := Time;
    Exit;
  end;
  SetTiming(Speed * Duration / LongerWay(Delta));
  FInitial := Current;
  FTarget := Target;
  FDuration := Time + Duration;
  FLastRetarget := Time;
end;

procedure TScrollOffsetAnimationCurve.Adjust(const By: TPointF);
begin
  FInitial := FInitial + By;
  FTarget := FTarget + By;
end;

end.
