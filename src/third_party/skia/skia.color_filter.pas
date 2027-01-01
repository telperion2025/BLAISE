{ skia.color_filter - what is done to colours before they are drawn. After
  src/effects/colorfilters/SkColorFilterBase.cpp, SkBlendModeColorFilter.cpp,
  SkMatrixColorFilter.cpp, SkTableColorFilter.cpp, SkColorSpaceXformColorFilter.cpp and
  SkComposeColorFilter.cpp, and src/core/SkColorFilter.cpp of the Skia that is in Chromium 150.
  Copyright 2006-2009 The Android Open Source Project; 2011-2023 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: filters written in SkSL are left out, but for that which makes how
  light a colour is into how opaque it is. }
unit skia.color_filter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses base.content_hash, skia.blend_mode, skia.color, skia.raster_pipeline;

type
  { nil stands for none }
  ISkColorFilter = interface
    ['{8B0C5C5E-2D0F-4B7A-9A64-5D1B3E6C7F21}']
    { what it does. Two that do the same add the same }
    procedure AddTo(var Hash: TContentHash);
    { adds the steps for colours multiplied by alpha, which stay so }
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
    function IsAlphaUnchanged: Boolean;
    { it does no more than draw a colour on what is there, and so }
    function IsBlend(out Mode: TSkBlendMode): Boolean;
  end;

  { four rows of what to take of red, green, blue, alpha and 1 }
  TSkColorMatrix = array[0..19] of Single;
  TSkColorTable = array[0..255] of Byte;

{ Color drawn on what is there. May give nil }
function SkMakeBlendColorFilter(const Color: TSkColor4f; Mode: TSkBlendMode): ISkColorFilter;
{ nil if a number is none }
function SkMakeMatrixColorFilter(const Matrix: TSkColorMatrix): ISkColorFilter;
function SkMakeTableColorFilter(const A, R, G, B: TSkColorTable): ISkColorFilter;
function SkMakeSRGBToLinearColorFilter: ISkColorFilter;
function SkMakeLinearToSRGBColorFilter: ISkColorFilter;
{ how light a colour is becomes how opaque it is }
function SkMakeLumaColorFilter: ISkColorFilter;
{ first Inner, then Outer. Each may be nil }
function SkComposeColorFilters(const Outer, Inner: ISkColorFilter): ISkColorFilter;

{ of a colour that is not multiplied by alpha }
function SkFilterColor(const Color: TSkColor4f; const Filter: ISkColorFilter): TSkColor4f;
{ where nothing is there will be something }
function SkFilterAffectsTransparentBlack(const Filter: ISkColorFilter): Boolean;

implementation

uses skia.color_space, skia.rect;

type
  { a filter adds its steps to those of the shader }
  TSkColorFilter = class(TInterfacedObject, ISkColorFilter)
  public
    procedure AddTo(var Hash: TContentHash); virtual;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); virtual; abstract;
    { True: it leaves the alpha as it is }
    function IsAlphaUnchanged: Boolean; virtual;
    function IsBlend(out Mode: TSkBlendMode): Boolean; virtual;
  end;

  { mixes one colour with each pixel }
  TSkBlendColorFilter = class(TSkColorFilter)
  private
    FColor: TSkColor4f;
    FMode: TSkBlendMode;
  public
    procedure AddTo(var Hash: TContentHash); override;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
    function IsAlphaUnchanged: Boolean; override;
    function IsBlend(out Mode: TSkBlendMode): Boolean; override;
  end;

  { four by five numbers }
  TSkMatrixColorFilter = class(TSkColorFilter)
  private
    FMatrix: TSkColorMatrix;
  public
    procedure AddTo(var Hash: TContentHash); override;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
    function IsAlphaUnchanged: Boolean; override;
  end;

  { each channel through a table of 256 }
  TSkTableColorFilter = class(TSkColorFilter)
  private
    { alpha, red, green, blue }
    FTables: array[0..3] of TSkColorTable;
  public
    procedure AddTo(var Hash: TContentHash); override;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
  end;

  { between sRGB and linear light }
  TSkGammaColorFilter = class(TSkColorFilter)
  private
    FToLinear: Boolean;
  public
    procedure AddTo(var Hash: TContentHash); override;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
    function IsAlphaUnchanged: Boolean; override;
  end;

  { brightness becomes alpha, for masks }
  TSkLumaColorFilter = class(TSkColorFilter)
  public
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
  end;

  { one after another }
  TSkComposeColorFilter = class(TSkColorFilter)
  private
    FOuter, FInner: ISkColorFilter;
  public
    procedure AddTo(var Hash: TContentHash); override;
    procedure AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean); override;
    function IsAlphaUnchanged: Boolean; override;
  end;

{ the careful answer, for filters that say nothing else }
function TSkColorFilter.IsAlphaUnchanged: Boolean;
begin
  Result := False;
end;

function TSkColorFilter.IsBlend(out Mode: TSkBlendMode): Boolean;
begin
  Mode := kSkBlendSrcOver;
  Result := False;
end;

function TSkBlendColorFilter.IsBlend(out Mode: TSkBlendMode): Boolean;
begin
  Mode := FMode;
  Result := True;
end;

{ ---- another colour drawn on them -------------------------------------------------- }

function SkMakeBlendColorFilter(const Color: TSkColor4f; Mode: TSkBlendMode): ISkColorFilter;
var
  Made: TSkBlendColorFilter;
  Pinned: TSkColor4f;
begin
  { no number becomes 0 here }
  Pinned := Color;
  if not (Pinned.A > 0) then
    Pinned.A := 0
  else if Pinned.A > 1 then
    Pinned.A := 1;
  if Mode = kSkBlendClear then
  begin
    { all of these come down to a simpler one }
    Pinned := TSkColor4f.Create(0, 0, 0, 0);
    Mode := kSkBlendSrc;
  end
  else if Mode = kSkBlendSrcOver then
    if Pinned.A = 0 then
      Mode := kSkBlendDst
    else if Pinned.A = 1 then
      Mode := kSkBlendSrc;
  { what changes nothing }
  if (Mode = kSkBlendDst) or (Pinned.A = 1) and (Mode = kSkBlendDstIn) or (Pinned.A = 0) and
    (Mode in [kSkBlendDstOver, kSkBlendDstOut, kSkBlendSrcATop, kSkBlendXor, kSkBlendDarken]) then
    Exit(nil);
  Made := TSkBlendColorFilter.Create;
  Made.FColor := Pinned;
  Made.FMode := Mode;
  Result := Made;
end;

procedure TSkBlendColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
begin
  { the colour of the filter is what is drawn, and the one that comes in is below it }
  P.Append(TSkPipelineOp.MoveSrcDst);
  P.AppendConstantColor(FColor.Premul);
  P.AppendBlendMode(FMode);
end;

function TSkBlendColorFilter.IsAlphaUnchanged: Boolean;
begin
  Result := FMode in [kSkBlendDst, kSkBlendSrcATop];
end;

{ ---- each from all four ------------------------------------------------------------ }

function SkMakeMatrixColorFilter(const Matrix: TSkColorMatrix): ISkColorFilter;
var
  Made: TSkMatrixColorFilter;
  I: LongInt;
begin
  for I := 0 to High(Matrix) do
    { neither infinite nor no number }
    if not (Abs(Matrix[I]) <= 3.402823466e+38) then
      Exit(nil);
  Made := TSkMatrixColorFilter.Create;
  Made.FMatrix := Matrix;
  Result := Made;
end;

procedure TSkMatrixColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
var
  Numbers: PSingle;
begin
  { a matrix is meant for colours that are not multiplied }
  if not IsOpaque then
    P.Append(TSkPipelineOp.Unpremul);
  { the numbers have to live as long as the steps do }
  Numbers := P.Arena.AllocSingles(Length(FMatrix));
  Move(FMatrix, Numbers^, SizeOf(FMatrix));
  P.Append(TSkPipelineOp.Matrix4x5, Numbers);
  P.Append(TSkPipelineOp.Clamp01);
  if not IsOpaque or not IsAlphaUnchanged then
    P.Append(TSkPipelineOp.Premul);
end;

function TSkMatrixColorFilter.IsAlphaUnchanged: Boolean;
begin
  { the row for alpha takes alpha and nothing else }
  Result := SkNearlyZero(FMatrix[15]) and SkNearlyZero(FMatrix[16]) and SkNearlyZero(FMatrix[17])
    and SkNearlyZero(FMatrix[18] - 1) and SkNearlyZero(FMatrix[19]);
end;

{ ---- each looked up ---------------------------------------------------------------- }

{ the four tables are copied }
function SkMakeTableColorFilter(const A, R, G, B: TSkColorTable): ISkColorFilter;
var
  Made: TSkTableColorFilter;
begin
  Made := TSkTableColorFilter.Create;
  Made.FTables[0] := A;
  Made.FTables[1] := R;
  Made.FTables[2] := G;
  Made.FTables[3] := B;
  Result := Made;
end;

procedure TSkTableColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
var
  Tables: PByte;
  Context: PSkTablesContext;
begin
  { tables are made for colours without alpha }
  if not IsOpaque then
    P.Append(TSkPipelineOp.Unpremul);
  { the steps may run when the filter is gone, so they get a copy }
  Tables := P.Arena.Alloc(SizeOf(FTables));
  Move(FTables, Tables^, SizeOf(FTables));
  Context := P.Arena.Alloc(SizeOf(TSkTablesContext));
  { the four tables lie one after the other }
  Context.A := Tables;
  Context.R := Tables + 256;
  Context.G := Tables + 512;
  Context.B := Tables + 768;
  P.Append(TSkPipelineOp.ByteTables, Context);
  { even an opaque colour may be no longer opaque }
  if not IsOpaque or (FTables[0][255] <> 255) then
    P.Append(TSkPipelineOp.Premul);
end;

{ ---- the others -------------------------------------------------------------------- }

function MakeGammaColorFilter(ToLinear: Boolean): ISkColorFilter;
var
  Made: TSkGammaColorFilter;
begin
  Made := TSkGammaColorFilter.Create;
  Made.FToLinear := ToLinear;
  Result := Made;
end;

{ filters of svg work with linear light }
function SkMakeSRGBToLinearColorFilter: ISkColorFilter;
begin
  Result := MakeGammaColorFilter(True);
end;

function SkMakeLinearToSRGBColorFilter: ISkColorFilter;
begin
  Result := MakeGammaColorFilter(False);
end;

{ it never needs numbers that are multiplied by alpha }
procedure TSkGammaColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
begin
  if not IsOpaque then
    P.Append(TSkPipelineOp.Unpremul);
  if FToLinear then
    SkAppendColorSpaceSteps(P, TSkColorSpace.SRGB, kSkUnpremul, TSkColorSpace.SRGBLinear, kSkUnpremul)
  else
    SkAppendColorSpaceSteps(P, TSkColorSpace.SRGBLinear, kSkUnpremul, TSkColorSpace.SRGB, kSkUnpremul);
  if not IsOpaque then
    P.Append(TSkPipelineOp.Premul);
end;

function TSkGammaColorFilter.IsAlphaUnchanged: Boolean;
begin
  Result := True;
end;

{ for masks that go by brightness }
function SkMakeLumaColorFilter: ISkColorFilter;
begin
  Result := TSkLumaColorFilter.Create;
end;

procedure TSkLumaColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
begin
  P.Append(TSkPipelineOp.Luma);
end;

{ the inner one is used first }
function SkComposeColorFilters(const Outer, Inner: ISkColorFilter): ISkColorFilter;
{ with only one of them there is nothing to put together }
var
  Made: TSkComposeColorFilter;
begin
  if Outer = nil then
    Exit(Inner);
  if Inner = nil then
    Exit(Outer);
  Made := TSkComposeColorFilter.Create;
  Made.FOuter := Outer;
  Made.FInner := Inner;
  Result := Made;
end;

procedure TSkComposeColorFilter.AppendStages(var P: TSkRasterPipeline; IsOpaque: Boolean);
begin
  FInner.AppendStages(P, IsOpaque);
  { after the first one the colour may be opaque no longer }
  FOuter.AppendStages(P, IsOpaque and FInner.IsAlphaUnchanged);
end;

function TSkComposeColorFilter.IsAlphaUnchanged: Boolean;
begin
  Result := FOuter.IsAlphaUnchanged and FInner.IsAlphaUnchanged;
end;

{ ---- a single colour --------------------------------------------------------------- }

function SkFilterColor(const Color: TSkColor4f; const Filter: ISkColorFilter): TSkColor4f;
var
  Arena: TSkPipelineArena;
  P: TSkRasterPipeline;
  Memory: TSkMemoryContext;
begin
  { the steps run for a single pixel, which is the result }
  Arena := TSkPipelineArena.Create;
  P := TSkRasterPipeline.Create(Arena);
  P.AppendConstantColor(Color.Premul);
  Filter.AppendStages(P, Color.A = 1);
  Memory := Default(TSkMemoryContext);
  Memory.Pixels := @Result;
  P.Append(TSkPipelineOp.StoreF32, @Memory);
  P.Run(0, 0, 1, 1);
  Arena.Free;
  Result := Result.Unpremul;
end;

{ asks what becomes of a pixel that is not there }
function SkFilterAffectsTransparentBlack(const Filter: ISkColorFilter): Boolean;
begin
  { tried out on the empty pixel }
  Result := (Filter <> nil) and (SkFilterColor(TSkColor4f.Create(0, 0, 0, 0), Filter).ToSkColor <> 0);
end;

{ Which kind it is comes first; the others add their numbers behind that. }
procedure TSkColorFilter.AddTo(var Hash: TContentHash);
begin
  Hash.Add(PtrUInt(ClassType));
end;

procedure TSkBlendColorFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FColor, SizeOf(FColor));
  Hash.Add(Ord(FMode));
end;

procedure TSkMatrixColorFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FMatrix, SizeOf(FMatrix));
end;

procedure TSkTableColorFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FTables, SizeOf(FTables));
end;

procedure TSkGammaColorFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(Ord(FToLinear));
end;

procedure TSkComposeColorFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FOuter.AddTo(Hash);
  FInner.AddTo(Hash);
end;


end.
