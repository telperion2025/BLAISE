{ blink.event_loop - tasks of a page: what is done next, and what after some time. In place of Chromium 150's
  third_party/blink/renderer/platform/scheduler. Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.

  What is different here: one queue for everything on one thread. Tasks of the same time run in the order in which they
  were posted. For tests the clock can jump to the next task in place of waiting. }
unit blink.event_loop;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  blink.heap;

type
  { Something to be done later. Those that are waiting keep alive what they hold. }
  TTask = class(TGarbageCollected)
  private
    FIsCanceled, FIsPosted: Boolean;
    { microseconds }
    FTime: Int64;
    { The how manieth it was. Of two for the same time the older one comes first. }
    FOrder: Int64;
  public
    procedure Run; virtual; abstract;
    { it will not run any more }
    procedure Cancel;
    { the page does not want any more what this brings }
    procedure Abort; virtual;
    property IsCanceled: Boolean read FIsCanceled;
    property IsPosted: Boolean read FIsPosted;
    property Time: Int64 read FTime;
  end;

  TTaskProcedure = procedure of object;

  { Calls a method of an object that it holds. }
  TMethodTask = class(TTask)
  private
    FOwner: TGarbageCollected;
    FMethod: TTaskProcedure;
  public
    constructor Create(Owner: TGarbageCollected; Method: TTaskProcedure);
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  { nobody looks: rather than to wait the clock jumps }
  SkipsWaiting: Boolean;
  { microseconds that it has jumped }
  SkippedTime: Int64;
  { how many tasks have begun }
  CountOfTasks: Int64;
  { the microtasks, after every task }
  AfterTask: procedure;
  { of the network: whether something is on its way there }
  OnIsNetworkBusy: function: Boolean;
  { Lets it go on. If nothing has come it waits, but no longer than so many microseconds; with -1 for ever }
  OnWaitForNetwork: procedure(Micros: Int64);

{ Task will run once, not before the delay is over. }
procedure PostTask(Task: TTask; DelayInMilliseconds: Double = 0);
{ The same for a method of Owner, which stays alive until then. }
procedure PostMethod(Owner: TGarbageCollected; Method: TTaskProcedure; DelayInMilliseconds: Double = 0);
{ microseconds from some moment }
function LoopTime: Int64;
{ of the next task: 0 if it can run now, and -1 if there is none }
function TimeToNextTask: Int64;
{ runs one, waiting for it if it has to. False if there is none }
function RunNextTask: Boolean;
{ what OnWaitForNetwork does, if there is a network }
procedure WaitForNetwork(Micros: Int64);
{ forgets all }
procedure ClearTasks;

implementation

uses
  blaise.platform;

type
  { All tasks, ordered so that the first one is always at the front: the one at I is not after those at 2 * I + 1 and 2
    * I + 2. }
  TQueue = class(TGarbageCollected)
  public
    Tasks: array of TTask;
    Count: SizeInt;
    Order: Int64;
    procedure Trace(Visitor: TVisitor); override;
    procedure Add(Task: TTask);
    procedure RemoveFirst;
  end;

var
  Queue: TPersistent<TQueue>;

{ Which of the two comes first? }
function IsBefore(A, B: TTask): Boolean; inline;
begin
  Result := (A.FTime < B.FTime) or ((A.FTime = B.FTime) and (A.FOrder < B.FOrder));
end;

procedure TQueue.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to Count - 1 do
    Visitor.Trace(Tasks[I]);
end;

{ Puts it at the end and lets it rise as long as it is before the one above it. }
procedure TQueue.Add(Task: TTask);
var
  I, Up: SizeInt;
begin
  if Count = Length(Tasks) then
    SetLength(Tasks, 2 * Count + 16);
  I := Count;
  Inc(Count);
  while I > 0 do
  begin
    Up := (I - 1) div 2;
    if not IsBefore(Task, Tasks[Up]) then
      Break;
    Tasks[I] := Tasks[Up];
    I := Up;
  end;
  Tasks[I] := Task;
end;

{ The last one takes the place of the first, and sinks as long as one of the two below it is before it. }
procedure TQueue.RemoveFirst;
var
  I, Down: SizeInt;
  Last: TTask;
begin
  Dec(Count);
  Last := Tasks[Count];
  Tasks[Count] := nil;
  if Count = 0 then
    Exit;
  I := 0;
  while True do
  begin
    Down := 2 * I + 1;
    if Down >= Count then
      Break;
    if (Down + 1 < Count) and IsBefore(Tasks[Down + 1], Tasks[Down]) then
      Inc(Down);
    if not IsBefore(Tasks[Down], Last) then
      Break;
    Tasks[I] := Tasks[Down];
    I := Down;
  end;
  Tasks[I] := Last;
end;

{ Most have nobody to tell. }
procedure TTask.Abort;
begin
  Cancel;
end;

{ It stays in the queue until its turn comes, and is thrown away then. }
procedure TTask.Cancel;
begin
  FIsCanceled := True;
end;

constructor TMethodTask.Create(Owner: TGarbageCollected; Method: TTaskProcedure);
begin
  FOwner := Owner;
  FMethod := Method;
end;

procedure TMethodTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FOwner);
end;

procedure TMethodTask.Run;
begin
  FMethod();
end;

{ The clock of the computer, and what it has jumped. }
function LoopTime: Int64;
begin
  Result := PlatformMicros + SkippedTime;
end;

procedure PostTask(Task: TTask; DelayInMilliseconds: Double);
begin
  if Queue.Obj = nil then
    Queue.Obj := TQueue.Create;
  Task.FIsPosted := True;
  Task.FIsCanceled := False;
  Task.FTime := LoopTime;
  if DelayInMilliseconds > 0 then
    Task.FTime := Task.FTime + Round(DelayInMilliseconds * 1000);
  Inc(Queue.Obj.Order);
  Task.FOrder := Queue.Obj.Order;
  Queue.Obj.Add(Task);
end;

procedure PostMethod(Owner: TGarbageCollected; Method: TTaskProcedure; DelayInMilliseconds: Double);
begin
  PostTask(TMethodTask.Create(Owner, Method), DelayInMilliseconds);
end;

{ Takes those away from the front that will not run. }
procedure DropCanceled;
begin
  if Queue.Obj = nil then
    Exit;
  while (Queue.Obj.Count > 0) and Queue.Obj.Tasks[0].FIsCanceled do
    Queue.Obj.RemoveFirst;
end;

{ Microseconds. }
function TimeToNextTask: Int64;
begin
  DropCanceled;
  if (Queue.Obj = nil) or (Queue.Obj.Count = 0) then
    Exit(-1);
  Result := Queue.Obj.Tasks[0].FTime - LoopTime;
  if Result < 0 then
    Result := 0;
end;

procedure WaitForNetwork(Micros: Int64);
begin
  if Assigned(OnWaitForNetwork) then
    OnWaitForNetwork(Micros);
end;

{ Waits if it has to, runs one task, and then all that promises have to do. While something is on its way over the
  network, that may bring a new task at any time, also when there is none yet. }
function RunNextTask: Boolean;
var
  Wait: Int64;
  Task: TTask;
begin
  Wait := TimeToNextTask;
  while Assigned(OnIsNetworkBusy) and OnIsNetworkBusy() do
  begin
    WaitForNetwork(Wait);
    Wait := TimeToNextTask;
    if Wait = 0 then
      Break;
  end;
  if Wait < 0 then
    Exit(False);
  if Wait > 0 then
    if SkipsWaiting then
      Inc(SkippedTime, Wait)
    else
      PlatformSleep(Wait);
  Task := Queue.Obj.Tasks[0];
  { It is taken out first, as it may post itself again. }
  Queue.Obj.RemoveFirst;
  Task.FIsPosted := False;
  Inc(CountOfTasks);
  Task.Run;
  if Assigned(AfterTask) then
    AfterTask();
  Result := True;
end;

{ The next task makes a new queue. }
procedure ClearTasks;
begin
  Queue.Obj := nil;
end;

end.
