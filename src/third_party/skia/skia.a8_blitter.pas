{ skia.a8_blitter - draws how much of each pixel is covered, one byte for each. After
  src/core/SkBlitter_A8.cpp of the Skia that is in Chromium 150. Copyright 2006 The Android
  Open Source Project. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here: only what covers all of a pixel is drawn, not what shines through. }
unit skia.a8_blitter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses skia.blitter, skia.pixmap;

{ IsOnlyShape: each pixel is drawn but once, so that nothing has to be added to what is there }
function SkCreateA8Blitter(const Device: TSkPixmap; IsOnlyShape: Boolean): TSkBlitter;

implementation

uses skia.rect;

type
  TSkA8CoverageBlitter = class(TSkBlitter)
  protected
    FDevice: TSkPixmap;
    { Count pixels from Dst, each covered by A more }
    procedure Cover(Dst: PByte; Count: LongInt; A: Byte); virtual;
  public
    constructor Create(const Device: TSkPixmap);
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

  { for shapes that overlap: what is covered twice gets more, but never over 255 }
  TSkA8Blitter = class(TSkA8CoverageBlitter)
  protected
    procedure Cover(Dst: PByte; Count: LongInt; A: Byte); override;
  end;

{ one shape alone can simply be written, and needs no sums }
function SkCreateA8Blitter(const Device: TSkPixmap; IsOnlyShape: Boolean): TSkBlitter;
begin
  if IsOnlyShape then
    Result := TSkA8CoverageBlitter.Create(Device)
  else
    Result := TSkA8Blitter.Create(Device);
end;

{ the picture has only alpha, one byte for each pixel }
constructor TSkA8CoverageBlitter.Create(const Device: TSkPixmap);
begin
  inherited Create;
  FDevice := Device;
end;

{ what was there is replaced }
procedure TSkA8CoverageBlitter.Cover(Dst: PByte; Count: LongInt; A: Byte);
begin
  FillChar(Dst^, Count, A);
end;

{ covered completely }
procedure TSkA8CoverageBlitter.BlitH(X, Y, Width: LongInt);
begin
  FillChar(FDevice.Addr8(X, Y)^, Width, 255);
end;

{ runs: Count pixels with the same value, then the next ones that far on }
procedure TSkA8CoverageBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Dst: PByte;
  Count: LongInt;
begin
  Dst := FDevice.Addr8(X, Y);
  repeat
    Count := Runs[0];
    { a run of 0 ends the row }
    if Count = 0 then
      Exit;
    if Alpha[0] <> 0 then
      Cover(Dst, Count, Alpha[0]);
    Inc(Runs, Count);
    Inc(Alpha, Count);
    Inc(Dst, Count);
  until False;
end;

{ one column }
procedure TSkA8CoverageBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  I: LongInt;
begin
  if Alpha <> 0 then
    for I := Y to Y + Height - 1 do
      Cover(FDevice.Addr8(X, I), 1, Alpha);
end;

{ row by row }
procedure TSkA8CoverageBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  I: LongInt;
begin
  for I := Y to Y + Height - 1 do
    BlitH(X, I, Width);
end;

{ a small picture of bytes, such as a letter }
procedure TSkA8CoverageBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  X, Y: LongInt;
  Src, Dst: PByte;
begin
  { one bit for each pixel is turned into rows by the class above }
  if Mask.Format <> kSkMaskA8 then
  begin
    inherited BlitMask(Mask, Clip);
    Exit;
  end;
  { one byte for each pixel }
  for Y := Clip.Top to Clip.Bottom - 1 do
  begin
    Src := Mask.Addr8(Clip.Left, Y);
    Dst := FDevice.Addr8(Clip.Left, Y);
    for X := 0 to Clip.Width - 1 do
      Cover(Dst + X, 1, Src[X]);
  end;
end;

{ the same as dividing by 255 and rounding, but without a division }
function Div255(Value: LongWord): Byte; inline;
begin
  Result := Byte(LongWord((Value + 128) * 257) shr 16);
end;

procedure TSkA8Blitter.Cover(Dst: PByte; Count: LongInt; A: Byte);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    { what A leaves uncovered is covered by what was there before }
    Dst[I] := A + Div255((255 - A) * Dst[I]);
end;

end.
