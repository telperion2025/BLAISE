{ url_canon_stdurl.cc, for both kinds of character: http and what is like it }

function DoCanonicalizeStandardUrl(const Source: TRepl; SchemeType: TSchemeType; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
var SupportsUserInfo, SupportsPorts, HaveAuthority: Boolean;
begin
  Assert(not Source.Components.HasOpaquePath);
  Result := CanonicalizeScheme(Source.MaybeScheme, Output, NewParsed.Scheme);
  { the scheme says which parts there can be at all }
  SupportsUserInfo := SchemeType = TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION;
  SupportsPorts := SupportsUserInfo or (SchemeType = TSchemeType.SCHEME_WITH_HOST_AND_PORT);
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Port.Reset;
  { is there anything of user, host or port? }
  with Source.Components do
    HaveAuthority := (SupportsUserInfo and (Username.IsValid or Password.IsValid)) or Host.IsNonempty or
      (SupportsPorts and Port.IsValid);
  if HaveAuthority then
  begin
    { the slashes belong to the scheme }
    if Source.Components.Scheme.IsValid then Output.Append(SV('//'));
    if SupportsUserInfo then
      Result := CanonicalizeUserInfo(Source.MaybeUsername, Source.MaybePassword, Output,
        NewParsed.Username, NewParsed.Password) and Result;
    Result := CanonicalizeHost(Source.SpecUntilHostOrEmpty, Source.Components.Host, Output, NewParsed.Host) and Result;
    { a host must be there }
    if Source.Components.Host.IsEmpty then Result := False;
    { the port that belongs to the scheme is left out }
    if SupportsPorts then
      Result := CanonicalizePort(Source.MaybePort, DefaultPortForScheme(NewParsed.Scheme.AsViewOn(Output.View)), Output,
        NewParsed.Port) and Result;
  end
  else
  begin
    NewParsed.Host.Reset;
    { http: without a host is not right, but the rest is still written }
    Result := False;
  end;
  if Source.Components.Path.IsValid then Result := CanonicalizePath(Source.MaybePath, Output, NewParsed.Path) and Result
  else if HaveAuthority or Source.Components.Query.IsValid or Source.Components.Ref.IsValid then
  begin
    { behind a host there is always a path }
    NewParsed.Path := Component(Output.Length, 1);
    Output.PushBack('/');
  end
  else NewParsed.Path.Reset;
  CanonicalizeQuery(Source.MaybeQuery, QueryConverter, Output, NewParsed.Query);
  { the ref counts for nothing: it never leaves the browser }
  CanonicalizeRef(Source.MaybeRef, Output, NewParsed.Ref);
  if Source.Components.PotentiallyDanglingMarkup then NewParsed.PotentiallyDanglingMarkup := True;
end;

function CanonicalizeStandardUrl(const Spec: TView; const Parsed: TParsed; SchemeType: TSchemeType;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  Result := DoCanonicalizeStandardUrl(TRepl.Create(Spec, Parsed), SchemeType, QueryConverter, Output, NewParsed);
end;

function ReplaceStandardUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl; SchemeType: TSchemeType;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  { the old address with the new parts over it, and then all of it again }
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizeStandardUrl(Overridden, SchemeType, QueryConverter, Output, NewParsed);
end;

