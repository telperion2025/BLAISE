{ blink.html_dialogs - what opens and closes: dialogs, popovers and details, the buttons that command them, and what a
  key for closing would close. After Chromium 150's core/html/: html_dialog_element.*, html_details_element.*,
  html_summary_element.*, the popovers of html_element.*, popover_data.h, closewatcher/close_watcher.* and the buttons
    of
  forms/html_form_control_element.*. Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2000 Simon Hausmann, 2003-2011
  Apple Inc., 2010-2012 Nokia Corporation, Google Inc. and The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here: what is on top goes from there at once, without waiting for its transitions. }
unit blink.html_dialogs;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.script_wrappable, blink.event, blink.event_loop, blink.qualified_name, blink.atomic_string,
  blink.dom, blink.html_elements, blink.local_frame, blink.v8_binding;

type
  { Something that can be closed with the key Esc, or on a phone with the button to go back: a dialog, a popover, or
    whatever a script has made one for. They stand in a stack, and the key closes the topmost. }
  TCloseWatcher = class(TEventTarget)
  private
    FIsAsking: Boolean;
    procedure SignalAborts(Signal: TAbortSignal);
  public
    Window: TDOMWindow;
    { the dialog or popover that it is for, or nil if a script made it }
    Owner: TElement;
    IsClosed, IsEnabled: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { False if a script does not want it }
    function RequestClose(MayCancel: Boolean): Boolean;
    procedure Close;
    procedure Destroy_;
  end;

  { of a page: what lies above all others }
  TTopLayer = class(TScriptWrappable)
  public
    { the last one is the topmost }
    Elements: array of TElement;
    Autos, Hints: TNodes;
    { what one press of the key closes }
    Groups: array of array of TCloseWatcher;
    { how many groups there may be }
    Allowed: LongInt;
    { all dialogs that are open, the last one last, also those that are not on top }
    Dialogs: array of TElement;
    { where the pointer went down: in which dialog and popover, or nil }
    PressedDialog, PressedPopover: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { <dialog>. It can be opened beside the rest of the page (show), or above it so that everything else waits
    (showModal). }
  THTMLDialogElement = class(THTMLElement)
  private
    FIsClosing: Boolean;
    FPending: TTask;
    FBefore: TElement;
    FWatcher: TCloseWatcher;
    FWanted: UnicodeString;
    FHasWanted: Boolean;
    FSource: TElement;
    function TellToggle(IsOpening: Boolean; Source: TElement; AsModal: Boolean = False): Boolean;
    procedure TakeFocus;
    procedure Watch;
    procedure Unwatch;
    procedure SetWatcherState;
  protected
    procedure DidInsertSubtree; override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    ReturnValue: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    function IsOpen: Boolean;
    { any, closerequest or none }
    function ClosedBy: UnicodeString;
    procedure Close(HasValue: Boolean; const Value: UnicodeString; Source: TElement);
    procedure RequestClose(HasValue: Boolean; const Value: UnicodeString; Source: TElement);
  end;

  { <details>: a line that one can click, and what that shows and hides. Of several with the same name only one is open.
    }
  THTMLDetailsElement = class(THTMLElement)
  private
    FPending: TTask;
    FIsOpen, FIsClosingOthers: Boolean;
    procedure CloseIfAnotherIsOpen;
  protected
    procedure DidInsertSubtree; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    procedure Trace(Visitor: TVisitor); override;
  end;

  { <summary>, the line of details that one clicks. }
  THTMLSummaryElement = class(THTMLElement)
  public
    function HasActivationBehavior: Boolean; override;
    procedure Activate(Event: TEvent); override;
  end;

{ nil if the page has none yet and IsMade is False }
function TopLayerOf(Window: TDOMWindow; IsMade: Boolean = False): TTopLayer;
{ which one everything else has to wait for }
function ActiveModalDialog(Document: TDocument): TElement;
{ somebody wants to close what is on top, as with the key Esc. False if there was nothing }
function CloseTopmost(Window: TDOMWindow): Boolean;
{ after a key or a click of somebody }
procedure NoteUserAction(Window: TDOMWindow);
{ a click there closes the popovers and dialogs that do not want one outside }
procedure LightDismiss(Target: TNode; X, Y: Double);
{ the pointer went down there }
procedure RememberPress(Target: TNode; X, Y: Double);
procedure RegisterDialogs;

implementation

uses
  gfx.geometry, blink.string_functions, blink.dom_window, blink.element_geometry, blink.focus_controller,
  blink.form_controls, blink.form_data,
  blink.form_state, blink.idl, blink.reflection, v8.objects;

type
  TPopoverKind = (kNoPopover, kAuto, kHint, kManual);

  { What an element needs to remember once it was used as a popover. }
  TPopover = class(TScriptWrappable)
  public
    Kind: TPopoverKind;
    IsHiding: Boolean;
    Invoker, FocusedBefore: TElement;
    Pending: TTask;
    Watcher: TCloseWatcher;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { the event toggle, which a newer one takes the place of }
  TToggleTask = class(TTask)
  public
    Element: TElement;
    Event: TEvent;
    OldState: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

const
  kStates: array[Boolean] of UnicodeString = ('closed', 'open');

function Attr(E: TElement; Name: THTMLAttr): UnicodeString; inline;
begin
  Result := E.GetAttribute(TQualifiedName(Name));
end;

function HasAttr(E: TElement; Name: THTMLAttr): Boolean; inline;
begin
  Result := E.HasAttribute(TQualifiedName(Name));
end;

procedure TToggleTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(Event);
end;

{ The event toggle comes later than the change, and only once if there were several changes in between. }
procedure TToggleTask.Run;
begin
  Element.DispatchEvent(Event);
end;

procedure TPopover.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Invoker);
  Visitor.Trace(FocusedBefore);
  Visitor.Trace(Pending);
  Visitor.Trace(Watcher);
end;

{ One of the events beforetoggle and toggle. }
function ToggleEvent(const EventType: UnicodeString; const OldState, NewState: UnicodeString; IsCancelable: Boolean;
  Source: TElement): TEvent;
begin
  Result := TEvent.CreateOf(iToggleEvent, EventType, False, IsCancelable);
  Result.IsTrusted := True;
  Result.Fields.PutText('oldState', OldState);
  Result.Fields.PutText('newState', NewState);
  Result.Fields.PutObj('source', Source);
end;

{ If the last event has not been sent yet, the new one takes its place and also tells the state from before that one. }
function PostToggle(Element: TElement; Pending: TTask; IsOpen: Boolean; Source: TElement): TTask;
var
  T: TToggleTask;
begin
  T := TToggleTask.Create;
  T.Element := Element;
  T.OldState := kStates[not IsOpen];
  if (Pending <> nil) and Pending.IsPosted then
  begin
    T.OldState := TToggleTask(Pending).OldState;
    Pending.Cancel;
  end;
  T.Event := ToggleEvent('toggle', T.OldState, kStates[IsOpen], False, Source);
  PostTask(T);
  Result := T;
end;

{ --- what is on top --- }

procedure TTopLayer.Trace(Visitor: TVisitor);
var
  N: TNode;
  E: TElement;
  I: LongInt;
  W: TCloseWatcher;
begin
  inherited Trace(Visitor);
  for E in Elements do
    Visitor.Trace(E);
  for E in Dialogs do
    Visitor.Trace(E);
  Visitor.Trace(PressedDialog);
  Visitor.Trace(PressedPopover);
  for N in Autos do
    Visitor.Trace(N);
  for N in Hints do
    Visitor.Trace(N);
  for I := 0 to High(Groups) do
    for W in Groups[I] do
      Visitor.Trace(W);
end;

function TopLayerOf(Window: TDOMWindow; IsMade: Boolean): TTopLayer;
begin
  if Window = nil then
    Exit(nil);
  Result := TTopLayer(Window.Parts['top layer']);
  if (Result <> nil) or not IsMade then
    Exit;
  Result := TTopLayer.Create;
  Result.Allowed := 1;
  Window.Parts['top layer'] := Result;
end;

{ Takes an element out of the list of those that are painted above everything. }
procedure TakeFromTop(Element: TElement);
var
  L: TTopLayer;
  I: LongInt;
begin
  L := TopLayerOf(WindowOf(Element));
  if L = nil then
    Exit;
  for I := High(L.Elements) downto 0 do
    if L.Elements[I] = Element then
      Delete(L.Elements, I, 1);
  Element.NoteChange;
end;

{ An element that is there already moves to the end, and so above all others. }
procedure PutOnTop(Element: TElement);
var
  L: TTopLayer;
begin
  TakeFromTop(Element);
  L := TopLayerOf(WindowOf(Element), True);
  Insert(Element, L.Elements, Length(L.Elements));
  Element.NoteChange;
end;

function ActiveModalDialog(Document: TDocument): TElement;
var
  L: TTopLayer;
  I: LongInt;
begin
  Result := nil;
  L := TopLayerOf(WindowOf(Document));
  if L = nil then
    Exit;
  for I := High(L.Elements) downto 0 do
    if L.Elements[I].IsModal then
      Exit(L.Elements[I]);
end;

{ --- TCloseWatcher --- }

procedure TCloseWatcher.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Owner);
end;

function TCloseWatcher.IdlInterface: LongInt;
begin
  Result := iCloseWatcher;
end;

{ A page that opens one thing after the other without anybody doing something could catch the user with things to close.
  So all that is opened without an action goes into one group, which a single press closes. Each action allows one group
  more. }
function NewWatcher(Window: TDOMWindow; Owner: TElement): TCloseWatcher;
var
  L: TTopLayer;
begin
  Result := TCloseWatcher.Create;
  Result.Window := Window;
  Result.Owner := Owner;
  Result.IsEnabled := True;
  L := TopLayerOf(Window, True);
  if Length(L.Groups) < L.Allowed then
    SetLength(L.Groups, Length(L.Groups) + 1);
  Insert(Result, L.Groups[High(L.Groups)], Length(L.Groups[High(L.Groups)]));
end;

{ Takes it out of its group, and the group away if it is empty. }
procedure TCloseWatcher.Destroy_;
var
  L: TTopLayer;
  I, J: LongInt;
begin
  if IsClosed then
    Exit;
  IsClosed := True;
  L := TopLayerOf(Window);
  if L = nil then
    Exit;
  for I := High(L.Groups) downto 0 do
  begin
    for J := High(L.Groups[I]) downto 0 do
      if L.Groups[I][J] = Self then
        Delete(L.Groups[I], J, 1);
    if L.Groups[I] = nil then
      Delete(L.Groups, I, 1);
  end;
end;

{ For the signal that a script can give when it makes one. }
procedure TCloseWatcher.SignalAborts(Signal: TAbortSignal);
begin
  Destroy_;
end;

{ Closes without asking. For a dialog, what was asked for in RequestClose becomes its value. }
procedure TCloseWatcher.Close;
begin
  if IsClosed or not IsEnabled or not Window.IsShown then
    Exit;
  Destroy_;
  if Owner = nil then
    Fire('close')
  else if Owner is THTMLDialogElement then
  begin
    THTMLDialogElement(Owner).Close(THTMLDialogElement(Owner).FHasWanted, THTMLDialogElement(Owner).FWanted,
      THTMLDialogElement(Owner).FSource);
    THTMLDialogElement(Owner).FSource := nil;
  end;
end;

{ Asks with the event cancel first, and only closes if nobody objects. FIsAsking guards against a listener that asks
  again. }
function TCloseWatcher.RequestClose(MayCancel: Boolean): Boolean;
var
  IsWanted: Boolean;
begin
  if IsClosed or FIsAsking or not IsEnabled or not Window.IsShown then
    Exit(True);
  FIsAsking := True;
  if Owner = nil then
    IsWanted := Fire('cancel', False, MayCancel)
  else if Owner is THTMLDialogElement then
    IsWanted := Owner.Fire('cancel', False, MayCancel)
  else
    IsWanted := True;
  FIsAsking := False;
  if not IsWanted then
    Exit(False);
  Close;
  Result := True;
end;

{ An action allows one more group, but not more than one more than there are. }
procedure NoteUserAction(Window: TDOMWindow);
var
  L: TTopLayer;
begin
  Activate(Window);
  L := TopLayerOf(Window);
  if (L <> nil) and (L.Allowed = Length(L.Groups)) then
    Inc(L.Allowed);
end;

{ --- popovers --- }

{ Without a value it is "auto"; a value that nobody knows counts as "manual". }
function KindOfAttribute(E: TElement): TPopoverKind;
var
  S: UnicodeString;
begin
  if not E.IsHTMLElement or not HasAttr(E, kPopoverAttr) then
    Exit(kNoPopover);
  S := Attr(E, kPopoverAttr);
  if (S = '') or EqualIgnoringAsciiCase(S, 'auto') then
    Result := kAuto
  else if EqualIgnoringAsciiCase(S, 'hint') then
    Result := kHint
  else
    Result := kManual;
end;

{ Makes the record at the first use. }
function PopoverOf(E: TElement): TPopover;
begin
  Result := TPopover(E.Parts['popover']);
  if Result <> nil then
    Exit;
  Result := TPopover.Create;
  E.Parts['popover'] := Result;
end;

{ while it is shown it stays what it was }
function KindOf(E: TElement): TPopoverKind;
begin
  if E.IsPopoverShown then
    Result := PopoverOf(E).Kind
  else
    Result := KindOfAttribute(E);
end;

type
  TPopoverAction = (kShow, kHide, kToggle);
  TWaiting = (kWithEvents, kNoEvents);

{ May the element be shown or hidden now? If not, and if a script has asked for it, the reason is thrown. Some of the
  cases give no error: showing what is shown already is just nothing to do. }
function IsReady(E: TElement; Action: TPopoverAction; C: TCall; IsAfterEvent: Boolean = False;
  Expected: TDocument = nil): Boolean;

  { A listener of beforetoggle may have changed things in between. Then the message says so. }
  procedure Complain(Code: TDOMExceptionCode; Text: UnicodeString);
  begin
    if C = nil then
      Exit;
    if IsAfterEvent then
      Text := Text + ' This might have been the result of the "beforetoggle" event handler changing the state of ' +
        'this popover.';
    C.Throw(Code, Text);
  end;

begin
  Result := False;
  if KindOf(E) = kNoPopover then
    Complain(TDOMExceptionCode.kNotSupportedError, 'Not supported on elements that are not popovers.')
  else if WindowOf(E) = nil then
    Complain(TDOMExceptionCode.kInvalidStateError, 'Invalid for popovers within documents that are not fully active.')
  else if (Action = kShow) and E.IsPopoverShown or (Action = kHide) and not E.IsPopoverShown then
    Exit
  else if not E.IsConnected then
    Complain(TDOMExceptionCode.kInvalidStateError, 'Invalid on disconnected popover elements.')
  else if (Expected <> nil) and (E.GetDocument <> Expected) then
    Complain(TDOMExceptionCode.kInvalidStateError, 'Invalid when the document changes while showing or hiding a ' +
      'popover element.')
  else if (Action = kShow) and E.IsModal then
    Complain(TDOMExceptionCode.kInvalidStateError, 'The dialog is already open as a dialog, and therefore cannot be ' +
      'opened as a popover.')
  else
    Result := True;
end;

{ The place of a node in a stack, or -1. }
function IndexIn(const Stack: TNodes; Node: TNode): LongInt;
begin
  for Result := 0 to High(Stack) do
    if Stack[Result] = Node then
      Exit;
  Result := -1;
end;

{ The way up as it is shown: through slots and shadow roots. }
function FlatParent(Node: TNode): TNode;
begin
  if (Node is TElement) and (TElement(Node).AssignedSlot <> nil) then
    Result := TElement(Node).AssignedSlot
  else
    Result := Node.ParentOrShadowHost;
end;

procedure HidePopover(E: TElement; Source: TElement; RestoresFocus: Boolean; Waiting: TWaiting; C: TCall); forward;

{ Closes from the top until the stack is empty. }
procedure CloseStack(L: TTopLayer; IsHints: Boolean; RestoresFocus: Boolean; Waiting: TWaiting);
begin
  if IsHints then
    while L.Hints <> nil do
      HidePopover(TElement(L.Hints[High(L.Hints)]), nil, RestoresFocus, Waiting, nil)
  else
    while L.Autos <> nil do
      HidePopover(TElement(L.Autos[High(L.Autos)]), nil, RestoresFocus, Waiting, nil);
end;

{ Closes everything above Last, so that Last is the topmost. Hints lie above all others and go first. }
procedure HideUntil(L: TTopLayer; Last: TElement; RestoresFocus: Boolean; Waiting: TWaiting);

  { the one above Last }
  function NextAbove(const Stack: TNodes): TElement;
  var
    I: LongInt;
  begin
    I := IndexIn(Stack, Last);
    if (I < 0) or (I = High(Stack)) then
      Result := nil
    else
      Result := TElement(Stack[I + 1]);
  end;

  { A listener can open new popovers while the old ones are closed. Then it goes round again, but without events, so
    that this has an end. }
  procedure HideAbove(var Stack: TNodes);
  var
    E: TElement;
    IsAgain: Boolean;
  begin
    repeat
      E := NextAbove(Stack);
      if E = nil then
        Exit;
      while E.IsPopoverShown and (Stack <> nil) do
        HidePopover(TElement(Stack[High(Stack)]), nil, RestoresFocus, Waiting, nil);
      IsAgain := (IndexIn(Stack, Last) >= 0) and (Stack[High(Stack)] <> Last);
      if IsAgain then
        Waiting := kNoEvents;
    until not IsAgain;
  end;

begin
  if (Last <> nil) and not Last.IsPopoverShown then
    Exit;
  if Last = nil then
  begin
    CloseStack(L, True, RestoresFocus, Waiting);
    CloseStack(L, False, RestoresFocus, Waiting);
  end
  else if IndexIn(L.Hints, Last) >= 0 then
    HideAbove(L.Hints)
  else
  begin
    CloseStack(L, True, RestoresFocus, Waiting);
    if IndexIn(L.Autos, Last) >= 0 then
      HideAbove(L.Autos);
  end;
end;

{ Hides a popover: first those above it, then the event beforetoggle, and then it goes from the top, and the focus back
  to where it was. After everything that runs a script IsReady has to look again. }
procedure HidePopover(E: TElement; Source: TElement; RestoresFocus: Boolean; Waiting: TWaiting; C: TCall);
var
  P: TPopover;
  L: TTopLayer;
  D: TDocument;
  WasHiding: Boolean;
  Before: TElement;
  I: LongInt;

  procedure Work;
  var
    IsInStack: Boolean;

    function IsTopmost: Boolean;
    begin
      Result := (L.Autos <> nil) and (L.Autos[High(L.Autos)] = E) or (L.Hints <> nil) and
        (L.Hints[High(L.Hints)] = E);
    end;

  begin
    IsInStack := P.Kind in [kAuto, kHint];
    if IsInStack then
    begin
      HideUntil(L, E, RestoresFocus, Waiting);
      if not IsReady(E, kHide, C, True, D) then
        Exit;
    end;
    if Waiting = kWithEvents then
    begin
      E.DispatchEvent(ToggleEvent('beforetoggle', 'open', 'closed', False, Source));
      if IsInStack and not IsTopmost then
        HideUntil(L, E, RestoresFocus, kNoEvents);
      if not IsReady(E, kHide, C, True, D) then
        Exit;
      P.Pending := PostToggle(E, P.Pending, False, Source);
    end;
    TakeFromTop(E);
    I := IndexIn(L.Hints, E);
    if I >= 0 then
      Delete(L.Hints, I, 1);
    I := IndexIn(L.Autos, E);
    if I >= 0 then
      Delete(L.Autos, I, 1);
    P.Invoker := nil;
    E.IsPopoverShown := False;
    Before := P.FocusedBefore;
    P.FocusedBefore := nil;
    if (Before <> nil) and RestoresFocus and (D.FocusedElement <> nil) and E.ShadowIncludes(D.FocusedElement) then
      Focus(Before, TFocusKind.kScript, False);
    if P.Watcher <> nil then
      P.Watcher.Destroy_;
    P.Watcher := nil;
  end;

begin
  if not IsReady(E, kHide, C, True) then
    Exit;
  P := PopoverOf(E);
  D := E.GetDocument;
  L := TopLayerOf(WindowOf(E), True);
  { Called from a listener of itself: no more events, or it would never end. }
  WasHiding := P.IsHiding;
  if WasHiding then
    Waiting := kNoEvents;
  P.IsHiding := True;
  Work;
  P.IsHiding := WasHiding;
end;

function TargetPopover(Button: TElement): TElement; forward;
function CommandTarget(Button: TElement): TElement; forward;

{ the open popover that E is in, or nil }
function NearestOpen(Node: TNode): TElement;
begin
  while Node <> nil do
  begin
    if (Node is TElement) and TElement(Node).IsPopoverShown and (KindOf(TElement(Node)) <> kManual) then
      Exit(TElement(Node));
    Node := FlatParent(Node);
  end;
  Result := nil;
end;

{ Popovers can be nested in two ways: in the page, or by being opened by a button in another one. Whichever of these is
  higher in the stack may stay open when New is shown. }
function TopmostAncestor(New: TElement; const Stack: TNodes; Source: TElement; IsPopover: Boolean): TElement;
var
  Best: LongInt;

  procedure Check(Node: TNode);
  var
    E: TElement;
    I: LongInt;
  begin
    repeat
      E := NearestOpen(Node);
      if E = nil then
        Exit;
      I := IndexIn(Stack, E);
      if I < 0 then
        Exit;
      if not IsPopover or (KindOf(New) = kHint) or (KindOf(E) = kAuto) then
        Break;
      Node := FlatParent(E);
    until False;
    if I > Best then
      Best := I;
  end;

begin
  Best := -1;
  Check(FlatParent(New));
  Check(Source);
  if Best < 0 then
    Result := nil
  else
    Result := TElement(Stack[Best]);
end;

{ the first in it with autofocus }
function AutofocusIn(E: TElement): TElement;
begin
  if HasAttr(E, kAutofocusAttr) and IsFocusable(E) then
    Exit(E);
  Result := NextElement(E, E);
  while (Result <> nil) and not (HasAttr(Result, kAutofocusAttr) and IsFocusable(Result)) do
    Result := NextElement(Result, E);
end;

{ Shows a popover. One that is "auto" closes all others except those that it belongs to; one that is a "hint" leaves the
  others alone if it can. }
procedure ShowPopover(E, Source: TElement; C: TCall);
var
  P: TPopover;
  L: TTopLayer;
  D: TDocument;
  WasHiding, IsInHints, RestoresFocus: Boolean;
  Waiting: TWaiting;
  Event: TEvent;
  Kind: TPopoverKind;
  Ancestor, Before, Control: TElement;

  { Closing the others has run scripts. Is everything still as it was? }
  function IsStillGood: Boolean;
  begin
    Result := False;
    if KindOfAttribute(E) <> Kind then
    begin
      if C <> nil then
        C.Throw(TDOMExceptionCode.kInvalidStateError,
          'The value of the popover attribute was changed while hiding other popovers.');
    end
    else
      Result := IsReady(E, kShow, C, True, D);
  end;

  procedure Work;
  begin
    Event := ToggleEvent('beforetoggle', 'closed', 'open', True, Source);
    E.DispatchEvent(Event);
    if Event.IsCanceled or not IsReady(E, kShow, C, True, D) then
      Exit;
    RestoresFocus := False;
    Kind := KindOfAttribute(E);
    { "manual" ones do not take part in this: they close nothing and nothing closes them. }
    if Kind in [kAuto, kHint] then
    begin
      IsInHints := False;
      Ancestor := nil;
      if Kind = kHint then
        Ancestor := TopmostAncestor(E, L.Hints, Source, True);
      if Ancestor <> nil then
      begin
        HideUntil(L, Ancestor, False, Waiting);
        IsInHints := True;
      end
      else
      begin
        CloseStack(L, True, False, Waiting);
        if not IsStillGood then
          Exit;
        Ancestor := TopmostAncestor(E, L.Autos, Source, True);
        if (Kind = kAuto) or (Ancestor <> nil) then
          HideUntil(L, Ancestor, False, Waiting)
        else
          IsInHints := True;
      end;
      if not IsStillGood then
        Exit;
      RestoresFocus := (L.Autos = nil) and (L.Hints = nil);
      if IsInHints then
        Insert(E, L.Hints, Length(L.Hints))
      else
        Insert(E, L.Autos, Length(L.Autos));
      P.Watcher := NewWatcher(WindowOf(E), E);
    end;
    { Now it gets shown. The focus goes to what has autofocus in it, if there is something. }
    P.FocusedBefore := nil;
    Before := D.FocusedElement;
    PutOnTop(E);
    P.Kind := Kind;
    E.IsPopoverShown := True;
    P.Invoker := Source;
    if E is THTMLDialogElement then
      THTMLDialogElement(E).TakeFocus
    else
    begin
      Control := AutofocusIn(E);
      if Control <> nil then
      begin
        Focus(Control);
        FinishAutofocus(Control.GetDocument);
      end;
    end;
    if RestoresFocus and E.IsPopoverShown then
      P.FocusedBefore := Before;
    P.Pending := PostToggle(E, P.Pending, True, Source);
  end;

begin
  if not IsReady(E, kShow, C) then
    Exit;
  P := PopoverOf(E);
  D := E.GetDocument;
  L := TopLayerOf(WindowOf(E), True);
  WasHiding := P.IsHiding;
  Waiting := kWithEvents;
  if WasHiding then
    Waiting := kNoEvents;
  P.IsHiding := True;
  Work;
  P.IsHiding := WasHiding;
end;

{ An element that changes its kind while it is shown gets hidden. }
procedure PopoverChanged(E: TElement);
begin
  if E.IsPopoverShown and (PopoverOf(E).Kind <> KindOfAttribute(E)) then
    HidePopover(E, nil, True, kWithEvents, nil);
end;

{ of a dictionary with the member source }
function SourceIn(V: PIdlValue): TElement;
begin
  if V.Field('source') <> nil then
    Result := TElement(V.Field('source').Obj)
  else
    Result := nil;
end;

procedure DoShow(C: TCall);
var
  Source: TElement;
begin
  Source := nil;
  if C.Has(0) then
    Source := SourceIn(C.Args[0]);
  ShowPopover(TElement(C.This), Source, C);
end;

procedure DoHide(C: TCall); begin HidePopover(TElement(C.This), nil, True, kWithEvents, C); end;

{ togglePopover() takes a flag, or an object with force and source. It gives whether it is shown now. }
procedure DoToggle(C: TCall);
var
  E, Source: TElement;
  Force: Boolean;
begin
  E := TElement(C.This);
  Force := not E.IsPopoverShown;
  Source := nil;
  if C.Has(0) then
    if C.Args[0].Kind = TIdlKind.kBoolean then
      Force := C.Flag(0)
    else
    begin
      Source := SourceIn(C.Args[0]);
      if C.Args[0].Field('force') <> nil then
        Force := C.Args[0].FieldFlag('force');
    end;
  if not Force and E.IsPopoverShown then
    HidePopover(E, nil, True, kWithEvents, C)
  else if Force and not E.IsPopoverShown then
    ShowPopover(E, Source, C)
  else
    IsReady(E, kToggle, C);
  C.ReturnFlag(E.IsPopoverShown);
end;

{ --- buttons that command --- }

{ The element that the attribute commandfor names, or nil. }
function CommandTarget(Button: TElement): TElement;
begin
  if (Button.HTMLTag <> kButtonTag) or IsActuallyDisabled(Button) then
    Result := nil
  else
    Result := ElementAttribute(Button, kCommandforAttr);
end;

{ Names that begin with two dashes are for scripts and stay as they are. }
function CommandOf(Button: TElement): UnicodeString;
const
  kKnown: array[0..5] of UnicodeString = ('toggle-popover', 'show-popover', 'hide-popover', 'close', 'show-modal',
    'request-close');
var
  S, T: UnicodeString;
begin
  S := Attr(Button, kCommandAttr);
  if Copy(S, 1, 2) = '--' then
    Exit(S);
  S := ToAsciiLowerString(S);
  for T in kKnown do
    if S = T then
      Exit(S);
  Result := '';
end;

{ The popover that the older attribute popovertarget names. A button that sends a form does that and nothing else. }
function TargetPopover(Button: TElement): TElement;
begin
  Result := nil;
  if IsActuallyDisabled(Button) or (FormOwner(Button) <> nil) and IsSubmitButton(Button) then
    Exit;
  Result := ElementAttribute(Button, kPopovertargetAttr);
  if (Result <> nil) and (KindOf(Result) = kNoPopover) then
    Result := nil;
end;

procedure ShowModal(D: THTMLDialogElement; Source: TElement; C: TCall); forward;

{ Does what a button wants from a popover or a dialog. }
procedure Command(Target, Source: TElement; const Name: UnicodeString);
var
  D: THTMLDialogElement;
  MayHide, MayShow: Boolean;
begin
  if Copy(Name, Length(Name) - 7, 8) = '-popover' then
  begin
    MayShow := (Name <> 'hide-popover') and IsReady(Target, kShow, nil);
    MayHide := (Name <> 'show-popover') and IsReady(Target, kHide, nil);
    if MayHide then
      HidePopover(Target, Source, True, kWithEvents, nil)
    else if MayShow then
      ShowPopover(Target, Source, nil);
    Exit;
  end;
  if not (Target is THTMLDialogElement) or Target.IsPopoverShown then
    Exit;
  D := THTMLDialogElement(Target);
  if Name = 'close' then
    D.Close(HasAttr(Source, kValueAttr), Attr(Source, kValueAttr), Source)
  else if Name = 'request-close' then
    D.RequestClose(HasAttr(Source, kValueAttr), Attr(Source, kValueAttr), Source)
  else if D.IsConnected and not D.IsOpen then
    ShowModal(D, Source, nil);
end;

{ A click on a button. True if it had something to command, so that nothing else happens. First the target gets the
  event command, which can be cancelled. }
function Invoke(Button: TElement; Event: TEvent): Boolean;
var
  Target: TElement;
  Name: UnicodeString;
  E: TEvent;
begin
  Target := CommandTarget(Button);
  if Target <> nil then
  begin
    Name := CommandOf(Button);
    if (Name = '') or not ((Copy(Name, 1, 2) = '--') or (Copy(Name, Length(Name) - 7, 8) = '-popover') and
      Target.IsHTMLElement or (Target is THTMLDialogElement)) then
      Exit(False);
    E := TEvent.CreateOf(iCommandEvent, 'command', False, True);
    E.IsTrusted := True;
    E.Fields.PutText('command', Name);
    E.Fields.PutObj('source', Button);
    Target.DispatchEvent(E);
    if not E.IsCanceled and (Copy(Name, 1, 2) <> '--') then
      Command(Target, Button, Name);
    Exit(True);
  end;
  { The older way, with popovertarget. }
  Target := TargetPopover(Button);
  if Target = nil then
    Exit(False);
  { A click within a popover that lies in its own button is no click on the button. }
  if (Event.Target is TNode) and Button.ShadowIncludes(Target) and Target.ShadowIncludes(TNode(Event.Target)) then
    Exit(True);
  Name := ToAsciiLowerString(Attr(Button, kPopovertargetactionAttr));
  if (Name <> 'show') and (Name <> 'hide') then
    Name := 'toggle';
  Command(Target, Button, Name + '-popover');
  Result := True;
end;

procedure GetCommand(C: TCall); begin C.ReturnText(CommandOf(TElement(C.This))); end;
procedure SetCommand(C: TCall); begin SetText(TElement(C.This), kCommandAttr, C.Text(0)); end;

{ --- THTMLDialogElement --- }

procedure THTMLDialogElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FPending);
  Visitor.Trace(FBefore);
  Visitor.Trace(FWatcher);
  Visitor.Trace(FSource);
end;

function THTMLDialogElement.IsOpen: Boolean;
begin
  Result := HasAttribute(TQualifiedName(kOpenAttr));
end;

{ What may close it. Without the attribute, one that everything waits for can be closed with the key, and any other only
  by a script. }
function THTMLDialogElement.ClosedBy: UnicodeString;
begin
  Result := ToAsciiLowerString(Attr(Self, kClosedbyAttr));
  if (Result = 'any') or (Result = 'none') or (Result = 'closerequest') then
    Exit;
  if IsModal then
    Result := 'closerequest'
  else
    Result := 'none';
end;

{ With "none" the key does nothing. }
procedure THTMLDialogElement.SetWatcherState;
begin
  if FWatcher <> nil then
    FWatcher.IsEnabled := ClosedBy <> 'none';
end;

{ in the list of those that are open, or not }
procedure SetListed(D: TElement; IsOpen: Boolean);
var
  L: TTopLayer;
  I: LongInt;
begin
  L := TopLayerOf(WindowOf(D), IsOpen);
  if L = nil then
    Exit;
  for I := High(L.Dialogs) downto 0 do
    if L.Dialogs[I] = D then
    begin
      if IsOpen then
        Exit;
      Delete(L.Dialogs, I, 1);
    end;
  if IsOpen then
    Insert(D, L.Dialogs, Length(L.Dialogs));
end;

{ From now on the key can close it. }
procedure THTMLDialogElement.Watch;
begin
  if (WindowOf(Self) <> nil) and IsConnected then
    SetListed(Self, True);
  if (FWatcher <> nil) or (WindowOf(Self) = nil) or not IsConnected then
    Exit;
  FWatcher := NewWatcher(WindowOf(Self), Self);
  SetWatcherState;
end;

procedure THTMLDialogElement.Unwatch;
begin
  SetListed(Self, False);
  if FWatcher <> nil then
    FWatcher.Destroy_;
  FWatcher := nil;
end;

procedure THTMLDialogElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  if IsOpen then
    Watch;
end;

{ A dialog that leaves the page is not on top any more, but keeps its attribute open. }
procedure THTMLDialogElement.RemovedFrom(InsertionPoint: TContainerNode);
begin
  inherited RemovedFrom(InsertionPoint);
  if not InsertionPoint.IsConnected then
    Exit;
  TakeFromTop(Self);
  IsModal := False;
  Unwatch;
end;

procedure THTMLDialogElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name = kOpenAttr then
    if IsNull then
      Unwatch
    else
      Watch
  else if Name = kClosedbyAttr then
    SetWatcherState;
end;

{ Fires beforetoggle, which can stop the opening. False if the dialog must not be opened after that. }
function THTMLDialogElement.TellToggle(IsOpening: Boolean; Source: TElement; AsModal: Boolean): Boolean;
var
  E: TEvent;
begin
  Result := False;
  E := ToggleEvent('beforetoggle', kStates[not IsOpening], kStates[IsOpening], IsOpening, Source);
  DispatchEvent(E);
  if E.IsCanceled then
    Exit;
  if IsOpening and (IsOpen or AsModal and (not IsConnected or IsPopoverShown)) then
    Exit;
  FPending := PostToggle(Self, FPending, IsOpening, Source);
  Result := True;
end;

{ The focus goes into the dialog: to what has autofocus, or else to the first control, or to the dialog itself. }
procedure THTMLDialogElement.TakeFocus;
var
  Control: TElement;
begin
  FBefore := GetDocument.FocusedElement;
  Control := nil;
  if not HasAttr(Self, kAutofocusAttr) then
    Control := FocusDelegate(Self);
  if Control = nil then
    Control := Self;
  if IsFocusable(Control) then
    Focus(Control)
  else if IsModal then
    SetFocusedElement(GetDocument, nil);
  FinishAutofocus(GetDocument);
end;

{ Closes it, sets returnValue, and gives the focus back to where it was before. }
procedure THTMLDialogElement.Close(HasValue: Boolean; const Value: UnicodeString; Source: TElement);
var
  WasModal, HasFocus: Boolean;
  Before: TElement;
  E: TEvent;
begin
  if FIsClosing or not IsOpen then
    Exit;
  FIsClosing := True;
  TellToggle(False, Source);
  { A listener of beforetoggle has closed it already. }
  if not IsOpen then
  begin
    FIsClosing := False;
    Exit;
  end;
  WasModal := IsModal;
  RemoveAttribute(TQualifiedName(kOpenAttr));
  SetListed(Self, False);
  IsModal := False;
  TakeFromTop(Self);
  if HasValue then
    ReturnValue := Value;
  E := TEvent.Create('close');
  E.IsTrusted := True;
  if WindowOf(Self) <> nil then
    FireBeforeFrame(WindowOf(Self), Self, E);
  Unwatch;
  FIsClosing := False;
  Before := FBefore;
  FBefore := nil;
  if Before = nil then
    Exit;
  { The focus only goes back if it was in the dialog, or if everything else had to wait. }
  HasFocus := (GetDocument.FocusedElement <> nil) and ShadowIncludes(GetDocument.FocusedElement);
  if WasModal or HasFocus then
    Focus(Before, TFocusKind.kScript, False);
end;

{ As the key does it: with the event cancel. This also works with closedby="none", which is meant for people and not for
  scripts. }
procedure THTMLDialogElement.RequestClose(HasValue: Boolean; const Value: UnicodeString; Source: TElement);
begin
  if not IsOpen or (WindowOf(Self) = nil) or not IsConnected then
    Exit;
  Watch;
  FWatcher.IsEnabled := True;
  FHasWanted := HasValue;
  FWanted := Value;
  FSource := Source;
  FWatcher.RequestClose(True);
  FHasWanted := False;
  SetWatcherState;
end;

{ A new dialog closes the popovers that it is not in. }
procedure HideForDialog(D: THTMLDialogElement);
var
  L: TTopLayer;
  Last: TElement;
begin
  L := TopLayerOf(WindowOf(D));
  if L = nil then
    Exit;
  Last := TopmostAncestor(D, L.Hints, nil, False);
  if Last = nil then
    Last := TopmostAncestor(D, L.Autos, nil, False);
  HideUntil(L, Last, False, kWithEvents);
end;

{ show(). It is no error if it is open already. }
procedure ShowDialog(C: TCall);
var
  D: THTMLDialogElement;
begin
  D := THTMLDialogElement(C.This);
  if D.IsOpen then
  begin
    if D.IsModal then
      C.Throw(TDOMExceptionCode.kInvalidStateError, 'The dialog is already open as a modal dialog, and therefore ' +
        'cannot be opened as a non-modal dialog.');
    Exit;
  end;
  if not D.TellToggle(True, nil) then
    Exit;
  SetBooleanAttribute(D, kOpenAttr, True);
  HideForDialog(D);
  D.TakeFocus;
end;

{ showModal(), or a button with the command show-modal. C is nil for the button, which has nobody to tell of errors. }
procedure ShowModal(D: THTMLDialogElement; Source: TElement; C: TCall);

  procedure Complain(const Text: UnicodeString);
  begin
    if C <> nil then
      C.Throw(TDOMExceptionCode.kInvalidStateError, Text);
  end;

begin
  if D.IsOpen then
  begin
    if not D.IsModal then
      Complain('The dialog is already open as a non-modal dialog, and therefore cannot be opened as a modal dialog.');
    Exit;
  end;
  if not D.IsConnected then
  begin
    Complain('The element is not in a Document.');
    Exit;
  end;
  if D.IsPopoverShown then
  begin
    Complain('The dialog is already open as a Popover, and therefore cannot be opened as a modal dialog.');
    Exit;
  end;
  if WindowOf(D) = nil then
  begin
    Complain('Invalid for dialogs within documents that are not fully active.');
    Exit;
  end;
  if not D.TellToggle(True, Source, True) then
    Exit;
  PutOnTop(D);
  D.IsModal := True;
  SetBooleanAttribute(D, kOpenAttr, True);
  D.SetWatcherState;
  HideForDialog(D);
  D.TakeFocus;
end;

procedure DoShowModal(C: TCall); begin ShowModal(THTMLDialogElement(C.This), nil, C); end;

procedure CloseDialog(C: TCall);
var
  Value: UnicodeString;
begin
  Value := '';
  if C.Has(0) then
    Value := C.Text(0);
  if C.Member.Code = HTMLDialogElement_close then
    THTMLDialogElement(C.This).Close(C.Has(0), Value, nil)
  else
    THTMLDialogElement(C.This).RequestClose(C.Has(0), Value, nil);
end;

procedure GetReturnValue(C: TCall); begin C.ReturnText(THTMLDialogElement(C.This).ReturnValue); end;
procedure SetReturnValue(C: TCall); begin THTMLDialogElement(C.This).ReturnValue := C.Text(0); end;
procedure GetClosedBy(C: TCall); begin C.ReturnText(THTMLDialogElement(C.This).ClosedBy); end;
procedure SetClosedBy(C: TCall); begin SetText(TElement(C.This), kClosedbyAttr, C.Text(0)); end;

{ a form with the method dialog has been sent }
procedure CloseAround(Form: TElement; HasValue: Boolean; const Value: UnicodeString);
var
  E: TElement;
begin
  E := Form;
  while (E <> nil) and not (E is THTMLDialogElement) do
    E := E.ParentElement;
  if E <> nil then
    THTMLDialogElement(E).Close(HasValue, Value, nil);
end;

{ --- the key Esc, and clicks beside --- }

{ Closes the last group from its end. If a script cancels, the rest of the group stays. }
function CloseTopmost(Window: TDOMWindow): Boolean;
var
  L: TTopLayer;
  Group: array of TCloseWatcher;
  I: LongInt;
  W: TCloseWatcher;

  { Only if somebody has done something in the page since: so nobody can be kept in it for ever. }
  function MayCancel: Boolean;
  begin
    Result := Length(L.Groups) < L.Allowed;
  end;

begin
  L := TopLayerOf(Window);
  Result := (L <> nil) and (L.Groups <> nil);
  if not Result then
    Exit;
  Group := Copy(L.Groups[High(L.Groups)]);
  for I := High(Group) downto 0 do
  begin
    W := Group[I];
    if (W.Owner <> nil) and W.Owner.IsPopoverShown and not W.Owner.IsModal and W.IsEnabled then
      HidePopover(W.Owner, nil, True, kWithEvents, nil)
    else if not W.RequestClose(MayCancel) then
      Break;
  end;
  if L.Allowed > 1 then
    Dec(L.Allowed);
end;

{ the open dialog that Target is in, or nil. The dark place around one that others wait for is not in it }
function NearestDialog(Target: TNode; X, Y: Double): TElement;
var
  Place: TRectF;
begin
  if (Target is THTMLDialogElement) and THTMLDialogElement(Target).IsModal then
  begin
    Place := BoundingClientRect(TElement(Target));
    if (X < Place.X) or (Y < Place.Y) or (X > Place.Right) or (Y > Place.Bottom) then
      Exit(nil);
  end;
  while Target <> nil do
  begin
    if (Target is THTMLDialogElement) and THTMLDialogElement(Target).IsOpen then
      Exit(TElement(Target));
    Target := FlatParent(Target);
  end;
  Result := nil;
end;

{ the popover that Target is in, or that a button there opens }
function RelatedPopover(L: TTopLayer; Target: TNode): TElement;
var
  E, ByButton: TElement;
  Node: TNode;
begin
  Result := NearestOpen(Target);
  ByButton := nil;
  Node := Target;
  while (Node <> nil) and (ByButton = nil) do
  begin
    if (Node is TElement) and (TElement(Node).HTMLTag in [kButtonTag, kInputTag]) then
    begin
      E := CommandTarget(TElement(Node));
      if E = nil then
        E := TargetPopover(TElement(Node));
      if (E <> nil) and E.IsPopoverShown and (KindOf(E) <> kManual) then
        ByButton := E;
    end;
    Node := FlatParent(Node);
  end;
  if (Result = nil) or (ByButton <> nil) and (IndexIn(L.Autos, ByButton) > IndexIn(L.Autos, Result)) then
    Result := ByButton;
end;

{ Pointer down and pointer up must be in the same place for LightDismiss, so that marking text with the mouse does not
  close anything. }
procedure RememberPress(Target: TNode; X, Y: Double);
var
  L: TTopLayer;
begin
  L := TopLayerOf(WindowOf(Target));
  if L = nil then
    Exit;
  L.PressedDialog := NearestDialog(Target, X, Y);
  L.PressedPopover := RelatedPopover(L, Target);
end;

{ The pointer has gone up. What it is not in and wants to be closed by a click beside it is closed. }
procedure LightDismiss(Target: TNode; X, Y: Double);
var
  L: TTopLayer;
  Popover, Dialog, Topmost, Pressed: TElement;
begin
  L := TopLayerOf(WindowOf(Target));
  if L = nil then
    Exit;
  Popover := RelatedPopover(L, Target);
  Pressed := L.PressedPopover;
  L.PressedPopover := nil;
  if Popover = Pressed then
    HideUntil(L, Popover, False, kWithEvents);
  if L.Dialogs = nil then
    Exit;
  Dialog := NearestDialog(Target, X, Y);
  Pressed := L.PressedDialog;
  L.PressedDialog := nil;
  Topmost := L.Dialogs[High(L.Dialogs)];
  if (Dialog = Pressed) and (Dialog <> Topmost) and (THTMLDialogElement(Topmost).ClosedBy = 'any') then
    THTMLDialogElement(Topmost).RequestClose(False, '', nil);
end;

{ No events here: the node is on its way out. }
procedure TopLayerGoes(Node: TNode);
var
  L: TTopLayer;
  E: TElement;
begin
  L := TopLayerOf(WindowOf(Node));
  if L = nil then
    Exit;
  for E in Copy(L.Elements) do
    if E.IsPopoverShown and Node.ShadowIncludes(E) then
      HidePopover(E, nil, False, kNoEvents, nil);
end;

{ --- details --- }

procedure THTMLDetailsElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FPending);
end;

{ others with the same name in the same tree }
function OthersOf(D: THTMLDetailsElement): TNodes;
var
  E: TElement;
begin
  Result := nil;
  if Attr(D, kNameAttr) = '' then
    Exit;
  if D.TreeRoot is TElement then
    E := TElement(D.TreeRoot)
  else
    E := NextElement(D.TreeRoot, D.TreeRoot);
  while E <> nil do
  begin
    if (E is THTMLDetailsElement) and (E <> D) and (Attr(E, kNameAttr) = Attr(D, kNameAttr)) then
      Insert(E, Result, Length(Result));
    E := NextElement(E, D.TreeRoot);
  end;
end;

{ One that comes into the page open, or gets a name, gives way to one that is there already. }
procedure THTMLDetailsElement.CloseIfAnotherIsOpen;
var
  N: TNode;
begin
  if not FIsOpen then
    Exit;
  for N in OthersOf(Self) do
    if THTMLDetailsElement(N).FIsOpen then
    begin
      RemoveAttribute(TQualifiedName(kOpenAttr));
      Exit;
    end;
end;

procedure THTMLDetailsElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  CloseIfAnotherIsOpen;
end;

{ Opening one closes the others with its name. }
procedure THTMLDetailsElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
var
  N: TNode;
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name = kNameAttr then
    CloseIfAnotherIsOpen
  else if (Name = kOpenAttr) and (FIsOpen = IsNull) then
  begin
    FIsOpen := not IsNull;
    FPending := PostToggle(Self, FPending, FIsOpen, nil);
    if FIsOpen then
      for N in OthersOf(Self) do
        TElement(N).RemoveAttribute(TQualifiedName(kOpenAttr));
  end;
end;

{ Only the first summary of details works. }
function THTMLSummaryElement.HasActivationBehavior: Boolean;
var
  N: TNode;
begin
  Result := False;
  if not (ParentNode is THTMLDetailsElement) then
    Exit;
  N := PreviousSibling;
  while N <> nil do
  begin
    if (N is TElement) and (TElement(N).HTMLTag = kSummaryTag) then
      Exit;
    N := N.PreviousSibling;
  end;
  Result := True;
end;

procedure THTMLSummaryElement.Activate(Event: TEvent);
begin
  if HasActivationBehavior then
    SetBooleanAttribute(ParentElement, kOpenAttr, not HasAttr(ParentElement, kOpenAttr));
end;

{ --- CloseWatcher for scripts --- }

{ new CloseWatcher(...). With a signal that is aborted already it is closed from the beginning. }
procedure MakeWatcher(C: TCall);
var
  W: TDOMWindow;
  Signal: TAbortSignal;
  Watcher: TCloseWatcher;
begin
  W := WindowOfRealm(C.Realm);
  if (W = nil) or not W.IsShown then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'CloseWatchers cannot be created in detached Windows.');
    Exit;
  end;
  Signal := nil;
  if C.Has(0) and (C.Args[0].Field('signal') <> nil) then
    Signal := TAbortSignal(C.Args[0].Field('signal').Obj);
  if (Signal <> nil) and Signal.IsAborted then
  begin
    Watcher := TCloseWatcher.Create;
    Watcher.Window := W;
    Watcher.IsClosed := True;
  end
  else
  begin
    Watcher := NewWatcher(W, nil);
    if Signal <> nil then
      Signal.AddAlgorithm(Watcher, Watcher.SignalAborts);
  end;
  C.Return(Watcher);
end;

procedure WatcherRequestClose(C: TCall); begin TCloseWatcher(C.This).RequestClose(True); end;
procedure WatcherClose(C: TCall); begin TCloseWatcher(C.This).Close; end;
procedure WatcherDestroy(C: TCall); begin TCloseWatcher(C.This).Destroy_; end;

procedure RegisterDialogs;
begin
  HTMLElementClasses[kDialogTag] := THTMLDialogElement;
  HTMLElementClasses[kDetailsTag] := THTMLDetailsElement;
  HTMLElementClasses[kSummaryTag] := THTMLSummaryElement;
  blink.dom.TopLayerGoes := TopLayerGoes;
  blink.dom.PopoverChanged := PopoverChanged;
  ModalDialogOf := ActiveModalDialog;
  ActivateInvoker := Invoke;
  CloseDialogOf := CloseAround;

  Method(HTMLElement_showPopover, DoShow);
  Method(HTMLElement_hidePopover, DoHide);
  Method(HTMLElement_togglePopover, DoToggle);
  Attribute(CommandInvokerElement_command, GetCommand, SetCommand);
  Attribute(HTMLDialogElement_returnValue, GetReturnValue, SetReturnValue);
  Attribute(HTMLDialogElement_closedBy, GetClosedBy, SetClosedBy);
  Method(HTMLDialogElement_show, ShowDialog);
  Method(HTMLDialogElement_showModal, DoShowModal);
  Method(HTMLDialogElement_close, CloseDialog);
  Method(HTMLDialogElement_requestClose, CloseDialog);
  Method(CloseWatcher_constructor, MakeWatcher);
  Method(CloseWatcher_requestClose, WatcherRequestClose);
  Method(CloseWatcher_close, WatcherClose);
  Method(CloseWatcher_destroy, WatcherDestroy);
end;

end.
