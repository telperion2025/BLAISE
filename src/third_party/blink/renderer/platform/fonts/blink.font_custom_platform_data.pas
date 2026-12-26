{ blink.font_custom_platform_data - a font that a page brings along. After
  Chromium 150's third_party/blink/renderer/platform/fonts/
  font_custom_platform_data.*. Copyright (C) 2007 Apple Computer, Inc.,
  Copyright (c) 2007-2009 Google Inc. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/blink-apple.txt and LICENSE.

  What is different here:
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

uses ots.ots, skrifa.font_data, skrifa.variations;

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
var Request: TFontSelectionRequest; Settings: TVariationSettings; Bold, Italic: Boolean;

  procedure Add(Tag: LongWord; Value: Single);
  begin
    Insert(TVariationSetting.Create(Tag, Value), Settings, Length(Settings));
  end;

  { False if the font has no such axis, or the page says itself between what the font is to stay }
  function RangeOfAxis(const Range: TFontSelectionRange; const Name: AnsiString; out Own: TFontSelectionRange): Boolean;
  var Axis: TVariationAxis;
  begin
    Own := Range;
    if not Range.IsSetFromAuto or not Typeface.Font.Axes.Find(FontTag(Name), Axis) then Exit(False);
    Own := TFontSelectionRange.Create(TFontSelectionValue.Create(FixedToSingle(Axis.Minimum)),
      TFontSelectionValue.Create(FixedToSingle(Axis.Maximum)));
    Result := Own.IsValid;
    if not Result then Own := Range;
  end;

  procedure AddSelected;
  var Range: TFontSelectionRange;
  begin
    if RangeOfAxis(Capabilities.Weight, 'wght', Range) then
      Bold := Bold and not (Range.Maximum > kNormalWeightValue) and (Request.Weight >= kBoldThreshold);
    Add(FontTag('wght'), Range.ClampToRange(Request.Weight).ToFloat);
    RangeOfAxis(Capabilities.Width, 'wdth', Range);
    Add(FontTag('wdth'), Range.ClampToRange(Request.Width).ToFloat);
    { in a style sheet a font leans to the right with positive angles, and in a font file with negative ones }
    if RangeOfAxis(Capabilities.Slope, 'slnt', Range) then
    begin
      Italic := Italic and not (Range.Minimum < kNormalSlopeValue) and (Request.Slope >= kItalicSlopeValue);
      Add(FontTag('slnt'), Range.ClampToRange(-Request.Slope).ToFloat);
    end
    else Add(FontTag('slnt'), -Range.ClampToRange(Request.Slope).ToFloat);
  end;

  procedure AddGiven;
  var Given: TFontVariationAxis; Axis: TVariationAxis; HasOpticalSize: Boolean;
  begin
    HasOpticalSize := False;
    for Given in Description.VariationSettings do
    begin
      HasOpticalSize := HasOpticalSize or (Given.Tag = FontTag('opsz'));
      Add(Given.Tag, Given.Value);
    end;
    if HasOpticalSize then Exit;
    if Description.OpticalSizing = kAutoOpticalSizing then Add(FontTag('opsz'), Description.AdjustedSpecifiedSize)
    else if Typeface.Font.Axes.Find(FontTag('opsz'), Axis) then
      Add(FontTag('opsz'), FixedToSingle(Axis.Default_));
  end;

var Varied: scoped_refptr<TSkTypeface>;
begin
  Bold := Description.SyntheticBold and Description.SyntheticBoldAllowed;
  Italic := Description.SyntheticItalic and Description.SyntheticItalicAllowed;
  Varied := FTypeface;
  if Typeface.Font.Axes.Axes <> nil then
  begin
    Request := Description.SelectionRequest;
    Settings := nil;
    AddSelected;
    AddGiven;
    Varied := Typeface.Clone(Settings);
  end;
  Result := TFontPlatformData.Create(Varied.Get, '', Description.EffectiveFontSize,
    Bold and not Typeface.IsBold, Italic and not Typeface.IsItalic,
    Description.TextRendering, Description.ResolveFontFeatures, Description.Orientation);
end;

end.
