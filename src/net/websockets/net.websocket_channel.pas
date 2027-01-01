{ net.websocket_channel - one connection of a WebSocket from its first question to its end,
  RFC 6455. After net/websockets
  of Chromium 150.0.7871.323: websocket_channel.*, websocket_stream.*, websocket_basic_stream.*,
  websocket_basic_handshake_stream.*, websocket_handshake_stream_base.* and websocket_handshake_challenge.*. Copyright
  2012-2025 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  It begins as a question in HTTP with the header Upgrade. If the server agrees it answers 101, and from then
    on both send
  frames over the same connection. To end it each side sends a frame that says so, and then the server closes the
  connection.

  What is different here:
  - Nothing calls back from below. Step does what can be done without waiting, and tells the listener of it.
  - Messages are put together here, so the listener only gets whole ones.
  - It is always HTTP/1.1; Chromium can also use a connection with HTTP/2 that is there already.
  - Servers that want a password are not answered. }
unit net.websocket_channel;

{$mode delphi}{$H+}

interface

uses
  url.gurl, net.stream_socket, net.http_util, net.http_network_session, net.url_request_http_job, net.websocket_frame,
  net.websocket_extension, net.websocket_deflate_stream;

type
  { Who wants to know what happens. After OnFail and OnDrop nothing more comes }
  TWebSocketListener = class
  public
    { The names of the protocol and of the extensions that the server has chosen }
    procedure OnOpen(const SubProtocol, Extensions: RawByteString); virtual; abstract;
    { a line of the header of the answer, for cookies. Also of an answer that says no }
    procedure OnHeader(const Name, Value: RawByteString); virtual; abstract;
    { a text is valid UTF-8 }
    procedure OnMessage(IsText: Boolean; const Data: RawByteString); virtual; abstract;
    { so many bytes of messages have been handed to the system since the last time }
    procedure OnSent(Bytes: Int64); virtual; abstract;
    { the server has said that it wants to end it }
    procedure OnClosing; virtual; abstract;
    { It has not worked, or one of the two has not kept to the rules }
    procedure OnFail(const Message: RawByteString); virtual; abstract;
    { The connection has ended. WasClean: both have said so before }
    procedure OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString); virtual; abstract;
  end;

  TWebSocketState = (
    { the question has been asked }
    wsConnecting,
    wsConnected,
    { we have said that we want to end it, and wait for the server to say the same }
    wsSendClosed,
    { both have said so; now the server should close the connection }
    wsCloseWait,
    wsClosed);

  { What whoever uses a WebSocket has to do with it. A page process has another one than the browser: there the browser is
    between it and the network }
  TWebSocketConnection = class
  public
    { a whole message }
    procedure Send(IsText: Boolean; const Data: RawByteString); virtual; abstract;
    { Code is kWebSocketErrorNoStatusReceived to say nothing more }
    procedure Close(Code: LongInt; const Reason: RawByteString); virtual; abstract;
  end;

  TWebSocketChannel = class(TWebSocketConnection)
  private
    FContext: TURLRequestContext;
    FListener: TWebSocketListener;
    FUrl: TGURL;
    FProtocols: TStringArray;
    { what the server has to answer with, so that it is clear that it knows what this is about }
    FAccept: RawByteString;
    FTransaction: THttpNetworkTransaction;
    FSocket: TStreamSocket;
    FState: TWebSocketState;
    FParser: TWebSocketFrameParser;
    { nil if messages are not compressed }
    FDeflate: TWebSocketDeflateStream;
    { bytes that have not been sent yet, from FSentTo on, and how much of messages is in them }
    FOut: RawByteString;
    FSentTo: SizeInt;
    FOutPayload: Int64;
    { the message that is coming, whose last frame is not there yet }
    FMessage: RawByteString;
    FIsInMessage, FIsText: Boolean;
    { when to stop waiting for the other side. 0: never }
    FCloseAt: Int64;
    { There is something to do at once, so it makes no sense to wait: more to read than was taken, or a frame that has
      just been made }
    FHasMore: Boolean;
    { what the server has said at the end }
    FHasClose: Boolean;
    FCloseCode: LongInt;
    FCloseReason: RawByteString;
    procedure Connect;
    procedure Begin_(Socket: TStreamSocket; const SubProtocol, Extensions, Rest: RawByteString);
    function Upgrade(out SubProtocol, Extensions: RawByteString): RawByteString;
    procedure Disconnect;
    procedure SendFrame(OpCode: Byte; const Payload: RawByteString);
    procedure SendClose(Code: LongInt; const Reason: RawByteString);
    function Flush: Boolean;
    procedure ReadFrames;
    procedure HandleFrame(const Frame: TWebSocketFrame);
    procedure HandleData(const Frame: TWebSocketFrame);
    procedure HandleClose(const Payload: RawByteString);
    procedure Fail(const Message: RawByteString; Code: LongInt; const Reason: RawByteString);
    procedure Lost(Error: LongInt);
    procedure Drop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
  public
    { Headers: Origin, and cookies if there are any. Listener stays the caller's }
    constructor Create(Context: TURLRequestContext; const Url: TGURL; const Protocols: TStringArray;
      const Headers: TNameValues; Listener: TWebSocketListener);
    { One whose question has been answered, for tests. Socket belongs to it from now on; Rest has come over it already }
    constructor CreateConnected(Context: TURLRequestContext; Socket: TStreamSocket; const Rest: RawByteString;
      Deflate: TWebSocketDeflateStream; Listener: TWebSocketListener);
    { also in the middle of it }
    destructor Destroy; override;
    { Goes as far as it can without waiting }
    procedure Step;
    procedure Send(IsText: Boolean; const Data: RawByteString); override;
    procedure Close(Code: LongInt; const Reason: RawByteString); override;
    { when Step must be called even if nothing comes }
    function Deadline: Int64;
    property State: TWebSocketState read FState;
  end;

{ the answer to Sec-WebSocket-Key }
function ComputeSecWebSocketAccept(const Key: RawByteString): RawByteString;

implementation

uses
  SysUtils, blaise.platform, base.base64, base.rand_util, base.strings.string_view, base.strings.string_util,
  boringssl.digest, net.net_errors, net.http_response_headers, net.http_stream, net.spdy_session;

const
  { how long the server may take to say that it closes too, and then to close the connection }
  kClosingHandshakeTimeout = 60 * 1000000;
  kUnderlyingConnectionCloseTimeout = 2 * 1000000;
  { what fits into a frame after the number }
  kMaximumCloseReasonLength = kMaxControlFramePayload - 2;
  kRawChallengeLength = 16;
  { More is not read at once, so that others get their turn. }
  kMaxBytesPerStep = 1 shl 20;

function ComputeSecWebSocketAccept(const Key: RawByteString): RawByteString;
begin
  { this number stands in the RFC }
  Result := Base64Encode(SV(EVP_Digest(TEVP_MD.sha1, Key + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11')));
end;

constructor TWebSocketChannel.Create(Context: TURLRequestContext; const Url: TGURL;
  const Protocols: net.http_util.TStringArray;
  const Headers: TNameValues; Listener: TWebSocketListener);
var
  Request: THttpRequestInfo;
  Line: TNameValue;
  Key, List: RawByteString;
  I: SizeInt;
begin
  inherited Create;
  FContext := Context;
  FListener := Listener;
  FUrl := Url;
  FProtocols := Protocols;
  FParser := TWebSocketFrameParser.Create;
  { a host that has said over TLS that it wants nothing else }
  if FUrl.SchemeIs('ws') and Context.Security.ShouldUpgradeToSSL(FUrl.Host) then
    FUrl := TGURL.Create(SV('wss' + Copy(FUrl.Spec, 3, MaxInt)));
  Request := Default(THttpRequestInfo);
  Request.Method := 'GET';
  Request.Url := FUrl;
  Request.SetHeader('Connection', 'Upgrade');
  Request.SetHeader('Pragma', 'no-cache');
  Request.SetHeader('Cache-Control', 'no-cache');
  if Context.UserAgent <> '' then
    Request.SetHeader('User-Agent', Context.UserAgent);
  Request.SetHeader('Upgrade', 'websocket');
  Request.SetHeader('Sec-WebSocket-Version', '13');
  if FUrl.SchemeIsCryptographic then
    Request.SetHeader('Accept-Encoding', 'gzip, deflate, br, zstd')
  else
    Request.SetHeader('Accept-Encoding', 'gzip, deflate');
  if Context.AcceptLanguage <> '' then
    Request.SetHeader('Accept-Language', Context.AcceptLanguage);
  for Line in Headers do
    Request.SetHeader(Line.Name, Line.Value);
  Key := Base64Encode(SV(RandBytesAsString(kRawChallengeLength)));
  FAccept := ComputeSecWebSocketAccept(Key);
  Request.SetHeader('Sec-WebSocket-Key', Key);
  Request.SetHeader('Sec-WebSocket-Extensions', kWebSocketExtensionsOffer);
  if Protocols <> nil then
  begin
    List := Protocols[0];
    for I := 1 to High(Protocols) do
      List := List + ', ' + Protocols[I];
    Request.SetHeader('Sec-WebSocket-Protocol', List);
  end;
  FTransaction := THttpNetworkTransaction.Create(Context.Session, Request);
  FHasMore := True;
end;

constructor TWebSocketChannel.CreateConnected(Context: TURLRequestContext; Socket: TStreamSocket;
  const Rest: RawByteString; Deflate: TWebSocketDeflateStream; Listener: TWebSocketListener);
begin
  inherited Create;
  FContext := Context;
  FListener := Listener;
  FParser := TWebSocketFrameParser.Create;
  FDeflate := Deflate;
  Begin_(Socket, '', '', Rest);
end;

destructor TWebSocketChannel.Destroy;
begin
  Disconnect;
  FDeflate.Free;
  FParser.Free;
  inherited;
end;

{ Lets go of the connection. The server hears that by the end of what comes. }
procedure TWebSocketChannel.Disconnect;
begin
  FreeAndNil(FTransaction);
  if FSocket <> nil then
  begin
    FContext.Session.Unwatch(FSocket);
    FSocket.Disconnect;
    FreeAndNil(FSocket);
  end;
end;

function TWebSocketChannel.Deadline: Int64;
begin
  Result := High(Int64);
  if FCloseAt <> 0 then
    Result := FCloseAt;
  if FHasMore then
    Result := 0;
end;

procedure TWebSocketChannel.Step;
begin
  FHasMore := False;
  if FState = wsConnecting then
    Connect;
  if not (FState in [wsConnecting, wsClosed]) and Flush then
    ReadFrames;
  if (FState <> wsClosed) and (FCloseAt <> 0) and (PlatformMicros >= FCloseAt) then
    if FHasClose then
      Drop(True, FCloseCode, FCloseReason)
    else
      Drop(False, kWebSocketErrorAbnormalClosure, '');
end;

{ --- the first question and its answer --- }

procedure TWebSocketChannel.Connect;
const
  kPrefix = 'Error during WebSocket handshake: ';
var
  Error: LongInt;
  Problem, Rest, SubProtocol, Extensions: RawByteString;
  Line: TNameValue;
  Socket: TStreamSocket;
begin
  Error := FTransaction.Start;
  if Error = ERR_IO_PENDING then
    Exit;
  Problem := '';
  if Error = OK then
    for Line in FTransaction.Response.Lines do
      FListener.OnHeader(Line.Name, Line.Value);
  if Error = ERR_EMPTY_RESPONSE then
    Problem := 'Connection closed before receiving a handshake response'
  else if Error <> OK then
    Problem := 'Error in connection establishment: ' + ErrorToString(Error)
  else if FTransaction.Response.ResponseCode <> 101 then
    Problem := kPrefix + 'Unexpected response code: ' + IntToStr(FTransaction.Response.ResponseCode)
  else
  begin
    Problem := Upgrade(SubProtocol, Extensions);
    if Problem <> '' then
      Problem := kPrefix + Problem;
  end;
  if Problem <> '' then
  begin
    Disconnect;
    FState := wsClosed;
    FListener.OnFail(Problem);
    Exit;
  end;
  Socket := FTransaction.TakeConnection(Rest);
  FreeAndNil(FTransaction);
  Begin_(Socket, SubProtocol, Extensions, Rest);
end;

{ From now on there are frames on the connection. }
procedure TWebSocketChannel.Begin_(Socket: TStreamSocket; const SubProtocol, Extensions, Rest: RawByteString);
var
  Frames: TWebSocketFrames;
  Frame: TWebSocketFrame;
  IsRight: Boolean;
begin
  FSocket := Socket;
  FContext.Session.Watch(FSocket);
  FState := wsConnected;
  FListener.OnOpen(SubProtocol, Extensions);
  { Frames may have come with the answer already. }
  Frames := nil;
  IsRight := FParser.Decode(Rest, Frames);
  if (FDeflate <> nil) and not FDeflate.Inflate(Frames) then
    IsRight := False;
  for Frame in Frames do
    if FState <> wsClosed then
      HandleFrame(Frame);
  if not IsRight and (FState <> wsClosed) then
    Fail('Invalid frame header', kWebSocketErrorProtocolError, 'WebSocket Protocol Error');
end;

{ Looks whether the answer is right. '' or what is wrong with it. }
function TWebSocketChannel.Upgrade(out SubProtocol, Extensions: RawByteString): RawByteString;
var
  Headers: THttpResponseHeaders;

  { A header that must be there once. }
  function Single(const Name: RawByteString; out Value: RawByteString): RawByteString;
  var
    Iter: SizeInt;
    Other: RawByteString;
  begin
    Iter := 0;
    if not Headers.EnumerateHeader(Iter, Name, Value) then
      Exit('''' + Name + ''' header is missing');
    if Headers.EnumerateHeader(Iter, Name, Other) then
      Exit('''' + Name + ''' header must not appear more than once in a response');
    Result := '';
  end;

  { The protocol has to be one of those that were offered. }
  function CheckProtocol(out Chosen: RawByteString): RawByteString;
  const
    kName = 'Sec-WebSocket-Protocol';
  var
    I: SizeInt;
  begin
    Chosen := '';
    if not Headers.HasHeader(kName) then
    begin
      Result := '';
      if FProtocols <> nil then
        Result := 'Sent non-empty ''' + kName + ''' header but no response was received';
      Exit;
    end;
    Result := Single(kName, Chosen);
    if FProtocols = nil then
      Exit('Response must not include ''' + kName + ''' header if not present in request: ' + Chosen);
    if Result <> '' then
      Exit;
    for I := 0 to High(FProtocols) do
      if FProtocols[I] = Chosen then
        Exit;
    Result := '''' + kName + ''' header value ''' + Chosen + ''' in response does not match any of sent values';
  end;

  function CheckExtensions(out Accepted: RawByteString): RawByteString;
  const
    kName = 'Sec-WebSocket-Extensions';
  var
    Value: RawByteString;
    All: TWebSocketExtensions;
    E: TWebSocketExtension;
    Parameters: TWebSocketDeflateParameters;
    IsDeflated: Boolean;
  begin
    Accepted := '';
    { commas divide the values of this header, but the extensions want it as a whole }
    if not Headers.GetNormalizedHeader(kName, Value) then
      Exit('');
    All := ParseWebSocketExtensions(Value);
    if All = nil then
      Exit('''' + kName + ''' header value is rejected by the parser: ' + Value);
    IsDeflated := False;
    for E in All do
    begin
      if E.Name <> 'permessage-deflate' then
        Exit('Found an unsupported extension ''' + E.Name + ''' in ''' + kName + ''' header');
      if IsDeflated then
        Exit('Received duplicate permessage-deflate response');
      IsDeflated := True;
      if not Parameters.Initialize(E, Result) or not Parameters.IsValidAsResponse(Result) then
        Exit('Error in permessage-deflate: ' + Result);
    end;
    FDeflate := TWebSocketDeflateStream.Create(Parameters);
    Accepted := Value;
    Result := '';
  end;

var
  Value: RawByteString;
begin
  Headers := FTransaction.Response;
  Result := Single('Upgrade', Value);
  if Result <> '' then
    Exit;
  if LowerCase(Value) <> 'websocket' then
    Exit('''Upgrade'' header value is not ''WebSocket'': ' + Value);
  Result := Single('Sec-WebSocket-Accept', Value);
  if Result <> '' then
    Exit;
  if Value <> FAccept then
    Exit('Incorrect ''Sec-WebSocket-Accept'' header value');
  if not Headers.HasHeader('Connection') then
    Exit('''Connection'' header is missing');
  if not Headers.HasHeaderValue('Connection', 'Upgrade') then
    Exit('''Connection'' header value must contain ''Upgrade''');
  Result := CheckProtocol(SubProtocol);
  if Result = '' then
    Result := CheckExtensions(Extensions);
end;

{ --- sending --- }

{ Puts a frame behind those that are waiting. Flush sends them. }
procedure TWebSocketChannel.SendFrame(OpCode: Byte; const Payload: RawByteString);
var
  Frame: TWebSocketFrame;
begin
  Frame := NewFrame(OpCode, True, Payload);
  if FDeflate <> nil then
    FDeflate.Deflate(Frame);
  { what has gone out already is thrown away now and then }
  if FSentTo > 65536 then
  begin
    Delete(FOut, 1, FSentTo);
    FSentTo := 0;
  end;
  FOut := FOut + FrameToBytes(Frame);
  FHasMore := True;
end;

{ Sends what is waiting. False if the connection is gone. }
function TWebSocketChannel.Flush: Boolean;
var
  Count: SizeInt;
  Payload: Int64;
begin
  while FSentTo < Length(FOut) do
  begin
    Count := FSocket.Write(PAnsiChar(FOut) + FSentTo, Length(FOut) - FSentTo);
    if Count = ERR_IO_PENDING then
      Exit(True);
    if Count <= 0 then
    begin
      { The server may have said something before it has closed. }
      FOut := '';
      FSentTo := 0;
      ReadFrames;
      if FState <> wsClosed then
        Drop(False, kWebSocketErrorAbnormalClosure, '');
      Exit(False);
    end;
    Inc(FSentTo, Count);
  end;
  FOut := '';
  FSentTo := 0;
  if FOutPayload > 0 then
  begin
    Payload := FOutPayload;
    FOutPayload := 0;
    FListener.OnSent(Payload);
  end;
  Result := FState <> wsClosed;
end;

procedure TWebSocketChannel.Send(IsText: Boolean; const Data: RawByteString);
begin
  if FState <> wsConnected then
    Exit;
  Inc(FOutPayload, Length(Data));
  if IsText then
    SendFrame(kOpCodeText, Data)
  else
    SendFrame(kOpCodeBinary, Data);
end;

procedure TWebSocketChannel.SendClose(Code: LongInt; const Reason: RawByteString);
begin
  if Code = kWebSocketErrorNoStatusReceived then
    SendFrame(kOpCodeClose, '')
  else
    SendFrame(kOpCodeClose, AnsiChar(Code shr 8) + AnsiChar(Code and $FF) + Reason);
end;

{ May this number be sent? 1004 to 1006 and 1015 say what has happened, but not to the other side. }
function IsStrictlyValidCloseStatusCode(Code: LongInt): Boolean;
begin
  case Code of
    1000..1005, 1007..1013, 3000..4999: Result := True;
  else
    Result := False;
  end;
end;

procedure TWebSocketChannel.Close(Code: LongInt; const Reason: RawByteString);
begin
  case FState of
    wsConnecting: Drop(False, kWebSocketErrorAbnormalClosure, '');
    wsConnected:
    begin
      FCloseAt := PlatformMicros + kClosingHandshakeTimeout;
      if not IsStrictlyValidCloseStatusCode(Code) or (Length(Reason) > kMaximumCloseReasonLength) then
        SendClose(kWebSocketErrorInternalServerError, '')
      else
        SendClose(Code, Reason);
      FState := wsSendClosed;
    end;
  end;
end;

{ --- what comes --- }

procedure TWebSocketChannel.ReadFrames;
var
  Buffer: array[0..32767] of Byte;
  Data: RawByteString;
  Count, I: SizeInt;
  Frames: TWebSocketFrames;
  IsRight: Boolean;
  Total: SizeInt;
begin
  Total := 0;
  while FState <> wsClosed do
  begin
    if Total > kMaxBytesPerStep then
    begin
      FHasMore := True;
      Exit;
    end;
    Count := FSocket.Read(@Buffer[0], SizeOf(Buffer));
    if Count = ERR_IO_PENDING then
      Exit;
    if Count <= 0 then
    begin
      if Count = 0 then
        Count := ERR_CONNECTION_CLOSED;
      Lost(Count);
      Exit;
    end;
    Inc(Total, Count);
    SetString(Data, PAnsiChar(@Buffer[0]), Count);
    Frames := nil;
    IsRight := FParser.Decode(Data, Frames);
    { what came before the mistake still counts }
    if (FDeflate <> nil) and not FDeflate.Inflate(Frames) then
      IsRight := False;
    for I := 0 to High(Frames) do
      if FState <> wsClosed then
        HandleFrame(Frames[I]);
    if not IsRight and (FState <> wsClosed) then
      Fail('Invalid frame header', kWebSocketErrorProtocolError, 'WebSocket Protocol Error');
  end;
end;

{ The connection has ended without our doing. That is right if both have said so before. }
procedure TWebSocketChannel.Lost(Error: LongInt);
begin
  if FHasClose then
    Drop(Error = ERR_CONNECTION_CLOSED, FCloseCode, FCloseReason)
  else
    Drop(False, kWebSocketErrorAbnormalClosure, '');
end;

procedure TWebSocketChannel.Drop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
begin
  Disconnect;
  FState := wsClosed;
  FListener.OnDrop(WasClean, Code, Reason);
end;

{ Something is against the rules. The server is told so, but nobody waits for it. }
procedure TWebSocketChannel.Fail(const Message: RawByteString; Code: LongInt; const Reason: RawByteString);
begin
  if FState = wsConnected then
  begin
    SendClose(Code, Reason);
    { if it does not go at once, it does not matter }
    FSocket.Write(PAnsiChar(FOut) + FSentTo, Length(FOut) - FSentTo);
  end;
  Disconnect;
  FState := wsClosed;
  FListener.OnFail(Message);
end;

procedure TWebSocketChannel.HandleFrame(const Frame: TWebSocketFrame);
const
  kNames: array[8..10] of RawByteString = ('Close', 'Ping', 'Pong');
var
  Name: RawByteString;
begin
  if Frame.IsMasked then
  begin
    Fail('A server must not mask any frames that it sends to the client.', kWebSocketErrorProtocolError,
      'Masked frame from server');
    Exit;
  end;
  if Frame.Reserved1 or Frame.Reserved2 or Frame.Reserved3 then
  begin
    Fail(Format('One or more reserved bits are on: reserved1 = %d, reserved2 = %d, reserved3 = %d',
      [Ord(Frame.Reserved1), Ord(Frame.Reserved2), Ord(Frame.Reserved3)]), kWebSocketErrorProtocolError,
      'Invalid reserved bit');
    Exit;
  end;
  if FState = wsCloseWait then
  begin
    Name := 'Unknown frame type';
    if IsKnownDataOpCode(Frame.OpCode) then
      Name := 'Data frame'
    else if Frame.OpCode in [kOpCodeClose..kOpCodePong] then
      Name := kNames[Frame.OpCode];
    Fail(Name + ' received after close', kWebSocketErrorProtocolError, '');
    Exit;
  end;
  case Frame.OpCode of
    kOpCodeContinuation, kOpCodeText, kOpCodeBinary: HandleData(Frame);
    { it wants to know whether we are still there }
    kOpCodePing:
      if FState = wsConnected then
      begin
        SendFrame(kOpCodePong, Frame.Payload);
        Flush;
      end;
    kOpCodePong: ;
    kOpCodeClose: HandleClose(Frame.Payload);
  else
    Fail(Format('Unrecognized frame opcode: %d', [Frame.OpCode]), kWebSocketErrorProtocolError, 'Unknown opcode');
  end;
end;

procedure TWebSocketChannel.HandleData(const Frame: TWebSocketFrame);
var
  Data: RawByteString;
begin
  { After we have said that it is over nothing counts any more. }
  if FState <> wsConnected then
    Exit;
  if (Frame.OpCode = kOpCodeContinuation) <> FIsInMessage then
  begin
    if FIsInMessage then
      Fail('Received start of new message but previous message is unfinished.', kWebSocketErrorProtocolError,
        'Previous data frame unfinished')
    else
      Fail('Received unexpected continuation frame.', kWebSocketErrorProtocolError, 'Unexpected continuation');
    Exit;
  end;
  if not FIsInMessage then
    FIsText := Frame.OpCode = kOpCodeText;
  FIsInMessage := not Frame.IsFinal;
  FMessage := FMessage + Frame.Payload;
  if FIsInMessage then
    Exit;
  Data := FMessage;
  FMessage := '';
  if FIsText and not IsStringUTF8AllowingNoncharacters(SV(Data)) then
    Fail('Could not decode a text frame as UTF-8.', kWebSocketErrorProtocolError, 'Invalid UTF-8 in text frame')
  else
    FListener.OnMessage(FIsText, Data);
end;

procedure TWebSocketChannel.HandleClose(const Payload: RawByteString);
var
  Said: TCloseFrame;
begin
  Said := ParseCloseFrame(Payload);
  if Said.Error <> '' then
  begin
    Fail(Said.Error, Said.Code, Said.Reason);
    Exit;
  end;
  FHasClose := True;
  FCloseCode := Said.Code;
  FCloseReason := Said.Reason;
  FCloseAt := PlatformMicros + kUnderlyingConnectionCloseTimeout;
  if FState = wsSendClosed then
  begin
    FState := wsCloseWait;
    Exit;
  end;
  { it says the same back }
  SendClose(FCloseCode, FCloseReason);
  FState := wsCloseWait;
  FListener.OnClosing;
  if FState = wsCloseWait then
    Flush;
end;

end.
