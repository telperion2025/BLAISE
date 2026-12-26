{ blink.font_custom_platform_data - a font that a page brings along. After
  Chromium 150's third_party/blink/renderer/platform/fonts/
  font_custom_platform_data.*. Copyright (C) 2007 Apple Computer, Inc.,
  Copyright (c) 2007-2009 Google Inc. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/blink-apple.txt and LICENSE.

  What is different here:
  - A variable font stays as it is without settings.
  - There are no palettes. }
unit blink.font_custom_platform_data;

{$mode delphi}{$H+}

interface

uses SysUtils, base.memory.scoped_refptr, blink.heap, blink.font_description, blink.font_selection_types,
  blink.simple_font_data, skia.typeface;

type
  TFontCustomPlatformData = class(TGarbageCollected)
  private
    FTypeface: scoped_refptr<TSkTypeface>;
    function GetTypeface: TSkTypeface;
  public
    { of the bytes of a file, which may be packed as WOFF. Nil if it is no font }
    class function FromBytes(const Data: TBytes): TFontCustomPlatformData; static;
    constructor Create(ATypeface: TSkTypeface);
    function GetFontPlatformData(const Description: TFontDescription;
      const Capabilities: TFontSelectionCapabilities): TFontPlatformData;
    property Typeface: TSkTypeface read GetTypeface;
  end;

implementation

uses ots.ots;

class function TFontCustomPlatformData.FromBytes(const Data: TBytes): TFontCustomPlatformData;
var Font: TBytes; Face: scoped_refptr<TSkTypeface>;
begin
  Result := nil;
  if not ProcessFont(Data, Font) then Exit;
  Face.Assign(TSkTypeface.Create(Font));
  if Face.Get.IsValid then Result := TFontCustomPlatformData.Create(Face.Get);
end;

constructor TFontCustomPlatformData.Create(ATypeface: TSkTypeface);
begin
  FTypeface.Assign(ATypeface);
end;

function TFontCustomPlatformData.GetTypeface: TSkTypeface;
begin
  Result := FTypeface.Get;
end;

function TFontCustomPlatformData.GetFontPlatformData(const Description: TFontDescription;
  const Capabilities: TFontSelectionCapabilities): TFontPlatformData;
begin
  Result := TFontPlatformData.Create(Typeface, '', Description.EffectiveFontSize,
    Description.SyntheticBold and Description.SyntheticBoldAllowed and not Typeface.IsBold,
    Description.SyntheticItalic and Description.SyntheticItalicAllowed and not Typeface.IsItalic,
    Description.TextRendering, Description.ResolveFontFeatures, Description.Orientation);
end;

end.
