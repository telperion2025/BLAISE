{ blink.script_controller - runs the scripts of a page, and tells it what they throw. After Chromium 150's
  third_party/blink/renderer/bindings/core/v8/script_controller.*, v8_script_runner.*, v8_initializer.*,
  js_event_handler_for_content_attribute.*, rejected_promises.* and core/execution_context/execution_context.*.
  Copyright 2008-2011 Google Inc., Apple Inc., 2014 The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.

  What is different here: scripts are compiled at once, and nothing is kept of that for the next time. }
unit blink.script_controller;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.local_frame;

{ False if it threw something, which the page knows then. Name is the address that errors in it have }
function RunClassicScript(Window: TDOMWindow; const Source, Name: UnicodeString; out Value: TTagged): Boolean;
{ tells the page what CaughtException is }
procedure ReportCaught(Realm: TRealm);
procedure ReportError(Realm: TRealm; Error: TTagged);
procedure InitializeScripts;

var
  { it was not caught, and no listener wants to hide it }
  TellError: procedure(Window: TDOMWindow; Error: TTagged; const Text: UnicodeString);

implementation

uses
  v8.bootstrapper, v8.isolate, v8.roots, v8.string_, v8.messages, v8.js_objects, v8.object_, v8.promise, v8.contexts,
  v8.execution, blink.heap, blink.idl, blink.event_loop, blink.reflection, blink.qualified_name, blink.html_elements,
  url.url_util, base.strings.string_view;

type
  { promises that were rejected while nobody waited for them }
  TRejections = class(TGarbageCollected)
  public
    Promises, Values: array of TTagged;
    Realms: array of TRealm;
    { of these the page has been told }
    Told: array of TTagged;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TRejectionTask = class(TTask)
  public
    Promise, Value: TTagged;
    IsHandled: Boolean;
    Realm: TRealm;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  Rejections: TPersistent<TRejections>;

procedure TRejections.Trace(Visitor: TVisitor);
var
  V: TTagged;
  R: TRealm;
begin
  inherited Trace(Visitor);
  for R in Realms do
    Visitor.Trace(R);
  for V in Promises do
    Visitor.TraceValue(V);
  for V in Values do
    Visitor.TraceValue(V);
  for V in Told do
    Visitor.TraceValue(V);
end;

{ --- errors --- }

{ what a message says of something that was thrown }
function TextOfError(Realm: TRealm; Error: TTagged): UnicodeString;
var
  Text: TTagged;

  procedure Make;
  begin
    if IsErrorObject(Error) then
      Text := ErrorToString(Error)
    else
      Text := ToString(Error);
  end;

begin
  { an exception of the DOM has no such method to be called without a script }
  if Unwrap(Error) is TDOMException then
    Exit(TDOMException(Unwrap(Error)).Name + ': ' + TDOMException(Unwrap(Error)).Message);
  if RunInRealm(Realm, Make) then
    Result := ToUnicodeString(Text)
  else
    Result := 'exception';
end;

procedure ReportError(Realm: TRealm; Error: TTagged);
var
  W: TDOMWindow;
  E: TEvent;
  Text, Name: UnicodeString;
  Script: TTagged;
  Position, Stop, Line, Column: LongInt;
begin
  if (Realm = nil) or (WindowOfRealm(Realm).Parts['error'] <> nil) then
    Exit;
  W := WindowOfRealm(Realm);
  Text := 'Uncaught ' + TextOfError(Realm, Error);
  Line := -1;
  Column := -1;
  Name := W.Document.Url;
  if ErrorLocation(Error, Script, Position, Stop) then
  begin
    PositionInScript(Script, Position, Line, Column);
    if IsString(PScript(At(Script)).Name) then
      Name := ToUnicodeString(PScript(At(Script)).Name);
  end;
  if not W.IsShown then
  begin
    if Assigned(TellError) then
      TellError(W, Error, Text);
    Exit;
  end;
  E := TEvent.CreateOf(iErrorEvent, 'error', False, True);
  E.Fields.PutText('message', Text);
  E.Fields.PutText('filename', Name);
  E.Fields.PutNumber('lineno', Line + 1);
  E.Fields.PutNumber('colno', Column + 1);
  E.Fields.PutValue('error', Error);
  { what is thrown while this one is told is not told itself }
  W.Parts['error'] := E;
  if W.DispatchEvent(E) and not W.PassError(E) and Assigned(TellError) then
    TellError(W, Error, Text);
  W.Parts['error'] := nil;
end;

procedure ReportCaught(Realm: TRealm);
begin
  if IsTerminating then
    Exit;
  ReportError(Realm, CaughtException);
end;

procedure TRejectionTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Promise);
  Visitor.TraceValue(Value);
  Visitor.Trace(Realm);
end;

procedure TRejectionTask.Run;
var
  E: TEvent;
  W: TDOMWindow;
begin
  W := WindowOfRealm(Realm);
  if not W.IsShown then
    Exit;
  if IsHandled then
    E := TEvent.CreateOf(iPromiseRejectionEvent, 'rejectionhandled')
  else
    E := TEvent.CreateOf(iPromiseRejectionEvent, 'unhandledrejection', False, True);
  E.Fields.PutValue('promise', Promise);
  E.Fields.PutValue('reason', Value);
  if W.DispatchEvent(E) and not IsHandled and Assigned(TellError) then
    TellError(W, Value, 'Uncaught (in promise) ' + TextOfError(Realm, Value));
  if IsHandled then
    Exit;
  Insert(Promise, Rejections.Obj.Told, Length(Rejections.Obj.Told));
end;

procedure TrackRejection(Promise, Value: TTagged);
var
  I: LongInt;
  T: TRejectionTask;
begin
  if Rejections.Obj = nil then
    Rejections.Obj := TRejections.Create;
  if Value <> TheHoleValue then
  begin
    Insert(Promise, Rejections.Obj.Promises, Length(Rejections.Obj.Promises));
    Insert(Value, Rejections.Obj.Values, Length(Rejections.Obj.Values));
    Insert(CurrentRealm, Rejections.Obj.Realms, Length(Rejections.Obj.Realms));
    Exit;
  end;
  for I := 0 to High(Rejections.Obj.Promises) do
    if Rejections.Obj.Promises[I] = Promise then
    begin
      Delete(Rejections.Obj.Promises, I, 1);
      Delete(Rejections.Obj.Values, I, 1);
      Delete(Rejections.Obj.Realms, I, 1);
      Exit;
    end;
  for I := 0 to High(Rejections.Obj.Told) do
    if Rejections.Obj.Told[I] = Promise then
    begin
      Delete(Rejections.Obj.Told, I, 1);
      T := TRejectionTask.Create;
      T.Promise := Promise;
      T.Value := PromiseResult(Promise);
      T.IsHandled := True;
      T.Realm := CurrentRealm;
      if T.Realm <> nil then
        PostTask(T);
      Exit;
    end;
end;

procedure TellRejections;
var
  I: LongInt;
  T: TRejectionTask;
  R: TRejections;
begin
  R := Rejections.Obj;
  if (R = nil) or (R.Promises = nil) then
    Exit;
  for I := 0 to High(R.Promises) do
  begin
    T := TRejectionTask.Create;
    T.Promise := R.Promises[I];
    T.Value := R.Values[I];
    T.Realm := R.Realms[I];
    if T.Realm <> nil then
      PostTask(T);
  end;
  R.Promises := nil;
  R.Values := nil;
  R.Realms := nil;
end;

{ --- scripts --- }

function RunClassicScript(Window: TDOMWindow; const Source, Name: UnicodeString; out Value: TTagged): Boolean;
var
  Outcome: TTagged;
  Before: TRealm;

  procedure Run;
  begin
    Outcome := RunScript(NewText(Source), NewText(Name));
  end;

begin
  Outcome := UndefinedValue;
  HoldMicrotasks;
  Before := EnterRealm(Window.Realm);
  Result := RunInRealm(Window.Realm, Run);
  LeaveRealm(Before);
  Value := Outcome;
  if not Result then
    ReportCaught(Window.Realm);
  ReleaseMicrotasks;
end;

function RunAddress(Window: TDOMWindow; const Text: UnicodeString; out Answer: UnicodeString): Boolean;
var
  Value: TTagged;
begin
  Answer := '';
  Result := RunClassicScript(Window,
    UTF8Decode(DecodeUrlEscapeSequences(SV(UTF8Encode(Text)), TDecodeUrlMode.kUtf8OrIsomorphic)),
    Window.Document.Url, Value) and
    IsString(Value);
  if Result then
    Answer := ToUnicodeString(Value);
end;

{ --- onclick and the like in the document --- }

{ the page of a body has its onload and the others }
function OwnerOfHandler(Target: TEventTarget; const EventType: UnicodeString): TEventTarget;
const
  kOfWindow: array[0..24] of UnicodeString = ('afterprint', 'beforeprint', 'beforeunload', 'blur', 'error', 'focus',
    'gamepadconnected', 'gamepaddisconnected', 'hashchange', 'languagechange', 'load', 'message', 'messageerror',
    'offline', 'online', 'pagehide', 'pageshow', 'popstate', 'rejectionhandled', 'resize', 'scroll', 'storage',
    'unhandledrejection', 'unload', 'orientationchange');
var
  S: UnicodeString;
begin
  Result := Target;
  if not (Target is TElement) or not (TElement(Target).HTMLTag in [kBodyTag, kFramesetTag]) then
    Exit;
  for S in kOfWindow do
    if S = EventType then
      Exit(TElement(Target).GetDocument.Window);
end;

{ one attribute of this interface }
function IsHandlerOf(Interface_: LongInt; const Name: AnsiString): Boolean;
var
  I: LongInt;
  M: PIdlMember;
begin
  for I := kIdlInterfaces[Interface_].First to kIdlInterfaces[Interface_].First + kIdlInterfaces[Interface_].Count - 1
    do
  begin
    M := @kIdlMembers[I];
    if (TIdlMemberKind(M.Kind) = TIdlMemberKind.kAttribute) and
      (kIdlTypes[M.First].Flags and kIdlEventHandler <> 0) and (Name = M.Name) then
      Exit(True);
  end;
  Result := False;
end;

{ all that an element or a window may have }
function IsHandlerName(const EventType: UnicodeString; Element: TElement): Boolean;
var
  Name: AnsiString;
  I: LongInt;
begin
  Name := 'on' + AnsiString(EventType);
  I := Element.IdlInterface;
  while I >= 0 do
  begin
    if IsHandlerOf(I, Name) then
      Exit(True);
    I := kIdlInterfaces[I].Parent;
  end;
  Result := False;
end;

procedure HandlerChanged(Element: TElement; const EventType, Value: UnicodeString; IsNull: Boolean);
var
  Target: TEventTarget;
begin
  if (Element.GetDocument.Realm = nil) or not IsHandlerName(EventType, Element) then
    Exit;
  Target := OwnerOfHandler(Element, EventType);
  if Target = nil then
    Exit;
  if IsNull then
    Target.SetAttributeListener(EventType, 0)
  else
    Target.SetLazyListener(EventType, Value);
end;

function CompileText(Target: TEventTarget; Listener: TEventListener): TTagged;
var
  Realm: TRealm;
  Outcome: TTagged;
  Element: TElement;
  Document: TDocument;
  Form: TElement;

  procedure Run;
  var
    Parameters, Source, Head, Tail: UnicodeString;
    F: TTagged;
    Args: array[0..2] of TTagged;
    Count: LongInt;
  begin
    Parameters := 'event';
    if Target.IsWindow and (Listener.EventType = 'error') then
      Parameters := 'event, source, lineno, colno, error';
    { it has to be a function by itself, or it could end this one and go on }
    Construct(Native(TNativeSlot.sFunctionFunction), [NewText(Parameters), NewText(Listener.Source)]);
    Head := '';
    Tail := '';
    Count := 0;
    if Element <> nil then
    begin
      Head := 'with(arguments[0]){';
      Tail := '}';
      Args[0] := Realm.Wrap(Document);
      Count := 1;
      if Form <> nil then
      begin
        Head := Head + 'with(arguments[1]){';
        Tail := Tail + '}';
        Args[1] := Realm.Wrap(Form);
        Count := 2;
      end;
      Args[Count] := Realm.Wrap(Element);
      Inc(Count);
      if Form <> nil then
        Head := Head + 'with(arguments[2]){'
      else
        Head := Head + 'with(arguments[1]){';
      Tail := Tail + '}';
    end;
    Source := '(function(){' + Head + 'return function on' + Listener.EventType + '(' + Parameters + ') {'#10 +
      Listener.Source + #10'}' + Tail + '})';
    F := RunScript(NewText(Source), NewText(Document.Url));
    if Count = 0 then
      Outcome := Call(F, UndefinedValue)
    else if Count = 2 then
      Outcome := Call(F, UndefinedValue, Args[0], Args[1])
    else
      Outcome := Call(F, UndefinedValue, Args[0], Args[1], Args[2]);
  end;

begin
  Result := NullValue;
  Form := nil;
  Element := nil;
  if Target is TElement then
  begin
    Element := TElement(Target);
    Document := Element.GetDocument;
    if Element is THTMLFormAssociatedElement then
      Form := THTMLFormAssociatedElement(Element).Form;
  end
  else
    Document := TDOMWindow(Target).Document;
  Realm := Document.Realm;
  if Realm = nil then
    Exit;
  Outcome := NullValue;
  if RunInRealm(Realm, Run) then
    Exit(Outcome);
  ReportCaught(Realm);
end;

procedure InitializeScripts;
begin
  ReportException := ReportCaught;
  RejectionTracker := TrackRejection;
  AfterMicrotasks := TellRejections;
  AfterTask := CheckpointIfIdle;
  RunScriptUrl := RunAddress;
  HandlerOwner := OwnerOfHandler;
  HandlerAttributeChanged := HandlerChanged;
  CompileAttribute := CompileText;
end;

end.
