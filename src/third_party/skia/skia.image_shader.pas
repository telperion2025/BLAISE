{ skia.image_shader - colours from a picture, for skia.raster_pipeline or by the short way of
  skia.bitmap_context. After src/shaders/SkImageShader.cpp of the Skia that is in
  Chromium 150. Copyright 2015 Google Inc. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/skia.txt.

  What is different here: pictures are only of four bytes for a pixel, sRGB. }
unit skia.image_shader;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.image, skia.matrix, skia.shader;

{ one pixel of the picture is 1 wide and high, before Local }
function SkMakeImageShader(const Image: ISkImage; TileX, TileY: TSkTileMode;
  const Sampling: TSkSampling; const Local: TSkMatrix): ISkShader;

implementation

uses base.content_hash, skia.bitmap_context, skia.pixmap, skia.raster_pipeline, skia.rect;

type
  TSkImageShader = class(TSkShader)
  { a picture as a colour that differs from place to place }
  private
    FImage: ISkImage;
    FTileX, FTileY: TSkTileMode;
    FSampling: TSkSampling;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function IsOpaque: Boolean; override;
    { the general way, with steps }
    function AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
      const Matrix: TSkMatrixRec): Boolean; override;
    { the fast way, or nil if this case is too difficult }
    function MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext; override;
  end;

  { what the steps need for one version of the picture }
  TLevel = record
    Gather: PSkGatherContext;
    LimitX, LimitY: PSkTileContext;
    Decal: PSkDecalTileContext;
  end;

function SkMakeImageShader(const Image: ISkImage; TileX, TileY: TSkTileMode;
  const Sampling: TSkSampling; const Local: TSkMatrix): ISkShader;
var
  Shader: TSkImageShader;
begin
  { an empty picture draws nothing }
  if (Image = nil) or (Image.Pixmap.Width <= 0) or (Image.Pixmap.Height <= 0) then
    Exit(SkMakeEmptyShader);
  Shader := TSkImageShader.Create;
  Shader.FImage := Image;
  Shader.FTileX := TileX;
  Shader.FTileY := TileY;
  { one pixel looks the same however it is repeated, so the simplest way is taken }
  if (TileX <> kSkTileDecal) and (Image.Pixmap.Width = 1) then
    Shader.FTileX := kSkTileClamp;
  if (TileY <> kSkTileDecal) and (Image.Pixmap.Height = 1) then
    Shader.FTileY := kSkTileClamp;
  Shader.FSampling := Sampling;
  Result := SkShaderWithLocalMatrix(Shader, Local);
end;

{ by columns }
function CubicWeights(B, C: Single): TSkCubicWeights;
const
  kSixth: Single = 1 / 6;
  kThird: Single = 2 / 6;
  kHalf: Single = 3 / 6;
begin
  { the usual formula for a curve with B and C }
  Result[0] := kSixth * B;
  Result[4] := -kHalf * B - C;
  Result[8] := kHalf * B + 2 * C;
  Result[12] := -kSixth * B - C;
  Result[1] := 1 - kThird * B;
  Result[5] := 0;
  Result[9] := -3 + Single(2) * B + C;
  Result[13] := 2 - Single(1.5) * B - C;
  Result[2] := kSixth * B;
  Result[6] := kHalf * B + C;
  Result[10] := 3 - Single(2.5) * B - 2 * C;
  Result[14] := -2 + Single(1.5) * B + C;
  Result[3] := 0;
  Result[7] := 0;
  Result[11] := -C;
  Result[15] := kSixth * B + C;
end;

{ only if no place is without a pixel }
function TSkImageShader.IsOpaque: Boolean;
begin
  Result := FImage.Pixmap.IsOpaque and (FTileX <> kSkTileDecal) and (FTileY <> kSkTileDecal);
end;

function TSkImageShader.MakeContext(const Matrix: TSkMatrix; Alpha: Byte): TSkShaderContext;
const
  kMost: Single = 536870912;
var
  Inverse: TSkMatrix;
  P: TSkPixmap;
begin
  { only the simple cases, and nil for all others }
  Result := nil;
  P := FImage.Pixmap;
  if (P.Format <> kSkN32) or (FTileX <> FTileY) or (FTileX = kSkTileDecal) or FSampling.IsCubic
    or (FSampling.Mipmap = kSkMipmapLinear) or
    ((FSampling.Mipmap = kSkMipmapNearest) and (FSampling.Filter = kSkFilterNearest)) or
    { places in larger ones do not fit into the fast numbers }
    (P.Width > 32767) or (P.Height > 32767) then
    Exit;
  if not Matrix.Invert(Inverse) or not Inverse.IsScaleTranslate then
    Exit;
  { too far away for these numbers as well }
  if not TSkRect.MakeLTRB(-kMost, -kMost, kMost, kMost).Contains(
    Inverse.MapRect(TSkRect.MakeWH(32767, 32767))) then
    Exit;
  { this one knows the pictures and the matrix }
  Result := SkCreateBitmapContext(FImage, Inverse, FTileX, FSampling, Alpha);
end;

function TSkImageShader.AppendStages(var P: TSkRasterPipeline; const Rec: TSkStageRec;
  const Matrix: TSkMatrixRec): Boolean;
var
  Inverse, ToUpper: TSkMatrix;
  Access: TSkMipmapAccessor;
  Filter: TSkFilterMode;
  Rest: TSkMatrixRec;
  Mips: PSkMipmapContext;
  Sampler: PSkSamplerContext;

  function LevelOf(const Pixmap: TSkPixmap): TLevel;
  begin
    { where the pixels are, and how many }
    Result.Gather := P.Arena.Alloc(SizeOf(TSkGatherContext));
    Result.Gather.Pixels := Pixmap.Pixels;
    Result.Gather.Stride := Pixmap.RowBytes div 4;
    Result.Gather.Width := Pixmap.Width;
    Result.Gather.Height := Pixmap.Height;
    Result.LimitX := P.Arena.Alloc(SizeOf(TSkTileContext));
    Result.LimitY := P.Arena.Alloc(SizeOf(TSkTileContext));
    { how often it is repeated, and its inverse for speed }
    Result.LimitX.Scale := Pixmap.Width;
    Result.LimitX.InvScale := Single(1) / Pixmap.Width;
    Result.LimitY.Scale := Pixmap.Height;
    Result.LimitY.InvScale := Single(1) / Pixmap.Height;
    { four neighbours in each direction, with these weights }
    if FSampling.IsCubic then
      Result.Gather.Weights := CubicWeights(FSampling.B, FSampling.C)
    { a place exactly between two belongs to the one before }
    else if Filter = kSkFilterNearest then
    begin
      Result.Gather.RoundDownAtInteger := True;
      Result.LimitX.MirrorBiasDir := 1;
      Result.LimitY.MirrorBiasDir := 1;
    end;
    { only for pictures that end at their edge }
    Result.Decal := nil;
    if (FTileX = kSkTileDecal) or (FTileY = kSkTileDecal) then
    begin
      Result.Decal := P.Arena.Alloc(SizeOf(TSkDecalTileContext));
      Result.Decal.LimitX := Result.LimitX.Scale;
      Result.Decal.LimitY := Result.LimitY.Scale;
      if Result.Gather.RoundDownAtInteger then
      begin
        { the last pixel itself still counts }
        Result.Decal.InclusiveEdgeX := Result.Decal.LimitX;
        Result.Decal.InclusiveEdgeY := Result.Decal.LimitY;
      end;
    end;
  end;

  { the place is brought into the picture, and the pixel is read }
  procedure AppendGather(const Level: TLevel);
  begin
    { what lies outside is brought back, or marked }
    if (FTileX = kSkTileDecal) and (FTileY = kSkTileDecal) then
      P.Append(TSkPipelineOp.DecalXAndY, Level.Decal)
    else
    begin
      case FTileX of
        kSkTileMirror: P.Append(TSkPipelineOp.MirrorX, Level.LimitX);
        kSkTileRepeat: P.Append(TSkPipelineOp.RepeatX, Level.LimitX);
        kSkTileDecal: P.Append(TSkPipelineOp.DecalX, Level.Decal);
      end;
      case FTileY of
        kSkTileMirror: P.Append(TSkPipelineOp.MirrorY, Level.LimitY);
        kSkTileRepeat: P.Append(TSkPipelineOp.RepeatY, Level.LimitY);
        kSkTileDecal: P.Append(TSkPipelineOp.DecalY, Level.Decal);
      end;
    end;
    { reads the pixel }
    P.Append(TSkPipelineOp.GatherN32, Level.Gather);
    { a pixel beyond the edge is transparent }
    if Level.Decal <> nil then
      P.Append(TSkPipelineOp.CheckDecalMask, Level.Decal);
  end;

  { one, four or sixteen pixels for each place }
  procedure AppendSamples(const Level: TLevel);
  const
    kCubicX: array[0..3] of TSkPipelineOp = (TSkPipelineOp.BicubicN3X, TSkPipelineOp.BicubicN1X,
      TSkPipelineOp.BicubicP1X, TSkPipelineOp.BicubicP3X);
    kCubicY: array[0..3] of TSkPipelineOp = (TSkPipelineOp.BicubicN3Y, TSkPipelineOp.BicubicN1Y,
      TSkPipelineOp.BicubicP1Y, TSkPipelineOp.BicubicP3Y);
    kLinearX: array[0..1] of TSkPipelineOp = (TSkPipelineOp.BilinearNX, TSkPipelineOp.BilinearPX);
    kLinearY: array[0..1] of TSkPipelineOp = (TSkPipelineOp.BilinearNY, TSkPipelineOp.BilinearPY);

    procedure Sample(X, Y: TSkPipelineOp);
    begin
      { the place of one neighbour, its colour, and how much it counts }
      P.Append(X, Sampler);
      P.Append(Y, Sampler);
      AppendGather(Level);
      P.Append(TSkPipelineOp.Accumulate, Sampler);
    end;

  var
    I, J: LongInt;
  begin
    if not FSampling.IsCubic and (Filter = kSkFilterNearest) then
    begin
      { the pixel in which the place lies }
      AppendGather(Level);
      Exit;
    end;
    if FSampling.IsCubic then
    begin
      { four by four neighbours }
      Sampler.Weights := CubicWeights(FSampling.B, FSampling.C);
      P.Append(TSkPipelineOp.BicubicSetup, Sampler);
      for J := 0 to 3 do
        for I := 0 to 3 do
          Sample(kCubicX[I], kCubicY[J]);
    end
    else
    begin
      { two by two neighbours }
      P.Append(TSkPipelineOp.BilinearSetup, Sampler);
      for J := 0 to 1 do
        for I := 0 to 1 do
          Sample(kLinearX[I], kLinearY[J]);
    end;
    P.Append(TSkPipelineOp.MoveDstSrc);
  end;

  { quick fractions are of sixteen bits, and hold no more than 32767 }
  function IsTooFar: Boolean;
  const
    kMost: Single = 32767;
  var
    Corners: array[0..3] of TSkPoint;
    R: TSkRect;
  begin
    { no pixels were named, so none is too far }
    if Rec.DstBounds.IsEmpty then
      Exit(False);
    Corners[0].SetXY(Rec.DstBounds.Left, Rec.DstBounds.Top);
    Corners[1].SetXY(Rec.DstBounds.Right, Rec.DstBounds.Top);
    Corners[2].SetXY(Rec.DstBounds.Right, Rec.DstBounds.Bottom);
    Corners[3].SetXY(Rec.DstBounds.Left, Rec.DstBounds.Bottom);
    { the corners of what is drawn, seen in the picture }
    Inverse.MapPoints(@Corners[0], @Corners[0], 4);
    if not TSkRect.Bounds(@Corners[0], 4, R) then
      Exit(True);
    Result := not ((R.Left >= -kMost - 1) and (R.Top >= -kMost - 1) and (R.Right <= kMost) and
      (R.Bottom <= kMost));
  end;

var
  Upper, Lower: TLevel;
  IsClamped: Boolean;
begin
  Inverse := TSkMatrix.Identity;
  { made flat, so nothing can be seen }
  if Matrix.IsTotalValid and not Matrix.TotalMatrix.Invert(Inverse) then
    Exit(False);
  { a smaller version, if the picture is drawn small }
  Access := TSkMipmapAccessor.Create(FImage, Inverse, FSampling.Mipmap);
  Filter := FSampling.Filter;
  if (Filter = kSkFilterLinear) and Matrix.IsTotalValid then
  begin
    { moved by whole pixels there is nothing to mix }
    ToUpper := TSkMatrix.Concat(Access.UpperInverse, Inverse);
    if ToUpper.IsTranslate and (Frac(ToUpper.TransX) = 0) and (Frac(ToUpper.TransY) = 0) then
      Filter := kSkFilterNearest;
  end;
  if not Matrix.Apply(P, Access.UpperInverse, Rest) then
    Exit(False);
  Result := True;
  Upper := LevelOf(Access.Upper);
  Mips := nil;
  { two versions are mixed }
  if Access.LowerWeight > 0 then
  begin
    { how much of the smaller one, and how the places differ }
    Mips := P.Arena.Alloc(SizeOf(TSkMipmapContext));
    Mips.LowerWeight := Access.LowerWeight;
    Mips.ScaleX := Single(Access.Lower.Width) / Access.Upper.Width;
    Mips.ScaleY := Single(Access.Lower.Height) / Access.Upper.Height;
    Lower := LevelOf(Access.Lower);
    P.Append(TSkPipelineOp.MipmapLinearInit, Mips);
  end;
  IsClamped := (FTileX = kSkTileClamp) and (FTileY = kSkTileClamp);
  if IsClamped and not FSampling.IsCubic and (Filter = kSkFilterLinear)
    and (FSampling.Mipmap <> kSkMipmapLinear) then
  begin
    { the most common case has a single step for all of it }
    if IsTooFar then
      P.Append(TSkPipelineOp.BilerpClampN32Exact, Upper.Gather)
    else
      P.Append(TSkPipelineOp.BilerpClampN32, Upper.Gather);
    Exit;
  end;
  if IsClamped and FSampling.IsCubic then
    P.Append(TSkPipelineOp.BicubicClampN32, Upper.Gather)
  else
  begin
    Sampler := P.Arena.Alloc(SizeOf(TSkSamplerContext));
    { the larger version }
    AppendSamples(Upper);
    if Mips <> nil then
    begin
      P.Append(TSkPipelineOp.MipmapLinearUpdate, Mips);
      { the smaller one }
      AppendSamples(Lower);
      { and both together }
      P.Append(TSkPipelineOp.MipmapLinearFinish, Mips);
    end;
  end;
  { the curve can give more than there is }
  if FSampling.IsCubic then
    P.Append(TSkPipelineOp.ClampGamut);
end;

procedure TSkImageShader.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(FImage.UniqueID);
  Hash.Add(Ord(FTileX) + 8 * Ord(FTileY) + 64 * Ord(FSampling.Filter) + 512 * Ord(FSampling.Mipmap) +
    4096 * Ord(FSampling.IsCubic));
  if FSampling.IsCubic then
  begin
    Hash.AddSingle(FSampling.B);
    Hash.AddSingle(FSampling.C);
  end;
end;

end.
