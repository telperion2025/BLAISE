{ blink.css_length_resolver - what the units of lengths stand for: how large the
  font is, and the window. After Chromium 150's third_party/blink/renderer/core/
  css/css_length_resolver.h, .cc, css_value_clamping_utils.h, .cc,
  css_resolution_units.h, and from css_primitive_value.h, .cc what is about
  units alone. Copyright 2021 The Chromium Authors, (C) 1999-2003 Lars Knoll,
  (C) 2004-2012 Apple Inc. Pascal version copyright (c) 2026 Andrew Christison.
  LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - The four kinds of viewport and the sizes of containers come from one
    function each, instead of from one for every width and height.
  - The positions of anchors are not here yet; they come with layout. }
unit blink.css_length_resolver;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses blink.css_unit_type;

type
  TUnitCategory = (kUNumber, kUPercent, kULength, kUAngle, kUTime, kUFrequency, kUResolution, kUOther);

  { the one with the bars of a browser shown, hidden, or as they are now }
  TViewportKind = (kDefault, kSmall, kLarge, kDynamic);

  TFontUnit = (kEm, kEx, kCh, kIc, kCap, kLineHeight);

  TCSSLengthResolver = class
  private
    FZoom: Single;
    function OfViewport(Kind: TViewportKind; Which: LongInt): Double;
    function OfContainer(Which: LongInt): Double;
  protected
    { how long one of the unit is, for the element's own font or the root's }
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; virtual; abstract;
    function ViewportWidth(Kind: TViewportKind): Double; virtual; abstract;
    function ViewportHeight(Kind: TViewportKind): Double; virtual; abstract;
    function ContainerWidth: Double; virtual; abstract;
    function ContainerHeight: Double; virtual; abstract;
    { do lines go from left to right, or from right to left? }
    function IsHorizontalWritingMode: Boolean; virtual; abstract;
  public
    constructor Create(Zoom: Single);
    { in pixels, with zoom. UnitType is that of a length }
    function ZoomedComputedPixels(Value: Double; UnitType: TUnitType): Double;
    { the place of the element among those of its parent, from 1, and how many there are. 0 without an element }
    function SiblingIndex: LongInt; virtual;
    function SiblingCount: LongInt; virtual;
    property Zoom: Single read FZoom write FZoom;
  end;

const
  kCssPixelsPerInch = 96;

function UnitTypeToUnitCategory(UnitType: TUnitType): TUnitCategory;
{ kUnknown for kUOther }
function CanonicalUnitTypeForCategory(Category: TUnitCategory): TUnitType;
{ by how much to multiply to have pixels, degrees, seconds, hertz or dots per pixel }
function ConversionToCanonicalUnitsScaleFactor(UnitType: TUnitType): Double;

function UnitIsAngle(UnitType: TUnitType): Boolean; inline;
function UnitIsLength(UnitType: TUnitType): Boolean; inline;
function UnitIsTime(UnitType: TUnitType): Boolean; inline;
function UnitIsFrequency(UnitType: TUnitType): Boolean; inline;
function UnitIsResolution(UnitType: TUnitType): Boolean; inline;
function UnitIsViewportPercentageLength(UnitType: TUnitType): Boolean; inline;
function UnitIsContainerPercentageLength(UnitType: TUnitType): Boolean; inline;
{ to a font, a box or a window }
function UnitIsRelative(UnitType: TUnitType): Boolean;

{ These make 0 of NaN, and no more than the largest number of infinity }
function ClampCSSDouble(Value: Double): Double;
function ClampCSSAngle(Value: Double): Double;
{ no longer than what fits into a TLayoutUnit }
function ClampToCSSLengthRange(Value: Double): Single;

implementation

uses Math, blink.layout_unit, blink.math_functions;

const
  { for OfViewport and OfContainer }
  kWidth = 0;
  kHeight = 1;
  kInlineSize = 2;
  kBlockSize = 3;
  kSmaller = 4;
  kLarger = 5;

{ Only a resolver for an element knows these two. }
function TCSSLengthResolver.SiblingIndex: LongInt;
begin
  Result := 0;
end;

function TCSSLengthResolver.SiblingCount: LongInt;
begin
  Result := 0;
end;

constructor TCSSLengthResolver.Create(Zoom: Single);
begin
  inherited Create;
  FZoom := Zoom;
end;

{ One hundredth of a side. }
function Choose(Which: LongInt; Width, Height: Double; IsHorizontal: Boolean): Double;
begin
  case Which of
    kWidth: Result := Width;
    kHeight: Result := Height;
    kInlineSize: if IsHorizontal then Result := Width else Result := Height;
    kBlockSize: if IsHorizontal then Result := Height else Result := Width;
    kSmaller: Result := StdMin(Width, Height);
    else Result := StdMax(Width, Height);
  end;
  Result := Result / 100;
end;

{ How much 1vw, 1vh and so on are. }
function TCSSLengthResolver.OfViewport(Kind: TViewportKind; Which: LongInt): Double;
begin
  Result := Choose(Which, ViewportWidth(Kind), ViewportHeight(Kind), IsHorizontalWritingMode);
end;

{ The same for the units of container queries. }
function TCSSLengthResolver.OfContainer(Which: LongInt): Double;
begin
  Result := Choose(Which, ContainerWidth, ContainerHeight, IsHorizontalWritingMode);
end;

{ Every unit of length, in pixels of the screen. The units of each group stand in the order of the constants above, so
  that the distance to the first says which side is meant. }
function TCSSLengthResolver.ZoomedComputedPixels(Value: Double; UnitType: TUnitType): Double;

  function Viewport(Kind: TViewportKind; First: TUnitType): Double;
  begin
    Result := Value * OfViewport(Kind, Ord(UnitType) - Ord(First)) * FZoom;
  end;

  { The size already has the zoom in it. }
  function Font(Which: TFontUnit; OfRoot: Boolean): Double;
  begin
    Result := Value * FontUnit(Which, OfRoot, FZoom);
  end;

begin
  case UnitType of
    TUnitType.kPixels, TUnitType.kUserUnits: Result := Value * FZoom;
    TUnitType.kCentimeters..TUnitType.kQuarterMillimeters:
      Result := Value * ConversionToCanonicalUnitsScaleFactor(UnitType) * FZoom;
    TUnitType.kViewportWidth..TUnitType.kViewportMax:
      Result := Viewport(TViewportKind.kDefault, TUnitType.kViewportWidth);
    TUnitType.kSmallViewportWidth..TUnitType.kSmallViewportMax:
      Result := Viewport(TViewportKind.kSmall, TUnitType.kSmallViewportWidth);
    TUnitType.kLargeViewportWidth..TUnitType.kLargeViewportMax:
      Result := Viewport(TViewportKind.kLarge, TUnitType.kLargeViewportWidth);
    TUnitType.kDynamicViewportWidth..TUnitType.kDynamicViewportMax:
      Result := Viewport(TViewportKind.kDynamic, TUnitType.kDynamicViewportWidth);
    TUnitType.kContainerWidth..TUnitType.kContainerMax:
      Result := Value * OfContainer(Ord(UnitType) - Ord(TUnitType.kContainerWidth)) * FZoom;
    TUnitType.kEms, TUnitType.kQuirkyEms: Result := Font(TFontUnit.kEm, False);
    TUnitType.kRems: Result := Font(TFontUnit.kEm, True);
    TUnitType.kExs: Result := Font(TFontUnit.kEx, False);
    TUnitType.kRexs: Result := Font(TFontUnit.kEx, True);
    TUnitType.kChs: Result := Font(TFontUnit.kCh, False);
    TUnitType.kRchs: Result := Font(TFontUnit.kCh, True);
    TUnitType.kIcs: Result := Font(TFontUnit.kIc, False);
    TUnitType.kRics: Result := Font(TFontUnit.kIc, True);
    TUnitType.kLhs: Result := Font(TFontUnit.kLineHeight, False);
    TUnitType.kRlhs: Result := Font(TFontUnit.kLineHeight, True);
    TUnitType.kCaps: Result := Font(TFontUnit.kCap, False);
    TUnitType.kRcaps: Result := Font(TFontUnit.kCap, True);
    else
    begin
      Assert(False, 'not a unit of length');
      Result := 0;
    end;
  end;
end;

{ The groups within which units can be converted into each other. }
function UnitTypeToUnitCategory(UnitType: TUnitType): TUnitCategory;
begin
  case UnitType of
    TUnitType.kNumber, TUnitType.kInteger: Result := TUnitCategory.kUNumber;
    TUnitType.kPercentage: Result := TUnitCategory.kUPercent;
    { those that can be made pixels of without knowing anything else }
    TUnitType.kPixels..TUnitType.kQuarterMillimeters, TUnitType.kUserUnits: Result := TUnitCategory.kULength;
    TUnitType.kMilliseconds, TUnitType.kSeconds: Result := TUnitCategory.kUTime;
    TUnitType.kDegrees..TUnitType.kTurns: Result := TUnitCategory.kUAngle;
    TUnitType.kHertz, TUnitType.kKilohertz: Result := TUnitCategory.kUFrequency;
    TUnitType.kDotsPerPixel..TUnitType.kDotsPerCentimeter: Result := TUnitCategory.kUResolution;
    else Result := TUnitCategory.kUOther;
  end;
end;

function CanonicalUnitTypeForCategory(Category: TUnitCategory): TUnitType;
const
  Units: array[TUnitCategory] of TUnitType = (TUnitType.kNumber, TUnitType.kPercentage, TUnitType.kPixels,
    TUnitType.kDegrees, TUnitType.kSeconds, TUnitType.kHertz, TUnitType.kDotsPerPixel, TUnitType.kUnknown);
begin
  Result := Units[Category];
end;

{ With how much to multiply to get pixels, degrees, seconds, hertz or dots per pixel. }
function ConversionToCanonicalUnitsScaleFactor(UnitType: TUnitType): Double;
const
  kPerCentimeter: Double = kCssPixelsPerInch / 2.54;
begin
  case UnitType of
    TUnitType.kMilliseconds: Result := 0.001;
    TUnitType.kCentimeters: Result := kPerCentimeter;
    TUnitType.kDotsPerCentimeter: Result := 1 / kPerCentimeter;
    TUnitType.kMillimeters: Result := kPerCentimeter / 10;
    TUnitType.kQuarterMillimeters: Result := kPerCentimeter / 40;
    TUnitType.kInches: Result := kCssPixelsPerInch;
    TUnitType.kDotsPerInch: Result := 1 / Double(kCssPixelsPerInch);
    TUnitType.kPoints: Result := kCssPixelsPerInch / Double(72);
    TUnitType.kPicas: Result := kCssPixelsPerInch / Double(6);
    TUnitType.kRadians: Result := 180 / Pi;
    TUnitType.kGradians: Result := 0.9;
    TUnitType.kTurns: Result := 360;
    TUnitType.kKilohertz: Result := 1000;
    else Result := 1;
  end;
end;

function UnitIsAngle(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kDegrees..TUnitType.kTurns];
end;

function UnitIsLength(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kEms..TUnitType.kUserUnits, TUnitType.kQuirkyEms];
end;

function UnitIsTime(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kMilliseconds, TUnitType.kSeconds];
end;

function UnitIsFrequency(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kHertz, TUnitType.kKilohertz];
end;

function UnitIsResolution(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kDotsPerPixel..TUnitType.kDotsPerCentimeter];
end;

function UnitIsViewportPercentageLength(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kViewportWidth..TUnitType.kDynamicViewportMax];
end;

function UnitIsContainerPercentageLength(UnitType: TUnitType): Boolean;
begin
  Result := UnitType in [TUnitType.kContainerWidth..TUnitType.kContainerMax];
end;

{ Does the size depend on the font, the window or a container? }
function UnitIsRelative(UnitType: TUnitType): Boolean;
begin
  { __qem is not among them in the original either }
  Result := UnitType in [TUnitType.kPercentage..TUnitType.kExs, TUnitType.kViewportWidth..TUnitType.kRcaps];
end;

{ Infinity becomes the largest number there is, and what is no number becomes 0. }
function ClampCSSDouble(Value: Double): Double;
begin
  if IsNan(Value) then Result := 0
  else if Value > kMaxDouble then Result := kMaxDouble
  else if Value < -kMaxDouble then Result := -kMaxDouble
  else Result := Value;
end;

function ClampCSSAngle(Value: Double): Double;
const
  { the largest multiple of 360 whose sine is still close to 0 }
  kApproxDoubleInfinityAngle = 2867080569122160.0;
begin
  if IsNan(Value) then Result := 0
  else if Value > kApproxDoubleInfinityAngle then Result := kApproxDoubleInfinityAngle
  else if Value < -kApproxDoubleInfinityAngle then Result := -kApproxDoubleInfinityAngle
  else Result := Value;
end;

function ClampToCSSLengthRange(Value: Double): Single;
begin
  Result := ClampToFloat(ClampCSSDouble(Value), TLayoutUnit.kIntMin + 2, TLayoutUnit.kIntMax - 2);
end;

end.
