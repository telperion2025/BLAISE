{ blink.image - something that can be drawn into a rectangle, once or again and again: a picture, or colours that are
  made. After Chromium 150's third_party/blink/renderer/platform/graphics/image.cc, bitmap_image.cc, generated_image.cc,
  gradient_generated_image.cc and image_orientation.cc, and what graphics_context.cc has for images.
  Copyright (C) 2006, 2007, 2008, 2009 Apple Inc. and others, The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE, and licences/blink-apple.txt. What is different here:
  - It is one picture at one moment. What moves is made anew for each, see PictureTime.
  - The upright copy of a picture that lies on its side comes with it. It is not made anew each time.
  - Not here yet: a picture mixed from two, and SVG. }
unit blink.image;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, skia.blend_mode, skia.matrix, skia.shader, blink.float_rounded_rect, blink.gradient, cc.paint_image,
  cc.paint_op_buffer;

type
  { how pictures are laid side by side }
  TImageTiling = record
    { the part of the picture that is shown }
    ImageRect: TRectF;
    Scale: TVector2dF;
    { where the corner of one of them is }
    Phase: TPointF;
    Spacing: TSizeF;
  end;

  IImage = interface
    ['{0E9B2B0F-53F4-4D0E-A3B6-6F5C1D1D3C11}']
    { False: it is made as large as it is needed }
    function HasIntrinsicSize: Boolean;
    { of the upright picture }
    function Size: TSizeF;
    function IsOpaque: Boolean;
    { Src, a part of it, into Dest. IsStrict: what is next to Src does not show at the edges }
    procedure Draw(Context: TPaintRecorder; const Dest, Src: TRectF; Blend: TSkBlendMode; Quality: TFilterQuality;
      IsStrict: Boolean = True);
    procedure DrawRounded(Context: TPaintRecorder; const Dest: TFloatRoundedRect; const Src: TRectF;
      Blend: TSkBlendMode; Quality: TFilterQuality; IsStrict: Boolean = True);
    procedure DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling; Blend: TSkBlendMode;
      Quality: TFilterQuality);
  end;

  { what all kinds of pictures have in common. Those made from it say how their pixels come about }
  TImage = class(TInterfacedObject, IImage)
  protected
    { False: it cannot be done with a shader, and has to be drawn in another way }
    function ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean; virtual; abstract;
    procedure DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
      IsStrict: Boolean); virtual; abstract;
  public
    function HasIntrinsicSize: Boolean; virtual;
    function Size: TSizeF; virtual; abstract;
    { a whole number of pixels }
    function WholeSize: TSize; virtual;
    function IsOpaque: Boolean; virtual;
    procedure Draw(Context: TPaintRecorder; const Dest, Src: TRectF; Blend: TSkBlendMode; Quality: TFilterQuality;
      IsStrict: Boolean = True);
    procedure DrawRounded(Context: TPaintRecorder; const Dest: TFloatRoundedRect; const Src: TRectF;
      Blend: TSkBlendMode; Quality: TFilterQuality; IsStrict: Boolean = True);
    procedure DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling; Blend: TSkBlendMode;
      Quality: TFilterQuality); virtual; abstract;
  end;

  { made of nothing but numbers }
  TGeneratedImage = class(TImage)
  private
    FSize: TSizeF;
  protected
    procedure DrawTile(Context: TPaintRecorder; const Src: TRectF); virtual; abstract;
  public
    constructor Create(const ASize: TSizeF);
    function HasIntrinsicSize: Boolean; override;
    function Size: TSizeF; override;
    procedure DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling; Blend: TSkBlendMode;
      Quality: TFilterQuality); override;
  end;

  TGradientImage = class(TGeneratedImage)
  private
    FGradient: TGradient;
  protected
    function ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean; override;
    procedure DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
      IsStrict: Boolean); override;
    procedure DrawTile(Context: TPaintRecorder; const Src: TRectF); override;
  public
    { frees Gradient at the end }
    constructor Create(Gradient: TGradient; const ASize: TSizeF);
    destructor Destroy; override;
  end;

  { a picture of pixels }
  TBitmapImage = class(TImage)
  private
    FRaw, FUpright: TPaintImage;
    FOrientation: LongInt;
    FIsOpaque: Boolean;
  protected
    function ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean; override;
    procedure DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
      IsStrict: Boolean); override;
  public
    { they must last longer than all that is drawn with them. Orientation is 1 to 8, as EXIF has it; with 1 both are
      the same }
    constructor Create(Raw, Upright: TPaintImage; Orientation: LongInt; AIsOpaque: Boolean);
    function Size: TSizeF; override;
    function IsOpaque: Boolean; override;
    procedure DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling; Blend: TSkBlendMode;
      Quality: TFilterQuality); override;
  end;

var
  { Pictures that move are painted as they look at this time, in seconds. Whoever paints a page sets it before. As long
    as it stays 0 they stand still }
  PictureTime: Double = 0;
  { how many seconds later one of those that were painted looks different. Infinity if none does }
  PictureWait: Double = 1 / 0;

{ A picture that moves calls this while it is painted, so that the page is painted again in time. Pictures that nobody
  sees are not painted, and so cost nothing. }
procedure NotePictureWait(Seconds: Double);

{ what makes a picture of the upright size Width by Height upright }
function OrientationTransform(Orientation: LongInt; const Width, Height: Single): TSkMatrix;

implementation

uses
  skia.color, skia.rect;

procedure NotePictureWait(Seconds: Double);
begin
  if Seconds < PictureWait then
    PictureWait := Seconds;
end;

{ how a picture is put down: opaque black stands for no change of its colours }
function FlagsFor(Blend: TSkBlendMode; Quality: TFilterQuality): TPaintFlags;
begin
  Result := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
  Result.Paint.BlendMode := Blend;
  Result.Quality := Quality;
end;

{ the eight ways a camera can be held. From 5 on, width and height are swapped }
function OrientationTransform(Orientation: LongInt; const Width, Height: Single): TSkMatrix;
begin
  case Orientation of
    2: Result := TSkMatrix.MakeAll(-1, 0, Width, 0, 1, 0, 0, 0, 1);
    3: Result := TSkMatrix.MakeAll(-1, 0, Width, 0, -1, Height, 0, 0, 1);
    4: Result := TSkMatrix.MakeAll(1, 0, 0, 0, -1, Height, 0, 0, 1);
    5: Result := TSkMatrix.MakeAll(0, 1, 0, 1, 0, 0, 0, 0, 1);
    6: Result := TSkMatrix.MakeAll(0, -1, Width, 1, 0, 0, 0, 0, 1);
    7: Result := TSkMatrix.MakeAll(0, -1, Width, -1, 0, Height, 0, 0, 1);
    8: Result := TSkMatrix.MakeAll(0, 1, 0, -1, 0, Height, 0, 0, 1);
  else
    Result := TSkMatrix.Identity;
  end;
end;

{ what brings Src onto Dst; if Src is empty, everything ends in one point }
function RectToRect(const Src, Dst: TRectF): TSkMatrix;
begin
  if not TSkMatrix.RectToRect(ToSkRect(Src), ToSkRect(Dst), kSkFillScaleToFit, Result) then
    Result := TSkMatrix.Scale(0, 0);
end;

{ TImage }

function TImage.HasIntrinsicSize: Boolean;
begin
  Result := True;
end;

function TImage.WholeSize: TSize;
begin
  Result := ToFlooredSize(Size);
end;

function TImage.IsOpaque: Boolean;
begin
  Result := False;
end;

{ without round corners it is just a picture in a rectangle }
procedure TImage.Draw(Context: TPaintRecorder; const Dest, Src: TRectF; Blend: TSkBlendMode; Quality: TFilterQuality;
  IsStrict: Boolean);
begin
  DrawWithFlags(Context, FlagsFor(Blend, Quality), Dest, Src, IsStrict);
end;

{ a shader fills the round shape directly. That is smoother and faster than to cut the picture off }
procedure TImage.DrawRounded(Context: TPaintRecorder; const Dest: TFloatRoundedRect; const Src: TRectF;
  Blend: TSkBlendMode; Quality: TFilterQuality; IsStrict: Boolean);
var
  Visible: TRectF;
  Flags: TPaintFlags;
begin
  if not Dest.IsRounded then
  begin
    Draw(Context, Dest.Rect, Src, Blend, Quality, IsStrict);
    Exit;
  end;
  { the part of Src that the picture really has }
  Visible := Src;
  Visible.Intersect(TRectF.Create(TRect.Create(TPoint.Create(0, 0), WholeSize)));
  if Dest.IsEmpty or Visible.IsEmpty then
    Exit;
  Flags := FlagsFor(Blend, Quality);
  { only if all of Src is there, since a shader would repeat the edge for the rest }
  if (Visible = Src) and ApplyShader(Flags, RectToRect(Visible, Dest.Rect)) then
  begin
    Context.DrawRRect(Dest.ToSkRRect, Flags);
    Exit;
  end;
  { else the corners are cut off while the picture is drawn }
  Context.Save;
  Context.ClipRRect(Dest.ToSkRRect, True);
  DrawWithFlags(Context, FlagsFor(Blend, Quality), Dest.Rect, Src, IsStrict);
  Context.Restore;
end;

{ TGeneratedImage }

constructor TGeneratedImage.Create(const ASize: TSizeF);
begin
  inherited Create;
  FSize := ASize;
end;

function TGeneratedImage.HasIntrinsicSize: Boolean;
begin
  Result := False;
end;

function TGeneratedImage.Size: TSizeF;
begin
  Result := FSize;
end;

{ records one tile and lets Skia repeat it }
procedure TGeneratedImage.DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling;
  Blend: TSkBlendMode; Quality: TFilterQuality);
var
  Tile: TRectF;
  Pattern: TSkMatrix;
  Recorder: TPaintRecorder;
  Flags: TPaintFlags;
begin
  { the space between two tiles belongs to the tile }
  Tile := Tiling.ImageRect;
  Tile.Width := Tile.Width + Tiling.Spacing.Width;
  Tile.Height := Tile.Height + Tiling.Spacing.Height;
  { first moved to its place, then made as large as it should be }
  Pattern := TSkMatrix.Translate(Tiling.Phase.X, Tiling.Phase.Y);
  Pattern.PreScale(Tiling.Scale.X, Tiling.Scale.Y);
  Pattern.PreTranslate(Tile.X, Tile.Y);
  Flags := FlagsFor(Blend, Quality);
  Recorder := TPaintRecorder.Create;
  try
    { the tile is kept as steps and not as pixels, so it is sharp in any size }
    DrawTile(Recorder, Tiling.ImageRect);
    Flags.Shader := MakeRecordPaintShader(Recorder.Finish, ToSkRect(Tile), kSkTileRepeat, kSkTileRepeat, Pattern);
  finally
    Recorder.Free;
  end;
  Context.DrawRect(ToSkRect(Dest), Flags);
end;

{ TGradientImage }

constructor TGradientImage.Create(Gradient: TGradient; const ASize: TSizeF);
begin
  inherited Create(ASize);
  FGradient := Gradient;
end;

destructor TGradientImage.Destroy;
begin
  FGradient.Free;
  inherited Destroy;
end;

{ colours that go over into each other would show bands without dithering }
function TGradientImage.ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean;
begin
  Flags.Shader := MakePaintShader(FGradient.CreateShader(Local));
  Flags.Paint.Dither := True;
  Result := True;
end;

{ draws only what is within its own size, but at the place that all of Src would have }
procedure TGradientImage.DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
  IsStrict: Boolean);
var
  Visible: TRectF;
  M: TSkMatrix;
  Own: TPaintFlags;
begin
  Visible := Src;
  Visible.Intersect(TRectF.Create(TPointF.Create(0, 0), FSize));
  if Visible.IsEmpty then
    Exit;
  M := RectToRect(Src, Dest);
  { the caller's flags stay as they were }
  Own := Flags;
  ApplyShader(Own, M);
  Context.DrawRect(M.MapRect(ToSkRect(Visible)), Own);
end;

procedure TGradientImage.DrawTile(Context: TPaintRecorder; const Src: TRectF);
var
  Flags: TPaintFlags;
begin
  Flags := FlagsFor(kSkBlendSrcOver, kFilterNone);
  ApplyShader(Flags, TSkMatrix.Identity);
  Context.DrawRect(ToSkRect(Src), Flags);
end;

{ TBitmapImage }

constructor TBitmapImage.Create(Raw, Upright: TPaintImage; Orientation: LongInt; AIsOpaque: Boolean);
begin
  inherited Create;
  FRaw := Raw;
  FUpright := Upright;
  FOrientation := Orientation;
  FIsOpaque := AIsOpaque;
end;

{ as it looks when it is upright, so a turned one has its sides swapped }
function TBitmapImage.Size: TSizeF;
begin
  if FOrientation >= 5 then
    Result := TSizeF.Create(FRaw.Height, FRaw.Width)
  else
    Result := TSizeF.Create(FRaw.Width, FRaw.Height);
end;

function TBitmapImage.IsOpaque: Boolean;
begin
  Result := FIsOpaque;
end;

{ only for pictures that lie as they should: a shader would not turn them }
function TBitmapImage.ApplyShader(var Flags: TPaintFlags; const Local: TSkMatrix): Boolean;
begin
  Result := FOrientation <= 1;
  if Result then
    Flags.Shader := MakeImagePaintShader(FRaw, kSkTileClamp, kSkTileClamp, Local);
end;

procedure TBitmapImage.DrawWithFlags(Context: TPaintRecorder; const Flags: TPaintFlags; const Dest, Src: TRectF;
  IsStrict: Boolean);
var
  From, Into: TRectF;
  Inverse: TSkMatrix;
begin
  From := Src;
  { Src is of the upright picture }
  if (FOrientation > 1) and OrientationTransform(FOrientation, Size.Width, Size.Height).Invert(Inverse) then
    From := ToRectF(Inverse.MapRect(ToSkRect(From)));
  From.Intersect(TRectF.Create(0, 0, FRaw.Width, FRaw.Height));
  if From.IsEmpty or Dest.IsEmpty then
    Exit;
  if FOrientation <= 1 then
  begin
    Context.DrawImageRect(FRaw, ToSkRect(From), ToSkRect(Dest), Flags, IsStrict);
    Exit;
  end;
  { turns the canvas and not the pixels }
  Context.Save;
  Context.Translate(Dest.X, Dest.Y);
  Into := TRectF.Create(0, 0, Dest.Width, Dest.Height);
  Context.Concat(OrientationTransform(FOrientation, Into.Width, Into.Height));
  { the canvas is turned by a quarter, so the sides are swapped back }
  if FOrientation >= 5 then
    Into.Size := Into.Size.Transposed;
  Context.DrawImageRect(FRaw, ToSkRect(From), ToSkRect(Into), Flags, IsStrict);
  Context.Restore;
end;

{ fills Dest with many copies side by side }
procedure TBitmapImage.DrawTiled(Context: TPaintRecorder; const Dest: TRectF; const Tiling: TImageTiling;
  Blend: TSkBlendMode; Quality: TFilterQuality);
var
  Subset: TRect;
  Tile: TRectF;
  Local: TSkMatrix;
  ModeX, ModeY: TSkTileMode;
  Flags, ImageFlags: TPaintFlags;
  Recorder: TPaintRecorder;

  { if a single copy fills it all, nothing need be repeated, and its edges do not mix with the other side }
  function ModeFor(FromX, ToX, Least, Most: Single): TSkTileMode;
  begin
    if (FromX >= Least) and (ToX <= Most) then
      Result := kSkTileClamp
    else
      Result := kSkTileRepeat;
  end;

begin
  if Dest.IsEmpty then
    Exit;
  { whole pixels of the picture; what is outside of it does not count }
  Subset := ToEnclosingRect(Tiling.ImageRect);
  Subset.Intersect(TRect.Create(0, 0, FUpright.Width, FUpright.Height));
  if Subset.IsEmpty then
    Exit;
  { where the first tile is on the page, with the space after it }
  Tile := TRectF.Create(Subset);
  Tile.Scale(Tiling.Scale.X, Tiling.Scale.Y);
  Tile.Offset(Tiling.Phase);
  Tile.Width := Tile.Width + Tiling.Spacing.Width;
  Tile.Height := Tile.Height + Tiling.Spacing.Height;
  Local := TSkMatrix.Translate(Tile.X, Tile.Y);
  Local.PreScale(Tiling.Scale.X, Tiling.Scale.Y);
  ModeX := ModeFor(Dest.X, Dest.Right, Tile.X, Tile.Right);
  ModeY := ModeFor(Dest.Y, Dest.Bottom, Tile.Y, Tile.Bottom);
  Flags := FlagsFor(Blend, Quality);
  { a whole picture without space between them can be used directly }
  if Tiling.Spacing.IsZero and (Subset = TRect.Create(0, 0, FUpright.Width, FUpright.Height)) then
    Flags.Shader := MakeImagePaintShader(FUpright, ModeX, ModeY, Local)
  else
  begin
    { else one tile is recorded with its space, and that is repeated }
    Recorder := TPaintRecorder.Create;
    try
      ImageFlags := FlagsFor(kSkBlendSrcOver, Quality);
      Recorder.DrawImageRect(FUpright, ToSkRect(Subset), TSkRect.MakeWH(Subset.Width, Subset.Height), ImageFlags);
      Flags.Shader := MakeRecordPaintShader(Recorder.Finish,
        { the space is given in the page's pixels, but here in those of the picture }
        TSkRect.MakeWH(Subset.Width + Single(Tiling.Spacing.Width / Tiling.Scale.X),
        Subset.Height + Single(Tiling.Spacing.Height / Tiling.Scale.Y)), ModeX, ModeY, Local);
    finally
      Recorder.Free;
    end;
  end;
  Context.DrawRect(ToSkRect(Dest), Flags);
end;

end.
