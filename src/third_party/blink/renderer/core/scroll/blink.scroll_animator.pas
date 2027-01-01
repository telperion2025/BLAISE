{ blink.scroll_animator - moves what is scrolled from picture to picture, and tells the page about it. After Chromium
  150's third_party/blink/renderer/core/scroll/: scroll_animator.*, scroll_animator_base.*,
  programmatic_scroll_animator.*, scroll_animator_compositor_coordinator.* and
    parts of scrollable_area.cc. Copyright (C)
  2010-2015 Google Inc. All rights reserved. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/chromium.txt.

  There are two ways to scroll. ScrollNow does it at once: a scroll bar that is dragged, a finger, and scripts that say
  nothing else. ScrollSmoothly needs a moment, so that the eye can follow: the wheel, the keys, and scripts or styles
  that ask for it with "smooth". Each frame then
    asks the curve where it should be by now. A computer that needs long for
  a picture so gets fewer steps, but it takes no longer.

  What is different here:
  - One object does it for all boxes of a page. In Chromium each box has an animator for the person and one for scripts.
  - There is no second thread that would go on scrolling while a script is busy. }
unit blink.scroll_animator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  v8.objects, gfx.geometry, blink.dom, cc.scroll_offset_animation_curve;

var
  { May what somebody does with the wheel and the keys take a moment? The browser says yes. Tests that look at the page
    right after a key do not. What scripts ask for is not meant. }
  PersonScrollsSmoothly: Boolean = False;

{ To this place at once. What was still moving stops. False if it was there already }
function ScrollNow(Node: TNode; X, Y: Double): Boolean;
{ The same in a moment. If the same kind is moving it already, it goes on to the new place. False if it is there already }
function ScrollSmoothly(Node: TNode; X, Y: Double; Kind: TScrollType): Boolean;
{ Where it is going to be: the wheel adds to that, and not to where it just is. IsMoving: a person moves it }
function ScrollTargetOf(Node: TNode; out IsMoving: Boolean): TPointF;
{ What is in Node has moved by that much, and so Node does too: it goes on showing the same. What moves it goes on from
  there. False if it is at its end already }
function ScrollAlong(Node: TNode; const By: TPointF): Boolean;
{ does anything move it? }
function IsScrolling(Node: TNode): Boolean;
{ does the style of the node say "scroll-behavior: smooth"? }
function IsScrolledSmoothly(Node: TNode): Boolean;
{ A promise for the end of the movement, which is over already if nothing moves. Node may be nil }
function PromiseOfScroll(Node: TNode): TTagged;
{ To be called once, after the others that want to know of frames }
procedure RegisterScrolling;

implementation

uses
  v8.roots, v8.promise, blink.heap, blink.script_wrappable, blink.event, blink.v8_binding, blink.computed_style,
  blink.css_value_keywords, blink.style_engine, blink.local_frame, blink.dom_window, blink.page_layout;

type
  { one box that is on its way }
  TMovement = class(TGarbageCollected)
  public
    Node: TNode;
    Curve: TScrollOffsetAnimationCurve;
    Kind: TScrollType;
    { in seconds, by the clock of the window }
    Began: Double;
    { of scripts that wait for the end }
    Promises: array of TTagged;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { all of a window }
  TMovements = class(TScriptWrappable)
  public
    List: array of TMovement;
    procedure Trace(Visitor: TVisitor); override;
  end;

const
  kPart = 'scrolling';

var
  PreviousBeforeFrame: procedure(Window: TDOMWindow);

procedure TMovement.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Node);
  for I := 0 to High(Promises) do Visitor.TraceValue(Promises[I]);
end;

procedure TMovements.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do Visitor.Trace(List[I]);
end;

{ nil if nothing has ever moved there }
function MovementsOf(Window: TDOMWindow): TMovements; inline;
begin
  if Window = nil then Result := nil else Result := TMovements(Window.Parts[kPart]);
end;

function FindMovement(Node: TNode): TMovement;
var
  All: TMovements;
  I: SizeInt;
begin
  All := MovementsOf(WindowOf(Node));
  if All <> nil then
    for I := 0 to High(All.List) do
      if All.List[I].Node = Node then Exit(All.List[I]);
  Result := nil;
end;

{ The events come with the next frame. Those of a document go up to the window, those of an element stay with it. }
procedure Tell(Node: TNode; const EventType: UnicodeString);
var
  Window: TDOMWindow;
begin
  Window := WindowOf(Node);
  if Window <> nil then FireBeforeFrame(Window, Node, TEvent.Create(EventType, Node is TDocument));
end;

{ what scripts get at the end }
function AnswerFor(IsInterrupted: Boolean): TTagged;
begin
  Result := NewObject;
  if IsInterrupted then SetField(Result, 'interrupted', TrueValue) else SetField(Result, 'interrupted', FalseValue);
end;

{ It is where it should be, or something else has moved it. }
procedure Finish(Movement: TMovement; IsInterrupted: Boolean);

  { new objects belong to the page, although none of its scripts runs now }
  procedure Settle;
  var
    Promise: TTagged;
  begin
    for Promise in Movement.Promises do ResolvePromise(Promise, AnswerFor(IsInterrupted));
  end;

var
  All: TMovements;
  Window: TDOMWindow;
  I: SizeInt;
begin
  Window := WindowOf(Movement.Node);
  All := MovementsOf(Window);
  if All = nil then Exit;
  for I := High(All.List) downto 0 do
    if All.List[I] = Movement then Delete(All.List, I, 1);
  if (Movement.Promises <> nil) and Window.IsShown then RunInRealm(Window.Realm, Settle);
  Movement.Promises := nil;
end;

function ScrollNow(Node: TNode; X, Y: Double): Boolean;
var
  Movement: TMovement;
begin
  Movement := FindMovement(Node);
  Result := ScrollNodeTo(Node, X, Y);
  if Movement <> nil then Finish(Movement, True);
  if Result then Tell(Node, 'scroll');
  if Result or (Movement <> nil) then Tell(Node, 'scrollend');
end;

function ScrollSmoothly(Node: TNode; X, Y: Double; Kind: TScrollType): Boolean;
var
  Window: TDOMWindow;
  All: TMovements;
  Movement: TMovement;
  Now_, Target: TPointF;
  Time: Double;
begin
  Window := WindowOf(Node);
  if (Window = nil) or not LimitScroll(Node, X, Y) then Exit(False);
  Target := TPointF.Create(X, Y);
  Now_ := ScrollPositionOf(Node);
  Time := Window.Now / 1000;
  Movement := FindMovement(Node);
  if Movement <> nil then
  begin
    { on to the new place, without a jerk }
    if (Movement.Kind = Kind) and (Kind <> TScrollType.kProgrammatic) then
    begin
      Movement.Curve.UpdateTarget(Time - Movement.Began, Target);
      Exit(True);
    end;
    { a script asks for what is happening already }
    if (Movement.Kind = Kind) and (Movement.Curve.Target = Target) then Exit(True);
    Finish(Movement, True);
  end;
  if Now_ = Target then Exit(False);
  All := MovementsOf(Window);
  if All = nil then
  begin
    All := TMovements.Create;
    Window.Parts[kPart] := All;
  end;
  Movement := TMovement.Create;
  Movement.Node := Node;
  Movement.Kind := Kind;
  Movement.Began := Time;
  Movement.Curve := TScrollOffsetAnimationCurve.Create(Now_, Target, Kind);
  Insert(Movement, All.List, Length(All.List));
  RequestFrame(Window);
  Result := True;
end;

function ScrollTargetOf(Node: TNode; out IsMoving: Boolean): TPointF;
var
  Movement: TMovement;
begin
  Movement := FindMovement(Node);
  IsMoving := (Movement <> nil) and (Movement.Kind <> TScrollType.kProgrammatic);
  if IsMoving then Result := Movement.Curve.Target else Result := ScrollPositionOf(Node);
end;

function ScrollAlong(Node: TNode; const By: TPointF): Boolean;
var
  Movement: TMovement;
  Place: TPointF;
begin
  Place := ScrollPositionOf(Node);
  Result := ScrollNodeTo(Node, Place.X + By.X, Place.Y + By.Y, True);
  if not Result then Exit;
  Movement := FindMovement(Node);
  if Movement <> nil then Movement.Curve.Adjust(By);
  Tell(Node, 'scroll');
end;

function IsScrolling(Node: TNode): Boolean;
begin
  Result := FindMovement(Node) <> nil;
end;

function IsScrolledSmoothly(Node: TNode): Boolean;
var
  Style: TComputedStyle;
begin
  { for the whole page <html> says it }
  if Node is TDocument then Node := TDocument(Node).DocumentElement;
  if (Node = nil) or not Node.IsElementNode then Exit(False);
  Style := StyleOf(TElement(Node));
  Result := (Style <> nil) and (Style.ScrollBehavior = TCSSValueID.kSmooth);
end;

function PromiseOfScroll(Node: TNode): TTagged;
var
  Movement: TMovement;
begin
  Result := NewPromise;
  Movement := nil;
  if Node <> nil then Movement := FindMovement(Node);
  if (Movement = nil) or (Movement.Kind <> TScrollType.kProgrammatic) then ResolvePromise(Result, AnswerFor(False))
  else Insert(Result, Movement.Promises, Length(Movement.Promises));
end;

{ Before each picture: all go where their curves are by now. }
procedure MoveAll(Window: TDOMWindow);
var
  All: TMovements;
  Copied: array of TMovement;
  Movement: TMovement;
  Place: TPointF;
  Time: Double;
begin
  if Assigned(PreviousBeforeFrame) then PreviousBeforeFrame(Window);
  if not Window.IsShown then Exit;
  All := MovementsOf(Window);
  if (All = nil) or (All.List = nil) then Exit;
  Copied := Copy(All.List);
  for Movement in Copied do
  begin
    if not Movement.Node.IsConnected then
    begin
      Finish(Movement, True);
      Continue;
    end;
    Time := Window.FrameTime / 1000 - Movement.Began;
    Place := Movement.Curve.ValueAt(Time);
    { On the way only whole pixels: letters between two of them would look blurred, and all would be drawn anew. }
    if Time < Movement.Curve.Duration then Place := TPointF.Create(Round(Place.X), Round(Place.Y));
    if ScrollNodeTo(Movement.Node, Place.X, Place.Y) then Tell(Movement.Node, 'scroll');
    if Time < Movement.Curve.Duration then Continue;
    Finish(Movement, False);
    Tell(Movement.Node, 'scrollend');
  end;
  if All.List <> nil then RequestFrame(Window);
end;

procedure RegisterScrolling;
begin
  PreviousBeforeFrame := BeforeFrame;
  BeforeFrame := MoveAll;
end;

end.
