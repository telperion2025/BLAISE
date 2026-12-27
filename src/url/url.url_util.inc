{ the functions of url.url_util that are there for both kinds of character.
  TView says which; TCanon and TRepl are its output and its replacements }
{$ifdef INTERFACE_PART}
{ True if Str has the scheme Compare. FoundScheme is where in it, once its
  spaces are gone }
function FindAndCompareScheme(const Str: TView; const Compare: RawByteString; out FoundScheme: TComponent): Boolean; overload;
function FindAndCompareScheme(const Str: TView; const Compare: RawByteString): Boolean; overload;
{ a scheme that this browser knows, or that was added }
function IsStandard(const Scheme: TView): Boolean; overload;
function GetStandardSchemeType(const Scheme: TView; out SchemeType: TSchemeType): Boolean; overload;

{ Brings an address of any kind into its canonical form. Output has one even
  when the result is False: then it is only good for being shown.
  TrimPathEnd: without spaces at the end, as all but javascript: want it }
function Canonicalize(const Spec: TView; TrimPathEnd: Boolean; Converter: TCharsetConverter;
  var Output: TCanonOutput; var OutputParsed: TParsed): Boolean; overload;
{ An address as it is written on a page of BaseSpec, which must be canonical }
function ResolveRelative(const BaseSpec: TStringView; const BaseParsed: TParsed; const Relative: TView;
  Converter: TCharsetConverter; var Output: TCanonOutput; var OutputParsed: TParsed): Boolean; overload;
{ Spec, which must be canonical, with other parts }
function ReplaceComponents(const Spec: TStringView; const Parsed: TParsed; const Replacements: TRepl;
  Converter: TCharsetConverter; var Output: TCanonOutput; var OutParsed: TParsed): Boolean; overload;

{ is it this scheme, which is in small letters? }
function CompareSchemeComponent(const Spec: TView; const Comp: TComponent; const CompareTo: RawByteString): Boolean; overload;
{$else}
function CompareSchemeComponent(const Spec: TView; const Comp: TComponent; const CompareTo: RawByteString): Boolean;
begin
  if Comp.IsEmpty then Result := CompareTo = ''
  else Result := EqualsCaseInsensitiveASCII(Comp.AsViewOn(Spec), SV(CompareTo));
end;

function GetStandardSchemeType(const Scheme: TView; out SchemeType: TSchemeType): Boolean;
begin
  Result := IsInSchemes(Scheme, SchemeType, GetSchemeRegistry.StandardSchemes);
end;

function IsStandard(const Scheme: TView): Boolean;
var Unused: TSchemeType;
begin
  Result := GetStandardSchemeType(Scheme, Unused);
end;

{ schemes that are kept as one path without a look at it, though they are not
  registered }
function IsOpaqueNonSpecial(const Spec: TView; const Scheme: TComponent): Boolean; overload;
var S: RawByteString;
begin
  Result := False;
  if Scheme.IsNonempty then
    for S in GetSchemeRegistry.OpaqueNonSpecialSchemes do
      if CompareSchemeComponent(Spec, Scheme, S) then Exit(True);
end;

function FindAndCompareScheme(const Str: TView; const Compare: RawByteString; out FoundScheme: TComponent): Boolean;
var Buffer: TCanon; Spec: TView; Unused: Boolean;
begin
  { as an address would have it: new lines and tabs do not count }
  Unused := False;
  Spec := RemoveUrlWhitespace(Str, Buffer, Unused);
  if not ExtractScheme(Spec, FoundScheme) then
  begin
    FoundScheme.Reset;
    Exit(False);
  end;
  Result := CompareSchemeComponent(Spec, FoundScheme, Compare);
end;

function FindAndCompareScheme(const Str: TView; const Compare: RawByteString): Boolean;
var Unused: TComponent;
begin
  Result := FindAndCompareScheme(Str, Compare, Unused);
end;

function DoCanonicalize(Spec: TView; TrimPathEnd, RemoveWhitespace: Boolean; Converter: TCharsetConverter;
  var Output: TCanonOutput; var OutputParsed: TParsed): Boolean; overload;
var Buffer: TCanon; First, EndPos: SizeInt; Scheme: TComponent; SchemeType: TSchemeType; Dangling: Boolean;
begin
  { spaces at both ends never count }
  TrimUrl(Spec, First, EndPos, TrimPathEnd);
  Spec := Spec.Substr(First, EndPos - First);
  Output.ReserveSizeIfNeeded(Spec.Len);
  { not done again for what has been through here already }
  if RemoveWhitespace then
  begin
    Dangling := OutputParsed.PotentiallyDanglingMarkup;
    Spec := RemoveUrlWhitespace(Spec, Buffer, Dangling);
    OutputParsed.PotentiallyDanglingMarkup := Dangling;
  end;
  {$ifdef WINDOWS}
  { \\server\share and C: are files }
  if DoesBeginUncPath(Spec, 0, False) or DoesBeginWindowsDriveSpec(Spec, 0) then
    Exit(CanonicalizeFileUrl(Spec, ParseFileUrl(Spec), Converter, Output, OutputParsed));
  {$endif}
  { without a colon there is no address: a base would be needed }
  if not ExtractScheme(Spec, Scheme) then Exit(False);
  { each kind has its own rules, and its own way to be read }
  if CompareSchemeComponent(Spec, Scheme, kFileScheme) then
    Result := CanonicalizeFileUrl(Spec, ParseFileUrl(Spec), Converter, Output, OutputParsed)
  else if CompareSchemeComponent(Spec, Scheme, kFileSystemScheme) then
    Result := CanonicalizeFileSystemUrl(Spec, ParseFileSystemUrl(Spec), Converter, Output, OutputParsed)
  else if GetStandardSchemeType(Scheme.AsViewOn(Spec), SchemeType) then
    Result := CanonicalizeStandardUrl(Spec, ParseStandardUrl(Spec), SchemeType, Converter, Output, OutputParsed)
  else if not IsOpaqueNonSpecial(Spec, Scheme) then
    Result := CanonicalizeNonSpecialUrl(Spec, ParseNonSpecialUrlInternal(Spec, TrimPathEnd), Converter, Output, OutputParsed)
  else
    Result := CanonicalizePathUrl(Spec, ParsePathUrl(Spec, TrimPathEnd), Output, OutputParsed);
end;

function Canonicalize(const Spec: TView; TrimPathEnd: Boolean; Converter: TCharsetConverter;
  var Output: TCanonOutput; var OutputParsed: TParsed): Boolean;
begin
  Result := DoCanonicalize(Spec, TrimPathEnd, True, Converter, Output, OutputParsed);
end;

function ResolveRelative(const BaseSpec: TStringView; const BaseParsed: TParsed; const Relative: TView;
  Converter: TCharsetConverter; var Output: TCanonOutput; var OutputParsed: TParsed): Boolean;
var
  Buffer: TCanon; Rel: TView; Dangling, IsAuthorityBased, HasSlash, IsHierarchical, IsRelative: Boolean;
  Slashes: SizeInt; RelativeComponent: TComponent; Authority: TParsed; Temporary: TCanonOutput;
begin
  Dangling := OutputParsed.PotentiallyDanglingMarkup;
  Rel := RemoveUrlWhitespace(Relative, Buffer, Dangling);
  OutputParsed.PotentiallyDanglingMarkup := Dangling;
  { two slashes behind the scheme of the base mean that a host is there }
  Slashes := 0;
  if (BaseSpec.Data <> nil) and BaseParsed.Scheme.IsNonempty then
    Slashes := CountConsecutiveSlashesOrBackslashes(BaseSpec, BaseParsed.Scheme.EndPos + 1);
  IsAuthorityBased := Slashes > 1;
  HasSlash := Slashes > 0;
  { has the base a path with parts that .. could go back over? }
  IsHierarchical := BaseParsed.Scheme.IsNonempty and not BaseParsed.HasOpaquePath;
  if not IsRelativeUrl(BaseSpec, BaseParsed, Rel, HasSlash or IsHierarchical, IsRelative, RelativeComponent) then Exit(False);
  if IsRelative and IsAuthorityBased and not IsHierarchical then
  begin
    { a scheme that nobody has registered, but with a host all the same }
    Authority := ParseStandardUrl(BaseSpec);
    if Authority.Host.IsNonempty then
    begin
      { the result need not be canonical: so it goes through that once more }
      Result := ResolveRelativeUrl(BaseSpec, Authority, False, Rel, RelativeComponent, Converter, Temporary, OutputParsed);
      DoCanonicalize(Temporary.View, True, True, Converter, Output, OutputParsed);
      Exit;
    end;
  end
  else if IsRelative then
    Exit(ResolveRelativeUrl(BaseSpec, BaseParsed,
      BaseParsed.Scheme.IsNonempty and CompareSchemeComponent(BaseSpec, BaseParsed.Scheme, kFileScheme),
      Rel, RelativeComponent, Converter, Output, OutputParsed));
  { it is absolute }
  Result := DoCanonicalize(Rel, True, False, Converter, Output, OutputParsed);
end;

function ReplaceComponents(const Spec: TStringView; const Parsed: TParsed; const Replacements: TRepl;
  Converter: TCharsetConverter; var Output: TCanonOutput; var OutParsed: TParsed): Boolean;
var
  SchemeReplaced, Recanonicalized: TCanonOutput; Unused: TComponent; AfterColon: SizeInt;
  RecanonicalizedParsed: TParsed; WithoutScheme: TRepl; SchemeType: TSchemeType;
begin
  if Replacements.IsSchemeOverridden then
  begin
    { With another scheme everything may be read in another way: so that is
      done first, and then the rest }
    CanonicalizeScheme(Replacements.MaybeScheme, SchemeReplaced, Unused);
    { the new scheme, and behind it everything after the colon of the old one }
    if Parsed.Scheme.IsValid then AfterColon := Parsed.Scheme.EndPos + 1 else AfterColon := 1;
    if Spec.Len > AfterColon then SchemeReplaced.Append(Spec.Substr(AfterColon));
    { whether that is right shows below }
    DoCanonicalize(SchemeReplaced.View, True, True, Converter, Recanonicalized, RecanonicalizedParsed);
    { the scheme is done, and the other parts are still to do }
    WithoutScheme := Replacements;
    WithoutScheme.SetSchemeUnchanged;
    if Parsed.PotentiallyDanglingMarkup then OutParsed.PotentiallyDanglingMarkup := True;
    Exit(ReplaceComponents(Recanonicalized.View, RecanonicalizedParsed, WithoutScheme, Converter, Output, OutParsed));
  end;
  { the same scheme as before: the same kinds as in DoCanonicalize }
  Output.ReserveSizeIfNeeded(Spec.Len);
  if CompareSchemeComponent(Spec, Parsed.Scheme, kFileScheme) then
    Result := ReplaceFileUrl(Spec, Parsed, Replacements, Converter, Output, OutParsed)
  else if CompareSchemeComponent(Spec, Parsed.Scheme, kFileSystemScheme) then
    Result := ReplaceFileSystemUrl(Spec, Parsed, Replacements, Converter, Output, OutParsed)
  else if GetStandardSchemeType(Parsed.Scheme.MaybeAsViewOn(Spec), SchemeType) then
    Result := ReplaceStandardUrl(Spec, Parsed, Replacements, SchemeType, Converter, Output, OutParsed)
  else if not IsOpaqueNonSpecial(Spec, Parsed.Scheme) then
    Result := ReplaceNonSpecialUrl(Spec, Parsed, Replacements, Converter, Output, OutParsed)
  else
    Result := ReplacePathUrl(Spec, Parsed, Replacements, Output, OutParsed);
end;

{$endif}
