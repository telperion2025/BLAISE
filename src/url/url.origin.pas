{ url.origin - who a page belongs to. Two pages may only see into each other
  if their origins are the same. Ported from url/origin.h and .cc, Chromium
  150.0.7871.323. Copyright 2015 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  There are two kinds:
  - One with scheme, host and port, like https://example.com. All that have
    these the same are the same.
  - An opaque one, like that of a data: address. It is only the same as itself
    and its copies. It may still know the scheme, host and port of the page it
    was made by, the precursor, but that says only where it comes from: do not
    decide by it what a page may do.

    A := TOrigin.Create_(GURL('https://example.com/a'));
    A.IsSameOriginWith(GURL('https://example.com/b')) is True

  Opaque ones are told apart by 128 bits of chance, the nonce. It is drawn when
  it is first needed, as most never are compared.

  What is different here:
  - Copies share one nonce, and it stays undrawn when a copy is made. In C++ it
    is drawn then, but for a move, which Pascal does not have: here all that a
    function returns would be drawn. Nobody can tell the difference but by
    GetDebugString. Threads may draw it at the same time.
  - Whoever gives a nonce gives the token. An empty one stands for a new one.
  - What was only for friends, to send origins between processes and to store
    them, is public, and says so.
  - What is only for Android and for traces is left out. }
unit url.origin;

{$mode delphi}{$H+}

interface

uses base.strings.string_view, base.unguessable_token, url.gurl, url.scheme_host_port;

type
  TOrigin = record
  private type
    TNonce = record
      { kUndrawn, kDrawing or kDrawn }
      State: LongInt;
      Token: TUnguessableToken;
    end;
    PNonce = ^TNonce;
  private
    { for an opaque one this is the precursor }
    FTuple: TSchemeHostPort;
    { None, or one if it is opaque. All copies have the same }
    FNonce: array of TNonce;
    class function NewOpaque: TOrigin; static;
    class function WithTuple(const Tuple: TSchemeHostPort): TOrigin; static;
    class function WithNonce(const Precursor: TSchemeHostPort; const Token: TUnguessableToken): TOrigin; static;
    procedure NewNonce;
    { draws it, if nobody has }
    function NonceToken: TUnguessableToken;
    { empty, if it is not drawn }
    function RawNonceToken: TUnguessableToken;
  public
    { a new opaque one, without precursor }
    class operator Initialize(var A: TOrigin);
    { that of an address. It is a new opaque one if that is not valid, or has
      a scheme like data: whose pages belong to nobody. For blob: and
      filesystem: it is that of the address inside }
    class function Create_(const Url: TGURL): TOrigin; static;
    { that of a page a page of Base has opened. This has to be used for what
      comes from there, for about:blank belongs to who has opened it, and what
      would be opaque gets Base as precursor }
    class function Resolve(const Url: TGURL; const Base: TOrigin): TOrigin; static;
    { for the one who makes the origins of sandboxed pages }
    class function CreateWithNonce(const Nonce: TUnguessableToken; const Tuple: TSchemeHostPort): TOrigin; static;
    { They take what is already canonical, and nothing else: False otherwise.
      For what comes from another process }
    class function UnsafelyCreateTupleOriginWithoutNormalization(const AScheme, AHost: RawByteString; APort: Word;
      out Origin: TOrigin): Boolean; static;
    { only for sending and storing origins. The three may be empty }
    class function UnsafelyCreateOpaqueOriginWithoutNormalization(const PrecursorScheme, PrecursorHost: RawByteString;
      PrecursorPort: Word; const Nonce: TUnguessableToken; out Origin: TOrigin): Boolean; static;
    { It must be canonical, and nobody looks whether it is }
    class function CreateFromNormalizedTuple(const AScheme, AHost: RawByteString; APort: Word): TOrigin; static;
    { only for sending and storing origins }
    class function CreateOpaqueFromNormalizedPrecursorTuple(const PrecursorScheme, PrecursorHost: RawByteString;
      PrecursorPort: Word; const Nonce: TUnguessableToken): TOrigin; static;

    { empty, and 0, if it is opaque }
    function Scheme: RawByteString;
    function Host: RawByteString;
    function Port: Word;
    function Opaque: Boolean; inline;
    { As HTML has it: https://example.com, and null for all opaque ones. So
      two that are not the same may have the same text; and file: never says
      its host }
    function Serialize: RawByteString;
    function IsSameOriginWith(const Other: TOrigin): Boolean; overload;
    { False if this one is opaque }
    function IsSameOriginWith(const Url: TGURL): Boolean; overload;
    { Can a page with this address have this origin? True does not say that it
      has: about:blank can have any }
    function CanBeDerivedFrom(const Url: TGURL): Boolean;
    { where it comes from; not valid if that is unknown }
    function GetTupleOrPrecursorTupleIfOpaque: TSchemeHostPort;
    { with / as path. Not valid if it is opaque }
    function GetURL: TGURL;
    { is the host in this domain? Never, if it is opaque }
    function DomainIs(const CanonicalDomain: TStringView): Boolean;
    { an opaque one with this one, or its precursor, as precursor }
    function DeriveNewOpaqueOrigin: TOrigin;
    { for people, and for logs }
    function GetDebugString(IncludeNonce: Boolean = True): RawByteString;
    { for a table }
    function Hash: SizeUInt;

    { The rest is only for sending and storing origins, and for tests. The
      token is a secret: a page that knows it can be taken for the other }
    { empty if it is not opaque; this draws it }
    function GetNonceForSerialization: TUnguessableToken;
    function HasNonceBeenDrawn: Boolean;
    { A nonce that is not drawn stays so, and comes back as a new one }
    function SerializeWithNonce(out Text: RawByteString): Boolean;
    function SerializeWithNonceAndInitIfNeeded(out Text: RawByteString): Boolean;
    class function Deserialize(const Text: TStringView; out Origin: TOrigin): Boolean; static;

    class operator Equal(const A, B: TOrigin): Boolean;
    class operator NotEqual(const A, B: TOrigin): Boolean;
    { by scheme, host and port, then by nonce }
    class operator LessThan(const A, B: TOrigin): Boolean;
  end;

function IsSameOriginWith(const A, B: TGURL): Boolean;

implementation

uses
  base.base64, base.containers.span, base.hash.hash, base.pickle, base.strings.string_util, url.url_constants,
  url.url_util;

{ how far the nonce is }
const
  kUndrawn = 0;
  kDrawing = 1;
  kDrawn = 2;

function Contains(const Schemes: TStringArray; const Scheme: RawByteString): Boolean;
var S: RawByteString;
begin
  for S in Schemes do
    if S = Scheme then Exit(True);
  Result := False;
end;

{ ---- the nonce ---- }

procedure TOrigin.NewNonce;
begin
  { a new array and not a change in the old one, which the copies still have }
  FNonce := nil;
  SetLength(FNonce, 1);
end;

function TOrigin.RawNonceToken: TUnguessableToken;
begin
  if FNonce[0].State <> kDrawn then Exit(TUnguessableToken.Null);
  { what State says is only true for Token if they are read in this order }
  ReadBarrier;
  Result := FNonce[0].Token;
end;

function TOrigin.NonceToken: TUnguessableToken;
var N: PNonce;
begin
  N := @FNonce[0];
  if N^.State <> kDrawn then
  begin
    { only the thread that turns this from undrawn to drawing draws it }
    if InterlockedCompareExchange(N^.State, kDrawing, kUndrawn) = kUndrawn then
    begin
      N^.Token := TUnguessableToken.Create_;
      { the token must be seen by all before State says that it is there }
      WriteBarrier;
      N^.State := kDrawn;
    end
    else
      { another thread is at it; that takes no time }
      while InterlockedCompareExchange(N^.State, kDrawn, kDrawn) <> kDrawn do ThreadSwitch;
  end;
  ReadBarrier;
  Result := N^.Token;
end;

{ ---- making one ---- }

class operator TOrigin.Initialize(var A: TOrigin);
begin
  { whatever has not been given an origin belongs to nobody }
  A.NewNonce;
end;

class function TOrigin.NewOpaque: TOrigin;
begin
  Result.FTuple := Default(TSchemeHostPort);
  Result.NewNonce;
end;

class function TOrigin.WithTuple(const Tuple: TSchemeHostPort): TOrigin;
begin
  Assert(Tuple.IsValid);
  Result.FTuple := Tuple;
  { no nonce: that is what says that it is not opaque }
  Result.FNonce := nil;
end;

class function TOrigin.WithNonce(const Precursor: TSchemeHostPort; const Token: TUnguessableToken): TOrigin;
begin
  Result.FTuple := Precursor;
  Result.NewNonce;
  { no token was given: one is drawn now }
  if Token.IsEmpty then
    Result.NonceToken
  else
  begin
    { nobody else has this array yet, so it can be done without care }
    Result.FNonce[0].Token := Token;
    Result.FNonce[0].State := kDrawn;
  end;
end;

class function TOrigin.Create_(const Url: TGURL): TOrigin;
var Tuple: TSchemeHostPort;
begin
  if not Url.IsValid then Exit(NewOpaque);
  if Url.SchemeIsFileSystem then
    Tuple := TSchemeHostPort.Create(Url.InnerUrl)
  else if Url.SchemeIsBlob then
    { Not all of these have an address inside, but blob:null/... then gives
      one that is not valid. What the blob itself belongs to is known only to
      who has made it }
    Tuple := TSchemeHostPort.Create(GURL(Url.GetContentPiece))
  else
  begin
    Tuple := TSchemeHostPort.Create(Url);
    Assert(not Tuple.IsValid or Url.IsStandard or Contains(GetLocalSchemes, Url.Scheme) or
      AllowNonStandardSchemesForAndroidWebView);
  end;
  if not Tuple.IsValid then Exit(NewOpaque);
  Result := WithTuple(Tuple);
end;

class function TOrigin.Resolve(const Url: TGURL; const Base: TOrigin): TOrigin;
var R: TOrigin;
begin
  if Url.SchemeIs(kAboutScheme) or Url.IsEmpty then
    R := Base
  else
  begin
    { it says itself whom it belongs to }
    R := Create_(Url);
    if R.Opaque then R := Base.DeriveNewOpaqueOrigin;
  end;
  { which may be Base }
  Result := R;
end;

class function TOrigin.CreateWithNonce(const Nonce: TUnguessableToken; const Tuple: TSchemeHostPort): TOrigin;
begin
  CHECK(not Nonce.IsEmpty);
  Result := WithNonce(Tuple, Nonce);
end;

class function TOrigin.UnsafelyCreateTupleOriginWithoutNormalization(const AScheme, AHost: RawByteString; APort: Word;
  out Origin: TOrigin): Boolean;
var Tuple: TSchemeHostPort;
begin
  Tuple := TSchemeHostPort.Create(AScheme, AHost, APort, TConstructPolicy.CHECK_CANONICALIZATION);
  Result := Tuple.IsValid;
  if Result then Origin := WithTuple(Tuple);
end;

class function TOrigin.UnsafelyCreateOpaqueOriginWithoutNormalization(const PrecursorScheme,
  PrecursorHost: RawByteString; PrecursorPort: Word; const Nonce: TUnguessableToken; out Origin: TOrigin): Boolean;
var Precursor: TSchemeHostPort;
begin
  Precursor := TSchemeHostPort.Create(PrecursorScheme, PrecursorHost, PrecursorPort,
    TConstructPolicy.CHECK_CANONICALIZATION);
  { what is not valid has only one form that is canonical }
  Result := Precursor.IsValid or ((PrecursorScheme = '') and (PrecursorHost = '') and (PrecursorPort = 0));
  if Result then Origin := WithNonce(Precursor, Nonce);
end;

class function TOrigin.CreateFromNormalizedTuple(const AScheme, AHost: RawByteString; APort: Word): TOrigin;
var Tuple: TSchemeHostPort;
begin
  Tuple := TSchemeHostPort.Create(AScheme, AHost, APort, TConstructPolicy.ALREADY_CANONICALIZED);
  { the caller has promised that it is right; if not, it belongs to nobody }
  if Tuple.IsValid then Result := WithTuple(Tuple) else Result := NewOpaque;
end;

class function TOrigin.CreateOpaqueFromNormalizedPrecursorTuple(const PrecursorScheme, PrecursorHost: RawByteString;
  PrecursorPort: Word; const Nonce: TUnguessableToken): TOrigin;
begin
  Result := WithNonce(TSchemeHostPort.Create(PrecursorScheme, PrecursorHost, PrecursorPort,
    TConstructPolicy.ALREADY_CANONICALIZED), Nonce);
end;

function TOrigin.DeriveNewOpaqueOrigin: TOrigin;
begin
  { an opaque one hands on its precursor }
  Result := WithNonce(FTuple, TUnguessableToken.Null);
end;

{ ---- asking it ---- }

function TOrigin.Opaque: Boolean;
begin
  Result := FNonce <> nil;
end;

function TOrigin.Scheme: RawByteString;
begin
  if Opaque then Result := '' else Result := FTuple.Scheme;
end;

function TOrigin.Host: RawByteString;
begin
  if Opaque then Result := '' else Result := FTuple.Host;
end;

function TOrigin.Port: Word;
begin
  if Opaque then Result := 0 else Result := FTuple.Port;
end;

function TOrigin.GetTupleOrPrecursorTupleIfOpaque: TSchemeHostPort;
begin
  Result := FTuple;
end;

function TOrigin.Serialize: RawByteString;
begin
  if Opaque then Result := 'null'
  { the host of a file is not shown: HTML leaves it open }
  else if Scheme = kFileScheme then Result := 'file://'
  else Result := FTuple.Serialize;
end;

function TOrigin.GetURL: TGURL;
begin
  if Opaque then Result := GURL
  else if Scheme = kFileScheme then Result := GURL('file:///')
  else Result := FTuple.GetURL;
end;

function TOrigin.IsSameOriginWith(const Other: TOrigin): Boolean;
begin
  { That of a data: page opened twice is not the same, though the address is;
    and what is not opaque is the same if its three parts are }
  Result := Self = Other;
end;

function TOrigin.IsSameOriginWith(const Url: TGURL): Boolean;
begin
  if Opaque then Exit(False);
  { which is opaque for about:, and then not the same }
  Result := IsSameOriginWith(TOrigin.Create_(Url));
end;

function TOrigin.CanBeDerivedFrom(const Url: TGURL): Boolean;
begin
  Assert(Url.IsValid);
  { Schemes whose pages belong to nobody have opaque origins. about: is one of
    them, but its pages belong to who has opened them }
  if Contains(GetNoAccessSchemes, Url.Scheme) and not Url.SchemeIs(kAboutScheme) then
  begin
    if not Opaque then Exit(False);
    { without precursor nothing speaks against it }
    if not FTuple.IsValid then Exit(True);
  end;
  if Url.IsStandard then
  begin
    { so filesystem: is, and it belongs to the address inside }
    if Url.SchemeIsFileSystem then Exit(TSchemeHostPort.Create(Url.InnerUrl) = FTuple);
    Exit(TSchemeHostPort.Create(Url) = FTuple);
  end;
  if Url.SchemeIsBlob then
  begin
    if not FTuple.IsValid then Exit(True);
    Exit(TSchemeHostPort.Create(GURL(Url.GetContentPiece)) = FTuple);
  end;
  Assert(not Url.IsStandard);
  { what is not standard is not in all cases bound to one origin }
  if Url.SchemeIs(kAboutScheme) then Exit(True);
  if Url.SchemeIs(kDataScheme) then Exit(Opaque);
  if not FTuple.IsValid then Exit(True);
  { it is valid here only for a local scheme, or old Android's WebView }
  Result := TSchemeHostPort.Create(Url) = FTuple;
end;

function TOrigin.DomainIs(const CanonicalDomain: TStringView): Boolean;
begin
  Result := not Opaque and url.url_util.DomainIs(SV(FTuple.Host), CanonicalDomain);
end;

function TOrigin.GetDebugString(IncludeNonce: Boolean): RawByteString;
var
  R: RawByteString;
  Token: TUnguessableToken;
begin
  { what HTML says comes first, and in brackets what is behind it }
  R := Serialize;
  if not Opaque then
  begin
    { that does not say all about these }
    if Scheme = kFileScheme then R := R + ' [internally: ' + FTuple.Serialize + ']';
    Exit(R);
  end;
  R := R + ' [internally:';
  if IncludeNonce then
  begin
    { not drawn for this: looking must not change anything }
    Token := RawNonceToken;
    if Token.IsEmpty then R := R + ' (nonce TBD)' else R := R + ' (' + Token.ToString + ')';
  end;
  if FTuple.IsValid then R := R + ' derived from ' + FTuple.Serialize + ']' else R := R + ' anonymous]';
  Result := R;
end;

function TOrigin.Hash: SizeUInt;
begin
  { what is the same must have the same number: all that Equal looks at goes
    in }
  Result := HashCombine(PersistentHash(SV(FTuple.Scheme)), PersistentHash(SV(FTuple.Host)));
  Result := HashCombine(Result, FTuple.Port);
  { this draws the nonce, as a table needs a number that stays }
  if Opaque then Result := HashCombine(Result, NonceToken.Hash);
end;

{ ---- sending and storing ---- }

function TOrigin.GetNonceForSerialization: TUnguessableToken;
begin
  if Opaque then Result := NonceToken else Result := TUnguessableToken.Null;
end;

function TOrigin.HasNonceBeenDrawn: Boolean;
begin
  Result := Opaque and not RawNonceToken.IsEmpty;
end;

{ An origin is written as a pickle in Base64: the text of its three parts, and
  for an opaque one the two halves of the token, which are 0 if there is none
  yet. That is how old profiles have them, so it cannot be changed }
function TOrigin.SerializeWithNonce(out Text: RawByteString): Boolean;
var
  Pickle: TPickle;
  Token: TUnguessableToken;
begin
  Text := '';
  { there is nothing to write about }
  if not Opaque and not FTuple.IsValid then Exit(False);
  Pickle := TPickle.Create;
  try
    Pickle.WriteString(SV(FTuple.Serialize));
    if Opaque then
    begin
      Token := RawNonceToken;
      if Token.IsEmpty then
      begin
        Pickle.WriteUInt64(0);
        Pickle.WriteUInt64(0);
      end
      else
      begin
        Pickle.WriteUInt64(Token.GetHighForSerialization);
        Pickle.WriteUInt64(Token.GetLowForSerialization);
      end;
    end;
    { together they are one text, which could be the key of something }
    Text := Base64Encode(Pickle.AsBytes);
  finally
    Pickle.Free;
  end;
  Result := True;
end;

function TOrigin.SerializeWithNonceAndInitIfNeeded(out Text: RawByteString): Boolean;
begin
  { only so that it is drawn; the token itself is not needed here }
  GetNonceForSerialization;
  Result := SerializeWithNonce(Text);
end;

class function TOrigin.Deserialize(const Text: TStringView; out Origin: TOrigin): Boolean;
var
  Data: RawByteString;
  Reader: TPickleIterator;
  PickledUrl: TStringView;
  Url: TGURL;
  Tuple: TSchemeHostPort;
  NonceHigh, NonceLow: QWord;
  Token: TUnguessableToken;
begin
  { whoever wrote this may have written anything, so each step can fail }
  if not Base64Decode(Text, Data) then Exit(False);
  Reader := TPickleIterator.WithData(AsByteSpan(Data));
  if not Reader.ReadStringPiece(PickledUrl) then Exit(False);
  Url := GURL(PickledUrl);
  Tuple := TSchemeHostPort.Create(Url);
  { nothing behind the three parts: it is not opaque }
  if Reader.ReachedEnd then
  begin
    { What is valid as an address need not be as an origin. The original
      relies on nobody having written such a one }
    if not Url.IsValid or not Tuple.IsValid then Exit(False);
    Origin := WithTuple(Tuple);
    Exit(True);
  end;
  { two halves of 64 bits }
  if not Reader.ReadUInt64(NonceHigh) or not Reader.ReadUInt64(NonceLow) then Exit(False);
  if TUnguessableToken.Deserialize(NonceHigh, NonceLow, Token) then
    Origin := WithNonce(Tuple, Token)
  else
  begin
    { it was not drawn, and is not now }
    Origin.NewNonce;
    Origin.FTuple := Tuple;
  end;
  Result := True;
end;

{ ---- comparing ---- }

class operator TOrigin.Equal(const A, B: TOrigin): Boolean;
var TokenA: TUnguessableToken;
begin
  { precursors count too, though the nonce alone would do }
  if (A.FTuple <> B.FTuple) or (A.Opaque <> B.Opaque) then Exit(False);
  { neither is opaque, or one is a copy of the other }
  if Pointer(A.FNonce) = Pointer(B.FNonce) then Exit(True);
  { one that is not drawn cannot be the same as any other }
  TokenA := A.RawNonceToken;
  Result := not TokenA.IsEmpty and (TokenA = B.RawNonceToken);
end;

class operator TOrigin.NotEqual(const A, B: TOrigin): Boolean;
begin
  Result := not (A = B);
end;

class operator TOrigin.LessThan(const A, B: TOrigin): Boolean;
begin
  if A.FTuple < B.FTuple then Exit(True);
  if B.FTuple < A.FTuple then Exit(False);
  { the ones that are not opaque come first }
  if not A.Opaque or not B.Opaque then Exit(B.Opaque and not A.Opaque);
  if Pointer(A.FNonce) = Pointer(B.FNonce) then Exit(False);
  { a place in an order needs numbers on both sides, so this draws them }
  Result := A.NonceToken < B.NonceToken;
end;

function IsSameOriginWith(const A, B: TGURL): Boolean;
begin
  Result := TOrigin.Create_(A).IsSameOriginWith(TOrigin.Create_(B));
end;

end.
