{ net.stream_socket - connections: plain ones, those with TLS, and those that a proxy
  makes for us. Each is wrapped around the one below it.
  Ported from net/socket/stream_socket.h, tcp_client_socket.cc, ssl_client_socket_impl.cc,
  net/http/http_proxy_client_socket.cc and net/ssl/openssl_ssl_util.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  Nothing here waits. What cannot be done yet gives ERR_IO_PENDING, and is asked again
  when something has come. For that AddPoll says what each connection waits for; the
  network then waits for all of them at once.

  What is different here:
  - The original calls back when something is done. Here it is asked again, with the same
    call, until the answer is not ERR_IO_PENDING. There is one thread and no waiting
    anywhere else, so that is simpler, and nothing can be called that is gone already.
  - A connection with TLS remembers no sessions, and knows no certificates of users. }
unit net.stream_socket;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  blaise.platform, boringssl.ssl, net.ip_address, net.cert_verify_proc, net.trust_store_chrome, net.net_errors;

type
  TPollList = array of TPlatformPoll;

  TStreamSocket = class
  public
    { OK, an error, or ERR_IO_PENDING: then ask again }
    function Connect: LongInt; virtual; abstract;
    { How many bytes have come, 0 if the other side has ended it, an error, or
      ERR_IO_PENDING. }
    function Read(P: Pointer; Len: SizeInt): SizeInt; virtual; abstract;
    { how many bytes have been taken: not always all }
    function Write(P: Pointer; Len: SizeInt): SizeInt; virtual; abstract;
    procedure Disconnect; virtual; abstract;
    { Whether it can be used once more: it is open, and nothing has come that nobody
      had asked for. }
    function IsConnectedAndIdle: Boolean; virtual; abstract;
    { what the last ERR_IO_PENDING waits for }
    procedure AddPoll(var List: TPollList); virtual; abstract;
    { Whether there is something to do that no poll will tell of. }
    function HasBuffered: Boolean; virtual;
    { the address of the other side, or of the proxy }
    function PeerAddress: TIPAddress; virtual; abstract;
  end;

  { straight to an address }
  TTCPClientSocket = class(TStreamSocket)
  private
    FSocket: TPlatformSocket;
    FAddress: TIPAddress;
    FPort: Word;
    FConnected, FWaitsToRead, FWaitsToWrite: Boolean;
  public
    constructor Create(const Address: TIPAddress; Port: Word);
    destructor Destroy; override;
    function Connect: LongInt; override;
    function Read(P: Pointer; Len: SizeInt): SizeInt; override;
    function Write(P: Pointer; Len: SizeInt): SizeInt; override;
    procedure Disconnect; override;
    function IsConnectedAndIdle: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function PeerAddress: TIPAddress; override;
  end;

  { Through a proxy that speaks HTTP: it is told where to go with CONNECT, and from then
    on it only hands on what it gets. }
  THttpProxyClientSocket = class(TStreamSocket)
  private
    FTransport: TStreamSocket;
    FOut, FHeaders: RawByteString;
    FConnected: Boolean;
  public
    { takes over Transport, which is connected to the proxy }
    constructor Create(Transport: TStreamSocket; const Host: RawByteString; Port: Word; const UserAgent,
      Authorization: RawByteString);
    destructor Destroy; override;
    function Connect: LongInt; override;
    function Read(P: Pointer; Len: SizeInt): SizeInt; override;
    function Write(P: Pointer; Len: SizeInt): SizeInt; override;
    procedure Disconnect; override;
    function IsConnectedAndIdle: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function PeerAddress: TIPAddress; override;
  end;

  TSSLClientSocket = class(TStreamSocket)
  private
    FTransport: TStreamSocket;
    FSSL: TSSLClient;
    FHost: RawByteString;
    FStore: TTrustStoreChrome;
    FStarted: Boolean;
    { encrypted, and not yet taken by the transport }
    FOut: RawByteString;
    FCertError, FTransportError: LongInt;
    FVerifyResult: TCertVerifyResult;
    function VerifyPeer(Client: TSSLClient; var Alert: Byte): TSSLVerifyResult;
    function Flush: LongInt;
    function Fill: LongInt;
    function SSLError: LongInt;
  public
    { Takes over Transport. Host, without brackets, is whom the certificate must be for. Store: whom we
      trust. Alpn: which protocols we would speak. }
    constructor Create(Transport: TStreamSocket; const Host: RawByteString; const Alpn: TByteStringArray;
      Store: TTrustStoreChrome);
    destructor Destroy; override;
    function Connect: LongInt; override;
    function Read(P: Pointer; Len: SizeInt): SizeInt; override;
    function Write(P: Pointer; Len: SizeInt): SizeInt; override;
    procedure Disconnect; override;
    function IsConnectedAndIdle: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function HasBuffered: Boolean; override;
    function PeerAddress: TIPAddress; override;
    { what the handshake has given: version, cipher, protocol }
    property SSL: TSSLClient read FSSL;
    property VerifyResult: TCertVerifyResult read FVerifyResult;
  end;

{ what a socket says, as an error of the network }
function MapSystemError(Error: TPlatformSocketError): LongInt;
{ BoringSSL's name for what went wrong, as an error of the network }
function MapOpenSSLError(const Name: RawByteString): LongInt;

implementation

uses boringssl.pki.der, net.x509_certificate, net.http_util, net.http_response_headers, brotli.decode;

const
  { as much as one record with its encryption }
  kReadSize = 16384 + 256;

function MapSystemError(Error: TPlatformSocketError): LongInt;
begin
  case Error of
    pseOk: Result := OK;
    pseWouldBlock: Result := ERR_IO_PENDING;
    pseRefused: Result := ERR_CONNECTION_REFUSED;
    pseReset: Result := ERR_CONNECTION_RESET;
    pseTimedOut: Result := ERR_CONNECTION_TIMED_OUT;
    pseUnreachable: Result := ERR_ADDRESS_UNREACHABLE;
    pseAddressInvalid: Result := ERR_ADDRESS_INVALID;
    pseDenied: Result := ERR_NETWORK_ACCESS_DENIED;
    pseMessageTooBig: Result := ERR_MSG_TOO_BIG;
  else
    Result := ERR_FAILED;
  end;
end;

function TStreamSocket.HasBuffered: Boolean;
begin
  Result := False;
end;

{ ---- TTCPClientSocket ---- }

constructor TTCPClientSocket.Create(const Address: TIPAddress; Port: Word);
begin
  inherited Create;
  FSocket := NoSocket;
  FAddress := Address;
  FPort := Port;
end;

destructor TTCPClientSocket.Destroy;
begin
  Disconnect;
  inherited;
end;

function TTCPClientSocket.Connect: LongInt;
var Poll: array[0..0] of TPlatformPoll;
begin
  if FConnected then Exit(OK);
  if FSocket = NoSocket then
    Result := MapSystemError(PlatformConnect(FAddress, FPort, False, FSocket))
  else
  begin
    { when it can be written to, it has been decided }
    Poll[0].Socket := FSocket;
    Poll[0].WantRead := False;
    Poll[0].WantWrite := True;
    if not PlatformPoll(Poll, 0) or not Poll[0].CanWrite then Exit(ERR_IO_PENDING);
    Result := MapSystemError(PlatformConnected(FSocket));
  end;
  FWaitsToWrite := Result = ERR_IO_PENDING;
  FConnected := Result = OK;
  if (Result = ERR_FAILED) or (Result = ERR_CONNECTION_RESET) then Result := ERR_CONNECTION_FAILED;
end;

function TTCPClientSocket.Read(P: Pointer; Len: SizeInt): SizeInt;
var Error: TPlatformSocketError;
begin
  if not FConnected then Exit(ERR_SOCKET_NOT_CONNECTED);
  Error := PlatformReceive(FSocket, P, Len, Result);
  if Error <> pseOk then Result := MapSystemError(Error);
  FWaitsToRead := Result = ERR_IO_PENDING;
end;

function TTCPClientSocket.Write(P: Pointer; Len: SizeInt): SizeInt;
var Error: TPlatformSocketError;
begin
  if not FConnected then Exit(ERR_SOCKET_NOT_CONNECTED);
  Error := PlatformSend(FSocket, P, Len, Result);
  if Error <> pseOk then Result := MapSystemError(Error);
  FWaitsToWrite := Result = ERR_IO_PENDING;
end;

procedure TTCPClientSocket.Disconnect;
begin
  if FSocket <> NoSocket then PlatformCloseSocket(FSocket);
  FSocket := NoSocket;
  FConnected := False;
  FWaitsToRead := False;
  FWaitsToWrite := False;
end;

function TTCPClientSocket.IsConnectedAndIdle: Boolean;
var Poll: array[0..0] of TPlatformPoll;
begin
  if not FConnected then Exit(False);
  { It can be read from if something has come, and also if the other side has closed it. }
  Poll[0].Socket := FSocket;
  Poll[0].WantRead := True;
  Poll[0].WantWrite := False;
  Result := not (PlatformPoll(Poll, 0) and Poll[0].CanRead);
end;

procedure TTCPClientSocket.AddPoll(var List: TPollList);
var N: SizeInt;
begin
  if (FSocket = NoSocket) or not (FWaitsToRead or FWaitsToWrite) then Exit;
  N := Length(List);
  SetLength(List, N + 1);
  List[N].Socket := FSocket;
  List[N].WantRead := FWaitsToRead;
  List[N].WantWrite := FWaitsToWrite;
end;

function TTCPClientSocket.PeerAddress: TIPAddress;
begin
  Result := FAddress;
end;

{ ---- THttpProxyClientSocket ---- }

constructor THttpProxyClientSocket.Create(Transport: TStreamSocket; const Host: RawByteString; Port: Word;
  const UserAgent, Authorization: RawByteString);
var Where, Number: RawByteString;
begin
  inherited Create;
  FTransport := Transport;
  Str(Port, Number);
  Where := Host + ':' + Number;
  if Pos(RawByteString(':'), Host) > 0 then Where := '[' + Host + ']:' + Number;
  FOut := 'CONNECT ' + Where + ' HTTP/1.1'#13#10'Host: ' + Where + #13#10'Proxy-Connection: keep-alive'#13#10;
  if UserAgent <> '' then FOut := FOut + 'User-Agent: ' + UserAgent + #13#10;
  if Authorization <> '' then FOut := FOut + 'Proxy-Authorization: ' + Authorization + #13#10;
  FOut := FOut + #13#10;
end;

destructor THttpProxyClientSocket.Destroy;
begin
  FTransport.Free;
  inherited;
end;

function THttpProxyClientSocket.Connect: LongInt;
const kMaxHeaders = 65536;
var
  N: SizeInt;
  C: AnsiChar;
  Answer: THttpResponseHeaders;
begin
  if FConnected then Exit(OK);
  while FOut <> '' do
  begin
    N := FTransport.Write(PAnsiChar(FOut), Length(FOut));
    if N < 0 then Exit(N);
    System.Delete(FOut, 1, N);
  end;
  repeat
    { One after the other, so that nothing is taken that belongs to what comes behind it.
      This is done once for a connection, and it is short. }
    N := FTransport.Read(@C, 1);
    if N < 0 then Exit(N);
    if N = 0 then Exit(ERR_CONNECTION_CLOSED);
    FHeaders := FHeaders + C;
    if Length(FHeaders) > kMaxHeaders then Exit(ERR_RESPONSE_HEADERS_TOO_BIG);
  until (C = #10) and (LocateEndOfHeaders(PAnsiChar(FHeaders), Length(FHeaders)) > 0);
  Answer := THttpResponseHeaders.FromText(FHeaders);
  { Whatever else a proxy says is not from the site, so nobody must see it as such. }
  if Answer.Version < HTTP_1_0 then Exit(ERR_TUNNEL_CONNECTION_FAILED);
  case Answer.ResponseCode of
    200: FConnected := True;
    407: Exit(ERR_PROXY_AUTH_UNSUPPORTED);
  else
    Exit(ERR_TUNNEL_CONNECTION_FAILED);
  end;
  Result := OK;
end;

function THttpProxyClientSocket.Read(P: Pointer; Len: SizeInt): SizeInt;
begin
  Result := FTransport.Read(P, Len);
end;

function THttpProxyClientSocket.Write(P: Pointer; Len: SizeInt): SizeInt;
begin
  Result := FTransport.Write(P, Len);
end;

procedure THttpProxyClientSocket.Disconnect;
begin
  FTransport.Disconnect;
  FConnected := False;
end;

function THttpProxyClientSocket.IsConnectedAndIdle: Boolean;
begin
  Result := FConnected and FTransport.IsConnectedAndIdle;
end;

procedure THttpProxyClientSocket.AddPoll(var List: TPollList);
begin
  FTransport.AddPoll(List);
end;

function THttpProxyClientSocket.PeerAddress: TIPAddress;
begin
  Result := FTransport.PeerAddress;
end;

{ ---- TSSLClientSocket ---- }

function DecompressBrotli(const Data: RawByteString; Len: SizeInt; out Unpacked: RawByteString): Boolean;
var Size: SizeUInt;
begin
  SetLength(Unpacked, Len);
  Size := Len;
  Result := (BrotliDecoderDecompress(Length(Data), PByte(Data), Size, PByte(Unpacked)) = BROTLI_DECODER_RESULT_SUCCESS)
    and (Size = SizeUInt(Len));
end;

constructor TSSLClientSocket.Create(Transport: TStreamSocket; const Host: RawByteString; const Alpn: TByteStringArray;
  Store: TTrustStoreChrome);
var Address: TIPAddress;
begin
  inherited Create;
  FTransport := Transport;
  FHost := Host;
  FStore := Store;
  FSSL := TSSLClient.Create;
  { numbers are no names, RFC 6066 }
  if not ParseIPLiteral(Host, Address) then FSSL.Hostname := Host;
  FSSL.AlpnProtocols := Alpn;
  FSSL.OnVerify := VerifyPeer;
  SetLength(FSSL.CertDecompressors, 1);
  FSSL.CertDecompressors[0].AlgId := TLSEXT_cert_compression_brotli;
  FSSL.CertDecompressors[0].Decompress := DecompressBrotli;
end;

destructor TSSLClientSocket.Destroy;
begin
  FSSL.Free;
  FTransport.Free;
  inherited;
end;

function TSSLClientSocket.VerifyPeer(Client: TSSLClient; var Alert: Byte): TSSLVerifyResult;
const
  kAlertCertificateExpired = 45;
  kAlertCertificateUnknown = 46;
  kAlertUnknownCa = 48;
begin
  FCertError := VerifyCertificate(TByteStrings(Client.PeerCertificates), FHost,
    TimeFromPosix(PlatformTimeOfDay div 1000000), FStore, FVerifyResult);
  if FCertError = OK then Exit(ssl_verify_ok);
  case FCertError of
    ERR_CERT_DATE_INVALID: Alert := kAlertCertificateExpired;
    ERR_CERT_AUTHORITY_INVALID: Alert := kAlertUnknownCa;
  else
    Alert := kAlertCertificateUnknown;
  end;
  Result := ssl_verify_invalid;
end;

function MapOpenSSLError(const Name: RawByteString): LongInt;
const
  kErrors: array[0..22] of record
    Name: RawByteString;
    Error: LongInt;
  end = (
    (Name: 'NO_CIPHER_MATCH'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    (Name: 'NO_SHARED_CIPHER'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    (Name: 'TLSV1_ALERT_INSUFFICIENT_SECURITY'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    (Name: 'TLSV1_ALERT_PROTOCOL_VERSION'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    (Name: 'UNSUPPORTED_PROTOCOL'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    { an answer to our first message can only mean that }
    (Name: 'HANDSHAKE_FAILURE_ON_CLIENT_HELLO'; Error: ERR_SSL_VERSION_OR_CIPHER_MISMATCH),
    (Name: 'SSLV3_ALERT_BAD_CERTIFICATE'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'SSLV3_ALERT_UNSUPPORTED_CERTIFICATE'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'SSLV3_ALERT_CERTIFICATE_REVOKED'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'SSLV3_ALERT_CERTIFICATE_EXPIRED'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'SSLV3_ALERT_CERTIFICATE_UNKNOWN'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'TLSV1_ALERT_ACCESS_DENIED'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'TLSV1_ALERT_CERTIFICATE_REQUIRED'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'TLSV1_ALERT_UNKNOWN_CA'; Error: ERR_BAD_SSL_CLIENT_AUTH_CERT),
    (Name: 'SSLV3_ALERT_DECOMPRESSION_FAILURE'; Error: ERR_SSL_DECOMPRESSION_FAILURE_ALERT),
    (Name: 'SSLV3_ALERT_BAD_RECORD_MAC'; Error: ERR_SSL_BAD_RECORD_MAC_ALERT),
    (Name: 'TLSV1_ALERT_DECRYPT_ERROR'; Error: ERR_SSL_DECRYPT_ERROR_ALERT),
    (Name: 'TLSV1_UNRECOGNIZED_NAME'; Error: ERR_SSL_UNRECOGNIZED_NAME_ALERT),
    (Name: 'SERVER_CERT_CHANGED'; Error: ERR_SSL_SERVER_CERT_CHANGED),
    (Name: 'WRONG_VERSION_ON_EARLY_DATA'; Error: ERR_WRONG_VERSION_ON_EARLY_DATA),
    (Name: 'TLS13_DOWNGRADE'; Error: ERR_TLS13_DOWNGRADE_DETECTED),
    (Name: 'ECH_REJECTED'; Error: ERR_ECH_NOT_NEGOTIATED),
    (Name: 'KEY_USAGE_BIT_INCORRECT'; Error: ERR_SSL_KEY_USAGE_INCOMPATIBLE));
var I: LongInt;
begin
  for I := 0 to High(kErrors) do
    if kErrors[I].Name = Name then Exit(kErrors[I].Error);
  Result := ERR_SSL_PROTOCOL_ERROR;
end;

function TSSLClientSocket.SSLError: LongInt;
begin
  if FCertError <> OK then Result := FCertError else Result := MapOpenSSLError(FSSL.Error);
end;

{ gives the transport what is encrypted, as much as it takes }
function TSSLClientSocket.Flush: LongInt;
var N: SizeInt;
begin
  repeat
    if FOut = '' then
    begin
      if not FSSL.HasOutput then Exit(OK);
      FOut := FSSL.TakeOutput;
    end;
    N := FTransport.Write(PAnsiChar(FOut), Length(FOut));
    if N < 0 then Exit(N);
    System.Delete(FOut, 1, N);
  until False;
end;

{ gets something from the transport, and decrypts it }
function TSSLClientSocket.Fill: LongInt;
var
  Buffer: array[0..kReadSize - 1] of Byte;
  N: SizeInt;
begin
  N := FTransport.Read(@Buffer, SizeOf(Buffer));
  if N < 0 then Exit(N);
  if N = 0 then Exit(ERR_CONNECTION_CLOSED);
  FSSL.Receive(@Buffer, N);
  Result := OK;
end;

function TSSLClientSocket.Connect: LongInt;
begin
  Result := FTransport.Connect;
  if Result <> OK then Exit;
  if not FStarted then
  begin
    FStarted := True;
    FSSL.Connect;
  end;
  repeat
    { also when it has failed: the other side shall know why }
    Result := Flush;
    if FSSL.Status = ssl_failed then Exit(SSLError);
    if Result <> OK then Exit;
    if FSSL.Status = ssl_open then Exit(OK);
    if FSSL.Status = ssl_closed then Exit(ERR_CONNECTION_CLOSED);
    Result := Fill;
    if Result <> OK then Exit;
  until False;
end;

function TSSLClientSocket.Read(P: Pointer; Len: SizeInt): SizeInt;
var Error: LongInt;
begin
  repeat
    Result := FSSL.Read(P, Len);
    if Result > 0 then Exit;
    if FSSL.Status = ssl_failed then
    begin
      Flush;
      Exit(SSLError);
    end;
    { said goodbye properly }
    if FSSL.Status = ssl_closed then Exit(0);
    { answers to messages in between, such as new keys }
    Flush;
    Error := Fill;
    { Many servers just close it without a word. HTTP knows itself how long an answer
      is, so nobody can cut one off by that and not be noticed. }
    if Error = ERR_CONNECTION_CLOSED then Exit(0);
  until Error <> OK;
  Result := Error;
end;

function TSSLClientSocket.Write(P: Pointer; Len: SizeInt): SizeInt;
begin
  if not FSSL.CanWrite then
    if FSSL.Status = ssl_failed then Exit(SSLError) else Exit(ERR_CONNECTION_CLOSED);
  { as long as the last piece is on its way, no other is encrypted: so the caller still
    can stop }
  Result := Flush;
  if Result <> OK then Exit;
  if Len > kReadSize then Len := kReadSize;
  FSSL.Write(P, Len);
  Result := Flush;
  if (Result = OK) or (Result = ERR_IO_PENDING) then Result := Len;
end;

procedure TSSLClientSocket.Disconnect;
begin
  if FSSL.Status = ssl_open then
  begin
    FSSL.Shutdown;
    Flush;
  end;
  FTransport.Disconnect;
end;

function TSSLClientSocket.IsConnectedAndIdle: Boolean;
var Error: LongInt;
begin
  if FSSL.Status <> ssl_open then Exit(False);
  { What has come may be for TLS alone, such as a ticket for the next time. }
  repeat
    if FTransport.IsConnectedAndIdle then Break;
    Error := Fill;
    if Error <> OK then Exit(Error = ERR_IO_PENDING);
  until FSSL.Pending > 0;
  Result := (FSSL.Status = ssl_open) and (FSSL.Pending = 0);
end;

procedure TSSLClientSocket.AddPoll(var List: TPollList);
begin
  FTransport.AddPoll(List);
end;

function TSSLClientSocket.HasBuffered: Boolean;
begin
  Result := FSSL.Pending > 0;
end;

function TSSLClientSocket.PeerAddress: TIPAddress;
begin
  Result := FTransport.PeerAddress;
end;

end.
