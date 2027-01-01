{ blink.keyboard_event_manager - what the keys do in a page: they go to the element that has the focus, move the focus
  on, write into text fields, press buttons, choose and scroll. After Chromium 150's core/input/
  keyboard_event_manager.*,
  FocusController::AdvanceFocus of core/page/, the ways of core/html/forms/ *_input_type*.cc, html_button_element.cc and
  html_form_element.cc (SubmitImplicitly), and core/events/keyboard_event.*. Copyright (C) 1999 Lars Knoll, 1999 Antti
  Koivisto, 2004-2011 Apple Inc., 2010 Google Inc., the Chromium Authors and others. Pascal version copyright (c) 2026
  Andrew Christison. BSD and LGPL 2 or later licences, see licences/chromium.txt and licences/lgpl-2.txt.
  What is different here:
  - Text goes into a field at once, without commands. Fields for dates are in blink.date_time_edit.
  - There are no input methods and no access keys. }
unit blink.keyboard_event_manager;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom, blink.local_frame, blink.event_handler, blink.form_state;

type
  { One key going down or up, as the system or a test gives it. Key is what it means and Code is where it is on the
    keyboard. }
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
  { the caret of a field has moved, so it should be seen again }
  CaretHasMoved: procedure(Field: TTextControl);
  { up or down by a line in a field with several of them: gives where that is in the text, or -1 }
  LineBeside: function(Field: TTextControl; Offset: LongInt; IsForward: Boolean): LongInt;
  { Control with A, C, X or V. False if it is nothing of that kind }
  EditsByCommand: function(Target: TNode; const Key: UnicodeString): Boolean;
  { a key for a list of choices: it opens the list, or goes to the option that begins with it }
  KeyForList: function(Select: THTMLSelectElement; const Key: UnicodeString; HasAlt: Boolean): Boolean;
  { the arrows move the end of the selection }
  MovesCaret: function(Target: TNode; const Key: UnicodeString; Modifiers: TModifiers): Boolean;
  { In a page process. The focus goes by the tabulator into a frame whose page is in another process, and out of one
    whose element is in another process }
  TabEnters, TabLeaves: procedure(Frame: TFrame; IsForward: Boolean);

procedure KeyGoesDown(Page: TFrame; const Input: TKeyInput);
procedure KeyGoesUp(Page: TFrame; const Input: TKeyInput);
{ writes into a field in place of what is selected there, as somebody does with InputType: insertText,
  deleteContentBackward and so on. False if a script does not want it }
function EditField(Field: TElement; const InputType, Data: UnicodeString): Boolean;
{ somebody may write in that field now }
function IsWritable(Field: TElement): Boolean;
{ beforeinput or input. Only the first of them can be cancelled: then this is False }
function SendInput(const EventType: UnicodeString; Target: TElement; const InputType, Data: UnicodeString;
  HasData: Boolean): Boolean;
{ On a Mac Option and the arrows go by words, and Command and the arrows to the ends of the line and of the text. This
  makes of them what the same keys are elsewhere, where nothing changes. }
procedure FromMac(var Key: UnicodeString; var Modifiers: TModifiers);
{ sends all events that come before something is written. False if a script does not want it }
function AskBeforeInput(Target: TElement; const InputType, Data: UnicodeString; HasData: Boolean): Boolean;
{ a slider or a number goes up or down by so many steps, but not beyond its ends. The page is told }
procedure StepInput(Input: THTMLInputElement; Direction: Double);
{ to the next element that the tabulator stops at, also in other frames }
procedure AdvanceFocus(Page: TFrame; IsForward: Boolean);
{ the same from Start, which is the element of a frame that the focus was in until now }
procedure AdvanceFocusFrom(Start: TElement; IsForward: Boolean);

implementation

uses
  SysUtils, Math, blink.atomic_string, blink.date_time_edit, blink.event, blink.focus_controller, blink.form_controls,
    blink.form_data,
  blink.html_dialogs, blink.html_elements, blink.idl, blink.page_layout, blink.qualified_name,
  blink.selection, blink.string_functions, blink.undo_stack, blink.v8_binding;

const
  { of an arrow, as the settings of the system have it }
  kScrollStep = 40;

var
  { which button a key holds down }
  PressedCode: UnicodeString;

{ The numbers from the time before event.key, which many pages still ask for. They are those of Windows, whatever the
  system is. }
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
  { The keys of the digits have the number of the digit, also if shift makes another character of them. }
  if (Copy(Input.Code, 1, 5) = 'Digit') and (Length(Input.Code) = 6) then
    Exit(Ord(Input.Code[6]));
  if Length(Input.Key) = 1 then
    case Input.Key[1] of
      'a'..'z': Exit(Ord(Input.Key[1]) - 32);
      'A'..'Z', '0'..'9': Exit(Ord(Input.Key[1]));
    end;
  { F1 is 112, and so on. }
  if (Length(Input.Key) in [2, 3]) and (Input.Key[1] = 'F') then
    Exit(111 + StrToIntDef(string(Copy(Input.Key, 2, 2)), 0));
  for I := 0 to High(kNamed) do
    if kNamed[I].Name = Input.Key then
      Exit(kNamed[I].Code);
  Result := 0;
end;

{ Makes an event keydown, keypress or keyup and gives it to Target. False if a script has called preventDefault. }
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
  { A flag that is there even if it is false. }
  P := E.Fields.Place('repeat');
  P.Kind := TIdlKind.kBoolean;
  P.IsThere := True;
  P.Int := Ord(Input.IsRepeat);
  Code := KeyCodeOf(Input);
  CharCode := 0;
  { There both numbers are that of the character, not of the key. }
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

{ Neither disabled nor read only, and of a kind with letters in it. }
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

function AskBeforeInput(Target: TElement; const InputType, Data: UnicodeString; HasData: Boolean): Boolean;
var
  E: TEvent;
begin
  Result := SendInput('beforeinput', Target, InputType, Data, HasData);
  if not Result or not HasData then
    Exit;
  { An event from before beforeinput that WebKit had, and that Chromium still sends. }
  E := TEvent.CreateOf(iTextEvent, 'textInput', True, True, True);
  E.IsTrusted := True;
  E.Fields.PutText('data', Data);
  Result := Target.DispatchEvent(E);
end;

{ Writes into a field in place of what is selected there, as somebody does with InputType: insertText,
  deleteContentBackward and so on. False if a script does not want it. }
function EditField(Field: TElement; const InputType, Data: UnicodeString): Boolean;
var
  Control: TTextControl;
  Text, Added, Before: UnicodeString;
  Start, Stop, Most, MarkFirst, MarkLast: LongInt;
  IsInsertion, HasData: Boolean;
begin
  Result := False;
  Control := TTextControl(Field);
  Added := Data;
  IsInsertion := Copy(InputType, 1, 6) = 'insert';
  { Events for a new line or for deleting have no text with them. }
  HasData := IsInsertion and (InputType <> 'insertLineBreak');
  if not AskBeforeInput(Field, InputType, Added, HasData) then
    Exit;
  { A script that heard one of the events may have disabled it. }
  if not IsWritable(Field) then
    Exit;
  Text := Control.Value;
  Start := Control.SelectionStart;
  Stop := Control.SelectionEnd;
  { Kinds without a selection, such as numbers, are written into at the end. }
  if not Control.HasSelection then
  begin
    Start := Length(Text);
    Stop := Start;
  end;
  Before := Text;
  MarkFirst := Start;
  MarkLast := Stop;
  { Nothing is selected: what is deleted is one character to the left or to the right. }
  if (Start = Stop) and not IsInsertion then
    if (InputType = 'deleteContentBackward') and (Start > 0) then
    begin
      Dec(Start);
      { A character beyond 16 bits is two in the text, and goes as a whole. }
      if (Start > 0) and (Ord(Text[Start + 1]) and $FC00 = $DC00) then
        Dec(Start);
    end
    else if (InputType = 'deleteContentForward') and (Stop < Length(Text)) then
      Inc(Stop)
    else if InputType = 'deleteWordBackward' then
      Start := WordStep(Text, Start, False)
    else if InputType = 'deleteWordForward' then
      Stop := WordStep(Text, Stop, True)
    else
      Exit(True);
  if IsInsertion then
  begin
    { maxlength keeps out what is too much. }
    Most := ParseCount(Field.GetAttribute(TQualifiedName(kMaxlengthAttr)).Text, -1);
    if Most >= 0 then
      Added := Copy(Added, 1, Max(0, Most - (Length(Text) - (Stop - Start))));
    if (Added = '') and (Data <> '') then
      Exit(True);
  end
  else
    Added := '';
  Text := Copy(Text, 1, Start) + Added + Copy(Text, Stop + 1, MaxInt);
  { What an input is given in this way is not cleaned up: it may be half a number. }
  if Field is THTMLInputElement then
    THTMLInputElement(Field).SetTyped(Text)
  else
    Control.SetValue(Text);
  { The cursor goes behind the new text, and the page hears of it. }
  Control.IsTyped := True;
  Control.Select(Start + Length(Added), Start + Length(Added));
  NoteFieldEdit(Control, InputType, Before, MarkFirst, MarkLast);
  SendInput('input', Field, InputType, Data, HasData);
  if Assigned(CaretHasMoved) and Field.IsConnected then
    CaretHasMoved(Control);
  Result := True;
end;

procedure FromMac(var Key: UnicodeString; var Modifiers: TModifiers);
begin
  {$ifdef DARWIN}
  if TModifier.kAlt in Modifiers then
    Modifiers := Modifiers - [TModifier.kAlt] + [TModifier.kControl]
  else if TModifier.kMeta in Modifiers then
  begin
    Exclude(Modifiers, TModifier.kMeta);
    if (Key = 'ArrowUp') or (Key = 'ArrowDown') then
      Include(Modifiers, TModifier.kControl);
    if (Key = 'ArrowLeft') or (Key = 'ArrowUp') then
      Key := 'Home'
    else if (Key = 'ArrowRight') or (Key = 'ArrowDown') then
      Key := 'End';
  end;
  {$endif}
end;

{ The arrows, Home and End. The selection has an end that stays and one that moves; without shift they fall together
  again. }
procedure MoveInField(Control: TTextControl; Key: UnicodeString; Modifiers: TModifiers);
var
  Start, Stop, Fixed, Moving, Size: LongInt;
  Text: UnicodeString;
begin
  FromMac(Key, Modifiers);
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
  { An arrow without shift first goes to the end of what is selected on that side. }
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
    { With control by words: over the spaces, then over the word. }
    if TModifier.kControl in Modifiers then
    begin
      while (Moving > 0) and (Text[Moving + 1] <= ' ') do
        Dec(Moving);
      while (Moving > 0) and (Text[Moving] > ' ') do
        Dec(Moving);
    end;
  end
  { The same to the right. }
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
  { By what is seen: a long line may be divided. }
  else if ((Key = 'ArrowUp') or (Key = 'ArrowDown')) and Assigned(LineBeside) and
    (LineBeside(Control, Moving, Key = 'ArrowDown') >= 0) then
    Moving := LineBeside(Control, Moving, Key = 'ArrowDown')
  { To the start of the line, or of the whole text. The arrow up goes to the end of the line above, as nothing is known
    here of where the letters are. }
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
  { All of the ways above may have gone one too far. }
  Moving := EnsureRange(Moving, 0, Size);
  if not (TModifier.kShift in Modifiers) then
    Control.Select(Moving, Moving)
  else if Moving < Fixed then
    Control.Select(Moving, Fixed, kBackwardDirection)
  else
    Control.Select(Fixed, Moving, kForwardDirection);
  if Assigned(CaretHasMoved) then
    CaretHasMoved(Control);
end;

{ Enter in a field sends the form that it is in, if that is clear: by its first button, or, if there is none, if it has
  only one field. }
procedure SubmitImplicitly(Field: TElement);
var
  Form, First: TElement;
  Node: TNode;
  Fields: LongInt;
begin
  { The event change comes when a field is done with, and so before this. }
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
  { Looks for the first button and counts the fields. }
  for Node in ControlsOf(Form) do
  begin
    if (First = nil) and IsSubmitButton(TElement(Node)) then
      First := TElement(Node);
    if (TElement(Node).HTMLTag = kInputTag) and IsTextField(TElement(Node)) then
      Inc(Fields);
  end;
  if First <> nil then
  begin
    { A disabled button keeps the form from being sent at all. }
    if not IsActuallyDisabled(First) then
      Click(First, True);
  end
  else if Fields <= 1 then
    Submit(Form, nil, True);
end;

{ A slider or a number goes up or down by one step, but not beyond its ends. }
procedure StepInput(Input: THTMLInputElement; Direction: Double);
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

{ The arrows go to the next radio button of the group, focus it and check it. Behind the last one comes the first. }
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
  { All of the group that can have the focus, in the order of the tree. }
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
  { One on or one back, and around the ends. }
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

{ The arrows choose the next or the last option that is not disabled, without opening the list. }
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
      { Forward: the first one behind the old one. }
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

{ The page that the element Owner shows, or nil. }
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

{ To the next element that the tabulator stops at, also in other frames. Goes into frames that it meets, and out of them
  at their ends. }
procedure GoOnByTab(Window: TDOMWindow; Start: TNode; IsForward: Boolean);
var
  E: TElement;
  Inner: TFrame;
  Kind: TFocusKind;
begin
  Kind := TFocusKind.kBackward;
  if IsForward then
    Kind := TFocusKind.kForward;
  repeat
    E := NextByTab(Window.Document, Start, IsForward);
    { At the end of this page: on in the one around it, from the element of this frame. At the end of all of them nobody
      has the focus, so that the next one begins from the start. }
    if E = nil then
    begin
      if Window.Frame.Owner = nil then
      begin
        { the page around it is in another process, and goes on from the element of this frame }
        if (Window.Frame.Parent <> nil) and Assigned(TabLeaves) then
        begin
          SetFocusedElement(Window.Document, nil, Kind);
          TabLeaves(Window.Frame, IsForward);
          Exit;
        end;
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
    { An element without a page in it simply gets the focus. }
    Inner := FrameIn(Window.Frame, E);
    if (Inner = nil) or (Inner.Window.Document = nil) then
    begin
      Focus(E, Kind);
      { One who comes to a field for one line with this key can type something else at once. In a textarea the cursor
        is where it was. }
      if (E.HTMLTag = kInputTag) and (E.GetDocument.FocusedElement = E) then
        SelectAllIn(E);
      Exit;
    end;
    { what is in it only the other process knows }
    if Inner.IsRemote then
    begin
      SetFocusedElement(FocusedWindow.Document, nil, Kind);
      SetFocusedWindow(Inner.Window);
      if Assigned(TabEnters) then
        TabEnters(Inner, IsForward);
      Exit;
    end;
    { frames without anything to stop at get the focus themselves }
    if NextByTab(Inner.Window.Document, nil, IsForward) = nil then
    begin
      SetFocusedElement(FocusedWindow.Document, nil, Kind);
      SetFocusedWindow(Inner.Window);
      Exit;
    end;
    { Into the frame, from its beginning or its end. }
    Window := Inner.Window;
    Start := nil;
  until False;
end;

procedure AdvanceFocus(Page: TFrame; IsForward: Boolean);
var
  Window: TDOMWindow;
  Start: TNode;
begin
  Window := FocusedWindow;
  if (Window = nil) or (Window.Frame = nil) or Window.Frame.IsRemote or (Window.Frame.Root <> Page) then
    Window := Page.Window;
  { From the element with the focus, or from where somebody has clicked. }
  Start := Window.Document.FocusedElement;
  if Start = nil then
    Start := StartOfTab(Window.Document);
  GoOnByTab(Window, Start, IsForward);
end;

procedure AdvanceFocusFrom(Start: TElement; IsForward: Boolean);
begin
  if (WindowOf(Start) <> nil) and WindowOf(Start).IsShown then
    GoOnByTab(WindowOf(Start), Start, IsForward);
end;

{ --- the keys --- }

{ Who gets the events: the element with the focus, else the body, else what there is. }
function TargetOfKeys(Page: TFrame): TNode;
var
  Window: TDOMWindow;
  Body: TElement;
begin
  Window := FocusedWindow;
  if (Window = nil) or (Window.Frame = nil) or Window.Frame.IsRemote or (Window.Frame.Root <> Page) then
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

{ One that Enter and space press. }
function IsPressedByKeys(E: TElement): Boolean;
begin
  Result := (E.HTMLTag = kButtonTag) or (E.HTMLTag = kSummaryTag) and E.HasActivationBehavior or
    (E.HTMLTag = kInputTag) and (GetInputType(E) in [kSubmit, kImage, kReset, kButton, kColor, kFile]);
end;

{ One that only space presses. }
function IsToggle(E: TElement): Boolean;
begin
  Result := (E.HTMLTag = kInputTag) and (GetInputType(E) in [kCheckbox, kRadio]);
end;

{ Holds an element down for :active, or lets it go. }
procedure SetPressed(E: TElement);
var
  Document: TDocument;
begin
  Document := E.GetDocument;
  if Document.ActiveElement = E then
    Document.ActiveElement := nil
  else
    Document.ActiveElement := E;
end;

{ What Backspace and Delete take out: one letter, or a word with Control, or on a Mac with Option. }
function WayOfDeleting(const Input: TKeyInput): UnicodeString;
const
  kWordKey = {$ifdef DARWIN}TModifier.kAlt{$else}TModifier.kControl{$endif};
begin
  Result := 'deleteContent';
  if kWordKey in Input.Modifiers then
    Result := 'deleteWord';
  if Input.Key = 'Backspace' then
    Result := Result + 'Backward'
  else
    Result := Result + 'Forward';
end;

{ Those keys that a field uses itself, but that write nothing. True if it did something. }
function KeyInField(Control: TTextControl; const Input: TKeyInput): Boolean;
begin
  Result := True;
  if (Input.Key = 'ArrowLeft') or (Input.Key = 'ArrowRight') or (Input.Key = 'Home') or (Input.Key = 'End') or
    (Control.HTMLTag = kTextareaTag) and ((Input.Key = 'ArrowUp') or (Input.Key = 'ArrowDown')) then
    MoveInField(Control, Input.Key, Input.Modifiers)
  else if (Input.Key = 'Backspace') or (Input.Key = 'Delete') then
    EditField(Control, WayOfDeleting(Input), '')
  else
    Result := False;
end;

{ What a key does if no script has cancelled keydown. The first that can do something with it does it. }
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
  { The fields of a date come one after the other, also for the tabulator key. }
  if HasDateFields(E) and ([TModifier.kControl, TModifier.kMeta] * Input.Modifiers = []) and
    KeyInDate(THTMLInputElement(E), Input.Key, TModifier.kShift in Input.Modifiers,
      TModifier.kAlt in Input.Modifiers) then
    Exit;
  { Moves the focus, back with shift. }
  if Input.Key = 'Tab' then
  begin
    if not HasCommand then
      AdvanceFocus(Page, not (TModifier.kShift in Input.Modifiers));
    Exit;
  end;
  { Closes the uppermost dialog or popover. }
  if Input.Key = 'Escape' then
  begin
    CloseTopmost(WindowOf(Target));
    Exit;
  end;
  IsUp := (Input.Key = 'ArrowUp') or (Input.Key = 'ArrowLeft');
  IsDown := (Input.Key = 'ArrowDown') or (Input.Key = 'ArrowRight');
  { Copying and the like work anywhere. }
  if ([TModifier.kControl, TModifier.kMeta] * Input.Modifiers <> []) and not (TModifier.kAlt in Input.Modifiers) and
    Assigned(EditsByCommand) and EditsByCommand(Target, Input.Key) then
    Exit;
  if E <> nil then
  begin
    { First comes the element with the focus. }
    if (E is TTextControl) and IsWritable(E) and KeyInField(TTextControl(E), Input) then
      Exit;
    { Links are followed by Enter only. }
    if (Input.Key = 'Enter') and (E.HTMLTag in [kATag, kAreaTag]) and E.HasAttribute(TQualifiedName(kHrefAttr)) then
    begin
      Click(E, True);
      Exit;
    end;
    if (E is THTMLSelectElement) and Assigned(KeyForList) and
      ([TModifier.kControl, TModifier.kMeta] * Input.Modifiers = []) and
      KeyForList(THTMLSelectElement(E), Input.Key, TModifier.kAlt in Input.Modifiers) then
      Exit;
    { Space holds a button down; the click comes when it goes up. }
    if (Input.Key = ' ') and (IsPressedByKeys(E) or IsToggle(E)) and not IsActuallyDisabled(E) then
    begin
      PressedCode := Input.Code;
      SetPressed(E);
      Exit;
    end;
    { The arrows change selects, radio buttons, sliders and numbers. }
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
            StepInput(THTMLInputElement(E), 2 * Ord(IsUp) - 1);
            Exit;
          end;
          kNumber:
            if (Input.Key = 'ArrowUp') or (Input.Key = 'ArrowDown') then
            begin
              StepInput(THTMLInputElement(E), 2 * Ord(IsUp) - 1);
              Exit;
            end;
        end;
    end;
    { A part of the page that somebody may write in. }
    if ((Input.Key = 'Backspace') or (Input.Key = 'Delete')) and Assigned(EditsPage) and
      EditsPage(E, WayOfDeleting(Input), '') then
      Exit;
    { Whatever else is typed into a field does not scroll the page. }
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
  { A step by the arrows, nearly a whole window by the page keys, and all the way by Home and End. }
  if Input.Key = 'ArrowUp' then
    ScrollFrom(Target, 0, -kScrollStep, TPersonScrolls.kWithKeys)
  else if Input.Key = 'ArrowDown' then
    ScrollFrom(Target, 0, kScrollStep, TPersonScrolls.kWithKeys)
  else if Input.Key = 'ArrowLeft' then
    ScrollFrom(Target, -kScrollStep, 0, TPersonScrolls.kWithKeys)
  else if Input.Key = 'ArrowRight' then
    ScrollFrom(Target, kScrollStep, 0, TPersonScrolls.kWithKeys)
  else if Input.Key = 'PageUp' then
    ScrollFrom(Target, 0, -Size, TPersonScrolls.kWithKeys)
  else if Input.Key = 'PageDown' then
    ScrollFrom(Target, 0, Size, TPersonScrolls.kWithKeys)
  else if Input.Key = 'Home' then
    ScrollFrom(Target, 0, -1E6, TPersonScrolls.kWithKeys)
  else if Input.Key = 'End' then
    ScrollFrom(Target, 0, 1E6, TPersonScrolls.kWithKeys);
end;

{ What a key that writes something does if no script has cancelled keypress. }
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
    { A new line, a click, or the form is sent: it depends on where one is. }
    if Input.Key = 'Enter' then
    begin
      if E.HTMLTag = kTextareaTag then
      begin
        { All other characters are written. }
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
    if HasDateFields(E) then
    begin
      TypeInDate(THTMLInputElement(E), Input.Key);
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
  { Nobody wants the letter. Space alone scrolls the page, back with shift. }
  if Input.Key <> ' ' then
    Exit;
  if (E <> nil) and (E.HTMLTag in [kInputTag, kButtonTag, kSelectTag, kSummaryTag, kTextareaTag]) then
    Exit;
  Size := SizeOfWindow(WindowOf(Target)).Height * 0.875;
  if TModifier.kShift in Input.Modifiers then
    Size := -Size;
  ScrollFrom(Target, 0, Size, TPersonScrolls.kWithKeys);
end;

{ Does it write something? One character, also if that is two in UTF-16, and no letter with control or alt. }
function HasText(const Input: TKeyInput): Boolean;
begin
  if Input.Key = 'Enter' then
    Exit(True);
  Result := ((Length(Input.Key) = 1) or (Length(Input.Key) = 2) and (Ord(Input.Key[1]) and $FC00 = $D800) or
    (Length(Input.Key) > 1) and (Ord(Input.Key[1]) > $7F)) and
    ([TModifier.kControl, TModifier.kMeta, TModifier.kAlt] * Input.Modifiers = []);
end;

{ The events of a key in their order, each followed by what it does. }
procedure KeyGoesDown(Page: TFrame; const Input: TKeyInput);
var
  Target: TNode;
begin
  { While somebody drags something, this key only ends that. }
  if (Input.Key = 'Escape') and CancelDrag(Page) then
    Exit;
  Target := TargetOfKeys(Page);
  { Pages may open windows and the like only if somebody has done something. This key does not count. }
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
  { Only for keys that write. }
  if SendKey('keypress', Target, Input) and (WindowOf(Target) <> nil) then
    DoPress(Target, Input);
end;

{ A button that space has held down is clicked now, if the focus is still on it and no script minds. }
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
