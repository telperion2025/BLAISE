{ boringssl.ssl - TLS, the secret and unchanged way to a server: version 1.3
  (RFC 8446) and 1.2 (RFC 5246), as the client.
  Ported from ssl/handshake_client.cc, tls13_client.cc, tls13_both.cc,
  tls13_enc.cc, t1_enc.cc, handshake.cc, extensions.cc, tls_record.cc, s3_both.cc,
  s3_pkt.cc, ssl_aead_ctx.cc, ssl_key_share.cc, ssl_transcript.cc, ssl_privkey.cc
  and ssl_cert.cc of BoringSSL. Copyright 1995-2016 The OpenSSL Project Authors,
  2002 Oracle and/or its affiliates, and 2014-2018 The BoringSSL Authors; Pascal
  version copyright (c) 2026 Andrew Christison. Apache License 2.0, see
  licences/apache-2.0.txt.

  How the two sides come to an agreement in TLS 1.3:

    client                                server
    ClientHello: what it can do,
      and its halves of new keys   ---->
                                          ServerHello: what is chosen, its half
                                          -- from here on all is encrypted --
                                          EncryptedExtensions
                                          (CertificateRequest)
                                          Certificate: who it is
                                          CertificateVerify: signs all the above
                                   <----  Finished: a checksum of all the above
    (Certificate)
    Finished                       ---->
                    data in both directions, with new keys

  Whoever only listens knows both halves, but not the secret, which needs one of
  the private keys too. Whoever changes something is found out by the Finished
  messages, and whoever pretends to be the server cannot sign. If the server does
  not like any of the halves, it answers with a HelloRetryRequest, and the client
  begins again with the one that it wants. In TLS 1.2 the client waits for the
  certificate and the server's half before it sends its own, so it takes one more
  round trip.

  What is different here:
  - The object neither reads nor writes any connection. What came from the server is
    given to Receive, and what must go there is taken with TakeOutput. So the same
    code works with whatever the system has, and can be tested without any.
  - There is only the client. It knows no TLS 1.0 and 1.1, which no browser speaks
    any more, no DTLS and no QUIC.
  - The old ways of TLS 1.2 are left out: secrets encrypted with RSA, by which
    whoever finds the server's key later can read everything, and CBC, which has been
    broken several times. Chrome still offers a few, last in its list.
  - Sessions are not resumed: every connection agrees anew.
  - Left out: certificates of the client (it says that it has none), Encrypted Client
    Hello, delegated credentials, raw public keys, and renegotiation, which a server
    of TLS 1.2 may ask for and is refused. }
unit boringssl.ssl;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$implicitexceptions off}

interface

uses
  boringssl.digest, boringssl.aead, boringssl.curve25519, boringssl.mlkem, boringssl.bytestring, boringssl.evp;

const
  TLS1_2_VERSION = $0303;
  TLS1_3_VERSION = $0304;

  { ---- groups, in which the halves of keys are made ---- }
  SSL_GROUP_SECP256R1 = $0017;
  SSL_GROUP_SECP384R1 = $0018;
  SSL_GROUP_SECP521R1 = $0019;
  SSL_GROUP_X25519 = $001D;
  { X25519 and ML-KEM together: safe as long as one of them is, even against the
    computers that may break the first one day }
  SSL_GROUP_X25519_MLKEM768 = $11EC;

  { ---- ways to sign ---- }
  SSL_SIGN_RSA_PKCS1_SHA1 = $0201;
  SSL_SIGN_RSA_PKCS1_SHA256 = $0401;
  SSL_SIGN_RSA_PKCS1_SHA384 = $0501;
  SSL_SIGN_RSA_PKCS1_SHA512 = $0601;
  SSL_SIGN_ECDSA_SHA1 = $0203;
  SSL_SIGN_ECDSA_SECP256R1_SHA256 = $0403;
  SSL_SIGN_ECDSA_SECP384R1_SHA384 = $0503;
  SSL_SIGN_ECDSA_SECP521R1_SHA512 = $0603;
  SSL_SIGN_RSA_PSS_RSAE_SHA256 = $0804;
  SSL_SIGN_RSA_PSS_RSAE_SHA384 = $0805;
  SSL_SIGN_RSA_PSS_RSAE_SHA512 = $0806;

  { ---- what an alert says ---- }
  SSL_AD_CLOSE_NOTIFY = 0;
  SSL_AD_UNEXPECTED_MESSAGE = 10;
  SSL_AD_BAD_RECORD_MAC = 20;
  SSL_AD_RECORD_OVERFLOW = 22;
  SSL_AD_HANDSHAKE_FAILURE = 40;
  SSL_AD_BAD_CERTIFICATE = 42;
  SSL_AD_CERTIFICATE_EXPIRED = 45;
  SSL_AD_CERTIFICATE_UNKNOWN = 46;
  SSL_AD_ILLEGAL_PARAMETER = 47;
  SSL_AD_UNKNOWN_CA = 48;
  SSL_AD_DECODE_ERROR = 50;
  SSL_AD_DECRYPT_ERROR = 51;
  SSL_AD_PROTOCOL_VERSION = 70;
  SSL_AD_INTERNAL_ERROR = 80;
  SSL_AD_USER_CANCELLED = 90;
  SSL_AD_NO_RENEGOTIATION = 100;
  SSL_AD_MISSING_EXTENSION = 109;
  SSL_AD_UNSUPPORTED_EXTENSION = 110;
  SSL_AD_CERTIFICATE_REQUIRED = 116;

  { Brotli's number for the compression of certificates }
  TLSEXT_cert_compression_brotli = 2;

type
  TWordArray = array of Word;
  TByteStringArray = array of RawByteString;

  TSSLClient = class;

  { what whoever checks the server's certificate says: it is good, it is not, or it
    will be known later, when Resume is called }
  TSSLVerifyResult = (ssl_verify_ok, ssl_verify_invalid, ssl_verify_retry);
  { Client.PeerCertificates has them. For ssl_verify_invalid Alert may be changed. }
  TSSLVerifyCallback = function(Client: TSSLClient; var Alert: Byte): TSSLVerifyResult of object;
  { unpacks Data, which must give Len bytes; False if it does not }
  TSSLCertDecompress = function(const Data: RawByteString; Len: SizeInt; out Unpacked: RawByteString): Boolean;
  TSSLCertDecompressor = record
    AlgId: Word;
    Decompress: TSSLCertDecompress;
  end;

  TSSLStatus = (
    { they are still coming to an agreement }
    ssl_handshake,
    { the check of the certificate was put off }
    ssl_waiting_for_verify,
    { data can go in both directions }
    ssl_open,
    { the server has said that nothing more comes; there may be data left to read }
    ssl_closed,
    { Error says why. The alert to the server is in the output. }
    ssl_failed);

  { which cipher protects the connection, and which hash is used for everything else }
  TSSLCipher = record
    Id: Word;
    Aead: TEVP_AEAD;
    Prf: TEVP_MD;
    { of TLS 1.2: what kind of key signs. In TLS 1.3 that is agreed apart. }
    Auth: TEVP_PKEY_Kind;
    IsTls13: Boolean;
    Name: PAnsiChar;
  end;
  PSSLCipher = ^TSSLCipher;

  { ---- what the object needs for itself ---- }

  { the keys for one direction, and how many records went that way }
  TSSLAeadContext = record
    { False as long as nothing is encrypted }
    Active: Boolean;
    IsTls13: Boolean;
    Ctx: TEVP_AEAD_CTX;
    { AES-GCM in TLS 1.2 has 4 fixed bytes, and 8 that are sent with each record. The
      others mix the number of the record into 12 bytes. }
    FixedNonce: array[0..11] of Byte;
    HasExplicitNonce: Boolean;
    Sequence: QWord;
  end;

  { our private half of a key for one group }
  TSSLKeyShare = record
    Group: Word;
    X25519Key: TX25519Key;
    EcKey: RawByteString;
    MlKemKey: array of TMLKEM768_private_key;
  end;

  { an extension that may be there, for ParseExtensions }
  TSSLExtension = record
    ExtType: Word;
    { whether it may come now at all }
    Allowed: Boolean;
    Present: Boolean;
    Data: TCBS;
  end;

  TSSLOpenResult = (ssl_open_success, ssl_open_discard, ssl_open_partial, ssl_open_close_notify, ssl_open_error);
  TSSLWait = (ssl_hs_ok, ssl_hs_error, ssl_hs_read_message, ssl_hs_read_change_cipher_spec, ssl_hs_certificate_verify);

  TSSLClientState = (
    state_start,
    state_read_server_hello,
    { TLS 1.2 }
    state12_read_certificate, state12_read_certificate_status, state12_verify_certificate,
    state12_read_key_exchange, state12_read_certificate_request, state12_read_hello_done,
    state12_send_second_flight, state12_read_change_cipher_spec, state12_read_finished,
    { TLS 1.3 }
    state13_read_hello_retry_request, state13_read_server_hello, state13_read_encrypted_extensions,
    state13_read_certificate_request, state13_read_certificate, state13_verify_certificate,
    state13_read_certificate_verify, state13_read_finished,
    state_done);

  TSSLClient = class
  private
    FStatus: TSSLStatus;
    FError: RawByteString;
    FState: TSSLClientState;

    { ---- what comes and goes ---- }
    { records from the server, of which the first FInPos bytes are done with }
    FIn: RawByteString;
    FInPos: SizeInt;
    { records for the server }
    FOut: RawByteString;
    { messages from the server that are not done with, out of their records }
    FMessages: RawByteString;
    { messages for the server that wait for others, so that they share one record }
    FPendingMessages: RawByteString;
    { data from the server that nobody has read yet, and how much of it was }
    FPlain: RawByteString;
    FPlainPos: SizeInt;
    FRead, FWrite: TSSLAeadContext;
    { 0 as long as the server has not chosen }
    FVersion: Word;
    FWriteClosed: Boolean;
    { records without anything in them, warnings, and new keys: only so many are
      suffered, because they cost us work and the server nothing }
    FEmptyRecords, FWarningAlerts, FKeyUpdates: LongInt;
    { an answer to a KeyUpdate waits to be sent with the next data }
    FKeyUpdatePending: Boolean;

    { ---- the agreement ---- }
    FClientRandom, FServerRandom, FSessionId: RawByteString;
    { all messages so far: as they are until the hash is known, and then hashed }
    FTranscript: RawByteString;
    FHash: TEVP_MD_CTX;
    FHashing: Boolean;
    FCipher: PSSLCipher;
    FKeyShares: array of TSSLKeyShare;
    { the same halves as they are sent }
    FKeyShareBytes: RawByteString;
    FCookie: RawByteString;
    { which extensions were sent, by their place in the list }
    FSentExtensions: LongWord;
    FExtensionOrder: array of Byte;
    FGreaseSeed: array[0..5] of Byte;
    FUsedHelloRetryRequest: Boolean;
    FExtendedMasterSecret, FCertificateStatusExpected, FCertRequest: Boolean;
    FGroup: Word;
    FPeerSignatureAlgorithm: Word;
    { the server's half in TLS 1.2 }
    FPeerKey: RawByteString;
    FPeerPubkey: TEVP_PKEY;
    FAlpnSelected: RawByteString;
    FOcspResponse, FSctList: RawByteString;
    { TLS 1.2 }
    FMasterSecret: RawByteString;
    { TLS 1.3: the secret from which the next ones are made, and those of traffic }
    FSecret, FClientHandshakeSecret, FServerHandshakeSecret, FClientTrafficSecret, FServerTrafficSecret,
      FExporterSecret: RawByteString;

    procedure Fail(const Reason: RawByteString; Alert: LongInt);
    procedure SendAlert(Level, Description: Byte);

    { records }
    procedure SealRecord(RecordType: Byte; P: PByte; Len: SizeInt);
    procedure SealRecords(RecordType: Byte; P: PByte; Len: SizeInt);
    function OpenRecord(out RecordType: Byte; out P: PByte; out Len: SizeInt): TSSLOpenResult;
    function ProcessAlert(P: PByte; Len: SizeInt): TSSLOpenResult;
    procedure SetKeys(var Direction: TSSLAeadContext; const Key, Nonce: RawByteString);
    procedure SetTrafficKeys13(var Direction: TSSLAeadContext; const TrafficSecret: RawByteString);
    procedure ChangeCipherState12(var Direction: TSSLAeadContext; FromServer: Boolean);

    { messages }
    function GetMessage(out MessageType: Byte; out Body, Raw: TCBS): Boolean;
    procedure NextMessage;
    function MessageTooLong: Boolean;
    function HasMoreMessages: Boolean;
    function CheckMessageType(MessageType, Wanted: Byte): Boolean;
    procedure AddMessage(MessageType: Byte; const Body: TCBB);
    procedure AddChangeCipherSpec;
    procedure FlushMessages;
    procedure HashMessage(const Raw: TCBS);
    procedure InitHash;
    function TranscriptHash: RawByteString;

    { the ClientHello }
    function GreaseValue(Index: LongInt): Word;
    procedure SetupKeyShares(OnlyGroup: Word);
    procedure SetupExtensionOrder;
    procedure AddExtension(Index: LongInt; var Cbb: TCBB);
    procedure SendClientHello;
    function IsGroupOffered(Group: Word): Boolean;
    function IsAlpnOffered(const Protocol: RawByteString): Boolean;

    { what the server says }
    function ParseExtensions(Extensions: TCBS; var Wanted: array of TSSLExtension; IgnoreUnknown: Boolean): Boolean;
    function ParseServerExtensions(Extensions: TCBS): Boolean;
    function ParseServerExtension(Index: LongInt; Present: Boolean; Contents: TCBS; out Alert: Byte;
      out Reason: RawByteString): Boolean;
    function DecapsulateKey(var Share: TSSLKeyShare; const Peer: TCBS; out Secret: RawByteString): Boolean;
    function CheckSignatureAlgorithm(SigAlg: Word): Boolean;
    function VerifySignature(SigAlg: Word; const Signature: TCBS; const Signed: RawByteString): Boolean;
    function VerifyCertificates: TSSLWait;
    function ParseSignatureAlgorithms(Cbs: TCBS): Boolean;
    function ParseCaList(var Cbs: TCBS; out Count: LongInt): Boolean;

    { TLS 1.3 }
    procedure AdvanceSecret(const Input: RawByteString);
    function DeriveSecret(const ALabel: RawByteString): RawByteString;
    function FinishedMac13(const TrafficSecret: RawByteString): RawByteString;
    function ProcessCertificate13(MessageType: Byte; Body: TCBS): Boolean;
    function PostHandshake13(MessageType: Byte; Body: TCBS): Boolean;

    function GetExtendedMasterSecret: Boolean;
    function DoHandshake: TSSLWait;
    function StartConnect: TSSLWait;
    function ReadServerHello: TSSLWait;
    function ReadCertificate12: TSSLWait;
    function ReadCertificateStatus12: TSSLWait;
    function ReadKeyExchange12: TSSLWait;
    function ReadCertificateRequest12: TSSLWait;
    function ReadHelloDone12: TSSLWait;
    function SendSecondFlight12: TSSLWait;
    function ReadFinished12: TSSLWait;
    function ReadHelloRetryRequest13: TSSLWait;
    function ReadServerHello13: TSSLWait;
    function ReadEncryptedExtensions13: TSSLWait;
    function ReadCertificateRequest13: TSSLWait;
    function ReadCertificate13: TSSLWait;
    function ReadCertificateVerify13: TSSLWait;
    function ReadFinished13: TSSLWait;
    procedure Run;
  public
    { ---- to be set before Connect ---- }
    { the name that is sent, so that a computer with many sites knows which one is
      wanted; '' for none, as for numbers }
    Hostname: RawByteString;
    { 'h2' and 'http/1.1', the best first }
    AlpnProtocols: TByteStringArray;
    MinVersion, MaxVersion: Word;
    { groups and ways to sign, the best first }
    Groups, VerifySigAlgs: TWordArray;
    { Values that mean nothing are mixed in, and the extensions are sent in a random
      order. Servers then learn to pass over what they don't know, and the next version
      of TLS will not be held up by those that never had to. }
    GreaseEnabled, PermuteExtensions: Boolean;
    { whether to ask the server for a recent note that its certificate is still good,
      and for the signatures of the public logs }
    OcspStapling, SignedCertTimestamps: Boolean;
    { Data may be sent in TLS 1.2 before the server's Finished has come: that saves a
      round trip. }
    FalseStart: Boolean;
    { Whether servers of TLS 1.2 are spoken to that do not know RFC 5746, which closes a
      hole in renegotiation. Chrome does. }
    LegacyServerConnect: Boolean;
    CertDecompressors: array of TSSLCertDecompressor;
    { nobody is trusted without it }
    OnVerify: TSSLVerifyCallback;

    { ---- to be read afterwards ---- }
    { the server's own first }
    PeerCertificates: TByteStringArray;

    { with what Chrome offers }
    constructor Create;
    { begins: the first message is in the output }
    procedure Connect;
    { what has come from the server }
    procedure Receive(P: Pointer; Len: SizeInt);
    { goes on after the certificate has been checked }
    procedure Resume;
    { what must be sent to the server now, and forgets it }
    function TakeOutput: RawByteString;
    function HasOutput: Boolean;
    { Data for the server; only if CanWrite. }
    procedure Write(P: Pointer; Len: SizeInt);
    { takes at most MaxLen bytes that the server has sent }
    function Read(P: Pointer; MaxLen: SizeInt): SizeInt;
    function Pending: SizeInt;
    { says that no more data comes }
    procedure Shutdown;
    function CanWrite: Boolean;
    { a secret of both sides for other uses, RFC 8446, 7.5; '' if there is none yet }
    function ExportKeyingMaterial(const ALabel, Context: RawByteString; UseContext: Boolean;
      Len: LongInt): RawByteString;

    property Status: TSSLStatus read FStatus;
    { BoringSSL's name for what went wrong }
    property Error: RawByteString read FError;
    property Version: Word read FVersion;
    property Cipher: PSSLCipher read FCipher;
    { the protocol the server has chosen, or '' }
    property AlpnSelected: RawByteString read FAlpnSelected;
    property Group: Word read FGroup;
    property PeerSignatureAlgorithm: Word read FPeerSignatureAlgorithm;
    property UsedHelloRetryRequest: Boolean read FUsedHelloRetryRequest;
    property ExtendedMasterSecret: Boolean read GetExtendedMasterSecret;
    property OcspResponse: RawByteString read FOcspResponse;
    property SctList: RawByteString read FSctList;
  end;

implementation

uses blaise.platform, boringssl.internal, boringssl.hmac, boringssl.ec;

const
  { ---- kinds of records ---- }
  SSL3_RT_CHANGE_CIPHER_SPEC = 20;
  SSL3_RT_ALERT = 21;
  SSL3_RT_HANDSHAKE = 22;
  SSL3_RT_APPLICATION_DATA = 23;
  SSL3_RT_HEADER_LENGTH = 5;
  { how much is in a record at most, and how much more encryption may add }
  SSL3_RT_MAX_PLAIN_LENGTH = 16384;
  SSL3_RT_MAX_ENCRYPTED_LENGTH = 16384 + 256 + 64;

  { ---- kinds of messages ---- }
  SSL3_MT_HELLO_REQUEST = 0;
  SSL3_MT_CLIENT_HELLO = 1;
  SSL3_MT_SERVER_HELLO = 2;
  SSL3_MT_NEW_SESSION_TICKET = 4;
  SSL3_MT_ENCRYPTED_EXTENSIONS = 8;
  SSL3_MT_CERTIFICATE = 11;
  SSL3_MT_SERVER_KEY_EXCHANGE = 12;
  SSL3_MT_CERTIFICATE_REQUEST = 13;
  SSL3_MT_SERVER_HELLO_DONE = 14;
  SSL3_MT_CERTIFICATE_VERIFY = 15;
  SSL3_MT_CLIENT_KEY_EXCHANGE = 16;
  SSL3_MT_FINISHED = 20;
  SSL3_MT_CERTIFICATE_STATUS = 22;
  SSL3_MT_KEY_UPDATE = 24;
  SSL3_MT_COMPRESSED_CERTIFICATE = 25;
  { what stands for all messages before a HelloRetryRequest }
  SSL3_MT_MESSAGE_HASH = 254;

  { ---- extensions ---- }
  TLSEXT_TYPE_server_name = 0;
  TLSEXT_TYPE_status_request = 5;
  TLSEXT_TYPE_supported_groups = 10;
  TLSEXT_TYPE_ec_point_formats = 11;
  TLSEXT_TYPE_signature_algorithms = 13;
  TLSEXT_TYPE_alpn = 16;
  TLSEXT_TYPE_certificate_timestamp = 18;
  TLSEXT_TYPE_padding = 21;
  TLSEXT_TYPE_extended_master_secret = 23;
  TLSEXT_TYPE_cert_compression = 27;
  TLSEXT_TYPE_early_data = 42;
  TLSEXT_TYPE_supported_versions = 43;
  TLSEXT_TYPE_cookie = 44;
  TLSEXT_TYPE_psk_key_exchange_modes = 45;
  TLSEXT_TYPE_certificate_authorities = 47;
  TLSEXT_TYPE_key_share = 51;
  TLSEXT_TYPE_tls_flags = 62;
  TLSEXT_TYPE_renegotiate = $FF01;

  { those that a ClientHello may have, in the order without permutation }
  kExtensions: array[0..13] of Word = (
    TLSEXT_TYPE_server_name, TLSEXT_TYPE_extended_master_secret, TLSEXT_TYPE_renegotiate,
    TLSEXT_TYPE_supported_groups, TLSEXT_TYPE_ec_point_formats, TLSEXT_TYPE_alpn, TLSEXT_TYPE_status_request,
    TLSEXT_TYPE_signature_algorithms, TLSEXT_TYPE_certificate_timestamp, TLSEXT_TYPE_key_share,
    TLSEXT_TYPE_psk_key_exchange_modes, TLSEXT_TYPE_supported_versions, TLSEXT_TYPE_cookie,
    TLSEXT_TYPE_cert_compression);

  { Which of the values without meaning is for what }
  ssl_grease_cipher = 0;
  ssl_grease_group = 1;
  ssl_grease_extension1 = 2;
  ssl_grease_extension2 = 3;
  ssl_grease_version = 4;

  { ChaCha20 before AES, as Chrome has it on processors that have no instructions for
    AES: there it is several times as fast }
  kCiphers: array[0..8] of TSSLCipher = (
    (Id: $1303; Aead: TEVP_AEAD.chacha20_poly1305; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_NONE; IsTls13: True;
      Name: 'TLS_CHACHA20_POLY1305_SHA256'),
    (Id: $1301; Aead: TEVP_AEAD.aes_128_gcm; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_NONE; IsTls13: True;
      Name: 'TLS_AES_128_GCM_SHA256'),
    (Id: $1302; Aead: TEVP_AEAD.aes_256_gcm; Prf: TEVP_MD.sha384; Auth: EVP_PKEY_NONE; IsTls13: True;
      Name: 'TLS_AES_256_GCM_SHA384'),
    (Id: $CCA9; Aead: TEVP_AEAD.chacha20_poly1305; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_EC; IsTls13: False;
      Name: 'TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256'),
    (Id: $CCA8; Aead: TEVP_AEAD.chacha20_poly1305; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_RSA; IsTls13: False;
      Name: 'TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256'),
    (Id: $C02B; Aead: TEVP_AEAD.aes_128_gcm; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_EC; IsTls13: False;
      Name: 'TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256'),
    (Id: $C02F; Aead: TEVP_AEAD.aes_128_gcm; Prf: TEVP_MD.sha256; Auth: EVP_PKEY_RSA; IsTls13: False;
      Name: 'TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256'),
    (Id: $C02C; Aead: TEVP_AEAD.aes_256_gcm; Prf: TEVP_MD.sha384; Auth: EVP_PKEY_EC; IsTls13: False;
      Name: 'TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384'),
    (Id: $C030; Aead: TEVP_AEAD.aes_256_gcm; Prf: TEVP_MD.sha384; Auth: EVP_PKEY_RSA; IsTls13: False;
      Name: 'TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384'));

  { a ServerHello with this in the place of the random bytes is a HelloRetryRequest }
  kHelloRetryRequest: RawByteString =
    #$CF#$21#$AD#$74#$E5#$9A#$61#$11#$BE#$1D#$8C#$02#$1E#$65#$B8#$91#$C2#$A2#$11#$16#$7A#$BB#$8C#$5E#$07#$9E#$09#$E2 +
    #$C8#$A8#$33#$9C;
  { A server that knows a newer version than the one it chose has one of these at the
    end of its random bytes. If we had offered the newer one, somebody in between has
    taken it out. The last is an old mistake of Java, but means the same. }
  kTLS12DowngradeRandom: RawByteString = 'DOWNGRD'#0;
  kTLS13DowngradeRandom: RawByteString = 'DOWNGRD'#1;
  kJDK11DowngradeRandom: RawByteString = #$ED#$BF#$B4#$A8#$C2#$47#$10#$FF;

  { how much is suffered }
  kMaxEmptyRecords = 32;
  kMaxWarningAlerts = 4;
  kMaxKeyUpdates = 32;
  { how long all certificates may be }
  kMaxCertList = 100 * 1024;

type
  TSigAlgInfo = record
    SigAlg: Word;
    Kind: TEVP_PKEY_Kind;
    Algorithm: TSignatureAlgorithm;
    { of TLS 1.3, where every curve has its own hash }
    Curve: TEC_Curve;
    Tls13Ok: Boolean;
    { for PSS: how long the key must be at least, in bits }
    MinBits: LongInt;
  end;

const
  kSigAlgs: array[0..10] of TSigAlgInfo = (
    (SigAlg: SSL_SIGN_RSA_PKCS1_SHA1; Kind: EVP_PKEY_RSA; Algorithm: kRsaPkcs1Sha1; Curve: TEC_Curve.P256;
      Tls13Ok: False; MinBits: 0),
    (SigAlg: SSL_SIGN_RSA_PKCS1_SHA256; Kind: EVP_PKEY_RSA; Algorithm: kRsaPkcs1Sha256; Curve: TEC_Curve.P256;
      Tls13Ok: False; MinBits: 0),
    (SigAlg: SSL_SIGN_RSA_PKCS1_SHA384; Kind: EVP_PKEY_RSA; Algorithm: kRsaPkcs1Sha384; Curve: TEC_Curve.P256;
      Tls13Ok: False; MinBits: 0),
    (SigAlg: SSL_SIGN_RSA_PKCS1_SHA512; Kind: EVP_PKEY_RSA; Algorithm: kRsaPkcs1Sha512; Curve: TEC_Curve.P256;
      Tls13Ok: False; MinBits: 0),
    (SigAlg: SSL_SIGN_ECDSA_SHA1; Kind: EVP_PKEY_EC; Algorithm: kEcdsaSha1; Curve: TEC_Curve.P256;
      Tls13Ok: False; MinBits: 0),
    (SigAlg: SSL_SIGN_ECDSA_SECP256R1_SHA256; Kind: EVP_PKEY_EC; Algorithm: kEcdsaSha256; Curve: TEC_Curve.P256;
      Tls13Ok: True; MinBits: 0),
    (SigAlg: SSL_SIGN_ECDSA_SECP384R1_SHA384; Kind: EVP_PKEY_EC; Algorithm: kEcdsaSha384; Curve: TEC_Curve.P384;
      Tls13Ok: True; MinBits: 0),
    (SigAlg: SSL_SIGN_ECDSA_SECP521R1_SHA512; Kind: EVP_PKEY_EC; Algorithm: kEcdsaSha512; Curve: TEC_Curve.P521;
      Tls13Ok: True; MinBits: 0),
    (SigAlg: SSL_SIGN_RSA_PSS_RSAE_SHA256; Kind: EVP_PKEY_RSA; Algorithm: kRsaPssSha256; Curve: TEC_Curve.P256;
      Tls13Ok: True; MinBits: (2 * 32 + 2) * 8 - 7),
    (SigAlg: SSL_SIGN_RSA_PSS_RSAE_SHA384; Kind: EVP_PKEY_RSA; Algorithm: kRsaPssSha384; Curve: TEC_Curve.P256;
      Tls13Ok: True; MinBits: (2 * 48 + 2) * 8 - 7),
    (SigAlg: SSL_SIGN_RSA_PSS_RSAE_SHA512; Kind: EVP_PKEY_RSA; Algorithm: kRsaPssSha512; Curve: TEC_Curve.P256;
      Tls13Ok: True; MinBits: (2 * 64 + 2) * 8 - 7));

{ the name that BoringSSL gives to an alert that has come }
function AlertName(Description: Byte): RawByteString;
begin
  case Description of
    10: Result := 'SSLV3_ALERT_UNEXPECTED_MESSAGE';
    20: Result := 'SSLV3_ALERT_BAD_RECORD_MAC';
    21: Result := 'TLSV1_ALERT_DECRYPTION_FAILED';
    22: Result := 'TLSV1_ALERT_RECORD_OVERFLOW';
    30: Result := 'SSLV3_ALERT_DECOMPRESSION_FAILURE';
    40: Result := 'SSLV3_ALERT_HANDSHAKE_FAILURE';
    41: Result := 'SSLV3_ALERT_NO_CERTIFICATE';
    42: Result := 'SSLV3_ALERT_BAD_CERTIFICATE';
    43: Result := 'SSLV3_ALERT_UNSUPPORTED_CERTIFICATE';
    44: Result := 'SSLV3_ALERT_CERTIFICATE_REVOKED';
    45: Result := 'SSLV3_ALERT_CERTIFICATE_EXPIRED';
    46: Result := 'SSLV3_ALERT_CERTIFICATE_UNKNOWN';
    47: Result := 'SSLV3_ALERT_ILLEGAL_PARAMETER';
    48: Result := 'TLSV1_ALERT_UNKNOWN_CA';
    49: Result := 'TLSV1_ALERT_ACCESS_DENIED';
    50: Result := 'TLSV1_ALERT_DECODE_ERROR';
    51: Result := 'TLSV1_ALERT_DECRYPT_ERROR';
    70: Result := 'TLSV1_ALERT_PROTOCOL_VERSION';
    71: Result := 'TLSV1_ALERT_INSUFFICIENT_SECURITY';
    80: Result := 'TLSV1_ALERT_INTERNAL_ERROR';
    86: Result := 'TLSV1_ALERT_INAPPROPRIATE_FALLBACK';
    90: Result := 'TLSV1_ALERT_USER_CANCELLED';
    100: Result := 'TLSV1_ALERT_NO_RENEGOTIATION';
    110: Result := 'TLSV1_ALERT_UNSUPPORTED_EXTENSION';
    112: Result := 'TLSV1_ALERT_UNRECOGNIZED_NAME';
    116: Result := 'TLSV1_ALERT_CERTIFICATE_REQUIRED';
    120: Result := 'TLSV1_ALERT_NO_APPLICATION_PROTOCOL';
  else
    Result := 'UNKNOWN_ALERT';
  end;
end;

function RandomBytes(Len: SizeInt): RawByteString;
begin
  SetLength(Result, Len);
  { without good random numbers nothing here is secret }
  if not PlatformRandom(@Result[1], Len) then System.Error(reInvalidOp);
end;

function FindCipher(Id: Word): PSSLCipher;
var I: LongInt;
begin
  for I := 0 to High(kCiphers) do
    if kCiphers[I].Id = Id then Exit(@kCiphers[I]);
  Result := nil;
end;

function FindSigAlg(SigAlg: Word): LongInt;
begin
  for Result := 0 to High(kSigAlgs) do
    if kSigAlgs[Result].SigAlg = SigAlg then Exit;
  Result := -1;
end;

function NewExtension(ExtType: Word; Allowed: Boolean): TSSLExtension;
begin
  Result.ExtType := ExtType;
  Result.Allowed := Allowed;
  Result.Present := False;
  CBS_init(Result.Data, nil, 0);
end;

{ ---- the object ---- }

constructor TSSLClient.Create;
begin
  MinVersion := TLS1_2_VERSION;
  MaxVersion := TLS1_3_VERSION;
  Groups := TWordArray.Create(SSL_GROUP_X25519_MLKEM768, SSL_GROUP_X25519, SSL_GROUP_SECP256R1, SSL_GROUP_SECP384R1);
  VerifySigAlgs := TWordArray.Create(SSL_SIGN_ECDSA_SECP256R1_SHA256, SSL_SIGN_RSA_PSS_RSAE_SHA256,
    SSL_SIGN_RSA_PKCS1_SHA256, SSL_SIGN_ECDSA_SECP384R1_SHA384, SSL_SIGN_RSA_PSS_RSAE_SHA384,
    SSL_SIGN_RSA_PKCS1_SHA384, SSL_SIGN_RSA_PSS_RSAE_SHA512, SSL_SIGN_RSA_PKCS1_SHA512);
  GreaseEnabled := True;
  PermuteExtensions := True;
  FalseStart := True;
  LegacyServerConnect := True;
end;

{ Ends everything. Only the first reason counts. }
procedure TSSLClient.Fail(const Reason: RawByteString; Alert: LongInt);
begin
  if FStatus = ssl_failed then Exit;
  FError := Reason;
  if Alert > 0 then SendAlert(2, Alert);
  FStatus := ssl_failed;
  FWriteClosed := True;
end;

procedure TSSLClient.SendAlert(Level, Description: Byte);
var Bytes: array[0..1] of Byte;
begin
  if FWriteClosed then Exit;
  Bytes[0] := Level;
  Bytes[1] := Description;
  { messages that wait are not sent any more: the original forgets them as well }
  FPendingMessages := '';
  SealRecord(SSL3_RT_ALERT, @Bytes, 2);
  FWriteClosed := True;
end;

{ ---- records ----

  Everything goes in records: a byte that says what it is, two for a version, two for
  the length, and then the bytes. Once there are keys, these are encrypted, and a
  checksum of 16 bytes comes after them. }

{ Twelve bytes that are never the same for two records with one key: the number of the
  record is in them. Encrypting two records with the same ones would give both away. }
procedure MakeNonce(const Direction: TSSLAeadContext; out Nonce: array of Byte);
var
  I: LongInt;
  Sequence: array[0..7] of Byte;
begin
  CRYPTO_store_u64_be(@Sequence, Direction.Sequence);
  for I := 0 to 11 do Nonce[I] := Direction.FixedNonce[I];
  if Direction.HasExplicitNonce then
    for I := 0 to 7 do Nonce[4 + I] := Sequence[I]
  else
    for I := 0 to 7 do Nonce[4 + I] := Nonce[4 + I] xor Sequence[I];
end;

{ What is not secret but must not be changed either: in TLS 1.3 the head of the
  record; in 1.2 its number and its head, with the length without encryption. }
function MakeAdditionalData(const Direction: TSSLAeadContext; Header: PByte; PlainLen: SizeInt;
  out AD: array of Byte): LongInt;
var I: LongInt;
begin
  if Direction.IsTls13 then
  begin
    for I := 0 to 4 do AD[I] := Header[I];
    Exit(5);
  end;
  CRYPTO_store_u64_be(@AD[0], Direction.Sequence);
  for I := 0 to 2 do AD[8 + I] := Header[I];
  CRYPTO_store_u16_be(@AD[11], PlainLen);
  Result := 13;
end;

{ writes one record of at most 16384 bytes to the output }
procedure TSSLClient.SealRecord(RecordType: Byte; P: PByte; Len: SizeInt);
var
  Start, BodyLen: SizeInt;
  ExplicitNonceLen, ADLen: LongInt;
  RecordVersion: Word;
  Header, Body: PByte;
  Nonce: array[0..11] of Byte;
  AD: array[0..12] of Byte;
begin
  { the first message has the version of TLS 1.0, because very old servers want it }
  if FVersion = 0 then RecordVersion := $0301 else RecordVersion := TLS1_2_VERSION;
  ExplicitNonceLen := 0;
  BodyLen := Len;
  if FWrite.Active then
  begin
    { in TLS 1.3 the real kind of the record stands at the end of what is encrypted }
    if FWrite.IsTls13 then Inc(BodyLen);
    if FWrite.HasExplicitNonce then ExplicitNonceLen := 8;
    Inc(BodyLen, ExplicitNonceLen + EVP_AEAD_TAG_LEN);
  end;

  Start := System.Length(FOut);
  SetLength(FOut, Start + SSL3_RT_HEADER_LENGTH + BodyLen);
  Header := @FOut[Start + 1];
  Body := Header + SSL3_RT_HEADER_LENGTH;
  if FWrite.Active and FWrite.IsTls13 then Header[0] := SSL3_RT_APPLICATION_DATA else Header[0] := RecordType;
  CRYPTO_store_u16_be(Header + 1, RecordVersion);
  CRYPTO_store_u16_be(Header + 3, BodyLen);

  if not FWrite.Active then
  begin
    if Len > 0 then Move(P^, Body^, Len);
    Exit;
  end;

  MakeNonce(FWrite, Nonce);
  if ExplicitNonceLen > 0 then Move(Nonce[4], Body^, 8);
  Inc(Body, ExplicitNonceLen);
  if Len > 0 then Move(P^, Body^, Len);
  ADLen := MakeAdditionalData(FWrite, Header, Len, AD);
  if FWrite.IsTls13 then
  begin
    Body[Len] := RecordType;
    Inc(Len);
  end;
  EVP_AEAD_CTX_seal(FWrite.Ctx, Body, @Nonce, 12, Body, Len, @AD, ADLen);
  Inc(FWrite.Sequence);
end;

{ any number of bytes, in as many records as it takes }
procedure TSSLClient.SealRecords(RecordType: Byte; P: PByte; Len: SizeInt);
var Piece: SizeInt;
begin
  while Len > 0 do
  begin
    Piece := Len;
    if Piece > SSL3_RT_MAX_PLAIN_LENGTH then Piece := SSL3_RT_MAX_PLAIN_LENGTH;
    SealRecord(RecordType, P, Piece);
    Inc(P, Piece);
    Dec(Len, Piece);
  end;
end;

{ Takes the next record out of FIn and decrypts it where it is. P is good until the
  next one is opened. After ssl_open_error Fail has been called. }
function TSSLClient.OpenRecord(out RecordType: Byte; out P: PByte; out Len: SizeInt): TSSLOpenResult;
var
  Header: PByte;
  RecordVersion: Word;
  BodyLen, PlainLen, Limit: SizeInt;
  ADLen: LongInt;
  Nonce: array[0..11] of Byte;
  AD: array[0..12] of Byte;
  VersionOk: Boolean;
begin
  if MessageTooLong then
  begin
    Fail('EXCESSIVE_MESSAGE_SIZE', SSL_AD_ILLEGAL_PARAMETER);
    Exit(ssl_open_error);
  end;
  if System.Length(FIn) - FInPos < SSL3_RT_HEADER_LENGTH then Exit(ssl_open_partial);
  UniqueString(FIn);
  Header := @FIn[FInPos + 1];
  RecordType := Header[0];
  RecordVersion := CRYPTO_load_u16_be(Header + 1);
  BodyLen := CRYPTO_load_u16_be(Header + 3);

  { before there are keys any 3.x will do, which finds out servers that speak
    something else; afterwards it is always 3.3 }
  if FRead.Active then VersionOk := RecordVersion = TLS1_2_VERSION else VersionOk := RecordVersion shr 8 = 3;
  if not VersionOk then
  begin
    Fail('WRONG_VERSION_NUMBER', SSL_AD_PROTOCOL_VERSION);
    Exit(ssl_open_error);
  end;
  if BodyLen > SSL3_RT_MAX_ENCRYPTED_LENGTH then
  begin
    Fail('ENCRYPTED_LENGTH_TOO_LONG', SSL_AD_RECORD_OVERFLOW);
    Exit(ssl_open_error);
  end;
  if System.Length(FIn) - FInPos < SSL3_RT_HEADER_LENGTH + BodyLen then Exit(ssl_open_partial);
  P := Header + SSL3_RT_HEADER_LENGTH;
  Inc(FInPos, SSL3_RT_HEADER_LENGTH + BodyLen);

  { TLS 1.3 has no ChangeCipherSpec, but sends some for the sake of boxes in between
    that would not let it through otherwise. They mean nothing. }
  if (FVersion >= TLS1_3_VERSION) and (FState <> state_done) and (RecordType = SSL3_RT_CHANGE_CIPHER_SPEC) and
    (BodyLen = 1) and (P[0] = 1) then
  begin
    Inc(FEmptyRecords);
    if FEmptyRecords > kMaxEmptyRecords then
    begin
      Fail('TOO_MANY_EMPTY_FRAGMENTS', SSL_AD_UNEXPECTED_MESSAGE);
      Exit(ssl_open_error);
    end;
    Exit(ssl_open_discard);
  end;

  Len := BodyLen;
  if FRead.Active then
  begin
    MakeNonce(FRead, Nonce);
    PlainLen := BodyLen - EVP_AEAD_TAG_LEN;
    if FRead.HasExplicitNonce then
    begin
      Dec(PlainLen, 8);
      { the other side counts as it likes }
      if PlainLen >= 0 then Move(P[0], Nonce[4], 8);
      Inc(P, 8);
    end;
    if PlainLen >= 0 then ADLen := MakeAdditionalData(FRead, Header, PlainLen, AD) else ADLen := 0;
    if (PlainLen < 0) or
      not EVP_AEAD_CTX_open(FRead.Ctx, P, @Nonce, 12, P, PlainLen + EVP_AEAD_TAG_LEN, @AD, ADLen) then
    begin
      Fail('DECRYPTION_FAILED_OR_BAD_RECORD_MAC', SSL_AD_BAD_RECORD_MAC);
      Exit(ssl_open_error);
    end;
    Len := PlainLen;
    Inc(FRead.Sequence);
  end;

  Limit := SSL3_RT_MAX_PLAIN_LENGTH;
  if FRead.Active and FRead.IsTls13 then Inc(Limit);
  if Len > Limit then
  begin
    Fail('DATA_LENGTH_TOO_LONG', SSL_AD_RECORD_OVERFLOW);
    Exit(ssl_open_error);
  end;

  if FRead.Active and FRead.IsTls13 then
  begin
    if RecordType <> SSL3_RT_APPLICATION_DATA then
    begin
      Fail('INVALID_OUTER_RECORD_TYPE', SSL_AD_DECODE_ERROR);
      Exit(ssl_open_error);
    end;
    { from the end: zeros that only make it longer, so that nobody sees the real
      length, and then the real kind }
    repeat
      if Len = 0 then
      begin
        Fail('DECRYPTION_FAILED_OR_BAD_RECORD_MAC', SSL_AD_DECRYPT_ERROR);
        Exit(ssl_open_error);
      end;
      Dec(Len);
      RecordType := P[Len];
    until RecordType <> 0;
  end;

  if Len = 0 then
  begin
    Inc(FEmptyRecords);
    if FEmptyRecords > kMaxEmptyRecords then
    begin
      Fail('TOO_MANY_EMPTY_FRAGMENTS', SSL_AD_UNEXPECTED_MESSAGE);
      Exit(ssl_open_error);
    end;
  end;
  if RecordType = SSL3_RT_ALERT then Exit(ProcessAlert(P, Len));
  { nothing may come in the middle of a message }
  if (RecordType <> SSL3_RT_HANDSHAKE) and (FMessages <> '') then
  begin
    Fail('UNEXPECTED_RECORD', SSL_AD_UNEXPECTED_MESSAGE);
    Exit(ssl_open_error);
  end;
  if Len > 0 then
  begin
    FEmptyRecords := 0;
    FWarningAlerts := 0;
  end;
  Result := ssl_open_success;
end;

{ The other side has something to say about the connection itself: that it is over, a
  warning, or that something has gone wrong. }
function TSSLClient.ProcessAlert(P: PByte; Len: SizeInt): TSSLOpenResult;
begin
  Result := ssl_open_error;
  if Len <> 2 then
  begin
    Fail('BAD_ALERT', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  case P[0] of
    1:
    begin
      if P[1] = SSL_AD_CLOSE_NOTIFY then Exit(ssl_open_close_notify);
      { in TLS 1.3 there are no other warnings }
      if (FVersion >= TLS1_3_VERSION) and (P[1] <> SSL_AD_USER_CANCELLED) then
      begin
        Fail('BAD_ALERT', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      Inc(FWarningAlerts);
      if FWarningAlerts > kMaxWarningAlerts then
      begin
        Fail('TOO_MANY_WARNING_ALERTS', SSL_AD_UNEXPECTED_MESSAGE);
        Exit;
      end;
      Result := ssl_open_discard;
    end;
    { it has ended already, so there is nobody to answer }
    2:
      { it does not say what it did not like, but then it can only be the hello }
      if (P[1] = SSL_AD_HANDSHAKE_FAILURE) and (FState = state_read_server_hello) then
        Fail('HANDSHAKE_FAILURE_ON_CLIENT_HELLO', 0)
      else Fail(AlertName(P[1]), 0);
  else
    Fail('UNKNOWN_ALERT_TYPE', SSL_AD_ILLEGAL_PARAMETER);
  end;
end;

procedure TSSLClient.SetKeys(var Direction: TSSLAeadContext; const Key, Nonce: RawByteString);
begin
  FillChar(Direction, SizeOf(Direction), 0);
  EVP_AEAD_CTX_init(Direction.Ctx, FCipher.Aead, Key);
  Move(Nonce[1], Direction.FixedNonce, System.Length(Nonce));
  Direction.Active := True;
  Direction.IsTls13 := FCipher.IsTls13;
  Direction.HasExplicitNonce := not FCipher.IsTls13 and (FCipher.Aead <> TEVP_AEAD.chacha20_poly1305);
end;

{ ---- messages ----

  A byte that says which one it is, three for its length, and the message. Records and
  messages have nothing to do with each other: one may be in many records, and many in
  one. }

{ The first message in FMessages, if all of it is there. Raw has the head too. }
function TSSLClient.GetMessage(out MessageType: Byte; out Body, Raw: TCBS): Boolean;
var
  Cbs: TCBS;
  Len: LongWord;
begin
  Cbs := CBS_of(FMessages);
  Raw := Cbs;
  Result := CBS_get_u8(Cbs, MessageType) and CBS_get_u24(Cbs, Len) and CBS_get_bytes(Cbs, Body, Len);
  if Result then Raw.Len := 4 + Len;
end;

{ forgets the first message; whatever pointed into it is no good any more }
procedure TSSLClient.NextMessage;
var
  MessageType: Byte;
  Body, Raw: TCBS;
begin
  if GetMessage(MessageType, Body, Raw) then System.Delete(FMessages, 1, Raw.Len);
end;

{ whether the message that is coming is longer than any we would accept }
function TSSLClient.MessageTooLong: Boolean;
var Len, Max: LongInt;
begin
  if System.Length(FMessages) < 4 then Exit(False);
  Len := Ord(FMessages[2]) shl 16 or Ord(FMessages[3]) shl 8 or Ord(FMessages[4]);
  { the longest are those with certificates. After the agreement TLS 1.2 has only the
    HelloRequest, with nothing in it. }
  if (FState = state_done) and (FVersion < TLS1_3_VERSION) then Max := 0 else Max := kMaxCertList;
  Result := Len > Max;
end;

{ Whether there is something behind the first message. When the keys change nothing may
  be, because it would have been sent with the old ones. }
function TSSLClient.HasMoreMessages: Boolean;
var
  MessageType: Byte;
  Body, Raw: TCBS;
begin
  Result := GetMessage(MessageType, Body, Raw) and (System.Length(FMessages) > Raw.Len);
  if Result then Fail('EXCESS_HANDSHAKE_DATA', SSL_AD_UNEXPECTED_MESSAGE);
end;

function TSSLClient.CheckMessageType(MessageType, Wanted: Byte): Boolean;
begin
  Result := MessageType = Wanted;
  if not Result then Fail('UNEXPECTED_MESSAGE', SSL_AD_UNEXPECTED_MESSAGE);
end;

{ Puts the head on a message and sends it. As long as there are no keys, each one has
  its own record, and afterwards they are collected. }
procedure TSSLClient.AddMessage(MessageType: Byte; const Body: TCBB);
var Cbb: TCBB;
begin
  CBB_init(Cbb);
  CBB_add_u8(Cbb, MessageType);
  CBB_add_u24(Cbb, Body.Used);
  CBB_add_bytes(Cbb, CBB_string(Body));
  HashMessage(CBS_of(CBB_string(Cbb)));
  FPendingMessages := FPendingMessages + CBB_string(Cbb);
  if not FWrite.Active then FlushMessages;
end;

procedure TSSLClient.FlushMessages;
var S: RawByteString;
begin
  if FPendingMessages = '' then Exit;
  S := FPendingMessages;
  FPendingMessages := '';
  SealRecords(SSL3_RT_HANDSHAKE, @S[1], System.Length(S));
end;

{ In TLS 1.2 it says: from now on with the new keys. In 1.3 it only looks like that. }
procedure TSSLClient.AddChangeCipherSpec;
const One: Byte = 1;
begin
  FlushMessages;
  SealRecord(SSL3_RT_CHANGE_CIPHER_SPEC, @One, 1);
end;

{ ---- the transcript: a hash of all messages of both sides ---- }

procedure TSSLClient.HashMessage(const Raw: TCBS);
begin
  if FHashing then EVP_DigestUpdate(FHash, Raw.Data, Raw.Len)
  else FTranscript := FTranscript + CBS_string(Raw);
end;

{ The cipher says which hash it is. What was sent before that is hashed now. }
procedure TSSLClient.InitHash;
begin
  EVP_DigestInit(FHash, FCipher.Prf);
  EVP_DigestUpdate(FHash, FTranscript);
  FHashing := True;
  FTranscript := '';
end;

{ of everything so far; more can come afterwards }
function TSSLClient.TranscriptHash: RawByteString;
var Copy: TEVP_MD_CTX;
begin
  Copy := FHash;
  Result := EVP_DigestFinal(Copy);
end;

{ ---- the ClientHello ---- }

{ One of the 16 values $0A0A, $1A1A … that will never mean anything (RFC 8701): the
  same for the same use in one connection, and others in the next. }
function TSSLClient.GreaseValue(Index: LongInt): Word;
var B: Byte;
begin
  B := FGreaseSeed[Index] and $F0 or $0A;
  Result := B shl 8 or B;
  { the two extensions must not be the same }
  if (Index = ssl_grease_extension2) and (Result = GreaseValue(ssl_grease_extension1)) then
    Result := Result xor $1010;
end;

function TSSLClient.IsGroupOffered(Group: Word): Boolean;
var I: SizeInt;
begin
  if (Group = SSL_GROUP_X25519_MLKEM768) and (FVersion < TLS1_3_VERSION) then Exit(False);
  for I := 0 to High(Groups) do
    if Groups[I] = Group then Exit(True);
  Result := False;
end;

function TSSLClient.IsAlpnOffered(const Protocol: RawByteString): Boolean;
var I: SizeInt;
begin
  for I := 0 to High(AlpnProtocols) do
    if AlpnProtocols[I] = Protocol then Exit(True);
  Result := False;
end;

{ makes a pair of keys for a group, and adds the public half as it is sent }
procedure GenerateKeyShare(Group: Word; out Share: TSSLKeyShare; var Cbb: TCBB);
var
  X25519Public: TX25519Key;
  EcPublic: TEC_PublicKey;
  MlKemPublic: array[0..MLKEM768_PUBLIC_KEY_BYTES - 1] of Byte;
  Curve: TEC_Curve;
begin
  Share.Group := Group;
  case Group of
    SSL_GROUP_X25519:
    begin
      X25519_keypair(X25519Public, Share.X25519Key);
      CBB_add_bytes(Cbb, @X25519Public, 32);
    end;
    SSL_GROUP_X25519_MLKEM768:
    begin
      SetLength(Share.MlKemKey, 1);
      MLKEM768_generate_key(@MlKemPublic, Share.MlKemKey[0]);
      X25519_keypair(X25519Public, Share.X25519Key);
      CBB_add_bytes(Cbb, @MlKemPublic, SizeOf(MlKemPublic));
      CBB_add_bytes(Cbb, @X25519Public, 32);
    end;
  else
    case Group of
      SSL_GROUP_SECP384R1: Curve := TEC_Curve.P384;
      SSL_GROUP_SECP521R1: Curve := TEC_Curve.P521;
    else
      Curve := TEC_Curve.P256;
    end;
    EC_KEY_generate_key(EcPublic, Share.EcKey, Curve);
    CBB_add_bytes(Cbb, EC_POINT_point2oct(EcPublic));
  end;
end;

{ The halves that go with the first message: one for the best group, and one more of
  the other kind, old or new, as most servers know one of them. Otherwise the server
  would have to ask again. After it has, only for the group it wants. }
procedure TSSLClient.SetupKeyShares(OnlyGroup: Word);
var
  Cbb: TCBB;
  Chosen: TWordArray;
  I, Start: SizeInt;
begin
  FKeyShares := nil;
  FKeyShareBytes := '';
  if MaxVersion < TLS1_3_VERSION then Exit;
  CBB_init(Cbb);
  if OnlyGroup <> 0 then Chosen := TWordArray.Create(OnlyGroup)
  else
  begin
    Chosen := TWordArray.Create(Groups[0]);
    for I := 1 to High(Groups) do
      if (Groups[I] = SSL_GROUP_X25519_MLKEM768) <> (Groups[0] = SSL_GROUP_X25519_MLKEM768) then
      begin
        System.Insert(Groups[I], Chosen, MaxInt);
        Break;
      end;
    if GreaseEnabled then
    begin
      CBB_add_u16(Cbb, GreaseValue(ssl_grease_group));
      CBB_add_u16(Cbb, 1);
      CBB_add_u8(Cbb, 0);
    end;
  end;
  SetLength(FKeyShares, System.Length(Chosen));
  for I := 0 to High(Chosen) do
  begin
    CBB_add_u16(Cbb, Chosen[I]);
    Start := CBB_open(Cbb, 2);
    GenerateKeyShare(Chosen[I], FKeyShares[I], Cbb);
    CBB_close(Cbb, Start, 2);
  end;
  FKeyShareBytes := CBB_string(Cbb);
end;

{ a random order, or the one of the list }
procedure TSSLClient.SetupExtensionOrder;
var
  I, J: LongInt;
  T: Byte;
  Seeds: RawByteString;
begin
  SetLength(FExtensionOrder, System.Length(kExtensions));
  for I := 0 to High(kExtensions) do FExtensionOrder[I] := I;
  if not PermuteExtensions then Exit;
  Seeds := RandomBytes(4 * System.Length(kExtensions));
  for I := High(kExtensions) downto 1 do
  begin
    J := CRYPTO_load_u32_le(@Seeds[1 + 4 * I]) mod LongWord(I + 1);
    T := FExtensionOrder[I];
    FExtensionOrder[I] := FExtensionOrder[J];
    FExtensionOrder[J] := T;
  end;
end;

{ adds one of kExtensions, if there is a reason to }
procedure TSSLClient.AddExtension(Index: LongInt; var Cbb: TCBB);
var
  Ext, List, Item: SizeInt;
  I: SizeInt;
  Tls13: Boolean;
begin
  Tls13 := MaxVersion >= TLS1_3_VERSION;
  case kExtensions[Index] of
    TLSEXT_TYPE_server_name: if Hostname = '' then Exit;
    TLSEXT_TYPE_extended_master_secret, TLSEXT_TYPE_renegotiate, TLSEXT_TYPE_ec_point_formats:
      if MinVersion >= TLS1_3_VERSION then Exit;
    TLSEXT_TYPE_alpn: if AlpnProtocols = nil then Exit;
    TLSEXT_TYPE_status_request: if not OcspStapling then Exit;
    TLSEXT_TYPE_certificate_timestamp: if not SignedCertTimestamps then Exit;
    TLSEXT_TYPE_key_share, TLSEXT_TYPE_psk_key_exchange_modes, TLSEXT_TYPE_supported_versions: if not Tls13 then Exit;
    TLSEXT_TYPE_cookie: if FCookie = '' then Exit;
    TLSEXT_TYPE_cert_compression: if not Tls13 or (CertDecompressors = nil) then Exit;
  end;
  FSentExtensions := FSentExtensions or LongWord(1) shl Index;

  CBB_add_u16(Cbb, kExtensions[Index]);
  Ext := CBB_open(Cbb, 2);
  case kExtensions[Index] of
    TLSEXT_TYPE_server_name:
    begin
      List := CBB_open(Cbb, 2);
      { 0 is the name of a host, and there is no other kind }
      CBB_add_u8(Cbb, 0);
      Item := CBB_open(Cbb, 2);
      CBB_add_bytes(Cbb, Hostname);
      CBB_close(Cbb, Item, 2);
      CBB_close(Cbb, List, 2);
    end;
    { that the checksum of an earlier agreement is empty: this is the first one }
    TLSEXT_TYPE_renegotiate: CBB_add_u8(Cbb, 0);
    TLSEXT_TYPE_supported_groups:
    begin
      List := CBB_open(Cbb, 2);
      if GreaseEnabled then CBB_add_u16(Cbb, GreaseValue(ssl_grease_group));
      for I := 0 to High(Groups) do
        if Tls13 or (Groups[I] <> SSL_GROUP_X25519_MLKEM768) then CBB_add_u16(Cbb, Groups[I]);
      CBB_close(Cbb, List, 2);
    end;
    { points are sent with both coordinates }
    TLSEXT_TYPE_ec_point_formats:
    begin
      CBB_add_u8(Cbb, 1);
      CBB_add_u8(Cbb, 0);
    end;
    TLSEXT_TYPE_alpn:
    begin
      List := CBB_open(Cbb, 2);
      for I := 0 to High(AlpnProtocols) do
      begin
        CBB_add_u8(Cbb, System.Length(AlpnProtocols[I]));
        CBB_add_bytes(Cbb, AlpnProtocols[I]);
      end;
      CBB_close(Cbb, List, 2);
    end;
    TLSEXT_TYPE_status_request:
    begin
      { 1 is OCSP; from anybody, and with no more wishes }
      CBB_add_u8(Cbb, 1);
      CBB_add_u16(Cbb, 0);
      CBB_add_u16(Cbb, 0);
    end;
    TLSEXT_TYPE_signature_algorithms:
    begin
      List := CBB_open(Cbb, 2);
      for I := 0 to High(VerifySigAlgs) do CBB_add_u16(Cbb, VerifySigAlgs[I]);
      CBB_close(Cbb, List, 2);
    end;
    TLSEXT_TYPE_key_share:
    begin
      CBB_add_u16(Cbb, System.Length(FKeyShareBytes));
      CBB_add_bytes(Cbb, FKeyShareBytes);
    end;
    { How to resume: with new keys. It is said although we never do, because Chrome
      does too, and a hello without it looks odd to some servers. }
    TLSEXT_TYPE_psk_key_exchange_modes:
    begin
      CBB_add_u8(Cbb, 1);
      CBB_add_u8(Cbb, 1);
    end;
    TLSEXT_TYPE_supported_versions:
    begin
      List := CBB_open(Cbb, 1);
      if GreaseEnabled then CBB_add_u16(Cbb, GreaseValue(ssl_grease_version));
      CBB_add_u16(Cbb, TLS1_3_VERSION);
      if MinVersion <= TLS1_2_VERSION then CBB_add_u16(Cbb, TLS1_2_VERSION);
      CBB_close(Cbb, List, 1);
    end;
    { what the server has given us to give back }
    TLSEXT_TYPE_cookie:
    begin
      CBB_add_u16(Cbb, System.Length(FCookie));
      CBB_add_bytes(Cbb, FCookie);
    end;
    TLSEXT_TYPE_cert_compression:
    begin
      List := CBB_open(Cbb, 1);
      for I := 0 to High(CertDecompressors) do CBB_add_u16(Cbb, CertDecompressors[I].AlgId);
      CBB_close(Cbb, List, 1);
    end;
  end;
  CBB_close(Cbb, Ext, 2);
end;

procedure TSSLClient.SendClientHello;
var
  Body: TCBB;
  Ciphers, Extensions, Before, MessageLen, Padding: SizeInt;
  I: LongInt;
  LastWasEmpty: Boolean;

  procedure AddPadding(ExtType: Word; Len: SizeInt);
  var J: SizeInt;
  begin
    CBB_add_u16(Body, ExtType);
    CBB_add_u16(Body, Len);
    for J := 1 to Len do CBB_add_u8(Body, 0);
  end;

begin
  CBB_init(Body);
  { 1.3 is only spoken of in an extension: too many old servers hang up when they see
    a version that they don't know }
  CBB_add_u16(Body, TLS1_2_VERSION);
  CBB_add_bytes(Body, FClientRandom);
  CBB_add_u8(Body, System.Length(FSessionId));
  CBB_add_bytes(Body, FSessionId);

  Ciphers := CBB_open(Body, 2);
  if GreaseEnabled then CBB_add_u16(Body, GreaseValue(ssl_grease_cipher));
  for I := 0 to High(kCiphers) do
    if kCiphers[I].IsTls13 then
    begin
      if MaxVersion >= TLS1_3_VERSION then CBB_add_u16(Body, kCiphers[I].Id);
    end
    else if MinVersion < TLS1_3_VERSION then CBB_add_u16(Body, kCiphers[I].Id);
  CBB_close(Body, Ciphers, 2);
  { one way to compress: none }
  CBB_add_u8(Body, 1);
  CBB_add_u8(Body, 0);

  Extensions := CBB_open(Body, 2);
  FSentExtensions := 0;
  if GreaseEnabled then AddPadding(GreaseValue(ssl_grease_extension1), 0);
  LastWasEmpty := False;
  for I := 0 to High(FExtensionOrder) do
  begin
    Before := Body.Used;
    AddExtension(FExtensionOrder[I], Body);
    LastWasEmpty := Body.Used = Before + 4;
  end;
  if GreaseEnabled then
  begin
    AddPadding(GreaseValue(ssl_grease_extension2), 1);
    LastWasEmpty := False;
  end;

  { Two mistakes of servers are avoided: some hang if the message has between 256 and
    511 bytes, and some do not like it if the last extension is empty. }
  if not FUsedHelloRetryRequest then
  begin
    MessageLen := 4 + Body.Used;
    Padding := 0;
    if LastWasEmpty then
    begin
      Padding := 1;
      Inc(MessageLen, 5);
    end;
    if (MessageLen > $FF) and (MessageLen < $200) then
    begin
      if Padding <> 0 then Dec(MessageLen, 5);
      Padding := $200 - MessageLen;
      { four of them are the extension's own head }
      if Padding >= 5 then Dec(Padding, 4) else Padding := 1;
    end;
    if Padding <> 0 then AddPadding(TLSEXT_TYPE_padding, Padding);
  end;
  CBB_close(Body, Extensions, 2);
  AddMessage(SSL3_MT_CLIENT_HELLO, Body);
end;

{ ---- extensions of the server ---- }

{ Finds those that are wanted. Others are an error unless IgnoreUnknown: a server may
  only answer to what it was asked. }
function TSSLClient.ParseExtensions(Extensions: TCBS; var Wanted: array of TSSLExtension;
  IgnoreUnknown: Boolean): Boolean;
var
  ExtType: Word;
  Data: TCBS;
  I, Found: LongInt;
begin
  Result := False;
  while CBS_len(Extensions) <> 0 do
  begin
    if not CBS_get_u16(Extensions, ExtType) or not CBS_get_u16_length_prefixed(Extensions, Data) then
    begin
      Fail('PARSE_TLSEXT', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    Found := -1;
    for I := 0 to High(Wanted) do
      if Wanted[I].Allowed and (Wanted[I].ExtType = ExtType) then Found := I;
    if Found < 0 then
    begin
      if IgnoreUnknown then Continue;
      Fail('UNEXPECTED_EXTENSION', SSL_AD_UNSUPPORTED_EXTENSION);
      Exit;
    end;
    if Wanted[Found].Present then
    begin
      Fail('DUPLICATE_EXTENSION', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
    Wanted[Found].Present := True;
    Wanted[Found].Data := Data;
  end;
  Result := True;
end;

{ whether it is a list of signatures of the public logs, none of them empty }
function IsSctListValid(Contents: TCBS): Boolean;
var List, Sct: TCBS;
begin
  Result := CBS_get_u16_length_prefixed(Contents, List) and (CBS_len(Contents) = 0) and (CBS_len(List) > 0);
  while Result and (CBS_len(List) > 0) do
    Result := CBS_get_u16_length_prefixed(List, Sct) and (CBS_len(Sct) > 0);
end;

{ One of kExtensions in the ServerHello of TLS 1.2 or the EncryptedExtensions of 1.3,
  or that it is not there. }
function TSSLClient.ParseServerExtension(Index: LongInt; Present: Boolean; Contents: TCBS; out Alert: Byte;
  out Reason: RawByteString): Boolean;
var
  Tls13: Boolean;
  List, Name: TCBS;
  I: SizeInt;
begin
  Tls13 := FVersion >= TLS1_3_VERSION;
  Alert := SSL_AD_DECODE_ERROR;
  Reason := '';
  Result := True;
  if not Present then
  begin
    { Without it an attacker could put his own request in front of ours, as long as the
      server renegotiates (CVE-2009-3555). There is no way to find out whether it does. }
    if (kExtensions[Index] = TLSEXT_TYPE_renegotiate) and not Tls13 and not LegacyServerConnect then
    begin
      Reason := 'UNSAFE_LEGACY_RENEGOTIATION_DISABLED';
      Alert := SSL_AD_HANDSHAKE_FAILURE;
      Result := False;
    end;
    Exit;
  end;
  case kExtensions[Index] of
    { that the name was of use }
    TLSEXT_TYPE_server_name: Result := CBS_len(Contents) = 0;
    TLSEXT_TYPE_extended_master_secret:
    begin
      Result := not Tls13 and (CBS_len(Contents) = 0);
      FExtendedMasterSecret := Result;
    end;
    TLSEXT_TYPE_renegotiate:
    begin
      if Tls13 then
      begin
        Alert := SSL_AD_ILLEGAL_PARAMETER;
        Exit(False);
      end;
      if not CBS_get_u8_length_prefixed(Contents, List) or (CBS_len(Contents) <> 0) then
      begin
        Reason := 'RENEGOTIATION_ENCODING_ERR';
        Alert := SSL_AD_ILLEGAL_PARAMETER;
        Exit(False);
      end;
      if CBS_len(List) <> 0 then
      begin
        Reason := 'RENEGOTIATION_MISMATCH';
        Alert := SSL_AD_HANDSHAKE_FAILURE;
        Exit(False);
      end;
    end;
    { which groups it would have liked; that is only good to know for next time }
    TLSEXT_TYPE_supported_groups: ;
    TLSEXT_TYPE_ec_point_formats:
    begin
      if Tls13 or not CBS_get_u8_length_prefixed(Contents, List) or (CBS_len(Contents) <> 0) then Exit(False);
      { both coordinates must be one of the ways }
      Result := False;
      for I := 0 to List.Len - 1 do
        if List.Data[I] = 0 then Result := True;
      if not Result then Alert := SSL_AD_ILLEGAL_PARAMETER;
    end;
    TLSEXT_TYPE_alpn:
    begin
      if not CBS_get_u16_length_prefixed(Contents, List) or (CBS_len(Contents) <> 0) or
        not CBS_get_u8_length_prefixed(List, Name) or (CBS_len(Name) = 0) or (CBS_len(List) <> 0) then Exit(False);
      if not IsAlpnOffered(CBS_string(Name)) then
      begin
        Reason := 'INVALID_ALPN_PROTOCOL';
        Alert := SSL_AD_ILLEGAL_PARAMETER;
        Exit(False);
      end;
      FAlpnSelected := CBS_string(Name);
    end;
    TLSEXT_TYPE_status_request:
    begin
      { in TLS 1.3 it comes with the certificate }
      Result := not Tls13 and (CBS_len(Contents) = 0);
      FCertificateStatusExpected := Result;
    end;
    TLSEXT_TYPE_certificate_timestamp:
    begin
      Result := not Tls13 and IsSctListValid(Contents);
      if Result then FSctList := CBS_string(Contents);
    end;
  else
    { the others are not answered here }
    Reason := 'UNEXPECTED_EXTENSION';
    Alert := SSL_AD_UNSUPPORTED_EXTENSION;
    Result := False;
  end;
end;

function TSSLClient.ParseServerExtensions(Extensions: TCBS): Boolean;
var
  Copy, Contents, Other: TCBS;
  ExtType, OtherType: Word;
  Index: LongInt;
  Received: LongWord;
  Alert: Byte;
  Reason: RawByteString;
  Empty: TCBS;
begin
  Result := False;
  { all of them can be read, and none is there twice }
  Copy := Extensions;
  while CBS_len(Copy) <> 0 do
  begin
    if not CBS_get_u16(Copy, ExtType) or not CBS_get_u16_length_prefixed(Copy, Contents) then
    begin
      Fail('PARSE_TLSEXT', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    Other := Copy;
    while CBS_get_u16(Other, OtherType) and CBS_get_u16_length_prefixed(Other, Contents) do
      if OtherType = ExtType then
      begin
        Fail('PARSE_TLSEXT', SSL_AD_DECODE_ERROR);
        Exit;
      end;
  end;

  Received := 0;
  while CBS_get_u16(Extensions, ExtType) and CBS_get_u16_length_prefixed(Extensions, Contents) do
  begin
    Index := High(kExtensions);
    while (Index >= 0) and (kExtensions[Index] <> ExtType) do Dec(Index);
    if (Index < 0) or (FSentExtensions and (LongWord(1) shl Index) = 0) then
    begin
      Fail('UNEXPECTED_EXTENSION', SSL_AD_UNSUPPORTED_EXTENSION);
      Exit;
    end;
    Received := Received or LongWord(1) shl Index;
    if not ParseServerExtension(Index, True, Contents, Alert, Reason) then
    begin
      if Reason = '' then Reason := 'ERROR_PARSING_EXTENSION';
      Fail(Reason, Alert);
      Exit;
    end;
  end;
  CBS_init(Empty, nil, 0);
  for Index := 0 to High(kExtensions) do
    if (Received and (LongWord(1) shl Index) = 0) and
      not ParseServerExtension(Index, False, Empty, Alert, Reason) then
    begin
      if Reason = '' then Reason := 'MISSING_EXTENSION';
      Fail(Reason, Alert);
      Exit;
    end;
  Result := True;
end;

{ ---- keys and signatures ---- }

{ The secret of both sides, from our private half and the server's public one. False if
  that is not a good one. }
function TSSLClient.DecapsulateKey(var Share: TSSLKeyShare; const Peer: TCBS; out Secret: RawByteString): Boolean;
var
  Shared, PeerValue: TX25519Key;
  MlKemSecret: array[0..MLKEM_SHARED_SECRET_BYTES - 1] of Byte;
  EcPeer: TEC_PublicKey;
  Curve: TEC_Curve;
  Offset: SizeInt;
begin
  Result := False;
  Secret := '';
  case Share.Group of
    SSL_GROUP_X25519, SSL_GROUP_X25519_MLKEM768:
    begin
      if Share.Group = SSL_GROUP_X25519 then Offset := 0 else Offset := MLKEM768_CIPHERTEXT_BYTES;
      if CBS_len(Peer) <> Offset + 32 then Exit;
      Move(Peer.Data[Offset], PeerValue, 32);
      if not X25519(Shared, Share.X25519Key, PeerValue) then Exit;
      if Offset > 0 then
      begin
        if not MLKEM768_decap(@MlKemSecret, Peer.Data, Offset, Share.MlKemKey[0]) then Exit;
        Secret := BytesOf(@MlKemSecret, SizeOf(MlKemSecret));
      end;
      Secret := Secret + BytesOf(@Shared, 32);
      Result := True;
    end;
  else
    case Share.Group of
      SSL_GROUP_SECP384R1: Curve := TEC_Curve.P384;
      SSL_GROUP_SECP521R1: Curve := TEC_Curve.P521;
    else
      Curve := TEC_Curve.P256;
    end;
    if not EC_POINT_oct2point(EcPeer, Curve, Peer.Data, Peer.Len) then Exit;
    Secret := ECDH_compute_key(Share.EcKey, EcPeer);
    Result := Secret <> '';
  end;
end;

{ whether the server may sign like that: we must have offered it, and it must go with
  its key and the version }
function TSSLClient.CheckSignatureAlgorithm(SigAlg: Word): Boolean;
var
  I: SizeInt;
  Info: LongInt;
begin
  Result := False;
  for I := 0 to High(VerifySigAlgs) do
    if VerifySigAlgs[I] = SigAlg then Result := True;
  Info := FindSigAlg(SigAlg);
  if Result then
    Result := (Info >= 0) and (kSigAlgs[Info].Kind = FPeerPubkey.Kind) and
      (EVP_PKEY_bits(FPeerPubkey) >= kSigAlgs[Info].MinBits);
  if Result and (FVersion >= TLS1_3_VERSION) then
    Result := kSigAlgs[Info].Tls13Ok and
      ((FPeerPubkey.Kind <> EVP_PKEY_EC) or (FPeerPubkey.Ec.Group.Curve = kSigAlgs[Info].Curve));
  if Result then FPeerSignatureAlgorithm := SigAlg
  else Fail('WRONG_SIGNATURE_TYPE', SSL_AD_ILLEGAL_PARAMETER);
end;

function TSSLClient.VerifySignature(SigAlg: Word; const Signature: TCBS; const Signed: RawByteString): Boolean;
begin
  Result := VerifySignedData(kSigAlgs[FindSigAlg(SigAlg)].Algorithm, CBS_of(Signed), Signature, FPeerPubkey);
  if not Result then Fail('BAD_SIGNATURE', SSL_AD_DECRYPT_ERROR);
end;

{ the list of ways to sign that a server would accept from us; only whether it is one }
function TSSLClient.ParseSignatureAlgorithms(Cbs: TCBS): Boolean;
begin
  Result := (CBS_len(Cbs) > 0) and not Odd(CBS_len(Cbs));
end;

{ the makers whose certificates the server would accept from us }
function TSSLClient.ParseCaList(var Cbs: TCBS; out Count: LongInt): Boolean;
var List, Name, Contents: TCBS;
begin
  Count := 0;
  Result := False;
  if not CBS_get_u16_length_prefixed(Cbs, List) then
  begin
    Fail('LENGTH_MISMATCH', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  while CBS_len(List) > 0 do
  begin
    if not CBS_get_u16_length_prefixed(List, Name) then
    begin
      Fail('CA_DN_TOO_LONG', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    if not CBS_get_asn1(Name, Contents, CBS_ASN1_SEQUENCE) or (CBS_len(Name) <> 0) then
    begin
      Fail('CA_DN_LENGTH_MISMATCH', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    Inc(Count);
  end;
  Result := True;
end;

{ ---- the server's certificate, as far as TLS itself looks at it ---- }

{ up to the public key in a certificate }
function SkipToSpki(Cert: TCBS; out Tbs: TCBS): Boolean;
var
  Whole, Skipped: TCBS;
  Present: Boolean;
begin
  Result := CBS_get_asn1(Cert, Whole, CBS_ASN1_SEQUENCE) and (CBS_len(Cert) = 0) and
    CBS_get_asn1(Whole, Tbs, CBS_ASN1_SEQUENCE) and
    { version, number, algorithm, maker, dates, name }
    CBS_get_optional_asn1(Tbs, Skipped, Present, CBS_ASN1_CONSTRUCTED or CBS_ASN1_CONTEXT_SPECIFIC) and
    CBS_get_asn1(Tbs, Skipped, CBS_ASN1_INTEGER) and CBS_get_asn1(Tbs, Skipped, CBS_ASN1_SEQUENCE) and
    CBS_get_asn1(Tbs, Skipped, CBS_ASN1_SEQUENCE) and CBS_get_asn1(Tbs, Skipped, CBS_ASN1_SEQUENCE) and
    CBS_get_asn1(Tbs, Skipped, CBS_ASN1_SEQUENCE);
end;

function ParsePubkey(const Cert: TCBS; out Key: TEVP_PKEY): Boolean;
var Tbs, Spki: TCBS;
begin
  Result := SkipToSpki(Cert, Tbs) and CBS_get_asn1_element(Tbs, Spki, CBS_ASN1_SEQUENCE) and
    EVP_PKEY_from_subject_public_key_info(Key, Spki);
end;

{ '' if the key may be used to sign: either the certificate says so, or it says
  nothing. Otherwise the reason. }
function CheckKeyUsage(const Cert: TCBS): RawByteString;
const kKeyUsageOid: RawByteString = #$55#$1D#$0F;
var
  Tbs, Skipped, Outer, Extensions, Extension, Oid, Contents, Bits: TCBS;
  Present: Boolean;
  Unused: Byte;
begin
  Result := 'CANNOT_PARSE_LEAF_CERT';
  if not SkipToSpki(Cert, Tbs) or not CBS_get_asn1(Tbs, Skipped, CBS_ASN1_SEQUENCE) or
    not CBS_get_optional_asn1(Tbs, Skipped, Present, CBS_ASN1_CONTEXT_SPECIFIC or 1) or
    not CBS_get_optional_asn1(Tbs, Skipped, Present, CBS_ASN1_CONTEXT_SPECIFIC or 2) or
    not CBS_get_optional_asn1(Tbs, Outer, Present, CBS_ASN1_CONSTRUCTED or CBS_ASN1_CONTEXT_SPECIFIC or 3) then Exit;
  if not Present then Exit('');
  if not CBS_get_asn1(Outer, Extensions, CBS_ASN1_SEQUENCE) then Exit;
  while CBS_len(Extensions) > 0 do
  begin
    if not CBS_get_asn1(Extensions, Extension, CBS_ASN1_SEQUENCE) or
      not CBS_get_asn1(Extension, Oid, CBS_ASN1_OBJECT) or
      { whether it is critical }
      (CBS_peek_asn1_tag(Extension, CBS_ASN1_BOOLEAN) and
      not CBS_get_asn1(Extension, Skipped, CBS_ASN1_BOOLEAN)) or
      not CBS_get_asn1(Extension, Contents, CBS_ASN1_OCTETSTRING) or (CBS_len(Extension) <> 0) then Exit;
    if not CBS_mem_equal(Oid, kKeyUsageOid) then Continue;
    if not CBS_get_asn1(Contents, Bits, CBS_ASN1_BITSTRING) or (CBS_len(Contents) <> 0) or
      not CBS_get_u8(Bits, Unused) or (Unused > 7) or ((CBS_len(Bits) = 0) and (Unused <> 0)) or
      ((CBS_len(Bits) > 0) and (Bits.Data[Bits.Len - 1] and (1 shl Unused - 1) <> 0)) then Exit;
    { the first bit is digitalSignature }
    if (CBS_len(Bits) > 0) and (Bits.Data[0] and $80 <> 0) then Exit('');
    Exit('KEY_USAGE_BIT_INCORRECT');
  end;
  Result := '';
end;

{ asks whoever can say if the certificates are good }
function TSSLClient.VerifyCertificates: TSSLWait;
var
  Alert: Byte;
  Answer: TSSLVerifyResult;
begin
  Alert := SSL_AD_CERTIFICATE_UNKNOWN;
  if Assigned(OnVerify) then Answer := OnVerify(Self, Alert) else Answer := ssl_verify_invalid;
  case Answer of
    ssl_verify_ok: Result := ssl_hs_ok;
    ssl_verify_retry: Result := ssl_hs_certificate_verify;
  else
    Fail('CERTIFICATE_VERIFY_FAILED', Alert);
    Result := ssl_hs_error;
  end;
end;

{ ---- the ServerHello, which both versions have ---- }

type
  TParsedServerHello = record
    LegacyVersion: Word;
    Random, SessionId: TCBS;
    CipherSuite: Word;
    CompressionMethod: Byte;
    Extensions: TCBS;
  end;

function ParseServerHello(Body: TCBS; out Hello: TParsedServerHello): Boolean;
begin
  CBS_init(Hello.Extensions, nil, 0);
  Result := CBS_get_u16(Body, Hello.LegacyVersion) and CBS_get_bytes(Body, Hello.Random, 32) and
    CBS_get_u8_length_prefixed(Body, Hello.SessionId) and (CBS_len(Hello.SessionId) <= 32) and
    CBS_get_u16(Body, Hello.CipherSuite) and CBS_get_u8(Body, Hello.CompressionMethod) and
    { in TLS 1.2 there may be no extensions at all }
    ((CBS_len(Body) = 0) or CBS_get_u16_length_prefixed(Body, Hello.Extensions)) and (CBS_len(Body) = 0);
end;

function TSSLClient.StartConnect: TSSLWait;
var Seed: RawByteString;
begin
  Seed := RandomBytes(SizeOf(FGreaseSeed));
  Move(Seed[1], FGreaseSeed, SizeOf(FGreaseSeed));
  FClientRandom := RandomBytes(32);
  { TLS 1.3 pretends to resume a session of 1.2: another courtesy to boxes in between }
  if MaxVersion >= TLS1_3_VERSION then FSessionId := RandomBytes(32) else FSessionId := '';
  SetupKeyShares(0);
  SetupExtensionOrder;
  SendClientHello;
  FState := state_read_server_hello;
  Result := ssl_hs_ok;
end;

{ Finds out the version, and does the rest for TLS 1.2. In 1.3 the message stays where
  it is, for ReadHelloRetryRequest13. }
function TSSLClient.ReadServerHello: TSSLWait;
var
  MessageType: Byte;
  Body, Raw: TCBS;
  Hello: TParsedServerHello;
  ServerVersion: Word;
  Versions: array[0..0] of TSSLExtension;
  Suffix: RawByteString;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_SERVER_HELLO) then Exit;
  if not ParseServerHello(Body, Hello) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;

  ServerVersion := Hello.LegacyVersion;
  if ServerVersion = TLS1_2_VERSION then
  begin
    Versions[0] := NewExtension(TLSEXT_TYPE_supported_versions, True);
    if not ParseExtensions(Hello.Extensions, Versions, True) then Exit;
    if Versions[0].Present and (not CBS_get_u16(Versions[0].Data, ServerVersion) or
      (CBS_len(Versions[0].Data) <> 0)) then
    begin
      Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
      Exit;
    end;
  end;
  if (ServerVersion < MinVersion) or (ServerVersion > MaxVersion) then
  begin
    Fail('UNSUPPORTED_PROTOCOL', SSL_AD_PROTOCOL_VERSION);
    Exit;
  end;
  FVersion := ServerVersion;
  if ServerVersion >= TLS1_3_VERSION then
  begin
    FState := state13_read_hello_retry_request;
    Exit(ssl_hs_ok);
  end;

  FKeyShares := nil;
  FKeyShareBytes := '';
  FServerRandom := CBS_string(Hello.Random);
  if MaxVersion >= TLS1_3_VERSION then
  begin
    Suffix := System.Copy(FServerRandom, 25, 8);
    if (Suffix = kTLS12DowngradeRandom) or (Suffix = kTLS13DowngradeRandom) or (Suffix = kJDK11DowngradeRandom) then
    begin
      Fail('TLS13_DOWNGRADE', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
  end;

  FCipher := FindCipher(Hello.CipherSuite);
  if (FCipher = nil) or FCipher.IsTls13 then
  begin
    Fail('WRONG_CIPHER_RETURNED', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  { it says that it resumes, but there is nothing to resume: the number was random }
  if (FSessionId <> '') and CBS_mem_equal(Hello.SessionId, FSessionId) then
  begin
    Fail('SERVER_ECHOED_INVALID_SESSION_ID', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  InitHash;
  HashMessage(Raw);
  if Hello.CompressionMethod <> 0 then
  begin
    Fail('UNSUPPORTED_COMPRESSION_ALGORITHM', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if not ParseServerExtensions(Hello.Extensions) then Exit;
  NextMessage;
  FState := state12_read_certificate;
  Result := ssl_hs_ok;
end;

{ ---- TLS 1.2 ---- }

function TSSLClient.ReadCertificate12: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, List, Cert: TCBS;
  Group: Word;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_CERTIFICATE) then Exit;
  HashMessage(Raw);
  if not CBS_get_u24_length_prefixed(Body, List) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  PeerCertificates := nil;
  while CBS_len(List) > 0 do
  begin
    if not CBS_get_u24_length_prefixed(List, Cert) or (CBS_len(Cert) = 0) then
    begin
      Fail('CERT_LENGTH_MISMATCH', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    if (PeerCertificates = nil) and not ParsePubkey(Cert, FPeerPubkey) then
    begin
      Fail('CANNOT_PARSE_LEAF_CERT', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    System.Insert(CBS_string(Cert), PeerCertificates, MaxInt);
  end;
  if (PeerCertificates = nil) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;

  { the cipher has said what kind of key it is }
  if FPeerPubkey.Kind <> FCipher.Auth then
  begin
    Fail('WRONG_CERTIFICATE_TYPE', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if FPeerPubkey.Kind = EVP_PKEY_EC then
  begin
    case FPeerPubkey.Ec.Group.Curve of
      TEC_Curve.P256: Group := SSL_GROUP_SECP256R1;
      TEC_Curve.P384: Group := SSL_GROUP_SECP384R1;
    else
      Group := SSL_GROUP_SECP521R1;
    end;
    if not IsGroupOffered(Group) then
    begin
      Fail('BAD_ECC_CERT', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
  end;
  NextMessage;
  if FCertificateStatusExpected then FState := state12_read_certificate_status
  else FState := state12_verify_certificate;
  Result := ssl_hs_ok;
end;

{ a note that the certificate is still good, which the server may leave out although it
  has promised it }
function TSSLClient.ReadCertificateStatus12: TSSLWait;
var
  MessageType, StatusType: Byte;
  Body, Raw, Response: TCBS;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  FState := state12_verify_certificate;
  if MessageType <> SSL3_MT_CERTIFICATE_STATUS then Exit(ssl_hs_ok);
  HashMessage(Raw);
  if not CBS_get_u8(Body, StatusType) or (StatusType <> 1) or not CBS_get_u24_length_prefixed(Body, Response) or
    (CBS_len(Response) = 0) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit(ssl_hs_error);
  end;
  FOcspResponse := CBS_string(Response);
  NextMessage;
  Result := ssl_hs_ok;
end;

{ the server's half of the keys, signed }
function TSSLClient.ReadKeyExchange12: TSSLWait;
var
  MessageType, GroupType: Byte;
  Body, Raw, Rest, Point, Signature: TCBS;
  Group, SigAlg: Word;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_SERVER_KEY_EXCHANGE) then Exit;
  HashMessage(Raw);
  Rest := Body;
  { 3 is a group with a name }
  if not CBS_get_u8(Rest, GroupType) or (GroupType <> 3) or not CBS_get_u16(Rest, Group) or
    not CBS_get_u8_length_prefixed(Rest, Point) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not IsGroupOffered(Group) then
  begin
    Fail('WRONG_CURVE', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  FGroup := Group;
  FPeerKey := CBS_string(Point);
  { all up to here is signed }
  Body.Len := Body.Len - Rest.Len;

  if not CBS_get_u16(Rest, SigAlg) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not CheckSignatureAlgorithm(SigAlg) then Exit;
  if not CBS_get_u16_length_prefixed(Rest, Signature) or (CBS_len(Rest) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  { with the random bytes of both, so that nobody can use it a second time }
  if not VerifySignature(SigAlg, Signature, FClientRandom + FServerRandom + CBS_string(Body)) then Exit;
  NextMessage;
  FState := state12_read_certificate_request;
  Result := ssl_hs_ok;
end;

function TSSLClient.ReadCertificateRequest12: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Types, SigAlgs: TCBS;
  Count: LongInt;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  FState := state12_read_hello_done;
  { most servers don't ask }
  if MessageType = SSL3_MT_SERVER_HELLO_DONE then Exit(ssl_hs_ok);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_CERTIFICATE_REQUEST) then Exit;
  HashMessage(Raw);
  if not CBS_get_u8_length_prefixed(Body, Types) or not CBS_get_u16_length_prefixed(Body, SigAlgs) or
    not ParseSignatureAlgorithms(SigAlgs) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not ParseCaList(Body, Count) then Exit;
  if CBS_len(Body) <> 0 then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  FCertRequest := True;
  NextMessage;
  Result := ssl_hs_ok;
end;

function TSSLClient.ReadHelloDone12: TSSLWait;
var
  MessageType: Byte;
  Body, Raw: TCBS;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_SERVER_HELLO_DONE) then Exit;
  HashMessage(Raw);
  if CBS_len(Body) <> 0 then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if HasMoreMessages then Exit;
  NextMessage;
  FState := state12_send_second_flight;
  Result := ssl_hs_ok;
end;

{ Our half of the keys. Both sides have the secret now, and make all keys of it. }
function TSSLClient.SendSecondFlight12: TSSLWait;
var
  Cbb: TCBB;
  Start: SizeInt;
  Share: TSSLKeyShare;
  Secret, Reason: RawByteString;
begin
  Result := ssl_hs_error;
  { no certificate: an empty list }
  if FCertRequest then
  begin
    CBB_init(Cbb);
    CBB_add_u24(Cbb, 0);
    AddMessage(SSL3_MT_CERTIFICATE, Cbb);
  end;

  Reason := CheckKeyUsage(CBS_of(PeerCertificates[0]));
  if Reason <> '' then
  begin
    Fail(Reason, SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;

  CBB_init(Cbb);
  Start := CBB_open(Cbb, 1);
  GenerateKeyShare(FGroup, Share, Cbb);
  CBB_close(Cbb, Start, 1);
  if not DecapsulateKey(Share, CBS_of(FPeerKey), Secret) then
  begin
    Fail('BAD_ECPOINT', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  AddMessage(SSL3_MT_CLIENT_KEY_EXCHANGE, Cbb);

  { With all messages in the secret, two connections can never have the same one. The
    old way had only the random bytes, and an attacker in the middle could make both of
    his connections alike. }
  if FExtendedMasterSecret then
    FMasterSecret := CRYPTO_tls1_prf(FCipher.Prf, Secret, 'extended master secret', TranscriptHash, '', 48)
  else
    FMasterSecret := CRYPTO_tls1_prf(FCipher.Prf, Secret, 'master secret', FClientRandom, FServerRandom, 48);
  OPENSSL_cleanse(@Secret[1], System.Length(Secret));

  AddChangeCipherSpec;
  ChangeCipherState12(FWrite, False);
  CBB_init(Cbb);
  CBB_add_bytes(Cbb, CRYPTO_tls1_prf(FCipher.Prf, FMasterSecret, 'client finished', TranscriptHash, '', 12));
  AddMessage(SSL3_MT_FINISHED, Cbb);
  FlushMessages;
  FState := state12_read_change_cipher_spec;
  Result := ssl_hs_ok;
end;

{ takes the keys of one direction from the long string that both sides make }
procedure TSSLClient.ChangeCipherState12(var Direction: TSSLAeadContext; FromServer: Boolean);
var
  Block: RawByteString;
  KeyLen, NonceLen, Offset: LongInt;
begin
  KeyLen := EVP_AEAD_key_length(FCipher.Aead);
  if FCipher.Aead = TEVP_AEAD.chacha20_poly1305 then NonceLen := 12 else NonceLen := 4;
  { the key of the client, that of the server, and the nonces in the same order }
  Block := CRYPTO_tls1_prf(FCipher.Prf, FMasterSecret, 'key expansion', FServerRandom, FClientRandom,
    2 * (KeyLen + NonceLen));
  Offset := Ord(FromServer);
  SetKeys(Direction, System.Copy(Block, 1 + Offset * KeyLen, KeyLen),
    System.Copy(Block, 1 + 2 * KeyLen + Offset * NonceLen, NonceLen));
  OPENSSL_cleanse(@Block[1], System.Length(Block));
end;

function TSSLClient.ReadFinished12: TSSLWait;
var
  MessageType: Byte;
  Body, Raw: TCBS;
  Expected: RawByteString;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_FINISHED) then Exit;
  Expected := CRYPTO_tls1_prf(FCipher.Prf, FMasterSecret, 'server finished', TranscriptHash, '', 12);
  if (CBS_len(Body) <> 12) or (CRYPTO_memcmp(Body.Data, @Expected[1], 12) <> 0) then
  begin
    Fail('DIGEST_CHECK_FAILED', SSL_AD_DECRYPT_ERROR);
    Exit;
  end;
  if HasMoreMessages then Exit;
  NextMessage;
  FState := state_done;
  Result := ssl_hs_ok;
end;

{ ---- TLS 1.3 ----

  The secrets come one from another: from nothing (or a secret of an earlier
  connection) and the secret of the two halves comes the one for the rest of the
  agreement, and from that the one for the data. Each is hashed together with all
  messages so far, for each direction with another word. }

{ mixes Input into the secret }
procedure TSSLClient.AdvanceSecret(const Input: RawByteString);
begin
  FSecret := HKDF_extract(FCipher.Prf, Input,
    CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, FSecret, 'derived', EVP_Digest(FCipher.Prf, ''),
    EVP_MD_size(FCipher.Prf)));
end;

function TSSLClient.DeriveSecret(const ALabel: RawByteString): RawByteString;
begin
  Result := CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, FSecret, ALabel, TranscriptHash, EVP_MD_size(FCipher.Prf));
end;

{ the checksum of a Finished message }
function TSSLClient.FinishedMac13(const TrafficSecret: RawByteString): RawByteString;
begin
  Result := HMAC(FCipher.Prf, CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, TrafficSecret, 'finished', '',
    EVP_MD_size(FCipher.Prf)), TranscriptHash);
end;

procedure TSSLClient.SetTrafficKeys13(var Direction: TSSLAeadContext; const TrafficSecret: RawByteString);
begin
  SetKeys(Direction,
    CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, TrafficSecret, 'key', '', EVP_AEAD_key_length(FCipher.Aead)),
    CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, TrafficSecret, 'iv', '', EVP_AEAD_NONCE_LEN));
end;

{ Looks at the ServerHello. If it is really a HelloRetryRequest, our hello is sent once
  more, with the half of the key that the server wants. }
function TSSLClient.ReadHelloRetryRequest13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Cookie: TCBS;
  Hello: TParsedServerHello;
  Extensions: array[0..2] of TSSLExtension;
  Group: Word;
  I: SizeInt;
  First: RawByteString;
  Head: TCBB;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  AddChangeCipherSpec;
  if not ParseServerHello(Body, Hello) or (Hello.LegacyVersion <> TLS1_2_VERSION) or
    (Hello.CompressionMethod <> 0) or not CBS_mem_equal(Hello.SessionId, FSessionId) or
    (CBS_len(Hello.Extensions) = 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  FCipher := FindCipher(Hello.CipherSuite);
  if (FCipher = nil) or not FCipher.IsTls13 then
  begin
    Fail('WRONG_CIPHER_RETURNED', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if not CBS_mem_equal(Hello.Random, kHelloRetryRequest) then
  begin
    InitHash;
    FState := state13_read_server_hello;
    Exit(ssl_hs_ok);
  end;

  { In the hash our first message is replaced by its own hash. So a server need not
    remember anything until the second one comes. }
  First := EVP_Digest(FCipher.Prf, FTranscript);
  CBB_init(Head);
  CBB_add_u8(Head, SSL3_MT_MESSAGE_HASH);
  CBB_add_u24(Head, System.Length(First));
  FTranscript := CBB_string(Head) + First;
  InitHash;

  Extensions[0] := NewExtension(TLSEXT_TYPE_cookie, True);
  Extensions[1] := NewExtension(TLSEXT_TYPE_key_share, True);
  Extensions[2] := NewExtension(TLSEXT_TYPE_supported_versions, True);
  if not ParseExtensions(Hello.Extensions, Extensions, False) then Exit;
  if not Extensions[0].Present and not Extensions[1].Present then
  begin
    { it would only make us say the same again }
    Fail('EMPTY_HELLO_RETRY_REQUEST', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if Extensions[0].Present then
  begin
    if not CBS_get_u16_length_prefixed(Extensions[0].Data, Cookie) or (CBS_len(Cookie) = 0) or
      (CBS_len(Extensions[0].Data) <> 0) then
    begin
      Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    FCookie := CBS_string(Cookie);
  end;
  if Extensions[1].Present then
  begin
    if not CBS_get_u16(Extensions[1].Data, Group) or (CBS_len(Extensions[1].Data) <> 0) then
    begin
      Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    { one that we have offered, but not sent a half for }
    Result := ssl_hs_ok;
    if not IsGroupOffered(Group) then Result := ssl_hs_error;
    for I := 0 to High(FKeyShares) do
      if FKeyShares[I].Group = Group then Result := ssl_hs_error;
    if Result <> ssl_hs_ok then
    begin
      Fail('WRONG_CURVE', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
    Result := ssl_hs_error;
    SetupKeyShares(Group);
  end;
  HashMessage(Raw);
  if HasMoreMessages then Exit;
  NextMessage;
  FUsedHelloRetryRequest := True;
  SendClientHello;
  FState := state13_read_server_hello;
  Result := ssl_hs_ok;
end;

function TSSLClient.ReadServerHello13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Peer: TCBS;
  Hello: TParsedServerHello;
  Extensions: array[0..1] of TSSLExtension;
  Version, Group: Word;
  I, Found: SizeInt;
  Secret: RawByteString;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_SERVER_HELLO) then Exit;
  if not ParseServerHello(Body, Hello) or (Hello.LegacyVersion <> TLS1_2_VERSION) or
    (Hello.CompressionMethod <> 0) or not CBS_mem_equal(Hello.SessionId, FSessionId) or
    (CBS_len(Hello.Extensions) = 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  { it may ask again only once }
  if CBS_mem_equal(Hello.Random, kHelloRetryRequest) then
  begin
    Fail('UNEXPECTED_MESSAGE', SSL_AD_UNEXPECTED_MESSAGE);
    Exit;
  end;
  if Hello.CipherSuite <> FCipher.Id then
  begin
    Fail('WRONG_CIPHER_RETURNED', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  FServerRandom := CBS_string(Hello.Random);

  Extensions[0] := NewExtension(TLSEXT_TYPE_key_share, True);
  Extensions[1] := NewExtension(TLSEXT_TYPE_supported_versions, True);
  if not ParseExtensions(Hello.Extensions, Extensions, False) then Exit;
  if not Extensions[1].Present or not CBS_get_u16(Extensions[1].Data, Version) or
    (CBS_len(Extensions[1].Data) <> 0) or (Version <> FVersion) then
  begin
    Fail('SECOND_SERVERHELLO_VERSION_MISMATCH', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if not Extensions[0].Present then
  begin
    Fail('MISSING_KEY_SHARE', SSL_AD_MISSING_EXTENSION);
    Exit;
  end;

  if not CBS_get_u16(Extensions[0].Data, Group) or not CBS_get_u16_length_prefixed(Extensions[0].Data, Peer) or
    (CBS_len(Extensions[0].Data) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  Found := -1;
  for I := 0 to High(FKeyShares) do
    if FKeyShares[I].Group = Group then Found := I;
  if Found < 0 then
  begin
    Fail('WRONG_CURVE', SSL_AD_ILLEGAL_PARAMETER);
    Exit;
  end;
  if not DecapsulateKey(FKeyShares[Found], Peer, Secret) then
  begin
    Fail('BAD_ECPOINT', SSL_AD_INTERNAL_ERROR);
    Exit;
  end;
  FGroup := Group;
  FKeyShares := nil;

  { there is no secret of an earlier connection, for which zeros stand }
  FSecret := HKDF_extract(FCipher.Prf, StringOfChar(AnsiChar(#0), EVP_MD_size(FCipher.Prf)), '');
  AdvanceSecret(Secret);
  OPENSSL_cleanse(@Secret[1], System.Length(Secret));
  HashMessage(Raw);
  FClientHandshakeSecret := DeriveSecret('c hs traffic');
  FServerHandshakeSecret := DeriveSecret('s hs traffic');
  if HasMoreMessages then Exit;
  SetTrafficKeys13(FWrite, FClientHandshakeSecret);
  SetTrafficKeys13(FRead, FServerHandshakeSecret);
  NextMessage;
  FState := state13_read_encrypted_extensions;
  Result := ssl_hs_ok;
end;

function TSSLClient.ReadEncryptedExtensions13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Extensions: TCBS;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_ENCRYPTED_EXTENSIONS) then Exit;
  if not CBS_get_u16_length_prefixed(Body, Extensions) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not ParseServerExtensions(Extensions) then Exit;
  HashMessage(Raw);
  NextMessage;
  FState := state13_read_certificate_request;
  Result := ssl_hs_ok;
end;

function TSSLClient.ReadCertificateRequest13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Context, Extensions, SigAlgs: TCBS;
  Wanted: array[0..1] of TSSLExtension;
  Count: LongInt;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  FState := state13_read_certificate;
  if MessageType <> SSL3_MT_CERTIFICATE_REQUEST then Exit(ssl_hs_ok);
  Result := ssl_hs_error;
  Wanted[0] := NewExtension(TLSEXT_TYPE_signature_algorithms, True);
  Wanted[1] := NewExtension(TLSEXT_TYPE_certificate_authorities, True);
  if not CBS_get_u8_length_prefixed(Body, Context) or (CBS_len(Context) <> 0) or
    not CBS_get_u16_length_prefixed(Body, Extensions) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not ParseExtensions(Extensions, Wanted, True) then Exit;
  if not Wanted[0].Present or not CBS_get_u16_length_prefixed(Wanted[0].Data, SigAlgs) or
    not ParseSignatureAlgorithms(SigAlgs) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if Wanted[1].Present then
  begin
    if not ParseCaList(Wanted[1].Data, Count) then Exit;
    if (Count = 0) or (CBS_len(Wanted[1].Data) <> 0) then
    begin
      Fail('ERROR_PARSING_EXTENSION', SSL_AD_DECODE_ERROR);
      Exit;
    end;
  end;
  FCertRequest := True;
  HashMessage(Raw);
  NextMessage;
  Result := ssl_hs_ok;
end;

{ The certificates, each with its own extensions, and perhaps all of them compressed. }
function TSSLClient.ProcessCertificate13(MessageType: Byte; Body: TCBS): Boolean;
var
  Compressed, Context, List, Cert, CertExtensions, Response: TCBS;
  AlgId: Word;
  Len: LongWord;
  Decompress: TSSLCertDecompress;
  I: SizeInt;
  Unpacked, Reason: RawByteString;
  Extensions: array[0..1] of TSSLExtension;
  StatusType: Byte;
begin
  Result := False;
  if MessageType = SSL3_MT_COMPRESSED_CERTIFICATE then
  begin
    if not CBS_get_u16(Body, AlgId) or not CBS_get_u24(Body, Len) or
      not CBS_get_u24_length_prefixed(Body, Compressed) or (CBS_len(Body) <> 0) then
    begin
      Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    { a few bytes can be made into very many, so the limit is looked at first }
    if Len > kMaxCertList then
    begin
      Fail('UNCOMPRESSED_CERT_TOO_LARGE', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
    Decompress := nil;
    for I := 0 to High(CertDecompressors) do
      if CertDecompressors[I].AlgId = AlgId then Decompress := CertDecompressors[I].Decompress;
    if not Assigned(Decompress) then
    begin
      Fail('UNKNOWN_CERT_COMPRESSION_ALG', SSL_AD_ILLEGAL_PARAMETER);
      Exit;
    end;
    if not Decompress(CBS_string(Compressed), Len, Unpacked) or (System.Length(Unpacked) <> Len) then
    begin
      Fail('CERT_DECOMPRESSION_FAILED', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    Body := CBS_of(Unpacked);
  end;

  if not CBS_get_u8_length_prefixed(Body, Context) or (CBS_len(Context) <> 0) or
    not CBS_get_u24_length_prefixed(Body, List) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  PeerCertificates := nil;
  while CBS_len(List) > 0 do
  begin
    if not CBS_get_u24_length_prefixed(List, Cert) or not CBS_get_u16_length_prefixed(List, CertExtensions) or
      (CBS_len(Cert) = 0) then
    begin
      Fail('CERT_LENGTH_MISMATCH', SSL_AD_DECODE_ERROR);
      Exit;
    end;
    if PeerCertificates = nil then
    begin
      if not ParsePubkey(Cert, FPeerPubkey) then
      begin
        Fail('CANNOT_PARSE_LEAF_CERT', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      Reason := CheckKeyUsage(Cert);
      if Reason <> '' then
      begin
        Fail(Reason, SSL_AD_ILLEGAL_PARAMETER);
        Exit;
      end;
    end;
    System.Insert(CBS_string(Cert), PeerCertificates, MaxInt);

    Extensions[0] := NewExtension(TLSEXT_TYPE_status_request, OcspStapling);
    Extensions[1] := NewExtension(TLSEXT_TYPE_certificate_timestamp, SignedCertTimestamps);
    if not ParseExtensions(CertExtensions, Extensions, False) then Exit;
    { those of the server's own certificate are of use, but all are looked at }
    if Extensions[0].Present then
    begin
      if not CBS_get_u8(Extensions[0].Data, StatusType) or (StatusType <> 1) or
        not CBS_get_u24_length_prefixed(Extensions[0].Data, Response) or (CBS_len(Response) = 0) or
        (CBS_len(Extensions[0].Data) <> 0) then
      begin
        Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      if System.Length(PeerCertificates) = 1 then FOcspResponse := CBS_string(Response);
    end;
    if Extensions[1].Present then
    begin
      if not IsSctListValid(Extensions[1].Data) then
      begin
        Fail('ERROR_PARSING_EXTENSION', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      if System.Length(PeerCertificates) = 1 then FSctList := CBS_string(Extensions[1].Data);
    end;
  end;
  if PeerCertificates = nil then
  begin
    Fail('PEER_DID_NOT_RETURN_A_CERTIFICATE', SSL_AD_CERTIFICATE_REQUIRED);
    Exit;
  end;
  Result := True;
end;

function TSSLClient.ReadCertificate13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw: TCBS;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if (MessageType <> SSL3_MT_COMPRESSED_CERTIFICATE) and not CheckMessageType(MessageType, SSL3_MT_CERTIFICATE) then
    Exit;
  if not ProcessCertificate13(MessageType, Body) then Exit;
  HashMessage(Raw);
  NextMessage;
  FState := state13_verify_certificate;
  Result := ssl_hs_ok;
end;

{ The server signs all messages so far, and so shows that it has the private key of its
  certificate. }
function TSSLClient.ReadCertificateVerify13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw, Signature: TCBS;
  SigAlg: Word;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_CERTIFICATE_VERIFY) then Exit;
  if not CBS_get_u16(Body, SigAlg) or not CBS_get_u16_length_prefixed(Body, Signature) or (CBS_len(Body) <> 0) then
  begin
    Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
    Exit;
  end;
  if not CheckSignatureAlgorithm(SigAlg) then Exit;
  { 64 spaces and some words come first, so that it cannot be taken for a signature of
    anything else }
  if not VerifySignature(SigAlg, Signature, StringOfChar(AnsiChar(' '), 64) + 'TLS 1.3, server CertificateVerify'#0 +
    TranscriptHash) then Exit;
  HashMessage(Raw);
  NextMessage;
  FState := state13_read_finished;
  Result := ssl_hs_ok;
end;

{ The server's checksum, and then ours. After that the keys for the data are used. }
function TSSLClient.ReadFinished13: TSSLWait;
var
  MessageType: Byte;
  Body, Raw: TCBS;
  Expected: RawByteString;
  Cbb: TCBB;
begin
  if not GetMessage(MessageType, Body, Raw) then Exit(ssl_hs_read_message);
  Result := ssl_hs_error;
  if not CheckMessageType(MessageType, SSL3_MT_FINISHED) then Exit;
  Expected := FinishedMac13(FServerHandshakeSecret);
  if (CBS_len(Body) <> System.Length(Expected)) or
    (CRYPTO_memcmp(Body.Data, @Expected[1], System.Length(Expected)) <> 0) then
  begin
    Fail('DIGEST_CHECK_FAILED', SSL_AD_DECRYPT_ERROR);
    Exit;
  end;
  HashMessage(Raw);
  AdvanceSecret(StringOfChar(AnsiChar(#0), EVP_MD_size(FCipher.Prf)));
  FClientTrafficSecret := DeriveSecret('c ap traffic');
  FServerTrafficSecret := DeriveSecret('s ap traffic');
  FExporterSecret := DeriveSecret('exp master');
  if HasMoreMessages then Exit;
  NextMessage;

  { no certificate: no context, and an empty list }
  if FCertRequest then
  begin
    CBB_init(Cbb);
    CBB_add_u8(Cbb, 0);
    CBB_add_u24(Cbb, 0);
    AddMessage(SSL3_MT_CERTIFICATE, Cbb);
  end;
  CBB_init(Cbb);
  CBB_add_bytes(Cbb, FinishedMac13(FClientHandshakeSecret));
  AddMessage(SSL3_MT_FINISHED, Cbb);
  FlushMessages;
  SetTrafficKeys13(FWrite, FClientTrafficSecret);
  SetTrafficKeys13(FRead, FServerTrafficSecret);
  FClientHandshakeSecret := '';
  FServerHandshakeSecret := '';
  FState := state_done;
  Result := ssl_hs_ok;
end;

{ What may come later in TLS 1.3: tickets for resuming, which are only looked at, and
  the news that the server uses new keys from now on. }
function TSSLClient.PostHandshake13(MessageType: Byte; Body: TCBS): Boolean;
var
  Lifetime, AgeAdd: LongWord;
  Nonce, Ticket, Extensions: TCBS;
  Wanted: array[0..1] of TSSLExtension;
  Flags: TCBS;
  MaxEarlyData: LongWord;
  Request: Byte;
  Cbb: TCBB;

  { the next secret comes from the last one, and nobody can go back }
  procedure Rotate(var Direction: TSSLAeadContext; var Secret: RawByteString);
  begin
    Secret := CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, Secret, 'traffic upd', '', EVP_MD_size(FCipher.Prf));
    SetTrafficKeys13(Direction, Secret);
  end;

begin
  Result := False;
  case MessageType of
    SSL3_MT_NEW_SESSION_TICKET:
    begin
      if FWriteClosed then Exit(True);
      if not CBS_get_u32(Body, Lifetime) or not CBS_get_u32(Body, AgeAdd) or
        not CBS_get_u8_length_prefixed(Body, Nonce) or not CBS_get_u16_length_prefixed(Body, Ticket) or
        (CBS_len(Ticket) = 0) or not CBS_get_u16_length_prefixed(Body, Extensions) or (CBS_len(Body) <> 0) then
      begin
        Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      Wanted[0] := NewExtension(TLSEXT_TYPE_early_data, True);
      Wanted[1] := NewExtension(TLSEXT_TYPE_tls_flags, True);
      if not ParseExtensions(Extensions, Wanted, True) then Exit;
      if Wanted[0].Present and (not CBS_get_u32(Wanted[0].Data, MaxEarlyData) or
        (CBS_len(Wanted[0].Data) <> 0)) then
      begin
        Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      if Wanted[1].Present then
      begin
        if not CBS_get_u8_length_prefixed(Wanted[1].Data, Flags) or (CBS_len(Wanted[1].Data) <> 0) or
          (CBS_len(Flags) = 0) then
        begin
          Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
          Exit;
        end;
        { it must not be longer than it has to }
        if Flags.Data[Flags.Len - 1] = 0 then
        begin
          Fail('DECODE_ERROR', SSL_AD_ILLEGAL_PARAMETER);
          Exit;
        end;
      end;
    end;
    SSL3_MT_KEY_UPDATE:
    begin
      Inc(FKeyUpdates);
      if FKeyUpdates > kMaxKeyUpdates then
      begin
        Fail('TOO_MANY_KEY_UPDATES', SSL_AD_UNEXPECTED_MESSAGE);
        Exit;
      end;
      if not CBS_get_u8(Body, Request) or (CBS_len(Body) <> 0) or (Request > 1) then
      begin
        Fail('DECODE_ERROR', SSL_AD_DECODE_ERROR);
        Exit;
      end;
      if HasMoreMessages then Exit;
      Rotate(FRead, FServerTrafficSecret);
      { It wants new ones from us as well. One answer does for many requests, as long as
        nothing was sent in between. }
      if (Request = 1) and not FKeyUpdatePending and not FWriteClosed then
      begin
        CBB_init(Cbb);
        CBB_add_u8(Cbb, 0);
        AddMessage(SSL3_MT_KEY_UPDATE, Cbb);
        FlushMessages;
        Rotate(FWrite, FClientTrafficSecret);
        FKeyUpdatePending := True;
      end;
    end;
  else
    Fail('UNEXPECTED_MESSAGE', SSL_AD_UNEXPECTED_MESSAGE);
    Exit;
  end;
  Result := True;
end;

{ ---- all together ---- }

{ goes on as far as it can }
function TSSLClient.DoHandshake: TSSLWait;
begin
  repeat
    case FState of
      state_start: Result := StartConnect;
      state_read_server_hello: Result := ReadServerHello;
      state12_read_certificate: Result := ReadCertificate12;
      state12_read_certificate_status: Result := ReadCertificateStatus12;
      state12_verify_certificate:
      begin
        Result := VerifyCertificates;
        if Result = ssl_hs_ok then FState := state12_read_key_exchange;
      end;
      state12_read_key_exchange: Result := ReadKeyExchange12;
      state12_read_certificate_request: Result := ReadCertificateRequest12;
      state12_read_hello_done: Result := ReadHelloDone12;
      state12_send_second_flight: Result := SendSecondFlight12;
      state12_read_change_cipher_spec: Exit(ssl_hs_read_change_cipher_spec);
      state12_read_finished: Result := ReadFinished12;
      state13_read_hello_retry_request: Result := ReadHelloRetryRequest13;
      state13_read_server_hello: Result := ReadServerHello13;
      state13_read_encrypted_extensions: Result := ReadEncryptedExtensions13;
      state13_read_certificate_request: Result := ReadCertificateRequest13;
      state13_read_certificate: Result := ReadCertificate13;
      state13_verify_certificate:
      begin
        Result := VerifyCertificates;
        if Result = ssl_hs_ok then FState := state13_read_certificate_verify;
      end;
      state13_read_certificate_verify: Result := ReadCertificateVerify13;
      state13_read_finished: Result := ReadFinished13;
    else
      Exit(ssl_hs_ok);
    end;
  until Result <> ssl_hs_ok;
end;

{ Works on all that has come. }
procedure TSSLClient.Run;
var
  Wait: TSSLWait;
  RecordType, MessageType: Byte;
  P: PByte;
  Len: SizeInt;
  Body, Raw: TCBS;
begin
  while FStatus in [ssl_handshake, ssl_waiting_for_verify, ssl_open] do
  begin
    if FState <> state_done then
    begin
      Wait := DoHandshake;
      case Wait of
        ssl_hs_error: Break;
        ssl_hs_certificate_verify:
        begin
          FStatus := ssl_waiting_for_verify;
          Break;
        end;
        ssl_hs_ok:
        begin
          FStatus := ssl_open;
          Continue;
        end;
      end;
      FStatus := ssl_handshake;
    end
    else
    begin
      Wait := ssl_hs_ok;
      if GetMessage(MessageType, Body, Raw) then
      begin
        if FVersion >= TLS1_3_VERSION then
        begin
          if not PostHandshake13(MessageType, Body) then Break;
        end
        else if (MessageType <> SSL3_MT_HELLO_REQUEST) or (CBS_len(Body) <> 0) then
        begin
          Fail('BAD_HELLO_REQUEST', SSL_AD_DECODE_ERROR);
          Break;
        end
        else
        begin
          { The server of TLS 1.2 wants to agree anew, which is a source of trouble. }
          Fail('NO_RENEGOTIATION', SSL_AD_NO_RENEGOTIATION);
          Break;
        end;
        NextMessage;
        Continue;
      end;
    end;

    case OpenRecord(RecordType, P, Len) of
      ssl_open_partial, ssl_open_error: Break;
      ssl_open_discard: Continue;
      ssl_open_close_notify:
      begin
        if FState = state_done then FStatus := ssl_closed else Fail('CONNECTION_CLOSED', 0);
        Break;
      end;
    end;

    if Wait = ssl_hs_read_change_cipher_spec then
    begin
      if RecordType <> SSL3_RT_CHANGE_CIPHER_SPEC then
      begin
        Fail('UNEXPECTED_RECORD', SSL_AD_UNEXPECTED_MESSAGE);
        Break;
      end;
      if (Len <> 1) or (P[0] <> 1) then
      begin
        Fail('BAD_CHANGE_CIPHER_SPEC', SSL_AD_ILLEGAL_PARAMETER);
        Break;
      end;
      { a message that began before it would end with other keys }
      if FMessages <> '' then
      begin
        Fail('EXCESS_HANDSHAKE_DATA', SSL_AD_UNEXPECTED_MESSAGE);
        Break;
      end;
      ChangeCipherState12(FRead, True);
      FState := state12_read_finished;
    end
    else if RecordType = SSL3_RT_HANDSHAKE then
    begin
      SetLength(FMessages, System.Length(FMessages) + Len);
      if Len > 0 then Move(P^, FMessages[System.Length(FMessages) - Len + 1], Len);
    end
    else if (FState = state_done) and (RecordType = SSL3_RT_APPLICATION_DATA) then
    begin
      if Len = 0 then Continue;
      FKeyUpdates := 0;
      if FPlainPos = System.Length(FPlain) then
      begin
        FPlain := '';
        FPlainPos := 0;
      end;
      SetLength(FPlain, System.Length(FPlain) + Len);
      Move(P^, FPlain[System.Length(FPlain) - Len + 1], Len);
    end
    else
    begin
      Fail('UNEXPECTED_RECORD', SSL_AD_UNEXPECTED_MESSAGE);
      Break;
    end;
  end;

  { what is done with is forgotten, now that nothing points into it }
  if FInPos = System.Length(FIn) then
  begin
    FIn := '';
    FInPos := 0;
  end
  else if FInPos > 65536 then
  begin
    System.Delete(FIn, 1, FInPos);
    FInPos := 0;
  end;
end;

procedure TSSLClient.Connect;
begin
  Run;
end;

procedure TSSLClient.Receive(P: Pointer; Len: SizeInt);
begin
  if Len > 0 then
  begin
    SetLength(FIn, System.Length(FIn) + Len);
    Move(P^, FIn[System.Length(FIn) - Len + 1], Len);
  end;
  if FStatus <> ssl_waiting_for_verify then Run;
end;

procedure TSSLClient.Resume;
begin
  Run;
end;

function TSSLClient.TakeOutput: RawByteString;
begin
  Result := FOut;
  FOut := '';
end;

function TSSLClient.HasOutput: Boolean;
begin
  Result := FOut <> '';
end;

function TSSLClient.CanWrite: Boolean;
begin
  if FWriteClosed then Exit(False);
  Result := (FStatus in [ssl_open, ssl_closed]) or
    { Our Finished is sent, and the server's is not here. The request may go already if
      the server is known to be a modern one, which the protocol it has chosen shows. }
    (FalseStart and (FStatus = ssl_handshake) and
    (FState in [state12_read_change_cipher_spec, state12_read_finished]) and (FAlpnSelected <> ''));
end;

procedure TSSLClient.Write(P: Pointer; Len: SizeInt);
begin
  if not CanWrite then Exit;
  SealRecords(SSL3_RT_APPLICATION_DATA, P, Len);
  FKeyUpdatePending := False;
end;

{ all messages are in the secrets of TLS 1.3 anyway }
function TSSLClient.GetExtendedMasterSecret: Boolean;
begin
  Result := FExtendedMasterSecret or (FVersion >= TLS1_3_VERSION);
end;

function TSSLClient.Pending: SizeInt;
begin
  Result := System.Length(FPlain) - FPlainPos;
end;

function TSSLClient.Read(P: Pointer; MaxLen: SizeInt): SizeInt;
begin
  Result := Pending;
  if Result > MaxLen then Result := MaxLen;
  if Result = 0 then Exit;
  Move(FPlain[FPlainPos + 1], P^, Result);
  Inc(FPlainPos, Result);
end;

procedure TSSLClient.Shutdown;
begin
  if (FStatus in [ssl_open, ssl_closed]) and not FWriteClosed then SendAlert(1, SSL_AD_CLOSE_NOTIFY);
end;

function TSSLClient.ExportKeyingMaterial(const ALabel, Context: RawByteString; UseContext: Boolean;
  Len: LongInt): RawByteString;
var Seed: TCBB;
begin
  if not (FStatus in [ssl_open, ssl_closed]) and not CanWrite then Exit('');
  if FVersion >= TLS1_3_VERSION then
    Exit(CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, CRYPTO_tls13_hkdf_expand_label(FCipher.Prf, FExporterSecret,
      ALabel, EVP_Digest(FCipher.Prf, ''), EVP_MD_size(FCipher.Prf)), 'exporter', EVP_Digest(FCipher.Prf, Context),
      Len));
  CBB_init(Seed);
  CBB_add_bytes(Seed, FClientRandom + FServerRandom);
  if UseContext then
  begin
    CBB_add_u16(Seed, System.Length(Context));
    CBB_add_bytes(Seed, Context);
  end;
  Result := CRYPTO_tls1_prf(FCipher.Prf, FMasterSecret, ALabel, CBB_string(Seed), '', Len);
end;

end.
