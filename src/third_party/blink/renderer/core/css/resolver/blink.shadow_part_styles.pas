{ blink.shadow_part_styles - the styles of controls and of what the browser puts
  into them, as far as they do not come from a style sheet. After Chromium
  150's third_party/blink/renderer/core/html/: html_image_fallback_helper.*,
  shadow/progress_shadow_element.* and, below forms/,
  text_control_inner_elements.*, menu_list_inner_element.*,
  slider_thumb_element.*, date_time_edit_element.*, and AdjustStyle of
  *_input_type.*; core/layout/layout_theme_default.* and
  core/css/resolver/style_adjuster.* (AdjustSliderContainerStyle). Copyright
  (C) 2004-2014 Apple Inc., 2008-2013 Google Inc., 2013-2025 The Chromium
  Authors and others. Pascal version copyright (c) 2026 telperion2025. LGPL 2
  or later and BSD licence, see licences/lgpl-2.txt and LICENSE. }
unit blink.shadow_part_styles;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.dom, blink.computed_style;

{ of a part whose style is made without rules. nil for all else }
function CustomStyleForPart(Element: TElement; Initial: TComputedStyle): TComputedStyle;
{ after the rules, and after all else that changes a style }
procedure AdjustStyleOfControl(Element: TElement; Style, Initial: TComputedStyle);

implementation

uses
  Math, blink.length, blink.layout_unit, blink.qualified_name, blink.text_direction, blink.css_value_keywords,
  blink.css_property_names, blink.css_value, blink.css_color_value, blink.color, blink.simple_font_data, blink.font,
  blink.form_state, blink.shadow_elements, blink.layout_style, blink.text_utils, blink.style_adjuster;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

function Word(ID: TCSSValueID): TCSSValue; inline;
begin
  Result := TCSSIdentifierValue.Create(ID);
end;

function Auto: TLength; inline;
begin
  Result := TLength.Create(TLengthType.kAuto);
end;

{ --- styles without rules --- }

function EditingViewPortStyle(Host, Initial: TComputedStyle): TComputedStyle;
begin
  Result := TComputedStyle.CreateInheriting(Host, Initial);
  Result.SetFlexGrow(1);
  Result.SetMinWidth(TLength.FromPixels(0));
  Result.SetMinHeight(TLength.FromPixels(0));
  Result.SetDisplay(TDisplay.kBlock);
  Result.SetDirection(Kw.kLtr);
  Result.SetTextDecorations(Host.TextDecorations);
  Result.SetWebkitUserModify(Kw.kReadOnly);
end;

function InnerEditorStyle(Control: TElement; Host, Initial: TComputedStyle): TComputedStyle;
const
  { of what blinks where one writes }
  kCaretWidth = 1;
var
  LineHeight: LongInt;
  Height: TLength;
begin
  Result := TComputedStyle.CreateInheriting(Host, Initial);
  Result.SetDirection(Host.Direction);
  Result.SetUnicodeBidi(Host.UnicodeBidi);
  Result.SetUserSelect(Kw.kText);
  if IsReadWrite(Control) then Result.SetWebkitUserModify(Kw.kReadWritePlaintextOnly)
  else Result.SetWebkitUserModify(Kw.kReadOnly);
  Result.SetDisplay(TDisplay.kBlock);
  Result.SetTextDecorations(Host.TextDecorations);
  if Host.FieldSizing <> Kw.kFixed then
    if Result.IsHorizontalWritingMode then Result.SetMinWidth(TLength.FromPixels(kCaretWidth))
    else Result.SetMinHeight(TLength.FromPixels(kCaretWidth));
  Result.SetIgnoresOverflowForBaseline(True);
  if Control.HTMLTag <> kTextareaTag then
  begin
    Result.SetInternalEmptyLineHeight(Kw.kFabricated);
    Result.SetWhiteSpaceCollapse(Kw.kPreserve);
    Result.SetTextWrapMode(Kw.kNowrap);
    Result.SetOverflowWrap(Kw.kNormal);
    Result.SetTextOverflow(Host.TextOverflow);
    LineHeight := Host.ComputedLineHeight.ToInt;
    Height := Host.LogicalHeight;
    if (Result.FontSize >= LineHeight) or Height.IsPercent or Height.IsCalculated or
      Height.IsFixed and (Height.Pixels > LineHeight) then Result.CopyField(P.kLineHeight, Initial);
    Result.SetOverflowX(Kw.kScroll);
    Result.SetOverflowY(Kw.kScroll);
    Result.SetScrollbarWidth(Kw.kNone);
    Result.SetDisplay(TDisplay.kFlowRoot);
  end;
  AdjustForEditing(Result);
end;

function MenuListInnerStyle(Host, Initial: TComputedStyle): TComputedStyle;
const
  { of the arrow }
  kArrowWidth = 15;

  { they have no need of it if the page has made its own look }
  function Padding(Pixels: LongInt): TLength;
  begin
    if Host.EffectiveAppearance = TAppearance.kNoAppearance then Result := TLength.FromPixels(0)
    else Result := TLength.FromPixels(Trunc(Pixels * Host.EffectiveZoom));
  end;

var
  Font: TSimpleFontData;
  Start, Finish: TLength;
begin
  Result := TComputedStyle.CreateInheriting(Host, Initial);
  Result.SetDisplay(TDisplay.kBlock);
  Result.SetFlexGrow(1);
  Result.SetFlexShrink(1);
  Result.SetMinWidth(TLength.FromPixels(0));
  if Host.FieldSizing = Kw.kFixed then Result.SetInternalEmptyLineHeight(Kw.kFabricated);
  Result.SetTextOverflow(Host.TextOverflow);
  if IsWordValue(Result.TextOverflow, Kw.kEllipsis) then
  begin
    Result.SetOverflowX(Kw.kHidden);
    Result.SetOverflowY(Kw.kHidden);
    Result.SetIgnoresOverflowForBaseline(True);
  end;
  Result.SetWebkitUserModify(Kw.kReadOnly);
  if Result.LineHeight = Initial.LineHeight then
  begin
    Font := Result.Font.PrimaryFont;
    if Font <> nil then Result.SetLineHeight(TLength.FromPixels(Font.FontMetrics.Height))
    else Result.SetLineHeight(TLength.FromPixels(Result.FontSize));
  end;
  if Pos('center', Host.AlignItems.CssText) > 0 then
  begin
    Result.SetMarginTop(Auto);
    Result.SetMarginBottom(Auto);
    Result.SetAlignSelf(Word(Kw.kStart));
  end;
  Start := Padding(4);
  Finish := TLength.FromPixels(Padding(1).Pixels + Padding(kArrowWidth).Pixels);
  if Result.IsHorizontalWritingMode then
  begin
    if Result.IsLeftToRight then
    begin
      Result.SetMarginLeft(Start);
      Result.SetMarginRight(Finish);
    end
    else
    begin
      Result.SetMarginRight(Start);
      Result.SetMarginLeft(Finish);
    end;
    Result.SetPaddingTop(Padding(1));
    Result.SetPaddingBottom(Padding(1));
  end
  else
  begin
    if Result.IsLeftToRight xor (Result.WritingMode = Kw.kSidewaysLr) then
    begin
      Result.SetMarginTop(Start);
      Result.SetMarginBottom(Finish);
    end
    else
    begin
      Result.SetMarginBottom(Start);
      Result.SetMarginTop(Finish);
    end;
    Result.SetPaddingLeft(Padding(1));
    Result.SetPaddingRight(Padding(1));
  end;
  Result.SetTextAlign(Host.TextAlign);
end;

function CustomStyleForPart(Element: TElement; Initial: TComputedStyle): TComputedStyle;
var
  Part: TShadowPart;
  Host: TElement;
begin
  Part := ShadowPartOf(Element);
  if not (Part in [TShadowPart.kInnerEditor, TShadowPart.kEditingViewPort, TShadowPart.kMenuListInner]) then
    Exit(nil);
  Host := Element.ShadowHost;
  if (Part = TShadowPart.kMenuListInner) and
    (TComputedStyle(Host.Style).EffectiveAppearance = TAppearance.kBaseSelect) then Exit(nil);
  case Part of
    TShadowPart.kInnerEditor: Result := InnerEditorStyle(Host, TComputedStyle(Host.Style), Initial);
    TShadowPart.kEditingViewPort: Result := EditingViewPortStyle(TComputedStyle(Host.Style), Initial);
    else Result := MenuListInnerStyle(TComputedStyle(Host.Style), Initial);
  end;
end;

{ --- pictures that cannot be shown --- }

function IsImageReplaced(Host: TElement; Style: TComputedStyle): Boolean;
var HasSize: Boolean;
begin
  HasSize := not Style.Width.IsAuto and not Style.Height.IsAuto or (Style.AspectRatioType <> TAspectRatioType.kAuto)
    and (not Style.Width.IsAuto or not Style.Height.IsAuto);
  Result := HasSize and (Host.GetDocument.InQuirksMode or Host.GetAttribute(TQualifiedName(kAltAttr)).IsEmpty);
end;

procedure AdjustImageHost(Host: TElement; Style, Initial: TComputedStyle);
var
  Data: TFallbackHostData;
  HasAlt, HasSource: Boolean;
  Alt: TElement;
begin
  if Host.GetDocument.InQuirksMode then
    if not Style.Width.IsAuto and Style.Height.IsAuto then Style.SetHeight(Style.Width)
    else if not Style.Height.IsAuto and Style.Width.IsAuto then Style.SetWidth(Style.Height);
  Data.Width := Style.Width;
  Data.Height := Style.Height;
  Data.MaxWidth := Style.MaxWidth;
  Data.MaxHeight := Style.MaxHeight;
  Data.IsReplaced := IsImageReplaced(Host, Style);
  HasAlt := Host.HasAttribute(kAltAttr);
  HasSource := not Host.GetAttribute(TQualifiedName(kSrcAttr)).IsEmpty;
  Alt := FindShadowPart(Host, TShadowPart.kAltTextContainer);
  Data.RepresentsNothing := TElement(Alt.LastChild).FirstChild = nil;
  if HasSource then Data.RepresentsNothing := Data.RepresentsNothing and HasAlt;
  TShadowPartElement(Alt).HostData := Data;
  FindShadowPart(Host, TShadowPart.kAltTextImage).HostData := Data;
  if not Data.IsReplaced and (Style.Display = TDisplay.kInline) then
  begin
    Style.SetWidth(Auto);
    Style.SetHeight(Auto);
    Style.CopyField(P.kAspectRatio, Initial);
  end;
end;

{ is there no place for the little picture that says so? }
function IsTooSmallForIcon(const Data: TFallbackHostData): Boolean;
const kIconSize = 18;
begin
  Result := Data.Height.IsFixed and (Data.Height.Pixels < kIconSize) or
    Data.Width.IsFixed and (Data.Width.Pixels < kIconSize);
end;

procedure AdjustAltText(const Data: TFallbackHostData; IsQuirky: Boolean; Style: TComputedStyle);
var
  Width: Single;
  Padding: TLength;
  Color: TCSSValue;
begin
  if IsQuirky and not Data.Width.IsAuto and not Data.Height.IsAuto then
    Style.SetVerticalAlign(Word(Kw.kBaseline));
  if not Data.IsReplaced then Exit;
  Style.SetOverflowX(Kw.kHidden);
  Style.SetOverflowY(Kw.kHidden);
  Style.SetDisplay(TDisplay.kFlowRoot);
  Style.SetPointerEvents(Kw.kNone);
  Style.SetWidth(Data.Width);
  Style.SetHeight(Data.Height);
  Style.SetMaxWidth(Data.MaxWidth);
  Style.SetMaxHeight(Data.MaxHeight);
  Style.SetTextDecorations(nil);
  if IsTooSmallForIcon(Data) then Exit;
  Width := Trunc(Style.EffectiveZoom);
  Style.SetBorderTopWidth(Width);
  Style.SetBorderRightWidth(Width);
  Style.SetBorderBottomWidth(Width);
  Style.SetBorderLeftWidth(Width);
  Style.SetBorderTopStyle(Kw.kSolid);
  Style.SetBorderRightStyle(Kw.kSolid);
  Style.SetBorderBottomStyle(Kw.kSolid);
  Style.SetBorderLeftStyle(Kw.kSolid);
  Color := TCSSColor.Create(TColor.FromRGB($C0, $C0, $C0));
  Style.SetBorderTopColor(Color);
  Style.SetBorderRightColor(Color);
  Style.SetBorderBottomColor(Color);
  Style.SetBorderLeftColor(Color);
  Padding := TLength.FromPixels(Style.EffectiveZoom);
  Style.SetPaddingTop(Padding);
  Style.SetPaddingRight(Padding);
  Style.SetPaddingBottom(Padding);
  Style.SetPaddingLeft(Padding);
  Style.SetBoxSizing(Kw.kBorderBox);
end;

procedure AdjustAltTextIcon(const Data: TFallbackHostData; Style: TComputedStyle);
begin
  if Data.IsReplaced and IsTooSmallForIcon(Data) or not Data.IsReplaced and Data.RepresentsNothing then
    Style.SetDisplay(TDisplay.kNone)
  else if Style.IsInInlinifyingDisplay then
  begin
    Style.SetDisplay(TDisplay.kInline);
    Style.SetFloating(Kw.kNone);
  end
  else
  begin
    Style.SetDisplay(TDisplay.kFlowRoot);
    if Style.IsLeftToRight then Style.SetFloating(Kw.kLeft) else Style.SetFloating(Kw.kRight);
  end;
end;

{ --- controls and their parts --- }

procedure AdjustSearchCancelButton(Style: TComputedStyle);
const
  kDefaultFontSize = 13;
  kDefaultSize = 9;
  kSmallest = 5;
  kLargest = 21;
var Size: Single;
begin
  if Style.EffectiveAppearance <> TAppearance.kSearchFieldCancelButton then Exit;
  Size := Floor(Min(Max(kSmallest, kDefaultSize * Style.FontSize / kDefaultFontSize), kLargest) + 0.5);
  Style.SetWidth(TLength.FromPixels(Size));
  Style.SetHeight(TLength.FromPixels(Size));
end;

procedure AdjustSpinButton(Style: TComputedStyle);
const kWidth = 15;
var Width: TLength;
begin
  if Style.EffectiveAppearance <> TAppearance.kInnerSpinButton then Exit;
  Width := TLength.FromPixels(kWidth * Style.EffectiveZoom);
  if Style.IsHorizontalWritingMode then
  begin
    Style.SetWidth(Width);
    Style.SetMinWidth(Width);
  end
  else
  begin
    Style.SetHeight(Width);
    Style.SetMinHeight(Width);
  end;
end;

procedure AdjustSliderThumb(Host, Style: TComputedStyle);
const kSize = 16;
begin
  case Host.EffectiveAppearance of
    TAppearance.kSliderVertical: Style.SetEffectiveAppearance(TAppearance.kSliderThumbVertical);
    TAppearance.kSliderHorizontal: Style.SetEffectiveAppearance(TAppearance.kSliderThumbHorizontal);
  end;
  if not (Style.EffectiveAppearance in [TAppearance.kSliderThumbHorizontal, TAppearance.kSliderThumbVertical]) then
    Exit;
  Style.SetWidth(TLength.FromPixels(kSize * Style.EffectiveZoom));
  Style.SetHeight(TLength.FromPixels(kSize * Style.EffectiveZoom));
end;

procedure AdjustSliderContainer(Input: TElement; Style: TComputedStyle);
begin
  Style.SetEffectiveAppearance(TAppearance.kNoAppearance);
  if not Style.IsHorizontalWritingMode then Exit;
  if Style.Appearance = Kw.kSliderVertical then
  begin
    Style.SetWritingMode(Kw.kVerticalRl);
    Style.SetDirection(Kw.kRtl);
  end
  else if HasDatalist(Input) then
    Style.SetAlignSelf(TCSSValueList.SpaceSeparatedOf([Word(Kw.kUnsafe), Word(Kw.kCenter)]));
end;

{ as wide as it can get with any date }
procedure AdjustDateTimeEdit(Edit: TShadowPartElement; Style: TComputedStyle);
const
  { what is around the text of a field }
  kFieldPadding = 2;
var
  Total, Widest: Single;
  Field: TFieldTexts;
  Text: UnicodeString;
begin
  Total := 0;
  for Field in Edit.Fields do
  begin
    Widest := 0;
    for Text in Field.Texts do Widest := Max(Widest, ComputeTextWidth(Text, Style));
    if Field.IsField then Widest := Widest + kFieldPadding;
    Total := Total + Widest;
  end;
  if Style.IsHorizontalWritingMode then Style.SetWidth(TLength.FromPixels(Ceil(Total)))
  else Style.SetHeight(TLength.FromPixels(Ceil(Total)));
end;

procedure AdjustInput(Input: TElement; Style, Initial: TComputedStyle);
begin
  case GetInputType(Input) of
    TInputType.kSubmit, TInputType.kReset, TInputType.kButton:
    begin
      Style.SetIgnoresOverflowForBaseline(True);
      Style.SetBaselineEdge(TBaselineEdge.kContentBox);
    end;
    TInputType.kDate, TInputType.kMonth, TInputType.kWeek, TInputType.kTime, TInputType.kDateTimeLocal:
    begin
      Style.SetIgnoresOverflowForBaseline(True);
      Style.SetDirection(Kw.kLtr);
    end;
    TInputType.kRange: Style.SetBaselineEdge(TBaselineEdge.kBorderBox);
    TInputType.kImage: if Input.ShadowRoot <> nil then AdjustImageHost(Input, Style, Initial);
    TInputType.kText, TInputType.kSearch, TInputType.kTel, TInputType.kUrl, TInputType.kEmail,
    TInputType.kPassword, TInputType.kNumber, TInputType.kFile: Style.SetIgnoresOverflowForBaseline(True);
  end;
  if Style.EffectiveAppearance in [TAppearance.kCheckbox, TAppearance.kRadio] then
  begin
    Style.SetIgnoresOverflowForBaseline(True);
    Style.SetBaselineEdge(TBaselineEdge.kBorderBox);
  end;
end;

procedure AdjustStyleOfControl(Element: TElement; Style, Initial: TComputedStyle);
var
  Host: TElement;
  Part: TShadowPartElement;
begin
  case Element.HTMLTag of
    kButtonTag:
    begin
      Style.SetIgnoresOverflowForBaseline(True);
      Style.SetBaselineEdge(TBaselineEdge.kContentBox);
    end;
    kInputTag: AdjustInput(Element, Style, Initial);
    kImgTag: if Element.ShadowRoot <> nil then AdjustImageHost(Element, Style, Initial);
  end;
  if not (Element is TShadowPartElement) then Exit;
  Part := TShadowPartElement(Element);
  if Part.Part = TShadowPart.kPlain then Exit;
  Host := Element.ShadowHost;
  case Part.Part of
    TShadowPart.kSliderContainer: AdjustSliderContainer(Host, Style);
    TShadowPart.kSliderThumb: AdjustSliderThumb(TComputedStyle(Host.Style), Style);
    TShadowPart.kSpinButton: AdjustSpinButton(Style);
    TShadowPart.kSearchCancelButton: AdjustSearchCancelButton(Style);
    TShadowPart.kDateTimeEdit: AdjustDateTimeEdit(Part, Style);
    TShadowPart.kProgressPart:
      if TComputedStyle(Host.Style).EffectiveAppearance <> TAppearance.kNoAppearance then
        Style.SetDisplay(TDisplay.kNone);
    TShadowPart.kAltTextContainer: AdjustAltText(Part.HostData, Element.GetDocument.InQuirksMode, Style);
    TShadowPart.kAltTextImage: AdjustAltTextIcon(Part.HostData, Style);
  end;
end;

end.
