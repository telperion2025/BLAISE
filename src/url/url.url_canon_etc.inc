{ url_canon_etc.cc, for both kinds of character }

function RemoveUrlWhitespace(const Input: TView; var Buffer: TCanon; var PotentiallyDanglingMarkup: Boolean): TView;

  function IsRemovable(Ch: CHAR): Boolean; inline;
  begin
    Result := (Ch = #13) or (Ch = #10) or (Ch = #9);
  end;

var I: SizeInt;
begin
  I := 0;
  { most have none, and need no copy }
  while (I < Input.Len) and not IsRemovable(Input.Data[I]) do Inc(I);
  if I >= Input.Len then Exit(Input);
  { data: may have them }
  if (Input.Len > 5) and (Input[0] = 'd') and (Input[1] = 'a') and (Input[2] = 't') and (Input[3] = 'a') and (Input[4] = ':') then
    Exit(Input);
  for I := 0 to Input.Len - 1 do
    if not IsRemovable(Input.Data[I]) then
    begin
      { a new line was taken out and there is a < too: as if a page had been
        left open to swallow what comes after it }
      if Input.Data[I] = '<' then PotentiallyDanglingMarkup := True;
      Buffer.PushBack(Input.Data[I]);
    end;
  Result := Buffer.View;
end;

function CanonicalizeScheme(const Input: TView; var Output: TCanonOutput; out OutScheme: TComponent): Boolean;
var I: SizeInt; Replacement: AnsiChar; Ch: CHAR;
begin
  OutScheme := Component(Output.Length, 0);
  if Input.Empty then
  begin
    { a colon all the same, so that it is not relative }
    Output.PushBack(':');
    Exit(False);
  end;
  Result := True;
  I := 0;
  while I < Input.Len do
  begin
    Ch := Input.Data[I];
    Replacement := CanonicalSchemeChar(WideChar(Ord(Ch)));
    { a digit, or one of + - . cannot be the first }
    if (I = 0) and not IsAsciiAlpha(Ch) then Replacement := #0;
    if Replacement <> #0 then Output.PushBack(Replacement)
    else
    begin
      Result := False;
      { a % stays, or it would become longer each time }
      if Ch = '%' then Output.PushBack('%') else AppendUtf8EscapedChar(Input, I, Output);
    end;
    Inc(I);
  end;
  OutScheme.Len := Output.Length - OutScheme.Start;
  Output.PushBack(':');
end;

function CanonicalizeUserInfo(const Username, Password: TView; var Output: TCanonOutput; out OutUsername, OutPassword: TComponent): Boolean;
begin
  OutUsername.Reset;
  OutPassword.Reset;
  Result := True;
  { an empty user is as good as none: http://@host/ is http://host/ }
  if Username.Empty and Password.Empty then Exit;
  OutUsername.Start := Output.Length;
  AppendStringOfType(Username, CHAR_USERINFO, Output);
  OutUsername.Len := Output.Length - OutUsername.Start;
  if not Password.Empty then
  { but one with only a password keeps its colon in front }
  begin
    Output.PushBack(':');
    OutPassword.Start := Output.Length;
    AppendStringOfType(Password, CHAR_USERINFO, Output);
    OutPassword.Len := Output.Length - OutPassword.Start;
  end;
  { the @ belongs to neither }
  Output.PushBack('@');
end;

function CanonicalizePort(const Port: TView; DefaultPortForScheme_: LongInt; var Output: TCanonOutput; out OutPort: TComponent): Boolean;
var Num: LongInt;
begin
  OutPort.Reset;
  if not Port.HasValue then Exit(True);
  Num := ParsePort(Port, Component(0, Port.Len));
  { :80 behind http says nothing new }
  if (Num = PORT_UNSPECIFIED) or (Num = DefaultPortForScheme_) then Exit(True);
  Output.PushBack(':');
  OutPort.Start := Output.Length;
  Result := Num <> PORT_INVALID;
  { as a number, so without zeros in front; what is not one stays for people to
    see }
  if Result then Output.Append(SV(NumberToString(Num))) else AppendInvalidNarrowString(Port, Output);
  OutPort.Len := Output.Length - OutPort.Start;
end;

procedure CanonicalizeRef(const Input: TView; var Output: TCanonOutput; out OutRef: TComponent);
var I: SizeInt; Ch: CHAR;
begin
  OutRef.Reset;
  { no # at all; an empty ref would still have it }
  if not Input.HasValue then Exit;
  Output.PushBack('#');
  OutRef.Start := Output.Length;
  I := 0;
  while I < Input.Len do
  begin
    Ch := Input.Data[I];
    if Ord(Ch) >= $80 then AppendUtf8EscapedChar(Input, I, Output)
    else if AnsiChar(Ord(Ch)) in REF_ESCAPE then AppendEscapedChar(Ord(Ch), Output)
    else Output.PushBack(AnsiChar(Ord(Ch)));
    Inc(I);
  end;
  OutRef.Len := Output.Length - OutRef.Start;
end;

