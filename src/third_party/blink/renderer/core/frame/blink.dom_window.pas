{ blink.dom_window - what scripts can ask a window and its document for, as far as it is not about nodes: the address,
  what was before, timers, messages, writing into the page. After Chromium 150's
  third_party/blink/renderer/core/frame/local_dom_window.*, dom_window.*, location.*, history.*, navigator.*, screen.*,
  dom_timer.*, core/dom/document.*, core/timing/performance.* and scripted_animation_controller.*. Copyright 2006-2010
  Apple Inc., 2008 Nokia, 2009-2012 Google Inc., The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Nobody asks before a page is left, and alert() and the like only tell the program that has the page.
}
unit blink.dom_window;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, blink.heap, blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.dom_origin,
  blink.local_frame;

type
  { of an interface that has nothing but what its window has: Location, History, Navigator, Screen and others }
  TWindowPart = class(TEventTarget)
  private
    FInterface: LongInt;
  public
    Window: TDOMWindow;
    constructor Create(AWindow: TDOMWindow; AInterface: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
  end;

  TDOMStringList = class(TScriptWrappable)
  public
    Items: TNameArray;
    constructor Create(const AItems: TNameArray);
    function IdlInterface: LongInt; override;
  end;

var
  { alert, confirm, prompt }
  Tell: function(Window: TDOMWindow; const Kind, Text, Fallback: UnicodeString; out Answer: UnicodeString): Boolean;
  { before the functions of requestAnimationFrame, and after them: what is new on the screen }
  BeforeFrame, AfterFrame: procedure(Window: TDOMWindow);
  { how large the page is shown }
  WindowWidth: LongInt = 800;
  WindowHeight: LongInt = 600;

function PartOf(Window: TDOMWindow; Interface_: LongInt): TWindowPart;
{ Target gets the event before the next functions of requestAnimationFrame }
procedure FireBeforeFrame(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
{ so that BeforeFrame and AfterFrame are called soon }
procedure RequestFrame(Window: TDOMWindow);
procedure WriteText(C: TCall; Document: TDocument; const Text: UnicodeString);
procedure RegisterWindows;

implementation

uses
  Math, SysUtils, url.gurl, url.url_canon, base.strings.string_view, base.time.time, v8.contexts, v8.dictionary,
  v8.isolate, v8.roots, v8.js_objects, v8.object_, v8.string_, v8.promise, blink.atomic_string, blink.cookie_jar,
  blink.string_functions, blink.idl, blink.event_loop,
  blink.fetcher, blink.qualified_name, blink.html_document_parser, blink.node_list, blink.reflection,
  blink.dom_methods, blink.structured_clone, blink.message_port, blink.script_controller, blink.script_loader,
  blink.dom_url, blink.dom_window_storage;

type
  TTimer = class(TTask)
  public
    Window: TDOMWindow;
    Id, Level: LongInt;
    IsRepeated: Boolean;
    Interval: Double;
    { a function, or a text }
    Callback: TTagged;
    Args: array of TTagged;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { aborts a signal when its time has come }
  TSignalTimer = class(TTask)
  public
    Window: TDOMWindow;
    Signal: TAbortSignal;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { all that waits for a time or the next picture }
  TTimers = class(TScriptWrappable)
  public
    List: array of TTimer;
    LastId, Level: LongInt;
    { requestAnimationFrame }
    FrameIds: array of LongInt;
    FrameCallbacks: array of TTagged;
    { events that wait for the next one }
    FrameTargets: array of TEventTarget;
    FrameEvents: array of TEvent;
    IsFrameAsked: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TPostTask = class(TTask)
  public
    Target: TDOMWindow;
    Source: TDOMWindow;
    { '*' if it does not matter }
    Wanted, Origin: UnicodeString;
    Message: TMessage;
    Sender: TDOMOrigin;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

{ --- origins --- }

{ the window that a window or a part of it belongs to }
function WindowAround(Obj: TScriptWrappable): TDOMWindow;
begin
  if Obj is TWindowPart then
    Result := TWindowPart(Obj).Window
  else
    Result := TDOMWindow(Obj);
end;

function IsOfOther(Viewer: TRealm; Obj: TScriptWrappable): Boolean;
var
  Mine, Its: TDOMWindow;
begin
  Mine := WindowOfRealm(Viewer);
  Its := WindowAround(Obj);
  if (Mine = Its) or (Mine = nil) then
    Exit(False);
  Result := not Mine.Security.MayAccess(Its.Security);
end;

procedure Deny(Viewer: TRealm);

  procedure Go;
  begin
    Throw(NewDOMException(TDOMExceptionCode.kSecurityError, 'Blocked a frame with origin "' +
      WindowOfRealm(Viewer).Origin + '" from accessing a cross-origin frame.'));
  end;

begin
  if not RunInRealm(Viewer, Go) then
    Throw(CaughtException);
end;

function NamedFrame(Realm: TRealm; const Name: UnicodeString; out Value: TTagged): Boolean;
var
  W: TDOMWindow;
  F: TFrame;
begin
  W := WindowOfRealm(Realm);
  if W.Frame <> nil then
    for F in W.Frame.Children do
      if (F.Name = Name) and (Name <> '') then
      begin
        Value := F.Proxy;
        Exit(True);
      end;
  Result := False;
end;

function RealmOfPart(Obj: TScriptWrappable): TRealm;
begin
  Result := nil;
  if Obj is TWindowPart then
    Result := TWindowPart(Obj).Window.Realm;
end;

{ --- TWindowPart --- }

constructor TWindowPart.Create(AWindow: TDOMWindow; AInterface: LongInt);
begin
  Window := AWindow;
  FInterface := AInterface;
end;

procedure TWindowPart.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

function TWindowPart.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

function TWindowPart.EventRealm: TRealm;
begin
  Result := Window.EventRealm;
end;

function PartOf(Window: TDOMWindow; Interface_: LongInt): TWindowPart;
var
  Name: UnicodeString;
begin
  Name := UnicodeString(kIdlInterfaces[Interface_].Name);
  Result := TWindowPart(Window.Parts[Name]);
  if Result = nil then
  begin
    Result := TWindowPart.Create(Window, Interface_);
    Window.Parts[Name] := Result;
  end;
end;

constructor TDOMStringList.Create(const AItems: TNameArray);
begin
  Items := AItems;
end;

function TDOMStringList.IdlInterface: LongInt;
begin
  Result := iDOMStringList;
end;

function StringListLength(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TDOMStringList(Obj).Items);
end;

procedure StringListItem(C: TCall);
var
  L: TDOMStringList;
begin
  L := TDOMStringList(C.This);
  if (C.Int(0) >= 0) and (C.Int(0) < Length(L.Items)) then
    C.ReturnText(L.Items[C.Int(0)])
  else
    C.ReturnNull;
end;

procedure StringListCount(C: TCall); begin C.ReturnInt(Length(TDOMStringList(C.This).Items)); end;

procedure StringListContains(C: TCall);
var
  S: UnicodeString;
begin
  for S in TDOMStringList(C.This).Items do
    if S = C.Text(0) then
    begin
      C.ReturnFlag(True);
      Exit;
    end;
  C.ReturnFlag(False);
end;

function This_(C: TCall): TDOMWindow; inline;
begin
  if C.This is TDOMWindow then
    Result := TDOMWindow(C.This)
  else if C.This is TWindowPart then
    Result := TWindowPart(C.This).Window
  else
    Result := WindowOfRealm(C.Realm);
end;

{ of a document; nil if none shows it }
function Shown(C: TCall): TDOMWindow;
begin
  Result := WindowOf(TNode(C.This));
  if (Result <> nil) and (not Result.IsShown or (Result.Document <> TNode(C.This).GetDocument)) then
    Result := nil;
end;

{ --- timers --- }

procedure TTimers.Trace(Visitor: TVisitor);
var
  T: TTimer;
  V: TTagged;
  I: LongInt;
begin
  inherited Trace(Visitor);
  for T in List do
    Visitor.Trace(T);
  for V in FrameCallbacks do
    Visitor.TraceValue(V);
  for I := 0 to High(FrameEvents) do
  begin
    Visitor.Trace(FrameTargets[I]);
    Visitor.Trace(FrameEvents[I]);
  end;
end;

function TimersOf(Window: TDOMWindow): TTimers;
begin
  Result := TTimers(Window.Parts['timers']);
  if Result = nil then
  begin
    Result := TTimers.Create;
    Window.Parts['timers'] := Result;
  end;
end;

procedure TTimer.Trace(Visitor: TVisitor);
var
  V: TTagged;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.TraceValue(Callback);
  for V in Args do
    Visitor.TraceValue(V);
end;

procedure Forget(Timers: TTimers; Id: LongInt);
var
  I: LongInt;
begin
  for I := 0 to High(Timers.List) do
    if Timers.List[I].Id = Id then
    begin
      Timers.List[I].Cancel;
      Delete(Timers.List, I, 1);
      Exit;
    end;
end;

procedure TTimer.Run;
var
  Timers: TTimers;
  Value: TTagged;
  T: TTimer;
begin
  if Window.Holds(Self) then
    Exit;
  Timers := TimersOf(Window);
  Timers.Level := Level;
  if not IsRepeated then
    Forget(Timers, Id);
  if IsString(Callback) then
    RunClassicScript(Window, ToUnicodeString(Callback), Window.Document.Url, Value)
  else
    CallAndReport(Window.Realm, Callback, Window.Realm.GlobalProxy, Args);
  Timers.Level := 0;
  if not IsRepeated then
    Exit;
  for T in Timers.List do
    if T = Self then
    begin
      Inc(Level);
      if (Level > 5) and (Interval < 4) then
        Interval := 4;
      PostTask(Self, Interval);
      Exit;
    end;
end;

procedure SetTimer(C: TCall; IsRepeated: Boolean);
var
  T: TTimer;
  Timers: TTimers;
  I: LongInt;
begin
  Timers := TimersOf(This_(C));
  T := TTimer.Create;
  T.Window := This_(C);
  T.IsRepeated := IsRepeated;
  T.Callback := C.Value(0);
  if (C.Args[0].Kind <> TIdlKind.kCallbackFunction) and (C.Args[0].Kind <> TIdlKind.kAny) then
    T.Callback := NewText(TextOf(C.Args[0]^));
  T.Interval := 0;
  if C.Has(1) then
    T.Interval := C.Int(1);
  if T.Interval < 0 then
    T.Interval := 0;
  T.Level := Timers.Level + 1;
  if (T.Level > 5) and (T.Interval < 4) then
    T.Interval := 4;
  for I := 2 to C.Count - 1 do
    Insert(C.Value(I), T.Args, Length(T.Args));
  Inc(Timers.LastId);
  T.Id := Timers.LastId;
  Insert(T, Timers.List, Length(Timers.List));
  PostTask(T, T.Interval);
  C.ReturnInt(T.Id);
end;

procedure TSignalTimer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Signal);
end;

procedure TSignalTimer.Run;

  procedure Go;
  begin
    Signal.Abort(NewDOMException(TDOMExceptionCode.kTimeoutError, 'signal timed out'));
  end;

begin
  if Window.IsShown then
    RunInRealm(Window.Realm, Go);
end;

procedure SignalTimeout(C: TCall);
var
  T: TSignalTimer;
begin
  T := TSignalTimer.Create;
  T.Window := WindowOfRealm(C.Realm);
  T.Signal := TAbortSignal.Create(C.Realm);
  PostTask(T, C.Number(0));
  C.Return(T.Signal);
end;

procedure SetTimeout_(C: TCall); begin SetTimer(C, False); end;
procedure SetInterval_(C: TCall); begin SetTimer(C, True); end;
procedure ClearTimer(C: TCall); begin Forget(TimersOf(This_(C)), C.Int(0)); end;

procedure FrameTask(Window: TDOMWindow);
var
  Timers: TTimers;
  Callbacks: array of TTagged;
  Ids: array of LongInt;
  I, Count: LongInt;
  Now: Double;
  Target: TEventTarget;
  Event: TEvent;
begin
  Timers := TimersOf(Window);
  Timers.IsFrameAsked := False;
  if not Window.IsRevealed then
  begin
    Window.IsRevealed := True;
    Window.DispatchEvent(TEvent.CreateOf(iPageRevealEvent, 'pagereveal'));
    if not Window.IsShown then
      Exit;
  end;
  if Assigned(BeforeFrame) then
    BeforeFrame(Window);
  Count := Length(Timers.FrameEvents);
  while (Count > 0) and Window.IsShown do
  begin
    Target := Timers.FrameTargets[0];
    Event := Timers.FrameEvents[0];
    Delete(Timers.FrameTargets, 0, 1);
    Delete(Timers.FrameEvents, 0, 1);
    Target.DispatchEvent(Event);
    Dec(Count);
  end;
  Now := Window.Now;
  { new ones are for the next time; they stay in the list so that they can be canceled }
  Ids := Copy(Timers.FrameIds);
  for I := 0 to High(Ids) do
  begin
    if (Timers.FrameIds = nil) or (Timers.FrameIds[0] <> Ids[I]) then
      Continue;
    Callbacks := Copy(Timers.FrameCallbacks, 0, 1);
    Delete(Timers.FrameIds, 0, 1);
    Delete(Timers.FrameCallbacks, 0, 1);
    CallAndReport(Window.Realm, Callbacks[0], UndefinedValue, [NewNumber(Now)]);
    if not Window.IsShown then
      Exit;
  end;
  if Assigned(AfterFrame) then
    AfterFrame(Window);
end;

procedure RequestFrame(Window: TDOMWindow);
var
  Timers: TTimers;
begin
  Timers := TimersOf(Window);
  if Timers.IsFrameAsked then
    Exit;
  Timers.IsFrameAsked := True;
  Window.Post(FrameTask, 16);
end;

procedure FireBeforeFrame(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
var
  Timers: TTimers;
begin
  Timers := TimersOf(Window);
  Insert(Target, Timers.FrameTargets, Length(Timers.FrameTargets));
  Insert(Event, Timers.FrameEvents, Length(Timers.FrameEvents));
  RequestFrame(Window);
end;

procedure AskFrame(C: TCall);
var
  Timers: TTimers;
begin
  Timers := TimersOf(This_(C));
  Inc(Timers.LastId);
  Insert(Timers.LastId, Timers.FrameIds, Length(Timers.FrameIds));
  Insert(C.Value(0), Timers.FrameCallbacks, Length(Timers.FrameCallbacks));
  RequestFrame(This_(C));
  C.ReturnInt(Timers.LastId);
end;

procedure CancelFrame(C: TCall);
var
  Timers: TTimers;
  I: LongInt;
begin
  Timers := TimersOf(This_(C));
  for I := 0 to High(Timers.FrameIds) do
    if Timers.FrameIds[I] = C.Int(0) then
    begin
      Delete(Timers.FrameIds, I, 1);
      Delete(Timers.FrameCallbacks, I, 1);
      Exit;
    end;
end;

type
  TIdleTask = class(TTimer)
  public
    procedure Run; override;
  end;

procedure TIdleTask.Run;
begin
  if Window.Holds(Self) then
    Exit;
  Forget(TimersOf(Window), Id);
  CallAndReport(Window.Realm, Callback, UndefinedValue, [Window.Realm.Wrap(TWindowPart.Create(Window,
    iIdleDeadline))]);
end;

procedure AskIdle(C: TCall);
var
  T: TIdleTask;
  Timers: TTimers;
begin
  Timers := TimersOf(This_(C));
  T := TIdleTask.Create;
  T.Window := This_(C);
  T.Callback := C.Value(0);
  Inc(Timers.LastId);
  T.Id := Timers.LastId;
  Insert(T, Timers.List, Length(Timers.List));
  PostTask(T, 1);
  C.ReturnInt(T.Id);
end;

procedure IdleTime(C: TCall); begin C.ReturnNumber(10); end;
procedure IdleIsLate(C: TCall); begin C.ReturnFlag(False); end;

{ --- the window itself --- }

procedure ReturnFrame(C: TCall; F: TFrame);
begin
  if (F = nil) or F.IsClosed then
    C.ReturnNull
  else
    C.ReturnValue(F.Proxy);
end;

procedure GetSelf(C: TCall); begin C.ReturnValue(This_(C).Realm.GlobalProxy); end;
procedure GetDocument(C: TCall); begin C.Return(This_(C).Document); end;

procedure GetName(C: TCall);
begin
  if This_(C).Frame <> nil then
    C.ReturnText(This_(C).Frame.Name)
  else
    C.ReturnText('');
end;

procedure SetName(C: TCall);
begin
  if This_(C).Frame <> nil then
    This_(C).Frame.Name := C.Text(0);
end;

procedure GetTop(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnNull
  else
    ReturnFrame(C, This_(C).Frame.Top);
end;

procedure GetParent(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnNull
  else if This_(C).Frame.Parent = nil then
    ReturnFrame(C, This_(C).Frame)
  else
    ReturnFrame(C, This_(C).Frame.Parent);
end;

procedure GetOpener(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnNull
  else
    ReturnFrame(C, This_(C).Frame.Opener);
end;

{ null makes it forget; anything else is an ordinary property }
procedure SetOpener(C: TCall);
begin
  if C.Value(0) = NullValue then
  begin
    if This_(C).Frame <> nil then
      This_(C).Frame.Opener := nil;
  end
  else
    CreateDataProperty(C.ThisValue, KeyOfName(InternalizeAscii('opener')), C.Value(0),
      TShouldThrow.kThrowOnError);
end;

procedure GetFrameElement(C: TCall);
begin
  if (This_(C).Frame = nil) or (This_(C).Frame.Parent = nil) or
    IsForeign(CallerRealm, This_(C).Frame.Parent.Window) then
    C.ReturnNull
  else
    C.Return(This_(C).Frame.Owner);
end;

procedure GetClosed(C: TCall); begin C.ReturnFlag((This_(C).Frame = nil) or This_(C).Frame.IsClosed or
  This_(C).Frame.IsClosing); end;

procedure GetLength(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnInt(0)
  else
    C.ReturnInt(Length(This_(C).Frame.Children));
end;

procedure GetStatus(C: TCall);
var
  L: TDOMStringList;
begin
  L := TDOMStringList(This_(C).Parts['status']);
  if L = nil then
    C.ReturnText('')
  else
    C.ReturnText(L.Items[0]);
end;

procedure SetStatus(C: TCall);
begin
  This_(C).Parts['status'] := TDOMStringList.Create([C.Text(0)]);
end;

procedure GetOrigin(C: TCall); begin C.ReturnText(This_(C).Origin); end;
procedure GetTrue(C: TCall); begin C.ReturnFlag(True); end;
procedure GetIsKeyed(C: TCall); begin C.ReturnFlag(This_(C).Security.IsKeyed); end;
procedure GetFalse(C: TCall); begin C.ReturnFlag(False); end;
procedure GetZero(C: TCall); begin C.ReturnInt(0); end;
procedure GetNothing(C: TCall); begin C.ReturnNull; end;
procedure DoNothing(C: TCall); begin end;

{ of the window of the browser, or its place }
procedure GetOuter(C: TCall);
var
  F: TFrame;
  Value: LongInt;
begin
  Value := 0;
  if This_(C).Frame <> nil then
  begin
    F := This_(C).Frame.Top;
    case C.Member.Code of
      Window_outerWidth:
        if F.Width > 0 then
          Value := F.Width
        else
          Value := WindowWidth;
      Window_outerHeight:
        if F.Width > 0 then
          Value := F.Height
        else
          Value := WindowHeight;
      Window_screenX, Window_screenLeft: Value := F.ScreenX;
      Window_screenY, Window_screenTop: Value := F.ScreenY;
    end;
  end;
  C.ReturnInt(Value);
end;

procedure GetWidth(C: TCall); begin C.ReturnInt(WindowWidth); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(WindowHeight); end;
procedure GetOne(C: TCall); begin C.ReturnInt(1); end;
procedure GetSecure(C: TCall); begin C.ReturnFlag(C.Realm.IsSecure); end;

procedure GetEvent(C: TCall);
begin
  if C.Realm.CurrentEvent = nil then
    C.ReturnValue(UndefinedValue)
  else
    C.Return(C.Realm.CurrentEvent);
end;

{ locationbar and the others }
procedure GetBar(C: TCall);
var
  Name: UnicodeString;
begin
  Name := 'bar ' + UnicodeString(C.Member.Name);
  if This_(C).Parts[Name] = nil then
    This_(C).Parts[Name] := TWindowPart.Create(This_(C), iBarProp);
  C.Return(This_(C).Parts[Name]);
end;

procedure GetBarVisible(C: TCall);
begin
  C.ReturnFlag((This_(C).Frame <> nil) and not This_(C).Frame.Top.IsPopup);
end;


{ with the two properties that keep others from saying what it is as a text or a number }
procedure ReturnLocation(C: TCall; Window: TDOMWindow);
var
  Location, Method: TTagged;
  Name: TTagged;
begin
  if Window.Parts['Location'] = nil then
  begin
    Location := Window.Realm.Wrap(PartOf(Window, iLocation));
    Name := InternalizeAscii('valueOf');
    Method := GetProperty(NativeOf(Window.Realm.Context, TNativeSlot.sObjectPrototype), Name);
    AddProperty(Location, KeyOfName(Name), Method, kDontEnum or kReadOnly or kDontDelete);
    AddProperty(Location, KeyOfName(Sym[yToPrimitive]), UndefinedValue, kDontEnum or kReadOnly or kDontDelete);
  end;
  C.Return(PartOf(Window, iLocation));
end;

procedure GetLocation(C: TCall); begin ReturnLocation(C, This_(C)); end;
procedure GetHistory(C: TCall); begin C.Return(PartOf(This_(C), iHistory)); end;
procedure GetNavigator(C: TCall); begin C.Return(PartOf(This_(C), iNavigator)); end;
procedure GetScreen(C: TCall); begin C.Return(PartOf(This_(C), iScreen)); end;
procedure GetPerformance(C: TCall); begin C.Return(PartOf(This_(C), iPerformance)); end;
procedure GetExternal(C: TCall); begin C.Return(PartOf(This_(C), iExternal)); end;

procedure DoTell(C: TCall);
var
  Text, Fallback, Answer, Kind: UnicodeString;
  IsYes: Boolean;
begin
  Text := '';
  Fallback := '';
  if C.Count > 0 then
    Text := C.Text(0);
  if C.Count > 1 then
    Fallback := C.Text(1);
  Kind := UnicodeString(C.Member.Name);
  Answer := '';
  IsYes := Assigned(Tell) and not (TSandboxFlag.kModals in This_(C).Sandbox) and Tell(This_(C), Kind, Text, Fallback,
    Answer);
  if Kind = 'confirm' then
    C.ReturnFlag(IsYes)
  else if Kind = 'prompt' then
    C.ReturnTextOrNull(Answer, not IsYes);
end;

procedure CloseTask(Window: TDOMWindow);
begin
  if (Window.Stage >= TLoadStage.kLoaded) and Window.Frame.WarnOfEnd then
    Exit;
  Window.Frame.Detach;
end;

procedure CloseWindow(C: TCall);
var
  F: TFrame;
begin
  F := This_(C).Frame;
  { only what a script opened }
  if (F = nil) or (F.Parent <> nil) or F.IsClosing or (F.Opener = nil) and not F.IsOfScript and
    (F.History.Count >= 2) then
    Exit;
  F.IsClosing := True;
  This_(C).Post(CloseTask);
end;

procedure StopWindow(C: TCall);
var
  W: TDOMWindow;
begin
  W := This_(C);
  if W.Frame = nil then
    Exit;
  W.Frame.StopLoading;
  W.AbortLoads;
  if W.Parser <> nil then
  begin
    W.IsStopped := True;
    W.Parser.Stop;
    W.ReadingDone;
  end;
end;

type
  { what the third argument of window.open says }
  TFeatures = record
    HasOpener, HasReferrer, IsPopup: Boolean;
    { 0 if they are not said }
    Width, Height: LongInt;
    X, Y: LongInt;
  end;

function ParseFeatures(const Text: UnicodeString): TFeatures;
type
  { what a window has around its page, and whether its size can change }
  TBar = (kMenu, kTools, kStatus, kScrollbars, kSize);
var
  HasBars: set of TBar;
  { -1 if the word is not there }
  Popup: LongInt;
  IsSaid: Boolean;
  S, Key: UnicodeString;
  I, Value: LongInt;

  function IsSeparator: Boolean;
  begin
    Result := AnsiChar(S[I]) in [' ', #9, #10, #12, #13, '=', ','];
  end;

  function ReadWord: UnicodeString;
  var
    Start: LongInt;
  begin
    Start := I;
    while (I <= Length(S)) and not IsSeparator do
      Inc(I);
    Result := Copy(S, Start, I - Start);
  end;

  function NumberOf(const Word: UnicodeString): LongInt;
  var
    Stop: LongInt;
  begin
    if (Word = '') or (Word = 'yes') or (Word = 'true') then
      Exit(1);
    Stop := 1;
    if (Word[1] = '-') or (Word[1] = '+') then
      Inc(Stop);
    while (Stop <= Length(Word)) and (Word[Stop] >= '0') and (Word[Stop] <= '9') do
      Inc(Stop);
    Result := StrToIntDef(Copy(Word, 1, Stop - 1), 0);
  end;

  procedure Take(Bar: TBar);
  begin
    if Value <> 0 then
      HasBars := HasBars + [Bar]
    else
      HasBars := HasBars - [Bar];
  end;

begin
  Result := Default(TFeatures);
  Result.HasOpener := True;
  Result.HasReferrer := True;
  Result.X := Low(LongInt);
  Result.Y := Low(LongInt);
  HasBars := [Low(TBar)..High(TBar)];
  IsSaid := False;
  Popup := -1;
  S := ToAsciiLowerString(Text);
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and IsSeparator do
      Inc(I);
    Key := ReadWord;
    while (I <= Length(S)) and (S[I] <> '=') and (S[I] <> ',') and IsSeparator do
      Inc(I);
    Value := 1;
    if (I <= Length(S)) and IsSeparator then
    begin
      while (I <= Length(S)) and IsSeparator and (S[I] <> ',') do
        Inc(I);
      Value := NumberOf(ReadWord);
    end;
    if not IsSaid and (Key <> 'noopener') and (Key <> 'noreferrer') and (Key <> '') then
    begin
      IsSaid := True;
      HasBars := [TBar.kSize];
    end;
    if Key = 'popup' then
      Popup := Ord(Value <> 0)
    else if Key = 'menubar' then
      Take(TBar.kMenu)
    else if (Key = 'toolbar') or (Key = 'location') then
    begin
      if Value <> 0 then
        Take(TBar.kTools);
    end
    else if Key = 'status' then
      Take(TBar.kStatus)
    else if Key = 'scrollbars' then
      Take(TBar.kScrollbars)
    else if Key = 'resizable' then
      Take(TBar.kSize)
    else if (Key = 'left') or (Key = 'screenx') then
      Result.X := Value
    else if (Key = 'top') or (Key = 'screeny') then
      Result.Y := Value
    else if (Key = 'width') or (Key = 'innerwidth') then
      Result.Width := Value
    else if (Key = 'height') or (Key = 'innerheight') then
      Result.Height := Value
    else if Key = 'noopener' then
      Result.HasOpener := Value = 0
    else if Key = 'noreferrer' then
      Result.HasReferrer := Value = 0;
  end;
  Result.HasOpener := Result.HasOpener and Result.HasReferrer;
  Result.IsPopup := Popup = 1;
  if Popup < 0 then
    Result.IsPopup := HasBars <> [Low(TBar)..High(TBar)];
end;

procedure OpenWindow(C: TCall);
const
  { of a small window: the least that it can have }
  kLeast = 100;
var
  W, Asks: TDOMWindow;
  F: TFrame;
  Url: TGURL;
  Address, Target, Lower: UnicodeString;
  Features: TFeatures;
  Request: TFetchRequest;
  IsNew: Boolean;
begin
  W := This_(C);
  Asks := WindowOfRealm(EnteredRealm);
  Address := '';
  Target := '_blank';
  Features := ParseFeatures('');
  if C.Has(0) then
    Address := C.Text(0);
  if C.Has(1) then
    Target := C.Text(1);
  if C.Has(2) then
    Features := ParseFeatures(C.Text(2));
  C.ReturnNull;
  if (W.Frame = nil) or (Asks = nil) or (Asks.Frame = nil) then
    Exit;
  Url := GURL(UnicodeString('about:blank'));
  if Address <> '' then
  begin
    Url := CompleteUrl(Asks.Document, Address);
    if not Url.IsValid then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'Unable to open a window with invalid URL ''' + Address + '''.');
      Exit;
    end;
  end;
  if Target = '' then
    Target := '_blank';
  Lower := ToAsciiLowerString(Target);
  F := W.Frame.FindByName(Target);
  IsNew := F = nil;
  if IsNew and ((TSandboxFlag.kPopups in W.Sandbox) or (Farewells > 0)) then
    Exit;
  if not IsNew and not MayNavigate(W, F) then
    Exit;
  if IsNew then
  begin
    ConsumeActivation(W);
    if Target[1] = '_' then
      Target := '';
    F := NewPage(Target, W.Frame);
    F.IsOfScript := True;
    if Features.HasOpener then
      CopySession(W.Frame, F);
    F.IsPopup := Features.IsPopup;
    if (Features.Width <> 0) or (Features.Height <> 0) then
    begin
      F.Width := WindowWidth;
      F.Height := WindowHeight;
      if Features.Width <> 0 then
        F.Width := Max(Features.Width, kLeast);
      if Features.Height <> 0 then
        F.Height := Max(Features.Height, kLeast);
    end;
    F.ScreenX := Max(Features.X, 0);
    F.ScreenY := Max(Features.Y, 0);
  end;
  if (Address <> '') and not (IsNew and Url.IsAboutBlank) then
  begin
    Request := TFetchRequest.Get(Url);
    if not Features.HasReferrer then
      Request.ReferrerPolicy := 'no-referrer';
    F.Navigate(Request, TNavigationKind.kLink, Asks);
  end
  else if IsNew then
    F.Window.IsInitial := True;
  if (Lower <> '_top') and (Lower <> '_parent') and (Lower <> '_self') then
  begin
    if not Features.HasOpener then
    begin
      if IsNew then
        F.LeaveGroup;
      Exit;
    end;
    if not IsNew then
      F.Opener := W.Frame;
  end;
  C.ReturnValue(F.Proxy);
end;

{ --- postMessage --- }

procedure TPostTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(Sender);
  Visitor.Trace(Source);
  TraceMessage(Message, Visitor);
end;

procedure TPostTask.Run;
var
  E: TEvent;
begin
  if Target.Holds(Self) or ((Wanted <> '*') and (Wanted <> Target.Origin)) then
    Exit;
  E := MessageEvent(Target.Realm, Message, Origin, Source);
  E.Fields.PutObj(kSenderField, Sender);
  Target.DispatchEvent(E);
end;

procedure PostMessage_(C: TCall);
var
  T: TPostTask;
  List: PIdlValue;
  Transfer: TTagged;
  Url: TGURL;
  I: LongInt;
begin
  T := TPostTask.Create;
  T.Target := This_(C);
  T.Source := WindowOfRealm(CallerRealm);
  T.Origin := T.Source.Origin;
  T.Sender := T.Source.Security;
  T.Wanted := '/';
  List := nil;
  if C.Has(1) then
    if C.Args[1].Kind = TIdlKind.kDictionary then
    begin
      T.Wanted := C.Args[1].FieldText('targetOrigin');
      List := C.Args[1].Field('transfer');
    end
    else
    begin
      T.Wanted := C.Text(1);
      if C.Has(2) then
        List := C.Args[2];
    end;
  if T.Wanted = '/' then
    T.Wanted := T.Origin
  else if T.Wanted <> '*' then
  begin
    Url := GURL(T.Wanted);
    if not Url.IsValid then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'Invalid target origin ''' + T.Wanted +
        ''' in a call to ''postMessage''.');
      Exit;
    end;
    T.Wanted := OriginText(Url);
  end;
  Transfer := UndefinedValue;
  if List <> nil then
  begin
    Transfer := NewArray([]);
    for I := 0 to High(List.Items) do
      ArrayPush(Transfer, List.Items[I].Value);
  end;
  if MakeMessage(C, T.Target.Realm, Transfer, T.Message) then
    PostTask(T);
end;

{ --- what every global object has --- }

procedure BtoA(C: TCall);
const
  kDigits: array[0..63] of WideChar = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  S, Answer: UnicodeString;
  I, Bits: LongInt;
  Ch: WideChar;
begin
  S := C.Text(0);
  for Ch in S do
    if Ch > #255 then
    begin
      C.Throw(TDOMExceptionCode.kInvalidCharacterError,
        'The string to be encoded contains characters outside of the Latin1 range.');
      Exit;
    end;
  SetLength(Answer, (Length(S) + 2) div 3 * 4);
  I := 0;
  while I < Length(S) do
  begin
    Bits := Ord(S[I + 1]) shl 16;
    if I + 1 < Length(S) then
      Bits := Bits or Ord(S[I + 2]) shl 8;
    if I + 2 < Length(S) then
      Bits := Bits or Ord(S[I + 3]);
    Answer[I div 3 * 4 + 1] := kDigits[Bits shr 18];
    Answer[I div 3 * 4 + 2] := kDigits[Bits shr 12 and 63];
    Answer[I div 3 * 4 + 3] := kDigits[Bits shr 6 and 63];
    Answer[I div 3 * 4 + 4] := kDigits[Bits and 63];
    Inc(I, 3);
  end;
  if Length(S) mod 3 > 0 then
    Answer[Length(Answer)] := '=';
  if Length(S) mod 3 = 1 then
    Answer[Length(Answer) - 1] := '=';
  C.ReturnText(Answer);
end;

procedure AtoB(C: TCall);
var
  S, Answer: UnicodeString;
  Ch: WideChar;
  I, Bits, Count, Digit: LongInt;

  procedure Fail;
  begin
    C.Throw(TDOMExceptionCode.kInvalidCharacterError, 'The string to be decoded is not correctly encoded.');
  end;

begin
  S := '';
  for Ch in C.Text(0) do
    if not IsHTMLSpace(Ch) then
      S := S + Ch;
  if Length(S) mod 4 = 0 then
    if Copy(S, Length(S) - 1, 2) = '==' then
      SetLength(S, Length(S) - 2)
    else if Copy(S, Length(S), 1) = '=' then
      SetLength(S, Length(S) - 1);
  if Length(S) mod 4 = 1 then
  begin
    Fail;
    Exit;
  end;
  Answer := '';
  Bits := 0;
  Count := 0;
  for I := 1 to Length(S) do
  begin
    case S[I] of
      'A'..'Z': Digit := Ord(S[I]) - 65;
      'a'..'z': Digit := Ord(S[I]) - 71;
      '0'..'9': Digit := Ord(S[I]) + 4;
      '+': Digit := 62;
      '/': Digit := 63;
    else
      Fail;
      Exit;
    end;
    Bits := (Bits shl 6 or Digit) and $FFFFFF;
    Inc(Count, 6);
    if Count >= 8 then
    begin
      Dec(Count, 8);
      Answer := Answer + WideChar(Bits shr Count and 255);
    end;
  end;
  C.ReturnText(Answer);
end;

procedure QueueMicrotask_(C: TCall);
begin
  EnqueueMicrotask(C.Value(0));
end;

procedure ReportError_(C: TCall);
begin
  ReportError(C.Realm, C.Value(0));
end;

procedure StructuredClone_(C: TCall);
var
  Transfer: TTagged;
  M: TMessage;
  List: PIdlValue;
  I: LongInt;
begin
  Transfer := UndefinedValue;
  if C.Has(1) then
  begin
    List := C.Args[1].Field('transfer');
    if List <> nil then
    begin
      Transfer := NewArray([]);
      for I := 0 to High(List.Items) do
        ArrayPush(Transfer, List.Items[I].Value);
    end;
  end;
  if MakeMessage(C, C.Realm, Transfer, M) then
    C.ReturnValue(M.Data);
end;

{ --- the names of what is in the page --- }

function IsNamed(List: TLiveList; Node: TNode): Boolean;
var
  E: TElement;
begin
  if not (Node is TElement) then
    Exit(False);
  E := TElement(Node);
  Result := (E.GetIdAttribute.Text = List.Name) or ((E.HTMLTag in [kEmbedTag, kFormTag, kImgTag, kObjectTag]) and
    (E.GetAttribute(kNameAttr).Text = List.Name));
end;

procedure NamedInWindow(C: TCall);
var
  W: TDOMWindow;
  Name: UnicodeString;
  F: TFrame;
  L: TLiveList;
  N: TNode;
begin
  W := TDOMWindow(C.This);
  Name := C.Text(0);
  C.IsMissing := True;
  if (Name = '') or (W.Frame = nil) then
    Exit;
  for F in W.Frame.Children do
    if F.Name = Name then
    begin
      C.IsMissing := False;
      C.ReturnValue(F.Proxy);
      Exit;
    end;
  { nearly always there is nothing }
  N := NextElement(W.Document, W.Document);
  while N <> nil do
  begin
    if TElement(N).Attributes.Size > 0 then
      if (TElement(N).GetIdAttribute.Text = Name) or (TElement(N).GetAttribute(kNameAttr).Text = Name) then
        Break;
    N := NextElement(N, W.Document);
  end;
  if N = nil then
    Exit;
  L := LiveListOf(W.Document, 'named ' + Name, iHTMLCollection, IsNamed);
  L.Name := Name;
  if L.Count = 0 then
    Exit;
  C.IsMissing := False;
  if L.Count = 1 then
    C.Return(L.Items[0])
  else
    C.Return(L);
end;

{ --- Location --- }

function UrlOf(C: TCall): TGURL; inline;
begin
  Result := GURL(This_(C).Document.Url);
end;

function Wide(const S: RawByteString): UnicodeString; inline;
begin
  Result := UTF8Decode(S);
end;

procedure Go(C: TCall; const Url: TGURL; Kind: TNavigationKind = TNavigationKind.kPush);
var
  W: TDOMWindow;
begin
  W := This_(C);
  if W.Frame = nil then
    Exit;
  if not MayNavigate(WindowOfRealm(CallerRealm), W.Frame) then
    C.Throw(TDOMExceptionCode.kSecurityError, 'The current window does not have permission to navigate the target ' +
      'frame to ''' + Wide(Url.Spec) + '''.')
  else
    W.Frame.Navigate(Url, Kind, WindowOfRealm(CallerRealm));
end;

{ False if it threw }
function AddressOf(C: TCall; out Url: TGURL): Boolean;
begin
  if This_(C).Frame = nil then
    Exit(False);
  Url := CompleteUrl(WindowOfRealm(EnteredRealm).Document, C.Text(0));
  Result := Url.IsValid;
  if not Result then
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + C.Text(0) + ''' is not a valid URL.');
end;

procedure LocationHref(C: TCall); begin C.ReturnText(This_(C).Document.Url); end;
procedure LocationOrigin(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kOrigin)); end;
procedure LocationProtocol(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kProtocol)); end;
procedure LocationHost(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHost)); end;
procedure LocationHostname(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHostname)); end;
procedure LocationPort(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kPort)); end;
procedure LocationPathname(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kPathname)); end;
procedure LocationSearch(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kSearch)); end;
procedure LocationHash(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHash)); end;

procedure SetHref(C: TCall);
var
  Url: TGURL;
begin
  if AddressOf(C, Url) then
    Go(C, Url);
end;

{ a letter, then letters, digits and three signs, up to a colon or the end }
function IsScheme(const Text: UnicodeString): Boolean;
var
  I: LongInt;
begin
  for I := 1 to Length(Text) do
    case Text[I] of
      'a'..'z', 'A'..'Z': ;
      '0'..'9', '+', '-', '.':
        if I = 1 then
          Exit(False);
      ':':
        Exit(I > 1);
    else
      Exit(False);
    end;
  Result := Text <> '';
end;

procedure SetPart(C: TCall; Part: TUrlPart);
var
  Url: TGURL;
  Text: UnicodeString;
begin
  Text := C.Text(0);
  if SetUrlPart(UrlOf(C), Part, Text, Url) then
  begin
    { no page can be sent to a scheme that means something to other programs only }
    if (Part <> TUrlPart.kProtocol) or Url.SchemeIsHTTPOrHTTPS then
      Go(C, Url);
  end
  else if (Part = TUrlPart.kProtocol) and not IsScheme(Text) then
    C.Throw(TDOMExceptionCode.kSyntaxError, '''' + Text + ''' is an invalid protocol.');
end;

procedure SetProtocol(C: TCall); begin SetPart(C, TUrlPart.kProtocol); end;
procedure SetHost(C: TCall); begin SetPart(C, TUrlPart.kHost); end;
procedure SetHostname(C: TCall); begin SetPart(C, TUrlPart.kHostname); end;
procedure SetPort(C: TCall); begin SetPart(C, TUrlPart.kPort); end;
procedure SetPathname(C: TCall); begin SetPart(C, TUrlPart.kPathname); end;
procedure SetSearch(C: TCall); begin SetPart(C, TUrlPart.kSearch); end;

procedure SetHash(C: TCall);
var
  Url: TGURL;
  Text: UnicodeString;
begin
  Text := C.Text(0);
  if Copy(Text, 1, 1) = '#' then
    Delete(Text, 1, 1);
  Url := UrlOf(C).Resolve(SV('#' + Text));
  if (Url = UrlOf(C)) or (not UrlOf(C).HasRef and (Text = '')) then
    Exit;
  Go(C, Url);
end;

procedure LocationReplace(C: TCall);
var
  Url: TGURL;
begin
  if AddressOf(C, Url) then
    Go(C, Url, TNavigationKind.kReplace);
end;

procedure LocationReload(C: TCall); begin if This_(C).Frame <> nil then This_(C).Frame.Reload; end;

procedure LocationAncestors(C: TCall);
var
  Name: UnicodeString;
  List: TNameArray;
  F: TFrame;
  W: TDOMWindow;
begin
  W := This_(C);
  List := nil;
  F := W.Frame;
  while (F <> nil) and (F.Parent <> nil) do
  begin
    F := F.Parent;
    Insert(F.Window.Origin, List, Length(List));
  end;
  { once the page has gone it is another one, with nothing in it }
  Name := 'ancestors';
  if W.Frame = nil then
    Name := 'no ancestors';
  if W.Parts[Name] = nil then
    W.Parts[Name] := TDOMStringList.Create(List);
  C.Return(W.Parts[Name]);
end;

{ --- History --- }

function FrameOf(C: TCall): TFrame;
begin
  Result := This_(C).Frame;
  if (Result = nil) or not This_(C).IsShown then
  begin
    Result := nil;
    C.Throw(TDOMExceptionCode.kSecurityError, 'May not use a History object associated with a Document that is not ' +
      'fully active');
  end;
end;

procedure HistoryLength(C: TCall);
begin
  if FrameOf(C) <> nil then
    C.ReturnInt(FrameOf(C).Top.History.Count);
end;

procedure HistoryState(C: TCall);
begin
  if FrameOf(C) <> nil then
    C.ReturnValue(FrameOf(C).Item.State);
end;

procedure HistoryScroll(C: TCall);
begin
  if FrameOf(C) = nil then
    Exit;
  if FrameOf(C).Item.IsManual then
    C.ReturnText('manual')
  else
    C.ReturnText('auto');
end;

procedure SetHistoryScroll(C: TCall);
begin
  if FrameOf(C) = nil then
    Exit;
  FrameOf(C).Item.IsManual := C.Text(0) = 'manual';
end;

procedure HistoryBack(C: TCall); begin if FrameOf(C) <> nil then FrameOf(C).Traverse(-1); end;
procedure HistoryForward(C: TCall); begin if FrameOf(C) <> nil then FrameOf(C).Traverse(1); end;

procedure HistoryGo(C: TCall);
begin
  if FrameOf(C) = nil then
    Exit;
  if C.Has(0) then
    FrameOf(C).Traverse(C.Int(0))
  else
    FrameOf(C).Traverse(0);
end;

{ may a page of this address say that it has the other one? }
function CanRewrite(const Old, New_: TGURL): Boolean;
begin
  if (Old.Scheme <> New_.Scheme) or (Old.Username <> New_.Username) or (Old.Password <> New_.Password) or
    (Old.Host <> New_.Host) or (Old.Port <> New_.Port) then
    Exit(False);
  if New_.SchemeIsHTTPOrHTTPS then
    Exit(True);
  if New_.SchemeIsFile then
    Exit(Old.Path = New_.Path);
  Result := (Old.Path = New_.Path) and (Old.Query = New_.Query);
end;

procedure ChangeState(C: TCall; Kind: TNavigationKind);
var
  F: TFrame;
  W: TDOMWindow;
  Url: TGURL;
  M: TMessage;
begin
  F := FrameOf(C);
  if F = nil then
    Exit;
  W := This_(C);
  if not MakeMessage(C, W.Realm, UndefinedValue, M) then
    Exit;
  Url := UrlOf(C);
  if C.Has(2) and not C.IsNull(2) then
  begin
    if C.Text(2) <> '' then
      Url := CompleteUrl(W.Document, C.Text(2));
    if not Url.IsValid or not CanRewrite(UrlOf(C), Url) then
    begin
      C.Throw(TDOMExceptionCode.kSecurityError, 'A history state object with URL ''' + UrlText(Url) +
        ''' cannot be created in a document with origin ''' + W.Origin + ''' and URL ''' + W.Document.Url + '''.');
      Exit;
    end;
  end;
  if W.IsInitial then
    Kind := TNavigationKind.kReplace;
  F.SetState(Url, M.Data, Kind);
end;

procedure PushState(C: TCall); begin ChangeState(C, TNavigationKind.kPush); end;
procedure ReplaceState(C: TCall); begin ChangeState(C, TNavigationKind.kReplace); end;

{ --- Navigator, Screen --- }

const
  kAgent = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36';

procedure NavigatorText(C: TCall);
var
  Name: AnsiString;
begin
  Name := C.Member.Name;
  if Name = 'appCodeName' then
    C.ReturnText('Mozilla')
  else if Name = 'appName' then
    C.ReturnText('Netscape')
  else if Name = 'appVersion' then
    C.ReturnText(Copy(UnicodeString(kAgent), 9, MaxInt))
  else if Name = 'platform' then
    C.ReturnText('Linux x86_64')
  else if Name = 'product' then
    C.ReturnText('Gecko')
  else if Name = 'productSub' then
    C.ReturnText('20030107')
  else if Name = 'vendor' then
    C.ReturnText('Google Inc.')
  else if Name = 'userAgent' then
    C.ReturnText(kAgent)
  else if Name = 'language' then
    C.ReturnText('en-US')
  else
    C.ReturnText('');
end;

procedure NavigatorLanguages(C: TCall);
begin
  if This_(C).Parts['languages'] = nil then
    This_(C).Parts['languages'] := TValueHolder.Create(FrozenTexts(C.Realm, ['en-US', 'en']));
  C.ReturnValue(TValueHolder(This_(C).Parts['languages']).Value);
end;

procedure ScreenDepth(C: TCall); begin C.ReturnInt(24); end;

{ --- Performance --- }

procedure PerformanceNow(C: TCall); begin C.ReturnNumber(This_(C).Now); end;

function TimeOrigin(W: TDOMWindow): Double;
begin
  Result := ((TTime.Now - TTime.UnixEpoch).InMicroseconds - (LoopTime - W.StartTime)) / Double(1000);
end;

procedure PerformanceOrigin(C: TCall); begin C.ReturnNumber(TimeOrigin(This_(C))); end;

procedure PerformanceJSON(C: TCall);
var
  V: TTagged;
begin
  V := NewObject;
  SetField(V, 'timeOrigin', NewNumber(TimeOrigin(This_(C))));
  C.ReturnValue(V);
end;

procedure NoEntries(C: TCall); begin C.ReturnValue(ArrayOfObjects(C.Realm, [])); end;

function TimeOfEvent: Double;
begin
  Result := 0;
  if CurrentRealm <> nil then
    Result := WindowOfRealm(CurrentRealm).Now;
end;

{ --- the document in a window --- }

procedure DocumentLocation(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnNull
  else
    ReturnLocation(C, Shown(C));
end;

procedure DocumentReady(C: TCall);
const
  kNames: array[TReadyState] of UnicodeString = ('loading', 'interactive', 'complete');
var
  W: TDOMWindow;
begin
  W := WindowOf(TNode(C.This));
  if (W = nil) or (W.Document <> C.This) then
    C.ReturnText('complete')
  else
    C.ReturnText(kNames[W.ReadyState]);
end;

procedure DocumentView(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnNull
  else
    C.ReturnValue(Shown(C).Realm.GlobalProxy);
end;

procedure DocumentScript(C: TCall); begin C.Return(CurrentScript(TDocument(C.This))); end;

procedure DocumentReferrer(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnText('')
  else
    C.ReturnText(Shown(C).Referrer);
end;

procedure DocumentDomain(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnText('')
  else if Shown(C).Security.Domain <> '' then
    C.ReturnText(Shown(C).Security.Domain)
  else
    C.ReturnText(Wide(GURL(Shown(C).Origin).Host));
end;

procedure SetDomain(C: TCall);
var
  Host, S: UnicodeString;
begin
  if Shown(C) = nil then
  begin
    C.Throw(TDOMExceptionCode.kSecurityError, 'A browsing context is required to set a domain.');
    Exit;
  end;
  if TSandboxFlag.kDocumentDomain in Shown(C).Sandbox then
  begin
    C.Throw(TDOMExceptionCode.kSecurityError, 'Assignment is forbidden for sandboxed iframes.');
    Exit;
  end;
  Host := Wide(GURL(Shown(C).Origin).Host);
  S := C.Text(0);
  if (S = '') or (Pos('.', S) = 0) and (S <> Host) or
    ((S <> Host) and (Copy(Host, Length(Host) - Length(S), MaxInt) <> '.' + S)) then
    C.Throw(TDOMExceptionCode.kSecurityError, '''' + S + ''' is not a suffix of ''' + Host + '''.')
  else if not Shown(C).Security.IsKeyed then
    Shown(C).Security.Domain := S;
end;

procedure DocumentModified(C: TCall);
var
  T: TTime.TExploded;

  function Two(N: LongInt): UnicodeString;
  begin
    Result := UnicodeString(IntToStr(N));
    if Length(Result) < 2 then
      Result := '0' + Result;
  end;

begin
  TTime.Now.LocalExplode(T);
  C.ReturnText(Two(T.Month) + '/' + Two(T.day_of_month) + '/' + Two(T.Year) + ' ' + Two(T.Hour) + ':' + Two(T.Minute) +
    ':' + Two(T.Second));
end;

procedure DocumentHidden(C: TCall); begin C.ReturnFlag(Shown(C) = nil); end;

procedure DocumentVisibility(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnText('hidden')
  else
    C.ReturnText('visible');
end;

{ a page of no origin has none }
procedure NoCookies(C: TCall);
var
  Why: UnicodeString;
begin
  Why := 'Access is denied for this document.';
  if TSandboxFlag.kOrigin in Shown(C).Sandbox then
    Why := 'The document is sandboxed and lacks the ''allow-same-origin'' flag.';
  C.Throw(TDOMExceptionCode.kSecurityError, Why);
end;

procedure GetCookie(C: TCall);
begin
  if (Shown(C) <> nil) and Shown(C).IsNobodys then
    NoCookies(C)
  else if Shown(C) <> nil then
    C.ReturnText(UTF8Decode(CookiesFor(GURL(TDocument(C.This).Url), True)))
  else
    C.ReturnText('');
end;

procedure SetCookie(C: TCall);
begin
  if (Shown(C) <> nil) and Shown(C).IsNobodys then
    NoCookies(C)
  else if Shown(C) <> nil then
    TakeCookie(GURL(TDocument(C.This).Url), UTF8Encode(C.Text(0)), True);
end;

{ --- writing --- }

procedure ForgetListeners(Document: TDocument);
var
  N: TNode;
begin
  N := Document;
  while N <> nil do
  begin
    N.RemoveAllListeners;
    N := NextNodeInShadow(N, Document);
  end;
end;

function IsBanned(C: TCall; Document: TDocument; const Name: UnicodeString): Boolean;
begin
  Result := Document.WriteBans > 0;
  if Result then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Custom Element constructor should not use ' + Name + '().');
end;

{ nil if it threw, or if nothing happens }
procedure DoOpen(C: TCall; Document: TDocument);
var
  W, From: TDOMWindow;
begin
  if Document.IsXML then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Only HTML documents support open().');
    Exit;
  end;
  if IsBanned(C, Document, 'open') then
    Exit;
  W := WindowOf(Document);
  if (W <> nil) and (W.Document <> Document) then
    W := nil;
  if W <> nil then
  begin
    From := WindowOfRealm(EnteredRealm);
    if (From <> W) and not From.Security.IsSame(W.Security) then
    begin
      C.Throw(TDOMExceptionCode.kSecurityError, 'Can only call open() on same-origin documents.');
      Exit;
    end;
    if (W.Parser <> nil) and (W.Parser.Level > 0) or W.IsStopped or W.IsLeaving or W.IsWarned then
      Exit;
    if (W.Frame <> nil) and (W.Frame.Navigation <> nil) then
    begin
      W.Frame.StopLoading;
      W.AbortLoads;
    end;
    ForgetListeners(Document);
    W.RemoveAllListeners;
  end;
  Document.ReplaceAll(nil);
  if W = nil then
    Exit;
  if (From.Document <> Document) and W.IsShown then
    Document.Url := UrlText(GURL(From.Document.Url).GetWithoutRef);
  OpenDocument(W);
  W.Parser.IsOfScript := True;
  W.SetReadyState(TReadyState.kLoading);
end;

procedure DocumentOpen(C: TCall);
begin
  if C.Overload = 1 then
  begin
    if Shown(C) = nil then
    begin
      C.Throw(TDOMExceptionCode.kInvalidAccessError, 'The document has no window associated.');
      Exit;
    end;
    OpenWindow(C);
    Exit;
  end;
  DoOpen(C, TDocument(C.This));
  if not C.HasThrown then
    C.Return(C.This);
end;

procedure WriteText(C: TCall; Document: TDocument; const Text: UnicodeString);
var
  W: TDOMWindow;
begin
  if Document.IsXML then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Only HTML documents support write().');
    Exit;
  end;
  if IsBanned(C, Document, 'write') then
    Exit;
  W := WindowOf(Document);
  if (W = nil) or (W.Document <> Document) or W.IsLeaving or W.IsStopped then
    Exit;
  if (W.Parser = nil) or ((W.Parser.Level = 0) and not W.Parser.IsOfScript) then
  begin
    if W.IgnoredWrites > 0 then
      Exit;
    DoOpen(C, Document);
    if C.HasThrown or (W.Parser = nil) then
      Exit;
  end;
  W.Parser.Write(Text);
end;

function AllTexts(C: TCall): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to C.Count - 1 do
    Result := Result + TextOf(C.Args[I]^);
end;

procedure DocumentWrite(C: TCall); begin WriteText(C, TDocument(C.This), AllTexts(C)); end;
procedure DocumentWriteln(C: TCall); begin WriteText(C, TDocument(C.This), AllTexts(C) + #10); end;

procedure DocumentClose(C: TCall);
var
  W: TDOMWindow;
begin
  if TDocument(C.This).IsXML then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Only HTML documents support close().');
    Exit;
  end;
  if IsBanned(C, TDocument(C.This), 'close') then
    Exit;
  W := Shown(C);
  if (W = nil) or (W.Parser = nil) or not W.Parser.IsOfScript or (W.Parser.Level > 0) then
    Exit;
  W.Parser.Finish;
end;

procedure RegisterWindows;
var
  S: PSpecialHandlers;
begin
  WantsFrame := RequestFrame;
  EventTime := TimeOfEvent;
  Getter(Window_window, GetSelf);
  Getter(Window_self, GetSelf);
  Getter(Window_frames, GetSelf);
  Getter(Window_document, GetDocument);
  Attribute(Window_name, GetName, SetName);
  Getter(Window_top, GetTop);
  Getter(Window_parent, GetParent);
  Attribute(Window_opener, GetOpener, SetOpener);
  Getter(Window_frameElement, GetFrameElement);
  Getter(Window_closed, GetClosed);
  Getter(Window_length, GetLength);
  Attribute(Window_status, GetStatus, SetStatus);
  Getter(Window_origin, GetOrigin);
  Getter(Window_originAgentCluster, GetIsKeyed);
  Getter(Window_event, GetEvent);
  Getter(Window_locationbar, GetBar);
  Getter(Window_menubar, GetBar);
  Getter(Window_personalbar, GetBar);
  Getter(Window_scrollbars, GetBar);
  Getter(Window_statusbar, GetBar);
  Getter(Window_toolbar, GetBar);
  Getter(BarProp_visible, GetBarVisible);
  Getter(Window_location, GetLocation);
  Getter(Window_history, GetHistory);
  Getter(Window_navigator, GetNavigator);
  Getter(Window_clientInformation, GetNavigator);
  Getter(Window_screen, GetScreen);
  Getter(Window_external, GetExternal);
  Getter(WindowOrWorkerGlobalScope_performance, GetPerformance);
  Getter(Window_innerWidth, GetWidth);
  Getter(Window_innerHeight, GetHeight);
  Getter(Window_outerWidth, GetOuter);
  Getter(Window_outerHeight, GetOuter);
  Getter(Window_screenX, GetOuter);
  Getter(Window_screenY, GetOuter);
  Getter(Window_screenLeft, GetOuter);
  Getter(Window_screenTop, GetOuter);
  Getter(Window_devicePixelRatio, GetOne);
  Getter(Window_offscreenBuffering, GetTrue);
  RealmOfOther := RealmOfPart;
  IsForeign := IsOfOther;
  DenyAccess := Deny;
  WindowNamed := NamedFrame;
  Method(Window_alert, DoTell);
  Method(Window_confirm, DoTell);
  Method(Window_prompt, DoTell);
  Method(Window_print, DoNothing);
  Method(Window_blur, DoNothing);
  Method(Window_captureEvents, DoNothing);
  Method(Window_releaseEvents, DoNothing);
  Method(Window_moveBy, DoNothing);
  Method(Window_moveTo, DoNothing);
  Method(Window_resizeBy, DoNothing);
  Method(Window_resizeTo, DoNothing);
  Method(Window_close, CloseWindow);
  Method(Window_stop, StopWindow);
  Method(Window_open, OpenWindow);
  Method(Window_postMessage, PostMessage_);
  Method(Window_requestAnimationFrame, AskFrame);
  Method(Window_cancelAnimationFrame, CancelFrame);
  Method(DedicatedWorkerGlobalScope_requestAnimationFrame, AskFrame);
  Method(DedicatedWorkerGlobalScope_cancelAnimationFrame, CancelFrame);
  Method(Window_webkitRequestAnimationFrame, AskFrame);
  Method(Window_webkitCancelAnimationFrame, CancelFrame);
  Method(Window_requestIdleCallback, AskIdle);
  Method(Window_cancelIdleCallback, ClearTimer);
  Method(IdleDeadline_timeRemaining, IdleTime);
  Getter(IdleDeadline_didTimeout, IdleIsLate);
  Method(AbortSignal_timeout, SignalTimeout);
  Method(WindowOrWorkerGlobalScope_setTimeout, SetTimeout_);
  Method(WindowOrWorkerGlobalScope_setInterval, SetInterval_);
  Method(WindowOrWorkerGlobalScope_clearTimeout, ClearTimer);
  Method(WindowOrWorkerGlobalScope_clearInterval, ClearTimer);
  Getter(WindowOrWorkerGlobalScope_crossOriginIsolated, GetFalse);
  Getter(UniversalGlobalScope_isSecureContext, GetSecure);
  Method(UniversalGlobalScope_btoa, BtoA);
  Method(UniversalGlobalScope_atob, AtoB);
  Method(UniversalGlobalScope_queueMicrotask, QueueMicrotask_);
  Method(UniversalGlobalScope_reportError, ReportError_);
  Method(UniversalGlobalScope_structuredClone, StructuredClone_);
  S := SpecialHandlers(kWindowProperties);
  S.Named := NamedInWindow;

  Attribute(Location_href, LocationHref, SetHref);
  Getter(Location_origin, LocationOrigin);
  Attribute(Location_protocol, LocationProtocol, SetProtocol);
  Attribute(Location_host, LocationHost, SetHost);
  Attribute(Location_hostname, LocationHostname, SetHostname);
  Attribute(Location_port, LocationPort, SetPort);
  Attribute(Location_pathname, LocationPathname, SetPathname);
  Attribute(Location_search, LocationSearch, SetSearch);
  Attribute(Location_hash, LocationHash, SetHash);
  Getter(Location_ancestorOrigins, LocationAncestors);
  Method(Location_assign, SetHref);
  Method(Location_replace, LocationReplace);
  Method(Location_reload, LocationReload);
  Method(Location_toString, LocationHref);
  Getter(WorkerLocation_href, LocationHref);
  Getter(WorkerLocation_origin, LocationOrigin);
  Getter(WorkerLocation_protocol, LocationProtocol);
  Getter(WorkerLocation_host, LocationHost);
  Getter(WorkerLocation_hostname, LocationHostname);
  Getter(WorkerLocation_port, LocationPort);
  Getter(WorkerLocation_pathname, LocationPathname);
  Getter(WorkerLocation_search, LocationSearch);
  Getter(WorkerLocation_hash, LocationHash);

  Getter(History_length, HistoryLength);
  Getter(History_state, HistoryState);
  Attribute(History_scrollRestoration, HistoryScroll, SetHistoryScroll);
  Method(History_back, HistoryBack);
  Method(History_forward, HistoryForward);
  Method(History_go, HistoryGo);
  Method(History_pushState, PushState);
  Method(History_replaceState, ReplaceState);

  Getter(NavigatorID_appCodeName, NavigatorText);
  Getter(NavigatorID_appName, NavigatorText);
  Getter(NavigatorID_appVersion, NavigatorText);
  Getter(NavigatorID_platform, NavigatorText);
  Getter(NavigatorID_product, NavigatorText);
  Getter(NavigatorID_userAgent, NavigatorText);
  Getter(Navigator_vendor, NavigatorText);
  Getter(Navigator_vendorSub, NavigatorText);
  Getter(Navigator_productSub, NavigatorText);
  Getter(NavigatorLanguage_language, NavigatorText);
  Getter(NavigatorLanguage_languages, NavigatorLanguages);
  Getter(NavigatorOnLine_onLine, GetTrue);
  Getter(NavigatorAutomationInformation_webdriver, GetTrue);
  Getter(Navigator_maxTouchPoints, GetZero);
  Getter(Screen_width, GetWidth);
  Getter(Screen_height, GetHeight);
  Getter(Screen_availWidth, GetWidth);
  Getter(Screen_availHeight, GetHeight);
  Getter(Screen_availLeft, GetZero);
  Getter(Screen_availTop, GetZero);
  Getter(Screen_colorDepth, ScreenDepth);
  Getter(Screen_pixelDepth, ScreenDepth);

  Method(Performance_now, PerformanceNow);
  Getter(Performance_timeOrigin, PerformanceOrigin);
  Method(Performance_toJSON, PerformanceJSON);
  Method(Performance_getEntries, NoEntries);
  Method(Performance_getEntriesByName, NoEntries);
  Method(Performance_getEntriesByType, NoEntries);

  Getter(DOMStringList_length, StringListCount);
  Method(DOMStringList_item, StringListItem);
  Method(DOMStringList_contains, StringListContains);
  S := SpecialHandlers(iDOMStringList);
  S.Length := StringListLength;
  S.Item := StringListItem;

  Getter(Document_location, DocumentLocation);
  Getter(HTMLDocument_location, DocumentLocation);
  Getter(Document_readyState, DocumentReady);
  Getter(Document_defaultView, DocumentView);
  Getter(Document_currentScript, DocumentScript);
  Getter(Document_referrer, DocumentReferrer);
  Attribute(Document_domain, DocumentDomain, SetDomain);
  Getter(Document_lastModified, DocumentModified);
  Getter(Document_hidden, DocumentHidden);
  Getter(Document_webkitHidden, DocumentHidden);
  Getter(Document_visibilityState, DocumentVisibility);
  Getter(Document_webkitVisibilityState, DocumentVisibility);
  Getter(Document_prerendering, GetFalse);
  Getter(Document_wasDiscarded, GetFalse);
  Attribute(Document_cookie, GetCookie, SetCookie);
  Method(Document_open, DocumentOpen);
  Method(Document_write, DocumentWrite);
  Method(Document_writeln, DocumentWriteln);
  Method(Document_close, DocumentClose);
end;

end.
