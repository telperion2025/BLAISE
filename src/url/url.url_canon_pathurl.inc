{ url_canon_pathurl.cc, for both kinds of character: addresses that are only a
  scheme and a path, like javascript: }

procedure CanonicalizePathUrlPath(const Source: TView; var Output: TCanonOutput; out NewComponent: TComponent);
var I: SizeInt; Ch: CHAR;
begin
  NewComponent.Reset;
  if not Source.HasValue then Exit;
  NewComponent.Start := Output.Length;
  I := 0;
  while I < Source.Len do
  begin
    Ch := Source.Data[I];
    { only what cannot be printed is escaped: spaces, quotes and the like stay
      as they are, since this may be a program }
    if (Ch < ' ') or (Ch > '~') then AppendUtf8EscapedChar(Source, I, Output)
    else Output.PushBack(AnsiChar(Ord(Ch)));
    Inc(I);
  end;
  NewComponent.Len := Output.Length - NewComponent.Start;
end;

function DoCanonicalizePathUrl(const Source: TRepl; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
begin
  Result := CanonicalizeScheme(Source.MaybeScheme, Output, NewParsed.Scheme);
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Host.Reset;
  NewParsed.Port.Reset;
  CanonicalizePathUrlPath(Source.MaybePath, Output, NewParsed.Path);
  CanonicalizeQuery(Source.MaybeQuery, nil, Output, NewParsed.Query);
  CanonicalizeRef(Source.MaybeRef, Output, NewParsed.Ref);
end;

function CanonicalizePathUrl(const Spec: TView; const Parsed: TParsed; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  Result := DoCanonicalizePathUrl(TRepl.Create(Spec, Parsed), Output, NewParsed);
end;

function ReplacePathUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizePathUrl(Overridden, Output, NewParsed);
end;

