{ v8.builtins_promise - Promise. After Chromium 150's v8/src/builtins/promise-constructor.tq, promise-then.tq,
  promise-all.tq, promise-all-element-closure.tq, promise-any.tq, promise-race.tq, promise-finally.tq, promise-try.tq,
  promise-withresolvers.tq and promise-misc.tq. Copyright 2019 the V8 project authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What promises do is in v8.promise. }
unit v8.builtins_promise;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallPromise;
{ F is one that Promise.all, allSettled or any gave to then: which of them did, and for which value }
function FindCombinator(F: TTagged; out Combinator, Capability: TTagged; out Index: LongInt): Boolean;

implementation

uses
  v8.builtins, v8.contexts, v8.dictionary, v8.execution, v8.install, v8.isolate, v8.iterator, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.promise, v8.roots, v8.string_;

function PromiseConstructor(const A: TArguments): TTagged;
var
  Promise, Resolve, Reject: TTagged;

  { what the script has given is called at once }
  procedure Run;
  begin
    Call(A[0], UndefinedValue, Resolve, Reject);
  end;

begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kPromiseNewTargetUndefined);
  if not IsCallable(A[0]) then
    ThrowTypeError(TMessageTemplate.kResolverNotAFunction, A[0]);
  Promise := NewObjectFromConstructor(A.Callee, A.NewTarget);
  PJSPromise(At(Promise)).ReactionsOrResult := UndefinedValue;
  { waiting }
  PJSPromise(At(Promise)).Flags := 0;
  MakeResolvingFunctions(Promise, Resolve, Reject);
  if not TryRun(Run) then
  begin
    { the script is being stopped, and nothing may catch that }
    if IsTerminating then
      Rethrow;
    { if it was settled before, this does nothing }
    Call(Reject, UndefinedValue, CaughtException);
  end;
  Result := Promise;
end;

{ --- the prototype --- }

function PromiseThen(const A: TArguments): TTagged;
var
  Constructor_, Capability, OnFulfilled, OnRejected: TTagged;
begin
  if not IsPromise(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('Promise.prototype.then'), A.Receiver);
  Constructor_ := SpeciesConstructor(A.Receiver, Native(TNativeSlot.sPromiseFunction));
  { without a class of its own there is no need for functions that settle it }
  if Constructor_ = Native(TNativeSlot.sPromiseFunction) then
    Capability := NewPromise
  else
    Capability := NewPromiseCapability(Constructor_);
  OnFulfilled := UndefinedValue;
  { anything that is no function is left out, and the value is passed on }
  if IsCallable(A[0]) then
    OnFulfilled := A[0];
  OnRejected := UndefinedValue;
  if IsCallable(A[1]) then
    OnRejected := A[1];
  PerformPromiseThen(A.Receiver, OnFulfilled, OnRejected, Capability);
  Result := CapabilityPromise(Capability);
end;

{ calls then as a script would, as it may have been replaced }
function InvokeThen(V, OnFulfilled, OnRejected: TTagged): TTagged;
var
  Then_: TTagged;
begin
  Then_ := GetV(V, KeyOfName(Str[sThen]));
  if not IsCallable(Then_) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, AsciiString('then'));
  { the second argument is left out, as the function could count them }
  if OnRejected = 0 then
    Result := Call(Then_, V, OnFulfilled)
  else
    Result := Call(Then_, V, OnFulfilled, OnRejected);
end;

{ catch(function) is then(undefined, function) }
function PromiseCatch(const A: TArguments): TTagged;
begin
  Result := InvokeThen(A.Receiver, UndefinedValue, A[0]);
end;

var
  { numbers of functions that know something }
  ThunkId, ThrowerId, ThenFinallyId, CatchFinallyId, ElementId: LongInt;

{ gives back what was there before finally }
function ValueThunk(const A: TArguments): TTagged;
begin
  Result := ClosureSlot(A.Callee, 0)^;
end;

{ throws again what was there before finally }
function Thrower(const A: TArguments): TTagged;
begin
  Throw(ClosureSlot(A.Callee, 0)^);
  Result := 0;
end;

{ calls the function that finally was given, waits, and then goes on with what was there before }
function CallFinally(const A: TArguments; Id: LongInt): TTagged;
var
  Answer, F: TTagged;
begin
  Answer := Call(ClosureSlot(A.Callee, 0)^, UndefinedValue);
  { finally may give a promise, and one waits for it }
  Answer := PromiseResolve(ClosureSlot(A.Callee, 1)^, Answer);
  F := NewBuiltinClosure(Id, EmptyString, 0, 1);
  { the value or the error from before is kept in the new function }
  ClosureSlot(F, 0)^ := A[0];
  Result := InvokeThen(Answer, F, 0);
end;

{ it went well: the value is given on after finally }
function ThenFinally(const A: TArguments): TTagged;
begin
  Result := CallFinally(A, ThunkId);
end;

{ it went wrong: the error is thrown again after finally }
function CatchFinally(const A: TArguments): TTagged;
begin
  Result := CallFinally(A, ThrowerId);
end;

{ finally(function) }
function PromiseFinally(const A: TArguments): TTagged;
var
  Constructor_, F, G: TTagged;
begin
  if not IsReceiver(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString('Promise.prototype.finally'));
  Constructor_ := SpeciesConstructor(A.Receiver, Native(TNativeSlot.sPromiseFunction));
  { without a function it is a then that changes nothing }
  if not IsCallable(A[0]) then
    Exit(InvokeThen(A.Receiver, A[0], A[0]));
  { one for each way it can end }
  F := NewBuiltinClosure(ThenFinallyId, EmptyString, 1, 2);
  ClosureSlot(F, 0)^ := A[0];
  ClosureSlot(F, 1)^ := Constructor_;
  G := NewBuiltinClosure(CatchFinallyId, EmptyString, 1, 2);
  ClosureSlot(G, 0)^ := A[0];
  ClosureSlot(G, 1)^ := Constructor_;
  Result := InvokeThen(A.Receiver, F, G);
end;

{ --- functions of Promise --- }

procedure CheckObject(V: TTagged; Method: PAnsiChar);
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString(Method));
end;

{ a promise that is one of this class already stays as it is }
function PromiseResolveFunction(const A: TArguments): TTagged;
begin
  CheckObject(A.Receiver, 'PromiseResolve');
  Result := PromiseResolve(A.Receiver, A[0]);
end;

{ Promise.reject(error) }
function PromiseReject(const A: TArguments): TTagged;
begin
  CheckObject(A.Receiver, 'PromiseReject');
  { for Promise itself there is a shorter way than for a class that extends it }
  if A.Receiver = Native(TNativeSlot.sPromiseFunction) then
    Result := NewPromise
  else
    Result := NewPromiseCapability(A.Receiver);
  RejectCapability(Result, A[0]);
  Result := CapabilityPromise(Result);
end;

{ like calling the function, but errors come in the promise too }
function PromiseTry(const A: TArguments): TTagged;
var
  Capability, Answer: TTagged;

  procedure Run;
  begin
    { without a function this throws, as it should }
    if A.Count = 0 then
      Answer := Call(UndefinedValue, UndefinedValue)
    else
      Answer := CallFunction(A[0], UndefinedValue, A.Items + 1, A.Count - 1);
  end;

begin
  CheckObject(A.Receiver, 'Promise.try');
  Capability := NewPromiseCapability(A.Receiver);
  Answer := UndefinedValue;
  { the answer may be a promise, which is then waited for }
  if TryRun(Run) then
    ResolveCapability(Capability, Answer)
  else
  begin
    if IsTerminating then
      Rethrow;
    RejectCapability(Capability, CaughtException);
  end;
  Result := CapabilityPromise(Capability);
end;

{ a promise together with what settles it }
function PromiseWithResolvers(const A: TArguments): TTagged;
var
  Capability: TTagged;
  C: PPromiseCapability;
begin
  CheckObject(A.Receiver, 'Promise.withResolvers');
  Capability := NewPromiseCapability(A.Receiver);
  C := At(Capability);
  { the object has three properties, which can be taken apart by the script }
  Result := NewPlainObject;
  CreateDataProperty(Result, KeyOfName(Str[sPromise]), C.Promise, TShouldThrow.kThrowOnError);
  CreateDataProperty(Result, KeyOfName(Str[sResolve]), C.Resolve, TShouldThrow.kThrowOnError);
  CreateDataProperty(Result, KeyOfName(Str[sReject]), C.Reject, TShouldThrow.kThrowOnError);
end;

{ --- all, allSettled, any and race --- }

type
  TCombinator = (kAll, kAllSettled, kAny, kRace);

  { what one of the functions does that wait for one value }
  TElementMode = (kValue, kSettledValue, kSettledReason, kError);

const
  { of a function: its number, or -1 once it was called; or the cell with that number that it shares }
  kElementIndex = 0;
  kElementState = 1;
  kElementMode = 2;
  { of the state, which all of them share }
  kStateRemaining = 0;
  kStateValues = 1;
  kStateCapability = 2;

procedure ThrowAllRejected(Errors: TTagged);
var
  Error: TTagged;
begin
  Error := NewError(TErrorKind.kAggregateError, TMessageTemplate.kAllPromisesRejected);
  SetOwnProperty(Error, KeyOfName(Str[sErrors]), Errors, kDontEnum);
  Throw(Error);
end;

{ one less to wait for }
function Finish(State: TTagged): Boolean;
var
  P: PTagged;
begin
  { True if that was the last one }
  P := @FixedArray(State).Items[kStateRemaining];
  P^ := Smi(SmiValue(P^) - 1);
  Result := P^ = 0;
end;

{ what is called when one of the promises is settled }
function ElementFunction(const A: TArguments): TTagged;
var
  Cell, State, Value: TTagged;
  Index: LongInt;
  Mode: TElementMode;

  { makes an AggregateError with all the errors, in the variable for caught exceptions }
  procedure Reject;
  begin
    ThrowAllRejected(FixedArray(State).Items[kStateValues]);
  end;

begin
  Result := UndefinedValue;
  Cell := ClosureSlot(A.Callee, kElementIndex)^;
  Index := SmiValue(FixedArray(Cell).Items[0]);
  { it was called before, or the other of the two was }
  if Index < 0 then
    Exit;
  { each may be called only once }
  FixedArray(Cell).Items[0] := Smi(-1);
  State := ClosureSlot(A.Callee, kElementState)^;
  Mode := TElementMode(SmiValue(ClosureSlot(A.Callee, kElementMode)^));
  { allSettled tells how each one ended }
  Value := A[0];
  if Mode in [TElementMode.kSettledValue, TElementMode.kSettledReason] then
  begin
    Value := NewPlainObject;
    { a value has another field than an error }
    if Mode = TElementMode.kSettledValue then
    begin
      CreateDataProperty(Value, KeyOfName(Str[sStatus]), Str[sFulfilled], TShouldThrow.kThrowOnError);
      CreateDataProperty(Value, KeyOfName(Str[sValue]), A[0], TShouldThrow.kThrowOnError);
    end
    else
    begin
      CreateDataProperty(Value, KeyOfName(Str[sStatus]), Str[sRejected], TShouldThrow.kThrowOnError);
      CreateDataProperty(Value, KeyOfName(Str[sReason]), A[0], TShouldThrow.kThrowOnError);
    end;
  end;
  { at the place where the promise was in the list, not in the order in which they are ready }
  CreateDataProperty(FixedArray(State).Items[kStateValues], KeyOfIndex(Index), Value, TShouldThrow.kThrowOnError);
  if not Finish(State) then
    Exit;
  { any is over when the last one has failed }
  if Mode = TElementMode.kError then
  begin
    TryRun(Reject);
    Value := CaughtException;
    Result := Call(PPromiseCapability(At(FixedArray(State).Items[kStateCapability])).Reject, UndefinedValue, Value);
  end
  else
    { all is over when the last one has come. The values are in the order of the promises, not of their coming }
    Result := Call(PPromiseCapability(At(FixedArray(State).Items[kStateCapability])).Resolve, UndefinedValue,
      FixedArray(State).Items[kStateValues]);
end;

{ a function that knows its place, the common state and what it has to do }
function NewElementFunction(Cell, State: TTagged; Mode: TElementMode): TTagged;
begin
  Result := NewBuiltinClosure(ElementId, EmptyString, 1, 3);
  ClosureSlot(Result, kElementIndex)^ := Cell;
  ClosureSlot(Result, kElementState)^ := State;
  ClosureSlot(Result, kElementMode)^ := Smi(Ord(Mode));
end;

{ the four differ only in what is given to then }
function Combine(const A: TArguments; Method: PAnsiChar; Kind: TCombinator): TTagged;
var
  Capability: TTagged;
  C: PPromiseCapability;

  { all errors in here go to the caller of this }
  procedure Run;
  var
    Resolve, State, Values: TTagged;
    Index: LongInt;

    { one promise of those that were given }
    procedure Visit(Value: TTagged);
    var
      Next, Then_, OnFulfilled, OnRejected, Cell: TTagged;
    begin
      { keeps its place }
      if Kind <> TCombinator.kRace then
        ArrayPush(Values, UndefinedValue);
      { what is no promise becomes one }
      Next := Call(Resolve, A.Receiver, Value);
      OnFulfilled := C.Resolve;
      OnRejected := C.Reject;
      { for race the first one settles it, whatever it is }
      if Kind <> TCombinator.kRace then
      begin
        FixedArray(State).Items[kStateRemaining] := Smi(SmiValue(FixedArray(State).Items[kStateRemaining]) + 1);
        Cell := NewArrayOf([Smi(Index)]);
        case Kind of
          TCombinator.kAll:
            OnFulfilled := NewElementFunction(Cell, State, TElementMode.kValue);
          TCombinator.kAllSettled:
            begin
              { only one of the two is ever called, and they share the cell that says so }
              OnFulfilled := NewElementFunction(Cell, State, TElementMode.kSettledValue);
              OnRejected := NewElementFunction(Cell, State, TElementMode.kSettledReason);
            end;
          TCombinator.kAny:
            OnRejected := NewElementFunction(Cell, State, TElementMode.kError);
        end;
      end;
      { the next one, whether it has come yet or not }
      Inc(Index);
      Then_ := GetV(Next, KeyOfName(Str[sThen]));
      if not IsCallable(Then_) then
        ThrowTypeError(TMessageTemplate.kCalledNonCallable, AsciiString('then'));
      Call(Then_, Next, OnFulfilled, OnRejected);
    end;

  begin
    { resolve is asked for once, and used for each value }
    Resolve := GetProperty(A.Receiver, Str[sResolve]);
    if not IsCallable(Resolve) then
      ThrowTypeError(TMessageTemplate.kCalledNonCallable, AsciiString('resolve'));
    Values := NewArray([]);
    { one more, so that nothing is ready before all are asked }
    State := NewArrayOf([Smi(1), Values, Capability]);
    Index := 0;
    ForEachIn(A[0], Visit);
    { there was nothing in the list, or all were ready at once }
    if (Kind = TCombinator.kRace) or not Finish(State) then
      Exit;
    if Kind = TCombinator.kAny then
      ThrowAllRejected(Values);
    Call(C.Resolve, UndefinedValue, Values);
  end;

begin
  CheckObject(A.Receiver, Method);
  Capability := NewPromiseCapability(A.Receiver);
  C := At(Capability);
  { what goes wrong on the way makes the whole promise fail }
  if not TryRun(Run) then
  begin
    if IsTerminating then
      Rethrow;
    { it has no effect if the promise is settled already }
    Call(C.Reject, UndefinedValue, CaughtException);
  end;
  Result := C.Promise;
end;

{ Promise.all(items): all values, or the first error }
function PromiseAll(const A: TArguments): TTagged;
begin
  Result := Combine(A, 'Promise.all', TCombinator.kAll);
end;

{ Promise.allSettled(items): how each one ended. It never fails }
function PromiseAllSettled(const A: TArguments): TTagged;
begin
  Result := Combine(A, 'Promise.allSettled', TCombinator.kAllSettled);
end;

{ Promise.any(items): the first value, or all errors }
function PromiseAny(const A: TArguments): TTagged;
begin
  Result := Combine(A, 'Promise.any', TCombinator.kAny);
end;

{ Promise.race(items): the first that comes, good or bad }
function PromiseRace(const A: TArguments): TTagged;
begin
  Result := Combine(A, 'Promise.race', TCombinator.kRace);
end;

{ for stack traces: from the function above back to the call of Promise.all }
function FindCombinator(F: TTagged; out Combinator, Capability: TTagged; out Index: LongInt): Boolean;
begin
  { a function that was made above }
  Result := (ElementId <> 0) and IsJSFunction(F) and (Shared(JSFunction(F).Shared).FunctionData = Smi(ElementId));
  if not Result then
    Exit;
  { what the function has to do says which of them made it }
  case TElementMode(SmiValue(ClosureSlot(F, kElementMode)^)) of
    TElementMode.kValue: Combinator := Native(TNativeSlot.sPromiseAll);
    TElementMode.kError: Combinator := Native(TNativeSlot.sPromiseAny);
  else
    Combinator := Native(TNativeSlot.sPromiseAllSettled);
  end;
  { the number of the promise in the list }
  Index := SmiValue(FixedArray(ClosureSlot(F, kElementIndex)^).Items[0]);
  Capability := FixedArray(ClosureSlot(F, kElementState)^).Items[kStateCapability];
end;

{ makes Promise }
procedure InstallPromise;
var
  F, P: TTagged;
  Species: TOwnProperty;
begin
  { the numbers are the same for all pages, so this is done once }
  if ThunkId = 0 then
  begin
    { the functions that are made while a script runs }
    ThunkId := RegisterBuiltin(ValueThunk);
    ThrowerId := RegisterBuiltin(Thrower);
    ThenFinallyId := RegisterBuiltin(ThenFinally);
    CatchFinallyId := RegisterBuiltin(CatchFinally);
    ElementId := RegisterBuiltin(ElementFunction);
  end;
  { the class and what it can do itself }
  P := NewPlainObject;
  F := InstallConstructor(Global, 'Promise', PromiseConstructor, 1, P, TInstanceType.JS_PROMISE, SizeOf(TJSPromise));
  SetNative(TNativeSlot.sPromiseFunction, F);
  SetNative(TNativeSlot.sPromisePrototype, P);
  SetNative(TNativeSlot.sPromiseAll, InstallFunction(F, 'all', PromiseAll, 1));
  SetNative(TNativeSlot.sPromiseAllSettled, InstallFunction(F, 'allSettled', PromiseAllSettled, 1));
  SetNative(TNativeSlot.sPromiseAny, InstallFunction(F, 'any', PromiseAny, 1));
  InstallFunction(F, 'race', PromiseRace, 1);
  SetNative(TNativeSlot.sPromiseResolve, InstallFunction(F, 'resolve', PromiseResolveFunction, 1));
  InstallFunction(F, 'reject', PromiseReject, 1);
  { the newer ones }
  InstallFunction(F, 'withResolvers', PromiseWithResolvers, 0);
  InstallFunction(F, 'try', PromiseTry, 1);
  { kept to see later if a script has changed it }
  InstallSpecies(F);
  GetOwn(F, KeyOfName(Sym[ySpecies]), Species);
  SetNative(TNativeSlot.sPromiseSpecies, Species.Value);
  SetNative(TNativeSlot.sPromiseThen, InstallFunction(P, 'then', PromiseThen, 2));
  InstallFunction(P, 'catch', PromiseCatch, 1);
  InstallFunction(P, 'finally', PromiseFinally, 1);
  InstallToStringTag(P, 'Promise');
end;

end.
