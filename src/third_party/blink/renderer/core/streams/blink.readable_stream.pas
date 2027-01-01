{ blink.readable_stream - ReadableStream, from which a script takes chunks one after the other, with its two kinds of
  controllers and readers. After readable_stream.cc, readable_stream_default_controller.cc,
  readable_byte_stream_controller.cc, readable_stream_generic_reader.cc, readable_stream_default_reader.cc,
  readable_stream_byob_reader.cc and readable_stream_byob_request.cc in core/streams of Blink, Chromium 150.0.7871.323.
  Copyright 2017, 2019 and 2020 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Four objects belong together. The source makes the chunks. The controller stands between the source and the stream: it
  has the queue, and asks the source for more when there is room. The stream knows whether there may be more chunks, and
  who reads. A reader has the stream for itself until it lets go, and each of its reads waits in a list until a chunk
  comes.

  A stream of bytes can do more. Its reader may bring the memory into which the bytes are to be written ("bring your own
  buffer", BYOB). Such a request is a TPullInto. While the browser has the buffer of a script, the script's own object
  for it is empty (detached), so that nobody can change the bytes meanwhile.

  What is different here: one class for both kinds of readers, one for both kinds of requests, and one for what both
  controllers have in common. A stream cannot be sent to another window or worker yet. }
unit blink.readable_stream;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.elements_kind, v8.objects, blink.heap, blink.miscellaneous_operations, blink.script_wrappable, blink.v8_binding;

type
  TReadableStream = class;
  TReadableStreamReader = class;
  TReadableByteStreamController = class;

  TReadableStreamState = (kReadable, kClosed, kErrored);

  { One read that waits for its answer. Exactly one of the three methods is called, once. }
  TReadRequest = class(TGarbageCollected)
  public
    { for a reader that brings its memory, Value is a view of that }
    procedure Chunk(Value: TTagged); virtual; abstract;
    { there are no more. Such a reader gets its memory back, unless the stream was canceled: then it is undefined }
    procedure Close(View: TTagged); virtual; abstract;
    procedure Error(Reason: TTagged); virtual; abstract;
  end;

  TReadRequests = array of TReadRequest;

  { What both kinds of controllers have in common. }
  TReadableStreamController = class(TStreamObject)
  protected
    FIsStarted, FIsPulling, FPullAgain: Boolean;
    function ShouldCallPull: Boolean; virtual;
    procedure CallPullIfNeeded;
    procedure ClearAlgorithms; virtual;
    procedure ResetQueue; virtual; abstract;
  public
    Stream: TReadableStream;
    { nil when it will not be asked any more }
    Source: TStreamSource;
    HighWaterMark: Double;
    { there will be no more chunks, but some are still in the queue }
    IsCloseRequested: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    { Asks the source to start. Throws what its start throws }
    procedure SetUp(AStream: TReadableStream; ASource: TStreamSource; AHighWaterMark: Double);
    { how much of the queue is in use }
    function QueueSize: Double; virtual; abstract;
    { False if it is broken: then it is null for scripts }
    function DesiredSize(out Size: Double): Boolean;
    function CanCloseOrEnqueue: Boolean;
    procedure Error(Reason: TTagged); virtual;
    { a promise }
    function CancelSteps(Reason: TTagged): TTagged; virtual;
    procedure PullSteps(Request: TReadRequest); virtual; abstract;
    { a reader lets go }
    procedure ReleaseSteps; virtual;
  end;

  { That of a stream of any values. }
  TReadableStreamDefaultController = class(TReadableStreamController)
  private
    FQueue: TQueueWithSizes;
    FSize: TTagged;
  protected
    procedure ClearAlgorithms; override;
    procedure ResetQueue; override;
  public
    constructor Create(ARealm: TRealm; ASize: TTagged);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function QueueSize: Double; override;
    function HasBackpressure: Boolean;
    { both only if CanCloseOrEnqueue. The second one throws what the function for the size throws }
    procedure Close;
    procedure Enqueue(Chunk: TTagged);
    { it is over: which message says why nothing can be put in }
    function WhyNot: UnicodeString;
    procedure PullSteps(Request: TReadRequest); override;
  end;

  TReaderType = (kDefaultReader, kByobReader, kNoReader);

  { Memory that waits to be filled. }
  TPullInto = class(TGarbageCollected)
  public
    Buffer: TTagged;
    BufferLength, Offset, Length, Filled, MinimumFill: LongInt;
    { what the reader has brought, and gets back }
    Kind: TElementsKind;
    IsDataView: Boolean;
    ReaderType: TReaderType;
    procedure Trace(Visitor: TVisitor); override;
    function ElementSize: LongInt;
    { a view of the first Count bytes, of the kind that it was }
    function ViewOf(ABuffer: TTagged; Count: LongInt): TTagged;
  end;

  { controller.byobRequest: the place where the source may write its bytes. }
  TReadableStreamBYOBRequest = class(TScriptWrappable)
  public
    { nil when it is too late }
    Controller: TReadableByteStreamController;
    View: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { That of a stream of bytes. }
  TReadableByteStreamController = class(TReadableStreamController)
  private
    FQueue: array of record
      Buffer: TTagged;
      Offset, Length: LongInt;
    end;
    FQueueSize: Int64;
    FPending: array of TPullInto;
    FRequest: TReadableStreamBYOBRequest;
    procedure AddToQueue(Buffer: TTagged; Offset, Length: LongInt);
    procedure AddCopyToQueue(Buffer: TTagged; Offset, Length: LongInt);
    procedure AddDetachedToQueue(P: TPullInto);
    procedure InvalidateRequest;
    procedure ShiftPending;
    function FillFromQueue(P: TPullInto): Boolean;
    procedure FillPending;
    procedure FillReads;
    procedure FillRead(Request: TReadRequest);
    procedure Commit(P: TPullInto);
    procedure QueueIsLess;
    procedure RespondNow(Count: LongInt);
  protected
    function ShouldCallPull: Boolean; override;
    procedure ResetQueue; override;
  public
    { 0 if the source does not want memory for readers that bring none }
    AutoAllocateChunkSize: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function QueueSize: Double; override;
    function HasPending: Boolean;
    { nil if nobody waits with memory }
    function Request: TReadableStreamBYOBRequest;
    { all of these may throw }
    procedure Close;
    procedure Enqueue(View: TTagged);
    procedure Respond(Count: LongInt);
    procedure RespondWithNewView(View: TTagged);
    procedure PullInto(View: TTagged; Min: LongInt; Read: TReadRequest);
    procedure Error(Reason: TTagged); override;
    function CancelSteps(Reason: TTagged): TTagged; override;
    procedure PullSteps(Read: TReadRequest); override;
    procedure ReleaseSteps; override;
  end;

  { Whoever has the stream for itself. }
  TReadableStreamReader = class(TStreamObject)
  public
    IsBYOB: Boolean;
    { nil when it has let go }
    Stream: TReadableStream;
    { a promise that is settled when the stream is at its end }
    Closed: TTagged;
    Requests: TReadRequests;
    { throws if somebody else has the stream }
    constructor Create(ARealm: TRealm; AStream: TReadableStream; AIsBYOB: Boolean = False);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure Read(Request: TReadRequest);
    { with memory. Min: how many elements there have to be }
    procedure ReadInto(View: TTagged; Min: LongInt; Request: TReadRequest);
    procedure Release;
    procedure FailAll(Reason: TTagged);
  end;

  TReadableStream = class(TStreamObject)
  public
    State: TReadableStreamState;
    Controller: TReadableStreamController;
    { nil if nobody has it }
    Reader: TReadableStreamReader;
    StoredError: TTagged;
    { somebody has read from it or canceled it }
    IsDisturbed: Boolean;
    constructor Create(ARealm: TRealm);
    { One whose chunks come from Pascal. High: how many may wait. Throws what the source throws. }
    constructor CreateFrom(ARealm: TRealm; Source: TStreamSource; High: Double);
    { the same for one of bytes }
    constructor CreateBytes(ARealm: TRealm; Source: TStreamSource; High: Double = 0);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsLocked: Boolean;
    function IsBytes: Boolean;
    { how many reads wait }
    function ReadCount: LongInt;
    procedure AddRequest(Request: TReadRequest);
    function TakeRequest: TReadRequest;
    procedure Close;
    procedure Fail(Reason: TTagged);
    { a promise }
    function Cancel(Reason: TTagged): TTagged;
  end;

  { The answer of read(): a promise for an object with value and done. }
  TPromiseReadRequest = class(TReadRequest)
  public
    Promise: TTagged;
    constructor Create(Realm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
    procedure Error(Reason: TTagged); override;
  end;

procedure RegisterReadableStreams;

implementation

uses
  v8.builtins, v8.builtins_array_buffer, v8.builtins_typed_array, v8.contexts, v8.dictionary, v8.execution, v8.install,
  v8.isolate,
  v8.js_array_buffer, v8.js_objects, v8.object_, v8.promise, v8.roots, v8.string_, blink.idl;

const
  { what a controller waits for }
  kStarted = 0;
  kPulled = 1;
  kCanceled = 2;

  kBadChunk = 'Cannot enqueue a chunk into ';

{ --- both controllers --- }

procedure TReadableStreamController.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
  Visitor.Trace(Source);
end;

procedure TReadableStreamController.SetUp(AStream: TReadableStream; ASource: TStreamSource; AHighWaterMark: Double);
begin
  Stream := AStream;
  Source := ASource;
  HighWaterMark := AHighWaterMark;
  Stream.Controller := Self;
  After(AsPromise(Source.Start(Self)), kStarted);
end;

{ The source has started, or has done what was asked of it. }
procedure TReadableStreamController.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  if Step = kCanceled then
  begin
    if IsRejected then
      RejectPromise(Extra, Value)
    else
      Fulfill(Extra);
    Exit;
  end;
  if IsRejected then
  begin
    Error(Value);
    Exit;
  end;
  if Step = kStarted then
  begin
    FIsStarted := True;
    CallPullIfNeeded;
    Exit;
  end;
  FIsPulling := False;
  if FPullAgain then
  begin
    FPullAgain := False;
    CallPullIfNeeded;
  end;
end;

{ Asks the source for more if somebody waits or if there is room. While it is still busy with the last request, that is
  only remembered. }
procedure TReadableStreamController.CallPullIfNeeded;
begin
  if not ShouldCallPull then
    Exit;
  if FIsPulling then
  begin
    FPullAgain := True;
    Exit;
  end;
  FIsPulling := True;
  After(Source.Pull(Self), kPulled);
end;

function TReadableStreamController.ShouldCallPull: Boolean;
var
  Size: Double;
begin
  if not CanCloseOrEnqueue or not FIsStarted then
    Exit(False);
  Result := (Stream.ReadCount > 0) or (DesiredSize(Size) and (Size > 0));
end;

function TReadableStreamController.DesiredSize(out Size: Double): Boolean;
begin
  Size := 0;
  if Stream.State = TReadableStreamState.kReadable then
    Size := HighWaterMark - QueueSize;
  Result := Stream.State <> TReadableStreamState.kErrored;
end;

function TReadableStreamController.CanCloseOrEnqueue: Boolean;
begin
  Result := not IsCloseRequested and (Stream.State = TReadableStreamState.kReadable);
end;

{ The functions of the script are not needed any more, and with them all that they keep alive. }
procedure TReadableStreamController.ClearAlgorithms;
begin
  Source := nil;
end;

procedure TReadableStreamController.Error(Reason: TTagged);
begin
  if Stream.State <> TReadableStreamState.kReadable then
    Exit;
  ResetQueue;
  ClearAlgorithms;
  Stream.Fail(Reason);
end;

function TReadableStreamController.CancelSteps(Reason: TTagged): TTagged;
begin
  ResetQueue;
  if Source = nil then
    Exit(ResolvedPromise);
  Result := Source.Cancel(Self, Reason);
  ClearAlgorithms;
end;

procedure TReadableStreamController.ReleaseSteps;
begin
end;

{ --- the one for any values --- }

constructor TReadableStreamDefaultController.Create(ARealm: TRealm; ASize: TTagged);
begin
  inherited Create(ARealm);
  FQueue := TQueueWithSizes.Create;
  FSize := ASize;
end;

procedure TReadableStreamDefaultController.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FQueue);
  Visitor.TraceValue(FSize);
end;

function TReadableStreamDefaultController.IdlInterface: LongInt;
begin
  Result := iReadableStreamDefaultController;
end;

procedure TReadableStreamDefaultController.ResetQueue; begin FQueue.Reset; end;
function TReadableStreamDefaultController.QueueSize: Double; begin Result := FQueue.Total; end;
function TReadableStreamDefaultController.HasBackpressure: Boolean; begin Result := not ShouldCallPull; end;

procedure TReadableStreamDefaultController.ClearAlgorithms;
begin
  inherited ClearAlgorithms;
  FSize := UndefinedValue;
end;

{ What is in the queue can still be read. }
procedure TReadableStreamDefaultController.Close;
begin
  IsCloseRequested := True;
  if FQueue.IsEmpty then
  begin
    ClearAlgorithms;
    Stream.Close;
  end;
end;

{ Whoever waits gets the chunk at once; otherwise it goes into the queue. If its size cannot be had, the stream is
  broken, and whoever has put it in is told as well. }
procedure TReadableStreamDefaultController.Enqueue(Chunk: TTagged);

  procedure Add;
  begin
    FQueue.Enqueue(Chunk, SizeOfChunk(Realm, FSize, Chunk));
  end;

var
  Reason: TTagged;
begin
  if not CanCloseOrEnqueue then
    Exit;
  if Stream.ReadCount > 0 then
    Stream.TakeRequest.Chunk(Chunk)
  else if not RunInRealm(Realm, Add) then
  begin
    Reason := CaughtException;
    Error(Reason);
    Throw(Reason);
  end;
  CallPullIfNeeded;
end;

function TReadableStreamDefaultController.WhyNot: UnicodeString;
begin
  if IsCloseRequested then
    Result := kBadChunk + 'a readable stream that is closed or has been requested to be closed'
  else if Stream.State = TReadableStreamState.kErrored then
    Result := kBadChunk + 'an errored readable stream'
  else
    Result := kBadChunk + 'a closed readable stream';
end;

{ Somebody reads: from the queue if there is something in it. }
procedure TReadableStreamDefaultController.PullSteps(Request: TReadRequest);
var
  Chunk: TTagged;
begin
  if FQueue.IsEmpty then
  begin
    Stream.AddRequest(Request);
    CallPullIfNeeded;
    Exit;
  end;
  Chunk := FQueue.Dequeue;
  if IsCloseRequested and FQueue.IsEmpty then
  begin
    ClearAlgorithms;
    Stream.Close;
  end
  else
    CallPullIfNeeded;
  Request.Chunk(Chunk);
end;

{ --- memory that waits --- }

procedure TPullInto.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Buffer);
end;

function TPullInto.ElementSize: LongInt;
begin
  if IsDataView then
    Result := 1
  else
    Result := v8.js_array_buffer.ElementSize(Kind);
end;

function TPullInto.ViewOf(ABuffer: TTagged; Count: LongInt): TTagged;
begin
  if IsDataView then
    Result := Construct(Native(TNativeSlot.sDataViewFunction), [ABuffer, Smi(Offset), Smi(Count)])
  else
    Result := NewTypedArrayOn(Kind, ABuffer, Offset, Count div ElementSize);
end;

{ --- the request that a source sees --- }

procedure TReadableStreamBYOBRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Controller);
  Visitor.TraceValue(View);
end;

function TReadableStreamBYOBRequest.IdlInterface: LongInt;
begin
  Result := iReadableStreamBYOBRequest;
end;

{ --- the controller for bytes --- }

procedure TReadableByteStreamController.Trace(Visitor: TVisitor);
var
  I: LongInt;
  P: TPullInto;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FQueue) do
    Visitor.TraceValue(FQueue[I].Buffer);
  for P in FPending do
    Visitor.Trace(P);
  Visitor.Trace(FRequest);
end;

function TReadableByteStreamController.IdlInterface: LongInt;
begin
  Result := iReadableByteStreamController;
end;

function TReadableByteStreamController.QueueSize: Double; begin Result := FQueueSize; end;
function TReadableByteStreamController.HasPending: Boolean; begin Result := FPending <> nil; end;

procedure TReadableByteStreamController.ResetQueue;
begin
  FQueue := nil;
  FQueueSize := 0;
end;

function TReadableByteStreamController.ShouldCallPull: Boolean;
begin
  Result := inherited ShouldCallPull;
end;

procedure TReadableByteStreamController.AddToQueue(Buffer: TTagged; Offset, Length: LongInt);
var
  I: LongInt;
begin
  I := System.Length(FQueue);
  SetLength(FQueue, I + 1);
  FQueue[I].Buffer := Buffer;
  FQueue[I].Offset := Offset;
  FQueue[I].Length := Length;
  Inc(FQueueSize, Length);
end;

procedure TReadableByteStreamController.AddCopyToQueue(Buffer: TTagged; Offset, Length: LongInt);
var
  Copy_: TTagged;
begin
  Copy_ := NewPlainArrayBuffer(Length);
  Move(BufferData(Buffer)[Offset], BufferData(Copy_)^, Length);
  AddToQueue(Copy_, 0, Length);
end;

{ The reader that has brought this memory has let go. What is already in it is for the next one. }
procedure TReadableByteStreamController.AddDetachedToQueue(P: TPullInto);
begin
  if P.Filled > 0 then
    AddCopyToQueue(P.Buffer, P.Offset, P.Filled);
  ShiftPending;
end;

procedure TReadableByteStreamController.ShiftPending;
begin
  System.Delete(FPending, 0, 1);
end;

{ The object that the source has is worth nothing any more. }
procedure TReadableByteStreamController.InvalidateRequest;
begin
  if FRequest = nil then
    Exit;
  FRequest.Controller := nil;
  FRequest.View := NullValue;
  FRequest := nil;
end;

function TReadableByteStreamController.Request: TReadableStreamBYOBRequest;
var
  P: TPullInto;
begin
  if (FRequest = nil) and (FPending <> nil) then
  begin
    P := FPending[0];
    FRequest := TReadableStreamBYOBRequest.Create;
    FRequest.View := NewTypedArrayOn(TElementsKind.UINT8_ELEMENTS, P.Buffer, P.Offset + P.Filled, P.Length - P.Filled);
    FRequest.Controller := Self;
  end;
  Result := FRequest;
end;

procedure TReadableByteStreamController.Close;
var
  Reason: TTagged;
begin
  if not CanCloseOrEnqueue then
    Exit;
  if FQueueSize > 0 then
  begin
    IsCloseRequested := True;
    Exit;
  end;
  { Half a number cannot be given to anybody. }
  if (FPending <> nil) and (FPending[0].Filled mod FPending[0].ElementSize <> 0) then
  begin
    Reason := NewTypeError('Cannot close while responding');
    Error(Reason);
    Throw(Reason);
  end;
  ClearAlgorithms;
  Stream.Close;
end;

procedure TReadableByteStreamController.Error(Reason: TTagged);
begin
  if Stream.State <> TReadableStreamState.kReadable then
    Exit;
  InvalidateRequest;
  FPending := nil;
  inherited Error(Reason);
end;

{ The source gives a view of bytes, and loses its buffer with that. }
procedure TReadableByteStreamController.Enqueue(View: TTagged);
var
  Buffer, Moved: TTagged;
  Offset, Length: LongInt;
begin
  if not CanCloseOrEnqueue then
    Exit;
  Buffer := PJSTypedArray(At(View)).Buffer;
  Offset := ViewByteOffset(View);
  Length := ViewByteLength(View);
  if IsDetached(Buffer) then
    Throw(NewTypeError('buffer is detached'));
  Moved := TransferBuffer(Buffer);
  if FPending <> nil then
  begin
    if IsDetached(FPending[0].Buffer) then
      Throw(NewTypeError('first pending read''s buffer is detached'));
    InvalidateRequest;
    FPending[0].Buffer := TransferBuffer(FPending[0].Buffer);
    if FPending[0].ReaderType = kNoReader then
      AddDetachedToQueue(FPending[0]);
  end;
  if (Stream.Reader <> nil) and not Stream.Reader.IsBYOB then
  begin
    FillReads;
    if Stream.ReadCount = 0 then
      AddToQueue(Moved, Offset, Length)
    else
    begin
      { the memory that was made for this reader is not needed }
      if FPending <> nil then
        ShiftPending;
      Stream.TakeRequest.Chunk(NewTypedArrayOn(TElementsKind.UINT8_ELEMENTS, Moved, Offset, Length));
    end;
  end
  else
  begin
    AddToQueue(Moved, Offset, Length);
    if Stream.Reader <> nil then
      FillPending;
  end;
  CallPullIfNeeded;
end;

{ Moves bytes from the queue into the memory that waits. True if that has enough then. More than whole numbers are only
  taken if there is not enough in any case. }
function TReadableByteStreamController.FillFromQueue(P: TPullInto): Boolean;
var
  Remaining, Most, Whole, Count: LongInt;
begin
  if IsDetached(P.Buffer) then
    Throw(NewTypeError('buffer is detached'));
  Remaining := P.Length - P.Filled;
  if FQueueSize < Remaining then
    Remaining := FQueueSize;
  Most := P.Filled + Remaining;
  Whole := Most - Most mod P.ElementSize;
  Result := Whole >= P.MinimumFill;
  if Result then
    Remaining := Whole - P.Filled;
  while Remaining > 0 do
  begin
    Count := FQueue[0].Length;
    if Count > Remaining then
      Count := Remaining;
    Move(BufferData(FQueue[0].Buffer)[FQueue[0].Offset], BufferData(P.Buffer)[P.Offset + P.Filled], Count);
    if Count = FQueue[0].Length then
      System.Delete(FQueue, 0, 1)
    else
    begin
      Inc(FQueue[0].Offset, Count);
      Dec(FQueue[0].Length, Count);
    end;
    Dec(FQueueSize, Count);
    Inc(P.Filled, Count);
    Dec(Remaining, Count);
  end;
end;

{ Serves those who wait with memory, one after the other, as long as there are bytes. }
procedure TReadableByteStreamController.FillPending;

  procedure Run;
  var
    P: TPullInto;
  begin
    while (FPending <> nil) and (FQueueSize > 0) do
    begin
      P := FPending[0];
      if FillFromQueue(P) then
      begin
        ShiftPending;
        Commit(P);
      end
      else
        Break;
    end;
  end;

begin
  if not RunInRealm(Realm, Run) then
    Error(CaughtException);
end;

{ The same for those who wait without. }
procedure TReadableByteStreamController.FillReads;
begin
  while (Stream.ReadCount > 0) and (FQueueSize > 0) do
    FillRead(Stream.TakeRequest);
end;

{ Gives the first piece of the queue as it is. }
procedure TReadableByteStreamController.FillRead(Request: TReadRequest);
var
  Buffer: TTagged;
  Offset, Length: LongInt;
begin
  Buffer := FQueue[0].Buffer;
  Offset := FQueue[0].Offset;
  Length := FQueue[0].Length;
  System.Delete(FQueue, 0, 1);
  Dec(FQueueSize, Length);
  QueueIsLess;
  Request.Chunk(NewTypedArrayOn(TElementsKind.UINT8_ELEMENTS, Buffer, Offset, Length));
end;

{ Bytes have gone out. If these were the last ones, that may be the end. }
procedure TReadableByteStreamController.QueueIsLess;
begin
  if (FQueueSize = 0) and IsCloseRequested then
  begin
    ClearAlgorithms;
    Stream.Close;
  end
  else
    CallPullIfNeeded;
end;

{ Gives the memory back to its reader, with what is in it. }
procedure TReadableByteStreamController.Commit(P: TPullInto);
var
  IsDone: Boolean;
  View: TTagged;
  Request: TReadRequest;
begin
  IsDone := Stream.State = TReadableStreamState.kClosed;
  View := P.ViewOf(TransferBuffer(P.Buffer), P.Filled);
  Request := Stream.TakeRequest;
  if IsDone then
    Request.Close(View)
  else
    Request.Chunk(View);
end;

{ The source says that it has written Count bytes into the memory of byobRequest. }
procedure TReadableByteStreamController.Respond(Count: LongInt);
begin
  if Stream.State = TReadableStreamState.kClosed then
  begin
    if Count <> 0 then
      Throw(NewTypeError('bytes written is not 0'));
  end
  else
  begin
    if Count = 0 then
      Throw(NewTypeError('bytes written is 0'));
    if Int64(FPending[0].Filled) + Count > FPending[0].Length then
      Throw(NewRangeError('available read buffer is too small for specified number of bytes'));
  end;
  FPending[0].Buffer := TransferBuffer(FPending[0].Buffer);
  RespondNow(Count);
end;

{ The same, but the source has moved the buffer meanwhile, for example to a worker and back. It must be the same place
  in a buffer of the same size. }
procedure TReadableByteStreamController.RespondWithNewView(View: TTagged);
var
  Buffer: TTagged;
  Length: LongInt;
  P: TPullInto;
begin
  P := FPending[0];
  Buffer := PJSTypedArray(At(View)).Buffer;
  Length := ViewByteLength(View);
  if Stream.State = TReadableStreamState.kClosed then
  begin
    if Length <> 0 then
      Throw(NewTypeError('view''s byte length is not 0'));
  end
  else if Length = 0 then
    Throw(NewTypeError('view''s byte length is 0'));
  if P.Offset + P.Filled <> ViewByteOffset(View) then
    Throw(NewRangeError('supplied view''s byte offset doesn''t match the expected value'));
  if P.BufferLength <> BufferLength(Buffer) then
    Throw(NewRangeError('buffer byte lengths are not equal'));
  if Int64(P.Filled) + Length > P.Length then
    Throw(NewRangeError('supplied view is too large for the read buffer'));
  P.Buffer := TransferBuffer(Buffer);
  RespondNow(Length);
end;

procedure TReadableByteStreamController.RespondNow(Count: LongInt);
var
  P: TPullInto;
  Rest: LongInt;
begin
  P := FPending[0];
  InvalidateRequest;
  if Stream.State = TReadableStreamState.kClosed then
  begin
    { The stream has ended while the source had the memory. All get theirs back. }
    if P.ReaderType = kNoReader then
      ShiftPending;
    if (Stream.Reader <> nil) and Stream.Reader.IsBYOB then
      while Stream.ReadCount > 0 do
      begin
        P := FPending[0];
        ShiftPending;
        Commit(P);
      end;
  end
  else
  begin
    Inc(P.Filled, Count);
    if P.ReaderType = kNoReader then
    begin
      AddDetachedToQueue(P);
      FillPending;
    end
    else if P.Filled >= P.MinimumFill then
    begin
      ShiftPending;
      { What does not make a whole number any more goes back into the queue. }
      Rest := P.Filled mod P.ElementSize;
      if Rest > 0 then
        AddCopyToQueue(P.Buffer, P.Offset + P.Filled - Rest, Rest);
      Dec(P.Filled, Rest);
      Commit(P);
      FillPending;
    end;
  end;
  CallPullIfNeeded;
end;

{ A reader brings a view of its own memory. }
procedure TReadableByteStreamController.PullInto(View: TTagged; Min: LongInt; Read: TReadRequest);
var
  P: TPullInto;
  IsFull: Boolean;
  Reason: TTagged;

  procedure Take;
  begin
    P.Buffer := TransferBuffer(PJSTypedArray(At(View)).Buffer);
  end;

  procedure Fill;
  begin
    IsFull := FillFromQueue(P);
  end;

begin
  P := TPullInto.Create;
  P.IsDataView := TypeOf(View) = TInstanceType.JS_DATA_VIEW;
  if not P.IsDataView then
    P.Kind := KindOf(View);
  P.Offset := ViewByteOffset(View);
  P.Length := ViewByteLength(View);
  P.MinimumFill := Min * P.ElementSize;
  P.ReaderType := kByobReader;
  if not RunInRealm(Realm, Take) then
  begin
    Read.Error(CaughtException);
    Exit;
  end;
  P.BufferLength := BufferLength(P.Buffer);
  if FPending <> nil then
  begin
    SetLength(FPending, System.Length(FPending) + 1);
    FPending[High(FPending)] := P;
    Stream.AddRequest(Read);
    Exit;
  end;
  if Stream.State = TReadableStreamState.kClosed then
  begin
    Read.Close(P.ViewOf(P.Buffer, 0));
    Exit;
  end;
  if FQueueSize > 0 then
  begin
    if not RunInRealm(Realm, Fill) then
    begin
      Error(CaughtException);
      Exit;
    end;
    if IsFull then
    begin
      View := P.ViewOf(TransferBuffer(P.Buffer), P.Filled);
      QueueIsLess;
      Read.Chunk(View);
      Exit;
    end;
    { There will never be enough. }
    if IsCloseRequested then
    begin
      Reason := NewTypeError('close requested');
      Error(Reason);
      Read.Error(Reason);
      Exit;
    end;
  end;
  SetLength(FPending, 1);
  FPending[0] := P;
  Stream.AddRequest(Read);
  CallPullIfNeeded;
end;

function TReadableByteStreamController.CancelSteps(Reason: TTagged): TTagged;
begin
  InvalidateRequest;
  FPending := nil;
  Result := inherited CancelSteps(Reason);
end;

{ A reader without memory. If the source wants some, it is made here. }
procedure TReadableByteStreamController.PullSteps(Read: TReadRequest);
var
  P: TPullInto;
begin
  if FQueueSize > 0 then
  begin
    FillRead(Read);
    Exit;
  end;
  if AutoAllocateChunkSize > 0 then
  begin
    P := TPullInto.Create;
    P.Buffer := NewPlainArrayBuffer(AutoAllocateChunkSize);
    P.BufferLength := AutoAllocateChunkSize;
    P.Length := AutoAllocateChunkSize;
    P.MinimumFill := 1;
    P.Kind := TElementsKind.UINT8_ELEMENTS;
    P.ReaderType := kDefaultReader;
    SetLength(FPending, System.Length(FPending) + 1);
    FPending[High(FPending)] := P;
  end;
  Stream.AddRequest(Read);
  CallPullIfNeeded;
end;

{ The source may be writing into the first one just now, so that one stays, but belongs to nobody. }
procedure TReadableByteStreamController.ReleaseSteps;
begin
  if FPending = nil then
    Exit;
  FPending[0].ReaderType := kNoReader;
  SetLength(FPending, 1);
end;

{ --- readers --- }

constructor TReadableStreamReader.Create(ARealm: TRealm; AStream: TReadableStream; AIsBYOB: Boolean);
const
  kNames: array[Boolean] of UnicodeString = ('Default', 'BYOB');
begin
  inherited Create(ARealm);
  IsBYOB := AIsBYOB;
  if AStream.IsLocked then
    Throw(NewTypeError('ReadableStream' + kNames[AIsBYOB] + 'Reader constructor can only accept readable streams ' +
      'that are not yet locked to a reader'));
  if IsBYOB and not AStream.IsBytes then
    Throw(NewTypeError('Cannot use a BYOB reader with a non-byte stream'));
  Stream := AStream;
  Stream.Reader := Self;
  Closed := NewPromiseIn(Realm);
  case Stream.State of
    kClosed: Fulfill(Closed);
    kErrored: RejectSilently(Closed, Stream.StoredError);
  end;
end;

procedure TReadableStreamReader.Trace(Visitor: TVisitor);
var
  R: TReadRequest;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
  Visitor.TraceValue(Closed);
  for R in Requests do
    Visitor.Trace(R);
end;

function TReadableStreamReader.IdlInterface: LongInt;
begin
  if IsBYOB then
    Result := iReadableStreamBYOBReader
  else
    Result := iReadableStreamDefaultReader;
end;

procedure TReadableStreamReader.Read(Request: TReadRequest);
begin
  Stream.IsDisturbed := True;
  case Stream.State of
    kClosed: Request.Close(UndefinedValue);
    kErrored: Request.Error(Stream.StoredError);
  else
    Stream.Controller.PullSteps(Request);
  end;
end;

procedure TReadableStreamReader.ReadInto(View: TTagged; Min: LongInt; Request: TReadRequest);
begin
  Stream.IsDisturbed := True;
  if Stream.State = kErrored then
    Request.Error(Stream.StoredError)
  else
    TReadableByteStreamController(Stream.Controller).PullInto(View, Min, Request);
end;

{ Lets go. Reads that still wait get an error, but the chunks stay for the next reader. }
procedure TReadableStreamReader.Release;
begin
  if Stream.State <> TReadableStreamState.kReadable then
    Closed := NewPromise;
  RejectSilently(Closed, NewTypeError('This readable stream reader has been released and cannot be used to monitor ' +
    'the stream''s state'));
  Stream.Controller.ReleaseSteps;
  Stream.Reader := nil;
  Stream := nil;
  if IsBYOB then
    FailAll(NewTypeError('Releasing BYOB reader'))
  else
    FailAll(NewTypeError('Releasing Default reader'));
end;

procedure TReadableStreamReader.FailAll(Reason: TTagged);
var
  List: TReadRequests;
  R: TReadRequest;
begin
  List := Requests;
  Requests := nil;
  for R in List do
    R.Error(Reason);
end;

{ --- the stream --- }

constructor TReadableStream.Create(ARealm: TRealm);
begin
  inherited Create(ARealm);
  StoredError := UndefinedValue;
end;

constructor TReadableStream.CreateFrom(ARealm: TRealm; Source: TStreamSource; High: Double);
begin
  Create(ARealm);
  TReadableStreamDefaultController.Create(ARealm, UndefinedValue).SetUp(Self, Source, High);
end;

constructor TReadableStream.CreateBytes(ARealm: TRealm; Source: TStreamSource; High: Double);
begin
  Create(ARealm);
  TReadableByteStreamController.Create(ARealm).SetUp(Self, Source, High);
end;

procedure TReadableStream.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Controller);
  Visitor.Trace(Reader);
  Visitor.TraceValue(StoredError);
end;

function TReadableStream.IdlInterface: LongInt; begin Result := iReadableStream; end;
function TReadableStream.IsLocked: Boolean; begin Result := Reader <> nil; end;
function TReadableStream.IsBytes: Boolean; begin Result := Controller is TReadableByteStreamController; end;

function TReadableStream.ReadCount: LongInt;
begin
  if Reader = nil then
    Result := 0
  else
    Result := Length(Reader.Requests);
end;

procedure TReadableStream.AddRequest(Request: TReadRequest);
begin
  SetLength(Reader.Requests, Length(Reader.Requests) + 1);
  Reader.Requests[High(Reader.Requests)] := Request;
end;

function TReadableStream.TakeRequest: TReadRequest;
begin
  Result := Reader.Requests[0];
  System.Delete(Reader.Requests, 0, 1);
end;

{ There is nothing more to read. Readers with memory of their own are told later, by the source with respond(0), as it
  may still have that memory. }
procedure TReadableStream.Close;
var
  List: TReadRequests;
  R: TReadRequest;
begin
  State := kClosed;
  if Reader = nil then
    Exit;
  Fulfill(Reader.Closed);
  if Reader.IsBYOB then
    Exit;
  List := Reader.Requests;
  Reader.Requests := nil;
  for R in List do
    R.Close(UndefinedValue);
end;

procedure TReadableStream.Fail(Reason: TTagged);
begin
  State := kErrored;
  StoredError := Reason;
  if Reader = nil then
    Exit;
  RejectSilently(Reader.Closed, Reason);
  Reader.FailAll(Reason);
end;

{ Nobody wants the rest. }
function TReadableStream.Cancel(Reason: TTagged): TTagged;
var
  List: TReadRequests;
  R: TReadRequest;
begin
  IsDisturbed := True;
  if State = kClosed then
    Exit(ResolvedPromise);
  if State = kErrored then
    Exit(RejectedWith(StoredError));
  Close;
  if (Reader <> nil) and Reader.IsBYOB then
  begin
    List := Reader.Requests;
    Reader.Requests := nil;
    for R in List do
      R.Close(UndefinedValue);
  end;
  Result := NewPromiseIn(Realm);
  Controller.After(Controller.CancelSteps(Reason), kCanceled, Result);
end;

{ --- the answer of read --- }

constructor TPromiseReadRequest.Create(Realm: TRealm);
begin
  Promise := NewPromiseIn(Realm);
end;

procedure TPromiseReadRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Promise);
end;

procedure TPromiseReadRequest.Chunk(Value: TTagged);
begin
  ResolvePromise(Promise, NewIteratorResult(Value, False));
end;

procedure TPromiseReadRequest.Close(View: TTagged);
begin
  ResolvePromise(Promise, NewIteratorResult(View, True));
end;

procedure TPromiseReadRequest.Error(Reason: TTagged);
begin
  RejectPromise(Promise, Reason);
end;

{ --- for await --- }

type
  { What a loop "for await" takes its chunks from. The calls of next() and return() are done one after the other. After
    bindings/core/v8/async_iterable.cc. }
  TStreamIterator = class(TStreamObject)
  public
    Reader: TReadableStreamReader;
    PreventsCancel, IsFinished: Boolean;
    { the promise of the last call, or 0 }
    Ongoing: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    { all of these give a promise }
    function Next: TTagged;
    function Return(Value: TTagged): TTagged;
    function RunNext: TTagged;
    function RunReturn(Value: TTagged): TTagged;
  end;

  { Undefined instead of an object with value and done says that this was the end. }
  TIteratorRequest = class(TPromiseReadRequest)
  public
    Iterator: TStreamIterator;
    procedure Trace(Visitor: TVisitor); override;
    procedure Close(View: TTagged); override;
    procedure Error(Reason: TTagged); override;
  end;

const
  { what an iterator waits for }
  kNextTurn = 0;
  kReturnTurn = 1;
  kNextIsDone = 2;
  kHasReturned = 3;

var
  NextId, ReturnId: LongInt;

procedure TIteratorRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Iterator);
end;

procedure TIteratorRequest.Close(View: TTagged);
begin
  Iterator.Reader.Release;
  Fulfill(Promise);
end;

procedure TIteratorRequest.Error(Reason: TTagged);
begin
  Iterator.Reader.Release;
  inherited Error(Reason);
end;

procedure TStreamIterator.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Reader);
  Visitor.TraceValue(Ongoing);
end;

function TStreamIterator.Next: TTagged;
begin
  if Ongoing <> 0 then
  begin
    Result := NewPromiseIn(Realm);
    After(Ongoing, kNextTurn, Result);
  end
  else
    Result := RunNext;
  Ongoing := Result;
end;

function TStreamIterator.Return(Value: TTagged): TTagged;
begin
  if Ongoing <> 0 then
  begin
    Result := NewPromiseIn(Realm);
    After(Ongoing, kReturnTurn, NewArrayOf([Result, Value]));
  end
  else
    Result := RunReturn(Value);
  Ongoing := Result;
  Result := NewPromiseIn(Realm);
  After(Ongoing, kHasReturned, NewArrayOf([Result, Value]));
end;

function TStreamIterator.RunNext: TTagged;
var
  Request: TIteratorRequest;
begin
  if IsFinished then
    Exit(AsPromise(NewIteratorResult(UndefinedValue, True)));
  Request := TIteratorRequest.Create(Realm);
  Request.Iterator := Self;
  Reader.Read(Request);
  Result := NewPromiseIn(Realm);
  After(Request.Promise, kNextIsDone, Result);
end;

{ The loop has ended early, with break or an exception: the rest of the stream is canceled, unless the script has asked
  for values(...) with preventCancel. }
function TStreamIterator.RunReturn(Value: TTagged): TTagged;
var
  Canceled: TTagged;
begin
  if IsFinished then
    Exit(AsPromise(NewIteratorResult(Value, True)));
  IsFinished := True;
  Canceled := UndefinedValue;
  if not PreventsCancel then
    Canceled := Reader.Stream.Cancel(Value);
  Reader.Release;
  Result := NewPromiseIn(Realm);
  ResolvePromise(Result, Canceled);
end;

procedure TStreamIterator.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  case Step of
    { The call before is done, however it went. }
    kNextTurn:
      ResolvePromise(Extra, RunNext);
    kReturnTurn:
      ResolvePromise(FixedArray(Extra).Items[0], RunReturn(FixedArray(Extra).Items[1]));
    kNextIsDone:
      begin
        Ongoing := 0;
        IsFinished := IsFinished or IsRejected or (Value = UndefinedValue);
        if IsRejected then
          RejectPromise(Extra, Value)
        else if Value = UndefinedValue then
          ResolvePromise(Extra, NewIteratorResult(UndefinedValue, True))
        else
          ResolvePromise(Extra, Value);
      end;
    kHasReturned:
      if IsRejected then
        RejectPromise(FixedArray(Extra).Items[0], Value)
      else
        ResolvePromise(FixedArray(Extra).Items[0], NewIteratorResult(FixedArray(Extra).Items[1], True));
  end;
end;

{ An error is a rejected promise here too. }
function IteratorOf(V: TTagged): TStreamIterator;
var
  Obj: TScriptWrappable;
begin
  Obj := Unwrap(V);
  if Obj is TStreamIterator then
    Result := TStreamIterator(Obj)
  else
    Result := nil;
end;

function IteratorNext(const A: TArguments): TTagged;
begin
  if IteratorOf(A.Receiver) = nil then
    Exit(RejectedWith(NewTypeError('Illegal invocation')));
  Result := IteratorOf(A.Receiver).Next;
end;

function IteratorReturn(const A: TArguments): TTagged;
begin
  if IteratorOf(A.Receiver) = nil then
    Exit(RejectedWith(NewTypeError('Illegal invocation')));
  Result := IteratorOf(A.Receiver).Return(A[0]);
end;

{ The prototype of such iterators; each page has one. }
procedure MakeIterators(Realm: TRealm; Prototype: TTagged);
var
  P: TTagged;

  procedure Add(Name: PAnsiChar; Id, Length: LongInt);
  begin
    AddProperty(P, KeyOfName(InternalizeAscii(Name)), NewBuiltinClosure(Id, InternalizeAscii(Name), Length, 0), 0);
  end;

begin
  P := NewObjectWithPrototype(Native(TNativeSlot.sAsyncIteratorPrototype));
  Add('next', NextId, 0);
  Add('return', ReturnId, 1);
  AddProperty(P, KeyOfName(Sym[yToStringTag]), InternalizeAscii('ReadableStream AsyncIterator'), kDontEnum or
    kReadOnly);
  Realm.AsyncIteratorPrototype := P;
  { The method for "for await" is the same function as values. }
  AddProperty(Prototype, KeyOfName(Sym[yAsyncIterator]), GetProperty(Prototype, InternalizeAscii('values')),
    kDontEnum);
end;

{ values(options). }
procedure GetValues(C: TCall);
var
  I: TStreamIterator;
  Carrier: TTagged;
begin
  I := TStreamIterator.Create(C.Realm);
  I.Reader := TReadableStreamReader.Create(C.Realm, TReadableStream(C.This));
  I.PreventsCancel := C.Args[0].FieldFlag('preventCancel');
  Carrier := I.Carrier;
  SetPrototypeOf(Carrier, C.Realm.AsyncIteratorPrototype, TShouldThrow.kDontThrow);
  C.ReturnValue(Carrier);
end;

{ --- the source that a script has given --- }

type
  { An object with the methods start, pull and cancel, as "new ReadableStream" takes it. }
  TScriptSource = class(TStreamSource)
  public
    Realm: TRealm;
    Obj, Start_, Pull_, Cancel_: TTagged;
    { Chromium reads start only when it is needed, except for a stream of bytes }
    HasStart: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function Start(Controller: TStreamObject): TTagged; override;
    function Pull(Controller: TStreamObject): TTagged; override;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

procedure TScriptSource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.TraceValue(Obj);
  Visitor.TraceValue(Start_);
  Visitor.TraceValue(Pull_);
  Visitor.TraceValue(Cancel_);
end;

function TScriptSource.Start(Controller: TStreamObject): TTagged;
begin
  if not HasStart then
    Start_ := MethodFrom(Obj, 'start', 'underlyingSource.start');
  Result := CallOrThrow(Realm, Start_, Obj, [Controller.Carrier]);
end;

function TScriptSource.Pull(Controller: TStreamObject): TTagged;
begin
  Result := PromiseCall(Realm, Pull_, Obj, [Controller.Carrier]);
end;

function TScriptSource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Result := PromiseCall(Realm, Cancel_, Obj, [Reason, Controller.Carrier]);
end;

{ --- for scripts --- }

{ The members of a dictionary are read in the order of the alphabet, and each is checked at once. }
procedure ReadByteSource(S: TScriptSource; Controller: TReadableByteStreamController);
var
  V: TTagged;
  Size: Double;
begin
  V := GetProperty(S.Obj, InternalizeAscii('autoAllocateChunkSize'));
  Size := -1;
  if V <> UndefinedValue then
  begin
    Size := ToNumberValue(V);
    if not (Abs(Size) <= kMaxSafeInteger) or (Size <= -1) then
      Throw(NewTypeError('Failed to read the ''autoAllocateChunkSize'' property from ''UnderlyingSource'': Value is ' +
        'outside the ''unsigned long long'' value range.'));
    Size := Int(Size);
  end;
  S.Cancel_ := MethodFrom(S.Obj, 'cancel', 'underlyingSource.cancel');
  S.Pull_ := MethodFrom(S.Obj, 'pull', 'underlyingSource.pull');
  S.Start_ := MethodFrom(S.Obj, 'start', 'underlyingSource.start');
  S.HasStart := True;
  if Size = 0 then
    Throw(NewTypeError('autoAllocateChunkSize cannot be 0'));
  if Size > kMaximumByteLength then
    Size := kMaximumByteLength;
  if Size > 0 then
    Controller.AutoAllocateChunkSize := Trunc(Size);
end;

{ new ReadableStream(underlyingSource, strategy). }
procedure NewStream(C: TCall);
var
  Stream: TReadableStream;
  Source: TScriptSource;
  Strategy: TStrategy;
  Kind: TTagged;
  High_: Double;
  Bytes: TReadableByteStreamController;
begin
  Stream := TReadableStream.Create(C.Realm);
  Source := TScriptSource.Create;
  Source.Realm := C.Realm;
  Source.Start_ := UndefinedValue;
  Source.Obj := ObjectFrom(C.Value(0));
  Strategy := StrategyFrom(C.Value(1));
  Kind := GetProperty(Source.Obj, InternalizeAscii('type'));
  if Kind <> UndefinedValue then
  begin
    if not StringEquals(ToString(Kind), InternalizeAscii('bytes')) then
      Throw(NewRangeError('Invalid type is specified'));
    Bytes := TReadableByteStreamController.Create(C.Realm);
    ReadByteSource(Source, Bytes);
    if Strategy.Size <> UndefinedValue then
      Throw(NewRangeError('Cannot create byte stream with size() defined on the strategy'));
    High_ := HighWaterMarkOf(Strategy, 0);
    Bytes.SetUp(Stream, Source, High_);
  end
  else
  begin
    CheckSize(Strategy);
    High_ := HighWaterMarkOf(Strategy, 1);
    Source.Pull_ := MethodFrom(Source.Obj, 'pull', 'underlyingSource.pull');
    Source.Cancel_ := MethodFrom(Source.Obj, 'cancel', 'underlyingSource.cancel');
    TReadableStreamDefaultController.Create(C.Realm, Strategy.Size).SetUp(Stream, Source, High_);
  end;
  C.Return(Stream);
end;

procedure GetLocked(C: TCall); begin C.ReturnFlag(TReadableStream(C.This).IsLocked); end;

procedure CancelStream(C: TCall);
begin
  if TReadableStream(C.This).IsLocked then
    C.ThrowType('Cannot cancel a locked stream')
  else
    C.ReturnValue(TReadableStream(C.This).Cancel(C.Value(0)));
end;

{ getReader(options). }
procedure GetReader(C: TCall);
begin
  { It belongs to the page of the stream, whichever page the method comes from. }
  C.ReturnValue(TReadableStreamReader.Create(TReadableStream(C.This).Realm, TReadableStream(C.This),
    C.Args[0].Field('mode') <> nil).Carrier);
end;

{ new ReadableStreamDefaultReader(stream), and the other one. }
procedure NewReader(C: TCall);
begin
  C.Return(TReadableStreamReader.Create(C.Realm, TReadableStream(C.Obj(0)), C.Interface_ = iReadableStreamBYOBReader));
end;

procedure GetClosed(C: TCall); begin C.ReturnValue(TReadableStreamReader(C.This).Closed); end;

procedure CancelReader(C: TCall);
begin
  if TReadableStreamReader(C.This).Stream = nil then
    C.ThrowType('This readable stream reader has been released and cannot be used to cancel its previous owner stream')
  else
    C.ReturnValue(TReadableStreamReader(C.This).Stream.Cancel(C.Value(0)));
end;

procedure ReleaseReader(C: TCall);
begin
  if TReadableStreamReader(C.This).Stream <> nil then
    TReadableStreamReader(C.This).Release;
end;

const
  kReleased = 'This readable stream reader has been released and cannot be used to read from its previous owner stream';

procedure ReadChunk(C: TCall);
var
  Request: TPromiseReadRequest;
begin
  if TReadableStreamReader(C.This).Stream = nil then
  begin
    C.ThrowType(kReleased);
    Exit;
  end;
  Request := TPromiseReadRequest.Create(TStreamObject(C.This).Realm);
  TReadableStreamReader(C.This).Read(Request);
  C.ReturnValue(Request.Promise);
end;

{ read(view, options) of a reader that brings its memory. }
procedure ReadChunkInto(C: TCall);
const
  kUnusable = 'This readable stream reader cannot be used to read as the ';
var
  View, Buffer: TTagged;
  Min: Int64;
  Size: LongInt;
  Request: TPromiseReadRequest;
begin
  View := C.Value(0);
  Buffer := PJSTypedArray(At(View)).Buffer;
  if ViewByteLength(View) = 0 then
  begin
    C.ThrowType(kUnusable + 'view has byte length equal to 0');
    Exit;
  end;
  if BufferLength(Buffer) = 0 then
  begin
    C.ThrowType(kUnusable + 'viewed array buffer has 0 byte length');
    Exit;
  end;
  Min := C.Args[1].FieldInt('min');
  if Min = 0 then
  begin
    C.ThrowType('min cannot be 0');
    Exit;
  end;
  Size := 1;
  if TypeOf(View) <> TInstanceType.JS_DATA_VIEW then
    Size := ElementSize(KindOf(View));
  if (Min < 0) or (Min > ViewByteLength(View) div Size) then
  begin
    C.ThrowRange('min cannot be larger than view''s length');
    Exit;
  end;
  if TReadableStreamReader(C.This).Stream = nil then
  begin
    C.ThrowType(kReleased);
    Exit;
  end;
  Request := TPromiseReadRequest.Create(TStreamObject(C.This).Realm);
  TReadableStreamReader(C.This).ReadInto(View, Min, Request);
  C.ReturnValue(Request.Promise);
end;

{ --- controllers for scripts --- }

procedure GetDesiredSize(C: TCall);
var
  Size: Double;
begin
  if TReadableStreamController(C.This).DesiredSize(Size) then
    C.ReturnNumber(Size)
  else
    C.ReturnNull;
end;

procedure CloseController(C: TCall);
var
  D: TReadableStreamDefaultController;
begin
  D := TReadableStreamDefaultController(C.This);
  if D.CanCloseOrEnqueue then
    D.Close
  else if D.IsCloseRequested then
    C.ThrowType('Cannot close a readable stream that has already been requested to be closed')
  else
    C.ThrowType('Cannot close an errored readable stream');
end;

procedure EnqueueChunk(C: TCall);
begin
  if TReadableStreamDefaultController(C.This).CanCloseOrEnqueue then
    TReadableStreamDefaultController(C.This).Enqueue(C.Value(0))
  else
    C.ThrowType(TReadableStreamDefaultController(C.This).WhyNot);
end;

procedure FailController(C: TCall); begin TReadableStreamController(C.This).Error(C.Value(0)); end;

procedure CloseBytes(C: TCall);
var
  B: TReadableByteStreamController;
begin
  B := TReadableByteStreamController(C.This);
  if B.IsCloseRequested then
    C.ThrowType('Cannot close a readable stream that has already been requested to be closed')
  else if B.Stream.State <> TReadableStreamState.kReadable then
    C.ThrowType('Cannot close a readable stream that is not readable')
  else
    B.Close;
end;

procedure EnqueueBytes(C: TCall);
var
  B: TReadableByteStreamController;
  View: TTagged;
begin
  B := TReadableByteStreamController(C.This);
  View := C.Value(0);
  if ViewByteLength(View) = 0 then
    C.ThrowType('chunk is empty')
  else if BufferLength(PJSTypedArray(At(View)).Buffer) = 0 then
    C.ThrowType('chunk''s buffer is empty')
  else if B.IsCloseRequested then
    C.ThrowType('close requested already')
  else if B.Stream.State <> TReadableStreamState.kReadable then
    C.ThrowType('stream is not readable')
  else
    B.Enqueue(View);
end;

procedure GetRequest(C: TCall); begin C.Return(TReadableByteStreamController(C.This).Request); end;

procedure GetRequestView(C: TCall); begin C.ReturnValue(TReadableStreamBYOBRequest(C.This).View); end;

const
  kTooLate = 'Cannot respond to an invalidated ReadableStreamBYOBRequest';

procedure Respond(C: TCall);
var
  R: TReadableStreamBYOBRequest;
  Count: Double;
begin
  R := TReadableStreamBYOBRequest(C.This);
  if R.Controller = nil then
    C.ThrowType(kTooLate)
  else if IsDetached(PJSTypedArray(At(R.View)).Buffer) then
    C.ThrowType('ArrayBufferView is detached')
  else
  begin
    Count := C.Number(0);
    if Count > High(LongInt) then
      Count := High(LongInt);
    R.Controller.Respond(Trunc(Count));
  end;
end;

procedure RespondWithNewView(C: TCall);
var
  R: TReadableStreamBYOBRequest;
begin
  R := TReadableStreamBYOBRequest(C.This);
  if R.Controller = nil then
    C.ThrowType(kTooLate)
  else if IsDetached(PJSTypedArray(At(C.Value(0))).Buffer) then
    C.ThrowType('ViewedArrayBuffer is detached')
  else
    R.Controller.RespondWithNewView(C.Value(0));
end;

procedure RegisterReadableStreams;
begin
  NextId := RegisterBuiltin(IteratorNext);
  ReturnId := RegisterBuiltin(IteratorReturn);
  SpecialHandlers(iReadableStream).Complete := MakeIterators;
  Method(ReadableStream_constructor, NewStream);
  Getter(ReadableStream_locked, GetLocked);
  Method(ReadableStream_cancel, CancelStream);
  Method(ReadableStream_getReader, GetReader);
  Method(ReadableStream_values, GetValues);
  Method(ReadableStreamDefaultReader_constructor, NewReader);
  Method(ReadableStreamBYOBReader_constructor, NewReader);
  Getter(ReadableStreamGenericReader_closed, GetClosed);
  Method(ReadableStreamGenericReader_cancel, CancelReader);
  Method(ReadableStreamDefaultReader_read, ReadChunk);
  Method(ReadableStreamDefaultReader_releaseLock, ReleaseReader);
  Method(ReadableStreamBYOBReader_read, ReadChunkInto);
  Method(ReadableStreamBYOBReader_releaseLock, ReleaseReader);
  Getter(ReadableStreamDefaultController_desiredSize, GetDesiredSize);
  Method(ReadableStreamDefaultController_close, CloseController);
  Method(ReadableStreamDefaultController_enqueue, EnqueueChunk);
  Method(ReadableStreamDefaultController_error, FailController);
  Getter(ReadableByteStreamController_byobRequest, GetRequest);
  Getter(ReadableByteStreamController_desiredSize, GetDesiredSize);
  Method(ReadableByteStreamController_close, CloseBytes);
  Method(ReadableByteStreamController_enqueue, EnqueueBytes);
  Method(ReadableByteStreamController_error, FailController);
  Getter(ReadableStreamBYOBRequest_view, GetRequestView);
  Method(ReadableStreamBYOBRequest_respond, Respond);
  Method(ReadableStreamBYOBRequest_respondWithNewView, RespondWithNewView);
end;

end.
