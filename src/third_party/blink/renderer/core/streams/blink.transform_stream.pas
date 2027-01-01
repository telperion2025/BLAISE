{ blink.transform_stream - TransformStream: what goes in at one end comes out changed at the other. After
  core/streams/transform_stream.cc and transform_stream_default_controller.cc of Blink, Chromium 150.0.7871.323.
  Copyright 2019 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  It is a WritableStream and a ReadableStream. The sink of the first one gives each chunk to the transformer, which puts
  any number of chunks into the queue of the second one. When that queue is full ("backpressure"), the sink waits until
  somebody reads. }
unit blink.transform_stream;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.miscellaneous_operations, blink.readable_stream, blink.v8_binding,
  blink.writable_stream;

type
  TTransformStream = class;

  { With this one a transformer puts chunks into the readable end. }
  TTransformStreamDefaultController = class(TStreamObject)
  public
    Stream: TTransformStream;
    { nil when it is not needed any more }
    Transformer: TStreamTransformer;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { throws if the readable end takes nothing any more }
    procedure Enqueue(Chunk: TTagged);
    procedure Terminate;
    function PerformTransform(Chunk: TTagged): TTagged;
    { a promise }
    function CallTransformer(Chunk: TTagged; IsFlush: Boolean): TTagged;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
  end;

  TTransformStream = class(TStreamObject)
  private
    { settled when the backpressure changes }
    FChange, FStartPromise: TTagged;
    procedure MakeEnds(WritableSize, ReadableSize: TTagged; WritableHigh, ReadableHigh: Double);
    procedure SetBackpressure(IsFull: Boolean);
    procedure FailWritable(Reason: TTagged);
  public
    HadBackpressure: Boolean;
    Readable: TReadableStream;
    Writable: TWritableStream;
    Controller: TTransformStreamDefaultController;
    { One whose transformer is written in Pascal. }
    constructor CreateWith(ARealm: TRealm; Transformer: TStreamTransformer);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Source: TReadableStreamDefaultController;
    procedure Fail(Reason: TTagged);
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
  end;

procedure RegisterTransformStreams;

implementation

uses
  v8.execution, v8.isolate, v8.js_objects, v8.promise, v8.roots, v8.string_, blink.idl;

type
  { The far side of the writable end. }
  TTransformSink = class(TStreamSink)
  public
    Stream: TTransformStream;
    procedure Trace(Visitor: TVisitor); override;
    function Start(Controller: TStreamObject): TTagged; override;
    function Write(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Close(Controller: TStreamObject): TTagged; override;
    function Abort(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

  { The near side of the readable end. }
  TTransformSource = class(TStreamSource)
  public
    Stream: TTransformStream;
    procedure Trace(Visitor: TVisitor); override;
    function Start(Controller: TStreamObject): TTagged; override;
    function Pull(Controller: TStreamObject): TTagged; override;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

const
  { what a stream waits for }
  kThereIsRoom = 0;
  kIsFlushed = 1;

{ --- the two ends --- }

procedure TTransformSink.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
end;

function TTransformSink.Start(Controller: TStreamObject): TTagged; begin Result := Stream.FStartPromise; end;

function TTransformSink.Write(Controller: TStreamObject; Chunk: TTagged): TTagged;
begin
  if not Stream.HadBackpressure then
    Exit(Stream.Controller.PerformTransform(Chunk));
  Result := NewPromise;
  Stream.After(Stream.FChange, kThereIsRoom, NewArrayOf([Result, Chunk]));
end;

function TTransformSink.Close(Controller: TStreamObject): TTagged;
var
  Promise: TTagged;
begin
  if Stream.Controller.Transformer = nil then
    Promise := ResolvedPromise
  else
    Promise := Stream.Controller.CallTransformer(UndefinedValue, True);
  Stream.Controller.Transformer := nil;
  Result := NewPromise;
  Stream.After(Promise, kIsFlushed, Result);
end;

function TTransformSink.Abort(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Stream.Fail(Reason);
  Result := ResolvedPromise;
end;

procedure TTransformSource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
end;

function TTransformSource.Start(Controller: TStreamObject): TTagged; begin Result := Stream.FStartPromise; end;

function TTransformSource.Pull(Controller: TStreamObject): TTagged;
begin
  Stream.SetBackpressure(False);
  Result := Stream.FChange;
end;

function TTransformSource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Stream.FailWritable(Reason);
  Result := ResolvedPromise;
end;

{ --- the stream --- }

constructor TTransformStream.CreateWith(ARealm: TRealm; Transformer: TStreamTransformer);
begin
  inherited Create(ARealm);
  MakeEnds(UndefinedValue, UndefinedValue, 1, 0);
  Controller := TTransformStreamDefaultController.Create(ARealm);
  Controller.Stream := Self;
  Controller.Transformer := Transformer;
  ResolvePromise(FStartPromise, Transformer.Start(Controller));
end;

procedure TTransformStream.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(FChange);
  Visitor.TraceValue(FStartPromise);
  Visitor.Trace(Readable);
  Visitor.Trace(Writable);
  Visitor.Trace(Controller);
end;

function TTransformStream.IdlInterface: LongInt;
begin
  Result := iTransformStream;
end;

procedure TTransformStream.MakeEnds(WritableSize, ReadableSize: TTagged; WritableHigh, ReadableHigh: Double);
var
  Sink: TTransformSink;
  Source_: TTransformSource;
begin
  FStartPromise := NewPromise;
  Sink := TTransformSink.Create;
  Sink.Stream := Self;
  Writable := TWritableStream.Create(Realm);
  TWritableStreamDefaultController.Create(Realm, WritableSize).SetUp(Writable, Sink, WritableHigh);
  Source_ := TTransformSource.Create;
  Source_.Stream := Self;
  Readable := TReadableStream.Create(Realm);
  TReadableStreamDefaultController.Create(Realm, ReadableSize).SetUp(Readable, Source_, ReadableHigh);
  { Nothing goes through until somebody reads. }
  HadBackpressure := True;
  FChange := NewPromise;
end;

function TTransformStream.Source: TReadableStreamDefaultController;
begin
  Result := TReadableStreamDefaultController(Readable.Controller);
end;

procedure TTransformStream.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
var
  Promise: TTagged;
begin
  if Step = kThereIsRoom then
  begin
    Promise := FixedArray(Extra).Items[0];
    if Writable.State = TWritableStreamState.kErroring then
      RejectPromise(Promise, Writable.StoredError)
    else
      ResolvePromise(Promise, Controller.PerformTransform(FixedArray(Extra).Items[1]));
    Exit;
  end;
  { The transformer has given all that it still had. }
  if IsRejected then
    Fail(Value);
  if IsRejected or (Readable.State = TReadableStreamState.kErrored) then
  begin
    RejectPromise(Extra, Readable.StoredError);
    Exit;
  end;
  if Source.CanCloseOrEnqueue then
    Source.Close;
  Fulfill(Extra);
end;

procedure TTransformStream.SetBackpressure(IsFull: Boolean);
begin
  Fulfill(FChange);
  FChange := NewPromise;
  HadBackpressure := IsFull;
end;

procedure TTransformStream.Fail(Reason: TTagged);
begin
  Source.Error(Reason);
  FailWritable(Reason);
end;

{ A chunk that waits for room must not wait for ever. }
procedure TTransformStream.FailWritable(Reason: TTagged);
begin
  if Controller <> nil then
    Controller.Transformer := nil;
  Writable.Controller.ErrorIfNeeded(Reason);
  if HadBackpressure then
    SetBackpressure(False);
end;

{ --- the controller --- }

procedure TTransformStreamDefaultController.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
  Visitor.Trace(Transformer);
end;

function TTransformStreamDefaultController.IdlInterface: LongInt;
begin
  Result := iTransformStreamDefaultController;
end;

procedure TTransformStreamDefaultController.Enqueue(Chunk: TTagged);

  procedure Put;
  begin
    Stream.Source.Enqueue(Chunk);
  end;

begin
  if not Stream.Source.CanCloseOrEnqueue then
    Throw(NewTypeError(Stream.Source.WhyNot));
  if not RunInRealm(Realm, Put) then
  begin
    Stream.FailWritable(CaughtException);
    Throw(Stream.Readable.StoredError);
  end;
  if Stream.Source.HasBackpressure <> Stream.HadBackpressure then
    Stream.SetBackpressure(True);
end;

{ Ends the readable end, and the other one gets an error. }
procedure TTransformStreamDefaultController.Terminate;
begin
  if Stream.Source.CanCloseOrEnqueue then
    Stream.Source.Close;
  Stream.FailWritable(NewTypeError('The transform stream has been terminated'));
end;

{ If the transformer fails, both ends do. }
function TTransformStreamDefaultController.PerformTransform(Chunk: TTagged): TTagged;
begin
  if Transformer = nil then
    Exit(ResolvedPromise);
  Result := NewPromise;
  After(CallTransformer(Chunk, False), 0, Result);
end;

{ One in Pascal may throw. That is a rejected promise, like everything that goes wrong in one of a script. }
function TTransformStreamDefaultController.CallTransformer(Chunk: TTagged; IsFlush: Boolean): TTagged;
var
  Answer: TTagged;

  procedure Call;
  begin
    if IsFlush then
      Answer := Transformer.Flush(Self)
    else
      Answer := Transformer.Transform(Self, Chunk);
  end;

begin
  Answer := UndefinedValue;
  if RunInRealm(Realm, Call) then
    Result := Answer
  else
    Result := RejectedWith(CaughtException);
end;

procedure TTransformStreamDefaultController.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
  begin
    Stream.Fail(Value);
    RejectPromise(Extra, Value);
  end
  else
    Fulfill(Extra);
end;

{ --- the transformer that a script has given --- }

type
  { An object with the methods start, transform and flush. Without transform the chunks go through as they are. }
  TScriptTransformer = class(TStreamTransformer)
  public
    Realm: TRealm;
    Obj, Transform_, Flush_: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function Transform(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Flush(Controller: TStreamObject): TTagged; override;
  end;

procedure TScriptTransformer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Obj);
  Visitor.TraceValue(Transform_);
  Visitor.TraceValue(Flush_);
end;

function TScriptTransformer.Transform(Controller: TStreamObject; Chunk: TTagged): TTagged;

  procedure Put;
  begin
    TTransformStreamDefaultController(Controller).Enqueue(Chunk);
  end;

begin
  if Transform_ <> UndefinedValue then
    Result := PromiseCall(Realm, Transform_, Obj, [Chunk, Controller.Carrier])
  else if RunInRealm(Realm, Put) then
    Result := ResolvedPromise
  else
    Result := RejectedWith(CaughtException);
end;

function TScriptTransformer.Flush(Controller: TStreamObject): TTagged;
begin
  Result := PromiseCall(Realm, Flush_, Obj, [Controller.Carrier]);
end;

{ --- for scripts --- }

{ new TransformStream(transformer, writableStrategy, readableStrategy). }
procedure NewStream(C: TCall);
var
  S: TTransformStream;
  T: TScriptTransformer;
  Writable, Readable: TStrategy;
  WritableHigh, ReadableHigh: Double;
begin
  T := TScriptTransformer.Create;
  T.Realm := C.Realm;
  T.Obj := ObjectFrom(C.Value(0));
  Writable := StrategyFrom(C.Value(1));
  Readable := StrategyFrom(C.Value(2));
  if GetProperty(T.Obj, InternalizeAscii('writableType')) <> UndefinedValue then
    Throw(NewRangeError('Invalid writableType was specified'));
  CheckSize(Writable);
  WritableHigh := HighWaterMarkOf(Writable, 1);
  if GetProperty(T.Obj, InternalizeAscii('readableType')) <> UndefinedValue then
    Throw(NewRangeError('Invalid readableType was specified'));
  CheckSize(Readable);
  ReadableHigh := HighWaterMarkOf(Readable, 0);
  S := TTransformStream.Create(C.Realm);
  S.MakeEnds(Writable.Size, Readable.Size, WritableHigh, ReadableHigh);
  T.Transform_ := MethodFrom(T.Obj, 'transform', 'transformer.transform');
  T.Flush_ := MethodFrom(T.Obj, 'flush', 'transformer.flush');
  S.Controller := TTransformStreamDefaultController.Create(C.Realm);
  S.Controller.Stream := S;
  S.Controller.Transformer := T;
  ResolvePromise(S.FStartPromise, CallOrThrow(C.Realm, MethodFrom(T.Obj, 'start', 'transformer.start'), T.Obj,
    [S.Controller.Carrier]));
  C.Return(S);
end;

procedure GetReadable(C: TCall); begin C.Return(TTransformStream(C.This).Readable); end;
procedure GetWritable(C: TCall); begin C.Return(TTransformStream(C.This).Writable); end;

procedure GetDesiredSize(C: TCall);
var
  Size: Double;
begin
  if TTransformStreamDefaultController(C.This).Stream.Source.DesiredSize(Size) then
    C.ReturnNumber(Size)
  else
    C.ReturnNull;
end;

procedure EnqueueChunk(C: TCall); begin TTransformStreamDefaultController(C.This).Enqueue(C.Value(0)); end;
procedure FailStream(C: TCall); begin TTransformStreamDefaultController(C.This).Stream.Fail(C.Value(0)); end;
procedure TerminateStream(C: TCall); begin TTransformStreamDefaultController(C.This).Terminate; end;

procedure RegisterTransformStreams;
begin
  Method(TransformStream_constructor, NewStream);
  Getter(TransformStream_readable, GetReadable);
  Getter(TransformStream_writable, GetWritable);
  Getter(TransformStreamDefaultController_desiredSize, GetDesiredSize);
  Method(TransformStreamDefaultController_enqueue, EnqueueChunk);
  Method(TransformStreamDefaultController_error, FailStream);
  Method(TransformStreamDefaultController_terminate, TerminateStream);
end;

end.
