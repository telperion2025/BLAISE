{ skia.font - a typeface in a size: how wide its glyphs are, what they cover and
  how high its lines are. After include/core/SkFont.h, SkFontMetrics.h,
  src/core/SkFont.cpp, SkStrikeSpec.cpp and SkScalerContext.cpp and
  src/ports/SkTypeface_fontations.cpp of the Skia that is in Chromium 150.
  Copyright 2006 The Android Open Source Project, Copyright 2014, 2019, 2023
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here:
  - The outlines of glyphs are never changed to fit whole pixels: the instructions
    in a font for that don't run, and widths keep their fractions. So Edging and
    Hinting are not there. IsOnWholePixels is the opposite of Subpixel.
  - What Embolden adds is only estimated in Bounds. }
unit skia.font;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses base.memory.scoped_refptr, gfx.geometry, skrifa.font, skrifa.bitmap, skrifa.outline, skia.matrix, skia.typeface;

type
  { heights go down, so what is above the baseline is negative, but XHeight and
    CapHeight are lengths }
  TSkFontMetrics = record
    HasUnderline, HasStrikeout: Boolean;
    { Top to XMax may be wrong, since the font has variations }
    BoundsAreInvalid: Boolean;
    Top, Ascent, Descent, Bottom, Leading: Single;
    AvgCharWidth, MaxCharWidth, XMin, XMax, XHeight, CapHeight: Single;
    UnderlineThickness, UnderlinePosition, StrikeoutThickness, StrikeoutPosition: Single;
  end;

  TSkFont = record
  private
    { the size to measure in, and what to multiply the result with }
    function Canonical(out Scale: Single): Single;
    { leaning, if this does }
    procedure SkewPath(var Path: TGlyphPath);
  public
    Typeface: scoped_refptr<TSkTypeface>;
    Size, SkewX: Single;
    { bold, though the font isn't }
    Embolden: Boolean;
    { glyphs are not drawn at parts of a pixel }
    IsOnWholePixels: Boolean;
    constructor Create(ATypeface: TSkTypeface; ASize: Single);
    function UnicharToGlyph(C: LongWord): TSkGlyphID;
    function Width(Glyph: TSkGlyphID): Single;
    { in whole pixels around it, unless the font is very big }
    function Bounds(Glyph: TSkGlyphID): TRectF;
    { False: there is none }
    function Path(Glyph: TSkGlyphID; out Outline: TGlyphPath): Boolean;
    { of the outline itself }
    function PathBounds(Glyph: TSkGlyphID): TRectF;
    { how much is added all around for Embolden }
    function ExtraWidth: Single;
    function Metrics: TSkFontMetrics;
  end;

function BoundsOfPath(const Path: TGlyphPath): TRectF;
{ where the picture of a glyph goes, if its origin is at 0, 0 and the letters are changed by Remaining when they have
  their size }
function SkGlyphBitmapMatrix(Font: TSkrifaFont; const Bitmap: TGlyphBitmap; Size: Single;
  const Remaining: TSkMatrix): TSkMatrix;

implementation

uses Math, skia.rect;

const
  { above this, glyphs are measured in the size after it }
  kStrikeSizeLimit = 256;
  kPathSize = 64;

function BoundsOfPath(const Path: TGlyphPath): TRectF;
var I: LongInt; X0, Y0, X1, Y1: Single;
begin
  if Path.PointCount = 0 then Exit(TRectF.Create(0, 0, 0, 0));
  { a box that grows with each point }
  X0 := Path.Points[0].X;
  Y0 := Path.Points[0].Y;
  X1 := X0;
  Y1 := Y0;
  { all points, also those beside a curve }
  for I := 1 to Path.PointCount - 1 do
    with Path.Points[I] do
    begin
      if X < X0 then X0 := X;
      if X > X1 then X1 := X;
      if Y < Y0 then Y0 := Y;
      if Y > Y1 then Y1 := Y;
    end;
  Result := TRectF.Create(X0, Y0, X1 - X0, Y1 - Y0);
end;

{ a picture of a letter, as in fonts for emoji }
function SkGlyphBitmapMatrix(Font: TSkrifaFont; const Bitmap: TGlyphBitmap; Size: Single;
  const Remaining: TSkMatrix): TSkMatrix;
var ImageToSize, UnitsToSize: Single;
begin
  { step by step from pixels of the picture to letters of the size asked for }
  Result := Remaining;
  ImageToSize := Size / Bitmap.Ppem;
  UnitsToSize := Size / Font.UnitsPerEm;
  Result.PreTranslate(Single(Bitmap.BearingX * UnitsToSize), -Single(Bitmap.BearingY * UnitsToSize));
  Result.PreScale(ImageToSize, ImageToSize);
  { pictures may have an edge of their own }
  Result.PreTranslate(Bitmap.InnerBearingX, -Bitmap.InnerBearingY);
  if Bitmap.IsFromBottom then Result.PreTranslate(0, -Bitmap.Height);
end;

{ the plain form of a font }
constructor TSkFont.Create(ATypeface: TSkTypeface; ASize: Single);
begin
  Typeface.Assign(ATypeface);
  Size := ASize;
  SkewX := 0;
  Embolden := False;
  IsOnWholePixels := False;
end;

{ small sizes are computed from a larger one }
function TSkFont.Canonical(out Scale: Single): Single;
begin
  { up to the limit it is measured in its own size }
  Scale := 1;
  if Size <= kStrikeSizeLimit then Exit(Size);
  Scale := Size / kPathSize;
  { larger ones are all measured in one size, so that less has to be kept }
  Result := kPathSize;
end;

procedure TSkFont.SkewPath(var Path: TGlyphPath);
var I: LongInt;
begin
  { upright }
  if SkewX = 0 then Exit;
  for I := 0 to Path.PointCount - 1 do
    { the higher a point is, the further it goes to the side }
    Path.Points[I].X := Path.Points[I].X + SkewX * Path.Points[I].Y;
end;

function TSkFont.UnicharToGlyph(C: LongWord): TSkGlyphID;
begin
  Result := Typeface.Get.UnicharToGlyph(C);
end;

function TSkFont.Width(Glyph: TSkGlyphID): Single;
var Scale, InSize: Single; Bitmap: TGlyphBitmap;
begin
  { a picture may say itself how wide it is }
  InSize := Canonical(Scale);
  if FindGlyphBitmap(Typeface.Get.Font, Glyph, InSize, Bitmap) and Bitmap.HasAdvance then
    Exit(Single(Bitmap.Advance * Single(InSize / Bitmap.Ppem)) * Scale);
  Result := Typeface.Get.Font.AdvanceWidth(Glyph, InSize) * Scale;
end;

function TSkFont.ExtraWidth: Single;
const kSmall: Single = 9; kBig: Single = 36; kSmallRatio: Single = 1 / 24; kBigRatio: Single = 1 / 32;
var Ratio, Part: Single;
begin
  { step by step: the last bit of the width can decide how a tight bend is drawn }
  if not Embolden then Exit(0);
  { small letters get relatively more than large ones }
  if Size <= kSmall then Ratio := kSmallRatio
  else if Size >= kBig then Ratio := kBigRatio
  else
  begin
    { between the two sizes in proportion }
    Part := Single(Size - kSmall) / Single(kBig - kSmall);
    Ratio := kSmallRatio + Single(Single(kBigRatio - kSmallRatio) * Part);
  end;
  Result := Size * Ratio;
end;

function TSkFont.Bounds(Glyph: TSkGlyphID): TRectF;
var Outline: TGlyphPath; Scale, InSize, X0, Y0, X1, Y1, Extra: Single; Rect: TRectF; Bitmap: TGlyphBitmap; R: TSkRect;
begin
  { a picture first, such as an emoji }
  InSize := Canonical(Scale);
  if FindGlyphBitmap(Typeface.Get.Font, Glyph, InSize, Bitmap) then
  begin
    R := SkGlyphBitmapMatrix(Typeface.Get.Font, Bitmap, InSize, TSkMatrix.MakeAll(1, SkewX, 0, 0, 1, 0, 0, 0, 1))
      .MapRect(TSkRect.MakeWH(Bitmap.Width, Bitmap.Height));
    R := TSkRect.Make(R.RoundOut);
    Exit(TRectF.Create(R.Left * Scale, R.Top * Scale, R.Width * Scale, R.Height * Scale));
  end;
  { a glyph without an outline covers nothing }
  if not GlyphOutline(Typeface.Get.Font, Glyph, InSize, Outline) then Exit(TRectF.Create(0, 0, 0, 0));
  SkewPath(Outline);
  Rect := BoundsOfPath(Outline);
  { a line without a height is only seen if it is made bold }
  if (Outline.PointCount = 0) or (Embolden = False) and ((Rect.Width = 0) or (Rect.Height = 0)) then
    Exit(TRectF.Create(0, 0, 0, 0));
  { half of it on each side }
  Extra := ExtraWidth / Scale / 2;
  { whole pixels around it }
  X0 := Floor(Rect.X - Extra);
  Y0 := Floor(Rect.Y - Extra);
  X1 := Ceil(Rect.Right + Extra);
  Y1 := Ceil(Rect.Bottom + Extra);
  Result := TRectF.Create(X0 * Scale, Y0 * Scale, (X1 - X0) * Scale, (Y1 - Y0) * Scale);
end;

function TSkFont.Path(Glyph: TSkGlyphID; out Outline: TGlyphPath): Boolean;
var I: LongInt; Scale: Single;
begin
  { always from the same size, then made as large as needed }
  Result := GlyphOutline(Typeface.Get.Font, Glyph, kPathSize, Outline);
  if not Result then Exit;
  SkewPath(Outline);
  Scale := Size / kPathSize;
  for I := 0 to Outline.PointCount - 1 do
  begin
    Outline.Points[I].X := Outline.Points[I].X * Scale;
    Outline.Points[I].Y := Outline.Points[I].Y * Scale;
  end;
end;

{ the box around the letter }
function TSkFont.PathBounds(Glyph: TSkGlyphID): TRectF;
var Outline: TGlyphPath;
begin
  if not Path(Glyph, Outline) then Exit(TRectF.Create(0, 0, 0, 0));
  Result := BoundsOfPath(Outline);
  { half of it on each side }
  if ExtraWidth > 0 then Result.Outset(ExtraWidth / 2);
end;

function TSkFont.Metrics: TSkFontMetrics;
var From: TSkrifaMetrics; Scale, InSize: Single;

  { of a letter of which the font doesn't tell the height }
  function HeightOf(Letter: WideChar): Single;
  var Outline: TGlyphPath; Glyph: TSkGlyphID;
  begin
    { measured from the letter itself }
    Glyph := UnicharToGlyph(Ord(Letter));
    if (Glyph = 0) or not GlyphOutline(Typeface.Get.Font, Glyph, InSize, Outline) then Exit(From.Ascent);
    Result := BoundsOfPath(Outline).Height;
    { an empty letter tells nothing }
    if Result = 0 then Result := From.Ascent;
  end;

begin
  { heights in fonts go up, here they go down }
  InSize := Canonical(Scale);
  From := Typeface.Get.Font.Metrics(InSize);
  Result := Default(TSkFontMetrics);
  Result.Top := -From.YMax * Scale;
  Result.Ascent := -From.Ascent * Scale;
  Result.Descent := -From.Descent * Scale;
  Result.Bottom := -From.YMin * Scale;
  Result.Leading := From.Leading * Scale;
  Result.AvgCharWidth := From.AverageWidth * Scale;
  Result.MaxCharWidth := From.MaxWidth * Scale;
  Result.XMin := From.XMin * Scale;
  { the largest box that any letter has }
  Result.XMax := From.XMax * Scale;
  { many old fonts do not have these two }
  if From.XHeight = 0 then From.XHeight := HeightOf('x');
  if From.CapHeight = 0 then From.CapHeight := HeightOf('H');
  Result.XHeight := From.XHeight * Scale;
  Result.CapHeight := From.CapHeight * Scale;
  { a table that only fonts with variations have }
  Result.BoundsAreInvalid := not Typeface.Get.Table('fvar').IsEmpty;
  Result.HasUnderline := From.HasUnderline;
  { not every font says where lines go }
  if From.HasUnderline then
  begin
    Result.UnderlinePosition := -From.UnderlineOffset * Scale;
    Result.UnderlineThickness := From.UnderlineThickness * Scale;
  end;
  Result.HasStrikeout := From.HasStrikeout;
  if From.HasStrikeout then
  begin
    Result.StrikeoutPosition := -From.StrikeoutOffset * Scale;
    Result.StrikeoutThickness := From.StrikeoutThickness * Scale;
  end;
end;

end.
