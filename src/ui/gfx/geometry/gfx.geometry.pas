{ gfx.geometry - points, sizes and rectangles, with whole numbers and with
  fractions. After Chromium 150's ui/gfx/geometry/point.h, point_f.h,
  vector2d.h, vector2d_f.h, size.h, size_f.h, rect.h, rect_f.h, insets.h,
  insets_f.h, outsets.h, outsets_f.h and their .cc files, and
  rect_conversions.cc, size_conversions.cc and point_conversions.cc. Copyright
  2009-2023 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A point and a vector are the same type.
  - Insets with whole numbers are not kept from adding up to more than a
    LongInt, nor do rectangles that are wider than that move their left side. }
unit gfx.geometry;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

type
  TPoint = record
    X, Y: LongInt;
    class function Create(AX, AY: LongInt): TPoint; static; inline;
    class operator Add(const A, B: TPoint): TPoint; inline;
    class operator Subtract(const A, B: TPoint): TPoint; inline;
    class operator Equal(const A, B: TPoint): Boolean; inline;
    class operator NotEqual(const A, B: TPoint): Boolean; inline;
  end;
  TVector2d = TPoint;

  TPointF = record
    X, Y: Single;
    class function Create(AX, AY: Single): TPointF; overload; static; inline;
    class function Create(const P: TPoint): TPointF; overload; static; inline;
    { as a vector }
    function LengthSquared: Double;
    function Length: Single;
    function IsZero: Boolean; inline;
    function Transposed: TPointF; inline;
    class operator Negative(const A: TPointF): TPointF; inline;
    class operator Add(const A, B: TPointF): TPointF; inline;
    class operator Subtract(const A, B: TPointF): TPointF; inline;
    class operator Equal(const A, B: TPointF): Boolean; inline;
    class operator NotEqual(const A, B: TPointF): Boolean; inline;
  end;
  TVector2dF = TPointF;

  { never less than 0 }
  TSize = record
  private
    FWidth, FHeight: LongInt;
    procedure SetWidth(Value: LongInt); inline;
    procedure SetHeight(Value: LongInt); inline;
  public
    class function Create(AWidth, AHeight: LongInt): TSize; static; inline;
    { there is nothing in it, though one side may still have a length }
    function IsEmpty: Boolean; inline;
    { neither side has any length }
    function IsZero: Boolean; inline;
    { in 64 bits, where two sides of a LongInt always have room }
    function Area64: Int64; inline;
    function Transposed: TSize; inline;
    procedure SetToMin(const Other: TSize);
    procedure SetToMax(const Other: TSize);
    class operator Equal(const A, B: TSize): Boolean; inline;
    class operator NotEqual(const A, B: TSize): Boolean; inline;
    property Width: LongInt read FWidth write SetWidth;
    property Height: LongInt read FHeight write SetHeight;
  end;

  { never less than 0, and 0 if it is next to nothing }
  TSizeF = record
  private
    FWidth, FHeight: Single;
    procedure SetWidth(Value: Single); inline;
    procedure SetHeight(Value: Single); inline;
  public
    class function Create(AWidth, AHeight: Single): TSizeF; overload; static; inline;
    class function Create(const S: TSize): TSizeF; overload; static; inline;
    function IsEmpty: Boolean; inline;
    function IsZero: Boolean; inline;
    function Area: Single; inline;
    function AspectRatio: Single; inline;
    function Transposed: TSizeF; inline;
    { each side by its own factor }
    procedure Scale(ScaleX, ScaleY: Single);
    { the next number that there is }
    procedure SetToNextWidth;
    procedure SetToNextHeight;
    procedure SetToMin(const Other: TSizeF);
    procedure SetToMax(const Other: TSizeF);
    class operator Equal(const A, B: TSizeF): Boolean; inline;
    class operator NotEqual(const A, B: TSizeF): Boolean; inline;
    property Width: Single read FWidth write SetWidth;
    property Height: Single read FHeight write SetHeight;
  end;

  { inwards or outwards }
  TInsets = record
    Top, Left, Bottom, Right: LongInt;
    class function TLBR(ATop, ALeft, ABottom, ARight: LongInt): TInsets; static; inline;
    { the sides cancel each other out: a rectangle keeps its size }
    function IsEmpty: Boolean; inline;
    class operator Equal(const A, B: TInsets): Boolean; inline;
  end;
  TOutsets = TInsets;

  TInsetsF = record
    Top, Left, Bottom, Right: Single;
    class function TLBR(ATop, ALeft, ABottom, ARight: Single): TInsetsF; overload; static; inline;
    { the same on all sides }
    class function Create(All: Single): TInsetsF; overload; static; inline;
    class function Create(const I: TInsets): TInsetsF; overload; static; inline;
    function IsEmpty: Boolean; inline;
    function Scaled(Factor: Single): TInsetsF;
    procedure SetToMax(const Other: TInsetsF);
    class operator Negative(const A: TInsetsF): TInsetsF;
    class operator Add(const A, B: TInsetsF): TInsetsF;
    class operator Subtract(const A, B: TInsetsF): TInsetsF;
    class operator Equal(const A, B: TInsetsF): Boolean;
  end;
  TOutsetsF = TInsetsF;

  { its right and bottom sides are never outside of a LongInt }
  TRect = record
  private
    FX, FY, FWidth, FHeight: LongInt;
    procedure SetX(Value: LongInt); inline;
    procedure SetY(Value: LongInt); inline;
    procedure SetWidth(Value: LongInt); inline;
    procedure SetHeight(Value: LongInt); inline;
    function GetOrigin: TPoint; inline;
    procedure SetOrigin(const Value: TPoint); inline;
    function GetSize: TSize; inline;
    procedure SetSize(const Value: TSize); inline;
  public
    class function Create(AX, AY, AWidth, AHeight: LongInt): TRect; overload; static; inline;
    class function Create(const AnOrigin: TPoint; const ASize: TSize): TRect; overload; static; inline;
    { from two corners }
    class function Bounds(Left, Top, Right, Bottom: LongInt): TRect; static;
    function Right: LongInt; inline;
    function Bottom: LongInt; inline;
    function IsEmpty: Boolean; inline;
    procedure Offset(DX, DY: LongInt);
    procedure Inset(const By: TInsets); overload;
    procedure Inset(By: LongInt); overload;
    procedure Outset(const By: TOutsets); overload;
    procedure Outset(By: LongInt); overload;
    { the left and the upper side belong to it, the right and the lower one do
      not }
    function Contains(AX, AY: LongInt): Boolean; overload;
    function Contains(const Other: TRect): Boolean; overload;
    { have they any area in common? }
    function Intersects(const Other: TRect): Boolean;
    { only what both have; all zeros if there is nothing }
    procedure Intersect(const Other: TRect);
    { False if they don't even touch }
    function InclusiveIntersect(const Other: TRect): Boolean;
    { of an empty one nothing is seen }
    procedure Union(const Other: TRect);
    procedure UnionEvenIfEmpty(const Other: TRect);
    { as much as leaves a rectangle }
    procedure Subtract(const Other: TRect);
    class operator Equal(const A, B: TRect): Boolean; inline;
    class operator NotEqual(const A, B: TRect): Boolean; inline;
    property X: LongInt read FX write SetX;
    property Y: LongInt read FY write SetY;
    property Width: LongInt read FWidth write SetWidth;
    property Height: LongInt read FHeight write SetHeight;
    property Origin: TPoint read GetOrigin write SetOrigin;
    property Size: TSize read GetSize write SetSize;
  end;

  TRectF = record
  private
    FOrigin: TPointF;
    FSize: TSizeF;
    function GetWidth: Single; inline;
    function GetHeight: Single; inline;
    procedure SetWidth(Value: Single); inline;
    procedure SetHeight(Value: Single); inline;
  public
    class function Create(AX, AY, AWidth, AHeight: Single): TRectF; overload; static; inline;
    class function Create(const AnOrigin: TPointF; const ASize: TSizeF): TRectF; overload; static; inline;
    class function Create(const R: TRect): TRectF; overload; static; inline;
    function Right: Single; inline;
    function Bottom: Single; inline;
    function IsEmpty: Boolean; inline;
    function CenterPoint: TPointF;
    procedure Offset(DX, DY: Single); overload;
    procedure Offset(const By: TVector2dF); overload;
    procedure Inset(const By: TInsetsF); overload;
    procedure Inset(By: Single); overload;
    procedure Outset(const By: TOutsetsF); overload;
    procedure Outset(By: Single); overload;
    procedure Scale(ScaleX, ScaleY: Single); overload;
    procedure Scale(Factor: Single); overload;
    function Contains(const P: TPointF): Boolean; overload;
    { the right and the lower side belong to it too }
    function InclusiveContains(const P: TPointF): Boolean;
    function Contains(const Other: TRectF): Boolean; overload;
    function Intersects(const Other: TRectF): Boolean;
    procedure Intersect(const Other: TRectF);
    function InclusiveIntersect(const Other: TRectF): Boolean;
    procedure Union(const Other: TRectF);
    procedure UnionEvenIfEmpty(const Other: TRectF);
    procedure Subtract(const Other: TRectF);
    { x and y change places }
    function Transposed: TRectF;
    class operator Equal(const A, B: TRectF): Boolean; inline;
    class operator NotEqual(const A, B: TRectF): Boolean; inline;
    property X: Single read FOrigin.X write FOrigin.X;
    property Y: Single read FOrigin.Y write FOrigin.Y;
    property Width: Single read GetWidth write SetWidth;
    property Height: Single read GetHeight write SetHeight;
    property Origin: TPointF read FOrigin write FOrigin;
    property Size: TSizeF read FSize write FSize;
  end;

function ToFlooredSize(const S: TSizeF): TSize;
function ToCeiledSize(const S: TSizeF): TSize;
function ToRoundedSize(const S: TSizeF): TSize;
function ToFlooredPoint(const P: TPointF): TPoint;
function ToCeiledPoint(const P: TPointF): TPoint;
function ToRoundedPoint(const P: TPointF): TPoint;
{ the smallest around it, the biggest within, and the one with the nearest sides }
function ToEnclosingRect(const R: TRectF): TRect;
function ToEnclosedRect(const R: TRectF): TRect;
function ToRoundedRect(const R: TRectF): TRect;
{ a side that is at most Error off a whole number is taken for that number }
function ToEnclosingRectIgnoringError(const R: TRectF; Error: Single): TRect;
function ToEnclosedRectIgnoringError(const R: TRectF; Error: Single): TRect;
function IntersectRects(const A, B: TRect): TRect; overload;
function IntersectRects(const A, B: TRectF): TRectF; overload;
function UnionRects(const A, B: TRect): TRect; overload;
function UnionRects(const A, B: TRectF): TRectF; overload;
{ the largest that is found without much ado within what both cover }
function MaximumCoveredRect(const A, B: TRect): TRect; overload;
function MaximumCoveredRect(const A, B: TRectF): TRectF; overload;

{ not so large that a few steps more would make it infinite. No number is 0 }
function ClampFloatGeometry(Value: Double): Single;

implementation

uses Math, base.numerics.safe_conversions;

const
  { eight times the smallest step from 1 }
  kTrivial: Single = 9.5367431640625e-07;

{ the nearest number that a LongInt can be }
function Saturated(Value: Int64): LongInt; inline;
begin
  if Value > High(LongInt) then Exit(High(LongInt));
  if Value < Low(LongInt) then Exit(Low(LongInt));
  Result := Value;
end;

{ so that Start + it is not too much }
function ClampLength(Start, Length: LongInt): LongInt; inline;
begin
  if Length < 0 then Exit(0);
  if (Start > 0) and (Length > High(LongInt) - Start) then Exit(High(LongInt) - Start);
  Result := Length;
end;

{ of a number that is not negative }
function NextAfter(Value: Single): Single;
var Bits: LongWord;
begin
  if Value < kTrivial then Value := kTrivial;
  { the bits of a Single, taken as a whole number, are in the same order as the
    numbers: one more is the next one }
  Bits := LongWord(PLongWord(@Value)^) + 1;
  Result := PSingle(@Bits)^;
end;

function NotTrivial(Value: Single): Single; inline;
begin
  if Value > kTrivial then Result := Value else Result := 0;
end;

{ TPoint }

class function TPoint.Create(AX, AY: LongInt): TPoint;
begin
  Result.X := AX;
  Result.Y := AY;
end;

class operator TPoint.Add(const A, B: TPoint): TPoint;
begin
  { in 64 bits, as the sum of two may be more than 32 have }
  Result.X := Saturated(Int64(A.X) + B.X);
  Result.Y := Saturated(Int64(A.Y) + B.Y);
end;

class operator TPoint.Subtract(const A, B: TPoint): TPoint;
begin
  Result.X := Saturated(Int64(A.X) - B.X);
  Result.Y := Saturated(Int64(A.Y) - B.Y);
end;

class operator TPoint.Equal(const A, B: TPoint): Boolean;
begin
  Result := (A.X = B.X) and (A.Y = B.Y);
end;

class operator TPoint.NotEqual(const A, B: TPoint): Boolean;
begin
  Result := (A.X <> B.X) or (A.Y <> B.Y);
end;

{ TPointF }

class function TPointF.Create(AX, AY: Single): TPointF;
begin
  Result.X := AX;
  Result.Y := AY;
end;

class function TPointF.Create(const P: TPoint): TPointF;
begin
  Result.X := P.X;
  Result.Y := P.Y;
end;

function TPointF.LengthSquared: Double;
begin
  { in Double, since the square of a large Single is no longer one }
  Result := Double(X) * X + Double(Y) * Y;
end;

function TPointF.Length: Single;
begin
  Result := Sqrt(LengthSquared);
end;

function TPointF.IsZero: Boolean;
begin
  Result := (X = 0) and (Y = 0);
end;

function TPointF.Transposed: TPointF;
begin
  Result := TPointF.Create(Y, X);
end;

class operator TPointF.Negative(const A: TPointF): TPointF;
begin
  Result.X := -A.X;
  Result.Y := -A.Y;
end;

class operator TPointF.Add(const A, B: TPointF): TPointF;
begin
  Result.X := A.X + B.X;
  Result.Y := A.Y + B.Y;
end;

class operator TPointF.Subtract(const A, B: TPointF): TPointF;
begin
  Result.X := A.X - B.X;
  Result.Y := A.Y - B.Y;
end;

class operator TPointF.Equal(const A, B: TPointF): Boolean;
begin
  Result := (A.X = B.X) and (A.Y = B.Y);
end;

class operator TPointF.NotEqual(const A, B: TPointF): Boolean;
begin
  Result := not (A = B);
end;

{ TSize }

class function TSize.Create(AWidth, AHeight: LongInt): TSize;
begin
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

procedure TSize.SetWidth(Value: LongInt);
begin
  FWidth := Max(0, Value);
end;

procedure TSize.SetHeight(Value: LongInt);
begin
  FHeight := Max(0, Value);
end;

function TSize.IsEmpty: Boolean;
begin
  Result := (FWidth = 0) or (FHeight = 0);
end;

function TSize.IsZero: Boolean;
begin
  Result := (FWidth = 0) and (FHeight = 0);
end;

function TSize.Area64: Int64;
begin
  Result := Int64(FWidth) * FHeight;
end;

function TSize.Transposed: TSize;
begin
  Result := TSize.Create(FHeight, FWidth);
end;

procedure TSize.SetToMin(const Other: TSize);
begin
  FWidth := Min(FWidth, Other.FWidth);
  FHeight := Min(FHeight, Other.FHeight);
end;

procedure TSize.SetToMax(const Other: TSize);
begin
  FWidth := Max(FWidth, Other.FWidth);
  FHeight := Max(FHeight, Other.FHeight);
end;

class operator TSize.Equal(const A, B: TSize): Boolean;
begin
  Result := (A.FWidth = B.FWidth) and (A.FHeight = B.FHeight);
end;

class operator TSize.NotEqual(const A, B: TSize): Boolean;
begin
  Result := (A.FWidth <> B.FWidth) or (A.FHeight <> B.FHeight);
end;

{ TSizeF }

class function TSizeF.Create(AWidth, AHeight: Single): TSizeF;
begin
  Result.FWidth := NotTrivial(AWidth);
  Result.FHeight := NotTrivial(AHeight);
end;

class function TSizeF.Create(const S: TSize): TSizeF;
begin
  Result.FWidth := S.Width;
  Result.FHeight := S.Height;
end;

procedure TSizeF.SetWidth(Value: Single);
begin
  FWidth := NotTrivial(Value);
end;

procedure TSizeF.SetHeight(Value: Single);
begin
  FHeight := NotTrivial(Value);
end;

function TSizeF.IsEmpty: Boolean;
begin
  Result := (FWidth = 0) or (FHeight = 0);
end;

function TSizeF.IsZero: Boolean;
begin
  Result := (FWidth = 0) and (FHeight = 0);
end;

function TSizeF.Area: Single;
begin
  Result := FWidth * FHeight;
end;

function TSizeF.AspectRatio: Single;
begin
  Result := FWidth / FHeight;
end;

function TSizeF.Transposed: TSizeF;
begin
  Result.FWidth := FHeight;
  Result.FHeight := FWidth;
end;

procedure TSizeF.Scale(ScaleX, ScaleY: Single);
begin
  Width := FWidth * ScaleX;
  Height := FHeight * ScaleY;
end;

procedure TSizeF.SetToNextWidth;
begin
  FWidth := NextAfter(FWidth);
end;

procedure TSizeF.SetToNextHeight;
begin
  FHeight := NextAfter(FHeight);
end;

procedure TSizeF.SetToMin(const Other: TSizeF);
begin
  if Other.FWidth < FWidth then FWidth := Other.FWidth;
  if Other.FHeight < FHeight then FHeight := Other.FHeight;
end;

procedure TSizeF.SetToMax(const Other: TSizeF);
begin
  if Other.FWidth > FWidth then FWidth := Other.FWidth;
  if Other.FHeight > FHeight then FHeight := Other.FHeight;
end;

class operator TSizeF.Equal(const A, B: TSizeF): Boolean;
begin
  Result := (A.FWidth = B.FWidth) and (A.FHeight = B.FHeight);
end;

class operator TSizeF.NotEqual(const A, B: TSizeF): Boolean;
begin
  Result := not (A = B);
end;

{ TInsets }

class function TInsets.TLBR(ATop, ALeft, ABottom, ARight: LongInt): TInsets;
begin
  Result.Top := ATop;
  Result.Left := ALeft;
  Result.Bottom := ABottom;
  Result.Right := ARight;
end;

function TInsets.IsEmpty: Boolean;
begin
  { the sums and not the sides: 5 on the left and -5 on the right only move it }
  Result := (Left + Right = 0) and (Top + Bottom = 0);
end;

class operator TInsets.Equal(const A, B: TInsets): Boolean;
begin
  Result := (A.Top = B.Top) and (A.Left = B.Left) and (A.Bottom = B.Bottom) and (A.Right = B.Right);
end;

{ TInsetsF }

class function TInsetsF.TLBR(ATop, ALeft, ABottom, ARight: Single): TInsetsF;
begin
  Result.Top := ATop;
  Result.Left := ALeft;
  Result.Bottom := ABottom;
  Result.Right := ARight;
end;

class function TInsetsF.Create(All: Single): TInsetsF;
begin
  Result := TInsetsF.TLBR(All, All, All, All);
end;

class function TInsetsF.Create(const I: TInsets): TInsetsF;
begin
  Result := TInsetsF.TLBR(I.Top, I.Left, I.Bottom, I.Right);
end;

function TInsetsF.IsEmpty: Boolean;
begin
  Result := (Left + Right = 0) and (Top + Bottom = 0);
end;

function TInsetsF.Scaled(Factor: Single): TInsetsF;
begin
  Result := TInsetsF.TLBR(Top * Factor, Left * Factor, Bottom * Factor, Right * Factor);
end;

procedure TInsetsF.SetToMax(const Other: TInsetsF);
begin
  if Other.Top > Top then Top := Other.Top;
  if Other.Left > Left then Left := Other.Left;
  if Other.Bottom > Bottom then Bottom := Other.Bottom;
  if Other.Right > Right then Right := Other.Right;
end;

class operator TInsetsF.Negative(const A: TInsetsF): TInsetsF;
begin
  Result := TInsetsF.TLBR(-A.Top, -A.Left, -A.Bottom, -A.Right);
end;

class operator TInsetsF.Add(const A, B: TInsetsF): TInsetsF;
begin
  Result := TInsetsF.TLBR(A.Top + B.Top, A.Left + B.Left, A.Bottom + B.Bottom, A.Right + B.Right);
end;

class operator TInsetsF.Subtract(const A, B: TInsetsF): TInsetsF;
begin
  Result := TInsetsF.TLBR(A.Top - B.Top, A.Left - B.Left, A.Bottom - B.Bottom, A.Right - B.Right);
end;

class operator TInsetsF.Equal(const A, B: TInsetsF): Boolean;
begin
  Result := (A.Top = B.Top) and (A.Left = B.Left) and (A.Bottom = B.Bottom) and (A.Right = B.Right);
end;

{ TRect }

class function TRect.Create(AX, AY, AWidth, AHeight: LongInt): TRect;
begin
  Result.FX := AX;
  Result.FY := AY;
  { the length is cut, not the origin, when the far side would be outside of a
    LongInt }
  Result.FWidth := ClampLength(AX, AWidth);
  Result.FHeight := ClampLength(AY, AHeight);
end;

class function TRect.Create(const AnOrigin: TPoint; const ASize: TSize): TRect;
begin
  Result := TRect.Create(AnOrigin.X, AnOrigin.Y, ASize.Width, ASize.Height);
end;

class function TRect.Bounds(Left, Top, Right, Bottom: LongInt): TRect;
begin
  Result := TRect.Create(Left, Top, Saturated(Int64(Right) - Left), Saturated(Int64(Bottom) - Top));
end;

procedure TRect.SetX(Value: LongInt);
begin
  FX := Value;
  { with a new place the length may be too much }
  FWidth := ClampLength(FX, FWidth);
end;

procedure TRect.SetY(Value: LongInt);
begin
  FY := Value;
  FHeight := ClampLength(FY, FHeight);
end;

procedure TRect.SetWidth(Value: LongInt);
begin
  FWidth := ClampLength(FX, Value);
end;

procedure TRect.SetHeight(Value: LongInt);
begin
  FHeight := ClampLength(FY, Value);
end;

function TRect.GetOrigin: TPoint;
begin
  Result := TPoint.Create(FX, FY);
end;

procedure TRect.SetOrigin(const Value: TPoint);
begin
  X := Value.X;
  Y := Value.Y;
end;

function TRect.GetSize: TSize;
begin
  Result := TSize.Create(FWidth, FHeight);
end;

procedure TRect.SetSize(const Value: TSize);
begin
  Width := Value.Width;
  Height := Value.Height;
end;

function TRect.Right: LongInt;
begin
  { this cannot overflow, because the length was cut to fit }
  Result := FX + FWidth;
end;

function TRect.Bottom: LongInt;
begin
  Result := FY + FHeight;
end;

function TRect.IsEmpty: Boolean;
begin
  Result := (FWidth = 0) or (FHeight = 0);
end;

procedure TRect.Offset(DX, DY: LongInt);
begin
  Origin := Origin + TPoint.Create(DX, DY);
end;

procedure TRect.Inset(const By: TInsets);
begin
  Self := TRect.Create(Saturated(Int64(FX) + By.Left), Saturated(Int64(FY) + By.Top),
    Saturated(Int64(FWidth) - By.Left - By.Right), Saturated(Int64(FHeight) - By.Top - By.Bottom));
end;

procedure TRect.Inset(By: LongInt);
begin
  Inset(TInsets.TLBR(By, By, By, By));
end;

procedure TRect.Outset(const By: TOutsets);
begin
  Inset(TInsets.TLBR(-By.Top, -By.Left, -By.Bottom, -By.Right));
end;

procedure TRect.Outset(By: LongInt);
begin
  Inset(-By);
end;

function TRect.Contains(AX, AY: LongInt): Boolean;
begin
  Result := (AX >= FX) and (AX < Right) and (AY >= FY) and (AY < Bottom);
end;

function TRect.Contains(const Other: TRect): Boolean;
begin
  Result := (Other.FX >= FX) and (Other.Right <= Right) and (Other.FY >= FY) and (Other.Bottom <= Bottom);
end;

function TRect.Intersects(const Other: TRect): Boolean;
begin
  Result := not (IsEmpty or Other.IsEmpty or (Other.FX >= Right) or (Other.Right <= FX) or (Other.FY >= Bottom)
    or (Other.Bottom <= FY));
end;

procedure TRect.Intersect(const Other: TRect);
begin
  { one that only touches is no intersection here }
  if not Intersects(Other) then Self := TRect.Create(0, 0, 0, 0)
  else InclusiveIntersect(Other);
end;

function TRect.InclusiveIntersect(const Other: TRect): Boolean;
{ the sides of what both have }
var L, T, R, B: LongInt;
begin
  L := Max(FX, Other.FX);
  T := Max(FY, Other.FY);
  R := Min(Right, Other.Right);
  B := Min(Bottom, Other.Bottom);
  { 0 wide or high is allowed: then they touch }
  Result := (L <= R) and (T <= B);
  if Result then Self := TRect.Bounds(L, T, R, B) else Self := TRect.Create(0, 0, 0, 0);
end;

procedure TRect.Union(const Other: TRect);
begin
  if IsEmpty then Self := Other
  else if not Other.IsEmpty then UnionEvenIfEmpty(Other);
end;

procedure TRect.UnionEvenIfEmpty(const Other: TRect);
begin
  Self := TRect.Bounds(Min(FX, Other.FX), Min(FY, Other.FY), Max(Right, Other.Right), Max(Bottom, Other.Bottom));
end;

procedure TRect.Subtract(const Other: TRect);
var L, T, R, B: LongInt;
begin
  if not Intersects(Other) then Exit;
  if Other.Contains(Self) then
  begin
    Self := TRect.Create(0, 0, 0, 0);
    Exit;
  end;
  L := FX;
  T := FY;
  R := Right;
  B := Bottom;
  { a rectangle is left only if Other covers one direction completely, and
    reaches one of the sides in the other }
  if (Other.FY <= FY) and (Other.Bottom >= Bottom) then
  begin
    if Other.FX <= FX then L := Other.Right else if Other.Right >= Right then R := Other.FX;
  end
  else if (Other.FX <= FX) and (Other.Right >= Right) then
    if Other.FY <= FY then T := Other.Bottom else if Other.Bottom >= Bottom then B := Other.FY;
  Self := TRect.Bounds(L, T, R, B);
end;

class operator TRect.Equal(const A, B: TRect): Boolean;
begin
  Result := (A.FX = B.FX) and (A.FY = B.FY) and (A.FWidth = B.FWidth) and (A.FHeight = B.FHeight);
end;

class operator TRect.NotEqual(const A, B: TRect): Boolean;
begin
  Result := not (A = B);
end;

{ TRectF }

class function TRectF.Create(AX, AY, AWidth, AHeight: Single): TRectF;
begin
  Result.FOrigin.X := AX;
  Result.FOrigin.Y := AY;
  Result.FSize.Width := AWidth;
  Result.FSize.Height := AHeight;
end;

class function TRectF.Create(const AnOrigin: TPointF; const ASize: TSizeF): TRectF;
begin
  Result.FOrigin := AnOrigin;
  Result.FSize := ASize;
end;

class function TRectF.Create(const R: TRect): TRectF;
begin
  Result := TRectF.Create(R.X, R.Y, R.Width, R.Height);
end;

function TRectF.GetWidth: Single;
begin
  Result := FSize.FWidth;
end;

function TRectF.GetHeight: Single;
begin
  Result := FSize.FHeight;
end;

procedure TRectF.SetWidth(Value: Single);
begin
  FSize.Width := Value;
end;

procedure TRectF.SetHeight(Value: Single);
begin
  FSize.Height := Value;
end;

function TRectF.Right: Single;
begin
  Result := FOrigin.X + FSize.FWidth;
end;

function TRectF.Bottom: Single;
begin
  Result := FOrigin.Y + FSize.FHeight;
end;

function TRectF.IsEmpty: Boolean;
begin
  Result := FSize.IsEmpty;
end;

function TRectF.CenterPoint: TPointF;
begin
  Result := TPointF.Create(X + Width / 2, Y + Height / 2);
end;

procedure TRectF.Offset(DX, DY: Single);
begin
  X := X + DX;
  Y := Y + DY;
end;

procedure TRectF.Offset(const By: TVector2dF);
begin
  Offset(By.X, By.Y);
end;

procedure TRectF.Inset(const By: TInsetsF);
begin
  Offset(By.Left, By.Top);
  { a side that comes out below 0 is set to 0 }
  Width := Width - (By.Left + By.Right);
  Height := Height - (By.Top + By.Bottom);
end;

procedure TRectF.Inset(By: Single);
begin
  Inset(TInsetsF.Create(By));
end;

procedure TRectF.Outset(const By: TOutsetsF);
begin
  Inset(-By);
end;

procedure TRectF.Outset(By: Single);
begin
  Inset(-By);
end;

procedure TRectF.Scale(ScaleX, ScaleY: Single);
begin
  X := X * ScaleX;
  Y := Y * ScaleY;
  FSize.Scale(ScaleX, ScaleY);
end;

procedure TRectF.Scale(Factor: Single);
begin
  Scale(Factor, Factor);
end;

function TRectF.Contains(const P: TPointF): Boolean;
begin
  Result := (P.X >= X) and (P.X < Right) and (P.Y >= Y) and (P.Y < Bottom);
end;

function TRectF.InclusiveContains(const P: TPointF): Boolean;
begin
  Result := (P.X >= X) and (P.X <= Right) and (P.Y >= Y) and (P.Y <= Bottom);
end;

function TRectF.Contains(const Other: TRectF): Boolean;
begin
  Result := (Other.X >= X) and (Other.Right <= Right) and (Other.Y >= Y) and (Other.Bottom <= Bottom);
end;

function TRectF.Intersects(const Other: TRectF): Boolean;
begin
  Result := not IsEmpty and not Other.IsEmpty and (Other.X < Right) and (Other.Right > X) and (Other.Y < Bottom)
    and (Other.Bottom > Y);
end;

procedure TRectF.Intersect(const Other: TRectF);
var L, T, R, B: Single;
begin
  L := Max(X, Other.X);
  T := Max(Y, Other.Y);
  R := Min(Right, Other.Right);
  B := Min(Bottom, Other.Bottom);
  { also when they only touch }
  if IsEmpty or Other.IsEmpty or (L >= R) or (T >= B) then Self := TRectF.Create(0, 0, 0, 0)
  else Self := TRectF.Create(L, T, R - L, B - T);
end;

function TRectF.InclusiveIntersect(const Other: TRectF): Boolean;
var L, T, R, B: Single;
begin
  L := Max(X, Other.X);
  T := Max(Y, Other.Y);
  R := Min(Right, Other.Right);
  B := Min(Bottom, Other.Bottom);
  Result := (L <= R) and (T <= B);
  if Result then Self := TRectF.Create(L, T, R - L, B - T) else Self := TRectF.Create(0, 0, 0, 0);
end;

procedure TRectF.Union(const Other: TRectF);
begin
  if IsEmpty then Self := Other
  else if not Other.IsEmpty then UnionEvenIfEmpty(Other);
end;

procedure TRectF.UnionEvenIfEmpty(const Other: TRectF);
var L, T, R, B: Single;
begin
  L := Min(X, Other.X);
  T := Min(Y, Other.Y);
  R := Max(Right, Other.Right);
  B := Max(Bottom, Other.Bottom);
  Self := TRectF.Create(L, T, R - L, B - T);
  { what was lost by rounding must not be missing }
  if (Right < R) and (Width < MaxSingle) then FSize.SetToNextWidth;
  if (Bottom < B) and (Height < MaxSingle) then FSize.SetToNextHeight;
end;

procedure TRectF.Subtract(const Other: TRectF);
var L, T, R, B: Single;
begin
  if not Intersects(Other) then Exit;
  if Other.Contains(Self) then
  begin
    Self := TRectF.Create(0, 0, 0, 0);
    Exit;
  end;
  L := X;
  T := Y;
  R := Right;
  B := Bottom;
  if (Other.Y <= Y) and (Other.Bottom >= Bottom) then
  begin
    if Other.X <= X then L := Other.Right else if Other.Right >= Right then R := Other.X;
  end
  else if (Other.X <= X) and (Other.Right >= Right) then
    if Other.Y <= Y then T := Other.Bottom else if Other.Bottom >= Bottom then B := Other.Y;
  Self := TRectF.Create(L, T, R - L, B - T);
end;

function TRectF.Transposed: TRectF;
begin
  Result := TRectF.Create(Y, X, Height, Width);
end;

class operator TRectF.Equal(const A, B: TRectF): Boolean;
begin
  Result := (A.FOrigin = B.FOrigin) and (A.FSize = B.FSize);
end;

class operator TRectF.NotEqual(const A, B: TRectF): Boolean;
begin
  Result := not (A = B);
end;

{ conversions }

function ToFlooredSize(const S: TSizeF): TSize;
begin
  Result := TSize.Create(ClampFloor(S.Width), ClampFloor(S.Height));
end;

function ToCeiledSize(const S: TSizeF): TSize;
begin
  Result := TSize.Create(ClampCeil(S.Width), ClampCeil(S.Height));
end;

function ToRoundedSize(const S: TSizeF): TSize;
begin
  Result := TSize.Create(ClampRound(S.Width), ClampRound(S.Height));
end;

function ToFlooredPoint(const P: TPointF): TPoint;
begin
  Result := TPoint.Create(ClampFloor(P.X), ClampFloor(P.Y));
end;

function ToCeiledPoint(const P: TPointF): TPoint;
begin
  Result := TPoint.Create(ClampCeil(P.X), ClampCeil(P.Y));
end;

function ToRoundedPoint(const P: TPointF): TPoint;
begin
  Result := TPoint.Create(ClampRound(P.X), ClampRound(P.Y));
end;

function FloorIgnoringError(F, Error: Single): LongInt;
var Rounded: LongInt;
begin
  Rounded := ClampRound(F);
  { near enough to a whole number: a sum that should have been 5 may be
    4.9999995 }
  if Abs(Rounded - F) < Error then Result := Rounded else Result := ClampFloor(F);
end;

function CeilIgnoringError(F, Error: Single): LongInt;
var Rounded: LongInt;
begin
  Rounded := ClampRound(F);
  if Abs(Rounded - F) < Error then Result := Rounded else Result := ClampCeil(F);
end;

function ToEnclosingRectIgnoringError(const R: TRectF; Error: Single): TRect;
var Left, Top, Right, Bottom: LongInt;
begin
  Left := FloorIgnoringError(R.X, Error);
  { one without width stays so, and is not made one pixel wide }
  Right := Left;
  if R.Width <> 0 then Right := CeilIgnoringError(R.Right, Error);
  Top := FloorIgnoringError(R.Y, Error);
  Bottom := Top;
  if R.Height <> 0 then Bottom := CeilIgnoringError(R.Bottom, Error);
  Result := TRect.Bounds(Left, Top, Right, Bottom);
end;

function ToEnclosedRectIgnoringError(const R: TRectF; Error: Single): TRect;
var Left, Top, Right, Bottom: LongInt;
begin
  { the other way round: the near sides go up and the far ones down }
  Left := CeilIgnoringError(R.X, Error);
  Right := Left;
  if R.Width <> 0 then Right := FloorIgnoringError(R.Right, Error);
  Top := CeilIgnoringError(R.Y, Error);
  Bottom := Top;
  if R.Height <> 0 then Bottom := FloorIgnoringError(R.Bottom, Error);
  Result := TRect.Bounds(Left, Top, Right, Bottom);
end;

function ToEnclosingRect(const R: TRectF): TRect;
begin
  Result := ToEnclosingRectIgnoringError(R, 0);
end;

function ToEnclosedRect(const R: TRectF): TRect;
begin
  Result := TRect.Bounds(ClampCeil(R.X), ClampCeil(R.Y), ClampFloor(R.Right), ClampFloor(R.Bottom));
end;

function ToRoundedRect(const R: TRectF): TRect;
begin
  { each side is rounded by itself, so that neighbours still touch; the size may
    change by one }
  Result := TRect.Bounds(ClampRound(R.X), ClampRound(R.Y), ClampRound(R.Right), ClampRound(R.Bottom));
end;

function IntersectRects(const A, B: TRect): TRect;
begin
  Result := A;
  Result.Intersect(B);
end;

function IntersectRects(const A, B: TRectF): TRectF;
begin
  Result := A;
  Result.Intersect(B);
end;

function UnionRects(const A, B: TRect): TRect;
begin
  Result := A;
  Result.Union(B);
end;

function UnionRects(const A, B: TRectF): TRectF;
begin
  Result := A;
  Result.Union(B);
end;

function MaximumCoveredRect(const A, B: TRect): TRect;
var
  Common, Grown: TRect;
begin
  { A and B themselves are covered: the larger one is the first guess }
  Result := A;
  if B.Size.Area64 > Result.Size.Area64 then
    Result := B;
  Common := A;
  Common.InclusiveIntersect(B);
  { they have nothing in common, so nothing larger is covered }
  if Common.Size.IsZero then
    Exit;
  { as wide as what they share, both cover all from the top of the higher one to
    the bottom of the lower one }
  Grown := TRect.Bounds(Common.X, Min(A.Y, B.Y), Common.Right, Max(A.Bottom, B.Bottom));
  if Grown.Size.Area64 > Result.Size.Area64 then
    Result := Grown;
  { and as high as what they share, from the left of one to the right of the
    other }
  Grown := TRect.Bounds(Min(A.X, B.X), Common.Y, Max(A.Right, B.Right), Common.Bottom);
  if Grown.Size.Area64 > Result.Size.Area64 then
    Result := Grown;
end;

function MaximumCoveredRect(const A, B: TRectF): TRectF;
var
  Common, Grown: TRectF;
begin
  Result := A;
  if B.Size.Area > Result.Size.Area then
    Result := B;
  Common := A;
  Common.InclusiveIntersect(B);
  if Common.Size.IsZero then
    Exit;
  Grown := Common;
  Grown.Y := Min(A.Y, B.Y);
  Grown.Height := Max(A.Bottom, B.Bottom) - Grown.Y;
  if Grown.Size.Area > Result.Size.Area then
    Result := Grown;
  Grown := Common;
  Grown.X := Min(A.X, B.X);
  Grown.Width := Max(A.Right, B.Right) - Grown.X;
  if Grown.Size.Area > Result.Size.Area then
    Result := Grown;
end;

function ClampFloatGeometry(Value: Double): Single;
const kMost: Single = 3.4028234663852886e38 / 1e6;
{ a millionth of the largest Single, so that there is room for more steps }
begin
  if IsNan(Value) then Exit(0);
  if Value > kMost then Exit(kMost);
  if Value < -kMost then Exit(-kMost);
  Result := Value;
end;

end.
