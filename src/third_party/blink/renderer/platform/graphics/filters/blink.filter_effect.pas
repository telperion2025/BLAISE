{ blink.filter_effect - the steps of a filter of SVG, which take what others made and give it on. After Chromium
  150's third_party/blink/renderer/platform/graphics/filters/ (filter.*, filter_effect.*, source_*.cc, fe_*.cc,
  *_light_source.*, paint_filter_effect.cc, paint_filter_builder.cc) and platform/graphics/interpolation_space.cc.
  Copyright (C) 2004, 2005, 2006, 2007 Nikolas Zimmermann, 2004-2006 Rob Buis, 2005 Eric Seidel, 2009 Dirk Schulze,
  2010-2013 Apple Inc., 2010 Zoltan Herczeg, 2010 Renata Hodovan, 2013 Google Inc. Pascal version copyright
  (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A filter owns its steps, and is thrown away when Skia's filter has been made of them. So nothing can be changed
    after a step was made, and there is no text form of them.
  - A step that has what is behind a box in it counts as one that nobody else may know.
  - The feature SvgFilterUserSpaceViewportForSvg is always on. }
unit blink.filter_effect;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.blend_mode, skia.color, skia.color_filter, skia.effect_shaders, skia.image_filter_types,
  skia.rect, skia.shader, cc.paint_op_buffer, blink.color;

type
  { the numbers that colours are mixed in }
  TInterpolationSpace = (kInterpolationSpaceSRGB, kInterpolationSpaceLinear);

  TPoint3F = TSkPoint3;
  TFilterEffect = class;

  { the whole filter: its steps, and what lengths and places mean in it }
  TFilter = class
  private
    FReferenceBox, FRegion: TRectF;
    FScale: Single;
    FOfBox: Boolean;
    { all steps, so that they can be freed }
    FEffects: array of TFilterEffect;
    FSource: TFilterEffect;
  public
    { nil: there are none }
    LastEffect: TFilterEffect;
    { nothing is drawn outside of Region. OfBox: lengths are parts of ReferenceBox }
    constructor Create(const ReferenceBox, Region: TRectF; Scale: Single; OfBox: Boolean);
    destructor Destroy; override;
    function MapLocalRectToAbsoluteRect(const R: TRectF): TRectF;
    function ApplyHorizontalScale(Value: Single): Single;
    function ApplyVerticalScale(Value: Single): Single;
    function Resolve3dPoint(const P: TPoint3F): TPoint3F;
    property Scale: Single read FScale;
    property Region: TRectF read FRegion;
    property ReferenceBox: TRectF read FReferenceBox;
    { what the filter is for }
    property SourceGraphic: TFilterEffect read FSource;
  end;

  TFilterEffectKind = (kFilterEffectPlain, kFilterEffectTile, kFilterEffectSource);

  { one step. The filter that it is made with frees it }
  TFilterEffect = class
  private
    FFilter: TFilter;
    FInputs: array of TFilterEffect;
    FClipsToBounds: Boolean;
    { what was made already, for both spaces, and with or without valid pixels }
    FImageFilters: array[TInterpolationSpace, Boolean] of ISkImageFilter;
    function ApplyBounds(const R: TRectF): TRectF;
  protected
    FSpace: TInterpolationSpace;
    FHasFixedSpace: Boolean;
    procedure SetSpace(Value: TInterpolationSpace);
    function MapInputs(const R: TRectF): TRectF; virtual;
    function MapEffect(const R: TRectF): TRectF; virtual;
    { where there was nothing there will be something }
    function AffectsTransparentPixels: Boolean; virtual;
    { colours may be more than their alpha, unless it is made with KeepsPremul }
    function MayGiveInvalidPixels: Boolean; virtual;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; virtual;
    { nil if it does not cut off anything. Else it is Crop }
    function CropRect(out Crop: TSkRect): PSkRect;
    function TransparentBlack: ISkImageFilter;
    { what an input gives, in the numbers this one works with }
    function InputFilter(Index: LongInt): ISkImageFilter;
    { for those with numbers of their own }
    function AdaptColor(const Color: TColor): TColor;
  public
    { what is not there takes the size of the filter's region }
    Subregion: TRectF;
    Kind: TFilterEffectKind;
    { there is something in it that nobody else may know }
    IsTainted: Boolean;
    constructor Create(AFilter: TFilter);
    procedure AddInput(Effect: TFilterEffect);
    function InputCount: LongInt;
    function InputEffect(Index: LongInt): TFilterEffect;
    function AbsoluteBounds: TRectF;
    { how far it goes, if what the filter is for is R }
    function MapRect(const R: TRectF): TRectF;
    property Filter: TFilter read FFilter;
    property ClipsToBounds: Boolean read FClipsToBounds write FClipsToBounds;
    { some keep the one they have }
    property OperatingSpace: TInterpolationSpace read FSpace write SetSpace;
  end;

  { only how opaque the source is, in black }
  TSourceAlpha = class(TFilterEffect)
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(Source: TFilterEffect);
  end;

  { a colour or a shader everywhere }
  TPaintFilterEffect = class(TFilterEffect)
  private
    FFlags: TPaintFlags;
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; const Flags: TPaintFlags);
  end;

  { mixes two inputs in one of the ways of CSS }
  TFEBlend = class(TFilterEffect)
  private
    FMode: TSkBlendMode;
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    { the second input is what is behind }
    constructor Create(AFilter: TFilter; Mode: TSkBlendMode);
  end;

  TColorMatrixType = (kColorMatrixMatrix, kColorMatrixSaturate, kColorMatrixHueRotate, kColorMatrixLuminanceToAlpha);

  { changes colours with a matrix }
  TFEColorMatrix = class(TFilterEffect)
  private
    FType: TColorMatrixType;
    FValues: TSkSingles;
  protected
    function AffectsTransparentPixels: Boolean; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    { a wrong number of values changes nothing }
    constructor Create(AFilter: TFilter; AType: TColorMatrixType; const Values: TSkSingles);
  end;

  { how one of the four values becomes another }
  TComponentTransferType = (kTransferIdentity, kTransferTable, kTransferDiscrete, kTransferLinear, kTransferGamma);
  TComponentTransferFunction = record
    Kind: TComponentTransferType;
    Slope, Intercept, Amplitude, Exponent, Offset: Single;
    TableValues: TSkSingles;
    class operator Initialize(var F: TComponentTransferFunction);
  end;

  { changes red, green, blue and alpha, each by itself }
  TFEComponentTransfer = class(TFilterEffect)
  private
    FRed, FGreen, FBlue, FAlpha: TComponentTransferFunction;
  protected
    function AffectsTransparentPixels: Boolean; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; const Red, Green, Blue, Alpha: TComponentTransferFunction);
  end;

  TCompositeOperator = (kCompositeOver, kCompositeIn, kCompositeOut, kCompositeAtop, kCompositeXor,
    kCompositeArithmetic, kCompositeLighter);

  { puts one input over, into or beside another }
  TFEComposite = class(TFilterEffect)
  private
    FOperator: TCompositeOperator;
    FK: TSkFour;
  protected
    function MapInputs(const R: TRectF): TRectF; override;
    function AffectsTransparentPixels: Boolean; override;
    function MayGiveInvalidPixels: Boolean; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    { K is for kCompositeArithmetic: K[0] A B + K[1] A + K[2] B + K[3] }
    constructor Create(AFilter: TFilter; AOperator: TCompositeOperator; const K: TSkFour);
  end;

  { each pixel becomes a sum of its neighbours }
  TFEConvolveMatrix = class(TFilterEffect)
  private
    FOrder: TSize;
    FTarget: TPoint;
    FDivisor, FBias: Single;
    FMode: TSkTileMode;
    FPreservesAlpha: Boolean;
    FKernel: TSkSingles;
    function IsValid: Boolean;
  protected
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    { with a Divisor of 0 it is the sum of all in Kernel }
    constructor Create(AFilter: TFilter; const Order: TSize; Divisor, Bias: Single; const Target: TPoint;
      Mode: TSkTileMode; PreservesAlpha: Boolean; const Kernel: TSkSingles);
  end;

  { moves the pixels of one input as the colours of the other say }
  TFEDisplacementMap = class(TFilterEffect)
  private
    FChannelX, FChannelY: LongInt;
    FScale: Single;
  protected
    function MapInputs(const R: TRectF): TRectF; override;
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    { the channels are 0 for red to 3 for alpha }
    constructor Create(AFilter: TFilter; ChannelX, ChannelY: LongInt; Scale: Single);
  end;

  { a blurred shadow under its input }
  TFEDropShadow = class(TFilterEffect)
  private
    FStdX, FStdY, FDX, FDY, FOpacity: Single;
    FColor: TColor;
  protected
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; StdX, StdY, DX, DY: Single; const Color: TColor; Opacity: Single);
  end;

  { one colour everywhere }
  TFEFlood = class(TFilterEffect)
  private
    FColor: TSkColor4f;
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; const Color: TSkColor4f; Opacity: Single);
  end;

  TFEGaussianBlur = class(TFilterEffect)
  private
    FStdX, FStdY: Single;
  protected
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; StdX, StdY: Single);
  end;

  { where a light is, or for a distant one the way to it }
  TLightSource = record
    IsKnown: Boolean;
    Kind: TSkLightKind;
    Azimuth, Elevation: Single;
    Position, PointsAt: TPoint3F;
    SpecularExponent, LimitingConeAngle: Single;
  end;

  { the alpha of its input is a landscape, and a light shines on it }
  TFELighting = class(TFilterEffect)
  private
    FColor: TColor;
    FSurfaceScale, FDiffuse, FSpecular, FExponent: Single;
    FLight: TLightSource;
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor CreateDiffuse(AFilter: TFilter; const Color: TColor; SurfaceScale, Constant: Single;
      const Light: TLightSource);
    constructor CreateSpecular(AFilter: TFilter; const Color: TColor; SurfaceScale, Constant, Exponent: Single;
      const Light: TLightSource);
  end;

  { puts all its inputs above each other }
  TFEMerge = class(TFilterEffect)
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  end;

  { makes shapes thicker or thinner }
  TFEMorphology = class(TFilterEffect)
  private
    FIsDilate: Boolean;
    FRadiusX, FRadiusY: Single;
  protected
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; IsDilate: Boolean; RadiusX, RadiusY: Single);
  end;

  { moves its input }
  TFEOffset = class(TFilterEffect)
  private
    FDX, FDY: Single;
  protected
    function MapEffect(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; DX, DY: Single);
  end;

  { repeats a part of its input }
  TFETile = class(TFilterEffect)
  protected
    function MapInputs(const R: TRectF): TRectF; override;
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter);
  end;

  { clouds or marble, made of noise }
  TFETurbulence = class(TFilterEffect)
  private
    FIsFractal, FIsStitched: Boolean;
    FFrequencyX, FFrequencyY, FSeed: Single;
    FOctaves: LongInt;
  protected
    function MakeFilter(KeepsPremul: Boolean): ISkImageFilter; override;
  public
    constructor Create(AFilter: TFilter; IsFractal: Boolean; FrequencyX, FrequencyY: Single; Octaves: LongInt;
      Seed: Single; IsStitched: Boolean);
  end;

{ Skia's filter for all up to Effect, which gives colours in Space. nil for nothing to do }
function BuildImageFilter(Effect: TFilterEffect; Space: TInterpolationSpace; NeedsValidPixels: Boolean = True):
  ISkImageFilter;
{ what goes into the filter that Source belongs to is in Space }
procedure PopulateSourceGraphicImageFilters(Source: TFilterEffect; Space: TInterpolationSpace);
function TransformInterpolationSpace(const Input: ISkImageFilter; Source, Destination: TInterpolationSpace):
  ISkImageFilter;

{ how far a blur goes, and a shadow with what it is of }
function MapRectForBlur(const R: TRectF; StdX, StdY: Single): TRectF;
function MapRectForDropShadow(const R: TRectF; StdX, StdY: Single; const Offset: TVector2dF): TRectF;

implementation

uses
  Math, skia.image_filters, cc.paint_filter, libm.singles, blink.float_rounded_rect, blink.math_functions;

{ TFilter }

{ the source is always the first step }
constructor TFilter.Create(const ReferenceBox, Region: TRectF; Scale: Single; OfBox: Boolean);
begin
  inherited Create;
  FReferenceBox := ReferenceBox;
  FRegion := Region;
  FScale := Scale;
  FOfBox := OfBox;
  { it frees itself together with all others }
  FSource := TFilterEffect.Create(Self);
  FSource.Kind := kFilterEffectSource;
  FSource.FSpace := kInterpolationSpaceSRGB;
end;

destructor TFilter.Destroy;
var
  Effect: TFilterEffect;
begin
  for Effect in FEffects do
    Effect.Free;
  inherited;
end;

function TFilter.MapLocalRectToAbsoluteRect(const R: TRectF): TRectF;
begin
  Result := R;
  Result.Scale(FScale);
end;

{ lengths along the page become pixels, and first parts of the box if they are such }
function TFilter.ApplyHorizontalScale(Value: Single): Single;
begin
  if FOfBox then
    Value := Value * FReferenceBox.Width;
  Result := FScale * Value;
end;

function TFilter.ApplyVerticalScale(Value: Single): Single;
begin
  if FOfBox then
    Value := Value * FReferenceBox.Height;
  Result := FScale * Value;
end;

{ the place of a light }
function TFilter.Resolve3dPoint(const P: TPoint3F): TPoint3F;
var
  Squared: Double;
begin
  Result := P;
  if FOfBox then
  begin
    Result.X := P.X * FReferenceBox.Width + FReferenceBox.X;
    Result.Y := P.Y * FReferenceBox.Height + FReferenceBox.Y;
    Squared := Double(FReferenceBox.Width) * FReferenceBox.Width + Double(FReferenceBox.Height) * FReferenceBox.Height;
    { a height is a part of the box's diagonal, as the specification wants it }
    Result.Z := P.Z * Single(Sqrt(Single(Squared / 2)));
  end;
  Result.X := Result.X * FScale;
  Result.Y := Result.Y * FScale;
  Result.Z := Result.Z * FScale;
end;

{ TFilterEffect }

constructor TFilterEffect.Create(AFilter: TFilter);
begin
  inherited Create;
  FFilter := AFilter;
  FClipsToBounds := True;
  { the specification mixes colours by how much light they are }
  FSpace := kInterpolationSpaceLinear;
  { the filter now owns it }
  SetLength(AFilter.FEffects, Length(AFilter.FEffects) + 1);
  AFilter.FEffects[High(AFilter.FEffects)] := Self;
end;

{ some work with one kind of numbers only }
procedure TFilterEffect.SetSpace(Value: TInterpolationSpace);
begin
  if not FHasFixedSpace then
    FSpace := Value;
end;

procedure TFilterEffect.AddInput(Effect: TFilterEffect);
begin
  { what comes from a secret is a secret too }
  IsTainted := IsTainted or Effect.IsTainted;
  SetLength(FInputs, Length(FInputs) + 1);
  FInputs[High(FInputs)] := Effect;
end;

function TFilterEffect.InputCount: LongInt;
begin
  Result := Length(FInputs);
end;

function TFilterEffect.InputEffect(Index: LongInt): TFilterEffect;
begin
  Result := FInputs[Index];
end;

{ where the step may draw, in pixels }
function TFilterEffect.AbsoluteBounds: TRectF;
begin
  Result := FFilter.Region;
  if not Subregion.IsEmpty then
    Result.Intersect(Subregion);
  Result := FFilter.MapLocalRectToAbsoluteRect(Result);
end;

{ what all inputs reach together }
function TFilterEffect.MapInputs(const R: TRectF): TRectF;
var
  Input: TFilterEffect;
begin
  { the source reaches as far as what it is }
  if (Kind = kFilterEffectSource) and (FInputs = nil) then
    Exit(R);
  { a step without input fills all that it may }
  if FInputs = nil then
    if FClipsToBounds then
      Exit(AbsoluteBounds)
    else
      Exit(R);
  Result := TRectF.Create(0, 0, 0, 0);
  for Input in FInputs do
    Result.Union(Input.MapRect(R));
end;

{ how much further this step makes it; most do not }
function TFilterEffect.MapEffect(const R: TRectF): TRectF;
begin
  Result := R;
end;

function TFilterEffect.AffectsTransparentPixels: Boolean;
begin
  Result := False;
end;

function TFilterEffect.MayGiveInvalidPixels: Boolean;
begin
  Result := False;
end;

{ it is cut off at its bounds. If it also changes what is empty, it fills them }
function TFilterEffect.ApplyBounds(const R: TRectF): TRectF;
begin
  if not FClipsToBounds then
    Exit(R);
  Result := AbsoluteBounds;
  if not AffectsTransparentPixels then
    Result := IntersectRects(R, Result);
end;

function TFilterEffect.MapRect(const R: TRectF): TRectF;
begin
  Result := ApplyBounds(MapEffect(MapInputs(R)));
end;

{ made anew by each kind of step }
function TFilterEffect.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
begin
  Result := nil;
end;

function TFilterEffect.CropRect(out Crop: TSkRect): PSkRect;
var
  R: TRectF;
begin
  Crop := TSkRect.MakeWH(0, 0);
  if not FClipsToBounds then
    Exit(nil);
  R := Subregion;
  R.Intersect(FFilter.Region);
  Crop := ToSkRect(FFilter.MapLocalRectToAbsoluteRect(R));
  Result := @Crop;
end;

{ nothing at all, for steps that have wrong values }
function TFilterEffect.TransparentBlack: ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeColorFilterFilter(SkMakeBlendColorFilter(TSkColor4f.Create(0, 0, 0, 1), kSkBlendClear), nil,
    CropRect(Crop));
end;

{ the input must give its colours in the numbers of this step }
function TFilterEffect.InputFilter(Index: LongInt): ISkImageFilter;
begin
  Result := BuildImageFilter(FInputs[Index], FSpace);
end;

{ a colour given in the page's numbers, for the ones in use here }
function TFilterEffect.AdaptColor(const Color: TColor): TColor;
begin
  if FSpace = kInterpolationSpaceSRGB then
    Exit(Color);
  Result := TColor.FromSkColor4f(SkFilterColor(Color.ToSkColor4f, SkMakeSRGBToLinearColorFilter));
end;

{ --- making them --- }

{ changes the numbers only if they differ }
function TransformInterpolationSpace(const Input: ISkImageFilter; Source, Destination: TInterpolationSpace):
  ISkImageFilter;
begin
  if Source = Destination then
    Exit(Input);
  if Destination = kInterpolationSpaceLinear then
    Result := SkMakeColorFilterFilter(SkMakeSRGBToLinearColorFilter, Input)
  else
    Result := SkMakeColorFilterFilter(SkMakeLinearToSRGBColorFilter, Input);
end;

{ sets what the source gives in both spaces, so that nobody asks it }
procedure PopulateSourceGraphicImageFilters(Source: TFilterEffect; Space: TInterpolationSpace);
var
  To_: TInterpolationSpace;
  Filter: ISkImageFilter;
begin
  for To_ := Low(TInterpolationSpace) to High(TInterpolationSpace) do
  begin
    Filter := TransformInterpolationSpace(nil, Space, To_);
    Source.FImageFilters[To_, False] := Filter;
    Source.FImageFilters[To_, True] := Filter;
  end;
end;

{ each step is made only once, although several others may need it }
function BuildImageFilter(Effect: TFilterEffect; Space: TInterpolationSpace; NeedsValidPixels: Boolean):
  ISkImageFilter;
var
  Validates: Boolean;
  Original: ISkImageFilter;
begin
  if Effect = nil then
    Exit(nil);
  { invalid pixels only have to be put right for those who look at the colours }
  Validates := Effect.MayGiveInvalidPixels and NeedsValidPixels;
  Result := Effect.FImageFilters[Space, Validates];
  if Result <> nil then
    Exit;
  Original := Effect.MakeFilter(Validates);
  Result := TransformInterpolationSpace(Original, Effect.FSpace, Space);
  Effect.FImageFilters[Space, Validates] := Result;
  { the one without the change may be needed too }
  if Result <> Original then
    Effect.FImageFilters[Effect.FSpace, Validates] := Original;
end;

{ TSourceAlpha }

constructor TSourceAlpha.Create(Source: TFilterEffect);
begin
  inherited Create(Source.Filter);
  Kind := kFilterEffectSource;
  FSpace := Source.FSpace;
  AddInput(Source);
end;

function TSourceAlpha.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  M: TSkColorMatrix;
begin
  { all numbers are 0 but the one that keeps the alpha }
  M := Default(TSkColorMatrix);
  M[18] := 1;
  Result := SkMakeColorFilterFilter(SkMakeMatrixColorFilter(M), InputFilter(0));
end;

{ TPaintFilterEffect }

constructor TPaintFilterEffect.Create(AFilter: TFilter; const Flags: TPaintFlags);
begin
  inherited Create(AFilter);
  FFlags := Flags;
  FSpace := kInterpolationSpaceSRGB;
end;

function TPaintFilterEffect.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
begin
  Result := MakeFlagsFilter(FFlags);
end;

{ TFEBlend }

constructor TFEBlend.Create(AFilter: TFilter; Mode: TSkBlendMode);
begin
  inherited Create(AFilter);
  FMode := Mode;
end;

function TFEBlend.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeBlendFilter(FMode, InputFilter(1), InputFilter(0), CropRect(Crop));
{ the first input lies above the second }
end;

{ TFEColorMatrix }

constructor TFEColorMatrix.Create(AFilter: TFilter; AType: TColorMatrixType; const Values: TSkSingles);
begin
  inherited Create(AFilter);
  FType := AType;
  FValues := Values;
end;

function TFEColorMatrix.AffectsTransparentPixels: Boolean;
begin
  { something is added to alpha, so what was empty can be seen }
  Result := (FType = kColorMatrixMatrix) and (Length(FValues) >= 20) and (FValues[19] > 0);
end;

{ 0 is grey, 1 changes nothing; the numbers are from the specification }
function SaturateMatrix(S: Single): TSkColorMatrix;
begin
  Result := Default(TSkColorMatrix);
  Result[0] := Single(0.213) + Single(0.787) * S;
  Result[1] := Single(0.715) - Single(0.715) * S;
  Result[2] := Single(0.072) - Single(0.072) * S;
  Result[5] := Single(0.213) - Single(0.213) * S;
  Result[6] := Single(0.715) + Single(0.285) * S;
  Result[7] := Single(0.072) - Single(0.072) * S;
  Result[10] := Single(0.213) - Single(0.213) * S;
  Result[11] := Single(0.715) - Single(0.715) * S;
  Result[12] := Single(0.072) + Single(0.928) * S;
  Result[18] := 1;
end;

{ turns the colours around the axis of the greys }
function HueRotateMatrix(Hue: Single): TSkColorMatrix;
var
  Angle, C, S: Single;
begin
  Angle := Deg2rad(Hue);
  C := CosF(Angle);
  S := SinF(Angle);
  Result := Default(TSkColorMatrix);
  Result[0] := Single(0.213) + C * Single(0.787) - S * Single(0.213);
  Result[1] := Single(0.715) - C * Single(0.715) - S * Single(0.715);
  Result[2] := Single(0.072) - C * Single(0.072) + S * Single(0.928);
  Result[5] := Single(0.213) - C * Single(0.213) + S * Single(0.143);
  Result[6] := Single(0.715) + C * Single(0.285) + S * Single(0.140);
  Result[7] := Single(0.072) - C * Single(0.072) - S * Single(0.283);
  Result[10] := Single(0.213) - C * Single(0.213) - S * Single(0.787);
  Result[11] := Single(0.715) - C * Single(0.715) + S * Single(0.715);
  Result[12] := Single(0.072) + C * Single(0.928) + S * Single(0.072);
  Result[18] := 1;
end;

function TFEColorMatrix.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  M: TSkColorMatrix;
  I: LongInt;
  Crop: TSkRect;
begin
  { begins with the matrix that changes nothing, which stays if the values are wrong }
  M := Default(TSkColorMatrix);
  for I := 0 to 3 do
    M[I * 6] := 1;
  case FType of
    kColorMatrixMatrix:
      if Length(FValues) = 20 then
        for I := 0 to 19 do
          M[I] := FValues[I];
    kColorMatrixSaturate:
      if Length(FValues) = 1 then
        M := SaturateMatrix(FValues[0]);
    kColorMatrixHueRotate:
      if Length(FValues) = 1 then
        M := HueRotateMatrix(FValues[0]);
    kColorMatrixLuminanceToAlpha:
      { light becomes alpha, and all colours black }
      begin
        M := Default(TSkColorMatrix);
        M[15] := 0.2125;
        M[16] := 0.7154;
        M[17] := 0.0721;
      end;
  end;
  Result := SkMakeColorFilterFilter(SkMakeMatrixColorFilter(M), InputFilter(0), CropRect(Crop));
end;

{ TFEComponentTransfer }

class operator TComponentTransferFunction.Initialize(var F: TComponentTransferFunction);
begin
  F.Kind := kTransferIdentity;
  F.Slope := 1;
  F.Intercept := 0;
  F.Amplitude := 1;
  F.Exponent := 1;
  F.Offset := 0;
end;

constructor TFEComponentTransfer.Create(AFilter: TFilter; const Red, Green, Blue, Alpha: TComponentTransferFunction);
begin
  inherited Create(AFilter);
  FRed := Red;
  FGreen := Green;
  FBlue := Blue;
  FAlpha := Alpha;
end;

{ does an alpha of 0 become something else? }
function TFEComponentTransfer.AffectsTransparentPixels: Boolean;
var
  Intercept: Double;
begin
  Intercept := 0;
  case FAlpha.Kind of
    kTransferTable, kTransferDiscrete:
      if FAlpha.TableValues <> nil then
        Intercept := FAlpha.TableValues[0];
    kTransferLinear: Intercept := FAlpha.Intercept;
    kTransferGamma: Intercept := FAlpha.Offset;
  end;
  Result := 255 * Intercept >= 1;
end;

{ the new value for each of the 256 that there can be }
function TransferTable(const F: TComponentTransferFunction): TSkColorTable;
var
  I, K, Count: LongInt;
  C, First, Second, Value: Double;
begin
  Count := Length(F.TableValues);
  for I := 0 to 255 do
  begin
    Value := I;
    case F.Kind of
      kTransferTable:
        { lines between the values of the table }
        if Count > 0 then
        begin
          C := I / Double(255);
          K := Trunc(C * (Count - 1));
          First := F.TableValues[K];
          Second := F.TableValues[Min(K + 1, Count - 1)];
          Value := 255 * (First + (C * (Count - 1) - K) * (Second - First));
        end;
      { or steps }
      kTransferDiscrete:
        if Count > 0 then
          Value := Single(255 * F.TableValues[Min(Trunc(I * Count / Double(255)), Count - 1)]);
      kTransferLinear: Value := Single(Single(F.Slope * I) + Single(255 * F.Intercept));
      { a curve, as for the gamma of a screen }
      kTransferGamma: Value := 255 * (F.Amplitude * Power(I / Double(255), Double(F.Exponent)) + F.Offset);
    end;
    { also for what is no number }
    if not (Value > 0) then
      Value := 0
    else if Value > 255 then
      Value := 255;
    Result[I] := Trunc(Value);
  end;
end;

function TFEComponentTransfer.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeColorFilterFilter(SkMakeTableColorFilter(TransferTable(FAlpha), TransferTable(FRed),
    TransferTable(FGreen), TransferTable(FBlue)), InputFilter(0), CropRect(Crop));
end;

{ TFEComposite }

constructor TFEComposite.Create(AFilter: TFilter; AOperator: TCompositeOperator; const K: TSkFour);
begin
  inherited Create(AFilter);
  FOperator := AOperator;
  FK := K;
end;

function TFEComposite.AffectsTransparentPixels: Boolean;
begin
  Result := (FOperator = kCompositeArithmetic) and (FK[3] > 0);
end;

function TFEComposite.MayGiveInvalidPixels: Boolean;
begin
  Result := FOperator = kCompositeArithmetic;
end;

{ for some operators only the place that both have, or that one has }
function TFEComposite.MapInputs(const R: TRectF): TRectF;
var
  A, B: TRectF;
begin
  A := FInputs[0].MapRect(R);
  B := FInputs[1].MapRect(R);
  case FOperator of
    kCompositeIn: Exit(IntersectRects(A, B));
    kCompositeAtop: Exit(B);
    { each of the four parts of the sum has its own reach }
    kCompositeArithmetic:
      if not (FK[3] > 0) and not ((FK[1] > 0) and (FK[2] > 0)) then
      begin
        if FK[1] > 0 then
          Exit(A);
        if FK[2] > 0 then
          Exit(B);
        if FK[0] > 0 then
          Exit(IntersectRects(A, B));
        Exit(TRectF.Create(0, 0, 0, 0));
      end;
  end;
  Result := UnionRects(A, B);
end;

{ the arithmetic one has a filter of its own; for the others there are ways of mixing }
function TFEComposite.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
const
  kModes: array[TCompositeOperator] of TSkBlendMode = (kSkBlendSrcOver, kSkBlendSrcIn, kSkBlendSrcOut, kSkBlendSrcATop,
    kSkBlendXor, kSkBlendSrc, kSkBlendPlus);
var
  Foreground, Background: ISkImageFilter;
  Crop: TSkRect;
begin
  { it can also work with invalid pixels, and puts them right itself if asked to }
  Foreground := BuildImageFilter(FInputs[0], FSpace, not MayGiveInvalidPixels);
  Background := BuildImageFilter(FInputs[1], FSpace, not MayGiveInvalidPixels);
  if FOperator = kCompositeArithmetic then
    Result := SkMakeArithmeticFilter(FK, KeepsPremul, Background, Foreground, CropRect(Crop))
  else
    Result := SkMakeBlendFilter(kModes[FOperator], Background, Foreground, CropRect(Crop));
end;

{ TFEConvolveMatrix }

constructor TFEConvolveMatrix.Create(AFilter: TFilter; const Order: TSize; Divisor, Bias: Single;
  const Target: TPoint; Mode: TSkTileMode; PreservesAlpha: Boolean; const Kernel: TSkSingles);
begin
  inherited Create(AFilter);
  FOrder := Order;
  FDivisor := Divisor;
  FBias := Bias;
  FTarget := Target;
  FMode := Mode;
  FPreservesAlpha := PreservesAlpha;
  FKernel := Kernel;
end;

{ the kernel must have just as many numbers as its size says, and its target must be in it }
function TFEConvolveMatrix.IsValid: Boolean;
begin
  Result := (FOrder.Width > 0) and (FOrder.Height > 0) and (Int64(FOrder.Width) * FOrder.Height = Length(FKernel)) and
    (FTarget.X >= 0) and (FTarget.X < FOrder.Width) and (FTarget.Y >= 0) and (FTarget.Y < FOrder.Height);
end;

function TFEConvolveMatrix.MapEffect(const R: TRectF): TRectF;
begin
  Result := R;
  if IsValid then
    Result := TRectF.Create(R.X - FTarget.X, R.Y - FTarget.Y, R.Width + FOrder.Width, R.Height + FOrder.Height);
end;

function TFEConvolveMatrix.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  What: TSkConvolution;
  Divisor: Single;
  I: LongInt;
  Crop: TSkRect;
begin
  if not IsValid then
    { with wrong values nothing is drawn }
    Exit(TransparentBlack);
  Divisor := FDivisor;
  { without a divisor the picture stays as bright as it was }
  if Divisor = 0 then
  begin
    for I := 0 to High(FKernel) do
      Divisor := Divisor + FKernel[I];
    if Divisor = 0 then
      Divisor := 1;
  end;
  What.Width := FOrder.Width;
  What.Height := FOrder.Height;
  What.OffsetX := FTarget.X;
  What.OffsetY := FTarget.Y;
  SetLength(What.Kernel, Length(FKernel));
  { Skia has the kernel the other way round }
  for I := 0 to High(FKernel) do
    What.Kernel[I] := FKernel[High(FKernel) - I];
  What.Gain := 1 / Divisor;
  What.Bias := FBias * 255;
  What.WithAlpha := not FPreservesAlpha;
  Result := SkMakeConvolutionFilter(What, FMode, InputFilter(0), CropRect(Crop));
end;

{ TFEDisplacementMap }

constructor TFEDisplacementMap.Create(AFilter: TFilter; ChannelX, ChannelY: LongInt; Scale: Single);
begin
  inherited Create(AFilter);
  FChannelX := ChannelX;
  FChannelY := ChannelY;
  FScale := Scale;
end;

{ the second input only says how far, so it adds no room }
function TFEDisplacementMap.MapInputs(const R: TRectF): TRectF;
begin
  Result := FInputs[0].MapRect(R);
end;

{ the middle of the colours means no move, so half of the scale each way }
function TFEDisplacementMap.MapEffect(const R: TRectF): TRectF;
var
  X, Y: Single;
begin
  X := FFilter.ApplyHorizontalScale(Abs(FScale) / 2);
  Y := FFilter.ApplyVerticalScale(Abs(FScale) / 2);
  Result := R;
  Result.Outset(TOutsetsF.TLBR(Y, X, Y, X));
end;

function TFEDisplacementMap.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  { how long it takes would tell others what is there }
  if FInputs[1].IsTainted then
    Exit(InputFilter(0));
  Result := SkMakeDisplacementFilter(FChannelX, FChannelY, FFilter.ApplyHorizontalScale(FScale), InputFilter(1),
    InputFilter(0), CropRect(Crop));
end;

{ --- blur and shadow --- }

{ of the three boxes that are as good as a blur }
function BlurOutset(Std: Single): Single;
const
  kTwoPi: Single = 2 * Single(3.14159265358979323846);
var
  Size: LongInt;
begin
  if Std = 0 then
    Exit(0);
  Size := Max(2, SkFloorToInt(Std * (Single(0.75) * Single(Sqrt(kTwoPi))) + Single(0.5)));
  Result := Single(3) * Size * Single(0.5);
end;

function MapRectForBlur(const R: TRectF; StdX, StdY: Single): TRectF;
var
  X, Y: Single;
begin
  X := BlurOutset(StdX);
  Y := BlurOutset(StdY);
  Result := R;
  Result.Outset(TOutsetsF.TLBR(Y, X, Y, X));
end;

function MapRectForDropShadow(const R: TRectF; StdX, StdY: Single; const Offset: TVector2dF): TRectF;
begin
  Result := R;
  Result.Offset(Offset.X, Offset.Y);
  { the shadow, and what throws it }
  Result := UnionRects(MapRectForBlur(Result, StdX, StdY), R);
end;

constructor TFEGaussianBlur.Create(AFilter: TFilter; StdX, StdY: Single);
begin
  inherited Create(AFilter);
  FStdX := StdX;
  FStdY := StdY;
end;

function TFEGaussianBlur.MapEffect(const R: TRectF): TRectF;
begin
  Result := MapRectForBlur(R, FFilter.ApplyHorizontalScale(FStdX), FFilter.ApplyVerticalScale(FStdY));
end;

function TFEGaussianBlur.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeBlurFilter(FFilter.ApplyHorizontalScale(FStdX), FFilter.ApplyVerticalScale(FStdY), InputFilter(0),
    CropRect(Crop));
end;

constructor TFEDropShadow.Create(AFilter: TFilter; StdX, StdY, DX, DY: Single; const Color: TColor; Opacity: Single);
begin
  inherited Create(AFilter);
  FStdX := StdX;
  FStdY := StdY;
  FDX := DX;
  FDY := DY;
  FColor := Color;
  FOpacity := Opacity;
end;

function TFEDropShadow.MapEffect(const R: TRectF): TRectF;
begin
  Result := MapRectForDropShadow(R, FFilter.ApplyHorizontalScale(FStdX), FFilter.ApplyVerticalScale(FStdY),
    TVector2dF.Create(FFilter.ApplyHorizontalScale(FDX), FFilter.ApplyVerticalScale(FDY)));
end;

function TFEDropShadow.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Color: TColor;
  Crop: TSkRect;
begin
  { the colour is changed as its input is }
  Color := FColor;
  Color.Alpha := FOpacity * Color.Alpha;
  Color := AdaptColor(Color);
  Result := SkMakeDropShadowFilter(FFilter.ApplyHorizontalScale(FDX), FFilter.ApplyVerticalScale(FDY),
    FFilter.ApplyHorizontalScale(FStdX), FFilter.ApplyVerticalScale(FStdY), Color.ToSkColor4f, False, InputFilter(0),
    CropRect(Crop));
end;

{ TFEFlood }

constructor TFEFlood.Create(AFilter: TFilter; const Color: TSkColor4f; Opacity: Single);
begin
  inherited Create(AFilter);
  FColor := Color;
  { its opacity goes into the colour }
  FColor.A := FColor.A * Opacity;
  FSpace := kInterpolationSpaceSRGB;
  FHasFixedSpace := True;
end;

function TFEFlood.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeColorFilterFilter(SkMakeBlendColorFilter(FColor, kSkBlendSrc), nil, CropRect(Crop));
end;

{ TFELighting }

{ both kinds are the same but for how the light is thrown back }
constructor TFELighting.CreateDiffuse(AFilter: TFilter; const Color: TColor; SurfaceScale, Constant: Single;
  const Light: TLightSource);
begin
  CreateSpecular(AFilter, Color, SurfaceScale, 0, 0, Light);
  FDiffuse := Max(Constant, 0);
end;

constructor TFELighting.CreateSpecular(AFilter: TFilter; const Color: TColor; SurfaceScale, Constant,
  Exponent: Single; const Light: TLightSource);
begin
  inherited Create(AFilter);
  FColor := Color;
  FSurfaceScale := SurfaceScale;
  FSpecular := Max(Constant, 0);
  { the specification allows no more than this }
  FExponent := EnsureRange(Exponent, 1, 128);
  FLight := Light;
end;

function TFELighting.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  What: TSkLighting;
  Color: TSkColor;
  Azimuth, Elevation, Angle, K: Single;
  I: LongInt;
  Crop: TSkRect;
begin
  { without a light it is dark }
  if not FLight.IsKnown then
    Exit(TransparentBlack);
  What := Default(TSkLighting);
  What.Kind := FLight.Kind;
  { with a constant of 0 it is no different from a diffuse one }
  What.IsSpecular := FSpecular > 0;
  What.Depth := FSurfaceScale;
  K := FDiffuse;
  { how strong it is thrown back }
  if What.IsSpecular then
  begin
    What.Shininess := FExponent;
    K := FSpecular;
  end;
  Color := AdaptColor(FColor).Rgb;
  for I := 0 to 2 do
    { the colour of the light, times how much of it comes back }
    What.Color[I] := Single((Color shr (16 - 8 * I)) and $FF) * Single(K / 255);
  case FLight.Kind of
    { a far light has only a direction }
    kSkDistantLight:
      begin
        Azimuth := Deg2rad(FLight.Azimuth);
        Elevation := Deg2rad(FLight.Elevation);
        What.Direction.X := CosF(Azimuth) * CosF(Elevation);
        What.Direction.Y := SinF(Azimuth) * CosF(Elevation);
        What.Direction.Z := SinF(Elevation);
      end;
    kSkPointLight: What.Location := FLight.Position;
    kSkSpotLight:
      { a spotlight has a place, a direction, and a cone that it fills }
      begin
        What.Location := FLight.Position;
        What.Direction.X := FLight.PointsAt.X - FLight.Position.X;
        What.Direction.Y := FLight.PointsAt.Y - FLight.Position.Y;
        What.Direction.Z := FLight.PointsAt.Z - FLight.Position.Z;
        What.Falloff := FLight.SpecularExponent;
        Angle := FLight.LimitingConeAngle;
        { without a limit it is half of all directions }
        if (Angle = 0) or (Angle > 90) or (Angle < -90) then
          Angle := 90;
        What.CosCutoff := CosF(Angle * (Single(3.14159265) / 180));
      end;
  end;
  Result := SkMakeLightingFilter(What, InputFilter(0), CropRect(Crop));
end;

{ TFEMerge }

function TFEMerge.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Inputs: TSkImageFilters;
  I: LongInt;
  Crop: TSkRect;
begin
  SetLength(Inputs, InputCount);
  for I := 0 to High(Inputs) do
    Inputs[I] := InputFilter(I);
  Result := SkMakeMergeFilter(Inputs, CropRect(Crop));
end;

{ TFEMorphology }

constructor TFEMorphology.Create(AFilter: TFilter; IsDilate: Boolean; RadiusX, RadiusY: Single);
begin
  inherited Create(AFilter);
  FIsDilate := IsDilate;
  FRadiusX := Max(RadiusX, 0);
  FRadiusY := Max(RadiusY, 0);
end;

{ thicker shapes need more room; thinner ones get the same, which does no harm }
function TFEMorphology.MapEffect(const R: TRectF): TRectF;
var
  X, Y: Single;
begin
  X := FFilter.ApplyHorizontalScale(FRadiusX);
  Y := FFilter.ApplyVerticalScale(FRadiusY);
  Result := R;
  Result.Outset(TOutsetsF.TLBR(Y, X, Y, X));
end;

function TFEMorphology.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeMorphologyFilter(FIsDilate, FFilter.ApplyHorizontalScale(FRadiusX),
    FFilter.ApplyVerticalScale(FRadiusY), InputFilter(0), CropRect(Crop));
end;

{ TFEOffset }

constructor TFEOffset.Create(AFilter: TFilter; DX, DY: Single);
begin
  inherited Create(AFilter);
  FDX := DX;
  FDY := DY;
end;

function TFEOffset.MapEffect(const R: TRectF): TRectF;
begin
  Result := R;
  Result.Offset(FFilter.ApplyHorizontalScale(FDX), FFilter.ApplyVerticalScale(FDY));
end;

function TFEOffset.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Crop: TSkRect;
begin
  Result := SkMakeOffsetFilter(FFilter.ApplyHorizontalScale(FDX), FFilter.ApplyVerticalScale(FDY), InputFilter(0),
    CropRect(Crop));
end;

{ TFETile }

constructor TFETile.Create(AFilter: TFilter);
begin
  inherited Create(AFilter);
  Kind := kFilterEffectTile;
end;

{ it fills its bounds, however small its input is }
function TFETile.MapInputs(const R: TRectF): TRectF;
begin
  Result := AbsoluteBounds;
end;

function TFETile.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  Input: ISkImageFilter;
  Source: TRectF;
begin
  Input := InputFilter(0);
  if Input = nil then
    Exit(nil);
  { the source has no size of its own but that of the filter }
  if FInputs[0].Kind = kFilterEffectSource then
    Source := FFilter.Region
  else
    Source := FInputs[0].Subregion;
  Result := SkMakeTileFilter(ToSkRect(FFilter.MapLocalRectToAbsoluteRect(Source)),
    ToSkRect(FFilter.MapLocalRectToAbsoluteRect(Subregion)), Input);
end;

{ TFETurbulence }

constructor TFETurbulence.Create(AFilter: TFilter; IsFractal: Boolean; FrequencyX, FrequencyY: Single;
  Octaves: LongInt; Seed: Single; IsStitched: Boolean);
begin
  inherited Create(AFilter);
  FIsFractal := IsFractal;
  FFrequencyX := FrequencyX;
  FFrequencyY := FrequencyY;
  FOctaves := Octaves;
  FSeed := Seed;
  FIsStitched := IsStitched;
end;

function TFETurbulence.MakeFilter(KeepsPremul: Boolean): ISkImageFilter;
var
  X, Y: Single;
  Width, Height: LongInt;
  Crop: TSkRect;
begin
  X := FFrequencyX;
  Y := FFrequencyY;
  { the specification has nothing for these, so there is no pattern at all }
  if (X < 0) or (Y < 0) then
  begin
    X := 0;
    Y := 0;
  end;
  Width := 0;
  Height := 0;
  { with these the noise fits together when it is repeated }
  if FIsStitched then
  begin
    Width := FloatSaturateToInt(Subregion.Width);
    Height := FloatSaturateToInt(Subregion.Height);
  end;
  { more than 9 octaves cannot be seen }
  Result := SkMakeShaderFilter(SkMakeNoiseShader(FIsFractal, X / FFilter.Scale, Y / FFilter.Scale, Min(FOctaves, 9),
    FSeed, Width, Height), False, CropRect(Crop));
end;

end.
