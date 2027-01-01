{ blink.media_values - the screen and the person at it, as media queries see
  them. After Chromium 150's
  third_party/blink/renderer/core/css/media_values.* and
  media_values_cached.*. Copyright 2014 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - One class for what is asked of the window and what is fixed; a container
    of @container descends from it.
  - The sizes of the font are those that a page begins with. Here they are
    given, and not measured. }
unit blink.media_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_length_resolver, blink.css_value_keywords, blink.media_query;

type
  TPointerKind = (kNone, kCoarse, kFine);
  TPointerKinds = set of TPointerKind;
  TColorGamut = (kSRGB, kP3, kRec2020);

  TMediaValuesData = record
    { in CSS pixels }
    ViewportWidth, ViewportHeight: Double;
    DeviceWidth, DeviceHeight: LongInt;
    DevicePixelRatio: Single;
    ColorBitsPerComponent, MonochromeBitsPerComponent: LongInt;
    SupportsHDR: Boolean;
    ColorGamut: TColorGamut;
    PrimaryPointer: TPointerKind;
    AvailablePointers: TPointerKinds;
    PrimaryHover, AnyHover, AnyWithoutHover: Boolean;
    { of transforms in three dimensions }
    ThreeDEnabled: Boolean;
    { not in quirks mode, where lengths need no unit }
    StrictMode: Boolean;
    { screen, print or another }
    MediaType: UnicodeString;
    DisplayMode, PreferredColorScheme, PreferredContrast, Scripting, Update: TCSSValueID;
    PrefersReducedMotion, PrefersReducedTransparency, ForcedColors: Boolean;
    { of the font that a page begins with }
    EmSize, ExSize, ChSize, IcSize, CapSize, LineHeight: Single;
    { a window on a screen of a computer with a mouse }
    class function Create(Width, Height: LongInt): TMediaValuesData; static;
  end;

  TMediaValues = class(TCSSLengthResolver)
  private
    FData: TMediaValuesData;
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  public
    constructor Create(const Data: TMediaValuesData);
    { of the window or the container. False if it is not known }
    function GetWidth(out Value: Double): Boolean; virtual;
    function GetHeight(out Value: Double): Boolean; virtual;
    { is it stuck, scrolled and so on as Value says? Without a value kInvalid: at all }
    function MatchesScrollState(Feature: TMediaFeature; Value: TCSSValueID): Boolean; virtual;
    property IsHorizontal: Boolean read IsHorizontalWritingMode;
    property Data: TMediaValuesData read FData;
  end;

implementation

type
  Kw = TCSSValueID;

{ --- TMediaValuesData --- }

{ What media queries can ask about, for an ordinary screen with a mouse. Callers change what is different. }
class function TMediaValuesData.Create(Width, Height: LongInt): TMediaValuesData;
begin
  Result := Default(TMediaValuesData);
  Result.ViewportWidth := Width;
  Result.ViewportHeight := Height;
  Result.DeviceWidth := Width;
  Result.DeviceHeight := Height;
  Result.DevicePixelRatio := 1;
  Result.ColorBitsPerComponent := 8;
  Result.PrimaryPointer := TPointerKind.kFine;
  Result.AvailablePointers := [TPointerKind.kFine];
  Result.PrimaryHover := True;
  Result.AnyHover := True;
  Result.ThreeDEnabled := True;
  Result.StrictMode := True;
  Result.MediaType := 'screen';
  Result.DisplayMode := Kw.kBrowser;
  Result.PreferredColorScheme := Kw.kLight;
  Result.PreferredContrast := Kw.kNoPreference;
  Result.Scripting := Kw.kNone;
  Result.Update := Kw.kFast;
  Result.EmSize := 16;
  Result.ExSize := 8;
  Result.ChSize := 8;
  Result.IcSize := 16;
  Result.CapSize := 16;
end;

{ --- TMediaValues --- }

constructor TMediaValues.Create(const Data: TMediaValuesData);
begin
  inherited Create(1);
  FData := Data;
end;

{ In media queries, 1em is the size that the user chose, and not one of the page. }
function TMediaValues.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
begin
  case Which of
    TFontUnit.kEm: Result := FData.EmSize;
    TFontUnit.kEx: Result := FData.ExSize;
    TFontUnit.kCh: Result := FData.ChSize;
    TFontUnit.kIc: Result := FData.IcSize;
    TFontUnit.kCap: Result := FData.CapSize;
  else
    Result := FData.LineHeight;
  end;
  Result := Result * Zoom;
end;

function TMediaValues.ViewportWidth(Kind: TViewportKind): Double;
begin
  Result := FData.ViewportWidth;
end;

function TMediaValues.ViewportHeight(Kind: TViewportKind): Double;
begin
  Result := FData.ViewportHeight;
end;

{ There is no container for a media query, so the window takes its place. }
function TMediaValues.ContainerWidth: Double;
begin
  Result := FData.ViewportWidth;
end;

function TMediaValues.ContainerHeight: Double;
begin
  Result := FData.ViewportHeight;
end;

function TMediaValues.IsHorizontalWritingMode: Boolean;
begin
  Result := True;
end;

function TMediaValues.GetWidth(out Value: Double): Boolean;
begin
  Value := FData.ViewportWidth;
  Result := True;
end;

function TMediaValues.GetHeight(out Value: Double): Boolean;
begin
  Value := FData.ViewportHeight;
  Result := True;
end;

{ Nothing is scrolled as far as a media query knows. }
function TMediaValues.MatchesScrollState(Feature: TMediaFeature; Value: TCSSValueID): Boolean;
begin
  Result := Value = Kw.kNone;
end;

end.
