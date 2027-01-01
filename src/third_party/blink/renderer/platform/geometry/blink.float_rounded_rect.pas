{ blink.float_rounded_rect - a rectangle with rounded corners. After Chromium 150's
  third_party/blink/renderer/platform/geometry/float_rounded_rect.h, float_rounded_rect.cc and infinite_int_rect.h.
  Copyright 2013 Google Inc. and 2015-2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - Corners are always round: corner-shape (contoured_rect.h) is not here yet. }
unit blink.float_rounded_rect;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, skia.rect, skia.rrect;

type
  { each corner is a quarter of an ellipse, so it has a width and a height }
  TCornerRadii = record
    TopLeft, TopRight, BottomLeft, BottomRight: TSizeF;
    { without a value given, all corners are square }
    class operator Initialize(var R: TCornerRadii);
    class function Create(const ATopLeft, ATopRight, ABottomLeft, ABottomRight: TSizeF): TCornerRadii; static;
    class function Uniform(RadiusX, RadiusY: Single): TCornerRadii; static;
    { is there any that is not square? }
    function IsZero: Boolean;
    procedure SetMinimumRadius(Minimum: Single);
    procedure Scale(Factor: Single);
    class operator Equal(const A, B: TCornerRadii): Boolean;
  end;

  TFloatRoundedRect = record
    Rect: TRectF;
    Radii: TCornerRadii;
    class function Create(const ARect: TRectF): TFloatRoundedRect; overload; static;
    class function Create(const ARect: TRect): TFloatRoundedRect; overload; static;
    class function Create(const ARect: TRectF; const ARadii: TCornerRadii): TFloatRoundedRect; overload; static;
    class function Create(const R: TSkRRect): TFloatRoundedRect; overload; static;
    class function Infinite: TFloatRoundedRect; static;
    function IsRounded: Boolean; inline;
    function IsEmpty: Boolean; inline;
    function IsInfinite: Boolean;
    procedure Move(const By: TVector2dF);
    { the corners get rounder by as much. A square one stays one }
    procedure Outset(const By: TOutsetsF); overload;
    procedure Outset(By: Single); overload;
    procedure Inset(const By: TInsetsF); overload;
    procedure Inset(By: Single); overload;
    { as the spread of a shadow: corners that are only a little round stay so }
    procedure OutsetWithCornerCorrection(const By: TOutsetsF);
    { do the corners fit into it? }
    function IsRenderable: Boolean;
    procedure ConstrainRadii;
    function ToSkRRect: TSkRRect;
    class operator Equal(const A, B: TFloatRoundedRect): Boolean;
  end;

{ large enough for all that is drawn, so clipping to it does nothing }
function InfiniteIntRect: TRect;
{ Skia has its own rectangles, with four sides instead of a size }
function ToSkRect(const R: TRectF): TSkRect; overload; inline;
function ToSkRect(const R: TRect): TSkRect; overload; inline;
function ToRectF(const R: TSkRect): TRectF; inline;

implementation

uses
  Math, blink.layout_unit;

function InfiniteIntRect: TRect;
begin
  { not the largest numbers that there are, so that sums of them do not overflow }
  Result := TRect.Create(TLayoutUnit.kIntMin div 4, TLayoutUnit.kIntMin div 4, TLayoutUnit.kIntMax div 2,
    TLayoutUnit.kIntMax div 2);
end;

function ToSkRect(const R: TRectF): TSkRect;
begin
  Result := TSkRect.MakeLTRB(R.X, R.Y, R.Right, R.Bottom);
end;

function ToSkRect(const R: TRect): TSkRect;
begin
  Result := TSkRect.MakeLTRB(R.X, R.Y, R.Right, R.Bottom);
end;

function ToRectF(const R: TSkRect): TRectF;
begin
  Result := TRectF.Create(R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top);
end;

{ --- the corners --- }

class operator TCornerRadii.Initialize(var R: TCornerRadii);
begin
  FillChar(R, SizeOf(R), 0);
end;

class function TCornerRadii.Create(const ATopLeft, ATopRight, ABottomLeft, ABottomRight: TSizeF): TCornerRadii;
begin
  Result.TopLeft := ATopLeft;
  Result.TopRight := ATopRight;
  Result.BottomLeft := ABottomLeft;
  Result.BottomRight := ABottomRight;
end;

class function TCornerRadii.Uniform(RadiusX, RadiusY: Single): TCornerRadii;
var
  S: TSizeF;
begin
  S := TSizeF.Create(RadiusX, RadiusY);
  Result := Create(S, S, S, S);
end;

function TCornerRadii.IsZero: Boolean;
begin
  Result := TopLeft.IsZero and TopRight.IsZero and BottomLeft.IsZero and BottomRight.IsZero;
end;

procedure TCornerRadii.SetMinimumRadius(Minimum: Single);

  procedure Apply(var S: TSizeF);
  begin
    S := TSizeF.Create(Max(Minimum, S.Width), Max(Minimum, S.Height));
  end;

begin
  Apply(TopLeft);
  Apply(TopRight);
  Apply(BottomLeft);
  Apply(BottomRight);
end;

procedure TCornerRadii.Scale(Factor: Single);

  { one that has lost its width or its height is square }
  procedure Apply(var S: TSizeF);
  begin
    S.Scale(Factor, Factor);
    if (S.Width = 0) or (S.Height = 0) then
      S := TSizeF.Create(0, 0);
  end;

begin
  if Factor = 1 then
    Exit;
  Apply(TopLeft);
  Apply(TopRight);
  Apply(BottomLeft);
  Apply(BottomRight);
end;

class operator TCornerRadii.Equal(const A, B: TCornerRadii): Boolean;
begin
  Result := (A.TopLeft = B.TopLeft) and (A.TopRight = B.TopRight) and (A.BottomLeft = B.BottomLeft) and
    (A.BottomRight = B.BottomRight);
end;

{ --- the rectangle --- }

class function TFloatRoundedRect.Create(const ARect: TRectF): TFloatRoundedRect;
begin
  Result.Rect := ARect;
  Result.Radii := TCornerRadii.Uniform(0, 0);
end;

class function TFloatRoundedRect.Create(const ARect: TRect): TFloatRoundedRect;
begin
  Result := Create(TRectF.Create(ARect));
end;

class function TFloatRoundedRect.Create(const ARect: TRectF; const ARadii: TCornerRadii): TFloatRoundedRect;
begin
  Result.Rect := ARect;
  Result.Radii := ARadii;
end;

class function TFloatRoundedRect.Create(const R: TSkRRect): TFloatRoundedRect;

  function Radius(Corner: TSkRRectCorner): TSizeF;
  begin
    Result := TSizeF.Create(R.Radii[Corner].X, R.Radii[Corner].Y);
  end;

begin
  Result := Create(ToRectF(R.Rect), TCornerRadii.Create(Radius(kSkUpperLeft), Radius(kSkUpperRight),
    Radius(kSkLowerLeft), Radius(kSkLowerRight)));
end;

class function TFloatRoundedRect.Infinite: TFloatRoundedRect;
begin
  Result := Create(InfiniteIntRect);
end;

{ its shape differs from that of a plain rectangle }
function TFloatRoundedRect.IsRounded: Boolean;
begin
  Result := not Radii.IsZero;
end;

function TFloatRoundedRect.IsEmpty: Boolean;
begin
  Result := Rect.IsEmpty;
end;

function TFloatRoundedRect.IsInfinite: Boolean;
begin
  Result := Rect = TRectF.Create(InfiniteIntRect);
end;

procedure TFloatRoundedRect.Move(const By: TVector2dF);
begin
  Rect.Offset(By);
end;

procedure TFloatRoundedRect.Outset(const By: TOutsetsF);

  procedure Apply(var S: TSizeF; X, Y: Single);
  begin
    { 0 stays 0 }
    if S.Width > 0 then
      S.Width := S.Width + X;
    if S.Height > 0 then
      S.Height := S.Height + Y;
  end;

begin
  Rect.Outset(By);
  Apply(Radii.TopLeft, By.Left, By.Top);
  Apply(Radii.TopRight, By.Right, By.Top);
  Apply(Radii.BottomLeft, By.Left, By.Bottom);
  Apply(Radii.BottomRight, By.Right, By.Bottom);
end;

procedure TFloatRoundedRect.Outset(By: Single);
begin
  Outset(TOutsetsF.Create(By));
end;

procedure TFloatRoundedRect.Inset(const By: TInsetsF);
begin
  { the same as Outset, with the sign turned around }
  Outset(-By);
end;

procedure TFloatRoundedRect.Inset(By: Single);
begin
  Outset(-By);
end;

procedure TFloatRoundedRect.OutsetWithCornerCorrection(const By: TOutsetsF);
var
  Size: TSizeF;

  { the radius grows less than the rectangle if it was small, so that sharp corners do not suddenly look round. The
    formula is that of css-backgrounds }
  function Adjusted(Radius, Amount, Coverage: Single): Single;
  var
    Rest, Cover: Double;
  begin
    { round enough: it grows by all of it }
    if (Radius > Amount) or (Coverage > 1) then
      Exit(Radius + Amount);
    Rest := Single(1 - Single(Radius / Amount));
    Cover := Coverage;
    Result := Radius + Amount * (1 - Rest * Rest * Rest * (1 - Cover * Cover * Cover));
  end;

  procedure Apply(var S: TSizeF; X, Y: Single);
  var
    Coverage: Single;
  begin
    if S.IsZero or ((X = 0) and (Y = 0)) then
      Exit;
    { how much of the sides this corner takes }
    Coverage := 2 * Min(Single(S.Width / Size.Width), Single(S.Height / Size.Height));
    S.Width := Adjusted(S.Width, X, Coverage);
    S.Height := Adjusted(S.Height, Y, Coverage);
  end;

  { of something that is empty }
  procedure ApplyToEmpty(var S: TSizeF; X, Y: Single);
  var
    FactorX, FactorY: Single;
    Rest: Double;
  begin
    if S.IsZero or ((X = 0) and (Y = 0)) then
      Exit;
    FactorX := 1;
    FactorY := 1;
    if S.Width < Abs(X) then
    begin
      Rest := Single(Single(S.Width / Abs(X)) - 1);
      FactorX := 1 + Rest * Rest * Rest;
    end;
    { so that round corners stay round, and no ellipses }
    if (S.Height = S.Width) and (X = Y) then
      FactorY := FactorX
    else if S.Height < Abs(Y) then
    begin
      Rest := Single(Single(S.Height / Abs(Y)) - 1);
      FactorY := 1 + Rest * Rest * Rest;
    end;
    { it may also shrink, but not below 0 }
    S.Width := Max(Single(S.Width + Single(FactorX * X)), 0);
    S.Height := Max(Single(S.Height + Single(FactorY * Y)), 0);
  end;

begin
  if By.IsEmpty then
    Exit;
  { the size before it grows is what counts }
  Size := Rect.Size;
  Rect.Outset(By);
  if Size.IsEmpty then
  begin
    ApplyToEmpty(Radii.TopLeft, By.Left, By.Top);
    ApplyToEmpty(Radii.TopRight, By.Right, By.Top);
    ApplyToEmpty(Radii.BottomLeft, By.Left, By.Bottom);
    ApplyToEmpty(Radii.BottomRight, By.Right, By.Bottom);
  end
  else
  begin
    Apply(Radii.TopLeft, By.Left, By.Top);
    Apply(Radii.TopRight, By.Right, By.Top);
    Apply(Radii.BottomLeft, By.Left, By.Bottom);
    Apply(Radii.BottomRight, By.Right, By.Bottom);
  end;
end;

{ two corners on one side may take all of it, but no more. A little is allowed for rounding }
function TFloatRoundedRect.IsRenderable: Boolean;
const
  kTolerance: Single = 1.0001;
begin
  Result := (Single(Radii.TopLeft.Width + Radii.TopRight.Width) <= Single(Rect.Width * kTolerance)) and
    (Single(Radii.BottomLeft.Width + Radii.BottomRight.Width) <= Single(Rect.Width * kTolerance)) and
    (Single(Radii.TopLeft.Height + Radii.BottomLeft.Height) <= Single(Rect.Height * kTolerance)) and
    (Single(Radii.TopRight.Height + Radii.BottomRight.Height) <= Single(Rect.Height * kTolerance));
end;

{ if two of them overlap, all four shrink by the same factor, as CSS wants }
procedure TFloatRoundedRect.ConstrainRadii;
var
  Factor, Sum: Single;
begin
  Factor := 1;
  Sum := Max(Single(Radii.TopLeft.Width + Radii.TopRight.Width),
    Single(Radii.BottomLeft.Width + Radii.BottomRight.Width));
  if Sum > Rect.Width then
    Factor := Min(Single(Rect.Width / Sum), Factor);
  Sum := Max(Single(Radii.TopLeft.Height + Radii.BottomLeft.Height),
    Single(Radii.TopRight.Height + Radii.BottomRight.Height));
  if Sum > Rect.Height then
    Factor := Min(Single(Rect.Height / Sum), Factor);
  Radii.Scale(Factor);
end;

{ Skia wants the corners in the order of the clock }
function TFloatRoundedRect.ToSkRRect: TSkRRect;
var
  R: TSkRadii;
begin
  if not IsRounded then
    Exit(TSkRRect.MakeRect(ToSkRect(Rect)));
  R[kSkUpperLeft].X := Radii.TopLeft.Width;
  R[kSkUpperLeft].Y := Radii.TopLeft.Height;
  R[kSkUpperRight].X := Radii.TopRight.Width;
  R[kSkUpperRight].Y := Radii.TopRight.Height;
  R[kSkLowerRight].X := Radii.BottomRight.Width;
  R[kSkLowerRight].Y := Radii.BottomRight.Height;
  R[kSkLowerLeft].X := Radii.BottomLeft.Width;
  R[kSkLowerLeft].Y := Radii.BottomLeft.Height;
  Result := TSkRRect.MakeRectRadii(ToSkRect(Rect), R);
end;

class operator TFloatRoundedRect.Equal(const A, B: TFloatRoundedRect): Boolean;
begin
  Result := (A.Rect = B.Rect) and (A.Radii = B.Radii);
end;

end.
