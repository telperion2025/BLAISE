{ blink.shadow - the shadows of a box or of its text. After Chromium 150's
  third_party/blink/renderer/core/style/shadow_data.cc and shadow_list.cc.
  Copyright (C) 1999 Antti Koivisto; 2004 to 2008 Apple Inc.; 2006 Graham Dennis; Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - They are read from the value of the style whenever they are drawn. }
unit blink.shadow;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.color, blink.computed_style, blink.css_value, cc.paint_op_buffer;

type
  TShadow = record
    X, Y, Blur, Spread: Single;
    Color: TColor;
    IsInset: Boolean;
    { it is where the thing itself is, and no larger }
    function IsObscured: Boolean;
    { how far around the thing it can be seen }
    function Outsets: TOutsetsF;
    function Looper: TDrawLooper;
  end;
  TShadows = array of TShadow;

{ of box-shadow and text-shadow. The first one is on top }
function ShadowsOf(Value: TCSSValue; Style: TComputedStyle): TShadows;

implementation

uses
  Math, blink.css_primitive_value, blink.css_values, blink.graphics_context, blink.layout_style, blink.style_color;

{ It lies exactly behind what casts it. }
function TShadow.IsObscured: Boolean;
begin
  Result := (X = 0) and (Y = 0) and (Blur = 0) and (Spread = 0);
end;

{ How far it reaches beyond the box on each side. }
function TShadow.Outsets: TOutsetsF;
var
  Around: Single;
begin
  { a blur of Skia ends at three times sigma }
  Around := Ceil(3 * BlurRadiusToSigma(Blur)) + Spread;
  Result := TOutsetsF.TLBR(Around - Y, Around - X, Around + Y, Around + X);
end;

{ What draws the shadow of text. }
function TShadow.Looper: TDrawLooper;
begin
  Result := MakeShadowLooper(X, Y, BlurRadiusToSigma(Blur), Color);
end;

{ The shadows in a value of box-shadow or text-shadow, the topmost first. }
function ShadowsOf(Value: TCSSValue; Style: TComputedStyle): TShadows;
var
  I: LongInt;

  function Pixels(Length: TCSSPrimitiveValue): Single;
  begin
    if Length = nil then
      Result := 0
    else
      Result := ComputedLength(Length, Style.EffectiveZoom).Pixels;
  end;

  procedure Add(Shadow: TCSSShadowValue);
  var
    Count: LongInt;
  begin
    Count := Length(Result);
    SetLength(Result, Count + 1);
    Result[Count].X := Pixels(Shadow.X);
    Result[Count].Y := Pixels(Shadow.Y);
    Result[Count].Blur := Pixels(Shadow.Blur);
    Result[Count].Spread := Pixels(Shadow.Spread);
    Result[Count].IsInset := Shadow.Style <> nil;
    if Shadow.Color = nil then
      Result[Count].Color := Style.CurrentColor
    else
      Result[Count].Color := ResolveColor(Shadow.Color, Style.CurrentColor);
  end;

begin
  Result := nil;
  if Value is TCSSShadowValue then
    Add(TCSSShadowValue(Value))
  else if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      Add(TCSSShadowValue(TCSSValueList(Value)[I]));
end;

end.
