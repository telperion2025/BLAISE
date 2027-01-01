{ blink.control_mouse - what the mouse does with the parts of a form that are more than a text or a button: sliders,
  the small arrows beside a number, the cross in a search field, and lists that somebody chooses from. After Chromium
  150's third_party/blink/renderer/core/html/forms/select_type.cc, slider_thumb_element.cc, spin_button_element.cc and
  text_control_inner_elements.cc. Copyright (C) 2006-2015 Apple Inc., Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  In Chromium each of these is an element with event handlers of its own. Here blink.event_handler asks PressesControl
  when a button of the mouse has gone down and no script has minded. If a control wants it, the control has all further
  movements until the button goes up again, and nothing is marked or dragged by them.

  A list that opens is not in the page: the program with the window shows it, by way of OpensList, and says with
  ChooseOption what was chosen. The same goes for dates and colours, with OpensPicker and ChooseValue. }
unit blink.control_mouse;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.dom, blink.form_state;

var
  { shows the choices of a list below it. False if the program cannot do that }
  OpensList: function(Select: THTMLSelectElement): Boolean;

{ Somebody has chosen that option in a list which can only have one. The page is told if it is another one than before }
procedure ChooseOption(Select: THTMLSelectElement; Option: THTMLOptionElement);
{ Somebody has chosen that value. The page is told if it is another one }
procedure ChooseValue(Input: THTMLInputElement; const Value: UnicodeString);
{ The next option after From whose text begins with what was typed within the last second. Key is the new letter. nil if
  there is none, or if Key is no letter }
function OptionByTyping(Select: THTMLSelectElement; From: TElement; const Key: UnicodeString): THTMLOptionElement;
{ a key for a list that is not open. True if it did something }
function KeyInList(Select: THTMLSelectElement; const Key: UnicodeString; HasAlt: Boolean): Boolean;

procedure RegisterControlMouse;

implementation

uses
  Math, gfx.geometry, blaise.platform, blink.atomic_string, blink.computed_style, blink.dom_geometry,
  blink.element_geometry, blink.event, blink.event_handler, blink.event_loop, blink.focus_controller,
  blink.form_controls, blink.heap, blink.html_elements, blink.keyboard_event_manager, blink.layout_geometry,
  blink.layout_style, blink.local_frame, blink.page_layout, blink.qualified_name, blink.shadow_elements,
  blink.string_functions,
  blink.css_value_keywords, blink.writing_mode, blink.date_time_edit;

const
  { milliseconds that an arrow is held until it goes on by itself, and then between its steps }
  kFirstRepeat = 500;
  kNextRepeat = 75;
  { microseconds after which typing in a list begins anew }
  kTypingTime = 1000000;

type
  { What has the mouse until the button goes up. There is only one mouse. }
  THeld = class(TGarbageCollected)
  public
    { of a slider: how far from the middle of its thumb it was taken }
    Offset: Double;
    { what the control was before, to know whether the event change is needed }
    Before: UnicodeString;
    { of a list: the option from which more are marked, and those that were marked when it began }
    Anchor: THTMLOptionElement;
    Marked: array of THTMLOptionElement;
    { the arrow that is held: 1 up, -1 down, 0 none. And how many times one was pressed, so that a task of an earlier
      time stops }
    Direction: LongInt;
    Count: LongInt;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { An arrow beside a number that is held down goes on by itself. }
  TRepeatTask = class(TTask)
  public
    Input: THTMLInputElement;
    Count: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  Held: TPersistent<THeld>;
  { what was typed in a list, and when the last letter of it came }
  Typed: UnicodeString;
  TypedAt: Int64;

procedure THeld.Trace(Visitor: TVisitor);
var
  Option: THTMLOptionElement;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Anchor);
  for Option in Marked do Visitor.Trace(Option);
end;

procedure TRepeatTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Input);
end;

procedure TRepeatTask.Run;
begin
  if (Held.Obj.Count <> Count) or (Held.Obj.Direction = 0) or not Input.IsConnected then Exit;
  StepInput(Input, Held.Obj.Direction);
  PostTask(Self, kNextRepeat);
end;

function IsInside(const Area: TRectF; X, Y: Double): Boolean;
begin
  Result := (X >= Area.X) and (X < Area.X + Area.Width) and (Y >= Area.Y) and (Y < Area.Y + Area.Height);
end;

{ Where a part of a control is. The page is laid out before the part is looked for, since that can make the parts anew. }
function AreaOfPart(Input: TElement; Part: TShadowPart): TRectF;
var
  Element: TElement;
begin
  LaidOut(Input);
  Element := FindShadowPart(Input, Part);
  if Element = nil then Result := Default(TRectF) else Result := BoundingClientRect(Element);
end;

procedure FireInput(Element: TElement);
begin
  Element.DispatchEvent(TEvent.Create('input', True, False, True));
end;

{ --- sliders --- }

{ Where along the slider that is, and where its thumb can go: Room is how far, and Thumb where its middle is now. All
  begin at the end with the lowest value. }
procedure MeasureSlider(Input: THTMLInputElement; X, Y: Double; out Place, Thumb, Room: Double);
var
  Track, Part: TRectF;
  Style: TComputedStyle;
begin
  Track := AreaOfPart(Input, TShadowPart.kSliderTrack);
  Part := AreaOfPart(Input, TShadowPart.kSliderThumb);
  Style := TComputedStyle(Input.Style);
  if IsHorizontalWritingMode(Style.GetWritingMode) then
  begin
    Room := Track.Width - Part.Width;
    Place := X - Track.X - Part.Width / 2;
    Thumb := Part.X - Track.X;
  end
  else
  begin
    Room := Track.Height - Part.Height;
    Place := Y - Track.Y - Part.Height / 2;
    Thumb := Part.Y - Track.Y;
  end;
  { from right to left the lowest value is at the right }
  if Style.Direction = TCSSValueID.kRtl then
  begin
    Place := Room - Place;
    Thumb := Room - Thumb;
  end;
end;

procedure MoveSlider(Input: THTMLInputElement; X, Y: Double);
var
  Range: TStepRange;
  Place, Thumb, Room: Double;
  Text: UnicodeString;
begin
  if Input.Style = nil then Exit;
  MeasureSlider(Input, X, Y, Place, Thumb, Room);
  if Room <= 0 then Exit;
  Range := StepRangeOf(Input);
  Text := TextOfNumber(Input.Kind, Range.Clamp(Range.Minimum +
    Max(0.0, Min((Place - Held.Obj.Offset) / Room, 1.0)) * (Range.Maximum - Range.Minimum)));
  if Text = Input.Value then Exit;
  Input.SetValue(Text);
  { while it is pulled only "input" is sent, and "change" at the end }
  FireInput(Input);
end;

{ --- lists --- }

{ The option that the element is, or is in. nil if it is none of that list, or cannot be chosen. }
function OptionAt(Select: THTMLSelectElement; Element: TElement): THTMLOptionElement;
begin
  while (Element <> nil) and (Element <> Select) and (Element.HTMLTag <> kOptionTag) do
    Element := FlatParentElement(Element);
  if (Element = nil) or (Element = Select) or (OwnerSelect(Element) <> Select) or not IsEnabled(Element) then
    Exit(nil);
  Result := Element as THTMLOptionElement;
end;

{ Marks all from the anchor to that one, and gives the others what they had when the button went down. }
procedure MarkTo(Select: THTMLSelectElement; Option: THTMLOptionElement);
var
  Other: TElement;
  Known: THTMLOptionElement;
  IsWithin, IsEnd, WasMarked: Boolean;
begin
  IsWithin := False;
  Other := NextOption(Select, Select);
  while Other <> nil do
  begin
    IsEnd := (Other = Option) or (Other = Held.Obj.Anchor);
    WasMarked := False;
    for Known in Held.Obj.Marked do WasMarked := WasMarked or (Known = Other);
    if IsEnabled(Other) then THTMLOptionElement(Other).SetSelected(IsWithin or IsEnd or WasMarked);
    { the anchor and the option are the two ends. They may be the same }
    if IsEnd and (Option <> Held.Obj.Anchor) then IsWithin := not IsWithin;
    Other := NextOption(Other, Select);
  end;
  Option.IsDirty := True;
end;

{ What is chosen, as text that can be compared: a mark for each option. }
function StateOfList(Select: THTMLSelectElement): UnicodeString;
var
  Option: TElement;
begin
  Result := '';
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    if IsSelected(Option) then Result := Result + '1' else Result := Result + '0';
    Option := NextOption(Option, Select);
  end;
end;

{ A press in a list that is always open. With Control one option is turned round, with Shift all from the last one to
  this one are chosen, and otherwise only this one. }
procedure PressInList(Select: THTMLSelectElement; Option: THTMLOptionElement; Modifiers: TModifiers);
var
  Other: TElement;
  WasSelected, HasMain: Boolean;
begin
  Held.Obj.Marked := nil;
  if not Select.IsMultiple then
  begin
    Held.Obj.Anchor := Option;
    Select.SelectOption(Option, True);
    Option.IsDirty := True;
    Exit;
  end;
  HasMain := [TModifier.kControl, TModifier.kMeta] * Modifiers <> [];
  WasSelected := Option.IsSelected;
  if (TModifier.kShift in Modifiers) and (Held.Obj.Anchor <> nil) and (OwnerSelect(Held.Obj.Anchor) = Select) then
  begin
    MarkTo(Select, Option);
    Exit;
  end;
  if HasMain then
  begin
    Other := NextOption(Select, Select);
    while Other <> nil do
    begin
      if (Other <> Option) and IsSelected(Other) then
        Insert(THTMLOptionElement(Other), Held.Obj.Marked, Length(Held.Obj.Marked));
      Other := NextOption(Other, Select);
    end;
  end;
  Held.Obj.Anchor := Option;
  if HasMain and WasSelected then
  begin
    Option.SetSelected(False);
    Option.IsDirty := True;
  end
  else MarkTo(Select, Option);
end;

{ --- dates --- }

{ The field nearest to the mouse gets the focus. The picture at the end opens the calendar when the button has gone up
  again there, which is a click. }
procedure PressInDate(Input: THTMLInputElement; X, Y: Double);
var
  Edit: TDateTimeEdit;
  Part: TElement;
  Area: TRectF;
  Index, Nearest: LongInt;
  Distance, Least: Double;
begin
  Edit := DateEditOf(Input);
  Edit.IsOnPicker := IsInside(AreaOfPart(Input, TShadowPart.kPickerIndicator), X, Y);
  Part := FindShadowPart(Input, TShadowPart.kDateField);
  if Edit.IsOnPicker or (Part = nil) then Exit;
  Index := 0;
  Nearest := 0;
  Least := MaxDouble;
  while Part <> nil do
  begin
    if ShadowPartOf(Part) = TShadowPart.kDateField then
    begin
      Area := BoundingClientRect(Part);
      Distance := Max(0, Max(Area.X - X, X - Area.X - Area.Width));
      if Distance < Least then
      begin
        Least := Distance;
        Nearest := Index;
      end;
      Inc(Index);
    end;
    Part := NextElementSibling(Part);
  end;
  GoToField(Input, Nearest);
end;

{ Has a click been on the picture? Clicks by scripts never are. }
function TakesClick(Input: THTMLInputElement): Boolean;
begin
  Result := HasDateFields(Input) and (Input.DateEdit <> nil) and DateEditOf(Input).IsOnPicker;
  if Result then DateEditOf(Input).IsOnPicker := False;
end;

{ --- the three that the mouse asks --- }

function Press(Target: TElement; X, Y: Double; Modifiers: TModifiers): TElement;
var
  Select: TElement;
  Input: THTMLInputElement;
  Option: THTMLOptionElement;
  Part: TElement;
  Area: TRectF;
  Place, Thumb, Room: Double;
  Task: TRepeatTask;
begin
  Result := nil;
  { an option is in the list that it belongs to }
  Select := Target;
  while (Select <> nil) and (Select.HTMLTag <> kSelectTag) do Select := FlatParentElement(Select);
  if Select is THTMLSelectElement then
  begin
    if IsActuallyDisabled(Select) then Exit;
    if IsMenuList(Select) then
    begin
      if Assigned(OpensList) and OpensList(THTMLSelectElement(Select)) then Result := Select;
      Exit;
    end;
    Option := OptionAt(THTMLSelectElement(Select), Target);
    if Option = nil then Exit(Select);
    Held.Obj.Before := StateOfList(THTMLSelectElement(Select));
    PressInList(THTMLSelectElement(Select), Option, Modifiers);
    Exit(Select);
  end;
  if not (Target is THTMLInputElement) or IsActuallyDisabled(Target) then Exit;
  Input := THTMLInputElement(Target);
  LaidOut(Input);
  if HasDateFields(Input) then
  begin
    PressInDate(Input, X, Y);
    Exit;
  end;
  if Input.Kind = kRange then
  begin
    if (Input.Style = nil) or (FindShadowPart(Input, TShadowPart.kSliderTrack) = nil) or
      (FindShadowPart(Input, TShadowPart.kSliderThumb) = nil) then Exit;
    Held.Obj.Before := Input.Value;
    MeasureSlider(Input, X, Y, Place, Thumb, Room);
    { the thumb stays under the mouse where it was taken. Beside it, its middle goes there }
    Area := AreaOfPart(Input, TShadowPart.kSliderThumb);
    if IsInside(Area, X, Y) then Held.Obj.Offset := Place - Thumb else Held.Obj.Offset := 0;
    MoveSlider(Input, X, Y);
    Exit(Input);
  end;
  Part := FindShadowPart(Input, TShadowPart.kSpinButton);
  if (Part <> nil) and IsWritable(Input) then
  begin
    Area := AreaOfPart(Input, TShadowPart.kSpinButton);
    if IsInside(Area, X, Y) then
    begin
      { the upper half goes up }
      if Y < Area.Y + Area.Height / 2 then Held.Obj.Direction := 1 else Held.Obj.Direction := -1;
      Inc(Held.Obj.Count);
      StepInput(Input, Held.Obj.Direction);
      Task := TRepeatTask.Create;
      Task.Input := Input;
      Task.Count := Held.Obj.Count;
      PostTask(Task, kFirstRepeat);
      Exit(Input);
    end;
  end;
  Part := FindShadowPart(Input, TShadowPart.kSearchCancelButton);
  if (Part <> nil) and (Input.Value <> '') and IsWritable(Input) and
    IsInside(AreaOfPart(Input, TShadowPart.kSearchCancelButton), X, Y) then
  begin
    Input.SetValue('');
    FireInputAndChange(Input);
    Input.DispatchEvent(TEvent.Create('search', True, False));
    Result := Input;
  end;
end;

procedure Move(Control, Target: TElement; X, Y: Double);
var
  Option: THTMLOptionElement;
begin
  if not Control.IsConnected then Exit;
  if (Control is THTMLInputElement) and (THTMLInputElement(Control).Kind = kRange) then
    MoveSlider(THTMLInputElement(Control), X, Y);
  if not (Control is THTMLSelectElement) or IsMenuList(Control) or (Target = nil) then Exit;
  Option := OptionAt(THTMLSelectElement(Control), Target);
  if (Option = nil) or (Held.Obj.Anchor = nil) or (OwnerSelect(Held.Obj.Anchor) <> Control) then Exit;
  if THTMLSelectElement(Control).IsMultiple then MarkTo(THTMLSelectElement(Control), Option)
  else if not Option.IsSelected then
  begin
    THTMLSelectElement(Control).SelectOption(Option, True);
    Option.IsDirty := True;
  end;
end;

procedure Release(Control: TElement);
begin
  Held.Obj.Direction := 0;
  if not Control.IsConnected then Exit;
  if (Control is THTMLInputElement) and (THTMLInputElement(Control).Kind = kRange) then
  begin
    if THTMLInputElement(Control).Value <> Held.Obj.Before then
      Control.DispatchEvent(TEvent.Create('change', True, False));
  end
  else if (Control is THTMLSelectElement) and not IsMenuList(Control) and
    (StateOfList(THTMLSelectElement(Control)) <> Held.Obj.Before) then FireInputAndChange(Control);
end;

{ --- choosing --- }

procedure ChooseOption(Select: THTMLSelectElement; Option: THTMLOptionElement);
begin
  if (Option = nil) or Option.IsSelected or not Select.IsConnected or (OwnerSelect(Option) <> Select) then Exit;
  Select.SelectOption(Option, True);
  Option.IsDirty := True;
  FireInputAndChange(Select);
end;

procedure ChooseValue(Input: THTMLInputElement; const Value: UnicodeString);
var
  Before: UnicodeString;
begin
  if not Input.IsConnected or not IsEnabled(Input) then Exit;
  Before := Input.Value;
  Input.SetValue(Value);
  if Input.Value <> Before then FireInputAndChange(Input);
end;

{ without spaces at its beginning, and in small letters }
function TextForTyping(Option: TElement): UnicodeString;
begin
  Result := Option.GetAttribute(TQualifiedName(kLabelAttr)).Text;
  if Result = '' then Result := Option.TextContent;
  Result := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Result));
end;

function OptionByTyping(Select: THTMLSelectElement; From: TElement; const Key: UnicodeString): THTMLOptionElement;
var
  Option, First: TElement;
  Wanted: UnicodeString;
  IsBehind: Boolean;
  I: SizeInt;
begin
  Result := nil;
  if (Length(Key) <> 1) or (Key < ' ') or (Key = ' ') and (Typed = '') then Exit;
  if PlatformMicros - TypedAt > kTypingTime then Typed := '';
  TypedAt := PlatformMicros;
  Typed := Typed + ToAsciiLowerString(Key);
  { the same letter again and again goes through all that begin with it }
  Wanted := Typed;
  for I := 2 to Length(Typed) do
    if Typed[I] <> Typed[1] then Wanted := '';
  if Wanted <> '' then Wanted := Typed[1] else Wanted := Typed;
  { one letter looks behind the option that is chosen, and more letters begin with that one }
  First := nil;
  IsBehind := False;
  Option := NextOption(Select, Select);
  while Option <> nil do
  begin
    if IsBehind or (Option = From) and (Length(Wanted) > 1) then
    begin
      IsBehind := True;
      if IsEnabled(Option) and (Copy(TextForTyping(Option), 1, Length(Wanted)) = Wanted) then
        Exit(THTMLOptionElement(Option));
    end;
    if (First = nil) and IsEnabled(Option) and (Copy(TextForTyping(Option), 1, Length(Wanted)) = Wanted) then
      First := Option;
    IsBehind := IsBehind or (Option = From);
    Option := NextOption(Option, Select);
  end;
  { then from the beginning }
  Result := THTMLOptionElement(First);
end;

function KeyInList(Select: THTMLSelectElement; const Key: UnicodeString; HasAlt: Boolean): Boolean;
var
  Option: THTMLOptionElement;
begin
  Result := False;
  if IsActuallyDisabled(Select) then Exit;
  if IsMenuList(Select) and ((Key = ' ') and (PlatformMicros - TypedAt > kTypingTime) or (Key = 'Enter') or
    (Key = 'F4') or HasAlt and ((Key = 'ArrowDown') or (Key = 'ArrowUp'))) then
    Exit(Assigned(OpensList) and OpensList(Select));
  if HasAlt then Exit;
  Option := OptionByTyping(Select, SelectedOption(Select), Key);
  if Option = nil then Exit;
  ChooseOption(Select, Option);
  if not IsMenuList(Select) then ScrollIntoView(Option, 'nearest', 'nearest');
  Result := True;
end;

procedure RegisterControlMouse;
begin
  Held.Obj := THeld.Create;
  PressesControl := Press;
  MovesControl := Move;
  ReleasesControl := Release;
  IsPickerClick := TakesClick;
  KeyForList := KeyInList;
end;

end.
