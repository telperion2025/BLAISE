{ blink.timing - what an animation has reached at a given time. After Chromium 150's
  third_party/blink/renderer/core/animation/timing.h, timing_calculations.h and
  third_party/blink/renderer/platform/animation/timing_function.cc. Copyright (C) 2013 Google Inc. All rights reserved.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/chromium.txt.

  The words are those of https://drafts.csswg.org/web-animations-1/. An animation has a time of its own. From that come,
  one after the other: the active time, which begins after the delay; the overall progress, which counts how often it
  has run; the simple progress within one run; the directed progress, if every other run goes back; and at last the
  transformed progress, after the curve that makes it faster and slower.

  What is different here:
  - A time that is not known is NaN, where the original has std::optional.
  - Times are in seconds. An animation always goes by the clock and never by scrolling.
  - The curves are the values of the style sheet, and no classes of their own. }
unit blink.timing;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.css_value;

type
  TFillMode = (kAuto, kNone, kForwards, kBackwards, kBoth);
  TPlaybackDirection = (kNormal, kReverse, kAlternate, kAlternateReverse);
  { kNone: it has no time }
  TPhase = (kNone, kBefore, kActive, kAfter);

  TTiming = record
    { in seconds. Duration is NaN for "auto", which is 0 here }
    StartDelay, EndDelay, Duration: Double;
    { may be infinite }
    IterationCount: Double;
    IterationStart: Double;
    Direction: TPlaybackDirection;
    Fill: TFillMode;
    { a timing function as a style has it, or nil for linear }
    Easing: TCSSValue;
    class function Create: TTiming; static;
    { of all runs together, without the delays }
    function ActiveDuration: Double;
    { when it is over }
    function EndTime: Double;
  end;

  TCalculatedTiming = record
    Phase: TPhase;
    { NaN if it is not in effect }
    ActiveTime: Double;
    { which run it is, from 0. May be infinite. -1 if there is none }
    CurrentIteration: Double;
    { before and after the easing. NaN if it is not in effect }
    DirectedProgress, Progress: Double;
    function IsInEffect: Boolean;
    { it is going to change by itself, or could }
    function IsCurrent: Boolean;
  end;

const
  kNoTime = 0 / 0;

function IsNoTime(Time: Double): Boolean; inline;

{ LocalTime is NaN if there is none. WithEnds: the very end of it still belongs to it, as commitStyles() wants it. Else
  what does not stay is gone in that moment }
function CalculateTiming(const Timing: TTiming; LocalTime, PlaybackRate: Double; WithEnds: Boolean = False):
  TCalculatedTiming;

{ Easing: nil, linear, ease and the like, cubic-bezier(), steps() or linear(). IsBefore: at a step it is still the one
  before that counts }
function Ease(Easing: TCSSValue; Progress: Double; IsBefore: Boolean = False): Double;

implementation

uses
  Math, gfx.cubic_bezier, blink.css_value_keywords, blink.css_values, blink.css_primitive_value;

function IsNoTime(Time: Double): Boolean;
begin
  Result := IsNan(Time);
end;

{ --- the curves --- }

{ A staircase: steps(4, jump-start) and its like. }
function StepAt(Value: TCSSStepsTimingFunctionValue; T: Double; IsBefore: Boolean): Double;
var
  Steps, Jumps, Step: Double;
  IsAtStart: Boolean;
begin
  Steps := TCSSNumericLiteralValue(Value.Steps).DoubleValue;
  { how many heights there are, less one }
  Jumps := Steps;
  if Value.Position = TStepPosition.kJumpBoth then Jumps := Steps + 1
  else if Value.Position = TStepPosition.kJumpNone then Jumps := Steps - 1;
  IsAtStart := Value.Position in [TStepPosition.kStart, TStepPosition.kJumpStart, TStepPosition.kJumpBoth];
  Step := Floor(Steps * T);
  if IsAtStart then Step := Step + 1;
  { right on an edge, and coming from the left }
  if IsBefore and (Frac(Steps * T) = 0) then Step := Step - 1;
  if (T >= 0) and (Step < 0) then Step := 0;
  if (T <= 1) and (Step > Jumps) then Step := Jumps;
  if Jumps = 0 then Exit(0);
  Result := Step / Jumps;
end;

{ linear(0, 0.5 20%, 1): straight lines from point to point. }
function PiecewiseAt(Value: TCSSLinearTimingFunctionValue; T: Double): Double;
var
  I, Count: SizeInt;
  A, B: TLinearEasingPoint;
begin
  Count := Value.PointCount;
  if Count = 0 then Exit(T);
  if Count = 1 then Exit(Value.Point(0).Output);
  T := T * 100;
  { the last point that is not after T; of several at the same place the last one }
  I := Count - 1;
  while (I > 0) and (Value.Point(I).Input > T) do Dec(I);
  { at the end, and beyond it, the last line goes on }
  if I = Count - 1 then
  begin
    if Value.Point(I).Input = T then Exit(Value.Point(I).Output);
    Dec(I);
  end;
  A := Value.Point(I);
  B := Value.Point(I + 1);
  if A.Input = B.Input then Exit(B.Output);
  Result := A.Output + (B.Output - A.Output) * (T - A.Input) / (B.Input - A.Input);
end;

function Ease(Easing: TCSSValue; Progress: Double; IsBefore: Boolean): Double;

  function Bezier(X1, Y1, X2, Y2: Double): Double;
  begin
    Result := TCubicBezier.Create(X1, Y1, X2, Y2).Solve(Progress);
  end;

begin
  Result := Progress;
  if Easing = nil then Exit;
  if Easing is TCSSIdentifierValue then
    case TCSSIdentifierValue(Easing).ValueID of
      TCSSValueID.kEase: Result := Bezier(0.25, 0.1, 0.25, 1);
      TCSSValueID.kEaseIn: Result := Bezier(0.42, 0, 1, 1);
      TCSSValueID.kEaseOut: Result := Bezier(0, 0, 0.58, 1);
      TCSSValueID.kEaseInOut: Result := Bezier(0.42, 0, 0.58, 1);
    end
  else if Easing is TCSSCubicBezierTimingFunctionValue then
    with TCSSCubicBezierTimingFunctionValue(Easing) do Result := Bezier(X1, Y1, X2, Y2)
  else if Easing is TCSSStepsTimingFunctionValue then
    Result := StepAt(TCSSStepsTimingFunctionValue(Easing), Progress, IsBefore)
  else if Easing is TCSSLinearTimingFunctionValue then
    Result := PiecewiseAt(TCSSLinearTimingFunctionValue(Easing), Progress);
end;

{ --- TTiming --- }

class function TTiming.Create: TTiming;
begin
  Result.StartDelay := 0;
  Result.EndDelay := 0;
  Result.Duration := kNoTime;
  Result.IterationCount := 1;
  Result.IterationStart := 0;
  Result.Direction := TPlaybackDirection.kNormal;
  Result.Fill := TFillMode.kAuto;
  Result.Easing := nil;
end;

function DurationOf(const Timing: TTiming): Double; inline;
begin
  if IsNan(Timing.Duration) then Result := 0 else Result := Timing.Duration;
end;

{ 0 times infinity is 0 here. }
function TTiming.ActiveDuration: Double;
begin
  if (DurationOf(Self) = 0) or (IterationCount = 0) then Result := 0
  else Result := DurationOf(Self) * IterationCount;
end;

function TTiming.EndTime: Double;
begin
  Result := Max(0.0, StartDelay + ActiveDuration + EndDelay);
end;

{ --- TCalculatedTiming --- }

function TCalculatedTiming.IsInEffect: Boolean;
begin
  Result := not IsNan(ActiveTime);
end;

function TCalculatedTiming.IsCurrent: Boolean;
begin
  Result := Phase in [TPhase.kBefore, TPhase.kActive];
end;

{ https://drafts.csswg.org/web-animations-1/#animation-effect-phases-and-states }
function PhaseAt(const Timing: TTiming; LocalTime: Double; IsBackwards, WithEnds: Boolean): TPhase;
var
  BeforeActive, ActiveAfter: Double;
begin
  if IsNan(LocalTime) then Exit(TPhase.kNone);
  BeforeActive := Max(Min(Timing.StartDelay, Timing.EndTime), 0.0);
  if (LocalTime < BeforeActive) or IsBackwards and not WithEnds and (LocalTime = BeforeActive) then
    Exit(TPhase.kBefore);
  ActiveAfter := Max(Min(Timing.StartDelay + Timing.ActiveDuration, Timing.EndTime), 0.0);
  if (LocalTime > ActiveAfter) or not IsBackwards and not WithEnds and (LocalTime = ActiveAfter) then
    Exit(TPhase.kAfter);
  Result := TPhase.kActive;
end;

function CalculateTiming(const Timing: TTiming; LocalTime, PlaybackRate: Double; WithEnds: Boolean): TCalculatedTiming;
var
  Overall, Simple, Duration: Double;
  IsReversed: Boolean;
begin
  Result.Phase := PhaseAt(Timing, LocalTime, PlaybackRate < 0, WithEnds);
  Result.ActiveTime := kNoTime;
  Result.CurrentIteration := -1;
  Result.DirectedProgress := kNoTime;
  Result.Progress := kNoTime;
  { before and after only those have a value that ask for it with "fill" }
  case Result.Phase of
    TPhase.kBefore:
      if Timing.Fill in [TFillMode.kBackwards, TFillMode.kBoth] then
        Result.ActiveTime := Max(LocalTime - Timing.StartDelay, 0.0);
    TPhase.kActive: Result.ActiveTime := LocalTime - Timing.StartDelay;
    TPhase.kAfter:
      if Timing.Fill in [TFillMode.kForwards, TFillMode.kBoth] then
        Result.ActiveTime := Max(0.0, Min(Timing.ActiveDuration, LocalTime - Timing.StartDelay));
  end;
  if IsNan(Result.ActiveTime) then Exit;
  Duration := DurationOf(Timing);
  { how many runs, with a fraction }
  if Duration = 0 then
  begin
    if Result.Phase = TPhase.kBefore then Overall := 0 else Overall := Timing.IterationCount;
  end
  else
  begin
    Overall := Result.ActiveTime / Duration;
    { times are sums of others, so that a whole number may be missed by a hair }
    if not IsInfinite(Overall) and (Abs(Overall) < 1E9) and (Abs(Overall - Round(Overall)) < 1E-9) then
      Overall := Round(Overall);
  end;
  Overall := Overall + Timing.IterationStart;
  { where in this run it is. At the very end it is at the end of the last one, and not at the beginning of the next }
  if IsInfinite(Overall) then Simple := Frac(Timing.IterationStart) else Simple := Overall - Floor(Overall);
  if (Simple = 0) and (Result.Phase in [TPhase.kActive, TPhase.kAfter]) and
    SameValue(Result.ActiveTime, Timing.ActiveDuration, 1E-9) and (Timing.IterationCount <> 0) then Simple := 1;
  if (Result.Phase = TPhase.kAfter) and IsInfinite(Timing.IterationCount) then Result.CurrentIteration := Infinity
  else if Simple = 1 then Result.CurrentIteration := Floor(Overall) - 1
  else Result.CurrentIteration := Floor(Overall);
  { forwards or back? }
  IsReversed := False;
  case Timing.Direction of
    TPlaybackDirection.kReverse: IsReversed := True;
    TPlaybackDirection.kAlternate, TPlaybackDirection.kAlternateReverse:
      begin
        if not IsInfinite(Result.CurrentIteration) then
          IsReversed := Result.CurrentIteration - 2 * Floor(Result.CurrentIteration / 2) >= 1;
        if Timing.Direction = TPlaybackDirection.kAlternateReverse then IsReversed := not IsReversed;
      end;
  end;
  if IsReversed then Simple := 1 - Simple;
  Result.DirectedProgress := Simple;
  { going forwards before it begins, or back after its end: at a step the one before counts }
  Result.Progress := Ease(Timing.Easing, Simple, (Result.Phase = TPhase.kBefore) and not IsReversed or
    (Result.Phase = TPhase.kAfter) and IsReversed);
end;

end.
