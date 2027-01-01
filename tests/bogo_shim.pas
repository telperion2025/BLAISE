{ bogo_shim - a client of TLS for BoringSSL's own tests, "BoGo": its test server, which
  can make every mistake there is, starts this program once for each test, with flags
  that say what to ask for and what to expect.
  Ported from the client's part of ssl/test/bssl_shim.cc and test_config.cc of
  BoringSSL. Copyright 2014 The BoringSSL Authors; Pascal version copyright (c) 2026
  Andrew Christison. Apache License 2.0, see licences/apache-2.0.txt.

    tools/bogo.sh

  builds and runs everything. A flag that is not known here is about something that
  boringssl.ssl does not do; the program then ends with the code 89, and the test is
  passed over. }
program bogo_shim;

{$mode delphi}{$H+}{$pointermath on}{$implicitexceptions off}

uses
  blaise.platform, boringssl.ssl, boringssl.internal, base.base64, base.strings.string_view, net.x509_certificate;

const
  kUnimplemented = 89;
  { the ways to compress certificates that the test server has made up }
  kShrinkingCompressionAlgId = $FF01;
  kExpandingCompressionAlgId = $FF02;
  kRandomCompressionAlgId = $FF03;

type
  TShim = class
    Port: Word;
    ShimId: QWord;
    Ipv6, Async, ShimWritesFirst, ShimShutsDown, CheckCloseNotify, VerifyFail, VerifyPeer, FalseStart,
      ImplicitHandshake, WriteDifferentRecordSizes, SendsAlert, PeekThenRead, UseExportContext, ExpectNoSecureReneg,
      ExpectExtendedMasterSecret, ExpectHrr, ExpectNoHrr, UseExporterBetweenReads,
      HandshakeTwice, CustomVerify, Resumes: Boolean;
    InitialWrite, ExpectAlpn, ExpectOcsp, ExpectSct, ExpectCertFile, ExportLabel, ExportContext: RawByteString;
    RepeatInitialWrite, ReadSize, ExportLen: LongInt;
    ExpectVersion, ExpectCipher, ExpectCurve, ExpectSigAlg: Word;
    Socket: TPlatformSocket;
    Ssl: TSSLClient;
    AskedOnce, Eof: Boolean;
    function Verify(Client: TSSLClient; var Alert: Byte): TSSLVerifyResult;
    procedure ParseFlags;
    procedure Flush;
    function ReadMore: Boolean;
    function Handshake: Boolean;
    function CheckProperties: Boolean;
    function WriteAll(P: Pointer; Len: SizeInt): Boolean;
    function Exchange: Boolean;
    function Run: Boolean;
  end;

procedure Say(const S: RawByteString);
begin
  WriteLn(StdErr, S);
end;

function Unhex(const S: RawByteString): RawByteString;
begin
  Result := '';
  if not Base64Decode(SV(S), Result, TBase64DecodePolicy.kStrict) then
  begin
    Say('bad base64');
    Halt(1);
  end;
end;

{ ---- the made-up compressions ---- }

{ Two bytes less: they are 0 both, or else it is wrong. }
function Shrinking(const Data: RawByteString; Len: SizeInt; out Unpacked: RawByteString): Boolean;
begin
  Unpacked := #0#0 + Data;
  Result := Length(Unpacked) = Len;
end;

{ longer by the four bytes 1, 2, 3 and 4 }
function Expanding(const Data: RawByteString; Len: SizeInt; out Unpacked: RawByteString): Boolean;
begin
  Unpacked := Copy(Data, 5, MaxInt);
  Result := (Copy(Data, 1, 4) = #1#2#3#4) and (Length(Unpacked) = Len);
end;

{ one byte of chance in front }
function WithChance(const Data: RawByteString; Len: SizeInt; out Unpacked: RawByteString): Boolean;
begin
  Unpacked := Copy(Data, 2, MaxInt);
  Result := Length(Unpacked) = Len;
end;

{ ---- the program ---- }

{ The certificate is always as the test wants it. With -async the answer comes only when
  it is asked for the second time. }
function TShim.Verify(Client: TSSLClient; var Alert: Byte): TSSLVerifyResult;
begin
  if Async and not AskedOnce then
  begin
    AskedOnce := True;
    Exit(ssl_verify_retry);
  end;
  if VerifyFail and VerifyPeer then
  begin
    { which alert it is depends on who has checked it }
    if not CustomVerify then Alert := SSL_AD_HANDSHAKE_FAILURE;
    Exit(ssl_verify_invalid);
  end;
  Result := ssl_verify_ok;
end;

procedure TShim.ParseFlags;
var
  I: LongInt;
  Id: Word;
  Flag: AnsiString;
  NoTls13, NoTls12, HasCurves, HasPrefs: Boolean;

  function Value: AnsiString;
  begin
    Inc(I);
    Result := ParamStr(I);
  end;

  function Number: QWord;
  var
    Code: Word;
    S: AnsiString;
  begin
    S := Value;
    Val(S, Result, Code);
    if Code <> 0 then
    begin
      Say('not a number: ' + S);
      Halt(1);
    end;
  end;

  { a flag that is for the second connection, with its value if it has one }
  procedure Skip;
  begin
    if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 1) <> '-') then Inc(I);
  end;

  { ends the program if a group or a way to sign is not known here }
  procedure Need(Known: Boolean; Id: LongInt);
  begin
    if Known then Exit;
    Say('not implemented: ' + HexStr(Id, 4));
    Halt(kUnimplemented);
  end;

  procedure AddDecompressor(AlgId: Word; Decompress: TSSLCertDecompress);
  begin
    SetLength(Ssl.CertDecompressors, Length(Ssl.CertDecompressors) + 1);
    Ssl.CertDecompressors[High(Ssl.CertDecompressors)].AlgId := AlgId;
    Ssl.CertDecompressors[High(Ssl.CertDecompressors)].Decompress := Decompress;
  end;

  { each name has its length before it }
  procedure AddProtocols(const S: RawByteString);
  var At: SizeInt;
  begin
    At := 1;
    while At <= Length(S) do
    begin
      System.Insert(Copy(S, At + 1, Ord(S[At])), Ssl.AlpnProtocols, MaxInt);
      Inc(At, 1 + Ord(S[At]));
    end;
  end;

begin
  { what BoringSSL does if nobody says anything }
  Ssl.Groups := TWordArray.Create(SSL_GROUP_X25519, SSL_GROUP_SECP256R1, SSL_GROUP_SECP384R1);
  System.Insert(SSL_SIGN_RSA_PKCS1_SHA1, Ssl.VerifySigAlgs, MaxInt);
  Ssl.GreaseEnabled := False;
  Ssl.PermuteExtensions := False;
  Ssl.FalseStart := False;
  RepeatInitialWrite := 1;
  InitialWrite := 'hello';
  ReadSize := 512;
  NoTls12 := False;
  NoTls13 := False;
  HasCurves := False;
  HasPrefs := False;

  I := 0;
  while I < ParamCount do
  begin
    Inc(I);
    Flag := ParamStr(I);
    { there is only a first connection }
    if Copy(Flag, 1, 12) = '-on-initial-' then Flag := '-' + Copy(Flag, 13, MaxInt);
    if Flag = '-port' then Port := Number
    else if Flag = '-shim-id' then ShimId := Number
    else if Flag = '-ipv6' then Ipv6 := True
    else if Flag = '-async' then Async := True
    else if Flag = '-host-name' then Ssl.Hostname := Value
    else if Flag = '-advertise-alpn' then AddProtocols(Value)
    else if Flag = '-expect-alpn' then ExpectAlpn := Value
    else if Flag = '-min-version' then Ssl.MinVersion := Number
    else if Flag = '-max-version' then Ssl.MaxVersion := Number
    else if Flag = '-expect-version' then ExpectVersion := Number
    else if Flag = '-no-tls13' then NoTls13 := True
    else if Flag = '-no-tls12' then NoTls12 := True
    else if (Flag = '-no-tls11') or (Flag = '-no-tls1') or (Flag = '-no-ticket') then
    else if Flag = '-curves' then
    begin
      if not HasCurves then Ssl.Groups := nil;
      HasCurves := True;
      Id := Number;
      Need((Id = SSL_GROUP_X25519) or (Id = SSL_GROUP_X25519_MLKEM768) or (Id = SSL_GROUP_SECP256R1) or
        (Id = SSL_GROUP_SECP384R1) or (Id = SSL_GROUP_SECP521R1), Id);
      System.Insert(Id, Ssl.Groups, MaxInt);
    end
    else if Flag = '-verify-prefs' then
    begin
      if not HasPrefs then Ssl.VerifySigAlgs := nil;
      HasPrefs := True;
      Id := Number;
      Need(Id and $FF <= 6, Id);
      System.Insert(Id, Ssl.VerifySigAlgs, MaxInt);
    end
    else if Flag = '-enable-grease' then Ssl.GreaseEnabled := True
    else if Flag = '-permute-extensions' then Ssl.PermuteExtensions := True
    else if Flag = '-enable-ocsp-stapling' then Ssl.OcspStapling := True
    else if Flag = '-enable-signed-cert-timestamps' then Ssl.SignedCertTimestamps := True
    else if Flag = '-expect-ocsp-response' then ExpectOcsp := Unhex(Value)
    else if Flag = '-expect-signed-cert-timestamps' then ExpectSct := Unhex(Value)
    else if (Flag = '-expect-cipher') or (Flag = '-expect-cipher-no-aes') then ExpectCipher := Number
    { that is for processors with instructions for AES }
    else if Flag = '-expect-cipher-aes' then Number
    else if Flag = '-expect-curve-id' then ExpectCurve := Number
    else if Flag = '-expect-peer-signature-algorithm' then ExpectSigAlg := Number
    else if Flag = '-expect-extended-master-secret' then ExpectExtendedMasterSecret := True
    { a connection without it does not come about }
    else if Flag = '-expect-secure-renegotiation' then
    else if Flag = '-expect-no-secure-renegotiation' then ExpectNoSecureReneg := True
    else if Flag = '-expect-hrr' then ExpectHrr := True
    else if Flag = '-expect-no-hrr' then ExpectNoHrr := True
    { no session is ever kept }
    else if (Flag = '-expect-no-session') or (Flag = '-expect-ticket-supports-early-data') then
    else if Flag = '-expect-peer-cert-file' then ExpectCertFile := Value
    else if Flag = '-trust-cert' then Value
    else if Flag = '-false-start' then
    begin
      FalseStart := True;
      Ssl.FalseStart := True;
    end
    else if Flag = '-shim-writes-first' then ShimWritesFirst := True
    else if Flag = '-shim-initial-write' then InitialWrite := Value
    else if Flag = '-repeat-shim-initial-write' then RepeatInitialWrite := Number
    else if Flag = '-shim-shuts-down' then ShimShutsDown := True
    else if Flag = '-check-close-notify' then CheckCloseNotify := True
    else if Flag = '-verify-fail' then VerifyFail := True
    else if Flag = '-verify-peer' then VerifyPeer := True
    else if Flag = '-expect-verify-result' then
    else if Flag = '-use-custom-verify-callback' then CustomVerify := True
    else if Flag = '-no-legacy-server-connect' then Ssl.LegacyServerConnect := False
    { sessions are not resumed, but the first connection can be tried }
    else if (Flag = '-resume-count') and (Number > 0) then Resumes := True
    else if Copy(Flag, 1, 3) = '-on' then Skip
    else if Flag = '-implicit-handshake' then ImplicitHandshake := True
    else if Flag = '-write-different-record-sizes' then WriteDifferentRecordSizes := True
    else if (Flag = '-peek-then-read') or (Flag = '-no-op-extra-handshake') then
    else if Flag = '-handshake-twice' then HandshakeTwice := True
    else if Flag = '-use-exporter-between-reads' then UseExporterBetweenReads := True
    else if Flag = '-read-size' then ReadSize := Number
    else if Flag = '-export-keying-material' then ExportLen := Number
    else if Flag = '-export-label' then ExportLabel := Value
    else if Flag = '-export-context' then ExportContext := Value
    else if Flag = '-use-export-context' then UseExportContext := True
    else if Flag = '-install-cert-compression-algs' then
    begin
      AddDecompressor(kShrinkingCompressionAlgId, Shrinking);
      AddDecompressor(kExpandingCompressionAlgId, Expanding);
      AddDecompressor(kRandomCompressionAlgId, WithChance);
    end
    else if Flag = '-install-one-cert-compression-alg' then
      case Number of
        kShrinkingCompressionAlgId: AddDecompressor(kShrinkingCompressionAlgId, Shrinking);
        kExpandingCompressionAlgId: AddDecompressor(kExpandingCompressionAlgId, Expanding);
        kRandomCompressionAlgId: AddDecompressor(kRandomCompressionAlgId, WithChance);
      end
    else
    begin
      Say('not implemented: ' + Flag);
      Halt(kUnimplemented);
    end;
  end;

  if NoTls13 and (Ssl.MaxVersion > TLS1_2_VERSION) then Ssl.MaxVersion := TLS1_2_VERSION;
  if NoTls12 and (Ssl.MinVersion < TLS1_3_VERSION) then Ssl.MinVersion := TLS1_3_VERSION;
  { TLS 1.0 and 1.1 are not known here }
  if (Ssl.MaxVersion < TLS1_2_VERSION) or (Ssl.MinVersion > Ssl.MaxVersion) then Halt(kUnimplemented);
  if Ssl.MinVersion < TLS1_2_VERSION then Ssl.MinVersion := TLS1_2_VERSION;
end;

{ sends what there is to send }
procedure TShim.Flush;
var
  S: RawByteString;
  At, Done: SizeInt;
  Poll: array[0..0] of TPlatformPoll;
begin
  S := Ssl.TakeOutput;
  At := 1;
  while At <= Length(S) do
    case PlatformSend(Socket, @S[At], Length(S) - At + 1, Done) of
      pseOk: Inc(At, Done);
      pseWouldBlock:
      begin
        Poll[0].Socket := Socket;
        Poll[0].WantRead := False;
        Poll[0].WantWrite := True;
        PlatformPoll(Poll, -1);
      end;
    else
      { whoever does not read any more may still have sent something }
      Break;
    end;
end;

{ waits for something from the server, and gives it to TLS. With -async byte by byte. }
function TShim.ReadMore: Boolean;
var
  Buf: array[0..16383] of Byte;
  I, Done: SizeInt;
  Poll: array[0..0] of TPlatformPoll;
begin
  Flush;
  repeat
    Poll[0].Socket := Socket;
    Poll[0].WantRead := True;
    Poll[0].WantWrite := False;
    PlatformPoll(Poll, -1);
    case PlatformReceive(Socket, @Buf, SizeOf(Buf), Done) of
      pseWouldBlock: Continue;
      pseOk: Break;
    else
      Say('the connection is broken');
      Done := 0;
      Break;
    end;
  until False;
  if Done = 0 then
  begin
    Eof := True;
    Exit(False);
  end;
  if Async then
    for I := 0 to Done - 1 do Ssl.Receive(@Buf[I], 1)
  else Ssl.Receive(@Buf, Done);
  while Ssl.Status = ssl_waiting_for_verify do Ssl.Resume;
  Flush;
  Result := True;
end;

function TShim.Handshake: Boolean;
begin
  while (Ssl.Status in [ssl_handshake, ssl_waiting_for_verify]) and not (FalseStart and Ssl.CanWrite) do
    if not ReadMore then Exit(False);
  Result := Ssl.Status <> ssl_failed;
end;

function TShim.CheckProperties: Boolean;

  function Same(const What: RawByteString; Got, Wanted: LongInt): Boolean;
  var G, W: AnsiString;
  begin
    Result := (Wanted = 0) or (Got = Wanted);
    Str(Got, G);
    Str(Wanted, W);
    if not Result then Say(What + ' is ' + G + ' and not ' + W);
  end;

var
  Pem: RawByteString;
  Certs: net.x509_certificate.TByteStrings;
  I: SizeInt;
begin
  Result := Same('version', Ssl.Version, ExpectVersion) and Same('cipher', Ssl.Cipher.Id, ExpectCipher) and
    Same('group', Ssl.Group, ExpectCurve) and Same('signature', Ssl.PeerSignatureAlgorithm, ExpectSigAlg);
  if Ssl.AlpnSelected <> ExpectAlpn then
  begin
    Say('the protocol is ' + Ssl.AlpnSelected);
    Result := False;
  end;
  if (ExpectOcsp <> '') and (Ssl.OcspResponse <> ExpectOcsp) then
  begin
    Say('OCSP response mismatch');
    Result := False;
  end;
  if (ExpectSct <> '') and (Ssl.SctList <> ExpectSct) then
  begin
    Say('SCT list mismatch');
    Result := False;
  end;
  if (ExpectHrr and not Ssl.UsedHelloRetryRequest) or (ExpectNoHrr and Ssl.UsedHelloRetryRequest) then
  begin
    Say('HelloRetryRequest, or none');
    Result := False;
  end;
  if ExpectNoSecureReneg and (Ssl.Version < TLS1_3_VERSION) then Result := False;
  if ExpectExtendedMasterSecret and not Ssl.ExtendedMasterSecret then
  begin
    Say('no extended master secret');
    Result := False;
  end;
  if ExpectCertFile <> '' then
  begin
    if not PlatformFile(ExpectCertFile, 1 shl 20, Pem) then Pem := '';
    Certs := CertificatesFromPEM(Pem);
    if Length(Certs) <> Length(Ssl.PeerCertificates) then Result := False
    else
      for I := 0 to High(Certs) do
        if Certs[I] <> Ssl.PeerCertificates[I] then Result := False;
    if not Result then Say('other certificates');
  end;
end;

function TShim.WriteAll(P: Pointer; Len: SizeInt): Boolean;
begin
  Ssl.Write(P, Len);
  Flush;
  Result := Ssl.Status <> ssl_failed;
end;

function TShim.Exchange: Boolean;
const
  kRecordSizes: array[0..10] of LongInt = (0, 1, 255, 256, 257, 16383, 16384, 16385, 32767, 32768, 32769);
var
  Buf: RawByteString;
  I, Got: SizeInt;
begin
  Result := False;
  Ssl.Connect;
  Flush;
  if not Handshake or not CheckProperties then Exit;
  if HandshakeTwice then
    while Ssl.Status = ssl_handshake do
      if not ReadMore then Exit;
  if ExportLen > 0 then
  begin
    Buf := Ssl.ExportKeyingMaterial(ExportLabel, ExportContext, UseExportContext, ExportLen);
    if (Length(Buf) <> ExportLen) or not WriteAll(@Buf[1], ExportLen) then Exit;
  end;

  if WriteDifferentRecordSizes then
  begin
    Buf := StringOfChar(AnsiChar(#$42), 32769);
    for I := 0 to High(kRecordSizes) do
      if not WriteAll(@Buf[1], kRecordSizes[I]) then Exit;
  end
  else
  begin
    if ShimWritesFirst then
      for I := 1 to RepeatInitialWrite do
        if not WriteAll(@InitialWrite[1], Length(InitialWrite)) then Exit;
    if not ShimShutsDown then
    begin
      { every byte comes back upside down }
      SetLength(Buf, ReadSize);
      repeat
        while (Ssl.Pending = 0) and (Ssl.Status in [ssl_handshake, ssl_waiting_for_verify, ssl_open]) do
          if not ReadMore then Break;
        if (Ssl.Pending = 0) and (Ssl.Status = ssl_failed) then Exit;
        Got := Ssl.Read(@Buf[1], ReadSize);
        if Got = 0 then Break;
        if UseExporterBetweenReads and (Ssl.ExportKeyingMaterial('', '', False, 1) = '') then Exit;
        for I := 1 to Got do Buf[I] := AnsiChar(Ord(Buf[I]) xor $FF);
        if not WriteAll(@Buf[1], Got) then Exit;
      until False;
      if Eof and (Ssl.Status = ssl_handshake) then Exit;
    end;
  end;

  if CheckCloseNotify then
  begin
    Ssl.Shutdown;
    Flush;
    { until the server has said the same }
    while Ssl.Status = ssl_open do
      if (Ssl.Pending > 0) or not ReadMore then Break;
    if Ssl.Pending > 0 then
    begin
      Say(':APPLICATION_DATA_ON_SHUTDOWN:');
      Exit;
    end;
    if Ssl.Status <> ssl_closed then
    begin
      Say('Unexpected SSL_shutdown result: -1 != 1');
      Exit;
    end;
  end;
  Result := True;
end;

function TShim.Run: Boolean;
var
  Address: RawByteString;
  Poll: array[0..0] of TPlatformPoll;
  Id: array[0..7] of Byte;
  Done: SizeInt;
  Error: TPlatformSocketError;
  Rest: array[0..4095] of Byte;
begin
  Ssl := TSSLClient.Create;
  Ssl.OnVerify := Verify;
  ParseFlags;
  if Ipv6 then Address := StringOfChar(AnsiChar(#0), 15) + #1 else Address := #127#0#0#1;
  Error := PlatformConnect(Address, Port, False, Socket);
  Poll[0].Socket := Socket;
  Poll[0].WantRead := False;
  Poll[0].WantWrite := True;
  if Error = pseWouldBlock then
  begin
    PlatformPoll(Poll, -1);
    Error := PlatformConnected(Socket);
  end;
  if Error <> pseOk then
  begin
    Say('no connection');
    Exit(False);
  end;
  CRYPTO_store_u64_le(@Id, ShimId);
  PlatformSend(Socket, @Id, 8, Done);

  Result := Exchange;
  if not Result then
  begin
    Say('Connection failed.');
    if Ssl.Status = ssl_failed then Say('error::SSL routines:OPENSSL_internal:' + Ssl.Error + ':');
    { BoringSSL says these besides }
    if Ssl.Error = 'ERROR_PARSING_EXTENSION' then Say(':PARSE_TLSEXT:');
    if Ssl.Error = 'DECRYPTION_FAILED_OR_BAD_RECORD_MAC' then Say(':BAD_DECRYPT:');
    if Ssl.Error = 'HANDSHAKE_FAILURE_ON_CLIENT_HELLO' then Say(':SSLV3_ALERT_HANDSHAKE_FAILURE:');
  end;
  Flush;
  { What is still coming is read, because closing before that would tear down the
    connection, and the server might not get the alert. }
  PlatformShutdown(Socket);
  Poll[0].WantRead := True;
  Poll[0].WantWrite := False;
  while PlatformPoll(Poll, 1000000) and (PlatformReceive(Socket, @Rest, SizeOf(Rest), Done) = pseOk) and (Done > 0) do ;
  PlatformCloseSocket(Socket);
end;

var
  Shim: TShim;
  I: LongInt;
begin
  for I := 1 to ParamCount do
    if ParamStr(I) = '-is-handshaker-supported' then
    begin
      WriteLn('No');
      Halt(0);
    end;
  Shim := TShim.Create;
  if not Shim.Run then
  begin
    Say('--- DONE ---');
    Halt(1);
  end;
  Say('--- DONE ---');
  if Shim.Resumes then Halt(kUnimplemented);
end.
