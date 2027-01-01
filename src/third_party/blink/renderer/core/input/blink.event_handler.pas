{ blink.event_handler - what the mouse, a pen, a finger and the wheel do in a page. After Chromium 150's core/input/
  event_handler.*, mouse_event_manager.*, pointer_event_manager.*, touch_event_manager.*, boundary_event_dispatcher.*,
  mouse_wheel_event_manager.*, and core/events/ pointer_event_factory.*, mouse_event.*, touch.*, touch_list.*. Copyright
  (C) 2006-2011 Apple Inc., 2006 Alexey Proskuryakov, 2012 Digia Plc and others, 2001 Peter Kelly, 2001 Tobias Anton,
  the Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD and LGPL 2 or later licences, see
  licences/chromium.txt and licences/lgpl-2.txt.
  What is different here:
  - One object for a window of the browser and all frames in it holds what the managers hold there.
  - A finger scrolls at once and by as much as it moves, and there are no other gestures than a tap.
  - No events are joined: the lists of the joined ones have the event itself. }
unit blink.event_handler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  blink.heap, blink.script_wrappable, blink.event, blink.dom, blink.local_frame;

type
  { What points at the page. Scripts see all three as "pointers". }
  TPointerKind = (kMouse, kPen, kTouch);
  TModifier = (kShift, kControl, kAlt, kMeta);
  TModifiers = set of TModifier;
  { How somebody scrolls. What a finger does is there at once, and the other two take a moment }
  TPersonScrolls = (kAtOnce, kWithWheel, kWithKeys);

  { what somebody does with a mouse, a pen or a finger }
  TPointerInput = record
    Kind: TPointerKind;
    { of a pen or a finger: which one }
    Id: LongInt;
    { in the window of the browser }
    X, Y: Double;
    { which one changes: 0 left, 1 middle, 2 right, 3 back, 4 forward. -1 for none }
    Button: LongInt;
    { those that are down afterwards: 1 left, 2 right, 4 middle, 8 back, 16 forward }
    Buttons: LongInt;
    Modifiers: TModifiers;
    { of what touches the screen }
    Width, Height, Pressure, TangentialPressure: Double;
    TiltX, TiltY, Twist: LongInt;
  end;

  { the way up from the element that a pointer is over. It stays the same when elements are taken out }
  TPlace = record
    Chain: TNodes;
    { of the window that shows it }
    X, Y: Double;
    { the frame of Target, if what it shows is in another process. Only good right after PlaceAt }
    Remote: TFrame;
    function Target: TElement;
    function WasRemoved: Boolean;
  end;

  { what a movement with the button down is: nothing that is dragged, not yet one, one that was refused, or one }
  TDragStart = (kNone, kNotYet, kRefused, kStarted);

var
  { drags what the mouse went down on, at Down. From then on DragMoves and DragEnds have all that the mouse does.
    WasDropped: somebody let it go; otherwise the drag is given up }
  StartsDrag: function(Page: TFrame; const Down, Input: TPointerInput): TDragStart;
  DragMoves: procedure(Page: TFrame; const Input: TPointerInput);
  DragEnds: procedure(Page: TFrame; const Input: TPointerInput; WasDropped: Boolean);
  { where a text is marked with the mouse: Count is that of the clicks, 0 if it moves with the button down. X and Y are
    those of the window of Target }
  { A control that takes the mouse for itself when the left button goes down, such as a slider. It is given all further
    movements until the button goes up. nil if there is none. X and Y are those of the window of Target }
  PressesControl: function(Target: TElement; X, Y: Double; Modifiers: TModifiers): TElement;
  { Target is what the mouse is over now. X and Y are those of the window of Control }
  MovesControl: procedure(Control, Target: TElement; X, Y: Double);
  ReleasesControl: procedure(Control: TElement);
  { the right button on something: X and Y are in the whole page. No script had anything against it }
  OpensMenu: procedure(Page: TFrame; Target: TElement; X, Y: Double);
  { the middle button on something }
  MiddleClicked: procedure(Target: TElement; Event: TEvent);
  MarksText: procedure(Target: TElement; X, Y: Double; Count: LongInt; Modifiers: TModifiers);
  { nothing in Frame can be scrolled that far any more, and what is around it is in another process }
  ScrollLeaves: procedure(Frame: TFrame; DeltaX, DeltaY: Double; Way: TPersonScrolls);

{ An input with nothing pressed, to be filled in further. }
function PointerInput(Kind: TPointerKind; X, Y: Double): TPointerInput;
{ A mouse, a pen or a finger has moved; it goes down, or up. These three are what the program with the window calls. }
procedure PointerMoves(Page: TFrame; const Input: TPointerInput);
{ the mouse is not over the page any more }
procedure PointerLeaves(Page: TFrame; const Input: TPointerInput);
procedure PointerGoesDown(Page: TFrame; const Input: TPointerInput);
procedure PointerGoesUp(Page: TFrame; const Input: TPointerInput);
{ the system wants that finger for something else }
procedure PointerIsCanceled(Page: TFrame; const Input: TPointerInput);
{ By so many pixels. IsPrecise: a touch pad or a wheel that tells of small parts of a step, so what comes is smooth
  already }
procedure WheelTurns(Page: TFrame; X, Y, DeltaX, DeltaY: Double; Modifiers: TModifiers; IsPrecise: Boolean = False);
{ of a frame within others: where its corner is in the window of the browser }
procedure ToPage(Window: TDOMWindow; var X, Y: Double);
{ the element, or that of a frame's page, at that point }
function PlaceAt(Page: TFrame; X, Y: Double): TPlace;
{ of the mouse and its kin. Interface_ is that of the event }
function MakeEvent(Interface_: LongInt; const EventType: UnicodeString; Target: TNode; const Input: TPointerInput;
  Related: TElement): TEvent;
{ gives up what is dragged. False if there is nothing }
function CancelDrag(Page: TFrame): Boolean;
{ ctrlKey and the like }
procedure PutModifiers(Event: TEvent; Modifiers: TModifiers);
{ scrolls the box around Node that still can. False if there is none }
function ScrollFrom(Node: TNode; DeltaX, DeltaY: Double; Way: TPersonScrolls = TPersonScrolls.kAtOnce): Boolean;
{ from which place on the tabulator looks: that of the last click if nothing has the focus. Or nil }
function StartOfTab(Document: TDocument): TNode;
{ Tells the units below this one how to ask it, and says what stands behind Touch, TouchList and the members of events
  that depend on the layout. }
procedure RegisterInput;

implementation

uses
  SysUtils, Math, gfx.geometry, v8.objects, v8.js_objects, v8.roots, blink.atomic_string, blink.computed_style,
  blink.css_value_keywords, blink.element_geometry, blink.event_loop, blink.focus_controller,
  blink.form_controls, blink.form_state, blink.html_dialogs, blink.html_elements, blink.idl, blink.layout_object,
    blink.layout_result,
  blink.layout_style, blink.page_layout, blink.scroll_animator, cc.scroll_offset_animation_curve,
  blink.qualified_name, blink.v8_binding;

const
  { of the first pen or finger. That of the mouse is 1 }
  kFirstId = 2;
  { milliseconds and pixels between the clicks of a double click }
  kDoubleClickTime = 500;
  kDoubleClickDistance = 4;
  { how far a finger moves before it scrolls }
  kSlop = 15;

type
  { One pointer that is known: the mouse all the time, a finger as long as it touches the screen. }
  TPointer = class(TGarbageCollected)
  public
    Kind: TPointerKind;
    DeviceId, Id: LongInt;
    IsPrimary, IsDown, IsScrolling, HasScrolled: Boolean;
    { for the events pointer... and mouse... }
    Over, MouseOver: TPlace;
    Captured, WantsCapture: TElement;
    { where it was last, in the window of the browser. And where it went down }
    LastX, LastY, DownX, DownY: Double;
    HasLast: Boolean;
    { a script does not want the events of the mouse until it goes up }
    NoMouse: Boolean;
    { where it went down, and what listens to touch events }
    DownTarget: TElement;
    { of the last event, for the lists of a touch event }
    Last: TPointerInput;
    TouchTarget: TElement;
    { a script canceled the first events of the touch }
    IsHeld: Boolean;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { All that has to be remembered between two inputs, for one window of the browser. }
  TInputState = class(TScriptWrappable)
  public
    Pointers: array of TPointer;
    NextId: LongInt;
    { of the mouse, and of a tap }
    PressTarget: TElement;
    Clicks: LongInt;
    ClickTime: Int64;
    ClickX, ClickY: Double;
    ClickButton: LongInt;
    IsMarking: Boolean;
    { a control that has the mouse until the button goes up }
    Held: TElement;
    { what was pressed may be dragged; it is dragged now }
    MayDrag, IsDragging: Boolean;
    { how it went down }
    PressInput: TPointerInput;
    { of the mouse while text is marked, and whether ScrollAndMark will come }
    LastInput: TPointerInput;
    IsScrollDue: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    procedure ScrollAndMark;
    function PointerOf(const Input: TPointerInput): TPointer;
    procedure Forget(Pointer_: TPointer);
  end;

  { where one last clicked in a document }
  TTabStart = class(TScriptWrappable)
  public
    Node: TNode;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TTouch = class(TScriptWrappable)
  public
    Fields: TIdlValue;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TTouchList = class(TScriptWrappable)
  public
    Items: array of TTouch;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

{ --- what is remembered --- }

{ The innermost element that is still in the page. }
function TPlace.Target: TElement;
var
  I: LongInt;
begin
  for I := 0 to High(Chain) do
    if (Chain[I] is TElement) and Chain[I].IsConnected then
      Exit(TElement(Chain[I]));
  Result := nil;
end;

{ Has the element that the pointer was over been taken out? }
function TPlace.WasRemoved: Boolean;
begin
  Result := (Chain <> nil) and not Chain[0].IsConnected;
end;

procedure TraceNodes(Visitor: TVisitor; const Nodes: TNodes);
var
  I: LongInt;
begin
  for I := 0 to High(Nodes) do
    Visitor.Trace(Nodes[I]);
end;

procedure TPointer.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceNodes(Visitor, Over.Chain);
  TraceNodes(Visitor, MouseOver.Chain);
  Visitor.Trace(Captured);
  Visitor.Trace(WantsCapture);
  Visitor.Trace(DownTarget);
  Visitor.Trace(TouchTarget);
end;

procedure TInputState.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Pointers) do
    Visitor.Trace(Pointers[I]);
  Visitor.Trace(PressTarget);
  Visitor.Trace(Held);
end;

procedure TTabStart.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Node);
end;

procedure TTouch.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceIdlValue(Fields, Visitor);
end;

function TTouch.IdlInterface: LongInt;
begin
  Result := iTouch;
end;

procedure TTouchList.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Items) do
    Visitor.Trace(Items[I]);
end;

function TTouchList.IdlInterface: LongInt;
begin
  Result := iTouchList;
end;

{ It is kept with the topmost window, and so goes away with the page. }
function StateOf(Page: TFrame): TInputState;
begin
  Result := TInputState(Page.Window.Parts['input']);
  if Result <> nil then
    Exit;
  Result := TInputState.Create;
  Result.NextId := kFirstId;
  Page.Window.Parts['input'] := Result;
end;

{ The pointer that this input is of. A new finger gets a new number, and is the primary one if it is the only one. }
function TInputState.PointerOf(const Input: TPointerInput): TPointer;
var
  I: LongInt;
begin
  for I := 0 to High(Pointers) do
    if (Pointers[I].Kind = Input.Kind) and ((Input.Kind = TPointerKind.kMouse) or (Pointers[I].DeviceId = Input.Id))
      then
      Exit(Pointers[I]);
  Result := TPointer.Create;
  Result.Kind := Input.Kind;
  Result.DeviceId := Input.Id;
  Result.IsPrimary := True;
  if Input.Kind = TPointerKind.kMouse then
    Result.Id := 1
  else
  begin
    for I := 0 to High(Pointers) do
      if Pointers[I].Kind = Input.Kind then
        Result.IsPrimary := False;
    Result.Id := NextId;
    Inc(NextId);
  end;
  SetLength(Pointers, Length(Pointers) + 1);
  Pointers[High(Pointers)] := Result;
end;

{ A finger that has gone up is forgotten; if it comes back it is another one. }
procedure TInputState.Forget(Pointer_: TPointer);
var
  I, N: LongInt;
begin
  N := 0;
  for I := 0 to High(Pointers) do
    if Pointers[I] <> Pointer_ then
    begin
      Pointers[N] := Pointers[I];
      Inc(N);
    end;
  SetLength(Pointers, N);
end;

{ Where the tab key begins to look: at the place of the last click, if nothing has the focus. }
function StartOfTab(Document: TDocument): TNode;
var
  P: TTabStart;
begin
  P := TTabStart(Document.Parts['tabstart']);
  if (P = nil) or not P.Node.IsConnected or (P.Node.GetDocument <> Document) then
    Exit(nil);
  Result := P.Node;
end;

procedure SetStartOfTab(Node: TNode);
var
  P: TTabStart;
begin
  P := TTabStart.Create;
  P.Node := Node;
  Node.GetDocument.Parts['tabstart'] := P;
end;

function PointerInput(Kind: TPointerKind; X, Y: Double): TPointerInput;
begin
  Result := Default(TPointerInput);
  Result.Kind := Kind;
  Result.X := X;
  Result.Y := Y;
  Result.Button := -1;
  Result.Width := 1;
  Result.Height := 1;
end;

{ --- where it is --- }

{ From the corner of the window that the frame is in to the corner of its page: past border and padding of the element.
  }
procedure CornerOfFrame(Frame: TFrame; out X, Y: Double);
var
  R: TRectF;
  Box: TLayoutObject;
  Page: TPageLayout;
  Index: LongInt;
begin
  X := 0;
  Y := 0;
  if Frame.Owner = nil then
    Exit;
  Box := BoxOf(Frame.Owner);
  if Box = nil then
    Exit;
  R := BoundingClientRect(Frame.Owner);
  X := R.X;
  Y := R.Y;
  Page := LaidOut(Frame.Owner);
  Index := Page.FirstPiece(Box);
  if (Index < 0) or (Page.Piece(Index).Fragment = nil) then
    Exit;
  X := X + Page.Piece(Index).Fragment.Border.Left.ToFloat + Page.Piece(Index).Fragment.Padding.Left.ToFloat;
  Y := Y + Page.Piece(Index).Fragment.Border.Top.ToFloat + Page.Piece(Index).Fragment.Padding.Top.ToFloat;
end;

{ From coordinates of a window to those of the browser's window, through all frames around it. }
procedure ToPage(Window: TDOMWindow; var X, Y: Double);
var
  Frame: TFrame;
  DX, DY: Double;
begin
  Frame := Window.Frame;
  while (Frame <> nil) and (Frame.Parent <> nil) do
  begin
    CornerOfFrame(Frame, DX, DY);
    X := X + DX;
    Y := Y + DY;
    Frame := Frame.Parent;
  end;
end;

{ The other way round. }
procedure FromPage(Window: TDOMWindow; var X, Y: Double);
var
  DX, DY: Double;
begin
  DX := 0;
  DY := 0;
  ToPage(Window, DX, DY);
  X := X - DX;
  Y := Y - DY;
end;

{ The frame whose element is Owner. }
function FrameIn(Outer: TFrame; Owner: TElement): TFrame;
var
  I: LongInt;
begin
  for I := 0 to High(Outer.Children) do
    if Outer.Children[I].Owner = Owner then
      Exit(Outer.Children[I]);
  Result := nil;
end;

{ The way up as events take it: from a slotted node to its slot, and from a shadow tree to its host. }
function FlatParent(Node: TNode): TNode;
begin
  if Node is TShadowRoot then
    Exit(TShadowRoot(Node).Host);
  Result := FlatParentElement(Node);
  if (Result = nil) and (Node.ParentNode is TDocument) then
    Result := Node.ParentNode;
end;

{ Finds what is at a point. If that is a frame, it goes on within its page. }
function PlaceAt(Page: TFrame; X, Y: Double): TPlace;
var
  E: TElement;
  Inner: TFrame;
  DX, DY: Double;
  N: TNode;
begin
  Result := Default(TPlace);
  repeat
    if Page.Window.Document = nil then
      Exit;
    E := InnermostElementAt(Page.Window.Document, X, Y);
    if E = nil then
      E := Page.Window.Document.DocumentElement;
    if E = nil then
      Exit;
    { the trees of the browser within controls are not for scripts }
    while (E.TreeRoot is TShadowRoot) and (TShadowRoot(E.TreeRoot).Host.AuthorShadowRoot <> E.TreeRoot) do
      E := TShadowRoot(E.TreeRoot).Host;
    Inner := FrameIn(Page, E);
    if Inner = nil then
      Break;
    { what is at that place in it, only the other process knows }
    if Inner.IsRemote then
    begin
      Result.Remote := Inner;
      Break;
    end;
    CornerOfFrame(Inner, DX, DY);
    X := X - DX;
    Y := Y - DY;
    Page := Inner;
  until False;
  Result.X := X;
  Result.Y := Y;
  N := E;
  while N <> nil do
  begin
    SetLength(Result.Chain, Length(Result.Chain) + 1);
    Result.Chain[High(Result.Chain)] := N;
    N := FlatParent(N);
  end;
end;

{ The same record for an element that has captured the pointer: it gets everything, wherever the pointer is. }
function PlaceOfTarget(Target: TElement; X, Y: Double): TPlace;
var
  N: TNode;
begin
  Result := Default(TPlace);
  N := Target;
  while N <> nil do
  begin
    SetLength(Result.Chain, Length(Result.Chain) + 1);
    Result.Chain[High(Result.Chain)] := N;
    N := FlatParent(N);
  end;
  if WindowOf(Target) <> nil then
    FromPage(WindowOf(Target), X, Y);
  Result.X := X;
  Result.Y := Y;
end;

{ --- the events --- }

procedure PutFlag(Event: TEvent; Name: PAnsiChar; Value: Boolean);
var
  P: PIdlValue;
begin
  P := Event.Fields.Place(Name);
  P.Kind := TIdlKind.kBoolean;
  P.IsThere := True;
  P.Int := Ord(Value);
end;

{ Which of the keys Control, Shift, Alt and Meta are held. }
procedure PutModifiers(Event: TEvent; Modifiers: TModifiers);
begin
  PutFlag(Event, 'ctrlKey', TModifier.kControl in Modifiers);
  PutFlag(Event, 'shiftKey', TModifier.kShift in Modifiers);
  PutFlag(Event, 'altKey', TModifier.kAlt in Modifiers);
  PutFlag(Event, 'metaKey', TModifier.kMeta in Modifiers);
end;

function KindName(Kind: TPointerKind): UnicodeString;
begin
  case Kind of
    TPointerKind.kMouse: Result := 'mouse';
    TPointerKind.kPen: Result := 'pen';
  else
    Result := 'touch';
  end;
end;

{ An event of the mouse and its kin with the fields that all of them have. For the mouse the coordinates are whole
  numbers. }
function MakeEvent(Interface_: LongInt; const EventType: UnicodeString; Target: TNode; const Input: TPointerInput;
  Related: TElement): TEvent;
var
  X, Y: Double;
  IsQuiet: Boolean;
begin
  { ...enter and ...leave are only for those that listen there }
  IsQuiet := (Copy(EventType, Length(EventType) - 4, 5) = 'enter') or
    (Copy(EventType, Length(EventType) - 4, 5) = 'leave');
  Result := TEvent.CreateOf(Interface_, EventType, not IsQuiet, not IsQuiet and (EventType <> 'pointercancel') and
    (EventType <> 'gotpointercapture') and (EventType <> 'lostpointercapture'), not IsQuiet);
  Result.IsTrusted := True;
  Result.RelatedTarget := Related;
  X := Input.X;
  Y := Input.Y;
  if WindowOf(Target) <> nil then
    FromPage(WindowOf(Target), X, Y);
  Result.Fields.PutObj('view', WindowOf(Target));
  if Interface_ = iMouseEvent then
  begin
    X := Floor(X);
    Y := Floor(Y);
    Result.Fields.PutNumber('screenX', Floor(Input.X));
    Result.Fields.PutNumber('screenY', Floor(Input.Y));
  end
  else
  begin
    Result.Fields.PutNumber('screenX', Input.X);
    Result.Fields.PutNumber('screenY', Input.Y);
  end;
  Result.Fields.PutNumber('clientX', X);
  Result.Fields.PutNumber('clientY', Y);
  Result.Fields.PutNumber('button', Input.Button);
  Result.Fields.PutNumber('buttons', Input.Buttons);
  PutModifiers(Result, Input.Modifiers);
end;

{ Fires a pointer event. False if a script cancelled it. }
function SendPointer(const EventType: UnicodeString; Target: TNode; Pointer_: TPointer; const Input: TPointerInput;
  Related: TElement = nil): Boolean;
var
  E: TEvent;
  Pressure: Double;
begin
  E := MakeEvent(iPointerEvent, EventType, Target, Input, Related);
  E.Fields.PutNumber('pointerId', Pointer_.Id);
  E.Fields.PutText('pointerType', KindName(Input.Kind));
  PutFlag(E, 'isPrimary', Pointer_.IsPrimary);
  { A mouse always presses with one half, and with nothing if no button is down. }
  if EventType <> 'pointercancel' then
  begin
    E.Fields.PutNumber('width', Input.Width);
    E.Fields.PutNumber('height', Input.Height);
    Pressure := Input.Pressure;
    if Input.Buttons = 0 then
      Pressure := 0
    else if (Pressure = 0) or (Input.Kind = TPointerKind.kMouse) then
      Pressure := 0.5;
    E.Fields.PutNumber('pressure', Pressure);
    E.Fields.PutNumber('tangentialPressure', Input.TangentialPressure);
    E.Fields.PutNumber('tiltX', Input.TiltX);
    E.Fields.PutNumber('tiltY', Input.TiltY);
    E.Fields.PutNumber('twist', Input.Twist);
  end;
  if (EventType = 'pointermove') and Pointer_.HasLast then
  begin
    E.Fields.PutNumber('movementX', Input.X - Pointer_.LastX);
    E.Fields.PutNumber('movementY', Input.Y - Pointer_.LastY);
  end;
  Result := Target.DispatchEvent(E);
end;

{ Fires an event of the mouse. Count: how many clicks it is, for detail. }
function SendMouse(const EventType: UnicodeString; Target: TNode; const Input: TPointerInput; Count: LongInt = 0;
  Related: TElement = nil; Pointer_: TPointer = nil): Boolean;
var
  E: TEvent;
  Shown: TPointerInput;
begin
  Shown := Input;
  if Shown.Button < 0 then
    Shown.Button := 0;
  E := MakeEvent(iMouseEvent, EventType, Target, Shown, Related);
  if Count > 0 then
    E.Fields.PutNumber('detail', Count);
  if (EventType = 'mousemove') and (Pointer_ <> nil) and Pointer_.HasLast then
  begin
    E.Fields.PutNumber('movementX', Input.X - Pointer_.LastX);
    E.Fields.PutNumber('movementY', Input.Y - Pointer_.LastY);
  end;
  Result := Target.DispatchEvent(E);
end;

{ click, auxclick and contextmenu, which are pointer events since not long ago, but with whole numbers as coordinates. }
function SendClick(const EventType: UnicodeString; Target: TNode; Pointer_: TPointer; const Input: TPointerInput;
  Count: LongInt): Boolean;
var
  E: TEvent;
begin
  E := MakeEvent(iPointerEvent, EventType, Target, Input, nil);
  E.Fields.PutNumber('clientX', Floor(E.Fields.FieldNumber('clientX')));
  E.Fields.PutNumber('clientY', Floor(E.Fields.FieldNumber('clientY')));
  E.Fields.PutNumber('screenX', Floor(Input.X));
  E.Fields.PutNumber('screenY', Floor(Input.Y));
  E.Fields.PutNumber('pointerId', Pointer_.Id);
  E.Fields.PutText('pointerType', KindName(Input.Kind));
  if Count > 0 then
    E.Fields.PutNumber('detail', Count);
  Result := Target.DispatchEvent(E);
end;

{ --- over, out, enter and leave --- }

type
  TSender = procedure(const EventType: UnicodeString; Target: TNode; Related: TElement) is nested;

{ The pointer goes from one element to another. First out at the old one, then leave from the inside to the outside at
  all that it is no longer in, then over at the new one, and enter from the outside to the inside. Send is the procedure
  that fires one of them. }
procedure CrossBoundary(const Before, After: TPlace; const Prefix: UnicodeString; Send: TSender);
var
  Old, New_: TElement;
  First, I, J: LongInt;
  OldChain, NewChain: TNodes;
begin
  Old := Before.Target;
  New_ := After.Target;
  if (Old = New_) and not Before.WasRemoved then
    Exit;
  First := 0;
  while (First < Length(Before.Chain)) and not Before.Chain[First].IsConnected do
    Inc(First);
  OldChain := Copy(Before.Chain, First, MaxInt);
  NewChain := After.Chain;
  { Both chains end at the document. What they have in common at that end is not left or entered. }
  I := Length(OldChain);
  J := Length(NewChain);
  while (I > 0) and (J > 0) and (OldChain[I - 1] = NewChain[J - 1]) do
  begin
    Dec(I);
    Dec(J);
  end;
  if (Old <> nil) and not Before.WasRemoved then
    Send(Prefix + 'out', Old, New_);
  for First := 0 to I - 1 do
    if OldChain[First].IsConnected then
      Send(Prefix + 'leave', OldChain[First], New_);
  if (New_ <> nil) and New_.IsConnected then
    Send(Prefix + 'over', New_, Old);
  for First := J - 1 downto 0 do
    if NewChain[First].IsConnected then
      Send(Prefix + 'enter', NewChain[First], Old);
end;

{ Fires those events for pointer... These have no button. }
procedure MovePointerTo(Pointer_: TPointer; const Place: TPlace; const Input: TPointerInput);
var
  Before: TPlace;

  procedure Send(const EventType: UnicodeString; Target: TNode; Related: TElement);
  var
    Quiet: TPointerInput;
  begin
    Quiet := Input;
    Quiet.Button := -1;
    SendPointer(EventType, Target, Pointer_, Quiet, Related);
  end;

begin
  Before := Pointer_.Over;
  Pointer_.Over := Place;
  CrossBoundary(Before, Place, 'pointer', Send);
end;

{ What :hover fits. Styles are looked at again after a change. }
procedure SetHover(Document: TDocument; Element: TElement);
begin
  if Document <> nil then
    Document.HoverElement := Element;
end;

{ What :active fits. }
procedure SetPressed(Element, Before: TElement);
begin
  if Before <> nil then
    Before.GetDocument.ActiveElement := nil;
  if Element <> nil then
    Element.GetDocument.ActiveElement := Element;
end;

{ Fires the same for mouse..., and sets :hover on the way, also for the frames around the page. }
procedure MoveMouseTo(Pointer_: TPointer; const Place: TPlace; const Input: TPointerInput; IsHeard: Boolean);
var
  Before: TPlace;
  Old, New_: TElement;
  Frame: TFrame;

  procedure Send(const EventType: UnicodeString; Target: TNode; Related: TElement);
  begin
    if IsHeard then
      SendMouse(EventType, Target, Input, 0, Related);
  end;

begin
  Before := Pointer_.MouseOver;
  Pointer_.MouseOver := Place;
  Old := Before.Target;
  New_ := Place.Target;
  if Old <> New_ then
  begin
    if (Old <> nil) and ((New_ = nil) or (Old.GetDocument <> New_.GetDocument)) then
      SetHover(Old.GetDocument, nil);
    if New_ <> nil then
    begin
      SetHover(New_.GetDocument, New_);
      Frame := WindowOf(New_).Frame;
      while (Frame <> nil) and (Frame.Owner <> nil) do
      begin
        SetHover(Frame.Owner.GetDocument, Frame.Owner);
        Frame := Frame.Parent;
      end;
    end;
  end;
  CrossBoundary(Before, Place, 'mouse', Send);
end;

{ --- capture --- }

{ setPointerCapture only notes a wish. Before the next event this carries it out, and tells who has the pointer now and
  who has it no longer. }
procedure ProcessCapture(Pointer_: TPointer; const Input: TPointerInput);
var
  Old: TElement;
  Quiet: TPointerInput;
begin
  Quiet := Input;
  Quiet.Button := -1;
  if Pointer_.Captured = Pointer_.WantsCapture then
    Exit;
  Old := Pointer_.Captured;
  Pointer_.Captured := nil;
  if Old <> nil then
    if Old.IsConnected then
      SendPointer('lostpointercapture', Old, Pointer_, Quiet)
    else
      SendPointer('lostpointercapture', Old.GetDocument, Pointer_, Quiet);
  if (Pointer_.WantsCapture <> nil) and not Pointer_.WantsCapture.IsConnected then
    Pointer_.WantsCapture := nil;
  Pointer_.Captured := Pointer_.WantsCapture;
  if Pointer_.Captured <> nil then
    SendPointer('gotpointercapture', Pointer_.Captured, Pointer_, Quiet);
end;

{ The pointer that a script names by its number. }
function PointerOfCall(C: TCall): TPointer;
var
  Window: TDOMWindow;
  State: TInputState;
  I: LongInt;
begin
  Window := WindowOf(TElement(C.This));
  if (Window <> nil) and Window.IsShown then
  begin
    State := StateOf(Window.Frame.Root);
    for I := 0 to High(State.Pointers) do
      if State.Pointers[I].Id = C.Int(0) then
        Exit(State.Pointers[I]);
  end;
  Result := nil;
  if C.Member.Code <> Element_hasPointerCapture then
    C.Throw(TDOMExceptionCode.kNotFoundError, 'No active pointer with the given id is found.');
end;

{ Only a pointer that is down can be captured. }
procedure SetCapture(C: TCall);
var
  P: TPointer;
begin
  P := PointerOfCall(C);
  if P = nil then
    Exit;
  if not TElement(C.This).IsConnected then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'InvalidStateError')
  else if P.IsDown then
    P.WantsCapture := TElement(C.This);
end;

procedure ReleaseCapture(C: TCall);
var
  P: TPointer;
begin
  P := PointerOfCall(C);
  if (P <> nil) and (P.WantsCapture = C.This) then
    P.WantsCapture := nil;
end;

procedure HasCapture(C: TCall);
var
  P: TPointer;
begin
  P := PointerOfCall(C);
  C.ReturnFlag((P <> nil) and (P.WantsCapture = C.This));
end;

{ --- touch events --- }

{ One finger as scripts see it. }
function TouchOf(Pointer_: TPointer; Target: TElement): TTouch;
var
  X, Y: Double;
  Window: TDOMWindow;
  Scroll: TPointF;
begin
  Result := TTouch.Create;
  X := Pointer_.Last.X;
  Y := Pointer_.Last.Y;
  Window := WindowOf(Target);
  Scroll := TPointF.Create(0, 0);
  if Window <> nil then
  begin
    FromPage(Window, X, Y);
    Scroll := ScrollPositionOf(Window.Document);
  end;
  Result.Fields.PutNumber('identifier', Pointer_.DeviceId);
  Result.Fields.PutObj('target', Target);
  Result.Fields.PutNumber('screenX', Pointer_.Last.X);
  Result.Fields.PutNumber('screenY', Pointer_.Last.Y);
  Result.Fields.PutNumber('clientX', X);
  Result.Fields.PutNumber('clientY', Y);
  Result.Fields.PutNumber('pageX', X + Scroll.X);
  Result.Fields.PutNumber('pageY', Y + Scroll.Y);
  Result.Fields.PutNumber('radiusX', Pointer_.Last.Width / 2);
  Result.Fields.PutNumber('radiusY', Pointer_.Last.Height / 2);
  Result.Fields.PutNumber('force', Max(Pointer_.Last.Pressure, 0));
end;

{ Fires an event touch... It always goes to the element where the finger went down, and has three lists: all fingers,
  those that began at the same element, and the one that this is about. }
function SendTouch(const EventType: UnicodeString; State: TInputState; Pointer_: TPointer; Cancelable: Boolean):
  Boolean;
var
  E: TEvent;
  All, Same, Changed: TTouchList;
  I: LongInt;
  T: TTouch;
begin
  Result := True;
  if (Pointer_.TouchTarget = nil) or (WindowOf(Pointer_.TouchTarget) = nil) then
    Exit;
  All := TTouchList.Create;
  Same := TTouchList.Create;
  Changed := TTouchList.Create;
  for I := 0 to High(State.Pointers) do
  begin
    if (State.Pointers[I].Kind = TPointerKind.kMouse) or (State.Pointers[I].TouchTarget = nil) then
      Continue;
    T := TouchOf(State.Pointers[I], State.Pointers[I].TouchTarget);
    if State.Pointers[I] = Pointer_ then
      Changed.Items := Changed.Items + [T];
    if not State.Pointers[I].IsDown then
      Continue;
    All.Items := All.Items + [T];
    if State.Pointers[I].TouchTarget = Pointer_.TouchTarget then
      Same.Items := Same.Items + [T];
  end;
  { If no listener says that it may cancel it, the event cannot be cancelled, and the page can scroll at once. }
  if (EventType = 'touchstart') or (EventType = 'touchmove') then
    Cancelable := Cancelable and (Pointer_.TouchTarget.HasBlockingListenersOnPath('touchstart') or
      Pointer_.TouchTarget.HasBlockingListenersOnPath('touchmove'));
  E := TEvent.CreateOf(iTouchEvent, EventType, True, Cancelable, True);
  E.IsTrusted := True;
  E.Fields.PutObj('view', WindowOf(Pointer_.TouchTarget));
  E.Fields.PutObj('touches', All);
  E.Fields.PutObj('targetTouches', Same);
  E.Fields.PutObj('changedTouches', Changed);
  PutModifiers(E, Pointer_.Last.Modifiers);
  Result := Pointer_.TouchTarget.DispatchEvent(E);
end;

{ new Touch(...). }
procedure NewTouch(C: TCall);
var
  T: TTouch;
begin
  T := TTouch.Create;
  T.Fields := C.Args[0]^;
  C.Return(T);
end;

procedure GetTouchField(C: TCall);
var
  Name: PAnsiChar;
begin
  Name := C.Member.Name;
  if C.Member.Code = Touch_target then
    C.Return(TTouch(C.This).Fields.FieldObj(Name))
  else
    C.ReturnNumber(TTouch(C.This).Fields.FieldNumber(Name));
end;

function LengthOfTouches(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TTouchList(Obj).Items);
end;

procedure TouchCount(C: TCall); begin C.ReturnInt(LengthOfTouches(C.This)); end;

procedure TouchItem(C: TCall);
var
  L: TTouchList;
begin
  L := TTouchList(C.This);
  if (C.Int(0) >= 0) and (C.Int(0) < Length(L.Items)) then
    C.Return(L.Items[C.Int(0)])
  else
    C.ReturnNull;
end;

{ --- scrolling --- }

{ Where a box would be after this scrolling, and whether that is another place. A box with overflow: hidden can be
  scrolled by scripts but not by a person. }
function ScrollsBy(Node: TNode; DeltaX, DeltaY: Double; out X, Y: Double): Boolean;
var
  Page: TPageLayout;
  Box: TLayoutBox;
  Fragment: TPhysicalBoxFragment;
  Style: TComputedStyle;
  Least, Most, Now_: TPointF;
  Index: LongInt;
  IsMoving: Boolean;

  function Allows(Overflow: TCSSValueID): Boolean;
  begin
    if Node is TDocument then
      Result := (Overflow <> TCSSValueID.kHidden) and (Overflow <> TCSSValueID.kClip)
    else
      Result := (Overflow = TCSSValueID.kScroll) or (Overflow = TCSSValueID.kAuto);
  end;

begin
  Result := False;
  Page := LaidOut(Node);
  if Page = nil then
    Exit;
  Style := nil;
  if Node is TDocument then
  begin
    Fragment := Page.Result_.Box;
    if TDocument(Node).DocumentElement <> nil then
      Style := TComputedStyle(TDocument(Node).DocumentElement.Style);
  end
  else
  begin
    Box := ScrollBoxOf(TElement(Node));
    if Box = nil then
      Exit;
    Index := Page.FirstPiece(Box);
    if Index < 0 then
      Exit;
    Fragment := Page.Piece(Index).Fragment;
    Style := Box.Style;
  end;
  if (Fragment = nil) or (Style = nil) then
    Exit;
  GetScrollRange(Fragment, Least, Most);
  { if it is moving already, what comes is added to where it is going }
  Now_ := ScrollTargetOf(Node, IsMoving);
  X := Now_.X;
  Y := Now_.Y;
  if Allows(Style.OverflowX) then
    X := EnsureRange(X + DeltaX, Least.X, Most.X);
  if Allows(Style.OverflowY) then
    Y := EnsureRange(Y + DeltaY, Least.Y, Most.Y);
  Result := (X <> Now_.X) or (Y <> Now_.Y);
end;

{ Scrolls the nearest box around a node that can still go that way; then the page, and then what is around its frame. }
function ScrollFrom(Node: TNode; DeltaX, DeltaY: Double; Way: TPersonScrolls): Boolean;

  { True if it is moving that way, or was already }
  function Moves(Box: TNode): Boolean;
  var
    X, Y: Double;
    Target: TPointF;
    IsMoving: Boolean;
  begin
    if ScrollsBy(Box, DeltaX, DeltaY, X, Y) then
    begin
      if not PersonScrollsSmoothly or (Way = TPersonScrolls.kAtOnce) then ScrollNow(Box, X, Y)
      else if Way = TPersonScrolls.kWithWheel then ScrollSmoothly(Box, X, Y, TScrollType.kMouseWheel)
      else ScrollSmoothly(Box, X, Y, TScrollType.kKeyboard);
      Exit(True);
    end;
    { It is on its way to its end already. What more is asked of it does not go to the box around it, or the whole page
      would jump whenever a list in it comes to its end. }
    Target := ScrollTargetOf(Box, IsMoving);
    Result := IsMoving and (Target <> ScrollPositionOf(Box));
  end;

var
  Window: TDOMWindow;
begin
  Window := WindowOf(Node);
  while Node <> nil do
  begin
    if (Node is TElement) and (Node <> Node.GetDocument.DocumentElement) and Moves(Node) then Exit(True);
    Node := FlatParent(Node);
  end;
  if Window = nil then Exit(False);
  if Moves(Window.Document) then Exit(True);
  Result := (Window.Frame <> nil) and (Window.Frame.Owner <> nil) and
    ScrollFrom(Window.Frame.Owner, DeltaX, DeltaY, Way);
  { then the page around it may scroll, which is in another process }
  if (Window.Frame <> nil) and (Window.Frame.Owner = nil) and (Window.Frame.Parent <> nil) and
    Assigned(ScrollLeaves) then
    ScrollLeaves(Window.Frame, DeltaX, DeltaY, Way);
end;

{ the one that all others of this process are in }
function PageOf(Frame: TFrame): TFrame;
begin
  Result := Frame.Root;
end;

{ how far a place is outside of the stretch from Least to Most, and with which sign }
function BeyondEdge(Place, Least, Most: Double): Double;
const
  { in one step }
  kSmallest = 4;
  kLargest = 100;
begin
  if Place < Least then
    Result := -EnsureRange(Least - Place, kSmallest, kLargest)
  else if Place > Most then
    Result := EnsureRange(Place - Most, kSmallest, kLargest)
  else
    Result := 0;
end;

{ Somebody marks text and has gone beyond the edge of what can be seen with the mouse. Then that is scrolled, further
  at once the further the mouse is outside, and all is marked up to the edge. This goes on for as long as the button is
  down and there is something left to scroll, also if the mouse rests. After Chromium's
  core/page/autoscroll_controller. }
procedure TInputState.ScrollAndMark;
const
  { milliseconds until the next step }
  kStep = 30;
var
  Window: TDOMWindow;
  Page: TPageLayout;
  Node: TNode;
  Rect: TRectF;
  Place: TPlace;
  X, Y, DeltaX, DeltaY, NewX, NewY: Double;
begin
  IsScrollDue := False;
  if not IsMarking or IsDragging or (PressTarget = nil) or not PressTarget.IsConnected then
    Exit;
  Window := WindowOf(PressTarget);
  if (Window = nil) or (Window.Frame = nil) then
    Exit;
  Page := LaidOut(PressTarget);
  if Page = nil then
    Exit;
  X := LastInput.X;
  Y := LastInput.Y;
  FromPage(Window, X, Y);
  { the innermost box that can still go that way }
  Node := PressTarget;
  while Node <> nil do
  begin
    Rect := TRectF.Create(0, 0, Page.Size.Width, Page.Size.Height);
    if Node is TElement then
      if (Node = Window.Document.DocumentElement) or (ScrollBoxOf(TElement(Node)) = nil) then
        Rect := Default(TRectF)
      else
        Rect.Intersect(BoundingClientRect(TElement(Node)));
    if not Rect.IsEmpty then
    begin
      DeltaX := BeyondEdge(X, Rect.X, Rect.Right - 1);
      DeltaY := BeyondEdge(Y, Rect.Y, Rect.Bottom - 1);
      if ((DeltaX <> 0) or (DeltaY <> 0)) and ScrollsBy(Node, DeltaX, DeltaY, NewX, NewY) then
      begin
        if Node is TElement then
          ScrollElementTo(TElement(Node), NewX, NewY)
        else
          ScrollWindowTo(Window, NewX, NewY);
        X := EnsureRange(X, Rect.X, Rect.Right - 1);
        Y := EnsureRange(Y, Rect.Y, Rect.Bottom - 1);
        ToPage(Window, X, Y);
        Place := PlaceAt(PageOf(Window.Frame), X, Y);
        if Place.Target <> nil then
          MarksText(Place.Target, Place.X, Place.Y, 0, LastInput.Modifiers);
        IsScrollDue := True;
        PostMethod(Self, ScrollAndMark, kStep);
        Exit;
      end;
    end;
    Node := FlatParent(Node);
  end;
end;

{ --- press and release --- }

{ Gives the focus to what was pressed: the nearest element that can have it, or none. The place is noted for the tab
  key. }
procedure FocusByPress(Target: TElement);
var
  E, Other: TElement;
  Window: TDOMWindow;
begin
  Window := WindowOf(Target);
  if Window = nil then
    Exit;
  E := Target;
  while E <> nil do
  begin
    if (E.AuthorShadowRoot <> nil) and E.AuthorShadowRoot.DelegatesFocus then
    begin
      { a click within one that has the focus in it leaves it there }
      if (E.GetDocument.FocusedElement <> nil) and E.ShadowIncludes(E.GetDocument.FocusedElement) then
        Exit;
      Other := FocusDelegate(E);
      if Other <> nil then
      begin
        Focus(Other, TFocusKind.kMouse);
        Exit;
      end;
    end
    else if IsFocusable(E) then
      Break;
    E := FlatParentElement(E);
  end;
  SetStartOfTab(Target);
  if FocusedWindow <> Window then
    SetFocusedWindow(Window);
  if E <> nil then
    Focus(E, TFocusKind.kMouse)
  else
    SetFocusedElement(Window.Document, nil, TFocusKind.kMouse);
end;

{ A button of the mouse goes down, or a tap is taken as that. Counts the clicks, fires mousedown, moves the focus, and
  begins to mark text or gets ready for dragging. }
procedure Press(State: TInputState; Pointer_: TPointer; const Input: TPointerInput; Target: TElement);
var
  Now_: Int64;
  Wanted: Boolean;
begin
  Now_ := LoopTime div 1000;
  if (Input.Button = State.ClickButton) and (Now_ - State.ClickTime <= kDoubleClickTime) and
    (Abs(Input.X - State.ClickX) <= kDoubleClickDistance) and (Abs(Input.Y - State.ClickY) <= kDoubleClickDistance) and
    (State.Clicks > 0) then
    Inc(State.Clicks)
  else
    State.Clicks := 1;
  State.ClickButton := Input.Button;
  State.ClickTime := Now_;
  State.ClickX := Input.X;
  State.ClickY := Input.Y;
  State.PressTarget := Target;
  State.PressInput := Input;
  State.MayDrag := False;
  if Input.Button = 0 then
    SetPressed(Target, Target.GetDocument.ActiveElement);
  { False if a script has cancelled mousedown: then there is no focus and nothing is marked. }
  Wanted := Pointer_.NoMouse or SendMouse('mousedown', Target, Input, State.Clicks);
  if Wanted and not Pointer_.NoMouse and Target.IsConnected then
  begin
    FocusByPress(Target);
    State.MayDrag := (Input.Button = 0) and (State.Clicks = 1) and Assigned(StartsDrag);
    State.IsMarking := (Input.Button = 0) and Assigned(MarksText) and Target.IsConnected;
    if State.IsMarking then
      MarksText(Target, Pointer_.Over.X, Pointer_.Over.Y, State.Clicks, Input.Modifiers);
    if (Input.Button = 0) and Assigned(PressesControl) and Target.IsConnected then
      State.Held := PressesControl(Target, Pointer_.Over.X, Pointer_.Over.Y, Input.Modifiers);
    if State.Held <> nil then
    begin
      State.MayDrag := False;
      State.IsMarking := False;
    end;
  end;
  if (Input.Button = 2) and Target.IsConnected then
    if SendClick('contextmenu', Target, Pointer_, Input, 0) and Assigned(OpensMenu) and Target.IsConnected then
      OpensMenu(PageOf(WindowOf(Target).Frame), Target, Input.X, Input.Y);
end;

{ A click belongs to the nearest element that has in it both the place where the button went down and the one where it
  went up. }
function CommonElement(A, B: TElement): TElement;
var
  E: TElement;
begin
  if (A = nil) or (B = nil) or not A.IsConnected or (A.GetDocument <> B.GetDocument) then
    Exit(nil);
  while A <> nil do
  begin
    E := B;
    while E <> nil do
    begin
      if E = A then
        Exit(A);
      E := FlatParentElement(E);
    end;
    A := FlatParentElement(A);
  end;
  Result := nil;
end;

{ The button goes up: mouseup, and then click, dblclick or auxclick. }
procedure Release(State: TInputState; Pointer_: TPointer; const Input: TPointerInput; Target, CaptureTarget: TElement);
var
  Clicked: TElement;
begin
  if (Input.Button = 0) and (State.PressTarget <> nil) then
    SetPressed(nil, State.PressTarget);
  State.IsMarking := False;
  State.MayDrag := False;
  if (Input.Button = 0) and (State.Held <> nil) then
  begin
    ReleasesControl(State.Held);
    State.Held := nil;
  end;
  if not Pointer_.NoMouse then
    SendMouse('mouseup', Target, Input, State.Clicks);
  { where one has it all, it also has the click }
  if CaptureTarget <> nil then
    Clicked := CaptureTarget
  else
    Clicked := CommonElement(State.PressTarget, Target);
  State.PressTarget := nil;
  if (Clicked = nil) or not Clicked.IsConnected then
    Exit;
  if Input.Button = 0 then
  begin
    SendClick('click', Clicked, Pointer_, Input, State.Clicks);
    if (State.Clicks = 2) and Clicked.IsConnected then
      SendMouse('dblclick', Clicked, Input, 2);
  end
  else
    if SendClick('auxclick', Clicked, Pointer_, Input, State.Clicks) and (Input.Button = 1) and Clicked.IsConnected and
      Assigned(MiddleClicked) then
      MiddleClicked(Clicked, MakeEvent(iPointerEvent, 'auxclick', Clicked, Input, nil));
end;

{ --- the pointer --- }

{ The element that an input is for: the one that has captured the pointer, or what is under it. }
function TargetOf(Pointer_: TPointer; Page: TFrame; const Input: TPointerInput; out Place: TPlace): TElement;
begin
  if (Pointer_.WantsCapture <> nil) and not Pointer_.WantsCapture.IsConnected then
    Pointer_.WantsCapture := nil;
  ProcessCapture(Pointer_, Input);
  if Pointer_.Captured <> nil then
    Place := PlaceOfTarget(Pointer_.Captured, Input.X, Input.Y)
  else
    Place := PlaceAt(Page, Input.X, Input.Y);
  Result := Place.Target;
end;

{ For the next movement. }
procedure Remember(Pointer_: TPointer; const Input: TPointerInput);
begin
  Pointer_.LastX := Input.X;
  Pointer_.LastY := Input.Y;
  Pointer_.HasLast := True;
end;

{ A script had nothing against the movement, so it may be the beginning of a drag. True if it is, or could still become
  one. }
function TryDrag(Page: TFrame; State: TInputState; Pointer_: TPointer; const Input: TPointerInput): Boolean;
var
  Quiet: TPointerInput;
begin
  Result := False;
  if not State.MayDrag then
    Exit;
  case StartsDrag(Page, State.PressInput, Input) of
    TDragStart.kNone: State.MayDrag := False;
    TDragStart.kNotYet: Result := True;
    TDragStart.kRefused:
    begin
      State.MayDrag := False;
      Result := True;
    end;
    { From here on the pointer is gone as far as the page is concerned: it hears pointercancel, and then only events of
      the drag. }
    TDragStart.kStarted:
    begin
      Result := True;
      State.MayDrag := False;
      State.IsMarking := False;
      { what is pressed is not clicked any more }
      if State.PressTarget <> nil then
        SetPressed(nil, State.PressTarget);
      State.PressTarget := nil;
      State.Clicks := 0;
      Quiet := Input;
      Quiet.Button := -1;
      if Pointer_.Captured <> nil then
        SendPointer('pointercancel', Pointer_.Captured, Pointer_, Quiet)
      else if Pointer_.Over.Target <> nil then
        SendPointer('pointercancel', Pointer_.Over.Target, Pointer_, Quiet);
      Pointer_.IsDown := False;
      Pointer_.DownTarget := nil;
      Pointer_.WantsCapture := nil;
      ProcessCapture(Pointer_, Quiet);
      MovePointerTo(Pointer_, Default(TPlace), Quiet);
      State.IsDragging := True;
      DragMoves(Page, Input);
    end;
  end;
end;

{ For the escape key. }
function CancelDrag(Page: TFrame): Boolean;
var
  State: TInputState;
begin
  State := StateOf(Page);
  Result := State.IsDragging;
  if not Result then
    Exit;
  State.IsDragging := False;
  DragEnds(Page, State.PressInput, False);
end;

{ The order is: pointer events, then touch events for a finger, or mouse events for the others. }
{ Those that it was over hear that it is not there any more. Whoever has captured it keeps it. }
procedure PointerLeaves(Page: TFrame; const Input: TPointerInput);
var
  State: TInputState;
  P: TPointer;
begin
  State := StateOf(Page);
  P := State.PointerOf(Input);
  P.Last := Input;
  ProcessCapture(P, Input);
  if (P.Captured <> nil) or State.IsDragging then
    Exit;
  MovePointerTo(P, Default(TPlace), Input);
  MoveMouseTo(P, Default(TPlace), Input, not P.NoMouse);
end;

procedure PointerMoves(Page: TFrame; const Input: TPointerInput);
var
  State: TInputState;
  P: TPointer;
  Place: TPlace;
  Target: TElement;
  IsWanted: Boolean;
begin
  State := StateOf(Page);
  P := State.PointerOf(Input);
  P.Last := Input;
  { Something is dragged: then nobody else hears of the movement. }
  if State.IsDragging and (P.Kind = TPointerKind.kMouse) then
  begin
    DragMoves(Page, Input);
    Remember(P, Input);
    Exit;
  end;
  { The finger scrolls. Scripts see nothing of that but the event scroll. }
  if (P.Kind = TPointerKind.kTouch) and P.IsScrolling then
  begin
    if P.DownTarget <> nil then
      ScrollFrom(P.DownTarget, P.LastX - Input.X, P.LastY - Input.Y);
    Remember(P, Input);
    Exit;
  end;
  Target := TargetOf(P, Page, Input, Place);
  MovePointerTo(P, Place, Input);
  Target := P.Over.Target;
  if Target = nil then
  begin
    Remember(P, Input);
    Exit;
  end;
  SendPointer('pointermove', Target, P, Input);
  if P.Kind = TPointerKind.kTouch then
  begin
    IsWanted := True;
    if P.IsDown then
      IsWanted := SendTouch('touchmove', State, P, True) and not P.IsHeld;
    if P.IsDown and IsWanted and not P.HasScrolled and (Max(Abs(Input.X - P.DownX), Abs(Input.Y - P.DownY)) > kSlop) and
      (P.DownTarget <> nil) then
    begin
      P.HasScrolled := True;
      { from now on it is a scrolling, which scripts do not see }
      if ScrollFrom(P.DownTarget, P.LastX - Input.X, P.LastY - Input.Y) then
      begin
        P.IsScrolling := True;
        SendPointer('pointercancel', Target, P, Input);
        P.WantsCapture := nil;
        ProcessCapture(P, Input);
        MovePointerTo(P, Default(TPlace), Input);
      end;
    end;
  end
  else
  begin
    MoveMouseTo(P, P.Over, Input, not P.NoMouse);
    Target := P.MouseOver.Target;
    if (Target <> nil) and not P.NoMouse and P.IsPrimary then
    begin
      IsWanted := SendMouse('mousemove', Target, Input, 0, nil, P);
      if State.Held <> nil then
      begin
        Place := PlaceOfTarget(State.Held, Input.X, Input.Y);
        if WindowOf(State.Held) <> nil then MovesControl(State.Held, Target, Place.X, Place.Y);
      end
      else if IsWanted and P.IsDown and TryDrag(Page, State, P, Input) then
        { nothing is marked by that }
      else if State.IsMarking and Assigned(MarksText) and Target.IsConnected then
      begin
        State.LastInput := Input;
        if not State.IsScrollDue then
        begin
          MarksText(Target, P.Over.X, P.Over.Y, 0, Input.Modifiers);
          State.ScrollAndMark;
        end;
      end;
    end;
  end;
  Remember(P, Input);
end;

{ The first button of a mouse is pointerdown, each further one only a pointermove; mousedown comes for each of them. }
procedure PointerGoesDown(Page: TFrame; const Input: TPointerInput);
var
  State: TInputState;
  P: TPointer;
  Place: TPlace;
  Target: TElement;
  Quiet: TPointerInput;
begin
  State := StateOf(Page);
  P := State.PointerOf(Input);
  P.Last := Input;
  if State.IsDragging and (P.Kind = TPointerKind.kMouse) then
    Exit;
  Target := TargetOf(P, Page, Input, Place);
  MovePointerTo(P, Place, Input);
  if P.Kind <> TPointerKind.kTouch then
    MoveMouseTo(P, P.Over, Input, not P.NoMouse);
  Target := P.Over.Target;
  if Target = nil then
    Exit;
  if P.Kind <> TPointerKind.kTouch then
    NoteUserAction(WindowOf(Target));
  if P.IsDown then
    { another button of the same mouse }
    SendPointer('pointermove', Target, P, Input)
  else
  begin
    P.IsDown := True;
    P.DownTarget := Target;
    P.DownX := Input.X;
    P.DownY := Input.Y;
    P.IsScrolling := False;
    P.HasScrolled := False;
    P.IsHeld := False;
    if P.Kind = TPointerKind.kTouch then
      P.WantsCapture := Target;
    { Whoever cancels pointerdown does not want events of the mouse until the button is up again. }
    P.NoMouse := not SendPointer('pointerdown', Target, P, Input) and P.IsPrimary;
    if Target.IsConnected and (WindowOf(Target) <> nil) then
      RememberPress(Target, P.Over.X, P.Over.Y);
  end;
  if P.Kind = TPointerKind.kTouch then
  begin
    P.TouchTarget := P.DownTarget;
    P.IsHeld := not SendTouch('touchstart', State, P, True);
  end
  else if P.IsPrimary then
  begin
    Quiet := Input;
    Target := P.Over.Target;
    if (Target <> nil) and Target.IsConnected then
      Press(State, P, Quiet, Target);
  end;
  Remember(P, Input);
end;

{ Ends what PointerGoesDown has begun. }
procedure PointerGoesUp(Page: TFrame; const Input: TPointerInput);
var
  State: TInputState;
  P: TPointer;
  Place: TPlace;
  Target, Down, Captured: TElement;
  Tap: TPointerInput;
  IsTap: Boolean;
begin
  State := StateOf(Page);
  P := State.PointerOf(Input);
  P.Last := Input;
  if State.IsDragging and (P.Kind = TPointerKind.kMouse) then
  begin
    if Input.Button = 0 then
    begin
      State.IsDragging := False;
      DragEnds(Page, Input, True);
    end;
    Remember(P, Input);
    Exit;
  end;
  if not P.IsDown then
    Exit;
  { The end of a scrolling is told to nobody. }
  if P.IsScrolling then
  begin
    State.Forget(P);
    Exit;
  end;
  Target := TargetOf(P, Page, Input, Place);
  MovePointerTo(P, Place, Input);
  if P.Kind <> TPointerKind.kTouch then
    MoveMouseTo(P, P.Over, Input, not P.NoMouse);
  Target := P.Over.Target;
  Down := P.DownTarget;
  Captured := P.Captured;
  if Target <> nil then
    if Input.Buttons <> 0 then
      SendPointer('pointermove', Target, P, Input)
    else
    begin
      if P.Kind = TPointerKind.kTouch then
        NoteUserAction(WindowOf(Target));
      SendPointer('pointerup', Target, P, Input);
      if (Down <> nil) and Target.IsConnected and (WindowOf(Target) <> nil) then
        LightDismiss(Target, P.Over.X, P.Over.Y);
    end;
  if P.Kind = TPointerKind.kTouch then
  begin
    P.IsDown := False;
    IsTap := SendTouch('touchend', State, P, True) and not P.IsHeld and not P.HasScrolled and P.IsPrimary;
    P.WantsCapture := nil;
    ProcessCapture(P, Input);
    MovePointerTo(P, Default(TPlace), Input);
    Remember(P, Input);
    { A tap is a mouse that comes, moves, and clicks once. }
    if IsTap then
    begin
      Place := PlaceAt(Page, Input.X, Input.Y);
      Target := Place.Target;
      if Target <> nil then
      begin
        Tap := Input;
        Tap.Button := 0;
        P.Over := Place;
        MoveMouseTo(P, Place, Tap, not P.NoMouse);
        if not P.NoMouse and Target.IsConnected then
          SendMouse('mousemove', Target, Tap);
        Tap.Buttons := 1;
        if Target.IsConnected then
          Press(State, P, Tap, Target);
        Tap.Buttons := 0;
        if Target.IsConnected then
          Release(State, P, Tap, Target, nil);
      end;
    end;
    State.Forget(P);
    Exit;
  end;
  if (Target <> nil) and Target.IsConnected and P.IsPrimary then
    Release(State, P, Input, Target, Captured);
  { The last button is up: whoever had captured the pointer loses it, and the element that is really under it hears
    that. }
  if Input.Buttons = 0 then
  begin
    P.IsDown := False;
    P.NoMouse := False;
    P.DownTarget := nil;
    P.WantsCapture := nil;
    if P.Captured <> nil then
    begin
      ProcessCapture(P, Input);
      Place := PlaceAt(Page, Input.X, Input.Y);
      MovePointerTo(P, Place, Input);
      MoveMouseTo(P, Place, Input, True);
    end;
  end;
  Remember(P, Input);
end;

{ The system has taken the finger away, for example for a gesture of its own. }
procedure PointerIsCanceled(Page: TFrame; const Input: TPointerInput);
var
  State: TInputState;
  P: TPointer;
  Target: TElement;
begin
  State := StateOf(Page);
  P := State.PointerOf(Input);
  P.Last := Input;
  if not P.IsScrolling then
  begin
    Target := P.Over.Target;
    if P.Captured <> nil then
      Target := P.Captured;
    if Target <> nil then
      SendPointer('pointercancel', Target, P, Input);
    P.IsDown := False;
    SendTouch('touchcancel', State, P, False);
    P.WantsCapture := nil;
    ProcessCapture(P, Input);
    MovePointerTo(P, Default(TPlace), Input);
  end;
  State.Forget(P);
end;

{ Fires the event wheel, and scrolls if no script has cancelled it. With Control held it would change the size of the
  page, which is not done here. }
procedure WheelTurns(Page: TFrame; X, Y, DeltaX, DeltaY: Double; Modifiers: TModifiers; IsPrecise: Boolean);
const
  kWays: array[Boolean] of TPersonScrolls = (TPersonScrolls.kWithWheel, TPersonScrolls.kAtOnce);
var
  Input: TPointerInput;
  Target: TElement;
  E: TEvent;
begin
  Target := PlaceAt(Page, X, Y).Target;
  if Target = nil then
    Exit;
  Input := PointerInput(TPointerKind.kMouse, X, Y);
  Input.Button := 0;
  Input.Modifiers := Modifiers;
  E := MakeEvent(iWheelEvent, 'wheel', Target, Input, nil);
  E.Cancelable := Target.HasBlockingListenersOnPath('wheel') or Target.HasBlockingListenersOnPath('mousewheel');
  E.Fields.PutNumber('deltaX', DeltaX);
  E.Fields.PutNumber('deltaY', DeltaY);
  E.Fields.PutNumber('wheelDeltaX', -DeltaX * 3);
  E.Fields.PutNumber('wheelDeltaY', -DeltaY * 3);
  if Target.DispatchEvent(E) and Target.IsConnected and not (TModifier.kControl in Modifiers) then
    ScrollFrom(Target, DeltaX, DeltaY, kWays[IsPrecise]);
end;

{ --- what scripts find in events --- }

{ Listeners of the whole page for these events do not hold up scrolling unless they say so (with passive: false):
  Chromium's way to keep scrolling smooth. }
function IsQuietByDefault(Target: TEventTarget; const EventType: UnicodeString): Boolean;
var
  D: TDocument;
begin
  if (EventType <> 'wheel') and (EventType <> 'mousewheel') and (EventType <> 'touchstart') and
    (EventType <> 'touchmove') then
    Exit(False);
  if Target.IsWindow or (Target is TDocument) then
    Exit(True);
  if not (Target is TElement) then
    Exit(False);
  D := TElement(Target).GetDocument;
  Result := (D <> nil) and ((D.DocumentElement = Target) or (D.Body = Target));
end;

{ A control that is disabled does not get clicks. }
function IsDisabledControl(Target: TEventTarget): Boolean;
begin
  Result := (Target is TElement) and (IsFormControl(TElement(Target)) or IsFormCustom(TElement(Target))) and
    not (TElement(Target).HTMLTag in [kOutputTag, kFieldsetTag]) and IsActuallyDisabled(TElement(Target));
end;

{ How far the page of the event is scrolled. }
function ScrollOfView(E: TEvent): TPointF;
var
  View: TScriptWrappable;
begin
  View := E.Fields.FieldObj('view');
  Result := TPointF.Create(0, 0);
  if (View is TDOMWindow) and TDOMWindow(View).IsShown and (TDOMWindow(View).Document <> nil) then
    Result := ScrollPositionOf(TDOMWindow(View).Document);
end;

{ pageX and pageY count from the beginning of the page. }
procedure MousePage(C: TCall);
var
  E: TEvent;
begin
  E := TEvent(C.This);
  if C.Member.Code = MouseEvent_pageX then
    C.ReturnNumber(E.Fields.FieldNumber('clientX') + ScrollOfView(E).X)
  else
    C.ReturnNumber(E.Fields.FieldNumber('clientY') + ScrollOfView(E).Y);
end;

{ offsetX and offsetY count from the corner within the border of the target. They are worked out when somebody asks, not
  when the event happens. }
procedure MouseOffset(C: TCall);
var
  E: TEvent;
  Box: TLayoutObject;
  Page: TPageLayout;
  R: TRectF;
  Index: LongInt;
  X, Y: Double;
begin
  E := TEvent(C.This);
  X := E.Fields.FieldNumber('clientX');
  Y := E.Fields.FieldNumber('clientY');
  Box := nil;
  if (E.Target is TElement) and TElement(E.Target).IsConnected and (WindowOf(TElement(E.Target)) <> nil) then
    Box := BoxOf(TElement(E.Target));
  if Box <> nil then
  begin
    Page := LaidOut(TElement(E.Target));
    R := BoundingClientRect(TElement(E.Target));
    X := X - R.X;
    Y := Y - R.Y;
    Index := Page.FirstPiece(Box);
    if (Index >= 0) and (Page.Piece(Index).Fragment <> nil) then
    begin
      X := X - Page.Piece(Index).Fragment.Border.Left.ToFloat;
      Y := Y - Page.Piece(Index).Fragment.Border.Top.ToFloat;
    end;
  end
  else
  begin
    X := X + ScrollOfView(E).X;
    Y := Y + ScrollOfView(E).Y;
  end;
  if (C.Member.Code = MouseEvent_offsetX) or (C.Member.Code = MouseEvent_layerX) then
    C.ReturnNumber(X)
  else
    C.ReturnNumber(Y);
end;

{ fromElement and toElement, after the names in Internet Explorer: "out" goes to the related element. }
procedure MouseFromTo(C: TCall);
var
  E: TEvent;
  IsOut: Boolean;
  T: TEventTarget;
begin
  E := TEvent(C.This);
  { after the names in MSIE: out goes to the related one }
  IsOut := (E.EventType = 'mouseout') or (E.EventType = 'mouseleave');
  if (C.Member.Code = MouseEvent_toElement) = IsOut then
    T := E.RelatedTarget
  else
    T := E.Target;
  if T is TNode then
    C.Return(T)
  else
    C.ReturnNull;
end;

{ Browsers join movements that come quickly. Here each comes alone, so the list has the event itself. }
procedure GetPointerEvents(C: TCall);
var
  P: PIdlValue;
  List: TTagged;
  I: LongInt;
  E: TEvent;
begin
  E := TEvent(C.This);
  List := NewArray([]);
  if C.Member.Code = PointerEvent_getCoalescedEvents then
    P := E.Fields.Field('coalescedEvents')
  else
    P := E.Fields.Field('predictedEvents');
  if P <> nil then
    for I := 0 to High(P.Items) do
      ArrayPush(List, C.Realm.Wrap(P.Items[I].Obj))
  else if (C.Member.Code = PointerEvent_getCoalescedEvents) and E.IsTrusted and (E.EventType = 'pointermove') then
    ArrayPush(List, C.Realm.Wrap(E));
  C.ReturnValue(List);
end;

{ A script that makes such an event gives an array, which becomes a list here. }
procedure GetTouches(C: TCall);
var
  P: PIdlValue;
  List: TTouchList;
  I: LongInt;
begin
  P := TEvent(C.This).Fields.Field(C.Member.Name);
  if (P <> nil) and (P.Obj is TTouchList) then
  begin
    C.Return(P.Obj);
    Exit;
  end;
  { a script made the event, with an array }
  List := TTouchList.Create;
  if P <> nil then
  begin
    SetLength(List.Items, Length(P.Items));
    for I := 0 to High(P.Items) do
      List.Items[I] := TTouch(P.Items[I].Obj);
  end;
  TEvent(C.This).Fields.PutObj(C.Member.Name, List);
  C.Return(List);
end;

procedure RegisterInput;
const
  kTouchFields: array[0..11] of LongInt = (Touch_identifier, Touch_target, Touch_screenX, Touch_screenY, Touch_clientX,
    Touch_clientY, Touch_pageX, Touch_pageY, Touch_radiusX, Touch_radiusY, Touch_rotationAngle, Touch_force);
var
  I: LongInt;
begin
  StopsPresses := IsDisabledControl;
  IsPassiveByDefault := IsQuietByDefault;
  Method(Element_setPointerCapture, SetCapture);
  Method(Element_releasePointerCapture, ReleaseCapture);
  Method(Element_hasPointerCapture, HasCapture);
  Getter(MouseEvent_pageX, MousePage);
  Getter(MouseEvent_pageY, MousePage);
  Getter(MouseEvent_offsetX, MouseOffset);
  Getter(MouseEvent_offsetY, MouseOffset);
  Getter(MouseEvent_layerX, MouseOffset);
  Getter(MouseEvent_layerY, MouseOffset);
  Getter(MouseEvent_fromElement, MouseFromTo);
  Getter(MouseEvent_toElement, MouseFromTo);
  Method(PointerEvent_getCoalescedEvents, GetPointerEvents);
  Method(PointerEvent_getPredictedEvents, GetPointerEvents);
  Method(Touch_constructor, NewTouch);
  for I := 0 to High(kTouchFields) do
    Getter(kTouchFields[I], GetTouchField);
  Getter(TouchEvent_touches, GetTouches);
  Getter(TouchEvent_targetTouches, GetTouches);
  Getter(TouchEvent_changedTouches, GetTouches);
  Getter(TouchList_length, TouchCount);
  Method(TouchList_item, TouchItem);
  SpecialHandlers(iTouchList).Length := LengthOfTouches;
  SpecialHandlers(iTouchList).Item := TouchItem;
end;

end.
