{ blink.xml_http_request - XMLHttpRequest. After core/xmlhttprequest/xml_http_request.cc, .h, .idl and
  xml_http_request_upload.h of Blink, Chromium 150.0.7871.323. Copyright 2004, 2006, 2008 Apple Inc., 2005-2007 Alexey
  Proskuryakov, 2007 Julien Chaffraix, 2008, 2011 Google Inc., 2012 Intel Corporation; Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.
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
  { The states, as readyState gives them. }
  kUnsent = 0;
  kOpened = 1;
  kHeadersReceived = 2;
  kLoading = 3;
  kDone = 4;

type
  { One request, which can be used again after it has finished. Each open begins a new round. }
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
    { Asked are the headers that the script has set, and Forced the type of overrideMimeType. }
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

  { xhr.upload, which gets the events about what is sent. }
  TUpload = class(TEventTarget)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

  { The answer comes in a task, as late as the server would need. Round tells whether anybody still waits for it. }
  TAnswerTask = class(TTask)
  public
    Request: TXMLHttpRequest;
    Round: LongInt;
    IsThere, IsLate: Boolean;
    { it was still on its way when send returned }
    IsComing: Boolean;
    Asked: TFetchRequest;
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

{ Nothing is left of the last answer. }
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

{ Every change of the state can be heard. }
procedure TXMLHttpRequest.SetState(Value: LongInt);
begin
  State := Value;
  Fire('readystatechange');
end;

{ error, timeout or abort: the state is done, there is no answer, and first the upload and then the request itself is
  told. }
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

{ The answer is there. Goes through all states up to done with their events. Any of these can call a script that aborts
  or opens the request anew; then the round is another one, and nothing more is sent. }
procedure TXMLHttpRequest.Finish;
var
  Mine: LongInt;
  Size: Int64;
begin
  Mine := Round;
  Size := Length(Answer.Body);
  { A synchronous one goes to the end at once. }
  if IsAsync then
  begin
    SetState(kHeadersReceived);
    if (Mine <> Round) then
      Exit;
    { Without any bytes it is never loading. }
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

{ The page is stopped. }
procedure TAnswerTask.Abort;
begin
  Cancel;
  if Request.Round = Round then
    Request.Abort;
end;

{ First the events of the upload, which are over by now, and then those of the answer. }
procedure TAnswerTask.Run;
begin
  if (Request.Round <> Round) or Request.Window.Holds(Self) then
    Exit;
  if IsComing then
  begin
    { somebody else may have taken the answer }
    if FetchLater(Asked, Self) then
      Exit;
    IsThere := Fetch(Asked, Answer);
  end;
  { The answer would have come after the timeout. }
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

{ The type that overrideMimeType has set goes before that of the server. Without any it is XML. }
function TXMLHttpRequest.MimeType: RawByteString;
begin
  if Forced <> '' then
    Result := MimeTypeOf(Forced)
  else
    Result := Answer.MimeType;
  if Result = '' then
    Result := 'text/xml';
end;

{ The bytes as text. How they are encoded is said by overrideMimeType, the server or, for XML, the text itself. }
function TXMLHttpRequest.Text: UnicodeString;
var
  A: TFetched;
  I: LongInt;
begin
  if not HasAnswer or (State < kLoading) then
    Exit('');
  A := Answer;
  { As if the server had sent this type. If it has no charset, that of the server stays. }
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

{ The parser of XML puts such an element into a document that it could not read to its end. }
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

{ For responseXML. HTML is only read if the script has asked for a document. nil if there is none. }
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

{ The request that the script has called. }
function This(C: TCall): TXMLHttpRequest; inline;
begin
  Result := TXMLHttpRequest(C.This);
end;

{ new XMLHttpRequest() }
procedure NewXHR(C: TCall);
var
  R: TXMLHttpRequest;
begin
  R := TXMLHttpRequest.Create;
  R.Window := WindowOfRealm(C.Realm);
  C.Return(R);
end;

{ Always the same object. }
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

{ Synchronous requests cannot have one. }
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

{ C.Int is less than 0 if the word is none of those that there are; then nothing happens. }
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

{ xhr.open(): checks all that it is given, and only then begins a new round. }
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
  { A synchronous request in a page may not have what is new. }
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
  { What is still on its way for the last one is of no interest any more. }
  Inc(R.Round);
  R.IsAsync := not C.Has(2) or C.Flag(2);
  R.Method := Narrowed(C.Text(0));
  { These are sent in capitals, however the script has written them. Other names stay as they are. }
  for Known in ['DELETE', 'GET', 'HEAD', 'OPTIONS', 'POST', 'PUT'] do
    if SameText(Known, R.Method) then
      R.Method := Known;
  R.Url := Address;
  R.Asked := nil;
  R.Forced := '';
  R.IsSent := False;
  R.IsFailed := False;
  R.Forget;
  { If it was open before, the state does not change, and so there is no event. }
  WasOpened := R.State = kOpened;
  R.State := kOpened;
  if not WasOpened then
    R.Fire('readystatechange');
end;

{ xhr.setRequestHeader(). Twice the same name puts the values together, and headers that only the browser may set are
  passed over. }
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

{ A document can be sent, too. }
function SerializedText(D: TDocument): UnicodeString;
begin
  if D.IsXML then
    Result := XMLOf(D, False)
  else
    Result := HTMLOf(D, True);
end;

{ xhr.send(): makes the request with its body, and either waits for the answer or leaves it to a task. }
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
  { GET and HEAD have no body. }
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
    { Only if the script has not said what it is. }
    if (MimeType <> '') and not FindHeader(Request.Headers, 'Content-Type', Before) then
      AddHeader(Request.Headers, 'Content-Type', MimeType);
  end;
  { Who asks. Cookies go along to the same origin, or with withCredentials to all. }
  Request.Origin := RawByteString(R.Window.Origin);
  Request.Referrer := PageThatAsks(R.Window);
  Request.Asker := CookieAskerOf(R.Window);
  Request.ReferrerPolicy := R.Window.ReferrerPolicy;
  Request.Mode := TFetchMode.kCors;
  Request.Credentials := TFetchCredentials.kSameOrigin;
  if R.WithCredentials then
    Request.Credentials := TFetchCredentials.kInclude;
  R.IsSent := True;
  R.IsFailed := False;
  { The events at the start can call scripts, which may have aborted it by now. }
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
    Task.Asked := Request;
    Task.IsComing := FetchLater(Request, Task);
    if Task.IsComing then
    begin
      R.Window.NoteLoad(Task);
      if R.Timeout > 0 then
      begin
        { if this one runs first, the answer comes too late }
        Task := TAnswerTask.Create;
        Task.Request := R;
        Task.Round := R.Round;
        Task.IsLate := True;
        PostTask(Task, R.Timeout);
      end;
      Exit;
    end;
    { It is got at once, and told only after as long as it would have taken. }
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
  { A synchronous one: the answer is there when send returns, or it throws. }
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

{ Events are sent only if something was on its way. }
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

{ responseURL, without the part behind the #. }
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

{ responseText is only for texts. }
procedure GetText(C: TCall);
begin
  if (This(C).ResponseType <> '') and (This(C).ResponseType <> 'text') then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The value is only accessible if the object''s ''responseType'' is ' +
      ''''' or ''text'' (was ''' + This(C).ResponseType + ''').')
  else
    C.ReturnText(This(C).Text);
end;

{ The document is read once; asking again gives the same object. }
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

{ responseXML }
procedure GetXML(C: TCall);
begin
  if (This(C).ResponseType <> '') and (This(C).ResponseType <> 'document') then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The value is only accessible if the object''s ''responseType'' is ' +
      ''''' or ''document'' (was ''' + This(C).ResponseType + ''').')
  else
    GetDocument_(C);
end;

{ xhr.response: what it is depends on responseType. All but a text is made once and kept. }
procedure GetResponse(C: TCall);
var
  R: TXMLHttpRequest;
  V: TTagged;

  { JSON is always in UTF-8. Text that is no JSON is null, and no error. }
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

{ Those that the page may see: of another origin only a few, unless the server allows more. }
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

{ A line for each, in the order of the alphabet. }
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

{ overrideMimeType. What is no type at all is one of bytes. }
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
