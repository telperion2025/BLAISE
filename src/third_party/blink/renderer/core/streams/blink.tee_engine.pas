{ blink.tee_engine - one stream becomes two with the same chunks. After core/streams/tee_engine.cc and
  byte_stream_tee_engine.cc of Blink, Chromium 150.0.7871.323. Copyright 2019 and 2023 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  An engine has the reader of the original stream. When either of the two branches wants a chunk, one is read, and both
  get it. So the slower one collects in its queue what the faster one has read already. The original is only canceled
  when both branches are. }
unit blink.tee_engine;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  blink.readable_stream;

{ throws if somebody has the stream. Clones: the second branch gets copies of the chunks }
procedure Tee(Stream: TReadableStream; Clones: Boolean; out First, Second: TReadableStream);
procedure RegisterTee;

implementation

uses
  v8.elements_kind, v8.isolate, v8.js_array_buffer, v8.js_objects, v8.objects, v8.promise, v8.roots,
  v8.builtins_typed_array, blink.heap, blink.idl, blink.miscellaneous_operations, blink.structured_clone,
  blink.v8_binding;

type
  TTeeEngine = class;

  { Where one of the two branches takes its chunks from. }
  TTeeSource = class(TStreamSource)
  public
    Engine: TTeeEngine;
    Branch: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    function Pull(Controller: TStreamObject): TTagged; override;
    function Cancel(Controller: TStreamObject; Reason: TTagged): TTagged; override;
  end;

  { For streams of any values, and the base of that for bytes. }
  TTeeEngine = class(TStreamObject)
  public
    Stream: TReadableStream;
    Reader: TReadableStreamReader;
    IsReading, ReadAgain, Clones: Boolean;
    Branches: array[0..1] of TReadableStream;
    IsCanceled: array[0..1] of Boolean;
    Reasons: array[0..1] of TTagged;
    { settled when both are canceled, or when the stream has ended }
    CancelPromise: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    procedure Pull(Branch: LongInt); virtual;
    procedure Give(Value: TTagged); virtual;
    procedure CloseBoth; virtual;
    { waits for an error of the stream }
    procedure WatchReader;
    procedure BothAreDone;
    procedure FailBoth(Reason: TTagged);
  end;

  TTeeRequest = class(TReadRequest)
  public
    Engine: TTeeEngine;
    constructor Create(AEngine: TTeeEngine);
    procedure Trace(Visitor: TVisitor); override;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
    procedure Error(Reason: TTagged); override;
  end;

  { For streams of bytes. If a branch has memory from its reader, the bytes are read right into that, and so the reader
    of the stream changes between the two kinds. }
  TByteTeeEngine = class(TTeeEngine)
  public
    { each branch }
    ReadsAgain: array[0..1] of Boolean;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    procedure Pull(Branch: LongInt); override;
    procedure Give(Value: TTagged); override;
    procedure GiveView(View: TTagged; Branch: LongInt);
    procedure CloseBoth; override;
    procedure CloseWithView(View: TTagged; Branch: LongInt);
    procedure ReadOn;
    function ControllerOf(Branch: LongInt): TReadableByteStreamController;
  end;

  { of a branch that has memory }
  TByteTeeRequest = class(TTeeRequest)
  public
    Branch: LongInt;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
  end;

const
  { what an engine waits for }
  kReaderEnds = 0;
  kChunkComes = 1;
  { and one more for each branch }
  kViewComes = 2;

{ --- the source of a branch --- }

procedure TTeeSource.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Engine);
end;

function TTeeSource.Pull(Controller: TStreamObject): TTagged;
begin
  Engine.Pull(Branch);
  Result := ResolvedPromise;
end;

function TTeeSource.Cancel(Controller: TStreamObject; Reason: TTagged): TTagged;
begin
  Engine.IsCanceled[Branch] := True;
  Engine.Reasons[Branch] := Reason;
  if Engine.IsCanceled[1 - Branch] then
    ResolvePromise(Engine.CancelPromise, Engine.Stream.Cancel(ArrayOfValues(Engine.Realm,
      [Engine.Reasons[0], Engine.Reasons[1]])));
  Result := Engine.CancelPromise;
end;

{ --- any values --- }

constructor TTeeRequest.Create(AEngine: TTeeEngine);
begin
  Engine := AEngine;
end;

procedure TTeeRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Engine);
end;

{ The chunk is handed on a microtask later, so that an error of the stream that comes at the same time is seen first. }
procedure TTeeRequest.Chunk(Value: TTagged); begin Engine.Later(kChunkComes, Value); end;
procedure TTeeRequest.Close(View: TTagged); begin Engine.CloseBoth; end;
procedure TTeeRequest.Error(Reason: TTagged); begin Engine.IsReading := False; end;

procedure TTeeEngine.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Stream);
  Visitor.Trace(Reader);
  Visitor.Trace(Branches[0]);
  Visitor.Trace(Branches[1]);
  Visitor.TraceValue(Reasons[0]);
  Visitor.TraceValue(Reasons[1]);
  Visitor.TraceValue(CancelPromise);
end;

procedure TTeeEngine.WatchReader;
begin
  After(Reader.Closed, kReaderEnds, Reader.Carrier);
end;

procedure TTeeEngine.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  if Step = kChunkComes then
    Give(Extra)
  { That reader may have been replaced by another one. }
  else if (Step = kReaderEnds) and IsRejected and (Unwrap(Extra) = Reader) then
  begin
    FailBoth(Value);
    BothAreDone;
  end;
end;

procedure TTeeEngine.FailBoth(Reason: TTagged);
begin
  Branches[0].Controller.Error(Reason);
  Branches[1].Controller.Error(Reason);
end;

{ Whoever has canceled only one branch need not wait any longer. }
procedure TTeeEngine.BothAreDone;
begin
  if (not IsCanceled[0] or not IsCanceled[1]) and (PromiseState(CancelPromise) = TPromiseState.kPending) then
    Fulfill(CancelPromise);
end;

procedure TTeeEngine.Pull(Branch: LongInt);
begin
  if IsReading then
  begin
    ReadAgain := True;
    Exit;
  end;
  IsReading := True;
  Reader.Read(TTeeRequest.Create(Self));
end;

procedure TTeeEngine.Give(Value: TTagged);
var
  I: LongInt;
  Chunks: array[0..1] of TTagged;

  procedure CloneIt;
  begin
    Chunks[1] := StructuredClone(Value, Realm);
  end;

  procedure Put;
  begin
    TReadableStreamDefaultController(Branches[I].Controller).Enqueue(Chunks[I]);
  end;

begin
  ReadAgain := False;
  Chunks[0] := Value;
  Chunks[1] := Value;
  if Clones and not IsCanceled[1] and not RunInRealm(Realm, CloneIt) then
  begin
    Value := CaughtException;
    FailBoth(Value);
    ResolvePromise(CancelPromise, Stream.Cancel(Value));
    Exit;
  end;
  for I := 0 to 1 do
    if not IsCanceled[I] and Branches[I].Controller.CanCloseOrEnqueue and not RunInRealm(Realm, Put) then
    begin
      Branches[I].Controller.Error(CaughtException);
      Exit;
    end;
  IsReading := False;
  if ReadAgain then
    Pull(0);
end;

procedure TTeeEngine.CloseBoth;
var
  I: LongInt;
begin
  IsReading := False;
  for I := 0 to 1 do
    if not IsCanceled[I] and Branches[I].Controller.CanCloseOrEnqueue then
      TReadableStreamDefaultController(Branches[I].Controller).Close;
  BothAreDone;
end;

{ --- bytes --- }

procedure TByteTeeRequest.Chunk(Value: TTagged);
begin
  Engine.Later(kViewComes + Branch, Value);
end;

procedure TByteTeeRequest.Close(View: TTagged);
begin
  TByteTeeEngine(Engine).CloseWithView(View, Branch);
end;

function TByteTeeEngine.ControllerOf(Branch: LongInt): TReadableByteStreamController;
begin
  Result := TReadableByteStreamController(Branches[Branch].Controller);
end;

procedure TByteTeeEngine.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  if Step >= kViewComes then
    GiveView(Extra, Step - kViewComes)
  else
    inherited Settled(Step, Value, Extra, IsRejected);
end;

procedure TByteTeeEngine.Pull(Branch: LongInt);
var
  Request: TReadableStreamBYOBRequest;
  Read: TByteTeeRequest;
begin
  if IsReading then
  begin
    ReadsAgain[Branch] := True;
    Exit;
  end;
  IsReading := True;
  Request := ControllerOf(Branch).Request;
  if Reader.IsBYOB <> (Request <> nil) then
  begin
    Reader.Release;
    Reader := TReadableStreamReader.Create(Realm, Stream, Request <> nil);
    WatchReader;
  end;
  if Request = nil then
  begin
    Reader.Read(TTeeRequest.Create(Self));
    Exit;
  end;
  Read := TByteTeeRequest.Create(Self);
  Read.Branch := Branch;
  Reader.ReadInto(Request.View, 1, Read);
end;

{ One branch gets the bytes themselves and the other one a copy, as each loses its buffer when it puts it in. }
procedure TByteTeeEngine.Give(Value: TTagged);
var
  I: LongInt;
  Chunks: array[0..1] of TTagged;

  procedure Put;
  begin
    ControllerOf(I).Enqueue(Chunks[I]);
  end;

begin
  ReadsAgain[0] := False;
  ReadsAgain[1] := False;
  Chunks[0] := Value;
  Chunks[1] := Value;
  if not IsCanceled[0] and not IsCanceled[1] then
    Chunks[1] := NewBytes(BytesOf(Value));
  for I := 0 to 1 do
    if not IsCanceled[I] and not RunInRealm(Realm, Put) then
    begin
      ControllerOf(I).Error(CaughtException);
      Exit;
    end;
  ReadOn;
end;

{ The bytes are in the memory of one branch. }
procedure TByteTeeEngine.GiveView(View: TTagged; Branch: LongInt);
var
  Copy_: TTagged;

  procedure Put;
  begin
    if not IsCanceled[Branch] then
      ControllerOf(Branch).RespondWithNewView(View);
    if not IsCanceled[1 - Branch] then
      ControllerOf(1 - Branch).Enqueue(Copy_);
  end;

begin
  ReadsAgain[0] := False;
  ReadsAgain[1] := False;
  Copy_ := 0;
  if not IsCanceled[1 - Branch] then
    Copy_ := NewBytes(BytesOf(View));
  if not RunInRealm(Realm, Put) then
    FailBoth(CaughtException);
  ReadOn;
end;

procedure TByteTeeEngine.ReadOn;
begin
  IsReading := False;
  if ReadsAgain[0] then
    Pull(0)
  else if ReadsAgain[1] then
    Pull(1);
end;

procedure TByteTeeEngine.CloseBoth;
var
  I: LongInt;

  procedure CloseIt;
  begin
    ControllerOf(I).Close;
  end;

  procedure GiveBack;
  begin
    ControllerOf(I).Respond(0);
  end;

begin
  IsReading := False;
  for I := 0 to 1 do
    if not IsCanceled[I] and not RunInRealm(Realm, CloseIt) then
    begin
      ControllerOf(I).Error(CaughtException);
      Exit;
    end;
  { Readers that wait with memory get it back. }
  for I := 0 to 1 do
    if ControllerOf(I).HasPending and not RunInRealm(Realm, GiveBack) then
    begin
      ControllerOf(I).Error(CaughtException);
      Exit;
    end;
  BothAreDone;
end;

procedure TByteTeeEngine.CloseWithView(View: TTagged; Branch: LongInt);

  procedure CloseThem;
  begin
    if not IsCanceled[Branch] then
      ControllerOf(Branch).Close;
    if not IsCanceled[1 - Branch] then
      ControllerOf(1 - Branch).Close;
    { without it the stream was canceled }
    if View = UndefinedValue then
      Exit;
    if not IsCanceled[Branch] then
      ControllerOf(Branch).RespondWithNewView(View);
    if not IsCanceled[1 - Branch] and ControllerOf(1 - Branch).HasPending then
      ControllerOf(1 - Branch).Respond(0);
  end;

begin
  IsReading := False;
  if not RunInRealm(Realm, CloseThem) then
    FailBoth(CaughtException);
  BothAreDone;
end;

{ --- for everybody --- }

procedure Tee(Stream: TReadableStream; Clones: Boolean; out First, Second: TReadableStream);
var
  E: TTeeEngine;
  S: TTeeSource;
  I: LongInt;
begin
  if Stream.IsBytes then
    E := TByteTeeEngine.Create(Stream.Realm)
  else
    E := TTeeEngine.Create(Stream.Realm);
  E.Stream := Stream;
  E.Clones := Clones;
  E.Reader := TReadableStreamReader.Create(Stream.Realm, Stream);
  E.CancelPromise := NewPromise;
  for I := 0 to 1 do
  begin
    S := TTeeSource.Create;
    S.Engine := E;
    S.Branch := I;
    if Stream.IsBytes then
      E.Branches[I] := TReadableStream.CreateBytes(Stream.Realm, S)
    else
      E.Branches[I] := TReadableStream.CreateFrom(Stream.Realm, S, 1);
  end;
  E.WatchReader;
  First := E.Branches[0];
  Second := E.Branches[1];
end;

{ tee(). }
procedure TeeStream(C: TCall);
var
  First, Second: TReadableStream;
begin
  Tee(TReadableStream(C.This), False, First, Second);
  { Their objects are made here so that they belong to the page of the stream. }
  First.Carrier;
  Second.Carrier;
  C.ReturnObjects([First, Second]);
end;

procedure RegisterTee;
begin
  Method(ReadableStream_tee, TeeStream);
end;

end.
