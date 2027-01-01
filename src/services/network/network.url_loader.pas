{ network.url_loader - brings what pages ask for and
  the network together. In place of services/network/url_loader.cc and
  what is around it in Chromium 150. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: there is one process and one thread, so nothing is sent from one to the other. The loop of
  tasks waits for the network when it has nothing else to do, and the fetcher looks after each time whether something
  that it waits for has come. The same with WebSockets. }
unit network.url_loader;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  net.url_request_http_job, blink.fetcher;

var
  { nil until StartNetwork }
  NetworkContext: TURLRequestContext;
  { The headers of an answer are there, and it is a file rather than a page. True if somebody else takes the job from
    here on and frees it one day; whoever has asked gets an answer with the status 204 and no body }
  OnTakeDownload: function(const Request: TFetchRequest; const Answer: TFetched; Job: TURLRequestHttpJob): Boolean;

{ From now on pages get what they ask for over the network. UserAgent is what the browser says that it is. }
procedure StartNetwork(const UserAgent: RawByteString);
{ closes all connections and forgets what is on its way }
procedure StopNetwork;

implementation

uses
  blaise.platform, url.gurl, net.net_errors, net.websocket_channel, net.http_stream, net.http_util, net.http_cache,
    net.http_response_headers,
  net.registry_controlled_domain, blink.cookie_jar, blink.event_loop,
  blink.dom_websocket;

type
  TNetworkStep = class(TFetchStep)
  private
    FJob: TURLRequestHttpJob;
    FUrl: TGURL;
    FIsHead: Boolean;
    { as long as its headers are not there: somebody may want to take it }
    FMayBeTaken: Boolean;
    FRequest: TFetchRequest;
    procedure TakeHeaders;
  public
    constructor Create(const Request: TFetchRequest);
    destructor Destroy; override;
    function IsDone: Boolean; override;
  end;

{ What a site has kept of another one belongs to it alone, so that the other cannot find out by the time that it takes
  where somebody has been. So the site at the top is a part of the name under which it is kept. }
function PartitionOf(const Request: TFetchRequest): RawByteString;
var
  Top: TGURL;
begin
  Top := Request.Asker.TopPage;
  if (Request.Destination = 'document') or not Top.IsValid then
    Top := Request.Url;
  Result := GetDomainAndRegistry(Top, INCLUDE_PRIVATE_REGISTRIES);
  if Result = '' then
    Result := Top.Host;
end;

constructor TNetworkStep.Create(const Request: TFetchRequest);
const
  kModes: array[TFetchCache] of TCacheMode = (cmDefault, cmDisable, cmBypass, cmValidate, cmPreferCache,
    cmPreferCache);
var
  Info: THttpRequestInfo;
  H: THeader;
begin
  inherited Create;
  FUrl := Request.Url;
  FIsHead := Request.Method = 'HEAD';
  Info := Default(THttpRequestInfo);
  Info.Method := Request.Method;
  Info.Url := Request.Url;
  Info.Body := Request.Body;
  for H in Request.Headers do
    Info.SetHeader(H.Name, H.Value);
  { a body that is empty is one, too }
  if Request.HasBody and (Request.Body = '') then
    Info.SetHeader('Content-Length', '0');
  FJob := TURLRequestHttpJob.Create(NetworkContext, Info, kModes[Request.Cache], PartitionOf(Request));
  FMayBeTaken := Assigned(OnTakeDownload) and (Request.IsForFile or (Request.Destination = 'document') or
    (Request.Destination = 'iframe'));
  if FMayBeTaken then
  begin
    FRequest := Request;
    FJob.StopsAtHeaders := True;
  end;
end;

destructor TNetworkStep.Destroy;
begin
  FJob.Free;
  inherited;
end;

procedure TNetworkStep.TakeHeaders;
var
  Line: TNameValue;
begin
  Answer.Status := FJob.Headers.ResponseCode;
  Answer.StatusText := FJob.Headers.GetStatusText;
  Answer.Url := FUrl;
  Answer.Headers := nil;
  for Line in FJob.Headers.Lines do
    AddHeader(Answer.Headers, Line.Name, Line.Value);
end;

function TNetworkStep.IsDone: Boolean;
var
  Error: LongInt;
begin
  Error := FJob.Step;
  if FMayBeTaken and FJob.HasHeaders then
  begin
    FMayBeTaken := False;
    TakeHeaders;
    if Answer.IsOk and OnTakeDownload(FRequest, Answer, FJob) then
    begin
      FJob := nil;
      { No Content: the page stays as it is }
      Answer.Status := 204;
      IsThere := True;
      Exit(True);
    end;
    Error := FJob.Step;
  end;
  if Error = ERR_IO_PENDING then
    Exit(False);
  Result := True;
  { A body that broke off is shown as far as it came, as Chromium does with pages. }
  IsThere := FJob.HasHeaders;
  if not IsThere then
  begin
    Answer.Error := Error;
    Exit;
  end;
  TakeHeaders;
  if not FIsHead then
    Answer.Body := FJob.Body;
  Answer.Delay := 0;
end;

{ --- what the others call --- }

{ Only these two go over the network; there are no files and nothing else. }
function StartStep(const Request: TFetchRequest): TFetchStep;
begin
  if Request.Url.SchemeIsHTTPOrHTTPS then
    Exit(TNetworkStep.Create(Request));
  Result := TReadyStep.Create;
end;

{ --- WebSockets --- }

type
  { One that the loop of tasks looks after as long as it is there. }
  TOpenChannel = class(TWebSocketChannel)
  public
    destructor Destroy; override;
  end;

var
  Channels: array of TOpenChannel;

destructor TOpenChannel.Destroy;
var
  I: SizeInt;
begin
  for I := High(Channels) downto 0 do
    if Channels[I] = Self then
      Delete(Channels, I, 1);
  inherited;
end;

function OpenChannel(const Url: TGURL; const Protocols: TStringArray; const Headers: TNameValues;
  const Asker: TCookieAsker; Listener: TWebSocketListener): TWebSocketConnection;
begin
  Result := TOpenChannel.Create(NetworkContext, Url, Protocols, Headers, Listener);
  SetLength(Channels, Length(Channels) + 1);
  Channels[High(Channels)] := TOpenChannel(Result);
end;

{ Something may still come from each that has not ended. }
function IsNetworkBusy: Boolean;
var
  I: SizeInt;
begin
  Result := HasRunningFetches;
  for I := 0 to High(Channels) do
    if Channels[I].State <> wsClosed then
      Exit(True);
end;

{ Waits until something can go on, for Micros at most, or for ever if that is negative. }
procedure WaitForSession(Micros: Int64);
var
  I: SizeInt;
  Left: Int64;
begin
  for I := 0 to High(Channels) do
    if (Channels[I].State <> wsClosed) and (Channels[I].Deadline < High(Int64)) then
    begin
      Left := Channels[I].Deadline - PlatformMicros;
      if Left < 0 then
        Left := 0;
      if (Micros < 0) or (Left < Micros) then
        Micros := Left;
    end;
  NetworkContext.Session.Poll(Micros);
  AdvanceFetches;
  ReleaseSocketsOfClosedPages;
  { the listeners only post tasks, so none is freed meanwhile }
  for I := 0 to High(Channels) do
    Channels[I].Step;
end;

procedure StartNetwork(const UserAgent: RawByteString);
begin
  if NetworkContext <> nil then
    Exit;
  NetworkContext := TURLRequestContext.Create;
  NetworkContext.UserAgent := UserAgent;
  NetworkContext.AcceptLanguage := 'en-US,en;q=0.9';
  OnStartFetch := StartStep;
  OnIsNetworkBusy := IsNetworkBusy;
  OnOpenWebSocket := OpenChannel;
  OnWaitForNetwork := WaitForSession;
end;

procedure StopNetwork;
begin
  if NetworkContext = nil then
    Exit;
  OnStartFetch := nil;
  OnIsNetworkBusy := nil;
  OnOpenWebSocket := nil;
  OnWaitForNetwork := nil;
  DropFetches;
  NetworkContext.Free;
  NetworkContext := nil;
end;

end.
