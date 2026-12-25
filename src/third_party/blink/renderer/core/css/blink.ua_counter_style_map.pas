{ blink.ua_counter_style_map - the kinds of numbering that the browser knows by
  itself. After Chromium 150's
  third_party/blink/renderer/core/css/ua_counter_style_map.cc. Copyright 2020
  The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE. }
unit blink.ua_counter_style_map;

{$mode delphi}{$H+}{$scopedenums on}

interface

{ Name is in small letters }
function IsUACounterStyleName(const Name: UnicodeString): Boolean;

implementation

const
  kNames: array[0..61] of PWideChar = (
    'decimal', 'decimal-leading-zero', 'arabic-indic', 'armenian', 'upper-armenian', 'lower-armenian', 'bengali',
    'cambodian', 'khmer', 'cjk-decimal', 'devanagari', 'georgian', 'gujarati', 'gurmukhi', 'hebrew', 'kannada', 'lao',
    'malayalam', 'mongolian', 'myanmar', 'oriya', 'persian', 'lower-roman', 'upper-roman', 'tamil', 'telugu', 'thai',
    'tibetan', 'lower-alpha', 'lower-latin', 'upper-alpha', 'upper-latin', 'lower-greek', 'hiragana',
    'hiragana-iroha', 'katakana', 'katakana-iroha', 'disc', 'circle', 'square', 'disclosure-open',
    'disclosure-closed', 'cjk-earthly-branch', 'cjk-heavenly-stem', 'japanese-informal', 'japanese-formal',
    'korean-hangul-formal', 'korean-hanja-informal', 'korean-hanja-formal', 'simp-chinese-informal',
    'simp-chinese-formal', 'trad-chinese-informal', 'trad-chinese-formal', 'cjk-ideographic', 'ethiopic-numeric',
    'ethiopic-halehame', 'ethiopic-halehame-am', 'ethiopic-halehame-ti-er', 'ethiopic-halehame-ti-et', 'hangul',
    'hangul-consonant', 'urdu');

function IsUACounterStyleName(const Name: UnicodeString): Boolean;
var Known: PWideChar;
begin
  for Known in kNames do
    if Known = Name then Exit(True);
  Result := False;
end;

end.
