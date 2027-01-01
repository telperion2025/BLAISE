{ net_websockets_unittest - tests for frames, extensions and connections of WebSockets. After net/websockets of Chromium
  150.0.7871.323: websocket_frame_test.cc, websocket_frame_parser_test.cc, websocket_extension_parser_test.cc,
  websocket_deflate_parameters_test.cc, websocket_deflate_stream_test.cc, websocket_handshake_challenge_test.cc and
  websocket_channel_test.cc. Copyright 2012-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit net_websockets_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, net.net_errors, net.ip_address, net.stream_socket, net.url_request_http_job,
  net.websocket_frame, net.websocket_extension, net.websocket_deflate_stream, net.websocket_channel;

{ --- frames --- }

{ '81 05' becomes two bytes. }
function Hex(const Text: AnsiString): RawByteString;
var
  Digits: AnsiString;
  I: SizeInt;
begin
  Digits := StringReplace(Text, ' ', '', [rfReplaceAll]);
  Result := '';
  for I := 1 to Length(Digits) div 2 do
    Result := Result + AnsiChar(StrToInt('$' + Copy(Digits, 2 * I - 1, 2)));
end;

function ToHex(const Bytes: RawByteString): AnsiString;
var
  C: AnsiChar;
begin
  Result := '';
  for C in Bytes do
    Result := Result + IntToHex(Ord(C), 2);
end;

{ '1F:Hello 0.: 9F:' - what it holds, F for the last frame of a message, and the bytes. }
function Show(const Frames: TWebSocketFrames): AnsiString;
var
  Frame: TWebSocketFrame;
begin
  Result := '';
  for Frame in Frames do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + IntToHex(Frame.OpCode, 1);
    if Frame.IsFinal then
      Result := Result + 'F'
    else
      Result := Result + '.';
    if Frame.Reserved1 then
      Result := Result + '1';
    Result := Result + ':' + Frame.Payload;
  end;
end;

{ Reads Bytes in pieces of this length. }
function Parse(const Bytes: RawByteString; Step: SizeInt; out Error: LongInt): AnsiString;
var
  Parser: TWebSocketFrameParser;
  Frames: TWebSocketFrames;
  Place: SizeInt;
begin
  Parser := TWebSocketFrameParser.Create;
  Frames := nil;
  Place := 1;
  while (Place <= Length(Bytes)) and Parser.Decode(Copy(Bytes, Place, Step), Frames) do
    Inc(Place, Step);
  Error := Parser.Error;
  Result := Show(Frames);
  Parser.Free;
end;

procedure WebSocketFrameParserTest_DecodeNormalFrame;
const
  kHello = '81 05 48 65 6C 6C 6F';
  { the example of the RFC, with a mask }
  kMasked = '81 85 37 FA 21 3D 7F 9F 4D 51 58';
var
  Error: LongInt;
begin
  EXPECT_EQ('1F:Hello', Parse(Hex(kHello), 100, Error));
  EXPECT_EQ(kWebSocketNormalClosure, Error);
  EXPECT_EQ('1F:Hello', Parse(Hex(kMasked), 100, Error));
  { several, one of them in the middle of a message }
  EXPECT_EQ('1.:Hel 9F:x 0F:lo', Parse(Hex('01 03 48656C 89 01 78 80 02 6C6F'), 100, Error));
  { Parts of a frame with data are passed on when they come, first of all that there is one. Others come only as a
    whole. }
  EXPECT_EQ('1.: 0.:H 0.:e 0.:l 0.:l 0F:o', Parse(Hex(kHello), 1, Error));
  EXPECT_EQ('1.: 0.:H 0.:e 0.:l 0.:l 0F:o', Parse(Hex(kMasked), 1, Error));
  EXPECT_EQ('8F:Hello', Parse(Hex('88 05 48 65 6C 6C 6F'), 1, Error));
  { nothing in it }
  EXPECT_EQ('1.: 0F: AF:', Parse(Hex('01 00 80 00 8A 00'), 1, Error));
end;

procedure WebSocketFrameParserTest_Lengths;
const
  { beginnings of frames, and what is wrong with them }
  kTests: array[0..9] of record
    Bytes: AnsiString;
    Error: LongInt;
  end = (
    (Bytes: '82 7D'; Error: kWebSocketNormalClosure),
    (Bytes: '82 7E 007E'; Error: kWebSocketNormalClosure),
    (Bytes: '82 7E FFFF'; Error: kWebSocketNormalClosure),
    (Bytes: '82 7F 0000000000010000'; Error: kWebSocketNormalClosure),
    (Bytes: '82 7F 000000007FFFFFFF'; Error: kWebSocketNormalClosure),
    { longer than need be }
    (Bytes: '82 7E 007D'; Error: kWebSocketErrorProtocolError),
    (Bytes: '82 7F 000000000000FFFF'; Error: kWebSocketErrorProtocolError),
    (Bytes: '82 7F 8000000000000000'; Error: kWebSocketErrorProtocolError),
    (Bytes: '82 7F 0000000080000000'; Error: kWebSocketErrorMessageTooBig),
    { a ping may not be long }
    (Bytes: '89 7E 0080'; Error: kWebSocketErrorProtocolError));
var
  I, Step, Error: LongInt;
begin
  for I := 0 to High(kTests) do
    for Step := 1 to 11 do
    begin
      Parse(Hex(kTests[I].Bytes), Step, Error);
      EXPECT_EQ(kTests[I].Error, Error, kTests[I].Bytes);
    end;
  { nor be in parts }
  Parse(Hex('09 00'), 2, Error);
  EXPECT_EQ(kWebSocketErrorProtocolError, Error);
end;

procedure WebSocketFrameTest_FrameToBytes;
var
  Frame: TWebSocketFrame;
  Bytes: RawByteString;
  Error: LongInt;
begin
  Frame := NewFrame(kOpCodeText, True, 'Hello');
  EXPECT_EQ('818537FA213D7F9F4D5158', ToHex(FrameToBytesWithMask(Frame, $37FA213D)));
  Frame.IsFinal := False;
  Frame.Reserved1 := True;
  EXPECT_EQ('418537FA213D7F9F4D5158', ToHex(FrameToBytesWithMask(Frame, $37FA213D)));
  { the three ways to write a length }
  EXPECT_EQ('88FD00000000', ToHex(Copy(FrameToBytesWithMask(NewFrame(8, True, StringOfChar(AnsiChar('a'), 125)), 0),
    1, 6)));
  EXPECT_EQ('82FE007E00000000', ToHex(Copy(FrameToBytesWithMask(NewFrame(2, True, StringOfChar(AnsiChar('a'), 126)), 0),
    1, 8)));
  EXPECT_EQ('82FF000000000001000000000000', ToHex(Copy(FrameToBytesWithMask(NewFrame(2, True,
    StringOfChar(AnsiChar('a'), 65536)), 0), 1, 14)));
  { with a mask of chance it can be read all the same }
  Frame := NewFrame(kOpCodeBinary, True, #0#1#2#3#4#255);
  Bytes := FrameToBytes(Frame);
  EXPECT_EQ('2F:' + #0#1#2#3#4#255, Parse(Bytes, 100, Error));
end;

procedure WebSocketFrameTest_ParseCloseFrame;
var
  Said: TCloseFrame;
begin
  Said := ParseCloseFrame('');
  EXPECT_EQ(kWebSocketErrorNoStatusReceived, Said.Code);
  EXPECT_EQ('', Said.Error);
  Said := ParseCloseFrame(#3#232);
  EXPECT_EQ(1000, Said.Code);
  Said := ParseCloseFrame(#$0F#$A0'bye');
  EXPECT_EQ(4000, Said.Code);
  EXPECT_EQ('bye', Said.Reason);
  Said := ParseCloseFrame(#3);
  EXPECT_EQ(kWebSocketErrorProtocolError, Said.Code);
  EXPECT_EQ('Received a broken close frame with an invalid size of 1 byte.', Said.Error);
  Said := ParseCloseFrame(#3#238);
  EXPECT_EQ('Received a broken close frame containing a reserved status code.', Said.Error);
  Said := ParseCloseFrame(#3#232#255);
  EXPECT_EQ('Received a broken close frame containing invalid UTF-8.', Said.Error);
  EXPECT_EQ('Invalid UTF-8 in Close frame', Said.Reason);
end;

{ --- extensions --- }

{ 'foo;bar=baz,next' }
function ShowExtensions(const Text: RawByteString): AnsiString;
var
  E: TWebSocketExtension;
  I: SizeInt;
begin
  Result := '';
  for E in ParseWebSocketExtensions(Text) do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + E.Name;
    for I := 0 to High(E.Parameters) do
    begin
      Result := Result + ';' + E.Parameters[I].Name;
      if E.Parameters[I].Value <> '' then
        Result := Result + '=' + E.Parameters[I].Value;
    end;
  end;
end;

procedure WebSocketExtensionParserTest_Parse;
const
  kInvalid: array[0..40] of RawByteString = (',', ' , ', 'foo,', 'foo , ', 'foo,;', 'foo;, bar', 'fo'#7'o', 'fo'#1'o',
    'fo<o', 'foo/', ';bar', 'foo bar', 'foo;', 'foo; b'#7'r', 'foo; b'#127'r', 'foo; b[r', 'foo; ba:', 'foo; =baz',
    'foo; bar=', 'foo; =', 'foo; bar=b'#2'z', 'foo; bar=b@z', 'foo; bar=b\z', 'foo; bar=b?z', '"foo"', 'foo; "bar"',
    'foo; bar="'#7'2"', 'foo; bar="b@z"', 'foo; bar="b\\z"', 'foo; bar=""', 'foo; bar="baz', 'foo; bar="baz "',
    'foo; bar baz', 'foo; bar - baz', 'foo; bar='#13#10'baz', 'foo; bar='#13#10' baz', 'f'#255'pp', 'foo; b'#255'r=baz',
    'foo; bar=b'#255, 'foo; bar="b'#255'"', 'foo; bar="baz\');
var
  I: LongInt;
begin
  EXPECT_EQ('', ShowExtensions(''));
  EXPECT_EQ('foo', ShowExtensions('foo'));
  EXPECT_EQ('foo;bar', ShowExtensions(#9'foo ; bar'));
  EXPECT_EQ('foo;bar=baz', ShowExtensions('foo ; bar= baz'#9));
  EXPECT_EQ('foo;bar=baz;hoge=fuga', ShowExtensions('foo ; bar= baz;'#9' '#9'hoge'#9#9'=fuga'));
  EXPECT_EQ('foo;alpha=x,bar;beta=y', ShowExtensions(' foo ; alpha = x , bar ; beta = y '));
  EXPECT_EQ('foo;bar=baz', ShowExtensions('foo; bar = "ba\z" '));
  for I := 0 to High(kInvalid) do
    EXPECT_EQ('', ShowExtensions(kInvalid[I]), kInvalid[I]);
end;

procedure WebSocketDeflateParametersTest_Initialize;

  { '' or the error }
  function Read(const Text: RawByteString): AnsiString;
  var
    P: TWebSocketDeflateParameters;
    Error: RawByteString;
  begin
    Error := '';
    if P.Initialize(ParseWebSocketExtensions('permessage-deflate' + Text)[0], Error) then
      P.IsValidAsResponse(Error);
    Result := Error;
  end;

const
  kDuplicate = 'Received duplicate permessage-deflate extension parameter ';
  kFlags: array[0..1] of RawByteString = ('server_no_context_takeover', 'client_no_context_takeover');
  kBits: array[0..1] of RawByteString = ('server_max_window_bits', 'client_max_window_bits');
  kBadBits: array[0..5] of RawByteString = ('a', '09', '+9', '9a', '7', '16');
var
  Name, Value: RawByteString;
begin
  EXPECT_EQ('', Read(''));
  for Name in kFlags do
  begin
    EXPECT_EQ('', Read('; ' + Name));
    EXPECT_EQ('Received invalid ' + Name + ' parameter', Read('; ' + Name + '=0'));
    EXPECT_EQ(kDuplicate + Name, Read('; ' + Name + '; ' + Name));
  end;
  for Name in kBits do
  begin
    EXPECT_EQ('', Read('; ' + Name + '=8'));
    EXPECT_EQ('', Read('; ' + Name + '=15'));
    EXPECT_EQ(kDuplicate + Name, Read('; ' + Name + '=15; ' + Name + '=15'));
    for Value in kBadBits do
      EXPECT_EQ('Received invalid ' + Name + ' parameter', Read('; ' + Name + '=' + Value));
  end;
  EXPECT_EQ('Received invalid server_max_window_bits parameter', Read('; server_max_window_bits'));
  { a browser may offer that, but a server has to say how many }
  EXPECT_EQ('client_max_window_bits must have value', Read('; client_max_window_bits'));
  EXPECT_EQ('Received an unexpected permessage-deflate extension parameter', Read('; hogefuga'));
end;

function NewDeflate(ForgetsAll: Boolean = False): TWebSocketDeflateStream;
var
  P: TWebSocketDeflateParameters;
begin
  P := Default(TWebSocketDeflateParameters);
  P.ClientNoContextTakeOver := ForgetsAll;
  Result := TWebSocketDeflateStream.Create(P);
end;

procedure WebSocketDeflateStreamTest_Deflate;
var
  Stream: TWebSocketDeflateStream;
  Frame: TWebSocketFrame;
  Turn: LongInt;
begin
  Stream := NewDeflate(True);
  { the examples of RFC 7692 }
  for Turn := 1 to 2 do
  begin
    Frame := NewFrame(kOpCodeText, True, 'Hello');
    Stream.Deflate(Frame);
    EXPECT_EQ('F248CDC9C90700', ToHex(Frame.Payload));
    EXPECT_TRUE(Frame.Reserved1);
  end;
  Frame := NewFrame(kOpCodeText, True, '');
  Stream.Deflate(Frame);
  EXPECT_EQ('00', ToHex(Frame.Payload));
  { what is between the messages stays as it is }
  Frame := NewFrame(kOpCodePing, True, 'Hello');
  Stream.Deflate(Frame);
  EXPECT_EQ('Hello', Frame.Payload);
  EXPECT_FALSE(Frame.Reserved1);
  Stream.Free;
  { the second time the same text is only a reference to the first }
  Stream := NewDeflate;
  Frame := NewFrame(kOpCodeText, True, 'Hello');
  Stream.Deflate(Frame);
  Frame := NewFrame(kOpCodeText, True, 'Hello');
  Stream.Deflate(Frame);
  EXPECT_EQ('F200110000', ToHex(Frame.Payload));
  Stream.Free;
end;

procedure WebSocketDeflateStreamTest_Inflate;
var
  Stream: TWebSocketDeflateStream;
  Frames: TWebSocketFrames;
  Long: RawByteString;
  Frame: TWebSocketFrame;
  I: LongInt;

  procedure Add(OpCode: Byte; IsFinal, IsCompressed: Boolean; const Bytes: AnsiString);
  begin
    Frame := NewFrame(OpCode, IsFinal, Hex(Bytes));
    Frame.Reserved1 := IsCompressed;
    AddFrame(Frames, Frame);
  end;

begin
  Stream := NewDeflate;
  Frames := nil;
  Add(kOpCodeText, True, True, 'F248CDC9C90700');
  Add(kOpCodeText, True, True, 'F200110000');
  Add(kOpCodeText, True, False, '78');
  { in parts, and with a ping between }
  Add(kOpCodeText, False, True, 'F248');
  Add(kOpCodePing, True, False, '79');
  Add(kOpCodeContinuation, True, False, 'CDC9C90700');
  { not compressed, but told in the way of deflate; and one that says that it is the last block }
  Add(kOpCodeText, True, True, '000500FAFF48656C6C6F00');
  Add(kOpCodeText, True, True, 'F348CDC9C9070000');
  EXPECT_TRUE(Stream.Inflate(Frames));
  EXPECT_EQ('1F:Hello 1F:Hello 1F:x 1.:H 9F:y 0F:ello 1F:Hello 1F:Hello', Show(Frames));
  { only the first frame of a message may say that it is compressed }
  Frames := nil;
  Add(kOpCodeText, False, False, '78');
  Add(kOpCodeContinuation, True, True, '78');
  EXPECT_FALSE(Stream.Inflate(Frames));
  Stream.Free;
  Stream := NewDeflate;
  Frames := nil;
  Add(kOpCodeText, True, True, 'FFFFFFFF');
  EXPECT_FALSE(Stream.Inflate(Frames));
  Stream.Free;
  { there and back again }
  Stream := NewDeflate;
  Long := '';
  for I := 1 to 20000 do
    Long := Long + IntToStr(I * I mod 977);
  for I := 1 to 3 do
  begin
    Frame := NewFrame(kOpCodeBinary, True, Long);
    Stream.Deflate(Frame);
    EXPECT_TRUE(Length(Frame.Payload) < Length(Long) div 2);
    Frames := nil;
    AddFrame(Frames, Frame);
    EXPECT_TRUE(Stream.Inflate(Frames));
    EXPECT_TRUE(Frames[0].Payload = Long);
  end;
  Stream.Free;
end;

{ --- connections --- }

type
  { A server that is not there. }
  TFakeSocket = class(TStreamSocket)
  public
    Written, Coming: RawByteString;
    { what comes after the last byte }
    AtEnd: LongInt;
    function Connect: LongInt; override;
    function Read(P: Pointer; Len: SizeInt): SizeInt; override;
    function Write(P: Pointer; Len: SizeInt): SizeInt; override;
    procedure Disconnect; override;
    function IsConnectedAndIdle: Boolean; override;
    procedure AddPoll(var List: TPollList); override;
    function PeerAddress: TIPAddress; override;
  end;

  { Writes down all that it hears. }
  TDiary = class(TWebSocketListener)
  public
    Text: AnsiString;
    procedure Note(const What: AnsiString);
    procedure OnOpen(const SubProtocol, Extensions: RawByteString); override;
    procedure OnHeader(const Name, Value: RawByteString); override;
    procedure OnMessage(IsText: Boolean; const Data: RawByteString); override;
    procedure OnSent(Bytes: Int64); override;
    procedure OnClosing; override;
    procedure OnFail(const Message: RawByteString); override;
    procedure OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString); override;
  end;

var
  { bytes that the last connection has sent, also after it is gone }
  Sent: RawByteString;

function TFakeSocket.Connect: LongInt;
begin
  Result := OK;
end;

function TFakeSocket.Read(P: Pointer; Len: SizeInt): SizeInt;
begin
  if Coming = '' then
    Exit(AtEnd);
  Result := Length(Coming);
  if Result > Len then
    Result := Len;
  Move(Coming[1], P^, Result);
  Delete(Coming, 1, Result);
end;

function TFakeSocket.Write(P: Pointer; Len: SizeInt): SizeInt;
var
  Part: RawByteString;
begin
  SetString(Part, PAnsiChar(P), Len);
  Sent := Sent + Part;
  Result := Len;
end;

procedure TFakeSocket.Disconnect; begin end;
function TFakeSocket.IsConnectedAndIdle: Boolean; begin Result := True; end;
procedure TFakeSocket.AddPoll(var List: TPollList); begin end;
function TFakeSocket.PeerAddress: TIPAddress; begin Result := '127.0.0.1'; end;

procedure TDiary.Note(const What: AnsiString);
begin
  if Text <> '' then
    Text := Text + '|';
  Text := Text + What;
end;

procedure TDiary.OnOpen(const SubProtocol, Extensions: RawByteString); begin end;
procedure TDiary.OnHeader(const Name, Value: RawByteString); begin end;
procedure TDiary.OnSent(Bytes: Int64); begin Note('sent ' + IntToStr(Bytes)); end;
procedure TDiary.OnClosing; begin Note('closing'); end;
procedure TDiary.OnFail(const Message: RawByteString); begin Note('fail ' + Message); end;

procedure TDiary.OnMessage(IsText: Boolean; const Data: RawByteString);
begin
  if IsText then
    Note('text ' + Data)
  else
    Note('bytes ' + ToHex(Data));
end;

procedure TDiary.OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
begin
  Note('drop ' + BoolToStr(WasClean, True) + ' ' + IntToStr(Code) + ' ' + Reason);
end;

{ What the page hears if this comes from the server. Text: what the page sends first. Closes: it closes then. AtEnd: what
  happens after the last byte. }
function Hears(const Coming: AnsiString; AtEnd: LongInt = ERR_IO_PENDING; const Text: RawByteString = '';
  Closes: Boolean = False): AnsiString;
var
  Context: TURLRequestContext;
  Socket: TFakeSocket;
  Diary: TDiary;
  Channel: TWebSocketChannel;
begin
  Sent := '';
  Context := TURLRequestContext.Create;
  Socket := TFakeSocket.Create;
  Socket.Coming := Hex(Coming);
  Socket.AtEnd := AtEnd;
  Diary := TDiary.Create;
  Channel := TWebSocketChannel.CreateConnected(Context, Socket, '', nil, Diary);
  if Text <> '' then
    Channel.Send(True, Text);
  if Closes then
    Channel.Close(3000, 'over');
  Channel.Step;
  { after its end it does nothing more }
  Channel.Step;
  Result := Diary.Text;
  Channel.Free;
  Diary.Free;
  Context.Free;
end;

{ the frames that the last connection has sent }
function WhatWasSent: AnsiString;
var
  Error: LongInt;
begin
  Result := Parse(Sent, MaxInt div 2, Error);
end;

procedure WebSocketChannelTest_Messages;
begin
  EXPECT_EQ('text Hello|bytes 0102', Hears('81 05 48 65 6C 6C 6F 82 02 0102'));
  EXPECT_EQ('text Hello', Hears('01 03 48656C 80 02 6C6F'));
  { a character may begin in one frame and end in the next }
  EXPECT_EQ('text '#$C3#$A4, Hears('01 01 C3 80 01 A4'));
  EXPECT_EQ('text ', Hears('81 00'));
  { a ping gets its answer }
  EXPECT_EQ('', Hears('89 02 6869'));
  EXPECT_EQ('AF:hi', WhatWasSent);
  EXPECT_EQ('sent 3|text a', Hears('81 01 61', ERR_IO_PENDING, 'abc'));
  EXPECT_EQ('1F:abc', WhatWasSent);
end;

{ Each of these is told to the server too. }
procedure WebSocketChannelTest_Mistakes;
const
  kProtocolError = AnsiString(#$03#$EA);
begin
  EXPECT_EQ('fail A server must not mask any frames that it sends to the client.', Hears('81 81 00000000 61'));
  EXPECT_EQ('8F:' + kProtocolError + 'Masked frame from server', WhatWasSent);
  EXPECT_EQ('fail One or more reserved bits are on: reserved1 = 0, reserved2 = 1, reserved3 = 0', Hears('A1 01 61'));
  EXPECT_EQ('8F:' + kProtocolError + 'Invalid reserved bit', WhatWasSent);
  EXPECT_EQ('fail Unrecognized frame opcode: 3', Hears('83 00'));
  EXPECT_EQ('fail Received unexpected continuation frame.', Hears('80 00'));
  EXPECT_EQ('fail Received start of new message but previous message is unfinished.', Hears('01 00 81 00'));
  EXPECT_EQ('fail Could not decode a text frame as UTF-8.', Hears('81 01 C3'));
  EXPECT_EQ('8F:' + kProtocolError + 'Invalid UTF-8 in text frame', WhatWasSent);
  { what came before the mistake counts }
  EXPECT_EQ('text a|fail Invalid frame header', Hears('81 01 61 82 7E 0001'));
end;

procedure WebSocketChannelTest_Close;
begin
  { the server begins, and then the connection ends }
  EXPECT_EQ('closing|drop True 1000 bye', Hears('88 05 03E8 627965', ERR_CONNECTION_CLOSED));
  EXPECT_EQ('8F:' + #$03#$E8 + 'bye', WhatWasSent);
  EXPECT_EQ('closing|drop True 1005 ', Hears('88 00', ERR_CONNECTION_CLOSED));
  EXPECT_EQ('8F:', WhatWasSent);
  { we do }
  EXPECT_EQ('drop True 3000 over', Hears('88 06 0BB8 6F766572', ERR_CONNECTION_CLOSED, '', True));
  EXPECT_EQ('8F:' + #$0B#$B8 + 'over', WhatWasSent);
  { messages that were still on their way do not count any more }
  EXPECT_EQ('drop True 1000 ', Hears('81 01 61 88 02 03E8', ERR_CONNECTION_CLOSED, '', True));
  { nobody has said goodbye }
  EXPECT_EQ('drop False 1006 ', Hears('', ERR_CONNECTION_CLOSED));
  EXPECT_EQ('drop False 1006 ', Hears('', ERR_CONNECTION_RESET, '', True));
  EXPECT_EQ('closing|fail Data frame received after close', Hears('88 02 03E8 81 01 61'));
  EXPECT_EQ('fail Received a broken close frame with an invalid size of 1 byte.', Hears('88 01 03'));
end;

procedure WebSocketHandshakeChallengeTest_Vectors;
begin
  { the example of the RFC }
  EXPECT_EQ('s3pPLMBiTxaQ9kYGzzhZRbK+xOo=', ComputeSecWebSocketAccept('dGhlIHNhbXBsZSBub25jZQ=='));
end;

procedure RegisterTests;
begin
  TEST('WebSocketFrameParserTest', 'DecodeNormalFrame', WebSocketFrameParserTest_DecodeNormalFrame);
  TEST('WebSocketFrameParserTest', 'Lengths', WebSocketFrameParserTest_Lengths);
  TEST('WebSocketFrameTest', 'FrameToBytes', WebSocketFrameTest_FrameToBytes);
  TEST('WebSocketFrameTest', 'ParseCloseFrame', WebSocketFrameTest_ParseCloseFrame);
  TEST('WebSocketExtensionParserTest', 'Parse', WebSocketExtensionParserTest_Parse);
  TEST('WebSocketDeflateParametersTest', 'Initialize', WebSocketDeflateParametersTest_Initialize);
  TEST('WebSocketDeflateStreamTest', 'Deflate', WebSocketDeflateStreamTest_Deflate);
  TEST('WebSocketDeflateStreamTest', 'Inflate', WebSocketDeflateStreamTest_Inflate);
  TEST('WebSocketChannelTest', 'Messages', WebSocketChannelTest_Messages);
  TEST('WebSocketChannelTest', 'Mistakes', WebSocketChannelTest_Mistakes);
  TEST('WebSocketChannelTest', 'Close', WebSocketChannelTest_Close);
  TEST('WebSocketHandshakeChallengeTest', 'Vectors', WebSocketHandshakeChallengeTest_Vectors);
end;

end.
