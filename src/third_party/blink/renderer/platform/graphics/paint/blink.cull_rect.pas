{ blink.cull_rect - what is near enough to the window to be recorded: more than can be seen, so that a little can be
  scrolled before something is missing. After Chromium 150's
  third_party/blink/renderer/platform/graphics/paint/cull_rect.cc. Copyright The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is different here:
  - It is always found from the window on, and not from one layer to the next. }
unit blink.cull_rect;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, blink.paint_property_nodes;

type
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

const
  kPixelDistanceToExpand = 4000;
  kLeastExpansion = 2 * 512;
  { a scroller that is not larger does with the least }
  kSmallScrollerArea = 100000;
  kReasonsToExpand = kReasonsForTransform + kReasonsForScale + kReasonsForRotate + kReasonsForTranslate
    + [kRootScrollerReason, kStickyPositionReason];

{ when things are drawn smaller, more of them are near }
function DistanceToExpand(Root, Local: TTransformNode): LongInt;
var
  M: TTransform;
  Scale: TVector2dF;
begin
  if (Local.Scroll <> nil) and not (kRootScrollerReason in Local.Reasons)
    and (Local.Scroll.ContainerRect.Size.Area64 <= kSmallScrollerArea) then
    Exit(kLeastExpansion);
  Scale := TVector2dF.Create(1, 1);
  if SourceToDestinationProjection(Root, Local, M) and M.IsScaleOrTranslation then
    Scale := M.To2dScale;
  Result := Max(Trunc(Min(Min(Abs(Scale.X), Abs(Scale.Y)), 1000) * kPixelDistanceToExpand), kLeastExpansion);
end;

function CanExpandForScroll(Scroll: TScrollArea): Boolean;
begin
  Result := not Scroll.IsPlain and Scroll.IsScrollable and ((Scroll.ContentsRect.Width > Scroll.ContainerRect.Width)
    or (Scroll.ContentsRect.Height > Scroll.ContainerRect.Height));
end;

procedure Expand(var R: TRect; X, Y: LongInt);
begin
  R := TRect.Create(R.X - X, R.Y - Y, R.Width + 2 * X, R.Height + 2 * Y);
end;

{ TCullRect }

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
  if not FIsInfinite and not FRect.Intersects(Scroll.ContainerRect) then
  begin
    FRect := TRect.Create(0, 0, 0, 0);
    Exit(False);
  end;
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
  RangeX := Scroll.ContentsRect.Width - Scroll.ContainerRect.Width;
  RangeY := Scroll.ContentsRect.Height - Scroll.ContainerRect.Height;
  if RangeX <= 0 then
    X := 0;
  if RangeY <= 0 then
    Y := 0;
  if (X > 0) and (Y > 0) then
  begin
    X := X div 2;
    Y := Y div 2;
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
  Node := Destination.Transform;
  while Node <> Last.Transform do
  begin
    { it is not in the page }
    if (Node = nil) or Node.Matrix.HasPerspective then
      Exit;
    if Node.Scroll <> nil then
      Insert(Node, Scrollings, 0)
    else if Node.Reasons * kReasonsToExpand <> [] then
      NeedsExpansion := True;
    Node := Node.Parent;
  end;
  for I := 0 to High(Scrollings) do
  begin
    Next := TPropertyState.Create(Scrollings[I].Parent, Scrollings[I].Scroll.OverflowClip, Root.Effect);
    if not Result.ApplyClip(Last, Next) or not Result.ApplyScrolling(Root.Transform, Scrollings[I]) then
      Exit;
    Last := TPropertyState.Create(Scrollings[I], Scrollings[I].Scroll.OverflowClip, Root.Effect);
  end;
  if not Result.ApplyClip(Last, Destination) or Result.FIsInfinite or not NeedsExpansion then
    Exit;
  Distance := DistanceToExpand(Root.Transform, Destination.Transform);
  if Result.FRect.Width < Distance then
    Expand(Result.FRect, Distance, 0);
  if Result.FRect.Height < Distance then
    Expand(Result.FRect, 0, Distance);
end;

function TCullRect.Intersects(const R: TRect): Boolean;
begin
  Result := not R.IsEmpty and (FIsInfinite or R.Intersects(FRect));
end;

end.
