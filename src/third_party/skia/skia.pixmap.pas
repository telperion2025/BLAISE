{ skia.pixmap - the pixels themselves, and what is done with their colours: four bytes for
  each, blue first in memory, already multiplied by alpha. After include/core/SkPixmap.h,
  src/core/SkColorPriv.h, SkColorData.h and SkBlitRow_D32.cpp and src/opts/SkBlitRow_opts.h
  of the Skia that is in Chromium 150. Copyright 2006, 2015 The Android Open Source Project.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - pixels are of this one kind, or one byte each that says how much is covered. }
unit skia.pixmap;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses skia.rect, skia.color;

type
  { $AARRGGBB, red, green and blue multiplied by alpha }
  TSkPMColor = LongWord;
  PSkPMColor = ^TSkPMColor;
  { colours; one byte of coverage; or colours again, for pixels that Skia keeps with red first.
    They are kept the same way here, but their colours are not worked out by the short ways }
  TSkPixelFormat = (kSkN32, kSkA8, kSkRGBA);

  PSkPixmap = ^TSkPixmap;
  { pixels that belong to something else }
  TSkPixmap = record
    Pixels: PByte;
    Width, Height, RowBytes: LongInt;
    Format: TSkPixelFormat;
    { nothing shines through }
    IsOpaque: Boolean;
    function Addr32(X, Y: LongInt): PSkPMColor; inline;
    function Addr8(X, Y: LongInt): PByte; inline;
    function Bounds: TSkIRect; inline;
    procedure Erase(Color: TSkPMColor);
    { a part of it, which has to be within }
    function Subset(const R: TSkIRect): TSkPixmap;
  end;

  { memory for pixels, given back when nobody has it any more }
  ISkStorage = interface
    ['{5D0C8B4E-3A57-4B1B-9A3C-7E1D2F60A914}']
    function Address: PByte;
  end;

  { pixels of its own. Copies share them }
  PSkBitmap = ^TSkBitmap;
  TSkBitmap = record
  private
    FStorage: ISkStorage;
  public
    Pixmap: TSkPixmap;
    { all of it transparent }
    procedure Allocate(Width, Height: LongInt; Format: TSkPixelFormat = kSkN32);
    function IsEmpty: Boolean; inline;
  end;

  { a row of colours over another. Alpha is for the whole row }
  TSkBlitRowProc = procedure(Dst, Src: PSkPMColor; Count: LongInt; Alpha: Byte);

function SkMulDiv255Round(A, B: LongWord): LongWord; inline;
function SkPreMultiplyColor(Color: TSkColor): TSkPMColor;
{ Scale from 0 to 256 }
function SkAlphaMulQ(Color: TSkPMColor; Scale: LongWord): TSkPMColor; inline;
function SkPMSrcOver(Src, Dst: TSkPMColor): TSkPMColor; inline;
{ between the two: at 256 Src }
function SkPMLerp(Src, Dst: TSkPMColor; Scale: LongWord): TSkPMColor; inline;
{ at 255 Src; the nearest there is }
function SkFastFourByteInterp(Src, Dst: TSkPMColor; Weight: LongWord): TSkPMColor; inline;
{ Src, covered so much, over Dst }
function SkBlendARGB32(Src, Dst: TSkPMColor; AA: LongWord): TSkPMColor; inline;
{ (x y + x) / 256 of each of the four }
function SkApproxScale(Color: TSkPMColor; Scale: LongWord): TSkPMColor; inline;

procedure SkMemSet32(Dst: PSkPMColor; Value: TSkPMColor; Count: LongInt); inline;
{ one colour over a row }
procedure SkBlitRowColor32(Dst: PSkPMColor; Count: LongInt; Color: TSkPMColor);
function SkBlitRowFor(HasSrcAlpha, HasGlobalAlpha: Boolean): TSkBlitRowProc;

implementation

uses
  base.threading.worker_pool, blaise.platform, skia.opts;

const
  kMask = LongWord($00FF00FF);

function SkMulDiv255Round(A, B: LongWord): LongWord;
begin
  { the same as dividing by 255, but without a division }
  Result := A * B + 128;
  Result := (Result + Result shr 8) shr 8;
end;

{ the channels must not be more than alpha }
function SkPreMultiplyColor(Color: TSkColor): TSkPMColor;
var
  A: LongWord;
begin
  A := Color shr 24;
  { nothing would change }
  if A = 255 then
    Exit(Color);
  Result := A shl 24 or SkMulDiv255Round(Color shr 16 and 255, A) shl 16
    or SkMulDiv255Round(Color shr 8 and 255, A) shl 8 or SkMulDiv255Round(Color and 255, A);
end;

{ all four channels by Scale / 256 }
function SkAlphaMulQ(Color: TSkPMColor; Scale: LongWord): TSkPMColor;
begin
  { red and blue at once, and then alpha and green }
  Result := (LongWord((Color and kMask) * Scale) shr 8) and kMask
    or LongWord((Color shr 8 and kMask) * Scale) and not kMask;
end;

function SkPMSrcOver(Src, Dst: TSkPMColor): TSkPMColor;
var
  Scale, RB, AG, Sum: LongWord;
begin
  { how much of what was there can still be seen }
  Scale := 256 - Src shr 24;
  RB := (LongWord((Dst and kMask) * Scale) shr 8) and kMask + Src and kMask;
  AG := LongWord((Dst shr 8 and kMask) * Scale) and not kMask;
  { each at most 255 }
  Sum := AG shr 8 + Src shr 8 and kMask;
  Result := RB or Sum shl 8;
  { one of them went over 255, so it is set to 255 }
  if (RB or Sum) and $01000100 <> 0 then
  begin
    { red and blue lie in one number }
    if RB and $100 <> 0 then
      RB := RB or $FF;
    if RB and $1000000 <> 0 then
      RB := RB or $FF0000;
    { alpha and green in the other }
    if Sum and $100 <> 0 then
      Sum := Sum or $FF;
    if Sum and $1000000 <> 0 then
      Sum := Sum or $FF0000;
    Result := RB and kMask or (Sum and kMask) shl 8;
  end;
end;

{ two channels at a time, which saves half of the work }
function SkPMLerp(Src, Dst: TSkPMColor; Scale: LongWord): TSkPMColor;
begin
  Result := (LongWord((Src and kMask) * Scale + (Dst and kMask) * (256 - Scale)) shr 8) and kMask
    or LongWord((Src shr 8 and kMask) * Scale + (Dst shr 8 and kMask) * (256 - Scale)) and not kMask;
end;

{ alpha counts here with more bits }
function SkFastFourByteInterp(Src, Dst: TSkPMColor; Weight: LongWord): TSkPMColor;
begin
  { from 0 to 255 to 0 to 256 }
  Result := SkPMLerp(Src, Dst, Weight + Weight shr 7);
end;

function SkBlendARGB32(Src, Dst: TSkPMColor; AA: LongWord): TSkPMColor;
var
  SrcScale, DstScale: LongWord;
begin
  SrcScale := AA + 1;
  { how much of what was there is left }
  DstScale := $FFFF - (Src shr 24) * SrcScale;
  DstScale := (DstScale + DstScale shr 8) shr 8;
  Result := (LongWord((Src and kMask) * SrcScale + (Dst and kMask) * DstScale) shr 8) and kMask
    or LongWord((Src shr 8 and kMask) * SrcScale + (Dst shr 8 and kMask) * DstScale) and not kMask;
end;

function SkApproxScale(Color: TSkPMColor; Scale: LongWord): TSkPMColor;
begin
  Result := SkAlphaMulQ(Color, Scale + 1);
end;

{ ---- rows -------------------------------------------------------------------------- }

{ all pixels alike }
procedure SkMemSet32(Dst: PSkPMColor; Value: TSkPMColor; Count: LongInt);
begin
  FillDWord(Dst^, Count, Value);
end;

{ one colour over a row of others }
procedure SkBlitRowColor32(Dst: PSkPMColor; Count: LongInt; Color: TSkPMColor);
begin
  case Color shr 24 of
    { nothing can be seen of it }
    0: ;
    { it hides everything }
    255: SkMemSet32(Dst, Color, Count);
  else
    SkColorRow(Dst, Count, Color);
  end;
end;

{ with nothing to mix a copy is enough }
procedure RowOpaque(Dst, Src: PSkPMColor; Count: LongInt; Alpha: Byte);
begin
  Move(Src^, Dst^, Count * 4);
end;

{ the picture is opaque, but it is drawn with alpha }
procedure RowBlend(Dst, Src: PSkPMColor; Count: LongInt; Alpha: Byte);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    Dst[I] := SkPMLerp(Src[I], Dst[I], Alpha + 1);
end;

{ the picture has alpha of its own }
procedure RowSrcAlpha(Dst, Src: PSkPMColor; Count: LongInt; Alpha: Byte);
begin
  SkSrcOverRow(Dst, Src, Count);
end;

{ both at once }
procedure RowSrcAlphaBlend(Dst, Src: PSkPMColor; Count: LongInt; Alpha: Byte);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    Dst[I] := SkBlendARGB32(Src[I], Dst[I], Alpha);
end;

{ the fastest way for what is needed }
function SkBlitRowFor(HasSrcAlpha, HasGlobalAlpha: Boolean): TSkBlitRowProc;
begin
  if HasSrcAlpha then
  begin
    if HasGlobalAlpha then
      Result := RowSrcAlphaBlend
    else
      Result := RowSrcAlpha;
  end
  else if HasGlobalAlpha then
    Result := RowBlend
  else
    Result := RowOpaque;
end;

{ ---- TSkPixmap, TSkBitmap ---------------------------------------------------------- }

{ rows may be longer than they look }
function TSkPixmap.Addr32(X, Y: LongInt): PSkPMColor;
begin
  Result := PSkPMColor(Pixels + PtrInt(Y) * RowBytes) + X;
end;

function TSkPixmap.Addr8(X, Y: LongInt): PByte;
begin
  Result := Pixels + PtrInt(Y) * RowBytes + X;
end;

{ all of it, from 0, 0 }
function TSkPixmap.Bounds: TSkIRect;
begin
  Result := TSkIRect.MakeWH(Width, Height);
end;

{ all pixels get one colour }
procedure TSkPixmap.Erase(Color: TSkPMColor);
var
  Y: LongInt;
begin
  for Y := 0 to Height - 1 do
    if Format = kSkN32 then
      SkMemSet32(Addr32(0, Y), Color, Width)
    else
      { only alpha is kept }
      FillChar(Addr8(0, Y)^, Width, Color shr 24);
end;

{ a part of it, in the same memory }
function TSkPixmap.Subset(const R: TSkIRect): TSkPixmap;
begin
  Result := Self;
  if Format = kSkN32 then
    Result.Pixels := PByte(Addr32(R.Left, R.Top))
  else
    Result.Pixels := Addr8(R.Left, R.Top);
  Result.Width := R.Width;
  Result.Height := R.Height;
end;

{ memory that is freed by itself }
{ ---- memory for pixels ------------------------------------------------------------- }

{ Pages are drawn in tiles that all have the same size, and with each picture some are given up and others are made.
  Memory that comes fresh from the system is slow at first: in small pages of 4 KB it is looked for, cleared and
  entered in tables, which took longer than drawing the tile. So some of these blocks are kept for the next ones. }
const
  kKeptSize = 256 * 256 * 4;
  kMostKept = 32;

var
  Kept: array[0..kMostKept - 1] of Pointer;
  KeptCount: LongInt;
  { how many at most. -1: not known yet }
  KeptLimit: LongInt = -1;
  KeptLock: TPieceLock;

type
  TSkStorage = class(TInterfacedObject, ISkStorage)
  private
    FBytes: PByte;
    FSize: PtrInt;
    { all of it is 0 }
    constructor Create(Size: PtrInt);
  public
    destructor Destroy; override;
    function Address: PByte;
  end;

constructor TSkStorage.Create(Size: PtrInt);
begin
  inherited Create;
  FSize := Size;
  if Size = kKeptSize then
  begin
    KeptLock.Enter;
    if KeptCount > 0 then
    begin
      Dec(KeptCount);
      FBytes := Kept[KeptCount];
    end;
    KeptLock.Leave;
    if FBytes <> nil then
    begin
      FillChar(FBytes^, Size, 0);
      Exit;
    end;
  end;
  FBytes := AllocMem(Size);
end;

destructor TSkStorage.Destroy;
begin
  if FSize = kKeptSize then
  begin
    KeptLock.Enter;
    if KeptLimit < 0 then
      { 8 MB, but only 1 where there is little memory }
      if PlatformMemory >= Int64(2) shl 30 then
        KeptLimit := kMostKept
      else
        KeptLimit := 4;
    if KeptCount < KeptLimit then
    begin
      Kept[KeptCount] := FBytes;
      Inc(KeptCount);
      FBytes := nil;
    end;
    KeptLock.Leave;
  end;
  FreeMem(FBytes);
  inherited;
end;

function TSkStorage.Address: PByte;
begin
  Result := FBytes;
end;

procedure TSkBitmap.Allocate(Width, Height: LongInt; Format: TSkPixelFormat);
begin
  { given back first, so that it may be used at once }
  FStorage := nil;
  Pixmap := Default(TSkPixmap);
  { no pixels at all }
  if (Width <= 0) or (Height <= 0) then
    Exit;
  Pixmap.Width := Width;
  Pixmap.Height := Height;
  Pixmap.Format := Format;
  { each row begins at a multiple of four bytes }
  if Format = kSkA8 then
    Pixmap.RowBytes := (Width + 3) and not 3
  else
    { four bytes for each pixel }
    Pixmap.RowBytes := Width * 4;
  FStorage := TSkStorage.Create(PtrInt(Pixmap.RowBytes) * Height);
  Pixmap.Pixels := FStorage.Address;
end;

function TSkBitmap.IsEmpty: Boolean;
begin
  Result := Pixmap.Pixels = nil;
end;

initialization
  KeptLock.Init;

finalization
  while KeptCount > 0 do
  begin
    Dec(KeptCount);
    FreeMem(Kept[KeptCount]);
  end;
  { what is freed after this goes to the system }
  KeptLimit := 0;
  KeptLock.Done;
end.
