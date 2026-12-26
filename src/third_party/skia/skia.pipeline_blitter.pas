{ skia.pipeline_blitter - draws with a pipeline of steps: colours from a shader, and all
  blend modes. After src/core/SkRasterPipelineBlitter.cpp of the Skia that is in
  Chromium 150. Copyright 2016 Google Inc. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see licences/skia.txt.

  What is different here: the picture is sRGB, or has only coverage; no shaders for the
  clip, and no blenders of one's own. }
unit skia.pipeline_blitter;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.blend_mode, skia.blitter, skia.color, skia.matrix, skia.paint, skia.pixmap,
  skia.raster_pipeline, skia.rect;

type
  TSkPipelineBlitter = class(TSkBlitter)
  private
    FDst: TSkPixmap;
    FArena: TSkPipelineArena;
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
  B := TSkPipelineBlitter.Create(Dst);
  Result := B;
  B.FIsPlain := not HasSpace and not Paint.Dither and (Dst.Format = kSkN32);
  IsOpaque := Paint.Color.A = 1;
  if Paint.Shader = nil then
  begin
    B.FColor.AppendConstantColor(Paint.Color.Premul);
    B.SetUp(Paint, IsOpaque, True);
    Exit;
  end;
  Rec.PaintColor := Paint.Color;
  Rec.DstBounds := DevBounds;
  if not Paint.Shader.AppendStages(B.FColor, Rec, TSkMatrixRec.Create(CTM)) then
  begin
    B.Free;
    Exit(nil);
  end;
  if not IsOpaque then
  begin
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
  Memory^ := Source;
  B.FColor.AppendLoad(kSkN32, Memory);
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
  FRect := TSkRasterPipeline.Create(FArena);
  FAntiH := TSkRasterPipeline.Create(FArena);
  FMask := TSkRasterPipeline.Create(FArena);
end;

destructor TSkPipelineBlitter.Destroy;
begin
  FArena.Free;
  inherited;
end;

procedure TSkPipelineBlitter.SetUp(const Paint: TSkPaint; IsOpaque, IsConstant: Boolean);
var P: TSkRasterPipeline; Color: ^TSkColor4f; Memory: PSkMemoryContext; Rate: PSingle;
begin
  FDstMemory := FArena.Alloc(SizeOf(TSkMemoryContext));
  FMaskMemory := FArena.Alloc(SizeOf(TSkMemoryContext));
  FCoverage := FArena.AllocSingles(1);
  if IsConstant then
  begin
    { find the colour once, and not again for each pixel }
    Color := FArena.Alloc(SizeOf(TSkColor4f));
    Memory := FArena.Alloc(SizeOf(TSkMemoryContext));
    Memory.Pixels := PByte(Color);
    FColor.Append(TSkPipelineOp.Clamp01);
    FColor.Append(TSkPipelineOp.StoreF32, Memory);
    FColor.Run(0, 0, 1, 1);
    FColor.Reset;
    FColor.AppendConstantColor(Color^);
    IsOpaque := Color.A = 1;
  end
  else if Paint.Dither and (FDst.Format <> kSkA8) then
  begin
    Rate := FArena.AllocSingles(1);
    Rate^ := 1 / 255;
    FColor.Append(TSkPipelineOp.Dither, Rate);
  end;
  FBlendMode := Paint.BlendMode;
  if IsOpaque and (FBlendMode = kSkBlendSrcOver) then FBlendMode := kSkBlendSrc;
  if IsConstant and (FBlendMode = kSkBlendSrc) then
  begin
    FIsMemSet := True;
    P := TSkRasterPipeline.Create(FArena);
    P.Extend(FColor);
    FDstMemory.Pixels := @FMemSetColor;
    P.AppendStore(FDst.Format, FDstMemory);
    P.Run(0, 0, 1, 1);
  end;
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
  if FRect.IsEmpty then
  begin
    FRect.Extend(FColor);
    FRect.Append(TSkPipelineOp.Clamp01);
    if FIsPlain and (FBlendMode = kSkBlendSrcOver) then
      FRect.Append(TSkPipelineOp.SrcOverN32, FDstMemory)
    else
    begin
      if FBlendMode <> kSkBlendSrc then
      begin
        FRect.AppendLoadDst(FDst.Format, FDstMemory);
        FRect.AppendBlendMode(FBlendMode);
      end;
      FRect.AppendStore(FDst.Format, FDstMemory);
    end;
  end;
  FRect.Run(X, Y, Width, Height);
end;

procedure TSkPipelineBlitter.AddCoverage(var P: TSkRasterPipeline; Scale, Lerp: TSkPipelineOp;
  Context: Pointer);
begin
  P.Extend(FColor);
  P.Append(TSkPipelineOp.Clamp01);
  if SkBlendSupportsCoverageAsAlpha(FBlendMode) then
  begin
    P.Append(Scale, Context);
    P.AppendLoadDst(FDst.Format, FDstMemory);
    P.AppendBlendMode(FBlendMode);
  end
  else
  begin
    P.AppendLoadDst(FDst.Format, FDstMemory);
    P.AppendBlendMode(FBlendMode);
    P.Append(Lerp, Context);
  end;
  P.AppendStore(FDst.Format, FDstMemory);
end;

procedure TSkPipelineBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var Count: LongInt;
begin
  if FAntiH.IsEmpty then
    AddCoverage(FAntiH, TSkPipelineOp.Scale1Float, TSkPipelineOp.Lerp1Float, FCoverage);
  Count := Runs^;
  while Count > 0 do
  begin
    case Alpha^ of
      0: ;
      255: BlitRect(X, Y, Count, 1);
    else
      FCoverage^ := Single(Alpha^) * Single(1 / 255);
      FAntiH.Run(X, Y, Count, 1);
    end;
    Inc(X, Count);
    Inc(Alpha, Count);
    Inc(Runs, Count);
    Count := Runs^;
  end;
end;

procedure TSkPipelineBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
begin
  if Mask.Format <> kSkMaskA8 then
  begin
    inherited BlitMask(Mask, Clip);
    Exit;
  end;
  if FMask.IsEmpty then
    AddCoverage(FMask, TSkPipelineOp.ScaleU8, TSkPipelineOp.LerpU8, FMaskMemory);
  FMaskMemory.Stride := Mask.RowBytes;
  FMaskMemory.Pixels := Mask.Image - Mask.Bounds.Left - PtrInt(Mask.Bounds.Top) * Mask.RowBytes;
  FMask.Run(Clip.Left, Clip.Top, Clip.Width, Clip.Height);
end;

function MaskOf(Image: PByte; X, Y, Width, Height, RowBytes: LongInt): TSkMask;
begin
  Result.Image := Image;
  Result.Bounds := TSkIRect.MakeXYWH(X, Y, Width, Height);
  Result.RowBytes := RowBytes;
  Result.Format := kSkMaskA8;
end;

procedure TSkPipelineBlitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var Coverage: array[0..1] of Byte; Mask: TSkMask;
begin
  Coverage[0] := A0;
  Coverage[1] := A1;
  Mask := MaskOf(@Coverage[0], X, Y, 2, 1, 2);
  BlitMask(Mask, Mask.Bounds);
end;

procedure TSkPipelineBlitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var Coverage: array[0..1] of Byte; Mask: TSkMask;
begin
  Coverage[0] := A0;
  Coverage[1] := A1;
  Mask := MaskOf(@Coverage[0], X, Y, 1, 2, 1);
  BlitMask(Mask, Mask.Bounds);
end;

procedure TSkPipelineBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var Mask: TSkMask;
begin
  { the same byte for every row }
  Mask := MaskOf(@Alpha, X, Y, 1, Height, 0);
  BlitMask(Mask, Mask.Bounds);
end;

end.
