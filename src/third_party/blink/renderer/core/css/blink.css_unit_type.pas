{ The units of lengths, angles, times and the like. After Chromium 150's
  third_party/blink/renderer/core/css/css_primitive_value.h.
  (C) 1999-2003 Lars Knoll, Copyright (C) 2004-2012 Apple Inc. Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.css_unit_type;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.string_view;

type
  TUnitType = (
    kUnknown, kNumber, kPercentage,
    kEms, kExs, kPixels, kCentimeters, kMillimeters, kInches, kPoints, kPicas, kQuarterMillimeters,
    kViewportWidth, kViewportHeight, kViewportInlineSize, kViewportBlockSize, kViewportMin, kViewportMax,
    kSmallViewportWidth, kSmallViewportHeight, kSmallViewportInlineSize, kSmallViewportBlockSize, kSmallViewportMin,
    kSmallViewportMax, kLargeViewportWidth, kLargeViewportHeight, kLargeViewportInlineSize, kLargeViewportBlockSize,
    kLargeViewportMin, kLargeViewportMax, kDynamicViewportWidth, kDynamicViewportHeight, kDynamicViewportInlineSize,
    kDynamicViewportBlockSize, kDynamicViewportMin, kDynamicViewportMax,
    kContainerWidth, kContainerHeight, kContainerInlineSize, kContainerBlockSize, kContainerMin, kContainerMax,
    kRems, kRexs, kRchs, kRics, kChs, kIcs, kLhs, kRlhs, kCaps, kRcaps,
    { a length without a unit, in SVG }
    kUserUnits,
    kDegrees, kRadians, kGradians, kTurns,
    kMilliseconds, kSeconds, kHertz, kKilohertz,
    kDotsPerPixel, kX, kDotsPerInch, kDotsPerCentimeter,
    kFlex, kInteger, kIdent,
    { __qem: an em of which a margin goes away in a cell of a table, in quirks mode }
    kQuirkyEms);

{ kUnknown, if there is no such unit }
function StringToUnitType(const Name: TStringView): TUnitType;
function UnitTypeToString(UnitType: TUnitType): UnicodeString;

implementation

type
  TUnitName = record
    Name: PWideChar;
    UnitType: TUnitType;
  end;

{$I blink.css_unit_type_names.inc}

{ The units are sorted by their names, so this halves the list until it is found. }
function StringToUnitType(const Name: TStringView): TUnitType;
var
  First, Last, Middle, C: LongInt;
begin
  First := 0;
  Last := High(kUnitsByName);
  while First <= Last do
  begin
    Middle := (First + Last) div 2;
    C := CompareIgnoringAsciiCase(Name, kUnitsByName[Middle].Name);
    if C = 0 then Exit(kUnitsByName[Middle].UnitType);
    if C < 0 then
      Last := Middle - 1
    else
      First := Middle + 1;
  end;
  Result := TUnitType.kUnknown;
end;

function UnitTypeToString(UnitType: TUnitType): UnicodeString;
var
  I: LongInt;
begin
  if UnitType = TUnitType.kPercentage then Exit('%');
  for I := 0 to High(kUnitsByName) do
    if kUnitsByName[I].UnitType = UnitType then Exit(kUnitsByName[I].Name);
  Result := '';
end;

end.
