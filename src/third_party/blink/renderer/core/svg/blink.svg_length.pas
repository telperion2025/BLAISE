{ blink.svg_length - the lengths and the view box in the attributes of SVG. After Chromium 150's
  third_party/blink/renderer/core/svg/: svg_length.*, svg_length_context.*, svg_rect.* and svg_fit_to_view_box.*.
  Copyright (C) 2004-2008 Nikolas Zimmermann, 2004-2007 Rob Buis, 2007 Apple Inc. All rights reserved. Copyright (C)
  Research In Motion Limited 2011. All rights reserved. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - A length is a value of CSS and nothing more. What it is in pixels is asked of a TSVGLengthContext.
  - One with var() in it is 0. }
unit blink.svg_length;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses
  gfx.geometry, blink.css_value, blink.css_primitive_value, blink.css_length_resolver, blink.computed_style, blink.dom,
  blink.image_resource;

type
  { what a percentage is one of }
  TSVGLengthMode = (kWidth, kHeight, kOther);

  { what the units are for an element, without zoom }
  TSVGLengthContext = class(TCSSLengthResolver)
  private
    FStyle, FRootStyle: TComputedStyle;
    FWindow, FViewport: TSizeF;
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  public
    { Style may be nil, and then letters are as large as they are in a page that says nothing about it. Window is the
      size of that of the page }
    constructor Create(Style, RootStyle: TComputedStyle; const Window: TSizeF);
    { in pixels }
    function ValueOf(Length: TCSSPrimitiveValue; Mode: TSVGLengthMode): Single;
    { the size of the box that the element is drawn into, for percentages }
    property Viewport: TSizeF read FViewport write FViewport;
  end;

{ of an attribute. Default is given if there is none, or if it is not a length }
function ParseSVGLength(const Text: UnicodeString; Default: TCSSPrimitiveValue): TCSSPrimitiveValue;
{ what an svg says about its own size. See TSVGLengthContext about the last three }
function NaturalSizingOfSVG(Element: TElement; Style, RootStyle: TComputedStyle; const Window: TSizeF): TNaturalSizing;
{ of the attribute viewBox. False if it is wrong or has a size below 0 }
function ParseViewBox(const Text: UnicodeString; out Box: TRectF): Boolean;

implementation

uses
  Math, blink.qualified_name, blink.css_unit_type, blink.css_property_names, blink.css_parser_mode,
  blink.css_parser_context,
  blink.css_tokenizer, blink.css_property_parser, blink.length, blink.length_functions, blink.font,
  blink.style_resolver_state, blink.atomic_string, blink.svg_parser_utilities;

{ TSVGLengthContext }

{ Style is that of the element, for em, and RootStyle that of the outermost one, for rem. }
constructor TSVGLengthContext.Create(Style, RootStyle: TComputedStyle; const Window: TSizeF);
begin
  inherited Create(1);
  FStyle := Style;
  FRootStyle := RootStyle;
  if FRootStyle = nil then FRootStyle := Style;
  FWindow := Window;
  FViewport := Window;
end;

function TSVGLengthContext.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
const kDefaultSize = 16;
var Style: TComputedStyle;
begin
  if OfRoot then Style := FRootStyle else Style := FStyle;
  if Style <> nil then Exit(FontUnitOf(Which, Style, Style.Font, Zoom));
  { Without any style the letters are 16 pixels high. }
  Result := kDefaultSize * Zoom;
  if Which in [TFontUnit.kEx, TFontUnit.kCh] then Result := Result / 2;
end;

function TSVGLengthContext.ViewportWidth(Kind: TViewportKind): Double;
begin
  Result := FWindow.Width;
end;

function TSVGLengthContext.ViewportHeight(Kind: TViewportKind): Double;
begin
  Result := FWindow.Height;
end;

{ without a container it is the window }
function TSVGLengthContext.ContainerWidth: Double;
begin
  Result := FWindow.Width;
end;

function TSVGLengthContext.ContainerHeight: Double;
begin
  Result := FWindow.Height;
end;

function TSVGLengthContext.IsHorizontalWritingMode: Boolean;
begin
  Result := (FStyle = nil) or FStyle.IsHorizontalWritingMode;
end;

{ Percentages are of the width, the height or, for a radius, of the diagonal of the viewport. }
function TSVGLengthContext.ValueOf(Length: TCSSPrimitiveValue; Mode: TSVGLengthMode): Single;
var Of_: Single;
begin
  case Mode of
    TSVGLengthMode.kWidth: Of_ := FViewport.Width;
    TSVGLengthMode.kHeight: Of_ := FViewport.Height;
    { the diagonal, so that it is as long as the sides if these are the same }
    else Of_ := Sqrt((Sqr(FViewport.Width) + Sqr(FViewport.Height)) / 2);
  end;
  Result := FloatValueForLength(Length.ConvertToLength(Self), Of_);
end;

{ An attribute such as width="10em". Default is for a missing or a wrong one. }
function ParseSVGLength(const Text: UnicodeString; Default: TCSSPrimitiveValue): TCSSPrimitiveValue;
var
  Stream: TCSSParserTokenStream;
  Value: TCSSValue;
begin
  if Text = '' then Exit(Default);
  Stream.Init(Text);
  Value := ParseSingleValue(TCSSPropertyID.kX, Stream, TCSSParserContext.Create(TCSSParserMode.kSVGAttributeMode));
  if Value is TCSSPrimitiveValue then Result := TCSSPrimitiveValue(Value) else Result := Default;
end;

{ Four numbers. False if there is something wrong or the size is below 0. }
function ParseViewBox(const Text: UnicodeString; out Box: TRectF): Boolean;
var
  Cursor: TSVGCursor;
  X, Y, Width, Height: Single;
begin
  Box := TRectF.Create(0, 0, 0, 0);
  Cursor.Init(Text);
  if not (Cursor.ParseNumber(X) and Cursor.ParseNumber(Y) and Cursor.ParseNumber(Width) and
    Cursor.ParseNumber(Height, TSVGWhitespaceMode.kDisallow)) or Cursor.SkipSpaces then Exit(False);
  Result := (Width >= 0) and (Height >= 0);
  if Result then Box := TRectF.Create(X, Y, Width, Height);
end;

{ What the width, height and viewBox of an <svg> say about its size. A percentage says nothing. }
function NaturalSizingOfSVG(Element: TElement; Style, RootStyle: TComputedStyle; const Window: TSizeF): TNaturalSizing;
var
  Context: TSVGLengthContext;
  Whole: TCSSPrimitiveValue;
  Box: TRectF;

  { False if it is a part of what is around it }
  function Side(Attr: TSVGAttr; Mode: TSVGLengthMode; out Size: Single): Boolean;
  var Length: TCSSPrimitiveValue;
  begin
    Size := 0;
    Length := ParseSVGLength(UnicodeString(Element.GetAttribute(TQualifiedName(Attr))), Whole);
    Result := not Length.IsPercentage;
    if Result then Size := Max(0, Context.ValueOf(Length, Mode));
  end;

begin
  Result := Default(TNaturalSizing);
  Whole := TCSSNumericLiteralValue.Create(100, TUnitType.kPercentage);
  Context := TSVGLengthContext.Create(Style, RootStyle, Window);
  try
    Result.HasWidth := Side(kSVGWidthAttr, TSVGLengthMode.kWidth, Result.Width);
    Result.HasHeight := Side(kSVGHeightAttr, TSVGLengthMode.kHeight, Result.Height);
  finally
    Context.Free;
  end;
  if (Result.Width > 0) and (Result.Height > 0) then
  begin
    Result.RatioWidth := Result.Width;
    Result.RatioHeight := Result.Height;
  end
  else if ParseViewBox(UnicodeString(Element.GetAttribute(TQualifiedName(kSVGViewBoxAttr))), Box) and
    (Box.Width > 0) and (Box.Height > 0) then
  begin
    Result.RatioWidth := Box.Width;
    Result.RatioHeight := Box.Height;
  end;
end;

end.
