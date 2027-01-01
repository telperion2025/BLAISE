{ skia.image - pictures made of pixels, and smaller versions of them, each half the size of the
  one before. After include/core/SkImage.h, SkSamplingOptions.h, src/image/SkImage_Raster.cpp,
  src/core/SkMipmap.cpp, SkMipmapHQDownSampler.cpp, SkMipmapAccessor.cpp and
  SkSamplingPriv.h of the Skia that is in Chromium 150. Copyright 2012, 2013, 2017, 2020
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here:
  - pixels are four bytes, sRGB and multiplied by alpha;
  - each picture keeps its own smaller versions: there is no cache of them. }
unit skia.image;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.matrix, skia.pixmap, skia.rect;

type
  TSkFilterMode = (kSkFilterNearest, kSkFilterLinear);
  { of the smaller versions: none, the nearest, or between two }
  TSkMipmapMode = (kSkMipmapNone, kSkMipmapNearest, kSkMipmapLinear);

  { how a picture is made larger or smaller }
  TSkSampling = record
    Filter: TSkFilterMode;
    Mipmap: TSkMipmapMode;
    { of four pixels in each direction, by a curve given with B and C }
    IsCubic: Boolean;
    B, C: Single;
    class function Make(AFilter: TSkFilterMode; AMipmap: TSkMipmapMode = kSkMipmapNone): TSkSampling; static;
    class function MakeCubic(AB, AC: Single): TSkSampling; static;
    function IsNearest: Boolean;
    class operator Equal(const X, Y: TSkSampling): Boolean;
  end;

  ISkImage = interface
    ['{0B1E6C0E-0A1D-4C59-8E8D-6B5B0C4B9C11}']
    { no other image has this number }
    function UniqueID: QWord;
    function Bitmap: TSkBitmap;
    function Pixmap: TSkPixmap;
    { a version made smaller Index + 1 times. False if there are not that many }
    function GetLevel(Index: LongInt; out Level: TSkPixmap): Boolean;
  end;

  { which version of a picture to draw }
  TSkMipmapAccessor = record
    Upper, Lower: TSkPixmap;
    { from places in the picture to places in the versions }
    UpperInverse, LowerInverse: TSkMatrix;
    { how much of Lower to take }
    LowerWeight: Single;
    { Inverse leads from what is drawn on to Image }
    constructor Create(const Image: ISkImage; const Inverse: TSkMatrix; Mode: TSkMipmapMode);
  end;

{ the pixels are shared, and may not be changed after }
function SkMakeImage(const Bitmap: TSkBitmap): ISkImage;
{ which version suits so much smaller a size, from 0; -1 for a larger one }
function SkMipmapLevel(ScaleX, ScaleY: Single): Single;

implementation

uses base.threading.worker_pool, libm.singles;

const
  kMask = LongWord($00FF00FF);

type
  TSkImage = class(TInterfacedObject, ISkImage)
  private
    { the picture in full size }
    FBitmap: TSkBitmap;
    { each half as large as the one before }
    FLevels: array of TSkBitmap;
    FHasLevels: Boolean;
    FUniqueID: QWord;
    procedure MakeLevels;
  public
    constructor Create;
    function UniqueID: QWord;
    function Bitmap: TSkBitmap;
    function Pixmap: TSkPixmap;
    function GetLevel(Index: LongInt; out Level: TSkPixmap): Boolean;
  end;

var
  LastImageID: QWord;
  { around the making of smaller versions }
  LevelLock: TPieceLock;

constructor TSkImage.Create;
begin
  inherited Create;
  { tiles that are drawn side by side make pictures as well }
  FUniqueID := InterlockedIncrement64(LastImageID);
end;

function TSkImage.UniqueID: QWord;
begin
  Result := FUniqueID;
end;

{ ---- TSkSampling ------------------------------------------------------------------- }

{ with neighbours mixed or not, and with smaller versions or not }
class function TSkSampling.Make(AFilter: TSkFilterMode; AMipmap: TSkMipmapMode): TSkSampling;
begin
  Result := Default(TSkSampling);
  Result.Filter := AFilter;
  Result.Mipmap := AMipmap;
end;

{ with a curve through four neighbours }
class function TSkSampling.MakeCubic(AB, AC: Single): TSkSampling;
begin
  Result := Default(TSkSampling);
  Result.IsCubic := True;
  Result.B := AB;
  Result.C := AC;
end;

class operator TSkSampling.Equal(const X, Y: TSkSampling): Boolean;
begin
  Result := (X.Filter = Y.Filter) and (X.Mipmap = Y.Mipmap) and (X.IsCubic = Y.IsCubic) and
    { B and C only count where they are used }
    (not X.IsCubic or (X.B = Y.B) and (X.C = Y.C));
end;

function TSkSampling.IsNearest: Boolean;
begin
  Result := not IsCubic and (Filter = kSkFilterNearest) and (Mipmap = kSkMipmapNone);
end;

{ ---- smaller versions -------------------------------------------------------------- }

{ Each pixel is the mean of two, or of three with twice the weight on the middle one where the
  size is odd, in each direction. Red and blue are added up in one number, alpha and green in
  another }
procedure MakeHalf(const Src: TSkPixmap; var Dst: TSkPixmap);
const
  kWeights: array[1..3, 0..2] of LongWord = ((1, 0, 0), (1, 1, 0), (1, 2, 1));
var
  Columns, Rows, Shift, X, Y, I, J: LongInt;
  RB, AG, Weight: LongWord;
  Row: PSkPMColor;
  Lines: array[0..2] of PSkPMColor;

  function TakenOf(Size: LongInt): LongInt;
  begin
    { one pixel, two, or three where it is odd }
    if Size = 1 then
      Result := 1
    else
      Result := 2 + Size and 1;
  end;

begin
  Columns := TakenOf(Src.Width);
  Rows := TakenOf(Src.Height);
  { the weights add up to a power of two }
  Shift := (Columns - 1) + (Rows - 1);
  for Y := 0 to Dst.Height - 1 do
  begin
    for J := 0 to Rows - 1 do
      { two rows of the large one for each row of the small one }
      Lines[J] := Src.Addr32(0, Y * 2 + J);
    Row := Dst.Addr32(0, Y);
    for X := 0 to Dst.Width - 1 do
    begin
      RB := 0;
      AG := 0;
      { the pixels that make up this one }
      for J := 0 to Rows - 1 do
        for I := 0 to Columns - 1 do
        begin
          Weight := kWeights[Rows, J] * kWeights[Columns, I];
          Inc(RB, (Lines[J][I] and kMask) * Weight);
          Inc(AG, (Lines[J][I] shr 8 and kMask) * Weight);
        end;
      Row[X] := (RB shr Shift) and kMask or ((AG shr Shift) and kMask) shl 8;
      { two further for the next one }
      for J := 0 to Rows - 1 do
        Inc(Lines[J], 2);
    end;
  end;
end;

procedure TSkImage.MakeLevels;
var
  Width, Height, Count, I: LongInt;
  Src: TSkPixmap;
begin
  Width := FBitmap.Pixmap.Width;
  Height := FBitmap.Pixmap.Height;
  { a picture that can't get smaller }
  if (Width < 1) or (Height < 1) or ((Width = 1) and (Height = 1)) then
    Exit;
  { down to one pixel }
  Count := BsrDWord(SkMax(Width, Height));
  SetLength(FLevels, Count);
  Src := FBitmap.Pixmap;
  { each from the one before, which is quicker than from the first }
  for I := 0 to Count - 1 do
  begin
    Width := SkMax(1, Width shr 1);
    Height := SkMax(1, Height shr 1);
    FLevels[I].Allocate(Width, Height, Src.Format);
    FLevels[I].Pixmap.IsOpaque := Src.IsOpaque;
    MakeHalf(Src, FLevels[I].Pixmap);
    Src := FLevels[I].Pixmap;
  end;
end;

function TSkImage.Bitmap: TSkBitmap;
begin
  Result := FBitmap;
end;

function TSkImage.Pixmap: TSkPixmap;
begin
  Result := FBitmap.Pixmap;
end;

function TSkImage.GetLevel(Index: LongInt; out Level: TSkPixmap): Boolean;
begin
  { made when somebody asks for the first time }
  if not FHasLevels then
  begin
    LevelLock.Enter;
    { another tile may have made them in the meantime. They are made only once, even if there are none }
    if not FHasLevels then
    begin
      MakeLevels;
      Publish;
      FHasLevels := True;
    end;
    LevelLock.Leave;
  end;
  AfterMark;
  Result := (Index >= 0) and (Index < Length(FLevels));
  if Result then
    Level := FLevels[Index].Pixmap;
end;

{ the bitmap is shared, not copied }
function SkMakeImage(const Bitmap: TSkBitmap): ISkImage;
var
  Image: TSkImage;
begin
  Image := TSkImage.Create;
  Image.FBitmap := Bitmap;
  Result := Image;
end;

function SkMipmapLevel(ScaleX, ScaleY: Single): Single;
var
  Scale: Single;
begin
  { the mean of both directions }
  Scale := Sqrt(Single(ScaleX * ScaleY));
  { not smaller, so the picture itself is best }
  if (Scale >= 1) or (Scale <= 0) or not SkIsFinite(Scale) then
    Exit(-1);
  { each version is half as large, and half a step sharper looks better }
  Result := -Log2F(Scale) - Single(0.5);
  if Result < 0 then
    Result := 0;
end;

constructor TSkMipmapAccessor.Create(const Image: ISkImage; const Inverse: TSkMatrix;
  Mode: TSkMipmapMode);
var
  Base: TSkPixmap;
  Rest: TSkMatrix;
  ScaleX, ScaleY, Level: Single;
  Number: LongInt;

  function ScaleTo(const P: TSkPixmap): TSkMatrix;
  begin
    { how much smaller the version is }
    Result := TSkMatrix.Scale(Single(P.Width) / Base.Width, Single(P.Height) / Base.Height);
  end;

begin
  Base := Image.Pixmap;
  Upper := Base;
  LowerWeight := 0;
  Level := 0;
  if Mode <> kSkMipmapNone then
    { without a scale none can be chosen }
    if not Inverse.DecomposeScale(ScaleX, ScaleY, Rest) then
      Mode := kSkMipmapNone
    else
    begin
      Level := SkMipmapLevel(1 / ScaleX, 1 / ScaleY);
      { the picture is not drawn smaller }
      if Level <= 0 then
      begin
        Mode := kSkMipmapNone;
        Level := 0;
      end;
    end;
  { the nearest one, or the larger of two }
  if Mode = kSkMipmapNearest then
    Number := SkRoundToInt(Level)
  else
    Number := SkFloorToInt(Level);
  { what is below all versions is drawn from the picture itself }
  if (Number > 0) and not Image.GetLevel(Number - 1, Upper) then
  begin
    Upper := Base;
    Mode := kSkMipmapNone;
  end;
  { the smaller one as well, to mix them }
  if (Mode = kSkMipmapLinear) and (Level > Number) and Image.GetLevel(Number, Lower) then
  begin
    LowerWeight := Level - Number;
    LowerInverse := ScaleTo(Lower);
  end;
  UpperInverse := ScaleTo(Upper);
end;

initialization
  LevelLock.Init;

finalization
  LevelLock.Done;
end.
