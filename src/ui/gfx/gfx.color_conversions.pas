{ gfx.color_conversions - colours from one way of writing them to another. After
  Chromium 150's ui/gfx/color_conversions.h and .cc. Copyright 2022 The Chromium
  Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.

  What is different here:
  - A std::tuple of three floats is a TSkVector3.
  - OklabToXYZD50 has no gamut mapping, which Blink leaves off, and
    SRGBLinearToSkColor4f is not here. }
unit gfx.color_conversions;

{$mode delphi}{$H+}{$Q-}{$R-}{$excessprecision off}

interface

uses skia.skcms;

function LabToXYZD50(L, A, B: Single): TSkVector3;
function XYZD50ToLab(X, Y, Z: Single): TSkVector3;
function OklabToXYZD50(L, A, B: Single): TSkVector3;
function XYZD50ToOklab(X, Y, Z: Single): TSkVector3;
{ for Oklab too }
function LchToLab(L, C, H: Single): TSkVector3;
function LabToLch(L, A, B: Single): TSkVector3;
{ with the channels from 0 to 255 }
function SRGBToSRGBLegacy(R, G, B: Single): TSkVector3;
function SRGBLegacyToSRGB(R, G, B: Single): TSkVector3;
function XYZD50ToSRGB(X, Y, Z: Single): TSkVector3;
function SRGBToXYZD50(R, G, B: Single): TSkVector3;
{ the hue in degrees, and the others from 0 to 1 }
function HSLToSRGB(H, S, L: Single): TSkVector3;
function SRGBToHSL(R, G, B: Single): TSkVector3;
function HWBToSRGB(H, W, B: Single): TSkVector3;
function SRGBToHWB(R, G, B: Single): TSkVector3;

implementation

uses Math, blink.math_functions;

const
  kD50_X: Single = 0.9642;
  kD50_Y: Single = 1;
  kD50_Z: Single = 0.8251;
  kPi: Single = Pi;
  kOneThird: Single = 1 / 3;

  kXYZD65ToLMS: TSkMatrix3x3 = (Vals: (
    (0.8190224432164319, 0.3619062562801221, -0.12887378261216414),
    (0.0329836671980271, 0.9292868468965546, 0.03614466816999844),
    (0.048177199566046255, 0.26423952494422764, 0.6335478258136937)));
  kOklabToLMS: TSkMatrix3x3 = (Vals: (
    (0.99999999845051981432, 0.39633779217376785678, 0.21580375806075880339),
    (1.0000000088817607767, -0.1055613423236563494, -0.063854174771705903402),
    (1.0000000546724109177, -0.089484182094965759684, -1.2914855378640917399)));

function XYZD65ToXYZD50Matrix: TSkMatrix3x3;
begin
  Result := AdaptToXYZD50(0.3127, 0.3290);
end;

{ also for what is less than 0 }
function CubeRoot(X: Single): Single;
begin
  if X < 0 then Result := -StdPow(-X, kOneThird) else Result := StdPow(X, kOneThird);
end;

function LabToXYZD50(L, A, B: Single): TSkVector3;

  function Curve(T: Single): Single;
  begin
    if T <= Single(24 / 116) then Result := Single(108 / 841) * (T - Single(16 / 116))
    else Result := T * T * T;
  end;

var X, Y, Z: Single;
begin
  Y := (L + Single(16)) / Single(116);
  X := Y + A / Single(500);
  Z := Y - B / Single(200);
  Result := TSkVector3.Create(Curve(X) * kD50_X, Curve(Y) * kD50_Y, Curve(Z) * kD50_Z);
end;

function XYZD50ToLab(X, Y, Z: Single): TSkVector3;

  function Curve(T: Single): Single;
  begin
    if T <= Single(24 / 116) * Single(24 / 116) * Single(24 / 116) then
      Result := Single(841 / 108) * T + Single(16 / 116)
    else Result := StdPow(T, kOneThird);
  end;

begin
  X := Curve(X / kD50_X);
  Y := Curve(Y / kD50_Y);
  Z := Curve(Z / kD50_Z);
  Result := TSkVector3.Create(Single(116) * Y - Single(16), Single(500) * (X - Y), Single(200) * (Y - Z));
end;

function OklabToXYZD50(L, A, B: Single): TSkVector3;
var I: LongInt; V: TSkVector3;
begin
  V := ApplyMatrix(kOklabToLMS, TSkVector3.Create(L, A, B));
  for I := 0 to 2 do V.Vals[I] := V.Vals[I] * V.Vals[I] * V.Vals[I];
  Result := ApplyMatrix(XYZD65ToXYZD50Matrix, ApplyInverseMatrix(kXYZD65ToLMS, V));
end;

function XYZD50ToOklab(X, Y, Z: Single): TSkVector3;
var I: LongInt; V: TSkVector3;
begin
  V := ApplyMatrix(kXYZD65ToLMS, ApplyInverseMatrix(XYZD65ToXYZD50Matrix, TSkVector3.Create(X, Y, Z)));
  for I := 0 to 2 do V.Vals[I] := CubeRoot(V.Vals[I]);
  Result := ApplyInverseMatrix(kOklabToLMS, V);
end;

function LchToLab(L, C, H: Single): TSkVector3;
var Angle, Sine, Cosine: Single;
begin
  Angle := H * kPi / Single(180);
  Cosine := Cos(Double(Angle));
  Sine := Sin(Double(Angle));
  Result := TSkVector3.Create(L, C * Cosine, C * Sine);
end;

function LabToLch(L, A, B: Single): TSkVector3;
var Chroma, Angle: Single;
begin
  Chroma := Sqrt(Double(Single(A * A + B * B)));
  Angle := ArcTan2(Double(B), Double(A));
  Result := TSkVector3.Create(L, Chroma, Angle * Single(180) / kPi);
end;

function SRGBToSRGBLegacy(R, G, B: Single): TSkVector3;
begin
  Result := TSkVector3.Create(Double(R) * 255, Double(G) * 255, Double(B) * 255);
end;

function SRGBLegacyToSRGB(R, G, B: Single): TSkVector3;
begin
  Result := TSkVector3.Create(Double(R) / 255, Double(G) / 255, Double(B) / 255);
end;

function XYZD50ToSRGB(X, Y, Z: Single): TSkVector3;
begin
  Result := ApplyInverseTransfer(kSkTransferSRGB, ApplyInverseMatrix(kSkGamutSRGB, TSkVector3.Create(X, Y, Z)));
end;

function SRGBToXYZD50(R, G, B: Single): TSkVector3;
begin
  Result := ApplyMatrix(kSkGamutSRGB, ApplyTransfer(kSkTransferSRGB, TSkVector3.Create(R, G, B)));
end;

function HSLToSRGB(H, S, L: Single): TSkVector3;

  function Channel(N: Single): Single;
  var K, A: Single;
  begin
    K := Fmod(N + H / Single(30), 12);
    A := S * StdMin(L, Single(Single(1) - L));
    Result := L - A * StdMax(Single(-1), StdMin(StdMin(Single(K - Single(3)), Single(Single(9) - K)), Single(1)));
  end;

begin
  if S = 0 then Exit(TSkVector3.Create(L, L, L));
  Result := TSkVector3.Create(Channel(0), Channel(8), Channel(4));
end;

function SRGBToHue(R, G, B, Highest, Difference: Single): Single;
begin
  if Difference = 0 then Exit(0);
  if Highest = R then
  begin
    Result := (G - B) / Difference;
    if G < B then Result := Result + Single(6);
  end
  else if Highest = G then Result := (B - R) / Difference + Single(2)
  else Result := (R - G) / Difference + Single(4);
  Result := Result * Single(60);
end;

function SRGBToHSL(R, G, B: Single): TSkVector3;
var Lowest, Highest, Hue, Saturation, Lightness, Difference: Single;
begin
  Lowest := StdMin(StdMin(R, G), B);
  Highest := StdMax(StdMax(R, G), B);
  { std::midpoint }
  Lightness := (Lowest + Highest) / Single(2);
  Difference := Highest - Lowest;
  Hue := SRGBToHue(R, G, B, Highest, Difference);
  if (Difference = 0) or (Lightness = 0) or (Lightness = 1) then Saturation := 0
  else Saturation := (Highest - Lightness) / StdMin(Lightness, Single(Single(1) - Lightness));
  if Saturation < 0 then
  begin
    Hue := Hue + Single(180);
    Saturation := Abs(Saturation);
  end;
  if Hue >= 360 then Hue := Hue - Single(360);
  Result := TSkVector3.Create(Hue, Saturation, Lightness);
end;

function HWBToSRGB(H, W, B: Single): TSkVector3;
var Gray: Single; I: LongInt;
begin
  if W + B >= 1 then
  begin
    Gray := W / (W + B);
    Exit(TSkVector3.Create(Gray, Gray, Gray));
  end;
  Result := HSLToSRGB(H, 1, 0.5);
  for I := 0 to 2 do Result.Vals[I] := Result.Vals[I] + (W - (W + B) * Result.Vals[I]);
end;

function SRGBToHWB(R, G, B: Single): TSkVector3;
var Lowest, Highest, Hue: Single;
begin
  Lowest := StdMin(StdMin(R, G), B);
  Highest := StdMax(StdMax(R, G), B);
  Hue := SRGBToHue(R, G, B, Highest, Highest - Lowest);
  if Hue >= 360 then Hue := Hue - Single(360);
  Result := TSkVector3.Create(Hue, Lowest, Single(1) - Highest);
end;

end.
