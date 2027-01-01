{ base.timer.timer - something to be done at a time, or again and again. Ported
  from base/timer/timer.h and .cc, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  Nothing happens after a timer was freed, so a class that has one as a field,
  and frees it, can give it its own methods:

    FTimer := TOneShotTimer.Create;
    FTimer.Start(Seconds(1), DoStuff);

  What is different here:
  - Without DelayTimer: it is a TRetainingOneShotTimer of which only Reset is
    used.
  - Without clocks of their own. In a test the clock of all is changed. }
unit base.timer.timer;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch functionreferences}

interface

uses base.functional.callback, base.task.sequenced_task_runner, base.time.time;

type
  { What all timers have in common: a task in a queue that can be taken back }
  TTimerBase = class
  private
    { nil for the one of the task that is running }
    FTaskRunner: ISequencedTaskRunner;
    { the task that waits, if there is one }
    FHandle: TDelayedTaskHandle;
    { the one that was set, or CurrentTaskRunner }
    function GetTaskRunner: ISequencedTaskRunner;
    { takes it back, if there is one }
    procedure AbandonScheduledTask;
  protected
    { for what an heir has to do when it is stopped. Does nothing here }
    procedure OnStop; virtual;
    { the time has come }
    procedure OnScheduledTaskInvoked; virtual; abstract;
  public
    destructor Destroy; override;
    { is it waiting? }
    function IsRunning: Boolean;
    { instead of CurrentTaskRunner. Only while it is not running }
    procedure SetTaskRunner(const TaskRunner: ISequencedTaskRunner);
    { it can be started again }
    procedure Stop;
  end;

  { Those that wait for a time to go by }
  TDelayTimerBase = class(TTimerBase)
  private
    { how long, for the next Reset as well }
    FDelay: TTimeDelta;
    { when it is to happen, if it is running }
    FDesiredRunTime: TTimeTicks;
    { nil if there is none }
    FUserTask: TClosure;
    { waits from now on }
    procedure ScheduleNewTask(Delay: TTimeDelta);
  protected
    { what is to happen to the timer before and after the task is up to the
      heir }
    procedure RunUserTask; virtual; abstract;
    procedure OnScheduledTaskInvoked; override;
  public
    { nothing happens before Start }
    constructor Create; overload;
    { nor here before Reset }
    constructor Create(Delay: TTimeDelta; const UserTask: TClosure); overload;
    { one that is running begins again, with these }
    procedure Start(Delay: TTimeDelta; const UserTask: TClosure);
    { begins to wait again, whether it is running or not }
    procedure Reset;
    property CurrentDelay: TTimeDelta read FDelay;
    property DesiredRunTime: TTimeTicks read FDesiredRunTime;
    property UserTask: TClosure read FUserTask;
  end;

  { once. After that it has no task any more }
  TOneShotTimer = class(TDelayTimerBase)
  protected
    procedure OnStop; override;
    procedure RunUserTask; override;
  public
    { does it now instead of later. It must be running }
    procedure FireNow;
  end;

  { again and again, until it is stopped. If a task takes long, those that would
    have been in this time are left out }
  TRepeatingTimer = class(TDelayTimerBase)
  protected
    procedure RunUserTask; override;
  end;

  { once, but Reset can begin it again with the same task }
  TRetainingOneShotTimer = class(TDelayTimerBase)
  protected
    procedure RunUserTask; override;
  end;

  { at a time, not after one }
  TDeadlineTimer = class(TTimerBase)
  private
    { nil once it has been done }
    FUserTask: TClosure;
  protected
    procedure OnStop; override;
    procedure OnScheduledTaskInvoked; override;
  public
    { does it at Deadline. What was to be done before is forgotten }
    procedure Start(Deadline: TTimeTicks; const UserTask: TClosure);
  end;

  { At Phase and all that is a whole number of intervals before or after it, so
    that timers with the same interval go off together }
  TMetronomeTimer = class(TTimerBase)
  private
    { how far apart, and any of the times at which it goes off }
    FInterval: TTimeDelta;
    FPhase: TTimeTicks;
    FUserTask: TClosure;
    { waits for the next time }
    procedure ScheduleNewTask;
  protected
    procedure OnStop; override;
    procedure OnScheduledTaskInvoked; override;
  public
    constructor Create; overload;
    { nothing happens here before Reset }
    constructor Create(Interval: TTimeDelta; const UserTask: TClosure; Phase: TTimeTicks); overload;
    { without Phase the times are counted from the beginning of the clock }
    procedure Start(Interval: TTimeDelta; const UserTask: TClosure); overload;
    procedure Start(Interval: TTimeDelta; const UserTask: TClosure; Phase: TTimeTicks); overload;
    { waits again, with what was given to Start }
    procedure Reset;
  end;

implementation

uses base.strings.string_view;

{ ------------------------------------------------------ TTimerBase --- }

destructor TTimerBase.Destroy;
begin
  { so nothing calls a timer that is not there any more }
  AbandonScheduledTask;
  inherited;
end;

function TTimerBase.IsRunning: Boolean;
begin
  Result := FHandle.IsValid;
end;

procedure TTimerBase.SetTaskRunner(const TaskRunner: ISequencedTaskRunner);
begin
  { the task that waits is with the runner that there was }
  CHECK(not IsRunning);
  FTaskRunner := TaskRunner;
end;

function TTimerBase.GetTaskRunner: ISequencedTaskRunner;
begin
  if FTaskRunner <> nil then Result := FTaskRunner else Result := CurrentTaskRunner;
end;

procedure TTimerBase.AbandonScheduledTask;
begin
  { does nothing if it is not valid }
  FHandle.CancelTask;
end;

procedure TTimerBase.OnStop;
begin
end;

procedure TTimerBase.Stop;
begin
  AbandonScheduledTask;
  OnStop;
end;

{ ------------------------------------------------- TDelayTimerBase --- }

constructor TDelayTimerBase.Create;
begin
  inherited Create;
end;

constructor TDelayTimerBase.Create(Delay: TTimeDelta; const UserTask: TClosure);
begin
  inherited Create;
  FDelay := Delay;
  FUserTask := UserTask;
end;

procedure TDelayTimerBase.Start(Delay: TTimeDelta; const UserTask: TClosure);
begin
  FDelay := Delay;
  FUserTask := UserTask;
  Reset;
end;

procedure TDelayTimerBase.Reset;
begin
  CHECK(Assigned(FUserTask));
  { the one before, if it was still waiting }
  AbandonScheduledTask;
  ScheduleNewTask(FDelay);
end;

procedure TDelayTimerBase.ScheduleNewTask(Delay: TTimeDelta);
begin
  CHECK(not IsRunning);
  { a time that is over is now }
  if Delay.is_negative then Delay := Default(TTimeDelta);
  FHandle := GetTaskRunner.PostCancelableDelayedTask(OnScheduledTaskInvoked, Delay);
  FDesiredRunTime := TTimeTicks.Now + Delay;
end;

procedure TDelayTimerBase.OnScheduledTaskInvoked;
begin
  RunUserTask;
end;

{ In what follows the task may free the timer, so nothing comes after it. }

procedure TOneShotTimer.OnStop;
begin
  { so that what the closure keeps alive is freed as well }
  FUserTask := nil;
end;

procedure TOneShotTimer.RunUserTask;
var Task: TClosure;
begin
  { in a variable of its own, since Stop sets the field to nil, and the task may
    free the timer }
  Task := FUserTask;
  Stop;
  Task();
end;

procedure TOneShotTimer.FireNow;
begin
  CHECK(IsRunning);
  RunUserTask;
end;

procedure TRepeatingTimer.RunUserTask;
var Task: TClosure;
begin
  Task := FUserTask;
  { the next one before the task, which may stop or free the timer. How long the
    task takes does not move it }
  ScheduleNewTask(FDelay);
  Task();
end;

procedure TRetainingOneShotTimer.RunUserTask;
var Task: TClosure;
begin
  Task := FUserTask;
  { FUserTask stays, so that Reset can begin again }
  Stop;
  Task();
end;

{ -------------------------------------------------- TDeadlineTimer --- }

procedure TDeadlineTimer.Start(Deadline: TTimeTicks; const UserTask: TClosure);
begin
  AbandonScheduledTask;
  { GetTaskRunner is asked each time, so each Start may be with another }
  FUserTask := UserTask;
  FHandle := GetTaskRunner.PostCancelableDelayedTaskAt(OnScheduledTaskInvoked, Deadline);
end;

procedure TDeadlineTimer.OnStop;
begin
  FUserTask := nil;
end;

procedure TDeadlineTimer.OnScheduledTaskInvoked;
var Task: TClosure;
begin
  Task := FUserTask;
  Stop;
  Task();
end;

{ ------------------------------------------------- TMetronomeTimer --- }

constructor TMetronomeTimer.Create;
begin
  inherited Create;
end;

constructor TMetronomeTimer.Create(Interval: TTimeDelta; const UserTask: TClosure; Phase: TTimeTicks);
begin
  inherited Create;
  FInterval := Interval;
  FUserTask := UserTask;
  FPhase := Phase;
end;

procedure TMetronomeTimer.Start(Interval: TTimeDelta; const UserTask: TClosure);
begin
  Start(Interval, UserTask, Default(TTimeTicks));
end;

procedure TMetronomeTimer.Start(Interval: TTimeDelta; const UserTask: TClosure; Phase: TTimeTicks);
begin
  FInterval := Interval;
  FUserTask := UserTask;
  FPhase := Phase;
  Reset;
end;

procedure TMetronomeTimer.OnStop;
begin
  FUserTask := nil;
end;

procedure TMetronomeTimer.Reset;
begin
  CHECK(Assigned(FUserTask));
  AbandonScheduledTask;
  ScheduleNewTask;
end;

procedure TMetronomeTimer.ScheduleNewTask;
var Deadline: TTimeTicks;
begin
  { the next but one if the next is nearer than half an interval }
  Deadline := (TTimeTicks.Now + FInterval / Int64(2)).SnappedToNextTick(FPhase, FInterval);
  FHandle := GetTaskRunner.PostCancelableDelayedTaskAt(OnScheduledTaskInvoked, Deadline);
end;

procedure TMetronomeTimer.OnScheduledTaskInvoked;
var Task: TClosure;
begin
  Task := FUserTask;
  { as with TRepeatingTimer, the next one comes first }
  ScheduleNewTask;
  Task();
end;

end.
