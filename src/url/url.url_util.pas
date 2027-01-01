{ url.url_util - whole web addresses of any scheme, and which schemes there
  are. Ported from url/url_util.h and .cc, Chromium 150.0.7871.323. Copyright
  2013 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is different here:
  - UrlEscapeDecoder and UriComponentEncoder only save an allocation, and are
    not there.
  - The checks that no scheme is added too late are always made. }
unit url.url_util;

{$mode delphi}{$H+}{$macro on}{$scopedenums on}

interface

uses base.strings.string_view, url.url_parse, url.url_canon;

type
  TStringArray = array of RawByteString;

  TSchemeWithHandler = record
    Scheme, Handler: RawByteString;
  end;
  TSchemesWithHandler = array of TSchemeWithHandler;

  TDecodeUrlMode = (
    { what is no UTF-8 becomes U+FFFD }
    kUtf8,
    { or, then, each byte is a character }
    kUtf8OrIsomorphic);

  { For tests: as long as it is there, schemes may be added; then all is as
    it was }
  TScopedSchemeRegistryForTests = class
  { what the registry was before }
  private
    FSaved: Pointer;
  public
    constructor Create;
    destructor Destroy; override;
  end;

{ ---- the schemes ----
  They can only be added at the beginning, before any address is looked at,
  and in small letters. }

{ back to what there is at the beginning }
procedure ClearSchemesForTests;
procedure EnableNonStandardSchemesForAndroidWebView;
function AllowNonStandardSchemesForAndroidWebView: Boolean;
procedure AddStandardScheme(const NewScheme: RawByteString; SchemeType: TSchemeType);
function GetStandardSchemes: TStringArray;
{ may be named as where one came from }
procedure AddReferrerScheme(const NewScheme: RawByteString; SchemeType: TSchemeType);
{ nobody on the way can read or change it }
procedure AddSecureScheme(const NewScheme: RawByteString);
function GetSecureSchemes: TStringArray;
{ of this computer: pages from the net may not have links to it }
procedure AddLocalScheme(const NewScheme: RawByteString);
function GetLocalSchemes: TStringArray;
{ its pages may not get at any others }
procedure AddNoAccessScheme(const NewScheme: RawByteString);
function GetNoAccessSchemes: TStringArray;
procedure AddCorsEnabledScheme(const NewScheme: RawByteString);
function GetCorsEnabledSchemes: TStringArray;
procedure AddWebStorageScheme(const NewScheme: RawByteString);
function GetWebStorageSchemes: TStringArray;
{ not subject to a page's Content Security Policy }
procedure AddCSPBypassingScheme(const NewScheme: RawByteString);
function GetCSPBypassingSchemes: TStringArray;
{ always an empty page, that is there at once }
procedure AddEmptyDocumentScheme(const NewScheme: RawByteString);
function GetEmptyDocumentSchemes: TStringArray;
{ opened by an address of another scheme, that has %s for this one }
procedure AddPredefinedHandlerScheme(const NewScheme, Handler: RawByteString);
function GetPredefinedHandlerSchemes: TSchemesWithHandler;
{ from now on none can be added }
procedure LockSchemeRegistries;

{$define INTERFACE_PART}
{$define TView := TStringView}{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_util.inc}
{$define TView := TStringView16}{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_util.inc}
{$undef INTERFACE_PART}

function IsStandardScheme(const Scheme: TStringView): Boolean;
function IsReferrerScheme(const Scheme: TStringView): Boolean;
function IsAndroidWebViewHackEnabledScheme(const Scheme: TStringView): Boolean;

{ ---- hosts ---- }

{ Is the host in the domain? www.google.com is in google.com, and so is
  google.com itself. Both must be canonical }
function DomainIs(const CanonicalHost, CanonicalDomain: TStringView): Boolean;
function HostIsIPAddress(const Host: TStringView): Boolean;

{ ---- %XX ---- }

procedure DecodeUrlEscapeSequences(const Input: TStringView; Mode: TDecodeUrlMode; var Output: TCanonOutputW); overload;
function DecodeUrlEscapeSequences(const Input: TStringView; Mode: TDecodeUrlMode): RawByteString; overload;
{ what encodeURIComponent of JavaScript does }
procedure EncodeUriComponent(const Input: TStringView; var Output: TCanonOutput); overload;
function EncodeUriComponent(const Input: TStringView): RawByteString; overload;
function IsUriComponentChar(C: AnsiChar): Boolean;
{ a % without two hexadecimal digits behind it }
function HasInvalidUrlEscapeSequences(const Input: TStringView): Boolean;

implementation

uses
  base.strings.string_util, base.strings.utf_string_conversion_utils, base.strings.utf_string_conversions,
  url.url_constants;

type
  TSchemeWithType = record
    Scheme: RawByteString;
    SchemeType: TSchemeType;
  end;
  TSchemesWithType = array of TSchemeWithType;

  PSchemeRegistry = ^TSchemeRegistry;
  { The arrays are never changed, only replaced by longer ones, so that a copy
    of this is one }
  TSchemeRegistry = record
    StandardSchemes, ReferrerSchemes: TSchemesWithType;
    SecureSchemes, LocalSchemes, NoAccessSchemes, CorsEnabledSchemes, WebStorageSchemes, CSPBypassingSchemes,
      EmptyDocumentSchemes, OpaqueNonSpecialSchemes: TStringArray;
    PredefinedHandlerSchemes: TSchemesWithHandler;
    AllowNonStandardSchemes: Boolean;
  end;

var
  { all there is. The thread that starts the program fills it, before any other
    can look }
  Registry: TSchemeRegistry;
  { Used: somebody has looked at the schemes. Locked: the program has said that
    no more will come }
  Used, Locked: Boolean;

procedure InitRegistry(out R: TSchemeRegistry);

  { all of these have user, host and port, until something else is said }
  function WithUser(const Schemes: array of RawByteString): TSchemesWithType;
  var I: SizeInt;
  begin
    Result := nil;
    SetLength(Result, Length(Schemes));
    for I := 0 to High(Schemes) do
    begin
      Result[I].Scheme := Schemes[I];
      Result[I].SchemeType := TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION;
    end;
  end;

  function List(const Schemes: array of RawByteString): TStringArray;
  var I: SizeInt;
  begin
    Result := nil;
    SetLength(Result, Length(Schemes));
    for I := 0 to High(Schemes) do Result[I] := Schemes[I];
  end;

begin
  { first the ones that most addresses have, as they are looked for in this
    order }
  R.StandardSchemes := WithUser([kHttpsScheme, kHttpScheme, kFileScheme, kFtpScheme, kWssScheme, kWsScheme, kFileSystemScheme]);
  { file: has a host, but no port or user }
  R.StandardSchemes[2].SchemeType := TSchemeType.SCHEME_WITH_HOST;
  { filesystem: has another address inside instead }
  R.StandardSchemes[6].SchemeType := TSchemeType.SCHEME_WITHOUT_AUTHORITY;
  R.ReferrerSchemes := WithUser([kHttpsScheme, kHttpScheme]);
  R.SecureSchemes := List([kHttpsScheme, kWssScheme, kDataScheme, kAboutScheme]);
  R.LocalSchemes := List([kFileScheme]);
  R.NoAccessSchemes := List([kAboutScheme, kJavaScriptScheme, kDataScheme]);
  R.CorsEnabledSchemes := List([kHttpsScheme, kHttpScheme, kDataScheme]);
  R.WebStorageSchemes := List([kHttpsScheme, kHttpScheme, kFileScheme, kFtpScheme, kWssScheme, kWsScheme]);
  R.CSPBypassingSchemes := nil;
  R.EmptyDocumentSchemes := List([kAboutScheme]);
  R.OpaqueNonSpecialSchemes := List([kAndroidScheme, kDrivefsScheme, kChromeosSteamScheme, kSteamScheme, kMaterializedViewScheme]);
  R.PredefinedHandlerSchemes := nil;
  R.AllowNonStandardSchemes := False;
end;

{ every look at the schemes goes through here, so that adding one later is
  noticed }
function GetSchemeRegistry: PSchemeRegistry; inline;
begin
  { only written once, so that threads do not take the memory from each other }
  if not Used then Used := True;
  Result := @Registry;
end;

function IsInSchemes(const Input: TStringView; out SchemeType: TSchemeType; const Schemes: TSchemesWithType): Boolean; overload;
var I: SizeInt;
begin
  SchemeType := TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION;
  { there are few of them, so one after the other is fast enough }
  if Input.Len > 0 then
    for I := 0 to High(Schemes) do
      if EqualsCaseInsensitiveASCII(Input, SV(Schemes[I].Scheme)) then
      begin
        SchemeType := Schemes[I].SchemeType;
        Exit(True);
      end;
  Result := False;
end;

function IsInSchemes(const Input: TStringView16; out SchemeType: TSchemeType; const Schemes: TSchemesWithType): Boolean; overload;
var Narrow: RawByteString;
begin
  SchemeType := TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION;
  if Input.Len <= 0 then Exit(False);
  { all schemes are ASCII, so a wrong character simply is not in the list }
  Narrow := UTF16ToUTF8(Input);
  Result := IsInSchemes(SV(Narrow), SchemeType, Schemes);
end;

{ ------------------------------------------------------- the schemes --- }

procedure CheckMayAdd;
begin
  { both: too late. Some address may be made before main begins, for instance }
  CHECK(not Used);
  CHECK(not Locked);
end;

procedure CheckScheme(const NewScheme: RawByteString);
begin
  CheckMayAdd;
  { in small letters, as all are compared }
  CHECK((NewScheme <> '') and (ToLowerASCII(SV(NewScheme)) = NewScheme));
end;

procedure Add(const NewScheme: RawByteString; var Schemes: TStringArray);
var S: RawByteString; N: TStringArray;
begin
  CheckScheme(NewScheme);
  { not twice }
  for S in Schemes do CHECK(S <> NewScheme);
  { a new array each time: others may still hold the old one }
  N := Copy(Schemes);
  SetLength(N, Length(N) + 1);
  N[High(N)] := NewScheme;
  Schemes := N;
end;

procedure AddWithType(const NewScheme: RawByteString; SchemeType: TSchemeType; var Schemes: TSchemesWithType);
var S: TSchemeWithType; N: TSchemesWithType;
begin
  CheckScheme(NewScheme);
  for S in Schemes do CHECK(S.Scheme <> NewScheme);
  N := Copy(Schemes);
  SetLength(N, Length(N) + 1);
  N[High(N)].Scheme := NewScheme;
  N[High(N)].SchemeType := SchemeType;
  Schemes := N;
end;

procedure ClearSchemesForTests;
begin
  CheckMayAdd;
  InitRegistry(Registry);
end;

constructor TScopedSchemeRegistryForTests.Create;
var P: PSchemeRegistry;
begin
  inherited Create;
  New(P);
  { a copy of the record keeps the arrays too, and none of them is ever
    changed }
  P^ := Registry;
  FSaved := P;
  Used := False;
  Locked := False;
end;

destructor TScopedSchemeRegistryForTests.Destroy;
begin
  Registry := PSchemeRegistry(FSaved)^;
  Dispose(PSchemeRegistry(FSaved));
  Used := True;
  Locked := True;
  inherited;
end;

procedure EnableNonStandardSchemesForAndroidWebView;
begin
  CheckMayAdd;
  Registry.AllowNonStandardSchemes := True;
end;

function AllowNonStandardSchemesForAndroidWebView: Boolean;
begin
  Result := GetSchemeRegistry.AllowNonStandardSchemes;
end;

procedure AddStandardScheme(const NewScheme: RawByteString; SchemeType: TSchemeType);
begin
  AddWithType(NewScheme, SchemeType, Registry.StandardSchemes);
end;

function GetStandardSchemes: TStringArray;
var I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(GetSchemeRegistry.StandardSchemes));
  for I := 0 to High(Result) do Result[I] := Registry.StandardSchemes[I].Scheme;
end;

procedure AddReferrerScheme(const NewScheme: RawByteString; SchemeType: TSchemeType);
begin
  AddWithType(NewScheme, SchemeType, Registry.ReferrerSchemes);
end;

procedure AddSecureScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.SecureSchemes);
end;

function GetSecureSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.SecureSchemes;
end;

procedure AddLocalScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.LocalSchemes);
end;

function GetLocalSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.LocalSchemes;
end;

procedure AddNoAccessScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.NoAccessSchemes);
end;

function GetNoAccessSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.NoAccessSchemes;
end;

procedure AddCorsEnabledScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.CorsEnabledSchemes);
end;

function GetCorsEnabledSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.CorsEnabledSchemes;
end;

procedure AddWebStorageScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.WebStorageSchemes);
end;

function GetWebStorageSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.WebStorageSchemes;
end;

procedure AddCSPBypassingScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.CSPBypassingSchemes);
end;

function GetCSPBypassingSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.CSPBypassingSchemes;
end;

procedure AddEmptyDocumentScheme(const NewScheme: RawByteString);
begin
  Add(NewScheme, Registry.EmptyDocumentSchemes);
end;

function GetEmptyDocumentSchemes: TStringArray;
begin
  Result := GetSchemeRegistry.EmptyDocumentSchemes;
end;

procedure AddPredefinedHandlerScheme(const NewScheme, Handler: RawByteString);
var S: TSchemeWithHandler; N: TSchemesWithHandler;
begin
  CheckScheme(NewScheme);
  CHECK(Handler <> '');
  for S in Registry.PredefinedHandlerSchemes do CHECK(S.Scheme <> NewScheme);
  N := Copy(Registry.PredefinedHandlerSchemes);
  SetLength(N, Length(N) + 1);
  N[High(N)].Scheme := NewScheme;
  N[High(N)].Handler := Handler;
  Registry.PredefinedHandlerSchemes := N;
end;

function GetPredefinedHandlerSchemes: TSchemesWithHandler;
begin
  Result := GetSchemeRegistry.PredefinedHandlerSchemes;
end;

procedure LockSchemeRegistries;
begin
  Locked := True;
end;

function IsStandardScheme(const Scheme: TStringView): Boolean;
begin
  Result := IsStandard(Scheme);
end;

function IsReferrerScheme(const Scheme: TStringView): Boolean;
var Unused: TSchemeType;
begin
  Result := IsInSchemes(Scheme, Unused, GetSchemeRegistry.ReferrerSchemes);
end;

function IsAndroidWebViewHackEnabledScheme(const Scheme: TStringView): Boolean;
begin
  Result := AllowNonStandardSchemesForAndroidWebView and not IsStandardScheme(Scheme);
end;

{ --------------------------------------------------------- addresses --- }

{$define TView := TStringView}{$define TCanon := TCanonOutput}{$define TRepl := TReplacements}
{$I url.url_util.inc}
{$define TView := TStringView16}{$define TCanon := TCanonOutputW}{$define TRepl := TReplacementsW}
{$I url.url_util.inc}

{ ------------------------------------------------------------- hosts --- }

function DomainIs(const CanonicalHost, CanonicalDomain: TStringView): Boolean;
var HostLen, First: SizeInt;
begin
  if CanonicalHost.Empty or CanonicalDomain.Empty then Exit(False);
  { the dot that a host may end with only counts if the domain has one, too }
  HostLen := CanonicalHost.Len;
  if (CanonicalHost.Back = '.') and (CanonicalDomain.Back <> '.') then Dec(HostLen);
  { the domain must be the end of the host }
  First := HostLen - CanonicalDomain.Len;
  if First < 0 then Exit(False);
  if CanonicalHost.Substr(First, CanonicalDomain.Len) <> CanonicalDomain then Exit(False);
  { and not somewhere in a name }
  Result := (CanonicalDomain[0] = '.') or (First = 0) or (CanonicalHost[First - 1] = '.');
end;

function HostIsIPAddress(const Host: TStringView): Boolean;
var Ignored: TCanonOutput; HostInfo: TCanonHostInfo;
begin
  { the text goes nowhere: only whether it is a number is wanted }
  CanonicalizeIPAddress(Host, Ignored, HostInfo);
  Result := HostInfo.IsIPAddress;
end;

{ --------------------------------------------------------------- %XX --- }

procedure DecodeUrlEscapeSequences(const Input: TStringView; Mode: TDecodeUrlMode; var Output: TCanonOutputW);
var
  Unescaped: TCanonOutput; I, Next, InitialLength: SizeInt; B: Byte; V: TStringView; C: AnsiChar; CodePoint: UChar32;
begin
  if Input.Empty then Exit;
  { first each %XX becomes one byte, and all that then becomes characters }
  I := 0;
  while I < Input.Len do
  begin
    { the ones that are not right stay as they are }
    if (Input[I] = '%') and DecodeEscaped(Input, I, B) then Unescaped.PushBack(AnsiChar(B))
    else Unescaped.PushBack(Input[I]);
    Inc(I);
  end;
  InitialLength := Output.Length;
  V := Unescaped.View;
  I := 0;
  while I < V.Len do
  begin
    { ASCII needs no more than its own unit }
    if V[I] < #$80 then Output.PushBack(WideChar(Ord(V[I])))
    else
    begin
      Next := I;
      if ReadUtfCharLossy(V, Next, CodePoint) or (Mode = TDecodeUrlMode.kUtf8) then
      begin
        AppendUtf16Value(CodePoint, Output);
        I := Next;
      end
      else
      { not UTF-8 after all: from the beginning again, each byte for itself }
      begin
        Output.SetLength(InitialLength);
        for Next := 0 to V.Len - 1 do
        begin
          C := V[Next];
          Output.PushBack(WideChar(Ord(C)));
        end;
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

function DecodeUrlEscapeSequences(const Input: TStringView; Mode: TDecodeUrlMode): RawByteString;
var Output: TCanonOutputW;
begin
  DecodeUrlEscapeSequences(Input, Mode, Output);
  Result := UTF16ToUTF8(Output.View);
end;

procedure EncodeUriComponent(const Input: TStringView; var Output: TCanonOutput);
var I: SizeInt; C: AnsiChar;
begin
  { at least that much is needed; more if something is escaped }
  Output.ReserveSizeIfNeeded(Output.Length + Input.Len);
  for I := 0 to Input.Len - 1 do
  begin
    C := Input[I];
    if C in CHAR_COMPONENT then Output.PushBack(C) else AppendEscapedChar(Ord(C), Output);
  end;
end;

function EncodeUriComponent(const Input: TStringView): RawByteString;
var Output: TCanonOutput;
begin
  EncodeUriComponent(Input, Output);
  Result := Output.ToString;
end;

function IsUriComponentChar(C: AnsiChar): Boolean;
begin
  Result := C in CHAR_COMPONENT;
end;

function HasInvalidUrlEscapeSequences(const Input: TStringView): Boolean;
var I: SizeInt; B: Byte;
begin
  I := 0;
  while I < Input.Len do
  begin
    { one that is right is stepped over }
    if (Input[I] = '%') and not DecodeEscaped(Input, I, B) then Exit(True);
    Inc(I);
  end;
  Result := False;
end;

{ before the program itself begins, so that it can add its own }
initialization
  InitRegistry(Registry);
end.
