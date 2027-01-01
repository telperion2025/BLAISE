{ color_unittest - tests of blink.color and gfx.color_conversions, after Chromium
  150's third_party/blink/renderer/platform/graphics/color_test.cc and
  ui/gfx/color_conversions_unittest.cc. Copyright (C) 2023 Apple Inc. All rights
  reserved, Copyright 2022 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/blink-apple.txt and LICENSE.

  A table and the loop over it are here calls of one procedure. BlinkColor.Read,
  Written and LightAndDark are of this port. }
unit color_unittest;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses Math, blaise.testing, blink.optional, blink.string_view, blink.color, skia.skcms, skia.color,
  gfx.color_conversions;

{ a part of a colour that was not given }
function None: TColorParam;
begin
  Result := TColorParam.None;
end;

function C(Space: TColorSpace; const Param0, Param1, Param2: TColorParam): TColor; overload;
begin
  Result := TColor.FromColorSpace(Space, Param0, Param1, Param2);
end;

function C(Space: TColorSpace; const Param0, Param1, Param2, Alpha: TColorParam): TColor; overload;
begin
  Result := TColor.FromColorSpace(Space, Param0, Param1, Param2, Alpha);
end;

function CreateSRGBColor(R, G, B, A: Single): TColor;
begin
  Result := C(TColorSpace.kSRGB, R, G, B, A);
end;

procedure EXPECT_NEAR(Wanted, Got, Distance: Double; const What: string);
begin
  EXPECT_TRUE(Abs(Wanted - Got) <= Distance, What);
end;

procedure ExpectVectorNear(const Wanted, Got: TSkVector3; Distance0, Distance: Double; const What: string);
begin
  EXPECT_NEAR(Wanted.Vals[0], Got.Vals[0], Distance0, What);
  EXPECT_NEAR(Wanted.Vals[1], Got.Vals[1], Distance, What);
  EXPECT_NEAR(Wanted.Vals[2], Got.Vals[2], Distance, What);
end;

{ the same in every part }
procedure ExpectSame(const Wanted, Got: TColor);
begin
  EXPECT_TRUE(Wanted = Got, string(Wanted.SerializeInternal + ' and ' + Got.SerializeInternal));
end;

{ almost the same, and what is missing must be missing in both }
procedure ExpectColorNear(const Wanted, Got: TColor; Distance: Double = 0.001);
var What: string;
begin
  What := string(Wanted.SerializeInternal + ' and ' + Got.SerializeInternal);
  EXPECT_NEAR(Wanted.Param0, Got.Param0, Distance, What);
  EXPECT_NEAR(Wanted.Param1, Got.Param1, Distance, What);
  EXPECT_NEAR(Wanted.Param2, Got.Param2, Distance, What);
  EXPECT_NEAR(Wanted.Alpha, Got.Alpha, Distance, What);
  EXPECT_TRUE(Wanted.ColorSpace = Got.ColorSpace, What);
  EXPECT_TRUE((Wanted.Param0IsNone = Got.Param0IsNone) and (Wanted.Param1IsNone = Got.Param1IsNone) and
    (Wanted.Param2IsNone = Got.Param2IsNone) and (Wanted.AlphaIsNone = Got.AlphaIsNone), What);
end;

{ the last word is what would be drawn }
procedure ExpectSkColorNear(const Wanted, Got: TSkColor4f; Distance: Double; const What: string);
begin
  EXPECT_NEAR(Wanted.R, Got.R, Distance, What);
  EXPECT_NEAR(Wanted.G, Got.G, Distance, What);
  EXPECT_NEAR(Wanted.B, Got.B, Distance, What);
end;

{ --- color_test.cc }

{ two colours mixed in one space, given by how much of the second there is }
procedure BlinkColor_ColorMixSameColorSpace;

  procedure Check(MixSpace: TColorSpace; const HueMethod: TColorHueMethod; const Left, Right: TColor;
    PercentageRight, AlphaMultiplier: Single; const Wanted: TColor);
  var Mixed: TColor;
  begin
    Mixed := TColor.FromColorMix(MixSpace, HueMethod, Left, Right, PercentageRight, AlphaMultiplier);
    EXPECT_TRUE(Mixed.ColorSpace = MixSpace);
    ExpectSkColorNear(Wanted.ToSkColor4f, Mixed.ToSkColor4f, 0.001, string(Mixed.SerializeInternal));
    EXPECT_NEAR(Wanted.Alpha, Mixed.Alpha, 0.001, 'alpha');
  end;

begin
  Check(TColorSpace.kSRGB, TColorHueMethod.None, CreateSRGBColor(1.0, 0.0, 0.0, 1.0), CreateSRGBColor(0.0, 1.0, 0.0,
    1.0), 0.5, 1.0, CreateSRGBColor(0.5, 0.5, 0.0, 1.0));
  { the colours may come from other spaces }
  Check(TColorSpace.kSRGB, TColorHueMethod.None, C(TColorSpace.kRec2020, 0.7919771358198009, 0.23097568481079767,
    0.07376147493817597, 1.0), C(TColorSpace.kLab, 87.81853633115202, -79.27108223854806, 80.99459785152247, 1.0),
    0.5, 1.0, CreateSRGBColor(0.5, 0.5, 0.0, 1.0));
  { less of both than a whole: it becomes transparent }
  Check(TColorSpace.kSRGB, TColorHueMethod.None, CreateSRGBColor(1.0, 0.0, 0.0, 1.0), CreateSRGBColor(0.0, 1.0, 0.0,
    1.0), 0.25, 0.5, CreateSRGBColor(0.75, 0.25, 0.0, 0.5));
  { the more opaque one counts for more }
  Check(TColorSpace.kSRGB, TColorHueMethod.None, CreateSRGBColor(1.0, 0.0, 0.0, 0.7), CreateSRGBColor(0.0, 1.0, 0.0,
    0.2), 0.75, 1.0, CreateSRGBColor(0.53846, 0.46154, 0.0, 0.325));
end;

{ a part that is missing in one is taken from the other, and in both it stays
  missing }
procedure BlinkColor_ColorMixNone;
var Color1, Color2, Mixed: TColor;
begin
  Color1 := C(TColorSpace.kXYZD50, None, 0.5, None, 1.0);
  Color2 := C(TColorSpace.kXYZD50, None, None, 0.7, 1.0);
  Mixed := TColor.FromColorMix(TColorSpace.kXYZD50, TColorHueMethod.None, Color1, Color2, 0.5, 1.0);
  EXPECT_TRUE(Mixed.Param0IsNone);
  EXPECT_FALSE(Mixed.Param1IsNone);
  EXPECT_TRUE(Mixed.Param1 = Color1.Param1);
  EXPECT_FALSE(Mixed.Param2IsNone);
  EXPECT_TRUE(Mixed.Param2 = Color2.Param2);
end;

{ what lies between two colours, as in an animation or a gradient }
procedure BlinkColor_ColorInterpolation;

  procedure Check(const Color1, Color2: TColor; Space: TColorSpace; const Method: TColorHueMethod; Percentage: Single;
    const Wanted: TColor);
  begin
    ExpectColorNear(Wanted, TColor.InterpolateColors(Space, Method, Color1, Color2, Percentage), 0.01);
  end;

begin
  { a missing part does not change on the way }
  Check(C(TColorSpace.kSRGB, None, 0.12, 0.98, 1.0), C(TColorSpace.kSRGB, 0.62, 0.26, 0.64, 1.0), TColorSpace.kSRGB,
    TColorHueMethod.None, 0.5, C(TColorSpace.kSRGB, 0.62, 0.19, 0.81, 1.0));
  Check(C(TColorSpace.kHSL, None, 0.5, 0.5, 1.0), C(TColorSpace.kHSL, 180.0, 0.1, 0.1, 1.0), TColorSpace.kHSL,
    TColorHueMethod.None, 0.5, C(TColorSpace.kHSL, 180.0, 0.3, 0.3, 1.0));
  Check(C(TColorSpace.kHWB, None, 0.5, 0.5, 1.0), C(TColorSpace.kHWB, 180.0, 0.1, 0.1, 1.0), TColorSpace.kHWB,
    TColorHueMethod.None, 0.5, C(TColorSpace.kHWB, 180.0, 0.3, 0.3, 1.0));
  Check(C(TColorSpace.kSRGB, 0.5, None, 1.0, 1.0), C(TColorSpace.kSRGB, 1.0, 0.5, 0.0, 1.0), TColorSpace.kSRGB,
    TColorHueMethod.None, 0.5, C(TColorSpace.kSRGB, 0.75, 0.5, 0.5, 1.0));
  Check(C(TColorSpace.kSRGB, 0.5, 0.0, 0.0, None), C(TColorSpace.kSRGB, 1.0, 0.5, 1.0, 1.0), TColorSpace.kSRGB,
    TColorHueMethod.None, 0.5, C(TColorSpace.kSRGB, 0.75, 0.25, 0.5, 1.0));
  Check(C(TColorSpace.kSRGB, 0.24, 0.12, 0.98, 0.4), C(TColorSpace.kSRGB, 0.62, 0.26, 0.64, 0.6), TColorSpace.kSRGB,
    TColorHueMethod.None, 0.5, C(TColorSpace.kSRGB, 0.468, 0.204, 0.776, 0.5));
  { the space in which they are mixed decides what is between them }
  Check(C(TColorSpace.kSRGB, 0.76, 0.62, 0.03, 0.4), C(TColorSpace.kDisplayP3, 0.84, 0.19, 0.72, 0.6),
    TColorSpace.kLab, TColorHueMethod.None, 0.5, C(TColorSpace.kLab, 58.873, 51.552, 7.108, 0.5));
  Check(C(TColorSpace.kSRGB, 0.76, 0.62, 0.03, 0.4), C(TColorSpace.kDisplayP3, 0.84, 0.19, 0.72, 0.6),
    TColorSpace.kLch, THueInterpolationMethod.kShorter, 0.5, C(TColorSpace.kLch, 58.873, 81.126, 31.82, 0.5));
end;

{ colours are on a circle, so there are two ways from one to the other }
procedure BlinkColor_HueInterpolation;

  procedure Check(Value1, Value2, Percentage: Single; Method: THueInterpolationMethod; Wanted: Single);
  begin
    EXPECT_NEAR(Wanted, TColor.HueInterpolation(Value1, Value2, Percentage, Method), 0.01, 'hue');
  end;

begin
  Check(60.0, 330.0, 0.0, THueInterpolationMethod.kShorter, 60.0);
  Check(60.0, 330.0, 1.0, THueInterpolationMethod.kShorter, 330.0);
  Check(60.0, 330.0, 0.7, THueInterpolationMethod.kShorter, 357.0);
  Check(60.0, 330.0, 0.0, THueInterpolationMethod.kLonger, 60.0);
  Check(60.0, 330.0, 1.0, THueInterpolationMethod.kLonger, 330.0);
  Check(60.0, 330.0, 0.7, THueInterpolationMethod.kLonger, 249.0);
  Check(60.0, 330.0, 0.0, THueInterpolationMethod.kIncreasing, 60.0);
  Check(60.0, 330.0, 1.0, THueInterpolationMethod.kIncreasing, 330.0);
  Check(60.0, 330.0, 0.7, THueInterpolationMethod.kIncreasing, 249.0);
  Check(60.0, 330.0, 0.0, THueInterpolationMethod.kDecreasing, 60.0);
  Check(60.0, 330.0, 1.0, THueInterpolationMethod.kDecreasing, 330.0);
  Check(60.0, 330.0, 0.7, THueInterpolationMethod.kDecreasing, 357.0);
  Check(60.0, 90.0, 0.0, THueInterpolationMethod.kShorter, 60.0);
  Check(60.0, 90.0, 1.0, THueInterpolationMethod.kShorter, 90.0);
  Check(60.0, 90.0, 0.7, THueInterpolationMethod.kShorter, 81.0);
  Check(60.0, 90.0, 0.0, THueInterpolationMethod.kLonger, 60.0);
  Check(60.0, 90.0, 1.0, THueInterpolationMethod.kLonger, 90.0);
  Check(60.0, 90.0, 0.7, THueInterpolationMethod.kLonger, 189.0);
  Check(60.0, 90.0, 0.0, THueInterpolationMethod.kIncreasing, 60.0);
  Check(60.0, 90.0, 1.0, THueInterpolationMethod.kIncreasing, 90.0);
  Check(60.0, 90.0, 0.7, THueInterpolationMethod.kIncreasing, 81.0);
  Check(60.0, 90.0, 0.0, THueInterpolationMethod.kDecreasing, 60.0);
  Check(60.0, 90.0, 1.0, THueInterpolationMethod.kDecreasing, 90.0);
  Check(60.0, 90.0, 0.7, THueInterpolationMethod.kDecreasing, 189.0);
end;

{ to another space and back, a colour must look the same }
procedure BlinkColor_toSkColor4fValidation;

  procedure Check(Space: TColorSpace; Param0, Param1, Param2: Single);
  const
    kSpaces = [TColorSpace.kXYZD65, TColorSpace.kXYZD50, TColorSpace.kSRGBLinear, TColorSpace.kLab, TColorSpace.kOklab,
      TColorSpace.kLch, TColorSpace.kOklch, TColorSpace.kSRGB, TColorSpace.kSRGBLegacy, TColorSpace.kHSL,
      TColorSpace.kHWB, TColorSpace.kNone];
  var Other: TColorSpace; Color, Converted: TColor;
  begin
    Color := C(Space, Param0, Param1, Param2, 1.0);
    for Other in kSpaces do
    begin
      Converted := Color;
      Converted.ConvertToColorSpace(Other);
      ExpectSkColorNear(Color.ToSkColor4f, Converted.ToSkColor4f, 0.01,
        string(Color.SerializeInternal + ' and ' + Converted.SerializeInternal));
    end;
  end;

begin
  Check(TColorSpace.kSRGB, 1.0, 0.7, 0.2);
  Check(TColorSpace.kSRGBLinear, 1.0, 0.7, 0.2);
  Check(TColorSpace.kDisplayP3, 1.0, 0.7, 0.2);
  Check(TColorSpace.kA98RGB, 1.0, 0.7, 0.2);
  Check(TColorSpace.kProPhotoRGB, 1.0, 0.7, 0.2);
  Check(TColorSpace.kRec2020, 1.0, 0.7, 0.2);
  Check(TColorSpace.kXYZD50, 1.0, 0.7, 0.2);
  Check(TColorSpace.kXYZD65, 1.0, 0.7, 0.2);
  Check(TColorSpace.kLab, 87.82, -79.3, 80.99);
  Check(TColorSpace.kOklab, 0.421, 0.165, -0.1);
  Check(TColorSpace.kLch, 29.69, 56.11, 327.1);
  Check(TColorSpace.kOklch, 0.628, 0.225, 0.126);
  Check(TColorSpace.kSRGBLegacy, 0.7, 0.5, 0.0);
  Check(TColorSpace.kHSL, 4.0, 0.5, 0.0);
  Check(TColorSpace.kHWB, 4.0, 0.5, 0.0);
end;

{ through each space and out again by its numbers }
procedure BlinkColor_ExportAsXYZD50Floats;

  procedure Check(X, Y, Z: Single);
  const
    kSpaces = [TColorSpace.kXYZD65, TColorSpace.kXYZD50, TColorSpace.kSRGBLinear, TColorSpace.kLab, TColorSpace.kOklab,
      TColorSpace.kLch, TColorSpace.kOklch, TColorSpace.kSRGB, TColorSpace.kHSL, TColorSpace.kHWB,
      TColorSpace.kDisplayP3, TColorSpace.kProPhotoRGB, TColorSpace.kRec2020, TColorSpace.kA98RGB];
  var Space: TColorSpace; Color: TColor;
  begin
    for Space in kSpaces do
    begin
      Color := C(TColorSpace.kXYZD50, X, Y, Z, 1.0);
      Color.ConvertToColorSpace(Space);
      { lightness and alpha apart, all must be near what went in }
      ExpectVectorNear(TSkVector3.Create(X, Y, Z), Color.ToXYZD50, 0.01, 0.01, string(Color.SerializeInternal));
    end;
  end;

begin
  Check(0.5, 0.0, 1.0);
  Check(0.6, 0.2, 0.2);
  Check(0.0, 0.0, 0.0);
  Check(1.0, 1.0, 1.0);
end;

{ the parts are multiplied by alpha, but not the angle of a colour, nor what is
  missing }
procedure BlinkColor_Premultiply;

  procedure Check(Color: TColor; const Wanted: TColor);
  begin
    Color.PremultiplyColor;
    ExpectColorNear(Wanted, Color);
  end;

begin
  Check(C(TColorSpace.kSRGB, 0.24, 0.12, 0.98, 0.4), C(TColorSpace.kSRGB, 0.24 * 0.4, 0.12 * 0.4, 0.98 * 0.4, 1.0));
  Check(C(TColorSpace.kSRGB, None, 0.26, 0.64, 0.6), C(TColorSpace.kSRGB, None, 0.26 * 0.6, 0.64 * 0.6, 1.0));
  Check(C(TColorSpace.kSRGB, 0.26, None, 0.64, 0.6), C(TColorSpace.kSRGB, 0.26 * 0.6, None, 0.64 * 0.6, 1.0));
  Check(C(TColorSpace.kSRGB, 0.26, 0.64, None, 0.6), C(TColorSpace.kSRGB, 0.26 * 0.6, 0.64 * 0.6, None, 1.0));
  Check(C(TColorSpace.kSRGB, 1.0, 0.8, 0.0, None), C(TColorSpace.kSRGB, 1.0, 0.8, 0.0, None));
  Check(C(TColorSpace.kLch, 0.24, 0.12, 0.98, 0.4), C(TColorSpace.kLch, 0.24 * 0.4, 0.12 * 0.4, 0.98, 1.0));
  Check(C(TColorSpace.kOklch, 0.24, 0.12, 0.98, 0.4), C(TColorSpace.kOklch, 0.24 * 0.4, 0.12 * 0.4, 0.98, 1.0));
end;

{ the opposite; alpha has to be known for it }
procedure BlinkColor_Unpremultiply;

  procedure Check(Color: TColor; const Wanted: TColor);
  begin
    Color.Alpha := Wanted.Alpha;
    Color.UnpremultiplyColor;
    ExpectColorNear(Wanted, Color);
  end;

begin
  Check(C(TColorSpace.kSRGB, 0.096, 0.048, 0.392, 1.0), C(TColorSpace.kSRGB, 0.24, 0.12, 0.98, 0.4));
  Check(C(TColorSpace.kSRGB, 0.372, 0.156, 0.384, 1.0), C(TColorSpace.kSRGB, 0.62, 0.26, 0.64, 0.6));
  Check(C(TColorSpace.kSRGB, 0.5, 0.4, 0.0, 1.0), C(TColorSpace.kSRGB, 1.0, 0.8, 0.0, 0.5));
end;

{ there and back, to four spaces with more colours than sRGB }
procedure BlinkColor_ConvertToColorSpace;

  procedure Check(Color: TColor; Space: TColorSpace; const Wanted: TColor);
  begin
    Color.ConvertToColorSpace(Space);
    ExpectColorNear(Wanted, Color);
  end;

begin
  Check(C(TColorSpace.kSRGB, 0.25, 0.5, 0.75), TColorSpace.kDisplayP3, C(TColorSpace.kDisplayP3, 0.313084, 0.494041,
    0.730118));
  Check(C(TColorSpace.kDisplayP3, 0.25, 0.5, 0.75), TColorSpace.kSRGB, C(TColorSpace.kSRGB, 0.123874, 0.507355,
    0.771198));
  Check(C(TColorSpace.kSRGB, 0.25, 0.5, 0.75), TColorSpace.kA98RGB, C(TColorSpace.kA98RGB, 0.346851, 0.496124,
    0.736271));
  Check(C(TColorSpace.kA98RGB, 0.25, 0.5, 0.75), TColorSpace.kSRGB, C(TColorSpace.kSRGB, -0.153808, 0.503925,
    0.763874));
  Check(C(TColorSpace.kSRGB, 0.25, 0.5, 0.75), TColorSpace.kProPhotoRGB, C(TColorSpace.kProPhotoRGB, 0.374905,
    0.416401, 0.663692));
  Check(C(TColorSpace.kProPhotoRGB, 0.25, 0.5, 0.75), TColorSpace.kSRGB, C(TColorSpace.kSRGB, -0.510605, 0.612396,
    0.825333));
  Check(C(TColorSpace.kSRGB, 0.25, 0.5, 0.75), TColorSpace.kRec2020, C(TColorSpace.kRec2020, 0.331976, 0.440887,
    0.696358));
  Check(C(TColorSpace.kRec2020, 0.25, 0.5, 0.75), TColorSpace.kSRGB, C(TColorSpace.kSRGB, -0.280102, 0.565536,
    0.79958));
end;

{ what is missing in one space is missing in the other too, if there is
  something like it }
procedure BlinkColor_CarryForwardAnalogousMissingComponents;

  procedure Check(Space: TColorSpace; const Color, Wanted: TColor);
  begin
    ExpectColorNear(Wanted, TColor.InterpolateColors(Space, TColorHueMethod.None, Color, Color, 0), 0.0005);
  end;

begin
  Check(TColorSpace.kXYZD50, C(TColorSpace.kSRGB, None, None, None), C(TColorSpace.kXYZD50, None, None, None));
  Check(TColorSpace.kXYZD50, C(TColorSpace.kSRGB, None, 1, 2), C(TColorSpace.kXYZD50, None, 1.0171882, 3.6346194));
  Check(TColorSpace.kXYZD50, C(TColorSpace.kSRGB, 1, None, 2), C(TColorSpace.kXYZD50, 1.145, None, 3.551));
  Check(TColorSpace.kXYZD50, C(TColorSpace.kSRGB, 1, 2, None), C(TColorSpace.kXYZD50, 2.3440469, 3.7738409, None));
  Check(TColorSpace.kLch, C(TColorSpace.kSRGB, None, None, None), C(TColorSpace.kLch, 0, 0, None));
  Check(TColorSpace.kLab, C(TColorSpace.kSRGB, None, None, None), C(TColorSpace.kLab, 0, 0, 0));
  Check(TColorSpace.kLch, C(TColorSpace.kSRGB, 0, 0, 0), C(TColorSpace.kLch, 0, 0, None));
  Check(TColorSpace.kLab, C(TColorSpace.kLch, None, 0, 0), C(TColorSpace.kLab, None, 0, 0));
  Check(TColorSpace.kOklch, C(TColorSpace.kLch, None, None, None), C(TColorSpace.kOklch, None, None, None));
  Check(TColorSpace.kOklch, C(TColorSpace.kLch, None, 1, 1), C(TColorSpace.kOklch, None, 0.099, 357.811));
  Check(TColorSpace.kLch, C(TColorSpace.kLab, None, 1, 1), C(TColorSpace.kLch, None, 1.414, 45.0));
  Check(TColorSpace.kOklab, C(TColorSpace.kLab, None, None, None), C(TColorSpace.kOklab, None, None, None));
  Check(TColorSpace.kOklab, C(TColorSpace.kLab, None, 0, 0), C(TColorSpace.kOklab, None, 0, 0));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, None, None, None), C(TColorSpace.kHSL, None, None, None));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, 0, 0, None), C(TColorSpace.kHSL, None, 0, 0));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, None, 1, 1), C(TColorSpace.kHSL, 345.488, 1.902, None));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, 1, None, 1), C(TColorSpace.kHSL, 161.869, None, 0.0143));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, None, 1, 1), C(TColorSpace.kHSL, 345.488, 1.902, None));
  Check(TColorSpace.kHSL, C(TColorSpace.kLch, None, 0, 0), C(TColorSpace.kHSL, None, 0, None));
  Check(TColorSpace.kHWB, C(TColorSpace.kHSL, None, None, 0), C(TColorSpace.kHWB, None, 0, 1));
  Check(TColorSpace.kLab, C(TColorSpace.kHSL, None, 0, None), C(TColorSpace.kLab, None, 0, 0));
  Check(TColorSpace.kLch, C(TColorSpace.kHSL, None, None, None), C(TColorSpace.kLch, None, None, None));
  Check(TColorSpace.kLch, C(TColorSpace.kHSL, None, None, 1), C(TColorSpace.kLch, 99.999, None, None));
  Check(TColorSpace.kLch, C(TColorSpace.kHSL, 0, None, 1), C(TColorSpace.kLch, 99.999, None, None));
  Check(TColorSpace.kHSL, C(TColorSpace.kHWB, None, None, 0), C(TColorSpace.kHSL, None, 1, 0.5));
  Check(TColorSpace.kLch, C(TColorSpace.kHWB, None, None, 1), C(TColorSpace.kLch, 0, 0, None));
  Check(TColorSpace.kSRGB, C(TColorSpace.kHWB, None, 1, 0), C(TColorSpace.kSRGB, 1, 1, 1));
end;

{ for drawing, what is missing is 0; only alpha stays missing }
procedure BlinkColor_ResolveMissingComponents;

  procedure Check(Color: TColor; const Wanted: TColor);
  begin
    Color.ResolveMissingComponents;
    ExpectSame(Wanted, Color);
  end;

begin
  Check(C(TColorSpace.kSRGB, None, 0.2, 0.3, 0.4), C(TColorSpace.kSRGB, 0.0, 0.2, 0.3, 0.4));
  Check(C(TColorSpace.kSRGB, 0.1, None, 0.3, 0.4), C(TColorSpace.kSRGB, 0.1, 0.0, 0.3, 0.4));
  Check(C(TColorSpace.kSRGB, 0.1, 0.2, None, 0.4), C(TColorSpace.kSRGB, 0.1, 0.2, 0.0, 0.4));
  Check(C(TColorSpace.kSRGB, 0.1, 0.2, 0.3, None), C(TColorSpace.kSRGB, 0.1, 0.2, 0.3, None));
  Check(C(TColorSpace.kSRGB, None, None, None, None), C(TColorSpace.kSRGB, 0.0, 0.0, 0.0, None));
end;

{ before mixing, each takes what it lacks from the other }
procedure BlinkColor_SubstituteMissingParameters;

  { one with "none" at Missing; 3 is alpha }
  function Make(const Params: array of Single; Missing: LongInt): TColor;
  var I: LongInt; P: array[0..3] of TColorParam;
  begin
    for I := 0 to 3 do
      if I <> Missing then P[I] := Params[I];
    Result := C(TColorSpace.kSRGB, P[0], P[1], P[2], P[3]);
  end;

type
  TFour = array[0..3] of Single;
const
  kFirst: TFour = (0.1, 0.2, 0.3, 0.4);
  kSecond: TFour = (0.5, 0.6, 0.7, 0.8);
var I: LongInt; C1, C2, Copy1, Copy2, Wanted1, Wanted2: TColor; Mixed: TFour;
begin
  for I := 0 to 3 do
  begin
    { missing in one }
    C1 := Make(kFirst, I);
    C2 := Make(kSecond, -1);
    Mixed := kFirst;
    Mixed[I] := kSecond[I];
    Wanted1 := Make(Mixed, -1);
    Wanted2 := C2;
    Copy1 := C1;
    Copy2 := C2;
    EXPECT_TRUE(TColor.SubstituteMissingParameters(C1, C2));
    ExpectSame(Wanted1, C1);
    ExpectSame(Wanted2, C2);
    EXPECT_TRUE(TColor.SubstituteMissingParameters(Copy2, Copy1));
    ExpectSame(Wanted1, Copy1);
    ExpectSame(Wanted2, Copy2);
    { missing in both }
    C1 := Make(kFirst, I);
    C2 := Make(kSecond, I);
    Wanted1 := C1;
    Wanted2 := C2;
    EXPECT_TRUE(TColor.SubstituteMissingParameters(C1, C2));
    ExpectSame(Wanted1, C1);
    ExpectSame(Wanted2, C2);
    EXPECT_TRUE(TColor.SubstituteMissingParameters(C2, C1));
    ExpectSame(Wanted1, C1);
    ExpectSame(Wanted2, C2);
  end;
  { only if both are in the same space }
  C1 := Make(kFirst, -1);
  C2 := C(TColorSpace.kOklab, 0.6, 0.0, 0.1, 0.8);
  EXPECT_FALSE(TColor.SubstituteMissingParameters(C1, C2));
end;

{ a colour that is almost transparent, on top of itself }
procedure BlinkColor_Blend;
const kSmallAlpha: Single = 0.0018;
var Color, Mixed: TColor;
begin
  Color := TColor.FromRGBAFloat(0, 0, 0, kSmallAlpha);
  Mixed := Color.Blend(Color);
  EXPECT_TRUE(Single(kSmallAlpha * (Single(1) - kSmallAlpha) + kSmallAlpha) = Mixed.Alpha);
  EXPECT_TRUE(Mixed.ColorSpace = TColorSpace.kSRGBLegacy);
  EXPECT_TRUE((Mixed.Param0 = 0) and (Mixed.Param1 = 0) and (Mixed.Param2 = 0));
end;

{ --- of this port }

{ the ways to write a colour that are not functions }
procedure BlinkColor_Read;

  procedure Check(const Text, Wanted: UnicodeString);
  var Color: TColor;
  begin
    EXPECT_EQ(Wanted <> '', Color.SetFromString(Text), string(Text));
    { what cannot be read becomes transparent black }
    if Wanted = '' then EXPECT_EQ('rgba(0, 0, 0, 0)', Color.SerializeAsCSSColor)
    else EXPECT_EQ(Wanted, Color.SerializeAsCSSColor);
  end;

begin
  { three digits, four with alpha, and six or eight }
  Check('#123', 'rgb(17, 34, 51)');
  Check('#1234', 'rgba(17, 34, 51, 0.267)');
  Check('#0A141e', 'rgb(10, 20, 30)');
  Check('#0a141e80', 'rgba(10, 20, 30, 0.5)');
  { other lengths and letters are wrong }
  Check('#12', '');
  Check('#12345', '');
  Check('#12g', '');
  Check('', '');
  { names, in which capitals do not matter }
  Check('RebeccaPurple', 'rgb(102, 51, 153)');
  Check('aliceblue', 'rgb(240, 248, 255)');
  Check('yellowgreen', 'rgb(154, 205, 50)');
  Check('transparent', 'rgba(0, 0, 0, 0)');
  Check('blurple', '');
end;

{ how colours are written, in style sheets, for a canvas and for tests }
procedure BlinkColor_Written;
var Color: TColor; Zero: Single;
begin
  EXPECT_EQ('rgb(128, 128, 128)', TColor.FromHSLA(0.0, 0.0, 0.5, 1.0).SerializeAsCSSColor);
  EXPECT_EQ('rgba(0, 255, 0, 0.2)', TColor.FromHWBA(120.0, 0.0, 0.0, 0.2).SerializeAsCSSColor);
  EXPECT_EQ('lab(50 none -3.5 / 0.25)', C(TColorSpace.kLab, 50.0, None, -3.5, 0.25).SerializeAsCSSColor);
  EXPECT_EQ('color(display-p3 0.1 0.2 0.3 / none)', C(TColorSpace.kDisplayP3, 0.1, 0.2, 0.3, None).SerializeAsCSSColor);
  { lightness and chroma have their limits, and so has alpha }
  EXPECT_EQ('oklch(1 0 400)', C(TColorSpace.kOklch, 1.5, -1.0, 400.0, 7.0).SerializeAsCSSColor);
  EXPECT_EQ('#0a141e', TColor.FromRGB(10, 20, 30).SerializeAsCanvasColor);
  EXPECT_EQ('#0A141E', TColor.FromRGB(10, 20, 30).NameForLayoutTreeAsText);
  EXPECT_EQ('#0A141E80', TColor.FromRGBA(10, 20, 30, 128).NameForLayoutTreeAsText);
  EXPECT_EQ('lch longer hue', SerializeInterpolationSpace(TColorSpace.kLch, THueInterpolationMethod.kLonger));
  Zero := 0;
  Color := C(TColorSpace.kSRGB, 1 / Zero, -1 / Zero, Math.NaN);
  { what is no number can only be written as a calculation }
  EXPECT_EQ('color(srgb calc(infinity) calc(-infinity) calc(NaN))', Color.SerializeAsCSSColor);
end;

{ the other sides of a border that looks raised }
procedure BlinkColor_LightAndDark;
begin
  EXPECT_EQ('rgb(84, 84, 84)', TColor.FromRGB(0, 0, 0).Light.SerializeAsCSSColor);
  EXPECT_EQ('rgb(171, 171, 171)', TColor.FromRGB(255, 255, 255).Dark.SerializeAsCSSColor);
  EXPECT_EQ(Int64($FFD40000), Int64(TColor.FromRGB(128, 0, 0).Light.Rgb));
  EXPECT_EQ(Int64($FF2C0000), Int64(TColor.FromRGB(128, 0, 0).Dark.Rgb));
end;

{ --- color_conversions_unittest.cc }

type
  TConversion = function(A, B, C: Single): TSkVector3;

{ one conversion of three numbers, with how far off it may be }
procedure CheckConversion(Convert: TConversion; A, B, C, Wanted0, Wanted1, Wanted2: Single;
  Distance0, Distance: Double);
var What: string;
begin
  Str(A: 0: 4, What);
  ExpectVectorNear(TSkVector3.Create(Wanted0, Wanted1, Wanted2), Convert(A, B, C), Distance0, Distance, What);
end;

{ from here on, known colours: black, white, greys, and some others }
procedure ColorConversions_LabToXYZD50;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(LabToXYZD50, A, B, C, Wanted0, Wanted1, Wanted2, 0.001, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(100.0, 0.0, 0.0, 0.9642, 1.0, 0.8252);
  Check(33.0, 0.0, 0.0, 0.0727, 0.0754, 0.0622);
  Check(66.0, 0.0, 0.0, 0.3406, 0.3532, 0.2915);
  Check(20.0, -35.0, 45.0, 0.0134, 0.0299, -0.0056);
  Check(80.0, -60.0, 70.0, 0.3416, 0.5668, 0.0899);
  Check(35.0, 60.0, 70.0, 0.1690, 0.0850, -0.0051);
  Check(75.0, 45.0, -100.0, 0.6448, 0.4828, 1.7488);
  Check(75.0, 100.0, 80.0, 0.92, 0.4828, 0.0469);
end;

procedure ColorConversions_XYZD50ToLab;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(XYZD50ToLab, A, B, C, Wanted0, Wanted1, Wanted2, 0.1, 0.1);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(0.9642, 1.0, 0.8252, 100.0, 0.0, 0.0);
  Check(0.0727, 0.0754, 0.0622, 33.0, 0.0, 0.0);
  Check(0.3406, 0.3532, 0.2915, 66.0, 0.0, 0.0);
  Check(0.0134, 0.0299, -0.0056, 20.0, -35.0, 45.0);
  Check(0.3416, 0.5668, 0.0899, 80.0, -60.0, 70.0);
  Check(0.1690, 0.0850, -0.0051, 35.0, 60.0, 70.0);
  Check(0.6448, 0.4828, 1.7488, 75.0, 45.0, -100.0);
  Check(0.92, 0.4828, 0.0469, 75.0, 100.0, 80.0);
end;

procedure ColorConversions_LchToLab;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(LchToLab, A, B, C, Wanted0, Wanted1, Wanted2, 0.001, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(89.11, 69.04, 161.5, 89.11, -65.472265155436, 21.906713478207564);
  Check(29.6915239933531, 66.82572352143814, 327.1054738802461, 29.6915239933531, 56.11167248735513,
    -36.292665028011974);
  Check(38.14895894517021, 59.598372928277406, 32.286662896162966, 38.14895894517021, 50.38364171345111,
    31.834803335164764);
  Check(46.27770902748027, 67.9842594463414, 134.3838583288382, 46.27770902748027, -47.55240796497723,
    48.586294664234586);
end;

procedure ColorConversions_LabToLch;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(LabToLch, A, B, C, Wanted0, Wanted1, Wanted2, 0.001, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(100.0, 0.0, 0.0, 100.0, 0.0, 0.0);
  Check(89.11, -65.472265155436, 21.906713478207564, 89.11, 69.04, 161.5);
  Check(29.6915239933531, 56.11167248735513, -36.292665028011974, 29.6915239933531, 66.82572352143814,
    -32.894523620605469);
  Check(38.14895894517021, 50.38364171345111, 31.834803335164764, 38.14895894517021, 59.598372928277406,
    32.286662896162966);
  Check(46.27770902748027, -47.55240796497723, 48.586294664234586, 46.27770902748027, 67.9842594463414,
    134.3838583288382);
end;

procedure ColorConversions_SRGBToXYZD50;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(SRGBToXYZD50, A, B, C, Wanted0, Wanted1, Wanted2, 0.001, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(1.0, 1.0, 1.0, 0.9642956660812443, 1.0000000361162846, 0.8251045485672053);
  Check(0.0, 1.0, 0.0, 0.3851514688337912, 0.7168870538238823, 0.09708128566574631);
  Check(0.6470588235294118, 0.16470588235294117, 0.16470588235294117, 0.1763053229982614, 0.10171766135467991,
    0.024020600356509242);
  Check(1.0, 0.7529411764705882, 0.796078431372549, 0.7245316165924385, 0.6365774485679174, 0.4915583325045292);
end;

procedure ColorConversions_SRGBToHSL;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(SRGBToHSL, A, B, C, Wanted0, Wanted1, Wanted2, 0.01, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(1.0, 1.0, 1.0, 0.0, 0.0, 1.0);
  Check(0.0, 1.0, 0.0, 120.0, 1.0, 0.5);
  Check(0.64706, 0.16471, 0.16471, 0.0, 0.59420, 0.40588);
  Check(0.50196, 0.0, 0.50196, 300.0, 1.0, 0.25098);
  Check(1.0, 0.75294, 0.79608, 349.5238, 1.00, 0.87647);
end;

procedure ColorConversions_SRGBToHWB;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(SRGBToHWB, A, B, C, Wanted0, Wanted1, Wanted2, 0.01, 0.001);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 1.0);
  Check(1.0, 1.0, 1.0, 0.0, 1.0, 0.0);
  Check(0.5, 0.5, 0.5, 0.0, 0.5, 0.5);
  Check(0.0, 1.0, 0.0, 120.0, 0.0, 0.0);
  Check(0.64706, 0.16471, 0.16471, 0.0, 0.16471, 0.35294);
  Check(0.50196, 0.0, 0.50196, 300.0, 0.0, 0.49804);
  Check(1.0, 0.75294, 0.79608, 349.5238, 0.75294, 0.0);
end;

procedure ColorConversions_XYZD50ToSRGB;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(XYZD50ToSRGB, A, B, C, Wanted0, Wanted1, Wanted2, 0.01, 0.01);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(0.9642956660812443, 1.0000000361162846, 0.8251045485672053, 1.0, 1.0, 1.0);
  Check(0.3851514688337912, 0.7168870538238823, 0.09708128566574631, 0.0, 1.0, 0.0);
  Check(0.1763053229982614, 0.10171766135467991, 0.024020600356509242, 0.6470588235294118, 0.16470588235294117,
    0.16470588235294117);
  Check(0.7245316165924385, 0.6365774485679174, 0.4915583325045292, 1.0, 0.7529411764705882, 0.796078431372549);
end;

procedure ColorConversions_HSLToSRGB;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(HSLToSRGB, A, B, C, Wanted0, Wanted1, Wanted2, 0.01, 0.01);
  end;

begin
  Check(0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
  Check(0.0, 0.0, 1.0, 1.0, 1.0, 1.0);
  Check(120.0, 1.0, 0.5, 0.0, 1.0, 0.0);
  Check(0.0, 0.59420, 0.40588, 0.64706, 0.16471, 0.16471);
  Check(300.0, 1.0, 0.25098, 0.50196, 0.0, 0.50196);
  Check(349.5238, 1.00, 0.87647, 1.0, 0.75294, 0.79608);
end;

procedure ColorConversions_HWBToSRGB;

  procedure Check(A, B, C, Wanted0, Wanted1, Wanted2: Single);
  begin
    CheckConversion(HWBToSRGB, A, B, C, Wanted0, Wanted1, Wanted2, 0.01, 0.01);
  end;

begin
  Check(0.0, 0.0, 1.0, 0.0, 0.0, 0.0);
  Check(0.0, 1.0, 0.0, 1.0, 1.0, 1.0);
  Check(0.0, 0.5, 0.5, 0.5, 0.5, 0.5);
  Check(5.0, 0.5, 0.5, 0.5, 0.5, 0.5);
  Check(120.0, 0.0, 0.0, 0.0, 1.0, 0.0);
  Check(0.0, 0.16471, 0.35294, 0.64706, 0.16471, 0.16471);
  Check(300.0, 0.0, 0.49804, 0.50196, 0.0, 0.50196);
  Check(349.5238, 0.75294, 0.0, 1.0, 0.75294, 0.79608);
end;

procedure RegisterTests;
begin
  TEST('BlinkColor', 'ColorMixSameColorSpace', BlinkColor_ColorMixSameColorSpace);
  TEST('BlinkColor', 'ColorMixNone', BlinkColor_ColorMixNone);
  TEST('BlinkColor', 'ColorInterpolation', BlinkColor_ColorInterpolation);
  TEST('BlinkColor', 'HueInterpolation', BlinkColor_HueInterpolation);
  TEST('BlinkColor', 'toSkColor4fValidation', BlinkColor_toSkColor4fValidation);
  TEST('BlinkColor', 'ExportAsXYZD50Floats', BlinkColor_ExportAsXYZD50Floats);
  TEST('BlinkColor', 'Premultiply', BlinkColor_Premultiply);
  TEST('BlinkColor', 'Unpremultiply', BlinkColor_Unpremultiply);
  TEST('BlinkColor', 'ConvertToColorSpace', BlinkColor_ConvertToColorSpace);
  TEST('BlinkColor', 'CarryForwardAnalogousMissingComponents', BlinkColor_CarryForwardAnalogousMissingComponents);
  TEST('BlinkColor', 'ResolveMissingComponents', BlinkColor_ResolveMissingComponents);
  TEST('BlinkColor', 'SubstituteMissingParameters', BlinkColor_SubstituteMissingParameters);
  TEST('BlinkColor', 'Blend', BlinkColor_Blend);
  TEST('BlinkColor', 'Read', BlinkColor_Read);
  TEST('BlinkColor', 'Written', BlinkColor_Written);
  TEST('BlinkColor', 'LightAndDark', BlinkColor_LightAndDark);
  TEST('ColorConversions', 'LabToXYZD50', ColorConversions_LabToXYZD50);
  TEST('ColorConversions', 'XYZD50ToLab', ColorConversions_XYZD50ToLab);
  TEST('ColorConversions', 'LchToLab', ColorConversions_LchToLab);
  TEST('ColorConversions', 'LabToLch', ColorConversions_LabToLch);
  TEST('ColorConversions', 'SRGBToXYZD50', ColorConversions_SRGBToXYZD50);
  TEST('ColorConversions', 'SRGBToHSL', ColorConversions_SRGBToHSL);
  TEST('ColorConversions', 'SRGBToHWB', ColorConversions_SRGBToHWB);
  TEST('ColorConversions', 'XYZD50ToSRGB', ColorConversions_XYZD50ToSRGB);
  TEST('ColorConversions', 'HSLToSRGB', ColorConversions_HSLToSRGB);
  TEST('ColorConversions', 'HWBToSRGB', ColorConversions_HWBToSRGB);
end;

end.
