{ blink.css_at_rule_id - the names of rules that begin with @. After Chromium
  150's third_party/blink/renderer/core/css/parser/css_at_rule_id.* Copyright
  2014-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The parts of the margin of @page are one here. Names that Chromium does
    not know yet, unless one switches them on, are not known. }
unit blink.css_at_rule_id;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.string_view;

type
  TCSSAtRuleID = (kInvalid, kViewTransition, kCharset, kFontFace, kFontPaletteValues, kImport, kKeyframes, kLayer,
    kMedia, kNamespace, kPage, kPositionTry, kProperty, kContainer, kCounterStyle, kScope, kStartingStyle, kSupports,
    kWebkitKeyframes, kFunction,
    { of @page }
    kPageMargin,
    kFontFeatureValues,
    { in it }
    kAnnotation, kCharacterVariant, kOrnaments, kStylistic, kStyleset, kSwash);
  TCSSAtRuleIDs = set of TCSSAtRuleID;

{ Name is without the @ }
function CssAtRuleID(const Name: TStringView): TCSSAtRuleID;

implementation

{ Which rule is it? There are too few for a table with hashes. }
function CssAtRuleID(const Name: TStringView): TCSSAtRuleID;
const
  kNames: array[TCSSAtRuleID] of UnicodeString = ('', 'view-transition', 'charset', 'font-face',
    'font-palette-values', 'import', 'keyframes', 'layer', 'media', 'namespace', 'page', 'position-try', 'property',
    'container', 'counter-style', 'scope', 'starting-style', 'supports', '-webkit-keyframes', 'function', '',
    'font-feature-values', 'annotation', 'character-variant', 'ornaments', 'stylistic', 'styleset', 'swash');
  kMargins: array[0..15] of UnicodeString = ('top-left-corner', 'top-left', 'top-center', 'top-right',
    'top-right-corner', 'bottom-left-corner', 'bottom-left', 'bottom-center', 'bottom-right', 'bottom-right-corner',
    'left-top', 'left-middle', 'left-bottom', 'right-top', 'right-middle', 'right-bottom');
var Margin: UnicodeString;
begin
  if Name.Length > 0 then
  begin
    for Result := Low(TCSSAtRuleID) to High(TCSSAtRuleID) do
      if EqualIgnoringAsciiCase(Name, kNames[Result]) then Exit;
    { The boxes in the margins of a printed page. They are known here, but nothing is done with them. }
    for Margin in kMargins do
      if EqualIgnoringAsciiCase(Name, Margin) then Exit(TCSSAtRuleID.kPageMargin);
  end;
  Result := TCSSAtRuleID.kInvalid;
end;

end.
