{ skia.effect_shaders - shaders that work on the colours of other shaders, or make noise. After
  src/shaders/SkBlendShader.cpp, SkPerlinNoiseShaderImpl.*, src/core/SkKnownRuntimeEffects.cpp,
  src/sksl/sksl_rt_shader.sksl and the stage perlin_noise of src/opts/SkRasterPipeline_opts.h
  of the Skia that is in Chromium 150. Copyright 2013, 2023, 2024 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: Skia has most of these as programs in a language of its own, SkSL.
  Here they are Pascal, with the same calculations in the same order. }
unit skia.effect_shaders;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.blend_mode, skia.rect, skia.shader;

type
  TSkFour = array[0..3] of Single;
  TSkSingles = array of Single;

  { how many numbers beside and below each other, and which of them is for the pixel itself }
  TSkConvolution = record
    Width, Height, OffsetX, OffsetY: LongInt;
    Kernel: TSkSingles;
    { the sum is Gain times as much, and Bias, from 0 to 1, more }
    Gain, Bias: Single;
    { otherwise alpha stays as it is }
    WithAlpha: Boolean;
  end;

  TSkLightKind = (kSkDistantLight, kSkPointLight, kSkSpotLight);

  TSkLighting = record
    Kind: TSkLightKind;
    IsSpecular: Boolean;
    { of the surface where it is opaque }
    Depth: Single;
    Shininess: Single;
    Location, Direction: TSkPoint3;
    Falloff, CosCutoff: Single;
    { red, green and blue, how much it reflects already in them }
    Color: array[0..2] of Single;
  end;

{ Src drawn on Dst }
function SkMakeBlendShader(Mode: TSkBlendMode; const Dst, Src: ISkShader): ISkShader;
{ K[0] Src Dst + K[1] Src + K[2] Dst + K[3] }
function SkMakeArithmeticShader(const K: TSkFour; KeepsPremul: Boolean; const Dst, Src: ISkShader): ISkShader;
{ stitched if it has a size, so that it can be repeated. nil if the numbers mean nothing }
function SkMakeNoiseShader(IsFractal: Boolean; FrequencyX, FrequencyY: Single; Octaves: LongInt;
  Seed: Single; TileWidth, TileHeight: LongInt): ISkShader;
{ nothing outside of Bounds, whose edges are smooth }
function SkMakeDecalShader(const Image: ISkShader; const Bounds: TSkRect): ISkShader;
{ colours moved by what the channels ChannelX and ChannelY of Map say }
function SkMakeDisplacementShader(const Map, Colors: ISkShader; ScaleX, ScaleY: Single;
  ChannelX, ChannelY: LongInt): ISkShader;
{ which way a surface looks that is as high as Alphas is opaque }
function SkMakeNormalShader(const Alphas: ISkShader; const Edges: TSkRect; Depth: Single): ISkShader;
function SkMakeLightingShader(const Normals: ISkShader; const Lighting: TSkLighting): ISkShader;
{ the most of 2 Radius + 1 pixels next to each other, or the least }
function SkMakeLinearMorphologyShader(const Child: ISkShader; IsDilate, IsVertical: Boolean;
  Radius: LongInt): ISkShader;
{ of two pixels, so far on either side }
function SkMakeSparseMorphologyShader(const Child: ISkShader; IsDilate, IsVertical: Boolean;
  Radius: LongInt): ISkShader;
function SkMakeConvolutionShader(const Child: ISkShader; const What: TSkConvolution): ISkShader;

implementation

uses base.content_hash, skia.color, skia.matrix, skia.raster_pipeline, skia.raster_pipeline_high;

type
  { colours of a few pixels }
  TColors = array[0..3] of TSkLanes;

  TSkEffectShader = class;

  TSkEffectStep = class(TSkPipelineStep)
  private
    FShader: TSkEffectShader;
    FChildren: array[0..1] of TSkRasterPipeline;
    FState: TSkHighState;
  public
    { the places that were asked for }
    X, Y: TSkLanes;
    Count: LongInt;
    procedure Run(var S: TSkHighState); override;
    { colours of a child }
    procedure Eval(Child: LongInt; const AX, AY: TSkLanes; out C: TColors);
    procedure EvalNear(Child: LongInt; DX, DY: Single; out C: TColors);
  end;

  TSkEffectShader = class(TSkShader)
  protected
    { nil stands for one that draws nothing }
    FChildren: array[0..1] of ISkShader;
    FChildCount: LongInt;
    { the child is only asked for the places that this one is asked for }
    FPassesThrough: array[0..1] of Boolean;
    procedure Shade(Step: TSkEffectStep; out C: TColors); virtual; abstract;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

function Clamp01(X: Single): Single; inline;
begin
  { no number becomes 0 }
  if not (X > 0) then
    Result := 0
  else if X > 1 then
    Result := 1
  else
    Result := X;
end;

{ as on a graphics card }
function Dot(const A, B: TSkPoint3): Single; inline;
begin
  Result := Mad(A.X, B.X, Mad(A.Y, B.Y, A.Z * B.Z));
end;

{ made so long that its length is 1 }
function Normalized(const P: TSkPoint3): TSkPoint3;
var
  Long: Single;
begin
  Long := Sqrt(Dot(P, P));
  Result.X := P.X / Long;
  Result.Y := P.Y / Long;
  Result.Z := P.Z / Long;
end;

{ ---- running them ------------------------------------------------------------------ }

procedure TSkEffectStep.Run(var S: TSkHighState);
var
  C: TColors;
begin
  { the places come in where red and green are kept }
  X := S.R;
  Y := S.G;
  Count := S.Count;
  FState.Count := S.Count;
  FState.X := S.X;
  FState.Y := S.Y;
  { the shader works out the colours, and asks its children on the way }
  FShader.Shade(Self, C);
  S.R := C[0];
  S.G := C[1];
  S.B := C[2];
  S.A := C[3];
end;

procedure TSkEffectStep.Eval(Child: LongInt; const AX, AY: TSkLanes; out C: TColors);
begin
  { the other shader has steps of its own, which run on the same few pixels }
  FState.R := AX;
  FState.G := AY;
  FChildren[Child].RunOn(FState);
  C[0] := FState.R;
  C[1] := FState.G;
  C[2] := FState.B;
  C[3] := FState.A;
end;

{ a neighbour of the pixel }
procedure TSkEffectStep.EvalNear(Child: LongInt; DX, DY: Single; out C: TColors);
var
  AX, AY: TSkLanes;
  I: LongInt;
begin
  { the same places, moved a little }
  for I := 0 to Count - 1 do
  begin
    AX[I] := X[I] + DX;
    AY[I] := Y[I] + DY;
  end;
  Eval(Child, AX, AY, C);
end;

function TSkEffectShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var
  Rest, ForChild: TSkMatrixRec;
  Step: TSkEffectStep;
  I: LongInt;
begin
  { from pixels to the space of the shader }
  if not Matrix.Apply(P, TSkMatrix.Identity, Rest) then
    Exit(False);
  { all of the shader is one step here }
  Step := TSkEffectStep.Create;
  P.Arena.Own(Step);
  Step.FShader := Self;
  for I := 0 to FChildCount - 1 do
  begin
    Step.FChildren[I] := TSkRasterPipeline.Create(P.Arena);
    { a child that is asked for other places can't rely on the matrix }
    ForChild := Rest;
    if not FPassesThrough[I] then
      ForChild.IsTotalValid := False;
    if FChildren[I] = nil then
      Step.FChildren[I].AppendConstantColor(TSkColor4f.Create(0, 0, 0, 0))
    else if not FChildren[I].AppendStages(Step.FChildren[I], Rec, ForChild) then
      Exit(False);
  end;
  P.Append(TSkPipelineOp.Custom, Step);
  Result := True;
end;

{ ---- two over each other ----------------------------------------------------------- }

{ the simple modes are steps of the pipeline }
type
  TSkBlendShader = class(TSkShader)
  private
    FMode: TSkBlendMode;
    FDst, FSrc: ISkShader;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  { four numbers: k1 to k4 of feComposite }
  TSkArithmeticShader = class(TSkEffectShader)
  private
    FK: TSkFour;
    FKeepsPremul: Boolean;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

{ needs only the steps that there are }
function TSkBlendShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var
  Kept: Pointer;
begin
  { the lower colour is kept while the upper one is worked out }
  Kept := P.Arena.Alloc(SizeOf(TColors));
  if not FDst.AppendStages(P, Rec, Matrix) then
    Exit(False);
  P.Append(TSkPipelineOp.StoreSrc, Kept);
  if not FSrc.AppendStages(P, Rec, Matrix) then
    Exit(False);
  P.Append(TSkPipelineOp.LoadDst, Kept);
  P.AppendBlendMode(FMode);
  Result := True;
end;

function SkMakeBlendShader(Mode: TSkBlendMode; const Dst, Src: ISkShader): ISkShader;
var
  Made: TSkBlendShader;
begin
  { these do not need both }
  case Mode of
    kSkBlendClear: Exit(SkMakeColorShader(TSkColor4f.Create(0, 0, 0, 0)));
    kSkBlendDst: Exit(Dst);
    kSkBlendSrc: Exit(Src);
  end;
  Made := TSkBlendShader.Create;
  Made.FMode := Mode;
  Made.FDst := Dst;
  Made.FSrc := Src;
  Result := Made;
end;

{ result = k1 s d + k2 s + k3 d + k4 }
function SkMakeArithmeticShader(const K: TSkFour; KeepsPremul: Boolean; const Dst, Src: ISkShader): ISkShader;
var
  Made: TSkArithmeticShader;
begin
  Made := TSkArithmeticShader.Create;
  Made.FK := K;
  Made.FKeepsPremul := KeepsPremul;
  Made.FChildCount := 2;
  { the first child is what is drawn }
  Made.FChildren[0] := Src;
  Made.FChildren[1] := Dst;
  Made.FPassesThrough[0] := True;
  Made.FPassesThrough[1] := True;
  Result := Made;
end;

{ for all pixels of the step }
procedure TSkArithmeticShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  Src, Dst: TColors;
  I, J: LongInt;
  Sum, Most: Single;
begin
  { both colours at the same places }
  Step.Eval(0, Step.X, Step.Y, Src);
  Step.Eval(1, Step.X, Step.Y, Dst);
  { alpha comes first, as the others may not be more }
  for J := 3 downto 0 do
    for I := 0 to Step.Count - 1 do
    begin
      Sum := Single(Single(FK[0] * Src[J][I]) * Dst[J][I]) + Single(FK[1] * Src[J][I]);
      Sum := Sum + Single(FK[2] * Dst[J][I]);
      Sum := Clamp01(Sum + FK[3]);
      if FKeepsPremul and (J < 3) then
      begin
        Most := C[3][I];
        if Sum > Most then
          Sum := Most;
      end;
      C[J][I] := Sum;
    end;
end;

{ ---- noise ------------------------------------------------------------------------- }

const
  kBlockSize = 256;

type
  TSkNoiseShader = class(TSkEffectShader)
  private
    FIsFractal, FIsStitched: Boolean;
    FFrequencyX, FFrequencyY, FStitchX, FStitchY: Single;
    FOctaves, FSeed: LongInt;
    FSelector: array[0..kBlockSize - 1] of Byte;
    { of each channel, directions with 0 for -1 and 65535 for 1 }
    { they went through a number from 0 to 65535, as in Skia, where they are kept in a picture }
    FNoise: array[0..3, 0..kBlockSize - 1, 0..1] of Single;
    function Random: LongInt;
    procedure Init(Seed: Single);
    procedure Stitch(Width, Height: Single);
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

const
  kRandMaximum = 2147483647;

{ the noise has to be the same in every browser }
function TSkNoiseShader.Random: LongInt;
const
  kAmplitude = 16807;
  kQ = 127773;
  kR = 2836;
begin
  { the way that the svg standard gives, which never needs large numbers }
  Result := LongInt(kAmplitude * (FSeed mod kQ) - kR * (FSeed div kQ));
  if Result <= 0 then
    Inc(Result, kRandMaximum);
  FSeed := Result;
end;

{ mixes the numbers 0 to 255 and makes a direction for each }
procedure TSkNoiseShader.Init(Seed: Single);
const
  kHalfMax: Single = 32767.5;
  { and back }
  kTo1: Single = 2 / 65535;
var
  Channel, I, J, K: LongInt;
  Kept: Byte;
  Raw: array[0..3, 0..kBlockSize - 1, 0..1] of Word;
  Gradient: TSkPoint;
begin
  FSeed := FloatSaturateToInt(Seed);
  { the seed has to be from 1 up to the maximum }
  if FSeed <= 0 then
    FSeed := -(FSeed mod (kRandMaximum - 1)) + 1;
  if FSeed > kRandMaximum - 1 then
    FSeed := kRandMaximum - 1;
  { two numbers for each direction, in the order of the standard }
  for Channel := 0 to 3 do
    for I := 0 to kBlockSize - 1 do
    begin
      FSelector[I] := I;
      Raw[Channel][I][0] := Random mod (2 * kBlockSize);
      Raw[Channel][I][1] := Random mod (2 * kBlockSize);
    end;
  { the order of the 256 is mixed up }
  for I := kBlockSize - 1 downto 1 do
  begin
    Kept := FSelector[I];
    J := Random mod kBlockSize;
    FSelector[I] := FSelector[J];
    FSelector[J] := Kept;
  end;
  for Channel := 0 to 3 do
    for I := 0 to kBlockSize - 1 do
    begin
      { in the mixed order from here on }
      K := FSelector[I];
      Gradient.X := Single(Raw[Channel][K][0] - kBlockSize) * Single(1 / kBlockSize);
      Gradient.Y := Single(Raw[Channel][K][1] - kBlockSize) * Single(1 / kBlockSize);
      { only the direction counts, so the length is made 1 }
      Gradient.Normalize;
      FNoise[Channel][I][0] := Mad(SkRoundToInt(Single(Gradient.X + 1) * kHalfMax), kTo1, -1);
      FNoise[Channel][I][1] := Mad(SkRoundToInt(Single(Gradient.Y + 1) * kHalfMax), kTo1, -1);
    end;
end;

procedure TSkNoiseShader.Stitch(Width, Height: Single);

  { so that a whole number of waves fits }
  procedure Fit(var Frequency: Single; Size: Single);
  var
    Low_, High_: Single;
  begin
    { none, so nothing has to fit }
    if Frequency = 0 then
      Exit;
    { the next one below and the next one above }
    Low_ := SkFloor(Single(Size * Frequency)) / Size;
    High_ := SkCeil(Single(Size * Frequency)) / Size;
    { the one that changes less }
    if (Low_ <> 0) and (Single(Frequency / Low_) < Single(High_ / Frequency)) then
      Frequency := Low_
    else
      Frequency := High_;
  end;

  function Wrap(Size: Single): Single;
  begin
    Result := SkMin(SkRoundToInt(Size), kRandMaximum - 4096);
  end;

begin
  { waves fit into the tile, and so it can be put side by side }
  Fit(FFrequencyX, Width);
  Fit(FFrequencyY, Height);
  FStitchX := Wrap(Width * FFrequencyX);
  { the numbers begin anew at these places }
  FStitchY := Wrap(Height * FFrequencyY);
  FIsStitched := True;
end;

{ smooth noise: directions at the corners, mixed in between }
procedure TSkNoiseShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  I, Octave, Channel: LongInt;
  X, Y, StitchX, StitchY, Ratio, FloorX, FloorY, CeilX, CeilY, FractX, FractY, SmoothX, SmoothY,
    Upper, Lower, Noise: Single;
  LatticeX, LatticeY, B00, B10, B01, B11: LongInt;
  Sum: array[0..3] of Single;

  { how much the direction at one corner says about this place }
  function Along(Index: LongInt; DX, DY: Single): Single; inline;
  var
    V: PSingle;
  begin
    V := @FNoise[Channel][Index][0];
    { how far the place lies in that direction }
    Result := Mad(V[0], DX, V[1] * DY);
  end;

  function Lerp(From, Till, T: Single): Single; inline;
  begin
    Result := Mad(Till - From, T, From);
  end;

begin
  for I := 0 to Step.Count - 1 do
  begin
    { the middle of the pixel, counted in waves }
    X := Single(Step.X[I] + Single(0.5)) * FFrequencyX;
    Y := Single(Step.Y[I] + Single(0.5)) * FFrequencyY;
    for Channel := 0 to 3 do
      Sum[Channel] := 0;
    { each octave is twice as fine and half as strong }
    StitchX := FStitchX;
    StitchY := FStitchY;
    Ratio := 1;
    for Octave := 1 to FOctaves do
    begin
      { the four corners around the place }
      FloorX := SkFloor(X);
      FloorY := SkFloor(Y);
      CeilX := FloorX + 1;
      CeilY := FloorY + 1;
      FractX := X - FloorX;
      FractY := Y - FloorY;
      { after the end of the tile it begins again }
      if FIsStitched then
      begin
        if FloorX >= StitchX then
          FloorX := FloorX - StitchX;
        if FloorY >= StitchY then
          FloorY := FloorY - StitchY;
        if CeilX >= StitchX then
          CeilX := CeilX - StitchX;
        if CeilY >= StitchY then
          CeilY := CeilY - StitchY;
      end;
      { the corner's place in the list of directions, by way of the mixed numbers }
      LatticeX := FSelector[FloatSaturateToInt(FloorX) and 255];
      LatticeY := FSelector[FloatSaturateToInt(CeilX) and 255];
      B00 := FloatSaturateToInt(LatticeX + FloorY) and 255;
      B10 := FloatSaturateToInt(LatticeY + FloorY) and 255;
      B01 := FloatSaturateToInt(LatticeX + CeilY) and 255;
      B11 := FloatSaturateToInt(LatticeY + CeilY) and 255;
      { slow at both ends, so that no lines are seen where squares meet }
      SmoothX := Single(FractX * FractX) * Single(Single(3) - Single(Single(2) * FractX));
      SmoothY := Single(FractY * FractY) * Single(Single(3) - Single(Single(2) * FractY));
      for Channel := 0 to 3 do
      begin
        { along the top, along the bottom, and then between the two }
        Upper := Lerp(Along(B00, FractX, FractY), Along(B10, FractX - 1, FractY), SmoothX);
        Lower := Lerp(Along(B01, FractX, FractY - 1), Along(B11, FractX - 1, FractY - 1), SmoothX);
        Noise := Lerp(Upper, Lower, SmoothY);
        { turbulence has sharp folds instead }
        if not FIsFractal then
          Noise := Abs(Noise);
        Sum[Channel] := Mad(Noise, Ratio, Sum[Channel]);
      end;
      X := X * 2;
      Y := Y * 2;
      StitchX := StitchX * 2;
      StitchY := StitchY * 2;
      Ratio := Ratio * Single(0.5);
    end;
    { from -1 and 1 to 0 and 1 }
    if FIsFractal then
      for Channel := 0 to 3 do
        Sum[Channel] := Mad(Sum[Channel], 0.5, 0.5);
    { multiplied by alpha }
    for Channel := 0 to 2 do
      C[Channel][I] := Clamp01(Sum[Channel]) * Sum[3];
    C[3][I] := Clamp01(Sum[3]);
  end;
end;

function SkMakeNoiseShader(IsFractal: Boolean; FrequencyX, FrequencyY: Single; Octaves: LongInt;
  Seed: Single; TileWidth, TileHeight: LongInt): ISkShader;
var
  Made: TSkNoiseShader;
begin
  { numbers that mean nothing }
  if not (FrequencyX >= 0) or not (FrequencyY >= 0) or not SkIsFinite(FrequencyX, FrequencyY) or
    not SkIsFinite(Seed) or (Octaves < 0) or (Octaves > 255) or (TileWidth < 0) or (TileHeight < 0) then
    Exit(nil);
  { without octaves there is one colour }
  if Octaves = 0 then
    if IsFractal then
      Exit(SkMakeColorShader(TSkColor4f.Create(0.5, 0.5, 0.5, 0.5)))
    else
      Exit(SkMakeColorShader(TSkColor4f.Create(0, 0, 0, 0)));
  Made := TSkNoiseShader.Create;
  { the same numbers that feTurbulence has }
  Made.FIsFractal := IsFractal;
  Made.FFrequencyX := FrequencyX;
  Made.FFrequencyY := FrequencyY;
  Made.FOctaves := Octaves;
  Made.Init(Seed);
  if (TileWidth > 0) and (TileHeight > 0) then
    Made.Stitch(TileWidth, TileHeight);
  Result := Made;
end;

{ ---- one from another -------------------------------------------------------------- }

type
  { a picture that ends at its bounds, with smooth edges }
  TSkDecalShader = class(TSkEffectShader)
  private
    FBounds: TSkRect;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

  { the colours of one picture moved by those of another }
  TSkDisplacementShader = class(TSkEffectShader)
  private
    FScaleX, FScaleY: Single;
    FChannelX, FChannelY: LongInt;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

  { a height for each pixel becomes the direction of its surface }
  TSkNormalShader = class(TSkEffectShader)
  private
    FEdges: TSkRect;
    FNegDepth: Single;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

  { light on such a surface }
  TSkLightingShader = class(TSkEffectShader)
  private
    FWhat: TSkLighting;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

  { makes shapes thicker or thinner }
  TSkMorphologyShader = class(TSkEffectShader)
  private
    FFlip, FDX, FDY: Single;
    FRadius: LongInt;
    FIsSparse: Boolean;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

  { each pixel from its neighbours, with a weight for each }
  TSkConvolutionShader = class(TSkEffectShader)
  private
    FWhat: TSkConvolution;
  protected
    procedure Shade(Step: TSkEffectStep; out C: TColors); override;
  end;

procedure TSkDecalShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  I, J: LongInt;
  Part: Single;
begin
  Step.Eval(0, Step.X, Step.Y, C);
  { how much of the pixel is within, side by side }
  for I := 0 to Step.Count - 1 do
  begin
    { the distance to each of the four sides, at most 1 }
    Part := Clamp01(Step.X[I] - FBounds.Left + Single(0.5)) * Clamp01(Step.Y[I] - FBounds.Top + Single(0.5));
    Part := Part * Clamp01(FBounds.Right - Step.X[I] + Single(0.5));
    Part := Part * Clamp01(FBounds.Bottom - Step.Y[I] + Single(0.5));
    for J := 0 to 3 do
      C[J][I] := C[J][I] * Part;
  end;
end;

{ one child, and the box }
function SkMakeDecalShader(const Image: ISkShader; const Bounds: TSkRect): ISkShader;
var
  Made: TSkDecalShader;
begin
  Made := TSkDecalShader.Create;
  Made.FChildCount := 1;
  Made.FChildren[0] := Image;
  Made.FPassesThrough[0] := True;
  Made.FBounds := Bounds;
  Result := Made;
end;

{ feDisplacementMap }
procedure TSkDisplacementShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  Map: TColors;
  X, Y: TSkLanes;
  I: LongInt;

  function Displaced(Channel: LongInt; Scale: Single): Single;
  begin
    Result := Map[Channel][I];
    { colours are multiplied by alpha, and the map is meant without that }
    if Channel < 3 then
      Result := Result * UnpremulScale(Map[3][I]);
    { half stands for not moved }
    Result := Scale * Single(Clamp01(Result) - Single(0.5));
  end;

begin
  { the map first, then the colours at the places it says }
  Step.Eval(0, Step.X, Step.Y, Map);
  for I := 0 to Step.Count - 1 do
  begin
    X[I] := Step.X[I] + Displaced(FChannelX, FScaleX);
    Y[I] := Step.Y[I] + Displaced(FChannelY, FScaleY);
  end;
  Step.Eval(1, X, Y, C);
end;

{ nothing to move, nothing to see }
function SkMakeDisplacementShader(const Map, Colors: ISkShader; ScaleX, ScaleY: Single;
  ChannelX, ChannelY: LongInt): ISkShader;
var
  Made: TSkDisplacementShader;
begin
  if Colors = nil then
    Exit(nil);
  Made := TSkDisplacementShader.Create;
  Made.FChildCount := 2;
  Made.FChildren[0] := Map;
  Made.FChildren[1] := Colors;
  Made.FPassesThrough[0] := True;
  Made.FScaleX := ScaleX;
  Made.FScaleY := ScaleY;
  Made.FChannelX := ChannelX;
  Made.FChannelY := ChannelY;
  Result := Made;
end;

procedure TSkNormalShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  { by column, from the left, and row }
  Alphas: array[-1..1, -1..1] of TSkLanes;
  Column, Row, I: LongInt;
  X, Y: TSkLanes;
  Seen: TColors;
  N: TSkPoint3;

  function Pin(Value, Least, Most: Single): Single;
  begin
    Result := SkMin(SkMax(Value, Least), Most);
  end;

  { the middle one counts twice }
  function Sobel(const A, B, C: TSkLanes): Single;
  begin
    Result := Mad(0.25, A[I], Mad(0.5, B[I], Single(0.25) * C[I]));
  end;

begin
  { the alpha of the pixel and of the eight around it }
  for Column := -1 to 1 do
    for Row := -1 to 1 do
    begin
      for I := 0 to Step.Count - 1 do
      begin
        { beyond the edge it is as at the edge }
        X[I] := Pin(Step.X[I] + Column, FEdges.Left, FEdges.Right);
        Y[I] := Pin(Step.Y[I] + Row, FEdges.Top, FEdges.Bottom);
      end;
      Step.Eval(0, X, Y, Seen);
      Alphas[Column][Row] := Seen[3];
    end;
  for I := 0 to Step.Count - 1 do
  begin
    { how much it rises to the right, and how much down }
    N.X := Sobel(Alphas[1][-1], Alphas[1][0], Alphas[1][1]) - Sobel(Alphas[-1][-1], Alphas[-1][0], Alphas[-1][1]);
    N.Y := Sobel(Alphas[-1][1], Alphas[0][1], Alphas[1][1]) - Sobel(Alphas[-1][-1], Alphas[0][-1], Alphas[1][-1]);
    N.X := FNegDepth * N.X;
    N.Y := FNegDepth * N.Y;
    N.Z := 1;
    { a direction of length 1 }
    N := Normalized(N);
    C[0][I] := N.X;
    C[1][I] := N.Y;
    C[2][I] := N.Z;
    { alpha is kept as the height }
    C[3][I] := Alphas[0][0][I];
  end;
end;

{ feDiffuseLighting and feSpecularLighting use it first }
function SkMakeNormalShader(const Alphas: ISkShader; const Edges: TSkRect; Depth: Single): ISkShader;
var
  Made: TSkNormalShader;
begin
  Made := TSkNormalShader.Create;
  Made.FChildCount := 1;
  Made.FChildren[0] := Alphas;
  Made.FEdges := Edges;
  Made.FNegDepth := -Depth;
  Result := Made;
end;

{ how light falls on it }
procedure TSkLightingShader.Shade(Step: TSkEffectStep; out C: TColors);
const
  kConeThreshold: Single = 0.016;
var
  Normals: TColors;
  I, J: LongInt;
  N, ToLight, Half: TSkPoint3;
  Color: array[0..2] of Single;
  Scale, Angle, Coeff: Single;
begin
  Step.Eval(0, Step.X, Step.Y, Normals);
  for I := 0 to Step.Count - 1 do
  begin
    { the direction of the surface here }
    N := TSkPoint3.Make(Normals[0][I], Normals[1][I], Normals[2][I]);
    { far away: the same direction everywhere }
    if FWhat.Kind = kSkDistantLight then
      ToLight := FWhat.Direction
    else
      { from the point on the surface to the light }
      ToLight := Normalized(TSkPoint3.Make(FWhat.Location.X - Step.X[I], FWhat.Location.Y - Step.Y[I],
        FWhat.Location.Z - Single(FWhat.Depth * Normals[3][I])));
    for J := 0 to 2 do
      Color[J] := FWhat.Color[J];
    if FWhat.Kind = kSkSpotLight then
    begin
      { weaker away from where it is directed }
      Angle := -Dot(ToLight, FWhat.Direction);
      { outside of its cone }
      if Angle < FWhat.CosCutoff then
        Scale := 0
      else
      begin
        Scale := ApproximatePow(Angle, FWhat.Falloff);
        { the edge of the cone is a little soft }
        if Angle < Single(FWhat.CosCutoff + kConeThreshold) then
          Scale := Single(Scale * Single(Angle - FWhat.CosCutoff)) * Single(1 / 0.016);
      end;
      for J := 0 to 2 do
        Color[J] := Color[J] * Scale;
    end;
    { shiny: between the light and the eye, which is straight above }
    if FWhat.IsSpecular then
    begin
      Half := Normalized(TSkPoint3.Make(ToLight.X, ToLight.Y, ToLight.Z + 1));
      Coeff := ApproximatePow(Dot(N, Half), FWhat.Shininess);
    end
    else
      { dull: only the angle to the light counts }
      Coeff := Dot(N, ToLight);
    for J := 0 to 2 do
      C[J][I] := Clamp01(Coeff * Color[J]);
    if FWhat.IsSpecular then
      { a light spot that is added on what is there }
      C[3][I] := SkMax(SkMax(C[0][I], C[1][I]), C[2][I])
    else
      C[3][I] := 1;
  end;
end;

{ the normals are the first child }
function SkMakeLightingShader(const Normals: ISkShader; const Lighting: TSkLighting): ISkShader;
var
  Made: TSkLightingShader;
begin
  Made := TSkLightingShader.Create;
  Made.FChildCount := 1;
  Made.FChildren[0] := Normals;
  Made.FPassesThrough[0] := True;
  Made.FWhat := Lighting;
  Result := Made;
end;

procedure TSkMorphologyShader.Shade(Step: TSkEffectStep; out C: TColors);

  { the least is the most of what is turned round }
  procedure Join(DX, DY: Single; IsFirst: Boolean);
  var
    Seen: TColors;
    I, J: LongInt;
  begin
    { the pixels so far away are compared with the best ones up to now }
    Step.EvalNear(0, DX, DY, Seen);
    for J := 0 to 3 do
      for I := 0 to Step.Count - 1 do
        if IsFirst or (FFlip * Seen[J][I] > C[J][I]) then
          C[J][I] := FFlip * Seen[J][I];
  end;

var
  I, J: LongInt;
begin
  if FIsSparse then
  begin
    { only the two outer ones, as the rest was done before }
    Join(FDX * FRadius, FDY * FRadius, True);
    Join(-FDX * FRadius, -FDY * FRadius, False);
  end
  else
  begin
    { the pixel itself, then those on both sides }
    Join(0, 0, True);
    for J := 1 to FRadius do
    begin
      Join(FDX * J, FDY * J, False);
      Join(-FDX * J, -FDY * J, False);
    end;
  end;
  { turned back again }
  for J := 0 to 3 do
    for I := 0 to Step.Count - 1 do
      C[J][I] := FFlip * C[J][I];
end;

{ thinner is the same as thicker with the signs turned }
function MakeMorphologyShader(const Child: ISkShader; IsDilate, IsVertical, IsSparse: Boolean;
  Radius: LongInt): ISkShader;
var
  Made: TSkMorphologyShader;
begin
  Made := TSkMorphologyShader.Create;
  Made.FChildCount := 1;
  Made.FChildren[0] := Child;
  if IsDilate then
    Made.FFlip := 1
  else
    Made.FFlip := -1;
  Made.FDX := Ord(not IsVertical);
  Made.FDY := Ord(IsVertical);
  Made.FRadius := Radius;
  Made.FIsSparse := IsSparse;
  Result := Made;
end;

{ looks at each neighbour up to Radius }
function SkMakeLinearMorphologyShader(const Child: ISkShader; IsDilate, IsVertical: Boolean;
  Radius: LongInt): ISkShader;
begin
  Result := MakeMorphologyShader(Child, IsDilate, IsVertical, False, Radius);
end;

{ only at two, after an earlier step has done the rest }
function SkMakeSparseMorphologyShader(const Child: ISkShader; IsDilate, IsVertical: Boolean;
  Radius: LongInt): ISkShader;
begin
  Result := MakeMorphologyShader(Child, IsDilate, IsVertical, True, Radius);
end;

{ feConvolveMatrix }
procedure TSkConvolutionShader.Shade(Step: TSkEffectStep; out C: TColors);
var
  Seen, Sum: TColors;
  Alphas: TSkLanes;
  I, J, Column, Row: LongInt;
  Weight, Scale, Most: Single;
begin
  FillChar(Sum, SizeOf(Sum), 0);
  FillChar(Alphas, SizeOf(Alphas), 0);
  { each neighbour by its weight }
  for Row := 0 to FWhat.Height - 1 do
    for Column := 0 to FWhat.Width - 1 do
    begin
      { what this neighbour counts }
      Weight := FWhat.Kernel[Row * FWhat.Width + Column];
      Step.EvalNear(0, Column - FWhat.OffsetX, Row - FWhat.OffsetY, Seen);
      for I := 0 to Step.Count - 1 do
      begin
        { colours are used without their alpha }
        if not FWhat.WithAlpha then
        begin
          { the pixel itself keeps its alpha }
          if (Row = FWhat.OffsetY) and (Column = FWhat.OffsetX) then
            Alphas[I] := Seen[3][I];
          { with or without alpha, as the filter wants }
          Scale := UnpremulScale(Seen[3][I]);
          for J := 0 to 2 do
            Seen[J][I] := Seen[J][I] * Scale;
        end;
        for J := 0 to 3 do
          Sum[J][I] := Sum[J][I] + Single(Seen[J][I] * Weight);
      end;
    end;
  for I := 0 to Step.Count - 1 do
  begin
    for J := 0 to 3 do
      { the sum, made to fit }
      C[J][I] := Single(Sum[J][I] * FWhat.Gain) + FWhat.Bias;
    { alpha worked out too, or as it was }
    if FWhat.WithAlpha then
      C[3][I] := Clamp01(C[3][I])
    else
    begin
      for J := 0 to 2 do
        C[J][I] := C[J][I] * Alphas[I];
      C[3][I] := Alphas[I];
    end;
    { a colour may never be more than its alpha }
    Most := C[3][I];
    for J := 0 to 2 do
      C[J][I] := SkMin(SkMax(C[J][I], 0), Most);
  end;
end;

{ the numbers are kept as they are }
function SkMakeConvolutionShader(const Child: ISkShader; const What: TSkConvolution): ISkShader;
var
  Made: TSkConvolutionShader;
begin
  Made := TSkConvolutionShader.Create;
  Made.FChildCount := 1;
  Made.FChildren[0] := Child;
  Made.FWhat := What;
  Result := Made;
end;

procedure TSkEffectShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { there are too many kinds of these, and they are too rare }
  Hash.Unknown;
end;

procedure TSkBlendShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(Ord(FMode));
  if FDst <> nil then FDst.AddTo(Hash);
  if FSrc <> nil then FSrc.AddTo(Hash);
end;

end.
