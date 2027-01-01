{ blink.style_image - a picture named in a style sheet: how large it is, and the picture itself. After Chromium 150's
  third_party/blink/renderer/core/style/style_image.h, style_fetched_image.cc and style_generated_image.cc.
  Copyright (C) 1999 Lars Knoll and others, 2003, 2005, 2006, 2007, 2008 Apple Inc., The Chromium Authors; Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - It is looked up from the value again for each drawing.
  - Not here yet: -webkit-cross-fade(). }
unit blink.style_image;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, blink.computed_style, blink.css_value, blink.image, blink.image_resource;

type
  TStyleImage = record
  private
    FValue: TCSSValue;
    FResource: TImageResource;
    { pixels of the picture to one of CSS }
    FScale: Double;
  public
    class function OfResource(Resource: TImageResource): TStyleImage; static;
    { nil or none: there is none }
    class function Create(Value: TCSSValue; Images: TImageLoader): TStyleImage; static;
    function IsNone: Boolean; inline;
    { False: it could not be loaded }
    function CanRender: Boolean;
    function HasIntrinsicSize: Boolean;
    function NaturalSizing(Zoom: Single): TNaturalSizing;
    function ImageSize(Zoom: Single; const DefaultSize: TSizeF): TSizeF;
    function IsKnownToBeOpaque: Boolean;
    { nil if there is nothing to draw }
    function GetImage(Style: TComputedStyle; const Size: TSizeF): IImage;
  end;

implementation

uses
  blink.css_gradient_image, blink.css_image_values, blink.css_value_keywords;

{ A picture in a property such as background-image: a file, a gradient, or none. }
class function TStyleImage.Create(Value: TCSSValue; Images: TImageLoader): TStyleImage;
begin
  Result.FValue := Value;
  Result.FResource := nil;
  Result.FScale := 1;
  if (Value is TCSSIdentifierValue) or (Value is TCSSWideKeywordValue) or (Value = nil) then
    Result.FValue := nil
  else if not (Value is TCSSImageGeneratorValue) then
    Result.FResource := Images.ImageOf(Value, Result.FScale);
end;

{ For the picture of an <img> or the like. }
class function TStyleImage.OfResource(Resource: TImageResource): TStyleImage;
begin
  Result.FValue := nil;
  Result.FResource := Resource;
  Result.FScale := 1;
end;

function TStyleImage.IsNone: Boolean;
begin
  Result := (FValue = nil) and (FResource = nil);
end;

{ Is there anything that could be drawn yet? }
function TStyleImage.CanRender: Boolean;
begin
  if FValue is TCSSImageGeneratorValue then
    Result := FValue is TCSSGradientValue
  else
    Result := (FResource <> nil) and not FResource.IsBroken and not FResource.IsMissing;
end;

function TStyleImage.HasIntrinsicSize: Boolean;
begin
  Result := (FResource <> nil) and (FResource.Sizing.HasWidth or FResource.Sizing.HasHeight or
    (FResource.Sizing.RatioWidth > 0));
end;

function Zoomed(const Size, Factor: Single): Single;
begin
  Result := Size * Factor;
  { it does not vanish }
  if (Factor <> 1) and (Size > 0) and (Result < 1) then
    Result := 1;
end;

{ The size of the picture itself. FScale says how many pixels of it go into one of CSS, as in 2x. }
function TStyleImage.NaturalSizing(Zoom: Single): TNaturalSizing;
var
  Factor: Single;
begin
  if FResource = nil then
    Exit(Default(TNaturalSizing));
  Result := FResource.Sizing;
  Factor := Zoom / FScale;
  Result.Width := Zoomed(Result.Width, Factor);
  Result.Height := Zoomed(Result.Height, Factor);
end;

{ Fills in what the picture itself does not say, after the rules in CSS Images. DefaultSize is the room that there is. }
function TStyleImage.ImageSize(Zoom: Single; const DefaultSize: TSizeF): TSizeF;
var
  Sizing: TNaturalSizing;
  Width, Height: Single;
begin
  if FResource = nil then
    Exit(DefaultSize);
  Sizing := NaturalSizing(Zoom);
  Width := DefaultSize.Width;
  Height := DefaultSize.Height;
  if Sizing.HasWidth then
    Width := Sizing.Width;
  if Sizing.HasHeight then
    Height := Sizing.Height;
  if (Sizing.RatioWidth > 0) and (Sizing.RatioHeight > 0) and not (Sizing.HasWidth and Sizing.HasHeight) then
    if Sizing.HasWidth then
      Height := Width * Sizing.RatioHeight / Sizing.RatioWidth
    else if Sizing.HasHeight then
      Width := Height * Sizing.RatioWidth / Sizing.RatioHeight
    else if Width * Sizing.RatioHeight <= Height * Sizing.RatioWidth then
      Height := Width * Sizing.RatioHeight / Sizing.RatioWidth
    else
      Width := Height * Sizing.RatioWidth / Sizing.RatioHeight;
  Result := TSizeF.Create(Width, Height);
end;

function TStyleImage.IsKnownToBeOpaque: Boolean;
begin
  { colours that are made have no size of their own, and so they do not count here }
  Result := False;
end;

{ What is drawn in the end. A gradient is made for the size. }
function TStyleImage.GetImage(Style: TComputedStyle; const Size: TSizeF): IImage;
begin
  Result := nil;
  if FResource <> nil then
    Result := FResource.GetImage(Size, Style.EffectiveZoom)
  else if (FValue is TCSSGradientValue) and not Size.IsEmpty then
    Result := TGradientImage.Create(CreateCSSGradient(TCSSGradientValue(FValue), Size, Style.CurrentColor,
      Style.EffectiveZoom), Size);
end;

end.
