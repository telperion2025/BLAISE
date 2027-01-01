{ timer_unittest - tests of base.timer.timer and base.timer.elapsed_timer.
  Ported from base/timer/timer_unittest.cc and elapsed_timer_unittest.cc,
  Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is not here:
  - Running each test for three kinds of main thread; there is one.
  - Those with a clock given to the timer, and the Mocked ones, as neither is
    ported.
  - OneShotTimer_CustomTaskRunner's own runner: here it is the queue of another
    environment.
  - TaskEnvironmentSelfOwningTimer and -Stopped: a closure owns no timer here. }
unit timer_unittest;

{$mode delphi}{$H+}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}

interface

procedure RegisterTests;

implementation

uses
  base.functional.callback, base.run_loop, base.task.sequenced_task_runner, base.test.task_environment, base.time.time,
  base.timer.elapsed_timer, base.timer.timer, blaise.platform, blaise.testing;

{ the tests run with a clock that goes only when it is told to }
var
  Env: TTaskEnvironment;
  Delay: TTimeDelta;
  { how often Called was }
  Count: LongInt;
  TheTimer: TTimerBase;

procedure SetUp(MockTime: Boolean = True);
begin
  Count := 0;
  Delay := Seconds(10);
  Env := TTaskEnvironment.Create(MockTime);
end;

procedure TearDown;
begin
  Env.Free;
  Env := nil;
end;

procedure Called;
begin
  Inc(Count);
end;

{ not a moment too early, and only once }
procedure OneShotTimers;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  Timer.Start(Delay, Called);
  Env.FastForwardBy(Delay - Microseconds(1));
  EXPECT_EQ(0, Count);
  Env.FastForwardBy(Microseconds(1));
  EXPECT_EQ(1, Count);
  EXPECT_FALSE(Timer.IsRunning);
  { not in the original's tests }
  Timer.Start(Delay, Called);
  Timer.FireNow;
  EXPECT_EQ(2, Count);
  EXPECT_FALSE(Timer.IsRunning);
  { the call that it had waited for is gone }
  Env.FastForwardBy(Delay);
  EXPECT_EQ(2, Count);
  Timer.Free;
  TearDown;
end;

{ the timer is freed before it goes off }
procedure OneShotTimers_Cancel;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  DeleteSoon(CurrentTaskRunner, Timer);
  Timer.Start(Delay, Called);
  Env.FastForwardBy(Delay);
  EXPECT_EQ(0, Count);
  TearDown;
end;

{ a timer that is freed by what it calls }
procedure FreeTimer;
begin
  Inc(Count);
  EXPECT_FALSE(TheTimer.IsRunning);
  TheTimer.Free;
end;

procedure OneShotSelfDeletingTimer;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  TheTimer := Timer;
  Timer.Start(Delay, FreeTimer);
  Env.FastForwardBy(Delay);
  EXPECT_EQ(1, Count);
  TearDown;
end;

{ it goes off where it was told to }
procedure OneShotTimer_CustomTaskRunner;
var Timer: TOneShotTimer; Handle: TCurrentDefaultHandle; Runner: ISequencedTaskRunner;
begin
  SetUp;
  Runner := CurrentTaskRunner;
  Timer := TOneShotTimer.Create;
  Timer.SetTaskRunner(Runner);
  { so it cannot be the current one that it uses }
  Handle := TCurrentDefaultHandle.Create(nil);
  Timer.Start(Days(1), Called);
  Handle.Free;
  EXPECT_EQ(0, Count);
  EXPECT_EQ(1, Env.PendingTaskCount);
  Env.FastForwardUntilNoTasksRemain;
  EXPECT_EQ(1, Count);
  Timer.Free;
  TearDown;
end;

{ again and again, until it is stopped }
procedure RepeatingTimer;
var Timer: TRepeatingTimer;
begin
  SetUp;
  Timer := TRepeatingTimer.Create;
  Timer.Start(Delay, Called);
  Env.FastForwardBy(20 * Delay);
  EXPECT_EQ(20, Count);
  EXPECT_TRUE(Timer.IsRunning);
  Timer.Stop;
  Env.FastForwardBy(20 * Delay);
  EXPECT_EQ(20, Count);
  Timer.Free;
  TearDown;
end;

{ and with RepeatingTimerZeroDelay_Cancel }
procedure RepeatingTimer_Cancel;
var Timer: TRepeatingTimer; I: LongInt;
begin
  for I := 0 to 1 do
  begin
    SetUp;
    Timer := TRepeatingTimer.Create;
    DeleteSoon(CurrentTaskRunner, Timer);
    Timer.Start(I * Delay, Called);
    Env.FastForwardBy(I * Delay);
    EXPECT_EQ(0, Count);
    TearDown;
  end;
end;

{ the tests of DelayTimer }
procedure DelayTimer;
var Timer: TRetainingOneShotTimer;
begin
  SetUp;
  Timer := TRetainingOneShotTimer.Create(Delay, Called);
  Env.FastForwardBy(Delay);
  EXPECT_EQ(0, Count, 'NoCall');
  Timer.Reset;
  Env.FastForwardBy(Delay);
  EXPECT_EQ(1, Count, 'OneCall');
  { begins to wait }
  Timer.Reset;
  Env.FastForwardBy(Delay / Int64(2));
  EXPECT_EQ(1, Count);
  { half of it is over, and it begins again }
  Timer.Reset;
  Env.FastForwardBy(Delay / Int64(2));
  EXPECT_EQ(1, Count, 'Reset');
  Env.FastForwardBy(Delay / Int64(2));
  EXPECT_EQ(2, Count, 'Reset');
  Timer.Reset;
  Timer.Free;
  Env.FastForwardBy(Delay);
  EXPECT_EQ(2, Count, 'Deleted');
  TearDown;
end;

{ and NonRepeatTaskEnvironmentDeath }
procedure TaskEnvironmentShutdown;
var Timer: TOneShotTimer;
begin
  Timer := TOneShotTimer.Create;
  SetUp(False);
  EXPECT_FALSE(Timer.IsRunning);
  Timer.Start(Delay, Called);
  EXPECT_TRUE(Timer.IsRunning);
  TearDown;
  EXPECT_EQ(0, Count);
  EXPECT_FALSE(Timer.IsRunning);
  Timer.Free;
end;

{ and RetainRepeatIsRunning, RetainNonRepeatIsRunning }
procedure NonRepeatIsRunning;
var Once: TOneShotTimer; Repeating: TRepeatingTimer; Retaining: TRetainingOneShotTimer;

  { those that keep what they call can start again }
  procedure Check(Timer: TDelayTimerBase);
  begin
    EXPECT_FALSE(Timer.IsRunning);
    Timer.Reset;
    EXPECT_TRUE(Timer.IsRunning);
    Timer.Stop;
    EXPECT_FALSE(Timer.IsRunning);
    EXPECT_TRUE(Assigned(Timer.UserTask));
    Timer.Reset;
    EXPECT_TRUE(Timer.IsRunning);
    Timer.Free;
  end;

begin
  SetUp(False);
  Once := TOneShotTimer.Create;
  EXPECT_FALSE(Once.IsRunning);
  Once.Start(Delay, DoNothing);
  EXPECT_TRUE(Once.IsRunning);
  Once.Stop;
  EXPECT_FALSE(Once.IsRunning);
  { this one forgets it }
  EXPECT_FALSE(Assigned(Once.UserTask));
  Once.Free;
  Repeating := TRepeatingTimer.Create(Delay, DoNothing);
  Check(Repeating);
  Retaining := TRetainingOneShotTimer.Create(Delay, DoNothing);
  Check(Retaining);
  TearDown;
end;

{ what must not be called }
procedure Never;
begin
  EXPECT_TRUE(False, 'was stopped');
end;

{ only what was started last counts }
procedure ContinuationStopStart;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  Timer.Start(Delay, Never);
  Timer.Stop;
  Timer.Start(Minutes(10), Called);
  Env.FastForwardBy(Minutes(10));
  EXPECT_EQ(1, Count);
  Timer.Free;
  TearDown;
end;

{ still only once }
procedure ContinuationReset;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  Timer.Start(Delay, Called);
  Timer.Reset;
  Env.FastForwardBy(Delay);
  EXPECT_EQ(1, Count);
  Timer.Free;
  TearDown;
end;

{ nothing stays in the queue }
procedure AbandonedTaskIsCancelled;
var Timer: TOneShotTimer;
begin
  SetUp;
  Timer := TOneShotTimer.Create;
  Timer.Start(Delay, DoNothing);
  EXPECT_EQ(1, Env.PendingTaskCount);
  Timer.Stop;
  EXPECT_EQ(0, Env.PendingTaskCount);
  EXPECT_FALSE(Timer.IsRunning);
  Timer.Free;
  TearDown;
end;

{ and DeadlineTimerStartTwice, DeadlineTimerCancel }
procedure DeadlineTimer;
{ goes off at a moment, and not after a span }
var Timer: TDeadlineTimer; Loop: TRunLoop; Start: TTimeTicks;
begin
  SetUp;
  Timer := TDeadlineTimer.Create;
  Loop := TRunLoop.Create;
  Start := TTimeTicks.Now;
  Timer.Start(Start + Seconds(5), Loop.QuitClosure);
  Loop.Run;
  Loop.Free;
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(5));
  Loop := TRunLoop.Create;
  Start := TTimeTicks.Now;
  Timer.Start(Start + Seconds(5), Loop.QuitClosure);
  Timer.Start(Start + Seconds(10), Loop.QuitClosure);
  Loop.Run;
  Loop.Free;
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(10), 'StartTwice');
  Start := TTimeTicks.Now;
  Timer.Start(Start + Seconds(5), Never);
  Timer.Stop;
  Env.FastForwardBy(Seconds(5));
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(5), 'Cancel');
  Timer.Free;
  TearDown;
end;

{ tells when it is freed }
type
  TCounted = class(TInterfacedObject)
    destructor Destroy; override;
  end;

destructor TCounted.Destroy;
begin
  Inc(Count);
  inherited;
end;

{ Count goes up when it is freed }
function CountedClosure: TClosure;
var Kept: IInterface;
begin
  Kept := TCounted.Create;
  Result :=
    procedure
    begin
      EXPECT_TRUE(Kept = nil, 'was stopped');
    end;
end;

{ on its own, so that no hidden variable keeps the closure }
procedure StartCounted(Timer: TDeadlineTimer);
begin
  Timer.Start(TTimeTicks.Now + Seconds(5), CountedClosure);
end;

{ what it would have called is freed as soon as it is stopped }
procedure DeadlineTimerTaskDestructed;
var Timer: TDeadlineTimer;
begin
  SetUp;
  Timer := TDeadlineTimer.Create;
  StartCounted(Timer);
  EXPECT_EQ(0, Count);
  Timer.Stop;
  EXPECT_EQ(1, Count);
  Timer.Free;
  TearDown;
end;

{ runs until the timer has gone off }
procedure RunMetronome(Timer: TMetronomeTimer; Interval: TTimeDelta; Phase: TTimeTicks);
var Loop: TRunLoop;
begin
  Loop := TRunLoop.Create;
  Timer.Start(Interval, Loop.QuitClosure, Phase);
  Loop.Run;
  Loop.Free;
end;

{ and MetronomeTimerCustomPhase, MetronomeTimerReset, MetronomeTimerStartTwice }
procedure MetronomeTimer;
var Timer: TMetronomeTimer; Loop: TRunLoop; Start: TTimeTicks;
begin
  SetUp;
  Timer := TMetronomeTimer.Create;
  Start := TTimeTicks.Now;
  { to the next beat }
  Env.AdvanceClock(Start.SnappedToNextTick(Default(TTimeTicks), Seconds(5)) - Start);
  Start := TTimeTicks.Now;
  RunMetronome(Timer, Seconds(5), Default(TTimeTicks));
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(5));
  { a beat that begins at some other moment }
  Env.AdvanceClock(Milliseconds(1234));
  Start := TTimeTicks.Now;
  RunMetronome(Timer, Seconds(5), Start);
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(5), 'CustomPhase');
  Start := TTimeTicks.Now;
  RunMetronome(Timer, Seconds(4), Start);
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(4), 'StartTwice');
  RunMetronome(Timer, Seconds(2), Start);
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(6), 'StartTwice');
  Timer.Free;
  Loop := TRunLoop.Create;
  Start := TTimeTicks.Now;
  Timer := TMetronomeTimer.Create(Seconds(5), Loop.QuitClosure, Start);
  Timer.Reset;
  Loop.Run;
  EXPECT_TRUE(TTimeTicks.Now = Start + Seconds(5), 'Reset');
  Loop.Free;
  Timer.Free;
  TearDown;
end;

{ and MetronomeTimerCancel }
procedure MetronomeTimerMultiple;
var Timer: TMetronomeTimer; Start: TTimeTicks;
begin
  SetUp;
  Timer := TMetronomeTimer.Create;
  Start := TTimeTicks.Now;
  Env.AdvanceClock(Start.SnappedToNextTick(Default(TTimeTicks), Seconds(5)) - Start);
  Timer.Start(Seconds(5), Called);
  Env.FastForwardBy(Seconds(10));
  EXPECT_EQ(2, Count);
  { that at 15 is late, and that at 20 left out }
  Env.AdvanceClock(Seconds(12));
  Env.FastForwardBy(Seconds(3));
  EXPECT_EQ(4, Count);
  Timer.Stop;
  Env.FastForwardBy(Seconds(5));
  EXPECT_EQ(4, Count);
  Timer.Free;
  TearDown;
end;

{ --------------------------------------------------- elapsed timers --- }

{ with the real clock, so it needs a real sleep }
procedure ElapsedTimer;
var Timer: TElapsedTimer; Live: TElapsedLiveTimer;
begin
  Timer := TElapsedTimer.Create;
  Live := TElapsedLiveTimer.Create;
  PlatformSleep(20000);
  EXPECT_TRUE(Timer.Elapsed >= Milliseconds(20));
  EXPECT_TRUE(Live.Elapsed >= Milliseconds(20));
  PlatformSleep(20000);
  EXPECT_TRUE(Timer.Elapsed >= Milliseconds(40));
  EXPECT_TRUE(Live.Elapsed >= Milliseconds(40));
end;

{ IsSupported, Simple and DoesNotCountSleep }
procedure ElapsedThreadTimer;
var Timer: TElapsedThreadTimer; Start: TThreadTicks;
begin
  Timer := TElapsedThreadTimer.Create;
  EXPECT_EQ(TThreadTicks.IsSupported, Timer.IsSupported);
  if not Timer.IsSupported then
  begin
    EXPECT_TRUE(Timer.Elapsed.is_zero);
    Exit;
  end;
  Start := TThreadTicks.Now;
  { works for a millisecond }
  while TThreadTicks.Now - Start < Milliseconds(1) do;
  EXPECT_TRUE(Timer.Elapsed >= Milliseconds(1));
  Timer := TElapsedThreadTimer.Create;
  { sleeping does not count }
  PlatformSleep(20000);
  EXPECT_TRUE(Timer.Elapsed < Milliseconds(20));
end;

procedure RegisterTests;
begin
  TEST('TimerTest', 'OneShotTimers', OneShotTimers);
  TEST('TimerTest', 'OneShotTimers_Cancel', OneShotTimers_Cancel);
  TEST('TimerTest', 'OneShotSelfDeletingTimer', OneShotSelfDeletingTimer);
  TEST('TimerTest', 'OneShotTimer_CustomTaskRunner', OneShotTimer_CustomTaskRunner);
  TEST('TimerTest', 'RepeatingTimer', RepeatingTimer);
  TEST('TimerTest', 'RepeatingTimer_Cancel', RepeatingTimer_Cancel);
  TEST('TimerTest', 'DelayTimer', DelayTimer);
  TEST('TimerTest', 'TaskEnvironmentShutdown', TaskEnvironmentShutdown);
  TEST('TimerTest', 'NonRepeatIsRunning', NonRepeatIsRunning);
  TEST('TimerTest', 'ContinuationStopStart', ContinuationStopStart);
  TEST('TimerTest', 'ContinuationReset', ContinuationReset);
  TEST('TimerTest', 'AbandonedTaskIsCancelled', AbandonedTaskIsCancelled);
  TEST('TimerTest', 'DeadlineTimer', DeadlineTimer);
  TEST('TimerTest', 'DeadlineTimerTaskDestructed', DeadlineTimerTaskDestructed);
  TEST('TimerTest', 'MetronomeTimer', MetronomeTimer);
  TEST('TimerTest', 'MetronomeTimerMultiple', MetronomeTimerMultiple);
  TEST('ElapsedTimerTest', 'Simple', ElapsedTimer);
  TEST('ElapsedThreadTimerTest', 'Simple', ElapsedThreadTimer);
end;

end.
