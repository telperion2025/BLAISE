{ skia.canvas - what everything is drawn on: a matrix and a clip which can be put aside and
  taken back, and layers, which are drawn on their own first. After src/core/SkCanvas.cpp,
  SkDevice.cpp, SkBitmapDevice.cpp and SkRasterClipStack.h of the Skia that is in Chromium 150,
  and Chromium's components/viz/service/display/software_renderer.cc for what is behind a layer.
  Copyright 2006 The Android Open Source Project; 2008, 2020 Google Inc.; 2012 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE and
  licences/skia.txt.

  What is different here:
  - only what Chromium uses to draw a page;
  - a layer has one filter at most;
  - clips take away only what is outside them. }
unit skia.canvas;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  skia.aaclip, skia.draw, skia.font, skia.image, skia.image_filter_types, skia.m44, skia.matrix, skia.paint,
  skia.path, skia.pixmap, skia.raster_clip, skia.rect, skia.rrect;

type
  TSkCanvas = class
  private type
    { for a layer that also changes what is behind it }
    TBackdrop = record
      Filter: ISkImageFilter;
      Path: TSkPath;
      Alpha: Single;
      { its alpha says how much of all that is to be seen. The corner is that of the canvas }
      HasMask: Boolean;
      Mask: TSkBitmap;
      MaskX, MaskY: LongInt;
    end;
    { what is drawn on, and where its pixels are on the canvas }
    TDevice = record
      Pixels: TSkPixmap;
      ToCanvas, FromCanvas: TSkM44;
    end;
    PState = ^TState;
    TState = record
      CTM: TSkM44;
      Clip: TSkRasterClip;
      Device: TDevice;
      { to pixels of the device }
      Local: TSkM44;
      { only of a layer: its pixels, and how they are drawn on what was there before }
      IsLayer: Boolean;
      Layer: TSkBitmap;
      Paint: TSkPaint;
      Filter: ISkImageFilter;
      { -1: none }
      Backdrop: LongInt;
    end;
  private
    FBackdrops: array of TBackdrop;
    FStates: array of TState;
    FCount: LongInt;
    function Top: PState; inline;
    function GetCTM: TSkM44;
    procedure SetCTM(const M: TSkM44);
    { of the device now drawn on }
    function DeviceMatrix: TSkMatrix; inline;
    { which pixels a layer needs. False if nothing of it can be seen }
    function FindLayer(const Filter: ISkImageFilter; Content: PSkRect; out Mapping: TSkFilterMapping;
      out Bounds: TSkIRect): Boolean;
    { on the device now drawn on }
    procedure DrawFiltered(const Mapping: TSkFilterMapping; const Source: TSkFilterResult;
      const Filter: ISkImageFilter; const Paint: TSkPaint);
    procedure DrawBackdrop(const Backdrop: TBackdrop);
  public
    { Device has to stay as long as this does }
    constructor Create(const Device: TSkPixmap);
    procedure Save;
    { without BoundsHint all that the clip leaves may be drawn on. Filter changes all that is
      drawn on the layer, before Paint does }
    procedure SaveLayer(BoundsHint: PSkRect; const Paint: TSkPaint; const Filter: ISkImageFilter = nil); overload;
    procedure SaveLayer(BoundsHint: PSkRect; Alpha: Single); overload;
    { what is within Path is seen through Filter behind the layer. A layer that is put down on this one with
      kSkBlendDstIn is a mask for both }
    procedure SaveBackdropLayer(BoundsHint: PSkRect; const Paint: TSkPaint; const Path: TSkPath;
      const Filter: ISkImageFilter);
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
    { is it a layer that is drawn on now, and not yet the pixels themselves? }
    function IsOnLayer: Boolean;
    { in pixels }
    function DeviceClipBounds: TSkIRect;
    { what is drawn already within Path is seen through Filter. Mask, if it is not nil, says with its alpha how much of
      that is to be seen; its corner is at MaskX and MaskY }
    procedure DrawFilteredBackdrop(const Path: TSkPath; const Filter: ISkImageFilter; Alpha: Single; Mask: PSkBitmap;
      MaskX, MaskY: LongInt);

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

uses
  skia.blend_mode, skia.color, skia.color_filter, skia.image_filters, skia.image_shader, skia.shader, skia.strike;

{ ---- what is put aside ------------------------------------------------------------- }

{ the lowest state is the picture itself }
constructor TSkCanvas.Create(const Device: TSkPixmap);
begin
  inherited Create;
  { room for a few states at first }
  SetLength(FStates, 8);
  FCount := 1;
  FStates[0].CTM := TSkM44.Identity;
  FStates[0].Clip := TSkRasterClip.Make(Device.Bounds);
  FStates[0].Device.Pixels := Device;
  FStates[0].Device.ToCanvas := TSkM44.Identity;
  FStates[0].Device.FromCanvas := TSkM44.Identity;
  FStates[0].Local := TSkM44.Identity;
  FStates[0].Backdrop := -1;
end;

{ the one that is drawn with now }
function TSkCanvas.Top: PState;
begin
  Result := @FStates[FCount - 1];
end;

{ all is copied, so that Restore only has to go back }
procedure TSkCanvas.Save;
begin
  { twice as much room when it is full }
  if FCount = Length(FStates) then
    SetLength(FStates, FCount * 2);
  FStates[FCount].CTM := FStates[FCount - 1].CTM;
  FStates[FCount].Clip := FStates[FCount - 1].Clip;
  FStates[FCount].Device := FStates[FCount - 1].Device;
  FStates[FCount].Local := FStates[FCount - 1].Local;
  FStates[FCount].IsLayer := False;
  FStates[FCount].Backdrop := -1;
  Inc(FCount);
end;

{ a filter can need more than is seen, and works best without turns }
function TSkCanvas.FindLayer(const Filter: ISkImageFilter; Content: PSkRect; out Mapping: TSkFilterMapping;
  out Bounds: TSkIRect): Boolean;
const
  kMinThreshold = 2048;
var
  S: PState;
  Back: TSkM44;
  Center: TSkPoint;
  Known: TSkMaybeBounds;
  Smaller, Clip: TSkIRect;
  Ideal: TSkFilterMapping;
  Most: LongInt;
  Capability: TSkMatrixCapability;

  { what the filter wants to have, to fill the clip }
  function InputBounds(const M: TSkFilterMapping): TSkIRect;
  begin
    Known := TSkMaybeBounds.Unbounded;
    if Content <> nil then
      Known := TSkMaybeBounds.Of_(SkFilterRoundOut(M.RectToLayer(Content^)));
    Result := Filter.InputLayerBounds(M, M.DeviceRectToLayer(Clip), Known);
  end;

begin
  { a matrix that makes everything flat has no way back }
  S := Top;
  if not S^.Local.IsFinite or not S^.Local.Invert(Back) then
    Exit(False);
  { only what the clip leaves can be seen }
  Clip := S^.Clip.Bounds;
  { around this point the scale is measured }
  if Content <> nil then
    Center := TSkPoint.Make(Content^.CenterX, Content^.CenterY)
  else
    Center := Back.MapPoint(TSkPoint.Make(TSkRect.Make(Clip).CenterX, TSkRect.Make(Clip).CenterY));
  Capability := kSkCanAll;
  { some filters can only work with a scale, or with no matrix at all }
  if Filter <> nil then
    Capability := Filter.Capability;
  if not Mapping.DecomposeCTM(S^.Local, Capability, Center) then
    Exit(False);
  { a layer much larger than the screen would take too much memory }
  Most := SkMax(LongInt(2 * SkMax(Clip.Width, Clip.Height)), LongInt(kMinThreshold));
  if Filter <> nil then
  begin
    Bounds := InputBounds(Mapping);
    if (Bounds.Width > Most) or (Bounds.Height > Most) then
    begin
      Ideal.LayerToDevice := TSkM44.Identity;
      Ideal.DeviceToLayer := TSkM44.Identity;
      Ideal.ParamToLayer := Mapping.ParamToLayer;
      { how large it would be at the scale of the screen }
      Smaller := InputBounds(Ideal);
      Most := SkMax(SkMax(Smaller.Width, Smaller.Height), Most);
    end;
  end
  else
  begin
    { the clip and the content, whichever is smaller }
    Bounds := Mapping.DeviceRectToLayer(Clip);
    if (Content <> nil) and not Bounds.Intersect(SkFilterRoundOut(Mapping.RectToLayer(Content^))) then
      Exit(False);
    if Bounds.IsEmpty then
      Exit(False);
  end;
  { still too large: smaller and drawn larger later }
  if (Bounds.Width > Most) or (Bounds.Height > Most) then
  begin
    Smaller := TSkIRect.MakeWH(SkMin(Bounds.Width, Most), SkMin(Bounds.Height, Most));
    if not Mapping.AdjustLayerSpace(TSkM44.RectToRect(TSkRect.Make(Bounds), TSkRect.Make(Smaller))) then
      Exit(False);
    Bounds := Smaller;
  end;
  Result := True;
end;

{ all until the next Restore goes into a picture of its own }
procedure TSkCanvas.SaveLayer(BoundsHint: PSkRect; const Paint: TSkPaint; const Filter: ISkImageFilter);
var
  Bounds, Unused: TSkIRect;
  Mapping: TSkFilterMapping;
  Hint: PSkRect;
  S: PState;
begin
  Save;
  S := Top;
  { nothing would be seen of it, so none is made }
  if S^.Clip.IsEmpty then
    Exit;
  if (Filter = nil) and Paint.DrawsNothing then
  begin
    { nothing until Restore is to be seen }
    S^.Clip.SetEmpty;
    Exit;
  end;
  Hint := BoundsHint;
  { then something is drawn also where the layer has nothing }
  if (Filter = nil) and ((Paint.ColorFilter <> nil) and SkFilterAffectsTransparentBlack(Paint.ColorFilter) or
    SkBlendAffectsTransparentBlack(Paint.BlendMode)) then
    Hint := nil;
  if not FindLayer(Filter, Hint, Mapping, Bounds) then
  begin
    S^.Clip.SetEmpty;
    Exit;
  end;
  if Bounds.IsEmpty then
  begin
    { what is drawn does not matter to the filter }
    if (Filter <> nil) and FindLayer(Filter, nil, Mapping, Unused) then
      DrawFiltered(Mapping, Default(TSkFilterResult), Filter, Paint);
    S^.Clip.SetEmpty;
    Exit;
  end;
  { one empty pixel around it, so that the edges are smooth when it is drawn turned }
  if Filter <> nil then
    Bounds.Outset(1, 1);
  { this state draws on a new picture from now on }
  S^.IsLayer := True;
  S^.Paint := Paint;
  S^.Filter := Filter;
  S^.Layer.Allocate(Bounds.Width, Bounds.Height);
  S^.Clip := TSkRasterClip.Make(S^.Layer.Pixmap.Bounds.MakeOutset(-Ord(Filter <> nil), -Ord(Filter <> nil)));
  { how the pixels of the layer lie on the canvas, in both directions }
  S^.Device.ToCanvas.PreConcat(Mapping.LayerToDevice);
  S^.Device.ToCanvas.PreTranslate(Bounds.Left, Bounds.Top);
  S^.Device.FromCanvas.PostConcat(Mapping.DeviceToLayer);
  S^.Device.FromCanvas.PostTranslate(-Bounds.Left, -Bounds.Top);
  S^.Device.Pixels := S^.Layer.Pixmap;
  { drawing goes to the pixels of the layer }
  S^.Local := Mapping.ParamToLayer;
  S^.Local.PostTranslate(-Bounds.Left, -Bounds.Top);
end;

{ the filter gets the layer and makes a picture, which is then drawn }
procedure TSkCanvas.DrawFiltered(const Mapping: TSkFilterMapping; const Source: TSkFilterResult;
  const Filter: ISkImageFilter; const Paint: TSkPaint);
var
  Context: TSkFilterContext;
  Made: TSkFilterResult;
begin
  Context.Mapping := Mapping;
  { nothing outside of the clip has to be made }
  Context.Desired := Mapping.DeviceRectToLayer(Top^.Clip.Bounds);
  Context.Source := Source;
  Context.SourceNumber := 0;
  { parts that several filters share are only made once }
  Context.Cache := TSkFilterCache.Create;
  Made := Filter.FilterImage(Context);
  { the opacity and the colour filter come after the filter }
  if Paint.Color.A < 1 then
    Made := Made.ApplyColorFilter(Context.Desired, SkMakeBlendColorFilter(Paint.Color, kSkBlendDstIn));
  if Paint.ColorFilter <> nil then
    Made := Made.ApplyColorFilter(Context.Desired, Paint.ColorFilter);
  Made.Draw(Mapping, Draw, Paint.BlendMode);
  Context.Cache.Free;
end;

{ a layer that is only made less opaque }
procedure TSkCanvas.SaveLayer(BoundsHint: PSkRect; Alpha: Single);
var
  Paint: TSkPaint;
begin
  Paint.Color.A := Alpha;
  SaveLayer(BoundsHint, Paint);
end;

{ first as any layer }
procedure TSkCanvas.SaveBackdropLayer(BoundsHint: PSkRect; const Paint: TSkPaint; const Path: TSkPath;
  const Filter: ISkImageFilter);
var
  Backdrop: TBackdrop;
begin
  SaveLayer(BoundsHint, Paint);
  { nothing of it can be seen }
  if not Top^.IsLayer then
    Exit;
  Backdrop := Default(TBackdrop);
  Backdrop.Filter := Filter;
  Backdrop.Path := Path;
  Backdrop.Alpha := Paint.Color.A;
  { in whole steps, as the compositor counts }
  Top^.Paint.Color.A := Trunc(Paint.Color.A * 255) / 255;
  Top^.Backdrop := Length(FBackdrops);
  Insert(Backdrop, FBackdrops, Length(FBackdrops));
end;

{ As viz's SoftwareRenderer does it: a copy of what is behind goes through the filter without the matrix, but for
  its scale, and is then put back where it was. What is needed from outside of the copy is reflected in }
procedure TSkCanvas.DrawBackdrop(const Backdrop: TBackdrop);
var
  M, ToDevice, FromDevice: TSkMatrix;
  SX, SY: Single;
  Path: TSkPath;
  Content, Device: TSkIRect;
  Copy, Filtered, Result_: TSkBitmap;
  Mapping: TSkFilterMapping;
  Filter: ISkImageFilter;
  Canvas: TSkCanvas;
  Paint, Plain: TSkPaint;
  OnPixels: TSkDraw;
  Y: LongInt;

  { a rectangle in the other space, in whole pixels }
  function MapOut(const M: TSkMatrix; const R: TSkIRect): TSkIRect;
  begin
    Result := SkFilterRoundOut(M.MapRect(TSkRect.Make(R)));
  end;

begin
  { filters work at a scale but without turns, so the rest is put on afterwards }
  M := DeviceMatrix;
  if M.HasPerspective then
  begin
    SX := 1;
    SY := 1;
    ToDevice := M;
  end
  else if not M.DecomposeScale(SX, SY, ToDevice) then
    Exit;
  if not ToDevice.Invert(FromDevice) then
    Exit;
  { only what lies in the shape and can be seen }
  Path := Backdrop.Path.Transform(TSkMatrix.Scale(SX, SY));
  Device := MapOut(ToDevice, Path.Bounds.RoundOut);
  if not Device.Intersect(Top^.Device.Pixels.Bounds) then
    Exit;
  { the same place, but in the space of the filter }
  Content := MapOut(FromDevice, Device);
  { a copy, as this is drawn over later }
  Copy.Allocate(Device.Width, Device.Height);
  for Y := 0 to Device.Height - 1 do
    Move(Top^.Device.Pixels.Addr32(Device.Left, Device.Top + Y)^, Copy.Pixmap.Addr32(0, Y)^, Device.Width * 4);

  Filter := Backdrop.Filter;
  Mapping.LayerToDevice := TSkM44.Identity;
  Mapping.DeviceToLayer := TSkM44.Identity;
  Mapping.ParamToLayer := TSkM44.Make(TSkMatrix.Scale(SX, SY));
  { what the filter would need from beyond the edge is made up by mirroring }
  if not Content.Contains(Filter.InputLayerBounds(Mapping, Content, TSkMaybeBounds.Unbounded)) then
    Filter := SkMakeComposeFilter(Filter, SkMakeCropFilter(TSkRect.Make(Content), kSkTileMirror, nil));
  Filtered.Allocate(Content.Width, Content.Height);
  { what is there now, turned back and filtered }
  Canvas := TSkCanvas.Create(Filtered.Pixmap);
  Canvas.Translate(-Content.Left, -Content.Top);
  Canvas.Scale(SX, SY);
  Canvas.SaveLayer(nil, Paint, Filter);
  Canvas.Scale(1 / SX, 1 / SY);
  Canvas.DrawImageRect(SkMakeImage(Copy), TSkRect.MakeWH(Device.Width, Device.Height),
    TSkRect.MakeXYWH(Content.Left, Content.Top, Device.Width, Device.Height), SkDefaultFilterSampling, Paint, True);
  Canvas.Restore;
  Canvas.Free;

  { and then to where it belongs, cut to the shape }
  Result_.Allocate(Content.Width, Content.Height);
  Canvas := TSkCanvas.Create(Result_.Pixmap);
  Canvas.Save;
  Canvas.Translate(-Device.Left, -Device.Top);
  Canvas.Concat(ToDevice);
  Canvas.ClipPath(Path, True);
  { of the layer that is put down here, without smooth edges }
  Canvas.ClipRect(TSkRect.Make(Path.Bounds.RoundOut));
  Canvas.SetMatrix(TSkM44.Identity);
  if Backdrop.Alpha < 1 then
    Paint.ColorFilter := SkMakeBlendColorFilter(TSkColor4f.Create(0, 0, 0, Backdrop.Alpha), kSkBlendDstIn);
  Canvas.DrawImageRect(SkMakeImage(Filtered), TSkRect.MakeWH(Content.Width, Content.Height),
    TSkRect.MakeWH(Content.Width, Content.Height), SkDefaultFilterSampling, Paint, True);
  Canvas.Restore;
  { the mask takes away more of it }
  if Backdrop.HasMask then
  begin
    Paint.ColorFilter := nil;
    Paint.BlendMode := kSkBlendDstIn;
    Canvas.SaveLayer(nil, Paint);
    Canvas.Draw.DrawLayer(SkMakeImage(Backdrop.Mask), Backdrop.MaskX - Device.Left - SkRoundToInt(
      Top^.Device.ToCanvas.M[12]), Backdrop.MaskY - Device.Top - SkRoundToInt(Top^.Device.ToCanvas.M[13]),
      Plain);
    Canvas.Restore;
  end;
  Canvas.Free;
  { the result covers what was there }
  Paint.ColorFilter := nil;
  Paint.BlendMode := kSkBlendSrcOver;
  Paint.Shader := SkMakeImageShader(SkMakeImage(Result_), kSkTileDecal, kSkTileDecal, SkDefaultFilterSampling,
    TSkMatrix.Translate(Device.Left, Device.Top));
  OnPixels := Draw;
  OnPixels.CTM := TSkMatrix.Identity;
  OnPixels.HasNoSpace := True;
  OnPixels.DrawRect(TSkRect.Make(Device), Paint);
end;

{ only puts the parts together for the work above }
procedure TSkCanvas.DrawFilteredBackdrop(const Path: TSkPath; const Filter: ISkImageFilter; Alpha: Single;
  Mask: PSkBitmap; MaskX, MaskY: LongInt);
var
  Backdrop: TBackdrop;
begin
  Backdrop.Filter := Filter;
  Backdrop.Path := Path;
  Backdrop.Alpha := Alpha;
  Backdrop.HasMask := Mask <> nil;
  if Mask <> nil then
    Backdrop.Mask := Mask^;
  Backdrop.MaskX := MaskX;
  Backdrop.MaskY := MaskY;
  DrawBackdrop(Backdrop);
end;

{ back to the state before, and a layer is drawn into what is below it }
procedure TSkCanvas.Restore;
var
  S, Below: PState;
  Layer: TSkBitmap;
  Filter: ISkImageFilter;
  Move: TSkM44;
  Mapping: TSkFilterMapping;
begin
  { the lowest state always stays }
  if FCount = 1 then
    Exit;
  { the array keeps the state, so S can still be read }
  S := Top;
  Dec(FCount);
  Below := Top;
  SetCTM(Below^.CTM);
  if not S^.IsLayer then
    Exit;
  Layer := S^.Layer;
  Filter := S^.Filter;
  { it is freed when this procedure ends }
  S^.Layer := Default(TSkBitmap);
  S^.Filter := nil;
  S^.IsLayer := False;
  { from the pixels of the layer to those below }
  Move := TSkM44.Concat(Below^.Device.FromCanvas, S^.Device.ToCanvas);
  if S^.Backdrop >= 0 then
  begin
    DrawBackdrop(FBackdrops[S^.Backdrop]);
    SetLength(FBackdrops, S^.Backdrop);
    S^.Backdrop := -1;
  end;
  { a layer that only cuts is the mask of what is still to be drawn }
  if (Below^.Backdrop >= 0) and (S^.Paint.BlendMode = kSkBlendDstIn) then
  begin
    FBackdrops[Below^.Backdrop].HasMask := True;
    FBackdrops[Below^.Backdrop].Mask := Layer;
    FBackdrops[Below^.Backdrop].MaskX := SkRoundToInt(S^.Device.ToCanvas.M[12]);
    FBackdrops[Below^.Backdrop].MaskY := SkRoundToInt(S^.Device.ToCanvas.M[13]);
  end;
  if Filter = nil then
  begin
    { it was only moved, by whole pixels }
    Draw.DrawLayer(SkMakeImage(Layer), SkRoundToInt(Move.M[12]), SkRoundToInt(Move.M[13]), S^.Paint);
    Exit;
  end;
  { a layer with a filter needs all three spaces }
  Mapping.LayerToDevice := Move;
  Mapping.DeviceToLayer := TSkM44.Concat(S^.Device.FromCanvas, Below^.Device.ToCanvas);
  Mapping.ParamToLayer := TSkM44.Concat(S^.Device.FromCanvas, Below^.CTM);
  DrawFiltered(Mapping, TSkFilterResult.Make(Layer, 0, 0).InsetForSaveLayer, Filter, S^.Paint);
end;

{ several at once }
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

procedure TSkCanvas.SetCTM(const M: TSkM44);
var
  S: PState;
begin
  { what is drawn needs the way to the pixels, so it is kept too }
  S := Top;
  S^.CTM := M;
  S^.Local := M;
  S^.Local.PostConcat(S^.Device.FromCanvas);
end;

function TSkCanvas.DeviceMatrix: TSkMatrix;
begin
  Result := FStates[FCount - 1].Local.AsM33;
end;

{ each of these changes the matrix for all that is drawn later }
procedure TSkCanvas.Translate(DX, DY: Single);
var
  M: TSkM44;
begin
  { nothing would change }
  if (DX = 0) and (DY = 0) then
    Exit;
  M := CTM;
  M.PreTranslate(DX, DY);
  SetCTM(M);
end;

procedure TSkCanvas.Scale(SX, SY: Single);
var
  M: TSkM44;
begin
  if (SX = 1) and (SY = 1) then
    Exit;
  M := CTM;
  M.PreScale(SX, SY);
  SetCTM(M);
end;

procedure TSkCanvas.Concat(const M: TSkMatrix);
begin
  if not M.IsIdentity then
    Concat(TSkM44.Make(M));
end;

procedure TSkCanvas.Concat(const M: TSkM44);
var
  Whole: TSkM44;
begin
  Whole := CTM;
  Whole.PreConcat(M);
  SetCTM(Whole);
end;

procedure TSkCanvas.SetMatrix(const M: TSkM44);
begin
  SetCTM(M);
end;

{ the clip only ever gets smaller }
procedure TSkCanvas.ClipRect(const R: TSkRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  if R.IsFinite then
    FStates[FCount - 1].Clip.Op(R.MakeSorted, DeviceMatrix, Op, AntiAlias);
end;

procedure TSkCanvas.ClipRRect(const R: TSkRRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  { without round corners it is a rectangle }
  if R.IsRect then
    ClipRect(R.Rect, AntiAlias, Op)
  else
    FStates[FCount - 1].Clip.Op(R, DeviceMatrix, Op, AntiAlias);
end;

{ any shape }
procedure TSkCanvas.ClipPath(const Path: TSkPath; AntiAlias: Boolean; Op: TSkClipOp);
var
  R: TSkRect;
  RR: TSkRRect;
begin
  { simple shapes are faster to cut with }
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

{ True: whatever is drawn, nothing will be seen }
function TSkCanvas.IsOnLayer: Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to FCount - 1 do
    Result := Result or FStates[I].IsLayer;
end;

function TSkCanvas.IsClipEmpty: Boolean;
begin
  Result := FStates[FCount - 1].Clip.IsEmpty;
end;

function TSkCanvas.DeviceClipBounds: TSkIRect;
begin
  Result := FStates[FCount - 1].Clip.Bounds;
  if not Result.IsEmpty then
    { in the numbers of the canvas and not of the layer }
    Result := FStates[FCount - 1].Device.ToCanvas.AsM33.MapRect(TSkRect.Make(Result)).RoundOut;
end;

{ ---- drawing ----------------------------------------------------------------------- }

function TSkCanvas.Draw: TSkDraw;
var
  S: PState;
begin
  S := Top;
  { all that is needed for drawing into the topmost picture }
  Result.Dst := S^.Device.Pixels;
  Result.CTM := DeviceMatrix;
  Result.Clip := @S^.Clip;
  Result.MaskMode := kSkNoMask;
end;

{ fills all that is not cut off }
procedure TSkCanvas.DrawPaint(const Paint: TSkPaint);
begin
  Draw.DrawPaint(Paint);
end;

procedure TSkCanvas.DrawRect(const R: TSkRect; const Paint: TSkPaint);
begin
  Draw.DrawRect(R.MakeSorted, Paint);
end;

{ the simplest shape that it is }
procedure TSkCanvas.DrawRRect(const R: TSkRRect; const Paint: TSkPaint);
begin
  if R.IsRect or R.IsEmpty then
    DrawRect(R.Rect, Paint)
  else if R.IsOval then
    DrawOval(R.Rect, Paint)
  else
    Draw.DrawRRect(R, Paint);
end;

{ a ring between two round rectangles }
procedure TSkCanvas.DrawDRRect(const Outer, Inner: TSkRRect; const Paint: TSkPaint);
var
  Path: TSkPathBuilder;
begin
  { the area between two shapes, such as a border }
  if Outer.IsEmpty then
    Exit;
  if Inner.IsEmpty then
  begin
    { without a hole }
    DrawRRect(Outer, Paint);
    Exit;
  end;
  if not Outer.Rect.Contains(Inner.Rect) then
    Exit;
  Path.AddRRect(Outer);
  Path.AddRRect(Inner);
  { what lies in both is counted twice, and so not filled }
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
  { all but nothing is all }
  if Path.IsInverse and (Path.Bounds.Width <= 0) and (Path.Bounds.Height <= 0) then
    DrawPaint(Paint)
  else
    Draw.DrawPath(Path, Paint);
end;

{ a line is two points }
procedure TSkCanvas.DrawLine(const A, B: TSkPoint; const Paint: TSkPaint);
var
  P: array[0..1] of TSkPoint;
begin
  P[0] := A;
  P[1] := B;
  DrawPoints(kSkLines, @P[0], 2, Paint);
end;

{ points, lines, or one line through all of them }
procedure TSkCanvas.DrawPoints(Mode: TSkPointMode; Points: PSkPoint; Count: LongInt;
  const Paint: TSkPaint);
begin
  Draw.DrawPoints(Mode, Points, Count, Paint);
end;

{ a part of a picture, made as large as wanted }
procedure TSkCanvas.DrawImageRect(const Image: ISkImage; const Src, Dst: TSkRect;
  const Sampling: TSkSampling; const Paint: TSkPaint; IsStrict: Boolean);
begin
  if not Dst.IsEmpty and not Src.IsEmpty and Dst.IsFinite and Src.IsFinite and not Paint.DrawsNothing then
    Draw.DrawImageRect(Image, Src, Dst, Sampling, Paint, IsStrict);
end;

{ letters, each at its place }
procedure TSkCanvas.DrawGlyphs(const Font: TSkFont; Glyphs: PWord; Positions: PSkPoint;
  Count: LongInt; const Origin: TSkPoint; const Paint: TSkPaint);
begin
  if (Count > 0) and not Paint.DrawsNothing then
    SkDrawGlyphs(Draw, Font, Glyphs, Positions, Count, Origin, Paint);
end;

end.
