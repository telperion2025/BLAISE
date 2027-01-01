{ skia.mask_blur - shapes with soft edges, as shadows have them. After
  src/core/SkMaskBlurFilter.cpp, SkBlurMask.cpp, SkBlurMaskFilterImpl.cpp, SkMaskFilterBase.cpp,
  SkGaussFilter.cpp and SkDraw.cpp of the Skia that is in Chromium 150. Copyright 2006, 2017
  The Android Open Source Project and Google LLC. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/skia.txt.

  What is different here:
  - only the usual style, with both sides of the edge blurred, is here;
  - a wide blur goes over a row once, not from both ends: the sums are whole numbers, so that
    the result is the same;
  - the blurred masks of the last shapes are kept for the next time, 32 of them and 4 MB in all.
    Everything that a mask depends on is its key, and every number of the key is compared in
    full, never by a hash. A lock goes around the store, because tiles are drawn by several
    threads at once, but not around the blurring. A mask that is being drawn stays until its
    last user is done, also when it is thrown out of the store. }
unit skia.mask_blur;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.blitter, skia.matrix, skia.path, skia.raster_clip, skia.rect, skia.rrect;

type
  { a mask with bytes of its own }
  TSkOwnMask = record
    { where it lies on the picture }
    Bounds: TSkIRect;
    { row after row }
    Bytes: array of Byte;
    function Width: LongInt; inline;
    function Height: LongInt; inline;
    procedure Allocate;
    function AsMask: TSkMask;
  end;

  TSkMaskBlur = record
  private
    { how wide the blur is in pixels }
    function DeviceSigma(const CTM: TSkMatrix): Single;
  public
    { 0: not blurred }
    Sigma: Single;
    { Sigma is for the device, whatever the matrix is }
    IgnoresCTM: Boolean;
    class operator Initialize(var B: TSkMaskBlur);
    class function Make(ASigma: Single; RespectCTM: Boolean = True): TSkMaskBlur; static;
    function IsNone: Boolean; inline;
    { draws the shape, which is in pixels of the device already, blurred. False: nothing was
      drawn, and the shape is to be drawn some other way }
    function DrawPath(const Raw: TSkPathRaw; const CTM: TSkMatrix; var Clip: TSkRasterClip;
      Blitter: TSkBlitter; IsFill: Boolean): Boolean;
    function DrawRRect(const R: TSkRRect; const CTM: TSkMatrix; var Clip: TSkRasterClip;
      Blitter: TSkBlitter): Boolean;
    { False: too little to be seen, and there is no Dst }
    function BlurMask(const Src: TSkOwnMask; const CTM: TSkMatrix; out Dst: TSkOwnMask): Boolean;
  end;

{ for the test: whether blurred masks are kept for the next time. Turning it off empties the store }
procedure UseMaskStore(On: Boolean);
{ for the test: throw all kept masks away }
procedure ClearMaskStore;
{ for the test: how often a kept mask was found }
function MaskStoreHits: QWord;
{ for the test: how many masks are kept, and how many bytes they have together }
procedure MaskStoreKept(out Masks: LongInt; out Bytes: Int64);

implementation

uses Math, base.threading.worker_pool, skia.a8_blitter, skia.geometry, skia.pixmap, skia.scan_hair;

const
  { of the short blurs: how far they can reach }
  kMaxSmallRadius = 4;

type
  TGauss = array[0..7] of Double;
  TFactors = array[0..kMaxSmallRadius] of Word;

  { three averages, one after the other, of Window pixels each. When that is even, the last one
    is of one more }
  TBoxes = record
    Window, Border: LongInt;
    Weight: QWord;
    class function Make(Sigma: Double): TBoxes; static;
    { from a row to a column, so that doing it twice gives an upright picture }
    procedure Blur(Src: PByte; SrcCount: LongInt; Dst: PByte; DstStep: LongInt);
  end;

  TRectsResult = (kDrawn, kFailed, kNotForRects);

function TSkOwnMask.Width: LongInt;
begin
  Result := Bounds.Right - Bounds.Left;
end;

function TSkOwnMask.Height: LongInt;
begin
  Result := Bounds.Bottom - Bounds.Top;
end;

{ room for all of its bytes }
procedure TSkOwnMask.Allocate;
begin
  { all bytes start with 0 }
  Bytes := nil;
  SetLength(Bytes, PtrInt(Width) * Height);
end;

function TSkOwnMask.AsMask: TSkMask;
begin
  Result.Image := Pointer(Bytes);
  Result.Bounds := Bounds;
  Result.RowBytes := Width;
  Result.Format := kSkMaskA8;
end;

{ ---- short blurs ------------------------------------------------------------------- }

procedure Normalize(var Gauss: TGauss; Count: LongInt);
var
  Sum: Double;
  I: LongInt;
begin
  Sum := 0;
  { the smallest first, so that less is lost by rounding }
  for I := Count - 1 downto 1 do
    Sum := Sum + 2 * Gauss[I];
  Sum := Sum + Gauss[0];
  for I := 0 to Count - 1 do
    Gauss[I] := Gauss[I] / Sum;
  { all of them together are exactly 1 }
  Sum := 0;
  for I := Count - 1 downto 1 do
    Sum := Sum + 2 * Gauss[I];
  Gauss[0] := 1 - Sum;
end;

{ modified Bessel functions of the first kind }
function BesselI(Order: LongInt; T: Double): Double;
var
  Quarter, Factor: Double;
  K: LongInt;
begin
  { a sum whose parts get smaller quickly }
  Quarter := T * T / 4;
  if Order = 0 then
    Result := 1
  else
    Result := T / 2;
  Factor := Result;
  K := 1;
  { until the parts do not matter any more }
  while Factor > 1 / 1000000 do
  begin
    Factor := Factor * (Quarter / (K * (K + Order)));
    Result := Result + Factor;
    Inc(K);
  end;
end;

{ how much each pixel gets of those at 0, 1, 2 ... from it. The result is how far it reaches }
function SmallFactors(Sigma: Double; out Factors: TFactors): LongInt;
var
  Variance, D: Double;
  B, Gauss: TGauss;
  I, N: LongInt;
begin
  Variance := Sigma * Sigma;
  D := Exp(Variance);
  { the first two, and all others from the two before }
  B[0] := BesselI(0, Variance);
  B[1] := BesselI(1, Variance);
  Gauss[0] := B[0] / D;
  Gauss[1] := B[1] / D;
  N := 1;
  { until a pixel has less than a hundredth }
  while Gauss[N] > 1 / 100 do
  begin
    B[N + 1] := -(2 * N / Variance) * B[N] + B[N - 1];
    Gauss[N + 1] := B[N + 1] / D;
    Inc(N);
  end;
  Normalize(Gauss, N);
  FillChar(Factors, SizeOf(Factors), 0);
  for I := 0 to N - 1 do
    { as fractions of 65536 }
    Factors[I] := Word(Floor(Gauss[I] * 65536 + 0.5));
  Result := N - 1;
end;

{ Count + 2 * Radius bytes come out }
procedure SmallBlur(Src: PByte; SrcStep, Count: LongInt; Dst: PByte; DstStep: LongInt;
  const Factors: TFactors; Radius: LongInt; Sums: PWord);
var
  I, K: LongInt;
  S: LongWord;
  Part: Word;
begin
  for I := 0 to Count + 2 * Radius - 1 do
    { half of the last bit, for rounding }
    Sums[I] := $80;
  for I := 0 to Count - 1 do
  begin
    S := LongWord(Src^) shl 8;
    Inc(Src, SrcStep);
    { empty pixels add nothing }
    if S = 0 then
      Continue;
    Inc(Sums[I + Radius], (S * Factors[0]) shr 16);
    { the same to the left and to the right }
    for K := 1 to Radius do
    begin
      Part := (S * Factors[K]) shr 16;
      Inc(Sums[I + Radius - K], Part);
      Inc(Sums[I + Radius + K], Part);
    end;
  end;
  { the sums have 16 bits, and the mask has 8 }
  for I := 0 to Count + 2 * Radius - 1 do
  begin
    Dst^ := Sums[I] shr 8;
    Inc(Dst, DstStep);
  end;
end;

{ ---- wide blurs -------------------------------------------------------------------- }

class function TBoxes.Make(Sigma: Double): TBoxes;
var
  Divisor: LongInt;
begin
  { how wide three averages have to be to look like the bell curve }
  Result.Window := Max(1, Floor(Sigma * 3 * Sqrt(2 * Pi) / 4 + 0.5));
  Divisor := Result.Window * Result.Window * Result.Window;
  { an even one leans to one side, so the last one is one wider }
  if Odd(Result.Window) then
    Result.Border := 3 * ((Result.Window - 1) div 2)
  else
  begin
    Result.Border := 3 * (Result.Window div 2) - 1;
    Inc(Divisor, Result.Window * Result.Window);
  end;
  { multiplied with this instead of divided }
  Result.Weight := QWord(Trunc(Double(4294967296.0) / Divisor + 0.5));
end;

procedure TBoxes.Blur(Src: PByte; SrcCount: LongInt; Dst: PByte; DstStep: LongInt);
var
  Buffer: array of LongWord;
  Size0, Size2, I, C0, C2: LongInt;
  Edge, Sum0, Sum1, Sum2: LongWord;
begin
  { a value leaves the sum after as many steps }
  Size0 := Window - 1;
  Size2 := Size0 + Ord(not Odd(Window));
  Buffer := nil;
  { with room for one, should there be none }
  SetLength(Buffer, 2 * Size0 + Size2 + 3);
  C0 := 0;
  C2 := 0;
  Sum0 := 0;
  Sum1 := 0;
  Sum2 := 0;
  for I := 0 to SrcCount + 2 * Border - 1 do
  begin
    Edge := 0;
    { after the end of the row empty pixels follow }
    if I < SrcCount then
      Edge := Src[I];
    { each sum adds up the one before }
    Inc(Sum0, Edge);
    Inc(Sum1, Sum0);
    Inc(Sum2, Sum1);
    Dst^ := (Weight * Sum2 + QWord($80000000)) shr 32;
    Inc(Dst, DstStep);
    { the oldest values are taken away again }
    if Size2 > 0 then
    begin
      Dec(Sum2, Buffer[2 * Size0 + C2]);
      Buffer[2 * Size0 + C2] := Sum1;
      Inc(C2);
      if C2 = Size2 then
        C2 := 0;
    end
    else
      Sum2 := 0;
    { the first two }
    if Size0 > 0 then
    begin
      Dec(Sum1, Buffer[Size0 + C0]);
      Buffer[Size0 + C0] := Sum0;
      Dec(Sum0, Buffer[C0]);
      Buffer[C0] := Edge;
      Inc(C0);
      if C0 = Size0 then
        C0 := 0;
    end
    { a window of one pixel only copies }
    else
    begin
      Sum1 := 0;
      Sum0 := 0;
    end;
  end;
end;

{ ---- masks ------------------------------------------------------------------------- }

{ how much the blur adds on each side. False: there is none }
function MarginOf(Sigma: Single; out Margin: LongInt): Boolean;
var
  S: Double;
  Factors: TFactors;
begin
  Margin := 0;
  S := EnsureRange(Double(Sigma), 0, 135);
  { less than that is not seen }
  if S < 1 / 3 then
    Exit(False);
  { weak ones exactly, wide ones by averages }
  if S < 2 then
    Margin := SmallFactors(S, Factors)
  else
    Margin := TBoxes.Make(S).Border;
  Result := True;
end;

{ along the rows, and then along the columns }
function BlurBySigma(const Src: TSkOwnMask; Sigma: Single; out Dst: TSkOwnMask): Boolean;
var
  Margin, W, H, NewW, NewH, I: LongInt;
  S: Double;
  Factors: TFactors;
  Boxes: TBoxes;
  Between: array of Byte;
  Sums: array of Word;
begin
  { nothing to blur }
  if not MarginOf(Sigma, Margin) then
    Exit(False);
  W := Src.Width;
  H := Src.Height;
  { the mask gets larger by what the blur reaches }
  Dst.Bounds := Src.Bounds.MakeOutset(Margin, Margin);
  Dst.Allocate;
  NewW := Dst.Width;
  NewH := Dst.Height;
  if (W <= 0) or (H <= 0) then
    Exit(False);
  Between := nil;
  S := EnsureRange(Double(Sigma), 0, 135);
  if S < 2 then
  begin
    { columns first }
    SmallFactors(S, Factors);
    SetLength(Between, W * NewH);
    Sums := nil;
    SetLength(Sums, Max(NewW, NewH));
    for I := 0 to W - 1 do
      SmallBlur(@Src.Bytes[I], W, H, @Between[I], W, Factors, Margin, Pointer(Sums));
    for I := 0 to NewH - 1 do
      SmallBlur(@Between[I * W], 1, W, @Dst.Bytes[I * NewW], 1, Factors, Margin, Pointer(Sums));
  end
  else
  begin
    { rows first }
    Boxes := TBoxes.Make(S);
    SetLength(Between, H * NewW);
    for I := 0 to H - 1 do
      Boxes.Blur(@Src.Bytes[I * W], W, @Between[I], H);
    for I := 0 to NewW - 1 do
      Boxes.Blur(@Between[I * H], H, @Dst.Bytes[I], NewW);
  end;
  Result := True;
end;

{ the part of Path that is within Mask.Bounds }
procedure DrawIntoMask(var Mask: TSkOwnMask; const Path: TSkPath; IsFill: Boolean);
var
  Device: TSkPixmap;
  Clip: TSkRasterClip;
  Blitter: TSkBlitter;
  Moved: TSkPath;
begin
  Mask.Allocate;
  { the bytes of the mask are what is drawn on }
  Device.Pixels := Pointer(Mask.Bytes);
  Device.Width := Mask.Width;
  Device.Height := Mask.Height;
  Device.RowBytes := Mask.Width;
  Device.Format := kSkA8;
  Device.IsOpaque := False;
  Clip := TSkRasterClip.Make(Device.Bounds);
  { the mask begins where its bounds do }
  if (Mask.Bounds.Left = 0) and (Mask.Bounds.Top = 0) then
    Moved := Path
  else
    Moved := Path.Transform(TSkMatrix.Translate(-Mask.Bounds.Left, -Mask.Bounds.Top));
  if not Moved.IsFinite then
    Exit;
  Blitter := SkCreateA8Blitter(Device, False);
  { a filled shape, or a thin line }
  if IsFill then
    Clip.AntiFillPath(Moved.Raw(True), Blitter)
  else
    Clip.HairPath(Moved.Raw(True), Blitter, kSkButtCap, True);
  Blitter.Free;
end;

{ ---- masks that are kept for the next time ------------------------------------------ }

const
  { how many blurred masks are kept, and how many bytes they may have together }
  kKeptMasks = 32;
  kKeptBytes = 4 * 1024 * 1024;

type
  { which way a kept mask was made, so that masks of different ways are not taken for each other }
  TKeptMaskKind = (kKeptRRect, kKeptRect, kKeptRectHole);

  { everything that the bytes of a kept mask depend on. Every number of the key is compared in
    full, never by a hash. What a kind does not need stays 0. }
  TKeptMaskKey = record
    Kind: TKeptMaskKind;
    { the blur in pixels of the device }
    Sigma: Single;
    { kKeptRRect: the size of the small shape, which is laid at 0, 0. kKeptRect: the size of the
      blurred bounds, which is all that the bytes of a rectangle's mask depend on }
    Width, Height: LongInt;
    { kKeptRRect: its radii in pixels of the device }
    Radii: TSkRadii;
    { kKeptRectHole: the small shape, with the part of its position behind the point, which does
      change the mask here }
    Rect: TSkRect;
    { kKeptRectHole: the hole in it }
    Hole: TSkRect;
  end;

  { a kept mask, with what it depends on }
  TKeptMask = record
    Key: TKeptMaskKey;
    Mask: TSkOwnMask;
    { when it was used last, so that the one used longest ago is thrown out first }
    Used: QWord;
  end;

var
  { the masks that are kept }
  KeptMasks: array[0..kKeptMasks - 1] of TKeptMask;
  { how many of them there are, and how many bytes they have together }
  KeptCount: LongInt;
  KeptBytes: Int64;
  { counts up with every use, to find the one that was used longest ago }
  KeptClock: QWord;
  { how often a kept mask was found }
  KeptFound: QWord;
  { whether masks are kept at all. It is asked without the lock: a stale answer costs a blur or
    a kept mask, and never changes what is drawn }
  KeptOn: Boolean;
  { around all of it, because tiles are drawn by several threads at once }
  KeptLock: TPieceLock;

{ two numbers are the same only bit for bit, so that never two different ones are taken as the same }
function SameSingle(A, B: Single): Boolean;
begin
  Result := PLongWord(@A)^ = PLongWord(@B)^;
end;

function SameRect(const A, B: TSkRect): Boolean;
begin
  Result := SameSingle(A.Left, B.Left) and SameSingle(A.Top, B.Top) and
    SameSingle(A.Right, B.Right) and SameSingle(A.Bottom, B.Bottom);
end;

{ all the numbers of the key, compared in full }
function SameKey(const A, B: TKeptMaskKey): Boolean;
var
  Corner: TSkRRectCorner;
begin
  Result := (A.Kind = B.Kind) and (A.Width = B.Width) and (A.Height = B.Height) and
    SameSingle(A.Sigma, B.Sigma) and SameRect(A.Rect, B.Rect) and SameRect(A.Hole, B.Hole);
  if not Result then
    Exit;
  for Corner := kSkUpperLeft to kSkLowerLeft do
    if not (SameSingle(A.Radii[Corner].X, B.Radii[Corner].X) and
      SameSingle(A.Radii[Corner].Y, B.Radii[Corner].Y)) then
      Exit(False);
end;

{ looks for a mask that was made for the same numbers. False: there is none, and it must be made.
  The lock is not held while it is made }
function FindKeptMask(const Key: TKeptMaskKey; out Mask: TSkOwnMask): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if not KeptOn then
    Exit;
  KeptLock.Enter;
  for I := 0 to KeptCount - 1 do
    if SameKey(KeptMasks[I].Key, Key) then
    begin
      { the bytes count their own users, which is safe between threads while IsMultiThread is
        set, and no piece runs without it }
      Mask := KeptMasks[I].Mask;
      Inc(KeptClock);
      KeptMasks[I].Used := KeptClock;
      Inc(KeptFound);
      Result := True;
      Break;
    end;
  KeptLock.Leave;
end;

{ throws out the mask that was used longest ago. It stays alive while somebody is still drawing
  with it, because the bytes count their own users }
procedure DropOldestKeptMask;
var
  I, Oldest: LongInt;
  Bytes: Int64;
begin
  Oldest := 0;
  for I := 1 to KeptCount - 1 do
    if KeptMasks[I].Used < KeptMasks[Oldest].Used then
      Oldest := I;
  Bytes := Int64(Length(KeptMasks[Oldest].Mask.Bytes));
  { the last one takes its place }
  Dec(KeptCount);
  if Oldest <> KeptCount then
    KeptMasks[Oldest] := KeptMasks[KeptCount];
  { the slot that is free now must not keep its mask }
  KeptMasks[KeptCount] := Default(TKeptMask);
  KeptBytes := KeptBytes - Bytes;
end;

{ keeps a mask for the next time, if there is room for it }
procedure KeepMask(const Key: TKeptMaskKey; const Mask: TSkOwnMask);
var
  I: LongInt;
  Bytes: Int64;
begin
  if not KeptOn then
    Exit;
  Bytes := Int64(Length(Mask.Bytes));
  { one on its own may not take more than all of them may }
  if Bytes > kKeptBytes then
    Exit;
  KeptLock.Enter;
  { another thread may have kept a mask for the same numbers while this one blurred. One of them
    is kept, and this one is thrown away. They are the same bit for bit, so it does not matter
    which one is drawn. It is not counted as found: the mask was blurred here }
  for I := 0 to KeptCount - 1 do
    if SameKey(KeptMasks[I].Key, Key) then
    begin
      Inc(KeptClock);
      KeptMasks[I].Used := KeptClock;
      KeptLock.Leave;
      Exit;
    end;
  { room must be made, and the ones used longest ago go first }
  while (KeptCount = kKeptMasks) or (KeptBytes + Bytes > kKeptBytes) do
    DropOldestKeptMask;
  KeptMasks[KeptCount].Key := Key;
  KeptMasks[KeptCount].Mask := Mask;
  Inc(KeptClock);
  KeptMasks[KeptCount].Used := KeptClock;
  Inc(KeptCount);
  KeptBytes := KeptBytes + Bytes;
  KeptLock.Leave;
end;

{ for the test: whether masks are kept at all. Turning it off empties the store }
procedure UseMaskStore(On: Boolean);
begin
  KeptLock.Enter;
  KeptOn := On;
  KeptLock.Leave;
  if not On then
    ClearMaskStore;
end;

{ for the test: throw all kept masks away }
procedure ClearMaskStore;
var
  I: LongInt;
begin
  KeptLock.Enter;
  for I := 0 to KeptCount - 1 do
    KeptMasks[I] := Default(TKeptMask);
  KeptCount := 0;
  KeptBytes := 0;
  KeptLock.Leave;
end;

{ for the test: how often a kept mask was found. Only what FindKeptMask finds is counted; a mask
  that another thread kept while this one was blurring was blurred here, and is not counted }
function MaskStoreHits: QWord;
begin
  KeptLock.Enter;
  Result := KeptFound;
  KeptLock.Leave;
end;

{ for the test: how many masks are kept, and how many bytes they have together }
procedure MaskStoreKept(out Masks: LongInt; out Bytes: Int64);
begin
  KeptLock.Enter;
  Masks := KeptCount;
  Bytes := KeptBytes;
  KeptLock.Leave;
end;

{ ---- blurred rectangles ------------------------------------------------------------ }

{ of a parabola put together of three pieces, which is close to the bell curve }
function GaussianIntegral(X: Single): Single;
var
  X2, X3: Single;
begin
  { beyond the curve }
  if X > Single(1.5) then
    Exit(0);
  if X < Single(-1.5) then
    Exit(1);
  X2 := X * X;
  X3 := X2 * X;
  { the three pieces: right, middle and left }
  if X > Single(0.5) then
    Exit(Single(0.5625) - Single(Single(Single(X3 / Single(6)) -
      Single(Single(Single(3) * X2) * Single(0.25))) + Single(Single(1.125) * X)));
  if X > Single(-0.5) then
    Exit(Single(0.5) - Single(Single(Single(0.75) * X) - Single(X3 / Single(3))));
  Result := Single(0.4375) + Single(Single(Single(-X3 / Single(6)) -
    Single(Single(Single(3) * X2) * Single(0.25))) - Single(Single(1.125) * X));
end;

{ one row across a rectangle, as all of its rows look alike }
procedure BlurredScanline(Pixels: PByte; Width: LongInt; Sigma: Single);
var
  Profile: array of Byte;
  Size, Center, Sharp, X, At: LongInt;
  Inverse, Span, G: Single;
begin
  { from the first change up to the full value }
  Size := SkCeilToInt(Single(6) * Sigma);
  Profile := nil;
  SetLength(Profile, Size);
  Center := Size shr 1;
  Inverse := Single(1) / Single(Single(2) * Sigma);
  Profile[0] := 255;
  { how a single edge looks when it is soft }
  for X := 1 to Size - 1 do
    Profile[X] := 255 - Byte(Trunc(Single(Single(255) *
      GaussianIntegral(Single(Single(Center - X) - Single(0.5)) * Inverse))));
  { what is left between the two soft edges }
  Sharp := Width - Size;
  Center := (Size and not 1) - 1;
  for X := 0 to Width - 1 do
    { wide enough, so both edges are apart }
    if LongWord(Size) <= LongWord(Sharp) then
    begin
      At := SarLongint(Abs(X * 2 + 1 - Width) - (Sharp - Center), 1);
      if At < 0 then
        At := 0;
      Pixels[X] := Profile[At];
    end
    else
    begin
      { a narrow one never gets to the full value }
      Span := Single(LongWord(Sharp)) / Single(Single(2) * Sigma);
      G := Single(1.5) - Single(Single(Single(X) + Single(0.5)) / Single(Single(2) * Sigma));
      Pixels[X] := Byte(Trunc(Single(Single(255) *
        Single(GaussianIntegral(G) - GaussianIntegral(Single(G + Span))))));
    end;
end;

function BlurredRectBounds(const R: TSkRect; Sigma: Single; out Bounds: TSkIRect): Boolean;
var
  Size, Pad: LongInt;
begin
  Size := SkCeilToInt(Single(6) * Sigma);
  { half of the soft edge lies outside }
  Pad := Size div 2;
  Bounds := TSkIRect.MakeLTRB(SkRoundToInt(Single(R.Left - Pad)), SkRoundToInt(Single(R.Top - Pad)),
    SkRoundToInt(Single(R.Right + Pad)), SkRoundToInt(Single(R.Bottom + Pad)));
  Result := Size > 0;
end;

{ a rectangle needs only one row and one column }
function BlurRect(const R: TSkRect; Sigma: Single; out Dst: TSkOwnMask): Boolean;
var
  Row, Column: array of Byte;
  X, Y, W: LongInt;
begin
  if not BlurredRectBounds(R, Sigma, Dst.Bounds) or Dst.Bounds.IsEmpty then
    Exit(False);
  Dst.Allocate;
  W := Dst.Width;
  Row := nil;
  Column := nil;
  SetLength(Row, W);
  SetLength(Column, Dst.Height);
  { one row and one column are enough, as the directions do not touch each other }
  BlurredScanline(Pointer(Row), W, Sigma);
  BlurredScanline(Pointer(Column), Dst.Height, Sigma);
  for Y := 0 to Dst.Height - 1 do
    for X := 0 to W - 1 do
      Dst.Bytes[Y * W + X] := SkMulDiv255Round(Row[X], Column[Y]);
  Result := True;
end;

{ ---- nine pieces: corners, edges and the middle ------------------------------------ }

{ only the row and the column at CX, CY of Mask are stretched, until all of it covers Outer }
procedure DrawNineClipped(const Mask: TSkMask; const Outer: TSkIRect; CX, CY: LongInt;
  FillCenter: Boolean; const Clip: TSkIRect; Blitter: TSkBlitter);

  { part of Mask, with its corner at X, Y }
  procedure Corner(L, T, R, B, X, Y: LongInt);
  var
    M: TSkMask;
    Shown: TSkIRect;
  begin
    if (R <= L) or (B <= T) then
      Exit;
    M := Mask;
    { the same bytes, seen from another corner }
    M.Image := Mask.Addr8(L, T);
    M.Bounds := TSkIRect.MakeXYWH(X, Y, R - L, B - T);
    Shown := M.Bounds;
    if Shown.Intersect(Clip) then
      Blitter.BlitMask(M, Shown);
  end;

  { all pixels of a row are alike }
  procedure Rows(const Piece: TSkIRect; Shift: LongInt);
  var
    R: TSkIRect;
    Y, Width: LongInt;
    Runs: array of SmallInt;
    Alpha: array of Byte;
  begin
    { only what can be seen }
    R := Piece;
    if not R.Intersect(Clip) then
      Exit;
    Width := R.Right - R.Left;
    Runs := nil;
    Alpha := nil;
    SetLength(Runs, Width + 1);
    SetLength(Alpha, Width + 1);
    { each line of the piece }
    for Y := R.Top to R.Bottom - 1 do
    begin
      { the blitter may change them }
      Runs[0] := Width;
      Runs[Width] := 0;
      Alpha[0] := Mask.Addr8(CX, Y + Shift)^;
      Blitter.BlitAntiH(R.Left, Y, Pointer(Alpha), Pointer(Runs));
    end;
  end;

  { all pixels of a column are alike }
  procedure Columns(const Piece: TSkIRect; Shift: LongInt);
  var
    M: TSkMask;
    R: TSkIRect;
  begin
    R := Piece;
    if not R.Intersect(Clip) then
      Exit;
    M.Image := Mask.Addr8(R.Left + Shift, CY);
    M.Bounds := R;
    { each row reads the same bytes again }
    M.RowBytes := 0;
    M.Format := kSkMaskA8;
    Blitter.BlitMask(M, R);
  end;

var
  B, Inner, R: TSkIRect;
begin
  B := Mask.Bounds;
  { the four corners stay as they are }
  Corner(B.Left, B.Top, CX, CY, Outer.Left, Outer.Top);
  Corner(CX + 1, B.Top, B.Right, CY, Outer.Right - (B.Right - CX - 1), Outer.Top);
  Corner(B.Left, CY + 1, CX, B.Bottom, Outer.Left, Outer.Bottom - (B.Bottom - CY - 1));
  Corner(CX + 1, CY + 1, B.Right, B.Bottom, Outer.Right - (B.Right - CX - 1),
    Outer.Bottom - (B.Bottom - CY - 1));
  { what lies between the corners }
  Inner := TSkIRect.MakeLTRB(Outer.Left + CX - B.Left, Outer.Top + CY - B.Top,
    Outer.Right + (CX + 1 - B.Right), Outer.Bottom + (CY + 1 - B.Bottom));
  R := Inner;
  if FillCenter and R.Intersect(Clip) then
    Blitter.BlitRect(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
  { above and below, and then left and right }
  Rows(TSkIRect.MakeLTRB(Inner.Left, Outer.Top, Inner.Right, Inner.Top), B.Top - Outer.Top);
  Rows(TSkIRect.MakeLTRB(Inner.Left, Inner.Bottom, Inner.Right, Outer.Bottom), B.Bottom - Outer.Bottom);
  Columns(TSkIRect.MakeLTRB(Outer.Left, Inner.Top, Inner.Left, Inner.Bottom), B.Left - Outer.Left);
  Columns(TSkIRect.MakeLTRB(Inner.Right, Inner.Top, Outer.Right, Inner.Bottom), B.Right - Outer.Right);
end;

procedure DrawNine(Mask: TSkMask; const Outer: TSkIRect; CX, CY: LongInt; FillCenter: Boolean;
  var Clip: TSkRasterClip; Blitter: TSkBlitter);
var
  Shown: TSkIRect;
  W: TSkRasterClip.TWrapper;
begin
  { the mask begins at 0, 0 from here on }
  Mask.Bounds := TSkIRect.MakeWH(Mask.Bounds.Width, Mask.Bounds.Height);
  Shown := Outer;
  if not Shown.Intersect(Clip.Bounds) then
    Exit;
  W := Clip.Wrap(Blitter);
  DrawNineClipped(Mask, Outer, CX, CY, FillCenter, Shown, W.Blitter);
  W.Done;
end;

{ True if any number is larger than Limit }
function Exceeds(const R: TSkRect; Limit: Single): Boolean;
begin
  Result := (R.Left < -Limit) or (R.Top < -Limit) or (R.Right > Limit) or (R.Bottom > Limit) or
    (R.Width > Limit) or (R.Height > Limit);
end;

{ Count is 1, or 2 for a rectangle with a hole }
function DrawRects(const Outer, Hole: TSkRect; Count: LongInt; Sigma: Single; var Clip: TSkRasterClip;
  Blitter: TSkBlitter): TRectsResult;
var
  Src, Blurred: TSkOwnMask;
  Dst, Inner, SmallBounds: TSkIRect;
  Margin, CX, CY, SmallW, SmallH: LongInt;
  DX, DY: Single;
  Small, SmallHole: TSkRect;
  Builder: TSkPathBuilder;
  Key: TKeptMaskKey;
begin
  { too far away for the whole numbers of the scan }
  if Exceeds(Outer, 32767) then
    Exit(kNotForRects);
  { whole pixels around it }
  Src.Bounds := Outer.RoundOut;
  if Count = 1 then
  begin
    { one rectangle }
    if not BlurredRectBounds(Outer, Sigma, Dst) then
      Exit(kFailed);
  end
  else
  begin
    { one with a hole, as borders have it }
    if not MarginOf(Sigma, Margin) then
      Exit(kFailed);
    Dst := Src.Bounds.MakeOutset(Margin, Margin);
  end;
  { just wide enough for both soft edges }
  SmallW := Dst.Width - Src.Width + 2;
  SmallH := Dst.Height - Src.Height + 2;
  CX := SmallW;
  CY := SmallH;
  Inner := Src.Bounds;
  if Count = 2 then
  begin
    { with a hole, the row and the column to stretch go through the hole }
    Inner := Hole.RoundIn;
    CX := SmallW + (Inner.Left - Src.Bounds.Left);
    CY := SmallH + (Inner.Top - Src.Bounds.Top);
  end;
  { with one pixel to stretch }
  Inc(SmallW);
  Inc(SmallH);
  { how much is left out in the middle }
  DX := Inner.Width - SmallW;
  DY := Inner.Height - SmallH;
  if (DX < 0) or (DY < 0) then
    Exit(kNotForRects);
  { the same shape, only smaller }
  Small := TSkRect.MakeLTRB(Outer.Left, Outer.Top, Outer.Right - DX, Outer.Bottom - DY);
  if (Small.Width < 2) or (Small.Height < 2) then
    Exit(kNotForRects);
  if Count = 2 then
  begin
    { with a hole the small shape keeps its position, so the part of it behind the point changes
      the mask and belongs in the key }
    SmallHole := TSkRect.MakeLTRB(Hole.Left, Hole.Top, Hole.Right - DX, Hole.Bottom - DY);
    Key := Default(TKeptMaskKey);
    Key.Kind := kKeptRectHole;
    Key.Sigma := Sigma;
    Key.Rect := Small;
    Key.Hole := SmallHole;
    if not FindKeptMask(Key, Blurred) then
    begin
      Builder.AddRect(Small);
      Builder.AddRect(SmallHole);
      { what is in both is the hole }
      Builder.FillType := kSkEvenOdd;
      Src.Bounds := Small.RoundOut;
      if Src.Bounds.IsEmpty then
        Exit(kFailed);
      DrawIntoMask(Src, Builder.Detach, True);
      if not BlurBySigma(Src, Sigma, Blurred) then
        Exit(kFailed);
      KeepMask(Key, Blurred);
    end;
  end
  else
  begin
    { one rectangle: BlurRect makes the bytes only from the width and height of the blurred
      bounds and from the sigma, and DrawNine uses only that width and height, so these three
      numbers are the whole key. The position, also the part behind the point, matters only
      through them. A tile moves the same shadow by whole pixels, and then they are the same }
    if not BlurredRectBounds(Small, Sigma, SmallBounds) or SmallBounds.IsEmpty then
      Exit(kFailed);
    Key := Default(TKeptMaskKey);
    Key.Kind := kKeptRect;
    Key.Sigma := Sigma;
    Key.Width := SmallBounds.Width;
    Key.Height := SmallBounds.Height;
    if not FindKeptMask(Key, Blurred) then
    begin
      if not BlurRect(Small, Sigma, Blurred) then
        Exit(kFailed);
      KeepMask(Key, Blurred);
    end;
  end;
  { corners from the small mask, and the rest stretched }
  DrawNine(Blurred.AsMask, Dst, CX, CY, Count = 1, Clip, Blitter);
  Result := kDrawn;
end;

{ ---- TSkMaskBlur ------------------------------------------------------------------- }

class operator TSkMaskBlur.Initialize(var B: TSkMaskBlur);
begin
  B.Sigma := 0;
  B.IgnoresCTM := False;
end;

class function TSkMaskBlur.Make(ASigma: Single; RespectCTM: Boolean): TSkMaskBlur;
begin
  Result.Sigma := 0;
  { a broken number blurs nothing }
  if SkIsFinite(ASigma) and (ASigma > 0) then
    Result.Sigma := ASigma;
  Result.IgnoresCTM := not RespectCTM;
end;

function TSkMaskBlur.IsNone: Boolean;
begin
  Result := Sigma = 0;
end;

{ larger if the picture is larger }
function TSkMaskBlur.DeviceSigma(const CTM: TSkMatrix): Single;
begin
  Result := Sigma;
  if not IgnoresCTM then
    Result := CTM.MapRadius(Sigma);
  { more would take very long }
  if Result > 128 then
    Result := 128;
end;

{ for any shape }
function TSkMaskBlur.DrawPath(const Raw: TSkPathRaw; const CTM: TSkMatrix; var Clip: TSkRasterClip;
  Blitter: TSkBlitter; IsFill: Boolean): Boolean;
var
  S: Single;
  Outer, Hole: TSkRect;
  OuterDirection, HoleDirection: TSkPathDirection;
  Count, Margin: LongInt;
  Src, Blurred: TSkOwnMask;
  Shape: TSkPathBuilder;
begin
  S := DeviceSigma(CTM);
  { lines are never rectangles here }
  if IsFill then
  begin
    { for rectangles a small mask is stretched }
    Count := 0;
    if SkIsNestedFillRects(Raw, Outer, Hole, OuterDirection, HoleDirection) then
      Count := 2
    else if Raw.IsRect(Outer) then
      Count := 1;
    if Count > 0 then
      case DrawRects(Outer, Hole, Count, S, Clip, Blitter) of
        kDrawn: Exit(True);
        kFailed: Exit(False);
      end;
  end;
  { all others are drawn into a mask and blurred }
  if Raw.IsEmpty or not MarginOf(S, Margin) then
    Exit(False);
  { all but the shape is drawn, so it is seen in all of the clip }
  if Raw.IsInverse then
    Src.Bounds := Clip.Bounds.MakeOutset(Min(Margin, 128), Min(Margin, 128))
  else
  begin
    Src.Bounds := Raw.Bounds.MakeOutset(0.5, 0.5).RoundOut;
    { what is far outside of the clip is not needed }
    if not Src.Bounds.Intersect(Clip.Bounds.MakeOutset(Min(Margin, 128), Min(Margin, 128))) then
      Exit(False);
  end;
  { a mask has only alpha }
  Shape.AddRaw(Raw);
  Shape.FillType := Raw.FillType;
  DrawIntoMask(Src, Shape.Detach, IsFill);
  Result := BlurBySigma(Src, S, Blurred);
  { the blurred shape is drawn as a mask }
  if Result then
    Clip.BlitMask(Blurred.AsMask, Blitter);
end;

{ round corners, as buttons and cards have }
function TSkMaskBlur.DrawRRect(const R: TSkRRect; const CTM: TSkMatrix; var Clip: TSkRasterClip;
  Blitter: TSkBlitter): Boolean;
var
  S: Single;
  Margin, Left, Right, Top, Bottom: LongInt;
  Bounds: TSkRect;
  Radii: TSkRadii;
  Small: TSkRRect;
  Src, Blurred: TSkOwnMask;
  Key: TKeptMaskKey;
begin
  S := DeviceSigma(CTM);
  Bounds := R.Rect;
  { no round corners }
  if R.IsRect then
    Exit(DrawRects(Bounds, Bounds, 1, S, Clip, Blitter) = kDrawn);
  if R.IsEmpty or R.IsOval or Exceeds(Bounds, 32767) or not MarginOf(S, Margin) then
    Exit(False);
  Radii := R.Radii;
  { each side needs room for its corners and for the blur }
  Left := SkCeilToInt(SkMax(Radii[kSkUpperLeft].X, Radii[kSkLowerLeft].X)) + Margin;
  Right := SkCeilToInt(SkMax(Radii[kSkUpperRight].X, Radii[kSkLowerRight].X)) + Margin;
  Top := SkCeilToInt(SkMax(Radii[kSkUpperLeft].Y, Radii[kSkUpperRight].Y)) + Margin;
  Bottom := SkCeilToInt(SkMax(Radii[kSkLowerLeft].Y, Radii[kSkLowerRight].Y)) + Margin;
  { too small to leave something out in the middle }
  if (Left + Right + 1 >= Bounds.Width) or (Top + Bottom + 1 >= Bounds.Height) then
    Exit(False);
  { one pixel between the corners, which is stretched }
  Small := TSkRRect.MakeRectRadii(TSkRect.MakeWH(Left + Right + 1, Top + Bottom + 1), Radii);
  { the small shape is laid at 0, 0, so the mask does not depend on where the shape lies, but on
    its size, its radii and the sigma }
  Key := Default(TKeptMaskKey);
  Key.Kind := kKeptRRect;
  Key.Sigma := S;
  Key.Width := Left + Right + 1;
  Key.Height := Top + Bottom + 1;
  Key.Radii := Radii;
  if not FindKeptMask(Key, Blurred) then
  begin
    Src.Bounds := Small.Rect.RoundOut;
    { blurred while it is small }
    DrawIntoMask(Src, TSkPath.MakeRRect(Small), True);
    if not BlurBySigma(Src, S, Blurred) then
      Exit(False);
    KeepMask(Key, Blurred);
  end;
  DrawNine(Blurred.AsMask, Bounds.RoundOut.MakeOutset(Margin, Margin), Margin + Left, Margin + Top, True,
    Clip, Blitter);
  Result := True;
end;

{ for masks that were made already }
function TSkMaskBlur.BlurMask(const Src: TSkOwnMask; const CTM: TSkMatrix; out Dst: TSkOwnMask): Boolean;
begin
  Result := BlurBySigma(Src, DeviceSigma(CTM), Dst);
end;

initialization
  KeptLock.Init;
  KeptOn := True;

finalization
  { no mask is kept once the unit is through }
  KeptOn := False;
  ClearMaskStore;
  KeptLock.Done;

end.
