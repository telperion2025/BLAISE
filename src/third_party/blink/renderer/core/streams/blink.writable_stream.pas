{ blink.writable_stream - WritableStream, into which a script puts chunks one after the other, with its controller and
  its writer. After writable_stream.cc, writable_stream_default_controller.cc and writable_stream_default_writer.cc in
  core/streams of Blink, Chromium 150.0.7871.323. Copyright 2019 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  The sink takes one chunk at a time. All others wait in the queue of the controller, each with a promise that its
  writer has. When there is too much in the queue, the writer's promise "ready" is a new one that waits, so that whoever
  writes can wait, too.

  When something goes wrong the stream is "erroring" first, as the sink may still be busy with a chunk. Only when that
  is over is it "errored", and all promises that still wait are rejected. }
unit blink.writable_stream;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.event, blink.heap, blink.miscellaneous_operations, blink.v8_binding;

type
  TWritableStream = class;
  TWritableStreamDefaultWriter = class;

  TWritableStreamState = (kWritable, kErroring, kWriteClosed, kWriteErrored);

  { Stands between the stream and its sink. }
  TWritableStreamDefaultController = class(TStreamObject)
  private
    FQueue: TQueueWithSizes;
    FSize: TTagged;
    FIsStarted, FIsCloseQueued: Boolean;
    procedure ClearAlgorithms;
    procedure AdvanceQueue;
    procedure ProcessClose;
  public
    Stream: TWritableStream;
    { nil when it is not needed any more }
    Sink: TStreamSink;
    HighWaterMark: Double;
    Aborter: TAbortController;
    constructor Create(ARealm: TRealm; ASize: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { Asks the sink to start. Throws what its start throws }
    procedure SetUp(AStream: TWritableStream; ASink: TStreamSink; AHighWaterMark: Double);
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    function DesiredSize: Double;
    { of a chunk. An error breaks the stream, and the answer is 1 }
    function ChunkSize(Chunk: TTagged): Double;
    procedure Write(Chunk: TTagged; Size: Double);
    procedure Close;
    procedure Error(Reason: TTagged);
    procedure ErrorIfNeeded(Reason: TTagged);
  end;

  TWritableStream = class(TStreamObject)
  private
    { promises, or 0 }
    FCloseRequest, FWriteInFlight, FCloseInFlight, FAbortRequest: TTagged;
    FAbortReason: TTagged;
    FWasErroring: Boolean;
    FWrites: array of TTagged;
    procedure StartErroring(Reason: TTagged);
    procedure FinishErroring;
    procedure DealWithRejection(Reason: TTagged);
    procedure RejectTheRest;
    procedure UpdateBackpressure(IsFull: Boolean);
    procedure WriteIsDone(IsRejected: Boolean; Reason: TTagged);
    procedure CloseIsDone(IsRejected: Boolean; Reason: TTagged);
  public
    State: TWritableStreamState;
    Controller: TWritableStreamDefaultController;
    { nil if nobody has it }
    Writer: TWritableStreamDefaultWriter;
    StoredError: TTagged;
    HasBackpressure: Boolean;
    constructor Create(ARealm: TRealm);
    { One whose chunks go to Pascal. Throws what the sink throws }
    constructor CreateFor(ARealm: TRealm; Sink: TStreamSink; High: Double);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    function IsLocked: Boolean;
    { somebody has called close }
    function IsClosing: Boolean;
    { both give a promise }
    function Abort(Reason: TTagged): TTagged;
    function Close: TTagged;
  end;

  { Whoever has the stream for itself. }
  TWritableStreamDefaultWriter = class(TStreamObject)
  public
    { nil when it has let go }
    Stream: TWritableStream;
    { two promises: the stream has ended; there is room in the queue }
    Closed, Ready: TTagged;
    { throws if somebody else has the stream }
    constructor Create(ARealm: TRealm; AStream: TWritableStream);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { these give a promise }
    function Write(Chunk: TTagged): TTagged;
    { no error if it is closed already }
    function CloseWithErrorPropagation: TTagged;
    { False if the stream is broken: then it is null for scripts }
    function DesiredSize(out Size: Double): Boolean;
    procedure RejectReady(Reason: TTagged);
    procedure Release;
  end;

procedure RegisterWritableStreams;

implementation

uses
  v8.isolate, v8.js_objects, v8.promise, v8.roots, v8.string_, blink.idl;

const
  { what a controller waits for }
  kStarted = 0;
  kWritten = 1;
  kHasClosed = 2;
  { and a stream: for abort of its sink }
  kHasAborted = 0;

  kGone = 'This writable stream writer has been released and cannot be ';

{ --- the controller --- }

constructor TWritableStreamDefaultController.Create(ARealm: TRealm; ASize: TTagged);
begin
  inherited Create(ARealm);
  FQueue := TQueueWithSizes.Create;
  FSize := ASize;
end;

procedure TWritableStreamDefaultController.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FQueue);
  Visitor.TraceValue(FSize);
  Visitor.Trace(Stream);
  Visitor.Trace(Sink);
  Visitor.Trace(Aborter);
end;

function TWritableStreamDefaultController.IdlInterface: LongInt;
begin
  Result := iWritableStreamDefaultController;
end;

procedure TWritableStreamDefaultController.SetUp(AStream: TWritableStream; ASink: TStreamSink;
  AHighWaterMark: Double);
begin
  Stream := AStream;
  Stream.Controller := Self;
  Sink := ASink;
  HighWaterMark := AHighWaterMark;
  Aborter := TAbortController.Create(Realm);
  Stream.UpdateBackpressure(DesiredSize <= 0);
  After(AsPromise(Sink.Start(Self)), kStarted);
end;

procedure TWritableStreamDefaultController.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  case Step of
    kStarted:
      begin
        FIsStarted := True;
        if IsRejected then
          Stream.DealWithRejection(Value)
        else
          AdvanceQueue;
      end;
    kWritten:
      begin
        if IsRejected then
        begin
          if Stream.State = kWritable then
            ClearAlgorithms;
          Stream.WriteIsDone(True, Value);
          Exit;
        end;
        Stream.WriteIsDone(False, 0);
        FQueue.Dequeue;
        if not Stream.IsClosing and (Stream.State = kWritable) then
          Stream.UpdateBackpressure(DesiredSize <= 0);
        AdvanceQueue;
      end;
    kHasClosed:
      Stream.CloseIsDone(IsRejected, Value);
  end;
end;

procedure TWritableStreamDefaultController.ClearAlgorithms;
begin
  Sink := nil;
  FSize := UndefinedValue;
end;

function TWritableStreamDefaultController.DesiredSize: Double;
begin
  Result := HighWaterMark - FQueue.Total;
end;

function TWritableStreamDefaultController.ChunkSize(Chunk: TTagged): Double;
var
  Size: Double;

  procedure Ask;
  begin
    Size := SizeOfChunk(Realm, FSize, Chunk);
  end;

begin
  if RunInRealm(Realm, Ask) then
    Exit(Size);
  ErrorIfNeeded(CaughtException);
  Result := 1;
end;

procedure TWritableStreamDefaultController.Write(Chunk: TTagged; Size: Double);

  procedure Add;
  begin
    FQueue.Enqueue(Chunk, Size);
  end;

begin
  if not RunInRealm(Realm, Add) then
  begin
    ErrorIfNeeded(CaughtException);
    Exit;
  end;
  if not Stream.IsClosing and (Stream.State = kWritable) then
    Stream.UpdateBackpressure(DesiredSize <= 0);
  AdvanceQueue;
end;

{ The end stands in the queue behind all chunks. }
procedure TWritableStreamDefaultController.Close;
begin
  FIsCloseQueued := True;
  AdvanceQueue;
end;

{ Gives the sink the next chunk if it is not busy. The chunk stays in the queue until the sink is done with it, because
  it counts until then. }
procedure TWritableStreamDefaultController.AdvanceQueue;
begin
  if not FIsStarted or (Stream.FWriteInFlight <> 0) or (Stream.State in [kWriteClosed, kWriteErrored]) then
    Exit;
  if Stream.State = kErroring then
  begin
    Stream.FinishErroring;
    Exit;
  end;
  if FQueue.IsEmpty then
  begin
    if FIsCloseQueued then
      ProcessClose;
    Exit;
  end;
  Stream.FWriteInFlight := Stream.FWrites[0];
  System.Delete(Stream.FWrites, 0, 1);
  After(Sink.Write(Self, FQueue.Peek), kWritten);
end;

procedure TWritableStreamDefaultController.ProcessClose;
var
  Promise: TTagged;
begin
  Stream.FCloseInFlight := Stream.FCloseRequest;
  Stream.FCloseRequest := 0;
  FIsCloseQueued := False;
  Promise := Sink.Close(Self);
  ClearAlgorithms;
  After(Promise, kHasClosed);
end;

procedure TWritableStreamDefaultController.Error(Reason: TTagged);
begin
  ClearAlgorithms;
  Stream.StartErroring(Reason);
end;

procedure TWritableStreamDefaultController.ErrorIfNeeded(Reason: TTagged);
begin
  if Stream.State = kWritable then
    Error(Reason);
end;

{ --- the stream --- }

constructor TWritableStream.Create(ARealm: TRealm);
begin
  inherited Create(ARealm);
  StoredError := UndefinedValue;
end;

constructor TWritableStream.CreateFor(ARealm: TRealm; Sink: TStreamSink; High: Double);
begin
  Create(ARealm);
  TWritableStreamDefaultController.Create(ARealm, UndefinedValue).SetUp(Self, Sink, High);
end;

procedure TWritableStream.Trace(Visitor: TVisitor);
var
  V: TTagged;
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(FCloseRequest);
  Visitor.TraceValue(FWriteInFlight);
  Visitor.TraceValue(FCloseInFlight);
  Visitor.TraceValue(FAbortRequest);
  Visitor.TraceValue(FAbortReason);
  Visitor.TraceValue(StoredError);
  for V in FWrites do
    Visitor.TraceValue(V);
  Visitor.Trace(Controller);
  Visitor.Trace(Writer);
end;

function TWritableStream.IdlInterface: LongInt; begin Result := iWritableStream; end;
function TWritableStream.IsLocked: Boolean; begin Result := Writer <> nil; end;

function TWritableStream.IsClosing: Boolean;
begin
  Result := (FCloseRequest <> 0) or (FCloseInFlight <> 0);
end;

{ Drops what waits in the queue. The sink is told, but may still finish the chunk that it has. }
function TWritableStream.Abort(Reason: TTagged): TTagged;
begin
  if State in [kWriteClosed, kWriteErrored] then
    Exit(ResolvedPromise);
  Controller.Aborter.Signal.Abort(Reason);
  { A listener may have done anything. }
  if State in [kWriteClosed, kWriteErrored] then
    Exit(ResolvedPromise);
  if FAbortRequest <> 0 then
    Exit(FAbortRequest);
  FWasErroring := State = kErroring;
  if FWasErroring then
    Reason := UndefinedValue;
  Result := NewPromise;
  FAbortRequest := Result;
  FAbortReason := Reason;
  if not FWasErroring then
    StartErroring(Reason);
end;

function TWritableStream.Close: TTagged;
const
  kStates: array[Boolean] of UnicodeString = ('ERRORED', 'CLOSED');
begin
  if State in [kWriteClosed, kWriteErrored] then
    Exit(RejectedWith(NewTypeError('Cannot close a ' + kStates[State = kWriteClosed] + ' writable stream')));
  Result := NewPromise;
  FCloseRequest := Result;
  if (Writer <> nil) and HasBackpressure and (State = kWritable) then
    Fulfill(Writer.Ready);
  Controller.Close;
end;

procedure TWritableStream.UpdateBackpressure(IsFull: Boolean);
begin
  if (Writer <> nil) and (IsFull <> HasBackpressure) then
    if IsFull then
      Writer.Ready := NewPromise
    else
      Fulfill(Writer.Ready);
  HasBackpressure := IsFull;
end;

procedure TWritableStream.DealWithRejection(Reason: TTagged);
begin
  if State = kWritable then
    StartErroring(Reason)
  else
    FinishErroring;
end;

procedure TWritableStream.StartErroring(Reason: TTagged);
begin
  State := kErroring;
  StoredError := Reason;
  if Writer <> nil then
    Writer.RejectReady(Reason);
  if (FWriteInFlight = 0) and (FCloseInFlight = 0) and Controller.FIsStarted then
    FinishErroring;
end;

{ The sink is not busy any more: all that still wait get the error. If somebody has called abort, the sink is asked to
  clean up. }
procedure TWritableStream.FinishErroring;
var
  List: array of TTagged;
  V, Promise: TTagged;
begin
  State := kWriteErrored;
  Controller.FQueue.Reset;
  List := FWrites;
  FWrites := nil;
  for V in List do
    RejectPromise(V, StoredError);
  if FAbortRequest = 0 then
  begin
    RejectTheRest;
    Exit;
  end;
  Promise := FAbortRequest;
  FAbortRequest := 0;
  if FWasErroring then
  begin
    RejectPromise(Promise, StoredError);
    RejectTheRest;
    Exit;
  end;
  if Controller.Sink = nil then
    V := ResolvedPromise
  else
    V := Controller.Sink.Abort(Controller, FAbortReason);
  Controller.ClearAlgorithms;
  After(V, kHasAborted, Promise);
end;

procedure TWritableStream.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    RejectPromise(Extra, Value)
  else
    Fulfill(Extra);
  RejectTheRest;
end;

procedure TWritableStream.RejectTheRest;
begin
  if FCloseRequest <> 0 then
  begin
    RejectPromise(FCloseRequest, StoredError);
    FCloseRequest := 0;
  end;
  if Writer <> nil then
    RejectSilently(Writer.Closed, StoredError);
end;

{ The sink is done with a chunk. }
procedure TWritableStream.WriteIsDone(IsRejected: Boolean; Reason: TTagged);
var
  Promise: TTagged;
begin
  Promise := FWriteInFlight;
  FWriteInFlight := 0;
  if IsRejected then
  begin
    RejectPromise(Promise, Reason);
    DealWithRejection(Reason);
  end
  else
    Fulfill(Promise);
end;

{ The sink has closed. An abort that came too late counts as done. }
procedure TWritableStream.CloseIsDone(IsRejected: Boolean; Reason: TTagged);
var
  Promise, Aborted: TTagged;
begin
  Promise := FCloseInFlight;
  Aborted := FAbortRequest;
  FCloseInFlight := 0;
  if IsRejected then
  begin
    RejectPromise(Promise, Reason);
    FAbortRequest := 0;
    if Aborted <> 0 then
      RejectPromise(Aborted, Reason);
    DealWithRejection(Reason);
    Exit;
  end;
  Fulfill(Promise);
  if State = kErroring then
  begin
    StoredError := UndefinedValue;
    FAbortRequest := 0;
    if Aborted <> 0 then
      Fulfill(Aborted);
  end;
  State := kWriteClosed;
  if Writer <> nil then
    Fulfill(Writer.Closed);
end;

{ --- the writer --- }

constructor TWritableStreamDefaultWriter.Create(ARealm: TRealm; AStream: TWritableStream);
begin
  inherited Create(ARealm);
  if AStream.IsLocked then
    Throw(NewTypeError('Cannot create writer when WritableStream is locked'));
  Stream := AStream;
  Stream.Writer := Self;
  Closed := NewPromise;
  Ready := NewPromise;
  case Stream.State of
    kWritable:
      if Stream.IsClosing or not Stream.HasBackpressure then
        Fulfill(Ready);
    kErroring:
      RejectSilently(Ready, Stream.StoredError);
    kWriteClosed:
      begin
        Fulfill(Ready);
        Fulfill(Closed);
      end;
    kWriteErrored:
      begin
        RejectSilently(Ready, Stream.StoredError);
        RejectSilently(Closed, Stream.StoredError);
      end;
  end;
end;

procedure TWritableStreamDefaultWriter.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
  Visitor.TraceValue(Closed);
  Visitor.TraceValue(Ready);
end;

function TWritableStreamDefaultWriter.IdlInterface: LongInt;
begin
  Result := iWritableStreamDefaultWriter;
end;

procedure TWritableStreamDefaultWriter.RejectReady(Reason: TTagged);
begin
  if PromiseState(Ready) <> TPromiseState.kPending then
    Ready := NewPromise;
  RejectSilently(Ready, Reason);
end;

function TWritableStreamDefaultWriter.DesiredSize(out Size: Double): Boolean;
begin
  Size := 0;
  if Stream.State = kWritable then
    Size := Stream.Controller.DesiredSize;
  Result := Stream.State in [kWritable, kWriteClosed];
end;

function TWritableStreamDefaultWriter.Write(Chunk: TTagged): TTagged;
var
  S: TWritableStream;
  Size: Double;
begin
  S := Stream;
  { This may run a function of the script, and after that all may be different. }
  Size := S.Controller.ChunkSize(Chunk);
  if S <> Stream then
    Exit(RejectedWith(NewTypeError(kGone + 'written to')));
  if S.State = kWriteErrored then
    Exit(RejectedWith(S.StoredError));
  if S.IsClosing then
    Exit(RejectedWith(NewTypeError('Cannot write to a closing writable stream')));
  if S.State = kWriteClosed then
    Exit(RejectedWith(NewTypeError('Cannot write to a CLOSED writable stream')));
  if S.State = kErroring then
    Exit(RejectedWith(S.StoredError));
  Result := NewPromise;
  SetLength(S.FWrites, Length(S.FWrites) + 1);
  S.FWrites[High(S.FWrites)] := Result;
  S.Controller.Write(Chunk, Size);
end;

function TWritableStreamDefaultWriter.CloseWithErrorPropagation: TTagged;
begin
  if Stream.IsClosing or (Stream.State = kWriteClosed) then
    Result := ResolvedPromise
  else if Stream.State = kWriteErrored then
    Result := RejectedWith(Stream.StoredError)
  else
    Result := Stream.Close;
end;

procedure TWritableStreamDefaultWriter.Release;
var
  Reason: TTagged;
begin
  Reason := NewTypeError(kGone + 'used to monitor the stream''s state');
  RejectReady(Reason);
  if PromiseState(Closed) <> TPromiseState.kPending then
    Closed := NewPromise;
  RejectSilently(Closed, Reason);
  Stream.Writer := nil;
  Stream := nil;
end;

{ --- the sink that a script has given --- }

type
  { An object with the methods start, write, close and abort, as "new WritableStream" takes it. }
  TScriptSink = class(TStreamSink)
  public
    Realm: TRealm;
    Obj, Write_, Close_, Abort_: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function Start(Controller: TStreamObject): TTagged; override;
    function Write(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Close(Controller: TStreamObject): TTagged; override;
    function Abort(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

procedure TScriptSink.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Obj);
  Visitor.TraceValue(Write_);
  Visitor.TraceValue(Close_);
  Visitor.TraceValue(Abort_);
end;

function TScriptSink.Start(Controller: TStreamObject): TTagged;
begin
  Result := CallOrThrow(Realm, MethodFrom(Obj, 'start', 'underlyingSink.start'), Obj, [Controller.Carrier]);
end;

function TScriptSink.Write(Controller: TStreamObject; Chunk: TTagged): TTagged;
begin
  Result := PromiseCall(Realm, Write_, Obj, [Chunk, Controller.Carrier]);
end;

function TScriptSink.Close(Controller: TStreamObject): TTagged;
begin
  Result := PromiseCall(Realm, Close_, Obj, []);
end;

function TScriptSink.Abort(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Result := PromiseCall(Realm, Abort_, Obj, [Reason]);
end;

{ --- for scripts --- }

{ new WritableStream(underlyingSink, strategy). }
procedure NewStream(C: TCall);
var
  Stream: TWritableStream;
  Sink: TScriptSink;
  Strategy: TStrategy;
  High_: Double;
begin
  Stream := TWritableStream.Create(C.Realm);
  Sink := TScriptSink.Create;
  Sink.Realm := C.Realm;
  Sink.Obj := ObjectFrom(C.Value(0));
  Strategy := StrategyFrom(C.Value(1));
  { There is only one type yet, and it has no name. }
  if GetProperty(Sink.Obj, InternalizeAscii('type')) <> UndefinedValue then
    Throw(NewRangeError('Invalid type is specified'));
  CheckSize(Strategy);
  High_ := HighWaterMarkOf(Strategy, 1);
  Sink.Write_ := MethodFrom(Sink.Obj, 'write', 'underlyingSink.write');
  Sink.Close_ := MethodFrom(Sink.Obj, 'close', 'underlyingSink.close');
  Sink.Abort_ := MethodFrom(Sink.Obj, 'abort', 'underlyingSink.abort');
  TWritableStreamDefaultController.Create(C.Realm, Strategy.Size).SetUp(Stream, Sink, High_);
  C.Return(Stream);
end;

procedure GetLocked(C: TCall); begin C.ReturnFlag(TWritableStream(C.This).IsLocked); end;

procedure AbortStream(C: TCall);
begin
  if TWritableStream(C.This).IsLocked then
    C.ThrowType('Cannot abort a locked stream')
  else
    C.ReturnValue(TWritableStream(C.This).Abort(C.Value(0)));
end;

procedure CloseStream(C: TCall);
begin
  if TWritableStream(C.This).IsLocked then
    C.ThrowType('Cannot close a locked stream')
  else if TWritableStream(C.This).IsClosing then
    C.ThrowType('Cannot close a closed or closing stream')
  else
    C.ReturnValue(TWritableStream(C.This).Close);
end;

procedure GetWriter(C: TCall);
begin
  C.Return(TWritableStreamDefaultWriter.Create(C.Realm, TWritableStream(C.This)));
end;

procedure NewWriter(C: TCall);
begin
  C.Return(TWritableStreamDefaultWriter.Create(C.Realm, TWritableStream(C.Obj(0))));
end;

procedure GetSignal(C: TCall); begin C.Return(TWritableStreamDefaultController(C.This).Aborter.Signal); end;

procedure FailController(C: TCall);
begin
  TWritableStreamDefaultController(C.This).ErrorIfNeeded(C.Value(0));
end;

procedure GetClosed(C: TCall); begin C.ReturnValue(TWritableStreamDefaultWriter(C.This).Closed); end;
procedure GetReady(C: TCall); begin C.ReturnValue(TWritableStreamDefaultWriter(C.This).Ready); end;

{ False if the writer has let go; then an error with these words is thrown. }
function HasStream(C: TCall; const Doing: UnicodeString): Boolean;
begin
  Result := TWritableStreamDefaultWriter(C.This).Stream <> nil;
  if not Result then
    C.ThrowType(kGone + Doing);
end;

procedure GetDesiredSize(C: TCall);
var
  Size: Double;
begin
  if not HasStream(C, 'used to get the desiredSize') then
    Exit;
  if TWritableStreamDefaultWriter(C.This).DesiredSize(Size) then
    C.ReturnNumber(Size)
  else
    C.ReturnNull;
end;

procedure AbortWriter(C: TCall);
begin
  if HasStream(C, 'aborted') then
    C.ReturnValue(TWritableStreamDefaultWriter(C.This).Stream.Abort(C.Value(0)));
end;

procedure CloseWriter(C: TCall);
begin
  if not HasStream(C, 'closed') then
    Exit;
  if TWritableStreamDefaultWriter(C.This).Stream.IsClosing then
    C.ThrowType('Cannot close a writable stream that has already been requested to be closed')
  else
    C.ReturnValue(TWritableStreamDefaultWriter(C.This).Stream.Close);
end;

procedure ReleaseWriter(C: TCall);
begin
  if TWritableStreamDefaultWriter(C.This).Stream <> nil then
    TWritableStreamDefaultWriter(C.This).Release;
end;

procedure WriteChunk(C: TCall);
begin
  if HasStream(C, 'written to') then
    C.ReturnValue(TWritableStreamDefaultWriter(C.This).Write(C.Value(0)));
end;

procedure RegisterWritableStreams;
begin
  Method(WritableStream_constructor, NewStream);
  Getter(WritableStream_locked, GetLocked);
  Method(WritableStream_abort, AbortStream);
  Method(WritableStream_close, CloseStream);
  Method(WritableStream_getWriter, GetWriter);
  Getter(WritableStreamDefaultController_signal, GetSignal);
  Method(WritableStreamDefaultController_error, FailController);
  Method(WritableStreamDefaultWriter_constructor, NewWriter);
  Getter(WritableStreamDefaultWriter_closed, GetClosed);
  Getter(WritableStreamDefaultWriter_ready, GetReady);
  Getter(WritableStreamDefaultWriter_desiredSize, GetDesiredSize);
  Method(WritableStreamDefaultWriter_abort, AbortWriter);
  Method(WritableStreamDefaultWriter_close, CloseWriter);
  Method(WritableStreamDefaultWriter_releaseLock, ReleaseWriter);
  Method(WritableStreamDefaultWriter_write, WriteChunk);
end;

end.
