{ base.task.sequenced_task_runner - gives work to a queue, to be done later, one
  after the other. Ported from base/task/sequenced_task_runner.h and .cc,
  single_thread_task_runner.h, task_runner.h and delayed_task_handle.h, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 telperion2025. BSD licence, see LICENSE.

    CurrentTaskRunner.PostTask(BindWeak(FFactory.GetRef, LoadNext));

  The queue is base.task.single_thread_task_executor.

  What is different here:
  - There are no threads yet, so there is one kind of runner, not three, and
    whoever posts is always on the right thread.
  - Without FROM_HERE, which is for traces.
  - What was made with BindWeak and has lost its object still waits its turn,
    and then does nothing. The original drops it before. }
unit base.task.sequenced_task_runner;

{$mode delphi}{$H+}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}

interface

uses base.functional.callback, base.time.time;

type
  { a task that was posted, as its queue sees it }
  IPendingTask = interface
    function IsPending: Boolean;
    procedure Cancel;
  end;

  TDelayedTaskHandle = record
  private
    FTask: IPendingTask;
  public
    constructor Create(const Task: IPendingTask);
    { is it still to be done? }
    function IsValid: Boolean;
    { nothing, if it was done already }
    procedure CancelTask;
  end;

  { All of them give False, or a handle that is not valid, when the queue does
    not exist any more; then the task is freed without being done }
  ISequencedTaskRunner = interface
    ['{5B9E4A52-7B0A-4B57-9A9A-3C1C6E0B8F11}']
    function PostTask(const Task: TClosure): Boolean;
    { not before that }
    function PostDelayedTask(const Task: TClosure; Delay: TTimeDelta): Boolean;
    { not in a run loop that a task has begun }
    function PostNonNestableTask(const Task: TClosure): Boolean;
    function PostCancelableDelayedTask(const Task: TClosure; Delay: TTimeDelta): TDelayedTaskHandle;
    function PostCancelableDelayedTaskAt(const Task: TClosure; Time: TTimeTicks): TDelayedTaskHandle;
  end;

  { while there is one, it says who CurrentTaskRunner is, instead of the one
    before. They are to be freed in the opposite order }
  TCurrentDefaultHandle = class
  private
    FTaskRunner: ISequencedTaskRunner;
    FPrevious: TCurrentDefaultHandle;
  public
    constructor Create(const TaskRunner: ISequencedTaskRunner);
    destructor Destroy; override;
  end;

{ GetCurrentDefault and HasCurrentDefault: that of the task that is running. It
  must be there }
function CurrentTaskRunner: ISequencedTaskRunner;
function HasCurrentTaskRunner: Boolean;

{ Reply is posted once Task was done }
function PostTaskAndReply(const Runner: ISequencedTaskRunner; const Task, Reply: TClosure): Boolean;
{ frees it when whoever uses it now has ended. If there is no queue, never }
procedure DeleteSoon(const Runner: ISequencedTaskRunner; Obj: TObject);

implementation

uses base.strings.string_view;

var
  Current: TCurrentDefaultHandle = nil;

constructor TDelayedTaskHandle.Create(const Task: IPendingTask);
begin
  FTask := Task;
end;

function TDelayedTaskHandle.IsValid: Boolean;
begin
  Result := (FTask <> nil) and FTask.IsPending;
end;

procedure TDelayedTaskHandle.CancelTask;
begin
  if IsValid then FTask.Cancel;
  FTask := nil;
end;

constructor TCurrentDefaultHandle.Create(const TaskRunner: ISequencedTaskRunner);
begin
  inherited Create;
  FTaskRunner := TaskRunner;
  FPrevious := Current;
  Current := Self;
end;

destructor TCurrentDefaultHandle.Destroy;
begin
  CHECK(Current = Self);
  Current := FPrevious;
  inherited;
end;

function HasCurrentTaskRunner: Boolean;
begin
  Result := (Current <> nil) and (Current.FTaskRunner <> nil);
end;

function CurrentTaskRunner: ISequencedTaskRunner;
begin
  CHECK(HasCurrentTaskRunner);
  Result := Current.FTaskRunner;
end;

function PostTaskAndReply(const Runner: ISequencedTaskRunner; const Task, Reply: TClosure): Boolean;
var Origin: ISequencedTaskRunner; First, Second: TClosure;
begin
  Origin := CurrentTaskRunner;
  First := Task;
  Second := Reply;
  Result := Runner.PostTask(
    procedure
    begin
      RunOnce(First);
      Origin.PostTask(Second);
      Second := nil;
    end);
end;

procedure DeleteSoon(const Runner: ISequencedTaskRunner; Obj: TObject);
begin
  Runner.PostNonNestableTask(
    procedure
    begin
      Obj.Free;
    end);
end;

end.
