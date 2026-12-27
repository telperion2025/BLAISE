{ url_canon_non_special_url.cc, for both kinds of character: schemes that
  nobody has registered }

function DoCanonicalizeNonSpecialUrl(const Source: TRepl; QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
var Parsed: TParsed; PriorLength: SizeInt;
begin
  Parsed := Source.Components;
  Assert(not Parsed.HasOpaquePath);
  Result := CanonicalizeScheme(Source.MaybeScheme, Output, NewParsed.Scheme);
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Host.Reset;
  NewParsed.Port.Reset;
  { any of these needs the two slashes }
  if Parsed.Username.IsValid or Parsed.Password.IsValid or Parsed.Host.IsValid or Parsed.Port.IsValid then
  begin
    if Parsed.Scheme.IsValid then Output.Append(SV('//'));
    { user and port only with a host }
    if Parsed.Host.IsNonempty then
      Result := CanonicalizeUserInfo(Source.MaybeUsername, Source.MaybePassword, Output, NewParsed.Username, NewParsed.Password) and Result;
    if Parsed.Host.IsValid then
      Result := CanonicalizeNonSpecialHost(Source.SpecUntilHostOrEmpty, Parsed.Host, Output, NewParsed.Host) and Result
    { a user or a port without a host is not right }
    else Result := False;
    if Parsed.Host.IsNonempty then
      Result := CanonicalizePort(Source.MaybePort, PORT_UNSPECIFIED, Output, NewParsed.Port) and Result;
  end;
  { foo://host may do without a path, while http may not }
  if not Parsed.Path.IsValid then NewParsed.Path.Reset
  else if not Parsed.Host.IsValid and Parsed.Path.IsEmpty then
  begin
    { something must be there, or it would have another meaning }
    NewParsed.Path := Component(Output.Length, 1);
    Output.PushBack('/');
  end
  else
  begin
    Result := CanonicalizePath(Source.MaybePath, TCanonMode.kNonSpecialURL, Output, NewParsed.Path) and Result;
    if not Parsed.Host.IsValid and NewParsed.Path.IsValid and NewParsed.Path.AsViewOn(Output.View).StartsWith(SV('//')) then
    begin
      { git:/..//host would become git://host. /. does not belong to the path }
      PriorLength := Output.Length;
      Output.Insert(NewParsed.Path.Start, SV('/.'));
      Inc(NewParsed.Path.Start, Output.Length - PriorLength);
    end;
  end;
  CanonicalizeQuery(Source.MaybeQuery, QueryConverter, Output, NewParsed.Query);
  CanonicalizeRef(Source.MaybeRef, Output, NewParsed.Ref);
  if Parsed.PotentiallyDanglingMarkup then NewParsed.PotentiallyDanglingMarkup := True;
end;

function CanonicalizeNonSpecialUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  NewParsed.HasOpaquePath := Parsed.HasOpaquePath;
  { without a slash, it is only a path }
  if Parsed.HasOpaquePath then Exit(CanonicalizePathUrl(Spec, Parsed, Output, NewParsed));
  Result := DoCanonicalizeNonSpecialUrl(TRepl.Create(Spec, Parsed), QueryConverter, Output, NewParsed);
end;

function ReplaceNonSpecialUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  NewParsed.HasOpaquePath := BaseParsed.HasOpaquePath;
  if BaseParsed.HasOpaquePath then Exit(ReplacePathUrl(Base, BaseParsed, Replacements, Output, NewParsed));
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizeNonSpecialUrl(Overridden, QueryConverter, Output, NewParsed);
end;

