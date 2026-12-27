{ For whom CSS is read. After Chromium 150's third_party/blink/renderer/core/
  css/parser/css_parser_mode.h.
  Copyright (C) 2012 Adobe Systems Incorporated, 2012 Apple Inc. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/blink-apple.txt. }
unit blink.css_parser_mode;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  { all but the first three and the last are for changing a rule by script: they
    keep a declaration out that the rule may not have }
  TCSSParserMode = (kHTMLStandardMode, kHTMLQuirksMode, kSVGAttributeMode, kCSSFontFaceRuleMode, kCSSKeyframeRuleMode,
    kCSSPropertyRuleMode, kCSSFontPaletteValuesRuleMode, kCSSPositionTryRuleMode, kCSSFunctionDescriptorsMode,
    kCSSCounterStyleRuleMode,
    { the style sheets that come with the browser, which know more words }
    kUASheetMode);

function IsQuirksModeBehavior(Mode: TCSSParserMode): Boolean; inline;
function IsUASheetBehavior(Mode: TCSSParserMode): Boolean; inline;

implementation

function IsQuirksModeBehavior(Mode: TCSSParserMode): Boolean;
begin
  Result := Mode = kHTMLQuirksMode;
end;

function IsUASheetBehavior(Mode: TCSSParserMode): Boolean;
begin
  Result := Mode = kUASheetMode;
end;

end.
