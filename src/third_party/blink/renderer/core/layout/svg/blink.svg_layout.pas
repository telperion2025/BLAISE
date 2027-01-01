{ blink.svg_layout - where the shapes of an svg are, and how large. After Chromium 150's
  third_party/blink/renderer/core/: layout/svg/ (layout_svg_*.cc, svg_content_container.cc, svg_layout_support.cc,
  transform_helper.cc) and svg/ (svg_length_functions.cc, svg_*_element.cc). Copyright (C) 2004-2008 Nikolas Zimmermann,
  2004-2010 Rob Buis, 2005-2007 Eric Seidel, 2005, 2006 Apple Inc., 2009 Google Inc., 2009 Dirk Schulze, 2011, 2012
  Research In Motion Limited, 2012, 2014 Intel Corporation and others. Pascal version copyright (c) 2026 Andrew Christison.
  LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - All of an svg is laid out at once, when it is known how large its box is.
  - d is only an attribute, and not a property too.
  - Not here yet: text, offset-path. }
unit blink.svg_layout;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses
  gfx.geometry, skia.paint, skia.scan_hair, blink.affine_transform, blink.css_primitive_value, blink.css_value,
  blink.computed_style, blink.dom, url.gurl, blink.layout_geometry, blink.length, blink.layout_object,
  blink.layout_result, blink.qualified_name, blink.fill_layer, blink.image_resource,
  blink.svg_layout_data, blink.svg_length, blink.svg_marker_data, blink.svg_path;

type
  TLayoutObjects = array of TLayoutObject;

{ the outline of a path, which its style may have changed }
function SegmentsOf(Path: TElement): TSVGPathSegments;

{ of all that are in the page }
procedure LayoutAllSVG(Page: TPhysicalBoxFragment);
{ of one svg, for a content box that is there in its border box }
procedure LayoutSVGRoot(Root: TLayoutObject; const Content: TPhysicalRect);

{ --- for painting also }

{ what percentages are of, for something in an svg }
function ViewportOf(AnObject: TLayoutObject): TSizeF;
{ how long 100% is in that direction }
function LengthIn(const Viewport: TSizeF; Mode: TSVGLengthMode): Single;
{ the text of an attribute, or '' without it }
function SVGAttribute(Element: TElement; Attr: TSVGAttr): UnicodeString;
{ of a property. 0 for auto }
function SVGLengthOf(Value: TCSSValue; Style: TComputedStyle; Whole: Single): Single; overload;
function SVGLengthOf(const Length: TLength; Style: TComputedStyle; Whole: Single): Single; overload;
{ of an attribute }
function SVGAttributeLength(AnObject: TLayoutObject; Element: TElement; const Text: UnicodeString;
  Default: TCSSPrimitiveValue; Mode: TSVGLengthMode; const Viewport: TSizeF): Single;
{ of something in View that may not be laid out }
function SVGLengthInView(View: TLayoutView; Style: TComputedStyle; Value: TCSSPrimitiveValue; Mode: TSVGLengthMode;
  const Viewport: TSizeF): Single;
{ the property transform and those with it, for this object. Box: what it is relative to, or nil for finding it out }
function TransformOfStyle(AnObject: TLayoutObject): TAffineTransform;
{ the element that url() names, or nil. Then it is a resource of this kind }
function ResourceOf(Value: TCSSValue; Asker: TLayoutObject; Kind: TSVGKind): TLayoutObject;
{ the same for one of a list }
function ResourceOfUrl(Value: TCSSValue; Asker: TLayoutObject; Kind: TSVGKind): TLayoutObject;
{ names Value something in this document, or in another file what has that tag? }
function IsUrlOf(Value: TCSSValue; Asker: TLayoutObject; Tag: TSVGTag): Boolean;
{ of an attribute href that is seen in View. That becomes the one that the element is in }
function ElementOfHref(View: TLayoutView; const Href: UnicodeString; out Found: TLayoutView): TElement;
{ of an address that is asked for in View }
function ElementOfAddress(const Address: TGURL; var View: TLayoutView): TElement;
{ the layers of mask, those with a mask in another file too }
function MaskLayersFor(AnObject: TLayoutObject; Images: TImageLoader): TFillLayers;
{ what url() names for Asker. View becomes the one that it is in }
function ElementOfUrlValue(Value: TCSSValue; Asker: TLayoutObject; out View: TLayoutView): TElement;
{ of something with url(#name) or #name }
function ElementOfReference(Document: TDocument; const Url: UnicodeString): TElement;
{ a gradient or a pattern, and those that it names one after the other. They say what it leaves out }
function TemplatesOf(Server: TLayoutObject): TLayoutObjects;
{ the one of them with something in it, or nil }
function PatternContentOf(Pattern: TLayoutObject): TLayoutObject;
function HasFill(Style: TComputedStyle): Boolean;
function HasStroke(Style: TComputedStyle): Boolean;
{ only lines, paths and polygons can have them }
function HasMarkers(AnObject: TLayoutObject): Boolean;
{ width, joints, ends and dashes of its line }
procedure SetStrokeOf(AnObject: TLayoutObject; var Paint: TSkPaint; WithDashes: Boolean);
{ around letters that are Factor times as large }
procedure SetTextStrokeOf(AnObject: TLayoutObject; var Paint: TSkPaint; Factor: Single);
{ how much larger all in an svg is on the screen }
function ScreenScalingFactor(AnObject: TLayoutObject): Single;
{ what objectBoundingBox is for fills and masks: that of the whole text, for a part of one }
function ReferenceBoxOf(AnObject: TLayoutObject): TRectF;
{ the same with the line around it }
function StrokeBoxOf(AnObject: TLayoutObject): TRectF;
{ where Marker is drawn, seen from the shape }
function MarkerTransformation(Marker: TLayoutObject; const Position: TSVGMarkerPosition; StrokeWidth: Single):
  TAffineTransform;
{ the marker that is at that place, or nil }
function MarkerFor(Shape: TLayoutObject; const Position: TSVGMarkerPosition): TLayoutObject;
{ what the unit of a marker is }
function StrokeWidthForMarkers(Shape: TLayoutObject): Single;
{ May it be laid out by itself after its place or its own shape has changed? Then only the boxes around it change with it,
  and LayoutAlone does that. It is what an animation of one shape needs for each frame }
function CanLayoutAlone(AnObject: TLayoutObject): Boolean;
procedure LayoutAlone(AnObject: TLayoutObject);
{ overflow says that what is outside is not to be seen }
function CutsOffOverflow(Style: TComputedStyle): Boolean;
{ of a text or of an inline in it: with lines around letters and shadows, for a box without them }
function VisualBoxOfText(AnObject: TLayoutObject; const Box: TRectF): TRectF;

implementation

uses
  Math, base.strings.string_view, base.strings.utf_string_conversions, url.url_util, gfx.transform, skia.dash,
  skia.path, skia.path_measure, skia.geometry, skia.rect, skia.rrect, skia.stroke, blink.atomic_string,
  blink.block_node, blink.constraint_space, blink.css_image_values, blink.css_path_values, blink.css_unit_type,
  blink.css_value_keywords, blink.embedded_content, blink.float_rounded_rect, blink.html_parser_idioms,
  blink.layout_style, blink.layout_unit, blink.length_functions, blink.math_functions,
  blink.string_functions, blink.style_transform, blink.svg_parser_utilities,
  blink.svg_preserve_aspect_ratio, blink.svg_view_spec, blink.font, blink.font_description,
  blink.font_size_functions, blink.shadow, blink.svg_text_layout_algorithm, blink.svg_text_layout_attributes_builder;

type
  Kw = TCSSValueID;

function SVGAttribute(Element: TElement; Attr: TSVGAttr): UnicodeString;
begin
  Result := UnicodeString(Element.GetAttribute(TQualifiedName(Attr)));
end;

function SegmentsOf(Path: TElement): TSVGPathSegments;
var
  Value: TCSSValue;
begin
  Result := nil;
  { something that has no style is not in the page, but others may still name it }
  if Path.Style = nil then
  begin
    ParseSVGPath(SVGAttribute(Path, kSVGDAttr), Result);
    Exit;
  end;
  { d as the style has it, which CSS may have set }
  Value := TComputedStyle(Path.Style).D;
  if Value is TCSSPathValue then
    Result := TCSSPathValue(Value).Segments;
end;

{ --- lengths --- }

function ViewportOf(AnObject: TLayoutObject): TSizeF;
begin
  { what is in the outermost svg asks for its content box }
  if (AnObject.SVG <> nil) and (AnObject.SVG.Kind = TSVGKind.kRoot) then
    Exit(AnObject.SVG.Viewport.Size);
  AnObject := AnObject.Parent;
  while AnObject <> nil do
  begin
    { goes outwards to the svg that it is in }
    if (AnObject.SVG <> nil) and (AnObject.SVG.Kind in [TSVGKind.kRoot, TSVGKind.kViewportContainer]) then
      if AnObject.SVG.ViewBox.IsEmpty then
        { lengths in it are in the units of the view box, if there is one }
        Exit(AnObject.SVG.Viewport.Size)
      else
        Exit(AnObject.SVG.ViewBox.Size);
    AnObject := AnObject.Parent;
  end;
  Result := TSizeF.Create(0, 0);
end;

function LengthIn(const Viewport: TSizeF; Mode: TSVGLengthMode): Single;
begin
  case Mode of
    TSVGLengthMode.kWidth: Result := Viewport.Width;
    TSVGLengthMode.kHeight: Result := Viewport.Height;
  else
    { the diagonal, so that it is as long as the sides if these are the same }
    Result := ClampToFloat(Sqrt((Double(Viewport.Width) * Viewport.Width + Double(Viewport.Height) * Viewport.Height)
      / 2));
  end;
end;

function SVGLengthOf(const Length: TLength; Style: TComputedStyle; Whole: Single): Single;
var
  Zoom: Single;
begin
  if not Length.HasOnlyFixedAndPercent then
    Exit(0);
  { all of this is without zoom, as the root puts it on at last }
  Zoom := Style.EffectiveZoom;
  Result := FloatValueForLength(Length, Whole * Zoom) / Zoom;
end;

function SVGLengthOf(Value: TCSSValue; Style: TComputedStyle; Whole: Single): Single;
begin
  { auto and the like }
  if Value is TCSSIdentifierValue then
    Exit(0);
  Result := SVGLengthOf(ComputedLength(Value, Style.EffectiveZoom), Style, Whole);
end;

function PairOf(const X, Y: TLength; Style: TComputedStyle; const Viewport: TSizeF): TPointF;
begin
  Result := TPointF.Create(SVGLengthOf(X, Style, Viewport.Width), SVGLengthOf(Y, Style, Viewport.Height));
end;

function SVGLengthInView(View: TLayoutView; Style: TComputedStyle; Value: TCSSPrimitiveValue; Mode: TSVGLengthMode;
  const Viewport: TSizeF): Single;
var
  { for rem and vw the page is needed too }
  Context: TSVGLengthContext;
  Root: TElement;
  RootStyle: TComputedStyle;
begin
  RootStyle := nil;
  Root := View.Document.DocumentElement;
  if Root <> nil then
    RootStyle := TComputedStyle(Root.Style);
  Context := TSVGLengthContext.Create(Style, RootStyle, TSizeF.Create(View.WindowWidth, View.WindowHeight));
  Context.Viewport := Viewport;
  Result := Context.ValueOf(Value, Mode);
  Context.Free;
end;

function SVGAttributeLength(AnObject: TLayoutObject; Element: TElement; const Text: UnicodeString;
  Default: TCSSPrimitiveValue; Mode: TSVGLengthMode; const Viewport: TSizeF): Single;
begin
  Result := SVGLengthInView(AnObject.View, AnObject.Style, ParseSVGLength(Text, Default), Mode, Viewport);
end;

{ a value for attributes that are not there }
function Pixels(Value: Double): TCSSPrimitiveValue;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kUserUnits);
end;

function PerCent(Value: Double): TCSSPrimitiveValue;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kPercentage);
end;

{ --- others that are named --- }

function Decoded(const Name: UnicodeString): UnicodeString;
begin
  { in an address letters may be written as %41 }
  Result := UTF8ToUTF16(DecodeUrlEscapeSequences(SV(UTF16ToUTF8(Name)), TDecodeUrlMode.kUtf8OrIsomorphic));
end;

function ElementOfReference(Document: TDocument; const Url: UnicodeString): TElement;
var
  Name: UnicodeString;
begin
  if (Length(Url) < 2) or (Url[1] <> '#') then
    Exit(nil);
  Name := Copy(Url, 2, MaxInt);
  { it can only be so if there is a % }
  if Pos('%', Name) > 0 then
    Name := Decoded(Name);
  Result := Document.GetElementById(TAtomicString.Create(Name));
end;

function ElementOfAddress(const Address: TGURL; var View: TLayoutView): TElement;
var
  Own: TLayoutView;
begin
  Result := nil;
  { the page that asks }
  Own := View;
  if not Address.EqualsIgnoringRef(View.BaseUrl) then
  begin
    { another file: perhaps it is there already }
    if not Assigned(View.OnViewOfFile) then
      Exit;
    View := View.OnViewOfFile(Address);
    if (View <> nil) and Assigned(Own.OnFileNeeded) then
      { it is not known yet, so it has to be fetched }
      Own.OnFileNeeded(View);
  end;
  if View = nil then
    Exit;
  { a name in the file, or all of it }
  if Address.Ref <> '' then
    Result := ElementOfReference(View.Document, '#' + UnicodeString(Address.Ref))
  else if View <> Own then
    Result := View.Document.DocumentElement;
end;

function ElementOfHref(View: TLayoutView; const Href: UnicodeString; out Found: TLayoutView): TElement;
begin
  Found := View;
  { most references are to something in the same page }
  if (Href <> '') and (Href[1] = '#') then
    Result := ElementOfReference(View.Document, Href)
  else
    Result := ElementOfAddress(View.BaseUrl.Resolve(SV(Href)), Found);
end;

{ the next one that a pattern or a gradient takes what it does not say itself from, or nil }
function TemplateOf(Server: TLayoutObject): TLayoutObject;
var
  View: TLayoutView;
  Element: TElement;
begin
  Element := ElementOfHref(Server.View, HrefOfSVG(Server.Element), View);
  { the name leads nowhere }
  if Element = nil then
    Exit(nil);
  Result := LayoutObjectOf(Element);
  { a pattern cannot take from a gradient }
  if (Result <> nil) and ((Result.SVG = nil) or (Result.SVG.Kind <> Server.SVG.Kind)) then
    Result := nil;
end;

function TemplatesOf(Server: TLayoutObject): TLayoutObjects;
var
  I: LongInt;
begin
  Result := nil;
  while Server <> nil do
  begin
    { they may name each other in a circle }
    for I := 0 to High(Result) do
      if Result[I] = Server then
        Exit;
    Insert(Server, Result, Length(Result));
    Server := TemplateOf(Server);
  end;
end;

function PatternContentOf(Pattern: TLayoutObject): TLayoutObject;
var
  One: TLayoutObject;
begin
  { only the first with children counts, even if others say more about the rest }
  for One in TemplatesOf(Pattern) do
    if One.Element.FirstElementChild <> nil then
      Exit(One);
  Result := nil;
end;

function HasCycle(Resource: TLayoutObject): Boolean; forward;

{ it may be in another file }
function ElementOfUrlValue(Value: TCSSValue; Asker: TLayoutObject; out View: TLayoutView): TElement;
var
  Url: TCSSUrlData;
begin
  View := Asker.View;
  { none, or something else than url() }
  if not (Value is TCSSURIValue) then
    Exit(nil);
  Url := TCSSURIValue(Value).UrlData;
  { url(#name) is always in this document, whatever its base is }
  if Url.IsLocal then
    Exit(ElementOfReference(View.Document, StripLeadingAndTrailingHTMLSpaces(UnicodeString(Url.UnresolvedUrl))));
  Result := ElementOfAddress(TGURL.Create(SV(Url.ResolvedUrl.Text)), View);
end;

function IsUrlOf(Value: TCSSValue; Asker: TLayoutObject; Tag: TSVGTag): Boolean;
var
  View: TLayoutView;
  Element: TElement;
begin
  Result := Value is TCSSURIValue;
  { in the same document it is known by its kind }
  if not Result or TCSSURIValue(Value).UrlData.IsLocal then
    Exit;
  Element := ElementOfUrlValue(Value, Asker, View);
  Result := (Element <> nil) and Element.IsSVGElement and (Element.TagQName.Impl.SVGTag = Tag);
end;

function MaskLayersFor(AnObject: TLayoutObject; Images: TImageLoader): TFillLayers;
var
  I: SizeInt;
  Value: TCSSValue;
begin
  { the layers as in any box, and then those that are not pictures but a <mask> }
  Result := MaskLayersOf(AnObject.Style, Images);
  for I := 0 to High(Result) do
  begin
    Value := AnObject.Style.MaskImage;
    { a list has one for each layer }
    if (Value is TCSSValueList) and not (Value is TCSSFunctionValue) then
      Value := TCSSValueList(Value)[I];
    if IsUrlOf(Value, AnObject, kSVGMaskTag) then
      Result[I].SVGMask := Value;
  end;
end;

function ResourceOfUrl(Value: TCSSValue; Asker: TLayoutObject; Kind: TSVGKind): TLayoutObject;
var
  View: TLayoutView;
  Element: TElement;
begin
  Result := nil;
  Element := ElementOfUrlValue(Value, Asker, View);
  if Element = nil then
    Exit;
  Result := LayoutObjectOf(Element);
  { of the wrong kind, or it leads back to itself: then it is as if it were not there }
  if (Result <> nil) and ((Result.SVG = nil) or (Result.SVG.Kind <> Kind) or HasCycle(Result)) then
    Result := nil;
end;

function ResourceOf(Value: TCSSValue; Asker: TLayoutObject; Kind: TSVGKind): TLayoutObject;
begin
  { only the first of a list is used }
  if (Value is TCSSValueList) and (TCSSValueList(Value).Count > 0) then
    Value := TCSSValueList(Value)[0];
  Result := ResourceOfUrl(Value, Asker, Kind);
end;

{ does what AnObject asks for lead back to a resource that is being checked? }
function FindCycleIn(AnObject: TLayoutObject): Boolean;
var
  Style: TComputedStyle;

  function Leads(Value: TCSSValue; Kinds: TSVGKinds): Boolean;
  var
    View: TLayoutView;
    Element: TElement;
    Resource: TLayoutObject;
    I: LongInt;
  begin
    { a list leads back if any of its values does }
    Result := False;
    if Value is TCSSValueList then
    begin
      for I := 0 to TCSSValueList(Value).Count - 1 do
        if Leads(TCSSValueList(Value)[I], Kinds) then
          Exit(True);
      Exit;
    end;
    Element := ElementOfUrlValue(Value, AnObject, View);
    if Element = nil then
      Exit;
    Resource := LayoutObjectOf(Element);
    { only what is of that kind would be used }
    Result := (Resource <> nil) and (Resource.SVG <> nil) and (Resource.SVG.Kind in Kinds) and HasCycle(Resource);
  end;

begin
  Style := AnObject.Style;
  { all properties that may name a resource }
  Result := Leads(Style.ClipPath, [TSVGKind.kClipper])
    or Leads(Style.MarkerStart, [TSVGKind.kMarker]) or Leads(Style.MarkerMid, [TSVGKind.kMarker])
    or Leads(Style.MarkerEnd, [TSVGKind.kMarker]) or Leads(Style.Fill, [TSVGKind.kPattern])
    or Leads(Style.Stroke, [TSVGKind.kPattern]) or Leads(Style.MaskImage, [TSVGKind.kMasker])
    or Leads(Style.Filter, [TSVGKind.kFilter]);
end;

function FindCycleBelow(AnObject: TLayoutObject): Boolean;
var
  Child: TLayoutObject;
begin
  Result := False;
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    { other resources in it are drawn only if something names them }
    if (Child.SVG <> nil) and not (Child.SVG.Kind in kSVGResourceKinds) then
      if FindCycleIn(Child) or FindCycleBelow(Child) then
        Exit(True);
    Child := Child.NextSibling;
  end;
end;

function HasCycle(Resource: TLayoutObject): Boolean;
var
  Content: TLayoutObject;
begin
  { already known, or it is just being looked at, so this is the way back }
  case Resource.SVG.Cycle of
    TSVGCycleState.kChecking, TSVGCycleState.kFound: Exit(True);
    TSVGCycleState.kNone: Exit(False);
  end;
  { marked first, so that the way back is found }
  Resource.SVG.Cycle := TSVGCycleState.kChecking;
  case Resource.SVG.Kind of
    TSVGKind.kMarker, TSVGKind.kClipper: Result := FindCycleIn(Resource) or FindCycleBelow(Resource);
    TSVGKind.kPattern:
      begin
        { what is drawn in a pattern may belong to another one }
        Content := PatternContentOf(Resource);
        Result := (Content <> nil) and FindCycleBelow(Content);
      end;
  else
    Result := FindCycleBelow(Resource);
  end;
  if Result then
    Resource.SVG.Cycle := TSVGCycleState.kFound
  else
    Resource.SVG.Cycle := TSVGCycleState.kNone;
end;

function IsNoneValue(Value: TCSSValue): Boolean;
begin
  { no line or color at all }
  Result := (Value = nil) or IsWordValue(Value, Kw.kNone);
end;

function HasFill(Style: TComputedStyle): Boolean;
begin
  Result := not IsNoneValue(Style.Fill);
end;

function HasStroke(Style: TComputedStyle): Boolean;
begin
  Result := not IsNoneValue(Style.Stroke);
end;

function CutsOffOverflow(Style: TComputedStyle): Boolean;
begin
  Result := (Style.OverflowX = Kw.kHidden) or (Style.OverflowX = Kw.kClip) or (Style.OverflowX = Kw.kScroll);
end;

function HasMarkers(AnObject: TLayoutObject): Boolean;
var
  Style: TComputedStyle;
begin
  Style := AnObject.Style;
  { circles and rectangles have no places for them }
  Result := (AnObject.Element.TagQName.Impl.SVGTag in [kSVGLineTag, kSVGPathTag, kSVGPolygonTag, kSVGPolylineTag])
    and not (IsNoneValue(Style.MarkerStart) and IsNoneValue(Style.MarkerMid) and IsNoneValue(Style.MarkerEnd));
end;

{ --- transforms --- }

function TransformOfStyle(AnObject: TLayoutObject): TAffineTransform;
var
  Style: TComputedStyle;
  Box: TRectF;
  M: TTransform;
  Origin: TPointF;
  Zoom, Z: Single;
begin
  Style := AnObject.Style;
  if not Style.HasTransform then
    Exit(TAffineTransform.Identity);
  { what percentages and the origin are relative to }
  case Style.TransformBox of
    Kw.kFillBox, Kw.kContentBox: Box := AnObject.SVG.ObjectBox;
    Kw.kStrokeBox, Kw.kBorderBox: Box := StrokeBoxOf(AnObject);
  else
    Box := TRectF.Create(TPointF.Create(0, 0), ViewportOf(AnObject));
  end;
  { lengths in transform have the zoom in them, and the svg has not }
  Zoom := Style.EffectiveZoom;
  if Zoom <> 1 then
    Box.Scale(Zoom);
  { in the order that css-transforms-2 says }
  M := TTransform.Translation(0, 0);
  Origin := TransformOriginOf(Style, Box, Z);
  M.Translate3d(Origin.X, Origin.Y, Z);
  ApplyTranslate(Style, Box.Size, M);
  ApplyRotate(Style, M);
  ApplyScale(Style, M);
  ApplyTransformList(Style, Box.Size, M);
  M.Translate3d(-Origin.X, -Origin.Y, -Z);
  Result := TAffineTransform.From(M);
  { and the zoom goes out again }
  if Zoom <> 1 then
    Result.Zoom(Single(1 / Zoom));
end;

{ to the border box of the svg }
function TransformToRoot(AnObject: TLayoutObject): TAffineTransform;
begin
  { one step after the other up to the root }
  Result := AnObject.SVG.ToParent;
  while AnObject.SVG.Kind <> TSVGKind.kRoot do
  begin
    AnObject := AnObject.Parent;
    if (AnObject = nil) or (AnObject.SVG = nil) then
      Exit;
    Result := AnObject.SVG.ToParent * Result;
  end;
end;

{ --- lines around shapes --- }

{ DashScale: what lengths of dashes are multiplied by }
procedure SetStroke(AnObject: TLayoutObject; var Paint: TSkPaint; WithDashes: Boolean; Width, DashScale: Single);
var
  Style: TComputedStyle;
  Whole: Single;
  Intervals: array of Single;
  I: LongInt;
  Sum, Offset: Single;
  List: TCSSValueList;
begin
  Style := AnObject.Style;
  { Skia draws the line around it }
  Paint.Style := kSkStroke;
  Paint.StrokeWidth := Width;
  case Style.StrokeLinecap of
    Kw.kRound: Paint.StrokeCap := kSkRoundCap;
    Kw.kSquare: Paint.StrokeCap := kSkSquareCap;
  else
    Paint.StrokeCap := kSkButtCap;
  end;
  case Style.StrokeLinejoin of
    Kw.kRound: Paint.StrokeJoin := kSkRoundJoin;
    Kw.kBevel: Paint.StrokeJoin := kSkBevelJoin;
  else
    Paint.StrokeJoin := kSkMiterJoin;
  end;
  Paint.StrokeMiter := Style.StrokeMiterlimit;
  { for the size of the line dashes do not matter }
  if not WithDashes or not (Style.StrokeDasharray is TCSSValueList) then
    Exit;
  { percentages are of the diagonal }
  Whole := LengthIn(ViewportOf(AnObject), TSVGLengthMode.kOther);
  List := TCSSValueList(Style.StrokeDasharray);
  if List.Count = 0 then
    Exit;
  { an odd number of them comes twice }
  SetLength(Intervals, List.Count shl (List.Count and 1));
  Sum := 0;
  for I := 0 to High(Intervals) do
  begin
    Intervals[I] := SVGLengthOf(List[I mod List.Count], Style, Whole) * DashScale;
    Sum := Sum + Intervals[I];
  end;
  { nothing but gaps of no length is a full line }
  if Sum = 0 then
    Exit;
  Offset := SVGLengthOf(Style.StrokeDashoffset, Style, Whole) * DashScale;
  Paint.Dash.Init(Intervals, Offset);
end;

procedure SetStrokeOf(AnObject: TLayoutObject; var Paint: TSkPaint; WithDashes: Boolean);
begin
  SetStroke(AnObject, Paint, WithDashes, AnObject.SVG.StrokeWidth, AnObject.SVG.DashScale);
end;

procedure SetTextStrokeOf(AnObject: TLayoutObject; var Paint: TSkPaint; Factor: Single);
begin
  { the text is drawn larger and then made smaller }
  SetStroke(AnObject, Paint, True, FloatValueForLength(ComputedLength(AnObject.Style.StrokeWidth),
    LengthIn(ViewportOf(AnObject), TSVGLengthMode.kOther)) * Factor, Factor);
end;

function ReferenceBoxOf(AnObject: TLayoutObject): TRectF;
begin
  { letters and inlines have a fill that goes over all of the text }
  while (AnObject.SVG.Kind in [TSVGKind.kInline, TSVGKind.kInlineText]) and (AnObject.Parent.SVG <> nil) do
    AnObject := AnObject.Parent;
  Result := AnObject.SVG.ObjectBox;
end;

{ quickly, and perhaps larger than it is }
function RoughStrokeBox(AnObject: TLayoutObject; const Box: TRectF): TRectF;
const
  kRoot2 = 1.41421356237309504880;
var
  Style: TComputedStyle;
  Delta: Single;
  IsSquare: Boolean;
begin
  Result := Box;
  { without a line it is as large as the shape }
  Delta := AnObject.SVG.StrokeWidth;
  if Delta <= 0 then
    Exit;
  Style := AnObject.Style;
  { half of it is outside }
  Delta := Delta / 2;
  { square ends and sharp corners stand out further than half of the line }
  IsSquare := Style.StrokeLinecap = Kw.kSquare;
  if (AnObject.SVG.Geometry = TSVGGeometry.kPath) and (Style.StrokeLinejoin = Kw.kMiter) then
    if (Style.StrokeMiterlimit < kRoot2) and IsSquare then
      Delta := Delta * kRoot2
    else
      Delta := Delta * Max(Style.StrokeMiterlimit, Single(1))
  else if (AnObject.SVG.Geometry in [TSVGGeometry.kPath, TSVGGeometry.kLine]) and IsSquare then
    Delta := Delta * kRoot2;
  Result.Outset(Delta);
end;

function StrokeBoxOf(AnObject: TLayoutObject): TRectF;
const
  kPrecision: Single = 0.3;
var
  Child: TLayoutObject;
  Paint: TSkPaint;
  Stroke: TSkStrokeRec;
  Builder: TSkPathBuilder;
begin
  { for a tspan the box of the whole text counts }
  if AnObject.SVG.Kind = TSVGKind.kInline then
    Exit(StrokeBoxOf(TLayoutObject(SVGTextRootOf(AnObject))));
  Result := AnObject.SVG.ObjectBox;
  { a container has no line of its own, but its children do }
  if AnObject.SVG.IsContainer then
  begin
    Result := TRectF.Create(0, 0, 0, 0);
    Child := AnObject.FirstChild;
    while Child <> nil do
    begin
      { only children that can be seen }
      if (Child.SVG <> nil) and Child.SVG.HasBox then
        Result.Union(Child.SVG.ToParent.MapRect(StrokeBoxOf(Child)));
      Child := Child.NextSibling;
    end;
    Exit;
  end;
  if AnObject.SVG.Kind = TSVGKind.kText then
  begin
    { letters: a simple way, that may be too large }
    if Result.IsEmpty then
      Result := TRectF.Create(0, 0, 0, 0)
    else if HasStroke(AnObject.Style) then
      Result.Outset(AnObject.SVG.StrokeWidth);
    Exit;
  end;
  { there is no line to be seen }
  if (AnObject.SVG.Kind <> TSVGKind.kShape) or not HasStroke(AnObject.Style) or not AnObject.SVG.HasBox then
    Exit;
  { for these the quick way is exact }
  if AnObject.SVG.Geometry in [TSVGGeometry.kRectangle, TSVGGeometry.kEllipse, TSVGGeometry.kCircle] then
    Exit(RoughStrokeBox(AnObject, Result));
  { the line itself as a path, so its box is right }
  SetStrokeOf(AnObject, Paint, False);
  Stroke := Paint.StrokeRec(kPrecision);
  if Stroke.ApplyToPath(AnObject.SVG.Path, Builder) then
    Result := UnionRects(Result, ToRectF(Builder.Detach.TightBounds));
end;

{ --- markers --- }

function MarkerFor(Shape: TLayoutObject; const Position: TSVGMarkerPosition): TLayoutObject;
var
  Value: TCSSValue;
begin
  case Position.MarkerType of
    TSVGMarkerType.kStart: Value := Shape.Style.MarkerStart;
    TSVGMarkerType.kEnd: Value := Shape.Style.MarkerEnd;
  else
    Value := Shape.Style.MarkerMid;
  end;
  Result := ResourceOf(Value, Shape, TSVGKind.kMarker);
end;

{ the line as wide as it is said, in the units of the shape }
function StrokeWidthForMarkers(Shape: TLayoutObject): Single;
var
  M: TAffineTransform;
begin
  Result := Shape.SVG.StrokeWidth;
  if not Shape.SVG.HasNonScalingStroke then
    Exit;
  M := Shape.SVG.NonScalingTransform;
  { a shape without any size }
  if not M.IsInvertible then
    Exit(0);
  { the transform is turned back, as the line did not take part in it }
  Result := Result / ClampToFloat(Sqrt((M.XScaleSquared + M.YScaleSquared) / 2));
end;

{ in degrees. What is wrong is 0 }
function ParseAngle(const Text: UnicodeString): Single;
var
  Cursor: TSVGCursor;
  Angle: Single;
begin
  Result := 0;
  { a number and a unit }
  Cursor.Init(Text);
  if not Cursor.ParseNumber(Angle, TSVGWhitespaceMode.kAllowLeading) then
    Exit;
  { 400 of them are a full circle }
  if Cursor.SkipToken('grad') then
    Angle := Angle * Single(360 / 400)
  else if Cursor.SkipToken('rad') then
    Angle := Double(Angle) * (180 / Pi)
  else if Cursor.SkipToken('turn') then
    Angle := Angle * 360
  { without a unit they are degrees }
  else
    Cursor.SkipToken('deg');
  Cursor.SkipSpaces;
  if Cursor.AtEnd then
    Result := Angle;
end;

function MarkerTransformation(Marker: TLayoutObject; const Position: TSVGMarkerPosition; StrokeWidth: Single):
  TAffineTransform;
var
  Element: TElement;
  Orient: UnicodeString;
  Angle: Double;
  Viewport: TSizeF;
  P: TPointF;
begin
  Element := Marker.Element;
  Orient := SVGAttribute(Element, kSVGOrientAttr);
  { the angle that the path has there }
  Angle := Position.Angle;
  if Orient = 'auto-start-reverse' then
  begin
    { at the beginning it points away from the path }
    if Position.MarkerType = TSVGMarkerType.kStart then
      Angle := Angle + 180;
  end
  { or always the same one }
  else if Orient <> 'auto' then
    Angle := ParseAngle(Orient);
  Result := TAffineTransform.Translation(Position.Origin.X, Position.Origin.Y);
  Result.Rotate(Angle);
  { usually a marker is as many times as large as the line is wide }
  if SVGAttribute(Element, kSVGMarkerUnitsAttr) <> 'userSpaceOnUse' then
    Result.Scale(StrokeWidth);
  Viewport := ViewportOf(Marker);
  { refX and refY are the point of the marker that goes on the path }
  P := Marker.SVG.ToParent.MapPoint(TPointF.Create(
    SVGAttributeLength(Marker, Element, SVGAttribute(Element, kSVGRefXAttr), Pixels(0),
      TSVGLengthMode.kWidth, Viewport),
    SVGAttributeLength(Marker, Element, SVGAttribute(Element, kSVGRefYAttr), Pixels(0), TSVGLengthMode.kHeight,
      Viewport)));
  Result.Translate(-P.X, -P.Y);
end;

{ --- layout --- }

procedure LayoutObjectInSVG(AnObject: TLayoutObject); forward;

procedure ReadViewBox(AnObject: TLayoutObject);
var
  Text: UnicodeString;
  Box: TRectF;
  Data: TSVGLayoutData;
begin
  Data := AnObject.SVG;
  { without a view box all lengths are pixels }
  Data.ViewBox := TRectF.Create(0, 0, 0, 0);
  Data.HasEmptyViewBox := False;
  Text := SVGAttribute(AnObject.Element, kSVGViewBoxAttr);
  { an address such as file.svg#svgView(...) may say it }
  if (Data.View <> nil) and Data.View.HasViewBox then
  begin
    Data.ViewBox := Data.View.ViewBox;
    Data.HasEmptyViewBox := Data.ViewBox.IsEmpty;
  end
  else if (Text <> '') and ParseViewBox(Text, Box) then
  begin
    Data.ViewBox := Box;
    Data.HasEmptyViewBox := Box.IsEmpty;
  end
  else if Data.IsInImage then
    { a picture is stretched even if it does not say what of }
    Data.ViewBox := TRectF.Create(0, 0,
      SVGAttributeLength(AnObject, AnObject.Element, SVGAttribute(AnObject.Element, kSVGWidthAttr), PerCent(100),
        TSVGLengthMode.kWidth, Data.Viewport.Size),
      SVGAttributeLength(AnObject, AnObject.Element, SVGAttribute(AnObject.Element, kSVGHeightAttr), PerCent(100),
        TSVGLengthMode.kHeight, Data.Viewport.Size));
end;

{ how what is in the view box goes to the room for it }
function FittedViewBox(AnObject: TLayoutObject; const Viewport: TSizeF): TAffineTransform;
var
  Ratio: TSVGPreserveAspectRatio;
  View: TSVGViewSpec;
  Box: TRectF;
  Style: TComputedStyle;
  M: TTransform;
begin
  View := AnObject.SVG.View;
  if (View <> nil) and View.HasRatio then
    Ratio := View.Ratio
  { without a view box a picture is stretched on both sides }
  else if AnObject.SVG.IsInImage and not ((View <> nil) and View.HasViewBox) and
    not ParseViewBox(SVGAttribute(AnObject.Element, kSVGViewBoxAttr), Box) then
    Ratio.IsNone := True
  else
    Ratio := TSVGPreserveAspectRatio.Parse(SVGAttribute(AnObject.Element, kSVGPreserveAspectRatioAttr));
  Result := ViewBoxToViewTransform(AnObject.SVG.ViewBox, Ratio, Viewport);
  { the address may also have a transform }
  if (View <> nil) and (View.Transform <> nil) then
  begin
    Style := TComputedStyle.Copy(AnObject.Style);
    Style.SetTransform(View.Transform);
    M := TTransform.Translation(0, 0);
    ApplyTransformList(Style, Viewport, M);
    Result := Result * TAffineTransform.From(M);
  end;
end;

{ all children, and then the box around all of them }
procedure LayoutChildren(AnObject: TLayoutObject);
var
  Child: TLayoutObject;
  Data: TSVGLayoutData;
begin
  Data := AnObject.SVG;
  Data.HasBox := False;
  Data.ObjectBox := TRectF.Create(0, 0, 0, 0);
  Data.DecoratedBox := Data.ObjectBox;
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    LayoutObjectInSVG(Child);
    if (Child.SVG <> nil) and Child.SVG.HasBox then
    begin
      { a box without a size counts too, as a line is one }
      if Data.HasBox then
        Data.ObjectBox.UnionEvenIfEmpty(Child.SVG.ToParent.MapRect(Child.SVG.ObjectBox))
      else
        Data.ObjectBox := Child.SVG.ToParent.MapRect(Child.SVG.ObjectBox);
      Data.HasBox := True;
      Data.DecoratedBox.Union(Child.SVG.ToParent.MapRect(Child.SVG.DecoratedBox));
    end;
    Child := Child.NextSibling;
  end;
end;

procedure LayoutContainer(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Element: TElement;
  Viewport: TSizeF;

  { a side as an attribute says it }
  function Side(Attr: TSVGAttr; Default: TCSSPrimitiveValue; Mode: TSVGLengthMode): Single;
  var
    Owner: TElement;
  begin
    Owner := Element;
    { a use says how large what it stands for is }
    if (Data.UseElement <> nil) and (Attr in [kSVGWidthAttr, kSVGHeightAttr])
      and Data.UseElement.HasAttribute(TQualifiedName(Attr)) then
      Owner := Data.UseElement;
    Result := SVGAttributeLength(AnObject, Element, SVGAttribute(Owner, Attr), Default, Mode, Viewport);
  end;

  procedure TakeTransform;
  var
    Offset: TPointF;
  begin
    Data.LocalTransform := TransformOfStyle(AnObject);
    { x and y of a use move what it stands for }
    if Element.TagQName.Impl.SVGTag = kSVGUseTag then
    begin
      Offset := PairOf(AnObject.Style.X, AnObject.Style.Y, AnObject.Style, Viewport);
      Data.LocalTransform.Translate(Offset.X, Offset.Y);
    end;
    Data.ToParent := Data.LocalTransform;
    { then comes the place of the svg in it and its view box }
    if Data.Kind = TSVGKind.kViewportContainer then
      Data.ToParent := Data.LocalTransform * (TAffineTransform.Translation(Data.Viewport.X, Data.Viewport.Y)
        * FittedViewBox(AnObject, Data.Viewport.Size));
  end;

begin
  Data := AnObject.SVG;
  Element := AnObject.Element;
  Viewport := ViewportOf(AnObject);
  { an svg in an svg }
  if Data.Kind = TSVGKind.kViewportContainer then
  begin
    ReadViewBox(AnObject);
    Data.Viewport := TRectF.Create(Side(kSVGXAttr, Pixels(0), TSVGLengthMode.kWidth),
      Side(kSVGYAttr, Pixels(0), TSVGLengthMode.kHeight), Side(kSVGWidthAttr, PerCent(100), TSVGLengthMode.kWidth),
      Side(kSVGHeightAttr, PerCent(100), TSVGLengthMode.kHeight));
  end
  { a marker has a room of its own, usually of 3 by 3 }
  else if Data.Kind = TSVGKind.kMarker then
  begin
    ReadViewBox(AnObject);
    Data.Viewport := TRectF.Create(0, 0, Side(kSVGMarkerWidthAttr, Pixels(3), TSVGLengthMode.kWidth),
      Side(kSVGMarkerHeightAttr, Pixels(3), TSVGLengthMode.kHeight));
  end;
  { something in it may ask for this }
  Data.ToParent := TAffineTransform.Identity;
  if not Data.IsHidden then
    TakeTransform
  else if Data.Kind = TSVGKind.kMarker then
    Data.ToParent := FittedViewBox(AnObject, Data.Viewport.Size);
  { now children can ask for the size of this one }
  LayoutChildren(AnObject);
  if Data.IsHidden then
  begin
    { it has a box for those that ask for it, but not for its parent }
    Data.HasBox := False;
    if Data.Kind in [TSVGKind.kClipper, TSVGKind.kPattern, TSVGKind.kGradient] then
      Data.LocalTransform := TransformOfStyle(AnObject);
    Exit;
  end;
  { now its box is known, which it may be relative to }
  TakeTransform;
end;

{ a polygon as a path }
function SegmentsOfPoints(const Points: TPointFs; IsClosed: Boolean): TSVGPathSegments;
var
  I: LongInt;
begin
  { one more to go back to the beginning }
  SetLength(Result, Length(Points) + Ord(IsClosed and (Points <> nil)));
  for I := 0 to High(Result) do
  begin
    Result[I] := Default(TSVGPathSegment);
    if I = Length(Points) then
      Result[I].Command := TSVGPathSegType.kClosePath
    else
    begin
      Result[I].TargetPoint := Points[I];
      if I = 0 then
        Result[I].Command := TSVGPathSegType.kMoveToAbs
      else
        Result[I].Command := TSVGPathSegType.kLineToAbs;
    end;
  end;
end;

procedure MakeRectangle(AnObject: TLayoutObject; const Viewport: TSizeF);
var
  Data: TSVGLayoutData;
  Style: TComputedStyle;
  Origin, Size, Radii: TPointF;
  Builder: TSkPathBuilder;
begin
  { for x, y, width and height as CSS has them }
  Data := AnObject.SVG;
  Style := AnObject.Style;
  Origin := PairOf(Style.X, Style.Y, Style, Viewport);
  Size := PairOf(Style.Width, Style.Height, Style, Viewport);
  Data.ObjectBox := TRectF.Create(Origin.X, Origin.Y, Size.X, Size.Y);
  { without a size it is not drawn, but it has a box }
  if Data.ObjectBox.IsEmpty then
  begin
    Data.ObjectBox := TRectF.Create(Origin.X, Origin.Y, Max(Size.X, Single(0)), Max(Size.Y, Single(0)));
    Exit;
  end;
  Data.Geometry := TSVGGeometry.kRectangle;
  Radii := PairOf(Style.Rx, Style.Ry, Style, Viewport);
  if (Radii.X > 0) or (Radii.Y > 0) then
    Data.Geometry := TSVGGeometry.kRoundedRectangle;
  { if one is not there it is as the other }
  if Style.Rx.IsAuto or (Radii.X < 0) then
    Radii.X := Max(Single(0), Radii.Y);
  if Style.Ry.IsAuto or (Radii.Y < 0) then
    Radii.Y := Radii.X;
  { a corner is never rounder than half of the side }
  if (Radii.X > 0) or (Radii.Y > 0) then
    Builder.AddRRect(TSkRRect.MakeRectXY(ToSkRect(Data.ObjectBox), Min(Radii.X, Size.X / 2), Min(Radii.Y, Size.Y / 2)),
      kSkPathCW, 0)
  else
    Builder.AddRect(ToSkRect(Data.ObjectBox));
  Data.Path := Builder.Detach;
end;

procedure MakeEllipse(AnObject: TLayoutObject; const Viewport: TSizeF; IsCircle: Boolean);
var
  Data: TSVGLayoutData;
  Style: TComputedStyle;
  Center, Radii: TPointF;
begin
  Data := AnObject.SVG;
  Style := AnObject.Style;
  Center := PairOf(Style.Cx, Style.Cy, Style, Viewport);
  if IsCircle then
  begin
    { a percentage for r is of the diagonal }
    Radii.X := SVGLengthOf(Style.R, Style, LengthIn(Viewport, TSVGLengthMode.kOther));
    Radii.Y := Radii.X;
  end
  else
  begin
    Radii := PairOf(Style.Rx, Style.Ry, Style, Viewport);
    { auto: as the other radius }
    if Style.Rx.IsAuto or (Radii.X < 0) then
      Radii.X := Radii.Y
    else if Style.Ry.IsAuto or (Radii.Y < 0) then
      Radii.Y := Radii.X;
  end;
  Radii.X := Max(Radii.X, Single(0));
  Radii.Y := Max(Radii.Y, Single(0));
  Data.ObjectBox := TRectF.Create(Center.X - Radii.X, Center.Y - Radii.Y, Radii.X * 2, Radii.Y * 2);
  { nothing to be seen }
  if (Radii.X = 0) or (Radii.Y = 0) then
    Exit;
  if Radii.X = Radii.Y then
    Data.Geometry := TSVGGeometry.kCircle
  else
    Data.Geometry := TSVGGeometry.kEllipse;
  Data.Path := TSkPath.MakeOval(TSkRect.MakeLTRB(Center.X - Radii.X, Center.Y - Radii.Y, Center.X + Radii.X,
    Center.Y + Radii.Y));
end;

function PathLength(const Path: TSkPath): Single;
var
  Measure: TSkPathMeasure;
begin
  Result := 0;
  { all lines of the path one after the other }
  Measure.Init(Path, False);
  repeat
    Result := Result + Measure.Length;
  until not Measure.NextContour;
end;

procedure MakeShape(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Element: TElement;
  Viewport: TSizeF;
  Segments: TSVGPathSegments;
  Points: TPointFs;
  Text: UnicodeString;
  Cursor: TSVGCursor;
  Wanted, Whole: Single;
  A, B: TSkPoint;

  { an attribute without which it is 0 }
  function Side(Attr: TSVGAttr; Mode: TSVGLengthMode): Single;
  begin
    Result := SVGAttributeLength(AnObject, Element, SVGAttribute(Element, Attr), Pixels(0), Mode, Viewport);
  end;

begin
  Data := AnObject.SVG;
  Element := AnObject.Element;
  { as if there were nothing, until it is known better }
  Data.Geometry := TSVGGeometry.kEmpty;
  Data.Path := Default(TSkPath);
  Data.Markers := nil;
  Viewport := ViewportOf(AnObject);
  Segments := nil;
  { each kind has attributes of its own }
  case Element.TagQName.Impl.SVGTag of
    kSVGRectTag:
      MakeRectangle(AnObject, Viewport);
    kSVGCircleTag:
      MakeEllipse(AnObject, Viewport, True);
    kSVGEllipseTag:
      MakeEllipse(AnObject, Viewport, False);
    kSVGLineTag:
      begin
        SetLength(Points, 2);
        Points[0] := TPointF.Create(Side(kSVGX1Attr, TSVGLengthMode.kWidth), Side(kSVGY1Attr, TSVGLengthMode.kHeight));
        Points[1] := TPointF.Create(Side(kSVGX2Attr, TSVGLengthMode.kWidth), Side(kSVGY2Attr, TSVGLengthMode.kHeight));
        Segments := SegmentsOfPoints(Points, False);
      end;
    kSVGPolygonTag, kSVGPolylineTag:
      begin
        { something wrong in the list means that there is nothing }
        if not ParseSVGPoints(SVGAttribute(Element, kSVGPointsAttr), Points) then
          Points := nil;
        Segments := SegmentsOfPoints(Points, Element.TagQName.Impl.SVGTag = kSVGPolygonTag);
      end;
  else
    Segments := SegmentsOf(Element);
  end;
  { lines, polygons and paths }
  if Segments <> nil then
  begin
    Data.Path := BuildPath(Segments);
    if Data.Path.IsEmpty then
      Data.Geometry := TSVGGeometry.kEmpty
    { a line is drawn in a quicker way }
    else if Data.Path.IsLine(A, B) then
      Data.Geometry := TSVGGeometry.kLine
    else
      Data.Geometry := TSVGGeometry.kPath;
    Data.ObjectBox := ToRectF(Data.Path.TightBounds);
    if HasMarkers(AnObject) then
      Data.Markers := MarkerPositionsOf(Segments);
  end
  else if not (Element.TagQName.Impl.SVGTag in [kSVGRectTag, kSVGCircleTag, kSVGEllipseTag]) then
    Data.ObjectBox := TRectF.Create(0, 0, 0, 0);
  { percentages are possible here too }
  Data.StrokeWidth := FloatValueForLength(ComputedLength(AnObject.Style.StrokeWidth),
    LengthIn(Viewport, TSVGLengthMode.kOther));
  { so many units is all of the line said to be long }
  Data.DashScale := 1;
  Text := SVGAttribute(Element, kSVGPathLengthAttr);
  { only dashes need to know it }
  if (Text = '') or not (AnObject.Style.StrokeDasharray is TCSSValueList) then
    Exit;
  Cursor.Init(Text);
  { what cannot be read counts as 0 }
  if not Cursor.ParseNumber(Wanted) or not Cursor.AtEnd then
    Wanted := 0;
  if Wanted < 0 then
    Exit;
  { dashes are stretched so that they fit }
  Whole := PathLength(Data.Path);
  if Whole = 0 then
    Data.DashScale := 0
  else if Wanted = 0 then
    Data.DashScale := kMaxFloat
  else
    Data.DashScale := ClampToFloat(Whole / Wanted);
end;

{ where the drawn marker is, seen from the shape }
function MarkerBox(Marker: TLayoutObject; const M: TAffineTransform): TRectF;
begin
  Result := M.MapRect(Marker.SVG.ToParent.MapRect(Marker.SVG.DecoratedBox));
end;

procedure LayoutShape(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Marker: TLayoutObject;
  Zoom, Width: Single;
  Outer: TRectF;
  I: LongInt;
begin
  Data := AnObject.SVG;
  MakeShape(AnObject);
  { an empty path has no box }
  Data.HasBox := Data.Geometry <> TSVGGeometry.kEmpty;
  Data.LocalTransform := TransformOfStyle(AnObject);
  Data.ToParent := Data.LocalTransform;
  Data.HasNonScalingStroke := HasStroke(AnObject.Style) and (AnObject.Style.VectorEffect = Kw.kNonScalingStroke);
  Data.DecoratedBox := Data.ObjectBox;
  if not Data.HasBox then
    Exit;
  { the line keeps its width, however large the shape becomes }
  if Data.HasNonScalingStroke then
  begin
    Zoom := AnObject.Style.EffectiveZoom;
    Data.NonScalingTransform := TAffineTransform.Scaling(Single(1 / Zoom), Single(1 / Zoom))
      * TransformToRoot(AnObject);
    { so the line is made on the page, and not in the shape }
    Data.NonScalingPath := Data.Path.Transform(Data.NonScalingTransform.ToSkMatrix);
    if Data.NonScalingTransform.IsInvertible then
    begin
      Outer := RoughStrokeBox(AnObject, ToRectF(Data.NonScalingPath.Bounds));
      { back to the shape, for its box }
      Data.DecoratedBox.Union(Data.NonScalingTransform.Inverse.MapRect(Outer));
    end;
  end
  else if HasStroke(AnObject.Style) then
    Data.DecoratedBox := RoughStrokeBox(AnObject, Data.ObjectBox);
  { at each place of a marker its own box comes on top }
  Width := StrokeWidthForMarkers(AnObject);
  for I := 0 to High(Data.Markers) do
  begin
    Marker := MarkerFor(AnObject, Data.Markers[I]);
    if Marker = nil then
      Continue;
    { it may stand after the shape in the page }
    LayoutObjectInSVG(Marker);
    Data.DecoratedBox.Union(MarkerBox(Marker, MarkerTransformation(Marker, Data.Markers[I], Width)));
  end;
end;

{ width or height, when the other is known }
function SideForRatio(Known, RatioOfKnown, RatioOfOther: Single): Single;
begin
  Result := Single(Known * RatioOfOther) / RatioOfKnown;
end;

function ImageSizeOf(AnObject: TLayoutObject; const Size: TPointF): TSizeF;
const
  kDefaultWidth = 300;
  kDefaultHeight = 150;
var
  Style: TComputedStyle;
  Image: TImageResource;
  Natural: TNaturalSizing;
  Whole: TSizeF;
  AutoWidth, AutoHeight, HasRatio: Boolean;
begin
  Style := AnObject.Style;
  Result := TSizeF.Create(Size.X, Size.Y);
  AutoWidth := (Size.X < 0) or Style.Width.IsAuto;
  AutoHeight := (Size.Y < 0) or Style.Height.IsAuto;
  { both are known, so the picture does not matter }
  if not AutoWidth and not AutoHeight then
    Exit;
  Image := AnObject.SVG.Image;
  { it is not there yet }
  if (Image = nil) or Image.IsBroken then
    Exit;
  { what the picture itself says about its size }
  Natural := Image.Sizing;
  HasRatio := (Natural.RatioWidth > 0) and (Natural.RatioHeight > 0);
  { the size that all things without one have in CSS }
  Whole := TSizeF.Create(kDefaultWidth, kDefaultHeight);
  if Natural.HasWidth and Natural.HasHeight then
    Whole := TSizeF.Create(Natural.Width, Natural.Height)
  else if Natural.HasWidth then
  begin
    Whole.Width := Natural.Width;
    if HasRatio then
      Whole.Height := SideForRatio(Natural.Width, Natural.RatioWidth, Natural.RatioHeight);
  end
  else if Natural.HasHeight then
  begin
    Whole.Height := Natural.Height;
    if HasRatio then
      Whole.Width := SideForRatio(Natural.Height, Natural.RatioHeight, Natural.RatioWidth);
  end
  else if HasRatio then
  begin
    { as large as fits }
    Whole.Height := SideForRatio(kDefaultWidth, Natural.RatioWidth, Natural.RatioHeight);
    if Whole.Height > kDefaultHeight then
      Whole := TSizeF.Create(SideForRatio(kDefaultHeight, Natural.RatioHeight, Natural.RatioWidth), kDefaultHeight);
  end;
  { both sides from the picture }
  if AutoWidth and AutoHeight then
    Exit(Whole);
  { or one of them after the other }
  if AutoHeight then
    if HasRatio then
      Result.Height := SideForRatio(Size.X, Natural.RatioWidth, Natural.RatioHeight)
    else
      Result.Height := Whole.Height
  else if HasRatio then
    Result.Width := SideForRatio(Size.Y, Natural.RatioHeight, Natural.RatioWidth)
  else
    Result.Width := Whole.Width;
end;

procedure LayoutImage(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Style: TComputedStyle;
  Viewport: TSizeF;
begin
  Data := AnObject.SVG;
  Style := AnObject.Style;
  Viewport := ViewportOf(AnObject);
  { the picture fills this box, by preserveAspectRatio }
  Data.ObjectBox := TRectF.Create(PairOf(Style.X, Style.Y, Style, Viewport),
    ImageSizeOf(AnObject, PairOf(Style.Width, Style.Height, Style, Viewport)));
  Data.DecoratedBox := Data.ObjectBox;
  Data.HasBox := not Data.ObjectBox.IsEmpty;
  Data.LocalTransform := TransformOfStyle(AnObject);
  Data.ToParent := Data.LocalTransform;
end;

{ --- boxes of HTML --- }

function FindSVGIn(Fragment: TPhysicalBoxFragment): Boolean; forward;

procedure LayoutForeignObject(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Style: TComputedStyle;
  Viewport: TSizeF;
  Size: TPointF;
  Zoom: Single;
  Space: TConstraintSpace;
  Available: TLogicalSize;
  Fragment: TPhysicalBoxFragment;
begin
  { HTML in an svg: it is laid out like a page of that size }
  Data := AnObject.SVG;
  Style := AnObject.Style;
  Viewport := ViewportOf(AnObject);
  Size := PairOf(Style.Width, Style.Height, Style, Viewport);
  Data.Viewport := TRectF.Create(PairOf(Style.X, Style.Y, Style, Viewport), TSizeF.Create(Size.X, Size.Y));
  { layout of boxes has the zoom in it }
  Zoom := Style.EffectiveZoom;
  Available := ToLogicalSize(TPhysicalSize.Create(LayoutUnit(Data.Viewport.Width * Zoom),
    LayoutUnit(Data.Viewport.Height * Zoom)), Style.GetWritingMode);
  { it is a new formatting context with a fixed size }
  Space := TConstraintSpace.Create(Style.GetWritingMode, Style.GetWritingDirection, True);
  Space.SetAvailableSize(Available);
  Space.SetPercentageSize(Available);
  Space.SetIsFixedInlineSize(True);
  Space.SetIsFixedBlockSize(True);
  { all that is in it }
  Fragment := LayoutBlockNode(TLayoutBox(AnObject), Space).Box;
  Data.Content := Fragment;
  Data.Location := TPhysicalOffset.Create(TLayoutUnit.FromFloatFloor(Data.Viewport.X * Zoom),
    TLayoutUnit.FromFloatFloor(Data.Viewport.Y * Zoom));
  Data.ObjectBox := Data.Viewport;
  Data.HasBox := not Data.Viewport.IsEmpty;
  Data.LocalTransform := TransformOfStyle(AnObject);
  Data.ToParent := Data.LocalTransform;
  { back to the units of the svg }
  Data.ToParent.Scale(Single(1 / Zoom));
  Data.DecoratedBox := TRectF.Create(Data.Location.Left.ToFloat, Data.Location.Top.ToFloat,
    Fragment.Size.Width.ToFloat, Fragment.Size.Height.ToFloat);
  { its parent takes it for one with zoom }
  Data.ObjectBox.Scale(Zoom);
  { there may be another svg in it }
  FindSVGIn(Fragment);
end;

{ --- letters --- }

function ScreenScalingFactor(AnObject: TLayoutObject): Single;
var
  M: TAffineTransform;
  Style: TComputedStyle;
  Above: TTransform;
begin
  { first to the outermost svg }
  M := TransformToRoot(AnObject);
  while (AnObject <> nil) and ((AnObject.SVG = nil) or (AnObject.SVG.Kind <> TSVGKind.kRoot)) do
    AnObject := AnObject.Parent;
  { then through all boxes that it is in }
  while AnObject <> nil do
  begin
    Style := AnObject.Style;
    if Style.HasTransform and AnObject.IsBox then
    begin
      { only how large it becomes matters, not where it is }
      Above := TTransform.Translation(0, 0);
      ApplyRotate(Style, Above);
      ApplyScale(Style, Above);
      ApplyTransformList(Style, TSizeF.Create(0, 0), Above);
      M := TAffineTransform.From(Above) * M;
    end;
    AnObject := AnObject.Parent;
  end;
  Result := ClampToFloat(Sqrt((M.XScaleSquared + M.YScaleSquared) / 2));
  { a scale of nothing would make letters without any size }
  if Result = 0 then
    Result := 1;
end;

{ it is shaped as large as it is seen, for large letters are not just larger ones of the same shape }
procedure ScaleFont(AnObject: TLayoutObject; Factor: Single);
const
  kMaximumAllowedFontSize = 10000;
var
  Style: TComputedStyle;
  Description: TFontDescription;
  Size, Adjusted, Zoom: Single;
begin
  Style := AnObject.Style;
  { the page wants the exact shape of letters }
  if Style.Font.Description.TextRendering = kGeometricPrecision then
    Factor := 1;
  AnObject.SVG.ScalingFactor := Factor;
  Description := Style.Font.Description^;
  Size := 0;
  { a font without size stays so }
  if Description.SpecifiedSize >= Single(1.1920929e-7) then
    Size := Min(Single(kMaximumAllowedFontSize), Single(Description.SpecifiedSize * Factor));
  { nothing changes: the same font can be used }
  if Size = Description.ComputedSize then
  begin
    AnObject.SVG.ScaledFont := Style.Font;
    Exit;
  end;
  Zoom := Style.EffectiveZoom;
  { what is between letters grows with them }
  Description.LetterSpacingLength := TLength.FromPixels(Single(Description.LetterSpacing * Factor) / Zoom);
  Description.WordSpacingLength := TLength.FromPixels(Single(Description.WordSpacing * Factor) / Zoom);
  Description.ComputedSize := Size;
  { font-size-adjust has to be counted again }
  if Description.HasSizeAdjust and
    MetricsMultiplierAdjustedFontSize(Style.Font.PrimaryFont, Description, Adjusted) then
    Description.AdjustedSize := Adjusted;
  AnObject.SVG.ScaledFont := TFont.Create(Description, Style.Font.Selector);
end;

function VisualBoxOfText(AnObject: TLayoutObject; const Box: TRectF): TRectF;
var
  Shadows: TShadows;
  Around: TOutsetsF;
  I: LongInt;
begin
  Result := Box;
  { letters without a size have no line either }
  if Box.IsEmpty then
    Exit(TRectF.Create(0, 0, 0, 0));
  if HasStroke(AnObject.Style) then
    Result.Outset(FloatValueForLength(ComputedLength(AnObject.Style.StrokeWidth),
      LengthIn(ViewportOf(AnObject), TSVGLengthMode.kOther)));
  Shadows := ShadowsOf(AnObject.Style.TextShadow, AnObject.Style);
  if Shadows = nil then
    Exit;
  { the furthest that any shadow goes on each side }
  Around := TOutsetsF.Create(0);
  for I := 0 to High(Shadows) do
    Around.SetToMax(Shadows[I].Outsets);
  Result.Outset(Around);
end;

procedure LayoutText(AnObject: TLayoutObject);
var
  Data: TSVGLayoutData;
  Style: TComputedStyle;
  Space: TConstraintSpace;
  Fragment: TPhysicalBoxFragment;
  Child: TLayoutObject;
  Item: TFragmentItem;
  Factor: Single;
  Box: TRectF;

  { the inlines around it }
  procedure UniteWithParents(Text: TLayoutObject; const Box: TRectF);
  begin
    Text := Text.Parent;
    { up to the text itself }
    while (Text <> nil) and (Text <> AnObject) do
    begin
      if Text.SVG <> nil then
      begin
        Text.SVG.HasBox := True;
        Text.SVG.ObjectBox.Union(Box);
      end;
      Text := Text.Parent;
    end;
  end;

begin
  Data := AnObject.SVG;
  Style := AnObject.Style;
  { once without its box, since the size of letters needs it }
  Data.LocalTransform := TransformOfStyle(AnObject);
  Data.ToParent := Data.LocalTransform;
  Factor := ScreenScalingFactor(AnObject);
  { all inlines and texts get larger fonts }
  ScaleFont(AnObject, Factor);
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    ScaleFont(Child, Factor);
    Child.SVG.HasBox := False;
    Child.SVG.ObjectBox := TRectF.Create(0, 0, 0, 0);
    Child := Child.NextInPreOrder(AnObject);
  end;
  { what was found out for letters of another size }
  TLayoutBlockFlow(AnObject).InlineData := nil;
  TLayoutBox(AnObject).LayoutData := nil;
  { the line can be as long as it wants }
  Space := TConstraintSpace.Create(Style.GetWritingMode, Style.GetWritingDirection, True);
  Space.SetAvailableSize(Default(TLogicalSize));
  Fragment := LayoutBlockNode(TLayoutBox(AnObject), Space).Box;
  Data.Content := Fragment;
  Data.ObjectBox := TRectF.Create(0, 0, 0, 0);
  Data.HasBox := Fragment.Items <> nil;
  if Data.HasBox then
    { now the letters have places, so the box can be put together }
    for Item in Fragment.Items.Items do
      if Item.SVG <> nil then
      begin
        Box := ObjectBoxOfSVGText(Item);
        Data.ObjectBox.Union(Box);
        UniteWithParents(Item.LayoutObject, Box);
      end;
  { the width of the line, for its own box }
  Data.StrokeWidth := FloatValueForLength(ComputedLength(Style.StrokeWidth),
    LengthIn(ViewportOf(AnObject), TSVGLengthMode.kOther));
  Data.DecoratedBox := VisualBoxOfText(AnObject, Data.ObjectBox);
  { the inlines have a box too }
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if (Child.SVG <> nil) and (Child.SVG.Kind = TSVGKind.kInline) then
      Child.SVG.DecoratedBox := VisualBoxOfText(Child, Child.SVG.ObjectBox);
    Child := Child.NextInPreOrder(AnObject);
  end;
  { now its box is known, which it may be relative to }
  Data.LocalTransform := TransformOfStyle(AnObject);
  Data.ToParent := Data.LocalTransform;
end;

procedure LayoutObjectInSVG(AnObject: TLayoutObject);
begin
  { done already, or it asks for itself }
  if (AnObject.SVG = nil) or AnObject.SVG.IsLaidOut or AnObject.SVG.IsInLayout then
    Exit;
  AnObject.SVG.IsInLayout := True;
  { each kind has a way of its own }
  case AnObject.SVG.Kind of
    TSVGKind.kShape: LayoutShape(AnObject);
    TSVGKind.kImage: LayoutImage(AnObject);
    TSVGKind.kForeignObject: LayoutForeignObject(AnObject);
    TSVGKind.kText: LayoutText(AnObject);
  else
    LayoutContainer(AnObject);
  end;
  AnObject.SVG.IsInLayout := False;
  AnObject.SVG.IsLaidOut := True;
end;

procedure MarkForLayout(AnObject: TLayoutObject);
var
  Child: TLayoutObject;
begin
  { all in it must be laid out again }
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if Child.SVG <> nil then
    begin
      Child.SVG.IsLaidOut := False;
      { these mark their own content, when they are laid out }
      if not (Child.SVG.Kind in [TSVGKind.kForeignObject, TSVGKind.kText]) then
        MarkForLayout(Child);
    end;
    Child := Child.NextSibling;
  end;
end;

procedure LayoutSVGRoot(Root: TLayoutObject; const Content: TPhysicalRect);
var
  Data: TSVGLayoutData;
  Zoom: Single;
begin
  Data := Root.SVG;
  Zoom := Root.Style.EffectiveZoom;
  { the svg counts without zoom }
  Data.Viewport := TRectF.Create(0, 0, Content.Width.ToFloat / Zoom, Content.Height.ToFloat / Zoom);
  ReadViewBox(Root);
  Data.ToParent := FittedViewBox(Root, Data.Viewport.Size);
  { to the content box, with the zoom }
  Data.ToParent.PostConcat(TAffineTransform.Create(Zoom, 0, 0, Zoom, Content.Left.ToFloat, Content.Top.ToFloat));
  Data.LocalTransform := Data.ToParent;
  MarkForLayout(Root);
  LayoutChildren(Root);
end;

{ is there something in it that depends on how large it is on the screen? }
function DependsOnScale(AnObject: TLayoutObject): Boolean;
var
  Child: TLayoutObject;
begin
  if (AnObject.SVG = nil) or AnObject.SVG.IsText or AnObject.SVG.HasNonScalingStroke or
    (AnObject.SVG.Kind = TSVGKind.kForeignObject) then
    Exit(True);
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if DependsOnScale(Child) then
      Exit(True);
    Child := Child.NextSibling;
  end;
  Result := False;
end;

function CanLayoutAlone(AnObject: TLayoutObject): Boolean;
var
  Above: TLayoutObject;
begin
  Result := False;
  if (AnObject = nil) or (AnObject.SVG = nil) or not AnObject.SVG.IsLaidOut or DependsOnScale(AnObject) or
    (AnObject.SVG.Markers <> nil) then
    Exit;
  { up to the outermost svg there must be nothing that others ask for, such as a pattern }
  Above := AnObject;
  while (Above <> nil) and not (Above is TLayoutSVGRoot) do
  begin
    if (Above.SVG = nil) or Above.SVG.IsHidden or Above.SVG.IsText then
      Exit;
    Above := Above.Parent;
  end;
  { what sticks out of it may make the page longer, but not a picture }
  Result := (Above <> nil) and (Above.SVG <> nil) and (Above.SVG.IsInImage or CutsOffOverflow(Above.Style));
end;

procedure LayoutAlone(AnObject: TLayoutObject);
begin
  { all others in it are laid out and stay as they are }
  while not (AnObject is TLayoutSVGRoot) do
  begin
    AnObject.SVG.IsLaidOut := False;
    LayoutObjectInSVG(AnObject);
    AnObject := AnObject.Parent;
  end;
  LayoutChildren(AnObject);
end;

{ Does nothing in it depend on anything but itself? Texts depend on how large they are on the screen, markers may be in
  another svg, and a picture may have come in the meantime. }
function StaysAsItIs(AnObject: TLayoutObject): Boolean;
var
  Child: TLayoutObject;
begin
  if (AnObject.SVG = nil) or AnObject.SVG.IsText or AnObject.SVG.HasNonScalingStroke or (AnObject.SVG.Markers <> nil) or
    (AnObject.SVG.Kind in [TSVGKind.kForeignObject, TSVGKind.kImage]) then
    Exit(False);
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if not StaysAsItIs(Child) then
      Exit(False);
    Child := Child.NextSibling;
  end;
  Result := True;
end;

{ True if there is one }
function LayoutIfSVG(Fragment: TPhysicalFragment): Boolean;
var
  Box: TPhysicalBoxFragment;
  Content: TPhysicalRect;
begin
  if (Fragment = nil) or not Fragment.IsBox then
    Exit(False);
  Box := TPhysicalBoxFragment(Fragment);
  { only the outermost svg is a box of the page }
  if (Box.LayoutObject is TLayoutSVGRoot) and (Box.LayoutObject.SVG <> nil) then
  begin
    Result := True;
    { If anything in it had changed, it would have another box now, as the box tree keeps only what is the same. }
    if Box.LayoutObject.SVG.LaidOutFor = Box then
      Exit;
    { borders and paddings do not belong to the picture }
    Content := TPhysicalRect.Create(Default(TPhysicalOffset), Box.Size);
    Content.Contract(Box.Border + Box.Padding);
    LayoutSVGRoot(Box.LayoutObject, Content);
    Box.LayoutObject.SVG.LaidOutFor := nil;
    if StaysAsItIs(Box.LayoutObject) then
      Box.LayoutObject.SVG.LaidOutFor := Box;
  end
  else
    { any other box may have one in it }
    Result := FindSVGIn(Box);
end;

{ True if there is one. A box that has none is not searched again: it never gets other children. }
function FindSVGIn(Fragment: TPhysicalBoxFragment): Boolean;
var
  I: LongInt;
begin
  if Fragment.HasNoSVG then
    Exit(False);
  Result := False;
  { boxes that are beside each other }
  for I := 0 to High(Fragment.Children) do
    if LayoutIfSVG(Fragment.Children[I].Fragment) then
      Result := True;
  { and those that are in lines }
  if Fragment.Items <> nil then
    for I := 0 to High(Fragment.Items.Items) do
      if LayoutIfSVG(Fragment.Items.Items[I].Box) then
        Result := True;
  Fragment.HasNoSVG := not Result;
end;

procedure LayoutAllSVG(Page: TPhysicalBoxFragment);
begin
  FindSVGIn(Page);
end;

end.
