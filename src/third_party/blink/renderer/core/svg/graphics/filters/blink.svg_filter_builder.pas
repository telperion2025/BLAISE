{ blink.svg_filter_builder - a filter out of the elements of SVG: filter and the fe elements in it. After Chromium
  150's third_party/blink/renderer/core/svg/: graphics/filters/svg_filter_builder.cc, svg_fe_image.cc,
  svg_filter_element.cc, svg_filter_primitive_standard_attributes.cc, svg_fe_*_element.cc and
  svg_component_transfer_function_element.cc, and FilterEffectBuilder::BuildReferenceFilter of
  core/paint/filter_effect_builder.cc. Copyright (C) 2004-2007 Nikolas Zimmermann, 2004-2006, 2010 Rob Buis, 2005
  Oliver Hunt, 2005 Eric Seidel, 2009 Dirk Schulze, 2010 Zoltan Herczeg, 2010, 2011 Renata Hodovan, 2013 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - The elements have no classes of their own; their attributes are read when the filter is made. Nothing is made anew
    in part when one of them changes. }
unit blink.svg_filter_builder;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, blink.dom, blink.filter_effect, blink.image_resource, blink.layout_object, blink.paint_property_nodes;

type
  { what a filter is for, and what its elements are in }
  TSVGFilterContext = record
    { has the element filter }
    View: TLayoutView;
    Images: TImageLoader;
    { where other elements are drawn that a feImage names }
    Trees: TPropertyTrees;
    { before zooming }
    ReferenceBox: TRectF;
    { what percentages are of. False: of the svg that filter is in }
    HasViewport: Boolean;
    Viewport: TSizeF;
    Zoom: Single;
    IsInputTainted: Boolean;
  end;

{ the caller frees it. Without a LastEffect nothing is to be seen }
function BuildSVGFilter(Element: TElement; const Context: TSVGFilterContext): TFilter;

implementation

uses
  Math, skia.blend_mode, skia.canvas, skia.effect_shaders, skia.image, skia.image_filter_types, skia.image_filters,
  skia.matrix, skia.paint, skia.pixmap, skia.rect, skia.shader, cc.paint_filter, cc.paint_image, cc.paint_op_buffer,
  url.gurl, base.strings.string_view, blink.text_encoding, blink.affine_transform, blink.color, blink.computed_style,
  blink.css_primitive_value, blink.css_unit_type, blink.css_value, blink.css_value_keywords, blink.embedded_content,
  blink.float_rounded_rect, blink.html_parser_idioms, blink.image, blink.layout_style, blink.length,
    blink.paint_artifact,
  blink.qualified_name, blink.string_functions, blink.style_color, blink.svg_layout, blink.svg_layout_data,
  blink.svg_length, blink.svg_paint_servers, blink.svg_painter, blink.svg_parser_utilities,
  blink.svg_preserve_aspect_ratio;

type
  Kw = TCSSValueID;

{ --- attributes. Default is for those that are missing or wrong --- }

{ An attribute that is there but empty is 0, as in Chromium, and not the default. }
function NumberOf(Element: TElement; Attr: TSVGAttr; Default: Single): Single;
var
  Text: UnicodeString;
  Cursor: TSVGCursor;
begin
  if not Element.HasAttribute(TQualifiedName(Attr)) then
    Exit(Default);
  Text := SVGAttribute(Element, Attr);
  if Text = '' then
    Exit(0);
  Cursor.Init(Text);
  if not Cursor.ParseNumber(Result, TSVGWhitespaceMode.kAllowLeadingAndTrailing) or not Cursor.AtEnd then
    Result := Default;
end;

{ One number is for both directions. }
procedure NumbersOf(Element: TElement; Attr: TSVGAttr; Default: Single; out X, Y: Single);
begin
  if Element.HasAttribute(TQualifiedName(Attr)) and ParseNumberOptionalNumber(SVGAttribute(Element, Attr), X, Y) then
    Exit;
  X := Default;
  Y := Default;
end;

{ One mistake makes the whole list worth nothing. }
function NumberListOf(Element: TElement; Attr: TSVGAttr): TSkSingles;
var
  Text: UnicodeString;
  Cursor: TSVGCursor;
  Number: Single;
begin
  Result := nil;
  Text := SVGAttribute(Element, Attr);
  Cursor.Init(Text);
  while not Cursor.AtEnd do
  begin
    if not Cursor.ParseNumber(Number) then
      Exit(nil);
    Insert(Number, Result, System.Length(Result));
  end;
end;

function IntegerOf(Element: TElement; Attr: TSVGAttr; Default: LongInt): LongInt;
var
  Text: UnicodeString;
  I: LongInt;
begin
  if not Element.HasAttribute(TQualifiedName(Attr)) then
    Exit(Default);
  Text := StripLeadingAndTrailingHTMLSpaces(SVGAttribute(Element, Attr));
  if Text = '' then
    if SVGAttribute(Element, Attr) = '' then
      Exit(0)
    else
      Exit(Default);
  for I := 1 to System.Length(Text) do
    if ((Text[I] < '0') or (Text[I] > '9')) and not ((I = 1) and ((Text[1] = '-') or (Text[1] = '+'))) then
      Exit(Default);
  if not ParseHTMLInteger(Text, Result) then
    Result := Default;
end;

{ which one of Words it is, from 0 }
function WordOf(Element: TElement; Attr: TSVGAttr; const Words: array of UnicodeString; Default: LongInt): LongInt;
var
  Text: UnicodeString;
begin
  Text := SVGAttribute(Element, Attr);
  for Result := 0 to High(Words) do
    if Words[Result] = Text then
      Exit;
  Result := Default;
end;

function TagOf(Element: TElement): TSVGTag;
begin
  Result := Element.TagQName.Impl.SVGTag;
end;

{ Elements in a <filter> need not have a style of their own, and then that of the nearest one outside counts. }
function StyleOf(Element: TElement): TComputedStyle;
begin
  Result := nil;
  while (Element <> nil) and (Result = nil) do
  begin
    Result := TComputedStyle(Element.Style);
    Element := FlatParentElement(Element);
  end;
end;

{ --- feImage --- }

type
  { a picture of its own }
  TFEImage = class(TFilterEffect)
  private
    FImage: IImage;
    FRatio: TSVGPreserveAspectRatio;
    function Dest: TRectF;
  protected
    function MapInputs(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter);
  end;

  { an element of the page }
  TFEElementImage = class(TFilterEffect)
  private
    FObject: TLayoutObject;
    FImages: TImageLoader;
    FTrees: TPropertyTrees;
    function SourceToDestination: TAffineTransform;
    function RepaintRect: TRectF;
  protected
    function MapInputs(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter);
  end;

{ A picture from a file is always in sRGB. }
constructor TFEImage.Create(AFilter: TFilter);
begin
  inherited Create(AFilter);
  FSpace := kInterpolationSpaceSRGB;
  FHasFixedSpace := True;
end;

function TFEImage.Dest: TRectF;
begin
  Result := Filter.MapLocalRectToAbsoluteRect(Subregion);
end;

{ What it paints does not depend on R, since it has no input. }
function TFEImage.MapInputs(const R: TRectF): TRectF;
var
  Source: TRectF;
begin
  if FImage = nil then
    Exit(TRectF.Create(0, 0, 0, 0));
  Result := Dest;
  Source := TRectF.Create(TPointF.Create(0, 0), FImage.Size);
  FRatio.TransformRect(Result, Source);
end;

{ A drawing is painted into a picture as large as it says. }
function PixelsOf(const Image: IImage): ISkImage;
var
  Bitmap: TSkBitmap;
  Recorder: TPaintRecorder;
  Canvas: TSkCanvas;
  Size: TSize;
begin
  Size := ToRoundedSize(Image.Size);
  if Size.IsEmpty then
    Exit(nil);
  Bitmap.Allocate(Size.Width, Size.Height);
  Recorder := TPaintRecorder.Create;
  Image.Draw(Recorder, TRectF.Create(0, 0, Size.Width, Size.Height), TRectF.Create(TPointF.Create(0, 0), Image.Size),
    kSkBlendSrcOver, kFilterNone);
  Canvas := TSkCanvas.Create(Bitmap.Pixmap);
  Recorder.Finish.Playback(Canvas);
  Canvas.Free;
  Recorder.Free;
  Result := SkMakeImage(Bitmap);
end;

{ Where R lies in To_, if it lies in From as given. }
function MapRectBetween(const R, From, To_: TRectF): TRectF;
var
  X, Y: Single;
begin
  if From.IsEmpty then
    Exit(TRectF.Create(0, 0, 0, 0));
  X := To_.Width / From.Width;
  Y := To_.Height / From.Height;
  Result := TRectF.Create((R.X - From.X) * X + To_.X, (R.Y - From.Y) * Y + To_.Y, R.Width * X, R.Height * Y);
end;

function TFEImage.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  CropTo: TSkRect;
  Crop, Target, Source: TRectF;
  Pixels: ISkImage;
begin
  if FImage <> nil then
  begin
    CropRect(CropTo);
    Crop := ToRectF(CropTo);
    Target := Dest;
    Pixels := PixelsOf(FImage);
    if Pixels <> nil then
    begin
      Source := TRectF.Create(TPointF.Create(0, 0), FImage.Size);
      FRatio.TransformRect(Target, Source);
      if Crop <> Target then
        Source := MapRectBetween(Crop, Target, Source);
      Exit(MakeImageFilter(Pixels, ToSkRect(Source), CropTo, kFilterHigh));
    end;
  end;
  Result := TransparentBlack;
end;

{ has it lengths that depend on what it is in? }
function DependsOnViewport(AnObject: TLayoutObject): Boolean;

  function Is_(const Length: TLength): Boolean;
  begin
    Result := Length.HasPercent;
  end;

var
  Style: TComputedStyle;
  Child: TLayoutObject;
begin
  Result := False;
  if (AnObject.SVG = nil) or AnObject.SVG.IsHidden then
    Exit;
  if AnObject.SVG.IsText then
    Exit(AnObject.SVG.Kind = TSVGKind.kText);
  Style := AnObject.Style;
  if (AnObject.SVG.Kind = TSVGKind.kShape) and (Style.StrokeWidth is TCSSPrimitiveValue) and
    TCSSPrimitiveValue(Style.StrokeWidth).IsPercentage then
    Exit(True);
  case TagOf(AnObject.Element) of
    kSVGRectTag, kSVGImageTag, kSVGForeignObjectTag, kSVGSvgTag:
      Result := Is_(Style.X) or Is_(Style.Y) or Is_(Style.Width) or Is_(Style.Height) or Is_(Style.Rx) or
        Is_(Style.Ry);
    kSVGCircleTag: Result := Is_(Style.Cx) or Is_(Style.Cy) or Is_(Style.R);
    kSVGEllipseTag: Result := Is_(Style.Cx) or Is_(Style.Cy) or Is_(Style.Rx) or Is_(Style.Ry);
    kSVGLineTag:
      Result := (Pos('%', SVGAttribute(AnObject.Element, kSVGX1Attr)) > 0) or
        (Pos('%', SVGAttribute(AnObject.Element, kSVGY1Attr)) > 0) or
        (Pos('%', SVGAttribute(AnObject.Element, kSVGX2Attr)) > 0) or
        (Pos('%', SVGAttribute(AnObject.Element, kSVGY2Attr)) > 0);
  end;
  Child := AnObject.FirstChild;
  while (Child <> nil) and not Result do
  begin
    Result := DependsOnViewport(Child);
    Child := Child.NextSibling;
  end;
end;

constructor TFEElementImage.Create(AFilter: TFilter);
begin
  inherited Create(AFilter);
  FSpace := kInterpolationSpaceSRGB;
  FHasFixedSpace := True;
end;

function TFEElementImage.SourceToDestination: TAffineTransform;
var
  Target: TRectF;
  Viewport: TSizeF;
  X, Y: Single;
begin
  Target := Filter.MapLocalRectToAbsoluteRect(Subregion);
  X := Filter.Scale;
  Y := X;
  if DependsOnViewport(FObject) then
  begin
    X := 1;
    Y := 1;
    Viewport := ViewportOf(FObject);
    if not Viewport.IsEmpty then
    begin
      X := Target.Width / Viewport.Width;
      Y := Target.Height / Viewport.Height;
    end;
  end;
  Result := TAffineTransform.Translation(Target.X, Target.Y);
  Result.Scale(X, Y);
end;

function TFEElementImage.RepaintRect: TRectF;
begin
  Result := SourceToDestination.MapRect(FObject.SVG.ToParent.MapRect(FObject.SVG.DecoratedBox));
end;

function TFEElementImage.MapInputs(const R: TRectF): TRectF;
begin
  if FObject = nil then
    Exit(TRectF.Create(0, 0, 0, 0));
  Result := Filter.MapLocalRectToAbsoluteRect(Subregion);
  Result.Intersect(RepaintRect);
end;

function TFEElementImage.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Artifact: TPaintArtifact;
  Painter: TSVGPainter;
  Recorder: TPaintRecorder;
  Crop: TSkRect;
  Cull: TRectF;
begin
  if FObject = nil then
    Exit(TransparentBlack);
  CropRect(Crop);
  Cull := IntersectRects(ToRectF(Crop), RepaintRect);
  Artifact := TPaintArtifact.CreateWithin(FTrees);
  Painter := TSVGPainter.Create(FImages, Artifact);
  Recorder := TPaintRecorder.Create;
  Recorder.Concat(SourceToDestination.ToSkMatrix);
  Recorder.DrawRecord(Painter.RecordOf(FObject));
  Result := MakeRecordFilter(Recorder.Finish, ToSkRect(Cull));
  Recorder.Free;
  Painter.Free;
  Artifact.Free;
end;

{ --- building --- }

type
  TNamedEffect = record
    Name: UnicodeString;
    Effect: TFilterEffect;
  end;

  TBuilder = class
  private
    FContext: TSVGFilterContext;
    FFilter: TFilter;
    { the first two are always there }
    FNamed: array of TNamedEffect;
    FElement: TElement;
    FStyle: TComputedStyle;
    procedure Name(const AName: UnicodeString; Effect: TFilterEffect);
    function EffectById(const Id: UnicodeString): TFilterEffect;
    function Input(Attr: TSVGAttr = kSVGInAttr): TFilterEffect;
    function MakeEffect: TFilterEffect;
    function MakeColorMatrix: TFilterEffect;
    function MakeComponentTransfer: TFilterEffect;
    function MakeComposite: TFilterEffect;
    function MakeConvolveMatrix: TFilterEffect;
    function MakeImage: TFilterEffect;
    function MakeLighting: TFilterEffect;
    function MakeMerge: TFilterEffect;
    procedure SetSubregion(Effect: TFilterEffect; OfBox: Boolean);
    function SideOf(Element: TElement; Attr: TSVGAttr; Default: Double): TCSSPrimitiveValue;
    function RectangleOf(Element: TElement; OfBox: Boolean; X, Y, Width, Height: Double): TRectF;
  public
    procedure Build(Element: TElement);
  end;

const
  kSourceGraphic = 'SourceGraphic';
  kSourceAlpha = 'SourceAlpha';
  kBuiltIn = 2;

function TBuilder.SideOf(Element: TElement; Attr: TSVGAttr; Default: Double): TCSSPrimitiveValue;
begin
  Result := ParseSVGLength(SVGAttribute(Element, Attr), TCSSNumericLiteralValue.Create(Default,
    TUnitType.kPercentage));
end;

{ x, y, width and height. The numbers are percentages for those that are missing }
function TBuilder.RectangleOf(Element: TElement; OfBox: Boolean; X, Y, Width, Height: Double): TRectF;
var
  Viewport: TSizeF;
  Style: TComputedStyle;
  Around: TElement;
  AnObject: TLayoutObject;
begin
  Style := StyleOf(Element);
  if Style = nil then
    Exit(TRectF.Create(0, 0, 0, 0));
  Viewport := FContext.Viewport;
  if not FContext.HasViewport then
  begin
    Viewport := TSizeF.Create(0, 0);
    Around := Element;
    if TagOf(Element) <> kSVGFilterTag then
      Around := Element.ParentElement;
    AnObject := LayoutObjectOf(Around);
    if AnObject <> nil then
      Viewport := ViewportOf(AnObject);
  end;
  Result := SVGRectangleIn(FContext.View, Style, OfBox, FContext.ReferenceBox, Viewport,
    SideOf(Element, kSVGXAttr, X), SideOf(Element, kSVGYAttr, Y), SideOf(Element, kSVGWidthAttr, Width),
    SideOf(Element, kSVGHeightAttr, Height));
end;

procedure TBuilder.Name(const AName: UnicodeString; Effect: TFilterEffect);
var
  I: LongInt;
begin
  for I := 0 to High(FNamed) do
    if FNamed[I].Name = AName then
    begin
      { a name of ours cannot be taken, and then it is as if there were no such element }
      if I >= kBuiltIn then
      begin
        FNamed[I].Effect := Effect;
        FFilter.LastEffect := Effect;
      end;
      Exit;
    end;
  SetLength(FNamed, System.Length(FNamed) + 1);
  FNamed[High(FNamed)].Name := AName;
  FNamed[High(FNamed)].Effect := Effect;
  if System.Length(FNamed) > kBuiltIn then
    FFilter.LastEffect := Effect;
end;

function TBuilder.EffectById(const Id: UnicodeString): TFilterEffect;
var
  I: LongInt;
begin
  if Id <> '' then
    for I := 0 to High(FNamed) do
      if FNamed[I].Name = Id then
        Exit(FNamed[I].Effect);
  Result := FFilter.LastEffect;
  if Result = nil then
    Result := FNamed[0].Effect;
end;

function TBuilder.Input(Attr: TSVGAttr): TFilterEffect;
begin
  Result := EffectById(SVGAttribute(FElement, Attr));
end;

function IsDisplayed(Element: TElement): Boolean;
begin
  while Element <> nil do
  begin
    if (Element.Style = nil) or (TComputedStyle(Element.Style).Display = TDisplay.kNone) then
      Exit(False);
    Element := FlatParentElement(Element);
  end;
  Result := True;
end;

{ an element that is not displayed has only its attribute, or else what its parent has }
function IsLinear(Element: TElement; IsParent: Boolean): Boolean;
var
  Text: UnicodeString;
begin
  if IsDisplayed(Element) then
    Exit(TComputedStyle(Element.Style).ColorInterpolationFilters = Kw.kLinearrgb);
  Text := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(SVGAttribute(Element,
    kSVGColorInterpolationFiltersAttr)));
  if (Text = 'linearrgb') or (Text = 'srgb') or (Text = 'auto') then
    Result := Text = 'linearrgb'
  else
    Result := IsParent;
end;

procedure TBuilder.Build(Element: TElement);
var
  Effect: TFilterEffect;
  OfBox, IsParentLinear: Boolean;
  Result_: UnicodeString;
begin
  Name(kSourceGraphic, FFilter.SourceGraphic);
  Name(kSourceAlpha, TSourceAlpha.Create(FFilter.SourceGraphic));
  OfBox := SVGAttribute(Element, kSVGPrimitiveUnitsAttr) = 'objectBoundingBox';
  IsParentLinear := IsLinear(Element, False);
  FElement := Element.FirstElementChild;
  while FElement <> nil do
  begin
    FStyle := StyleOf(FElement);
    if FElement.IsSVGElement and (FStyle <> nil) then
    begin
      Effect := MakeEffect;
      if Effect <> nil then
      begin
        SetSubregion(Effect, OfBox);
        if IsLinear(FElement, IsParentLinear) then
          Effect.OperatingSpace := kInterpolationSpaceLinear
        else
          Effect.OperatingSpace := kInterpolationSpaceSRGB;
        Result_ := SVGAttribute(FElement, kSVGResultAttr);
        if Result_ = '' then
          FFilter.LastEffect := Effect
        else
          Name(Result_, Effect);
      end;
    end;
    FElement := NextElementSibling(FElement);
  end;
end;

procedure TBuilder.SetSubregion(Effect: TFilterEffect; OfBox: Boolean);
var
  R, Given: TRectF;
  I: LongInt;

  function Has(Attr: TSVGAttr): Boolean;
  begin
    Result := FElement.HasAttribute(TQualifiedName(Attr));
  end;

begin
  R := FFilter.Region;
  if (Effect.Kind <> kFilterEffectTile) and (Effect.InputCount > 0) then
  begin
    R := TRectF.Create(0, 0, 0, 0);
    for I := 0 to Effect.InputCount - 1 do
    begin
      if Effect.InputEffect(I).Kind = kFilterEffectSource then
      begin
        R := FFilter.Region;
        Break;
      end;
      R.Union(Effect.InputEffect(I).Subregion);
    end;
  end;
  Given := RectangleOf(FElement, OfBox, 0, 0, 100, 100);
  if Has(kSVGXAttr) then
    R.X := Given.X;
  if Has(kSVGYAttr) then
    R.Y := Given.Y;
  if Has(kSVGWidthAttr) then
    R.Width := Given.Width;
  if Has(kSVGHeightAttr) then
    R.Height := Given.Height;
  Effect.Subregion := R;
end;

function TBuilder.MakeEffect: TFilterEffect;
const
  kBlendModes: array[0..15] of TSkBlendMode = (kSkBlendSrcOver, kSkBlendMultiply, kSkBlendScreen, kSkBlendDarken,
    kSkBlendLighten, kSkBlendOverlay, kSkBlendColorDodge, kSkBlendColorBurn, kSkBlendHardLight, kSkBlendSoftLight,
    kSkBlendDifference, kSkBlendExclusion, kSkBlendHue, kSkBlendSaturation, kSkBlendColor, kSkBlendLuminosity);
var
  X, Y: Single;
  Color: TColor;

  function ColorOf(Value: TCSSValue): TColor;
  begin
    Result := ResolveColor(Value, FStyle.CurrentColor);
  end;

begin
  Result := nil;
  case TagOf(FElement) of
    kSVGFeBlendTag:
      begin
        Result := TFEBlend.Create(FFilter, kBlendModes[WordOf(FElement, kSVGModeAttr, ['normal', 'multiply', 'screen',
          'darken', 'lighten', 'overlay', 'color-dodge', 'color-burn', 'hard-light', 'soft-light', 'difference',
          'exclusion', 'hue', 'saturation', 'color', 'luminosity'], 0)]);
        Result.AddInput(Input);
        Result.AddInput(Input(kSVGIn2Attr));
      end;
    kSVGFeColorMatrixTag: Result := MakeColorMatrix;
    kSVGFeComponentTransferTag: Result := MakeComponentTransfer;
    kSVGFeCompositeTag: Result := MakeComposite;
    kSVGFeConvolveMatrixTag: Result := MakeConvolveMatrix;
    kSVGFeDiffuseLightingTag, kSVGFeSpecularLightingTag: Result := MakeLighting;
    kSVGFeDisplacementMapTag:
      begin
        Result := TFEDisplacementMap.Create(FFilter, WordOf(FElement, kSVGXChannelSelectorAttr, ['R', 'G', 'B', 'A'],
          3), WordOf(FElement, kSVGYChannelSelectorAttr, ['R', 'G', 'B', 'A'], 3), NumberOf(FElement, kSVGScaleAttr,
          0));
        Result.AddInput(Input);
        Result.AddInput(Input(kSVGIn2Attr));
      end;
    kSVGFeDropShadowTag:
      begin
        NumbersOf(FElement, kSVGStdDeviationAttr, 2, X, Y);
        Color := ColorOf(FStyle.FloodColor);
        Result := TFEDropShadow.Create(FFilter, Max(X, 0), Max(Y, 0), NumberOf(FElement, kSVGDxAttr, 2),
          NumberOf(FElement, kSVGDyAttr, 2), Color, FStyle.FloodOpacity);
        Result.AddInput(Input);
        Result.IsTainted := Result.IsTainted or DependsOnCurrentColor(FStyle.FloodColor);
      end;
    kSVGFeFloodTag:
      begin
        Color := ColorOf(FStyle.FloodColor);
        Result := TFEFlood.Create(FFilter, Color.ToSkColor4f, FStyle.FloodOpacity);
        Result.IsTainted := DependsOnCurrentColor(FStyle.FloodColor);
      end;
    kSVGFeGaussianBlurTag:
      begin
        NumbersOf(FElement, kSVGStdDeviationAttr, 0, X, Y);
        Result := TFEGaussianBlur.Create(FFilter, Max(X, 0), Max(Y, 0));
        Result.AddInput(Input);
      end;
    kSVGFeImageTag: Result := MakeImage;
    kSVGFeMergeTag: Result := MakeMerge;
    kSVGFeMorphologyTag:
      begin
        NumbersOf(FElement, kSVGRadiusAttr, 0, X, Y);
        Result := TFEMorphology.Create(FFilter, SVGAttribute(FElement, kSVGOperatorAttr) = 'dilate', X, Y);
        Result.AddInput(Input);
      end;
    kSVGFeOffsetTag:
      begin
        Result := TFEOffset.Create(FFilter, NumberOf(FElement, kSVGDxAttr, 0), NumberOf(FElement, kSVGDyAttr, 0));
        Result.AddInput(Input);
      end;
    kSVGFeTileTag:
      begin
        Result := TFETile.Create(FFilter);
        Result.AddInput(Input);
      end;
    kSVGFeTurbulenceTag:
      begin
        NumbersOf(FElement, kSVGBaseFrequencyAttr, 0, X, Y);
        Result := TFETurbulence.Create(FFilter, SVGAttribute(FElement, kSVGTypeAttr) = 'fractalNoise', X, Y,
          IntegerOf(FElement, kSVGNumOctavesAttr, 1), NumberOf(FElement, kSVGSeedAttr, 0),
          SVGAttribute(FElement, kSVGStitchTilesAttr) = 'stitch');
      end;
  end;
end;

{ Twenty numbers for a matrix, one for the others. }
function TBuilder.MakeColorMatrix: TFilterEffect;
begin
  Result := TFEColorMatrix.Create(FFilter, TColorMatrixType(WordOf(FElement, kSVGTypeAttr, ['matrix', 'saturate',
    'hueRotate', 'luminanceToAlpha'], 0)), NumberListOf(FElement, kSVGValuesAttr));
  Result.AddInput(Input);
end;

{ Each of the four channels has a function of its own. One without an element stays as it is. }
function TBuilder.MakeComponentTransfer: TFilterEffect;
var
  Red, Green, Blue, Alpha: TComponentTransferFunction;
  Child: TElement;

  procedure Read(out F: TComponentTransferFunction);
  begin
    F.Kind := TComponentTransferType(WordOf(Child, kSVGTypeAttr, ['identity', 'table', 'discrete', 'linear', 'gamma'],
      0));
    F.Slope := NumberOf(Child, kSVGSlopeAttr, 1);
    F.Intercept := NumberOf(Child, kSVGInterceptAttr, 0);
    F.Amplitude := NumberOf(Child, kSVGAmplitudeAttr, 1);
    F.Exponent := NumberOf(Child, kSVGExponentAttr, 1);
    F.Offset := NumberOf(Child, kSVGOffsetAttr, 0);
    F.TableValues := NumberListOf(Child, kSVGTableValuesAttr);
  end;

begin
  Child := FElement.FirstElementChild;
  while Child <> nil do
  begin
    if Child.IsSVGElement then
      case TagOf(Child) of
        kSVGFeFuncRTag: Read(Red);
        kSVGFeFuncGTag: Read(Green);
        kSVGFeFuncBTag: Read(Blue);
        kSVGFeFuncATag: Read(Alpha);
      end;
    Child := NextElementSibling(Child);
  end;
  Result := TFEComponentTransfer.Create(FFilter, Red, Green, Blue, Alpha);
  Result.AddInput(Input);
end;

function TBuilder.MakeComposite: TFilterEffect;
var
  K: TSkFour;
begin
  K[0] := NumberOf(FElement, kSVGK1Attr, 0);
  K[1] := NumberOf(FElement, kSVGK2Attr, 0);
  K[2] := NumberOf(FElement, kSVGK3Attr, 0);
  K[3] := NumberOf(FElement, kSVGK4Attr, 0);
  Result := TFEComposite.Create(FFilter, TCompositeOperator(WordOf(FElement, kSVGOperatorAttr, ['over', 'in', 'out',
    'atop', 'xor', 'arithmetic', 'lighter'], 0)), K);
  Result.AddInput(Input);
  Result.AddInput(Input(kSVGIn2Attr));
end;

{  }
function TBuilder.MakeConvolveMatrix: TFilterEffect;
const
  kModes: array[0..2] of TSkTileMode = (kSkTileClamp, kSkTileRepeat, kSkTileDecal);
var
  X, Y: Single;
  Order: TSize;
  Target: TPoint;
  Divisor: Single;
begin
  Order := TSize.Create(3, 3);
  if FElement.HasAttribute(TQualifiedName(kSVGOrderAttr)) and ParseNumberOptionalNumber(SVGAttribute(FElement,
    kSVGOrderAttr), X, Y) and (FloatSaturateToInt(X) > 0) and (FloatSaturateToInt(Y) > 0) then
    Order := TSize.Create(FloatSaturateToInt(X), FloatSaturateToInt(Y));
  { Which of the numbers belongs to the pixel itself. Usually it is the one in the middle. }
  Target := TPoint.Create(Order.Width div 2, Order.Height div 2);
  if FElement.HasAttribute(TQualifiedName(kSVGTargetXAttr)) then
    Target.X := IntegerOf(FElement, kSVGTargetXAttr, 0);
  if FElement.HasAttribute(TQualifiedName(kSVGTargetYAttr)) then
    Target.Y := IntegerOf(FElement, kSVGTargetYAttr, 0);
  Divisor := 0;
  if FElement.HasAttribute(TQualifiedName(kSVGDivisorAttr)) then
    Divisor := NumberOf(FElement, kSVGDivisorAttr, 1);
  Result := TFEConvolveMatrix.Create(FFilter, Order, Divisor, NumberOf(FElement, kSVGBiasAttr, 0), Target,
    kModes[WordOf(FElement, kSVGEdgeModeAttr, ['duplicate', 'wrap', 'none'], 0)],
    SVGAttribute(FElement, kSVGPreserveAlphaAttr) = 'true', NumberListOf(FElement, kSVGKernelMatrixAttr));
  Result.AddInput(Input);
end;

{  }
function TBuilder.MakeImage: TFilterEffect;
const
  kAligns: array[TSVGAlign] of RawByteString = ('Min', 'Mid', 'Max');
var
  Href: UnicodeString;
  View: TLayoutView;
  Element: TElement;
  Url: TGURL;
  Resource: TImageResource;
  Image: TFEImage;
  Drawn: TFEElementImage;
  Region: TRectF;
  Spec: RawByteString;
begin
  Href := HrefOfSVG(FElement);
  Url := ResolveIn(FContext.View.BaseUrl, Href, string(FElement.GetDocument.CharacterSet));
  { It names an element of this page. That could show something that the page may not find out, so the result counts as
    tainted. }
  if ((Href <> '') and (Href[1] = '#')) or Url.EqualsIgnoringRef(FContext.View.BaseUrl) then
  begin
    Drawn := TFEElementImage.Create(FFilter);
    Element := ElementOfHref(FContext.View, Href, View);
    if (Element <> nil) and Element.IsSVGElement then
      Drawn.FObject := LayoutObjectOf(Element);
    if (Drawn.FObject <> nil) and (Drawn.FObject.SVG = nil) then
      Drawn.FObject := nil;
    Drawn.FImages := FContext.Images;
    Drawn.FTrees := FContext.Trees;
    Drawn.IsTainted := True;
    Exit(Drawn);
  end;
  Image := TFEImage.Create(FFilter);
  Image.FRatio := TSVGPreserveAspectRatio.Parse(SVGAttribute(FElement, kSVGPreserveAspectRatioAttr));
  Result := Image;
  Resource := FContext.Images.Load(Url);
  { a drawing takes the place it is given as this element says }
  if Resource.IsDrawing then
  begin
    Spec := 'none';
    if not Image.FRatio.IsNone then
    begin
      Spec := 'x' + kAligns[Image.FRatio.X] + 'Y' + kAligns[Image.FRatio.Y];
      if Image.FRatio.IsSlice then
        Spec := Spec + ' slice';
    end;
    Resource := FContext.Images.Load(TGURL.Create(SV(Url.GetWithoutRef.Spec + '#svgView(preserveAspectRatio(' +
      Spec + '))')));
  end;
  if Resource.IsBroken then
    Exit;
  { how large it is to be is known only after this, so here is that part of SetSubregion }
  SetSubregion(Image, SVGAttribute(FElement.ParentElement, kSVGPrimitiveUnitsAttr) = 'objectBoundingBox');
  Region := FFilter.MapLocalRectToAbsoluteRect(Image.Subregion);
  Image.FImage := Resource.GetImage(Region.Size, FFilter.Scale);
end;

{ The first child that is a light is the one that shines. }
function TBuilder.MakeLighting: TFilterEffect;
var
  Light: TLightSource;
  Child: TElement;
  Color: TColor;
  Scale: Single;

  function Place(X, Y, Z: TSVGAttr): TPoint3F;
  begin
    Result.X := NumberOf(Child, X, 0);
    Result.Y := NumberOf(Child, Y, 0);
    Result.Z := NumberOf(Child, Z, 0);
    Result := FFilter.Resolve3dPoint(Result);
  end;

begin
  Light := Default(TLightSource);
  Child := FElement.FirstElementChild;
  while (Child <> nil) and not Light.IsKnown do
  begin
    if Child.IsSVGElement then
    begin
      Light.IsKnown := True;
      case TagOf(Child) of
        kSVGFeDistantLightTag:
          begin
            Light.Kind := kSkDistantLight;
            Light.Azimuth := NumberOf(Child, kSVGAzimuthAttr, 0);
            Light.Elevation := NumberOf(Child, kSVGElevationAttr, 0);
          end;
        kSVGFePointLightTag:
          begin
            Light.Kind := kSkPointLight;
            Light.Position := Place(kSVGXAttr, kSVGYAttr, kSVGZAttr);
          end;
        kSVGFeSpotLightTag:
          begin
            Light.Kind := kSkSpotLight;
            Light.Position := Place(kSVGXAttr, kSVGYAttr, kSVGZAttr);
            Light.PointsAt := Place(kSVGPointsAtXAttr, kSVGPointsAtYAttr, kSVGPointsAtZAttr);
            Light.SpecularExponent := EnsureRange(NumberOf(Child, kSVGSpecularExponentAttr, 1), 1, 128);
            Light.LimitingConeAngle := NumberOf(Child, kSVGLimitingConeAngleAttr, 0);
          end;
      else
        Light.IsKnown := False;
      end;
    end;
    Child := NextElementSibling(Child);
  end;
  Color := ResolveColor(FStyle.LightingColor, FStyle.CurrentColor);
  Scale := NumberOf(FElement, kSVGSurfaceScaleAttr, 1);
  if TagOf(FElement) = kSVGFeDiffuseLightingTag then
    Result := TFELighting.CreateDiffuse(FFilter, Color, Scale, NumberOf(FElement, kSVGDiffuseConstantAttr, 1), Light)
  else
    Result := TFELighting.CreateSpecular(FFilter, Color, Scale, NumberOf(FElement, kSVGSpecularConstantAttr, 1),
      NumberOf(FElement, kSVGSpecularExponentAttr, 1), Light);
  Result.AddInput(Input);
  Result.IsTainted := Result.IsTainted or DependsOnCurrentColor(FStyle.LightingColor);
end;

{ Puts all inputs on top of each other, the last one in front. }
function TBuilder.MakeMerge: TFilterEffect;
var
  Child: TElement;
begin
  Result := TFEMerge.Create(FFilter);
  Child := FElement.FirstElementChild;
  while Child <> nil do
  begin
    if Child.IsSVGElement and (TagOf(Child) = kSVGFeMergeNodeTag) then
      Result.AddInput(EffectById(SVGAttribute(Child, kSVGInAttr)));
    Child := NextElementSibling(Child);
  end;
end;

{ Makes the chain of effects that the elements in a <filter> describe. Unless it says otherwise it reaches a tenth
  beyond the box on all sides, so that a blur has some room. }
function BuildSVGFilter(Element: TElement; const Context: TSVGFilterContext): TFilter;
var
  Builder: TBuilder;
  Region: TRectF;
begin
  Builder := TBuilder.Create;
  Builder.FContext := Context;
  Region := Builder.RectangleOf(Element, SVGAttribute(Element, kSVGFilterUnitsAttr) <> 'userSpaceOnUse', -10, -10, 120,
    120);
  Result := TFilter.Create(Context.ReferenceBox, Region, Context.Zoom, SVGAttribute(Element, kSVGPrimitiveUnitsAttr) =
    'objectBoundingBox');
  if not Region.IsEmpty then
  begin
    Result.SourceGraphic.IsTainted := Context.IsInputTainted;
    Builder.FFilter := Result;
    Builder.Build(Element);
    { also if there is nothing in it that counts }
  end;
  Builder.Free;
end;

end.
