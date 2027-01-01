{ base.task.single_thread_task_executor - the queue of the program's one thread,
  and what does its work. Its interface is that of
  base/task/single_thread_task_executor.h, Chromium 150.0.7871.323, and the
  order of the tasks that of base/task/sequence_manager. Copyright 2018 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  A program makes one at its beginning, and frees it at its end:

    Executor := TSingleThreadTaskExecutor.Create;
    Loop := TRunLoop.Create;
    CurrentTaskRunner.PostTask(Begin_);
    Loop.Run;

  Tasks are done in the order in which they were posted. One with a delay takes
  its place at the end of the queue once its time has come.

  What is different here: sequence_manager has many queues with priorities,
  fences and throttling, and this has one without them. Nor does it let a new
  task pass after three that were delayed. }
unit base.task.single_thread_task_executor;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch functionreferences}

interface

uses base.functional.callback, base.run_loop, base.task.sequenced_task_runner, base.time.time;

type
  TTaskQueue = class;

  { One entry of the queue. The queue has a reference to it, and so does a
    handle that can cancel it }
  TQueuedTask = class(TInterfacedObject, IPendingTask)
  private
    { what is to be done; nil once it is done or cancelled }
    FClosure: TClosure;
    { nil when it is done, cancelled or dropped }
    FQueue: TTaskQueue;
    { may it be done in a run loop within a task? }
    FNestable: Boolean;
    { for those that wait for their time: when, which was first of those with the
      same time, and the place in the heap, or -1 }
    FRunTime: TTimeTicks;
    FNumber: Int64;
    FHeapIndex: SizeInt;
  public
    function IsPending: Boolean;
    procedure Cancel;
  end;

  { lives as long as anybody has it, but takes no tasks after Shutdown }
  TTaskQueue = class(TInterfacedObject, ISequencedTaskRunner)
  private type
    TTasks = array of TQueuedTask;
  private
    { first in, first out: from FFirst on. Cancelled ones stay }
    FReady: TTasks;
    { how many there are from FFirst on. What is before it was taken already }
    FFirst, FReadyCount: SizeInt;
    { those that were not done in an inner loop }
    FDeferred: TTasks;
    { a heap with the earliest at 0 }
    FDelayed: TTasks;
    { how many of FDelayed are in use }
    FDelayedCount: SizeInt;
    { not cancelled ones, everywhere }
    FPendingCount: SizeInt;
    { counts up, for FNumber }
    FNextNumber: Int64;
    { after Shutdown }
    FClosed: Boolean;
    { nil if the queue is closed }
    function NewTask(const Closure: TClosure; Nestable: Boolean): TQueuedTask;
    { at the end of those that are ready }
    procedure AddReady(Task: TQueuedTask);
    { what was left over from an inner loop }
    procedure PutBackDeferred;
    { is A to be done before B? }
    function Earlier(A, B: TQueuedTask): Boolean;
    { puts it into the heap, and lets the task know where it is }
    procedure Place(Task: TQueuedTask; Index: SizeInt);
    { These two bring one that was put at Index to where it belongs, up or
      down }
    procedure SiftUp(Index: SizeInt);
    procedure SiftDown(Index: SizeInt);
    procedure AddDelayed(Task: TQueuedTask; Time: TTimeTicks);
    procedure RemoveDelayed(Index: SizeInt);
    { those whose time has come go to the end of the queue }
    procedure MoveRipe;
    { the next that may be done now, or nil. The caller has its reference }
    function TakeNext(Nested: Boolean): TQueuedTask;
  public
    destructor Destroy; override;
    { drops all that was not done }
    procedure Shutdown;
    function PostTask(const Task: TClosure): Boolean;
    function PostDelayedTask(const Task: TClosure; Delay: TTimeDelta): Boolean;
    function PostNonNestableTask(const Task: TClosure): Boolean;
    function PostCancelableDelayedTask(const Task: TClosure; Delay: TTimeDelta): TDelayedTaskHandle;
    function PostCancelableDelayedTaskAt(const Task: TClosure; Time: TTimeTicks): TDelayedTaskHandle;
    { does the next one, if there is one that can be done now }
    function RunNext(Nested: Boolean): Boolean;
    { those with a delay as well }
    function PendingCount: SizeInt;
    { is there something to do now? }
    function HasReadyTask: Boolean;
    { when the next one of those that wait is to be done }
    function NextDelayedTime(out Time: TTimeTicks): Boolean;
  end;

  TSingleThreadTaskExecutor = class(TRunLoopDelegate)
  private
    FQueue: TTaskQueue;
    FTaskRunner: ISequencedTaskRunner;
    FHandle: TCurrentDefaultHandle;
    FQuit: Boolean;
  protected
    { does tasks, and waits when there are none, until Quit }
    procedure Run(TasksAllowed: Boolean); override;
    procedure Quit; override;
    { There is nothing to do until then, or if HasTime is False, at all. Returns
      then or before. This one only sleeps; one with windows or a network waits
      for these as well }
    procedure WaitForWork(HasTime: Boolean; Until_: TTimeTicks); virtual;
    property Queue: TTaskQueue read FQueue;
  public
    constructor Create;
    destructor Destroy; override;
    property TaskRunner: ISequencedTaskRunner read FTaskRunner;
  end;

implementation

uses base.strings.string_view, blaise.platform;

{ ----------------------------------------------------- TQueuedTask --- }

function TQueuedTask.IsPending: Boolean;
begin
  { also False after Shutdown }
  Result := FQueue <> nil;
end;

procedure TQueuedTask.Cancel;
var Closure: TClosure; Queue: TTaskQueue;
begin
  { it was done, cancelled or dropped already }
  if FQueue = nil then Exit;
  Queue := FQueue;
  FQueue := nil;
  Dec(Queue.FPendingCount);
  { what the closure has is freed at the end of this procedure, when the queue is
    in order again }
  Closure := FClosure;
  FClosure := nil;
  { one that waits for its time is taken out at once. One that is ready stays
    where it is, and is skipped when its turn comes }
  if FHeapIndex >= 0 then Queue.RemoveDelayed(FHeapIndex);
end;

{ ------------------------------------------------------ TTaskQueue --- }

destructor TTaskQueue.Destroy;
begin
  Shutdown;
  inherited;
end;

{ The arrays hold references that are counted by hand }
procedure TTaskQueue.Shutdown;
var All: TTasks; Task: TQueuedTask; I, N: SizeInt;
begin
  { it may be called twice: by the executor, and at the end }
  if FClosed then Exit;
  FClosed := True;
  { all references go into an array of their own, so that the queue is empty
    before anything of the tasks is freed }
  SetLength(All, FReadyCount + Length(FDeferred) + FDelayedCount);
  N := 0;
  for I := 0 to FReadyCount - 1 do
  begin
    All[N] := FReady[FFirst + I];
    Inc(N);
  end;
  for Task in FDeferred do
  begin
    All[N] := Task;
    Inc(N);
  end;
  for I := 0 to FDelayedCount - 1 do
  begin
    All[N] := FDelayed[I];
    Inc(N);
  end;
  FReadyCount := 0;
  FDeferred := nil;
  FDelayedCount := 0;
  FPendingCount := 0;
  { all of them first, since freeing one may cancel another }
  for Task in All do
  begin
    Task.FQueue := nil;
    Task.FHeapIndex := -1;
  end;
  for Task in All do
  begin
    { this may call whatever a destructor does, also PostTask, which the closed
      queue refuses }
    Task.FClosure := nil;
    Task._Release;
  end;
end;

function TTaskQueue.NewTask(const Closure: TClosure; Nestable: Boolean): TQueuedTask;
begin
  CHECK(Assigned(Closure));
  if FClosed then Exit(nil);
  Result := TQueuedTask.Create;
  { the reference that the queue has, wherever the task is within it }
  Result._AddRef;
  Result.FClosure := Closure;
  Result.FQueue := Self;
  Result.FNestable := Nestable;
  Result.FHeapIndex := -1;
  Inc(FPendingCount);
end;

procedure TTaskQueue.AddReady(Task: TQueuedTask);
begin
  { the array is full up to its end }
  if FFirst + FReadyCount = Length(FReady) then
  begin
    { either there is much room at the beginning, or it must grow }
    if FFirst > FReadyCount then
    begin
      { the references move without being counted }
      if FReadyCount > 0 then Move(FReady[FFirst], FReady[0], FReadyCount * SizeOf(Pointer));
      FFirst := 0;
    end
    else SetLength(FReady, 16 + 2 * Length(FReady));
  end;
  FReady[FFirst + FReadyCount] := Task;
  Inc(FReadyCount);
end;

{ They were to be done before all that is in FReady now }
procedure TTaskQueue.PutBackDeferred;
var Old, Deferred: TTasks; I, Count: SizeInt;
begin
  if FDeferred = nil then Exit;
  Deferred := FDeferred;
  FDeferred := nil;
  { the arrays only have pointers, so they can be copied like numbers }
  Old := Copy(FReady, FFirst, FReadyCount);
  Count := Length(Deferred);
  SetLength(FReady, Count + Length(Old));
  for I := 0 to High(Deferred) do FReady[I] := Deferred[I];
  for I := 0 to High(Old) do FReady[Count + I] := Old[I];
  FFirst := 0;
  FReadyCount := Length(FReady);
end;

function TTaskQueue.Earlier(A, B: TQueuedTask): Boolean;
begin
  { with the same time, the one that was posted first }
  if A.FRunTime = B.FRunTime then Result := A.FNumber < B.FNumber else Result := A.FRunTime < B.FRunTime;
end;

procedure TTaskQueue.Place(Task: TQueuedTask; Index: SizeInt);
begin
  FDelayed[Index] := Task;
  Task.FHeapIndex := Index;
end;

procedure TTaskQueue.SiftUp(Index: SizeInt);
var Task: TQueuedTask; Parent: SizeInt;
begin
  { Task itself is only put down at the end; until then the others move into the
    gap }
  Task := FDelayed[Index];
  while Index > 0 do
  begin
    { in a heap the one above Index is here, and those below it are at 2 * Index
      + 1 and + 2 }
    Parent := (Index - 1) div 2;
    if not Earlier(Task, FDelayed[Parent]) then Break;
    Place(FDelayed[Parent], Index);
    Index := Parent;
  end;
  Place(Task, Index);
end;

procedure TTaskQueue.SiftDown(Index: SizeInt);
var Task: TQueuedTask; Child: SizeInt;
begin
  Task := FDelayed[Index];
  repeat
    Child := 2 * Index + 1;
    if Child >= FDelayedCount then Break;
    { the earlier of the two below }
    if (Child + 1 < FDelayedCount) and Earlier(FDelayed[Child + 1], FDelayed[Child]) then Inc(Child);
    if not Earlier(FDelayed[Child], Task) then Break;
    Place(FDelayed[Child], Index);
    Index := Child;
  until False;
  Place(Task, Index);
end;

procedure TTaskQueue.AddDelayed(Task: TQueuedTask; Time: TTimeTicks);
begin
  Task.FRunTime := Time;
  { the number keeps those with the same time in order }
  Task.FNumber := FNextNumber;
  Inc(FNextNumber);
  if FDelayedCount = Length(FDelayed) then SetLength(FDelayed, 16 + 2 * FDelayedCount);
  { at the end, and then up to where it belongs }
  Place(Task, FDelayedCount);
  Inc(FDelayedCount);
  SiftUp(FDelayedCount - 1);
end;

{ and lets go of it }
procedure TTaskQueue.RemoveDelayed(Index: SizeInt);
var Task, Last: TQueuedTask;
begin
  Task := FDelayed[Index];
  Dec(FDelayedCount);
  { the last one fills the gap, and then goes up or down }
  Last := FDelayed[FDelayedCount];
  if Last <> Task then
  begin
    Place(Last, Index);
    SiftUp(Index);
    SiftDown(Last.FHeapIndex);
  end;
  Task.FHeapIndex := -1;
  Task._Release;
end;

procedure TTaskQueue.MoveRipe;
var Now: TTimeTicks; Task: TQueuedTask;
begin
  if FDelayedCount = 0 then Exit;
  { the clock is only asked when somebody waits }
  Now := TTimeTicks.Now;
  while (FDelayedCount > 0) and (FDelayed[0].FRunTime <= Now) do
  begin
    Task := FDelayed[0];
    { it goes on in the other queue }
    Task._AddRef;
    RemoveDelayed(0);
    AddReady(Task);
  end;
end;

function TTaskQueue.TakeNext(Nested: Boolean): TQueuedTask;
begin
  { the innermost loop has ended, so what it was not allowed to do comes first }
  if not Nested then PutBackDeferred;
  MoveRipe;
  while FReadyCount > 0 do
  begin
    Result := FReady[FFirst];
    Inc(FFirst);
    Dec(FReadyCount);
    { cancelled while it waited in the queue }
    if not Result.IsPending then Result._Release
    else if Nested and not Result.FNestable then
    begin
      { it is to be done by an outer loop. Until then it keeps its reference }
      SetLength(FDeferred, Length(FDeferred) + 1);
      FDeferred[High(FDeferred)] := Result;
    end
    else Exit;
  end;
  Result := nil;
end;

function TTaskQueue.RunNext(Nested: Boolean): Boolean;
var Task: TQueuedTask; Closure: TClosure;
begin
  Task := TakeNext(Nested);
  Result := Task <> nil;
  if not Result then Exit;
  { the task is done with before it begins: from here on it cannot be cancelled,
    and may be freed }
  Closure := Task.FClosure;
  Task.FClosure := nil;
  Task.FQueue := nil;
  Dec(FPendingCount);
  Task._Release;
  { nothing after this, as it may do anything, also shut the queue down }
  Closure();
end;

function TTaskQueue.PostTask(const Task: TClosure): Boolean;
var Queued: TQueuedTask;
begin
  Queued := NewTask(Task, True);
  Result := Queued <> nil;
  if Result then AddReady(Queued);
end;

function TTaskQueue.PostNonNestableTask(const Task: TClosure): Boolean;
var Queued: TQueuedTask;
begin
  Queued := NewTask(Task, False);
  Result := Queued <> nil;
  if Result then AddReady(Queued);
end;

function TTaskQueue.PostDelayedTask(const Task: TClosure; Delay: TTimeDelta): Boolean;
begin
  { without a delay it needs no place in the heap }
  if not Delay.is_positive then Result := PostTask(Task) else Result := PostCancelableDelayedTask(Task, Delay).IsValid;
end;

function TTaskQueue.PostCancelableDelayedTask(const Task: TClosure; Delay: TTimeDelta): TDelayedTaskHandle;
begin
  Result := PostCancelableDelayedTaskAt(Task, TTimeTicks.Now + Delay);
end;

function TTaskQueue.PostCancelableDelayedTaskAt(const Task: TClosure; Time: TTimeTicks): TDelayedTaskHandle;
var Queued: TQueuedTask;
begin
  Queued := NewTask(Task, True);
  { with nil the handle is not valid, which is how it says that the queue is
    closed }
  Result := TDelayedTaskHandle.Create(Queued);
  if Queued = nil then Exit;
  { a time that is over is now }
  if Time <= TTimeTicks.Now then AddReady(Queued) else AddDelayed(Queued, Time);
end;

function TTaskQueue.PendingCount: SizeInt;
begin
  Result := FPendingCount;
end;

function TTaskQueue.HasReadyTask: Boolean;
var I: SizeInt;
begin
  { as time goes by, some of those that wait become ready }
  MoveRipe;
  { cancelled ones are still among them }
  for I := FFirst to FFirst + FReadyCount - 1 do
    if FReady[I].IsPending then Exit(True);
  for I := 0 to High(FDeferred) do
    if FDeferred[I].IsPending then Exit(True);
  Result := False;
end;

function TTaskQueue.NextDelayedTime(out Time: TTimeTicks): Boolean;
begin
  Result := FDelayedCount > 0;
  if Result then Time := FDelayed[0].FRunTime;
end;

{ --------------------------------------- TSingleThreadTaskExecutor --- }

constructor TSingleThreadTaskExecutor.Create;
begin
  inherited Create;
  { the queue lives as long as somebody has a reference to it, also after the
    executor }
  FQueue := TTaskQueue.Create;
  FTaskRunner := FQueue;
  { from now on CurrentTaskRunner is this one }
  FHandle := TCurrentDefaultHandle.Create(FTaskRunner);
  { and every TRunLoop gets its work here }
  RegisterRunLoopDelegate(Self);
end;

destructor TSingleThreadTaskExecutor.Destroy;
begin
  { what the tasks have may still ask for the runner }
  if FQueue <> nil then FQueue.Shutdown;
  FHandle.Free;
  inherited;
end;

procedure TSingleThreadTaskExecutor.Run(TasksAllowed: Boolean);
var HasTime: Boolean; Time: TTimeTicks;
begin
  FQuit := False;
  while not FQuit do
  begin
    { one after the other as long as there is one, and look at FQuit after
      each }
    if TasksAllowed and FQueue.RunNext(IsRunLoopNested) then Continue;
    { there was nothing to do }
    if ShouldQuitWhenIdle then Break;
    { nothing right now: until when? Without tasks only the system can bring any
      work }
    HasTime := TasksAllowed and FQueue.NextDelayedTime(Time);
    if not HasTime then Time := Default(TTimeTicks);
    WaitForWork(HasTime, Time);
  end;
  { an outer loop goes on, unless it was told to end: see TRunLoop.AfterRun }
  FQuit := False;
end;

procedure TSingleThreadTaskExecutor.Quit;
begin
  FQuit := True;
end;

procedure TSingleThreadTaskExecutor.WaitForWork(HasTime: Boolean; Until_: TTimeTicks);
var Delay: TTimeDelta;
begin
  { Otherwise nothing would ever happen again: a loop that nobody ends }
  CHECK(HasTime);
  Delay := Until_ - TTimeTicks.Now;
  if Delay.is_positive then PlatformSleep(Delay.InMicroseconds);
end;

end.
