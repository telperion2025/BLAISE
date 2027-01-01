{ blink.css_gradient_image - a gradient of CSS, for a box of a certain size. After Chromium
  150's third_party/blink/renderer/core/css/css_gradient_value.cc.
  Copyright (C) 2008 Apple Inc. All rights reserved. Copyright (C) 2015 Google Inc. All
  rights reserved. Pascal version copyright (c) 2026 Andrew Christison. See
  licences/blink-apple.txt.

  What is different here: the value is a computed one, of blink.computed_value, so that
  positions are lengths, angles are degrees, and colours are known. How a gradient is written
  is in blink.css_image_values. }
unit blink.css_gradient_image;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$scopedenums on}

interface

uses gfx.geometry, blink.color, blink.gradient, blink.css_image_values;

{ Size must not be empty. For the caller to free }
function CreateCSSGradient(Value: TCSSGradientValue; const Size: TSizeF; const CurrentColor: TColor;
  Zoom: Single): TGradient;

implementation

uses
  Math, libm.singles, blink.math_functions, blink.css_value, blink.css_value_keywords, blink.css_primitive_value,
  blink.css_length_resolver, blink.style_color, blink.layout_style, skia.rect;

type
  Kw = TCSSValueID;
  TGradientType = TCSSGradientType;

  TStop = record
    Color: TColor;
    Offset: Single;
    { is the offset known? }
    Specified: Boolean;
  end;

  TMaker = class
  private
    FValue: TCSSGradientValue;
    FSize: TSizeF;
    FCurrentColor: TColor;
    FResolver: TCSSLengthResolver;
    { what the gradient is going to be }
    P0, P1: TPointF;
    R0, R1, StartAngle, EndAngle: Single;
    { the stops, and those with which it is made }
    FStops, FFinal: array of TStop;
    function Word(Value: TCSSValue): TCSSValueID;
    function PositionOf(Value: TCSSValue; Whole: Single): Single;
    function PointOf(X, Y: TCSSValue): TPointF;
    function Interpolate(const A, B: TColor; Percentage: Single): TColor;
    procedure AddFinal(Offset: Single; const Color: TColor);
    procedure ReplaceHints;
    procedure AddDeprecatedStops;
    function Normalize: Boolean;
    procedure ClampNegativeOffsets;
    procedure AdjustRadii(First, Last: Single);
    procedure AddStops(Length: Single);
    function Finish(Gradient: TGradient): TGradient;
    function MakeLinear(V: TCSSLinearGradientValue): TGradient;
    function MakeRadial(V: TCSSRadialGradientValue): TGradient;
    function MakeConic(V: TCSSConicGradientValue): TGradient;
    function MakeConstant(V: TCSSConstantGradientValue): TGradient;
  end;

  TNearer = function(A, B: Single): Boolean;

function ClampToFloat(Value: Single): Single;
begin
  if IsNan(Value) then Exit(0);
  Result := EnsureRange(Value, -MaxSingle, MaxSingle);
end;

function TMaker.Word(Value: TCSSValue): TCSSValueID;
begin
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID
  else Result := Kw.kInvalid;
end;

{ A word, percentage or length along a side that is Whole long. A number is one of the old -webkit-gradient(). }
function TMaker.PositionOf(Value: TCSSValue; Whole: Single): Single;
var P: TCSSPrimitiveValue;
begin
  case Word(Value) of
    Kw.kTop, Kw.kLeft: Exit(0);
    Kw.kBottom, Kw.kRight: Exit(Whole);
    Kw.kCenter: Exit(Single(0.5) * Whole);
  end;
  P := TCSSPrimitiveValue(Value);
  if P.IsNumber then Result := P.ComputeNumber(FResolver) * FResolver.Zoom
  else if P.IsPercentage then
    Result := Single(Single(P.ComputePercentage(FResolver)) / Single(100)) * Whole
  else if not P.IsResolvableBeforeLayout then
    Result := TCSSMathFunctionValue(P).ToCalcValue(FResolver).Evaluate(Whole)
  else Result := P.ComputeLength(FResolver);
end;

{ What is not given stays 0; the callers put in the middle where that is meant. }
function TMaker.PointOf(X, Y: TCSSValue): TPointF;
begin
  Result := TPointF.Create(0, 0);
  if X <> nil then Result.X := PositionOf(X, FSize.Width);
  if Y <> nil then Result.Y := PositionOf(Y, FSize.Height);
end;

{ The colour between two, in the space that the author chose. }
function TMaker.Interpolate(const A, B: TColor; Percentage: Single): TColor;
var Space: TColorSpace;
begin
  Space := FValue.ColorInterpolationSpace;
  if Space = TColorSpace.kNone then Space := TColorSpace.kSRGBLegacy;
  Result := TColor.InterpolateColors(Space, FValue.HueInterpolationMethod, A, B, Percentage);
end;

procedure TMaker.AddFinal(Offset: Single; const Color: TColor);
begin
  SetLength(FFinal, Length(FFinal) + 1);
  FFinal[High(FFinal)].Offset := Offset;
  FFinal[High(FFinal)].Color := Color;
end;

{ https://drafts.csswg.org/css-images-4/#color-stop-fixup }
procedure TMaker.ReplaceHints;
var
  I, J, X, Moved: LongInt; Left, Right, Offset, LeftDist, RightDist, Total, Hint, Weight: Single;
  LeftColor, RightColor: TColor; Added: array of TStop;
begin
  Moved := 0;
  for I := 1 to FValue.StopCount - 2 do
  begin
    if not FValue.Stops[I].IsHint then Continue;
    { Every hint that was replaced has moved those after it. }
    X := I + Moved;
    Left := FStops[X - 1].Offset;
    Right := FStops[X + 1].Offset;
    Offset := FStops[X].Offset;
    LeftDist := Offset - Left;
    RightDist := Right - Offset;
    Total := Right - Left;
    LeftColor := FStops[X - 1].Color;
    RightColor := FStops[X + 1].Color;
    if SkNearlyEqual(LeftDist, RightDist) then
    begin
      Delete(FStops, X, 1);
      Dec(Moved);
      Continue;
    end;
    if SkNearlyEqual(LeftDist, 0) then
    begin
      FStops[X].Color := RightColor;
      Continue;
    end;
    if SkNearlyEqual(RightDist, 0) then
    begin
      FStops[X].Color := LeftColor;
      Continue;
    end;
    { more of them on the longer side }
    Added := nil;
    SetLength(Added, 9);
    if LeftDist > RightDist then
    begin
      for J := 0 to 6 do Added[J].Offset := Left + LeftDist * Single((Single(7) + J) / Single(13));
      Added[7].Offset := Offset + RightDist * Single(Single(1) / Single(3));
      Added[8].Offset := Offset + RightDist * Single(Single(2) / Single(3));
    end
    else
    begin
      Added[0].Offset := Left + LeftDist * Single(Single(1) / Single(3));
      Added[1].Offset := Left + LeftDist * Single(Single(2) / Single(3));
      for J := 0 to 6 do Added[J + 2].Offset := Offset + RightDist * Single(Single(J) / Single(13));
    end;
    Hint := LeftDist / Total;
    for J := 0 to 8 do
    begin
      { A power that gives one half exactly at the hint. }
      Weight := PowF(Single(Added[J].Offset - Left) / Total, LogF(0.5) / LogF(Hint));
      if IsNan(Weight) or IsInfinite(Weight) then Continue;
      Added[J].Color := Interpolate(LeftColor, RightColor, Weight);
    end;
    Delete(FStops, X, 1);
    Insert(Added, FStops, X);
    Inc(Moved, 8);
  end;
end;

{ of -webkit-gradient(): from 0 to 1, in any order }
procedure TMaker.AddDeprecatedStops;
var I, J: LongInt; S: TCSSGradientColorStop; Offset: Single; Values: array of Double; Value: Double;
begin
  SetLength(Values, FValue.StopCount);
  SetLength(FFinal, FValue.StopCount);
  for I := 0 to FValue.StopCount - 1 do
  begin
    S := FValue.Stops[I];
    { 50% comes after 0.9, as if it were 50 }
    if S.Offset.IsPercentage then
    begin
      Value := S.Offset.ComputePercentage(FResolver);
      Offset := Single(Value) / Single(100);
    end
    else
    begin
      Value := S.Offset.ComputeNumber(FResolver);
      Offset := Value;
    end;
    J := I;
    while (J > 0) and (Value < Values[J - 1]) do
    begin
      Values[J] := Values[J - 1];
      FFinal[J] := FFinal[J - 1];
      Dec(J);
    end;
    Values[J] := Value;
    FFinal[J].Offset := Offset;
    FFinal[J].Color := ResolveColor(S.Color, FCurrentColor);
  end;
end;

{ makes the first 0 and the last 1. False if they are at the same place }
function TMaker.Normalize: Boolean;
var First, Span, At: Single; I: LongInt;
begin
  First := FStops[0].Offset;
  Span := Min(Max(Single(FStops[High(FStops)].Offset - First), Single(0)), MaxSingle);
  if Span < Single(1.1920929e-7) then
  begin
    At := EnsureRange(First, Single(0), Single(1));
    if not FValue.IsRepeating then AddFinal(At, FStops[0].Color);
    AddFinal(At, FStops[High(FStops)].Color);
    Exit(False);
  end;
  for I := 0 to High(FStops) do
    AddFinal(Min(Single(FStops[I].Offset - First), MaxSingle) / Span, FStops[I].Color);
  Result := True;
end;

{ a circle begins at its middle }
procedure TMaker.ClampNegativeOffsets;
var I: LongInt; Last, Current: Single;
begin
  Last := 0;
  for I := 0 to High(FStops) do
  begin
    Current := FStops[I].Offset;
    if Current >= 0 then
    begin
      if I > 0 then
        FStops[I - 1].Color := Interpolate(FStops[I - 1].Color, FStops[I].Color, -Last / Single(Current - Last));
      Break;
    end;
    FStops[I].Offset := 0;
    Last := Current;
  end;
end;

{ From and to where on the ray the colours go. }
procedure TMaker.AdjustRadii(First, Last: Single);
var A, B, Span, Shift: Single;
begin
  A := ClampToFloat(R1 * First);
  B := ClampToFloat(R1 * Last);
  if A < 0 then
  begin
    { so many times further that it is not below 0 }
    Span := B - A;
    Shift := Span * Single(Ceil64(Single(-A / Span)));
    A := A + Shift;
    B := B + Shift;
  end;
  R0 := A;
  R1 := B;
end;

{ Every stop gets an offset between 0 and 1. Where stops lie outside of it, or the gradient repeats, the gradient itself
  is made shorter or longer instead, since Skia only takes stops from 0 to 1. }
procedure TMaker.AddStops(Length: Single);
var
  I, J, Start, Count: LongInt; S: TCSSGradientColorStop; HasHints: Boolean; Pixels, Before, Delta, First, Last: Single;
  D: TPointF; Turn: Single;
begin
  if FValue.GradientType in [TGradientType.kDeprecatedLinear, TGradientType.kDeprecatedRadial] then
  begin
    AddDeprecatedStops;
    Exit;
  end;
  Count := FValue.StopCount;
  SetLength(FStops, Count);
  HasHints := False;
  for I := 0 to Count - 1 do
  begin
    S := FValue.Stops[I];
    if S.IsHint then HasHints := True
    else FStops[I].Color := ResolveColor(S.Color, FCurrentColor);
    if S.Offset <> nil then
    begin
      if S.Offset.IsPercentage then
        FStops[I].Offset := Single(S.Offset.ComputePercentage(FResolver)) / Single(100)
      else if S.Offset.IsAngle then
        FStops[I].Offset := S.Offset.ComputeDegrees(FResolver) / 360
      else
      begin
        if S.Offset.IsLength then Pixels := S.Offset.ComputeLength(FResolver)
        else Pixels := TCSSMathFunctionValue(S.Offset).ToCalcValue(FResolver).Evaluate(Length);
        if Length > 0 then FStops[I].Offset := Pixels / Length else FStops[I].Offset := 0;
      end;
      FStops[I].Specified := True;
    end
    else if I = 0 then
    begin
      FStops[I].Offset := 0;
      FStops[I].Specified := True;
    end
    else if I = Count - 1 then
    begin
      FStops[I].Offset := 1;
      FStops[I].Specified := True;
    end;
    { none may be before an earlier one }
    if FStops[I].Specified and (I > 0) then
    begin
      J := I - 1;
      while (J > 0) and not FStops[J].Specified do Dec(J);
      if FStops[I].Offset < FStops[J].Offset then FStops[I].Offset := FStops[J].Offset;
    end;
  end;

  { those without an offset are spread evenly }
  I := 1;
  while I < Count do
  begin
    if not FStops[I].Specified then
    begin
      Start := I;
      while not FStops[I].Specified do Inc(I);
      Before := FStops[Start - 1].Offset;
      Delta := Single(FStops[I].Offset - Before) / Single(I - Start + 1);
      for J := Start to I - 1 do FStops[J].Offset := Before + Single(J - Start + 1) * Delta;
    end;
    Inc(I);
  end;

  if HasHints then ReplaceHints;
  First := FStops[0].Offset;
  Last := FStops[High(FStops)].Offset;
  if not FValue.IsRepeating and (First >= 0) and (Last <= 1) then
  begin
    for I := 0 to High(FStops) do AddFinal(FStops[I].Offset, FStops[I].Color);
    Exit;
  end;
  if FValue is TCSSLinearGradientValue then
  begin
    if not Normalize then Exit;
    D := P1 - P0;
    P1 := P0 + TPointF.Create(D.X * Last, D.Y * Last);
    P0 := P0 + TPointF.Create(D.X * First, D.Y * First);
  end
  else if FValue is TCSSRadialGradientValue then
  begin
    if not FValue.IsRepeating then ClampNegativeOffsets;
    if Normalize or not FValue.IsRepeating then
      AdjustRadii(FStops[0].Offset, FStops[High(FStops)].Offset);
  end
  else if Normalize then
  begin
    Turn := EndAngle - StartAngle;
    EndAngle := ClampToFloat(StartAngle + Single(Turn * Last));
    StartAngle := ClampToFloat(StartAngle + Single(Turn * First));
  end;
end;

{ What all kinds have in common. }
function TMaker.Finish(Gradient: TGradient): TGradient;
var I: LongInt;
begin
  Result := Gradient;
  if FValue.IsRepeating then Result.SpreadMethod := TGradientSpreadMethod.kRepeat;
  Result.PremultipliedAlpha := True;
  Result.ColorSpace := FValue.ColorInterpolationSpace;
  Result.HueMethod := FValue.HueInterpolationMethod;
  for I := 0 to High(FFinal) do Result.AddColorStop(FFinal[I].Offset, FFinal[I].Color);
end;

{ With -webkit- before it 0 degrees points to the right and goes against the clock, in the standard it points up and
  goes with the clock. }
procedure EndPointsFromAngle(Angle: Single; const Size: TSizeF; IsPrefixed: Boolean; out First, Second: TPointF);
var Slope, Perpendicular, HalfWidth, HalfHeight, C, X, Y: Single; Corner: TPointF;
begin
  if IsPrefixed then Angle := Single(90) - Angle;
  Angle := Fmod(Angle, 360);
  if Angle < 0 then Angle := Angle + Single(360);
  First := TPointF.Create(0, 0);
  Second := TPointF.Create(0, 0);
  if Angle = 0 then First.Y := Size.Height
  else if Angle = 90 then Second.X := Size.Width
  else if Angle = 180 then Second.Y := Size.Height
  else if Angle = 270 then First.X := Size.Width
  else
  begin
    Slope := TanF(Single(Single(90) - Angle) * Single(Single(Pi) / Single(180)));
    Perpendicular := Single(-1) / Slope;
    HalfHeight := Size.Height / Single(2);
    HalfWidth := Size.Width / Single(2);
    if Angle < 90 then Corner := TPointF.Create(HalfWidth, HalfHeight)
    else if Angle < 180 then Corner := TPointF.Create(HalfWidth, -HalfHeight)
    else if Angle < 270 then Corner := TPointF.Create(-HalfWidth, -HalfHeight)
    else Corner := TPointF.Create(-HalfWidth, HalfHeight);
    C := Corner.Y - Single(Perpendicular * Corner.X);
    X := C / Single(Slope - Perpendicular);
    Y := Single(Perpendicular * X) + C;
    Second := TPointF.Create(HalfWidth + X, HalfHeight - Y);
    First := TPointF.Create(HalfWidth - X, HalfHeight + Y);
  end;
end;

{ From what the author wrote to two points. }
function TMaker.MakeLinear(V: TCSSLinearGradientValue): TGradient;
var IsPrefixed: Boolean; Rise, Run, Angle: Single;
begin
  IsPrefixed := V.GradientType = TGradientType.kPrefixedLinear;
  if V.Angle <> nil then
    EndPointsFromAngle(V.Angle.ComputeDegrees(FResolver), FSize, IsPrefixed, P0, P1)
  else if V.GradientType <> TGradientType.kLinear then
  begin
    { from the side that is named }
    P0 := PointOf(V.FirstX, V.FirstY);
    if (V.SecondX <> nil) or (V.SecondY <> nil) then P1 := PointOf(V.SecondX, V.SecondY)
    else
    begin
      if V.FirstX <> nil then P1.X := FSize.Width - P0.X;
      if V.FirstY <> nil then P1.Y := FSize.Height - P0.Y;
    end;
  end
  else if (V.FirstX <> nil) and (V.FirstY <> nil) then
  begin
    { to a corner: the other two have the colour of the middle }
    Rise := FSize.Width;
    Run := FSize.Height;
    if Word(V.FirstX) = Kw.kLeft then Run := -Run;
    if Word(V.FirstY) = Kw.kBottom then Rise := -Rise;
    Angle := Single(90) - Single(Atan2F(Rise, Run) * Single(Single(180) / Single(Pi)));
    EndPointsFromAngle(Angle, FSize, False, P0, P1);
  end
  else if (V.FirstX <> nil) or (V.FirstY <> nil) then
  begin
    P1 := PointOf(V.FirstX, V.FirstY);
    if V.FirstX <> nil then P0.X := FSize.Width - P1.X;
    if V.FirstY <> nil then P0.Y := FSize.Height - P1.Y;
  end
  else P1.Y := FSize.Height;
  AddStops((P1 - P0).Length);
  Result := Finish(TGradient.CreateLinear(P0, P1));
end;

{ These two are for closest and farthest. }
function IsLess(A, B: Single): Boolean;
begin
  Result := A < B;
end;

function IsMore(A, B: Single): Boolean;
begin
  Result := A > B;
end;

{ How far the nearest, or farthest, side is. For an ellipse once across and once down. }
function RadiusToSide(const Point: TPointF; const Size: TSizeF; IsCircle: Boolean; Nearer: TNearer): TSizeF;
var DX, DY, Other: Single;
begin
  DX := ClampToFloat(Abs(Point.X));
  Other := ClampToFloat(Abs(Single(Point.X - Size.Width)));
  if not Nearer(DX, Other) then DX := Other;
  DY := ClampToFloat(Abs(Point.Y));
  Other := ClampToFloat(Abs(Single(Point.Y - Size.Height)));
  if not Nearer(DY, Other) then DY := Other;
  if not IsCircle then Exit(TSizeF.Create(DX, DY));
  if not Nearer(DX, DY) then DX := DY;
  Result := TSizeF.Create(DX, DX);
end;

{ The same for the corners. }
function RadiusToCorner(const Point: TPointF; const Size: TSizeF; IsCircle: Boolean; Nearer: TNearer): TSizeF;
var
  Corners: array[0..3] of TPointF; I, Best: LongInt; Distance, New, Ratio, A: Single; D: TPointF;
  Side: TSizeF;
begin
  Corners[0] := TPointF.Create(0, 0);
  Corners[1] := TPointF.Create(Size.Width, 0);
  Corners[2] := TPointF.Create(Size.Width, Size.Height);
  Corners[3] := TPointF.Create(0, Size.Height);
  Best := 0;
  Distance := (Point - Corners[0]).Length;
  for I := 1 to 3 do
  begin
    New := (Point - Corners[I]).Length;
    if Nearer(New, Distance) then
    begin
      Best := I;
      Distance := New;
    end;
  end;
  if IsCircle then
  begin
    Distance := ClampToFloat(Distance);
    Exit(TSizeF.Create(Distance, Distance));
  end;
  { as wide for its height as the one to the sides is }
  Side := RadiusToSide(Point, Size, False, Nearer);
  Ratio := Side.AspectRatio;
  if IsNan(Ratio) or IsInfinite(Ratio) or (Ratio = 0) then Exit(TSizeF.Create(0, 0));
  D := Corners[Best] - Point;
  A := Sqrt(Single(Single(D.X * D.X) + Single(Single(Single(D.Y * D.Y) * Ratio) * Ratio)));
  Result := TSizeF.Create(ClampToFloat(A), ClampToFloat(A / Ratio));
end;

{  }
function TMaker.MakeRadial(V: TCSSRadialGradientValue): TGradient;
var Radius: TSizeF; IsCircle, IsDegenerate: Boolean; Aspect: Single;

  function RadiusOf(Value: TCSSPrimitiveValue; Whole: Single; TakesPercent: Boolean): Single;
  begin
    if Value.IsNumber then Result := Value.ComputeNumber(FResolver) * FResolver.Zoom
    else if TakesPercent and Value.IsPercentage then
      Result := Single(Whole * Single(Value.ComputePercentage(FResolver))) / Single(100)
    else if not Value.IsResolvableBeforeLayout then
      Result := TCSSMathFunctionValue(Value).ToCalcValue(FResolver).Evaluate(Whole)
    else Result := Value.ComputeLength(FResolver);
    Result := ClampToFloat(Max(Result, Single(0)));
  end;

begin
  P0 := PointOf(V.FirstX, V.FirstY);
  if V.FirstX = nil then P0.X := FSize.Width / Single(2);
  if V.FirstY = nil then P0.Y := FSize.Height / Single(2);
  P1 := PointOf(V.SecondX, V.SecondY);
  if V.SecondX = nil then P1.X := FSize.Width / Single(2);
  if V.SecondY = nil then P1.Y := FSize.Height / Single(2);
  if V.FirstRadius <> nil then R0 := RadiusOf(V.FirstRadius, 0, False);
  if V.SecondRadius <> nil then
  begin
    R1 := RadiusOf(V.SecondRadius, 0, False);
    Radius := TSizeF.Create(R1, R1);
  end
  else if V.EndHorizontalSize <> nil then
  begin
    R1 := RadiusOf(V.EndHorizontalSize, FSize.Width, True);
    Radius := TSizeF.Create(R1, R1);
    if V.EndVerticalSize <> nil then Radius.Height := RadiusOf(V.EndVerticalSize, FSize.Height, True);
  end
  else
  begin
    IsCircle := Word(V.Shape) = Kw.kCircle;
    case Word(V.SizingBehavior) of
      Kw.kContain, Kw.kClosestSide: Radius := RadiusToSide(P1, FSize, IsCircle, IsLess);
      Kw.kFarthestSide: Radius := RadiusToSide(P1, FSize, IsCircle, IsMore);
      Kw.kClosestCorner: Radius := RadiusToCorner(P1, FSize, IsCircle, IsLess);
    else
      Radius := RadiusToCorner(P1, FSize, IsCircle, IsMore);
    end;
  end;
  { Without a size only the last colour is seen. }
  IsDegenerate := (Radius.Width = 0) or (Radius.Height = 0);
  Aspect := 1;
  R1 := 0;
  if not IsDegenerate then
  begin
    R1 := Radius.Width;
    Aspect := Radius.AspectRatio;
  end;
  AddStops(R1);
  Result := Finish(TGradient.CreateRadial(P0, R0, P1, R1, Aspect));
end;

{ Around a point, like the hand of a clock. }
function TMaker.MakeConic(V: TCSSConicGradientValue): TGradient;
var Angle: Single;
begin
  Angle := 0;
  if V.FromAngle <> nil then Angle := V.FromAngle.ComputeDegrees(FResolver);
  P0 := PointOf(V.X, V.Y);
  if V.X = nil then P0.X := FSize.Width / Single(2);
  if V.Y = nil then P0.Y := FSize.Height / Single(2);
  AddStops(1);
  Result := Finish(TGradient.CreateConic(P0, Angle, StartAngle, EndAngle));
end;

{ One colour everywhere, from image(red). }
function TMaker.MakeConstant(V: TCSSConstantGradientValue): TGradient;
var Color: TColor;
begin
  Color := ResolveColor(V.Color, FCurrentColor);
  AddFinal(0, Color);
  AddFinal(1, Color);
  Result := Finish(TGradient.CreateLinear(TPointF.Create(0, 0), TPointF.Create(1, 1)));
end;

function CreateCSSGradient(Value: TCSSGradientValue; const Size: TSizeF; const CurrentColor: TColor;
  Zoom: Single): TGradient;
var M: TMaker;
begin
  M := TMaker.Create;
  M.FResolver := PixelResolver(Zoom);
  try
    M.FValue := Value;
    M.FSize := Size;
    M.FCurrentColor := CurrentColor;
    M.EndAngle := 360;
    if Value is TCSSLinearGradientValue then Result := M.MakeLinear(TCSSLinearGradientValue(Value))
    else if Value is TCSSRadialGradientValue then Result := M.MakeRadial(TCSSRadialGradientValue(Value))
    else if Value is TCSSConicGradientValue then Result := M.MakeConic(TCSSConicGradientValue(Value))
    else Result := M.MakeConstant(TCSSConstantGradientValue(Value));
  finally
    M.Free;
  end;
end;

end.
