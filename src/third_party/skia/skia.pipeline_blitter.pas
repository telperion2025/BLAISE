{ skia.pipeline_blitter - draws with a pipeline of steps: colours from a shader, and all
  blend modes. After src/core/SkRasterPipelineBlitter.cpp of the Skia that is in
  Chromium 150. Copyright 2016 Google Inc. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/skia.txt.

  What is different here: the picture is sRGB, or has only coverage; no shaders for the
  clip, and no blenders of one's own. }
unit skia.pipeline_blitter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.blend_mode, skia.blitter, skia.color, skia.matrix, skia.paint, skia.pixmap,
  skia.raster_pipeline, skia.rect;

type
  { a blitter for everything that has no faster one }
  TSkPipelineBlitter = class(TSkBlitter)
  private
    { the picture that is drawn into }
    FDst: TSkPixmap;
    { owns what the steps point to }
    FArena: TSkPipelineArena;
    { the colour, and then one for each kind of coverage }
    FColor, FRect, FAntiH, FMask: TSkRasterPipeline;
    FBlendMode: TSkBlendMode;
    FIsMemSet: Boolean;
    { rounds as Skia does for pixels that say nothing about their colours }
    FIsPlain: Boolean;
    FMemSetColor: LongWord;
    { what the steps look at while they run }
    FDstMemory, FMaskMemory: PSkMemoryContext;
    FCoverage: PSingle;
    procedure SetUp(const Paint: TSkPaint; IsOpaque, IsConstant: Boolean);
    { with coverage that is multiplied by, or mixed in at the end }
    procedure AddCoverage(var P: TSkRasterPipeline; Scale, Lerp: TSkPipelineOp; Context: Pointer);
  public
    { the steps come later, with SetUp }
    constructor Create(const Dst: TSkPixmap);
    destructor Destroy; override;
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
    procedure BlitAntiH2(X, Y: LongInt; A0, A1: Byte); override;
    procedure BlitAntiV2(X, Y: LongInt; A0, A1: Byte); override;
  end;

{ nil if there is nothing to draw. HasSpace: Dst says which colours its numbers stand for }
function SkCreatePipelineBlitter(const Dst: TSkPixmap; const Paint: TSkPaint; const CTM: TSkMatrix;
  const DevBounds: TSkRect; HasSpace: Boolean): TSkBlitter; overload;
{ takes the colours from pixels, in place of the shader of Paint }
function SkCreatePipelineBlitter(const Dst: TSkPixmap; const Paint: TSkPaint;
  const Source: TSkMemoryContext; IsOpaque: Boolean): TSkBlitter; overload;

implementation

uses skia.shader;

function SkCreatePipelineBlitter(const Dst: TSkPixmap; const Paint: TSkPaint; const CTM: TSkMatrix;
  const DevBounds: TSkRect; HasSpace: Boolean): TSkBlitter;
var B: TSkPipelineBlitter; Rec: TSkStageRec; IsOpaque: Boolean; Alpha: PSingle;
begin
  { the colour is a list of steps as well }
  B := TSkPipelineBlitter.Create(Dst);
  Result := B;
  B.FIsPlain := not HasSpace and not Paint.Dither and (Dst.Format = kSkN32);
  IsOpaque := Paint.Color.A = 1;
  if Paint.Shader = nil then
  begin
    { one colour for all pixels }
    B.FColor.AppendConstantColor(Paint.Color.Premul);
    B.SetUp(Paint, IsOpaque, True);
    Exit;
  end;
  Rec.PaintColor := Paint.Color;
  Rec.DstBounds := DevBounds;
  { a shader that can't be drawn }
  if not Paint.Shader.AppendStages(B.FColor, Rec, TSkMatrixRec.Create(CTM)) then
  begin
    B.Free;
    Exit(nil);
  end;
  { the alpha of the paint makes the shader weaker }
  if not IsOpaque then
  begin
    { one number for all pixels }
    Alpha := B.FArena.AllocSingles(1);
    Alpha^ := Paint.Color.A;
    B.FColor.Append(TSkPipelineOp.Scale1Float, Alpha);
  end;
  B.SetUp(Paint, IsOpaque and Paint.Shader.IsOpaque, Paint.Shader.IsConstant);
end;

function SkCreatePipelineBlitter(const Dst: TSkPixmap; const Paint: TSkPaint;
  const Source: TSkMemoryContext; IsOpaque: Boolean): TSkBlitter;
var B: TSkPipelineBlitter; Memory: PSkMemoryContext; Alpha: PSingle;
begin
  B := TSkPipelineBlitter.Create(Dst);
  Result := B;
  Memory := B.FArena.Alloc(SizeOf(TSkMemoryContext));
  { a copy that lives as long as the blitter }
  Memory^ := Source;
  B.FColor.AppendLoad(kSkN32, Memory);
  { and here it makes the pixels weaker }
  if Paint.Color.A <> 1 then
  begin
    Alpha := B.FArena.AllocSingles(1);
    Alpha^ := Paint.Color.A;
    B.FColor.Append(TSkPipelineOp.Scale1Float, Alpha);
  end;
  B.SetUp(Paint, IsOpaque and (Paint.Color.A = 1), False);
end;

{ ---- TSkPipelineBlitter ------------------------------------------------------------ }

constructor TSkPipelineBlitter.Create(const Dst: TSkPixmap);
begin
  inherited Create;
  FDst := Dst;
  FArena := TSkPipelineArena.Create;
  FColor := TSkRasterPipeline.Create(FArena);
  { made when they are used for the first time }
  FRect := TSkRasterPipeline.Create(FArena);
  FAntiH := TSkRasterPipeline.Create(FArena);
  FMask := TSkRasterPipeline.Create(FArena);
end;

destructor TSkPipelineBlitter.Destroy;
begin
  { with it goes everything that the steps used }
  FArena.Free;
  inherited;
end;

{ what is the same for all shapes }
procedure TSkPipelineBlitter.SetUp(const Paint: TSkPaint; IsOpaque, IsConstant: Boolean);
var P: TSkRasterPipeline; Color: ^TSkColor4f; Memory: PSkMemoryContext; Rate: PSingle;
begin
  { the steps keep the address, and what is there may change later }
  FDstMemory := FArena.Alloc(SizeOf(TSkMemoryContext));
  FMaskMemory := FArena.Alloc(SizeOf(TSkMemoryContext));
  FCoverage := FArena.AllocSingles(1);
  if IsConstant then
  begin
    { find the colour once, and not again for each pixel }
    Color := FArena.Alloc(SizeOf(TSkColor4f));
    Memory := FArena.Alloc(SizeOf(TSkMemoryContext));
    { the one pixel is stored here }
    Memory.Pixels := PByte(Color);
    FColor.Append(TSkPipelineOp.Clamp01);
    FColor.Append(TSkPipelineOp.StoreF32, Memory);
    { a picture of one pixel }
    FColor.Run(0, 0, 1, 1);
    FColor.Reset;
    FColor.AppendConstantColor(Color^);
    IsOpaque := Color.A = 1;
  end
  else if Paint.Dither and (FDst.Format <> kSkA8) then
  begin
    Rate := FArena.AllocSingles(1);
    { one step of a byte is as much as it may change }
    Rate^ := 1 / 255;
    FColor.Append(TSkPipelineOp.Dither, Rate);
  end;
  FBlendMode := Paint.BlendMode;
  { with nothing shining through the colour is simply written }
  if IsOpaque and (FBlendMode = kSkBlendSrcOver) then FBlendMode := kSkBlendSrc;
  { it is always the same number, so it is found once }
  if IsConstant and (FBlendMode = kSkBlendSrc) then
  begin
    FIsMemSet := True;
    P := TSkRasterPipeline.Create(FArena);
    P.Extend(FColor);
    { one pixel is drawn into the number }
    FDstMemory.Pixels := @FMemSetColor;
    P.AppendStore(FDst.Format, FDstMemory);
    P.Run(0, 0, 1, 1);
  end;
  { from here on the steps look at the picture itself }
  FDstMemory.Pixels := FDst.Pixels;
  FDstMemory.Stride := FDst.RowBytes;
  if FDst.Format <> kSkA8 then FDstMemory.Stride := FDst.RowBytes div 4;
end;

procedure TSkPipelineBlitter.BlitH(X, Y, Width: LongInt);
begin
  BlitRect(X, Y, Width, 1);
end;

procedure TSkPipelineBlitter.BlitRect(X, Y, Width, Height: LongInt);
begin
  { no steps are needed }
  if FIsMemSet then
  begin
    while Height > 0 do
    begin
      if FDst.Format <> kSkA8 then SkMemSet32(FDst.Addr32(X, Y), FMemSetColor, Width)
      else FillChar(FDst.Addr8(X, Y)^, Width, FMemSetColor and 255);
      Inc(Y);
      Dec(Height);
    end;
    Exit;
  end;
  { put together when they are needed for the first time }
  if FRect.IsEmpty then
  begin
    FRect.Extend(FColor);
    FRect.Append(TSkPipelineOp.Clamp01);
    if FIsPlain and (FBlendMode = kSkBlendSrcOver) then
      FRect.Append(TSkPipelineOp.SrcOverN32, FDstMemory)
    else
    begin
      { for this mode it does not matter what was there }
      if FBlendMode <> kSkBlendSrc then
      begin
        { what was there, mixed, and then stored }
        FRect.AppendLoadDst(FDst.Format, FDstMemory);
        FRect.AppendBlendMode(FBlendMode);
      end;
      FRect.AppendStore(FDst.Format, FDstMemory);
    end;
  end;
  { all rows at once }
  FRect.Run(X, Y, Width, Height);
end;

procedure TSkPipelineBlitter.AddCoverage(var P: TSkRasterPipeline; Scale, Lerp: TSkPipelineOp;
  Context: Pointer);
begin
  { the colour first }
  P.Extend(FColor);
  P.Append(TSkPipelineOp.Clamp01);
  { with these modes half covered is the same as half as strong }
  if SkBlendSupportsCoverageAsAlpha(FBlendMode) then
  begin
    P.Append(Scale, Context);
    P.AppendLoadDst(FDst.Format, FDstMemory);
    P.AppendBlendMode(FBlendMode);
  end
  else
  begin
    { with others the result is mixed with what was there }
    P.AppendLoadDst(FDst.Format, FDstMemory);
    P.AppendBlendMode(FBlendMode);
    P.Append(Lerp, Context);
  end;
  P.AppendStore(FDst.Format, FDstMemory);
end;

procedure TSkPipelineBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var Count: LongInt;
begin
  { the steps are the same each time }
  if FAntiH.IsEmpty then
    AddCoverage(FAntiH, TSkPipelineOp.Scale1Float, TSkPipelineOp.Lerp1Float, FCoverage);
  { how many pixels are alike }
  Count := Runs^;
  while Count > 0 do
  begin
    { not covered, all of it, or in part }
    case Alpha^ of
      0: ;
      255: BlitRect(X, Y, Count, 1);
    else
      { a byte becomes a number from 0 to 1 }
      FCoverage^ := Single(Alpha^) * Single(1 / 255);
      FAntiH.Run(X, Y, Count, 1);
    end;
    { to the next run }
    Inc(X, Count);
    Inc(Alpha, Count);
    Inc(Runs, Count);
    Count := Runs^;
  end;
end;

{ the coverage lies in a picture of its own }
procedure TSkPipelineBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
begin
  { the other kinds are taken apart into runs }
  if Mask.Format <> kSkMaskA8 then
  begin
    inherited BlitMask(Mask, Clip);
    Exit;
  end;
  if FMask.IsEmpty then
    AddCoverage(FMask, TSkPipelineOp.ScaleU8, TSkPipelineOp.LerpU8, FMaskMemory);
  FMaskMemory.Stride := Mask.RowBytes;
  { so that the pixel at X, Y finds its own byte }
  FMaskMemory.Pixels := Mask.Image - Mask.Bounds.Left - PtrInt(Mask.Bounds.Top) * Mask.RowBytes;
  FMask.Run(Clip.Left, Clip.Top, Clip.Width, Clip.Height);
end;

{ a small mask from bytes that are at hand }
function MaskOf(Image: PByte; X, Y, Width, Height, RowBytes: LongInt): TSkMask;
begin
  Result.Image := Image;
  Result.Bounds := TSkIRect.MakeXYWH(X, Y, Width, Height);
  Result.RowBytes := RowBytes;
  Result.Format := kSkMaskA8;
end;

{ two pixels side by side are a mask of two bytes }
procedure TSkPipelineBlitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var Coverage: array[0..1] of Byte; Mask: TSkMask;
begin
  Coverage[0] := A0;
  Coverage[1] := A1;
  Mask := MaskOf(@Coverage[0], X, Y, 2, 1, 2);
  BlitMask(Mask, Mask.Bounds);
end;

{ and two below each other are one as well }
procedure TSkPipelineBlitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var Coverage: array[0..1] of Byte; Mask: TSkMask;
begin
  Coverage[0] := A0;
  Coverage[1] := A1;
  Mask := MaskOf(@Coverage[0], X, Y, 1, 2, 1);
  BlitMask(Mask, Mask.Bounds);
end;

{ the same byte is used for each row }
procedure TSkPipelineBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var Mask: TSkMask;
begin
  { the same byte for every row }
  Mask := MaskOf(@Alpha, X, Y, 1, Height, 0);
  BlitMask(Mask, Mask.Bounds);
end;

end.
