{ skia.rect - points and rectangles, and the numbers they are made of: with a
  point that floats, with 16 bits after the point (SkFixed) and with 6 (SkFDot6).
  After include/core/SkPoint.h, SkRect.h, include/private/base/SkFixed.h,
  SkFloatingPoint.h, SkMath.h, src/core/SkPoint.cpp, SkRect.cpp and SkFDot6.h of the
  Skia that is in Chromium 150. Copyright 2006 The Android Open Source Project,
  Copyright 2006 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/skia.txt.

  What is different here:
  - a number that does not fit in an integer is not pinned by a plain conversion,
    as it is not in Skia either; the result is another one than there. }
unit skia.rect;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

type
  { 16 bits before the point and 16 after it }
  TSkFixed = LongInt;
  PSkFixed = ^TSkFixed;
  { 26 and 6 }
  TSkFDot6 = LongInt;

  PSkPoint = ^TSkPoint;
  { a place, or a way from one place to another }
  TSkPoint = record
    X, Y: Single;
    { for use within an expression }
    class function Make(AX, AY: Single): TSkPoint; static; inline;
    { with these a point can be used like a number }
    class operator Add(const A, B: TSkPoint): TSkPoint; inline;
    class operator Subtract(const A, B: TSkPoint): TSkPoint; inline;
    class operator Multiply(const A: TSkPoint; Factor: Single): TSkPoint; inline;
    class operator Negative(const A: TSkPoint): TSkPoint; inline;
    class operator Equal(const A, B: TSkPoint): Boolean; inline;
    class operator NotEqual(const A, B: TSkPoint): Boolean; inline;
    procedure SetXY(AX, AY: Single); inline;
    { changes the point itself }
    procedure Offset(DX, DY: Single); inline;
    function IsZero: Boolean; inline;
    function IsFinite: Boolean; inline;
    { how much both go the same way }
    function Dot(const B: TSkPoint): Single; inline;
    { above 0 if B is to the right of this one }
    function Cross(const B: TSkPoint): Single; inline;
    function Length: Single;
    { without a root, to compare two of them }
    function LengthSqd: Single; inline;
    { makes it so long; False and (0, 0) when it has no direction }
    function SetLength(ALength: Single): Boolean; overload;
    function SetLength(AX, AY, ALength: Single): Boolean; overload;
    function Normalize: Boolean;
    function SetNormalize(AX, AY: Single): Boolean;
    { a quarter turn }
    function RotatedCW: TSkPoint; inline;
    function RotatedCCW: TSkPoint; inline;
  end;
  TSkVector = TSkPoint;
  TSkPointArray = array of TSkPoint;

  { three numbers, for perspective }
  TSkPoint3 = record
    X, Y, Z: Single;
    class function Make(AX, AY, AZ: Single): TSkPoint3; static; inline;
  end;
  PSkPoint3 = ^TSkPoint3;

  PSkIRect = ^TSkIRect;
  { whole pixels. Right and Bottom are the first ones outside }
  TSkIRect = record
    Left, Top, Right, Bottom: LongInt;
    { different ways to make one }
    class function MakeEmpty: TSkIRect; static; inline;
    class function MakeLTRB(L, T, R, B: LongInt): TSkIRect; static; inline;
    class function MakeWH(W, H: LongInt): TSkIRect; static; inline;
    class function MakeXYWH(X, Y, W, H: LongInt): TSkIRect; static;
    class operator Equal(const A, B: TSkIRect): Boolean;
    class operator NotEqual(const A, B: TSkIRect): Boolean;
    { the same for one that is there already }
    procedure SetEmpty; inline;
    procedure SetLTRB(L, T, R, B: LongInt); inline;
    function Width: LongInt; inline;
    function Height: LongInt; inline;
    { also: too large to have a size }
    function IsEmpty: Boolean;
    { however large it is }
    function IsEmpty64: Boolean; inline;
    function MakeOffset(DX, DY: LongInt): TSkIRect;
    function MakeOutset(DX, DY: LongInt): TSkIRect;
    procedure Offset(DX, DY: LongInt);
    procedure Outset(DX, DY: LongInt);
    function Contains(X, Y: LongInt): Boolean; overload; inline;
    function Contains(const R: TSkIRect): Boolean; overload;
    { what is in both; False and unchanged if that is nothing }
    function Intersect(const R: TSkIRect): Boolean; overload;
    { the part that A and B share }
    function Intersect(const A, B: TSkIRect): Boolean; overload;
    { whether they share anything }
    class function Intersects(const A, B: TSkIRect): Boolean; static;
    { as large as both together }
    procedure Join(const R: TSkIRect);
  end;

  { one of them for use as a result }
  TSkIRects = TArray<TSkIRect>;
  TSkIRectArray = array of TSkIRect;

  PSkRect = ^TSkRect;
  { the same with fractions }
  TSkRect = record
    Left, Top, Right, Bottom: Single;
    { different ways to make one }
    class function MakeEmpty: TSkRect; static; inline;
    class function MakeLTRB(L, T, R, B: Single): TSkRect; static; inline;
    class function MakeWH(W, H: Single): TSkRect; static; inline;
    class function MakeXYWH(X, Y, W, H: Single): TSkRect; static; inline;
    { from whole pixels }
    class function Make(const R: TSkIRect): TSkRect; static; inline;
    { the smallest one round these; False when one of them is not a number }
    class function Bounds(Points: PSkPoint; Count: LongInt; out R: TSkRect): Boolean; static;
    { the same, but empty instead of False }
    class function BoundsOrEmpty(Points: PSkPoint; Count: LongInt): TSkRect; static;
    class operator Equal(const A, B: TSkRect): Boolean;
    class operator NotEqual(const A, B: TSkRect): Boolean;
    procedure SetEmpty; inline;
    procedure SetLTRB(L, T, R, B: Single); inline;
    function Width: Single; inline;
    function Height: Single; inline;
    { the middle }
    function CenterX: Single;
    function CenterY: Single;
    function IsEmpty: Boolean; inline;
    { False if its sides are the wrong way round }
    function IsSorted: Boolean; inline;
    function IsFinite: Boolean;
    { a new one, and this one stays }
    function MakeOffset(DX, DY: Single): TSkRect;
    function MakeInset(DX, DY: Single): TSkRect;
    function MakeOutset(DX, DY: Single): TSkRect;
    function MakeSorted: TSkRect;
    { the same, but this one changes }
    procedure Offset(DX, DY: Single);
    procedure Inset(DX, DY: Single);
    procedure Outset(DX, DY: Single);
    procedure Sort;
    { is a place in it, or all of another one? }
    function Contains(X, Y: Single): Boolean; overload;
    function Contains(const R: TSkRect): Boolean; overload;
    { the part that both share, or False }
    function Intersect(const R: TSkRect): Boolean; overload;
    function Intersect(const A, B: TSkRect): Boolean; overload;
    class function Intersects(const A, B: TSkRect): Boolean; static;
    { as large as both together }
    procedure Join(const R: TSkRect);
    { to whole numbers: the nearest, outwards, inwards }
    function Round: TSkIRect;
    function RoundOut: TSkIRect;
    function RoundIn: TSkIRect;
  end;

const
  kSkFixed1 = 1 shl 16;
  kSkFixedHalf = 1 shl 15;
  kSkFDot6One = 64;
  kSkFDot6Half = 32;
  kSkMaxS32 = LongInt($7FFFFFFF);
  { -SK_MaxS32, as Skia has it }
  kSkMinS32 = -kSkMaxS32;
  { as near as this counts as the same }
  kSkScalarNearlyZero: Single = 1 / 4096;
  { the largest number that there is }
  kSkScalarMax: Single = 3.402823466e+38;

{ numbers with 16 bits behind the point }
function SkFixedMul(A, B: TSkFixed): TSkFixed; inline;
function SkFixedDiv(Numer, Denom: TSkFixed): TSkFixed;
{ from whole numbers and back }
function SkIntToFixed(N: LongInt): TSkFixed; inline;
function SkFixedRoundToInt(X: TSkFixed): LongInt; inline;
function SkFixedCeilToInt(X: TSkFixed): LongInt; inline;
function SkFixedFloorToInt(X: TSkFixed): LongInt; inline;
function SkFixedRoundToFixed(X: TSkFixed): TSkFixed; inline;
function SkFixedCeilToFixed(X: TSkFixed): TSkFixed; inline;
function SkFixedFloorToFixed(X: TSkFixed): TSkFixed; inline;
{ between 16 and 6 bits behind the point }
function SkFixedToFDot6(X: TSkFixed): TSkFDot6; inline;
function SkFloatToFixed(X: Single): TSkFixed; inline;
function SkFixedToFloat(X: TSkFixed): Single; inline;
{ numbers with 6 bits behind the point }
function SkFDot6Floor(X: TSkFDot6): LongInt; inline;
function SkFDot6Ceil(X: TSkFDot6): LongInt; inline;
function SkFDot6Round(X: TSkFDot6): LongInt; inline;
function SkFDot6ToFixed(X: TSkFDot6): TSkFixed; inline;
function SkFDot6Div(A, B: TSkFDot6): TSkFixed; inline;
function SkFloatToFDot6(X: Single): TSkFDot6; inline;

{ towards minus infinity: what C's >> does }
function Asr32(X: LongInt; Shift: Integer): LongInt; inline;
function SatAdd32(A, B: LongInt): LongInt; inline;
function SatSub32(A, B: LongInt): LongInt; inline;
function PinToS32(X: Int64): LongInt; inline;
function SkAbs32(X: LongInt): LongInt; inline;

{ whole numbers from ones that float. The first is C's (int) }
function FloatToInt(X: Single): LongInt; inline;
function DoubleToInt(X: Double): LongInt; inline;
function FloatSaturateToInt(X: Single): LongInt;
function DoubleSaturateToInt(X: Double): LongInt;
function SkFloor(X: Single): Single; overload;
function SkFloor(X: Double): Double; overload;
function SkCeil(X: Single): Single; overload;
function SkCeil(X: Double): Double; overload;
{ halves go up }
function SkRound(X: Single): Single;
function SkFloorToInt(X: Single): LongInt;
function SkCeilToInt(X: Single): LongInt;
function SkRoundToInt(X: Single): LongInt;

function SkIsFinite(X: Single): Boolean; overload; inline;
function SkIsFinite(X: Double): Boolean; overload; inline;
function SkIsNaN(X: Single): Boolean; inline;
{ all of them }
function SkIsFinite(const X, Y: Single): Boolean; overload; inline;
function SkArePointsFinite(Points: PSkPoint; Count: LongInt): Boolean;
function SkNearlyZero(X: Single): Boolean; overload; inline;
function SkNearlyZero(X, Tolerance: Single): Boolean; overload; inline;
function SkNearlyEqual(X, Y: Single): Boolean; overload; inline;
function SkNearlyEqual(X, Y, Tolerance: Single): Boolean; overload; inline;
function SkMidpoint(A, B: Single): Single; inline;
function SkMin(A, B: Single): Single; overload; inline;
function SkMax(A, B: Single): Single; overload; inline;
function SkMin(A, B: LongInt): LongInt; overload; inline;
function SkMax(A, B: LongInt): LongInt; overload; inline;
{ Value, no less than Low and no more than High }
function SkPin(Value, Low, High: Single): Single; overload; inline;
{ the same for whole numbers }
function SkPin(Value, Low, High: LongInt): LongInt; overload; inline;

{ for those who like functions better }
function SkDotProduct(const A, B: TSkPoint): Single; inline;
function SkCrossProduct(const A, B: TSkPoint): Single; inline;
{ the length of a way }
function SkLength(DX, DY: Single): Single;
{ without a root, to compare }
function SkDistanceToSqd(const A, B: TSkPoint): Single; inline;
function SkDistance(const A, B: TSkPoint): Single;
{ so near that it does not matter }
function SkPointsNearlyEqual(const A, B: TSkPoint; Tolerance: Single): Boolean; overload;
function SkPointsNearlyEqual(const A, B: TSkPoint): Boolean; overload;
{ to the line between A and B, but not beyond them }
function SkDistanceToLineSegmentBetweenSqd(const P, A, B: TSkPoint): Single;
{ to the line through A and B, which has no end }
function SkDistanceToLineBetweenSqd(const P, A, B: TSkPoint): Single;

implementation

{ numbers }

function Asr32(X: LongInt; Shift: Integer): LongInt;
begin
  Result := SarLongint(X, Shift);
end;

function PinToS32(X: Int64): LongInt;
begin
  { what does not fit becomes the nearest that does }
  if X > High(LongInt) then Result := High(LongInt)
  else if X < Low(LongInt) then Result := Low(LongInt)
  else Result := LongInt(X);
end;

{ added without going beyond the range }
function SatAdd32(A, B: LongInt): LongInt;
begin
  Result := PinToS32(Int64(A) + B);
end;

{ the same for the difference }
function SatSub32(A, B: LongInt): LongInt;
begin
  Result := PinToS32(Int64(A) - B);
end;

{ without its sign }
function SkAbs32(X: LongInt): LongInt;
begin
  if X < 0 then Result := -X else Result := X;
end;

{ twice 16 bits behind the point, so half of them have to go }
function SkFixedMul(A, B: TSkFixed): TSkFixed;
begin
  Result := LongInt(SarInt64(Int64(A) * B, 16));
end;

{ the shift comes first, or all fractions would be lost }
function SkFixedDiv(Numer, Denom: TSkFixed): TSkFixed;
begin
  Result := PinToS32((Int64(Numer) shl 16) div Denom);
end;

{ whole numbers have only zeros there }
function SkIntToFixed(N: LongInt): TSkFixed;
begin
  Result := LongInt(LongWord(N) shl 16);
end;

function SkFixedRoundToInt(X: TSkFixed): LongInt;
begin
  { a half more, and then cut off }
  Result := SarLongint(LongInt(X + kSkFixedHalf), 16);
end;

{ up, if there is anything behind the point }
function SkFixedCeilToInt(X: TSkFixed): LongInt;
begin
  Result := SarLongint(LongInt(X + kSkFixed1 - 1), 16);
end;

{ always down, also below 0 }
function SkFixedFloorToInt(X: TSkFixed): LongInt;
begin
  Result := SarLongint(X, 16);
end;

{ a whole number, but still in this form }
function SkFixedRoundToFixed(X: TSkFixed): TSkFixed;
begin
  Result := LongInt(LongWord(X + kSkFixedHalf) and $FFFF0000);
end;

{ up }
function SkFixedCeilToFixed(X: TSkFixed): TSkFixed;
begin
  Result := LongInt(LongWord(X + kSkFixed1 - 1) and $FFFF0000);
end;

{ down }
function SkFixedFloorToFixed(X: TSkFixed): TSkFixed;
begin
  Result := LongInt(LongWord(X) and $FFFF0000);
end;

{ less exact by ten bits }
function SkFixedToFDot6(X: TSkFixed): TSkFDot6;
begin
  Result := SarLongint(X, 10);
end;

{ what is too large becomes the largest }
function SkFloatToFixed(X: Single): TSkFixed;
begin
  Result := FloatSaturateToInt(X * Single(65536));
end;

{ exact, as it is only a shift }
function SkFixedToFloat(X: TSkFixed): Single;
begin
  Result := Single(X) * Single(1.52587890625e-5);
end;

{ the same three for 6 bits }
function SkFDot6Floor(X: TSkFDot6): LongInt;
begin
  Result := SarLongint(X, 6);
end;

function SkFDot6Ceil(X: TSkFDot6): LongInt;
begin
  Result := SarLongint(LongInt(X + 63), 6);
end;

function SkFDot6Round(X: TSkFDot6): LongInt;
begin
  Result := SarLongint(LongInt(X + kSkFDot6Half), 6);
end;

{ ten more bits, all of them 0 }
function SkFDot6ToFixed(X: TSkFDot6): TSkFixed;
begin
  Result := LongInt(LongWord(X) shl 10);
end;

function SkFDot6Div(A, B: TSkFDot6): TSkFixed;
begin
  { small ones can do without a long division }
  if (A >= -32768) and (A <= 32767) then
    Result := LongInt(LongWord(A) shl 16) div B
  else
    Result := SkFixedDiv(A, B);
end;

{ cut off, not rounded }
function SkFloatToFDot6(X: Single): TSkFDot6;
begin
  Result := FloatToInt(X * Single(64));
end;

{ cut off as well }
function FloatToInt(X: Single): LongInt;
begin
  Result := LongInt(Trunc(X));
end;

function DoubleToInt(X: Double): LongInt;
begin
  Result := LongInt(Trunc(X));
end;

{ for numbers that can be anything }
function FloatSaturateToInt(X: Single): LongInt;
begin
  { no number is the largest }
  if not (X < 2147483520) then Exit(2147483520);
  if not (X > -2147483520) then Exit(-2147483520);
  Result := LongInt(Trunc(X));
end;

{ the same for numbers with more digits }
function DoubleSaturateToInt(X: Double): LongInt;
begin
  { written so that it is right for a NaN too }
  if not (X < kSkMaxS32) then Exit(kSkMaxS32);
  if not (X > kSkMinS32) then Exit(kSkMinS32);
  Result := LongInt(Trunc(X));
end;

{ the next whole number below }
function SkFloor(X: Single): Single;
var Whole: Single;
begin
  { from here on there is nothing after the point; and no number stays that }
  if not (Abs(X) < 8388608) then Exit(X);
  Whole := Trunc(X);
  { cutting goes towards 0, which is too high below 0 }
  if Whole > X then Whole := Whole - 1;
  Result := Whole;
end;

{ numbers beyond this are whole already }
function SkFloor(X: Double): Double;
var Whole: Double;
begin
  if not (Abs(X) < 4503599627370496.0) then Exit(X);
  Whole := Trunc(X);
  if Whole > X then Whole := Whole - 1;
  Result := Whole;
end;

{ up is down with the sign turned round }
function SkCeil(X: Single): Single;
begin
  Result := -SkFloor(Single(-X));
end;

function SkCeil(X: Double): Double;
begin
  Result := -SkFloor(Double(-X));
end;

{ a half goes up, also below 0 }
function SkRound(X: Single): Single;
begin
  Result := SkFloor(Double(X) + 0.5);
end;

{ the same as whole numbers }
function SkFloorToInt(X: Single): LongInt;
begin
  Result := FloatSaturateToInt(SkFloor(X));
end;

function SkCeilToInt(X: Single): LongInt;
begin
  Result := FloatSaturateToInt(SkCeil(X));
end;

function SkRoundToInt(X: Single): LongInt;
begin
  Result := FloatSaturateToInt(SkRound(X));
end;

{ False if it has no end or is no number }
function SkIsFinite(X: Single): Boolean;
begin
  { these bits are all set for what has no end or is no number }
  Result := (LongWord(PLongWord(@X)^) and $7F800000) <> $7F800000;
end;

{ the same bits in a longer number }
function SkIsFinite(X: Double): Boolean;
begin
  Result := (PQWord(@X)^ and QWord($7FF0000000000000)) <> QWord($7FF0000000000000);
end;

{ both at once }
function SkIsFinite(const X, Y: Single): Boolean;
begin
  Result := SkIsFinite(X) and SkIsFinite(Y);
end;

{ only for what is no number at all }
function SkIsNaN(X: Single): Boolean;
begin
  Result := (PLongWord(@X)^ and $7FFFFFFF) > $7F800000;
end;

{ one bad point is enough }
function SkArePointsFinite(Points: PSkPoint; Count: LongInt): Boolean;
var I: LongInt;
begin
  for I := 0 to Count - 1 do
    if not Points[I].IsFinite then Exit(False);
  Result := True;
end;

{ nearly 0 }
function SkNearlyZero(X: Single): Boolean;
begin
  Result := Abs(X) <= kSkScalarNearlyZero;
end;

{ as near as the caller wants it }
function SkNearlyZero(X, Tolerance: Single): Boolean;
begin
  Result := Abs(X) <= Tolerance;
end;

{ nearly the same }
function SkNearlyEqual(X, Y: Single): Boolean;
begin
  Result := Abs(Single(X - Y)) <= kSkScalarNearlyZero;
end;

function SkNearlyEqual(X, Y, Tolerance: Single): Boolean;
begin
  Result := Abs(Single(X - Y)) <= Tolerance;
end;

{ halfway between two numbers }
function SkMidpoint(A, B: Single): Single;
begin
  { the sum of two large ones would not fit into a Single }
  Result := 0.5 * (Double(A) + Double(B));
end;

{ with the same result as the original if one is no number }
function SkMin(A, B: Single): Single;
begin
  if B < A then Result := B else Result := A;
end;

{ the larger one }
function SkMax(A, B: Single): Single;
begin
  if A < B then Result := B else Result := A;
end;

{ the same for whole numbers }
function SkMin(A, B: LongInt): LongInt;
begin
  if B < A then Result := B else Result := A;
end;

function SkMax(A, B: LongInt): LongInt;
begin
  if A < B then Result := B else Result := A;
end;

{ Value if it lies between, or the end that is nearer }
function SkPin(Value, Low, High: Single): Single;
begin
  Result := SkMax(Low, SkMin(Value, High));
end;

function SkPin(Value, Low, High: LongInt): LongInt;
begin
  Result := SkMax(Low, SkMin(Value, High));
end;

{ TSkPoint }

{ the simple ones: number by number }
class function TSkPoint.Make(AX, AY: Single): TSkPoint;
begin
  Result.X := AX;
  Result.Y := AY;
end;

{ one way after the other }
class operator TSkPoint.Add(const A, B: TSkPoint): TSkPoint;
begin
  Result.X := A.X + B.X;
  Result.Y := A.Y + B.Y;
end;

{ the way from B to A }
class operator TSkPoint.Subtract(const A, B: TSkPoint): TSkPoint;
begin
  Result.X := A.X - B.X;
  Result.Y := A.Y - B.Y;
end;

{ longer or shorter }
class operator TSkPoint.Multiply(const A: TSkPoint; Factor: Single): TSkPoint;
begin
  Result.X := A.X * Factor;
  Result.Y := A.Y * Factor;
end;

{ the same way back }
class operator TSkPoint.Negative(const A: TSkPoint): TSkPoint;
begin
  Result.X := -A.X;
  Result.Y := -A.Y;
end;

{ exactly the same }
class operator TSkPoint.Equal(const A, B: TSkPoint): Boolean;
begin
  Result := (A.X = B.X) and (A.Y = B.Y);
end;

class operator TSkPoint.NotEqual(const A, B: TSkPoint): Boolean;
begin
  Result := (A.X <> B.X) or (A.Y <> B.Y);
end;

{ both at once }
procedure TSkPoint.SetXY(AX, AY: Single);
begin
  X := AX;
  Y := AY;
end;

{ moved }
procedure TSkPoint.Offset(DX, DY: Single);
begin
  X := X + DX;
  Y := Y + DY;
end;

{ exactly 0 }
function TSkPoint.IsZero: Boolean;
begin
  Result := (X = 0) and (Y = 0);
end;

{ both are proper numbers }
function TSkPoint.IsFinite: Boolean;
begin
  Result := SkIsFinite(X) and SkIsFinite(Y);
end;

{ 0 at a right angle }
function TSkPoint.Dot(const B: TSkPoint): Single;
begin
  Result := X * B.X + Y * B.Y;
end;

{ 0 along the same line }
function TSkPoint.Cross(const B: TSkPoint): Single;
begin
  Result := X * B.Y - Y * B.X;
end;

function TSkPoint.Length: Single;
begin
  Result := SkLength(X, Y);
end;

{ the square of the length }
function TSkPoint.LengthSqd: Single;
begin
  Result := X * X + Y * Y;
end;

{ as long as ALength, but in the same direction }
function TSkPoint.SetLength(AX, AY, ALength: Single): Boolean;
var XX, YY, Scale: Double;
begin
  XX := AX;
  YY := AY;
  { how many times longer it has to be }
  Scale := Double(ALength) / Sqrt(XX * XX + YY * YY);
  AX := XX * Scale;
  AY := YY * Scale;
  { it had no direction }
  if not SkIsFinite(AX, AY) or ((AX = 0) and (AY = 0)) then
  begin
    SetXY(0, 0);
    Exit(False);
  end;
  { False if there is no direction }
  SetXY(AX, AY);
  Result := True;
end;

{ its own direction }
function TSkPoint.SetLength(ALength: Single): Boolean;
begin
  Result := SetLength(X, Y, ALength);
end;

{ of length 1 }
function TSkPoint.Normalize: Boolean;
begin
  Result := SetLength(X, Y, 1);
end;

{ the direction of something else }
function TSkPoint.SetNormalize(AX, AY: Single): Boolean;
begin
  Result := SetLength(AX, AY, 1);
end;

{ clockwise, as Y goes down }
function TSkPoint.RotatedCW: TSkPoint;
begin
  Result.X := -Y;
  Result.Y := X;
end;

{ against the clock }
function TSkPoint.RotatedCCW: TSkPoint;
begin
  Result.X := Y;
  Result.Y := -X;
end;

class function TSkPoint3.Make(AX, AY, AZ: Single): TSkPoint3;
begin
  Result.X := AX;
  Result.Y := AY;
  Result.Z := AZ;
end;

{ as TSkPoint.Dot }
function SkDotProduct(const A, B: TSkPoint): Single;
begin
  Result := A.X * B.X + A.Y * B.Y;
end;

{ as TSkPoint.Cross }
function SkCrossProduct(const A, B: TSkPoint): Single;
begin
  Result := A.X * B.Y - A.Y * B.X;
end;

{ the long way is only taken when it is needed }
function SkLength(DX, DY: Single): Single;
var Sqd: Single; XX, YY: Double;
begin
  Sqd := DX * DX + DY * DY;
  { the usual case }
  if SkIsFinite(Sqd) then Exit(Sqrt(Sqd));
  { the squares did not fit, but they do into these }
  XX := DX;
  YY := DY;
  Result := Sqrt(XX * XX + YY * YY);
end;

{ the square of the distance }
function SkDistanceToSqd(const A, B: TSkPoint): Single;
var DX, DY: Single;
begin
  DX := A.X - B.X;
  DY := A.Y - B.Y;
  Result := DX * DX + DY * DY;
end;

{ how far A and B are apart }
function SkDistance(const A, B: TSkPoint): Single;
begin
  Result := SkLength(A.X - B.X, A.Y - B.Y);
end;

{ in both directions }
function SkPointsNearlyEqual(const A, B: TSkPoint; Tolerance: Single): Boolean;
begin
  Result := SkNearlyZero(A.X - B.X, Tolerance) and SkNearlyZero(A.Y - B.Y, Tolerance);
end;

{ with the usual tolerance }
function SkPointsNearlyEqual(const A, B: TSkPoint): Boolean;
begin
  Result := SkPointsNearlyEqual(A, B, kSkScalarNearlyZero);
end;

function SkDistanceToLineBetweenSqd(const P, A, B: TSkPoint): Single;
var U, V: TSkPoint; Det, Temp: Single;
begin
  { the line, and the way to P }
  U := B - A;
  V := P - A;
  { twice the area between them }
  Det := U.Cross(V);
  Temp := Det / U.LengthSqd;
  { divided only once }
  Temp := Temp * Det;
  { A and B are at the same place }
  if not SkIsFinite(Temp) then Exit(V.LengthSqd);
  Result := Temp;
end;

function SkDistanceToLineSegmentBetweenSqd(const P, A, B: TSkPoint): Single;
var U, V: TSkPoint; UV: Single;
begin
  U := B - A;
  V := P - A;
  UV := U.Dot(V);
  { it lies before A }
  if UV <= 0 then Exit(V.LengthSqd);
  { it lies beyond B }
  if UV > U.LengthSqd then Exit(SkDistanceToSqd(B, P));
  Result := SkDistanceToLineBetweenSqd(P, A, B);
end;

{ TSkIRect }

{ 0 everywhere }
class function TSkIRect.MakeEmpty: TSkIRect;
begin
  Result.SetLTRB(0, 0, 0, 0);
end;

class function TSkIRect.MakeLTRB(L, T, R, B: LongInt): TSkIRect;
begin
  Result.SetLTRB(L, T, R, B);
end;

{ from 0, 0 }
class function TSkIRect.MakeWH(W, H: LongInt): TSkIRect;
begin
  Result.SetLTRB(0, 0, W, H);
end;

{ a place and a size }
class function TSkIRect.MakeXYWH(X, Y, W, H: LongInt): TSkIRect;
begin
  { it stops at the end of the range }
  Result.SetLTRB(X, Y, SatAdd32(X, W), SatAdd32(Y, H));
end;

class operator TSkIRect.Equal(const A, B: TSkIRect): Boolean;
begin
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

{ any of the four }
class operator TSkIRect.NotEqual(const A, B: TSkIRect): Boolean;
begin
  Result := not (A = B);
end;

procedure TSkIRect.SetEmpty;
begin
  SetLTRB(0, 0, 0, 0);
end;

{ the four sides }
procedure TSkIRect.SetLTRB(L, T, R, B: LongInt);
begin
  Left := L;
  Top := T;
  Right := R;
  Bottom := B;
end;

{ it can be below 0 }
function TSkIRect.Width: LongInt;
begin
  Result := LongInt(Right - Left);
end;

function TSkIRect.Height: LongInt;
begin
  Result := LongInt(Bottom - Top);
end;

{ only looks at the order of the sides }
function TSkIRect.IsEmpty64: Boolean;
begin
  Result := (Right <= Left) or (Bottom <= Top);
end;

{ with more bits, as the difference of two can be too large }
function TSkIRect.IsEmpty: Boolean;
var W, H: Int64;
begin
  W := Int64(Right) - Left;
  H := Int64(Bottom) - Top;
  { a size that does not fit counts as none }
  Result := (W <= 0) or (H <= 0) or ((W or H) > High(LongInt));
end;

{ moved, but not beyond the range }
function TSkIRect.MakeOffset(DX, DY: LongInt): TSkIRect;
begin
  Result.SetLTRB(SatAdd32(Left, DX), SatAdd32(Top, DY), SatAdd32(Right, DX), SatAdd32(Bottom, DY));
end;

{ larger on each side }
function TSkIRect.MakeOutset(DX, DY: LongInt): TSkIRect;
begin
  Result.SetLTRB(SatSub32(Left, DX), SatSub32(Top, DY), SatAdd32(Right, DX), SatAdd32(Bottom, DY));
end;

{ the same, but this one changes }
procedure TSkIRect.Offset(DX, DY: LongInt);
begin
  Self := MakeOffset(DX, DY);
end;

procedure TSkIRect.Outset(DX, DY: LongInt);
begin
  Self := MakeOutset(DX, DY);
end;

{ the right side and the lower one do not belong to it }
function TSkIRect.Contains(X, Y: LongInt): Boolean;
begin
  Result := (X >= Left) and (X < Right) and (Y >= Top) and (Y < Bottom);
end;

{ an empty one contains nothing, and is in nothing }
function TSkIRect.Contains(const R: TSkIRect): Boolean;
begin
  Result := not R.IsEmpty and not IsEmpty and (Left <= R.Left) and (Top <= R.Top) and
    (Right >= R.Right) and (Bottom >= R.Bottom);
end;

{ the inner side of both, four times }
function TSkIRect.Intersect(const A, B: TSkIRect): Boolean;
var Both: TSkIRect;
begin
  Both.SetLTRB(SkMax(A.Left, B.Left), SkMax(A.Top, B.Top), SkMin(A.Right, B.Right),
    SkMin(A.Bottom, B.Bottom));
  { they do not share a pixel }
  if Both.IsEmpty then Exit(False);
  Self := Both;
  Result := True;
end;

{ with this one }
function TSkIRect.Intersect(const R: TSkIRect): Boolean;
begin
  Result := Intersect(Self, R);
end;

{ nothing is kept }
class function TSkIRect.Intersects(const A, B: TSkIRect): Boolean;
var Both: TSkIRect;
begin
  Both.SetEmpty;
  Result := Both.Intersect(A, B);
end;

{ only ever larger }
procedure TSkIRect.Join(const R: TSkIRect);
begin
  { an empty one adds nothing }
  if (R.Left >= R.Right) or (R.Top >= R.Bottom) then Exit;
  if (Left >= Right) or (Top >= Bottom) then
    Self := R
  else
    SetLTRB(SkMin(Left, R.Left), SkMin(Top, R.Top), SkMax(Right, R.Right), SkMax(Bottom, R.Bottom));
end;

{ TSkRect }

{ 0 everywhere }
class function TSkRect.MakeEmpty: TSkRect;
begin
  Result.SetLTRB(0, 0, 0, 0);
end;

class function TSkRect.MakeLTRB(L, T, R, B: Single): TSkRect;
begin
  Result.SetLTRB(L, T, R, B);
end;

{ from 0, 0 }
class function TSkRect.MakeWH(W, H: Single): TSkRect;
begin
  Result.SetLTRB(0, 0, W, H);
end;

{ a place and a size }
class function TSkRect.MakeXYWH(X, Y, W, H: Single): TSkRect;
begin
  Result.SetLTRB(X, Y, X + W, Y + H);
end;

{ whole numbers fit without a loss, if they are not too large }
class function TSkRect.Make(const R: TSkIRect): TSkRect;
begin
  Result.SetLTRB(R.Left, R.Top, R.Right, R.Bottom);
end;

{ looks at each point }
class function TSkRect.Bounds(Points: PSkPoint; Count: LongInt; out R: TSkRect): Boolean;
var I: LongInt;
begin
  R.SetEmpty;
  if Count <= 0 then Exit(True);
  { one broken number breaks all }
  if not SkArePointsFinite(Points, Count) then Exit(False);
  { the first one alone }
  R.SetLTRB(Points[0].X, Points[0].Y, Points[0].X, Points[0].Y);
  for I := 1 to Count - 1 do
  begin
    if Points[I].X < R.Left then R.Left := Points[I].X;
    if Points[I].Y < R.Top then R.Top := Points[I].Y;
    if Points[I].X > R.Right then R.Right := Points[I].X;
    if Points[I].Y > R.Bottom then R.Bottom := Points[I].Y;
  end;
  Result := True;
end;

class function TSkRect.BoundsOrEmpty(Points: PSkPoint; Count: LongInt): TSkRect;
begin
  { on failure it is empty already }
  TSkRect.Bounds(Points, Count, Result);
end;

class operator TSkRect.Equal(const A, B: TSkRect): Boolean;
begin
  { side by side, exactly }
  Result := (A.Left = B.Left) and (A.Top = B.Top) and (A.Right = B.Right) and (A.Bottom = B.Bottom);
end;

class operator TSkRect.NotEqual(const A, B: TSkRect): Boolean;
begin
  Result := not (A = B);
end;

procedure TSkRect.SetEmpty;
begin
  SetLTRB(0, 0, 0, 0);
end;

{ no order is asked for }
procedure TSkRect.SetLTRB(L, T, R, B: Single);
begin
  Left := L;
  Top := T;
  Right := R;
  Bottom := B;
end;

{ below 0 if the sides are the wrong way round }
function TSkRect.Width: Single;
begin
  Result := Right - Left;
end;

function TSkRect.Height: Single;
begin
  Result := Bottom - Top;
end;

{ without going beyond the range }
function TSkRect.CenterX: Single;
begin
  Result := SkMidpoint(Left, Right);
end;

function TSkRect.CenterY: Single;
begin
  Result := SkMidpoint(Top, Bottom);
end;

function TSkRect.IsEmpty: Boolean;
begin
  { put this way it is empty as well with a broken number }
  Result := not ((Left < Right) and (Top < Bottom));
end;

{ it may have no area }
function TSkRect.IsSorted: Boolean;
begin
  Result := (Left <= Right) and (Top <= Bottom);
end;

{ all four are proper numbers }
function TSkRect.IsFinite: Boolean;
begin
  Result := SkIsFinite(Left, Top) and SkIsFinite(Right, Bottom);
end;

{ moved }
function TSkRect.MakeOffset(DX, DY: Single): TSkRect;
begin
  Result.SetLTRB(Left + DX, Top + DY, Right + DX, Bottom + DY);
end;

{ smaller on each side }
function TSkRect.MakeInset(DX, DY: Single): TSkRect;
begin
  Result.SetLTRB(Left + DX, Top + DY, Right - DX, Bottom - DY);
end;

{ larger on each side }
function TSkRect.MakeOutset(DX, DY: Single): TSkRect;
begin
  Result.SetLTRB(Left - DX, Top - DY, Right + DX, Bottom + DY);
end;

{ the smaller number comes first }
function TSkRect.MakeSorted: TSkRect;
begin
  Result.SetLTRB(SkMin(Left, Right), SkMin(Top, Bottom), SkMax(Left, Right), SkMax(Top, Bottom));
end;

{ the same four, but this one changes }
procedure TSkRect.Offset(DX, DY: Single);
begin
  Self := MakeOffset(DX, DY);
end;

procedure TSkRect.Inset(DX, DY: Single);
begin
  Self := MakeInset(DX, DY);
end;

procedure TSkRect.Outset(DX, DY: Single);
begin
  Self := MakeOutset(DX, DY);
end;

procedure TSkRect.Sort;
begin
  Self := MakeSorted;
end;

{ the right side and the lower one do not belong to it }
function TSkRect.Contains(X, Y: Single): Boolean;
begin
  Result := (X >= Left) and (X < Right) and (Y >= Top) and (Y < Bottom);
end;

{ as with whole pixels }
function TSkRect.Contains(const R: TSkRect): Boolean;
begin
  Result := not R.IsEmpty and not IsEmpty and (Left <= R.Left) and (Top <= R.Top) and
    (Right >= R.Right) and (Bottom >= R.Bottom);
end;

{ False, and nothing changes, if they share no area }
function TSkRect.Intersect(const A, B: TSkRect): Boolean;
var Both: TSkRect;
begin
  Both.SetLTRB(SkMax(A.Left, B.Left), SkMax(A.Top, B.Top), SkMin(A.Right, B.Right),
    SkMin(A.Bottom, B.Bottom));
  if Both.IsEmpty then Exit(False);
  Self := Both;
  Result := True;
end;

{ with this one }
function TSkRect.Intersect(const R: TSkRect): Boolean;
begin
  Result := Intersect(R, Self);
end;

{ no rectangle has to be made for that }
class function TSkRect.Intersects(const A, B: TSkRect): Boolean;
begin
  Result := (SkMax(A.Left, B.Left) < SkMin(A.Right, B.Right)) and
    (SkMax(A.Top, B.Top) < SkMin(A.Bottom, B.Bottom));
end;

{ an empty one adds nothing }
procedure TSkRect.Join(const R: TSkRect);
begin
  if R.IsEmpty then Exit;
  if IsEmpty then
    Self := R
  else
    SetLTRB(SkMin(Left, R.Left), SkMin(Top, R.Top), SkMax(Right, R.Right), SkMax(Bottom, R.Bottom));
end;

{ each side to the nearest pixel }
function TSkRect.Round: TSkIRect;
begin
  Result.SetLTRB(SkRoundToInt(Left), SkRoundToInt(Top), SkRoundToInt(Right), SkRoundToInt(Bottom));
end;

{ all pixels that are touched }
function TSkRect.RoundOut: TSkIRect;
begin
  Result.SetLTRB(SkFloorToInt(Left), SkFloorToInt(Top), SkCeilToInt(Right), SkCeilToInt(Bottom));
end;

{ only pixels that are covered fully }
function TSkRect.RoundIn: TSkIRect;
begin
  Result.SetLTRB(SkCeilToInt(Left), SkCeilToInt(Top), SkFloorToInt(Right), SkFloorToInt(Bottom));
end;

end.
