{ base.task.single_thread_task_executor - the queue of the program's one thread,
  and what does its work. Its interface is that of
  base/task/single_thread_task_executor.h, Chromium 150.0.7871.323, and the
  order of the tasks that of base/task/sequence_manager. Copyright 2018 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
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

{$mode delphi}{$H+}{$modeswitch functionreferences}

interface

uses base.functional.callback, base.run_loop, base.task.sequenced_task_runner, base.time.time;

type
  TTaskQueue = class;

  TQueuedTask = class(TInterfacedObject, IPendingTask)
  private
    FClosure: TClosure;
    { nil when it is done, cancelled or dropped }
    FQueue: TTaskQueue;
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
    FFirst, FReadyCount: SizeInt;
    { those that were not done in an inner loop }
    FDeferred: TTasks;
    { a heap with the earliest at 0 }
    FDelayed: TTasks;
    FDelayedCount: SizeInt;
    { not cancelled ones, everywhere }
    FPendingCount: SizeInt;
    FNextNumber: Int64;
    FClosed: Boolean;
    function NewTask(const Closure: TClosure; Nestable: Boolean): TQueuedTask;
    procedure AddReady(Task: TQueuedTask);
    procedure PutBackDeferred;
    function Earlier(A, B: TQueuedTask): Boolean;
    procedure Place(Task: TQueuedTask; Index: SizeInt);
    procedure SiftUp(Index: SizeInt);
    procedure SiftDown(Index: SizeInt);
    procedure AddDelayed(Task: TQueuedTask; Time: TTimeTicks);
    procedure RemoveDelayed(Index: SizeInt);
    procedure MoveRipe;
    function TakeNext(Nested: Boolean): TQueuedTask;
  public
    destructor Destroy; override;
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
  Result := FQueue <> nil;
end;

procedure TQueuedTask.Cancel;
var Closure: TClosure; Queue: TTaskQueue;
begin
  if FQueue = nil then Exit;
  Queue := FQueue;
  FQueue := nil;
  Dec(Queue.FPendingCount);
  { what the closure has is freed at the end of this procedure, when the queue is
    in order again }
  Closure := FClosure;
  FClosure := nil;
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
  if FClosed then Exit;
  FClosed := True;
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
    Task.FClosure := nil;
    Task._Release;
  end;
end;

function TTaskQueue.NewTask(const Closure: TClosure; Nestable: Boolean): TQueuedTask;
begin
  CHECK(Assigned(Closure));
  if FClosed then Exit(nil);
  Result := TQueuedTask.Create;
  Result._AddRef;
  Result.FClosure := Closure;
  Result.FQueue := Self;
  Result.FNestable := Nestable;
  Result.FHeapIndex := -1;
  Inc(FPendingCount);
end;

procedure TTaskQueue.AddReady(Task: TQueuedTask);
begin
  if FFirst + FReadyCount = Length(FReady) then
  begin
    { either there is much room at the beginning, or it must grow }
    if FFirst > FReadyCount then
    begin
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
  Task := FDelayed[Index];
  while Index > 0 do
  begin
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
  Task.FNumber := FNextNumber;
  Inc(FNextNumber);
  if FDelayedCount = Length(FDelayed) then SetLength(FDelayed, 16 + 2 * FDelayedCount);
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
  if not Nested then PutBackDeferred;
  MoveRipe;
  while FReadyCount > 0 do
  begin
    Result := FReady[FFirst];
    Inc(FFirst);
    Dec(FReadyCount);
    if not Result.IsPending then Result._Release
    else if Nested and not Result.FNestable then
    begin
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
  Closure := Task.FClosure;
  Task.FClosure := nil;
  Task.FQueue := nil;
  Dec(FPendingCount);
  Task._Release;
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
  Result := TDelayedTaskHandle.Create(Queued);
  if Queued = nil then Exit;
  if Time <= TTimeTicks.Now then AddReady(Queued) else AddDelayed(Queued, Time);
end;

function TTaskQueue.PendingCount: SizeInt;
begin
  Result := FPendingCount;
end;

function TTaskQueue.HasReadyTask: Boolean;
var I: SizeInt;
begin
  MoveRipe;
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
  FQueue := TTaskQueue.Create;
  FTaskRunner := FQueue;
  FHandle := TCurrentDefaultHandle.Create(FTaskRunner);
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
    if TasksAllowed and FQueue.RunNext(IsRunLoopNested) then Continue;
    if ShouldQuitWhenIdle then Break;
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
