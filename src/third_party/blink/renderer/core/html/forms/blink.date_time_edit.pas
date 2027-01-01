{ blink.date_time_edit - the fields for month, day, year, hour and so on that an input for a date or a time consists of:
  what stands in each, which one has the focus, and what the keys do there. After Chromium 150's
  third_party/blink/renderer/core/html/forms/date_time_edit_element.cc, date_time_field_element.cc,
  date_time_numeric_field_element.cc, date_time_symbolic_field_element.cc and
  multiple_fields_temporal_input_type_view.cc.
  Copyright (C) 2012-2013 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The input has a value only when all of its fields have something in them and that is a date. Until then the numbers
  that were typed are only here, and the value is empty.

  What is different here:
  - In Chromium each field is an element that gets the focus itself. Here the input has it, and TDateTimeEdit knows
    which field it is for. blink.shadow_trees makes the elements anew after each change, from what is noted here;
  - the arrows go up and down in steps of one, whatever the attribute step says;
  - in the field for the month of an input of the kind month, the letters typed within a second are looked for at the
    beginning of the names. }
unit blink.date_time_edit;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.dom, blink.form_state;

type
  TDateField = (kYear, kMonth, kDay, kWeek, kHour, kMinute, kSecond, kMillisecond,
    { before noon 0, after noon 1 }
    kHalf);

  { What stands in each field, and -1 if nothing does. Hours are from 1 to 12. }
  TDateParts = array[TDateField] of LongInt;
  TDateFields = array of TDateField;

  TDateTimeEdit = class(TDateTimeEditBase)
  public
    Parts: TDateParts;
    { those that are there, from the left to the right }
    Fields: TDateFields;
    { which of them has the focus when the input has it }
    Current: LongInt;
    { the digits or letters that were typed into it, one after the other, and when the last one was }
    Typed: UnicodeString;
    TimeOfTyping: Int64;
    { the mouse has just been pressed on the picture that opens the calendar }
    IsOnPicker: Boolean;
    procedure ValueWasSet(Input: TElement); override;
    function HasSome: Boolean; override;
  end;

const
  kNamesOfMonths: array[1..12] of UnicodeString = ('January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December');

{ all -1 if Text is no right value for that kind }
function ReadDate(Kind: TInputType; const Text: UnicodeString): TDateParts;
{ the fields that an input has while these are in them }
function FieldsOfDate(Input: TElement; const Parts: TDateParts): TDateFields;
{ the highest number that a field can have }
function HighestOf(Input: TElement; Field: TDateField): LongInt;

{ is it an input with such fields? }
function HasDateFields(Element: TElement): Boolean;
{ of an input for which HasDateFields is true }
function DateEditOf(Input: TElement): TDateTimeEdit;
{ The field that many places further on gets the focus. False if there is none }
function MoveInDate(Input: THTMLInputElement; Distance: LongInt): Boolean;
procedure GoToField(Input: THTMLInputElement; Index: LongInt);
{ A key has gone down. False if it means nothing there }
function KeyInDate(Input: THTMLInputElement; const Key: UnicodeString; HasShift, HasAlt: Boolean): Boolean;
{ a letter or a digit }
procedure TypeInDate(Input: THTMLInputElement; const Text: UnicodeString);

implementation

uses
  Math, SysUtils, blaise.platform, blink.atomic_string, blink.date_components, blink.event, blink.html_parser_idioms,
  blink.qualified_name, blink.string_functions;

const
  { microseconds after which the letters of a month begin anew }
  kTypingTime = 1000000;
  { the last year that a Date of JavaScript can hold }
  kLastYear = 275760;

  kLowest: TDateParts = (1, 1, 1, 1, 1, 0, 0, 0, 0);
  kHighest: TDateParts = (kLastYear, 12, 31, 53, 12, 59, 59, 999, 1);

function AttributeOf(Element: TElement; Name: THTMLAttr): UnicodeString;
begin
  Result := Element.GetAttribute(TQualifiedName(Name));
end;

{ --- between the value and the fields --- }

{ The places of the digits are always the same, because Text has been checked: 2026-12-27T10:30:15.5. Only years can have
  more than four of them. }
function ReadDate(Kind: TInputType; const Text: UnicodeString): TDateParts;
var
  { by how many digits the year is longer than four }
  More: LongInt;

  function NumberAt(First, Count: LongInt): LongInt;
  begin
    Result := StrToIntDef(string(Copy(Text, First, Count)), 0);
  end;

  procedure ReadTime(First: LongInt);
  var
    Hour: LongInt;
    Rest: UnicodeString;
  begin
    Hour := NumberAt(First, 2);
    { From 24 hours to 12: 0 and 12 are both shown as 12. }
    Result[TDateField.kHour] := (Hour + 11) mod 12 + 1;
    Result[TDateField.kHalf] := Ord(Hour >= 12);
    Result[TDateField.kMinute] := NumberAt(First + 3, 2);
    Result[TDateField.kSecond] := NumberAt(First + 6, 2);
    Result[TDateField.kMillisecond] := 0;
    Rest := Copy(Text, First + 9, 3);
    if Rest = '' then Exit;
    { ".5" is half a second, which are 500 thousandths. }
    while Length(Rest) < 3 do Rest := Rest + '0';
    Result[TDateField.kMillisecond] := StrToIntDef(string(Rest), 0);
  end;

begin
  { This makes every field -1. }
  FillChar(Result, SizeOf(Result), $FF);
  if not IsTemporalValue(Kind, Text) then Exit;
  if Kind = kTime then
  begin
    ReadTime(1);
    Exit;
  end;
  More := Pos(UnicodeString('-'), Text) - 5;
  Result[TDateField.kYear] := NumberAt(1, 4 + More);
  if Kind = kWeek then Result[TDateField.kWeek] := NumberAt(7 + More, 2)
  else Result[TDateField.kMonth] := NumberAt(6 + More, 2);
  if Kind in [kDate, kDateTimeLocal] then Result[TDateField.kDay] := NumberAt(9 + More, 2);
  if Kind = kDateTimeLocal then ReadTime(12 + More);
end;

{ The other way round. Empty if a field is, or if there is no such date. }
function TextOfDate(Kind: TInputType; const Fields: TDateFields; const Parts: TDateParts): UnicodeString;
var
  Field: TDateField;
  P: TDateParts;

  { with that many digits at least }
  function Number(Which: TDateField; Digits: LongInt): UnicodeString;
  begin
    Result := UnicodeString(Format('%.*d', [Digits, P[Which]]));
  end;

  function Time: UnicodeString;
  begin
    P[TDateField.kHour] := P[TDateField.kHour] mod 12 + 12 * P[TDateField.kHalf];
    Result := Number(TDateField.kHour, 2) + ':' + Number(TDateField.kMinute, 2);
    { Seconds are only written if there are some. }
    if (P[TDateField.kSecond] > 0) or (P[TDateField.kMillisecond] > 0) then
      Result := Result + ':' + Number(TDateField.kSecond, 2);
    if P[TDateField.kMillisecond] > 0 then Result := Result + '.' + Number(TDateField.kMillisecond, 3);
  end;

begin
  Result := '';
  P := Parts;
  for Field in Fields do
    if P[Field] < 0 then Exit;
  case Kind of
    kTime: Result := Time;
    kMonth: Result := Number(TDateField.kYear, 4) + '-' + Number(TDateField.kMonth, 2);
    kWeek: Result := Number(TDateField.kYear, 4) + '-W' + Number(TDateField.kWeek, 2);
  else
    Result := Number(TDateField.kYear, 4) + '-' + Number(TDateField.kMonth, 2) + '-' + Number(TDateField.kDay, 2);
    if Kind = kDateTimeLocal then Result := Result + 'T' + Time;
  end;
  { such as the 30th of February }
  if not IsTemporalValue(Kind, Result) then Result := '';
end;

{ In the order of the United States: month, day, year. }
function FieldsOfDate(Input: TElement; const Parts: TDateParts): TDateFields;

  procedure Add(Field: TDateField);
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Field;
  end;

  procedure AddTime;
  var
    Lowest: TDateParts;
    Step: Double;
    Text: UnicodeString;
    HasSeconds, HasMilliseconds: Boolean;
  begin
    Lowest := ReadDate(GetInputType(Input), AttributeOf(Input, kMinAttr));
    { by how much it goes up and down }
    Text := AttributeOf(Input, kStepAttr);
    if not ParseNumber(Text, Step) or (Step <= 0) or EqualIgnoringAsciiCase(Text, 'any') then Step := 60;
    { Seconds are shown only if somebody could need them: when the value has some, or the step is no whole number of
      minutes. The same goes for their thousandths. }
    Step := Max(1.0, Floor(Step * 1000 + 0.5));
    HasMilliseconds := (Parts[TDateField.kMillisecond] > 0) or (Lowest[TDateField.kMillisecond] > 0) or
      (Frac(Step / 1000) <> 0);
    HasSeconds := HasMilliseconds or (Parts[TDateField.kSecond] > 0) or (Lowest[TDateField.kSecond] > 0) or
      (Frac(Step / 60000) <> 0);
    Add(TDateField.kHour);
    Add(TDateField.kMinute);
    if HasSeconds then Add(TDateField.kSecond);
    if HasMilliseconds then Add(TDateField.kMillisecond);
    Add(TDateField.kHalf);
  end;

begin
  Result := nil;
  case GetInputType(Input) of
    kDate, kDateTimeLocal:
    begin
      Add(TDateField.kMonth);
      Add(TDateField.kDay);
      Add(TDateField.kYear);
    end;
    kMonth:
    begin
      Add(TDateField.kMonth);
      Add(TDateField.kYear);
    end;
    kWeek:
    begin
      Add(TDateField.kWeek);
      Add(TDateField.kYear);
    end;
  end;
  if GetInputType(Input) in [kTime, kDateTimeLocal] then AddTime;
end;

function HighestOf(Input: TElement; Field: TDateField): LongInt;
begin
  Result := kHighest[Field];
  if Field <> TDateField.kYear then Exit;
  Result := ReadDate(GetInputType(Input), AttributeOf(Input, kMaxAttr))[TDateField.kYear];
  if Result < 0 then Result := kLastYear;
end;

{ --- the fields of one input --- }

{ A script has given the input a value, or its form was reset. }
procedure TDateTimeEdit.ValueWasSet(Input: TElement);
begin
  Parts := ReadDate(GetInputType(Input), ControlValue(Input));
  Fields := FieldsOfDate(Input, Parts);
  Typed := '';
  Current := Min(Current, High(Fields));
end;

function TDateTimeEdit.HasSome: Boolean;
var
  Field: TDateField;
begin
  Result := False;
  for Field in Fields do
    if Parts[Field] >= 0 then Result := True;
end;

function HasDateFields(Element: TElement): Boolean;
begin
  Result := (Element is THTMLInputElement) and 
    (THTMLInputElement(Element).Kind in [kDate, kMonth, kWeek, kTime, kDateTimeLocal]);
end;

function DateEditOf(Input: TElement): TDateTimeEdit;
begin
  if THTMLInputElement(Input).DateEdit = nil then
  begin
    Result := TDateTimeEdit.Create;
    THTMLInputElement(Input).DateEdit := Result;
    Result.ValueWasSet(Input);
  end;
  Result := TDateTimeEdit(THTMLInputElement(Input).DateEdit);
end;

procedure GoToField(Input: THTMLInputElement; Index: LongInt);
var
  Edit: TDateTimeEdit;
begin
  Edit := DateEditOf(Input);
  Edit.Typed := '';
  Edit.Current := EnsureRange(Index, 0, High(Edit.Fields));
  { it is shown in another colour }
  Input.NoteChange;
end;

function MoveInDate(Input: THTMLInputElement; Distance: LongInt): Boolean;
var
  Edit: TDateTimeEdit;
begin
  Edit := DateEditOf(Input);
  Result := (Edit.Current + Distance >= 0) and (Edit.Current + Distance <= High(Edit.Fields));
  if Result then GoToField(Input, Edit.Current + Distance);
end;

{ Somebody has written that number into the field with the focus; -1 takes it away. The page hears of it only if the
  value of the whole input is another one now. The event change comes when the input loses the focus. }
procedure PutNumber(Input: THTMLInputElement; Number: LongInt);
var
  Edit: TDateTimeEdit;
  Text: UnicodeString;
begin
  Edit := DateEditOf(Input);
  Edit.Parts[Edit.Fields[Edit.Current]] := Number;
  Text := TextOfDate(Input.Kind, Edit.Fields, Edit.Parts);
  if Text = Input.Value then
  begin
    Input.NoteChange;
    Exit;
  end;
  Input.SetTyped(Text);
  Input.IsTyped := True;
  Input.DispatchEvent(TEvent.Create('input', True, False, True));
end;

function CanChange(Input: THTMLInputElement): Boolean;
begin
  Result := not IsActuallyDisabled(Input) and not Input.HasAttribute(TQualifiedName(kReadonlyAttr));
end;

{ One up or one down; behind the last comes the first. An empty year begins with this one. }
procedure Step(Input: THTMLInputElement; By: LongInt);
var
  Edit: TDateTimeEdit;
  Field: TDateField;
  Number, Highest: LongInt;
begin
  Edit := DateEditOf(Input);
  Field := Edit.Fields[Edit.Current];
  Highest := HighestOf(Input, Field);
  Number := Edit.Parts[Field];
  if Number >= 0 then Number := Number + By
  else if Field = TDateField.kYear then
    Number := StrToIntDef(string(Copy(DateKindText(TDateKind.kDate, PlatformTimeOfDay div 1000), 1, 4)), 1)
  else if By > 0 then Number := kLowest[Field]
  else Number := Highest;
  if Number > Highest then Number := kLowest[Field]
  else if Number < kLowest[Field] then Number := Highest;
  Edit.Typed := '';
  PutNumber(Input, Number);
end;

function KeyInDate(Input: THTMLInputElement; const Key: UnicodeString; HasShift, HasAlt: Boolean): Boolean;
begin
  Result := True;
  if Key = 'Tab' then
  begin
    if HasShift then Exit(MoveInDate(Input, -1)) else Exit(MoveInDate(Input, 1));
  end;
  if IsActuallyDisabled(Input) then Exit(False);
  if (Key = 'F4') or HasAlt and (Key = 'ArrowDown') then
  begin
    if CanChange(Input) and (Input.Kind = kDate) and Assigned(OpensPicker) then OpensPicker(Input);
    Exit;
  end;
  if HasAlt then Exit(False);
  if Key = 'ArrowLeft' then MoveInDate(Input, -1)
  else if Key = 'ArrowRight' then MoveInDate(Input, 1)
  else if (Key = 'ArrowUp') or (Key = 'ArrowDown') or (Key = 'Backspace') or (Key = 'Delete') then
  begin
    if not CanChange(Input) then Exit;
    if Key = 'ArrowUp' then Step(Input, 1)
    else if Key = 'ArrowDown' then Step(Input, -1)
    else
    begin
      DateEditOf(Input).Typed := '';
      PutNumber(Input, -1);
    end;
  end
  else Result := False;
end;

{ The digits of a number are gathered. When there can be no further one, the next field has the focus: after 12 for a
  month, but also after 4, as there is no month 40. }
procedure TypeDigit(Input: THTMLInputElement; Edit: TDateTimeEdit; Digit: WideChar);
var
  Field: TDateField;
  Most, Number, Highest: LongInt;
begin
  Field := Edit.Fields[Edit.Current];
  Highest := HighestOf(Input, Field);
  Most := Length(IntToStr(Highest));
  if Field = TDateField.kYear then Most := Max(Most, 4);
  { a further digit pushes the first one out }
  if Length(Edit.Typed) >= Most then Edit.Typed := Copy(Edit.Typed, Length(Edit.Typed) - Most + 2, Most - 1);
  Edit.Typed := Edit.Typed + Digit;
  Number := StrToIntDef(string(Edit.Typed), 0);
  if Number < kLowest[Field] then PutNumber(Input, -1)
  else PutNumber(Input, Min(Number, kHighest[Field]));
  if (Length(Edit.Typed) >= Most) or (Number * 10 > Highest) then MoveInDate(Input, 1);
end;

procedure TypeInDate(Input: THTMLInputElement; const Text: UnicodeString);
var
  Edit: TDateTimeEdit;
  Letter: UnicodeString;
  Now: Int64;
  I: LongInt;
begin
  if not CanChange(Input) or (Text = '') then Exit;
  Edit := DateEditOf(Input);
  if Text = ' ' then
  begin
    KeyInDate(Input, 'F4', False, False);
    Exit;
  end;
  Letter := ToAsciiLowerString(Text);
  if Edit.Fields[Edit.Current] = TDateField.kHalf then
  begin
    if Letter = 'a' then PutNumber(Input, 0)
    else if Letter = 'p' then PutNumber(Input, 1);
    Exit;
  end;
  if (Input.Kind = kMonth) and (Edit.Fields[Edit.Current] = TDateField.kMonth) and
    not ((Text[1] >= '0') and (Text[1] <= '9')) then
  begin
    Now := PlatformTimeOfDay;
    if Now - Edit.TimeOfTyping > kTypingTime then Edit.Typed := '';
    Edit.TimeOfTyping := Now;
    Edit.Typed := Edit.Typed + Letter;
    for I := 1 to 12 do
      if Copy(ToAsciiLowerString(kNamesOfMonths[I]), 1, Length(Edit.Typed)) = Edit.Typed then
      begin
        PutNumber(Input, I);
        Exit;
      end;
    { no month begins like that: perhaps it is a new word }
    Edit.Typed := '';
    Exit;
  end;
  if (Length(Text) = 1) and (Text[1] >= '0') and (Text[1] <= '9') then TypeDigit(Input, Edit, Text[1]);
end;

end.
