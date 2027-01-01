{ run_loop_unittest - tests of base.run_loop, base.task.sequenced_task_runner
  and base.task.single_thread_task_executor. Ported from
  base/run_loop_unittest.cc, base/task/sequenced_task_runner_unittest.cc,
  base/task/single_thread_task_runner_unittest.cc,
  base/task/sequence_manager/sequence_manager_impl_unittest.cc,
  base/test/task_environment_unittest.cc and base/cancelable_callback_unittest.cc,
  Chromium 150.0.7871.323. Copyright 2016 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is not here:
  - From all of them: what needs other threads.
  - From run_loop_unittest: DisallowRunning and ExpiredDisallowRunning, as
    ScopedDisallowRunningRunLoop is not ported.
  - From sequence_manager_impl_unittest: all about more than one queue, fences,
    priorities, throttling, observers of tasks and the wake-ups of the message
    pump; and ImmediateTasksAreNotStarvedByDelayedTasks, see the unit.
  - From task_environment_unittest: what is about the thread pool, and what is
    the same for each clock. There a CancelableClosure takes its task from the
    queue; here a handle does.
  HeapOrder and WithoutMockTime are not the original's. }
unit run_loop_unittest;

{$mode delphi}{$H+}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  base.functional.callback, base.memory.weak_ptr, base.run_loop, base.task.sequenced_task_runner,
  base.test.task_environment, base.time.time, blaise.testing;

var
  Env: TTaskEnvironment;
  { what was done, a letter each }
  Log: string;

procedure SetUp(MockTime: Boolean = True);
begin
  Log := '';
  Env := TTaskEnvironment.Create(MockTime);
end;

procedure TearDown;
begin
  Env.Free;
  Env := nil;
end;

{ a task that only writes its letter }
function Note(const Letter: string): TClosure;
begin
  Result := procedure begin Log := Log + Letter; end;
end;

{ to be done as soon as possible }
procedure Post(const Task: TClosure);
begin
  CurrentTaskRunner.PostTask(Task);
end;

{ to be done later }
procedure PostIn(Delay: TTimeDelta; const Task: TClosure);
begin
  CurrentTaskRunner.PostDelayedTask(Task, Delay);
end;

procedure RunUntilIdle;
begin
  Env.RunUntilIdle;
end;

{ -------------------------------------------------------- run loops --- }

{ quitting when idle still does what is waiting, but nothing that is for later }
procedure QuitWhenIdle;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Post(ThenRun(Loop.QuitWhenIdle, Note('q')));
  Post(Note('a'));
  PostIn(Days(1), Note('never'));
  Loop.Run;
  EXPECT_EQ('qa', Log);
  Loop.Free;
  TearDown;
end;

{ a loop within a task of another loop }
procedure RunNestedLoop;
var Nested: TRunLoop;
begin
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Post(ThenRun(Nested.QuitWhenIdle, Note('n')));
  PostIn(Days(1), Note('never'));
  Nested.Run;
  Nested.Free;
  Log := Log + 'e';
end;

{ the inner loop does the tasks of the outer one too, and ends only then }
procedure QuitWhenIdleNestedLoop;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Post(RunNestedLoop);
  Post(ThenRun(Loop.QuitWhenIdle, Note('q')));
  Post(Note('a'));
  PostIn(Days(1), Note('never'));
  Loop.Run;
  { the task that began first ends last }
  EXPECT_EQ('qane', Log);
  Loop.Free;
  TearDown;
end;

{ the same as something that can be handed on }
procedure QuitWhenIdleClosure;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Post(Loop.QuitWhenIdleClosure);
  Post(Note('a'));
  PostIn(Days(1), Note('never'));
  Loop.Run;
  EXPECT_EQ('a', Log);
  Loop.Free;
  TearDown;
end;

{ what was handed on may live longer than the loop }
procedure QuitWhenIdleClosureAfterRunLoopScope;
var Loop: TRunLoop; Quit, QuitIdle: TClosure;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  QuitIdle := Loop.QuitWhenIdleClosure;
  Quit := Loop.QuitClosure;
  Loop.RunUntilIdle;
  EXPECT_FALSE(Loop.AnyQuitCalled);
  Loop.Free;
  { nothing happens }
  QuitIdle();
  Quit();
  TearDown;
end;

procedure CheckRunning;
begin
  EXPECT_TRUE(IsRunLoopRunning);
end;

procedure IsRunningOnCurrentThread;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  EXPECT_FALSE(IsRunLoopRunning);
  Post(CheckRunning);
  Post(Loop.QuitClosure);
  Loop.Run;
  EXPECT_FALSE(IsRunLoopRunning);
  Loop.Free;
  TearDown;
end;

{ is one loop running within another? }
procedure CheckNested;
begin
  EXPECT_TRUE(IsRunLoopNested);
end;

procedure NestAndCheck;
var Nested: TRunLoop;
begin
  EXPECT_FALSE(IsRunLoopNested);
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Post(CheckNested);
  Post(Nested.QuitClosure);
  { making one is not enough, it must run }
  EXPECT_FALSE(IsRunLoopNested);
  Nested.Run;
  EXPECT_FALSE(IsRunLoopNested);
  Nested.Free;
end;

procedure IsNestedOnCurrentThread;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  EXPECT_FALSE(IsRunLoopNested);
  Post(NestAndCheck);
  Post(Loop.QuitClosure);
  Loop.Run;
  Loop.Free;
  TearDown;
end;

{ with CannotRunUntilIdleThenRunIfQuit and CannotRunAgainIfQuitWhenIdle }
procedure CannotRunMoreThanOnce;
var Loop: TRunLoop;

  procedure Again;
  begin
    Loop.Run;
  end;

  procedure AgainUntilIdle;
  begin
    Loop.RunUntilIdle;
  end;

begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Post(Loop.QuitClosure);
  Loop.Run;
  { it has been quit, so it cannot run again }
  EXPECT_CHECK_DEATH(Again);
  Loop.Free;
  Loop := TRunLoop.Create;
  Post(Loop.QuitClosure);
  Loop.RunUntilIdle;
  Post(DoNothing);
  EXPECT_CHECK_DEATH(Again);
  Loop.Free;
  Loop := TRunLoop.Create;
  Post(Loop.QuitWhenIdleClosure);
  Loop.RunUntilIdle;
  EXPECT_CHECK_DEATH(AgainUntilIdle);
  Loop.Free;
  TearDown;
end;

{ with CanRunUntilIdleThenRunIfNotQuit }
procedure CanRunUntilIdleMoreThanOnce;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Post(Note('a'));
  Loop.RunUntilIdle;
  Post(Note('b'));
  Loop.RunUntilIdle;
  Loop.RunUntilIdle;
  EXPECT_EQ('ab', Log);
  Post(Loop.QuitClosure);
  Loop.Run;
  Loop.Free;
  TearDown;
end;

{ a loop that is quit before it runs does nothing }
procedure QuitBeforeRun;
var Loop: TRunLoop;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Loop.Quit;
  Post(Note('a'));
  Loop.Run;
  EXPECT_EQ('', Log);
  Loop.Free;
  TearDown;
end;

{ is told when a loop within another begins and ends }
type
  TLoggingObserver = class(TNestingObserver)
    procedure OnBeginNestedRunLoop; override;
    procedure OnExitNestedRunLoop; override;
  end;

procedure TLoggingObserver.OnBeginNestedRunLoop;
begin
  Log := Log + '(';
end;

procedure TLoggingObserver.OnExitNestedRunLoop;
begin
  Log := Log + ')';
end;

procedure NestAndQuit;
var Nested: TRunLoop;
begin
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Post(Nested.QuitClosure);
  Nested.Run;
  Nested.Free;
end;

{ the second one begins while the first is still running }
procedure NestingObservers;
var Loop: TRunLoop; Observer: TLoggingObserver;
begin
  SetUp(False);
  Observer := TLoggingObserver.Create;
  AddNestingObserver(Observer);
  Post(NestAndQuit);
  Post(Note('a'));
  Post(NestAndQuit);
  Post(Note('b'));
  Loop := TRunLoop.Create;
  Loop.RunUntilIdle;
  EXPECT_EQ('(a(b))', Log);
  Loop.Free;
  RemoveNestingObserver(Observer);
  Observer.Free;
  TearDown;
end;

{ without a queue there can be no loop }
procedure MustRegisterBeforeInstantiating;

  procedure Make;
  begin
    TRunLoop.Create.Free;
  end;

begin
  EXPECT_CHECK_DEATH(Make);
end;

{ a loop that does not allow the tasks of others }
procedure NestByDefault;
var Nested: TRunLoop;
begin
  Nested := TRunLoop.Create;
  { returns at once: what there is to do is not its business }
  Nested.RunUntilIdle;
  Nested.Free;
  Log := Log + 'e';
end;

procedure NestableTasksDontRunInDefaultNestedLoops;
begin
  SetUp(False);
  Post(NestByDefault);
  Post(Note('a'));
  RunUntilIdle;
  EXPECT_EQ('ea', Log);
  TearDown;
end;

{ -------------------------------------------------- the task runner --- }

{ with DelayedTaskHandle_CancelTask, _DestroyTask and _PostTaskFailed }
procedure DelayedTaskHandle;
var Handle: TDelayedTaskHandle; Runner: ISequencedTaskRunner;
begin
  SetUp;
  EXPECT_FALSE(Handle.IsValid);
  Handle := CurrentTaskRunner.PostCancelableDelayedTask(Note('a'), Seconds(1));
  EXPECT_TRUE(Handle.IsValid);
  EXPECT_EQ(1, Env.PendingTaskCount);
  Env.FastForwardUntilNoTasksRemain;
  { it has run, so there is nothing left to call back }
  EXPECT_FALSE(Handle.IsValid);
  EXPECT_EQ(0, Env.PendingTaskCount);
  EXPECT_EQ('a', Log);
  Handle := CurrentTaskRunner.PostCancelableDelayedTask(Note('b'), Seconds(1));
  EXPECT_TRUE(Handle.IsValid);
  Handle.CancelTask;
  EXPECT_FALSE(Handle.IsValid);
  EXPECT_EQ(0, Env.PendingTaskCount);
  Handle := CurrentTaskRunner.PostCancelableDelayedTask(Note('c'), Seconds(1));
  Runner := CurrentTaskRunner;
  TearDown;
  EXPECT_FALSE(Handle.IsValid);
  { the queue is closed }
  Handle := Runner.PostCancelableDelayedTask(Note('d'), Seconds(1));
  EXPECT_FALSE(Handle.IsValid);
  EXPECT_FALSE(Runner.PostTask(Note('e')));
  EXPECT_EQ('a', Log);
end;

{ the queue that is meant when none is named }
procedure CurrentDefaultHandle;
var First, Second: ISequencedTaskRunner; Handle: TCurrentDefaultHandle; Other: TTaskEnvironment;

  procedure Get;
  begin
    CurrentTaskRunner;
  end;

begin
  EXPECT_FALSE(HasCurrentTaskRunner);
  SetUp(False);
  EXPECT_TRUE(HasCurrentTaskRunner);
  First := CurrentTaskRunner;
  { for a while there is none }
  Handle := TCurrentDefaultHandle.Create(nil);
  EXPECT_FALSE(HasCurrentTaskRunner);
  EXPECT_CHECK_DEATH(Get);
  Handle.Free;
  EXPECT_TRUE(CurrentTaskRunner = First);
  TearDown;
  Other := TTaskEnvironment.Create;
  Second := CurrentTaskRunner;
  { for a while it is the first one again }
  Handle := TCurrentDefaultHandle.Create(First);
  EXPECT_TRUE(CurrentTaskRunner = First);
  Handle.Free;
  EXPECT_TRUE(CurrentTaskRunner = Second);
  Other.Free;
  EXPECT_FALSE(HasCurrentTaskRunner);
end;

{ cancelable_callback_unittest's PostTask and PostTaskAndReply }
procedure CancelableClosures;
{ a task that can be called off although it is in the queue already }
var Cancelable: TCancelableClosure; Loop: TRunLoop;
begin
  SetUp;
  Cancelable := TCancelableClosure.Create(Note('a'));
  Post(Cancelable.Callback);
  RunUntilIdle;
  EXPECT_EQ('a', Log);
  { posted, but called off before it could run }
  Post(Cancelable.Callback);
  Cancelable.Cancel;
  RunUntilIdle;
  EXPECT_EQ('a', Log);
  Cancelable.Reset(Note('b'));
  { only a part of the task is called off }
  Post(ThenRun(Cancelable.Callback, Note('c')));
  Cancelable.Cancel;
  RunUntilIdle;
  EXPECT_EQ('ac', Log);
  Cancelable.Reset(Note('d'));
  Loop := TRunLoop.Create;
  { one task, and another one when it is done }
  PostTaskAndReply(CurrentTaskRunner, Note('1'), ThenRun(Cancelable.Callback, Loop.QuitClosure));
  Loop.Run;
  Loop.Free;
  EXPECT_EQ('ac1d', Log);
  Loop := TRunLoop.Create;
  PostTaskAndReply(CurrentTaskRunner, Note('2'), ThenRun(Cancelable.Callback, Loop.QuitClosure));
  Cancelable.Cancel;
  Loop.Run;
  Loop.Free;
  EXPECT_EQ('ac1d2', Log);
  Cancelable.Reset(Note('e'));
  { never done, as the queue goes away first }
  PostTaskAndReply(CurrentTaskRunner, DoNothing, Cancelable.Callback);
  TearDown;
  EXPECT_EQ('ac1d2', Log);
  Cancelable.Free;
end;

type
  TLoggingObject = class
    destructor Destroy; override;
  end;

destructor TLoggingObject.Destroy;
begin
  Log := Log + 'f';
  inherited;
end;

{ an object that is freed by a task, and not at once }
procedure TestDeleteSoon;
begin
  SetUp;
  DeleteSoon(CurrentTaskRunner, TLoggingObject.Create);
  EXPECT_EQ('', Log);
  RunUntilIdle;
  EXPECT_EQ('f', Log);
  TearDown;
end;

{ ------------------------------------------------- order in a queue --- }

{ the first one posted is the first one done }
procedure SingleQueuePosting;
begin
  SetUp;
  Post(Note('1'));
  Post(Note('2'));
  Post(Note('3'));
  RunUntilIdle;
  EXPECT_EQ('123', Log);
  TearDown;
end;

{ and NonNestableTaskPosting }
procedure NonNestableTaskExecutesInExpectedOrder;
begin
  SetUp;
  Post(Note('1'));
  Post(Note('2'));
  Post(Note('3'));
  Post(Note('4'));
  CurrentTaskRunner.PostNonNestableTask(Note('5'));
  RunUntilIdle;
  EXPECT_EQ('12345', Log);
  TearDown;
end;

{ two of the tasks must wait until this one is done }
procedure PostFromNestedLoop;
begin
  CurrentTaskRunner.PostNonNestableTask(Note('3'));
  CurrentTaskRunner.PostNonNestableTask(Note('4'));
  Post(Note('5'));
  Post(Note('6'));
  RunUntilIdle;
end;

{ 5 and 6 may run in the inner loop, but 3 and 4 only after it }
procedure NonNestableTasksDoesntExecuteInNestedLoop;
begin
  SetUp;
  Post(Note('1'));
  Post(Note('2'));
  Post(PostFromNestedLoop);
  RunUntilIdle;
  EXPECT_EQ('125634', Log);
  TearDown;
end;

{ the original's name goes on with QueueTimeShifts, which is not kept here }
procedure NonNestableTasksAtEndOfNestedLoop;
var Nested: TRunLoop;
begin
  SetUp;
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Post(Note('1'));
  Post(ThenRun(Note('2'), Nested.Run));
  Post(Note('3'));
  CurrentTaskRunner.PostNonNestableTask(Note('7'));
  Post(Note('4'));
  CurrentTaskRunner.PostNonNestableTask(Note('8'));
  Post(Note('5'));
  CurrentTaskRunner.PostNonNestableTask(Note('9'));
  Post(ThenRun(Note('6'), Nested.Quit));
  RunUntilIdle;
  EXPECT_EQ('123456789', Log);
  Nested.Free;
  TearDown;
end;

{ a task for later runs neither too early nor too late }
procedure DelayedTaskPosting;
var Handle: TDelayedTaskHandle;
begin
  SetUp;
  PostIn(Milliseconds(10), Note('1'));
  EXPECT_TRUE(Env.NextTaskDelay = Milliseconds(10));
  EXPECT_TRUE(Env.IsIdle);
  Env.FastForwardBy(Milliseconds(9));
  EXPECT_EQ('', Log);
  Env.FastForwardBy(Milliseconds(1));
  EXPECT_EQ('1', Log);
  EXPECT_TRUE(Env.IsIdle);
  { DelayedTaskAtPosting }
  Handle := CurrentTaskRunner.PostCancelableDelayedTaskAt(Note('2'), TTimeTicks.Now + Milliseconds(10));
  Env.FastForwardBy(Milliseconds(9));
  EXPECT_EQ('1', Log);
  Env.FastForwardBy(Milliseconds(1));
  EXPECT_EQ('12', Log);
  { DelayedTaskAtPosting_Immediate }
  Handle := CurrentTaskRunner.PostCancelableDelayedTaskAt(Note('3'), Default(TTimeTicks));
  EXPECT_FALSE(Env.IsIdle);
  EXPECT_TRUE(Handle.IsValid);
  RunUntilIdle;
  EXPECT_EQ('123', Log);
  TearDown;
end;

{ DelayedTaskPosting_MultipleTasks_DecendingOrder and _AscendingOrder }
procedure DelayedTaskPosting_MultipleTasks;
begin
  SetUp;
  PostIn(Milliseconds(10), Note('1'));
  PostIn(Milliseconds(8), Note('2'));
  PostIn(Milliseconds(5), Note('3'));
  EXPECT_TRUE(Env.NextTaskDelay = Milliseconds(5));
  Env.FastForwardBy(Milliseconds(5));
  EXPECT_EQ('3', Log);
  EXPECT_TRUE(Env.NextTaskDelay = Milliseconds(3));
  Env.FastForwardBy(Milliseconds(3));
  EXPECT_EQ('32', Log);
  Env.FastForwardBy(Milliseconds(2));
  EXPECT_EQ('321', Log);
  PostIn(Milliseconds(1), Note('4'));
  PostIn(Milliseconds(5), Note('5'));
  PostIn(Milliseconds(10), Note('6'));
  Env.FastForwardBy(Milliseconds(1));
  EXPECT_EQ('3214', Log);
  Env.FastForwardBy(Milliseconds(4));
  EXPECT_EQ('32145', Log);
  Env.FastForwardBy(Milliseconds(5));
  EXPECT_EQ('321456', Log);
  TearDown;
end;

{ both are late already, but the one that was meant to be first is first }
procedure DelayedTaskDoesNotSkipAHeadOfShorterDelayedTask;
begin
  SetUp;
  PostIn(Milliseconds(10), Note('1'));
  PostIn(Milliseconds(5), Note('2'));
  Env.AdvanceClock(Milliseconds(20));
  RunUntilIdle;
  EXPECT_EQ('21', Log);
  TearDown;
end;

{ has an object that is freed with it }
function OwningTask: TClosure;
var Object_: IInterface;

  function Make: IInterface;
  begin
    Result := TInterfacedObject.Create;
  end;

begin
  Object_ := Make;
  Result :=
    procedure
    begin
      EXPECT_TRUE(Object_ = nil, 'must not run');
    end;
end;

type
  { cancels a task when it is freed }
  TCanceler = class(TInterfacedObject)
    Handle: TDelayedTaskHandle;
    destructor Destroy; override;
  end;

destructor TCanceler.Destroy;
begin
  Log := Log + 'c';
  Handle.CancelTask;
  inherited;
end;

function CancelingTask(const Handle: TDelayedTaskHandle): TClosure;
var Canceler: TCanceler; Kept: IInterface;
begin
  Canceler := TCanceler.Create;
  Canceler.Handle := Handle;
  Kept := Canceler;
  Result :=
    procedure
    begin
      EXPECT_TRUE(Kept = nil, 'must not run');
    end;
end;

{ in a procedure of its own, which lets go of the tasks at its end }
procedure PostCanceler;
begin
  Post(CancelingTask(CurrentTaskRunner.PostCancelableDelayedTask(DoNothing, Seconds(10))));
  PostIn(Seconds(20), CancelingTask(CurrentTaskRunner.PostCancelableDelayedTask(DoNothing, Seconds(10))));
  PostIn(Seconds(5), OwningTask);
end;

{ with PendingDelayedTasksRemovedOnShutdown }
procedure CancelDelayedTaskDuringQueueDestruction;
begin
  SetUp;
  PostCanceler;
  EXPECT_EQ(5, Env.PendingTaskCount);
  TearDown;
  { both were freed, and none has run }
  EXPECT_EQ('cc', Log);
end;

{ each one posts the next }
function Countdown(N: LongInt): TClosure;
begin
  Result :=
    procedure
    begin
      Log := Log + Chr(Ord('0') + N);
      if N > 1 then Post(Countdown(N - 1));
    end;
end;

procedure ReentrantPosting;
begin
  SetUp;
  Post(Countdown(3));
  RunUntilIdle;
  EXPECT_EQ('321', Log);
  TearDown;
end;

{ what the inner loop posts comes after what is waiting }
procedure PostOneFromNestedLoop;
begin
  Post(Note('1'));
  RunUntilIdle;
end;

procedure PostFromNestedRunloop;
begin
  SetUp;
  Post(Note('0'));
  Post(PostOneFromNestedLoop);
  Post(Note('2'));
  RunUntilIdle;
  EXPECT_EQ('021', Log);
  TearDown;
end;

{ is this in an inner loop? }
procedure NoteNested;
begin
  if IsRunLoopNested then Log := Log + 'n' else Log := Log + 'o';
end;

{ the loop is quit before the second task can run in it }
procedure PostAndQuitFromNestedLoop;
var Nested: TRunLoop;
begin
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  Post(Nested.QuitClosure);
  Post(NoteNested);
  Nested.Run;
  Nested.Free;
end;

procedure QuitWhileNested;
begin
  SetUp;
  Post(PostAndQuitFromNestedLoop);
  RunUntilIdle;
  EXPECT_EQ('o', Log);
  TearDown;
end;

{ the time to quit is over before the loop even starts }
procedure NestWithDelayedQuit;
var Nested: TRunLoop;
begin
  Nested := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
  PostIn(Milliseconds(100), Nested.QuitClosure);
  Env.AdvanceClock(Milliseconds(200));
  Nested.Run;
  Nested.Free;
  Log := Log + 'e';
end;

procedure DelayedTaskRunsInNestedMessageLoop;
begin
  SetUp;
  Post(NestWithDelayedQuit);
  RunUntilIdle;
  EXPECT_EQ('e', Log);
  TearDown;
end;

{ Many tasks at times by chance, a third of them cancelled again }
procedure HeapOrder;
const Count = 2000;
var
  I, Seed, Done: LongInt;
  Last: TTimeTicks;
  Handles: array[0..Count - 1] of TDelayedTaskHandle;
  Ok: Boolean;

  function Random_(Limit: LongInt): LongInt;
  begin
    { always the same numbers, so that an error can be found again }
    Seed := (Int64(Seed) * 48271) mod 2147483647;
    Result := Seed mod Limit;
  end;

  { runs at its time, and never before one with an earlier time }
  function Check(Time: TTimeTicks): TClosure;
  begin
    Result :=
      procedure
      begin
        if (TTimeTicks.Now <> Time) or (Time < Last) then Ok := False;
        Last := Time;
        Inc(Done);
      end;
  end;

begin
  SetUp;
  Seed := 1;
  Done := 0;
  Ok := True;
  Last := Default(TTimeTicks);
  for I := 0 to Count - 1 do
    Handles[I] := CurrentTaskRunner.PostCancelableDelayedTaskAt(Check(TTimeTicks.Now + Milliseconds(1 + I * 7 mod 501)),
      TTimeTicks.Now + Milliseconds(1 + I * 7 mod 501));
  for I := 0 to Count div 3 - 1 do Handles[Random_(Count)].CancelTask;
  { so many must run, and each adds one }
  Done := -Env.PendingTaskCount;
  EXPECT_TRUE(Done < 0);
  Env.FastForwardUntilNoTasksRemain;
  EXPECT_TRUE(Ok);
  EXPECT_EQ(0, Done);
  EXPECT_EQ(0, Env.PendingTaskCount);
  TearDown;
end;

{ --------------------------------------------- the test environment --- }

{ time stands still until the test moves it }
procedure TaskEnvironmentBasic;
begin
  SetUp;
  Post(Note('a'));
  Post(Note('b'));
  PostIn(Seconds(3), Note('d'));
  PostIn(Seconds(1), Note('c'));
  PostIn(Minutes(20), Note('e'));
  PostIn(Days(20), Note('f'));
  EXPECT_EQ('', Log);
  RunUntilIdle;
  EXPECT_EQ('ab', Log);
  RunUntilIdle;
  EXPECT_EQ('ab', Log);
  Env.FastForwardBy(Seconds(1));
  EXPECT_EQ('abc', Log);
  Env.FastForwardBy(Seconds(5));
  EXPECT_EQ('abcd', Log);
  Env.FastForwardUntilNoTasksRemain;
  EXPECT_EQ('abcdef', Log);
  TearDown;
end;

{ with a clock of its own, 28 days take no time }
procedure DelayedTasksUnderMockTime;
var Start: TTimeTicks; Live: TLiveTicks; Time: TTime;
begin
  SetUp;
  { whole milliseconds, so that sums come out right }
  EXPECT_TRUE((TTimeTicks.Now.since_origin mod Milliseconds(1)).is_zero);
  EXPECT_TRUE((TTime.Now.since_origin mod Milliseconds(1)).is_zero);
  PostIn(Days(1), Note('b'));
  PostIn(Days(5), Note('c'));
  PostIn(Days(7), Note('d'));
  PostIn(Days(28), Note('e'));
  PostIn(Default(TTimeDelta), Note('a'));
  RunUntilIdle;
  EXPECT_EQ('a', Log);
  Start := TTimeTicks.Now;
  Live := TLiveTicks.Now;
  Time := TTime.Now;
  Env.FastForwardBy(Seconds(1));
  EXPECT_EQ('a', Log);
  EXPECT_TRUE(TTimeTicks.Now - Start = Seconds(1));
  Env.FastForwardBy(Days(1) - Seconds(1));
  EXPECT_EQ('ab', Log);
  EXPECT_TRUE(TTimeTicks.Now - Start = Days(1));
  Env.FastForwardUntilNoTasksRemain;
  EXPECT_EQ('abcde', Log);
  { all clocks go together }
  EXPECT_TRUE(TTimeTicks.Now - Start = Days(28));
  EXPECT_TRUE(TLiveTicks.Now - Live = Days(28));
  EXPECT_TRUE(TTime.Now - Time = Days(28));
  TearDown;
end;

{ the clock moves, but the tasks wait until somebody runs them }
procedure AdvanceClockDoesNotRunTasks;
begin
  SetUp;
  PostIn(Days(1), Note('a'));
  EXPECT_EQ(1, Env.PendingTaskCount);
  EXPECT_TRUE(Env.NextTaskIsDelayed);
  Env.AdvanceClock(Days(1));
  EXPECT_EQ(1, Env.PendingTaskCount);
  EXPECT_FALSE(Env.NextTaskIsDelayed);
  EXPECT_EQ('', Log);
  RunUntilIdle;
  EXPECT_EQ('a', Log);
  TearDown;
end;

{ moving by nothing runs what is waiting }
procedure FastForwardZero;
var I: LongInt;
begin
  SetUp;
  for I := 1 to 1000 do Post(Note('x'));
  Env.FastForwardBy(Default(TTimeDelta));
  EXPECT_EQ(1000, Length(Log));
  TearDown;
end;

{ moves the time within a task that runs because time was moved }
procedure PostAndFastForward;
begin
  if Length(Log) = 5 then Exit;
  Log := Log + 'x';
  PostIn(Milliseconds(1), PostAndFastForward);
  Env.FastForwardBy(Milliseconds(1));
end;

procedure NestedFastForwardBy;
var Start: TTimeTicks;
begin
  SetUp;
  Start := TTimeTicks.Now;
  PostAndFastForward;
  EXPECT_EQ('xxxxx', Log);
  EXPECT_TRUE(TTimeTicks.Now = Start + Milliseconds(5));
  TearDown;
end;

var
  Loops: array of TRunLoop;

{ each one starts a loop in the last, and the fourth ends all of them }
procedure PostAndRunLoop;
var Loop: TRunLoop;
begin
  if Length(Loops) < 4 then
  begin
    PostIn(Milliseconds(1), PostAndRunLoop);
    Loop := TRunLoop.Create(TRunLoopType.NestableTasksAllowed);
    SetLength(Loops, Length(Loops) + 1);
    Loops[High(Loops)] := Loop;
    Loop.Run;
  end
  else
    for Loop in Loops do Loop.Quit;
end;

{ four milliseconds more than was asked for, as the inner loops moved the time
  too }
procedure NestedRunInFastForwardBy;
var Start: TTimeTicks; Loop: TRunLoop;
begin
  SetUp;
  Loops := nil;
  Start := TTimeTicks.Now;
  PostIn(Milliseconds(1), PostAndRunLoop);
  Env.FastForwardBy(Milliseconds(1));
  EXPECT_EQ(4, Length(Loops));
  EXPECT_TRUE(TTimeTicks.Now = Start + Milliseconds(5));
  for Loop in Loops do Loop.Free;
  Loops := nil;
  TearDown;
end;

{ a loop moves the time by itself when it has nothing else to do }
procedure RunLoopDriveable;
var Loop: TRunLoop;
begin
  SetUp;
  Post(Note('a'));
  Post(Note('b'));
  PostIn(Seconds(3), Note('e'));
  PostIn(Seconds(1), Note('c'));
  PostIn(Minutes(20), Note('g'));
  PostIn(Days(20), Note('h'));
  RunUntilIdle;
  EXPECT_EQ('ab', Log);
  Loop := TRunLoop.Create;
  PostIn(Seconds(1), Loop.QuitClosure);
  PostIn(Seconds(1), Note('d'));
  Loop.Run;
  Loop.Free;
  { the same time, but posted after the one that quits }
  EXPECT_EQ('abc', Log);
  RunUntilIdle;
  EXPECT_EQ('abcd', Log);
  Loop := TRunLoop.Create;
  PostIn(Seconds(5), Loop.QuitWhenIdleClosure);
  PostIn(Seconds(5), Note('f'));
  Loop.Run;
  Loop.Free;
  { quitting when idle does this one too }
  EXPECT_EQ('abcdef', Log);
  Loop := TRunLoop.Create;
  PostIn(Days(50), Loop.QuitWhenIdleClosure);
  Loop.Run;
  Loop.Free;
  EXPECT_EQ('abcdefgh', Log);
  TearDown;
end;

{ with CancelPendingImmediateTask, NoFastForwardToCancelledTask and
  NextTaskIsDelayed }
procedure CancelPendingTask;
var Handle: TDelayedTaskHandle; Start: TTimeTicks;
begin
  SetUp;
  EXPECT_FALSE(Env.NextTaskIsDelayed);
  EXPECT_TRUE(Env.NextTaskDelay = TTimeDelta.Max);
  Start := TTimeTicks.Now;
  Handle := CurrentTaskRunner.PostCancelableDelayedTask(Note('a'), Seconds(1));
  EXPECT_TRUE(Env.IsIdle);
  EXPECT_TRUE(Env.NextTaskIsDelayed);
  EXPECT_TRUE(Env.NextTaskDelay = Seconds(1));
  Handle.CancelTask;
  EXPECT_FALSE(Env.NextTaskIsDelayed);
  EXPECT_TRUE(Env.NextTaskDelay = TTimeDelta.Max);
  EXPECT_EQ(0, Env.PendingTaskCount);
  Env.FastForwardUntilNoTasksRemain;
  EXPECT_TRUE(TTimeTicks.Now = Start);
  { one whose time has come already }
  Handle := CurrentTaskRunner.PostCancelableDelayedTask(Note('b'), Seconds(1));
  Env.AdvanceClock(Seconds(1));
  EXPECT_FALSE(Env.IsIdle);
  EXPECT_TRUE(Env.NextTaskDelay.is_zero);
  Handle.CancelTask;
  EXPECT_TRUE(Env.IsIdle);
  Post(Note('c'));
  EXPECT_FALSE(Env.NextTaskIsDelayed);
  EXPECT_TRUE(Env.NextTaskDelay.is_zero);
  RunUntilIdle;
  EXPECT_EQ('c', Log);
  TearDown;
end;

{ really sleeps }
procedure WithoutMockTime;
var Loop: TRunLoop; Start: TTimeTicks;
begin
  SetUp(False);
  Loop := TRunLoop.Create;
  Start := TTimeTicks.Now;
  PostIn(Milliseconds(20), ThenRun(Note('b'), Loop.QuitClosure));
  PostIn(Milliseconds(10), Note('a'));
  Loop.Run;
  EXPECT_EQ('ab', Log);
  EXPECT_TRUE(TTimeTicks.Now - Start >= Milliseconds(20));
  Loop.Free;
  TearDown;
end;

procedure RegisterTests;
begin
  TEST('RunLoopTest', 'QuitWhenIdle', QuitWhenIdle);
  TEST('RunLoopTest', 'QuitWhenIdleNestedLoop', QuitWhenIdleNestedLoop);
  TEST('RunLoopTest', 'QuitWhenIdleClosure', QuitWhenIdleClosure);
  TEST('RunLoopTest', 'QuitWhenIdleClosureAfterRunLoopScope', QuitWhenIdleClosureAfterRunLoopScope);
  TEST('RunLoopTest', 'IsRunningOnCurrentThread', IsRunningOnCurrentThread);
  TEST('RunLoopTest', 'IsNestedOnCurrentThread', IsNestedOnCurrentThread);
  TEST('RunLoopTest', 'CannotRunMoreThanOnce', CannotRunMoreThanOnce);
  TEST('RunLoopTest', 'CanRunUntilIdleMoreThanOnce', CanRunUntilIdleMoreThanOnce);
  TEST('RunLoopTest', 'QuitBeforeRun', QuitBeforeRun);
  TEST('RunLoopTest', 'NestingObservers', NestingObservers);
  TEST('RunLoopDeathTest', 'MustRegisterBeforeInstantiating', MustRegisterBeforeInstantiating);
  TEST('RunLoopDelegateTest', 'NestableTasksDontRunInDefaultNestedLoops', NestableTasksDontRunInDefaultNestedLoops);
  TEST('SequencedTaskRunnerTest', 'DelayedTaskHandle', DelayedTaskHandle);
  TEST('SequencedTaskRunnerTest', 'CurrentDefaultHandle', CurrentDefaultHandle);
  TEST('SequencedTaskRunnerTest', 'CancelableClosures', CancelableClosures);
  TEST('SequencedTaskRunnerTest', 'DeleteSoon', TestDeleteSoon);
  TEST('SequenceManagerTest', 'SingleQueuePosting', SingleQueuePosting);
  TEST('SequenceManagerTest', 'NonNestableTaskExecutesInExpectedOrder', NonNestableTaskExecutesInExpectedOrder);
  TEST('SequenceManagerTest', 'NonNestableTasksDoesntExecuteInNestedLoop', NonNestableTasksDoesntExecuteInNestedLoop);
  TEST('SequenceManagerTest', 'NonNestableTasksAtEndOfNestedLoop', NonNestableTasksAtEndOfNestedLoop);
  TEST('SequenceManagerTest', 'DelayedTaskPosting', DelayedTaskPosting);
  TEST('SequenceManagerTest', 'DelayedTaskPosting_MultipleTasks', DelayedTaskPosting_MultipleTasks);
  TEST('SequenceManagerTest', 'DelayedTaskDoesNotSkipAHeadOfShorterDelayedTask',
    DelayedTaskDoesNotSkipAHeadOfShorterDelayedTask);
  TEST('SequenceManagerTest', 'CancelDelayedTaskDuringQueueDestruction', CancelDelayedTaskDuringQueueDestruction);
  TEST('SequenceManagerTest', 'ReentrantPosting', ReentrantPosting);
  TEST('SequenceManagerTest', 'PostFromNestedRunloop', PostFromNestedRunloop);
  TEST('SequenceManagerTest', 'QuitWhileNested', QuitWhileNested);
  TEST('SequenceManagerTest', 'DelayedTaskRunsInNestedMessageLoop', DelayedTaskRunsInNestedMessageLoop);
  TEST('SequenceManagerTest', 'HeapOrder', HeapOrder);
  TEST('TaskEnvironmentTest', 'Basic', TaskEnvironmentBasic);
  TEST('TaskEnvironmentTest', 'DelayedTasksUnderMockTime', DelayedTasksUnderMockTime);
  TEST('TaskEnvironmentTest', 'AdvanceClockDoesNotRunTasks', AdvanceClockDoesNotRunTasks);
  TEST('TaskEnvironmentTest', 'FastForwardZero', FastForwardZero);
  TEST('TaskEnvironmentTest', 'NestedFastForwardBy', NestedFastForwardBy);
  TEST('TaskEnvironmentTest', 'NestedRunInFastForwardBy', NestedRunInFastForwardBy);
  TEST('TaskEnvironmentTest', 'RunLoopDriveable', RunLoopDriveable);
  TEST('TaskEnvironmentTest', 'CancelPendingTask', CancelPendingTask);
  TEST('TaskEnvironmentTest', 'WithoutMockTime', WithoutMockTime);
end;

end.
