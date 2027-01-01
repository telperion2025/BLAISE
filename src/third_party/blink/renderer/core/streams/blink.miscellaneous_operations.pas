{ blink.miscellaneous_operations - what all kinds of streams need: waiting for promises, calling the functions of a
  script that stand behind a stream, sizes of chunks, and a queue. After core/streams/miscellaneous_operations.cc,
  stream_algorithms.h and queue_with_sizes.cc of Blink, Chromium 150.0.7871.323. Copyright 2019 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The rules for streams are in the Streams standard, https://streams.spec.whatwg.org/. It describes them as JavaScript
  that works with promises. Here the same steps are methods. Where the standard says "upon fulfillment of a promise", a
  stream calls After, and its method Settled goes on when the promise is settled. A promise is a plain value of V8.

  What is different here: Chromium has a class for each function that waits for a promise and for each algorithm of a
  stream. Here one method with a number for the step does the first, and TStreamSource, TStreamSink and
  TStreamTransformer are what the algorithms of one stream have become. }
unit blink.miscellaneous_operations;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.script_wrappable, blink.v8_binding;

type
  { Whatever takes part in a stream and may have to wait for a promise. }
  TStreamObject = class(TScriptWrappable)
  public
    Realm: TRealm;
    constructor Create(ARealm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    { The object as V8 sees it, also if no script will ever get it. V8 keeps it alive while something waits. }
    function Carrier: TTagged;
    { Calls Settled when the promise is settled, always from the queue of microtasks and never at once. }
    procedure After(Promise: TTagged; Step: LongInt; Extra: TTagged); overload;
    procedure After(Promise: TTagged; Step: LongInt); overload;
    { Calls Settled from the queue of microtasks. }
    procedure Later(Step: LongInt; Extra: TTagged);
    { Value is what the promise has given, or why it was rejected. }
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); virtual;
  end;

  { Where the chunks of a ReadableStream come from. Start may throw. The other two give a promise, and the stream does
    nothing more with its source until that is settled. }
  TStreamSource = class(TGarbageCollected)
  public
    { any value; if it is a promise, the stream waits for it }
    function Start(Controller: TStreamObject): TTagged; virtual;
    function Pull(Controller: TStreamObject): TTagged; virtual;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; virtual;
  end;

  { Where the chunks of a WritableStream go. }
  TStreamSink = class(TGarbageCollected)
  public
    function Start(Controller: TStreamObject): TTagged; virtual;
    function Write(Controller: TStreamObject; Chunk: TTagged): TTagged; virtual;
    function Close(Controller: TStreamObject): TTagged; virtual;
    function Abort(Controller: TStreamObject; Reason: TTagged): TTagged; virtual;
  end;

  { What a TransformStream does with the chunks. }
  TStreamTransformer = class(TGarbageCollected)
  public
    function Start(Controller: TStreamObject): TTagged; virtual;
    function Transform(Controller: TStreamObject; Chunk: TTagged): TTagged; virtual; abstract;
    { there are no more chunks }
    function Flush(Controller: TStreamObject): TTagged; virtual;
  end;

  { The second argument of the constructors of streams: how much may wait in the queue, and how much a chunk counts. }
  TStrategy = record
    { undefined if every chunk counts 1 }
    Size: TTagged;
    HighWaterMark: TTagged;
  end;

  { Chunks that wait, each with its size. }
  TQueueWithSizes = class(TGarbageCollected)
  private
    FItems: array of record
      Value: TTagged;
      Size: Double;
    end;
    FFirst, FCount: LongInt;
  public
    { of all sizes. Sums of floating point numbers are not exact, and scripts can see that }
    Total: Double;
    procedure Trace(Visitor: TVisitor); override;
    { throws if the size is none }
    procedure Enqueue(Value: TTagged; Size: Double);
    function Dequeue: TTagged;
    function Peek: TTagged;
    procedure Reset;
    function IsEmpty: Boolean;
  end;

{ --- promises --- }

{ one of that page }
function NewPromiseIn(Realm: TRealm): TTagged;
{ one that is fulfilled with undefined }
function ResolvedPromise: TTagged;
function RejectedWith(Reason: TTagged): TTagged;
{ the value itself if it is a promise, or a promise that takes its place }
function AsPromise(Value: TTagged): TTagged;
{ fulfills it with undefined }
procedure Fulfill(Promise: TTagged);
{ nobody is told that nobody has listened }
procedure RejectSilently(Promise, Reason: TTagged);

{ --- functions of scripts --- }

{ An object of a script as the constructors want it: undefined is one without anything in it. May throw. }
function ObjectFrom(Value: TTagged): TTagged;
{ A method that is a function or undefined; anything else throws, with Shown as its name in the message. }
function MethodFrom(Obj: TTagged; Name, Shown: PAnsiChar): TTagged;
{ Calls it, and makes a promise of whatever comes: also of an exception. Undefined as method does nothing. }
function PromiseCall(Realm: TRealm; Method, This: TTagged; const Args: array of TTagged): TTagged;
{ Calls it. May throw. }
function CallOrThrow(Realm: TRealm; Method, This: TTagged; const Args: array of TTagged): TTagged;

{ --- how much may wait --- }

function StrategyFrom(Value: TTagged): TStrategy;
{ throws if size is there and no function }
procedure CheckSize(const S: TStrategy);
function HighWaterMarkOf(const S: TStrategy; Default_: Double): Double;
{ How much the chunk counts. Throws what the function throws. }
function SizeOfChunk(Realm: TRealm; Size, Chunk: TTagged): Double;

procedure InitializeStreamObjects;

implementation

uses
  Math, v8.contexts, v8.isolate, v8.js_objects, v8.map, v8.object_, v8.promise, v8.roots, v8.string_, blink.idl;

var
  SettledReaction: LongInt;

{ --- waiting --- }

constructor TStreamObject.Create(ARealm: TRealm);
begin
  Realm := ARealm;
end;

procedure TStreamObject.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
end;

{ An object without any properties for those that are no interface. It only holds the number that leads back here. }
function TStreamObject.Carrier: TTagged;
begin
  if (Wrapper = 0) and (IdlInterface < 0) then
  begin
    Wrapper := NewJSObjectFromMap(NewMap(TInstanceType.JS_API_OBJECT, SizeOf(TJSApiObject), 0, NullValue));
    PJSApiObject(At(Wrapper)).Embedded := Smi(Number);
  end;
  if Wrapper <> 0 then
    Result := Wrapper
  else
    Result := Realm.Wrap(Self);
end;

{ This does what then() of a promise does, but calls Pascal. Scripts that have replaced then() do not notice. }
procedure TStreamObject.After(Promise: TTagged; Step: LongInt; Extra: TTagged);
var
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  PerformPromiseThen(Promise, Smi(SettledReaction), Smi(SettledReaction), NewArrayOf([Carrier, Smi(Step), Extra]));
  CurrentNativeContext := Saved;
end;

procedure TStreamObject.After(Promise: TTagged; Step: LongInt);
begin
  After(Promise, Step, UndefinedValue);
end;

procedure TStreamObject.Later(Step: LongInt; Extra: TTagged);
begin
  After(ResolvedPromise, Step, Extra);
end;

procedure TStreamObject.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
end;

{ V8 calls this from its queue. }
procedure PromiseIsSettled(Target, Value: TTagged; IsRejected: Boolean);
var
  Obj: TStreamObject;
  Saved: TTagged;
begin
  Obj := TStreamObject(Unwrap(FixedArray(Target).Items[0]));
  Saved := CurrentNativeContext;
  CurrentNativeContext := Obj.Realm.Context;
  Obj.Settled(SmiValue(FixedArray(Target).Items[1]), Value, FixedArray(Target).Items[2], IsRejected);
  CurrentNativeContext := Saved;
end;

{ --- sources, sinks and transformers that do nothing --- }

function TStreamSource.Start(Controller: TStreamObject): TTagged; begin Result := UndefinedValue; end;
function TStreamSource.Pull(Controller: TStreamObject): TTagged; begin Result := ResolvedPromise; end;

function TStreamSource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Result := ResolvedPromise;
end;

function TStreamSink.Start(Controller: TStreamObject): TTagged; begin Result := UndefinedValue; end;
function TStreamSink.Close(Controller: TStreamObject): TTagged; begin Result := ResolvedPromise; end;

function TStreamSink.Write(Controller: TStreamObject; Chunk: TTagged): TTagged;
begin
  Result := ResolvedPromise;
end;

function TStreamSink.Abort(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Result := ResolvedPromise;
end;

function TStreamTransformer.Start(Controller: TStreamObject): TTagged; begin Result := UndefinedValue; end;
function TStreamTransformer.Flush(Controller: TStreamObject): TTagged; begin Result := ResolvedPromise; end;

{ --- the queue --- }

procedure TQueueWithSizes.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := FFirst to FFirst + FCount - 1 do
    Visitor.TraceValue(FItems[I].Value);
end;

procedure TQueueWithSizes.Enqueue(Value: TTagged; Size: Double);
var
  I: LongInt;
begin
  if IsNan(Size) or (Size < 0) or IsInfinite(Size) then
    Throw(NewRangeError('The return value of a queuing strategy''s size function must be a finite, non-NaN, ' +
      'non-negative number'));
  { Room at the front is used again before more memory is taken. }
  if FFirst + FCount = System.Length(FItems) then
    if FFirst > FCount then
    begin
      for I := 0 to FCount - 1 do
        FItems[I] := FItems[FFirst + I];
      FFirst := 0;
    end
    else
      SetLength(FItems, System.Length(FItems) * 2 + 4);
  FItems[FFirst + FCount].Value := Value;
  FItems[FFirst + FCount].Size := Size;
  Inc(FCount);
  Total := Total + Size;
end;

function TQueueWithSizes.Dequeue: TTagged;
begin
  Result := FItems[FFirst].Value;
  Total := Total - FItems[FFirst].Size;
  { What gets lost in the calculation must not make it less than nothing. }
  if Total < 0 then
    Total := 0;
  Inc(FFirst);
  Dec(FCount);
end;

function TQueueWithSizes.Peek: TTagged; begin Result := FItems[FFirst].Value; end;
function TQueueWithSizes.IsEmpty: Boolean; begin Result := FCount = 0; end;

procedure TQueueWithSizes.Reset;
begin
  FItems := nil;
  FFirst := 0;
  FCount := 0;
  Total := 0;
end;

{ --- promises --- }

function NewPromiseIn(Realm: TRealm): TTagged;
var
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  Result := NewPromise;
  CurrentNativeContext := Saved;
end;

function ResolvedPromise: TTagged;
begin
  Result := NewPromise;
  FulfillPromise(Result, UndefinedValue);
end;

function RejectedWith(Reason: TTagged): TTagged;
begin
  Result := NewPromise;
  RejectPromise(Result, Reason);
end;

function AsPromise(Value: TTagged): TTagged;
begin
  if IsPromise(Value) then
    Exit(Value);
  Result := NewPromise;
  ResolvePromise(Result, Value);
end;

procedure Fulfill(Promise: TTagged);
begin
  FulfillPromise(Promise, UndefinedValue);
end;

procedure RejectSilently(Promise, Reason: TTagged);
begin
  MarkAsHandled(Promise);
  RejectPromise(Promise, Reason);
end;

{ --- functions of scripts --- }

function ObjectFrom(Value: TTagged): TTagged;
begin
  if Value = UndefinedValue then
    Result := NewObject
  else
    Result := ToObject(Value);
end;

function MethodFrom(Obj: TTagged; Name, Shown: PAnsiChar): TTagged;
begin
  Result := GetProperty(Obj, InternalizeAscii(Name));
  if (Result <> UndefinedValue) and not IsCallable(Result) then
    Throw(NewTypeError(UnicodeString(Shown) + ' must be a function or undefined'));
end;

function PromiseCall(Realm: TRealm; Method, This: TTagged; const Args: array of TTagged): TTagged;
var
  Value: TTagged;
begin
  if Method = UndefinedValue then
    Exit(ResolvedPromise);
  if CallScript(Realm, Method, This, Args, Value) then
    Result := AsPromise(Value)
  else
    Result := RejectedWith(CaughtException);
end;

function CallOrThrow(Realm: TRealm; Method, This: TTagged; const Args: array of TTagged): TTagged;
begin
  if Method = UndefinedValue then
    Exit(UndefinedValue);
  if not CallScript(Realm, Method, This, Args, Result) then
    Rethrow;
end;

{ --- how much may wait --- }

{ Both are read before anything else is looked at. A script that has a getter there can see the order. }
function StrategyFrom(Value: TTagged): TStrategy;
var
  Obj: TTagged;
begin
  Obj := ObjectFrom(Value);
  Result.Size := GetProperty(Obj, InternalizeAscii('size'));
  Result.HighWaterMark := GetProperty(Obj, InternalizeAscii('highWaterMark'));
end;

procedure CheckSize(const S: TStrategy);
begin
  if (S.Size <> UndefinedValue) and not IsCallable(S.Size) then
    Throw(NewTypeError('A queuing strategy''s size property must be a function'));
end;

function HighWaterMarkOf(const S: TStrategy; Default_: Double): Double;
begin
  if S.HighWaterMark = UndefinedValue then
    Exit(Default_);
  Result := ToNumberValue(S.HighWaterMark);
  if IsNan(Result) or (Result < 0) then
    Throw(NewRangeError('A queuing strategy''s highWaterMark property must be a nonnegative, non-NaN number'));
end;

function SizeOfChunk(Realm: TRealm; Size, Chunk: TTagged): Double;
begin
  if Size = UndefinedValue then
    Exit(1);
  Result := ToNumberValue(CallOrThrow(Realm, Size, UndefinedValue, [Chunk]));
end;

procedure InitializeStreamObjects;
begin
  SettledReaction := RegisterReaction(PromiseIsSettled);
end;

end.
