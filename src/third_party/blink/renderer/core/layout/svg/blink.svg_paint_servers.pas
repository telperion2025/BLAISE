{ blink.svg_paint_servers - what gradients and patterns in an svg say, with what they take from others, and where they
  are for a shape. After Chromium 150's third_party/blink/renderer/core/svg/svg_{gradient,linear_gradient,
  radial_gradient,pattern}_element.cc and core/layout/svg/layout_svg_resource_{container,gradient,linear_gradient,
  radial_gradient,pattern}.cc. Copyright (C) 2006 Nikolas Zimmermann, Copyright (C) 2008 Eric Seidel, Copyright (C)
  2008 Dirk Schulze, Copyright (C) Research In Motion Limited 2009-2010 and others; Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - Nothing is kept: each is read again for each shape. }
unit blink.svg_paint_servers;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  gfx.geometry, blink.affine_transform, blink.css_primitive_value, blink.dom, blink.gradient, blink.layout_object,
  blink.qualified_name, blink.computed_style;

type
  { one tile of a pattern }
  TSVGPatternTile = record
    { what is drawn in it is in this one }
    Content: TLayoutObject;
    Size: TSizeF;
    { from what is drawn to the tile }
    ContentTransform: TAffineTransform;
    { from the tile to the shape }
    Transform: TAffineTransform;
  end;

{ a rectangle that a mask or a pattern names with x, y, width and height. OfBox: they are parts of Box }
function SVGRectangleOf(AnObject: TLayoutObject; OfBox: Boolean; const Box: TRectF;
  X, Y, Width, Height: TCSSPrimitiveValue): TRectF;
{ the same for something that may not be laid out }
function SVGRectangleIn(View: TLayoutView; Style: TComputedStyle; OfBox: Boolean; const Box: TRectF;
  const Viewport: TSizeF; X, Y, Width, Height: TCSSPrimitiveValue): TRectF;
{ a number, or a percentage }
function ParseSVGNumberOrPercentage(const Text: UnicodeString): Single;
{ the caller frees it. nil: it cannot be drawn. Transform is from the gradient to the shape }
function MakeSVGGradient(Server: TLayoutObject; const Box: TRectF; out Transform: TAffineTransform): TGradient;
{ False: it cannot be drawn }
function MakeSVGPattern(Server: TLayoutObject; const Box: TRectF; out Tile: TSVGPatternTile): Boolean;

implementation

uses
  blink.color, blink.css_unit_type, blink.css_value_keywords, blink.layout_style,
  blink.style_color, blink.svg_layout,
  blink.svg_length, blink.svg_parser_utilities, blink.svg_preserve_aspect_ratio;

type
  Kw = TCSSValueID;

const
  kUserSpace = 'userSpaceOnUse';
  kBoundingBox = 'objectBoundingBox';

function PerCent(Value: Double): TCSSPrimitiveValue;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kPercentage);
end;

function Pixels(Value: Double): TCSSPrimitiveValue;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kUserUnits);
end;

function SVGRectangleIn(View: TLayoutView; Style: TComputedStyle; OfBox: Boolean; const Box: TRectF;
  const Viewport: TSizeF; X, Y, Width, Height: TCSSPrimitiveValue): TRectF;

  function Side(Value: TCSSPrimitiveValue; Mode: TSVGLengthMode; Whole: Single): Single;
  begin
    if not OfBox then
      Exit(SVGLengthInView(View, Style, Value, Mode, Viewport));
    { 50% is as good as 0.5 }
    if Value.IsPercentage then
      Exit(SVGLengthInView(View, Style, Value, TSVGLengthMode.kWidth, TSizeF.Create(Whole, Whole)));
    Result := SVGLengthInView(View, Style, Value, Mode, TSizeF.Create(1, 1)) * Whole;
  end;

begin
  Result := TRectF.Create(Side(X, TSVGLengthMode.kWidth, Box.Width), Side(Y, TSVGLengthMode.kHeight, Box.Height),
    Side(Width, TSVGLengthMode.kWidth, Box.Width), Side(Height, TSVGLengthMode.kHeight, Box.Height));
  if OfBox then
    Result.Offset(Box.X, Box.Y);
end;

function SVGRectangleOf(AnObject: TLayoutObject; OfBox: Boolean; const Box: TRectF;
  X, Y, Width, Height: TCSSPrimitiveValue): TRectF;
begin
  Result := SVGRectangleIn(AnObject.View, AnObject.Style, OfBox, Box, ViewportOf(AnObject), X, Y, Width, Height);
end;

function ParseSVGNumberOrPercentage(const Text: UnicodeString): Single;
var
  Cursor: TSVGCursor;
  Number: Single;
begin
  Cursor.Init(Text);
  if not Cursor.ParseNumber(Number, TSVGWhitespaceMode.kAllowLeading) then
    Exit(0);
  if Cursor.SkipToken('%') then
    Number := Number / 100;
  Cursor.SkipSpaces;
  if not Cursor.AtEnd then
    Exit(0);
  Result := Number;
end;

type
  { a gradient or a pattern with those that it names }
  TAttributes = record
    Server: TLayoutObject;
    All: TLayoutObjects;
    { the first one that has it }
    function Text(Attr: TSVGAttr; Tag: LongInt = -1): UnicodeString;
    function Length(Attr: TSVGAttr; Default: TCSSPrimitiveValue; Tag: LongInt = -1): TCSSPrimitiveValue;
    function Transform: TAffineTransform;
  end;

function AttributesOf(Server: TLayoutObject): TAttributes;
begin
  Result.Server := Server;
  Result.All := TemplatesOf(Server);
end;

function TAttributes.Text(Attr: TSVGAttr; Tag: LongInt): UnicodeString;
var
  One: TLayoutObject;
begin
  for One in All do
    if ((Tag < 0) or (Ord(One.Element.TagQName.Impl.SVGTag) = Tag))
      and One.Element.HasAttribute(TQualifiedName(Attr)) then
      Exit(SVGAttribute(One.Element, Attr));
  Result := '';
end;

function TAttributes.Length(Attr: TSVGAttr; Default: TCSSPrimitiveValue; Tag: LongInt): TCSSPrimitiveValue;
begin
  Result := ParseSVGLength(Text(Attr, Tag), Default);
end;

function TAttributes.Transform: TAffineTransform;
var
  One: TLayoutObject;
begin
  for One in All do
    if One.Style.HasTransform then
      Exit(TransformOfStyle(One));
  Result := TAffineTransform.Identity;
end;

{ --- gradients --- }

procedure AddStops(Gradient: TGradient; const Attributes: TAttributes);
var
  One: TLayoutObject;
  Stop: TElement;
  Style: TComputedStyle;
  Offset, Before: Single;
  Color: TColor;
  HasStops: Boolean;
begin
  HasStops := False;
  Before := 0;
  for One in Attributes.All do
  begin
    Stop := One.Element.FirstElementChild;
    while Stop <> nil do
    begin
      if (Stop.TagQName.Impl.SVGTag = kSVGStopTag) and Stop.IsSVGElement then
      begin
        HasStops := True;
        Offset := ParseSVGNumberOrPercentage(SVGAttribute(Stop, kSVGOffsetAttr));
        if Offset < Before then
          Offset := Before;
        if Offset > 1 then
          Offset := 1;
        Before := Offset;
        Style := TComputedStyle(Stop.Style);
        Color := TColor.FromRGB(0, 0, 0);
        if Style <> nil then
        begin
          Color := ResolveColor(Style.StopColor, Style.CurrentColor);
          Color.Alpha := Color.Alpha * Style.StopOpacity;
        end;
        Gradient.AddColorStop(Offset, Color);
      end;
      Stop := NextElementSibling(Stop);
    end;
    if HasStops then
      Exit;
  end;
end;

function MakeSVGGradient(Server: TLayoutObject; const Box: TRectF; out Transform: TAffineTransform): TGradient;
var
  Attributes: TAttributes;
  OfBox: Boolean;
  Viewport: TSizeF;
  Tag: LongInt;
  Spread: UnicodeString;
  Center: TPointF;
  Own: TAffineTransform;

  function LengthOf(Attr: TSVGAttr; Default: TCSSPrimitiveValue; Mode: TSVGLengthMode): Single;
  begin
    Result := SVGAttributeLength(Server, Server.Element, '', Attributes.Length(Attr, Default, Tag), Mode, Viewport);
  end;

  function Point(X, Y: TSVGAttr; DefaultX, DefaultY: Double): TPointF;
  begin
    Result := TPointF.Create(LengthOf(X, PerCent(DefaultX), TSVGLengthMode.kWidth),
      LengthOf(Y, PerCent(DefaultY), TSVGLengthMode.kHeight));
  end;

  { the center, if nothing else is said }
  function Focus: TPointF;
  begin
    Result := TPointF.Create(
      LengthOf(kSVGFxAttr, Attributes.Length(kSVGCxAttr, PerCent(50), Tag), TSVGLengthMode.kWidth),
      LengthOf(kSVGFyAttr, Attributes.Length(kSVGCyAttr, PerCent(50), Tag), TSVGLengthMode.kHeight));
  end;

begin
  Transform := TAffineTransform.Identity;
  Attributes := AttributesOf(Server);
  OfBox := Attributes.Text(kSVGGradientUnitsAttr) <> kUserSpace;
  Viewport := ViewportOf(Server);
  if OfBox then
  begin
    if Box.IsEmpty then
      Exit(nil);
    Transform.Translate(Box.X, Box.Y);
    Transform.Scale(Box.Width, Box.Height);
    Viewport := TSizeF.Create(1, 1);
  end;
  Own := Attributes.Transform;
  if not Own.IsInvertible then
    Exit(nil);
  Transform := Transform * Own;
  Tag := Ord(Server.Element.TagQName.Impl.SVGTag);
  if Server.Element.TagQName.Impl.SVGTag = kSVGLinearGradientTag then
    Result := TGradient.CreateLinear(Point(kSVGX1Attr, kSVGY1Attr, 0, 0), Point(kSVGX2Attr, kSVGY2Attr, 100, 0))
  else
  begin
    Center := Point(kSVGCxAttr, kSVGCyAttr, 50, 50);
    Result := TGradient.CreateRadial(Focus, LengthOf(kSVGFrAttr, PerCent(0), TSVGLengthMode.kOther), Center,
      LengthOf(kSVGRAttr, PerCent(50), TSVGLengthMode.kOther));
  end;
  Spread := Attributes.Text(kSVGSpreadMethodAttr);
  if Spread = 'reflect' then
    Result.SpreadMethod := TGradientSpreadMethod.kReflect
  else if Spread = 'repeat' then
    Result.SpreadMethod := TGradientSpreadMethod.kRepeat
  else
    Result.SpreadMethod := TGradientSpreadMethod.kPad;
  Result.PremultipliedAlpha := False;
  Result.DisallowsDegenerate := False;
  Result.ColorSpace := TColorSpace.kNone;
  if Server.Style.ColorInterpolation = Kw.kLinearrgb then
    Result.ColorSpace := TColorSpace.kSRGBLinear;
  AddStops(Result, Attributes);
end;

{ --- patterns --- }

function MakeSVGPattern(Server: TLayoutObject; const Box: TRectF; out Tile: TSVGPatternTile): Boolean;
var
  Attributes: TAttributes;
  OfBox, HasViewBox: Boolean;
  Bounds, ViewBox: TRectF;
  One: TLayoutObject;
  Own: TAffineTransform;
begin
  Result := False;
  Attributes := AttributesOf(Server);
  Tile.Content := PatternContentOf(Server);
  OfBox := Attributes.Text(kSVGPatternUnitsAttr) <> kUserSpace;
  if (Tile.Content = nil) or OfBox and Box.IsEmpty then
    Exit;
  Bounds := SVGRectangleOf(Server, OfBox, Box, Attributes.Length(kSVGXAttr, Pixels(0)),
    Attributes.Length(kSVGYAttr, Pixels(0)), Attributes.Length(kSVGWidthAttr, Pixels(0)),
    Attributes.Length(kSVGHeightAttr, Pixels(0)));
  if Bounds.IsEmpty then
    Exit;
  Tile.Size := Bounds.Size;
  Tile.ContentTransform := TAffineTransform.Identity;
  HasViewBox := False;
  for One in Attributes.All do
    if not HasViewBox and One.Element.HasAttribute(TQualifiedName(kSVGViewBoxAttr)) then
      HasViewBox := ParseViewBox(SVGAttribute(One.Element, kSVGViewBoxAttr), ViewBox);
  if HasViewBox then
  begin
    if ViewBox.IsEmpty then
      Exit;
    Tile.ContentTransform := ViewBoxToViewTransform(ViewBox,
      TSVGPreserveAspectRatio.Parse(Attributes.Text(kSVGPreserveAspectRatioAttr)), Tile.Size);
  end
  else if Attributes.Text(kSVGPatternContentUnitsAttr) = kBoundingBox then
    Tile.ContentTransform := TAffineTransform.Scaling(Box.Width, Box.Height);
  Own := Attributes.Transform;
  if not Own.IsInvertible then
    Exit;
  Tile.Transform := Own * TAffineTransform.Translation(Bounds.X, Bounds.Y);
  Result := True;
end;

end.
