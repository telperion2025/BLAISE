{ v8.option_utils - reading the objects with options that Temporal and Intl take. After Chromium 150's
  v8/src/objects/option-utils.h and .cc. Copyright 2021 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt.
  What is different here: a string that is one of several is given as its number among them. }
unit v8.option_utils;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { instead of the number of a value if there is none }
  kRequired = -1;

{ an empty one for undefined }
function GetOptionsObject(Options: TTagged): TTagged;
function CoerceOptionsToObject(Options: TTagged): TTagged;
function GetOption(Options: TTagged; Name: PAnsiChar): TTagged;
{ a string, or undefined }
function GetStringOption(Options: TTagged; Name: PAnsiChar): TTagged; overload;
{ which of these it is. Method is for the message if it is none of them }
function GetStringOption(Options: TTagged; Name, Method: PAnsiChar; const Values: array of PAnsiChar;
  Default_: LongInt): LongInt; overload;
{ -1 if it is undefined, or 0 or 1 }
function GetBoolOption(Options: TTagged; Name: PAnsiChar): LongInt;
function DefaultNumberOption(Value: TTagged; Min, Max, Fallback: LongInt; Name: PAnsiChar): LongInt;
function GetNumberOption(Options: TTagged; Name: PAnsiChar; Min, Max, Fallback: LongInt): LongInt;
{ the number of one of these strings, or -1 }
function IndexOfString(V: TTagged; const Values: array of PAnsiChar): LongInt;
function StringIs(V: TTagged; Text: PAnsiChar): Boolean;

implementation

uses
  v8.isolate, v8.js_objects, v8.message_template, v8.object_, v8.roots, v8.string_;

function StringIs(V: TTagged; Text: PAnsiChar): Boolean;
var
  C: TChars;
  I: LongInt;
begin
  C := Chars(V);
  I := 0;
  while (I < C.Length) and (Text[I] <> #0) do
  begin
    if CharAt(C, I) <> Ord(Text[I]) then
      Exit(False);
    Inc(I);
  end;
  Result := (I = C.Length) and (Text[I] = #0);
end;

function IndexOfString(V: TTagged; const Values: array of PAnsiChar): LongInt;
begin
  for Result := 0 to High(Values) do
    if StringIs(V, Values[Result]) then
      Exit;
  Result := -1;
end;

function GetOptionsObject(Options: TTagged): TTagged;
begin
  if Options = UndefinedValue then
    Exit(NewObjectWithPrototype(NullValue));
  if not IsReceiver(Options) then
    ThrowTypeError(TMessageTemplate.kInvalidArgument);
  Result := Options;
end;

function CoerceOptionsToObject(Options: TTagged): TTagged;
begin
  if Options = UndefinedValue then
    Exit(NewObjectWithPrototype(NullValue));
  Result := ToObject(Options);
end;

function GetOption(Options: TTagged; Name: PAnsiChar): TTagged;
begin
  Result := GetProperty(Options, InternalizeAscii(Name));
end;

function GetStringOption(Options: TTagged; Name: PAnsiChar): TTagged;
begin
  Result := GetOption(Options, Name);
  if Result <> UndefinedValue then
    Result := ToString(Result);
end;

function GetStringOption(Options: TTagged; Name, Method: PAnsiChar; const Values: array of PAnsiChar;
  Default_: LongInt): LongInt;
var
  V: TTagged;
begin
  V := GetStringOption(Options, Name);
  if V = UndefinedValue then
  begin
    if Default_ <> kRequired then
      Exit(Default_);
    V := Str[sUndefined];
  end
  else
  begin
    Result := IndexOfString(V, Values);
    if Result >= 0 then
      Exit;
  end;
  ThrowRangeError(TMessageTemplate.kValueOutOfRange, V, AsciiString(Method), InternalizeAscii(Name));
  Result := 0;
end;

function GetBoolOption(Options: TTagged; Name: PAnsiChar): LongInt;
var
  V: TTagged;
begin
  V := GetOption(Options, Name);
  if V = UndefinedValue then
    Result := -1
  else
    Result := Ord(ToBoolean(V));
end;

function DefaultNumberOption(Value: TTagged; Min, Max, Fallback: LongInt; Name: PAnsiChar): LongInt;
var
  Number: Double;
begin
  if Value = UndefinedValue then
    Exit(Fallback);
  Number := ToNumberValue(Value);
  if IsNaN(Number) or (Number < Min) or (Number > Max) then
    ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, InternalizeAscii(Name));
  Result := Trunc(Number);
  if Result > Number then
    Dec(Result);
end;

function GetNumberOption(Options: TTagged; Name: PAnsiChar; Min, Max, Fallback: LongInt): LongInt;
begin
  Result := DefaultNumberOption(GetOption(Options, Name), Min, Max, Fallback, Name);
end;

end.
