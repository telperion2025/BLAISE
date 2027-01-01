{ The words that values in CSS are made of. After Chromium 150's
  third_party/blink/renderer/build/scripts/core/css/templates/
  css_value_keywords.h.tmpl and .cc.tmpl.
  Copyright 2017 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: a word is found by halving a sorted table, not with
  the table that gperf makes. }
unit blink.css_value_keywords;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.string_view, blink.css_parser_mode;

type
{$I blink.css_value_keywords.inc}

type
  PCSSValueID = ^TCSSValueID;

{ kInvalid, if it is none. Capitals do not matter }
function CssValueKeywordID(const Name: TStringView): TCSSValueID;
function GetCSSValueName(ID: TCSSValueID): UnicodeString;
{ CSS-wide: inherit, initial, unset, revert and those like them }
function IsCSSWideKeyword(ID: TCSSValueID): Boolean;
{ some are only for the style sheets that come with the browser, or for quirks mode }
function IsValueAllowedInMode(ID: TCSSValueID; Mode: TCSSParserMode): Boolean;

implementation

{$I blink.css_value_keywords_sorted.inc}

{ Looks for a word in the sorted list, by halving it again and again. }
function CssValueKeywordID(const Name: TStringView): TCSSValueID;
var
  First, Last, Middle, C: LongInt;
begin
  First := 0;
  Last := High(kCSSValuesByName);
  while First <= Last do
  begin
    Middle := (First + Last) div 2;
    C := CompareIgnoringAsciiCase(Name, kCSSValueNames[kCSSValuesByName[Middle]]);
    if C = 0 then Exit(kCSSValuesByName[Middle]);
    if C < 0 then
      Last := Middle - 1
    else
      First := Middle + 1;
  end;
  Result := TCSSValueID.kInvalid;
end;

function GetCSSValueName(ID: TCSSValueID): UnicodeString;
begin
  Result := kCSSValueNames[ID];
end;

{ The words that every property knows. }
function IsCSSWideKeyword(ID: TCSSValueID): Boolean;
begin
  case ID of
    TCSSValueID.kInherit, TCSSValueID.kInitial, TCSSValueID.kUnset, TCSSValueID.kRevert, TCSSValueID.kRevertLayer,
    TCSSValueID.kRevertRule:
      Result := True;
  else
    Result := False;
  end;
end;

{ Some words are only for the browser's own style sheet, and some others for old pages too. }
function IsValueAllowedInMode(ID: TCSSValueID; Mode: TCSSParserMode): Boolean;
var
  V: TCSSValueID;
begin
  if IsUASheetBehavior(Mode) then Exit(True);
  for V in kUASheetValues do
    if ID = V then Exit(False);
  if not IsQuirksModeBehavior(Mode) then
    for V in kQuirksOrUASheetValues do
      if ID = V then Exit(False);
  Result := True;
end;

end.
