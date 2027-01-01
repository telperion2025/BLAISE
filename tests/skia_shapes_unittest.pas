{ skia_shapes_unittest - fills and strokes 1,200 random shapes, and draws 300
  gradients of CSS and 300 pictures. Each of their cells has to come out as in Chromium 150's own
  picture of them, to the last bit. The shapes and Chromium's answers come from
  tools/shapes.py.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit skia_shapes_unittest;

{$mode delphi}{$H+}
{$excessprecision off}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blaise.platform, zlib.zutil, skia.rect, skia.matrix, skia.rrect, skia.geometry,
  skia.color, skia.path, skia.pixmap, skia.aaclip, skia.raster_clip, skia.scan_hair, skia.stroke, skia.paint,
  skia.shader, skia.draw, skia.image, cc.paint_image, gfx.geometry, blink.color, blink.gradient, blink.dom,
  blink.computed_style, blink.css_value, blink.css_image_values, blink.css_gradient_image, layout_test_page;

{$I skia_shapes_data.inc}

const
  { a page of 20 by 15 cells, with one shape in each }
  kWidth = 800;
  kHeight = 600;
  kCell = 40;
  kColumns = kWidth div kCell;
  kShapesPerPage = kColumns * (kHeight div kCell);
  { Chromium draws a page in tiles of 256, which share a pixel on each side }
  kTile = 256;
  kTileStep = 254;

type
  { reads the shapes, which are written as text }
  TReader = record
    Text: AnsiString;
    At: LongInt;
    procedure Init(const S: AnsiString);
    function Word: AnsiString;
    function AtEnd: Boolean;
    function Number: Single;
    function PathNumber: Single;
    function Rect: TSkRect;
    function Path: TSkPath;
  end;

procedure TReader.Init(const S: AnsiString);
begin
  Text := S;
  At := 1;
end;

function TReader.AtEnd: Boolean;
begin
  Result := At > Length(Text);
end;

function TReader.Word: AnsiString;
var
  Start: LongInt;
begin
  Start := At;
  while (At <= Length(Text)) and (Text[At] <> ' ') do
    Inc(At);
  Result := Copy(Text, Start, At - Start);
  Inc(At);
end;

{ a number that stands alone }
function TReader.Number: Single;
var
  Error: LongInt;
begin
  Val(Word, Result, Error);
  EXPECT_EQ(0, Error);
end;

{ a number in a path or a transform, which Blink adds up in floats }
function TReader.PathNumber: Single;
var
  S: AnsiString;
  I, First, Point: LongInt;
  Scale, Decimals: Single;
begin
  S := Word;
  First := 1;
  if S[1] = '-' then
    First := 2;
  Point := Pos('.', S);
  if Point = 0 then
    Point := Length(S) + 1;
  Result := 0;
  Scale := 1;
  for I := Point - 1 downto First do
  begin
    Result := Result + Scale * Single(Ord(S[I]) - Ord('0'));
    Scale := Scale * Single(10);
  end;
  Decimals := 0;
  Scale := 1;
  for I := Point + 1 to Length(S) do
  begin
    Scale := Scale * Single(0.1);
    Decimals := Decimals + Single(Ord(S[I]) - Ord('0')) * Scale;
  end;
  Result := Result + Decimals;
  if First = 2 then
    Result := -Result;
end;

{ left, top, width and height }
function TReader.Rect: TSkRect;
var
  X, Y, W: Single;
begin
  X := Number;
  Y := Number;
  W := Number;
  Result := TSkRect.MakeXYWH(X, Y, W, Number);
end;

{ a path as SVG writes it, up to a semicolon }
function TReader.Path: TSkPath;
var
  B: TSkPathBuilder;
  P: array[0..5] of Single;
  Command: AnsiString;
  I, Count: LongInt;
begin
  repeat
    Command := Word;
    { how many numbers belong to the letter }
    Count := 2;
    case Command[1] of
      'Q': Count := 4;
      'C': Count := 6;
      'Z': Count := 0;
      ';': Break;
    end;
    for I := 0 to Count - 1 do
      P[I] := PathNumber;
    case Command[1] of
      'M': B.MoveTo(P[0], P[1]);
      'L': B.LineTo(P[0], P[1]);
      'Q': B.QuadTo(P[0], P[1], P[2], P[3]);
      'C': B.CubicTo(P[0], P[1], P[2], P[3], P[4], P[5]);
    else
      B.Close;
    end;
  until False;
  Result := B.Snapshot;
end;

{ reads what the shape is and how it is to be painted, and then draws it }
procedure DrawShape(D: TSkDraw; Clip: TSkRasterClip; const Shape: AnsiString);
var
  R: TReader;
  Command: AnsiString;
  Path, ClipPath: TSkPath;
  Paint: TSkPaint;
  Rect: TSkRect;
  M: array[0..5] of Single;
  Dashes: array of Single;
  I: LongInt;
  IsRect: Boolean;
begin
  D.Clip := @Clip;
  Paint := Default(TSkPaint);
  Paint.AntiAlias := True;
  IsRect := False;
  R.Init(Shape);
  { the first word is what Chromium has drawn }
  R.Word;
  while not R.AtEnd do
  begin
    Command := R.Word;
    case Command[1] of
      'R':
        begin
          IsRect := True;
          Rect := R.Rect;
        end;
      'Q':
        begin
          Rect := R.Rect;
          M[0] := R.Number;
          Path := TSkPath.MakeRRect(TSkRRect.MakeRectXY(Rect, M[0], R.Number), kSkPathCW, 0);
        end;
      'O':
        begin
          for I := 0 to 3 do
            M[I] := R.Number;
          Path := TSkPath.MakeOval(TSkRect.MakeXYWH(M[0] - M[2], M[1] - M[3], M[2] * 2, M[3] * 2));
        end;
      'W': Path := R.Path;
      'E':
        begin
          Path := R.Path;
          Path.FillType := kSkEvenOdd;
        end;
      'N': Paint.AntiAlias := False;
      'T':
        begin
          for I := 0 to 5 do
            M[I] := R.PathNumber;
          D.CTM.PreConcat(TSkMatrix.MakeAll(M[0], M[2], M[4], M[1], M[3], M[5], 0, 0, 1));
        end;
      'K':
        begin
          ClipPath := R.Path;
          { Blink cuts off at the box around the path too }
          Clip.Op(TSkRect.Make(ClipPath.TightBounds.RoundOut), D.CTM, kSkClipIntersect, True);
          Clip.Op(ClipPath, D.CTM, kSkClipIntersect, True);
        end;
      'F', 'S':
        begin
          Paint.Color.R := R.Number * Single(1 / 255);
          Paint.Color.G := R.Number * Single(1 / 255);
          Paint.Color.B := R.Number * Single(1 / 255);
          Paint.Color.A := R.Number;
          if Command = 'F' then
            Continue;
          Paint.Style := kSkStroke;
          Paint.StrokeWidth := R.Number;
          Paint.StrokeCap := TSkStrokeCap(Trunc(R.Number));
          Paint.StrokeJoin := TSkStrokeJoin(Trunc(R.Number));
          Paint.StrokeMiter := R.Number;
          if not R.AtEnd then
          begin
            SetLength(Dashes, Trunc(R.Number));
            for I := 0 to High(Dashes) do
              Dashes[I] := R.Number;
            Paint.Dash.Init(Dashes, R.Number);
          end;
          if Paint.AntiAlias or (Paint.StrokeWidth >= 1) then
            Continue;
          { a thin line without smoothing might vanish: Chromium does this instead }
          if (Paint.StrokeCap = kSkButtCap) and (Paint.StrokeJoin = kSkMiterJoin) then
          begin
            Paint.Color.A := Paint.Color.A * Paint.StrokeWidth;
            Paint.StrokeWidth := 0;
          end
          else
            Paint.AntiAlias := True;
        end;
    end;
  end;
  if IsRect then
    D.DrawRect(Rect, Paint)
  else
    D.DrawPath(Path, Paint);
end;

var
  Shaders: array[0..High(kGradients)] of ISkShader;

{ one page of them }
procedure DrawShapes(const D: TSkDraw; const Clip: TSkRasterClip; First: LongInt);
var I: LongInt;
begin
  for I := First to First + kShapesPerPage - 1 do
    DrawShape(D, Clip, kShapes[I]);
end;

{ all gradients fit on one page }
procedure DrawGradients(const D: TSkDraw; const Clip: TSkRasterClip; First: LongInt);
var
  I: LongInt;
  Paint: TSkPaint;
begin
  Paint := Default(TSkPaint);
  Paint.AntiAlias := True;
  { so that the steps between the colors cannot be seen }
  Paint.Dither := True;
  Paint.Color.A := 1;
  for I := 0 to High(kGradients) do
  begin
    Paint.Shader := Shaders[I];
    D.DrawRect(TSkRect.MakeXYWH(I mod kColumns * kCell + 1, I div kColumns * kCell + 1, kCell - 2, kCell - 2), Paint);
  end;
end;

{ random dots or stripes of colour, with holes or without }
function MakePicture(Seed: LongWord; IsSmooth, HasHoles: Boolean; Width, Height: LongInt): TPaintImage;
var
  B: TSkBitmap;
  State, Pixel: LongWord;
  X, Y, C: LongInt;
begin
  B.Allocate(Width, Height);
  State := Seed;
  for Y := 0 to Height - 1 do
    for X := 0 to Width - 1 do
    begin
      { always the same numbers, for Chromium has the same pictures }
      State := LongWord(QWord(State) * 1103515245 + 12345);
      Pixel := $FF000000;
      for C := 0 to 2 do
        if IsSmooth then
          Pixel := Pixel or LongWord(Abs((X * (C + LongInt(Seed mod 7)) * 5 + Y * (LongInt(Seed mod 5) + 1) * 9 +
            C * 90) mod 510 - 255)) shl (16 - 8 * C)
        else
          Pixel := Pixel or (State shr (8 + 8 * C) and 255) shl (16 - 8 * C);
      if HasHoles and (State shr 20 and 3 = 0) then
        Pixel := 0;
      B.Pixmap.Addr32(X, Y)^ := Pixel;
    end;
  Result := TPixelPaintImage.Create(SkMakeImage(B));
end;

var
  Pictures: array[0..High(kPictures)] of TPaintImage;

{ a part of each picture, made larger or smaller }
procedure DrawPictures(const D: TSkDraw; const Clip: TSkRasterClip; First: LongInt);
const
  kQualities: array[Boolean] of TFilterQuality = (kFilterMedium, kFilterNone);
var
  I, J: LongInt;
  R: TReader;
  N: array[0..9] of Single;
  Paint: TSkPaint;
  Draw: TSkDraw;
begin
  Draw := D;
  Paint := Default(TSkPaint);
  Paint.AntiAlias := True;
  Paint.Color.A := 1;
  for I := 0 to High(kPictures) do
  begin
    R.Init(Copy(kPictures[I], 10, MaxInt));
    for J := 0 to High(N) do
      N[J] := R.Number;
    { each is made only once, although it is drawn in several tiles }
    if Pictures[I] = nil then
      Pictures[I] := MakePicture(Trunc(N[0]), N[1] = 1, N[2] = 1, Trunc(N[3]), Trunc(N[4]));
    DrawPaintImageRect(Draw, Pictures[I], TSkRect.MakeWH(N[3], N[4]), TSkRect.MakeXYWH(N[5], N[6], N[7], N[8]),
      kQualities[N[9] = 1], Paint, True);
  end;
end;

type
  TDrawCells = procedure(const D: TSkDraw; const Clip: TSkRasterClip; First: LongInt);

{ draws the page in tiles, as Chromium does }
procedure DrawPage(const Page: TSkPixmap; Draw: TDrawCells; First: LongInt);
var
  Bitmap: TSkBitmap;
  D: TSkDraw;
  Clip: TSkRasterClip;
  X, Y, Left, Top: LongInt;
begin
  Top := 0;
  while Top < kHeight - 2 do
  begin
    Left := 0;
    while Left < kWidth - 2 do
    begin
      Bitmap.Allocate(SkMin(kTile, kWidth - Left), SkMin(kTile, kHeight - Top));
      Bitmap.Pixmap.Erase($FFFFFFFF);
      D := Default(TSkDraw);
      D.Dst := Bitmap.Pixmap;
      D.CTM := TSkMatrix.Translate(-Left, -Top);
      Clip := TSkRasterClip.Make(D.Dst.Bounds);
      D.Clip := @Clip;
      Draw(D, Clip, First);
      { the first line belongs to the tile above, and the first column to the one on the left }
      for Y := Ord(Top > 0) to D.Dst.Height - 1 do
      begin
        X := Ord(Left > 0);
        Move(D.Dst.Addr32(X, Y)^, Page.Addr32(Left + X, Top + Y)^, (D.Dst.Width - X) * 4);
      end;
      Inc(Left, kTileStep);
    end;
    Inc(Top, kTileStep);
  end;
end;

{ a number for all the pixels of the cell; one other pixel makes another number }
function CellCrc(const Page: TSkPixmap; Cell: LongInt): LongWord;
var
  X, Y, Left, Top: LongInt;
  Pixel: LongWord;
  RGB: array[0..2] of Byte;
begin
  Result := 0;
  Left := Cell mod kColumns * kCell;
  Top := Cell div kColumns * kCell;
  for Y := Top to Top + kCell - 1 do
    for X := Left to Left + kCell - 1 do
    begin
      Pixel := Page.Addr32(X, Y)^;
      RGB[0] := Byte(Pixel shr 16);
      RGB[1] := Byte(Pixel shr 8);
      RGB[2] := Byte(Pixel);
      Result := crc32(Result, @RGB[0], 3);
    end;
end;

{ the line begins with the number from Chromium }
procedure CheckCell(const Page: TSkPixmap; Cell: LongInt; const Line: AnsiString);
begin
  EXPECT_TRUE(LowerCase(IntToHex(CellCrc(Page, Cell), 8)) = Copy(Line, 1, 8), Line);
end;

procedure SameAsChromium;
var
  Page: TSkBitmap;
  First, I: LongInt;
begin
  Page.Allocate(kWidth, kHeight);
  First := 0;
  while First < Length(kShapes) do
  begin
    DrawPage(Page.Pixmap, DrawShapes, First);
    for I := 0 to kShapesPerPage - 1 do
      CheckCell(Page.Pixmap, I, kShapes[First + I]);
    Inc(First, kShapesPerPage);
  end;
end;

{ the style sheet reads the gradients, as in a real page }
procedure GradientsSameAsChromium;
var
  Page: TSkBitmap;
  Html: UnicodeString;
  I, X, Y: LongInt;
  Style: TComputedStyle;
  Value: TCSSValue;
  Gradient: TGradient;
begin
  Html := '<body style="color:#0a7">';
  for I := 0 to High(kGradients) do
    Html := Html + '<div id="g' + UnicodeString(IntToStr(I)) + '" style="background:' +
      UnicodeString(Copy(kGradients[I], 10, MaxInt)) + '"></div>';
  LoadPage(Html);
  for I := 0 to High(kGradients) do
  begin
    X := I mod kColumns * kCell + 1;
    Y := I div kColumns * kCell + 1;
    Style := TComputedStyle(GetElementById('g' + UnicodeString(IntToStr(I))).Style);
    Value := Style.BackgroundImage;
    { there may be several pictures behind each other }
    if Value is TCSSValueList then
      Value := TCSSValueList(Value)[0];
    Shaders[I] := nil;
    EXPECT_TRUE(Value is TCSSGradientValue, kGradients[I]);
    if not (Value is TCSSGradientValue) then
      Exit;
    Gradient := CreateCSSGradient(TCSSGradientValue(Value), TSizeF.Create(kCell - 2, kCell - 2), Style.CurrentColor, 1);
    Shaders[I] := Gradient.CreateShader(TSkMatrix.Translate(X, Y));
    Gradient.Free;
  end;
  Page.Allocate(kWidth, kHeight);
  DrawPage(Page.Pixmap, DrawGradients, 0);
  for I := 0 to High(kGradients) do
  begin
    CheckCell(Page.Pixmap, I, kGradients[I]);
    Shaders[I] := nil;
  end;
end;

{ the pictures of the page, each compared by its number }
procedure PicturesSameAsChromium;
var
  Page: TSkBitmap;
  I: LongInt;
begin
  Page.Allocate(kWidth, kHeight);
  DrawPage(Page.Pixmap, DrawPictures, 0);
  for I := 0 to High(kPictures) do
  begin
    CheckCell(Page.Pixmap, I, kPictures[I]);
    FreeAndNil(Pictures[I]);
  end;
end;

procedure RegisterTests;
begin
  TEST('SkiaShapesTest', 'GradientsSameAsChromium', GradientsSameAsChromium);
  TEST('SkiaShapesTest', 'PicturesSameAsChromium', PicturesSameAsChromium);
  TEST('SkiaShapesTest', 'SameAsChromium', SameAsChromium);
end;

end.
