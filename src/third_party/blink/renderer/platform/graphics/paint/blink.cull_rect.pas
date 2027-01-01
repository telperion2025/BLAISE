{ blink.cull_rect - what is near enough to the window to be recorded: more than can be seen, so that a little can be
  scrolled before something is missing. After Chromium 150's
  third_party/blink/renderer/platform/graphics/paint/cull_rect.cc. Copyright The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. What is different here:
  - It is always found from the window on, and not from one layer to the next. }
unit blink.cull_rect;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.paint_property_nodes;

type
  { a rectangle that may also be without limits }
  TCullRect = record
  private
    FIsInfinite: Boolean;
    FRect: TRect;
    { how far it reached beyond what can be seen }
    FHasBounds: Boolean;
    FBounds: TRect;
    procedure Map(Source, Destination: TTransformNode; var R: TRect);
    function ApplyClip(const Source, Destination: TPropertyState): Boolean;
    function ApplyScrolling(Root, Scrolling: TTransformNode): Boolean;
  public
    { for something with the state Destination. Root is that of the page itself }
    class function Create(const Root, Destination: TPropertyState): TCullRect; static;
    function Intersects(const R: TRect): Boolean;
    property IsInfinite: Boolean read FIsInfinite;
    property Rect: TRect read FRect;
  end;

implementation

uses
  Math, gfx.transform;

{ in pixels of the window }
const
  kPixelDistanceToExpand = 4000;
  kLeastExpansion = 2 * 512;
  { a scroller that is not larger does with the least }
  kSmallScrollerArea = 100000;
  { what moves by itself may soon be somewhere else }
  kReasonsToExpand = kReasonsForTransform + kReasonsForScale + kReasonsForRotate + kReasonsForTranslate
    + [kRootScrollerReason, kStickyPositionReason];

{ when things are drawn smaller, more of them are near }
function DistanceToExpand(Root, Local: TTransformNode): LongInt;
var
  M: TTransform;
  Scale: TVector2dF;
begin
  { for a small scroller there is not much to win }
  if (Local.Scroll <> nil) and not (kRootScrollerReason in Local.Reasons)
    and (Local.Scroll.ContainerRect.Size.Area64 <= kSmallScrollerArea) then
    Exit(kLeastExpansion);
  Scale := TVector2dF.Create(1, 1);
  { a thing at half size needs half of the distance in the window, and that is measured in its own space }
  if SourceToDestinationProjection(Root, Local, M) and M.IsScaleOrTranslation then
    Scale := M.To2dScale;
  Result := Max(Trunc(Min(Min(Abs(Scale.X), Abs(Scale.Y)), 1000) * kPixelDistanceToExpand), kLeastExpansion);
end;

{ only scrollers with more in them than fits }
function CanExpandForScroll(Scroll: TScrollArea): Boolean;
begin
  Result := not Scroll.IsPlain and Scroll.IsScrollable and ((Scroll.ContentsRect.Width > Scroll.ContainerRect.Width)
    or (Scroll.ContentsRect.Height > Scroll.ContainerRect.Height));
end;

{ X to the left and to the right, Y up and down }
procedure Expand(var R: TRect; X, Y: LongInt);
begin
  R := TRect.Create(R.X - X, R.Y - Y, R.Width + 2 * X, R.Height + 2 * Y);
end;

{ TCullRect }

{ brings R from the one space to the other }
procedure TCullRect.Map(Source, Destination: TTransformNode; var R: TRect);
var
  M: TTransform;
begin
  if Source = Destination then
    Exit;
  if SourceToDestinationProjection(Source, Destination, M) then
    R := ToEnclosingRect(M.MapRect(TRectF.Create(R)))
  else
    R := TRect.Create(0, 0, 0, 0);
end;

{ False: nothing is left }
function TCullRect.ApplyClip(const Source, Destination: TPropertyState): Boolean;
var
  Clip: TClipBounds;
begin
  { what the clips on the way leave }
  Clip := LocalToAncestorClipRect(Destination.Clip, Source.Clip, Source.Transform);
  if not Clip.IsInfinite then
  begin
    if FIsInfinite then
      FRect := ToEnclosingRect(Clip.Rect)
    else
      FRect.Intersect(ToEnclosingRect(Clip.Rect));
    FIsInfinite := False;
    if FRect.IsEmpty then
      Exit(False);
  end;
  { then from the space around it to its own }
  if not FIsInfinite then
    Map(Source.Transform, Destination.Transform, FRect);
  Result := True;
end;

{ False: nothing is left }
function TCullRect.ApplyScrolling(Root, Scrolling: TTransformNode): Boolean;
var
  Scroll: TScrollArea;
  CanExpand: Boolean;
  X, Y, RangeX, RangeY: LongInt;
begin
  Scroll := Scrolling.Scroll;
  CanExpand := CanExpandForScroll(Scroll);
  FHasBounds := False;
  { the scroller itself is far away }
  if not FIsInfinite and not FRect.Intersects(Scroll.ContainerRect) then
  begin
    FRect := TRect.Create(0, 0, 0, 0);
    Exit(False);
  end;
  { what is seen of it changes when it is scrolled, so all of its window counts }
  if FIsInfinite or CanExpand then
    FRect := Scroll.ContainerRect
  else
    FRect.Intersect(Scroll.ContainerRect);
  FIsInfinite := False;
  Map(Scrolling.Parent, Scrolling, FRect);
  Result := True;
  if not CanExpand then
    Exit;
  X := DistanceToExpand(Root, Scrolling);
  Y := X;
  { how far can it be scrolled at all? }
  RangeX := Scroll.ContentsRect.Width - Scroll.ContainerRect.Width;
  RangeY := Scroll.ContentsRect.Height - Scroll.ContainerRect.Height;
  if RangeX <= 0 then
    X := 0;
  if RangeY <= 0 then
    Y := 0;
  { if it moves in both directions, each gets half, or it would become too much }
  if (X > 0) and (Y > 0) then
  begin
    X := X div 2;
    Y := Y div 2;
    { what the one direction does not need goes to the other }
    if X > RangeX then
      Inc(Y, X - RangeX);
    if Y > RangeY then
      Inc(X, Y - RangeY);
  end;
  Expand(FRect, Min(Max(X, kLeastExpansion), RangeX), Min(Max(Y, kLeastExpansion), RangeY));
  FBounds := Scroll.ContentsRect;
  FHasBounds := True;
  FRect.Intersect(FBounds);
end;

{ goes from the window inwards, through one scroller after the other }
class function TCullRect.Create(const Root, Destination: TPropertyState): TCullRect;
var
  Scrollings: array of TTransformNode;
  Node: TTransformNode;
  Last, Next: TPropertyState;
  NeedsExpansion: Boolean;
  I, Distance: LongInt;
  Filtered: TClipNode;
begin
  Result.FIsInfinite := True;
  Result.FHasBounds := False;
  Result.FRect := TRect.Create(0, 0, 0, 0);
  Scrollings := nil;
  NeedsExpansion := False;
  { what a filter moves can come from anywhere }
  Filtered := Destination.Clip.NearestMovingFilterClip;
  if Filtered <> nil then
    Last := TPropertyState.Create(Filtered.MovingFilter.Space, Filtered, Root.Effect)
  else
    Last := Root;
  { collects the scrollers on the way, the outermost first }
  Node := Destination.Transform;
  while Node <> Last.Transform do
  begin
    { it is not in the page }
    if (Node = nil) or Node.Matrix.HasPerspective then
      Exit;
    if Node.Scroll <> nil then
      Insert(Node, Scrollings, 0)
    { something that may move, so more is needed around it }
    else if Node.Reasons * kReasonsToExpand <> [] then
      NeedsExpansion := True;
    Node := Node.Parent;
  end;
  { at each one: first cut off, then see how far it can be scrolled }
  for I := 0 to High(Scrollings) do
  begin
    Next := TPropertyState.Create(Scrollings[I].Parent, Scrollings[I].Scroll.OverflowClip, Root.Effect);
    if not Result.ApplyClip(Last, Next) or not Result.ApplyScrolling(Root.Transform, Scrollings[I]) then
      Exit;
    Last := TPropertyState.Create(Scrollings[I], Scrollings[I].Scroll.OverflowClip, Root.Effect);
  end;
  if not Result.ApplyClip(Last, Destination) or Result.FIsInfinite or not NeedsExpansion then
    Exit;
  { at last some more for what moves, unless there is enough already }
  Distance := DistanceToExpand(Root.Transform, Destination.Transform);
  if Result.FRect.Width < Distance then
    Expand(Result.FRect, Distance, 0);
  if Result.FRect.Height < Distance then
    Expand(Result.FRect, 0, Distance);
end;

{ something without size is not drawn }
function TCullRect.Intersects(const R: TRect): Boolean;
begin
  Result := not R.IsEmpty and (FIsInfinite or R.Intersects(FRect));
end;

end.
