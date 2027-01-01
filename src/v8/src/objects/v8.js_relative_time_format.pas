{ v8.js_relative_time_format - Intl.RelativeTimeFormat: how long ago something was, or when it will be. After Chromium
  150's v8/src/objects/js-relative-time-format.cc. Copyright 2018 the V8 project authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.js_relative_time_format;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.builtins, v8.objects;

function RelativeTimeFormatConstructor(const A: TArguments): TTagged;
function RelativeTimeFormatResolvedOptions(const A: TArguments): TTagged;
function RelativeTimeFormatFormat(const A: TArguments): TTagged;
function RelativeTimeFormatFormatToParts(const A: TArguments): TTagged;

implementation

uses
  icu.decimal_quantity, icu.number_format, icu.reldatefmt, Math, v8.contexts, v8.intl_objects, v8.isolate,
  v8.js_number_format, v8.js_objects, v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.RelativeTimeFormat';
  kStyles: array[0..2] of PAnsiChar = ('long', 'short', 'narrow');
  kNumeric: array[Boolean] of PAnsiChar = ('always', 'auto');

type
  PRelativeTimeData = ^TRelativeTimeData;
  TRelativeTimeData = record
    { its header is that of the whole }
    Number: TNumberFormatData;
    Style: TRelativeStyle;
    { yesterday instead of 1 day ago }
    UsesWords: Boolean;
  end;

function RelativeTimeFormatConstructor(const A: TArguments): TTagged;
var
  Map, Requested, Options: TTagged;
  D: TRelativeTimeData;
  Plain: TNumberFormatData;
  Numbers: TIntlWord;
  R: TResolvedLocale;
begin
  Map := MapForNew(A, kName, True);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := CoerceOptionsToObject(A[1], kName);
  ReadLocaleMatcher(Options, kName);
  GetWordOption(Options, 'numberingSystem', Numbers);
  ResolveNumbers(Requested, Numbers, TIntlKind.kRelativeTimeFormat, R, D.Number);
  { numbers are written as ICU does it without any wishes, which rounds 0.5 to 0 }
  SetPlainNumber(D.Number.Header.DataName, D.Number.NumberingSystem, Plain);
  Plain.Header := D.Number.Header;
  Plain.Digits.Rounding := Ord(TRounding.kHalfEven);
  D.Number := Plain;
  D.Style := TRelativeStyle(GetStringOption(Options, 'style', kName, kStyles, 0));
  D.UsesWords := GetStringOption(Options, 'numeric', kName, kNumeric, 0) = 1;
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

function RelativeTimeFormatResolvedOptions(const A: TArguments): TTagged;
var
  D: PRelativeTimeData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kRelativeTimeFormat, 'Intl.RelativeTimeFormat.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Number.Header.Locale);
  AddText(Result, 'style', kStyles[Ord(D.Style)]);
  AddText(Result, 'numeric', kNumeric[D.UsesWords]);
  AddText(Result, 'numberingSystem', D.Number.NumberingSystem);
end;

{ days as well as day }
function UnitOf(V: TTagged; out U: TTimeUnit): Boolean;
var
  Unit_: TTimeUnit;
  Name: RawByteString;
begin
  Name := ToUtf8(V);
  for Unit_ := Low(TTimeUnit) to High(TTimeUnit) do
    if (Name = kTimeUnitNames[Unit_]) or (Name = kTimeUnitNames[Unit_] + 's') then
    begin
      U := Unit_;
      Exit(True);
    end;
  Result := False;
end;

function TextOf(const D: TRelativeTimeData; Value: Double; U: TTimeUnit): TFieldText;
var
  Words: UnicodeString;
  Q: TDecimalQuantity;
begin
  if D.UsesWords then
  begin
    Words := RelativeTimeInWords(D.Number.Header.DataName, D.Style, U, Value);
    if Words <> '' then
      Exit(PlainText(Words, TField.kLiteral));
  end;
  QuantityOfDouble(Abs(Value), Q);
  { -0 was long ago }
  Result := RelativeTimeInDigits(D.Number.Header.DataName, D.Style, U, (Value < 0) or IsMinusZero(Value), Q,
    FormatterFor(D.Number));
end;

function RelativeText(const D: TRelativeTimeData; Value: Double; U: TTimeUnit): TTagged;
begin
  Result := StringFromUnicode(TextOf(D, Value, U).Text);
end;

function RelativeParts(const D: TRelativeTimeData; Value: Double; U: TTimeUnit): TTagged;
var
  Parts: TParts;
  Part: TTagged;
  I: LongInt;
begin
  Parts := PartsOf(TextOf(D, Value, U));
  Result := NewParts(Length(Parts));
  for I := 0 to High(Parts) do
  begin
    Part := NewPart(NameOfField(Parts[I].Field), Parts[I].Text);
    { what belongs to the number says of what there are so many }
    if Parts[I].Field <> TField.kLiteral then
      AddText(Part, 'unit', PAnsiChar(kTimeUnitNames[U]));
    SetPart(Result, I, Part);
  end;
end;

{ FormatCommon }
function Format(const A: TArguments; Method: PAnsiChar; NeedsParts: Boolean): TTagged;
var
  D: PRelativeTimeData;
  Value: Double;
  UnitValue: TTagged;
  U: TTimeUnit;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kRelativeTimeFormat, Method);
  Value := NumberValue(ToNumber(A[0]));
  UnitValue := ToString(A[1]);
  if IsNaN(Value) or IsInfinite(Value) then
    ThrowRangeError(TMessageTemplate.kNotFiniteNumber, AsciiString(Method));
  if not UnitOf(UnitValue, U) then
    ThrowRangeError(TMessageTemplate.kInvalidUnit, AsciiString(Method), UnitValue);
  if NeedsParts then
    Result := RelativeParts(D^, Value, U)
  else
    Result := RelativeText(D^, Value, U);
end;

function RelativeTimeFormatFormat(const A: TArguments): TTagged;
begin
  Result := Format(A, 'Intl.RelativeTimeFormat.prototype.format', False);
end;

function RelativeTimeFormatFormatToParts(const A: TArguments): TTagged;
begin
  Result := Format(A, 'Intl.RelativeTimeFormat.prototype.formatToParts', True);
end;

end.
