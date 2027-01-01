{ skia.strike - letters as they are drawn: their outlines, moved by quarters of a pixel, and the
  masks made of them, which are kept to be used again. After src/core/SkScalerContext.cpp, .h,
  SkStrike.cpp, SkStrikeCache.cpp, SkStrikeSpec.cpp, SkGlyph.cpp, .h, SkGlyphRunPainter.cpp,
  SkDraw_text.cpp, SkMaskGamma.cpp, .h, src/utils/SkMatrix22.cpp and
  src/ports/SkTypeface_fontations.cpp of the Skia that is in Chromium 150. Copyright 2006 The
  Android Open Source Project; 2012, 2018, 2019, 2022, 2023 Google Inc. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - letters are always smoothed, not for the red, green and blue parts of a pixel, and their
    outlines are not fitted to pixels;
  - letters in colours are only pictures, and none are made of layers of outlines. }
unit skia.strike;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.draw, skia.font, skia.image, skia.paint, skia.rect;

{ draws Count letters. Each has its place, to which Origin is added }
procedure SkDrawGlyphs(const Draw: TSkDraw; const Font: TSkFont; Glyphs: PWord;
  Positions: PSkPoint; Count: LongInt; const Origin: TSkPoint; const Paint: TSkPaint);

{ how much of the band from Top to Bottom the letter covers. False if it is not in it }
function SkGlyphIntercept(const Font: TSkFont; Glyph: Word; const Position: TSkPoint; Top, Bottom: Single;
  out Left, Right: Single): Boolean;

{ forgets all letters that were drawn }
procedure SkPurgeStrikes;

implementation

uses
  SysUtils, Math, base.memory.scoped_refptr, base.threading.worker_pool, libm.singles, skia.blitter, skia.color,
    skia.color_filter,
  skia.dash, skia.geometry, skia.mask_blur, skia.matrix, skia.path, skia.pixmap, skia.raster_clip, skia.scan_hair,
  skia.stroke, skia.typeface, skrifa.bitmap, skrifa.outline, png.decoder;

const
  { above this size letters are drawn as shapes, made of outlines of the size after it }
  kMaskSizeLimit = 256;
  kPathSize = 64;
  { as Chromium has them on Linux: 0.2 and 1.2, as whole numbers of 255 and of 64 }
  kContrast: Single = 51 / 255;
  kGamma: Single = 76 / 64;
  kSubpixelRound: Single = 1 / 8;
  { more letters than this are not kept }
  kMaxStrikes = 64;
  kMaxStrikeBytes = 2 * 1024 * 1024;

type
  { all on which the look of a letter depends }
  TStrikeKey = packed record
    Typeface: LongWord;
    Size, SkewX: Single;
    { ScaleX, SkewX, SkewY, ScaleY }
    Post: array[0..3] of Single;
    { less than 0: filled }
    FrameWidth, Miter: Single;
    Cap, Join: LongInt;
    IsFrameAndFill: LongInt;
    { 0: not blurred }
    BlurSigma: Single;
    BlurIgnoresCTM: LongInt;
    { from 0 to 7, how light the colour is }
    Luminance: LongInt;
    IsSubpixel: LongInt;
  end;

  PGlyph = ^TGlyph;
  TGlyph = record
    Next: PGlyph;
    { the number of the glyph, and how many quarters of a pixel it is moved right and down }
    ID: LongWord;
    { HasImage: Mask or Picture is made, or cannot be. Nothing in here changes after that, and until then only while the
      strike is locked. }
    HasPath, HasImage, IsHairline: Boolean;
    { not for one that is a picture }
    Path: TSkPath;
    Mask: TSkOwnMask;
    { it is a picture: Bounds is that of Mask. A soft one gets a mask instead of Picture }
    IsPicture: Boolean;
    Picture: ISkImage;
  end;

  TStrike = class
  private const
    kBuckets = 128;
  private
    FKey: TStrikeKey;
    FTypeface: scoped_refptr<TSkTypeface>;
    { the size of the outlines, and what is done with them then }
    FOutlineSize: Single;
    FRemaining: TSkMatrix;
    FGlyphs: array[0..kBuckets - 1] of PGlyph;
    FByteCount: LongInt;
    { around the making of letters and their pixels. Those that are there are found without it }
    FLock: TPieceLock;
    { what is done with letters after they have their size and slant }
    function PostMatrix: TSkMatrix;
    procedure ComputeMatrices;
    procedure MakePath(G: PGlyph);
    function MatrixOfPicture(G: PGlyph; const Bitmap: TGlyphBitmap): TSkMatrix;
    function PreparePicture(G: PGlyph): Boolean;
    function Find(ID: LongWord): PGlyph; inline;
    function NewGlyph(ID: LongWord): PGlyph;
    procedure MakePixels(G: PGlyph);
    procedure MakeImage(G: PGlyph);
  public
    constructor Create(const Key: TStrikeKey; Typeface: TSkTypeface);
    destructor Destroy; override;
    function Glyph(ID: LongWord): PGlyph;
    { False: there is nothing to draw }
    function PrepareImage(G: PGlyph): Boolean;
  end;

{ ---- darker and lighter letters ---------------------------------------------------- }

type
  TMaskTable = array[Byte] of Byte;

var
  MaskTables: array[0..7] of TMaskTable;
  HasMaskTables: Boolean;

{ letters are made a little bolder, the more so the darker they are, and mixed with the
  background as light adds up. The background isn't known: it is taken to be the opposite }
procedure MakeMaskTables;
var
  Lum, I, Level: LongInt;
  Src, LinSrc, Dst, LinDst, Contrast, Raw, A, LinOut, Out_: Single;
begin
  for Lum := 0 to 7 do
  begin
    { three bits, spread out from 0 to 255 }
    Level := Lum shl 5 or Lum shl 2 or Lum shr 1;
    Src := Single(Level) / Single(255);
    { light adds up only without the curve of the screen }
    LinSrc := PowF(Src, kGamma);
    Dst := Single(1) - Src;
    LinDst := PowF(Dst, kGamma);
    { dark letters get most of it }
    Contrast := kContrast * LinDst;
    for I := 0 to 255 do
    begin
      Raw := Single(I) / Single(255);
      { more in the middle, and nothing at both ends }
      A := Raw + Single(Single(Single(Single(1) - Raw) * Contrast) * Raw);
      { with nearly the same colours there would be a division by almost 0 }
      if Abs(Src - Dst) >= Single(1 / 256) then
      begin
        { mixed as light, and back to how the screen has it }
        LinOut := Single(LinSrc * A) + Single(Single(Single(1) - A) * LinDst);
        Out_ := PowF(LinOut, Single(1) / kGamma);
        A := Single(Out_ - Dst) / Single(Src - Dst);
      end;
      MaskTables[Lum][I] := SkRoundToInt(Single(255) * A);
    end;
  end;
  HasMaskTables := True;
end;

{ the table for a colour }
function LuminanceOf(const Paint: TSkPaint): LongInt;
var
  C: TSkColor4f;
  Color: TSkColor;

  { with three bits only, but from 0 to 255 }
  function Coarse(Value: LongInt): LongInt;
  begin
    Value := Value shr 5;
    Result := Value shl 5 or Value shl 2 or Value shr 1;
  end;

begin
  C := Paint.Color;
  if (Paint.Shader <> nil) and not Paint.Shader.AsLuminanceColor(C) then
    { a shader has no single colour, so grey is taken }
    C := TSkColor4f.Create(0.5, 0.5, 0.5, 1);
  if Paint.ColorFilter <> nil then
    C := SkFilterColor(C, Paint.ColorFilter);
  Color := C.ToSkColor;
  { green counts most for how light it looks, and blue least }
  Result := (Coarse(Color shr 16 and 255) * 54 + Coarse(Color shr 8 and 255) * 183 +
    Coarse(Color and 255) * 19) shr 8 shr 5;
end;

{ ---- the letters of one font, size and colour -------------------------------------- }

constructor TStrike.Create(const Key: TStrikeKey; Typeface: TSkTypeface);
begin
  inherited Create;
  FLock.Init;
  { the key says all that makes these letters different }
  FKey := Key;
  FTypeface.Assign(Typeface);
  ComputeMatrices;
end;

destructor TStrike.Destroy;
var
  I: LongInt;
  G, Next: PGlyph;
begin
  { all letters, list by list }
  for I := 0 to High(FGlyphs) do
  begin
    G := FGlyphs[I];
    while G <> nil do
    begin
      { kept, as it is gone after this }
      Next := G.Next;
      Dispose(G);
      G := Next;
    end;
  end;
  FLock.Done;
  inherited;
end;

{ turns H to the right }
function GivensRotation(const H: TSkPoint): TSkMatrix;
var
  C, S, T, U: Single;

  function WithSign(Value, Sign: Single): Single;
  begin
    Result := Abs(Value);
    if PLongInt(@Sign)^ < 0 then
      Result := -Result;
  end;

begin
  { it lies on the axis already, but may point to the left }
  if H.Y = 0 then
  begin
    C := WithSign(1, H.X);
    S := 0;
  end
  else if H.X = 0 then
  begin
    C := 0;
    S := -WithSign(1, H.Y);
  end
  { divided by the larger of the two, so that nothing gets too large }
  else if Abs(H.Y) > Abs(H.X) then
  begin
    { from the slope to the sine and the cosine }
    T := H.X / H.Y;
    U := WithSign(Single(Sqrt(Single(Single(1) + Single(T * T)))), H.Y);
    { the length is 1 now }
    S := Single(-1) / U;
    C := -S * T;
  end
  else
  begin
    T := H.Y / H.X;
    U := WithSign(Single(Sqrt(Single(Single(1) + Single(T * T)))), H.X);
    { the same with changed roles }
    C := Single(1) / U;
    S := -C * T;
  end;
  Result := TSkMatrix.SinCos(S, C);
end;

{ what the canvas does to the text }
function TStrike.PostMatrix: TSkMatrix;
begin
  Result := TSkMatrix.MakeAll(FKey.Post[0], FKey.Post[1], 0, FKey.Post[2], FKey.Post[3], 0, 0, 0, 1);
end;

{ outlines are made as large as they come out from top to bottom, before they are turned }
procedure TStrike.ComputeMatrices;
var
  A, GA: TSkMatrix;
  Size: Single;
  IsTurned: Boolean;
begin
  { the size, the slant, and then all the rest }
  A := TSkMatrix.Scale(FKey.Size, FKey.Size);
  if FKey.SkewX <> 0 then
    A.PostConcat(TSkMatrix.MakeAll(1, FKey.SkewX, 0, 0, 1, 0, 0, 0, 1));
  A.PostConcat(PostMatrix);
  IsTurned := (A.SkewX <> 0) or (A.SkewY <> 0) or (A.ScaleX < 0) or (A.ScaleY < 0);
  GA := A;
  { turned back, so that the size can be read off }
  if IsTurned then
    GA := TSkMatrix.Concat(GivensRotation(A.MapPoint(TSkPoint.Make(1, 0))), A);
  { so flat that nothing of it can be seen }
  if (Abs(GA.ScaleX) <= kSkScalarNearlyZero) or (Abs(GA.ScaleY) <= kSkScalarNearlyZero) or
    not GA.IsFinite then
  begin
    FOutlineSize := 1;
    FRemaining := TSkMatrix.Scale(0, 0);
    Exit;
  end;
  Size := Abs(GA.ScaleY);
  FOutlineSize := Size;
  FRemaining := TSkMatrix.Identity;
  { what the outline doesn't have yet is done by the matrix }
  if IsTurned then
  begin
    FRemaining := A;
    { without the size, which the outline has already }
    FRemaining.PreScale(Single(1) / Size, Single(1) / Size);
  end
  else if A.ScaleX <> A.ScaleY then
    { only wider or narrower }
    FRemaining := TSkMatrix.Scale(A.ScaleX / Size, 1);
end;

{ the outline as a path }
procedure TStrike.MakePath(G: PGlyph);
var
  Outline: TGlyphPath;
  Builder, Stroked: TSkPathBuilder;
  I, At: LongInt;
  Post, Inverse: TSkMatrix;
  Rec: TSkStrokeRec;

  { a point of the font as one of Skia }
  function Point(Index: LongInt): TSkPoint;
  begin
    Result := TSkPoint.Make(Outline.Points[Index].X, Outline.Points[Index].Y);
  end;

begin
  { a space has none, for example }
  if not GlyphOutline(FTypeface.Get.Font, G.ID shr 2 and $FFFF, FOutlineSize, Outline) then
    Exit;
  { now it is sure that there is one }
  G.HasPath := True;
  { the same path, with the types of Skia }
  At := 0;
  { verb by verb }
  for I := 0 to Outline.VerbCount - 1 do
    case Outline.Verbs[I] of
      TGlyphVerb.kMoveTo:
        begin
          Builder.MoveTo(Point(At));
          { so many points are used up }
          Inc(At);
        end;
      TGlyphVerb.kLineTo:
        begin
          Builder.LineTo(Point(At));
          Inc(At);
        end;
      TGlyphVerb.kQuadTo:
        begin
          Builder.QuadTo(Point(At), Point(At + 1));
          Inc(At, 2);
        end;
      TGlyphVerb.kCubicTo:
        begin
          Builder.CubicTo(Point(At), Point(At + 1), Point(At + 2));
          Inc(At, 3);
        end;
      TGlyphVerb.kClose:
        Builder.Close;
    end;
  { the builder is empty again }
  G.Path := Builder.Detach;
  if not FRemaining.IsIdentity then
    G.Path := G.Path.Transform(FRemaining);
  { moved by a part of a pixel }
  if (FKey.IsSubpixel <> 0) and ((G.ID and 3 <> 0) or (G.ID shr 18 <> 0)) then
    G.Path := G.Path.Offset((G.ID and 3) * Single(0.25), (G.ID shr 18) * Single(0.25));
  { only filled }
  if FKey.FrameWidth < 0 then
    Exit;
  { lines have their width before the letter is turned }
  Post := PostMatrix;
  if not Post.Invert(Inverse) then
  begin
    G.Path := TSkPath.Empty;
    Exit;
  end;
  G.Path := G.Path.Transform(Inverse);
  Rec := TSkStrokeRec.Fill;
  Rec.Width := FKey.FrameWidth;
  Rec.StrokeAndFill := FKey.IsFrameAndFill <> 0;
  { a line without a width adds nothing to a filled letter }
  if Rec.StrokeAndFill and (Rec.Width = 0) then
    Rec.SetFill;
  { how lines end and meet }
  Rec.Cap := TSkStrokeCap(FKey.Cap);
  Rec.Join := TSkStrokeJoin(FKey.Join);
  Rec.MiterLimit := FKey.Miter;
  { the line round the letter takes its place }
  if Rec.ApplyToPath(G.Path, Stroked) then
    G.Path := Stroked.Detach;
  { now as the canvas wants it }
  G.Path := G.Path.Transform(Post);
  G.IsHairline := Rec.IsHairline;
end;

{ where the picture of a letter goes }
function TStrike.MatrixOfPicture(G: PGlyph; const Bitmap: TGlyphBitmap): TSkMatrix;
begin
  Result := SkGlyphBitmapMatrix(FTypeface.Get.Font, Bitmap, FOutlineSize, FRemaining);
  if FKey.IsSubpixel <> 0 then
    { two bits each: a quarter of a pixel }
    Result.PostTranslate((G.ID and 3) * Single(0.25), (G.ID shr 18) * Single(0.25));
end;

{ letters that are pictures, as emoji are }
function TStrike.PreparePicture(G: PGlyph): Boolean;
var
  Bitmap: TGlyphBitmap;
  Remaining: TSkMatrix;
  Png: TPngDecoder;
  Bytes: TBytes;
  Source, Made: TSkBitmap;
  Draw: TSkDraw;
  Clip: TSkRasterClip;
  Paint: TSkPaint;
begin
  Result := False;
  { there is none in this size }
  if not FindGlyphBitmap(FTypeface.Get.Font, G.ID shr 2 and $FFFF, FOutlineSize, Bitmap) then
    Exit;
  SetLength(Bytes, Bitmap.Png.Size);
  { the picture lies in the font as a png }
  Move(Bitmap.Png.Data^, Bytes[0], Length(Bytes));
  Png := TPngDecoder.Create(Bytes);
  try
    { it may be broken }
    if not Png.ReadInfo then
      Exit;
    Source.Allocate(Png.Width, Png.Height);
    Png.ReadPixels(PLongWord(Source.Pixmap.Pixels), Png.Width, True);
  { also if it was broken }
  finally
    Png.Free;
  end;
  { as large as it will be seen }
  Made.Allocate(G.Mask.Bounds.Width, G.Mask.Bounds.Height);
  { drawn once in the right size, and only copied from then on }
  Draw.Dst := Made.Pixmap;
  Clip := TSkRasterClip.Make(Draw.Dst.Bounds);
  Draw.Clip := @Clip;
  { the part of a pixel is turned with the letter here, but not in MatrixOfPicture }
  Remaining := FRemaining;
  if FKey.IsSubpixel <> 0 then
    Remaining.PreTranslate((G.ID and 3) * Single(0.25), (G.ID shr 18) * Single(0.25));
  Draw.CTM := SkGlyphBitmapMatrix(FTypeface.Get.Font, Bitmap, FOutlineSize, Remaining);
  { the letter begins at 0, 0 in its own picture }
  Draw.CTM.PostTranslate(-G.Mask.Bounds.Left, -G.Mask.Bounds.Top);
  Draw.HasNoSpace := True;
  { smooth, and from a smaller version if there is one }
  Draw.DrawImageRect(SkMakeImage(Source), TSkRect.Make(Source.Pixmap.Bounds), TSkRect.Make(Source.Pixmap.Bounds),
    TSkSampling.Make(kSkFilterLinear, kSkMipmapNearest), Paint, False);
  G.Picture := SkMakeImage(Made);
  { to know how much memory is used }
  Inc(FByteCount, G.Mask.Bounds.Width * G.Mask.Bounds.Height * 4);
  Result := True;
end;

{ the letter with this number, made if it is new }
{ This is called for each letter that is drawn, and nearly always finds it. The records that a new one needs are in
  NewGlyph, because Free Pascal makes them ready at the beginning of a function, whether they are used or not. }
function TStrike.Glyph(ID: LongWord): PGlyph;
begin
  Result := Find(ID);
  if Result = nil then
    Result := NewGlyph(ID);
end;

{ nil if it is not there }
function TStrike.Find(ID: LongWord): PGlyph;
begin
  { looked for among those that share this place }
  Result := FGlyphs[(ID xor ID shr 7) mod kBuckets];
  while Result <> nil do
  begin
    { it was used before }
    if Result.ID = ID then
      Exit;
    Result := Result.Next;
  end;
end;

function TStrike.NewGlyph(ID: LongWord): PGlyph;
var
  Bitmap: TGlyphBitmap;
  Bucket: LongInt;
  Bounds: TSkRect;
begin
  FLock.Enter;
  { another tile may have made it in the meantime }
  Result := Find(ID);
  if Result <> nil then
  begin
    FLock.Leave;
    Exit;
  end;
  Bucket := (ID xor ID shr 7) mod kBuckets;
  New(Result);
  Result.ID := ID;
  Result.HasPath := False;
  Result.HasImage := False;
  Result.IsHairline := False;
  { some fonts have both, and then the picture is taken }
  Result.IsPicture := HasGlyphBitmap(FTypeface.Get.Font, ID shr 2 and $FFFF);
  Result.Mask.Bounds := Default(TSkIRect);
  if Result.IsPicture then
  begin
    { the bounds are known before the picture is made }
    if FindGlyphBitmap(FTypeface.Get.Font, ID shr 2 and $FFFF, FOutlineSize, Bitmap) then
      Result.Mask.Bounds := MatrixOfPicture(Result, Bitmap).MapRect(TSkRect.MakeWH(Bitmap.Width, Bitmap.Height))
        .RoundOut;
    Inc(FByteCount, SizeOf(TGlyph));
  end
  else
  begin
    MakePath(Result);
    Bounds := Result.Path.Bounds;
    if not Bounds.IsEmpty or Result.IsHairline then
    begin
      Result.Mask.Bounds := Bounds.RoundOut;
      { the thinnest line reaches a little beyond the path }
      if Result.IsHairline then
        Result.Mask.Bounds := Result.Mask.Bounds.MakeOutset(1, 1);
    end;
    { the path is the largest part of it }
    Inc(FByteCount, SizeOf(TGlyph) + Length(Result.Path.Points) * SizeOf(TSkPoint));
  end;
  { at the front of its list, and only now, as from here on others find it }
  Result.Next := FGlyphs[Bucket];
  Publish;
  FGlyphs[Bucket] := Result;
  FLock.Leave;
end;

{ its pixels, made when they are needed }
function TStrike.PrepareImage(G: PGlyph): Boolean;
begin
  { as in Glyph: the usual case needs none of the records of the other }
  if not G.HasImage then
    MakeImage(G);
  AfterMark;
  { empty, or too wide to be kept }
  Result := not G.Mask.Bounds.IsEmpty and (G.Mask.Bounds.Width < 8192)
    { a picture that is broken }
    and (not G.IsPicture or (G.Picture <> nil) or (G.Mask.Bytes <> nil));
end;

procedure TStrike.MakeImage(G: PGlyph);
begin
  FLock.Enter;
  { another tile may have made it in the meantime }
  if not G.HasImage then
  begin
    if not G.Mask.Bounds.IsEmpty and (G.Mask.Bounds.Width < 8192) then
      MakePixels(G);
    Publish;
    G.HasImage := True;
  end;
  FLock.Leave;
end;

procedure TStrike.MakePixels(G: PGlyph);
var
  Draw: TSkDraw;
  Clip: TSkRasterClip;
  Paint: TSkPaint;
  Blurred: TSkOwnMask;
  Pixels: PLongWord;
  I: LongInt;
begin
  if G.IsPicture then
  begin
    if not PreparePicture(G) or (FKey.BlurSigma <= 0) then
      Exit;
    { a soft picture has only one colour }
    G.Mask.Allocate;
    Pixels := PLongWord(G.Picture.Pixmap.Pixels);
    for I := 0 to High(G.Mask.Bytes) do
      { only alpha }
      G.Mask.Bytes[I] := Pixels[I] shr 24;
    G.Picture := nil;
    if TSkMaskBlur.Make(FKey.BlurSigma, FKey.BlurIgnoresCTM = 0).BlurMask(G.Mask, PostMatrix, Blurred) then
      G.Mask := Blurred;
    Exit;
  end;
  G.Mask.Allocate;
  { the letter is drawn into its mask, as any other shape }
  Draw := Default(TSkDraw);
  Draw.Dst.Pixels := @G.Mask.Bytes[0];
  Draw.Dst.Width := G.Mask.Bounds.Width;
  Draw.Dst.Height := G.Mask.Bounds.Height;
  Draw.Dst.RowBytes := G.Mask.Bounds.Width;
  Draw.Dst.Format := kSkA8;
  Draw.MaskMode := kSkGlyphMask;
  Clip := TSkRasterClip.Make(Draw.Dst.Bounds);
  Draw.Clip := @Clip;
  { so that its top left corner comes to be at 0, 0 }
  Draw.CTM := TSkMatrix.Translate(-G.Mask.Bounds.Left, -G.Mask.Bounds.Top);
  Paint.AntiAlias := True;
  Paint.Color.A := 1;
  if G.IsHairline then
    Paint.Style := kSkStroke;
  Draw.DrawPath(G.Path, Paint);
  if FKey.BlurSigma > 0 then
  begin
    { soft letters are not made bolder }
    if TSkMaskBlur.Make(FKey.BlurSigma, FKey.BlurIgnoresCTM = 0).BlurMask(G.Mask, PostMatrix, Blurred) then
      G.Mask := Blurred;
  end
  else
  begin
    for I := 0 to High(G.Mask.Bytes) do
      { a little bolder or thinner, depending on the colour }
      G.Mask.Bytes[I] := MaskTables[FKey.Luminance][G.Mask.Bytes[I]];
  end;
  Inc(FByteCount, Length(G.Mask.Bytes));
end;

{ ---- those that are kept ----------------------------------------------------------- }

var
  { the one that was used last comes first }
  Strikes: array of TStrike;
  { around this list }
  StrikesLock: TPieceLock;

{ frees all of them }
procedure SkPurgeStrikes;
var
  I: LongInt;
begin
  for I := 0 to High(Strikes) do
    Strikes[I].Free;
  Strikes := nil;
end;

{ the letters for this key, made if they are new }
function FindInStrikes(const Key: TStrikeKey; Typeface: TSkTypeface): TStrike;
var
  I, Bytes: LongInt;
begin
  { here nobody else can be in the middle of it }
  if not HasMaskTables then
    MakeMaskTables;
  Result := nil;
  for I := 0 to High(Strikes) do
    { all bytes are the same }
    if CompareByte(Strikes[I].FKey, Key, SizeOf(Key)) = 0 then
    begin
      Result := Strikes[I];
      if I > 0 then
      begin
        { to the front, as it was used last }
        Delete(Strikes, I, 1);
        Insert(Result, Strikes, 0);
      end;
      Exit;
    end;
  Bytes := 0;
  for I := 0 to High(Strikes) do
    Inc(Bytes, Strikes[I].FByteCount);
  { Those at the end have not been used for the longest time. While tiles are drawn side by side, another one may still
    have use for them, so they go the next time. }
  while not IsInPiece and (Strikes <> nil) and ((Bytes > kMaxStrikeBytes) or (Length(Strikes) >= kMaxStrikes)) do
  begin
    { so much is free again }
    Dec(Bytes, Strikes[High(Strikes)].FByteCount);
    Strikes[High(Strikes)].Free;
    { the last one is gone }
    SetLength(Strikes, Length(Strikes) - 1);
  end;
  { the new one is the first }
  Result := TStrike.Create(Key, Typeface);
  Insert(Result, Strikes, 0);
end;

function FindStrike(const Key: TStrikeKey; Typeface: TSkTypeface): TStrike;
begin
  StrikesLock.Enter;
  Result := FindInStrikes(Key, Typeface);
  StrikesLock.Leave;
end;

{ all that makes letters look different }
function KeyFor(const Font: TSkFont; const Paint: TSkPaint; const M: TSkMatrix): TStrikeKey;

  function Relaxed(Value: Single): Single;
  begin
    { + 0: not -0, for which another strike would be made }
    Result := Single(SkFloor(Single(Single(Value * Single(1024)) + Single(0.5))) / Single(1024)) + Single(0);
  end;

var
  Extra: Single;
begin
  { also the bytes that are not used, as keys are compared byte by byte }
  FillChar(Result, SizeOf(Result), 0);
  { the font, and not its name }
  Result.Typeface := Font.Typeface.Get.UniqueID;
  Result.Size := Font.Size;
  Result.SkewX := Font.SkewX;
  { the matrix, a little rounded }
  Result.Post[0] := Relaxed(M.ScaleX);
  Result.Post[1] := Relaxed(M.SkewX);
  Result.Post[2] := Relaxed(M.SkewY);
  Result.Post[3] := Relaxed(M.ScaleY);
  { no line }
  Result.FrameWidth := -1;
  { letters with a line round them }
  if (Paint.Style <> kSkFill) and (Paint.StrokeWidth >= 0) then
  begin
    Result.FrameWidth := Paint.StrokeWidth;
    Result.Miter := Paint.StrokeMiter;
    Result.Cap := Ord(Paint.StrokeCap);
    Result.Join := Ord(Paint.StrokeJoin);
    Result.IsFrameAndFill := Ord(Paint.Style = kSkStrokeAndFill);
  end;
  Extra := Font.ExtraWidth;
  { a bolder letter is one with a line round it }
  if Extra > 0 then
    if Result.FrameWidth >= 0 then
      { the line gets wider by it }
      Result.FrameWidth := Result.FrameWidth + Extra
    else
    begin
      Result.FrameWidth := Extra;
      Result.Miter := kSkDefaultMiter;
      Result.Cap := Ord(kSkButtCap);
      Result.Join := Ord(kSkMiterJoin);
      Result.IsFrameAndFill := 1;
    end;
  { the colour matters only for sharp letters }
  if Paint.Blur.IsNone then
    Result.Luminance := LuminanceOf(Paint)
  else
  begin
    { the blur is a part of the key }
    Result.BlurSigma := Paint.Blur.Sigma;
    Result.BlurIgnoresCTM := Ord(Paint.Blur.IgnoresCTM);
  end;
  Result.IsSubpixel := Ord(not Font.IsOnWholePixels);
end;

{ ---- what a letter covers ---------------------------------------------------------- }

{ where a line under the text has to make room for a letter }
function SkGlyphIntercept(const Font: TSkFont; Glyph: Word; const Position: TSkPoint; Top, Bottom: Single;
  out Left, Right: Single): Boolean;
var
  Large: TSkFont;
  Paint: TSkPaint;
  G: PGlyph;
  Scale, First, Last: Single;
  Iter: TSkPathIter;
  Bounds: TSkRect;

  { the widest place so far }
  procedure Expand(X: Single);
  begin
    if X < First then
      First := X;
    if X > Last then
      Last := X;
  end;

  { where the outline crosses the upper or lower side of the band }
  procedure CrossAt(Y: Single; Count: LongInt);
  var
    T: Single;
    Xs: array[0..2] of Single;
    I: LongInt;
  begin
    { a curve can cross it up to three times }
    if Count > 2 then
    begin
      { each of these places counts }
      for I := 0 to SkIntersectWithHorizontalLine(Iter.Points, Count = 4, Y, @Xs[0]) - 1 do
        Expand(Xs[I]);
      Exit;
    end;
    { a flat one doesn't cross it }
    if Iter.Points[1].Y = Iter.Points[0].Y then
      Exit;
    { how far along the line }
    T := Single(Y - Iter.Points[0].Y) / Single(Iter.Points[1].Y - Iter.Points[0].Y);
    if (T >= 0) and (T < 1) then
      { to the left or to the right of what was found }
      Expand(Iter.Points[0].X + Single(T * Single(Iter.Points[1].X - Iter.Points[0].X)));
  end;

  { a curve, or a line }
  procedure AddCurve(Count: LongInt);
  var
    I: LongInt;
    Above, Below: Single;
  begin
    { the box from top to bottom }
    Above := Iter.Points[0].Y;
    Below := Above;
    for I := 1 to Count - 1 do
    begin
      { all of its points }
      if Iter.Points[I].Y < Above then
        Above := Iter.Points[I].Y;
      if Iter.Points[I].Y > Below then
        Below := Iter.Points[I].Y;
    end;
    { all of it is above or below the band }
    if (Top > Below) or (Above > Bottom) then
      Exit;
    CrossAt(Top, Count);
    CrossAt(Bottom, Count);
    { points within the band count too }
    for I := 0 to Count - 1 do
      if (Top < Iter.Points[I].Y) and (Iter.Points[I].Y < Bottom) then
        Expand(Iter.Points[I].X);
  end;

begin
  Result := False;
  Large := Font;
  Large.Size := kPathSize;
  Scale := Font.Size / kPathSize;
  if Scale = 0 then
    Exit;
  { in one size only, as the outline is only made larger or smaller }
  G := FindStrike(KeyFor(Large, Paint, TSkMatrix.Identity), Font.Typeface.Get).Glyph(LongWord(Glyph) shl 2);
  if not G.HasPath then
    Exit;
  { the band, as it would be for a letter of this size }
  Top := Single(Top - Position.Y) / Scale;
  Bottom := Single(Bottom - Position.Y) / Scale;
  Bounds := G.Path.Bounds;
  if (Bounds.Bottom < Top) or (Bottom < Bounds.Top) then
    Exit;
  { so that any place is further out }
  First := MaxSingle;
  Last := -MaxSingle;
  Iter := G.Path.Iter;
  { all pieces of the outline }
  while Iter.Next do
    case Iter.Verb of
      kSkLine, kSkClose: AddCurve(2);
      kSkQuad: AddCurve(3);
      kSkCubic: AddCurve(4);
    end;
  Result := First < Last;
  { back to the size of the text }
  Left := Single(First * Scale) + Position.X;
  Right := Single(Last * Scale) + Position.X;
end;

{ ---- drawing ----------------------------------------------------------------------- }

function ShouldDrawAsPath(const Paint: TSkPaint; const Font: TSkFont; const M: TSkMatrix): Boolean;
const
  kMost: Single = kMaskSizeLimit * kMaskSizeLimit;
var
  Text: TSkMatrix;
begin
  { the thinnest lines and perspective can't be done with masks }
  if (Paint.Style = kSkStroke) and (Paint.StrokeWidth = 0) or M.HasPerspective then
    Exit(True);
  Text := TSkMatrix.Scale(Font.Size, Font.Size);
  if Font.SkewX <> 0 then
    Text.PostConcat(TSkMatrix.MakeAll(1, Font.SkewX, 0, 0, 1, 0, 0, 0, 1));
  Text.PostConcat(M);
  { how large it comes out in both directions }
  Result := (Single(Text.ScaleX * Text.ScaleX) + Single(Text.SkewY * Text.SkewY) > kMost) or
    (Single(Text.SkewX * Text.SkewX) + Single(Text.ScaleY * Text.ScaleY) > kMost);
end;

{ large letters are drawn as any other shape }
procedure DrawAsPaths(const Draw: TSkDraw; const Font: TSkFont; Glyphs: PWord;
  Positions: PSkPoint; Count: LongInt; const Origin: TSkPoint; const Paint: TSkPaint);
var
  PathFont: TSkFont;
  PathPaint: TSkPaint;
  Strike: TStrike;
  Scale: Single;
  Place: TSkMatrix;
  Each: TSkDraw;
  G: PGlyph;
  I: LongInt;
  NeedsExact: Boolean;
begin
  { the outlines are filled ones, and the rest is done when they are drawn }
  PathFont := Font;
  PathFont.Size := kPathSize;
  Scale := Font.Size / kPathSize;
  PathPaint := Paint;
  PathPaint.Style := kSkFill;
  PathPaint.Dash := Default(TSkDash);
  PathPaint.Blur.Sigma := 0;
  Strike := FindStrike(KeyFor(PathFont, PathPaint, TSkMatrix.Identity), Font.Typeface.Get);
  PathPaint := Paint;
  PathPaint.AntiAlias := True;
  { what has a size of its own must not be made larger with the letter }
  NeedsExact := (Paint.Shader <> nil) or not Paint.Dash.IsNone or not Paint.Blur.IsNone or
    (Paint.Style <> kSkFill) and (Paint.StrokeWidth <> 0);
  for I := 0 to Count - 1 do
  begin
    { a letter without a place }
    if not Positions[I].IsFinite then
      Continue;
    { as if it were on whole pixels }
    G := Strike.Glyph(LongWord(Glyphs[I]) shl 2);
    { there is nothing to be seen }
    if not G.HasPath then
      Continue;
    { to its size and its place }
    Place := TSkMatrix.ScaleTranslate(Scale, Scale, Origin.X + Positions[I].X, Origin.Y + Positions[I].Y);
    if NeedsExact then
      { the path itself is changed }
      Draw.DrawPath(G.Path.Transform(Place), PathPaint)
    else
    begin
      Each := Draw;
      { the matrix does it, which is faster }
      Each.CTM.PreConcat(Place);
      Each.DrawPath(G.Path, PathPaint);
    end;
  end;
end;

{ all letters of a piece of text }
procedure SkDrawGlyphs(const Draw: TSkDraw; const Font: TSkFont; Glyphs: PWord;
  Positions: PSkPoint; Count: LongInt; const Origin: TSkPoint; const Paint: TSkPaint);
var
  M: TSkMatrix;
  Strike: TStrike;
  Blitter: TSkBlitter;
  Mask: TSkMask;
  G: PGlyph;
  Places: array[0..63] of TSkPoint;
  P: TSkPoint;
  Seen: TSkIRect;
  I, MaskX, MaskY, X, Y: LongInt;
  ID: LongWord;
  OnlyPictures: Boolean;
begin
  { nothing to draw on, or nothing to draw }
  if Draw.Clip^.IsEmpty or (Count = 0) then
    Exit;
  M := Draw.CTM;
  { the text begins at Origin }
  M.PreTranslate(Origin.X, Origin.Y);
  { pictures are never drawn as outlines }
  OnlyPictures := ShouldDrawAsPath(Paint, Font, M);
  if OnlyPictures then
  begin
    DrawAsPaths(Draw, Font, Glyphs, Positions, Count, Origin, Paint);
    { there are no pictures in this font }
    if M.HasPerspective or Font.Typeface.Get.Font.Cbdt.IsEmpty and Font.Typeface.Get.Font.Sbix.IsEmpty then
      Exit;
  end;
  Strike := FindStrike(KeyFor(Font, Paint, M), Font.Typeface.Get);
  { along a line that goes straight, letters are only moved that way by parts of a pixel }
  MaskX := 3;
  MaskY := 3;
  if Font.IsOnWholePixels then
  begin
    MaskX := 0;
    MaskY := 0;
  end
  else if Strike.FKey.Post[2] = 0 then
    MaskY := 0
  else if Strike.FKey.Post[0] = 0 then
    MaskX := 0;
  { half a pixel to round to whole ones, and an eighth to round to quarters }
  if MaskX + MaskY = 0 then
    M.PostTranslate(0.5, 0.5)
  else if MaskX = 0 then
    M.PostTranslate(0.5, kSubpixelRound)
  else if MaskY = 0 then
    M.PostTranslate(kSubpixelRound, 0.5)
  else
    M.PostTranslate(kSubpixelRound, kSubpixelRound);
  { one for all of them, as they have the same colour }
  Blitter := Draw.CreateBlitter(Paint);
  Seen := Draw.Clip^.Bounds;
  for I := 0 to Count - 1 do
  begin
    { in pixels, some of them at a time }
    if I and High(Places) = 0 then
      M.MapPoints(@Places[0], @Positions[I], SkMin(Count - I, LongInt(Length(Places))));
    { a letter without a place }
    if not Positions[I].IsFinite then
      Continue;
    P := Places[I and High(Places)];
    { too far away to be seen, or no number at all }
    if not ((Abs(P.X) < 1e9) and (Abs(P.Y) < 1e9)) then
      Continue;
    { The next whole number to the left and above. Trunc goes towards 0, which is too far below 0. }
    X := Trunc(P.X);
    if Single(X) > P.X then Dec(X);
    Y := Trunc(P.Y);
    if Single(Y) > P.Y then Dec(Y);
    { the part of a pixel goes into the number, two bits for each direction }
    ID := LongWord(Glyphs[I]) shl 2 or
      LongWord(Trunc(Single(Single(Single(P.X - Single(X)) + Single(1)) * Single(4))) and MaskX) or
      LongWord(Trunc(Single(Single(Single(P.Y - Single(Y)) + Single(1)) * Single(4))) and MaskY) shl 18;
    { it is kept for the next time }
    G := Strike.Glyph(ID);
    { their turn comes later }
    if OnlyPictures and not G.IsPicture then
      Continue;
    { the mask of the letter is moved to its place, and only the whole pixels are added here }
    Mask.Bounds.Left := G.Mask.Bounds.Left + X;
    Mask.Bounds.Top := G.Mask.Bounds.Top + Y;
    Mask.Bounds.Right := G.Mask.Bounds.Right + X;
    Mask.Bounds.Bottom := G.Mask.Bounds.Bottom + Y;
    { It is not in this tile. Soft letters get larger when they are made, so there is no telling yet. }
    if (Strike.FKey.BlurSigma <= 0) and ((Mask.Bounds.Left >= Seen.Right) or (Mask.Bounds.Right <= Seen.Left)
      or (Mask.Bounds.Top >= Seen.Bottom) or (Mask.Bounds.Bottom <= Seen.Top)) then
      Continue;
    { it has no pixels }
    if not Strike.PrepareImage(G) then
      Continue;
    if G.Picture <> nil then
    begin
      { a picture with its own colours }
      Draw.DrawLayer(G.Picture, Mask.Bounds.Left, Mask.Bounds.Top, Paint);
      Continue;
    end;
    { a soft picture has got other bounds with its pixels }
    Mask := G.Mask.AsMask;
    Mask.Bounds.Offset(X, Y);
    Draw.Clip^.BlitMask(Mask, Blitter);
  end;
  Blitter.Free;
end;

initialization
  StrikesLock.Init;

finalization
  SkPurgeStrikes;
  StrikesLock.Done;
end.
