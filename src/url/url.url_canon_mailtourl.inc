{ url_canon_mailtourl.cc, for both kinds of character }

function DoCanonicalizeMailtoUrl(const Source: TRepl; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
var I: SizeInt; Path: TView; Ch: CHAR;
begin
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Host.Reset;
  NewParsed.Port.Reset;
  NewParsed.Ref.Reset;
  NewParsed.Path.Reset;
  { the length of the word mailto }
  NewParsed.Scheme := Component(Output.Length, 6);
  Output.Append(SV('mailto:'));
  Result := True;
  Path := Source.MaybePath;
  if Path.HasValue then
  begin
    NewParsed.Path.Start := Output.Length;
    I := 0;
    while I < Path.Len do
    begin
      Ch := Path.Data[I];
      { only what must be escaped is, which is less than in other paths }
      if (Ord(Ch) >= $80) or (AnsiChar(Ord(Ch)) in [#0..' ', '"', '<', '>', '`', '{'..'}', #127]) then
        Result := AppendUtf8EscapedChar(Path, I, Output) and Result
      else Output.PushBack(AnsiChar(Ord(Ch)));
      Inc(I);
    end;
    NewParsed.Path.Len := Output.Length - NewParsed.Path.Start;
  end;
  { always as UTF-8: there is no page whose set would count }
  CanonicalizeQuery(Source.MaybeQuery, nil, Output, NewParsed.Query);
end;

function CanonicalizeMailtoUrl(const Spec: TView; const Parsed: TParsed; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  Result := DoCanonicalizeMailtoUrl(TRepl.Create(Spec, Parsed), Output, NewParsed);
end;

function ReplaceMailtoUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizeMailtoUrl(Overridden, Output, NewParsed);
end;

