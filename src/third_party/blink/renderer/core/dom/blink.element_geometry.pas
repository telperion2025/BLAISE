{ blink.element_geometry - where things are, for scripts, and scrolling: what the CSSOM View module says of elements,
  documents and windows; and media queries and the object CSS. After Chromium 150's
  third_party/blink/renderer/core/: dom/element.cc, html/html_element.cc, dom/tree_scope.cc, frame/local_dom_window.cc,
  frame/dom_visual_viewport.cc, css/media_query_list.*, css/dom_window_css.cc, layout/layout_box_model_object.cc and
  scroll/scroll_into_view_util.cc. Copyright 1999-2012 Lars Knoll, Antti Koivisto, Dirk Mueller, Apple Inc. and
  others; The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt. What is different here:
  - Scrolling is never smooth: it is at its end at once. }
unit blink.element_geometry;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.dom, blink.layout_object, blink.local_frame;

{ its box in the page as it is now, or nil }
function BoxOf(Element: TElement): TLayoutObject;
{ in the window }
function BoundingClientRect(Element: TElement): TRectF;
{ the element that a click there would go to, as Scope sees it: a document or a shadow root. nil if it is outside }
function ElementFromPoint(Scope: TNode; X, Y: Double): TElement;
{ the same without looking out of shadow trees: the innermost one }
function InnermostElementAt(Document: TDocument; X, Y: Double): TElement;
{ is it there to be seen, so that it may have the focus? }
function IsFocusableByStyle(Element: TElement): Boolean;
procedure ScrollIntoView(Element: TElement; const Block, InLine_: UnicodeString);
procedure ScrollWindowTo(Window: TDOMWindow; X, Y: Double);
procedure ScrollElementTo(Element: TElement; X, Y: Double);

procedure RegisterElementGeometry;

implementation

uses
  Math, v8.objects, v8.promise, v8.roots, gfx.transform, base.strings.string_view, blink.heap, blink.atomic_string,
  blink.script_wrappable, blink.idl, blink.v8_binding, blink.event, blink.dom_geometry, blink.dom_window,
  blink.computed_style, blink.computed_style_constants, blink.computed_style_declaration, blink.css_markup,
  blink.css_parser, blink.css_parser_context, blink.css_parser_mode, blink.css_selector, blink.css_selector_parser,
  blink.css_property_value_set, blink.css_value_keywords, blink.focus_controller, blink.layout_geometry,
  blink.layout_result,
  blink.layout_style, blink.layout_unit, blink.media_query, blink.media_query_evaluator, blink.media_query_parser,
  blink.page_layout, blink.qualified_name, blink.scrollable_overflow, blink.style_engine;

type
  Kw = TCSSValueID;

  TMediaQueryList = class(TEventTarget)
  public
    Window: TDOMWindow;
    Queries: TMediaQuerySet;
    { what it was when the last event was sent, or when it was made }
    Matched: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function EventRealm: TRealm; override;
    function Matches: Boolean;
  end;

  { all of a window }
  TMediaQueryLists = class(TScriptWrappable)
  public
    List: array of TMediaQueryList;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ --- boxes --- }

function BoxOf(Element: TElement): TLayoutObject;
begin
  if not Element.IsConnected or (LaidOut(Element) = nil) then Result := nil else Result := LayoutObjectOf(Element);
end;

{ the box of an element, if it is one and was laid out }
function FragmentOf(Element: TElement; out Page: TPageLayout; out Piece: TShownPiece): TPhysicalBoxFragment;
var
  Box: TLayoutObject;
  Index: LongInt;
begin
  Result := nil;
  Box := BoxOf(Element);
  if not (Box is TLayoutBox) then Exit;
  Page := LaidOut(Element);
  Index := Page.FirstPiece(Box);
  if Index < 0 then Exit;
  Piece := Page.Piece(Index);
  Result := Piece.Fragment;
end;

function IsFocusableByStyle(Element: TElement): Boolean;
var
  Box: TLayoutObject;
begin
  Box := BoxOf(Element);
  Result := (Box <> nil) and (Box.Style.Visibility = Kw.kVisible);
end;

function BoundingClientRect(Element: TElement): TRectF;
var
  Box: TLayoutObject;
begin
  Box := BoxOf(Element);
  if Box = nil then Result := Default(TRectF) else Result := LaidOut(Element).BoundsOf(Box);
end;

function El(C: TCall): TElement; inline;
begin
  Result := TElement(C.This);
end;

procedure GetBoundingClientRect(C: TCall);
begin
  C.Return(TDOMRect.Create(BoundingClientRect(El(C))));
end;

procedure GetClientRects(C: TCall);
var
  Rects: TDOMRectList;
  Box: TLayoutObject;
  Quads: TArray<TQuadF>;
  I: SizeInt;
begin
  Rects := TDOMRectList.Create;
  Box := BoxOf(El(C));
  if Box <> nil then
  begin
    Quads := LaidOut(El(C)).QuadsOf(Box);
    SetLength(Rects.Rects, Length(Quads));
    for I := 0 to High(Quads) do Rects.Rects[I] := TDOMRect.Create(BoundsOfQuad(Quads[I]));
  end;
  C.Return(Rects);
end;

{ --- offsets --- }

function IsPositioned(Box: TLayoutObject): Boolean;
begin
  Result := Box.Style.Position <> Kw.kStatic;
end;

{ from which offsetTop and offsetLeft count }
function OffsetParentOf(Element: TElement): TElement;
var
  Box, Around: TLayoutObject;
  Node: TNode;
begin
  Result := nil;
  Box := BoxOf(Element);
  if (Box = nil) or Box.IsDocumentElement or Box.IsBody then Exit;
  if (Box.Style.Position = Kw.kFixed) and (Box.Container is TLayoutView) then Exit;
  Node := nil;
  Around := Box.Parent;
  while Around <> nil do
  begin
    Node := Around.Node;
    if (Node <> nil) and not Around.IsPseudoElement and Node.IsElementNode then
    begin
      if Node.TreeRoot.ShadowIncludes(Element) or (Node.TreeRoot = Element.TreeRoot) then
      begin
        if Around.CanContainAbsolute or TElement(Node).HasTagName(kBodyTag) then Break;
        if not IsPositioned(Box) and TElement(Node).IsHTMLElement and
          (TElement(Node).HTMLTag in [kTableTag, kTdTag, kThTag]) then
          Break;
        if Around.Style.EffectiveZoom <> Box.Style.EffectiveZoom then Break;
      end;
    end;
    Around := Around.Parent;
  end;
  if (Around <> nil) and Node.IsElementNode then Result := TElement(Node);
end;

procedure GetOffsetParent(C: TCall);
begin
  C.Return(OffsetParentOf(El(C)));
end;

{ of the corner of Element from the padding box of its offset parent }
function OffsetOf(Element: TElement; out Place: TPhysicalRect): Boolean;
var
  Page: TPageLayout;
  Box: TLayoutObject;
  Parent: TElement;
  Outer: TPhysicalRect;
  Index: LongInt;
begin
  Box := BoxOf(Element);
  Result := Box <> nil;
  if not Result then Exit;
  Page := LaidOut(Element);
  if not Page.PlaceOf(Box, Place) then
  begin
    { an empty inline is where the box with its lines is }
    Place := Default(TPhysicalRect);
    if not Page.PlaceOf(Box.ContainingBlock, Outer) then Exit;
    Place.Offset := Outer.Offset;
  end;
  if Box.IsBody or Box.IsDocumentElement then
  begin
    Place.Offset := Default(TPhysicalOffset);
    Exit;
  end;
  Parent := OffsetParentOf(Element);
  if Parent = nil then Exit;
  Box := LayoutObjectOf(Parent);
  if Box.IsBody and not IsPositioned(Box) then
  begin
    { then it counts from what the body is in }
    if Page.PlaceOf(Box.ContainingBlock, Outer) then Place.Offset := Place.Offset - Outer.Offset;
    Exit;
  end;
  if not Page.PlaceOf(Box, Outer) then Exit;
  Place.Offset := Place.Offset - Outer.Offset;
  Index := Page.FirstPiece(Box);
  if not Box.IsBody and (Page.Piece(Index).Fragment <> nil) then
    with Page.Piece(Index).Fragment do
      Place.Offset := Place.Offset - TPhysicalOffset.Create(Border.Left, Border.Top);
end;

{ without zoom }
function Unzoomed(Value: Single; Box: TLayoutObject): Single;
begin
  Result := Value / Box.Style.EffectiveZoom;
end;

function Rounded(Value: Double): Int64;
begin
  Result := Floor(Value + 0.5);
end;

procedure GetOffset(C: TCall);
var
  Place: TPhysicalRect;
  Box: TLayoutObject;
  Value: Double;
begin
  if not OffsetOf(El(C), Place) then
  begin
    C.ReturnInt(0);
    Exit;
  end;
  Box := LayoutObjectOf(El(C));
  case C.Member.Code of
    HTMLElement_offsetTop: Value := Place.Top.ToFloat;
    HTMLElement_offsetLeft: Value := Place.Left.ToFloat;
    HTMLElement_offsetWidth: Value := SnapSizeToPixel(Place.Width, Place.Left);
  else
    Value := SnapSizeToPixel(Place.Height, Place.Top);
  end;
  C.ReturnInt(Rounded(Unzoomed(Value, Box)));
end;

{ --- client sizes and scrolling --- }

function ScrollingElementOf(Document: TDocument): TElement;
var
  Body, Html: TElement;
begin
  if not Document.InQuirksMode then Exit(Document.DocumentElement);
  Body := Document.Body;
  if (Body = nil) or not Body.HasTagName(kBodyTag) then Exit(nil);
  { one that scrolls by itself is not the one that scrolls the page }
  Html := Document.DocumentElement;
  if (LaidOut(Document) <> nil) and (LayoutObjectOf(Body) <> nil) and (LayoutObjectOf(Html) <> nil) and
    (LayoutObjectOf(Body).Style.OverflowX <> Kw.kVisible) and
    (LayoutObjectOf(Body).Style.OverflowX <> Kw.kClip) and
    (LayoutObjectOf(Html).Style.OverflowX <> Kw.kVisible) and
    (LayoutObjectOf(Html).Style.OverflowX <> Kw.kClip) then
    Exit(nil);
  Result := Body;
end;

procedure GetScrollingElement(C: TCall);
begin
  C.Return(ScrollingElementOf(TDocument(C.This)));
end;

{ clientWidth and clientHeight of it are those of the window }
function IsViewportElement(Element: TElement): Boolean;
var
  Document: TDocument;
begin
  Document := Element.GetDocument;
  if Document.InQuirksMode then Result := Element = Document.Body else Result := Element = Document.DocumentElement;
end;

procedure GetClient(C: TCall);
var
  Page: TPageLayout;
  Piece: TShownPiece;
  Fragment: TPhysicalBoxFragment;
  Value: Double;
  IsTable: Boolean;
  Size: TPhysicalSize;
begin
  if IsViewportElement(El(C)) and ((C.Member.Code = Element_clientWidth) or (C.Member.Code = Element_clientHeight)) then
  begin
    Page := LaidOut(El(C));
    if Page <> nil then
    begin
      if C.Member.Code = Element_clientWidth then C.ReturnInt(Page.Size.Width) else C.ReturnInt(Page.Size.Height);
      Exit;
    end;
  end;
  Fragment := FragmentOf(El(C), Page, Piece);
  if (Fragment = nil) or Fragment.LayoutObject.IsInline and not Fragment.LayoutObject.IsAtomicInline then
  begin
    C.ReturnInt(0);
    Exit;
  end;
  IsTable := Fragment.IsTable;
  Size := Fragment.Size;
  if not IsTable then
  begin
    Size.Width := Size.Width - Fragment.Border.Left - Fragment.Border.Right;
    Size.Height := Size.Height - Fragment.Border.Top - Fragment.Border.Bottom;
  end;
  case C.Member.Code of
    Element_clientTop: Value := Fragment.Border.Top.ToFloat;
    Element_clientLeft: Value := Fragment.Border.Left.ToFloat;
    Element_clientWidth: Value := Size.Width.ToFloat;
  else
    Value := Size.Height.ToFloat;
  end;
  C.ReturnInt(Rounded(Unzoomed(Value, Fragment.LayoutObject)));
end;

procedure GetScrollSize(C: TCall);
var
  Page: TPageLayout;
  Piece: TShownPiece;
  Fragment: TPhysicalBoxFragment;
  Whole: TPhysicalRect;
  IsWidth: Boolean;
  Client, Value: TLayoutUnit;
begin
  IsWidth := C.Member.Code = Element_scrollWidth;
  if ScrollingElementOf(El(C).GetDocument) = El(C) then
  begin
    Page := LaidOut(El(C));
    if Page = nil then
    begin
      C.ReturnInt(0);
      Exit;
    end;
    Whole := ScrollableOverflowOf(Page.Result_.Box);
    if IsWidth then C.ReturnInt(Max(Page.Size.Width, SnapSizeToPixel(Whole.Width, Whole.Left)))
    else C.ReturnInt(Max(Page.Size.Height, SnapSizeToPixel(Whole.Height, Whole.Top)));
    Exit;
  end;
  Fragment := FragmentOf(El(C), Page, Piece);
  if Fragment = nil then
  begin
    C.ReturnInt(0);
    Exit;
  end;
  Whole := ScrollableOverflowOf(Fragment);
  if IsWidth then
  begin
    Client := Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right;
    if HasLeftOverflow(Fragment) then Value := Fragment.Size.Width - Fragment.Border.Right - Whole.Left
    else Value := Whole.Right - Fragment.Border.Left;
  end
  else
  begin
    Client := Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom;
    if HasTopOverflow(Fragment) then Value := Fragment.Size.Height - Fragment.Border.Bottom - Whole.Top
    else Value := Whole.Bottom - Fragment.Border.Top;
  end;
  if Value < Client then Value := Client;
  C.ReturnInt(Rounded(Unzoomed(Value.ToFloat, Fragment.LayoutObject)));
end;

{ the events come with the next frame }
procedure TellScrolled(Target: TNode);
var
  Window: TDOMWindow;
  IsDocument: Boolean;
begin
  Window := WindowOf(Target);
  if Window = nil then Exit;
  IsDocument := Target is TDocument;
  FireBeforeFrame(Window, Target, TEvent.Create('scroll', IsDocument));
  FireBeforeFrame(Window, Target, TEvent.Create('scrollend', IsDocument));
end;

procedure ScrollWindowTo(Window: TDOMWindow; X, Y: Double);
begin
  if Window.Document = nil then Exit;
  if ScrollNodeTo(Window.Document, X, Y) then TellScrolled(Window.Document);
end;

procedure ScrollElementTo(Element: TElement; X, Y: Double);
begin
  if ScrollNodeTo(Element, X, Y) then TellScrolled(Element);
end;

function Finite(Value: Double): Double;
begin
  if IsNan(Value) or IsInfinite(Value) then Result := 0 else Result := Value;
end;

{ which node has the scroll position of an element. nil if it does not scroll }
function ScrollNodeOf(Element: TElement): TNode;
begin
  if not Element.IsConnected or (LaidOut(Element) = nil) then Exit(nil);
  if ScrollingElementOf(Element.GetDocument) = Element then Exit(Element.GetDocument);
  if ScrollBoxOf(Element) = nil then Result := nil else Result := Element;
end;

procedure GetScroll(C: TCall);
var
  Node: TNode;
begin
  Node := ScrollNodeOf(El(C));
  if Node = nil then C.ReturnInt(0)
  else if C.Member.Code = Element_scrollTop then C.ReturnNumber(ScrollPositionOf(Node).Y)
  else C.ReturnNumber(ScrollPositionOf(Node).X);
end;

procedure SetScroll(C: TCall);
var
  Node: TNode;
  Now: TPointF;
begin
  Node := ScrollNodeOf(El(C));
  if Node = nil then Exit;
  Now := ScrollPositionOf(Node);
  if C.Member.Code = Element_scrollTop then Now.Y := Finite(C.Number(0)) else Now.X := Finite(C.Number(0));
  if ScrollNodeTo(Node, Now.X, Now.Y) then TellScrolled(Node);
end;

{ where to, from the arguments of scrollTo and scrollBy }
function TargetOf(C: TCall; const Now: TPointF; IsBy: Boolean): TPointF;

  procedure Take(IsThere: Boolean; Value: Double; var Coordinate: Single);
  begin
    if not IsThere then Exit;
    if IsBy then Coordinate := Coordinate + Finite(Value) else Coordinate := Finite(Value);
  end;

begin
  Result := Now;
  if C.Count >= 2 then
  begin
    Take(True, C.Number(0), Result.X);
    Take(True, C.Number(1), Result.Y);
  end
  else if C.Has(0) then
  begin
    if C.Args[0].Field('left') <> nil then Take(True, C.Args[0].FieldNumber('left'), Result.X);
    if C.Args[0].Field('top') <> nil then Take(True, C.Args[0].FieldNumber('top'), Result.Y);
  end;
end;

procedure ReturnScrolled(C: TCall);
var
  Promise, Answer: TTagged;
begin
  Answer := NewObject;
  SetField(Answer, 'interrupted', FalseValue);
  Promise := NewPromise;
  ResolvePromise(Promise, Answer);
  C.ReturnValue(Promise);
end;

procedure ScrollElement(C: TCall);
var
  Node: TNode;
  Place: TPointF;
begin
  Node := ScrollNodeOf(El(C));
  if Node <> nil then
  begin
    Place := TargetOf(C, ScrollPositionOf(Node), C.Member.Code = Element_scrollBy);
    if ScrollNodeTo(Node, Place.X, Place.Y) then TellScrolled(Node);
  end;
  ReturnScrolled(C);
end;

procedure ScrollWindow(C: TCall);
var
  Window: TDOMWindow;
  Place: TPointF;
begin
  Window := TDOMWindow(C.This);
  if (Window.Document <> nil) and (LaidOut(Window.Document) <> nil) then
  begin
    Place := TargetOf(C, ScrollPositionOf(Window.Document), C.Member.Code = Window_scrollBy);
    ScrollWindowTo(Window, Place.X, Place.Y);
  end;
  ReturnScrolled(C);
end;

procedure ScrollIntoView(Element: TElement; const Block, InLine_: UnicodeString);

  { how far something from First to Last must go to be from Low to High as Where says }
  function Way(const Where: UnicodeString; First, Last, Low_, High_: Double): Double;
  begin
    if Where = 'start' then Result := First - Low_
    else if Where = 'end' then Result := Last - High_
    else if Where = 'center' then Result := (First + Last) / 2 - (Low_ + High_) / 2
    else if (First >= Low_) and (Last <= High_) or (First < Low_) and (Last > High_) then Result := 0
    else if (First < Low_) and (Last - First <= High_ - Low_) or (Last > High_) and (Last - First > High_ - Low_) then
      Result := First - Low_
    else Result := Last - High_;
  end;

var
  Box, Around: TLayoutObject;
  Page: TPageLayout;
  Rect, Shown: TRectF;
  Node: TNode;
  Now: TPointF;
  Index: LongInt;
  Fragment: TPhysicalBoxFragment;
  X, Y: Double;
  Owner: TElement;
begin
  Box := BoxOf(Element);
  if Box = nil then Exit;
  Page := LaidOut(Element);
  Around := Box;
  repeat
    Around := Around.Container;
    if Around = nil then Break;
    if not (Around is TLayoutBox) or not (TLayoutBox(Around).IsScrollContainer or (Around is TLayoutView)) then
      Continue;
    Node := Around.Node;
    if Around is TLayoutView then
    begin
      Node := Element.GetDocument;
      Shown := TRectF.Create(0, 0, Page.Size.Width, Page.Size.Height);
    end
    else
    begin
      Index := Page.FirstPiece(Around);
      if (Index < 0) or (Node = nil) then Continue;
      Fragment := Page.Piece(Index).Fragment;
      Shown := BoundsOfQuad(Page.Piece(Index).Quad);
      Shown := TRectF.Create(Shown.X + Fragment.Border.Left.ToFloat, Shown.Y + Fragment.Border.Top.ToFloat,
        Shown.Width - (Fragment.Border.Left + Fragment.Border.Right).ToFloat,
        Shown.Height - (Fragment.Border.Top + Fragment.Border.Bottom).ToFloat);
    end;
    Rect := Page.BoundsOf(Box);
    Y := Way(Block, Rect.Y, Rect.Bottom, Shown.Y, Shown.Bottom);
    X := Way(InLine_, Rect.X, Rect.Right, Shown.X, Shown.Right);
    Now := ScrollPositionOf(Node);
    if ScrollNodeTo(Node, Now.X + X, Now.Y + Y) then
    begin
      TellScrolled(Node);
      Page.UpdateLayout;
    end;
  until Around is TLayoutView;
  { and the frame in the page around it }
  if (WindowOf(Element) = nil) or (WindowOf(Element).Frame = nil) then Exit;
  Owner := WindowOf(Element).Frame.Owner;
  if Owner <> nil then ScrollIntoView(Owner, 'nearest', 'nearest');
end;

procedure ScrollElementIntoView(C: TCall);
var
  Block, InLine_: UnicodeString;
begin
  Block := 'start';
  InLine_ := 'nearest';
  if C.Has(0) then
    if C.Args[0].Kind = TIdlKind.kBoolean then
    begin
      if not C.Flag(0) then Block := 'end';
    end
    else
    begin
      if C.Args[0].Field('block') <> nil then Block := C.Args[0].FieldText('block');
      if C.Args[0].Field('inline') <> nil then InLine_ := C.Args[0].FieldText('inline');
      if Block = 'auto' then Block := 'start';
      if InLine_ = 'auto' then InLine_ := 'nearest';
    end;
  ScrollIntoView(El(C), Block, InLine_);
  ReturnScrolled(C);
end;

procedure ScrollIfNeeded(C: TCall);
begin
  if C.Has(0) and not C.Flag(0) then ScrollIntoView(El(C), 'nearest', 'nearest')
  else ScrollIntoView(El(C), 'center', 'center');
end;

procedure CheckVisibility(C: TCall);
var
  Box: TLayoutObject;
  Node: TElement;
  NeedsOpacity: Boolean;
begin
  Box := BoxOf(El(C));
  if Box = nil then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  if (C.Args[0].FieldFlag('checkVisibilityCSS') or C.Args[0].FieldFlag('visibilityProperty')) and
    (Box.Style.Visibility <> Kw.kVisible) then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  NeedsOpacity := C.Args[0].FieldFlag('checkOpacity') or C.Args[0].FieldFlag('opacityProperty');
  Node := El(C);
  while Node <> nil do
  begin
    if StyleOf(Node) <> nil then
      if NeedsOpacity and (StyleOf(Node).Opacity = 0) or (Node <> El(C)) and
        (StyleOf(Node).ContentVisibility = Kw.kHidden) then
      begin
        C.ReturnFlag(False);
        Exit;
      end;
    Node := FlatParentElement(Node);
  end;
  C.ReturnFlag(True);
end;

{ --- hit tests --- }

{ all at that point, the uppermost first }
function ElementsAt(Document: TDocument; X, Y: Double): TArray<TElement>;
var
  Page: TPageLayout;
  Pieces: TArray<LongInt>;
  I: SizeInt;
  Box: TLayoutObject;
  Node: TNode;
begin
  Result := nil;
  Page := LaidOut(Document);
  if (Page = nil) or (X < 0) or (Y < 0) or (X >= Page.Size.Width) or (Y >= Page.Size.Height) then Exit;
  Pieces := Page.PiecesAt(TPointF.Create(X, Y));
  for I := 0 to High(Pieces) do
  begin
    Box := Page.Piece(Pieces[I]).LayoutObject;
    while (Box <> nil) and (Box.Node = nil) do Box := Box.Parent;
    if Box = nil then Continue;
    Node := Box.Node;
    if Node is TDocument then Continue;
    if not Node.IsElementNode then Node := FlatParentElement(Node);
    if Node = nil then Continue;
    if (Result <> nil) and (Result[High(Result)] = Node) then Continue;
    if IsInert(Node) then Continue;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := TElement(Node);
  end;
  if Document.DocumentElement <> nil then
    if (Result = nil) or (Result[High(Result)] <> Document.DocumentElement) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := Document.DocumentElement;
    end;
end;

function InnermostElementAt(Document: TDocument; X, Y: Double): TElement;
var
  Elements: TArray<TElement>;
begin
  Elements := ElementsAt(Document, X, Y);
  if Elements = nil then Result := nil else Result := Elements[0];
end;

{ as Scope sees it. nil if it is not within that }
function SeenFrom(Scope: TNode; Element: TElement): TElement;
begin
  Result := TElement(Element.Retargeted(Scope));
  while (Result <> nil) and (Result.TreeRoot <> Scope) do
    if Scope.ShadowIncludes(Result) then Result := Result.ShadowHost else Result := nil;
end;

function ElementFromPoint(Scope: TNode; X, Y: Double): TElement;
var
  Elements: TArray<TElement>;
  I: SizeInt;
begin
  Result := nil;
  Elements := ElementsAt(Scope.GetDocument, X, Y);
  for I := 0 to High(Elements) do
  begin
    Result := SeenFrom(Scope, Elements[I]);
    if Result <> nil then Exit;
  end;
end;

procedure GetElementFromPoint(C: TCall);
begin
  C.Return(ElementFromPoint(TNode(C.This), C.Number(0), C.Number(1)));
end;

procedure GetElementsFromPoint(C: TCall);
var
  Elements: TArray<TElement>;
  Seen: array of TScriptWrappable;
  Element: TElement;
  I, J: SizeInt;
  IsNew: Boolean;
begin
  Elements := ElementsAt(TNode(C.This).GetDocument, C.Number(0), C.Number(1));
  Seen := nil;
  for I := 0 to High(Elements) do
  begin
    Element := SeenFrom(TNode(C.This), Elements[I]);
    if Element = nil then Continue;
    IsNew := True;
    for J := 0 to High(Seen) do IsNew := IsNew and (Seen[J] <> Element);
    if not IsNew then Continue;
    SetLength(Seen, Length(Seen) + 1);
    Seen[High(Seen)] := Element;
  end;
  C.ReturnObjects(Seen);
end;

{ --- windows --- }

function Win(C: TCall): TDOMWindow; inline;
begin
  Result := TDOMWindow(C.This);
end;

procedure GetInnerSize(C: TCall);
var
  Size: TSize;
begin
  Size := TSize.Create(0, 0);
  if Win(C).IsShown then Size := SizeOfWindow(Win(C));
  if C.Member.Code = Window_innerWidth then C.ReturnInt(Size.Width) else C.ReturnInt(Size.Height);
end;

procedure GetWindowScroll(C: TCall);
var
  Now: TPointF;
begin
  Now := Default(TPointF);
  if (Win(C).Document <> nil) and (LaidOut(Win(C).Document) <> nil) then Now := ScrollPositionOf(Win(C).Document);
  if (C.Member.Code = Window_scrollX) or (C.Member.Code = Window_pageXOffset) then C.ReturnNumber(Now.X)
  else C.ReturnNumber(Now.Y);
end;

procedure DoNothing(C: TCall);
begin
end;

procedure GetViewport(C: TCall);
begin
  C.Return(PartOf(Win(C), iVisualViewport));
end;

procedure GetViewportValue(C: TCall);
var
  Window: TDOMWindow;
  Size: TSize;
  Now: TPointF;
begin
  Window := TWindowPart(C.This).Window;
  Size := TSize.Create(0, 0);
  Now := Default(TPointF);
  if Window.IsShown and (LaidOut(Window.Document) <> nil) then
  begin
    Size := SizeOfWindow(Window);
    Now := ScrollPositionOf(Window.Document);
  end;
  case C.Member.Code of
    VisualViewport_pageLeft: C.ReturnNumber(Now.X);
    VisualViewport_pageTop: C.ReturnNumber(Now.Y);
    VisualViewport_width: C.ReturnNumber(Size.Width);
    VisualViewport_height: C.ReturnNumber(Size.Height);
    VisualViewport_scale: if Window.IsShown then C.ReturnNumber(1) else C.ReturnNumber(0);
  else
    C.ReturnNumber(0);
  end;
end;

procedure GetComputedStyle(C: TCall);
var
  PseudoId: TPseudoId;
  Argument: TAtomicString;
  Text: UnicodeString;
begin
  PseudoId := kPseudoIdNone;
  if C.Has(1) and not C.IsNull(1) then
  begin
    Text := C.Text(1);
    if (Text <> '') and (Text[1] = ':') then PseudoId := ParsePseudoElement(Text, Argument);
  end;
  C.Return(TComputedDeclaration.Create(TElement(C.Obj(0)), PseudoId));
end;

{ --- media queries --- }

procedure TMediaQueryLists.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(List) do Visitor.Trace(List[I]);
end;

procedure TMediaQueryList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Queries);
end;

function TMediaQueryList.IdlInterface: LongInt;
begin
  Result := iMediaQueryList;
end;

function TMediaQueryList.EventRealm: TRealm;
begin
  Result := Window.Realm;
end;

function TMediaQueryList.Matches: Boolean;
var
  Evaluator: TMediaQueryEvaluator;
  Page: TPageLayout;
begin
  Result := False;
  if not Window.IsShown then Exit;
  Page := Styled(Window.Document);
  if Page = nil then Exit;
  Evaluator := TMediaQueryEvaluator.Create(Page.Engine.MediaValues);
  Result := Evaluator.Eval(Queries);
  Evaluator.Free;
end;

procedure MatchMedia(C: TCall);
var
  List: TMediaQueryList;
  All: TMediaQueryLists;
begin
  List := TMediaQueryList.Create;
  List.Window := Win(C);
  List.Queries := TMediaQueryParser.ParseMediaQuerySet(C.Text(0));
  List.Matched := List.Matches;
  All := TMediaQueryLists(Win(C).Parts['media queries']);
  if All = nil then
  begin
    All := TMediaQueryLists.Create;
    Win(C).Parts['media queries'] := All;
  end;
  SetLength(All.List, Length(All.List) + 1);
  All.List[High(All.List)] := List;
  C.Return(List);
end;

procedure GetMedia(C: TCall); begin C.ReturnText(TMediaQueryList(C.This).Queries.MediaText); end;
procedure GetMatches(C: TCall); begin C.ReturnFlag(TMediaQueryList(C.This).Matches); end;

procedure AddMediaListener(C: TCall);
begin
  if not C.IsNull(0) then TMediaQueryList(C.This).AddListener('change', C.Value(0), False);
end;

procedure RemoveMediaListener(C: TCall);
begin
  if not C.IsNull(0) then TMediaQueryList(C.This).RemoveListener('change', C.Value(0), False);
end;

{ before each frame: tells those whose answer is another now }
procedure CheckMediaQueries(Window: TDOMWindow);
var
  All: TMediaQueryLists;
  List: TMediaQueryList;
  Event: TEvent;
  I: SizeInt;
begin
  All := TMediaQueryLists(Window.Parts['media queries']);
  if All = nil then Exit;
  I := 0;
  while I < Length(All.List) do
  begin
    List := All.List[I];
    if List.Matches <> List.Matched then
    begin
      List.Matched := not List.Matched;
      Event := TEvent.CreateOf(iMediaQueryListEvent, 'change');
      Event.Fields.PutText('media', List.Queries.MediaText);
      Event.Fields.Place('matches').Int := Ord(List.Matched);
      List.DispatchEvent(Event);
    end;
    Inc(I);
  end;
end;

{ --- the size of a window --- }

type
  { what it was when somebody last looked }
  TSeenSize = class(TScriptWrappable)
  public
    Size: TSize;
  end;

procedure WatchSize(Window: TDOMWindow);
var
  Seen: TSeenSize;
begin
  if not Window.IsShown or not Window.HasListeners('resize') then
    Exit;
  if Window.Parts['size'] = nil then
  begin
    Seen := TSeenSize.Create;
    Seen.Size := SizeOfWindow(Window);
    { a window that a script has just opened gets its size once more }
    if (Window.Frame.Parent = nil) and (Window.Frame.Opener <> nil) and Window.IsInitial then
      Seen.Size := TSize.Create(-1, -1);
    Window.Parts['size'] := Seen;
  end;
  if (Window.Frame.Parent <> nil) or (TSeenSize(Window.Parts['size']).Size.Width < 0) then
    RequestFrame(Window);
end;

procedure CheckSize(Window: TDOMWindow);
var
  Seen: TSeenSize;
  Now: TSize;
begin
  Seen := TSeenSize(Window.Parts['size']);
  if (Seen = nil) or not Window.IsShown then
    Exit;
  Now := SizeOfWindow(Window);
  if Now <> Seen.Size then
  begin
    Seen.Size := Now;
    Window.Fire('resize');
  end;
  WatchSize(Window);
end;

procedure CheckWindow(Window: TDOMWindow);
begin
  CheckSize(Window);
  CheckMediaQueries(Window);
end;

{ --- CSS --- }

procedure Escape(C: TCall);
begin
  C.ReturnText(SerializeIdentifier(C.Text(0)));
end;

procedure Supports(C: TCall);
var
  Context: TCSSParserContext;
  Name, Value: UnicodeString;
  Found: TCSSPropertyValueSet;
begin
  Context := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
  if C.Count < 2 then
  begin
    C.ReturnFlag(ParseSupportsCondition(C.Text(0), Context) or ParseSupportsCondition('(' + C.Text(0) + ')', Context));
    Exit;
  end;
  Name := C.Text(0);
  Value := C.Text(1);
  { neither may reach out of its place }
  if (Pos(';', Value) > 0) or (Pos('!', Value) > 0) or (Pos(' ', Name) > 0) or (Pos(':', Name) > 0) or (Name = '') then
  begin
    C.ReturnFlag(False);
    Exit;
  end;
  Found := ParseInlineStyle(Name + ':' + Value, Context);
  C.ReturnFlag((Found <> nil) and (Found.Count > 0));
end;

procedure RegisterElementGeometry;
const
  kOffsets: array[0..3] of LongInt = (HTMLElement_offsetTop, HTMLElement_offsetLeft, HTMLElement_offsetWidth,
    HTMLElement_offsetHeight);
  kClients: array[0..3] of LongInt = (Element_clientTop, Element_clientLeft, Element_clientWidth,
    Element_clientHeight);
  kNothing: array[0..3] of LongInt = (Window_moveBy, Window_moveTo, Window_resizeBy, Window_resizeTo);
var
  Code: LongInt;
begin
  Method(Element_getBoundingClientRect, GetBoundingClientRect);
  Method(Element_getClientRects, GetClientRects);
  Getter(HTMLElement_offsetParent, GetOffsetParent);
  for Code in kOffsets do Getter(Code, GetOffset);
  for Code in kClients do Getter(Code, GetClient);
  Getter(Element_scrollWidth, GetScrollSize);
  Getter(Element_scrollHeight, GetScrollSize);
  Attribute(Element_scrollTop, GetScroll, SetScroll);
  Attribute(Element_scrollLeft, GetScroll, SetScroll);
  Method(Element_scroll, ScrollElement);
  Method(Element_scrollTo, ScrollElement);
  Method(Element_scrollBy, ScrollElement);
  Method(Element_scrollIntoView, ScrollElementIntoView);
  Method(Element_scrollIntoViewIfNeeded, ScrollIfNeeded);
  Method(Element_checkVisibility, CheckVisibility);
  Getter(Document_scrollingElement, GetScrollingElement);
  Method(DocumentOrShadowRoot_elementFromPoint, GetElementFromPoint);
  Method(DocumentOrShadowRoot_elementsFromPoint, GetElementsFromPoint);

  Getter(Window_innerWidth, GetInnerSize);
  Getter(Window_innerHeight, GetInnerSize);
  Getter(Window_scrollX, GetWindowScroll);
  Getter(Window_scrollY, GetWindowScroll);
  Getter(Window_pageXOffset, GetWindowScroll);
  Getter(Window_pageYOffset, GetWindowScroll);
  Method(Window_scroll, ScrollWindow);
  Method(Window_scrollTo, ScrollWindow);
  Method(Window_scrollBy, ScrollWindow);
  for Code in kNothing do Method(Code, DoNothing);
  Getter(Window_visualViewport, GetViewport);
  for Code := VisualViewport_offsetLeft to VisualViewport_scale do Getter(Code, GetViewportValue);
  Method(Window_getComputedStyle, GetComputedStyle);
  Method(Window_matchMedia, MatchMedia);
  Getter(MediaQueryList_media, GetMedia);
  Getter(MediaQueryList_matches, GetMatches);
  Method(MediaQueryList_addListener, AddMediaListener);
  Method(MediaQueryList_removeListener, RemoveMediaListener);
  BeforeFrame := CheckWindow;
  ListensToSize := WatchSize;
  Method(CSS_escape, Escape);
  Method(CSS_supports, Supports);
end;

end.
