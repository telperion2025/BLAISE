{ blink.dom_url - URL and URLSearchParams, and the parts of an address as links and location have them. After Chromium
  150's third_party/blink/renderer/core/url/dom_url.*, dom_url_utils.*, url_search_params.* and
  platform/network/form_data_encoder.*. Copyright 2011-2012 Google Inc., Motorola Mobility Inc., The Chromium Authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.dom_url;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.script_wrappable;

type
  TUrlPart = (kProtocol, kUsername, kPassword, kHost, kHostname, kPort, kPathname, kSearch, kHash, kOrigin);

  TNameValue = record
    Name, Value: UnicodeString;
  end;
  TNameValues = array of TNameValue;

  TDOMURL = class;

  TURLSearchParams = class(TScriptWrappable)
  private
    procedure Changed;
  public
    Items: TNameValues;
    { which has these behind its ?, or nil }
    Owner: TDOMURL;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TDOMURL = class(TScriptWrappable)
  public
    Url: TGURL;
    Params: TURLSearchParams;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

function UrlPartText(const Url: TGURL; Part: TUrlPart): UnicodeString;
{ False if it is not changed }
function SetUrlPart(const Url: TGURL; Part: TUrlPart; const Text: UnicodeString; out Changed: TGURL): Boolean;
{ application/x-www-form-urlencoded }
function ParseForm(const Text: UnicodeString): TNameValues;
function FormText(const Items: TNameValues; const Charset: string = 'UTF-8'): RawByteString;
function EncodeFormPart(const S: RawByteString): RawByteString;
procedure RegisterUrls;

implementation

uses
  url.url_canon, url.origin, blink.text_encoding, base.strings.string_view, v8.objects, blink.idl, blink.v8_binding;

function Wide(const S: RawByteString): UnicodeString; inline;
begin
  Result := UTF8Decode(S);
end;

function UrlPartText(const Url: TGURL; Part: TUrlPart): UnicodeString;
begin
  Result := '';
  if not Url.IsValid then
  begin
    if Part = TUrlPart.kProtocol then
      Result := ':';
    Exit;
  end;
  case Part of
    TUrlPart.kProtocol: Result := Wide(Url.Scheme) + ':';
    TUrlPart.kUsername: Result := Wide(Url.Username);
    TUrlPart.kPassword: Result := Wide(Url.Password);
    TUrlPart.kHost:
      if Url.HasPort then
        Result := Wide(Url.Host + ':' + Url.Port)
      else
        Result := Wide(Url.Host);
    TUrlPart.kHostname: Result := Wide(Url.Host);
    TUrlPart.kPort: Result := Wide(Url.Port);
    TUrlPart.kPathname: Result := Wide(Url.Path);
    TUrlPart.kSearch:
      if Url.Query <> '' then
        Result := '?' + Wide(Url.Query);
    TUrlPart.kHash:
      if Url.Ref <> '' then
        Result := '#' + Wide(Url.Ref);
    TUrlPart.kOrigin: Result := UnicodeString(TOrigin.Create_(Url).Serialize);
  end;
end;

function IsSpecial(const Scheme: UnicodeString): Boolean;
begin
  Result := (Scheme = 'http') or (Scheme = 'https') or (Scheme = 'ws') or (Scheme = 'wss') or (Scheme = 'ftp') or
    (Scheme = 'file');
end;

function SetUrlPart(const Url: TGURL; Part: TUrlPart; const Text: UnicodeString; out Changed: TGURL): Boolean;
var
  S, Port: UnicodeString;
  Repl: TReplacementsW;
  Ch: WideChar;
  I, Depth: LongInt;
  HasPort, IsStandard: Boolean;
begin
  Changed := Url;
  Result := False;
  if not Url.IsValid then
    Exit;
  S := '';
  for Ch in Text do
    if not (Ch in [#9, #10, #13]) then
      S := S + Ch;
  IsStandard := IsSpecial(Wide(Url.Scheme));
  case Part of
    TUrlPart.kProtocol:
      begin
        I := Pos(':', S);
        if I > 0 then
          SetLength(S, I - 1);
        S := UnicodeString(LowerCase(AnsiString(S)));
        if (S = '') or not (S[1] in ['a'..'z']) then
          Exit;
        for Ch in S do
          if not (Ch in ['a'..'z', '0'..'9', '+', '-', '.']) then
            Exit;
        if (IsSpecial(S) <> IsStandard) or ((S = 'file') and (Url.HasUsername or Url.HasPassword or Url.HasPort)) or
          (Url.SchemeIsFile and not Url.HasHost) then
        begin
          { it stays, without an error }
          Result := True;
          Exit;
        end;
        Repl.SetSchemeStr(SV(S));
      end;
    TUrlPart.kUsername, TUrlPart.kPassword:
      begin
        if not Url.HasHost or Url.SchemeIsFile then
          Exit;
        if Part = TUrlPart.kUsername then
          Repl.SetUsernameStr(SV(S))
        else
          Repl.SetPasswordStr(SV(S));
      end;
    TUrlPart.kHost, TUrlPart.kHostname:
      begin
        if not Url.IsStandard and not Url.HasHost and (Copy(Url.Path, 1, 1) <> '/') then
          Exit;
        { up to where the host ends }
        Depth := 0;
        HasPort := False;
        Port := '';
        for I := 1 to Length(S) do
        begin
          if S[I] = '[' then
            Inc(Depth)
          else if S[I] = ']' then
            Dec(Depth)
          else if (S[I] in ['/', '?', '#']) or ((S[I] = '\') and IsStandard) then
          begin
            SetLength(S, I - 1);
            Break;
          end
          else if (S[I] = ':') and (Depth = 0) then
          begin
            if (Part = TUrlPart.kHostname) or (I = 1) then
              Exit;
            Port := Copy(S, I + 1, MaxInt);
            SetLength(S, I - 1);
            HasPort := True;
            Break;
          end;
        end;
        if S = '' then
          if IsStandard and not Url.SchemeIsFile or HasPort or Url.HasPort or Url.HasUsername or Url.HasPassword then
            Exit;
        Repl.SetHostStr(SV(S));
        I := 1;
        while (I <= Length(Port)) and (Port[I] in ['0'..'9']) do
          Inc(I);
        SetLength(Port, I - 1);
        if (Port <> '') and (Length(Port) < 6) and not Url.SchemeIsFile then
          Repl.SetPortStr(SV(Port));
      end;
    TUrlPart.kPort:
      begin
        if not Url.HasHost or Url.SchemeIsFile then
          Exit;
        if S = '' then
          Repl.ClearPort
        else
        begin
          I := 1;
          while (I <= Length(S)) and (S[I] in ['0'..'9']) do
            Inc(I);
          SetLength(S, I - 1);
          if S = '' then
            Exit;
          Repl.SetPortStr(SV(S));
        end;
      end;
    TUrlPart.kPathname:
      begin
        if not Url.IsStandard and (Copy(Url.Path, 1, 1) <> '/') and not (Url.HasHost and (Url.Path = '')) then
          Exit;
        if (S = '') or not ((S[1] = '/') or ((S[1] = '\') and IsStandard)) then
          if IsStandard or (S <> '') then
            S := '/' + S;
        Repl.SetPathStr(SV(S));
      end;
    TUrlPart.kSearch:
      begin
        if Copy(S, 1, 1) = '?' then
          Delete(S, 1, 1);
        if (S = '') and (Text = '') then
          Repl.ClearQuery
        else
          Repl.SetQueryStr(SV(S));
      end;
    TUrlPart.kHash:
      begin
        if Copy(S, 1, 1) = '#' then
          Delete(S, 1, 1);
        if (S = '') and (Text = '') then
          Repl.ClearRef
        else
          Repl.SetRefStr(SV(S));
      end;
  else
    Exit;
  end;
  Changed := Url.ReplaceComponents(Repl);
  Result := Changed.IsValid;
  if not Result then
    Changed := Url;
end;

{ --- lists of names and values --- }

function DecodeFormPart(const S: RawByteString): UnicodeString;
var
  T: RawByteString;
  I, Code: LongInt;
begin
  T := '';
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] = '+' then
      T := T + ' '
    else if (S[I] = '%') and (I + 2 <= Length(S)) and (S[I + 1] in ['0'..'9', 'a'..'f', 'A'..'F']) and
      (S[I + 2] in ['0'..'9', 'a'..'f', 'A'..'F']) then
    begin
      Val('$' + Copy(S, I + 1, 2), Code);
      T := T + AnsiChar(Code);
      Inc(I, 2);
    end
    else
      T := T + S[I];
    Inc(I);
  end;
  Result := UTF8Decode(T);
end;

function ParseForm(const Text: UnicodeString): TNameValues;
var
  S, Part: RawByteString;
  First, I, Equal_, N: LongInt;
begin
  Result := nil;
  S := UTF8Encode(Text);
  First := 1;
  N := 0;
  while First <= Length(S) do
  begin
    I := First;
    while (I <= Length(S)) and (S[I] <> '&') do
      Inc(I);
    Part := Copy(S, First, I - First);
    First := I + 1;
    if Part = '' then
      Continue;
    if N = Length(Result) then
      SetLength(Result, 2 * N + 8);
    Equal_ := Pos('=', Part);
    if Equal_ = 0 then
    begin
      Result[N].Name := DecodeFormPart(Part);
      Result[N].Value := '';
    end
    else
    begin
      Result[N].Name := DecodeFormPart(Copy(Part, 1, Equal_ - 1));
      Result[N].Value := DecodeFormPart(Copy(Part, Equal_ + 1, MaxInt));
    end;
    Inc(N);
  end;
  SetLength(Result, N);
end;

function EncodeFormPart(const S: RawByteString): RawByteString;
const
  kHex: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  Ch: AnsiChar;
begin
  Result := '';
  for Ch in S do
    if Ch in ['a'..'z', 'A'..'Z', '0'..'9', '*', '-', '.', '_'] then
      Result := Result + Ch
    else if Ch = ' ' then
      Result := Result + '+'
    else
      Result := Result + '%' + kHex[Ord(Ch) shr 4] + kHex[Ord(Ch) and 15];
end;

function FormText(const Items: TNameValues; const Charset: string): RawByteString;
var
  P: TNameValue;
  Encoding: TTextEncoding;
begin
  Encoding := TTextEncoding.Create(Charset);
  Result := '';
  for P in Items do
  begin
    if Result <> '' then
      Result := Result + '&';
    Result := Result + EncodeFormPart(Encoding.Encode(P.Name)) + '=' + EncodeFormPart(Encoding.Encode(P.Value));
  end;
end;

procedure TURLSearchParams.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Owner);
end;

function TURLSearchParams.IdlInterface: LongInt;
begin
  Result := iURLSearchParams;
end;

procedure TURLSearchParams.Changed;
var
  Url: TGURL;
begin
  if Owner = nil then
    Exit;
  SetUrlPart(Owner.Url, TUrlPart.kSearch, Wide(FormText(Items)), Url);
  Owner.Url := Url;
end;

procedure TDOMURL.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Params);
end;

function TDOMURL.IdlInterface: LongInt;
begin
  Result := iURL;
end;

procedure ReadParams(U: TDOMURL);
begin
  if U.Params <> nil then
    U.Params.Items := ParseForm(Wide(U.Url.Query));
end;

function MakeUrl(C: TCall; out Url: TGURL): Boolean;
var
  Base: TGURL;
begin
  if C.Has(1) then
  begin
    Base := GURL(C.Text(1));
    if not Base.IsValid then
    begin
      Url := Base;
      Exit(False);
    end;
    Url := Base.Resolve(SV(C.Text(0)));
  end
  else
    Url := GURL(C.Text(0));
  Result := Url.IsValid;
end;

function NewUrlObject(const Url: TGURL): TDOMURL;
begin
  Result := TDOMURL.Create;
  Result.Url := Url;
  Result.Params := TURLSearchParams.Create;
  Result.Params.Owner := Result;
  ReadParams(Result);
end;

procedure NewUrl(C: TCall);
var
  Url: TGURL;
begin
  if MakeUrl(C, Url) then
    C.Return(NewUrlObject(Url))
  else if C.Has(1) and not GURL(C.Text(1)).IsValid then
    C.ThrowType('Failed to construct ''URL'': Invalid base URL')
  else
    C.ThrowType('Failed to construct ''URL'': Invalid URL');
end;

procedure CanParse(C: TCall);
var
  Url: TGURL;
begin
  C.ReturnFlag(MakeUrl(C, Url));
end;

procedure ParseUrl_(C: TCall);
var
  Url: TGURL;
begin
  if MakeUrl(C, Url) then
    C.Return(NewUrlObject(Url))
  else
    C.ReturnNull;
end;

procedure GetHref(C: TCall); begin C.ReturnText(Wide(TDOMURL(C.This).Url.Spec)); end;

procedure SetHref(C: TCall);
var
  Url: TGURL;
begin
  Url := GURL(C.Text(0));
  if not Url.IsValid then
  begin
    C.ThrowType('Failed to set the ''href'' property on ''URL'': Invalid URL');
    Exit;
  end;
  TDOMURL(C.This).Url := Url;
  ReadParams(TDOMURL(C.This));
end;

function PartOfMember(C: TCall): TUrlPart;
const
  kNames: array[TUrlPart] of AnsiString = ('protocol', 'username', 'password', 'host', 'hostname', 'port', 'pathname',
    'search', 'hash', 'origin');
begin
  for Result := Low(TUrlPart) to High(TUrlPart) do
    if kNames[Result] = C.Member.Name then
      Exit;
end;

procedure GetPart(C: TCall); begin C.ReturnText(UrlPartText(TDOMURL(C.This).Url, PartOfMember(C))); end;

procedure SetPart(C: TCall);
var
  Url: TGURL;
begin
  if not SetUrlPart(TDOMURL(C.This).Url, PartOfMember(C), C.Text(0), Url) then
    Exit;
  TDOMURL(C.This).Url := Url;
  if PartOfMember(C) = TUrlPart.kSearch then
    ReadParams(TDOMURL(C.This));
end;

procedure GetParams(C: TCall); begin C.Return(TDOMURL(C.This).Params); end;

{ --- URLSearchParams --- }

function ParamsOf(C: TCall): TURLSearchParams; inline;
begin
  Result := TURLSearchParams(C.This);
end;

procedure AddPair(P: TURLSearchParams; const Name, Value: UnicodeString);
begin
  SetLength(P.Items, Length(P.Items) + 1);
  P.Items[High(P.Items)].Name := Name;
  P.Items[High(P.Items)].Value := Value;
end;

procedure NewParams(C: TCall);
var
  P: TURLSearchParams;
  A: PIdlValue;
  I: LongInt;
  S: UnicodeString;
begin
  P := TURLSearchParams.Create;
  if C.Has(0) then
  begin
    A := C.Args[0];
    case A.Kind of
      TIdlKind.kSequence:
        for I := 0 to High(A.Items) do
        begin
          if Length(A.Items[I].Items) <> 2 then
          begin
            C.ThrowType('Failed to construct ''URLSearchParams'': Sequence initializer must only contain pair ' +
              'elements');
            Exit;
          end;
          AddPair(P, A.Items[I].Items[0].Text, A.Items[I].Items[1].Text);
        end;
      TIdlKind.kRecord:
        for I := 0 to High(A.Items) div 2 do
          AddPair(P, A.Items[2 * I].Text, A.Items[2 * I + 1].Text);
    else
      S := A.Text;
      if Copy(S, 1, 1) = '?' then
        Delete(S, 1, 1);
      P.Items := ParseForm(S);
    end;
  end;
  C.Return(P);
end;

procedure ParamsSize(C: TCall); begin C.ReturnInt(Length(ParamsOf(C).Items)); end;

procedure ParamsAppend(C: TCall);
begin
  AddPair(ParamsOf(C), C.Text(0), C.Text(1));
  ParamsOf(C).Changed;
end;

procedure ParamsDelete(C: TCall);
var
  P: TURLSearchParams;
  I: LongInt;
begin
  P := ParamsOf(C);
  for I := High(P.Items) downto 0 do
    if (P.Items[I].Name = C.Text(0)) and (not C.Has(1) or (P.Items[I].Value = C.Text(1))) then
      Delete(P.Items, I, 1);
  P.Changed;
end;

procedure ParamsGet(C: TCall);
var
  P: TNameValue;
begin
  for P in ParamsOf(C).Items do
    if P.Name = C.Text(0) then
    begin
      C.ReturnText(P.Value);
      Exit;
    end;
  C.ReturnNull;
end;

procedure ParamsGetAll(C: TCall);
var
  P: TNameValue;
  List: TNameArray;
begin
  List := nil;
  for P in ParamsOf(C).Items do
    if P.Name = C.Text(0) then
      Insert(P.Value, List, Length(List));
  C.ReturnTexts(List);
end;

procedure ParamsHas(C: TCall);
var
  P: TNameValue;
begin
  for P in ParamsOf(C).Items do
    if (P.Name = C.Text(0)) and (not C.Has(1) or (P.Value = C.Text(1))) then
    begin
      C.ReturnFlag(True);
      Exit;
    end;
  C.ReturnFlag(False);
end;

procedure ParamsSet(C: TCall);
var
  P: TURLSearchParams;
  I, First: LongInt;
begin
  P := ParamsOf(C);
  First := -1;
  for I := High(P.Items) downto 0 do
    if P.Items[I].Name = C.Text(0) then
    begin
      if First >= 0 then
        Delete(P.Items, First, 1);
      First := I;
    end;
  if First >= 0 then
    P.Items[First].Value := C.Text(1)
  else
    AddPair(P, C.Text(0), C.Text(1));
  P.Changed;
end;

procedure ParamsSort(C: TCall);
var
  P: TURLSearchParams;
  I, J: LongInt;
  T: TNameValue;

  { by the units of UTF-16 }
  function IsAfter(const A, B: UnicodeString): Boolean;
  var
    K: LongInt;
  begin
    for K := 1 to Length(A) do
    begin
      if K > Length(B) then
        Exit(True);
      if A[K] <> B[K] then
        Exit(A[K] > B[K]);
    end;
    Result := False;
  end;

begin
  P := ParamsOf(C);
  for I := 1 to High(P.Items) do
  begin
    T := P.Items[I];
    J := I;
    while (J > 0) and IsAfter(P.Items[J - 1].Name, T.Name) do
    begin
      P.Items[J] := P.Items[J - 1];
      Dec(J);
    end;
    P.Items[J] := T;
  end;
  P.Changed;
end;

procedure ParamsText(C: TCall); begin C.ReturnText(Wide(FormText(ParamsOf(C).Items))); end;

function ParamsPair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
var
  P: TURLSearchParams;
begin
  P := TURLSearchParams(Obj);
  Result := Index < Length(P.Items);
  if not Result then
    Exit;
  Key := NewText(P.Items[Index].Name);
  Value := NewText(P.Items[Index].Value);
end;

procedure RegisterUrls;
var
  S: PSpecialHandlers;
begin
  Method(URL_constructor, NewUrl);
  Method(URL_canParse, CanParse);
  Method(URL_parse, ParseUrl_);
  Attribute(URL_href, GetHref, SetHref);
  Method(URL_toJSON, GetHref);
  Getter(URL_origin, GetPart);
  Attribute(URL_protocol, GetPart, SetPart);
  Attribute(URL_username, GetPart, SetPart);
  Attribute(URL_password, GetPart, SetPart);
  Attribute(URL_host, GetPart, SetPart);
  Attribute(URL_hostname, GetPart, SetPart);
  Attribute(URL_port, GetPart, SetPart);
  Attribute(URL_pathname, GetPart, SetPart);
  Attribute(URL_search, GetPart, SetPart);
  Attribute(URL_hash, GetPart, SetPart);
  Getter(URL_searchParams, GetParams);
  Method(URLSearchParams_constructor, NewParams);
  Getter(URLSearchParams_size, ParamsSize);
  Method(URLSearchParams_append, ParamsAppend);
  Method(URLSearchParams_delete, ParamsDelete);
  Method(URLSearchParams_get, ParamsGet);
  Method(URLSearchParams_getAll, ParamsGetAll);
  Method(URLSearchParams_has, ParamsHas);
  Method(URLSearchParams_set, ParamsSet);
  Method(URLSearchParams_sort, ParamsSort);
  Method(URLSearchParams_toString, ParamsText);
  S := SpecialHandlers(iURLSearchParams);
  S.Pair := ParamsPair;
end;

end.
