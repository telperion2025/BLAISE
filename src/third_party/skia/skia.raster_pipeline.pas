{ skia.raster_pipeline - colours mixed step by step, many pixels at a time. After
  src/core/SkRasterPipeline.h, .cpp, SkRasterPipelineOpList.h and
  SkRasterPipelineOpContexts.h of the Skia that is in Chromium 150. Copyright 2016
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  A pipeline is a list of steps. Each step works on a few pixels next to each other, whose
  colours are in R, G, B and A; what is already in the picture is in DR, DG, DB and DA.
  At first R and G are often the place, and not yet a colour. There are two sets of steps:
  the exact ones calculate with Single (skia.raster_pipeline_high), the quick ones with
  whole numbers from 0 to 255 (skia.raster_pipeline_low). The quick ones are taken when
  there is one for every step.

  What is different here:
  - pixels are read and written only as skia.pixmap has them;
  - a step gets all pixels as arrays, not in registers of the processor, and it can be
    given fewer than there is room for;
  - the steps that are only for shaders in SkSL are not here, nor those for transfer
    functions of films (PQ and HLG). }
unit skia.raster_pipeline;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}{$scopedenums on}

interface

uses skia.blend_mode, skia.color, skia.matrix, skia.pixmap, skia.skcms;

const
  { how many pixels are done at a time }
  kSkPipelineWidth = 16;

type
  TSkPipelineOp = (
    { these have a quick version }
    MoveSrcDst, MoveDstSrc, SwapSrcDst, Clamp01, ClampA01, ClampGamut, Premul, ForceOpaque,
    SetRGB, BlackColor, WhiteColor, UniformColor, SeedShader,
    LoadA8, LoadA8Dst, StoreA8, GatherA8, LoadN32, LoadN32Dst, StoreN32, GatherN32,
    LuminanceToAlpha, BilerpClampN32, LoadSrc, StoreSrc, StoreSrcA, LoadDst, StoreDst,
    ScaleU8, Scale1Float, LerpU8, Lerp1Float,
    DstATop, DstIn, DstOut, DstOver, SrcATop, SrcIn, SrcOut, SrcOver, Clear, Modulate,
    Multiply, Plus, Screen, XOr_, Darken, Difference, Exclusion, HardLight, Lighten, Overlay,
    MatrixTranslate, MatrixScaleTranslate, Matrix2x3, MatrixPerspective,
    DecalX, DecalY, DecalXAndY, CheckDecalMask, ClampX1, MirrorX1, RepeatX1, ClampXAndY,
    EvenlySpacedGradient, Gradient, EvenlySpaced2StopGradient, XYToUnitAngle, XYToRadius,
    SrcOverN32,
    { and these do not }
    UnboundedSetRGB, UnboundedUniformColor, Unpremul, UnpremulPolar, Dither,
    LoadF32, StoreF32, ColorBurn, ColorDodge, SoftLight, Hue, Saturation, Color, Luminosity,
    Matrix3x3, Matrix3x4, Matrix4x5, Parametric, Gamma,
    CssLabToXYZ, CssOklabToLinearSRGB, CssHCLToLab,
    CssHSLToSRGB, CssHWBToSRGB, ByteTables, Luma,
    MirrorX, RepeatX, MirrorY, RepeatY, NegateX,
    BilinearSetup, BilinearNX, BilinearPX, BilinearNY, BilinearPY, Accumulate,
    BicubicSetup, BicubicN3X, BicubicN1X, BicubicP1X, BicubicP3X,
    BicubicN3Y, BicubicN1Y, BicubicP1Y, BicubicP3Y, BicubicClampN32, BilerpClampN32Exact,
    MipmapLinearInit, MipmapLinearUpdate, MipmapLinearFinish,
    ApplyVectorMask, XYTo2ptConicalStrip, XYTo2ptConicalFocalOnCircle,
    XYTo2ptConicalWellBehaved, XYTo2ptConicalSmaller, XYTo2ptConicalGreater,
    Mask2ptConicalNaN, Mask2ptConicalDegenerates, Alter2ptConicalCompensateFocal,
    Alter2ptConicalUnswap,
    { what an object of the kind TSkPipelineStep does }
    Custom);

  TSkLanes = array[0..kSkPipelineWidth - 1] of Single;
  TSkWordLanes = array[0..kSkPipelineWidth - 1] of Word;
  TSkMaskLanes = array[0..kSkPipelineWidth - 1] of LongWord;

  { the pixels from X, Y on }
  TSkHighState = record
    Count, X, Y: LongInt;
    R, G, B, A, DR, DG, DB, DA: TSkLanes;
  end;

  TSkLowState = record
    Count, X, Y: LongInt;
    { a place }
    PX, PY: TSkLanes;
    R, G, B, A, DR, DG, DB, DA: TSkWordLanes;
  end;

  TSkHighStage = procedure(var S: TSkHighState; Context: Pointer);
  TSkLowStage = procedure(var S: TSkLowState; Context: Pointer);

  { ---- what the steps are given }

  PSkMemoryContext = ^TSkMemoryContext;
  { Stride is in pixels; Pixels is the one at 0, 0 }
  TSkMemoryContext = record
    Pixels: PByte;
    Stride: LongInt;
  end;

  TSkCubicWeights = array[0..15] of Single;

  PSkGatherContext = ^TSkGatherContext;
  TSkGatherContext = record
    Pixels: PByte;
    Stride: LongInt;
    Width, Height: Single;
    { for bicubic }
    Weights: TSkCubicWeights;
    RoundDownAtInteger: Boolean;
  end;

  PSkSamplerContext = ^TSkSamplerContext;
  { for pictures: where each pixel is read, and how much its neighbours count }
  TSkSamplerContext = record
    X, Y, FX, FY, ScaleX, ScaleY: TSkLanes;
    Weights: TSkCubicWeights;
    WX, WY: array[0..3] of TSkLanes;
  end;

  { between two sizes of a picture }
  PSkMipmapContext = ^TSkMipmapContext;
  TSkMipmapContext = record
    { what was asked for and what came out of the larger one }
    X, Y, R, G, B, A: TSkLanes;
    ScaleX, ScaleY, LowerWeight: Single;
  end;

  { how wide the picture is, and its inverse }
  PSkTileContext = ^TSkTileContext;
  TSkTileContext = record
    Scale, InvScale: Single;
    { which way a mirrored edge leans: -1 or 1 }
    MirrorBiasDir: LongInt;
  end;

  PSkDecalTileContext = ^TSkDecalTileContext;
  { for pictures that end at their edge }
  TSkDecalTileContext = record
    Mask: TSkMaskLanes;
    LimitX, LimitY, InclusiveEdgeX, InclusiveEdgeY: Single;
  end;

  PSkCoordClampContext = ^TSkCoordClampContext;
  { the area that may be read }
  TSkCoordClampContext = record
    MinX, MinY, MaxX, MaxY: Single;
  end;

  PSkGradientContext = ^TSkGradientContext;
  { of the stop below a place T: colour = Factors * T + Biases }
  TSkGradientContext = record
    StopCount: LongInt;
    Factors, Biases: array[0..3] of PSingle;
    Ts: PSingle;
  end;

  PSkTwoStopContext = ^TSkTwoStopContext;
  { with two colours no stop has to be looked for }
  TSkTwoStopContext = record
    Factor, Bias: array[0..3] of Single;
  end;

  PSkConicalContext = ^TSkConicalContext;
  { for gradients between two circles }
  TSkConicalContext = record
    Mask: TSkMaskLanes;
    P0, P1: Single;
  end;

  PSkUniformColorContext = ^TSkUniformColorContext;
  { one colour, as numbers and as bytes }
  TSkUniformColorContext = record
    R, G, B, A: Single;
    RGBA: array[0..3] of Word;
  end;

  PSkTablesContext = ^TSkTablesContext;
  { one table for each channel }
  TSkTablesContext = record
    R, G, B, A: PByte;
  end;

  { a step that is not in the list. It belongs to the arena, and is the context of Custom }
  TSkPipelineStep = class
  public
    procedure Run(var S: TSkHighState); virtual; abstract;
  end;

  { memory that lives as long as this }
  TSkPipelineArena = class
  private
    FBlocks: array of Pointer;
    FCount: LongInt;
    FSteps: array of TSkPipelineStep;
  public
    destructor Destroy; override;
    { all zero }
    function Alloc(Size: SizeInt): Pointer;
    function AllocSingles(Count: LongInt): PSingle;
    { takes Step over }
    procedure Own(Step: TSkPipelineStep);
  end;

  TSkPipelineStage = record
    Op: TSkPipelineOp;
    Context: Pointer;
  end;

  { to have a second one like it use Extend: an assignment gives both the same steps }
  TSkRasterPipeline = record
  private type
    { a step that is ready to run }
    TProgramStep = record
      case Boolean of
        { with numbers behind the point, or only with bytes }
        False: (High: TSkHighStage; Context: Pointer);
        True: (Low: TSkLowStage);
    end;
  private
    { what was asked for }
    FStages: array of TSkPipelineStage;
    FCount: LongInt;
    { what it became }
    FProgram: array of TProgramStep;
    { True: the quick steps are used }
    FCompiled, FLow: Boolean;
    procedure Compile(IsExact: Boolean = False);
  public
    { owns the numbers that the steps need }
    Arena: TSkPipelineArena;
    constructor Create(AnArena: TSkPipelineArena);
    procedure Reset;
    function IsEmpty: Boolean; inline;
    { one step more, at the end }
    procedure Append(Op: TSkPipelineOp; Context: Pointer = nil);
    { all steps of another one }
    procedure Extend(const Other: TSkRasterPipeline);
    { the simplest step for a matrix }
    procedure AppendMatrix(const M: TSkMatrix);
    { a colour already multiplied by alpha }
    procedure AppendConstantColor(const Color: TSkColor4f);
    procedure AppendSetRGB(R, G, B: Single);
    procedure AppendTransferFunction(const T: TSkTransferFunction);
    procedure AppendBlendMode(Mode: TSkBlendMode);
    procedure AppendLoad(Format: TSkPixelFormat; Context: PSkMemoryContext);
    procedure AppendLoadDst(Format: TSkPixelFormat; Context: PSkMemoryContext);
    procedure AppendStore(Format: TSkPixelFormat; Context: PSkMemoryContext);
    procedure Run(X, Y, Width, Height: LongInt);
    { only on what is in S, and exactly }
    procedure RunOn(var S: TSkHighState);
    { with whole numbers }
    function IsLow: Boolean;
  end;

implementation

uses skia.raster_pipeline_high, skia.raster_pipeline_low;

{ ---- TSkPipelineArena --------------------------------------------------------------- }

destructor TSkPipelineArena.Destroy;
var I: LongInt;
begin
  for I := 0 to FCount - 1 do FreeMem(FBlocks[I]);
  for I := 0 to High(FSteps) do FSteps[I].Free;
  inherited;
end;

function TSkPipelineArena.Alloc(Size: SizeInt): Pointer;
begin
  Result := AllocMem(Size);
  { more room each time, so that this is seldom needed }
  if FCount = Length(FBlocks) then SetLength(FBlocks, FCount * 2 + 8);
  FBlocks[FCount] := Result;
  Inc(FCount);
end;

{ memory for numbers, freed with the arena }
function TSkPipelineArena.AllocSingles(Count: LongInt): PSingle;
begin
  Result := Alloc(SizeInt(Count) * SizeOf(Single));
end;

{ the arena frees this one too }
procedure TSkPipelineArena.Own(Step: TSkPipelineStep);
begin
  SetLength(FSteps, Length(FSteps) + 1);
  FSteps[High(FSteps)] := Step;
end;

{ ---- TSkRasterPipeline -------------------------------------------------------------- }

constructor TSkRasterPipeline.Create(AnArena: TSkPipelineArena);
begin
  Arena := AnArena;
  { no steps so far }
  Reset;
end;

procedure TSkRasterPipeline.Reset;
begin
  FStages := nil;
  FProgram := nil;
  FCount := 0;
  FCompiled := False;
  FLow := False;
end;

function TSkRasterPipeline.IsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

procedure TSkRasterPipeline.Append(Op: TSkPipelineOp; Context: Pointer);
begin
  { twice as many each time }
  if FCount = Length(FStages) then SetLength(FStages, FCount * 2 + 8);
  FStages[FCount].Op := Op;
  FStages[FCount].Context := Context;
  Inc(FCount);
  { it has to be made ready again }
  FCompiled := False;
end;

procedure TSkRasterPipeline.Extend(const Other: TSkRasterPipeline);
var I: LongInt;
begin
  { they point to the same numbers }
  for I := 0 to Other.FCount - 1 do Append(Other.FStages[I].Op, Other.FStages[I].Context);
end;

procedure TSkRasterPipeline.AppendMatrix(const M: TSkMatrix);
var P: PSingle; I: LongInt;
begin
  { simple matrices have quicker steps }
  if M.IsIdentity then Exit;
  if M.IsTranslate then
  begin
    { only moved }
    P := Arena.AllocSingles(2);
    P[0] := M.TransX;
    P[1] := M.TransY;
    Append(TSkPipelineOp.MatrixTranslate, P);
  end
  else if M.IsScaleTranslate then
  begin
    { larger and moved }
    P := Arena.AllocSingles(4);
    P[0] := M.ScaleX;
    P[1] := M.ScaleY;
    P[2] := M.TransX;
    P[3] := M.TransY;
    Append(TSkPipelineOp.MatrixScaleTranslate, P);
  end
  else
  begin
    { turned as well, or with perspective }
    P := Arena.AllocSingles(9);
    for I := 0 to 8 do P[I] := M[I];
    if M.HasPerspective then Append(TSkPipelineOp.MatrixPerspective, P)
    else Append(TSkPipelineOp.Matrix2x3, P);
  end;
end;

{ to a byte, rounded }
function ToWord(Value: Single): Word;
begin
  Result := Trunc(Single(Value * Single(255)) + Single(0.5));
end;

procedure TSkRasterPipeline.AppendConstantColor(const Color: TSkColor4f);
var C: PSkUniformColorContext;
begin
  { the two most common colours have a step of their own }
  if (Color.R = 0) and (Color.G = 0) and (Color.B = 0) and (Color.A = 1) then
    Append(TSkPipelineOp.BlackColor)
  else if (Color.R = 1) and (Color.G = 1) and (Color.B = 1) and (Color.A = 1) then
    Append(TSkPipelineOp.WhiteColor)
  else
  begin
    C := Arena.Alloc(SizeOf(TSkUniformColorContext));
    C.R := Color.R;
    C.G := Color.G;
    C.B := Color.B;
    C.A := Color.A;
    { the quick steps can only do colours from 0 to alpha }
    if (0 <= C.R) and (C.R <= C.A) and (0 <= C.G) and (C.G <= C.A) and (0 <= C.B) and (C.B <= C.A) then
    begin
      { as bytes for the quick steps }
      C.RGBA[0] := ToWord(C.R);
      C.RGBA[1] := ToWord(C.G);
      C.RGBA[2] := ToWord(C.B);
      C.RGBA[3] := ToWord(C.A);
      Append(TSkPipelineOp.UniformColor, C);
    end
    { numbers beyond that need the exact ones }
    else Append(TSkPipelineOp.UnboundedUniformColor, C);
  end;
end;

{ alpha stays as it is }
procedure TSkRasterPipeline.AppendSetRGB(R, G, B: Single);
var P: PSingle;
begin
  P := Arena.AllocSingles(3);
  P[0] := R;
  P[1] := G;
  P[2] := B;
  { only these fit into the quick steps }
  if (0 <= R) and (R <= 1) and (0 <= G) and (G <= 1) and (0 <= B) and (B <= 1) then
    Append(TSkPipelineOp.SetRGB, P)
  else Append(TSkPipelineOp.UnboundedSetRGB, P);
end;

procedure TSkRasterPipeline.AppendTransferFunction(const T: TSkTransferFunction);
var C: ^TSkTransferFunction;
begin
  C := Arena.Alloc(SizeOf(TSkTransferFunction));
  C^ := T;
  { nothing but a power }
  if (T.A = 1) and (T.B = 0) and (T.C = 0) and (T.D = 0) and (T.E = 0) and (T.F = 0) then
    Append(TSkPipelineOp.Gamma, C)
  else Append(TSkPipelineOp.Parametric, C);
end;

procedure TSkRasterPipeline.AppendBlendMode(Mode: TSkBlendMode);
const
  { in the order of the modes }
  kOps: array[TSkBlendMode] of TSkPipelineOp = (TSkPipelineOp.Clear, TSkPipelineOp.Clear,
    TSkPipelineOp.MoveDstSrc, TSkPipelineOp.SrcOver, TSkPipelineOp.DstOver,
    TSkPipelineOp.SrcIn, TSkPipelineOp.DstIn, TSkPipelineOp.SrcOut, TSkPipelineOp.DstOut,
    TSkPipelineOp.SrcATop, TSkPipelineOp.DstATop, TSkPipelineOp.XOr_, TSkPipelineOp.Plus,
    TSkPipelineOp.Modulate, TSkPipelineOp.Screen, TSkPipelineOp.Overlay,
    TSkPipelineOp.Darken, TSkPipelineOp.Lighten, TSkPipelineOp.ColorDodge,
    TSkPipelineOp.ColorBurn, TSkPipelineOp.HardLight, TSkPipelineOp.SoftLight,
    TSkPipelineOp.Difference, TSkPipelineOp.Exclusion, TSkPipelineOp.Multiply,
    TSkPipelineOp.Hue, TSkPipelineOp.Saturation, TSkPipelineOp.Color, TSkPipelineOp.Luminosity);
begin
  { to put the colour there is nothing to do }
  if Mode <> kSkBlendSrc then Append(kOps[Mode]);
end;

{ one byte or four for each pixel }
procedure TSkRasterPipeline.AppendLoad(Format: TSkPixelFormat; Context: PSkMemoryContext);
begin
  if Format = kSkA8 then Append(TSkPipelineOp.LoadA8, Context)
  else Append(TSkPipelineOp.LoadN32, Context);
end;

{ what is on the picture already goes into the second colour }
procedure TSkRasterPipeline.AppendLoadDst(Format: TSkPixelFormat; Context: PSkMemoryContext);
begin
  if Format = kSkA8 then Append(TSkPipelineOp.LoadA8Dst, Context)
  else Append(TSkPipelineOp.LoadN32Dst, Context);
end;

{ the result goes back }
procedure TSkRasterPipeline.AppendStore(Format: TSkPixelFormat; Context: PSkMemoryContext);
begin
  if Format = kSkA8 then Append(TSkPipelineOp.StoreA8, Context)
  else Append(TSkPipelineOp.StoreN32, Context);
end;

procedure TSkRasterPipeline.Compile(IsExact: Boolean);
var I: LongInt;
begin
  { done once, and kept }
  FCompiled := True;
  { one step without a quick version makes all of them exact }
  FLow := not IsExact;
  { is there a quick version of all of them? }
  for I := 0 to FCount - 1 do
    if not Assigned(SkLowStage(FStages[I].Op)) then FLow := False;
  FProgram := nil;
  SetLength(FProgram, FCount);
  for I := 0 to FCount - 1 do
  begin
    { what the step works with }
    FProgram[I].Context := FStages[I].Context;
    if FLow then FProgram[I].Low := SkLowStage(FStages[I].Op)
    else FProgram[I].High := SkHighStage(FStages[I].Op);
  end;
end;

{ runs once with numbers that the caller has put there }
procedure TSkRasterPipeline.RunOn(var S: TSkHighState);
var I: LongInt;
begin
  { the quick ones can't be used here }
  if not FCompiled or FLow then Compile(True);
  for I := 0 to FCount - 1 do FProgram[I].High(S, FProgram[I].Context);
end;

{ decides now, as the caller wants to know }
function TSkRasterPipeline.IsLow: Boolean;
begin
  if not FCompiled then Compile;
  Result := FLow;
end;

{ runs all steps for every pixel of the rectangle }
procedure TSkRasterPipeline.Run(X, Y, Width, Height: LongInt);

  procedure RunHigh;
  { the exact steps }
  var S: TSkHighState; Done, I: LongInt; Step: ^TProgramStep;
  begin
    { one row after the other }
    S.Y := Y;
    while S.Y < Y + Height do
    begin
      Done := 0;
      while Done < Width do
      begin
        S.X := X + Done;
        S.Count := Width - Done;
        { the last ones of a row may be fewer }
        if S.Count > kSkPipelineWidth then S.Count := kSkPipelineWidth;
        { every step works on these pixels before the next ones come }
        Step := @FProgram[0];
        for I := 1 to FCount do
        begin
          Step.High(S, Step.Context);
          { one after the other }
          Inc(Step);
        end;
        { the next few pixels }
        Inc(Done, kSkPipelineWidth);
      end;
      Inc(S.Y);
    end;
  end;

  procedure RunLow;
  var S: TSkLowState; Done, I: LongInt; Step: ^TProgramStep;
  begin
    { the same with the quick steps }
    S.Y := Y;
    { row by row }
    while S.Y < Y + Height do
    begin
      Done := 0;
      while Done < Width do
      begin
        S.X := X + Done;
        S.Count := Width - Done;
        { at the end of a row there can be fewer }
        if S.Count > kSkPipelineWidth then S.Count := kSkPipelineWidth;
        Step := @FProgram[0];
        for I := 1 to FCount do
        begin
          Step.Low(S, Step.Context);
          Inc(Step);
        end;
        { the next few }
        Inc(Done, kSkPipelineWidth);
      end;
      Inc(S.Y);
    end;
  end;

begin
  { no steps, nothing to do }
  if FCount = 0 then Exit;
  if not FCompiled then Compile;
  if FLow then RunLow else RunHigh;
end;

end.
