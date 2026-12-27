{ blink.keyboard_event_manager - what the keys do in a page: they go to the element that has the focus, move the focus
  on, write into text fields, press buttons, choose and scroll. After Chromium 150's core/input/
  keyboard_event_manager.*,
  FocusController::AdvanceFocus of core/page/, the ways of core/html/forms/ *_input_type*.cc, html_button_element.cc and
  html_form_element.cc (SubmitImplicitly), and core/events/keyboard_event.*. Copyright (C) 1999 Lars Knoll, 1999 Antti
  Koivisto, 2004-2011 Apple Inc., 2010 Google Inc., the Chromium Authors and others. Pascal version copyright (c) 2026
  telperion2025. BSD and LGPL 2 or later licences, see licences/chromium.txt and licences/lgpl-2.txt.
  What is different here:
  - Text goes into a field at once, without commands that could be undone. Fields for dates are written like others.
  - There are no input methods and no access keys. }
unit blink.keyboard_event_manager;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom, blink.local_frame, blink.event_handler;

type
  TKeyInput = record
    { as events have it: a, A, Enter }
    Key: UnicodeString;
    { where it is: KeyA, NumpadEnter }
    Code: UnicodeString;
    { the number of old. 0: it follows from Key and Code }
    KeyCode: LongInt;
    { 0 anywhere, 1 left, 2 right, 3 with the numbers }
    Location: LongInt;
    Modifiers: TModifiers;
    IsRepeat: Boolean;
  end;

var
  { something else than a text field: a part of the page that somebody may write in. InputType is as in InputEvent.
    False if there is nothing to write in }
  EditsPage: function(Target: TNode; const InputType, Data: UnicodeString): Boolean;
  { the arrows move the end of the selection }
  MovesCaret: function(Target: TNode; const Key: UnicodeString; Modifiers: TModifiers): Boolean;

procedure KeyGoesDown(Page: TFrame; const Input: TKeyInput);
procedure KeyGoesUp(Page: TFrame; const Input: TKeyInput);
{ writes into a field in place of what is selected there, as somebody does with InputType: insertText,
  deleteContentBackward and so on. False if a script does not want it }
function EditField(Field: TElement; const InputType, Data: UnicodeString): Boolean;
{ somebody may write in that field now }
function IsWritable(Field: TElement): Boolean;
{ to the next element that the tabulator stops at, also in other frames }
procedure AdvanceFocus(Page: TFrame; IsForward: Boolean);

implementation

uses
  SysUtils, Math, blink.atomic_string, blink.event, blink.focus_controller, blink.form_controls, blink.form_data,
  blink.form_state, blink.html_dialogs, blink.html_elements, blink.idl, blink.page_layout, blink.qualified_name,
  blink.string_functions, blink.v8_binding;

const
  { of an arrow, as the settings of the system have it }
  kScrollStep = 40;

var
  { which button a key holds down }
  PressedCode: UnicodeString;

function KeyCodeOf(const Input: TKeyInput): LongInt;
type
  TNamed = record
    Name: UnicodeString;
    Code: LongInt;
  end;
const
  kNamed: array[0..43] of TNamed = ((Name: 'Backspace'; Code: 8), (Name: 'Tab'; Code: 9), (Name: 'Enter'; Code: 13),
    (Name: 'Shift'; Code: 16), (Name: 'Control'; Code: 17), (Name: 'Alt'; Code: 18), (Name: 'Pause'; Code: 19),
    (Name: 'CapsLock'; Code: 20), (Name: 'Escape'; Code: 27), (Name: ' '; Code: 32), (Name: 'PageUp'; Code: 33),
    (Name: 'PageDown'; Code: 34), (Name: 'End'; Code: 35), (Name: 'Home'; Code: 36), (Name: 'ArrowLeft'; Code: 37),
    (Name: 'ArrowUp'; Code: 38), (Name: 'ArrowRight'; Code: 39), (Name: 'ArrowDown'; Code: 40),
    (Name: 'Insert'; Code: 45), (Name: 'Delete'; Code: 46), (Name: 'Meta'; Code: 91), (Name: ';'; Code: 186),
    (Name: ':'; Code: 186), (Name: '='; Code: 187), (Name: '+'; Code: 187), (Name: ','; Code: 188),
    (Name: '<'; Code: 188), (Name: '-'; Code: 189), (Name: '_'; Code: 189), (Name: '.'; Code: 190),
    (Name: '>'; Code: 190), (Name: '/'; Code: 191), (Name: '?'; Code: 191), (Name: '`'; Code: 192),
    (Name: '~'; Code: 192), (Name: '['; Code: 219), (Name: '{'; Code: 219), (Name: '\'; Code: 220),
    (Name: '|'; Code: 220), (Name: ']'; Code: 221), (Name: '}'; Code: 221), (Name: ''''; Code: 222),
    (Name: '"'; Code: 222), (Name: 'ContextMenu'; Code: 93));
var
  I: LongInt;
begin
  if Input.KeyCode <> 0 then
    Exit(Input.KeyCode);
  if (Copy(Input.Code, 1, 5) = 'Digit') and (Length(Input.Code) = 6) then
    Exit(Ord(Input.Code[6]));
  if Length(Input.Key) = 1 then
    case Input.Key[1] of
      'a'..'z': Exit(Ord(Input.Key[1]) - 32);
      'A'..'Z', '0'..'9': Exit(Ord(Input.Key[1]));
    end;
  if (Length(Input.Key) in [2, 3]) and (Input.Key[1] = 'F') then
    Exit(111 + StrToIntDef(string(Copy(Input.Key, 2, 2)), 0));
  for I := 0 to High(kNamed) do
    if kNamed[I].Name = Input.Key then
      Exit(kNamed[I].Code);
  Result := 0;
end;

function SendKey(const EventType: UnicodeString; Target: TNode; const Input: TKeyInput): Boolean;
var
  E: TEvent;
  Code, CharCode: LongInt;
  P: PIdlValue;
begin
  E := TEvent.CreateOf(iKeyboardEvent, EventType, True, True, True);
  E.IsTrusted := True;
  E.Fields.PutObj('view', WindowOf(Target));
  E.Fields.PutText('key', Input.Key);
  E.Fields.PutText('code', Input.Code);
  E.Fields.PutNumber('location', Input.Location);
  PutModifiers(E, Input.Modifiers);
  P := E.Fields.Place('repeat');
  P.Kind := TIdlKind.kBoolean;
  P.IsThere := True;
  P.Int := Ord(Input.IsRepeat);
  Code := KeyCodeOf(Input);
  CharCode := 0;
  if EventType = 'keypress' then
  begin
    CharCode := 13;
    if Input.Key <> 'Enter' then
      CharCode := Ord(Input.Key[1]);
    Code := CharCode;
  end;
  E.Fields.PutNumber('keyCode', Code);
  E.Fields.PutNumber('charCode', CharCode);
  Result := Target.DispatchEvent(E);
end;

{ --- fields --- }

function IsWritable(Field: TElement): Boolean;
begin
  Result := (Field is TTextControl) and ((Field.HTMLTag = kTextareaTag) or IsTextField(Field)) and
    not IsActuallyDisabled(Field) and not Field.HasAttribute(TQualifiedName(kReadonlyAttr));
end;

function SendInput(const EventType: UnicodeString; Target: TElement; const InputType, Data: UnicodeString;
  HasData: Boolean): Boolean;
var
  E: TEvent;
begin
  E := TEvent.CreateOf(iInputEvent, EventType, True, EventType = 'beforeinput', True);
  E.IsTrusted := True;
  E.Fields.PutObj('view', WindowOf(Target));
  E.Fields.PutText('inputType', InputType);
  if HasData then
    E.Fields.PutText('data', Data);
  Result := Target.DispatchEvent(E);
end;

function EditField(Field: TElement; const InputType, Data: UnicodeString): Boolean;
var
  Control: TTextControl;
  Text, Added: UnicodeString;
  Start, Stop, Most: LongInt;
  IsInsertion, HasData: Boolean;
  E: TEvent;
begin
  Result := False;
  Control := TTextControl(Field);
  Added := Data;
  IsInsertion := Copy(InputType, 1, 6) = 'insert';
  HasData := IsInsertion and (InputType <> 'insertLineBreak');
  if not SendInput('beforeinput', Field, InputType, Added, HasData) then
    Exit;
  if HasData then
  begin
    E := TEvent.CreateOf(iTextEvent, 'textInput', True, True, True);
    E.IsTrusted := True;
    E.Fields.PutText('data', Added);
    if not Field.DispatchEvent(E) then
      Exit;
  end;
  if not IsWritable(Field) then
    Exit;
  Text := Control.Value;
  Start := Control.SelectionStart;
  Stop := Control.SelectionEnd;
  if not Control.HasSelection then
  begin
    Start := Length(Text);
    Stop := Start;
  end;
  if (Start = Stop) and not IsInsertion then
    if (InputType = 'deleteContentBackward') and (Start > 0) then
    begin
      Dec(Start);
      if (Start > 0) and (Ord(Text[Start + 1]) and $FC00 = $DC00) then
        Dec(Start);
    end
    else if (InputType = 'deleteContentForward') and (Stop < Length(Text)) then
      Inc(Stop)
    else
      Exit(True);
  if IsInsertion then
  begin
    Most := ParseCount(Field.GetAttribute(TQualifiedName(kMaxlengthAttr)).Text, -1);
    if Most >= 0 then
      Added := Copy(Added, 1, Max(0, Most - (Length(Text) - (Stop - Start))));
    if (Added = '') and (Data <> '') then
      Exit(True);
  end
  else
    Added := '';
  Text := Copy(Text, 1, Start) + Added + Copy(Text, Stop + 1, MaxInt);
  if Field is THTMLInputElement then
    THTMLInputElement(Field).SetTyped(Text)
  else
    Control.SetValue(Text);
  Control.IsTyped := True;
  Control.Select(Start + Length(Added), Start + Length(Added));
  SendInput('input', Field, InputType, Data, HasData);
  Result := True;
end;

procedure MoveInField(Control: TTextControl; const Key: UnicodeString; Modifiers: TModifiers);
var
  Start, Stop, Fixed, Moving, Size: LongInt;
  Text: UnicodeString;
begin
  Text := Control.Value;
  Size := Length(Text);
  Start := Control.SelectionStart;
  Stop := Control.SelectionEnd;
  Fixed := Start;
  Moving := Stop;
  if Control.Direction = kBackwardDirection then
  begin
    Fixed := Stop;
    Moving := Start;
  end;
  if (Start <> Stop) and not (TModifier.kShift in Modifiers) and ((Key = 'ArrowLeft') or (Key = 'ArrowRight')) then
  begin
    if Key = 'ArrowLeft' then
      Moving := Start
    else
      Moving := Stop;
  end
  else if Key = 'ArrowLeft' then
  begin
    Dec(Moving);
    if TModifier.kControl in Modifiers then
    begin
      while (Moving > 0) and (Text[Moving + 1] <= ' ') do
        Dec(Moving);
      while (Moving > 0) and (Text[Moving] > ' ') do
        Dec(Moving);
    end;
  end
  else if Key = 'ArrowRight' then
  begin
    Inc(Moving);
    if TModifier.kControl in Modifiers then
    begin
      while (Moving < Size) and (Text[Moving + 1] <= ' ') do
        Inc(Moving);
      while (Moving < Size) and (Text[Moving + 1] > ' ') do
        Inc(Moving);
    end;
  end
  else if (Key = 'Home') or (Key = 'ArrowUp') then
  begin
    if (Control.HTMLTag <> kTextareaTag) or (TModifier.kControl in Modifiers) then
      Moving := 0
    else
    begin
      while (Moving > 0) and (Text[Moving] <> #10) do
        Dec(Moving);
      if (Key = 'ArrowUp') and (Moving > 0) then
        Dec(Moving);
    end;
  end
  else if (Control.HTMLTag <> kTextareaTag) or (TModifier.kControl in Modifiers) then
    Moving := Size
  else
  begin
    while (Moving < Size) and (Text[Moving + 1] <> #10) do
      Inc(Moving);
    if (Key = 'ArrowDown') and (Moving < Size) then
      Inc(Moving);
  end;
  Moving := EnsureRange(Moving, 0, Size);
  if not (TModifier.kShift in Modifiers) then
    Control.Select(Moving, Moving)
  else if Moving < Fixed then
    Control.Select(Moving, Fixed, kBackwardDirection)
  else
    Control.Select(Fixed, Moving, kForwardDirection);
end;

{ Enter in a field sends the form that it is in, if that is clear }
procedure SubmitImplicitly(Field: TElement);
var
  Form, First: TElement;
  Node: TNode;
  Fields: LongInt;
begin
  if (Field is TTextControl) and TTextControl(Field).IsTyped and
    (TTextControl(Field).ValueBefore <> TTextControl(Field).Value) then
  begin
    TTextControl(Field).ValueBefore := TTextControl(Field).Value;
    Field.Fire('change', True);
  end;
  Form := FormOwner(Field);
  if (Form = nil) or not Form.IsConnected then
    Exit;
  First := nil;
  Fields := 0;
  for Node in ControlsOf(Form) do
  begin
    if (First = nil) and IsSubmitButton(TElement(Node)) then
      First := TElement(Node);
    if (TElement(Node).HTMLTag = kInputTag) and IsTextField(TElement(Node)) then
      Inc(Fields);
  end;
  if First <> nil then
  begin
    if not IsActuallyDisabled(First) then
      Click(First, True);
  end
  else if Fields <= 1 then
    Submit(Form, nil, True);
end;

{ a slider or a number goes up or down }
procedure Step(Input: THTMLInputElement; Direction: Double);
var
  Range: TStepRange;
  Value, New_, By: Double;
  Text: UnicodeString;
begin
  if IsActuallyDisabled(Input) or Input.HasAttribute(TQualifiedName(kReadonlyAttr)) then
    Exit;
  Range := StepRangeOf(Input, True);
  if not NumberOfValue(Input.Kind, Input.Value, Value) then
    Value := 0;
  By := Range.Step;
  New_ := Value + Direction * By;
  if Range.HasMinimum and (New_ < Range.Minimum) then
    New_ := Range.Minimum;
  if Range.HasMaximum and (New_ > Range.Maximum) then
    New_ := Range.Maximum;
  Text := TextOfNumber(Input.Kind, New_);
  if Text = Input.Value then
    Exit;
  Input.SetValue(Text);
  FireInputAndChange(Input);
end;

procedure MoveInRadioGroup(Input: THTMLInputElement; IsForward: Boolean);
var
  List: array of TElement;
  E: TElement;
  I, Own: LongInt;
  Name: UnicodeString;
begin
  Name := Input.GetAttribute(TQualifiedName(kNameAttr)).Text;
  if Name = '' then
    Exit;
  List := nil;
  Own := 0;
  E := NextElement(Input.TreeRoot, Input.TreeRoot);
  while E <> nil do
  begin
    if (E = Input) or (E.HTMLTag = kInputTag) and (GetInputType(E) = kRadio) and (FormOwner(E) = FormOwner(Input)) and
      (E.GetAttribute(TQualifiedName(kNameAttr)).Text = Name) and IsFocusable(E) then
    begin
      if E = Input then
        Own := Length(List);
      SetLength(List, Length(List) + 1);
      List[High(List)] := E;
    end;
    E := NextElement(E, Input.TreeRoot);
  end;
  I := Own + 2 * Ord(IsForward) - 1;
  if I < 0 then
    I := High(List);
  if I > High(List) then
    I := 0;
  if I = Own then
    Exit;
  if IsForward then
    Focus(List[I], TFocusKind.kForward)
  else
    Focus(List[I], TFocusKind.kBackward);
  Click(List[I], True);
end;

procedure MoveInSelect(Select: THTMLSelectElement; IsForward: Boolean);
var
  Option, Before, Found: TElement;
  Old: TElement;
begin
  Old := SelectedOption(Select);
  Before := nil;
  Found := nil;
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    if Option = Old then
    begin
      if not IsForward then
      begin
        Found := Before;
        Break;
      end;
      Before := Option;
    end
    else if IsEnabled(Option) then
    begin
      if IsForward and ((Old = nil) or (Before = Old)) then
      begin
        Found := Option;
        Break;
      end;
      if not IsForward then
        Before := Option;
    end;
    Option := NextOption(Option, Select);
  end;
  if (Found = nil) or (Found = Old) then
    Exit;
  Select.SelectOption(THTMLOptionElement(Found), True);
  THTMLOptionElement(Found).IsDirty := True;
  FireInputAndChange(Select);
end;

{ --- the tabulator --- }

function FrameIn(Outer: TFrame; Owner: TElement): TFrame;
var
  I: LongInt;
begin
  if Owner <> nil then
    for I := 0 to High(Outer.Children) do
      if Outer.Children[I].Owner = Owner then
        Exit(Outer.Children[I]);
  Result := nil;
end;

procedure AdvanceFocus(Page: TFrame; IsForward: Boolean);
var
  Window: TDOMWindow;
  Start: TNode;
  E: TElement;
  Inner: TFrame;
  Kind: TFocusKind;
begin
  Kind := TFocusKind.kBackward;
  if IsForward then
    Kind := TFocusKind.kForward;
  Window := FocusedWindow;
  if (Window = nil) or (Window.Frame = nil) or (Window.Frame.Top <> Page) then
    Window := Page.Window;
  Start := Window.Document.FocusedElement;
  if Start = nil then
    Start := StartOfTab(Window.Document);
  repeat
    E := NextByTab(Window.Document, Start, IsForward);
    if E = nil then
    begin
      if Window.Frame.Owner = nil then
      begin
        SetFocusedElement(Window.Document, nil, Kind);
        if FocusedWindow <> Window then
        begin
          SetFocusedElement(FocusedWindow.Document, nil, Kind);
          SetFocusedWindow(Window);
        end;
        Exit;
      end;
      Start := Window.Frame.Owner;
      Window := Window.Frame.Parent.Window;
      Continue;
    end;
    Inner := FrameIn(Window.Frame, E);
    if (Inner = nil) or (Inner.Window.Document = nil) then
    begin
      Focus(E, Kind);
      Exit;
    end;
    { frames without anything to stop at get the focus themselves }
    if NextByTab(Inner.Window.Document, nil, IsForward) = nil then
    begin
      SetFocusedElement(FocusedWindow.Document, nil, Kind);
      SetFocusedWindow(Inner.Window);
      Exit;
    end;
    Window := Inner.Window;
    Start := nil;
  until False;
end;

{ --- the keys --- }

function TargetOfKeys(Page: TFrame): TNode;
var
  Window: TDOMWindow;
  Body: TElement;
begin
  Window := FocusedWindow;
  if (Window = nil) or (Window.Frame = nil) or (Window.Frame.Top <> Page) then
    Window := Page.Window;
  Result := Window.Document.FocusedElement;
  if Result <> nil then
    Exit;
  Body := Window.Document.Body;
  if Body <> nil then
    Exit(Body);
  Result := Window.Document.DocumentElement;
  if Result = nil then
    Result := Window.Document;
end;

{ one that Enter and space press }
function IsPressedByKeys(E: TElement): Boolean;
begin
  Result := (E.HTMLTag = kButtonTag) or (E.HTMLTag = kSummaryTag) and E.HasActivationBehavior or
    (E.HTMLTag = kInputTag) and (GetInputType(E) in [kSubmit, kImage, kReset, kButton, kColor, kFile]);
end;

function IsToggle(E: TElement): Boolean;
begin
  Result := (E.HTMLTag = kInputTag) and (GetInputType(E) in [kCheckbox, kRadio]);
end;

procedure SetPressed(E: TElement);
var
  Document: TDocument;
begin
  Document := E.GetDocument;
  if Document.ActiveElement = E then
    Document.ActiveElement := nil
  else
    Document.ActiveElement := E;
  Inc(DOMVersion);
end;

{ True if it did something }
function KeyInField(Control: TTextControl; const Input: TKeyInput): Boolean;
begin
  Result := True;
  if (Input.Key = 'ArrowLeft') or (Input.Key = 'ArrowRight') or (Input.Key = 'Home') or (Input.Key = 'End') or
    (Control.HTMLTag = kTextareaTag) and ((Input.Key = 'ArrowUp') or (Input.Key = 'ArrowDown')) then
    MoveInField(Control, Input.Key, Input.Modifiers)
  else if Input.Key = 'Backspace' then
    EditField(Control, 'deleteContentBackward', '')
  else if Input.Key = 'Delete' then
    EditField(Control, 'deleteContentForward', '')
  else if ([TModifier.kControl, TModifier.kMeta] * Input.Modifiers <> []) and
    ((Input.Key = 'a') or (Input.Key = 'A')) then
    Control.Select(0, MaxInt)
  else
    Result := False;
end;

{ of keydown }
procedure DoDefault(Page: TFrame; Target: TNode; const Input: TKeyInput);
var
  E: TElement;
  HasCommand, IsUp, IsDown: Boolean;
  Size: Double;
  Window: TDOMWindow;
begin
  E := nil;
  if Target is TElement then
    E := TElement(Target);
  HasCommand := [TModifier.kControl, TModifier.kMeta, TModifier.kAlt] * Input.Modifiers <> [];
  if Input.Key = 'Tab' then
  begin
    if not HasCommand then
      AdvanceFocus(Page, not (TModifier.kShift in Input.Modifiers));
    Exit;
  end;
  if Input.Key = 'Escape' then
  begin
    CloseTopmost(WindowOf(Target));
    Exit;
  end;
  IsUp := (Input.Key = 'ArrowUp') or (Input.Key = 'ArrowLeft');
  IsDown := (Input.Key = 'ArrowDown') or (Input.Key = 'ArrowRight');
  if E <> nil then
  begin
    if (E is TTextControl) and IsWritable(E) and KeyInField(TTextControl(E), Input) then
      Exit;
    if (Input.Key = 'Enter') and (E.HTMLTag in [kATag, kAreaTag]) and E.HasAttribute(TQualifiedName(kHrefAttr)) then
    begin
      Click(E, True);
      Exit;
    end;
    if (Input.Key = ' ') and (IsPressedByKeys(E) or IsToggle(E)) and not IsActuallyDisabled(E) then
    begin
      PressedCode := Input.Code;
      SetPressed(E);
      Exit;
    end;
    if (IsUp or IsDown) and not HasCommand then
    begin
      if E is THTMLSelectElement then
      begin
        if not IsActuallyDisabled(E) then
          MoveInSelect(THTMLSelectElement(E), IsDown);
        Exit;
      end;
      if E.HTMLTag = kInputTag then
        case GetInputType(E) of
          kRadio:
          begin
            MoveInRadioGroup(THTMLInputElement(E), IsDown);
            Exit;
          end;
          kRange:
          begin
            IsUp := (Input.Key = 'ArrowUp') or (Input.Key = 'ArrowRight');
            Step(THTMLInputElement(E), 2 * Ord(IsUp) - 1);
            Exit;
          end;
          kNumber:
            if (Input.Key = 'ArrowUp') or (Input.Key = 'ArrowDown') then
            begin
              Step(THTMLInputElement(E), 2 * Ord(IsUp) - 1);
              Exit;
            end;
        end;
    end;
    if (Input.Key = 'Backspace') and Assigned(EditsPage) and EditsPage(E, 'deleteContentBackward', '') or
      (Input.Key = 'Delete') and Assigned(EditsPage) and EditsPage(E, 'deleteContentForward', '') then
      Exit;
    if (E is TTextControl) and IsWritable(E) then
      Exit;
  end;
  if (IsUp or IsDown or (Input.Key = 'Home') or (Input.Key = 'End')) and Assigned(MovesCaret) and
    MovesCaret(Target, Input.Key, Input.Modifiers) then
    Exit;
  if HasCommand then
    Exit;
  { nobody else wants it, so the page moves }
  Window := WindowOf(Target);
  Size := SizeOfWindow(Window).Height * 0.875;
  if Input.Key = 'ArrowUp' then
    ScrollFrom(Target, 0, -kScrollStep)
  else if Input.Key = 'ArrowDown' then
    ScrollFrom(Target, 0, kScrollStep)
  else if Input.Key = 'ArrowLeft' then
    ScrollFrom(Target, -kScrollStep, 0)
  else if Input.Key = 'ArrowRight' then
    ScrollFrom(Target, kScrollStep, 0)
  else if Input.Key = 'PageUp' then
    ScrollFrom(Target, 0, -Size)
  else if Input.Key = 'PageDown' then
    ScrollFrom(Target, 0, Size)
  else if Input.Key = 'Home' then
    ScrollFrom(Target, 0, -1E6)
  else if Input.Key = 'End' then
    ScrollFrom(Target, 0, 1E6);
end;

{ of keypress }
procedure DoPress(Target: TNode; const Input: TKeyInput);
var
  E: TElement;
  Size: Double;
begin
  E := nil;
  if Target is TElement then
    E := TElement(Target);
  if E <> nil then
  begin
    if Input.Key = 'Enter' then
    begin
      if E.HTMLTag = kTextareaTag then
      begin
        if IsWritable(E) then
          EditField(E, 'insertLineBreak', #10);
      end
      else if IsPressedByKeys(E) then
      begin
        if not IsActuallyDisabled(E) then
          Click(E, True);
      end
      else if E.HTMLTag = kInputTag then
        SubmitImplicitly(E)
      else if Assigned(EditsPage) then
        if TModifier.kShift in Input.Modifiers then
          EditsPage(E, 'insertLineBreak', '')
        else
          EditsPage(E, 'insertParagraph', '');
      Exit;
    end;
    if IsWritable(E) then
    begin
      EditField(E, 'insertText', Input.Key);
      Exit;
    end;
    if Assigned(EditsPage) and EditsPage(E, 'insertText', Input.Key) then
      Exit;
  end;
  if Input.Key <> ' ' then
    Exit;
  if (E <> nil) and (E.HTMLTag in [kInputTag, kButtonTag, kSelectTag, kSummaryTag, kTextareaTag]) then
    Exit;
  Size := SizeOfWindow(WindowOf(Target)).Height * 0.875;
  if TModifier.kShift in Input.Modifiers then
    Size := -Size;
  ScrollFrom(Target, 0, Size);
end;

{ does it write something? }
function HasText(const Input: TKeyInput): Boolean;
begin
  if Input.Key = 'Enter' then
    Exit(True);
  Result := ((Length(Input.Key) = 1) or (Length(Input.Key) = 2) and (Ord(Input.Key[1]) and $FC00 = $D800) or
    (Length(Input.Key) > 1) and (Ord(Input.Key[1]) > $7F)) and
    ([TModifier.kControl, TModifier.kMeta, TModifier.kAlt] * Input.Modifiers = []);
end;

procedure KeyGoesDown(Page: TFrame; const Input: TKeyInput);
var
  Target: TNode;
begin
  if (Input.Key = 'Escape') and CancelDrag(Page) then
    Exit;
  Target := TargetOfKeys(Page);
  if Input.Key <> 'Escape' then
    NoteUserAction(WindowOf(Target));
  if not SendKey('keydown', Target, Input) then
    Exit;
  if WindowOf(Target) = nil then
    Exit;
  { the script may have moved the focus }
  Target := TargetOfKeys(Page);
  DoDefault(Page, Target, Input);
  if not HasText(Input) then
    Exit;
  Target := TargetOfKeys(Page);
  if SendKey('keypress', Target, Input) and (WindowOf(Target) <> nil) then
    DoPress(Target, Input);
end;

procedure KeyGoesUp(Page: TFrame; const Input: TKeyInput);
var
  Target: TNode;
  E: TElement;
  WasPressed: Boolean;
begin
  Target := TargetOfKeys(Page);
  E := nil;
  if Target is TElement then
    E := TElement(Target);
  WasPressed := (E <> nil) and (Input.Key = ' ') and (PressedCode = Input.Code) and (E.GetDocument.ActiveElement = E);
  if Input.Key = ' ' then
    PressedCode := '';
  if SendKey('keyup', Target, Input) and WasPressed and E.IsConnected then
  begin
    SetPressed(E);
    Click(E, True);
  end
  else if WasPressed then
    SetPressed(E);
end;

end.
