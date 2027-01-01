{ gfx.color_utils - how well two colours can be told apart. After Chromium 150's ui/gfx/color_utils.h and .cc.
  Copyright 2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  What is different here: only what controls need to draw a colour that the page wants for them. }
unit gfx.color_utils;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses skia.color;

const
  { with less a shape is hard to see }
  kMinimumVisibleContrastRatio: Single = 3;

{ from 1 to 21 }
function GetContrastRatio(A, B: TSkColor): Single;
{ what one sees of Foreground over Background }
function GetResultingPaintColor(Foreground, Background: TSkColor): TSkColor;

implementation

uses Math, libm.singles;

{ from the number in a file to the light it stands for: a line near black, else nearly a square }
function Linearize(Component: Single): Single;
begin
  if Component <= Single(0.04045) then
    Result := Component / Single(12.92)
  else
    Result := PowF((Component + Single(0.055)) / Single(1.055), Single(2.4));
end;

{ how bright it is to the eye, for which green counts most and blue least }
function RelativeLuminance(Color: TSkColor): Single;
var
  C: TSkColor4f;
begin
  C := TSkColor4f.FromSkColor(Color);
  Result := Single(0.2126) * Linearize(C.R) + Single(0.7152) * Linearize(C.G) + Single(0.0722) * Linearize(C.B);
end;

function GetContrastRatio(A, B: TSkColor): Single;
var
  LuminanceA, LuminanceB: Single;
begin
  { a little light that every screen has of its own; black would divide by 0 without it }
  LuminanceA := RelativeLuminance(A) + Single(0.05);
  LuminanceB := RelativeLuminance(B) + Single(0.05);
  { the brighter one by the darker one, whichever that is }
  if LuminanceA > LuminanceB then
    Result := LuminanceA / LuminanceB
  else
    Result := LuminanceB / LuminanceA;
end;

{ mixes the two: Alpha is how much there is of Foreground }
function AlphaBlend(Foreground, Background: TSkColor; Alpha: Single): TSkColor;
var
  FrontAlpha, BackAlpha, Whole, FrontWeight, BackWeight: Single;

  { from a half on it goes up }
  function Channel(Shift: LongInt): LongWord;
  begin
    Result := LongWord(Floor(Single(Foreground shr Shift and 255) * FrontWeight
      + Single(Background shr Shift and 255) * BackWeight + Single(0.5))) shl Shift;
  end;

begin
  if Alpha = 0 then
    Exit(Background);
  if Alpha = 1 then
    Exit(Foreground);
  { their own opacities count too, so that nothing is mixed from what cannot be seen }
  FrontAlpha := Foreground shr 24;
  BackAlpha := Background shr 24;
  Whole := FrontAlpha * Alpha + BackAlpha * (Single(1) - Alpha);
  if Whole = 0 then
    Exit(0);
  FrontWeight := FrontAlpha * Alpha / Whole;
  BackWeight := BackAlpha * (Single(1) - Alpha) / Whole;
  { the opacity goes on top, behind it red, green and blue }
  Result := LongWord(Floor(Whole + Single(0.5))) shl 24 or Channel(16) or Channel(8) or Channel(0);
end;

function GetResultingPaintColor(Foreground, Background: TSkColor): TSkColor;
begin
  { Foreground solid, with its opacity as the share }
  Result := AlphaBlend(Foreground or $FF000000, Background, Single(Foreground shr 24) / 255);
end;

end.
