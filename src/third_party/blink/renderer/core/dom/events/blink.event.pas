{ blink.event - events, who listens to them, and the way that they take through a page. After core/dom/events/event.*,
  event_target.*, event_dispatcher.*, event_path.*, event_listener_map.*, registered_event_listener.*,
  core/dom/abort_signal.* and abort_controller.* of Blink, Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll,
  1999 Antti Koivisto, 2001 Peter Kelly, 2001 Tobias Anton, 2003-2011 Apple Inc., 2006 Alexey Proskuryakov and others.
  Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:

  - The way is found as the DOM standard describes it: each target knows its parent. Blink builds it at once from the
    trees of the page, which has the same result.
  - Events such as MouseEvent have no class of their own: they are a TEvent with the dictionary that their constructor
    takes, whose fields are their attributes. }
unit blink.event;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$modeswitch nestedprocvars}

interface

uses
  blink.heap, blink.script_wrappable, blink.idl, blink.v8_binding, v8.objects;

const
  { phases }
  kNoPhase = 0;
  kCapturingPhase = 1;
  kAtTarget = 2;
  kBubblingPhase = 3;

type
  TScriptWrappables = array of TScriptWrappable;
  TEventTarget = class;
  TAbortSignal = class;

  { one place on the way }
  TPathEntry = record
    Target: TEventTarget;
    { what that one sees as target, or nil if it is only passed }
    Shown, Related: TEventTarget;
    IsClosedRoot, IsSlotInClosedTree, IsInShadowTree: Boolean;
  end;

  TEvent = class(TScriptWrappable)
  private
    FInterface: LongInt;
  public
    EventType: UnicodeString;
    Target, CurrentTarget, RelatedTarget: TEventTarget;
    Phase: LongInt;
    Path: array of TPathEntry;
    Bubbles, Cancelable, Composed, IsTrusted: Boolean;
    IsInitialized, IsDispatching, IsPropagationStopped, IsImmediatelyStopped, IsCanceled, IsInPassive: Boolean;
    TimeStamp: Double;
    { of the interfaces that come from Event }
    Fields: TIdlValue;
    { of CustomEvent and others: a value that initXEvent can change }
    Detail: TTagged;
    constructor Create(const AType: UnicodeString; ABubbles: Boolean = False; ACancelable: Boolean = False;
      AComposed: Boolean = False);
    { one of another interface. Its fields have what the dictionary says if nobody sets them }
    constructor CreateOf(AInterface: LongInt; const AType: UnicodeString; ABubbles: Boolean = False;
      ACancelable: Boolean = False; AComposed: Boolean = False);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    procedure SetCanceled;
    procedure Initialize(const AType: UnicodeString; ABubbles, ACancelable: Boolean);
  end;

  { Somebody who listens for one type of event: a function of a script, an attribute such as onclick, or the browser
    itself. }
  TEventListener = class(TGarbageCollected)
  public
    EventType: UnicodeString;
    { a function, or an object with handleEvent. 0 if Handler is there }
    Callback: TTagged;
    { of the browser }
    Handler: procedure(Listener: TEventListener; Event: TEvent) of object;
    Capture, Passive, HasPassive, Once, IsRemoved: Boolean;
    { of onclick and the like: Callback is its value, or it is Source, as it was written in the document }
    IsAttribute, IsLazy: Boolean;
    Source: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TEventListenerProcedure = procedure(Listener: TEventListener; Event: TEvent) of object;

  { Anything that events can be sent to: nodes, windows, requests, workers and so on. The first group of methods lets
    the units above answer what only they know, for example what the parent of a node is; the answers here are those of
    an object that stands alone. }
  TEventTarget = class(TScriptWrappable)
  private
    FListeners: array of TEventListener;
  protected
    procedure ListenersChanged(const EventType: UnicodeString); virtual;
  public
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { --- of the DOM standard --- }
    { where an event goes from here, or nil }
    function EventParent(Event: TEvent): TEventTarget; virtual;
    { this one as Other may see it }
    function Retargeted(Other: TEventTarget): TEventTarget; virtual;
    { it is shown in a slot }
    function IsSlotted: Boolean; virtual;
    { its root is that of a shadow tree; and that is closed }
    function IsInShadow: Boolean; virtual;
    function IsInClosedShadow: Boolean; virtual;
    { it is the root of one that is closed }
    function IsClosedRoot: Boolean; virtual;
    function IsWindow: Boolean; virtual;
    { is the root of this one also above Other, or that itself? Shadow trees belong to their hosts here }
    function RootIncludes(Other: TEventTarget): Boolean; virtual;
    { what a click does }
    function HasActivationBehavior: Boolean; virtual;
    procedure PreActivation(Event: TEvent); virtual;
    procedure CanceledActivation(Event: TEvent); virtual;
    procedure Activate(Event: TEvent); virtual;
    { the page where its scripts run. nil if there is none: then nobody is called }
    function EventRealm: TRealm; virtual;
    { how the body of an attribute such as onclick becomes a function. 0 if it does not }
    function CompileHandler(Listener: TEventListener): TTagged; virtual;

    { --- listeners --- }
    procedure AddListener(const EventType: UnicodeString; Callback: TTagged; Capture: Boolean; Once: Boolean = False;
      HasPassive: Boolean = False; Passive: Boolean = False; Signal: TAbortSignal = nil);
    procedure RemoveListener(const EventType: UnicodeString; Callback: TTagged; Capture: Boolean);
    procedure Listen(const EventType: UnicodeString; Handler: TEventListenerProcedure; Capture: Boolean = False);
    { the same until Signal is aborted }
    procedure ListenUntil(Signal: TAbortSignal; const EventType: UnicodeString; Handler: TEventListenerProcedure;
      Capture, HasPassive, Passive: Boolean);
    procedure RemoveAllListeners;
    { Value is 0 or null if there is none any more }
    procedure SetAttributeListener(const EventType: UnicodeString; Value: TTagged);
    procedure SetLazyListener(const EventType, Source: UnicodeString);
    { null if there is none }
    function AttributeListener(const EventType: UnicodeString): TTagged;
    function HasListeners(const EventType: UnicodeString): Boolean;
    function HasListenersOnPath(const EventType: UnicodeString): Boolean;
    { one that may cancel an event of such a type }
    function HasBlockingListenersOnPath(const EventType: UnicodeString): Boolean;
    { False if somebody canceled it. Override: what the event has as target in place of this one }
    function DispatchEvent(Event: TEvent; Override_: TEventTarget = nil): Boolean;
    { a simple one of the browser }
    function Fire(const EventType: UnicodeString; Bubbles: Boolean = False; Cancelable: Boolean = False): Boolean;
  end;

  TAbortProcedure = procedure(Signal: TAbortSignal) of object;

  { Tells others that something is to be stopped. It takes away listeners, runs what others have asked for with
    AddAlgorithm, and fires "abort". }
  TAbortSignal = class(TEventTarget)
  private
    FListening: array of record
      Target: TEventTarget;
      Listener: TEventListener;
    end;
    FSources, FDependents: array of TAbortSignal;
  public
    { undefined until it is aborted }
    Reason: TTagged;
    IsAborted, IsDependent: Boolean;
    OnAbort: array of TAbortProcedure;
    { those that OnAbort belongs to }
    Owners: array of TGarbageCollected;
    Realm: TRealm;
    constructor Create(ARealm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    { Why is 0 for an AbortError }
    procedure Abort(Why: TTagged);
    { goes when one of those goes }
    procedure Follow(Source: TAbortSignal);
    procedure AddAlgorithm(Owner: TGarbageCollected; P: TAbortProcedure);
    procedure RemoveAlgorithms(Owner: TGarbageCollected);
  end;

  { Whoever has this one can abort; whoever has only its signal can listen. }
  TAbortController = class(TScriptWrappable)
  public
    Signal: TAbortSignal;
    constructor Create(Realm: TRealm);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

var
  { milliseconds since the page began }
  EventTime: function: Double;
  { who has the listener of an attribute: that of a body is often one of its window. nil if it has none }
  HandlerOwner: function(Target: TEventTarget; const EventType: UnicodeString): TEventTarget;
  { listeners to these need not say so to be passive. Nil if there are none }
  IsPassiveByDefault: function(Target: TEventTarget; const EventType: UnicodeString): Boolean;
  { a click or a press does not go beyond one that is disabled. Nil: there are none }
  StopsPresses: function(Target: TEventTarget): Boolean;
  { a script changed or dispatched something. For tests }
  EventCount: Int64;

{ the constructors and members of Event, EventTarget, AbortSignal and of all interfaces of events }
procedure RegisterEvents;
{ of an interface whose constructor takes a type and a dictionary }
procedure ConstructEvent(C: TCall);

{ goes when one of those goes that are not nil }
function AnySignal(Realm: TRealm; const Sources: array of TAbortSignal): TAbortSignal;

implementation

uses
  SysUtils, v8.contexts, v8.execution, v8.js_objects, v8.object_, v8.roots, v8.string_;

{ --- TEvent --- }

{ Events that the browser makes are trusted. Those of scripts lose that when they are made or dispatched. }
constructor TEvent.Create(const AType: UnicodeString; ABubbles, ACancelable, AComposed: Boolean);
begin
  if FInterface = 0 then
    FInterface := iEvent;
  EventType := AType;
  Bubbles := ABubbles;
  Cancelable := ACancelable;
  Composed := AComposed;
  IsInitialized := True;
  IsTrusted := True;
  Detail := NullValue;
  if Assigned(EventTime) then
    TimeStamp := EventTime();
end;

{ the dictionary that the constructor takes, or -1 }
function DictionaryOf(Interface_: LongInt): LongInt;
var
  F: PIdlFunction;
  I: LongInt;
begin
  Result := -1;
  if kIdlInterfaces[Interface_].ConstructorCount = 0 then
    Exit;
  F := @kIdlFunctions[kIdlInterfaces[Interface_].Constructor_];
  for I := F.First to F.First + F.Count - 1 do
    if TIdlKind(kIdlTypes[kIdlArguments[I].IdlType].Kind) = TIdlKind.kDictionary then
      Result := kIdlTypes[kIdlArguments[I].IdlType].Ref;
end;

constructor TEvent.CreateOf(AInterface: LongInt; const AType: UnicodeString; ABubbles, ACancelable,
  AComposed: Boolean);
var
  D: LongInt;
begin
  FInterface := AInterface;
  Create(AType, ABubbles, ACancelable, AComposed);
  D := DictionaryOf(AInterface);
  if D >= 0 then
    Fields := DefaultDictionary(D);
end;

procedure TEvent.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(CurrentTarget);
  Visitor.Trace(RelatedTarget);
  Visitor.TraceValue(Detail);
  TraceIdlValue(Fields, Visitor);
  for I := 0 to High(Path) do
  begin
    Visitor.Trace(Path[I].Target);
    Visitor.Trace(Path[I].Shown);
    Visitor.Trace(Path[I].Related);
  end;
end;

function TEvent.IdlInterface: LongInt;
begin
  Result := FInterface;
end;

{ preventDefault(). It does nothing in a listener that has promised to be passive. }
procedure TEvent.SetCanceled;
begin
  if Cancelable and not IsInPassive then
    IsCanceled := True;
end;

{ For initEvent(), with which old scripts fill in an event that document.createEvent has made. }
procedure TEvent.Initialize(const AType: UnicodeString; ABubbles, ACancelable: Boolean);
begin
  IsInitialized := True;
  IsPropagationStopped := False;
  IsImmediatelyStopped := False;
  IsCanceled := False;
  IsTrusted := False;
  Target := nil;
  EventType := AType;
  Bubbles := ABubbles;
  Cancelable := ACancelable;
end;

procedure TEventListener.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Callback);
end;

{ --- TEventTarget: what others know better --- }

procedure TEventTarget.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FListeners) do
    Visitor.Trace(FListeners[I]);
end;

function TEventTarget.IdlInterface: LongInt;
begin
  Result := iEventTarget;
end;

procedure TEventTarget.ListenersChanged(const EventType: UnicodeString);
begin
end;

function TEventTarget.EventParent(Event: TEvent): TEventTarget;
begin
  Result := nil;
end;

function TEventTarget.Retargeted(Other: TEventTarget): TEventTarget;
begin
  Result := Self;
end;

function TEventTarget.IsSlotted: Boolean;
begin
  Result := False;
end;

function TEventTarget.IsInShadow: Boolean;
begin
  Result := False;
end;

function TEventTarget.IsInClosedShadow: Boolean;
begin
  Result := False;
end;

function TEventTarget.IsClosedRoot: Boolean;
begin
  Result := False;
end;

function TEventTarget.IsWindow: Boolean;
begin
  Result := False;
end;

function TEventTarget.RootIncludes(Other: TEventTarget): Boolean;
begin
  Result := False;
end;

function TEventTarget.HasActivationBehavior: Boolean;
begin
  Result := False;
end;

procedure TEventTarget.PreActivation(Event: TEvent);
begin
end;

procedure TEventTarget.CanceledActivation(Event: TEvent);
begin
end;

procedure TEventTarget.Activate(Event: TEvent);
begin
end;

function TEventTarget.EventRealm: TRealm;
begin
  Result := nil;
end;

function TEventTarget.CompileHandler(Listener: TEventListener): TTagged;
begin
  Result := NullValue;
end;

{ --- listeners --- }

{ Remembers in the signal that this listener goes with it. }
procedure RemoveWhenAborted(Signal: TAbortSignal; Target: TEventTarget; Listener: TEventListener);
begin
  SetLength(Signal.FListening, Length(Signal.FListening) + 1);
  Signal.FListening[High(Signal.FListening)].Target := Target;
  Signal.FListening[High(Signal.FListening)].Listener := Listener;
end;

{ The same function for the same type and phase is only added once. }
procedure TEventTarget.AddListener(const EventType: UnicodeString; Callback: TTagged; Capture, Once, HasPassive,
  Passive: Boolean; Signal: TAbortSignal);
var
  L: TEventListener;
begin
  if (Signal <> nil) and Signal.IsAborted then
    Exit;
  for L in FListeners do
    if (L.Callback = Callback) and not L.IsAttribute and (L.Capture = Capture) and (L.EventType = EventType) then
      Exit;
  L := TEventListener.Create;
  L.EventType := EventType;
  L.Callback := Callback;
  L.Capture := Capture;
  L.Once := Once;
  L.HasPassive := HasPassive;
  L.Passive := Passive;
  if not HasPassive and Assigned(IsPassiveByDefault) then
    L.Passive := IsPassiveByDefault(Self, EventType);
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := L;
  if Signal <> nil then
    RemoveWhenAborted(Signal, Self, L);
  ListenersChanged(EventType);
end;

{ The mark IsRemoved is for a dispatch that is under way: it works on a copy of the list and must not call this one any
  more. }
procedure RemoveAt(Target: TEventTarget; Index: LongInt);
var
  EventType: UnicodeString;
begin
  EventType := Target.FListeners[Index].EventType;
  Target.FListeners[Index].IsRemoved := True;
  Delete(Target.FListeners, Index, 1);
  Target.ListenersChanged(EventType);
end;

{ The same for a listener whose place is not known. }
procedure RemoveIt(Target: TEventTarget; Listener: TEventListener);
var
  I: LongInt;
begin
  for I := 0 to High(Target.FListeners) do
    if Target.FListeners[I] = Listener then
    begin
      RemoveAt(Target, I);
      Exit;
    end;
end;

{ Whoever wants to remove a listener has to name the same function, type and phase as when adding it. }
procedure TEventTarget.RemoveListener(const EventType: UnicodeString; Callback: TTagged; Capture: Boolean);
var
  I: LongInt;
begin
  for I := 0 to High(FListeners) do
    if (FListeners[I].Callback = Callback) and not FListeners[I].IsAttribute and (FListeners[I].Capture = Capture) and
      (FListeners[I].EventType = EventType) then
    begin
      RemoveAt(Self, I);
      Exit;
    end;
end;

{ For the browser. These are found by HasListeners like all others. }
procedure TEventTarget.Listen(const EventType: UnicodeString; Handler: TEventListenerProcedure; Capture: Boolean);
var
  L: TEventListener;
begin
  L := TEventListener.Create;
  L.EventType := EventType;
  L.Handler := Handler;
  L.Capture := Capture;
  SetLength(FListeners, Length(FListeners) + 1);
  FListeners[High(FListeners)] := L;
end;

procedure TEventTarget.ListenUntil(Signal: TAbortSignal; const EventType: UnicodeString;
  Handler: TEventListenerProcedure; Capture, HasPassive, Passive: Boolean);
var
  L: TEventListener;
begin
  Listen(EventType, Handler, Capture);
  L := FListeners[High(FListeners)];
  L.HasPassive := HasPassive;
  L.Passive := Passive;
  if not HasPassive and Assigned(IsPassiveByDefault) then
    L.Passive := IsPassiveByDefault(Self, EventType);
  RemoveWhenAborted(Signal, Self, L);
  ListenersChanged(EventType);
end;

procedure TEventTarget.RemoveAllListeners;
begin
  while FListeners <> nil do
    RemoveAt(Self, High(FListeners));
end;

{ of an attribute, or nil }
function FindAttribute(Target: TEventTarget; const EventType: UnicodeString): TEventListener;
begin
  for Result in Target.FListeners do
    if Result.IsAttribute and (Result.EventType = EventType) then
      Exit;
  Result := nil;
end;

{ The listener of an attribute keeps its place in the order when its value changes. It only gets a new one after it was
  removed. }
function ListenerForAttribute(Target: TEventTarget; const EventType: UnicodeString): TEventListener;
begin
  Result := FindAttribute(Target, EventType);
  if Result <> nil then
    Exit;
  Result := TEventListener.Create;
  Result.EventType := EventType;
  Result.IsAttribute := True;
  SetLength(Target.FListeners, Length(Target.FListeners) + 1);
  Target.FListeners[High(Target.FListeners)] := Result;
end;

{ For element.onclick = value. Anything but an object removes the listener. }
procedure TEventTarget.SetAttributeListener(const EventType: UnicodeString; Value: TTagged);
var
  L: TEventListener;
begin
  if (Value = 0) or not IsReceiver(Value) then
  begin
    L := FindAttribute(Self, EventType);
    if L <> nil then
      RemoveIt(Self, L);
    Exit;
  end;
  L := ListenerForAttribute(Self, EventType);
  L.IsLazy := False;
  L.Source := '';
  L.Callback := Value;
  ListenersChanged(EventType);
end;

{ For onclick="..." in the document. The text is only compiled when it is needed, because most are never called. }
procedure TEventTarget.SetLazyListener(const EventType, Source: UnicodeString);
var
  L: TEventListener;
begin
  L := ListenerForAttribute(Self, EventType);
  L.IsLazy := True;
  L.Source := Source;
  L.Callback := 0;
  ListenersChanged(EventType);
end;

{ its function, which may have to be made first. 0 if there is none }
function CallbackOf(Target: TEventTarget; L: TEventListener): TTagged;
begin
  if L.IsLazy then
  begin
    L.IsLazy := False;
    L.Callback := Target.CompileHandler(L);
  end;
  Result := L.Callback;
  if Result = NullValue then
    Result := 0;
end;

function TEventTarget.AttributeListener(const EventType: UnicodeString): TTagged;
var
  L: TEventListener;
begin
  L := FindAttribute(Self, EventType);
  if L = nil then
    Exit(NullValue);
  Result := CallbackOf(Self, L);
  if Result = 0 then
    Result := NullValue;
end;

function TEventTarget.HasListeners(const EventType: UnicodeString): Boolean;
var
  L: TEventListener;
begin
  for L in FListeners do
    if L.EventType = EventType then
      Exit(True);
  Result := False;
end;

{ If there is one, scrolling has to wait for it. }
function TEventTarget.HasBlockingListenersOnPath(const EventType: UnicodeString): Boolean;
var
  T: TEventTarget;
  L: TEventListener;
begin
  T := Self;
  while T <> nil do
  begin
    for L in T.FListeners do
      if (L.EventType = EventType) and not L.Passive then
        Exit(True);
    T := T.EventParent(nil);
  end;
  Result := False;
end;

{ Lets the browser spare itself the making of events that nobody hears, for example for movements. }
function TEventTarget.HasListenersOnPath(const EventType: UnicodeString): Boolean;
var
  T: TEventTarget;
begin
  T := Self;
  while T <> nil do
  begin
    if T.HasListeners(EventType) then
      Exit(True);
    T := T.EventParent(nil);
  end;
  Result := False;
end;

{ --- the way --- }

{ Calls the function of an attribute. Besides being called it can answer: return false cancels the event. }
procedure CallAttribute(Listener: TEventListener; Function_: TTagged; Event: TEvent; Realm: TRealm);
var
  Value, This: TTagged;
  Args: array[0..4] of TTagged;
  IsError: Boolean;
  P: PIdlValue;
const
  kFields: array[0..4] of PAnsiChar = ('message', 'filename', 'lineno', 'colno', 'error');

  procedure MakeText;
  begin
    Value := ToString(Value);
  end;

var
  I: LongInt;
begin
  if not IsCallable(Function_) then
    Exit;
  This := Realm.Wrap(Event.CurrentTarget);
  IsError := (Event.EventType = 'error') and (Event.IdlInterface = iErrorEvent) and Event.CurrentTarget.IsWindow;
  { window.onerror gets the message and the place as five arguments, and cancels with true. }
  if IsError then
  begin
    for I := 0 to 4 do
    begin
      P := Event.Fields.Field(kFields[I]);
      Args[I] := UndefinedValue;
      if P <> nil then
        Args[I] := ValueOf(P^, Realm);
    end;
    if not CallScript(Realm, Function_, This, Args, Value) then
    begin
      ReportException(Realm);
      Exit;
    end;
    if Value = TrueValue then
      Event.SetCanceled;
    Exit;
  end;
  if not CallScript(Realm, Function_, This, [Realm.Wrap(Event)], Value) then
  begin
    ReportException(Realm);
    Exit;
  end;
  if (Listener.EventType = 'beforeunload') and Event.CurrentTarget.IsWindow then
  begin
    { a text, which is not the same as False }
    if (Event.IdlInterface <> iBeforeUnloadEvent) or IsNullOrUndefined(Value) then
      Exit;
    Event.SetCanceled;
    if (Event.Fields.FieldText('returnValue') = '') and RunInRealm(Realm, MakeText) then
      Event.Fields.PutText('returnValue', ToUnicodeString(Value));
  end
  else if Value = FalseValue then
    Event.SetCanceled;
end;

{ Calls all that listen at the current target in one phase, in the order in which they were added. }
function CallListeners(Event: TEvent; const EventType: UnicodeString; IsCapturing, IsInShadowTree: Boolean): Boolean;
var
  List: array of TEventListener;
  L: TEventListener;
  Realm, Home: TRealm;
  Function_, This, Value: TTagged;
  Before: TScriptWrappable;
  IsWindowEvent: Boolean;
begin
  Result := False;
  { A listener may add or remove others. New ones are not called for this event, so we work on a copy. }
  List := Copy(Event.CurrentTarget.FListeners);
  for L in List do
  begin
    if L.IsRemoved or (L.EventType <> EventType) then
      Continue;
    Result := True;
    if L.Capture <> IsCapturing then
      Continue;
    { Removed before the call, so that a new event of this type within it does not call it again. }
    if L.Once then
      RemoveIt(Event.CurrentTarget, L);
    { One of the browser. }
    if Assigned(L.Handler) then
    begin
      L.Handler(L, Event);
      if Event.IsImmediatelyStopped then
        Exit;
      Continue;
    end;
    Realm := Event.CurrentTarget.EventRealm;
    if Realm = nil then
      Continue;
    Function_ := CallbackOf(Event.CurrentTarget, L);
    if Function_ = 0 then
      Continue;
    { The function can come from another page, for example from that of a frame. Errors are reported there. }
    Home := RealmOfValue(Function_);
    if Home = nil then
      Home := Realm;
    { window.event, which shows nothing of what happens in shadow trees. }
    IsWindowEvent := not IsInShadowTree;
    Before := Home.CurrentEvent;
    if IsWindowEvent then
      Home.CurrentEvent := Event;
    if L.Passive then
      Event.IsInPassive := True;
    if L.IsAttribute then
      CallAttribute(L, Function_, Event, Realm)
    else if CallbackFunction(Home, Function_, 'handleEvent', Function_, This) then
    begin
      if This = UndefinedValue then
        This := Realm.Wrap(Event.CurrentTarget);
      if not CallScript(Home, Function_, This, [Realm.Wrap(Event)], Value) then
        ReportException(Home);
    end
    else
      ReportException(Home);
    Event.IsInPassive := False;
    if IsWindowEvent then
      Home.CurrentEvent := Before;
    if Event.IsImmediatelyStopped then
      Exit;
  end;
end;

{ One stop on the way. If nobody listens there, the old name with "webkit" is tried for those events that have one. }
procedure Invoke(Event: TEvent; Index: LongInt; IsCapturing: Boolean);
var
  I: LongInt;
  Other, Name: UnicodeString;
begin
  I := Index;
  { The nearest entry before this one that says what is shown as target. }
  while (I > 0) and (Event.Path[I].Shown = nil) do
    Dec(I);
  Event.Target := Event.Path[I].Shown;
  Event.RelatedTarget := Event.Path[Index].Related;
  if Event.IsPropagationStopped then
    Exit;
  Event.CurrentTarget := Event.Path[Index].Target;
  if CallListeners(Event, Event.EventType, IsCapturing, Event.Path[Index].IsInShadowTree) or not Event.IsTrusted then
    Exit;
  if Event.EventType = 'animationend' then
    Other := 'webkitAnimationEnd'
  else if Event.EventType = 'animationiteration' then
    Other := 'webkitAnimationIteration'
  else if Event.EventType = 'animationstart' then
    Other := 'webkitAnimationStart'
  else if Event.EventType = 'transitionend' then
    Other := 'webkitTransitionEnd'
  else if Event.EventType = 'wheel' then
    Other := 'mousewheel'
  else
    Exit;
  { scripts see the old name while it is called }
  Name := Event.EventType;
  Event.EventType := Other;
  CallListeners(Event, Other, IsCapturing, Event.Path[Index].IsInShadowTree);
  Event.EventType := Name;
end;

{ Adds a stop to the way. }
procedure Append(Event: TEvent; Target, Shown, Related: TEventTarget; IsSlotInClosedTree: Boolean);
var
  N: LongInt;
begin
  N := Length(Event.Path);
  SetLength(Event.Path, N + 1);
  Event.Path[N].Target := Target;
  Event.Path[N].Shown := Shown;
  Event.Path[N].Related := Related;
  Event.Path[N].IsSlotInClosedTree := IsSlotInClosedTree;
  Event.Path[N].IsInShadowTree := Target.IsInShadow;
  Event.Path[N].IsClosedRoot := Target.IsClosedRoot;
end;

{ "To dispatch" of the DOM standard. First the way is found, from the target up to the window. Then the event goes down
  on it (capturing), and up again (bubbling). At last what it does by itself is done, for example following a link,
  unless somebody has cancelled it. }
function TEventTarget.DispatchEvent(Event: TEvent; Override_: TEventTarget): Boolean;
var
  Activation, Related, Parent, Target_: TEventTarget;
  IsActivation, SlotInClosed, Clears, WasSlotted, IsPress: Boolean;
  I: LongInt;
begin
  IsPress := Event.IsTrusted and Assigned(StopsPresses) and InheritsIdl(Event.IdlInterface, iMouseEvent) and
    ((Event.EventType = 'mousedown') or (Event.EventType = 'mouseup') or (Event.EventType = 'click') or
    (Event.EventType = 'dblclick') or (Event.EventType = 'auxclick'));
  if IsPress and StopsPresses(Self) then
    Exit(True);
  Inc(EventCount);
  Event.IsDispatching := True;
  Event.Path := nil;
  if Override_ = nil then
    Override_ := Self;
  Activation := nil;
  Clears := False;
  Target_ := Self;
  { An event that comes from and goes to the same place, seen from outside of a shadow tree, is not sent: nothing has
    happened there. }
  Related := nil;
  if Event.RelatedTarget <> nil then
    Related := Event.RelatedTarget.Retargeted(Self);
  if (Self <> Related) or (Self = Event.RelatedTarget) then
  begin
    Append(Event, Self, Override_, Related, False);
    IsActivation := (Event.EventType = 'click') and InheritsIdl(Event.IdlInterface, iMouseEvent);
    if IsActivation and HasActivationBehavior then
      Activation := Self;
    WasSlotted := IsSlotted;
    SlotInClosed := False;
    Parent := EventParent(Event);
    { Each further stop. At the root of a shadow tree the target changes: outside, the host is shown in place of what is
      within. }
    while Parent <> nil do
    begin
      if IsPress and StopsPresses(Parent) then
        Break;
      if WasSlotted then
        SlotInClosed := Parent.IsInClosedShadow;
      WasSlotted := Parent.IsSlotted;
      Related := nil;
      if Event.RelatedTarget <> nil then
        Related := Event.RelatedTarget.Retargeted(Parent);
      if Parent.IsWindow or Target_.RootIncludes(Parent) then
      begin
        if IsActivation and Event.Bubbles and (Activation = nil) and Parent.HasActivationBehavior then
          Activation := Parent;
        Append(Event, Parent, nil, Related, SlotInClosed);
      end
      else if Parent = Related then
        Break
      else
      begin
        Target_ := Parent;
        if IsActivation and (Activation = nil) and Parent.HasActivationBehavior then
          Activation := Parent;
        Append(Event, Parent, Parent, Related, SlotInClosed);
      end;
      Parent := Parent.EventParent(Event);
      SlotInClosed := False;
    end;
    I := High(Event.Path);
    while Event.Path[I].Shown = nil do
      Dec(I);
    { If the last target is in a shadow tree, nothing of it may be left in the event after this. }
    Clears := Event.Path[I].Shown.IsInShadow or ((Event.Path[I].Related <> nil) and Event.Path[I].Related.IsInShadow);
    { A checkbox changes before the listeners are called, and back if the event gets cancelled. }
    if Activation <> nil then
      Activation.PreActivation(Event);
    { Down from the window. }
    for I := High(Event.Path) downto 0 do
    begin
      if Event.Path[I].Shown <> nil then
        Event.Phase := kAtTarget
      else
        Event.Phase := kCapturingPhase;
      Invoke(Event, I, True);
    end;
    { And up again. Stops where the event is "at its target" are called even if it does not bubble. }
    for I := 0 to High(Event.Path) do
    begin
      if Event.Path[I].Shown <> nil then
        Event.Phase := kAtTarget
      else if not Event.Bubbles then
        Continue
      else
        Event.Phase := kBubblingPhase;
      Invoke(Event, I, False);
    end;
  end;
  Event.Phase := kNoPhase;
  Event.CurrentTarget := nil;
  Event.Path := nil;
  Event.IsDispatching := False;
  Event.IsPropagationStopped := False;
  Event.IsImmediatelyStopped := False;
  if Clears then
  begin
    Event.Target := nil;
    Event.RelatedTarget := nil;
  end;
  if Activation <> nil then
    if Event.IsCanceled then
      Activation.CanceledActivation(Event)
    else
      Activation.Activate(Event);
  Result := not Event.IsCanceled;
end;

function TEventTarget.Fire(const EventType: UnicodeString; Bubbles, Cancelable: Boolean): Boolean;
begin
  Result := DispatchEvent(TEvent.Create(EventType, Bubbles, Cancelable));
end;

{ --- aborting --- }

function TAbortSignal.EventRealm: TRealm;
begin
  Result := Realm;
end;

constructor TAbortSignal.Create(ARealm: TRealm);
begin
  Realm := ARealm;
  Reason := UndefinedValue;
end;

procedure TAbortSignal.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Reason);
  Visitor.Trace(Realm);
  for I := 0 to High(FListening) do
  begin
    Visitor.Trace(FListening[I].Target);
    Visitor.Trace(FListening[I].Listener);
  end;
  for I := 0 to High(FSources) do
    Visitor.Trace(FSources[I]);
  for I := 0 to High(FDependents) do
    Visitor.Trace(FDependents[I]);
  for I := 0 to High(Owners) do
    Visitor.Trace(Owners[I]);
end;

function TAbortSignal.IdlInterface: LongInt;
begin
  Result := iAbortSignal;
end;

{ P is run when the signal is aborted. Owner is kept alive for that long and can take it back. }
procedure TAbortSignal.AddAlgorithm(Owner: TGarbageCollected; P: TAbortProcedure);
begin
  SetLength(OnAbort, Length(OnAbort) + 1);
  OnAbort[High(OnAbort)] := P;
  SetLength(Owners, Length(Owners) + 1);
  Owners[High(Owners)] := Owner;
end;

{ For an owner that has finished and does not care any more. }
procedure TAbortSignal.RemoveAlgorithms(Owner: TGarbageCollected);
var
  I, Count: LongInt;
begin
  { while they run the list is empty }
  if OnAbort = nil then
    Exit;
  Count := 0;
  for I := 0 to High(Owners) do
    if Owners[I] <> Owner then
    begin
      Owners[Count] := Owners[I];
      OnAbort[Count] := OnAbort[I];
      Inc(Count);
    end;
  SetLength(Owners, Count);
  SetLength(OnAbort, Count);
end;

{ For AbortSignal.any. If one is aborted already, the new one begins like that. }
function AnySignal(Realm: TRealm; const Sources: array of TAbortSignal): TAbortSignal;
var
  Source: TAbortSignal;
begin
  Result := TAbortSignal.Create(Realm);
  Result.IsDependent := True;
  for Source in Sources do
    if (Source <> nil) and Source.IsAborted then
    begin
      Result.IsAborted := True;
      Result.Reason := Source.Reason;
      Exit;
    end;
  for Source in Sources do
    if Source <> nil then
      Result.Follow(Source);
end;

{ First all that depend on this one are marked, and only then is anybody told. So everybody sees the same state. }
procedure TAbortSignal.Abort(Why: TTagged);
var
  Wanted: array of TAbortSignal;
  S: TAbortSignal;

  procedure Run(Signal: TAbortSignal);
  var
    List: array of TAbortProcedure;
    P: TAbortProcedure;
    I: LongInt;
  begin
    List := Signal.OnAbort;
    Signal.OnAbort := nil;
    for P in List do
      P(Signal);
    Signal.Owners := nil;
    for I := 0 to High(Signal.FListening) do
      RemoveIt(Signal.FListening[I].Target, Signal.FListening[I].Listener);
    Signal.FListening := nil;
    Signal.Fire('abort');
  end;

begin
  if IsAborted then
    Exit;
  IsAborted := True;
  if (Why = 0) or (Why = UndefinedValue) then
    Why := NewDOMException(TDOMExceptionCode.kAbortError, 'signal is aborted without reason');
  Reason := Why;
  Wanted := nil;
  for S in FDependents do
    if not S.IsAborted then
    begin
      S.IsAborted := True;
      S.Reason := Reason;
      SetLength(Wanted, Length(Wanted) + 1);
      Wanted[High(Wanted)] := S;
    end;
  Run(Self);
  for S in Wanted do
    Run(S);
end;

{ A signal that itself follows others is replaced by those. So there is never more than one step between a source and
  those that depend on it. }
procedure TAbortSignal.Follow(Source: TAbortSignal);
var
  S: TAbortSignal;
begin
  IsDependent := True;
  if Source.IsDependent then
  begin
    for S in Source.FSources do
      Follow(S);
    Exit;
  end;
  for S in FSources do
    if S = Source then
      Exit;
  SetLength(FSources, Length(FSources) + 1);
  FSources[High(FSources)] := Source;
  SetLength(Source.FDependents, Length(Source.FDependents) + 1);
  Source.FDependents[High(Source.FDependents)] := Self;
end;

constructor TAbortController.Create(Realm: TRealm);
begin
  Signal := TAbortSignal.Create(Realm);
end;

procedure TAbortController.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Signal);
end;

function TAbortController.IdlInterface: LongInt;
begin
  Result := iAbortController;
end;

{ --- what scripts call --- }

{ new Event(type, dictionary), for all interfaces. The dictionary itself is kept, as the attributes are its fields. }
procedure ConstructEvent(C: TCall);
var
  E: TEvent;
  P: PIdlValue;
begin
  E := TEvent.Create(C.Text(0));
  E.FInterface := C.Interface_;
  E.IsTrusted := False;
  if C.Has(1) then
  begin
    P := C.Args[1];
    E.Bubbles := P.FieldFlag('bubbles');
    E.Cancelable := P.FieldFlag('cancelable');
    E.Composed := P.FieldFlag('composed');
    if C.Interface_ <> iEvent then
      E.Fields := P^;
    { of a page: what it is in }
    { The object of the script is not needed any more. It could keep a whole page alive. }
    E.Fields.Value := UndefinedValue;
    P := P.Field('relatedTarget');
    if (P <> nil) and (P.Obj <> nil) then
      E.RelatedTarget := TEventTarget(P.Obj);
    P := C.Args[1].Field('detail');
    if (C.Interface_ = iCustomEvent) and (P <> nil) then
      E.Detail := P.Value;
  end;
  C.Return(E);
end;

{ If the dictionary does not have the field, the answer is the empty value of its type. }
procedure EventField(C: TCall);
var
  P: PIdlValue;
begin
  P := TEvent(C.This).Fields.Field(C.Member.Name);
  if P <> nil then
    C.Result := ValueOf(P^, C.Realm)
  else
    case TIdlKind(kIdlTypes[C.Member.First].Kind) of
      TIdlKind.kBoolean: C.ReturnFlag(False);
      TIdlKind.kByte..TIdlKind.kUnrestrictedDouble: C.ReturnInt(0);
      TIdlKind.kDOMString..TIdlKind.kUSVString, TIdlKind.kEnumeration: C.ReturnText('');
    else
      C.ReturnNull;
    end;
end;

procedure EventType_(C: TCall); begin C.ReturnText(TEvent(C.This).EventType); end;
procedure EventTarget_(C: TCall); begin C.Return(TEvent(C.This).Target); end;
procedure EventCurrentTarget(C: TCall); begin C.Return(TEvent(C.This).CurrentTarget); end;
procedure EventRelatedTarget(C: TCall); begin C.Return(TEvent(C.This).RelatedTarget); end;
procedure EventPhase_(C: TCall); begin C.ReturnInt(TEvent(C.This).Phase); end;
procedure EventBubbles(C: TCall); begin C.ReturnFlag(TEvent(C.This).Bubbles); end;
procedure EventCancelable(C: TCall); begin C.ReturnFlag(TEvent(C.This).Cancelable); end;
procedure EventComposed(C: TCall); begin C.ReturnFlag(TEvent(C.This).Composed); end;
procedure EventIsTrusted(C: TCall); begin C.ReturnFlag(TEvent(C.This).IsTrusted); end;
procedure EventDefaultPrevented(C: TCall); begin C.ReturnFlag(TEvent(C.This).IsCanceled); end;
procedure EventTimeStamp(C: TCall); begin C.ReturnNumber(TEvent(C.This).TimeStamp); end;
procedure WarningText(C: TCall); begin C.ReturnText(TEvent(C.This).Fields.FieldText('returnValue')); end;
procedure SetWarningText(C: TCall); begin TEvent(C.This).Fields.PutText('returnValue', C.Text(0)); end;
procedure EventReturnValue(C: TCall); begin C.ReturnFlag(not TEvent(C.This).IsCanceled); end;
procedure EventCancelBubble(C: TCall); begin C.ReturnFlag(TEvent(C.This).IsPropagationStopped); end;
procedure EventStop(C: TCall); begin TEvent(C.This).IsPropagationStopped := True; end;
procedure EventPreventDefault(C: TCall); begin TEvent(C.This).SetCanceled; end;
procedure CustomEventDetail(C: TCall); begin C.ReturnValue(TEvent(C.This).Detail); end;

{ event.returnValue = false is an old way to say preventDefault(). true does nothing. }
procedure EventSetReturnValue(C: TCall);
begin
  if not C.Flag(0) then
    TEvent(C.This).SetCanceled;
end;

procedure EventSetCancelBubble(C: TCall);
begin
  if C.Flag(0) then
    TEvent(C.This).IsPropagationStopped := True;
end;

procedure EventStopImmediate(C: TCall);
begin
  TEvent(C.This).IsPropagationStopped := True;
  TEvent(C.This).IsImmediatelyStopped := True;
end;

{ Nothing happens while the event is on its way. }
procedure EventInit(C: TCall);
var
  E: TEvent;
begin
  E := TEvent(C.This);
  if not E.IsDispatching then
    E.Initialize(C.Text(0), C.Flag(1), C.Flag(2));
end;

procedure CustomEventInit_(C: TCall);
begin
  EventInit(C);
  if not TEvent(C.This).IsDispatching then
    TEvent(C.This).Detail := C.Value(3);
end;

{ initUIEvent and the like: the fields in the order of Names behind the first three }
procedure InitFields(C: TCall; const Names: array of PAnsiChar);
var
  E: TEvent;
  I: LongInt;
  P: PIdlValue;
begin
  E := TEvent(C.This);
  if E.IsDispatching then
    Exit;
  E.Initialize(C.Text(0), C.Flag(1), C.Flag(2));
  if E.Fields.Items = nil then
    E.Fields := DefaultDictionary(DictionaryOf(E.IdlInterface));
  for I := 0 to High(Names) do
    if (Names[I] <> nil) and (I + 3 < C.Count) then
    begin
      P := E.Fields.Place(Names[I]);
      if P <> nil then
        P^ := C.Args[I + 3]^;
      if StrComp(Names[I], 'relatedTarget') = 0 then
        E.RelatedTarget := TEventTarget(C.Obj(I + 3));
    end;
end;

procedure UIEventInit_(C: TCall); begin InitFields(C, ['view', 'detail']); end;
procedure KeyboardEventInit_(C: TCall);
begin
  InitFields(C, ['view', 'key', 'location', 'ctrlKey', 'altKey', 'shiftKey', 'metaKey']);
end;
procedure MouseEventInit_(C: TCall);
begin
  InitFields(C, ['view', 'detail', 'screenX', 'screenY', 'clientX', 'clientY', 'ctrlKey', 'altKey', 'shiftKey',
    'metaKey', 'button', 'relatedTarget']);
end;
procedure CompositionEventInit_(C: TCall); begin InitFields(C, ['view', 'data']); end;
procedure TextEventInit_(C: TCall); begin InitFields(C, ['view', 'data']); end;
procedure StorageEventInit_(C: TCall);
begin
  InitFields(C, ['key', 'oldValue', 'newValue', 'url', 'storageArea']);
end;
procedure MessageEventInit_(C: TCall);
begin
  InitFields(C, ['data', 'origin', 'lastEventId', 'source', 'ports']);
end;

{ x and y are other names for clientX and clientY. }
procedure MouseEventX(C: TCall); begin C.ReturnNumber(TEvent(C.This).Fields.FieldNumber('clientX')); end;
procedure MouseEventY(C: TCall); begin C.ReturnNumber(TEvent(C.This).Fields.FieldNumber('clientY')); end;

{ Which key or button it was: for a mouse 1, 2 and 3, and not 0, 1 and 2 as in button. }
procedure UIEventWhich(C: TCall);
var
  E: TEvent;
begin
  E := TEvent(C.This);
  if E.Fields.Field('which') <> nil then
    if (E.Fields.FieldNumber('which') <> 0) or not InheritsIdl(E.IdlInterface, iMouseEvent) then
    begin
      C.ReturnNumber(E.Fields.FieldNumber('which'));
      Exit;
    end;
  if InheritsIdl(E.IdlInterface, iMouseEvent) then
    C.ReturnNumber(E.Fields.FieldNumber('button') + 1)
  else if InheritsIdl(E.IdlInterface, iKeyboardEvent) then
    C.ReturnNumber(E.Fields.FieldNumber('keyCode'))
  else
    C.ReturnInt(0);
end;

{ getModifierState('Shift') and so on. }
procedure ModifierState(C: TCall);
var
  E: TEvent;
  Name: AnsiString;
begin
  E := TEvent(C.This);
  if (C.Text(0) = 'Control') or (C.Text(0) = 'Alt') or (C.Text(0) = 'Shift') or (C.Text(0) = 'Meta') then
  begin
    Name := LowerCase(AnsiString(C.Text(0)));
    if Name = 'control' then
      Name := 'ctrl';
    C.ReturnFlag(E.Fields.FieldFlag(PAnsiChar(Name + 'Key')));
  end
  else if C.Text(0) = 'Accel' then
    C.ReturnFlag(E.Fields.FieldFlag('ctrlKey'))
  else
    C.ReturnFlag(E.Fields.FieldFlag(PAnsiChar('modifier' + AnsiString(C.Text(0)))));
end;

{ Level counts how deep we are in closed shadow trees, compared with the current target. What is deeper is not shown. }
procedure WalkPath(E: TEvent; First, Step, Level: LongInt; var List: TScriptWrappables);
var
  Hidden, Limit: LongInt;
  Enters, Leaves: Boolean;
begin
  Hidden := Level;
  Limit := Level;
  while (First >= 0) and (First <= High(E.Path)) do
  begin
    Enters := E.Path[First].IsClosedRoot;
    Leaves := E.Path[First].IsSlotInClosedTree;
    if Step > 0 then
    begin
      Enters := E.Path[First].IsSlotInClosedTree;
      Leaves := E.Path[First].IsClosedRoot;
    end;
    if Enters then
      Inc(Hidden);
    if Hidden <= Limit then
      if Step < 0 then
        Insert(TScriptWrappable(E.Path[First].Target), List, 0)
      else
        Insert(TScriptWrappable(E.Path[First].Target), List, Length(List));
    if Leaves then
    begin
      Dec(Hidden);
      if Hidden < Limit then
        Limit := Hidden;
    end;
    Inc(First, Step);
  end;
end;

{ composedPath(): the way of the event, without what the current target is not allowed to see. }
procedure EventComposedPath(C: TCall);
var
  E: TEvent;
  List: TScriptWrappables;
  I, Level: LongInt;
begin
  E := TEvent(C.This);
  List := nil;
  if (E.Path = nil) or (E.CurrentTarget = nil) then
  begin
    C.ReturnObjects([]);
    Exit;
  end;
  Insert(TScriptWrappable(E.CurrentTarget), List, 0);
  { How deep in closed trees is the current target? }
  Level := 0;
  I := High(E.Path);
  while I > 0 do
  begin
    if E.Path[I].IsClosedRoot then
      Inc(Level);
    if E.Path[I].Target = E.CurrentTarget then
      Break;
    if E.Path[I].IsSlotInClosedTree then
      Dec(Level);
    Dec(I);
  end;
  WalkPath(E, I - 1, -1, Level, List);
  WalkPath(E, I + 1, 1, Level, List);
  C.ReturnObjects(List);
end;

type
  { new EventTarget() }
  TPlainEventTarget = class(TEventTarget)
    Realm: TRealm;
    procedure Trace(Visitor: TVisitor); override;
    function EventRealm: TRealm; override;
  end;

procedure TPlainEventTarget.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
end;

function TPlainEventTarget.EventRealm: TRealm;
begin
  Result := Realm;
end;

procedure NewEventTarget(C: TCall);
var
  Target: TPlainEventTarget;
begin
  Target := TPlainEventTarget.Create;
  Target.Realm := C.Realm;
  C.Return(Target);
end;

{ of the third argument: a flag, or a dictionary }
function CaptureOf(C: TCall): Boolean;
begin
  if not C.Has(2) then
    Exit(False);
  if C.Args[2].Kind = TIdlKind.kDictionary then
    Exit(C.Args[2].FieldFlag('capture'));
  Result := C.Flag(2);
end;

{ A callback that is null is no error; it adds nothing. }
procedure AddEventListener(C: TCall);
var
  Options: PIdlValue;
  Signal: TAbortSignal;
  HasPassive, Passive, Once: Boolean;
begin
  Signal := nil;
  HasPassive := False;
  Passive := False;
  Once := False;
  if C.Has(2) and (C.Args[2].Kind = TIdlKind.kDictionary) then
  begin
    Options := C.Args[2];
    HasPassive := Options.Field('passive') <> nil;
    Passive := Options.FieldFlag('passive');
    Once := Options.FieldFlag('once');
    Signal := TAbortSignal(Options.FieldObj('signal'));
  end;
  if not C.IsNull(1) then
    TEventTarget(C.This).AddListener(C.Text(0), C.Value(1), CaptureOf(C), Once, HasPassive, Passive, Signal);
end;

procedure RemoveEventListener(C: TCall);
begin
  if not C.IsNull(1) then
    TEventTarget(C.This).RemoveListener(C.Text(0), C.Value(1), CaptureOf(C));
end;

{ dispatchEvent(event). It gives false if somebody has cancelled it. }
procedure DispatchFromScript(C: TCall);
var
  E: TEvent;
begin
  E := TEvent(C.Obj(0));
  if E.IsDispatching or not E.IsInitialized then
  begin
    if E.IsDispatching then
      C.Throw(TDOMExceptionCode.kInvalidStateError, 'The event is already being dispatched.')
    else
      C.Throw(TDOMExceptionCode.kInvalidStateError, 'The event provided is uninitialized.');
    Exit;
  end;
  E.IsTrusted := False;
  C.ReturnFlag(TEventTarget(C.This).DispatchEvent(E));
end;

{ All attributes on... share this. The name of the event is that of the attribute without "on". }
procedure HandlerGet(C: TCall);
var
  Target: TEventTarget;
begin
  Target := TEventTarget(C.This);
  if Assigned(HandlerOwner) then
    Target := HandlerOwner(Target, UnicodeString(C.Member.Name + 2));
  if Target = nil then
    C.ReturnNull
  else
    C.ReturnValue(Target.AttributeListener(UnicodeString(C.Member.Name + 2)));
end;

{ A null, or a target that is not there any more, is ignored. }
procedure HandlerSet(C: TCall);
var
  Target: TEventTarget;
begin
  Target := TEventTarget(C.This);
  if Assigned(HandlerOwner) then
    Target := HandlerOwner(Target, UnicodeString(C.Member.Name + 2));
  if Target <> nil then
    Target.SetAttributeListener(UnicodeString(C.Member.Name + 2), C.Value(0));
end;

procedure NewAbortController(C: TCall); begin C.Return(TAbortController.Create(C.Realm)); end;
procedure ControllerSignal(C: TCall); begin C.Return(TAbortController(C.This).Signal); end;
procedure ControllerAbort(C: TCall); begin TAbortController(C.This).Signal.Abort(C.Value(0)); end;
procedure SignalAborted(C: TCall); begin C.ReturnFlag(TAbortSignal(C.This).IsAborted); end;
procedure SignalReason(C: TCall); begin C.ReturnValue(TAbortSignal(C.This).Reason); end;

procedure SignalThrow(C: TCall);
begin
  if TAbortSignal(C.This).IsAborted then
    C.ThrowValue(TAbortSignal(C.This).Reason);
end;

{ AbortSignal.abort(reason): one that is aborted from the beginning. }
procedure SignalAbort(C: TCall);
var
  S: TAbortSignal;
begin
  S := TAbortSignal.Create(C.Realm);
  S.Abort(C.Value(0));
  C.Return(S);
end;

procedure SignalAny(C: TCall);
var
  Sources: array of TAbortSignal;
  I: LongInt;
begin
  SetLength(Sources, Length(C.Args[0].Items));
  for I := 0 to High(Sources) do
    Sources[I] := TAbortSignal(C.Args[0].Items[I].Obj);
  C.Return(AnySignal(C.Realm, Sources));
end;

{ new DOMException(message, name). Only the names from the old days have a number. }
procedure ExceptionConstructor(C: TCall);
var
  E: TDOMException;
  D: TDOMExceptionCode;
begin
  E := TDOMException.Create(TDOMExceptionCode.kUnknownError, C.Text(0));
  E.Name := C.Text(1);
  E.Code := 0;
  for D := Low(D) to High(D) do
    if UnicodeString(kErrorNames[D].Name) = E.Name then
      E.Code := kErrorNames[D].Code;
  C.Return(E);
end;

procedure ExceptionName_(C: TCall); begin C.ReturnText(TDOMException(C.This).Name); end;
procedure ExceptionMessage(C: TCall); begin C.ReturnText(TDOMException(C.This).Message); end;
procedure ExceptionCode_(C: TCall); begin C.ReturnInt(TDOMException(C.This).Code); end;

procedure RegisterEvents;
var
  I, J: LongInt;
  M: PIdlMember;
begin
  EventHandlerGet := HandlerGet;
  EventHandlerSet := HandlerSet;
  Method(EventTarget_constructor, NewEventTarget);
  Method(EventTarget_addEventListener, AddEventListener);
  Method(EventTarget_removeEventListener, RemoveEventListener);
  Method(EventTarget_dispatchEvent, DispatchFromScript);
  Getter(Event_type, EventType_);
  Getter(Event_target, EventTarget_);
  Getter(Event_srcElement, EventTarget_);
  Getter(Event_currentTarget, EventCurrentTarget);
  Getter(Event_eventPhase, EventPhase_);
  Getter(Event_bubbles, EventBubbles);
  Getter(Event_cancelable, EventCancelable);
  Getter(Event_composed, EventComposed);
  Getter(Event_isTrusted, EventIsTrusted);
  Getter(Event_defaultPrevented, EventDefaultPrevented);
  Getter(Event_timeStamp, EventTimeStamp);
  Attribute(Event_returnValue, EventReturnValue, EventSetReturnValue);
  Attribute(BeforeUnloadEvent_returnValue, WarningText, SetWarningText);
  Attribute(Event_cancelBubble, EventCancelBubble, EventSetCancelBubble);
  Method(Event_stopPropagation, EventStop);
  Method(Event_stopImmediatePropagation, EventStopImmediate);
  Method(Event_preventDefault, EventPreventDefault);
  Method(Event_initEvent, EventInit);
  Method(Event_composedPath, EventComposedPath);
  Getter(CustomEvent_detail, CustomEventDetail);
  Method(CustomEvent_initCustomEvent, CustomEventInit_);
  Method(UIEvent_initUIEvent, UIEventInit_);
  Getter(UIEvent_which, UIEventWhich);
  Method(KeyboardEvent_initKeyboardEvent, KeyboardEventInit_);
  Method(MouseEvent_initMouseEvent, MouseEventInit_);
  Method(CompositionEvent_initCompositionEvent, CompositionEventInit_);
  Method(TextEvent_initTextEvent, TextEventInit_);
  Method(StorageEvent_initStorageEvent, StorageEventInit_);
  Method(MessageEvent_initMessageEvent, MessageEventInit_);
  Method(KeyboardEvent_getModifierState, ModifierState);
  Method(MouseEvent_getModifierState, ModifierState);
  Getter(MouseEvent_x, MouseEventX);
  Getter(MouseEvent_y, MouseEventY);
  Getter(MouseEvent_pageX, MouseEventX);
  Getter(MouseEvent_pageY, MouseEventY);
  Getter(MouseEvent_offsetX, MouseEventX);
  Getter(MouseEvent_offsetY, MouseEventY);
  Getter(MouseEvent_layerX, MouseEventX);
  Getter(MouseEvent_layerY, MouseEventY);
  Getter(MouseEvent_relatedTarget, EventRelatedTarget);
  Getter(FocusEvent_relatedTarget, EventRelatedTarget);
  Method(AbortController_constructor, NewAbortController);
  Getter(AbortController_signal, ControllerSignal);
  Method(AbortController_abort, ControllerAbort);
  Getter(AbortSignal_aborted, SignalAborted);
  Getter(AbortSignal_reason, SignalReason);
  Method(AbortSignal_throwIfAborted, SignalThrow);
  Method(AbortSignal_abort, SignalAbort);
  Method(AbortSignal_any, SignalAny);
  Method(DOMException_constructor, ExceptionConstructor);
  Getter(DOMException_name, ExceptionName_);
  Getter(DOMException_message, ExceptionMessage);
  Getter(DOMException_code, ExceptionCode_);
  { the rest is in the dictionaries }
  for I := 0 to High(kIdlInterfaces) do
    if InheritsIdl(I, iEvent) then
    begin
      if (kIdlInterfaces[I].ConstructorCode <> 0) and (DictionaryOf(I) >= 0) and
        not HasHandler(kIdlInterfaces[I].ConstructorCode) then
        Method(kIdlInterfaces[I].ConstructorCode, ConstructEvent);
      ShowInterface(I);
      for J := kIdlInterfaces[I].First to kIdlInterfaces[I].First + kIdlInterfaces[I].Count - 1 do
      begin
        M := @kIdlMembers[J];
        if (TIdlMemberKind(M.Kind) = TIdlMemberKind.kAttribute) and not HasHandler(M.Code) then
          Getter(M.Code, EventField);
      end;
    end;
end;

end.
