{ skia.blitter - what a shape is filled with: it is told which pixels, and how much of each.
  After src/core/SkBlitter.*, SkAlphaRuns.*, SkMask.h and SkScanPriv.h of the Skia that is
  in Chromium 150. Copyright 2006 The Android Open Source Project. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - a clip whose edges are not smoothed is always one rectangle: there is no SkRegion;
  - which blitter goes with a paint is chosen in skia.draw. }
unit skia.blitter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect;

type
  { of a mask: one bit for each pixel, one byte, or a colour }
  TSkMaskFormat = (kSkMaskBW, kSkMaskA8, kSkMaskARGB32);

  TSkMask = record
    Image: PByte;
    Bounds: TSkIRect;
    RowBytes: LongInt;
    Format: TSkMaskFormat;
    function Row(Y: LongInt): PByte; inline;
    function Addr8(X, Y: LongInt): PByte; inline;
    function Addr32(X, Y: LongInt): PLongWord; inline;
  end;

  { of a row: how many pixels are alike, and how much of them is covered. Runs[0] pixels have
    Alpha[0], the next ones are at Runs[Runs[0]]; the end is where Runs has 0 }
  TSkAlphaRuns = record
    Runs: PSmallInt;
    Alpha: PByte;
    function IsEmpty: Boolean; inline;
    procedure Reset(Width: LongInt); inline;
    { adds one pixel at X, MiddleCount after it, and one more. OffsetX is where the last call
      ended, or 0; the result is where this one does }
    function Add(X, StartAlpha, MiddleCount, StopAlpha, MaxValue, OffsetX: LongInt): LongInt;
    { 256 becomes 255 }
    class function CatchOverflow(Value: LongInt): Byte; static; inline;
    { makes runs begin at X, and at X + Count }
    class procedure Break(R: PSmallInt; A: PByte; X, Count: LongInt); static;
    class procedure BreakAt(R: PSmallInt; A: PByte; X: LongInt); static;
  end;

  TSkBlitter = class
  public
    { a row that is covered completely }
    procedure BlitH(X, Y, Width: LongInt); virtual; abstract;
    { both arrays may be changed }
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); virtual; abstract;
    { one column, covered by Alpha of 255 }
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); virtual;
    procedure BlitRect(X, Y, Width, Height: LongInt); virtual;
    { Width does not count the columns at both sides }
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); virtual;
    { the same from a rectangle with fractions }
    procedure BlitFatAntiRect(const R: TSkRect);
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); virtual;
    { two pixels beside each other, and two below each other }
    procedure BlitAntiH2(X, Y: LongInt; A0, A1: Byte); virtual;
    procedure BlitAntiV2(X, Y: LongInt; A0, A1: Byte); virtual;
  end;

  { draws nothing, for a clip that is empty }
  TSkNullBlitter = class(TSkBlitter)
  public
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

  { hands on what is within a rectangle }
  TSkRectClipBlitter = class(TSkBlitter)
  private
    FBlitter: TSkBlitter;
    FClip: TSkIRect;
  public
    constructor Create(Blitter: TSkBlitter; const Clip: TSkIRect);
    procedure BlitH(X, Y, Width: LongInt); override;
    procedure BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt); override;
    procedure BlitV(X, Y, Height: LongInt; Alpha: Byte); override;
    procedure BlitRect(X, Y, Width, Height: LongInt); override;
    procedure BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte); override;
    procedure BlitMask(const Mask: TSkMask; const Clip: TSkIRect); override;
  end;

{ how many pixels the runs are long }
function SkRunsWidth(Runs: PSmallInt): LongInt;

implementation

{ ---- TSkMask ----------------------------------------------------------------------- }

{ bounds need not start at 0 }
function TSkMask.Row(Y: LongInt): PByte;
begin
  Result := Image + PtrInt(Y - Bounds.Top) * RowBytes;
end;

{ one byte for each pixel }
function TSkMask.Addr8(X, Y: LongInt): PByte;
begin
  Result := Row(Y) + (X - Bounds.Left);
end;

{ four bytes for each pixel }
function TSkMask.Addr32(X, Y: LongInt): PLongWord;
begin
  Result := PLongWord(Row(Y)) + (X - Bounds.Left);
end;

{ ---- TSkAlphaRuns ------------------------------------------------------------------ }

class function TSkAlphaRuns.CatchOverflow(Value: LongInt): Byte;
begin
  { sums of several parts can be one too large }
  Result := Byte(Value - Value shr 8);
end;

{ one empty run up to the end }
function TSkAlphaRuns.IsEmpty: Boolean;
begin
  Result := (Alpha[0] = 0) and (Runs[Runs[0]] = 0);
end;

{ one empty run for all of the row }
procedure TSkAlphaRuns.Reset(Width: LongInt);
begin
  Runs[0] := Width;
  Runs[Width] := 0;
  Alpha[0] := 0;
end;

class procedure TSkAlphaRuns.BreakAt(R: PSmallInt; A: PByte; X: LongInt);
var
  N: LongInt;
begin
  { along the runs until the one with X in it }
  while X > 0 do
  begin
    N := R[0];
    { in the middle of it: cut into two with the same value }
    if X < N then
    begin
      A[X] := A[0];
      R[0] := X;
      R[X] := N - X;
      Exit;
    end;
    { goes on to the run that X is in }
    Inc(R, N);
    Inc(A, N);
    Dec(X, N);
  end;
end;

{ so that Count pixels from X on can be changed without their neighbours }
class procedure TSkAlphaRuns.Break(R: PSmallInt; A: PByte; X, Count: LongInt);
begin
  BreakAt(R, A, X);
  BreakAt(R + X, A + X, Count);
end;

{ a line through a pixel is made of several thinner ones, and each adds its part }
function TSkAlphaRuns.Add(X, StartAlpha, MiddleCount, StopAlpha, MaxValue, OffsetX: LongInt): LongInt;
var
  R: PSmallInt;
  A, Last: PByte;
  N: LongInt;
begin
  R := Runs + OffsetX;
  A := Alpha + OffsetX;
  Last := A;
  Dec(X, OffsetX);
  { the pixel in which it starts is covered in part }
  if StartAlpha <> 0 then
  begin
    Break(R, A, X, 1);
    A[X] := CatchOverflow(A[X] + StartAlpha);
    Inc(R, X + 1);
    Inc(A, X + 1);
    X := 0;
  end;
  { those in between are covered completely by this thinner line }
  if MiddleCount <> 0 then
  begin
    Break(R, A, X, MiddleCount);
    Inc(A, X);
    Inc(R, X);
    X := 0;
    { they can be several runs already }
    repeat
      A[0] := CatchOverflow(A[0] + MaxValue);
      N := R[0];
      Inc(A, N);
      Inc(R, N);
      Dec(MiddleCount, N);
    until MiddleCount <= 0;
    Last := A;
  end;
  { the pixel in which it ends }
  if StopAlpha <> 0 then
  begin
    Break(R, A, X, 1);
    Inc(A, X);
    A[0] := Byte(A[0] + StopAlpha);
    Last := A;
  end;
  Result := Last - Alpha;
end;

{ adds the lengths up to the 0 }
function SkRunsWidth(Runs: PSmallInt): LongInt;
begin
  Result := 0;
  while Runs[Result] <> 0 do
    Inc(Result, Runs[Result]);
end;

{ ---- TSkBlitter -------------------------------------------------------------------- }

procedure TSkBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Runs: array[0..1] of SmallInt;
  A: Byte;
  I: LongInt;
begin
  { a full column is a rectangle }
  if Alpha = 255 then
  begin
    BlitRect(X, Y, 1, Height);
    Exit;
  end;
  { a run of one pixel in each line }
  for I := 0 to Height - 1 do
  begin
    Runs[0] := 1;
    Runs[1] := 0;
    A := Alpha;
    BlitAntiH(X, Y + I, @A, @Runs[0]);
  end;
end;

{ without a faster way it is one line after the other }
procedure TSkBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Height - 1 do
    BlitH(X, Y + I, Width);
end;

{ the left column, the middle and the right column }
procedure TSkBlitter.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
begin
  if LeftAlpha > 0 then
    BlitV(X, Y, Height, LeftAlpha);
  { the middle is one further }
  Inc(X);
  if Width > 0 then
  begin
    BlitRect(X, Y, Width, Height);
    Inc(X, Width);
  end;
  if RightAlpha > 0 then
    BlitV(X, Y, Height, RightAlpha);
end;

{ what is nearly nothing or nearly all is made that }
function FloatToAlpha(A: Single): Byte; inline;
var
  Value: LongInt;
begin
  Value := FloatToInt(A * Single(255)) and $FF;
  { 247 and 8 are the original's limits }
  if Value > 247 then
    Result := 255
  else if Value < 8 then
    Result := 0
  else
    Result := Value;
end;

{ an edge can lie anywhere in a pixel, which is covered by that much }
procedure TSkBlitter.BlitFatAntiRect(const R: TSkRect);
var
  B: TSkIRect;
  Runs: array of SmallInt;
  Alphas: array of Byte;
  Width: LongInt;
  PartialL, PartialR, PartialT, PartialB: Single;

  { the first and last line are covered in part, and their corners by both parts }
  procedure Line(Y: LongInt; Partial: Single);
  begin
    Runs[0] := 1;
    Runs[1] := Width - 2;
    Runs[Width - 1] := 1;
    Runs[Width] := 0;
    Alphas[0] := FloatToAlpha(PartialL * Partial);
    Alphas[1] := FloatToAlpha(Partial);
    Alphas[Width - 1] := FloatToAlpha(PartialR * Partial);
    BlitAntiH(B.Left, Y, @Alphas[0], @Runs[0]);
  end;

begin
  B := R.RoundOut;
  Width := B.Width;
  { nothing of it is there }
  if B.Height = 0 then
    Exit;
  SetLength(Runs, Width + 1);
  SetLength(Alphas, Width + 1);
  { how much of the outer pixels is within }
  PartialL := B.Left + 1 - R.Left;
  PartialR := R.Right - (B.Right - 1);
  PartialT := B.Top + 1 - R.Top;
  PartialB := R.Bottom - (B.Bottom - 1);
  { top and bottom in the same line }
  if B.Height = 1 then
    PartialT := R.Bottom - R.Top;
  Line(B.Top, PartialT);
  { all lines in between are the same }
  if B.Height > 2 then
    BlitAntiRect(B.Left, B.Top + 1, Width - 2, B.Height - 2, FloatToAlpha(PartialL), FloatToAlpha(PartialR));
  if B.Height > 1 then
    Line(B.Bottom - 1, PartialB);
end;

{ bits: runs of those that are set, as full rows }
procedure TSkBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  X, Y, Start, Bit, I: LongInt;
  Row: PByte;
  Runs: array of SmallInt;
  Alphas: array of Byte;
begin
  if Mask.Format = kSkMaskBW then
  begin
    { line by line }
    for Y := Clip.Top to Clip.Bottom - 1 do
    begin
      Row := Mask.Row(Y);
      Start := Clip.Right;
      for X := Clip.Left to Clip.Right - 1 do
      begin
        Bit := X - Mask.Bounds.Left;
        { this bit is set }
        if Row[Bit shr 3] and ($80 shr (Bit and 7)) <> 0 then
        begin
          { the first one of a run }
          if Start = Clip.Right then
            Start := X;
        end
        { the run ends here }
        else if Start < Clip.Right then
        begin
          BlitH(Start, Y, X - Start);
          Start := Clip.Right;
        end;
      end;
      { one that goes up to the edge }
      if Start < Clip.Right then
        BlitH(Start, Y, Clip.Right - Start);
    end;
    Exit;
  end;
  { bytes: each pixel is a run of its own }
  SetLength(Runs, Clip.Width + 1);
  SetLength(Alphas, Clip.Width);
  for Y := Clip.Top to Clip.Bottom - 1 do
  begin
    for I := 0 to Clip.Width - 1 do
      Runs[I] := 1;
    Runs[Clip.Width] := 0;
    { a copy, as the values may be changed }
    Move(Mask.Addr8(Clip.Left, Y)^, Alphas[0], Clip.Width);
    BlitAntiH(Clip.Left, Y, @Alphas[0], @Runs[0]);
  end;
end;

{ for blitters without a faster way }
procedure TSkBlitter.BlitAntiH2(X, Y: LongInt; A0, A1: Byte);
var
  Runs: array[0..2] of SmallInt;
  Alpha: array[0..1] of Byte;
begin
  { two runs of one pixel each, and the end }
  Runs[0] := 1;
  Runs[1] := 1;
  Runs[2] := 0;
  Alpha[0] := A0;
  Alpha[1] := A1;
  BlitAntiH(X, Y, @Alpha[0], @Runs[0]);
end;

{ each as a row with one pixel }
procedure TSkBlitter.BlitAntiV2(X, Y: LongInt; A0, A1: Byte);
var
  Runs: array[0..1] of SmallInt;
begin
  Runs[0] := 1;
  Runs[1] := 0;
  BlitAntiH(X, Y, @A0, @Runs[0]);
  Runs[0] := 1;
  Runs[1] := 0;
  BlitAntiH(X, Y + 1, @A1, @Runs[0]);
end;

{ ---- TSkNullBlitter ---------------------------------------------------------------- }

{ for shapes that are not to be seen }
procedure TSkNullBlitter.BlitH(X, Y, Width: LongInt);
begin
end;

procedure TSkNullBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
begin
end;

procedure TSkNullBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
begin
end;

procedure TSkNullBlitter.BlitRect(X, Y, Width, Height: LongInt);
begin
end;

procedure TSkNullBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
begin
end;

{ ---- TSkRectClipBlitter ------------------------------------------------------------ }

constructor TSkRectClipBlitter.Create(Blitter: TSkBlitter; const Clip: TSkIRect);
begin
  FBlitter := Blitter;
  FClip := Clip;
end;

{ only the part within the rectangle goes on }
procedure TSkRectClipBlitter.BlitH(X, Y, Width: LongInt);
var
  Right: LongInt;
begin
  if (Y < FClip.Top) or (Y >= FClip.Bottom) then
    Exit;
  Right := SkMin(X + Width, FClip.Right);
  X := SkMax(X, FClip.Left);
  if X < Right then
    FBlitter.BlitH(X, Y, Right - X);
end;

{ a row of runs is cut at both sides }
procedure TSkRectClipBlitter.BlitAntiH(X, Y: LongInt; Alpha: PByte; Runs: PSmallInt);
var
  Right, D: LongInt;
begin
  if (Y < FClip.Top) or (Y >= FClip.Bottom) or (X >= FClip.Right) then
    Exit;
  { how far the runs go }
  Right := X + SkRunsWidth(Runs);
  if Right <= FClip.Left then
    Exit;
  { what is left of the clip is cut off at a border between runs }
  if X < FClip.Left then
  begin
    D := FClip.Left - X;
    TSkAlphaRuns.BreakAt(Runs, Alpha, D);
    Inc(Runs, D);
    Inc(Alpha, D);
    X := FClip.Left;
  end;
  { a 0 ends the row at the right side }
  if Right > FClip.Right then
  begin
    Right := FClip.Right;
    TSkAlphaRuns.BreakAt(Runs, Alpha, Right - X);
    Runs[Right - X] := 0;
  end;
  FBlitter.BlitAntiH(X, Y, Alpha, Runs);
end;

{ one column }
procedure TSkRectClipBlitter.BlitV(X, Y, Height: LongInt; Alpha: Byte);
var
  Bottom: LongInt;
begin
  if (X < FClip.Left) or (X >= FClip.Right) then
    Exit;
  Bottom := SkMin(Y + Height, FClip.Bottom);
  Y := SkMax(Y, FClip.Top);
  if Y < Bottom then
    FBlitter.BlitV(X, Y, Bottom - Y, Alpha);
end;

{ a rectangle becomes a smaller one }
procedure TSkRectClipBlitter.BlitRect(X, Y, Width, Height: LongInt);
var
  R: TSkIRect;
begin
  { what is left is a rectangle again }
  R := TSkIRect.MakeLTRB(X, Y, X + Width, Y + Height);
  if R.Intersect(FClip) then
    FBlitter.BlitRect(R.Left, R.Top, R.Width, R.Height);
end;

{ two more, for the columns at the sides }
procedure TSkRectClipBlitter.BlitAntiRect(X, Y, Width, Height: LongInt; LeftAlpha, RightAlpha: Byte);
var
  R: TSkIRect;
begin
  R := TSkIRect.MakeLTRB(X, Y, X + Width + 2, Y + Height);
  if not R.Intersect(FClip) then
    Exit;
  { a side that is cut off leaves a full column there }
  if R.Left <> X then
    LeftAlpha := 255;
  if R.Right <> X + Width + 2 then
    RightAlpha := 255;
  if (LeftAlpha = 255) and (RightAlpha = 255) then
    FBlitter.BlitRect(R.Left, R.Top, R.Width, R.Height)
  { only one of the two columns is left }
  else if R.Width = 1 then
  begin
    if R.Left = X then
      FBlitter.BlitV(R.Left, R.Top, R.Height, LeftAlpha)
    else
      FBlitter.BlitV(R.Left, R.Top, R.Height, RightAlpha);
  end
  else
    FBlitter.BlitAntiRect(R.Left, R.Top, R.Width - 2, R.Height, LeftAlpha, RightAlpha);
end;

{ the mask stays, and the part that is drawn gets smaller }
procedure TSkRectClipBlitter.BlitMask(const Mask: TSkMask; const Clip: TSkIRect);
var
  R: TSkIRect;
begin
  { the mask stays as it is, only its clip gets smaller }
  R := Clip;
  if R.Intersect(FClip) then
    FBlitter.BlitMask(Mask, R);
end;

end.
