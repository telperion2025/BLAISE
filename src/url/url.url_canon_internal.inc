{ url_canon.h and url_canon_internal.cc, for both kinds of character }

class operator TCanon.Initialize(var A: TCanon);
begin
  A.FLen := 0;
end;

function TCanon.Capacity: SizeInt;
begin
  Result := System.Length(FBuffer);
end;

function TCanon.At(I: SizeInt): CHAR;
begin
  { as unsigned numbers, a negative I is a very big one }
  if SizeUInt(I) >= SizeUInt(FLen) then RunError(201);
  Result := FBuffer[I];
end;

function TCanon.View: TView;
begin
  { there is no first character to point at }
  if FLen = 0 then Exit(SV(TText('')));
  Result.Data := @FBuffer[0];
  Result.Len := FLen;
end;

function TCanon.ToString: TText;
begin
  Result := View.ToString;
end;

procedure TCanon.SetLength(NewLen: SizeInt);
begin
  { it may also go up, as far as there is memory }
  CHECK((NewLen >= 0) and (NewLen <= System.Length(FBuffer)));
  FLen := NewLen;
end;

procedure TCanon.Grow(MinAdditional: SizeInt);
var N: SizeInt;
begin
  { twice the size each time, so that a long text is not copied again for each
    character }
  N := System.Length(FBuffer) * 2;
  if N < 64 then N := 64;
  if N < FLen + MinAdditional then N := FLen + MinAdditional;
  System.SetLength(FBuffer, N);
end;

procedure TCanon.PushBack(Ch: CHAR);
begin
  if FLen = System.Length(FBuffer) then Grow(1);
  FBuffer[FLen] := Ch;
  Inc(FLen);
end;

procedure TCanon.Append(const Str: TView);
begin
  if Str.Len <= 0 then Exit;
  if Str.Len > System.Length(FBuffer) - FLen then Grow(Str.Len);
  Move(Str.Data^, FBuffer[FLen], Str.Len * SizeOf(CHAR));
  Inc(FLen, Str.Len);
end;

procedure TCanon.Insert(Pos: SizeInt; const Str: TView);
var Rest: TText;
begin
  { a copy, since the end is written over }
  Rest := View.Substr(Pos).ToString;
  SetLength(Pos);
  Append(Str);
  Append(SV(Rest));
end;

procedure TCanon.ReserveSizeIfNeeded(EstimatedSize: SizeInt);
begin
  { a few more, for what is escaped }
  if EstimatedSize > System.Length(FBuffer) then System.SetLength(FBuffer, EstimatedSize + 8);
end;

class operator TRepl.Initialize(var A: TRepl);
begin
  FillChar(A.Sources, SizeOf(A.Sources), 0);
end;

constructor TRepl.Create(const Spec: TView; const Parsed: TParsed);
begin
  { all come from one address, so they share its text }
  Sources.Scheme := Spec;
  Sources.Username := Spec;
  Sources.Password := Spec;
  Sources.Host := Spec;
  Sources.Port := Spec;
  Sources.Path := Spec;
  Sources.Query := Spec;
  Sources.Ref := Spec;
  Components := Parsed;
end;

procedure TRepl.SetScheme(const S: TView; const Comp: TComponent);
begin
  Sources.Scheme := S;
  Components.Scheme := Comp;
end;

procedure TRepl.SetSchemeStr(const S: TView);
begin
  SetScheme(S, Component(0, S.Len));
end;

procedure TRepl.SetSchemeUnchanged;
begin
  { no Data says that nobody has set it }
  Sources.Scheme.Data := nil;
  Components.Scheme.Reset;
end;

function TRepl.MaybeScheme: TView;
begin
  Result := Components.Scheme.MaybeAsViewOn(Sources.Scheme);
end;

function TRepl.IsSchemeOverridden: Boolean;
begin
  Result := Sources.Scheme.Data <> nil;
end;

procedure TRepl.SetUsername(const S: TView; const Comp: TComponent);
begin
  Sources.Username := S;
  Components.Username := Comp;
end;

procedure TRepl.SetUsernameStr(const S: TView);
begin
  SetUsername(S, Component(0, S.Len));
end;

procedure TRepl.ClearUsername;
begin
  { a text that is empty but there, and no component: that means "take it
    away" }
  SetUsername(SV(TText('')), Component);
end;

function TRepl.MaybeUsername: TView;
begin
  Result := Components.Username.MaybeAsViewOn(Sources.Username);
end;

function TRepl.IsUsernameOverridden: Boolean;
begin
  Result := Sources.Username.Data <> nil;
end;

procedure TRepl.SetPassword(const S: TView; const Comp: TComponent);
begin
  Sources.Password := S;
  Components.Password := Comp;
end;

procedure TRepl.SetPasswordStr(const S: TView);
begin
  SetPassword(S, Component(0, S.Len));
end;

procedure TRepl.ClearPassword;
begin
  SetPassword(SV(TText('')), Component);
end;

function TRepl.MaybePassword: TView;
begin
  Result := Components.Password.MaybeAsViewOn(Sources.Password);
end;

function TRepl.IsPasswordOverridden: Boolean;
begin
  Result := Sources.Password.Data <> nil;
end;

procedure TRepl.SetHost(const S: TView; const Comp: TComponent);
begin
  Sources.Host := S;
  Components.Host := Comp;
end;

procedure TRepl.SetHostStr(const S: TView);
begin
  SetHost(S, Component(0, S.Len));
end;

procedure TRepl.ClearHost;
begin
  SetHost(SV(TText('')), Component);
end;

function TRepl.MaybeHost: TView;
begin
  Result := Components.Host.MaybeAsViewOn(Sources.Host);
end;

function TRepl.IsHostOverridden: Boolean;
begin
  Result := Sources.Host.Data <> nil;
end;

procedure TRepl.SetPort(const S: TView; const Comp: TComponent);
begin
  Sources.Port := S;
  Components.Port := Comp;
end;

procedure TRepl.SetPortStr(const S: TView);
begin
  SetPort(S, Component(0, S.Len));
end;

procedure TRepl.ClearPort;
begin
  SetPort(SV(TText('')), Component);
end;

function TRepl.MaybePort: TView;
begin
  Result := Components.Port.MaybeAsViewOn(Sources.Port);
end;

function TRepl.IsPortOverridden: Boolean;
begin
  Result := Sources.Port.Data <> nil;
end;

procedure TRepl.SetPath(const S: TView; const Comp: TComponent);
begin
  Sources.Path := S;
  Components.Path := Comp;
end;

procedure TRepl.SetPathStr(const S: TView);
begin
  SetPath(S, Component(0, S.Len));
end;

procedure TRepl.ClearPath;
begin
  SetPath(SV(TText('')), Component);
end;

function TRepl.MaybePath: TView;
begin
  Result := Components.Path.MaybeAsViewOn(Sources.Path);
end;

function TRepl.IsPathOverridden: Boolean;
begin
  Result := Sources.Path.Data <> nil;
end;

procedure TRepl.SetQuery(const S: TView; const Comp: TComponent);
begin
  Sources.Query := S;
  Components.Query := Comp;
end;

procedure TRepl.SetQueryStr(const S: TView);
begin
  SetQuery(S, Component(0, S.Len));
end;

procedure TRepl.ClearQuery;
begin
  SetQuery(SV(TText('')), Component);
end;

function TRepl.MaybeQuery: TView;
begin
  Result := Components.Query.MaybeAsViewOn(Sources.Query);
end;

function TRepl.IsQueryOverridden: Boolean;
begin
  Result := Sources.Query.Data <> nil;
end;

procedure TRepl.SetRef(const S: TView; const Comp: TComponent);
begin
  Sources.Ref := S;
  Components.Ref := Comp;
end;

procedure TRepl.SetRefStr(const S: TView);
begin
  SetRef(S, Component(0, S.Len));
end;

procedure TRepl.ClearRef;
begin
  SetRef(SV(TText('')), Component);
end;

function TRepl.MaybeRef: TView;
begin
  Result := Components.Ref.MaybeAsViewOn(Sources.Ref);
end;

function TRepl.IsRefOverridden: Boolean;
begin
  Result := Sources.Ref.Data <> nil;
end;

{ the canonicalizer of the host needs to know where the part begins in its text,
  so it gets the text too }
function TRepl.SpecUntilHostOrEmpty: TView;
begin
  if Components.Host.IsValid then Result := Sources.Host.Substr(0, Components.Host.EndPos)
  else Result := SV(TText(''));
end;

function IsDot(const Spec: TView): SizeInt;
begin
  if Spec[0] = '.' then Result := 1
  { %2e and %2E are the same as a dot, and hide .. no less }
  else if (Spec.Len >= 3) and (Spec[0] = '%') and (Spec[1] = '2') and ((Spec[2] = 'e') or (Spec[2] = 'E')) then Result := 3
  else Result := 0;
end;

function ReadUtfCharLossy(const Str: TView; var I: SizeInt; out CodePoint: UChar32): Boolean;
begin
  Result := ReadUnicodeCharacter(Str, I, CodePoint);
  if not Result then CodePoint := kUnicodeReplacementCharacter;
end;

function AppendUtf8EscapedChar(const Str: TView; var I: SizeInt; var Output: TCanonOutput): Boolean;
var C: UChar32;
begin
  { the character may have more than one unit; I goes to the last of them }
  Result := ReadUtfCharLossy(Str, I, C);
  AppendUtf8EscapedValue(C, Output);
end;

function DecodeEscaped(const Spec: TView; var I: SizeInt; out Value: Byte): Boolean;
begin
  Value := 0;
  { a % at the end, or in front of something else, is just a % }
  if (I + 3 > Spec.Len) or not IsHexDigit(Spec[I + 1]) or not IsHexDigit(Spec[I + 2]) then Exit(False);
  Value := HexDigitToInt(Spec[I + 1]) shl 4 + HexDigitToInt(Spec[I + 2]);
  { the caller steps over the last one itself }
  Inc(I, 2);
  Result := True;
end;

procedure AppendStringOfType(const Source: TView; const Allowed: TCharSet; var Output: TCanonOutput);
var I: SizeInt; C: CHAR;
begin
  I := 0;
  while I < Source.Len do
  begin
    C := Source.Data[I];
    { everything beyond ASCII is escaped in any part }
    if Ord(C) >= $80 then AppendUtf8EscapedChar(Source, I, Output)
    else if AnsiChar(Ord(C)) in Allowed then Output.PushBack(AnsiChar(Ord(C)))
    else AppendEscapedChar(Ord(C), Output);
    Inc(I);
  end;
end;

procedure AppendInvalidNarrowString(const Input: TView; var Output: TCanonOutput);
var I: SizeInt; C: CHAR;
begin
  I := 0;
  while I < Input.Len do
  begin
    C := Input.Data[I];
    if Ord(C) >= $80 then AppendUtf8EscapedChar(Input, I, Output)
    { only what would not be seen, or would end the address, is escaped }
    else if (C <= ' ') or (C = #$7F) then AppendEscapedChar(Ord(C), Output)
    else Output.PushBack(AnsiChar(Ord(C)));
    Inc(I);
  end;
end;

