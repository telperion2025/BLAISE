{ net.http_network_session - sends questions over HTTP and gets the answers, and shares
  the connections among them.
  Ported from net/http/http_network_session.cc, http_network_transaction.cc,
  http_stream_factory.cc, net/socket/client_socket_pool.cc,
  transport_client_socket_pool.cc, transport_connect_job.cc, ssl_connect_job.cc,
  net/http/http_proxy_connect_job.cc and net/spdy/spdy_session_pool.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  A connection takes a while to make: the name must be looked up, then a packet goes to
  and fro once for TCP and once or twice for TLS. So those that have done their work are
  kept for the next question to the same host. With HTTP/1.1 each question needs one for
  itself, up to six for a host; with HTTP/2 all of them share one.

  What is different here:
  - One thread, and nobody is called back. The owner calls Poll, which waits until
    something can go on and moves everything as far as it goes, and then asks his
    transactions again: those that are not ready say ERR_IO_PENDING.
  - A transaction only sends what it is told to, and does not follow redirects, keep
    cookies or ask for passwords: that is for those above.
  - No QUIC, and no connections made before anybody has asked. }
unit net.http_network_session;

{$mode delphi}{$H+}

interface

uses
  url.gurl, net.ip_address, net.stream_socket, net.host_resolver, net.trust_store_chrome, net.proxy_config,
  net.http_util, net.http_response_headers, net.http_stream, net.spdy_session, boringssl.ssl;

type
  TConnectState = (csProxyHost, csTransport, csTunnel, csSSL, csDone);

  { goes through a list of addresses until one answers }
  TTransportAttempt = record
    Addresses: TIPAddressList;
    Next: LongInt;
    Socket: TTCPClientSocket;
    Error: LongInt;
    function Step(Port: Word): LongInt;
  end;

  { makes one connection: finds the host, connects, tells a proxy where to go, and does
    the handshake of TLS }
  TConnectJob = class
  private
    FKey: RawByteString;
    FHost: RawByteString;
    FPort: Word;
    FSecure: Boolean;
    FProxy: TProxyServer;
    FAlpn: TByteStringArray;
    FState: TConnectState;
    FAttempts: array[0..1] of TTransportAttempt;
    FFallbackAt, FTimeout: Int64;
    FSocket: TStreamSocket;
    FSSL: TSSLClientSocket;
  public
    destructor Destroy; override;
    procedure AddPoll(var List: TPollList);
    { when Step must be called even if nothing comes }
    function Deadline: Int64;
    { gives the connection away }
    function TakeSocket: TStreamSocket;
  end;

  THttpNetworkSession = class;

  { One question and its answer. Start until it is no longer ERR_IO_PENDING; then
    Response is there, and Read gives the content. }
  THttpNetworkTransaction = class
  private
    FSession: THttpNetworkSession;
    FRequest: THttpRequestInfo;
    FPriority: TRequestPriority;
    FKey: RawByteString;
    FProxy: TProxyServer;
    FStream: THttpStream;
    { the connection, if it is ours alone }
    FSocket: TStreamSocket;
    FSent, FWaits: Boolean;
    { why no connection could be made }
    FConnectError: LongInt;
    FRetries: LongInt;
    FAddress: TIPAddress;
    FProtocol: RawByteString;
    function HandleIOError(Error: LongInt): LongInt;
    procedure ReleaseStream;
  public
    Response: THttpResponseHeaders;
    constructor Create(Session: THttpNetworkSession; const Request: THttpRequestInfo;
      Priority: TRequestPriority = LOWEST);
    { also in the middle of it: then the connection is of no use any more }
    destructor Destroy; override;
    function Start: LongInt;
    function Read(P: Pointer; Len: SizeInt): SizeInt;
    { After an answer 101: the connection, now for another protocol, and what has come
      of it already. The caller has to free it. }
    function TakeConnection(out Buffered: RawByteString): TStreamSocket;
    { which computer has answered; not known behind a proxy }
    property RemoteAddress: TIPAddress read FAddress;
    { 'h2' or 'http/1.1' }
    property Protocol: RawByteString read FProtocol;
  end;

  THttpNetworkSession = class
  private
    FResolver: THostResolver;
    FStore: TTrustStoreChrome;
    FProxies: TProxyConfig;
    FJobs: array of TConnectJob;
    FIdle: array of record
      Key: RawByteString;
      Socket: TStreamSocket;
      Since: Int64;
      { a question has gone over it already }
      IsUsed: Boolean;
    end;
    FSpdy: array of record
      Key: RawByteString;
      Session: TSpdySession;
    end;
    { all that have not ended, in the order in which they came }
    FTransactions: array of THttpNetworkTransaction;
    { Hosts of which we know that they speak HTTP/2, and those that want HTTP/1.1 all
      the same. }
    FKnownH2, FOnlyHttp11: TStringArray;
    { connections that somebody else reads from }
    FWatched: array of TStreamSocket;
    { there are jobs that have not begun yet, and so wait for nothing }
    FNewJobs: Boolean;
    procedure CleanupIdleSockets(Force: Boolean);
    procedure AddIdle(const Key: RawByteString; Socket: TStreamSocket; IsUsed: Boolean);
    function StepJob(Job: TConnectJob): LongInt;
    procedure FinishJob(Index, Error: LongInt);
    procedure StartJob(Transaction: THttpNetworkTransaction);
    function FindSpdy(const Key: RawByteString): TSpdySession;
    function GiveStream(Transaction: THttpNetworkTransaction): Boolean;
    function CountActive(const Key: RawByteString): LongInt;
    procedure Assign;
  public
    { how we call ourselves, to proxies too }
    UserAgent: RawByteString;
    { what Poll waits for besides, such as the window of the program. Whoever put it here looks at it afterwards }
    Others: TPollList;
    constructor Create;
    destructor Destroy; override;
    { moves everything as far as it goes without waiting }
    procedure Step;
    { waits until something can go on, but no longer than Micros, or for ever if that is
      negative; and then does Step }
    procedure Poll(Micros: Int64);
    { closes what nobody uses }
    procedure CloseIdleConnections;
    { From now on Poll also waits for this connection, which TakeConnection has given away. The caller reads from it }
    procedure Watch(Socket: TStreamSocket);
    procedure Unwatch(Socket: TStreamSocket);
    property Resolver: THostResolver read FResolver;
    { whom we trust: Chrome's roots, to which others can be added }
    property TrustStore: TTrustStoreChrome read FStore;
    property Proxies: TProxyConfig read FProxies write FProxies;
  end;

implementation

uses blaise.platform, base.strings.string_number_conversions, net.net_errors;

const
  { ---- times, in microseconds ---- }
  { how long IPv6 is given before IPv4 is tried as well }
  kIPv6FallbackTime = 250 * 1000;
  kTransportConnectJobTimeout = 4 * 60 * 1000000;
  kSSLHandshakeTimeout = 30 * 1000000;
  kHttpProxyConnectJobTunnelTimeout = 30 * 1000000;
  { how long a connection is kept that has never been used, and one that has }
  kUnusedIdleSocketTimeout = 60 * 1000000;
  kUsedIdleSocketTimeout = 300 * 1000000;
  { one that has waited for less than this has just been made for the question }
  kFreshConnection = 100000;

  { ---- how many ---- }
  kMaxSocketsPerGroup = 6;
  kMaxSockets = 256;
  { a question that the server has not even looked at is asked again this often }
  kMaxRetryAttempts = 2;

procedure AddName(var List: TStringArray; const Name: RawByteString);
var I: SizeInt;
begin
  for I := 0 to High(List) do
    if List[I] = Name then Exit;
  System.Insert(Name, List, MaxInt);
end;

function HasName(const List: TStringArray; const Name: RawByteString): Boolean;
var I: SizeInt;
begin
  for I := 0 to High(List) do
    if List[I] = Name then Exit(True);
  Result := False;
end;

{ ---- TTransportAttempt ---- }

function TTransportAttempt.Step(Port: Word): LongInt;
begin
  repeat
    if Socket = nil then
    begin
      if Next >= Length(Addresses) then
      begin
        if Error = OK then Error := ERR_ADDRESS_UNREACHABLE;
        Exit(Error);
      end;
      Socket := TTCPClientSocket.Create(Addresses[Next], Port);
      Inc(Next);
    end;
    Result := Socket.Connect;
    if (Result = OK) or (Result = ERR_IO_PENDING) then Exit;
    Error := Result;
    Socket.Free;
    Socket := nil;
  until False;
end;

{ ---- TConnectJob ---- }

destructor TConnectJob.Destroy;
begin
  FAttempts[0].Socket.Free;
  FAttempts[1].Socket.Free;
  FSocket.Free;
  inherited;
end;

procedure TConnectJob.AddPoll(var List: TPollList);
begin
  { for the name, the resolver does it }
  if FAttempts[0].Socket <> nil then FAttempts[0].Socket.AddPoll(List);
  if FAttempts[1].Socket <> nil then FAttempts[1].Socket.AddPoll(List);
  if FSocket <> nil then FSocket.AddPoll(List);
end;

function TConnectJob.Deadline: Int64;
begin
  Result := FTimeout;
  if FFallbackAt < Result then Result := FFallbackAt;
end;

function TConnectJob.TakeSocket: TStreamSocket;
begin
  Result := FSocket;
  FSocket := nil;
end;

{ ---- THttpNetworkTransaction ---- }

constructor THttpNetworkTransaction.Create(Session: THttpNetworkSession; const Request: THttpRequestInfo;
  Priority: TRequestPriority);
begin
  inherited Create;
  FSession := Session;
  FRequest := Request;
  FPriority := Priority;
  FProxy := Session.FProxies.Resolve(Request.Url);
  FKey := Request.Url.Scheme + '://' + Request.Url.Host + ':' + NumberToString(Request.Url.EffectiveIntPort);
  if not FProxy.IsDirect then FKey := FKey + ' ' + FProxy.Host + ':' + NumberToString(FProxy.Port);
  System.Insert(Self, Session.FTransactions, MaxInt);
end;

destructor THttpNetworkTransaction.Destroy;
var I: SizeInt;
begin
  ReleaseStream;
  if FSession <> nil then
    for I := 0 to High(FSession.FTransactions) do
      if FSession.FTransactions[I] = Self then
      begin
        System.Delete(FSession.FTransactions, I, 1);
        Break;
      end;
  inherited;
end;

{ The connection goes back to the others if it can be used once more. }
procedure THttpNetworkTransaction.ReleaseStream;
begin
  if (FStream is THttpBasicStream) and (FSocket <> nil) then
  begin
    if THttpBasicStream(FStream).CanReuseConnection and FSocket.IsConnectedAndIdle then
      FSession.AddIdle(FKey, FSocket, True)
    else FSocket.Free;
    FSocket := nil;
  end;
  FStream.Free;
  FStream := nil;
  FSent := False;
end;

{ What to do about an error: OK if the question can be asked again, and otherwise the
  error. }
function THttpNetworkTransaction.HandleIOError(Error: LongInt): LongInt;
var Again: Boolean;
begin
  Again := False;
  case Error of
    { A connection that has been used before may have been closed by the server just as
      the question was on its way. Then it is nobody's fault. }
    ERR_CONNECTION_RESET, ERR_CONNECTION_CLOSED, ERR_CONNECTION_ABORTED, ERR_SOCKET_NOT_CONNECTED,
    ERR_EMPTY_RESPONSE: Again := FStream.IsConnectionReused;
    { the server says that it has not looked at it }
    ERR_HTTP2_SERVER_REFUSED_STREAM, ERR_HTTP2_PING_FAILED:
    begin
      Again := FRetries < kMaxRetryAttempts;
      Inc(FRetries);
    end;
    ERR_HTTP_1_1_REQUIRED:
      if not HasName(FSession.FOnlyHttp11, FKey) then
      begin
        AddName(FSession.FOnlyHttp11, FKey);
        Again := True;
      end;
  end;
  if not Again then Exit(Error);
  ReleaseStream;
  Result := OK;
end;

function THttpNetworkTransaction.Start: LongInt;
begin
  FWaits := False;
  repeat
    if FStream = nil then
    begin
      if FConnectError <> OK then Exit(FConnectError);
      if FProxy.Unsupported then Exit(ERR_NO_SUPPORTED_PROXIES);
      FWaits := True;
      FSession.Assign;
      if FConnectError <> OK then Exit(FConnectError);
      if FStream = nil then Exit(ERR_IO_PENDING);
      FWaits := False;
    end;
    Result := OK;
    if not FSent then
    begin
      Result := FStream.SendRequest;
      { An answer may come before all is sent, and then the rest is not needed. }
      if Result = OK then FSent := True;
    end;
    if Result = OK then Result := FStream.ReadResponseHeaders(Response);
    if (Result = OK) or (Result = ERR_IO_PENDING) then Exit;
    Result := HandleIOError(Result);
  until Result <> OK;
end;

function THttpNetworkTransaction.Read(P: Pointer; Len: SizeInt): SizeInt;
begin
  { after the end }
  if FStream = nil then Exit(0);
  Result := FStream.ReadResponseBody(P, Len);
  { others may be waiting for the connection }
  if Result = 0 then ReleaseStream;
end;

function THttpNetworkTransaction.TakeConnection(out Buffered: RawByteString): TStreamSocket;
begin
  Buffered := '';
  if not (FStream is THttpBasicStream) then Exit(nil);
  Buffered := THttpBasicStream(FStream).TakeBuffered;
  Result := FSocket;
  FSocket := nil;
  ReleaseStream;
end;

{ ---- THttpNetworkSession ---- }

constructor THttpNetworkSession.Create;
begin
  inherited;
  FResolver := THostResolver.Create;
  FStore := TTrustStoreChrome.Create;
  FProxies := ProxyConfigFromEnvironment;
end;

destructor THttpNetworkSession.Destroy;
var I: SizeInt;
begin
  { those that are still there belong to others, but have nothing to go on with }
  while FTransactions <> nil do
  begin
    FTransactions[High(FTransactions)].FConnectError := ERR_ABORTED;
    FTransactions[High(FTransactions)].ReleaseStream;
    FTransactions[High(FTransactions)].FSession := nil;
    SetLength(FTransactions, High(FTransactions));
  end;
  for I := 0 to High(FJobs) do FJobs[I].Free;
  for I := 0 to High(FSpdy) do FSpdy[I].Session.Free;
  CleanupIdleSockets(True);
  FResolver.Free;
  FStore.Free;
  inherited;
end;

procedure THttpNetworkSession.AddIdle(const Key: RawByteString; Socket: TStreamSocket; IsUsed: Boolean);
var N: SizeInt;
begin
  N := Length(FIdle);
  SetLength(FIdle, N + 1);
  FIdle[N].Key := Key;
  FIdle[N].Socket := Socket;
  FIdle[N].Since := PlatformMicros;
  FIdle[N].IsUsed := IsUsed;
end;

{ closes those that have been kept too long, or that the server has closed }
procedure THttpNetworkSession.CleanupIdleSockets(Force: Boolean);
var
  I: SizeInt;
  Now, Timeout: Int64;
begin
  Now := PlatformMicros;
  for I := High(FIdle) downto 0 do
  begin
    if FIdle[I].IsUsed then Timeout := kUsedIdleSocketTimeout else Timeout := kUnusedIdleSocketTimeout;
    if Force or (Now - FIdle[I].Since > Timeout) or not FIdle[I].Socket.IsConnectedAndIdle then
    begin
      FIdle[I].Socket.Free;
      System.Delete(FIdle, I, 1);
    end;
  end;
end;

procedure THttpNetworkSession.CloseIdleConnections;
var I: SizeInt;
begin
  CleanupIdleSockets(True);
  for I := High(FSpdy) downto 0 do
    if FSpdy[I].Session.IsIdle then
    begin
      FSpdy[I].Session.Free;
      System.Delete(FSpdy, I, 1);
    end;
end;

function THttpNetworkSession.FindSpdy(const Key: RawByteString): TSpdySession;
var I: SizeInt;
begin
  for I := 0 to High(FSpdy) do
    if (FSpdy[I].Key = Key) and FSpdy[I].Session.IsAvailable then Exit(FSpdy[I].Session);
  Result := nil;
end;

{ connections to a host that are in use }
function THttpNetworkSession.CountActive(const Key: RawByteString): LongInt;
var I: SizeInt;
begin
  Result := 0;
  for I := 0 to High(FTransactions) do
    if (FTransactions[I].FSocket <> nil) and ((Key = '') or (FTransactions[I].FKey = Key)) then Inc(Result);
end;

{ gives it a way to its host if there is one ready }
function THttpNetworkSession.GiveStream(Transaction: THttpNetworkTransaction): Boolean;
var
  I: SizeInt;
  Session: TSpdySession;
  Socket: TStreamSocket;
  ToProxy, IsReused: Boolean;
begin
  Result := False;
  if not HasName(FOnlyHttp11, Transaction.FKey) then
  begin
    Session := FindSpdy(Transaction.FKey);
    if Session <> nil then
    begin
      if not Session.CanCreateStream then Exit;
      Transaction.FStream := Session.CreateStream(Transaction.FRequest, Transaction.FPriority);
      Transaction.FProtocol := 'h2';
      if Transaction.FProxy.IsDirect then Transaction.FAddress := Session.Socket.PeerAddress;
      Exit(True);
    end;
  end;
  { the one that was used last: the server has closed the others sooner }
  for I := High(FIdle) downto 0 do
    if FIdle[I].Key = Transaction.FKey then
    begin
      Socket := FIdle[I].Socket;
      { If the server closes a new connection without a word, that is its answer. If it
        closes one that has been lying about, it was only tired of waiting, and the
        question is asked again over another. }
      IsReused := FIdle[I].IsUsed or (PlatformMicros - FIdle[I].Since > kFreshConnection);
      System.Delete(FIdle, I, 1);
      if not Socket.IsConnectedAndIdle then
      begin
        Socket.Free;
        Continue;
      end;
      ToProxy := not Transaction.FProxy.IsDirect and (Transaction.FRequest.Url.Scheme = 'http');
      Transaction.FSocket := Socket;
      Transaction.FStream := THttpBasicStream.Create(Socket, IsReused, Transaction.FRequest, ToProxy,
        Transaction.FProxy.Authorization);
      Transaction.FProtocol := 'http/1.1';
      if Transaction.FProxy.IsDirect then Transaction.FAddress := Socket.PeerAddress;
      Exit(True);
    end;
end;

procedure THttpNetworkSession.StartJob(Transaction: THttpNetworkTransaction);
var Job: TConnectJob;
begin
  Job := TConnectJob.Create;
  Job.FKey := Transaction.FKey;
  Job.FHost := Transaction.FRequest.Url.HostNoBrackets;
  Job.FPort := Transaction.FRequest.Url.EffectiveIntPort;
  Job.FSecure := (Transaction.FRequest.Url.Scheme = 'https') or (Transaction.FRequest.Url.Scheme = 'wss');
  Job.FProxy := Transaction.FProxy;
  Job.FTimeout := PlatformMicros + kTransportConnectJobTimeout;
  Job.FFallbackAt := High(Int64);
  { a WebSocket begins with HTTP/1.1 }
  if HasName(FOnlyHttp11, Job.FKey) or (Transaction.FRequest.Url.Scheme = 'wss') then
    Job.FAlpn := TByteStringArray.Create('http/1.1')
  else Job.FAlpn := TByteStringArray.Create('h2', 'http/1.1');
  System.Insert(Job, FJobs, MaxInt);
  FNewJobs := True;
end;

function THttpNetworkSession.StepJob(Job: TConnectJob): LongInt;
var
  Host: RawByteString;
  Port: Word;
  Addresses: TIPAddressList;
  I: LongInt;
  Now: Int64;
begin
  Now := PlatformMicros;
  if Now >= Job.FTimeout then
    if Job.FState = csSSL then Exit(ERR_SSL_PROTOCOL_ERROR)
    else Exit(ERR_CONNECTION_TIMED_OUT);
  if Job.FProxy.IsDirect then
  begin
    Host := Job.FHost;
    Port := Job.FPort;
  end
  else
  begin
    Host := Job.FProxy.Host;
    Port := Job.FProxy.Port;
  end;
  if Job.FState = csProxyHost then
  begin
    Result := FResolver.Resolve(Host, Addresses);
    if Result = ERR_IO_PENDING then Exit;
    if Result <> OK then
    begin
      if not Job.FProxy.IsDirect then Result := ERR_PROXY_CONNECTION_FAILED;
      Exit;
    end;
    Job.FAttempts[0].Addresses := Addresses;
    if (Addresses <> nil) and (Length(Addresses[0]) = 16) then
      { those of IPv4 wait in reserve }
      for I := 0 to High(Addresses) do
        if Length(Addresses[I]) = 4 then
        begin
          System.Insert(Addresses[I], Job.FAttempts[1].Addresses, MaxInt);
          Job.FFallbackAt := Now + kIPv6FallbackTime;
        end;
    Job.FState := csTransport;
  end;
  if Job.FState = csTransport then
  begin
    I := 0;
    Result := Job.FAttempts[0].Step(Port);
    if (Job.FAttempts[1].Addresses <> nil) and (Result <> OK) then
    begin
      if (Result <> ERR_IO_PENDING) or (Now >= Job.FFallbackAt) then
      begin
        Job.FFallbackAt := High(Int64);
        I := 1;
        Result := Job.FAttempts[1].Step(Port);
        { the first may still get there }
        if (Result <> OK) and (Job.FAttempts[0].Socket <> nil) then Exit(ERR_IO_PENDING);
      end
      else if Job.FAttempts[1].Socket <> nil then
      begin
        I := 1;
        Result := Job.FAttempts[1].Step(Port);
        if (Result <> OK) and (Job.FAttempts[0].Socket <> nil) then Exit(ERR_IO_PENDING);
      end;
    end;
    if Result = ERR_IO_PENDING then Exit;
    if Result <> OK then
    begin
      if not Job.FProxy.IsDirect then Result := ERR_PROXY_CONNECTION_FAILED;
      Exit;
    end;
    Job.FSocket := Job.FAttempts[I].Socket;
    Job.FAttempts[I].Socket := nil;
    Job.FAttempts[1 - I].Socket.Free;
    Job.FAttempts[1 - I].Socket := nil;
    Job.FFallbackAt := High(Int64);
    if not Job.FProxy.IsDirect and (Job.FSecure or (Copy(Job.FKey, 1, 3) = 'ws:')) then
    begin
      Job.FSocket := THttpProxyClientSocket.Create(Job.FSocket, Job.FHost, Job.FPort, UserAgent,
        Job.FProxy.Authorization);
      Job.FState := csTunnel;
      Job.FTimeout := Now + kHttpProxyConnectJobTunnelTimeout;
    end
    else if Job.FSecure then Job.FState := csSSL
    else Job.FState := csDone;
  end;
  if Job.FState = csTunnel then
  begin
    Result := Job.FSocket.Connect;
    if Result <> OK then Exit;
    if Job.FSecure then Job.FState := csSSL else Job.FState := csDone;
  end;
  if Job.FState = csSSL then
  begin
    if Job.FSSL = nil then
    begin
      Job.FSSL := TSSLClientSocket.Create(Job.FSocket, Job.FHost, Job.FAlpn, FStore);
      Job.FSocket := Job.FSSL;
      Job.FTimeout := PlatformMicros + kSSLHandshakeTimeout;
    end;
    Result := Job.FSSL.Connect;
    if Result <> OK then Exit;
    Job.FState := csDone;
  end;
  Result := OK;
end;

{ A job has ended, well or not. }
procedure THttpNetworkSession.FinishJob(Index, Error: LongInt);
var
  Job: TConnectJob;
  Socket: TStreamSocket;
  I: SizeInt;
begin
  Job := FJobs[Index];
  System.Delete(FJobs, Index, 1);
  if Error <> OK then
  begin
    { the one that has waited longest hears of it; the others have jobs of their own }
    for I := 0 to High(FTransactions) do
      if FTransactions[I].FWaits and (FTransactions[I].FStream = nil) and (FTransactions[I].FKey = Job.FKey) and
        (FTransactions[I].FConnectError = OK) then
      begin
        FTransactions[I].FConnectError := Error;
        Break;
      end;
    Job.Free;
    Exit;
  end;
  Socket := Job.TakeSocket;
  if (Job.FSSL <> nil) and (Job.FSSL.SSL.AlpnSelected = 'h2') then
  begin
    AddName(FKnownH2, Job.FKey);
    { a second one is not needed }
    if FindSpdy(Job.FKey) <> nil then Socket.Free
    else
    begin
      I := Length(FSpdy);
      SetLength(FSpdy, I + 1);
      FSpdy[I].Key := Job.FKey;
      FSpdy[I].Session := TSpdySession.Create(Socket);
    end;
  end
  else AddIdle(Job.FKey, Socket, False);
  Job.Free;
end;

{ Those that wait get what there is, the most urgent first, and jobs are started for the
  others. }
procedure THttpNetworkSession.Assign;
var
  I, J: SizeInt;
  Priority: TRequestPriority;
  Transaction: THttpNetworkTransaction;
  Waiting, Jobs, Limit: LongInt;
begin
  for Priority := HIGHEST downto THROTTLED do
    for I := 0 to High(FTransactions) do
    begin
      Transaction := FTransactions[I];
      if (Transaction.FPriority <> Priority) or not Transaction.FWaits or (Transaction.FStream <> nil) or
        (Transaction.FConnectError <> OK) then Continue;
      if GiveStream(Transaction) then Continue;
      { all streams of a session are in use }
      if not HasName(FOnlyHttp11, Transaction.FKey) and (FindSpdy(Transaction.FKey) <> nil) then Continue;
      Waiting := 0;
      Jobs := 0;
      for J := 0 to High(FTransactions) do
        if FTransactions[J].FWaits and (FTransactions[J].FStream = nil) and (FTransactions[J].FConnectError = OK) and
          (FTransactions[J].FKey = Transaction.FKey) then Inc(Waiting);
      for J := 0 to High(FJobs) do
        if FJobs[J].FKey = Transaction.FKey then Inc(Jobs);
      Limit := kMaxSocketsPerGroup - CountActive(Transaction.FKey);
      { all will share one }
      if HasName(FKnownH2, Transaction.FKey) and not HasName(FOnlyHttp11, Transaction.FKey) then Limit := 1;
      { of WebSockets only one at a time may be on its way to a host }
      if Copy(Transaction.FKey, 1, 2) = 'ws' then Limit := 1 - CountActive(Transaction.FKey);
      if Limit > Waiting then Limit := Waiting;
      if Jobs >= Limit then Continue;
      if CountActive('') + Length(FJobs) + Length(FIdle) + Length(FSpdy) >= kMaxSockets then
      begin
        { room is made by closing the one that nobody has used for longest }
        if FIdle = nil then Exit;
        FIdle[0].Socket.Free;
        System.Delete(FIdle, 0, 1);
      end;
      StartJob(Transaction);
    end;
end;

procedure THttpNetworkSession.Step;
var
  I: SizeInt;
  Error: LongInt;
begin
  FResolver.Step;
  for I := High(FSpdy) downto 0 do
  begin
    FSpdy[I].Session.Step;
    if FSpdy[I].Session.IsIdle and not FSpdy[I].Session.IsAvailable then
    begin
      FSpdy[I].Session.Free;
      System.Delete(FSpdy, I, 1);
    end;
  end;
  CleanupIdleSockets(False);
  Assign;
  FNewJobs := False;
  for I := High(FJobs) downto 0 do
  begin
    Error := StepJob(FJobs[I]);
    if Error <> ERR_IO_PENDING then FinishJob(I, Error);
  end;
  Assign;
end;

procedure THttpNetworkSession.Watch(Socket: TStreamSocket);
begin
  SetLength(FWatched, Length(FWatched) + 1);
  FWatched[High(FWatched)] := Socket;
end;

procedure THttpNetworkSession.Unwatch(Socket: TStreamSocket);
var I: SizeInt;
begin
  for I := High(FWatched) downto 0 do
    if FWatched[I] = Socket then System.Delete(FWatched, I, 1);
end;

procedure THttpNetworkSession.Poll(Micros: Int64);
var
  List: TPollList;
  I: SizeInt;
  Until_: Int64;

  procedure NotAfter(Time: Int64);
  begin
    if Time < Until_ then Until_ := Time;
  end;

begin
  List := Copy(Others);
  Until_ := High(Int64);
  if Micros >= 0 then Until_ := PlatformMicros + Micros;
  if FNewJobs then Until_ := 0;
  FResolver.AddPoll(List);
  NotAfter(FResolver.Deadline);
  for I := 0 to High(FJobs) do
  begin
    FJobs[I].AddPoll(List);
    NotAfter(FJobs[I].Deadline);
  end;
  for I := 0 to High(FSpdy) do
  begin
    FSpdy[I].Session.AddPoll(List);
    if FSpdy[I].Session.HasUnread or FSpdy[I].Session.Socket.HasBuffered then Until_ := 0;
  end;
  for I := 0 to High(FTransactions) do
    if FTransactions[I].FStream <> nil then
    begin
      FTransactions[I].FStream.AddPoll(List);
      if FTransactions[I].FStream.HasBuffered then Until_ := 0;
    end;
  for I := 0 to High(FWatched) do
  begin
    FWatched[I].AddPoll(List);
    if FWatched[I].HasBuffered then Until_ := 0;
  end;
  if Until_ = High(Int64) then Micros := -1
  else
  begin
    Micros := Until_ - PlatformMicros;
    if Micros < 0 then Micros := 0;
  end;
  { nothing to wait for }
  if (List <> nil) or (Micros > 0) then PlatformPoll(List, Micros);
  Step;
end;

end.
