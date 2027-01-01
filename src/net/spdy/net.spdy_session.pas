{ net.spdy_session - HTTP/2 (RFC 9113): many questions and answers at once over one
  connection. Everything goes in frames, and each frame says to which question, called a
  stream, it belongs.
  Ported from net/spdy/spdy_session.cc, spdy_stream.cc, spdy_http_stream.cc and
  spdy_http_utils.cc, Chromium 150.0.7871.323. Copyright 2012 The Chromium Authors;
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  So that a fast sender does not drown a slow reader, each side says how many bytes the
  other may still send: for each stream, and for all together. That is the window, and
  WINDOW_UPDATE makes it larger again once something has been read.

  What is different here:
  - Frames are read and written here, where the original has QUICHE for that.
  - What is sent goes out in the order in which it was asked for. The priority of a
    stream is told to the server, which has the most to send. }
unit net.spdy_session;

{$mode delphi}{$H+}{$pointermath on}

interface

uses net.stream_socket, net.http_util, net.http_response_headers, net.http_stream, net.hpack;

type
  { how urgent something is }
  TRequestPriority = (THROTTLED, IDLE, LOWEST, LOW, MEDIUM, HIGHEST);

  TSpdySession = class;

  TSpdyStream = class(THttpStream)
  private
    { nil once the session is gone }
    FSession: TSpdySession;
    { 0 as long as nothing has been sent }
    FId: LongWord;
    FHeaders: TNameValues;
    FBody: RawByteString;
    FBodySent: SizeInt;
    FIsHead: Boolean;
    FResponse: THttpResponseHeaders;
    FHasResponse, FTrailers: Boolean;
    { we have sent all, and the server has }
    FLocalClosed, FRemoteClosed: Boolean;
    FError: LongInt;
    { what has come and has not been taken, from FDataAt on }
    FData: RawByteString;
    FDataAt, FDataLength: SizeInt;
    FSendWindow, FUnacked: Int64;
    FContentLength, FReceived: Int64;
    procedure Fail(Error: LongInt);
    procedure OnHeaders(const Headers: TNameValues; Fin: Boolean);
    procedure OnData(P: PByte; Len: SizeInt);
    procedure OnEnd;
  public
    destructor Destroy; override;
    function SendRequest: LongInt; override;
    function ReadResponseHeaders(out Headers: THttpResponseHeaders): LongInt; override;
    function ReadResponseBody(P: Pointer; Len: SizeInt): SizeInt; override;
    function IsConnectionReused: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function HasBuffered: Boolean; override;
    function Protocol: RawByteString; override;
  end;

  TSpdySession = class
  private
    FSocket: TStreamSocket;
    FEncoder: THpackEncoder;
    FDecoder: THpackDecoder;
    FStreams: array of TSpdyStream;
    { what has come and is no whole frame yet; and what is to be sent }
    FIn: RawByteString;
    FInLength: SizeInt;
    FHasUnread: Boolean;
    FOut: RawByteString;
    FOutAt: SizeInt;
    FNextId: LongWord;
    { headers that are not complete yet, and for which stream }
    FBlock: RawByteString;
    FBlockStream: LongWord;
    FBlockFin: Boolean;
    { what the server allows }
    FMaxConcurrent, FMaxFrameSize: LongInt;
    FInitialSendWindow: Int64;
    FSendWindow, FUnacked: Int64;
    FSettingsReceived: Boolean;
    { No new streams; and what was wrong if it is over }
    FGoingAway: Boolean;
    FError: LongInt;
    procedure AddFrame(Kind, Flags: Byte; Stream: LongWord; const Payload: RawByteString);
    procedure SendReset(Stream, Code: LongWord);
    procedure SendWindowUpdate(Stream: LongWord; Delta: Int64);
    procedure ResetStream(Stream: TSpdyStream; Error: LongInt);
    procedure Drain(Error: LongInt);
    function Find(Id: LongWord): TSpdyStream;
    function ProcessFrame(Kind, Flags: Byte; Id: LongWord; P: PByte; Len: SizeInt): LongInt;
    function ProcessSettings(P: PByte; Len: SizeInt): LongInt;
    function ProcessHeaders: LongInt;
    procedure SendBodies;
    procedure Flush;
    procedure Receive;
    function GetStreamsMade: LongInt;
  public
    { takes over Socket, which is connected and has agreed on h2 }
    constructor Create(Socket: TStreamSocket);
    destructor Destroy; override;
    { reads and writes as much as can be }
    procedure Step;
    { whether one more question may be asked }
    function CanCreateStream: Boolean;
    { whether it is of use for new questions at all }
    function IsAvailable: Boolean;
    { nobody uses it }
    function IsIdle: Boolean;
    function CreateStream(const Request: THttpRequestInfo; Priority: TRequestPriority): TSpdyStream;
    procedure AddPoll(var List: TPollList);
    { True if it has not read until nothing more was there: then no poll would tell of it }
    property HasUnread: Boolean read FHasUnread;
    property Error: LongInt read FError;
    property Socket: TStreamSocket read FSocket;
    { how many questions have been sent over it }
    property StreamsMade: LongInt read GetStreamsMade;
  end;

implementation

uses net.net_errors, net.url_util, base.strings.string_view, base.strings.string_number_conversions;

const
  { ---- frames ---- }
  kFrameData = 0;
  kFrameHeaders = 1;
  kFramePriority = 2;
  kFrameRstStream = 3;
  kFrameSettings = 4;
  kFramePushPromise = 5;
  kFramePing = 6;
  kFrameGoAway = 7;
  kFrameWindowUpdate = 8;
  kFrameContinuation = 9;
  kFrameHeaderSize = 9;

  kFlagEndStream = 1;
  kFlagAck = 1;
  kFlagEndHeaders = 4;
  kFlagPadded = 8;
  kFlagPriority = $20;

  { ---- settings ---- }
  SETTINGS_HEADER_TABLE_SIZE = 1;
  SETTINGS_ENABLE_PUSH = 2;
  SETTINGS_MAX_CONCURRENT_STREAMS = 3;
  SETTINGS_INITIAL_WINDOW_SIZE = 4;
  SETTINGS_MAX_FRAME_SIZE = 5;
  SETTINGS_MAX_HEADER_LIST_SIZE = 6;

  { ---- why a stream or a session ends ---- }
  ERROR_CODE_NO_ERROR = 0;
  ERROR_CODE_PROTOCOL_ERROR = 1;
  ERROR_CODE_FLOW_CONTROL_ERROR = 3;
  ERROR_CODE_STREAM_CLOSED = 5;
  ERROR_CODE_FRAME_SIZE_ERROR = 6;
  ERROR_CODE_REFUSED_STREAM = 7;
  ERROR_CODE_CANCEL = 8;
  ERROR_CODE_COMPRESSION_ERROR = 9;
  ERROR_CODE_INADEQUATE_SECURITY = 12;
  ERROR_CODE_HTTP_1_1_REQUIRED = 13;

  { ---- what we allow; the same as Chrome, so that no server takes us for a stranger ---- }
  kSpdySessionMaxRecvWindowSize = 15 * 1024 * 1024;
  kSpdyStreamMaxRecvWindowSize = 6 * 1024 * 1024;
  kSpdyMaxHeaderTableSize = 64 * 1024;
  kSpdyMaxHeaderListSize = 256 * 1024;
  { and what everybody may do before anything has been said }
  kDefaultInitialWindowSize = 65535;
  kDefaultInitialMaxFrameSize = 16384;
  kInitialMaxConcurrentStreams = 100;
  kMaxConcurrentStreamLimit = 256;
  kLastStreamId = $7FFFFFFF;
  { no more of a body is put into the output while there is still this much }
  kOutputLimit = 65536;
  { Answers to PING and SETTINGS cost us memory if the server does not read them. }
  kMaxQueued = 1024 * 1024;

  { what a client says first, which is no question in any other version of HTTP }
  kConnectionPreface: RawByteString = 'PRI * HTTP/2.0'#13#10#13#10'SM'#13#10#13#10;

function U32(P: PByte): LongWord;
begin
  Result := LongWord(P[0]) shl 24 or LongWord(P[1]) shl 16 or LongWord(P[2]) shl 8 or P[3];
end;

function BigEndian32(Value: LongWord): RawByteString;
begin
  Result := AnsiChar(Value shr 24) + AnsiChar(Value shr 16 and $FF) + AnsiChar(Value shr 8 and $FF) +
    AnsiChar(Value and $FF);
end;

function MapNetErrorToGoAwayStatus(Error: LongInt): LongWord;
begin
  case Error of
    OK: Result := ERROR_CODE_NO_ERROR;
    ERR_HTTP2_FLOW_CONTROL_ERROR: Result := ERROR_CODE_FLOW_CONTROL_ERROR;
    ERR_HTTP2_FRAME_SIZE_ERROR: Result := ERROR_CODE_FRAME_SIZE_ERROR;
    ERR_HTTP2_COMPRESSION_ERROR: Result := ERROR_CODE_COMPRESSION_ERROR;
    ERR_HTTP2_INADEQUATE_TRANSPORT_SECURITY: Result := ERROR_CODE_INADEQUATE_SECURITY;
    ERR_HTTP2_STREAM_CLOSED: Result := ERROR_CODE_STREAM_CLOSED;
    ERR_ABORTED: Result := ERROR_CODE_CANCEL;
  else
    Result := ERROR_CODE_PROTOCOL_ERROR;
  end;
end;

{ ---- TSpdyStream ---- }

destructor TSpdyStream.Destroy;
var I: LongInt;
begin
  if FSession <> nil then
  begin
    { the server need not go on }
    if (FId <> 0) and (FError = OK) and not (FLocalClosed and FRemoteClosed) then
      FSession.SendReset(FId, ERROR_CODE_CANCEL);
    { what nobody has read counts as read, or the window of all would stay smaller }
    if FDataLength > FDataAt then FSession.SendWindowUpdate(0, FDataLength - FDataAt);
    for I := 0 to High(FSession.FStreams) do
      if FSession.FStreams[I] = Self then
      begin
        System.Delete(FSession.FStreams, I, 1);
        Break;
      end;
  end;
  inherited;
end;

procedure TSpdyStream.Fail(Error: LongInt);
begin
  if FError = OK then FError := Error;
  FLocalClosed := True;
  FRemoteClosed := True;
end;

function TSpdyStream.SendRequest: LongInt;
var
  Block: RawByteString;
  First, Flags: Byte;
  Piece: RawByteString;
begin
  if FError <> OK then Exit(FError);
  if FId = 0 then
  begin
    FId := FSession.FNextId;
    Inc(FSession.FNextId, 2);
    FSendWindow := FSession.FInitialSendWindow;
    FLocalClosed := FBody = '';
    Block := FSession.FEncoder.Encode(FHeaders);
    { what does not fit in one frame goes on in the next }
    First := kFrameHeaders;
    repeat
      Piece := Copy(Block, 1, FSession.FMaxFrameSize);
      System.Delete(Block, 1, Length(Piece));
      Flags := 0;
      if Block = '' then Flags := kFlagEndHeaders;
      if (First = kFrameHeaders) and FLocalClosed then Flags := Flags or kFlagEndStream;
      FSession.AddFrame(First, Flags, FId, Piece);
      First := kFrameContinuation;
    until Block = '';
    FHeaders := nil;
  end;
  { The body follows as the windows allow. An answer may come before all is sent. }
  FSession.SendBodies;
  FSession.Flush;
  Result := FError;
end;

procedure TSpdyStream.OnHeaders(const Headers: TNameValues; Fin: Boolean);
var
  I, N, Status: LongInt;
  Rest: TNameValues;
  Text: RawByteString;
begin
  if FHasResponse then
  begin
    { more behind the content, which nobody needs }
    if FTrailers or not Fin then FSession.ResetStream(Self, ERR_HTTP2_PROTOCOL_ERROR);
    FTrailers := True;
    if Fin then OnEnd;
    Exit;
  end;
  Text := '';
  Rest := nil;
  SetLength(Rest, Length(Headers));
  N := 0;
  for I := 0 to High(Headers) do
    if Headers[I].Name = ':status' then Text := Headers[I].Value
    else if (Headers[I].Name <> '') and (Headers[I].Name[1] <> ':') then
    begin
      { a new line in it would be a header of its own if it were ever written down }
      if not IsValidHeaderName(Headers[I].Name) or not IsValidHeaderValue(Headers[I].Value) then
      begin
        FSession.ResetStream(Self, ERR_HTTP2_PROTOCOL_ERROR);
        Exit;
      end;
      Rest[N] := Headers[I];
      Inc(N);
    end;
  SetLength(Rest, N);
  if (Length(Text) <> 3) or not StringToInt(SV(Text), Status) then
  begin
    FSession.ResetStream(Self, ERR_HTTP2_PROTOCOL_ERROR);
    Exit;
  end;
  { only to say that it takes a while, or what the page will need }
  if (Status div 100 = 1) and not Fin then Exit;
  FResponse := THttpResponseHeaders.Build(HTTP_1_1, Text, Rest);
  if FResponse.HeadersContainMultipleCopiesOfField('location') then
  begin
    FSession.ResetStream(Self, ERR_RESPONSE_HEADERS_MULTIPLE_LOCATION);
    Exit;
  end;
  FHasResponse := True;
  FContentLength := -1;
  if not FIsHead and (Status <> 204) and (Status <> 304) then FContentLength := FResponse.GetContentLength;
  if Fin then OnEnd;
end;

procedure TSpdyStream.OnData(P: PByte; Len: SizeInt);
var Room: SizeInt;
begin
  if not FHasResponse or FTrailers then
  begin
    FSession.ResetStream(Self, ERR_HTTP2_PROTOCOL_ERROR);
    Exit;
  end;
  Inc(FReceived, Len);
  { more than there is room for in the window }
  if FDataLength - FDataAt + Len > kSpdyStreamMaxRecvWindowSize then
  begin
    FSession.ResetStream(Self, ERR_HTTP2_FLOW_CONTROL_ERROR);
    Exit;
  end;
  if FDataLength + Len > Length(FData) then
  begin
    { what has been taken makes room first }
    if FDataAt > 0 then
    begin
      Move(FData[FDataAt + 1], FData[1], FDataLength - FDataAt);
      Dec(FDataLength, FDataAt);
      FDataAt := 0;
    end;
    Room := Length(FData);
    while FDataLength + Len > Room do Room := 2 * Room + 16384;
    if Room > Length(FData) then SetLength(FData, Room);
  end;
  Move(P^, FData[FDataLength + 1], Len);
  Inc(FDataLength, Len);
end;

procedure TSpdyStream.OnEnd;
begin
  if not FHasResponse then
  begin
    FSession.ResetStream(Self, ERR_HTTP2_PROTOCOL_ERROR);
    Exit;
  end;
  FRemoteClosed := True;
  if (FContentLength >= 0) and (FReceived <> FContentLength) and (FError = OK) then
    FError := ERR_CONTENT_LENGTH_MISMATCH;
end;

function TSpdyStream.ReadResponseHeaders(out Headers: THttpResponseHeaders): LongInt;
begin
  if FHasResponse then
  begin
    Headers := FResponse;
    Exit(OK);
  end;
  if FError <> OK then Exit(FError);
  Result := ERR_IO_PENDING;
end;

function TSpdyStream.ReadResponseBody(P: Pointer; Len: SizeInt): SizeInt;
begin
  Result := FDataLength - FDataAt;
  if Result = 0 then
  begin
    if FError <> OK then Exit(FError);
    if FRemoteClosed then Exit(0);
    Exit(ERR_IO_PENDING);
  end;
  if Result > Len then Result := Len;
  Move(FData[FDataAt + 1], P^, Result);
  Inc(FDataAt, Result);
  if FDataAt = FDataLength then
  begin
    FDataAt := 0;
    FDataLength := 0;
  end;
  if FSession = nil then Exit;
  { the server may send so much more again; it is told in large pieces }
  FSession.SendWindowUpdate(0, Result);
  if not FRemoteClosed then
  begin
    Inc(FUnacked, Result);
    if FUnacked > kSpdyStreamMaxRecvWindowSize div 2 then
    begin
      FSession.SendWindowUpdate(FId, FUnacked);
      FUnacked := 0;
    end;
  end;
end;

function TSpdyStream.IsConnectionReused: Boolean;
begin
  Result := FId > 1;
end;

procedure TSpdyStream.AddPoll(var List: TPollList);
begin
  { the session does it for all }
end;

function TSpdyStream.HasBuffered: Boolean;
begin
  Result := FDataLength > FDataAt;
end;

function TSpdyStream.Protocol: RawByteString;
begin
  Result := 'h2';
end;

{ ---- TSpdySession ---- }

constructor TSpdySession.Create(Socket: TStreamSocket);

  function Setting(Id: Word; Value: LongWord): RawByteString;
  begin
    Result := AnsiChar(Id shr 8) + AnsiChar(Id and $FF) + BigEndian32(Value);
  end;

begin
  inherited Create;
  FHasUnread := True;
  FSocket := Socket;
  FEncoder.Init;
  FDecoder.Init;
  FNextId := 1;
  FMaxConcurrent := kInitialMaxConcurrentStreams;
  FMaxFrameSize := kDefaultInitialMaxFrameSize;
  FInitialSendWindow := kDefaultInitialWindowSize;
  FSendWindow := kDefaultInitialWindowSize;
  FOut := kConnectionPreface;
  AddFrame(kFrameSettings, 0, 0, Setting(SETTINGS_HEADER_TABLE_SIZE, kSpdyMaxHeaderTableSize) +
    Setting(SETTINGS_ENABLE_PUSH, 0) + Setting(SETTINGS_INITIAL_WINDOW_SIZE, kSpdyStreamMaxRecvWindowSize) +
    Setting(SETTINGS_MAX_HEADER_LIST_SIZE, kSpdyMaxHeaderListSize));
  { the server may use a larger table from when it has read that }
  FDecoder.ApplyHeaderTableSizeSetting(kSpdyMaxHeaderTableSize);
  AddFrame(kFrameWindowUpdate, 0, 0, BigEndian32(kSpdySessionMaxRecvWindowSize - kDefaultInitialWindowSize));
end;

destructor TSpdySession.Destroy;
begin
  if FError = OK then Drain(OK);
  while FStreams <> nil do
  begin
    FStreams[0].FSession := nil;
    FStreams[0].Fail(ERR_ABORTED);
    System.Delete(FStreams, 0, 1);
  end;
  FSocket.Free;
  inherited;
end;

procedure TSpdySession.AddFrame(Kind, Flags: Byte; Stream: LongWord; const Payload: RawByteString);
begin
  FOut := FOut + AnsiChar(Length(Payload) shr 16) + AnsiChar(Length(Payload) shr 8 and $FF) +
    AnsiChar(Length(Payload) and $FF) + AnsiChar(Kind) + AnsiChar(Flags) + BigEndian32(Stream) + Payload;
end;

procedure TSpdySession.SendReset(Stream, Code: LongWord);
begin
  if FError = OK then AddFrame(kFrameRstStream, 0, Stream, BigEndian32(Code));
end;

procedure TSpdySession.SendWindowUpdate(Stream: LongWord; Delta: Int64);
begin
  if FError <> OK then Exit;
  if Stream = 0 then
  begin
    Inc(FUnacked, Delta);
    if FUnacked <= kSpdySessionMaxRecvWindowSize div 2 then Exit;
    Delta := FUnacked;
    FUnacked := 0;
  end;
  AddFrame(kFrameWindowUpdate, 0, Stream, BigEndian32(Delta));
end;

procedure TSpdySession.ResetStream(Stream: TSpdyStream; Error: LongInt);
begin
  SendReset(Stream.FId, MapNetErrorToGoAwayStatus(Error));
  Stream.Fail(Error);
end;

{ It is over, for all streams. }
procedure TSpdySession.Drain(Error: LongInt);
var I: LongInt;
begin
  FHasUnread := False;
  if FError <> OK then Exit;
  if Error <> ERR_CONNECTION_CLOSED then
  begin
    { the server hears why; the 0 is the last of its streams that we have dealt with }
    AddFrame(kFrameGoAway, 0, 0, BigEndian32(0) + BigEndian32(MapNetErrorToGoAwayStatus(Error)));
    Flush;
  end;
  FGoingAway := True;
  if Error = OK then Error := ERR_CONNECTION_CLOSED;
  FError := Error;
  for I := 0 to High(FStreams) do
    if not FStreams[I].FRemoteClosed then FStreams[I].Fail(Error);
end;

function TSpdySession.Find(Id: LongWord): TSpdyStream;
var I: LongInt;
begin
  for I := 0 to High(FStreams) do
    if FStreams[I].FId = Id then Exit(FStreams[I]);
  Result := nil;
end;

function TSpdySession.ProcessSettings(P: PByte; Len: SizeInt): LongInt;
var
  Value: LongWord;
  Delta: Int64;
  I: LongInt;
begin
  Result := OK;
  while Len >= 6 do
  begin
    Value := U32(P + 2);
    case P[0] shl 8 or P[1] of
      SETTINGS_HEADER_TABLE_SIZE: FEncoder.ApplyHeaderTableSizeSetting(Value);
      SETTINGS_MAX_CONCURRENT_STREAMS:
        if Value > kMaxConcurrentStreamLimit then FMaxConcurrent := kMaxConcurrentStreamLimit
        else FMaxConcurrent := Value;
      SETTINGS_INITIAL_WINDOW_SIZE:
      begin
        if Value > High(LongInt) then Exit(ERR_HTTP2_FLOW_CONTROL_ERROR);
        { also for those that are on their way, which may make their windows less than
          nothing }
        Delta := Value - FInitialSendWindow;
        FInitialSendWindow := Value;
        for I := 0 to High(FStreams) do
          if FStreams[I].FId <> 0 then Inc(FStreams[I].FSendWindow, Delta);
      end;
      SETTINGS_MAX_FRAME_SIZE:
      begin
        if (Value < 16384) or (Value > $FFFFFF) then Exit(ERR_HTTP2_PROTOCOL_ERROR);
        { larger ones would only hold up the others }
      end;
    end;
    Inc(P, 6);
    Dec(Len, 6);
  end;
  AddFrame(kFrameSettings, kFlagAck, 0, '');
end;

function TSpdySession.ProcessHeaders: LongInt;
var
  Headers: TNameValues;
  Stream: TSpdyStream;
  Block: RawByteString;
  Id: LongWord;
begin
  Block := FBlock;
  FBlock := '';
  Id := FBlockStream;
  FBlockStream := 0;
  { also if nobody wants it any more: it changes the table that both sides have }
  if not FDecoder.Decode(Block, Headers) then Exit(ERR_HTTP2_COMPRESSION_ERROR);
  Stream := Find(Id);
  if (Stream <> nil) and not Stream.FRemoteClosed then Stream.OnHeaders(Headers, FBlockFin);
  Result := OK;
end;

function TSpdySession.ProcessFrame(Kind, Flags: Byte; Id: LongWord; P: PByte; Len: SizeInt): LongInt;
var
  Stream: TSpdyStream;
  Whole, Pad: SizeInt;
  Code, Last: LongWord;
  Delta: LongInt;
  Piece: RawByteString;
  I: LongInt;
begin
  Result := OK;
  { headers must not be interrupted by anything }
  if (FBlockStream <> 0) and ((Kind <> kFrameContinuation) or (Id <> FBlockStream)) then
    Exit(ERR_HTTP2_PROTOCOL_ERROR);
  { and settings come first }
  if not FSettingsReceived and ((Kind <> kFrameSettings) or (Flags and kFlagAck <> 0)) then
    Exit(ERR_HTTP2_PROTOCOL_ERROR);
  Whole := Len;
  Pad := 0;
  if (Kind in [kFrameData, kFrameHeaders]) and (Flags and kFlagPadded <> 0) then
  begin
    { something that means nothing, to hide how long it is }
    if Len < 1 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
    Pad := P^;
    Inc(P);
    Dec(Len);
    if Pad > Len then Exit(ERR_HTTP2_PROTOCOL_ERROR);
    Dec(Len, Pad);
  end;
  Stream := nil;
  if Id <> 0 then Stream := Find(Id);
  case Kind of
    kFrameData:
    begin
      if Id = 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if (Stream = nil) or Stream.FRemoteClosed then
      begin
        { It was sent before the server knew that nobody wants it any more. }
        SendWindowUpdate(0, Whole);
        Exit;
      end;
      SendWindowUpdate(0, Whole - Len);
      Inc(Stream.FUnacked, Whole - Len);
      if Len > 0 then Stream.OnData(P, Len);
      if (Flags and kFlagEndStream <> 0) and not Stream.FRemoteClosed then Stream.OnEnd;
    end;
    kFrameHeaders:
    begin
      if Id = 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if Flags and kFlagPriority <> 0 then
      begin
        if Len < 5 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
        Inc(P, 5);
        Dec(Len, 5);
      end;
      SetString(FBlock, PAnsiChar(P), Len);
      FBlockStream := Id;
      FBlockFin := Flags and kFlagEndStream <> 0;
      if Flags and kFlagEndHeaders <> 0 then Result := ProcessHeaders;
    end;
    kFrameContinuation:
    begin
      if FBlockStream = 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if Length(FBlock) + Len > kSpdyMaxHeaderListSize then Exit(ERR_HTTP2_COMPRESSION_ERROR);
      SetString(Piece, PAnsiChar(P), Len);
      FBlock := FBlock + Piece;
      if Flags and kFlagEndHeaders <> 0 then Result := ProcessHeaders;
    end;
    kFrameRstStream:
    begin
      if Id = 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if Len <> 4 then Exit(ERR_HTTP2_FRAME_SIZE_ERROR);
      if Stream = nil then Exit;
      Code := U32(P);
      { it has sent all, and only does not want the rest of what we send }
      if Stream.FRemoteClosed then Stream.FLocalClosed := True
      else if Code = ERROR_CODE_NO_ERROR then Stream.Fail(ERR_HTTP2_RST_STREAM_NO_ERROR_RECEIVED)
      else if Code = ERROR_CODE_REFUSED_STREAM then Stream.Fail(ERR_HTTP2_SERVER_REFUSED_STREAM)
      else if Code = ERROR_CODE_HTTP_1_1_REQUIRED then Exit(ERR_HTTP_1_1_REQUIRED)
      else Stream.Fail(ERR_HTTP2_PROTOCOL_ERROR);
    end;
    kFrameSettings:
    begin
      if Id <> 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if (Len mod 6 <> 0) or (Flags and kFlagAck <> 0) and (Len <> 0) then Exit(ERR_HTTP2_FRAME_SIZE_ERROR);
      FSettingsReceived := True;
      if Flags and kFlagAck = 0 then Result := ProcessSettings(P, Len);
    end;
    { we have said that we do not want any }
    kFramePushPromise: Exit(ERR_HTTP2_PROTOCOL_ERROR);
    kFramePing:
    begin
      if Id <> 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if Len <> 8 then Exit(ERR_HTTP2_FRAME_SIZE_ERROR);
      SetString(Piece, PAnsiChar(P), Len);
      if Flags and kFlagAck = 0 then AddFrame(kFramePing, kFlagAck, 0, Piece);
    end;
    kFrameGoAway:
    begin
      if Id <> 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      if Len < 8 then Exit(ERR_HTTP2_FRAME_SIZE_ERROR);
      Last := U32(P) and $7FFFFFFF;
      Code := U32(P + 4);
      FGoingAway := True;
      if Code = ERROR_CODE_HTTP_1_1_REQUIRED then Exit(ERR_HTTP_1_1_REQUIRED);
      { those behind the last that it has seen can be asked again elsewhere }
      for I := 0 to High(FStreams) do
        if (FStreams[I].FId > Last) or (FStreams[I].FId = 0) then
          if Code = ERROR_CODE_NO_ERROR then FStreams[I].Fail(ERR_HTTP2_SERVER_REFUSED_STREAM)
          else FStreams[I].Fail(ERR_HTTP2_PROTOCOL_ERROR);
    end;
    kFrameWindowUpdate:
    begin
      if Len <> 4 then Exit(ERR_HTTP2_FRAME_SIZE_ERROR);
      Delta := U32(P) and $7FFFFFFF;
      if Id = 0 then
      begin
        if Delta = 0 then Exit(ERR_HTTP2_PROTOCOL_ERROR);
        Inc(FSendWindow, Delta);
        if FSendWindow > High(LongInt) then Exit(ERR_HTTP2_PROTOCOL_ERROR);
      end
      else if Stream <> nil then
      begin
        Inc(Stream.FSendWindow, Delta);
        if (Delta = 0) or (Stream.FSendWindow > High(LongInt)) then
          ResetStream(Stream, ERR_HTTP2_FLOW_CONTROL_ERROR);
      end;
    end;
    { priorities are for servers, and what we don't know we pass over }
  end;
end;

{ puts as much of the bodies into the output as the windows allow }
procedure TSpdySession.SendBodies;
var
  I: LongInt;
  N: Int64;
  Stream: TSpdyStream;
  Flags: Byte;
begin
  for I := 0 to High(FStreams) do
  begin
    Stream := FStreams[I];
    while (Stream.FId <> 0) and not Stream.FLocalClosed and (Length(FOut) - FOutAt < kOutputLimit) do
    begin
      N := Length(Stream.FBody) - Stream.FBodySent;
      if N > FMaxFrameSize then N := FMaxFrameSize;
      if N > FSendWindow then N := FSendWindow;
      if N > Stream.FSendWindow then N := Stream.FSendWindow;
      if N <= 0 then Break;
      Dec(FSendWindow, N);
      Dec(Stream.FSendWindow, N);
      Flags := 0;
      if Stream.FBodySent + N = Length(Stream.FBody) then Flags := kFlagEndStream;
      AddFrame(kFrameData, Flags, Stream.FId, Copy(Stream.FBody, Stream.FBodySent + 1, N));
      Inc(Stream.FBodySent, N);
      if Flags <> 0 then
      begin
        Stream.FLocalClosed := True;
        Stream.FBody := '';
      end;
    end;
  end;
end;

procedure TSpdySession.Flush;
var N: SizeInt;
begin
  while (FOutAt < Length(FOut)) and (FError = OK) do
  begin
    N := FSocket.Write(PAnsiChar(FOut) + FOutAt, Length(FOut) - FOutAt);
    if N = ERR_IO_PENDING then
    begin
      if Length(FOut) - FOutAt > kMaxQueued then Drain(ERR_CONNECTION_CLOSED);
      Exit;
    end;
    if N < 0 then
    begin
      Drain(ERR_CONNECTION_CLOSED);
      Exit;
    end;
    Inc(FOutAt, N);
  end;
  FOut := '';
  FOutAt := 0;
end;

procedure TSpdySession.Receive;
const
  kReadBufferSize = 32768;
  { then the others have a turn }
  kYieldAfterBytesRead = 512 * 1024;
var
  Buffer: array[0..kReadBufferSize - 1] of Byte;
  N, At, Len, Total: SizeInt;
  P: PByte;
  Error: LongInt;
begin
  Total := 0;
  FHasUnread := True;
  while (FError = OK) and (Total < kYieldAfterBytesRead) do
  begin
    N := FSocket.Read(@Buffer, SizeOf(Buffer));
    if N = ERR_IO_PENDING then
    begin
      FHasUnread := False;
      Exit;
    end;
    if N <= 0 then
    begin
      { what the reason was is of interest only if somebody is waiting }
      if N = 0 then N := ERR_CONNECTION_CLOSED;
      if N = ERR_CONNECTION_CLOSED then Drain(N)
      else
      begin
        FOut := '';
        FOutAt := 0;
        Drain(N);
      end;
      Exit;
    end;
    Inc(Total, N);
    if FInLength + N > Length(FIn) then SetLength(FIn, 2 * (FInLength + N));
    Move(Buffer, FIn[FInLength + 1], N);
    Inc(FInLength, N);
    At := 0;
    while (FInLength - At >= kFrameHeaderSize) and (FError = OK) do
    begin
      P := PByte(PAnsiChar(FIn)) + At;
      Len := LongInt(P[0]) shl 16 or LongInt(P[1]) shl 8 or P[2];
      { we have not allowed larger ones }
      if Len > kDefaultInitialMaxFrameSize then
      begin
        Drain(ERR_HTTP2_FRAME_SIZE_ERROR);
        Exit;
      end;
      if FInLength - At < kFrameHeaderSize + Len then Break;
      Error := ProcessFrame(P[3], P[4], U32(P + 5) and $7FFFFFFF, P + kFrameHeaderSize, Len);
      if Error <> OK then
      begin
        Drain(Error);
        Exit;
      end;
      Inc(At, kFrameHeaderSize + Len);
    end;
    if At > 0 then
    begin
      Dec(FInLength, At);
      if FInLength > 0 then Move(FIn[At + 1], FIn[1], FInLength);
    end;
  end;
end;

procedure TSpdySession.Step;
begin
  if FError <> OK then Exit;
  Receive;
  SendBodies;
  Flush;
end;

function TSpdySession.IsAvailable: Boolean;
begin
  Result := (FError = OK) and not FGoingAway and (FNextId < kLastStreamId);
end;

{ the client's streams have the odd numbers }
function TSpdySession.GetStreamsMade: LongInt;
begin
  Result := FNextId div 2;
end;

function TSpdySession.CanCreateStream: Boolean;
var I, Active: LongInt;
begin
  Active := 0;
  for I := 0 to High(FStreams) do
    if not (FStreams[I].FRemoteClosed and FStreams[I].FLocalClosed) then Inc(Active);
  Result := IsAvailable and (Active < FMaxConcurrent);
end;

function TSpdySession.IsIdle: Boolean;
begin
  Result := FStreams = nil;
end;

function TSpdySession.CreateStream(const Request: THttpRequestInfo; Priority: TRequestPriority): TSpdyStream;
const
  { RFC 9218: 0 is the most urgent }
  kUrgency: array[TRequestPriority] of AnsiChar = ('5', '4', '3', '2', '1', '0');
var
  Stream: TSpdyStream;
  I, N: SizeInt;
  Name, Number: RawByteString;
  HasPriority: Boolean;

  procedure Add(const Name, Value: RawByteString);
  begin
    Stream.FHeaders[N].Name := Name;
    Stream.FHeaders[N].Value := Value;
    Inc(N);
  end;

begin
  Stream := TSpdyStream.Create;
  Stream.FSession := Self;
  Stream.FBody := Request.Body;
  Stream.FIsHead := Request.Method = 'HEAD';
  SetLength(Stream.FHeaders, Length(Request.Headers) + 6);
  N := 0;
  Add(':method', Request.Method);
  Add(':authority', GetHostAndOptionalPort(Request.Url));
  Add(':scheme', Request.Url.Scheme);
  Add(':path', Request.Url.PathForRequest);
  if (Request.Body <> '') or (Request.Method = 'POST') or (Request.Method = 'PUT') then
  begin
    Str(Length(Request.Body), Number);
    Add('content-length', Number);
  end;
  HasPriority := False;
  for I := 0 to High(Request.Headers) do
  begin
    Name := LowerCase(Request.Headers[I].Name);
    { those that are for one connection, which here serves many }
    if (Name = '') or (Name[1] = ':') or (Name = 'connection') or (Name = 'proxy-connection') or
      (Name = 'transfer-encoding') or (Name = 'host') or (Name = 'keep-alive') or (Name = 'upgrade') then Continue;
    if Name = 'priority' then HasPriority := True;
    Add(Name, Request.Headers[I].Value);
  end;
  if not HasPriority and (Priority <> LOWEST) then Add('priority', 'u=' + kUrgency[Priority]);
  SetLength(Stream.FHeaders, N);
  System.Insert(Stream, FStreams, MaxInt);
  Result := Stream;
end;

procedure TSpdySession.AddPoll(var List: TPollList);
begin
  if FError = OK then FSocket.AddPoll(List);
end;

end.
