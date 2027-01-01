{ v8.builtins_async - what asynchronous functions and generators do when they wait, and Array.fromAsync. After Chromium
  150's v8/src/builtins/builtins-async-gen.cc, builtins-async-function-gen.cc, builtins-async-generator-gen.cc,
  builtins-async-iterator-gen.cc, array-from-async.tq and iterator.tq. Copyright 2016 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: V8 makes two functions for each promise that is waited for. See v8.promise. }
unit v8.builtins_async;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.builtins, v8.objects;

{ after Array and Promise }
procedure InstallAsync;
{ Array.fromAsync }
function ArrayFromAsync(const A: TArguments): TTagged;

implementation

uses
  v8.builtins_array, v8.builtins_promise, v8.call_site_info, v8.contexts, v8.dictionary, v8.execution, v8.frames,
    v8.install, v8.interpreter,
  v8.isolate, v8.iterator, v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.promise,
  v8.roots, v8.runtime, v8.runtime_functions, v8.string_;

const
  { what the bytecode asks for when it goes on }
  kResumeNext = 0;
  kResumeReturn = 1;
  kResumeThrow = 2;
  kResumeRethrow = 3;

type
  { ASYNC_GENERATOR_REQUEST: somebody called next, return or throw }
  PRequest = ^TRequest;
  TRequest = record
    Map: TTagged;
    Next, Mode, Value, Promise: TTagged;
  end;

  { what stands between an iterator and somebody who wants to await its results }
  PAsyncFromSyncIterator = ^TAsyncFromSyncIterator;
  TAsyncFromSyncIterator = record
    Map, Properties, Elements: TTagged;
    Iterator, Next: TTagged;
  end;

var
  { numbers of TReactionCode }
  FunctionReaction, GeneratorReaction, YieldReaction, ReturnReaction, ReturnClosedReaction, UnwrapReaction,
    DisposeReaction, FromAsyncReaction: LongInt;

{ async functions and generators have the same fields }
function Generator(V: TTagged): PJSGeneratorObject; inline;
begin
  Result := At(V);
end;

{ --- asynchronous functions --- }

{ the object by which the function goes on later, and the promise that it returns }
function AsyncFunctionEnter(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sAsyncFunctionObjectMap));
  InitializeGenerator(Result, Args[0], Args[1], InnermostScriptFrame);
  Generator(Result).PromiseOrQueue := NewPromise;
end;

{ the function goes on when the value is there. Its caller gets the promise now }
function AsyncFunctionAwait(Args: PTagged; Count: LongInt): TTagged;
begin
  Await(Args[1], FunctionReaction, Args[0]);
  Result := Generator(Args[0]).PromiseOrQueue;
end;

{ this is what happens then }
procedure ContinueFunction(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    ResumeGenerator(Target, Value, kResumeThrow)
  else
    ResumeGenerator(Target, Value, kResumeNext);
end;

{ the function has thrown something }
function AsyncFunctionReject(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Generator(Args[0]).PromiseOrQueue;
  RejectPromise(Result, Args[1]);
end;

{ the function has returned }
function AsyncFunctionResolve(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Generator(Args[0]).PromiseOrQueue;
  ResolvePromise(Result, Args[1]);
end;

{ --- asynchronous generators --- }

{ the first request is answered }
function TakeRequest(G: TTagged): TTagged;
var
  R: PRequest;
begin
  R := At(Generator(G).PromiseOrQueue);
  Generator(G).PromiseOrQueue := R.Next;
  Result := R.Promise;
end;

{ the first request gets a value }
procedure ResolveRequest(G, Value: TTagged; IsDone: Boolean);
begin
  ResolvePromise(TakeRequest(G), NewIteratorResult(Value, IsDone));
end;

{ the first request gets an error }
procedure RejectRequest(G, Reason: TTagged);
begin
  RejectPromise(TakeRequest(G), Reason);
end;

procedure ResumeNext(G: TTagged); forward;

{ while it waits, further requests must not start it again }
procedure SetAwaiting(G: TTagged; Value: Boolean);
begin
  Generator(G).IsAwaiting := Smi(Ord(Value));
end;

{ after it ran it may be ready for the next request }
procedure ResumeAfterAwait(G, Value: TTagged; Mode: LongInt);
begin
  SetAwaiting(G, False);
  ResumeGenerator(G, Value, Mode);
  ResumeNext(G);
end;

{ at an await }
procedure ContinueGenerator(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    ResumeAfterAwait(Target, Value, kResumeRethrow)
  else
    ResumeAfterAwait(Target, Value, kResumeNext);
end;

{ at a yield, where the value itself was waited for first }
procedure ContinueYield(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
  begin
    ResumeAfterAwait(Target, Value, kResumeRethrow);
    Exit;
  end;
  SetAwaiting(Target, False);
  ResolveRequest(Target, Value, False);
  ResumeNext(Target);
end;

{ at return(value), which waits for the value too }
procedure ContinueReturn(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    ResumeAfterAwait(Target, Value, kResumeRethrow)
  else
    ResumeAfterAwait(Target, Value, kResumeReturn);
end;

{ the same with a generator that is over }
procedure ContinueReturnClosed(Target, Value: TTagged; IsRejected: Boolean);
begin
  SetAwaiting(Target, False);
  if IsRejected then
    RejectRequest(Target, Value)
  else
    ResolveRequest(Target, Value, True);
  ResumeNext(Target);
end;

{ return(value) was asked for }
procedure ReturnFromGenerator(G, Value: TTagged);
var
  IsClosed: Boolean;

  { a generator that is finished only waits for the value, a paused one goes on afterwards }
  procedure Run;
  begin
    if IsClosed then
      Await(Value, ReturnClosedReaction, G)
    else
      Await(Value, ReturnReaction, G);
  end;

begin
  IsClosed := Generator(G).Continuation = Smi(kGeneratorClosed);
  { the generator may not run while the value is on its way }
  SetAwaiting(G, True);
  { even the waiting can fail, if a getter throws }
  if TryRun(Run) then
    Exit;
  if IsTerminating then
    Rethrow;
  if IsClosed then
    ContinueReturnClosed(G, CaughtException, True)
  else
    ResumeAfterAwait(G, CaughtException, kResumeThrow);
end;

{ goes on until it waits or nobody wants anything }
procedure ResumeNext(G: TTagged);
var
  R: PRequest;
  Mode: LongInt;
begin
  { many requests can be answered one within the other }
  CheckStack;
  repeat
    if (Generator(G).IsAwaiting <> 0) or (Generator(G).PromiseOrQueue = UndefinedValue) then
      Exit;
    R := At(Generator(G).PromiseOrQueue);
    Mode := SmiValue(R.Mode);
    { one that has not begun yet need not run for return and throw }
    if (Mode <> kResumeNext) and (Generator(G).Continuation = 0) then
      Generator(G).Continuation := Smi(kGeneratorClosed);
    if Mode = kResumeReturn then
    begin
      ReturnFromGenerator(G, R.Value);
      Exit;
    end;
    if Generator(G).Continuation <> Smi(kGeneratorClosed) then
      ResumeGenerator(G, R.Value, Mode)
    { it is over, so an error only comes back }
    else if Mode = kResumeThrow then
      RejectRequest(G, R.Value)
    else
      ResolveRequest(G, UndefinedValue, True);
  until False;
end;

{ next, return and throw differ only in what they ask for }
function AddRequest(const A: TArguments; Method: PAnsiChar; Mode: LongInt): TTagged;
var
  Request, Last: TTagged;
  R: PRequest;
begin
  Result := NewPromise;
  if not HasType(A.Receiver, TInstanceType.JS_ASYNC_GENERATOR_OBJECT) then
  { unlike in other methods this gives a promise that fails }
  begin
    RejectPromise(Result, NewError(TErrorKind.kTypeError, TMessageTemplate.kIncompatibleMethodReceiver,
      AsciiString(Method), A.Receiver));
    Exit;
  end;
  Request := NewStruct(TInstanceType.ASYNC_GENERATOR_REQUEST);
  R := At(Request);
  R.Next := UndefinedValue;
  R.Mode := Smi(Mode);
  R.Value := A[0];
  R.Promise := Result;
  { behind the last one }
  Last := Generator(A.Receiver).PromiseOrQueue;
  if Last = UndefinedValue then
    Generator(A.Receiver).PromiseOrQueue := Request
  else
  begin
    while PRequest(At(Last)).Next <> UndefinedValue do
      Last := PRequest(At(Last)).Next;
    PRequest(At(Last)).Next := Request;
  end;
  { if it runs now it will find the request itself }
  if Generator(A.Receiver).Continuation <> Smi(kGeneratorExecuting) then
    ResumeNext(A.Receiver);
end;

{ next(value) }
function AsyncGeneratorNext(const A: TArguments): TTagged;
begin
  Result := AddRequest(A, '[AsyncGenerator].prototype.next', kResumeNext);
end;

{ return(value) }
function AsyncGeneratorReturn(const A: TArguments): TTagged;
begin
  Result := AddRequest(A, '[AsyncGenerator].prototype.return', kResumeReturn);
end;

{ throw(error) }
function AsyncGeneratorThrow(const A: TArguments): TTagged;
begin
  Result := AddRequest(A, '[AsyncGenerator].prototype.throw', kResumeThrow);
end;

{ these are called by the bytecode }
function AsyncGeneratorAwait(Args: PTagged; Count: LongInt): TTagged;
begin
  Await(Args[1], GeneratorReaction, Args[0]);
  SetAwaiting(Args[0], True);
  Result := UndefinedValue;
end;

{ yield in an async generator waits for the value before it gives it away }
function AsyncGeneratorYieldWithAwait(Args: PTagged; Count: LongInt): TTagged;
begin
  Await(Args[1], YieldReaction, Args[0]);
  SetAwaiting(Args[0], True);
  Result := UndefinedValue;
end;

{ the value is ready: the request is answered }
function AsyncGeneratorResolve(Args: PTagged; Count: LongInt): TTagged;
begin
  ResolveRequest(Args[0], Args[1], Args[2] = TrueValue);
  Result := UndefinedValue;
end;

{ an error that nobody in the generator has caught }
function AsyncGeneratorReject(Args: PTagged; Count: LongInt): TTagged;
begin
  RejectRequest(Args[0], Args[1]);
  Result := UndefinedValue;
end;

{ --- iterators that are not asynchronous where one that is was wanted --- }

{ its next gives promises }
function NewAsyncFromSyncIterator(const R: TIteratorRecord): TTagged;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sAsyncFromSyncIteratorMap));
  PAsyncFromSyncIterator(At(Result)).Iterator := R.Iterator;
  PAsyncFromSyncIterator(At(Result)).Next := R.Next;
end;

{ for await over an array, for example }
function CreateAsyncFromSyncIterator(Args: PTagged; Count: LongInt): TTagged;
begin
  if not IsReceiver(Args[0]) then
    ThrowTypeError(TMessageTemplate.kSymbolIteratorInvalid);
  Result := NewAsyncFromSyncIterator(GetIteratorDirect(Args[0]));
end;

{ Target is a list: the promise, whether it is the last value, and the iterator to close if this fails, or undefined }
procedure Unwrap(Target, Value: TTagged; IsRejected: Boolean);
var
  List: PFixedArray;

  { the value was refused, and the iterator has to know that nothing more is wanted }
  procedure Close;
  begin
    CaughtException := Value;
    IteratorCloseAndRethrow(List.Items[2]);
  end;

begin
  List := FixedArray(Target);
  { a good value goes into the promise as a result object }
  if not IsRejected then
    ResolvePromise(List.Items[0], NewIteratorResult(Value, List.Items[1] = TrueValue))
  else
  { the iterator would not learn of it otherwise }
  begin
    if List.Items[2] <> UndefinedValue then
      TryRun(Close);
    RejectPromise(List.Items[0], Value);
  end;
end;

type
  TSyncMethod = (kNext, kReturn, kThrow);

{ next, return or throw of the iterator behind it }
function CallSyncMethod(const A: TArguments; Method: TSyncMethod): TTagged;
var
  I: PAsyncFromSyncIterator;
  Promise, F: TTagged;
  { whether an error closes the iterator }
  Closes: Boolean;

  procedure Run;
  var
    Answer, Value, IsDone, ToClose: TTagged;
  begin
    { which method of the iterator is wanted }
    case Method of
      TSyncMethod.kNext: F := I.Next;
      TSyncMethod.kReturn: F := GetMethod(I.Iterator, KeyOfName(Str[sReturn]));
      TSyncMethod.kThrow: F := GetMethod(I.Iterator, KeyOfName(Str[sThrow]));
    end;
    if F = UndefinedValue then
      case Method of
        { an iterator may lack these two }
        TSyncMethod.kReturn:
          begin
            ResolvePromise(Promise, NewIteratorResult(A[0], True));
            Exit;
          end;
        TSyncMethod.kThrow:
          begin
            IteratorClose(I.Iterator);
            ThrowTypeError(TMessageTemplate.kThrowMethodMissing);
          end;
      end;
    { the method is called with the argument only if there was one }
    if A.Count > 0 then
      Answer := Call(F, I.Iterator, A[0])
    else
      Answer := Call(F, I.Iterator);
    if not IsReceiver(Answer) then
      ThrowTypeError(TMessageTemplate.kIteratorResultNotAnObject, Answer);
    { the answer is taken apart: whether it was the last, and the value }
    IsDone := ToBoolean_(ToBoolean(GetProperty(Answer, Str[sDone])));
    Value := GetProperty(Answer, Str[sValue]);
    { only then is there something left to close }
    Closes := (IsDone = FalseValue) and (Method <> TSyncMethod.kReturn);
    Value := PromiseResolve(Native(TNativeSlot.sPromiseFunction), Value);
    ToClose := UndefinedValue;
    if Closes then
      ToClose := I.Iterator;
    { from here on it is done above }
    Closes := False;
    { the value can be a promise itself, and this waits for it }
    PerformPromiseThen(Value, Smi(UnwrapReaction), Smi(UnwrapReaction), NewArrayOf([Promise, IsDone, ToClose]));
  end;

  { closes the iterator and keeps the error }
  procedure Close;
  begin
    IteratorCloseAndRethrow(I.Iterator);
  end;

begin
  { an async iterator around a usual one }
  I := At(A.Receiver);
  Promise := NewPromise;
  Closes := False;
  F := UndefinedValue;
  { nothing is thrown at the caller: all errors go into the promise }
  if not TryRun(Run) then
  begin
    if IsTerminating then
      Rethrow;
    if Closes then
      TryRun(Close);
    RejectPromise(Promise, CaughtException);
  end;
  Result := Promise;
{ whatever went wrong is in the promise }
end;

{ next of the wrapped iterator }
function AsyncFromSyncNext(const A: TArguments): TTagged;
begin
  Result := CallSyncMethod(A, TSyncMethod.kNext);
end;

{ return of the wrapped iterator }
function AsyncFromSyncReturn(const A: TArguments): TTagged;
begin
  Result := CallSyncMethod(A, TSyncMethod.kReturn);
end;

{ throw of the wrapped iterator }
function AsyncFromSyncThrow(const A: TArguments): TTagged;
begin
  Result := CallSyncMethod(A, TSyncMethod.kThrow);
end;

{ --- [Symbol.asyncDispose] of iterators --- }

{ calls return and waits for it, but its answer does not matter }
procedure ContinueDispose(Target, Value: TTagged; IsRejected: Boolean);
begin
  { a script that is being stopped cannot catch that }
  if IsRejected then
    RejectPromise(Target, Value)
  else
    ResolvePromise(Target, UndefinedValue);
end;

{ [Symbol.asyncDispose]() of all async iterators }
function AsyncIteratorDispose(const A: TArguments): TTagged;
var
  Promise: TTagged;

  procedure Run;
  var
    Method: TTagged;
  begin
    { without a return there is nothing to wait for }
    Method := GetMethod(A.Receiver, KeyOfName(Str[sReturn]));
    if Method = UndefinedValue then
      ResolvePromise(Promise, UndefinedValue)
    else
      Await(Call(Method, A.Receiver, UndefinedValue), DisposeReaction, Promise);
  end;

begin
  Promise := NewPromise;
  if not TryRun(Run) then
  begin
    { the error goes into the promise too }
    if IsTerminating then
      Rethrow;
    RejectPromise(Promise, CaughtException);
  end;
  Result := Promise;
end;

{ --- Array.fromAsync --- }

{ the work has to stop at each await, so all that is needed is kept in an object }
type
  { what it waits for }
  TFromAsyncStep = (kNextResult, kElement, kMapped, kClosed);

  { a FIXED_ARRAY }
  PFromAsync = ^TFromAsync;
  TFromAsync = record
    Map: TTagged;
    Count: LongInt;
    Step, Promise, Target: TTagged;
    { undefined if it goes by index }
    Iterator, Next: TTagged;
    Source, Length: TTagged;
    Index: TTagged;
    Mapper, ThisArgument: TTagged;
    Error: TTagged;
  end;

const
  { all fields but the map and the count }
  kFromAsyncSize = 11;

{ comes back to ContinueFromAsync with the value }
procedure WaitFor(S: TTagged; Value: TTagged; Step: TFromAsyncStep);
begin
  PFromAsync(At(S)).Step := Smi(Ord(Step));
  Await(Value, FromAsyncReaction, S);
end;

{ calls Run. If that throws the promise fails. Closes says whether it closes the iterator before; Run may change it }
procedure RunFromAsync(S: TTagged; Run: TNestedProcedure; var Closes: Boolean);
var
  F: PFromAsync;

  { the error waits until the iterator is closed }
  procedure Close;
  var
    Method: TTagged;
  begin
    Method := GetMethod(F.Iterator, KeyOfName(Str[sReturn]));
    if Method = UndefinedValue then
      Rethrow;
    WaitFor(S, Call(Method, F.Iterator), TFromAsyncStep.kClosed);
  end;

begin
  { one step, up to the next promise that has to be waited for }
  if TryRun(Run) then
    Exit;
  if IsTerminating then
    Rethrow;
  F := At(S);
  F.Error := CaughtException;
  { only if the iterator is not the one that failed }
  if Closes and (F.Iterator <> UndefinedValue) then
    if TryRun(Close) then
      Exit;
  RejectPromise(F.Promise, F.Error);
end;

{ asks for the next value, or ends }
procedure GoOn(S: TTagged);
var
  F: PFromAsync;
begin
  F := At(S);
  if F.Iterator <> UndefinedValue then
    WaitFor(S, Call(F.Next, F.Iterator), TFromAsyncStep.kNextResult)
  else if NumberValue(F.Index) < NumberValue(F.Length) then
    WaitFor(S, GetProperty(F.Source, KeyOfNumber(NumberValue(F.Index)), F.Source), TFromAsyncStep.kElement)
  else
  { this was the last one }
  begin
    PutProperty(F.Target, KeyOfName(Str[sLength]), F.Length);
    ResolvePromise(F.Promise, F.Target);
  end;
end;

{ a value is there, and Step says which }
procedure ContinueFromAsync(S, Value: TTagged; IsRejected: Boolean);
var
  F: PFromAsync;
  Closes: Boolean;

  { the element is ready }
  procedure Store(V: TTagged);
  begin
    CreateDataProperty(F.Target, KeyOfNumber(NumberValue(F.Index)), V, TShouldThrow.kThrowOnError);
    F.Index := NewNumber(NumberValue(F.Index) + 1);
    Closes := False;
    GoOn(S);
  end;

  { the element is there, but the function may have to change it }
  procedure Take(V: TTagged);
  begin
    { from here on an error is not the fault of the iterator }
    Closes := True;
    { the value as it is, or what the function makes of it }
    if F.Mapper = UndefinedValue then
      Store(V)
    else
      WaitFor(S, Call(F.Mapper, F.ThisArgument, V, F.Index), TFromAsyncStep.kMapped);
  end;

  procedure Run;
  begin
    { one step further, depending on what was waited for }
    if IsRejected then
      Throw(Value);
    { what the answer that has come belongs to }
    case TFromAsyncStep(SmiValue(F.Step)) of
      TFromAsyncStep.kNextResult:
        begin
          if not IsReceiver(Value) then
            ThrowTypeError(TMessageTemplate.kIteratorResultNotAnObject, Value);
          { the iterator has no more: the length is set and the promise gets the array }
          if ToBoolean(GetProperty(Value, Str[sDone])) then
          begin
            PutProperty(F.Target, KeyOfName(Str[sLength]), F.Index);
            ResolvePromise(F.Promise, F.Target);
          end
          else
            Take(GetProperty(Value, Str[sValue]));
        end;
      { an element of something without an iterator }
      TFromAsyncStep.kElement:
        Take(Value);
      { the answer of the function }
      TFromAsyncStep.kMapped:
        Store(Value);
    end;
  end;

begin
  F := At(S);
  { the iterator is closed now, so the error can be told }
  if F.Step = Smi(Ord(TFromAsyncStep.kClosed)) then
  begin
    RejectPromise(F.Promise, F.Error);
    Exit;
  end;
  { an error of the iterator itself does not close it }
  Closes := F.Step = Smi(Ord(TFromAsyncStep.kMapped));
  RunFromAsync(S, Run, Closes);
end;

{ the method by which it can be gone through, or undefined }
function MethodOfItems(V, Symbol: TTagged; Template: TMessageTemplate): TTagged;
begin
  Result := GetV(V, KeyOfName(Symbol));
  if IsNullOrUndefined(Result) then
    Exit(UndefinedValue);
  if not IsCallable(Result) then
    ThrowTypeError(Template, AsciiString('Array.fromAsync'));
end;

{ Array.fromAsync(items, function, this) }
function ArrayFromAsync(const A: TArguments): TTagged;
var
  S: TTagged;
  F: PFromAsync;
  Closes: Boolean;

  { all errors go into the promise, also those at the start }
  procedure Run;
  var
    Method: TTagged;
    R: TIteratorRecord;
    IsAsync: Boolean;
  begin
    if (A[1] <> UndefinedValue) and not IsCallable(A[1]) then
      ThrowTypeError(TMessageTemplate.kCalledNonCallable, A[1]);
    { one that is made to be waited for is preferred }
    Method := MethodOfItems(A[0], Sym[yAsyncIterator],
      TMessageTemplate.kFirstArgumentAsyncIteratorSymbolNonCallable);
    IsAsync := Method <> UndefinedValue;
    if not IsAsync then
      Method := MethodOfItems(A[0], Sym[yIterator],
        TMessageTemplate.kFirstArgumentIteratorSymbolNonCallable);
    if Method <> UndefinedValue then
    begin
      { the target can be of a class of the script }
      if IsConstructor(A.Receiver) then
        F.Target := Construct(A.Receiver, [])
      else
        F.Target := NewArray([]);
      R := GetIteratorRecord(A[0], Method);
      { a usual iterator is wrapped, so that the rest is the same for both }
      if not IsAsync then
        R := GetIteratorDirect(NewAsyncFromSyncIterator(R));
      F.Iterator := R.Iterator;
      F.Next := R.Next;
    end
    { it only has a length and elements }
    else
    begin
      { there is no iterator }
      F.Source := ToObject(A[0]);
      F.Length := NewNumber(LengthOfArrayLike(F.Source));
      if IsConstructor(A.Receiver) then
        F.Target := Construct(A.Receiver, [F.Length])
      else
        F.Target := NewArrayOfLength(NumberValue(F.Length));
    end;
    GoOn(S);
  end;

begin
  { what has to be remembered between the steps is in a list }
  S := NewFixedArray(kFromAsyncSize);
  F := At(S);
  F.Promise := NewPromise;
  F.Index := 0;
  F.Mapper := A[1];
  F.ThisArgument := A[2];
  Closes := False;
  RunFromAsync(S, Run, Closes);
  Result := F.Promise;
end;

{ --- for messages: what waits for the function that runs --- }

{ what is settled when an asynchronous function, or the request that a generator works on, is done }
function PromiseOfGenerator(G: TTagged): TTagged;
begin
  Result := Generator(G).PromiseOrQueue;
  if (TypeOf(G) = TInstanceType.JS_ASYNC_GENERATOR_OBJECT) and (Result <> UndefinedValue) then
    Result := PRequest(At(Result)).Promise;
end;

{ these are the reactions of functions, not of other promises }
function IsWaitingGenerator(Handler: TTagged): Boolean;
begin
  Result := IsSmi(Handler) and ((SmiValue(Handler) = FunctionReaction) or (SmiValue(Handler) = GeneratorReaction) or
    (SmiValue(Handler) = YieldReaction));
end;

{ undefined if there is none }
function PromiseOfTask: TTagged;
var
  Task: PMicrotask;
begin
  Result := UndefinedValue;
  if CurrentTask = 0 then
    Exit;
  Task := At(CurrentTask);
  { a stack trace goes on with whoever waits for the task that runs now }
  case SmiValue(Task.Kind) of
    kFulfillTask, kRejectTask:
      if IsWaitingGenerator(Task.Callable) then
      begin
        { an async function that is going on }
        if Generator(Task.PromiseOrCapability).Continuation = Smi(kGeneratorExecuting) then
          Result := PromiseOfGenerator(Task.PromiseOrCapability);
      end
      else if IsPromise(Task.PromiseOrCapability) then
        Result := Task.PromiseOrCapability;
    { a promise that takes over the state of another }
    kResolveThenableTask:
      Result := Task.PromiseOrCapability;
  end;
end;

{ of a capability or a promise }
function InnerPromise(V: TTagged): TTagged;
begin
  if HasType(V, TInstanceType.PROMISE_CAPABILITY) then
    Result := PPromiseCapability(At(V)).Promise
  else
    Result := V;
end;

{ the next one further out: who waits for this promise? }
function NextSite(var Promise: TTagged; out Function_, Receiver: TTagged; out Offset, Flags: LongInt): Boolean;
var
  Reaction: PPromiseReaction;
  G, Other: TTagged;
begin
  { the answer is empty until something is found }
  Function_ := 0;
  Receiver := UndefinedValue;
  Offset := 0;
  Flags := 0;
  if Promise = 0 then
    Promise := PromiseOfTask;
  Result := False;
  { only if exactly one waits, it is clear who }
  if not IsPromise(Promise) or (PromiseState(Promise) <> TPromiseState.kPending) or
    (PromiseResult(Promise) = UndefinedValue) then
    Exit;
  Reaction := At(PromiseResult(Promise));
  { there are several }
  if Reaction.Next <> UndefinedValue then
    Exit;
  Result := True;
  if IsWaitingGenerator(Reaction.FulfillHandler) then
  begin
    G := Reaction.PromiseOrCapability;
    Function_ := Generator(G).Function_;
    Receiver := Generator(G).Receiver;
    Offset := SmiValue(Generator(G).Input);
    Promise := PromiseOfGenerator(G);
  end
  { Promise.all and the like }
  else if FindCombinator(Reaction.FulfillHandler, Function_, Other, Offset) or
    FindCombinator(Reaction.RejectHandler, Function_, Other, Offset) then
  begin
    Receiver := Native(TNativeSlot.sPromiseFunction);
    Flags := kSiteIsCombinator;
    Promise := InnerPromise(Other);
  end
  { it is handed on to another promise without a function that could be shown }
  else
  begin
    { the handler is one that resolves another promise }
    Function_ := 0;
    Promise := PromiseOfResolveFunction(Reaction.FulfillHandler);
    if Promise = 0 then
      Promise := InnerPromise(Reaction.PromiseOrCapability);
  end;
end;

{ registers what the engine calls by number, and fills the prototypes }
procedure InstallAsync;
var
  P, F: TTagged;
begin
  { the numbers are the same for all pages, so this is done once }
  if YieldReaction = 0 then
  begin
    NextAsyncSite := NextSite;
    { what goes on when a promise is ready }
    FunctionReaction := RegisterReaction(ContinueFunction);
    GeneratorReaction := RegisterReaction(ContinueGenerator);
    YieldReaction := RegisterReaction(ContinueYield);
    ReturnReaction := RegisterReaction(ContinueReturn);
    ReturnClosedReaction := RegisterReaction(ContinueReturnClosed);
    UnwrapReaction := RegisterReaction(Unwrap);
    DisposeReaction := RegisterReaction(ContinueDispose);
    FromAsyncReaction := RegisterReaction(ContinueFromAsync);
    { what the bytecode calls directly }
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncFunctionEnter] := AsyncFunctionEnter;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncFunctionAwait] := AsyncFunctionAwait;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncFunctionReject] := AsyncFunctionReject;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncFunctionResolve] := AsyncFunctionResolve;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncGeneratorAwait] := AsyncGeneratorAwait;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncGeneratorReject] := AsyncGeneratorReject;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncGeneratorResolve] := AsyncGeneratorResolve;
    RuntimeCode[TRuntimeFunctionId.kInlineAsyncGeneratorYieldWithAwait] := AsyncGeneratorYieldWithAwait;
    RuntimeCode[TRuntimeFunctionId.kInlineCreateAsyncFromSyncIterator] := CreateAsyncFromSyncIterator;
  end;
  SetNative(TNativeSlot.sAsyncFunctionObjectMap, NewMap(TInstanceType.JS_ASYNC_FUNCTION_OBJECT,
    SizeOf(TJSGeneratorObject), 0, NullValue));
  { of modules }
  SetNative(TNativeSlot.sGeneratorMap, NewMap(TInstanceType.JS_GENERATOR_OBJECT, SizeOf(TJSGeneratorObject), 0,
    NullValue));

  { the prototype of all async generators }
  P := Native(TNativeSlot.sAsyncGeneratorPrototype);
  InstallFunction(P, 'next', AsyncGeneratorNext, 1);
  InstallFunction(P, 'return', AsyncGeneratorReturn, 1);
  InstallFunction(P, 'throw', AsyncGeneratorThrow, 1);
  InstallToStringTag(P, 'AsyncGenerator');

  { the prototype of all async iterators }
  P := Native(TNativeSlot.sAsyncIteratorPrototype);
  InstallFunction(P, Sym[yAsyncDispose], '[Symbol.asyncDispose]', AsyncIteratorDispose, 0);
  { for await over a usual iterator uses this one, which no script ever sees }
  P := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sAsyncFromSyncIteratorPrototype, P);
  SetNative(TNativeSlot.sAsyncFromSyncNext, InstallFunction(P, 'next', AsyncFromSyncNext, 1));
  InstallFunction(P, 'return', AsyncFromSyncReturn, 1);
  InstallFunction(P, 'throw', AsyncFromSyncThrow, 1);
  InstallToStringTag(P, 'Async-from-Sync Iterator');
  SetNative(TNativeSlot.sAsyncFromSyncIteratorMap, NewMap(TInstanceType.JS_ASYNC_FROM_SYNC_ITERATOR,
    SizeOf(TAsyncFromSyncIterator), 0, P));
end;

end.
