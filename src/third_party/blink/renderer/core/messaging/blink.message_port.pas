{ blink.message_port - messages between windows, and channels that carry them. After Chromium 150's
  third_party/blink/renderer/core/messaging, core/events/message_event.* and LocalDOMWindow::postMessage. Copyright
  2008 Apple Inc., 2010 Google Inc., The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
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
    procedure SendWaiting;
  protected
    procedure ListenersChanged(const EventType: UnicodeString); override;
  public
    { The page that it belongs to. }
    Realm: TRealm;
    { the other end, or nil }
    Other: TMessagePort;
    { Not 0: this end is in another process, and here it only stands for that. What arrives at it is sent there under
      this number }
    Number: Int64;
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

type
  { ports that have gone to another process, by the numbers of their stand-ins }
  TPortNumbers = array of Int64;

var
  { In a page process. Something for the other end of a port that is in another process; and that it was closed }
  SendsToPort: procedure(Number: Int64; const Bytes: RawByteString; const Ports: TPortNumbers);
  ClosesPort: procedure(Number: Int64);

{ A message of MakeMessage as bytes for another process. Target is the realm that it was made for, which only stands for
  a page elsewhere. The ports in it get numbers, and what comes to them from now on is sent after them. False if there
  is something in it that cannot be sent: then the page elsewhere hears just that }
function PackMessage(Target: TRealm; var Message: TMessage; out Bytes: RawByteString; out Ports: TPortNumbers): Boolean;
{ the way back, for a page of this process }
function UnpackMessage(Target: TRealm; const Bytes: RawByteString; const Ports: TPortNumbers): TMessage;
{ something has come for a port from another process, or that one was closed there }
procedure PortHasCome(Number: Int64; const Bytes: RawByteString; const Ports: TPortNumbers);
procedure PortWasClosed(Number: Int64);

implementation

uses
  v8.isolate, v8.roots, v8.js_objects, v8.object_, blink.idl, blink.event_loop, blink.structured_clone,
  blink.serialized_value;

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

  { The stand-ins for ports of other processes. Nobody else may know them any more, but messages still come. }
  TStandIns = class(TGarbageCollected)
  public
    List: array of TMessagePort;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Channels: TPersistent<TChannels>;
  StandIns: TPersistent<TStandIns>;
  LastPort: LongWord;

procedure SendOn(Port: TMessagePort; var Message: TMessage); forward;
procedure Arrive(Port: TMessagePort; var Message: TMessage); forward;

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

procedure ForgetStandIn(Port: TMessagePort);
var
  I: LongInt;
begin
  if StandIns.Obj <> nil then
    for I := High(StandIns.Obj.List) downto 0 do
      if StandIns.Obj.List[I] = Port then
        Delete(StandIns.Obj.List, I, 1);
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
  if (O <> nil) and (O.Number <> 0) then
  begin
    O.Other := nil;
    O.FIsClosed := True;
    { what waits is sent first }
    if O.FWaiting = nil then
      O.SendWaiting;
  end
  else if O <> nil then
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
  if Number <> 0 then
    SendWaiting;
  if (Number <> 0) or not FIsStarted or (FWaiting = nil) or FIsMoved then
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

procedure TStandIns.Trace(Visitor: TVisitor);
var
  P: TMessagePort;
begin
  inherited Trace(Visitor);
  for P in List do
    Visitor.Trace(P);
end;

{ From now on Port is only the stand-in for one in another process. }
procedure Remember(Port: TMessagePort; Number: Int64);
begin
  Port.Number := Number;
  if StandIns.Obj = nil then
    StandIns.Obj := TStandIns.Create;
  Insert(Port, StandIns.Obj.List, Length(StandIns.Obj.List));
end;

procedure SendOn(Port: TMessagePort; var Message: TMessage);
var
  Bytes: RawByteString;
  Ports: TPortNumbers;
begin
  PackMessage(Port.Realm, Message, Bytes, Ports);
  if Assigned(SendsToPort) then
    SendsToPort(Port.Number, Bytes, Ports);
end;

{ For the stand-in of a port that has gone to another process: what had come here before is sent after it, and also that
  the port is closed. }
procedure TMessagePort.SendWaiting;
var
  M: TMessage;
begin
  while FWaiting <> nil do
  begin
    M := FWaiting[0];
    Delete(FWaiting, 0, 1);
    SendOn(Self, M);
  end;
  if not FIsClosed then
    Exit;
  ForgetStandIn(Self);
  if Assigned(ClosesPort) then
    ClosesPort(Number);
end;

{ The number of a process is in the upper half of all that it makes, so that two never choose the same one. }
function PackMessage(Target: TRealm; var Message: TMessage; out Bytes: RawByteString; out Ports: TPortNumbers): Boolean;
var
  Extra: TWrappables;
  P: TMessagePort;
  I: LongInt;
  IsFine: Boolean;
  Packed_: RawByteString;

  procedure Write_;
  begin
    IsFine := SerializeValue(Message.Data, Extra, Packed_);
  end;

begin
  Extra := nil;
  Ports := nil;
  SetLength(Extra, Length(Message.Ports));
  SetLength(Ports, Length(Message.Ports));
  for I := 0 to High(Extra) do
    Extra[I] := Message.Ports[I];
  IsFine := False;
  Result := not Message.IsBroken and RunInRealm(Target, Write_) and IsFine;
  Bytes := '';
  if Result then
    Bytes := Packed_;
  for I := 0 to High(Ports) do
  begin
    P := TMessagePort(Message.Ports[I]);
    Inc(LastPort);
    Ports[I] := LastFrameId and not Int64($FFFFFFFF) + LastPort;
    Remember(P, Ports[I]);
    { What had come to it already has to get there later than the message which brings the port. So it is sent in a
      moment, and the channel keeps the order. }
    if (P.FWaiting <> nil) or P.FIsClosed then
      PostPort(P);
  end;
end;

{ Bytes that are no good make a message that could not be copied. The ports in it are there all the same. }
function UnpackMessage(Target: TRealm; const Bytes: RawByteString; const Ports: TPortNumbers): TMessage;
var
  Extra: TWrappables;
  Mine, Theirs: TMessagePort;
  Data: TTagged;
  I: LongInt;
  IsFine: Boolean;

  procedure Read_;
  begin
    IsFine := DeserializeValue(Bytes, Extra, Data);
  end;

begin
  Result.Data := NullValue;
  Result.IsBroken := False;
  Result.Ports := nil;
  SetLength(Result.Ports, Length(Ports));
  Extra := nil;
  SetLength(Extra, Length(Ports));
  for I := 0 to High(Ports) do
  begin
    Mine := TMessagePort.Create(Target);
    Theirs := TMessagePort.Create(Target);
    Mine.Other := Theirs;
    Theirs.Other := Mine;
    Remember(Theirs, Ports[I]);
    Result.Ports[I] := Mine;
    Extra[I] := Mine;
  end;
  Data := NullValue;
  IsFine := False;
  Result.IsBroken := not RunInRealm(Target, Read_) or not IsFine;
  if not Result.IsBroken then
    Result.Data := Data;
end;

function StandInOf(Number: Int64): TMessagePort;
var
  P: TMessagePort;
begin
  if StandIns.Obj <> nil then
    for P in StandIns.Obj.List do
      if P.Number = Number then
        Exit(P);
  Result := nil;
end;

{ The message goes on to the end that is here. That one may itself be a stand-in, if the port has gone further. }
procedure PortHasCome(Number: Int64; const Bytes: RawByteString; const Ports: TPortNumbers);
var
  P: TMessagePort;
  M: TMessage;
begin
  P := StandInOf(Number);
  if (P = nil) or (P.Other = nil) then
    Exit;
  M := UnpackMessage(P.Other.Realm, Bytes, Ports);
  Arrive(P.Other, M);
end;

procedure PortWasClosed(Number: Int64);
var
  P, O: TMessagePort;
begin
  P := StandInOf(Number);
  if P = nil then
    Exit;
  ForgetStandIn(P);
  { like Close, but there is nobody to tell it to }
  O := P.Other;
  P.Other := nil;
  P.FIsClosed := True;
  if O = nil then
    Exit;
  O.Other := nil;
  if O.Number <> 0 then
  begin
    O.FIsClosed := True;
    if O.FWaiting = nil then
      O.SendWaiting;
    Exit;
  end;
  O.FIsClosed := O.FWaiting = nil;
  O.Fire('close');
end;

{ A message is at Port now. }
procedure Arrive(Port: TMessagePort; var Message: TMessage);
begin
  if (Port.Number <> 0) and (Port.FWaiting = nil) then
  begin
    SendOn(Port, Message);
    Exit;
  end;
  Insert(Message, Port.FWaiting, Length(Port.FWaiting));
  { Otherwise it waits until the port is started. }
  if Port.FIsStarted then
    PostPort(Port);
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
  Arrive(P.Other, M);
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
