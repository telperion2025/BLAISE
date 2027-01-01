{ base.task.sequenced_task_runner - gives work to a queue, to be done later, one
  after the other. Ported from base/task/sequenced_task_runner.h and .cc,
  single_thread_task_runner.h, task_runner.h and delayed_task_handle.h, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

    CurrentTaskRunner.PostTask(BindWeak(FFactory.GetRef, LoadNext));

  The queue is base.task.single_thread_task_executor.

  What is different here:
  - There are no threads yet, so there is one kind of runner, not three, and
    whoever posts is always on the right thread.
  - Without FROM_HERE, which is for traces.
  - What was made with BindWeak and has lost its object still waits its turn,
    and then does nothing. The original drops it before. }
unit base.task.sequenced_task_runner;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}

interface

uses base.functional.callback, base.time.time;

type
  { a task that was posted, as its queue sees it }
  IPendingTask = interface
    { neither done nor cancelled }
    function IsPending: Boolean;
    { frees what it has at once }
    procedure Cancel;
  end;

  { for whoever has posted a task, and may want to take it back }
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
    { the number by which Supports finds it }
    ['{5B9E4A52-7B0A-4B57-9A9A-3C1C6E0B8F11}']
    { as soon as all that was posted before is done }
    function PostTask(const Task: TClosure): Boolean;
    { not before that }
    function PostDelayedTask(const Task: TClosure; Delay: TTimeDelta): Boolean;
    { not in a run loop that a task has begun }
    function PostNonNestableTask(const Task: TClosure): Boolean;
    { as PostDelayedTask, with a way back }
    function PostCancelableDelayedTask(const Task: TClosure; Delay: TTimeDelta): TDelayedTaskHandle;
    { at a time, not after one }
    function PostCancelableDelayedTaskAt(const Task: TClosure; Time: TTimeTicks): TDelayedTaskHandle;
  end;

  { while there is one, it says who CurrentTaskRunner is, instead of the one
    before. They are to be freed in the opposite order }
  TCurrentDefaultHandle = class
  private
    { whose turn it is as long as this one exists }
    FTaskRunner: ISequencedTaskRunner;
    { what Current was before }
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
  { the one that was made last, and so the innermost }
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
  { it must not be kept alive by the handle either }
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
  { the innermost has to be freed first }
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
  { Reply goes to where PostTaskAndReply was called, not to where Task is done }
  Origin := CurrentTaskRunner;
  First := Task;
  Second := Reply;
  Result := Runner.PostTask(
    procedure
    begin
      RunOnce(First);
      Origin.PostTask(Second);
      { what Reply has is not kept until the end of this closure }
      Second := nil;
    end);
end;

procedure DeleteSoon(const Runner: ISequencedTaskRunner; Obj: TObject);
begin
  { not in an inner loop: whoever uses the object may be waiting for that loop }
  Runner.PostNonNestableTask(
    procedure
    begin
      Obj.Free;
    end);
end;

end.
