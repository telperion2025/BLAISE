{ blink.color - a colour of CSS, in the space of colours that it was written in.
  After Chromium 150's third_party/blink/renderer/platform/graphics/color.h and
  .cc. Copyright (C) 2003, 2004, 2005, 2006, 2008, 2009, 2010, 2011, 2012, 2013
  Apple Inc. All rights reserved. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here:
  - The three numbers and what is missing are arrays, so what is the same for
    all three is written once.
  - Gamut mapping, which is off in Chromium, is left out. }
unit blink.color;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$scopedenums on}

interface

uses blink.optional, blink.string_view, skia.skcms, skia.color;

type
  { $AARRGGBB }
  TRGBA32 = LongWord;

  TColorSpace = (
    { all of these have three numbers from 0 to 1 }
    kSRGB, kSRGBLinear, kDisplayP3, kDisplayP3Linear, kA98RGB, kProPhotoRGB, kRec2020, kRec2100Linear, kXYZD50,
    kXYZD65,
    { lightness, a and b. Lightness is from 0 to 100, and from 0 to 1 in kOklab }
    kLab, kOklab,
    { lightness, chroma, and hue in degrees }
    kLch, kOklch,
    { rgb() and #112233: red, green and blue from 0 to 255 }
    kSRGBLegacy,
    { hue in degrees, and two from 0 to 1 }
    kHSL, kHWB,
    { interpolated in Oklab }
    kNone);

  { which way to go around the circle of hues, from one to the other }
  THueInterpolationMethod = (kShorter, kLonger, kIncreasing, kDecreasing);

  { no value is "none" }
  TColorParam = TOptional<Single>;
  TColorHueMethod = TOptional<THueInterpolationMethod>;
  TMissingComponents = array[0..2] of Boolean;

  PColor = ^TColor;

  { a new one is transparent black }
  TColor = record
  private
    FParams: array[0..2] of Single;
    FAlpha: Single;
    FMissing: TMissingComponents;
    FAlphaIsNone: Boolean;
    FSpace: TColorSpace;
    procedure SetParams(const V: TSkVector3);
    { as red, green and blue from 0 to 1, which may be less or more if the
      colour does not fit }
    function ToSRGB: TSkVector3;
    function SerializeLegacyColorAsCSSColor: UnicodeString;
    { these three are rounded to a byte, as canvas and old code want them }
    function GetRed: LongInt;
    function GetGreen: LongInt;
    function GetBlue: LongInt;
  public
    class operator Initialize(var C: TColor);
    class operator Equal(const A, B: TColor): Boolean;
    class operator NotEqual(const A, B: TColor): Boolean;

    { what is less than 0 is 0, and more than 255 is 255 }
    class function FromRGB(R, G, B: LongInt): TColor; static;
    class function FromRGBA(R, G, B, A: LongInt): TColor; static;
    { of sRGB, from 0 to 1 }
    class function FromRGBAFloat(R, G, B, A: Single): TColor; static;
    class function FromSkColor4f(const C: TSkColor4f): TColor; static;
    class function FromRGBA32(Value: TRGBA32): TColor; static;
    class function FromColorSpace(Space: TColorSpace; const Param0, Param1, Param2, Alpha: TColorParam): TColor;
      overload; static;
    class function FromColorSpace(Space: TColorSpace; const Param0, Param1, Param2: TColorParam): TColor; overload;
      static;
    class function FromHSLA(const H, S, L, A: TColorParam): TColor; static;
    class function FromHWBA(const H, W, B, A: TColorParam): TColor; static;

    { color-mix() of CSS: Percentage, from 0 to 1, is how much there is of the second }
    class function FromColorMix(InterpolationSpace: TColorSpace; const HueMethod: TColorHueMethod;
      const Color1, Color2: TColor; Percentage, AlphaMultiplier: Single): TColor; static;
    class function InterpolateColors(InterpolationSpace: TColorSpace; const HueMethod: TColorHueMethod;
      Color1, Color2: TColor; Percentage: Single): TColor; static;

    { as #rrggbb where that is possible }
    function SerializeAsCanvasColor: UnicodeString;
    function SerializeAsCSSColor: UnicodeString;
    { with the space's name, whichever it is }
    function SerializeInternal: UnicodeString;
    function NameForLayoutTreeAsText: UnicodeString;

    { a name or #rrggbb; transparent and False for all else }
    function SetFromString(const Name: UnicodeString): Boolean;
    function SetNamedColor(const Name: TStringView): Boolean;
    { three, four, six or eight digits without the # }
    class function ParseHexColor(const Digits: TStringView; var Color: TColor): Boolean; static;

    function ToSkColor4f: TSkColor4f;
    function Rgb: TRGBA32;
    function AlphaAsInteger: LongInt;
    function IsFullyTransparent: Boolean;
    function IsOpaque: Boolean;
    function HasNoneParams: Boolean;

    { of kLab, kOklab, kLch, kOklch or kHSL }
    function GetLightness(Space: TColorSpace): Single;
    { for the edges of borders }
    function Light: TColor;
    function Dark: TColor;
    function MakeOpaque: TColor;
    function InvertSRGB: TColor;
    { Source over this }
    function Blend(const Source: TColor): TColor;
    { one that looks the same over white, but is not opaque }
    function BlendWithWhite: TColor;

    { where this one is best interpolated }
    function GetColorInterpolationSpace: TColorSpace;
    procedure ConvertToColorSpace(Space: TColorSpace; ResolveMissing: Boolean = True);
    procedure ConvertToColorSpaceForInterpolation(Space: TColorSpace);
    { calc(NaN) and calc(infinity) become what they stand for }
    procedure ResolveNonFiniteValues;

    { steps of the above, public only for tests }
    function ToXYZD50: TSkVector3;
    procedure ResolveMissingComponents;
    class function HueInterpolation(Value1, Value2, Percentage: Single;
      Method: THueInterpolationMethod): Single; static;
    function GetAnalogousMissingComponents(Space: TColorSpace): TMissingComponents;
    procedure CarryForwardAnalogousMissingComponents(const Missing: TMissingComponents);
    class function SubstituteMissingParameters(var Color1, Color2: TColor): Boolean; static;
    { gives the alpha there was, and leaves 1 }
    function PremultiplyColor: Single;
    procedure UnpremultiplyColor;

    property ColorSpace: TColorSpace read FSpace;
    property Param0: Single read FParams[0];
    property Param1: Single read FParams[1];
    property Param2: Single read FParams[2];
    property Alpha: Single read FAlpha write FAlpha;
    property Param0IsNone: Boolean read FMissing[0];
    property Param1IsNone: Boolean read FMissing[1];
    property Param2IsNone: Boolean read FMissing[2];
    property AlphaIsNone: Boolean read FAlphaIsNone;
    property Red: LongInt read GetRed;
    property Green: LongInt read GetGreen;
    property Blue: LongInt read GetBlue;
  end;

const
  kBlackRGB = TRGBA32($FF000000);
  kWhiteRGB = TRGBA32($FFFFFFFF);
  kDarkGrayRGB = TRGBA32($FF808080);
  kGrayRGB = TRGBA32($FFA0A0A0);
  kLightGrayRGB = TRGBA32($FFC0C0C0);
  kTransparentRGB = TRGBA32($00000000);

  { those of color() }
  kPredefinedColorSpaces = [TColorSpace.kSRGB..TColorSpace.kXYZD65];
  kLightnessFirstColorSpaces = [TColorSpace.kLab..TColorSpace.kOklch];
  kChromaSecondColorSpaces = [TColorSpace.kLch, TColorSpace.kOklch];
  kLegacyColorSpaces = [TColorSpace.kSRGBLegacy..TColorSpace.kHWB];
  kColorSpacesWithHue = [TColorSpace.kLch, TColorSpace.kOklch, TColorSpace.kHSL, TColorSpace.kHWB];

function ColorSpaceToString(Space: TColorSpace): UnicodeString;
{ as it is after "in" }
function SerializeInterpolationSpace(Space: TColorSpace;
  Method: THueInterpolationMethod = THueInterpolationMethod.kShorter): UnicodeString;
{ how unlike two colours are, for choosing the one that is more like a third }
function DifferenceSquared(const A, B: TColor): LongInt;

implementation

uses Math, blink.string_functions, blink.math_functions, blink.length, gfx.color_conversions;

{ the names of CSS in alphabetical order, so that they can be searched in
  halves }
type
  TNamedColor = record
    Name: PWideChar;
    Value: TRGBA32;
  end;

{$I blink.color_names.inc}

const
  kNames: array[TColorSpace] of PWideChar = ('srgb', 'srgb-linear', 'display-p3', 'display-p3-linear', 'a98-rgb',
    'prophoto-rgb', 'rec2020', 'rec2100-linear', 'xyz-d50', 'xyz-d65', 'lab', 'oklab', 'lch', 'oklch', 'rgb', 'hsl',
    'hwb', 'none');
  { with less chroma a colour is gray, and its hue says nothing. Somewhat more than white's 0.0188 }
  kAchromaticChromaThreshold: Single = 0.02;
  kEpsilon: Single = 1e-7;

{ away from 0, as in C }
function RoundAway(Value: Double): Double;
begin
  Result := Int(Value);
  if Abs(Value - Result) >= 0.5 then
    if Value < 0 then Result := Result - 1 else Result := Result + 1;
end;

function ClampInt255(X: LongInt): LongWord;
begin
  if X < 0 then Result := 0
  else if X > 255 then Result := 255
  else Result := X;
end;

{ brings any angle to one from 0 up to 360, also a negative one }
function AngleToUnitCircleDegrees(Angle: Single): Single;
begin
  Result := Fmod(Single(Single(Fmod(Angle, 360)) + Single(360)), 360);
end;

{ to one of 256 steps, each of them as wide as the others }
function QuantizeTo8Bit(V: Single): Single;
const kScale: Single = 255.9999847412109375;
begin
  Result := Single(Trunc(V * kScale)) / Single(255);
end;

{ the matrix and the curve of those that have them }
procedure GetSkColorSpaceParams(Space: TColorSpace; out M: TSkMatrix3x3; out T: TSkTransferFunction);
begin
  { those without a curve of their own count light directly }
  T := kSkTransferLinear;
  case Space of
    TColorSpace.kSRGB, TColorSpace.kDisplayP3: T := kSkTransferSRGB;
    TColorSpace.kA98RGB: T := kSkTransfer2Dot2;
    TColorSpace.kProPhotoRGB: T := kSkTransferProPhotoRGB;
    TColorSpace.kRec2020: T := kSkTransferRec2020;
  end;
  case Space of
    TColorSpace.kSRGB, TColorSpace.kSRGBLinear: M := kSkGamutSRGB;
    TColorSpace.kDisplayP3, TColorSpace.kDisplayP3Linear: M := kSkGamutDisplayP3;
    TColorSpace.kA98RGB: M := kSkGamutAdobeRGB;
    TColorSpace.kProPhotoRGB:
      M := PrimariesToXYZD50(0.7347, 0.2653, 0.1596, 0.8404, 0.0366, 0.0001, 0.34567, 0.35850);
    TColorSpace.kRec2020, TColorSpace.kRec2100Linear: M := kSkGamutRec2020;
    { the space that all the others are brought to }
    TColorSpace.kXYZD50: M := kSkGamutXYZ;
    TColorSpace.kXYZD65: M := AdaptToXYZD50(0.3127, 0.3290);
    else Assert(False, 'this space has no matrix');
  end;
end;

{ --- made from numbers }

{ a record on the stack must not begin with chance values }
class operator TColor.Initialize(var C: TColor);
begin
  C.FParams[0] := 0;
  C.FParams[1] := 0;
  C.FParams[2] := 0;
  C.FAlpha := 0;
  C.FMissing[0] := False;
  C.FMissing[1] := False;
  C.FMissing[2] := False;
  C.FAlphaIsNone := False;
  C.FSpace := TColorSpace.kSRGBLegacy;
end;

{ two that look the same are not equal if they were written in different
  spaces }
class operator TColor.Equal(const A, B: TColor): Boolean;
var I: LongInt;
begin
  if (A.FSpace <> B.FSpace) or (A.FAlphaIsNone <> B.FAlphaIsNone) or (A.FAlpha <> B.FAlpha) then Exit(False);
  for I := 0 to 2 do
    if (A.FMissing[I] <> B.FMissing[I]) or (A.FParams[I] <> B.FParams[I]) then Exit(False);
  Result := True;
end;

class operator TColor.NotEqual(const A, B: TColor): Boolean;
begin
  Result := not (A = B);
end;

procedure TColor.SetParams(const V: TSkVector3);
begin
  FParams[0] := V.Vals[0];
  FParams[1] := V.Vals[1];
  FParams[2] := V.Vals[2];
end;

{ the bytes are kept as numbers, and only the alpha goes from 0 to 1 }
class function TColor.FromRGBA32(Value: TRGBA32): TColor;
var C: TColor;
begin
  C.FParams[0] := (Value shr 16) and $FF;
  C.FParams[1] := (Value shr 8) and $FF;
  C.FParams[2] := Value and $FF;
  C.FAlpha := Single(Value shr 24) / Single(255);
  Result := C;
end;

class function TColor.FromRGB(R, G, B: LongInt): TColor;
begin
  Result := FromRGBA(R, G, B, 255);
end;

class function TColor.FromRGBA(R, G, B, A: LongInt): TColor;
begin
  Result := FromRGBA32(ClampInt255(A) shl 24 or ClampInt255(R) shl 16 or ClampInt255(G) shl 8 or ClampInt255(B));
end;

class function TColor.FromRGBAFloat(R, G, B, A: Single): TColor;
begin
  Result := FromSkColor4f(TSkColor4f.Create(R, G, B, A));
end;

{ may be less than 0 or more than 255, as nothing is cut off here }
class function TColor.FromSkColor4f(const C: TSkColor4f): TColor;
var Color: TColor;
begin
  Color.SetParams(SRGBToSRGBLegacy(C.R, C.G, C.B));
  Color.FAlpha := C.A;
  Result := Color;
end;

{ what is missing has the value 0, and it is remembered that it was "none" }
class function TColor.FromColorSpace(Space: TColorSpace; const Param0, Param1, Param2, Alpha: TColorParam): TColor;
var C: TColor;

  procedure Put(I: LongInt; const Param: TColorParam);
  begin
    C.FMissing[I] := not Param.HasValue;
    C.FParams[I] := Param.ValueOr(0);
  end;

begin
  C.FSpace := Space;
  Put(0, Param0);
  Put(1, Param1);
  Put(2, Param2);
  C.FAlphaIsNone := not Alpha.HasValue;
  { no number stays so }
  C.FAlpha := Alpha.ValueOr(0);
  { alpha is always from 0 to 1, but the other numbers may be anything unless
    they are a lightness or a chroma }
  if C.FAlpha >= 1 then C.FAlpha := 1
  else if C.FAlpha <= 0 then C.FAlpha := 0;
  if (Space in kLightnessFirstColorSpaces) and not IsNan(C.FParams[0]) then
  begin
    C.FParams[0] := StdMax(C.FParams[0], Single(0));
    if Space in [TColorSpace.kLab, TColorSpace.kLch] then C.FParams[0] := StdMin(Single(100), C.FParams[0])
    else C.FParams[0] := StdMin(Single(1), C.FParams[0]);
  end;
  if Space in kChromaSecondColorSpaces then C.FParams[1] := StdMax(C.FParams[1], Single(0));
  Result := C;
end;

class function TColor.FromColorSpace(Space: TColorSpace; const Param0, Param1, Param2: TColorParam): TColor;
begin
  Result := FromColorSpace(Space, Param0, Param1, Param2, Single(1));
end;

class function TColor.FromHSLA(const H, S, L, A: TColorParam): TColor;
begin
  Result := FromColorSpace(TColorSpace.kHSL, H, S, L, A);
end;

class function TColor.FromHWBA(const H, W, B, A: TColorParam): TColor;
begin
  Result := FromColorSpace(TColorSpace.kHWB, H, W, B, A);
end;

{ --- one between two }

class function TColor.FromColorMix(InterpolationSpace: TColorSpace; const HueMethod: TColorHueMethod;
  const Color1, Color2: TColor; Percentage, AlphaMultiplier: Single): TColor;
begin
  Assert((AlphaMultiplier >= 0) and (AlphaMultiplier <= 1));
  Result := InterpolateColors(InterpolationSpace, HueMethod, Color1, Color2, Percentage);
  { percentages that are less than 100 together leave it transparent }
  Result.FAlpha := Result.FAlpha * AlphaMultiplier;
  { these are written as color(srgb ...): https://github.com/mozilla/wg-decisions/issues/1125 }
  if Result.FSpace in kLegacyColorSpaces then Result.ConvertToColorSpace(TColorSpace.kSRGB);
end;

{ the hue is an angle, so there are two ways from one to the other }
class function TColor.HueInterpolation(Value1, Value2, Percentage: Single; Method: THueInterpolationMethod): Single;
var Difference: Single;
begin
  { what comes from Oklab may be below 0 }
  Difference := Value2 - Value1;
  case Method of
    { adds a turn to the smaller one if that makes the way less than half a
      circle }
    THueInterpolationMethod.kShorter:
      if Difference > 180 then Value1 := Value1 + Single(360)
      else if Difference < -180 then Value2 := Value2 + Single(360);
    { or just the other way round }
    THueInterpolationMethod.kLonger:
      if (Difference > 0) and (Difference < 180) then Value1 := Value1 + Single(360)
      else if (Difference > -180) and (Difference <= 0) then Value2 := Value2 + Single(360);
    { always forwards }
    THueInterpolationMethod.kIncreasing:
      if Value2 < Value1 then Value2 := Value2 + Single(360);
    { or always backwards }
    THueInterpolationMethod.kDecreasing:
      if Value1 < Value2 then Value1 := Value1 + Single(360);
  end;
  Result := AngleToUnitCircleDegrees(BlendFloats(Value1, Value2, Percentage));
end;

{ which numbers of the new space stand for the same as those that are "none" in
  this one }
function TColor.GetAnalogousMissingComponents(Space: TColorSpace): TMissingComponents;
const
  kRGBOrXYZ = kPredefinedColorSpaces + [TColorSpace.kSRGBLegacy];
  kLabs = [TColorSpace.kLab, TColorSpace.kOklab];
  kLchs = kChromaSecondColorSpaces;

  function Make(A, B, C: Boolean): TMissingComponents;
  begin
    Result[0] := A;
    Result[1] := B;
    Result[2] := C;
  end;

begin
  Assert(FSpace <> Space);
  Result := Make(False, False, False);
  { red stays red, and so on, so all are the same }
  if (FSpace in kRGBOrXYZ) and (Space in kRGBOrXYZ) or (FSpace in kLabs) and (Space in kLabs) or
    (FSpace in kLchs) and (Space in kLchs) then
    Exit(FMissing);
  if FSpace in kLabs + kLchs then
  begin
    { lightness }
    if Space in kLabs + kLchs then Result := Make(FMissing[0], False, False)
    { the order of the three is turned round between these two }
    else if Space = TColorSpace.kHSL then
      if FSpace in kLabs then Result := Make(False, False, FMissing[0])
      else Result := Make(FMissing[2], FMissing[1], FMissing[0]);
  end
  else if FSpace = TColorSpace.kHSL then
  begin
    if Space in kLchs then Result := Make(FMissing[2], FMissing[1], FMissing[0])
    else if Space in kLabs then Result := Make(FMissing[2], False, False)
    else if Space = TColorSpace.kHWB then Result := Make(FMissing[0], False, False);
  end
  else if FSpace = TColorSpace.kHWB then
  begin
    { hue }
    if Space = TColorSpace.kHSL then Result := Make(FMissing[0], False, False)
    else if Space in kLchs then Result := Make(False, False, FMissing[0]);
  end;
end;

{ puts "none" back after a conversion that made a number of it }
procedure TColor.CarryForwardAnalogousMissingComponents(const Missing: TMissingComponents);
var I: LongInt;
begin
  for I := 0 to 2 do
    if Missing[I] then
    begin
      FParams[I] := 0;
      FMissing[I] := True;
    end;
end;

{ "none" of the one colour is taken from the other, so that this part does not
  change on the way }
class function TColor.SubstituteMissingParameters(var Color1, Color2: TColor): Boolean;

  { if both are "none" it stays, and the mixed colour has it too }
  procedure Substitute(var Value1, Value2: Single; var IsNone1, IsNone2: Boolean);
  begin
    if IsNone1 and not IsNone2 then
    begin
      Value1 := Value2;
      IsNone1 := False;
    end
    else if IsNone2 and not IsNone1 then
    begin
      Value2 := Value1;
      IsNone2 := False;
    end;
  end;

var I: LongInt;
begin
  if Color1.FSpace <> Color2.FSpace then Exit(False);
  for I := 0 to 2 do Substitute(Color1.FParams[I], Color2.FParams[I], Color1.FMissing[I], Color2.FMissing[I]);
  Substitute(Color1.FAlpha, Color2.FAlpha, Color1.FAlphaIsNone, Color2.FAlphaIsNone);
  Result := True;
end;

{ first both in the same space, then multiplied by alpha, then mixed, and then
  divided again }
class function TColor.InterpolateColors(InterpolationSpace: TColorSpace; const HueMethod: TColorHueMethod;
  Color1, Color2: TColor; Percentage: Single): TColor;
var
  Alpha1, Alpha2: Single;
  Params: array[0..2] of TColorParam;
  Alpha: TColorParam;
  Hue, I: LongInt;
  Substituted: Boolean;
begin
  Color1.ConvertToColorSpaceForInterpolation(InterpolationSpace);
  Color2.ConvertToColorSpaceForInterpolation(InterpolationSpace);
  Substituted := SubstituteMissingParameters(Color1, Color2);
  Assert(Substituted);
  Alpha1 := Color1.PremultiplyColor;
  Alpha2 := Color2.PremultiplyColor;
  { which of the three is an angle; -1 for none }
  Hue := -1;
  if InterpolationSpace in [TColorSpace.kHSL, TColorSpace.kHWB] then Hue := 0
  else if InterpolationSpace in kChromaSecondColorSpaces then Hue := 2;
  for I := 0 to 2 do
    { if both do not say, the result does not either }
    if not (Color1.FMissing[I] and Color2.FMissing[I]) then
      if I = Hue then
        Params[I] := HueInterpolation(Color1.FParams[I], Color2.FParams[I], Percentage,
          HueMethod.ValueOr(THueInterpolationMethod.kShorter))
      else Params[I] := BlendFloats(Color1.FParams[I], Color2.FParams[I], Percentage);
  if not (Color1.FAlphaIsNone and Color2.FAlphaIsNone) then Alpha := BlendFloats(Alpha1, Alpha2, Percentage);
  Result := FromColorSpace(InterpolationSpace, Params[0], Params[1], Params[2], Alpha);
  Result.UnpremultiplyColor;
end;

{ the hue is left alone, and all is if there is no alpha: https://www.w3.org/TR/css-color-4/#interpolation }

function TColor.PremultiplyColor: Single;
begin
  Result := FAlpha;
  if FAlphaIsNone then Exit;
  if not (FSpace in [TColorSpace.kHSL, TColorSpace.kHWB]) then FParams[0] := FParams[0] * FAlpha;
  FParams[1] := FParams[1] * FAlpha;
  if not (FSpace in kChromaSecondColorSpaces) then FParams[2] := FParams[2] * FAlpha;
  FAlpha := 1;
end;

{ the way back; with an alpha of 0 there is nothing to divide by }
procedure TColor.UnpremultiplyColor;
begin
  if FAlphaIsNone or (FAlpha = 0) then Exit;
  if not (FSpace in [TColorSpace.kHSL, TColorSpace.kHWB]) then FParams[0] := FParams[0] / FAlpha;
  FParams[1] := FParams[1] / FAlpha;
  if not (FSpace in kChromaSecondColorSpaces) then FParams[2] := FParams[2] / FAlpha;
end;

{ --- from one space to another }

{ most go over XYZ, but some have a shorter way }
function TColor.ToSRGB: TSkVector3;
var Inverse: TSkTransferFunction; V: TSkVector3; I: LongInt;
begin
  case FSpace of
    TColorSpace.kSRGB: Result := TSkVector3.Create(FParams[0], FParams[1], FParams[2]);
    TColorSpace.kSRGBLegacy: Result := SRGBLegacyToSRGB(FParams[0], FParams[1], FParams[2]);
    TColorSpace.kSRGBLinear:
      begin
        { a little wrong, but so it is in Chromium: https://crbug.com/450045076 }
        Inverse := InvertTransferApproximate(kSkTransferSRGB);
        for I := 0 to 2 do Result.Vals[I] := EvaluateTransferApproximate(Inverse, FParams[I]);
      end;
    TColorSpace.kHSL: Result := HSLToSRGB(FParams[0], FParams[1], FParams[2]);
    TColorSpace.kHWB: Result := HWBToSRGB(FParams[0], FParams[1], FParams[2]);
    TColorSpace.kNone: Result := TSkVector3.Create(0, 0, 0);
    else
    begin
      { all others go over XYZ }
      V := ToXYZD50;
      Result := XYZD50ToSRGB(V.Vals[0], V.Vals[1], V.Vals[2]);
    end;
  end;
end;

{ the space in which all colours that can be seen have a place }
function TColor.ToXYZD50: TSkVector3;
var M: TSkMatrix3x3; T: TSkTransferFunction; V: TSkVector3;
begin
  V := TSkVector3.Create(FParams[0], FParams[1], FParams[2]);
  case FSpace of
    TColorSpace.kSRGBLegacy, TColorSpace.kHSL, TColorSpace.kHWB:
      begin
        { those made of red, green and blue go over sRGB }
        V := ToSRGB;
        Result := SRGBToXYZD50(V.Vals[0], V.Vals[1], V.Vals[2]);
      end;
    TColorSpace.kLab, TColorSpace.kLch:
      begin
        { a circle becomes a, b again }
        if FSpace = TColorSpace.kLch then V := LchToLab(FParams[0], FParams[1], FParams[2]);
        Result := LabToXYZD50(V.Vals[0], V.Vals[1], V.Vals[2]);
      end;
    TColorSpace.kOklab, TColorSpace.kOklch:
      begin
        if FSpace = TColorSpace.kOklch then V := LchToLab(FParams[0], FParams[1], FParams[2]);
        Result := OklabToXYZD50(V.Vals[0], V.Vals[1], V.Vals[2]);
      end;
    else
    begin
      { first the curve, so that it counts light, and then the matrix }
      GetSkColorSpaceParams(FSpace, M, T);
      Result := ApplyMatrix(M, ApplyTransfer(T, V));
    end;
  end;
end;

{ but for interpolations, "none" is 0: https://www.w3.org/TR/css-color-4/#missing }
procedure TColor.ResolveMissingComponents;
var I: LongInt;
begin
  for I := 0 to 2 do
    if FMissing[I] then
    begin
      FParams[I] := 0;
      FMissing[I] := False;
    end;
end;

{ ResolveMissing: "none" counts as 0. Else what was there is used }
procedure TColor.ConvertToColorSpace(Space: TColorSpace; ResolveMissing: Boolean);
var M: TSkMatrix3x3; T: TSkTransferFunction; V: TSkVector3;
begin
  if FSpace = Space then Exit;
  if ResolveMissing then ResolveMissingComponents;
  case Space of
    TColorSpace.kSRGB: SetParams(ToSRGB);
    { those with a matrix are done by its opposite }
    TColorSpace.kSRGBLinear..TColorSpace.kXYZD65:
      begin
        GetSkColorSpaceParams(Space, M, T);
        SetParams(ApplyInverseTransfer(T, ApplyInverseMatrix(M, ToXYZD50)));
      end;
    TColorSpace.kLab:
      if FSpace = TColorSpace.kLch then SetParams(LchToLab(FParams[0], FParams[1], FParams[2]))
      else
      begin
        V := ToXYZD50;
        SetParams(XYZD50ToLab(V.Vals[0], V.Vals[1], V.Vals[2]));
      end;
    { what is not said is Oklab: https://www.w3.org/TR/css-color-4/#interpolation-space }
    TColorSpace.kOklab, TColorSpace.kNone:
      if FSpace = TColorSpace.kOklch then SetParams(LchToLab(FParams[0], FParams[1], FParams[2]))
      else if FSpace <> TColorSpace.kOklab then
      begin
        V := ToXYZD50;
        SetParams(XYZD50ToOklab(V.Vals[0], V.Vals[1], V.Vals[2]));
      end;
    TColorSpace.kLch:
      begin
        if FSpace <> TColorSpace.kLab then
        begin
          V := ToXYZD50;
          SetParams(XYZD50ToLab(V.Vals[0], V.Vals[1], V.Vals[2]));
        end;
        SetParams(LabToLch(FParams[0], FParams[1], FParams[2]));
        { the hue counts from 0, and says nothing if there is hardly any
          chroma }
        FParams[2] := AngleToUnitCircleDegrees(FParams[2]);
        if FParams[1] <= kAchromaticChromaThreshold then FMissing[2] := True;
      end;
    TColorSpace.kOklch:
      begin
        if FSpace = TColorSpace.kOklab then SetParams(LabToLch(FParams[0], FParams[1], FParams[2]))
        else
        begin
          V := ToXYZD50;
          V := XYZD50ToOklab(V.Vals[0], V.Vals[1], V.Vals[2]);
          SetParams(LabToLch(V.Vals[0], V.Vals[1], V.Vals[2]));
          FParams[2] := AngleToUnitCircleDegrees(FParams[2]);
        end;
        { so gray is mixed with others without a hue of its own }
        if FParams[1] <= kAchromaticChromaThreshold then FMissing[2] := True;
      end;
    TColorSpace.kSRGBLegacy:
      begin
        V := ToSRGB;
        SetParams(SRGBToSRGBLegacy(V.Vals[0], V.Vals[1], V.Vals[2]));
      end;
    TColorSpace.kHSL:
      begin
        V := ToSRGB;
        SetParams(SRGBToHSL(V.Vals[0], V.Vals[1], V.Vals[2]));
        { gray has no hue }
        if FParams[1] = 0 then FMissing[0] := True;
      end;
    TColorSpace.kHWB:
      begin
        V := ToSRGB;
        SetParams(SRGBToHWB(V.Vals[0], V.Vals[1], V.Vals[2]));
        { white and black together leave no room for a colour }
        if FParams[1] + FParams[2] >= 1 then FMissing[0] := True;
      end;
  end;
  { what was not said is Oklab from now on }
  if Space = TColorSpace.kNone then FSpace := TColorSpace.kOklab else FSpace := Space;
end;

{ keeps "none" where the new space has something that means the same }
procedure TColor.ConvertToColorSpaceForInterpolation(Space: TColorSpace);
var Missing: TMissingComponents;
begin
  { nothing to convert, and "none" stays as it is }
  if FSpace = Space then Exit;
  Missing := GetAnalogousMissingComponents(Space);
  ConvertToColorSpace(Space);
  CarryForwardAnalogousMissingComponents(Missing);
end;

{ old colours are mixed as they always were, and all others in Oklab }
function TColor.GetColorInterpolationSpace: TColorSpace;
begin
  if (FSpace in kLegacyColorSpaces) and not HasNoneParams then Result := TColorSpace.kSRGBLegacy
  else Result := TColorSpace.kOklab;
end;

{ calc() may give what is no number, and that must not be drawn }
procedure TColor.ResolveNonFiniteValues;

  procedure Resolve(var Value: Single; Lowest, Highest: Single);
  begin
    if IsNan(Value) then Value := 0
    else if IsInfinite(Value) then
      if Value < 0 then Value := Lowest else Value := Highest;
  end;

var I: LongInt;
begin
  { what is finite stays, even if it is too much, as it may yet be mixed with another }
  if FSpace in kLightnessFirstColorSpaces then Resolve(FParams[0], 0, 100);
  if (FSpace in kChromaSecondColorSpaces) and IsInfinite(FParams[1]) and (FParams[1] < 0) then FParams[1] := 0;
  for I := 0 to 2 do
    if FSpace = TColorSpace.kSRGBLegacy then Resolve(FParams[I], 0, 1)
    else if IsNan(FParams[I]) then FParams[I] := 0;
  Resolve(FAlpha, 0, 1);
end;

{ --- as numbers }

{ for Skia, which wants sRGB from 0 to 1 }
function TColor.ToSkColor4f: TSkColor4f;
var V: TSkVector3;
begin
  V := ToSRGB;
  Result := TSkColor4f.Create(V.Vals[0], V.Vals[1], V.Vals[2], FAlpha);
end;

{ four bytes in one number }
function TColor.Rgb: TRGBA32;
begin
  Result := ToSkColor4f.ToSkColor;
end;

function TColor.GetRed: LongInt;
begin
  Result := (Rgb shr 16) and $FF;
end;

function TColor.GetGreen: LongInt;
begin
  Result := (Rgb shr 8) and $FF;
end;

function TColor.GetBlue: LongInt;
begin
  Result := Rgb and $FF;
end;

function TColor.AlphaAsInteger: LongInt;
begin
  Result := Round(FAlpha * Single(255));
end;

function TColor.IsFullyTransparent: Boolean;
begin
  Result := FAlpha <= 0;
end;

function TColor.IsOpaque: Boolean;
begin
  Result := FAlpha >= 1;
end;

function TColor.HasNoneParams: Boolean;
begin
  Result := FMissing[0] or FMissing[1] or FMissing[2] or FAlphaIsNone;
end;

{ the squares of the differences, as only their order counts }
function DifferenceSquared(const A, B: TColor): LongInt;
begin
  Result := Sqr(A.Red - B.Red) + Sqr(A.Green - B.Green) + Sqr(A.Blue - B.Blue);
end;

{ --- read }

{ each digit moves the ones before it to the left }
class function TColor.ParseHexColor(const Digits: TStringView; var Color: TColor): Boolean;
var Value: TRGBA32; I: LongInt; C: WideChar;
begin
  if not (Digits.Length in [3, 4, 6, 8]) then Exit(False);
  Value := 0;
  for I := 0 to Digits.Length - 1 do
  begin
    C := Digits[I];
    if not IsAsciiHexDigit(C) then Exit(False);
    Value := Value shl 4 or LongWord(ToAsciiHexValue(C));
    { a short one has each digit twice }
    if Digits.Length <= 4 then Value := Value shl 4 or (Value and $F);
  end;
  { without digits for alpha it is opaque; else alpha is last in the text but
    first in the number }
  if Digits.Length in [3, 6] then Value := Value or $FF000000
  else Value := Value shl 24 or Value shr 8;
  Color := FromRGBA32(Value);
  Result := True;
end;

{ looks in the middle, and goes on in the half where the name must be }
function TColor.SetNamedColor(const Name: TStringView): Boolean;
var First, Last, Middle, C: LongInt;
begin
  First := 0;
  Last := High(kNamedColors);
  while First <= Last do
  begin
    Middle := (First + Last) div 2;
    C := CompareIgnoringAsciiCase(Name, kNamedColors[Middle].Name);
    if C = 0 then
    begin
      Self := FromRGBA32(kNamedColors[Middle].Value);
      Exit(True);
    end;
    if C < 0 then Last := Middle - 1 else First := Middle + 1;
  end;
  { there is no such name }
  Self := FromRGBA32(kTransparentRGB);
  Result := False;
end;

{ a # says that digits follow }
function TColor.SetFromString(const Name: UnicodeString): Boolean;
begin
  if (Name = '') or (Name[1] <> '#') then Result := SetNamedColor(TStringView.Create(Name))
  else Result := ParseHexColor(TStringView.Create(Name).Substring(1), Self);
end;

{ --- written }

function ColorSpaceToString(Space: TColorSpace): UnicodeString;
begin
  Result := kNames[Space];
end;

{ the shorter way need not be said }
function SerializeInterpolationSpace(Space: TColorSpace; Method: THueInterpolationMethod): UnicodeString;
begin
  if Space = TColorSpace.kSRGBLegacy then Space := TColorSpace.kSRGB;
  Result := kNames[Space];
  if Space in kColorSpacesWithHue then
    case Method of
      THueInterpolationMethod.kDecreasing: Result := Result + ' decreasing hue';
      THueInterpolationMethod.kIncreasing: Result := Result + ' increasing hue';
      THueInterpolationMethod.kLonger: Result := Result + ' longer hue';
    end;
end;

{ what is no number has to be written with calc() }
function ColorParamToString(Param: Single; Precision: LongInt = 6): UnicodeString;
begin
  { https://www.w3.org/TR/css-values-4/#calc-serialize }
  if IsNan(Param) then Result := 'calc(NaN)'
  else if IsInfinite(Param) then
    if Param < 0 then Result := 'calc(-infinity)' else Result := 'calc(infinity)'
  else Result := NumberToText(Param, Precision);
end;

{ two digits for one byte }
function HexByte(Value: LongInt; const Digits: UnicodeString): UnicodeString;
begin
  Result := UnicodeString(Digits[Value shr 4 + 1]) + Digits[Value and $F + 1];
end;

{ canvas writes what is opaque as #rrggbb, as it did from the beginning }
function TColor.SerializeAsCanvasColor: UnicodeString;
const kDigits = '0123456789abcdef';
begin
  if IsOpaque and (FSpace in kLegacyColorSpaces) then
    Result := '#' + HexByte(Red, kDigits) + HexByte(Green, kDigits) + HexByte(Blue, kDigits)
  else Result := SerializeAsCSSColor;
end;

{ the same with capital letters, and with alpha if there is one. Tests compare
  that text }
function TColor.NameForLayoutTreeAsText: UnicodeString;
const kDigits = '0123456789ABCDEF';
begin
  if not (FSpace in kLegacyColorSpaces) then Exit(SerializeAsCSSColor);
  Result := '#' + HexByte(Red, kDigits) + HexByte(Green, kDigits) + HexByte(Blue, kDigits);
  if not IsOpaque then Result := Result + HexByte(AlphaAsInteger, kDigits);
end;

{ rgb() or rgba(), as all browsers write old colours }
function TColor.SerializeLegacyColorAsCSSColor: UnicodeString;

  { a whole number from 0 to 255 }
  function Channel(Value: Single): UnicodeString;
  begin
    if IsNan(Value) then Exit(NumberToText(Value));
    Result := NumberToText(RoundAway(StdMax(StdMin(Double(Value), 255.0), 0.0)));
  end;

var V: TSkVector3; AlphaByte: LongInt; Rounded: Single;
begin
  if IsOpaque and not IsInfinite(FAlpha) then Result := 'rgb(' else Result := 'rgba(';
  V := TSkVector3.Create(FParams[0], FParams[1], FParams[2]);
  if FSpace <> TColorSpace.kSRGBLegacy then
  begin
    V := ToSRGB;
    { or exactly a half may come out as 127: https://crbug.com/1425856 }
    V := SRGBToSRGBLegacy(V.Vals[0] + kEpsilon, V.Vals[1] + kEpsilon, V.Vals[2] + kEpsilon);
  end;
  Result := Result + Channel(V.Vals[0]) + ', ' + Channel(V.Vals[1]) + ', ' + Channel(V.Vals[2]);
  if not IsOpaque then
  begin
    { the byte that it is, with two decimals if they give the same byte again, or with three:
      https://www.w3.org/TR/cssom/#serializing-css-values }
    if IsNan(FAlpha) then AlphaByte := 0
    else AlphaByte := Trunc(StdMax(StdMin(RoundAway(Double(Single(FAlpha + kEpsilon)) * 255), 255.0), 0.0));
    Rounded := RoundAway(AlphaByte * 100.0 / 255.0) / 100.0;
    { are two decimals enough to get the same byte back? }
    if RoundAway(Single(Rounded * Single(255))) = AlphaByte then
      Result := Result + ', ' + ColorParamToString(Rounded, 2)
    else
    begin
      Rounded := RoundAway(AlphaByte * 1000.0 / 255.0) / 1000.0;
      Result := Result + ', ' + ColorParamToString(Rounded, 3);
    end;
  end;
  Result := Result + ')';
end;

{ lab() and its kind have functions of their own, all others are written with
  color() }
function TColor.SerializeInternal: UnicodeString;
var I: LongInt;
begin
  if FSpace in kLightnessFirstColorSpaces then Result := kNames[FSpace] + '('
  else Result := 'color(' + kNames[FSpace] + ' ';
  for I := 0 to 2 do
  begin
    if I > 0 then Result := Result + ' ';
    if FMissing[I] then Result := Result + 'none' else Result := Result + ColorParamToString(FParams[I]);
  end;
  if FAlphaIsNone then Result := Result + ' / none'
  else if FAlpha <> 1 then Result := Result + ' / ' + NumberToText(FAlpha);
  Result := Result + ')';
end;

{ old kinds become rgb(), new ones keep their space }
function TColor.SerializeAsCSSColor: UnicodeString;
begin
  if FSpace in kLegacyColorSpaces then Result := SerializeLegacyColorAsCSSColor else Result := SerializeInternal;
end;

{ --- others made from it }

{ a third brighter, but no colour gets more than full }
function TColor.Light: TColor;
var Highest, Factor: Single; I: LongInt;
begin
  { black cannot be made brighter by a factor, so it becomes a dark gray }
  if Self = FromRGBA32(kBlackRGB) then Exit(FromRGB(84, 84, 84));
  Result := Self;
  Result.ConvertToColorSpace(TColorSpace.kSRGB);
  Highest := StdMax(StdMax(Result.FParams[0], Result.FParams[1]), Result.FParams[2]);
  if Highest = 0 then
  { the same if there is nothing but alpha }
  begin
    Result := FromRGB(84, 84, 84);
    Result.FAlpha := FAlpha;
    Exit;
  end;
  { all three by the same factor, so the hue stays }
  Factor := StdMin(Single(1), Single(Highest + Single(0.33))) / Highest;
  for I := 0 to 2 do Result.FParams[I] := QuantizeTo8Bit(Result.FParams[I] * Factor);
end;

{ a third darker }
function TColor.Dark: TColor;
var Highest, Factor: Single; I: LongInt;
begin
  { white has a fixed gray, so that the edges can be seen }
  if Self = FromRGBA32(kWhiteRGB) then Exit(FromRGB(171, 171, 171));
  Result := Self;
  Result.ConvertToColorSpace(TColorSpace.kSRGB);
  Highest := StdMax(StdMax(Result.FParams[0], Result.FParams[1]), Result.FParams[2]);
  if Highest = 0 then Factor := 0
  else Factor := StdMax(Single(0), Single((Highest - Single(0.33)) / Highest));
  for I := 0 to 2 do Result.FParams[I] := QuantizeTo8Bit(Result.FParams[I] * Factor);
end;

function TColor.GetLightness(Space: TColorSpace): Single;
var C: TColor;
begin
  Assert((Space in kLightnessFirstColorSpaces) or (Space = TColorSpace.kHSL));
  C := Self;
  C.ConvertToColorSpace(Space);
  if Space = TColorSpace.kHSL then Result := C.FParams[2] else Result := C.FParams[0];
end;

function TColor.MakeOpaque: TColor;
begin
  Result := Self;
  Result.FAlpha := 1;
end;

{ each of the three becomes 1 minus itself }
function TColor.InvertSRGB: TColor;
var I: LongInt;
begin
  Result := Self;
  Result.ConvertToColorSpace(TColorSpace.kSRGB);
  for I := 0 to 2 do Result.FParams[I] := Single(1) - Result.FParams[I];
end;

{ what is above covers a part, and the rest of what is below shines through }
function TColor.Blend(const Source: TColor): TColor;
var Upper, Lower: TSkColor4f; Rest: Single;
begin
  if IsFullyTransparent or Source.IsOpaque then Exit(Source);
  if Source.IsFullyTransparent then Exit(Self);
  Upper := Source.ToSkColor4f.Premul;
  Lower := ToSkColor4f.Premul;
  Rest := Single(1) - Upper.A;
  Result := FromSkColor4f(TSkColor4f.Create(Lower.R * Rest + Upper.R, Lower.G * Rest + Upper.G,
    Lower.B * Rest + Upper.B, Lower.A * Rest + Upper.A).Unpremul);
end;

{ finds the most transparent colour that still can give this one over white }
function TColor.BlendWithWhite: TColor;

  { what this byte must have been before white was mixed in }
  function Component(C, A: LongInt): LongInt;
  begin
    Result := Trunc(Single(C - (255 - A)) / Single(Single(A) / Single(255)));
  end;

var A, R, G, B: LongInt;
begin
  if not IsOpaque then Exit(Self);
  { from 60% to 80%, until nothing is less than 0 }
  A := 153;
  repeat
    R := Component(Red, A);
    G := Component(Green, A);
    B := Component(Blue, A);
    Result := FromRGBA(R, G, B, A);
    if (R >= 0) and (G >= 0) and (B >= 0) then Exit;
    Inc(A, 17);
  until A > 204;
end;

end.
