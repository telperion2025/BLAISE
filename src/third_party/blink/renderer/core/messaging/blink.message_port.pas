{ blink.message_port - messages between windows, and channels that carry them. After Chromium 150's
  third_party/blink/renderer/core/messaging, core/events/message_event.* and LocalDOMWindow::postMessage. Copyright
  2008 Apple Inc., 2010 Google Inc., The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE. }
unit blink.message_port;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.heap, blink.script_wrappable, blink.v8_binding, blink.event, blink.local_frame;

type
  { a message on its way }
  TMessage = record
    { A copy that belongs to the page that gets it. }
    Data: TTagged;
    { Ports that came along. They belong to the other page now. }
    Ports: array of TScriptWrappable;
    { it could not be copied }
    IsBroken: Boolean;
  end;

  { One end of a channel. What is posted at one end arrives at the other, even if the two are in different pages. }
  TMessagePort = class(TEventTarget)
  private
    { What has arrived and is not delivered yet. }
    FWaiting: array of TMessage;
    { Before it is started, messages wait. If it has moved to another page, this object is only an empty shell. }
    FIsStarted, FIsClosed, FIsMoved: Boolean;
    procedure Deliver;
  protected
    procedure ListenersChanged(const EventType: UnicodeString); override;
  public
    { The page that it belongs to. }
    Realm: TRealm;
    { the other end, or nil }
    Other: TMessagePort;
    constructor Create(ARealm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    procedure Start;
    procedure Close;
  end;

  { Two ports that belong together. }
  TMessageChannel = class(TScriptWrappable)
  public
    Port1, Port2: TMessagePort;
    constructor Create(Realm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { What is posted here arrives at all others of the same name and origin. }
  TBroadcastChannel = class(TEventTarget)
  public
    Name: UnicodeString;
    Realm: TRealm;
    IsClosed: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

{ copies argument 0 of C and what Transfer says. False if it threw }
function MakeMessage(C: TCall; Target: TRealm; Transfer: TTagged; out Message: TMessage): Boolean;
{ The event with which a message arrives. }
function MessageEvent(Realm: TRealm; const Message: TMessage; const Origin: UnicodeString;
  Source: TScriptWrappable): TEvent;
{ what argument Index says that moves instead of being copied }
function TransferOf(C: TCall; Index: LongInt): TTagged;
procedure TraceMessage(const Message: TMessage; Visitor: TVisitor);
procedure RegisterMessaging;

implementation

uses
  v8.isolate, v8.roots, v8.js_objects, v8.object_, blink.idl, blink.event_loop, blink.structured_clone;

type
  { Delivers the first message that waits at a port. There is one for each message, as other things may happen in
    between. }
  TPortTask = class(TTask)
  public
    Port: TMessagePort;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { Delivers one message to one channel. }
  TBroadcastTask = class(TTask)
  public
    Channel: TBroadcastChannel;
    Message: TMessage;
    Origin: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { All broadcast channels that are open. They have to be found by their names. }
  TChannels = class(TGarbageCollected)
  public
    List: array of TBroadcastChannel;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Channels: TPersistent<TChannels>;

procedure TraceMessage(const Message: TMessage; Visitor: TVisitor);
var
  P: TScriptWrappable;
begin
  Visitor.TraceValue(Message.Data);
  for P in Message.Ports do
    Visitor.Trace(P);
end;

procedure TPortTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Port);
end;

procedure TPortTask.Run;
begin
  Port.Deliver;
end;

{ --- TMessagePort --- }

constructor TMessagePort.Create(ARealm: TRealm);
begin
  Realm := ARealm;
end;

procedure TMessagePort.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.Trace(Other);
  for I := 0 to High(FWaiting) do
    TraceMessage(FWaiting[I], Visitor);
end;

function TMessagePort.IdlInterface: LongInt;
begin
  Result := iMessagePort;
end;

{ Whether a script can get events here: not in a page that is gone. }
function TMessagePort.EventRealm: TRealm;
begin
  Result := Realm;
  if not WindowOfRealm(Realm).IsShown then
    Result := nil;
end;

{ One message is to be delivered in a moment. }
procedure PostPort(Port: TMessagePort);
var
  T: TPortTask;
begin
  T := TPortTask.Create;
  T.Port := Port;
  PostTask(T);
end;

procedure TMessagePort.ListenersChanged(const EventType: UnicodeString);
begin
  inherited ListenersChanged(EventType);
  { onmessage, but not addEventListener, opens it }
  if (EventType = 'message') and (AttributeListener('message') <> NullValue) then
    Start;
end;

{ Those that came earlier are delivered now, each in its own turn. }
procedure TMessagePort.Start;
var
  I: LongInt;
begin
  if FIsStarted or FIsMoved then
    Exit;
  FIsStarted := True;
  for I := 0 to High(FWaiting) do
    PostPort(Self);
end;

{ Both ends are closed, and the other one gets an event. }
procedure TMessagePort.Close;
var
  O: TMessagePort;
begin
  if FIsClosed then
    Exit;
  FIsClosed := True;
  O := Other;
  Other := nil;
  if O <> nil then
  begin
    O.Other := nil;
    { what was on its way still comes }
    O.FIsClosed := O.FWaiting = nil;
    O.Fire('close');
  end;
end;

{ Takes the first message that waits and fires its event. The port may have been moved or closed since this was planned.
  }
procedure TMessagePort.Deliver;
var
  M: TMessage;
begin
  if not FIsStarted or (FWaiting = nil) or FIsMoved then
    Exit;
  M := FWaiting[0];
  Delete(FWaiting, 0, 1);
  if EventRealm <> nil then
    DispatchEvent(MessageEvent(Realm, M, '', nil));
end;

{ Both ends begin in the same page. }
constructor TMessageChannel.Create(Realm: TRealm);
begin
  Port1 := TMessagePort.Create(Realm);
  Port2 := TMessagePort.Create(Realm);
  Port1.Other := Port2;
  Port2.Other := Port1;
end;

procedure TMessageChannel.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Port1);
  Visitor.Trace(Port2);
end;

function TMessageChannel.IdlInterface: LongInt;
begin
  Result := iMessageChannel;
end;

{ --- messages --- }

{ The copy is made when the message is posted, not when it arrives, so what the script changes afterwards does not
  matter. }
function MakeMessage(C: TCall; Target: TRealm; Transfer: TTagged; out Message: TMessage): Boolean;
var
  Data: TTagged;
  Moved: TWrappableArray;
  I: LongInt;

  { Copying calls getters of the script, and those can throw. }
  procedure Run;
  begin
    Data := StructuredClone(C.Value(0), Target, Transfer, Moved);
  end;

begin
  Data := UndefinedValue;
  Moved := nil;
  Message.IsBroken := False;
  Message.Ports := nil;
  Result := RunInRealm(C.Realm, Run);
  Message.Data := Data;
  if not Result then
  begin
    C.ThrowValue(CaughtException);
    Exit;
  end;
  { Of all that has moved, only the ports are listed in the event. }
  for I := 0 to High(Moved) do
    if Moved[I] is TMessagePort then
      Insert(Moved[I], Message.Ports, Length(Message.Ports));
end;

{ A message that could not be copied for the other page arrives as an error. }
function MessageEvent(Realm: TRealm; const Message: TMessage; const Origin: UnicodeString;
  Source: TScriptWrappable): TEvent;
var
  I: LongInt;
  P: PIdlValue;
begin
  if Message.IsBroken then
    Result := TEvent.CreateOf(iMessageEvent, 'messageerror')
  else
    Result := TEvent.CreateOf(iMessageEvent, 'message');
  Result.Fields.PutValue('data', Message.Data);
  Result.Fields.PutText('origin', Origin);
  if Source <> nil then
    Result.Fields.PutObj('source', Source);
  { The list of ports, as the tables of the browser describe it. }
  P := Result.Fields.Place('ports');
  SetLength(P.Items, Length(Message.Ports));
  for I := 0 to High(Message.Ports) do
  begin
    P.Items[I] := Default(TIdlValue);
    P.Items[I].Kind := TIdlKind.kInterface;
    P.Items[I].IsThere := True;
    P.Items[I].Obj := Message.Ports[I];
    P.Items[I].Value := Realm.Wrap(Message.Ports[I]);
  end;
end;

{ Either the list itself, or a dictionary with the list in transfer. }
function TransferOf(C: TCall; Index: LongInt): TTagged;
var
  List: PIdlValue;
  I: LongInt;
begin
  Result := UndefinedValue;
  if not C.Has(Index) then
    Exit;
  List := C.Args[Index];
  if List.Kind = TIdlKind.kDictionary then
    List := List.Field('transfer');
  if List = nil then
    Exit;
  Result := NewArray([]);
  for I := 0 to High(List.Items) do
    ArrayPush(Result, List.Items[I].Value);
end;

{ postMessage of a port. }
procedure PortPost(C: TCall);
var
  P: TMessagePort;
  M: TMessage;
  Transfer: TTagged;
  I: LongInt;
  Target: TRealm;
begin
  P := TMessagePort(C.This);
  Transfer := TransferOf(C, 1);
  { A port cannot be sent through itself. }
  if Transfer <> UndefinedValue then
    for I := 0 to LongInt(ArrayLength(Transfer)) - 1 do
      if Unwrap(GetElement(Transfer, I)) = P then
      begin
        C.Throw(TDOMExceptionCode.kDataCloneError, 'Port at index ' + UnicodeString(Chr(48 + I)) +
          ' contains the source port.');
        Exit;
      end;
  Target := P.Realm;
  { The copy belongs to the page at the other end. }
  if P.Other <> nil then
    Target := P.Other.Realm;
  { What moves is gone from here even if nobody listens at the other end. }
  if not MakeMessage(C, Target, Transfer, M) or (P.Other = nil) then
    Exit;
  Insert(M, P.Other.FWaiting, Length(P.Other.FWaiting));
  { Otherwise it waits until the port is started. }
  if P.Other.FIsStarted then
    PostPort(P.Other);
end;

procedure PortStart(C: TCall); begin TMessagePort(C.This).Start; end;
procedure PortClose(C: TCall); begin TMessagePort(C.This).Close; end;
procedure NewChannel(C: TCall); begin C.Return(TMessageChannel.Create(C.Realm)); end;
procedure ChannelPort1(C: TCall); begin C.Return(TMessageChannel(C.This).Port1); end;
procedure ChannelPort2(C: TCall); begin C.Return(TMessageChannel(C.This).Port2); end;

{ Can this be moved by the function below? }
function IsPort(Obj: TScriptWrappable): Boolean;
begin
  Result := Obj is TMessagePort;
end;

{ A port goes to another page: a new one there takes over its other end and all that waits. The old one is of no use any
  more. }
function MovePort(Obj: TScriptWrappable; Target: TRealm): TScriptWrappable;
var
  Old, New_: TMessagePort;
begin
  Old := TMessagePort(Obj);
  if Old.FIsMoved then
    Exit(nil);
  New_ := TMessagePort.Create(Target);
  New_.Other := Old.Other;
  New_.FIsClosed := Old.FIsClosed;
  New_.FWaiting := Old.FWaiting;
  if New_.Other <> nil then
    New_.Other.Other := New_;
  Old.Other := nil;
  Old.FWaiting := nil;
  Old.FIsMoved := True;
  Result := New_;
end;

{ --- to all of one name --- }

procedure TBroadcastChannel.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
end;

function TBroadcastChannel.IdlInterface: LongInt;
begin
  Result := iBroadcastChannel;
end;

{ A channel that is closed gets nothing, even if a message was on its way. }
function TBroadcastChannel.EventRealm: TRealm;
begin
  Result := Realm;
  if IsClosed or not WindowOfRealm(Realm).IsShown then
    Result := nil;
end;

procedure TBroadcastTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Channel);
  TraceMessage(Message, Visitor);
end;

procedure TBroadcastTask.Run;
begin
  if Channel.EventRealm <> nil then
    Channel.DispatchEvent(MessageEvent(Channel.Realm, Message, Origin, nil));
end;

procedure TChannels.Trace(Visitor: TVisitor);
var
  C: TBroadcastChannel;
begin
  inherited Trace(Visitor);
  for C in List do
    Visitor.Trace(C);
end;

{ new BroadcastChannel(name): it hears everything from now on. }
procedure NewBroadcast(C: TCall);
var
  B: TBroadcastChannel;
begin
  B := TBroadcastChannel.Create;
  B.Name := C.Text(0);
  B.Realm := C.Realm;
  if Channels.Obj = nil then
    Channels.Obj := TChannels.Create;
  Insert(B, Channels.Obj.List, Length(Channels.Obj.List));
  C.Return(B);
end;

procedure BroadcastName(C: TCall); begin C.ReturnText(TBroadcastChannel(C.This).Name); end;

{ Takes it out of the list, so that it can be forgotten. }
procedure BroadcastClose(C: TCall);
var
  I: LongInt;
begin
  TBroadcastChannel(C.This).IsClosed := True;
  for I := High(Channels.Obj.List) downto 0 do
    if Channels.Obj.List[I] = C.This then
      Delete(Channels.Obj.List, I, 1);
end;

{ postMessage of a broadcast channel. }
procedure BroadcastPost(C: TCall);
var
  From, B: TBroadcastChannel;
  M: TMessage;
  T: TBroadcastTask;
  Origin: UnicodeString;
begin
  From := TBroadcastChannel(C.This);
  if From.IsClosed then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Channel is closed');
    Exit;
  end;
  { Copied once even if nobody listens, so that a value which cannot be copied always throws. }
  if not MakeMessage(C, C.Realm, UndefinedValue, M) then
    Exit;
  Origin := WindowOfRealm(From.Realm).Origin;
  { All others of the same name and the same origin, each with its own copy. }
  for B in Channels.Obj.List do
  begin
    if (B = From) or (B.Name <> From.Name) or (B.EventRealm = nil) or (WindowOfRealm(B.Realm).Origin <> Origin) then
      Continue;
    if not MakeMessage(C, B.Realm, UndefinedValue, M) then
      Exit;
    T := TBroadcastTask.Create;
    T.Channel := B;
    T.Message := M;
    T.Origin := Origin;
    PostTask(T);
  end;
end;

{ Copying a value asks here how a port moves. }
procedure RegisterMessaging;
begin
  AddMover(IsPort, MovePort);
  Method(MessageChannel_constructor, NewChannel);
  Getter(MessageChannel_port1, ChannelPort1);
  Getter(MessageChannel_port2, ChannelPort2);
  Method(MessagePort_postMessage, PortPost);
  Method(MessagePort_start, PortStart);
  Method(MessagePort_close, PortClose);
  Method(BroadcastChannel_constructor, NewBroadcast);
  Getter(BroadcastChannel_name, BroadcastName);
  Method(BroadcastChannel_postMessage, BroadcastPost);
  Method(BroadcastChannel_close, BroadcastClose);
end;

end.
