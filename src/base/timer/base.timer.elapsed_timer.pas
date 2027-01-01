{ base.timer.elapsed_timer - how long has it been? Ported from
  base/timer/elapsed_timer.h and .cc, Chromium 150.0.7871.323. Copyright 2013
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

    Timer := TElapsedTimer.Create;
    ...
    Took := Timer.Elapsed;

  What is different here: without ScopedMockElapsedTimersForTest;
  TScopedTimeClockOverrides changes these as well. }
unit base.timer.elapsed_timer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.time.time;

type
  { How long it has been since Create, by a clock that is never set }
  TElapsedTimer = record
  private
    { what the clock has shown then }
    FStartTime: TTimeTicks;
  public
    class function Create: TElapsedTimer; static;
    { until now }
    function Elapsed: TTimeDelta;
    property StartTime: TTimeTicks read FStartTime;
  end;

  { how long this thread has worked }
  TElapsedThreadTimer = record
  private
    { can the system say it at all? }
    FSupported: Boolean;
    FBegin: TThreadTicks;
  public
    class function Create: TElapsedThreadTimer; static;
    { 0 if the system cannot say }
    function Elapsed: TTimeDelta;
    property IsSupported: Boolean read FSupported;
  end;

  { without the time that the computer was asleep }
  TElapsedLiveTimer = record
  private
    FStartTime: TLiveTicks;
  public
    class function Create: TElapsedLiveTimer; static;
    function Elapsed: TTimeDelta;
    property StartTime: TLiveTicks read FStartTime;
  end;

implementation

class function TElapsedTimer.Create: TElapsedTimer;
begin
  Result.FStartTime := TTimeTicks.Now;
end;

{ the clock goes on, so each call gives more }
function TElapsedTimer.Elapsed: TTimeDelta;
begin
  Result := TTimeTicks.Now - FStartTime;
end;

class function TElapsedThreadTimer.Create: TElapsedThreadTimer;
begin
  Result.FSupported := TThreadTicks.IsSupported;
  if Result.FSupported then Result.FBegin := TThreadTicks.Now else Result.FBegin := Default(TThreadTicks);
end;

function TElapsedThreadTimer.Elapsed: TTimeDelta;
begin
  if FSupported then Result := TThreadTicks.Now - FBegin else Result := Default(TTimeDelta);
end;

class function TElapsedLiveTimer.Create: TElapsedLiveTimer;
begin
  Result.FStartTime := TLiveTicks.Now;
end;

function TElapsedLiveTimer.Elapsed: TTimeDelta;
begin
  Result := TLiveTicks.Now - FStartTime;
end;

end.
