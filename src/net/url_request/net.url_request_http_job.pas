{ net.url_request_http_job - one question over HTTP with all that belongs to it: what the
  browser says about itself, hosts that want TLS, answers that are here already, and
  content that comes packed.
  Ported from net/url_request/url_request_http_job.cc and url_request_context.h, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Step is called until it no longer says ERR_IO_PENDING. In between, Headers and Body
    already have what has come.
  - Redirects and cookies are the business of whoever asks: in BLAISE blink.fetcher.
  - Nobody is asked for a password: a 401 is shown as the page that it comes with. }
unit net.url_request_http_job;

{$mode delphi}{$H+}

interface

uses
  url.gurl, net.http_util, net.http_response_headers, net.http_stream, net.spdy_session, net.http_network_session,
  net.http_cache, net.transport_security_state, net.filter_source_stream;

type
  { what all questions share }
  TURLRequestContext = class
  private
    FSession: THttpNetworkSession;
    FCache: THttpCache;
    FSecurity: TTransportSecurityState;
    procedure SetUserAgent(const Value: RawByteString);
    function GetUserAgent: RawByteString;
  public
    AcceptLanguage: RawByteString;
    constructor Create;
    destructor Destroy; override;
    property UserAgent: RawByteString read GetUserAgent write SetUserAgent;
    property Session: THttpNetworkSession read FSession;
    property Cache: THttpCache read FCache;
    property Security: TTransportSecurityState read FSecurity;
  end;

  TURLRequestHttpJob = class
  private
    FContext: TURLRequestContext;
    FRequest: THttpRequestInfo;
    FMode: TCacheMode;
    FPartition: RawByteString;
    FPriority: TRequestPriority;
    FTransaction: THttpCacheTransaction;
    FDecoder: TContentDecoder;
    FHeaders: THttpResponseHeaders;
    FHasHeaders, FIsDone: Boolean;
    FBody: RawByteString;
    FError: LongInt;
    FIsHeld: Boolean;
    procedure AddExtraHeaders;
    procedure UpgradeToSSL;
    procedure TakeHeaders;
  public
    constructor Create(Context: TURLRequestContext; const Request: THttpRequestInfo; Mode: TCacheMode = cmDefault;
      const Partition: RawByteString = ''; Priority: TRequestPriority = MEDIUM);
    destructor Destroy; override;
    { goes as far as it can without waiting. OK when all has come }
    function Step: LongInt;
    property HasHeaders: Boolean read FHasHeaders;
    property Headers: THttpResponseHeaders read FHeaders;
    { unpacked, as much as there is }
    property Body: RawByteString read FBody;
    { hands out what there is of the body, and begins anew. For what is too large to be kept }
    function TakeBody: RawByteString;
  public
    { Step says ERR_IO_PENDING once when the headers are there, before it reads any of the body }
    StopsAtHeaders: Boolean;
    { Step also says that when so many bytes have come, however fast the network is. 0: never }
    MostAtOnce: SizeInt;
    { Step has stopped for one of those reasons and could go on at once }
    property IsHeld: Boolean read FIsHeld;
    { nil before the first Step }
    property Transaction: THttpCacheTransaction read FTransaction;
  end;

implementation

uses
  net.net_errors, net.url_util;

{ --- TURLRequestContext --- }

constructor TURLRequestContext.Create;
begin
  inherited;
  FSession := THttpNetworkSession.Create;
  FCache := THttpCache.Create;
  FSecurity := TTransportSecurityState.Create;
end;

destructor TURLRequestContext.Destroy;
begin
  FSecurity.Free;
  FCache.Free;
  FSession.Free;
  inherited;
end;

function TURLRequestContext.GetUserAgent: RawByteString;
begin
  Result := FSession.UserAgent;
end;

{ proxies hear it as well }
procedure TURLRequestContext.SetUserAgent(const Value: RawByteString);
begin
  FSession.UserAgent := Value;
end;

{ --- TURLRequestHttpJob --- }

constructor TURLRequestHttpJob.Create(Context: TURLRequestContext; const Request: THttpRequestInfo; Mode: TCacheMode;
  const Partition: RawByteString; Priority: TRequestPriority);
begin
  inherited Create;
  FContext := Context;
  FRequest := Request;
  FRequest.Headers := System.Copy(Request.Headers);
  FMode := Mode;
  FPartition := Partition;
  FPriority := Priority;
end;

destructor TURLRequestHttpJob.Destroy;
begin
  FDecoder.Free;
  FTransaction.Free;
  inherited;
end;

{ what the browser adds to every question, unless it is there already }
procedure TURLRequestHttpJob.AddExtraHeaders;
begin
  if not FRequest.HasHeader('User-Agent') and (FContext.UserAgent <> '') then
    FRequest.SetHeader('User-Agent', FContext.UserAgent);
  if not FRequest.HasHeader('Accept-Encoding') then
    { Whoever wants a part of a file means the bytes of the file itself. The two newer ones confuse some computers on the
      way, so only what nobody can look into offers them }
    if FRequest.HasHeader('Range') then
      FRequest.SetHeader('Accept-Encoding', 'identity')
    else if FRequest.Url.SchemeIsCryptographic or IsLocalhost(FRequest.Url) then
      FRequest.SetHeader('Accept-Encoding', 'gzip, deflate, br, zstd')
    else
      FRequest.SetHeader('Accept-Encoding', 'gzip, deflate');
  if not FRequest.HasHeader('Accept-Language') and (FContext.AcceptLanguage <> '') then
    FRequest.SetHeader('Accept-Language', FContext.AcceptLanguage);
end;

{ The host has said that it wants TLS. So nobody is asked, and the answer is that it is there }
procedure TURLRequestHttpJob.UpgradeToSSL;
begin
  FHeaders := THttpResponseHeaders.FromText('HTTP/1.1 307 Internal Redirect'#10);
  FHeaders.SetHeader('Location', 'https' + System.Copy(FRequest.Url.Spec, 5, MaxInt));
  FHeaders.SetHeader('Non-Authoritative-Reason', 'HSTS');
  { a script that may see this answer may also see where it leads }
  if FRequest.HasHeader('Origin') then
  begin
    FHeaders.SetHeader('Access-Control-Allow-Origin', FRequest.GetHeader('Origin'));
    FHeaders.SetHeader('Access-Control-Allow-Credentials', 'true');
  end;
  FHasHeaders := True;
  FIsDone := True;
end;

procedure TURLRequestHttpJob.TakeHeaders;
begin
  FHeaders := FTransaction.Response;
  FHasHeaders := True;
  if FRequest.Url.SchemeIsCryptographic and FHeaders.HasHeader('strict-transport-security') then
    { only the first one counts }
    FContext.Security.AddHSTSHeader(FRequest.Url.Host, FHeaders.FirstValue('strict-transport-security'));
  if FRequest.HasHeader('Range') and (FHeaders.ResponseCode = 206) then
    FDecoder := TContentDecoder.Create(nil)
  else
    FDecoder := TContentDecoder.Create(GetContentEncodingTypes(FHeaders));
end;

function TURLRequestHttpJob.TakeBody: RawByteString;
begin
  Result := FBody;
  FBody := '';
end;

function TURLRequestHttpJob.Step: LongInt;
var
  Buffer: array[0..32767] of Byte;
  Count: SizeInt;
begin
  FIsHeld := False;
  if FIsDone then
    Exit(FError);
  if FTransaction = nil then
  begin
    if FRequest.Url.SchemeIs('http') and FContext.Security.ShouldUpgradeToSSL(FRequest.Url.Host) then
    begin
      UpgradeToSSL;
      Exit(OK);
    end;
    AddExtraHeaders;
    FTransaction := THttpCacheTransaction.Create(FContext.Cache, FContext.Session, FRequest, FMode, FPartition,
      FPriority);
  end;
  if not FHasHeaders then
  begin
    Result := FTransaction.Start;
    if Result = ERR_IO_PENDING then
      Exit;
    if Result <> OK then
    begin
      FIsDone := True;
      FError := Result;
      Exit;
    end;
    TakeHeaders;
    if StopsAtHeaders then
    begin
      FIsHeld := True;
      Exit(ERR_IO_PENDING);
    end;
  end;
  repeat
    if (MostAtOnce > 0) and (Length(FBody) >= MostAtOnce) then
    begin
      FIsHeld := True;
      Exit(ERR_IO_PENDING);
    end;
    Count := FTransaction.Read(@Buffer[0], SizeOf(Buffer));
    if Count = ERR_IO_PENDING then
      Exit(ERR_IO_PENDING);
    if Count < 0 then
      FError := Count
    else if Count > 0 then
      FError := FDecoder.Decode(@Buffer[0], Count, FBody);
  until (Count <= 0) or (FError <> OK);
  FIsDone := True;
  Result := FError;
end;

end.
