{ blink.graphics_context - the simple shapes that boxes are drawn with. After Chromium 150's
  third_party/blink/renderer/platform/graphics/graphics_context.h and graphics_context.cc. Copyright 2003 Apple
  Computer, Inc., 2008-2009 Torch Mobile, Inc. and 2013 Google Inc. Pascal version copyright (c) 2026 Andrew Christison.
  Licence: see licences/blink-apple.txt.

  What is different here:
  - It has no state of its own, such as a colour for all that follows: what a shape needs is given with it. So it is
    no class, but more methods for the one that writes the list of what is drawn.
  - No printing, no dark mode, and no links for PDF. }
unit blink.graphics_context;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.blend_mode, skia.color, skia.color_filter, skia.path, skia.paint, blink.color,
  blink.float_rounded_rect, cc.paint_op_buffer;

type
  { adds the shapes of boxes to the recorder that keeps what is drawn }
  TGraphicsContext = class helper for TPaintRecorder
    { what is not Alpha, Blend and so on goes on a layer first. EndLayer puts it down }
    procedure BeginLayer(Alpha: Single); overload;
    procedure BeginLayer(Blend: TSkBlendMode); overload;
    procedure BeginLayer(const Filter: ISkColorFilter; Blend: TSkBlendMode); overload;
    procedure EndLayer;

    procedure FillRect(const R: TRect; const Color: TColor; Blend: TSkBlendMode = kSkBlendSrcOver); overload;
    procedure FillRect(const R: TRectF; const Color: TColor; Blend: TSkBlendMode = kSkBlendSrcOver); overload;
    { with a shadow, or only that }
    procedure FillRect(const R: TRectF; const Color: TColor; const Looper: TDrawLooper); overload;
    procedure FillRoundedRect(const R: TFloatRoundedRect; const Color: TColor); overload;
    procedure FillRoundedRect(const R: TFloatRoundedRect; const Color: TColor; const Looper: TDrawLooper); overload;
    { what is in Outer but not in Inner }
    procedure FillDRRect(const Outer, Inner: TFloatRoundedRect; const Color: TColor);
    procedure FillRectWithRoundedHole(const R: TRectF; const Hole: TFloatRoundedRect; const Color: TColor;
      const Looper: TDrawLooper);
    procedure FillPath(const Path: TSkPath; const Color: TColor);
    procedure StrokeRect(const R: TRectF; const Color: TColor; Width: Single);

    { without smooth edges, unless they are round }
    procedure Clip(const R: TRect); overload;
    procedure Clip(const R: TRectF); overload;
    procedure ClipOut(const R: TRectF);
    procedure ClipRounded(const R: TFloatRoundedRect);
    procedure ClipOutRounded(const R: TFloatRoundedRect);
  end;

function MakeStrokeFlags(const Color: TColor; Width: Single): TPaintFlags;
{ only the shadow. It is moved and gets larger with the matrix, and does not get weaker with the colour }
function MakeShadowLooper(X, Y, BlurSigma: Single; const Color: TColor): TDrawLooper;
{ of what CSS and SVG call the radius of a blur }
function BlurRadiusToSigma(Radius: Single): Single; inline;

implementation

uses skia.aaclip, skia.rect, skia.rrect;

function BlurRadiusToSigma(Radius: Single): Single;
begin
  Result := Radius * 0.5;
end;

function MakeStrokeFlags(const Color: TColor; Width: Single): TPaintFlags;
begin
  Result := TPaintFlags.Make(Color.ToSkColor4f, True);
  Result.Paint.Style := kSkStroke;
  Result.Paint.StrokeWidth := Width;
end;

{ a list with one entry: the shadow alone, without what throws it }
function MakeShadowLooper(X, Y, BlurSigma: Single; const Color: TColor): TDrawLooper;
begin
  Result := nil;
  SetLength(Result, 1);
  Result[0].Offset.X := X;
  Result[0].Offset.Y := Y;
  Result[0].BlurSigma := BlurSigma;
  Result[0].Color := Color.ToSkColor4f;
  Result[0].IsUnmodified := False;
  Result[0].IsPostTransform := False;
  Result[0].OverridesAlpha := True;
end;

{ all until EndLayer is drawn first, and then put down as a whole with Alpha }
procedure TGraphicsContext.BeginLayer(Alpha: Single);
begin
  SaveLayerAlpha(nil, Alpha);
end;

procedure TGraphicsContext.BeginLayer(Blend: TSkBlendMode);
var
  Flags: TPaintFlags;
begin
  Flags.Paint.BlendMode := Blend;
  SaveLayer(nil, Flags);
end;

procedure TGraphicsContext.BeginLayer(const Filter: ISkColorFilter; Blend: TSkBlendMode);
var
  Flags: TPaintFlags;
begin
  Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1));
  Flags.Paint.ColorFilter := Filter;
  Flags.Paint.BlendMode := Blend;
  SaveLayer(nil, Flags);
end;

procedure TGraphicsContext.EndLayer;
begin
  Restore;
end;

procedure TGraphicsContext.FillRect(const R: TRect; const Color: TColor; Blend: TSkBlendMode);
begin
  FillRect(TRectF.Create(R), Color, Blend);
end;

procedure TGraphicsContext.FillRect(const R: TRectF; const Color: TColor; Blend: TSkBlendMode);
var
  Flags: TPaintFlags;
begin
  Flags := TPaintFlags.Make(Color.ToSkColor4f, True);
  Flags.Paint.BlendMode := Blend;
  DrawRect(ToSkRect(R), Flags);
end;

{ Looper says which shadows there are }
procedure TGraphicsContext.FillRect(const R: TRectF; const Color: TColor; const Looper: TDrawLooper);
var
  Flags: TPaintFlags;
begin
  Flags := TPaintFlags.Make(Color.ToSkColor4f, True);
  Flags.Looper := Looper;
  DrawRect(ToSkRect(R), Flags);
end;

procedure TGraphicsContext.FillRoundedRect(const R: TFloatRoundedRect; const Color: TColor);
begin
  FillRoundedRect(R, Color, nil);
end;

procedure TGraphicsContext.FillRoundedRect(const R: TFloatRoundedRect; const Color: TColor;
  const Looper: TDrawLooper);
var
  Flags: TPaintFlags;
begin
  { corners that are too large for their box are drawn as if there were none }
  if not R.IsRounded or not R.IsRenderable then
  begin
    FillRect(R.Rect, Color, Looper);
    Exit;
  end;
  Flags := TPaintFlags.Make(Color.ToSkColor4f, True);
  Flags.Looper := Looper;
  DrawRRect(R.ToSkRRect, Flags);
end;

{ for lengths in pixels, so a small difference cannot be seen }
function NearlyEqual(A, B: Single): Boolean;
const
  kThreshold = 1.0 / (1 shl 12);
begin
  Result := SkNearlyEqual(A, B, kThreshold);
end;

{ is it as wide all round, so that it can be a line? }
function IsSimpleDRRect(const Outer, Inner: TFloatRoundedRect): Boolean;
var
  X, Y, Ratio: Single;

  { the radius inside must be smaller by just the width of the line }
  function IsSimpleCorner(const O, I: TSizeF): Boolean;
  begin
    if O.IsZero and I.IsZero then
      Exit(True);
    Result := NearlyEqual(O.Width, O.Height) and NearlyEqual(I.Width, I.Height) and
      NearlyEqual(O.Width, Single(I.Width + X));
  end;

begin
  X := Inner.Rect.X - Outer.Rect.X;
  Y := Inner.Rect.Y - Outer.Rect.Y;
  { without an edge at the top there is nothing to divide by }
  if Y = 0 then
    Exit(False);
  Ratio := X / Y;
  Result := NearlyEqual(Ratio, 1) and NearlyEqual(X, Single(Outer.Rect.Right - Inner.Rect.Right)) and
    NearlyEqual(Y, Single(Outer.Rect.Bottom - Inner.Rect.Bottom)) and
    IsSimpleCorner(Outer.Radii.TopLeft, Inner.Radii.TopLeft) and
    IsSimpleCorner(Outer.Radii.TopRight, Inner.Radii.TopRight) and
    IsSimpleCorner(Outer.Radii.BottomRight, Inner.Radii.BottomRight) and
    IsSimpleCorner(Outer.Radii.BottomLeft, Inner.Radii.BottomLeft);
end;

{ draws a ring. One line around the middle of it is faster than two shapes, if both look the same }
procedure TGraphicsContext.FillDRRect(const Outer, Inner: TFloatRoundedRect; const Color: TColor);
var
  Width: Single;
  RR: TSkRRect;
begin
  if not IsSimpleDRRect(Outer, Inner) then
  begin
    DrawDRRect(Outer.ToSkRRect, Inner.ToSkRRect, TPaintFlags.Make(Color.ToSkColor4f, True));
    Exit;
  end;
  Width := Inner.Rect.X - Outer.Rect.X;
  RR := Outer.ToSkRRect;
  { the middle of the line is half its width inside }
  RR.Inset(Width / 2, Width / 2);
  DrawRRect(RR, MakeStrokeFlags(Color, Width));
end;

{ the shadow that falls into a box: all around it is filled, with a hole in the middle }
procedure TGraphicsContext.FillRectWithRoundedHole(const R: TRectF; const Hole: TFloatRoundedRect;
  const Color: TColor; const Looper: TDrawLooper);
var
  Flags: TPaintFlags;
begin
  Flags := TPaintFlags.Make(Color.ToSkColor4f, True);
  Flags.Looper := Looper;
  DrawDRRect(TSkRRect.MakeRect(ToSkRect(R)), Hole.ToSkRRect, Flags);
end;

procedure TGraphicsContext.FillPath(const Path: TSkPath; const Color: TColor);
begin
  if not Path.IsEmpty then
    DrawPath(Path, TPaintFlags.Make(Color.ToSkColor4f, True));
end;

{ draws only the outline }
procedure TGraphicsContext.StrokeRect(const R: TRectF; const Color: TColor; Width: Single);
var
  Flags: TPaintFlags;
  S: TSkRect;
  B: TSkPathBuilder;
begin
  Flags := MakeStrokeFlags(Color, Width);
  S := ToSkRect(R);
  if (S.Width > 0) and (S.Height > 0) then
    DrawRect(S, Flags)
  { without width or height it is a line, which DrawRect would leave out }
  else if (S.Width > 0) or (S.Height > 0) then
  begin
    B.MoveTo(S.Left, S.Top);
    B.LineTo(S.Right, S.Bottom);
    B.Close;
    DrawPath(B.Detach, Flags);
  end;
end;

procedure TGraphicsContext.Clip(const R: TRect);
begin
  ClipRect(ToSkRect(R));
end;

procedure TGraphicsContext.Clip(const R: TRectF);
begin
  ClipRect(ToSkRect(R));
end;

{ keeps what is outside of R }
procedure TGraphicsContext.ClipOut(const R: TRectF);
begin
  ClipRect(ToSkRect(R), False, kSkClipDifference);
end;

procedure TGraphicsContext.ClipRounded(const R: TFloatRoundedRect);
begin
  if R.IsRounded then
    ClipRRect(R.ToSkRRect, True)
  else
    ClipRect(ToSkRect(R.Rect), True);
end;

procedure TGraphicsContext.ClipOutRounded(const R: TFloatRoundedRect);
begin
  if R.IsRounded then
    ClipRRect(R.ToSkRRect, True, kSkClipDifference)
  else
    ClipRect(ToSkRect(R.Rect), True, kSkClipDifference);
end;

end.
