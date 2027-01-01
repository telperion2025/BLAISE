{ net.http_stream - one question and its answer over a connection, whatever version of
  HTTP is spoken there; and how that goes with HTTP/1.1.
  Ported from net/http/http_stream.h and http_stream_parser.cc, Chromium 150.0.7871.323.
  Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  Everything is asked again until it no longer says ERR_IO_PENDING, as in
  net.stream_socket.

  What is different here: what is sent with a question is there as a whole, and not read
  bit by bit from somewhere. }
unit net.http_stream;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  url.gurl, net.stream_socket, net.http_util, net.http_response_headers, net.http_chunked_decoder;

type
  THttpRequestInfo = record
    Method: RawByteString;
    Url: TGURL;
    { all but those that belong to the connection }
    Headers: TNameValues;
    Body: RawByteString;
    procedure SetHeader(const Name, Value: RawByteString);
    function GetHeader(const Name: RawByteString): RawByteString;
    function HasHeader(const Name: RawByteString): Boolean;
    procedure RemoveHeader(const Name: RawByteString);
  end;

  THttpStream = class
  public
    { OK once all of it is on its way }
    function SendRequest: LongInt; virtual; abstract;
    { OK when Headers are there. Those that only say to wait (1xx) are passed over. }
    function ReadResponseHeaders(out Headers: THttpResponseHeaders): LongInt; virtual; abstract;
    { how much has come; 0 when that was all }
    function ReadResponseBody(P: Pointer; Len: SizeInt): SizeInt; virtual; abstract;
    { Whether the connection had been used before. If it breaks then, nobody has done
      anything wrong: the server had just closed it. }
    function IsConnectionReused: Boolean; virtual; abstract;
    procedure AddPoll(var List: TPollList); virtual; abstract;
    { whether there is more to read that no poll will tell of }
    function HasBuffered: Boolean; virtual; abstract;
    { h2, http/1.1 and so on, as performance.getEntries shows it }
    function Protocol: RawByteString; virtual; abstract;
  end;

  THttpBasicStream = class(THttpStream)
  private
    FSocket: TStreamSocket;
    FReused, FCryptographic, FDefaultPort: Boolean;
    FMethod: RawByteString;
    FOut: RawByteString;
    FSent, FHeadersLength: SizeInt;
    { what has come and has not been taken yet, from FBufferAt on }
    FBuffer: RawByteString;
    FBufferAt: SizeInt;
    FUploadError: LongInt;
    FHeaders: THttpResponseHeaders;
    FHasHeaders, FSeenStatusLine, FDone: Boolean;
    { -1 for not known }
    FBodyLength, FBodyRead: Int64;
    FChunked, FKeepAlive: Boolean;
    FDecoder: THttpChunkedDecoder;
    function ParseResponseHeaders: LongInt;
    procedure CalculateResponseBodySize;
    function IsResponseBodyComplete: Boolean;
  public
    { Socket is connected, and stays the caller's. ToProxy: it goes to a proxy that
      needs the whole address. }
    constructor Create(Socket: TStreamSocket; Reused: Boolean; const Request: THttpRequestInfo; ToProxy: Boolean;
      const ProxyAuthorization: RawByteString);
    function SendRequest: LongInt; override;
    function ReadResponseHeaders(out Headers: THttpResponseHeaders): LongInt; override;
    function ReadResponseBody(P: Pointer; Len: SizeInt): SizeInt; override;
    function IsConnectionReused: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function HasBuffered: Boolean; override;
    function Protocol: RawByteString; override;
    { whether the connection may be used for the next question }
    function CanReuseConnection: Boolean;
    { what has come behind the headers of an answer that has no content: with 101 the
      other protocol }
    function TakeBuffered: RawByteString;
  end;

implementation

uses net.net_errors, net.url_util;

const
  kMaxHeaderSize = 256 * 1024;
  kReadSize = 16384;

{ ---- THttpRequestInfo ---- }

procedure THttpRequestInfo.SetHeader(const Name, Value: RawByteString);
var I: SizeInt;
begin
  for I := 0 to High(Headers) do
    if EqualsNoCase(Headers[I].Name, Name) then
    begin
      Headers[I].Value := Value;
      Exit;
    end;
  SetLength(Headers, Length(Headers) + 1);
  Headers[High(Headers)].Name := Name;
  Headers[High(Headers)].Value := Value;
end;

function THttpRequestInfo.GetHeader(const Name: RawByteString): RawByteString;
var I: SizeInt;
begin
  for I := 0 to High(Headers) do
    if EqualsNoCase(Headers[I].Name, Name) then Exit(Headers[I].Value);
  Result := '';
end;

function THttpRequestInfo.HasHeader(const Name: RawByteString): Boolean;
var I: SizeInt;
begin
  for I := 0 to High(Headers) do
    if EqualsNoCase(Headers[I].Name, Name) then Exit(True);
  Result := False;
end;

procedure THttpRequestInfo.RemoveHeader(const Name: RawByteString);
var I: SizeInt;
begin
  for I := High(Headers) downto 0 do
    if EqualsNoCase(Headers[I].Name, Name) then System.Delete(Headers, I, 1);
end;

{ ---- THttpBasicStream ---- }

constructor THttpBasicStream.Create(Socket: TStreamSocket; Reused: Boolean; const Request: THttpRequestInfo;
  ToProxy: Boolean; const ProxyAuthorization: RawByteString);
var
  I: SizeInt;
  Number: RawByteString;
begin
  inherited Create;
  FSocket := Socket;
  FReused := Reused;
  FMethod := Request.Method;
  FCryptographic := Request.Url.SchemeIsCryptographic;
  FDefaultPort := Request.Url.Port = '';
  FBodyLength := -1;
  FOut := GenerateRequestLine(Request.Method, Request.Url, ToProxy) + 'Host: ' +
    GetHostAndOptionalPort(Request.Url) + #13#10;
  if not Request.HasHeader('Connection') then
    if ToProxy then FOut := FOut + 'Proxy-Connection: keep-alive'#13#10
    else FOut := FOut + 'Connection: keep-alive'#13#10;
  if ToProxy and (ProxyAuthorization <> '') then
    FOut := FOut + 'Proxy-Authorization: ' + ProxyAuthorization + #13#10;
  { a server that expects something must be told that there is nothing }
  if (Request.Body <> '') or (Request.Method = 'POST') or (Request.Method = 'PUT') then
  begin
    Str(Length(Request.Body), Number);
    FOut := FOut + 'Content-Length: ' + Number + #13#10;
  end;
  for I := 0 to High(Request.Headers) do
    if Request.Headers[I].Value = '' then FOut := FOut + Request.Headers[I].Name + ':'#13#10
    else FOut := FOut + Request.Headers[I].Name + ': ' + Request.Headers[I].Value + #13#10;
  FOut := FOut + #13#10;
  FHeadersLength := Length(FOut);
  FOut := FOut + Request.Body;
end;

function THttpBasicStream.SendRequest: LongInt;
var N: SizeInt;
begin
  while FSent < Length(FOut) do
  begin
    N := FSocket.Write(PAnsiChar(FOut) + FSent, Length(FOut) - FSent);
    if N < 0 then
    begin
      { A server that does not want what is sent says so, and closes. What it has said
        is worth more than that it has closed. }
      if (N = ERR_CONNECTION_RESET) and (FSent >= FHeadersLength) then
      begin
        FUploadError := N;
        Break;
      end;
      Exit(N);
    end;
    Inc(FSent, N);
  end;
  FOut := '';
  FSent := 0;
  Result := OK;
end;

{ looks whether the headers are complete in the buffer, and takes them }
function THttpBasicStream.ParseResponseHeaders: LongInt;
var Start, Finish: SizeInt;
begin
  Start := LocateStartOfStatusLine(PAnsiChar(FBuffer), Length(FBuffer));
  if Start > 0 then
  begin
    Finish := LocateEndOfHeaders(PAnsiChar(FBuffer), Length(FBuffer), Start - 1);
    if Finish = 0 then Exit(ERR_IO_PENDING);
    FHeaders := THttpResponseHeaders.FromText(Copy(FBuffer, 1, Finish));
    FSeenStatusLine := True;
    System.Delete(FBuffer, 1, Finish);
  end
  else
  begin
    { up to here it could still become one }
    if Length(FBuffer) < 8 then Exit(ERR_IO_PENDING);
    { HTTP/0.9 has no headers: an answer is just the page. Another server that is asked
      by mistake, such as one for mail, must not be taken for that; so only at the usual
      port. }
    if FSeenStatusLine or not FDefaultPort then Exit(ERR_INVALID_HTTP_RESPONSE);
    FHeaders := THttpResponseHeaders.FromRaw('HTTP/0.9 200 OK');
  end;
  { Two that are not the same: which would a proxy on the way have taken? }
  if not FHeaders.HasHeaderValue('Transfer-Encoding', 'chunked') and
    FHeaders.HeadersContainMultipleCopiesOfField('Content-Length') then
    Exit(ERR_RESPONSE_HEADERS_MULTIPLE_CONTENT_LENGTH);
  if FHeaders.HeadersContainMultipleCopiesOfField('Content-Disposition') then
    Exit(ERR_RESPONSE_HEADERS_MULTIPLE_CONTENT_DISPOSITION);
  if FHeaders.HeadersContainMultipleCopiesOfField('Location') then Exit(ERR_RESPONSE_HEADERS_MULTIPLE_LOCATION);
  Result := OK;
end;

procedure THttpBasicStream.CalculateResponseBodySize;
begin
  if (FHeaders.ResponseCode div 100 = 1) or (FHeaders.ResponseCode = 204) or (FHeaders.ResponseCode = 205) or
    (FHeaders.ResponseCode = 304) or (FMethod = 'HEAD') then FBodyLength := 0
  else if FHeaders.HasHeaderValue('Transfer-Encoding', 'chunked') and (FHeaders.Version >= HTTP_1_1) then
  begin
    FChunked := True;
    FDecoder.Init;
  end
  else FBodyLength := FHeaders.GetContentLength;
end;

function THttpBasicStream.ReadResponseHeaders(out Headers: THttpResponseHeaders): LongInt;
var
  Buffer: array[0..kReadSize - 1] of AnsiChar;
  N, Old: SizeInt;
begin
  while not FHasHeaders do
  begin
    Result := ERR_IO_PENDING;
    if FBuffer <> '' then Result := ParseResponseHeaders;
    if Result = OK then
    begin
      CalculateResponseBodySize;
      { 100 says to go on, and 103 what the page will need }
      if (FHeaders.ResponseCode div 100 = 1) and (FHeaders.ResponseCode <> 101) then
      begin
        FBodyLength := -1;
        Continue;
      end;
      if (FUploadError <> OK) and not (FHeaders.ResponseCode div 100 in [4, 5]) then Exit(FUploadError);
      FKeepAlive := FHeaders.IsKeepAlive;
      FHasHeaders := True;
      Break;
    end;
    if Result <> ERR_IO_PENDING then Exit;
    if Length(FBuffer) >= kMaxHeaderSize then Exit(ERR_RESPONSE_HEADERS_TOO_BIG);
    N := FSocket.Read(@Buffer, SizeOf(Buffer));
    if (N = 0) or (N = ERR_CONNECTION_CLOSED) then
    begin
      if FUploadError <> OK then Exit(FUploadError);
      if FBuffer = '' then
        if FReused then Exit(ERR_CONNECTION_CLOSED) else Exit(ERR_EMPTY_RESPONSE);
      if FCryptographic then Exit(ERR_RESPONSE_HEADERS_TRUNCATED);
      { some servers forget the empty line }
      if Pos(RawByteString(#10#10), FBuffer) = 0 then FBuffer := FBuffer + #10#10 else Exit(ERR_INVALID_HTTP_RESPONSE);
      Continue;
    end;
    if N < 0 then
      if (N <> ERR_IO_PENDING) and (FUploadError <> OK) then Exit(FUploadError) else Exit(N);
    Old := Length(FBuffer);
    SetLength(FBuffer, Old + N);
    Move(Buffer, FBuffer[Old + 1], N);
  end;
  Headers := FHeaders;
  Result := OK;
end;

function THttpBasicStream.IsResponseBodyComplete: Boolean;
begin
  if FChunked then Result := FDecoder.ReachedEof
  else Result := (FBodyLength >= 0) and (FBodyRead >= FBodyLength);
end;

function THttpBasicStream.ReadResponseBody(P: Pointer; Len: SizeInt): SizeInt;
begin
  repeat
    if FDone or IsResponseBodyComplete then
    begin
      FDone := True;
      Exit(0);
    end;
    { nothing is taken that does not belong to this answer }
    if not FChunked and (FBodyLength >= 0) and (Len > FBodyLength - FBodyRead) then Len := FBodyLength - FBodyRead;
    if FBufferAt < Length(FBuffer) then
    begin
      { what has come together with the headers }
      Result := Length(FBuffer) - FBufferAt;
      if Result > Len then Result := Len;
      Move(FBuffer[FBufferAt + 1], P^, Result);
      Inc(FBufferAt, Result);
      if FBufferAt = Length(FBuffer) then
      begin
        FBuffer := '';
        FBufferAt := 0;
      end;
    end
    else Result := FSocket.Read(P, Len);
    if (Result = 0) or (Result = ERR_CONNECTION_CLOSED) then
    begin
      FDone := True;
      FKeepAlive := False;
      { without a length, closing says that it is complete }
      if FChunked then Exit(ERR_INCOMPLETE_CHUNKED_ENCODING);
      if FBodyLength >= 0 then Exit(ERR_CONTENT_LENGTH_MISMATCH);
      Exit(0);
    end;
    if Result < 0 then
    begin
      if Result <> ERR_IO_PENDING then FKeepAlive := False;
      Exit;
    end;
    if FChunked then
    begin
      Result := FDecoder.FilterBuf(P, Result);
      if FDecoder.BytesAfterEof > 0 then FKeepAlive := False;
      if Result < 0 then
      begin
        FKeepAlive := False;
        Exit;
      end;
    end;
    Inc(FBodyRead, Result);
    { that was perhaps only the length of the next piece }
  until Result > 0;
end;

function THttpBasicStream.IsConnectionReused: Boolean;
begin
  Result := FReused;
end;

procedure THttpBasicStream.AddPoll(var List: TPollList);
begin
  FSocket.AddPoll(List);
end;

function THttpBasicStream.HasBuffered: Boolean;
begin
  Result := (FBufferAt < Length(FBuffer)) or FSocket.HasBuffered;
end;

function THttpBasicStream.Protocol: RawByteString;
begin
  if FHeaders.Version >= HTTP_1_1 then Result := 'http/1.1'
  else if FHeaders.Version = HTTP_1_0 then Result := 'http/1.0' else Result := 'http/0.9';
end;

function THttpBasicStream.CanReuseConnection: Boolean;
begin
  Result := FHasHeaders and FKeepAlive and IsResponseBodyComplete and (FBufferAt >= Length(FBuffer)) and
    (FUploadError = OK) and (FHeaders.ResponseCode <> 101) and FSocket.IsConnectedAndIdle;
end;

function THttpBasicStream.TakeBuffered: RawByteString;
begin
  Result := Copy(FBuffer, FBufferAt + 1, MaxInt);
  FBuffer := '';
  FBufferAt := 0;
end;

end.
