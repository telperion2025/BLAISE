{ blink.presentation_attributes - what older attributes such as bgcolor, align
  and width say about the look of an element, as declarations that count less
  than those of the page's style sheets. After the functions
  CollectStyleForPresentationAttribute of Chromium 150's
  third_party/blink/renderer/core/dom/element.cc, core/html/html_*_element.cc,
  core/html/forms/html_*_element.cc, core/html/media/html_video_element.cc,
  core/html/canvas/html_canvas_element.cc, core/svg/svg_element.cc and
  core/mathml/mathml_element.cc. Copyright (C) 1999-2001 Lars Knoll, Antti
  Koivisto, Dirk Mueller, Simon Hausmann and others, (C) 2003-2014 Apple Inc.,
  (C) 2014-2025 The Chromium Authors.

  This library is free software; you can redistribute it and/or modify it under
  the terms of the GNU Library General Public License as published by the Free
  Software Foundation; either version 2 of the License, or (at your option) any
  later version. It comes without any warranty. See licences/LGPL-2.txt.

  Pascal version copyright (c) 2026 Andrew Christison, under the same licence.

  What is different here:
  - All elements are together, and what an element says is worked out from its
    attributes whenever it is asked for.
  - The size of the source that a picture was taken from does not count yet.
  - transform and d of SVG are not here yet. }
unit blink.presentation_attributes;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.color, blink.dom, blink.css_parser_context, blink.css_property_value_set;

{ nil if it has none. Context is that of the document }
function PresentationAttributeStyle(Element: TElement; Context: TCSSParserContext): TCSSPropertyValueSet;
{ what a table says about its borders and those of its cells. nil if it says nothing }
function AdditionalPresentationAttributeStyle(Element: TElement): TCSSPropertyValueSet;
{ the size that a source element gives to the img of its picture. nil if it says nothing }
function SizeStyleOfSource(Source: TElement): TCSSPropertyValueSet;
{ is its direction that of its text? }
function HasDirectionAuto(Element: TElement): Boolean;
{ as bgcolor and its like read it: nearly any text is a colour }
function ParseLegacyColor(const Text: UnicodeString; out Color: TColor): Boolean;

implementation

uses
  blink.heap, blink.vector, blink.atomic_string, blink.string_view, blink.string_functions, blink.qualified_name, blink.attribute,
  blink.css_value_keywords, blink.css_property_names, blink.css_unit_type, blink.css_value,
  blink.css_primitive_value, blink.css_values, blink.css_color_value, blink.css_image_values, blink.css_markup,
  blink.css_property_value, blink.css_parser_mode, blink.css_tokenizer, blink.css_property_parser,
  blink.css_unparsed_values, blink.css_parsing_utils, blink.html_parser_idioms, blink.form_state,
  blink.css_path_values, blink.svg_path, blink.svg_transform_list;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

  { Collects for one element what its attributes say, such as bgcolor and align, as if it stood in a style sheet. Rules
    of a style sheet go before it. }
  TCollector = record
    Element: TElement;
    Context: TCSSParserContext;
    Style: TCSSPropertyValues;
    procedure AddKeyword(ID: TCSSPropertyID; Word: TCSSValueID);
    procedure AddKeywords(const Properties: array of TCSSPropertyID; Word: TCSSValueID);
    procedure AddNumber(ID: TCSSPropertyID; Value: Double; UnitType: TUnitType = TUnitType.kPixels);
    { as if Text stood in a style sheet }
    procedure AddText(ID: TCSSPropertyID; const Text: UnicodeString);
    procedure AddLength(ID: TCSSPropertyID; const Text: UnicodeString; AllowPercentage: Boolean = True;
      AllowZero: Boolean = True);
    procedure AddColor(const Properties: array of TCSSPropertyID; const Text: UnicodeString);
    procedure AddBackgroundImage(const Text: UnicodeString);
    procedure AddCounterStyle(const Name: UnicodeString);
    { of a picture, and of what is like one }
    procedure AddAlignment(const Text: UnicodeString);
    procedure AddBorder(const Text: UnicodeString);
    procedure AddAspectRatio(Width, Height: Double);
    { by width and height, if there are both }
    procedure AddAspectRatioOfAttributes;
    { of a block and of parts of a table: that of blocks in it too }
    function AddBlockAlignment(const Text: UnicodeString): Boolean;
    procedure AddLocale(const Text: UnicodeString);

    procedure CollectGlobal(const Attr: TAttribute);
    procedure CollectImage(const Attr: TAttribute; HasAspectRatio: Boolean);
    procedure CollectPlugin(const Attr: TAttribute);
    procedure CollectInput(const Attr: TAttribute);
    procedure CollectRule(const Attr: TAttribute);
    procedure CollectFont(const Attr: TAttribute);
    procedure CollectListType(const Text: UnicodeString; IsItem: Boolean);
    procedure CollectTable(const Attr: TAttribute);
    procedure CollectTablePart(const Attr: TAttribute);
    procedure CollectTextArea(const Attr: TAttribute);
    procedure CollectHTML(const Attr: TAttribute);
    procedure CollectSVG(const Attr: TAttribute);
    procedure CollectMathML(const Attr: TAttribute);
  end;

const
  kBorderWidths: array[0..3] of TCSSPropertyID = (TCSSPropertyID.kBorderTopWidth, TCSSPropertyID.kBorderBottomWidth,
    TCSSPropertyID.kBorderLeftWidth, TCSSPropertyID.kBorderRightWidth);
  kBorderStyles: array[0..3] of TCSSPropertyID = (TCSSPropertyID.kBorderTopStyle, TCSSPropertyID.kBorderBottomStyle,
    TCSSPropertyID.kBorderLeftStyle, TCSSPropertyID.kBorderRightStyle);
  kBorderColors: array[0..3] of TCSSPropertyID = (TCSSPropertyID.kBorderLeftColor, TCSSPropertyID.kBorderRightColor,
    TCSSPropertyID.kBorderBottomColor, TCSSPropertyID.kBorderTopColor);
  kPaddings: array[0..3] of TCSSPropertyID = (TCSSPropertyID.kPaddingTop, TCSSPropertyID.kPaddingRight,
    TCSSPropertyID.kPaddingBottom, TCSSPropertyID.kPaddingLeft);

function Same(const A, B: UnicodeString): Boolean; inline;
begin
  Result := EqualIgnoringAsciiCase(A, B);
end;

{ a number, or 0 }
function LooseInteger(const Text: UnicodeString): LongInt;
begin
  if not ParseHTMLInteger(Text, Result) then Result := 0;
end;

procedure TCollector.AddKeyword(ID: TCSSPropertyID; Word: TCSSValueID);
begin
  Style.Add(ID, TCSSIdentifierValue.Create(Word));
end;

procedure TCollector.AddKeywords(const Properties: array of TCSSPropertyID; Word: TCSSValueID);
var ID: TCSSPropertyID;
begin
  for ID in Properties do AddKeyword(ID, Word);
end;

procedure TCollector.AddNumber(ID: TCSSPropertyID; Value: Double; UnitType: TUnitType);
begin
  Style.Add(ID, TCSSNumericLiteralValue.Create(Value, UnitType));
end;

procedure TCollector.AddText(ID: TCSSPropertyID; const Text: UnicodeString);
var Stream: TCSSParserTokenStream;
begin
  if Text = '' then Exit;
  Stream.Init(Text);
  ParsePropertyValue(ID, False, Stream, Context, Style);
end;

procedure TCollector.AddLength(ID: TCSSPropertyID; const Text: UnicodeString; AllowPercentage, AllowZero: Boolean);
var Dimension: THTMLDimension;
begin
  if not ParseDimensionValue(Text, Dimension) then Exit;
  if (Dimension.Value = 0) and not AllowZero then Exit;
  case Dimension.Kind of
    THTMLDimensionType.kAbsolute: AddNumber(ID, Dimension.Value);
    THTMLDimensionType.kPercentage: if AllowPercentage then AddNumber(ID, Dimension.Value, TUnitType.kPercentage);
  end;
end;

{ Any other letter counts as a 0, the text is cut in three equal parts, and of each the first two digits that matter are
  taken. So even "chucknorris" is a colour. }
function LegacyColor(const Text: UnicodeString): TColor;
const kMaxLength = 128;
var
  Digits: UnicodeString;
  I: SizeInt;
  Size, Window, Red, Green, Blue: LongInt;

  function Component(Place: LongInt): LongInt;
  begin
    Result := ToAsciiHexValue(Digits[Place + 1]) * 16 + ToAsciiHexValue(Digits[Place + 2]);
  end;

begin
  Digits := '';
  I := 1;
  if Text[1] = '#' then I := 2;
  while (I <= Length(Text)) and (Length(Digits) < kMaxLength) do
  begin
    if IsAsciiHexDigit(Text[I]) then Digits := Digits + Text[I] else Digits := Digits + '0';
    Inc(I);
  end;
  if Digits = '' then Exit(TColor.FromRGB(0, 0, 0));
  Digits := Digits + '00';
  if Length(Digits) < 6 then
    Exit(TColor.FromRGB(ToAsciiHexValue(Digits[1]), ToAsciiHexValue(Digits[2]), ToAsciiHexValue(Digits[3])));
  Size := Length(Digits) div 3;
  Window := Size;
  if Window > 8 then Window := 8;
  Red := Size - Window;
  Green := Size * 2 - Window;
  Blue := Size * 3 - Window;
  while (Digits[Red + 1] = '0') and (Digits[Green + 1] = '0') and (Digits[Blue + 1] = '0') and (Size - Red > 2) do
  begin
    Inc(Red);
    Inc(Green);
    Inc(Blue);
  end;
  Result := TColor.FromRGB(Component(Red), Component(Green), Component(Blue));
end;

{ The colour of an attribute such as bgcolor. The usual ones with a # and the names are tried first. }
function ParseLegacyColor(const Text: UnicodeString; out Color: TColor): Boolean;
var Name: UnicodeString;
begin
  Name := StripLeadingAndTrailingHTMLSpaces(Text);
  if Same(Name, 'transparent') or (Text = '') then Exit(False);
  { of spaces alone comes black }
  if Name = '' then Name := '#';
  Result := True;
  if ((Length(Name) = 4) or (Length(Name) = 7)) and (Name[1] = '#') and
    TColor.ParseHexColor(TStringView.Create(Name).Substring(1), Color) then Exit;
  if not Color.SetNamedColor(TStringView.Create(Name)) then Color := LegacyColor(Name);
end;

procedure TCollector.AddColor(const Properties: array of TCSSPropertyID; const Text: UnicodeString);
var
  Color: TColor;
  ID: TCSSPropertyID;
begin
  if not ParseLegacyColor(Text, Color) then Exit;
  for ID in Properties do Style.Add(ID, TCSSColor.Create(Color));
end;


procedure TCollector.AddBackgroundImage(const Text: UnicodeString);
var
  Url: UnicodeString;
begin
  Url := StripLeadingAndTrailingHTMLSpaces(Text);
  if Url = '' then Exit;
  Style.Add(P.kBackgroundImage, TCSSImageValue.Create(CollectUrlData(Url, Default(TCSSUrlRequestModifiers), Context)));
end;

procedure TCollector.AddCounterStyle(const Name: UnicodeString);
begin
  Style.Add(P.kListStyleType, TCSSCustomIdentValue.Create(TAtomicString.Create(Name)));
end;

procedure TCollector.AddAlignment(const Text: UnicodeString);
var FloatWord, Vertical: TCSSValueID;
begin
  FloatWord := Kw.kInvalid;
  Vertical := Kw.kInvalid;
  if Same(Text, 'absmiddle') or Same(Text, 'abscenter') or Same(Text, 'center') then Vertical := Kw.kMiddle
  else if Same(Text, 'absbottom') then Vertical := Kw.kBottom
  else if Same(Text, 'left') then
  begin
    FloatWord := Kw.kLeft;
    Vertical := Kw.kTop;
  end
  else if Same(Text, 'right') then
  begin
    FloatWord := Kw.kRight;
    Vertical := Kw.kTop;
  end
  else if Same(Text, 'top') then Vertical := Kw.kTop
  else if Same(Text, 'middle') then Vertical := Kw.kWebkitBaselineMiddle
  else if Same(Text, 'bottom') then Vertical := Kw.kBaseline
  else if Same(Text, 'texttop') then Vertical := Kw.kTextTop;
  if FloatWord <> Kw.kInvalid then AddKeyword(P.kFloat, FloatWord);
  if Vertical <> Kw.kInvalid then AddKeyword(P.kVerticalAlign, Vertical);
end;

{ border="" of a table is as border="1" }
function ParseBorderWidth(Element: TElement; const Text: UnicodeString): LongWord;
begin
  if not ParseHTMLNonNegativeInteger(Text, Result) and (Element.HTMLTag = kTableTag) then Result := 1;
end;

procedure TCollector.AddBorder(const Text: UnicodeString);
var
  Width: LongWord;
  ID: TCSSPropertyID;
begin
  Width := ParseBorderWidth(Element, Text);
  for ID in kBorderWidths do AddNumber(ID, Width);
  AddKeywords(kBorderStyles, Kw.kSolid);
end;

{ "auto" says that the picture's own ratio counts as soon as it is loaded. Until then this keeps the room for it. }
procedure TCollector.AddAspectRatio(Width, Height: Double);
var List: TCSSValueList;
begin
  List := TCSSValueList.CreateSpaceSeparated;
  List.Append(TCSSIdentifierValue.Create(Kw.kAuto));
  List.Append(TCSSRatioValue.Create(TCSSNumericLiteralValue.Create(Width, TUnitType.kNumber),
    TCSSNumericLiteralValue.Create(Height, TUnitType.kNumber)));
  Style.Add(P.kAspectRatio, List);
end;

procedure TCollector.AddAspectRatioOfAttributes;
var
  Width, Height: PAttribute;
  WidthValue, HeightValue: THTMLDimension;
begin
  Width := Element.AttributeItem(kWidthAttr);
  Height := Element.AttributeItem(kHeightAttr);
  if (Width = nil) or (Height = nil) then Exit;
  if not ParseDimensionValue(UnicodeString(Width.Value), WidthValue) or
    (WidthValue.Kind <> THTMLDimensionType.kAbsolute) then Exit;
  if not ParseDimensionValue(UnicodeString(Height.Value), HeightValue) or
    (HeightValue.Kind <> THTMLDimensionType.kAbsolute) then Exit;
  AddAspectRatio(WidthValue.Value, HeightValue.Value);
end;

function TCollector.AddBlockAlignment(const Text: UnicodeString): Boolean;
begin
  Result := True;
  if Same(Text, 'middle') or Same(Text, 'center') then AddKeyword(P.kTextAlign, Kw.kWebkitCenter)
  else if Same(Text, 'left') then AddKeyword(P.kTextAlign, Kw.kWebkitLeft)
  else if Same(Text, 'right') then AddKeyword(P.kTextAlign, Kw.kWebkitRight)
  else Result := False;
end;

procedure TCollector.AddLocale(const Text: UnicodeString);
begin
  if Text = '' then AddKeyword(P.kWebkitLocale, Kw.kAuto)
  else AddText(P.kWebkitLocale, SerializeString(Text));
end;

{ --- each kind of element }

{ Attributes that every element has. }
procedure TCollector.CollectGlobal(const Attr: TAttribute);
var Text: UnicodeString;
begin
  Text := UnicodeString(Attr.Value);
  if Attr.Name.Matches(kXMLLangAttr) then
  begin
    AddLocale(Text);
    Exit;
  end;
  case Attr.Name.Impl.HTMLAttr of
    kAlignAttr:
      if Same(Text, 'middle') then AddKeyword(P.kTextAlign, Kw.kCenter) else AddText(P.kTextAlign, Text);
    kContenteditableAttr:
      if (Text = '') or Same(Text, 'true') or Same(Text, 'plaintext-only') then
      begin
        if Same(Text, 'plaintext-only') then AddKeyword(P.kWebkitUserModify, Kw.kReadWritePlaintextOnly)
        else AddKeyword(P.kWebkitUserModify, Kw.kReadWrite);
        AddKeyword(P.kOverflowWrap, Kw.kBreakWord);
        AddKeyword(P.kWebkitLineBreak, Kw.kAfterWhiteSpace);
      end
      else if Same(Text, 'false') then AddKeyword(P.kWebkitUserModify, Kw.kReadOnly);
    kHiddenAttr:
      if Same(Text, 'until-found') then AddKeyword(P.kContentVisibility, Kw.kHidden)
      else AddKeyword(P.kDisplay, Kw.kNone);
    kDraggableAttr:
      if Same(Text, 'true') then
      begin
        AddKeyword(P.kWebkitUserDrag, Kw.kElement);
        AddKeyword(P.kUserSelect, Kw.kNone);
      end
      else if Same(Text, 'false') then AddKeyword(P.kWebkitUserDrag, Kw.kNone);
    kDirAttr:
      if Same(Text, 'auto') then
      begin
        if not (Element.HTMLTag in [kBdoTag, kTextareaTag, kPreTag]) then
          if (Element.HTMLTag = kInputTag) and (GetInputType(Element) in [TInputType.kSearch, TInputType.kTel,
            TInputType.kUrl, TInputType.kEmail]) then AddKeyword(P.kUnicodeBidi, Kw.kPlaintext)
          else AddKeyword(P.kUnicodeBidi, Kw.kIsolate);
      end
      else if Same(Text, 'ltr') then AddKeyword(P.kDirection, Kw.kLtr)
      else if Same(Text, 'rtl') then AddKeyword(P.kDirection, Kw.kRtl)
      else if Element.HTMLTag = kBodyTag then AddKeyword(P.kDirection, Kw.kLtr);
    kLangAttr: if not Element.HasAttribute(kXMLLangAttr) then AddLocale(Text);
  end;
end;

procedure TCollector.CollectImage(const Attr: TAttribute; HasAspectRatio: Boolean);
var Text: UnicodeString;
begin
  Text := UnicodeString(Attr.Value);
  case Attr.Name.Impl.HTMLAttr of
    kWidthAttr:
      begin
        AddLength(P.kWidth, Text);
        if HasAspectRatio then AddAspectRatioOfAttributes;
      end;
    kHeightAttr:
      begin
        AddLength(P.kHeight, Text);
        if HasAspectRatio then AddAspectRatioOfAttributes;
      end;
    kBorderAttr: AddBorder(Text);
    kVspaceAttr:
      begin
        AddLength(P.kMarginTop, Text);
        AddLength(P.kMarginBottom, Text);
      end;
    kHspaceAttr:
      begin
        AddLength(P.kMarginLeft, Text);
        AddLength(P.kMarginRight, Text);
      end;
    kAlignAttr: AddAlignment(Text);
    else CollectGlobal(Attr);
  end;
end;

{ An <embed> or an <object>. }
procedure TCollector.CollectPlugin(const Attr: TAttribute);
begin
  case Attr.Name.Impl.HTMLAttr of
    kBorderAttr: if Element.HTMLTag = kObjectTag then CollectImage(Attr, False) else CollectGlobal(Attr);
    kHiddenAttr:
      if Element.HTMLTag = kEmbedTag then
      begin
        AddNumber(P.kWidth, 0);
        AddNumber(P.kHeight, 0);
      end
      else CollectGlobal(Attr);
    else CollectImage(Attr, False);
  end;
end;

{ type=image is like an <img>. }
procedure TCollector.CollectInput(const Attr: TAttribute);
var IsImage: Boolean;
begin
  IsImage := GetInputType(Element) = TInputType.kImage;
  case Attr.Name.Impl.HTMLAttr of
    kAlignAttr, kWidthAttr, kHeightAttr: if IsImage then CollectImage(Attr, True);
    kBorderAttr: if IsImage then AddBorder(UnicodeString(Attr.Value));
    else CollectImage(Attr, False);
  end;
end;

{ A <hr>. It is drawn as the border of an empty box, so its height is without the two lines of that. }
procedure TCollector.CollectRule(const Attr: TAttribute);
const kGray = 128;
var
  Text: UnicodeString;
  Size: LongInt;
  ID: TCSSPropertyID;
  Color: TCSSColor;
begin
  Text := UnicodeString(Attr.Value);
  case Attr.Name.Impl.HTMLAttr of
    kAlignAttr:
      begin
        if Same(Text, 'left') then AddNumber(P.kMarginLeft, 0) else AddKeyword(P.kMarginLeft, Kw.kAuto);
        if Same(Text, 'right') then AddNumber(P.kMarginRight, 0) else AddKeyword(P.kMarginRight, Kw.kAuto);
      end;
    kWidthAttr: AddLength(P.kWidth, Text);
    kColorAttr:
      begin
        AddKeywords(kBorderStyles, Kw.kSolid);
        AddColor(kBorderColors, Text);
        AddColor([P.kBackgroundColor], Text);
      end;
    kNoshadeAttr:
      if not Element.HasAttribute(kColorAttr) then
      begin
        AddKeywords(kBorderStyles, Kw.kSolid);
        Color := TCSSColor.Create(TColor.FromRGB(kGray, kGray, kGray));
        for ID in kBorderColors do Style.Add(ID, Color);
        Style.Add(P.kBackgroundColor, Color);
      end;
    kSizeAttr:
      begin
        Size := LooseInteger(Text);
        if Size <= 1 then AddNumber(P.kBorderBottomWidth, 0) else AddNumber(P.kHeight, Size - 2);
      end;
    else CollectGlobal(Attr);
  end;
end;

{ 1 to 7, and +1 and -1 are from 3. 0 if it is none }
function ParseFontSize(const Text: UnicodeString): LongInt;
var
  I, First: SizeInt;
  Sign: WideChar;
  Value: Int64;
begin
  I := 1;
  while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
  if I > Length(Text) then Exit(0);
  Sign := Text[I];
  if (Sign = '+') or (Sign = '-') then Inc(I);
  First := I;
  Value := 0;
  while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do
  begin
    { a number that is too large is as none }
    if Value <= High(LongInt) then Value := Value * 10 + Ord(Text[I]) - Ord('0');
    Inc(I);
  end;
  if I = First then Exit(0);
  if Value > High(LongInt) then Value := 0;
  if Sign = '+' then Value := Value + 3
  else if Sign = '-' then Value := 3 - Value;
  if Value > 7 then Value := 7;
  if Value < 1 then Value := 1;
  Result := Value;
end;

{ <font size color face>. }
procedure TCollector.CollectFont(const Attr: TAttribute);
const
  kSizes: array[1..7] of TCSSValueID = (TCSSValueID.kXSmall, TCSSValueID.kSmall, TCSSValueID.kMedium,
    TCSSValueID.kLarge, TCSSValueID.kXLarge, TCSSValueID.kXxLarge, TCSSValueID.kXxxLarge);
var
  Size: LongInt;
begin
  case Attr.Name.Impl.HTMLAttr of
    kSizeAttr:
      begin
        Size := ParseFontSize(UnicodeString(Attr.Value));
        if Size > 0 then AddKeyword(P.kFontSize, kSizes[Size]);
      end;
    kColorAttr: AddColor([P.kColor], UnicodeString(Attr.Value));
    kFaceAttr: AddText(P.kFontFamily, UnicodeString(Attr.Value));
    else CollectGlobal(Attr);
  end;
end;

{ The type of a list or of an item. In an <ol> small and capital letters are not the same. }
procedure TCollector.CollectListType(const Text: UnicodeString; IsItem: Boolean);
begin
  if (IsItem or (Element.HTMLTag = kOlTag)) and (Length(Text) = 1) then
  begin
    case Text[1] of
      'a': AddCounterStyle('lower-alpha');
      'A': AddCounterStyle('upper-alpha');
      'i': AddCounterStyle('lower-roman');
      'I': AddCounterStyle('upper-roman');
      '1': AddCounterStyle('decimal');
    end;
  end;
  if not IsItem and (Element.HTMLTag = kOlTag) then Exit;
  if Same(Text, 'disc') then AddCounterStyle('disc')
  else if Same(Text, 'circle') then AddCounterStyle('circle')
  else if Same(Text, 'square') then AddCounterStyle('square')
  else if Same(Text, 'none') then AddKeyword(P.kListStyleType, Kw.kNone);
end;

{ --- tables }

type
  TTableRules = (kUnset, kNone, kGroups, kRows, kCols, kAll);

  { what the attributes of a table say }
  TTableAttributes = record
    BorderWidth: LongWord;
    HasBorderColor: Boolean;
    HasFrame: Boolean;
    Rules: TTableRules;
    Padding: LongInt;
  end;

  TSides = record
    Top, Right, Bottom, Left: Boolean;
  end;

{ of frame="...". False if it is no word that there is }
function ParseFrame(const Text: UnicodeString; out Sides: TSides): Boolean;
begin
  Result := True;
  Sides := Default(TSides);
  if Same(Text, 'above') then Sides.Top := True
  else if Same(Text, 'below') then Sides.Bottom := True
  else if Same(Text, 'lhs') then Sides.Left := True
  else if Same(Text, 'rhs') then Sides.Right := True
  else if Same(Text, 'hsides') or Same(Text, 'vsides') or Same(Text, 'box') or Same(Text, 'border') then
  begin
    Sides.Top := not Same(Text, 'vsides');
    Sides.Bottom := Sides.Top;
    Sides.Left := not Same(Text, 'hsides');
    Sides.Right := Sides.Left;
  end
  else Result := Same(Text, 'void');
end;

{ rules="..." says where a table has lines between the cells. }
function ParseTableRules(const Text: UnicodeString): TTableRules;
begin
  if Same(Text, 'none') then Result := TTableRules.kNone
  else if Same(Text, 'groups') then Result := TTableRules.kGroups
  else if Same(Text, 'rows') then Result := TTableRules.kRows
  else if Same(Text, 'cols') then Result := TTableRules.kCols
  else if Same(Text, 'all') then Result := TTableRules.kAll
  else Result := TTableRules.kUnset;
end;

{ What the cells need to know: their lines and their padding are attributes of the table. }
function AttributesOfTable(Table: TElement): TTableAttributes;
var
  Item: PAttribute;
  Sides: TSides;
begin
  Result := Default(TTableAttributes);
  Result.Padding := 1;
  Item := Table.AttributeItem(kBorderAttr);
  if Item <> nil then Result.BorderWidth := ParseBorderWidth(Table, UnicodeString(Item.Value));
  Result.HasBorderColor := not Table.GetAttribute(TQualifiedName(kBordercolorAttr)).IsEmpty;
  Item := Table.AttributeItem(kFrameAttr);
  Result.HasFrame := (Item <> nil) and ParseFrame(UnicodeString(Item.Value), Sides);
  Item := Table.AttributeItem(kRulesAttr);
  if Item <> nil then Result.Rules := ParseTableRules(UnicodeString(Item.Value));
  Item := Table.AttributeItem(kCellpaddingAttr);
  if (Item <> nil) and not Item.Value.IsEmpty then
  begin
    Result.Padding := LooseInteger(UnicodeString(Item.Value));
    if Result.Padding < 0 then Result.Padding := 0;
    if Result.Padding > High(Word) then Result.Padding := High(Word);
  end;
end;

procedure TCollector.CollectTable(const Attr: TAttribute);
const kStyles: array[Boolean] of TCSSValueID = (TCSSValueID.kHidden, TCSSValueID.kSolid);
var
  Text: UnicodeString;
  Width: LongWord;
  ID: TCSSPropertyID;
  Sides: TSides;
begin
  Text := UnicodeString(Attr.Value);
  case Attr.Name.Impl.HTMLAttr of
    { A width of 0 counts as none. }
    kWidthAttr: AddLength(P.kWidth, Text, True, False);
    kHeightAttr: AddLength(P.kHeight, Text);
    kBorderAttr:
      begin
        Width := ParseBorderWidth(Element, Text);
        for ID in kBorderWidths do AddNumber(ID, Width);
      end;
    kBordercolorAttr: AddColor(kBorderColors, Text);
    kBgcolorAttr: AddColor([P.kBackgroundColor], Text);
    kBackgroundAttr: AddBackgroundImage(Text);
    kValignAttr: AddText(P.kVerticalAlign, Text);
    kCellspacingAttr:
      begin
        AddLength(P.kWebkitBorderHorizontalSpacing, Text, False);
        AddLength(P.kWebkitBorderVerticalSpacing, Text, False);
      end;
    kAlignAttr:
      if Same(Text, 'center') then AddKeywords([P.kMarginInlineStart, P.kMarginInlineEnd], Kw.kAuto)
      else AddText(P.kFloat, Text);
    kRulesAttr:
      if ParseTableRules(Text) <> TTableRules.kUnset then AddKeyword(P.kBorderCollapse, Kw.kCollapse);
    kFrameAttr:
      if ParseFrame(Text, Sides) then
      begin
        AddKeywords(kBorderWidths, Kw.kThin);
        AddKeyword(P.kBorderTopStyle, kStyles[Sides.Top]);
        AddKeyword(P.kBorderBottomStyle, kStyles[Sides.Bottom]);
        AddKeyword(P.kBorderLeftStyle, kStyles[Sides.Left]);
        AddKeyword(P.kBorderRightStyle, kStyles[Sides.Right]);
      end;
    else CollectGlobal(Attr);
  end;
end;

{ Cells, rows, groups of rows and columns. }
procedure TCollector.CollectTablePart(const Attr: TAttribute);
var Text: UnicodeString;
begin
  Text := UnicodeString(Attr.Value);
  if Element.HTMLTag in [kTdTag, kThTag] then
    case Attr.Name.Impl.HTMLAttr of
      kNowrapAttr:
        begin
          AddKeyword(P.kWhiteSpaceCollapse, Kw.kCollapse);
          AddKeyword(P.kTextWrapMode, Kw.kNowrap);
          Exit;
        end;
      kWidthAttr:
        begin
          AddLength(P.kWidth, Text, True, False);
          Exit;
        end;
      kHeightAttr:
        begin
          AddLength(P.kHeight, Text, True, False);
          Exit;
        end;
    end
  else if (Element.HTMLTag in [kColTag, kColgroupTag]) and (Attr.Name.Impl.HTMLAttr = kWidthAttr) then
  begin
    AddLength(P.kWidth, Text);
    Exit;
  end;
  case Attr.Name.Impl.HTMLAttr of
    kBgcolorAttr: AddColor([P.kBackgroundColor], Text);
    kBackgroundAttr: AddBackgroundImage(Text);
    kValignAttr: AddText(P.kVerticalAlign, Text);
    kAlignAttr:
      if not AddBlockAlignment(Text) then
        if Same(Text, 'absmiddle') then AddKeyword(P.kTextAlign, Kw.kCenter) else AddText(P.kTextAlign, Text);
    kHeightAttr: AddLength(P.kHeight, Text);
    else CollectGlobal(Attr);
  end;
end;

procedure TCollector.CollectTextArea(const Attr: TAttribute);
begin
  if Attr.Name.Impl.HTMLAttr <> kWrapAttr then
  begin
    CollectGlobal(Attr);
    Exit;
  end;
  AddKeyword(P.kWhiteSpaceCollapse, Kw.kPreserve);
  if Same(UnicodeString(Attr.Value), 'off') then
  begin
    AddKeyword(P.kTextWrapMode, Kw.kNowrap);
    AddKeyword(P.kOverflowWrap, Kw.kNormal);
  end
  else
  begin
    AddKeyword(P.kTextWrapMode, Kw.kWrap);
    AddKeyword(P.kOverflowWrap, Kw.kBreakWord);
  end;
end;

{ Goes to the right one of the others by the element. What none of them knows may still be a global attribute. }
procedure TCollector.CollectHTML(const Attr: TAttribute);
var
  Text: UnicodeString;
  Name: THTMLAttr;
  Width, Height: LongWord;
  IsDone: Boolean;
begin
  Text := UnicodeString(Attr.Value);
  Name := Attr.Name.Impl.HTMLAttr;
  IsDone := True;
  case Element.HTMLTag of
    kImgTag: if Name = kValignAttr then AddText(P.kVerticalAlign, Text) else CollectImage(Attr, True);
    kEmbedTag, kObjectTag: CollectPlugin(Attr);
    kInputTag: CollectInput(Attr);
    kHrTag: CollectRule(Attr);
    kFontTag: CollectFont(Attr);
    kTableTag: CollectTable(Attr);
    kTdTag, kThTag, kTrTag, kTheadTag, kTbodyTag, kTfootTag, kColTag, kColgroupTag: CollectTablePart(Attr);
    kTextareaTag: CollectTextArea(Attr);
    kIframeTag:
      case Name of
        kWidthAttr, kHeightAttr, kAlignAttr: CollectImage(Attr, False);
        kFrameborderAttr:
          if LooseInteger(Text) = 0 then
          begin
            AddNumber(P.kBorderTopWidth, 0);
            AddNumber(P.kBorderBottomWidth, 0);
            AddNumber(P.kBorderLeftWidth, 0);
            AddNumber(P.kBorderRightWidth, 0);
          end;
        else IsDone := False;
      end;
    kVideoTag:
      if (Name = kWidthAttr) or (Name = kHeightAttr) then CollectImage(Attr, True) else IsDone := False;
    kCanvasTag:
      if (Name = kWidthAttr) or (Name = kHeightAttr) then
      begin
        if Element.HasAttribute(kWidthAttr) and Element.HasAttribute(kHeightAttr) and
          ParseHTMLNonNegativeInteger(UnicodeString(Element.GetAttribute(TQualifiedName(kWidthAttr))), Width) and
          ParseHTMLNonNegativeInteger(UnicodeString(Element.GetAttribute(TQualifiedName(kHeightAttr))), Height) then
          AddAspectRatio(Width, Height);
      end
      else IsDone := False;
    kBodyTag:
      case Name of
        kBackgroundAttr: AddBackgroundImage(Text);
        kMarginwidthAttr, kLeftmarginAttr:
          begin
            AddLength(P.kMarginRight, Text);
            AddLength(P.kMarginLeft, Text);
          end;
        kMarginheightAttr, kTopmarginAttr:
          begin
            AddLength(P.kMarginBottom, Text);
            AddLength(P.kMarginTop, Text);
          end;
        kBgcolorAttr: AddColor([P.kBackgroundColor], Text);
        kTextAttr: AddColor([P.kColor], Text);
        else IsDone := False;
      end;
    kBrTag:
      if Name = kClearAttr then
      begin
        if Same(Text, 'all') then AddKeyword(P.kClear, Kw.kBoth) else AddText(P.kClear, Text);
      end
      else IsDone := False;
    kDivTag, kPTag: IsDone := (Name = kAlignAttr) and AddBlockAlignment(Text);
    kFramesetTag: if Name = kBordercolorAttr then AddColor(kBorderColors, Text) else IsDone := False;
    kLiTag: if Name = kTypeAttr then CollectListType(Text, True) else IsDone := False;
    kUlTag, kOlTag: if Name = kTypeAttr then CollectListType(Text, False) else IsDone := False;
    kMarqueeTag:
      case Name of
        kBgcolorAttr: AddColor([P.kBackgroundColor], Text);
        kWidthAttr, kHeightAttr, kHspaceAttr, kVspaceAttr: CollectImage(Attr, False);
        else IsDone := False;
      end;
    kPreTag:
      if Name = kWrapAttr then
      begin
        AddKeyword(P.kWhiteSpaceCollapse, Kw.kPreserve);
        AddKeyword(P.kTextWrapMode, Kw.kWrap);
      end
      else IsDone := False;
    kCaptionTag: if Name = kAlignAttr then AddText(P.kCaptionSide, Text) else IsDone := False;
    kButtonTag, kSelectTag: IsDone := Name = kAlignAttr;
    else IsDone := False;
  end;
  if not IsDone then CollectGlobal(Attr);
end;

{ --- SVG and MathML }

{ Most attributes of SVG are properties of CSS with the same name. }
function SVGAttributeProperty(Attr: TSVGAttr): TCSSPropertyID;
begin
  case Attr of
    kSVGAlignmentBaselineAttr: Result := P.kAlignmentBaseline;
    kSVGBaselineShiftAttr: Result := P.kBaselineShift;
    kSVGBufferedRenderingAttr: Result := P.kBufferedRendering;
    kSVGClipAttr: Result := P.kClip;
    kSVGClipPathAttr: Result := P.kClipPath;
    kSVGClipRuleAttr: Result := P.kClipRule;
    kSVGColorAttr: Result := P.kColor;
    kSVGColorInterpolationAttr: Result := P.kColorInterpolation;
    kSVGColorInterpolationFiltersAttr: Result := P.kColorInterpolationFilters;
    kSVGColorRenderingAttr: Result := P.kColorRendering;
    kSVGCursorAttr: Result := P.kCursor;
    kSVGDirectionAttr: Result := P.kDirection;
    kSVGDisplayAttr: Result := P.kDisplay;
    kSVGDominantBaselineAttr: Result := P.kDominantBaseline;
    kSVGFillAttr: Result := P.kFill;
    kSVGFillOpacityAttr: Result := P.kFillOpacity;
    kSVGFillRuleAttr: Result := P.kFillRule;
    kSVGFilterAttr: Result := P.kFilter;
    kSVGFloodColorAttr: Result := P.kFloodColor;
    kSVGFloodOpacityAttr: Result := P.kFloodOpacity;
    kSVGFontFamilyAttr: Result := P.kFontFamily;
    kSVGFontSizeAttr: Result := P.kFontSize;
    kSVGFontStretchAttr: Result := P.kFontStretch;
    kSVGFontStyleAttr: Result := P.kFontStyle;
    kSVGFontVariantAttr: Result := P.kFontVariant;
    kSVGFontWeightAttr: Result := P.kFontWeight;
    kSVGImageRenderingAttr: Result := P.kImageRendering;
    kSVGLetterSpacingAttr: Result := P.kLetterSpacing;
    kSVGLightingColorAttr: Result := P.kLightingColor;
    kSVGMarkerEndAttr: Result := P.kMarkerEnd;
    kSVGMarkerMidAttr: Result := P.kMarkerMid;
    kSVGMarkerStartAttr: Result := P.kMarkerStart;
    kSVGMaskAttr: Result := P.kMask;
    kSVGMaskTypeAttr: Result := P.kMaskType;
    kSVGOpacityAttr: Result := P.kOpacity;
    kSVGOverflowAttr: Result := P.kOverflow;
    kSVGPaintOrderAttr: Result := P.kPaintOrder;
    kSVGPointerEventsAttr: Result := P.kPointerEvents;
    kSVGShapeRenderingAttr: Result := P.kShapeRendering;
    kSVGStopColorAttr: Result := P.kStopColor;
    kSVGStopOpacityAttr: Result := P.kStopOpacity;
    kSVGStrokeAttr: Result := P.kStroke;
    kSVGStrokeDasharrayAttr: Result := P.kStrokeDasharray;
    kSVGStrokeDashoffsetAttr: Result := P.kStrokeDashoffset;
    kSVGStrokeLinecapAttr: Result := P.kStrokeLinecap;
    kSVGStrokeLinejoinAttr: Result := P.kStrokeLinejoin;
    kSVGStrokeMiterlimitAttr: Result := P.kStrokeMiterlimit;
    kSVGStrokeOpacityAttr: Result := P.kStrokeOpacity;
    kSVGStrokeWidthAttr: Result := P.kStrokeWidth;
    kSVGTextAnchorAttr: Result := P.kTextAnchor;
    kSVGTextDecorationAttr: Result := P.kTextDecoration;
    kSVGTextRenderingAttr: Result := P.kTextRendering;
    kSVGTransformOriginAttr: Result := P.kTransformOrigin;
    kSVGUnicodeBidiAttr: Result := P.kUnicodeBidi;
    kSVGVectorEffectAttr: Result := P.kVectorEffect;
    kSVGVisibilityAttr: Result := P.kVisibility;
    kSVGWordSpacingAttr: Result := P.kWordSpacing;
    kSVGWritingModeAttr: Result := P.kWritingMode;
    else Result := P.kInvalid;
  end;
end;

{ which length of a shape an attribute is. kInvalid if it is none of that element }
function GeometryProperty(Element: TElement; Attr: TSVGAttr): TCSSPropertyID;
begin
  Result := P.kInvalid;
  case Element.TagQName.Impl.SVGTag of
    kSVGSvgTag, kSVGSymbolTag, kSVGRectTag, kSVGImageTag, kSVGForeignObjectTag, kSVGUseTag:
      case Attr of
        kSVGXAttr: Result := P.kX;
        kSVGYAttr: Result := P.kY;
        kSVGWidthAttr: if Element.TagQName.Impl.SVGTag <> kSVGUseTag then Result := P.kWidth;
        kSVGHeightAttr: if Element.TagQName.Impl.SVGTag <> kSVGUseTag then Result := P.kHeight;
        kSVGRxAttr: if Element.TagQName.Impl.SVGTag = kSVGRectTag then Result := P.kRx;
        kSVGRyAttr: if Element.TagQName.Impl.SVGTag = kSVGRectTag then Result := P.kRy;
      end;
    kSVGCircleTag, kSVGEllipseTag:
      case Attr of
        kSVGCxAttr: Result := P.kCx;
        kSVGCyAttr: Result := P.kCy;
        kSVGRAttr: if Element.TagQName.Impl.SVGTag = kSVGCircleTag then Result := P.kR;
        kSVGRxAttr: if Element.TagQName.Impl.SVGTag = kSVGEllipseTag then Result := P.kRx;
        kSVGRyAttr: if Element.TagQName.Impl.SVGTag = kSVGEllipseTag then Result := P.kRy;
      end;
  end;
end;

{ is it the attribute that stands for the property transform? }
function IsTransformOf(Element: TElement; Attr: TSVGAttr): Boolean;
begin
  case Attr of
    kSVGTransformAttr:
      Result := Element.TagQName.Impl.SVGTag in [kSVGATag, kSVGCircleTag, kSVGClipPathTag, kSVGDefsTag, kSVGEllipseTag,
        kSVGForeignObjectTag, kSVGGTag, kSVGImageTag, kSVGLineTag, kSVGPathTag, kSVGPolygonTag, kSVGPolylineTag,
        kSVGRectTag, kSVGSvgTag, kSVGSwitchTag, kSVGTextTag, kSVGUseTag];
    kSVGPatternTransformAttr: Result := Element.TagQName.Impl.SVGTag = kSVGPatternTag;
    kSVGGradientTransformAttr:
      Result := Element.TagQName.Impl.SVGTag in [kSVGLinearGradientTag, kSVGRadialGradientTag];
  else
    Result := False;
  end;
end;

function IsSVGTextContent(Element: TElement): Boolean;
begin
  Result := Element.TagQName.Impl.SVGTag in [kSVGTextTag, kSVGTspanTag, kSVGTextPathTag];
end;

procedure TCollector.CollectSVG(const Attr: TAttribute);
var
  ID: TCSSPropertyID;
  Stream: TCSSParserTokenStream;
  Value: TCSSValue;
  Properties: TCSSPropertyValues;
  Path: TSVGPathSegments;
begin
  if Attr.Name.Matches(kXMLLangAttr) then AddLocale(UnicodeString(Attr.Value));
  if Attr.Name.Matches(kXMLSpaceAttr) and IsSVGTextContent(Element) then
  begin
    if Attr.Value.Text = 'preserve' then AddKeyword(P.kWhiteSpaceCollapse, Kw.kPreserve)
    else AddKeyword(P.kWhiteSpaceCollapse, Kw.kCollapse);
    AddKeyword(P.kTextWrapMode, Kw.kNowrap);
  end;
  { The others all have no namespace. }
  if not Attr.NamespaceURI.IsEmpty then Exit;
  if Attr.Name.Impl.SVGAttr = kSVGLangAttr then
  begin
    if not Element.HasAttribute(kXMLLangAttr) then AddLocale(UnicodeString(Attr.Value));
    Exit;
  end;
  if IsTransformOf(Element, Attr.Name.Impl.SVGAttr) then
  begin
    Style.Add(P.kTransform, ParseSVGTransformList(UnicodeString(Attr.Value)));
    Exit;
  end;
  if (Attr.Name.Impl.SVGAttr = kSVGDAttr) and (Element.TagQName.Impl.SVGTag = kSVGPathTag) then
  begin
    { as far as it is right }
    ParseSVGPath(UnicodeString(Attr.Value), Path);
    Style.Add(P.kD, TCSSPathValue.Create(Path));
    Exit;
  end;
  ID := SVGAttributeProperty(Attr.Name.Impl.SVGAttr);
  if ID <> P.kInvalid then
  begin
    AddText(ID, UnicodeString(Attr.Value));
    Exit;
  end;
  ID := GeometryProperty(Element, Attr.Name.Impl.SVGAttr);
  if ID = P.kInvalid then Exit;
  { an svg within another keeps its size to itself }
  if ((ID = P.kWidth) or (ID = P.kHeight)) and (Element.TagQName.Impl.SVGTag = kSVGSvgTag) and
    (Element.ParentElement <> nil) and Element.ParentElement.IsSVGElement then Exit;
  Stream.Init(UnicodeString(Attr.Value));
  Value := ParseSingleValue(P.kX, Stream, Context);
  if not (Value is TCSSPrimitiveValue) then
  begin
    { with var() perhaps. What comes of that needs a unit }
    Properties := Default(TCSSPropertyValues);
    Stream.Init(UnicodeString(Attr.Value));
    if ParsePropertyValue(P.kX, False, Stream, Context.WithMode(kHTMLStandardMode), Properties) and
      (Properties[0].Value is TCSSUnparsedDeclarationValue) then Value := Properties[0].Value
    { what is wrong leaves it as it is without the attribute }
    else if ((ID = P.kWidth) or (ID = P.kHeight)) and
      (Element.TagQName.Impl.SVGTag in [kSVGSvgTag, kSVGSymbolTag]) then
      Value := TCSSNumericLiteralValue.Create(100, TUnitType.kPercentage)
    else Value := TCSSNumericLiteralValue.Create(0, TUnitType.kUserUnits);
  end;
  if ((ID = P.kWidth) or (ID = P.kHeight)) and (Value is TCSSNumericLiteralValue) and
    (TCSSNumericLiteralValue(Value).DoubleValue < 0) then Exit;
  Style.Add(ID, Value);
end;

procedure TCollector.CollectMathML(const Attr: TAttribute);
var
  Text: UnicodeString;
  Level: LongWord;
begin
  if not Attr.NamespaceURI.IsEmpty then Exit;
  Text := UnicodeString(Attr.Value);
  case Attr.Name.Impl.MathMLAttr of
    kMathMLMathsizeAttr:
      { words were allowed once, and are not any more }
      if not Same(Text, 'medium') and not EndsWith(Text, 'large') and not EndsWith(Text, 'small') and
        not Same(Text, 'larger') and not Same(Text, 'smaller') and not Same(Text, 'math') then
        AddText(P.kFontSize, Text);
    kMathMLMathbackgroundAttr: AddText(P.kBackgroundColor, Text);
    kMathMLMathcolorAttr: AddText(P.kColor, Text);
    kMathMLScriptlevelAttr:
      if (Text <> '') and ((Text[1] = '+') or (Text[1] = '-')) then
      begin
        if IsAsciiDigit(Text[Length(Text)]) then AddText(P.kMathDepth, 'add(' + Text + ')');
      end
      else if ParseHTMLNonNegativeInteger(Text, Level) and IsAsciiDigit(Text[Length(Text)]) then
        AddNumber(P.kMathDepth, Level, TUnitType.kNumber);
    kMathMLDisplaystyleAttr:
      if Same(Text, 'false') then AddKeyword(P.kMathStyle, Kw.kCompact)
      else if Same(Text, 'true') then AddKeyword(P.kMathStyle, Kw.kNormal);
    else
      if Attr.Name.Impl.HTMLAttr = kDirAttr then
        if Same(Text, 'ltr') then AddKeyword(P.kDirection, Kw.kLtr)
        else if Same(Text, 'rtl') then AddKeyword(P.kDirection, Kw.kRtl);
  end;
end;

{ --- what others see }

{ All that the attributes of an element say, as a list of properties. Nil if they say nothing. }
function ReadAttributes(Element: TElement; Context: TCSSParserContext): TCSSPropertyValueSet;
var
  Collector: TCollector;
  I: SizeInt;
  Attributes: TAttributes;
begin
  Attributes := Element.Attributes;
  if Attributes.Size = 0 then Exit(nil);
  Collector := Default(TCollector);
  Collector.Element := Element;
  { In SVG a length needs no unit. }
  if Element.IsSVGElement then Collector.Context := Context.WithMode(TCSSParserMode.kSVGAttributeMode)
  else Collector.Context := Context.WithMode(TCSSParserMode.kHTMLStandardMode);
  for I := 0 to Attributes.Size - 1 do
    if Element.IsHTMLElement then Collector.CollectHTML(Attributes.Peek(I)^)
    else if Element.IsSVGElement then Collector.CollectSVG(Attributes.Peek(I)^)
    else if Element.IsMathMLElement then Collector.CollectMathML(Attributes.Peek(I)^);
  if Collector.Style.Count = 0 then Exit(nil);
  Result := TCSSPropertyValueSet.Create(Collector.Style, Collector.Context.Mode);
end;

const
  kKept = 1024;

type
  PKeptStyle = ^TKeptStyle;
  TKeptStyle = record
    Tag: PQualifiedNameImpl;
    { is it an svg element that is within another one? }
    IsNested, IsUsed: Boolean;
    Attributes: TAttributes;
    { nil if they say nothing }
    Style: TCSSPropertyValueSet;
  end;

  { What the attributes of elements of SVG said, each at a place that their names and values give. A page may show the
    same icon a thousand times. Besides the time for reading the attributes this saves most of the work for the style:
    elements with the very same declarations can share one. Chromium has a like table for all elements. }
  TKeptStyles = class(TGarbageCollected)
  public
    Places: array[0..kKept - 1] of TKeptStyle;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  KeptStyles: TPersistent<TKeptStyles>;

procedure TKeptStyles.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kKept - 1 do Visitor.Trace(Places[I].Style);
end;

{ Texts of attributes are atoms, so they are the same if they are at the same address. }
function AreSameAttributes(const A, B: TAttributes): Boolean;
var
  I: SizeInt;
begin
  if A.Size <> B.Size then Exit(False);
  for I := 0 to A.Size - 1 do
    if (A.Peek(I).Name.Impl <> B.Peek(I).Name.Impl) or (A.Peek(I).Value <> B.Peek(I).Value) then Exit(False);
  Result := True;
end;

{ The style of an element of SVG depends on nothing but its tag and its attributes, except for what CollectSVG says
  about an svg within another one, and for addresses, which the document may complete. }
function PresentationAttributeStyle(Element: TElement; Context: TCSSParserContext): TCSSPropertyValueSet;
var
  Attributes: PAttributes;
  Tag: PQualifiedNameImpl;
  Kept: PKeptStyle;
  Place: LongWord;
  I: SizeInt;
  IsNested: Boolean;
begin
  Attributes := Element.AttributeList;
  if Attributes.Size = 0 then Exit(nil);
  if not Element.IsSVGElement then Exit(ReadAttributes(Element, Context));
  Tag := Element.TagQName.Impl;
  IsNested := (Element.ParentElement <> nil) and Element.ParentElement.IsSVGElement;
  { the hash may overflow }
  {$push}{$Q-}{$R-}
  Place := LongWord(PtrUInt(Tag) shr 4);
  for I := 0 to Attributes.Size - 1 do
    Place := LongWord((Place xor LongWord(PtrUInt(Attributes.Peek(I).Name.Impl) shr 4)) * 16777619) xor
      LongWord(PtrUInt(Pointer(Attributes.Peek(I).Value.Text)) shr 4);
  Place := LongWord(Place * LongWord($9E3779B1)) shr 22;
  {$pop}
  if KeptStyles.Obj = nil then KeptStyles.Obj := TKeptStyles.Create;
  Kept := @KeptStyles.Obj.Places[Place];
  if Kept.IsUsed and (Kept.Tag = Tag) and (Kept.IsNested = IsNested) and
    AreSameAttributes(Kept.Attributes, Attributes^) then Exit(Kept.Style);
  Result := ReadAttributes(Element, Context);
  for I := 0 to Attributes.Size - 1 do
    if Pos('(', Attributes.Peek(I).Value.Text) > 0 then
      if Pos('url', ToAsciiLowerString(Attributes.Peek(I).Value.Text)) > 0 then Exit;
  Kept.Tag := Tag;
  Kept.IsNested := IsNested;
  Kept.IsUsed := True;
  Kept.Attributes := Attributes^;
  Kept.Style := Result;
end;

{ The width and height of the <source> that a <picture> has chosen. They take the place of those of its <img>. }
function SizeStyleOfSource(Source: TElement): TCSSPropertyValueSet;
var
  Collector: TCollector;
  Width, Height: PAttribute;
begin
  Width := Source.AttributeItem(kWidthAttr);
  Height := Source.AttributeItem(kHeightAttr);
  if (Width = nil) and (Height = nil) then Exit(nil);
  Collector := Default(TCollector);
  Collector.Element := Source;
  Collector.AddKeywords([P.kWidth, P.kHeight, P.kAspectRatio], Kw.kAuto);
  if Width <> nil then Collector.CollectImage(Width^, True);
  if Height <> nil then Collector.CollectImage(Height^, True);
  Result := TCSSPropertyValueSet.Create(Collector.Style, TCSSParserMode.kHTMLQuirksMode);
end;

{ Or nil if there is none. }
function ParentTable(Element: TElement): TElement;
begin
  Result := Element.ParentElement;
  while (Result <> nil) and (Result.HTMLTag <> kTableTag) do Result := Result.ParentElement;
end;

{ What an element gets from the attributes of the table around it. Without rules and border it is only the padding of
  the cells. }
function AdditionalPresentationAttributeStyle(Element: TElement): TCSSPropertyValueSet;
var
  Collector: TCollector;
  Table: TElement;
  Attributes: TTableAttributes;
  Line: TCSSValueID;
  ID: TCSSPropertyID;

  procedure AddRules(IsRows: Boolean);
  begin
    if IsRows then
    begin
      Collector.AddKeywords([P.kBorderTopWidth, P.kBorderBottomWidth], Kw.kThin);
      Collector.AddKeywords([P.kBorderTopStyle, P.kBorderBottomStyle], Kw.kSolid);
    end
    else
    begin
      Collector.AddKeywords([P.kBorderLeftWidth, P.kBorderRightWidth], Kw.kThin);
      Collector.AddKeywords([P.kBorderLeftStyle, P.kBorderRightStyle], Kw.kSolid);
    end;
  end;

  procedure InheritColors;
  begin
    for ID in kBorderColors do Collector.Style.Add(ID, TCSSWideKeywordValue.Create(TCSSWideKeyword.kInherit));
  end;

begin
  Result := nil;
  if not (Element.HTMLTag in [kTableTag, kTdTag, kThTag, kTheadTag, kTbodyTag, kTfootTag, kColgroupTag]) then Exit;
  if Element.HTMLTag = kTableTag then Table := Element else Table := ParentTable(Element);
  if Table = nil then Exit;
  Attributes := AttributesOfTable(Table);
  Collector := Default(TCollector);
  Collector.Element := Element;
  case Element.HTMLTag of
    kTableTag:
      begin
        if Attributes.HasFrame then Exit;
        Line := Kw.kInvalid;
        if Attributes.BorderWidth = 0 then
        begin
          if Attributes.Rules <> TTableRules.kUnset then Line := Kw.kHidden;
        end
        else if Attributes.HasBorderColor then Line := Kw.kSolid
        else Line := Kw.kOutset;
        if Line <> Kw.kInvalid then Collector.AddKeywords(kBorderStyles, Line);
      end;
    kTheadTag, kTbodyTag, kTfootTag: if Attributes.Rules = TTableRules.kGroups then AddRules(True);
    kColgroupTag: if Attributes.Rules = TTableRules.kGroups then AddRules(False);
    else
      Line := Kw.kInvalid;
      case Attributes.Rules of
        TTableRules.kCols, TTableRules.kRows:
          begin
            AddRules(Attributes.Rules = TTableRules.kRows);
            InheritColors;
          end;
        TTableRules.kAll: Line := Kw.kSolid;
        TTableRules.kUnset:
          if Attributes.BorderWidth > 0 then
            if Attributes.HasBorderColor then Line := Kw.kSolid else Line := Kw.kInset;
      end;
      if Line <> Kw.kInvalid then
      begin
        for ID in kBorderWidths do Collector.AddNumber(ID, 1);
        Collector.AddKeywords(kBorderStyles, Line);
        InheritColors;
      end;
      if Attributes.Padding > 0 then
        for ID in kPaddings do Collector.AddNumber(ID, Attributes.Padding);
  end;
  if Collector.Style.Count > 0 then
    Result := TCSSPropertyValueSet.Create(Collector.Style, TCSSParserMode.kHTMLQuirksMode);
end;

{ A <bdi> has dir="auto" unless it says otherwise. }
function HasDirectionAuto(Element: TElement): Boolean;
var Text: UnicodeString;
begin
  if not Element.IsHTMLElement then Exit(False);
  Text := UnicodeString(Element.GetAttribute(TQualifiedName(kDirAttr)));
  Result := Same(Text, 'auto') or (Element.HTMLTag = kBdiTag) and not Same(Text, 'ltr') and not Same(Text, 'rtl');
end;

end.
