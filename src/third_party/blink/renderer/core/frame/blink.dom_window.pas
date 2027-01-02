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
  blink.local_frame, blink.message_port;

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

  { A list of texts that scripts can read but not change: what location.ancestorOrigins gives, for one. }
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

{ The one object of that interface that a window has. It is made when somebody asks for it for the first time. }
function PartOf(Window: TDOMWindow; Interface_: LongInt): TWindowPart;
{ Target gets the event before the next functions of requestAnimationFrame }
procedure FireBeforeFrame(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
{ so that BeforeFrame and AfterFrame are called soon }
procedure RequestFrame(Window: TDOMWindow);
{ What document.write does with a text. Also used by the units that write into a page on behalf of a script. }
procedure WriteText(C: TCall; Document: TDocument; const Text: UnicodeString);
{ Tells the bindings which procedure stands behind each member of Window, Location, History and so on. }
procedure RegisterWindows;

{ What the program says that it is: Chromium 150 on Linux, so that pages and tests behave as they do there. It says the
  same on every system. }
const
  kUserAgent = 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36';

var
  { In a page process: a message for a window whose page is in another one. Ports are the numbers of those in it }
  PostsElsewhere: procedure(Target, Source: TFrame; const Origin, Wanted: UnicodeString; const Bytes: RawByteString;
    const Ports: TPortNumbers);

{ such a message has come }
procedure PostHasCome(Target, Source: TFrame; const Origin, Wanted: UnicodeString; const Bytes: RawByteString;
  const Ports: TPortNumbers);

implementation

uses
  Math, SysUtils, url.gurl, url.url_canon, base.strings.string_view, base.time.time, v8.contexts, v8.dictionary,
  v8.isolate, v8.roots, v8.js_objects, v8.object_, v8.string_, v8.promise, blink.atomic_string, blink.cookie_jar,
  blink.string_functions, blink.idl, blink.event_loop,
  blink.fetcher, blink.qualified_name, blink.html_document_parser, blink.node_list, blink.reflection,
  blink.dom_methods, blink.structured_clone, blink.script_controller, blink.script_loader,
  blink.dom_url, blink.dom_window_storage;

type
  { What setTimeout or setInterval has asked for. It is a task of the event loop that is posted with a delay. }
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
    { TTimers does }
    function IsHeldElsewhere: Boolean; override;
  end;

  { aborts a signal when its time has come }
  TSignalTimer = class(TTask)
  public
    Window: TDOMWindow;
    Signal: TAbortSignal;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    { TTimers does }
    function IsHeldElsewhere: Boolean; override;
  end;

  { all that waits for a time or the next picture }
  TTimers = class(TScriptWrappable)
  public
    List: array of TTimer;
    { those of AbortSignal.timeout, which no script can take back }
    Signals: array of TSignalTimer;
    LastId, Level: LongInt;
    { when the last frame has begun, by the clock of the window }
    FrameBegan: Double;
    { requestAnimationFrame }
    FrameIds: array of LongInt;
    FrameCallbacks: array of TTagged;
    { events that wait for the next one }
    FrameTargets: array of TEventTarget;
    FrameEvents: array of TEvent;
    IsFrameAsked: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { A message of window.postMessage that is on its way. It keeps the origin of the sender as it was when it was sent. }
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

{ Scripts can hold Location, History and the like of another page, so the checks of origins have to work for those too.
  }
function WindowAround(Obj: TScriptWrappable): TDOMWindow;
begin
  if Obj is TWindowPart then
    Result := TWindowPart(Obj).Window
  else
    Result := TDOMWindow(Obj);
end;

{ Is Obj a window, or a part of one, that the scripts of Viewer may not look into? The bindings ask this before each
  access to a window. Chromium calls this BindingSecurity::ShouldAllowAccessTo. }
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

{ Throws the SecurityError for such an access. The exception has to be an object of the page that asked, not of the page
  that was asked, so it is made in the realm of the viewer. }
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

{ A window of another origin still shows its frames by their names, and nothing else that has a name. }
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

{ Which page an object like history belongs to. nil lets the bindings decide by themselves. }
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

{ One class serves for all these interfaces, so the number of the interface is kept in each object. }
function TWindowPart.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

function TWindowPart.EventRealm: TRealm;
begin
  Result := Window.EventRealm;
end;

{ Parts are kept in the window by the name of their interface. So window.history is the same object each time. }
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

{ item(i) gives null outside of the list, where list[i] gives undefined; the bindings do the latter by themselves. }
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

{ The window that a call is about. Members of the window can be called without anything in front of them, as in
  setTimeout(f): then it is the window that the running function belongs to. }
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

{ What the timers hold is alive as long as the window is, even if no script holds it any more. }
procedure TTimers.Trace(Visitor: TVisitor);
var
  T: TTimer;
  S: TSignalTimer;
  V: TTagged;
  I: LongInt;
begin
  inherited Trace(Visitor);
  for T in List do
    Visitor.Trace(T);
  for S in Signals do
    Visitor.Trace(S);
  for V in FrameCallbacks do
    Visitor.TraceValue(V);
  for I := 0 to High(FrameEvents) do
  begin
    Visitor.Trace(FrameTargets[I]);
    Visitor.Trace(FrameEvents[I]);
  end;
end;

{ Most windows of tests and frames never use a timer, so the object is only made when it is needed. }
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

function TTimer.IsHeldElsewhere: Boolean;
begin
  Result := True;
end;

{ Takes a timer out of the list, which is all that clearTimeout has to do. An id that is not known is no error. }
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

{ Runs what the script has given: a function, or the text of a script, as old pages do it. An interval posts itself
  again, but only if the function has not called clearInterval meanwhile, which is why the list is searched afterwards.
  }
procedure TTimer.Run;
var
  Timers: TTimers;
  Value: TTagged;
  T: TTimer;
begin
  { The page has gone, or is kept for going back. In the latter case the timer goes on when it returns. }
  if Window.Holds(Self) then
    Exit;
  Timers := TimersOf(Window);
  { A timer that is set while this one runs is one level deeper; see SetTimer. }
  Timers.Level := Level;
  { An id counts as free before the function runs, so that clearTimeout of itself within the function does no harm. }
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
      { Intervals get deeper with each round and so fall under the same rule as timers that set timers. }
      if (Level > 5) and (Interval < 4) then
        Interval := 4;
      PostTask(Self, Interval);
      Exit;
    end;
end;

{ The work of setTimeout and setInterval. HTML demands that timers which set each other more than five levels deep wait
  at least 4 milliseconds, so that a page cannot keep the processor busy with timers of no delay. }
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
  { Anything that is not a function is taken as the text of a script. }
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
  { All further arguments are handed to the function each time. }
  for I := 2 to C.Count - 1 do
    Insert(C.Value(I), T.Args, Length(T.Args));
  { Ids of timeouts, intervals, frames and idle calls come from one counter. So clearTimeout ends an interval, too. }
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

{ The reason of the abort is made in the realm of the page, so that instanceof DOMException holds for the script. }
procedure TSignalTimer.Run;

  procedure Go;
  begin
    Signal.Abort(NewDOMException(TDOMExceptionCode.kTimeoutError, 'signal timed out'));
  end;

var
  Timers: TTimers;
  I: LongInt;
begin
  Timers := TimersOf(Window);
  for I := High(Timers.Signals) downto 0 do
    if Timers.Signals[I] = Self then
      Delete(Timers.Signals, I, 1);
  if Window.IsShown then
    RunInRealm(Window.Realm, Go);
end;

function TSignalTimer.IsHeldElsewhere: Boolean;
begin
  Result := True;
end;

{ AbortSignal.timeout(ms): a signal that aborts by itself after a while. }
procedure SignalTimeout(C: TCall);
var
  T: TSignalTimer;
  Timers: TTimers;
begin
  T := TSignalTimer.Create;
  T.Window := WindowOfRealm(C.Realm);
  T.Signal := TAbortSignal.Create(C.Realm);
  Timers := TimersOf(T.Window);
  Insert(T, Timers.Signals, Length(Timers.Signals));
  PostTask(T, C.Number(0));
  C.Return(T.Signal);
end;

procedure SetTimeout_(C: TCall); begin SetTimer(C, False); end;
procedure SetInterval_(C: TCall); begin SetTimer(C, True); end;
{ clearTimeout, clearInterval and cancelIdleCallback are the same, since all three share one list. }
procedure ClearTimer(C: TCall); begin Forget(TimersOf(This_(C)), C.Int(0)); end;

{ One frame: what Chromium does each time that the screen is about to be drawn. The order is that of HTML: first what
  the page hears about scrolling, sizes and the like, then the functions of requestAnimationFrame, then the observers. }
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
  { The first frame of a page is told with the event pagereveal. A listener may send the page away again. }
  if not Window.IsRevealed then
  begin
    Window.IsRevealed := True;
    Window.DispatchEvent(TEvent.CreateOf(iPageRevealEvent, 'pagereveal'));
    if not Window.IsShown then
      Exit;
  end;
  { All functions of one frame get the same time, however long the ones before them took. }
  Now := Window.Now;
  Window.FrameTime := Now;
  Timers.FrameBegan := Now;
  if Assigned(BeforeFrame) then
    BeforeFrame(Window);
  if not Window.IsShown then
    Exit;
  { Only those events that are there now. A listener can lead to new ones, which wait for the next frame. }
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
  { one of the listeners may have taken the frame out of its page }
  if not Window.IsShown then
    Exit;
  { new ones are for the next time; they stay in the list so that they can be canceled. In a tab that nobody sees all of
    them wait, and SetHidden asks for a frame when it is seen again }
  Ids := nil;
  if not Window.Frame.Root.IsHidden then Ids := Copy(Timers.FrameIds);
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

{ Sees to it that a frame comes 16 milliseconds after the last one, which is 60 of them in a second. If one is on its
  way already, that will do. }
procedure RequestFrame(Window: TDOMWindow);
var
  Timers: TTimers;
  Wait: LongInt;
begin
  Timers := TimersOf(Window);
  if Timers.IsFrameAsked then
    Exit;
  Timers.IsFrameAsked := True;
  { What the last frame took does not count on top, or an animation would only get half of its pictures. But something
    is left for all others, however long a frame takes. }
  Wait := 16;
  if Timers.FrameBegan > 0 then
    Wait := EnsureRange(16 - Trunc(Window.Now - Timers.FrameBegan), 4, 16);
  Window.Post(FrameTask, Wait);
end;

{ Such events are scroll, resize and those of media queries: they come at most once for each frame. }
procedure FireBeforeFrame(Window: TDOMWindow; Target: TEventTarget; Event: TEvent);
var
  Timers: TTimers;
begin
  Timers := TimersOf(Window);
  Insert(Target, Timers.FrameTargets, Length(Timers.FrameTargets));
  Insert(Event, Timers.FrameEvents, Length(Timers.FrameEvents));
  RequestFrame(Window);
end;

{ requestAnimationFrame(f): f is called once, before the next frame. }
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

{ cancelAnimationFrame(id). It also works from within another function of the same frame, because FrameTask takes the
  functions out of the list one by one. }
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
  { A function of requestIdleCallback. There is always time here, so it is called as soon as the tasks before it are
    done. }
  TIdleTask = class(TTimer)
  public
    procedure Run; override;
  end;

{ The function gets an IdleDeadline, which says how much time it has. }
procedure TIdleTask.Run;
begin
  if Window.Holds(Self) then
    Exit;
  Forget(TimersOf(Window), Id);
  CallAndReport(Window.Realm, Callback, UndefinedValue, [Window.Realm.Wrap(TWindowPart.Create(Window,
    iIdleDeadline))]);
end;

{ Idle calls share the list of the timers, so that they can be cancelled in the same way. }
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

{ Always 10 milliseconds. Chromium would say how long it is until the next frame, and 50 at most. }
procedure IdleTime(C: TCall); begin C.ReturnNumber(10); end;
procedure IdleIsLate(C: TCall); begin C.ReturnFlag(False); end;

{ --- the window itself --- }

{ Scripts never see a window itself but its proxy, which stays the same while pages come and go in the frame. A frame
  that is closed is null. }
procedure ReturnFrame(C: TCall; F: TFrame);
begin
  if (F = nil) or F.IsClosed then
    C.ReturnNull
  else
    C.ReturnValue(F.Proxy);
end;

{ window, self and frames are all the same thing. }
procedure GetSelf(C: TCall); begin C.ReturnValue(This_(C).Realm.GlobalProxy); end;
{ The page's own document, even when the window is no longer shown. }
procedure GetDocument(C: TCall); begin C.Return(This_(C).Document); end;

{ The name belongs to the frame. So it lives on when another page comes into it. }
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

{ The outermost page around this one. null once the page is out of its frame. }
procedure GetTop(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnNull
  else
    ReturnFrame(C, This_(C).Frame.Top);
end;

{ A page that is in no other is its own parent, as HTML has it. }
procedure GetParent(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnNull
  else if This_(C).Frame.Parent = nil then
    ReturnFrame(C, This_(C).Frame)
  else
    ReturnFrame(C, This_(C).Frame.Parent);
end;

{ The page that opened this one with window.open or a link with a target, unless that was cut off with noopener. }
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

{ The iframe that the page is in, seen from inside. It gives null rather than an error if the page around it is of
  another origin. }
procedure GetFrameElement(C: TCall);
begin
  if (This_(C).Frame = nil) or (This_(C).Frame.Parent = nil) or
    IsForeign(CallerRealm, This_(C).Frame.Parent.Window) then
    C.ReturnNull
  else
    C.Return(This_(C).Frame.Owner);
end;

{ True already while the closing is only on its way, so that a script which has called close() sees its effect. }
procedure GetClosed(C: TCall); begin C.ReturnFlag((This_(C).Frame = nil) or This_(C).Frame.IsClosed or
  This_(C).Frame.IsClosing); end;

{ How many frames are in the page. The windows of them are window[0], window[1] and so on. }
procedure GetLength(C: TCall);
begin
  if This_(C).Frame = nil then
    C.ReturnInt(0)
  else
    C.ReturnInt(Length(This_(C).Frame.Children));
end;

{ The text of a status line that browsers no longer have. It is kept only because scripts read back what they wrote. }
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

{ The origin as a text, 'null' for a sandboxed page. }
procedure GetOrigin(C: TCall); begin C.ReturnText(This_(C).Origin); end;
{ For members that always say the same in this program: onLine, webdriver and others. }
procedure GetTrue(C: TCall); begin C.ReturnFlag(True); end;
{ originAgentCluster: has the page asked, by a header, to have its origin alone to itself? }
procedure GetIsKeyed(C: TCall); begin C.ReturnFlag(This_(C).Security.IsKeyed); end;
procedure GetFalse(C: TCall); begin C.ReturnFlag(False); end;
procedure GetZero(C: TCall); begin C.ReturnInt(0); end;
procedure GetNothing(C: TCall); begin C.ReturnNull; end;
{ For methods that Chromium has too but that have no effect on a window which is not a pop-up, such as moveTo, and for
  what only a printer would show. }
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

{ innerWidth. All pages are laid out in one size here; the program sets it in WindowWidth. }
procedure GetWidth(C: TCall); begin C.ReturnInt(WindowWidth); end;
procedure GetHeight(C: TCall); begin C.ReturnInt(WindowHeight); end;
{ devicePixelRatio: pixels of the screen for one of a style sheet. }
procedure GetPixelRatio(C: TCall);
begin
  if This_(C).Frame <> nil then C.ReturnNumber(This_(C).Frame.Root.PixelRatio) else C.ReturnInt(0);
end;
{ Is the page from https or from this computer? Some interfaces exist only then. }
procedure GetSecure(C: TCall); begin C.ReturnFlag(C.Realm.IsSecure); end;

{ window.event, from the days of Internet Explorer: the event whose listener is running. }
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

{ A pop-up window has no bars; every other window has them all. }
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

{ Also what document.location gives. Both must be the same object. }
procedure GetLocation(C: TCall); begin ReturnLocation(C, This_(C)); end;
procedure GetHistory(C: TCall); begin C.Return(PartOf(This_(C), iHistory)); end;
procedure GetNavigator(C: TCall); begin C.Return(PartOf(This_(C), iNavigator)); end;
procedure GetScreen(C: TCall); begin C.Return(PartOf(This_(C), iScreen)); end;
procedure GetPerformance(C: TCall); begin C.Return(PartOf(This_(C), iPerformance)); end;
procedure GetExternal(C: TCall); begin C.Return(PartOf(This_(C), iExternal)); end;

{ alert, confirm and prompt. The program that holds the page shows them by way of Tell. If it does not want to, or if a
  sandbox forbids it, the page is answered as if the person had cancelled. }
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

{ The second half of close(). It runs in a task, so that the script which called it can end first. The page is asked
  with beforeunload whether it wants to stay, once it is loaded. }
procedure CloseTask(Window: TDOMWindow);
begin
  if (Window.Stage >= TLoadStage.kLoaded) and Window.Frame.WarnOfEnd then
    Exit;
  Window.Frame.Detach;
end;

{ window.close(). A page may only close a window that a script has opened, or one in which there has never been another
  page. }
procedure CloseWindow(C: TCall);
var
  F: TFrame;
begin
  F := This_(C).Frame;
  { only what a script opened }
  if (F = nil) or (F.Parent <> nil) or F.IsClosing or (F.Opener = nil) and not F.IsOfScript and
    (F.History.Count + F.PlacesBefore + F.PlacesAfter >= 2) then
    Exit;
  F.IsClosing := True;
  This_(C).Post(CloseTask);
end;

{ window.stop(): what a person does with the button that stops the loading. What has been read of the page remains. }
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

{ Reads the third argument of window.open, such as 'width=300,noopener'. The rules follow core/page/create_window.cc:
  names end at spaces, '=' or ','; a word without a value means yes. As soon as any word but noopener and noreferrer is
  said, all bars that are not named are off, and a window that lacks one of them is a pop-up. }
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

  { A value: nothing, yes and true are 1; otherwise the digits at its start, as the function atoi of C reads them. }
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

  { Notes whether this bar is wanted. }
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
  { Until a word is said the window is an ordinary one with everything around it. }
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
    { What stands behind the name. Without a '=' this passes over spaces only, and so ends at the comma. }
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
  { noreferrer means noopener too. }
  Result.HasOpener := Result.HasOpener and Result.HasReferrer;
  Result.IsPopup := Popup = 1;
  { popup=... decides alone if it is there; else the bars do. }
  if Popup < 0 then
    Result.IsPopup := HasBars <> [Low(TBar)..High(TBar)];
end;

{ window.open(address, target, features). It opens a new window, or sends a page into one that has this name already,
  and gives its proxy; null if nothing was opened or if the features said noopener. }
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
  { Addresses are taken relative to the page whose script began, which need not be the one whose open() is called. }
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
  { No new windows from a sandbox without allow-popups, nor while pages are being told that they go. }
  if IsNew and ((TSandboxFlag.kPopups in W.Sandbox) or (Farewells > 0)) then
    Exit;
  if not IsNew and not MayNavigate(W, F) then
    Exit;
  if IsNew then
  begin
    { One click of the person is good for one window only. }
    ConsumeActivation(W);
    { Names with an underscore mean something ('_blank'), and are not the name of the new window. }
    if Target[1] = '_' then
      Target := '';
    F := NewPage(Target, W.Frame);
    F.IsOfScript := True;
    { The new page starts with a copy of sessionStorage. }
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
  { about:blank is there already in a new window, so nothing needs to be loaded for it. }
  if (Address <> '') and not (IsNew and Url.IsAboutBlank) then
  begin
    Request := TFetchRequest.Get(Url);
    if not Features.HasReferrer then
      Request.ReferrerPolicy := 'no-referrer';
    F.Navigate(Request, TNavigationKind.kLink, Asks);
  end
  else if IsNew then
    F.Window.IsInitial := True;
  { A frame that was there before gets this page as its opener. For the page's own frames that would make no sense. }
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

{ Delivers the message, provided that the window still has the origin that the sender wanted. }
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

{ window.postMessage(message, targetOrigin, transfer), or with the last two in one object. The message is copied now, by
  the rules of structured cloning, and arrives in a task. }
procedure PostMessage_(C: TCall);
var
  T: TPostTask;
  List: PIdlValue;
  Transfer: TTagged;
  Bytes: RawByteString;
  Ports: TPortNumbers;
  Url: TGURL;
  I: LongInt;
begin
  T := TPostTask.Create;
  T.Target := This_(C);
  T.Source := WindowOfRealm(CallerRealm);
  T.Origin := T.Source.Origin;
  T.Sender := T.Source.Security;
  { '/' stands for the origin of the sender, and is what counts if nothing is said. }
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
    { Any address will do; only its origin counts. }
    T.Wanted := OriginText(Url);
  end;
  Transfer := UndefinedValue;
  { The bindings have turned the list into items already. The serializer wants an array of JavaScript again. }
  if List <> nil then
  begin
    Transfer := NewArray([]);
    for I := 0 to High(List.Items) do
      ArrayPush(Transfer, List.Items[I].Value);
  end;
  if not MakeMessage(C, T.Target.Realm, Transfer, T.Message) then
    Exit;
  if (T.Target.Frame = nil) or not T.Target.Frame.IsRemote then
  begin
    PostTask(T);
    Exit;
  end;
  PackMessage(T.Target.Realm, T.Message, Bytes, Ports);
  if Assigned(PostsElsewhere) and (T.Source.Frame <> nil) then
    PostsElsewhere(T.Target.Frame, T.Source.Frame, T.Origin, T.Wanted, Bytes, Ports);
end;

procedure PostHasCome(Target, Source: TFrame; const Origin, Wanted: UnicodeString; const Bytes: RawByteString;
  const Ports: TPortNumbers);
var
  T: TPostTask;
begin
  T := TPostTask.Create;
  T.Target := Target.Window;
  { the one who has sent it may be gone by now }
  if Source <> nil then
  begin
    T.Source := Source.Window;
    T.Sender := Source.Window.Security;
  end;
  T.Origin := Origin;
  T.Wanted := Wanted;
  T.Message := UnpackMessage(Target.Window.Realm, Bytes, Ports);
  PostTask(T);
end;

{ --- what every global object has --- }

{ Text to base64. Each character is one byte, so only those up to 255 are allowed. Three bytes make four digits, and '='
  fills up the last group. }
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

{ Base64 to text, by the "forgiving" rules of the Infra standard: white space is passed over, and '=' at the end may be
  missing. }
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
  { One digit alone holds only six bits, which is not a byte. }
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
    { Six bits more; as soon as there are eight, a byte is taken from the top of them. }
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

{ The function runs as soon as the running script has ended, before any other task. }
procedure QueueMicrotask_(C: TCall);
begin
  EnqueueMicrotask(C.Value(0));
end;

{ Makes an exception known as if nobody had caught it: the event error at the window, and a line in the console. }
procedure ReportError_(C: TCall);
begin
  ReportError(C.Realm, C.Value(0));
end;

{ A deep copy of a value, with the machinery of postMessage but without sending anything. }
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

{ Which elements window.name finds: any by its id, but only embed, form, img and object by their attribute name. }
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

{ A property of the window that is not there as such: perhaps it is the name of a frame, or of an element. One element
  is given itself, several come as a collection. This is asked for every unknown name, thus also for each typeof of a
  global variable that does not exist. }
procedure NamedInWindow(C: TCall);
var
  W: TDOMWindow;
  Name: UnicodeString;
  F: TFrame;
  L: TLiveList;
  N: TNode;
  Wanted: TAtomicString;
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
  { So the page is first searched quickly for anything of that name, before a live list is made, which would have to be
    kept up to date from then on. Every text of an attribute is there only once, so comparing addresses is enough. }
  Wanted := TAtomicString.Create(Name);
  while N <> nil do
  begin
    if TElement(N).Attributes.Size > 0 then
      if (TElement(N).GetIdAttribute = Wanted) or (TElement(N).GetAttribute(kNameAttr) = Wanted) then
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

{ The address of the page of a call. }
function UrlOf(C: TCall): TGURL; inline;
begin
  Result := GURL(This_(C).Document.Url);
end;

{ The parts of an address are kept in UTF-8; scripts want UTF-16. }
function Wide(const S: RawByteString): UnicodeString; inline;
begin
  Result := UTF8Decode(S);
end;

{ Sends the frame of this Location somewhere else. Who may do that is decided by the page that calls, and the new page
  gets its origin and its referrer from there. }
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

{ href, and what a Location is as a text. }
procedure LocationHref(C: TCall); begin C.ReturnText(This_(C).Document.Url); end;
procedure LocationOrigin(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kOrigin)); end;
procedure LocationProtocol(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kProtocol)); end;
procedure LocationHost(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHost)); end;
procedure LocationHostname(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHostname)); end;
procedure LocationPort(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kPort)); end;
procedure LocationPathname(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kPathname)); end;
procedure LocationSearch(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kSearch)); end;
procedure LocationHash(C: TCall); begin C.ReturnText(UrlPartText(UrlOf(C), TUrlPart.kHash)); end;

{ location.href = address, and location.assign(address). }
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

{ Changes one part of the address, for example the host, and goes there. A part that makes no valid address is ignored
  without an error, except for something that cannot be a protocol at all. }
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

{ location.hash = text only scrolls and never loads the page again. Setting what is there already does nothing, or else
  each script that does so would add a step to the history. }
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

{ Like assign, but the page before it does not remain in the history. }
procedure LocationReplace(C: TCall);
var
  Url: TGURL;
begin
  if AddressOf(C, Url) then
    Go(C, Url, TNavigationKind.kReplace);
end;

{ Loads the same page again. }
procedure LocationReload(C: TCall); begin if This_(C).Frame <> nil then This_(C).Frame.Reload; end;

{ The origins of all pages around this one, from the inside to the outside. }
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

{ The frame whose history a call is about. If the page is no longer shown it throws the SecurityError, and all handlers
  below then return without a value. }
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

{ How many entries there are for the whole window, those of its frames included. }
procedure HistoryLength(C: TCall);
begin
  if FrameOf(C) <> nil then
    with FrameOf(C).Top do
      { In another process than that of the topmost page PlacesBefore is all there are. }
      if History = nil then C.ReturnInt(PlacesBefore) else C.ReturnInt(PlacesBefore + History.Count + PlacesAfter);
end;

{ What pushState or replaceState have left with this entry. }
procedure HistoryState(C: TCall);
begin
  if FrameOf(C) <> nil then
    C.ReturnValue(This_(C).HistoryState);
end;

{ Does the browser scroll to the old place when somebody comes back, or does the page do that by itself? }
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

{ back, forward and go only ask for it. The page changes in a later task. }
procedure HistoryBack(C: TCall); begin if FrameOf(C) <> nil then FrameOf(C).Traverse(-1); end;
procedure HistoryForward(C: TCall); begin if FrameOf(C) <> nil then FrameOf(C).Traverse(1); end;

{ go(0), and go() too, load the page again. }
procedure HistoryGo(C: TCall);
begin
  if FrameOf(C) = nil then
    Exit;
  if C.Has(0) then
    FrameOf(C).Traverse(C.Int(0))
  else
    FrameOf(C).Traverse(0);
end;

{ pushState may only invent addresses that the server of this page answers for: the same scheme, name, password, host
  and port. For files the path has to be the same, and for data: and the like all but the fragment. After the function
  CanChangeToUrlForHistoryApi of document.cc. }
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

{ pushState and replaceState. The state is copied first, since that can fail or run scripts. }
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
  { The empty page that a frame has at first never counts as a place to go back to. }
  if W.IsInitial then
    Kind := TNavigationKind.kReplace;
  F.SetState(Url, M.Data, Kind);
end;

procedure PushState(C: TCall); begin ChangeState(C, TNavigationKind.kPush); end;
procedure ReplaceState(C: TCall); begin ChangeState(C, TNavigationKind.kReplace); end;

{ --- Navigator, Screen --- }

{ All members of Navigator that are plain texts. Most of them have been frozen for decades. }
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
    C.ReturnText(Copy(UnicodeString(kUserAgent), 9, MaxInt))
  else if Name = 'platform' then
    C.ReturnText('Linux x86_64')
  else if Name = 'product' then
    C.ReturnText('Gecko')
  else if Name = 'productSub' then
    C.ReturnText('20030107')
  else if Name = 'vendor' then
    C.ReturnText('Google Inc.')
  else if Name = 'userAgent' then
    C.ReturnText(kUserAgent)
  else if Name = 'language' then
    C.ReturnText('en-US')
  else
    C.ReturnText('');
end;

{ A frozen array that is the same object each time. It is made for the first who asks. }
procedure NavigatorLanguages(C: TCall);
begin
  if This_(C).Parts['languages'] = nil then
    This_(C).Parts['languages'] := TValueHolder.Create(FrozenTexts(C.Realm, ['en-US', 'en']));
  C.ReturnValue(TValueHolder(This_(C).Parts['languages']).Value);
end;

{ How many bits a pixel has. All browsers say 24, whatever the screen can do. }
procedure ScreenDepth(C: TCall); begin C.ReturnInt(24); end;

{ What event.timeStamp says: the time on the clock of the page whose script made the event. }
function TimeOfEvent: Double;
begin
  Result := 0;
  if CurrentRealm <> nil then
    Result := WindowOfRealm(CurrentRealm).Now;
end;

{ --- the document in a window --- }

{ null for documents that no window shows, such as those of DOMParser. }
procedure DocumentLocation(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnNull
  else
    ReturnLocation(C, Shown(C));
end;

{ loading, interactive or complete. Documents without a window are always complete. }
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

{ document.defaultView: the window that shows it. }
procedure DocumentView(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnNull
  else
    C.ReturnValue(Shown(C).Realm.GlobalProxy);
end;

{ The script element whose text is running. }
procedure DocumentScript(C: TCall); begin C.Return(CurrentScript(TDocument(C.This))); end;

{ The address of the page that led here, as far as its referrer policy allows. }
procedure DocumentReferrer(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnText('')
  else
    C.ReturnText(Shown(C).Referrer);
end;

{ The host, or what the page has made of it with SetDomain. }
procedure DocumentDomain(C: TCall);
begin
  if Shown(C) = nil then
    C.ReturnText('')
  else if Shown(C).Security.Domain <> '' then
    C.ReturnText(Shown(C).Security.Domain)
  else
    C.ReturnText(Wide(GURL(Shown(C).Origin).Host));
end;

{ document.domain = 'example.org' lets pages of a.example.org and b.example.org into each other. It must be the own host
  or an end of it that starts after a dot. There is no list of public suffixes here, so instead at least one dot is
  demanded. }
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
  { A page that has its origin to itself keeps it, without an error. }
  else if not Shown(C).Security.IsKeyed then
    Shown(C).Security.Domain := S;
end;

{ lastModified. The answer of the server is not looked at yet, so it is always now, which is right for pages that say
  nothing. }
procedure DocumentModified(C: TCall);
var
  T: TTime.TExploded;

  { Always two digits, as in 01/02/2026. }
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

{ A page that is shown in a window counts as visible. }
{ Is the page of this document one that nobody sees? }
function IsUnseen(C: TCall): Boolean;
var
  Window: TDOMWindow;
begin
  Window := Shown(C);
  Result := (Window = nil) or Window.Frame.Root.IsHidden;
end;

procedure DocumentHidden(C: TCall); begin C.ReturnFlag(IsUnseen(C)); end;

procedure DocumentVisibility(C: TCall);
begin
  if IsUnseen(C) then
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

{ document.cookie: all cookies that belong to the address, but not those marked HttpOnly. }
procedure GetCookie(C: TCall);
begin
  if (Shown(C) <> nil) and Shown(C).IsNobodys then
    NoCookies(C)
  else if Shown(C) <> nil then
    C.ReturnText(UTF8Decode(CookiesForScript(GURL(TDocument(C.This).Url), CookieAskerOf(Shown(C)))))
  else
    C.ReturnText('');
end;

{ Takes a single cookie, with its attributes behind it. The others remain. }
procedure SetCookie(C: TCall);
begin
  if (Shown(C) <> nil) and Shown(C).IsNobodys then
    NoCookies(C)
  else if Shown(C) <> nil then
    TakeCookieOfScript(GURL(TDocument(C.This).Url), UTF8Encode(C.Text(0)), CookieAskerOf(Shown(C)));
end;

{ --- writing --- }

{ document.open() removes all listeners in the document, those within shadow trees included. }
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

{ While the parser runs the constructor of a custom element, that one must not write into the document. }
function IsBanned(C: TCall; Document: TDocument; const Name: UnicodeString): Boolean;
begin
  Result := Document.WriteBans > 0;
  if Result then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'Custom Element constructor should not use ' + Name + '().');
end;

{ document.open(): empties the document and waits for texts of write(). The steps are those of "document open steps" in
  HTML, in the same order, since scripts can see most of them. }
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
    { Nothing happens while a script of the parser runs: a write() from there goes to where the parser is. Nor when the
      page has been stopped or is about to go. }
    if (W.Parser <> nil) and (W.Parser.Level > 0) or W.IsStopped or W.IsLeaving or W.IsWarned then
      Exit;
    { A page that was on its way into the frame does not come any more. }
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
  { The document takes the address of the page whose script has opened it. }
  if (From.Document <> Document) and W.IsShown then
    Document.Url := UrlText(GURL(From.Document.Url).GetWithoutRef);
  OpenDocument(W);
  W.Parser.IsOfScript := True;
  W.SetReadyState(TReadyState.kLoading);
end;

{ document.open has two meanings: with three arguments it is the same as window.open. }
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

{ Puts a text before what the parser reads next. If the page has been read already, it is opened anew, which removes
  everything in it. }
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
  { No parser that waits for texts, and none that runs a script: only then does it need opening. Scripts that were
    loaded with async or defer may not do that (IgnoredWrites). }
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

{ write takes any number of texts and joins them. }
function AllTexts(C: TCall): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to C.Count - 1 do
    Result := Result + TextOf(C.Args[I]^);
end;

procedure DocumentWrite(C: TCall); begin WriteText(C, TDocument(C.This), AllTexts(C)); end;
{ The same with an end of line. }
procedure DocumentWriteln(C: TCall); begin WriteText(C, TDocument(C.This), AllTexts(C) + #10); end;

{ Ends a document that a script has opened. The rest of the page is read now, and the event load follows. For a page
  that the network is still reading it does nothing. }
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

{ The hooks first, by which units that stand below this one reach it; then each member with its handlers. Members of
  Chromium that are missing in this list do not exist for scripts at all, so that a page which looks for them finds them
  missing. }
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
  Getter(Window_devicePixelRatio, GetPixelRatio);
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
  Getter(NavigatorCookies_cookieEnabled, GetTrue);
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
