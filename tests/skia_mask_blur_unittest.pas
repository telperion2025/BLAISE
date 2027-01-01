{ skia_mask_blur_unittest - the pictures of 500 random shapes, sizes, positions and sigmas are the
  same byte by byte with the store of blurred masks and without it, in one thread and with four
  threads through ForAll, all of them drawing the same shapes at the same time. Shapes are drawn
  again moved by whole pixels and by a part of a pixel, through matrices that make them larger,
  and a few are large with sigmas up to 128, so that the store reaches its limit of bytes.
  Written for this port. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit skia_mask_blur_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, base.threading.worker_pool, skia.rect, skia.matrix, skia.rrect, skia.path,
  skia.raster_clip, skia.pixmap, skia.blitter, skia.a8_blitter, skia.mask_blur;

const
  { how many shapes are drawn, and into how many pictures }
  kShapes = 500;
  kPieces = 4;
  { each piece draws into a picture of its own, as the tiles of a page do }
  kWidth = 512;
  kHeight = 512;
  { the store may keep at most this many masks and bytes }
  kMaxMasks = 32;
  kMaxBytes = 4 * 1024 * 1024;
  { how many different shapes there are; each is drawn four times }
  kUnique = kShapes div 4;

type
  { what is drawn: round corners, one rectangle, one with a hole, or a shape of another form }
  TShapeKind = (kRound, kRect, kHole, kOther);

  TShape = record
    Kind: TShapeKind;
    { in pixels of the page, before the matrix }
    Rect: TSkRect;
    { for kRound }
    Radii: TSkRadii;
    { for kHole }
    Hole: TSkRect;
    Sigma: Single;
    { the matrix makes the shape larger, so that the sigma of the device differs, and moves it }
    Scale: Single;
    MoveX, MoveY: Single;
  end;

  TShapes = array[0..kShapes - 1] of TShape;

  { one run over all the shapes: the picture that a piece draws in, which begins empty for every shape, as many
    shapes on top of each other would hide what is wrong in one of them, and a sum over the bytes of each }
  TRun = record
    Pictures: array[0..kPieces - 1] of TSkBitmap;
    Sums: array[0..kPieces - 1, 0..kShapes - 1] of QWord;
  end;

var
  Shapes: TShapes;
  State: LongWord;

{ the same random numbers every time }
function NextRandom: LongWord;
begin
  State := LongWord(QWord(State) * 1103515245 + 12345);
  Result := State;
end;

{ a number from 0 to Limit, in eighths, so that the positions have fractions }
function RandomFraction(Limit: LongInt): Single;
begin
  Result := Single(LongInt(NextRandom mod (LongWord(Limit) * 8 + 1))) / Single(8);
end;

{ 125 different shapes, each drawn four times: as it is, moved by whole pixels, moved by a part
  of a pixel, and once more as it is. There are more different shapes than the store holds. The
  last few are large rectangles with sigmas up to 128, so that the store reaches its limit of
  bytes }
procedure MakeShapes;
const
  { a large sigma needs a large rectangle, or the nine pieces do not fit }
  LargeSigma: array[0..5] of Single = (64.0, 80.0, 96.0, 112.0, 128.0, 64.0);
  LargeSize: array[0..5] of Single = (500.0, 600.0, 700.0, 800.0, 900.0, 500.0);
var
  I, J: LongInt;
  Corner: TSkRRectCorner;
  Base: TShape;
begin
  State := 12345;
  for I := 0 to kUnique - 1 do
  begin
    Base := Default(TShape);
    Base.Scale := 1 + Single(NextRandom mod 3) * Single(0.5);
    if I >= kUnique - 6 then
    begin
      Base.Kind := kRect;
      Base.Scale := 1;
      J := I - (kUnique - 6);
      Base.Sigma := LargeSigma[J];
      Base.Rect := TSkRect.MakeXYWH(RandomFraction(60), RandomFraction(60),
        LargeSize[J], LargeSize[J]);
    end
    else
    begin
      { all four kinds come up }
      Base.Kind := TShapeKind(I mod 4);
      Base.Rect := TSkRect.MakeXYWH(RandomFraction(300), RandomFraction(300),
        RandomFraction(120) + 80, RandomFraction(120) + 80);
      Base.Sigma := RandomFraction(5) + 1;
      case Base.Kind of
        kRound:
          for Corner := kSkUpperLeft to kSkLowerLeft do
            Base.Radii[Corner].SetXY(RandomFraction(16), RandomFraction(16));
        kHole:
          { a hole that leaves a fifth of the size on every side }
          Base.Hole := TSkRect.MakeLTRB(Base.Rect.Left + Base.Rect.Width * Single(0.2),
            Base.Rect.Top + Base.Rect.Height * Single(0.2),
            Base.Rect.Right - Base.Rect.Width * Single(0.2),
            Base.Rect.Bottom - Base.Rect.Height * Single(0.2));
      end;
    end;
    for J := 0 to 3 do
    begin
      Shapes[4 * I + J] := Base;
      case J of
        1:
          begin
            { moved by whole pixels }
            Shapes[4 * I + J].MoveX := 7;
            Shapes[4 * I + J].MoveY := 5;
          end;
        2:
          begin
            { moved by a part of a pixel }
            Shapes[4 * I + J].MoveX := Single(3) / Single(8);
            Shapes[4 * I + J].MoveY := Single(5) / Single(8);
          end;
      end;
    end;
  end;
end;

{ draws one shape into the picture of its piece, as a tile of a page is drawn. The shape is
  transformed by its matrix first, as the canvas does, and the matrix is given for the sigma }
procedure DrawShape(const S: TShape; const Bitmap: TSkBitmap);
var
  Blur: TSkMaskBlur;
  M: TSkMatrix;
  Clip: TSkRasterClip;
  Blitter: TSkBlitter;
  Path: TSkPath;
  Builder: TSkPathBuilder;
  R, Dev: TSkRRect;
begin
  Blur := TSkMaskBlur.Make(S.Sigma);
  M := TSkMatrix.ScaleTranslate(S.Scale, S.Scale, S.MoveX, S.MoveY);
  Clip := TSkRasterClip.Make(Bitmap.Pixmap.Bounds);
  Blitter := SkCreateA8Blitter(Bitmap.Pixmap, False);
  case S.Kind of
    kRound:
      begin
        R := TSkRRect.MakeRectRadii(S.Rect, S.Radii);
        if R.Transform(M, Dev) then
          Blur.DrawRRect(Dev, M, Clip, Blitter);
      end;
    kRect:
      begin
        Path := TSkPath.MakeRect(S.Rect);
        Path := Path.Transform(M);
        Blur.DrawPath(Path.Raw(True), M, Clip, Blitter, True);
      end;
    kHole:
      begin
        Builder.AddRect(S.Rect);
        Builder.AddRect(S.Hole);
        Builder.FillType := kSkEvenOdd;
        Path := Builder.Detach;
        Path := Path.Transform(M);
        Blur.DrawPath(Path.Raw(True), M, Clip, Blitter, True);
      end;
    kOther:
      begin
        Path := TSkPath.MakeOval(S.Rect);
        Path := Path.Transform(M);
        Blur.DrawPath(Path.Raw(True), M, Clip, Blitter, True);
      end;
  end;
  Blitter.Free;
end;

{ a number that changes with every byte of the picture, and then the picture is empty again }
function SumAndClear(const A: TSkBitmap): QWord;
var
  X, Y: LongInt;
  P: PQWord;
begin
  Result := 1;
  {$push}{$Q-}{$R-}
  for Y := 0 to A.Pixmap.Height - 1 do
  begin
    P := PQWord(A.Pixmap.Addr8(0, Y));
    for X := 1 to A.Pixmap.Width div 8 do
    begin
      { an odd factor, so that no difference in one number can be lost }
      Result := (Result xor P^) * QWord(1099511628211);
      P^ := 0;
      Inc(P);
    end;
  end;
  {$pop}
end;

{ all the shapes, in their order, into a picture of the piece's own. Every piece draws the same
  shapes, so that the threads really meet on the same masks }
procedure DrawPiece(Data: Pointer; Index: LongInt);
var
  Run: ^TRun;
  I: LongInt;
begin
  Run := Data;
  Run^.Pictures[Index].Allocate(kWidth, kHeight, kSkA8);
  for I := 0 to kShapes - 1 do
  begin
    DrawShape(Shapes[I], Run^.Pictures[Index]);
    { the last picture stays, and is compared byte by byte }
    if I < kShapes - 1 then
      Run^.Sums[Index, I] := SumAndClear(Run^.Pictures[Index]);
  end;
end;

{ how many bytes of the pixels of two pictures are different }
function DifferentBytes(const A, B: TSkBitmap): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  if (A.Pixmap.Width <> B.Pixmap.Width) or (A.Pixmap.Height <> B.Pixmap.Height) then
    Exit(1);
  for Y := 0 to A.Pixmap.Height - 1 do
    for X := 0 to A.Pixmap.Width - 1 do
      if A.Pixmap.Addr8(X, Y)^ <> B.Pixmap.Addr8(X, Y)^ then
        Inc(Result);
end;

{ in how many shapes two pieces differ }
function DifferentShapes(const A: TRun; PieceOfA: LongInt; const B: TRun; PieceOfB: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to kShapes - 2 do
    if A.Sums[PieceOfA, I] <> B.Sums[PieceOfB, I] then
      Inc(Result);
end;

procedure MaskStoreTest_SamePicture;
var
  Alone, AloneStored, Together, TogetherStored: TRun;
  I, Wrong: LongInt;
  HitsBefore: QWord;
  Masks: LongInt;
  Bytes: Int64;
  UsualCores: LongInt;

  { after a run the store may hold no more than 32 masks and 4 MB }
  procedure CheckStoreLimits;
  begin
    MaskStoreKept(Masks, Bytes);
    EXPECT_TRUE(Masks <= kMaxMasks, 'no more than 32 masks are kept');
    EXPECT_TRUE(Bytes <= kMaxBytes, 'no more than 4 MB are kept');
  end;

begin
  MakeShapes;
  UsualCores := CoresToUse;
  UseCores(kPieces);

  { in one thread, without the store, and then with it }
  UseMaskStore(False);
  HitsBefore := MaskStoreHits;
  for I := 0 to kPieces - 1 do
    DrawPiece(@Alone, I);
  { turning the store off must mean that nothing is found }
  EXPECT_EQ(0, Int64(MaskStoreHits - HitsBefore));
  CheckStoreLimits;

  UseMaskStore(True);
  ClearMaskStore;
  HitsBefore := MaskStoreHits;
  for I := 0 to kPieces - 1 do
    DrawPiece(@AloneStored, I);
  { every shape is drawn four times, so masks must have been found }
  EXPECT_TRUE(MaskStoreHits > HitsBefore, 'the store was used in one thread');
  CheckStoreLimits;
  { the last shapes are large, and their masks must still be kept }
  EXPECT_TRUE(Bytes > 1024 * 1024, 'the large masks are kept');

  { with four threads through ForAll, all drawing the same shapes at the same time, without the
    store, and then with it }
  UseMaskStore(False);
  HitsBefore := MaskStoreHits;
  ForAll(DrawPiece, @Together, kPieces);
  EXPECT_EQ(0, Int64(MaskStoreHits - HitsBefore));
  CheckStoreLimits;

  UseMaskStore(True);
  ClearMaskStore;
  HitsBefore := MaskStoreHits;
  ForAll(DrawPiece, @TogetherStored, kPieces);
  EXPECT_TRUE(MaskStoreHits > HitsBefore, 'the store was used with four threads');
  CheckStoreLimits;

  { every shape must look the same in all the runs }
  Wrong := 0;
  for I := 0 to kPieces - 1 do
  begin
    Inc(Wrong, DifferentBytes(Alone.Pictures[0], Alone.Pictures[I]));
    Inc(Wrong, DifferentShapes(Alone, 0, Alone, I));
    Inc(Wrong, DifferentBytes(Alone.Pictures[0], AloneStored.Pictures[I]));
    Inc(Wrong, DifferentShapes(Alone, 0, AloneStored, I));
    Inc(Wrong, DifferentBytes(Alone.Pictures[0], Together.Pictures[I]));
    Inc(Wrong, DifferentShapes(Alone, 0, Together, I));
    Inc(Wrong, DifferentBytes(Alone.Pictures[0], TogetherStored.Pictures[I]));
    Inc(Wrong, DifferentShapes(Alone, 0, TogetherStored, I));
  end;
  EXPECT_EQ(0, Wrong);

  ClearMaskStore;
  UseCores(UsualCores);
end;

{ a rectangle and a round rectangle, each drawn once more moved by whole pixels, must be found.
  In one thread the count is exact }
procedure MaskStoreTest_MovedByWholePixels;
var
  Bitmap: TSkBitmap;
  S: TShape;
  Corner: TSkRRectCorner;
  HitsBefore: QWord;
  Masks: LongInt;
  Bytes: Int64;
begin
  Bitmap.Allocate(kWidth, kHeight, kSkA8);
  UseMaskStore(True);
  ClearMaskStore;

  { a rectangle, and the same one moved by whole pixels }
  S := Default(TShape);
  S.Kind := kRect;
  S.Rect := TSkRect.MakeXYWH(40.25, 30.5, 120, 90);
  S.Sigma := 4;
  S.Scale := 1;
  HitsBefore := MaskStoreHits;
  DrawShape(S, Bitmap);
  S.MoveX := 7;
  S.MoveY := 11;
  DrawShape(S, Bitmap);
  EXPECT_EQ(1, Int64(MaskStoreHits - HitsBefore));

  { a round rectangle, and the same one moved by whole pixels }
  S := Default(TShape);
  S.Kind := kRound;
  S.Rect := TSkRect.MakeXYWH(60, 50, 150, 120);
  S.Sigma := 4;
  S.Scale := 1;
  for Corner := kSkUpperLeft to kSkLowerLeft do
    S.Radii[Corner].SetXY(12, 12);
  HitsBefore := MaskStoreHits;
  DrawShape(S, Bitmap);
  S.MoveX := 9;
  S.MoveY := 6;
  DrawShape(S, Bitmap);
  EXPECT_EQ(1, Int64(MaskStoreHits - HitsBefore));

  MaskStoreKept(Masks, Bytes);
  EXPECT_TRUE(Masks <= kMaxMasks, 'no more than 32 masks are kept');
  EXPECT_TRUE(Bytes <= kMaxBytes, 'no more than 4 MB are kept');
  ClearMaskStore;
end;

procedure RegisterTests;
begin
  TEST('SkiaMaskBlurTest', 'SamePictureWithAndWithoutStore', MaskStoreTest_SamePicture);
  TEST('SkiaMaskBlurTest', 'MovedByWholePixels', MaskStoreTest_MovedByWholePixels);
end;

end.
