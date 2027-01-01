{ blink.scrollbar - the bars at the edge of what can be scrolled. After Chromium 150's
  third_party/blink/renderer/core/scroll/scrollbar.cc, scrollbar_theme_overlay_mobile.cc and
  core/paint/paint_layer_scrollable_area.cc. Copyright (C) 2004-2009 Apple Inc., 2008-2019 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: Chromium has a bar beside the content on most systems, and one over it on others. Here it is
  always over the content. So it takes no room, and a page is laid out in the same way whether it scrolls or not. A bar
  has no arrows. It is painted if ShowsScrollbars says so, which only a program with a window does. scrollbar-color is
  not looked at yet. }
unit blink.scrollbar;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, cc.paint_op_buffer, blink.dom, blink.layout_geometry, blink.layout_result, blink.local_frame;

type
  TScrollbarPart = (
    { nothing of it }
    kNoPart,
    { what is pulled at }
    kThumb,
    { beside that }
    kBackTrack, kForwardTrack);

  { one that the mouse is over }
  TScrollbarHit = record
    { what it scrolls: an element or a document. nil if there is none }
    Node: TNode;
    IsHorizontal: Boolean;
    Part: TScrollbarPart;
    { how far the content moves if the thumb is moved by a pixel }
    Ratio: Double;
    { how much a click beside the thumb scrolls }
    PageStep: Double;
  end;

var
  ShowsScrollbars: Boolean;
  { the one that the mouse is over or that is being pulled is drawn darker. nil if there is none }
  ActiveNode: TNode;
  ActiveIsHorizontal: Boolean;

{ What there is of it in a box. Place is that of the box, and the results are in the same coordinates. False if there is
  nothing to scroll in that direction. }
function ScrollbarRects(Fragment: TPhysicalBoxFragment; const Place: TRectF; IsHorizontal: Boolean; out Track, Thumb:
  TRectF): Boolean;
{ over the content of that box }
procedure PaintScrollbar(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Place: TRectF;
  IsHorizontal: Boolean);
{ the pixels that PaintScrollbar changes. False if there is no such bar }
function ScrollbarPixels(Fragment: TPhysicalBoxFragment; const Place: TRectF; IsHorizontal: Boolean; out Pixels: TRect):
  Boolean;
{ is there anything for PaintScrollbars to do? }
function HasScrollbars(Fragment: TPhysicalBoxFragment): Boolean;
{ the one at a point of a page, or of a frame in it }
function ScrollbarAt(Page: TFrame; X, Y: Double): TScrollbarHit;
{ moves the content of what was hit }
procedure ScrollByBar(const Hit: TScrollbarHit; Distance: Double);

implementation

uses
  Math, blink.color, blink.css_value_keywords, blink.computed_style, blink.element_geometry, blink.event_handler,
  blink.float_rounded_rect, blink.graphics_context, blink.layout_object, blink.layout_style, blink.page_layout,
  gfx.transform;

type
  Kw = TCSSValueID;

const
  { of the strip that belongs to the bar, and of what is drawn in it }
  kStrip = 14;
  kThickness = 8;
  kMargin = 3;
  { so that it can be hit }
  kLeastThumb = 28;

{ Which directions a bar is for: hidden hides it, and so does scrollbar-width: none. }
function WantsBar(Fragment: TPhysicalBoxFragment; IsHorizontal: Boolean): Boolean;
var
  Style: TComputedStyle;
  Overflow: TCSSValueID;
begin
  Style := Fragment.Style;
  if Style.ScrollbarWidth = Kw.kNone then Exit(False);
  if IsHorizontal then Overflow := Style.OverflowX else Overflow := Style.OverflowY;
  { a window scrolls as long as nobody forbids it }
  if Fragment.LayoutObject is TLayoutView then Exit((Overflow <> Kw.kHidden) and (Overflow <> Kw.kClip));
  Result := (Overflow = Kw.kAuto) or (Overflow = Kw.kScroll) or (Overflow = Kw.kOverlay);
end;

{ the element or the document that a box scrolls }
function NodeOfBox(Fragment: TPhysicalBoxFragment): TNode;
begin
  Result := Fragment.LayoutObject.Node;
end;

function ScrollbarRects(Fragment: TPhysicalBoxFragment; const Place: TRectF; IsHorizontal: Boolean; out Track, Thumb:
  TRectF): Boolean;
var
  Least, Most, Now_: TPointF;
  Room, Whole, Length_, Start, Span, At: Double;
begin
  Track := Default(TRectF);
  Thumb := Track;
  Result := False;
  if not WantsBar(Fragment, IsHorizontal) or (NodeOfBox(Fragment) = nil) then Exit;
  GetScrollRange(Fragment, Least, Most);
  Now_ := ScrollPositionOf(NodeOfBox(Fragment));
  { within the borders }
  Track := TRectF.Create(Place.X + Fragment.Border.Left.ToFloat, Place.Y + Fragment.Border.Top.ToFloat,
    Place.Width - (Fragment.Border.Left + Fragment.Border.Right).ToFloat,
    Place.Height - (Fragment.Border.Top + Fragment.Border.Bottom).ToFloat);
  if IsHorizontal then
  begin
    Span := Most.X - Least.X;
    At := Now_.X - Least.X;
    Room := Track.Width;
    Track := TRectF.Create(Track.X, Track.Bottom - kStrip, Track.Width, kStrip);
  end
  else
  begin
    Span := Most.Y - Least.Y;
    At := Now_.Y - Least.Y;
    Room := Track.Height;
    Track := TRectF.Create(Track.Right - kStrip, Track.Y, kStrip, Track.Height);
  end;
  if (Span < 1) or (Room < 2 * kLeastThumb) then Exit;
  Whole := Span + Room;
  { as long as what is seen of the whole }
  Room := Room - 2 * kMargin;
  Length_ := Max(kLeastThumb, Room * Room / Whole);
  Start := (Room - Length_) * At / Span;
  if IsHorizontal then
    Thumb := TRectF.Create(Track.X + kMargin + Start, Track.Bottom - kMargin - kThickness, Length_, kThickness)
  else
    Thumb := TRectF.Create(Track.Right - kMargin - kThickness, Track.Y + kMargin + Start, kThickness, Length_);
  Result := True;
end;

function HasScrollbars(Fragment: TPhysicalBoxFragment): Boolean;
var
  Track, Thumb: TRectF;
  Place: TRectF;
begin
  if not ShowsScrollbars or (Fragment.Style.Visibility <> Kw.kVisible) then Exit(False);
  if not (Fragment.LayoutObject is TLayoutView) and not Fragment.Style.IsScrollContainer then Exit(False);
  Place := TRectF.Create(0, 0, Fragment.Size.Width.ToFloat, Fragment.Size.Height.ToFloat);
  Result := ScrollbarRects(Fragment, Place, False, Track, Thumb) or ScrollbarRects(Fragment, Place, True, Track, Thumb);
end;

{ with half circles at both ends }
function Rounded(const Rect: TRectF): TFloatRoundedRect;
var
  Corner: TSizeF;
begin
  Corner := TSizeF.Create(Min(Rect.Width, Rect.Height) / 2, Min(Rect.Width, Rect.Height) / 2);
  Result := TFloatRoundedRect.Create(Rect, TCornerRadii.Create(Corner, Corner, Corner, Corner));
end;

function ScrollbarPixels(Fragment: TPhysicalBoxFragment; const Place: TRectF; IsHorizontal: Boolean; out Pixels: TRect):
  Boolean;
var
  Track, Thumb: TRectF;
begin
  Result := ScrollbarRects(Fragment, Place, IsHorizontal, Track, Thumb);
  { with the light line around it }
  Thumb.Outset(1);
  Pixels := gfx.geometry.ToEnclosingRect(Thumb);
end;

procedure PaintScrollbar(Context: TPaintRecorder; Fragment: TPhysicalBoxFragment; const Place: TRectF;
  IsHorizontal: Boolean);
var
  Track, Thumb: TRectF;
  Strength: Byte;
begin
  if not ScrollbarRects(Fragment, Place, IsHorizontal, Track, Thumb) then Exit;
  Strength := 110;
  if (ActiveNode = NodeOfBox(Fragment)) and (ActiveIsHorizontal = IsHorizontal) then Strength := 180;
  { a thin light line around it, to be seen on a dark page }
  Thumb.Outset(1);
  Context.FillRoundedRect(Rounded(Thumb), TColor.FromRGBA(255, 255, 255, 90));
  Thumb.Inset(1);
  Context.FillRoundedRect(Rounded(Thumb), TColor.FromRGBA(0, 0, 0, Strength));
end;

{ Looks at the boxes around what is under the mouse, from the inside out. }
function ScrollbarAt(Page: TFrame; X, Y: Double): TScrollbarHit;
var
  Place: TPlace;
  Layout: TPageLayout;
  Node: TNode;
  I: SizeInt;

  function Look(Fragment: TPhysicalBoxFragment; const Room: TRectF): Boolean;
  var
    Track, Thumb: TRectF;
    Least, Most: TPointF;
    IsHorizontal: Boolean;
  begin
    Result := False;
    for IsHorizontal := False to True do
    begin
      if not ScrollbarRects(Fragment, Room, IsHorizontal, Track, Thumb) or not Track.Contains(TPointF.Create(Place.X,
        Place.Y)) then
        Continue;
      GetScrollRange(Fragment, Least, Most);
      ScrollbarAt.Node := NodeOfBox(Fragment);
      ScrollbarAt.IsHorizontal := IsHorizontal;
      if IsHorizontal then
      begin
        ScrollbarAt.Ratio := (Most.X - Least.X) / Max(1, Track.Width - 2 * kMargin - Thumb.Width);
        ScrollbarAt.PageStep := Room.Width * 0.875;
        if Place.X < Thumb.X then ScrollbarAt.Part := kBackTrack
        else if Place.X < Thumb.Right then ScrollbarAt.Part := kThumb
        else ScrollbarAt.Part := kForwardTrack;
      end
      else
      begin
        ScrollbarAt.Ratio := (Most.Y - Least.Y) / Max(1, Track.Height - 2 * kMargin - Thumb.Height);
        ScrollbarAt.PageStep := Room.Height * 0.875;
        if Place.Y < Thumb.Y then ScrollbarAt.Part := kBackTrack
        else if Place.Y < Thumb.Bottom then ScrollbarAt.Part := kThumb
        else ScrollbarAt.Part := kForwardTrack;
      end;
      Exit(True);
    end;
  end;

begin
  Result := Default(TScrollbarHit);
  if not ShowsScrollbars or (Page.Window.Document = nil) then Exit;
  Place := PlaceAt(Page, X, Y);
  if Place.Target = nil then Exit;
  Layout := LaidOut(Place.Target);
  if Layout = nil then Exit;
  for I := 0 to High(Place.Chain) do
  begin
    Node := Place.Chain[I];
    if not Node.IsElementNode or (ScrollBoxOf(TElement(Node)) = nil) then Continue;
    if Layout.FirstPiece(LayoutObjectOf(Node)) < 0 then Continue;
    if Layout.Piece(Layout.FirstPiece(LayoutObjectOf(Node))).Fragment = nil then Continue;
    if Look(Layout.Piece(Layout.FirstPiece(LayoutObjectOf(Node))).Fragment, BoundingClientRect(TElement(Node))) then
      Exit;
  end;
  Look(Layout.Result_.Box, TRectF.Create(0, 0, Layout.Size.Width, Layout.Size.Height));
end;

procedure ScrollByBar(const Hit: TScrollbarHit; Distance: Double);
var
  Now_: TPointF;
begin
  Now_ := ScrollPositionOf(Hit.Node);
  if Hit.IsHorizontal then Now_.X := Now_.X + Distance else Now_.Y := Now_.Y + Distance;
  if Hit.Node is TDocument then ScrollWindowTo(WindowOf(Hit.Node), Now_.X, Now_.Y)
  else ScrollElementTo(TElement(Hit.Node), Now_.X, Now_.Y);
end;

end.
