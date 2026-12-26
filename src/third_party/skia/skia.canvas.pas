{ skia.canvas - what everything is drawn on: a matrix and a clip which can be put aside and
  taken back, and layers, which are drawn on their own first. After src/core/SkCanvas.cpp,
  SkM44.cpp, SkDevice.cpp, SkBitmapDevice.cpp and SkRasterClipStack.h, and include/core/SkM44.h
  of the Skia that is in Chromium 150. Copyright 2006 The Android Open Source Project; 2008,
  2020 Google Inc. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/skia.txt.

  What is different here:
  - only what Chromium uses to draw a page, and no filters of layers yet;
  - clips take away only what is outside them. }
unit skia.canvas;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  skia.aaclip, skia.draw, skia.font, skia.image, skia.matrix, skia.paint, skia.path, skia.pixmap,
  skia.raster_clip, skia.rect, skia.rrect;

type
  { with depth: four rows of four numbers, column after column }
  TSkM44 = record
    M: array[0..15] of Single;
    class function Identity: TSkM44; static;
    class function Make(const From: TSkMatrix): TSkM44; static;
    { A after B }
    class function Concat(const A, B: TSkM44): TSkM44; static;
    class operator Equal(const A, B: TSkM44): Boolean;
    procedure PreConcat(const Other: TSkM44);
    procedure PreTranslate(X, Y: Single; Z: Single = 0);
    procedure PreScale(X, Y: Single);
    procedure PostTranslate(X, Y: Single);
    { without depth }
    function AsM33: TSkMatrix;
  end;

  TSkCanvas = class
  private type
    { what is drawn on; its first pixel is at Left, Top of the canvas }
    TDevice = record
      Pixels: TSkPixmap;
      Left, Top: LongInt;
    end;
    PState = ^TState;
    TState = record
      CTM: TSkM44;
      Clip: TSkRasterClip;
      Device: TDevice;
      { only of a layer: its pixels, and how they are drawn on what was there before }
      IsLayer: Boolean;
      Layer: TSkBitmap;
      Paint: TSkPaint;
    end;
  private
    FStates: array of TState;
    FCount: LongInt;
    function Top: PState; inline;
    function GetCTM: TSkM44;
    { of the device now drawn on }
    function DeviceMatrix: TSkMatrix;
  public
    { Device has to stay as long as this does }
    constructor Create(const Device: TSkPixmap);
    procedure Save;
    { without BoundsHint all that the clip leaves may be drawn on }
    procedure SaveLayer(BoundsHint: PSkRect; const Paint: TSkPaint); overload;
    procedure SaveLayer(BoundsHint: PSkRect; Alpha: Single); overload;
    procedure Restore;
    procedure RestoreToCount(Count: LongInt);
    property SaveCount: LongInt read FCount;

    property CTM: TSkM44 read GetCTM;
    procedure Translate(DX, DY: Single);
    procedure Scale(SX, SY: Single);
    procedure Concat(const M: TSkMatrix); overload;
    procedure Concat(const M: TSkM44); overload;
    procedure SetMatrix(const M: TSkM44);

    { with kSkClipDifference it is what is left out }
    procedure ClipRect(const R: TSkRect; AntiAlias: Boolean = False; Op: TSkClipOp = kSkClipIntersect);
    procedure ClipRRect(const R: TSkRRect; AntiAlias: Boolean; Op: TSkClipOp = kSkClipIntersect);
    procedure ClipPath(const Path: TSkPath; AntiAlias: Boolean; Op: TSkClipOp = kSkClipIntersect);
    function IsClipEmpty: Boolean;
    { in pixels }
    function DeviceClipBounds: TSkIRect;

    { with the matrix and the clip as they are now }
    function Draw: TSkDraw;
    procedure DrawPaint(const Paint: TSkPaint);
    procedure DrawRect(const R: TSkRect; const Paint: TSkPaint);
    procedure DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
    { what is in Outer but not in Inner }
    procedure DrawDRRect(const Outer, Inner: TSkRRect; const Paint: TSkPaint);
    procedure DrawOval(const R: TSkRect; const Paint: TSkPaint);
    procedure DrawPath(const Path: TSkPath; const Paint: TSkPaint);
    procedure DrawLine(const A, B: TSkPoint; const Paint: TSkPaint);
    procedure DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt; const Paint: TSkPaint);
    procedure DrawImageRect(const Image: ISkImage; const Src, Dst: TSkRect;
      const Sampling: TSkSampling; const Paint: TSkPaint; IsStrict: Boolean);
    procedure DrawGlyphs(const Font: TSkFont; Glyphs: PWord; Positions: PSkPoint; Count: LongInt;
      const Origin: TSkPoint; const Paint: TSkPaint);
  end;

implementation

uses skia.strike;

{ ---- TSkM44 ------------------------------------------------------------------------ }

class function TSkM44.Identity: TSkM44;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    Result.M[I] := Ord(I mod 5 = 0);
end;

class function TSkM44.Make(const From: TSkMatrix): TSkM44;
begin
  Result := Identity;
  Result.M[0] := From[0];
  Result.M[4] := From[1];
  Result.M[12] := From[2];
  Result.M[1] := From[3];
  Result.M[5] := From[4];
  Result.M[13] := From[5];
  Result.M[3] := From[6];
  Result.M[7] := From[7];
  Result.M[15] := From[8];
end;

class function TSkM44.Concat(const A, B: TSkM44): TSkM44;
var
  Row, Column: LongInt;
  S: Single;
begin
  { in this order: the last digits depend on it }
  for Column := 0 to 3 do
    for Row := 0 to 3 do
    begin
      S := Single(A.M[8 + Row] * B.M[Column * 4 + 2]) + Single(A.M[12 + Row] * B.M[Column * 4 + 3]);
      S := Single(A.M[4 + Row] * B.M[Column * 4 + 1]) + S;
      Result.M[Column * 4 + Row] := Single(A.M[Row] * B.M[Column * 4]) + S;
    end;
end;

class operator TSkM44.Equal(const A, B: TSkM44): Boolean;
var
  I: LongInt;
begin
  for I := 0 to 15 do
    if A.M[I] <> B.M[I] then
      Exit(False);
  Result := True;
end;

procedure TSkM44.PreConcat(const Other: TSkM44);
begin
  Self := Concat(Self, Other);
end;

procedure TSkM44.PreTranslate(X, Y, Z: Single);
var
  Row: LongInt;
  S: Single;
begin
  for Row := 0 to 3 do
  begin
    S := Single(M[8 + Row] * Z) + M[12 + Row];
    S := Single(M[4 + Row] * Y) + S;
    M[12 + Row] := Single(M[Row] * X) + S;
  end;
end;

procedure TSkM44.PreScale(X, Y: Single);
var
  Row: LongInt;
begin
  for Row := 0 to 3 do
  begin
    M[Row] := M[Row] * X;
    M[4 + Row] := M[4 + Row] * Y;
  end;
end;

procedure TSkM44.PostTranslate(X, Y: Single);
var
  Column: LongInt;
begin
  for Column := 0 to 3 do
  begin
    M[Column * 4] := Single(X * M[Column * 4 + 3]) + M[Column * 4];
    M[Column * 4 + 1] := Single(Y * M[Column * 4 + 3]) + M[Column * 4 + 1];
  end;
end;

function TSkM44.AsM33: TSkMatrix;
begin
  Result := TSkMatrix.MakeAll(M[0], M[4], M[12], M[1], M[5], M[13], M[3], M[7], M[15]);
end;

{ ---- what is put aside ------------------------------------------------------------- }

constructor TSkCanvas.Create(const Device: TSkPixmap);
begin
  inherited Create;
  SetLength(FStates, 8);
  FCount := 1;
  FStates[0].CTM := TSkM44.Identity;
  FStates[0].Clip := TSkRasterClip.Make(Device.Bounds);
  FStates[0].Device.Pixels := Device;
end;

function TSkCanvas.Top: PState;
begin
  Result := @FStates[FCount - 1];
end;

procedure TSkCanvas.Save;
begin
  if FCount = Length(FStates) then
    SetLength(FStates, FCount * 2);
  FStates[FCount].CTM := FStates[FCount - 1].CTM;
  FStates[FCount].Clip := FStates[FCount - 1].Clip;
  FStates[FCount].Device := FStates[FCount - 1].Device;
  FStates[FCount].IsLayer := False;
  Inc(FCount);
end;

procedure TSkCanvas.SaveLayer(BoundsHint: PSkRect; const Paint: TSkPaint);
var
  Bounds: TSkIRect;
  M, Inverse: TSkMatrix;
  S: PState;
begin
  Save;
  S := Top;
  if S^.Clip.IsEmpty then
    Exit;
  Bounds := S^.Clip.Bounds;
  M := DeviceMatrix;
  if not M.IsFinite or not M.Invert(Inverse) or
    (BoundsHint <> nil) and not Bounds.Intersect(M.MapRect(BoundsHint^).RoundOut) then
  begin
    { nothing of it will be seen }
    S^.Clip.SetEmpty;
    Exit;
  end;
  S^.IsLayer := True;
  S^.Paint := Paint;
  S^.Layer.Allocate(Bounds.Width, Bounds.Height);
  S^.Device.Pixels := S^.Layer.Pixmap;
  Inc(S^.Device.Left, Bounds.Left);
  Inc(S^.Device.Top, Bounds.Top);
  S^.Clip := TSkRasterClip.Make(S^.Device.Pixels.Bounds);
end;

procedure TSkCanvas.SaveLayer(BoundsHint: PSkRect; Alpha: Single);
var
  Paint: TSkPaint;
begin
  Paint.Color.A := Alpha;
  SaveLayer(BoundsHint, Paint);
end;

procedure TSkCanvas.Restore;
var
  S: PState;
  Image: ISkImage;
  Left, Top_: LongInt;
begin
  if FCount = 1 then
    Exit;
  S := Top;
  Dec(FCount);
  if not S^.IsLayer then
    Exit;
  Image := SkMakeImage(S^.Layer);
  S^.Layer := Default(TSkBitmap);
  S^.IsLayer := False;
  Left := S^.Device.Left - FStates[FCount - 1].Device.Left;
  Top_ := S^.Device.Top - FStates[FCount - 1].Device.Top;
  Draw.DrawLayer(Image, Left, Top_, S^.Paint);
end;

procedure TSkCanvas.RestoreToCount(Count: LongInt);
begin
  while FCount > Count do
    Restore;
end;

{ ---- matrix and clip --------------------------------------------------------------- }

function TSkCanvas.GetCTM: TSkM44;
begin
  Result := FStates[FCount - 1].CTM;
end;

function TSkCanvas.DeviceMatrix: TSkMatrix;
var
  M: TSkM44;
  S: PState;
begin
  S := Top;
  M := S^.CTM;
  if (S^.Device.Left <> 0) or (S^.Device.Top <> 0) then
    M.PostTranslate(-S^.Device.Left, -S^.Device.Top);
  Result := M.AsM33;
end;

procedure TSkCanvas.Translate(DX, DY: Single);
begin
  if (DX <> 0) or (DY <> 0) then
    FStates[FCount - 1].CTM.PreTranslate(DX, DY);
end;

procedure TSkCanvas.Scale(SX, SY: Single);
begin
  if (SX <> 1) or (SY <> 1) then
    FStates[FCount - 1].CTM.PreScale(SX, SY);
end;

procedure TSkCanvas.Concat(const M: TSkMatrix);
begin
  if not M.IsIdentity then
    Concat(TSkM44.Make(M));
end;

procedure TSkCanvas.Concat(const M: TSkM44);
begin
  FStates[FCount - 1].CTM.PreConcat(M);
end;

procedure TSkCanvas.SetMatrix(const M: TSkM44);
begin
  FStates[FCount - 1].CTM := M;
end;

procedure TSkCanvas.ClipRect(const R: TSkRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  if R.IsFinite then
    FStates[FCount - 1].Clip.Op(R.MakeSorted, DeviceMatrix, Op, AntiAlias);
end;

procedure TSkCanvas.ClipRRect(const R: TSkRRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  if R.IsRect then
    ClipRect(R.Rect, AntiAlias, Op)
  else
    FStates[FCount - 1].Clip.Op(R, DeviceMatrix, Op, AntiAlias);
end;

procedure TSkCanvas.ClipPath(const Path: TSkPath; AntiAlias: Boolean; Op: TSkClipOp);
var
  R: TSkRect;
  RR: TSkRRect;
begin
  if not Path.IsInverse and FStates[FCount - 1].CTM.AsM33.RectStaysRect then
  begin
    if Path.IsRect(R) then
    begin
      ClipRect(R, AntiAlias, Op);
      Exit;
    end;
    if Path.IsOval(R) then
    begin
      ClipRRect(TSkRRect.MakeOval(R), AntiAlias, Op);
      Exit;
    end;
    if Path.IsRRect(RR) then
    begin
      ClipRRect(RR, AntiAlias, Op);
      Exit;
    end;
  end;
  FStates[FCount - 1].Clip.Op(Path, DeviceMatrix, Op, AntiAlias);
end;

function TSkCanvas.IsClipEmpty: Boolean;
begin
  Result := FStates[FCount - 1].Clip.IsEmpty;
end;

function TSkCanvas.DeviceClipBounds: TSkIRect;
begin
  Result := FStates[FCount - 1].Clip.Bounds;
  Result.Offset(FStates[FCount - 1].Device.Left, FStates[FCount - 1].Device.Top);
end;

{ ---- drawing ----------------------------------------------------------------------- }

function TSkCanvas.Draw: TSkDraw;
var
  S: PState;
begin
  S := Top;
  Result.Dst := S^.Device.Pixels;
  Result.CTM := DeviceMatrix;
  Result.Clip := @S^.Clip;
  Result.MaskMode := kSkNoMask;
end;

procedure TSkCanvas.DrawPaint(const Paint: TSkPaint);
begin
  Draw.DrawPaint(Paint);
end;

procedure TSkCanvas.DrawRect(const R: TSkRect; const Paint: TSkPaint);
begin
  Draw.DrawRect(R.MakeSorted, Paint);
end;

procedure TSkCanvas.DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
begin
  if R.IsRect or R.IsEmpty then
    DrawRect(R.Rect, Paint)
  else if R.IsOval then
    DrawOval(R.Rect, Paint)
  else
    Draw.DrawRRect(R, Paint);
end;

procedure TSkCanvas.DrawDRRect(const Outer, Inner: TSkRRect; const Paint: TSkPaint);
var
  Path: TSkPathBuilder;
begin
  if Outer.IsEmpty then
    Exit;
  if Inner.IsEmpty then
  begin
    DrawRRect(Outer, Paint);
    Exit;
  end;
  if not Outer.Rect.Contains(Inner.Rect) then
    Exit;
  Path.AddRRect(Outer);
  Path.AddRRect(Inner);
  Path.FillType := kSkEvenOdd;
  Draw.DrawPath(Path.Detach, Paint);
end;

procedure TSkCanvas.DrawOval(const R: TSkRect; const Paint: TSkPaint);
begin
  Draw.DrawPath(TSkPath.MakeOval(R.MakeSorted), Paint);
end;

procedure TSkCanvas.DrawPath(const Path: TSkPath; const Paint: TSkPaint);
begin
  if not Path.IsFinite then
    Exit;
  if Path.IsInverse and (Path.Bounds.Width <= 0) and (Path.Bounds.Height <= 0) then
    DrawPaint(Paint)
  else
    Draw.DrawPath(Path, Paint);
end;

procedure TSkCanvas.DrawLine(const A, B: TSkPoint; const Paint: TSkPaint);
var
  P: array[0..1] of TSkPoint;
begin
  P[0] := A;
  P[1] := B;
  DrawPoints(kSkLines, @P[0], 2, Paint);
end;

procedure TSkCanvas.DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt;
  const Paint: TSkPaint);
begin
  Draw.DrawPoints(Mode, Points, Count, Paint);
end;

procedure TSkCanvas.DrawImageRect(const Image: ISkImage; const Src, Dst: TSkRect;
  const Sampling: TSkSampling; const Paint: TSkPaint; IsStrict: Boolean);
begin
  if not Dst.IsEmpty and not Src.IsEmpty and Dst.IsFinite and Src.IsFinite then
    Draw.DrawImageRect(Image, Src, Dst, Sampling, Paint, IsStrict);
end;

procedure TSkCanvas.DrawGlyphs(const Font: TSkFont; Glyphs: PWord; Positions: PSkPoint;
  Count: LongInt; const Origin: TSkPoint; const Paint: TSkPaint);
begin
  if Count > 0 then
    SkDrawGlyphs(Draw, Font, Glyphs, Positions, Count, Origin, Paint);
end;

end.
