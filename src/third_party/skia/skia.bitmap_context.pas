{ skia.bitmap_context - the short way to the colours of a picture that is only moved and
  scaled: places are counted in fractions of 65536, and four pixels are mixed in steps of a
  sixteenth. After src/core/SkBitmapProcState.h, .cpp, SkBitmapProcState_matrixProcs.cpp,
  src/opts/SkBitmapProcState_opts.h and src/shaders/SkBitmapProcShader.cpp of the Skia that
  is in Chromium 150. Copyright 2007, 2008 The Android Open Source Project, 2011, 2013, 2015
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here: as on an Intel processor a picture that is also turned is not drawn
  this way, but with skia.raster_pipeline. On ARM Chromium does draw it so. }
unit skia.bitmap_context;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.image, skia.matrix, skia.shader;

{ Inverse leads from what is drawn on to the picture, and only moves and scales. Sampling is
  neither cubic nor between two versions, Tile not kSkTileDecal }
function SkCreateBitmapContext(const Image: ISkImage; const Inverse: TSkMatrix; Tile: TSkTileMode;
  const Sampling: TSkSampling; PaintAlpha: Byte): TSkShaderContext;

implementation

uses skia.pixmap, skia.rect;

const
  kOne = 65536;
  { places worked out in one go. Each starts anew from the matrix }
  kFilterSpan = 127;
  kNearestSpan = 254;

type
  { fractions of 2 ** 32 }
  TFixed64 = Int64;

  { a colour between two pixels: both numbers, and sixteenths of the second }
  TBetween = record
    First, Second, Weight: LongWord;
  end;

  { how a row is drawn: the same colour all along; pixels one after the other, starting again
    at the end; the nearest pixels; mixed }
  TRowKind = (rkOneColumn, rkRepeated, rkNearestOpaque, rkMoved, rkNearest, rkMixed);

  TSkBitmapContext = class(TSkShaderContext)
  private
    { for the pixels to stay }
    FImage: ISkImage;
    FPixmap: TSkPixmap;
    FInverse: TSkMatrix;
    FTile: TSkTileMode;
    FKind: TRowKind;
    FIsMixed: Boolean;
    FStep: TFixed64;
    { a pixel, or one part of the size when places run from 0 to 1 }
    FOneX, FOneY: TSkFixed;
    { from 1 to 256 }
    FAlphaScale: LongWord;
    { rkRepeated: how far it is moved }
    FMoveX, FMoveY: LongInt;
    { where the first pixel of a row lies in the picture }
    procedure MapStart(X, Y: LongInt; out FX, FY: TFixed64);
    { what is beyond the picture: repeated, turned round, or its edge }
    function TileOf(F: TSkFixed; Max: LongInt): LongInt;
    function BetweenOf(F: TSkFixed; Max: LongInt; One: TSkFixed): TBetween;
    { one way for each kind, the simple ones faster }
    procedure FillOneColumn(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
    procedure FillRepeated(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
    procedure FillNearestOpaque(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
    procedure FillMoved(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
    procedure FillNearest(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
    procedure FillMixed(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
  public
    procedure ShadeSpan(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt); override;
  end;

{ numbers that are too large stay at the largest one }
function ToFixed64(X: Single): TFixed64;
const
  kScale: Single = 4294967296;
  kMost: Single = 9223371487098961920;
begin
  { 32 bits for the fraction, so that even a long row stays exact }
  X := X * kScale;
  if X >= kMost then
    Result := 9223371487098961920
  else if X <= -kMost then
    Result := -9223371487098961920
  else
    Result := Trunc(X);
end;

{ to a fraction of 65536 }
function ToFixed(X: TFixed64): TSkFixed; inline;
begin
  Result := LongInt(SarInt64(X, 16));
end;

{ the whole number below it }
function IntOf(X: TFixed64): LongInt; inline;
begin
  Result := LongInt(SarInt64(X, 32));
end;

{ to a fraction of 65536, and at most that of 32767 }
function ToFixedWithin(X: TFixed64): TSkFixed; inline;
begin
  if SarInt64(X, 32) >= 32767 then
    X := Int64(32767) shl 32;
  if SarInt64(X, 32) <= -32768 then
    X := -Int64(32768) shl 32;
  Result := ToFixed(X);
end;

{ beyond the edge the last pixel goes on }
function Pin(X, Max: LongInt): LongInt; inline;
begin
  if X < 0 then
    Result := 0
  else if X > Max then
    Result := Max
  else
    Result := X;
end;

{ as in a row of copies }
function Modulo(X, N: LongInt): LongInt; inline;
begin
  Result := X mod N;
  if Result < 0 then
    Inc(Result, N);
end;

{ in a row of copies of which every other one is turned round }
function Mirrored(X, N: LongInt): LongInt; inline;
begin
  Result := Modulo(X, 2 * N);
  if Result >= N then
    Result := 2 * N - 1 - Result;
end;

{ the start of a row, half a pixel before the middle of the first one when colours are mixed }
procedure TSkBitmapContext.MapStart(X, Y: LongInt; out FX, FY: TFixed64);
var
  P: TSkPoint;
  BiasX, BiasY: TSkFixed;
begin
  { from the middle of the pixel that is drawn to a place in the picture }
  P := FInverse.MapPoint(Single(X) + Single(0.5), Single(Y) + Single(0.5));
  { a tiny bit less than a whole number belongs to the pixel before }
  BiasX := 1;
  BiasY := 1;
  if FIsMixed then
  begin
    BiasX := FOneX shr 1;
    BiasY := FOneY shr 1;
  end;
  FX := ToFixed64(P.X) - Int64(BiasX) shl 16;
  FY := ToFixed64(P.Y) - Int64(BiasY) shl 16;
end;

{ which pixel of the picture a place is in }
function TSkBitmapContext.TileOf(F: TSkFixed; Max: LongInt): LongInt;
begin
  case FTile of
    { places are counted in pixels here, but as parts of the picture for the others }
    kSkTileClamp:
      Exit(Pin(SarLongint(F, 16), Max));
    kSkTileMirror:
      { every other copy runs backwards }
      F := F xor SarLongint(LongInt(LongWord(F) shl 15), 31);
  end;
  { the fraction times the size }
  Result := LongWord((F and $FFFF) * (Max + 1)) shr 16;
end;

{ the two neighbours and how near the second one is }
function TSkBitmapContext.BetweenOf(F: TSkFixed; Max: LongInt; One: TSkFixed): TBetween;
begin
  { fourteen bits are kept of each, so what is beyond that runs into the others }
  Result.First := LongWord(TileOf(F, Max)) and $3FFF;
  Result.Second := LongWord(TileOf(LongInt(F + One), Max)) and $3FFF;
  if FTile <> kSkTileClamp then
    F := LongInt((F and $FFFF) * (Max + 1));
  Result.Weight := SarLongint(F, 12) and 15;
end;

{ the picture is one pixel wide, so a row has a single colour }
procedure TSkBitmapContext.FillOneColumn(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  FX, FY: TFixed64;
  Row, Height: LongInt;
  V: TBetween;
  Color: TSkPMColor;
  A, B: PSkPMColor;
  RB, AG: LongWord;
const
  kMask = LongWord($00FF00FF);
begin
  Height := FPixmap.Height;
  MapStart(X, Y, FX, FY);
  { between two rows }
  if FIsMixed then
  begin
    V := BetweenOf(ToFixedWithin(FY), Height - 1, FOneY);
    A := FPixmap.Addr32(0, V.First);
    B := FPixmap.Addr32(0, V.Second);
    { red and blue in one number, alpha and green in another, so two are worked out at once }
    RB := (A^ and kMask) * (256 - 16 * V.Weight) + (B^ and kMask) * (16 * V.Weight);
    AG := (A^ shr 8 and kMask) * (256 - 16 * V.Weight) + (B^ shr 8 and kMask) * (16 * V.Weight);
    Color := (RB shr 8) and kMask or AG and not kMask;
  end
  else
  begin
    { places have to be turned into rows the same way as elsewhere, or rounding would
      differ }
    if FInverse.IsTranslate then
      Row := FMoveY + Y
    else if FTile <> kSkTileClamp then
      Row := IntOf(FY * Height)
    else
      Row := IntOf(FY);
    { the one row that all of it comes from }
    case FTile of
      kSkTileClamp: Row := Pin(Row, Height - 1);
      kSkTileRepeat: Row := Modulo(Row, Height);
    else
      Row := Mirrored(Row, Height);
    end;
    Color := FPixmap.Addr32(0, Row)^;
  end;
  { the opacity of the paint }
  if FAlphaScale < 256 then
    Color := SkAlphaMulQ(Color, FAlphaScale);
  SkMemSet32(Dst, Color, Count);
end;

{ a tile at whole pixels can be copied }
procedure TSkBitmapContext.FillRepeated(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  Row: PSkPMColor;
  N: LongInt;
begin
  Row := FPixmap.Addr32(0, Modulo(FMoveY + Y, FPixmap.Height));
  X := Modulo(FMoveX + X, FPixmap.Width);
  while Count > 0 do
  begin
    { from here to the right side of the tile }
    N := SkMin(FPixmap.Width - X, Count);
    Move(Row[X], Dst^, N * 4);
    Dec(Count, N);
    Inc(Dst, N);
    { and again from its left side }
    X := 0;
  end;
end;

{ the shortest loop, as this is the most common case }
procedure TSkBitmapContext.FillNearestOpaque(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  FX, FY: TFixed64;
  I, MaxX: LongInt;
  Row: PSkPMColor;
begin
  MapStart(X, Y, FX, FY);
  MaxX := FPixmap.Width - 1;
  { all in one row, as nothing is turned }
  Row := FPixmap.Addr32(0, Pin(IntOf(FY), FPixmap.Height - 1));
  for I := 0 to Count - 1 do
  begin
    Dst[I] := Row[Pin(IntOf(FX), MaxX)];
    Inc(FX, FStep);
  end;
end;

{ by whole pixels }
procedure TSkBitmapContext.FillMoved(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  FX, FY: TFixed64;
  I, Width, Column, Line: LongInt;
  Row: PSkPMColor;
begin
  MapStart(X, Y, FX, FY);
  Width := FPixmap.Width;
  Column := IntOf(FX);
  Line := IntOf(FY);
  { only the row has to be found for the first pixel }
  case FTile of
    kSkTileClamp: Line := Pin(Line, FPixmap.Height - 1);
    kSkTileRepeat: Line := Modulo(Line, FPixmap.Height);
  else
    Line := Mirrored(Line, FPixmap.Height);
  end;
  Row := FPixmap.Addr32(0, Line);
  { one after the other, as nothing is stretched }
  for I := 0 to Count - 1 do
  begin
    case FTile of
      kSkTileClamp: Dst[I] := Row[Pin(Column + I, Width - 1)];
      kSkTileRepeat: Dst[I] := Row[Modulo(Column + I, Width)];
    else
      Dst[I] := Row[Mirrored(Column + I, Width)];
    end;
    { the opacity of the paint, which may be all }
    Dst[I] := SkAlphaMulQ(Dst[I], FAlphaScale);
  end;
end;

{ the pixel that is nearest, whatever the matrix does along the row }
procedure TSkBitmapContext.FillNearest(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  FX, FY: TFixed64;
  Start, Step: TSkFixed;
  Last: Int64;
  I, MaxX: LongInt;
  Row: PSkPMColor;
begin
  MapStart(X, Y, FX, FY);
  Row := FPixmap.Addr32(0, TileOf(ToFixed(FY), FPixmap.Height - 1));
  MaxX := FPixmap.Width - 1;
  { with the edge going on, the middle of the picture needs no checks }
  if (FTile = kSkTileClamp) and (MaxX > 0) then
  begin
    Start := ToFixed(FX);
    Step := ToFixed(FStep);
    { all within the picture: with fewer digits, then }
    if (Step > kOne div 256) and (LongWord(SarLongint(Start, 16)) < LongWord(MaxX)) then
    begin
      { is the last pixel still within the picture? }
      Last := Start + Int64(Step) * (Count - 1);
      if (Last <= High(LongInt)) and (Last shr 16 < MaxX) then
      begin
        for I := 0 to Count - 1 do
        begin
          Dst[I] := SkAlphaMulQ(Row[(Start shr 16) and $FFFF], FAlphaScale);
          Inc(Start, Step);
        end;
        Exit;
      end;
    end;
  end;
  { the slow way asks for each place }
  for I := 0 to Count - 1 do
  begin
    Dst[I] := SkAlphaMulQ(Row[TileOf(ToFixed(FX), MaxX)], FAlphaScale);
    Inc(FX, FStep);
  end;
end;

{ four pixels for each one, mixed by how near they are }
procedure TSkBitmapContext.FillMixed(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
const
  kMask = LongWord($00FF00FF);
var
  FX, FY: TFixed64;
  F: TSkFixed;
  I, MaxX: LongInt;
  V, H: TBetween;
  Top, Bottom: PSkPMColor;
  A, B, C, D, RB, AG: LongWord;
  IsInside: Boolean;
begin
  { where the first one lies }
  MapStart(X, Y, FX, FY);
  { the rows are the same for all of them }
  V := BetweenOf(ToFixedWithin(FY), FPixmap.Height - 1, FOneY);
  Top := FPixmap.Addr32(0, V.First);
  Bottom := FPixmap.Addr32(0, V.Second);
  MaxX := FPixmap.Width - 1;
  { if both ends are within the picture, all between them is }
  IsInside := (FTile = kSkTileClamp) and (LongWord(IntOf(FX)) < LongWord(MaxX)) and
    (LongWord(IntOf(FX + FStep * (Count - 1))) < LongWord(MaxX));
  for I := 0 to Count - 1 do
  begin
    { a number with 16 bits behind the point }
    F := ToFixedWithin(FX);
    if IsInside then
    begin
      H.First := F shr 16;
      H.Second := H.First + 1;
      { four bits are enough to say how near it is }
      H.Weight := (F shr 12) and 15;
    end
    else
      H := BetweenOf(F, MaxX, FOneX);
    { the four around the place }
    A := Top[H.First];
    B := Top[H.Second];
    C := Bottom[H.First];
    D := Bottom[H.Second];
    { no part goes beyond its sixteen bits: 255 times 256 at most }
    RB := ((A and kMask) * (16 - H.Weight) + (B and kMask) * H.Weight) * (16 - V.Weight)
      + ((C and kMask) * (16 - H.Weight) + (D and kMask) * H.Weight) * V.Weight;
    AG := ((A shr 8 and kMask) * (16 - H.Weight) + (B shr 8 and kMask) * H.Weight) * (16 - V.Weight)
      + ((C shr 8 and kMask) * (16 - H.Weight) + (D shr 8 and kMask) * H.Weight) * V.Weight;
    RB := (RB shr 8) and kMask or AG and not kMask;
    if FAlphaScale < 256 then
      RB := SkAlphaMulQ(RB, FAlphaScale);
    Dst[I] := RB;
    Inc(FX, FStep);
  end;
end;

{ long rows are cut into pieces, each with a start of its own, as rounding would show
  otherwise }
procedure TSkBitmapContext.ShadeSpan(X, Y: LongInt; Dst: PSkPMColor; Count: LongInt);
var
  N, Most: LongInt;
begin
  case FKind of
    rkOneColumn: FillOneColumn(X, Y, Dst, Count);
    rkRepeated: FillRepeated(X, Y, Dst, Count);
    rkNearestOpaque: FillNearestOpaque(X, Y, Dst, Count);
  else
    Most := kNearestSpan;
    if FIsMixed then
      Most := kFilterSpan;
    while Count > 0 do
    begin
      N := SkMin(Count, Most);
      case FKind of
        rkMoved: FillMoved(X, Y, Dst, N);
        rkNearest: FillNearest(X, Y, Dst, N);
      else
        FillMixed(X, Y, Dst, N);
      end;
      Dec(Count, N);
      Inc(X, N);
      Inc(Dst, N);
    end;
  end;
end;

{ by whole pixels, or nearly }
function IsMovedByPixels(const M: TSkMatrix): Boolean;
const
  kTolerance: Single = 1 / 256;
begin
  Result := M.IsTranslate and SkNearlyEqual(M.TransX, SkRound(M.TransX), kTolerance)
    and SkNearlyEqual(M.TransY, SkRound(M.TransY), kTolerance);
end;

{ chooses how a picture is read for this matrix }
function SkCreateBitmapContext(const Image: ISkImage; const Inverse: TSkMatrix; Tile: TSkTileMode;
  const Sampling: TSkSampling; PaintAlpha: Byte): TSkShaderContext;
const
  kTolerance: Single = 1 / 32768;
var
  C: TSkBitmapContext;
  Access: TSkMipmapAccessor;
  Forward: TSkMatrix;
  FX, FY: TFixed64;
  ByPixels: Boolean;
begin
  C := TSkBitmapContext.Create;
  Result := C;
  { a smaller version of the picture if it is drawn much smaller }
  Access := TSkMipmapAccessor.Create(Image, Inverse, Sampling.Mipmap);
  C.FImage := Image;
  C.FPixmap := Access.Upper;
  C.FInverse := TSkMatrix.Concat(Access.UpperInverse, Inverse);
  C.FTile := Tile;
  { only then can a row be copied without looking at what is below it }
  C.IsOpaque := C.FPixmap.IsOpaque and (PaintAlpha = 255);
  C.FAlphaScale := LongWord(PaintAlpha) + 1;
  C.FIsMixed := Sampling.Filter = kSkFilterLinear;

  { decides about the faster ways }
  ByPixels := IsMovedByPixels(C.FInverse);
  if not ByPixels then
  begin
    { the size of the picture is 1, unless its edge goes on }
    if Tile <> kSkTileClamp then
      C.FInverse.PostIDiv(C.FPixmap.Width, C.FPixmap.Height);
    { a scale so near to 1 that it is only a rounding error is dropped }
    if not C.FInverse.IsTranslate and C.FInverse.Invert(Forward)
      and SkNearlyZero(Forward.ScaleX - 1, kTolerance)
      and SkNearlyZero(Forward.ScaleY - 1, kTolerance) then
      C.FInverse := TSkMatrix.Translate(-Forward.TransX, -Forward.TransY);
    ByPixels := IsMovedByPixels(C.FInverse);
  end;
  { sizes with more than fourteen bits do not fit into TBetween }
  if ByPixels or ((C.FPixmap.Width or C.FPixmap.Height) and not $3FFF <> 0) then
    C.FIsMixed := False;

  { how far it goes on in the picture for each pixel }
  C.FStep := ToFixed64(C.FInverse.ScaleX);
  C.FOneX := kOne;
  C.FOneY := kOne;
  if Tile <> kSkTileClamp then
  begin
    C.FOneX := kOne div C.FPixmap.Width;
    C.FOneY := kOne div C.FPixmap.Height;
  end;

  { the usual way, and then the shorter ones where they fit }
  if C.FIsMixed then
    C.FKind := rkMixed
  else if C.FInverse.IsTranslate then
    C.FKind := rkMoved
  else
    C.FKind := rkNearest;
  if (C.FAlphaScale = 256) and not C.FIsMixed and (Tile = kSkTileClamp) then
    C.FKind := rkNearestOpaque
  else if C.FPixmap.Width = 1 then
    C.FKind := rkOneColumn
  else if (C.FAlphaScale = 256) and (C.FKind = rkMoved) and (Tile = kSkTileRepeat) then
    C.FKind := rkRepeated;
  { only the distance counts for these }
  if (C.FKind in [rkOneColumn, rkRepeated]) and not C.FIsMixed and C.FInverse.IsTranslate then
  begin
    C.MapStart(0, 0, FX, FY);
    C.FMoveX := IntOf(FX);
    C.FMoveY := IntOf(FY);
  end;
end;

end.
