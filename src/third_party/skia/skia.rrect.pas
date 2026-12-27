{ skia.rrect - a rectangle with round corners. After include/core/SkRRect.h,
  src/core/SkRRect.cpp and src/core/SkScaleToSides.h of the Skia that is in Chromium 150.
  Copyright 2012 Google Inc. Pascal version copyright (c) 2026 telperion2025. BSD licence,
  see licences/skia.txt.

  What is different here:
  - `Transform` is the older way of doing it, which is the one Chromium asks for;
  - reading, writing and dumping are left out. }
unit skia.rrect;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses skia.rect, skia.matrix;

type
  { simple: all corners the same. Nine patch: what is above each other is as wide, and what
    is beside each other as high }
  TSkRRectType = (kSkRRectEmpty, kSkRRectRect, kSkRRectOval, kSkRRectSimple,
    kSkRRectNinePatch, kSkRRectComplex);
  TSkRRectCorner = (kSkUpperLeft, kSkUpperRight, kSkLowerRight, kSkLowerLeft);
  TSkRadii = array[TSkRRectCorner] of TSkVector;

  PSkRRect = ^TSkRRect;
  TSkRRect = record
  private
    FRect: TSkRect;
    FRadii: TSkRadii;
    FType: TSkRRectType;
    function InitializeRect(const R: TSkRect): Boolean;
    procedure ComputeType;
    function ScaleRadii: Boolean;
    function CheckCornerContainment(X, Y: Single): Boolean;
  public
    class function MakeEmpty: TSkRRect; static;
    class function MakeRect(const R: TSkRect): TSkRRect; static;
    class function MakeOval(const R: TSkRect): TSkRRect; static;
    class function MakeRectXY(const R: TSkRect; XRadius, YRadius: Single): TSkRRect; static;
    class function MakeRectRadii(const R: TSkRect; const Radii: TSkRadii): TSkRRect; static;
    class operator Equal(const A, B: TSkRRect): Boolean;
    class operator NotEqual(const A, B: TSkRRect): Boolean;
    procedure SetRect(const R: TSkRect);
    procedure SetOval(const Oval: TSkRect);
    procedure SetRectXY(const R: TSkRect; XRadius, YRadius: Single);
    procedure SetNinePatch(const R: TSkRect; LeftRadius, TopRadius, RightRadius,
      BottomRadius: Single);
    { radii that are too long for a side are made shorter, all of them alike }
    procedure SetRectRadii(const R: TSkRect; const Radii: TSkRadii);
    property Kind: TSkRRectType read FType;
    property Rect: TSkRect read FRect;
    property Radii: TSkRadii read FRadii;
    function IsEmpty: Boolean; inline;
    function IsRect: Boolean; inline;
    function IsOval: Boolean; inline;
    function IsSimple: Boolean; inline;
    function IsNinePatch: Boolean; inline;
    function IsComplex: Boolean; inline;
    function Width: Single;
    function Height: Single;
    function IsValid: Boolean;
    function Contains(const R: TSkRect): Boolean;
    function MakeInset(DX, DY: Single): TSkRRect;
    function MakeOutset(DX, DY: Single): TSkRRect;
    function MakeOffset(DX, DY: Single): TSkRRect;
    procedure Inset(DX, DY: Single);
    procedure Outset(DX, DY: Single);
    procedure Offset(DX, DY: Single);
    { False when the result is not a rectangle along the axes }
    function Transform(const M: TSkMatrix; out Dst: TSkRRect): Boolean;
    { a large rectangle that lies within it }
    function InnerBounds: TSkRect;
  end;

{ makes A and B, the radii at both ends of a side, so much shorter that both fit }
procedure SkAdjustRadii(Limit, Scale: Double; var A, B: Single);

implementation

const
  kNoRadii: TSkRadii = ((X: 0; Y: 0), (X: 0; Y: 0), (X: 0; Y: 0), (X: 0; Y: 0));

{ of a number above 0: the one before it }
function JustBelow(X: Single): Single; inline;
var
  Bits: LongWord absolute X;
  Below: LongWord;
begin
  { the bits of numbers above 0 are in the same order as the numbers }
  Below := Bits - 1;
  Result := PSingle(@Below)^;
end;

procedure SkAdjustRadii(Limit, Scale: Double; var A, B: Single);
var
  Least, Most: PSingle;
  Sum: Single;
begin
  A := Double(A) * Scale;
  B := Double(B) * Scale;
  Sum := A + B;
  if Sum > Limit then
  begin
    { the numbers were rounded upwards }
    if A > B then
    begin
      Least := @B;
      Most := @A;
    end
    else
    begin
      Least := @A;
      Most := @B;
    end;
    { the longer one gets shorter, as it can be seen less there }
    Most^ := Limit - Least^;
    Sum := Most^ + Least^;
    while Sum > Limit do
    begin
      Most^ := JustBelow(Most^);
      Sum := Most^ + Least^;
    end;
  end;
end;

function ClampToZero(var Radii: TSkRadii): Boolean;
var
  I: TSkRRectCorner;
begin
  Result := True;
  for I := Low(I) to High(I) do
    { a corner needs both radii to be round }
    if (Radii[I].X <= 0) or (Radii[I].Y <= 0) then
      Radii[I].SetXY(0, 0)
    else
      Result := False;
end;

function AreNinePatch(const R: TSkRadii): Boolean;
begin
  Result := (R[kSkUpperLeft].X = R[kSkLowerLeft].X) and (R[kSkUpperLeft].Y = R[kSkUpperRight].Y) and
    (R[kSkUpperRight].X = R[kSkLowerRight].X) and (R[kSkLowerLeft].Y = R[kSkLowerRight].Y);
end;

function HalfWidth(const R: TSkRect): Single;
begin
  Result := SkMidpoint(-R.Left, R.Right);
end;

function HalfHeight(const R: TSkRect): Single;
begin
  Result := SkMidpoint(-R.Top, R.Bottom);
end;

{ ---- TSkRRect ---------------------------------------------------------------------- }

class function TSkRRect.MakeEmpty: TSkRRect;
begin
  Result.FRect.SetEmpty;
  Result.FRadii := kNoRadii;
  Result.FType := kSkRRectEmpty;
end;

class function TSkRRect.MakeRect(const R: TSkRect): TSkRRect;
begin
  Result.SetRect(R);
end;

class function TSkRRect.MakeOval(const R: TSkRect): TSkRRect;
begin
  Result.SetOval(R);
end;

class function TSkRRect.MakeRectXY(const R: TSkRect; XRadius, YRadius: Single): TSkRRect;
begin
  Result.SetRectXY(R, XRadius, YRadius);
end;

class function TSkRRect.MakeRectRadii(const R: TSkRect; const Radii: TSkRadii): TSkRRect;
begin
  Result.SetRectRadii(R, Radii);
end;

class operator TSkRRect.Equal(const A, B: TSkRRect): Boolean;
var
  I: TSkRRectCorner;
begin
  Result := A.FRect = B.FRect;
  for I := Low(I) to High(I) do
    Result := Result and (A.FRadii[I] = B.FRadii[I]);
end;

class operator TSkRRect.NotEqual(const A, B: TSkRRect): Boolean;
begin
  Result := not (A = B);
end;

{ False when that is all there is to it: it is empty, or not made of numbers }
function TSkRRect.InitializeRect(const R: TSkRect): Boolean;
begin
  FRadii := kNoRadii;
  FType := kSkRRectEmpty;
  { broken numbers make it empty }
  if not R.IsFinite then
  begin
    FRect.SetEmpty;
    Exit(False);
  end;
  FRect := R.MakeSorted;
  Result := not FRect.IsEmpty;
end;

procedure TSkRRect.SetRect(const R: TSkRect);
begin
  if InitializeRect(R) then
    FType := kSkRRectRect;
end;

procedure TSkRRect.SetOval(const Oval: TSkRect);
var
  I: TSkRRectCorner;
  XRadius, YRadius: Single;
begin
  if not InitializeRect(Oval) then
    Exit;
  XRadius := HalfWidth(FRect);
  YRadius := HalfHeight(FRect);
  { too thin to be round }
  if (XRadius = 0) or (YRadius = 0) then
    FType := kSkRRectRect
  else
  begin
    for I := Low(I) to High(I) do
      FRadii[I].SetXY(XRadius, YRadius);
    FType := kSkRRectOval;
  end;
end;

procedure TSkRRect.SetRectXY(const R: TSkRect; XRadius, YRadius: Single);
var
  I: TSkRRectCorner;
  Scale: Single;
begin
  if not InitializeRect(R) then
    Exit;
  { broken radii are none }
  if not SkIsFinite(XRadius, YRadius) then
  begin
    XRadius := 0;
    YRadius := 0;
  end;
  { two corners do not fit on one side }
  if (FRect.Width < XRadius + XRadius) or (FRect.Height < YRadius + YRadius) then
  begin
    { at most one of the two is without end }
    Scale := SkMin(FRect.Width / (XRadius + XRadius), FRect.Height / (YRadius + YRadius));
    XRadius := XRadius * Scale;
    YRadius := YRadius * Scale;
  end;
  { without round corners it is a rectangle }
  if (XRadius <= 0) or (YRadius <= 0) then
  begin
    SetRect(R);
    Exit;
  end;
  for I := Low(I) to High(I) do
    FRadii[I].SetXY(XRadius, YRadius);
  FType := kSkRRectSimple;
  { only the corners are left, so it is an oval }
  if (XRadius >= FRect.Width * 0.5) and (YRadius >= FRect.Height * 0.5) then
    FType := kSkRRectOval;
end;

procedure TSkRRect.SetNinePatch(const R: TSkRect; LeftRadius, TopRadius, RightRadius,
  BottomRadius: Single);
var
  Scale: Single;
begin
  if not InitializeRect(R) then
    Exit;
  { broken radii are none }
  if not (SkIsFinite(LeftRadius, TopRadius) and SkIsFinite(RightRadius, BottomRadius)) then
  begin
    SetRect(R);
    Exit;
  end;
  LeftRadius := SkMax(LeftRadius, 0);
  TopRadius := SkMax(TopRadius, 0);
  RightRadius := SkMax(RightRadius, 0);
  BottomRadius := SkMax(BottomRadius, 0);
  { all of them get shorter by the same factor, so that both directions fit }
  Scale := 1;
  if LeftRadius + RightRadius > FRect.Width then
    Scale := FRect.Width / (LeftRadius + RightRadius);
  if TopRadius + BottomRadius > FRect.Height then
    Scale := SkMin(Scale, FRect.Height / (TopRadius + BottomRadius));
  if Scale < 1 then
  begin
    LeftRadius := LeftRadius * Scale;
    TopRadius := TopRadius * Scale;
    RightRadius := RightRadius * Scale;
    BottomRadius := BottomRadius * Scale;
  end;
  { the same on both sides }
  if (LeftRadius = RightRadius) and (TopRadius = BottomRadius) then
  begin
    if (LeftRadius >= FRect.Width * 0.5) and (TopRadius >= FRect.Height * 0.5) then
      FType := kSkRRectOval
    else if (LeftRadius = 0) or (TopRadius = 0) then
    begin
      SetRect(R);
      Exit;
    end
    else
      FType := kSkRRectSimple;
  end
  else
    FType := kSkRRectNinePatch;
  FRadii[kSkUpperLeft].SetXY(LeftRadius, TopRadius);
  FRadii[kSkUpperRight].SetXY(RightRadius, TopRadius);
  FRadii[kSkLowerRight].SetXY(RightRadius, BottomRadius);
  FRadii[kSkLowerLeft].SetXY(LeftRadius, BottomRadius);
  { nothing round is left }
  if ClampToZero(FRadii) then
  begin
    SetRect(R);
    Exit;
  end;
  if (FType = kSkRRectNinePatch) and not AreNinePatch(FRadii) then
    FType := kSkRRectComplex;
end;

procedure TSkRRect.SetRectRadii(const R: TSkRect; const Radii: TSkRadii);
begin
  if not InitializeRect(R) then
    Exit;
  { broken radii are none }
  if not SkArePointsFinite(@Radii, 4) then
  begin
    SetRect(R);
    Exit;
  end;
  FRadii := Radii;
  if ClampToZero(FRadii) then
  begin
    SetRect(R);
    Exit;
  end;
  ScaleRadii;
  { the numbers still do not fit together }
  if not IsValid then
    SetRect(R);
end;

{ whether anything was made shorter }
function TSkRRect.ScaleRadii: Boolean;
var
  Scale, W, H: Double;

  procedure FindScale(Radius1, Radius2, Limit: Double);
  begin
    if (Radius1 + Radius2 > Limit) and (Limit / (Radius1 + Radius2) < Scale) then
      Scale := Limit / (Radius1 + Radius2);
  end;

  { one that is so small that adding it changes nothing is none }
  procedure FlushToZero(var A, B: Single);
  var
    Sum: Single;
  begin
    Sum := A + B;
    if Sum = A then
      B := 0
    else if Sum = B then
      A := 0;
  end;

begin
  Scale := 1;
  { with doubles, as much is lost otherwise }
  W := Double(FRect.Right) - Double(FRect.Left);
  H := Double(FRect.Bottom) - Double(FRect.Top);
  FindScale(FRadii[kSkUpperLeft].X, FRadii[kSkUpperRight].X, W);
  FindScale(FRadii[kSkUpperRight].Y, FRadii[kSkLowerRight].Y, H);
  FindScale(FRadii[kSkLowerRight].X, FRadii[kSkLowerLeft].X, W);
  FindScale(FRadii[kSkLowerLeft].Y, FRadii[kSkUpperLeft].Y, H);
  FlushToZero(FRadii[kSkUpperLeft].X, FRadii[kSkUpperRight].X);
  FlushToZero(FRadii[kSkUpperRight].Y, FRadii[kSkLowerRight].Y);
  FlushToZero(FRadii[kSkLowerRight].X, FRadii[kSkLowerLeft].X);
  FlushToZero(FRadii[kSkLowerLeft].Y, FRadii[kSkUpperLeft].Y);
  { all of them get shorter by the same factor }
  if Scale < 1 then
  begin
    SkAdjustRadii(W, Scale, FRadii[kSkUpperLeft].X, FRadii[kSkUpperRight].X);
    SkAdjustRadii(H, Scale, FRadii[kSkUpperRight].Y, FRadii[kSkLowerRight].Y);
    SkAdjustRadii(W, Scale, FRadii[kSkLowerRight].X, FRadii[kSkLowerLeft].X);
    SkAdjustRadii(H, Scale, FRadii[kSkLowerLeft].Y, FRadii[kSkUpperLeft].Y);
  end;
  ClampToZero(FRadii);
  ComputeType;
  Result := Scale < 1;
end;

procedure TSkRRect.ComputeType;
var
  I: TSkRRectCorner;
  AllEqual, AllSquare: Boolean;
begin
  if FRect.IsEmpty then
  begin
    FType := kSkRRectEmpty;
    Exit;
  end;
  AllEqual := True;
  AllSquare := (FRadii[kSkUpperLeft].X = 0) or (FRadii[kSkUpperLeft].Y = 0);
  for I := kSkUpperRight to kSkLowerLeft do
  begin
    if (FRadii[I].X <> 0) and (FRadii[I].Y <> 0) then
      AllSquare := False;
    if FRadii[I] <> FRadii[Pred(I)] then
      AllEqual := False;
  end;
  if AllSquare then
    FType := kSkRRectRect
  else if AllEqual then
  begin
    if (FRadii[kSkUpperLeft].X >= FRect.Width * 0.5) and (FRadii[kSkUpperLeft].Y >= FRect.Height * 0.5) then
      FType := kSkRRectOval
    else
      FType := kSkRRectSimple;
  end
  else
  begin
    if AreNinePatch(FRadii) then
      FType := kSkRRectNinePatch
    else
      FType := kSkRRectComplex;
    if not IsValid then
      SetRect(FRect);
  end;
end;

function TSkRRect.IsEmpty: Boolean;
begin
  Result := FType = kSkRRectEmpty;
end;

function TSkRRect.IsRect: Boolean;
begin
  Result := FType = kSkRRectRect;
end;

function TSkRRect.IsOval: Boolean;
begin
  Result := FType = kSkRRectOval;
end;

function TSkRRect.IsSimple: Boolean;
begin
  Result := FType = kSkRRectSimple;
end;

function TSkRRect.IsNinePatch: Boolean;
begin
  Result := FType = kSkRRectNinePatch;
end;

function TSkRRect.IsComplex: Boolean;
begin
  Result := FType = kSkRRectComplex;
end;

function TSkRRect.Width: Single;
begin
  Result := FRect.Width;
end;

function TSkRRect.Height: Single;
begin
  Result := FRect.Height;
end;

function RadiusFits(Radius, Least, Most: Single): Boolean;
begin
  Result := (Least <= Most) and (Radius <= Most - Least) and (Least + Radius <= Most) and
    (Most - Radius >= Least) and (Radius >= 0);
end;

function AreRectAndRadiiValid(const R: TSkRect; const Radii: TSkRadii): Boolean;
var
  I: TSkRRectCorner;
begin
  if not R.IsFinite or not R.IsSorted then
    Exit(False);
  for I := Low(I) to High(I) do
    if not RadiusFits(Radii[I].X, R.Left, R.Right) or not RadiusFits(Radii[I].Y, R.Top, R.Bottom) then
      Exit(False);
  Result := True;
end;

function TSkRRect.IsValid: Boolean;
var
  I: TSkRRectCorner;
  AllZero, AllSquare, AllSame, NinePatch: Boolean;
begin
  if not AreRectAndRadiiValid(FRect, FRadii) then
    Exit(False);
  AllZero := FRadii[kSkUpperLeft].IsZero;
  AllSquare := (FRadii[kSkUpperLeft].X = 0) or (FRadii[kSkUpperLeft].Y = 0);
  AllSame := True;
  for I := kSkUpperRight to kSkLowerLeft do
  begin
    if not FRadii[I].IsZero then
      AllZero := False;
    if FRadii[I] <> FRadii[Pred(I)] then
      AllSame := False;
    if (FRadii[I].X <> 0) and (FRadii[I].Y <> 0) then
      AllSquare := False;
  end;
  NinePatch := AreNinePatch(FRadii);
  case FType of
    kSkRRectEmpty:
      Result := FRect.IsEmpty and AllZero;
    kSkRRectRect:
      Result := not FRect.IsEmpty and AllZero;
    kSkRRectOval:
      begin
        Result := not FRect.IsEmpty and not AllZero and AllSame and not AllSquare;
        for I := Low(I) to High(I) do
          Result := Result and SkNearlyEqual(FRadii[I].X, HalfWidth(FRect)) and
            SkNearlyEqual(FRadii[I].Y, HalfHeight(FRect));
      end;
    kSkRRectSimple:
      Result := not FRect.IsEmpty and not AllZero and AllSame and not AllSquare;
    kSkRRectNinePatch:
      Result := not FRect.IsEmpty and not AllZero and not AllSame and not AllSquare and NinePatch;
  else
    Result := not FRect.IsEmpty and not AllZero and not AllSame and not AllSquare and not NinePatch;
  end;
end;

{ X, Y is within the rectangle: is it also within the round corner? }
function TSkRRect.CheckCornerContainment(X, Y: Single): Boolean;
var
  P: TSkPoint;
  Corner: TSkRRectCorner;
  Distance, Product: Single;
begin
  if FType = kSkRRectOval then
  begin
    { an oval is like one large corner }
    P := TSkPoint.Make(X - FRect.CenterX, Y - FRect.CenterY);
    Corner := kSkUpperLeft;
  end
  else if (X < FRect.Left + FRadii[kSkUpperLeft].X) and (Y < FRect.Top + FRadii[kSkUpperLeft].Y) then
  begin
    Corner := kSkUpperLeft;
    P := TSkPoint.Make(X - (FRect.Left + FRadii[Corner].X), Y - (FRect.Top + FRadii[Corner].Y));
  end
  else if (X < FRect.Left + FRadii[kSkLowerLeft].X) and (Y > FRect.Bottom - FRadii[kSkLowerLeft].Y) then
  begin
    Corner := kSkLowerLeft;
    P := TSkPoint.Make(X - (FRect.Left + FRadii[Corner].X), Y - (FRect.Bottom - FRadii[Corner].Y));
  end
  else if (X > FRect.Right - FRadii[kSkUpperRight].X) and (Y < FRect.Top + FRadii[kSkUpperRight].Y) then
  begin
    Corner := kSkUpperRight;
    P := TSkPoint.Make(X - (FRect.Right - FRadii[Corner].X), Y - (FRect.Top + FRadii[Corner].Y));
  end
  else if (X > FRect.Right - FRadii[kSkLowerRight].X) and (Y > FRect.Bottom - FRadii[kSkLowerRight].Y) then
  begin
    Corner := kSkLowerRight;
    P := TSkPoint.Make(X - (FRect.Right - FRadii[Corner].X), Y - (FRect.Bottom - FRadii[Corner].Y));
  end
  else
    Exit(True);
  { the formula of an oval, without a division }
  Distance := Sqr(P.X) * Sqr(FRadii[Corner].Y) + Sqr(P.Y) * Sqr(FRadii[Corner].X);
  Product := FRadii[Corner].X * FRadii[Corner].Y;
  Result := Distance <= Product * Product;
end;

function TSkRRect.Contains(const R: TSkRect): Boolean;
begin
  if not FRect.Contains(R) then
    Exit(False);
  Result := IsRect or (CheckCornerContainment(R.Left, R.Top) and
    CheckCornerContainment(R.Right, R.Top) and CheckCornerContainment(R.Right, R.Bottom) and
    CheckCornerContainment(R.Left, R.Bottom));
end;

function TSkRRect.MakeInset(DX, DY: Single): TSkRRect;
var
  R: TSkRect;
  I: TSkRRectCorner;
  Smaller: TSkRadii;
  Degenerate: Boolean;
begin
  R := FRect.MakeInset(DX, DY);
  Degenerate := False;
  { nothing is left in this direction but the middle }
  if R.Right <= R.Left then
  begin
    Degenerate := True;
    R.Left := SkMidpoint(R.Left, R.Right);
    R.Right := R.Left;
  end;
  if R.Bottom <= R.Top then
  begin
    Degenerate := True;
    R.Top := SkMidpoint(R.Top, R.Bottom);
    R.Bottom := R.Top;
  end;
  Result := MakeEmpty;
  if Degenerate then
  begin
    Result.FRect := R;
    Exit;
  end;
  if not R.IsFinite then
    Exit;
  Smaller := FRadii;
  { the radii get shorter by as much, unless there are none }
  for I := Low(I) to High(I) do
  begin
    if Smaller[I].X <> 0 then
      Smaller[I].X := Smaller[I].X - DX;
    if Smaller[I].Y <> 0 then
      Smaller[I].Y := Smaller[I].Y - DY;
  end;
  Result.SetRectRadii(R, Smaller);
end;

function TSkRRect.MakeOutset(DX, DY: Single): TSkRRect;
begin
  Result := MakeInset(-DX, -DY);
end;

function TSkRRect.MakeOffset(DX, DY: Single): TSkRRect;
begin
  Result := Self;
  Result.FRect.Offset(DX, DY);
end;

procedure TSkRRect.Inset(DX, DY: Single);
begin
  Self := MakeInset(DX, DY);
end;

procedure TSkRRect.Outset(DX, DY: Single);
begin
  Self := MakeInset(-DX, -DY);
end;

procedure TSkRRect.Offset(DX, DY: Single);
begin
  FRect.Offset(DX, DY);
end;

function TSkRRect.Transform(const M: TSkMatrix; out Dst: TSkRRect): Boolean;
const
  { the corner that comes here with a quarter turn }
  kFrom: array[Boolean, TSkRRectCorner] of TSkRRectCorner = (
    (kSkUpperRight, kSkLowerRight, kSkLowerLeft, kSkUpperLeft),
    (kSkLowerLeft, kSkUpperLeft, kSkUpperRight, kSkLowerRight));
var
  NewRect: TSkRect;
  New: TSkRadii;
  I, From: TSkRRectCorner;
  XScale, YScale: Single;
  Clockwise: Boolean;

  procedure Swap(A, B: TSkRRectCorner);
  var
    Keep: TSkVector;
  begin
    Keep := New[A];
    New[A] := New[B];
    New[B] := Keep;
  end;

begin
  Dst := MakeEmpty;
  if M.IsIdentity then
  begin
    Dst := Self;
    Exit(True);
  end;
  { turned in some other way it can't be described like this }
  if not M.RectStaysRect then
    Exit(False);
  NewRect := M.MapRect(FRect);
  if not NewRect.IsFinite or NewRect.IsEmpty then
    Exit(False);
  Dst.FRect := NewRect;
  Dst.FType := FType;
  if FType = kSkRRectRect then
    Exit(True);
  if FType = kSkRRectOval then
  begin
    for I := Low(I) to High(I) do
      Dst.FRadii[I].SetXY(NewRect.Width * 0.5, NewRect.Height * 0.5);
    Exit(True);
  end;
  New := FRadii;
  XScale := M.ScaleX;
  YScale := M.ScaleY;
  if not M.IsScaleTranslate then
  begin
    { a quarter turn }
    Clockwise := M.SkewX < 0;
    if Clockwise then
    begin
      YScale := M.SkewY;
      XScale := -M.SkewX;
    end
    else
    begin
      YScale := -M.SkewY;
      XScale := M.SkewX;
    end;
    for I := Low(I) to High(I) do
    begin
      From := kFrom[Clockwise, I];
      New[I].SetXY(FRadii[From].Y, FRadii[From].X);
    end;
  end;
  { the radii grow with the rectangle }
  for I := Low(I) to High(I) do
    New[I].SetXY(New[I].X * Abs(XScale), New[I].Y * Abs(YScale));
  { mirrored, so the corners change sides }
  if XScale < 0 then
  begin
    Swap(kSkUpperRight, kSkUpperLeft);
    Swap(kSkLowerRight, kSkLowerLeft);
  end;
  if YScale < 0 then
  begin
    Swap(kSkUpperLeft, kSkLowerLeft);
    Swap(kSkUpperRight, kSkLowerRight);
  end;
  Dst.FRadii := New;
  Dst.ScaleRadii;
  Result := AreRectAndRadiiValid(Dst.FRect, Dst.FRadii);
end;

function TSkRRect.InnerBounds: TSkRect;
const
  { how much of a round corner's square a rectangle has to leave out }
  kScale: Single = (1 - 0.707106781) + 1E-5;
var
  L, T, R, B, DW, DH, Horizontal, Vertical, Inner: Single;
begin
  Result := FRect;
  if IsEmpty or IsRect then
    Exit;
  L := SkMax(FRadii[kSkUpperLeft].X, FRadii[kSkLowerLeft].X);
  T := SkMax(FRadii[kSkUpperLeft].Y, FRadii[kSkUpperRight].Y);
  R := SkMax(FRadii[kSkUpperRight].X, FRadii[kSkLowerRight].X);
  B := SkMax(FRadii[kSkLowerLeft].Y, FRadii[kSkLowerRight].Y);
  DW := L + R;
  DH := T + B;
  { the rectangle between the corners above and below, the one between those at the sides,
    and one that touches all four }
  Horizontal := (Result.Width - DW) * Result.Height;
  Vertical := (Result.Height - DH) * Result.Width;
  Inner := (Result.Width - kScale * DW) * (Result.Height - kScale * DH);
  { the largest of the three }
  if (Horizontal > Vertical) and (Horizontal > Inner) then
  begin
    Result.Left := Result.Left + L;
    Result.Right := Result.Right - R;
  end
  else if Vertical > Inner then
  begin
    Result.Top := Result.Top + T;
    Result.Bottom := Result.Bottom - B;
  end
  else if Inner > 0 then
  begin
    Result.Left := Result.Left + kScale * L;
    Result.Right := Result.Right - kScale * R;
    Result.Top := Result.Top + kScale * T;
    Result.Bottom := Result.Bottom - kScale * B;
  end
  else
    Result.SetEmpty;
end;

end.
