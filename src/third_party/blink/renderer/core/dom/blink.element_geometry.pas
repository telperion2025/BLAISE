{ blink.element_geometry - where things are, for scripts, and scrolling: what the CSSOM View module says of elements,
  documents and windows; and media queries and the object CSS. After Chromium 150's
  third_party/blink/renderer/core/: dom/element.cc, html/html_element.cc, dom/tree_scope.cc, frame/local_dom_window.cc,
  frame/dom_visual_viewport.cc, css/media_query_list.*, css/dom_window_css.cc, layout/layout_box_model_object.cc and
  scroll/scroll_into_view_util.cc. Copyright 1999-2012 Lars Knoll, Antti Koivisto, Dirk Mueller, Apple Inc. and
  others; The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt. What is different here:
  - There is no window in the window that can be moved with two fingers. }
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
{ Block, InLine_: start, center, end, nearest, if-needed or if-hidden }
type
  TScrollWay = (kAsStyled, kInstantly, kSmoothly);
  { how far out: all pages around it, only those that its scripts may look into, or only the next box that can scroll }
  TScrollReach = (kAll, kOwnOrigin, kNearestBox);
procedure ScrollIntoView(Element: TElement; const Block, InLine_: UnicodeString; Way_: TScrollWay =
  TScrollWay.kInstantly; Reach: TScrollReach =
  TScrollReach.kAll);
{ Shows a part of what is in Element, such as the caret, by moving all boxes around it as little as possible, and Element
  itself if it scrolls. Part is where that is in the window }
procedure ScrollPartIntoView(Element: TElement; const Part: TRectF);
{ MayBeSmooth: in a moment if the style says so }
procedure ScrollWindowTo(Window: TDOMWindow; X, Y: Double; MayBeSmooth: Boolean = False);
procedure ScrollElementTo(Element: TElement; X, Y: Double);

{ Says what stands behind the members, and connects the checks before each frame. }
procedure RegisterElementGeometry;

implementation

uses
  Math, v8.objects, v8.promise, v8.roots, gfx.transform, base.strings.string_view, blink.heap, blink.atomic_string,
  blink.script_wrappable, blink.idl, blink.v8_binding, blink.event, blink.dom_geometry, blink.dom_window,
  blink.computed_style, blink.computed_style_constants, blink.computed_style_declaration, blink.css_markup,
  blink.css_parser, blink.css_parser_context, blink.css_parser_mode, blink.css_selector, blink.css_selector_parser,
  blink.css_property_value_set, blink.css_value_keywords, blink.focus_controller, blink.layout_geometry,
  blink.layout_result,
  blink.layout_style, blink.layout_unit, blink.length, blink.length_functions, blink.media_query,
  blink.media_query_evaluator,
  blink.media_query_parser,
  blink.page_layout, blink.scroll_animator, cc.scroll_offset_animation_curve, blink.property_registration,
  blink.css_syntax_definition, blink.css_variable_parser,
  blink.css_value, blink.css_unparsed_values, blink.qualified_name, blink.scrollable_overflow, blink.style_engine;

type
  Kw = TCSSValueID;

  { What matchMedia() gives: a query that can be asked again and again, and that tells when its answer changes. }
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

{ Every question about a place makes the layout new if something has changed. }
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

{ Without a box, or with visibility: hidden, it cannot have the focus. }
function IsFocusableByStyle(Element: TElement): Boolean;
var
  Box: TLayoutObject;
begin
  Box := BoxOf(Element);
  Result := (Box <> nil) and (Box.Style.Visibility = Kw.kVisible);
end;

{ An element with several boxes, such as text over some lines, gets the rectangle around all of them. Without a box all
  is 0. }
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

{ One rectangle for each box. }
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

{ The nearest element around it that is positioned; or the body; or for elements that are not positioned a cell or a
  table. Elements in shadow trees that Element may not know of are passed over. }
function OffsetParentOf(Element: TElement): TElement;
var
  Box, Around: TLayoutObject;
  Node: TNode;
begin
  Result := nil;
  Box := BoxOf(Element);
  if (Box = nil) or Box.IsDocumentElement or Box.IsBody then Exit;
  { What stands still in the window has none. }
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

{ False if the element has no box. }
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

{ Half is rounded up, also below zero. }
function Rounded(Value: Double): Int64;
begin
  Result := Floor(Value + 0.5);
end;

{ offsetTop, offsetLeft, offsetWidth and offsetHeight are whole numbers: pixels as they are on the screen, taken back to
  what they would be without zoom. }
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

{ Which element stands for the page as a whole when it is scrolled: in quirks mode that is the body. }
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

{ The root element, or the body in quirks mode. }
function IsViewportElement(Element: TElement): Boolean;
var
  Document: TDocument;
begin
  Document := Element.GetDocument;
  if Document.InQuirksMode then Result := Element = Document.Body else Result := Element = Document.DocumentElement;
end;

{ Border and size within the border. Inline boxes have none. }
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
  { The border of a table belongs to its cells. }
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

{ How large the content is, also what one has to scroll to. It is never smaller than the box. }
procedure GetScrollSize(C: TCall);
var
  Page: TPageLayout;
  Piece: TShownPiece;
  Fragment: TPhysicalBoxFragment;
  Whole: TPhysicalRect;
  IsWidth, IsToTheLeft, IsUpwards: Boolean;
  Client, Value: TLayoutUnit;
begin
  IsWidth := C.Member.Code = Element_scrollWidth;
  { For the whole page. }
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
  { Of a box that does not scroll only the direction of the text counts, and never how high it begins. }
  if (Fragment.LayoutObject is TLayoutBox) and TLayoutBox(Fragment.LayoutObject).IsScrollContainer then
  begin
    IsToTheLeft := HasLeftOverflow(Fragment);
    IsUpwards := HasTopOverflow(Fragment);
  end
  else
  begin
    IsToTheLeft := Fragment.Style.GetWritingDirection.IsFlippedX;
    IsUpwards := False;
  end;
  if IsWidth then
  begin
    Client := Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right;
    { Where lines go from right to left the content grows to the left. }
    if IsToTheLeft then Value := Fragment.Size.Width - Fragment.Border.Right - Whole.Left
    else Value := Whole.Right - Fragment.Border.Left;
  end
  else
  begin
    Client := Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom;
    if IsUpwards then Value := Fragment.Size.Height - Fragment.Border.Bottom - Whole.Top
    else Value := Whole.Bottom - Fragment.Border.Top;
  end;
  if Value < Client then Value := Client;
  C.ReturnInt(Rounded(Unzoomed(Value.ToFloat, Fragment.LayoutObject)));
end;

{ IsSmooth: in a moment, and not at once }
procedure ScrollTo(Node: TNode; X, Y: Double; IsSmooth: Boolean);
begin
  if IsSmooth then ScrollSmoothly(Node, X, Y, TScrollType.kProgrammatic) else ScrollNow(Node, X, Y);
end;

{ Events only come if it has really moved. }
procedure ScrollWindowTo(Window: TDOMWindow; X, Y: Double; MayBeSmooth: Boolean);
begin
  if Window.Document <> nil then
    ScrollTo(Window.Document, X, Y, MayBeSmooth and IsScrolledSmoothly(Window.Document));
end;

{ The same for an element. }
procedure ScrollElementTo(Element: TElement; X, Y: Double);
begin
  ScrollNow(Element, X, Y);
end;

{ NaN and infinity count as 0. }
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

{ scrollTop and scrollLeft. }
procedure GetScroll(C: TCall);
var
  Node: TNode;
begin
  Node := ScrollNodeOf(El(C));
  if Node = nil then C.ReturnInt(0)
  else if C.Member.Code = Element_scrollTop then C.ReturnNumber(ScrollPositionOf(Node).Y)
  else C.ReturnNumber(ScrollPositionOf(Node).X);
end;

{ The other coordinate stays as it is. }
procedure SetScroll(C: TCall);
var
  Node: TNode;
  Now: TPointF;
begin
  Node := ScrollNodeOf(El(C));
  if Node = nil then Exit;
  Now := ScrollPositionOf(Node);
  if C.Member.Code = Element_scrollTop then Now.Y := Finite(C.Number(0)) else Now.X := Finite(C.Number(0));
  ScrollTo(Node, Now.X, Now.Y, IsScrolledSmoothly(Node));
end;

{ Two numbers, or an object with left and top. What is not said stays. }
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

{ Since not long ago all these methods give a promise for the end of the scrolling. }
procedure ReturnScrolled(C: TCall; Node: TNode);
begin
  C.ReturnValue(PromiseOfScroll(Node));
end;

{ of the options of a method: behavior. IsSmooth(Node) then says what follows from it }
function WayOf(C: TCall): TScrollWay;
var
  Text: UnicodeString;
begin
  Result := TScrollWay.kAsStyled;
  if (C.Count >= 2) or not C.Has(0) or (C.Args[0].Kind = TIdlKind.kBoolean) or (C.Args[0].Field('behavior') = nil) then
    Exit;
  Text := C.Args[0].FieldText('behavior');
  if Text = 'smooth' then Result := TScrollWay.kSmoothly
  else if Text = 'instant' then Result := TScrollWay.kInstantly;
end;

function IsSmooth(Node: TNode; Way: TScrollWay): Boolean;
begin
  Result := (Way = TScrollWay.kSmoothly) or (Way = TScrollWay.kAsStyled) and IsScrolledSmoothly(Node);
end;

{ scroll, scrollTo and scrollBy of an element. }
procedure ScrollElement(C: TCall);
var
  Node: TNode;
  Place: TPointF;
begin
  Node := ScrollNodeOf(El(C));
  if Node <> nil then
  begin
    Place := TargetOf(C, ScrollPositionOf(Node), C.Member.Code = Element_scrollBy);
    ScrollTo(Node, Place.X, Place.Y, IsSmooth(Node, WayOf(C)));
  end;
  ReturnScrolled(C, Node);
end;

{ And those of a window. }
procedure ScrollWindow(C: TCall);
var
  Window: TDOMWindow;
  Place: TPointF;
begin
  Window := TDOMWindow(C.This);
  if (Window.Document <> nil) and (LaidOut(Window.Document) <> nil) then
  begin
    Place := TargetOf(C, ScrollPositionOf(Window.Document), C.Member.Code = Window_scrollBy);
    ScrollTo(Window.Document, Place.X, Place.Y, IsSmooth(Window.Document, WayOf(C)));
  end;
  ReturnScrolled(C, Window.Document);
end;

{ From the inside to the outside, every box around the element that can scroll does so, and then those in the page
  around the frame. scroll-margin of the element widens what is to be seen, and scroll-padding of a box makes the
  place smaller that counts as seen. }
{ HasPart: it is not Element that is to be seen, but Part, something in it. }
procedure ScrollToShow(Element: TElement; const Block, InLine_: UnicodeString; Way_: TScrollWay;
  Reach: TScrollReach; HasPart: Boolean; Part: TRectF);

  { how far something from First to Last must go to be from Low to High as Where says }
  { "nearest" moves as little as possible, and not at all if everything is to be seen, or if it is larger than the box
    and fills it. "if-needed" does so too, but what was not to be seen at all goes to the middle, and
    "if-hidden" does only that. }
  function Way(const Where: UnicodeString; IsFlipped: Boolean; First, Last, Low_, High_: Double): Double;
  begin
    if (Where = 'start') and not IsFlipped or (Where = 'end') and IsFlipped then Result := First - Low_
    else if (Where = 'start') or (Where = 'end') then Result := Last - High_
    else if (Where = 'if-hidden') and (Last > Low_) and (First < High_) then Result := 0
    else if (Where = 'center') or (Where = 'if-hidden') or (Where = 'if-needed') and ((Last <= Low_) or
      (First >= High_)) then
      Result := (First + Last) / 2 - (Low_ + High_) / 2
    else if (First >= Low_) and (Last <= High_) or (First <= Low_) and (Last >= High_) then Result := 0
    else if (First < Low_) and (Last - First <= High_ - Low_) or (Last > High_) and
      (Last - First > High_ - Low_) then
      Result := First - Low_
    else Result := Last - High_;
  end;

  { the part of a box in which something counts as seen }
  function WithoutPadding(const Shown: TRectF; Style: TComputedStyle): TRectF;

    { "auto" is nothing }
    function Padding(const Value: TLength; Size: Double): Double;
    begin
      Result := MinimumValueForLength(Value, TLayoutUnit.FromDoubleRound(Size)).ToFloat;
    end;

  var
    Left, Top: Double;
  begin
    if Style = nil then Exit(Shown);
    Left := Padding(Style.ScrollPaddingLeft, Shown.Width);
    Top := Padding(Style.ScrollPaddingTop, Shown.Height);
    Result := TRectF.Create(Shown.X + Left, Shown.Y + Top,
      Max(0.0, Shown.Width - Left - Padding(Style.ScrollPaddingRight, Shown.Width)),
      Max(0.0, Shown.Height - Top - Padding(Style.ScrollPaddingBottom, Shown.Height)));
  end;

  { the inside of a border, and of the padding too if HasPadding, in the window }
  function InsideOf(Page: TPageLayout; Index: LongInt; HasPadding: Boolean): TRectF;
  var
    Fragment: TPhysicalBoxFragment;
    Left, Top, Right, Bottom: Single;
  begin
    Fragment := Page.Piece(Index).Fragment;
    Left := Fragment.Border.Left.ToFloat;
    Top := Fragment.Border.Top.ToFloat;
    Right := Fragment.Border.Right.ToFloat;
    Bottom := Fragment.Border.Bottom.ToFloat;
    if HasPadding then
    begin
      Left := Left + Fragment.Padding.Left.ToFloat;
      Top := Top + Fragment.Padding.Top.ToFloat;
      Right := Right + Fragment.Padding.Right.ToFloat;
      Bottom := Bottom + Fragment.Padding.Bottom.ToFloat;
    end;
    Result := BoundsOfQuad(Page.Piece(Index).Quad);
    Result := TRectF.Create(Result.X + Left, Result.Y + Top, Result.Width - Left - Right,
      Result.Height - Top - Bottom);
  end;

var
  { the element, or the frame in which it is }
  Source: TElement;
  Box, Around, Last: TLayoutObject;
  Page: TPageLayout;
  { Inner: where the element is, measured from the corner of the inside of the frame. }
  Rect, Shown, Inner: TRectF;
  Style: TComputedStyle;
  Node: TNode;
  Now: TPointF;
  Index: LongInt;
  X, Y: Double;
  { Block and InLine_ as directions on the screen, and does each start at the right or at the bottom? }
  IsXFlipped, IsYFlipped: Boolean;
  { is it the box of the element itself that is looked at? }
  IsFirst: Boolean;
  WhereX, WhereY: UnicodeString;
  { how far boxes on the way will have moved when they are done }
  Ahead: TPointF;
  MarginLeft, MarginTop, MarginRight, MarginBottom: Double;

  { where the element is to be when all that has been asked for so far is done; False if there is no box }
  function Locate: Boolean;
  var
    Place: LongInt;
    Frame: TRectF;
  begin
    Result := True;
    if HasPart and (Source = Element) then Rect := Part
    else if Source = Element then Rect := Page.BoundsOf(Box)
    else
    begin
      Place := Page.FirstPiece(Box);
      if Place < 0 then Exit(False);
      Frame := InsideOf(Page, Place, True);
      Rect := TRectF.Create(Frame.X + Inner.X, Frame.Y + Inner.Y, Inner.Width, Inner.Height);
    end;
    Rect := TRectF.Create(Rect.X - Ahead.X, Rect.Y - Ahead.Y, Rect.Width, Rect.Height);
    { something without a size can be shown too }
    if Rect.Width <= 0 then Rect.Width := 1;
    if Rect.Height <= 0 then Rect.Height := 1;
  end;

begin
  Box := BoxOf(Element);
  if Box = nil then Exit;
  { The style of the element says what start and end are. }
  Style := Box.Style;
  if Style.IsHorizontalWritingMode then
  begin
    WhereX := InLine_;
    WhereY := Block;
    IsXFlipped := Style.Direction = Kw.kRtl;
    IsYFlipped := False;
  end
  else
  begin
    WhereX := Block;
    WhereY := InLine_;
    IsXFlipped := Style.IsFlippedBlocksWritingMode;
    IsYFlipped := (Style.Direction = Kw.kRtl) <> (Style.WritingMode = Kw.kSidewaysLr);
  end;
  MarginLeft := Style.ScrollMarginLeft;
  MarginTop := Style.ScrollMarginTop;
  MarginRight := Style.ScrollMarginRight;
  MarginBottom := Style.ScrollMarginBottom;
  Source := Element;
  if HasPart then
  begin
    MarginLeft := 0;
    MarginTop := 0;
    MarginRight := 0;
    MarginBottom := 0;
  end;
  Inner := Default(TRectF);
  IsFirst := HasPart;
  { once for the page of the element, and once for each page around it }
  repeat
    Ahead := TPointF.Create(0, 0);
    Page := LaidOut(Source);
    Around := Box;
    repeat
      { What stays where it is in the window does not get anywhere when the page scrolls. }
      Last := Around;
      { the element itself may be what the part is scrolled in }
      if IsFirst then IsFirst := False else Around := Around.Container;
      if Around = nil then Exit;
      if (Around is TLayoutView) and (Last.Style.Position = Kw.kFixed) then Exit;
      if not (Around is TLayoutBox) or not (TLayoutBox(Around).IsScrollContainer or (Around is TLayoutView)) then
        Continue;
      Node := Around.Node;
      if Around is TLayoutView then
      begin
        Node := Source.GetDocument;
        Shown := TRectF.Create(0, 0, Page.Size.Width, Page.Size.Height);
        { for the whole page <html> says it }
        Style := StyleOf(TDocument(Node).DocumentElement);
      end
      else
      begin
        Index := Page.FirstPiece(Around);
        if (Index < 0) or (Node = nil) then Continue;
        Shown := InsideOf(Page, Index, False);
        Style := Around.Style;
      end;
      Shown := WithoutPadding(Shown, Style);
      if not Locate then Exit;
      X := Way(WhereX, IsXFlipped, Rect.X - MarginLeft, Rect.Right + MarginRight, Shown.X, Shown.Right);
      Y := Way(WhereY, IsYFlipped, Rect.Y - MarginTop, Rect.Bottom + MarginBottom, Shown.Y, Shown.Bottom);
      Now := ScrollPositionOf(Node);
      if IsSmooth(Node, Way_) then
      begin
        { the next box must know where the element is going to be }
        X := Now.X + X;
        Y := Now.Y + Y;
        if LimitScroll(Node, X, Y) and ScrollSmoothly(Node, X, Y, TScrollType.kProgrammatic) then
          Ahead := TPointF.Create(Ahead.X + X - Now.X, Ahead.Y + Y - Now.Y);
      end
      else if ScrollNow(Node, Now.X + X, Now.Y + Y) then
      begin
        { The next box needs to know where the element is now. }
        Page.UpdateLayout;
        if Source = Element then
        begin
          Part.X := Part.X - (ScrollPositionOf(Node).X - Now.X);
          Part.Y := Part.Y - (ScrollPositionOf(Node).Y - Now.Y);
        end;
      end;
      if Reach = TScrollReach.kNearestBox then Exit;
    until Around is TLayoutView;
    { and the frame in the page around it }
    if not Locate or (WindowOf(Source) = nil) or (WindowOf(Source).Frame = nil) then Exit;
    Inner := Rect;
    Source := WindowOf(Source).Frame.Owner;
    if Source = nil then Exit;
    { A page may not find out about itself, or annoy, by making a page of others scroll. }
    if (Reach = TScrollReach.kOwnOrigin) and not WindowOf(Source).Security.MayAccess(WindowOf(Element).Security) then
      Exit;
    Box := BoxOf(Source);
  until Box = nil;
end;

procedure ScrollIntoView(Element: TElement; const Block, InLine_: UnicodeString; Way_: TScrollWay;
  Reach: TScrollReach);
begin
  ScrollToShow(Element, Block, InLine_, Way_, Reach, False, Default(TRectF));
end;

procedure ScrollPartIntoView(Element: TElement; const Part: TRectF);
begin
  ScrollToShow(Element, 'nearest', 'nearest', TScrollWay.kInstantly, TScrollReach.kAll, True, Part);
end;

{ the box around an element whose end of scrolling a script waits for: the first one that moves }
function NearestScrolled(Element: TElement): TNode;
begin
  Result := Element.ParentNode;
  while Result <> nil do
  begin
    if IsScrolling(Result) then Exit;
    Result := Result.ParentNode;
  end;
end;

{ The argument can be a flag from the old days: true is the upper edge, false the lower one. }
procedure ScrollElementIntoView(C: TCall);
var
  Block, InLine_: UnicodeString;
  Reach: TScrollReach;
begin
  Reach := TScrollReach.kOwnOrigin;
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
      if (C.Args[0].Field('container') <> nil) and (C.Args[0].FieldText('container') = 'nearest') then
        Reach := TScrollReach.kNearestBox;
      if Block = 'auto' then Block := 'start';
      if InLine_ = 'auto' then InLine_ := 'nearest';
    end;
  ScrollIntoView(El(C), Block, InLine_, WayOf(C), Reach);
  ReturnScrolled(C, NearestScrolled(El(C)));
end;

{ scrollIntoViewIfNeeded, which only Chromium and Safari have. }
procedure ScrollIfNeeded(C: TCall);
begin
  if C.Has(0) and not C.Flag(0) then ScrollIntoView(El(C), 'nearest', 'nearest')
  else ScrollIntoView(El(C), 'if-needed', 'if-needed');
end;

{ Is there a box? And if the script wants to know that too: is it visible, and not transparent? }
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

{ Text belongs to its element, and what CSS adds (::before) to the one that it stands in. The root element is always the
  last. }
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

{ Several may be seen as the same one from outside of a shadow tree. Each comes once. }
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

{ A window that is not shown has no size. }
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

{ Pages cannot move windows here. }
procedure DoNothing(C: TCall);
begin
end;

procedure GetViewport(C: TCall);
begin
  C.Return(PartOf(Win(C), iVisualViewport));
end;

{ visualViewport differs from the window only when one zooms with two fingers, which cannot be done here. }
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

{ The second argument can name a pseudo element. One that is not known gives an object without values. }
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

{ With the size and the settings of now. }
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

{ The window keeps the list alive, since somebody could wait for its event. }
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

{ An old name for addEventListener with "change". }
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

{ If somebody listens for resize, the size is remembered, and compared before each frame. }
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

{ What has to be done in each window before a frame. }
procedure CheckWindow(Window: TDOMWindow);
begin
  CheckSize(Window);
  CheckMediaQueries(Window);
end;

{ --- CSS --- }

{ CSS.escape: a text as a name in a style sheet. }
procedure Escape(C: TCall);
begin
  C.ReturnText(SerializeIdentifier(C.Text(0)));
end;

{ CSS.supports: a condition, or a name and a value. }
{ CSS.registerProperty() gets an object with name, syntax, inherits and initialValue, and does the same as a rule with
  @property. After core/css/property_registration.cc }
procedure RegisterProperty(C: TCall);
var
  Given: PIdlValue;
  Document: TDocument;
  Known: TPropertyRegistry;
  Name: TAtomicString;
  Syntax: TCSSSyntaxDefinition;
  Initial: TCSSValue;
  Data: TCSSVariableData;
begin
  Given := @C.Values[0];
  Document := DocumentOf(C.Realm);
  if not IsValidVariableName(Given^.FieldText('name')) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Custom property names must start with ''--''.');
    Exit;
  end;
  Name := TAtomicString.Create(Given^.FieldText('name'));
  if Document.ScriptProperties = nil then Document.ScriptProperties := TPropertyRegistry.Create;
  Known := TPropertyRegistry(Document.ScriptProperties);
  if Known.Find(Name) <> nil then
  begin
    C.Throw(TDOMExceptionCode.kInvalidModificationError, 'The name provided has already been registered.');
    Exit;
  end;
  if not TCSSSyntaxDefinition.ParseText(Given^.FieldText('syntax'), Syntax) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The syntax provided is not a valid custom property syntax.');
    Exit;
  end;
  Initial := nil;
  Data := nil;
  if Given^.Field('initialValue') <> nil then
  begin
    Initial := Syntax.Parse(Given^.FieldText('initialValue'), TCSSParserContext.Create(
      TCSSParserMode.kHTMLStandardMode));
    if Initial = nil then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The initial value provided does not parse for the given syntax.');
      Exit;
    end;
    if not IsComputationallyIndependent(Initial) then
    begin
      C.Throw(TDOMExceptionCode.kSyntaxError, 'The initial value provided is not computationally independent.');
      Exit;
    end;
    Data := TCSSVariableData.Create(Initial.CssText);
  end
  else if not Syntax.IsUniversal then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'An initial value must be provided if the syntax is not ''*''');
    Exit;
  end;
  Known.Declare(Name, TPropertyRegistration.Create(Syntax, Given^.FieldFlag('inherits'), Initial, Data));
  Document.NoteChange;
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
  Method(CSS_registerProperty, RegisterProperty);
end;

end.
