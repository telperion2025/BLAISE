{ blink.observable - values that come one after another, and what can be made of them. After core/dom/observable.cc,
  subscriber.cc and the part of core/dom/events/event_target.cc for when(), Chromium 150.0.7871.323. Copyright 2023 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: one class for all operators, that knows by a word what it does, in place of one for each; an
  observable keeps its last subscriber alive. }
unit blink.observable;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}{$scopedenums on}

interface

uses
  v8.objects, v8.iterator, blink.event, blink.heap, blink.script_wrappable, blink.v8_binding;

type
  TSubscriber = class;
  TObservable = class;

  TOperator = (kNone, kTakeUntil, kMap, kFilter, kTake, kDrop, kFlatMap, kSwitchMap, kInspect, kCatch, kFinally,
    kEvents,
    kPromise, kIterable, kAsyncIterable);
  { what gives a promise }
  TConsumer = (kToArray, kForEach, kFirst, kLast, kSome, kEvery, kFind, kReduce);

  { functions of scripts. 0 where there is none }
  TObserverCallbacks = record
    Next, Error, Complete, Subscribe, Abort: TTagged;
  end;

  { What listens to a subscriber. Next comes for each value, and at the end either Error or Complete. }
  TObserver = class(TGarbageCollected)
  public
    Outer: TSubscriber;
    constructor Create(AOuter: TSubscriber);
    procedure Trace(Visitor: TVisitor); override;
    procedure Next(Value: TTagged); virtual;
    procedure Error(Value: TTagged); virtual;
    procedure Complete; virtual;
  end;

  { gives the values of an iterator }
  TRunner = class(TGarbageCollected)
  public
    Outer: TSubscriber;
    Iterator: TIteratorRecord;
    procedure Trace(Visitor: TVisitor); override;
    procedure Stop(Signal: TAbortSignal);
    procedure RunAll(Iterable: TTagged);
    { of one that gives promises }
    procedure Start(Iterable: TTagged);
    procedure GetNext;
    procedure Settled(Step: TTagged; IsRejected: Boolean);
  end;

  { waits for the signal of one observer }
  TConsumerWatch = class(TGarbageCollected)
  public
    Subscriber: TSubscriber;
    Observer: TObserver;
    Signal: TAbortSignal;
    procedure Trace(Visitor: TVisitor); override;
    procedure SignalAborts(ASignal: TAbortSignal);
  end;

  { Stands between where the values come from and those who listen. All who subscribe to an observable at the same time
    share one subscriber. }
  TSubscriber = class(TScriptWrappable)
  private
    FObservers: array of TObserver;
    FWatches: array of TConsumerWatch;
    FTeardowns: array of TTagged;
    procedure Watch(Observer: TObserver; Signal: TAbortSignal);
    { Reason is 0 if there is none }
    procedure Close(Reason: TTagged);
  public
    Realm: TRealm;
    Signal: TAbortSignal;
    IsActive: Boolean;
    { if a promise or an iterator is where the values come from. Runner is nil for a promise }
    Runner: TRunner;
    constructor Create(ARealm: TRealm; Observer: TObserver; ASignal: TAbortSignal);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Next(Value: TTagged);
    procedure Error(Value: TTagged);
    procedure Complete;
    procedure AddTeardown(Callback: TTagged);
    procedure AddObserver(Observer: TObserver; ASignal: TAbortSignal);
    procedure EventComes(Listener: TEventListener; Event: TEvent);
  end;

  { A source of values that does nothing until somebody subscribes. Kind says where its values come from: from a
    function of a script, from another observable that it changes in some way, from events, or from something that can
    be iterated. }
  TObservable = class(TScriptWrappable)
  private
    FSubscriber: TSubscriber;
    procedure Begin_(Subscriber: TSubscriber);
  public
    Realm: TRealm;
    Kind: TOperator;
    { what it is made from. Other: the one that ends takeUntil }
    Source, Other: TObservable;
    { the function of a script; or the promise or the iterable }
    Callback: TTagged;
    Callbacks: TObserverCallbacks;
    Count: Double;
    { of an event target }
    Target: TEventTarget;
    EventType: UnicodeString;
    Capture, HasPassive, Passive: Boolean;
    constructor Create(ARealm: TRealm; AKind: TOperator; ACallback: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { ASignal may be nil }
    procedure Subscribe(Observer: TObserver; ASignal: TAbortSignal);
  end;

procedure RegisterObservables;

implementation

uses
  v8.execution, v8.isolate, v8.js_objects, v8.object_, v8.promise, v8.roots, blink.idl, blink.local_frame;

type
  { What subscribe() was given: up to three functions of a script. }
  TScriptObserver = class(TObserver)
  public
    Realm: TRealm;
    Callbacks: TObserverCallbacks;
    procedure Trace(Visitor: TVisitor); override;
    procedure Next(Value: TTagged); override;
    procedure Error(Value: TTagged); override;
    procedure Complete; override;
  end;

  { Listens to the source of an operator such as map, and hands on to Outer what that makes of the values. }
  TOperatorObserver = class(TObserver)
  public
    Kind: TOperator;
    Callback: TTagged;
    Index, Count: Double;
    { of flatMap and switchMap }
    Queue: array of TTagged;
    HasInner, IsSourceDone: Boolean;
    Inner: TAbortController;
    procedure Trace(Visitor: TVisitor); override;
    procedure Next(Value: TTagged); override;
    procedure Error(Value: TTagged); override;
    procedure Complete; override;
    procedure MapNext(Value: TTagged);
    procedure InnerIsDone;
  end;

  { of flatMap and switchMap: those of one of the mapped }
  TInnerObserver = class(TObserver)
  public
    Owner: TOperatorObserver;
    procedure Trace(Visitor: TVisitor); override;
    procedure Complete; override;
  end;

  { of takeUntil: any value is the end }
  TNotifierObserver = class(TObserver)
  public
    procedure Next(Value: TTagged); override;
    procedure Error(Value: TTagged); override;
    procedure Complete; override;
  end;

  { Of inspect: calls functions of a script on the way, and hands on everything unchanged. }
  TInspectObserver = class(TObserver)
  public
    Callbacks: TObserverCallbacks;
    procedure Trace(Visitor: TVisitor); override;
    procedure Next(Value: TTagged); override;
    procedure Error(Value: TTagged); override;
    procedure Complete; override;
    procedure Aborted(Signal: TAbortSignal);
  end;

  { Of those methods that give a promise, such as toArray and first. The values end here. }
  TPromiseObserver = class(TObserver)
  public
    Kind: TConsumer;
    Realm: TRealm;
    Promise, Callback: TTagged;
    Controller: TAbortController;
    Signal: TAbortSignal;
    Index: Double;
    { the accumulator, the last one, or an array }
    Value_: TTagged;
    HasValue: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Next(Value: TTagged); override;
    procedure Error(Value: TTagged); override;
    procedure Complete; override;
    procedure Settle(Value: TTagged; IsRejected: Boolean);
    procedure SignalAborts(ASignal: TAbortSignal);
  end;

var
  SettledReaction, ClosedReaction: LongInt;

{ --- help --- }

{ Pages that are gone run no scripts any more. }
function IsAlive(Realm: TRealm): Boolean; inline;
begin
  Result := WindowOfRealm(Realm).IsShown;
end;

{ Tells the page of an error that nobody has taken. }
procedure Report(Realm: TRealm; Value: TTagged);
begin
  if not IsAlive(Realm) or not Assigned(ReportException) then
    Exit;
  CaughtException := Value;
  ReportException(Realm);
end;

{ False if it threw: Value is then what }
function Invoke(Realm: TRealm; Callback: TTagged; const Args: array of TTagged; out Value: TTagged): Boolean;
begin
  Result := CallScript(Realm, Callback, UndefinedValue, Args, Value);
  if not Result then
    Value := CaughtException;
end;

{ whoever gave it is told if it throws }
procedure Tell(Realm: TRealm; Callback: TTagged; const Args: array of TTagged);
begin
  if IsAlive(Realm) then
    CallAndReport(Realm, Callback, UndefinedValue, Args);
end;

procedure TraceCallbacks(const C: TObserverCallbacks; Visitor: TVisitor);
begin
  Visitor.TraceValue(C.Next);
  Visitor.TraceValue(C.Error);
  Visitor.TraceValue(C.Complete);
  Visitor.TraceValue(C.Subscribe);
  Visitor.TraceValue(C.Abort);
end;

{ Anything that can be read as a row of values. The order in which the possibilities are tried is that of the standard.
  }
function ObservableFrom(Realm: TRealm; Value: TTagged; out Error: TTagged): TObservable;
var
  Made: TObservable;

  { A method that is there but cannot be called is an error, and not a reason to try the next possibility. }
  function Has(Symbol: TTagged; const Message: UnicodeString): Boolean;
  var
    Method: TTagged;
  begin
    Method := GetProperty(Value, Symbol);
    Result := not IsNullOrUndefined(Method);
    if Result and not IsCallable(Method) then
      Throw(NewTypeError(Message));
  end;

  procedure Convert;
  begin
    if IsReceiver(Value) then
    begin
      if Has(Sym[yAsyncIterator], '@@asyncIterator must be a callable.') then
        Made := TObservable.Create(Realm, TOperator.kAsyncIterable, Value)
      else if Has(Sym[yIterator], '@@iterator must be a callable.') then
        Made := TObservable.Create(Realm, TOperator.kIterable, Value)
      else if IsPromise(Value) then
        Made := TObservable.Create(Realm, TOperator.kPromise, Value);
    end;
    if Made = nil then
      Throw(NewTypeError('Cannot convert value to an Observable. Input value must be an Observable, async iterable, ' +
        'iterable, or Promise.'));
  end;

begin
  Error := UndefinedValue;
  if Unwrap(Value) is TObservable then
    Exit(TObservable(Unwrap(Value)));
  Made := nil;
  if not RunInRealm(Realm, Convert) then
  begin
    Made := nil;
    Error := CaughtException;
  end;
  Result := Made;
end;

{ --- observers --- }

constructor TObserver.Create(AOuter: TSubscriber);
begin
  Outer := AOuter;
end;

procedure TObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Outer);
end;

procedure TObserver.Next(Value: TTagged);
begin
  Outer.Next(Value);
end;

procedure TObserver.Error(Value: TTagged);
begin
  Outer.Error(Value);
end;

procedure TObserver.Complete;
begin
  Outer.Complete;
end;

procedure TScriptObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  TraceCallbacks(Callbacks, Visitor);
end;

procedure TScriptObserver.Next(Value: TTagged);
begin
  if Callbacks.Next <> 0 then
    Tell(Realm, Callbacks.Next, [Value]);
end;

{ Without a function for errors the page is told. }
procedure TScriptObserver.Error(Value: TTagged);
begin
  if Callbacks.Error <> 0 then
    Tell(Realm, Callbacks.Error, [Value])
  else
    Report(Realm, Value);
end;

procedure TScriptObserver.Complete;
begin
  if Callbacks.Complete <> 0 then
    Tell(Realm, Callbacks.Complete, []);
end;

procedure TNotifierObserver.Next(Value: TTagged);
begin
  Outer.Complete;
end;

procedure TNotifierObserver.Error(Value: TTagged);
begin
  Outer.Complete;
end;

procedure TNotifierObserver.Complete;
begin
end;

procedure TOperatorObserver.Trace(Visitor: TVisitor);
var
  V: TTagged;
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Callback);
  Visitor.Trace(Inner);
  for V in Queue do
    Visitor.TraceValue(V);
end;

{ What each operator does with a value. }
procedure TOperatorObserver.Next(Value: TTagged);
var
  Mapped: TTagged;
begin
  case Kind of
    TOperator.kMap, TOperator.kFilter:
      begin
        if not IsAlive(Outer.Realm) then
          Exit;
        Index := Index + 1;
        if not Invoke(Outer.Realm, Callback, [Value, NewNumber(Index - 1)], Mapped) then
          Outer.Error(Mapped)
        else if Kind = TOperator.kMap then
          Outer.Next(Mapped)
        else if ToBoolean(Mapped) then
          Outer.Next(Value);
      end;
    { After the last one that is wanted the source is told to stop. }
    TOperator.kTake:
      begin
        Outer.Next(Value);
        Count := Count - 1;
        if Count = 0 then
          Outer.Complete;
      end;
    TOperator.kDrop:
      if Count > 0 then
        Count := Count - 1
      else
        Outer.Next(Value);
    { One after the other: values that come while the observable of an earlier one still runs have to wait. }
    TOperator.kFlatMap:
      if HasInner then
      begin
        SetLength(Queue, Length(Queue) + 1);
        Queue[High(Queue)] := Value;
      end
      else
      begin
        HasInner := True;
        MapNext(Value);
      end;
    { The newest one counts: the observable of the last value is stopped. }
    TOperator.kSwitchMap:
      begin
        if Inner <> nil then
          Inner.Signal.Abort(UndefinedValue);
        Inner := TAbortController.Create(Outer.Realm);
        MapNext(Value);
      end;
  else
    Outer.Next(Value);
  end;
end;

{ Turns a value into an observable and subscribes to it. Its values go to Outer. }
procedure TOperatorObserver.MapNext(Value: TTagged);
var
  Mapped, Why: TTagged;
  Observable: TObservable;
  Observer: TInnerObserver;
  Signal: TAbortSignal;
begin
  if not IsAlive(Outer.Realm) then
    Exit;
  Index := Index + 1;
  if not Invoke(Outer.Realm, Callback, [Value, NewNumber(Index - 1)], Mapped) then
  begin
    Outer.Error(Mapped);
    Exit;
  end;
  Observable := ObservableFrom(Outer.Realm, Mapped, Why);
  if Observable = nil then
  begin
    Outer.Error(Why);
    Exit;
  end;
  Signal := Outer.Signal;
  if Inner <> nil then
    Signal := AnySignal(Outer.Realm, [Outer.Signal, Inner.Signal]);
  Observer := TInnerObserver.Create(Outer);
  Observer.Owner := Self;
  Observable.Subscribe(Observer, Signal);
end;

{ The observable of one value has ended. With flatMap it is the turn of the next that waits. }
procedure TOperatorObserver.InnerIsDone;
var
  Value: TTagged;
begin
  if Kind = TOperator.kSwitchMap then
  begin
    Inner := nil;
    if IsSourceDone then
      Outer.Complete;
    Exit;
  end;
  if Queue <> nil then
  begin
    Value := Queue[0];
    Delete(Queue, 0, 1);
    MapNext(Value);
    Exit;
  end;
  HasInner := False;
  if IsSourceDone then
    Outer.Complete;
end;

{ Only catch does something here: it goes on with the observable that its function gives. }
procedure TOperatorObserver.Error(Value: TTagged);
var
  Mapped, Why: TTagged;
  Observable: TObservable;
begin
  if Kind <> TOperator.kCatch then
  begin
    Outer.Error(Value);
    Exit;
  end;
  if not IsAlive(Outer.Realm) then
    Exit;
  if not Invoke(Outer.Realm, Callback, [Value], Mapped) then
  begin
    Outer.Error(Mapped);
    Exit;
  end;
  Observable := ObservableFrom(Outer.Realm, Mapped, Why);
  if Observable = nil then
    Outer.Error(Why)
  else
    Observable.Subscribe(TObserver.Create(Outer), Outer.Signal);
end;

{ The end is only handed on when no inner observable runs any more. }
procedure TOperatorObserver.Complete;
begin
  IsSourceDone := True;
  if not HasInner and (Inner = nil) then
    Outer.Complete;
end;

procedure TInnerObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Owner);
end;

{ The end of one of them is not the end of all. }
procedure TInnerObserver.Complete;
begin
  Owner.InnerIsDone;
end;

procedure TInspectObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceCallbacks(Callbacks, Visitor);
end;

{ Only if the one who listens has stopped, and not when the source has ended. }
procedure TInspectObserver.Aborted(Signal: TAbortSignal);
begin
  Tell(Outer.Realm, Callbacks.Abort, [Signal.Reason]);
end;

{ A function that throws ends it all. }
procedure TInspectObserver.Next(Value: TTagged);
var
  Answer: TTagged;
begin
  if Callbacks.Next <> 0 then
  begin
    if not IsAlive(Outer.Realm) then
      Exit;
    if not Invoke(Outer.Realm, Callbacks.Next, [Value], Answer) then
    begin
      Outer.Signal.RemoveAlgorithms(Self);
      Outer.Error(Answer);
    end;
  end;
  Outer.Next(Value);
end;

procedure TInspectObserver.Error(Value: TTagged);
var
  Answer: TTagged;
begin
  Outer.Signal.RemoveAlgorithms(Self);
  if Callbacks.Error <> 0 then
  begin
    if not IsAlive(Outer.Realm) then
      Exit;
    if not Invoke(Outer.Realm, Callbacks.Error, [Value], Answer) then
    begin
      Outer.Error(Answer);
      Exit;
    end;
  end;
  Outer.Error(Value);
end;

procedure TInspectObserver.Complete;
var
  Answer: TTagged;
begin
  Outer.Signal.RemoveAlgorithms(Self);
  if Callbacks.Complete <> 0 then
  begin
    if not IsAlive(Outer.Realm) then
      Exit;
    if not Invoke(Outer.Realm, Callbacks.Complete, [], Answer) then
    begin
      Outer.Error(Answer);
      Exit;
    end;
  end;
  Outer.Complete;
end;

procedure TPromiseObserver.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.Trace(Controller);
  Visitor.Trace(Signal);
  Visitor.TraceValue(Promise);
  Visitor.TraceValue(Callback);
  Visitor.TraceValue(Value_);
end;

{ The promise can only be settled once; later calls do nothing. }
procedure TPromiseObserver.Settle(Value: TTagged; IsRejected: Boolean);

  procedure Run;
  begin
    if PromiseState(Promise) <> TPromiseState.kPending then
      Exit;
    if IsRejected then
      RejectPromise(Promise, Value)
    else
      ResolvePromise(Promise, Value);
  end;

begin
  if Signal <> nil then
    Signal.RemoveAlgorithms(Self);
  RunInRealm(Realm, Run);
end;

procedure TPromiseObserver.SignalAborts(ASignal: TAbortSignal);
begin
  Settle(ASignal.Reason, True);
end;

{ Takes a value. As soon as the answer is clear, the source is stopped through Controller. }
procedure TPromiseObserver.Next(Value: TTagged);
var
  Answer: TTagged;
  IsCalled: Boolean;

  procedure Keep;
  begin
    ArrayPush(Value_, Value);
  end;

begin
  case Kind of
    TConsumer.kToArray:
      begin
        RunInRealm(Realm, Keep);
        Exit;
      end;
    TConsumer.kLast:
      begin
        Value_ := Value;
        HasValue := True;
        Exit;
      end;
    TConsumer.kFirst:
      begin
        Settle(Value, False);
        Controller.Signal.Abort(UndefinedValue);
        Exit;
      end;
  end;
  Index := Index + 1;
  { Without a value to begin with, reduce takes the first one for that. }
  if (Kind = TConsumer.kReduce) and not HasValue then
  begin
    Value_ := Value;
    HasValue := True;
    Exit;
  end;
  if not IsAlive(Realm) then
    Exit;
  if Kind = TConsumer.kReduce then
    IsCalled := Invoke(Realm, Callback, [Value_, Value, NewNumber(Index - 1)], Answer)
  else
    IsCalled := Invoke(Realm, Callback, [Value, NewNumber(Index - 1)], Answer);
  if not IsCalled then
  begin
    Settle(Answer, True);
    Controller.Signal.Abort(Answer);
    Exit;
  end;
  case Kind of
    TConsumer.kReduce:
      begin
        Value_ := Answer;
        Exit;
      end;
    TConsumer.kForEach:
      Exit;
    TConsumer.kEvery:
      if ToBoolean(Answer) then
        Exit
      else
        Settle(FalseValue, False);
  else
    if not ToBoolean(Answer) then
      Exit;
    if Kind = TConsumer.kSome then
      Settle(TrueValue, False)
    else
      Settle(Value, False);
  end;
  Controller.Signal.Abort(UndefinedValue);
end;

procedure TPromiseObserver.Error(Value: TTagged);
begin
  Settle(Value, True);
end;

{ The source has ended without an answer before. What that means depends on the question: nothing was found, all have
  passed, or there were no values, which is an error. }
procedure TPromiseObserver.Complete;
var
  Error_: TTagged;

  procedure Make;
  begin
    if Kind = TConsumer.kReduce then
      Error_ := NewTypeError('Reduce of empty array with no initial value')
    else
      Error_ := NewRangeError('No values in Observable');
  end;

begin
  case Kind of
    TConsumer.kToArray:
      Settle(Value_, False);
    TConsumer.kForEach, TConsumer.kFind:
      Settle(UndefinedValue, False);
    TConsumer.kSome:
      Settle(FalseValue, False);
    TConsumer.kEvery:
      Settle(TrueValue, False);
  else
    if HasValue then
      Settle(Value_, False)
    else
    begin
      Error_ := UndefinedValue;
      RunInRealm(Realm, Make);
      Settle(Error_, True);
    end;
  end;
end;

{ --- values of iterators and promises --- }

procedure TRunner.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Outer);
  Visitor.TraceValue(Iterator.Iterator);
  Visitor.TraceValue(Iterator.Next);
end;

{ a promise that nobody waits for tells the page }
procedure RejectForNobody(Realm: TRealm; Error: TTagged);

  procedure Run;
  begin
    RejectPromise(NewPromise, Error);
  end;

begin
  RunInRealm(Realm, Run);
end;

{ What an asynchronous iterator has answered to return(). Nobody can use it, but it has to be an object. }
procedure IteratorIsClosed(Target, Value: TTagged; IsRejected: Boolean);
var
  Realm: TRealm;

  procedure Run;
  begin
    Throw(NewTypeError('Expected return() Promise to resolve to an Object.'));
  end;

begin
  Realm := TSubscriber(Unwrap(Target)).Realm;
  if IsRejected then
    RejectForNobody(Realm, Value)
  else if not IsReceiver(Value) and not RunInRealm(Realm, Run) then
    RejectForNobody(Realm, CaughtException);
end;

{ Whoever listens has stopped early. The iterator is told with return(), so that it can clean up. }
procedure TRunner.Stop(Signal: TAbortSignal);

  procedure Run;
  var
    Method, Answer: TTagged;
  begin
    Method := GetMethod(Iterator.Iterator, KeyOfName(Str[sReturn]));
    if Method = UndefinedValue then
      Exit;
    Answer := Call(Method, Iterator.Iterator, Signal.Reason);
    if Outer.Runner <> nil then
      Await(Answer, ClosedReaction, Outer.Realm.Wrap(Outer))
    else if not IsReceiver(Answer) then
      Throw(NewTypeError('Expected return() to return an Object.'));
  end;

begin
  if RunInRealm(Outer.Realm, Run) then
    Exit;
  if Outer.Runner <> nil then
    RejectForNobody(Outer.Realm, CaughtException)
  else
    Report(Outer.Realm, CaughtException);
end;

{ Of an ordinary iterable all values come at once, unless somebody stops in between. }
procedure TRunner.RunAll(Iterable: TTagged);
var
  Value: TTagged;
  IsThere: Boolean;

  procedure Open;
  begin
    Iterator := GetIteratorRecord(Iterable);
  end;

  procedure Step;
  begin
    IsThere := IteratorStep(Iterator, Value);
  end;

begin
  if not RunInRealm(Outer.Realm, Open) then
  begin
    Outer.Error(CaughtException);
    Exit;
  end;
  if Outer.Signal.IsAborted then
    Exit;
  Outer.Signal.AddAlgorithm(Self, Stop);
  repeat
    IsThere := False;
    if not RunInRealm(Outer.Realm, Step) then
    begin
      Outer.Signal.RemoveAlgorithms(Self);
      Outer.Error(CaughtException);
      Exit;
    end;
    if not IsThere then
      Break;
    Outer.Next(Value);
  until Outer.Signal.IsAborted;
  Outer.Signal.RemoveAlgorithms(Self);
  Outer.Complete;
end;

{ Of an asynchronous one the next value is only asked for when the last one has come. }
procedure TRunner.Start(Iterable: TTagged);

  procedure Open;
  var
    Method: TTagged;
  begin
    Method := GetProperty(Iterable, Sym[yAsyncIterator]);
    if not IsCallable(Method) then
      Throw(NewTypeError('Object must be iterable'));
    Iterator := GetIteratorRecord(Iterable, Method);
  end;

begin
  if not RunInRealm(Outer.Realm, Open) then
  begin
    Outer.Error(CaughtException);
    Exit;
  end;
  if Outer.Signal.IsAborted then
    Exit;
  Outer.Signal.AddAlgorithm(Self, Stop);
  GetNext;
end;

{ Asks for the next value, and waits for its promise. }
procedure TRunner.GetNext;

  procedure Step;
  begin
    Await(Call(Iterator.Next, Iterator.Iterator), SettledReaction, Outer.Realm.Wrap(Outer));
  end;

  { An error of next() itself takes the same way as a promise that is rejected, so that it comes at the same time. }
  procedure Fail;
  var
    Promise: TTagged;
  begin
    Promise := NewPromise;
    RejectPromise(Promise, CaughtException);
    Await(Promise, SettledReaction, Outer.Realm.Wrap(Outer));
  end;

begin
  if Outer.Signal.IsAborted then
    Exit;
  if not RunInRealm(Outer.Realm, Step) then
    RunInRealm(Outer.Realm, Fail);
end;

{ Step is what next() has promised: an object with done and value. }
procedure TRunner.Settled(Step: TTagged; IsRejected: Boolean);
var
  Value: TTagged;
  IsDone: Boolean;

  procedure Look;
  begin
    if not IsReceiver(Step) then
      Throw(NewTypeError('Expected next() Promise to resolve to an Object'));
    IsDone := ToBoolean(GetProperty(Step, Str[sDone]));
    if not IsDone then
      Value := GetProperty(Step, Str[sValue]);
  end;

begin
  IsDone := False;
  Value := UndefinedValue;
  if IsRejected then
    Value := Step
  else if not RunInRealm(Outer.Realm, Look) then
  begin
    IsRejected := True;
    Value := CaughtException;
  end;
  if IsRejected or IsDone then
    Outer.Signal.RemoveAlgorithms(Self);
  if IsRejected then
    Outer.Error(Value)
  else if IsDone then
    Outer.Complete
  else
  begin
    Outer.Next(Value);
    GetNext;
  end;
end;

{ For both kinds of waiting. A promise as source gives one value, and then the end. }
procedure PromiseSettled(Target, Value: TTagged; IsRejected: Boolean);
var
  S: TSubscriber;
begin
  S := TSubscriber(Unwrap(Target));
  if S.Runner <> nil then
    S.Runner.Settled(Value, IsRejected)
  else if IsRejected then
    S.Error(Value)
  else
  begin
    S.Next(Value);
    S.Complete;
  end;
end;

{ --- subscribers --- }

procedure TConsumerWatch.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Subscriber);
  Visitor.Trace(Observer);
  Visitor.Trace(Signal);
end;

{ One of those who listen has had enough. If it was the last one, the source is stopped too. }
procedure TConsumerWatch.SignalAborts(ASignal: TAbortSignal);
var
  I: LongInt;
begin
  if not Subscriber.IsActive then
    Exit;
  for I := 0 to High(Subscriber.FWatches) do
    if Subscriber.FWatches[I] = Self then
    begin
      Delete(Subscriber.FWatches, I, 1);
      Break;
    end;
  for I := 0 to High(Subscriber.FObservers) do
    if Subscriber.FObservers[I] = Observer then
    begin
      Delete(Subscriber.FObservers, I, 1);
      Break;
    end;
  if Subscriber.FObservers = nil then
    Subscriber.Close(ASignal.Reason);
end;

{ Signal is what the source looks at to see if anybody still listens. }
constructor TSubscriber.Create(ARealm: TRealm; Observer: TObserver; ASignal: TAbortSignal);
begin
  Realm := ARealm;
  Signal := TAbortSignal.Create(Realm);
  IsActive := True;
  if (ASignal <> nil) and ASignal.IsAborted then
    Close(ASignal.Reason)
  else
    AddObserver(Observer, ASignal);
end;

procedure TSubscriber.Trace(Visitor: TVisitor);
var
  O: TObserver;
  W: TConsumerWatch;
  V: TTagged;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.Trace(Signal);
  Visitor.Trace(Runner);
  for O in FObservers do
    Visitor.Trace(O);
  for W in FWatches do
    Visitor.Trace(W);
  for V in FTeardowns do
    Visitor.TraceValue(V);
end;

function TSubscriber.IdlInterface: LongInt;
begin
  Result := iSubscriber;
end;

{ Remembers which observer goes with which signal. }
procedure TSubscriber.Watch(Observer: TObserver; Signal: TAbortSignal);
var
  W: TConsumerWatch;
begin
  W := TConsumerWatch.Create;
  W.Subscriber := Self;
  W.Observer := Observer;
  W.Signal := Signal;
  SetLength(FWatches, Length(FWatches) + 1);
  FWatches[High(FWatches)] := W;
  Signal.AddAlgorithm(W, W.SignalAborts);
end;

procedure TSubscriber.AddObserver(Observer: TObserver; ASignal: TAbortSignal);
begin
  if (ASignal <> nil) and ASignal.IsAborted then
    Exit;
  SetLength(FObservers, Length(FObservers) + 1);
  FObservers[High(FObservers)] := Observer;
  if ASignal <> nil then
    Watch(Observer, ASignal);
end;

{ The end, whatever the reason: the signal is aborted, and the functions given to addTeardown are called, the last one
  first. }
procedure TSubscriber.Close(Reason: TTagged);
var
  Teardowns: array of TTagged;
  I: LongInt;
begin
  if not IsActive then
    Exit;
  for I := 0 to High(FWatches) do
    FWatches[I].Signal.RemoveAlgorithms(FWatches[I]);
  FWatches := nil;
  IsActive := False;
  Signal.Abort(Reason);
  Teardowns := FTeardowns;
  for I := High(Teardowns) downto 0 do
    Tell(Realm, Teardowns[I], []);
  FTeardowns := nil;
end;

{ Works on a copy, since those who listen can go while they are told. }
procedure TSubscriber.Next(Value: TTagged);
var
  List: array of TObserver;
  O: TObserver;
begin
  if not IsActive then
    Exit;
  List := Copy(FObservers);
  for O in List do
    O.Next(Value);
end;

{ An error after the end cannot be handed on, but must not get lost either. }
procedure TSubscriber.Error(Value: TTagged);
var
  List: array of TObserver;
  O: TObserver;
begin
  if not IsActive then
  begin
    Report(Realm, Value);
    Exit;
  end;
  Close(Value);
  List := Copy(FObservers);
  for O in List do
    O.Error(Value);
end;

procedure TSubscriber.Complete;
var
  List: array of TObserver;
  O: TObserver;
begin
  if not IsActive then
    Exit;
  Close(0);
  List := Copy(FObservers);
  for O in List do
    O.Complete;
end;

{ After the end the function is called at once. }
procedure TSubscriber.AddTeardown(Callback: TTagged);
begin
  if IsActive then
  begin
    SetLength(FTeardowns, Length(FTeardowns) + 1);
    FTeardowns[High(FTeardowns)] := Callback;
  end
  else
    Tell(Realm, Callback, []);
end;

{ For when(): each event is a value. }
procedure TSubscriber.EventComes(Listener: TEventListener; Event: TEvent);
begin
  Next(Realm.Wrap(Event));
end;

{ --- observables --- }

constructor TObservable.Create(ARealm: TRealm; AKind: TOperator; ACallback: TTagged);
begin
  Realm := ARealm;
  Kind := AKind;
  Callback := ACallback;
end;

procedure TObservable.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.Trace(FSubscriber);
  Visitor.Trace(Source);
  Visitor.Trace(Other);
  Visitor.Trace(Target);
  Visitor.TraceValue(Callback);
  TraceCallbacks(Callbacks, Visitor);
end;

function TObservable.IdlInterface: LongInt;
begin
  Result := iObservable;
end;

{ The first one starts the source; others just join in. }
procedure TObservable.Subscribe(Observer: TObserver; ASignal: TAbortSignal);
begin
  if not IsAlive(Realm) then
    Exit;
  if (FSubscriber <> nil) and FSubscriber.IsActive then
  begin
    FSubscriber.AddObserver(Observer, ASignal);
    Exit;
  end;
  FSubscriber := TSubscriber.Create(Realm, Observer, ASignal);
  Begin_(FSubscriber);
end;

{ Starts the source, according to its kind. }
procedure TObservable.Begin_(Subscriber: TSubscriber);
var
  Answer: TTagged;
  O: TOperatorObserver;
  I: TInspectObserver;
  R: TRunner;

  procedure Wait;
  begin
    Await(Callback, SettledReaction, Realm.Wrap(Subscriber));
  end;

begin
  case Kind of
    { The function of the script gets the subscriber and does with it what it wants. }
    TOperator.kNone:
      if not Invoke(Realm, Callback, [Realm.Wrap(Subscriber)], Answer) then
        Subscriber.Error(Answer);
    TOperator.kEvents:
      if not Subscriber.Signal.IsAborted then
        Target.ListenUntil(Subscriber.Signal, EventType, Subscriber.EventComes, Capture, HasPassive, Passive);
    TOperator.kPromise:
      RunInRealm(Realm, Wait);
    TOperator.kIterable, TOperator.kAsyncIterable:
      if not Subscriber.Signal.IsAborted then
      begin
        R := TRunner.Create;
        R.Outer := Subscriber;
        if Kind = TOperator.kIterable then
          R.RunAll(Callback)
        else
        begin
          Subscriber.Runner := R;
          R.Start(Callback);
        end;
      end;
    { Its function subscribe is called before the source starts. }
    TOperator.kInspect:
      begin
        if Callbacks.Subscribe <> 0 then
        begin
          if not Invoke(Realm, Callbacks.Subscribe, [], Answer) then
          begin
            Subscriber.Error(Answer);
            Exit;
          end;
        end;
        I := TInspectObserver.Create(Subscriber);
        I.Callbacks := Callbacks;
        if Callbacks.Abort <> 0 then
          Subscriber.Signal.AddAlgorithm(I, I.Aborted);
        Source.Subscribe(I, Subscriber.Signal);
      end;
  else
    { All other operators subscribe to their source. }
    if (Kind = TOperator.kTake) and (Count = 0) then
    begin
      Subscriber.Complete;
      Exit;
    end;
    if Kind = TOperator.kFinally then
      Subscriber.AddTeardown(Callback);
    { First to the one that ends it. That may be over before the source has started. }
    if Kind = TOperator.kTakeUntil then
    begin
      Other.Subscribe(TNotifierObserver.Create(Subscriber), Subscriber.Signal);
      if not Subscriber.IsActive then
        Exit;
    end;
    O := TOperatorObserver.Create(Subscriber);
    O.Kind := Kind;
    O.Callback := Callback;
    O.Count := Count;
    Source.Subscribe(O, Subscriber.Signal);
  end;
end;

{ --- members --- }

function This(C: TCall): TObservable; inline;
begin
  Result := TObservable(C.This);
end;

{ of an argument that is a function or a dictionary of functions }
function CallbacksOf(C: TCall; Index: LongInt): TObserverCallbacks;

  function Get(Name: PAnsiChar): TTagged;
  begin
    Result := 0;
    if C.Args[Index].Field(Name) <> nil then
      Result := C.Args[Index].Field(Name).Value;
  end;

begin
  FillChar(Result, SizeOf(Result), 0);
  if not C.Has(Index) then
    Exit;
  if C.Args[Index].Kind <> TIdlKind.kDictionary then
  begin
    Result.Next := C.Value(Index);
    Exit;
  end;
  Result.Next := Get('next');
  Result.Error := Get('error');
  Result.Complete := Get('complete');
  Result.Subscribe := Get('subscribe');
  Result.Abort := Get('abort');
end;

{ The field signal of an argument with options, or nil. }
function SignalOf(C: TCall; Index: LongInt): TAbortSignal;
begin
  Result := nil;
  if C.Has(Index) then
    Result := TAbortSignal(C.Args[Index].FieldObj('signal'));
end;

procedure NewObservable(C: TCall);
begin
  C.Return(TObservable.Create(C.Realm, TOperator.kNone, C.Value(0)));
end;

procedure DoSubscribe(C: TCall);
var
  O: TScriptObserver;
begin
  O := TScriptObserver.Create(nil);
  O.Realm := This(C).Realm;
  O.Callbacks := CallbacksOf(C, 0);
  This(C).Subscribe(O, SignalOf(C, 1));
end;

procedure DoFrom(C: TCall);
var
  O: TObservable;
  Why: TTagged;
begin
  O := ObservableFrom(C.Realm, C.Value(0), Why);
  if O = nil then
    C.ThrowValue(Why)
  else
    C.Return(O);
end;

{ All operators only make a new observable that remembers what to do. Nothing runs yet. }
procedure DoOperator(C: TCall);
var
  O: TObservable;
begin
  O := TObservable.Create(C.Realm, TOperator.kNone, 0);
  O.Source := This(C);
  case C.Member.Code of
    Observable_takeUntil: O.Kind := TOperator.kTakeUntil;
    Observable_map: O.Kind := TOperator.kMap;
    Observable_filter: O.Kind := TOperator.kFilter;
    Observable_take: O.Kind := TOperator.kTake;
    Observable_drop: O.Kind := TOperator.kDrop;
    Observable_flatMap: O.Kind := TOperator.kFlatMap;
    Observable_switchMap: O.Kind := TOperator.kSwitchMap;
    Observable_inspect: O.Kind := TOperator.kInspect;
    Observable_catch: O.Kind := TOperator.kCatch;
    Observable_finally: O.Kind := TOperator.kFinally;
  end;
  case O.Kind of
    TOperator.kTakeUntil: O.Other := TObservable(C.Obj(0));
    TOperator.kTake, TOperator.kDrop: O.Count := C.Number(0);
    TOperator.kInspect: O.Callbacks := CallbacksOf(C, 0);
  else
    O.Callback := C.Value(0);
  end;
  C.Return(O);
end;

{ target.when("click"): events as an observable. }
procedure DoWhen(C: TCall);
var
  O: TObservable;
begin
  O := TObservable.Create(C.Realm, TOperator.kEvents, 0);
  O.Target := TEventTarget(C.This);
  O.EventType := C.Text(0);
  if C.Has(1) then
  begin
    O.Capture := C.Args[1].FieldFlag('capture');
    O.HasPassive := C.Args[1].Field('passive') <> nil;
    O.Passive := C.Args[1].FieldFlag('passive');
  end;
  C.Return(O);
end;

{ All methods that give a promise. They subscribe at once. }
procedure DoConsume(C: TCall);
var
  O: TPromiseObserver;
  Given: TAbortSignal;

  procedure Make;
  begin
    O.Promise := NewPromise;
    if O.Kind = TConsumer.kToArray then
      O.Value_ := NewArray([]);
  end;

begin
  O := TPromiseObserver.Create(nil);
  O.Realm := C.Realm;
  case C.Member.Code of
    Observable_toArray: O.Kind := TConsumer.kToArray;
    Observable_forEach: O.Kind := TConsumer.kForEach;
    Observable_first: O.Kind := TConsumer.kFirst;
    Observable_last: O.Kind := TConsumer.kLast;
    Observable_some: O.Kind := TConsumer.kSome;
    Observable_every: O.Kind := TConsumer.kEvery;
    Observable_find: O.Kind := TConsumer.kFind;
    Observable_reduce: O.Kind := TConsumer.kReduce;
  end;
  if not RunInRealm(C.Realm, Make) then
    Exit;
  case O.Kind of
    TConsumer.kToArray, TConsumer.kFirst, TConsumer.kLast:
      Given := SignalOf(C, 0);
    TConsumer.kReduce:
      begin
        Given := SignalOf(C, 2);
        O.Callback := C.Value(0);
        O.HasValue := C.Has(1);
        if O.HasValue then
          O.Value_ := C.Value(1);
      end;
  else
    Given := SignalOf(C, 1);
    O.Callback := C.Value(0);
  end;
  O.Controller := TAbortController.Create(C.Realm);
  { these never stop before the end }
  if O.Kind in [TConsumer.kToArray, TConsumer.kLast] then
    O.Signal := Given
  else
    O.Signal := AnySignal(C.Realm, [O.Controller.Signal, Given]);
  C.ReturnValue(O.Promise);
  if (O.Signal <> nil) and O.Signal.IsAborted then
  begin
    O.Settle(O.Signal.Reason, True);
    Exit;
  end;
  if O.Signal <> nil then
    O.Signal.AddAlgorithm(O, O.SignalAborts);
  This(C).Subscribe(O, O.Signal);
end;

procedure SubscriberActive(C: TCall); begin C.ReturnFlag(TSubscriber(C.This).IsActive); end;
procedure SubscriberSignal(C: TCall); begin C.Return(TSubscriber(C.This).Signal); end;
procedure SubscriberNext(C: TCall); begin TSubscriber(C.This).Next(C.Value(0)); end;
procedure SubscriberError(C: TCall); begin TSubscriber(C.This).Error(C.Value(0)); end;
procedure SubscriberComplete(C: TCall); begin TSubscriber(C.This).Complete; end;
procedure SubscriberTeardown(C: TCall); begin TSubscriber(C.This).AddTeardown(C.Value(0)); end;

procedure RegisterObservables;
const
  kOperators: array[0..9] of LongInt = (Observable_takeUntil, Observable_map, Observable_filter, Observable_take,
    Observable_drop, Observable_flatMap, Observable_switchMap, Observable_inspect, Observable_catch,
      Observable_finally);
  kConsumers: array[0..7] of LongInt = (Observable_toArray, Observable_forEach, Observable_first, Observable_last,
    Observable_some, Observable_every, Observable_find, Observable_reduce);
var
  Code: LongInt;
begin
  SettledReaction := RegisterReaction(PromiseSettled);
  ClosedReaction := RegisterReaction(IteratorIsClosed);
  Method(Observable_constructor, NewObservable);
  Method(Observable_subscribe, DoSubscribe);
  Method(Observable_from, DoFrom);
  for Code in kOperators do
    Method(Code, DoOperator);
  for Code in kConsumers do
    Method(Code, DoConsume);
  Method(EventTarget_when, DoWhen);
  Getter(Subscriber_active, SubscriberActive);
  Getter(Subscriber_signal, SubscriberSignal);
  Method(Subscriber_next, SubscriberNext);
  Method(Subscriber_error, SubscriberError);
  Method(Subscriber_complete, SubscriberComplete);
  Method(Subscriber_addTeardown, SubscriberTeardown);
end;

end.
