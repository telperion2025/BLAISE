{ skia.shader - what gives colours for places. After src/shaders/SkShaderBase.h, .cpp,
  SkColorShader.cpp, SkEmptyShader.h and SkLocalMatrixShader.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project, Copyright 2007 The Android
  Open Source Project, Copyright 2013 Google Inc., Copyright 2014 Google Inc. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: what is drawn on is always sRGB. }
unit skia.shader;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}

interface

uses base.content_hash, skia.color, skia.color_filter, skia.matrix, skia.pixmap, skia.raster_pipeline, skia.rect;

type
  { what happens outside: the edge goes on, it starts again, it goes back, or nothing }
  TSkTileMode = (kSkTileClamp, kSkTileRepeat, kSkTileMirror, kSkTileDecal);

  { the matrix from the shader to pixels, while the steps are put together }
  TSkMatrixRec = record
  private
    FCTM, FTotalLocal, FPendingLocal: TSkMatrix;
    FIsApplied: Boolean;
  public
    { what is known of the matrix is true for the places that are asked for }
    IsTotalValid: Boolean;
    constructor Create(const CTM: TSkMatrix);
    { adds steps from a pixel to a place, and then PostInverse. False if there is no way back }
    function Apply(var P: TSkRasterPipeline; const PostInverse: TSkMatrix;
      out Rest: TSkMatrixRec): Boolean;
    function Concat(const M: TSkMatrix): TSkMatrixRec;
    { of all, whether applied or not }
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
    { what it does. Two that do the same add the same }
    procedure AddTo(var Hash: TContentHash);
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

  { what most shaders do }
  TSkShader = class(TInterfacedObject, ISkShader)
  public
    { only which kind it is. Those with more to say than that do so }
    procedure AddTo(var Hash: TContentHash); virtual;
    { no unless a shader says something else }
    function IsOpaque: Boolean; virtual;
    function IsConstant: Boolean; virtual;
    function AsLuminanceColor(out C: TSkColor4f): Boolean; virtual;
    { the one thing that each shader has to do }
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; virtual; abstract;
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext; virtual;
  end;

{ one colour everywhere }
function SkMakeColorShader(const Color: TSkColor4f): ISkShader;
{ draws nothing }
function SkMakeEmptyShader: ISkShader;
{ the same with a matrix. Shader may be nil }
function SkShaderWithLocalMatrix(const Shader: ISkShader; const M: TSkMatrix): ISkShader;
{ its colours with Alpha, and then changed }
function SkMakeFilterShader(const Shader: ISkShader; Alpha: Single; const Filter: ISkColorFilter): ISkShader;

implementation

type
  { a shader for each of the simple cases }
  TSkColorShader = class(TSkShader)
  private
    FColor: TSkColor4f;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function IsOpaque: Boolean; override;
    function IsConstant: Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  { draws nothing at all }
  TSkEmptyShader = class(TSkShader)
  public
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

  { another shader that is moved or turned }
  TSkLocalMatrixShader = class(TSkShader)
  private
    { what is done before the other shader }
    FMatrix: TSkMatrix;
    FShader: ISkShader;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function IsOpaque: Boolean; override;
    function IsConstant: Boolean; override;
    function AsLuminanceColor(out C: TSkColor4f): Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext; override;
  end;

{ ---- TSkMatrixRec ------------------------------------------------------------------ }

{ only the matrix of the canvas so far }
constructor TSkMatrixRec.Create(const CTM: TSkMatrix);
begin
  FCTM := CTM;
  FTotalLocal := TSkMatrix.Identity;
  FPendingLocal := TSkMatrix.Identity;
  FIsApplied := False;
  IsTotalValid := True;
end;

{ both together }
function TSkMatrixRec.TotalMatrix: TSkMatrix;
begin
  Result := TSkMatrix.Concat(FCTM, FTotalLocal);
end;

{ puts the steps for the matrix into the pipeline }
function TSkMatrixRec.Apply(var P: TSkRasterPipeline; const PostInverse: TSkMatrix;
  out Rest: TSkMatrixRec): Boolean;
var Total, Inverse: TSkMatrix;
begin
  { what was applied before is not to be undone again }
  Total := FPendingLocal;
  if not FIsApplied then Total := TSkMatrix.Concat(FCTM, Total);
  Result := Total.Invert(Inverse);
  if not Result then Exit;
  { the first step begins with the middle of each pixel }
  if not FIsApplied then P.Append(TSkPipelineOp.SeedShader);
  P.AppendMatrix(TSkMatrix.Concat(PostInverse, Inverse));
  Rest := Self;
  { nothing is left to be done with the matrix }
  Rest.FPendingLocal := TSkMatrix.Identity;
  Rest.FIsApplied := True;
end;

function TSkMatrixRec.Concat(const M: TSkMatrix): TSkMatrixRec;
begin
  Result := Self;
  Result.FTotalLocal := TSkMatrix.Concat(FTotalLocal, M);
  Result.FPendingLocal := TSkMatrix.Concat(FPendingLocal, M);
end;

{ ---- the shaders ------------------------------------------------------------------- }

function TSkShader.IsOpaque: Boolean;
begin
  Result := False;
end;

{ there is no single colour that stands for it }
function TSkShader.AsLuminanceColor(out C: TSkColor4f): Boolean;
begin
  C := Default(TSkColor4f);
  Result := False;
end;

function TSkShader.IsConstant: Boolean;
begin
  Result := False;
end;

{ it has no fast way }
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
  { the same everywhere, so no place is needed }
  P.AppendConstantColor(FColor.Premul);
  Result := True;
end;

function TSkEmptyShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
begin
  { False, so the caller draws nothing }
  Result := False;
end;

{ all of these ask the other shader }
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
  { the other one gets one matrix more }
  Result := FShader.AppendStages(P, Rec, Matrix.Concat(FMatrix));
end;

function TSkLocalMatrixShader.MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext;
begin
  { the same for the fast way }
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
  { nothing would change }
  if (Shader = nil) or M.IsIdentity then Exit(Shader);
  Made := TSkLocalMatrixShader.Create;
  Made.FMatrix := M;
  Made.FShader := Shader;
  Result := Made;
end;

type
  { a shader and a filter behind it }
  TSkFilterShader = class(TSkShader)
  private
    FShader: ISkShader;
    FAlpha: Single;
    FFilter: ISkColorFilter;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function IsOpaque: Boolean; override;
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
  end;

{ all three have to agree }
function TSkFilterShader.IsOpaque: Boolean;
begin
  Result := FShader.IsOpaque and (FAlpha = 1) and FFilter.IsAlphaUnchanged;
end;

function TSkFilterShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var Alpha: PSingle;
begin
  { the colours first }
  Result := FShader.AppendStages(P, Rec, Matrix);
  if not Result then Exit;
  { the shader's own colours are made weaker first }
  if FAlpha <> 1 then
  begin
    Alpha := P.Arena.AllocSingles(1);
    Alpha^ := FAlpha;
    P.Append(TSkPipelineOp.Scale1Float, Alpha);
  end;
  { the filter may do less when all that comes in is opaque }
  FFilter.AppendStages(P, (FAlpha = 1) and FShader.IsOpaque);
end;

function SkMakeFilterShader(const Shader: ISkShader; Alpha: Single; const Filter: ISkColorFilter): ISkShader;
var Made: TSkFilterShader;
begin
  { without one of them there is nothing to put together }
  if (Shader = nil) or (Filter = nil) then Exit(Shader);
  Made := TSkFilterShader.Create;
  Made.FShader := Shader;
  Made.FAlpha := Alpha;
  Made.FFilter := Filter;
  Result := Made;
end;

procedure TSkShader.AddTo(var Hash: TContentHash);
begin
  Hash.Add(PtrUInt(ClassType));
end;

procedure TSkColorShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FColor, SizeOf(FColor));
end;

procedure TSkLocalMatrixShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FMatrix.AddTo(Hash);
  if FShader <> nil then FShader.AddTo(Hash);
end;

procedure TSkFilterShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FShader.AddTo(Hash);
  Hash.AddSingle(FAlpha);
  if FFilter <> nil then FFilter.AddTo(Hash);
end;

end.
