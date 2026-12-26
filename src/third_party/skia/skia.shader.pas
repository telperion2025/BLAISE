{ skia.shader - what gives colours for places. After src/shaders/SkShaderBase.h, .cpp,
  SkColorShader.cpp, SkEmptyShader.h and SkLocalMatrixShader.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project, Copyright 2007 The Android
  Open Source Project, Copyright 2013 Google Inc., Copyright 2014 Google Inc. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here: what is drawn on is always sRGB. }
unit skia.shader;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}

interface

uses skia.color, skia.matrix, skia.pixmap, skia.raster_pipeline, skia.rect;

type
  { what happens outside: the edge goes on, it starts again, it goes back, or nothing }
  TSkTileMode = (kSkTileClamp, kSkTileRepeat, kSkTileMirror, kSkTileDecal);

  { the matrix from the shader to pixels, while the steps are put together }
  TSkMatrixRec = record
  private
    FCTM, FPendingLocal: TSkMatrix;
    FIsApplied: Boolean;
  public
    constructor Create(const CTM: TSkMatrix);
    { adds steps from a pixel to a place, and then PostInverse. False if there is no way back }
    function Apply(var P: TSkRasterPipeline; const PostInverse: TSkMatrix;
      out Rest: TSkMatrixRec): Boolean;
    function Concat(const M: TSkMatrix): TSkMatrixRec;
    { of all that was not applied yet }
    function TotalMatrix: TSkMatrix;
  end;

  TSkStageRec = record
    PaintColor: TSkColor4f;
    DstBounds: TSkRect;
  end;

  { gives colours for places }
  TSkShaderContext = class
  public
    { all of them are opaque }
    IsOpaque: Boolean;
    procedure ShadeSpan(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt); virtual; abstract;
  end;

  ISkShader = interface
    ['{5C0E1C0B-6C3C-4E0E-9C39-0C2B1F6B7A11}']
    function IsOpaque: Boolean;
    { one colour }
    function IsConstant: Boolean;
    { about how light it is, for letters. False if that is not known }
    function AsLuminanceColor(out C: TSkColor4f): Boolean;
    { adds steps that give colours multiplied by alpha. False if nothing is to be drawn }
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean;
    { a short way to the colours, for a surface of the kind kSkN32, or nil if there is none.
      Alpha is that of the paint }
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext;
  end;

  TSkShader = class(TInterfacedObject, ISkShader)
  public
    function IsOpaque: Boolean; virtual;
    function IsConstant: Boolean; virtual;
    function AsLuminanceColor(out C: TSkColor4f): Boolean; virtual;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; virtual; abstract;
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext; virtual;
  end;

function SkMakeColorShader(const Color: TSkColor4f): ISkShader;
{ draws nothing }
function SkMakeEmptyShader: ISkShader;
{ the same with a matrix. Shader may be nil }
function SkShaderWithLocalMatrix(const Shader: ISkShader; const M: TSkMatrix): ISkShader;
{ its colours with Alpha, and then changed }
function SkMakeFilterShader(const Shader: ISkShader; Alpha: Single; Filter: TSkColorFilter): ISkShader;
{ a single colour changed }
function SkFilterColor(const Color: TSkColor4f; Filter: TSkColorFilter): TSkColor4f;

implementation

uses skia.color_space;

type
  TSkColorShader = class(TSkShader)
  private
    FColor: TSkColor4f;
  public
    function IsOpaque: Boolean; override;
    function IsConstant: Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  TSkEmptyShader = class(TSkShader)
  public
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  TSkLocalMatrixShader = class(TSkShader)
  private
    FMatrix: TSkMatrix;
    FShader: ISkShader;
  public
    function IsOpaque: Boolean; override;
    function IsConstant: Boolean; override;
    function AsLuminanceColor(out C: TSkColor4f): Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext; override;
  end;

{ ---- TSkMatrixRec ------------------------------------------------------------------ }

constructor TSkMatrixRec.Create(const CTM: TSkMatrix);
begin
  FCTM := CTM;
  FPendingLocal := TSkMatrix.Identity;
  FIsApplied := False;
end;

function TSkMatrixRec.TotalMatrix: TSkMatrix;
begin
  if FIsApplied then Result := FPendingLocal else Result := TSkMatrix.Concat(FCTM, FPendingLocal);
end;

function TSkMatrixRec.Apply(var P: TSkRasterPipeline; const PostInverse: TSkMatrix;
  out Rest: TSkMatrixRec): Boolean;
var Inverse: TSkMatrix;
begin
  Result := TotalMatrix.Invert(Inverse);
  if not Result then Exit;
  if not FIsApplied then P.Append(TSkPipelineOp.SeedShader);
  P.AppendMatrix(TSkMatrix.Concat(PostInverse, Inverse));
  Rest.FCTM := FCTM;
  Rest.FPendingLocal := TSkMatrix.Identity;
  Rest.FIsApplied := True;
end;

function TSkMatrixRec.Concat(const M: TSkMatrix): TSkMatrixRec;
begin
  Result.FCTM := FCTM;
  Result.FPendingLocal := TSkMatrix.Concat(FPendingLocal, M);
  Result.FIsApplied := FIsApplied;
end;

{ ---- the shaders ------------------------------------------------------------------- }

function TSkShader.IsOpaque: Boolean;
begin
  Result := False;
end;

function TSkShader.AsLuminanceColor(out C: TSkColor4f): Boolean;
begin
  C := Default(TSkColor4f);
  Result := False;
end;

function TSkShader.IsConstant: Boolean;
begin
  Result := False;
end;

function TSkShader.MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext;
begin
  Result := nil;
end;

function TSkColorShader.IsOpaque: Boolean;
begin
  Result := FColor.A = 1;
end;

function TSkColorShader.IsConstant: Boolean;
begin
  Result := True;
end;

function TSkColorShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
begin
  P.AppendConstantColor(FColor.Premul);
  Result := True;
end;

function TSkEmptyShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
begin
  Result := False;
end;

function TSkLocalMatrixShader.IsOpaque: Boolean;
begin
  Result := FShader.IsOpaque;
end;

function TSkLocalMatrixShader.IsConstant: Boolean;
begin
  Result := FShader.IsConstant;
end;

function TSkLocalMatrixShader.AsLuminanceColor(out C: TSkColor4f): Boolean;
begin
  Result := FShader.AsLuminanceColor(C);
end;

function TSkLocalMatrixShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
begin
  Result := FShader.AppendStages(P, Rec, Matrix.Concat(FMatrix));
end;

function TSkLocalMatrixShader.MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext;
begin
  Result := FShader.MakeContext(TSkMatrix.Concat(Matrix, FMatrix), Alpha);
end;

function SkMakeColorShader(const Color: TSkColor4f): ISkShader;
var Shader: TSkColorShader;
begin
  Shader := TSkColorShader.Create;
  Shader.FColor := Color;
  { alpha beyond 0 to 1 means nothing }
  if Color.A < 0 then Shader.FColor.A := 0
  else if Color.A > 1 then Shader.FColor.A := 1;
  Result := Shader;
end;

function SkMakeEmptyShader: ISkShader;
begin
  Result := TSkEmptyShader.Create;
end;

function SkShaderWithLocalMatrix(const Shader: ISkShader; const M: TSkMatrix): ISkShader;
var Made: TSkLocalMatrixShader;
begin
  if (Shader = nil) or M.IsIdentity then Exit(Shader);
  Made := TSkLocalMatrixShader.Create;
  Made.FMatrix := M;
  Made.FShader := Shader;
  Result := Made;
end;

procedure AppendColorFilter(var P: TSkRasterPipeline; Filter: TSkColorFilter);
begin
  case Filter of
    kSkLumaColorFilter: P.Append(TSkPipelineOp.Luma);
    kSkSRGBToLinearColorFilter:
      SkAppendColorSpaceSteps(P, TSkColorSpace.SRGB, kSkPremul, TSkColorSpace.SRGBLinear, kSkPremul);
  end;
end;

type
  TSkFilterShader = class(TSkShader)
  private
    FShader: ISkShader;
    FAlpha: Single;
    FFilter: TSkColorFilter;
  public
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

function TSkFilterShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var Alpha: PSingle;
begin
  Result := FShader.AppendStages(P, Rec, Matrix);
  if not Result then Exit;
  if FAlpha <> 1 then
  begin
    Alpha := P.Arena.AllocSingles(1);
    Alpha^ := FAlpha;
    P.Append(TSkPipelineOp.Scale1Float, Alpha);
  end;
  AppendColorFilter(P, FFilter);
end;

function SkMakeFilterShader(const Shader: ISkShader; Alpha: Single; Filter: TSkColorFilter): ISkShader;
var Made: TSkFilterShader;
begin
  Made := TSkFilterShader.Create;
  Made.FShader := Shader;
  Made.FAlpha := Alpha;
  Made.FFilter := Filter;
  Result := Made;
end;

function SkFilterColor(const Color: TSkColor4f; Filter: TSkColorFilter): TSkColor4f;
var Arena: TSkPipelineArena; P: TSkRasterPipeline; Memory: TSkMemoryContext;
begin
  Arena := TSkPipelineArena.Create;
  P := TSkRasterPipeline.Create(Arena);
  P.AppendConstantColor(Color.Premul);
  AppendColorFilter(P, Filter);
  Memory := Default(TSkMemoryContext);
  Memory.Pixels := @Result;
  P.Append(TSkPipelineOp.StoreF32, @Memory);
  P.Run(0, 0, 1, 1);
  Arena.Free;
  Result := Result.Unpremul;
end;

end.
