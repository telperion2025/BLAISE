{ url_canon_host.cc, for both kinds of character }

{ a name with something in it that is escaped or not ASCII }
function DoComplexHost(const Host: TView; HasNonAscii, HasEscaped: Boolean; CanonMode: TCanonMode; var Output: TCanonOutput): Boolean; overload;
{$ifdef EIGHT_BIT}
var
  BeginLength: SizeInt; Source: TStringView; AllEscapedValid: Boolean; Utf16: TCanonOutputW; Utf8: RawByteString;
begin
  BeginLength := Output.Length;
  AllEscapedValid := True;
  Source := Host;
  if HasEscaped then
  begin
    { If what was escaped is all ASCII, this is all there is to do. If not, it
      is UTF-8 now, and goes on from there }
    AllEscapedValid := DoSimpleHost(Host, CanonMode, Output, HasNonAscii);
    if not HasNonAscii then Exit(AllEscapedValid);
    Source := Output.View.Substr(BeginLength);
  end;
  if not ConvertUtf8ToUtf16(Source, Utf16) then
  begin
    { a copy, since Output, where Source points to, is cut off next }
    Utf8 := Source.ToString;
    Output.SetLength(BeginLength);
    AppendInvalidNarrowString(SV(Utf8), Output);
    Exit(False);
  end;
  { what was unescaped there was only a step on the way }
  Output.SetLength(BeginLength);
  Result := DoIdnHost(Utf16.View, CanonMode, Output) and AllEscapedValid;
end;
{$else}
var Utf8: TCanonOutput;
begin
  { only letters of other languages: at once to the international rules }
  if not HasEscaped then Exit(DoIdnHost(Host, CanonMode, Output));
  { what is escaped is UTF-8, so the rest must be, too }
  if ConvertUtf16ToUtf8(Host, Utf8) then
    Result := DoComplexHost(Utf8.View, HasNonAscii, HasEscaped, CanonMode, Output)
  else
  begin
    AppendInvalidNarrowString(Host, Output);
    Result := False;
  end;
end;
{$endif}

function DoHostSubstring(const Host: TView; CanonMode: TCanonMode; var Output: TCanonOutput): Boolean; overload;
var I: SizeInt; HasNonAscii, HasEscaped: Boolean;
begin
  HasNonAscii := False;
  HasEscaped := False;
  { one look at all characters decides which way to take }
  for I := 0 to Host.Len - 1 do
    if Ord(Host.Data[I]) >= $80 then HasNonAscii := True
    else if Host.Data[I] = '%' then HasEscaped := True;
  if HasNonAscii or HasEscaped then Result := DoComplexHost(Host, HasNonAscii, HasEscaped, CanonMode, Output)
  else Result := DoSimpleHost(Host, CanonMode, Output, HasNonAscii);
end;

{ that of an address that nobody has registered }
function DoOpaqueHost(const Host: TView; var Output: TCanonOutput): Boolean; overload;
var I: SizeInt; Ch: CHAR;
begin
  I := 0;
  while I < Host.Len do
  begin
    Ch := Host.Data[I];
    { [, ] and : are looked at with the numbers }
    if (Ord(Ch) < $80) and (AnsiChar(Ord(Ch)) in HOST_FORBIDDEN - ['[', ']', ':']) then Exit(False);
    if (Ch < ' ') or (Ch > '~') then AppendUtf8EscapedChar(Host, I, Output)
    else Output.PushBack(AnsiChar(Ord(Ch)));
    Inc(I);
  end;
  Result := True;
end;

procedure DoHost(const Spec: TView; const Host: TComponent; CanonMode: TCanonMode; var Output: TCanonOutput; var HostInfo: TCanonHostInfo); overload;
var OutputBegin: SizeInt; HostView: TView; CanonIp: TCanonOutput; Success: Boolean;
begin
  OutputBegin := Output.Length;
  HostInfo.Reset;
  if Host.IsEmpty then
  begin
    { file:/// has none, but http:/// has an empty one }
    if (Host.Start <> 0) and (Host.Len = 0) then HostInfo.OutHost := Component(OutputBegin, 0);
    Exit;
  end;
  HostView := Host.AsViewOn(Spec);
  { first as a name: what is escaped in it may turn out to be a number }
  if CanonMode = TCanonMode.kNonSpecialURL then Success := DoOpaqueHost(HostView, Output)
  else Success := DoHostSubstring(HostView, CanonMode, Output);
  if Success then
  begin
    { a number? }
    if CanonMode = TCanonMode.kNonSpecialURL then
      CanonicalizeIPv6Address(Output.View.Substr(OutputBegin), CanonIp, HostInfo)
    else CanonicalizeIPAddress(Output.View.Substr(OutputBegin), CanonIp, HostInfo);
    if HostInfo.IsIPAddress then
    begin
      { a number is written over what is there, in its own canonical form }
      Output.SetLength(OutputBegin);
      Output.Append(CanonIp.View);
    end;
  end
  else HostInfo.Family := TFamily.BROKEN;
  { also when it is broken, so that the caller knows where it is }
  HostInfo.OutHost := MakeRange(OutputBegin, Output.Length);
end;

function CanonicalizeHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean;
begin
  Result := CanonicalizeSpecialHost(Spec, Host, Output, OutHost);
end;

function CanonicalizeSpecialHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean;
var HostInfo: TCanonHostInfo;
begin
  DoHost(Spec, Host, TCanonMode.kSpecialURL, Output, HostInfo);
  OutHost := HostInfo.OutHost;
  Result := HostInfo.Family <> TFamily.BROKEN;
end;

function CanonicalizeFileHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean;
var HostInfo: TCanonHostInfo;
begin
  DoHost(Spec, Host, TCanonMode.kFileURL, Output, HostInfo);
  OutHost := HostInfo.OutHost;
  Result := HostInfo.Family <> TFamily.BROKEN;
end;

function CanonicalizeNonSpecialHost(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; out OutHost: TComponent): Boolean;
var HostInfo: TCanonHostInfo;
begin
  DoHost(Spec, Host, TCanonMode.kNonSpecialURL, Output, HostInfo);
  OutHost := HostInfo.OutHost;
  Result := HostInfo.Family <> TFamily.BROKEN;
end;

procedure CanonicalizeHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
begin
  DoHost(Spec, Host, TCanonMode.kSpecialURL, Output, HostInfo);
end;

procedure CanonicalizeSpecialHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
begin
  DoHost(Spec, Host, TCanonMode.kSpecialURL, Output, HostInfo);
end;

procedure CanonicalizeFileHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
begin
  DoHost(Spec, Host, TCanonMode.kFileURL, Output, HostInfo);
end;

procedure CanonicalizeNonSpecialHostVerbose(const Spec: TView; const Host: TComponent; var Output: TCanonOutput; var HostInfo: TCanonHostInfo);
begin
  DoHost(Spec, Host, TCanonMode.kNonSpecialURL, Output, HostInfo);
end;

function CanonicalizeHostSubstring(const Host: TView; var Output: TCanonOutput): Boolean;
begin
  Result := DoHostSubstring(Host, TCanonMode.kSpecialURL, Output);
end;

