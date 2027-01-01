{ blink.fetch_headers - Headers: the names and values that go with a request or an answer. After
  core/fetch/headers.cc, fetch_header_list.cc and headers.idl of Blink, Chromium 150.0.7871.323. Copyright 2014 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.fetch_headers;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.fetcher, blink.script_wrappable, blink.v8_binding;

type
  { Who may change them, and what. kRequest: not those that belong to the browser. kRequestNoCors: only a few harmless
    ones. kResponse: not cookies. kImmutable: nothing. }
  THeadersGuard = (kNone, kRequest, kRequestNoCors, kResponse, kImmutable);

  { The list, in the order in which it was made. Names are compared without regard to capitals. }
  TFetchHeaders = class(TScriptWrappable)
  public
    List: THeaders;
    Guard: THeadersGuard;
    function IdlInterface: LongInt; override;
    { those that Init has, of the type HeadersInit. False after an error }
    function Fill(C: TCall; const Init: TIdlValue): Boolean;
    { False after an error }
    function Append(C: TCall; const Name, Value: RawByteString): Boolean;
    function Has(const Name: RawByteString): Boolean;
    procedure Remove(const Name: RawByteString);
    procedure Set_(const Name, Value: RawByteString);
    { small letters, in order, each name once but for set-cookie }
    function Sorted: THeaders;
  end;

{ the letters that a header or a method may be made of }
function IsToken(const S: RawByteString): Boolean;
{ neither the end of a line nor a zero }
function IsHeaderValue(const S: RawByteString): Boolean;
{ those that a page may not set }
function IsForbiddenRequestHeader(const Name, Value: RawByteString): Boolean;
{ These could be used to look at what the browser sends, or to get around it. }
function IsForbiddenMethod(const Method: RawByteString): Boolean;
{ without spaces at both ends }
function NormalizedValue(const S: RawByteString): RawByteString;
{ as a script sees bytes, and the other way round }
function Widened(const S: RawByteString): UnicodeString;
function Narrowed(const S: UnicodeString): RawByteString;
procedure RegisterHeaders;

implementation

uses
  SysUtils, blink.idl, v8.objects;

function IsToken(const S: RawByteString): Boolean;
var
  C: AnsiChar;
begin
  for C in S do
    if not (C in ['!', '#', '$', '%', '&', '''', '*', '+', '-', '.', '^', '_', '`', '|', '~', '0'..'9', 'A'..'Z',
      'a'..'z']) then
      Exit(False);
  Result := S <> '';
end;

function IsHeaderValue(const S: RawByteString): Boolean;
var
  C: AnsiChar;
begin
  for C in S do
    if C in [#0, #10, #13] then
      Exit(False);
  Result := True;
end;

function IsForbiddenMethod(const Method: RawByteString): Boolean;
begin
  Result := SameText(Method, 'CONNECT') or SameText(Method, 'TRACE') or SameText(Method, 'TRACK');
end;

{ Those that a page may not set, because a server trusts that the browser has written them. }
function IsForbiddenRequestHeader(const Name, Value: RawByteString): Boolean;
const
  kNames: array[0..20] of RawByteString = ('accept-charset', 'accept-encoding', 'access-control-request-headers',
    'access-control-request-method', 'connection', 'content-length', 'cookie', 'cookie2', 'date', 'dnt', 'expect',
    'host', 'keep-alive', 'origin', 'referer', 'set-cookie', 'te', 'trailer', 'transfer-encoding', 'upgrade', 'via');
var
  Key, Rest: RawByteString;
  I: LongInt;
begin
  Key := LowerCase(Name);
  for I := 0 to High(kNames) do
    if kNames[I] = Key then
      Exit(True);
  if (Copy(Key, 1, 6) = 'proxy-') or (Copy(Key, 1, 4) = 'sec-') then
    Exit(True);
  Result := False;
  { Some servers take the method from here, so a page may not name one that is forbidden. }
  if (Key = 'x-http-method') or (Key = 'x-http-method-override') or (Key = 'x-method-override') then
  begin
    Rest := Value + ',';
    repeat
      I := Pos(',', Rest);
      if IsForbiddenMethod(Trim(Copy(Rest, 1, I - 1))) then
        Exit(True);
      Delete(Rest, 1, I);
    until Rest = '';
  end;
end;

{ Spaces and ends of lines at both ends do not count. }
function NormalizedValue(const S: RawByteString): RawByteString;
var
  First, Last: SizeInt;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and (S[First] in [#9, #10, #13, ' ']) do
    Inc(First);
  while (Last >= First) and (S[Last] in [#9, #10, #13, ' ']) do
    Dec(Last);
  Result := Copy(S, First, Last - First + 1);
end;

{ Each byte becomes a character of its own. This is how JavaScript sees bytes. }
function Widened(const S: RawByteString): UnicodeString;
var
  I: SizeInt;
begin
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := WideChar(Ord(S[I]));
end;

{ And back. The bindings have made sure that there is nothing beyond 255. }
function Narrowed(const S: UnicodeString): RawByteString;
var
  I: SizeInt;
begin
  SetLength(Result, Length(S));
  for I := 1 to Length(S) do
    Result[I] := AnsiChar(Ord(S[I]) and 255);
end;

{ --- TFetchHeaders --- }

function TFetchHeaders.IdlInterface: LongInt;
begin
  Result := iHeaders;
end;

{ may this one be changed? Silent: nothing happens, and nobody is told }
function MayChange(H: TFetchHeaders; C: TCall; const Name, Value: RawByteString; out IsSilent: Boolean): Boolean;
begin
  IsSilent := False;
  Result := False;
  { What is wrong altogether throws. What a page may not set is passed over in silence, as the standard wants it. }
  if not IsToken(Name) then
    C.ThrowType('Invalid name')
  else if not IsHeaderValue(Value) then
    C.ThrowType('Invalid value')
  else if H.Guard = THeadersGuard.kImmutable then
    C.ThrowType('Headers are immutable')
  else
  begin
    IsSilent := (H.Guard in [THeadersGuard.kRequest, THeadersGuard.kRequestNoCors]) and
      IsForbiddenRequestHeader(Name, Value) or (H.Guard = THeadersGuard.kResponse) and
      (SameText(Name, 'set-cookie') or SameText(Name, 'set-cookie2'));
    Result := not IsSilent;
  end;
end;

{ Those that a form could send as well, so they do no harm to a site that has not been asked. }
function IsNoCorsSafelisted(const Name, Value: RawByteString): Boolean;
begin
  Result := (SameText(Name, 'accept') or SameText(Name, 'accept-language') or SameText(Name, 'content-language') or
    SameText(Name, 'content-type')) and IsSafelistedHeader(Name, Value);
end;

{ Adds a value behind those that are there. }
function TFetchHeaders.Append(C: TCall; const Name, Value: RawByteString): Boolean;
var
  Clean, Before: RawByteString;
  IsSilent: Boolean;
begin
  Clean := NormalizedValue(Value);
  if not MayChange(Self, C, Name, Clean, IsSilent) then
    Exit(IsSilent);
  Result := True;
  { All values together have to be harmless. }
  if Guard = THeadersGuard.kRequestNoCors then
  begin
    if FindHeader(List, Name, Before) then
      Before := Before + ', ' + Clean
    else
      Before := Clean;
    if not IsNoCorsSafelisted(Name, Before) then
      Exit;
  end;
  AddHeader(List, Name, Clean);
end;

{ From an object with names and values, or from a list of pairs. }
function TFetchHeaders.Fill(C: TCall; const Init: TIdlValue): Boolean;
var
  I: LongInt;
begin
  Result := True;
  if not Init.IsThere then
    Exit;
  for I := 0 to High(Init.Items) do
  begin
    if Init.Kind = TIdlKind.kRecord then
    begin
      { keys and values take turns }
      if not Odd(I) then
        Result := Append(C, Narrowed(Init.Items[I].Text), Narrowed(Init.Items[I + 1].Text));
    end
    else if Length(Init.Items[I].Items) <> 2 then
    begin
      C.ThrowType('Invalid value');
      Result := False;
    end
    else
      Result := Append(C, Narrowed(Init.Items[I].Items[0].Text), Narrowed(Init.Items[I].Items[1].Text));
    if not Result then
      Exit;
  end;
end;

function TFetchHeaders.Has(const Name: RawByteString): Boolean;
var
  Value: RawByteString;
begin
  Result := FindHeader(List, Name, Value);
end;

{ All of this name. }
procedure TFetchHeaders.Remove(const Name: RawByteString);
var
  I: SizeInt;
begin
  for I := High(List) downto 0 do
    if SameText(List[I].Name, Name) then
      Delete(List, I, 1);
end;

{ Puts the value in the place of the first one, and takes away the others. }
procedure TFetchHeaders.Set_(const Name, Value: RawByteString);
var
  I, First: SizeInt;
begin
  First := -1;
  for I := High(List) downto 0 do
    if SameText(List[I].Name, Name) then
    begin
      if First >= 0 then
        Delete(List, First, 1);
      First := I;
    end;
  if First < 0 then
    AddHeader(List, Name, Value)
  else
    List[First].Value := Value;
end;

{ What a script sees when it goes through them: small letters, in order, and all values of a name as one. Only cookies
  stay apart, as a comma can be within them. }
function TFetchHeaders.Sorted: THeaders;
var
  H, Item: THeader;
  Place: SizeInt;
  I: LongInt;
  Value: RawByteString;
begin
  Result := nil;
  for I := 0 to High(List) do
  begin
    H := List[I];
    Item.Name := LowerCase(H.Name);
    Item.Value := H.Value;
    Place := 0;
    while (Place < Length(Result)) and (Result[Place].Name < Item.Name) do
      Inc(Place);
    if Item.Name <> 'set-cookie' then
    begin
      { It came with the first one of this name. }
      if (Place < Length(Result)) and (Result[Place].Name = Item.Name) then
        Continue;
      FindHeader(List, Item.Name, Value);
      Item.Value := Value;
    end
    else
      while (Place < Length(Result)) and (Result[Place].Name = Item.Name) do
        Inc(Place);
    Insert(Item, Result, Place);
  end;
end;

{ --- for scripts --- }

function This(C: TCall): TFetchHeaders; inline;
begin
  Result := TFetchHeaders(C.This);
end;

{ new Headers(init). }
procedure NewHeaders(C: TCall);
var
  H: TFetchHeaders;
begin
  H := TFetchHeaders.Create;
  if C.Has(0) and not H.Fill(C, C.Args[0]^) then
    Exit;
  C.Return(H);
end;

{ append(name, value). }
procedure HeadersAppend(C: TCall);
begin
  This(C).Append(C, Narrowed(C.Text(0)), Narrowed(C.Text(1)));
end;

{ delete(name). }
procedure HeadersDelete(C: TCall);
var
  Name: RawByteString;
  IsSilent: Boolean;
begin
  Name := Narrowed(C.Text(0));
  if not MayChange(This(C), C, Name, '', IsSilent) then
    Exit;
  if (This(C).Guard = THeadersGuard.kRequestNoCors) and not IsNoCorsSafelisted(Name, '') and
    not SameText(Name, 'content-type') and not SameText(Name, 'range') then
    Exit;
  This(C).Remove(Name);
end;

{ set(name, value). }
procedure HeadersSet(C: TCall);
var
  Name, Value: RawByteString;
  IsSilent: Boolean;
begin
  Name := Narrowed(C.Text(0));
  Value := NormalizedValue(Narrowed(C.Text(1)));
  if not MayChange(This(C), C, Name, Value, IsSilent) then
    Exit;
  if (This(C).Guard = THeadersGuard.kRequestNoCors) and not IsNoCorsSafelisted(Name, Value) then
    Exit;
  This(C).Set_(Name, Value);
end;

{ get(name): all values with commas between them, or null. }
procedure HeadersGet(C: TCall);
var
  Value: RawByteString;
begin
  if not IsToken(Narrowed(C.Text(0))) then
    C.ThrowType('Invalid name')
  else if FindHeader(This(C).List, Narrowed(C.Text(0)), Value) then
    C.ReturnText(Widened(Value))
  else
    C.ReturnNull;
end;

{ has(name). }
procedure HeadersHas(C: TCall);
begin
  if not IsToken(Narrowed(C.Text(0))) then
    C.ThrowType('Invalid name')
  else
    C.ReturnFlag(This(C).Has(Narrowed(C.Text(0))));
end;

{ getSetCookie(): each cookie by itself. }
procedure HeadersCookies(C: TCall);
var
  H: THeader;
  Texts: array of UnicodeString;
begin
  Texts := nil;
  for H in This(C).List do
    if SameText(H.Name, 'set-cookie') then
      Insert(Widened(H.Value), Texts, Length(Texts));
  C.ReturnTexts(Texts);
end;

{ One step of going through them. The list is made anew for each, as the script may change it on the way. }
function HeadersPair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
var
  List: THeaders;
begin
  List := TFetchHeaders(Obj).Sorted;
  Result := Index < Length(List);
  if not Result then
    Exit;
  Key := NewText(Widened(List[Index].Name));
  Value := NewText(Widened(List[Index].Value));
end;

procedure RegisterHeaders;
begin
  Method(Headers_constructor, NewHeaders);
  Method(Headers_append, HeadersAppend);
  Method(Headers_delete, HeadersDelete);
  Method(Headers_set, HeadersSet);
  Method(Headers_get, HeadersGet);
  Method(Headers_has, HeadersHas);
  Method(Headers_getSetCookie, HeadersCookies);
  SpecialHandlers(iHeaders).Pair := HeadersPair;
end;

end.
