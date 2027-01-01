{ blink.form_controls - what scripts find in forms and their controls, and what a click on them does. After Chromium
  150's core/html/forms/: html_input_element.*, html_text_area_element.*, text_control_element.*, html_select_element.*,
  html_option_element.*, html_options_collection.*, html_button_element.*, html_label_element.*,
  html_field_set_element.*, html_legend_element.*, html_output_element.*, html_data_list_element.*,
  html_form_controls_collection.*, radio_node_list.*, listed_element.*, validity_state.*, core/html/
  html_meter_element.*, html_progress_element.* and core/html/custom/ element_internals.*, custom_state_set.*. Copyright
  (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2000 Simon Hausmann, 2001 Dirk Mueller, 2004-2012 Apple Inc., 2006 Alexey
  Proskuryakov, 2007 Samuel Weinig, 2010-2019 Google Inc. and The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.form_controls;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}{$minfpconstprec 64}{$modeswitch nestedprocvars}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.html_elements, blink.node_list,
  blink.form_data, blink.form_state, v8.objects;

type
  { what a script tells about a custom element }
  TElementInternals = class(TScriptWrappable)
  public
    Element: TElement;
    { of setFormValue: nil, a text or files }
    Value: TFormData;
    HasValue, ValueIsText: Boolean;
    Flags: TValidityFlags;
    Message: UnicodeString;
    States: TScriptWrappable;
    { has what a script says about role and aria-... }
    Attributes: TElement;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  { The states that a custom element says it is in. Style sheets see them as :state(name). }
  TCustomStateSet = class(TScriptWrappable)
  public
    Names: TNameArray;
    function IdlInterface: LongInt; override;
    function Has(const Name: UnicodeString): Boolean;
  end;

  { A click on a button sends its form, resets it, or opens and closes something that it commands. }
  THTMLButtonElement = class(THTMLFormAssociatedElement)
  public
    function HasActivationBehavior: Boolean; override;
    procedure Activate(Event: TEvent); override;
  end;

  { A click on a label counts as one on its control. FIsPassingClick keeps the second click from coming back here. }
  THTMLLabelElement = class(THTMLElement)
  private
    FIsPassingClick: Boolean;
  public
    function HasActivationBehavior: Boolean; override;
    procedure Activate(Event: TEvent); override;
  end;

  THTMLOutputElement = class(THTMLFormAssociatedElement)
  public
    { what reset() puts there, once a script has given it a value }
    DefaultValue: UnicodeString;
    HasDefault: Boolean;
  end;

{ a custom element that takes part in forms }
function IsFormCustom(Element: TElement): Boolean;
{ click() of a script, or a click that goes on to the control of a label }
procedure Click(Element: TElement; IsTrusted: Boolean);
{ the control that a label is for, or nil }
function ControlOfLabel(Label_: TElement): TElement;
{ The internals of a custom element. If it has none yet they are made, or, without IsMade, nil comes back. }
function InternalsOf(Element: TElement; IsMade: Boolean): TElementInternals;
{ What the browser tells somebody who has filled in this control wrongly; '' if all is well. }
function ValidationMessage(Element: TElement): UnicodeString;
{ What is wrong with the value of the control. }
function ValidityFlagsOf(Element: TElement): TValidityFlags;
{ fires input and change, as if somebody had done it }
procedure FireInputAndChange(Element: TElement);
procedure RegisterFormControls;
{ Marks all in a field for text, as select() does. In other controls nothing. }
procedure SelectAllIn(Element: TElement);

implementation

uses
  SysUtils, Math, blink.atomic_string, blink.qualified_name, blink.string_functions, blink.html_parser_idioms,
  blink.blob, blink.event_loop, blink.focus_controller, blink.idl, blink.local_frame, blink.reflection,
  blink.custom_element, blink.date_components, blink.date_time_edit, blink.shadow_trees, blink.mutation_observer,
  v8.builtins_date,
    v8.contexts,
  v8.execution, v8.js_objects, v8.map, v8.object_, v8.roots, v8.string_;

{ The element whose member is called. }
function El(C: TCall): TElement; inline;
begin
  Result := TElement(C.This);
end;

function Attr(E: TElement; Name: THTMLAttr): UnicodeString; inline;
begin
  Result := E.GetAttribute(TQualifiedName(Name));
end;

function HasAttr(E: TElement; Name: THTMLAttr): Boolean; inline;
begin
  Result := E.HasAttribute(TQualifiedName(Name));
end;

{ --- internals --- }

procedure TElementInternals.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(Value);
  Visitor.Trace(States);
  Visitor.Trace(Attributes);
end;

{ Which interface of the tables this is. }
function TElementInternals.IdlInterface: LongInt;
begin
  Result := iElementInternals;
end;

function TCustomStateSet.IdlInterface: LongInt;
begin
  Result := iCustomStateSet;
end;

function TCustomStateSet.Has(const Name: UnicodeString): Boolean;
var
  S: UnicodeString;
begin
  for S in Names do
    if S = Name then
      Exit(True);
  Result := False;
end;

{ They are kept with the element, so attachInternals and the browser itself use the same object. }
function InternalsOf(Element: TElement; IsMade: Boolean): TElementInternals;
begin
  Result := TElementInternals(Element.Parts['internals']);
  if (Result <> nil) or not IsMade then
    Exit;
  Result := TElementInternals.Create;
  Result.Element := Element;
  Element.Parts['internals'] := Result;
end;

{ What internals.role = 'button' says must not appear as an attribute of the element. So it is written to a second
  element, which is in no page and only holds these attributes. }
function AttributesOf(Obj: TScriptWrappable): TElement;
var
  I: TElementInternals;
begin
  I := TElementInternals(Obj);
  if I.Attributes = nil then
  begin
    I.Attributes := TElement.Create(I.Element.TagQName, I.Element.GetDocument);
    I.Attributes.Parts[kStandsFor] := I.Element;
  end;
  Result := I.Attributes;
end;

{ True if the class of the element has the static property formAssociated. }
function IsFormCustom(Element: TElement): Boolean;
begin
  Result := (Element.CustomDefinition <> nil) and (Element.CustomState in [kPrecustomized, kCustomElement]) and
    TCustomElementDefinition(Element.CustomDefinition).IsFormAssociated;
end;

{ What setValidity has said. Blink's own controls find this out by themselves. }
function CustomValidity(Element: TElement): TValidityFlags;
var
  I: TElementInternals;
begin
  I := InternalsOf(Element, False);
  if (I = nil) or not IsFormCustom(Element) then
    Result := []
  else
    Result := I.Flags;
end;

{ Adds what a custom element has given with setFormValue to the data of a form that is being sent. A text or a file goes
  under the name of the element; a FormData brings names of its own. }
function AddCustom(Element: TElement; Data: TFormData): Boolean;
var
  I: TElementInternals;
  E: TFormEntry;
begin
  Result := IsFormCustom(Element);
  if not Result then
    Exit;
  I := InternalsOf(Element, False);
  if (I = nil) or (I.Value = nil) then
    Exit;
  if I.ValueIsText then
  begin
    if Attr(Element, kNameAttr) = '' then
      Exit;
    Data.Append(Attr(Element, kNameAttr), I.Value.Entries[0].Value);
    Data.Entries[High(Data.Entries)].File_ := I.Value.Entries[0].File_;
    Exit;
  end;
  for E in I.Value.Entries do
  begin
    Data.Append(E.Name, E.Value);
    Data.Entries[High(Data.Entries)].File_ := E.File_;
  end;
end;

{ --- validity --- }

type
  TValidityState = class(TScriptWrappable)
  public
    Element: TElement;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

procedure TValidityState.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

function TValidityState.IdlInterface: LongInt;
begin
  Result := iValidityState;
end;

{ Members such as validity exist for controls and for ElementInternals. This gives the element in both cases, or nil
  after it has thrown. }
function ElementOf(C: TCall): TElement;
begin
  if C.This is TElementInternals then
  begin
    Result := TElementInternals(C.This).Element;
    if not IsFormCustom(Result) then
    begin
      C.Throw(TDOMExceptionCode.kNotSupportedError, 'The target element is not a form-associated custom element.');
      Result := nil;
    end;
  end
  else
    Result := El(C);
end;

function ValidityFlagsOf(Element: TElement): TValidityFlags;
begin
  Result := ValidityOf(Element);
end;

const
  kFlagNames: array[TValidityFlag] of UnicodeString = ('valueMissing', 'typeMismatch', 'patternMismatch', 'tooLong',
    'tooShort', 'rangeUnderflow', 'rangeOverflow', 'stepMismatch', 'badInput', 'customError');

{ The texts of Chromium in English. If more than one thing is wrong, the order here decides which one is told. }
function ValidationMessage(Element: TElement): UnicodeString;
var
  F: TValidityFlags;
  Range: TStepRange;
  Kind: TInputType;
begin
  Result := '';
  if not CanBeValidated(Element) then
    Exit;
  F := ValidityOf(Element);
  if F = [] then
    Exit;
  if IsFormCustom(Element) then
    Exit(InternalsOf(Element, True).Message);
  if kCustomError in F then
    Exit(THTMLFormAssociatedElement(Element).CustomError);
  Kind := kText;
  if Element.HTMLTag = kInputTag then
    Kind := GetInputType(Element);
  if kValueMissing in F then
  begin
    if Element.HTMLTag = kSelectTag then
      Exit('Please select an item in the list.');
    case Kind of
      kCheckbox: Exit('Please check this box if you want to proceed.');
      kRadio: Exit('Please select one of these options.');
      kFile:
        if HasAttr(Element, kMultipleAttr) then
          Exit('Please select one or more files.')
        else
          Exit('Please select a file.');
    end;
    Exit('Please fill out this field.');
  end;
  if kTypeMismatch in F then
    if Kind = kUrl then
      Exit('Please enter a URL.')
    else if HasAttr(Element, kMultipleAttr) then
      Exit('Please enter a comma separated list of email addresses.')
    else
      Exit('Please enter an email address.');
  if kPatternMismatch in F then
    Exit('Please match the requested format.');
  if kTooLong in F then
    Exit(UnicodeString(Format('Please shorten this text to %d characters or less (you are currently using %d ' +
      'characters).', [ParseCount(Attr(Element, kMaxlengthAttr), 0), Length(ControlValue(Element))])));
  if kTooShort in F then
    Exit(UnicodeString(Format('Please lengthen this text to %d characters or more (you are currently using %d ' +
      'characters).', [ParseCount(Attr(Element, kMinlengthAttr), 0), Length(ControlValue(Element))])));
  Range := StepRangeOf(Element);
  if kRangeUnderflow in F then
    Exit('Value must be greater than or equal to ' + TextOfNumber(Kind, Range.Minimum) + '.');
  if kRangeOverflow in F then
    Exit('Value must be less than or equal to ' + TextOfNumber(Kind, Range.Maximum) + '.');
  Result := 'Please enter a valid value.';
end;

procedure GetWillValidate(C: TCall);
var
  E: TElement;
begin
  E := ElementOf(C);
  if E <> nil then
    C.ReturnFlag(CanBeValidated(E));
end;

{ control.validity is the same object each time and shows the state at the moment when it is asked. }
procedure GetValidity(C: TCall);
var
  E: TElement;
  V: TValidityState;
begin
  E := ElementOf(C);
  if E = nil then
    Exit;
  V := TValidityState(E.Parts['validity']);
  if V = nil then
  begin
    V := TValidityState.Create;
    V.Element := E;
    E.Parts['validity'] := V;
  end;
  C.Return(V);
end;

{ One procedure for all ten flags: the name of the member that was called says which one is meant. }
procedure GetFlag(C: TCall);
var
  F: TValidityFlags;
  I: TValidityFlag;
begin
  F := ValidityOf(TValidityState(C.This).Element);
  if C.Member.Code = ValidityState_valid then
    C.ReturnFlag(F = [])
  else
    for I := Low(TValidityFlag) to High(TValidityFlag) do
      if UnicodeString(C.Member.Name) = kFlagNames[I] then
        C.ReturnFlag(I in F);
end;

procedure GetValidationMessage(C: TCall);
var
  E: TElement;
begin
  E := ElementOf(C);
  if E <> nil then
    C.ReturnText(ValidationMessage(E));
end;

procedure SetCustomValidity(C: TCall);
begin
  THTMLFormAssociatedElement(C.This).CustomError := C.Text(0);
end;

{ Fires the event invalid at each control that is not filled in right. First becomes the first one whose event nobody
  has cancelled: that one gets the focus and a message. }
function CheckAll(const Controls: TNodes; out First: TElement): Boolean;
var
  Node: TNode;
  Bad: TNodes;
begin
  Result := True;
  First := nil;
  Bad := nil;
  for Node in Controls do
    if CanBeValidated(TElement(Node)) and (ValidityOf(TElement(Node)) <> []) then
    begin
      SetLength(Bad, Length(Bad) + 1);
      Bad[High(Bad)] := Node;
    end;
  { The list is made before any event is fired, because listeners can change the form. }
  for Node in Bad do
  begin
    Result := False;
    if Node.Fire('invalid', False, True) and (First = nil) then
      First := TElement(Node);
  end;
end;

{ All controls of a form, or the control itself. }
function ControlsFor(E: TElement): TNodes;
begin
  if E.HTMLTag = kFormTag then
    Result := ControlsOf(E)
  else
  begin
    SetLength(Result, 1);
    Result[0] := E;
  end;
end;

{ checkValidity() only answers and fires the events. }
procedure CheckValidity(C: TCall);
var
  E, First: TElement;
begin
  E := ElementOf(C);
  if E <> nil then
    C.ReturnFlag(CheckAll(ControlsFor(E), First));
end;

{ Also shows the person where the trouble is, by moving the focus there. }
function CheckAndShow(E: TElement): Boolean;
var
  First: TElement;
begin
  Result := CheckAll(ControlsFor(E), First);
  if First <> nil then
    Focus(First);
end;

procedure ReportValidity(C: TCall);
var
  E: TElement;
begin
  E := ElementOf(C);
  if E <> nil then
    C.ReturnFlag(CheckAndShow(E));
end;

{ --- labels and forms --- }

{ The elements that a label can be for. }
function IsLabelable(E: TElement): Boolean;
begin
  case E.HTMLTag of
    kInputTag: Result := GetInputType(E) <> kHidden;
    kButtonTag, kMeterTag, kOutputTag, kProgressTag, kSelectTag, kTextareaTag: Result := True;
  else
    Result := IsFormCustom(E);
  end;
end;

{ With an attribute for it is the element of that id, or none. Otherwise it is the first control within the label. }
function ControlOfLabel(Label_: TElement): TElement;
var
  Root: TNode;
begin
  if HasAttr(Label_, kForAttr) then
  begin
    Root := Label_.TreeRoot;
    Result := nil;
    if (Root is TContainerNode) and (Attr(Label_, kForAttr) <> '') then
      Result := TContainerNode(Root).GetElementById(Label_.GetAttribute(TQualifiedName(kForAttr)));
    if (Result <> nil) and not IsLabelable(Result) then
      Result := nil;
    Exit;
  end;
  Result := NextElement(Label_, Label_);
  while (Result <> nil) and not IsLabelable(Result) do
    Result := NextElement(Result, Label_);
end;

procedure GetControl(C: TCall); begin C.Return(ControlOfLabel(El(C))); end;

type
  { The list control.labels, which follows all changes of the page. }
  TLabelsList = class(TLiveList)
  public
    Control: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TLabelsList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Control);
end;

{ Looks at every label of the tree, since any of them can name the control by its id. }
procedure CollectLabels(List: TLiveList; var Nodes: TNodes);
var
  Root: TNode;
  E: TElement;
begin
  Root := TLabelsList(List).Control.TreeRoot;
  E := NextElement(Root, Root);
  if (Root is TElement) and (TElement(Root).HTMLTag = kLabelTag) then
    E := TElement(Root);
  while E <> nil do
  begin
    if (E.HTMLTag = kLabelTag) and (ControlOfLabel(E) = TLabelsList(List).Control) then
      Insert(E, Nodes, Length(Nodes));
    E := NextElement(E, Root);
  end;
end;

{ A hidden field has no labels, but also remembers its list in case that its type changes. }
procedure GetLabels(C: TCall);
var
  E: TElement;
  L: TLabelsList;
begin
  E := ElementOf(C);
  if E = nil then
    Exit;
  if (E.HTMLTag = kInputTag) and (GetInputType(E) = kHidden) then
  begin
    C.ReturnNull;
    Exit;
  end;
  L := TLabelsList(E.Parts['labels']);
  if L = nil then
  begin
    L := TLabelsList.Create(iNodeList, E, nil);
    L.Control := E;
    L.Collector := CollectLabels;
    E.Parts['labels'] := L;
  end;
  C.Return(L);
end;

{ The form that an element belongs to. A label has that of its control, a legend that of its fieldset, and an option
  that of its select. }
procedure GetForm(C: TCall);
var
  E: TElement;
begin
  E := ElementOf(C);
  if E = nil then
    Exit;
  case E.HTMLTag of
    kLabelTag: E := ControlOfLabel(E);
    kLegendTag:
    begin
      E := E.ParentElement;
      if (E <> nil) and (E.HTMLTag <> kFieldsetTag) then
        E := nil;
    end;
    kOptionTag: E := OwnerSelect(E);
  end;
  if (E = nil) or (E.HTMLTag = kLabelTag) then
    C.ReturnNull
  else
    C.Return(FormOwner(E));
end;

{ --- lists of controls --- }

{ Fills form.elements and fieldset.elements. Buttons of type image are left out, as they always have been. }
procedure CollectControls(List: TLiveList; var Nodes: TNodes);
var
  Node: TNode;
  E: TElement;
begin
  if TElement(List.Root).HTMLTag = kFormTag then
  begin
    for Node in ControlsOf(TElement(List.Root)) do
      if (TElement(Node).HTMLTag <> kInputTag) or (GetInputType(TElement(Node)) <> kImage) then
        Insert(Node, Nodes, Length(Nodes));
    Exit;
  end;
  E := NextElement(List.Root, List.Root);
  while E <> nil do
  begin
    if IsListed(E) and ((E.HTMLTag <> kInputTag) or (GetInputType(E) <> kImage)) then
      Insert(E, Nodes, Length(Nodes));
    E := NextElement(E, List.Root);
  end;
end;

{ The list of the controls of a form or a fieldset, made when it is asked for. }
function ElementsOf(Owner: TElement): TLiveList;
begin
  Result := TLiveList(Owner.Parts['elements']);
  if Result <> nil then
    Exit;
  if Owner.HTMLTag = kFormTag then
    Result := TLiveList.Create(iHTMLFormControlsCollection, Owner, nil)
  else
    Result := TLiveList.Create(iHTMLCollection, Owner, nil);
  Result.Collector := CollectControls;
  Owner.Parts['elements'] := Result;
end;

procedure GetElements(C: TCall); begin C.Return(ElementsOf(El(C))); end;

{ more than one control with this name }
type
  { What form.elements.name gives when there is more than one control with this name, mostly radio buttons. }
  TRadioNodeList = class(TLiveList)
  public
    Form: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TRadioNodeList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Form);
end;

{ By its id or by its name. }
function IsCalled(E: TElement; const Name: UnicodeString): Boolean;
begin
  Result := (UnicodeString(E.GetIdAttribute) = Name) or (Attr(E, kNameAttr) = Name);
end;

{ All controls with that name. For form.name pictures count too, but only if there is no control. }
procedure CollectCalled(List: TLiveList; var Nodes: TNodes);
var
  Node: TNode;
  E: TElement;
begin
  for Node in ControlsOf(TRadioNodeList(List).Form) do
    if IsCalled(TElement(Node), List.Name) and ((TElement(Node).HTMLTag <> kInputTag) or
      (GetInputType(TElement(Node)) <> kImage)) then
      Insert(Node, Nodes, Length(Nodes));
  if Nodes <> nil then
    Exit;
  { form.name goes for pictures too }
  if not List.IsFlat then
    Exit;
  E := NextElement(TRadioNodeList(List).Form, TRadioNodeList(List).Form);
  while E <> nil do
  begin
    if (E.HTMLTag = kImgTag) and IsCalled(E, List.Name) then
      Insert(E, Nodes, Length(Nodes));
    E := NextElement(E, TRadioNodeList(List).Form);
  end;
end;

{ What stands for a name in a form: nil, the only control, or a list of them. The lists are kept by their name. }
function ControlsCalled(Form: TElement; const Name: UnicodeString; WithImages: Boolean): TScriptWrappable;
var
  L: TRadioNodeList;
begin
  if Name = '' then
    Exit(nil);
  L := TRadioNodeList(Form.Parts['called ' + Name]);
  if L = nil then
  begin
    L := TRadioNodeList.Create(iRadioNodeList, Form, nil);
    L.Form := Form;
    L.Name := Name;
    L.Collector := CollectCalled;
    { only a sign here }
    L.IsFlat := WithImages;
    Form.Parts['called ' + Name] := L;
  end;
  case L.Count of
    0: Result := nil;
    1: Result := L[0];
  else
    Result := L;
  end;
end;

procedure ControlByName(C: TCall);
begin
  C.Return(ControlsCalled(TElement(TLiveList(C.This).Root), C.Text(0), False));
end;

{ form.elements.city. If there is none, the script sees undefined. }
procedure ControlNamed(C: TCall);
var
  Found: TScriptWrappable;
begin
  Found := ControlsCalled(TElement(TLiveList(C.This).Root), C.Text(0), False);
  C.IsMissing := Found = nil;
  C.Return(Found);
end;

{ The radio button of the list that is chosen, or nil. }
function CheckedRadio(L: TLiveList): TElement;
var
  I: LongInt;
begin
  for I := 0 to L.Count - 1 do
    if (TElement(L[I]).HTMLTag = kInputTag) and (GetInputType(TElement(L[I])) = kRadio) and
      IsChecked(TElement(L[I])) then
      Exit(TElement(L[I]));
  Result := nil;
end;

procedure GetRadioValue(C: TCall);
var
  E: TElement;
begin
  E := CheckedRadio(TLiveList(C.This));
  if E = nil then
    C.ReturnText('')
  else
    C.ReturnText(ControlValue(E));
end;

{ Chooses the button with this value, as if the person had done it. }
procedure SetRadioValue(C: TCall);
var
  I: LongInt;
  E: TElement;
begin
  for I := 0 to TLiveList(C.This).Count - 1 do
  begin
    E := TElement(TLiveList(C.This)[I]);
    if (E.HTMLTag = kInputTag) and (GetInputType(E) = kRadio) and (ControlValue(E) = C.Text(0)) then
    begin
      THTMLInputElement(E).CheckedIsDirty := True;
      THTMLInputElement(E).SetChecked(True);
      Exit;
    end;
  end;
end;

{ --- forms --- }

type
  { names that a form has once known mean the same element as long as that belongs to the form }
  TPastNames = class(TScriptWrappable)
  public
    Names: array of UnicodeString;
    Elements: array of TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TPastNames.Trace(Visitor: TVisitor);
var
  E: TElement;
begin
  inherited Trace(Visitor);
  for E in Elements do
    Visitor.Trace(E);
end;

{ form.city. The form remembers each name under which it has given an element. After the name of that element has
  changed, the old one still leads to it, as long as no other control has it. }
procedure FormNamed(C: TCall);
var
  Found: TScriptWrappable;
  Past: TPastNames;
  I: LongInt;
begin
  Found := ControlsCalled(El(C), C.Text(0), True);
  Past := TPastNames(El(C).Parts['past names']);
  if (Found = nil) and (Past <> nil) then
    for I := 0 to High(Past.Names) do
      if (Past.Names[I] = C.Text(0)) and ((FormOwner(Past.Elements[I]) = El(C)) or
        El(C).Contains(Past.Elements[I])) then
        Found := Past.Elements[I];
  if (Found is TElement) then
  begin
    if Past = nil then
    begin
      Past := TPastNames.Create;
      El(C).Parts['past names'] := Past;
    end;
    I := 0;
    while (I < Length(Past.Names)) and (Past.Names[I] <> C.Text(0)) do
      Inc(I);
    if I = Length(Past.Names) then
    begin
      SetLength(Past.Names, I + 1);
      SetLength(Past.Elements, I + 1);
      Past.Names[I] := C.Text(0);
    end;
    Past.Elements[I] := TElement(Found);
  end;
  C.IsMissing := Found = nil;
  C.Return(Found);
end;

{ The names that Object.getOwnPropertyNames finds in a form, each once. }
function FormNames(Obj: TScriptWrappable): TNameArray;
var
  Node: TNode;
  Names: TNameArray;

  procedure Add(const S: UnicodeString);
  var
    T: UnicodeString;
  begin
    if S = '' then
      Exit;
    for T in Names do
      if T = S then
        Exit;
    Insert(S, Names, Length(Names));
  end;

begin
  Names := nil;
  for Node in ControlsOf(TElement(Obj)) do
  begin
    Add(TElement(Node).GetIdAttribute);
    Add(Attr(TElement(Node), kNameAttr));
  end;
  Result := Names;
end;

function ControlNames(Obj: TScriptWrappable): TNameArray;
begin
  Result := FormNames(TLiveList(Obj).Root);
end;

{ form.length: how many controls there are. }
function FormLength(Obj: TScriptWrappable): LongWord;
begin
  Result := ElementsOf(TElement(Obj)).Count;
end;

procedure GetFormLength(C: TCall); begin C.ReturnInt(FormLength(C.This)); end;

procedure GetFormItem(C: TCall);
begin
  if C.Int(0) < FormLength(C.This) then
    C.Return(ElementsOf(El(C))[C.Int(0)])
  else
    C.ReturnNull;
end;

{ The address that a form or a button sends to. An empty one means the page itself. }
procedure GetAction(C: TCall);
var
  Name: THTMLAttr;
  S: UnicodeString;
begin
  Name := kActionAttr;
  if El(C).HTMLTag <> kFormTag then
    Name := kFormactionAttr;
  S := StripLeadingAndTrailingHTMLSpaces(Attr(El(C), Name));
  if S = '' then
    C.ReturnText(El(C).GetDocument.Url)
  else
    C.ReturnText(UrlAttribute(El(C), TQualifiedName(Name)));
end;

procedure SetAction(C: TCall);
begin
  if El(C).HTMLTag = kFormTag then
    SetText(El(C), kActionAttr, C.Text(0))
  else
    SetText(El(C), kFormactionAttr, C.Text(0));
end;

{ Only the three ways of sending that exist are given back; anything else is the first of them. A button without the
  attribute says '', which means that the form decides. }
procedure GetEnctype(C: TCall);
begin
  if El(C).HTMLTag = kFormTag then
    C.ReturnText(EncodingOf(Attr(El(C), kEnctypeAttr)))
  else if HasAttr(El(C), kFormenctypeAttr) then
    C.ReturnText(EncodingOf(Attr(El(C), kFormenctypeAttr)))
  else
    C.ReturnText('');
end;

procedure SetEnctype(C: TCall);
begin
  if El(C).HTMLTag = kFormTag then
    SetText(El(C), kEnctypeAttr, C.Text(0))
  else
    SetText(El(C), kFormenctypeAttr, C.Text(0));
end;

{ get, post or dialog, by the same rule. }
procedure GetMethod(C: TCall);
begin
  if El(C).HTMLTag = kFormTag then
    C.ReturnText(MethodOf(Attr(El(C), kMethodAttr)))
  else if HasAttr(El(C), kFormmethodAttr) then
    C.ReturnText(MethodOf(Attr(El(C), kFormmethodAttr)))
  else
    C.ReturnText('');
end;

procedure SetMethod(C: TCall);
begin
  if El(C).HTMLTag = kFormTag then
    SetText(El(C), kMethodAttr, C.Text(0))
  else
    SetText(El(C), kFormmethodAttr, C.Text(0));
end;

{ form.submit() sends the form without checking it and without the event submit. }
procedure DoSubmit(C: TCall); begin Submit(El(C), nil, False); end;

{ form.requestSubmit(button) does what a click on the button would do. }
procedure RequestSubmit(C: TCall);
var
  Button: TElement;
begin
  Button := nil;
  if C.Has(0) and not C.IsNull(0) then
  begin
    Button := TElement(C.Obj(0));
    if not IsSubmitButton(Button) then
    begin
      C.ThrowType('The specified element is not a submit button.');
      Exit;
    end;
    if FormOwner(Button) <> El(C) then
    begin
      C.Throw(TDOMExceptionCode.kNotFoundError, 'The specified element is not owned by this form element.');
      Exit;
    end;
  end;
  Submit(El(C), Button, True);
end;

{ Fires the event reset, and if nobody cancels it puts all controls back to what the page said at first. IsResetting
  keeps a listener that calls reset() from starting it all again. }
procedure ResetControls(Form, Button: TElement);
var
  Node: TNode;
  E: TElement;
  F: THTMLFormElement;
begin
  F := THTMLFormElement(Form);
  if F.IsResetting then
    Exit;
  F.IsResetting := True;
  if Form.Fire('reset', True, True) then
    for Node in ControlsOf(Form) do
    begin
      E := TElement(Node);
      if E is TTextControl then
        TTextControl(E).Reset
      else if E is THTMLSelectElement then
        THTMLSelectElement(E).Reset
      else if E is THTMLOutputElement then
      begin
        if THTMLOutputElement(E).HasDefault then
          E.SetTextContent(THTMLOutputElement(E).DefaultValue);
        THTMLOutputElement(E).HasDefault := False;
      end
      else if IsFormCustom(E) then
        EnqueueCallback(E, TCustomCallback.kFormReset, []);
    end;
  F.IsResetting := False;
end;

procedure DoReset(C: TCall); begin ResetControls(El(C), nil); end;

procedure GetRelList(C: TCall); begin C.Return(TokenListOf(El(C), TQualifiedName(kRelAttr))); end;

{ --- a click --- }

{ Makes the event click as if a mouse had been there. Controls that are disabled do not get it. The part "clicking"
  keeps an element whose listener calls click() from going round in circles. }
procedure Click(Element: TElement; IsTrusted: Boolean);
var
  E: TEvent;
begin
  if (Element.HTMLTag in [kButtonTag, kInputTag, kSelectTag, kTextareaTag, kFieldsetTag]) and IsDisabled(Element) or
    IsFormCustom(Element) and IsActuallyDisabled(Element) then
    Exit;
  if Element.Parts['clicking'] <> nil then
    Exit;
  Element.Parts['clicking'] := Element;
  E := TEvent.CreateOf(iPointerEvent, 'click', True, True, True);
  E.IsTrusted := IsTrusted;
  E.Fields.PutObj('view', Element.GetDocument.Window);
  E.Fields.PutNumber('pointerId', -1);
  Element.DispatchEvent(E);
  Element.Parts['clicking'] := nil;
end;

procedure DoClick(C: TCall); begin Click(El(C), False); end;

{ What controls such as check boxes tell after the person has changed them. }
procedure FireInputAndChange(Element: TElement);
var
  E: TEvent;
begin
  E := TEvent.Create('input', True, False, True);
  E.IsTrusted := True;
  Element.DispatchEvent(E);
  Element.Fire('change', True);
end;

function THTMLButtonElement.HasActivationBehavior: Boolean;
begin
  Result := True;
end;

{ Runs when nobody has cancelled the click. A button in a form sends it, unless its type says something else or it has a
  command. Only then, or outside of a form, it opens a popover or does what its command says. }
procedure THTMLButtonElement.Activate(Event: TEvent);
var
  Form_: TElement;
  Kind: UnicodeString;
begin
  if IsActuallyDisabled(Self) then
    Exit;
  Kind := Attr(Self, kTypeAttr);
  Form_ := FormOwner(Self);
  if (Form_ <> nil) and Form_.IsConnected then
  begin
    if EqualIgnoringAsciiCase(Kind, 'reset') then
    begin
      ResetControls(Form_, Self);
      Exit;
    end;
    if IsSubmitButton(Self) and (EqualIgnoringAsciiCase(Kind, 'submit') or not (HasAttr(Self, kCommandAttr) or
      HasAttr(Self, kCommandforAttr))) then
    begin
      Submit(Form_, Self, True);
      Exit;
    end;
    if not EqualIgnoringAsciiCase(Kind, 'button') and not EqualIgnoringAsciiCase(Kind, 'reset') then
      Exit;
  end;
  if Assigned(ActivateInvoker) then
    ActivateInvoker(Self, Event);
end;

function THTMLLabelElement.HasActivationBehavior: Boolean;
begin
  Result := True;
end;

{ Is there something between the label and the place of the click that does something itself, such as a link? Then the
  click is not for the control. }
function IsInteractive(Node: TNode; Label_: TElement): Boolean;
var
  E: TElement;
begin
  if Node is TElement then
    E := TElement(Node)
  else
    E := Node.ParentElement;
  while (E <> nil) and (E <> Label_) do
  begin
    case E.HTMLTag of
      kAudioTag, kVideoTag:
        if HasAttr(E, kControlsAttr) then
          Exit(True);
      kImgTag, kObjectTag:
        if HasAttr(E, kUsemapAttr) then
          Exit(True);
      kInputTag:
        if GetInputType(E) <> kHidden then
          Exit(True);
      kButtonTag, kDetailsTag, kEmbedTag, kIFrameTag, kLabelTag, kSelectTag, kTextareaTag, kSummaryTag: Exit(True);
      kATag:
        if HasAttr(E, kHrefAttr) then
          Exit(True);
    end;
    if IsFormCustom(E) or HasAttr(E, kTabindexAttr) then
      Exit(True);
    E := E.ParentElement;
  end;
  Result := False;
end;

{ Passes the click on to the control, and the focus too if it was a real click. }
procedure THTMLLabelElement.Activate(Event: TEvent);
var
  Control: TElement;
begin
  if FIsPassingClick or not (Event.Target is TNode) then
    Exit;
  Control := ControlOfLabel(Self);
  if Control = nil then
    Exit;
  { A click on the control itself has done its work already and comes past the label on its way up. }
  if Control.ShadowIncludes(TNode(Event.Target)) or IsInteractive(TNode(Event.Target), Self) then
    Exit;
  FIsPassingClick := True;
  Click(Control, Event.IsTrusted);
  if IsFocusable(Control) and Event.IsTrusted then
    Focus(Control, TFocusKind.kMouse);
  FIsPassingClick := False;
end;

{ --- input --- }

function In_(C: TCall): THTMLInputElement; inline;
begin
  Result := THTMLInputElement(C.This);
end;

const
  kTypeNames: array[TInputType] of UnicodeString = ('text', 'hidden', 'search', 'tel', 'url', 'email', 'password',
    'date', 'month', 'week', 'time', 'datetime-local', 'number', 'range', 'color', 'checkbox', 'radio', 'file',
    'submit', 'image', 'reset', 'button');

{ What kind of control this is. For an input it is the type that is known, whatever the attribute says. A button is one
  to submit unless it says something else or has a command. }
procedure GetType(C: TCall);
var
  S: UnicodeString;
begin
  case El(C).HTMLTag of
    kInputTag: C.ReturnText(kTypeNames[In_(C).Kind]);
    kTextareaTag: C.ReturnText('textarea');
    kFieldsetTag: C.ReturnText('fieldset');
    kOutputTag: C.ReturnText('output');
    kSelectTag:
      if HasAttr(El(C), kMultipleAttr) then
        C.ReturnText('select-multiple')
      else
        C.ReturnText('select-one');
  else
    S := LowerCase(Attr(El(C), kTypeAttr));
    if (S <> 'reset') and (S <> 'button') and (S <> 'submit') then
      if HasAttr(El(C), kCommandAttr) or HasAttr(El(C), kCommandforAttr) then
        S := 'button'
      else
        S := 'submit';
    C.ReturnText(S);
  end;
end;

procedure SetType(C: TCall); begin SetText(El(C), kTypeAttr, C.Text(0)); end;

procedure GetValue(C: TCall); begin C.ReturnText(ControlValue(El(C))); end;

{ control.value = text. For a field for files only '' is allowed, which takes the files away; otherwise a page could
  send any file it likes. }
procedure SetValue_(C: TCall);
begin
  if (El(C) is THTMLInputElement) and (In_(C).Kind = kFile) and (C.Text(0) <> '') then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError,
      'This input element accepts a filename, which may only be programmatically set to ' +
      'the empty string.');
    Exit;
  end;
  TTextControl(C.This).SetValue(C.Text(0));
end;

procedure GetChecked(C: TCall); begin C.ReturnFlag(In_(C).IsChecked); end;

{ After this the attribute checked has no effect any more. }
procedure SetChecked_(C: TCall);
begin
  In_(C).CheckedIsDirty := True;
  In_(C).SetChecked(C.Flag(0));
end;

procedure GetIndeterminate(C: TCall); begin C.ReturnFlag(In_(C).IsIndeterminate); end;
procedure SetIndeterminate(C: TCall); begin In_(C).IsIndeterminate := C.Flag(0); end;

{ The files that somebody has chosen; null for other types. }
procedure GetFiles(C: TCall);
begin
  if In_(C).Kind <> kFile then
  begin
    C.ReturnNull;
    Exit;
  end;
  if In_(C).Files = nil then
    In_(C).Files := TFileList.Create;
  C.Return(In_(C).Files);
end;

{ Scripts may hand over a list that they have got from a drop or from another field. }
procedure SetFiles(C: TCall);
var
  I: LongInt;
  L: TFileList;
begin
  if (In_(C).Kind <> kFile) or C.IsNull(0) then
    Exit;
  L := TFileList(C.Obj(0));
  In_(C).Files := L;
  SetLength(In_(C).FileNames, Length(L.Files));
  for I := 0 to High(L.Files) do
    In_(C).FileNames[I] := L.Files[I].Name;
  { the field names them }
  In_(C).NoteChange;
end;

{ The datalist that proposes values, for types that can have one. }
procedure GetList(C: TCall);
begin
  if In_(C).Kind in [kHidden, kPassword, kCheckbox, kRadio, kFile, kSubmit, kImage, kReset, kButton] then
    C.ReturnNull
  else
    C.Return(DatalistOf(El(C)));
end;

{ maxLength and minLength, -1 if there is none. }
procedure GetLimit(C: TCall);
var
  Name: THTMLAttr;
begin
  Name := kMaxlengthAttr;
  if UnicodeString(C.Member.Name) = 'minLength' then
    Name := kMinlengthAttr;
  C.ReturnInt(ParseCount(Attr(El(C), Name), -1));
end;

{ Neither may cross the other: maxLength cannot be set below minLength. }
procedure SetLimit(C: TCall);
var
  Name, Other: THTMLAttr;
  Limit: LongInt;
begin
  Name := kMaxlengthAttr;
  Other := kMinlengthAttr;
  if UnicodeString(C.Member.Name) = 'minLength' then
  begin
    Name := kMinlengthAttr;
    Other := kMaxlengthAttr;
  end;
  Limit := ParseCount(Attr(El(C), Other), -1);
  if C.Int(0) < 0 then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The value provided (' + UnicodeString(IntToStr(C.Int(0))) +
      ') is not positive or 0.')
  else if (Limit >= 0) and ((Name = kMaxlengthAttr) and (C.Int(0) < Limit) or (Name = kMinlengthAttr) and
    (C.Int(0) > Limit)) then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The ' + UnicodeString(C.Member.Name) + ' provided (' +
      UnicodeString(IntToStr(C.Int(0))) + ') is not on the right side of the other bound (' +
      UnicodeString(IntToStr(Limit)) + ').')
  else
    SetInt(El(C), TQualifiedName(Name), C.Int(0));
end;

{ size, rows and cols: numbers that must not be 0. Fallback is what the control has without the attribute. }
procedure GetCount(C: TCall);
var
  Name: THTMLAttr;
  Fallback, N: LongInt;
begin
  Name := kSizeAttr;
  Fallback := 20;
  if UnicodeString(C.Member.Name) = 'rows' then
  begin
    Name := kRowsAttr;
    Fallback := 2;
  end
  else if UnicodeString(C.Member.Name) = 'cols' then
    Name := kColsAttr;
  N := ParseCount(Attr(El(C), Name), Fallback);
  if N <= 0 then
    N := Fallback;
  C.ReturnInt(N);
end;

{ For size 0 is an error; for rows and cols it means the ordinary number. }
procedure SetCount(C: TCall);
begin
  case C.Member.Code of
    HTMLInputElement_size:
      if C.Int(0) = 0 then
        C.Throw(TDOMExceptionCode.kIndexSizeError, 'The value provided is 0, which is an invalid size.')
      else
        SetUnsigned(El(C), kSizeAttr, C.Int(0), 20);
    HTMLTextAreaElement_rows:
      if C.Int(0) = 0 then
        SetInt(El(C), kRowsAttr, 2)
      else
        SetUnsigned(El(C), kRowsAttr, C.Int(0), 2);
  else
    if C.Int(0) = 0 then
      SetInt(El(C), kColsAttr, 20)
    else
      SetUnsigned(El(C), kColsAttr, C.Int(0), 20);
  end;
end;

{ --- numbers and dates --- }

{ The types whose value can be counted with. }
function IsNumeric(Kind: TInputType): Boolean; inline;
begin
  Result := Kind in [kDate, kMonth, kWeek, kTime, kDateTimeLocal, kNumber, kRange];
end;

{ valueAsNumber: dates are milliseconds since 1970, months are counted from January 1970, and an empty field is NaN. }
procedure GetNumber(C: TCall);
var
  D: Double;
begin
  if IsNumeric(In_(C).Kind) and NumberOfValue(In_(C).Kind, In_(C).Value, D) then
    C.ReturnNumber(D)
  else
    C.ReturnNumber(NaN);
end;

{ Writes the number the way the type wants it, for example as 2026-12-27. }
procedure SetNumber(C: TCall);
begin
  if IsInfinite(C.Number(0)) then
    C.ThrowType('The value provided is infinite.')
  else if not IsNumeric(In_(C).Kind) then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'This input element does not support Number values.')
  else
    In_(C).SetValue(TextOfNumber(In_(C).Kind, C.Number(0)));
end;

{ valueAsDate gives a new Date of JavaScript. Months are counted differently inside, so they are turned into
  milliseconds first. }
procedure GetDate(C: TCall);
var
  D: Double;
  Made: TTagged;

  procedure Make;
  begin
    Made := Construct(NativeOf(C.Realm.Context, TNativeSlot.sDateFunction), [NewNumber(D)]);
  end;

begin
  C.ReturnNull;
  if not (In_(C).Kind in [kDate, kMonth, kWeek, kTime]) or not NumberOfValue(In_(C).Kind, In_(C).Value, D) then
    Exit;
  if In_(C).Kind = kMonth then
    D := MonthsToMs(D);
  if RunInRealm(C.Realm, Make) then
    C.ReturnValue(Made);
end;

{ The other way round. null empties the field. }
procedure SetDate(C: TCall);
var
  D: Double;
begin
  if not (In_(C).Kind in [kDate, kMonth, kWeek, kTime]) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'This input element does not support Date values.');
    Exit;
  end;
  if C.IsNull(0) then
  begin
    In_(C).SetValue('');
    Exit;
  end;
  if not HasType(C.Value(0), TInstanceType.JS_DATE) then
  begin
    C.ThrowType('The provided value is not a Date.');
    Exit;
  end;
  D := DateValue(C.Value(0));
  if (In_(C).Kind = kMonth) and not IsNan(D) then
    D := MsToMonths(D);
  In_(C).SetValue(TextOfNumber(In_(C).Kind, D));
end;

{ stepUp(n) and stepDown(n), by the steps that the HTML standard gives. A value that lies between two steps first goes
  to the next one in the wanted direction, which already counts as one step. }
procedure StepBy(C: TCall);
var
  Range: TStepRange;
  Current, Value, Count, Top: Double;
  Kind: TInputType;
  IsAny, WasInvalid: Boolean;
begin
  Kind := In_(C).Kind;
  if not IsNumeric(Kind) then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'This form element is not steppable.');
    Exit;
  end;
  Range := StepRangeOf(In_(C));
  if not Range.HasStep then
  begin
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'This form element does not have an allowed value step.');
    Exit;
  end;
  if Range.Minimum > Range.Maximum then
    Exit;
  Count := 1;
  if C.Has(0) then
    Count := C.Int(0);
  if C.Member.Code = HTMLInputElement_stepDown then
    Count := -Count;
  WasInvalid := not NumberOfValue(Kind, In_(C).Value, Current);
  { An empty field counts as 0. }
  if WasInvalid then
    Current := 0;
  Top := Range.SnappedMaximum;
  if IsNan(Top) then
    Exit;
  Value := Current;
  IsAny := EqualIgnoringAsciiCase(Attr(In_(C), kStepAttr), 'any');
  if not IsAny and Range.Mismatches(Current) then
    if Count < 0 then
    begin
      Value := Range.Base + Floor64((Value - Range.Base) / Range.Step) * Range.Step;
      Count := Count + 1;
    end
    else if Count > 0 then
    begin
      Value := Range.Base + Ceil64((Value - Range.Base) / Range.Step) * Range.Step;
      Count := Count - 1;
    end;
  Value := Value + Range.Step * Count;
  { Adding 0.1 ten times gives 0.9999999999999999. Rounding to 15 digits takes such dust away. }
  if Range.IsReal then
    { with as many places as the numbers that it is made of have }
    Value := StrToFloat(FloatToStrF(Value, ffGeneral, 15, 0, DefaultFormatSettings), DefaultFormatSettings);
  { Outside of the allowed range it is the nearest allowed value. }
  if Value < Range.Minimum then
    Value := Range.Base + Ceil64((Range.Minimum - Range.Base) / Range.Step) * Range.Step;
  if Value > Range.Maximum then
    Value := Top;
  { If that led in the wrong direction, nothing happens: stepUp must never make a value smaller. }
  if not WasInvalid and ((Count < 0) and (Current < Value) or (Count > 0) and (Current > Value)) then
    Exit;
  In_(C).SetValue(TextOfNumber(Kind, Value));
end;

{ --- marked text --- }

type
  { Tells the page later that the marked part of a text has changed. Several changes within one task are told once. }
  TSelectTask = class(TTask)
  public
    Control: TTextControl;
    EventType: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TSelectTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Control);
end;

procedure TSelectTask.Run;
begin
  Control.Parts['waits for ' + EventType] := nil;
  Control.Fire(EventType, True);
end;

{ Marks a part of the text in a control, and tells it if that is another one than before. }
procedure SelectAndTell(T: TTextControl; Start, Stop: LongInt; Direction: TSelectionDirection);
var
  A, B: LongInt;
  D: TSelectionDirection;

  { The part "waits for ..." says that the event is on its way already. }
  procedure Tell(const EventType: UnicodeString);
  var
    Task: TSelectTask;
  begin
    if T.Parts['waits for ' + EventType] <> nil then
      Exit;
    T.Parts['waits for ' + EventType] := T;
    Task := TSelectTask.Create;
    Task.Control := T;
    Task.EventType := EventType;
    PostTask(Task);
  end;

begin
  A := T.SelectionStart;
  B := T.SelectionEnd;
  D := T.Direction;
  T.Select(Start, Stop, Direction);
  if (A <> T.SelectionStart) or (B <> T.SelectionEnd) or (D <> T.Direction) then
  begin
    Tell('select');
    Tell('selectionchange');
  end;
end;

function DirectionOf(const S: UnicodeString): TSelectionDirection;
begin
  if S = 'forward' then
    Result := kForwardDirection
  else if S = 'backward' then
    Result := kBackwardDirection
  else
    Result := kNoDirection;
end;

{ Throws for types that have no text one could mark, such as number. }
function Selectable(C: TCall): Boolean;
begin
  Result := TTextControl(C.This).HasSelection;
  if not Result then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'The input element''s type (''' + kTypeNames[In_(C).Kind] +
      ''') does not support selection.');
end;

{ null for such types, where setting it is an error. }
procedure GetStart(C: TCall);
begin
  if TTextControl(C.This).HasSelection then
    C.ReturnInt(TTextControl(C.This).SelectionStart)
  else
    C.ReturnNull;
end;

procedure GetEnd(C: TCall);
begin
  if TTextControl(C.This).HasSelection then
    C.ReturnInt(TTextControl(C.This).SelectionEnd)
  else
    C.ReturnNull;
end;

{ Numbers that a script gives may be as large as 2 to the 32nd. }
function Clamped(C: TCall; Index: LongInt): LongInt;
begin
  if C.IsNull(Index) or not C.Has(Index) then
    Result := 0
  else
    Result := Min(C.Int(Index), MaxInt);
end;

{ A start behind the end moves the end along. }
procedure SetStart(C: TCall);
var
  T: TTextControl;
begin
  T := TTextControl(C.This);
  if Selectable(C) then
    SelectAndTell(T, Clamped(C, 0), Max(T.SelectionEnd, Clamped(C, 0)), T.Direction);
end;

procedure SetEnd(C: TCall);
var
  T: TTextControl;
begin
  T := TTextControl(C.This);
  if Selectable(C) then
    SelectAndTell(T, Min(T.SelectionStart, Clamped(C, 0)), Clamped(C, 0), T.Direction);
end;

procedure GetDirection(C: TCall);
begin
  if not TTextControl(C.This).HasSelection then
    C.ReturnNull
  else
    case TTextControl(C.This).Direction of
      kForwardDirection: C.ReturnText('forward');
      kBackwardDirection: C.ReturnText('backward');
    else
      C.ReturnText('none');
    end;
end;

procedure SetDirection(C: TCall);
var
  T: TTextControl;
begin
  T := TTextControl(C.This);
  if Selectable(C) then
    SelectAndTell(T, T.SelectionStart, T.SelectionEnd, DirectionOf(C.Text(0)));
end;

{ setSelectionRange(start, end, direction). }
procedure SetRange(C: TCall);
begin
  if Selectable(C) then
    if C.Has(2) then
      SelectAndTell(TTextControl(C.This), Clamped(C, 0), Clamped(C, 1), DirectionOf(C.Text(2)))
    else
      SelectAndTell(TTextControl(C.This), Clamped(C, 0), Clamped(C, 1), kNoDirection);
end;

procedure SelectAllIn(Element: TElement);
begin
  if (Element is THTMLInputElement) and
    not (THTMLInputElement(Element).Kind in [kText, kSearch, kTel, kUrl, kEmail, kPassword, kNumber]) then
    Exit;
  if Element is TTextControl then
    SelectAndTell(TTextControl(Element), 0, MaxInt, kNoDirection);
end;

{ select() marks everything. In fields without text it does nothing, and without an error. }
procedure SelectAll(C: TCall);
begin
  SelectAllIn(El(C));
end;

{ Replaces a part of the text, by default the marked one. The last argument says what is marked afterwards: the new text
  ('select'), the place before or behind it, or what was marked before ('preserve'), moved along with the text around
  it. }
procedure SetRangeText(C: TCall);
var
  T: TTextControl;
  Start, Stop, OldStart, OldStop, Change, NewEnd: LongInt;
  S, Mode: UnicodeString;
begin
  if not Selectable(C) then
    Exit;
  T := TTextControl(C.This);
  Start := T.SelectionStart;
  Stop := T.SelectionEnd;
  Mode := 'preserve';
  if C.Has(1) then
  begin
    Start := Clamped(C, 1);
    Stop := Clamped(C, 2);
    if C.Has(3) then
      Mode := C.Text(3);
  end;
  if Start > Stop then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The provided start value (' + UnicodeString(IntToStr(Start)) +
      ') is larger than the provided end value (' + UnicodeString(IntToStr(Stop)) + ').');
    Exit;
  end;
  S := T.Value;
  Start := Min(Start, Length(S));
  Stop := Min(Stop, Length(S));
  OldStart := T.SelectionStart;
  OldStop := T.SelectionEnd;
  Delete(S, Start + 1, Stop - Start);
  Insert(C.Text(0), S, Start + 1);
  T.SetValue(S);
  NewEnd := Start + Length(C.Text(0));
  Change := Length(C.Text(0)) - (Stop - Start);
  if Mode = 'select' then
  begin
    OldStart := Start;
    OldStop := NewEnd;
  end
  else if Mode = 'start' then
  begin
    OldStart := Start;
    OldStop := Start;
  end
  else if Mode = 'end' then
  begin
    OldStart := NewEnd;
    OldStop := NewEnd;
  end
  else
  begin
    { What was behind the replaced part moves by the change of the length. What was within it goes to its beginning or
      its end. }
    if OldStart > Stop then
      Inc(OldStart, Change)
    else if OldStart > Start then
      OldStart := Start;
    if OldStop > Stop then
      Inc(OldStop, Change)
    else if OldStop > Start then
      OldStop := NewEnd;
  end;
  SelectAndTell(T, OldStart, OldStop, kNoDirection);
end;

{ The windows for choosing a date or a colour do not exist here. So this says what Chromium says to a page that calls it
  without a click. }
procedure ShowPicker(C: TCall);
begin
  if (El(C).HTMLTag = kInputTag) and (IsActuallyDisabled(El(C)) or HasAttr(El(C), kReadonlyAttr)) or
    IsActuallyDisabled(El(C)) then
    C.Throw(TDOMExceptionCode.kInvalidStateError, 'showPicker() cannot be used on immutable controls.')
  else
    C.Throw(TDOMExceptionCode.kNotAllowedError, 'showPicker() requires a user gesture.');
end;

{ --- textarea and output --- }

{ textarea.defaultValue is the text within the element. }
procedure GetDefaultText(C: TCall); begin C.ReturnText(El(C).OwnText); end;
procedure SetDefaultText(C: TCall); begin El(C).SetTextContent(C.Text(0)); end;
{ In units of UTF-16, as everywhere in scripts. }
procedure GetTextLength(C: TCall); begin C.ReturnInt(Length(ControlValue(El(C)))); end;

procedure GetWrap(C: TCall); begin C.ReturnText(Attr(El(C), kWrapAttr)); end;

{ An output has a text and a default. As long as no script has set the value, both are the same thing. }
procedure GetOutputDefault(C: TCall);
begin
  if THTMLOutputElement(C.This).HasDefault then
    C.ReturnText(THTMLOutputElement(C.This).DefaultValue)
  else
    C.ReturnText(El(C).TextContent);
end;

procedure SetOutputDefault(C: TCall);
begin
  if THTMLOutputElement(C.This).HasDefault then
    THTMLOutputElement(C.This).DefaultValue := C.Text(0)
  else
    El(C).SetTextContent(C.Text(0));
end;

procedure GetOutput(C: TCall); begin C.ReturnText(El(C).TextContent); end;

{ The first time that a value is set, the text of before becomes the default that reset() brings back. }
procedure SetOutput(C: TCall);
var
  O: THTMLOutputElement;
begin
  O := THTMLOutputElement(C.This);
  if not O.HasDefault then
    O.DefaultValue := O.TextContent;
  O.HasDefault := True;
  O.SetTextContent(C.Text(0));
end;

procedure GetHtmlFor(C: TCall); begin C.Return(TokenListOf(El(C), TQualifiedName(kForAttr))); end;
procedure SetHtmlFor(C: TCall); begin SetText(El(C), kForAttr, C.Text(0)); end;

{ --- select --- }

{ The select element, called on itself or on its list options. }
function Sel(C: TCall): THTMLSelectElement;
begin
  if C.This is TLiveList then
    Result := THTMLSelectElement(TLiveList(C.This).Root)
  else
    Result := THTMLSelectElement(C.This);
end;

{ All options of a select or a datalist, or only the chosen ones: then the list has a name. }
procedure CollectOptions(List: TLiveList; var Nodes: TNodes);
var
  O: TElement;
  Count: LongInt;
begin
  Count := 0;
  O := NextOption(List.Root, TElement(List.Root));
  while O <> nil do
  begin
    if (List.Name = '') or IsSelected(O) then
    begin
      if Count = Length(Nodes) then
        SetLength(Nodes, 2 * Count + 8);
      Nodes[Count] := O;
      Inc(Count);
    end;
    O := NextOption(O, TElement(List.Root));
  end;
  SetLength(Nodes, Count);
end;

{ The two lists that a select has. They are made when they are asked for. }
function OptionsOf(Select: TElement; OnlySelected: Boolean = False): TLiveList;
var
  Part: UnicodeString;
begin
  Part := 'options';
  if OnlySelected then
    Part := 'selected options';
  Result := TLiveList(Select.Parts[Part]);
  if Result <> nil then
    Exit;
  if OnlySelected or (Select.HTMLTag <> kSelectTag) then
    Result := TLiveList.Create(iHTMLCollection, Select, nil)
  else
    Result := TLiveList.Create(iHTMLOptionsCollection, Select, nil);
  if OnlySelected then
    Result.Name := 'selected';
  Result.Collector := CollectOptions;
  Select.Parts[Part] := Result;
end;

procedure GetOptions(C: TCall); begin C.Return(OptionsOf(El(C))); end;
procedure GetSelectedOptions(C: TCall); begin C.Return(OptionsOf(El(C), True)); end;
procedure GetOptionCount(C: TCall); begin C.ReturnInt(OptionsOf(Sel(C)).Count); end;

{ select.length = n adds empty options or removes the last ones. More than 100,000 are refused, as in Chromium. }
procedure SetOptionCount(C: TCall);
var
  S: THTMLSelectElement;
  L: TLiveList;
  N: Int64;
begin
  S := Sel(C);
  L := OptionsOf(S);
  N := C.Int(0);
  if N > 100000 then
    Exit;
  while L.Count < N do
    S.Insert(S.GetDocument.CreateElement(TQualifiedName(kOptionTag)), nil);
  while L.Count > N do
    L[L.Count - 1].Remove;
end;

function SelectLength(Obj: TScriptWrappable): LongWord;
begin
  Result := OptionsOf(TElement(Obj)).Count;
end;

{ null if there is none at that place. }
procedure GetOption(C: TCall);
begin
  if C.Int(0) < OptionsOf(Sel(C)).Count then
    C.Return(OptionsOf(Sel(C))[C.Int(0)])
  else
    C.ReturnNull;
end;

procedure GetOptionNamed(C: TCall); begin C.Return(OptionsOf(Sel(C)).Named(C.Text(0))); end;

procedure RemoveOption(S: THTMLSelectElement; Index: Int64);
begin
  if (Index >= 0) and (Index < OptionsOf(S).Count) then
    OptionsOf(S)[Index].ParentNode.RemoveTold(OptionsOf(S)[Index]);
end;

{ Inserts an option or an optgroup with the checks that insertBefore makes. }
procedure InsertOption(C: TCall; S: THTMLSelectElement; Item, Before: TNode);
var
  Parent: TContainerNode;
  Error: TInsertionError;
begin
  Parent := S;
  if Before <> nil then
    Parent := Before.ParentNode;
  if not Parent.CheckInsertion(Item, Before, nil, Error) then
    C.Throw(Error.Code, Error.Message)
  else
    Parent.Insert(Item, Before);
end;

{ select.add(option, before), where before is an element or an index. }
procedure AddOption(C: TCall);
var
  S: THTMLSelectElement;
  Before: TNode;
  L: TLiveList;
begin
  S := Sel(C);
  Before := nil;
  if C.Has(1) and not C.IsNull(1) then
    if C.Args[1].Kind = TIdlKind.kInterface then
    begin
      Before := TNode(C.Obj(1));
      if not S.Contains(Before) or (Before = S) then
      begin
        C.Throw(TDOMExceptionCode.kNotFoundError,
          'The node before which the new node is to be inserted is not a child of this node.');
        Exit;
      end;
    end
    else
    begin
      L := OptionsOf(S);
      if (C.Int(1) >= 0) and (C.Int(1) < L.Count) then
        Before := L[C.Int(1)];
    end;
  if Before = TNode(C.Obj(0)) then
    Exit;
  if TNode(C.Obj(0)).Contains(S) then
  begin
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, 'The new child element contains the parent.');
    Exit;
  end;
  InsertOption(C, S, TNode(C.Obj(0)), Before);
end;

{ select.remove(index) takes out an option. Without an argument it is the method that all elements have, which takes out
  the select itself. }
procedure DoRemoveOption(C: TCall);
begin
  if (C.This is TLiveList) or C.Has(0) then
    RemoveOption(Sel(C), C.Int(0))
  else if Sel(C).ParentNode <> nil then
    Sel(C).ParentNode.RemoveTold(Sel(C));
end;

{ select[i] = option. Empty options fill the gap if i lies behind the end; null removes the option. }
procedure SetOption(C: TCall);
var
  S: THTMLSelectElement;
  L: TLiveList;
  I: Int64;
  Item: TNode;
begin
  S := Sel(C);
  L := OptionsOf(S);
  I := C.Int(0);
  if C.IsNull(1) then
  begin
    RemoveOption(S, I);
    Exit;
  end;
  Item := TNode(C.Obj(1));
  if I >= 100000 then
    Exit;
  while L.Count < I do
    S.Insert(S.GetDocument.CreateElement(TQualifiedName(kOptionTag)), nil);
  if I = L.Count then
    InsertOption(C, S, Item, nil)
  else if L[I] <> Item then
    L[I].ParentNode.Replace(L[I], Item);
end;

{ The number of the first chosen option, -1 if there is none. }
function IndexOfSelected(S: TElement): LongInt;
var
  O: TElement;
begin
  Result := 0;
  O := NextOption(S, S);
  while O <> nil do
  begin
    if IsSelected(O) then
      Exit;
    Inc(Result);
    O := NextOption(O, S);
  end;
  Result := -1;
end;

procedure GetSelectedIndex(C: TCall); begin C.ReturnInt(IndexOfSelected(Sel(C))); end;

{ Chooses an option as if by a script: the attribute selected does not count for it any more. }
procedure Choose(S: THTMLSelectElement; O: TElement);
begin
  S.SelectOption(THTMLOptionElement(O), True);
  if O <> nil then
    THTMLOptionElement(O).IsDirty := True;
end;

procedure SetSelectedIndex(C: TCall);
var
  L: TLiveList;
begin
  L := OptionsOf(Sel(C));
  if (C.Int(0) >= 0) and (C.Int(0) < L.Count) then
    Choose(Sel(C), TElement(L[C.Int(0)]))
  else
    Choose(Sel(C), nil);
end;

procedure GetSelectValue(C: TCall);
var
  O: TElement;
begin
  O := SelectedOption(El(C));
  if O = nil then
    C.ReturnText('')
  else
    C.ReturnText(OptionValue(O));
end;

{ Chooses the first option with this value. If there is none, nothing is chosen. }
procedure SetSelectValue(C: TCall);
var
  O: TElement;
begin
  O := NextOption(El(C), El(C));
  while (O <> nil) and (OptionValue(O) <> C.Text(0)) do
    O := NextOption(O, El(C));
  Choose(Sel(C), O);
end;

{ --- option --- }

{ The text of an option: that of everything in it except scripts, with single spaces. }
function OptionText(O: TElement): UnicodeString;
var
  N: TNode;
begin
  Result := '';
  N := O.FirstChild;
  while N <> nil do
  begin
    if (N is TElement) and (TElement(N).LocalName = TAtomicString.Create('script')) and
      (TElement(N).IsHTMLElement or TElement(N).IsSVGElement) then
    begin
      N := NextNodeSkippingChildren(N, O);
      Continue;
    end;
    if N is TText then
      Result := Result + TText(N).Data;
    N := NextNode(N, O);
  end;
  Result := SimplifyWhiteSpace(Result);
end;

procedure GetOptionText(C: TCall); begin C.ReturnText(OptionText(El(C))); end;
{ The attribute value, or the text if there is none. }
procedure GetOptionValue(C: TCall);
begin
  if HasAttr(El(C), kValueAttr) then
    C.ReturnText(Attr(El(C), kValueAttr))
  else
    C.ReturnText(OptionText(El(C)));
end;

procedure SetOptionValue(C: TCall); begin SetText(El(C), kValueAttr, C.Text(0)); end;

procedure GetOptionLabel(C: TCall);
begin
  if HasAttr(El(C), kLabelAttr) then
    C.ReturnText(Attr(El(C), kLabelAttr))
  else
    C.ReturnText(OptionText(El(C)));
end;

procedure SetOptionLabel(C: TCall); begin SetText(El(C), kLabelAttr, C.Text(0)); end;
procedure GetSelected(C: TCall); begin C.ReturnFlag(IsSelected(El(C))); end;

{ An option becomes "dirty" if this changed something: then its attribute no longer counts. }
procedure SetSelected_(C: TCall);
var
  O: THTMLOptionElement;
  Was: Boolean;
begin
  O := THTMLOptionElement(C.This);
  Was := O.IsSelected;
  O.SetSelected(C.Flag(0));
  if (OwnerSelect(O) = nil) or (Was <> O.IsSelected) then
    O.IsDirty := True;
end;

{ Its number in the select; 0 if it is in none. }
procedure GetOptionIndex(C: TCall);
var
  S, O: TElement;
  I: LongInt;
begin
  C.ReturnInt(0);
  S := OwnerSelect(El(C));
  if S = nil then
    Exit;
  I := 0;
  O := NextOption(S, S);
  while O <> nil do
  begin
    if O = El(C) then
    begin
      C.ReturnInt(I);
      Exit;
    end;
    Inc(I);
    O := NextOption(O, S);
  end;
end;

{ new Option(text, value, defaultSelected, selected). }
procedure NewOption(C: TCall);
var
  O: THTMLOptionElement;
begin
  O := THTMLOptionElement(WindowOfRealm(C.Realm).Document.CreateElement(TQualifiedName(kOptionTag)));
  if C.Has(0) and (C.Text(0) <> '') then
    O.AppendChild(TText.Create(O.GetDocument, C.Text(0)));
  if C.Has(1) then
    SetText(O, kValueAttr, C.Text(1));
  if C.Has(2) and C.Flag(2) then
    SetBooleanAttribute(O, kSelectedAttr, True);
  if C.Has(3) then
    O.SetSelected(C.Flag(3))
  else
    O.SetSelected(False);
  C.Return(O);
end;

{ --- meter and progress --- }

function NumberAttr(E: TElement; Name: THTMLAttr; Fallback: Double): Double;
begin
  Result := ParseHTMLFloatingPointNumber(Attr(E, Name), Fallback);
end;

{ The six numbers of a meter, each brought into the bounds that the others leave: min <= low <= high <= max. }
function MeterNumber(E: TElement; Name: THTMLAttr): Double;
var
  Lowest, Highest: Double;
begin
  Lowest := NumberAttr(E, kMinAttr, 0);
  Highest := Max(NumberAttr(E, kMaxAttr, Max(1.0, Lowest)), Lowest);
  case Name of
    kMinAttr: Result := Lowest;
    kMaxAttr: Result := Highest;
    kLowAttr: Result := Min(Max(NumberAttr(E, kLowAttr, Lowest), Lowest), Highest);
    kHighAttr: Result := Min(Max(NumberAttr(E, kHighAttr, Highest), MeterNumber(E, kLowAttr)), Highest);
    kOptimumAttr: Result := Min(Max(NumberAttr(E, kOptimumAttr, (Lowest + Highest) / 2), Lowest), Highest);
  else
    Result := Min(Max(NumberAttr(E, kValueAttr, 0), Lowest), Highest);
  end;
end;

{ The members of a meter have the names of their attributes. }
function AttrOfMember(C: TCall): THTMLAttr;
const
  kNames: array[0..5] of THTMLAttr = (kMinAttr, kMaxAttr, kLowAttr, kHighAttr, kOptimumAttr, kValueAttr);
var
  A: THTMLAttr;
begin
  for A in kNames do
    if UnicodeString(TQualifiedName(A).LocalName) = UnicodeString(C.Member.Name) then
      Exit(A);
  Result := kValueAttr;
end;

procedure GetMeter(C: TCall); begin C.ReturnNumber(MeterNumber(El(C), AttrOfMember(C))); end;

{ A progress bar whose maximum is not above 0 makes no sense, so that is ignored. }
procedure SetNumberAttr(C: TCall);
begin
  if (C.Member.Code = HTMLProgressElement_max) and (C.Number(0) <= 0) then
    Exit;
  SetText(El(C), TQualifiedName(AttrOfMember(C)), NumberText(C.Number(0)));
end;

{ position is -1 for a bar that only says that something is going on. }
procedure GetProgress(C: TCall);
var
  Highest: Double;
begin
  Highest := NumberAttr(El(C), kMaxAttr, 1);
  if Highest <= 0 then
    Highest := 1;
  if C.Member.Code = HTMLProgressElement_max then
    C.ReturnNumber(Highest)
  else if C.Member.Code = HTMLProgressElement_position then
    C.ReturnNumber(ProgressPosition(El(C)))
  else
    C.ReturnNumber(Min(Max(0.0, NumberAttr(El(C), kValueAttr, 0)), Highest));
end;

{ --- autocomplete --- }

{ What kind of data a field is for, as the browser understands it, or '' if the words make no sense together. They are
  read from the end: webauthn, the name of the field, home or work and the like for things to do with contact, shipping
  or billing, and a section. The standard calls this the autofill detail tokens. }
procedure GetAutocomplete(C: TCall);
const
  kNames: array[0..42] of UnicodeString = ('name', 'honorific-prefix', 'given-name', 'additional-name', 'family-name',
    'honorific-suffix', 'nickname', 'username', 'new-password', 'current-password', 'one-time-code',
    'organization-title', 'organization', 'street-address', 'address-line1', 'address-line2', 'address-line3',
    'address-level4', 'address-level3', 'address-level2', 'address-level1', 'country', 'country-name', 'postal-code',
    'cc-name', 'cc-given-name', 'cc-additional-name', 'cc-family-name', 'cc-number', 'cc-exp', 'cc-exp-month',
    'cc-exp-year', 'cc-csc', 'cc-type', 'transaction-currency', 'transaction-amount', 'language', 'bday', 'bday-day',
    'bday-month', 'bday-year', 'sex', 'url');
  kContacts: array[0..9] of UnicodeString = ('photo', 'tel', 'tel-country-code', 'tel-national', 'tel-area-code',
    'tel-local', 'tel-local-prefix', 'tel-local-suffix', 'tel-extension', 'email');
var
  T: TNameArray;
  N: LongInt;
  Field, S: UnicodeString;
  IsContact, IsName, IsHidden: Boolean;
begin
  C.ReturnText('');
  T := SplitTokens(LowerCase(Attr(El(C), kAutocompleteAttr)));
  if T = nil then
    Exit;
  N := High(T);
  Field := T[N];
  S := Field;
  if S = 'webauthn' then
  begin
    if N = 0 then
      Exit;
    Dec(N);
    Field := T[N];
  end;
  IsHidden := (El(C).HTMLTag = kInputTag) and (GetInputType(El(C)) = kHidden);
  if (Field = 'on') or (Field = 'off') then
  begin
    if (N = 0) and (S <> 'webauthn') and not IsHidden then
      C.ReturnText(Field);
    Exit;
  end;
  IsName := False;
  IsContact := False;
  for S in kNames do
    IsName := IsName or (S = Field);
  for S in kContacts do
    IsContact := IsContact or (S = Field) and (S <> 'photo');
  IsName := IsName or (Field = 'photo') or (Field = 'impp');
  IsContact := IsContact or (Field = 'impp');
  if not IsName and not IsContact then
    Exit;
  Dec(N);
  if (N >= 0) and IsContact and ((T[N] = 'home') or (T[N] = 'work') or (T[N] = 'mobile') or (T[N] = 'fax') or
    (T[N] = 'pager')) then
    Dec(N);
  if (N >= 0) and ((T[N] = 'shipping') or (T[N] = 'billing')) then
    Dec(N);
  if (N >= 0) and (Copy(T[N], 1, 8) = 'section-') then
    Dec(N);
  { Something is left over in front, so nothing of it counts. }
  if N >= 0 then
    Exit;
  Field := T[0];
  for N := 1 to High(T) do
    Field := Field + ' ' + T[N];
  C.ReturnText(Field);
end;

procedure SetAutocomplete(C: TCall); begin SetText(El(C), kAutocompleteAttr, C.Text(0)); end;

{ --- ElementInternals --- }

{ Only a custom element with a tag name of its own can have internals, and only once, so that nobody outside of its
  class gets hold of them. Even the constructor of the class may call it. }
procedure AttachInternals(C: TCall);
var
  E: TElement;
  D: TCustomElementDefinition;
begin
  E := El(C);
  D := nil;
  if E.IsValue.IsEmpty then
  begin
    if RegistryOfNode(E) <> nil then
      D := RegistryOfNode(E).FindFor(E.LocalName, E.LocalName);
    if E.CustomDefinition <> nil then
      D := TCustomElementDefinition(E.CustomDefinition);
  end;
  if not E.IsValue.IsEmpty then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'Unable to attach ElementInternals to a customized built-in element.')
  else if D = nil then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'Unable to attach ElementInternals to non-custom elements.')
  else if D.DisablesInternals then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'ElementInternals is disabled by disabledFeature static field.')
  else if E.Parts['has internals'] <> nil then
    C.Throw(TDOMExceptionCode.kNotSupportedError, 'ElementInternals for the specified element was already attached.')
  else if not (E.CustomState in [kPrecustomized, kCustomElement]) then
    C.Throw(TDOMExceptionCode.kNotSupportedError,
      'The attachInternals() function cannot be called prior to the execution of the custom ' +
      'element constructor.')
  else
  begin
    E.Parts['has internals'] := E;
    C.Return(InternalsOf(E, True));
  end;
end;

{ Also a closed shadow tree, as this is for the element itself. }
procedure GetInternalsRoot(C: TCall);
begin
  C.Return(TElementInternals(C.This).Element.AuthorShadowRoot);
end;

{ What this element sends with its form: a text, a file, or a FormData with several values, which is copied. null sends
  nothing. }
procedure SetFormValue(C: TCall);
var
  I: TElementInternals;
  E: TFormEntry;
begin
  if ElementOf(C) = nil then
    Exit;
  I := TElementInternals(C.This);
  I.Value := nil;
  I.HasValue := True;
  if C.IsNull(0) then
    Exit;
  I.Value := TFormData.Create;
  I.ValueIsText := True;
  if C.Args[0].Kind <> TIdlKind.kInterface then
    I.Value.Append('', C.Text(0))
  else if C.Obj(0) is TFormData then
  begin
    I.ValueIsText := False;
    for E in TFormData(C.Obj(0)).Entries do
    begin
      I.Value.Append(E.Name, E.Value);
      I.Value.Entries[High(I.Value.Entries)].File_ := E.File_;
    end;
  end
  else if C.Obj(0) is TFile then
    I.Value.AppendFile('', TFile(C.Obj(0)))
  else
    I.Value.AppendFile('', TFile.Create(TBlob(C.Obj(0)).Data, 'blob', TBlob(C.Obj(0)).MimeType, CurrentTimeMs));
end;

{ Says what is wrong with the value, and in which words. The third argument is the part of the element that the message
  points to; it only needs to be within the element here. }
procedure SetValidity(C: TCall);
var
  I: TElementInternals;
  F: TValidityFlag;
  Flags: TValidityFlags;
  Message: UnicodeString;
begin
  if ElementOf(C) = nil then
    Exit;
  I := TElementInternals(C.This);
  Flags := [];
  for F := Low(TValidityFlag) to High(TValidityFlag) do
    if C.Args[0].FieldFlag(PAnsiChar(RawByteString(kFlagNames[F]))) then
      Include(Flags, F);
  Message := '';
  if C.Has(1) then
    Message := C.Text(1);
  if (Flags <> []) and (Message = '') then
  begin
    C.ThrowType('The second argument should not be empty if one or more flags in the first argument are true.');
    Exit;
  end;
  if C.Has(2) and not C.IsNull(2) and (not I.Element.ShadowIncludes(TNode(C.Obj(2))) or
    (C.Obj(2) = I.Element)) then
  begin
    C.Throw(TDOMExceptionCode.kNotFoundError,
      'The Element argument should be a shadow-including descendant of the target element.');
    Exit;
  end;
  I.Flags := Flags;
  I.Message := Message;
  if Flags = [] then
    I.Message := '';
end;

{ Made when it is asked for. }
procedure GetStates(C: TCall);
begin
  if TElementInternals(C.This).States = nil then
    TElementInternals(C.This).States := TCustomStateSet.Create;
  C.Return(TElementInternals(C.This).States);
end;

{ Counting up DOMVersion makes the page look at its styles again. }
procedure StateAdd(C: TCall);
var
  S: TCustomStateSet;
begin
  S := TCustomStateSet(C.This);
  if not S.Has(C.Text(0)) then
    Insert(C.Text(0), S.Names, Length(S.Names));
  NoteSharedChange;
  C.ReturnValue(C.ThisValue);
end;

procedure StateDelete(C: TCall);
var
  S: TCustomStateSet;
  I: LongInt;
begin
  S := TCustomStateSet(C.This);
  C.ReturnFlag(False);
  for I := High(S.Names) downto 0 do
    if S.Names[I] = C.Text(0) then
    begin
      Delete(S.Names, I, 1);
      NoteSharedChange;
      C.ReturnFlag(True);
    end;
end;


procedure StateClear(C: TCall);
begin
  TCustomStateSet(C.This).Names := nil;
  NoteSharedChange;
end;

procedure StateHas(C: TCall); begin C.ReturnFlag(TCustomStateSet(C.This).Has(C.Text(0))); end;

{ The set gives each name as key and as value, as Set does. }
function StatePair(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
begin
  Result := Index < Length(TCustomStateSet(Obj).Names);
  if not Result then
    Exit;
  Key := NewText(TCustomStateSet(Obj).Names[Index]);
  Value := Key;
end;

procedure StateSize(C: TCall); begin C.ReturnInt(Length(TCustomStateSet(C.This).Names)); end;

{ --- attributes that say how it is seen as a whole --- }

{ Does a text fit the attribute pattern? It is a regular expression with the flag v, which has to match all of the text.
  A pattern that is no valid one is ignored. The first line of Try_ checks the pattern alone, or else 'a)(b' would
  become valid by the brackets around it. }
function PatternFits(const Pattern, Text: UnicodeString): Boolean;
var
  Fits: Boolean;

  procedure Try_;
  var
    R: TTagged;
  begin
    R := Construct(Native(TNativeSlot.sRegExpFunction), [NewText(Pattern), NewText('v')]);
    R := Construct(Native(TNativeSlot.sRegExpFunction), [NewText('^(?:' + Pattern + ')$'), NewText('v')]);
    Fits := Call(GetProperty(R, InternalizeAscii('exec')), R, NewText(Text)) <> NullValue;
  end;

begin
  Fits := True;
  if FocusedWindow <> nil then
    if not RunInRealm(FocusedWindow.Realm, Try_) then
      Fits := True;
  Result := Fits;
end;

{ The focus leaves a control. If somebody has typed there, the page is now told with the event change. }
procedure Leave(Element: TElement; Kind: TFocusKind);
begin
  if HasDateFields(Element) then THTMLInputElement(Element).NoteChange;
  if (Element is TTextControl) and TTextControl(Element).IsTyped and
    (TTextControl(Element).ValueBefore <> TTextControl(Element).Value) then
  begin
    TTextControl(Element).ValueBefore := TTextControl(Element).Value;
    Element.Fire('change', True);
  end;
end;

{ The focus comes. Remembers the text to compare with, and marks all of it when somebody came with the tab key. }
procedure Arrive(Element: TElement; Kind: TFocusKind);
begin
  { The first field of a date, or the last one if somebody goes backwards. The mouse has chosen one itself. }
  if HasDateFields(Element) then
    case Kind of
      TFocusKind.kBackward: GoToField(THTMLInputElement(Element), MaxInt);
      TFocusKind.kForward: GoToField(THTMLInputElement(Element), 0);
    else
      GoToField(THTMLInputElement(Element), DateEditOf(Element).Current);
    end;
  if Element is TTextControl then
  begin
    TTextControl(Element).ValueBefore := TTextControl(Element).Value;
    if (Element.HTMLTag = kInputTag) and (Kind in [TFocusKind.kForward, TFocusKind.kBackward]) then
      TTextControl(Element).Select(0, MaxInt);
  end;
end;

{ The classes of the elements, the hooks of units that stand below this one, and then all members. }
procedure RegisterFormControls;
var
  S: PSpecialHandlers;
begin
  AttributesOfInternals := AttributesOf;
  HTMLElementClasses[kButtonTag] := THTMLButtonElement;
  HTMLElementClasses[kLabelTag] := THTMLLabelElement;
  HTMLElementClasses[kOutputTag] := THTMLOutputElement;
  ResetForm := ResetControls;
  CheckControls := CheckAndShow;
  AddCustomEntries := AddCustom;
  ValidityOfCustom := CustomValidity;
  IsCustomControl := IsFormCustom;
  MatchesPattern := PatternFits;
  FocusLeaves := Leave;
  FocusArrives := Arrive;

  Getter(ValidityState_valueMissing, GetFlag);
  Getter(ValidityState_typeMismatch, GetFlag);
  Getter(ValidityState_patternMismatch, GetFlag);
  Getter(ValidityState_tooLong, GetFlag);
  Getter(ValidityState_tooShort, GetFlag);
  Getter(ValidityState_rangeUnderflow, GetFlag);
  Getter(ValidityState_rangeOverflow, GetFlag);
  Getter(ValidityState_stepMismatch, GetFlag);
  Getter(ValidityState_badInput, GetFlag);
  Getter(ValidityState_customError, GetFlag);
  Getter(ValidityState_valid, GetFlag);
  Getter(HTMLButtonElement_form, GetForm);
  Getter(HTMLButtonElement_willValidate, GetWillValidate);
  Getter(HTMLButtonElement_validity, GetValidity);
  Getter(HTMLButtonElement_validationMessage, GetValidationMessage);
  Getter(HTMLButtonElement_labels, GetLabels);
  Method(HTMLButtonElement_checkValidity, CheckValidity);
  Method(HTMLButtonElement_reportValidity, ReportValidity);
  Method(HTMLButtonElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLFieldSetElement_form, GetForm);
  Getter(HTMLFieldSetElement_willValidate, GetWillValidate);
  Getter(HTMLFieldSetElement_validity, GetValidity);
  Getter(HTMLFieldSetElement_validationMessage, GetValidationMessage);
  Method(HTMLFieldSetElement_checkValidity, CheckValidity);
  Method(HTMLFieldSetElement_reportValidity, ReportValidity);
  Method(HTMLFieldSetElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLInputElement_form, GetForm);
  Getter(HTMLInputElement_willValidate, GetWillValidate);
  Getter(HTMLInputElement_validity, GetValidity);
  Getter(HTMLInputElement_validationMessage, GetValidationMessage);
  Getter(HTMLInputElement_labels, GetLabels);
  Method(HTMLInputElement_checkValidity, CheckValidity);
  Method(HTMLInputElement_reportValidity, ReportValidity);
  Method(HTMLInputElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLObjectElement_form, GetForm);
  Getter(HTMLObjectElement_willValidate, GetWillValidate);
  Getter(HTMLObjectElement_validity, GetValidity);
  Getter(HTMLObjectElement_validationMessage, GetValidationMessage);
  Method(HTMLObjectElement_checkValidity, CheckValidity);
  Method(HTMLObjectElement_reportValidity, ReportValidity);
  Method(HTMLObjectElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLOutputElement_form, GetForm);
  Getter(HTMLOutputElement_willValidate, GetWillValidate);
  Getter(HTMLOutputElement_validity, GetValidity);
  Getter(HTMLOutputElement_validationMessage, GetValidationMessage);
  Getter(HTMLOutputElement_labels, GetLabels);
  Method(HTMLOutputElement_checkValidity, CheckValidity);
  Method(HTMLOutputElement_reportValidity, ReportValidity);
  Method(HTMLOutputElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLSelectElement_form, GetForm);
  Getter(HTMLSelectElement_willValidate, GetWillValidate);
  Getter(HTMLSelectElement_validity, GetValidity);
  Getter(HTMLSelectElement_validationMessage, GetValidationMessage);
  Getter(HTMLSelectElement_labels, GetLabels);
  Method(HTMLSelectElement_checkValidity, CheckValidity);
  Method(HTMLSelectElement_reportValidity, ReportValidity);
  Method(HTMLSelectElement_setCustomValidity, SetCustomValidity);
  Getter(HTMLTextAreaElement_form, GetForm);
  Getter(HTMLTextAreaElement_willValidate, GetWillValidate);
  Getter(HTMLTextAreaElement_validity, GetValidity);
  Getter(HTMLTextAreaElement_validationMessage, GetValidationMessage);
  Getter(HTMLTextAreaElement_labels, GetLabels);
  Method(HTMLTextAreaElement_checkValidity, CheckValidity);
  Method(HTMLTextAreaElement_reportValidity, ReportValidity);
  Method(HTMLTextAreaElement_setCustomValidity, SetCustomValidity);
  Getter(ElementInternals_form, GetForm);
  Getter(ElementInternals_willValidate, GetWillValidate);
  Getter(ElementInternals_validity, GetValidity);
  Getter(ElementInternals_validationMessage, GetValidationMessage);
  Getter(ElementInternals_labels, GetLabels);
  Method(ElementInternals_checkValidity, CheckValidity);
  Method(ElementInternals_reportValidity, ReportValidity);
  Getter(HTMLLabelElement_form, GetForm);
  Getter(HTMLLabelElement_control, GetControl);
  Getter(HTMLLegendElement_form, GetForm);
  Getter(HTMLOptionElement_form, GetForm);
  Getter(HTMLMeterElement_labels, GetLabels);
  Getter(HTMLProgressElement_labels, GetLabels);

  Getter(HTMLFieldSetElement_elements, GetElements);
  Getter(HTMLFieldSetElement_type, GetType);
  Getter(HTMLFormElement_elements, GetElements);
  Getter(HTMLFormElement_length, GetFormLength);
  Attribute(HTMLFormElement_action, GetAction, SetAction);
  Attribute(HTMLFormElement_enctype, GetEnctype, SetEnctype);
  Attribute(HTMLFormElement_encoding, GetEnctype, SetEnctype);
  Attribute(HTMLFormElement_method, GetMethod, SetMethod);
  Getter(HTMLFormElement_relList, GetRelList);
  Method(HTMLFormElement_submit, DoSubmit);
  Method(HTMLFormElement_requestSubmit, RequestSubmit);
  Method(HTMLFormElement_reset, DoReset);
  Method(HTMLFormElement_checkValidity, CheckValidity);
  Method(HTMLFormElement_reportValidity, ReportValidity);
  S := SpecialHandlers(iHTMLFormElement);
  S.Length := FormLength;
  S.Item := GetFormItem;
  S.Named := FormNamed;
  S.Names := FormNames;
  Method(HTMLFormControlsCollection_namedItem, ControlByName);
  S := SpecialHandlers(iHTMLFormControlsCollection);
  S.Named := ControlNamed;
  S.Names := ControlNames;
  Attribute(RadioNodeList_value, GetRadioValue, SetRadioValue);

  Attribute(HTMLInputElement_type, GetType, SetType);
  Attribute(HTMLInputElement_autocomplete, GetAutocomplete, SetAutocomplete);
  Attribute(HTMLTextAreaElement_autocomplete, GetAutocomplete, SetAutocomplete);
  Attribute(HTMLSelectElement_autocomplete, GetAutocomplete, SetAutocomplete);
  Attribute(HTMLInputElement_value, GetValue, SetValue_);
  Attribute(HTMLInputElement_checked, GetChecked, SetChecked_);
  Attribute(HTMLInputElement_indeterminate, GetIndeterminate, SetIndeterminate);
  Attribute(HTMLInputElement_files, GetFiles, SetFiles);
  Attribute(HTMLInputElement_formAction, GetAction, SetAction);
  Attribute(HTMLInputElement_formEnctype, GetEnctype, SetEnctype);
  Attribute(HTMLInputElement_formMethod, GetMethod, SetMethod);
  Getter(HTMLInputElement_list, GetList);
  Attribute(HTMLInputElement_maxLength, GetLimit, SetLimit);
  Attribute(HTMLInputElement_minLength, GetLimit, SetLimit);
  Attribute(HTMLInputElement_size, GetCount, SetCount);
  Attribute(HTMLInputElement_valueAsNumber, GetNumber, SetNumber);
  Attribute(HTMLInputElement_valueAsDate, GetDate, SetDate);
  Method(HTMLInputElement_stepUp, StepBy);
  Method(HTMLInputElement_stepDown, StepBy);
  Method(HTMLInputElement_showPicker, ShowPicker);
  Method(HTMLSelectElement_showPicker, ShowPicker);
  Attribute(HTMLInputElement_selectionStart, GetStart, SetStart);
  Attribute(HTMLInputElement_selectionEnd, GetEnd, SetEnd);
  Attribute(HTMLInputElement_selectionDirection, GetDirection, SetDirection);
  Method(HTMLInputElement_setSelectionRange, SetRange);
  Method(HTMLInputElement_setRangeText, SetRangeText);
  Method(HTMLInputElement_select, SelectAll);

  Getter(HTMLTextAreaElement_type, GetType);
  Attribute(HTMLTextAreaElement_value, GetValue, SetValue_);
  Attribute(HTMLTextAreaElement_defaultValue, GetDefaultText, SetDefaultText);
  Getter(HTMLTextAreaElement_textLength, GetTextLength);
  Attribute(HTMLTextAreaElement_maxLength, GetLimit, SetLimit);
  Attribute(HTMLTextAreaElement_minLength, GetLimit, SetLimit);
  Attribute(HTMLTextAreaElement_rows, GetCount, SetCount);
  Attribute(HTMLTextAreaElement_cols, GetCount, SetCount);
  Attribute(HTMLTextAreaElement_selectionStart, GetStart, SetStart);
  Attribute(HTMLTextAreaElement_selectionEnd, GetEnd, SetEnd);
  Attribute(HTMLTextAreaElement_selectionDirection, GetDirection, SetDirection);
  Method(HTMLTextAreaElement_setSelectionRange, SetRange);
  Method(HTMLTextAreaElement_setRangeText, SetRangeText);
  Method(HTMLTextAreaElement_select, SelectAll);

  Attribute(HTMLButtonElement_type, GetType, SetType);
  Attribute(HTMLButtonElement_formAction, GetAction, SetAction);
  Attribute(HTMLButtonElement_formEnctype, GetEnctype, SetEnctype);
  Attribute(HTMLButtonElement_formMethod, GetMethod, SetMethod);

  Getter(HTMLOutputElement_type, GetType);
  Attribute(HTMLOutputElement_htmlFor, GetHtmlFor, SetHtmlFor);
  Attribute(HTMLOutputElement_value, GetOutput, SetOutput);
  Attribute(HTMLOutputElement_defaultValue, GetOutputDefault, SetOutputDefault);

  Getter(HTMLSelectElement_type, GetType);
  Getter(HTMLSelectElement_options, GetOptions);
  Getter(HTMLSelectElement_selectedOptions, GetSelectedOptions);
  Attribute(HTMLSelectElement_length, GetOptionCount, SetOptionCount);
  Method(HTMLSelectElement_item, GetOption);
  Method(HTMLSelectElement_namedItem, GetOptionNamed);
  Method(HTMLSelectElement_add, AddOption);
  Method(HTMLSelectElement_remove, DoRemoveOption);
  Attribute(HTMLSelectElement_selectedIndex, GetSelectedIndex, SetSelectedIndex);
  Attribute(HTMLSelectElement_value, GetSelectValue, SetSelectValue);
  S := SpecialHandlers(iHTMLSelectElement);
  S.Length := SelectLength;
  S.Item := GetOption;
  S.SetItem := SetOption;
  Attribute(HTMLOptionsCollection_length, GetOptionCount, SetOptionCount);
  Attribute(HTMLOptionsCollection_selectedIndex, GetSelectedIndex, SetSelectedIndex);
  Method(HTMLOptionsCollection_add, AddOption);
  Method(HTMLOptionsCollection_remove, DoRemoveOption);
  SpecialHandlers(iHTMLOptionsCollection).SetItem := SetOption;
  Getter(HTMLDataListElement_options, GetOptions);

  Method(HTMLOptionElement_factory, NewOption);
  Attribute(HTMLOptionElement_text, GetOptionText, SetDefaultText);
  Attribute(HTMLOptionElement_value, GetOptionValue, SetOptionValue);
  Attribute(HTMLOptionElement_label, GetOptionLabel, SetOptionLabel);
  Attribute(HTMLOptionElement_selected, GetSelected, SetSelected_);
  Getter(HTMLOptionElement_index, GetOptionIndex);

  Attribute(HTMLMeterElement_value, GetMeter, SetNumberAttr);
  Attribute(HTMLMeterElement_min, GetMeter, SetNumberAttr);
  Attribute(HTMLMeterElement_max, GetMeter, SetNumberAttr);
  Attribute(HTMLMeterElement_low, GetMeter, SetNumberAttr);
  Attribute(HTMLMeterElement_high, GetMeter, SetNumberAttr);
  Attribute(HTMLMeterElement_optimum, GetMeter, SetNumberAttr);
  Attribute(HTMLProgressElement_value, GetProgress, SetNumberAttr);
  Attribute(HTMLProgressElement_max, GetProgress, SetNumberAttr);
  Getter(HTMLProgressElement_position, GetProgress);

  Method(HTMLElement_click, DoClick);
  Method(HTMLElement_attachInternals, AttachInternals);
  Getter(ElementInternals_shadowRoot, GetInternalsRoot);
  Getter(ElementInternals_states, GetStates);
  Method(ElementInternals_setFormValue, SetFormValue);
  Method(ElementInternals_setValidity, SetValidity);
  Method(CustomStateSet_add, StateAdd);
  Method(CustomStateSet_delete, StateDelete);
  Method(CustomStateSet_clear, StateClear);
  Method(CustomStateSet_has, StateHas);
  Getter(CustomStateSet_size, StateSize);
  SpecialHandlers(iCustomStateSet).Pair := StatePair;
end;

end.
