{ The properties of CSS, and what holds for each. After Chromium 150's
  third_party/blink/renderer/build/scripts/core/css/templates/
  css_property_names.h.tmpl, core/css/properties/css_property.h and
  css_unresolved_property.h, and a part of core/css/parser/
  css_property_parser.cc.
  Copyright 2017 The Chromium Authors, Copyright (C) 2004-2012 Apple Inc. All
  rights reserved. Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE and licences/blink-apple.txt.

  What is different here: there is no class for each property, but a table.
  Those that are experiments in this Chromium have a number, but no name leads
  to them. }
unit blink.css_property_names;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.string_view, blink.css_parser_mode;

type
{$I blink.css_property_names.inc}

const
  kFirstHighPriorityCSSProperty = kFirstCSSProperty;

type
  TCSSPropertyFlag = (
    { only for @font-face and its like, or for them as well }
    kDescriptorOnly, kDescriptor,
    { begins with -internal-: only for the style sheets that come with the browser }
    kInternal,
    kDisabled,
    kInherited,
    { by the property `all` }
    kAffectedByAll,
    kInterpolable, kValidForFirstLetter, kValidForFirstLine, kValidForCue, kValidForMarker, kValidForHighlight,
    kValidForPageContext, kValidForKeyframe, kValidForPositionTry, kBorder, kBackground, kBorderRadius,
    kAffectedByZoom, kIdempotent, kAcceptsNumericLiteral,
    { sets part of what another property sets }
    kOverlapping, kLegacyOverlapping,
    kLayoutDependent, kIncludesCurrentColor,
    { another property is set in its place }
    kSurrogate,
    { the colour that the property Other has on visited links }
    kVisited);
  TCSSPropertyFlags = set of TCSSPropertyFlag;

  PCSSPropertyData = ^TCSSPropertyData;
  TCSSPropertyData = record
    Name: PWideChar;
    Flags: TCSSPropertyFlags;
    { of which it is an alias, a surrogate, the colour for visited links or an alternative }
    Other: TCSSPropertyID;
    Group: TLogicalPropertyGroup;
    Side: TLogicalPropertySide;
    { between the values of a list }
    Separator: WideChar;
  end;

{ kInvalid, if there is none. An alias stays one }
function UnresolvedCSSPropertyID(const Name: TStringView; Mode: TCSSParserMode = kHTMLStandardMode): TCSSPropertyID;
{ the same, but for an alias what it stands for }
function CssPropertyID(const Name: UnicodeString): TCSSPropertyID;
function IsPropertyAlias(ID: TCSSPropertyID): Boolean; inline;
function ResolveCSSPropertyID(ID: TCSSPropertyID): TCSSPropertyID; inline;
function IsHighPriority(ID: TCSSPropertyID): Boolean; inline;
function IsShorthand(ID: TCSSPropertyID): Boolean; inline;
function PropertyData(ID: TCSSPropertyID): PCSSPropertyData; inline;
function GetCSSPropertyName(ID: TCSSPropertyID): UnicodeString;
{ how many properties a shorthand sets, and which. 0 if it is none }
function LonghandCount(ID: TCSSPropertyID): LongInt;
function LonghandOf(ID: TCSSPropertyID; Index: LongInt): TCSSPropertyID;

implementation

type
  TPropertyName = record
    Name: PWideChar;
    ID: TCSSPropertyID;
  end;

{$I blink.css_property_data.inc}

{ Finds the property with this name in the table. It may be an alias, that is an old name of another property. }
function UnresolvedCSSPropertyID(const Name: TStringView; Mode: TCSSParserMode): TCSSPropertyID;
var
  First, Last, Middle, C: LongInt;
begin
  Result := TCSSPropertyID.kInvalid;
  if (Name.Length >= 3) and (Name[0] = '-') and (Name[1] = '-') then Exit(TCSSPropertyID.kVariable);
  First := 0;
  Last := High(kCSSPropertiesByName);
  while First <= Last do
  begin
    Middle := (First + Last) div 2;
    C := CompareIgnoringAsciiCase(Name, kCSSPropertiesByName[Middle].Name);
    if C = 0 then
    begin
      Result := kCSSPropertiesByName[Middle].ID;
      if (TCSSPropertyFlag.kInternal in kCSSProperties[Result].Flags) and not IsUASheetBehavior(Mode) then
        Result := TCSSPropertyID.kInvalid;
      Exit;
    end;
    if C < 0 then
      Last := Middle - 1
    else
      First := Middle + 1;
  end;
end;

function CssPropertyID(const Name: UnicodeString): TCSSPropertyID;
begin
  Result := ResolveCSSPropertyID(UnresolvedCSSPropertyID(TStringView.Create(Name)));
end;

{ The aliases have the numbers after all others. }
function IsPropertyAlias(ID: TCSSPropertyID): Boolean;
begin
  Result := ID >= kFirstAlias;
end;

{ The property itself instead of an alias of it. }
function ResolveCSSPropertyID(ID: TCSSPropertyID): TCSSPropertyID;
begin
  if ID >= kFirstAlias then
    Result := kCSSProperties[ID].Other
  else
    Result := ID;
end;

{ These are computed first since others depend on them, as em does on the size of the font. }
function IsHighPriority(ID: TCSSPropertyID): Boolean;
begin
  Result := (ID >= kFirstHighPriorityCSSProperty) and (ID <= kLastHighPriorityCSSProperty);
end;

function IsShorthand(ID: TCSSPropertyID): Boolean;
begin
  Result := (ID >= kFirstShorthand) and (ID <= kLastCSSProperty);
end;

function PropertyData(ID: TCSSPropertyID): PCSSPropertyData;
begin
  Result := @kCSSProperties[ID];
end;

function GetCSSPropertyName(ID: TCSSPropertyID): UnicodeString;
begin
  Result := kCSSProperties[ID].Name;
end;

{ For how many properties a shorthand stands. }
function LonghandCount(ID: TCSSPropertyID): LongInt;
var
  I: LongInt;
begin
  if not IsShorthand(ID) then Exit(0);
  I := Ord(ID) - Ord(kFirstShorthand);
  Result := kLonghandPlaces[I + 1] - kLonghandPlaces[I];
end;

{ The property with this place in the shorthand. }
function LonghandOf(ID: TCSSPropertyID; Index: LongInt): TCSSPropertyID;
begin
  Result := kLonghands[kLonghandPlaces[Ord(ID) - Ord(kFirstShorthand)] + Index];
end;

end.
