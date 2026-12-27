{ blink.fetch_response - Response, and fetch() that gets one. After core/fetch/response.cc, fetch_response_data.cc,
  fetch_manager.cc, global_fetch.cc and response.idl of Blink, Chromium 150.0.7871.323. Copyright 2014 The Chromium
  Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
  What is different here: the answer comes with all its bytes, and body is null, as there are no streams yet. }
unit blink.fetch_response;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.fetch_body, blink.fetcher;

type
  TFetchResponse = class(TFetchBody)
  public
    { a word of ResponseType }
    Kind: UnicodeString;
    { without what follows # }
    Url: UnicodeString;
    IsRedirected: Boolean;
    Status: LongInt;
    StatusText: RawByteString;
    constructor Create;
    function IdlInterface: LongInt; override;
  end;

{ how much of the headers of another origin a script may see }
function ExposedHeaders(const Answer: TFetched): THeaders;
procedure RegisterResponses;

implementation

uses
  SysUtils, v8.builtins_json, v8.object_, v8.objects, v8.promise, v8.roots, v8.string_, blink.event, blink.event_loop,
  blink.fetch_headers, blink.fetch_request, blink.heap, blink.idl, blink.local_frame, blink.reflection,
  blink.v8_binding, base.strings.string_view, url.gurl;

constructor TFetchResponse.Create;
begin
  inherited Create;
  Kind := 'default';
  Status := 200;
  Headers := TFetchHeaders.Create;
  Headers.Guard := THeadersGuard.kResponse;
end;

function TFetchResponse.IdlInterface: LongInt;
begin
  Result := iResponse;
end;

function HasNoBody(Status: LongInt): Boolean;
begin
  Result := (Status = 101) or (Status = 103) or (Status = 204) or (Status = 205) or (Status = 304);
end;

{ False after an error }
function TakeInit(C: TCall; R: TFetchResponse; const Init: TIdlValue): Boolean;
var
  Status: LongInt;
  Text: RawByteString;
  Ch: AnsiChar;
begin
  Status := Init.FieldInt('status');
  if (Status < 200) or (Status > 599) then
  begin
    C.ThrowRange('The status provided (' + UnicodeString(IntToStr(Status)) + ') is outside the range [200, 599].');
    Exit(False);
  end;
  Text := Narrowed(Init.FieldText('statusText'));
  for Ch in Text do
    if (Ch in [#0..#8, #10..#31, #127]) then
    begin
      C.ThrowType('Invalid statusText');
      Exit(False);
    end;
  R.Status := Status;
  R.StatusText := Text;
  Result := (Init.Field('headers') = nil) or R.Headers.Fill(C, Init.Field('headers')^);
end;

{ False after an error }
function PutBody(C: TCall; R: TFetchResponse; const Data, MimeType: RawByteString): Boolean;
begin
  if HasNoBody(R.Status) then
  begin
    C.ThrowType('Response with null body status cannot have body');
    Exit(False);
  end;
  R.HasBody := True;
  R.Data := Data;
  if (MimeType <> '') and not R.Headers.Has('content-type') then
    AddHeader(R.Headers.List, 'Content-Type', MimeType);
  Result := True;
end;

procedure NewResponse(C: TCall);
var
  R: TFetchResponse;
  Data, MimeType: RawByteString;
  V: TTagged;
begin
  R := TFetchResponse.Create;
  if not TakeInit(C, R, C.Args[1]^) then
    Exit;
  V := C.Value(0);
  if C.Has(0) and (V <> NullValue) and (V <> UndefinedValue) then
    if not ExtractBody(C, V, Data, MimeType) or not PutBody(C, R, Data, MimeType) then
      Exit;
  C.Return(R);
end;

procedure ErrorResponse(C: TCall);
var
  R: TFetchResponse;
begin
  R := TFetchResponse.Create;
  R.Kind := 'error';
  R.Status := 0;
  R.Headers.Guard := THeadersGuard.kImmutable;
  C.Return(R);
end;

procedure JsonResponse(C: TCall);
var
  R: TFetchResponse;
  Text: TTagged;
begin
  Text := StringifyJSON(C.Value(0), UndefinedValue, UndefinedValue);
  if Text = UndefinedValue then
  begin
    C.ThrowType('The data is not JSON serializable');
    Exit;
  end;
  R := TFetchResponse.Create;
  if TakeInit(C, R, C.Args[1]^) and PutBody(C, R, UTF8Encode(ToUnicodeString(Text)), 'application/json') then
    C.Return(R);
end;

procedure RedirectResponse(C: TCall);
var
  R: TFetchResponse;
  Url: TGURL;
begin
  Url := CompleteUrl(WindowOfRealm(C.Realm).Document, C.Text(0));
  if not Url.IsValid then
  begin
    C.ThrowType('Failed to parse URL from ' + C.Text(0));
    Exit;
  end;
  case C.Int(1) of
    301, 302, 303, 307, 308: ;
  else
    C.ThrowRange('Invalid status code');
    Exit;
  end;
  R := TFetchResponse.Create;
  R.Status := C.Int(1);
  AddHeader(R.Headers.List, 'Location', Narrowed(UrlText(Url)));
  R.Headers.Guard := THeadersGuard.kImmutable;
  C.Return(R);
end;

function This(C: TCall): TFetchResponse; inline;
begin
  Result := TFetchResponse(C.This);
end;

procedure GetKind(C: TCall); begin C.ReturnText(This(C).Kind); end;
procedure GetUrl(C: TCall); begin C.ReturnText(This(C).Url); end;
procedure GetRedirected(C: TCall); begin C.ReturnFlag(This(C).IsRedirected); end;
procedure GetStatus(C: TCall); begin C.ReturnInt(This(C).Status); end;
procedure GetOk(C: TCall); begin C.ReturnFlag((This(C).Status >= 200) and (This(C).Status < 300)); end;
procedure GetStatusText(C: TCall); begin C.ReturnText(Widened(This(C).StatusText)); end;
procedure GetHeaders(C: TCall); begin C.Return(This(C).Headers); end;
procedure GetBody(C: TCall); begin C.ReturnNull; end;

procedure CloneResponse(C: TCall);
var
  R, Old: TFetchResponse;
begin
  Old := This(C);
  if Old.IsUsed then
  begin
    C.ThrowType('Response body is already used');
    Exit;
  end;
  R := TFetchResponse.Create;
  R.Kind := Old.Kind;
  R.Url := Old.Url;
  R.IsRedirected := Old.IsRedirected;
  R.Status := Old.Status;
  R.StatusText := Old.StatusText;
  R.HasBody := Old.HasBody;
  R.Data := Old.Data;
  R.Headers.Guard := Old.Headers.Guard;
  R.Headers.List := Copy(Old.Headers.List);
  C.Return(R);
end;

{ --- fetch --- }

type
  TFetchTask = class(TTask)
  public
    Window: TDOMWindow;
    Promise: TValueHolder;
    Response: TFetchResponse;
    Signal: TAbortSignal;
    IsDone: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Abort; override;
    procedure Aborted(S: TAbortSignal);
  end;

procedure TFetchTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Promise);
  Visitor.Trace(Response);
  Visitor.Trace(Signal);
end;

procedure TFetchTask.Run;

  procedure Settle;
  begin
    if Response = nil then
      RejectPromise(Promise.Value, NewTypeError('Failed to fetch'))
    else
      ResolvePromise(Promise.Value, Window.Realm.Wrap(Response));
  end;

begin
  if IsDone or not Window.IsShown then
    Exit;
  IsDone := True;
  RunInRealm(Window.Realm, Settle);
end;

procedure TFetchTask.Abort;

  procedure Settle;
  begin
    RejectPromise(Promise.Value, NewDOMException(TDOMExceptionCode.kAbortError, 'The user aborted a request.'));
  end;

begin
  if IsDone then
    Exit;
  IsDone := True;
  RunInRealm(Window.Realm, Settle);
end;

procedure TFetchTask.Aborted(S: TAbortSignal);

  procedure Settle;
  begin
    RejectPromise(Promise.Value, S.Reason);
  end;

begin
  if IsDone or not Window.IsShown then
    Exit;
  IsDone := True;
  RunInRealm(Window.Realm, Settle);
end;

function ExposedHeaders(const Answer: TFetched): THeaders;
const
  kSafe: array[0..6] of RawByteString = ('cache-control', 'content-language', 'content-length', 'content-type',
    'expires', 'last-modified', 'pragma');
var
  Names, Name: RawByteString;
  H: THeader;
  IsAll, IsShown: Boolean;
  S: RawByteString;

  function IsNamed(const Key: RawByteString): Boolean;
  var
    Rest: RawByteString;
    I: SizeInt;
  begin
    Rest := Names + ',';
    while Rest <> '' do
    begin
      I := Pos(',', Rest);
      if SameText(Trim(Copy(Rest, 1, I - 1)), Key) then
        Exit(True);
      Delete(Rest, 1, I);
    end;
    Result := False;
  end;

begin
  Result := nil;
  FindHeader(Answer.Headers, 'Access-Control-Expose-Headers', Names);
  IsAll := IsNamed('*') and not Answer.HasCredentials;
  for H in Answer.Headers do
  begin
    Name := LowerCase(H.Name);
    if (Name = 'set-cookie') or (Name = 'set-cookie2') then
      Continue;
    IsShown := (Answer.Kind = TAnswerKind.kBasic) or IsAll or IsNamed(Name);
    for S in kSafe do
      if S = Name then
        IsShown := True;
    if IsShown then
      AddHeader(Result, H.Name, H.Value);
  end;
end;

procedure FetchCalled(C: TCall);
var
  Request: TFetchRequestObject;
  Task: TFetchTask;
  Answer: TFetched;
  R: TFetchResponse;
  Promise: TTagged;
  Asked: TFetchRequest;
begin
  Request := MakeRequest(C, C.Args[0]^, C.Args[1]);
  if Request = nil then
    Exit;
  Promise := NewPromise;
  C.ReturnValue(Promise);
  if Request.Signal.IsAborted then
  begin
    RejectPromise(Promise, Request.Signal.Reason);
    Exit;
  end;
  Request.IsUsed := Request.HasBody;
  Task := TFetchTask.Create;
  Task.Window := WindowOfRealm(C.Realm);
  Task.Promise := TValueHolder.Create(Promise);
  Task.Signal := Request.Signal;
  Request.Signal.AddAlgorithm(Task, Task.Aborted);
  if Task.Window <> nil then
    Task.Window.NoteLoad(Task);
  Asked := RequestToSend(Request, C.Realm);
  if Fetch(Asked, Answer) then
  begin
    R := TFetchResponse.Create;
    R.Headers.Guard := THeadersGuard.kImmutable;
    case Answer.Kind of
      TAnswerKind.kOpaque, TAnswerKind.kOpaqueRedirect:
      begin
        R.Status := 0;
        R.Kind := 'opaque';
        if Answer.Kind = TAnswerKind.kOpaqueRedirect then
        begin
          R.Kind := 'opaqueredirect';
          R.Url := UrlText(Answer.Url);
        end;
      end;
    else
      R.Kind := 'basic';
      if Answer.Kind = TAnswerKind.kCors then
        R.Kind := 'cors';
      R.Url := UrlText(Answer.Url);
      if Pos('#', R.Url) > 0 then
        SetLength(R.Url, Pos('#', R.Url) - 1);
      R.IsRedirected := Answer.IsRedirected;
      R.Status := Answer.Status;
      R.StatusText := Answer.StatusText;
      R.Headers.List := ExposedHeaders(Answer);
      if not HasNoBody(R.Status) and (Request.Method <> 'HEAD') then
      begin
        R.HasBody := True;
        R.Data := Answer.Body;
      end;
    end;
    Task.Response := R;
  end;
  PostTask(Task, Answer.Delay);
end;

procedure RegisterResponses;
begin
  Method(Response_constructor, NewResponse);
  Method(Response_error, ErrorResponse);
  Method(Response_json, JsonResponse);
  Method(Response_redirect, RedirectResponse);
  Getter(Response_type, GetKind);
  Getter(Response_url, GetUrl);
  Getter(Response_redirected, GetRedirected);
  Getter(Response_status, GetStatus);
  Getter(Response_ok, GetOk);
  Getter(Response_statusText, GetStatusText);
  Getter(Response_headers, GetHeaders);
  Getter(Response_body, GetBody);
  Method(Response_clone, CloneResponse);
  Method(WindowOrWorkerGlobalScope_fetch, FetchCalled);
end;

end.
