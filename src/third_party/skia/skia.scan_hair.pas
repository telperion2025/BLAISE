{ skia.scan_hair - draws what is not a filled path: the thinnest lines there are, whatever
  the scale ("hairlines"), rectangles that need no path, and the frames round them. After
  src/core/SkScan_Hairline.cpp, SkScan_Antihair.cpp and SkScan.cpp of the Skia that is in
  Chromium 150. Copyright 2006, 2011 The Android Open Source Project. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  What is different here:
  - the clip is one rectangle, or nil when nothing can be outside of it. What a clip of
    another form needs is in skia.raster_clip;
  - a blitter that can write a pixel itself is not asked to do so. }
unit skia.scan_hair;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.path, skia.blitter;

type
  { how a line ends, and how two of them meet }
  TSkStrokeCap = (kSkButtCap, kSkRoundCap, kSkSquareCap);

{ lines from each point to the next one }
procedure SkHairLine(P: PSkPoint; Count: LongInt; Clip: PSkIRect; Blitter: TSkBlitter);
{ Parts: when what may be drawn on is not all of Clip }
procedure SkAntiHairLine(P: PSkPoint; Count: LongInt; Clip: PSkIRect; Blitter: TSkBlitter;
  const Parts: TSkIRects = nil);
procedure SkHairPath(const Raw: TSkPathRaw; Clip: PSkIRect; Blitter: TSkBlitter; Cap: TSkStrokeCap;
  AntiAlias: Boolean; const Parts: TSkIRects = nil);
procedure SkHairRect(const Rect: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);

procedure SkFillIRect(const R: TSkIRect; const Clip: TSkIRect; Blitter: TSkBlitter);
{ to the nearest pixels }
procedure SkFillRect(const R: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);
procedure SkAntiFillRect(const R: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);
{ the line round R, as wide as Stroke says }
procedure SkFrameRect(const R: TSkRect; const Stroke: TSkPoint; const Clip: TSkIRect;
  Blitter: TSkBlitter);
procedure SkAntiFrameRect(const R: TSkRect; const Stroke: TSkPoint; const Clip: TSkIRect;
  Blitter: TSkBlitter);

implementation

uses skia.geometry, skia.edge_clipper;

const
  { lines further away than this do not fit in 16 bits }
  kFixedMax = 32767;

function MulDiv255Round(A, B: LongInt): LongInt; inline;
var
  P: LongInt;
begin
  { the same as dividing by 255, but without a division }
  P := A * B + 128;
  Result := (P + P shr 8) shr 8;
end;

procedure SwapInt(var A, B: LongInt); inline;
var
  T: LongInt;
begin
  T := A;
  A := B;
  B := T;
end;

{ ---- thin lines of whole pixels ---------------------------------------------------- }

{ lines without a width, one pixel after the other }
procedure SkHairLine(P: PSkPoint; Count: LongInt; Clip: PSkIRect; Blitter: TSkBlitter);
var
  Fixed, ClipBounds: TSkRect;
  Pts: array[0..1] of TSkPoint;
  I, X0, Y0, X1, Y1, DX, DY, A, B: LongInt;
  Slope, F: TSkFixed;
  ClipDot6, R: TSkIRect;
  Clipping: TSkRectClipBlitter;
  Target: TSkBlitter;
begin
  { all beyond it would be too large for the numbers }
  Fixed := TSkRect.MakeLTRB(-kFixedMax, -kFixedMax, kFixedMax, kFixedMax);
  Clipping := nil;
  if Clip <> nil then
  begin
    { a little is left around it, as rounding can bring a line back }
    ClipBounds := TSkRect.Make(Clip^);
    { in parts of 64 to a pixel }
    ClipDot6 := TSkIRect.MakeLTRB(Clip^.Left * 64, Clip^.Top * 64, Clip^.Right * 64,
      Clip^.Bottom * 64);
    Clipping := TSkRectClipBlitter.Create(Blitter, Clip^);
  end;
  for I := 0 to Count - 2 do
  begin
    Target := Blitter;
    { what is far away would not fit into the numbers used here }
    if not SkIntersectLine(@P[I], Fixed, @Pts[0]) then
      Continue;
    if (Clip <> nil) and not SkIntersectLine(@Pts[0], ClipBounds, @Pts[0]) then
      Continue;
    X0 := SkFloatToFDot6(Pts[0].X);
    Y0 := SkFloatToFDot6(Pts[0].Y);
    X1 := SkFloatToFDot6(Pts[1].X);
    Y1 := SkFloatToFDot6(Pts[1].Y);
    if Clip <> nil then
    begin
      { the pixels that it can touch }
      R := TSkIRect.MakeLTRB(SkMin(X0, X1), SkMin(Y0, Y1), SkMax(X0, X1) + 64, SkMax(Y0, Y1) + 64);
      if not TSkIRect.Intersects(R, ClipDot6) then
        Continue;
      if not ClipDot6.Contains(R) then
        Target := Clipping;
    end;
    DX := X1 - X0;
    DY := Y1 - Y0;
    { it goes more to the side than up or down }
    if SkAbs32(DX) > SkAbs32(DY) then
    begin
      { always from left to right }
      if X0 > X1 then
      begin
        SwapInt(X0, X1);
        SwapInt(Y0, Y1);
      end;
      A := SkFDot6Round(X0);
      B := SkFDot6Round(X1);
      if A = B then
        Continue;
      { how far it goes down with each pixel }
      Slope := SkFixedDiv(DY, DX);
      { where it is in the middle of the first pixel }
      F := LongInt(SkFDot6ToFixed(Y0) + Asr32(LongInt(Slope * ((32 - X0) and 63)), 6));
      while A < B do
      begin
        Target.BlitH(A, Asr32(F, 16), 1);
        F := LongInt(F + Slope);
        Inc(A);
      end;
    end
    else
    begin
      { always from top to bottom }
      if Y0 > Y1 then
      begin
        SwapInt(X0, X1);
        SwapInt(Y0, Y1);
      end;
      A := SkFDot6Round(Y0);
      B := SkFDot6Round(Y1);
      if A = B then
        Continue;
      { how far it goes to the side with each pixel }
      Slope := SkFixedDiv(DX, DY);
      { the first pixel is met in its middle }
      F := LongInt(SkFDot6ToFixed(X0) + Asr32(LongInt(Slope * ((32 - Y0) and 63)), 6));
      while A < B do
      begin
        { one pixel in each row }
        Target.BlitH(Asr32(F, 16), A, 1);
        F := LongInt(F + Slope);
        Inc(A);
      end;
    end;
  end;
  Clipping.Free;
end;

{ ---- thin lines, smooth ------------------------------------------------------------ }

{ a part of a part. 64 is all of it }
function ScaleByCoverage(Value, Coverage: LongInt): LongInt; inline;
begin
  Result := (Value * Coverage) shr 6;
end;

{ pixels with the same alpha }
procedure BlitRun(Blitter: TSkBlitter; X, Y, Count, Alpha: LongInt);
const
  kBuffer = 100;
var
  Runs: array[0..kBuffer] of SmallInt;
  AA: array[0..kBuffer - 1] of Byte;
  N: LongInt;
begin
  { a long one in several parts }
  repeat
    AA[0] := Alpha;
    N := SkMin(Count, kBuffer);
    Runs[0] := N;
    Runs[N] := 0;
    Blitter.BlitAntiH(X, Y, @AA[0], @Runs[0]);
    Inc(X, N);
    Dec(Count, N);
  until Count <= 0;
end;

type
  { straight across, nearly so, nearly down, straight down }
  THairKind = (hkHLine, hkHorish, hkVertish, hkVLine);

{ the pixel at its beginning or end; At goes the long way and F across it }
function DrawCap(Kind: THairKind; Blitter: TSkBlitter; At: LongInt; F, Slope: TSkFixed;
  Coverage: LongInt): TSkFixed;
var
  N, A, M: LongInt;
begin
  { as wide as a pixel, so two pixels share it }
  F := LongInt(F + kSkFixedHalf);
  N := SkFixedFloorToInt(F);
  { how much of it the second of the two gets }
  A := (F shr 8) and $FF;
  case Kind of
    hkHLine:
      begin
        { less, as the line begins or ends within the pixel }
        M := ScaleByCoverage(A, Coverage);
        if M <> 0 then
          BlitRun(Blitter, At, N, 1, M);
        M := ScaleByCoverage(255 - A, Coverage);
        if M <> 0 then
          { the other one gets the rest }
          BlitRun(Blitter, At, N - 1, 1, M);
      end;
    hkVLine:
      begin
        M := ScaleByCoverage(A, Coverage);
        if M <> 0 then
          { the same for upright lines }
          Blitter.BlitV(N, At, 1, M);
        M := ScaleByCoverage(255 - A, Coverage);
        if M <> 0 then
          Blitter.BlitV(N - 1, At, 1, M);
      end;
    hkHorish:
      { nearly level: two pixels one below the other }
      Blitter.BlitAntiV2(At, N - 1, ScaleByCoverage(255 - A, Coverage), ScaleByCoverage(A, Coverage));
    hkVertish:
      { nearly upright: two pixels side by side }
      Blitter.BlitAntiH2(N - 1, At, ScaleByCoverage(255 - A, Coverage), ScaleByCoverage(A, Coverage));
  end;
  if Kind in [hkHorish, hkVertish] then
    { on to the next pixel }
    F := LongInt(F + Slope);
  Result := LongInt(F - kSkFixedHalf);
end;

{ all full pixels of a line }
function DrawLine(Kind: THairKind; Blitter: TSkBlitter; At, Stop: LongInt; F, Slope: TSkFixed): TSkFixed;
var
  N, A: LongInt;
begin
  F := LongInt(F + kSkFixedHalf);
  { straight, so all pixels are alike }
  if Kind in [hkHLine, hkVLine] then
  begin
    { the pixel, and how far into it }
    N := SkFixedFloorToInt(F);
    A := (F shr 8) and $FF;
    if Kind = hkHLine then
    begin
      if A <> 0 then
        { the lower row, and the upper one }
        BlitRun(Blitter, At, N, Stop - At, A);
      if A <> 255 then
        BlitRun(Blitter, At, N - 1, Stop - At, 255 - A);
    end
    else
    begin
      if A <> 0 then
        { the right column, and the left one }
        Blitter.BlitV(N, At, Stop - At, A);
      if A <> 255 then
        Blitter.BlitV(N - 1, At, Stop - At, 255 - A);
    end;
  end
  else
    while At < Stop do
    begin
      { shared by the two pixels on both sides of the line }
      N := SkFixedFloorToInt(F);
      A := (F shr 8) and $FF;
      if Kind = hkHorish then
        Blitter.BlitAntiV2(At, N - 1, 255 - A, A)
      else
        Blitter.BlitAntiH2(N - 1, At, 255 - A, A);
      { the next column or row }
      F := LongInt(F + Slope);
      Inc(At);
    end;
  Result := LongInt(F - kSkFixedHalf);
end;

{ places have 6 bits behind the point }
procedure DoAntiHairLine(X0, Y0, X1, Y1: TSkFDot6; Clip: PSkIRect; Blitter: TSkBlitter);
var
  Across, IsStraight: Boolean;
  Start, Stop, HX, HY, StartCoverage, StopCoverage, NearSide, FarSide, FullSpans: LongInt;
  ClipLow, ClipHigh, SideLow, SideHigh: LongInt;
  F, Slope: TSkFixed;
  Kind: THairKind;
  Clipping: TSkRectClipBlitter;
begin
  { this number has no counterpart above 0 }
  if (X0 = Low(LongInt)) or (Y0 = Low(LongInt)) or (X1 = Low(LongInt)) or (Y1 = Low(LongInt)) then
    Exit;
  { a slope is exact enough only for a short line }
  if (SkAbs32(X1 - X0) > 511 * 64) or (SkAbs32(Y1 - Y0) > 511 * 64) then
  begin
    HX := Asr32(X0, 1) + Asr32(X1, 1);
    HY := Asr32(Y0, 1) + Asr32(Y1, 1);
    DoAntiHairLine(X0, Y0, HX, HY, Clip, Blitter);
    DoAntiHairLine(HX, HY, X1, Y1, Clip, Blitter);
    Exit;
  end;
  Across := SkAbs32(X1 - X0) > SkAbs32(Y1 - Y0);
  { from here on X is the way it mostly goes }
  if not Across then
  begin
    SwapInt(X0, Y0);
    SwapInt(X1, Y1);
  end;
  { always from the lower end to the higher }
  if X0 > X1 then
  begin
    { the ends change places }
    SwapInt(X0, X1);
    SwapInt(Y0, Y1);
  end;
  { the first pixel, and the one after the last }
  Start := SkFDot6Floor(X0);
  Stop := SkFDot6Ceil(X1);
  IsStraight := Y0 = Y1;
  if IsStraight then
  begin
    { no length }
    if X0 = X1 then
      Exit;
    { it stays on its height }
    Slope := 0;
    F := SkFDot6ToFixed(Y0);
    if Across then
      Kind := hkHLine
    else
      Kind := hkVLine;
  end
  else
  begin
    { how far it goes across with each pixel }
    Slope := LongInt((Y1 - Y0) shl 16) div (X1 - X0);
    F := LongInt(SkFDot6ToFixed(Y0) + Asr32(LongInt(Slope * (32 - X0 and 63) + 32), 6));
    if Across then
      Kind := hkHorish
    else
      Kind := hkVertish;
  end;
  if Stop - Start = 1 then
  begin
    { within one pixel }
    StartCoverage := X1 - X0;
    StopCoverage := 0;
  end
  else
  begin
    { how much of the first and of the last pixel it has }
    StartCoverage := 64 - X0 and 63;
    StopCoverage := X1 and 63;
  end;
  if Clip <> nil then
  begin
    { along the line, and across it }
    if Across then
    begin
      ClipLow := Clip^.Left;
      ClipHigh := Clip^.Right;
      SideLow := Clip^.Top;
      SideHigh := Clip^.Bottom;
    end
    else
    begin
      ClipLow := Clip^.Top;
      ClipHigh := Clip^.Bottom;
      SideLow := Clip^.Left;
      SideHigh := Clip^.Right;
    end;
    { it does not come near the clip }
    if (Start >= ClipHigh) or (Stop <= ClipLow) then
      Exit;
    { it begins before the clip }
    if Start < ClipLow then
    begin
      F := LongInt(F + Slope * (ClipLow - Start));
      Start := ClipLow;
      StartCoverage := 64;
      if Stop - Start = 1 then
      begin
        StartCoverage := (X1 - 1) and 63 + 1;
        StopCoverage := 0;
      end;
    end;
    { it ends after the clip }
    if Stop > ClipHigh then
    begin
      Stop := ClipHigh;
      StopCoverage := 0;
    end;
    if Start = Stop then
      Exit;
    { how far it reaches to both sides }
    if Slope >= 0 then
    begin
      { the row above and the one below }
      NearSide := SkFixedFloorToInt(LongInt(F - kSkFixedHalf));
      FarSide := SkFixedCeilToInt(LongInt(F + (Stop - Start - 1) * Slope + kSkFixedHalf));
    end
    else
    begin
      FarSide := SkFixedCeilToInt(LongInt(F + kSkFixedHalf));
      NearSide := SkFixedFloorToInt(LongInt(F + (Stop - Start - 1) * Slope - kSkFixedHalf));
    end;
    { one more, for rounding }
    Dec(NearSide);
    Inc(FarSide);
    { the clip is somewhere else }
    if (NearSide >= SideHigh) or (FarSide <= SideLow) then
      Exit;
    { all of it is inside, so nothing has to be cut }
    if (SideLow <= NearSide) and (SideHigh >= FarSide) then
      Clip := nil;
  end;
  Clipping := nil;
  if Clip <> nil then
  begin
    Clipping := TSkRectClipBlitter.Create(Blitter, Clip^);
    Blitter := Clipping;
  end;
  { the first pixel may be covered in part only }
  F := DrawCap(Kind, Blitter, Start, F, Slope, StartCoverage);
  Inc(Start);
  FullSpans := Stop - Start;
  { and so may the last one }
  if StopCoverage > 0 then
    { the last one is drawn by itself }
    Dec(FullSpans);
  if FullSpans > 0 then
    { the pixels between the ends }
    F := DrawLine(Kind, Blitter, Start, Start + FullSpans, F, Slope);
  if StopCoverage > 0 then
    { and the end }
    DrawCap(Kind, Blitter, Stop - 1, F, Slope, StopCoverage);
  Clipping.Free;
end;

{ each two points in turn }
procedure SkAntiHairLine(P: PSkPoint; Count: LongInt; Clip: PSkIRect; Blitter: TSkBlitter;
  const Parts: TSkIRects);
var
  Fixed, ClipBounds: TSkRect;
  Pts: array[0..1] of TSkPoint;
  I: LongInt;
  X0, Y0, X1, Y1: TSkFDot6;
  R, Part, LineRect: TSkIRect;
  LineClip: PSkIRect;
begin
  if (Clip <> nil) and Clip^.IsEmpty then
    Exit;
  { far away from what these numbers can hold }
  Fixed := TSkRect.MakeLTRB(-kFixedMax, -kFixedMax, kFixedMax, kFixedMax);
  if Clip <> nil then
  begin
    { a line at the edge reaches half a pixel further }
    ClipBounds := TSkRect.Make(Clip^);
    ClipBounds.Outset(1, 1);
  end;
  for I := 0 to Count - 2 do
  begin
    { nothing of it is within that range }
    if not SkIntersectLine(@P[I], Fixed, @Pts[0]) then
      Continue;
    if (Clip <> nil) and not SkIntersectLine(@Pts[0], ClipBounds, @Pts[0]) then
      Continue;
    { with 6 bits behind the point }
    X0 := SkFloatToFDot6(Pts[0].X);
    Y0 := SkFloatToFDot6(Pts[0].Y);
    X1 := SkFloatToFDot6(Pts[1].X);
    Y1 := SkFloatToFDot6(Pts[1].Y);
    LineClip := Clip;
    if Clip <> nil then
    begin
      { the pixels that it can touch }
      R := TSkIRect.MakeLTRB(SkFDot6Floor(SkMin(X0, X1)) - 1, SkFDot6Floor(SkMin(Y0, Y1)) - 1,
        SkFDot6Ceil(SkMax(X0, X1)) + 1, SkFDot6Ceil(SkMax(Y0, Y1)) + 1);
      if not TSkIRect.Intersects(Clip^, R) then
        Continue;
      if Parts <> nil then
      begin
        { each rectangle of the clip gets its own part }
        for Part in Parts do
        begin
          LineRect := R;
          if LineRect.Intersect(Part) then
            DoAntiHairLine(X0, Y0, X1, Y1, @LineRect, Blitter);
        end;
        Continue;
      end;
      { all of it can be seen, so nothing has to be cut }
      if Clip^.Contains(R) then
        LineClip := nil
      else
      begin
        { only the part that matters: it decides which way the pixels are blended }
        R.Intersect(Clip^);
        LineClip := @R;
      end;
    end;
    DoAntiHairLine(X0, Y0, X1, Y1, LineClip, Blitter);
  end;
end;

{ ---- thin lines along a path ------------------------------------------------------- }

const
  kMaxCubicLevel = 9;
  kMaxQuadLevel = 5;

type
  { where the lines go }
  THairTarget = record
    Clip: PSkIRect;
    Parts: TSkIRects;
    Inset, Outset: TSkRect;
    Blitter: TSkBlitter;
    AntiAlias: Boolean;
    procedure Lines(P: PSkPoint; Count: LongInt; AClip: PSkIRect);
    { False when nothing of the curve is to be seen. LineClip is what its lines need }
    function IsVisible(P: PSkPoint; Count: LongInt; out LineClip: PSkIRect): Boolean;
    { each kind of curve becomes lines }
    procedure Quad(P: PSkPoint);
    procedure Conic(P: PSkPoint; Weight: Single);
    procedure CubicLines(P: PSkPoint; LineClip: PSkIRect);
    procedure Cubic(P: PSkPoint);
  end;

{ smooth or not }
procedure THairTarget.Lines(P: PSkPoint; Count: LongInt; AClip: PSkIRect);
begin
  if AntiAlias then
    SkAntiHairLine(P, Count, AClip, Blitter, Parts)
  else
    SkHairLine(P, Count, AClip, Blitter);
end;

function THairTarget.IsVisible(P: PSkPoint; Count: LongInt; out LineClip: PSkIRect): Boolean;
var
  I: LongInt;
  R: TSkRect;
begin
  LineClip := Clip;
  { without a clip all can be seen }
  if Clip = nil then
    Exit(True);
  R := TSkRect.MakeLTRB(P[0].X, P[0].Y, P[0].X, P[0].Y);
  { the box around all of the points }
  for I := 1 to Count - 1 do
  begin
    R.Left := SkMin(R.Left, P[I].X);
    R.Top := SkMin(R.Top, P[I].Y);
    R.Right := SkMax(R.Right, P[I].X);
    R.Bottom := SkMax(R.Bottom, P[I].Y);
  end;
  { not Intersects: a line has no area }
  if not ((Outset.Left < R.Right) and (R.Left < Outset.Right) and (Outset.Top < R.Bottom)
    and (R.Top < Outset.Bottom)) then
    Exit(False);
  { far enough inside, so nothing has to be cut }
  if (R.Right <= Inset.Right) and (R.Left >= Inset.Left) and (R.Bottom <= Inset.Bottom)
    and (R.Top >= Inset.Top) then
    LineClip := nil;
  Result := True;
end;

{ into how many lines, as a power of two }
function QuadLevel(P: PSkPoint): LongInt;
var
  DX, DY: LongInt;
  D: LongWord;
begin
  { how far the curve is from a line }
  DX := SkCeilToInt(Abs((P[0].X + P[2].X) * 0.5 - P[1].X));
  DY := SkCeilToInt(Abs((P[0].Y + P[2].Y) * 0.5 - P[1].Y));
  if DX > DY then
    D := LongWord(DX) + LongWord(DY) shr 1
  else
    D := LongWord(DY) + LongWord(DX) shr 1;
  { the number of bits, so a few steps for long curves }
  if D <> 0 then
    Result := (BsrDWord(D) + 2) shr 1
  else
    Result := 0;
  if Result > kMaxQuadLevel then
    Result := kMaxQuadLevel;
end;

{ a curve with three points }
procedure THairTarget.Quad(P: PSkPoint);
var
  LineClip: PSkIRect;
  I, N: LongInt;
  T, DT: Single;
  A, B: TSkPoint;
  Tmp: array[0..1 shl kMaxQuadLevel] of TSkPoint;
begin
  if not IsVisible(P, 3, LineClip) then
    Exit;
  { so many lines }
  N := 1 shl QuadLevel(P);
  { the curve as a formula of T }
  A.X := P[2].X - (P[1].X + P[1].X) + P[0].X;
  A.Y := P[2].Y - (P[1].Y + P[1].Y) + P[0].Y;
  B := P[1] - P[0];
  B := B + B;
  T := 0;
  DT := 1 / N;
  { it begins exactly at the first point }
  Tmp[0] := P[0];
  for I := 1 to N - 1 do
  begin
    { evenly along T, not along the curve }
    T := T + DT;
    Tmp[I].X := (A.X * T + B.X) * T + P[0].X;
    Tmp[I].Y := (A.Y * T + B.Y) * T + P[0].Y;
  end;
  if not SkArePointsFinite(@Tmp[0], N) then
    { one broken point spoils all }
    Exit;
  { exactly where it ends }
  Tmp[N] := P[2];
  Lines(@Tmp[0], N + 1, LineClip);
end;

procedure THairTarget.Conic(P: PSkPoint; Weight: Single);
var
  Quads: TSkAutoConicToQuads;
  I: LongInt;
begin
  { the simpler curves that are nearly the same }
  Quads.ComputeQuads(P, Weight, 0.25);
  for I := 0 to Quads.Count - 1 do
    Quad(@Quads.Pts[I * 2]);
end;

function CubicLineCount(P: PSkPoint): LongInt;
const
  kThird: Single = 1 / 3;
  kTwoThirds: Single = 2 / 3;
var
  Diff, Tolerance: Single;
  I: LongInt;

  { how far a point is from where it would be if the curve were a line }
  function Away(const Q, Near, Far: TSkPoint): Single;
  begin
    Result := SkMax(Abs(Q.X - (kThird * Far.X + kTwoThirds * Near.X)),
      Abs(Q.Y - (kThird * Far.Y + kTwoThirds * Near.Y)));
  end;

begin
  Diff := SkMax(Away(P[1], P[0], P[3]), Away(P[2], P[3], P[0]));
  Tolerance := 1 / 8;
  { twice as many lines are four times nearer to the curve }
  for I := 0 to kMaxCubicLevel - 1 do
  begin
    { near enough }
    if Diff < Tolerance then
      Exit(1 shl I);
    Tolerance := Tolerance * 4;
  end;
  { there is a limit }
  Result := 1 shl kMaxCubicLevel;
end;

{ a part that does not turn sharply }
procedure THairTarget.CubicLines(P: PSkPoint; LineClip: PSkIRect);
var
  I, N: LongInt;
  T, DT: Single;
  A, B, C: TSkPoint;
  Tmp: array[0..1 shl kMaxCubicLevel] of TSkPoint;
begin
  N := CubicLineCount(P);
  if N > 1 then
  begin
    { the curve as a formula of T }
    A.X := P[3].X + 3 * (P[1].X - P[2].X) - P[0].X;
    A.Y := P[3].Y + 3 * (P[1].Y - P[2].Y) - P[0].Y;
    B.X := 3 * (P[2].X - (P[1].X + P[1].X) + P[0].X);
    B.Y := 3 * (P[2].Y - (P[1].Y + P[1].Y) + P[0].Y);
    C.X := 3 * (P[1].X - P[0].X);
    C.Y := 3 * (P[1].Y - P[0].Y);
    T := 0;
    { evenly along T }
    DT := 1 / N;
    for I := 1 to N - 1 do
    begin
      T := T + DT;
      Tmp[I].X := ((A.X * T + B.X) * T + C.X) * T + P[0].X;
      Tmp[I].Y := ((A.Y * T + B.Y) * T + C.Y) * T + P[0].Y;
    end;
    if not SkArePointsFinite(@Tmp[1], N - 1) then
      Exit;
  end;
  { both ends exactly }
  Tmp[0] := P[0];
  Tmp[N] := P[3];
  { as one long line }
  Lines(@Tmp[0], N + 1, LineClip);
end;

{ True if the angle is not a sharp one }
function AtMost90(const P0, Pivot, P2: TSkPoint): Boolean;
begin
  Result := SkDotProduct(P0 - Pivot, P2 - Pivot) >= 0;
end;

{ a curve with four points }
procedure THairTarget.Cubic(P: PSkPoint);
var
  LineClip: PSkIRect;
  Tmp: array[0..12] of TSkPoint;
  T, Roots: array[0..2] of Single;
  I, Count: LongInt;
begin
  if not IsVisible(P, 4, LineClip) then
    Exit;
  { it never turns back, so equal steps will do }
  if AtMost90(P[1], P[0], P[3]) and AtMost90(P[2], P[0], P[3]) and AtMost90(P[1], P[3], P[0])
    and AtMost90(P[2], P[3], P[0]) then
  begin
    CubicLines(P, LineClip);
    Exit;
  end;
  { it turns sharply somewhere: cut there }
  Count := 0;
  for I := 0 to SkFindCubicMaxCurvature(P, @Roots[0]) - 1 do
    { only within the curve }
    if (Roots[I] > 0) and (Roots[I] < 1) then
    begin
      T[Count] := Roots[I];
      Inc(Count);
    end;
  if Count = 0 then
    { all of it in one piece }
    Move(P^, Tmp[0], 4 * SizeOf(TSkPoint))
  else
    SkChopCubicAt(P, @Tmp[0], @T[0], Count);
  for I := 0 to Count do
    { each piece begins where the one before ends }
    CubicLines(@Tmp[I * 3], LineClip);
end;

{ makes the ends of an open contour longer. AtStart, AtEnd: whether P begins and ends it }
procedure ExtendPoints(Cap: TSkStrokeCap; AtStart, AtEnd: Boolean; P: PSkPoint; Count: LongInt);
var
  Outset: Single;

  { From: the end, Step: which way the others are }
  procedure Extend(From, Step: LongInt);
  var
    I, Controls: LongInt;
    Tangent: TSkPoint;
  begin
    I := From;
    Controls := Count - 1;
    repeat
      Inc(I, Step);
      { the direction to the next point that is somewhere else }
      Tangent := P[From] - P[I];
      if not Tangent.IsZero then
        Break;
      Dec(Controls);
    until Controls <= 0;
    { all are in one place, so any direction will do }
    if Tangent.IsZero then
    begin
      Tangent.SetXY(Step, 0);
      Controls := Count - 1;
    end
    else
      Tangent.Normalize;
    { all the points that are in the same place }
    I := From;
    repeat
      P[I].X := P[I].X + Tangent.X * Outset;
      P[I].Y := P[I].Y + Tangent.Y * Outset;
      Inc(I, Step);
      Inc(Controls);
    until Controls >= Count;
  end;

begin
  { half a pixel, or as much as a round end would cover }
  if Cap = kSkSquareCap then
    Outset := 0.5
  else
    Outset := 3.14159265 / 8;
  if AtStart then
    { the first point moves back }
    Extend(0, 1);
  if AtEnd then
    { the last one moves on }
    Extend(Count - 1, -1);
end;

{ all lines and curves of a path }
procedure SkHairPath(const Raw: TSkPathRaw; Clip: PSkIRect; Blitter: TSkBlitter; Cap: TSkStrokeCap;
  AntiAlias: Boolean; const Parts: TSkIRects);
var
  Target: THairTarget;
  Iter: TSkPathIter;
  Pts: array[0..3] of TSkPoint;
  First, Last: TSkPoint;
  IsClosed, HasPrevious, AtStart, AtEnd, IsDegenerate: Boolean;
  Previous: TSkPathVerb;
  VerbIndex, I, Count: LongInt;

  { whether the contour that begins with the move at Index is closed }
  function IsContourClosed(Index: LongInt): Boolean;
  begin
    repeat
      Inc(Index);
    { up to the next contour or to the close }
    until (Index >= Raw.VerbCount) or (Raw.Verbs[Index] in [kSkMove, kSkClose]);
    Result := (Index < Raw.VerbCount) and (Raw.Verbs[Index] = kSkClose);
  end;

begin
  if Raw.IsEmpty then
    { no path, no line }
    Exit;
  Target.Clip := Clip;
  Target.Parts := Parts;
  Target.Blitter := Blitter;
  Target.AntiAlias := AntiAlias;
  if Clip <> nil then
  begin
    { the clip, one pixel smaller and one pixel larger }
    Target.Inset := TSkRect.Make(Clip^);
    Target.Outset := Target.Inset.MakeOutset(1, 1);
    Target.Inset.Inset(1, 1);
    { the clip is too small to have an inside }
    if (Target.Inset.Left > Target.Inset.Right) or (Target.Inset.Top > Target.Inset.Bottom) then
      Target.Inset.SetEmpty;
  end;
  IsClosed := False;
  HasPrevious := False;
  Previous := kSkMove;
  First := TSkPoint.Make(0, 0);
  Last := First;
  VerbIndex := -1;
  Iter := Raw.Iter;
  while Iter.Next do
  begin
    { the number of this verb }
    Inc(VerbIndex);
    AtStart := HasPrevious and (Previous = kSkMove);
    { is it the last one of its contour? }
    AtEnd := (VerbIndex + 1 >= Raw.VerbCount) or (Raw.Verbs[VerbIndex + 1] in [kSkMove, kSkClose]);
    case Iter.Verb of
      kSkMove:
        begin
          { a new contour begins }
          First := Iter.Points[0];
          Last := First;
          IsClosed := (Cap <> kSkButtCap) and IsContourClosed(VerbIndex);
        end;
      kSkClose:
        begin
          { the line back to the start }
          Pts[0] := Last;
          Pts[1] := First;
          { if this is the only line it has two ends }
          if (Cap <> kSkButtCap) and AtStart then
            ExtendPoints(Cap, AtStart, AtEnd, @Pts[0], 2);
          Target.Lines(@Pts[0], 2, Clip);
        end;
    else
      { a line or a curve, with the point it begins at }
      Count := kSkPointsOfVerb[Iter.Verb] + 1;
      IsDegenerate := True;
      for I := 0 to Count - 1 do
      begin
        Pts[I] := Iter.Points[I];
        if I > 0 then
          IsDegenerate := IsDegenerate and (Pts[I] = Pts[I - 1]);
      end;
      { what is closed has no ends to be made longer }
      if (Cap <> kSkButtCap) and (not IsClosed or IsDegenerate) then
        ExtendPoints(Cap, AtStart, AtEnd, @Pts[0], Count);
      case Iter.Verb of
        { each kind in its own way }
        kSkLine: Target.Lines(@Pts[0], 2, Clip);
        kSkQuad: Target.Quad(@Pts[0]);
        kSkConic: Target.Conic(@Pts[0], Iter.Weight);
      else
        Target.Cubic(@Pts[0]);
      end;
      { the next one begins here }
      Last := Pts[Count - 1];
    end;
    if Cap <> kSkButtCap then
    begin
      { a contour that is closed ends where its longer line begins }
      if AtStart and not (Iter.Verb in [kSkMove, kSkClose]) then
        First := Pts[0];
      { for the next verb }
      HasPrevious := True;
      Previous := Iter.Verb;
    end;
  end;
end;

{ four thin lines round a rectangle }
procedure SkHairRect(const Rect: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);
var
  R: TSkIRect;
  Clipping: TSkRectClipBlitter;
begin
  { the pixels that they go through }
  R := TSkIRect.MakeLTRB(SkFloorToInt(Rect.Left), SkFloorToInt(Rect.Top),
    SkFloorToInt(Rect.Right + 1), SkFloorToInt(Rect.Bottom + 1));
  { far enough not to be seen }
  if not R.Intersect(Clip.MakeOutset(1, 1)) or not TSkIRect.Intersects(Clip, R) then
    Exit;
  Clipping := nil;
  if not Clip.Contains(R) then
  begin
    Clipping := TSkRectClipBlitter.Create(Blitter, Clip);
    Blitter := Clipping;
  end;
  { there is no room for a hole }
  if (R.Width <= 2) or (R.Height <= 2) then
    Blitter.BlitRect(R.Left, R.Top, R.Width, R.Height)
  else
  begin
    { the top, both sides and the bottom }
    Blitter.BlitH(R.Left, R.Top, R.Width);
    Blitter.BlitRect(R.Left, R.Top + 1, 1, R.Height - 2);
    Blitter.BlitRect(R.Right - 1, R.Top + 1, 1, R.Height - 2);
    Blitter.BlitH(R.Left, R.Bottom - 1, R.Width);
  end;
  Clipping.Free;
end;

{ ---- rectangles -------------------------------------------------------------------- }

procedure SkFillIRect(const R: TSkIRect; const Clip: TSkIRect; Blitter: TSkBlitter);
var
  T: TSkIRect;
begin
  { what both share }
  if T.Intersect(R, Clip) then
    Blitter.BlitRect(T.Left, T.Top, T.Width, T.Height);
end;

procedure SkFillRect(const R: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);
begin
  { whole pixels }
  SkFillIRect(R.Round, Clip, Blitter);
end;

{ the frame of a rectangle }
procedure SkFrameRect(const R: TSkRect; const Stroke: TSkPoint; const Clip: TSkIRect;
  Blitter: TSkBlitter);
var
  RX, RY: Single;
  Outer: TSkRect;
begin
  { no such line }
  if (Stroke.X < 0) or (Stroke.Y < 0) then
    Exit;
  { half of the width to each side }
  RX := Stroke.X * 0.5;
  RY := Stroke.Y * 0.5;
  Outer := TSkRect.MakeLTRB(R.Left - RX, R.Top - RY, R.Right + RX, R.Bottom + RY);
  { the line leaves no hole }
  if (R.Width <= Stroke.X) or (R.Height <= Stroke.Y) then
  begin
    { a flat one does not get longer at its ends }
    if R.Width = 0 then
    begin
      { no higher than it was }
      Outer.Top := R.Top;
      Outer.Bottom := R.Bottom;
    end;
    if R.Height = 0 then
    begin
      Outer.Left := R.Left;
      Outer.Right := R.Right;
    end;
    { the hole in the middle is gone }
    SkFillRect(Outer, Clip, Blitter);
    Exit;
  end;
  { four rectangles that do not lie over each other }
  SkFillRect(TSkRect.MakeLTRB(Outer.Left, Outer.Top, Outer.Right, Outer.Top + Stroke.Y), Clip,
    Blitter);
  SkFillRect(TSkRect.MakeLTRB(Outer.Left, Outer.Bottom - Stroke.Y, Outer.Right, Outer.Bottom), Clip,
    Blitter);
  SkFillRect(TSkRect.MakeLTRB(Outer.Left, Outer.Top + Stroke.Y, Outer.Left + Stroke.X,
    Outer.Bottom - Stroke.Y), Clip, Blitter);
  SkFillRect(TSkRect.MakeLTRB(Outer.Right - Stroke.X, Outer.Top + Stroke.Y, Outer.Right,
    Outer.Bottom - Stroke.Y), Clip, Blitter);
end;

type
  { 8 bits after the point }
  TFDot8 = LongInt;

{ rounded to eight bits }
function FixedToFDot8(X: TSkFixed): TFDot8; inline;
begin
  Result := Asr32(LongInt(X + $80), 8);
end;

{ cut off }
function FloatToFDot8(X: Single): TFDot8; inline;
begin
  Result := FloatToInt(X * 256);
end;

{ the whole pixel }
function FDot8Floor(X: TFDot8): LongInt; inline;
begin
  Result := Asr32(X, 8);
end;

{ the next one, unless it is whole }
function FDot8Ceil(X: TFDot8): LongInt; inline;
begin
  Result := Asr32(X + 255, 8);
end;

{ one row, all of it covered by Alpha }
procedure DoScanline(L, Top, R, Alpha: LongInt; Blitter: TSkBlitter);
var
  Left, Right: LongInt;
begin
  { all within one pixel }
  if FDot8Floor(L) = FDot8Floor(R - 1) then
  begin
    Blitter.BlitV(FDot8Floor(L), Top, 1, (Alpha * (R - L)) shr 8);
    Exit;
  end;
  Left := FDot8Floor(L);
  { the first pixel is covered in part only }
  if L and 255 <> 0 then
  begin
    Blitter.BlitV(Left, Top, 1, (Alpha * (256 - L and 255)) shr 8);
    Inc(Left);
  end;
  Right := FDot8Floor(R);
  if Right > Left then
    BlitRun(Blitter, Left, Top, Right - Left, Alpha);
  { and so is the last one }
  if R and 255 <> 0 then
    { what is left on the right side }
    Blitter.BlitV(Right, Top, 1, (Alpha * (R and 255)) shr 8);
end;

{ a rectangle with 8 bits behind the point }
procedure AntiFillDot8(L, T, R, B: TFDot8; Blitter: TSkBlitter; FillInner: Boolean);
var
  Top, Bottom, Height, Left, Right: LongInt;
begin
  { it has no area }
  if (L >= R) or (T >= B) then
    Exit;
  Top := FDot8Floor(T);
  { it lies within one row }
  if Top = FDot8Floor(B - 1) then
  begin
    { within one row }
    DoScanline(L, Top, R, B - T - 1, Blitter);
    Exit;
  end;
  { only the lower part of the first row }
  if T and 255 <> 0 then
  begin
    DoScanline(L, Top, R, 256 - T and 255, Blitter);
    Inc(Top);
  end;
  Bottom := FDot8Floor(B);
  Height := Bottom - Top;
  if Height > 0 then
  begin
    Left := FDot8Floor(L);
    { all within one column }
    if Left = FDot8Floor(R - 1) then
      Blitter.BlitV(Left, Top, Height, R - L - 1)
    else
    begin
      { the left side covers its pixels in part only }
      if L and 255 <> 0 then
      begin
        { the part of the pixel to its right }
        Blitter.BlitV(Left, Top, Height, 256 - L and 255);
        Inc(Left);
      end;
      Right := FDot8Floor(R);
      { the middle, which is left out for a frame }
      if (Right > Left) and FillInner then
        Blitter.BlitRect(Left, Top, Right - Left, Height);
      if R and 255 <> 0 then
        { the part of the pixel to its left }
        Blitter.BlitV(Right, Top, Height, R and 255);
    end;
  end;
  { only the upper part of the last row }
  if B and 255 <> 0 then
    DoScanline(L, Bottom, R, B and 255, Blitter);
end;

{ with smooth edges }
procedure SkAntiFillRect(const R: TSkRect; const Clip: TSkIRect; Blitter: TSkBlitter);
var
  T: TSkRect;
begin
  T := TSkRect.Make(Clip);
  { the part that can be seen }
  if T.Intersect(R) then
    AntiFillDot8(FixedToFDot8(SkFloatToFixed(T.Left)), FixedToFDot8(SkFloatToFixed(T.Top)),
      FixedToFDot8(SkFloatToFixed(T.Right)), FixedToFDot8(SkFloatToFixed(T.Bottom)), Blitter, True);
end;

{ only if it has an area }
procedure FillCheckRect(L, T, R, B: LongInt; Blitter: TSkBlitter); inline;
begin
  if (L < R) and (T < B) then
    Blitter.BlitRect(L, T, R - L, B - T);
end;

function InvAlphaMul(A, B: LongInt): Byte; inline;
begin
  { what is covered by one or the other, without counting twice what is covered by both }
  Result := Byte(A + B - MulDiv255Round(A, B));
end;

procedure InnerScanline(L, Top, R, Alpha: LongInt; Blitter: TSkBlitter);
var
  Wide, Left, Right: LongInt;
begin
  { all within one pixel }
  if FDot8Floor(L) = FDot8Floor(R - 1) then
  begin
    Wide := R - L;
    { 256 becomes 255 }
    Dec(Wide, Wide shr 8);
    { one pixel alone }
    Blitter.BlitV(FDot8Floor(L), Top, 1, InvAlphaMul(Alpha, Wide));
    Exit;
  end;
  Left := FDot8Floor(L);
  if L and 255 <> 0 then
  begin
    { the first one }
    Blitter.BlitV(Left, Top, 1, InvAlphaMul(Alpha, L and 255));
    Inc(Left);
  end;
  Right := FDot8Floor(R);
  if Right > Left then
    { the middle }
    BlitRun(Blitter, Left, Top, Right - Left, Alpha);
  if R and 255 <> 0 then
    { what lies to the right of the inner side is covered }
    Blitter.BlitV(Right, Top, 1, InvAlphaMul(Alpha, not R and 255));
end;

{ the pixels that the inner side of a frame goes through }
procedure InnerStrokeDot8(L, T, R, B: TFDot8; Blitter: TSkBlitter);
var
  Top, Bottom, Height: LongInt;
begin
  Top := FDot8Floor(T);
  { within one row }
  if Top = FDot8Floor(B - 1) then
  begin
    { what the hole leaves of this row }
    if 256 - (B - T) <> 0 then
      InnerScanline(L, Top, R, 256 - (B - T), Blitter);
    Exit;
  end;
  if T and 255 <> 0 then
  begin
    { the row above the hole starts }
    InnerScanline(L, Top, R, T and 255, Blitter);
    Inc(Top);
  end;
  Bottom := FDot8Floor(B);
  Height := Bottom - Top;
  if Height > 0 then
  begin
    if L and 255 <> 0 then
      { the pixels at the left side of the hole }
      Blitter.BlitV(FDot8Floor(L), Top, Height, L and 255);
    if R and 255 <> 0 then
      { and those at the right side }
      Blitter.BlitV(FDot8Floor(R), Top, Height, not R and 255);
  end;
  if B and 255 <> 0 then
    { the last row of the hole }
    InnerScanline(L, Bottom, R, not B and 255, Blitter);
end;

{ a side thinner than a pixel is drawn within one, not half in each of two }
procedure AlignThinStroke(var Edge1, Edge2: TFDot8); inline;
begin
  if FDot8Floor(Edge1) = FDot8Floor(Edge2) then
  begin
    { both sides move by the same amount }
    Dec(Edge2, Edge1 and 255);
    Edge1 := Edge1 and not 255;
  end;
end;

{ a frame with smooth edges }
procedure SkAntiFrameRect(const R: TSkRect; const Stroke: TSkPoint; const Clip: TSkIRect;
  Blitter: TSkBlitter);
var
  RX, RY: Single;
  OuterL, OuterT, OuterR, OuterB, InnerL, InnerT, InnerR, InnerB: TFDot8;
  Outer, Inner: TSkIRect;
  Clipping: TSkRectClipBlitter;
begin
  { half of the width to each side }
  RX := Stroke.X * 0.5;
  RY := Stroke.Y * 0.5;
  { a line has no corners to go round }
  if R.Width = 0 then
    RY := 0;
  if R.Height = 0 then
    RX := 0;
  { the outer side }
  OuterL := FloatToFDot8(R.Left - RX);
  OuterT := FloatToFDot8(R.Top - RY);
  OuterR := FloatToFDot8(R.Right + RX);
  OuterB := FloatToFDot8(R.Bottom + RY);
  { all pixels that are touched }
  Outer := TSkIRect.MakeLTRB(FDot8Floor(OuterL), FDot8Floor(OuterT), FDot8Ceil(OuterR),
    FDot8Ceil(OuterB));
  { nothing can be seen of it }
  if not TSkIRect.Intersects(Clip, Outer) then
    Exit;
  Clipping := nil;
  { it reaches beyond the clip }
  if not Clip.Contains(Outer) then
  begin
    Clipping := TSkRectClipBlitter.Create(Blitter, Clip);
    Blitter := Clipping;
  end;
  { what is left of the width goes inwards }
  RX := Stroke.X - RX;
  RY := Stroke.Y - RY;
  { the inner side }
  InnerL := FloatToFDot8(R.Left + RX);
  InnerT := FloatToFDot8(R.Top + RY);
  InnerR := FloatToFDot8(R.Right - RX);
  InnerB := FloatToFDot8(R.Bottom - RY);
  if (Stroke.X < 1) or (Stroke.Y < 1) then
  begin
    { each of the four sides }
    AlignThinStroke(OuterL, InnerL);
    AlignThinStroke(OuterT, InnerT);
    AlignThinStroke(InnerR, OuterR);
    AlignThinStroke(InnerB, OuterB);
  end;
  { the pixels that the outer side goes through, without those in the middle }
  AntiFillDot8(OuterL, OuterT, OuterR, OuterB, Blitter, False);
  Outer := TSkIRect.MakeLTRB(FDot8Ceil(OuterL), FDot8Ceil(OuterT), FDot8Floor(OuterR),
    FDot8Floor(OuterB));
  { there is no hole }
  if (InnerL >= InnerR) or (InnerT >= InnerB) then
    FillCheckRect(Outer.Left, Outer.Top, Outer.Right, Outer.Bottom, Blitter)
  else
  begin
    Inner := TSkIRect.MakeLTRB(FDot8Floor(InnerL), FDot8Floor(InnerT), FDot8Ceil(InnerR),
      FDot8Ceil(InnerB));
    { four rectangles that do not lie over each other }
    FillCheckRect(Outer.Left, Outer.Top, Outer.Right, Inner.Top, Blitter);
    FillCheckRect(Outer.Left, Inner.Top, Inner.Left, Inner.Bottom, Blitter);
    FillCheckRect(Inner.Right, Inner.Top, Outer.Right, Inner.Bottom, Blitter);
    FillCheckRect(Outer.Left, Inner.Bottom, Outer.Right, Outer.Bottom, Blitter);
    InnerStrokeDot8(InnerL, InnerT, InnerR, InnerB, Blitter);
  end;
  Clipping.Free;
end;

end.
