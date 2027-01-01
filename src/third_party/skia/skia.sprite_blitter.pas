{ skia.sprite_blitter - puts a picture down as it is, neither scaled nor turned. After
  src/core/SkBlitter_Sprite.cpp and SkSpriteBlitter_ARGB32.cpp of the Skia that is in
  Chromium 150. Copyright 2006 The Android Open Source Project, 2011 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here: both pictures are sRGB. }
unit skia.sprite_blitter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.blitter, skia.paint, skia.pixmap;

{ Source comes to be at Left and Top }
function SkCreateSpriteBlitter(const Dst: TSkPixmap; const Paint: TSkPaint;
  const Source: TSkPixmap; Left, Top: LongInt): TSkBlitter;

implementation

uses skia.blend_mode, skia.pipeline_blitter, skia.raster_pipeline;

type
  TSkSpriteBlitter = class(TSkBlitter)
  private
    FDst, FSource: TSkPixmap;
    FLeft, FTop: LongInt;
    FAlpha: Byte;
    { nil: only copy }
    FRow: TSkBlitRowProc;
  public
    { all shapes become rectangles }
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
  end;

procedure TSkSpriteBlitter.BlitH(X, Y, Width: LongInt);
begin
  { one row }
  BlitRect(X, Y, Width, 1);
end;

{ a picture has no smooth edges of its own }
procedure TSkSpriteBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
begin
  { only whole rectangles are drawn this way }
  Assert(False);
end;

procedure TSkSpriteBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  Row: LongInt;
begin
  { row by row, copied or mixed with what is there }
  for Row := Y to Y + Height - 1 do
    if @FRow = nil then
      { one pixel is four bytes }
      Move(FSource.Addr32(X - FLeft, Row - FTop)^, FDst.Addr32(X, Row)^, Width * 4)
    else
      FRow(FDst.Addr32(X, Row), FSource.Addr32(X - FLeft, Row - FTop), Width, FAlpha);
end;

{ a picture that is drawn pixel on pixel }
function SkCreateSpriteBlitter(const Dst: TSkPixmap; const Paint: TSkPaint;
  const Source: TSkPixmap; Left, Top: LongInt): TSkBlitter;
var
  B: TSkSpriteBlitter;
  Alpha: Byte;
  IsCopy: Boolean;
  Memory: TSkMemoryContext;
begin
  { the paint can make it weaker }
  Alpha := Paint.Alpha;
  { opaque pixels of the same kind can just be copied }
  IsCopy := (Dst.Format = Source.Format) and (Alpha = 255) and
    ((Paint.BlendMode = kSkBlendSrc) or ((Paint.BlendMode = kSkBlendSrcOver) and Source.IsOpaque));
  { for the most common kind of pixel there is a quick way to mix them }
  if IsCopy or ((Dst.Format = kSkN32) and (Source.Format = kSkN32) and
    (Paint.BlendMode = kSkBlendSrcOver)) then
  begin
    B := TSkSpriteBlitter.Create;
    B.FDst := Dst;
    B.FSource := Source;
    B.FLeft := Left;
    B.FTop := Top;
    B.FAlpha := Alpha;
    { without it, rows are copied }
    if not IsCopy then
      B.FRow := SkBlitRowFor(not Source.IsOpaque, Alpha <> 255);
    Exit(B);
  end;
  { where the pixel at 0, 0 of the surface would be in the source }
  Memory.Pixels := PByte(Source.Pixels - PtrInt(Top) * Source.RowBytes - PtrInt(Left) * 4);
  Memory.Stride := Source.RowBytes div 4;
  Result := SkCreatePipelineBlitter(Dst, Paint, Memory, Source.IsOpaque);
end;

end.
