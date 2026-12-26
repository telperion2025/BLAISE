{ blink.paint_property_builder - finds out for each box how it is moved, what cuts it off and what is done to it as a
  whole. After Chromium 150's third_party/blink/renderer/core/paint/paint_property_tree_builder.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is
  different here:
  - The trees are made anew for each picture of the page, so there is nothing to compare with the last ones. Nodes that
    would change nothing are left out.
  - Nothing is animated or scrolled, and there are no transitions between views.
  - Only a page in the window is made of layers. For others, like the svg in an image, nothing is made that is only for
    layers, but an effect that a backdrop-filter in it needs. }
unit blink.paint_property_builder;

{$mode delphi}{$H+}

interface

uses
  blink.css_value_keywords, blink.image_resource, blink.layout_geometry, blink.layout_object, blink.layout_result,
  blink.paint_property_nodes;

{ fills in where each box of the page is, for blink.paint_layer. The page itself has the state Root. IsWindow: it will
  be made of layers }
procedure BuildPaintProperties(View: TLayoutView; Images: TImageLoader; Trees: TPropertyTrees;
  IsWindow: Boolean = False);
{ does it cut off what is in it, across and down? }
procedure GetOverflowClipAxes(AnObject: TLayoutObject; out ClipsX, ClipsY: Boolean);
{ of overflow-clip-margin: how far beyond its padding box something can still be seen. False if there is no
  such margin }
function OverflowClipMarginOutsets(Fragment: TPhysicalBoxFragment; out Outsets: TPhysicalBoxStrut): Boolean;

implementation

uses
  gfx.geometry, gfx.transform, skia.blend_mode, skia.path, blink.affine_transform, blink.clip_path,
  blink.nine_piece_image_painter, blink.svg_layout, blink.svg_layout_data, blink.svg_painter, blink.computed_style,
  blink.css_value, blink.css_values, blink.css_primitive_value, blink.dom,
  blink.fill_layer, blink.qualified_name, blink.form_state, blink.float_rounded_rect,
  blink.layout_style, blink.layout_unit, blink.length, blink.length_functions,
  blink.box_border_painter, blink.compositing_reason_finder, blink.compositor_filter_operations, blink.embedded_page,
  blink.filter_effect_builder, blink.paint_layer, blink.scrollable_overflow, blink.sticky_position,
  blink.style_transform, blink.visual_overflow;

type
  Kw = TCSSValueID;

  { where something goes that is in a box }
  TPlace = record
    Transform: TTransformNode;
    Clip: TClipNode;
    Offset: TPhysicalOffset;
  end;

  TContext = record
    Current: TPlace;
    { for those that are placed against another box than the one they are in }
    Absolute, Fixed: TPlace;
    Effect: TEffectNode;
    Flattens: Boolean;
    RenderingContext: Pointer;
    CanInheritBackface: Boolean;
  end;

  TPropertyBuilder = class
  private
    FTrees: TPropertyTrees;
    FImages: TImageLoader;
    FObject: TLayoutObject;
    FStyle: TComputedStyle;
    FData: TObjectPaint;
    FContext: TContext;
    FIsWindow: Boolean;
    { of FObject }
    FReasons: TCompositingReasons;
    FHasScale2d, FHasOtherTransform: Boolean;
    { clip-path leaves no more than this, and only a mask can do it }
    FNeedsClipPathMask: Boolean;
    FClipPathBounds: TRectF;
    { what is in a clipPath has no filters }
    FIsInClipper: Boolean;
    function Size: TPhysicalSize;
    function SizeInFloats: TSizeF;
    function HasTransform: Boolean;
    function NeedsIsolation: Boolean;
    function NeedsStickyTransform: Boolean;
    function NeedsScrolling: Boolean;
    function NeedsOffsetTranslation: Boolean;
    procedure UpdateOffset;
    procedure SetStickyRule;
    procedure AddTransform(const M: TTransform; const Box: TPhysicalRect; Backface: TBackfaceVisibility;
      Reasons: TCompositingReasons);
    procedure UpdateTransforms;
    procedure UseClip(Clip: TClipNode);
    procedure UpdateClipPath;
    function IsEffectForScale: Boolean;
    function NeedsEffect: Boolean;
    function LinesBox: TPhysicalRect;
    function MaskBounds(out Bounds: TRectF): Boolean;
    function CanUseCurrentClip: Boolean;
    procedure UseBackdropFilter;
    procedure UpdateEffect;
    function FiltersOfBox(out Reach: TRect): ICompositorFilters;
    procedure UpdateFilter;
    procedure AddClip(const LayoutRect: TRectF; const PaintRect: TFloatRoundedRect);
    procedure UpdateCssClip;
    function NeedsOverflowClip: Boolean;
    procedure UpdateOverflowClip;
    procedure UpdatePerspective;
    procedure UpdateScrolling;
    procedure UpdateEmbeddedPage;
    function IsInSVG: Boolean;
    procedure UpdateSVGTransform;
    procedure UpdateSVGContents;
    procedure Build(AnObject: TLayoutObject; const Context: TContext);
  end;

function IsInputOfType(AnObject: TLayoutObject; const Types: array of TInputType): Boolean;
var
  I: LongInt;
  Kind: TInputType;
begin
  Result := False;
  if (AnObject.Element = nil) or not AnObject.Element.HasTagName(kInputTag) then
    Exit;
  Kind := GetInputType(AnObject.Element);
  for I := 0 to High(Types) do
    if Kind = Types[I] then
      Exit(True);
end;

function IsInputButton(AnObject: TLayoutObject): Boolean;
begin
  Result := IsInputOfType(AnObject, [TInputType.kButton, TInputType.kSubmit, TInputType.kReset]);
end;

function IsMenuList(AnObject: TLayoutObject): Boolean;
begin
  Result := (AnObject.Element <> nil) and AnObject.Element.HasTagName(kSelectTag)
    and (AnObject.Style.EffectiveAppearance = TAppearance.kMenulist);
end;

{ the kind that is cut off at its content even if overflow says otherwise }
function RespectsCSSOverflow(AnObject: TLayoutObject): Boolean;
var
  Element: TElement;
begin
  if not AnObject.IsReplaced then
    Exit(True);
  Element := AnObject.Element;
  Result := (Element <> nil) and ((AnObject is TLayoutSVGRoot) or Element.HasTagName(kVideoTag)
    or Element.HasTagName(kCanvasTag) or Element.HasTagName(kImgTag) or Element.HasTagName(kIframeTag)
    or Element.HasTagName(kObjectTag) or Element.HasTagName(kEmbedTag) or Element.HasTagName(kFrameTag));
end;

procedure GetOverflowClipAxes(AnObject: TLayoutObject; out ClipsX, ClipsY: Boolean);
var
  Style: TComputedStyle;
begin
  Style := AnObject.Style;
  ClipsX := False;
  ClipsY := False;
  if not AnObject.IsBox then
    Exit;
  if (AnObject is TLayoutView)
    or (AnObject is TLayoutSVGRoot) and (AnObject.Element = AnObject.View.Document.DocumentElement)
    or AnObject.ShouldApplyPaintContainment or (AnObject is TLayoutTextControlSingleLine)
    or IsInputButton(AnObject) or IsMenuList(AnObject) or not RespectsCSSOverflow(AnObject) then
  begin
    ClipsX := True;
    ClipsY := True;
    Exit;
  end;
  if AnObject.IsReplaced then
  begin
    if Style.IsOverflowVisibleAlongBothAxes then
      Exit;
  end
  else if not AnObject.HasNonVisibleOverflow then
    Exit;
  ClipsX := TLayoutBox(AnObject).IsScrollContainer or (Style.OverflowX <> Kw.kVisible);
  ClipsY := TLayoutBox(AnObject).IsScrollContainer or (Style.OverflowY <> Kw.kVisible);
end;

type
  TClipMargin = record
    Box: TCSSValueID;
    Margin: TLayoutUnit;
  end;

function ClipMarginOf(Style: TComputedStyle): TClipMargin;
var
  Value: TCSSValue;

  procedure Take(Part: TCSSValue);
  begin
    if Part is TCSSIdentifierValue then
      Result.Box := TCSSIdentifierValue(Part).ValueID
    else if Part <> nil then
      Result.Margin := LayoutUnit(ComputedLength(Part, Style.EffectiveZoom).Pixels);
  end;

begin
  Result.Box := Kw.kPaddingBox;
  Result.Margin := LayoutUnit(0);
  Value := Style.OverflowClipMargin;
  if Value is TCSSValueList then
  begin
    Take(TCSSValueList(Value)[0]);
    if TCSSValueList(Value).Count > 1 then
      Take(TCSSValueList(Value)[1]);
  end
  else
    Take(Value);
end;

function OverflowClipMarginOutsets(Fragment: TPhysicalBoxFragment; out Outsets: TPhysicalBoxStrut): Boolean;
var
  ClipsX, ClipsY: Boolean;
  Margin: TClipMargin;
begin
  Outsets := Default(TPhysicalBoxStrut);
  if Fragment.Style.OverflowClipMargin = nil then
    Exit(False);
  GetOverflowClipAxes(Fragment.LayoutObject, ClipsX, ClipsY);
  Margin := ClipMarginOf(Fragment.Style);
  Result := ClipsX and ClipsY and not TLayoutBox(Fragment.LayoutObject).IsScrollContainer
    and ((Margin.Margin <> 0) or (Margin.Box <> Kw.kPaddingBox));
  if not Result then
    Exit;
  if Margin.Box = Kw.kBorderBox then
    Outsets := Fragment.Border
  else if Margin.Box = Kw.kContentBox then
    Outsets := -Fragment.Padding;
  Outsets := Outsets + TPhysicalBoxStrut.Create(Margin.Margin, Margin.Margin, Margin.Margin, Margin.Margin);
end;

function SnappedClip(const R: TPhysicalRect): TFloatRoundedRect;
begin
  Result := TFloatRoundedRect.Create(ToPixelSnappedRect(R));
end;

{ TPropertyBuilder }

function TPropertyBuilder.Size: TPhysicalSize;
begin
  if FData.Fragment <> nil then
    Result := FData.Fragment.Size
  else
    Result := Default(TPhysicalSize);
end;

function TPropertyBuilder.SizeInFloats: TSizeF;
var
  Whole: TPhysicalSize;
begin
  Whole := Size;
  Result := TSizeF.Create(Whole.Width.ToFloat, Whole.Height.ToFloat);
end;

function TPropertyBuilder.HasTransform: Boolean;
begin
  Result := FObject.IsBox and FStyle.HasTransform;
end;

function TPropertyBuilder.NeedsIsolation: Boolean;
begin
  Result := FObject.ShouldApplyPaintContainment or FStyle.ContainsStyle and FObject.ShouldApplyLayoutContainment;
end;

function TPropertyBuilder.NeedsStickyTransform: Boolean;
begin
  Result := HasStickyPosition(FStyle) and not FObject.IsTableColumn and (FObject.IsBox or (FData.Layer <> nil));
end;

function TPropertyBuilder.NeedsOffsetTranslation: Boolean;
begin
  Result := (FObject is TLayoutView) or NeedsIsolation or HasTransform or NeedsStickyTransform
    or (FObject is TLayoutSVGRoot) or (FData.Layer <> nil) and (HasReflection(FStyle) or FStyle.HasBackdropFilter
    or HasReferenceFilter(FStyle))
    or (FObject.IsBox or (FData.Layer <> nil)) and ((FStyle.BackfaceVisibility = Kw.kHidden) or (FReasons <> []))
    or IsFixedToView(FObject) or NeedsScrolling;
end;

{ is there anything to scroll? }
function TPropertyBuilder.NeedsScrolling: Boolean;

  { scrolling must not go on to the box around it, even if there is nothing to scroll here }
  function KeepsScrolling: Boolean;
  begin
    Result := (FObject is TLayoutBox) and TLayoutBox(FObject).IsScrollContainer
      and (FStyle.Visibility = Kw.kVisible) and ((FStyle.OverscrollBehaviorX = Kw.kContain)
      or (FStyle.OverscrollBehaviorX = Kw.kNone) or (FStyle.OverscrollBehaviorY = Kw.kContain)
      or (FStyle.OverscrollBehaviorY = Kw.kNone));
  end;

begin
  Result := FIsWindow and ((FObject is TLayoutView) or (FData.Fragment <> nil) and (ScrollsOverflow(FData.Fragment)
    or KeepsScrolling));
end;

{ a box that is moved as a whole starts at a whole pixel. What is left over goes on to those in it, unless they are
  scaled or turned }
procedure TPropertyBuilder.UpdateOffset;

  { something placed against an inline is counted from a box further out if the lines of that inline are in an
    anonymous block }
  function OffsetOfInlineContainer: TPhysicalOffset;
  var
    Around, Last: TLayoutObject;
  begin
    Result := Default(TPhysicalOffset);
    if not FObject.IsOutOfFlow then
      Exit;
    Around := FObject.Container;
    if (Around = nil) or Around.IsBox then
      Exit;
    Last := FObject.ContainingBlock;
    Around := Around.ContainingBlock;
    while (Around <> nil) and (Around <> Last) do
    begin
      if PaintOf(Around) <> nil then
        Result := Result + PaintOf(Around).Location;
      Around := Around.ContainingBlock;
    end;
  end;

var
  X, Y: LongInt;
  Rest: TPhysicalOffset;
  M: TTransform;
  KeepsX, KeepsY: Boolean;
  Scale: TVector2dF;
begin
  case FStyle.Position of
    Kw.kAbsolute: FContext.Current := FContext.Absolute;
    Kw.kFixed: FContext.Current := FContext.Fixed;
  end;
  if FObject.IsBox then
    FContext.Current.Offset := FContext.Current.Offset + FData.Location - OffsetOfInlineContainer;
  FData.HasOffsetTranslation := NeedsOffsetTranslation;
  if not FData.HasOffsetTranslation then
    Exit;
  X := FContext.Current.Offset.Left.Round;
  Y := FContext.Current.Offset.Top.Round;
  if NeedsIsolation then
    Rest := Default(TPhysicalOffset)
  else
  begin
    Rest := FContext.Current.Offset - TPhysicalOffset.Create(LayoutUnit(X), LayoutUnit(Y));
    if not Rest.IsZero and HasTransform then
    begin
      M := TTransform.Translation(0, 0);
      ApplyTranslate(FStyle, SizeInFloats, M);
      ApplyRotate(FStyle, M);
      ApplyScale(FStyle, M);
      ApplyTransformList(FStyle, SizeInFloats, M);
      KeepsX := M.IsIdentityOrTranslation;
      KeepsY := KeepsX;
      if not KeepsX and M.IsScaleOrTranslation then
      begin
        Scale := M.To2dScale;
        KeepsX := Scale.X = 1;
        KeepsY := Scale.Y = 1;
      end;
      if not KeepsX then
        Rest.Left := LayoutUnit(0);
      if not KeepsY then
        Rest.Top := LayoutUnit(0);
    end;
    if (FData.Layer <> nil) and (FReasons * [kWillChangeTransformReason, kWillChangeScaleReason,
      kWillChangeRotateReason] <> []) then
      Rest := Default(TPhysicalOffset);
  end;
  FContext.Current.Offset := Rest;
  FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform,
    TTransform.Translation(X, Y), 0, 0, 0, FContext.Flattens, FContext.RenderingContext, kBackfaceInherited,
    FReasons * kReasonsForOffset));
  if not NeedsStickyTransform then
    Exit;
  Rest := FContext.Current.Offset + ComputeStickyOffset(FObject);
  X := Rest.Left.Round;
  Y := Rest.Top.Round;
  FContext.Current.Offset := Rest - TPhysicalOffset.Create(LayoutUnit(X), LayoutUnit(Y));
  FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform,
    TTransform.Translation(X, Y), 0, 0, 0, FContext.Flattens, FContext.RenderingContext, kBackfaceInherited,
    FReasons * [kStickyPositionReason]));
  if kStickyPositionReason in FReasons then
    SetStickyRule;
end;

{ how it will move when the user scrolls }
procedure TPropertyBuilder.SetStickyRule;
var
  Constraints: TStickyConstraints;
  Rule: TStickyRule;
  Area: TPhysicalSize;
  Snapped: TVector2dF;
begin
  if not StickyConstraintsOf(FObject, Constraints) then
    Exit;
  Rule := Default(TStickyRule);
  Area := ScrolledAreaOf(PaintOf(Constraints.Scroller).Fragment).Size;
  { a direction in which nothing can be scrolled does not count }
  if Area.Width.Round > Constraints.Shown.Width.Round then
  begin
    Rule.HasLeft := not FStyle.Left.IsAuto;
    Rule.HasRight := not FStyle.Right.IsAuto;
    Rule.Left := FloatValueForLength(FStyle.Left, Constraints.Shown.Width.ToFloat);
    Rule.Right := FloatValueForLength(FStyle.Right, Constraints.Shown.Width.ToFloat);
  end;
  if Area.Height.Round > Constraints.Shown.Height.Round then
  begin
    Rule.HasTop := not FStyle.Top.IsAuto;
    Rule.HasBottom := not FStyle.Bottom.IsAuto;
    Rule.Top := FloatValueForLength(FStyle.Top, Constraints.Shown.Height.ToFloat);
    Rule.Bottom := FloatValueForLength(FStyle.Bottom, Constraints.Shown.Height.ToFloat);
  end;
  Rule.Shown := Constraints.Shown.ToRectF;
  Rule.Box := Constraints.Box.ToRectF;
  Rule.Room := Constraints.Room.ToRectF;
  Snapped := FContext.Current.Transform.Matrix.To2dTranslation;
  Rule.SnapX := Snapped.X - FData.StickyBoxOffset.Left.ToFloat;
  Rule.SnapY := Snapped.Y - FData.StickyBoxOffset.Top.ToFloat;
  Rule.ScrollerX := Constraints.Scroller;
  Rule.ScrollerY := Constraints.Scroller;
  Rule.ShiftsBox := StickyBoxAround(FObject, Constraints);
  Rule.ShiftsRoom := StickyBoxAround(Constraints.Holder, Constraints);
  FContext.Current.Transform.SetStickyRule(Rule);
end;

procedure TPropertyBuilder.AddTransform(const M: TTransform; const Box: TPhysicalRect; Backface: TBackfaceVisibility;
  Reasons: TCompositingReasons);
var
  Origin: TPointF;
  Z: Single;
begin
  Origin := TPointF.Create(0, 0);
  Z := 0;
  if HasTransform then
    Origin := TransformOriginOf(FStyle, Box.ToRectF, Z);
  FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform, M, Origin.X, Origin.Y, Z,
    FContext.Flattens, FContext.RenderingContext, Backface, FReasons * Reasons));
  if M.IsScale2d then
    FHasScale2d := FHasScale2d or not M.IsIdentity
  else
    FHasOtherTransform := True;
  if not M.Is2dTransform then
    FContext.Flattens := False;
end;

procedure TPropertyBuilder.UpdateTransforms;
var
  Box: TPhysicalRect;
  M, Identity: TTransform;
  Backface: TBackfaceVisibility;
  StartsContext: Boolean;
begin
  FHasScale2d := False;
  FHasOtherTransform := False;
  Identity := TTransform.Translation(0, 0);
  Box := TPhysicalRect.Create(FContext.Current.Offset, Size);
  if (FStyle.TransformBox = Kw.kContentBox) or (FStyle.TransformBox = Kw.kFillBox) then
    if FData.Fragment <> nil then
      Box.Contract(FData.Fragment.Border + FData.Fragment.Padding);
  if FObject.IsBox and not IsWordValue(FStyle.Translate, Kw.kNone) or (FReasons * kReasonsForTranslate <> []) then
  begin
    M := Identity;
    if FObject.IsBox then
      ApplyTranslate(FStyle, Box.ToRectF.Size, M);
    AddTransform(M, Box, kBackfaceInherited, kReasonsForTranslate);
  end;
  if FObject.IsBox and not IsWordValue(FStyle.Rotate, Kw.kNone) or (FReasons * kReasonsForRotate <> []) then
  begin
    M := Identity;
    if FObject.IsBox then
      ApplyRotate(FStyle, M);
    AddTransform(M, Box, kBackfaceInherited, kReasonsForRotate);
  end;
  if FObject.IsBox and not IsWordValue(FStyle.Scale, Kw.kNone) or (FReasons * kReasonsForScale <> []) then
  begin
    M := Identity;
    if FObject.IsBox then
      ApplyScale(FStyle, M);
    AddTransform(M, Box, kBackfaceInherited, kReasonsForScale);
  end;
  if (FStyle.BackfaceVisibility = Kw.kHidden) or (FReasons * kReasonsForTransform <> []) or FObject.IsBox
    and (not IsWordValue(FStyle.Transform, Kw.kNone) or Preserves3d(FStyle)) then
  begin
    M := Identity;
    if FObject.IsBox then
      ApplyTransformList(FStyle, Box.ToRectF.Size, M);
    StartsContext := FObject.IsBox and Preserves3d(FStyle) and (FContext.RenderingContext = nil);
    if StartsContext then
      FContext.RenderingContext := FObject;
    if FStyle.BackfaceVisibility = Kw.kHidden then
      Backface := kBackfaceHidden
    else if StartsContext or not FContext.CanInheritBackface or Has3dTransform(FStyle) then
      Backface := kBackfaceVisible
    else
      Backface := kBackfaceInherited;
    AddTransform(M, Box, Backface, kReasonsForTransform);
    if Preserves3d(FStyle) then
      FContext.Flattens := False
    else
    begin
      FContext.RenderingContext := nil;
      FContext.Flattens := True;
    end;
  end
  else if not FObject.IsAnonymous then
  begin
    FContext.RenderingContext := nil;
    FContext.Flattens := True;
  end;
end;

{ also for those in it that are placed against something further out }
procedure TPropertyBuilder.UseClip(Clip: TClipNode);
begin
  FContext.Current.Clip := Clip;
  FContext.Absolute.Clip := Clip;
  FContext.Fixed.Clip := Clip;
end;

procedure TPropertyBuilder.UpdateClipPath;
var
  Offset: TVector2dF;
  Path: TSkPath;
  R: TFloatRoundedRect;
  Clip: TClipNode;
  IsRounded: Boolean;
begin
  FNeedsClipPathMask := False;
  if (FData.Layer = nil) and not IsInSVG or not ClipPathBounds(FObject, FClipPathBounds) then
    Exit;
  Offset := TVector2dF.Create(0, 0);
  if not IsInSVG then
    Offset := TVector2dF.Create(FContext.Current.Offset.Left.ToFloat, FContext.Current.Offset.Top.ToFloat);
  FClipPathBounds.Offset(Offset.X, Offset.Y);
  if not PathOfClip(FObject, Offset, Path) then
  begin
    FNeedsClipPathMask := True;
    Exit;
  end;
  IsRounded := PathToRoundedRect(Path, R);
  if not IsRounded then
    R := TFloatRoundedRect.Create(gfx.geometry.ToEnclosingRect(FClipPathBounds));
  Clip := FTrees.Own(TClipNode.Create(FContext.Current.Clip, FContext.Current.Transform, FClipPathBounds, R));
  if not IsRounded then
  begin
    Clip.HasPath := True;
    Clip.Path := Path;
  end;
  FData.ClipPathClip := Clip;
  UseClip(Clip);
end;

{ what becomes smaller or larger as a whole is best drawn as one }
function TPropertyBuilder.IsEffectForScale: Boolean;
begin
  Result := FIsWindow and FHasScale2d and not FHasOtherTransform and not FObject.IsReplaced and (FData.Layer <> nil)
    and not FStyle.HasWillChange('transform') and not FStyle.HasWillChange('scale')
    and not FStyle.HasWillChange('rotate') and not FStyle.HasWillChange('translate')
    and not FData.Layer.HasBackdropFilterDescendant and not FStyle.HasBackdropFilter and not Preserves3d(FStyle);
end;

function TPropertyBuilder.NeedsEffect: Boolean;
begin
  if FNeedsClipPathMask or (FReasons * kReasonsForEffect <> []) or IsEffectForScale then
    Exit(True);
  if IsInSVG then
  begin
    if FObject.SVG.IsHidden then
      Exit(False);
    if FObject.SVG.IsContainer and HasGroupingProperty(FStyle) and HasNonIsolatedBlending(FObject) then
      Exit(True);
  end
  else if (FData.Layer = nil) or not FData.Layer.IsStackingContext then
    Exit(False);
  { behind something in it is only what it has drawn itself }
  if (FData.Layer <> nil) and FData.Layer.HasBackdropFilterDescendant and ((FData.ClipPathClip <> nil)
    or FStyle.HasWillChange('opacity') or FStyle.HasWillChange('filter') or FStyle.HasWillChange('backdrop-filter')
    or FStyle.HasWillChange('mix-blend-mode') or FStyle.HasWillChange('clip-path') or
      FStyle.HasWillChange('mask-image')) then
    Exit(True);
  if (FData.Layer <> nil) and (FStyle.BackdropFilter is TCSSValueList) then
    Exit(True);
  Result := (FData.Layer <> nil) and FData.Layer.HasNonIsolatedDescendantWithBlendMode
    or (FStyle.MixBlendMode <> Kw.kNormal) or (FStyle.Opacity <> 1) or HasMask(FStyle);
end;

{ around all pieces of an inline }
function TPropertyBuilder.LinesBox: TPhysicalRect;
var
  Item: TFragmentItem;
begin
  Result := Default(TPhysicalRect);
  if FData.Container <> nil then
    for Item in FData.Container.Items.Items do
      if Item.LayoutObject = FObject then
        Result.Unite(Item.Rect);
end;

function TPropertyBuilder.MaskBounds(out Bounds: TRectF): Boolean;
var
  R: TPhysicalRect;
begin
  Result := HasMask(FStyle);
  if IsInSVG then
    Result := MaskBoundsInSVG(FObject, FImages, Bounds);
  if not Result or IsInSVG and (FObject.SVG.Kind <> TSVGKind.kForeignObject) then
    Exit;
  R := TPhysicalRect.Create(Default(TPhysicalOffset), Size);
  if FData.Fragment = nil then
    R := LinesBox;
  R.Expand(MaskBoxImageOutsets(FStyle));
  R.Offset := R.Offset + FContext.Current.Offset;
  Bounds := R.ToRectF;
end;

{ not if there is something in it that something else cuts off }
function TPropertyBuilder.CanUseCurrentClip: Boolean;

  function IsCutOffOtherwise(Container: TLayoutObject): Boolean;
  begin
    Result := (Container <> nil) and (PaintOf(Container) <> nil)
      and (PaintOf(Container).Contents.Clip <> FContext.Current.Clip);
  end;

begin
  if FData.Layer = nil then
    Exit(True);
  Result := not IsCutOffOtherwise(FData.Layer.AbsoluteContainer) and not IsCutOffOtherwise(FData.Layer.FixedContainer);
end;

procedure TPropertyBuilder.UseBackdropFilter;
var
  Box: TPhysicalRect;
  Viewport: TSizeF;
  Filters: ICompositorFilters;
  Path: TSkPathBuilder;
begin
  if (FData.Layer = nil) or not (FStyle.BackdropFilter is TCSSValueList) then
    Exit;
  { there is a node that moves the corner here }
  Box := TPhysicalRect.Create(Default(TPhysicalOffset), Size);
  Viewport := SizeInFloats;
  if FData.Fragment = nil then
  begin
    Box := LinesBox;
    Viewport := Box.ToRectF.Size;
  end;
  Filters := BuildBackdropFilters(FObject, Box.ToRectF, Viewport, FImages, FTrees);
  if Filters.Count = 0 then
    Exit;
  Path.AddRRect(SnappedRoundedBorderWithOutsets(FStyle, Box, Default(TPhysicalBoxStrut)).ToSkRRect);
  FData.Effect.BackdropFilters := Filters;
  FData.Effect.BackdropBounds := Path.Detach;
end;

procedure TPropertyBuilder.UpdateEffect;
var
  OutputClip, Before: TClipNode;
  Mask, Combined: TRectF;
  IsMasked: Boolean;
  Last: TEffectNode;
  MaskReasons: TCompositingReasons;
begin
  if not NeedsEffect then
    Exit;
  Before := FContext.Current.Clip;
  IsMasked := MaskBounds(Mask);
  OutputClip := nil;
  if CanUseCurrentClip then
    OutputClip := FContext.Current.Clip;
  FData.Effect := FTrees.Own(TEffectNode.Create(FContext.Effect, FContext.Current.Transform, OutputClip,
    FStyle.Opacity, BlendModeOf(FStyle.MixBlendMode)));
  FContext.Effect := FData.Effect;
  FData.Effect.Reasons := FReasons * (kReasonsForEffect + kReasonsForEffectToo);
  FData.Effect.IsForScale := IsEffectForScale;
  MaskReasons := [];
  if FReasons * [kBackdropFilterReason, kWillChangeBackdropFilterReason] <> [] then
    MaskReasons := [kBackdropFilterMaskReason];
  UseBackdropFilter;
  { Chromium's compositor counts in whole steps }
  if not FIsWindow and (FData.Layer <> nil) and FData.Layer.HasBackdropFilterDescendant then
    FData.Effect.Opacity := Trunc(FStyle.Opacity * 255) / 255;
  if not IsMasked and not FNeedsClipPathMask then
    Exit;
  Combined := FClipPathBounds;
  if IsMasked then
  begin
    Combined := Mask;
    if FNeedsClipPathMask then
      Combined.Intersect(FClipPathBounds);
  end;
  FData.MaskClip := FTrees.Own(TClipNode.Create(Before, FContext.Current.Transform, Combined,
    TFloatRoundedRect.Create(gfx.geometry.ToEnclosingRect(Combined))));
  Last := FData.Effect;
  if IsMasked then
  begin
    FData.Mask := FTrees.Own(TEffectNode.Create(Last, FContext.Current.Transform, Before, 1, kSkBlendDstIn));
    FData.Mask.Reasons := MaskReasons;
    Last := FData.Mask;
  end;
  if FNeedsClipPathMask then
  begin
    FData.ClipPathMask := FTrees.Own(TEffectNode.Create(Last, FContext.Current.Transform, Before, 1, kSkBlendDstIn));
    if not IsMasked then
      FData.ClipPathMask.Reasons := MaskReasons;
  end;
  UseClip(FData.MaskClip);
end;

{ Reach: what they leave of all that is drawn with the box }
function TPropertyBuilder.FiltersOfBox(out Reach: TRect): ICompositorFilters;
var
  Box: TRectF;
  Viewport: TSizeF;
begin
  Box := TRectF.Create(0, 0, 0, 0);
  if HasFilterThatMovesPixels(FStyle) then
    Box := VisualOverflowOfLayer(FData.Layer).ToRectF;
  Viewport := SizeInFloats;
  if FData.Fragment = nil then
    Viewport := LinesBox.ToRectF.Size;
  Result := BuildFiltersOfBox(FObject, Box, not IsInSVG, Viewport, FData.Fragment, FContext.Current.Offset, FImages,
    FTrees);
  Reach := Result.MapRect(gfx.geometry.ToEnclosingRect(Box));
end;

procedure TPropertyBuilder.UpdateFilter;
var
  Filters: ICompositorFilters;
  Reach: TRect;
begin
  if FData.Layer <> nil then
  begin
    if not FStyle.HasFilter and not HasReflection(FStyle) and not (kWillChangeFilterReason in FReasons) then
      Exit;
    Filters := FiltersOfBox(Reach);
  end
  else
  begin
    if not IsInSVG or not FStyle.HasFilter and not (kWillChangeFilterReason in FReasons) or FIsInClipper then
      Exit;
    Filters := BuildFiltersInSVG(FObject, FImages, FTrees);
    Reach := Filters.MapRect(gfx.geometry.ToEnclosingRect(FObject.SVG.DecoratedBox));
  end;
  FData.Filter := FTrees.Own(TEffectNode.Create(FContext.Effect, FContext.Current.Transform, FContext.Current.Clip, 1,
    kSkBlendSrcOver));
  FData.Filter.Reasons := FReasons * (kReasonsForFilter + kReasonsForEffectToo);
  FContext.Effect := FData.Filter;
  if Filters.Count = 0 then
    Exit;
  FData.Filter.Filters := Filters;
  FData.Filter.FilterReach := Reach;
  if not Filters.MovesPixels then
    Exit;
  FData.FilterClip := FTrees.Own(TClipNode.Create(FContext.Current.Clip, FContext.Current.Transform,
    TRectF.Create(InfiniteIntRect), TFloatRoundedRect.Create(InfiniteIntRect)));
  FData.FilterClip.MovingFilter := FData.Filter;
  FContext.Current.Clip := FData.FilterClip;
end;

procedure TPropertyBuilder.AddClip(const LayoutRect: TRectF; const PaintRect: TFloatRoundedRect);
begin
  FContext.Current.Clip := FTrees.Own(TClipNode.Create(FContext.Current.Clip, FContext.Current.Transform, LayoutRect,
    PaintRect));
end;

{ the property clip }
procedure TPropertyBuilder.UpdateCssClip;
var
  Value: TCSSQuadValue;
  R: TPhysicalRect;
  Whole: TPhysicalSize;

  function Side(Part: TCSSValue; const OfWhole, IfAuto: TLayoutUnit): TLayoutUnit;
  begin
    if IsWordValue(Part, Kw.kAuto) then
      Exit(IfAuto);
    Result := ValueForLength(ComputedLength(Part, FStyle.EffectiveZoom), OfWhole);
  end;

var
  Before: TClipNode;
  Top, Right, Bottom, Left: TLayoutUnit;
begin
  if not FObject.IsOutOfFlow or not (FStyle.Clip is TCSSQuadValue) then
    Exit;
  Value := TCSSQuadValue(FStyle.Clip);
  Whole := Size;
  Top := Side(Value.Top, Whole.Height, LayoutUnit(0));
  Right := Side(Value.Right, Whole.Width, Whole.Width);
  Bottom := Side(Value.Bottom, Whole.Height, Whole.Height);
  Left := Side(Value.Left, Whole.Width, LayoutUnit(0));
  R := TPhysicalRect.Create(FContext.Current.Offset + TPhysicalOffset.Create(Left, Top),
    TPhysicalSize.Create(Right - Left, Bottom - Top));
  Before := FContext.Current.Clip;
  AddClip(R.ToRectF, SnappedClip(R));
  { those that are fixed to something further out are cut off too }
  if not FObject.CanContainFixed then
    if FContext.Fixed.Clip = Before then
      FContext.Fixed.Clip := FContext.Current.Clip
    else
      FContext.Fixed.Clip := FTrees.Own(TClipNode.Create(FContext.Fixed.Clip, FContext.Current.Transform, R.ToRectF,
        SnappedClip(R)));
end;

function TPropertyBuilder.NeedsOverflowClip: Boolean;
var
  ClipsX, ClipsY: Boolean;
begin
  GetOverflowClipAxes(FObject, ClipsX, ClipsY);
  Result := ClipsX or ClipsY;
  { an image is only drawn within its content anyway }
  if Result and (FObject is TLayoutImage) and not (FObject is TLayoutMedia) and not HasBorderRadius(FStyle) then
    Result := (ClipMarginOf(FStyle).Box <> Kw.kContentBox) and RespectsCSSOverflow(FObject);
end;

procedure TPropertyBuilder.UpdateOverflowClip;
var
  ClipsX, ClipsY, HasMargin: Boolean;
  Box, R: TPhysicalRect;
  Border, Padding, Outsets: TPhysicalBoxStrut;
  Inner: TFloatRoundedRect;
  InnerLayout: TRectF;
begin
  if (FData.Fragment = nil) or not FObject.IsBox or not NeedsOverflowClip then
    Exit;
  GetOverflowClipAxes(FObject, ClipsX, ClipsY);
  Box := TPhysicalRect.Create(FContext.Current.Offset, Size);
  Border := FData.Fragment.Border;
  Padding := FData.Fragment.Padding;
  if FObject is TLayoutView then
  begin
    Box.Size := TPhysicalSize.Create(LayoutUnit(TLayoutView(FObject).WindowWidth),
      LayoutUnit(TLayoutView(FObject).WindowHeight));
    AddClip(Box.ToRectF, SnappedClip(Box));
    Exit;
  end;
  if FObject.IsReplaced and not RespectsCSSOverflow(FObject) then
  begin
    Inner := SnappedRoundedBorderWithOutsets(FStyle, Box, -(Border + Padding));
    AddClip(Inner.Rect, Inner);
    Exit;
  end;
  HasMargin := OverflowClipMarginOutsets(FData.Fragment, Outsets);
  { round corners first }
  if HasBorderRadius(FStyle) and ClipsX and ClipsY then
  begin
    Inner := SnappedRoundedInnerBorder(FStyle, Box);
    R := Box;
    R.Contract(Border);
    if HasMargin then
    begin
      R.Expand(Outsets);
      Inner.OutsetWithCornerCorrection(TOutsetsF.TLBR(Outsets.Top.ToFloat, Outsets.Left.ToFloat,
        Outsets.Bottom.ToFloat, Outsets.Right.ToFloat));
    end;
    InnerLayout := R.ToRectF;
    AddClip(InnerLayout, Inner);
  end;
  R := Box;
  R.Contract(Border);
  if not ClipsX then
  begin
    R.Left := LayoutUnit(InfiniteIntRect.X);
    R.Width := LayoutUnit(InfiniteIntRect.Width);
  end;
  if not ClipsY then
  begin
    R.Top := LayoutUnit(InfiniteIntRect.Y);
    R.Height := LayoutUnit(InfiniteIntRect.Height);
  end;
  if HasMargin then
    R.Expand(Outsets);
  { the words of a menu must not run into its arrow }
  if IsMenuList(FObject) then
    R.Contract(Padding);
  AddClip(R.ToRectF, SnappedClip(R));
end;

procedure TPropertyBuilder.UpdatePerspective;
var
  M: TTransform;
  Origin: TPointF;
begin
  if not FObject.IsBox or (FStyle.Perspective = nil) or IsWordValue(FStyle.Perspective, Kw.kNone) then
    Exit;
  M := TTransform.Translation(0, 0);
  M.ApplyPerspectiveDepth(UsedPerspective(FStyle));
  Origin := PerspectiveOriginOf(FStyle, SizeInFloats);
  FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform, M,
    Origin.X + FContext.Current.Offset.Left.ToFloat, Origin.Y + FContext.Current.Offset.Top.ToFloat, 0,
    FContext.Flattens, FContext.RenderingContext));
  FContext.Flattens := False;
end;

{ what is in it moves when somebody scrolls. It starts where it would be without that }
procedure TPropertyBuilder.UpdateScrolling;
var
  Area: TScrollArea;
  Clip, Whole, Overflow: TPhysicalRect;
  Origin: TVector2dF;
  Contents: TRect;
  X, Y: LongInt;
begin
  if not NeedsScrolling then
    Exit;
  Clip := TPhysicalRect.Create(FContext.Current.Offset, Size);
  Clip.Contract(FData.Fragment.Border);
  Overflow := ScrollableOverflowOf(FData.Fragment);
  Whole := ScrolledAreaOf(FData.Fragment);
  if FObject is TLayoutView then
  begin
    Clip.Size := TPhysicalSize.Create(LayoutUnit(TLayoutView(FObject).WindowWidth),
      LayoutUnit(TLayoutView(FObject).WindowHeight));
    Whole.Unite(TPhysicalRect.Create(Whole.Offset, Clip.Size));
  end;
  X := (FData.Fragment.Border.Left - Whole.Left).Floor;
  Y := (FData.Fragment.Border.Top - Whole.Top).Floor;
  Area := TScrollArea.Create;
  Area.ContainerRect := ToPixelSnappedRect(Clip);
  Contents := ToPixelSnappedRect(TPhysicalRect.Create(Clip.Offset, Whole.Size));
  Contents.X := Overflow.Left.Round + X;
  Contents.Y := Overflow.Top.Round + Y;
  Contents.Union(Area.ContainerRect);
  Area.ContentsRect := Contents;
  Area.OverflowClip := FContext.Current.Clip;
  Area.IsScrollable := (FObject is TLayoutView) or (FStyle.OverflowX = Kw.kScroll) or (FStyle.OverflowX = Kw.kAuto)
    or (FStyle.OverflowY = Kw.kScroll) or (FStyle.OverflowY = Kw.kAuto);
  Area.IsPlain := (FObject.Element <> nil) and FObject.Element.HasTagName(kSelectTag)
    or (FObject is TLayoutTextControlSingleLine) or (FObject.Parent is TLayoutTextControlSingleLine);
  Area.WantsLayer := (FObject is TLayoutView) or (FReasons <> []) or FStyle.HasWillChange('scroll-position')
    or (FStyle.BackfaceVisibility = Kw.kHidden);
  Origin := TVector2dF.Create(X, Y);
  FContext.Current.Transform := FTrees.Own(TTransformNode.CreateForScrolling(FContext.Current.Transform, -Origin, Area,
    FContext.Flattens, FContext.RenderingContext, FReasons * kReasonsForScrolling));
  FContext.Current.Offset := FContext.Current.Offset + TPhysicalOffset.Create(LayoutUnit(X), LayoutUnit(Y));
end;

{ one from elsewhere has a layer of its own, so that it cannot be mixed up with this one }
procedure TPropertyBuilder.UpdateEmbeddedPage;
begin
  if FIsWindow and (FObject is TLayoutReplaced) and (TLayoutReplaced(FObject).Page <> nil)
    and TEmbeddedPage(TLayoutReplaced(FObject).Page).IsFromElsewhere then
    FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform,
      TTransform.Translation(0, 0), 0, 0, 0, FContext.Flattens, FContext.RenderingContext, kBackfaceInherited,
      [kIFrameReason]));
end;

{ --- what is in an svg }

function TPropertyBuilder.IsInSVG: Boolean;
begin
  Result := (FObject.SVG <> nil) and (FObject.SVG.Kind <> TSVGKind.kRoot);
end;

procedure TPropertyBuilder.UpdateSVGTransform;
var
  Reasons: TCompositingReasons;
begin
  { what is asked for by others is drawn by itself, and starts anew }
  if FObject.SVG.IsHidden then
  begin
    FContext.Current.Transform := FTrees.Root.Transform;
    FContext.Current.Clip := FTrees.Root.Clip;
    FContext.Current.Offset := Default(TPhysicalOffset);
    FContext.Absolute := FContext.Current;
    FContext.Fixed := FContext.Current;
    FContext.Effect := FTrees.Root.Effect;
  end;
  Reasons := FReasons * (kReasonsForTransform + kReasonsForTranslate + kReasonsForRotate + kReasonsForScale);
  if FObject.SVG.ToParent.IsIdentity and (Reasons = []) then
    Exit;
  FData.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform,
    FObject.SVG.ToParent.ToTransform, 0, 0, 0, FContext.Flattens, FContext.RenderingContext, kBackfaceInherited,
    Reasons * kReasonsForTransform));
  FContext.Current.Transform := FData.Transform;
  FContext.Flattens := True;
  FContext.RenderingContext := nil;
end;

{ the view box of an svg, and what is cut off around it }
procedure TPropertyBuilder.UpdateSVGContents;
var
  Snapped: TRect;
  M: TAffineTransform;
  Whole: TPhysicalSize;
  R: TRectF;
begin
  if FObject.SVG.Kind = TSVGKind.kRoot then
  begin
    Whole := Size;
    Snapped := ToPixelSnappedRect(TPhysicalRect.Create(FContext.Current.Offset, Whole));
    M := TAffineTransform.Translation(Snapped.X, Snapped.Y);
    if (FObject.Element = FObject.View.Document.DocumentElement) and not Whole.IsEmpty then
      M.Scale(Snapped.Width / Whole.Width.ToFloat, Snapped.Height / Whole.Height.ToFloat);
    M.PreConcat(FObject.SVG.ToParent);
    FContext.Current.Offset := Default(TPhysicalOffset);
    if M.IsIdentity then
      Exit;
    FContext.Current.Transform := FTrees.Own(TTransformNode.Create(FContext.Current.Transform, M.ToTransform, 0, 0, 0,
      FContext.Flattens, FContext.RenderingContext));
    FContext.Flattens := True;
    FContext.RenderingContext := nil;
  end
  else if (FObject.SVG.Kind = TSVGKind.kViewportContainer) and CutsOffOverflow(FStyle) then
  begin
    { the view box is part of the transform }
    M := FObject.SVG.LocalTransform.Inverse * FObject.SVG.ToParent;
    R := M.Inverse.MapRect(FObject.SVG.Viewport);
    AddClip(R, TFloatRoundedRect.Create(R));
    FData.OverflowClip := FContext.Current.Clip;
  end;
end;

procedure TPropertyBuilder.Build(AnObject: TLayoutObject; const Context: TContext);
var
  Child: TLayoutObject;
  ForChildren: TContext;
  WasInClipper: Boolean;
begin
  WasInClipper := FIsInClipper;
  if (AnObject.SVG <> nil) and (AnObject.SVG.Kind = TSVGKind.kClipper) then
    FIsInClipper := True;
  FObject := AnObject;
  FStyle := AnObject.Style;
  FData := PaintOf(AnObject);
  FContext := Context;
  FReasons := [];
  FHasScale2d := False;
  if FIsWindow and (FData <> nil) then
    FReasons := DirectCompositingReasons(AnObject);
  { an inline that takes no part in the lines, or a box that has not been laid out }
  if FData <> nil then
  begin
    if IsInSVG then
    begin
      UpdateSVGTransform;
      if FObject.IsBox then
        FContext.Current.Offset := FData.Location;
    end
    else
      UpdateOffset;
    if FObject is TLayoutView then
    begin
      FContext.Absolute.Transform := FContext.Current.Transform;
      FContext.Fixed.Transform := FContext.Current.Transform;
    end;
    FData.TransformBefore := FContext.Current.Transform;
    if not IsInSVG then
      UpdateTransforms;
    UpdateClipPath;
    UpdateEffect;
    UpdateCssClip;
    UpdateFilter;
    FData.PaintOffset := FContext.Current.Offset;
    FData.State := TPropertyState.Create(FContext.Current.Transform, FContext.Current.Clip, FContext.Effect);
    FContext.CanInheritBackface := FContext.Flattens;
    UpdateOverflowClip;
    UpdatePerspective;
    if FObject.SVG <> nil then
      UpdateSVGContents;
    UpdateScrolling;
    UpdateEmbeddedPage;
    FData.ContentsOffset := FContext.Current.Offset;
    FData.Contents := TPropertyState.Create(FContext.Current.Transform, FContext.Current.Clip, FContext.Effect);
  end
  else if not FObject.IsAnonymous then
  begin
    FContext.RenderingContext := nil;
    FContext.Flattens := True;
  end;
  if FObject.CanContainAbsolute then
    FContext.Absolute := FContext.Current;
  if FObject is TLayoutView then
  begin
    { these are not scrolled }
    FContext.Fixed := FContext.Current;
    FContext.Fixed.Transform := FData.State.Transform;
  end
  else if FObject.CanContainFixed then
    FContext.Fixed := FContext.Current;
  ForChildren := FContext;
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if not Child.IsText then
      Build(Child, ForChildren);
    Child := Child.NextSibling;
  end;
  FIsInClipper := WasInClipper;
end;

procedure BuildPaintProperties(View: TLayoutView; Images: TImageLoader; Trees: TPropertyTrees; IsWindow: Boolean);
var
  Builder: TPropertyBuilder;
  Context: TContext;

  { a phone can also move the window over the page, or look at it more closely }
  procedure AddWindow;
  var
    Area: TScrollArea;
    Node: TTransformNode;
  begin
    Node := Trees.Own(TTransformNode.Create(Context.Current.Transform, TTransform.Translation(0, 0), 0, 0, 0, True,
      nil, kBackfaceInherited, [kViewportReason]));
    Area := TScrollArea.Create;
    Area.ContainerRect := TRect.Create(0, 0, View.WindowWidth, View.WindowHeight);
    Area.ContentsRect := Area.ContainerRect;
    Area.IsScrollable := True;
    Context.Current.Transform := Trees.Own(TTransformNode.CreateForScrolling(Node, TVector2dF.Create(0, 0), Area, True,
      nil, [kViewportReason]));
  end;

begin
  Context := Default(TContext);
  Context.Current.Transform := Trees.Root.Transform;
  Context.Current.Clip := Trees.Root.Clip;
  if IsWindow then
    AddWindow;
  Context.Absolute := Context.Current;
  Context.Fixed := Context.Current;
  Context.Effect := Trees.Root.Effect;
  Context.Flattens := True;
  Context.CanInheritBackface := True;
  Builder := TPropertyBuilder.Create;
  Builder.FTrees := Trees;
  Builder.FImages := Images;
  Builder.FIsWindow := IsWindow;
  try
    Builder.Build(View, Context);
  finally
    Builder.Free;
  end;
end;

end.
