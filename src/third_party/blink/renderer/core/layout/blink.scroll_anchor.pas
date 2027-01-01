{ blink.scroll_anchor - holds still what somebody reads when something above it grows or shrinks. A picture that comes
  late, another font or an advertisement would push the text away otherwise. After core/layout/scroll_anchor.cc of Blink
  and the parts of frame/local_frame_view.cc and layout/layout_object.cc that go with it, Chromium 150.0.7871.323.
  Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  How it works: before a page is laid out anew, the first thing that is to be seen of it is looked for,
    the anchor. Where
  it is gets written down. Right after the layout the page is scrolled by as much as the anchor
  has moved. The anchor stays the same until somebody scrolls.

  What is different here:
  - All boxes are made anew with each layout, so the anchor is kept as the node of the document, and
    not as its box. Text
    of a pseudo-element, which has no node, is never the anchor.
  - The place of the anchor is that without transforms, so one does not count.
  - Left out are "content-visibility: auto", what a search in the page has found, and the text form that Chromium writes
    into the history. }
unit blink.scroll_anchor;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

{ To be called once: from then on it is done with each layout }
procedure RegisterScrollAnchors;

implementation

uses
  gfx.geometry, blink.dom, blink.page_layout, blink.layout_object, blink.layout_result,
  blink.layout_unit, blink.layout_geometry, blink.scrollable_overflow, blink.scroll_animator, blink.computed_style,
  blink.computed_style_constants, blink.style_engine, blink.css_property_names, blink.css_value_keywords,
  blink.css_value, blink.computed_style_text, blink.length_functions, blink.form_state, blink.html_methods,
  blink.layout_style;

type
  { What was found out about a box: it cannot be the anchor, nor anything in it (kSkip). It cannot, but something in it
    may (kContinue). It can, but something smaller in it would be better,
      as it is not all to be seen (kConstrain). It is
    the one (kReturn). }
  TWalkStatus = (kSkip, kConstrain, kContinue, kReturn);

  { one search, in the boxes that are there }
  TAnchorFinder = record
    Page: TPageLayout;
    { what scrolls, and what is to be seen in it, from the corner of its border }
    Scroller: TLayoutObject;
    Shown: TPhysicalRect;
    Found: TLayoutObject;
    { Where the box is, from the corner of the border of the scroller, and as it is scrolled now. False if it does not
      move with it }
    function PlaceIn(Box: TLayoutObject; out Place: TPhysicalRect): Boolean;
    { the corner of that, in the direction of the blocks }
    function EdgeOf(Box: TLayoutObject; out Edge: Double): Boolean;
    function Examine(Box: TLayoutObject): TWalkStatus;
    function Walk(Box: TLayoutObject): TWalkStatus;
    { what is placed against Box, but stands in the document within something else that was left out }
    function WalkPlaced(Box: TLayoutObject): TWalkStatus;
    { What somebody writes in comes first, wherever it is }
    function FindFocused(Focused: TElement): Boolean;
  end;

const
  { If one of these changes for the anchor, or for something around it, the page moves it on purpose. }
  kDisablingProperties: array of TCSSPropertyID = [TCSSPropertyID.kPosition, TCSSPropertyID.kTop,
    TCSSPropertyID.kRight, TCSSPropertyID.kBottom, TCSSPropertyID.kLeft, TCSSPropertyID.kMarginTop,
    TCSSPropertyID.kMarginRight, TCSSPropertyID.kMarginBottom, TCSSPropertyID.kMarginLeft, TCSSPropertyID.kPaddingTop,
    TCSSPropertyID.kPaddingRight, TCSSPropertyID.kPaddingBottom, TCSSPropertyID.kPaddingLeft, TCSSPropertyID.kWidth,
    TCSSPropertyID.kHeight, TCSSPropertyID.kMinWidth, TCSSPropertyID.kMinHeight, TCSSPropertyID.kMaxWidth,
    TCSSPropertyID.kMaxHeight, TCSSPropertyID.kContainIntrinsicWidth, TCSSPropertyID.kContainIntrinsicHeight,
    TCSSPropertyID.kTransform, TCSSPropertyID.kTranslate, TCSSPropertyID.kRotate, TCSSPropertyID.kScale];

{ nil if the element is not shown any more. For a text it is that of the element that it is in. }
function ShownStyleOf(Node: TNode): TComputedStyle;
begin
  Result := nil;
  if (Node = nil) or not Node.IsConnected then Exit;
  if not Node.IsElementNode then
  begin
    Node := FlatParentElement(Node);
    if Node = nil then Exit;
  end;
  Result := StyleOf(TElement(Node));
  if (Result <> nil) and ((Result.Display = TDisplay.kNone) or Result.IsEnsuredInDisplayNone) then Result := nil;
end;

{ the node that is scrolled with the box: for the whole page that is the document }
function ScrolledNodeOf(Box: TLayoutObject): TNode;
begin
  if Box.Parent = nil then Exit(Box.View.Node);
  if (Box is TLayoutBox) and TLayoutBox(Box).IsScrollContainer and not Box.IsPseudoElement then Result := Box.Node
  else Result := nil;
end;

function TAnchorFinder.PlaceIn(Box: TLayoutObject; out Place: TPhysicalRect): Boolean;
var
  Outer: TLayoutObject;
  Corner: TPhysicalRect;
  Fragment: TPhysicalBoxFragment;
  Bottom: TLayoutUnit;
  Node: TNode;
  Position: TPointF;
begin
  Result := Page.PlaceOf(Box, Place) and Page.PlaceOf(Scroller, Corner);
  if not Result then Exit;
  { floats and other things that hang out below belong to it, unless they are cut off }
  if Box.IsBox and not Box.HasNonVisibleOverflow then
  begin
    Fragment := Page.Piece(Page.FirstPiece(Box)).Fragment;
    if Fragment <> nil then
    begin
      Bottom := Place.Top + ScrollableOverflowOf(Fragment).Bottom;
      if Bottom > Place.Bottom then Place.Size.Height := Bottom - Place.Top;
    end;
  end;
  Place.Offset := Place.Offset - Corner.Offset;
  { all that is scrolled in between has moved it }
  Outer := Box.Container;
  while Outer <> nil do
  begin
    Node := ScrolledNodeOf(Outer);
    if Node <> nil then
    begin
      Position := ScrollPositionOf(Node);
      Place.Offset.Left := Place.Offset.Left - TLayoutUnit.FromDoubleRound(Position.X);
      Place.Offset.Top := Place.Offset.Top - TLayoutUnit.FromDoubleRound(Position.Y);
    end;
    if Outer = Scroller then Exit;
    Outer := Outer.Container;
  end;
  Result := False;
end;

function TAnchorFinder.EdgeOf(Box: TLayoutObject; out Edge: Double): Boolean;
var
  Place: TPhysicalRect;
begin
  Edge := 0;
  Result := PlaceIn(Box, Place);
  if not Result then Exit;
  if Scroller.Style.IsHorizontalWritingMode then Edge := Place.Top.ToDouble
  { blocks go on to the left: then it is the right edge, and what is farther on is less }
  else if Scroller.Style.IsFlippedBlocksWritingMode then Edge := Place.Right.ToDouble
  else Edge := Place.Left.ToDouble;
end;

function TAnchorFinder.Examine(Box: TLayoutObject): TWalkStatus;
var
  Style: TComputedStyle;
  Place: TPhysicalRect;
begin
  if Box = Scroller then Exit(TWalkStatus.kContinue);
  { Boxes that the layout has made for itself. Nobody who writes a page knows of them. }
  if Box.IsAnonymous or Box.IsPseudoElement then Exit(TWalkStatus.kContinue);
  { It has been taken away since these boxes were made. }
  Style := ShownStyleOf(Box.Node);
  if Style = nil then Exit(TWalkStatus.kSkip);
  if Style.OverflowAnchor = TCSSValueID.kNone then Exit(TWalkStatus.kSkip);
  if Box.IsLayoutInline then Exit(TWalkStatus.kContinue);
  if not Box.IsText and not Box.IsBox then Exit(TWalkStatus.kSkip);
  { what stays where it is in the window tells nothing }
  if not Box.IsText and ((Box.Style.Position = TCSSValueID.kFixed) or (Box.Style.Position = TCSSValueID.kSticky)) then
    Exit(TWalkStatus.kSkip);
  if not PlaceIn(Box, Place) or Place.Size.IsEmpty or not Shown.Intersects(Place) then Exit(TWalkStatus.kSkip);
  if Shown.Contains(Place) then Result := TWalkStatus.kReturn else Result := TWalkStatus.kConstrain;
end;

function TAnchorFinder.Walk(Box: TLayoutObject): TWalkStatus;
var
  Child: TLayoutObject;
  OfChild: TWalkStatus;
begin
  Result := Examine(Box);
  if Result in [TWalkStatus.kReturn, TWalkStatus.kConstrain] then Found := Box;
  if Result in [TWalkStatus.kReturn, TWalkStatus.kSkip] then Exit;
  Child := Box.FirstChild;
  while Child <> nil do
  begin
    { shapes of a drawing are no boxes }
    if (Child.SVG = nil) or Child.IsText then
    begin
      OfChild := Walk(Child);
      if OfChild in [TWalkStatus.kReturn, TWalkStatus.kConstrain] then Exit(OfChild);
    end;
    Child := Child.NextSibling;
  end;
  OfChild := WalkPlaced(Box);
  if OfChild in [TWalkStatus.kReturn, TWalkStatus.kConstrain] then Result := OfChild;
end;

function TAnchorFinder.WalkPlaced(Box: TLayoutObject): TWalkStatus;
var
  I: SizeInt;
  Index: LongInt;
  Fragment: TPhysicalBoxFragment;
  Child: TPhysicalFragment;
begin
  Result := TWalkStatus.kSkip;
  if not Box.IsLayoutBlock then Exit;
  Index := Page.FirstPiece(Box);
  if Index < 0 then Exit;
  Fragment := Page.Piece(Index).Fragment;
  if Fragment = nil then Exit;
  for I := 0 to High(Fragment.Children) do
  begin
    Child := Fragment.Children[I].Fragment;
    if not Child.IsBox or not TPhysicalBoxFragment(Child).LayoutObject.IsOutOfFlow or
      (TPhysicalBoxFragment(Child).LayoutObject.Parent = Box) then Continue;
    Result := Walk(TPhysicalBoxFragment(Child).LayoutObject);
    if Result in [TWalkStatus.kReturn, TWalkStatus.kConstrain] then Exit;
  end;
end;

function TAnchorFinder.FindFocused(Focused: TElement): Boolean;
var
  Box, Outer: TLayoutObject;
begin
  Result := False;
  if (Focused = nil) or not (IsTextField(Focused) or IsContentEditable(Focused)) then Exit;
  { The elements have no boxes just now, so it is looked for among those that are left. }
  Box := Scroller;
  while (Box <> nil) and ((Box.Node <> Focused) or Box.IsPseudoElement or Box.IsLayoutInline) do
    Box := Box.NextInPreOrder(Scroller);
  if (Box = nil) or (Box = Scroller) then Exit;
  Outer := Box.Parent;
  while (Outer <> nil) and (Outer <> Scroller) do
  begin
    if (Outer.Style.OverflowAnchor = TCSSValueID.kNone) or (Outer.Style.Position = TCSSValueID.kFixed) or
      (Outer.Style.Position = TCSSValueID.kSticky) then Exit;
    Outer := Outer.Parent;
  end;
  if not (Examine(Box) in [TWalkStatus.kReturn, TWalkStatus.kConstrain]) then Exit;
  Found := Box;
  { something in it may be better }
  Walk(Box);
  Result := True;
end;

{ False if the box of Node has no place. }
function PrepareFinder(Page: TPageLayout; Box: TLayoutObject; out Finder: TAnchorFinder): Boolean;
var
  Fragment: TPhysicalBoxFragment;
  Index: LongInt;
  Style: TComputedStyle;
  Size: TPhysicalSize;
begin
  Finder := Default(TAnchorFinder);
  Finder.Page := Page;
  Finder.Scroller := Box;
  Index := Page.FirstPiece(Box);
  if Index < 0 then Exit(False);
  Fragment := Page.Piece(Index).Fragment;
  if Fragment = nil then Exit(False);
  Style := Box.Style;
  { for the whole page it is <html> that says how much of the window is covered }
  if (Box.Parent = nil) and (Page.Document.DocumentElement <> nil) and
    (StyleOf(Page.Document.DocumentElement) <> nil) then Style := StyleOf(Page.Document.DocumentElement);
  Size := TPhysicalSize.Create(Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right,
    Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom);
  Finder.Shown.Offset := TPhysicalOffset.Create(
    Fragment.Border.Left + MinimumValueForLength(Style.ScrollPaddingLeft, Size.Width),
    Fragment.Border.Top + MinimumValueForLength(Style.ScrollPaddingTop, Size.Height));
  Finder.Shown.Size := TPhysicalSize.Create(
    Size.Width - MinimumValueForLength(Style.ScrollPaddingLeft, Size.Width) -
      MinimumValueForLength(Style.ScrollPaddingRight, Size.Width),
    Size.Height - MinimumValueForLength(Style.ScrollPaddingTop, Size.Height) -
      MinimumValueForLength(Style.ScrollPaddingBottom, Size.Height));
  Result := True;
end;

{ The boxes that an element was put into or taken out of the flow of: the nearest around it that scroll. Whoever does
  that mostly wants what is below to move up or down. }
function HasPlacedAnew(Page: TPageLayout; Scroller: TNode): Boolean;
var
  Element, Outer: TElement;
begin
  for Element in Page.Engine.PlacedAnew do
  begin
    Outer := FlatParentElement(Element);
    while (Outer <> nil) and ((Outer = Page.View.ViewportElement) or (StyleOf(Outer) = nil) or
      not StyleOf(Outer).IsScrollContainer) do Outer := FlatParentElement(Outer);
    if (Outer = Scroller) or (Outer = nil) and (Scroller is TDocument) then Exit(True);
  end;
  Result := False;
end;

{ Has a style of the anchor, or of something around it up to what scrolls, changed so that it is meant to move? }
function IsMovedOnPurpose(Page: TPageLayout; Scroller: TNode; Box: TLayoutObject): Boolean;
var
  Style: TComputedStyle;
  ID: TCSSPropertyID;
  Around: TNode;
begin
  while Box <> nil do
  begin
    Around := ScrolledNodeOf(Box);
    if (Around <> nil) and (Page.Engine.PlacedAnew <> nil) and HasPlacedAnew(Page, Around) then Exit(True);
    if not Box.IsText and not Box.IsAnonymous and not Box.IsPseudoElement and (Box.Element <> nil) then
    begin
      Style := StyleOf(Box.Element);
      if (Style <> nil) and (Style <> Box.Style) then
        for ID in kDisablingProperties do
          if not TCSSValue.Same(ComputedStyleValue(Box.Style, ID), ComputedStyleValue(Style, ID)) then Exit(True);
    end;
    if Around = Scroller then Break;
    Box := Box.Parent;
  end;
  Result := False;
end;

{ Is the anchor still one that may be, as the styles are now? If "overflow-anchor" is another one, it is looked for
  anew. }
function IsStillAnchor(Scroller, Anchor: TNode; Box: TLayoutObject): Boolean;
var
  Style: TComputedStyle;
begin
  Result := (Box <> nil) and (ShownStyleOf(Anchor) <> nil);
  while Result and (Box <> nil) do
  begin
    if not Box.IsText and not Box.IsAnonymous and not Box.IsPseudoElement and (Box.Element <> nil) then
    begin
      Style := StyleOf(Box.Element);
      Result := (Style <> nil) and (Style.OverflowAnchor = Box.Style.OverflowAnchor);
    end;
    if ScrolledNodeOf(Box) = Scroller then Exit;
    Box := Box.Parent;
  end;
end;

{ The box of a node in the tree that is about to go. The elements do not know theirs any more. }
function OldBoxOf(View: TLayoutObject; Node: TNode): TLayoutObject;
begin
  if Node is TDocument then Exit(View);
  Result := View;
  while (Result <> nil) and ((Result.Node <> Node) or Result.IsPseudoElement) do Result := Result.NextInPreOrder;
end;

{ Has got its styles, and is going to be laid out: the last moment at which the anchors can be found where they were. }
procedure FindAnchors(Page: TPageLayout);
var
  I: SizeInt;
  Position: TScrollPosition;
  Scroller, Box: TLayoutObject;
  Finder: TAnchorFinder;
  Style: TComputedStyle;
  Node: TNode;
  Edge: Double;
  IsHorizontal: Boolean;
begin
  if Page.View.Node <> Page.Document then Exit;
  for I := High(Page.Scrolled) downto 0 do
  begin
    Node := Page.Scrolled[I];
    Position := TScrollPosition(Node.Parts['scroll']);
    if (Position = nil) or not Node.IsConnected or (Position.X = 0) and (Position.Y = 0) then
    begin
      { It is listed again when it is scrolled the next time. }
      if Position <> nil then
      begin
        Position.ForgetAnchor;
        Position.IsListed := False;
        if (Position.X <> 0) or (Position.Y <> 0) then Page.HasLostScrolled := True;
      end;
      Delete(Page.Scrolled, I, 1);
      Continue;
    end;
    { what has another focus is looked for anew, as that comes first }
    Box := nil;
    if Position.Anchor <> nil then
    begin
      Box := OldBoxOf(Page.View, Position.Anchor);
      if (Position.AnchorFocus <> Page.Document.FocusedElement) or not IsStillAnchor(Node, Position.Anchor, Box) then
        Position.ForgetAnchor;
    end;
    if Position.Anchor = nil then
    begin
      Scroller := OldBoxOf(Page.View, Node);
      if Scroller = nil then Continue;
      if not (Node is TDocument) then
      begin
        Style := ShownStyleOf(Node);
        if (Style = nil) or (Style.OverflowAnchor = TCSSValueID.kNone) then Continue;
      end;
      { it must be scrolled in the direction in which one block follows the other }
      IsHorizontal := Scroller.Style.IsHorizontalWritingMode;
      if IsHorizontal and (Position.Y = 0) or not IsHorizontal and (Position.X = 0) then Continue;
      if not PrepareFinder(Page, Scroller, Finder) then Continue;
      if not Finder.FindFocused(Page.Document.FocusedElement) then Finder.Walk(Scroller);
      if (Finder.Found = nil) or not Finder.EdgeOf(Finder.Found, Edge) then Continue;
      Box := Finder.Found;
      Position.Anchor := Box.Node;
      Position.AnchorPlace := Edge;
      Position.AnchorFocus := Page.Document.FocusedElement;
      Position.IsWaiting := False;
    end;
    if not Position.IsWaiting then Position.IsOff := False;
    Position.IsOff := Position.IsOff or IsMovedOnPurpose(Page, Node, Box);
    Position.IsWaiting := True;
  end;
end;

{ Scrolls the page by what the anchors have moved. }
procedure AdjustScrolling(Page: TPageLayout);
var
  Nodes: array of TNode;
  Node: TNode;
  Position: TScrollPosition;
  Box, Scroller: TLayoutObject;
  Finder: TAnchorFinder;
  Edge, By: Double;
  Way: TPointF;
begin
  Nodes := Copy(Page.Scrolled);
  for Node in Nodes do
  begin
    Position := TScrollPosition(Node.Parts['scroll']);
    if (Position = nil) or not Position.IsWaiting then Continue;
    Position.IsWaiting := False;
    if Position.Anchor = nil then Continue;
    Box := LayoutObjectOf(Position.Anchor);
    if Node is TDocument then Scroller := Page.View else Scroller := ScrollBoxOf(TElement(Node));
    if (Box = nil) or (Scroller = nil) or not PrepareFinder(Page, Scroller, Finder) or
      not Finder.EdgeOf(Box, Edge) then
    begin
      Position.ForgetAnchor;
      Continue;
    end;
    { The window is scrolled by whole pixels, as what is painted stands on whole ones, too. }
    By := Int(Edge + 1000000.5) - Int(Position.AnchorPlace + 1000000.5);
    if By = 0 then Continue;
    if Position.IsOff then
    begin
      Position.ForgetAnchor;
      Continue;
    end;
    if Scroller.Style.IsHorizontalWritingMode then Way := TPointF.Create(0, By)
    else Way := TPointF.Create(By, 0);
    ScrollAlong(Node, Way);
  end;
end;

procedure RegisterScrollAnchors;
begin
  StylesAreNew := FindAnchors;
  LayoutIsNew := AdjustScrolling;
end;

end.
