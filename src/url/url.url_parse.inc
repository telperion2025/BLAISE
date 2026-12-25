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
    if Spec[I] = ']' then Ipv6Terminator := I
    else if Spec[I] = ':' then Colon := I;
  if Colon > Ipv6Terminator then
  begin
    HostName := MakeRange(ServerInfo.Start, Colon);
    if HostName.Len = 0 then HostName.Reset;
    PortNum := MakeRange(Colon + 1, ServerInfo.EndPos);
  end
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
    if ParserMode = TParserMode.kSpecialURL then HostName.Reset else HostName := Component(Auth.Start, 0);
    PortNum.Reset;
    Exit;
  end;
  { the last @, as there may be others in the password }
  I := Auth.EndPos - 1;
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
  for I := Path.Start to Path.EndPos - 1 do
    if Spec[I] = '#' then
    begin
      RefSeparator := I;
      Break;
    end
    else if (Spec[I] = '?') and (QuerySeparator = npos) then QuerySeparator := I;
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
  if FileEnd <> Path.Start then FilePath := MakeRange(Path.Start, FileEnd) else FilePath.Reset;
end;

function ExtractScheme(const Url: TView; out Scheme: TComponent): Boolean;
var First, I: SizeInt;
begin
  Scheme.Reset;
  First := 0;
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
  Trimmed := Url.Substr(0, EndPos);
  if ExtractScheme(Trimmed, Result.Scheme) then ParseAfterSpecialScheme(Trimmed, Result.Scheme.EndPos + 1, Result)
  else ParseAfterSpecialScheme(Trimmed, First, Result);
end;

procedure ParseAfterNonSpecialScheme(const Spec: TView; AfterScheme: SizeInt; var Parsed: TParsed);
var Slashes, EndAuth: SizeInt;
begin
  Slashes := CountConsecutiveSlashes(Spec, AfterScheme);
  Parsed.HasOpaquePath := Slashes = 0;
  if Slashes >= 2 then
  begin
    EndAuth := FindNextAuthorityTerminator(Spec, AfterScheme + 2, TParserMode.kNonSpecialURL);
    ParseAuthority(Spec, MakeRange(AfterScheme + 2, EndAuth), TParserMode.kNonSpecialURL,
      Parsed.Username, Parsed.Password, Parsed.Host, Parsed.Port);
    ParsePathInternal(Spec, MakeRange(EndAuth, Spec.Len), Parsed.Path, Parsed.Query, Parsed.Ref);
    Exit;
  end;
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

  procedure Move_(var C: TComponent);
  begin
    Inc(C.Start, InnerStart);
  end;

begin
  Result.Clear;
  TrimUrl(Url, First, EndPos);
  if First = EndPos then Exit;
  { the scheme of the whole }
  if not ExtractScheme(Url.Substr(First, EndPos - First), Result.Scheme) then Exit;
  Result.Scheme.OffsetBy(First);
  if Result.Scheme.EndPos = EndPos - 1 then Exit;
  InnerStart := Result.Scheme.EndPos + 1;
  { and that of the one inside }
  InnerUrl := Url.Substr(InnerStart, EndPos - InnerStart);
  if not ExtractScheme(InnerUrl, InnerScheme) then Exit;
  InnerScheme.OffsetBy(InnerStart);
  if InnerScheme.EndPos = EndPos - 1 then Exit;
  if CompareSchemeComponent(Url, InnerScheme, kFileScheme) then Inner := ParseFileUrl(InnerUrl)
  else if CompareSchemeComponent(Url, InnerScheme, kFileSystemScheme) then Exit       { not another one }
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
  if ExtractScheme(Url.Substr(First, EndPos - First), Result.Scheme) then
  begin
    Result.Scheme.OffsetBy(First);
    PathBegin := Result.Scheme.EndPos + 1;
  end
  else PathBegin := First;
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
  if Path.IsEmpty then Exit;
  FileEnd := Path.EndPos;
  for I := Path.EndPos - 1 downto Path.Start do
    if Url[I] = ';' then FileEnd := I
    else if IsSlashOrBackslash(Url[I]) then
    begin
      FileName := MakeRange(I + 1, FileEnd);
      Exit;
    end;
  FileName := MakeRange(Path.Start, FileEnd);
end;

function ExtractQueryKeyValue(const Url: TView; var Query: TComponent; out Key, Value: TComponent): Boolean;
var Cur, EndPos: LongInt;
begin
  Key.Reset;
  Value.Reset;
  if not Query.IsNonempty then Exit(False);
  Cur := Query.Start;
  EndPos := Query.EndPos;
  Key.Start := Cur;
  while (Cur < EndPos) and (Url[Cur] <> '&') and (Url[Cur] <> '=') do Inc(Cur);
  Key.Len := Cur - Key.Start;
  if (Cur < EndPos) and (Url[Cur] = '=') then Inc(Cur);
  Value.Start := Cur;
  while (Cur < EndPos) and (Url[Cur] <> '&') do Inc(Cur);
  Value.Len := Cur - Value.Start;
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
  if (Spec.Len < 2) or (Start > Spec.Len - 2) then Exit(npos);
  if MaxOffset > Spec.Len - 2 then MaxOffset := Spec.Len - 2;
  for I := Start to MaxOffset do
    if IsAsciiAlpha(Spec[I]) and IsWindowsDriveSeparator(Spec[I + 1]) then Exit(I);
  Result := npos;
end;

function DoesBeginWindowsDriveSpec(const Spec: TView; Start: SizeInt): Boolean;
begin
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
  if AfterScheme = Url.Len then Exit;
  Slashes := CountConsecutiveSlashesOrBackslashes(Url, AfterScheme);
  AfterSlashes := AfterScheme + Slashes;
  {$ifdef WINDOWS}
  if not DoesBeginWindowsDriveSpec(Url, AfterSlashes) and (Slashes <> 3) then
  {$else}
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
