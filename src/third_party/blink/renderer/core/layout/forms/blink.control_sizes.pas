{ blink.control_sizes - how large a control is if nobody says so, which does not depend on what is in it. After
  Chromium 150's third_party/blink/renderer/core/layout/layout_box.cc (the DefaultIntrinsicContent... functions),
  layout/forms/layout_text_control.*, layout/layout_theme*.cc and html/forms/number_input_type.cc. Copyright (C)
  2003-2010 Apple Inc., 1999 Lars Knoll, 2005 Allan Sandfeld Jensen, 2008-2025 The Chromium Authors and others. Pascal
  version copyright (c) 2026 telperion2025. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and LICENSE.

  What is different here: a bar to scroll with is always 15 pixels wide where it counts. }
unit blink.control_sizes;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses blink.layout_unit, blink.layout_object;

{ of the content. kIndefiniteSize if it depends on that. Inline_: along the lines. In a list to choose from it
  depends on how high its items are, which counts only if ChildrenAreLaidOut }
function DefaultIntrinsicContentSize(Box: TLayoutBox; Inline_: Boolean; ChildrenAreLaidOut: Boolean = False):
  TLayoutUnit;

implementation

uses
  Math, blink.length, blink.computed_style_constants, blink.atomic_string, blink.dom, blink.qualified_name,
  blink.string_functions,
  blink.css_value_keywords, blink.computed_style, blink.simple_font_data, blink.font, blink.writing_mode,
  blink.html_parser_idioms, blink.form_state, blink.shadow_elements, blink.shadow_trees, blink.layout_style,
  blink.layout_geometry, blink.constraint_space, blink.length_utils, blink.text_utils, blink.block_node;

type
  Kw = TCSSValueID;

const
  kScrollbarThickness = 15;

{ percentages count as nothing }
function BorderPaddingOf(Box: TLayoutBox): TBoxStrut;
begin
  Result := ComputeBordersForInline(Box.Style) + ComputePadding(TConstraintSpace.Create(Box.Style.GetWritingMode,
    Box.Style.GetWritingDirection, True), Box.Style);
end;

function CeilOf(const Value: Single): TLayoutUnit;
begin
  Result := LayoutUnit(Ceil(Value));
end;

{ of cols, rows and size. Default if it is missing, wrong or 0 }
function PositiveAttribute(Element: TElement; Attr: THTMLAttr; Default: LongInt): LongInt;
var Value: LongWord;
begin
  if ParseHTMLNonNegativeInteger(Element.GetAttribute(TQualifiedName(Attr)).Text, Value) and (Value > 0) and
    (Value <= High(LongInt)) then Result := Value
  else Result := Default;
end;

{ --- text --- }

{ some fonts say something wrong }
function HasValidAvgCharWidth(Font: TFont): Boolean;
const
  kWrong: array[0..34] of UnicodeString = (
    'American Typewriter', 'Arial Hebrew', 'Chalkboard', 'Cochin', 'Corsiva Hebrew', 'Courier', 'Euphemia UCAS',
    'Geneva', 'Gill Sans', 'Hei', 'Helvetica', 'Hoefler Text', 'InaiMathi', 'Kai', 'Lucida Grande', 'Marker Felt',
    'Monaco', 'Mshtakan', 'New Peninim MT', 'Osaka', 'Raanana', 'STHeiti', 'Symbol', 'Times', 'Apple Braille',
    'Apple LiGothic', 'Apple LiSung', 'Apple Symbols', 'AppleGothic', 'AppleMyungjo', '#GungSeo', '#HeadLineA',
    '#PCMyungjo', '#PilGi', '');
var
  Primary: TSimpleFontData;
  Family, Name: UnicodeString;
begin
  Primary := Font.PrimaryFont;
  if Primary = nil then Exit(False);
  { some fonts for Chinese and Japanese give the width of one of their own characters }
  if Primary.AvgCharWidth > Primary.FontMetrics.ZeroWidth * 1.7 then Exit(False);
  Family := Primary.PlatformData.FontFamilyName;
  for Name in kWrong do
    if Family = Name then Exit(False);
  Result := True;
end;

function AvgCharWidthOf(Style: TComputedStyle): Single;
begin
  if HasValidAvgCharWidth(Style.Font) then
  begin
    Result := Style.Font.PrimaryFont.AvgCharWidth;
    Result := Max(Result, Floor(Result + 0.5));
  end
  else Result := ComputeTextWidth('0', Style);
end;

{ as many characters as the longest number that may be there. False if anything may }
function LengthOfNumbers(Input: TElement; out Count: LongInt): Boolean;
var Before, After: LongInt;

  procedure Consider(Text: UnicodeString);
  var
    I, Digits, Exponent, Sign, Whole: LongInt;
    IsAfterPoint: Boolean;
  begin
    Exponent := 0;
    I := Pos('e', ToAsciiLowerString(Text));
    if I > 0 then
    begin
      Val(string(System.Copy(Text, I + 1, MaxInt)), Exponent, Digits);
      SetLength(Text, I - 1);
    end;
    Sign := 0;
    Digits := 0;
    IsAfterPoint := False;
    for I := 1 to Length(Text) do
      case Text[I] of
        '-': Sign := 1;
        '.': IsAfterPoint := True;
        '0'..'9':
        begin
          if IsAfterPoint then Dec(Exponent);
          { zeros at the beginning do not count }
          if (Text[I] <> '0') or (Digits > 0) then Inc(Digits);
        end;
      end;
    if Digits = 0 then Digits := 1;
    Whole := Exponent + Digits;
    if Exponent >= 0 then Before := Max(Before, Sign + Digits)
    else if Whole > 0 then
    begin
      Before := Max(Before, Sign + Whole);
      After := Max(After, -Exponent);
    end
    else
    begin
      Before := Max(Before, Sign + 1);
      After := Max(After, -Whole + Digits);
    end;
  end;

var
  Least, Most, Step: UnicodeString;
  Value: Double;
begin
  Step := Input.GetAttribute(TQualifiedName(kStepAttr)).Text;
  if ToAsciiLowerString(Step) = 'any' then Exit(False);
  Least := Input.GetAttribute(TQualifiedName(kMinAttr)).Text;
  Most := Input.GetAttribute(TQualifiedName(kMaxAttr)).Text;
  if not ParseNumber(Least, Value) or not ParseNumber(Most, Value) then Exit(False);
  if not ParseNumber(Step, Value) then Step := '1';
  Before := 0;
  After := 0;
  Consider(Least);
  Consider(Most);
  Consider(Step);
  Count := Before + After;
  if After > 0 then Inc(Count);
  Result := True;
end;

function InlineSizeOfTextField(Input: TElement; Box: TLayoutBox): TLayoutUnit;
var
  Count: LongInt;
  CharWidth, Width: Single;
  HasLimits: Boolean;
  Spin: TElement;
  SpinBox: TLayoutBox;
  SpinWidth: TLength;
begin
  HasLimits := (GetInputType(Input) = TInputType.kNumber) and LengthOfNumbers(Input, Count);
  if not HasLimits then
    if GetInputType(Input) = TInputType.kNumber then Count := 20
    else Count := PositiveAttribute(Input, kSizeAttr, 20);
  CharWidth := AvgCharWidthOf(Box.Style);
  Width := CharWidth * Count;
  if HasValidAvgCharWidth(Box.Style.Font) then
    Width := Width + Max(0, Box.Style.Font.PrimaryFont.MaxCharWidth - CharWidth);
  Result := CeilOf(Width);
  if not HasLimits then Exit;
  Spin := FindShadowPart(Input, TShadowPart.kSpinButton);
  if (Spin = nil) or (Spin.LayoutObject = nil) then Exit;
  SpinBox := TLayoutBox(Spin.LayoutObject);
  SpinWidth := SpinBox.Style.LogicalWidth;
  Result := Result + BorderPaddingOf(SpinBox).InlineSum;
  if SpinWidth.IsPercent then
  begin
    if SpinWidth.Percent <> 100 then
      Result := Result + LayoutUnit(Result.ToFloat * SpinWidth.Percent / (100 - SpinWidth.Percent));
  end
  else if SpinWidth.IsFixed then Result := Result + LayoutUnit(SpinWidth.Pixels);
end;

function BlockSizeOfTextField(Input: TElement; Box: TLayoutBox): TLayoutUnit;
var Editor: TElement;
begin
  Editor := InnerEditorOf(Input);
  if (Editor <> nil) and (Editor.LayoutObject <> nil) then Box := TLayoutBox(Editor.LayoutObject);
  Result := Box.FirstLineStyle.ComputedLineHeight;
end;

function InlineSizeOfTextArea(Area: TElement; Box: TLayoutBox): TLayoutUnit;
begin
  Result := CeilOf(AvgCharWidthOf(Box.Style) * PositiveAttribute(Area, kColsAttr, 20));
  if (Box.Style.OverflowBlockDirection = Kw.kScroll) or (Box.Style.OverflowBlockDirection = Kw.kAuto) then
    Result := Result + kScrollbarThickness;
end;

function BlockSizeOfTextArea(Area: TElement; Box: TLayoutBox): TLayoutUnit;
var
  Editor: TElement;
  Which: TLayoutObject;
begin
  Which := Box;
  Editor := InnerEditorOf(Area);
  if (Editor <> nil) and (Editor.LayoutObject <> nil) then
  begin
    Which := LayoutObjectOf(Editor);
    if (Which.FirstChild <> nil) and Which.FirstChild.IsBox then Which := Which.FirstChild;
  end;
  Result := Which.FirstLineStyle.ComputedLineHeight * PositiveAttribute(Area, kRowsAttr, 2);
  if Box.Style.OverflowInlineDirection = Kw.kScroll then Result := Result + kScrollbarThickness;
end;

{ --- files and sliders --- }

function InlineSizeOfFile(Input: TElement; Box: TLayoutBox): TLayoutUnit;
const
  kDefaultWidthNumChars = 34;
  kAfterButtonSpacing = 4;
var
  Width: Single;
  Button: TElement;
  ButtonBox: TLayoutBox;
  Mode: TWritingMode;
begin
  Width := ComputeTextWidth('No file chosen', Box.Style);
  Button := NextElement(Input.ShadowRoot, Input.ShadowRoot);
  if (Button <> nil) and (Button.LayoutObject <> nil) then
  begin
    ButtonBox := TLayoutBox(Button.LayoutObject);
    Mode := ButtonBox.Style.GetWritingMode;
    Width := Width + kAfterButtonSpacing * Box.Style.EffectiveZoom + ComputeMinMaxSizes(ButtonBox, Mode,
      TSizeType.kIntrinsic, TConstraintSpace.Create(Mode, ButtonBox.Style.GetWritingDirection, True)).Sizes.MaxSize.
      ToFloat;
  end;
  Result := CeilOf(Max(kDefaultWidthNumChars * ComputeTextWidth('0', Box.Style), Width));
end;

function LengthOfSlider(Box: TLayoutBox): TLayoutUnit;
const kDefaultTrackLength = 129;
begin
  Result := LayoutUnit(kDefaultTrackLength * Box.Style.EffectiveZoom);
end;

{ --- lists to choose from --- }

function HeightOfFont(Box: TLayoutBox): LongInt;
begin
  if Box.Style.Font.PrimaryFont = nil then Result := 0
  else Result := Box.Style.Font.PrimaryFont.FontMetrics.Height;
end;

{ the highest item counts for all }
function BlockSizeOfItems(Select: TElement; Box: TLayoutBox): TLayoutUnit;
var
  Element, Shown: TElement;
  Node: TNode;
  Size: TPhysicalSize;
  ItemSize: TLayoutUnit;
  HasItems: Boolean;
begin
  Result := LayoutUnit(0);
  HasItems := False;
  Node := Select.FirstChild;
  if Box.ShouldApplySizeContainment then Node := nil;
  while Node <> nil do
  begin
    if not Node.IsElementNode then
    begin
      Node := NextNode(Node, Select);
      Continue;
    end;
    Element := TElement(Node);
    if Element.HTMLTag in [kOptionTag, kOptgroupTag, kHrTag] then
    begin
      HasItems := True;
      Shown := Element;
      { its label }
      if Element.HTMLTag = kOptgroupTag then Shown := NextElement(Element.ShadowRoot, Element.ShadowRoot);
      ItemSize := LayoutUnit(HeightOfFont(Box) + 1);
      if (Shown.LayoutObject <> nil) and LayoutObjectOf(Shown).IsBox then
      begin
        Size := LaidOutSizeOf(TLayoutBox(Shown.LayoutObject));
        if Box.Style.IsHorizontalWritingMode then ItemSize := Size.Height else ItemSize := Size.Width;
      end;
      Result := MaxUnit(Result, ItemSize);
    end;
    if Element.HTMLTag = kSelectTag then Node := NextNodeSkippingChildren(Node, Select)
    else Node := NextNode(Node, Select);
  end;
  if not HasItems then Result := LayoutUnit(HeightOfFont(Box) + 1);
end;

function InlineSizeOfMenuList(Select: TElement; Box: TLayoutBox): TLayoutUnit;
const
  kPaddingStart = 4;
  kPaddingEnd = 1;
var
  Style: TComputedStyle;
  Option, Around: TElement;
  Text: UnicodeString;
  Width: Single;
  Count: LongInt;
begin
  Style := Box.Style;
  Width := 0;
  Count := 0;
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    Inc(Count);
    if not Box.ShouldApplySizeContainment then
    begin
      Text := OptionLabel(Option);
      Around := Option.ParentElement;
      while (Around <> Select) and (Around.HTMLTag <> kOptgroupTag) do Around := Around.ParentElement;
      if Around <> Select then Text := '    ' + Text;
      Width := Max(Width, ComputeTextWidth(TLayoutText.TransformText(Style, Text, #0), Style));
    end;
    Option := NextOption(Option, Select);
  end;
  if Select.HasAttribute(TQualifiedName(kMultipleAttr)) then
  begin
    Str(Count, Text);
    Width := Max(Width, ComputeTextWidth(Text + ' selected', Style));
  end;
  Result := CeilOf(Width);
  if Style.EffectiveAppearance <> TAppearance.kNoAppearance then
    Result := Result + LayoutUnit(Trunc(kPaddingStart * Style.EffectiveZoom) +
      Trunc(kPaddingEnd * Style.EffectiveZoom + kScrollbarThickness * Max(Style.EffectiveZoom, 1)));
end;

function BlockSizeOfMenuList(Select: TElement; Box: TLayoutBox): TLayoutUnit;
var Inner: TElement;
begin
  if Box.Style.EffectiveAppearance = TAppearance.kNoAppearance then Exit(kIndefiniteSize);
  Result := LayoutUnit(HeightOfFont(Box));
  Inner := FindShadowPart(Select, TShadowPart.kMenuListInner);
  if (Inner <> nil) and (Inner.LayoutObject <> nil) then
    Result := Result + BorderPaddingOf(TLayoutBox(Inner.LayoutObject)).BlockSum
  else Result := Result + LayoutUnit(2 * Trunc(Box.Style.EffectiveZoom));
end;

{ --- all --- }

function DefaultIntrinsicContentSize(Box: TLayoutBox; Inline_: Boolean; ChildrenAreLaidOut: Boolean): TLayoutUnit;
const kSizeOfCheckbox = 13;
var
  Element: TElement;
  IsFixed: Boolean;
begin
  Result := kIndefiniteSize;
  Element := Box.Element;
  if (Element = nil) or Box.IsPseudoElement then Exit;
  IsFixed := Box.Style.FieldSizing = Kw.kFixed;
  if (not Inline_ or (Element.HTMLTag = kInputTag)) and
    (Box.Style.EffectiveAppearance in [TAppearance.kCheckbox, TAppearance.kRadio]) then
    Exit(LayoutUnit(kSizeOfCheckbox * Box.Style.EffectiveZoom));
  if ShadowPartOf(Element) = TShadowPart.kSliderContainer then
  begin
    if Inline_ then Result := LengthOfSlider(Box);
    Exit;
  end;
  case Element.HTMLTag of
    kSelectTag:
      if not IsFixed or (Box.Style.EffectiveAppearance = TAppearance.kBaseSelect) then Exit
      else if IsMenuList(Element) then
        if Inline_ then Result := InlineSizeOfMenuList(Element, Box) else Result := BlockSizeOfMenuList(Element, Box)
      else if not Inline_ and ChildrenAreLaidOut then
        Result := BlockSizeOfItems(Element, Box) * PositiveAttribute(Element, kSizeAttr, 4);
    kInputTag:
      if GetInputType(Element) = TInputType.kRange then
      begin
        if Inline_ then Result := LengthOfSlider(Box);
      end
      else if not IsFixed then Exit
      else if IsTextField(Element) then
        if Inline_ then Result := InlineSizeOfTextField(Element, Box) else Result := BlockSizeOfTextField(Element, Box)
      else if Inline_ and (GetInputType(Element) = TInputType.kFile) then Result := InlineSizeOfFile(Element, Box);
    kTextareaTag:
      if not IsFixed then Exit
      else if Inline_ then Result := InlineSizeOfTextArea(Element, Box)
      else Result := BlockSizeOfTextArea(Element, Box);
  end;
end;

end.
