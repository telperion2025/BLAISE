{ blink.svg_painter - draws what is in an svg. After Chromium 150's
  third_party/blink/renderer/core/paint/{svg_root,svg_container,svg_shape,svg_image,svg_model_object,svg_object,
  svg_mask}_painter.cc, scoped_svg_paint_state.cc and the painting of core/paint/clip_path_clipper.cc and
  core/layout/svg/layout_svg_resource_{clipper,masker,pattern}.cc. Copyright The Chromium Authors, Copyright (C) 2006
  Nikolas Zimmermann, Copyright (C) Research In Motion Limited 2009-2010 and others; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE, and LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - No filters yet.
  - Nothing is kept: a pattern or a mask is drawn anew for each one that it is used by. }
unit blink.svg_painter;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.blend_mode, skia.paint, cc.paint_op_buffer, blink.affine_transform, blink.computed_style,
  blink.css_value, blink.fill_layer, blink.image_resource, blink.layout_object, blink.paint_artifact, blink.paint_layer,
  blink.svg_paint_servers, blink.text_decoration_painter;

type
  { a fill or a stroke, and the object that said it }
  TSVGContextPaint = record
    Owner: TLayoutObject;
    Value: TCSSValue;
  end;

  { what context-fill and context-stroke stand for }
  TSVGContextPaints = record
    IsKnown: Boolean;
    Fill, Stroke: TSVGContextPaint;
    { to the object that said them }
    Transform: TAffineTransform;
  end;

  TPaintLayerOnArtifact = procedure(Layer: TPaintLayer; Artifact: TPaintArtifact) of object;
  PAffineTransform = ^TAffineTransform;

  TSVGPainter = class
  private
    FImages: TImageLoader;
    FArtifact: TPaintArtifact;
    FContextPaints: TSVGContextPaints;
    { only the shapes count, and not how they are drawn }
    FIsClipMask: Boolean;
    { it is for a mask }
    FIsMask: Boolean;
    procedure PaintObject(AnObject: TLayoutObject);
    procedure PaintChildren(AnObject: TLayoutObject);
    procedure PaintContainer(AnObject: TLayoutObject);
    procedure PaintShape(AnObject: TLayoutObject);
    procedure PaintImage(AnObject: TLayoutObject);
    procedure PaintTextElement(AnObject: TLayoutObject);
    { some of the pieces of a text, and the inlines around them }
    procedure PaintTextItems(Text: TLayoutObject; First, Finish: LongInt);
    procedure PaintOutlinesInText(Text: TLayoutObject);
    function MakeTextPaints(AnObject: TLayoutObject; TextStyle: TComputedStyle;
      const ShaderTransform: TAffineTransform): TSVGTextPaints;
    procedure PaintOutlineOf(AnObject: TLayoutObject);
    procedure ApplyTransform(Data: TObjectPaint);
    procedure ApplyEffects(Data: TObjectPaint);
    procedure FinishEffects(AnObject: TLayoutObject; Data: TObjectPaint);
    procedure EndItemOf(AnObject: TLayoutObject);

    { what a fill or stroke really is, if it is taken from elsewhere }
    function Resolve(AnObject: TLayoutObject; Value: TCSSValue): TSVGContextPaint;
    function IsPainted(Value: TCSSValue): Boolean;
    { puts the colour, gradient or pattern into Flags. False if nothing is to be drawn }
    function PreparePaint(AnObject: TLayoutObject; IsStroke: Boolean; Additional: PAffineTransform;
      var Flags: TPaintFlags): Boolean;
    procedure DrawFill(Context: TPaintRecorder; AnObject: TLayoutObject; const Flags: TPaintFlags; IsEvenOdd: Boolean);
    procedure DrawStroke(Context: TPaintRecorder; AnObject: TLayoutObject);
    procedure DrawMarkers(Context: TPaintRecorder; AnObject: TLayoutObject);
    procedure DrawShape(Context: TPaintRecorder; AnObject: TLayoutObject);
    { the tile of a pattern }
    function PatternRecord(const Tile: TSVGPatternTile): IPaintRecord;
    procedure DrawMaskImage(Context: TPaintRecorder; AnObject: TLayoutObject; const Layer: TFillLayer;
      Composite: TSkBlendMode);
    procedure DrawMaskLayers(Context: TPaintRecorder; AnObject: TLayoutObject);

  public
    { for a foreignObject }
    OnPaintLayer: TPaintLayerOnArtifact;
    { what one of them draws for itself. Which: a marker, a pattern, a clipPath or a mask; anything else is drawn as it
      is, for a filter }
    function RecordOf(Which: TLayoutObject): IPaintRecord;
    { all goes to Artifact }
    constructor Create(Images: TImageLoader; Artifact: TPaintArtifact);
    { all that is in one. The state of the artifact is that of its content }
    procedure PaintRoot(Root: TLayoutObject);
    { of something in an svg }
    procedure PaintMask(AnObject: TLayoutObject);
    { for a box also: the mask that stands for its clip-path }
    procedure PaintClipPathMask(AnObject: TLayoutObject);
    { one layer of a mask of something with the box Box }
    procedure DrawMasker(Context: TPaintRecorder; Masker: TLayoutObject; const Box: TRectF; Zoom: Single;
      Composite: TSkBlendMode; AppliesType: Boolean);
  end;

{ the rectangle that a mask leaves of something with the box Box }
function MaskerBounds(Masker: TLayoutObject; const Box: TRectF; Zoom: Single): TRectF;
{ is there a mask? Then nothing is drawn outside of Bounds }
function MaskBoundsInSVG(AnObject: TLayoutObject; Images: TImageLoader; out Bounds: TRectF): Boolean;

implementation

uses
  Math, skia.canvas, skia.color, skia.color_filter, skia.matrix, skia.path, skia.rect, skia.shader, cc.paint_image,
  blink.background_geometry, blink.box_painter, blink.clip_path, blink.color, blink.css_image_values,
  blink.css_unit_type, blink.css_primitive_value, blink.css_value_keywords, blink.dom,
  blink.float_rounded_rect, blink.gradient, blink.graphics_context, blink.image, blink.layout_geometry,
  blink.layout_style, blink.layout_unit, blink.outline_painter, blink.paint_property_nodes, blink.qualified_name,
  blink.style_color, blink.style_image, blink.svg_layout, blink.svg_layout_data, blink.svg_length,
  blink.svg_marker_data, blink.svg_preserve_aspect_ratio, blink.font, blink.font_description, blink.layout_result,
  blink.text_painter;

type
  Kw = TCSSValueID;

constructor TSVGPainter.Create(Images: TImageLoader; Artifact: TPaintArtifact);
begin
  inherited Create;
  FArtifact := Artifact;
  FImages := Images;
end;

{ --- objects --- }

{ the boxes around it, and the properties of the svg itself, have been done already }
procedure TSVGPainter.PaintRoot(Root: TLayoutObject);
var
  Before: TSVGContextPaints;
begin
  if Root.SVG.HasEmptyViewBox then
    Exit;
  { an svg in a foreignObject must not see the colours of a use element around it }
  Before := FContextPaints;
  FContextPaints.IsKnown := False;
  PaintChildren(Root);
  FContextPaints := Before;
end;

procedure TSVGPainter.PaintChildren(AnObject: TLayoutObject);
var
  Child: TLayoutObject;
begin
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    PaintObject(Child);
    Child := Child.NextSibling;
  end;
end;

{ one object, by its kind. Afterwards all is as it was }
procedure TSVGPainter.PaintObject(AnObject: TLayoutObject);
var
  Before: TPropertyState;
  ContextPaints: TSVGContextPaints;
  Data: TObjectPaint;
begin
  { an element that has nothing to draw has no data }
  Data := PaintOf(AnObject);
  if (AnObject.SVG = nil) or (Data = nil) then
    Exit;
  { A layer that nothing shows of would only cost time: Skia does not draw it either. Drawings that move often have many
    parts that wait for their turn like this. }
  if (AnObject.Style.Opacity * 255 < 1) and (AnObject.Style.MixBlendMode = Kw.kNormal) and
    not (AnObject.SVG.Kind in [TSVGKind.kText, TSVGKind.kForeignObject]) then
    Exit;
  Before := FArtifact.State;
  ContextPaints := FContextPaints;
  case AnObject.SVG.Kind of
    TSVGKind.kContainer, TSVGKind.kViewportContainer: PaintContainer(AnObject);
    TSVGKind.kShape: PaintShape(AnObject);
    TSVGKind.kImage: PaintImage(AnObject);
    TSVGKind.kText: PaintTextElement(AnObject);
    TSVGKind.kForeignObject:
      if (Data.Layer <> nil) and Assigned(OnPaintLayer) then
        OnPaintLayer(Data.Layer, FArtifact);
  end;
  FContextPaints := ContextPaints;
  FArtifact.State := Before;
end;

{ in the trees there is a node for it, unless it does nothing }
procedure TSVGPainter.ApplyTransform(Data: TObjectPaint);
var
  State: TPropertyState;
begin
  if Data.Transform = nil then
    Exit;
  State := FArtifact.State;
  State.Transform := Data.Transform;
  FArtifact.State := State;
  { a gradient of the use element stays where it is, so the way back to it is counted along }
  if FContextPaints.IsKnown then
    FContextPaints.Transform := FContextPaints.Transform * TAffineTransform.From(Data.Transform.Matrix);
end;

{ does it have a filter that may draw something where there is nothing? }
function MakesSomething(Data: TObjectPaint): Boolean;
begin
  Result := (Data <> nil) and (Data.Filter <> nil) and Data.Filter.HasReferenceFilter;
end;

{ opacity, filters and clips. The innermost node is the one to draw with }
procedure TSVGPainter.ApplyEffects(Data: TObjectPaint);
var
  State: TPropertyState;
begin
  State := FArtifact.State;
  if Data.Filter <> nil then
    State.Effect := Data.Filter
  else if Data.Effect <> nil then
    State.Effect := Data.Effect;
  if Data.FilterClip <> nil then
    State.Clip := Data.FilterClip
  else if Data.MaskClip <> nil then
    State.Clip := Data.MaskClip
  else if Data.ClipPathClip <> nil then
    State.Clip := Data.ClipPathClip;
  FArtifact.State := State;
  { a chunk of its own, though perhaps nothing is drawn into it }
  if MakesSomething(Data) then
    FArtifact.EnsureChunk;
end;

{ draws the masks over what was drawn }
procedure TSVGPainter.FinishEffects(AnObject: TLayoutObject; Data: TObjectPaint);
begin
  if Data.Mask <> nil then
    PaintMask(AnObject);
  if Data.ClipPathMask <> nil then
    PaintClipPathMask(AnObject);
end;

{ as the last thing of the object, in the node that keeps only what is under the mask }
procedure TSVGPainter.PaintMask(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  Before: TPropertyState;
begin
  Data := PaintOf(AnObject);
  Before := FArtifact.State;
  FArtifact.State := TPropertyState.Create(Data.Mask.Space, Data.MaskClip, Data.Mask);
  DrawMaskLayers(FArtifact.BeginItem, AnObject);
  FArtifact.EndItem(gfx.geometry.ToEnclosingRect(Data.MaskClip.PaintRect.Rect));
  FArtifact.State := Before;
end;

{ a group, a use element or an svg within the svg }
procedure TSVGPainter.PaintContainer(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  State, Transformed: TPropertyState;
  Paints: TSVGContextPaints;
begin
  Data := PaintOf(AnObject);
  { a filter can fill even an empty group }
  if AnObject.SVG.HasEmptyViewBox or (AnObject.FirstChild = nil) and not MakesSomething(Data) then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  { a svg in the svg clips what is in it }
  if Data.OverflowClip <> nil then
  begin
    State := Transformed;
    State.Clip := Data.OverflowClip;
    FArtifact.State := State;
  end;
  ApplyEffects(Data);
  { what is used can ask for the colours of the use element with context-fill }
  if AnObject.Element.TagQName.Impl.SVGTag = kSVGUseTag then
  begin
    Paints.IsKnown := True;
    Paints.Fill := Resolve(AnObject, AnObject.Style.Fill);
    Paints.Stroke := Resolve(AnObject, AnObject.Style.Stroke);
    Paints.Transform := TAffineTransform.Identity;
    FContextPaints := Paints;
  end;
  PaintChildren(AnObject);
  FinishEffects(AnObject, Data);
  { the outline is not masked and not filtered }
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

{ rough edges may reach a little further than the shape }
procedure TSVGPainter.EndItemOf(AnObject: TLayoutObject);
var
  Outset: TRasterEffectOutset;
  Place: TRect;
begin
  { how far smooth edges can come out of the rectangle }
  Outset := kNoRasterOutset;
  if (AnObject.SVG.Kind = TSVGKind.kShape) and HasStroke(AnObject.Style) and (AnObject.SVG.StrokeWidth > 0) then
    { round and square ends come further out }
    if AnObject.Style.StrokeLinecap = Kw.kButt then
      Outset := kHalfPixelOutset
    else
      Outset := kWholePixelOutset;
  Place := gfx.geometry.ToEnclosingRect(AnObject.SVG.DecoratedBox);
  FArtifact.RecordHitTest(Place, IsClickedThrough(AnObject.Style));
  FArtifact.EndItem(Place, Outset);
end;

procedure TSVGPainter.PaintShape(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  Transformed: TPropertyState;
  IsShown: Boolean;
begin
  { a path, a line, a circle and so on }
  Data := PaintOf(AnObject);
  IsShown := AnObject.Style.Visibility = Kw.kVisible;
  { a hidden shape can still have a filter that draws }
  if (AnObject.SVG.Geometry = TSVGGeometry.kEmpty) or not IsShown and not MakesSomething(Data) then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  ApplyEffects(Data);
  { far from the window it need not be made ready }
  if IsShown and FArtifact.IsNear(gfx.geometry.ToEnclosingRect(AnObject.SVG.DecoratedBox)) then
  begin
    DrawShape(FArtifact.BeginItem, AnObject);
    EndItemOf(AnObject);
  end;
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

{ the element image }
procedure TSVGPainter.PaintImage(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  Transformed: TPropertyState;
  Style: TComputedStyle;
  Source: TStyleImage;
  Image: IImage;
  Dest, Part: TRectF;
  Ratio: TSVGPreserveAspectRatio;
  Size: TSizeF;
  Context: TPaintRecorder;
begin
  Style := AnObject.Style;
  Data := PaintOf(AnObject);
  if (AnObject.SVG.Image = nil) or (Style.Visibility <> Kw.kVisible) and not MakesSomething(Data) then
    Exit;
  Source := TStyleImage.OfResource(AnObject.SVG.Image);
  { not loaded, or broken }
  if not Source.CanRender then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  ApplyEffects(Data);
  { its filter works without it }
  if Style.Visibility <> Kw.kVisible then
  begin
    FArtifact.State := Transformed;
    Exit;
  end;
  Context := FArtifact.BeginItem;
  Dest := AnObject.SVG.ObjectBox;
  { an svg as a picture is made in the size that it is drawn in }
  Size := TSizeF.Create(Dest.Width * Style.EffectiveZoom, Dest.Height * Style.EffectiveZoom);
  Ratio := TSVGPreserveAspectRatio.Parse(SVGAttribute(AnObject.Element, kSVGPreserveAspectRatioAttr));
  { stretched, so the size of the picture itself decides }
  if Ratio.IsNone then
    Size := Source.ImageSize(Style.EffectiveZoom, Size);
  Image := nil;
  if not Size.IsEmpty then
    Image := Source.GetImage(Style, Size);
  if Image <> nil then
  begin
    Part := TRectF.Create(TPointF.Create(0, 0), Image.Size);
    { preserveAspectRatio makes one of the two smaller }
    Ratio.TransformRect(Dest, Part);
    Image.Draw(Context, Dest, Part, kSkBlendSrcOver, ImageQualityOf(Style));
  end;
  EndItemOf(AnObject);
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

{ not clipped by the properties of the object }
procedure TSVGPainter.PaintOutlineOf(AnObject: TLayoutObject);
var
  Rects: TOutlineRects;
  VisualRect: TRect;
begin
  if FIsClipMask or not AnObject.Style.HasOutline or (AnObject.Style.Visibility <> Kw.kVisible) then
    Exit;
  SetLength(Rects, 1);
  { a text is outlined without its strokes }
  if AnObject.SVG.IsText then
    Rects[0] := TPhysicalRect.EnclosingRect(AnObject.SVG.ObjectBox)
  else
    Rects[0] := TPhysicalRect.EnclosingRect(AnObject.SVG.DecoratedBox);
  if not OutlineVisualRect(Rects, AnObject.Style, VisualRect) then
    Exit;
  PaintOutline(FArtifact.BeginItem, Rects, AnObject.Style);
  FArtifact.EndItem(VisualRect);
end;

{ --- texts --- }

{ the element text, whose letters were placed by a layout of their own }
procedure TSVGPainter.PaintTextElement(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  Transformed: TPropertyState;
  Fragment: TPhysicalBoxFragment;
begin
  Fragment := TPhysicalBoxFragment(AnObject.SVG.Content);
  if (Fragment = nil) or (Fragment.Items = nil) then
    Exit;
  Data := PaintOf(AnObject);
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  ApplyEffects(Data);
  { all in it, from the first item on }
  PaintTextItems(AnObject, 0, Length(Fragment.Items.Items));
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  if not FIsClipMask then
    PaintOutlinesInText(AnObject);
  PaintOutlineOf(AnObject);
end;

{ First and Finish are places in the list of items }
procedure TSVGPainter.PaintTextItems(Text: TLayoutObject; First, Finish: LongInt);
var
  Fragment: TPhysicalBoxFragment;
  Item: TFragmentItem;
  Before: TPropertyState;
  Data: TObjectPaint;
begin
  Fragment := TPhysicalBoxFragment(Text.SVG.Content);
  while First < Finish do
  begin
    Item := Fragment.Items.Items[First];
    case Item.ItemType of
      { a tspan can have a mask or a clip-path of its own }
      TFragmentItemType.kBox:
        begin
          Data := PaintOf(Item.LayoutObject);
          if not Item.IsHiddenForPaint then
          begin
            Before := FArtifact.State;
            if Data <> nil then
              ApplyEffects(Data);
            PaintTextItems(Text, First + 1, First + Item.DescendantsCount);
            if Data <> nil then
              FinishEffects(Item.LayoutObject, Data);
            FArtifact.State := Before;
          end;
          { all in it is done }
          Inc(First, Item.DescendantsCount);
          Continue;
        end;
      TFragmentItemType.kText:
        if (Item.SVG <> nil) and IsTextVisible(Item) then
        begin
          PaintTextInSVG(FArtifact.BeginItem, Fragment, First, MakeTextPaints);
          { the letters of the whole parent are taken, which is simpler and never too small }
          FArtifact.EndItem(gfx.geometry.ToEnclosingRect(VisualBoxOfText(Item.LayoutObject.Parent,
            Item.LayoutObject.Parent.SVG.ObjectBox)));
        end;
    end;
    Inc(First);
  end;
end;

{ after all letters, so that no letter covers them }
procedure TSVGPainter.PaintOutlinesInText(Text: TLayoutObject);
var
  Item: TFragmentItem;
begin
  for Item in TPhysicalBoxFragment(Text.SVG.Content).Items.Items do
    if (Item.ItemType = TFragmentItemType.kBox) and not Item.IsHiddenForPaint then
      PaintOutlineOf(Item.LayoutObject);
end;

{ the fill and the stroke of a text, in the order that paint-order asks for }
function TSVGPainter.MakeTextPaints(AnObject: TLayoutObject; TextStyle: TComputedStyle;
  const ShaderTransform: TAffineTransform): TSVGTextPaints;
var
  Style: TComputedStyle;
  M: TAffineTransform;
  Factor: Single;

  procedure Add(IsStroke: Boolean);
  var
    Flags: TPaintFlags;
    Value: TCSSValue;
  begin
    Value := Style.Fill;
    if IsStroke then
      Value := Style.Stroke;
    if not IsPainted(Value) or IsStroke and not HasStroke(Style) then
      Exit;
    { only the way it is painted matters here, the colour comes after this }
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
    if not PreparePaint(AnObject, IsStroke, @M, Flags) then
      Exit;
    if IsStroke then
      { letters are shaped larger, so their lines must be wider too }
      SetTextStrokeOf(AnObject, Flags.Paint, Factor);
    { the stroke goes first if it is to be below }
    if IsStroke = StrokesFirst(Style) then
      Insert(Flags, Result, 0)
    else
      Insert(Flags, Result, Length(Result));
  end;

begin
  Result := nil;
  { for a clip each letter is just black }
  if FIsClipMask then
  begin
    SetLength(Result, 1);
    Result[0] := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
    Exit;
  end;
  Style := AnObject.Style;
  M := ShaderTransform;
  Factor := 1;
  { a stroke that keeps its width on the screen is not scaled with the letters }
  if Style.VectorEffect <> Kw.kNonScalingStroke then
    if AnObject.SVG.IsText then
      Factor := AnObject.SVG.ScalingFactor
    else if Style.Font.Description.TextRendering <> kGeometricPrecision then
      Factor := ScreenScalingFactor(AnObject);
  { Add puts each in its place }
  Add(False);
  Add(True);
  if Result <> nil then
    { only the lower one of the two casts a shadow }
    Result[0].Looper := TextShadowLooper(Style, True);
end;

{ --- colours --- }

{ context-fill and context-stroke mean the paint of the use element or of the marked shape }
function TSVGPainter.Resolve(AnObject: TLayoutObject; Value: TCSSValue): TSVGContextPaint;
begin
  if IsWordValue(Value, Kw.kContextFill) then
  begin
    if FContextPaints.IsKnown then
      Exit(FContextPaints.Fill);
    { outside of these it means none }
    Value := nil;
  end
  else if IsWordValue(Value, Kw.kContextStroke) then
  begin
    if FContextPaints.IsKnown then
      Exit(FContextPaints.Stroke);
    Value := nil;
  end;
  Result.Owner := AnObject;
  Result.Value := Value;
end;

{ whose object it is does not matter here }
function TSVGPainter.IsPainted(Value: TCSSValue): Boolean;
begin
  Value := Resolve(nil, Value).Value;
  Result := (Value <> nil) and not IsWordValue(Value, Kw.kNone);
end;

{ Additional: a transform that the drawing is under, but the paint must not be }
function TSVGPainter.PreparePaint(AnObject: TLayoutObject; IsStroke: Boolean; Additional: PAffineTransform;
  var Flags: TPaintFlags): Boolean;
var
  Style: TComputedStyle;
  Value, Url: TCSSValue;
  Paint: TSVGContextPaint;
  Opacity: Single;
  Color: TColor;

  { a mask can be asked to count with linear colours }
  procedure FilterColors;
  begin
    if FIsMask and (Style.ColorInterpolation = Kw.kLinearrgb) then
      Flags.Paint.ColorFilter := SkMakeSRGBToLinearColorFilter;
  end;

  { a gradient or a pattern that a url() names }
  function ApplyServer: Boolean;
  var
    Box: TRectF;
    Server: TLayoutObject;
    Before, M: TAffineTransform;
    Gradient: TGradient;
    Tile: TSVGPatternTile;
  begin
    Before := TAffineTransform.Identity;
    if Additional <> nil then
      Before := Additional^;
    { it belongs to another object, so it has to be moved into the space of that one }
    if (IsWordValue(Value, Kw.kContextFill) or IsWordValue(Value, Kw.kContextStroke)) and FContextPaints.IsKnown then
      Before := Before * FContextPaints.Transform.Inverse;
    { from 0 to 1 means the box of the object that said it }
    Box := ReferenceBoxOf(Paint.Owner);
    Server := ResourceOfUrl(Url, Paint.Owner, TSVGKind.kGradient);
    if Server <> nil then
    begin
      { one without colours paints nothing }
      Gradient := MakeSVGGradient(Server, Box, M);
      if Gradient = nil then
        Exit(False);
      Flags.Shader := MakePaintShader(Gradient.CreateShader((Before * M).ToSkMatrix));
      { hides the steps between colours that are nearly the same }
      Flags.Paint.Dither := True;
      Gradient.Free;
      Exit(True);
    end;
    { no gradient, so perhaps a pattern }
    Server := ResourceOfUrl(Url, Paint.Owner, TSVGKind.kPattern);
    if (Server = nil) or not MakeSVGPattern(Server, Box, Tile) then
      Exit(False);
    { its tile is drawn once and then repeated in both directions }
    Flags.Shader := MakeRecordPaintShader(PatternRecord(Tile), TSkRect.MakeWH(Tile.Size.Width, Tile.Size.Height),
      kSkTileRepeat, kSkTileRepeat, (Before * Tile.Transform).ToSkMatrix);
    Flags.Quality := kFilterLow;
    Result := True;
  end;

begin
  Style := AnObject.Style;
  if IsStroke then
  begin
    Value := Style.Stroke;
    Opacity := Style.StrokeOpacity;
  end
  else
  begin
    Value := Style.Fill;
    Opacity := Style.FillOpacity;
  end;
  Paint := Resolve(AnObject, Value);
  Url := Paint.Value;
  { with what is to be taken if there is none }
  if (Url is TCSSValueList) and (TCSSValueList(Url).Count > 0) then
  begin
    Paint.Value := nil;
    if TCSSValueList(Url).Count > 1 then
      Paint.Value := TCSSValueList(Url)[1];
    Url := TCSSValueList(Url)[0];
  end;
  if Url is TCSSURIValue then
  begin
    { the shader has the colours, so the paint only gives the opacity }
    if ApplyServer then
    begin
      { rounded to one of 256 steps, as Chromium does }
      Flags.Paint.Color := TSkColor4f.Create(0, 0, 0, Single(EnsureRange(Floor(Double(Single(Opacity * 255)) + 0.5), 0,
        255)) / 255);
      FilterColors;
      Exit(True);
    end;
    { there is no other colour to fall back to }
    if Paint.Value = Url then
      Exit(False);
  end;
  if (Paint.Value = nil) or IsWordValue(Paint.Value, Kw.kNone) then
    Exit(False);
  { of the one that is drawn, also if another gave the colour }
  Color := ResolveColor(Paint.Value, Style.CurrentColor);
  Color.Alpha := Color.Alpha * Opacity;
  Flags.Paint.Color := Color.ToSkColor4f;
  FilterColors;
  Result := True;
end;

{ --- shapes --- }

{ simple shapes are drawn as such, which is faster than their path }
procedure TSVGPainter.DrawFill(Context: TPaintRecorder; AnObject: TLayoutObject; const Flags: TPaintFlags;
  IsEvenOdd: Boolean);
var
  Path: TSkPath;
begin
  case AnObject.SVG.Geometry of
    TSVGGeometry.kRectangle: Context.DrawRect(ToSkRect(AnObject.SVG.ObjectBox), Flags);
    TSVGGeometry.kCircle, TSVGGeometry.kEllipse: Context.DrawOval(ToSkRect(AnObject.SVG.ObjectBox), Flags);
  else
    Path := AnObject.SVG.Path;
    { what is inside where the path crosses itself }
    Path.FillType := kSkWinding;
    if IsEvenOdd then
      Path.FillType := kSkEvenOdd;
    Context.DrawPath(Path, Flags);
  end;
end;

procedure TSVGPainter.DrawStroke(Context: TPaintRecorder; AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Flags: TPaintFlags;
  Additional: PAffineTransform;
  Geometry: TSVGGeometry;
begin
  Data := AnObject.SVG;
  Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1));
  Additional := nil;
  Geometry := Data.Geometry;
  { the line has the same width whatever the scale of the shape is }
  if Data.HasNonScalingStroke then
  begin
    Additional := @Data.NonScalingTransform;
    Geometry := TSVGGeometry.kPath;
  end;
  if not PreparePaint(AnObject, True, Additional, Flags) then
    Exit;
  { crisp edges mean that no pixel is half covered }
  Flags.Paint.AntiAlias := not (AnObject.Style.ShapeRendering = Kw.kCrispedges)
    and not (AnObject.Style.ShapeRendering = Kw.kOptimizespeed);
  SetStrokeOf(AnObject, Flags.Paint, True);
  if Data.HasNonScalingStroke then
  begin
    { back to the screen, where the path has been transformed already }
    Context.Save;
    Context.Concat(Data.NonScalingTransform.Inverse.ToSkM44);
  end;
  case Geometry of
    TSVGGeometry.kRectangle: Context.DrawRect(ToSkRect(Data.ObjectBox), Flags);
    TSVGGeometry.kCircle, TSVGGeometry.kEllipse: Context.DrawOval(ToSkRect(Data.ObjectBox), Flags);
  else
    if Data.HasNonScalingStroke then
      Context.DrawPath(Data.NonScalingPath, Flags)
    else
      Context.DrawPath(Data.Path, Flags);
  end;
  if Data.HasNonScalingStroke then
    Context.Restore;
end;

{ at the start, in the middle and at the end of a path }
procedure TSVGPainter.DrawMarkers(Context: TPaintRecorder; AnObject: TLayoutObject);
var
  Position: TSVGMarkerPosition;
  Marker: TLayoutObject;
  Width: Single;
  M: TAffineTransform;
  Before, Paints: TSVGContextPaints;
begin
  if AnObject.SVG.Markers = nil then
    Exit;
  Width := StrokeWidthForMarkers(AnObject);
  for Position in AnObject.SVG.Markers do
  begin
    Marker := MarkerFor(AnObject, Position);
    { a marker with a viewBox of no size is not drawn }
    if (Marker = nil) or Marker.SVG.HasEmptyViewBox then
      Continue;
    { to the point, turned along the path, and as large as the line is wide }
    M := MarkerTransformation(Marker, Position, Width);
    Context.Save;
    Context.Concat(M.ToSkM44);
    if CutsOffOverflow(Marker.Style) then
      Context.ClipRect(ToSkRect(Marker.SVG.Viewport));
    Before := FContextPaints;
    if Before.IsKnown then
      M.PostConcat(Before.Transform);
    { a marker can take the colours of its shape }
    Paints.IsKnown := True;
    Paints.Fill := Resolve(AnObject, AnObject.Style.Fill);
    Paints.Stroke := Resolve(AnObject, AnObject.Style.Stroke);
    Paints.Transform := M;
    FContextPaints := Paints;
    Context.DrawRecord(RecordOf(Marker));
    FContextPaints := Before;
    Context.Restore;
  end;
end;

{ fill, stroke and markers, in the order of paint-order }
procedure TSVGPainter.DrawShape(Context: TPaintRecorder; AnObject: TLayoutObject);
type
  TPart = (kFillPart, kStrokePart, kMarkerPart);
var
  Style: TComputedStyle;
  AntiAlias: Boolean;
  Flags: TPaintFlags;
  { each only once, even if it is named twice }
  Done: set of TPart;
  Part: TPart;
  I: LongInt;

  procedure Draw(Which: TPart);
  begin
    if Which in Done then
      Exit;
    Include(Done, Which);
    case Which of
      kFillPart:
        if IsPainted(Style.Fill) then
        begin
          Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), AntiAlias);
          if PreparePaint(AnObject, False, nil, Flags) then
            DrawFill(Context, AnObject, Flags, Style.FillRule = Kw.kEvenodd);
        end;
      kStrokePart:
        if IsPainted(Style.Stroke) and (AnObject.SVG.StrokeWidth > 0) then
          { nothing after it is drawn if it cannot be }
          if AnObject.SVG.HasNonScalingStroke and not AnObject.SVG.NonScalingTransform.IsInvertible then
            Done := [kFillPart, kStrokePart, kMarkerPart]
          else
            DrawStroke(Context, AnObject);
      kMarkerPart: DrawMarkers(Context, AnObject);
    end;
  end;

  { one of the words fill, stroke and markers }
  procedure DrawWord(Value: TCSSValue);
  begin
    if IsWordValue(Value, Kw.kFill) then
      Draw(kFillPart)
    else if IsWordValue(Value, Kw.kStroke) then
      Draw(kStrokePart)
    else if IsWordValue(Value, Kw.kMarkers) then
      Draw(kMarkerPart);
  end;

begin
  { only the shape counts for a clip }
  Style := AnObject.Style;
  AntiAlias := not (Style.ShapeRendering = Kw.kCrispedges) and not (Style.ShapeRendering = Kw.kOptimizespeed);
  if FIsClipMask then
  begin
    DrawFill(Context, AnObject, TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), AntiAlias),
      Style.ClipRule = Kw.kEvenodd);
    Exit;
  end;
  Done := [];
  if Style.PaintOrder is TCSSValueList then
    for I := 0 to TCSSValueList(Style.PaintOrder).Count - 1 do
      DrawWord(TCSSValueList(Style.PaintOrder)[I])
  else
    DrawWord(Style.PaintOrder);
  { those that were not named come after the others }
  for Part := kFillPart to kMarkerPart do
    Draw(Part);
end;

{ --- others that are drawn in it --- }

{ drawn into an artifact of its own, from which the commands are taken }
function TSVGPainter.RecordOf(Which: TLayoutObject): IPaintRecord;
var
  Outer: TPaintArtifact;
  WasClipMask, WasMask: Boolean;
  List: TDisplayItemList;
  Paints: TSVGContextPaints;
  Child: TLayoutObject;
begin
  Outer := FArtifact;
  WasClipMask := FIsClipMask;
  WasMask := FIsMask;
  Paints := FContextPaints;
  FArtifact := TPaintArtifact.CreateWithin(Outer.Trees);
  case Which.SVG.Kind of
    TSVGKind.kMarker:
      begin
        FIsClipMask := False;
        PaintContainer(Which);
      end;
    TSVGKind.kClipper:
      begin
        FIsClipMask := True;
        { only shapes and text cut anything out, not groups }
        Child := Which.FirstChild;
        while Child <> nil do
        begin
          if ContributesToClip(Child) then
            { as if there were nothing but this one }
            PaintObject(Child);
          Child := Child.NextSibling;
        end;
      end;
    TSVGKind.kContainer, TSVGKind.kViewportContainer, TSVGKind.kShape, TSVGKind.kImage, TSVGKind.kText,
      TSVGKind.kForeignObject, TSVGKind.kInline, TSVGKind.kInlineText: PaintObject(Which);
  { a pattern or a mask: all that is in it }
  else
    FContextPaints.IsKnown := False;
    FIsClipMask := False;
    if Which.SVG.Kind = TSVGKind.kMasker then
      FIsMask := True;
    PaintChildren(Which);
  end;
  List := FArtifact.ToDisplayList(FArtifact.Trees.Root);
  Result := List.AsRecord;
  List.Free;
  FArtifact.Free;
  { as it was, for the object that is being drawn }
  FArtifact := Outer;
  FIsClipMask := WasClipMask;
  FIsMask := WasMask;
  FContextPaints := Paints;
end;

{ in the units of the pattern, moved to its tile }
function TSVGPainter.PatternRecord(const Tile: TSVGPatternTile): IPaintRecord;
var
  Recorder: TPaintRecorder;
begin
  Recorder := TPaintRecorder.Create;
  Recorder.Save;
  Recorder.Concat(Tile.ContentTransform.ToSkM44);
  Recorder.DrawRecord(RecordOf(Tile.Content));
  Recorder.Restore;
  Result := Recorder.Finish;
  Recorder.Free;
end;

{ the clipPath is drawn in black, and keeps only what is under it }
procedure TSVGPainter.PaintClipPathMask(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  Before: TPropertyState;
  Context: TPaintRecorder;
  Clipper, Owner: TLayoutObject;
  Box: TRectF;
  IsFirst, IsDone: Boolean;
  Path: TSkPath;
begin
  Data := PaintOf(AnObject);
  Before := FArtifact.State;
  FArtifact.State := TPropertyState.Create(Data.ClipPathMask.Space, Data.ClipPathMask.OutputClip, Data.ClipPathMask);
  Context := FArtifact.BeginItem;
  Context.Save;
  { a box is moved, but in an svg the transform has done that }
  if (AnObject.SVG = nil) or (AnObject.SVG.Kind = TSVGKind.kRoot) then
    Context.Translate(Data.PaintOffset.Left.ToFloat, Data.PaintOffset.Top.ToFloat);
  Box := ClipReferenceBox(AnObject);
  IsFirst := True;
  IsDone := False;
  Owner := AnObject;
  { a clipPath can have a clip-path itself, and that one too }
  while not IsDone do
  begin
    Clipper := ClipperOf(Owner);
    if Clipper = nil then
      Break;
    { the first is drawn, each further one takes away from it }
    if IsFirst then
      Context.Save
    else
      Context.BeginLayer(kSkBlendDstIn);
    { the next one is simple enough to be a path, and then it is the last }
    if HasClipPath(Clipper.Style) and PathOfNestedClip(Clipper, Box, AnObject, Path) then
    begin
      Context.ClipPath(Path, True);
      IsDone := True;
    end;
    Context.Concat(ClipContentTransform(Clipper, Box, AnObject).ToSkM44);
    Context.DrawRecord(RecordOf(Clipper));
    if IsFirst then
      Context.Restore
    else
      Context.EndLayer;
    IsFirst := False;
    Owner := Clipper;
  end;
  Context.Restore;
  FArtifact.EndItem(gfx.geometry.ToEnclosingRect(Data.MaskClip.PaintRect.Rect));
  FArtifact.State := Before;
end;

{ --- masks --- }

{ x, y, width and height of the mask element }
function MaskerBounds(Masker: TLayoutObject; const Box: TRectF; Zoom: Single): TRectF;
var
  Element: TElement;
  OfBox: Boolean;

  { without the attribute it is one tenth larger than the box on each side }
  function Side(Attr: TSVGAttr; Default: Double): TCSSPrimitiveValue;
  begin
    Result := ParseSVGLength(SVGAttribute(Element, Attr), TCSSNumericLiteralValue.Create(Default,
      TUnitType.kPercentage));
  end;

begin
  Element := Masker.Element;
  OfBox := SVGAttribute(Element, kSVGMaskUnitsAttr) <> 'userSpaceOnUse';
  Result := SVGRectangleOf(Masker, OfBox, Box, Side(kSVGXAttr, -10), Side(kSVGYAttr, -10),
    Side(kSVGWidthAttr, 120), Side(kSVGHeightAttr, 120));
  { numbers of the svg have to be made larger for a box that is zoomed }
  if not OfBox then
    Result.Scale(Zoom);
end;

{ what is black or not there in the mask is taken away }
procedure TSVGPainter.DrawMasker(Context: TPaintRecorder; Masker: TLayoutObject; const Box: TRectF; Zoom: Single;
  Composite: TSkBlendMode; AppliesType: Boolean);
var
  M: TAffineTransform;
  HasLayer: Boolean;
begin
  Context.Save;
  M := TAffineTransform.Identity;
  { its content counts from 0 to 1 over the box }
  if SVGAttribute(Masker.Element, kSVGMaskContentUnitsAttr) = 'objectBoundingBox' then
  begin
    M.Translate(Box.X, Box.Y);
    M.Scale(Box.Width, Box.Height);
  end
  else if Zoom <> 1 then
    M.Scale(Zoom);
  Context.Clip(MaskerBounds(Masker, Box, Zoom));
  { how bright it is becomes how much it keeps }
  HasLayer := True;
  if AppliesType and (Masker.Style.MaskType = Kw.kLuminance) then
    Context.BeginLayer(SkMakeLumaColorFilter, Composite)
  else if Composite <> kSkBlendSrcOver then
    Context.BeginLayer(Composite)
  else
    HasLayer := False;
  Context.Concat(M.ToSkM44);
  Context.DrawRecord(RecordOf(Masker));
  if HasLayer then
    Context.EndLayer;
  Context.Restore;
end;

{ the values of mask-image, one for each layer }
function MaskValue(Style: TComputedStyle; Index: LongInt): TCSSValue;
begin
  Result := Style.MaskImage;
  { a function of css such as a gradient is also a list, but only one value }
  if (Result is TCSSValueList) and not (Result is TCSSFunctionValue) then
    if Index < TCSSValueList(Result).Count then
      Result := TCSSValueList(Result)[Index]
    else
      Result := nil
  else if Index > 0 then
    Result := nil;
end;

function MaskBoundsInSVG(AnObject: TLayoutObject; Images: TImageLoader; out Bounds: TRectF): Boolean;
var
  Style: TComputedStyle;
  Value: TCSSValue;
  Masker: TLayoutObject;
  Image: TStyleImage;
  I: LongInt;
begin
  Result := False;
  Style := AnObject.Style;
  if not HasMask(Style) then
    Exit;
  { a single one that cannot be had }
  Value := MaskValue(Style, 0);
  { only one layer }
  if MaskValue(Style, 1) = nil then
    if IsUrlOf(Value, AnObject, kSVGMaskTag) then
    begin
      if ResourceOfUrl(Value, AnObject, TSVGKind.kMasker) = nil then
        Exit;
    end
    else
    begin
      Image := TStyleImage.Create(Value, Images);
      if not Image.IsNone and not Image.CanRender then
        Exit;
    end;
  { all masks together, and the object itself for the pictures }
  Bounds := TRectF.Create(0, 0, 0, 0);
  I := 0;
  repeat
    Value := MaskValue(Style, I);
    if IsUrlOf(Value, AnObject, kSVGMaskTag) then
    begin
      Masker := ResourceOfUrl(Value, AnObject, TSVGKind.kMasker);
      if Masker <> nil then
        Bounds.Union(MaskerBounds(Masker, ReferenceBoxOf(AnObject), 1));
    end;
    Inc(I);
  until Value = nil;
  Bounds.Union(AnObject.SVG.DecoratedBox);
  Result := True;
end;

{ of a foreignObject, whose boxes have the zoom in them already }
function ZoomIn(AnObject: TLayoutObject): Single;
begin
  Result := 1;
  if AnObject.SVG.Kind = TSVGKind.kForeignObject then
    Result := AnObject.Style.EffectiveZoom;
end;

{ a mask from a picture or a gradient }
procedure TSVGPainter.DrawMaskImage(Context: TPaintRecorder; AnObject: TLayoutObject; const Layer: TFillLayer;
  Composite: TSkBlendMode);
var
  Style: TComputedStyle;
  ToZoomed: Single;
  Area, Room, Dest: TRectF;
  Place: TBackgroundGeometry;
  Image: IImage;
  Tiling: TImageTiling;
  Phase: TPhysicalOffset;

  { the boxes that mask-clip and mask-origin can name }
  function BoxOf(Which: TFillBox): TRectF;
  begin
    case Which of
      kViewBoxFill:
        begin
          Result := TRectF.Create(TPointF.Create(0, 0), ViewportOf(AnObject));
          Result.Scale(Style.EffectiveZoom);
          Exit;
        end;
      { without a clip: all that is drawn of it }
      kNoClipFill, kTextFill: Result := AnObject.SVG.DecoratedBox;
      kStrokeBoxFill, kBorderFill, kBorderAreaFill, kBorderAreaTextFill: Result := StrokeBoxOf(AnObject);
    else
      Result := ReferenceBoxOf(AnObject);
    end;
    Result.Scale(ToZoomed);
  end;

begin
  { none, or not loaded yet }
  if Layer.Image.IsNone or not Layer.Image.CanRender then
    Exit;
  Style := AnObject.Style;
  { the sizes are worked out in zoomed pixels and then scaled back }
  ToZoomed := Style.EffectiveZoom / ZoomIn(AnObject);
  { where the picture is placed }
  if Layer.Origin in [kStrokeBoxFill, kViewBoxFill] then
    Area := BoxOf(Layer.Origin)
  else
    Area := BoxOf(kFillBoxFill);
  { where it can be seen }
  if Layer.Clip in [kContentFill, kFillBoxFill, kPaddingFill] then
    Room := Area
  else
    Room := BoxOf(Layer.Clip);
  Place := Default(TBackgroundGeometry);
  Place.CalculateInSVG(Layer, Style, Area, Room);
  if Place.TileSize.IsEmpty then
    Exit;
  Image := Layer.Image.GetImage(Style, TSizeF.Create(Place.TileSize.Width.ToFloat, Place.TileSize.Height.ToFloat));
  if Image = nil then
    Exit;
  Context.Save;
  if ToZoomed <> 1 then
    Context.Scale(1 / ToZoomed, 1 / ToZoomed);
  if not (Layer.Clip in [kNoClipFill, kTextFill]) then
    Context.Clip(BoxOf(Layer.Clip));
  Dest := Place.Dest.ToRectF;
  Phase := Place.Phase;
  { the tiles, as for the background of a box }
  Tiling.ImageRect := TRectF.Create(TPointF.Create(0, 0), Image.Size);
  Tiling.Phase := TPointF.Create(Dest.X + Phase.Left.ToFloat, Dest.Y + Phase.Top.ToFloat);
  Tiling.Spacing := TSizeF.Create(Place.Spacing.Width.ToFloat, Place.Spacing.Height.ToFloat);
  Tiling.Scale.X := Place.TileSize.Width.ToFloat / Tiling.ImageRect.Width;
  Tiling.Scale.Y := Place.TileSize.Height.ToFloat / Tiling.ImageRect.Height;
  Image.DrawTiled(Context, Dest, Tiling, Composite, ImageQualityOf(Style));
  Context.Restore;
end;

{ the layers of a mask, of which each is mixed with the ones below it }
procedure TSVGPainter.DrawMaskLayers(Context: TPaintRecorder; AnObject: TLayoutObject);
var
  Style: TComputedStyle;
  Layers: TFillLayers;
  I: LongInt;
  Composite: TSkBlendMode;
  IsLuminance: Boolean;
  Value: TCSSValue;
  Masker: TLayoutObject;
begin
  Style := AnObject.Style;
  Layers := MaskLayersFor(AnObject, FImages);
  { the last one is at the bottom }
  for I := High(Layers) downto 0 do
  begin
    Value := MaskValue(Style, I);
    if (Value = nil) or IsWordValue(Value, Kw.kNone) then
      Continue;
    Composite := kSkBlendSrcOver;
    { mask-composite says how it is mixed }
    if Layers[I].HasNext then
      Composite := Layers[I].Blend;
    IsLuminance := Layers[I].MaskMode = Kw.kLuminance;
    if IsLuminance then
    begin
      Context.BeginLayer(SkMakeLumaColorFilter, Composite);
      { the layer around it does the mixing now }
      Composite := kSkBlendSrcOver;
    end;
    if IsUrlOf(Value, AnObject, kSVGMaskTag) then
    begin
      { a mask element, or else a picture }
      Masker := ResourceOfUrl(Value, AnObject, TSVGKind.kMasker);
      if Masker <> nil then
        DrawMasker(Context, Masker, ReferenceBoxOf(AnObject), ZoomIn(AnObject), Composite,
          Layers[I].MaskMode = Kw.kMatchSource);
    end
    else
      DrawMaskImage(Context, AnObject, Layers[I], Composite);
    if IsLuminance then
      Context.EndLayer;
  end;
end;

end.
