{ blink.dom_websocket - WebSocket. After Chromium 150's third_party/blink/renderer/modules/websockets/dom_websocket.*,
  websocket_common.* and websocket.idl. Copyright 2009, 2011, 2012 Google Inc., The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here: nothing carries the bytes yet. Each connection fails, in the way in which one fails where
  nobody listens. }
unit blink.dom_websocket;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterWebSockets;

implementation

uses
  SysUtils, url.gurl, base.strings.string_view, blink.blob, blink.heap, blink.event, blink.event_loop, blink.idl,
  blink.local_frame, blink.reflection, blink.script_wrappable, blink.v8_binding;

const
  kConnecting = 0;
  kClosing = 2;
  kClosed = 3;

  kNormalClosure = 1000;
  kAbnormalClosure = 1006;
  kMinimumUserDefined = 3000;
  kMaximumUserDefined = 4999;
  kMaxReasonSizeInBytes = 123;

type
  { What a script sees. It says what it has to say, as if there was a network without anybody in it. }
  TWebSocket = class(TEventTarget)
  public
    Window: TDOMWindow;
    Url: TGURL;
    State: LongInt;
    BinaryType: UnicodeString;
    { bytes that somebody still wanted to send when it was closed }
    BufferedAmount: Double;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

  { it has not worked }
  TFailTask = class(TTask)
  public
    Socket: TWebSocket;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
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

procedure TFailTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Socket);
end;

{ It has not worked: the page is told with error and then close, with the code for a connection that broke. }
procedure TFailTask.Run;
var
  E: TEvent;
begin
  if Socket.Window.Holds(Self) then
    Exit;
  Socket.State := kClosed;
  Socket.Fire('error');
  E := TEvent.CreateOf(iCloseEvent, 'close');
  E.Fields.PutFlag('wasClean', False);
  E.Fields.PutNumber('code', kAbnormalClosure);
  E.Fields.PutText('reason', '');
  Socket.DispatchEvent(E);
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
  T: TFailTask;
  Url: TGURL;
  Protocols: array of UnicodeString;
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
  { As if the other side did not answer. }
  T := TFailTask.Create;
  T.Socket := S;
  PostTask(T);
  C.Return(S);
end;

procedure GetUrl(C: TCall); begin C.ReturnText(UrlText(This(C).Url)); end;
procedure GetState(C: TCall); begin C.ReturnInt(This(C).State); end;
procedure GetAmount(C: TCall); begin C.ReturnNumber(This(C).BufferedAmount); end;
{ extensions and protocol: nothing was agreed upon. }
procedure GetNothing(C: TCall); begin C.ReturnText(''); end;
procedure GetBinaryType(C: TCall); begin C.ReturnText(This(C).BinaryType); end;
procedure SetBinaryType(C: TCall); begin This(C).BinaryType := C.Text(0); end;

{ close(code, reason): only some codes are for scripts. }
procedure Close(C: TCall);
var
  Code: Int64;
begin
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
  if C.Has(1) and (Length(UTF8Encode(C.Text(1))) > kMaxReasonSizeInBytes) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The close reason must not be greater than ' +
      UnicodeString(IntToStr(kMaxReasonSizeInBytes)) + ' UTF-8 bytes.');
    Exit;
  end;
  if This(C).State = kConnecting then
    This(C).State := kClosing;
end;

{ send(): what cannot be sent any more is only counted. }
procedure Send(C: TCall);
var
  Size: Double;
begin
  if This(C).State = kConnecting then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Still in CONNECTING state.');
    Exit;
  end;
  case C.Args[0].Kind of
    TIdlKind.kInterface: Size := Length(TBlob(C.Obj(0)).Data);
    TIdlKind.kArrayBuffer, TIdlKind.kSharedArrayBuffer, TIdlKind.kArrayBufferView, TIdlKind.kTypedArray:
      Size := Length(BytesOf(C.Value(0)));
  else
    Size := Length(UTF8Encode(C.Text(0)));
  end;
  This(C).BufferedAmount := This(C).BufferedAmount + Size;
end;

procedure RegisterWebSockets;
begin
  Method(WebSocket_constructor, NewWebSocket);
  Getter(WebSocket_url, GetUrl);
  Getter(WebSocket_readyState, GetState);
  Getter(WebSocket_bufferedAmount, GetAmount);
  Getter(WebSocket_extensions, GetNothing);
  Getter(WebSocket_protocol, GetNothing);
  Attribute(WebSocket_binaryType, GetBinaryType, SetBinaryType);
  Method(WebSocket_close, Close);
  Method(WebSocket_send, Send);
end;

end.
