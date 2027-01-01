{ blink.css_image_values - pictures: those with an address, and those that are
  made, such as gradients. After Chromium 150's
  third_party/blink/renderer/core/css/css_url_data.*, css_uri_value.*,
  css_image_value.*, css_cursor_image_value.*, css_image_set_value.*,
  css_image_set_option_value.*, css_image_set_type_value.*,
  css_crossfade_value.*, css_image_generator_value.* and css_gradient_value.*.
  Copyright (C) 2006, 2007, 2008, 2012 Apple Inc. All rights reserved, (C)
  1999-2003 Lars Knoll. Pascal version copyright (c) 2026 Andrew Christison. LGPL
  2 or later, see licences/lgpl-2.txt; gradients: BSD, see licences/blink-
  apple.txt.

  What is different here:
  - Only what the values are is here. How they are fetched and drawn is where
    that is done.
  - Who asks for an address, and whether it is an advertisement, is left out.
  - cross-fade() without -webkit- is an experiment too. }
unit blink.css_image_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.color, blink.css_value_keywords, blink.css_length_resolver, blink.css_value,
  blink.css_primitive_value;

type
  { how to ask for it. CrossOrigin is kInvalid, kAnonymous or kUseCredentials; ReferrerPolicy a word or kInvalid }
  TCSSUrlRequestModifiers = record
    CrossOrigin, ReferrerPolicy: TCSSValueID;
    HasIntegrity: Boolean;
    Integrity: UnicodeString;
    procedure Clear;
    function CssText: UnicodeString;
    class operator Equal(const A, B: TCSSUrlRequestModifiers): Boolean;
  end;

  { an address as it is in a style sheet, and as it is with the address of the sheet }
  TCSSUrlData = record
    UnresolvedUrl, ResolvedUrl: TAtomicString;
    { only #name: something in the document itself }
    IsLocal: Boolean;
    { it was not closed, or has "<" and a new line in it, so perhaps someone tries to send secrets out }
    IsPotentiallyDanglingMarkup: Boolean;
    Modifiers: TCSSUrlRequestModifiers;
    function CssText: UnicodeString;
    class operator Equal(const A, B: TCSSUrlData): Boolean;
  end;

  { such as that of a filter }
  TCSSURIValue = class(TCSSValue)
  private
    FUrlData: TCSSUrlData;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const UrlData: TCSSUrlData);
    function CssText: UnicodeString; override;
    function MayContainUrl: Boolean; override;
    property UrlData: TCSSUrlData read FUrlData;
  end;

  { a picture that must be fetched }
  TCSSImageValue = class(TCSSURIValue)
  end;

  { one of cursor }
  TCSSCursorImageValue = class(TCSSCompoundValue)
  private
    FHotSpotSpecified: Boolean;
    FHotSpotX, FHotSpotY: LongInt;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Image: TCSSValue; HotSpotSpecified: Boolean; HotSpotX, HotSpotY: LongInt);
    function CssText: UnicodeString; override;
    property Image: TCSSValue index 0 read GetPart;
    property HotSpotSpecified: Boolean read FHotSpotSpecified;
    property HotSpotX: LongInt read FHotSpotX;
    property HotSpotY: LongInt read FHotSpotY;
  end;

  { type("image/png") in image-set() }
  TCSSImageSetTypeValue = class(TCSSStringValue)
  public
    function CssText: UnicodeString; override;
    { is it one that can be shown? }
    function IsSupported: Boolean;
  end;

  TCSSImageSetOptionValue = class(TCSSCompoundValue)
  private
    function GetResolution: TCSSPrimitiveValue;
    function GetMimeType: TCSSImageSetTypeValue;
  public
    { without a resolution it is 1x. MimeType may be nil }
    constructor Create(Image: TCSSValue; Resolution: TCSSPrimitiveValue; MimeType: TCSSImageSetTypeValue);
    function CssText: UnicodeString; override;
    property Image: TCSSValue index 0 read GetPart;
    property Resolution: TCSSPrimitiveValue read GetResolution;
    property MimeType: TCSSImageSetTypeValue read GetMimeType;
  end;

  TCSSImageSetValue = class(TCSSValueList)
  public
    constructor Create;
    function CssText: UnicodeString; override;
    { the option for so many pixels to one of CSS; nil if none can be shown }
    function GetBestOption(DeviceScaleFactor: Double; Resolver: TCSSLengthResolver): TCSSImageSetOptionValue;
  end;

  { a picture that is made }
  TCSSImageGeneratorValue = class(TCSSCompoundValue)
  end;

  { -webkit-cross-fade(): Percentage is how much there is of the second }
  TCSSCrossfadeValue = class(TCSSImageGeneratorValue)
  private
    function GetPercentage: TCSSPrimitiveValue;
  public
    constructor Create(FromImage, ToImage: TCSSValue; Percentage: TCSSPrimitiveValue);
    function CssText: UnicodeString; override;
    property FromImage: TCSSValue index 0 read GetPart;
    property ToImage: TCSSValue index 1 read GetPart;
    property Percentage: TCSSPrimitiveValue read GetPercentage;
  end;

  TCSSGradientType = (
    { -webkit-gradient() }
    kDeprecatedLinear, kDeprecatedRadial,
    { -webkit-linear-gradient() }
    kPrefixedLinear, kPrefixedRadial,
    kLinear, kRadial, kConic,
    { one colour everywhere }
    kConstant);

  { one of both may be nil; without a colour it is a hint of where the middle is }
  TCSSGradientColorStop = record
    Offset: TCSSPrimitiveValue;
    Color: TCSSValue;
    function IsHint: Boolean;
  end;

  TCSSGradientValue = class(TCSSImageGeneratorValue)
  private
    FStops: array of TCSSGradientColorStop;
    FGradientType: TCSSGradientType;
    FIsRepeating: Boolean;
    FSpace: TColorSpace;
    FMethod: THueInterpolationMethod;
    function GetStop(Index: SizeInt): TCSSGradientColorStop;
    function GetStopCount: SizeInt;
    { " in lab" and so on }
    function ColorSpaceText: UnicodeString;
    { Before: what comes before the first }
    function StopsText(const Before: UnicodeString): UnicodeString;
    function DeprecatedStopsText: UnicodeString;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
    constructor CreateGradient(const Parts: array of TCSSValue; GradientType: TCSSGradientType; IsRepeating: Boolean);
  public
    procedure Trace(Visitor: TVisitor); override;
    function HasRandomFunctions: Boolean; override;
    procedure AddStop(const Stop: TCSSGradientColorStop);
    procedure SetColorInterpolationSpace(Space: TColorSpace; Method: THueInterpolationMethod);
    function ShouldSerializeColorSpace: Boolean;
    property StopCount: SizeInt read GetStopCount;
    property Stops[Index: SizeInt]: TCSSGradientColorStop read GetStop;
    property GradientType: TCSSGradientType read FGradientType;
    property IsRepeating: Boolean read FIsRepeating;
    { kNone if none was given }
    property ColorInterpolationSpace: TColorSpace read FSpace;
    property HueInterpolationMethod: THueInterpolationMethod read FMethod;
  end;

  { every part may be nil }
  TCSSLinearGradientValue = class(TCSSGradientValue)
  private
    function GetAngle: TCSSPrimitiveValue;
  public
    constructor Create(FirstX, FirstY, SecondX, SecondY: TCSSValue; Angle: TCSSPrimitiveValue; IsRepeating: Boolean;
      GradientType: TCSSGradientType = TCSSGradientType.kLinear);
    function CssText: UnicodeString; override;
    { where it begins, or the side that it goes to }
    property FirstX: TCSSValue index 0 read GetPart;
    property FirstY: TCSSValue index 1 read GetPart;
    property SecondX: TCSSValue index 2 read GetPart;
    property SecondY: TCSSValue index 3 read GetPart;
    property Angle: TCSSPrimitiveValue read GetAngle;
  end;

  TCSSRadialGradientValue = class(TCSSGradientValue)
  private
    function GetLength(Index: LongInt): TCSSPrimitiveValue;
    procedure SetLength_(Index: LongInt; Value: TCSSPrimitiveValue);
    function GetWord(Index: LongInt): TCSSIdentifierValue;
    procedure SetWord(Index: LongInt; Value: TCSSIdentifierValue);
  public
    { -webkit-gradient(radial, ...) }
    constructor CreateDeprecated(FirstX, FirstY: TCSSValue; FirstRadius: TCSSPrimitiveValue;
      SecondX, SecondY: TCSSValue; SecondRadius: TCSSPrimitiveValue);
    constructor Create(CenterX, CenterY: TCSSValue; Shape, SizingBehavior: TCSSIdentifierValue;
      HorizontalSize, VerticalSize: TCSSPrimitiveValue; IsRepeating: Boolean; GradientType: TCSSGradientType);
    function CssText: UnicodeString; override;
    property FirstX: TCSSValue index 0 read GetPart;
    property FirstY: TCSSValue index 1 read GetPart;
    property SecondX: TCSSValue index 2 read GetPart;
    property SecondY: TCSSValue index 3 read GetPart;
    property FirstRadius: TCSSPrimitiveValue index 4 read GetLength;
    property SecondRadius: TCSSPrimitiveValue index 5 read GetLength;
    { circle or ellipse }
    property Shape: TCSSIdentifierValue index 6 read GetWord write SetWord;
    { such as closest-side }
    property SizingBehavior: TCSSIdentifierValue index 7 read GetWord write SetWord;
    property EndHorizontalSize: TCSSPrimitiveValue index 8 read GetLength write SetLength_;
    property EndVerticalSize: TCSSPrimitiveValue index 9 read GetLength write SetLength_;
  end;

  TCSSConicGradientValue = class(TCSSGradientValue)
  private
    function GetFromAngle: TCSSPrimitiveValue;
  public
    constructor Create(X, Y: TCSSValue; FromAngle: TCSSPrimitiveValue; IsRepeating: Boolean);
    function CssText: UnicodeString; override;
    property X: TCSSValue index 0 read GetPart;
    property Y: TCSSValue index 1 read GetPart;
    property FromAngle: TCSSPrimitiveValue read GetFromAngle;
  end;

  TCSSConstantGradientValue = class(TCSSGradientValue)
  public
    constructor Create(Color: TCSSValue);
    function CssText: UnicodeString; override;
    property Color: TCSSValue index 0 read GetPart;
  end;

  { image(red) }
  TCSSColorImageValue = class(TCSSConstantGradientValue)
  public
    function CssText: UnicodeString; override;
  end;

implementation

uses blink.string_functions, blink.css_unit_type, blink.css_markup, blink.css_color_value;

{ --- addresses }

procedure TCSSUrlRequestModifiers.Clear;
begin
  CrossOrigin := TCSSValueID.kInvalid;
  ReferrerPolicy := TCSSValueID.kInvalid;
  HasIntegrity := False;
  Integrity := '';
end;

{ What may stand after the address in url(): how to ask for it. }
function TCSSUrlRequestModifiers.CssText: UnicodeString;
begin
  Result := '';
  if CrossOrigin <> TCSSValueID.kInvalid then
    Result := Result + ' cross-origin(' + kCSSValueNames[CrossOrigin] + ')';
  if HasIntegrity then Result := Result + ' integrity(' + SerializeString(Integrity) + ')';
  if ReferrerPolicy <> TCSSValueID.kInvalid then
    Result := Result + ' referrer-policy(' + kCSSValueNames[ReferrerPolicy] + ')';
end;

class operator TCSSUrlRequestModifiers.Equal(const A, B: TCSSUrlRequestModifiers): Boolean;
begin
  Result := (A.CrossOrigin = B.CrossOrigin) and (A.ReferrerPolicy = B.ReferrerPolicy) and
    (A.HasIntegrity = B.HasIntegrity) and (A.Integrity = B.Integrity);
end;

function TCSSUrlData.CssText: UnicodeString;
begin
  Result := 'url(' + SerializeString(UnresolvedUrl) + Modifiers.CssText + ')';
end;

{ #name means an element of this page, wherever the style sheet came from, so there the text is compared. }
class operator TCSSUrlData.Equal(const A, B: TCSSUrlData): Boolean;
begin
  if A.IsLocal <> B.IsLocal then Exit(False);
  if A.IsLocal then Exit(A.UnresolvedUrl = B.UnresolvedUrl);
  if not (A.Modifiers = B.Modifiers) then Exit(False);
  if A.ResolvedUrl.IsEmpty and B.ResolvedUrl.IsEmpty then Result := A.UnresolvedUrl = B.UnresolvedUrl
  else Result := A.ResolvedUrl = B.ResolvedUrl;
end;

constructor TCSSURIValue.Create(const UrlData: TCSSUrlData);
begin
  inherited Create;
  FUrlData := UrlData;
end;

function TCSSURIValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FUrlData = TCSSURIValue(Other).FUrlData;
end;

function TCSSURIValue.CssText: UnicodeString;
begin
  Result := FUrlData.CssText;
end;

function TCSSURIValue.MayContainUrl: Boolean;
begin
  Result := True;
end;

{ TCSSCursorImageValue }

{ The hot spot is the point of the picture that points. }
constructor TCSSCursorImageValue.Create(Image: TCSSValue; HotSpotSpecified: Boolean; HotSpotX, HotSpotY: LongInt);
begin
  CreateOf([Image]);
  FHotSpotSpecified := HotSpotSpecified;
  FHotSpotX := HotSpotX;
  FHotSpotY := HotSpotY;
end;

procedure TCSSCursorImageValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FHotSpotSpecified := TCSSCursorImageValue(Source).FHotSpotSpecified;
  FHotSpotX := TCSSCursorImageValue(Source).FHotSpotX;
  FHotSpotY := TCSSCursorImageValue(Source).FHotSpotY;
end;

function TCSSCursorImageValue.Equals_(Other: TCSSValue): Boolean;
var C: TCSSCursorImageValue;
begin
  C := TCSSCursorImageValue(Other);
  Result := inherited Equals_(Other) and (FHotSpotSpecified = C.FHotSpotSpecified) and
    (not FHotSpotSpecified or (FHotSpotX = C.FHotSpotX) and (FHotSpotY = C.FHotSpotY));
end;

function TCSSCursorImageValue.CssText: UnicodeString;
begin
  Result := Image.CssText;
  if FHotSpotSpecified then Result := Result + ' ' + NumberToText(FHotSpotX) + ' ' + NumberToText(FHotSpotY);
end;

{ --- image-set() }

function TCSSImageSetTypeValue.CssText: UnicodeString;
begin
  Result := 'type(' + SerializeString(Value) + ')';
end;

{ https://mimesniff.spec.whatwg.org/#image-mime-type, those that the browser has. }
function TCSSImageSetTypeValue.IsSupported: Boolean;
var Name: UnicodeString;
begin
  Name := ToAsciiLowerString(Value);
  Result := (Name = 'image/png') or (Name = 'image/apng') or (Name = 'image/jpeg') or (Name = 'image/jpg') or
    (Name = 'image/pjpeg') or (Name = 'image/gif') or (Name = 'image/webp') or (Name = 'image/avif') or
    (Name = 'image/bmp') or (Name = 'image/x-icon') or (Name = 'image/vnd.microsoft.icon') or
    (Name = 'image/x-xbitmap') or (Name = 'image/x-png') or (Name = 'image/svg+xml');
end;

{ Without a resolution it is meant for 1x. }
constructor TCSSImageSetOptionValue.Create(Image: TCSSValue; Resolution: TCSSPrimitiveValue;
  MimeType: TCSSImageSetTypeValue);
begin
  if Resolution = nil then Resolution := TCSSNumericLiteralValue.Create(1, TUnitType.kDotsPerPixel);
  CreateOf([Image, Resolution, MimeType]);
end;

function TCSSImageSetOptionValue.GetResolution: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(1));
end;

function TCSSImageSetOptionValue.GetMimeType: TCSSImageSetTypeValue;
begin
  Result := TCSSImageSetTypeValue(GetPart(2));
end;

function TCSSImageSetOptionValue.CssText: UnicodeString;
begin
  Result := Image.CssText + ' ' + Resolution.CssText;
  if MimeType <> nil then Result := Result + ' ' + MimeType.CssText;
end;

constructor TCSSImageSetValue.Create;
begin
  inherited Create(TCSSValueListSeparator.kComma);
end;

function TCSSImageSetValue.CssText: UnicodeString;
begin
  Result := 'image-set(' + inherited CssText + ')';
end;

{ Nil if there is none that can be shown. }
function TCSSImageSetValue.GetBestOption(DeviceScaleFactor: Double;
  Resolver: TCSSLengthResolver): TCSSImageSetOptionValue;
var I: SizeInt; Option: TCSSImageSetOptionValue; Resolution, Best: Double;
begin
  { the smallest that is large enough, or else the largest; the first of equal ones }
  Result := nil;
  Best := 0;
  for I := 0 to Count - 1 do
  begin
    Option := TCSSImageSetOptionValue(Items[I]);
    if (Option.MimeType <> nil) and not Option.MimeType.IsSupported then Continue;
    Resolution := Option.Resolution.ComputeDotsPerPixel(Resolver);
    if Resolution <= 0 then Continue;
    if (Result = nil) or (Best < DeviceScaleFactor) and (Resolution > Best) or
      (Resolution >= DeviceScaleFactor) and (Resolution < Best) then
    begin
      Result := Option;
      Best := Resolution;
    end;
  end;
end;

{ TCSSCrossfadeValue }

constructor TCSSCrossfadeValue.Create(FromImage, ToImage: TCSSValue; Percentage: TCSSPrimitiveValue);
begin
  CreateOf([FromImage, ToImage, Percentage]);
end;

function TCSSCrossfadeValue.GetPercentage: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(2));
end;

function TCSSCrossfadeValue.CssText: UnicodeString;
begin
  Result := '-webkit-cross-fade(' + FromImage.CssText + ', ' + ToImage.CssText + ', ' + Percentage.CssText + ')';
end;

{ --- gradients }

{ A length alone between two colours says where the middle between them is. }
function TCSSGradientColorStop.IsHint: Boolean;
begin
  Result := Color = nil;
end;

constructor TCSSGradientValue.CreateGradient(const Parts: array of TCSSValue; GradientType: TCSSGradientType;
  IsRepeating: Boolean);
begin
  CreateOf(Parts);
  FGradientType := GradientType;
  FIsRepeating := IsRepeating;
  FSpace := TColorSpace.kNone;
end;

procedure TCSSGradientValue.Trace(Visitor: TVisitor);
var Stop: TCSSGradientColorStop;
begin
  inherited Trace(Visitor);
  for Stop in FStops do
  begin
    Visitor.Trace(Stop.Offset);
    Visitor.Trace(Stop.Color);
  end;
end;

{ The stops are not among the parts that the base class knows. }
function TCSSGradientValue.HasRandomFunctions: Boolean;
var Stop: TCSSGradientColorStop;
begin
  Result := inherited HasRandomFunctions;
  for Stop in FStops do
    if (Stop.Offset <> nil) and Stop.Offset.HasRandomFunctions or
      (Stop.Color <> nil) and Stop.Color.HasRandomFunctions then
      Exit(True);
end;

procedure TCSSGradientValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
var
  Gradient: TCSSGradientValue;
  I: SizeInt;
begin
  inherited TakeFrom(Source, Map);
  Gradient := TCSSGradientValue(Source);
  FGradientType := Gradient.FGradientType;
  FIsRepeating := Gradient.FIsRepeating;
  FSpace := Gradient.FSpace;
  FMethod := Gradient.FMethod;
  SetLength(FStops, Length(Gradient.FStops));
  for I := 0 to High(FStops) do
  begin
    FStops[I].Offset := TCSSPrimitiveValue(Map.Map(Gradient.FStops[I].Offset));
    FStops[I].Color := Map.Map(Gradient.FStops[I].Color);
  end;
end;

function TCSSGradientValue.Equals_(Other: TCSSValue): Boolean;
var G: TCSSGradientValue; I: SizeInt;
begin
  G := TCSSGradientValue(Other);
  if not inherited Equals_(Other) or (FGradientType <> G.FGradientType) or (FIsRepeating <> G.FIsRepeating) or
    (FSpace <> G.FSpace) or (FMethod <> G.FMethod) or (StopCount <> G.StopCount) then
    Exit(False);
  for I := 0 to High(FStops) do
    if not Same(FStops[I].Offset, G.FStops[I].Offset) or not Same(FStops[I].Color, G.FStops[I].Color) then
      Exit(False);
  Result := True;
end;

procedure TCSSGradientValue.AddStop(const Stop: TCSSGradientColorStop);
begin
  Assert((Stop.Offset <> nil) or (Stop.Color <> nil));
  SetLength(FStops, Length(FStops) + 1);
  FStops[High(FStops)] := Stop;
end;

function TCSSGradientValue.GetStop(Index: SizeInt): TCSSGradientColorStop;
begin
  Result := FStops[Index];
end;

function TCSSGradientValue.GetStopCount: SizeInt;
begin
  Result := Length(FStops);
end;

procedure TCSSGradientValue.SetColorInterpolationSpace(Space: TColorSpace; Method: THueInterpolationMethod);
begin
  FSpace := Space;
  FMethod := Method;
end;

{ Only written if it differs from what would be taken anyway. }
function TCSSGradientValue.ShouldSerializeColorSpace: Boolean;
var Stop: TCSSGradientColorStop; OnlyLegacy: Boolean;
begin
  if FSpace = TColorSpace.kNone then Exit(False);
  OnlyLegacy := True;
  for Stop in FStops do
    if (Stop.Color is TCSSColor) and not (TCSSColor(Stop.Color).Value.ColorSpace in kLegacyColorSpaces) then
      OnlyLegacy := False;
  { these are what there is without it }
  if OnlyLegacy then Result := FSpace <> TColorSpace.kSRGB else Result := FSpace <> TColorSpace.kOklab;
end;

function TCSSGradientValue.ColorSpaceText: UnicodeString;
begin
  if ShouldSerializeColorSpace then Result := 'in ' + SerializeInterpolationSpace(FSpace, FMethod) else Result := '';
end;

{ with a space between them, if there are both }
function Joined(const A, B: UnicodeString): UnicodeString;
begin
  if (A <> '') and (B <> '') then Result := A + ' ' + B else Result := A + B;
end;

function TextOf(Value: TCSSValue): UnicodeString;
begin
  if Value = nil then Result := '' else Result := Value.CssText;
end;

{ Before: the direction or shape, which stands before the first colour. }
function TCSSGradientValue.StopsText(const Before: UnicodeString): UnicodeString;
var Stop: TCSSGradientColorStop;
begin
  Result := Before;
  for Stop in FStops do
  begin
    if Result <> '' then Result := Result + ', ';
    Result := Result + Joined(TextOf(Stop.Color), TextOf(Stop.Offset));
  end;
end;

{ As in -webkit-gradient(), the form of 2008. }
function TCSSGradientValue.DeprecatedStopsText: UnicodeString;
var Stop: TCSSGradientColorStop; Offset: Double;
begin
  Result := '';
  for Stop in FStops do
  begin
    if not Stop.Offset.GetValueIfKnown(Offset) then Offset := -1;
    if Offset = 0 then Result := Result + ', from(' + Stop.Color.CssText + ')'
    else if Offset = 1 then Result := Result + ', to(' + Stop.Color.CssText + ')'
    else Result := Result + ', color-stop(' + Stop.Offset.CssText + ', ' + Stop.Color.CssText + ')';
  end;
end;

{ TCSSLinearGradientValue }

constructor TCSSLinearGradientValue.Create(FirstX, FirstY, SecondX, SecondY: TCSSValue; Angle: TCSSPrimitiveValue;
  IsRepeating: Boolean; GradientType: TCSSGradientType);
begin
  CreateGradient([FirstX, FirstY, SecondX, SecondY, Angle], GradientType, IsRepeating);
end;

function TCSSLinearGradientValue.GetAngle: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(4));
end;

function IsWord(Value: TCSSValue; ID: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = ID);
end;

{ Three forms: the one of 2008, the one with -webkit- before it, and the one of the standard. They differ in what the
  direction means: with the prefix it is where the gradient begins, in the standard where it goes to. }
function TCSSLinearGradientValue.CssText: UnicodeString;
var Name, Where: UnicodeString;
begin
  if FGradientType = TCSSGradientType.kDeprecatedLinear then
    Exit('-webkit-gradient(linear, ' + FirstX.CssText + ' ' + FirstY.CssText + ', ' + SecondX.CssText + ' ' +
      SecondY.CssText + DeprecatedStopsText + ')');
  Name := 'linear-gradient(';
  if FIsRepeating then Name := 'repeating-' + Name;
  Where := Joined(TextOf(FirstX), TextOf(FirstY));
  if FGradientType = TCSSGradientType.kPrefixedLinear then
  begin
    Name := '-webkit-' + Name;
    if Angle <> nil then Where := Angle.CssText;
    { with a comma even if there is nothing before it }
    if Where = '' then Exit(Name + ', ' + StopsText('') + ')');
    Exit(Name + StopsText(Where) + ')');
  end;
  { downward is how it is without a word }
  if (Angle <> nil) and not ((Angle is TCSSNumericLiteralValue) and
    (TCSSNumericLiteralValue(Angle).ComputeDegrees(nil) = 180)) then
    Where := Angle.CssText
  else if (Where <> '') and not ((FirstX = nil) and IsWord(FirstY, TCSSValueID.kBottom)) then Where := 'to ' + Where
  else Where := '';
  Result := Name + StopsText(Joined(Where, ColorSpaceText)) + ')';
end;

{ TCSSRadialGradientValue }

{ From one circle to another. }
constructor TCSSRadialGradientValue.CreateDeprecated(FirstX, FirstY: TCSSValue; FirstRadius: TCSSPrimitiveValue;
  SecondX, SecondY: TCSSValue; SecondRadius: TCSSPrimitiveValue);
begin
  CreateGradient([FirstX, FirstY, SecondX, SecondY, FirstRadius, SecondRadius, nil, nil, nil, nil],
    TCSSGradientType.kDeprecatedRadial, False);
end;

{ From a point to an ellipse or circle around it. The first and the second point are the same. }
constructor TCSSRadialGradientValue.Create(CenterX, CenterY: TCSSValue; Shape, SizingBehavior: TCSSIdentifierValue;
  HorizontalSize, VerticalSize: TCSSPrimitiveValue; IsRepeating: Boolean; GradientType: TCSSGradientType);
begin
  CreateGradient([CenterX, CenterY, CenterX, CenterY, nil, nil, Shape, SizingBehavior, HorizontalSize, VerticalSize],
    GradientType, IsRepeating);
end;

function TCSSRadialGradientValue.GetLength(Index: LongInt): TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(Index));
end;

procedure TCSSRadialGradientValue.SetLength_(Index: LongInt; Value: TCSSPrimitiveValue);
begin
  SetPart(Index, Value);
end;

function TCSSRadialGradientValue.GetWord(Index: LongInt): TCSSIdentifierValue;
begin
  Result := TCSSIdentifierValue(GetPart(Index));
end;

procedure TCSSRadialGradientValue.SetWord(Index: LongInt; Value: TCSSIdentifierValue);
begin
  SetPart(Index, Value);
end;

{ "at ...", unless it is the center }
function PositionText(X, Y: TCSSValue): UnicodeString;

  function IsDefault(Value: TCSSValue): Boolean;
  begin
    Result := IsWord(Value, TCSSValueID.kCenter) or (Value is TCSSNumericLiteralValue) and
      TCSSNumericLiteralValue(Value).IsPercentage and (TCSSNumericLiteralValue(Value).ComputePercentage(nil) = 50);
  end;

begin
  if (X = nil) and (Y = nil) or IsDefault(X) and IsDefault(Y) then Result := ''
  else Result := 'at ' + Joined(TextOf(X), TextOf(Y));
end;

function TCSSRadialGradientValue.CssText: UnicodeString;
var Name, Where: UnicodeString;
begin
  if FGradientType = TCSSGradientType.kDeprecatedRadial then
    Exit('-webkit-gradient(radial, ' + FirstX.CssText + ' ' + FirstY.CssText + ', ' + FirstRadius.CssText + ', ' +
      SecondX.CssText + ' ' + SecondY.CssText + ', ' + SecondRadius.CssText + DeprecatedStopsText + ')');
  Name := 'radial-gradient(';
  if FIsRepeating then Name := 'repeating-' + Name;
  if FGradientType = TCSSGradientType.kPrefixedRadial then
  begin
    Where := Joined(TextOf(FirstX), TextOf(FirstY));
    if Where = '' then Where := 'center';
    if (Shape <> nil) or (SizingBehavior <> nil) then
    begin
      if Shape <> nil then Where := Where + ', ' + Shape.CssText else Where := Where + ', ellipse';
      if SizingBehavior <> nil then Where := Where + ' ' + SizingBehavior.CssText else Where := Where + ' cover';
    end
    else if (EndHorizontalSize <> nil) and (EndVerticalSize <> nil) then
      Where := Where + ', ' + EndHorizontalSize.CssText + ' ' + EndVerticalSize.CssText;
    Exit('-webkit-' + Name + StopsText(Joined(Where, ColorSpaceText)) + ')');
  end;
  Where := '';
  { an ellipse to the farthest corner is how it is without a word }
  if (Shape <> nil) and (Shape.ValueID <> TCSSValueID.kEllipse) and
    ((SizingBehavior <> nil) or (EndHorizontalSize = nil)) then
    Where := 'circle';
  if (SizingBehavior <> nil) and (SizingBehavior.ValueID <> TCSSValueID.kFarthestCorner) then
    Where := Joined(Where, SizingBehavior.CssText)
  else if EndHorizontalSize <> nil then
    Where := Joined(Joined(Where, EndHorizontalSize.CssText), TextOf(EndVerticalSize));
  Where := Joined(Where, PositionText(FirstX, FirstY));
  Result := Name + StopsText(Joined(Where, ColorSpaceText)) + ')';
end;

{ TCSSConicGradientValue }

constructor TCSSConicGradientValue.Create(X, Y: TCSSValue; FromAngle: TCSSPrimitiveValue; IsRepeating: Boolean);
begin
  CreateGradient([X, Y, FromAngle], TCSSGradientType.kConic, IsRepeating);
end;

function TCSSConicGradientValue.GetFromAngle: TCSSPrimitiveValue;
begin
  Result := TCSSPrimitiveValue(GetPart(2));
end;

function TCSSConicGradientValue.CssText: UnicodeString;
var Name, Where: UnicodeString;
begin
  Name := 'conic-gradient(';
  if FIsRepeating then Name := 'repeating-' + Name;
  Where := '';
  if (FromAngle <> nil) and not ((FromAngle is TCSSNumericLiteralValue) and
    (TCSSNumericLiteralValue(FromAngle).ComputeDegrees(nil) = 0)) then
    Where := 'from ' + FromAngle.CssText;
  Where := Joined(Where, PositionText(X, Y));
  Result := Name + StopsText(Joined(Where, ColorSpaceText)) + ')';
end;

{ TCSSConstantGradientValue }

constructor TCSSConstantGradientValue.Create(Color: TCSSValue);
begin
  CreateGradient([Color], TCSSGradientType.kConstant, False);
end;

function TCSSConstantGradientValue.CssText: UnicodeString;
begin
  Result := Color.CssText;
end;

function TCSSColorImageValue.CssText: UnicodeString;
begin
  Result := 'image(' + Color.CssText + ')';
end;

end.
