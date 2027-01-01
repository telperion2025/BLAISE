{ blink.list_marker - sizes of discs and other symbols before list items. After Chromium 150's
  third_party/blink/renderer/core/layout/list/list_marker.*. Copyright 2017 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.list_marker;
{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.layout_unit, blink.computed_style, blink.layout_geometry, blink.layout_object;

{ SymbolName is that of list-style-type }
function WidthOfSymbol(Style: TComputedStyle; const SymbolName: UnicodeString): TLayoutUnit;
{ where it is drawn, from the upper left corner of a box that is Width wide }
function RelativeSymbolMarkerRect(Style: TComputedStyle; const SymbolName: UnicodeString; const Width: TLayoutUnit):
  TPhysicalRect;
{ the marker that the text belongs to. nil if it is not the symbol of one }
function SymbolNameOf(Text: TLayoutObject): UnicodeString;
{ how far a marker with list-style-position: outside is before the content }
function OutsideListMarkerOffset(Marker: TLayoutBox; const MarkerInlineSize: TLayoutUnit): TLayoutUnit;

implementation

uses
  blink.css_value_keywords, blink.simple_font_data, blink.text_direction, blink.writing_mode, blink.layout_style;

const
  { between a picture or a disc and the text }
  kMarkerPadding = 7;

{ the small triangle of <details> }
function IsDisclosure(const SymbolName: UnicodeString): Boolean;
begin
  Result := (SymbolName = 'disclosure-open') or (SymbolName = 'disclosure-closed');
end;

function DisclosureSymbolSize(Style: TComputedStyle): TLayoutUnit;
begin
  { two thirds of the font size }
  Result := LayoutUnit(Style.Font.Description.SpecifiedSize * Style.EffectiveZoom * 0.66);
end;

function WidthOfSymbol(Style: TComputedStyle; const SymbolName: UnicodeString): TLayoutUnit;
var
  FontData: TSimpleFontData;
begin
  FontData := Style.Font.PrimaryFont;
  { text that is not seen }
  if (FontData = nil) or (Style.Font.Description.SpecifiedSize = 0) then
    Exit(LayoutUnit(0));
  if IsDisclosure(SymbolName) then
    Exit(DisclosureSymbolSize(Style));
  { a third of the ascent, and room at both sides }
  Result := LayoutUnit((FontData.FontMetrics.Ascent * 2 div 3 + 1) div 2 + 2);
end;

function RelativeSymbolMarkerRect(Style: TComputedStyle; const SymbolName: UnicodeString; const Width: TLayoutUnit):
  TPhysicalRect;
var
  FontData: TSimpleFontData;
  Rect: TLogicalRect;
  Ascent: LongInt;
  Size: TLayoutUnit;
begin
  FontData := Style.Font.PrimaryFont;
  if FontData = nil then
    Exit(Default(TPhysicalRect));
  Ascent := FontData.FontMetrics.Ascent;
  { a triangle stands on the baseline }
  if IsDisclosure(SymbolName) then
  begin
    Size := DisclosureSymbolSize(Style);
    Rect.Offset := TLogicalOffset.Create(LayoutUnit(0), LayoutUnit(Ascent) - Size);
  end
  else
  begin
    { discs, circles and squares are at half the height of small letters }
    Size := LayoutUnit((Ascent * 2 div 3 + 1) div 2);
    Rect.Offset := TLogicalOffset.Create(LayoutUnit(1), LayoutUnit(3 * (Ascent - Ascent * 2 div 3) div 2));
  end;
  { all of them are as wide as high }
  Rect.Size := TLogicalSize.Create(Size, Size);
  { in vertical text it is turned }
  Result := TWritingModeConverter.Create(TWritingDirectionMode.Create(ToLineWritingMode(Style.GetWritingMode),
    TTextDirection.kLtr), TPhysicalSize.Create(Width, Size)).ToPhysical(Rect);
end;

function SymbolNameOf(Text: TLayoutObject): UnicodeString;
begin
  { '' for all other texts }
  Result := '';
  { a marker may be made of parts }
  if Text is TLayoutTextFragment then Result := TLayoutTextFragment(Text).SymbolName;
  if (Result = '') and (Text.Parent <> nil) and (Text.Parent.Marker <> nil) and
    (Text.Parent.Marker.TextType = TMarkerTextType.kSymbolValue) then
    Result := Text.Parent.Marker.SymbolName;
end;

function OutsideListMarkerOffset(Marker: TLayoutBox; const MarkerInlineSize: TLayoutUnit): TLayoutUnit;
var
  Size: TLayoutUnit;
begin
  { right before the content }
  Result := -MarkerInlineSize;
  { with content: it is as wide as that is, and has no gap }
  if not IsWordValue(Marker.Style.Content, TCSSValueID.kNormal) then
    Exit;
  { list-style-image }
  if Marker.Marker.ListItem.Style.GeneratesMarkerImage then
    Exit(Result - LayoutUnit(kMarkerPadding));
  { text such as "1." has its gap in itself }
  if Marker.Marker.TextType <> TMarkerTextType.kSymbolValue then
    Exit;
  if IsDisclosure(Marker.Marker.SymbolName) then
    Size := DisclosureSymbolSize(Marker.Style)
  { the same distance, whatever font the marker has }
  else
    Size := LayoutUnit(Marker.Style.Font.PrimaryFont.FontMetrics.Ascent * 2 div 3);
  Result := -Size - LayoutUnit(kMarkerPadding + 1);
end;

end.
