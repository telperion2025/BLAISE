{ blink.dom_websocket - WebSocket. After Chromium 150's third_party/blink/renderer/modules/websockets/dom_websocket.*,
  websocket_common.*, websocket_channel_impl.* and websocket.idl. Copyright 2009, 2011, 2012 Google Inc.,
    The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What happens on the connection comes in the middle of waiting for the network. So each thing becomes a task,
    which tells
  the page of it in its turn. As long as the connection is there, the object is kept, even if no script holds it.

  Without a network each connection fails, in the way in which one fails where nobody listens. }
unit blink.dom_websocket;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  url.gurl, net.http_util, net.websocket_channel, blink.cookie_jar;

var
  { Opens a connection. Whoever has asked for it frees it, and that is also the way to end it at once. Without this
    there is no network }
  OnOpenWebSocket: function(const Url: TGURL; const Protocols: TStringArray; const Headers: TNameValues;
    const Asker: TCookieAsker; Listener: TWebSocketListener): TWebSocketConnection;

{ Pages that are gone do not say goodbye to their sockets. This closes these }
procedure ReleaseSocketsOfClosedPages;
procedure RegisterWebSockets;

implementation

uses
  SysUtils, base.strings.string_view, net.websocket_frame, v8.objects, v8.builtins, v8.builtins_console, blink.blob,
  blink.heap, blink.event, blink.event_loop, blink.idl, blink.local_frame, blink.reflection,
  blink.script_controller, blink.script_wrappable, blink.v8_binding;

const
  kConnecting = 0;
  kOpen = 1;
  kClosing = 2;
  kClosed = 3;

  kNormalClosure = 1000;
  kAbnormalClosure = 1006;
  kMinimumUserDefined = 3000;
  kMaximumUserDefined = 4999;
  kMaxReasonSizeInBytes = 123;

type
  TWebSocket = class;

  { Hears from the connection and makes tasks of it. }
  TSocketListener = class(TWebSocketListener)
  public
    Socket: TWebSocket;
    procedure OnOpen(const SubProtocol, Extensions: RawByteString); override;
    procedure OnHeader(const Name, Value: RawByteString); override;
    procedure OnMessage(IsText: Boolean; const Data: RawByteString); override;
    procedure OnSent(Bytes: Int64); override;
    procedure OnClosing; override;
    procedure OnFail(const Message: RawByteString); override;
    procedure OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString); override;
  end;

  { What a script sees. }
  TWebSocket = class(TEventTarget)
  public
    Window: TDOMWindow;
    Url: TGURL;
    State: LongInt;
    BinaryType, Protocol, Extensions: UnicodeString;
    { bytes that are waiting, and those that a script still wanted to send when it was closed }
    BufferedAmount, AmountAfterClose: Double;
    { both nil before and after }
    Listener: TSocketListener;
    Channel: TWebSocketConnection;
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    procedure Open(const Protocols: TStringArray);
    procedure Release;
    procedure Say(const Text: UnicodeString);
    { It has not worked. Text is only for people, so it goes to the console }
    procedure Fail(const Text: RawByteString);
    procedure Ended(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
  end;

  { Those that have a connection. }
  TOpenSockets = class(TGarbageCollected)
  public
    Items: array of TWebSocket;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TNews = (kOpened, kText, kBytes, kSent, kIsClosing, kFailed, kEnded);

  { One thing that has happened. }
  TSocketTask = class(TTask)
  public
    Socket: TWebSocket;
    News: TNews;
    Data, More: RawByteString;
    Number: Int64;
    WasClean: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  OpenSockets: TPersistent<TOpenSockets>;

procedure TOpenSockets.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Items) do
    Visitor.Trace(Items[I]);
end;

procedure ReleaseSocketsOfClosedPages;
var
  I: SizeInt;
begin
  if OpenSockets.Obj = nil then
    Exit;
  for I := High(OpenSockets.Obj.Items) downto 0 do
    if not OpenSockets.Obj.Items[I].Window.IsShown and not OpenSockets.Obj.Items[I].Window.IsKept then
      OpenSockets.Obj.Items[I].Release;
end;

{ --- the listener --- }

procedure Post(Socket: TWebSocket; News: TNews; const Data: RawByteString = ''; Number: Int64 = 0;
  const More: RawByteString = ''; WasClean: Boolean = False);
var
  T: TSocketTask;
begin
  T := TSocketTask.Create;
  T.Socket := Socket;
  T.News := News;
  T.Data := Data;
  T.Number := Number;
  T.More := More;
  T.WasClean := WasClean;
  PostTask(T);
end;

procedure TSocketListener.OnOpen(const SubProtocol, Extensions: RawByteString);
begin
  Post(Socket, TNews.kOpened, SubProtocol, 0, Extensions);
end;

procedure TSocketListener.OnHeader(const Name, Value: RawByteString);
begin
  if SameText(Name, 'Set-Cookie') then
    TakeCookie(Socket.Url, Value, '', CookieAskerOf(Socket.Window));
end;

procedure TSocketListener.OnMessage(IsText: Boolean; const Data: RawByteString);
begin
  if IsText then
    Post(Socket, TNews.kText, Data)
  else
    Post(Socket, TNews.kBytes, Data);
end;

procedure TSocketListener.OnSent(Bytes: Int64);
begin
  Post(Socket, TNews.kSent, '', Bytes);
end;

procedure TSocketListener.OnClosing;
begin
  Post(Socket, TNews.kIsClosing);
end;

procedure TSocketListener.OnFail(const Message: RawByteString);
begin
  Post(Socket, TNews.kFailed, Message);
end;

procedure TSocketListener.OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
begin
  Post(Socket, TNews.kEnded, Reason, Code, '', WasClean);
end;

{ --- TWebSocket --- }

destructor TWebSocket.Destroy;
begin
  { The list keeps those with a connection, so mostly this is only for the end of the program. }
  Channel.Free;
  Listener.Free;
  inherited;
end;

procedure TWebSocket.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

function TWebSocket.IdlInterface: LongInt;
begin
  Result := iWebSocket;
end;

function TWebSocket.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

procedure TWebSocket.Open(const Protocols: TStringArray);
var
  Headers: TNameValues;
  Cookies: RawByteString;

  procedure Add(const Name, Value: RawByteString);
  begin
    SetLength(Headers, Length(Headers) + 1);
    Headers[High(Headers)].Name := Name;
    Headers[High(Headers)].Value := Value;
  end;

begin
  if not Assigned(OnOpenWebSocket) then
  begin
    Post(Self, TNews.kFailed, 'Error in connection establishment: net::ERR_CONNECTION_REFUSED');
    Exit;
  end;
  Headers := nil;
  Add('Origin', RawByteString(Window.Origin));
  Cookies := CookiesFor(Url, 'GET', CookieAskerOf(Window));
  if Cookies <> '' then
    Add('Cookie', Cookies);
  Listener := TSocketListener.Create;
  Listener.Socket := Self;
  Channel := OnOpenWebSocket(Url, Protocols, Headers, CookieAskerOf(Window), Listener);
  if OpenSockets.Obj = nil then
    OpenSockets.Obj := TOpenSockets.Create;
  SetLength(OpenSockets.Obj.Items, Length(OpenSockets.Obj.Items) + 1);
  OpenSockets.Obj.Items[High(OpenSockets.Obj.Items)] := Self;
  Inc(Window.SocketCount);
end;

{ Lets go of the connection. }
procedure TWebSocket.Release;
var
  I: SizeInt;
begin
  FreeAndNil(Channel);
  FreeAndNil(Listener);
  if OpenSockets.Obj <> nil then
    for I := High(OpenSockets.Obj.Items) downto 0 do
      if OpenSockets.Obj.Items[I] = Self then
      begin
        Delete(OpenSockets.Obj.Items, I, 1);
        Dec(Window.SocketCount);
      end;
end;

{ What went wrong is told to people, never to the script, which could find out about other computers that way. }
procedure TWebSocket.Say(const Text: UnicodeString);
var
  Line: array[0..0] of TTagged;
begin
  Line[0] := NewText(Text);
  if Assigned(TellError) then
    TellError(Window, Line[0], Text);
end;

procedure TWebSocket.Fail(const Text: RawByteString);
begin
  Release;
  Say('WebSocket connection to ''' + UrlText(Url) + ''' failed: ' + UTF8Decode(Text));
  State := kClosed;
  Fire('error');
  Ended(False, kAbnormalClosure, '');
end;

procedure TWebSocket.Ended(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
var
  E: TEvent;
begin
  { What was still to be sent is lost, and so that was no good end. }
  WasClean := WasClean and (State = kClosing) and (BufferedAmount = 0) and (Code <> kAbnormalClosure);
  Release;
  State := kClosed;
  E := TEvent.CreateOf(iCloseEvent, 'close');
  E.Fields.PutFlag('wasClean', WasClean);
  E.Fields.PutNumber('code', Code);
  E.Fields.PutText('reason', UTF8Decode(Reason));
  DispatchEvent(E);
end;

{ --- the tasks --- }

procedure TSocketTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Socket);
end;

procedure TSocketTask.Run;
var
  E: TEvent;

  { The message as the script wants to have it. }
  procedure MakeMessage;
  begin
    E := TEvent.CreateOf(iMessageEvent, 'message');
    if News = TNews.kText then
      E.Fields.PutValue('data', NewText(UTF8Decode(Data)))
    else if Socket.BinaryType = 'blob' then
      E.Fields.PutValue('data', Socket.Window.Realm.Wrap(TBlob.Create(Data, '')))
    else
      E.Fields.PutValue('data', NewBuffer(Data));
    E.Fields.PutText('origin', OriginText(Socket.Url));
  end;

begin
  if Socket.Window.Holds(Self) then
    Exit;
  { after the end nothing counts any more, and after close() the script gets no more messages }
  if Socket.State = kClosed then
    Exit;
  case News of
    TNews.kOpened:
      if Socket.State = kConnecting then
      begin
        Socket.State := kOpen;
        Socket.Protocol := UTF8Decode(Data);
        Socket.Extensions := UTF8Decode(More);
        Socket.Fire('open');
      end;
    TNews.kText, TNews.kBytes:
      if Socket.State = kOpen then
      begin
        RunInRealm(Socket.Window.Realm, MakeMessage);
        Socket.DispatchEvent(E);
      end;
    TNews.kSent: Socket.BufferedAmount := Socket.BufferedAmount - Number;
    TNews.kIsClosing: Socket.State := kClosing;
    TNews.kFailed: Socket.Fail(Data);
    TNews.kEnded: Socket.Ended(WasClean, Number, Data);
  end;
end;

{ --- for scripts --- }

function This(C: TCall): TWebSocket; inline;
begin
  Result := TWebSocket(C.This);
end;

{ The name of a protocol goes into a header, so it can have only some characters. }
function IsValidSubprotocolString(const S: UnicodeString): Boolean;
var
  Ch: WideChar;
begin
  Result := S <> '';
  for Ch in S do
    if (Ch < '!') or (Ch > '~') or (Pos(Ch, UnicodeString('"(),/:;<=>?@[\]{}')) > 0) then
      Exit(False);
end;

{ Such a name as it is shown in an error. }
function EncodeSubprotocolString(const S: UnicodeString): UnicodeString;
var
  Ch: WideChar;
begin
  Result := '';
  for Ch in S do
    if (Ch < ' ') or (Ch > '~') then
      Result := Result + '\u' + UnicodeString(IntToHex(Ord(Ch), 4))
    else if Ch = '\' then
      Result := Result + '\\'
    else
      Result := Result + Ch;
end;

{ new WebSocket(address, protocols): what is wrong with either throws at once. }
procedure NewWebSocket(C: TCall);
var
  S: TWebSocket;
  W: TDOMWindow;
  Url: TGURL;
  Protocols: array of UnicodeString;
  Names: TStringArray;
  I, J: LongInt;

  procedure Refuse(const Text: UnicodeString);
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, Text);
  end;

begin
  W := WindowOfRealm(C.Realm);
  { always UTF-8, however the document is written }
  Url := BaseUrl(W.Document).Resolve(SV(C.Text(0)));
  { http is as good as ws, and https as wss. }
  if Url.IsValid and Url.SchemeIsHTTPOrHTTPS then
    Url := GURL('ws' + Copy(Url.Spec, 5, MaxInt));
  if not Url.IsValid then
  begin
    Refuse('The URL ''' + C.Text(0) + ''' is invalid.');
    Exit;
  end;
  if not Url.SchemeIs('ws') and not Url.SchemeIs('wss') then
  begin
    Refuse('The URL''s scheme must be either ''http'', ''https'', ''ws'', or ''wss''. ''' + UTF8Decode(Url.Scheme) +
      ''' is not allowed.');
    Exit;
  end;
  if Url.HasRef then
  begin
    Refuse('The URL contains a fragment identifier (''' + UTF8Decode(Url.Ref) + '''). Fragment identifiers are not ' +
      'allowed in WebSocket URLs.');
    Exit;
  end;
  { One name or a list of them. Each has to be right, and none may be there twice. }
  Protocols := nil;
  if C.Has(1) then
    if C.Args[1].Kind = TIdlKind.kSequence then
    begin
      SetLength(Protocols, Length(C.Args[1].Items));
      for I := 0 to High(Protocols) do
        Protocols[I] := C.Args[1].Items[I].Text;
    end
    else
      Protocols := [C.Text(1)];
  for I := 0 to High(Protocols) do
    if not IsValidSubprotocolString(Protocols[I]) then
    begin
      Refuse('The subprotocol ''' + EncodeSubprotocolString(Protocols[I]) + ''' is invalid.');
      Exit;
    end;
  for I := 1 to High(Protocols) do
    for J := 0 to I - 1 do
      if Protocols[I] = Protocols[J] then
      begin
        Refuse('The subprotocol ''' + EncodeSubprotocolString(Protocols[I]) + ''' is duplicated.');
        Exit;
      end;
  { A page that came over a safe way may not open one that is not. }
  if Url.SchemeIs('ws') and GURL(W.Document.Url).SchemeIs('https') then
  begin
    C.Throw(TDOMExceptionCode.kSecurityError, 'An insecure WebSocket connection may not be initiated from a page ' +
      'loaded over HTTPS.');
    Exit;
  end;
  S := TWebSocket.Create;
  S.Window := W;
  S.Url := Url;
  S.BinaryType := 'blob';
  SetLength(Names, Length(Protocols));
  for I := 0 to High(Protocols) do
    Names[I] := RawByteString(Protocols[I]);
  S.Open(Names);
  C.Return(S);
end;

procedure GetUrl(C: TCall); begin C.ReturnText(UrlText(This(C).Url)); end;
procedure GetState(C: TCall); begin C.ReturnInt(This(C).State); end;
procedure GetAmount(C: TCall); begin C.ReturnNumber(This(C).BufferedAmount + This(C).AmountAfterClose); end;
procedure GetExtensions(C: TCall); begin C.ReturnText(This(C).Extensions); end;
procedure GetProtocol(C: TCall); begin C.ReturnText(This(C).Protocol); end;
procedure GetBinaryType(C: TCall); begin C.ReturnText(This(C).BinaryType); end;
procedure SetBinaryType(C: TCall); begin This(C).BinaryType := C.Text(0); end;

{ close(code, reason): only some codes are for scripts. }
procedure Close(C: TCall);
var
  Code: Int64;
  Reason: RawByteString;
begin
  { without a code the server is told nothing, but a reason needs one }
  Code := kWebSocketErrorNoStatusReceived;
  Reason := '';
  if C.Has(1) then
    Reason := UTF8Encode(C.Text(1));
  if Reason <> '' then
    Code := kNormalClosure;
  if C.Has(0) then
  begin
    Code := C.Int(0);
    if (Code <> kNormalClosure) and ((Code < kMinimumUserDefined) or (Code > kMaximumUserDefined)) then
    begin
      C.Throw(TDOMExceptionCode.kInvalidAccessError, 'The close code must be either 1000, or between 3000 and 4999. ' +
        UnicodeString(IntToStr(Code)) + ' is neither.');
      Exit;
    end;
  end;
  if Length(Reason) > kMaxReasonSizeInBytes then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The close reason must not be greater than ' +
      UnicodeString(IntToStr(kMaxReasonSizeInBytes)) + ' UTF-8 bytes.');
    Exit;
  end;
  case This(C).State of
    kConnecting:
    begin
      This(C).State := kClosing;
      { nothing of the connection counts any more }
      This(C).Release;
      Post(This(C), TNews.kFailed, 'WebSocket is closed before the connection is established.');
    end;
    kOpen:
    begin
      This(C).State := kClosing;
      if This(C).Channel <> nil then
        This(C).Channel.Close(Code, Reason);
    end;
  end;
end;

{ send(): what cannot be sent any more is only counted. }
procedure Send(C: TCall);
var
  Data: RawByteString;
  IsText: Boolean;
begin
  if This(C).State = kConnecting then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Still in CONNECTING state.');
    Exit;
  end;
  IsText := False;
  case C.Args[0].Kind of
    TIdlKind.kInterface: Data := TBlob(C.Obj(0)).Data;
    TIdlKind.kArrayBuffer, TIdlKind.kSharedArrayBuffer, TIdlKind.kArrayBufferView, TIdlKind.kTypedArray:
      Data := BytesOf(C.Value(0));
  else
    Data := UTF8Encode(C.Text(0));
    IsText := True;
  end;
  if (This(C).State <> kOpen) or (This(C).Channel = nil) then
  begin
    This(C).AmountAfterClose := This(C).AmountAfterClose + Length(Data);
    Exit;
  end;
  This(C).BufferedAmount := This(C).BufferedAmount + Length(Data);
  This(C).Channel.Send(IsText, Data);
end;

procedure RegisterWebSockets;
begin
  Method(WebSocket_constructor, NewWebSocket);
  Getter(WebSocket_url, GetUrl);
  Getter(WebSocket_readyState, GetState);
  Getter(WebSocket_bufferedAmount, GetAmount);
  Getter(WebSocket_extensions, GetExtensions);
  Getter(WebSocket_protocol, GetProtocol);
  Attribute(WebSocket_binaryType, GetBinaryType, SetBinaryType);
  Method(WebSocket_close, Close);
  Method(WebSocket_send, Send);
end;

end.
