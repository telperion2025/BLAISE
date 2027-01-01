{ blink.worker_global_scope - the global object of a worker, how its script comes, and importScripts(). After
  core/workers/worker_global_scope.*, dedicated_worker_global_scope.*, shared_worker_global_scope.* of Blink, Chromium
  150.0.7871.323. Copyright 2008, 2009 Apple Inc., 2009, 2011 Google Inc., The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt and LICENSE.

  What is different here:
  - A worker has no thread. Its tasks run between those of the pages, with a global object of their own, so one that
    never ends stops everything.
  - It is a window without a frame, whose document no script can see: that has the address, and whatever works for a
    window works here too. }
unit blink.worker_global_scope;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  url.gurl, v8.objects, blink.event, blink.event_loop, blink.fetcher, blink.heap, blink.local_frame, blink.message_port;

type
  { The global object of a worker. }
  TWorkerScope = class(TDOMWindow)
  private
    FInterface: LongInt;
    { messages that came before its script had run }
    FWaiting: array of TMessage;
  public
    Name: UnicodeString;
    IsModule: Boolean;
    { with which it gets its modules }
    Credentials: TFetchCredentials;
    IsClosed, HasRun: Boolean;
    { it lives as long as one of them is shown }
    Owners: array of TDOMWindow;
    { a Worker, or nil if several pages share this one }
    Worker: TEventTarget;
    constructor Create(AInterface: LongInt; Owner: TDOMWindow; const Url: TGURL);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsShown: Boolean; override;
    { what no listener here has dealt with goes to the worker, and then to its page }
    function PassError(Event: TEvent): Boolean; override;
    { the event message, once the script has run }
    procedure Take(const Message: TMessage);
    { gets the script and runs it. False if there is none. Delay: how long that should have taken }
    function Load(const Url: TGURL; out Delay: Double): Boolean;
    procedure Run;
  private
    { Its script: a text or a module, from when it is loaded until it runs. If the module is broken, FError is what it
      threw. }
    FText: UnicodeString;
    FModule: TTagged;
    FIsBroken: Boolean;
    FError: TTagged;
  end;

  { sends Event to Target, or for a worker what somebody has said to it }
  TWorkerTask = class(TTask)
  public
    Window: TDOMWindow;
    Target: TEventTarget;
    Event: TEvent;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

{ tells Target, later. Window is that of Target }
procedure PostEvent(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
procedure RegisterWorkerScopes;

implementation

uses
  SysUtils, v8.bootstrapper, v8.roots, blink.dom, blink.dom_window, blink.idl,
  blink.modulator, blink.reflection, blink.script_controller, blink.text_resource_decoder, blink.v8_binding;

{ An error goes from the worker to the page. What was thrown stays behind, as it is an object of the worker. }
function CopyOfError(Event: TEvent): TEvent;
const
  kTexts: array[0..1] of PAnsiChar = ('message', 'filename');
  kNumbers: array[0..1] of PAnsiChar = ('lineno', 'colno');
var
  I: LongInt;
begin
  Result := TEvent.CreateOf(iErrorEvent, 'error', False, True);
  for I := 0 to 1 do
  begin
    Result.Fields.PutText(kTexts[I], Event.Fields.FieldText(kTexts[I]));
    Result.Fields.PutNumber(kNumbers[I], Event.Fields.FieldNumber(kNumbers[I]));
  end;
  Result.Fields.PutValue('error', NullValue);
end;

procedure TWorkerTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Target);
  Visitor.Trace(Event);
end;

{ The page may be gone by now. }
procedure TWorkerTask.Run;
var
  W: TDOMWindow;
begin
  if not Window.IsShown then
    Exit;
  { an error that nobody has dealt with is one of the page now }
  if Target.DispatchEvent(Event) and (Event.IdlInterface = iErrorEvent) then
  begin
    W := Window;
    Event := CopyOfError(Event);
    if W.DispatchEvent(Event) and not W.PassError(Event) and Assigned(TellError) then
      TellError(W, UndefinedValue, Event.Fields.Field('message').Text);
  end;
end;

{ What a worker and its page say to each other always arrives a little later, as if they ran side by side. }
procedure PostEvent(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
var
  T: TWorkerTask;
begin
  T := TWorkerTask.Create;
  T.Window := Window;
  T.Target := Target;
  T.Event := Event;
  PostTask(T);
end;

{ --- TWorkerScope --- }

{ Makes the global object, and a document that nobody sees, which has the address of the script. }
constructor TWorkerScope.Create(AInterface: LongInt; Owner: TDOMWindow; const Url: TGURL);
var
  D: TDocument;
begin
  inherited Create;
  FInterface := AInterface;
  Owners := [Owner];
  Realm := TRealm.Create(Self, 0, Owner.Realm.IsSecure, AInterface);
  D := TDocument.Create;
  D.DocumentInterface := iHTMLDocument;
  D.ContentType := 'text/html';
  D.CharacterSet := 'UTF-8';
  D.Url := UrlText(Url);
  D.Realm := Realm;
  D.Window := Self;
  Document := D;
  Stage := TLoadStage.kLoaded;
  ReadyState := TReadyState.kComplete;
  { Where it belongs: a script within its own address belongs to nobody, and one made by a script to the page that did
    it. }
  if Url.SchemeIs('data') then
    Origin := 'null'
  else if Url.SchemeIs('blob') then
    Origin := Owner.Origin
  else
    Origin := OriginText(Url);
  ReferrerPolicy := Owner.ReferrerPolicy;
end;

procedure TWorkerScope.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Worker);
  for I := 0 to High(Owners) do
    Visitor.Trace(Owners[I]);
  for I := 0 to High(FWaiting) do
    TraceMessage(FWaiting[I], Visitor);
  Visitor.TraceValue(FModule);
  Visitor.TraceValue(FError);
end;

function TWorkerScope.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

{ It runs as long as one of the pages that use it is there. }
function TWorkerScope.IsShown: Boolean;
var
  W: TDOMWindow;
begin
  if not IsClosed then
    for W in Owners do
      if W.IsShown then
        Exit(True);
  Result := False;
end;

{ What no listener here has dealt with goes to the object in the page. A worker that is shared has none. }
function TWorkerScope.PassError(Event: TEvent): Boolean;
begin
  Result := Worker <> nil;
  if Result then
    PostEvent(Owners[0], Worker, CopyOfError(Event));
end;

{ Messages may come before the script has set its listener, so they wait until it has run. }
procedure TWorkerScope.Take(const Message: TMessage);
begin
  if HasRun then
    PostEvent(Self, Self, MessageEvent(Realm, Message, '', nil))
  else
    Insert(Message, FWaiting, Length(FWaiting));
end;

{ a script from the net has to say that it is one }
function IsScript(const Answer: TFetched): Boolean;
begin
  Result := Answer.IsOk and (not Answer.Url.SchemeIsHTTPOrHTTPS or IsJavaScriptMimeType(Answer.MimeType));
end;

{ always UTF-8, whatever the answer says }
function TextOfScript(var Answer: TFetched): UnicodeString;
begin
  Answer.Headers := nil;
  Result := Answer.Text(TResourceContentType.kPlainText, 'UTF-8');
end;

{ A request that comes from W. }
function RequestFor(W: TDOMWindow; const Url: TGURL): TFetchRequest;
begin
  Result := TFetchRequest.Get(Url);
  Result.Origin := RawByteString(W.Origin);
  Result.Referrer := PageThatAsks(W);
  Result.Asker := CookieAskerOf(W);
  Result.ReferrerPolicy := W.ReferrerPolicy;
end;

{ The script has to be of the same origin as the page, or within its address. Module graphs are fetched with all that
  they need. }
function TWorkerScope.Load(const Url: TGURL; out Delay: Double): Boolean;
var
  Before: Double;
  Request: TFetchRequest;
  Answer: TFetched;
  Policy: RawByteString;
begin
  Before := SumOfDelays;
  if IsModule then
  begin
    Request := RequestFor(Owners[0], Url);
    Request.Mode := TFetchMode.kSameOrigin;
    if Url.SchemeIs('data') or Url.SchemeIs('blob') then
      Request.Mode := TFetchMode.kAny;
    Request.Credentials := Credentials;
    FModule := FetchModuleGraph(Self, Request, FIsBroken, FError);
    Result := (FModule <> 0) or FIsBroken;
  end
  else
  begin
    Request := RequestFor(Owners[0], Url);
    Request.Mode := TFetchMode.kSameOrigin;
    if Url.SchemeIs('data') or Url.SchemeIs('blob') then
      Request.Mode := TFetchMode.kAny;
    Result := Fetch(Request, Answer) and IsScript(Answer);
    if Result then
    begin
      { What comes with the script counts for the worker, as it does for a page. }
      if FindHeader(Answer.Headers, 'Referrer-Policy', Policy) then
        ReferrerPolicy := TakePolicy(Policy);
      { What follows # is never sent, so the answer does not have it. The worker can see it. }
      if Url.HasRef and not Answer.Url.HasRef then
        Answer.Url := Url;
      Document.Url := UrlText(Answer.Url);
      FText := TextOfScript(Answer);
    end;
  end;
  Delay := SumOfDelays - Before;
end;

{ Runs the script, and then delivers what has waited. }
procedure TWorkerScope.Run;
var
  Value: TTagged;
  M: TMessage;
begin
  StartTime := LoopTime;
  if not IsModule then
    RunClassicScript(Self, FText, Document.Url, Value)
  else if FIsBroken then
    ReportError(Realm, FError)
  else
    RunModule(Self, FModule);
  FText := '';
  HasRun := True;
  for M in FWaiting do
    Take(M);
  FWaiting := nil;
end;

{ --- for scripts --- }

{ A call such as postMessage() has no object in front of it. }
function This(C: TCall): TWorkerScope;
begin
  if C.This is TWorkerScope then
    Result := TWorkerScope(C.This)
  else
    Result := TWorkerScope(WindowOfRealm(C.Realm));
end;

procedure GetSelf(C: TCall); begin C.ReturnValue(This(C).Realm.GlobalProxy); end;
procedure GetLocation(C: TCall); begin C.Return(PartOf(This(C), iWorkerLocation)); end;
procedure GetNavigator(C: TCall); begin C.Return(PartOf(This(C), iWorkerNavigator)); end;
procedure GetOrigin(C: TCall); begin C.ReturnText(This(C).Origin); end;
procedure GetName(C: TCall); begin C.ReturnText(This(C).Name); end;
{ close(): the task that runs goes on to its end, and then nothing more happens. }
procedure CloseScope(C: TCall); begin This(C).IsClosed := True; end;

{ importScripts(): runs scripts at once, one after the other. This is only possible because a worker may wait. }
procedure ImportScripts(C: TCall);
var
  W: TWorkerScope;
  Urls: array of TGURL;
  I: LongInt;
  Answer: TFetched;
begin
  W := This(C);
  if W.IsModule then
  begin
    C.ThrowType('Module scripts don''t support importScripts().');
    Exit;
  end;
  Urls := nil;
  SetLength(Urls, C.Count);
  { All addresses are looked at before the first one is fetched. }
  for I := 0 to C.Count - 1 do
  begin
    Urls[I] := CompleteUrl(W.Document, C.Text(I));
    if not Urls[I].IsValid then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The URL ''' + C.Text(I) + ''' is invalid.');
      Exit;
    end;
  end;
  for I := 0 to High(Urls) do
  begin
    if not Fetch(RequestFor(W, Urls[I]), Answer) or not IsScript(Answer) then
    begin
      C.Throw(TDOMExceptionCode.kNetworkError, 'The script at ''' + UrlText(Urls[I]) + ''' failed to load.');
      Exit;
    end;
    { what it throws goes to the one that called }
    RunScript(NewText(TextOfScript(Answer)), NewText(UrlText(Urls[I])));
  end;
end;

{ postMessage() in a worker: it arrives at the object Worker in the page. }
procedure PostToPage(C: TCall);
var
  W: TWorkerScope;
  M: TMessage;
begin
  W := This(C);
  if MakeMessage(C, W.Owners[0].Realm, TransferOf(C, 1), M) then
    PostEvent(W.Owners[0], W.Worker, MessageEvent(W.Owners[0].Realm, M, '', nil));
end;

procedure RegisterWorkerScopes;
begin
  Getter(WorkerGlobalScope_self, GetSelf);
  Getter(WorkerGlobalScope_location, GetLocation);
  Getter(WorkerGlobalScope_navigator, GetNavigator);
  Getter(WorkerGlobalScope_origin, GetOrigin);
  Method(WorkerGlobalScope_importScripts, ImportScripts);
  Getter(DedicatedWorkerGlobalScope_name, GetName);
  Method(DedicatedWorkerGlobalScope_postMessage, PostToPage);
  Method(DedicatedWorkerGlobalScope_close, CloseScope);
  Getter(SharedWorkerGlobalScope_name, GetName);
  Method(SharedWorkerGlobalScope_close, CloseScope);
end;

end.
