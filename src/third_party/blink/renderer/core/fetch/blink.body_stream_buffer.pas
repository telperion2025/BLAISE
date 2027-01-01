{ blink.body_stream_buffer - bytes of Pascal as a stream for scripts, and streams of scripts as bytes for Pascal. After
  core/fetch/body_stream_buffer.cc and readable_stream_bytes_consumer.cc of Blink, Chromium 150.0.7871.323. Copyright
  2015 and 2016 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: all bytes that do not come from a script are there already when the stream is made. }
unit blink.body_stream_buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}{$scopedenums on}

interface

uses
  v8.objects, blink.heap, blink.miscellaneous_operations, blink.readable_stream, blink.v8_binding;

type
  { Reads a stream to its end and collects the bytes. Exactly one of the two methods below is called then. }
  TStreamCollector = class(TStreamObject)
  private
    { A chunk that is there already comes within the call of Read. Then the next one is asked for by the loop in Go and
      not from within, so that a long queue does not become a deep recursion. }
    FIsAsking, FIsAnswered: Boolean;
    FData: RawByteString;
    FCount: SizeInt;
    procedure Go;
    procedure Take(Chunk: TTagged);
  protected
    procedure Finished(const Data: RawByteString); virtual; abstract;
    procedure Failed(Reason: TTagged); virtual; abstract;
  public
    Reader: TReadableStreamReader;
    procedure Trace(Visitor: TVisitor); override;
    { throws if somebody else has the stream }
    procedure Collect(Stream: TReadableStream);
  end;

{ A stream of these bytes, which come in pieces as somebody reads. }
function StreamOfBytes(Realm: TRealm; const Data: RawByteString): TReadableStream;
{ Another stream with the same chunks. The first one belongs to it from now on. }
function RelayedStream(Realm: TRealm; Stream: TReadableStream): TReadableStream;
{ The stream is at its end, and nobody can have it any more: its bytes were taken in another way. }
procedure CloseAndLock(Stream: TReadableStream);

implementation

uses
  v8.elements_kind, v8.isolate, v8.js_array_buffer, v8.js_objects, v8.object_, v8.promise, v8.roots;

const
  { no more than this in one piece, as the pipes of Chromium have it }
  kChunkSize = 65536;

{ --- bytes as a stream --- }

type
  TBytesSource = class(TStreamSource)
  public
    Realm: TRealm;
    Data: RawByteString;
    { how many of them were given }
    Given: SizeInt;
    procedure Trace(Visitor: TVisitor); override;
    function Start(Controller: TStreamObject): TTagged; override;
    function Pull(Controller: TStreamObject): TTagged; override;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

procedure TBytesSource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
end;

{ Without any bytes the stream is at its end at once. }
function TBytesSource.Start(Controller: TStreamObject): TTagged;
begin
  if Data = '' then
    TReadableByteStreamController(Controller).Close;
  Result := UndefinedValue;
end;

function TBytesSource.Pull(Controller: TStreamObject): TTagged;

  procedure Give;
  var
    C: TReadableByteStreamController;
    View: TTagged;
    Count: SizeInt;
  begin
    C := TReadableByteStreamController(Controller);
    Count := Length(Data) - Given;
    if Count > kChunkSize then
      Count := kChunkSize;
    if C.Request <> nil then
    begin
      { The reader has brought memory: the bytes go there. }
      View := C.Request.View;
      if Count > ViewByteLength(View) then
        Count := ViewByteLength(View);
      Move(Data[Given + 1], TypedArrayData(View)^, Count);
      Inc(Given, Count);
      C.Respond(Count);
    end
    else
    begin
      View := NewBytes(Copy(Data, Given + 1, Count));
      Inc(Given, Count);
      C.Enqueue(View);
    end;
    if Given < Length(Data) then
      Exit;
    Data := '';
    C.Close;
    { Whoever still waits with memory gets it back only with an answer. }
    if C.HasPending then
      C.Respond(0);
  end;

begin
  { Closing throws if somebody waits for more of a number than there is; the stream is broken then already, and there
    is nobody else to tell. }
  RunInRealm(Realm, Give);
  Result := ResolvedPromise;
end;

function TBytesSource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Data := '';
  Result := ResolvedPromise;
end;

function StreamOfBytes(Realm: TRealm; const Data: RawByteString): TReadableStream;
var
  S: TBytesSource;
begin
  S := TBytesSource.Create;
  S.Realm := Realm;
  S.Data := Data;
  Result := TReadableStream.CreateBytes(Realm, S);
end;

procedure CloseAndLock(Stream: TReadableStream);
begin
  { The queue may still have chunks: they are thrown away. }
  if Stream.State = TReadableStreamState.kReadable then
    Stream.Cancel(UndefinedValue);
  Stream.IsDisturbed := True;
  if not Stream.IsLocked then
    TReadableStreamReader.Create(Stream.Realm, Stream);
end;

{ --- one stream as another --- }

type
  TRelaySource = class(TStreamSource)
  public
    Reader: TReadableStreamReader;
    procedure Trace(Visitor: TVisitor); override;
    function Pull(Controller: TStreamObject): TTagged; override;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

  TRelayRequest = class(TReadRequest)
  public
    Controller: TReadableStreamDefaultController;
    Promise: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
    procedure Error(Reason: TTagged); override;
  end;

procedure TRelaySource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Reader);
end;

function TRelaySource.Pull(Controller: TStreamObject): TTagged;
var
  R: TRelayRequest;
begin
  R := TRelayRequest.Create;
  R.Controller := TReadableStreamDefaultController(Controller);
  R.Promise := NewPromiseIn(Controller.Realm);
  Reader.Read(R);
  Result := R.Promise;
end;

function TRelaySource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Result := Reader.Stream.Cancel(Reason);
end;

procedure TRelayRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Controller);
  Visitor.TraceValue(Promise);
end;

procedure TRelayRequest.Chunk(Value: TTagged);
begin
  if Controller.CanCloseOrEnqueue then
    Controller.Enqueue(Value);
  Fulfill(Promise);
end;

procedure TRelayRequest.Close(View: TTagged);
begin
  if Controller.CanCloseOrEnqueue then
    Controller.Close;
  Fulfill(Promise);
end;

procedure TRelayRequest.Error(Reason: TTagged);
begin
  RejectSilently(Promise, Reason);
end;

function RelayedStream(Realm: TRealm; Stream: TReadableStream): TReadableStream;
var
  S: TRelaySource;
begin
  S := TRelaySource.Create;
  S.Reader := TReadableStreamReader.Create(Realm, Stream);
  Result := TReadableStream.CreateFrom(Realm, S, 0);
end;

{ --- a stream as bytes --- }

type
  TCollectRequest = class(TReadRequest)
  public
    Collector: TStreamCollector;
    procedure Trace(Visitor: TVisitor); override;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
    procedure Error(Reason: TTagged); override;
  end;

procedure TCollectRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Collector);
end;

procedure TCollectRequest.Chunk(Value: TTagged);
begin
  Collector.Take(Value);
end;

procedure TCollectRequest.Close(View: TTagged);
begin
  SetLength(Collector.FData, Collector.FCount);
  Collector.Finished(Collector.FData);
end;

procedure TCollectRequest.Error(Reason: TTagged);
begin
  Collector.Failed(Reason);
end;

procedure TStreamCollector.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Reader);
end;

procedure TStreamCollector.Collect(Stream: TReadableStream);
begin
  Reader := TReadableStreamReader.Create(Realm, Stream);
  Go;
end;

procedure TStreamCollector.Go;
var
  R: TCollectRequest;
begin
  FIsAsking := True;
  repeat
    FIsAnswered := False;
    R := TCollectRequest.Create;
    R.Collector := Self;
    Reader.Read(R);
  until not FIsAnswered;
  FIsAsking := False;
end;

{ Only Uint8Array counts as bytes here, and not even other views. }
procedure TStreamCollector.Take(Chunk: TTagged);
var
  Count: SizeInt;
  Reason: TTagged;
begin
  if not HasType(Chunk, TInstanceType.JS_TYPED_ARRAY) or (KindOf(Chunk) <> TElementsKind.UINT8_ELEMENTS) then
  begin
    Reason := NewTypeError('Received chunk is not a Uint8Array.');
    MarkAsHandled(Reader.Stream.Cancel(Reason));
    Failed(Reason);
    Exit;
  end;
  Count := ViewByteLength(Chunk);
  { The room is doubled each time, so that many small chunks are not copied again and again. }
  if FCount + Count > Length(FData) then
    SetLength(FData, 2 * FCount + Count);
  if Count > 0 then
    Move(TypedArrayData(Chunk)^, FData[FCount + 1], Count);
  Inc(FCount, Count);
  if FIsAsking then
    FIsAnswered := True
  else
    Go;
end;

end.
