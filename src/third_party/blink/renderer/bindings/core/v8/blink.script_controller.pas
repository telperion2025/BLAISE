{ blink.script_controller - runs the scripts of a page, and tells it what they throw. After Chromium 150's
  third_party/blink/renderer/bindings/core/v8/script_controller.*, v8_script_runner.*, v8_initializer.*,
  js_event_handler_for_content_attribute.*, rejected_promises.* and core/execution_context/execution_context.*.
  Copyright 2008-2011 Google Inc., Apple Inc., 2014 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: scripts are compiled at once, and nothing is kept of that for the next time. }
unit blink.script_controller;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.local_frame;

{ Runs a script that is no module, in the global scope of the page. False if it threw something, which the page has been
  told then. Name is the address that errors in it have. }
function RunClassicScript(Window: TDOMWindow; const Source, Name: UnicodeString; out Value: TTagged): Boolean;
{ tells the page what CaughtException is }
procedure ReportCaught(Realm: TRealm);
{ Fires the event error at the window, and if nobody cancels it, the error goes to the console. }
procedure ReportError(Realm: TRealm; Error: TTagged);
{ Puts the functions of this unit in the places from which the engine and the document call them. }
procedure InitializeScripts;

var
  { it was not caught, and no listener wants to hide it }
  TellError: procedure(Window: TDOMWindow; Error: TTagged; const Text: UnicodeString);

implementation

uses
  v8.bootstrapper, v8.isolate, v8.roots, v8.string_, v8.messages, v8.js_objects, v8.object_, v8.promise, v8.contexts,
  v8.execution, v8.heap, blink.heap, blink.idl, blink.event_loop, blink.reflection, blink.qualified_name,
    blink.html_elements,
  url.url_util, base.strings.string_view;

type
  { A promise that is rejected without anybody waiting for it is an error, but somebody may still come before the script
    ends. So these are only collected until then. }
  TRejections = class(TGarbageCollected)
  public
    Promises, Values: array of TTagged;
    Realms: array of TRealm;
    { Of these the page has been told. The list alone does not keep them alive: see ForgetTold. }
    Told: array of TTagged;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { Tells the page of one such promise, or that somebody has come for it after all. }
  TRejectionTask = class(TTask)
  public
    Promise, Value: TTagged;
    { Somebody waits for it now, after the page has been told. }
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
end;

{ Called after every search for unused values. If nobody has such a promise any more, nobody can come for it either, and
  with it would stay the whole page that it is from. }
procedure ForgetTold;
var
  I, Count: LongInt;
begin
  if Rejections.Obj = nil then
    Exit;
  Count := 0;
  for I := 0 to High(Rejections.Obj.Told) do
    if IsMarked(Rejections.Obj.Told[I]) then
    begin
      Rejections.Obj.Told[Count] := Rejections.Obj.Told[I];
      Inc(Count);
    end;
  SetLength(Rejections.Obj.Told, Count);
end;

{ --- errors --- }

{ what a message says of something that was thrown }
function TextOfError(Realm: TRealm; Error: TTagged): UnicodeString;
var
  Text: TTagged;

  { Reading its text may call a script, which may throw in its turn. }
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

{ An error that no script has caught. }
procedure ReportError(Realm: TRealm; Error: TTagged);
var
  W: TDOMWindow;
  E: TEvent;
  Text, Name: UnicodeString;
  Script: TTagged;
  Position, Stop, Line, Column: LongInt;
begin
  { While the page is being told of one error, a second one is not told, or it could go on without end. }
  if (Realm = nil) or (WindowOfRealm(Realm).Parts['error'] <> nil) then
    Exit;
  W := WindowOfRealm(Realm);
  Text := 'Uncaught ' + TextOfError(Realm, Error);
  { Where it happened: that of the script if it is known, otherwise only the address of the page. }
  Line := -1;
  Column := -1;
  Name := W.Document.Url;
  if ErrorLocation(Error, Script, Position, Stop) then
  begin
    PositionInScript(Script, Position, Line, Column);
    if IsString(PScript(At(Script)).Name) then
      Name := ToUnicodeString(PScript(At(Script)).Name);
  end;
  { A page that is gone gets no events. }
  if not W.IsShown then
  begin
    if Assigned(TellError) then
      TellError(W, Error, Text);
    Exit;
  end;
  { People count lines and columns from 1. }
  E := TEvent.CreateOf(iErrorEvent, 'error', False, True);
  E.Fields.PutText('message', Text);
  E.Fields.PutText('filename', Name);
  E.Fields.PutNumber('lineno', Line + 1);
  E.Fields.PutNumber('colno', Column + 1);
  E.Fields.PutValue('error', Error);
  { what is thrown while this one is told is not told itself }
  W.Parts['error'] := E;
  { No listener has canceled it, and there is nobody else to pass it to, as a worker has. }
  if W.DispatchEvent(E) and not W.PassError(E) and Assigned(TellError) then
    TellError(W, Error, Text);
  W.Parts['error'] := nil;
end;

{ A script that was stopped from outside has not made an error. }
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

{ Fires unhandledrejection or rejectionhandled. }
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
  { If somebody comes for it later, the page is told that, too. }
  Insert(Promise, Rejections.Obj.Told, Length(Rejections.Obj.Told));
end;

{ The engine calls this when a promise is rejected that nobody waits for, and again with the hole as the value when
  somebody comes for one of those. }
procedure TrackRejection(Promise, Value: TTagged);
var
  I: LongInt;
  T: TRejectionTask;
begin
  if Rejections.Obj = nil then
  begin
    Rejections.Obj := TRejections.Create;
    AddWeakCallback(ForgetTold);
  end;
  if Value <> TheHoleValue then
  begin
    Insert(Promise, Rejections.Obj.Promises, Length(Rejections.Obj.Promises));
    Insert(Value, Rejections.Obj.Values, Length(Rejections.Obj.Values));
    Insert(CurrentRealm, Rejections.Obj.Realms, Length(Rejections.Obj.Realms));
    Exit;
  end;
  { Somebody has come in time: it is forgotten. }
  for I := 0 to High(Rejections.Obj.Promises) do
    if Rejections.Obj.Promises[I] = Promise then
    begin
      Delete(Rejections.Obj.Promises, I, 1);
      Delete(Rejections.Obj.Values, I, 1);
      Delete(Rejections.Obj.Realms, I, 1);
      Exit;
    end;
  { Somebody has come too late: the page gets to know. }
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

{ The script and all that belonged to it has ended. What is still in the list now is told. }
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

{ Promises that are settled by the script go on only when it has ended, so they are held back until here. }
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
  { The page whose script this is counts as the one that everything comes from. }
  Before := EnterRealm(Window.Realm);
  Result := RunInRealm(Window.Realm, Run);
  LeaveRealm(Before);
  Value := Outcome;
  if not Result then
    ReportCaught(Window.Realm);
  ReleaseMicrotasks;
end;

{ An address that begins with javascript: the script is in the address. If it gives a text, that is the new page. }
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

{ The page of a body has its onload and the others: <body onload> means the window, not the element. }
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

{ Has this interface a property of this name that takes a listener? }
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

{ The same with all those that the interface is derived from. An attribute such as onfoo is nothing but a text. }
function IsHandlerName(const EventType: UnicodeString; Element: TElement): Boolean;
var
  Name: AnsiString;
  I: LongInt;
begin
  Name := 'on' + AnsiString(EventType);
  I := Element.IdlInterface;
  { From the interface of the element up to the first one. }
  while I >= 0 do
  begin
    if IsHandlerOf(I, Name) then
      Exit(True);
    I := kIdlInterfaces[I].Parent;
  end;
  Result := False;
end;

{ An attribute such as onclick was set or taken away. Its text is compiled only when the event comes, as most never do.
  }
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

{ Makes a function of the text of such an attribute. Within it names are looked for in the element, in its form and in
  the document before the global ones, so the function is made within a with for each of them. }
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
    { Only onerror of a window gets more than the event. }
    Parameters := 'event';
    if Target.IsWindow and (Listener.EventType = 'error') then
      Parameters := 'event, source, lineno, colno, error';
    { The text has to be the inside of a function by itself. A text with a brace too many could end the function made
      below and go on behind it, so it is tried alone first. That throws if there is something wrong. }
    Construct(Native(TNativeSlot.sFunctionFunction), [NewText(Parameters), NewText(Listener.Source)]);
    Head := '';
    Tail := '';
    Count := 0;
    { Document, form and element, from the outside to the inside. }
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
    { The function has the name of the attribute, and the text stands on lines of its own, so that a comment at its end
      does no harm. }
    Source := '(function(){' + Head + 'return function on' + Listener.EventType + '(' + Parameters + ') {'#10 +
      Listener.Source + #10'}' + Tail + '})';
    F := RunScript(NewText(Source), NewText(Document.Url));
    { Calling the outer function gives the inner one. }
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
  { Finds what is around the text. }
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
  { If it cannot be compiled, the page gets an error, and there is no listener. }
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
