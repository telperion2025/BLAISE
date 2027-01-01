{ blink.fetch_request - Request: what is asked for, and how. After core/fetch/request.cc, fetch_request_data.cc and
  request.idl of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.
  What is different here: cache, integrity, keepalive and priority are kept, but nobody looks at them. }
unit blink.fetch_request;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, v8.objects, blink.event, blink.fetch_body, blink.fetcher, blink.heap, blink.v8_binding;

type
  { What a script sees as a Request. TFetchRequest is the record that goes to the network. }
  TFetchRequestObject = class(TFetchBody)
  public
    Method: RawByteString;
    Url: TGURL;
    { 'client', 'no-referrer' or an address }
    Referrer: UnicodeString;
    { words of the interface }
    ReferrerPolicy, Mode, Credentials, Cache, Redirect, Integrity: UnicodeString;
    KeepAlive: Boolean;
    Signal: TAbortSignal;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

{ Makes one of what fetch() and new Request() get: a request or an address, and settings, which may be nil. nil after an
  error. }
function MakeRequest(C: TCall; const Input: TIdlValue; Init: PIdlValue): TFetchRequestObject;
{ The same as the network wants it. }
function RequestToSend(R: TFetchRequestObject; Realm: TRealm): TFetchRequest;
procedure RegisterRequests;

implementation

uses
  SysUtils, base.strings.string_view, v8.roots, blink.body_stream_buffer, blink.fetch_headers, blink.idl,
  blink.local_frame, blink.readable_stream,
  blink.reflection, blink.script_wrappable;

function TFetchRequestObject.IdlInterface: LongInt;
begin
  Result := iRequest;
end;

procedure TFetchRequestObject.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Signal);
end;

{ The usual methods are written with capitals, whatever the script says. Others stay as they are. }
function NormalizedMethod(const Method: RawByteString): RawByteString;
const
  kKnown: array[0..5] of RawByteString = ('DELETE', 'GET', 'HEAD', 'OPTIONS', 'POST', 'PUT');
var
  M: RawByteString;
begin
  for M in kKnown do
    if SameText(M, Method) then
      Exit(M);
  Result := Method;
end;

function MakeRequest(C: TCall; const Input: TIdlValue; Init: PIdlValue): TFetchRequestObject;
var
  R, Source: TFetchRequestObject;
  W: TDOMWindow;
  F: PIdlValue;
  Data, MimeType, Method: RawByteString;
  Stream: TReadableStream;
  Before: THeaders;
  H: THeader;
  Follows: TAbortSignal;
  HasInit: Boolean;
  Address: TGURL;

  { Reads a word of the settings. False, and Text stays as it is, if it is not there. }
  function Setting(Name: PAnsiChar; var Text: UnicodeString): Boolean;
  begin
    F := nil;
    if Init <> nil then
      F := Init.Field(Name);
    Result := (F <> nil) and F.IsThere;
    if not Result then
      Exit;
    Text := F.Text;
    HasInit := True;
  end;

  function There(Name: PAnsiChar): Boolean;
  begin
    Result := (Init <> nil) and (Init.Field(Name) <> nil) and Init.Field(Name).IsThere;
  end;

  { Throws, and gives what is to be returned then. }
  function Fail(const Message: UnicodeString): TFetchRequestObject;
  begin
    C.ThrowType(Message);
    Result := nil;
  end;

begin
  { First where it comes from: another request with all that it has, or an address with the usual settings. }
  R := TFetchRequestObject.Create;
  W := WindowOfRealm(C.Realm);
  HasInit := False;
  Source := nil;
  Follows := nil;
  R.Headers := TFetchHeaders.Create;
  R.Headers.Guard := THeadersGuard.kRequest;
  if Input.Kind = TIdlKind.kInterface then
  begin
    Source := TFetchRequestObject(Input.Obj);
    R.Method := Source.Method;
    R.Url := Source.Url;
    R.Referrer := Source.Referrer;
    R.ReferrerPolicy := Source.ReferrerPolicy;
    R.Mode := Source.Mode;
    R.Credentials := Source.Credentials;
    R.Cache := Source.Cache;
    R.Redirect := Source.Redirect;
    R.Integrity := Source.Integrity;
    R.KeepAlive := Source.KeepAlive;
    Follows := Source.Signal;
  end
  else
  begin
    R.Method := 'GET';
    R.Url := CompleteUrlUtf8(W.Document, Input.Text);
    if not R.Url.IsValid then
      Exit(Fail('Failed to parse URL from ' + Input.Text));
    if R.Url.HasUsername or R.Url.HasPassword then
      Exit(Fail('Request cannot be constructed from a URL that includes credentials: ' + Input.Text));
    R.Referrer := 'client';
    R.ReferrerPolicy := '';
    R.Mode := 'cors';
    R.Credentials := 'same-origin';
    R.Cache := 'default';
    R.Redirect := 'follow';
  end;
  { Only the browser itself goes to pages. }
  if (R.Mode = 'navigate') then
    R.Mode := 'same-origin';
  { Then the settings, one after the other. A page may only name itself or nothing as the one that asks. }
  if Setting('referrer', R.Referrer) then
    if R.Referrer = '' then
      R.Referrer := 'no-referrer'
    else
    begin
      Address := CompleteUrlUtf8(W.Document, R.Referrer);
      if not Address.IsValid then
        Exit(Fail('Referrer ''' + R.Referrer + ''' is not a valid URL.'));
      if (Address.SchemeIs('about') and (UrlText(Address) = 'about:client')) or (OriginText(Address) <> W.Origin) then
        R.Referrer := 'client'
      else
        R.Referrer := UrlText(Address);
    end;
  Setting('referrerPolicy', R.ReferrerPolicy);
  if Setting('mode', R.Mode) and (R.Mode = 'navigate') then
    Exit(Fail('Cannot construct a Request with a RequestInit whose mode member is set as ''navigate''.'));
  Setting('credentials', R.Credentials);
  Setting('cache', R.Cache);
  if (R.Cache = 'only-if-cached') and (R.Mode <> 'same-origin') then
    Exit(Fail('''only-if-cached'' can be set only with ''same-origin'' mode'));
  Setting('redirect', R.Redirect);
  Setting('integrity', R.Integrity);
  if Init <> nil then
  begin
    if There('keepalive') then
      R.KeepAlive := Init.FieldFlag('keepalive');
    F := Init.Field('method');
    { Any word can be a method, except for a few. }
    if There('method') then
    begin
      Method := Narrowed(F.Text);
      if not IsToken(Method) then
        Exit(Fail('''' + F.Text + ''' is not a valid HTTP method.'));
      if IsForbiddenMethod(Method) then
        Exit(Fail('''' + F.Text + ''' HTTP method is unsupported.'));
      R.Method := NormalizedMethod(Method);
    end;
    F := Init.Field('signal');
    if There('signal') then
      Follows := TAbortSignal(F.Obj);
  end;
  { A signal of its own, which follows the one that was given. }
  R.Signal := TAbortSignal.Create(C.Realm);
  R.Signal.Reason := UndefinedValue;
  if Follows <> nil then
    R.Signal.Follow(Follows);
  { Without the consent of the other side only what a form or a picture could do as well. }
  if R.Mode = 'no-cors' then
  begin
    if (R.Method <> 'GET') and (R.Method <> 'HEAD') and (R.Method <> 'POST') then
      Exit(Fail('''' + Widened(R.Method) + ''' is unsupported in no-cors mode.'));
    R.Headers.Guard := THeadersGuard.kRequestNoCors;
  end;
  { Now the headers, as the mode says which are allowed. }
  if There('headers') then
  begin
    if not R.Headers.Fill(C, Init.Field('headers')^) then
      Exit(nil);
  end
  else if Source <> nil then
  begin
    Before := Source.Headers.List;
    for H in Before do
      if not R.Headers.Append(C, H.Name, H.Value) then
        Exit(nil);
  end;
  { And the body: from the settings, or from the other request, which has none any more then. }
  F := nil;
  if Init <> nil then
    F := Init.Field('body');
  if (F <> nil) and F.IsThere and (F.Value <> NullValue) and (F.Value <> UndefinedValue) then
  begin
    if (R.Method = 'GET') or (R.Method = 'HEAD') then
      Exit(Fail('Request with GET/HEAD method cannot have body.'));
    if not ExtractBody(C, F.Value, Data, MimeType, Stream) then
      Exit(nil);
    if Stream <> nil then
    begin
      if R.KeepAlive then
        Exit(Fail('Keepalive request cannot have a ReadableStream body.'));
      if not There('duplex') then
        Exit(Fail('The `duplex` member must be specified for a request with a streaming body'));
      if (R.Mode <> 'same-origin') and (R.Mode <> 'cors') then
        Exit(Fail('If request is made from ReadableStream, mode should be"same-origin" or "cors"'));
    end;
    R.Data := Data;
    R.Stream := Stream;
    R.IsFromStream := Stream <> nil;
    R.HasBody := True;
    if (MimeType <> '') and not R.Headers.Has('content-type') then
      R.Headers.Append(C, 'Content-Type', MimeType);
  end
  else if (Source <> nil) and Source.HasBody then
  begin
    if (R.Method = 'GET') or (R.Method = 'HEAD') then
      Exit(Fail('Request with GET/HEAD method cannot have body.'));
    if Source.IsUsed or Source.IsLocked then
      Exit(Fail('Cannot construct a Request with a Request object that has already been used.'));
    R.Data := Source.Data;
    R.HasBody := True;
    R.IsFromStream := Source.IsFromStream;
    if R.IsFromStream then
      R.Stream := RelayedStream(C.Realm, Source.Stream);
  end;
  { Even if the settings have brought another body. }
  if Source <> nil then
    Source.Take;
  Result := R;
end;

{ Words become values. }
function RequestToSend(R: TFetchRequestObject; Realm: TRealm): TFetchRequest;
var
  W: TDOMWindow;
begin
  W := WindowOfRealm(Realm);
  Result := TFetchRequest.Get(R.Url);
  Result.Method := R.Method;
  Result.Headers := Copy(R.Headers.List);
  Result.Body := R.Data;
  Result.HasBody := R.HasBody;
  Result.Origin := RawByteString(W.Origin);
  Result.Asker := CookieAskerOf(W);
  { no files for scripts, whatever the page is }
  Result.Asker.IsOfFile := False;
  { The usual: the page that asks. The rules for how much of it is told come later. }
  if R.Referrer = 'client' then
    Result.Referrer := PageThatAsks(W)
  else if R.Referrer <> 'no-referrer' then
    Result.Referrer := GURL(R.Referrer);
  Result.ReferrerPolicy := RawByteString(R.ReferrerPolicy);
  if Result.ReferrerPolicy = '' then
    Result.ReferrerPolicy := W.ReferrerPolicy;
  Result.Mode := TFetchMode.kCors;
  if R.Mode = 'same-origin' then
    Result.Mode := TFetchMode.kSameOrigin
  else if R.Mode = 'no-cors' then
    Result.Mode := TFetchMode.kNoCors;
  Result.Credentials := TFetchCredentials.kSameOrigin;
  if R.Credentials = 'omit' then
    Result.Credentials := TFetchCredentials.kOmit
  else if R.Credentials = 'include' then
    Result.Credentials := TFetchCredentials.kInclude;
  if R.Cache = 'no-store' then
    Result.Cache := TFetchCache.kNoStore
  else if R.Cache = 'reload' then
    Result.Cache := TFetchCache.kReload
  else if R.Cache = 'no-cache' then
    Result.Cache := TFetchCache.kNoCache
  else if R.Cache = 'force-cache' then
    Result.Cache := TFetchCache.kForceCache
  else if R.Cache = 'only-if-cached' then
    Result.Cache := TFetchCache.kOnlyIfCached;
  Result.Redirect := TFetchRedirect.kFollow;
  if R.Redirect = 'error' then
    Result.Redirect := TFetchRedirect.kError
  else if R.Redirect = 'manual' then
    Result.Redirect := TFetchRedirect.kManual;
end;

{ --- for scripts --- }

function This(C: TCall): TFetchRequestObject; inline;
begin
  Result := TFetchRequestObject(C.This);
end;

{ new Request(input, settings). }
procedure NewRequest(C: TCall);
var
  R: TFetchRequestObject;
begin
  R := MakeRequest(C, C.Args[0]^, C.Args[1]);
  if R <> nil then
    C.Return(R);
end;

procedure GetMethod(C: TCall); begin C.ReturnText(Widened(This(C).Method)); end;
procedure GetUrl(C: TCall); begin C.ReturnText(UrlText(This(C).Url)); end;
procedure GetHeaders(C: TCall); begin C.Return(This(C).Headers); end;
procedure GetDestination(C: TCall); begin C.ReturnText(''); end;
procedure GetPolicy(C: TCall); begin C.ReturnText(This(C).ReferrerPolicy); end;
procedure GetMode(C: TCall); begin C.ReturnText(This(C).Mode); end;
procedure GetCredentials(C: TCall); begin C.ReturnText(This(C).Credentials); end;
procedure GetCache(C: TCall); begin C.ReturnText(This(C).Cache); end;
procedure GetRedirect(C: TCall); begin C.ReturnText(This(C).Redirect); end;
procedure GetIntegrity(C: TCall); begin C.ReturnText(This(C).Integrity); end;
procedure GetKeepAlive(C: TCall); begin C.ReturnFlag(This(C).KeepAlive); end;
procedure GetSignal(C: TCall); begin C.Return(This(C).Signal); end;
procedure GetDuplex(C: TCall); begin C.ReturnText('half'); end;
procedure GetNo(C: TCall); begin C.ReturnFlag(False); end;

{ The two words within have other names for a script. }
procedure GetReferrer(C: TCall);
begin
  if This(C).Referrer = 'client' then
    C.ReturnText('about:client')
  else if This(C).Referrer = 'no-referrer' then
    C.ReturnText('')
  else
    C.ReturnText(This(C).Referrer);
end;

{ clone(): both can be sent. Its signal follows that of the original. }
procedure CloneRequest(C: TCall);
var
  R, Old: TFetchRequestObject;
begin
  Old := This(C);
  if Old.IsUsed or Old.IsLocked then
  begin
    C.ThrowType('Request body is already used');
    Exit;
  end;
  R := TFetchRequestObject.Create;
  R.Method := Old.Method;
  R.Url := Old.Url;
  R.Referrer := Old.Referrer;
  R.ReferrerPolicy := Old.ReferrerPolicy;
  R.Mode := Old.Mode;
  R.Credentials := Old.Credentials;
  R.Cache := Old.Cache;
  R.Redirect := Old.Redirect;
  R.Integrity := Old.Integrity;
  R.KeepAlive := Old.KeepAlive;
  R.CopyFrom(Old);
  R.Headers := TFetchHeaders.Create;
  R.Headers.Guard := Old.Headers.Guard;
  R.Headers.List := Copy(Old.Headers.List);
  R.Signal := TAbortSignal.Create(C.Realm);
  R.Signal.Reason := UndefinedValue;
  R.Signal.Follow(Old.Signal);
  C.Return(R);
end;

procedure RegisterRequests;
begin
  Method(Request_constructor, NewRequest);
  Getter(Request_method, GetMethod);
  Getter(Request_url, GetUrl);
  Getter(Request_headers, GetHeaders);
  Getter(Request_destination, GetDestination);
  Getter(Request_referrer, GetReferrer);
  Getter(Request_referrerPolicy, GetPolicy);
  Getter(Request_mode, GetMode);
  Getter(Request_credentials, GetCredentials);
  Getter(Request_cache, GetCache);
  Getter(Request_redirect, GetRedirect);
  Getter(Request_integrity, GetIntegrity);
  Getter(Request_keepalive, GetKeepAlive);
  Getter(Request_signal, GetSignal);
  Getter(Request_duplex, GetDuplex);
  Getter(Request_isHistoryNavigation, GetNo);
  Getter(Request_isReloadNavigation, GetNo);
  Method(Request_clone, CloneRequest);
end;

end.
