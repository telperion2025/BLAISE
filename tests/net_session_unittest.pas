{ net_session_unittest - questions over real connections to a small server that is a part
  of this program, and which proxy is asked. Copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. The cases of ProxyConfig follow BasicEnvTest in
  net/proxy_resolution/proxy_config_service_linux_unittest.cc and
  proxy_host_matching_rules_unittest.cc, Chromium 150.0.7871.323.

  Server and browser take turns in one thread: PumpServer does what the server can do at
  the moment, and Poll what the browser can. }
unit net_session_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, url.gurl, blaise.platform, base.strings.string_view, net.net_errors, net.ip_address, net.http_util,
  net.http_response_headers, net.http_stream, net.proxy_config, net.spdy_session, net.http_network_session,
  net.http_cache, net.url_request_http_job, blaise.testing;

type
  { what the server has with one browser }
  TConnection = record
    Socket: TPlatformSocket;
    Came, ToSend: RawByteString;
    { after what is to be sent is gone }
    Hangup: Boolean;
  end;

  { It answers by the path:
      /hello       a short text and the number of the connection
      /echo        what was sent to it
      /pieces      in chunks
      /until-close without a length
      /close       closes the connection right after an answer that promised to keep it
      /never       nothing at all
      /nothing     closes without an answer
      /short       fewer bytes than it says
      /fresh       may be kept for a while; each answer has another number
      /asks        may be kept, but has to be asked for each time: 304 if it is the same
      /vary        depends on the language
      /no-store    may not be kept
      /packed      with gzip
    and anything else with the first line of the question. }
  TServer = class
    Port: Word;
    Listener: TPlatformSocket;
    Connections: array of TConnection;
    { all questions, as they came }
    Questions: array of RawByteString;
    constructor Create;
    destructor Destroy; override;
    procedure Pump;
    function Url(const Path: RawByteString): TGURL;
  private
    procedure Answer(var C: TConnection; Number: LongInt; const Head, Body: RawByteString);
  end;

constructor TServer.Create;
begin
  Port := 0;
  if not PlatformListen(Port, Listener) then
    raise Exception.Create('no port to listen on');
end;

destructor TServer.Destroy;
var
  I: LongInt;
begin
  for I := 0 to High(Connections) do
    if Connections[I].Socket <> NoSocket then
      PlatformCloseSocket(Connections[I].Socket);
  PlatformCloseSocket(Listener);
  inherited;
end;

function TServer.Url(const Path: RawByteString): TGURL;
begin
  Result := TGURL.Create(SV('http://127.0.0.1:' + IntToStr(Port) + Path));
end;

procedure TServer.Answer(var C: TConnection; Number: LongInt; const Head, Body: RawByteString);

  procedure Say(const Text: RawByteString; const More: RawByteString = '');
  begin
    C.ToSend := C.ToSend + 'HTTP/1.1 200 OK'#13#10 + More + 'Content-Length: ' + IntToStr(Length(Text)) + #13#10#13#10 +
      Text;
  end;

var
  Line, Path: RawByteString;
begin
  Line := Copy(Head, 1, Pos(#13#10, Head) - 1);
  Path := Copy(Line, Pos(' ', Line) + 1, MaxInt);
  Path := Copy(Path, 1, Pos(' ', Path) - 1);
  if Path = '/hello' then
    Say('hello ' + IntToStr(Number))
  else if Path = '/echo' then
    Say(Body)
  else if Path = '/pieces' then
    C.ToSend := C.ToSend + 'HTTP/1.1 200 OK'#13#10'Transfer-Encoding: chunked'#13#10#13#10 +
      '4'#13#10'in p'#13#10'5'#13#10'ieces'#13#10'0'#13#10#13#10
  else if Path = '/until-close' then
  begin
    C.ToSend := C.ToSend + 'HTTP/1.1 200 OK'#13#10#13#10'to the end';
    C.Hangup := True;
  end
  else if Path = '/close' then
  begin
    Say('goodbye');
    C.Hangup := True;
  end
  else if Path = '/nothing' then
    C.Hangup := True
  else if Path = '/short' then
  begin
    C.ToSend := C.ToSend + 'HTTP/1.1 200 OK'#13#10'Content-Length: 100'#13#10#13#10'short';
    C.Hangup := True;
  end
  else if Path = '/fresh' then
    Say('fresh ' + IntToStr(Length(Questions)), 'Cache-Control: max-age=1000'#13#10)
  else if Path = '/no-store' then
    Say('not kept ' + IntToStr(Length(Questions)), 'Cache-Control: max-age=1000, no-store'#13#10)
  else if Path = '/vary' then
    Say('vary ' + IntToStr(Length(Questions)), 'Cache-Control: max-age=1000'#13#10'Vary: Accept-Language'#13#10)
  else if Path = '/asks' then
    if Pos('if-none-match: "one"', LowerCase(Head)) > 0 then
      C.ToSend := C.ToSend + 'HTTP/1.1 304 Not Modified'#13#10'ETag: "one"'#13#10'X-Times: 2'#13#10#13#10
    else
      Say('asked ' + IntToStr(Length(Questions)), 'Cache-Control: no-cache'#13#10'ETag: "one"'#13#10)
  else if Path = '/packed' then
    Say(#$1F#$8B#$08#$00#$00#$00#$00#$00#$02#$FF#$CB#$48#$CD#$C9#$C9#$07#$00#$86#$A6#$10#$36#$05#$00#$00#$00,
      'Content-Encoding: gzip'#13#10)
  else if Copy(Line, 1, 8) = 'CONNECT ' then
    C.ToSend := C.ToSend + 'HTTP/1.1 403 No'#13#10'Content-Length: 0'#13#10#13#10
  else if Path <> '/never' then
    Say(Line);
end;

procedure TServer.Pump;
var
  I, At, Needed, From: LongInt;
  New: TPlatformSocket;
  Buffer: array[0..32767] of AnsiChar;
  Piece, Head, Lower: RawByteString;
  Done: SizeInt;
  Error: TPlatformSocketError;
begin
  repeat
    New := PlatformAccept(Listener);
    if New <> NoSocket then
    begin
      SetLength(Connections, Length(Connections) + 1);
      Connections[High(Connections)].Socket := New;
    end;
  until New = NoSocket;
  for I := 0 to High(Connections) do
  begin
    if Connections[I].Socket = NoSocket then
      Continue;
    repeat
      Error := PlatformReceive(Connections[I].Socket, @Buffer[0], SizeOf(Buffer), Done);
      if (Error <> pseOk) or (Done = 0) then
        Break;
      SetString(Piece, PAnsiChar(@Buffer[0]), Done);
      Connections[I].Came := Connections[I].Came + Piece;
    until False;
    if Error <> pseWouldBlock then
    begin
      PlatformCloseSocket(Connections[I].Socket);
      Connections[I].Socket := NoSocket;
      Continue;
    end;
    { a whole question? }
    At := Pos(#13#10#13#10, Connections[I].Came);
    if At > 0 then
    begin
      Head := Copy(Connections[I].Came, 1, At + 3);
      Lower := LowerCase(Head);
      Needed := 0;
      From := Pos('content-length: ', Lower);
      if From > 0 then
      begin
        Piece := Copy(Lower, From + 16, MaxInt);
        Needed := StrToInt(Copy(Piece, 1, Pos(#13, Piece) - 1));
      end;
      if Length(Connections[I].Came) >= At + 3 + Needed then
      begin
        SetLength(Questions, Length(Questions) + 1);
        Questions[High(Questions)] := Head;
        Piece := Copy(Connections[I].Came, At + 4, Needed);
        Connections[I].Came := Copy(Connections[I].Came, At + 4 + Needed, MaxInt);
        Answer(Connections[I], I + 1, Head, Piece);
      end;
    end;
    if Connections[I].ToSend <> '' then
      if PlatformSend(Connections[I].Socket, @Connections[I].ToSend[1], Length(Connections[I].ToSend),
        Done) = pseOk then
        Connections[I].ToSend := Copy(Connections[I].ToSend, Done + 1, MaxInt);
    if Connections[I].Hangup and (Connections[I].ToSend = '') then
    begin
      PlatformCloseSocket(Connections[I].Socket);
      Connections[I].Socket := NoSocket;
    end;
  end;
end;

var
  Server: TServer;
  Session: THttpNetworkSession;

procedure SetUp;
begin
  Server := TServer.Create;
  Session := THttpNetworkSession.Create;
  { nobody is asked but the server here, whatever the surroundings of the test say }
  Session.Proxies := Default(TProxyConfig);
end;

procedure TearDown;
begin
  FreeAndNil(Session);
  FreeAndNil(Server);
end;

function Ask(const Url: TGURL; const Method: RawByteString = 'GET'; const Body: RawByteString = ''):
  THttpNetworkTransaction;
var
  Request: THttpRequestInfo;
begin
  Request := Default(THttpRequestInfo);
  Request.Method := Method;
  Request.Url := Url;
  Request.Body := Body;
  Result := THttpNetworkTransaction.Create(Session, Request);
end;

{ goes on until the headers of the answer are there, or it has failed. At most ten seconds }
function Start(T: THttpNetworkTransaction): LongInt;
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + 10000000;
  repeat
    Result := T.Start;
    if Result <> ERR_IO_PENDING then
      Exit;
    Server.Pump;
    Session.Poll(1000);
  until PlatformMicros > Until_;
end;

{ all of the content, or '!' and the error }
function Content(T: THttpNetworkTransaction): RawByteString;
var
  Buffer: array[0..9999] of AnsiChar;
  Piece: RawByteString;
  Got: SizeInt;
  Until_: Int64;
begin
  Result := '';
  Until_ := PlatformMicros + 10000000;
  repeat
    Got := T.Read(@Buffer[0], SizeOf(Buffer));
    if Got = 0 then
      Exit;
    if Got > 0 then
    begin
      SetString(Piece, PAnsiChar(@Buffer[0]), Got);
      Result := Result + Piece;
    end
    else if Got = ERR_IO_PENDING then
    begin
      Server.Pump;
      Session.Poll(1000);
    end
    else
      Exit('!' + ErrorToShortString(Got));
  until PlatformMicros > Until_;
  Result := '!too long';
end;

{ the whole answer, or '!' and the error }
function Fetch(const Url: TGURL; const Method: RawByteString = 'GET'; const Body: RawByteString = ''): RawByteString;
var
  T: THttpNetworkTransaction;
  Error: LongInt;
begin
  T := Ask(Url, Method, Body);
  Error := Start(T);
  if Error = OK then
    Result := Content(T)
  else
    Result := '!' + ErrorToShortString(Error);
  T.Free;
end;

{ --- questions and answers --- }

procedure KeepsConnection;
begin
  SetUp;
  EXPECT_EQ('hello 1', Fetch(Server.Url('/hello')));
  EXPECT_EQ('hello 1', Fetch(Server.Url('/hello')));
  EXPECT_EQ('in pieces', Fetch(Server.Url('/pieces')));
  EXPECT_EQ('hello 1', Fetch(Server.Url('/hello')));
  EXPECT_EQ(1, Length(Server.Connections));
  { what nobody uses can be closed }
  Session.CloseIdleConnections;
  EXPECT_EQ('hello 2', Fetch(Server.Url('/hello')));
  TearDown;
end;

procedure SendsContent;
var
  Long: RawByteString;
  I: LongInt;
begin
  SetUp;
  EXPECT_EQ('abc', Fetch(Server.Url('/echo'), 'POST', 'abc'));
  { more than goes into one packet, or into what the system keeps for a connection }
  SetLength(Long, 300000);
  for I := 1 to Length(Long) do
    Long[I] := AnsiChar(32 + I mod 95);
  EXPECT_TRUE(Fetch(Server.Url('/echo'), 'POST', Long) = Long);
  { a POST without content says so }
  EXPECT_EQ('', Fetch(Server.Url('/echo'), 'POST'));
  EXPECT_TRUE(Pos('Content-Length: 0'#13#10, Server.Questions[2]) > 0);
  TearDown;
end;

procedure EndsWithConnection;
begin
  SetUp;
  EXPECT_EQ('to the end', Fetch(Server.Url('/until-close')));
  EXPECT_EQ('hello 2', Fetch(Server.Url('/hello')));
  EXPECT_EQ('!ERR_CONTENT_LENGTH_MISMATCH', Fetch(Server.Url('/short')));
  TearDown;
end;

{ A server may close a connection at any time, also just when the next question is on its way. So that is asked again
  over a new one }
procedure AsksAgain;
begin
  SetUp;
  EXPECT_EQ('goodbye', Fetch(Server.Url('/close')));
  EXPECT_EQ('hello 2', Fetch(Server.Url('/hello')));
  { but not for ever, and not if the connection was new }
  Session.CloseIdleConnections;
  EXPECT_EQ('!ERR_EMPTY_RESPONSE', Fetch(Server.Url('/nothing')));
  TearDown;
end;

{ no more than six connections to one host; the others wait for their turn }
procedure SixAtOnce;
var
  T: array[1..10] of THttpNetworkTransaction;
  I: LongInt;
begin
  SetUp;
  for I := 1 to 6 do
  begin
    T[I] := Ask(Server.Url('/hello'));
    EXPECT_EQ(LongInt(ERR_IO_PENDING), T[I].Start);
  end;
  for I := 7 to 10 do
  begin
    T[I] := Ask(Server.Url('/hello'));
    EXPECT_EQ(LongInt(ERR_IO_PENDING), T[I].Start);
  end;
  for I := 1 to 100 do
  begin
    Session.Poll(1000);
    Server.Pump;
  end;
  EXPECT_EQ(6, Length(Server.Connections));
  for I := 1 to 10 do
  begin
    EXPECT_EQ(LongInt(OK), Start(T[I]));
    EXPECT_EQ('hello ', Copy(Content(T[I]), 1, 6));
    T[I].Free;
  end;
  EXPECT_EQ(6, Length(Server.Connections));
  EXPECT_EQ(10, Length(Server.Questions));
  TearDown;
end;

{ who is given up in the middle of it doesn't disturb the others }
procedure GivenUp;
var
  T: THttpNetworkTransaction;
  I: LongInt;
begin
  SetUp;
  T := Ask(Server.Url('/never'));
  for I := 1 to 50 do
  begin
    EXPECT_EQ(LongInt(ERR_IO_PENDING), T.Start);
    Session.Poll(1000);
    Server.Pump;
  end;
  EXPECT_EQ(1, Length(Server.Questions));
  T.Free;
  EXPECT_EQ('hello 2', Fetch(Server.Url('/hello')));
  { before it has even begun }
  Ask(Server.Url('/hello')).Free;
  EXPECT_EQ('hello 2', Fetch(Server.Url('/hello')));
  TearDown;
end;

procedure NobodyThere;
var
  Port: Word;
begin
  SetUp;
  { a port where somebody was listening until now }
  Port := Server.Port;
  PlatformCloseSocket(Server.Listener);
  EXPECT_EQ('!ERR_CONNECTION_REFUSED', Fetch(TGURL.Create(SV('http://127.0.0.1:' + IntToStr(Port) + '/'))));
  TearDown;
end;

{ --- proxies --- }

procedure ThroughProxy;
var
  Proxies: TProxyConfig;
begin
  SetUp;
  Proxies := Default(TProxyConfig);
  Proxies.Http := ParseProxyServer('http://me:secret@127.0.0.1:' + IntToStr(Server.Port));
  Proxies.Https := Proxies.Http;
  Session.Proxies := Proxies;
  { it is told the whole address, and needn't be looked up here }
  EXPECT_EQ('GET http://example.test/a?b HTTP/1.1', Fetch(TGURL.Create(SV('http://example.test/a?b#c'))));
  EXPECT_TRUE(Pos('Proxy-Authorization: Basic bWU6c2VjcmV0'#13#10, Server.Questions[0]) > 0);
  { another host has connections of its own }
  EXPECT_EQ('GET http://example.org/ HTTP/1.1', Fetch(TGURL.Create(SV('http://example.org/'))));
  EXPECT_EQ(2, Length(Server.Connections));
  { a tunnel, which this one doesn't make }
  EXPECT_EQ('!ERR_TUNNEL_CONNECTION_FAILED', Fetch(TGURL.Create(SV('https://example.test/'))));
  EXPECT_EQ('CONNECT example.test:443 HTTP/1.1', Copy(Server.Questions[2], 1, Pos(#13, Server.Questions[2]) - 1));
  { this computer is never asked for through a proxy }
  EXPECT_EQ('GET /x HTTP/1.1', Fetch(Server.Url('/x')));
  TearDown;
end;

procedure ServerFromText;

  procedure Check(const Text, Expected: RawByteString);
  var
    P: TProxyServer;
    S: RawByteString;
  begin
    P := ParseProxyServer(Text);
    if P.IsDirect then
      S := 'direct'
    else if P.Unsupported then
      S := 'unsupported'
    else
      S := P.Host + ':' + IntToStr(P.Port) + P.Authorization;
    EXPECT_EQ(Expected, S, string(Text));
  end;

begin
  Check('', 'direct');
  Check('direct://', 'direct');
  Check('www.google.com', 'www.google.com:80');
  Check('www.google.com:99', 'www.google.com:99');
  Check('http://www.google.com:99', 'www.google.com:99');
  Check('http://[::1]:3128/', '::1:3128');
  Check('http://a%40b:c%3Ad@proxy', 'proxy:80Basic YUBiOmM6ZA==');
  Check('socks5://www.google.com:99', 'unsupported');
  Check('https://proxy:443', 'unsupported');
end;

procedure Bypass;

  procedure Check(const Rules, Url: RawByteString; Expected: Boolean);
  var
    P: TProxyConfig;
  begin
    P := Default(TProxyConfig);
    P.Http := ParseProxyServer('proxy');
    P.Https := P.Http;
    P.Bypass := ParseBypassRules(Rules);
    EXPECT_EQ(Expected, P.Resolve(TGURL.Create(SV(Url))).IsDirect, string(Rules + ' ' + Url));
  end;

begin
  Check('*', 'http://www.google.com/', True);
  Check('', 'http://www.google.com/', False);
  { of BasicEnvTest: "bypass" }
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://www.google.com/', True);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://google.com/', True);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://notgoogle.com/', False);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://foo.com/', False);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://foo.com:99/', True);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://1.2.3.4:22/', True);
  Check('.google.com, foo.com:99, 1.2.3.4:22, 127.0.0.1/8', 'http://1.2.3.4/', False);
  Check('google.com', 'https://WWW.Google.com/', True);
  Check('*.google.com', 'http://www.google.com/', True);
  Check('<local>', 'http://printer/', True);
  Check('<local>', 'http://printer.example/', False);
  Check('<local>', 'http://[2001::1]/', False);
  Check('10.0.0.0/8', 'http://10.1.2.3/', True);
  Check('10.0.0.0/8', 'http://11.1.2.3/', False);
  Check('10.0.0.0/x', 'http://10.1.2.3/', False);
  Check('2001:db8::/32', 'http://[2001:db8:1::5]/', True);
  Check('[2001:db8::5]:81', 'http://[2001:db8::5]:81/', True);
  Check('[2001:db8::5]:81', 'http://[2001:db8::5]/', False);
  { those that are never asked for through a proxy }
  Check('', 'http://localhost/', True);
  Check('', 'http://a.localhost:80/', True);
  Check('', 'http://127.0.0.1/', True);
  Check('', 'http://[::1]/', True);
  Check('', 'http://169.254.1.2/', True);
  Check('', 'http://[fe91::1]/', True);
  Check('', 'http://192.168.0.1/', False);
end;

{ --- what is kept, and all that belongs to a question --- }

{ The content of the answer, or '!' and the error. WasCached: whether it was here. }
function Load(Context: TURLRequestContext; const Path: RawByteString; out WasCached: Boolean;
  Mode: TCacheMode = cmDefault; const Language: RawByteString = ''; const Partition: RawByteString = '';
  const Method: RawByteString = 'GET'): RawByteString;
var
  Request: THttpRequestInfo;
  Job: TURLRequestHttpJob;
  Error: LongInt;
  Until_: Int64;
begin
  Request := Default(THttpRequestInfo);
  Request.Method := Method;
  Request.Url := Server.Url(Path);
  if Language <> '' then
    Request.SetHeader('Accept-Language', Language);
  Job := TURLRequestHttpJob.Create(Context, Request, Mode, Partition);
  Until_ := PlatformMicros + 10000000;
  repeat
    Error := Job.Step;
    if Error = ERR_IO_PENDING then
    begin
      Server.Pump;
      Context.Session.Poll(1000);
    end;
  until (Error <> ERR_IO_PENDING) or (PlatformMicros > Until_);
  WasCached := Job.Transaction.WasCached;
  if Error = OK then
    Result := Job.Body
  else
    Result := '!' + ErrorToShortString(Error);
  Job.Free;
end;

procedure KeepsAnswers;
var
  Context: TURLRequestContext;
  IsKept: Boolean;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  EXPECT_EQ('fresh 1', Load(Context, '/fresh', IsKept));
  EXPECT_FALSE(IsKept);
  EXPECT_EQ('fresh 1', Load(Context, '/fresh', IsKept));
  EXPECT_TRUE(IsKept);
  { another page's site does not see that it is here }
  EXPECT_EQ('fresh 2', Load(Context, '/fresh', IsKept, cmDefault, '', 'other.com'));
  { asked for anew, and the new one is kept }
  EXPECT_EQ('fresh 3', Load(Context, '/fresh', IsKept, cmBypass));
  EXPECT_EQ('fresh 3', Load(Context, '/fresh', IsKept));
  { neither looks nor keeps }
  EXPECT_EQ('fresh 4', Load(Context, '/fresh', IsKept, cmDisable));
  EXPECT_EQ('fresh 3', Load(Context, '/fresh', IsKept));
  { something was sent there, so what was kept is no longer true }
  Load(Context, '/fresh', IsKept, cmDefault, '', '', 'POST');
  EXPECT_EQ('fresh 6', Load(Context, '/fresh', IsKept));
  { this one may never be kept }
  EXPECT_EQ('not kept 7', Load(Context, '/no-store', IsKept));
  EXPECT_EQ('not kept 8', Load(Context, '/no-store', IsKept));
  Context.Free;
  TearDown;
end;

procedure AsksWhetherStillGood;
var
  Context: TURLRequestContext;
  IsKept: Boolean;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  EXPECT_EQ('asked 1', Load(Context, '/asks', IsKept));
  EXPECT_EQ('asked 1', Load(Context, '/asks', IsKept));
  EXPECT_TRUE(IsKept);
  EXPECT_EQ(2, Length(Server.Questions));
  { for going back nobody is asked }
  EXPECT_EQ('asked 1', Load(Context, '/asks', IsKept, cmPreferCache));
  EXPECT_EQ(2, Length(Server.Questions));
  Context.Free;
  TearDown;
end;

procedure DependsOnHeaders;
var
  Context: TURLRequestContext;
  IsKept: Boolean;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  EXPECT_EQ('vary 1', Load(Context, '/vary', IsKept, cmDefault, 'de'));
  EXPECT_EQ('vary 1', Load(Context, '/vary', IsKept, cmDefault, 'de'));
  EXPECT_EQ('vary 2', Load(Context, '/vary', IsKept, cmDefault, 'fr'));
  EXPECT_FALSE(IsKept);
  Context.Free;
  TearDown;
end;

{ The oldest go when there is no more room, and what is too large for it does not come in. }
procedure MakesRoom;
var
  Context: TURLRequestContext;
  IsKept: Boolean;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  Context.Cache.MaxSize := 40;
  EXPECT_EQ('fresh 1', Load(Context, '/fresh', IsKept));
  EXPECT_EQ('fresh 2', Load(Context, '/fresh', IsKept));
  Context.Free;
  TearDown;
end;

procedure Unpacks;
var
  Context: TURLRequestContext;
  IsKept: Boolean;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  EXPECT_EQ('hello', Load(Context, '/packed', IsKept));
  EXPECT_TRUE(Pos('accept-encoding: gzip, deflate, br, zstd', LowerCase(Server.Questions[0])) > 0);
  Context.Free;
  TearDown;
end;

{ As for a file that goes to the disk: first only the headers, and then a piece that is taken away before the next. }
procedure InPieces;
var
  Context: TURLRequestContext;
  Request: THttpRequestInfo;
  Job: TURLRequestHttpJob;
  Error: LongInt;
  Until_: Int64;
  Whole: RawByteString;
  HeldBefore, HeldAfter: LongInt;
begin
  SetUp;
  Context := TURLRequestContext.Create;
  Context.Session.Proxies := Default(TProxyConfig);
  Request := Default(THttpRequestInfo);
  Request.Method := 'GET';
  Request.Url := Server.Url('/packed');
  Job := TURLRequestHttpJob.Create(Context, Request);
  Job.StopsAtHeaders := True;
  Job.MostAtOnce := 1;
  Whole := '';
  HeldBefore := 0;
  HeldAfter := 0;
  Until_ := PlatformMicros + 10000000;
  repeat
    Error := Job.Step;
    if Job.IsHeld then
    begin
      EXPECT_TRUE(Job.HasHeaders);
      if Job.Body = '' then Inc(HeldBefore) else Inc(HeldAfter);
      Whole := Whole + Job.TakeBody;
      EXPECT_EQ('', Job.Body);
    end
    else if Error = ERR_IO_PENDING then
    begin
      Server.Pump;
      Context.Session.Poll(1000);
    end;
  until (Error <> ERR_IO_PENDING) or (PlatformMicros > Until_);
  EXPECT_EQ(OK, Error);
  EXPECT_EQ('hello', Whole + Job.TakeBody);
  EXPECT_EQ(1, HeldBefore);
  EXPECT_TRUE(HeldAfter >= 1);
  Job.Free;
  Context.Free;
  TearDown;
end;

{ A host that wants TLS is not asked without it. }
procedure GoesToTLS;
var
  Context: TURLRequestContext;
  Request: THttpRequestInfo;
  Job: TURLRequestHttpJob;
begin
  Context := TURLRequestContext.Create;
  Context.Security.AddHSTSHeader('example.com', 'max-age=1000; includeSubDomains');
  Request := Default(THttpRequestInfo);
  Request.Method := 'GET';
  Request.Url := TGURL.Create(SV('http://www.example.com/a?b'));
  Job := TURLRequestHttpJob.Create(Context, Request);
  EXPECT_EQ(OK, Job.Step);
  EXPECT_EQ(307, Job.Headers.ResponseCode);
  EXPECT_EQ('https://www.example.com/a?b', string(Job.Headers.FirstValue('Location')));
  Job.Free;
  Context.Free;
end;

procedure RegisterTests;
begin
  TEST('NetworkSessionTest', 'KeepsConnection', @KeepsConnection);
  TEST('NetworkSessionTest', 'SendsContent', @SendsContent);
  TEST('NetworkSessionTest', 'EndsWithConnection', @EndsWithConnection);
  TEST('NetworkSessionTest', 'AsksAgain', @AsksAgain);
  TEST('NetworkSessionTest', 'SixAtOnce', @SixAtOnce);
  TEST('NetworkSessionTest', 'GivenUp', @GivenUp);
  TEST('NetworkSessionTest', 'NobodyThere', @NobodyThere);
  TEST('NetworkSessionTest', 'ThroughProxy', @ThroughProxy);
  TEST('HttpCacheTest', 'KeepsAnswers', @KeepsAnswers);
  TEST('HttpCacheTest', 'AsksWhetherStillGood', @AsksWhetherStillGood);
  TEST('HttpCacheTest', 'DependsOnHeaders', @DependsOnHeaders);
  TEST('HttpCacheTest', 'MakesRoom', @MakesRoom);
  TEST('URLRequestHttpJobTest', 'Unpacks', @Unpacks);
  TEST('URLRequestHttpJobTest', 'InPieces', @InPieces);
  TEST('URLRequestHttpJobTest', 'GoesToTLS', @GoesToTLS);
  TEST('ProxyConfigTest', 'ServerFromText', @ServerFromText);
  TEST('ProxyConfigTest', 'Bypass', @Bypass);
end;

end.
