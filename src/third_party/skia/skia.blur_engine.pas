{ skia.blur_engine - pictures made soft: each pixel becomes the mean of those round it, three
  times, first along the rows and then along the columns. After src/core/SkBlurEngine.h and .cpp
  of the Skia that is in Chromium 150. Copyright 2024 Google LLC. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see licences/skia.txt.

  What is different here: only what Chromium takes for pictures of four bytes for a pixel. }
unit skia.blur_engine;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.pixmap, skia.rect;

const
  kSkMaxBlurSigma: Single = 135;

{ so little that nothing changes }
function SkIsBlurIdentity(Sigma: Single): Boolean;
{ Src is at 0, 0 and nothing is round it. DstBounds is what is wanted }
function SkBlurPixels(SigmaX, SigmaY: Single; const Src: TSkPixmap; const DstBounds: TSkIRect): TSkBitmap;

implementation

{ below this the window would be one pixel }
function SkIsBlurIdentity(Sigma: Single): Boolean;
begin
  Result := Sigma <= Single(0.03);
end;

{ a blur reaches three times sigma, beyond that nothing is seen }
function SigmaToRadius(Sigma: Single): LongInt;
begin
  if SkIsBlurIdentity(Sigma) then
    Result := 0
  else
    Result := SkCeilToInt(3 * Sigma);
end;

{ how many pixels are taken together, so that three times this is nearly as soft as asked for }
function BoxWindow(Sigma: Single): LongInt;
const
  kTwoPi: Single = 6.2831853071795862;
begin
  Result := SkMax(1, SkFloorToInt(Single(Single(Single(Sigma * 3) * Single(Sqrt(kTwoPi))) / 4) + Single(0.5)));
end;

{ the four channels of a pixel }
type
  TFour = array[0..3] of LongWord;
  PFour = ^TFour;

  { along one row or column }
  TPass = record
  private
    FWindow, FBorder: LongInt;
    { for dividing with a multiplication, and what rounds }
    FFactor, FHalf: LongWord;
    { what the three sums will lose again }
    FBuffers: array of TFour;
    { where in the buffer each of the three sums has its part, used in a circle }
    FStarts, FEnds: array[0..2] of LongInt;
    procedure Segment(Count: LongInt; Src: PSkPMColor; SrcStride: LongInt; Dst: PSkPMColor;
      DstStride: LongInt);
  private
    FSums: array[0..2] of TFour;
    FPlaces: array[0..2] of LongInt;
  public
    constructor Create(Window: LongInt);
    { Src has the pixels from SrcLeft to SrcRight, Dst those from 0 to DstRight }
    procedure Blur(SrcLeft, SrcRight, DstRight: LongInt; Src: PSkPMColor; SrcStride: LongInt;
      Dst: PSkPMColor; DstStride: LongInt);
  end;

constructor TPass.Create(Window: LongInt);
var
  Size, I: LongInt;
  Divisor: LongWord;
begin
  { each of the three needs as many old values as its window is wide, less one }
  FWindow := Window;
  Size := Window - 1;
  for I := 0 to 2 do
  begin
    FStarts[I] := I * Size;
    FEnds[I] := FStarts[I] + Size;
  end;
  { three means after each other divide by the window three times }
  Divisor := LongWord(Window) * Window * Window;
  { an even window has no middle, so two of them lean to one side each }
  if Odd(Window) then
    FBorder := 3 * ((Window - 1) div 2)
  else
  begin
    { the last one is wider, so that the middle is in the middle }
    FBorder := 3 * (Window div 2) - 1;
    Inc(FEnds[2]);
    Inc(Divisor, LongWord(Window) * Window);
  end;
  SetLength(FBuffers, FEnds[2]);
  { 1 / Divisor as a fraction of 2 to the 32 }
  FFactor := LongWord(Trunc(SkFloor(Double(1.0) / Divisor * 4294967296.0 + 0.5)));
  FHalf := (Divisor + 1) shr 1;
end;

{ Src nil: empty pixels follow. Dst nil: the result is not wanted }
procedure TPass.Segment(Count: LongInt; Src: PSkPMColor; SrcStride: LongInt; Dst: PSkPMColor;
  DstStride: LongInt);
var
  I: LongInt;
  Edge, Out_: TFour;
  B0, B1, B2: PFour;
  Color: TSkPMColor;
begin
  Color := 0;
  { one pixel goes in and one comes out }
  while Count > 0 do
  begin
    Dec(Count);
    if Src <> nil then
    begin
      Color := Src^;
      Inc(Src, SrcStride);
    end;
    B0 := @FBuffers[FPlaces[0]];
    B1 := @FBuffers[FPlaces[1]];
    B2 := @FBuffers[FPlaces[2]];
    { each channel by itself }
    for I := 0 to 3 do
    begin
      Edge[I] := Color shr (I * 8) and 255;
      { each sum gets the new value, hands itself to the next one, and loses the oldest }
      FSums[0][I] := FSums[0][I] + Edge[I];
      FSums[1][I] := FSums[1][I] + FSums[0][I];
      FSums[2][I] := FSums[2][I] + FSums[1][I];
      { divided by the number of values in it }
      Out_[I] := LongWord(QWord(FSums[2][I]) * FFactor shr 32);
      { the oldest value of the last sum }
      FSums[2][I] := FSums[2][I] - B2^[I];
      B2^[I] := FSums[1][I];
      FSums[1][I] := FSums[1][I] - B1^[I];
      B1^[I] := FSums[0][I];
      FSums[0][I] := FSums[0][I] - B0^[I];
      B0^[I] := Edge[I];
    end;
    { the next place, and at the end back to the first }
    for I := 0 to 2 do
    begin
      Inc(FPlaces[I]);
      if FPlaces[I] >= FEnds[I] then
        FPlaces[I] := FStarts[I];
    end;
    { nothing is written while the sum fills up }
    if Dst <> nil then
    begin
      Dst^ := Out_[0] and 255 or Out_[1] and 255 shl 8 or Out_[2] and 255 shl 16 or Out_[3] and 255 shl 24;
      Inc(Dst, DstStride);
    end;
  end;
end;

{ goes along one row or one column of the picture }
procedure TPass.Blur(SrcLeft, SrcRight, DstRight: LongInt; Src: PSkPMColor; SrcStride: LongInt;
  Dst: PSkPMColor; DstStride: LongInt);
var
  I, SrcEnd, SrcAt, DstAt, Till: LongInt;
begin
  { sums start empty, but with one half for rounding }
  FillChar(FSums, SizeOf(FSums), 0);
  for I := 0 to 3 do
    FSums[2][I] := FHalf;
  FillChar(FBuffers[0], Length(FBuffers) * SizeOf(TFour), 0);
  for I := 0 to 2 do
    FPlaces[I] := FStarts[I];
  { where the first pixel has its influence, seen from the result }
  SrcAt := SrcLeft - FBorder;
  SrcEnd := SrcRight - FBorder;
  DstAt := 0;
  if DstAt < SrcAt then
  begin
    { nothing yet }
    Till := SkMin(SrcAt, DstRight);
    while DstAt < Till do
    begin
      Dst^ := 0;
      Inc(Dst, DstStride);
      Inc(DstAt);
    end;
  end
  else if SrcAt < DstAt then
  begin
    { what comes before the first that is wanted }
    Till := SkMin(DstAt, SrcEnd);
    if SrcAt < Till then
    begin
      Segment(Till - SrcAt, Src, SrcStride, nil, 0);
      Inc(Src, PtrInt(Till - SrcAt) * SrcStride);
      SrcAt := Till;
    end;
    { a gap between the two }
    if SrcAt < DstAt then
    begin
      Segment(DstAt - SrcAt, nil, 0, nil, 0);
      SrcAt := DstAt;
    end;
  end;
  { the part where pixels go in and come out }
  Till := SkMin(DstRight, SrcEnd);
  if DstAt < Till then
  begin
    Segment(Till - DstAt, Src, SrcStride, Dst, DstStride);
    Inc(Dst, PtrInt(Till - DstAt) * DstStride);
    DstAt := Till;
  end;
  { the last pixels still have an influence after they have gone by }
  if DstAt < DstRight then
    Segment(DstRight - DstAt, nil, 0, Dst, DstStride);
end;

function SkBlurPixels(SigmaX, SigmaY: Single; const Src: TSkPixmap; const DstBounds: TSkIRect): TSkBitmap;
var
  WindowX, WindowY, I, First, Last, SrcStride, DstStride: LongInt;
  Pass: TPass;
  SrcBounds, Bounds: TSkIRect;
  From: TSkPixmap;
begin
  { a window of one pixel changes nothing }
  WindowX := BoxWindow(SigmaX);
  WindowY := BoxWindow(SigmaY);
  SrcBounds := Src.Bounds;
  Bounds := DstBounds;
  { rows first, into a picture that has more lines than needed }
  if WindowX > 1 then
    { what the columns will need of the rows }
    Bounds.Outset(0, SigmaToRadius(SigmaY));
  Result.Allocate(Bounds.Width, Bounds.Height);
  From := Src;
  DstStride := Result.Pixmap.RowBytes div 4;
  if WindowX > 1 then
  begin
    Pass := TPass.Create(WindowX);
    { rows that are empty stay empty }
    for I := SkMax(SrcBounds.Top, Bounds.Top) to SkMin(SrcBounds.Bottom, Bounds.Bottom) - 1 do
      Pass.Blur(SrcBounds.Left - Bounds.Left, SrcBounds.Right - Bounds.Left, Bounds.Width,
        From.Addr32(0, I - SrcBounds.Top), 1, Result.Pixmap.Addr32(0, I - Bounds.Top), 1);
    { the columns are done where they are }
    From := Result.Pixmap;
    SrcBounds := Bounds;
  end;
  if WindowY > 1 then
  begin
    { then the columns, by going down with the stride }
    Pass := TPass.Create(WindowY);
    SrcStride := From.RowBytes div 4;
    First := SkMax(SrcBounds.Left, DstBounds.Left);
    Last := SkMin(SrcBounds.Right, DstBounds.Right) - 1;
    for I := First to Last do
      Pass.Blur(SrcBounds.Top - DstBounds.Top, SrcBounds.Bottom - DstBounds.Top, DstBounds.Height,
        From.Addr32(I - SrcBounds.Left, 0), SrcStride,
        Result.Pixmap.Addr32(I - DstBounds.Left, DstBounds.Top - Bounds.Top), DstStride);
  end;
  { no blur at all: only a copy }
  if (WindowX = 1) and (WindowY = 1) then
  begin
    First := SkMax(0, Bounds.Left);
    Last := SkMin(Src.Width, Bounds.Right);
    if First < Last then
      for I := SkMax(0, Bounds.Top) to SkMin(Src.Height, Bounds.Bottom) - 1 do
        Move(Src.Addr32(First, I)^, Result.Pixmap.Addr32(First - Bounds.Left, I - Bounds.Top)^, (Last - First) * 4);
  end;
  { the lines that were only needed for the columns are left out }
  Bounds := DstBounds.MakeOffset(-Bounds.Left, -Bounds.Top);
  Result.Pixmap := Result.Pixmap.Subset(Bounds);
end;

end.
