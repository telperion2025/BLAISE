{ v8.promise - what happens to promises, and the list of what is to be done later. After Chromium 150's
  v8/src/builtins/promise-abstract-operations.tq, promise-resolve.tq, promise-reaction-job.tq, promise-jobs.tq and
  v8/src/execution/microtask-queue.cc. Copyright 2019 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: code of the engine that waits for a promise does not make functions for it. It has a number,
  which RegisterReaction gives. }
unit v8.promise;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { kinds of tasks }
  kCallbackTask = 0;
  kFulfillTask = 1;
  kRejectTask = 2;
  kResolveThenableTask = 3;

type
  { the order matters: the numbers are the lowest bits of the flags }
  TPromiseState = (kPending, kFulfilled, kRejected);

  { goes on with whatever waited. It should not throw }
  TReactionCode = procedure(Target, Value: TTagged; IsRejected: Boolean);

  { a promise was rejected and nobody waits for it, or somebody does later. Value is why, or the hole }
  TRejectionTracker = procedure(Promise, Value: TTagged);
  { something was thrown and nobody could catch it }
  TUncaughtHandler = procedure(Error: TTagged);

var
  { a MICROTASK, or 0 if none of them runs }
  CurrentTask: TTagged;
  { for the events unhandledrejection and rejectionhandled of the browser }
  RejectionTracker: TRejectionTracker;
  UncaughtHandler: TUncaughtHandler;

function NewPromise: TTagged;
{ whether it is still open }
function PromiseState(Promise: TTagged): TPromiseState; inline;
{ or why it was rejected }
function PromiseResult(Promise: TTagged): TTagged; inline;
function IsPromise(V: TTagged): Boolean; inline;

{ the promise must not be settled yet. This holds for the next one too }
procedure FulfillPromise(Promise, Value: TTagged);
procedure RejectPromise(Promise, Reason: TTagged);
{ follows Value if that has a method then }
procedure ResolvePromise(Promise, Value: TTagged);
{ PROMISE_CAPABILITY: a promise with the two functions that settle it. Constructor_ may be anything }
function NewPromiseCapability(Constructor_: TTagged): TTagged;
{ Capability may be an ordinary promise as well }
procedure ResolveCapability(Capability, Value: TTagged);
procedure RejectCapability(Capability, Reason: TTagged);
function CapabilityPromise(Capability: TTagged): TTagged;
procedure MakeResolvingFunctions(Promise: TTagged; out Resolve, Reject: TTagged);
{ Value itself if it is a promise of that constructor }
function PromiseResolve(Constructor_, Value: TTagged): TTagged;
{ what then does. Handlers are functions or undefined. Capability is a promise or a capability or undefined }
procedure PerformPromiseThen(Promise, OnFulfilled, OnRejected, Capability: TTagged);

{ which of them a function settles that MakeResolvingFunctions made and that fulfills it. 0 if it is another function }
function PromiseOfResolveFunction(F: TTagged): TTagged;

function RegisterReaction(Code: TReactionCode): LongInt;
{ Code of that number will be called with Target when Value, which need not be a promise, is settled. It may throw }
procedure Await(Value: TTagged; Reaction: LongInt; Target: TTagged);
{ nobody is told that its rejection has no handler }
procedure MarkAsHandled(Promise: TTagged);

{ --- what is to be done later --- }

{ what queueMicrotask does }
procedure EnqueueMicrotask(Callback: TTagged);
{ all of them, and those that they add }
procedure RunMicrotasks;
{ it stays until all of these are done }
procedure KeepDuringJob(V: TTagged);

implementation

uses
  v8.builtins, v8.contexts, v8.execution, v8.install, v8.isolate, v8.js_objects, v8.message_template, v8.messages,
  v8.heap, v8.object_, v8.roots, v8.string_;

const
  { bits of the flags of a promise. The lowest two are its state }
  kStateMask = 3;
  kHasHandler = 4;


var
  { a FIXED_ARRAY that is used as a ring }
  Queue: TTagged;
  QueueStart, QueueCount: LongInt;
  { a FIXED_ARRAY: the first is how many }
  Kept: TTagged;
  IsRunning: Boolean;
  { the code for each number that RegisterReaction gave }
  Reactions: array of TReactionCode;
  { their numbers }
  ResolveFunctionId, RejectFunctionId, ExecutorId: LongInt;

function PromiseOf(V: TTagged): PJSPromise; inline;
begin
  Result := At(V);
end;

function IsPromise(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.JS_PROMISE);
end;

function PromiseState(Promise: TTagged): TPromiseState;
begin
  Result := TPromiseState(SmiValue(PromiseOf(Promise).Flags) and kStateMask);
end;

function PromiseResult(Promise: TTagged): TTagged;
begin
  Result := PromiseOf(Promise).ReactionsOrResult;
end;

function NewPromise: TTagged;
begin
  Result := NewJSObjectFromMap(InitialMap(Native(TNativeSlot.sPromiseFunction)));
  { there is no reaction so far }
  PromiseOf(Result).ReactionsOrResult := UndefinedValue;
  PromiseOf(Result).Flags := 0;
end;

procedure MarkAsHandled(Promise: TTagged);
begin
  PromiseOf(Promise).Flags := Smi(SmiValue(PromiseOf(Promise).Flags) or kHasHandler);
end;

{ --- tasks --- }

procedure AddTask(Task: TTagged);
var
  Bigger: TTagged;
  I, Capacity: LongInt;
begin
  Capacity := 0;
  if Queue <> 0 then
    Capacity := FixedArray(Queue).Length;
  { the ring is full }
  if QueueCount = Capacity then
  begin
    Bigger := NewFixedArray(Capacity * 2 + 64);
    { in the new one the tasks begin at 0 again }
    for I := 0 to QueueCount - 1 do
      FixedArray(Bigger).Items[I] := FixedArray(Queue).Items[(QueueStart + I) mod Capacity];
    Queue := Bigger;
    QueueStart := 0;
    Capacity := FixedArray(Bigger).Length;
  end;
  FixedArray(Queue).Items[(QueueStart + QueueCount) mod Capacity] := Task;
  Inc(QueueCount);
end;

function NewTask(Kind: LongInt; Callable, Argument, PromiseOrCapability: TTagged): PMicrotask;
var
  V: TTagged;
begin
  V := NewStruct(TInstanceType.MICROTASK);
  Result := At(V);
  { the page where it was made. The task runs there later }
  Result.Kind := Smi(Kind);
  Result.Context := CurrentNativeContext;
  Result.Callable := Callable;
  Result.Argument := Argument;
  Result.PromiseOrCapability := PromiseOrCapability;
  Result.Then_ := UndefinedValue;
  AddTask(V);
end;

procedure EnqueueMicrotask(Callback: TTagged);
begin
  NewTask(kCallbackTask, Callback, UndefinedValue, UndefinedValue);
end;

{ the page of a function. Of a proxy that is gone the current one }
function RealmOf(V: TTagged): TTagged;
{ a proxy belongs to the page of its target }
begin
  while HasType(V, TInstanceType.JS_PROXY) and (PJSProxy(At(V)).Handler <> NullValue) do
    V := PJSProxy(At(V)).Target;
  if HasType(V, TInstanceType.JS_PROXY) then
    Result := CurrentNativeContext
  else
    Result := FunctionRealm(V);
end;

procedure EnqueueReaction(Reaction: PPromiseReaction; Value: TTagged; IsRejected: Boolean);
var
  Handler: TTagged;
  Task: PMicrotask;
begin
  { which handler depends on what happened }
  if IsRejected then
    Handler := Reaction.RejectHandler
  else
    Handler := Reaction.FulfillHandler;
  Task := NewTask(kFulfillTask + Ord(IsRejected), Handler, Value, Reaction.PromiseOrCapability);
  Task.Context := Reaction.Context;
  { a handler runs in its own page }
  if IsReceiver(Handler) then
    Task.Context := RealmOf(Handler);
end;

{ takes one handler and settles the promise that then returned with its answer }
procedure RunReaction(Task: PMicrotask; IsRejected: Boolean);
var
  Answer: TTagged;

  procedure CallHandler;
  begin
    Answer := Call(Task.Callable, UndefinedValue, Task.Argument);
  end;

begin
  { a small number: the engine itself waits, and not a script }
  if IsSmi(Task.Callable) then
  begin
    Reactions[SmiValue(Task.Callable)](Task.PromiseOrCapability, Task.Argument, IsRejected);
    Exit;
  end;
  { no handler, so the value goes on as it is, and so does a rejection }
  if Task.Callable = UndefinedValue then
    Answer := Task.Argument
  else if TryRun(CallHandler) then
    { a handler that returns has dealt with the rejection }
    IsRejected := False
  else
  begin
    { the script is to be stopped, so nothing may catch this }
    if IsTerminating then
      Rethrow;
    Answer := CaughtException;
    IsRejected := True;
  end;
  { nobody is interested in the answer }
  if Task.PromiseOrCapability = UndefinedValue then
    Exit;
  if IsRejected then
    RejectCapability(Task.PromiseOrCapability, Answer)
  else
    ResolveCapability(Task.PromiseOrCapability, Answer);
end;

{ whether nobody could notice that the functions are not made }
function IsUntouchedPromise(V, Then_: TTagged): Boolean;
var
  P: TOwnProperty;
begin
  { it is a promise of ours, and no script has changed then, constructor or species }
  Result := IsPromise(V) and (Then_ = Native(TNativeSlot.sPromiseThen)) and
    (DataProperty(V, Str[sConstructor]) = Native(TNativeSlot.sPromiseFunction)) and
    GetOwn(Native(TNativeSlot.sPromiseFunction), KeyOfName(Sym[ySpecies]), P) and
    (P.Value = Native(TNativeSlot.sPromiseSpecies));
end;

procedure RunResolveThenable(Task: PMicrotask);
var
  Resolve, Reject: TTagged;

  procedure CallThen;
  begin
    Call(Task.Then_, Task.Argument, Resolve, Reject);
  end;

begin
  { the short way gives the same result with fewer objects }
  if IsUntouchedPromise(Task.Argument, Task.Then_) then
  begin
    PerformPromiseThen(Task.Argument, UndefinedValue, UndefinedValue, Task.PromiseOrCapability);
    Exit;
  end;
  { the long way: call its method then with two new functions }
  MakeResolvingFunctions(Task.PromiseOrCapability, Resolve, Reject);
  if TryRun(CallThen) then
    Exit;
  if IsTerminating then
    Rethrow;
  { what then throws rejects the promise }
  Call(Reject, UndefinedValue, CaughtException);
end;

procedure RunMicrotasks;
var
  Task: PMicrotask;
  Tagged, Context: TTagged;

  procedure Run;
  begin
    { each task runs in its own page }
    CurrentNativeContext := Task.Context;
    CurrentContext := Task.Context;
    case SmiValue(Task.Kind) of
      kCallbackTask: Call(Task.Callable, UndefinedValue);
      kFulfillTask: RunReaction(Task, False);
      kRejectTask: RunReaction(Task, True);
      kResolveThenableTask: RunResolveThenable(Task);
    end;
  end;

begin
  { a script that is called by a task cannot start this again }
  if IsRunning then
    Exit;
  IsRunning := True;
  Context := CurrentNativeContext;
  { a task may add more of them, and these run too }
  while (QueueCount > 0) and not IsTerminating do
  begin
    Tagged := FixedArray(Queue).Items[QueueStart];
    { the queue must not keep it alive }
    FixedArray(Queue).Items[QueueStart] := UndefinedValue;
    QueueStart := (QueueStart + 1) mod FixedArray(Queue).Length;
    Dec(QueueCount);
    Task := At(Tagged);
    CurrentTask := Tagged;
    { one task that throws does not stop the others }
    if not TryRun(Run) and not IsTerminating and Assigned(UncaughtHandler) then
      UncaughtHandler(CaughtException);
    CurrentTask := 0;
    CurrentNativeContext := Context;
    CurrentContext := Context;
  end;
  { those that are left will never run }
  if IsTerminating then
    QueueCount := 0;
  { this job is over, so these objects may go }
  Kept := 0;
  IsRunning := False;
end;

procedure KeepDuringJob(V: TTagged);
var
  Count: LongInt;
begin
  if Kept = 0 then
  begin
    Kept := NewFixedArray(16);
    { the first place is for the count, which includes itself }
    FixedArray(Kept).Items[0] := Smi(1);
  end;
  Count := SmiValue(FixedArray(Kept).Items[0]);
  { often the same object is read several times in a row }
  if FixedArray(Kept).Items[Count - 1] = V then
    Exit;
  if Count = FixedArray(Kept).Length then
    Kept := CopyFixedArray(Kept, Count, Count * 2);
  FixedArray(Kept).Items[Count] := V;
  FixedArray(Kept).Items[0] := Smi(Count + 1);
end;

{ --- settling --- }

procedure Settle(Promise, Value: TTagged; State: TPromiseState);
var
  P: PJSPromise;
  Reaction, Reversed, Next: TTagged;
begin
  P := PromiseOf(Promise);
  { the last one is the first of the list }
  Reversed := UndefinedValue;
  Reaction := P.ReactionsOrResult;
  while Reaction <> UndefinedValue do
  begin
    Next := PPromiseReaction(At(Reaction)).Next;
    PPromiseReaction(At(Reaction)).Next := Reversed;
    Reversed := Reaction;
    Reaction := Next;
  end;
  { the same place now holds the result }
  P.ReactionsOrResult := Value;
  P.Flags := Smi(SmiValue(P.Flags) or Ord(State));
  while Reversed <> UndefinedValue do
  begin
    EnqueueReaction(At(Reversed), Value, State = TPromiseState.kRejected);
    Reversed := PPromiseReaction(At(Reversed)).Next;
  end;
end;

procedure FulfillPromise(Promise, Value: TTagged);
begin
  Settle(Promise, Value, TPromiseState.kFulfilled);
end;

procedure RejectPromise(Promise, Reason: TTagged);
begin
  { tell the browser, unless somebody waits for it already }
  if (SmiValue(PromiseOf(Promise).Flags) and kHasHandler = 0) and Assigned(RejectionTracker) then
    RejectionTracker(Promise, Reason);
  Settle(Promise, Reason, TPromiseState.kRejected);
end;

procedure ResolvePromise(Promise, Value: TTagged);
var
  Then_: TTagged;
  Task: PMicrotask;

  procedure GetThen;
  begin
    Then_ := GetProperty(Value, Str[sThen]);
  end;

begin
  { a promise that waits for itself would never be settled }
  if Value = Promise then
  begin
    RejectPromise(Promise, NewError(TErrorKind.kTypeError, TMessageTemplate.kPromiseCyclic, Value));
    Exit;
  end;
  { anything but an object is simply the result }
  if not IsReceiver(Value) then
  begin
    FulfillPromise(Promise, Value);
    Exit;
  end;
  Then_ := UndefinedValue;
  { reading the property may run a getter that throws }
  if not TryRun(GetThen) then
  begin
    if IsTerminating then
      Rethrow;
    RejectPromise(Promise, CaughtException);
    Exit;
  end;
  if not IsCallable(Then_) then
  begin
    FulfillPromise(Promise, Value);
    Exit;
  end;
  { then is called later and not right now, as the specification says }
  Task := NewTask(kResolveThenableTask, UndefinedValue, Value, Promise);
  Task.Then_ := Then_;
  Task.Context := RealmOf(Then_);
end;

{ --- the functions that settle a promise --- }

const
  { what they know. The cell is true once one of them was called }
  kSlotPromise = 0;
  kSlotCell = 1;

function WasCalled(F: TTagged): Boolean;
var
  Cell: TTagged;
begin
  { the two functions share one cell, so that only the first call counts }
  Cell := ClosureSlot(F, kSlotCell)^;
  Result := FixedArray(Cell).Items[0] = TrueValue;
  FixedArray(Cell).Items[0] := TrueValue;
end;

function ResolveFunction(const A: TArguments): TTagged;
begin
  { A[0] is undefined if nothing was given }
  if not WasCalled(A.Callee) then
    ResolvePromise(ClosureSlot(A.Callee, kSlotPromise)^, A[0]);
  Result := UndefinedValue;
end;

function RejectFunction(const A: TArguments): TTagged;
begin
  if not WasCalled(A.Callee) then
    RejectPromise(ClosureSlot(A.Callee, kSlotPromise)^, A[0]);
  Result := UndefinedValue;
end;

procedure MakeResolvingFunctions(Promise: TTagged; out Resolve, Reject: TTagged);
var
  Cell: TTagged;
begin
  { the numbers are the same for all, so register them once }
  if ResolveFunctionId = 0 then
  begin
    ResolveFunctionId := RegisterBuiltin(ResolveFunction);
    RejectFunctionId := RegisterBuiltin(RejectFunction);
  end;
  Cell := NewArrayOf([FalseValue]);
  { one parameter, and two slots for what it knows }
  Resolve := NewBuiltinClosure(ResolveFunctionId, EmptyString, 1, 2);
  ClosureSlot(Resolve, kSlotPromise)^ := Promise;
  ClosureSlot(Resolve, kSlotCell)^ := Cell;
  Reject := NewBuiltinClosure(RejectFunctionId, EmptyString, 1, 2);
  ClosureSlot(Reject, kSlotPromise)^ := Promise;
  ClosureSlot(Reject, kSlotCell)^ := Cell;
end;

function PromiseOfResolveFunction(F: TTagged): TTagged;
begin
  Result := 0;
  if (ResolveFunctionId <> 0) and IsJSFunction(F) and
    { the code of a builtin is its number }
    (Shared(JSFunction(F).Shared).FunctionData = Smi(ResolveFunctionId)) then
    Result := ClosureSlot(F, kSlotPromise)^;
end;

{ given to constructors that are not ours }
function Executor(const A: TArguments): TTagged;
var
  C: PPromiseCapability;
begin
  C := At(ClosureSlot(A.Callee, 0)^);
  { the constructor called us twice }
  if (C.Resolve <> UndefinedValue) or (C.Reject <> UndefinedValue) then
    ThrowTypeError(TMessageTemplate.kPromiseExecutorAlreadyInvoked);
  C.Resolve := A[0];
  C.Reject := A[1];
  Result := UndefinedValue;
end;

function NewPromiseCapability(Constructor_: TTagged): TTagged;
var
  C: PPromiseCapability;
  F: TTagged;
begin
  if not IsConstructor(Constructor_) then
    ThrowTypeError(TMessageTemplate.kNotConstructor, Constructor_);
  Result := NewStruct(TInstanceType.PROMISE_CAPABILITY);
  C := At(Result);
  C.Promise := UndefinedValue;
  C.Resolve := UndefinedValue;
  C.Reject := UndefinedValue;
  { for our own promises no call is needed }
  if Constructor_ = Native(TNativeSlot.sPromiseFunction) then
  begin
    C.Promise := NewPromise;
    MakeResolvingFunctions(C.Promise, C.Resolve, C.Reject);
    Exit;
  end;
  if ExecutorId = 0 then
    ExecutorId := RegisterBuiltin(Executor);
  { any other constructor gets a function that remembers what it is given }
  F := NewBuiltinClosure(ExecutorId, EmptyString, 2, 1);
  ClosureSlot(F, 0)^ := Result;
  F := Construct(Constructor_, [F]);
  { it has not called the function, or not with functions }
  if not IsCallable(C.Resolve) or not IsCallable(C.Reject) then
    ThrowTypeError(TMessageTemplate.kPromiseNonCallable);
  C.Promise := F;
end;

procedure ResolveCapability(Capability, Value: TTagged);
begin
  { a plain promise is settled directly, without the two functions }
  if IsPromise(Capability) then
    ResolvePromise(Capability, Value)
  else
    Call(PPromiseCapability(At(Capability)).Resolve, UndefinedValue, Value);
end;

procedure RejectCapability(Capability, Reason: TTagged);
begin
  if IsPromise(Capability) then
    RejectPromise(Capability, Reason)
  else
    Call(PPromiseCapability(At(Capability)).Reject, UndefinedValue, Reason);
end;

function CapabilityPromise(Capability: TTagged): TTagged;
begin
  if IsPromise(Capability) then
    Result := Capability
  else
    Result := PPromiseCapability(At(Capability)).Promise;
end;

function PromiseResolve(Constructor_, Value: TTagged): TTagged;
begin
  { it is one already, so do not wrap it again }
  if IsPromise(Value) and (GetProperty(Value, Str[sConstructor]) = Constructor_) then
    Exit(Value);
  if Constructor_ = Native(TNativeSlot.sPromiseFunction) then
    Result := NewPromise
  else
    Result := NewPromiseCapability(Constructor_);
  ResolveCapability(Result, Value);
  Result := CapabilityPromise(Result);
end;

{ --- waiting --- }

procedure PerformPromiseThen(Promise, OnFulfilled, OnRejected, Capability: TTagged);
var
  Reaction: TTagged;
  R: PPromiseReaction;
begin
  Reaction := NewStruct(TInstanceType.PROMISE_REACTION);
  R := At(Reaction);
  R.FulfillHandler := OnFulfilled;
  R.RejectHandler := OnRejected;
  R.PromiseOrCapability := Capability;
  R.Context := CurrentNativeContext;
  R.Next := UndefinedValue;
  { still open: put it into the list }
  if PromiseState(Promise) = TPromiseState.kPending then
  begin
    R.Next := PromiseOf(Promise).ReactionsOrResult;
    PromiseOf(Promise).ReactionsOrResult := Reaction;
  end
  else
  begin
    { it was reported as unhandled, but now somebody waits. The hole tells that }
    if (PromiseState(Promise) = TPromiseState.kRejected) and Assigned(RejectionTracker) and
      (SmiValue(PromiseOf(Promise).Flags) and kHasHandler = 0) then
      RejectionTracker(Promise, TheHoleValue);
    { it is settled already, so the handler can run soon }
    EnqueueReaction(R, PromiseResult(Promise), PromiseState(Promise) = TPromiseState.kRejected);
  end;
  MarkAsHandled(Promise);
end;

function RegisterReaction(Code: TReactionCode): LongInt;
begin
  Result := Length(Reactions);
  SetLength(Reactions, Result + 1);
  Reactions[Result] := Code;
end;

procedure Await(Value: TTagged; Reaction: LongInt; Target: TTagged);
begin
  PerformPromiseThen(PromiseResolve(Native(TNativeSlot.sPromiseFunction), Value), Smi(Reaction), Smi(Reaction), Target);
end;

{ the garbage collector has to find these }
initialization
  RegisterRoots(@Queue, 1);
  RegisterRoots(@CurrentTask, 1);
  RegisterRoots(@Kept, 1);
end.
