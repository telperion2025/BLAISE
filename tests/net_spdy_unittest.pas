{ net_spdy_unittest - HTTP/2: how headers are packed, and streams over one connection.
  The examples of RFC 7541 are those of QUICHE's hpack_decoder_test.cc, Chromium
  150.0.7871.323; the names are the original's. Copyright 2014 The Chromium Authors.
  The tests of the session are ours, after what spdy_session_unittest.cc and
  spdy_network_transaction_unittest.cc look at. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit net_spdy_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, url.gurl, net.stream_socket, net.ip_address, net.http_util,
  net.http_response_headers, net.http_stream, net.hpack, net.spdy_session, net.net_errors, blaise.testing;

{$I hpack_data.inc}

function FromHex(const Hex: RawByteString): RawByteString;
var I: SizeInt;
begin
  SetLength(Result, Length(Hex) div 2);
  for I := 1 to Length(Result) do Result[I] := AnsiChar(StrToInt('$' + Copy(Hex, 2 * I - 1, 2)));
end;

function ToHex(const S: RawByteString): RawByteString;
var I: SizeInt;
begin
  Result := '';
  for I := 1 to Length(S) do Result := Result + RawByteString(LowerCase(IntToHex(Ord(S[I]), 2)));
end;

{ each as 'name: value' and an end of line }
function Shown(const Headers: TNameValues): RawByteString;
var I: LongInt;
begin
  Result := '';
  for I := 0 to High(Headers) do Result := Result + Headers[I].Name + ': ' + Headers[I].Value + #10;
end;

{ the other way }
function Headers(const Lines: RawByteString): TNameValues;
var
  Rest, Line: RawByteString;
  Colon: SizeInt;
begin
  Result := nil;
  Rest := Lines;
  while Rest <> '' do
  begin
    Line := Copy(Rest, 1, Pos(#10, Rest) - 1);
    Delete(Rest, 1, Length(Line) + 1);
    Colon := Pos(': ', Line);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)].Name := Copy(Line, 1, Colon - 1);
    Result[High(Result)].Value := Copy(Line, Colon + 2, MaxInt);
  end;
end;

{ ---- HPACK ---- }

procedure Examples(Rows: PRawByteString; Count: LongInt; TableSize: SizeInt; Huffman, Same: Boolean);
var
  Decoder: THpackDecoder;
  Encoder: THpackEncoder;
  Got: TNameValues;
  Block: RawByteString;
  I: LongInt;
begin
  Decoder.Init;
  Encoder.Init;
  Encoder.PlainText := not Huffman;
  if TableSize <> kDefaultHeaderTableSizeSetting then
  begin
    { the block must say so first }
    Decoder.ApplyHeaderTableSizeSetting(TableSize);
    Encoder.ApplyHeaderTableSizeSetting(TableSize);
  end;
  for I := 0 to Count - 1 do
  begin
    Block := FromHex(Rows[3 * I]);
    if (I = 0) and (TableSize = 256) then Block := #$3F#$E1#$01 + Block;
    EXPECT_TRUE(Decoder.Decode(Block, Got), 'block ' + IntToStr(I));
    EXPECT_EQ(Rows[3 * I + 1], Shown(Got));
    EXPECT_EQ(Rows[3 * I + 2], IntToStr(Decoder.Table.Size));
    { we need not choose the same way to write it, but both must understand it }
    if Same then EXPECT_EQ(Rows[3 * I], ToHex(Encoder.Encode(Got)), 'encoded');
  end;
end;

procedure C3;
begin
  Examples(@C3_RequestExamples, Length(C3_RequestExamples), 4096, False, True);
end;

procedure C4;
begin
  Examples(@C4_RequestExamplesWithHuffmanEncoding, Length(C4_RequestExamplesWithHuffmanEncoding), 4096, True, True);
end;

procedure C5;
begin
  Examples(@C5_ResponseExamples, Length(C5_ResponseExamples), 256, False, False);
end;

procedure C6;
begin
  Examples(@C6_ResponseExamplesWithHuffmanEncoding, Length(C6_ResponseExamplesWithHuffmanEncoding), 256, True, False);
end;

{ what one side writes, the other reads, while tables grow and shrink }
procedure RoundTrip;
var
  Decoder: THpackDecoder;
  Encoder: THpackEncoder;
  Sent, Got: TNameValues;
  Round, I: LongInt;
begin
  Decoder.Init;
  Encoder.Init;
  RandSeed := 7;
  for Round := 1 to 200 do
  begin
    SetLength(Sent, Random(12));
    for I := 0 to High(Sent) do
    begin
      Sent[I].Name := 'x-' + IntToStr(Random(40));
      Sent[I].Value := StringOfChar(AnsiChar(33 + Random(90)), Random(150)) + IntToStr(Random(3));
    end;
    if Round = 50 then Encoder.ApplyHeaderTableSizeSetting(100);
    if Round = 90 then Encoder.ApplyHeaderTableSizeSetting(4096);
    EXPECT_TRUE(Decoder.Decode(Encoder.Encode(Sent), Got));
    EXPECT_EQ(Shown(Sent), Shown(Got));
  end;
end;

procedure HuffmanAll;
var
  All, Packed_, Back: RawByteString;
  I: LongInt;
begin
  SetLength(All, 256);
  for I := 0 to 255 do All[I + 1] := AnsiChar(I);
  Packed_ := HuffmanEncode(All);
  EXPECT_TRUE(HuffmanDecode(PByte(PAnsiChar(Packed_)), Length(Packed_), Back));
  EXPECT_EQ(All, Back);
  { the filling must be ones, and less than a byte of them }
  Packed_ := #$00;
  EXPECT_FALSE(HuffmanDecode(PByte(PAnsiChar(Packed_)), 1, Back), 'zeros behind the end');
  Packed_ := #$1F#$FF;
  EXPECT_FALSE(HuffmanDecode(PByte(PAnsiChar(Packed_)), 2, Back), 'too many ones');
end;

procedure BadBlocks;
const
  kBad: array[0..6] of RawByteString = (
    { number 0; one that is not there; a number without end; a number that is too large }
    '80', 'be', '7fffffffffffffffffff', 'ffffffffff7f',
    { less than its length says; a larger table than allowed; and its size in the middle }
    '000361', '3fe2ff7f', '8220');
var
  Decoder: THpackDecoder;
  Got: TNameValues;
  I: LongInt;
begin
  for I := 0 to High(kBad) do
  begin
    Decoder.Init;
    EXPECT_FALSE(Decoder.Decode(FromHex(kBad[I]), Got), kBad[I]);
  end;
end;

{ ---- sessions ---- }

type
  { The other side is the test: it reads what was written, and says what comes. }
  TTestSocket = class(TStreamSocket)
    Written, Coming: RawByteString;
    Closed, Freed: Boolean;
    { how much it takes at once }
    Room: SizeInt;
    function Connect: LongInt; override;
    function Read(P: Pointer; Len: SizeInt): SizeInt; override;
    function Write(P: Pointer; Len: SizeInt): SizeInt; override;
    procedure Disconnect; override;
    function IsConnectedAndIdle: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function PeerAddress: TIPAddress; override;
    { The frames written since the last time, as 'KIND stream flags length', and what is in them
      if that is short. Headers are shown with their names. }
    function Frames: RawByteString;
  private
    FDecoder: THpackDecoder;
    FPrefaceSeen: Boolean;
  end;

function TTestSocket.Connect: LongInt;
begin
  Result := OK;
end;

function TTestSocket.Read(P: Pointer; Len: SizeInt): SizeInt;
begin
  if Coming = '' then
    if Closed then Exit(0) else Exit(ERR_IO_PENDING);
  Result := Length(Coming);
  if Result > Len then Result := Len;
  Move(Coming[1], P^, Result);
  Delete(Coming, 1, Result);
end;

function TTestSocket.Write(P: Pointer; Len: SizeInt): SizeInt;
var S: RawByteString;
begin
  if Len > Room then Len := Room;
  if Len = 0 then Exit(ERR_IO_PENDING);
  SetString(S, PAnsiChar(P), Len);
  Written := Written + S;
  Dec(Room, Len);
  Result := Len;
end;

procedure TTestSocket.Disconnect;
begin
  Closed := True;
end;

function TTestSocket.IsConnectedAndIdle: Boolean;
begin
  Result := not Closed;
end;

procedure TTestSocket.AddPoll(var List: TPollList);
begin
end;

function TTestSocket.PeerAddress: TIPAddress;
begin
  Result := Default(TIPAddress);
end;

function TTestSocket.Frames: RawByteString;
const
  kNames: array[0..9] of RawByteString = ('DATA', 'HEADERS', 'PRIORITY', 'RST_STREAM', 'SETTINGS', 'PUSH_PROMISE',
    'PING', 'GOAWAY', 'WINDOW_UPDATE', 'CONTINUATION');
  kPreface: RawByteString = 'PRI * HTTP/2.0'#13#10#13#10'SM'#13#10#13#10;
var
  Len: SizeInt;
  Payload: RawByteString;
  List: TNameValues;
begin
  Result := '';
  if not FPrefaceSeen then
  begin
    FPrefaceSeen := True;
    FDecoder.Init;
    FDecoder.ApplyHeaderTableSizeSetting(4096);
    EXPECT_EQ(kPreface, Copy(Written, 1, Length(kPreface)));
    Delete(Written, 1, Length(kPreface));
  end;
  while Length(Written) >= 9 do
  begin
    Len := Ord(Written[1]) shl 16 + Ord(Written[2]) shl 8 + Ord(Written[3]);
    Payload := Copy(Written, 10, Len);
    Result := Result + kNames[Ord(Written[4])] + ' ' + IntToStr(Ord(Written[8]) shl 8 + Ord(Written[9])) + ' ' +
      IntToStr(Ord(Written[5]));
    if Written[4] = #1 then
    begin
      EXPECT_TRUE(FDecoder.Decode(Payload, List));
      Result := Result + #10 + Shown(List);
    end
    else if Len > 40 then Result := Result + ' ' + IntToStr(Len) + ' bytes'#10
    else Result := Result + ' ' + ToHex(Payload) + #10;
    Delete(Written, 1, 9 + Len);
  end;
end;

function Frame(Kind, Flags: Byte; Stream: LongInt; const Payload: RawByteString): RawByteString;
begin
  Result := AnsiChar(Length(Payload) shr 16) + AnsiChar(Length(Payload) shr 8 and $FF) +
    AnsiChar(Length(Payload) and $FF) + AnsiChar(Kind) + AnsiChar(Flags) + #0#0 + AnsiChar(Stream shr 8) +
    AnsiChar(Stream and $FF) + Payload;
end;

function Request(const Method, Url: RawByteString; const Body: RawByteString = ''): THttpRequestInfo;
begin
  Result := Default(THttpRequestInfo);
  Result.Method := Method;
  Result.Url := TGURL.Create(SV(Url));
  Result.Body := Body;
  Result.SetHeader('User-Agent', 'test');
end;

const
  kSettings = 4;
  kHeaders = 1;

type
  { a session that has said its first words, and heard those of the server }
  TFixture = record
    Socket: TTestSocket;
    Session: TSpdySession;
    { as the server }
    Encoder: THpackEncoder;
    procedure Start(const Settings: RawByteString = '');
    procedure Give(const Bytes: RawByteString);
    procedure Answer(Stream: LongInt; const Lines: RawByteString; Fin: Boolean = False);
  end;

procedure TFixture.Start(const Settings: RawByteString);
begin
  Socket := TTestSocket.Create;
  Socket.Room := MaxInt;
  Session := TSpdySession.Create(Socket);
  Encoder.Init;
  Session.Step;
  EXPECT_EQ('SETTINGS 0 0 000100010000000200000000000400600000000600040000'#10 +
    'WINDOW_UPDATE 0 0 00ef0001'#10, Socket.Frames);
  Give(Frame(kSettings, 0, 0, FromHex(Settings)));
  EXPECT_EQ('SETTINGS 0 1 '#10, Socket.Frames);
end;

procedure TFixture.Give(const Bytes: RawByteString);
begin
  Socket.Coming := Socket.Coming + Bytes;
  Session.Step;
end;

procedure TFixture.Answer(Stream: LongInt; const Lines: RawByteString; Fin: Boolean);
begin
  Give(Frame(kHeaders, 4 + Ord(Fin), Stream, Encoder.Encode(Headers(Lines))));
end;

{ all that has come of the content, and how it ended }
function ReadAll(Stream: THttpStream; out Last: SizeInt): RawByteString;
var
  Buffer: array[0..4095] of AnsiChar;
  Piece: RawByteString;
begin
  Result := '';
  repeat
    Last := Stream.ReadResponseBody(@Buffer, SizeOf(Buffer));
    if Last > 0 then
    begin
      SetString(Piece, PAnsiChar(@Buffer), Last);
      Result := Result + Piece;
    end;
  until Last <= 0;
end;

procedure Get;
var
  F: TFixture;
  Stream: TSpdyStream;
  Answer: THttpResponseHeaders;
  Last: SizeInt;
begin
  F.Start;
  Stream := F.Session.CreateStream(Request('GET', 'https://www.example.org/a?b#c'), HIGHEST);
  EXPECT_EQ(OK, Stream.SendRequest);
  EXPECT_EQ('HEADERS 1 5'#10':method: GET'#10':authority: www.example.org'#10':scheme: https'#10':path: /a?b'#10 +
    'user-agent: test'#10'priority: u=0'#10, F.Socket.Frames);
  EXPECT_EQ(ERR_IO_PENDING, Stream.ReadResponseHeaders(Answer));
  { "it takes a while" is no answer }
  F.Answer(1, ':status: 103'#10'link: x'#10);
  EXPECT_EQ(ERR_IO_PENDING, Stream.ReadResponseHeaders(Answer));
  F.Answer(1, ':status: 200'#10'content-type: text/plain'#10);
  EXPECT_EQ(OK, Stream.ReadResponseHeaders(Answer));
  EXPECT_EQ(200, Answer.ResponseCode);
  EXPECT_EQ('text/plain', Answer.FirstValue('Content-Type'));
  EXPECT_EQ('', ReadAll(Stream, Last));
  EXPECT_EQ(ERR_IO_PENDING, Last);
  { with three bytes of padding }
  F.Give(Frame(0, 8, 1, #3'hello'#0#0#0) + Frame(0, 1, 1, ' there'));
  EXPECT_EQ('hello there', ReadAll(Stream, Last));
  EXPECT_EQ(0, Last);
  Stream.Free;
  EXPECT_TRUE(F.Session.IsIdle);
  EXPECT_TRUE(F.Session.IsAvailable);
  F.Session.Step;
  EXPECT_EQ('', F.Socket.Frames);
  F.Session.Free;
end;

procedure TwoAtOnce;
var
  F: TFixture;
  A, B: TSpdyStream;
  Last: SizeInt;
begin
  { one at a time, says the server }
  F.Start('000300000002');
  A := F.Session.CreateStream(Request('GET', 'https://www.example.org/1'), MEDIUM);
  EXPECT_TRUE(F.Session.CanCreateStream);
  B := F.Session.CreateStream(Request('GET', 'https://www.example.org/2'), MEDIUM);
  EXPECT_FALSE(F.Session.CanCreateStream);
  A.SendRequest;
  B.SendRequest;
  EXPECT_FALSE(A.IsConnectionReused);
  EXPECT_TRUE(B.IsConnectionReused);
  F.Answer(3, ':status: 200'#10);
  F.Answer(1, ':status: 200'#10);
  F.Give(Frame(0, 0, 3, 'b1') + Frame(0, 1, 1, 'a') + Frame(0, 1, 3, 'b2'));
  EXPECT_EQ('a', ReadAll(A, Last));
  EXPECT_EQ('b1b2', ReadAll(B, Last));
  EXPECT_TRUE(F.Session.CanCreateStream);
  A.Free;
  B.Free;
  F.Session.Free;
end;

procedure PostWithWindow;
var
  F: TFixture;
  Stream: TSpdyStream;
  Answer: THttpResponseHeaders;
begin
  { a window of ten bytes for each stream }
  F.Start('00040000000a');
  Stream := F.Session.CreateStream(Request('POST', 'https://www.example.org/', '0123456789abcdef'), LOWEST);
  Stream.SendRequest;
  EXPECT_EQ('HEADERS 1 4'#10':method: POST'#10':authority: www.example.org'#10':scheme: https'#10':path: /'#10 +
    'content-length: 16'#10'user-agent: test'#10'DATA 1 0 30313233343536373839'#10, F.Socket.Frames);
  F.Give(Frame(8, 0, 1, #0#0#0#2));
  EXPECT_EQ('DATA 1 0 6162'#10, F.Socket.Frames);
  { a smaller window for all: now less than nothing is left }
  F.Give(Frame(kSettings, 0, 0, FromHex('000400000007')) + Frame(8, 0, 1, #0#0#0#3));
  EXPECT_EQ('SETTINGS 0 1 '#10, F.Socket.Frames);
  F.Give(Frame(8, 0, 1, #0#0#0#9));
  EXPECT_EQ('DATA 1 1 63646566'#10, F.Socket.Frames);
  F.Answer(1, ':status: 204'#10, True);
  EXPECT_EQ(OK, Stream.ReadResponseHeaders(Answer));
  EXPECT_EQ(204, Answer.ResponseCode);
  Stream.Free;
  F.Session.Free;
end;

procedure WindowIsOpenedAgain;
var
  F: TFixture;
  Stream: TSpdyStream;
  Answer: THttpResponseHeaders;
  Last: SizeInt;
  I: LongInt;
begin
  F.Start;
  Stream := F.Session.CreateStream(Request('GET', 'https://www.example.org/'), LOWEST);
  Stream.SendRequest;
  F.Socket.Frames;
  F.Answer(1, ':status: 200'#10);
  EXPECT_EQ(OK, Stream.ReadResponseHeaders(Answer));
  for I := 1 to 193 do F.Give(Frame(0, 0, 1, StringOfChar('x', 16384)));
  EXPECT_EQ('', F.Socket.Frames, 'nothing before somebody has read it');
  EXPECT_EQ(193 * 16384, Length(ReadAll(Stream, Last)));
  F.Session.Step;
  EXPECT_EQ('WINDOW_UPDATE 1 0 00301000'#10, F.Socket.Frames);
  Stream.Free;
  F.Session.Step;
  EXPECT_EQ('RST_STREAM 1 0 00000008'#10, F.Socket.Frames);
  F.Session.Free;
end;

procedure Resets;
var
  F: TFixture;
  Answer: THttpResponseHeaders;

  function Code(const Payload: RawByteString): LongInt;
  var Stream: TSpdyStream;
  begin
    Stream := F.Session.CreateStream(Request('GET', 'https://www.example.org/'), LOWEST);
    Stream.SendRequest;
    F.Give(Frame(3, 0, 2 * F.Session.StreamsMade - 1, Payload));
    Result := Stream.ReadResponseHeaders(Answer);
    Stream.Free;
  end;

begin
  F.Start;
  EXPECT_EQ(ERR_HTTP2_RST_STREAM_NO_ERROR_RECEIVED, Code(#0#0#0#0));
  EXPECT_EQ(ERR_HTTP2_SERVER_REFUSED_STREAM, Code(#0#0#0#7));
  EXPECT_EQ(ERR_HTTP2_PROTOCOL_ERROR, Code(#0#0#0#2));
  EXPECT_TRUE(F.Session.IsAvailable);
  EXPECT_EQ(ERR_HTTP_1_1_REQUIRED, Code(#0#0#0#13));
  EXPECT_FALSE(F.Session.IsAvailable);
  F.Session.Free;
end;

procedure GoAway;
var
  F: TFixture;
  A, B: TSpdyStream;
  Answer: THttpResponseHeaders;
begin
  F.Start;
  A := F.Session.CreateStream(Request('GET', 'https://www.example.org/1'), LOWEST);
  B := F.Session.CreateStream(Request('GET', 'https://www.example.org/2'), LOWEST);
  A.SendRequest;
  B.SendRequest;
  { it has seen the first only }
  F.Give(Frame(7, 0, 0, #0#0#0#1#0#0#0#0));
  EXPECT_FALSE(F.Session.IsAvailable);
  EXPECT_EQ(ERR_HTTP2_SERVER_REFUSED_STREAM, B.ReadResponseHeaders(Answer));
  EXPECT_EQ(ERR_IO_PENDING, A.ReadResponseHeaders(Answer));
  F.Answer(1, ':status: 200'#10, True);
  EXPECT_EQ(OK, A.ReadResponseHeaders(Answer));
  A.Free;
  B.Free;
  F.Session.Free;
end;

procedure WrongFrames;

  procedure Expect(Error: LongInt; const Bytes: RawByteString);
  var F: TFixture;
  begin
    F.Start;
    F.Give(Bytes);
    EXPECT_EQ(Error, F.Session.Error);
    F.Session.Free;
  end;

begin
  Expect(ERR_HTTP2_PROTOCOL_ERROR, Frame(0, 0, 0, 'x'));
  Expect(ERR_HTTP2_PROTOCOL_ERROR, Frame(5, 4, 1, #0#0#0#2));
  Expect(ERR_HTTP2_PROTOCOL_ERROR, Frame(0, 8, 1, #9'x'));
  Expect(ERR_HTTP2_FRAME_SIZE_ERROR, Frame(6, 0, 0, 'short'));
  Expect(ERR_HTTP2_FRAME_SIZE_ERROR, #0#$40#1#0#0#0#0#0#1);
  Expect(ERR_HTTP2_COMPRESSION_ERROR, Frame(1, 4, 1, #$80));
  { something between two parts of headers }
  Expect(ERR_HTTP2_PROTOCOL_ERROR, Frame(1, 0, 1, #$88) + Frame(6, 0, 0, '12345678'));
  Expect(ERR_HTTP2_FLOW_CONTROL_ERROR, Frame(4, 0, 0, #0#4#$80#0#0#0));
  { and one that we do not know is passed over }
  Expect(OK, Frame(77, 0, 5, 'whatever'));
end;

procedure WrongAnswers;
var F: TFixture;

  function Code(const Lines: RawByteString; const Data: RawByteString = ''): LongInt;
  var
    Stream: TSpdyStream;
    Answer: THttpResponseHeaders;
    Last: SizeInt;
  begin
    Stream := F.Session.CreateStream(Request('GET', 'https://www.example.org/'), LOWEST);
    Stream.SendRequest;
    F.Answer(2 * F.Session.StreamsMade - 1, Lines);
    F.Give(Frame(0, 1, 2 * F.Session.StreamsMade - 1, Data));
    Result := Stream.ReadResponseHeaders(Answer);
    if Result = OK then
    begin
      ReadAll(Stream, Last);
      Result := Last;
    end;
    Stream.Free;
  end;

begin
  F.Start;
  EXPECT_EQ(ERR_HTTP2_PROTOCOL_ERROR, Code('x: y'#10));
  EXPECT_EQ(ERR_HTTP2_PROTOCOL_ERROR, Code(':status: abc'#10));
  EXPECT_EQ(ERR_HTTP2_PROTOCOL_ERROR, Code(':status: 200'#10'x: a'#13'b'#10));
  EXPECT_EQ(ERR_RESPONSE_HEADERS_MULTIPLE_LOCATION, Code(':status: 302'#10'location: /a'#10'location: /b'#10));
  EXPECT_EQ(ERR_CONTENT_LENGTH_MISMATCH, Code(':status: 200'#10'content-length: 5'#10, 'four'));
  EXPECT_EQ(OK, Code(':status: 200'#10'content-length: 4'#10, 'four'));
  EXPECT_TRUE(F.Session.IsAvailable, 'one bad answer does no harm to the others');
  F.Session.Free;
end;

procedure Closed_;
var
  F: TFixture;
  Stream: TSpdyStream;
  Answer: THttpResponseHeaders;
begin
  F.Start;
  Stream := F.Session.CreateStream(Request('GET', 'https://www.example.org/'), LOWEST);
  Stream.SendRequest;
  F.Socket.Closed := True;
  F.Session.Step;
  EXPECT_EQ(ERR_CONNECTION_CLOSED, Stream.ReadResponseHeaders(Answer));
  EXPECT_FALSE(F.Session.IsAvailable);
  { also in this order }
  F.Session.Free;
  Stream.Free;
end;

procedure RegisterTests;
begin
  TEST('HpackDecoderTest', 'C3_RequestExamples', C3);
  TEST('HpackDecoderTest', 'C4_RequestExamplesWithHuffmanEncoding', C4);
  TEST('HpackDecoderTest', 'C5_ResponseExamples', C5);
  TEST('HpackDecoderTest', 'C6_ResponseExamplesWithHuffmanEncoding', C6);
  TEST('HpackDecoderTest', 'RoundTrip', RoundTrip);
  TEST('HpackDecoderTest', 'HuffmanAll', HuffmanAll);
  TEST('HpackDecoderTest', 'BadBlocks', BadBlocks);
  TEST('SpdySessionTest', 'Get', Get);
  TEST('SpdySessionTest', 'TwoAtOnce', TwoAtOnce);
  TEST('SpdySessionTest', 'PostWithWindow', PostWithWindow);
  TEST('SpdySessionTest', 'WindowIsOpenedAgain', WindowIsOpenedAgain);
  TEST('SpdySessionTest', 'Resets', Resets);
  TEST('SpdySessionTest', 'GoAway', GoAway);
  TEST('SpdySessionTest', 'WrongFrames', WrongFrames);
  TEST('SpdySessionTest', 'WrongAnswers', WrongAnswers);
  TEST('SpdySessionTest', 'Closed', Closed_);
end;

end.
