{ blink.shadow_trees - puts into controls, details and pictures that cannot be
  shown what the browser itself puts there. After Chromium 150's
  third_party/blink/renderer/core/html/: html_details_element.*,
  html_meter_element.*, html_progress_element.*, html_image_fallback_helper.*
  and, below forms/, text_field_input_type.*, search_input_type.*,
  range_input_type.*, file_input_type.*, color_input_type.*,
  multiple_fields_temporal_input_type_view.*, date_time_edit_element.*,
  date_time_field_elements.*, html_text_area_element.*, select_type.*,
  html_option_element.* and html_opt_group_element.*. (C) 1999-2001 Lars Knoll,
  Antti Koivisto, Dirk Mueller, Copyright (C) 2004-2011 Apple Inc., 2010-2013
  Google Inc., 2012-2025 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt
  and LICENSE.

  What is different here:
  - All is made anew each time, from the attributes and the children.
  - The words are those of English as it is spoken in the United States. }
unit blink.shadow_trees;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.dom, blink.media_controls;

type
  { is there no picture that this element could show? }
  TIsBrokenImage = function(Element: TElement): Boolean of object;
  { what is there of this film or sound? }
  TInfoOfMedia = function(Element: TElement): TMediaInfo of object;

{ gives all elements of the document, or Root and those in it, that have such a tree theirs. IsLive: scripts see the document, so nothing in it
  may change }
procedure BuildShadowTrees(Document: TDocument; IsBroken: TIsBrokenImage; InfoOf: TInfoOfMedia; HasScripts: Boolean;
  IsLive: Boolean = False; Root: TElement = nil);
{ gives an input that moves a knob what it consists of }
procedure BuildSliderParts(Input: TElement);
{ what a list to choose from shows for it }
function OptionLabel(Option: TElement): UnicodeString;

implementation

uses
  Math, SysUtils, url.gurl, base.strings.string_view, blink.vector, blink.atomic_string, blink.qualified_name,
  blink.string_functions, blink.color, blink.css_parser_mode, blink.css_parser_context,
  blink.css_tokenizer, blink.css_value, blink.css_value_keywords, blink.css_color_value,
  blink.css_parsing_utils, blink.style_color, blink.html_parser_idioms, blink.form_state, blink.shadow_elements,
  blink.date_time_edit;

const
  kNormalBidi = 'unicode-bidi: normal;';

type
  TBuilder = record
    Document: TDocument;
    function Add(Parent: TContainerNode; Tag: THTMLTag; const Pseudo: UnicodeString = '';
      const Id: UnicodeString = ''; const Style: UnicodeString = '';
      Part: TShadowPart = TShadowPart.kPlain): TShadowPartElement;
    function AddSlot(Parent: TContainerNode; const Pseudo, Id, Style: UnicodeString): TSlotElement;
    procedure AddText(Parent: TContainerNode; const Text: UnicodeString);
    procedure AddPlaceholder(Control: TElement);
    procedure BuildTextField(Input: TElement);
    procedure BuildTextArea(Area: TElement);
    procedure BuildDate(Input: TElement; Kind: TInputType);
    procedure BuildFile(Input: TElement);
    procedure BuildColor(Input: TElement);
    procedure BuildSlider(Input: TElement);
    procedure BuildInput(Input: TElement; IsBroken: TIsBrokenImage);
    procedure BuildSelect(Select: TElement);
    procedure BuildOption(Option: TElement);
    procedure BuildGroup(Group: TElement);
    procedure BuildProgress(Element: TElement);
    procedure BuildMeter(Element: TElement);
    procedure BuildDetails(Details: TElement);
    procedure BuildAltText(Element: TElement; const Text: UnicodeString);
    procedure BuildImage(Image: TElement; IsBroken: TIsBrokenImage);
    procedure BuildMedia(Media: TElement; InfoOf: TInfoOfMedia; const State: TMediaControlsState);
  end;

{ Empty if it is not there; who has to tell the two apart asks HasAttribute as well. }
function Attribute(Element: TElement; Attr: THTMLAttr): UnicodeString;
begin
  Result := Element.GetAttribute(TQualifiedName(Attr));
end;

{ Makes an element and puts it into Parent. Pseudo is the name that a style sheet knows it by, as
  ::-webkit-slider-thumb. Part tells the layout that it is no ordinary element. }
function TBuilder.Add(Parent: TContainerNode; Tag: THTMLTag; const Pseudo, Id, Style: UnicodeString;
  Part: TShadowPart): TShadowPartElement;
begin
  Result := TShadowPartElement.Create(TQualifiedName(Tag), Document);
  Result.Part := Part;
  if Pseudo <> '' then Result.ShadowPseudoId := TAtomicString.Create(Pseudo);
  if Id <> '' then Result.SetAttribute(TQualifiedName(kIdAttr), TAtomicString.Create(Id));
  if Style <> '' then Result.SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create(Style));
  Parent.AppendChild(Result);
end;

{ A slot is the place in a shadow tree where children of the host are shown. }
function TBuilder.AddSlot(Parent: TContainerNode; const Pseudo, Id, Style: UnicodeString): TSlotElement;
begin
  Result := TSlotElement.Create(TQualifiedName(kSlotTag), Document);
  if Pseudo <> '' then Result.ShadowPseudoId := TAtomicString.Create(Pseudo);
  if Id <> '' then Result.SetAttribute(TQualifiedName(kIdAttr), TAtomicString.Create(Id));
  if Style <> '' then Result.SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create(Style));
  Parent.AppendChild(Result);
end;

procedure TBuilder.AddText(Parent: TContainerNode; const Text: UnicodeString);
begin
  if Text <> '' then Parent.AppendChild(TText.Create(Document, Text));
end;

{ --- text fields --- }

{ The grey words in a field that is still empty. They are always there, and only hidden once something was typed, as
  pages can give them a style of their own. }
procedure TBuilder.AddPlaceholder(Control: TElement);
var
  Style, Text: UnicodeString;
  I: SizeInt;
begin
  if not Control.HasAttribute(kPlaceholderAttr) then Exit;
  if IsPlaceholderShown(Control) then Style := 'display: block !important;' else Style := 'display: none !important;';
  Text := Attribute(Control, kPlaceholderAttr);
  { A field of one line shows its placeholder in one line too. }
  if Control.HTMLTag = kInputTag then
    for I := Length(Text) downto 1 do
      if (Text[I] = #10) or (Text[I] = #13) then Delete(Text, I, 1);
  AddText(Add(Control.ShadowRoot, kDivTag, '-webkit-input-placeholder', 'placeholder', Style), Text);
end;

{ does it name a list that has something to choose from? }
function HasDataListOptions(Input: TElement): Boolean;
var List, Option: TElement;
begin
  if not HasDatalist(Input) then Exit(False);
  List := Input.GetDocument.GetElementById(Input.GetAttribute(TQualifiedName(kListAttr)));
  Option := NextElement(List, List);
  while Option <> nil do
  begin
    if (Option.HTMLTag = kOptionTag) and (OptionValue(Option) <> '') and not IsDisabled(Option) then Exit(True);
    Option := NextElement(Option, List);
  end;
  Result := False;
end;

{ Most fields only consist of the editor. Those with something at their end, as the arrows of a number, get a box around
  it all. }
procedure TBuilder.BuildTextField(Input: TElement);
var
  Root: TShadowRoot;
  Container, Editor: TShadowPartElement;
  Kind: TInputType;
  HasList: Boolean;
begin
  Root := Input.AttachShadow;
  Kind := GetInputType(Input);
  AddPlaceholder(Input);
  HasList := HasDataListOptions(Input);
  if HasList or (Kind in [kNumber, kSearch]) then
  begin
    Container := Add(Root, kDivTag, '-webkit-textfield-decoration-container', 'text-field-container', kNormalBidi);
    Editor := Add(Add(Container, kDivTag, '', 'editing-view-port', '', TShadowPart.kEditingViewPort), kDivTag, '', '',
      '', TShadowPart.kInnerEditor);
    { The cross that empties the field keeps its place even while it cannot be seen, so the text does not jump. }
    if (Kind = kSearch) and (ControlValue(Input) = '') then
      Add(Container, kDivTag, '-webkit-search-cancel-button', 'search-clear', 'opacity: 0; pointer-events: none;',
        TShadowPart.kSearchCancelButton)
    else if Kind = kSearch then
      Add(Container, kDivTag, '-webkit-search-cancel-button', 'search-clear', '', TShadowPart.kSearchCancelButton);
    if HasList then
      Add(Container, kDivTag, '-webkit-calendar-picker-indicator', 'picker',
        'display: list-item; list-style: inside disclosure-open; counter-increment: list-item 0; block-size: 1em;');
    if Kind = kNumber then
      Add(Container, kDivTag, '-webkit-inner-spin-button', 'spin', '', TShadowPart.kSpinButton);
  end
  else Editor := Add(Root, kDivTag, '', '', '', TShadowPart.kInnerEditor);
  AddText(Editor, ControlValue(Input));
end;

{ Every line is a text of its own, with a <br> between them, as in Chromium; so the lines can be counted without looking
  for line breaks. }
procedure TBuilder.BuildTextArea(Area: TElement);
var
  Editor: TShadowPartElement;
  Text: UnicodeString;
  First, I: SizeInt;
begin
  Area.AttachShadow;
  AddPlaceholder(Area);
  Editor := Add(Area.ShadowRoot, kDivTag, '', '', '', TShadowPart.kInnerEditor);
  Text := ControlValue(Area);
  First := 1;
  for I := 1 to Length(Text) do
    if Text[I] = #10 then
    begin
      AddText(Editor, Copy(Text, First, I - First));
      Add(Editor, kBrTag);
      First := I + 1;
    end;
  AddText(Editor, Copy(Text, First, MaxInt));
  { the empty line after the last line break is only there if something is in it }
  if (Text <> '') and (Text[Length(Text)] = #10) then Add(Editor, kBrTag, '', 'textarea-placeholder-break');
end;

{ --- dates and times --- }

{ One element for each number and one for what stands between them, in the order of the United States: month, day, year.
  Edit.Fields notes all that a field could show, since it is always as wide as the widest of it. }
procedure TBuilder.BuildDate(Input: TElement; Kind: TInputType);
var
  Container, Edit, Wrapper: TShadowPartElement;
  Editing: TDateTimeEdit;
  Value: TDateParts;
  Shown: TDateFields;

  procedure AddField(Which: TDateField; const Name, Shown: UnicodeString; const Texts: array of UnicodeString);
  var
    Element: TShadowPartElement;
    Field: TFieldTexts;
    Text: UnicodeString;
  begin
    Element := Add(Wrapper, kSpanTag, '-webkit-datetime-edit-' + Name + '-field', '', '', TShadowPart.kDateField);
    Element.IsCurrent := (Editing <> nil) and (Editing.Fields[Editing.Current] = Which);
    AddText(Element, Shown);
    Field := Default(TFieldTexts);
    Field.IsField := True;
    Field.Texts.PushBack(Shown);
    for Text in Texts do Field.Texts.PushBack(Text);
    Edit.Fields.PushBack(Field);
  end;

  { Digits: how many there are at least }
  procedure AddNumber(Which: TDateField; const Name, Empty: UnicodeString; Digits: LongInt);
  var Text: UnicodeString;
  begin
    if Value[Which] < 0 then Text := Empty else Text := UnicodeString(Format('%.*d', [Digits, Value[Which]]));
    AddField(Which, Name, Text, [Empty, UnicodeString(Format('%.*d', [Digits, HighestOf(Input, Which)]))]);
  end;

  procedure AddLiteral(const Text: UnicodeString);
  var Literal: TFieldTexts;
  begin
    AddText(Add(Wrapper, kDivTag, '-webkit-datetime-edit-text', '', kNormalBidi), Text);
    Literal := Default(TFieldTexts);
    Literal.Texts.PushBack(Text);
    Edit.Fields.PushBack(Literal);
  end;

  function Has(Which: TDateField): Boolean;
  var Field: TDateField;
  begin
    Result := False;
    for Field in Shown do
      if Field = Which then Result := True;
  end;

  procedure AddTime;
  const kHalves: array[0..1] of UnicodeString = ('AM', 'PM');
  var Text: UnicodeString;
  begin
    AddNumber(TDateField.kHour, 'hour', '--', 2);
    AddLiteral(':');
    AddNumber(TDateField.kMinute, 'minute', '--', 2);
    if Has(TDateField.kSecond) then
    begin
      AddLiteral(':');
      AddNumber(TDateField.kSecond, 'second', '--', 2);
    end;
    if Has(TDateField.kMillisecond) then
    begin
      AddLiteral('.');
      AddNumber(TDateField.kMillisecond, 'millisecond', '---', 3);
    end;
    { A narrow space that no line can be broken at, as in "10:30 AM". }
    AddLiteral(#$202F);
    if Value[TDateField.kHalf] < 0 then Text := '--' else Text := kHalves[Value[TDateField.kHalf]];
    AddField(TDateField.kHalf, 'ampm', Text, ['--', kHalves[0], kHalves[1]]);
  end;

var Text: UnicodeString;
begin
  Editing := nil;
  { When somebody is typing, there may be something in the fields although the input has no value yet. }
  if (Input is THTMLInputElement) and (THTMLInputElement(Input).DateEdit <> nil) then
  begin
    Editing := DateEditOf(Input);
    Value := Editing.Parts;
    Shown := Editing.Fields;
  end
  else
  begin
    Value := ReadDate(Kind, ControlValue(Input));
    Shown := FieldsOfDate(Input, Value);
  end;
  Container := Add(Input.AttachShadow, kDivTag, '-internal-datetime-container', '', kNormalBidi);
  Edit := Add(Container, kDivTag, '-webkit-datetime-edit', 'date-time-edit', kNormalBidi,
    TShadowPart.kDateTimeEdit);
  Wrapper := Add(Edit, kDivTag, '-webkit-datetime-edit-fields-wrapper', '', kNormalBidi);
  case Kind of
    kDate, kDateTimeLocal:
    begin
      AddNumber(TDateField.kMonth, 'month', 'mm', 2);
      AddLiteral('/');
      AddNumber(TDateField.kDay, 'day', 'dd', 2);
      AddLiteral('/');
      AddNumber(TDateField.kYear, 'year', 'yyyy', 4);
      if Kind = kDateTimeLocal then
      begin
        AddLiteral(', ');
        AddTime;
      end;
    end;
    kMonth:
    begin
      if Value[TDateField.kMonth] < 0 then Text := '---------' else Text := kNamesOfMonths[Value[TDateField.kMonth]];
      AddField(TDateField.kMonth, 'month', Text, ['---------', kNamesOfMonths[1], kNamesOfMonths[2],
        kNamesOfMonths[3], kNamesOfMonths[4], kNamesOfMonths[5], kNamesOfMonths[6], kNamesOfMonths[7],
        kNamesOfMonths[8], kNamesOfMonths[9], kNamesOfMonths[10], kNamesOfMonths[11], kNamesOfMonths[12]]);
      AddLiteral(' ');
      AddNumber(TDateField.kYear, 'year', '----', 4);
    end;
    kWeek:
    begin
      AddLiteral('Week ');
      AddNumber(TDateField.kWeek, 'week', '--', 2);
      AddLiteral(', ');
      AddNumber(TDateField.kYear, 'year', '----', 4);
    end;
    else AddTime;
  end;
  Add(Container, kDivTag, '-webkit-calendar-picker-indicator', 'picker', '', TShadowPart.kPickerIndicator);
end;

{ --- other inputs --- }

{ A button and what is chosen next to it. }
procedure TBuilder.BuildFile(Input: TElement);
var
  Root: TShadowRoot;
  Button: TShadowPartElement;
begin
  Root := Input.AttachShadow;
  Button := Add(Root, kInputTag, '-webkit-file-upload-button', 'file-upload-button');
  Button.SetAttribute(TQualifiedName(kTypeAttr), TAtomicString.Create('button'));
  if Input.HasAttribute(kMultipleAttr) then
    Button.SetAttribute(TQualifiedName(kValueAttr), TAtomicString.Create('Choose Files'))
  else Button.SetAttribute(TQualifiedName(kValueAttr), TAtomicString.Create('Choose File'));
  AddText(Button.AttachShadow, Attribute(Button, kValueAttr));
  AddText(Add(Root, kSpanTag), THTMLInputElement(Input).FileStatusText);
end;

{ any colour of CSS, but not one that lets something through. Black if it is wrong }
function InitialColor(Input: TElement): TColor;
var
  Text: UnicodeString;
  Stream: TCSSParserTokenStream;
  Value: TCSSValue;
begin
  Result := TColor.FromRGB(0, 0, 0);
  Text := Attribute(Input, kValueAttr);
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  Value := ConsumeColor(Stream, TCSSParserContext.Create(kHTMLStandardMode, True, TGURL.Create(SV('about:blank'))));
  Stream.ConsumeWhitespace;
  if (Value = nil) or not Stream.AtEnd then Exit;
  if Value is TCSSColor then Result := TCSSColor(Value).Value
  else if (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID <> TCSSValueID.kCurrentcolor) then
    Result := ColorFromKeyword(TCSSIdentifierValue(Value).ValueID, False);
  Result := Result.MakeOpaque;
end;

{ A frame, and in it a box in the colour chosen. }
procedure TBuilder.BuildColor(Input: TElement);
begin
  Add(Add(Input.AttachShadow, kDivTag, '-webkit-color-swatch-wrapper'), kDivTag, '-webkit-color-swatch', '',
    'background-color: ' + InitialColor(Input).SerializeAsCSSColor + ';');
end;

{ The knob in its track in a container. Where the knob is, the layout works out from the value. }
procedure TBuilder.BuildSlider(Input: TElement);
begin
  Add(Add(Add(Input.AttachShadow, kDivTag, '-webkit-slider-container', '', '', TShadowPart.kSliderContainer),
    kDivTag, '-webkit-slider-runnable-track', 'track', '', TShadowPart.kSliderTrack),
    kDivTag, '-webkit-slider-thumb', 'thumb', '', TShadowPart.kSliderThumb);
end;

{  }
procedure TBuilder.BuildInput(Input: TElement; IsBroken: TIsBrokenImage);
var
  Kind: TInputType;
  Text: UnicodeString;
begin
  Kind := GetInputType(Input);
  case Kind of
    kText, kSearch, kTel, kUrl, kEmail, kPassword, kNumber: BuildTextField(Input);
    kDate, kMonth, kWeek, kTime, kDateTimeLocal: BuildDate(Input, Kind);
    kFile: BuildFile(Input);
    kColor: BuildColor(Input);
    kRange: BuildSlider(Input);
    { Buttons made with <input> show their value; without one, the word for what they do. }
    kSubmit, kReset, kButton:
    begin
      Text := Attribute(Input, kValueAttr);
      if not Input.HasAttribute(kValueAttr) then
        case Kind of
          kSubmit: Text := 'Submit';
          kReset: Text := 'Reset';
        end;
      AddText(Input.AttachShadow, Text);
    end;
    kImage:
    begin
      { A picture that can be shown needs no words in its place. }
      if not IsBroken(Input) then Exit;
      Text := Attribute(Input, kAltAttr);
      if not Input.HasAttribute(kAltAttr) then
      begin
        Text := Attribute(Input, kTitleAttr);
        if not Input.HasAttribute(kTitleAttr) then Text := Attribute(Input, kValueAttr);
        if not Input.HasAttribute(kTitleAttr) and not Input.HasAttribute(kValueAttr) then Text := 'Submit';
      end;
      BuildAltText(Input, Text);
    end;
  end;
end;

{ --- lists to choose from --- }

{ Its label attribute, or else all text in it, without that of scripts. }
function OptionLabel(Option: TElement): UnicodeString;
var Node: TNode;
begin
  Result := Attribute(Option, kLabelAttr);
  if Result <> '' then Exit;
  Node := Option.FirstChild;
  while Node <> nil do
  begin
    if Node.IsTextNode then Result := Result + Node.NodeValue;
    if Node.IsElementNode and (TElement(Node).HTMLTag = kScriptTag) then Node := NextNodeSkippingChildren(Node, Option)
    else Node := NextNode(Node, Option);
  end;
  Result := SimplifyWhiteSpace(Result);
end;

{ What a closed list shows. If several can be chosen, and not exactly one is, it says how many. }
function ShownTextOf(Select: TElement): UnicodeString;
var
  Option, Shown: TElement;
  Count: LongInt;
begin
  if not Select.HasAttribute(kMultipleAttr) then Shown := SelectedOption(Select)
  else
  begin
    Count := 0;
    Shown := nil;
    Option := NextOption(Select, Select);
    while Option <> nil do
    begin
      if IsSelected(Option) then
      begin
        Inc(Count);
        Shown := Option;
      end;
      Option := NextOption(Option, Select);
    end;
    if Count <> 1 then Exit(UnicodeString(IntToStr(Count) + ' selected'));
  end;
  if Shown = nil then Result := '' else Result := StripLeadingAndTrailingHTMLSpaces(OptionLabel(Shown));
end;

{  }
procedure TBuilder.BuildSelect(Select: TElement);
var
  Root: TShadowRoot;
  Button, Choices: TSlotElement;
  Picker: TElement;
  Child: TNode;
begin
  Root := Select.AttachShadow;
  Child := Select.FirstChild;
  { A list that is always open simply shows its options. }
  if not IsMenuList(Select) then
  begin
    Choices := AddSlot(Root, '', 'select-options', '');
    while Child <> nil do
    begin
      if Child.IsElementNode and
        (TElement(Child).HTMLTag in [kOptionTag, kOptgroupTag, kHrTag, kSpanTag, kDivTag]) then Choices.Assign(Child);
      Child := Child.NextSibling;
    end;
    Exit;
  end;
  AddText(Add(Root, kDivTag, '-internal-select-inner-element', '', '', TShadowPart.kMenuListInner),
    ShownTextOf(Select));
  Button := AddSlot(Root, '-internal-select-button-slot', '', '');
  { The part that opens. It is there, but hidden like any other popover. }
  Picker := Add(Root, kDivTag, 'picker(select)');
  Picker.SetAttribute(TQualifiedName(kPopoverAttr), TAtomicString.Create('auto'));
  Choices := AddSlot(Picker, '', 'select-popover-options', '');
  while Child <> nil do
  begin
    if (Button <> nil) and Child.IsElementNode and (TElement(Child).HTMLTag = kButtonTag) then
    begin
      Button.Assign(Child);
      Button := nil;
    end
    else if Child.IsElementNode or Child.IsTextNode then
    begin
      { only the first element can be the button }
      if Child.IsElementNode then Button := nil;
      Choices.Assign(Child);
    end;
    Child := Child.NextSibling;
  end;
end;

{ Puts all children of Host into the slot, except for one. }
procedure AssignAll(Slot: TSlotElement; Host, Except_: TElement);
var Child: TNode;
begin
  Child := Host.FirstChild;
  while Child <> nil do
  begin
    if (Child.IsElementNode or Child.IsTextNode) and (Child <> Except_) then Slot.Assign(Child);
    Child := Child.NextSibling;
  end;
end;

{ Both the label and what the option holds are there; the style sheet of the browser shows only one of them. }
procedure TBuilder.BuildOption(Option: TElement);
var Root: TShadowRoot;
begin
  Root := Option.AttachShadow;
  AddText(Add(Root, kSpanTag, '-internal-option-label-container'), OptionLabel(Option));
  AssignAll(AddSlot(Root, '-internal-option-slot', '', ''), Option, nil);
end;

{ A <legend> in the group takes the place of its label. }
procedure TBuilder.BuildGroup(Group: TElement);
var
  Root: TShadowRoot;
  Legend: TElement;
  Style: UnicodeString;
begin
  Legend := Group.FirstElementChild;
  while (Legend <> nil) and (Legend.HTMLTag <> kLegendTag) do Legend := NextElementSibling(Legend);
  if Legend = nil then Style := '' else Style := 'display: none;';
  Root := Group.AttachShadow;
  AddText(Add(Root, kDivTag, '-internal-optgroup-label', '', Style),
    SimplifyWhiteSpace(Attribute(Group, kLabelAttr)));
  AssignAll(AddSlot(Root, '', '', ''), Group, nil);
end;

{ --- how much of something there is --- }

{ How far a bar is filled, as a style. }
function PercentageStyle(const Percentage: Double): UnicodeString;
var Text: string;
begin
  Str(Percentage:0:9, Text);
  Result := UnicodeString('inline-size: ' + Text + '%; block-size: 100%;');
end;

{ Three boxes in one another: the outer one, the whole bar, and what is done. }
procedure TBuilder.BuildProgress(Element: TElement);
begin
  Add(Add(Add(Element.AttachShadow, kDivTag, '-webkit-progress-inner-element', '', '', TShadowPart.kProgressPart),
    kDivTag, '-webkit-progress-bar', '', '', TShadowPart.kProgressPart),
    kDivTag, '-webkit-progress-value', '', PercentageStyle(ProgressPosition(Element) * 100), TShadowPart.kProgressPart);
end;

{ A meter has a good, a middling and a bad range, and the bar gets its colour from the one that the value is in. All
  numbers are first brought into the right order, as the standard asks. }
procedure TBuilder.BuildMeter(Element: TElement);

  function NumberOf(Attr: THTMLAttr; const Default, Least, Most: Double): Double;
  begin
    Result := Min(Max(ParseHTMLFloatingPointNumber(Attribute(Element, Attr), Default), Least), Most);
  end;

const kNames: array[0..2] of UnicodeString = ('optimum', 'suboptimum', 'even-less-good');
var
  Lowest, Highest, Low_, High_, Optimum, Value, Ratio: Double;
  Quality: LongInt;
begin
  Lowest := ParseHTMLFloatingPointNumber(Attribute(Element, kMinAttr), 0);
  Highest := Max(ParseHTMLFloatingPointNumber(Attribute(Element, kMaxAttr), Max(1.0, Lowest)), Lowest);
  Value := NumberOf(kValueAttr, 0, Lowest, Highest);
  Low_ := NumberOf(kLowAttr, Lowest, Lowest, Highest);
  High_ := NumberOf(kHighAttr, Highest, Low_, Highest);
  Optimum := NumberOf(kOptimumAttr, (Highest + Lowest) / 2, Lowest, Highest);
  { Which end is the good one depends on where the optimum lies: below the low mark, above the high one, or between the
    two. }
  Quality := 0;
  if Optimum < Low_ then
  begin
    if Value > High_ then Quality := 2 else if Value > Low_ then Quality := 1;
  end
  else if High_ < Optimum then
  begin
    if Value < Low_ then Quality := 2 else if Value < High_ then Quality := 1;
  end
  else if (Value < Low_) or (Value > High_) then Quality := 1;
  Ratio := 0;
  if Highest > Lowest then Ratio := (Value - Lowest) / (Highest - Lowest);
  Add(Add(Add(Element.AttachShadow, kDivTag, '-webkit-meter-inner-element'), kDivTag, '-webkit-meter-bar'), kDivTag,
    '-webkit-meter-' + kNames[Quality] + '-value', '', PercentageStyle(Ratio * 100));
end;

{ --- details, and pictures that cannot be shown --- }

{ The first <summary> is always seen, all else only while it is open. Without a <summary> the word "Details" stands
  there. The hidden part stays in the document, but nobody lays it out. }
procedure TBuilder.BuildDetails(Details: TElement);
const
  kStyles: array[Boolean] of UnicodeString = ('content-visibility: hidden; display: block;', 'display: block;');
  kArrows: array[Boolean] of UnicodeString = ('disclosure-closed', 'disclosure-open');
var
  Root: TShadowRoot;
  Slot: TSlotElement;
  Summary: TElement;
  IsOpen: Boolean;
begin
  Root := Details.AttachShadow;
  IsOpen := Details.HasAttribute(kOpenAttr);
  Summary := Details.FirstElementChild;
  while (Summary <> nil) and (Summary.HTMLTag <> kSummaryTag) do Summary := NextElementSibling(Summary);
  Slot := AddSlot(Root, '', 'details-summary', '');
  if Summary <> nil then Slot.Assign(Summary)
  else AddText(Add(Slot, kSummaryTag, '', '', 'display: list-item; counter-increment: list-item 0; list-style: ' +
    kArrows[IsOpen] + ' inside;'), 'Details');
  AssignAll(AddSlot(Root, 'details-content', 'details-content', kStyles[IsOpen]), Details, Summary);
end;

{ What is shown instead of a picture that failed: a small one of 16 pixels that stands for a broken picture, and the
  text for it. }
procedure TBuilder.BuildAltText(Element: TElement; const Text: UnicodeString);
var Container, Image: TShadowPartElement;
begin
  Container := Add(Element.AttachShadow, kSpanTag, '', 'alttext-container', '', TShadowPart.kAltTextContainer);
  Image := Add(Container, kImgTag, '', 'alttext-image', 'margin: 0px;', TShadowPart.kAltTextImage);
  Image.SetAttribute(TQualifiedName(kWidthAttr), TAtomicString.Create('16'));
  Image.SetAttribute(TQualifiedName(kHeightAttr), TAtomicString.Create('16'));
  Image.SetAttribute(TQualifiedName(kAlignAttr), TAtomicString.Create('left'));
  AddText(Add(Container, kSpanTag, '', 'alttext'), Text);
end;

{ is there no address at all? One that is there and empty is a picture that failed, but one of spaces is not }
function HasNoSource(Image: TElement): Boolean;
var Source: UnicodeString;
begin
  if (Image.ParentElement <> nil) and (Image.ParentElement.HTMLTag = kPictureTag) then Exit(False);
  Source := Attribute(Image, kSrcAttr) + Attribute(Image, kSrcsetAttr);
  if Source = '' then
    Result := not Image.HasAttribute(kSrcAttr) and not Image.HasAttribute(kSrcsetAttr)
  else
    Result := StripLeadingAndTrailingHTMLSpaces(Source) = '';
end;

procedure TBuilder.BuildImage(Image: TElement; IsBroken: TIsBrokenImage);
var Text: UnicodeString;
begin
  Text := Attribute(Image, kAltAttr);
  if not Image.HasAttribute(kAltAttr) then Text := Attribute(Image, kTitleAttr);
  { one that has nothing at all just stays empty }
  if (Text = '') and HasNoSource(Image) or not IsBroken(Image) then Exit;
  BuildAltText(Image, Text);
end;

{ It is for <selectedcontent>, a new element in which a list shows what was chosen, with its pictures. }
procedure FillSelectedContents(Select: TElement);
var
  Place: TElement;
  Option, Child: TNode;

  { one within an option, or within another one, would never come to an end }
  function IsDisabled: Boolean;
  var
    Around: TNode;
  begin
    Around := Place.ParentNode;
    while (Around <> Select) and not (Around.IsElementNode and
      (TElement(Around).HTMLTag in [kOptionTag, kSelectedcontentTag, kSelectTag])) do Around := Around.ParentNode;
    Result := Around <> Select;
    Around := Select.ParentNode;
    while (Around <> nil) and not Result do
    begin
      Result := Around.IsElementNode and
        (TElement(Around).HTMLTag in [kOptionTag, kSelectedcontentTag, kSelectTag]);
      Around := Around.ParentNode;
    end;
  end;

begin
  Place := Select.FirstDescendantWithTag(TQualifiedName(kSelectedcontentTag));
  if (Place = nil) or Select.HasAttribute(TQualifiedName(kMultipleAttr)) then Exit;
  Option := SelectedOption(Select);
  while Place <> nil do
  begin
    if (Place.HTMLTag = kSelectedcontentTag) and not IsDisabled then
    begin
      Place.RemoveChildren;
      if Option <> nil then
      begin
        Child := Option.FirstChild;
        while Child <> nil do
        begin
          Place.AppendChild(Child.CloneNode(True));
          Child := Child.NextSibling;
        end;
      end;
    end;
    Place := NextElement(Place, Select);
  end;
end;

{ The buttons and bars below a film or sound. }
procedure TBuilder.BuildMedia(Media: TElement; InfoOf: TInfoOfMedia; const State: TMediaControlsState);
var
  Info: TMediaInfo;
begin
  if Assigned(InfoOf) then Info := InfoOf(Media) else Info := NoMedia;
  Media.AttachShadow;
  BuildMediaControls(Media, Info, State);
end;

{ For a slider that is not part of a page, as those of films. }
procedure BuildSliderParts(Input: TElement);
var
  Builder: TBuilder;
begin
  Builder.Document := Input.GetDocument;
  Builder.BuildSlider(Input);
end;

procedure BuildShadowTrees(Document: TDocument; IsBroken: TIsBrokenImage; InfoOf: TInfoOfMedia; HasScripts: Boolean;
  IsLive: Boolean = False; Root: TElement = nil);
var
  Builder: TBuilder;

  procedure BuildWithin(Root: TNode); forward;

  { What Element itself is made of, if it is one of these. False if a script has made its tree; all in it is done then }
  function BuildOne(Element: TElement): Boolean;
  var
    FirstState, State: TMediaControlsState;
  begin
    Result := (Element.ShadowRoot = nil) or (Element.ShadowRoot.Mode = TShadowRootMode.kUserAgentMode);
    { there may be such elements in there too }
    if not Result then
    begin
      BuildWithin(Element.ShadowRoot);
      Exit;
    end;
    if MediaControlsOf(Element) <> nil then State := MediaControlsOf(Element).State
    else State := FirstState;
    if Element.ShadowRoot <> nil then Element.DetachShadow;
    case Element.HTMLTag of
      kInputTag: Builder.BuildInput(Element, IsBroken);
      kTextareaTag: Builder.BuildTextArea(Element);
      kSelectTag:
        begin
          if not IsLive then FillSelectedContents(Element);
          Builder.BuildSelect(Element);
        end;
      kOptionTag: Builder.BuildOption(Element);
      kOptgroupTag: Builder.BuildGroup(Element);
      kProgressTag: Builder.BuildProgress(Element);
      kMeterTag: Builder.BuildMeter(Element);
      kDetailsTag: Builder.BuildDetails(Element);
      kImgTag: Builder.BuildImage(Element, IsBroken);
      { without scripts nobody else could make it play }
      kAudioTag, kVideoTag:
        if not HasScripts or Element.HasAttribute(kControlsAttr) then Builder.BuildMedia(Element, InfoOf, State);
    end;
  end;

  procedure BuildWithin(Root: TNode);
  var
    Element: TElement;
  begin
    Element := NextElement(Root, Root);
    while Element <> nil do
    begin
      BuildOne(Element);
      Element := NextElement(Element, Root);
    end;
  end;

begin
  Builder.Document := Document;
  if Root = nil then BuildWithin(Document)
  else
  begin
    BuildOne(Root);
    BuildWithin(Root);
  end;
end;

end.
