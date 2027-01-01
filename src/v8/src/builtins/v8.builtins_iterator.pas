{ v8.builtins_iterator - Iterator, its helpers such as map and take, and the objects that generators make. After
  Chromium 150's v8/src/builtins/iterator-helpers.tq, iterator-from.tq, iterator.tq and builtins-generator-gen.cc.
  Copyright 2023 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
    licences/v8.txt.
  What is different here: all helpers are one kind of object with a number that says what it does. The methods that V8
  has behind flags (zip, zipKeyed, join, includes) are not here. }
unit v8.builtins_iterator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

{ before all that has iterators }
procedure MakeIteratorPrototypes;
procedure InstallIterator;
procedure InstallGenerators;

implementation

uses
  v8.builtins, v8.builtins_array, v8.contexts, v8.dictionary, v8.execution, v8.install, v8.interpreter, v8.isolate,
    v8.iterator,
  v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.objects, v8.roots, v8.string_;

const
  { what the bytecode asks for when a generator goes on }
  kResumeNext = 0;
  kResumeReturn = 1;
  kResumeThrow = 2;

  { states of a helper }
  kSuspendedStart = 0;
  kSuspendedYield = 1;
  kExecuting = 2;
  kCompleted = 3;

type
  THelperKind = (kMap, kFilter, kTake, kDrop, kFlatMap, kConcat);

  PIteratorHelper = ^TIteratorHelper;
  TIteratorHelper = record
    Map, Properties, Elements: TTagged;
    { both small numbers }
    State, Kind: TTagged;
    Iterator, Next: TTagged;
    Callback: TTagged;
    { of values so far, of those to take or drop, or of the next object of concat }
    Counter: TTagged;
    InnerIterator, InnerNext: TTagged;
    { of concat: a method and an object in turn }
    Iterables: TTagged;
  end;

  { also has the record of what it wraps }
  PIteratorWrapper = ^TIteratorWrapper;
  TIteratorWrapper = record
    Map, Properties, Elements: TTagged;
    Iterator, Next: TTagged;
  end;

{ --- generators --- }

{ next, return and throw of a generator }
function Resume(const A: TArguments; Method: PAnsiChar; Mode: LongInt): TTagged;
var
  G: PJSGeneratorObject;
  Value: TTagged;

  { runs the generator up to the next yield or to its end }
  procedure Run;
  begin
    Resume := ResumeGenerator(A.Receiver, Value, Mode);
  end;

begin
  { only a real generator will do }
  if not HasType(A.Receiver, TInstanceType.JS_GENERATOR_OBJECT) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
  G := At(A.Receiver);
  Value := A[0];
  { it cannot be called from within itself }
  if G.Continuation = Smi(kGeneratorExecuting) then
    ThrowTypeError(TMessageTemplate.kGeneratorRunning);
  { it is over, but return and throw still do what they are named for }
  if G.Continuation = Smi(kGeneratorClosed) then
    case Mode of
      kResumeNext: Exit(NewIteratorResult(UndefinedValue, True));
      kResumeReturn: Exit(NewIteratorResult(Value, True));
    else
      Throw(Value);
    end;
  Result := 0;
  if not TryRun(Run) then
  begin
    { what it throws ends it }
    G.Continuation := Smi(kGeneratorClosed);
    Rethrow;
  end;
  { yield has made the result itself }
  if G.Continuation = Smi(kGeneratorExecuting) then
  begin
    G.Continuation := Smi(kGeneratorClosed);
    Result := NewIteratorResult(Result, True);
  end;
end;

{ next(value) }
function GeneratorNext(const A: TArguments): TTagged;
begin
  Result := Resume(A, '[Generator].prototype.next', kResumeNext);
end;

{ return(value) makes the generator end where it is, after its finally blocks }
function GeneratorReturn(const A: TArguments): TTagged;
begin
  Result := Resume(A, '[Generator].prototype.return', kResumeReturn);
end;

{ throw(error) throws it into the generator, where it waits }
function GeneratorThrow(const A: TArguments): TTagged;
begin
  Result := Resume(A, '[Generator].prototype.throw', kResumeThrow);
end;

{ the prototype of all generators }
procedure InstallGenerators;
var
  P: TTagged;
begin
  P := Native(TNativeSlot.sGeneratorPrototype);
  SetNative(TNativeSlot.sGeneratorNext, InstallFunction(P, 'next', GeneratorNext, 1));
  InstallFunction(P, 'return', GeneratorReturn, 1);
  InstallFunction(P, 'throw', GeneratorThrow, 1);
  InstallToStringTag(P, 'Generator');
end;

{ --- helpers --- }

function NewHelper(Kind: THelperKind; const R: TIteratorRecord; Callback, Counter: TTagged): TTagged;
var
  H: PIteratorHelper;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sIteratorHelperMap));
  H := At(Result);
  { it has not been asked for anything yet }
  H.State := Smi(kSuspendedStart);
  H.Kind := Smi(Ord(Kind));
  { the iterator that it takes its values from }
  H.Iterator := R.Iterator;
  H.Next := R.Next;
  { the function of map and its like, and the count for take and drop }
  H.Callback := Callback;
  H.Counter := Counter;
  { only flatMap has an iterator within the iterator, and only concat a list }
  H.InnerIterator := UndefinedValue;
  H.InnerNext := UndefinedValue;
  H.Iterables := UndefinedValue;
{ it was not started yet, so nothing has been asked of the iterator }
end;

{ the iterator of an object, or the object itself }
function GetIteratorFlattenable(V: TTagged): TIteratorRecord;
var
  Method, Iterator: TTagged;
begin
  { a text or a list has one that has to be made }
  Method := GetMethod(V, KeyOfName(Sym[yIterator]));
  Iterator := V;
  if Method <> UndefinedValue then
    Iterator := Call(Method, V);
  if not IsReceiver(Iterator) then
    ThrowTypeError(TMessageTemplate.kNotIterable, V);
  Result := GetIteratorDirect(Iterator);
end;

{ of map, filter, take, drop and flatMap. Closes says whether something that is thrown closes the iterator }
function StepSimple(H: PIteratorHelper; out Value: TTagged; out Closes: Boolean): Boolean;
var
  R, Inner: TIteratorRecord;
  Answer, Counter: TTagged;
  Limit: Double;
begin
  Closes := False;
  R.Iterator := H.Iterator;
  R.Next := H.Next;
  Value := UndefinedValue;
  case THelperKind(SmiValue(H.Kind)) of
    { one value in, one value out }
    THelperKind.kMap:
      begin
        if not IteratorStep(R, Value) then
          Exit(False);
        { from here on an error is not the fault of the iterator }
        Closes := True;
        Value := Call(H.Callback, UndefinedValue, Value, H.Counter);
        H.Counter := NewNumber(NumberValue(H.Counter) + 1);
      end;
    THelperKind.kFilter:
      { goes on until the function likes one }
      repeat
        Closes := False;
        { an error of the iterator itself does not close it }
        if not IteratorStep(R, Value) then
          Exit(False);
        Closes := True;
        Counter := H.Counter;
        { the counter is the second argument of the function }
        H.Counter := NewNumber(NumberValue(Counter) + 1);
        Answer := Call(H.Callback, UndefinedValue, Value, Counter);
      until ToBoolean(Answer);
    THelperKind.kTake:
      begin
        { so many are still wanted }
        Limit := NumberValue(H.Counter);
        { it has given all that it was asked for, so the iterator is closed }
        if Limit = 0 then
        begin
          IteratorClose(H.Iterator);
          Exit(False);
        end;
        { with Infinity there is nothing to count }
        if IsFinite(Limit) then
          H.Counter := NewNumber(Limit - 1);
        if not IteratorStep(R, Value) then
          Exit(False);
      end;
    THelperKind.kDrop:
      begin
        Limit := NumberValue(H.Counter);
        { throws away the first ones, once }
        while Limit > 0 do
        begin
          { drop(Infinity) goes on until nothing is left }
          if IsFinite(Limit) then
          begin
            Limit := Limit - 1;
            H.Counter := NewNumber(Limit);
          end;
          if not IteratorStep(R, Value) then
            Exit(False);
        end;
        { the first one that is wanted }
        if not IteratorStep(R, Value) then
          Exit(False);
      end;
    { the function gives something to go through, whose values come one after the other }
    THelperKind.kFlatMap:
      repeat
        { the next one is needed }
        if H.InnerIterator = UndefinedValue then
        begin
          Closes := False;
          if not IteratorStep(R, Value) then
            Exit(False);
          Closes := True;
          Value := Call(H.Callback, UndefinedValue, Value, H.Counter);
          { a text cannot be opened here, only an object }
          if not IsReceiver(Value) then
            ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString('Iterator.prototype.flatMap'));
          Inner := GetIteratorFlattenable(Value);
          H.InnerIterator := Inner.Iterator;
          H.InnerNext := Inner.Next;
          H.Counter := NewNumber(NumberValue(H.Counter) + 1);
        end;
        Inner.Iterator := H.InnerIterator;
        Inner.Next := H.InnerNext;
        { from here on an error of the inner one closes the outer one }
        Closes := True;
        if IteratorStep(Inner, Value) then
          Exit(True);
        { this one is at its end }
        H.InnerIterator := UndefinedValue;
      until False;
  end;
  Result := True;
end;

{ goes through several objects, one after the other }
function StepConcat(H: PIteratorHelper; out Value: TTagged): Boolean;
var
  R: TIteratorRecord;
  Iterator: TTagged;
  I: LongInt;
begin
  Value := UndefinedValue;
  repeat
    { the next iterator is only made when its turn comes }
    if H.Iterator = UndefinedValue then
    begin
      { the list has two places for each: its method and the object itself }
      I := SmiValue(H.Counter);
      if I >= FixedArray(H.Iterables).Length then
        Exit(False);
      Iterator := Call(FixedArray(H.Iterables).Items[I], FixedArray(H.Iterables).Items[I + 1]);
      if not IsReceiver(Iterator) then
        ThrowTypeError(TMessageTemplate.kNotIterable, Iterator);
      R := GetIteratorDirect(Iterator);
      H.Iterator := R.Iterator;
      H.Next := R.Next;
    end;
    R.Iterator := H.Iterator;
    R.Next := H.Next;
    { a value of the present one }
    if IteratorStep(R, Value) then
      Exit(True);
    H.Iterator := UndefinedValue;
    { two places for each object }
    H.Counter := Smi(SmiValue(H.Counter) + 2);
  until False;
end;

function ThisHelper(const A: TArguments; Method: PAnsiChar): PIteratorHelper;
begin
  if not HasType(A.Receiver, TInstanceType.JS_ITERATOR_HELPER) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
  Result := At(A.Receiver);
  { the function that it calls might call it }
  if Result.State = Smi(kExecuting) then
    ThrowTypeError(TMessageTemplate.kGeneratorRunning);
end;

{ next() of a helper }
function HelperNext(const A: TArguments): TTagged;
var
  H: PIteratorHelper;
  Value: TTagged;
  HasValue, Closes: Boolean;

  procedure Step;
  begin
    { concat goes from one iterator to the next, the others have only one }
    if H.Kind = Smi(Ord(THelperKind.kConcat)) then
      HasValue := StepConcat(H, Value)
    else
      HasValue := StepSimple(H, Value, Closes);
  end;

begin
  H := ThisHelper(A, 'Iterator Helper.prototype.next');
  { it stays at its end }
  if H.State = Smi(kCompleted) then
    Exit(NewIteratorResult(UndefinedValue, True));
  H.State := Smi(kExecuting);
  Closes := False;
  HasValue := False;
  Value := UndefinedValue;
  if not TryRun(Step) then
  begin
    { an error ends it }
    H.State := Smi(kCompleted);
    if Closes then
      { the iterator is told, but the error stays the same }
      IteratorCloseAndRethrow(H.Iterator);
    Rethrow;
  end;
  { it waits for the next call, or is finished for good }
  if HasValue then
    H.State := Smi(kSuspendedYield)
  else
  begin
    H.State := Smi(kCompleted);
    Value := UndefinedValue;
  end;
  Result := NewIteratorResult(Value, not HasValue);
end;

{ closes all that is behind it }
function HelperReturn(const A: TArguments): TTagged;
var
  H: PIteratorHelper;

  procedure CloseInner;
  begin
    IteratorClose(H.InnerIterator);
  end;

  procedure CloseAll;
  begin
    { the inner one first }
    if H.InnerIterator <> UndefinedValue then
      if not TryRun(CloseInner) then
        IteratorCloseAndRethrow(H.Iterator);
    if H.Iterator <> UndefinedValue then
      IteratorClose(H.Iterator);
  end;

begin
  H := ThisHelper(A, 'Iterator Helper.prototype.return');
  { marked before the call, so that it is not closed twice }
  if H.State = Smi(kSuspendedStart) then
  begin
    H.State := Smi(kCompleted);
    CloseAll;
  end
  { a finished one is left alone }
  else if H.State <> Smi(kCompleted) then
  begin
    { closing can run a script, which may not call back in here }
    H.State := Smi(kExecuting);
    if not TryRun(CloseAll) then
    begin
      H.State := Smi(kCompleted);
      Rethrow;
    end;
    H.State := Smi(kCompleted);
  end;
  Result := NewIteratorResult(UndefinedValue, True);
end;

{ this can be any object, not only an iterator }
procedure CheckObject(V: TTagged; Method: PAnsiChar);
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString(Method));
end;

{ closes the iterator if it throws }
procedure CheckCallback(Iterator, Callback: TTagged);

  procedure Check;
  begin
    CheckCallable(Callback);
  end;

begin
  if not TryRun(Check) then
    IteratorCloseAndRethrow(Iterator);
end;

{ for the three that have a function }
function IteratorWithCallback(const A: TArguments; Method: PAnsiChar; Kind: THelperKind): TTagged;
begin
  CheckObject(A.Receiver, Method);
  CheckCallback(A.Receiver, A[0]);
  Result := NewHelper(Kind, GetIteratorDirect(A.Receiver), A[0], 0);
end;

{ map(function): each value goes through the function }
function IteratorMap(const A: TArguments): TTagged;
begin
  Result := IteratorWithCallback(A, 'Iterator.prototype.map', THelperKind.kMap);
end;

{ filter(function): only those that the function wants }
function IteratorFilter(const A: TArguments): TTagged;
begin
  Result := IteratorWithCallback(A, 'Iterator.prototype.filter', THelperKind.kFilter);
end;

{ flatMap(function): the function gives something that can be gone through, and its values come one by one }
function IteratorFlatMap(const A: TArguments): TTagged;
begin
  Result := IteratorWithCallback(A, 'Iterator.prototype.flatMap', THelperKind.kFlatMap);
end;

{ for the two that have a number }
function IteratorWithLimit(const A: TArguments; Method: PAnsiChar; Kind: THelperKind): TTagged;
var
  Limit: Double;

  procedure Check;
  begin
    Limit := ToNumberValue(A[0]);
    { a number beyond this cannot be counted }
    if IsNaN(Limit) or IsFinite(Limit) and (Limit > 9007199254740991.0) then
      ThrowRangeError(TMessageTemplate.kMustBePositive, A[0]);
    Limit := DoubleToInteger(Limit);
    if Limit < 0 then
      ThrowRangeError(TMessageTemplate.kMustBePositive, A[0]);
  end;

begin
  CheckObject(A.Receiver, Method);
  Limit := 0;
  { a bad limit closes the iterator, though none of its values were asked for }
  if not TryRun(Check) then
    IteratorCloseAndRethrow(A.Receiver);
  Result := NewHelper(Kind, GetIteratorDirect(A.Receiver), UndefinedValue, NewNumber(Limit));
end;

{ take(count) ends after so many }
function IteratorTake(const A: TArguments): TTagged;
begin
  Result := IteratorWithLimit(A, 'Iterator.prototype.take', THelperKind.kTake);
end;

{ drop(count) leaves out so many }
function IteratorDrop(const A: TArguments): TTagged;
begin
  Result := IteratorWithLimit(A, 'Iterator.prototype.drop', THelperKind.kDrop);
end;

{ --- methods that go through all of it --- }

type
  { False stops it }
  TStepVisitor = function(Value, Counter: TTagged): Boolean is nested;

{ gives all values to P, and closes the iterator if P stops or throws }
procedure Visit(const R: TIteratorRecord; Start: Double; P: TStepVisitor);
var
  Value, Counter: TTagged;
  GoesOn: Boolean;

  { the function may throw }
  procedure Step;
  begin
    GoesOn := P(Value, Counter);
  end;

begin
  Counter := NewNumber(Start);
  GoesOn := True;
  while IteratorStep(R, Value) do
  begin
    if not TryRun(Step) then
      IteratorCloseAndRethrow(R.Iterator);
    { the answer is known, so no more values are needed }
    if not GoesOn then
    begin
      IteratorClose(R.Iterator);
      Exit;
    end;
    Counter := NewNumber(NumberValue(Counter) + 1);
  end;
end;

{ reduce(function, start) }
function IteratorReduce(const A: TArguments): TTagged;
var
  R: TIteratorRecord;
  Start: Double;
  Value: TTagged;

  { what has come out so far goes in again with the next value }
  function Step(V, Counter: TTagged): Boolean;
  begin
    Value := Call(A[0], UndefinedValue, Value, V, Counter);
    Result := True;
  end;

begin
  CheckObject(A.Receiver, 'Iterator.prototype.reduce');
  CheckCallback(A.Receiver, A[0]);
  R := GetIteratorDirect(A.Receiver);
  { with a start the counter begins at 0, and without one at 1, as the first value is used already }
  if A.Count > 1 then
  begin
    Value := A[1];
    Start := 0;
  end
  else
  begin
    { without a start the first value is it, and there has to be one }
    if not IteratorStep(R, Value) then
      ThrowTypeError(TMessageTemplate.kIteratorReduceNoInitial, AsciiString('Iterator.prototype.reduce'));
    Start := 1;
  end;
  Visit(R, Start, Step);
  Result := Value;
end;

{ toArray() goes to the end, so an endless iterator never comes back }
function IteratorToArray(const A: TArguments): TTagged;
var
  R: TIteratorRecord;
  Value: TTagged;
begin
  CheckObject(A.Receiver, 'Iterator.prototype.toArray');
  R := GetIteratorDirect(A.Receiver);
  Result := NewArray([]);
  while IteratorStep(R, Value) do
    ArrayPush(Result, Value);
end;

{ these four go on until their question is answered }
function IteratorForEach(const A: TArguments): TTagged;

  function Step(V, Counter: TTagged): Boolean;
  begin
    Call(A[0], UndefinedValue, V, Counter);
    Result := True;
  end;

begin
  CheckObject(A.Receiver, 'Iterator.prototype.forEach');
  CheckCallback(A.Receiver, A[0]);
  Visit(GetIteratorDirect(A.Receiver), 0, Step);
  Result := UndefinedValue;
end;

{ some(function) ends with the first yes }
function IteratorSome(const A: TArguments): TTagged;
var
  IsFound: Boolean;

  function Step(V, Counter: TTagged): Boolean;
  begin
    IsFound := ToBoolean(Call(A[0], UndefinedValue, V, Counter));
    Result := not IsFound;
  end;

begin
  CheckObject(A.Receiver, 'Iterator.prototype.some');
  CheckCallback(A.Receiver, A[0]);
  IsFound := False;
  Visit(GetIteratorDirect(A.Receiver), 0, Step);
  Result := ToBoolean_(IsFound);
end;

{ every(function) ends with the first no }
function IteratorEvery(const A: TArguments): TTagged;
var
  AreAll: Boolean;

  function Step(V, Counter: TTagged): Boolean;
  begin
    AreAll := ToBoolean(Call(A[0], UndefinedValue, V, Counter));
    Result := AreAll;
  end;

begin
  CheckObject(A.Receiver, 'Iterator.prototype.every');
  CheckCallback(A.Receiver, A[0]);
  AreAll := True;
  Visit(GetIteratorDirect(A.Receiver), 0, Step);
  Result := ToBoolean_(AreAll);
end;

{ find(function) ends with the first yes and gives the value }
function IteratorFind(const A: TArguments): TTagged;
var
  Found: TTagged;

  function Step(V, Counter: TTagged): Boolean;
  begin
    Result := not ToBoolean(Call(A[0], UndefinedValue, V, Counter));
    if not Result then
      Found := V;
  end;

begin
  CheckObject(A.Receiver, 'Iterator.prototype.find');
  CheckCallback(A.Receiver, A[0]);
  Found := UndefinedValue;
  Visit(GetIteratorDirect(A.Receiver), 0, Step);
  Result := Found;
end;

{ --- Iterator itself --- }

function IteratorConstructor(const A: TArguments): TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString('Iterator'));
  { it is only there for classes to inherit from }
  if A.NewTarget = A.Callee then
    ThrowTypeError(TMessageTemplate.kConstructAbstractClass, AsciiString('Iterator'));
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
end;

{ Iterator.from(x) makes an iterator with all the methods of Iterator.prototype }
function IteratorFrom(const A: TArguments): TTagged;
var
  R: TIteratorRecord;
  W: PIteratorWrapper;
begin
  { a text is gone through by its characters }
  if not IsReceiver(A[0]) and not IsString(A[0]) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString('Iterator.from'));
  R := GetIteratorFlattenable(A[0]);
  { it has the methods already }
  if OrdinaryHasInstance(Native(TNativeSlot.sIteratorFunction), R.Iterator) then
    Exit(R.Iterator);
  { a wrapper gives them to it }
  Result := NewJSObjectFromMap(Native(TNativeSlot.sWrapForValidIteratorMap));
  W := At(Result);
  W.Iterator := R.Iterator;
  W.Next := R.Next;
end;

function IteratorConcat(const A: TArguments): TTagged;
var
  List, Method: TTagged;
  I: LongInt;
  R: TIteratorRecord;
begin
  { all are checked now, but none is started }
  List := NewFixedArray(A.Count * 2);
  for I := 0 to A.Count - 1 do
  begin
    { its method is asked for now, but called later }
    CheckObject(A[I], 'Iterator.concat');
    Method := GetMethod(A[I], KeyOfName(Sym[yIterator]));
    if Method = UndefinedValue then
      ThrowTypeError(TMessageTemplate.kNotIterable, A[I]);
    FixedArray(List).Items[I * 2] := Method;
    FixedArray(List).Items[I * 2 + 1] := A[I];
  end;
  R.Iterator := UndefinedValue;
  R.Next := UndefinedValue;
  Result := NewHelper(THelperKind.kConcat, R, UndefinedValue, 0);
  PIteratorHelper(At(Result)).Iterables := List;
end;

{ the object that Iterator.from puts around a foreign iterator }
function ThisWrapper(const A: TArguments; Method: PAnsiChar): PIteratorWrapper;
begin
  if not HasType(A.Receiver, TInstanceType.JS_WRAP_FOR_VALID_ITERATOR) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
  Result := At(A.Receiver);
end;

{ next() asks the iterator within }
function WrapperNext(const A: TArguments): TTagged;
var
  W: PIteratorWrapper;
begin
  W := ThisWrapper(A, '%WrapForValidIteratorPrototype%.next');
  Result := Call(W.Next, W.Iterator);
end;

{ return() asks the iterator within, if it has such a method }
function WrapperReturn(const A: TArguments): TTagged;
var
  W: PIteratorWrapper;
  Method: TTagged;
begin
  W := ThisWrapper(A, '%WrapForValidIteratorPrototype%.return');
  Method := GetMethod(W.Iterator, KeyOfName(Str[sReturn]));
  { there is nothing to close }
  if Method = UndefinedValue then
    Result := NewIteratorResult(UndefinedValue, True)
  else
    Result := Call(Method, W.Iterator);
end;

{ these two look like properties of the prototype, but objects that inherit them can have their own }
procedure SetUnlessPrototype(const A: TArguments; const Key: TPropertyKey; Method: PAnsiChar);
var
  Home: TTagged;
begin
  CheckObject(A.Receiver, Method);
  Home := Native(TNativeSlot.sIteratorPrototype);
  if A.Receiver = Home then
    ThrowTypeError(TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), Str[sObject], Home);
  { its own one is changed }
  if HasOwnProperty(A.Receiver, Key) then
    PutProperty(A.Receiver, Key, A[0])
  else
    CreateDataProperty(A.Receiver, Key, A[0], TShouldThrow.kThrowOnError);
end;

{ the tag is a getter, as old pages write to it on their own iterators }
function GetTag(const A: TArguments): TTagged;
begin
  Result := InternalizeAscii('Iterator');
end;

{ writing gives the object a tag of its own }
function SetTag(const A: TArguments): TTagged;
begin
  SetUnlessPrototype(A, KeyOfName(Sym[yToStringTag]), 'set Iterator.prototype[Symbol.toStringTag]');
  Result := UndefinedValue;
end;

{ the same trick for constructor }
function GetConstructor(const A: TArguments): TTagged;
begin
  Result := Native(TNativeSlot.sIteratorFunction);
end;

function SetConstructor(const A: TArguments): TTagged;
begin
  SetUnlessPrototype(A, KeyOfName(Str[sConstructor]), 'set Iterator.prototype.constructor');
  Result := UndefinedValue;
end;

{ an iterator gives itself if one asks for its iterator }
function ReturnThis(const A: TArguments): TTagged;
begin
  Result := A.Receiver;
end;

{ using works with any iterator, and ends it }
function IteratorDispose(const A: TArguments): TTagged;
var
  Method: TTagged;
begin
  Method := GetMethod(A.Receiver, KeyOfName(Str[sReturn]));
  if Method <> UndefinedValue then
    Call(Method, A.Receiver);
  Result := UndefinedValue;
end;

{ generators and lists inherit from these, so they are made early }
procedure MakeIteratorPrototypes;
var
  Root, P: TTagged;
begin
  { the one of all iterators, and that of generators, which inherits from it }
  Root := Native(TNativeSlot.sObjectPrototype);
  P := NewObjectWithPrototype(Root);
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sIteratorPrototype, P);
  SetNative(TNativeSlot.sGeneratorPrototype, NewObjectWithPrototype(P));
  { the one of all async iterators }
  P := NewObjectWithPrototype(Root);
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sAsyncIteratorPrototype, P);
  { an iterator is its own iterator, so for of can take it }
  InstallFunction(P, Sym[yAsyncIterator], '[Symbol.asyncIterator]', ReturnThis, 0);
  SetNative(TNativeSlot.sAsyncGeneratorPrototype, NewObjectWithPrototype(P));
end;

procedure InstallIterator;
var
  F, P, Helpers, Wrappers: TTagged;
  Descriptor: TPropertyDescriptor;
begin
  P := Native(TNativeSlot.sIteratorPrototype);
  F := InstallConstructor(Global, 'Iterator', IteratorConstructor, 0, P);
  SetNative(TNativeSlot.sIteratorFunction, F);
  { it stays the first of its properties }
  Descriptor.Clear;
  { constructor is a getter and a setter }
  Descriptor.SetAccessor(NewBuiltinFunction(InternalizeAscii('get constructor'), GetConstructor, 0),
    NewBuiltinFunction(InternalizeAscii('set constructor'), SetConstructor, 1), kDontEnum);
  DefineOwnProperty(P, KeyOfName(Str[sConstructor]), Descriptor, TShouldThrow.kThrowOnError);
  { what Iterator itself can do }
  InstallFunction(F, 'from', IteratorFrom, 1);
  InstallFunction(F, 'concat', IteratorConcat, 0);
  { those that go through all values at once }
  InstallFunction(P, 'reduce', IteratorReduce, 1);
  InstallFunction(P, 'toArray', IteratorToArray, 0);
  InstallFunction(P, 'forEach', IteratorForEach, 1);
  InstallFunction(P, 'some', IteratorSome, 1);
  InstallFunction(P, 'every', IteratorEvery, 1);
  InstallFunction(P, 'find', IteratorFind, 1);
  { those that make a new iterator and take a value only when it is asked for }
  InstallFunction(P, 'map', IteratorMap, 1);
  InstallFunction(P, 'filter', IteratorFilter, 1);
  InstallFunction(P, 'take', IteratorTake, 1);
  InstallFunction(P, 'drop', IteratorDrop, 1);
  InstallFunction(P, 'flatMap', IteratorFlatMap, 1);
  InstallFunction(P, Sym[yIterator], '[Symbol.iterator]', ReturnThis, 0);
  { the tag has a getter and a setter too }
  AddProperty(P, KeyOfName(Sym[yToStringTag]), NewAccessorPair(
    NewBuiltinFunction(InternalizeAscii('get [Symbol.toStringTag]'), GetTag, 0),
    NewBuiltinFunction(InternalizeAscii('set [Symbol.toStringTag]'), SetTag, 1)), kDontEnum, True);
  InstallFunction(P, Sym[yDispose], '[Symbol.dispose]', IteratorDispose, 0);

  { what map, filter and the others give }
  Helpers := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sIteratorHelperPrototype, Helpers);
  InstallFunction(Helpers, 'next', HelperNext, 0);
  InstallFunction(Helpers, 'return', HelperReturn, 0);
  InstallToStringTag(Helpers, 'Iterator Helper');
  SetNative(TNativeSlot.sIteratorHelperMap, NewMap(TInstanceType.JS_ITERATOR_HELPER, SizeOf(TIteratorHelper), 0,
    Helpers));

  { what Iterator.from gives }
  Wrappers := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sWrapForValidIteratorPrototype, Wrappers);
  InstallFunction(Wrappers, 'next', WrapperNext, 0);
  InstallFunction(Wrappers, 'return', WrapperReturn, 0);
  SetNative(TNativeSlot.sWrapForValidIteratorMap, NewMap(TInstanceType.JS_WRAP_FOR_VALID_ITERATOR,
    SizeOf(TIteratorWrapper), 0, Wrappers));
end;

end.
