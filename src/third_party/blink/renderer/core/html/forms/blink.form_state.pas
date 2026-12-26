{ blink.form_state - what the controls of forms are like on a page that nobody
  has touched yet: which are checked, may not be used, have to be filled in,
  and so on. Selectors such as :checked and :disabled ask it. After Chromium
  150's third_party/blink/renderer/core/html/forms/: html_form_control_element.*,
  listed_element.*, html_input_element.*, input_type.* and those that descend
  from it, html_select_element.*, html_option_element.*,
  html_opt_group_element.*, html_form_element.*, html_field_set_element.* and
  text_control_element.*. (C) 1999 Lars Knoll, (C) 1999 Antti Koivisto, (C)
  2000 Dirk Mueller, Copyright (C) 2004-2011 Apple Inc., (C) 2006 Alexey
  Proskuryakov, (C) 2010-2014 Google Inc. Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and
  LICENSE.

  What is different here:
  - All is worked out from the attributes, each time that one asks. The
    elements get a state of their own when there are scripts and somebody who
    types.
  - Patterns are not looked at, as that takes regular expressions, which come
    with JavaScript. Nor are the steps of dates. }
unit blink.form_state;

{$mode delphi}{$H+}

interface

uses blink.dom;

type
  TInputType = (kText, kHidden, kSearch, kTel, kUrl, kEmail, kPassword, kDate, kMonth, kWeek, kTime, kDateTimeLocal,
    kNumber, kRange, kColor, kCheckbox, kRadio, kFile, kSubmit, kImage, kReset, kButton);

{ kText if the attribute is missing or wrong }
function GetInputType(Input: TElement): TInputType;
{ an input that somebody types text or a number into }
function IsTextField(Element: TElement): Boolean;
{ to which form it belongs, or nil }
function FormOwner(Control: TElement): TElement;
{ button, input, select, textarea, fieldset, output }
function IsFormControl(Element: TElement): Boolean;
{ also for optgroup and option }
function IsEnabled(Element: TElement): Boolean;
function IsDisabled(Element: TElement): Boolean;
{ of a checkbox or a radio button }
function IsChecked(Input: TElement): Boolean;
function IsSelected(Option: TElement): Boolean;
{ one that shows what may be chosen in a list of its own }
function IsMenuList(Select: TElement): Boolean;
{ does appearance: base-select do something for it? }
function SupportsBaseSelect(Element: TElement): Boolean;
{ is it what is submitted, checked or chosen if one does nothing? }
function IsDefaultControl(Element: TElement): Boolean;
function IsRequiredControl(Element: TElement): Boolean;
function IsOptionalControl(Element: TElement): Boolean;
{ may somebody write in it? For all elements }
function IsReadWrite(Element: TElement): Boolean;
function IsPlaceholderShown(Element: TElement): Boolean;
function IsIndeterminate(Element: TElement): Boolean;
{ does it make sense to ask whether it is filled in right, and is it? }
function CanBeValidated(Element: TElement): Boolean;
function IsValid(Element: TElement): Boolean;
function IsInRange(Input: TElement): Boolean;
function IsOutOfRange(Input: TElement): Boolean;
{ the choices of a select, one after the other: Previous is the select itself for the first. nil after the last }
function NextOption(Previous: TNode; Select: TElement): TElement;
{ which one is chosen if there can only be one, or nil }
function SelectedOption(Select: TElement): TElement;
{ a number as HTML has it: no plus before it, no point at the end, nothing around it }
function ParseNumber(const Text: UnicodeString; out Value: Double): Boolean;
{ is it a date or a time as inputs of that type have it? }
function IsTemporalValue(Kind: TInputType; const Text: UnicodeString): Boolean;
{ the one that it names, or nil }
function DatalistOf(Input: TElement): TElement;
function HasDatalist(Input: TElement): Boolean;
{ where the thumb of a slider is, from 0 to 1 }
function SliderRatio(Input: TElement): Double;
{ the same for each value in its datalist that it can have }
function SliderTicks(Input: TElement): TArray<Double>;
{ how much of a progress element is done, from 0 to 1. -1 if nobody knows }
function ProgressPosition(Element: TElement): Double;
{ what is submitted for it }
function OptionValue(Option: TElement): UnicodeString;
{ that of an input or a textarea at the beginning, without what may not be in it }
function InitialValue(Control: TElement): UnicodeString;

implementation

uses
  Math, SysUtils, base.strings.string_view, blink.atomic_string, blink.qualified_name, blink.string_functions,
  blink.html_elements, blink.html_parser_idioms, url.gurl;

const
  kInputTypeNames: array[TInputType] of UnicodeString = ('text', 'hidden', 'search', 'tel', 'url', 'email', 'password',
    'date', 'month', 'week', 'time', 'datetime-local', 'number', 'range', 'color', 'checkbox', 'radio', 'file',
    'submit',
    'image', 'reset', 'button');
  kTextTypes = [kText, kSearch, kTel, kUrl, kEmail, kPassword];
  kTemporalTypes = [kDate, kMonth, kWeek, kTime, kDateTimeLocal];
  { those that somebody types something into }
  kTypedTypes = kTextTypes + kTemporalTypes + [kNumber];

function Has(Element: TElement; Attr: THTMLAttr): Boolean; inline;
begin
  Result := Element.HasAttribute(Attr);
end;

function GetInputType(Input: TElement): TInputType;
var Name: UnicodeString;
begin
  Name := Input.GetAttribute(TQualifiedName(kTypeAttr));
  for Result := Low(TInputType) to High(TInputType) do
    if EqualIgnoringAsciiCase(Name, kInputTypeNames[Result]) then Exit;
  Result := kText;
end;

function IsInput(Element: TElement; Kind: TInputType): Boolean;
begin
  Result := (Element.HTMLTag = kInputTag) and (GetInputType(Element) = Kind);
end;

function IsTextField(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag = kInputTag) and (GetInputType(Element) in kTextTypes + [kNumber]);
end;

function AncestorWithTag(Node: TNode; Tag: THTMLTag): TElement;
begin
  Result := Node.ParentElement;
  while (Result <> nil) and (Result.HTMLTag <> Tag) do Result := Result.ParentElement;
end;

function FormOwner(Control: TElement): TElement;
var
  Id: TAtomicString;
  Root: TNode;
begin
  if Has(Control, kFormAttr) and Control.IsConnected then
  begin
    Id := Control.GetAttribute(TQualifiedName(kFormAttr));
    Root := Control.TreeRoot;
    Result := nil;
    if not Id.IsEmpty and (Root is TContainerNode) then Result := TContainerNode(Root).GetElementById(Id);
    if (Result <> nil) and (Result.HTMLTag <> kFormTag) then Result := nil;
    Exit;
  end;
  { the parser may have put it outside of its form }
  Result := nil;
  if Control is THTMLFormAssociatedElement then Result := THTMLFormAssociatedElement(Control).Form;
  if (Result <> nil) and (Result.TreeRoot = Control.TreeRoot) then Exit;
  Result := AncestorWithTag(Control, kFormTag);
end;

function IsFormControl(Element: TElement): Boolean;
begin
  Result := Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag, kOutputTag];
end;

function FirstLegend(Fieldset: TElement): TElement;
begin
  Result := Fieldset.FirstElementChild;
  while (Result <> nil) and (Result.HTMLTag <> kLegendTag) do Result := NextElementSibling(Result);
end;

{ by itself, or by a fieldset around it }
function IsActuallyDisabled(Element: TElement): Boolean;
var Ancestor, LastLegend: TElement;
begin
  if Has(Element, kDisabledAttr) then Exit(True);
  LastLegend := nil;
  Ancestor := Element.ParentElement;
  while Ancestor <> nil do
  begin
    if Ancestor.HTMLTag = kLegendTag then LastLegend := Ancestor
    else if (Ancestor.HTMLTag = kFieldsetTag) and Has(Ancestor, kDisabledAttr) and
      ((LastLegend = nil) or (LastLegend <> FirstLegend(Ancestor))) then Exit(True);
    Ancestor := Ancestor.ParentElement;
  end;
  Result := False;
end;

{ the one that it is a choice of, or nil }
function OwnerSelect(Option: TElement): TElement;
begin
  Result := Option.ParentElement;
  while (Result <> nil) and (Result.HTMLTag <> kSelectTag) do
  begin
    if Result.HTMLTag = kDatalistTag then Exit(nil);
    Result := Result.ParentElement;
  end;
end;

function OptionIsDisabledItself(Option: TElement): Boolean;
var Group: TElement;
begin
  if Has(Option, kDisabledAttr) then Exit(True);
  Group := Option.ParentElement;
  while (Group <> nil) and not (Group.HTMLTag in [kOptgroupTag, kSelectTag]) do Group := Group.ParentElement;
  Result := (Group <> nil) and (Group.HTMLTag = kOptgroupTag) and Has(Group, kDisabledAttr);
end;

function IsDisabled(Element: TElement): Boolean;
var Select: TElement;
begin
  case Element.HTMLTag of
    kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag: Result := IsActuallyDisabled(Element);
    kOptgroupTag, kOptionTag:
    begin
      if Element.HTMLTag = kOptgroupTag then Result := Has(Element, kDisabledAttr)
      else Result := OptionIsDisabledItself(Element);
      if Result then Exit;
      Select := OwnerSelect(Element);
      Result := (Select <> nil) and IsActuallyDisabled(Select);
    end;
    else Result := False;
  end;
end;

function IsEnabled(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag, kOptgroupTag,
    kOptionTag]) and not IsDisabled(Element);
end;

{ --- checked and selected --- }

{ the next radio button of the same group, from the beginning of the tree. Previous is nil for the first }
function NextInRadioGroup(Input: TElement; const Name: TAtomicString; Form: TElement; Root: TNode;
  Previous: TElement): TElement;
begin
  if Previous = nil then Result := NextElement(Root, Root) else Result := NextElement(Previous, Root);
  while Result <> nil do
  begin
    if (Result.HTMLTag = kInputTag) and (Result.GetAttribute(TQualifiedName(kNameAttr)) = Name) and
      IsInput(Result, kRadio) and (FormOwner(Result) = Form) then Exit;
    Result := NextElement(Result, Root);
  end;
end;

{ the one that is checked: that which said so last; and is one of them required? }
procedure LookAtRadioGroup(Input: TElement; out Checked: TElement; out IsRequired: Boolean);
var
  Other, Form: TElement;
  Root: TNode;
  Name: TAtomicString;
begin
  Checked := nil;
  IsRequired := False;
  Name := Input.GetAttribute(TQualifiedName(kNameAttr));
  if Name.IsEmpty then
  begin
    if Has(Input, kCheckedAttr) then Checked := Input;
    Exit;
  end;
  Form := FormOwner(Input);
  Root := Input.TreeRoot;
  Other := NextInRadioGroup(Input, Name, Form, Root, nil);
  while Other <> nil do
  begin
    if Has(Other, kCheckedAttr) then Checked := Other;
    if Has(Other, kRequiredAttr) then IsRequired := True;
    Other := NextInRadioGroup(Input, Name, Form, Root, Other);
  end;
end;

function IsChecked(Input: TElement): Boolean;
var
  Checked: TElement;
  IsRequired: Boolean;
begin
  if (Input.HTMLTag <> kInputTag) or not Has(Input, kCheckedAttr) then Exit(False);
  case GetInputType(Input) of
    kCheckbox: Result := True;
    kRadio:
    begin
      LookAtRadioGroup(Input, Checked, IsRequired);
      Result := Checked = Input;
    end;
    else Result := False;
  end;
end;

{ a number of at least 0, as attributes have it; else Default }
function ParseCount(const Text: UnicodeString; Default: LongInt): LongInt;
var
  I: SizeInt;
  Value: Int64;
begin
  I := 1;
  while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
  if (I <= Length(Text)) and (Text[I] = '+') then Inc(I);
  if (I > Length(Text)) or not IsAsciiDigit(Text[I]) then Exit(Default);
  Value := 0;
  while (I <= Length(Text)) and IsAsciiDigit(Text[I]) do
  begin
    Value := Value * 10 + Ord(Text[I]) - Ord('0');
    if Value > High(LongInt) then Exit(Default);
    Inc(I);
  end;
  Result := Value;
end;

function SizeOfSelect(Select: TElement): LongInt; inline;
begin
  Result := ParseCount(Select.GetAttribute(TQualifiedName(kSizeAttr)), 0);
end;

function IsMenuList(Select: TElement): Boolean;
begin
  if Has(Select, kMultipleAttr) then Result := Has(Select, kSizeAttr) and (SizeOfSelect(Select) = 1)
  else Result := SizeOfSelect(Select) <= 1;
end;

function SupportsBaseSelect(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag = kSelectTag) and not (Has(Element, kMultipleAttr) and IsMenuList(Element));
end;

function NextOption(Previous: TNode; Select: TElement): TElement;
begin
  Result := NextElement(Previous, Select);
  while Result <> nil do
  begin
    if Result.HTMLTag = kOptionTag then Exit;
    if not (Result.HTMLTag in [kSelectTag, kDatalistTag]) then Result := NextElement(Result, Select)
    else
    begin
      Previous := NextNodeSkippingChildren(Result, Select);
      while (Previous <> nil) and not Previous.IsElementNode do Previous := NextNode(Previous, Select);
      if Previous = nil then Exit(nil);
      Result := TElement(Previous);
    end;
  end;
end;

function SelectedOption(Select: TElement): TElement;
var Option, FirstEnabled: TElement;
begin
  Result := nil;
  FirstEnabled := nil;
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    if Has(Option, kSelectedAttr) then Result := Option;
    if (FirstEnabled = nil) and not OptionIsDisabledItself(Option) then FirstEnabled := Option;
    Option := NextOption(Option, Select);
  end;
  if (Result = nil) and (SizeOfSelect(Select) <= 1) then Result := FirstEnabled;
end;

function IsSelected(Option: TElement): Boolean;
var Select: TElement;
begin
  if Option.HTMLTag <> kOptionTag then Exit(False);
  Select := OwnerSelect(Option);
  if (Select = nil) or Has(Select, kMultipleAttr) then Exit(Has(Option, kSelectedAttr));
  Result := SelectedOption(Select) = Option;
end;

function HasSubmitType(Button: TElement): Boolean;
var Kind: UnicodeString;
begin
  Kind := Button.GetAttribute(TQualifiedName(kTypeAttr));
  Result := not EqualIgnoringAsciiCase(Kind, 'reset') and not EqualIgnoringAsciiCase(Kind, 'button');
end;

function IsSubmitButton(Element: TElement): Boolean;
begin
  case Element.HTMLTag of
    kInputTag: Result := GetInputType(Element) in [kSubmit, kImage];
    kButtonTag: Result := HasSubmitType(Element) and (OwnerSelect(Element) = nil);
    else Result := False;
  end;
end;

function IsDefaultControl(Element: TElement): Boolean;
var Form, Other: TElement;
begin
  case Element.HTMLTag of
    kOptionTag: Exit(Has(Element, kSelectedAttr));
    kInputTag: if GetInputType(Element) in [kCheckbox, kRadio] then Exit(Has(Element, kCheckedAttr));
    kButtonTag:;
    else Exit(False);
  end;
  if not IsSubmitButton(Element) then Exit(False);
  Form := FormOwner(Element);
  if Form = nil then Exit(False);
  Other := NextElement(Element.TreeRoot);
  while (Other <> nil) and not (IsSubmitButton(Other) and (FormOwner(Other) = Form)) do Other := NextElement(Other);
  Result := Other = Element;
end;

function IsRequiredControl(Element: TElement): Boolean;
begin
  if not Has(Element, kRequiredAttr) then Exit(False);
  case Element.HTMLTag of
    kInputTag: Result := not (GetInputType(Element) in [kHidden, kRange, kColor, kSubmit, kImage, kReset, kButton]);
    kSelectTag, kTextareaTag: Result := True;
    else Result := False;
  end;
end;

function IsOptionalControl(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag]) and not IsRequiredControl(Element);
end;

function IsReadWrite(Element: TElement): Boolean;
var
  Ancestor: TElement;
  Value: UnicodeString;
begin
  case Element.HTMLTag of
    kInputTag: Exit((GetInputType(Element) in kTypedTypes) and not Has(Element, kReadonlyAttr) and
      not IsActuallyDisabled(Element));
    kTextareaTag: Exit(not Has(Element, kReadonlyAttr) and not IsActuallyDisabled(Element));
  end;
  Ancestor := Element;
  while Ancestor <> nil do
  begin
    if Ancestor.IsHTMLElement and Has(Ancestor, kContenteditableAttr) then
    begin
      Value := Ancestor.GetAttribute(TQualifiedName(kContenteditableAttr));
      if (Value = '') or EqualIgnoringAsciiCase(Value, 'true') or
        EqualIgnoringAsciiCase(Value, 'plaintext-only') then Exit(True);
      if EqualIgnoringAsciiCase(Value, 'false') then Exit(False);
    end;
    Ancestor := Ancestor.ParentElement;
  end;
  Result := False;
end;

{ --- values --- }

function DatalistOf(Input: TElement): TElement;
var
  Id: TAtomicString;
begin
  if (Input.HTMLTag <> kInputTag) or not Input.IsConnected then Exit(nil);
  Id := Input.GetAttribute(TQualifiedName(kListAttr));
  if Id.IsEmpty then Exit(nil);
  Result := Input.GetDocument.GetElementById(Id);
  if (Result <> nil) and (Result.HTMLTag <> kDatalistTag) then Result := nil;
end;

function HasDatalist(Input: TElement): Boolean;
begin
  Result := DatalistOf(Input) <> nil;
end;

function WithoutLineBreaks(const Text: UnicodeString): UnicodeString;
var C: WideChar;
begin
  Result := '';
  for C in Text do
    if (C <> #10) and (C <> #13) then Result := Result + C;
end;

function ParseNumber(const Text: UnicodeString; out Value: Double): Boolean;
var
  I: SizeInt;
  Code: LongInt;
begin
  Value := 0;
  if (Text = '') or not (IsAsciiDigit(Text[1]) or (Text[1] = '-') or (Text[1] = '.')) or
    (Text[Length(Text)] = '.') then Exit(False);
  for I := 1 to Length(Text) do
    if not IsAsciiDigit(Text[I]) and (Pos(Text[I], '-+.eE') = 0) then Exit(False);
  Val(RawByteString(Text), Value, Code);
  Result := (Code = 0) and not IsInfinite(Value) and not IsNan(Value);
end;

function SliderRatio(Input: TElement): Double;

  function NumberOf(Attr: THTMLAttr; const Default: Double): Double;
  begin
    if not ParseNumber(Input.GetAttribute(TQualifiedName(Attr)), Result) then Result := Default;
  end;

var
  Value, Lowest, Highest, Step, Rounded: Double;
  Text: UnicodeString;
begin
  Lowest := NumberOf(kMinAttr, 0);
  Highest := NumberOf(kMaxAttr, 100);
  if Highest <= Lowest then Exit(0);
  Value := NumberOf(kValueAttr, (Lowest + Highest) / 2);
  Value := Max(Lowest, Min(Value, Highest));
  Text := Input.GetAttribute(TQualifiedName(kStepAttr));
  if not EqualIgnoringAsciiCase(Text, 'any') then
  begin
    if not ParseNumber(Text, Step) or (Step <= 0) then Step := 1;
    Rounded := (Value - NumberOf(kMinAttr, NumberOf(kValueAttr, 0))) / Step;
    Rounded := NumberOf(kMinAttr, NumberOf(kValueAttr, 0)) + Floor(Rounded + 0.5) * Step;
    if Rounded > Highest then Rounded := Rounded - Step
    else if Rounded < Lowest then Rounded := Rounded + Step;
    if (Rounded >= Lowest) and (Rounded <= Highest) then Value := Rounded;
  end;
  Result := (Value - Lowest) / (Highest - Lowest);
end;

function SliderTicks(Input: TElement): TArray<Double>;
var
  List, Option: TElement;
  Lowest, Highest, Step, Base, Value, Steps: Double;
begin
  Result := nil;
  List := DatalistOf(Input);
  if List = nil then Exit;
  if not ParseNumber(Input.GetAttribute(TQualifiedName(kMinAttr)), Lowest) then Lowest := 0;
  if not ParseNumber(Input.GetAttribute(TQualifiedName(kMaxAttr)), Highest) then Highest := 100;
  if Highest <= Lowest then Exit;
  if EqualIgnoringAsciiCase(Input.GetAttribute(TQualifiedName(kStepAttr)), 'any') then Step := 0
  else if not ParseNumber(Input.GetAttribute(TQualifiedName(kStepAttr)), Step) or (Step <= 0) then Step := 1;
  if not ParseNumber(Input.GetAttribute(TQualifiedName(kMinAttr)), Base) and
    not ParseNumber(Input.GetAttribute(TQualifiedName(kValueAttr)), Base) then Base := 0;
  Option := NextElement(List, List);
  while Option <> nil do
  begin
    if (Option.HTMLTag = kOptionTag) and not IsDisabled(Option) and ParseNumber(OptionValue(Option), Value) and
      (Value >= Lowest) and (Value <= Highest) then
    begin
      Steps := 0;
      if Step > 0 then Steps := (Value - Base) / Step;
      if Abs(Steps - Round(Steps)) < 1e-9 then Insert((Value - Lowest) / (Highest - Lowest), Result, Length(Result));
    end;
    Option := NextElement(Option, List);
  end;
end;

function ProgressPosition(Element: TElement): Double;
var Highest: Double;
begin
  if not Has(Element, kValueAttr) then Exit(-1);
  Highest := ParseHTMLFloatingPointNumber(Element.GetAttribute(TQualifiedName(kMaxAttr)), 1);
  if Highest <= 0 then Highest := 1;
  Result := Min(Max(0, ParseHTMLFloatingPointNumber(Element.GetAttribute(TQualifiedName(kValueAttr)), 0)), Highest)
    / Highest;
end;

{ Two digits of Text at I. -1 if there are none }
function TwoDigits(const Text: UnicodeString; I: SizeInt): LongInt;
begin
  if (I + 1 > Length(Text)) or not IsAsciiDigit(Text[I]) or not IsAsciiDigit(Text[I + 1]) then Exit(-1);
  Result := (Ord(Text[I]) - Ord('0')) * 10 + Ord(Text[I + 1]) - Ord('0');
end;

{ 53 if it begins with a Thursday, or is a leap year that begins with a Wednesday }
function WeeksOfYear(Year: LongInt): LongInt;
begin
  case DayOfWeek(EncodeDate(Year, 1, 1)) of
    5: Result := 53;
    4: Result := 52 + Ord(IsLeapYear(Year));
    else Result := 52;
  end;
end;

{ comparing two of them as text gives the earlier one }
function IsTemporalValue(Kind: TInputType; const Text: UnicodeString): Boolean;

  function IsTime(const Text: UnicodeString): Boolean;
  var I: SizeInt;
  begin
    if not InRange(TwoDigits(Text, 1), 0, 23) or (Copy(Text, 3, 1) <> ':') or
      not InRange(TwoDigits(Text, 4), 0, 59) then
      Exit(False);
    if Length(Text) = 5 then Exit(True);
    if (Text[6] <> ':') or not InRange(TwoDigits(Text, 7), 0, 59) then Exit(False);
    if Length(Text) = 8 then Exit(True);
    if (Text[9] <> '.') or not InRange(Length(Text), 10, 12) then Exit(False);
    for I := 10 to Length(Text) do
      if not IsAsciiDigit(Text[I]) then Exit(False);
    Result := True;
  end;

var Year, Month: LongInt;
begin
  if Kind = kTime then Exit(IsTime(Text));
  if (TwoDigits(Text, 1) < 0) or (TwoDigits(Text, 3) < 0) or (Copy(Text, 5, 1) <> '-') then Exit(False);
  Year := TwoDigits(Text, 1) * 100 + TwoDigits(Text, 3);
  if Year = 0 then Exit(False);
  if Kind = kWeek then
    Exit((Length(Text) = 8) and (Text[6] = 'W') and InRange(TwoDigits(Text, 7), 1, WeeksOfYear(Year)));
  Month := TwoDigits(Text, 6);
  if not InRange(Month, 1, 12) then Exit(False);
  if Kind = kMonth then Exit(Length(Text) = 7);
  if (Copy(Text, 8, 1) <> '-') or not InRange(TwoDigits(Text, 9), 1, MonthDays[IsLeapYear(Year), Month]) then
    Exit(False);
  if Kind = kDate then Exit(Length(Text) = 10);
  Result := (Length(Text) > 10) and ((Text[11] = 'T') or (Text[11] = ' ')) and IsTime(Copy(Text, 12, MaxInt));
end;

function InitialValue(Control: TElement): UnicodeString;
var
  Kind: TInputType;
  Number: Double;
begin
  if Control.HTMLTag = kTextareaTag then Exit(Control.TextContent);
  Result := Control.GetAttribute(TQualifiedName(kValueAttr));
  Kind := GetInputType(Control);
  case Kind of
    kText, kSearch, kTel, kPassword: Result := WithoutLineBreaks(Result);
    kUrl, kEmail: Result := WithoutLineBreaks(StripLeadingAndTrailingHTMLSpaces(Result));
    kDate, kMonth, kWeek, kTime, kDateTimeLocal: if not IsTemporalValue(Kind, Result) then Result := '';
    kNumber: if not ParseNumber(Result, Number) then Result := '';
    kFile: Result := '';
  end;
end;

function IsPlaceholderShown(Element: TElement): Boolean;
begin
  if not Has(Element, kPlaceholderAttr) then Exit(False);
  if Element.HTMLTag = kInputTag then
  begin
    if not (GetInputType(Element) in kTextTypes + [kNumber]) then Exit(False);
  end
  else if Element.HTMLTag <> kTextareaTag then Exit(False);
  Result := InitialValue(Element) = '';
end;

function IsIndeterminate(Element: TElement): Boolean;
var
  Checked: TElement;
  IsRequired: Boolean;
begin
  if Element.HTMLTag = kProgressTag then Exit(not Has(Element, kValueAttr));
  if not IsInput(Element, kRadio) then Exit(False);
  LookAtRadioGroup(Element, Checked, IsRequired);
  Result := Checked = nil;
end;

function CanBeValidated(Element: TElement): Boolean;
var Kind: TInputType;
begin
  case Element.HTMLTag of
    kFormTag, kFieldsetTag: Exit(True);
    kSelectTag:;
    kTextareaTag: if Has(Element, kReadonlyAttr) then Exit(False);
    kButtonTag: if not HasSubmitType(Element) then Exit(False);
    kInputTag:
    begin
      Kind := GetInputType(Element);
      if (Kind in [kHidden, kImage, kReset, kButton]) or Has(Element, kReadonlyAttr) then Exit(False);
    end;
    else Exit(False);
  end;
  Result := not IsActuallyDisabled(Element) and (AncestorWithTag(Element, kDatalistTag) = nil);
end;

type
  TLimits = record
    HasMinimum, HasMaximum: Boolean;
    { less than 0 if the value is less than it }
    ToMinimum, ToMaximum: LongInt;
  end;

{ False if the input has no value, or is not one that can have limits }
function CompareWithLimits(Input: TElement; out Limits: TLimits): Boolean;

  function Compare(Kind: TInputType; const Value: UnicodeString; Attr: THTMLAttr; out Order: LongInt): Boolean;
  var
    Limit: UnicodeString;
    A, B: Double;
  begin
    Order := 0;
    Limit := Input.GetAttribute(TQualifiedName(Attr));
    if Kind <> kNumber then
    begin
      Result := IsTemporalValue(Kind, Limit);
      if Result then Order := CompareStr(RawByteString(Value), RawByteString(Limit));
      Exit;
    end;
    Result := ParseNumber(Limit, B);
    if Result and ParseNumber(Value, A) then Order := CompareValue(A, B);
  end;

var
  Kind: TInputType;
  Value: UnicodeString;
begin
  Limits := Default(TLimits);
  if Input.HTMLTag <> kInputTag then Exit(False);
  Kind := GetInputType(Input);
  if not (Kind in kTemporalTypes + [kNumber]) then Exit(False);
  Value := InitialValue(Input);
  Limits.HasMinimum := Compare(Kind, Value, kMinAttr, Limits.ToMinimum);
  Limits.HasMaximum := Compare(Kind, Value, kMaxAttr, Limits.ToMaximum);
  Result := Value <> '';
end;

function IsInRange(Input: TElement): Boolean;
var Limits: TLimits;
begin
  if not CanBeValidated(Input) or (Input.HTMLTag <> kInputTag) then Exit(False);
  { its value is always put between them }
  if GetInputType(Input) = kRange then Exit(True);
  if not (GetInputType(Input) in kTemporalTypes + [kNumber]) then Exit(False);
  if not CompareWithLimits(Input, Limits) then Exit(True);
  Result := (Limits.HasMinimum or Limits.HasMaximum) and (Limits.ToMinimum >= 0) and (Limits.ToMaximum <= 0);
end;

function IsOutOfRange(Input: TElement): Boolean;
var Limits: TLimits;
begin
  Result := CanBeValidated(Input) and CompareWithLimits(Input, Limits) and
    ((Limits.ToMinimum < 0) or (Limits.ToMaximum > 0));
end;

{ from evening to morning }
function HasReversedRange(Input: TElement): Boolean;
begin
  Result := (GetInputType(Input) = kTime) and
    (CompareStr(RawByteString(UnicodeString(Input.GetAttribute(TQualifiedName(kMinAttr)))),
      RawByteString(UnicodeString(Input.GetAttribute(TQualifiedName(kMaxAttr))))) > 0);
end;

{ :in-range and :out-of-range do not know about a time from evening to morning, but :valid does }
function IsWithinLimits(Input: TElement): Boolean;
var Limits: TLimits;
begin
  if not CompareWithLimits(Input, Limits) then Exit(True);
  if Limits.HasMinimum and Limits.HasMaximum and HasReversedRange(Input) then
    Result := (Limits.ToMinimum >= 0) or (Limits.ToMaximum <= 0)
  else Result := (Limits.ToMinimum >= 0) and (Limits.ToMaximum <= 0);
end;

{ is a number so many steps from the lowest one? }
function IsAtStep(Input: TElement): Boolean;
var
  Text: UnicodeString;
  Value, Step, Base, Count: Double;
begin
  Text := Input.GetAttribute(TQualifiedName(kStepAttr));
  if EqualIgnoringAsciiCase(Text, 'any') or not ParseNumber(InitialValue(Input), Value) then Exit(True);
  if not ParseNumber(Text, Step) or (Step <= 0) then Step := 1;
  { without a lowest one it goes from the value that it has at the beginning, and that is this one }
  if not ParseNumber(Input.GetAttribute(TQualifiedName(kMinAttr)), Base) then Exit(True);
  Count := (Value - Base) / Step;
  Result := Abs(Count - Round(Count)) < 1e-7;
end;

function IsEmailAddress(const Text: UnicodeString): Boolean;
const kOthers: UnicodeString = '!#$%&''*+/=?^_`{|}~.-';
var
  I, At, Start: SizeInt;
begin
  At := Pos('@', Text);
  if At < 2 then Exit(False);
  for I := 1 to At - 1 do
    if not IsAsciiAlphanumeric(Text[I]) and (Pos(Text[I], kOthers) = 0) then Exit(False);
  { the names between the points }
  Start := At + 1;
  for I := At + 1 to Length(Text) + 1 do
    if (I > Length(Text)) or (Text[I] = '.') then
    begin
      if not InRange(I - Start, 1, 63) or (Text[Start] = '-') or (Text[I - 1] = '-') then Exit(False);
      Start := I + 1;
    end
    else if IsAscii(Text[I]) and not IsAsciiAlphanumeric(Text[I]) and (Text[I] <> '-') then Exit(False);
  Result := True;
end;

function AreEmailAddresses(const Text: UnicodeString; Multiple: Boolean): Boolean;
var
  Rest: UnicodeString;
  I: SizeInt;
begin
  if Text = '' then Exit(True);
  if not Multiple then Exit(IsEmailAddress(Text));
  Rest := Text + ',';
  repeat
    I := Pos(',', Rest);
    if not IsEmailAddress(StripLeadingAndTrailingHTMLSpaces(Copy(Rest, 1, I - 1))) then Exit(False);
    Delete(Rest, 1, I);
  until Rest = '';
  Result := True;
end;

function IsAddress(const Text: UnicodeString): Boolean;
var URL: TGURL;
begin
  URL := TGURL.Create(SV(Text));
  Result := URL.IsValid;
end;

function InputIsValid(Input: TElement): Boolean;
var
  Kind: TInputType;
  Value: UnicodeString;
  Checked: TElement;
  IsRequired: Boolean;
begin
  Kind := GetInputType(Input);
  Value := InitialValue(Input);
  if Kind = kRadio then
  begin
    LookAtRadioGroup(Input, Checked, IsRequired);
    if Input.GetAttribute(TQualifiedName(kNameAttr)).IsEmpty then IsRequired := Has(Input, kRequiredAttr) and
      (FormOwner(Input) <> nil);
    Exit(not IsRequired or (Checked <> nil));
  end;
  if IsRequiredControl(Input) then
  begin
    if Kind = kCheckbox then Exit(Has(Input, kCheckedAttr));
    if Value = '' then Exit(False);
  end;
  case Kind of
    kEmail: Result := AreEmailAddresses(Value, Has(Input, kMultipleAttr));
    kUrl: Result := (Value = '') or IsAddress(Value);
    kNumber: Result := IsWithinLimits(Input) and IsAtStep(Input);
    else Result := IsWithinLimits(Input);
  end;
end;

function OptionValue(Option: TElement): UnicodeString;
begin
  if Has(Option, kValueAttr) then Result := Option.GetAttribute(TQualifiedName(kValueAttr))
  else Result := SimplifyWhiteSpace(Option.TextContent);
end;

function SelectIsValid(Select: TElement): Boolean;
var Option, First: TElement;
begin
  if not Has(Select, kRequiredAttr) then Exit(True);
  First := NextOption(Select, Select);
  Option := First;
  while (Option <> nil) and not IsSelected(Option) do Option := NextOption(Option, Select);
  if Option = nil then Exit(False);
  { the first one may only say that one has to choose }
  Result := (Option <> First) or Has(Select, kMultipleAttr) or (SizeOfSelect(Select) > 1) or
    (First.ParentElement <> Select) or (OptionValue(First) <> '');
end;

{ is all that is in the form or in the fieldset valid? }
function ControlsAreValid(Owner: TElement): Boolean;
var
  Element: TElement;
  StayWithin: TNode;
begin
  if Owner.HTMLTag = kFormTag then StayWithin := Owner.TreeRoot else StayWithin := Owner;
  Element := NextElement(StayWithin, StayWithin);
  while Element <> nil do
  begin
    if (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag]) and
      ((StayWithin = Owner) or (FormOwner(Element) = Owner)) and CanBeValidated(Element) and not IsValid(Element) then
      Exit(False);
    Element := NextElement(Element, StayWithin);
  end;
  Result := True;
end;

function IsValid(Element: TElement): Boolean;
begin
  case Element.HTMLTag of
    kFormTag, kFieldsetTag: Result := ControlsAreValid(Element);
    kInputTag: Result := InputIsValid(Element);
    kSelectTag: Result := SelectIsValid(Element);
    kTextareaTag: Result := not Has(Element, kRequiredAttr) or (InitialValue(Element) <> '');
    else Result := True;
  end;
end;

end.
