{ url_canon_fileurl.cc, for both kinds of character }

function FindWindowsDriveLetter(const Path: TView): SizeInt;
var Output: TCanonOutput; OutputPath: TComponent;
begin
  if not Path.HasValue then Exit(npos);
  Result := DoesContainWindowsDriveSpecUntil(Path, 0, Path.Len);
  if Result = npos then Exit;
  { what is before it must come to nothing but a slash }
  if not CanonicalizePath(Path.Substr(0, Result), Output, OutputPath) or (OutputPath.Len <> 1) or
    (Output.At(OutputPath.Start) <> '/') then Result := npos;
end;

function FileCanonicalizePath(const Path: TView; var Output: TCanonOutput; out OutPath: TComponent): Boolean;
var AfterDrive: SizeInt; Unused: TComponent;
begin
  OutPath.Start := Output.Length;
  AfterDrive := 0;
  {$ifdef WINDOWS}
  { C|/foo and c:/foo both become /C:/foo }
  if Path.HasValue then
  begin
    AfterDrive := FindWindowsDriveLetter(Path);
    if AfterDrive = npos then AfterDrive := 0
    else
    begin
      Output.PushBack('/');
      Output.PushBack(AnsiChar(Ord(ToUpperASCII(Path[AfterDrive]))));
      Output.PushBack(':');
      { over the letter and the separator }
      Inc(AfterDrive, 2);
    end;
  end;
  {$endif}
  Result := True;
  { the rest, or the whole path when there is no drive }
  if AfterDrive < Path.Len then Result := CanonicalizePath(Path.Substr(AfterDrive), Output, Unused)
  { only a drive needs no more; without one there is at least a slash }
  else if AfterDrive = 0 then Output.PushBack('/');
  OutPath.Len := Output.Length - OutPath.Start;
end;

function DoCanonicalizeFileUrl(const Source: TRepl; QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean; overload;
var HostRange: TComponent;
begin
  Assert(not Source.Components.HasOpaquePath);
  NewParsed.Username.Reset;
  NewParsed.Password.Reset;
  NewParsed.Port.Reset;
  { the slashes are always there }
  NewParsed.Scheme := Component(Output.Length, 4);
  Output.Append(SV('file://'));
  HostRange := Source.Components.Host;
  { file://localhost/C: is file:///C: }
  if Source.MaybeHost.HasValue and (Source.MaybeHost = SV(TText('localhost'))) and
    (FindWindowsDriveLetter(Source.MaybePath) <> npos) then HostRange.Reset;
  { a host that is not there is all right for a file }
  Result := CanonicalizeFileHost(Source.SpecUntilHostOrEmpty, HostRange, Output, NewParsed.Host);
  Result := FileCanonicalizePath(Source.MaybePath, Output, NewParsed.Path) and Result;
  CanonicalizeQuery(Source.MaybeQuery, QueryConverter, Output, NewParsed.Query);
  CanonicalizeRef(Source.MaybeRef, Output, NewParsed.Ref);
end;

function CanonicalizeFileUrl(const Spec: TView; const Parsed: TParsed; QueryConverter: TCharsetConverter;
  var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
begin
  Result := DoCanonicalizeFileUrl(TRepl.Create(Spec, Parsed), QueryConverter, Output, NewParsed);
end;

function ReplaceFileUrl(const Base: TStringView; const BaseParsed: TParsed; const Replacements: TRepl;
  QueryConverter: TCharsetConverter; var Output: TCanonOutput; var NewParsed: TParsed): Boolean;
var Overridden: TReplacements; Utf8: TCanonOutput;
begin
  { the old address with the new parts over it, and then all of it again }
  Overridden := TReplacements.Create(Base, BaseParsed);
  SetupOverrideComponents(Replacements, Utf8, Overridden);
  Result := DoCanonicalizeFileUrl(Overridden, QueryConverter, Output, NewParsed);
end;

