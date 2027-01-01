{ base.test.task_environment - a queue for a test, and a clock that the test
  moves. Its interface is that of base/test/task_environment.h, Chromium
  150.0.7871.323. Copyright 2017 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  With MockTime the clocks stand still while there is something to do. When a
  run loop has nothing to do, they go to the time of the next task at once. }
unit base.test.task_environment;

{$mode delphi}{$H+}

interface

uses base.task.single_thread_task_executor, base.time.time, base.time.time_override;

type
  TTaskEnvironment = class(TSingleThreadTaskExecutor)
  private
    FOverrides: TScopedTimeClockOverrides;
  protected
    procedure WaitForWork(HasTime: Boolean; Until_: TTimeTicks); override;
  public
    constructor Create(MockTime: Boolean = False);
    destructor Destroy; override;
    { all that can be done now }
    procedure RunUntilIdle;
    { The rest is for MockTime. Does all that is to be done until then }
    procedure FastForwardBy(Delta: TTimeDelta);
    procedure FastForwardUntilNoTasksRemain;
    { does nothing, even if the time of a task goes by }
    procedure AdvanceClock(Delta: TTimeDelta);
    function PendingTaskCount: SizeInt;
    function IsIdle: Boolean;
    { False if there is one to do now, and if there is none }
    function NextTaskIsDelayed: Boolean;
    { 0 if there is one to do now, TTimeDelta.Max if there is none }
    function NextTaskDelay: TTimeDelta;
  end;

implementation

uses base.run_loop, base.strings.string_view;

var
  { how far the clocks are from where they began }
  Moved: TTimeDelta;
  StartTime: TTime;
  StartTicks: TTimeTicks;
  StartLive: TLiveTicks;
  StartThread: TThreadTicks;

{ these take the place of the real clocks }
function MockTimeNow: TTime;
begin
  Result := StartTime + Moved;
end;

function MockTicksNow: TTimeTicks;
begin
  Result := StartTicks + Moved;
end;

function MockLiveNow: TLiveTicks;
begin
  Result := StartLive + Moved;
end;

function MockThreadNow: TThreadTicks;
begin
  Result := StartThread + Moved;
end;

{ without MockTime it is only a queue with the real clocks }
constructor TTaskEnvironment.Create(MockTime: Boolean);
begin
  if MockTime then
  begin
    { whole milliseconds, which are easier to read }
    Moved := Default(TTimeDelta);
    StartTime := Default(TTime) + TTime.Now.since_origin.FloorToMultiple(Milliseconds(1));
    StartTicks := Default(TTimeTicks) + TTimeTicks.Now.since_origin.FloorToMultiple(Milliseconds(1));
    StartLive := Default(TLiveTicks) + TLiveTicks.Now.since_origin.FloorToMultiple(Milliseconds(1));
    StartThread := Default(TThreadTicks);
    FOverrides := TScopedTimeClockOverrides.Create(MockTimeNow, MockTicksNow, MockThreadNow, MockLiveNow);
  end;
  inherited Create;
end;

destructor TTaskEnvironment.Destroy;
begin
  { the clocks are given back after the queue is gone }
  inherited;
  FOverrides.Free;
end;

procedure TTaskEnvironment.WaitForWork(HasTime: Boolean; Until_: TTimeTicks);
begin
  { nobody really waits: the clock is put to the time of the next task }
  if HasTime and (FOverrides <> nil) then Moved := Until_ - StartTicks else inherited;
end;

procedure TTaskEnvironment.RunUntilIdle;
var Loop: TRunLoop;
begin
  { it may be called while another loop is running }
  Loop := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Loop.RunUntilIdle;
  Loop.Free;
end;

procedure TTaskEnvironment.FastForwardBy(Delta: TTimeDelta);
var Until_, Next: TTimeTicks;
begin
  CHECK(FOverrides <> nil);
  Until_ := TTimeTicks.Now + Delta;
  repeat
    { all that is to be done at this time, before the clock goes on }
    RunUntilIdle;
    if not Queue.NextDelayedTime(Next) or (Next > Until_) then Break;
    Moved := Next - StartTicks;
  until False;
  { one within it may have gone further }
  if Until_ > TTimeTicks.Now then Moved := Until_ - StartTicks;
end;

procedure TTaskEnvironment.FastForwardUntilNoTasksRemain;
var Next: TTimeTicks;
begin
  CHECK(FOverrides <> nil);
  RunUntilIdle;
  { a task may leave another one behind, so it goes on until there is none }
  while Queue.NextDelayedTime(Next) do FastForwardBy(Next - TTimeTicks.Now);
end;

procedure TTaskEnvironment.AdvanceClock(Delta: TTimeDelta);
begin
  CHECK(FOverrides <> nil);
  Moved := Moved + Delta;
end;

function TTaskEnvironment.PendingTaskCount: SizeInt;
begin
  Result := Queue.PendingCount;
end;

function TTaskEnvironment.IsIdle: Boolean;
begin
  Result := not Queue.HasReadyTask;
end;

function TTaskEnvironment.NextTaskIsDelayed: Boolean;
begin
  Result := IsIdle and (PendingTaskCount > 0);
end;

function TTaskEnvironment.NextTaskDelay: TTimeDelta;
var Next: TTimeTicks;
begin
  if not IsIdle then Result := Default(TTimeDelta)
  else if Queue.NextDelayedTime(Next) then Result := Next - TTimeTicks.Now
  else Result := TTimeDelta.Max;
end;

end.
