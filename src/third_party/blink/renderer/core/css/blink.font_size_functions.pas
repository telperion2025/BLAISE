{ blink.font_size_functions - what font-size-adjust makes of the size of a font.
  After Chromium 150's third_party/blink/renderer/core/css/
  font_size_functions.*. Copyright 2014-2025 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The sizes of the words of font-size are in blink.style_resolver_state. }
unit blink.font_size_functions;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.font_description, blink.simple_font_data;

{ how large the letters are, for a size of 1. False if that is 0 }
function FontAspectValue(FontData: TSimpleFontData; Metric: TFontSizeAdjustMetric; out Value: Single): Boolean;
{ the size in which FontData looks as large as the description wants it. False if it wants nothing }
function MetricsMultiplierAdjustedFontSize(FontData: TSimpleFontData; const Description: TFontDescription;
  out Size: Single): Boolean;

implementation

uses blink.optional;

{ How large something in this font is, compared with the size of the font: by default the small letters. }
function FontAspectValue(FontData: TSimpleFontData; Metric: TFontSizeAdjustMetric; out Value: Single): Boolean;
var FontSize: Single; Size: TOptional<Single>;
begin
  Value := 0;
  if FontData = nil then Exit(False);
  FontSize := FontData.PlatformData.Size;
  if FontSize = 0 then Exit(False);
  Value := 1;
  case Metric of
    kCapHeight: if FontData.FontMetrics.CapHeight > 0 then Value := FontData.FontMetrics.CapHeight / FontSize;
    kChWidth: if FontData.FontMetrics.HasZeroWidth then Value := FontData.FontMetrics.ZeroWidth / FontSize;
    kIcWidth, kIcHeight:
    begin
      if Metric = kIcWidth then Size := FontData.IdeographicAdvanceWidth else Size := FontData.IdeographicAdvanceHeight;
      if Size.HasValue then Value := Size.Value / FontSize;
    end;
    else if FontData.FontMetrics.HasXHeight then Value := FontData.FontMetrics.XHeight / FontSize;
  end;
  Result := Value <> 0;
end;

{ font-size-adjust. Fonts of the same size can look very different, so the size is changed until this proportion is the
  one that was asked for. False if there is nothing to change. }
function MetricsMultiplierAdjustedFontSize(FontData: TSimpleFontData; const Description: TFontDescription;
  out Size: Single): Boolean;
var Aspect: Single;
begin
  Size := 0;
  Result := (Description.ComputedSize <> 0) and (Description.SizeAdjust.Value <> -1) and
    FontAspectValue(FontData, Description.SizeAdjust.Metric, Aspect);
  if Result then Size := Description.SizeAdjust.Value / Aspect * Description.ComputedSize;
end;

end.
