{ blink.form_state - what the controls of forms are like: what is in them,
  which are checked, may not be used, have to be filled in, and so on.
  Selectors such as :checked and :disabled ask it. After Chromium 150's third_party/blink/renderer/core/html/forms/:
  html_form_control_element.*,
  listed_element.*, html_input_element.*, input_type.* and those that descend
  from it, html_select_element.*, html_option_element.*,
  html_opt_group_element.*, html_form_element.*, html_field_set_element.* and
  text_control_element.*. (C) 1999 Lars Knoll, (C) 1999 Antti Koivisto, (C)
  2000 Dirk Mueller, Copyright (C) 2004-2011 Apple Inc., (C) 2006 Alexey
  Proskuryakov, (C) 2010-2014 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later and BSD licence, see licences/lgpl-2.txt and
  LICENSE.

  What is different here:
  - What a control has of its own, such as its value once it is not that of the
    attribute any more, is in the classes here. All else is worked out from the
    attributes, each time that one asks.
  - Numbers are Double, and not decimal ones. }
unit blink.form_state;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.atomic_string, blink.qualified_name, blink.event, blink.script_wrappable, blink.dom,
  blink.html_elements, blink.date_components;

type
  { The kinds of input that the attribute type can name. The order is that of kInputTypeNames below, where the name of
    each one is. }
  TInputType = (kText, kHidden, kSearch, kTel, kUrl, kEmail, kPassword, kDate, kMonth, kWeek, kTime, kDateTimeLocal,
    kNumber, kRange, kColor, kCheckbox, kRadio, kFile, kSubmit, kImage, kReset, kButton);
  { what the property value of an input is: a value of its own, the attribute, that or on, or the name of a file }
  TValueMode = (kValueMode, kDefaultMode, kDefaultOnMode, kFilenameMode);
  { Which end of the selection moves on if somebody holds the shift key: the start, the end, or nobody knows yet. }
  TSelectionDirection = (kNoDirection, kForwardDirection, kBackwardDirection);

  { somebody can mark a part of the text in it }
  TTextControl = class(THTMLFormAssociatedElement)
  protected
    { The text once it is dirty. As long as it is not, the text comes from the attribute or the children, and this is
      empty. }
    FValue: UnicodeString;
    { In characters of the value, counted from 0. They may be beyond the end if the value has become shorter since; the
      functions below cut them off. }
    FSelectionStart, FSelectionEnd: LongInt;
  public
    { A script or a click has selected it or not, so the attribute selected has no say any more. }
    IsDirty: Boolean;
    { somebody typed the value }
    IsTyped: Boolean;
    { what a change event was last fired for }
    ValueBefore: UnicodeString;
    Direction: TSelectionDirection;
    { line ends are one character }
    function Value: UnicodeString; virtual; abstract;
    procedure SetValue(const Text: UnicodeString); virtual; abstract;
    { with a selection to look at }
    function HasSelection: Boolean; virtual;
    procedure Select(Start, Stop: LongInt; ADirection: TSelectionDirection = kNoDirection);
    function SelectionStart: LongInt;
    function SelectionEnd: LongInt;
    { What a reset of the form does to it: the value is that of the document once more. }
    procedure Reset; virtual;
  end;

  { what stands in the fields of an input for a date, of which blink.date_time_edit has the rest }
  TDateTimeEditBase = class(TGarbageCollected)
  public
    { by a script or a reset }
    procedure ValueWasSet(Input: TElement); virtual; abstract;
    { does anything stand in one of them? }
    function HasSome: Boolean; virtual; abstract;
  end;

  THTMLInputElement = class(TTextControl)
  private
    { Kept, and not worked out from the attribute each time, as a change of the kind has to do something. }
    FKind: TInputType;
    FIsChecked: Boolean;
    { of a click that somebody may still cancel }
    FWasChecked, FWasIndeterminate: Boolean;
    FCheckedBefore: THTMLInputElement;
    { Of a radio button that is checked: all others of its group are not any more. }
    procedure UncheckOthers;
    { The attribute type is another one. }
    procedure ChangeKind;
    { of the kind image }
    procedure AskForPicture;
    procedure LoadPicture;
  protected
    procedure DidInsertSubtree; override;
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure CopyStateTo(Copy: TNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const NewValue: TAtomicString; IsNull: Boolean); override;
  public
    { CheckedIsDirty: a script or a click has said whether it is checked, so the attribute has no say any more.
      IsIndeterminate is a third state that only scripts can set and that is only for the eye. }
    CheckedIsDirty, IsIndeterminate: Boolean;
    { those that somebody chose: a list of files, and their names }
    Files: TScriptWrappable;
    FileNames: array of UnicodeString;
    { nil as long as nobody has done anything with the fields }
    DateEdit: TDateTimeEditBase;
    { what a field for files says beside its button: the name of the file, or how many there are }
    function FileStatusText: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    function Value: UnicodeString; override;
    procedure SetValue(const Text: UnicodeString); override;
    function HasSelection: Boolean; override;
    { what somebody types, which may be no right value yet }
    procedure SetTyped(const Text: UnicodeString);
    procedure SetChecked(NewValue: Boolean);
    procedure Reset; override;
    function HasActivationBehavior: Boolean; override;
    procedure PreActivation(Event: TEvent); override;
    procedure CanceledActivation(Event: TEvent); override;
    procedure Activate(Event: TEvent); override;
    property Kind: TInputType read FKind;
    property IsChecked: Boolean read FIsChecked;
  end;

  THTMLTextAreaElement = class(TTextControl)
  protected
    procedure ChildrenChanged; override;
    procedure CopyStateTo(Copy: TNode); override;
  public
    function Value: UnicodeString; override;
    procedure SetValue(const Text: UnicodeString); override;
    procedure Reset; override;
  end;

  THTMLOptionElement = class(THTMLElement)
  private
    FIsSelected: Boolean;
  protected
    procedure InsertedInto(InsertionPoint: TContainerNode); override;
    procedure RemovedFrom(InsertionPoint: TContainerNode); override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    IsDirty: Boolean;
    { and those of the same select that must not be selected then are not }
    procedure SetSelected(Value: Boolean);
    property IsSelected: Boolean read FIsSelected;
  end;

  THTMLSelectElement = class(THTMLFormAssociatedElement)
  private
    { the one that is selected, if there can be only one }
    FLast: THTMLOptionElement;
    { Selects what a select shows if nobody has chosen: the last option with the attribute, or else the first that is
      not disabled. }
    procedure ResetToDefault;
  protected
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  public
    procedure Trace(Visitor: TVisitor); override;
    { nil for none }
    procedure SelectOption(Option: THTMLOptionElement; DeselectOthers: Boolean);
    function IsMultiple: Boolean;
    procedure Reset;
  end;

  { of a number or a date: which ones it may be }
  TStepRange = record
    Minimum, Maximum, Base, Step: Double;
    HasMinimum, HasMaximum, HasStep, IsReal: Boolean;
    function Mismatches(Value: Double): Boolean;
    function Clamp(Value: Double): Double;
    { the highest one that is at a step. NaN if there is none }
    function SnappedMaximum: Double;
  end;

  { why a control is not filled in right }
  TValidityFlag = (kValueMissing, kTypeMismatch, kPatternMismatch, kTooLong, kTooShort, kRangeUnderflow,
    kRangeOverflow, kStepMismatch, kBadInput, kCustomError);
  TValidityFlags = set of TValidityFlag;

var
  { lets somebody choose a file, a colour or a date for that input. False if the program cannot do that }
  OpensPicker: function(Input: THTMLInputElement): Boolean;
  { was the click on the picture that opens the calendar? }
  IsPickerClick: function(Input: THTMLInputElement): Boolean;
  { of a button that opens something or commands somebody. True if there was something to do }
  ActivateInvoker: function(Button: TElement; Event: TEvent): Boolean;
  { a click on a button of this form. Submitter is nil if it was no button }
  SubmitForm, ResetForm: procedure(Form, Submitter: TElement);
  { Pattern is a regular expression for the whole text. True if it is not a right one }
  MatchesPattern: function(const Pattern, Text: UnicodeString): Boolean;
  { of a control that is no element of HTML's own }
  ValidityOfCustom: function(Element: TElement): TValidityFlags;
  { is it a custom element that takes part in forms? }
  IsCustomControl: function(Element: TElement): Boolean;

{ kText if the attribute is missing or wrong }
function GetInputType(Input: TElement): TInputType;
{ an input that somebody types text or a number into }
function IsTextField(Element: TElement): Boolean;
{ to which form it belongs, or nil }
function FormOwner(Control: TElement): TElement;
{ button, input, select, textarea, fieldset, output }
function IsFormControl(Element: TElement): Boolean;
{ by itself, or by a fieldset around it }
function IsActuallyDisabled(Element: TElement): Boolean;
{ the select that it is a choice of, or nil }
function OwnerSelect(Option: TElement): TElement;
{ a button that submits its form }
function IsSubmitButton(Element: TElement): Boolean;
function ValueModeOf(Kind: TInputType): TValueMode;
{ what such an input makes of a value }
function SanitizedValue(Input: TElement; Kind: TInputType; const Text: UnicodeString): UnicodeString;
{ the number that stands for a value of such an input }
function NumberOfValue(Kind: TInputType; const Text: UnicodeString; out Value: Double): Boolean;
{ and back. Empty if there is none }
function TextOfNumber(Kind: TInputType; const Value: Double): UnicodeString;
{ AnyIsDefault: what step="any" means }
function StepRangeOf(Input: TElement; AnyIsDefault: Boolean = False): TStepRange;
{ an attribute with a whole number that is not negative, else Default }
function ParseCount(const Text: UnicodeString; Default: LongInt): LongInt;
function SizeOfSelect(Select: TElement): LongInt;
function ValidityOf(Element: TElement): TValidityFlags;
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
{ that of an input or a textarea }
function ControlValue(Control: TElement): UnicodeString;

implementation

uses
  Math, SysUtils, base.strings.string_view, blink.string_functions, blink.v8_binding, blink.html_parser_idioms,
  blink.css_value_text, blink.color, base.strings.string_number_conversions, url.gurl,
  blink.event_loop, blink.local_frame, blink.page_layout;

const
  kInputTypeNames: array[TInputType] of UnicodeString = ('text', 'hidden', 'search', 'tel', 'url', 'email', 'password',
    'date', 'month', 'week', 'time', 'datetime-local', 'number', 'range', 'color', 'checkbox', 'radio', 'file',
    'submit',
    'image', 'reset', 'button');
  kTextTypes = [kText, kSearch, kTel, kUrl, kEmail, kPassword];
  kTemporalTypes = [kDate, kMonth, kWeek, kTime, kDateTimeLocal];
  { those that somebody types something into }
  kTypedTypes = kTextTypes + kTemporalTypes + [kNumber];

{ Short for the question that this unit asks most. }
function Has(Element: TElement; Attr: THTMLAttr): Boolean; inline;
begin
  Result := Element.HasAttribute(Attr);
end;

{ The kind for the value of an attribute type. The spelling in capitals or not makes no difference, and any name that is
  not known is that of a text field, as the standard wants it. }
function KindOfName(const Name: UnicodeString): TInputType;
begin
  for Result := Low(TInputType) to High(TInputType) do
    if EqualIgnoringAsciiCase(Name, kInputTypeNames[Result]) then Exit;
  Result := kText;
end;

{ Real inputs know their kind already. The other way is only for an element that is no THTMLInputElement but has the
  attribute. }
function GetInputType(Input: TElement): TInputType;
begin
  if Input is THTMLInputElement then Exit(THTMLInputElement(Input).FKind);
  Result := KindOfName(Input.GetAttribute(TQualifiedName(kTypeAttr)));
end;

{ Is it an input, and one of this kind? }
function IsInput(Element: TElement; Kind: TInputType): Boolean;
begin
  Result := (Element.HTMLTag = kInputTag) and (GetInputType(Element) = Kind);
end;

function IsTextField(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag = kInputTag) and (GetInputType(Element) in kTextTypes + [kNumber]);
end;

{ The nearest element around Node with this tag, or nil. }
function AncestorWithTag(Node: TNode; Tag: THTMLTag): TElement;
begin
  Result := Node.ParentElement;
  while (Result <> nil) and (Result.HTMLTag <> Tag) do Result := Result.ParentElement;
end;

{ The form owner of the standard, which is found in three ways, one after the other: by the attribute form, by what the
  parser has written down, and by the tree. }
function FormOwner(Control: TElement): TElement;
var
  Id: TAtomicString;
  Root: TNode;
begin
  { The attribute form names a form by its id and overrules all else, even if it names none. It counts only within a
    tree that is in a document. }
  if Has(Control, kFormAttr) and Control.IsConnected then
  begin
    Id := Control.GetAttribute(TQualifiedName(kFormAttr));
    Root := Control.TreeRoot;
    Result := nil;
    if not Id.IsEmpty and (Root is TContainerNode) then Result := TContainerNode(Root).GetElementById(Id);
    { An id of something else than a form is as good as none. }
    if (Result <> nil) and (Result.HTMLTag <> kFormTag) then Result := nil;
    Exit;
  end;
  { the parser may have put it outside of its form }
  Result := nil;
  if Control is THTMLFormAssociatedElement then Result := THTMLFormAssociatedElement(Control).Form;
  if (Result <> nil) and (Result.TreeRoot = Control.TreeRoot) then Exit;
  { Else it is the form around it, if there is one. }
  Result := AncestorWithTag(Control, kFormTag);
end;

{ The elements that HTML calls listed: those that form.elements and fieldset.elements have, except for object and custom
  elements. }
function IsFormControl(Element: TElement): Boolean;
begin
  Result := Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag, kOutputTag];
end;

{ The legend that a fieldset shows as its title. Controls in it can be used even if the fieldset is disabled. }
function FirstLegend(Fieldset: TElement): TElement;
begin
  Result := Fieldset.FirstElementChild;
  while (Result <> nil) and (Result.HTMLTag <> kLegendTag) do Result := NextElementSibling(Result);
end;

{ By its own attribute, or by that of any fieldset around it. LastLegend is the outermost legend found so far on the way
  up: if it is the title of the fieldset, the control is in that title, and stays usable. }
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

{ Goes up from an option or optgroup. A datalist in between means that the option is only a proposal for an input, and
  belongs to no select. }
function OwnerSelect(Option: TElement): TElement;
begin
  Result := Option.ParentElement;
  while (Result <> nil) and (Result.HTMLTag <> kSelectTag) do
  begin
    if Result.HTMLTag = kDatalistTag then Exit(nil);
    Result := Result.ParentElement;
  end;
end;

{ Without regard to the select: by its own attribute or by that of the group that it is in. }
function OptionIsDisabledItself(Option: TElement): Boolean;
var Group: TElement;
begin
  if Has(Option, kDisabledAttr) then Exit(True);
  Group := Option.ParentElement;
  while (Group <> nil) and not (Group.HTMLTag in [kOptgroupTag, kSelectTag]) do Group := Group.ParentElement;
  Result := (Group <> nil) and (Group.HTMLTag = kOptgroupTag) and Has(Group, kDisabledAttr);
end;

{ What the selector :disabled matches. An option is also disabled if its whole select is. }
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
    { Other elements are neither enabled nor disabled. }
    else Result := False;
  end;
end;

{ What :enabled matches. It is not just the contrary of IsDisabled: a paragraph is neither. }
function IsEnabled(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag, kOptgroupTag,
    kOptionTag]) and not IsDisabled(Element);
end;

{ --- checked and selected --- }

{ The next radio button of the same group, from the beginning of the tree. Previous is nil for the first one. A group is
  made of all with the same name, the same form and in the same tree. }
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

{ Goes through the group of Input once and says which one of it is checked, and whether one of them is required, for
  then all of them are. }
procedure LookAtRadioGroup(Input: TElement; out Checked: TElement; out IsRequired: Boolean);
var
  Other, Form: TElement;
  Root: TNode;
  Name: TAtomicString;
begin
  Checked := nil;
  IsRequired := False;
  Name := Input.GetAttribute(TQualifiedName(kNameAttr));
  { One without a name is a group of its own. }
  if Name.IsEmpty then
  begin
    if THTMLInputElement(Input).FIsChecked then Checked := Input;
    IsRequired := Has(Input, kRequiredAttr);
    Exit;
  end;
  Form := FormOwner(Input);
  Root := Input.TreeRoot;
  { And so is one that is in no tree. }
  if Root = Input then
  begin
    if THTMLInputElement(Input).FIsChecked then Checked := Input;
    IsRequired := Has(Input, kRequiredAttr);
    Exit;
  end;
  Other := NextInRadioGroup(Input, Name, Form, Root, nil);
  while Other <> nil do
  begin
    if THTMLInputElement(Other).FIsChecked then Checked := Other;
    if Has(Other, kRequiredAttr) then IsRequired := True;
    Other := NextInRadioGroup(Input, Name, Form, Root, Other);
  end;
end;

{ What :checked matches of inputs. Other kinds keep the flag, but it says nothing for them. }
function IsChecked(Input: TElement): Boolean;
begin
  Result := (Input is THTMLInputElement) and THTMLInputElement(Input).FIsChecked and
    (THTMLInputElement(Input).FKind in [kCheckbox, kRadio]);
end;

{ The rules for parsing non-negative integers: spaces and a plus before it, and anything behind it, do no harm. }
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
    { Checked at each digit, so that Value itself cannot overflow. }
    if Value > High(LongInt) then Exit(Default);
    Inc(I);
  end;
  Result := Value;
end;

{ How many options it shows at the same time. 0 if the attribute does not say so. }
function SizeOfSelect(Select: TElement): LongInt;
begin
  Result := ParseCount(Select.GetAttribute(TQualifiedName(kSizeAttr)), 0);
end;

{ A menu list is a closed box with one option that opens when somebody clicks. All others are lists that are always
  open. }
function IsMenuList(Select: TElement): Boolean;
begin
  if Has(Select, kMultipleAttr) then Result := Has(Select, kSizeAttr) and (SizeOfSelect(Select) = 1)
  else Result := SizeOfSelect(Select) <= 1;
end;

{ All selects do but those that are a menu list although one may choose more than one option. }
function SupportsBaseSelect(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag = kSelectTag) and not (Has(Element, kMultipleAttr) and IsMenuList(Element));
end;

{ Goes through the tree of the select, but does not go into another select or a datalist, as their options are not ours.
  }
function NextOption(Previous: TNode; Select: TElement): TElement;
begin
  Result := NextElement(Previous, Select);
  while Result <> nil do
  begin
    if Result.HTMLTag = kOptionTag then Exit;
    if not (Result.HTMLTag in [kSelectTag, kDatalistTag]) then Result := NextElement(Result, Select)
    else
    begin
      { Over all that is in there, and on to the next node that is an element. }
      Previous := NextNodeSkippingChildren(Result, Select);
      while (Previous <> nil) and not Previous.IsElementNode do Previous := NextNode(Previous, Select);
      if Previous = nil then Exit(nil);
      Result := TElement(Previous);
    end;
  end;
end;

{ The first of them, which is the only one if it is not multiple. }
function SelectedOption(Select: TElement): TElement;
var Option: TElement;
begin
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    if THTMLOptionElement(Option).FIsSelected then Exit(Option);
    Option := NextOption(Option, Select);
  end;
  Result := nil;
end;

function IsSelected(Option: TElement): Boolean;
begin
  Result := (Option is THTMLOptionElement) and THTMLOptionElement(Option).FIsSelected;
end;

{ A button submits unless it says that it does something else, so also if its type is missing or wrong. }
function HasSubmitType(Button: TElement): Boolean;
var Kind: UnicodeString;
begin
  Kind := Button.GetAttribute(TQualifiedName(kTypeAttr));
  Result := not EqualIgnoringAsciiCase(Kind, 'reset') and not EqualIgnoringAsciiCase(Kind, 'button');
end;

{ A button in a select opens its list and submits nothing. }
function IsSubmitButton(Element: TElement): Boolean;
begin
  case Element.HTMLTag of
    kInputTag: Result := GetInputType(Element) in [kSubmit, kImage];
    kButtonTag: Result := HasSubmitType(Element) and (OwnerSelect(Element) = nil);
    else Result := False;
  end;
end;

{ What :default matches: options and boxes that are chosen from the start, and the first button of a form that submits.
  }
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
  { For buttons: it has to be the first one in the order of the tree that belongs to the same form. }
  Form := FormOwner(Element);
  if Form = nil then Exit(False);
  Other := NextElement(Element.TreeRoot);
  while (Other <> nil) and not (IsSubmitButton(Other) and (FormOwner(Other) = Form)) do Other := NextElement(Other);
  Result := Other = Element;
end;

{ What :required matches. The attribute says nothing for kinds that always have a value, or that never have one to fill
  in. }
function IsRequiredControl(Element: TElement): Boolean;
begin
  if not Has(Element, kRequiredAttr) then Exit(False);
  case Element.HTMLTag of
    kInputTag: Result := not (GetInputType(Element) in [kHidden, kRange, kColor, kSubmit, kImage, kReset, kButton]);
    kSelectTag, kTextareaTag: Result := True;
    else Result := False;
  end;
end;

{ What :optional matches: controls that could be required, or not, and are not. }
function IsOptionalControl(Element: TElement): Boolean;
begin
  Result := (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag]) and not IsRequiredControl(Element);
end;

{ What :read-write matches: fields that somebody can type in, and anything that is contenteditable. }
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
  { The nearest contenteditable that says yes or no decides. One with another value is passed on to those around it. }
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

{ The proposals for an input, which the attribute list names by its id. }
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

{ What the standard calls stripping newlines: fields of one line cannot have any. }
function WithoutLineBreaks(const Text: UnicodeString): UnicodeString;
var C: WideChar;
begin
  Result := '';
  for C in Text do
    if (C <> #10) and (C <> #13) then Result := Result + C;
end;

{ Stricter than Val, which is why all characters are checked before it: Val would also take spaces, a plus or numbers
  with a dollar before them. }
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

{ 0 if there is no room between the smallest and the largest value. }
function SliderRatio(Input: TElement): Double;
var
  Range: TStepRange;
  Value: Double;
begin
  Range := StepRangeOf(Input);
  if Range.Maximum <= Range.Minimum then Exit(0);
  if not ParseNumber(ControlValue(Input), Value) then Exit(0);
  Result := (Value - Range.Minimum) / (Range.Maximum - Range.Minimum);
end;

{ Only those options that somebody could choose with the slider: a number between the ends and at a step. }
function SliderTicks(Input: TElement): TArray<Double>;
var
  List, Option: TElement;
  Range: TStepRange;
  Value: Double;
begin
  Result := nil;
  List := DatalistOf(Input);
  if List = nil then Exit;
  Range := StepRangeOf(Input);
  if Range.Maximum <= Range.Minimum then Exit;
  Option := NextElement(List, List);
  while Option <> nil do
  begin
    if (Option.HTMLTag = kOptionTag) and not IsDisabled(Option) and ParseNumber(OptionValue(Option), Value) and
      (Value >= Range.Minimum) and (Value <= Range.Maximum) and not Range.Mismatches(Value) then
      Insert((Value - Range.Minimum) / (Range.Maximum - Range.Minimum), Result, Length(Result));
    Option := NextElement(Option, List);
  end;
end;

{ A progress element without a value does not know how far it is. What is beyond the end counts as the end. }
function ProgressPosition(Element: TElement): Double;
var Highest: Double;
begin
  if not Has(Element, kValueAttr) then Exit(-1);
  Highest := ParseHTMLFloatingPointNumber(Element.GetAttribute(TQualifiedName(kMaxAttr)), 1);
  if Highest <= 0 then Highest := 1;
  Result := Min(Max(0.0, ParseHTMLFloatingPointNumber(Element.GetAttribute(TQualifiedName(kValueAttr)), 0)), Highest)
    / Highest;
end;

{ The same kind as blink.date_components names it. }
function DateKindOf(Kind: TInputType): TDateKind;
begin
  case Kind of
    kDate: Result := TDateKind.kDate;
    kMonth: Result := TDateKind.kMonth;
    kWeek: Result := TDateKind.kWeek;
    kTime: Result := TDateKind.kTime;
    else Result := TDateKind.kDateTimeLocal;
  end;
end;

function IsTemporalValue(Kind: TInputType; const Text: UnicodeString): Boolean;
var Value: Double;
begin
  Result := ParseDateKind(DateKindOf(Kind), Text, Value);
end;

{ Dates and times become milliseconds since 1970, weeks and days too, and months a count of months. False if the text is
  no right value. }
function NumberOfValue(Kind: TInputType; const Text: UnicodeString; out Value: Double): Boolean;
begin
  if Kind in kTemporalTypes then Result := ParseDateKind(DateKindOf(Kind), Text, Value)
  else Result := ParseNumber(Text, Value);
end;

{ Numbers are written as JavaScript writes them. }
function TextOfNumber(Kind: TInputType; const Value: Double): UnicodeString;
begin
  if IsNan(Value) or IsInfinite(Value) then Exit('');
  if Kind in kTemporalTypes then Result := DateKindText(DateKindOf(Kind), Value)
  else Result := UnicodeString(NumberToEcmaString(Value));
end;

{ --- which numbers it may be --- }

{ to the nearest whole number, away from 0 if it is in the middle, as decimal ones have it }
function Rounded(const Value: Double): Double;
begin
  Result := Int(Abs(Value) + 0.5);
  if Value < 0 then Result := -Result;
end;

{ Is Value not at one of the steps, counted from Base? Numbers with a fraction cannot be exact, so a small error is let
  pass. }
function TStepRange.Mismatches(Value: Double): Boolean;
var Rest, Error: Double;
begin
  if not HasStep or IsNan(Value) or IsInfinite(Value) then Exit(False);
  Value := Abs(Value - Base);
  { 2 to the power of 53: farther away than that, a Double cannot tell one step from the next. }
  if Value / 9007199254740992.0 > Step then Exit(False);
  Rest := Abs(Value - Step * Rounded(Value / Step));
  { As exact as a Single is for numbers. Dates and times are whole numbers and have no error. }
  Error := 0;
  if IsReal then Error := Step / 16777216.0;
  Result := (Error < Rest) and (Rest < Step - Error);
end;

{ Puts a value between the ends and at the nearest step, and one step back if that is beyond an end. A slider does this
  with all that it gets. }
function TStepRange.Clamp(Value: Double): Double;
var R: Double;
begin
  Value := Max(Minimum, Min(Value, Maximum));
  if not HasStep then Exit(Value);
  R := Base + Rounded((Value - Base) / Step) * Step;
  if R > Maximum then R := R - Step
  else if R < Minimum then R := R + Step;
  { There may be no step at all between the ends. }
  if (R < Minimum) or (R > Maximum) then Exit(Value);
  Result := R;
end;

{ A slider of 0 to 10 in steps of 3 ends at 9. }
function TStepRange.SnappedMaximum: Double;
var Count: Double;
begin
  Count := (Maximum - Base) / Step;
  { The count may miss a whole number by a little because of the division. }
  if Abs(Count - Rounded(Count)) < 1e-9 then Result := Maximum
  else Result := Base + Floor64(Count) * Step;
  if Result > Maximum then Result := Result - Step;
  if Result < Minimum then Result := NaN;
end;

{ Reads min, max, step and value of an input, with what the standard says for each kind if they are missing or wrong.
  Default_ is the step as one writes it, and Scale how much of the number inside is one of it: a step of 1 for a date is
  a day of milliseconds. }
function StepRangeOf(Input: TElement; AnyIsDefault: Boolean): TStepRange;
var
  Kind: TInputType;
  Text: UnicodeString;
  Default_, Scale: Double;
begin
  Result := Default(TStepRange);
  Kind := GetInputType(Input);
  Default_ := 1;
  Scale := 1;
  { The least and the largest Double: no end at all. }
  Result.Minimum := -1.7976931348623157e308;
  Result.Maximum := 1.7976931348623157e308;
  { What differs from that by the kind. }
  case Kind of
    kDate: Scale := kMsPerDay;
    kWeek:
    begin
      Scale := 7 * kMsPerDay;
      { a Monday }
      Result.Base := -3 * kMsPerDay;
    end;
    kTime, kDateTimeLocal:
    begin
      Default_ := 60;
      Scale := 1000;
    end;
    kRange:
    begin
      Result.Minimum := 0;
      Result.Maximum := 100;
    end;
  end;
  if Kind = kTime then
  begin
    Result.Minimum := 0;
    Result.Maximum := kMsPerDay - 1;
  end;
  { the attribute counts, and not a value that is there now }
  { Steps are counted from min, else from the attribute value, else from Base above. Result.Step serves as a place for
    the number that was read; its own value comes last. }
  if NumberOfValue(Kind, Input.GetAttribute(TQualifiedName(kMinAttr)), Result.Step) then
  begin
    Result.Minimum := Result.Step;
    Result.Base := Result.Step;
    Result.HasMinimum := True;
  end
  else if NumberOfValue(Kind, Input.GetAttribute(TQualifiedName(kValueAttr)), Result.Step) then
    Result.Base := Result.Step;
  if NumberOfValue(Kind, Input.GetAttribute(TQualifiedName(kMaxAttr)), Result.Step) then
  begin
    Result.Maximum := Result.Step;
    Result.HasMaximum := True;
  end;
  { from 0 to 100, or if it begins above that, only there }
  if (Kind = kRange) and (Result.Maximum < Result.Minimum) then Result.Maximum := Result.Minimum;
  { And now the step itself. }
  Result.IsReal := Kind in [kNumber, kRange];
  Result.HasStep := True;
  Text := Input.GetAttribute(TQualifiedName(kStepAttr));
  { Any value is right. Those that ask for the arrow keys want a step all the same. }
  if EqualIgnoringAsciiCase(Text, 'any') then
  begin
    Result.HasStep := AnyIsDefault;
    Result.Step := Default_ * Scale;
    Exit;
  end;
  { Dates have whole days, months or weeks; times whole milliseconds. }
  if not ParseNumber(Text, Result.Step) or (Result.Step <= 0) then Result.Step := Default_ * Scale
  else if Kind in [kDate, kMonth, kWeek] then Result.Step := Max(Rounded(Result.Step), 1) * Scale
  else if Kind in [kTime, kDateTimeLocal] then Result.Step := Max(Rounded(Result.Step * Scale), 1)
  else Result.Step := Result.Step * Scale;
end;

{ --- what is in it --- }

{ As the table in the standard has it for the property value. }
function ValueModeOf(Kind: TInputType): TValueMode;
begin
  case Kind of
    kHidden, kSubmit, kImage, kReset, kButton: Result := kDefaultMode;
    kCheckbox, kRadio: Result := kDefaultOnMode;
    kFile: Result := kFilenameMode;
    else Result := kValueMode;
  end;
end;

{ The value of a color input is always written in the way of #rrggbb. Any color of CSS is understood; one that is not is
  black, and so is currentcolor, which has no sense here. }
function SanitizedColor(const Text: UnicodeString): UnicodeString;
const kDigits: UnicodeString = '0123456789abcdef';
var
  Color: TColor;
  C: LongWord;
  I: LongInt;
begin
  Result := '#000000';
  if EqualIgnoringAsciiCase(StripLeadingAndTrailingHTMLSpaces(Text), 'currentcolor') or
    not ParseColorText(Text, TColor.FromRGBA32($FF000000), Color) then Exit;
  C := Color.Rgb;
  for I := 0 to 5 do Result[7 - I] := kDigits[(C shr (4 * I)) and 15 + 1];
end;

{ Of a list of addresses: each without the spaces around it, with the commas left as they are. }
function TrimmedAddresses(const Text: UnicodeString): UnicodeString;
var
  Rest: UnicodeString;
  I: SizeInt;
begin
  Result := '';
  Rest := Text;
  repeat
    I := Pos(',', Rest);
    if I = 0 then Exit(Result + StripLeadingAndTrailingHTMLSpaces(Rest));
    Result := Result + StripLeadingAndTrailingHTMLSpaces(Copy(Rest, 1, I - 1)) + ',';
    Delete(Rest, 1, I);
  until False;
end;

{ The value sanitization algorithm of each kind. What is no right value is empty afterwards, or for a slider or a color
  the one that these have at the start. }
function SanitizedValue(Input: TElement; Kind: TInputType; const Text: UnicodeString): UnicodeString;
var
  Number: Double;
  Range: TStepRange;
begin
  Result := Text;
  case Kind of
    kText, kSearch, kTel, kPassword: Result := WithoutLineBreaks(Result);
    kUrl: Result := StripLeadingAndTrailingHTMLSpaces(WithoutLineBreaks(Result));
    kEmail:
    begin
      Result := WithoutLineBreaks(Result);
      if Has(Input, kMultipleAttr) then Result := TrimmedAddresses(Result)
      else Result := StripLeadingAndTrailingHTMLSpaces(Result);
    end;
    kDate, kMonth, kWeek, kTime: if not IsTemporalValue(Kind, Result) then Result := '';
    { Read and written again, so that there is only one way in which it is written. }
    kDateTimeLocal:
      if NumberOfValue(Kind, Result, Number) then Result := TextOfNumber(Kind, Number) else Result := '';
    kNumber: if not ParseNumber(Result, Number) then Result := '';
    kRange:
    begin
      Range := StepRangeOf(Input);
      { A slider without a value is in the middle. }
      if not ParseNumber(Result, Number) then Number := Range.Clamp((Range.Minimum + Range.Maximum) / 2);
      Number := Range.Clamp(Number);
      Result := TextOfNumber(Kind, Number);
    end;
    kColor: Result := SanitizedColor(Result);
    { Only somebody can choose files, never a script. }
    kFile: Result := '';
  end;
end;

{ Of an element that is no control, what its attribute says. }
function ControlValue(Control: TElement): UnicodeString;
begin
  if Control is TTextControl then Result := TTextControl(Control).Value
  else Result := Control.GetAttribute(TQualifiedName(kValueAttr));
end;

{ --- TTextControl --- }

{ Textareas always have one. Inputs override this, as it depends on the kind. }
function TTextControl.HasSelection: Boolean;
begin
  Result := True;
end;

function TTextControl.SelectionStart: LongInt;
begin
  Result := Min(FSelectionStart, Length(Value));
end;

function TTextControl.SelectionEnd: LongInt;
begin
  Result := Min(FSelectionEnd, Length(Value));
end;

{ Puts both ends within the value, and the start before the end. }
procedure TTextControl.Select(Start, Stop: LongInt; ADirection: TSelectionDirection);
begin
  { the picture of the page has to be drawn again }
  if WindowOf(Self) <> nil then Inc(WindowOf(Self).MarkVersion);
  FSelectionEnd := Max(0, Min(Stop, Length(Value)));
  FSelectionStart := Max(0, Min(Start, FSelectionEnd));
  Direction := ADirection;
end;

{ MaxInt is cut off by Select, so the cursor is behind the text. }
procedure TTextControl.Reset;
begin
  IsDirty := False;
  IsTyped := False;
  FValue := '';
  Select(MaxInt, MaxInt);
end;

{ --- THTMLInputElement --- }

{ The names of the files are text and need no tracing. }
procedure THTMLInputElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Files);
  Visitor.Trace(FCheckedBefore);
  Visitor.Trace(DateEdit);
end;

{ The getter of the property value, in the four modes of the standard. }
function THTMLInputElement.Value: UnicodeString;
begin
  case ValueModeOf(FKind) of
    kValueMode:
      if IsDirty then Result := FValue
      else Result := SanitizedValue(Self, FKind, GetAttribute(TQualifiedName(kValueAttr)));
    kDefaultMode: Result := GetAttribute(TQualifiedName(kValueAttr));
    kDefaultOnMode:
      if Has(Self, kValueAttr) then Result := GetAttribute(TQualifiedName(kValueAttr)) else Result := 'on';
    else
      { Files: only the name of the first, behind a path that is an invention. Pages looked for the last backslash long
        ago, and still have to find one. }
      Result := '';
      if FileNames <> nil then Result := 'C:\fakepath\' + FileNames[0];
  end;
end;

{ The setter of the property value, when a script calls it. }
procedure THTMLInputElement.SetValue(const Text: UnicodeString);
var Old: UnicodeString;
begin
  case ValueModeOf(FKind) of
    kValueMode:
    begin
      Old := Value;
      FValue := SanitizedValue(Self, FKind, Text);
      IsDirty := True;
      IsTyped := False;
      { The cursor goes behind the new text, but stays where it is if nothing has changed. }
      if FValue <> Old then
      begin
        Select(MaxInt, MaxInt);
        { what is seen in the field is an element of its own }
        NoteStyleChange(kValueChanged);
      end;
      if DateEdit <> nil then
      begin
        { also if it was empty before, as some of its fields may have had something in them }
        DateEdit.ValueWasSet(Self);
        NoteStyleChange(kValueChanged);
      end;
    end;
    { Only the empty text gets here, which takes the files away. The binding refuses all else. }
    kFilenameMode:
    begin
      Files := nil;
      FileNames := nil;
      NoteChange;
    end;
    { For the modes default and on, the property is the attribute. }
    else SetAttribute(TQualifiedName(kValueAttr), TAtomicString.Create(Text));
  end;
end;

{ It is not sanitized: a number that is half typed must stay as it is. }
procedure THTMLInputElement.SetTyped(const Text: UnicodeString);
begin
  FValue := Text;
  IsDirty := True;
  NoteStyleChange(kValueChanged);
end;

{ Only fields of plain text have one that scripts can see. An e-mail address or a number has none, by the standard. }
function THTMLInputElement.HasSelection: Boolean;
begin
  Result := FKind in [kText, kSearch, kUrl, kTel, kPassword];
end;

{ Sets the flags without SetChecked, as each of the others would only come back here. }
procedure THTMLInputElement.UncheckOthers;
var
  Other, Form: TElement;
  Root: TNode;
  Name: TAtomicString;
begin
  if (FKind <> kRadio) or not FIsChecked then Exit;
  Name := GetAttribute(TQualifiedName(kNameAttr));
  if Name.IsEmpty then Exit;
  Root := TreeRoot;
  if Root = Self then Exit;
  Form := FormOwner(Self);
  Other := NextInRadioGroup(Self, Name, Form, Root, nil);
  while Other <> nil do
  begin
    if Other <> Self then THTMLInputElement(Other).FIsChecked := False;
    Other := NextInRadioGroup(Self, Name, Form, Root, Other);
  end;
end;

{ Does not make it dirty: those who call this decide. }
procedure THTMLInputElement.SetChecked(NewValue: Boolean);
begin
  if FIsChecked = NewValue then Exit;
  FIsChecked := NewValue;
  { one of a group decides about :indeterminate and the like of all of them, wherever they are }
  if FKind = kRadio then NoteChange else NoteStyleChange(kValueChanged);
  UncheckOthers;
end;

{ Keeps the value as well as it can, by the steps that the standard has for a change of the type. }
procedure THTMLInputElement.ChangeKind;
var
  New_: TInputType;
  Old, Mode: TValueMode;
  Text: UnicodeString;
  HadSelection: Boolean;
begin
  New_ := KindOfName(GetAttribute(TQualifiedName(kTypeAttr)));
  if New_ = FKind then Exit;
  Old := ValueModeOf(FKind);
  Mode := ValueModeOf(New_);
  Text := '';
  if Old = kValueMode then Text := Value;
  HadSelection := HasSelection;
  FKind := New_;
  DateEdit := nil;
  { From a field with a text to one that has it in the attribute: the text goes there. }
  if (Old = kValueMode) and (Mode in [kDefaultMode, kDefaultOnMode]) then
  begin
    if IsDirty and (Text <> '') then SetAttribute(TQualifiedName(kValueAttr), TAtomicString.Create(Text));
    IsDirty := False;
    FValue := '';
  end
  { The other way round the text is that of the attribute again, or there is none. }
  else if (Old <> Mode) and (Mode in [kValueMode, kFilenameMode]) then
  begin
    IsDirty := False;
    FValue := '';
    Files := nil;
    FileNames := nil;
  end
  { From one field to another: the text stays, as far as the new kind allows it. }
  else if IsDirty then FValue := SanitizedValue(Self, FKind, FValue);
  { It may have become a radio button that is checked, or a field with a selection where there was none. }
  UncheckOthers;
  if not HadSelection and HasSelection then Select(0, 0);
end;

{ In its new tree there may be a group with one that is checked already. The one that came last wins. }
procedure THTMLInputElement.InsertedInto(InsertionPoint: TContainerNode);
begin
  inherited InsertedInto(InsertionPoint);
  UncheckOthers;
end;

{ Of cloneNode: the copy also has what was typed or clicked, which is in no attribute. }
procedure THTMLInputElement.CopyStateTo(Copy: TNode);
var C: THTMLInputElement;
begin
  inherited CopyStateTo(Copy);
  C := THTMLInputElement(Copy);
  C.FValue := FValue;
  C.IsDirty := IsDirty;
  C.IsTyped := IsTyped;
  C.FIsChecked := FIsChecked;
  C.CheckedIsDirty := CheckedIsDirty;
  C.IsIndeterminate := IsIndeterminate;
  C.Files := Files;
  C.FileNames := FileNames;
end;

{ Only for the kind image, and only in a page that is shown. The page does not count as loaded until the picture is
  there, which is what the blocker is for. }
procedure THTMLInputElement.AskForPicture;
begin
  if (FKind <> TInputType.kImage) or not IsConnected or (GetAttribute(kSrcAttr).Text = '') or
    (WindowOf(Self) = nil) or not WindowOf(Self).IsShown then
    Exit;
  WindowOf(Self).AddBlocker;
  PostMethod(Self, LoadPicture);
end;

{ The task that belongs to it. The picture itself is read when the page is laid out; here is told how that went. }
procedure THTMLInputElement.LoadPicture;
var
  W: TDOMWindow;
begin
  W := WindowOf(Self);
  if W.IsShown and (FKind = TInputType.kImage) then
  begin
    if LayoutOfWindow(W).Engine.ImageOf(Self).IsBroken then
      Fire('error')
    else
      Fire('load');
  end;
  { In any case, also if it is another kind by now. }
  W.RemoveBlocker;
end;

procedure THTMLInputElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  AskForPicture;
end;

{ Name says which one. A slider or a list of addresses has to look at its value again if its limits change. }
procedure THTMLInputElement.AttributeChanged(const Name: TQualifiedName; const NewValue: TAtomicString;
  IsNull: Boolean);
begin
  inherited AttributeChanged(Name, NewValue, IsNull);
  if Name = kTypeAttr then
  begin
    ChangeKind;
    AskForPicture;
  end
  else if Name = kSrcAttr then AskForPicture
  else if Name = kCheckedAttr then
  begin
    if not CheckedIsDirty then SetChecked(not IsNull);
  end
  else if (Name = kNameAttr) or (Name = kFormAttr) then UncheckOthers
  else if (DateEdit <> nil) and not IsDirty and ((Name = kValueAttr) or (Name = kMinAttr) or (Name = kStepAttr)) then
    DateEdit.ValueWasSet(Self)
  else if IsDirty and ((Name = kMinAttr) or (Name = kMaxAttr) or (Name = kStepAttr) or (Name = kMultipleAttr)) and
    (FKind in [kRange, kEmail]) then
    FValue := SanitizedValue(Self, FKind, FValue);
end;

function THTMLInputElement.FileStatusText: UnicodeString;
begin
  case Length(FileNames) of
    0: Result := 'No file chosen';
    1: Result := FileNames[0];
    else Result := UnicodeString(IntToStr(Length(FileNames))) + ' files';
  end;
end;

{ In addition to the value: whether it is checked, and the files. }
procedure THTMLInputElement.Reset;
begin
  inherited Reset;
  CheckedIsDirty := False;
  { the field names them }
  if FileNames <> nil then NoteChange;
  Files := nil;
  FileNames := nil;
  if DateEdit <> nil then DateEdit.ValueWasSet(Self);
  SetChecked(Has(Self, kCheckedAttr));
end;

{ Every input may do something on a click, even if it turns out to be nothing. }
function THTMLInputElement.HasActivationBehavior: Boolean;
begin
  Result := True;
end;

{ Before the click event is sent, a box is checked already, so that a script that listens sees the new state. What was
  there before is kept, in case the script cancels the event. }
procedure THTMLInputElement.PreActivation(Event: TEvent);
var
  Checked: TElement;
  IsRequired: Boolean;
begin
  if IsActuallyDisabled(Self) then Exit;
  FWasChecked := FIsChecked;
  FWasIndeterminate := IsIndeterminate;
  FCheckedBefore := nil;
  if FKind = kCheckbox then
  begin
    IsIndeterminate := False;
    CheckedIsDirty := True;
    SetChecked(not FIsChecked);
  end
  else if FKind = kRadio then
  begin
    { For a radio button, which one was checked before. }
    LookAtRadioGroup(Self, Checked, IsRequired);
    FCheckedBefore := THTMLInputElement(Checked);
    CheckedIsDirty := True;
    SetChecked(True);
  end;
end;

{ A script has called preventDefault: all is as it was before the click. }
procedure THTMLInputElement.CanceledActivation(Event: TEvent);
begin
  if IsActuallyDisabled(Self) then Exit;
  if FKind = kCheckbox then
  begin
    IsIndeterminate := FWasIndeterminate;
    SetChecked(FWasChecked);
  end
  else if (FKind = kRadio) and (FCheckedBefore <> Self) then
  begin
    FIsChecked := False;
    { The script may have moved the other one to another group, and then it is not checked again. }
    if (FCheckedBefore <> nil) and (FCheckedBefore.FKind = kRadio) and
      (FCheckedBefore.GetAttribute(TQualifiedName(kNameAttr)) = GetAttribute(TQualifiedName(kNameAttr))) and
      (FormOwner(FCheckedBefore) = FormOwner(Self)) then FCheckedBefore.SetChecked(True);
  end;
  FCheckedBefore := nil;
end;

{ What the click does if nobody has cancelled it. }
procedure THTMLInputElement.Activate(Event: TEvent);
var Form: TElement;
begin
  FCheckedBefore := nil;
  if IsActuallyDisabled(Self) then Exit;
  case FKind of
    { The events come only now, and only if something has changed: a radio button that was checked stays silent. }
    kCheckbox, kRadio:
      if IsConnected and (FIsChecked <> FWasChecked) then
      begin
        DispatchEvent(TEvent.Create('input', True, False, True));
        Fire('change', True);
      end;
    kSubmit, kImage, kReset:
    begin
      Form := FormOwner(Self);
      { A button in no form can still open a popover or a dialog. }
      if Form = nil then
      begin
        if Assigned(ActivateInvoker) then ActivateInvoker(Self, Event);
        Exit;
      end;
      if FKind = kReset then ResetForm(Form, Self) else SubmitForm(Form, Self);
    end;
    kButton: if Assigned(ActivateInvoker) then ActivateInvoker(Self, Event);
    { only when a person has asked, and not a script of its own accord }
    kFile, kColor:
      if Assigned(OpensPicker) and IsConnected and (WindowOf(Self) <> nil) and IsActive(WindowOf(Self)) and
        not Has(Self, kReadonlyAttr) then OpensPicker(Self);
    { Elsewhere a click only goes to one of the fields. }
    kDate:
      if Assigned(IsPickerClick) and IsPickerClick(Self) and Assigned(OpensPicker) and
        not Has(Self, kReadonlyAttr) then OpensPicker(Self);
  end;
end;

{ --- THTMLTextAreaElement --- }

{ Of a textarea: a carriage return, or one with a line feed behind it, is one line feed. }
function WithLineFeeds(const Text: UnicodeString): UnicodeString;
var I, N: SizeInt;
begin
  if Pos(#13, Text) = 0 then Exit(Text);
  SetLength(Result, Length(Text));
  N := 0;
  for I := 1 to Length(Text) do
  begin
    if (Text[I] = #10) and (I > 1) and (Text[I - 1] = #13) then Continue;
    Inc(N);
    if Text[I] = #13 then Result[N] := #10 else Result[N] := Text[I];
  end;
  SetLength(Result, N);
end;

{ Its text is in the document until somebody types or a script sets the value. }
function THTMLTextAreaElement.Value: UnicodeString;
begin
  if IsDirty then Result := FValue else Result := WithLineFeeds(OwnText);
end;

{ Changes nothing in the document: the children stay. }
procedure THTMLTextAreaElement.SetValue(const Text: UnicodeString);
var Old: UnicodeString;
begin
  Old := Value;
  FValue := WithLineFeeds(Text);
  IsDirty := True;
  IsTyped := False;
  if FValue = Old then Exit;
  Select(MaxInt, MaxInt);
  NoteStyleChange(kValueChanged);
end;

{ As long as nobody has typed, a new text in the document is a new value, with the cursor at its start. }
procedure THTMLTextAreaElement.ChildrenChanged;
begin
  inherited ChildrenChanged;
  if not IsDirty then Select(0, 0);
end;

procedure THTMLTextAreaElement.CopyStateTo(Copy: TNode);
begin
  inherited CopyStateTo(Copy);
  THTMLTextAreaElement(Copy).FValue := FValue;
  THTMLTextAreaElement(Copy).IsDirty := IsDirty;
  THTMLTextAreaElement(Copy).IsTyped := IsTyped;
end;

{ Unlike in an input, the cursor is at the start. }
procedure THTMLTextAreaElement.Reset;
begin
  inherited Reset;
  Select(0, 0);
end;

{ --- THTMLOptionElement --- }

{ With what this means for the others: one that is selected takes that away from the others in a select of one choice,
  and one that is not any more lets a menu list fall back on its default. }
procedure THTMLOptionElement.SetSelected(Value: Boolean);
var Select: THTMLSelectElement;
begin
  if FIsSelected = Value then Exit;
  FIsSelected := Value;
  NoteStyleChange(kValueChanged);
  Select := THTMLSelectElement(OwnerSelect(Self));
  if Select = nil then Exit;
  if Value then Select.SelectOption(Self, not Select.IsMultiple)
  else if SizeOfSelect(Select) > 1 then Select.SelectOption(nil, not Select.IsMultiple)
  else if not Select.IsMultiple then Select.ResetToDefault;
end;

{ It comes into a select: if it is selected, the others are not any more, and if the select had none so far, this may be
  the one that it shows. }
procedure THTMLOptionElement.InsertedInto(InsertionPoint: TContainerNode);
var Select: THTMLSelectElement;
begin
  inherited InsertedInto(InsertionPoint);
  Select := THTMLSelectElement(OwnerSelect(Self));
  { or it was in there before }
  if (Select = nil) or not Select.Contains(InsertionPoint) then Exit;
  if FIsSelected then Select.SelectOption(Self, not Select.IsMultiple)
  else if (Select.FLast = nil) and (SizeOfSelect(Select) <= 1) and not OptionIsDisabledItself(Self) then
    Select.ResetToDefault;
end;

{ InsertionPoint is where it was taken from, so the select is that one or around it. }
procedure THTMLOptionElement.RemovedFrom(InsertionPoint: TContainerNode);
var Select: THTMLSelectElement;
begin
  inherited RemovedFrom(InsertionPoint);
  { It is still in one, with a part of the tree that was moved as a whole. }
  if OwnerSelect(Self) <> nil then Exit;
  if InsertionPoint is THTMLSelectElement then Select := THTMLSelectElement(InsertionPoint)
  else if InsertionPoint is TElement then Select := THTMLSelectElement(OwnerSelect(TElement(InsertionPoint)))
  else Select := nil;
  if (Select = nil) or Select.IsMultiple then Exit;
  { The select has lost the one that it showed, and needs another. }
  if (Select.FLast = Self) or (Select.FLast = nil) then
  begin
    Select.FLast := nil;
    Select.ResetToDefault;
  end;
end;

{ The attribute only says what is selected at the start. }
procedure THTMLOptionElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kSelectedAttr) and not IsDirty then SetSelected(not IsNull);
end;

{ --- THTMLSelectElement --- }

procedure THTMLSelectElement.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FLast);
end;

function THTMLSelectElement.IsMultiple: Boolean;
begin
  Result := Has(Self, kMultipleAttr);
end;

{ sets the flag and nothing else, but tells the styles }
procedure Mark(Option: THTMLOptionElement; Value: Boolean);
begin
  if Option.FIsSelected = Value then Exit;
  Option.FIsSelected := Value;
  Option.NoteStyleChange(kValueChanged);
end;

{ Works on the flags of the options directly: SetSelected would come back here. }
procedure THTMLSelectElement.SelectOption(Option: THTMLOptionElement; DeselectOthers: Boolean);
var Other: TElement;
begin
  if DeselectOthers then
  begin
    Other := NextOption(Self, Self);
    while Other <> nil do
    begin
      if Other <> Option then Mark(THTMLOptionElement(Other), False);
      Other := NextOption(Other, Self);
    end;
  end;
  if Option <> nil then Mark(Option, True);
  if not IsMultiple then FLast := Option;
  { what a menu list shows }
  NoteStyleChange(kValueChanged);
end;

{ The selectedness setting algorithm of the standard: if more than one is selected, the last one stays; if none is, a
  menu list takes the first one that can be chosen. }
procedure THTMLSelectElement.ResetToDefault;
var Option, First, Last: TElement;
begin
  if IsMultiple then Exit;
  First := nil;
  Last := nil;
  Option := NextOption(Self, Self);
  while Option <> nil do
  begin
    if THTMLOptionElement(Option).FIsSelected then
    begin
      if Last <> nil then Mark(THTMLOptionElement(Last), False);
      Last := Option;
    end;
    if (First = nil) and not OptionIsDisabledItself(Option) then First := Option;
    Option := NextOption(Option, Self);
  end;
  if (Last = nil) and (SizeOfSelect(Self) <= 1) then
  begin
    Last := First;
    if Last <> nil then Mark(THTMLOptionElement(Last), True);
  end;
  FLast := THTMLOptionElement(Last);
  NoteStyleChange(kValueChanged);
end;

{ Both attributes change how many may be selected, or have to be. }
procedure THTMLSelectElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString;
  IsNull: Boolean);
var Selected: TElement;
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if Name = kSizeAttr then ResetToDefault
  else if Name = kMultipleAttr then
  begin
    Selected := SelectedOption(Self);
    if Selected <> nil then SelectOption(THTMLOptionElement(Selected), not IsMultiple) else ResetToDefault;
  end;
end;

{ Each option is again as its attribute says. }
procedure THTMLSelectElement.Reset;
var Option: TElement;
begin
  Option := NextOption(Self, Self);
  while Option <> nil do
  begin
    THTMLOptionElement(Option).FIsSelected := Has(Option, kSelectedAttr);
    THTMLOptionElement(Option).IsDirty := False;
    Option := NextOption(Option, Self);
  end;
  ResetToDefault;
end;

{ What :placeholder-shown matches: there is one, and nothing has been typed. }
function IsPlaceholderShown(Element: TElement): Boolean;
begin
  if not Has(Element, kPlaceholderAttr) then Exit(False);
  if Element.HTMLTag = kInputTag then
  begin
    if not (GetInputType(Element) in kTextTypes + [kNumber]) then Exit(False);
  end
  else if Element.HTMLTag <> kTextareaTag then Exit(False);
  Result := ControlValue(Element) = '';
end;

{ What :indeterminate matches: a progress bar without a value, a box that a script has made so, or a radio button in a
  group where none is checked. }
function IsIndeterminate(Element: TElement): Boolean;
var
  Checked: TElement;
  IsRequired: Boolean;
begin
  if Element.HTMLTag = kProgressTag then Exit(not Has(Element, kValueAttr));
  if IsInput(Element, kCheckbox) then Exit(THTMLInputElement(Element).IsIndeterminate);
  if not IsInput(Element, kRadio) then Exit(False);
  LookAtRadioGroup(Element, Checked, IsRequired);
  Result := Checked = nil;
end;

{ Is it a candidate for constraint validation? Those that somebody cannot fill in are not: buttons, what is disabled or
  read only, and what is in a datalist. }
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
    kOutputTag, kObjectTag: Exit(False);
    { Any other element only if it is a custom one that takes part in forms. }
    else if not Assigned(IsCustomControl) or not IsCustomControl(Element) or Has(Element, kReadonlyAttr) then
      Exit(False);
  end;
  Result := not IsActuallyDisabled(Element) and (AncestorWithTag(Element, kDatalistTag) = nil);
end;

{ Of times: from the evening to the next morning, where the minimum is behind the maximum. }
function IsReversed(Input: TElement; const Range: TStepRange): Boolean; inline;
begin
  Result := (GetInputType(Input) = kTime) and Range.HasMinimum and Range.HasMaximum and (Range.Minimum > Range.Maximum);
end;

{ What :in-range matches. Without any limit it matches nothing, and neither does :out-of-range. }
function IsInRange(Input: TElement): Boolean;
var
  Range: TStepRange;
  Value: Double;
begin
  if not CanBeValidated(Input) or (Input.HTMLTag <> kInputTag) then Exit(False);
  { its value is always put between them }
  if GetInputType(Input) = kRange then Exit(True);
  if not (GetInputType(Input) in kTemporalTypes + [kNumber]) then Exit(False);
  if not NumberOfValue(GetInputType(Input), ControlValue(Input), Value) then Exit(True);
  Range := StepRangeOf(Input);
  Result := (Range.HasMinimum or Range.HasMaximum) and (Value >= Range.Minimum) and (Value <= Range.Maximum);
end;

{ A value that is no number is not out of the range either. }
function IsOutOfRange(Input: TElement): Boolean;
var
  Range: TStepRange;
  Value: Double;
begin
  if not CanBeValidated(Input) or (Input.HTMLTag <> kInputTag) or
    not (GetInputType(Input) in kTemporalTypes + [kNumber]) or
    not NumberOfValue(GetInputType(Input), ControlValue(Input), Value) then Exit(False);
  Range := StepRangeOf(Input);
  Result := (Value < Range.Minimum) or (Value > Range.Maximum);
end;

{ By hand what the regular expression in the standard says: any of these characters before the @, and behind it names of
  1 to 63 letters, digits and hyphens with points between them, that neither begin nor end with a hyphen. }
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
    { Letters of other scripts are let pass: a browser turns them into ASCII before it checks. }
    else if IsAscii(Text[I]) and not IsAsciiAlphanumeric(Text[I]) and (Text[I] <> '-') then Exit(False);
  Result := True;
end;

{ The comma that is put behind the text lets the loop treat the last address like the others. }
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

{ Of an input of the kind url: it has to be a whole address, and not one that needs a base. }
function IsAddress(const Text: UnicodeString): Boolean;
var URL: TGURL;
begin
  URL := TGURL.Create(SV(Text));
  Result := URL.IsValid;
end;

{ Of the attribute pattern. An address each, if there may be many. An empty value never fails, as required is there for
  that. }
function PatternMismatches(Input: TElement; Kind: TInputType; const Value: UnicodeString): Boolean;
var
  Pattern, Rest: UnicodeString;
  I: SizeInt;
begin
  if (Value = '') or not Has(Input, kPatternAttr) or not Assigned(MatchesPattern) then Exit(False);
  Pattern := Input.GetAttribute(TQualifiedName(kPatternAttr));
  if (Kind <> kEmail) or not Has(Input, kMultipleAttr) then Exit(not MatchesPattern(Pattern, Value));
  Rest := Value + ',';
  repeat
    I := Pos(',', Rest);
    if (I > 1) and not MatchesPattern(Pattern, Copy(Rest, 1, I - 1)) then Exit(True);
    Delete(Rest, 1, I);
  until Rest = '';
  Result := False;
end;

{ maxlength and minlength count only for what somebody has typed: a script may set what it likes. }
function LengthErrors(Control: TTextControl): TValidityFlags;
var Count, Limit: LongInt;
begin
  Result := [];
  if not Control.IsDirty or not Control.IsTyped then Exit;
  Count := Length(Control.Value);
  Limit := ParseCount(Control.GetAttribute(TQualifiedName(kMaxlengthAttr)), -1);
  if (Limit >= 0) and (Count > Limit) then Include(Result, kTooLong);
  Limit := ParseCount(Control.GetAttribute(TQualifiedName(kMinlengthAttr)), 0);
  if (Count > 0) and (Count < Limit) then Include(Result, kTooShort);
end;

{ All flags of ValidityState for an input but customError. }
function InputValidity(Input: THTMLInputElement): TValidityFlags;
var
  Kind: TInputType;
  Value: UnicodeString;
  Checked: TElement;
  IsRequired: Boolean;
  Range: TStepRange;
  Number: Double;
begin
  Result := [];
  Kind := Input.FKind;
  { Only the group as a whole can be filled in or not. }
  if Kind = kRadio then
  begin
    LookAtRadioGroup(Input, Checked, IsRequired);
    if IsRequired and (Checked = nil) then Include(Result, kValueMissing);
    Exit;
  end;
  Value := Input.Value;
  if IsRequiredControl(Input) then
    if ((Kind = kCheckbox) and not Input.FIsChecked) or ((Kind <> kCheckbox) and (Value = '')) then
      Include(Result, kValueMissing);
  if Kind in kTextTypes then
  begin
    if PatternMismatches(Input, Kind, Value) then Include(Result, kPatternMismatch);
    Result := Result + LengthErrors(Input);
  end;
  { What depends on the kind: is it a right address, is it between the limits, is it at a step? }
  case Kind of
    kEmail: if not AreEmailAddresses(Value, Has(Input, kMultipleAttr)) then Include(Result, kTypeMismatch);
    kUrl: if (Value <> '') and not IsAddress(Value) then Include(Result, kTypeMismatch);
    kDate, kMonth, kWeek, kTime, kDateTimeLocal, kNumber, kRange:
    begin
      { a date of which only some fields are filled in, or that does not exist }
      if (Value = '') and (Input.DateEdit <> nil) and Input.DateEdit.HasSome then Include(Result, kBadInput);
      if not NumberOfValue(Kind, Value, Number) then Exit;
      Range := StepRangeOf(Input);
      { Between the maximum and the minimum is the time of the day that is not allowed, and it is both. }
      if IsReversed(Input, Range) then
      begin
        if (Number > Range.Maximum) and (Number < Range.Minimum) then Result := Result + [kRangeUnderflow,
          kRangeOverflow];
      end
      else
      begin
        if Number < Range.Minimum then Include(Result, kRangeUnderflow);
        if Number > Range.Maximum then Include(Result, kRangeOverflow);
      end;
      if Range.Mismatches(Number) then Include(Result, kStepMismatch);
    end;
  end;
end;

{ The attribute, or else the text that one sees. }
function OptionValue(Option: TElement): UnicodeString;
begin
  if Has(Option, kValueAttr) then Result := Option.GetAttribute(TQualifiedName(kValueAttr))
  else Result := SimplifyWhiteSpace(Option.TextContent);
end;

{ Of a select that is required. }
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

{ Is all that is in the form or in the fieldset valid? Controls of a form can be anywhere in the tree, so there all of
  it is looked through. }
function ControlsAreValid(Owner: TElement): Boolean;
var
  Element: TElement;
  StayWithin: TNode;
begin
  if Owner.HTMLTag = kFormTag then StayWithin := Owner.TreeRoot else StayWithin := Owner;
  Element := NextElement(StayWithin, StayWithin);
  while Element <> nil do
  begin
    if (Element.IsFormAssociated or IsFormControl(Element)) and
      ((StayWithin = Owner) or (FormOwner(Element) = Owner)) and CanBeValidated(Element) and not IsValid(Element) then
      Exit(False);
    Element := NextElement(Element, StayWithin);
  end;
  Result := True;
end;

{ An empty set means that nothing is wrong. Whether anybody wants to know is another question: see CanBeValidated. }
function ValidityOf(Element: TElement): TValidityFlags;
begin
  Result := [];
  case Element.HTMLTag of
    kInputTag: Result := InputValidity(THTMLInputElement(Element));
    kSelectTag: if not SelectIsValid(Element) then Include(Result, kValueMissing);
    kTextareaTag:
    begin
      if Has(Element, kRequiredAttr) and not IsActuallyDisabled(Element) and not Has(Element, kReadonlyAttr) and
        (ControlValue(Element) = '') then Include(Result, kValueMissing);
      Result := Result + LengthErrors(TTextControl(Element));
    end;
    else if Assigned(ValidityOfCustom) then Result := ValidityOfCustom(Element);
  end;
  if (Element is THTMLFormAssociatedElement) and (THTMLFormAssociatedElement(Element).CustomError <> '') then
    Include(Result, kCustomError);
end;

{ What :valid matches. }
function IsValid(Element: TElement): Boolean;
begin
  if Element.HTMLTag in [kFormTag, kFieldsetTag] then Result := ControlsAreValid(Element)
  else Result := ValidityOf(Element) = [];
end;

initialization
  { Elements with these tags are made of the classes here from now on. }
  HTMLElementClasses[kInputTag] := THTMLInputElement;
  HTMLElementClasses[kTextareaTag] := THTMLTextAreaElement;
  HTMLElementClasses[kSelectTag] := THTMLSelectElement;
  HTMLElementClasses[kOptionTag] := THTMLOptionElement;
end.
