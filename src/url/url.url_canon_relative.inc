{ url_canon_relative.cc, for both kinds of character }

function IsRelativeUrl(const Base: TStringView; const BaseParsed: TParsed; const Fragment: TView;
  IsBaseHierarchical: Boolean; out IsRelative: Boolean; out RelativeComponent: TComponent): Boolean;
var
  First, EndPos, I: SizeInt; Url, UrlScheme: TView; Scheme: TComponent; BaseScheme: TStringView; Valid: Boolean;
begin
  IsRelative := False;
  RelativeComponent.Reset;
  TrimUrl(Fragment, First, EndPos);
  Url := Fragment.Substr(First, EndPos - First);
  if Url.Empty then
  begin
    { the same as the base, but there must be something to be the same as }
    if not IsBaseHierarchical then Exit(False);
    RelativeComponent := Component(First, 0);
    IsRelative := True;
    Exit(True);
  end;
  {$ifdef WINDOWS}
  { a file of this computer }
  if DoesBeginWindowsDriveSpec(Url, 0) or DoesBeginUncPath(Url, 0, True) then Exit(True);
  {$endif}
  { a colon with nothing before it is no scheme }
  Valid := ExtractScheme(Url, Scheme) and (Scheme.Len > 0);
  if Valid then
  begin
    { is that a scheme, or a file with a colon in its name? }
    UrlScheme := Scheme.AsViewOn(Url);
    Valid := IsAsciiAlpha(UrlScheme[0]);
    { the same characters that a canonical scheme may have }
    for I := 1 to UrlScheme.Len - 1 do
      if CanonicalSchemeChar(WideChar(Ord(UrlScheme[I]))) = #0 then Valid := False;
  end;
  if not Valid then
  begin
    { a ref can go to any base }
    if (Url[0] <> '#') and not IsBaseHierarchical then Exit(False);
    RelativeComponent := MakeRange(First, EndPos);
    IsRelative := True;
    Exit(True);
  end;
  { it has a scheme; so it is absolute, but for one case }
  Result := True;
  { With another scheme it is absolute. With the same one it is, too, if
    nobody has registered it }
  BaseScheme := BaseParsed.Scheme.MaybeAsViewOn(Base);
  if not IsStandard(BaseScheme) or (BaseScheme.Len <> UrlScheme.Len) then Exit;
  { is it the base's scheme? The base is canonical, so its letters are small }
  for I := 0 to UrlScheme.Len - 1 do
    if CanonicalSchemeChar(WideChar(Ord(UrlScheme[I]))) <> BaseScheme[I] then Exit;
  if not IsBaseHierarchical or CompareSchemeComponent(Url, Scheme, kFileSystemScheme) then Exit;
  { http:foo and http:/foo are relative; that is an old custom }
  if CountConsecutiveSlashesOrBackslashes(Url, Scheme.EndPos + 1) < 2 then
  begin
    IsRelative := True;
    RelativeComponent := MakeRange(First + Scheme.EndPos + 1, EndPos);
  end;
end;

{ with something in front of its query }
function DoResolveRelativePath(const BaseUrl: TStringView; const BaseParsed: TParsed; BaseIsFile: Boolean;
  const RelativeUrl: TView; QueryConverter: TCharsetConverter; CanonMode: TCanonMode;
  var Output: TCanonOutput; var OutParsed: TParsed): Boolean; overload;

  { up to the last slash, and that too }
  procedure CopyToLastSlash(First, EndPos: LongInt);
  var I: LongInt;
  begin
    { if there is none, nothing is copied }
    for I := EndPos - 1 downto First do
      if (BaseUrl[I] = '/') or (BaseUrl[I] = '\') then
      begin
        Output.Append(BaseUrl.Substr(First, I - First + 1));
        Exit;
      end;
  end;

  procedure CopyOneComponent(const Source: TComponent; out Dest: TComponent);
  begin
    { copies one part of the base as it is, for it is canonical already }
    Dest.Reset;
    if not Source.IsValid then Exit;
    Dest := Component(Output.Length, Source.Len);
    Output.Append(Source.AsViewOn(BaseUrl));
  end;

var
  Path, Query, Ref: TComponent; TruePathBegin, PathBegin, PriorLength: SizeInt; BasePathBegin: LongInt;
begin
  Result := True;
  { relative means that it can only be one of these }
  ParsePathInternal(RelativeUrl, Component(0, RelativeUrl.Len), Path, Query, Ref);
  Output.ReserveSizeIfNeeded(BaseParsed.Path.Start + RelativeUrl.Len);
  { first everything of the base that stays, up to its path }
  if BaseParsed.Path.IsEmpty then Output.Append(BaseUrl.Substr(0, BaseParsed.Length))
  else if not BaseParsed.Host.IsValid and not BaseIsFile and not BaseParsed.HasInnerParsed then
  begin
    { without a /. that may be before the path }
    Output.Append(BaseUrl.Substr(0, BaseParsed.Scheme.EndPos));
    Output.PushBack(':');
  end
  else Output.Append(BaseUrl.Substr(0, BaseParsed.Path.Start));
  if Path.IsNonempty then
  begin
    { the path may begin before what is written here: with the letter of a
      drive }
    TruePathBegin := Output.Length;
    BasePathBegin := BaseParsed.Path.Start;
    {$ifdef WINDOWS}
    if BaseIsFile and (BasePathBegin < BaseParsed.Path.EndPos) and not DoesBeginWindowsDriveSpec(RelativeUrl, 0) and
      IsSlashOrBackslash(BaseUrl[BasePathBegin]) and
      DoesBeginWindowsDriveSpec(BaseUrl.Substr(0, BaseParsed.Path.EndPos), BasePathBegin + 1) then
    begin
      Output.PushBack('/');
      Output.PushBack(BaseUrl[BasePathBegin + 1]);
      Output.PushBack(BaseUrl[BasePathBegin + 2]);
      Inc(BasePathBegin, 3);
    end;
    {$endif}
    { /foo takes the place of the whole path }
    if IsSlashOrBackslash(RelativeUrl[Path.Start]) then
      Result := CanonicalizePath(Path.AsViewOn(RelativeUrl), Output, OutParsed.Path)
    else
    begin
      { beside the base }
      PathBegin := Output.Length;
      if BaseParsed.Path.IsEmpty then Output.PushBack('/');
      CopyToLastSlash(BasePathBegin, BaseParsed.Path.EndPos);
      { PathBegin is a wall: .. cannot go back over it }
      Result := CanonicalizePartialPathInternal(Path.AsViewOn(RelativeUrl), PathBegin, CanonMode, Output);
      OutParsed.Path := MakeRange(PathBegin, Output.Length);
    end;
    if not BaseParsed.Host.IsValid and OutParsed.Path.IsValid and OutParsed.Path.AsViewOn(Output.View).StartsWith(SV('//')) then
    begin
      { as in DoCanonicalizeNonSpecialUrl }
      PriorLength := Output.Length;
      Output.Insert(OutParsed.Path.Start, SV('/.'));
      Inc(OutParsed.Path.Start, Output.Length - PriorLength);
      TruePathBegin := OutParsed.Path.Start;
    end;
    CanonicalizeQuery(Query.MaybeAsViewOn(RelativeUrl), QueryConverter, Output, OutParsed.Query);
    CanonicalizeRef(Ref.MaybeAsViewOn(RelativeUrl), Output, OutParsed.Ref);
    OutParsed.Path := MakeRange(TruePathBegin, OutParsed.Path.EndPos);
    Exit;
  end;
  { the base's path, then }
  CopyOneComponent(BaseParsed.Path, OutParsed.Path);
  if Query.IsValid then
  begin
    CanonicalizeQuery(Query.AsViewOn(RelativeUrl), QueryConverter, Output, OutParsed.Query);
    CanonicalizeRef(Ref.MaybeAsViewOn(RelativeUrl), Output, OutParsed.Ref);
    Exit;
  end;
  { and its query }
  if BaseParsed.Query.IsValid then Output.PushBack('?');
  CopyOneComponent(BaseParsed.Query, OutParsed.Query);
  Assert(Ref.IsValid);                { or it would have been empty }
  CanonicalizeRef(Ref.MaybeAsViewOn(RelativeUrl), Output, OutParsed.Ref);
end;

{ //host/path: only the scheme is the base's }
function DoResolveRelativeHost(const BaseUrl: TStringView; const BaseParsed: TParsed; const RelativeUrl: TView;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var OutParsed: TParsed): Boolean; overload;
var SchemeType: TSchemeType; IsStandardScheme_: Boolean; Relative: TParsed; Replacements: TRepl;
begin
  IsStandardScheme_ := GetStandardSchemeType(BaseParsed.Scheme.MaybeAsViewOn(BaseUrl), SchemeType);
  { the text begins with the slashes, so there is no scheme to be found }
  if IsStandardScheme_ then ParseAfterSpecialScheme(RelativeUrl, 0, Relative)
  else ParseAfterNonSpecialScheme(RelativeUrl, 0, Relative);
  { everything but the scheme is replaced, also by parts that are not there }
  Replacements.SetUsername(RelativeUrl, Relative.Username);
  Replacements.SetPassword(RelativeUrl, Relative.Password);
  Replacements.SetHost(RelativeUrl, Relative.Host);
  Replacements.SetPort(RelativeUrl, Relative.Port);
  Replacements.SetPath(RelativeUrl, Relative.Path);
  Replacements.SetQuery(RelativeUrl, Relative.Query);
  Replacements.SetRef(RelativeUrl, Relative.Ref);
  Output.ReserveSizeIfNeeded(Replacements.Components.Length +
    BaseParsed.CountCharactersBefore(TComponentType.USERNAME, False));
  if IsStandardScheme_ then
    Result := ReplaceStandardUrl(BaseUrl, BaseParsed, Replacements, SchemeType, QueryConverter, Output, OutParsed)
  else Result := ReplaceNonSpecialUrl(BaseUrl, BaseParsed, Replacements, QueryConverter, Output, OutParsed);
end;

function ResolveRelativeUrl(const BaseUrl: TStringView; const BaseParsed: TParsed; BaseIsFile: Boolean;
  const RelativeUrl: TView; const RelativeComponent: TComponent; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var OutParsed: TParsed): Boolean;
var DanglingMarkup, AbsoluteFile: Boolean; BaseLen: LongInt; Slashes: SizeInt; Relative: TView;
begin
  { nearly all of it stays; what does not is written over }
  DanglingMarkup := OutParsed.PotentiallyDanglingMarkup;
  OutParsed := BaseParsed;
  if DanglingMarkup then OutParsed.PotentiallyDanglingMarkup := True;
  { it is always possible to give an address back, even if it is not right }
  if BaseParsed.Scheme.IsEmpty then
  begin
    Output.Append(BaseUrl.Substr(0, BaseParsed.Length));
    Exit(False);
  end;
  if RelativeComponent.IsEmpty then
  begin
    { the base without its ref }
    BaseLen := BaseParsed.Length;
    if BaseParsed.Ref.IsValid then Dec(BaseLen, BaseParsed.Ref.Len + 1);
    OutParsed.Ref.Reset;
    Output.Append(BaseUrl.Substr(0, BaseLen));
    Exit(True);
  end;
  Relative := RelativeComponent.AsViewOn(RelativeUrl);
  { how many slashes there are in front says what kind it is }
  Slashes := CountConsecutiveSlashesOrBackslashes(Relative, 0);
  {$ifdef WINDOWS}
  { \\server\share is absolute from anywhere, //server/share only from a file,
    and so are c:\ and /c:/ }
  AbsoluteFile := DoesBeginUncPath(Relative, 0, not BaseIsFile) or
    (((Slashes = 0) or BaseIsFile) and DoesBeginWindowsDriveSpec(Relative, Slashes));
  {$else}
  { //host behind a file is another file, on that host }
  AbsoluteFile := BaseIsFile and (Slashes >= 2);
  {$endif}
  if AbsoluteFile then
    Result := CanonicalizeFileUrl(Relative, ParseFileUrl(Relative), QueryConverter, Output, OutParsed)
  else if Slashes >= 2 then
    Result := DoResolveRelativeHost(BaseUrl, BaseParsed, Relative, QueryConverter, Output, OutParsed)
  else
    Result := DoResolveRelativePath(BaseUrl, BaseParsed, BaseIsFile, Relative, QueryConverter, TCanonMode.kSpecialURL,
      Output, OutParsed);
end;

