{ blink.filter_effect_builder - what the property filter does to a box or to a part of an svg, and
  -webkit-box-reflect. After Chromium 150's third_party/blink/renderer/core/: paint/filter_effect_builder.cc,
  paint/box_reflection_utils.cc, layout/svg/svg_resources.cc, style/filter_operations.cc and
  paint/paint_layer.cc, and platform/graphics/: box_reflection.cc and filters/paint_filter_builder.cc.
  Copyright The Chromium Authors; Copyright (C) 1998-1999 Netscape Communications Corporation, 2003-2015 Apple Inc.,
  2011-2013 Google Inc. and others; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt, and BSD licence, see LICENSE and licences/blink-apple.txt. What is different here:
  - The filters are read from the style each time.
  - No canvas, so there are no filters for one. }
unit blink.filter_effect_builder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.compositor_filter_operations, blink.computed_style, blink.image_resource, blink.layout_geometry,
  blink.layout_object, blink.layout_result, blink.paint_property_nodes;

{ does something of it end up in another place than it was? }
function HasFilterThatMovesPixels(Style: TComputedStyle): Boolean;
{ one with url() }
function HasReferenceFilter(Style: TComputedStyle): Boolean;
{ Box: all that is drawn with it, which is only asked for if pixels move. HasViewport: percentages are of Viewport,
  else they are of the svg that the element filter is in. Fragment is only for a reflection, and Offset is where it
  is }
function BuildFiltersOfBox(AnObject: TLayoutObject; const Box: TRectF; HasViewport: Boolean; const Viewport: TSizeF;
  Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset; Images: TImageLoader;
  Trees: TPropertyTrees): ICompositorFilters;
{ of something in an svg }
function BuildFiltersInSVG(AnObject: TLayoutObject; Images: TImageLoader; Trees: TPropertyTrees): ICompositorFilters;
{ of a canvas, whose size is Viewport. Style has the filters. Asker is the canvas itself, or nil if it is not shown, and
  then url() finds nothing }
function BuildFiltersOfCanvas(Style: TComputedStyle; Asker: TLayoutObject; const Viewport: TSizeF; Images:
  TImageLoader):
  ICompositorFilters;
{ how far it goes when its filters have been at it }
function MapRectForFilters(Style: TComputedStyle; const R: TPhysicalRect): TPhysicalRect;

{ of the property backdrop-filter. Box: that of the borders }
function BuildBackdropFilters(AnObject: TLayoutObject; const Box: TRectF; const Viewport: TSizeF;
  Images: TImageLoader; Trees: TPropertyTrees): ICompositorFilters;

implementation

uses
  skia.blend_mode, skia.canvas, skia.color, skia.geometry, skia.image, skia.image_filter_types, skia.image_filters,
  skia.matrix, skia.pixmap, skia.rect, cc.paint_filter, cc.paint_image, cc.paint_op_buffer, blink.css_length_resolver,
  blink.css_primitive_value, blink.css_value, blink.css_value_keywords, blink.css_values, blink.dom,
  blink.filter_effect, blink.float_rounded_rect, blink.layout_style, blink.layout_unit, blink.length_functions,
  blink.nine_piece_image_painter, blink.qualified_name, blink.shadow, blink.style_color, blink.svg_filter_builder,
  blink.svg_layout, blink.svg_layout_data;

type
  Kw = TCSSValueID;

  { -webkit-box-reflect }
  TBoxReflection = record
    IsHorizontal: Boolean;
    Offset: Single;
    { nil: there is none }
    Mask: IPaintRecord;
    MaskBounds: TRectF;
    function Matrix: TSkMatrix;
    function MapRect(const R: TRectF): TRectF;
  end;

  TFilterBuilder = record
    Asker: TLayoutObject;
    Style: TComputedStyle;
    { without a view, which is that of the element filter }
    Context: TSVGFilterContext;
    { what the lengths are multiplied with }
    ShorthandScale: Single;
    { of the page around it, which nobody else may know }
    ContainsBackdrop: Boolean;
    function ReferenceFilter(Value: TCSSValue; IsTainted: Boolean): TFilter;
    function Build(Filters: TCSSValue): ICompositorFilters;
  end;

{ --- the values }

{ Blur has a length, hue-rotate an angle, and all the others a number; percentages have become numbers when they were
  read. }
function AmountOf(Filter: TCSSFunctionValue; Style: TComputedStyle): Single;
var
  Value: TCSSPrimitiveValue;
  Resolver: TCSSLengthResolver;
begin
  Value := TCSSPrimitiveValue(Filter[0]);
  if Filter.FunctionType = Kw.kBlur then
    Exit(ComputedLength(Value, Style.EffectiveZoom).Pixels);
  Resolver := PixelResolver(Style.EffectiveZoom);
  if Filter.FunctionType = Kw.kHueRotate then
    Result := Value.ComputeDegrees(Resolver)
  else
    Result := Value.ComputeNumber(Resolver);
end;

function CountOfFilters(Filters: TCSSValue): LongInt;
begin
  Result := 0;
  if Filters is TCSSValueList then
    Result := TCSSValueList(Filters).Count;
end;

{ Most filters change each pixel for itself. These take from their neighbours, so more has to be painted than can be
  seen. }
function HasFilterThatMovesPixels(Style: TComputedStyle): Boolean;
var
  I: LongInt;
  Filter: TCSSValue;
begin
  if HasReflection(Style) then
    Exit(True);
  for I := 0 to CountOfFilters(Style.Filter) - 1 do
  begin
    Filter := TCSSValueList(Style.Filter)[I];
    if not (Filter is TCSSFunctionValue) or (TCSSFunctionValue(Filter).FunctionType = Kw.kBlur)
      or (TCSSFunctionValue(Filter).FunctionType = Kw.kDropShadow) then
      Exit(True);
  end;
  Result := False;
end;

{ One of the kind url(#f), which stands for a <filter> element. }
function HasReferenceFilter(Style: TComputedStyle): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to CountOfFilters(Style.Filter) - 1 do
    if not (TCSSValueList(Style.Filter)[I] is TCSSFunctionValue) then
      Exit(True);
end;

{ --- reflections }

{ Turns it over at an edge, and moves it to where the mirror picture belongs. }
function TBoxReflection.Matrix: TSkMatrix;
begin
  if IsHorizontal then
  begin
    Result := TSkMatrix.Scale(-1, 1);
    Result.PostTranslate(Offset, 0);
  end
  else
  begin
    Result := TSkMatrix.Scale(1, -1);
    Result.PostTranslate(0, Offset);
  end;
end;

{ The place of the box and of its mirror picture together. }
function TBoxReflection.MapRect(const R: TRectF): TRectF;
begin
  Result := UnionRects(R, ToRectF(Matrix.MapRect(ToSkRect(R))));
end;

{  }
function ReflectionOf(Style: TComputedStyle; const Size: TPhysicalSize; const PaintOffset: TPhysicalOffset;
  Images: TImageLoader): TBoxReflection;
var
  Value: TCSSReflectValue;
  Pixels: TRect;
  Extent: LongInt;
  Gap: Single;
  Image: TNinePieceImage;
  Rect: TPhysicalRect;
  Recorder: TPaintRecorder;
begin
  Value := TCSSReflectValue(Style.WebkitBoxReflect);
  Pixels := ToPixelSnappedRect(TPhysicalRect.Create(PaintOffset, Size));
  Result.IsHorizontal := (Value.Direction.ValueID = Kw.kLeft) or (Value.Direction.ValueID = Kw.kRight);
  Extent := Pixels.Height;
  if Result.IsHorizontal then
    Extent := Pixels.Width;
  Gap := FloatValueForLength(ComputedLength(Value.Offset, Style.EffectiveZoom), Extent);
  { Turned over, the box lies between minus its height and 0. That is already right for above and left; for the other
    two it has to go over the box and the gap. }
  if (Value.Direction.ValueID = Kw.kAbove) or (Value.Direction.ValueID = Kw.kLeft) then
    Result.Offset := -Gap
  else
    Result.Offset := 2 * Extent + Gap;
  Result.Mask := nil;
  Result.MaskBounds := TRectF.Create(0, 0, 0, 0);
  if Images = nil then
    Exit;
  { The mask makes the mirror picture fade out, for instance. }
  Image := TNinePieceImage.MaskOfReflection(Value.Mask, Style, Images);
  if Image.IsNone then
    Exit;
  Rect := TPhysicalRect.Create(Default(TPhysicalOffset), Size);
  Recorder := TPaintRecorder.Create;
  Image.Paint(Recorder, Rect);
  Result.Mask := Recorder.Finish;
  Recorder.Free;
  Rect.Expand(Image.Outsets);
  Result.MaskBounds := Rect.ToRectF;
end;

{  }
function BuildReflectionFilter(const Reflection: TBoxReflection): ISkImageFilter;
const
  { pixels }
  kLargestMask = 50 * 1024 * 1024 / 4;
var
  Bounds: TSkRect;
  Rounded: TSkIRect;
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Masked, Flipped: ISkImageFilter;
  Whole: TSkRect;
begin
  Masked := nil;
  if (Reflection.Mask <> nil) and (Reflection.Mask.Buffer.Count > 0) then
  begin
    Bounds := ToSkRect(Reflection.MaskBounds);
    Rounded := Bounds.RoundOut;
    { The mask is painted once into a picture, which is faster than painting it anew each time. If it would be too large
      for that, it stays a list of what is to be painted. }
    if not Rounded.IsEmpty and (Single(Rounded.Width) * Rounded.Height < kLargestMask) then
    begin
      Bitmap.Allocate(Rounded.Width, Rounded.Height);
      Canvas := TSkCanvas.Create(Bitmap.Pixmap);
      Canvas.Translate(-Bounds.Left, -Bounds.Top);
      Reflection.Mask.Playback(Canvas);
      Canvas.Free;
      Whole := TSkRect.MakeWH(Rounded.Width, Rounded.Height);
      Masked := SkMakeBlendFilter(kSkBlendSrcIn, SkMakeOffsetFilter(Bounds.Left, Bounds.Top,
        MakeImageFilter(SkMakeImage(Bitmap), Whole, Whole, kFilterHigh)), nil, @Bounds);
    end
    else
      Masked := SkMakeBlendFilter(kSkBlendSrcOver, MakeRecordFilter(Reflection.Mask, Bounds), nil, @Bounds);
  end;
  { And at last the box itself over it. }
  Flipped := SkMakeMatrixFilter(Reflection.Matrix, SamplingFor(kFilterLow, False), Masked);
  Result := SkMakeBlendFilter(kSkBlendSrcOver, Flipped, nil);
end;

{ How far what is painted in R can reach once the filters are through with it. }
function MapRectForFilters(Style: TComputedStyle; const R: TPhysicalRect): TPhysicalRect;
var
  I: LongInt;
  Filter: TCSSFunctionValue;
  Whole: TRectF;
  Amount: Single;
  Shadow: TShadow;
begin
  if not HasFilterThatMovesPixels(Style) then
    Exit(R);
  Whole := R.ToRectF;
  for I := 0 to CountOfFilters(Style.Filter) - 1 do
  begin
    if not (TCSSValueList(Style.Filter)[I] is TCSSFunctionValue) then
      Continue;
    Filter := TCSSFunctionValue(TCSSValueList(Style.Filter)[I]);
    if Filter.FunctionType = Kw.kBlur then
    begin
      Amount := AmountOf(Filter, Style);
      Whole := MapRectForBlur(Whole, Amount, Amount);
    end
    else if Filter.FunctionType = Kw.kDropShadow then
    begin
      Shadow := ShadowsOf(Filter[0], Style)[0];
      Whole := MapRectForDropShadow(Whole, Shadow.Blur, Shadow.Blur, TVector2dF.Create(Shadow.X, Shadow.Y));
    end;
  end;
  Result := TPhysicalRect.EnclosingRect(Whole);
end;

{ --- the property filter }

{ IsTainted: does it contain something that the page may not find out, such as whether a link was visited? A filter that
  moves pixels depending on their colour could tell by the time it takes, and leaves them alone then. }
function TFilterBuilder.ReferenceFilter(Value: TCSSValue; IsTainted: Boolean): TFilter;
var
  Element: TElement;
begin
  if Asker = nil then
    Exit(nil);
  Element := ElementOfUrlValue(Value, Asker, Context.View);
  if (Element = nil) or not Element.IsSVGElement or (Element.TagQName.Impl.SVGTag <> kSVGFilterTag) then
    Exit(nil);
  Context.IsInputTainted := IsTainted or ContainsBackdrop;
  Result := BuildSVGFilter(Element, Context);
end;

{ Puts the functions together in their order: each works on what the one before has made. }
function TFilterBuilder.Build(Filters: TCSSValue): ICompositorFilters;
var
  I: LongInt;
  Space: TInterpolationSpace;
  IsTainted: Boolean;
  Item: TCSSValue;
  Shadow: TShadow;
  Amount: Single;

  procedure AddReference;
  var
    Filter: TFilter;
    Made: ISkImageFilter;
  begin
    { The filters of SVG calculate in linear light unless they say otherwise, and those of CSS in sRGB. Space tells in
      which one the picture is at the moment. }
    Filter := ReferenceFilter(Item, IsTainted);
    if (Filter <> nil) and (Filter.LastEffect <> nil) then
    begin
      Filter.SourceGraphic.OperatingSpace := Space;
      PopulateSourceGraphicImageFilters(Filter.SourceGraphic, Space);
      Space := Filter.LastEffect.OperatingSpace;
      Made := BuildImageFilter(Filter.LastEffect, Space);
      if Made <> nil then
      begin
        Build.AppendReference(Made);
        IsTainted := IsTainted or Filter.LastEffect.IsTainted;
      end;
    end;
    Filter.Free;
  end;

begin
  Result := MakeCompositorFilters;
  Space := kInterpolationSpaceSRGB;
  IsTainted := False;
  for I := 0 to CountOfFilters(Filters) - 1 do
  begin
    Item := TCSSValueList(Filters)[I];
    if not (Item is TCSSFunctionValue) then
    begin
      AddReference;
      Continue;
    end;
    if TCSSFunctionValue(Item).FunctionType = Kw.kDropShadow then
    begin
      Shadow := ShadowsOf(TCSSFunctionValue(Item)[0], Style)[0];
      Result.AppendDropShadow(TPoint.Create(SkFloorToInt(Shadow.X * ShorthandScale),
        SkFloorToInt(Shadow.Y * ShorthandScale)),
        Shadow.Blur * ShorthandScale, TSkColor4f.FromSkColor(Shadow.Color.Rgb));
      { the colour of the text may be that of a visited link }
      if (TCSSShadowValue(TCSSFunctionValue(Item)[0]).Color = nil) or
        DependsOnCurrentColor(TCSSShadowValue(TCSSFunctionValue(Item)[0]).Color) then
        IsTainted := True;
      Continue;
    end;
    Amount := AmountOf(TCSSFunctionValue(Item), Style);
    case TCSSFunctionValue(Item).FunctionType of
      Kw.kBlur: Result.Append(kFilterBlur, Amount * ShorthandScale);
      Kw.kGrayscale: Result.Append(kFilterGrayscale, Amount);
      Kw.kSepia: Result.Append(kFilterSepia, Amount);
      Kw.kSaturate: Result.Append(kFilterSaturate, Amount);
      Kw.kHueRotate: Result.Append(kFilterHueRotate, Amount);
      Kw.kInvert: Result.Append(kFilterInvert, Amount);
      Kw.kOpacity: Result.Append(kFilterOpacity, Amount);
      Kw.kBrightness: Result.Append(kFilterBrightness, Amount);
      Kw.kContrast: Result.Append(kFilterContrast, Amount);
    end;
  end;
  { The result has to be in sRGB again. }
  if Space <> kInterpolationSpaceSRGB then
    Result.AppendReference(TransformInterpolationSpace(nil, Space, kInterpolationSpaceSRGB));
end;

{ The lengths in a <filter> are those without zoom, so the box is divided by it, and the filter multiplies in the end. }
function BuilderForBox(AnObject: TLayoutObject; const Box: TRectF; HasViewport: Boolean; const Viewport: TSizeF;
  Images: TImageLoader; Trees: TPropertyTrees): TFilterBuilder;
var
  Builder: TFilterBuilder;
  Zoom: Single;
begin
  Builder := Default(TFilterBuilder);
  Builder.Asker := AnObject;
  Builder.Style := AnObject.Style;
  Builder.ShorthandScale := 1;
  Zoom := AnObject.Style.EffectiveZoom;
  Builder.Context.Images := Images;
  Builder.Context.Trees := Trees;
  Builder.Context.ReferenceBox := Box;
  if Zoom <> 1 then
    Builder.Context.ReferenceBox.Scale(1 / Zoom);
  Builder.Context.HasViewport := HasViewport;
  Builder.Context.Viewport := TSizeF.Create(Viewport.Width / Zoom, Viewport.Height / Zoom);
  Builder.Context.Zoom := Zoom;
  Result := Builder;
end;

{ For ctx.filter of a canvas, which has no box that the filter could refer to. }
function BuildFiltersOfCanvas(Style: TComputedStyle; Asker: TLayoutObject; const Viewport: TSizeF; Images:
  TImageLoader):
  ICompositorFilters;
var
  Builder: TFilterBuilder;
begin
  if Asker <> nil then
    Builder := BuilderForBox(Asker, TRectF.Create(0, 0, Viewport.Width, Viewport.Height), True, Viewport, Images, nil)
  else
  begin
    Builder := Default(TFilterBuilder);
    Builder.ShorthandScale := 1;
  end;
  Builder.Style := Style;
  Result := Builder.Build(Style.Filter);
end;

{ For backdrop-filter, which changes what is behind an element and shines through. }
function BuildBackdropFilters(AnObject: TLayoutObject; const Box: TRectF; const Viewport: TSizeF;
  Images: TImageLoader; Trees: TPropertyTrees): ICompositorFilters;
var
  Builder: TFilterBuilder;
  All: TCSSValueList;
  I: LongInt;
begin
  Builder := BuilderForBox(AnObject, Box, True, Viewport, Images, Trees);
  Builder.ContainsBackdrop := True;
  { what changes the content changes what is behind it as well }
  All := TCSSValueList.CreateSpaceSeparated;
  for I := 0 to CountOfFilters(AnObject.Style.BackdropFilter) - 1 do
    All.Append(TCSSValueList(AnObject.Style.BackdropFilter)[I]);
  for I := 0 to CountOfFilters(AnObject.Style.Filter) - 1 do
    All.Append(TCSSValueList(AnObject.Style.Filter)[I]);
  Result := Builder.Build(All);
end;

{ The property filter, and after it the mirror picture. }
function BuildFiltersOfBox(AnObject: TLayoutObject; const Box: TRectF; HasViewport: Boolean; const Viewport: TSizeF;
  Fragment: TPhysicalBoxFragment; const Offset: TPhysicalOffset; Images: TImageLoader;
  Trees: TPropertyTrees): ICompositorFilters;
var
  Builder: TFilterBuilder;
begin
  Builder := BuilderForBox(AnObject, Box, HasViewport, Viewport, Images, Trees);
  Result := Builder.Build(AnObject.Style.Filter);
  if HasReflection(AnObject.Style) and (Fragment <> nil) then
    Result.AppendReference(BuildReflectionFilter(ReflectionOf(AnObject.Style, Fragment.Size, Offset, Images)));
end;

{  }
function BuildFiltersInSVG(AnObject: TLayoutObject; Images: TImageLoader; Trees: TPropertyTrees): ICompositorFilters;
var
  Builder: TFilterBuilder;
  Filters: TCSSValue;
  Filter: TFilter;
begin
  Builder := Default(TFilterBuilder);
  Builder.Asker := AnObject;
  Builder.Style := AnObject.Style;
  Builder.ShorthandScale := 1 / AnObject.Style.EffectiveZoom;
  Builder.Context.Images := Images;
  Builder.Context.Trees := Trees;
  Builder.Context.ReferenceBox := ReferenceBoxOf(AnObject);
  Builder.Context.HasViewport := True;
  Builder.Context.Viewport := ViewportOf(AnObject);
  Builder.Context.Zoom := 1;
  Filters := AnObject.Style.Filter;
  { A single url() is the usual case in SVG, and has rules of its own. }
  if (CountOfFilters(Filters) <> 1) or (TCSSValueList(Filters)[0] is TCSSFunctionValue) then
    Exit(Builder.Build(Filters));
  Result := MakeCompositorFilters;
  Filter := Builder.ReferenceFilter(TCSSValueList(Filters)[0], False);
  if Filter = nil then
    Exit;
  if Filter.LastEffect <> nil then
  begin
    PopulateSourceGraphicImageFilters(Filter.SourceGraphic, kInterpolationSpaceSRGB);
    Result.AppendReference(BuildImageFilter(Filter.LastEffect, kInterpolationSpaceSRGB));
  end
  else
    { A <filter> with nothing in it shows nothing. }
    Result.Append(kFilterOpacity, 0);
  Filter.Free;
end;

end.
