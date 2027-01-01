{ url.gurl - a web address in its canonical form, and where its parts are.
  Ported from url/gurl.h and .cc, Chromium 150.0.7871.323. Copyright 2013 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

    Url := GURL('http://www.google.com/search?q=a');
    if Url.IsValid and Url.SchemeIsHTTPOrHTTPS then Show(Url.Host);

  What is different here:
  - A part as a view (host() of the original) is called HostPiece, and as a
    string of its own (GetHost()) Host, and so on. A view is good for as long
    as the address is, and is not changed.
  - The address inside of a filesystem: one is shared by the copies, which is
    safe because nobody changes it.
  - Whether the scheme is http is not remembered: the original has that as an
    experiment that is off.
  - Tracing and the counting of memory are left out. }
unit url.gurl;

{$mode delphi}{$H+}

interface

uses base.strings.string_view, url.url_parse, url.url_canon;

type
  TGURL = record
  private
    { the text, canonical if FIsValid; or else as far as it got }
    FSpec: RawByteString;
    FIsValid: Boolean;
    { where the parts are in FSpec }
    FParsed: TParsed;
    { none or one }
    FInner: array of TGURL;
    { the text that the canonicalizer has written }
    procedure Take(var Output: TCanonOutput);
    { makes FInner from FParsed }
    procedure InitInner;
    procedure InitFromCanonicalSpec;
    { the view of a part; empty if it is not there }
    function PieceOf(const Comp: TComponent): TStringView;
    function IsAboutUrl(const AllowedPath: RawByteString): Boolean;
  public
    class operator Initialize(var A: TGURL);
    { any text, and what a user would mean by it: spaces around it are cut
      off, and so on }
    constructor Create(const Url: TStringView); overload;
    constructor Create(const Url: TStringView16); overload;
    { what has already gone through here, or was made by this program }
    constructor Create(const CanonicalSpec: RawByteString; const Parsed: TParsed; Valid: Boolean); overload;

    { An address that is not valid must never be fetched, or be compared for
      anything that has to do with safety }
    function IsValid: Boolean; inline;
    { it was empty; one that is not valid need not be }
    function IsEmpty: Boolean; inline;
    { empty when it is not valid }
    function Spec: RawByteString;
    { as it is, for showing it to people }
    function PossiblyInvalidSpec: RawByteString; inline;
    function ParsedForPossiblyInvalidSpec: TParsed; inline;

    { what a link on this page leads to; not valid if that is impossible }
    function Resolve(const Relative: TStringView): TGURL; overload;
    { Converter: what the character set of a page makes of a query, or nil for UTF-8 }
    function Resolve(const Relative: TStringView16; Converter: TCharsetConverter = nil): TGURL; overload;
    function ReplaceComponents(const Replacements: TReplacements): TGURL; overload;
    function ReplaceComponents(const Replacements: TReplacementsW): TGURL; overload;
    { http://host/ ; not valid for what is not standard }
    function GetWithEmptyPath: TGURL;
    { up to the last slash of the path }
    function GetWithoutFilename: TGURL;
    function GetWithoutRef: TGURL;
    { scheme, host and port. An origin should be asked for instead }
    function DeprecatedGetOriginAsURL: TGURL;
    { without user, password and ref, to be told to the next page }
    function GetAsReferrer: TGURL;

    { does // come after the scheme? }
    function IsStandard: Boolean;
    { about:blank or about:srcdoc, maybe with a query and a ref }
    function IsAboutBlank: Boolean;
    function IsAboutSrcdoc: Boolean;
    { LowerAsciiScheme must be in small letters }
    function SchemeIs(const LowerAsciiScheme: RawByteString): Boolean;
    function SchemeIsHTTPOrHTTPS: Boolean;
    function SchemeIsWSOrWSS: Boolean;
    function SchemeIsFile: Boolean;
    function SchemeIsFileSystem: Boolean;
    { is it sent encrypted? }
    function SchemeIsCryptographic: Boolean; overload;
    class function SchemeIsCryptographic(const LowerAsciiScheme: RawByteString): Boolean; overload; static;
    function SchemeIsBlob: Boolean;
    { nothing goes over the net for it }
    function SchemeIsLocal: Boolean;

    { what is behind the scheme, without the ref, but for javascript: }
    function GetContent: RawByteString;
    function GetContentPiece: TStringView;
    function HostIsIPAddress: Boolean;

    { the parts, without what is between them }
    function HasScheme: Boolean;
    function Scheme: RawByteString;
    function SchemePiece: TStringView;
    function HasUsername: Boolean;
    function Username: RawByteString;
    function UsernamePiece: TStringView;
    function HasPassword: Boolean;
    function Password: RawByteString;
    function PasswordPiece: TStringView;
    { False for an empty one too }
    function HasHost: Boolean;
    function Host: RawByteString;
    function HostPiece: TStringView;
    { only one that is written in it: see EffectiveIntPort }
    function HasPort: Boolean;
    function Port: RawByteString;
    function PortPiece: TStringView;
    function HasPath: Boolean;
    function Path: RawByteString;
    function PathPiece: TStringView;
    function HasQuery: Boolean;
    function Query: RawByteString;
    function QueryPiece: TStringView;
    function HasRef: Boolean;
    function Ref: RawByteString;
    function RefPiece: TStringView;

    { or PORT_UNSPECIFIED, or PORT_INVALID }
    function IntPort: LongInt;
    { if there is none, the scheme's own }
    function EffectiveIntPort: LongInt;
    function ExtractFileName: RawByteString;
    { path and query, as they are sent to a server }
    function PathForRequest: RawByteString;
    function PathForRequestPiece: TStringView;
    { IPv6 is [::1] in an address, and ::1 everywhere else }
    function HostNoBrackets: RawByteString;
    function HostNoBracketsPiece: TStringView;
    { is the host in this domain? }
    function DomainIs(const CanonicalDomain: TStringView): Boolean;
    function EqualsIgnoringRef(const Other: TGURL): Boolean;
    procedure Swap(var Other: TGURL);
    { the address inside of a filesystem: one }
    function HasInnerUrl: Boolean; inline;
    function InnerUrl: TGURL;
    { AllowedPath, or that with a slash }
    class function IsAboutPath(const ActualPath, AllowedPath: TStringView): Boolean; static;

    class operator Equal(const A, B: TGURL): Boolean;
    { Text must be canonical }
    class operator Equal(const A: TGURL; const Text: RawByteString): Boolean;
    class operator NotEqual(const A, B: TGURL): Boolean;
    class operator LessThan(const A, B: TGURL): Boolean;
  end;

function GURL: TGURL; overload;
function GURL(const Url: TStringView): TGURL; overload;
function GURL(const Url: TStringView16): TGURL; overload;
function GURL(const Url: RawByteString): TGURL; overload;
function GURL(const Url: UnicodeString): TGURL; overload;

implementation

uses url.url_constants, url.url_util;

function GURL: TGURL;
begin
  Result := Default(TGURL);
end;

function GURL(const Url: TStringView): TGURL;
begin
  Result := TGURL.Create(Url);
end;

function GURL(const Url: TStringView16): TGURL;
begin
  Result := TGURL.Create(Url);
end;

function GURL(const Url: RawByteString): TGURL;
begin
  Result := TGURL.Create(SV(Url));
end;

function GURL(const Url: UnicodeString): TGURL;
begin
  Result := TGURL.Create(SV(Url));
end;

class operator TGURL.Initialize(var A: TGURL);
begin
  { the texts and arrays are empty already, and FParsed sees to itself }
  A.FIsValid := False;
end;

procedure TGURL.Take(var Output: TCanonOutput);
begin
  FSpec := Output.ToString;
end;

procedure TGURL.InitInner;
begin
  FInner := nil;
  if FIsValid and SchemeIsFileSystem then
  begin
    SetLength(FInner, 1);
    { the inner one has the whole text too, since its parts are places in that }
    FInner[0] := TGURL.Create(Copy(FSpec, 1, FParsed.Length), FParsed.InnerParsed, True);
  end;
end;

constructor TGURL.Create(const Url: TStringView);
var Output: TCanonOutput;
begin
  { no converter: an address by itself is UTF-8 }
  FIsValid := Canonicalize(Url, True, nil, Output, FParsed);
  Take(Output);
  InitInner;
  Assert(not FIsValid or (FSpec <> ''));
end;

constructor TGURL.Create(const Url: TStringView16);
var Output: TCanonOutput;
begin
  FIsValid := Canonicalize(Url, True, nil, Output, FParsed);
  Take(Output);
  InitInner;
  Assert(not FIsValid or (FSpec <> ''));
end;

constructor TGURL.Create(const CanonicalSpec: RawByteString; const Parsed: TParsed; Valid: Boolean);
begin
  FSpec := CanonicalSpec;
  FParsed := Parsed;
  FIsValid := Valid;
  InitFromCanonicalSpec;
end;

procedure TGURL.InitFromCanonicalSpec;
{$ifopt C+}
var
  At: TComponent;
  Output: TCanonOutput;
  Again: TParsed;
{$endif}
begin
  InitInner;
{$ifopt C+}
  { Is it canonical, as whoever made it says? The address inside of a
    filesystem: one has a text that does not begin with it }
  if FIsValid then
  begin
    Assert(FSpec <> '');
    if not FindAndCompareScheme(SV(FSpec), kFileSystemScheme, At) or (At.Start = FParsed.Scheme.Start) then
    begin
      { spaces at the end may stay when a ref was taken away }
      Assert(Canonicalize(SV(FSpec), False, nil, Output, Again));
      Assert(Output.ToString = FSpec);
      Assert((Again.Scheme = FParsed.Scheme) and (Again.Username = FParsed.Username) and
        (Again.Password = FParsed.Password) and (Again.Host = FParsed.Host) and (Again.Port = FParsed.Port) and
        (Again.Path = FParsed.Path) and (Again.Query = FParsed.Query) and (Again.Ref = FParsed.Ref));
    end;
  end;
{$endif}
end;

function TGURL.IsValid: Boolean;
begin
  Result := FIsValid;
end;

function TGURL.IsEmpty: Boolean;
begin
  Result := FSpec = '';
end;

function TGURL.Spec: RawByteString;
begin
  if FIsValid then Result := FSpec else Result := '';
end;

function TGURL.PossiblyInvalidSpec: RawByteString;
begin
  Result := FSpec;
end;

function TGURL.ParsedForPossiblyInvalidSpec: TParsed;
begin
  Result := FParsed;
end;

{ In all that follow, Result may be the address itself, so it is written only
  at the end }

function TGURL.Resolve(const Relative: TStringView): TGURL;
var
  Output: TCanonOutput;
  R: TGURL;
begin
  { without a valid base nothing can be relative to it }
  if FIsValid and ResolveRelative(SV(FSpec), FParsed, Relative, nil, Output, R.FParsed) then
  begin
    R.Take(Output);
    R.FIsValid := True;
    R.InitInner;
    Result := R;
  end
  else Result := GURL;
end;

function TGURL.Resolve(const Relative: TStringView16; Converter: TCharsetConverter): TGURL;
var
  Output: TCanonOutput;
  R: TGURL;
begin
  if FIsValid and ResolveRelative(SV(FSpec), FParsed, Relative, Converter, Output, R.FParsed) then
  begin
    R.Take(Output);
    R.FIsValid := True;
    R.InitInner;
    Result := R;
  end
  else Result := GURL;
end;

function TGURL.ReplaceComponents(const Replacements: TReplacements): TGURL;
var
  Output: TCanonOutput;
  R: TGURL;
begin
  { what is not valid stays so: R is empty then }
  if FIsValid then
  begin
    R.FIsValid := url.url_util.ReplaceComponents(SV(FSpec), FParsed, Replacements, nil, Output, R.FParsed);
    R.Take(Output);
    R.InitInner;
  end;
  Result := R;
end;

function TGURL.ReplaceComponents(const Replacements: TReplacementsW): TGURL;
var
  Output: TCanonOutput;
  R: TGURL;
begin
  if FIsValid then
  begin
    R.FIsValid := url.url_util.ReplaceComponents(SV(FSpec), FParsed, Replacements, nil, Output, R.FParsed);
    R.Take(Output);
    R.InitInner;
  end;
  Result := R;
end;

function TGURL.DeprecatedGetOriginAsURL: TGURL;
var Replacements: TReplacements;
begin
  if not FIsValid or not IsStandard then Exit(GURL);
  { the page belongs to who the address inside belongs to }
  if SchemeIsFileSystem then Exit(FInner[0].DeprecatedGetOriginAsURL);
  { everything goes but scheme, host and port }
  Replacements.ClearUsername;
  Replacements.ClearPassword;
  Replacements.ClearPath;
  Replacements.ClearQuery;
  Replacements.ClearRef;
  Result := ReplaceComponents(Replacements);
end;

function TGURL.GetAsReferrer: TGURL;
var Replacements: TReplacements;
begin
  if not FIsValid or not IsReferrerScheme(FParsed.Scheme.MaybeAsViewOn(SV(FSpec))) then Exit(GURL);
  { there is nothing to take away }
  if not HasRef and not HasUsername and not HasPassword then Exit(Self);
  Replacements.ClearRef;
  Replacements.ClearUsername;
  Replacements.ClearPassword;
  Result := ReplaceComponents(Replacements);
end;

function TGURL.GetWithEmptyPath: TGURL;
var R: TGURL;
begin
  if not FIsValid or not IsStandard then Exit(GURL);
  R := Self;
  { cut off in the text itself, which is faster than going through it all
    again }
  if R.FParsed.Path.Len <> 0 then
  begin
    R.FParsed.Query.Reset;
    R.FParsed.Ref.Reset;
    { only the slash }
    R.FParsed.Path.Len := 1;
    R.FSpec := Copy(FSpec, 1, R.FParsed.Path.Start) + '/';
  end;
  Result := R;
end;

function TGURL.GetWithoutFilename: TGURL;
begin
  { . is the folder that this one is in }
  Result := Resolve(SV('.'));
end;

function TGURL.GetWithoutRef: TGURL;
var Replacements: TReplacements;
begin
  if not HasRef then Exit(Self);
  Replacements.ClearRef;
  Result := ReplaceComponents(Replacements);
end;

function TGURL.IsStandard: Boolean;
begin
  Result := url.url_util.IsStandard(FParsed.Scheme.MaybeAsViewOn(SV(FSpec)));
end;

function TGURL.IsAboutBlank: Boolean;
begin
  Result := IsAboutUrl(kAboutBlankPath);
end;

function TGURL.IsAboutSrcdoc: Boolean;
begin
  Result := IsAboutUrl(kAboutSrcdocPath);
end;

function TGURL.IsAboutUrl(const AllowedPath: RawByteString): Boolean;
begin
  Result := SchemeIs(kAboutScheme) and not HasHost and not HasUsername and not HasPassword and not HasPort and
    IsAboutPath(PathPiece, SV(AllowedPath));
end;

class function TGURL.IsAboutPath(const ActualPath, AllowedPath: TStringView): Boolean;
begin
  Result := (ActualPath = AllowedPath) or
    { with a slash at the end, about:blank/ is the same }
    ((ActualPath.Len = AllowedPath.Len + 1) and (ActualPath.Back = '/') and ActualPath.StartsWith(AllowedPath));
end;

function TGURL.SchemeIs(const LowerAsciiScheme: RawByteString): Boolean;
begin
  { the scheme of a canonical address is in small letters, so bytes can be
    compared }
  Result := SchemePiece = LowerAsciiScheme;
end;

function TGURL.SchemeIsHTTPOrHTTPS: Boolean;
begin
  Result := SchemeIs(kHttpsScheme) or SchemeIs(kHttpScheme);
end;

function TGURL.SchemeIsWSOrWSS: Boolean;
begin
  Result := SchemeIs(kWsScheme) or SchemeIs(kWssScheme);
end;

function TGURL.SchemeIsFile: Boolean;
begin
  Result := SchemeIs(kFileScheme);
end;

function TGURL.SchemeIsFileSystem: Boolean;
begin
  Result := SchemeIs(kFileSystemScheme);
end;

function TGURL.SchemeIsCryptographic: Boolean;
begin
  Result := HasScheme and SchemeIsCryptographic(Scheme);
end;

class function TGURL.SchemeIsCryptographic(const LowerAsciiScheme: RawByteString): Boolean;
begin
  Result := (LowerAsciiScheme = kHttpsScheme) or (LowerAsciiScheme = kWssScheme);
end;

function TGURL.SchemeIsBlob: Boolean;
begin
  Result := SchemeIs(kBlobScheme);
end;

function TGURL.SchemeIsLocal: Boolean;
begin
  Result := SchemeIs(kAboutScheme) or SchemeIs(kBlobScheme) or SchemeIs(kDataScheme) or SchemeIs(kFileSystemScheme);
end;

function TGURL.PieceOf(const Comp: TComponent): TStringView;
begin
  { an empty view, and not one without Data, for all that is not there }
  if Comp.IsEmpty then Result := SV('') else Result := Comp.AsViewOn(SV(FSpec));
end;

function TGURL.HasScheme: Boolean;
begin
  Result := FParsed.Scheme.IsValid;
end;

function TGURL.Scheme: RawByteString;
begin
  Result := SchemePiece.ToString;
end;

function TGURL.SchemePiece: TStringView;
begin
  Result := PieceOf(FParsed.Scheme);
end;

function TGURL.HasUsername: Boolean;
begin
  Result := FParsed.Username.IsValid;
end;

function TGURL.Username: RawByteString;
begin
  Result := UsernamePiece.ToString;
end;

function TGURL.UsernamePiece: TStringView;
begin
  Result := PieceOf(FParsed.Username);
end;

function TGURL.HasPassword: Boolean;
begin
  Result := FParsed.Password.IsValid;
end;

function TGURL.Password: RawByteString;
begin
  Result := PasswordPiece.ToString;
end;

function TGURL.PasswordPiece: TStringView;
begin
  Result := PieceOf(FParsed.Password);
end;

function TGURL.HasHost: Boolean;
begin
  { an empty one is not one: file:///etc has none }
  Result := FParsed.Host.IsNonempty;
end;

function TGURL.Host: RawByteString;
begin
  Result := HostPiece.ToString;
end;

function TGURL.HostPiece: TStringView;
begin
  Result := PieceOf(FParsed.Host);
end;

function TGURL.HasPort: Boolean;
begin
  Result := FParsed.Port.IsValid;
end;

function TGURL.Port: RawByteString;
begin
  Result := PortPiece.ToString;
end;

function TGURL.PortPiece: TStringView;
begin
  Result := PieceOf(FParsed.Port);
end;

function TGURL.HasPath: Boolean;
begin
  Result := FParsed.Path.IsValid;
end;

function TGURL.Path: RawByteString;
begin
  Result := PathPiece.ToString;
end;

function TGURL.PathPiece: TStringView;
begin
  Result := PieceOf(FParsed.Path);
end;

function TGURL.HasQuery: Boolean;
begin
  Result := FParsed.Query.IsValid;
end;

function TGURL.Query: RawByteString;
begin
  Result := QueryPiece.ToString;
end;

function TGURL.QueryPiece: TStringView;
begin
  Result := PieceOf(FParsed.Query);
end;

function TGURL.HasRef: Boolean;
begin
  Result := FParsed.Ref.IsValid;
end;

function TGURL.Ref: RawByteString;
begin
  Result := RefPiece.ToString;
end;

function TGURL.RefPiece: TStringView;
begin
  Result := PieceOf(FParsed.Ref);
end;

function TGURL.IntPort: LongInt;
begin
  { only digits can be in a canonical one }
  if FParsed.Port.IsNonempty then Result := ParsePort(SV(FSpec), FParsed.Port)
  else Result := PORT_UNSPECIFIED;
end;

function TGURL.EffectiveIntPort: LongInt;
begin
  Result := IntPort;
  if (Result = PORT_UNSPECIFIED) and IsStandard then Result := DefaultPortForScheme(SchemePiece);
end;

function TGURL.ExtractFileName: RawByteString;
var FileComponent: TComponent;
begin
  url.url_parse.ExtractFileName(SV(FSpec), FParsed.Path, FileComponent);
  Result := PieceOf(FileComponent).ToString;
end;

function TGURL.PathForRequestPiece: TStringView;
var Len: LongInt;
begin
  Assert(FParsed.Path.IsNonempty, 'Canonical path for requests should be non-empty');
  if FParsed.Ref.IsValid then Len := FParsed.Ref.Start - FParsed.Path.Start - 1
  else if FParsed.Query.IsValid then Len := FParsed.Query.EndPos - FParsed.Path.Start
  else Len := FParsed.Path.Len;
  Result := SV(FSpec).Substr(FParsed.Path.Start, Len);
end;

function TGURL.PathForRequest: RawByteString;
begin
  Result := PathForRequestPiece.ToString;
end;

function TGURL.HostNoBracketsPiece: TStringView;
begin
  Result := HostPiece;
  if (Result.Len >= 2) and (Result.Front = '[') and (Result.Back = ']') then
    Result := Result.Substr(1, Result.Len - 2);
end;

function TGURL.HostNoBrackets: RawByteString;
begin
  Result := HostNoBracketsPiece.ToString;
end;

function TGURL.GetContentPiece: TStringView;
var Content: TComponent;
begin
  if not FIsValid then Exit(SV(''));
  Content := FParsed.GetContent;
  { the ref and its #, but in javascript: a # is part of the program }
  if FParsed.Ref.IsValid and not SchemeIs(kJavaScriptScheme) then Dec(Content.Len, FParsed.Ref.Len + 1);
  Result := PieceOf(Content);
end;

function TGURL.GetContent: RawByteString;
begin
  Result := GetContentPiece.ToString;
end;

function TGURL.HostIsIPAddress: Boolean;
begin
  Result := FIsValid and url.url_util.HostIsIPAddress(HostPiece);
end;

function TGURL.DomainIs(const CanonicalDomain: TStringView): Boolean;
begin
  if not FIsValid then Result := False
  { a filesystem: address has no host, but the one inside of it does }
  else if FInner <> nil then Result := FInner[0].DomainIs(CanonicalDomain)
  else Result := url.url_util.DomainIs(HostPiece, CanonicalDomain);
end;

function TGURL.EqualsIgnoringRef(const Other: TGURL): Boolean;
begin
  { up to the #, or all of it }
  Result := SV(FSpec).Substr(0, FParsed.CountCharactersBefore(TComponentType.REF, True)) =
    SV(Other.FSpec).Substr(0, Other.FParsed.CountCharactersBefore(TComponentType.REF, True));
end;

procedure TGURL.Swap(var Other: TGURL);
var T: TGURL;
begin
  T := Self;
  Self := Other;
  Other := T;
end;

function TGURL.HasInnerUrl: Boolean;
begin
  Result := FInner <> nil;
end;

function TGURL.InnerUrl: TGURL;
begin
  { there is none: that is an error of the program, as with an index out of
    range }
  if FInner = nil then RunError(201);
  Result := FInner[0];
end;

class operator TGURL.Equal(const A, B: TGURL): Boolean;
begin
  { the text of an address says everything about it }
  Result := A.FSpec = B.FSpec;
end;

class operator TGURL.Equal(const A: TGURL; const Text: RawByteString): Boolean;
begin
  Assert(GURL(Text).FSpec = Text, 'the text that an address is compared with must be canonical');
  Result := A.FSpec = Text;
end;

class operator TGURL.NotEqual(const A, B: TGURL): Boolean;
begin
  Result := A.FSpec <> B.FSpec;
end;

class operator TGURL.LessThan(const A, B: TGURL): Boolean;
var N: SizeInt;
begin
  N := Length(A.FSpec);
  if Length(B.FSpec) < N then N := Length(B.FSpec);
  { bytes, not letters: the order need only always be the same }
  N := CompareByte(PAnsiChar(A.FSpec)^, PAnsiChar(B.FSpec)^, N);
  { what one of them begins with is the smaller one }
  Result := (N < 0) or ((N = 0) and (Length(A.FSpec) < Length(B.FSpec)));
end;

end.
