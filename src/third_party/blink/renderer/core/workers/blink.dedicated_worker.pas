{ blink.dedicated_worker - Worker and SharedWorker, as a page sees them. After core/workers/abstract_worker.*,
  dedicated_worker.*, shared_worker.* of Blink, Chromium 150.0.7871.323. Copyright 2008-2010 Apple Inc., 2009 Google
  Inc., The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt and LICENSE.
  What is different here: see blink.worker_global_scope. A shared worker ends with the last of its pages. }
unit blink.dedicated_worker;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterWorkers;

implementation

uses
  url.gurl, v8.objects, v8.roots, blink.event, blink.event_loop, blink.fetcher, blink.heap, blink.idl,
  blink.local_frame,
  blink.message_port, blink.reflection, blink.script_wrappable, blink.v8_binding, blink.worker_global_scope;

type
  { What a script in the page sees: a Worker or a SharedWorker. The worker itself is Scope. }
  TWorker = class(TEventTarget)
  public
    Window: TDOMWindow;
    Scope: TWorkerScope;
    { of a shared one }
    Port: TMessagePort;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

  { gets the script and runs it }
  TStartTask = class(TTask)
  public
    Scope: TWorkerScope;
    Url: TGURL;
    HasScript, IsThere: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { of one that is shared }
  TSharedScope = class(TWorkerScope)
  public
    { Origin, address and name. Whoever asks for the same three gets the same worker. }
    Key: UnicodeString;
    { Its script could not be had. }
    IsMissing: Boolean;
    { The objects in all pages that use it. }
    Users: array of TWorker;
    { their other ends, until the script has run }
    Ports: array of TMessagePort;
    procedure Trace(Visitor: TVisitor); override;
    procedure Tell(Port: TMessagePort);
  end;

  { All shared workers that there are. }
  TSharedScopes = class(TGarbageCollected)
  public
    Items: array of TSharedScope;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Shared: TPersistent<TSharedScopes>;

procedure TWorker.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Scope);
  Visitor.Trace(Port);
end;

function TWorker.IdlInterface: LongInt;
begin
  if Port <> nil then
    Result := iSharedWorker
  else
    Result := iWorker;
end;

function TWorker.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

procedure TSharedScope.Trace(Visitor: TVisitor);
var
  U: TWorker;
  P: TMessagePort;
begin
  inherited Trace(Visitor);
  for U in Users do
    Visitor.Trace(U);
  for P in Ports do
    Visitor.Trace(P);
end;

{ A page is there: the event connect, with the port through which the two talk. }
procedure TSharedScope.Tell(Port: TMessagePort);
var
  E: TEvent;
  M: TMessage;
begin
  M.IsBroken := False;
  M.Data := EmptyString;
  M.Ports := [Port];
  E := MessageEvent(Realm, M, '', Port);
  E.EventType := 'connect';
  PostEvent(Self, Self, E);
end;

procedure TSharedScopes.Trace(Visitor: TVisitor);
var
  S: TSharedScope;
begin
  inherited Trace(Visitor);
  for S in Items do
    Visitor.Trace(S);
end;

procedure TStartTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Scope);
end;

{ Comes twice if the script takes some time: first it is fetched, and once the time for that is over, it runs. }
procedure TStartTask.Run;
var
  Delay: Double;
  U: TWorker;
  P: TMessagePort;
begin
  if not Scope.IsShown then
    Exit;
  if not HasScript then
  begin
    HasScript := True;
    IsThere := Scope.Load(Url, Delay);
    if Delay > 0 then
    begin
      PostTask(Self, Delay);
      Exit;
    end;
  end;
  { It runs, and then a shared worker hears of all pages that came in the meantime. }
  if IsThere then
  begin
    Scope.Run;
    if Scope is TSharedScope then
    begin
      for P in TSharedScope(Scope).Ports do
        TSharedScope(Scope).Tell(P);
      TSharedScope(Scope).Ports := nil;
    end;
    Exit;
  end;
  { No script: everybody who waits for it is told. }
  Scope.IsClosed := True;
  if Scope.Worker <> nil then
    Scope.Worker.Fire('error')
  else
  begin
    TSharedScope(Scope).IsMissing := True;
    for U in TSharedScope(Scope).Users do
      U.Fire('error');
  end;
end;

{ Where the script is. It has to be of the same origin as the page, or be within the address itself. }
function AddressOf(C: TCall; W: TDOMWindow; out Url: TGURL): Boolean;
begin
  Url := CompleteUrl(W.Document, C.Text(0));
  Result := False;
  if not Url.IsValid then
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid URL.')
  else if not Url.SchemeIs('data') and (OriginText(Url) <> W.Origin) and not Url.SchemeIs('blob') then
    C.Throw(TDOMExceptionCode.kSecurityError, 'Script at ''' + UrlText(Url) +
      ''' cannot be accessed from origin ''' + W.Origin + '''.')
  else
    Result := True;
end;

{ The script comes a moment later, so that the page can set its listeners. }
procedure Start(Scope: TWorkerScope; const Url: TGURL);
var
  T: TStartTask;
begin
  T := TStartTask.Create;
  T.Scope := Scope;
  T.Url := Url;
  PostTask(T);
end;

{ Whether cookies go along when a module is fetched. }
function CredentialsOf(Options: PIdlValue): TFetchCredentials;
var
  S: UnicodeString;
begin
  S := Options.FieldText('credentials');
  Result := TFetchCredentials.kSameOrigin;
  if S = 'omit' then
    Result := TFetchCredentials.kOmit
  else if S = 'include' then
    Result := TFetchCredentials.kInclude;
end;

{ new Worker(address, options). }
procedure NewWorker(C: TCall);
var
  W: TWorker;
  Url: TGURL;
begin
  W := TWorker.Create;
  W.Window := WindowOfRealm(C.Realm);
  if not AddressOf(C, W.Window, Url) then
    Exit;
  W.Scope := TWorkerScope.Create(iDedicatedWorkerGlobalScope, W.Window, Url);
  W.Scope.Worker := W;
  if C.Has(1) then
  begin
    W.Scope.Name := C.Args[1].FieldText('name');
    W.Scope.IsModule := C.Args[1].FieldText('type') = 'module';
    W.Scope.Credentials := CredentialsOf(C.Args[1]);
  end;
  Start(W.Scope, Url);
  C.Return(W);
end;

{ postMessage() of a Worker: the copy belongs to the worker at once. }
procedure PostToWorker(C: TCall);
var
  W: TWorker;
  M: TMessage;
begin
  W := TWorker(C.This);
  if MakeMessage(C, W.Scope.Realm, TransferOf(C, 1), M) and not W.Scope.IsClosed then
    W.Scope.Take(M);
end;

{ terminate(): nothing of it runs any more, not even what was already on its way. }
procedure Terminate(C: TCall); begin TWorker(C.This).Scope.IsClosed := True; end;

{ new SharedWorker(address, name or options). }
procedure NewSharedWorker(C: TCall);
var
  W: TWorker;
  S, Found: TSharedScope;
  Channel: TMessageChannel;
  Url: TGURL;
  Name, Key: UnicodeString;
  IsModule: Boolean;
  Credentials: TFetchCredentials;
begin
  W := TWorker.Create;
  W.Window := WindowOfRealm(C.Realm);
  { The page keeps one end of the channel, and the worker gets the other. }
  Channel := TMessageChannel.Create(C.Realm);
  W.Port := Channel.Port1;
  { Without an origin there is nobody to share it with. }
  if W.Window.Origin = 'null' then
  begin
    C.Throw(TDOMExceptionCode.kSecurityError, 'Access to shared workers is denied to origin ''null''.');
    Exit;
  end;
  if not AddressOf(C, W.Window, Url) then
    Exit;
  Name := '';
  IsModule := False;
  Credentials := TFetchCredentials.kSameOrigin;
  if C.Has(1) then
    if C.Args[1].Kind = TIdlKind.kDictionary then
    begin
      Name := C.Args[1].FieldText('name');
      IsModule := C.Args[1].FieldText('type') = 'module';
      Credentials := CredentialsOf(C.Args[1]);
    end
    else
      Name := C.Text(1);
  C.Return(W);
  if Shared.Obj = nil then
    Shared.Obj := TSharedScopes.Create;
  { Is there one already? }
  Key := W.Window.Origin + #0 + UrlText(Url) + #0 + Name;
  Found := nil;
  for S in Shared.Obj.Items do
    if (S.Key = Key) and S.IsShown then
      Found := S;
  { No: this page starts it. }
  if Found = nil then
  begin
    Found := TSharedScope.Create(iSharedWorkerGlobalScope, W.Window, Url);
    Found.Key := Key;
    Found.Name := Name;
    Found.IsModule := IsModule;
    Found.Credentials := Credentials;
    Insert(Found, Shared.Obj.Items, 0);
    Start(Found, Url);
  end
  { There is one of the same name, but it was started in another way. }
  else if Found.IsModule <> IsModule then
  begin
    PostEvent(W.Window, W, TEvent.Create('error'));
    Exit;
  end
  else
    Insert(W.Window, Found.Owners, Length(Found.Owners));
  W.Scope := Found;
  Insert(W, Found.Users, Length(Found.Users));
  { From here on this end is the business of the worker. }
  Channel.Port2.Realm := Found.Realm;
  if Found.HasRun then
    Found.Tell(Channel.Port2)
  else
    Insert(Channel.Port2, Found.Ports, Length(Found.Ports));
end;

procedure GetPort(C: TCall); begin C.Return(TWorker(C.This).Port); end;

procedure RegisterWorkers;
begin
  Method(Worker_constructor, NewWorker);
  Method(Worker_postMessage, PostToWorker);
  Method(Worker_terminate, Terminate);
  Method(SharedWorker_constructor, NewSharedWorker);
  Getter(SharedWorker_port, GetPort);
end;

end.
