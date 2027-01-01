{ blink.css_font_face_values - what only @font-face has: where the font is, and
  for which characters. After Chromium 150's
  third_party/blink/renderer/core/css/css_font_face_src_value.* and
  css_unicode_range_value.* (C) 2007-2021 Apple Inc., (C) 2008 Apple Inc.,
  Copyright 2014-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence and LGPL 2 or later, see LICENSE, licences/blink-
  apple.txt and licences/lgpl-2.txt.

  What is different here:
  - Nothing is loaded here. }
unit blink.css_font_face_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.css_value_keywords, blink.css_value, blink.css_image_values;

type
  { one of src }
  TCSSFontFaceSrcValue = class(TCSSValue)
  private
    FUri: TCSSURIValue;
    FLocalName, FFormat: UnicodeString;
    FTechnologies: array of TCSSValueID;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(Uri: TCSSURIValue);
    constructor CreateLocal(const Name: UnicodeString);
    procedure Trace(Visitor: TVisitor); override;
    procedure AppendTechnology(Technology: TCSSValueID);
    { not one that is known to be of a kind that we cannot read }
    function IsSupportedFormat: Boolean;
    function CssText: UnicodeString; override;
    function IsLocal: Boolean;
    { nil if it is local }
    property Uri: TCSSURIValue read FUri;
    property LocalName: UnicodeString read FLocalName;
    { as in format(), or empty }
    property Format: UnicodeString read FFormat write FFormat;
  end;

  { one of unicode-range }
  TCSSUnicodeRangeValue = class(TCSSValue)
  private
    FFrom, FTo: LongInt;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(AFrom, ATo: LongInt);
    function CssText: UnicodeString; override;
    property From: LongInt read FFrom;
    property To_: LongInt read FTo;
  end;

implementation

uses SysUtils, blink.string_functions, blink.css_markup;

{ --- TCSSFontFaceSrcValue --- }

constructor TCSSFontFaceSrcValue.Create(Uri: TCSSURIValue);
begin
  FUri := Uri;
end;

constructor TCSSFontFaceSrcValue.CreateLocal(const Name: UnicodeString);
begin
  FLocalName := Name;
end;

procedure TCSSFontFaceSrcValue.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FUri);
end;

function TCSSFontFaceSrcValue.Equals_(Other: TCSSValue): Boolean;
var That: TCSSFontFaceSrcValue; I: SizeInt;
begin
  That := TCSSFontFaceSrcValue(Other);
  Result := Same(FUri, That.FUri) and (FLocalName = That.FLocalName) and (FFormat = That.FFormat) and
    (Length(FTechnologies) = Length(That.FTechnologies));
  I := High(FTechnologies);
  while Result and (I >= 0) do
  begin
    Result := FTechnologies[I] = That.FTechnologies[I];
    Dec(I);
  end;
end;

{ Each only once. }
procedure TCSSFontFaceSrcValue.AppendTechnology(Technology: TCSSValueID);
var Known: TCSSValueID;
begin
  for Known in FTechnologies do
    if Known = Technology then Exit;
  SetLength(FTechnologies, Length(FTechnologies) + 1);
  FTechnologies[High(FTechnologies)] := Technology;
end;

function TCSSFontFaceSrcValue.IsSupportedFormat: Boolean;
var Address: UnicodeString;
begin
  { fonts for old versions of Internet Explorer often have no format, so look at the address }
  if FFormat <> '' then Exit(True);
  Address := FUri.UrlData.ResolvedUrl;
  Result := StartsWithIgnoringAsciiCase(Address, 'data:') or not EndsWithIgnoringAsciiCase(Address, '.eot');
end;

{ A font of the system, by its name. }
function TCSSFontFaceSrcValue.IsLocal: Boolean;
begin
  Result := FUri = nil;
end;

{ Such as url("a.woff2") format("woff2") tech(variations). }
function TCSSFontFaceSrcValue.CssText: UnicodeString;
var I: SizeInt;
begin
  if IsLocal then Result := 'local(' + SerializeString(FLocalName) + ')' else Result := FUri.CssText;
  if FFormat <> '' then Result := Result + ' format(' + SerializeString(FFormat) + ')';
  if FTechnologies = nil then Exit;
  Result := Result + ' tech(';
  for I := 0 to High(FTechnologies) do
  begin
    if I > 0 then Result := Result + ', ';
    Result := Result + ToAsciiLowerString(kCSSValueNames[FTechnologies[I]]);
  end;
  Result := Result + ')';
end;

{ --- TCSSUnicodeRangeValue --- }

constructor TCSSUnicodeRangeValue.Create(AFrom, ATo: LongInt);
begin
  FFrom := AFrom;
  FTo := ATo;
end;

function TCSSUnicodeRangeValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FFrom = TCSSUnicodeRangeValue(Other).FFrom) and (FTo = TCSSUnicodeRangeValue(Other).FTo);
end;

{ In hexadecimal digits; a single character without a range. }
function TCSSUnicodeRangeValue.CssText: UnicodeString;
begin
  Result := 'U+' + UnicodeString(IntToHex(FFrom, 1));
  if FTo <> FFrom then Result := Result + '-' + UnicodeString(IntToHex(FTo, 1));
end;

end.
