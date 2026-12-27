{ the part of url.url_parse that is the same for both kinds of character; TView
  and CHAR say which. Its licence is at the top of url.url_parse.pas. }
{$ifdef INTERFACE_PART}
{ http and what is like it: scheme, two slashes (or any number of them), host,
  path, query and ref }
function ParseStandardUrl(const Url: TView): TParsed; overload;
{ what nobody has registered: here the slashes matter }
function ParseNonSpecialUrl(const Url: TView): TParsed; overload;
{ everything behind the scheme is a path, like javascript: }
function ParsePathUrl(const Url: TView; TrimPathEnd: Boolean): TParsed; overload;
function ParseFileUrl(const Url_: TView): TParsed; overload;
{ filesystem:http://host/type/path, with the address of its owner inside }
function ParseFileSystemUrl(const Url: TView): TParsed; overload;
function ParseMailtoUrl(const Url: TView): TParsed; overload;

{ False when there is no colon. What is before it need not be a real scheme }
function ExtractScheme(const Url: TView; out Scheme: TComponent): Boolean; overload;

{ the parts of user:password@host:port }
procedure ParseAuthority(const Spec: TView; const Auth: TComponent; ParserMode: TParserMode;
  out Username, Password, HostName, PortNum: TComponent); overload;
{ 0 to 65535, PORT_UNSPECIFIED or PORT_INVALID }
function ParsePort(const Url: TView; const Port: TComponent): LongInt; overload;
{ what is behind the last slash of a path, up to a semicolon }
procedure ExtractFileName(const Url: TView; const Path: TComponent; out FileName: TComponent); overload;
{ the first name=value of a query, which is then without it. False at the end }
function ExtractQueryKeyValue(const Url: TView; var Query: TComponent; out Key, Value: TComponent): Boolean; overload;

{ ---- url_parse_internal.h ---- }

function IsSlashOrBackslash(Ch: CHAR): Boolean; overload; inline;
{ blanks and control characters are cut off at both ends }
function ShouldTrimFromUrl(Ch: CHAR): Boolean; overload; inline;
procedure TrimUrl(const Spec: TView; out First, EndPos: SizeInt; TrimPathEnd: Boolean = True); overload;
function CountConsecutiveSlashesOrBackslashes(const Str: TView; First: SizeInt): SizeInt; overload;
function CountConsecutiveSlashes(const Str: TView; First: SizeInt): SizeInt; overload;
procedure ParsePathInternal(const Spec: TView; const Path: TComponent; out FilePath, Query, Ref: TComponent); overload;
function ParseNonSpecialUrlInternal(const Url_: TView; TrimPathEnd: Boolean): TParsed; overload;
{ the scheme has been found already }
procedure ParseAfterSpecialScheme(const Spec: TView; AfterScheme: SizeInt; var Parsed: TParsed); overload;
procedure ParseAfterNonSpecialScheme(const Spec: TView; AfterScheme: SizeInt; var Parsed: TParsed); overload;

{ ---- url_file.h ---- }

{ : or | as in C: }
function IsWindowsDriveSeparator(Ch: CHAR): Boolean; overload; inline;
{ where the first one is, or npos }
function DoesContainWindowsDriveSpecUntil(const Spec: TView; Start, MaxOffset: SizeInt): SizeInt; overload;
function DoesBeginWindowsDriveSpec(const Spec: TView; Start: SizeInt): Boolean; overload; inline;
{$ifdef WINDOWS}
{ \\server\share. Strictly, or with either kind of slash }
function DoesBeginUncPath(const Text: TView; Start: SizeInt; StrictSlashes: Boolean): Boolean; overload;
{$endif}
{$else}

function IsSlashOrBackslash(Ch: CHAR): Boolean;
begin
  Result := (Ch = '/') or (Ch = '\');
end;

function ShouldTrimFromUrl(Ch: CHAR): Boolean;
begin
  Result := Ch <= ' ';
end;

procedure TrimUrl(const Spec: TView; out First, EndPos: SizeInt; TrimPathEnd: Boolean);
begin
  First := 0;
  EndPos := Spec.Len;
  { only the characters at the ends: those inside are for the canonicalizer }
  while (First < EndPos) and ShouldTrimFromUrl(Spec.Data[First]) do Inc(First);
  if TrimPathEnd then
    while (First < EndPos) and ShouldTrimFromUrl(Spec.Data[EndPos - 1]) do Dec(EndPos);
end;

function CountConsecutiveSlashesOrBackslashes(const Str: TView; First: SizeInt): SizeInt;
begin
  Result := 0;
  while (First + Result < Str.Len) and IsSlashOrBackslash(Str[First + Result]) do Inc(Result);
end;

function CountConsecutiveSlashes(const Str: TView; First: SizeInt): SizeInt;
begin
  Result := 0;
  while (First + Result < Str.Len) and (Str[First + Result] = '/') do Inc(Result);
end;

{ where the host with user and port ends; the length of the address if nothing
  else follows }
function FindNextAuthorityTerminator(const Spec: TView; Start: SizeInt; ParserMode: TParserMode): SizeInt; overload;
var I: SizeInt;
begin
  for I := Start to Spec.Len - 1 do
    if IsAuthorityTerminator(WideChar(Ord(Spec.Data[I])), ParserMode) then Exit(I);
  Result := Spec.Len;
end;

{ up to the first colon, and what is behind it }
procedure ParseUserInfo(const Spec: TView; const User: TComponent; out Username, Password: TComponent); overload;
var Colon: LongInt;
begin
  Colon := 0;
  while (Colon < User.Len) and (Spec[User.Start + Colon] <> ':') do Inc(Colon);
  if Colon < User.Len then
  begin
    Username := Component(User.Start, Colon);
    Password := MakeRange(User.Start + Colon + 1, User.EndPos);
  end
  else
  begin
    Username := User;
    Password.Reset;
  end;
end;

{ the host, and what is behind its last colon }
procedure ParseServerInfo(const Spec: TView; const ServerInfo: TComponent; out HostName, PortNum: TComponent); overload;
var Ipv6Terminator, Colon, I: LongInt;
begin
  PortNum.Reset;
  if ServerInfo.Len = 0 then
  begin
    HostName.Reset;
    Exit;
  end;
  { with [ in front but no ] none of the colons is before a port }
  if Spec[ServerInfo.Start] = '[' then Ipv6Terminator := ServerInfo.EndPos else Ipv6Terminator := -1;
  Colon := -1;
  for I := ServerInfo.Start to ServerInfo.EndPos - 1 do
    { the last of each counts. A colon inside of [ ] is a part of IPv6 }
    if Spec[I] = ']' then Ipv6Terminator := I
    else if Spec[I] = ':' then Colon := I;
  { http://:80/ has a port but no host }
  if Colon > Ipv6Terminator then
  begin
    HostName := MakeRange(ServerInfo.Start, Colon);
    if HostName.Len = 0 then HostName.Reset;
    PortNum := MakeRange(Colon + 1, ServerInfo.EndPos);
  end
  { no port: all of it is the host }
  else HostName := ServerInfo;
end;

procedure ParseAuthority(const Spec: TView; const Auth: TComponent; ParserMode: TParserMode;
  out Username, Password, HostName, PortNum: TComponent);
var I: LongInt;
begin
  Assert(Auth.IsValid);
  Username.Reset;
  Password.Reset;
  if Auth.Len = 0 then
  begin
    { git:/// has an empty host, but http:/// has none at all }
    if ParserMode = TParserMode.kSpecialURL then HostName.Reset else HostName := Component(Auth.Start, 0);
    PortNum.Reset;
    Exit;
  end;
  { the last @, as there may be others in the password }
  I := Auth.EndPos - 1;
  { this stops at the first character, which can be the @ itself }
  while (I > Auth.Start) and (Spec[I] <> '@') do Dec(I);
  if Spec[I] = '@' then
  begin
    ParseUserInfo(Spec, Component(Auth.Start, I - Auth.Start), Username, Password);
    ParseServerInfo(Spec, MakeRange(I + 1, Auth.EndPos), HostName, PortNum);
  end
  else ParseServerInfo(Spec, Auth, HostName, PortNum);
end;

{ /path?query#ref }
procedure ParsePathInternal(const Spec: TView; const Path: TComponent; out FilePath, Query, Ref: TComponent);
var I, QuerySeparator, RefSeparator, FileEnd, QueryEnd: SizeInt;
begin
  Assert(Path.IsValid);
  QuerySeparator := npos;
  RefSeparator := npos;
  { a ? behind the # belongs to the ref, and only the first ? begins the query }
  for I := Path.Start to Path.EndPos - 1 do
    if Spec[I] = '#' then
    begin
      RefSeparator := I;
      Break;
    end
    else if (Spec[I] = '?') and (QuerySeparator = npos) then QuerySeparator := I;
  { from the back: the ref ends where the path does, and the query before it }
  if RefSeparator <> npos then
  begin
    QueryEnd := RefSeparator;
    Ref := MakeRange(RefSeparator + 1, Path.EndPos);
  end
  else
  begin
    QueryEnd := Path.EndPos;
    Ref.Reset;
  end;
  if QuerySeparator <> npos then
  begin
    FileEnd := QuerySeparator;
    Query := MakeRange(QuerySeparator + 1, QueryEnd);
  end
  else
  begin
    FileEnd := QueryEnd;
    Query.Reset;
  end;
  { a path is never empty here: it is there or not }
  if FileEnd <> Path.Start then FilePath := MakeRange(Path.Start, FileEnd) else FilePath.Reset;
end;

function ExtractScheme(const Url: TView; out Scheme: TComponent): Boolean;
var First, I: SizeInt;
begin
  Scheme.Reset;
  First := 0;
  { blanks in front do not belong to the scheme }
  while (First < Url.Len) and ShouldTrimFromUrl(Url.Data[First]) do Inc(First);
  for I := First to Url.Len - 1 do
    if Url.Data[I] = ':' then
    begin
      Scheme := MakeRange(First, I);
      Exit(True);
    end;
  Result := False;
end;

procedure ParseAfterSpecialScheme(const Spec: TView; AfterScheme: SizeInt; var Parsed: TParsed);
var AfterSlashes, EndAuth: SizeInt;
begin
  { any number of slashes will do, even none: browsers have always taken
    http:host }
  AfterSlashes := AfterScheme + CountConsecutiveSlashesOrBackslashes(Spec, AfterScheme);
  EndAuth := FindNextAuthorityTerminator(Spec, AfterSlashes, TParserMode.kSpecialURL);
  ParseAuthority(Spec, MakeRange(AfterSlashes, EndAuth), TParserMode.kSpecialURL,
    Parsed.Username, Parsed.Password, Parsed.Host, Parsed.Port);
  ParsePathInternal(Spec, MakeRange(EndAuth, Spec.Len), Parsed.Path, Parsed.Query, Parsed.Ref);
end;

function ParseStandardUrl(const Url: TView): TParsed;
var First, EndPos: SizeInt; Trimmed: TView;
begin
  Result.Clear;
  TrimUrl(Url, First, EndPos);
  { cut at the end only, so that all places stay right for Url }
  Trimmed := Url.Substr(0, EndPos);
  if ExtractScheme(Trimmed, Result.Scheme) then ParseAfterSpecialScheme(Trimmed, Result.Scheme.EndPos + 1, Result)
  { without a scheme the host comes at once }
  else ParseAfterSpecialScheme(Trimmed, First, Result);
end;

procedure ParseAfterNonSpecialScheme(const Spec: TView; AfterScheme: SizeInt; var Parsed: TParsed);
var Slashes, EndAuth: SizeInt;
begin
  Slashes := CountConsecutiveSlashes(Spec, AfterScheme);
  { no slash behind the colon, as in foo:bar: the rest is not a path of parts }
  Parsed.HasOpaquePath := Slashes = 0;
  { only the first two slashes belong to the scheme. A third one begins the
    path }
  if Slashes >= 2 then
  begin
    EndAuth := FindNextAuthorityTerminator(Spec, AfterScheme + 2, TParserMode.kNonSpecialURL);
    ParseAuthority(Spec, MakeRange(AfterScheme + 2, EndAuth), TParserMode.kNonSpecialURL,
      Parsed.Username, Parsed.Password, Parsed.Host, Parsed.Port);
    ParsePathInternal(Spec, MakeRange(EndAuth, Spec.Len), Parsed.Path, Parsed.Query, Parsed.Ref);
    Exit;
  end;
  { a path is all there is, with one slash or none }
  Parsed.Username.Reset;
  Parsed.Password.Reset;
  Parsed.Host.Reset;
  Parsed.Port.Reset;
  ParsePathInternal(Spec, MakeRange(AfterScheme, Spec.Len), Parsed.Path, Parsed.Query, Parsed.Ref);
end;

function ParseNonSpecialUrlInternal(const Url_: TView; TrimPathEnd: Boolean): TParsed;
var First, EndPos: SizeInt; Trimmed: TView;
begin
  Result.Clear;
  TrimUrl(Url_, First, EndPos, TrimPathEnd);
  Trimmed := Url_.Substr(0, EndPos);
  if ExtractScheme(Trimmed, Result.Scheme) then ParseAfterNonSpecialScheme(Trimmed, Result.Scheme.EndPos + 1, Result)
  else ParseAfterNonSpecialScheme(Trimmed, 0, Result);
end;

function ParseNonSpecialUrl(const Url: TView): TParsed;
begin
  Result := ParseNonSpecialUrlInternal(Url, True);
end;

function ParseFileSystemUrl(const Url: TView): TParsed;
var
  First, EndPos, InnerStart: SizeInt; InnerScheme: TComponent; InnerUrl: TView; Inner: TParsed;
  InnerPathEnd, NewInnerPathLength: LongInt;

  { Inner was found in a text that begins at InnerStart: put it where it is in
    the whole one }
  procedure Move_(var C: TComponent);
  begin
    Inc(C.Start, InnerStart);
  end;

begin
  Result.Clear;
  TrimUrl(Url, First, EndPos);
  { there is nothing but blanks }
  if First = EndPos then Exit;
  { the scheme of the whole }
  if not ExtractScheme(Url.Substr(First, EndPos - First), Result.Scheme) then Exit;
  Result.Scheme.OffsetBy(First);
  { there is nothing behind the first colon }
  if Result.Scheme.EndPos = EndPos - 1 then Exit;
  InnerStart := Result.Scheme.EndPos + 1;
  { and that of the one inside }
  InnerUrl := Url.Substr(InnerStart, EndPos - InnerStart);
  if not ExtractScheme(InnerUrl, InnerScheme) then Exit;
  InnerScheme.OffsetBy(InnerStart);
  { nor behind the second }
  if InnerScheme.EndPos = EndPos - 1 then Exit;
  if CompareSchemeComponent(Url, InnerScheme, kFileScheme) then Inner := ParseFileUrl(InnerUrl)
  else if CompareSchemeComponent(Url, InnerScheme, kFileSystemScheme) then Exit       { not another one }
  { any other that has a host }
  else if IsStandard(InnerScheme.AsViewOn(Url)) then Inner := ParseStandardUrl(InnerUrl)
  else Exit;
  Move_(Inner.Scheme);
  Move_(Inner.Username);
  Move_(Inner.Password);
  Move_(Inner.Host);
  Move_(Inner.Port);
  Move_(Inner.Query);
  Move_(Inner.Ref);
  Move_(Inner.Path);
  { the query and the ref are the outer one's }
  Result.Query := Inner.Query;
  Inner.Query.Reset;
  Result.Ref := Inner.Ref;
  Inner.Ref.Reset;
  Result.SetInnerParsed(Inner);
  if not Inner.Scheme.IsValid or not Inner.Path.IsValid or Inner.HasInnerParsed then Exit;
  { the first part of the path, /temporary or so, belongs to the inner one }
  if not IsSlashOrBackslash(Url[Inner.Path.Start]) then Exit;
  InnerPathEnd := Inner.Path.Start + 1;
  while (InnerPathEnd < EndPos) and not IsSlashOrBackslash(Url[InnerPathEnd]) do Inc(InnerPathEnd);
  Result.Path.Start := InnerPathEnd;
  { the slash in front belongs to it as well }
  NewInnerPathLength := InnerPathEnd - Inner.Path.Start;
  Result.Path.Len := Inner.Path.Len - NewInnerPathLength;
  Inner.Path.Len := NewInnerPathLength;
  Result.SetInnerParsed(Inner);
end;

function ParsePathUrl(const Url: TView; TrimPathEnd: Boolean): TParsed;
var First, EndPos, PathBegin: SizeInt;
begin
  Result.Clear;
  TrimUrl(Url, First, EndPos, TrimPathEnd);
  if First = EndPos then Exit;
  { the text given begins at First, so what is found is moved by that }
  if ExtractScheme(Url.Substr(First, EndPos - First), Result.Scheme) then
  begin
    Result.Scheme.OffsetBy(First);
    PathBegin := Result.Scheme.EndPos + 1;
  end
  { no scheme: everything is the path }
  else PathBegin := First;
  { a scheme and nothing else has no path }
  if PathBegin = EndPos then Exit;
  ParsePathInternal(Url, MakeRange(PathBegin, EndPos), Result.Path, Result.Query, Result.Ref);
end;

function ParseMailtoUrl(const Url: TView): TParsed;
var First, EndPos, PathBegin, PathEnd, I: SizeInt;
begin
  Result.Clear;
  TrimUrl(Url, First, EndPos);
  if First = EndPos then Exit;
  if ExtractScheme(Url.Substr(First, EndPos - First), Result.Scheme) then
  begin
    Result.Scheme.OffsetBy(First);
    PathBegin := Result.Scheme.EndPos + 1;
  end
  else PathBegin := First;
  { no ref: a # is an ordinary character here }
  PathEnd := EndPos;
  for I := PathBegin to PathEnd - 1 do
    if Url[I] = '?' then
    begin
      Result.Query := MakeRange(I + 1, PathEnd);
      PathEnd := I;
      Break;
    end;
  if PathBegin < PathEnd then Result.Path := MakeRange(PathBegin, PathEnd);
end;

function ParsePort(const Url: TView; const Port: TComponent): LongInt;
var I: LongInt;
begin
  if Port.IsEmpty then Exit(PORT_UNSPECIFIED);
  { zeros in front do not count }
  I := Port.Start;
  while (I < Port.EndPos) and (Url[I] = '0') do Inc(I);
  { five digits are enough for 65535, and so Result cannot overflow }
  if Port.EndPos - I > 5 then Exit(PORT_INVALID);
  Result := 0;
  while I < Port.EndPos do
  begin
    if not IsAsciiDigit(Url[I]) then Exit(PORT_INVALID);
    Result := Result * 10 + Ord(Url[I]) - Ord('0');
    Inc(I);
  end;
  if Result > 65535 then Result := PORT_INVALID;
end;

procedure ExtractFileName(const Url: TView; const Path: TComponent; out FileName: TComponent);
var FileEnd, I: LongInt;
begin
  FileName.Reset;
  { no path, no name: FileName is not there }
  if Path.IsEmpty then Exit;
  FileEnd := Path.EndPos;
  { from the back, for the last slash }
  for I := Path.EndPos - 1 downto Path.Start do
    { the first semicolon behind that slash, as we come from the end }
    if Url[I] = ';' then FileEnd := I
    else if IsSlashOrBackslash(Url[I]) then
    begin
      FileName := MakeRange(I + 1, FileEnd);
      Exit;
    end;
  { no slash at all: all of it is the name }
  FileName := MakeRange(Path.Start, FileEnd);
end;

function ExtractQueryKeyValue(const Url: TView; var Query: TComponent; out Key, Value: TComponent): Boolean;
var Cur, EndPos: LongInt;
begin
  Key.Reset;
  Value.Reset;
  { the end, or nothing was there at all }
  if not Query.IsNonempty then Exit(False);
  Cur := Query.Start;
  EndPos := Query.EndPos;
  Key.Start := Cur;
  while (Cur < EndPos) and (Url[Cur] <> '&') and (Url[Cur] <> '=') do Inc(Cur);
  Key.Len := Cur - Key.Start;
  { over the =; without one the value is empty }
  if (Cur < EndPos) and (Url[Cur] = '=') then Inc(Cur);
  Value.Start := Cur;
  while (Cur < EndPos) and (Url[Cur] <> '&') do Inc(Cur);
  Value.Len := Cur - Value.Start;
  { over the &, to where the next one begins }
  if (Cur < EndPos) and (Url[Cur] = '&') then Inc(Cur);
  Query := MakeRange(Cur, EndPos);
  Result := True;
end;

function IsWindowsDriveSeparator(Ch: CHAR): Boolean;
begin
  Result := (Ch = ':') or (Ch = '|');
end;

function DoesContainWindowsDriveSpecUntil(const Spec: TView; Start, MaxOffset: SizeInt): SizeInt;
var I: SizeInt;
begin
  CHECK(Start <= MaxOffset);
  { there must be room for the letter and the separator }
  if (Spec.Len < 2) or (Start > Spec.Len - 2) then Exit(npos);
  { no need to look where only one character is left }
  if MaxOffset > Spec.Len - 2 then MaxOffset := Spec.Len - 2;
  for I := Start to MaxOffset do
    if IsAsciiAlpha(Spec[I]) and IsWindowsDriveSeparator(Spec[I + 1]) then Exit(I);
  Result := npos;
end;

function DoesBeginWindowsDriveSpec(const Spec: TView; Start: SizeInt): Boolean;
begin
  { it is only looked for at one place }
  Result := DoesContainWindowsDriveSpecUntil(Spec, Start, Start) = Start;
end;

{$ifdef WINDOWS}
function DoesBeginUncPath(const Text: TView; Start: SizeInt; StrictSlashes: Boolean): Boolean;
begin
  if (Start >= Text.Len) or (Text.Len - Start < 2) then Exit(False);
  if StrictSlashes then Result := (Text[Start] = '\') and (Text[Start + 1] = '\')
  else Result := IsSlashOrBackslash(Text[Start]) and IsSlashOrBackslash(Text[Start + 1]);
end;
{$endif}

{ file://host/path }
procedure ParseUnc(const Url: TView; AfterSlashes: SizeInt; var Parsed: TParsed); overload;
var NextSlash: SizeInt;
begin
  NextSlash := AfterSlashes;
  { the host goes up to the next slash }
  while (NextSlash < Url.Len) and not IsSlashOrBackslash(Url[NextSlash]) do Inc(NextSlash);
  if AfterSlashes < NextSlash then Parsed.Host := MakeRange(AfterSlashes, NextSlash) else Parsed.Host.Reset;
  if NextSlash < Url.Len then
    ParsePathInternal(Url, MakeRange(NextSlash, Url.Len), Parsed.Path, Parsed.Query, Parsed.Ref)
  else Parsed.Path.Reset;
end;

function ParseFileUrl(const Url_: TView): TParsed;
var First, EndPos, Slashes, AfterScheme, AfterSlashes: SizeInt; Url: TView;
begin
  Result.Clear;
  TrimUrl(Url_, First, EndPos);
  Url := Url_.Substr(0, EndPos);
  Slashes := CountConsecutiveSlashesOrBackslashes(Url, First);
  {$ifdef WINDOWS}
  AfterSlashes := First + Slashes;
  { c:\foo or /c:/foo, and \\server\share, have no scheme }
  if DoesBeginWindowsDriveSpec(Url, AfterSlashes) then AfterScheme := AfterSlashes
  else if DoesBeginUncPath(Url, First, False) then AfterScheme := First
  else
  {$endif}
  { a slash in front means that there is no scheme: /etc/passwd }
  if (Slashes = 0) and ExtractScheme(Url.Substr(First), Result.Scheme) then
  begin
    Inc(Result.Scheme.Start, First);
    AfterScheme := Result.Scheme.EndPos + 1;
  end
  else
  begin
    Result.Scheme.Reset;
    AfterScheme := First;
  end;
  { file: and nothing else }
  if AfterScheme = Url.Len then Exit;
  { how many slashes there are says what comes next }
  Slashes := CountConsecutiveSlashesOrBackslashes(Url, AfterScheme);
  AfterSlashes := AfterScheme + Slashes;
  {$ifdef WINDOWS}
  if not DoesBeginWindowsDriveSpec(Url, AfterSlashes) and (Slashes <> 3) then
  {$else}
  { file://host/path; with any other number there is no host }
  if Slashes = 2 then
  {$endif}
  begin
    ParseUnc(Url, AfterSlashes, Result);
    Exit;
  end;
  { a file of this computer: one slash belongs to the path }
  if Slashes > 0 then AfterScheme := AfterSlashes - 1;
  Result.Host.Reset;
  ParsePathInternal(Url, MakeRange(AfterScheme, Url.Len), Result.Path, Result.Query, Result.Ref);
end;
{$endif}
