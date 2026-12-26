{ blink.svg_painter - draws what is in an svg. After Chromium 150's
  third_party/blink/renderer/core/paint/{svg_root,svg_container,svg_shape,svg_image,svg_model_object,svg_object,
  svg_mask}_painter.cc, scoped_svg_paint_state.cc and the painting of core/paint/clip_path_clipper.cc and
  core/layout/svg/layout_svg_resource_{clipper,masker,pattern}.cc. Copyright The Chromium Authors, Copyright (C) 2006
  Nikolas Zimmermann, Copyright (C) Research In Motion Limited 2009-2010 and others; Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE, and LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - No filters yet.
  - Nothing is kept: a pattern or a mask is drawn anew for each one that it is used by. }
unit blink.svg_painter;

{$mode delphi}{$H+}{$excessprecision off}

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

    function Resolve(AnObject: TLayoutObject; Value: TCSSValue): TSVGContextPaint;
    function IsPainted(Value: TCSSValue): Boolean;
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

procedure TSVGPainter.PaintRoot(Root: TLayoutObject);
var
  Before: TSVGContextPaints;
begin
  if Root.SVG.HasEmptyViewBox then
    Exit;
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

procedure TSVGPainter.PaintObject(AnObject: TLayoutObject);
var
  Before: TPropertyState;
  ContextPaints: TSVGContextPaints;
  Data: TObjectPaint;
begin
  Data := PaintOf(AnObject);
  if (AnObject.SVG = nil) or (Data = nil) then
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

procedure TSVGPainter.ApplyTransform(Data: TObjectPaint);
var
  State: TPropertyState;
begin
  if Data.Transform = nil then
    Exit;
  State := FArtifact.State;
  State.Transform := Data.Transform;
  FArtifact.State := State;
  if FContextPaints.IsKnown then
    FContextPaints.Transform := FContextPaints.Transform * TAffineTransform.From(Data.Transform.Matrix);
end;

{ does it have a filter that may draw something where there is nothing? }
function MakesSomething(Data: TObjectPaint): Boolean;
begin
  Result := (Data <> nil) and (Data.Filter <> nil) and Data.Filter.HasReferenceFilter;
end;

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

procedure TSVGPainter.PaintContainer(AnObject: TLayoutObject);
var
  Data: TObjectPaint;
  State, Transformed: TPropertyState;
  Paints: TSVGContextPaints;
begin
  Data := PaintOf(AnObject);
  if AnObject.SVG.HasEmptyViewBox or (AnObject.FirstChild = nil) and not MakesSomething(Data) then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  if Data.OverflowClip <> nil then
  begin
    State := Transformed;
    State.Clip := Data.OverflowClip;
    FArtifact.State := State;
  end;
  ApplyEffects(Data);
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
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

{ rough edges may reach a little further than the shape }
procedure TSVGPainter.EndItemOf(AnObject: TLayoutObject);
var
  Outset: TRasterEffectOutset;
  Place: TRect;
begin
  Outset := kNoRasterOutset;
  if (AnObject.SVG.Kind = TSVGKind.kShape) and HasStroke(AnObject.Style) and (AnObject.SVG.StrokeWidth > 0) then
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
  Data := PaintOf(AnObject);
  IsShown := AnObject.Style.Visibility = Kw.kVisible;
  if (AnObject.SVG.Geometry = TSVGGeometry.kEmpty) or not IsShown and not MakesSomething(Data) then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  ApplyEffects(Data);
  if IsShown then
  begin
    DrawShape(FArtifact.BeginItem, AnObject);
    EndItemOf(AnObject);
  end;
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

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
  if not Source.CanRender then
    Exit;
  ApplyTransform(Data);
  Transformed := FArtifact.State;
  ApplyEffects(Data);
  if Style.Visibility <> Kw.kVisible then
  begin
    FArtifact.State := Transformed;
    Exit;
  end;
  Context := FArtifact.BeginItem;
  Dest := AnObject.SVG.ObjectBox;
  Size := TSizeF.Create(Dest.Width * Style.EffectiveZoom, Dest.Height * Style.EffectiveZoom);
  Ratio := TSVGPreserveAspectRatio.Parse(SVGAttribute(AnObject.Element, kSVGPreserveAspectRatioAttr));
  if Ratio.IsNone then
    Size := Source.ImageSize(Style.EffectiveZoom, Size);
  Image := nil;
  if not Size.IsEmpty then
    Image := Source.GetImage(Style, Size);
  if Image <> nil then
  begin
    Part := TRectF.Create(TPointF.Create(0, 0), Image.Size);
    Ratio.TransformRect(Dest, Part);
    Image.Draw(Context, Dest, Part, kSkBlendSrcOver, ImageQualityOf(Style));
  end;
  EndItemOf(AnObject);
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  PaintOutlineOf(AnObject);
end;

procedure TSVGPainter.PaintOutlineOf(AnObject: TLayoutObject);
var
  Rects: TOutlineRects;
  VisualRect: TRect;
begin
  if FIsClipMask or not AnObject.Style.HasOutline or (AnObject.Style.Visibility <> Kw.kVisible) then
    Exit;
  SetLength(Rects, 1);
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
  PaintTextItems(AnObject, 0, Length(Fragment.Items.Items));
  FinishEffects(AnObject, Data);
  FArtifact.State := Transformed;
  if not FIsClipMask then
    PaintOutlinesInText(AnObject);
  PaintOutlineOf(AnObject);
end;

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
          Inc(First, Item.DescendantsCount);
          Continue;
        end;
      TFragmentItemType.kText:
        if (Item.SVG <> nil) and IsTextVisible(Item) then
        begin
          PaintTextInSVG(FArtifact.BeginItem, Fragment, First, MakeTextPaints);
          FArtifact.EndItem(gfx.geometry.ToEnclosingRect(VisualBoxOfText(Item.LayoutObject.Parent,
            Item.LayoutObject.Parent.SVG.ObjectBox)));
        end;
    end;
    Inc(First);
  end;
end;

procedure TSVGPainter.PaintOutlinesInText(Text: TLayoutObject);
var
  Item: TFragmentItem;
begin
  for Item in TPhysicalBoxFragment(Text.SVG.Content).Items.Items do
    if (Item.ItemType = TFragmentItemType.kBox) and not Item.IsHiddenForPaint then
      PaintOutlineOf(Item.LayoutObject);
end;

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
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
    if not PreparePaint(AnObject, IsStroke, @M, Flags) then
      Exit;
    if IsStroke then
      SetTextStrokeOf(AnObject, Flags.Paint, Factor);
    if IsStroke = StrokesFirst(Style) then
      Insert(Flags, Result, 0)
    else
      Insert(Flags, Result, Length(Result));
  end;

begin
  Result := nil;
  if FIsClipMask then
  begin
    SetLength(Result, 1);
    Result[0] := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
    Exit;
  end;
  Style := AnObject.Style;
  M := ShaderTransform;
  Factor := 1;
  if Style.VectorEffect <> Kw.kNonScalingStroke then
    if AnObject.SVG.IsText then
      Factor := AnObject.SVG.ScalingFactor
    else if Style.Font.Description.TextRendering <> kGeometricPrecision then
      Factor := ScreenScalingFactor(AnObject);
  Add(False);
  Add(True);
  if Result <> nil then
    Result[0].Looper := TextShadowLooper(Style, True);
end;

{ --- colours --- }

function TSVGPainter.Resolve(AnObject: TLayoutObject; Value: TCSSValue): TSVGContextPaint;
begin
  if IsWordValue(Value, Kw.kContextFill) then
  begin
    if FContextPaints.IsKnown then
      Exit(FContextPaints.Fill);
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

function TSVGPainter.IsPainted(Value: TCSSValue): Boolean;
begin
  Value := Resolve(nil, Value).Value;
  Result := (Value <> nil) and not IsWordValue(Value, Kw.kNone);
end;

function TSVGPainter.PreparePaint(AnObject: TLayoutObject; IsStroke: Boolean; Additional: PAffineTransform;
  var Flags: TPaintFlags): Boolean;
var
  Style: TComputedStyle;
  Value, Url: TCSSValue;
  Paint: TSVGContextPaint;
  Opacity: Single;
  Color: TColor;

  procedure FilterColors;
  begin
    if FIsMask and (Style.ColorInterpolation = Kw.kLinearrgb) then
      Flags.Paint.ColorFilter := SkMakeSRGBToLinearColorFilter;
  end;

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
    if (IsWordValue(Value, Kw.kContextFill) or IsWordValue(Value, Kw.kContextStroke)) and FContextPaints.IsKnown then
      Before := Before * FContextPaints.Transform.Inverse;
    Box := ReferenceBoxOf(Paint.Owner);
    Server := ResourceOfUrl(Url, Paint.Owner, TSVGKind.kGradient);
    if Server <> nil then
    begin
      Gradient := MakeSVGGradient(Server, Box, M);
      if Gradient = nil then
        Exit(False);
      Flags.Shader := MakePaintShader(Gradient.CreateShader((Before * M).ToSkMatrix));
      Flags.Paint.Dither := True;
      Gradient.Free;
      Exit(True);
    end;
    Server := ResourceOfUrl(Url, Paint.Owner, TSVGKind.kPattern);
    if (Server = nil) or not MakeSVGPattern(Server, Box, Tile) then
      Exit(False);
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
    if ApplyServer then
    begin
      Flags.Paint.Color := TSkColor4f.Create(0, 0, 0, Single(EnsureRange(Floor(Double(Single(Opacity * 255)) + 0.5), 0,
        255)) / 255);
      FilterColors;
      Exit(True);
    end;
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
  if Data.HasNonScalingStroke then
  begin
    Additional := @Data.NonScalingTransform;
    Geometry := TSVGGeometry.kPath;
  end;
  if not PreparePaint(AnObject, True, Additional, Flags) then
    Exit;
  Flags.Paint.AntiAlias := not (AnObject.Style.ShapeRendering = Kw.kCrispedges)
    and not (AnObject.Style.ShapeRendering = Kw.kOptimizespeed);
  SetStrokeOf(AnObject, Flags.Paint, True);
  if Data.HasNonScalingStroke then
  begin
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
    if (Marker = nil) or Marker.SVG.HasEmptyViewBox then
      Continue;
    M := MarkerTransformation(Marker, Position, Width);
    Context.Save;
    Context.Concat(M.ToSkM44);
    if CutsOffOverflow(Marker.Style) then
      Context.ClipRect(ToSkRect(Marker.SVG.Viewport));
    Before := FContextPaints;
    if Before.IsKnown then
      M.PostConcat(Before.Transform);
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

procedure TSVGPainter.DrawShape(Context: TPaintRecorder; AnObject: TLayoutObject);
type
  TPart = (kFillPart, kStrokePart, kMarkerPart);
var
  Style: TComputedStyle;
  AntiAlias: Boolean;
  Flags: TPaintFlags;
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
  for Part := kFillPart to kMarkerPart do
    Draw(Part);
end;

{ --- others that are drawn in it --- }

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
        Child := Which.FirstChild;
        while Child <> nil do
        begin
          if ContributesToClip(Child) then
            PaintObject(Child);
          Child := Child.NextSibling;
        end;
      end;
    TSVGKind.kContainer, TSVGKind.kViewportContainer, TSVGKind.kShape, TSVGKind.kImage, TSVGKind.kText,
      TSVGKind.kForeignObject, TSVGKind.kInline, TSVGKind.kInlineText: PaintObject(Which);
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
  FArtifact := Outer;
  FIsClipMask := WasClipMask;
  FIsMask := WasMask;
  FContextPaints := Paints;
end;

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
  if (AnObject.SVG = nil) or (AnObject.SVG.Kind = TSVGKind.kRoot) then
    Context.Translate(Data.PaintOffset.Left.ToFloat, Data.PaintOffset.Top.ToFloat);
  Box := ClipReferenceBox(AnObject);
  IsFirst := True;
  IsDone := False;
  Owner := AnObject;
  while not IsDone do
  begin
    Clipper := ClipperOf(Owner);
    if Clipper = nil then
      Break;
    if IsFirst then
      Context.Save
    else
      Context.BeginLayer(kSkBlendDstIn);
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

function MaskerBounds(Masker: TLayoutObject; const Box: TRectF; Zoom: Single): TRectF;
var
  Element: TElement;
  OfBox: Boolean;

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
  if not OfBox then
    Result.Scale(Zoom);
end;

procedure TSVGPainter.DrawMasker(Context: TPaintRecorder; Masker: TLayoutObject; const Box: TRectF; Zoom: Single;
  Composite: TSkBlendMode; AppliesType: Boolean);
var
  M: TAffineTransform;
  HasLayer: Boolean;
begin
  Context.Save;
  M := TAffineTransform.Identity;
  if SVGAttribute(Masker.Element, kSVGMaskContentUnitsAttr) = 'objectBoundingBox' then
  begin
    M.Translate(Box.X, Box.Y);
    M.Scale(Box.Width, Box.Height);
  end
  else if Zoom <> 1 then
    M.Scale(Zoom);
  Context.Clip(MaskerBounds(Masker, Box, Zoom));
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

  function BoxOf(Which: TFillBox): TRectF;
  begin
    case Which of
      kViewBoxFill:
        begin
          Result := TRectF.Create(TPointF.Create(0, 0), ViewportOf(AnObject));
          Result.Scale(Style.EffectiveZoom);
          Exit;
        end;
      kNoClipFill, kTextFill: Result := AnObject.SVG.DecoratedBox;
      kStrokeBoxFill, kBorderFill, kBorderAreaFill, kBorderAreaTextFill: Result := StrokeBoxOf(AnObject);
    else
      Result := ReferenceBoxOf(AnObject);
    end;
    Result.Scale(ToZoomed);
  end;

begin
  if Layer.Image.IsNone or not Layer.Image.CanRender then
    Exit;
  Style := AnObject.Style;
  ToZoomed := Style.EffectiveZoom / ZoomIn(AnObject);
  if Layer.Origin in [kStrokeBoxFill, kViewBoxFill] then
    Area := BoxOf(Layer.Origin)
  else
    Area := BoxOf(kFillBoxFill);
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
  Tiling.ImageRect := TRectF.Create(TPointF.Create(0, 0), Image.Size);
  Tiling.Phase := TPointF.Create(Dest.X + Phase.Left.ToFloat, Dest.Y + Phase.Top.ToFloat);
  Tiling.Spacing := TSizeF.Create(Place.Spacing.Width.ToFloat, Place.Spacing.Height.ToFloat);
  Tiling.Scale.X := Place.TileSize.Width.ToFloat / Tiling.ImageRect.Width;
  Tiling.Scale.Y := Place.TileSize.Height.ToFloat / Tiling.ImageRect.Height;
  Image.DrawTiled(Context, Dest, Tiling, Composite, ImageQualityOf(Style));
  Context.Restore;
end;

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
  for I := High(Layers) downto 0 do
  begin
    Value := MaskValue(Style, I);
    if (Value = nil) or IsWordValue(Value, Kw.kNone) then
      Continue;
    Composite := kSkBlendSrcOver;
    if Layers[I].HasNext then
      Composite := Layers[I].Blend;
    IsLuminance := Layers[I].MaskMode = Kw.kLuminance;
    if IsLuminance then
    begin
      Context.BeginLayer(SkMakeLumaColorFilter, Composite);
      Composite := kSkBlendSrcOver;
    end;
    if IsUrlOf(Value, AnObject, kSVGMaskTag) then
    begin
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
