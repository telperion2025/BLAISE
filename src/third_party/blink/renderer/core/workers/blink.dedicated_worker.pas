{ blink.dedicated_worker - Worker and SharedWorker, as a page sees them. After core/workers/abstract_worker.*,
  dedicated_worker.*, shared_worker.* of Blink, Chromium 150.0.7871.323. Copyright 2008-2010 Apple Inc., 2009 Google
  Inc., The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see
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
    Key: UnicodeString;
    IsMissing: Boolean;
    Users: array of TWorker;
    { their other ends, until the script has run }
    Ports: array of TMessagePort;
    procedure Trace(Visitor: TVisitor); override;
    procedure Tell(Port: TMessagePort);
  end;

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

{ a page is there: the event connect }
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

{ False if it threw }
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

procedure Start(Scope: TWorkerScope; const Url: TGURL);
var
  T: TStartTask;
begin
  T := TStartTask.Create;
  T.Scope := Scope;
  T.Url := Url;
  PostTask(T);
end;

{ of the options }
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

procedure PostToWorker(C: TCall);
var
  W: TWorker;
  M: TMessage;
begin
  W := TWorker(C.This);
  if MakeMessage(C, W.Scope.Realm, TransferOf(C, 1), M) and not W.Scope.IsClosed then
    W.Scope.Take(M);
end;

procedure Terminate(C: TCall); begin TWorker(C.This).Scope.IsClosed := True; end;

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
  Channel := TMessageChannel.Create(C.Realm);
  W.Port := Channel.Port1;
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
  Key := W.Window.Origin + #0 + UrlText(Url) + #0 + Name;
  Found := nil;
  for S in Shared.Obj.Items do
    if (S.Key = Key) and S.IsShown then
      Found := S;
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
  else if Found.IsModule <> IsModule then
  begin
    PostEvent(W.Window, W, TEvent.Create('error'));
    Exit;
  end
  else
    Insert(W.Window, Found.Owners, Length(Found.Owners));
  W.Scope := Found;
  Insert(W, Found.Users, Length(Found.Users));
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
