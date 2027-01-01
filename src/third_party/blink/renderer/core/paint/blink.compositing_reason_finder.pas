{ blink.compositing_reason_finder - which boxes get a layer of their own whatever else is on the page, because they are
  likely to be moved by themselves. After Chromium 150's
  third_party/blink/renderer/core/paint/compositing/compositing_reason_finder.cc and the parts of
  third_party/blink/renderer/core/paint/paint_layer.cc that look for transforms with depth. Copyright The Chromium
  Authors, 2003-2015 Apple Inc. and others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt. What is different here:
  - Nothing is animated, and there are no transitions between views. }
unit blink.compositing_reason_finder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.layout_object, blink.paint_property_nodes;

{ blink.paint_layer must know the boxes already }
function DirectCompositingReasons(AnObject: TLayoutObject): TCompositingReasons;
{ does the page not fit into the window? }
function HasOverflow(View: TLayoutView): Boolean;
{ it stays where it is in the window }
function IsFixedToView(AnObject: TLayoutObject): Boolean;

implementation

uses
  blink.computed_style, blink.css_value, blink.css_value_keywords, blink.layout_geometry, blink.layout_result,
  blink.layout_style, blink.layout_unit, blink.paint_layer, blink.scrollable_overflow, blink.sticky_position,
  blink.style_transform;

type
  Kw = TCSSValueID;

{ the page says itself what will change }
function ReasonsForWillChange(Style: TComputedStyle): TCompositingReasons;
type
  TReasonOfName = record
    Name: UnicodeString;
    Reason: TCompositingReason;
  end;
const
  { each of these has a reason of its own }
  kNames: array[0..11] of TReasonOfName = (
    (Name: 'backdrop-filter'; Reason: kWillChangeBackdropFilterReason),
    (Name: 'clip-path'; Reason: kWillChangeClipPathReason),
    (Name: 'filter'; Reason: kWillChangeFilterReason),
    (Name: 'mask-image'; Reason: kWillChangeMaskReason),
    (Name: 'mix-blend-mode'; Reason: kWillChangeMixBlendModeReason),
    (Name: 'opacity'; Reason: kWillChangeOpacityReason),
    (Name: 'rotate'; Reason: kWillChangeRotateReason),
    (Name: 'scale'; Reason: kWillChangeScaleReason),
    (Name: 'translate'; Reason: kWillChangeTranslateReason),
    (Name: 'transform'; Reason: kWillChangeTransformReason),
    (Name: 'perspective'; Reason: kWillChangeTransformReason),
    (Name: 'transform-style'; Reason: kWillChangeTransformReason));
  { these share one, which is only used if there is no other }
  kOthers: array[0..5] of UnicodeString = ('offset-path', 'offset-position', 'top', 'left', 'bottom', 'right');
var
  I: LongInt;
begin
  Result := [];
  { will-change: contents says the opposite, that keeping it would be useless }
  if (Style.AnimatedKinds = []) and ((Style.WillChange = nil) or IsWordValue(Style.WillChange, Kw.kAuto)) or
    Style.HasWillChange('contents') then
    Exit;
  for I := 0 to High(kNames) do
    if Style.HasWillChange(kNames[I].Name) then
      Include(Result, kNames[I].Reason);
  if Result <> [] then
    Exit;
  for I := 0 to High(kOthers) do
    if Style.HasWillChange(kOthers[I]) then
      Exit([kWillChangeOtherReason]);
end;

{ the box around it that an element made, and not only the layout }
function BoxOfElementAround(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject.Parent;
  while (Result <> nil) and Result.IsAnonymous do
    Result := Result.Parent;
end;

{ one in a scene with depth that has none itself }
function IsLeafOf3dScene(AnObject: TLayoutObject): Boolean;
var
  Around: TLayoutObject;
begin
  { one with depth itself is no leaf }
  if AnObject.IsText or AnObject.IsAnonymous or Preserves3d(AnObject.Style) then
    Exit(False);
  Around := BoxOfElementAround(AnObject);
  Result := (Around <> nil) and Preserves3d(Around.Style);
end;

{ a transform out of the plane, by any of the four properties }
function ReasonsFor3dTransform(AnObject: TLayoutObject): TCompositingReasons;
var
  Style: TComputedStyle;
begin
  Result := [];
  Style := AnObject.Style;
  if not Style.HasTransformRelatedProperty then
    Exit;
  case DepthOfTransformList(Style) of
    { with depth in name only, such as translateZ(0), which many pages use to get a layer }
    kDepthThatDoesNothing: Include(Result, kTrivial3DTransformReason);
    kDepth: Include(Result, k3DTransformReason);
  end;
  if TranslatesInDepth(Style) then
    Include(Result, k3DTranslateReason);
  if RotatesInDepth(Style) then
    Include(Result, k3DRotateReason);
  if ScalesInDepth(Style) then
    Include(Result, k3DScaleReason);
end;

{ something in it is not in its plane }
function Has3dDescendant(Layer: TPaintLayer): Boolean;
{ only layers can have a transform, so only they are looked at }
var
  I: LongInt;
  Child: TPaintLayer;
begin
  for I := 0 to High(Layer.Negative) + Length(Layer.Positive) do
  begin
    { first those behind, then those before }
    if I < Length(Layer.Negative) then
      Child := Layer.Negative[I]
    else
      Child := Layer.Positive[I - Length(Layer.Negative)];
    { a transform that stays in the plane does not count }
    if Child.LayoutObject.IsBox and Child.LayoutObject.Style.HasTransform
      and (PaintOf(Child.LayoutObject).Fragment <> nil)
      and not BoxTransformOf(PaintOf(Child.LayoutObject).Fragment).IsFlat then
      Exit(True);
    { its own children belong to the same scene }
    if Preserves3d(Child.LayoutObject.Style) and Has3dDescendant(Child) then
      Exit(True);
  end;
  Result := False;
end;

{ as a property, or as a function within transform }
function HasPerspective(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Perspective <> nil) and not IsWordValue(Style.Perspective, Kw.kNone)
    or TransformListHasPerspective(Style);
end;

function HasOverflow(View: TLayoutView): Boolean;
var
  Area: TPhysicalSize;
begin
  { compared in whole pixels, as the scrollbars are }
  Area := ScrolledAreaOf(PaintOf(View).Fragment).Size;
  Result := (Area.Width.Round > View.WindowWidth) or (Area.Height.Round > View.WindowHeight);
end;

{ position: fixed, with nothing in between that holds it }
function IsFixedToView(AnObject: TLayoutObject): Boolean;
begin
  Result := AnObject.IsBox and (AnObject.Style.Position = Kw.kFixed) and (AnObject.Container is TLayoutView);
end;

{ would it move against what is around it if somebody scrolled? }
function SticksToScroller(AnObject: TLayoutObject): Boolean;
var
  Style: TComputedStyle;
  Around, Scroller: TLayoutObject;
  Fragment: TPhysicalBoxFragment;
  Area, Shown: TPhysicalSize;
begin
  Style := AnObject.Style;
  if not HasStickyPosition(Style) then
    Exit(False);
  { in a box that stays where it is it does not move either }
  Around := AnObject;
  while (Around <> nil) and not (Around is TLayoutView) do
  begin
    if IsFixedToView(Around) then
      Exit(False);
    { the nearest one that scrolls is what it sticks to }
    if (Around <> AnObject) and (Around is TLayoutBox) and TLayoutBox(Around).IsScrollContainer then
      Break;
    Around := Around.Container;
  end;
  Scroller := StickyScroller(AnObject);
  if (Scroller = nil) or (PaintOf(Scroller) = nil) or (PaintOf(Scroller).Fragment = nil) then
    Exit(False);
  Fragment := PaintOf(Scroller).Fragment;
  Area := ScrolledAreaOf(Fragment).Size;
  { the page scrolls in the window, a box within its border }
  if Scroller is TLayoutView then
    Shown := TPhysicalSize.Create(LayoutUnit(TLayoutView(Scroller).WindowWidth),
      LayoutUnit(TLayoutView(Scroller).WindowHeight))
  else
    Shown := TPhysicalSize.Create((Fragment.Size.Width - Fragment.Border.HorizontalSum).ClampNegativeToZero,
      (Fragment.Size.Height - Fragment.Border.VerticalSum).ClampNegativeToZero);
  { it sticks only along the axis that can be scrolled }
  Result := not (Style.Left.IsAuto and Style.Right.IsAuto) and (Area.Width.Round > Shown.Width.Round)
    or not (Style.Top.IsAuto and Style.Bottom.IsAuto) and (Area.Height.Round > Shown.Height.Round);
end;

function DirectCompositingReasons(AnObject: TLayoutObject): TCompositingReasons;
var
  Style: TComputedStyle;
  Layer: TPaintLayer;
begin
  Result := [];
  { it was not laid out }
  if PaintOf(AnObject) = nil then
    Exit;
  Style := AnObject.Style;
  if IsLeafOf3dScene(AnObject) then
    Include(Result, kTransform3DSceneLeafReason);
  Layer := PaintOf(AnObject).Layer;
  { without a paint layer it can only be something in an svg }
  if Layer = nil then
  begin
    if (AnObject.SVG = nil) or (AnObject is TLayoutSVGRoot) then
      Exit;
    { a moved top or left means nothing in an svg }
    Result := Result + ReasonsForWillChange(Style) - [kWillChangeOtherReason] + ReasonsFor3dTransform(AnObject);
    if Style.HasBackdropFilter then
      Include(Result, kBackdropFilterReason);
    Exit;
  end;
  Result := Result + ReasonsForWillChange(Style) + ReasonsFor3dTransform(AnObject);
  { the depth of what is in it is only seen through this box }
  if (HasPerspective(Style) or Preserves3d(Style)) and Has3dDescendant(Layer) then
  begin
    if HasPerspective(Style) then
      Include(Result, kPerspectiveWith3DDescendantsReason);
    if Preserves3d(Style) then
      Include(Result, kPreserve3DWith3DDescendantsReason);
  end;
  { the page itself always has a layer }
  if AnObject is TLayoutView then
    Include(Result, kRootScrollerReason)
  else if IsFixedToView(AnObject) then
  begin
    { if nothing can be scrolled, a fixed box is like any other }
    if HasOverflow(AnObject.View) then
      Include(Result, kFixedPositionReason);
    { a phone can hide its address bar, and then the lower edge of the window moves }
    if not Style.Bottom.IsAuto and Style.Top.IsAuto then
      Result := Result + [kFixedPositionReason, kFixedToBottomReason];
  end
  else if SticksToScroller(AnObject) then
    Include(Result, kStickyPositionReason);
  if Style.HasBackdropFilter then
    Include(Result, kBackdropFilterReason);
end;

end.
