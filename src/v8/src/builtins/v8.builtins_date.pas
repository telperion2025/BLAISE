{ v8.builtins_date - Date. After Chromium 150's v8/src/builtins/builtins-date.cc and builtins-date-gen.cc. Copyright
  2016 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the methods that set something share one function. }
unit v8.builtins_date;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses v8.objects;

procedure InstallDate;
{ the time that a Date holds, in ms, or NaN }
function DateValue(V: TTagged): Double; inline;

implementation

uses
  v8.builtins, v8.contexts, v8.date, v8.dictionary, v8.execution, v8.install, v8.isolate, v8.js_date_time_format,
    v8.js_objects,
  v8.message_template,
  v8.messages, v8.object_, v8.roots, v8.string_;

{ A date is nothing but the milliseconds since the beginning of 1970 in UTC, or NaN if it is no date. }
function DateValue(V: TTagged): Double; inline;
begin
  Result := NumberValue(PJSPrimitiveWrapper(At(V)).Value);
end;

function SetDateValue(V: TTagged; Time: Double): TTagged;
begin
  Result := NewNumber(Time);
  PJSPrimitiveWrapper(At(V)).Value := Result;
end;

{ Time is what the clock shows }
function LocalToUtc(Time: Double): Double;
begin
  if Abs(Time) <= kMaxTimeBeforeUtcInMs then
    Result := ToUtc(Trunc(Time))
  else
    Result := NumberValue(NaNValue);
end;

{ --- the constructor --- }

{  }
function TimeOfArguments(const A: TArguments): Double;
var
  { what is missing }
  Parts: array[0..6] of Double;
  I: LongInt;
  Year: Double;
begin
  Parts[0] := NumberValue(NaNValue);
  { Without a day it is the first one; all else that is missing is 0. }
  for I := 1 to 6 do
    Parts[I] := Ord(I = 2);
  for I := 0 to 6 do
    if I < A.Count then
      Parts[I] := ToNumberValue(A[I]);
  Year := Parts[0];
  if not IsNaN(Year) then
  begin
    Year := DoubleToInteger(Year);
    { As the first browsers had it: 95 stands for 1995. }
    if (Year >= 0) and (Year <= 99) then
      Parts[0] := 1900 + Year;
  end;
  Result := MakeDate(MakeDay(Parts[0], Parts[1], Parts[2]), MakeTime(Parts[3], Parts[4], Parts[5], Parts[6]));
end;

{  }
function DateConstructor(const A: TArguments): TTagged;
var
  Time: Double;
  Value: TTagged;
begin
  { Date() without new gives a text, whatever is between the brackets. }
  if not A.IsConstructCall then
    Exit(DateToString(CurrentTime, TDateText.kLocalDateAndTime));
  if A.Count = 0 then
    Time := CurrentTime
  else if A.Count > 1 then
    Time := LocalToUtc(TimeOfArguments(A))
  else if HasType(A[0], TInstanceType.JS_DATE) then
    Time := DateValue(A[0])
  else
  begin
    { A text is read as a date, and everything else is taken for milliseconds. }
    Value := ToPrimitive(A[0]);
    if IsString(Value) then
      Time := ParseDateTime(Value)
    else
      Time := ToNumberValue(Value);
  end;
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  SetDateValue(Result, TimeClip(Time));
end;

function DateNow(const A: TArguments): TTagged;
begin
  Result := NewNumber(CurrentTime);
end;

function DateParse(const A: TArguments): TTagged;
begin
  Result := NewNumber(ParseDateTime(ToString(A[0])));
end;

{ The same numbers as for the constructor, but not in local time. }
function DateUtc(const A: TArguments): TTagged;
begin
  Result := NewNumber(TimeClip(TimeOfArguments(A)));
end;

{ --- setting --- }

type
  { in the order of a date }
  TPart = (kYear, kMonth, kDay, kHour, kMinute, kSecond, kMillisecond);

{ All methods that set something: they break the date down, replace some parts, and put it together again. A month of 13
  or a day of 0 goes over into the next or the last one. }
function SetParts(const A: TArguments; Method: PAnsiChar; IsUtc: Boolean; First: TPart; MaxCount: LongInt;
  IsShortYear: Boolean = False): TTagged;
var
  Time: Double;
  Values: array[0..3] of Double;
  Parts: array[TPart] of Double;
  D: TDateFields;
  I, Count: LongInt;
  Shown: Int64;
begin
  if not HasType(A.Receiver, TInstanceType.JS_DATE) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
  Time := DateValue(A.Receiver);
  Values[0] := ToNumberValue(A[0]);
  { The argument may be an object whose valueOf() changes this very date. For the year the standard reads the date after
    it, and for all others before. }
  if First = TPart.kYear then
    Time := DateValue(A.Receiver);
  Count := 1;
  while (Count < A.Count) and (Count < MaxCount) do
  begin
    Values[Count] := ToNumberValue(A[Count]);
    Inc(Count);
  end;
  if IsNaN(Time) then
  begin
    { What is no date can only become one by setting its year. }
    if First <> TPart.kYear then
      Exit(NaNValue);
    FillChar(D, SizeOf(D), 0);
    D.Day := 1;
  end
  else
  begin
    Shown := Trunc(Time);
    if not IsUtc then
      Shown := ToLocal(Shown);
    D := BreakDownTime(Shown);
  end;
  Parts[TPart.kYear] := D.Year;
  Parts[TPart.kMonth] := D.Month;
  Parts[TPart.kDay] := D.Day;
  Parts[TPart.kHour] := D.Hour;
  Parts[TPart.kMinute] := D.Minute;
  Parts[TPart.kSecond] := D.Second;
  Parts[TPart.kMillisecond] := D.Millisecond;
  for I := 0 to Count - 1 do
    Parts[TPart(Ord(First) + I)] := Values[I];
  if IsShortYear and not IsNaN(Values[0]) and (DoubleToInteger(Values[0]) >= 0) and
    (DoubleToInteger(Values[0]) <= 99) then
    Parts[TPart.kYear] := 1900 + DoubleToInteger(Values[0]);
  Time := MakeDate(MakeDay(Parts[TPart.kYear], Parts[TPart.kMonth], Parts[TPart.kDay]), MakeTime(Parts[TPart.kHour],
    Parts[TPart.kMinute], Parts[TPart.kSecond], Parts[TPart.kMillisecond]));
  if not IsUtc then
    Time := LocalToUtc(Time);
  Result := SetDateValue(A.Receiver, TimeClip(Time));
end;

function DateSetDate(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setDate', False, TPart.kDay, 1);
end;

function DateSetFullYear(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setFullYear', False, TPart.kYear, 3);
end;

function DateSetHours(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setHours', False, TPart.kHour, 4);
end;

function DateSetMilliseconds(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setMilliseconds', False, TPart.kMillisecond, 1);
end;

function DateSetMinutes(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setMinutes', False, TPart.kMinute, 3);
end;

function DateSetMonth(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setMonth', False, TPart.kMonth, 2);
end;

function DateSetSeconds(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setSeconds', False, TPart.kSecond, 2);
end;

function DateSetUtcDate(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCDate', True, TPart.kDay, 1);
end;

function DateSetUtcFullYear(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCFullYear', True, TPart.kYear, 3);
end;

function DateSetUtcHours(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCHours', True, TPart.kHour, 4);
end;

function DateSetUtcMilliseconds(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCMilliseconds', True, TPart.kMillisecond, 1);
end;

function DateSetUtcMinutes(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCMinutes', True, TPart.kMinute, 3);
end;

function DateSetUtcMonth(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCMonth', True, TPart.kMonth, 2);
end;

function DateSetUtcSeconds(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setUTCSeconds', True, TPart.kSecond, 2);
end;

function DateSetYear(const A: TArguments): TTagged;
begin
  Result := SetParts(A, 'Date.prototype.setYear', False, TPart.kYear, 1, True);
end;

procedure CheckThis(const A: TArguments; Method: PAnsiChar); inline;
begin
  if not HasType(A.Receiver, TInstanceType.JS_DATE) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), A.Receiver);
end;

function DateSetTime(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.setTime');
  Result := SetDateValue(A.Receiver, TimeClip(ToNumberValue(A[0])));
end;

{ --- getting --- }

type
  TField = (kYear, kMonth, kDay, kWeekday, kHour, kMinute, kSecond, kMillisecond, kShortYear);

{ All methods that get something. }
function GetField(const A: TArguments; Field: TField; IsUtc: Boolean): TTagged;
var
  Time: Double;
  Shown: Int64;
  D: TDateFields;
  Value: LongInt;
begin
  if not HasType(A.Receiver, TInstanceType.JS_DATE) then
    ThrowTypeError(TMessageTemplate.kNotDateObject);
  Time := DateValue(A.Receiver);
  if IsNaN(Time) then
    Exit(NaNValue);
  Shown := Trunc(Time);
  if not IsUtc then
    Shown := ToLocal(Shown);
  D := BreakDownTime(Shown);
  case Field of
    TField.kYear: Value := D.Year;
    TField.kMonth: Value := D.Month;
    TField.kDay: Value := D.Day;
    TField.kWeekday: Value := D.Weekday;
    TField.kHour: Value := D.Hour;
    TField.kMinute: Value := D.Minute;
    TField.kSecond: Value := D.Second;
    TField.kMillisecond: Value := D.Millisecond;
  else
    Value := D.Year - 1900;
  end;
  Result := Smi(Value);
end;

function DateGetDate(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kDay, False);
end;

function DateGetDay(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kWeekday, False);
end;

function DateGetFullYear(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kYear, False);
end;

function DateGetHours(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kHour, False);
end;

function DateGetMilliseconds(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMillisecond, False);
end;

function DateGetMinutes(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMinute, False);
end;

function DateGetMonth(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMonth, False);
end;

function DateGetSeconds(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kSecond, False);
end;

function DateGetUtcDate(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kDay, True);
end;

function DateGetUtcDay(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kWeekday, True);
end;

function DateGetUtcFullYear(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kYear, True);
end;

function DateGetUtcHours(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kHour, True);
end;

function DateGetUtcMilliseconds(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMillisecond, True);
end;

function DateGetUtcMinutes(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMinute, True);
end;

function DateGetUtcMonth(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kMonth, True);
end;

function DateGetUtcSeconds(const A: TArguments): TTagged;
begin
  Result := GetField(A, TField.kSecond, True);
end;

function DateGetYear(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.getYear');
  Result := GetField(A, TField.kShortYear, False);
end;

function DateGetTime(const A: TArguments): TTagged;
begin
  if not HasType(A.Receiver, TInstanceType.JS_DATE) then
    ThrowTypeError(TMessageTemplate.kNotDateObject);
  Result := PJSPrimitiveWrapper(At(A.Receiver)).Value;
end;

{ In minutes, and positive to the west of Greenwich. }
function DateGetTimezoneOffset(const A: TArguments): TTagged;
var
  Time: Int64;
begin
  Result := DateGetTime(A);
  if IsNaN(NumberValue(Result)) then
    Exit;
  Time := Trunc(NumberValue(Result));
  Result := Smi((Time - ToLocal(Time)) div 60000);
end;

{ --- texts --- }

function DateToString_(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toString');
  Result := DateToString(DateValue(A.Receiver), TDateText.kLocalDateAndTime);
end;

function DateToDateString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toDateString');
  Result := DateToString(DateValue(A.Receiver), TDateText.kLocalDate);
end;

function DateToTimeString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toTimeString');
  Result := DateToString(DateValue(A.Receiver), TDateText.kLocalTime);
end;

function DateToIsoString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toISOString');
  if IsNaN(DateValue(A.Receiver)) then
    ThrowRangeError(TMessageTemplate.kInvalidTimeValue);
  Result := DateToString(DateValue(A.Receiver), TDateText.kIsoDateAndTime);
end;

function DateToUtcString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toUTCString');
  Result := DateToString(DateValue(A.Receiver), TDateText.kUtcDateAndTime);
end;

function DateToLocaleString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toLocaleString');
  Result := DateToLocaleText(DateValue(A.Receiver), A[0], A[1], TDateParts.kAny, TDateParts.kAny,
    'Date.prototype.toLocaleString');
end;

function DateToLocaleDateString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toLocaleDateString');
  Result := DateToLocaleText(DateValue(A.Receiver), A[0], A[1], TDateParts.kDate, TDateParts.kDate,
    'Date.prototype.toLocaleDateString');
end;

function DateToLocaleTimeString(const A: TArguments): TTagged;
begin
  CheckThis(A, 'Date.prototype.toLocaleTimeString');
  Result := DateToLocaleText(DateValue(A.Receiver), A[0], A[1], TDateParts.kTime, TDateParts.kTime,
    'Date.prototype.toLocaleTimeString');
end;

{ It works for any object with a toISOString. }
function DateToJson(const A: TArguments): TTagged;
var
  V, Name, F: TTagged;
begin
  V := ToObject(A.Receiver);
  Result := ToPrimitive(V, TPrimitiveHint.kNumber);
  if IsNumber(Result) and not IsFinite(NumberValue(Result)) then
    Exit(NullValue);
  Name := InternalizeAscii('toISOString');
  F := GetV(V, KeyOfName(Name));
  if not IsCallable(F) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, Name);
  Result := Call(F, V);
end;

{ Dates are the only objects for which + means putting texts together: "default" is a string here. }
function DateToPrimitive(const A: TArguments): TTagged;
var
  Hint: TTagged;
begin
  Hint := A[0];
  if not IsReceiver(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('Date.prototype [ @@toPrimitive ]'),
      A.Receiver);
  if IsString(Hint) then
  begin
    if StringEquals(Hint, AsciiString('number')) then
      Exit(OrdinaryToPrimitive(A.Receiver, TPrimitiveHint.kNumber));
    if StringEquals(Hint, AsciiString('default')) or StringEquals(Hint, AsciiString('string')) then
      Exit(OrdinaryToPrimitive(A.Receiver, TPrimitiveHint.kString));
  end;
  ThrowTypeError(TMessageTemplate.kInvalidHint, Hint);
  Result := UndefinedValue;
end;

procedure InstallDate;
var
  P, F, ToUtcString: TTagged;
begin
  P := NewPlainObject;
  F := InstallConstructor(Global, 'Date', DateConstructor, 7, P, TInstanceType.JS_DATE, SizeOf(TJSPrimitiveWrapper));
  SetNative(TNativeSlot.sDateFunction, F);
  InstallFunction(F, 'now', DateNow, 0);
  InstallFunction(F, 'parse', DateParse, 1);
  InstallFunction(F, 'UTC', DateUtc, 7);
  InstallFunction(P, 'toString', DateToString_, 0);
  InstallFunction(P, 'toDateString', DateToDateString, 0);
  InstallFunction(P, 'toTimeString', DateToTimeString, 0);
  InstallFunction(P, 'toISOString', DateToIsoString, 0);
  ToUtcString := InstallFunction(P, 'toUTCString', DateToUtcString, 0);
  InstallValue(P, 'toGMTString', ToUtcString);
  InstallFunction(P, 'getDate', DateGetDate, 0);
  InstallFunction(P, 'setDate', DateSetDate, 1);
  InstallFunction(P, 'getDay', DateGetDay, 0);
  InstallFunction(P, 'getFullYear', DateGetFullYear, 0);
  InstallFunction(P, 'setFullYear', DateSetFullYear, 3);
  InstallFunction(P, 'getHours', DateGetHours, 0);
  InstallFunction(P, 'setHours', DateSetHours, 4);
  InstallFunction(P, 'getMilliseconds', DateGetMilliseconds, 0);
  InstallFunction(P, 'setMilliseconds', DateSetMilliseconds, 1);
  InstallFunction(P, 'getMinutes', DateGetMinutes, 0);
  InstallFunction(P, 'setMinutes', DateSetMinutes, 3);
  InstallFunction(P, 'getMonth', DateGetMonth, 0);
  InstallFunction(P, 'setMonth', DateSetMonth, 2);
  InstallFunction(P, 'getSeconds', DateGetSeconds, 0);
  InstallFunction(P, 'setSeconds', DateSetSeconds, 2);
  InstallFunction(P, 'getTime', DateGetTime, 0);
  InstallFunction(P, 'setTime', DateSetTime, 1);
  InstallFunction(P, 'getTimezoneOffset', DateGetTimezoneOffset, 0);
  InstallFunction(P, 'getUTCDate', DateGetUtcDate, 0);
  InstallFunction(P, 'setUTCDate', DateSetUtcDate, 1);
  InstallFunction(P, 'getUTCDay', DateGetUtcDay, 0);
  InstallFunction(P, 'getUTCFullYear', DateGetUtcFullYear, 0);
  InstallFunction(P, 'setUTCFullYear', DateSetUtcFullYear, 3);
  InstallFunction(P, 'getUTCHours', DateGetUtcHours, 0);
  InstallFunction(P, 'setUTCHours', DateSetUtcHours, 4);
  InstallFunction(P, 'getUTCMilliseconds', DateGetUtcMilliseconds, 0);
  InstallFunction(P, 'setUTCMilliseconds', DateSetUtcMilliseconds, 1);
  InstallFunction(P, 'getUTCMinutes', DateGetUtcMinutes, 0);
  InstallFunction(P, 'setUTCMinutes', DateSetUtcMinutes, 3);
  InstallFunction(P, 'getUTCMonth', DateGetUtcMonth, 0);
  InstallFunction(P, 'setUTCMonth', DateSetUtcMonth, 2);
  InstallFunction(P, 'getUTCSeconds', DateGetUtcSeconds, 0);
  InstallFunction(P, 'setUTCSeconds', DateSetUtcSeconds, 2);
  InstallFunction(P, 'valueOf', DateGetTime, 0);
  InstallFunction(P, 'getYear', DateGetYear, 0);
  InstallFunction(P, 'setYear', DateSetYear, 1);
  InstallFunction(P, 'toJSON', DateToJson, 1);
  InstallFunction(P, 'toLocaleString', DateToLocaleString, 0);
  InstallFunction(P, 'toLocaleDateString', DateToLocaleDateString, 0);
  InstallFunction(P, 'toLocaleTimeString', DateToLocaleTimeString, 0);
  InstallFunction(P, Sym[yToPrimitive], '[Symbol.toPrimitive]', DateToPrimitive, 1, kReadOnly or kDontEnum);
end;

end.
