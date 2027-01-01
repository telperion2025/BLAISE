{ boringssl_ssl_unittest - what a client of TLS says first, and what it makes of answers
  that are none. Whole connections are tried by tools/bogo.sh, with BoringSSL's own test
  server.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit boringssl_ssl_unittest;

{$mode delphi}{$H+}{$pointermath on}

interface

procedure RegisterTests;

implementation

uses blaise.testing, boringssl.bytestring, boringssl.ssl;

type
  { the ClientHello taken apart }
  THello = record
    Whole: SizeInt;
    Ciphers: array of Word;
    { the kinds of the extensions, and what is in them }
    Types: array of Word;
    Data: array of RawByteString;
  end;

function ParseHello(const Output: RawByteString; out Hello: THello): Boolean;
var
  Cbs, Fragment, Body, Random, Session, Ciphers, Compression, Extensions, Piece: TCBS;
  Kind: Byte;
  V: Word;
begin
  Result := False;
  Hello.Ciphers := nil;
  Hello.Types := nil;
  Hello.Data := nil;
  Cbs := CBS_of(Output);
  { the head of the record }
  if not CBS_get_u8(Cbs, Kind) or (Kind <> 22) or not CBS_get_u16(Cbs, V) or (V <> $0301) or
    not CBS_get_u16_length_prefixed(Cbs, Fragment) or (CBS_len(Cbs) <> 0) then Exit;
  Hello.Whole := CBS_len(Fragment);
  { the head of the message }
  if not CBS_get_u8(Fragment, Kind) or (Kind <> 1) or not CBS_get_u24_length_prefixed(Fragment, Body) or
    (CBS_len(Fragment) <> 0) then Exit;
  if not CBS_get_u16(Body, V) or (V <> $0303) or not CBS_get_bytes(Body, Random, 32) or
    not CBS_get_u8_length_prefixed(Body, Session) or not CBS_get_u16_length_prefixed(Body, Ciphers) or
    not CBS_get_u8_length_prefixed(Body, Compression) or not CBS_get_u16_length_prefixed(Body, Extensions) or
    (CBS_len(Body) <> 0) or not CBS_mem_equal(Compression, #0) then Exit;
  while CBS_len(Ciphers) > 0 do
  begin
    if not CBS_get_u16(Ciphers, V) then Exit;
    System.Insert(V, Hello.Ciphers, MaxInt);
  end;
  while CBS_len(Extensions) > 0 do
  begin
    if not CBS_get_u16(Extensions, V) or not CBS_get_u16_length_prefixed(Extensions, Piece) then Exit;
    System.Insert(V, Hello.Types, MaxInt);
    System.Insert(CBS_string(Piece), Hello.Data, MaxInt);
  end;
  Result := True;
end;

function Find(const Hello: THello; ExtType: Word; out Data: RawByteString): Boolean;
var I: SizeInt;
begin
  Data := '';
  for I := 0 to High(Hello.Types) do
    if Hello.Types[I] = ExtType then
    begin
      Data := Hello.Data[I];
      Exit(True);
    end;
  Result := False;
end;

function IsGrease(V: Word): Boolean;
begin
  Result := (V and $0F0F = $0A0A) and (V shr 8 = V and $FF);
end;

procedure ClientHello;
var
  Client: TSSLClient;
  Hello: THello;
  Data, Output: RawByteString;
begin
  Client := TSSLClient.Create;
  Client.Hostname := 'www.example.org';
  Client.AlpnProtocols := TByteStringArray.Create('h2', 'http/1.1');
  Client.Connect;
  Output := Client.TakeOutput;
  EXPECT_TRUE(ParseHello(Output, Hello));
  EXPECT_FALSE(Client.HasOutput);
  EXPECT_TRUE(Client.Status = ssl_handshake);
  EXPECT_FALSE(Client.CanWrite);

  { something without meaning, three of TLS 1.3 and six of 1.2 }
  EXPECT_EQ(10, Length(Hello.Ciphers));
  EXPECT_TRUE(IsGrease(Hello.Ciphers[0]));
  EXPECT_EQ($1303, Hello.Ciphers[1]);
  EXPECT_TRUE(IsGrease(Hello.Types[0]));
  EXPECT_TRUE(IsGrease(Hello.Types[High(Hello.Types)]));
  EXPECT_TRUE(Hello.Types[0] <> Hello.Types[High(Hello.Types)]);

  EXPECT_TRUE(Find(Hello, 0, Data));
  EXPECT_EQ(RawByteString(#0#18#0#0#15'www.example.org'), Data);
  EXPECT_TRUE(Find(Hello, 16, Data));
  EXPECT_EQ(RawByteString(#0#12#2'h2'#8'http/1.1'), Data);
  { 1.3 and 1.2, behind one that means nothing }
  EXPECT_TRUE(Find(Hello, 43, Data));
  EXPECT_EQ(7, Length(Data));
  EXPECT_EQ(RawByteString(#3#4#3#3), Copy(Data, 4, 4));
  { the halves of three keys: nothing, both kinds together, and X25519 }
  EXPECT_TRUE(Find(Hello, 51, Data));
  EXPECT_EQ(2 + 5 + 4 + 1216 + 4 + 32, Length(Data));
  Client.Free;

  { an old server's hello, without what is new }
  Client := TSSLClient.Create;
  Client.MaxVersion := TLS1_2_VERSION;
  Client.GreaseEnabled := False;
  Client.PermuteExtensions := False;
  Client.Connect;
  EXPECT_TRUE(ParseHello(Client.TakeOutput, Hello));
  EXPECT_EQ(6, Length(Hello.Ciphers));
  EXPECT_FALSE(Find(Hello, 0, Data));
  EXPECT_FALSE(Find(Hello, 43, Data));
  EXPECT_FALSE(Find(Hello, 51, Data));
  EXPECT_TRUE(Find(Hello, 10, Data));
  EXPECT_EQ(RawByteString(#0#6#0#29#0#23#0#24), Data);
  Client.Free;
end;

{ the extensions come in another order every time }
procedure Permutation;
var
  Client: TSSLClient;
  Hello, First: THello;
  I, J: LongInt;
  Differs: Boolean;
begin
  Differs := False;
  for I := 0 to 5 do
  begin
    Client := TSSLClient.Create;
    Client.Connect;
    EXPECT_TRUE(ParseHello(Client.TakeOutput, Hello));
    if I = 0 then First := Hello;
    EXPECT_EQ(Length(First.Types), Length(Hello.Types));
    for J := 1 to High(Hello.Types) - 1 do
      if Hello.Types[J] <> First.Types[J] then Differs := True;
    Client.Free;
  end;
  EXPECT_TRUE(Differs);
end;

{ what a client says about an answer, and what it sends back }
procedure Answer(const Bytes, Error, Sent: RawByteString);
var
  Client: TSSLClient;
  I: SizeInt;
begin
  Client := TSSLClient.Create;
  Client.Connect;
  Client.TakeOutput;
  { byte by byte: nothing may depend on how it is cut }
  for I := 1 to Length(Bytes) do Client.Receive(@Bytes[I], 1);
  EXPECT_EQ(Error, Client.Error);
  EXPECT_EQ(Sent, Client.TakeOutput);
  EXPECT_EQ(Error <> '', Client.Status = ssl_failed);
  Client.Free;
end;

procedure NoTls;
begin
  Answer('HTTP/1.1 400 Bad Request'#13#10, 'WRONG_VERSION_NUMBER', #21#3#1#0#2#2#70);
  Answer(#21#3#1#0#2#2#40, 'HANDSHAKE_FAILURE_ON_CLIENT_HELLO', '');
  Answer(#21#3#1#0#2#2#70, 'TLSV1_ALERT_PROTOCOL_VERSION', '');
  { a warning is not the end }
  Answer(#21#3#1#0#2#1#112, '', '');
  Answer(#22#3#1#$FF#$FF, 'ENCRYPTED_LENGTH_TOO_LONG', #21#3#1#0#2#2#22);
  Answer(#23#3#3#0#1'x', 'UNEXPECTED_RECORD', #21#3#1#0#2#2#10);
  { a message that would be 16 MB }
  Answer(#22#3#3#0#4#2#$FF#$FF#$FF#22#3#3#0#1#0, 'EXCESSIVE_MESSAGE_SIZE', #21#3#1#0#2#2#47);
end;

procedure RegisterTests;
begin
  TEST('SSLTest', 'ClientHello', ClientHello);
  TEST('SSLTest', 'Permutation', Permutation);
  TEST('SSLTest', 'NoTls', NoTls);
end;

end.
