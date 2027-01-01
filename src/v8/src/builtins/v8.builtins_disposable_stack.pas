{ v8.builtins_disposable_stack - DisposableStack, AsyncDisposableStack, and what using and await using do. After
  Chromium 150's v8/src/builtins/builtins-disposable-stack.cc, builtins-async-disposable-stack.cc,
  v8/src/objects/js-disposable-stack* and parts of v8/src/runtime/runtime-scopes.cc. Copyright 2024 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: both kinds share their methods. A method Symbol.dispose that stands in for
  Symbol.asyncDispose is not wrapped in a function. }
unit v8.builtins_disposable_stack;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallDisposableStacks;

implementation

uses
  v8.builtins, v8.bytecodes, v8.contexts, v8.dictionary, v8.execution, v8.install, v8.isolate, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.objects, v8.promise, v8.roots, v8.runtime, v8.runtime_functions,
  v8.string_;

const
  { of TJSDisposableStack.Resources: the value, how to get rid of it, and these }
  kResourceSize = 3;
  kValueIsArgument = 1;
  kIsAsync = 2;
  { it is asynchronous, but the method is not }
  kIsFromSync = 4;

  { of TJSDisposableStack.Flags }
  kIsDisposed = 1;
  kNeedsAwait = 2;
  kHasAwaited = 4;

var
  { number of a TReactionCode }
  NextReaction: LongInt;

{ its fields }
function Stack(V: TTagged): PJSDisposableStack; inline;
begin
  Result := At(V);
end;

{ whether one of the flags is set }
function HasFlag(S: PJSDisposableStack; Flag: LongInt): Boolean; inline;
begin
  Result := SmiValue(S.Flags) and Flag <> 0;
end;

{ sets a flag or takes it away }
procedure SetFlag(S: PJSDisposableStack; Flag: LongInt; Value: Boolean = True);
begin
  if Value then
    S.Flags := Smi(SmiValue(S.Flags) or Flag)
  else
    S.Flags := Smi(SmiValue(S.Flags) and not Flag);
end;

{ empty, and not disposed }
procedure Initialize(S: PJSDisposableStack);
begin
  S.Resources := EmptyFixedArray;
  S.Count := Smi(0);
  S.Flags := Smi(0);
  S.Error := TheHoleValue;
end;

{ a new one with the given map, which decides of which class it is }
function NewStack(NewMap: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(NewMap);
  Initialize(Stack(Result));
end;

{ three places for each one }
procedure Add(V, Value, Method: TTagged; Kind: LongInt);
var
  S: PJSDisposableStack;
  Count: LongInt;
begin
  S := Stack(V);
  Count := SmiValue(S.Count);
  { it grows to more than it needs, so that this is rare }
  if Count + kResourceSize > FixedArray(S.Resources).Length then
    S.Resources := CopyFixedArray(S.Resources, Count, Count * 2 + 4 * kResourceSize);
  FixedArray(S.Resources).Items[Count] := Value;
  FixedArray(S.Resources).Items[Count + 1] := Method;
  FixedArray(S.Resources).Items[Count + 2] := Smi(Kind);
  S.Count := Smi(Count + kResourceSize);
end;

{ of a value that is to be used. Kind may get kIsFromSync }
function DisposeMethodOf(Value: TTagged; var Kind: LongInt): TTagged;
begin
  { null may be used too, but there is nothing to do for it }
  if IsNullOrUndefined(Value) then
    Exit(UndefinedValue);
  if not IsReceiver(Value) then
    ThrowTypeError(TMessageTemplate.kExpectAnObjectWithUsing);
  { the asynchronous one is preferred }
  if Kind and kIsAsync <> 0 then
  begin
    Result := GetProperty(Value, Sym[yAsyncDispose]);
    if not IsNullOrUndefined(Result) then
    begin
      if not IsCallable(Result) then
        ThrowTypeError(TMessageTemplate.kNotCallable, Sym[yAsyncDispose]);
      Exit;
    end;
    { the other one will do, but nobody waits for its answer }
    Kind := Kind or kIsFromSync;
  end;
  Result := GetProperty(Value, Sym[yDispose]);
  if not IsCallable(Result) then
    ThrowTypeError(TMessageTemplate.kNotCallable, Sym[yDispose]);
end;

procedure AddValue(V, Value: TTagged; Kind: LongInt);
var
  Method: TTagged;
begin
  Method := DisposeMethodOf(Value, Kind);
  { with await using it still counts, as it has to be waited once }
  if Method = UndefinedValue then
    Value := UndefinedValue;
  Add(V, Value, Method, Kind);
end;

{ while something was thrown already, or is now }
procedure HandleErrorInDisposal(V, Error: TTagged);
var
  Suppressed: TTagged;
begin
  { the older error is kept inside the new one, so that none is lost }
  if Stack(V).Error <> TheHoleValue then
  begin
    Suppressed := NewError(TErrorKind.kSuppressedError, TMessageTemplate.kSuppressedErrorDuringDisposal);
    SetOwnProperty(Suppressed, KeyOfName(Str[sError]), Error, kDontEnum);
    SetOwnProperty(Suppressed, KeyOfName(Str[sSuppressed]), Stack(V).Error, kDontEnum);
    Error := Suppressed;
  end;
  Stack(V).Error := Error;
end;

{ the last one first. True when all are done, or a promise that has to be waited for. Then it goes on. What methods
  throw comes at the end }
function DisposeResources(V: TTagged): TTagged;
var
  S: PJSDisposableStack;
  Items: PTagged;
  Count, Kind: LongInt;
  Value, Method, Error, Promise: TTagged;

  { calls the method that frees something, with the value as this or as the argument }
  procedure CallIt;
  begin
    if Kind and kValueIsArgument <> 0 then
      Promise := Call(Method, UndefinedValue, Value)
    else
      Promise := Call(Method, Value);
    { what it gives back is ignored }
    if Kind and kIsFromSync <> 0 then
      Promise := UndefinedValue;
    if Kind and kIsAsync <> 0 then
      Promise := PromiseResolve(Native(TNativeSlot.sPromiseFunction), Promise);
  end;

begin
  S := Stack(V);
  { from the end to the beginning }
  while SmiValue(S.Count) > 0 do
  begin
    Count := SmiValue(S.Count) - kResourceSize;
    Items := @FixedArray(S.Resources).Items[Count];
    Value := Items[0];
    Method := Items[1];
    Kind := SmiValue(Items[2]);
    { there was null in await using before it, which still has to be waited for }
    if (Kind and kIsAsync = 0) and HasFlag(S, kNeedsAwait) and not HasFlag(S, kHasAwaited) then
    begin
      SetFlag(S, kNeedsAwait, False);
      Exit(PromiseResolve(Native(TNativeSlot.sPromiseFunction), UndefinedValue));
    end;
    { it is taken out first, so that it is done only once }
    S.Count := Smi(Count);
    { only the waiting is left of it }
    if Method = UndefinedValue then
    begin
      SetFlag(S, kNeedsAwait);
      Continue;
    end;
    { what does not wait is over with the call }
    if TryRun(CallIt) then
    begin
      if Kind and kIsAsync = 0 then
        Continue;
      { the caller waits for this promise and then comes back here }
      SetFlag(S, kHasAwaited);
      Exit(Promise);
    end;
    { the script is being stopped, and nothing may catch that }
    if IsTerminating then
      Rethrow;
    if Kind and kIsFromSync <> 0 then
    begin
      { as if it were a promise that is rejected }
      Error := CaughtException;
      SetFlag(S, kHasAwaited);
      Result := NewPromise;
      RejectPromise(Result, Error);
      Exit;
    end;
    { the others still have their turn }
    HandleErrorInDisposal(V, CaughtException);
  end;
  if HasFlag(S, kNeedsAwait) and not HasFlag(S, kHasAwaited) then
  begin
    SetFlag(S, kHasAwaited);
    Exit(PromiseResolve(Native(TNativeSlot.sPromiseFunction), UndefinedValue));
  end;
  { all are done, so it can be forgotten }
  S.Resources := EmptyFixedArray;
  Error := S.Error;
  S.Error := TheHoleValue;
  if Error <> TheHoleValue then
    Throw(Error);
  Result := TrueValue;
end;

{ --- what the bytecode asks for --- }

{ a block with using in it begins }
function InitializeDisposableStack(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewStack(InitialMap(Native(TNativeSlot.sDisposableStackFunction)));
end;

{ using x = value. null and undefined are allowed and do nothing }
function AddDisposableValue(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[1];
  if not IsNullOrUndefined(Result) then
    AddValue(Args[0], Result, 0);
end;

{ await using x = value. null counts here, as one still has to wait }
function AddAsyncDisposableValue(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[1];
  AddValue(Args[0], Result, kIsAsync);
end;

{ the stack, how the block ended, with what, a message, and whether there may be await using }
function DisposeDisposableStack(Args: PTagged; Count: LongInt): TTagged;
var
  S: PJSDisposableStack;
begin
  S := Stack(Args[0]);
  { the block has thrown something, which is the first error }
  if not HasFlag(S, kIsDisposed) and (Args[1] = Smi(kRethrowToken)) then
    S.Error := Args[2];
  SetFlag(S, kIsDisposed);
  Result := DisposeResources(Args[0]);
end;

function HandleExceptionsInDisposeDisposableStack(Args: PTagged; Count: LongInt): TTagged;
begin
  HandleErrorInDisposal(Args[0], Args[1]);
  Result := Args[0];
end;

{ --- methods --- }

procedure CheckThis(const A: TArguments; InstanceType: TInstanceType; Method: PAnsiChar);
begin
  if not HasType(A.Receiver, InstanceType) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
end;

{ and that it was not disposed }
procedure CheckPending(const A: TArguments; InstanceType: TInstanceType; Method: PAnsiChar);
begin
  CheckThis(A, InstanceType, Method);
  if HasFlag(Stack(A.Receiver), kIsDisposed) then
    ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kDisposableStackIsDisposed, AsciiString(Method));
end;

{ the constructors of both classes }
function Construct(const A: TArguments; Name: PAnsiChar): TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString(Name));
  Result := NewStack(DerivedMap(A.Callee, A.NewTarget));
end;

{ all goes to a new stack, and the old one counts as disposed }
function Move(const A: TArguments; Slot: TNativeSlot): TTagged;
var
  S: PJSDisposableStack;
begin
  S := Stack(A.Receiver);
  Result := NewStack(InitialMap(Native(Slot)));
  Stack(Result).Resources := S.Resources;
  Stack(Result).Count := S.Count;
  Initialize(S);
  SetFlag(S, kIsDisposed);
end;

{ a value that has no method of its own, with a function that gets it }
function Adopt(const A: TArguments; Kind: LongInt): TTagged;
begin
  if not IsCallable(A[1]) then
    ThrowTypeError(TMessageTemplate.kNotCallable, A[1]);
  Add(A.Receiver, A[0], A[1], Kind or kValueIsArgument);
  Result := A[0];
end;

{ only a function, without a value }
function Defer(const A: TArguments; Kind: LongInt): TTagged;
begin
  { there is no value, so the function gets nothing }
  if not IsCallable(A[0]) then
    ThrowTypeError(TMessageTemplate.kNotCallable, A[0]);
  Add(A.Receiver, UndefinedValue, A[0], Kind);
  Result := UndefinedValue;
end;

{ the two classes, by which a method knows that it was called on the right one }
const
  kSync = TInstanceType.JS_SYNC_DISPOSABLE_STACK;
  kAsync = TInstanceType.JS_ASYNC_DISPOSABLE_STACK;

{ new DisposableStack() }
function StackConstructor(const A: TArguments): TTagged;
begin
  Result := Construct(A, 'DisposableStack');
end;

{ use(value): its method Symbol.dispose is called at the end }
function StackUse(const A: TArguments): TTagged;
begin
  CheckPending(A, kSync, 'DisposableStack.prototype.use');
  Result := A[0];
  if not IsNullOrUndefined(Result) then
    AddValue(A.Receiver, Result, 0);
end;

{ dispose() frees all, the last one first }
function StackDispose(const A: TArguments): TTagged;
begin
  CheckThis(A, kSync, 'DisposableStack.prototype.dispose');
  Result := UndefinedValue;
  { a second time does nothing }
  if HasFlag(Stack(A.Receiver), kIsDisposed) then
    Exit;
  SetFlag(Stack(A.Receiver), kIsDisposed);
  DisposeResources(A.Receiver);
end;

{ disposed }
function StackDisposed(const A: TArguments): TTagged;
begin
  CheckThis(A, kSync, 'get DisposableStack.prototype.disposed');
  Result := ToBoolean_(HasFlag(Stack(A.Receiver), kIsDisposed));
end;

{ adopt(value, function): the function gets the value at the end }
function StackAdopt(const A: TArguments): TTagged;
begin
  CheckPending(A, kSync, 'DisposableStack.prototype.adopt');
  Result := Adopt(A, 0);
end;

{ defer(function): it is just called at the end }
function StackDefer(const A: TArguments): TTagged;
begin
  CheckPending(A, kSync, 'DisposableStack.prototype.defer');
  Result := Defer(A, 0);
end;

{ move() gives all to a new stack, and this one counts as disposed }
function StackMove(const A: TArguments): TTagged;
begin
  CheckPending(A, kSync, 'DisposableStack.prototype.move');
  Result := Move(A, TNativeSlot.sDisposableStackFunction);
end;

{ until something has to be waited for. Promise is what disposeAsync gave }
procedure Iterate(V, Promise: TTagged);
var
  Value: TTagged;

  { frees as many as can be freed without waiting }
  procedure Run;
  begin
    Value := DisposeResources(V);
  end;

begin
  { an error is told by the promise }
  if not TryRun(Run) then
  begin
    if IsTerminating then
      Rethrow;
    RejectPromise(Promise, CaughtException);
  end
  { all are done }
  else if Value = TrueValue then
    ResolvePromise(Promise, UndefinedValue)
  else
    { the same function comes back both if it went well and if not }
    PerformPromiseThen(Value, Smi(NextReaction), Smi(NextReaction), NewArrayOf([V, Promise]));
end;

{ called when what was waited for is over }
procedure ContinueStack(Target, Value: TTagged; IsRejected: Boolean);
begin
  { the error is kept, and the others are freed all the same }
  if IsRejected then
    HandleErrorInDisposal(FixedArray(Target).Items[0], Value);
  Iterate(FixedArray(Target).Items[0], FixedArray(Target).Items[1]);
end;

{ new AsyncDisposableStack() }
function AsyncStackConstructor(const A: TArguments): TTagged;
begin
  Result := Construct(A, 'AsyncDisposableStack');
end;

{ use(value), whose method Symbol.asyncDispose is preferred }
function AsyncStackUse(const A: TArguments): TTagged;
begin
  CheckPending(A, kAsync, 'AsyncDisposableStack.prototype.use');
  Result := A[0];
  AddValue(A.Receiver, Result, kIsAsync);
end;

{ errors never come out of it directly, but only in the promise }
function AsyncStackDispose(const A: TArguments): TTagged;
begin
  Result := NewPromise;
  { the wrong object is an error in the promise as well }
  if not HasType(A.Receiver, kAsync) then
    RejectPromise(Result, NewError(TErrorKind.kTypeError, TMessageTemplate.kNotAnAsyncDisposableStack))
  else if HasFlag(Stack(A.Receiver), kIsDisposed) then
    ResolvePromise(Result, UndefinedValue)
  else
  begin
    { marked at once, so that a second call does nothing }
    SetFlag(Stack(A.Receiver), kIsDisposed);
    Iterate(A.Receiver, Result);
  end;
end;

{ disposed }
function AsyncStackDisposed(const A: TArguments): TTagged;
begin
  CheckThis(A, kAsync, 'get AsyncDisposableStack.prototype.disposed');
  Result := ToBoolean_(HasFlag(Stack(A.Receiver), kIsDisposed));
end;

{ adopt(value, function) }
function AsyncStackAdopt(const A: TArguments): TTagged;
begin
  CheckPending(A, kAsync, 'AsyncDisposableStack.prototype.adopt');
  Result := Adopt(A, kIsAsync);
end;

{ defer(function) }
function AsyncStackDefer(const A: TArguments): TTagged;
begin
  CheckPending(A, kAsync, 'AsyncDisposableStack.prototype.defer');
  Result := Defer(A, kIsAsync);
end;

{ move() }
function AsyncStackMove(const A: TArguments): TTagged;
begin
  CheckPending(A, kAsync, 'AsyncDisposableStack.prototype.move');
  Result := Move(A, TNativeSlot.sAsyncDisposableStackFunction);
end;

{ registers what the bytecode calls, and makes both classes }
procedure InstallDisposableStacks;
var
  P, F: TTagged;
begin
  { the numbers are the same for all pages, so this is done once }
  if NextReaction = 0 then
  begin
    { the part that is called again after each wait, and the functions behind using }
    NextReaction := RegisterReaction(ContinueStack);
    RuntimeCode[TRuntimeFunctionId.kInitializeDisposableStack] := InitializeDisposableStack;
    RuntimeCode[TRuntimeFunctionId.kAddDisposableValue] := AddDisposableValue;
    RuntimeCode[TRuntimeFunctionId.kAddAsyncDisposableValue] := AddAsyncDisposableValue;
    RuntimeCode[TRuntimeFunctionId.kDisposeDisposableStack] := DisposeDisposableStack;
    RuntimeCode[TRuntimeFunctionId.kHandleExceptionsInDisposeDisposableStack] :=
      HandleExceptionsInDisposeDisposableStack;
  end;
  { the class for things that are freed at once }
  P := NewPlainObject;
  SetNative(TNativeSlot.sDisposableStackFunction, InstallConstructor(Global, 'DisposableStack', StackConstructor, 0, P,
    kSync, SizeOf(TJSDisposableStack)));
  InstallFunction(P, 'use', StackUse, 1);
  F := InstallFunction(P, 'dispose', StackDispose, 0);
  { the method has two names }
  DefineProperty(P, Sym[yDispose], F);
  InstallFunction(P, 'adopt', StackAdopt, 2);
  InstallFunction(P, 'defer', StackDefer, 1);
  InstallFunction(P, 'move', StackMove, 0);
  InstallToStringTag(P, 'DisposableStack');
  InstallAccessor(P, 'disposed', StackDisposed);

  { the class for things that take a while to be freed }
  P := NewPlainObject;
  SetNative(TNativeSlot.sAsyncDisposableStackFunction, InstallConstructor(Global, 'AsyncDisposableStack',
    AsyncStackConstructor, 0, P, kAsync, SizeOf(TJSDisposableStack)));
  InstallFunction(P, 'use', AsyncStackUse, 1);
  F := InstallFunction(P, 'disposeAsync', AsyncStackDispose, 0);
  { here too the method has two names }
  DefineProperty(P, Sym[yAsyncDispose], F);
  InstallFunction(P, 'adopt', AsyncStackAdopt, 2);
  InstallFunction(P, 'defer', AsyncStackDefer, 1);
  InstallFunction(P, 'move', AsyncStackMove, 0);
  InstallToStringTag(P, 'AsyncDisposableStack');
  InstallAccessor(P, 'disposed', AsyncStackDisposed);
end;

end.
