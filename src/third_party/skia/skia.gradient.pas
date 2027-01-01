{ skia.gradient - colours that go over into each other: along a line, from the middle of a
  circle, around a point, and from one circle to another. After
  include/effects/SkGradient.h and src/shaders/gradients/ of the Skia that is in Chromium 150.
  Copyright 2006 The Android Open Source Project, Copyright 2012 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: the colours that are given are always sRGB, and so is the
  picture; the interpolations with gamut mapping, which Chromium does not use, are left
  out. }
unit skia.gradient;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.color, skia.matrix, skia.rect, skia.shader;

type
  { which numbers go over into each other }
  TSkInterpolationSpace = (kSkInterpolateSRGB, kSkInterpolateSRGBLinear, kSkInterpolateLab,
    kSkInterpolateOKLab, kSkInterpolateLCH, kSkInterpolateOKLCH, kSkInterpolateHSL,
    kSkInterpolateHWB, kSkInterpolateDisplayP3, kSkInterpolateRec2020,
    kSkInterpolateProphotoRGB, kSkInterpolateA98RGB);
  { which way round }
  TSkHueMethod = (kSkHueShorter, kSkHueLonger, kSkHueIncreasing, kSkHueDecreasing);

  TSkGradient = record
    Colors: array of TSkColor4f;
    { from 0 to 1; if there are none, they are as far from each other }
    Positions: array of Single;
    TileMode: TSkTileMode;
    { the colours are multiplied by alpha first }
    InPremul: Boolean;
    Space: TSkInterpolationSpace;
    HueMethod: TSkHueMethod;
  end;

{ Local may be nil. Each gives nil if it can't be made }
function SkMakeLinearGradient(const Start, Finish: TSkPoint; const Gradient: TSkGradient;
  Local: PSkMatrix = nil): ISkShader;
function SkMakeRadialGradient(const Center: TSkPoint; Radius: Single; const Gradient: TSkGradient;
  Local: PSkMatrix = nil): ISkShader;
{ angles in degrees }
function SkMakeSweepGradient(const Center: TSkPoint; StartAngle, EndAngle: Single;
  const Gradient: TSkGradient; Local: PSkMatrix = nil): ISkShader;
function SkMakeTwoPointConicalGradient(const Start: TSkPoint; StartRadius: Single;
  const Finish: TSkPoint; EndRadius: Single; const Gradient: TSkGradient;
  Local: PSkMatrix = nil): ISkShader;

implementation

uses base.content_hash, Math, libm.singles, skia.color_space, skia.raster_pipeline, skia.skcms;

const
  { a length less than this is none }
  kDegenerate: Single = 1 / 32768;
  kDegreesPerRadian: Single = 180 / 3.1415927410125732;

type
  TColors = array of TSkColor4f;
  TSingles = array of Single;

  TSkGradientShader = class(TSkShader)
  private
    FColors: TColors;
    { nil if the stops are as far from each other }
    FPositions: TSingles;
    FTileMode: TSkTileMode;
    FInPremul: Boolean;
    FSpace: TSkInterpolationSpace;
    FHueMethod: TSkHueMethod;
    FPointsToUnit: TSkMatrix;
    FFirstIsImplicit, FLastIsImplicit, FColorsAreOpaque: Boolean;
    function PositionOf(Index: LongInt): Single;
    { the colours as they go over into each other }
    procedure Transform(Arena: TSkPipelineArena; out Colors: TColors; out Positions: TSingles);
    procedure AppendToDst(var P: TSkRasterPipeline);
  protected
    { from a place in the unit space to a number, where 0 is the first colour }
    procedure AppendGradientStages(var P, Post: TSkRasterPipeline); virtual; abstract;
  public
    procedure AddTo(var Hash: TContentHash); override;
    constructor Create(const Gradient: TSkGradient; const PointsToUnit: TSkMatrix);
    function IsOpaque: Boolean; override;
    function AsLuminanceColor(out C: TSkColor4f): Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  { along a line }
  TSkLinearGradient = class(TSkGradientShader)
  protected
    procedure AppendGradientStages(var P, Post: TSkRasterPipeline); override;
  end;

  { from the middle of a circle }
  TSkRadialGradient = class(TSkGradientShader)
  protected
    procedure AppendGradientStages(var P, Post: TSkRasterPipeline); override;
  end;

  { round a point }
  TSkSweepGradient = class(TSkGradientShader)
  private
    FBias, FScale: Single;
  protected
    procedure AppendGradientStages(var P, Post: TSkRasterPipeline); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  { three different ways of computing the third kind }
  TConicalKind = (kConicalRadial, kConicalStrip, kConicalFocal);

  { of two circles, seen from the point where the lines along both of them meet }
  TFocalData = record
    R1, FocalX: Single;
    IsSwapped: Boolean;
    function Prepare(Radius0, Radius1: Single; var Matrix: TSkMatrix): Boolean;
    function IsFocalOnCircle: Boolean;
    function IsWellBehaved: Boolean;
    function IsNativelyFocal: Boolean;
  end;

  { between two circles }
  TSkConicalGradient = class(TSkGradientShader)
  private
    FKind: TConicalKind;
    FRadius1, FRadius2, FCenterDistance: Single;
    FFocal: TFocalData;
  protected
    procedure AppendGradientStages(var P, Post: TSkRasterPipeline); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function IsOpaque: Boolean; override;
  end;

{ of red, green and blue }
function LeastOf(A, B, C: Single): Single;
begin
  Result := Min(A, Min(B, C));
end;

function MostOf(A, B, C: Single): Single;
begin
  Result := Max(A, Max(B, C));
end;

{ ---- from sRGB, or light, or XYZ to what is interpolated ------------------------------ }

type
  { IsPowerless: there is no hue }
  TConvert = function(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;

function SRGBToHSL(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
var High, Low, Hue, Sat, Light, D: Single;
begin
  { the usual way: from the largest and the smallest of the three }
  High := MostOf(C.R, C.G, C.B);
  Low := LeastOf(C.R, C.G, C.B);
  Hue := 0;
  Sat := 0;
  Light := Single(Low + High) / Single(2);
  D := High - Low;
  if D <> 0 then
  begin
    { how far from grey }
    if (Light <> 0) and (Light <> 1) then Sat := Single(High - Light) / Min(Light, Single(Single(1) - Light));
    { which of the three is the largest says in which part of the circle it is }
    if High = C.R then
    begin
      Hue := Single(C.G - C.B) / D;
      if C.G < C.B then Hue := Hue + Single(6);
    end
    else if High = C.G then Hue := Single(C.B - C.R) / D + Single(2)
    else Hue := Single(C.R - C.G) / D + Single(4);
    Hue := Hue * Single(60);
  end;
  { grey has no hue }
  if Sat = 0 then IsPowerless := True;
  Result := TSkColor4f.Create(Hue, Sat * Single(100), Light * Single(100), C.A);
end;

function SRGBToHWB(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
begin
  Result := SRGBToHSL(C, IsPowerless);
  { how much white, and how much black }
  Result.G := LeastOf(C.R, C.G, C.B) * Single(100);
  Result.B := Single(Single(1) - MostOf(C.R, C.G, C.B)) * Single(100);
end;

{ Lab: brightness, and two colours against each other }
function XYZD50ToLab(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
const
  kX: Single = 0.3457;
  kY: Single = 0.3585;
  kE: Single = 216 / 24389;
  kK: Single = 24389 / 27;
var FX, FY, FZ: Single;

  function F(V: Single): Single;
  begin
    { dark colours follow a line, all others a root }
    if V > kE then Result := CbrtF(V) else Result := Single(kK * V + Single(16)) / Single(116);
  end;

begin
  { compared with white }
  FX := F(C.R / Single(kX / kY));
  FY := F(C.G);
  FZ := F(C.B / Single(Single(Single(Single(1) - kX) - kY) / kY));
  Result := TSkColor4f.Create(Single(116) * FY - Single(16), Single(500) * Single(FX - FY),
    Single(200) * Single(FY - FZ), C.A);
end;

{ to hue, chroma and lightness }
function ToHCL(const Lab: TSkColor4f; LeastChroma: Single; var IsPowerless: Boolean): TSkColor4f;
var Hue, Chroma: Single;
begin
  { the angle around the grey middle, and how far from there }
  Hue := Atan2F(Lab.B, Lab.G) * kDegreesPerRadian;
  Chroma := Sqrt(Single(Lab.G * Lab.G + Lab.B * Lab.B));
  if Chroma <= LeastChroma then IsPowerless := True;
  { from 0 to 360 }
  if not (Hue >= 0) then Hue := Hue + Single(360);
  Result := TSkColor4f.Create(Hue, Chroma, Lab.R, Lab.A);
end;

function XYZD50ToHCL(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
begin
  Result := ToHCL(XYZD50ToLab(C, IsPowerless), 1e-2, IsPowerless);
end;

function LinearSRGBToOKLab(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
var L, M, S: Single;
begin
  { to the three kinds of light that an eye sees, and from there to numbers that look even }
  L := CbrtF(Single(0.4122214708) * C.R + Single(0.5363325363) * C.G + Single(0.0514459929) * C.B);
  M := CbrtF(Single(0.2119034982) * C.R + Single(0.6806995451) * C.G + Single(0.1073969566) * C.B);
  S := CbrtF(Single(0.0883024619) * C.R + Single(0.2817188376) * C.G + Single(0.6299787005) * C.B);
  { the numbers are those of its inventor }
  Result.R := Single(0.2104542553) * L + Single(0.7936177850) * M - Single(0.0040720468) * S;
  Result.G := Single(1.9779984951) * L - Single(2.4285922050) * M + Single(0.4505937099) * S;
  Result.B := Single(0.0259040371) * L + Single(0.7827717662) * M - Single(0.8086757660) * S;
  Result.A := C.A;
end;

{ the same with a hue }
function LinearSRGBToOKHCL(const C: TSkColor4f; var IsPowerless: Boolean): TSkColor4f;
begin
  Result := ToHCL(LinearSRGBToOKLab(C, IsPowerless), 1e-6, IsPowerless);
end;

{ the space whose numbers are taken, or turned into others }
function IntermediateSpace(Space: TSkInterpolationSpace): TSkColorSpace;
begin
  case Space of
    { which of them it is based on, and with which curve }
    kSkInterpolateSRGBLinear, kSkInterpolateOKLab, kSkInterpolateOKLCH:
      Result := TSkColorSpace.SRGBLinear;
    kSkInterpolateLab, kSkInterpolateLCH:
      Result := TSkColorSpace.Create(kSkTransferLinear, kSkGamutXYZ);
    kSkInterpolateDisplayP3:
      Result := TSkColorSpace.Create(kSkTransferSRGB, kSkGamutDisplayP3);
    kSkInterpolateRec2020:
      Result := TSkColorSpace.Create(kSkTransferRec2020, kSkGamutRec2020);
    kSkInterpolateProphotoRGB:
      Result := TSkColorSpace.Create(kSkTransferProPhotoRGB, PrimariesToXYZD50(0.7347, 0.2653,
        0.1596, 0.8404, 0.0366, 0.0001, 0.34567, 0.35850));
    kSkInterpolateA98RGB:
      Result := TSkColorSpace.Create(kSkTransfer2Dot2, kSkGamutAdobeRGB);
  else
    Result := TSkColorSpace.SRGB;
  end;
end;

{ ---- TSkGradientShader ------------------------------------------------------------- }

{ colours without places are spread evenly }
constructor TSkGradientShader.Create(const Gradient: TSkGradient; const PointsToUnit: TSkMatrix);
var
  Given, I, J, Start, Count, Kept: LongInt; Previous, Current, Step: Single;
  IsUniform, IsDouble: Boolean;
begin
  inherited Create;
  FPointsToUnit := PointsToUnit;
  FTileMode := Gradient.TileMode;
  FInPremul := Gradient.InPremul;
  FSpace := Gradient.Space;
  FHueMethod := Gradient.HueMethod;
  { as it was given }
  Given := Length(Gradient.Colors);
  Count := Given;
  if Gradient.Positions <> nil then
  begin
    { a first or last colour that is not at the end is repeated there }
    FFirstIsImplicit := Gradient.Positions[0] > 0;
    FLastIsImplicit := Gradient.Positions[Given - 1] <> 1;
    Inc(Count, Ord(FFirstIsImplicit) + Ord(FLastIsImplicit));
  end;
  SetLength(FColors, Count);
  FColorsAreOpaque := True;
  FColors[0] := Gradient.Colors[0];
  for I := 0 to Given - 1 do
  begin
    { one further if one was put before }
    FColors[I + Ord(FFirstIsImplicit)] := Gradient.Colors[I];
    FColorsAreOpaque := FColorsAreOpaque and (Gradient.Colors[I].A = 1);
  end;
  FColors[Count - 1] := Gradient.Colors[Given - 1];
  { without positions they are evenly apart }
  if Gradient.Positions = nil then Exit;

  { all of them in order, and from 0 to 1 }
  SetLength(FPositions, Count);
  Previous := 0;
  FPositions[0] := 0;
  J := 1;
  Start := Ord(not FFirstIsImplicit);
  IsUniform := True;
  Step := Gradient.Positions[Start] - Previous;
  for I := Start to Given + Ord(FLastIsImplicit) - 1 do
  begin
    { the one that was put at the end }
    Current := 1;
    if I <> Given then
    begin
      { no position may go back }
      Current := Max(Previous, Min(Gradient.Positions[I], Single(1)));
      if (Current = 1) and FLastIsImplicit then FLastIsImplicit := False;
    end;
    { if all steps are as wide, no positions are needed }
    IsUniform := IsUniform and SkNearlyEqual(Step, Current - Previous);
    FPositions[J] := Current;
    Inc(J);
    Previous := Current;
  end;
  if IsUniform then
  begin
    FPositions := nil;
    Exit;
  end;

  { of stops at the same place only the first and the last one matter }
  I := 0;
  Kept := 0;
  for J := 1 to Count do
    { a new place begins, so the last one is complete }
    if (J = Count) or (FPositions[I] <> FPositions[J]) then
    begin
      IsDouble := J - I > 1;
      { when the colours repeat, nothing is seen of what is before 0 or after 1 }
      if not (IsDouble and (FTileMode <> kSkTileClamp) and (FPositions[I] = 0)) then
      begin
        FPositions[Kept] := FPositions[I];
        FColors[Kept] := FColors[I];
        Inc(Kept);
      end;
      if IsDouble and not ((FTileMode <> kSkTileClamp) and (FPositions[J - 1] = 1)) then
      begin
        FPositions[Kept] := FPositions[J - 1];
        FColors[Kept] := FColors[J - 1];
        Inc(Kept);
      end;
      I := J;
    end;
  { those that are not needed are gone }
  SetLength(FPositions, Kept);
  SetLength(FColors, Kept);
end;

{ one colour for all, for finding out how light text on it has to be }
function TSkGradientShader.AsLuminanceColor(out C: TSkColor4f): Boolean;
var
  I: LongInt;
  Scale: Single;
begin
  C := Default(TSkColor4f);
  { the mean of all }
  for I := 0 to High(FColors) do
  begin
    C.R := C.R + FColors[I].R;
    C.G := C.G + FColors[I].G;
    C.B := C.B + FColors[I].B;
  end;
  Scale := Single(1) / Length(FColors);
  C.R := C.R * Scale;
  C.G := C.G * Scale;
  C.B := C.B * Scale;
  C.A := 1;
  Result := True;
end;

{ beyond a gradient that ends there is nothing }
function TSkGradientShader.IsOpaque: Boolean;
begin
  Result := FColorsAreOpaque and (FTileMode <> kSkTileDecal);
end;

function TSkGradientShader.PositionOf(Index: LongInt): Single;
begin
  { as given, or evenly apart }
  if FPositions <> nil then Result := FPositions[Index]
  else Result := Single(Index) / Single(Length(FColors) - 1);
end;

{ the colours in the space in which they are mixed }
procedure TSkGradientShader.Transform(Arena: TSkPipelineArena; out Colors: TColors;
  out Positions: TSingles);
var
  P: TSkRasterPipeline; Memory: PSkMemoryContext; Convert: TConvert;
  IsPowerless: array of Boolean; AnyPowerless, IsPolar: Boolean;
  Old: TColors; I, Count: LongInt; Delta, Turn, H1, H2: Single;

  { one more, with the hue from another one }
  procedure Add(const Color, HueFrom: TSkColor4f);
  var C: TSkColor4f;
  begin
    { the colour of the one with the hue of the other }
    C := Color;
    C.R := HueFrom.R;
    Colors[Count] := C;
    Positions[Count] := PositionOf(I);
    Inc(Count);
  end;

begin
  { first into the space it goes over in }
  Colors := Copy(FColors);
  Positions := FPositions;
  Count := Length(Colors);
  P := TSkRasterPipeline.Create(Arena);
  Memory := Arena.Alloc(SizeOf(TSkMemoryContext));
  Memory.Pixels := @Colors[0];
  P.Append(TSkPipelineOp.LoadF32, Memory);
  SkAppendColorSpaceSteps(P, TSkColorSpace.SRGB, kSkUnpremul, IntermediateSpace(FSpace), kSkUnpremul);
  P.Append(TSkPipelineOp.StoreF32, Memory);
  P.Run(0, 0, Count, 1);

  { some have to be turned into other numbers after that }
  Convert := nil;
  case FSpace of
    kSkInterpolateHSL: Convert := @SRGBToHSL;
    kSkInterpolateHWB: Convert := @SRGBToHWB;
    kSkInterpolateLab: Convert := @XYZD50ToLab;
    kSkInterpolateLCH: Convert := @XYZD50ToHCL;
    kSkInterpolateOKLab: Convert := @LinearSRGBToOKLab;
    kSkInterpolateOKLCH: Convert := @LinearSRGBToOKHCL;
  end;
  AnyPowerless := False;
  IsPowerless := nil;
  SetLength(IsPowerless, Count);
  { one after the other }
  if Assigned(Convert) then
    for I := 0 to Count - 1 do
    begin
      Colors[I] := Convert(Colors[I], IsPowerless[I]);
      AnyPowerless := AnyPowerless or IsPowerless[I];
    end;

  { a colour without a hue takes those of its neighbours, and stands there twice }
  if AnyPowerless then
  begin
    Old := Copy(Colors);
    Positions := nil;
    SetLength(Colors, Length(Old) * 2);
    SetLength(Positions, Length(Old) * 2);
    Count := 0;
    for I := 0 to High(Old) do
      if not IsPowerless[I] then Add(Old[I], Old[I])
      else
      begin
        if I <> 0 then Add(Old[I], Old[I - 1]);
        if I <> High(Old) then Add(Old[I], Old[I + 1]);
      end;
    SetLength(Colors, Count);
    SetLength(Positions, Count);
  end;

  { a hue can go round two ways }
  if FSpace in [kSkInterpolateLCH, kSkInterpolateOKLCH, kSkInterpolateHSL, kSkInterpolateHWB] then
  begin
    { a hue is an angle, so there are two ways from one to the next }
    Delta := 0;
    for I := 0 to Count - 2 do
    begin
      { each hue is seen from the one before, which may have been turned }
      H1 := Colors[I].R;
      H2 := Colors[I + 1].R + Delta;
      { how far this one and all after it are turned }
      Turn := 0;
      case FHueMethod of
        kSkHueShorter:
          if H2 - H1 > 180 then Turn := -360 else if H2 - H1 < -180 then Turn := 360;
        kSkHueLonger:
          if ((I = 0) and FFirstIsImplicit) or ((I = Count - 2) and FLastIsImplicit) then
            { these two are the same colour }
          else if (0 < H2 - H1) and (H2 - H1 < 180) then Turn := -360
          else if (-180 < H2 - H1) and (H2 - H1 <= 0) then Turn := 360;
        kSkHueIncreasing:
          if H2 < H1 then Turn := 360;
        kSkHueDecreasing:
          if H1 < H2 then Turn := -360;
      end;
      Colors[I + 1].R := H2 + Turn;
      Delta := Delta + Turn;
    end;
  end;

  { a hue is not multiplied }
  if FInPremul then
    for I := 0 to Count - 1 do
      with Colors[I] do
      begin
        if not (FSpace in [kSkInterpolateHSL, kSkInterpolateHWB, kSkInterpolateLCH, kSkInterpolateOKLCH]) then
          R := R * A;
        G := G * A;
        B := B * A;
      end;
end;

{ all four numbers }
function IsSameColor(const A, B: TSkColor4f): Boolean;
begin
  Result := (A.R = B.R) and (A.G = B.G) and (A.B = B.B) and (A.A = B.A);
end;

{ the steps that turn a number from 0 to 1 into a colour }
procedure AppendFill(var P: TSkRasterPipeline; const Colors: TColors; const Positions: TSingles);
var
  Two: PSkTwoStopContext; C: PSkGradientContext;
  I, Count, FirstStop, LastStop: LongInt; Scale, Gaps: Single;

  { colours from Left on, by Scale of the way to Right for each 1 }
  procedure AddStop(const Left, Right: TSkColor4f; Scale, From: Single);
  var F: TSkColor4f;
  begin
    { a line for each of the four numbers }
    F.R := Single(Right.R - Left.R) * Scale;
    F.G := Single(Right.G - Left.G) * Scale;
    F.B := Single(Right.B - Left.B) * Scale;
    F.A := Single(Right.A - Left.A) * Scale;
    C.Factors[0][C.StopCount] := F.R;
    C.Factors[1][C.StopCount] := F.G;
    C.Factors[2][C.StopCount] := F.B;
    C.Factors[3][C.StopCount] := F.A;
    { so that it can be reckoned from 0 }
    C.Biases[0][C.StopCount] := Left.R - F.R * From;
    C.Biases[1][C.StopCount] := Left.G - F.G * From;
    C.Biases[2][C.StopCount] := Left.B - F.B * From;
    C.Biases[3][C.StopCount] := Left.A - F.A * From;
    Inc(C.StopCount);
  end;

begin
  { the most common one: two colours }
  Count := Length(Colors);
  if (Count = 2) and (Positions = nil) then
  begin
    { a colour is Bias + t * Factor }
    Two := P.Arena.Alloc(SizeOf(TSkTwoStopContext));
    Two.Factor[0] := Colors[1].R - Colors[0].R;
    Two.Factor[1] := Colors[1].G - Colors[0].G;
    Two.Factor[2] := Colors[1].B - Colors[0].B;
    Two.Factor[3] := Colors[1].A - Colors[0].A;
    Two.Bias[0] := Colors[0].R;
    Two.Bias[1] := Colors[0].G;
    Two.Bias[2] := Colors[0].B;
    Two.Bias[3] := Colors[0].A;
    P.Append(TSkPipelineOp.EvenlySpaced2StopGradient, Two);
    Exit;
  end;
  { for each stop, how much it changes and where it starts }
  C := P.Arena.Alloc(SizeOf(TSkGradientContext));
  for I := 0 to 3 do
  begin
    C.Factors[I] := P.Arena.AllocSingles(Count + 1);
    C.Biases[I] := P.Arena.AllocSingles(Count + 1);
  end;
  { evenly apart, so which one it is can be worked out }
  if Positions = nil then
  begin
    Gaps := Count - 1;
    for I := 0 to Count - 2 do AddStop(Colors[I], Colors[I + 1], Gaps, Single(I) / Gaps);
    AddStop(Colors[Count - 1], Colors[Count - 1], 0, 0);
    P.Append(TSkPipelineOp.EvenlySpacedGradient, C);
    Exit;
  end;

  { or else the places are compared one after the other }
  C.Ts := P.Arena.AllocSingles(Count + 1);
  FirstStop := 0;
  LastStop := Count - 1;
  if Count > 2 then
  begin
    { stops of one colour at the end are not needed }
    if IsSameColor(Colors[0], Colors[1]) then FirstStop := 1;
    if IsSameColor(Colors[Count - 2], Colors[Count - 1]) then LastStop := Count - 2;
  end;
  { one colour before the first stop, and one after the last }
  AddStop(Colors[FirstStop], Colors[FirstStop], 0, 0);
  for I := FirstStop to LastStop - 1 do
    { two at the same place are a sharp edge, so nothing is between them }
    if Positions[I] < Positions[I + 1] then
    begin
      Scale := Single(1) / Single(Positions[I + 1] - Positions[I]);
      if IsInfinite(Scale) then Continue;
      C.Ts[C.StopCount] := Positions[I];
      AddStop(Colors[I], Colors[I + 1], Scale, Positions[I]);
    end;
  C.Ts[C.StopCount] := Positions[Max(FirstStop, LastStop)];
  I := Max(FirstStop, LastStop);
  { after the last one the colour stays }
  AddStop(Colors[I], Colors[I], 0, 0);
  P.Append(TSkPipelineOp.Gradient, C);
end;

{ back from the space of mixing to that of the picture }
procedure TSkGradientShader.AppendToDst(var P: TSkRasterPipeline);
var IsPremul: Boolean; SrcAlpha, DstAlpha: TSkAlphaType;
begin
  IsPremul := FInPremul;
  { most need colours without alpha to be turned back }
  if IsPremul and not FColorsAreOpaque then
    case FSpace of
      kSkInterpolateLab, kSkInterpolateOKLab:
        begin
          P.Append(TSkPipelineOp.Unpremul);
          IsPremul := False;
        end;
      kSkInterpolateLCH, kSkInterpolateOKLCH, kSkInterpolateHSL, kSkInterpolateHWB:
        begin
          P.Append(TSkPipelineOp.UnpremulPolar);
          IsPremul := False;
        end;
    end;
  { the same steps backwards, to colours that can be drawn }
  if FSpace in [kSkInterpolateLCH, kSkInterpolateOKLCH] then
    P.Append(TSkPipelineOp.CssHCLToLab);
  case FSpace of
    kSkInterpolateLab, kSkInterpolateLCH: P.Append(TSkPipelineOp.CssLabToXYZ);
    kSkInterpolateOKLab, kSkInterpolateOKLCH: P.Append(TSkPipelineOp.CssOklabToLinearSRGB);
    kSkInterpolateHSL: P.Append(TSkPipelineOp.CssHSLToSRGB);
    kSkInterpolateHWB: P.Append(TSkPipelineOp.CssHWBToSRGB);
  end;
  { opaque ones need nothing done about alpha }
  SrcAlpha := kSkUnpremul;
  DstAlpha := kSkPremul;
  if FColorsAreOpaque then DstAlpha := kSkUnpremul
  else if IsPremul then SrcAlpha := kSkPremul;
  { now they are colours like all others }
  SkAppendColorSpaceSteps(P, IntermediateSpace(FSpace), SrcAlpha, TSkColorSpace.SRGB, DstAlpha);
end;

{ the steps: place, number, repeat, colour }
function TSkGradientShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var
  Rest: TSkMatrixRec; Decal: PSkDecalTileContext; Post: TSkRasterPipeline;
  Colors: TColors; Positions: TSingles;
begin
  { to a space in which each kind is simple }
  Result := Matrix.Apply(P, FPointsToUnit, Rest);
  if not Result then Exit;
  { what has to come after the colour is known }
  Post := TSkRasterPipeline.Create(P.Arena);
  { now there is one number for each pixel, and 0 to 1 is the gradient }
  AppendGradientStages(P, Post);
  Decal := nil;
  { what happens outside of 0 to 1 }
  case FTileMode of
    kSkTileMirror: P.Append(TSkPipelineOp.MirrorX1);
    kSkTileRepeat: P.Append(TSkPipelineOp.RepeatX1);
    kSkTileDecal:
      begin
        Decal := P.Arena.Alloc(SizeOf(TSkDecalTileContext));
        { the first number after 1, so that 1 is still within }
        PLongWord(@Decal.LimitX)^ := $3F800001;
        P.Append(TSkPipelineOp.DecalX, Decal);
      end;
  end;
  { with positions there are stops for what is outside }
  if (FTileMode in [kSkTileClamp, kSkTileDecal]) and (FPositions = nil) then
    P.Append(TSkPipelineOp.ClampX1);
  { the colours, the number to a colour, and that to the picture }
  Transform(P.Arena, Colors, Positions);
  AppendFill(P, Colors, Positions);
  AppendToDst(P);
  { nothing is drawn outside }
  if Decal <> nil then P.Append(TSkPipelineOp.CheckDecalMask, Decal);
  P.Extend(Post);
end;

{ ---- the four kinds ---------------------------------------------------------------- }

{ X is the number already }
procedure TSkLinearGradient.AppendGradientStages(var P, Post: TSkRasterPipeline);
begin
end;

procedure TSkRadialGradient.AppendGradientStages(var P, Post: TSkRasterPipeline);
begin
  { how far from the middle }
  P.Append(TSkPipelineOp.XYToRadius);
end;

procedure TSkSweepGradient.AppendGradientStages(var P, Post: TSkRasterPipeline);
begin
  { the angle, with 0 to 1 for a full turn, and from there to the part that is used }
  P.Append(TSkPipelineOp.XYToUnitAngle);
  P.AppendMatrix(TSkMatrix.Concat(TSkMatrix.Scale(FScale, 1), TSkMatrix.Translate(FBias, 0)));
end;

function TFocalData.IsFocalOnCircle: Boolean;
begin
  Result := SkNearlyZero(Single(1) - R1);
end;

function TFocalData.IsWellBehaved: Boolean;
begin
  Result := not IsFocalOnCircle and (R1 > 1);
end;

function TFocalData.IsNativelyFocal: Boolean;
begin
  Result := SkNearlyZero(FocalX);
end;

{ the start of both circles is at 0, 0 and the end at 1, 0 }
function MapToUnitX(const Start, Finish: TSkPoint; out M: TSkMatrix): Boolean;
var Src, Dst: array[0..1] of TSkPoint;
begin
  { both points are taken to where the numbers are simple }
  Src[0] := Start;
  Src[1] := Finish;
  Dst[0] := TSkPoint.Make(0, 0);
  Dst[1] := TSkPoint.Make(1, 0);
  Result := TSkMatrix.PolyToPoly(@Src[0], @Dst[0], 2, M);
end;

function TFocalData.Prepare(Radius0, Radius1: Single; var Matrix: TSkMatrix): Boolean;
var Focal: TSkMatrix; T, Outside: Single;
begin
  IsSwapped := False;
  { the point where a circle would have no size }
  FocalX := Radius0 / Single(Radius0 - Radius1);
  { it can't be used where the second circle has none, so they change places }
  if SkNearlyZero(FocalX - Single(1)) then
  begin
    { swap the two circles }
    Matrix.PostTranslate(-1, 0);
    Matrix.PostScale(-1, 1);
    T := Radius0;
    Radius0 := Radius1;
    Radius1 := T;
    FocalX := 0;
    IsSwapped := True;
  end;
  Result := MapToUnitX(TSkPoint.Make(FocalX, 0), TSkPoint.Make(1, 0), Focal);
  if not Result then Exit;
  { seen from that point }
  Matrix.PostConcat(Focal);
  { the size of the end, as seen from there }
  R1 := Radius1 / Abs(Single(Single(1) - FocalX));
  { made so that the root later has simple numbers }
  if IsFocalOnCircle then Matrix.PostScale(0.5, 0.5)
  else
  begin
    Outside := R1 * R1 - Single(1);
    Matrix.PostScale(R1 / Outside, Single(1) / Single(Sqrt(Abs(Outside))));
  end;
  Matrix.PostScale(Abs(Single(Single(1) - FocalX)), Abs(Single(Single(1) - FocalX)));
end;

function TSkConicalGradient.IsOpaque: Boolean;
begin
  { a cone does not reach every place }
  Result := False;
end;

procedure TSkConicalGradient.AppendGradientStages(var P, Post: TSkRasterPipeline);
var Difference, R: Single; C: PSkConicalContext;
begin
  { both have the same middle, so only the distance from there counts }
  if FKind = kConicalRadial then
  begin
    Difference := FRadius2 - FRadius1;
    P.Append(TSkPipelineOp.XYToRadius);
    P.AppendMatrix(TSkMatrix.Concat(TSkMatrix.Translate(-FRadius1 / Difference, 0),
      TSkMatrix.Scale(Max(FRadius1, FRadius2) / Difference, 1)));
    Exit;
  end;
  C := P.Arena.Alloc(SizeOf(TSkConicalContext));
  { both have the same size, so it is a strip }
  if FKind = kConicalStrip then
  begin
    R := FRadius1 / FCenterDistance;
    C.P0 := R * R;
    P.Append(TSkPipelineOp.XYTo2ptConicalStrip, C);
    { beside the strip there is nothing }
    P.Append(TSkPipelineOp.Mask2ptConicalNaN, C);
    Post.Append(TSkPipelineOp.ApplyVectorMask, C);
    Exit;
  end;
  C.P0 := Single(1) / FFocal.R1;
  C.P1 := FFocal.FocalX;
  { a way for each case, and the simplest one comes first }
  if FFocal.IsFocalOnCircle then P.Append(TSkPipelineOp.XYTo2ptConicalFocalOnCircle)
  else if FFocal.IsWellBehaved then P.Append(TSkPipelineOp.XYTo2ptConicalWellBehaved, C)
  else if FFocal.IsSwapped or (FFocal.FocalX > 1) then P.Append(TSkPipelineOp.XYTo2ptConicalSmaller, C)
  else P.Append(TSkPipelineOp.XYTo2ptConicalGreater, C);
  { some places are in no circle at all }
  if not FFocal.IsWellBehaved then P.Append(TSkPipelineOp.Mask2ptConicalDegenerates, C);
  if FFocal.FocalX > 1 then P.Append(TSkPipelineOp.NegateX);
  if not FFocal.IsNativelyFocal then P.Append(TSkPipelineOp.Alter2ptConicalCompensateFocal, C);
  { back to what the circles were before they changed places }
  if FFocal.IsSwapped then P.Append(TSkPipelineOp.Alter2ptConicalUnswap);
  if not FFocal.IsWellBehaved then Post.Append(TSkPipelineOp.ApplyVectorMask, C);
end;

{ ---- making them ------------------------------------------------------------------- }

function AverageColor(const G: TSkGradient): TSkColor4f;
{ the average of all colours, by how much room each one has }
var I, Last: LongInt; P0, P1, W: Single;

  procedure Add(Amount: Single; const C: TSkColor4f);
  begin
    Result.R := Result.R + Amount * C.R;
    Result.G := Result.G + Amount * C.G;
    Result.B := Result.B + Amount * C.B;
    Result.A := Result.A + Amount * C.A;
  end;

  function Sum(const A, B: TSkColor4f): TSkColor4f;
  begin
    Result := TSkColor4f.Create(B.R + A.R, B.G + A.G, B.B + A.B, B.A + A.A);
  end;

begin
  Result := TSkColor4f.Create(0, 0, 0, 0);
  Last := High(G.Colors);
  { between two colours it is the middle of them }
  for I := 0 to Last - 1 do
  begin
    { how much room each step takes }
    if G.Positions = nil then W := Single(1) / Single(Last)
    else
    begin
      P0 := Max(Single(0), Min(G.Positions[I], Single(1)));
      P1 := Max(P0, Min(G.Positions[I + 1], Single(1)));
      W := P1 - P0;
      { what is before the first and after the last stop }
      if (I = 0) and (P0 > 0) then Add(P0, G.Colors[0]);
      if (I = Last - 1) and (P1 < 1) then Add(Single(1) - P1, G.Colors[Last]);
    end;
    { the mean of both ends of the step }
    Add(Single(0.5) * W, Sum(G.Colors[I], G.Colors[I + 1]));
  end;
end;

{ of a gradient without room }
function MakeDegenerate(const G: TSkGradient): ISkShader;
begin
  { what is left if there is no room for it }
  case G.TileMode of
    kSkTileDecal: Result := SkMakeEmptyShader;
    kSkTileClamp: Result := SkMakeColorShader(G.Colors[High(G.Colors)]);
  else
    Result := SkMakeColorShader(AverageColor(G));
  end;
end;

{ is there nothing to interpolate? Then Shader is what to use }
function IsDone(const G: TSkGradient; Local: PSkMatrix; out Shader: ISkShader): Boolean;
var Inverse: TSkMatrix;
begin
  Shader := nil;
  Result := True;
  { no colour is no gradient, and a single one is a plain colour }
  if G.Colors = nil then Exit;
  if Length(G.Colors) = 1 then Shader := SkMakeColorShader(G.Colors[0])
  { a matrix without a way back can't be drawn with }
  else Result := (Local <> nil) and not Local.Invert(Inverse);
end;

function WithLocal(const Shader: ISkShader; Local: PSkMatrix): ISkShader;
begin
  if Local = nil then Result := Shader else Result := SkShaderWithLocalMatrix(Shader, Local^);
end;

function SkMakeLinearGradient(const Start, Finish: TSkPoint; const Gradient: TSkGradient;
  Local: PSkMatrix): ISkShader;
var Size, Inverse: Single; M: TSkMatrix;
begin
  { numbers that make no sense }
  Size := SkLength(Finish.X - Start.X, Finish.Y - Start.Y);
  if IsNan(Size) or IsInfinite(Size) then Exit(nil);
  if IsDone(Gradient, Local, Result) then Exit;
  { both points in one place }
  if SkNearlyZero(Size, kDegenerate) then Exit(MakeDegenerate(Gradient));
  Inverse := Single(1) / Size;
  { turned around the start, then the start at 0, 0 and the end at 1, 0 }
  M := TSkMatrix.SinCos(-Single(Finish.Y - Start.Y) * Inverse, Single(Finish.X - Start.X) * Inverse, Start);
  M.PostTranslate(-Start.X, -Start.Y);
  M.PostScale(Inverse, Inverse);
  Result := WithLocal(TSkLinearGradient.Create(Gradient, M), Local);
end;

function SkMakeRadialGradient(const Center: TSkPoint; Radius: Single; const Gradient: TSkGradient;
  Local: PSkMatrix): ISkShader;
var M: TSkMatrix; Inverse: Single;
begin
  { a circle can't be smaller than nothing }
  if Radius < 0 then Exit(nil);
  if IsDone(Gradient, Local, Result) then Exit;
  if SkNearlyZero(Radius, kDegenerate) then Exit(MakeDegenerate(Gradient));
  Inverse := Single(1) / Radius;
  M := TSkMatrix.Translate(-Center.X, -Center.Y);
  M.PostScale(Inverse, Inverse);
  Result := WithLocal(TSkRadialGradient.Create(Gradient, M), Local);
end;

{ the first colour up to Position 1, and from there the last }
function OnlyEnds(const G: TSkGradient): TSkGradient;
begin
  Result := G;
  Result.Colors := [G.Colors[0], G.Colors[0], G.Colors[High(G.Colors)]];
  Result.Positions := [0, 1, 1];
end;

function SkMakeSweepGradient(const Center: TSkPoint; StartAngle, EndAngle: Single;
  const Gradient: TSkGradient; Local: PSkMatrix): ISkShader;
var G: TSkGradient; Made: TSkSweepGradient; T0, T1: Single;
begin
  { numbers that make no sense }
  if IsNan(StartAngle) or IsInfinite(StartAngle) or IsNan(EndAngle) or IsInfinite(EndAngle)
    or (StartAngle > EndAngle) then Exit(nil);
  if IsDone(Gradient, Local, Result) then Exit;
  if SkNearlyEqual(StartAngle, EndAngle, kDegenerate) then
  begin
    { no room, but up to there the first colour goes }
    if (Gradient.TileMode = kSkTileClamp) and (EndAngle > kDegenerate) then
      Exit(SkMakeSweepGradient(Center, 0, EndAngle, OnlyEnds(Gradient), Local));
    Exit(MakeDegenerate(Gradient));
  end;
  G := Gradient;
  { there is nothing outside }
  if (StartAngle <= 0) and (EndAngle >= 360) then G.TileMode := kSkTileClamp;
  { a full turn is 1 }
  T0 := StartAngle / Single(360);
  T1 := EndAngle / Single(360);
  { the turn begins at Center }
  Made := TSkSweepGradient.Create(G, TSkMatrix.Translate(-Center.X, -Center.Y));
  Made.FBias := -T0;
  Made.FScale := Single(1) / Single(T1 - T0);
  Result := WithLocal(Made, Local);
end;

function SkMakeTwoPointConicalGradient(const Start: TSkPoint; StartRadius: Single;
  const Finish: TSkPoint; EndRadius: Single; const Gradient: TSkGradient;
  Local: PSkMatrix): ISkShader;
var
  G: TSkGradient; Distance, Scale: Single; M, Inverse: TSkMatrix; Made: TSkConicalGradient;
  Kind: TConicalKind; Focal: TFocalData;
begin
  if (StartRadius < 0) or (EndRadius < 0) or (Gradient.Colors = nil) then Exit(nil);
  { nothing can be drawn without a way back }
  if (Local <> nil) and not Local.Invert(Inverse) then Exit(nil);
  Distance := SkLength(Start.X - Finish.X, Start.Y - Finish.Y);
  { circles around the same middle }
  if SkNearlyZero(Distance, kDegenerate) then
  begin
    { of the same size as well }
    if SkNearlyEqual(StartRadius, EndRadius, kDegenerate) then
    begin
      if (Gradient.TileMode = kSkTileClamp) and (EndRadius > kDegenerate) then
        Exit(SkMakeRadialGradient(Start, EndRadius, OnlyEnds(Gradient), Local));
      Exit(MakeDegenerate(Gradient));
    end;
    { the first one has no size, so it is the simpler kind }
    if SkNearlyZero(StartRadius, kDegenerate) then
      Exit(SkMakeRadialGradient(Start, EndRadius, Gradient, Local));
  end;
  G := Gradient;
  { a single colour has to be there twice }
  if Length(G.Colors) = 1 then
  begin
    G.Colors := [Gradient.Colors[0], Gradient.Colors[0]];
    G.Positions := nil;
  end;

  Focal := Default(TFocalData);
  if SkNearlyZero(Distance) then
  begin
    { seen exactly they are the same }
    if SkNearlyZero(Max(StartRadius, EndRadius)) or SkNearlyEqual(StartRadius, EndRadius) then Exit(nil);
    Kind := kConicalRadial;
    { the larger one gets the size 1 }
    Scale := Single(1) / Max(StartRadius, EndRadius);
    M := TSkMatrix.Translate(-Finish.X, -Finish.Y);
    M.PostScale(Scale, Scale);
  end
  else
  begin
    if not MapToUnitX(Start, Finish, M) then Exit(nil);
    { both as large as each other, or not }
    if SkNearlyZero(EndRadius - StartRadius) then Kind := kConicalStrip
    else
    begin
      Kind := kConicalFocal;
      if not Focal.Prepare(StartRadius / Distance, EndRadius / Distance, M) then Exit(nil);
    end;
  end;
  Made := TSkConicalGradient.Create(G, M);
  Made.FKind := Kind;
  Made.FRadius1 := StartRadius;
  Made.FRadius2 := EndRadius;
  Made.FCenterDistance := Distance;
  Made.FFocal := Focal;
  Result := WithLocal(Made, Local);
end;

procedure TSkGradientShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(Pointer(FColors), Length(FColors) * SizeOf(TSkColor4f));
  Hash.AddBytes(Pointer(FPositions), Length(FPositions) * SizeOf(Single));
  Hash.Add(Ord(FTileMode) + 8 * Ord(FInPremul) + 16 * Ord(FSpace) + 256 * Ord(FHueMethod));
  FPointsToUnit.AddTo(Hash);
end;

procedure TSkSweepGradient.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddSingle(FBias);
  Hash.AddSingle(FScale);
end;

procedure TSkConicalGradient.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(Ord(FKind) + 8 * Ord(FFocal.IsSwapped));
  Hash.AddSingle(FRadius1);
  Hash.AddSingle(FRadius2);
  Hash.AddSingle(FCenterDistance);
  Hash.AddSingle(FFocal.R1);
  Hash.AddSingle(FFocal.FocalX);
end;

end.
