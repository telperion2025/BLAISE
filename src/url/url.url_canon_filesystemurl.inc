{ url_canon_filesystemurl.cc, for both kinds of character }

function DoCanonicalizeFileSystemUrl(const Spec: TView; const Source: TRepl; CharsetConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
var Inner, NewInner: TParsed; InnerType: TSchemeType;
begin
  { the outer one has none of these: they are in the address inside }
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Host.Reset;
  NewParsed.Port.Reset;
  { the length of the word filesystem }
  NewParsed.Scheme := Component(Output.Length, 10);
  Output.Append(SV('filesystem:'));
  if not Source.Components.HasInnerParsed then Exit(False);
  Inner := Source.Components.InnerParsed;
  if not Inner.Scheme.IsValid then Exit(False);
  if CompareSchemeComponent(Spec, Inner.Scheme, kFileScheme) then
  begin
    { a file has no host here, only a path }
    NewInner.Scheme := Component(Output.Length, 4);
    Output.Append(SV('file://'));
    Result := CanonicalizePath(Inner.Path.MaybeAsViewOn(Spec), Output, NewInner.Path);
  end
  else if GetStandardSchemeType(Inner.Scheme.AsViewOn(Spec), InnerType) then
  begin
    { there is no user in it }
    if InnerType = TSchemeType.SCHEME_WITH_HOST_PORT_AND_USER_INFORMATION then InnerType := TSchemeType.SCHEME_WITH_HOST_AND_PORT;
    Result := CanonicalizeStandardUrl(Spec, Inner, InnerType, CharsetConverter, Output, NewInner);
  end
  else Exit(False);
  { the inner path must be more than a slash }
  Result := Result and (NewInner.Path.Len > 1);
  { the path in the file system itself }
  Result := CanonicalizePath(Source.MaybePath, Output, NewParsed.Path) and Result;
  CanonicalizeQuery(Source.MaybeQuery, CharsetConverter, Output, NewParsed.Query);
  CanonicalizeRef(Source.MaybeRef, Output, NewParsed.Ref);
  if Result then NewParsed.SetInnerParsed(NewInner);
end;

function CanonicalizeFileSystemUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  Result := DoCanonicalizeFileSystemUrl(Spec, TRepl.Create(Spec, Parsed), QueryConverter, Output, NewParsed);
end;

function ReplaceFileSystemUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizeFileSystemUrl(Base, Overridden, QueryConverter, Output, NewParsed);
end;

