{ content.page_compositor - makes one picture of a page and of the frames in it that other processes have drawn. In
  place of Chromium 150's components/viz/service/display/surface_aggregator.*. Copyright 2014 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A process never gets to see what another one has drawn: otherwise a page could read what is in a frame of somebody
  else. So it leaves a hole there, and says how the picture in it is turned, moved and cut off. What lies below the hole
  comes separately, and its own picture has only what lies above. Here the three are laid on each other again.

  A hole is a wish of a process like any other, and is checked when it is read. The worst that it can do is to put the
  picture of a frame at a wrong place within its own page. }
unit content.page_compositor;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, skia.matrix, skia.pixmap, blink.layer_drawing, content.page_channel;

type
  TPartPicture = class;
  { the picture of a frame, or nil if there is none yet }
  TFindPicture = function(Id: Int64): TPartPicture of object;

  { what a process has drawn of one of its pages }
  TPartPicture = class
  private
    FBelow, FAll: TSkBitmap;
    FHasAll: Boolean;
  public
    { where the corner of it is in the page, in pixels: of a page within another one only what can be seen is drawn }
    X, Y: LongInt;
    { how many pixels of it are one of a style sheet }
    Ratio: Double;
    Holes: TPictureHoles;
    { Copies it out of the memory of the process, as that will draw the next one there. Size: how large that memory is.
      False if something does not fit }
    function Take(M: TMessageReader; Shared: PByte; Size: PtrUInt; AWidth, AHeight: LongInt): Boolean;
    { it has to be laid together anew }
    procedure Invalidate;
    { the picture with all that is in its holes }
    function All(Find: TFindPicture): TSkPixmap;
    function HoleOf(Id: Int64): LongInt;
    { From a place in the page to one in the frame, both in pixels of a style sheet. False: the frame is not seen }
    function ToFrame(Id: Int64; var AX, AY: Double): Boolean;
    { a rectangle of the frame, and where it is in the page }
    function FromFrame(Id: Int64; const Area: TRectF): TRectF;
    { which part of the frame can be seen at most, in its own pixels of a style sheet }
    function SeenOf(Id: Int64): TRectF;
  end;

{ how holes are written by the process. At_: where in the shared memory there is room for what lies below them }
procedure WriteHoles(M: TMessageWriter; const Holes: TPictureHoles; Shared: PByte; At_, Size: PtrUInt);

const
  kMostHoles = 1000;

implementation

uses
  Math, skia.blend_mode, skia.canvas, skia.image, skia.paint, skia.rect;

procedure WriteHoles(M: TMessageWriter; const Holes: TPictureHoles; Shared: PByte; At_, Size: PtrUInt);
var
  I, J, Count, Row: LongInt;
  Bytes: PtrUInt;
begin
  Count := Min(Length(Holes), kMostHoles);
  M.Int(Count);
  for I := 0 to Count - 1 do
  begin
    M.Int(Holes[I].Id);
    for J := 0 to 8 do M.Real(Holes[I].Matrix[J]);
    M.Real(Holes[I].Width);
    M.Real(Holes[I].Height);
    M.Real(Holes[I].Opacity);
    M.Int(Holes[I].Area.X);
    M.Int(Holes[I].Area.Y);
    M.Int(Holes[I].Area.Width);
    M.Int(Holes[I].Area.Height);
    { If there is no room for it, the frame stands on nothing }
    Bytes := PtrUInt(Holes[I].Area.Width) * PtrUInt(Holes[I].Area.Height) * 4;
    if (Bytes = 0) or (At_ + Bytes > Size) then
    begin
      M.Int(-1);
      Continue;
    end;
    M.Int(At_);
    for Row := 0 to Holes[I].Area.Height - 1 do
    begin
      Move(Holes[I].Behind.Pixmap.Addr32(0, Row)^, Shared[At_], Holes[I].Area.Width * 4);
      Inc(At_, PtrUInt(Holes[I].Area.Width) * 4);
    end;
  end;
end;

function TPartPicture.Take(M: TMessageReader; Shared: PByte; Size: PtrUInt; AWidth, AHeight: LongInt): Boolean;
var
  I, J, Row, W, H: LongInt;
  A: array[0..8] of Single;
  At_: Int64;

  { a number that can be calculated with later on }
  function Real(Most: Double): Single;
  begin
    Result := EnsureRange(M.Real, -Most, Most);
  end;

begin
  Invalidate;
  Holes := nil;
  Result := False;
  if (AWidth < 0) or (AHeight < 0) or (Int64(AWidth) * AHeight * 4 > Int64(Size)) then Exit;
  FBelow.Allocate(AWidth, AHeight);
  for Row := 0 to AHeight - 1 do
    Move(Shared[PtrUInt(Row) * PtrUInt(AWidth) * 4], FBelow.Pixmap.Addr32(0, Row)^, AWidth * 4);
  SetLength(Holes, M.Number(kMostHoles));
  for I := 0 to High(Holes) do
  begin
    Holes[I].Id := M.Int;
    for J := 0 to 8 do A[J] := Real(1E7);
    Holes[I].Matrix := TSkMatrix.MakeAll(A[0], A[1], A[2], A[3], A[4], A[5], A[6], A[7], A[8]);
    Holes[I].Width := Real(1E6);
    Holes[I].Height := Real(1E6);
    Holes[I].Opacity := EnsureRange(M.Real, 0, 1);
    W := M.Small;
    H := M.Small;
    Holes[I].Area.X := W;
    Holes[I].Area.Y := H;
    W := M.Number(100000);
    H := M.Number(100000);
    Holes[I].Area.Width := W;
    Holes[I].Area.Height := H;
    At_ := M.Int;
    if M.IsBad then Exit;
    { within the picture, as Blink has it }
    if (W > 0) and (H > 0) and ((Holes[I].Area.X < 0) or (Holes[I].Area.Y < 0) or
      (Int64(Holes[I].Area.X) + W > AWidth) or (Int64(Holes[I].Area.Y) + H > AHeight)) then Exit;
    if (At_ < 0) or (W = 0) or (H = 0) then Continue;
    if At_ + Int64(W) * H * 4 > Int64(Size) then Exit;
    Holes[I].Behind.Allocate(W, H);
    for Row := 0 to H - 1 do
      Move(Shared[At_ + Int64(Row) * W * 4], Holes[I].Behind.Pixmap.Addr32(0, Row)^, W * 4);
  end;
  Result := not M.IsBad;
end;

procedure TPartPicture.Invalidate;
begin
  FHasAll := False;
end;

{ Hole by hole: what is below, the frame, and at last the picture of the page itself. Holes can lie above each other,
  for example if two frames do; then what is below the upper one leaves the lower one free. }
function TPartPicture.All(Find: TFindPicture): TSkPixmap;
var
  Canvas: TSkCanvas;
  Paint: TSkPaint;
  Hole: TPictureHole;
  Inner: TPartPicture;
  Pixels: TSkPixmap;
  Rest: TSkBitmap;

  procedure Put(const Source: TSkPixmap; AtX, AtY: Single; const Sampling: TSkSampling);
  var
    Copy_: TSkBitmap;
  begin
    if (Source.Width <= 0) or (Source.Height <= 0) then Exit;
    Copy_.Pixmap := Source;
    Canvas.DrawImageRect(SkMakeImage(Copy_), TSkRect.MakeWH(Source.Width, Source.Height),
      TSkRect.MakeXYWH(AtX, AtY, Source.Width, Source.Height), Sampling, Paint, False);
  end;

begin
  if Holes = nil then Exit(FBelow.Pixmap);
  if FHasAll then Exit(FAll.Pixmap);
  FHasAll := True;
  Rest.Allocate(FBelow.Pixmap.Width, FBelow.Pixmap.Height);
  FAll := Rest;
  Canvas := TSkCanvas.Create(FAll.Pixmap);
  Paint.SetColor($FF000000);
  Paint.BlendMode := kSkBlendSrcOver;
  for Hole in Holes do
  begin
    if (Hole.Area.Width <= 0) or (Hole.Area.Height <= 0) then Continue;
    Put(Hole.Behind.Pixmap, Hole.Area.X, Hole.Area.Y, TSkSampling.Make(kSkFilterNearest));
    Inner := Find(Hole.Id);
    if (Inner = nil) or (Inner = Self) then Continue;
    Pixels := Inner.All(Find);
    Canvas.Save;
    Canvas.ClipRect(TSkRect.MakeXYWH(Hole.Area.X, Hole.Area.Y, Hole.Area.Width, Hole.Area.Height));
    Canvas.Concat(Hole.Matrix);
    Canvas.ClipRect(TSkRect.MakeWH(Hole.Width, Hole.Height), True);
    Canvas.Concat(TSkMatrix.Scale(1 / Inner.Ratio, 1 / Inner.Ratio));
    Paint.SetColor(LongWord(Round(Hole.Opacity * 255)) shl 24);
    Put(Pixels, Inner.X, Inner.Y, TSkSampling.Make(kSkFilterLinear));
    Paint.SetColor($FF000000);
    Canvas.Restore;
  end;
  Put(FBelow.Pixmap, 0, 0, TSkSampling.Make(kSkFilterNearest));
  Canvas.Free;
  Result := FAll.Pixmap;
end;

function TPartPicture.HoleOf(Id: Int64): LongInt;
begin
  Result := High(Holes);
  while (Result >= 0) and (Holes[Result].Id <> Id) do Dec(Result);
end;

function TPartPicture.ToFrame(Id: Int64; var AX, AY: Double): Boolean;
var
  Index: LongInt;
  Back: TSkMatrix;
  P: TSkPoint;
begin
  Index := HoleOf(Id);
  Result := (Index >= 0) and Holes[Index].Matrix.Invert(Back);
  if not Result then Exit;
  P := Back.MapPoint(AX * Ratio - X, AY * Ratio - Y);
  AX := P.X;
  AY := P.Y;
end;

function TPartPicture.FromFrame(Id: Int64; const Area: TRectF): TRectF;
var
  Index: LongInt;
  R: TSkRect;
begin
  Index := HoleOf(Id);
  if Index < 0 then Exit(TRectF.Create(0, 0, 0, 0));
  R := Holes[Index].Matrix.MapRect(TSkRect.MakeXYWH(Area.X, Area.Y, Area.Width, Area.Height));
  Result := TRectF.Create((R.Left + X) / Ratio, (R.Top + Y) / Ratio, (R.Right - R.Left) / Ratio,
    (R.Bottom - R.Top) / Ratio);
end;

function TPartPicture.SeenOf(Id: Int64): TRectF;
var
  Index: LongInt;
  Back: TSkMatrix;
  R: TSkRect;
begin
  Result := TRectF.Create(0, 0, 0, 0);
  Index := HoleOf(Id);
  if (Index < 0) or (Holes[Index].Area.Width <= 0) or (Holes[Index].Area.Height <= 0) or
    not Holes[Index].Matrix.Invert(Back) then Exit;
  with Holes[Index].Area do R := Back.MapRect(TSkRect.MakeXYWH(X, Y, Width, Height));
  Result := TRectF.Create(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  Result.Intersect(TRectF.Create(0, 0, Holes[Index].Width, Holes[Index].Height));
end;

end.
