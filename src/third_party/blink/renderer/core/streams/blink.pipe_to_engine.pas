{ blink.pipe_to_engine - takes all chunks from one stream and puts them into another: pipeTo and pipeThrough. After
  core/streams/pipe_to_engine.cc and pipe_options.cc of Blink, Chromium 150.0.7871.323. Copyright 2019 and 2020 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The engine has a reader and a writer. It reads whenever the other stream has room. When one of the streams ends or
  breaks, the other one is told ("shutdown"), but only after all chunks that were read have been written. }
unit blink.pipe_to_engine;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.event, blink.readable_stream, blink.writable_stream;

type
  { What does not happen to the other stream. Signal ends it all; it may be nil. }
  TPipeOptions = record
    PreventClose, PreventAbort, PreventCancel: Boolean;
    Signal: TAbortSignal;
  end;

{ A promise that is settled when everything is over. Nobody has either stream yet. }
function PipeTo(Source: TReadableStream; Target: TWritableStream; const Options: TPipeOptions): TTagged;
procedure RegisterPipes;

implementation

uses
  v8.js_objects, v8.promise, v8.roots, blink.heap, blink.idl, blink.miscellaneous_operations, blink.v8_binding;

type
  { What is done with the other stream at the end. }
  TPipeAction = (kNothing, kCloseTarget, kAbortTarget, kCancelSource, kAbortBoth);

  TPipeEngine = class(TStreamObject)
  public
    Options: TPipeOptions;
    Reader: TReadableStreamReader;
    Writer: TWritableStreamDefaultWriter;
    { of the whole, and of the last chunk that was written, or 0 }
    Promise, LastWrite: TTagged;
    IsReading, IsShuttingDown, HasError: Boolean;
    Action: TPipeAction;
    { if HasError }
    Reason: TTagged;
    { of the two actions of an abort, how many are not done }
    Waiting: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    procedure Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean); override;
    procedure Start;
    procedure Next;
    procedure Write(Chunk: TTagged);
    procedure SourceEnds;
    procedure SourceFails(Why: TTagged);
    procedure TargetFails(Why: TTagged);
    procedure SignalAborts(Signal: TAbortSignal);
    procedure Shutdown(AAction: TPipeAction; AHasError: Boolean; Why: TTagged);
    procedure Act;
    procedure Finish;
  end;

  TPipeRequest = class(TReadRequest)
  public
    Engine: TPipeEngine;
    procedure Trace(Visitor: TVisitor); override;
    procedure Chunk(Value: TTagged); override;
    procedure Close(View: TTagged); override;
    procedure Error(Why: TTagged); override;
  end;

const
  { what the engine waits for }
  kSourceIsClosed = 0;
  kTargetIsClosed = 1;
  kHasRoom = 2;
  kChunkIsHere = 3;
  kChunkIsWritten = 4;
  kAllIsWritten = 5;
  kActionIsDone = 6;
  kPartIsDone = 7;

procedure TPipeRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Engine);
end;

procedure TPipeRequest.Chunk(Value: TTagged); begin Engine.Later(kChunkIsHere, Value); end;
procedure TPipeRequest.Close(View: TTagged); begin Engine.SourceEnds; end;

procedure TPipeRequest.Error(Why: TTagged);
begin
  Engine.IsReading := False;
  if not Engine.IsShuttingDown then
    Engine.SourceFails(Engine.Reader.Stream.StoredError);
end;

procedure TPipeEngine.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Options.Signal);
  Visitor.Trace(Reader);
  Visitor.Trace(Writer);
  Visitor.TraceValue(Promise);
  Visitor.TraceValue(LastWrite);
  Visitor.TraceValue(Reason);
end;

procedure TPipeEngine.Settled(Step: LongInt; Value, Extra: TTagged; IsRejected: Boolean);
begin
  case Step of
    kSourceIsClosed:
      if IsRejected then
        SourceFails(Value)
      else if not IsReading then
        SourceEnds;
    kTargetIsClosed:
      if IsRejected then
        TargetFails(Value);
    kHasRoom:
      if IsRejected then
        TargetFails(Value)
      else
        Next;
    kChunkIsHere:
      Write(Extra);
    kChunkIsWritten:
      if IsRejected then
        TargetFails(Value);
    kAllIsWritten:
      Act;
    kActionIsDone:
      begin
        { An error of the action itself counts more than the one that has led to it. }
        if IsRejected then
        begin
          HasError := True;
          Reason := Value;
        end;
        Finish;
      end;
    kPartIsDone:
      begin
        if PromiseState(Extra) <> TPromiseState.kPending then
          Exit;
        Dec(Waiting);
        if IsRejected then
          RejectPromise(Extra, Value)
        else if Waiting = 0 then
          Fulfill(Extra);
      end;
  end;
end;

{ Looks first if one of the streams has ended already, or if the signal was aborted. }
procedure TPipeEngine.Start;
var
  Source: TReadableStream;
  Target: TWritableStream;
begin
  if Options.Signal <> nil then
  begin
    if Options.Signal.IsAborted then
    begin
      SignalAborts(Options.Signal);
      Exit;
    end;
    Options.Signal.AddAlgorithm(Self, SignalAborts);
  end;
  Source := Reader.Stream;
  Target := Writer.Stream;
  if Source.State = TReadableStreamState.kErrored then
    SourceFails(Source.StoredError)
  else if Target.State in [TWritableStreamState.kErroring, TWritableStreamState.kWriteErrored] then
    TargetFails(Target.StoredError)
  else if Source.State = TReadableStreamState.kClosed then
    SourceEnds
  else if Target.IsClosing or (Target.State = TWritableStreamState.kWriteClosed) then
    TargetFails(NewTypeError('Destination stream closed'))
  else
  begin
    After(Reader.Closed, kSourceIsClosed);
    After(Writer.Closed, kTargetIsClosed);
    Next;
  end;
end;

{ Reads the next chunk, or waits until there is room for it. }
procedure TPipeEngine.Next;
var
  Size: Double;
  Request: TPipeRequest;
begin
  if IsShuttingDown or not Writer.DesiredSize(Size) then
    Exit;
  if Size <= 0 then
  begin
    After(Writer.Ready, kHasRoom);
    Exit;
  end;
  IsReading := True;
  Request := TPipeRequest.Create;
  Request.Engine := Self;
  Reader.Read(Request);
end;

procedure TPipeEngine.Write(Chunk: TTagged);
begin
  IsReading := False;
  LastWrite := Writer.Write(Chunk);
  After(LastWrite, kChunkIsWritten);
  Next;
end;

procedure TPipeEngine.SourceEnds;
begin
  if Options.PreventClose then
    Shutdown(TPipeAction.kNothing, False, UndefinedValue)
  else
    Shutdown(TPipeAction.kCloseTarget, False, UndefinedValue);
end;

procedure TPipeEngine.SourceFails(Why: TTagged);
begin
  if Options.PreventAbort then
    Shutdown(TPipeAction.kNothing, True, Why)
  else
    Shutdown(TPipeAction.kAbortTarget, True, Why);
end;

procedure TPipeEngine.TargetFails(Why: TTagged);
begin
  if Options.PreventCancel then
    Shutdown(TPipeAction.kNothing, True, Why)
  else
    Shutdown(TPipeAction.kCancelSource, True, Why);
end;

procedure TPipeEngine.SignalAborts(Signal: TAbortSignal);
begin
  Shutdown(TPipeAction.kAbortBoth, True, Signal.Reason);
end;

{ The end. Chunks that were read are written first, if that is still possible. }
procedure TPipeEngine.Shutdown(AAction: TPipeAction; AHasError: Boolean; Why: TTagged);
var
  Target: TWritableStream;
begin
  if IsShuttingDown then
    Exit;
  IsShuttingDown := True;
  Action := AAction;
  HasError := AHasError;
  Reason := Why;
  Target := Writer.Stream;
  if (Target.State = TWritableStreamState.kWritable) and not Target.IsClosing then
  begin
    if LastWrite = 0 then
      LastWrite := ResolvedPromise;
    After(LastWrite, kAllIsWritten);
  end
  else
    Act;
end;

procedure TPipeEngine.Act;
var
  Source: TReadableStream;
  Target: TWritableStream;
  Both, First, Second: TTagged;
begin
  Source := Reader.Stream;
  Target := Writer.Stream;
  case Action of
    TPipeAction.kNothing:
      Finish;
    TPipeAction.kCloseTarget:
      After(Writer.CloseWithErrorPropagation, kActionIsDone);
    TPipeAction.kAbortTarget:
      After(Target.Abort(Reason), kActionIsDone);
    TPipeAction.kCancelSource:
      After(Source.Cancel(Reason), kActionIsDone);
    TPipeAction.kAbortBoth:
      begin
        First := 0;
        Second := 0;
        if not Options.PreventAbort and (Target.State = TWritableStreamState.kWritable) then
          First := Target.Abort(Reason);
        if not Options.PreventCancel and (Source.State = TReadableStreamState.kReadable) then
          Second := Source.Cancel(Reason);
        Waiting := Ord(First <> 0) + Ord(Second <> 0);
        Both := NewPromise;
        if Waiting = 0 then
          Fulfill(Both);
        if First <> 0 then
          After(First, kPartIsDone, Both);
        if Second <> 0 then
          After(Second, kPartIsDone, Both);
        After(Both, kActionIsDone);
      end;
  end;
end;

procedure TPipeEngine.Finish;
begin
  Writer.Release;
  Reader.Release;
  if Options.Signal <> nil then
    Options.Signal.RemoveAlgorithms(Self);
  if HasError then
    RejectPromise(Promise, Reason)
  else
    Fulfill(Promise);
end;

function PipeTo(Source: TReadableStream; Target: TWritableStream; const Options: TPipeOptions): TTagged;
var
  E: TPipeEngine;
begin
  E := TPipeEngine.Create(Source.Realm);
  E.Options := Options;
  E.Reader := TReadableStreamReader.Create(Source.Realm, Source);
  E.Writer := TWritableStreamDefaultWriter.Create(Source.Realm, Target);
  E.Promise := NewPromise;
  Result := E.Promise;
  E.Start;
end;

{ --- for scripts --- }

function OptionsOf(C: TCall; Index: LongInt): TPipeOptions;
begin
  Result.PreventClose := C.Args[Index].FieldFlag('preventClose');
  Result.PreventAbort := C.Args[Index].FieldFlag('preventAbort');
  Result.PreventCancel := C.Args[Index].FieldFlag('preventCancel');
  Result.Signal := TAbortSignal(C.Args[Index].FieldObj('signal'));
end;

{ pipeTo(destination, options). }
procedure PipeStream(C: TCall);
begin
  if TReadableStream(C.This).IsLocked then
    C.ThrowType('Cannot pipe a locked stream')
  else if TWritableStream(C.Obj(0)).IsLocked then
    C.ThrowType('Cannot pipe to a locked stream')
  else
    C.ReturnValue(PipeTo(TReadableStream(C.This), TWritableStream(C.Obj(0)), OptionsOf(C, 1)));
end;

{ pipeThrough(transform, options): into one end, and the answer is the other. }
procedure PipeThrough(C: TCall);
var
  Readable: TReadableStream;
  Writable: TWritableStream;
begin
  Readable := TReadableStream(C.Args[0].FieldObj('readable'));
  Writable := TWritableStream(C.Args[0].FieldObj('writable'));
  if TReadableStream(C.This).IsLocked then
    C.ThrowType('Cannot pipe a locked stream')
  else if Writable.IsLocked then
    C.ThrowType('parameter 1''s ''writable'' is locked')
  else
  begin
    MarkAsHandled(PipeTo(TReadableStream(C.This), Writable, OptionsOf(C, 1)));
    C.Return(Readable);
  end;
end;

procedure RegisterPipes;
begin
  Method(ReadableStream_pipeTo, PipeStream);
  Method(ReadableStream_pipeThrough, PipeThrough);
end;

end.
