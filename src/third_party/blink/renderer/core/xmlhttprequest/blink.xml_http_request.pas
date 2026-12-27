{ blink.xml_http_request - XMLHttpRequest. After core/xmlhttprequest/xml_http_request.cc, .h, .idl and
  xml_http_request_upload.h of Blink, Chromium 150.0.7871.323. Copyright 2004, 2006, 2008 Apple Inc., 2005-2007 Alexey
  Proskuryakov, 2007 Julien Chaffraix, 2008, 2011 Google Inc., 2012 Intel Corporation; Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.
  What is different here: all bytes come at once, so there is one event progress. }
unit blink.xml_http_request;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

procedure RegisterXMLHttpRequests;

implementation

uses
  SysUtils, url.gurl, v8.builtins_json, v8.objects, v8.roots, blink.blob, blink.dom, blink.dom_methods, blink.event,
  blink.event_loop, blink.fetch_body, blink.fetch_headers, blink.fetch_response, blink.fetcher, blink.heap, blink.idl,
  blink.local_frame, blink.markup, blink.reflection, blink.script_wrappable, blink.text_resource_decoder,
    blink.v8_binding;

const
  kUnsent = 0;
  kOpened = 1;
  kHeadersReceived = 2;
  kLoading = 3;
  kDone = 4;

type
  TXMLHttpRequest = class(TEventTarget)
  private
    procedure Finish;
    procedure FailWith(const EventType: UnicodeString);
    procedure SetState(Value: LongInt);
  public
    Window: TDOMWindow;
    { nil until it is asked for }
    Upload: TEventTarget;
    State: LongInt;
    Timeout: Int64;
    WithCredentials, IsAsync, IsSent, IsFailed: Boolean;
    { a word }
    ResponseType: UnicodeString;
    Method: RawByteString;
    Url: TGURL;
    Asked: THeaders;
    Forced: RawByteString;
    { goes up with each open and abort }
    Round: LongInt;
    HasAnswer: Boolean;
    Answer: TFetched;
    { what response has given, or nil }
    Given: TValueHolder;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    function Text: UnicodeString;
    function MimeType: RawByteString;
    procedure Forget;
    procedure Abort;
  end;

  TUpload = class(TEventTarget)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

  TAnswerTask = class(TTask)
  public
    Request: TXMLHttpRequest;
    Round: LongInt;
    IsThere, IsLate: Boolean;
    Answer: TFetched;
    Sent: Int64;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Abort; override;
  end;

procedure TUpload.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

function TUpload.IdlInterface: LongInt;
begin
  Result := iXMLHttpRequestUpload;
end;

function TUpload.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

procedure TXMLHttpRequest.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Upload);
  Visitor.Trace(Given);
end;

function TXMLHttpRequest.IdlInterface: LongInt;
begin
  Result := iXMLHttpRequest;
end;

function TXMLHttpRequest.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

procedure TXMLHttpRequest.Forget;
begin
  HasAnswer := False;
  Answer.Status := 0;
  Answer.StatusText := '';
  Answer.Headers := nil;
  Answer.Body := '';
  Given := nil;
end;

{ --- the way it goes --- }

procedure TXMLHttpRequest.SetState(Value: LongInt);
begin
  State := Value;
  Fire('readystatechange');
end;

procedure TXMLHttpRequest.FailWith(const EventType: UnicodeString);
begin
  Forget;
  IsFailed := True;
  IsSent := False;
  SetState(kDone);
  if Upload <> nil then
  begin
    FireProgress(Upload, EventType, 0, 0, False);
    FireProgress(Upload, 'loadend', 0, 0, False);
  end;
  FireProgress(Self, EventType, 0, 0, False);
  FireProgress(Self, 'loadend', 0, 0, False);
end;

procedure TXMLHttpRequest.Finish;
var
  Mine: LongInt;
  Size: Int64;
begin
  Mine := Round;
  Size := Length(Answer.Body);
  if IsAsync then
  begin
    SetState(kHeadersReceived);
    if (Mine <> Round) then
      Exit;
    if Size > 0 then
    begin
      SetState(kLoading);
      if (Mine <> Round) then
        Exit;
    end;
    FireProgress(Self, 'progress', Size, Size, Answer.Header('Content-Length') <> '');
    if (Mine <> Round) then
      Exit;
  end;
  IsSent := False;
  SetState(kDone);
  if (Mine <> Round) then
    Exit;
  FireProgress(Self, 'load', Size, Size, Answer.Header('Content-Length') <> '');
  if (Mine <> Round) then
    Exit;
  FireProgress(Self, 'loadend', Size, Size, Answer.Header('Content-Length') <> '');
end;

procedure TAnswerTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Request);
end;

procedure TAnswerTask.Abort;
begin
  Cancel;
  if Request.Round = Round then
    Request.Abort;
end;

procedure TAnswerTask.Run;
begin
  if (Request.Round <> Round) or Request.Window.Holds(Self) then
    Exit;
  if IsLate then
    Request.FailWith('timeout')
  else
  begin
    if Request.Upload <> nil then
    begin
      if Sent > 0 then
        FireProgress(Request.Upload, 'progress', Sent, Sent);
      if (Request.Round = Round) and (Sent > 0) then
        FireProgress(Request.Upload, 'load', Sent, Sent);
      if (Request.Round = Round) and (Sent > 0) then
        FireProgress(Request.Upload, 'loadend', Sent, Sent);
      if Request.Round <> Round then
        Exit;
    end;
    if not IsThere then
      Request.FailWith('error')
    else
    begin
      Request.Answer := Answer;
      Request.HasAnswer := True;
      Request.Finish;
    end;
  end;
end;

{ --- the answer --- }

function TXMLHttpRequest.MimeType: RawByteString;
begin
  if Forced <> '' then
    Result := MimeTypeOf(Forced)
  else
    Result := Answer.MimeType;
  if Result = '' then
    Result := 'text/xml';
end;

function TXMLHttpRequest.Text: UnicodeString;
var
  A: TFetched;
  I: LongInt;
begin
  if not HasAnswer or (State < kLoading) then
    Exit('');
  A := Answer;
  if Forced <> '' then
  begin
    A.Headers := Copy(Answer.Headers);
    if (MimeParameter(Forced, 'charset') <> '') or (A.Charset = '') then
    begin
      for I := High(A.Headers) downto 0 do
        if SameText(A.Headers[I].Name, 'Content-Type') then
          Delete(A.Headers, I, 1);
      AddHeader(A.Headers, 'Content-Type', Forced);
    end;
  end;
  if (ResponseType = '') and IsXMLMimeType(MimeType) then
    Result := A.Text(TResourceContentType.kXML)
  else
    Result := A.Text(TResourceContentType.kPlainText);
end;

function HasParserError(D: TDocument): Boolean;
var
  E: TElement;
begin
  E := NextElement(D);
  while E <> nil do
  begin
    if E.LocalName.Text = 'parsererror' then
      Exit(True);
    E := NextElement(E);
  end;
  Result := False;
end;

function DocumentOf(R: TXMLHttpRequest): TDocument;
var
  Kind: RawByteString;
begin
  Kind := R.MimeType;
  if (R.State <> kDone) or not R.HasAnswer or R.IsFailed then
    Exit(nil);
  if not IsXMLMimeType(Kind) and ((Kind <> 'text/html') or (R.ResponseType = '')) then
    Exit(nil);
  if Kind = 'text/html' then
    Result := ParsePage(R.Window.Realm, R.Answer.Text(TResourceContentType.kHTML), 'text/html')
  else
  begin
    Result := ParsePage(R.Window.Realm, R.Answer.Text(TResourceContentType.kXML), UnicodeString(Kind));
    if (Result.DocumentElement = nil) or HasParserError(Result) then
      Exit(nil);
  end;
  if Result <> nil then
    Result.Url := UrlText(R.Answer.Url);
end;

{ --- for scripts --- }

function This(C: TCall): TXMLHttpRequest; inline;
begin
  Result := TXMLHttpRequest(C.This);
end;

procedure NewXHR(C: TCall);
var
  R: TXMLHttpRequest;
begin
  R := TXMLHttpRequest.Create;
  R.Window := WindowOfRealm(C.Realm);
  C.Return(R);
end;

procedure GetUpload(C: TCall);
var
  U: TUpload;
begin
  if This(C).Upload = nil then
  begin
    U := TUpload.Create;
    U.Window := This(C).Window;
    This(C).Upload := U;
  end;
  C.Return(This(C).Upload);
end;

procedure GetState(C: TCall); begin C.ReturnInt(This(C).State); end;
procedure GetTimeout(C: TCall); begin C.ReturnNumber(This(C).Timeout); end;
procedure GetCredentials(C: TCall); begin C.ReturnFlag(This(C).WithCredentials); end;
procedure GetResponseType(C: TCall); begin C.ReturnText(This(C).ResponseType); end;

procedure SetTimeout(C: TCall);
begin
  if not This(C).IsAsync and (This(C).State <> kUnsent) then
    C.Throw(TDOMExceptionCode.kInvalidAccessError,
      'Timeouts cannot be set for synchronous requests made from a document.')
  else
    This(C).Timeout := C.Int(0);
end;

procedure SetCredentials(C: TCall);
begin
  if (This(C).State > kOpened) or This(C).IsSent then
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'The value may only be set if the object''s state is UNSENT or OPENED.')
  else
    This(C).WithCredentials := C.Flag(0);
end;

procedure SetResponseType(C: TCall);
begin
  if C.Int(0) < 0 then
    Exit;
  if This(C).State >= kLoading then
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'The response type cannot be set if the object''s state is LOADING or DONE.')
  else if not This(C).IsAsync and (This(C).State <> kUnsent) then
    C.Throw(TDOMExceptionCode.kInvalidAccessError,
      'The response type cannot be changed for synchronous requests made from a document.')
  else
    This(C).ResponseType := C.Text(0);
end;

procedure Open(C: TCall);
var
  R: TXMLHttpRequest;
  Address: TGURL;
  Known: RawByteString;
  WasOpened: Boolean;
begin
  R := This(C);
  if not IsToken(Narrowed(C.Text(0))) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid HTTP method.');
    Exit;
  end;
  if IsForbiddenMethod(Narrowed(C.Text(0))) then
  begin
    C.Throw(TDOMExceptionCode.kSecurityError, '''' + C.Text(0) + ''' HTTP method is unsupported.');
    Exit;
  end;
  Address := CompleteUrl(R.Window.Document, C.Text(1));
  if not Address.IsValid then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Invalid URL');
    Exit;
  end;
  if C.Has(2) and not C.Flag(2) then
  begin
    if R.ResponseType <> '' then
    begin
      C.Throw(TDOMExceptionCode.kInvalidAccessError,
        'Synchronous requests from a document must not set a response type.');
      Exit;
    end;
    if R.Timeout > 0 then
    begin
      C.Throw(TDOMExceptionCode.kInvalidAccessError, 'Synchronous requests must not set a timeout.');
      Exit;
    end;
  end;
  Inc(R.Round);
  R.IsAsync := not C.Has(2) or C.Flag(2);
  R.Method := Narrowed(C.Text(0));
  for Known in ['DELETE', 'GET', 'HEAD', 'OPTIONS', 'POST', 'PUT'] do
    if SameText(Known, R.Method) then
      R.Method := Known;
  R.Url := Address;
  R.Asked := nil;
  R.Forced := '';
  R.IsSent := False;
  R.IsFailed := False;
  R.Forget;
  WasOpened := R.State = kOpened;
  R.State := kOpened;
  if not WasOpened then
    R.Fire('readystatechange');
end;

procedure SetHeader(C: TCall);
var
  R: TXMLHttpRequest;
  Name, Value: RawByteString;
  I: LongInt;
begin
  R := This(C);
  if (R.State <> kOpened) or R.IsSent then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The object''s state must be OPENED.');
    Exit;
  end;
  Name := Narrowed(C.Text(0));
  Value := NormalizedValue(Narrowed(C.Text(1)));
  if not IsToken(Name) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid HTTP header field name.');
    Exit;
  end;
  if not IsHeaderValue(Value) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + Widened(Value) + ''' is not a valid HTTP header field value.');
    Exit;
  end;
  if IsForbiddenRequestHeader(Name, Value) then
    Exit;
  for I := 0 to High(R.Asked) do
    if SameText(R.Asked[I].Name, Name) then
    begin
      R.Asked[I].Value := R.Asked[I].Value + ', ' + Value;
      Exit;
    end;
  AddHeader(R.Asked, Name, Value);
end;

function SerializedText(D: TDocument): UnicodeString;
begin
  if D.IsXML then
    Result := XMLOf(D, False)
  else
    Result := HTMLOf(D, True);
end;

procedure Send(C: TCall);
var
  R: TXMLHttpRequest;
  Request: TFetchRequest;
  Task: TAnswerTask;
  Data, MimeType, Before: RawByteString;
  Obj: TScriptWrappable;
  Mine: LongInt;
begin
  R := This(C);
  if (R.State <> kOpened) or R.IsSent then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The object''s state must be OPENED.');
    Exit;
  end;
  Request := TFetchRequest.Get(R.Url);
  Request.Method := R.Method;
  Request.Headers := Copy(R.Asked);
  if C.Has(0) and not C.IsNull(0) and (R.Method <> 'GET') and (R.Method <> 'HEAD') then
  begin
    Obj := Unwrap(C.Value(0));
    if Obj is TDocument then
    begin
      Data := UTF8Encode(SerializedText(TDocument(Obj)));
      if TDocument(Obj).IsXML then
        MimeType := 'application/xml;charset=UTF-8'
      else
        MimeType := 'text/html;charset=UTF-8';
    end
    else if not ExtractBody(C, C.Value(0), Data, MimeType) then
      Exit;
    Request.Body := Data;
    Request.HasBody := True;
    if (MimeType <> '') and not FindHeader(Request.Headers, 'Content-Type', Before) then
      AddHeader(Request.Headers, 'Content-Type', MimeType);
  end;
  Request.Origin := RawByteString(R.Window.Origin);
  Request.Referrer := PageThatAsks(R.Window);
  Request.ReferrerPolicy := R.Window.ReferrerPolicy;
  Request.Mode := TFetchMode.kCors;
  Request.Credentials := TFetchCredentials.kSameOrigin;
  if R.WithCredentials then
    Request.Credentials := TFetchCredentials.kInclude;
  R.IsSent := True;
  R.IsFailed := False;
  if R.IsAsync then
  begin
    Mine := R.Round;
    FireProgress(R, 'loadstart', 0, 0, False);
    if (R.Upload <> nil) and Request.HasBody and (R.Round = Mine) then
      FireProgress(R.Upload, 'loadstart', 0, Length(Request.Body));
    if (R.Round <> Mine) or (R.State <> kOpened) or not R.IsSent then
      Exit;
    Task := TAnswerTask.Create;
    Task.Request := R;
    Task.Round := R.Round;
    Task.Sent := Length(Request.Body);
    Task.IsThere := Fetch(Request, Task.Answer);
    R.Window.NoteLoad(Task);
    if (R.Timeout > 0) and (Task.Answer.Delay > R.Timeout) then
    begin
      Task.IsLate := True;
      PostTask(Task, R.Timeout);
    end
    else
      PostTask(Task, Task.Answer.Delay);
    Exit;
  end;
  R.HasAnswer := Fetch(Request, R.Answer);
  if R.HasAnswer then
    R.Finish
  else
  begin
    R.Forget;
    R.IsFailed := True;
    R.IsSent := False;
    R.State := kDone;
    C.Throw(TDOMExceptionCode.kNetworkError, 'Failed to load ''' + UrlText(R.Url) + '''.');
  end;
end;

procedure TXMLHttpRequest.Abort;
begin
  Inc(Round);
  if ((State = kOpened) and IsSent) or (State = kHeadersReceived) or (State = kLoading) then
    FailWith('abort');
  if State = kDone then
    State := kUnsent;
  Forget;
  IsSent := False;
end;

procedure Abort(C: TCall);
begin
  This(C).Abort;
end;

procedure GetUrl(C: TCall);
var
  S: UnicodeString;
begin
  S := '';
  if This(C).HasAnswer then
    S := UrlText(This(C).Answer.Url);
  if Pos('#', S) > 0 then
    SetLength(S, Pos('#', S) - 1);
  C.ReturnText(S);
end;

procedure GetStatus(C: TCall); begin C.ReturnInt(This(C).Answer.Status); end;
procedure GetStatusText(C: TCall); begin C.ReturnText(Widened(This(C).Answer.StatusText)); end;

procedure GetText(C: TCall);
begin
  if (This(C).ResponseType <> '') and (This(C).ResponseType <> 'text') then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The value is only accessible if the object''s ''responseType'' is ' +
      ''''' or ''text'' (was ''' + This(C).ResponseType + ''').')
  else
    C.ReturnText(This(C).Text);
end;

procedure GetDocument_(C: TCall);
var
  D: TDocument;
begin
  if This(C).Given = nil then
  begin
    D := DocumentOf(This(C));
    if D = nil then
    begin
      C.ReturnNull;
      Exit;
    end;
    This(C).Given := TValueHolder.Create(C.Realm.Wrap(D));
  end;
  C.ReturnValue(This(C).Given.Value);
end;

procedure GetXML(C: TCall);
begin
  if (This(C).ResponseType <> '') and (This(C).ResponseType <> 'document') then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The value is only accessible if the object''s ''responseType'' is ' +
      ''''' or ''document'' (was ''' + This(C).ResponseType + ''').')
  else
    GetDocument_(C);
end;

procedure GetResponse(C: TCall);
var
  R: TXMLHttpRequest;
  V: TTagged;

  function Parsed: TTagged;
  var
    Text: UnicodeString;

    procedure Parse;
    begin
      Parsed := ParseJSON(NewText(Text));
    end;

  begin
    Text := UTF8Decode(R.Answer.Body);
    if (Text <> '') and (Text[1] = #$FEFF) then
      Delete(Text, 1, 1);
    Parsed := NullValue;
    RunInRealm(C.Realm, Parse);
  end;

begin
  R := This(C);
  if (R.ResponseType = '') or (R.ResponseType = 'text') then
  begin
    C.ReturnText(R.Text);
    Exit;
  end;
  if (R.State <> kDone) or not R.HasAnswer or R.IsFailed then
  begin
    C.ReturnNull;
    Exit;
  end;
  if R.ResponseType = 'document' then
  begin
    GetDocument_(C);
    Exit;
  end;
  if R.Given = nil then
  begin
    if R.ResponseType = 'json' then
      V := Parsed
    else if R.ResponseType = 'blob' then
      V := C.Realm.Wrap(TBlob.Create(R.Answer.Body, UnicodeString(R.MimeType)))
    else
      V := NewBuffer(R.Answer.Body);
    R.Given := TValueHolder.Create(V);
  end;
  C.ReturnValue(R.Given.Value);
end;

function VisibleHeaders(R: TXMLHttpRequest): TFetchHeaders;
begin
  Result := TFetchHeaders.Create;
  if R.HasAnswer and (R.State >= kHeadersReceived) then
    Result.List := ExposedHeaders(R.Answer);
end;

procedure GetHeader(C: TCall);
var
  Value: RawByteString;
begin
  if FindHeader(VisibleHeaders(This(C)).List, Narrowed(C.Text(0)), Value) then
    C.ReturnText(Widened(Value))
  else
    C.ReturnNull;
end;

procedure GetAllHeaders(C: TCall);
var
  H: THeader;
  S: RawByteString;
begin
  S := '';
  for H in VisibleHeaders(This(C)).Sorted do
    S := S + H.Name + ': ' + H.Value + #13#10;
  C.ReturnText(Widened(S));
end;

procedure ForceMimeType(C: TCall);
begin
  if This(C).State >= kLoading then
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'MimeType cannot be overridden when the state is LOADING or DONE.')
  else
  begin
    This(C).Forced := Narrowed(C.Text(0));
    if Pos('/', MimeTypeOf(This(C).Forced)) < 2 then
      This(C).Forced := 'application/octet-stream';
  end;
end;

procedure RegisterXMLHttpRequests;
begin
  Method(XMLHttpRequest_constructor, NewXHR);
  Getter(XMLHttpRequest_readyState, GetState);
  Attribute(XMLHttpRequest_timeout, GetTimeout, SetTimeout);
  Attribute(XMLHttpRequest_withCredentials, GetCredentials, SetCredentials);
  Getter(XMLHttpRequest_upload, GetUpload);
  Getter(XMLHttpRequest_responseURL, GetUrl);
  Getter(XMLHttpRequest_status, GetStatus);
  Getter(XMLHttpRequest_statusText, GetStatusText);
  Attribute(XMLHttpRequest_responseType, GetResponseType, SetResponseType);
  Getter(XMLHttpRequest_response, GetResponse);
  Getter(XMLHttpRequest_responseText, GetText);
  Getter(XMLHttpRequest_responseXML, GetXML);
  Method(XMLHttpRequest_open, Open);
  Method(XMLHttpRequest_setRequestHeader, SetHeader);
  Method(XMLHttpRequest_send, Send);
  Method(XMLHttpRequest_abort, Abort);
  Method(XMLHttpRequest_getResponseHeader, GetHeader);
  Method(XMLHttpRequest_getAllResponseHeaders, GetAllHeaders);
  Method(XMLHttpRequest_overrideMimeType, ForceMimeType);
end;

end.
