{ v8.js_number_format - Intl.NumberFormat and Intl.PluralRules. After Chromium 150's v8/src/objects/js-number-format.h
  and .cc, js-plural-rules.h and .cc. Copyright 2018 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: see v8.intl_objects. What resolvedOptions says is kept as it was asked for, and is not read
  back from the skeleton of a formatter. }
unit v8.js_number_format;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

uses
  icu.decimal_quantity, icu.number_format, icu.plurrule, v8.builtins, v8.intl_objects, v8.objects;

type
  PNumberFormatData = ^TNumberFormatData;
  TNumberFormatData = record
    Header: TIntlHeader;
    NumberingSystem: TIntlWord;
    Style: TNumberStyle;
    Currency: string[3];
    { of the currency or of the unit }
    Width: TWidth;
    IsAccounting: Boolean;
    Unit_: string[47];
    Notation: TNotation;
    IsCompactLong: Boolean;
    Grouping: TGrouping;
    Sign: TSignDisplay;
    Digits: TDigitOptions;
  end;

  PPluralRulesData = ^TPluralRulesData;
  TPluralRulesData = record
    { as if it were to be written }
    Number: TNumberFormatData;
    IsOrdinal: Boolean;
  end;

{ the constructors }
function NumberFormatConstructor(const A: TArguments): TTagged;
function PluralRulesConstructor(const A: TArguments): TTagged;
{ reads the options. Service is for messages }
procedure InitNumberFormat(Locales, Options: TTagged; Service: PAnsiChar; out D: TNumberFormatData);

{ --- the methods. Receiver is what they are called with --- }

function NumberFormatResolvedOptions(const A: TArguments): TTagged;
function NumberFormatFormat(const A: TArguments): TTagged;
function NumberFormatFormatToParts(const A: TArguments): TTagged;
function NumberFormatFormatRange(const A: TArguments): TTagged;
function NumberFormatFormatRangeToParts(const A: TArguments): TTagged;
function PluralRulesResolvedOptions(const A: TArguments): TTagged;
function PluralRulesSelect(const A: TArguments): TTagged;
function PluralRulesSelectRange(const A: TArguments): TTagged;

{ --- for the other services --- }

{ the value as a number, a BigInt or a string with a number that is written with digits. May call functions }
function ToMathematicalValue(V: TTagged): TTagged;
{ its digits }
procedure QuantityOf(V: TTagged; out Q: TDecimalQuantity);
procedure QuantityOfDouble(Value: Double; out Q: TDecimalQuantity);
{ from the memory of formatters. It stays there only for a while }
function FormatterFor(const D: TNumberFormatData): TNumberFormatter;
{ a string }
function FormatNumber(const D: TNumberFormatData; V: TTagged): TTagged;
{ the same with the options of a page, for toLocaleString. V is a number or a BigInt }
function NumberToLocaleText(V, Locales, Options: TTagged; Service: PAnsiChar): TTagged;
{ what a page calls this piece of a number }
function NameOfField(Field: TField): PAnsiChar;
{ Chooses a language, and the digits for it. Numbers is the option for them, or '' }
procedure ResolveNumbers(Requested: TTagged; const Numbers: TIntlWord; Kind: TIntlKind; out R: TResolvedLocale;
  var D: TNumberFormatData);
{ without any wishes }
procedure SetPlainNumber(const DataName, NumberingSystem: RawByteString; out D: TNumberFormatData);

implementation

uses
  icu.uloc, base.strings.string_number_conversions, v8.bigint, v8.char_predicates, v8.conversions, v8.isolate,
    v8.js_objects, v8.message_template, v8.object_,
  v8.option_utils, v8.roots, v8.string_;

const
  kStyles: array[0..3] of PAnsiChar = ('decimal', 'percent', 'currency', 'unit');
  { in the order of TWidth }
  kCurrencyWidths: array[0..3] of PAnsiChar = ('symbol', 'narrowSymbol', 'name', 'code');
  kUnitWidths: array[0..2] of PAnsiChar = ('short', 'narrow', 'long');
  kSigns: array[0..4] of PAnsiChar = ('auto', 'never', 'always', 'exceptZero', 'negative');

type
  TFormatterEntry = record
    Data: TNumberFormatData;
    Formatter: TNumberFormatter;
    { when it was last needed }
    Used: QWord;
  end;

var
  Formatters: array[0..23] of TFormatterEntry;
  Clock: QWord;

function OptionsOf(const D: TNumberFormatData): TNumberOptions;
begin
  Result.SetDefaults(D.Header.DataName, D.NumberingSystem);
  Result.Style := D.Style;
  Result.Currency := D.Currency;
  Result.Width := D.Width;
  Result.IsAccounting := D.IsAccounting;
  Result.Unit_ := D.Unit_;
  Result.Notation := D.Notation;
  Result.IsCompactLong := D.IsCompactLong;
  Result.Grouping := D.Grouping;
  Result.Sign := D.Sign;
  SetNumberDigits(D.Digits, Result);
end;

function FormatterFor(const D: TNumberFormatData): TNumberFormatter;
var
  I, Oldest: LongInt;
begin
  Inc(Clock);
  Oldest := 0;
  for I := 0 to High(Formatters) do
  begin
    { all bytes that are not used are 0, so they can be compared like this }
    if (Formatters[I].Formatter <> nil) and (CompareByte(Formatters[I].Data, D, SizeOf(D)) = 0) then
    begin
      Formatters[I].Used := Clock;
      Exit(Formatters[I].Formatter);
    end;
    if Formatters[I].Used < Formatters[Oldest].Used then
      Oldest := I;
  end;
  Result := TNumberFormatter.Create(OptionsOf(D));
  Formatters[Oldest].Formatter.Free;
  Formatters[Oldest].Formatter := Result;
  Formatters[Oldest].Data := D;
  Formatters[Oldest].Used := Clock;
end;

procedure SetPlainNumber(const DataName, NumberingSystem: RawByteString; out D: TNumberFormatData);
begin
  FillChar(D, SizeOf(D), 0);
  D.Header.Kind := TIntlKind.kNumberFormat;
  D.Header.DataName := DataName;
  D.NumberingSystem := NumberingSystem;
  D.Grouping := TGrouping.kAuto;
  D.Digits.MinInteger := 1;
  D.Digits.MaxFraction := 3;
  D.Digits.Increment := 1;
  D.Digits.Rounding := Ord(TRounding.kHalfExpand);
end;

{ the digits of a number of the engine }
procedure QuantityOfDouble(Value: Double; out Q: TDecimalQuantity);
begin
  if IsNaN(Value) then
  begin
    Q.Clear;
    Q.Kind := TQuantityKind.kNaN;
  end
  else if not IsFinite(Value) then
  begin
    Q.Clear;
    Q.Kind := TQuantityKind.kInfinity;
    Q.IsNegative := Value < 0;
  end
  else if IsMinusZero(Value) then
    Q.Parse('-0')
  else
    Q.Parse(NumberToEcmaString(Value));
end;

procedure QuantityOf(V: TTagged; out Q: TDecimalQuantity);
begin
  if IsString(V) then
    Q.Parse(ToUtf8(V))
  else if IsBigInt(V) then
    Q.Parse(ToUtf8(BigIntToString(V)))
  else
    QuantityOfDouble(NumberValue(V), Q);
end;

{ without spaces at the ends }
function Trimmed(S: TTagged): TTagged;
var
  C: TChars;
  First, Last: LongInt;
begin
  C := Chars(S);
  First := 0;
  Last := C.Length;
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, First)) do
    Inc(First);
  while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, Last - 1)) do
    Dec(Last);
  Result := SubString(S, First, Last);
end;

function ToMathematicalValue(V: TTagged): TTagged;
var
  C: TChars;
  Value: Double;
begin
  if IsReceiver(V) then
    V := ToPrimitive(V, TPrimitiveHint.kNumber);
  if IsBigInt(V) then
    Exit(V);
  if not IsString(V) then
    Exit(ToNumber(V));
  { a string keeps all of its digits, which a number could not }
  V := Trimmed(V);
  C := Chars(V);
  if C.Length = 0 then
    Exit(Smi(0));
  Value := StringToNumber(V);
  if IsNaN(Value) or not IsFinite(Value) then
    Exit(NewNumber(Value));
  if (C.Length > 2) and (CharAt(C, 0) = Ord('0')) and (CharAt(C, 1) > Ord('9')) and (CharAt(C, 1) or 32 <> Ord('e'))
  then
  begin
    { with another base: 0x10 }
    if Value < 9007199254740991 then
      Exit(NewNumber(Value));
    Exit(StringToBigInt(V));
  end;
  Result := V;
end;

{ --- the constructor --- }

{ three letters, which become large ones }
function ReadCurrency(V: TTagged; out Code: ShortString): Boolean;
var
  C: TChars;
  I: LongInt;
begin
  C := Chars(V);
  Code := '';
  if C.Length <> 3 then
    Exit(False);
  for I := 0 to 2 do
  begin
    if not (CharAt(C, I) or 32 in [Ord('a')..Ord('z')]) then
      Exit(False);
    Code := Code + AnsiChar(CharAt(C, I) and not 32);
  end;
  Result := True;
end;

{ IsWellFormedUnitIdentifier: one of those that are known, or two as in mile-per-hour }
function ReadUnit(V: TTagged; out Name: ShortString): Boolean;
var
  Text: RawByteString;
  Split: SizeInt;
begin
  Text := ToUtf8(V);
  Name := Text;
  Split := Pos('-per-', Text);
  if Split = 0 then
    Result := IsSimpleUnit(Text)
  else
    Result := IsSimpleUnit(System.Copy(Text, 1, Split - 1)) and
      IsSimpleUnit(System.Copy(Text, Split + 5, System.Length(Text)));
end;

function DigitsOfCurrency(const Code: ShortString): LongInt;
begin
  Result := CurrencyDigits(Code);
end;

{ the numbering system that is usual for the language }
procedure SetUsualNumbers(var D: TNumberFormatData);
begin
  D.NumberingSystem := NumberingSystemOf(D.Header.DataName, 'default');
end;

{ whether an option can be taken }
function IsKnownNumbers(const Name: TIntlWord): Boolean;
begin
  Result := IsNumberingSystem(Name);
end;

{ the option useGrouping, which is a word or yes or no }
function ReadGrouping(Options: TTagged; Service: PAnsiChar; Default_: TGrouping): TGrouping;
var
  V: TTagged;
begin
  V := GetOption(Options, 'useGrouping');
  if V = UndefinedValue then
    Exit(Default_);
  if V = TrueValue then
    Exit(TGrouping.kAlways);
  if not ToBoolean(V) then
    Exit(TGrouping.kOff);
  V := v8.object_.ToString(V);
  if StringIs(V, 'true') or StringIs(V, 'false') then
    Exit(Default_);
  Result := TGrouping(IndexOfString(V, ['', 'min2', 'auto', 'always']));
  if ShortInt(Result) <= 0 then
    ThrowRangeError(TMessageTemplate.kValueOutOfRange, V, AsciiString(Service), InternalizeAscii('useGrouping'));
end;

procedure ResolveNumbers(Requested: TTagged; const Numbers: TIntlWord; Kind: TIntlKind; out R: TResolvedLocale;
  var D: TNumberFormatData);
begin
  ResolveLocale(Requested, TLocaleData.kNumbers, [TIntlKey.kNumbers], R);
  if (Numbers <> '') and IsKnownNumbers(Numbers) then
  begin
    { the option is stronger than what is in the tag }
    if R.Values[TIntlKey.kNumbers] <> Numbers then
      DropKeyword(R, TIntlKey.kNumbers);
    R.Values[TIntlKey.kNumbers] := Numbers;
  end;
  SetHeader(D.Header, Kind, R);
  D.NumberingSystem := R.Values[TIntlKey.kNumbers];
  if D.NumberingSystem = '' then
    SetUsualNumbers(D);
end;

procedure InitNumberFormat(Locales, Options: TTagged; Service: PAnsiChar; out D: TNumberFormatData);
var
  Requested, CurrencyValue, UnitValue: TTagged;
  Numbers: TIntlWord;
  R: TResolvedLocale;
  Code: ShortString;
  Width, First, Last: LongInt;
  Default_: TGrouping;
begin
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(Locales);
  Options := CoerceOptionsToObject(Options, Service);
  ReadLocaleMatcher(Options, Service);
  GetWordOption(Options, 'numberingSystem', Numbers);
  ResolveNumbers(Requested, Numbers, TIntlKind.kNumberFormat, R, D);
  D.Style := TNumberStyle(GetStringOption(Options, 'style', Service, kStyles, 0));
  CurrencyValue := GetStringOption(Options, 'currency');
  Code := '';
  if CurrencyValue <> UndefinedValue then
  begin
    if not ReadCurrency(CurrencyValue, Code) then
      ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('currency code'), CurrencyValue);
  end
  else if D.Style = TNumberStyle.kCurrency then
    ThrowTypeError(TMessageTemplate.kCurrencyCode);
  Width := GetStringOption(Options, 'currencyDisplay', Service, kCurrencyWidths, 0);
  First := GetStringOption(Options, 'currencySign', Service, ['standard', 'accounting'], 0);
  if D.Style = TNumberStyle.kCurrency then
  begin
    D.Currency := Code;
    D.Width := TWidth(Width);
    D.IsAccounting := First = 1;
  end;
  UnitValue := GetStringOption(Options, 'unit');
  Code := '';
  if UnitValue <> UndefinedValue then
  begin
    if not ReadUnit(UnitValue, Code) then
      ThrowRangeError(TMessageTemplate.kInvalidUnit, AsciiString(Service), UnitValue);
  end
  else if D.Style = TNumberStyle.kUnit then
    ThrowTypeError(TMessageTemplate.kInvalidUnit, AsciiString(Service), EmptyString);
  Width := GetStringOption(Options, 'unitDisplay', Service, kUnitWidths, 0);
  if D.Style = TNumberStyle.kUnit then
  begin
    D.Unit_ := Code;
    D.Width := TWidth(Width);
  end;
  D.Notation := TNotation(GetStringOption(Options, 'notation', Service, kNotations, 0));
  First := 0;
  Last := 3;
  if (D.Style = TNumberStyle.kCurrency) and (D.Notation = TNotation.kStandard) then
  begin
    First := DigitsOfCurrency(D.Currency);
    Last := First;
  end
  else if D.Style = TNumberStyle.kPercent then
    Last := 0;
  GetDigitOptions(Options, First, Last, D.Notation = TNotation.kCompact, Service, D.Digits);
  Width := GetStringOption(Options, 'compactDisplay', Service, kShortAndLong, 0);
  Default_ := TGrouping.kAuto;
  if D.Notation = TNotation.kCompact then
  begin
    D.IsCompactLong := Width = 1;
    Default_ := TGrouping.kMin2;
  end;
  D.Grouping := ReadGrouping(Options, Service, Default_);
  D.Sign := TSignDisplay(GetStringOption(Options, 'signDisplay', Service, kSigns, 0));
end;

function NumberFormatConstructor(const A: TArguments): TTagged;
var
  Map: TTagged;
  D: TNumberFormatData;
begin
  Map := MapForNew(A, 'Intl.NumberFormat', False);
  InitNumberFormat(A[0], A[1], 'Intl.NumberFormat', D);
  Result := WrapIntl(A, TIntlKind.kNumberFormat, 'Intl.NumberFormat', NewIntlObject(Map, D, SizeOf(D)));
end;

{ --- resolvedOptions --- }

procedure AddDigits(V: TTagged; const D: TDigitOptions; OnlyOneKind: Boolean);
begin
  AddValue(V, 'minimumIntegerDigits', D.MinInteger);
  if (D.RoundingType <> TRoundingType.kSignificant) and not (OnlyOneKind and (D.MaxSignificant > 0)) then
  begin
    AddValue(V, 'minimumFractionDigits', D.MinFraction);
    AddValue(V, 'maximumFractionDigits', D.MaxFraction);
  end;
  if D.MaxSignificant > 0 then
  begin
    AddValue(V, 'minimumSignificantDigits', D.MinSignificant);
    AddValue(V, 'maximumSignificantDigits', D.MaxSignificant);
  end;
end;

procedure AddNotation(V: TTagged; const D: TNumberFormatData);
begin
  AddText(V, 'notation', kNotations[Ord(D.Notation)]);
  if D.Notation = TNotation.kCompact then
    AddText(V, 'compactDisplay', kShortAndLong[Ord(D.IsCompactLong)]);
end;

function NumberFormatResolvedOptions(const A: TArguments): TTagged;
const
  kGroupings: array[TGrouping] of PAnsiChar = ('', 'min2', 'auto', 'always');
var
  D: PNumberFormatData;
begin
  D := IntlData(UnwrapIntl(A.Receiver, TIntlKind.kNumberFormat, 'Intl.NumberFormat.prototype.resolvedOptions'));
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'numberingSystem', D.NumberingSystem);
  AddText(Result, 'style', kStyles[Ord(D.Style)]);
  if D.Style = TNumberStyle.kCurrency then
  begin
    AddText(Result, 'currency', D.Currency);
    AddText(Result, 'currencyDisplay', kCurrencyWidths[Ord(D.Width)]);
    if D.IsAccounting then
      AddText(Result, 'currencySign', PAnsiChar('accounting'))
    else
      AddText(Result, 'currencySign', PAnsiChar('standard'));
  end;
  if D.Style = TNumberStyle.kUnit then
  begin
    AddText(Result, 'unit', D.Unit_);
    AddText(Result, 'unitDisplay', kUnitWidths[Ord(D.Width)]);
  end;
  AddDigits(Result, D.Digits, False);
  if D.Grouping = TGrouping.kOff then
    AddValue(Result, 'useGrouping', FalseValue)
  else
    AddText(Result, 'useGrouping', kGroupings[D.Grouping]);
  AddNotation(Result, D^);
  AddText(Result, 'signDisplay', kSigns[Ord(D.Sign)]);
  AddRounding(Result, D.Digits);
end;

{ --- writing numbers. V is a mathematical value --- }

function FormatNumber(const D: TNumberFormatData; V: TTagged): TTagged;
var
  Q: TDecimalQuantity;
begin
  QuantityOf(V, Q);
  Result := StringFromUnicode(FormatterFor(D).Format(Q).Text);
end;

function NumberToLocaleText(V, Locales, Options: TTagged; Service: PAnsiChar): TTagged;
var
  D: TNumberFormatData;
begin
  InitNumberFormat(Locales, Options, Service, D);
  Result := FormatNumber(D, V);
end;

function NameOfField(Field: TField): PAnsiChar;
const
  kNames: array[TField] of PAnsiChar = ('literal', 'integer', 'fraction', 'decimal', 'group', 'currency',
    'percentSign', 'minusSign', 'plusSign', 'exponentSeparator', 'exponentMinusSign', 'exponentInteger', 'compact',
    'unit', 'approximatelySign', 'element', 'era', 'year', 'relatedYear', 'yearName', 'month', 'weekday', 'day',
    'dayPeriod', 'hour', 'minute', 'second', 'fractionalSecond', 'timeZoneName');
begin
  Result := kNames[Field];
end;

{ FormatToJSArray }
function PartsArray(const Text: TFieldText; IsUnit, HasSource: Boolean; const First, Second: TDecimalQuantity): TTagged;
const
  kSources: array[TSource] of PAnsiChar = ('shared', 'startRange', 'endRange');
var
  Parts: TParts;
  I: LongInt;
  Part: TTagged;
  Name: PAnsiChar;
  Kind: TQuantityKind;
begin
  Parts := PartsOf(Text);
  Result := NewParts(Length(Parts));
  for I := 0 to High(Parts) do
  begin
    Name := NameOfField(Parts[I].Field);
    if IsUnit and (Parts[I].Field = TField.kPercent) then
      Name := 'unit';
    { what is no number is called so }
    if Parts[I].Field = TField.kInteger then
    begin
      Kind := First.Kind;
      if Parts[I].Source = TSource.kEnd then
        Kind := Second.Kind;
      if Kind = TQuantityKind.kNaN then
        Name := 'nan'
      else if Kind = TQuantityKind.kInfinity then
        Name := 'infinity';
    end;
    Part := NewPart(Name, Parts[I].Text);
    if HasSource then
      AddText(Part, 'source', kSources[Parts[I].Source]);
    SetPart(Result, I, Part);
  end;
end;

function NumberParts(const D: TNumberFormatData; V: TTagged): TTagged;
var
  Q: TDecimalQuantity;
begin
  QuantityOf(V, Q);
  Result := PartsArray(FormatterFor(D).Format(Q), D.Style = TNumberStyle.kUnit, False, Q, Q);
end;

function RangeOf(const D: TNumberFormatData; First, Second: TTagged; NeedsParts: Boolean): TTagged;
var
  Q1, Q2: TDecimalQuantity;
  Text: TFieldText;
begin
  QuantityOf(First, Q1);
  QuantityOf(Second, Q2);
  Text := FormatterFor(D).FormatRange(Q1, Q2);
  if NeedsParts then
    Result := PartsArray(Text, D.Style = TNumberStyle.kUnit, True, Q1, Q2)
  else
    Result := StringFromUnicode(Text.Text);
end;

{ the function that the property format gives: its receiver is the format }
function NumberFormatFormat(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := ToMathematicalValue(A[0]);
  Result := FormatNumber(PNumberFormatData(IntlData(A.Receiver))^, V);
end;

function NumberFormatFormatToParts(const A: TArguments): TTagged;
var
  D: PNumberFormatData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kNumberFormat, 'Intl.NumberFormat.prototype.formatToParts');
  Result := NumberParts(D^, ToMathematicalValue(A[0]));
end;

function IsNoNumber(V: TTagged): Boolean;
begin
  Result := IsNumber(V) and IsNaN(NumberValue(V));
end;

function FormatRange(const A: TArguments; Method: PAnsiChar; NeedsParts: Boolean): TTagged;
var
  D: PNumberFormatData;
  First, Second: TTagged;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kNumberFormat, Method);
  if A[0] = UndefinedValue then
    ThrowTypeError(TMessageTemplate.kInvalid, AsciiString('start'), A[0]);
  if A[1] = UndefinedValue then
    ThrowTypeError(TMessageTemplate.kInvalid, AsciiString('end'), A[1]);
  First := ToMathematicalValue(A[0]);
  Second := ToMathematicalValue(A[1]);
  if IsNoNumber(First) then
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('start'), A[0]);
  if IsNoNumber(Second) then
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('end'), A[1]);
  Result := RangeOf(D^, First, Second, NeedsParts);
end;

function NumberFormatFormatRange(const A: TArguments): TTagged;
begin
  Result := FormatRange(A, 'Intl.NumberFormat.prototype.formatRange', False);
end;

function NumberFormatFormatRangeToParts(const A: TArguments): TTagged;
begin
  Result := FormatRange(A, 'Intl.NumberFormat.prototype.formatRangeToParts', True);
end;

{ --- plural rules --- }

function PluralRulesConstructor(const A: TArguments): TTagged;
const
  kName = 'Intl.PluralRules';
var
  Map, Requested, Options: TTagged;
  D: TPluralRulesData;
  R: TResolvedLocale;
begin
  Map := MapForNew(A, kName, True);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := CoerceOptionsToObject(A[1], 'Intl.PluralRules');
  ReadLocaleMatcher(Options, kName);
  D.IsOrdinal := GetStringOption(Options, 'type', kName, ['cardinal', 'ordinal'], 0) = 1;
  D.Number.Notation := TNotation(GetStringOption(Options, 'notation', kName, kNotations, 0));
  D.Number.IsCompactLong := (GetStringOption(Options, 'compactDisplay', kName, kShortAndLong, 0) = 1) and
    (D.Number.Notation = TNotation.kCompact);
  ResolveLocale(Requested, TLocaleData.kPlurals, [], R);
  SetHeader(D.Number.Header, TIntlKind.kPluralRules, R);
  D.Number.NumberingSystem := 'latn';
  D.Number.Grouping := TGrouping.kAuto;
  GetDigitOptions(Options, 0, 3, D.Number.Notation = TNotation.kCompact, kName, D.Number.Digits);
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

{ the names of the forms that the language has }
function CategoriesOf(const D: TPluralRulesData): TTagged;
var
  Rules: TPluralRules;
  Forms: TPluralForms;
  Form: TPluralForm;
  Count: LongInt;
begin
  Rules.Open(D.Number.Header.DataName, D.IsOrdinal);
  Forms := Rules.Forms;
  Count := 0;
  for Form := Low(TPluralForm) to High(TPluralForm) do
    if Form in Forms then
      Inc(Count);
  Result := NewParts(Count);
  Count := 0;
  for Form := Low(TPluralForm) to High(TPluralForm) do
    if Form in Forms then
    begin
      SetPart(Result, Count, InternalizeAscii(PAnsiChar(kPluralNames[Form])));
      Inc(Count);
    end;
end;

function PluralRulesResolvedOptions(const A: TArguments): TTagged;
var
  D: PPluralRulesData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kPluralRules, 'Intl.PluralRules.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Number.Header.Locale);
  if D.IsOrdinal then
    AddText(Result, 'type', PAnsiChar('ordinal'))
  else
    AddText(Result, 'type', PAnsiChar('cardinal'));
  AddNotation(Result, D.Number);
  AddDigits(Result, D.Number.Digits, True);
  AddValue(Result, 'pluralCategories', CategoriesOf(D^));
  AddRounding(Result, D.Number.Digits);
end;

{ the form for one value, or for all between two }
function Select(const D: TPluralRulesData; const First, Second: TDecimalQuantity; IsRange: Boolean): TTagged;
var
  Rules: TPluralRules;
  Formatter: TNumberFormatter;
  Q1, Q2: TDecimalQuantity;
  Form: TPluralForm;
begin
  Rules.Open(D.Number.Header.DataName, D.IsOrdinal);
  { it depends on the digits that would be shown }
  Formatter := FormatterFor(D.Number);
  Q1 := Formatter.Rounded(First);
  Form := Rules.Select(Q1);
  if IsRange then
  begin
    Q2 := Formatter.Rounded(Second);
    { two that look the same are not a range }
    if not Q1.Equals(Q2) then
      Form := Rules.SelectRange(Form, Rules.Select(Q2));
  end;
  Result := InternalizeAscii(PAnsiChar(kPluralNames[Form]));
end;

function SelectNumbers(const D: TPluralRulesData; First, Second: Double; IsRange: Boolean): TTagged;
var
  Q1, Q2: TDecimalQuantity;
begin
  QuantityOfDouble(First, Q1);
  QuantityOfDouble(Second, Q2);
  Result := Select(D, Q1, Q2, IsRange);
end;

function PluralRulesSelect(const A: TArguments): TTagged;
var
  D: PPluralRulesData;
  Value: Double;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kPluralRules, 'Intl.PluralRules.prototype.select');
  Value := ToNumberValue(A[0]);
  Result := SelectNumbers(D^, Value, 0, False);
end;

function PluralRulesSelectRange(const A: TArguments): TTagged;
var
  D: PPluralRulesData;
  First, Second: Double;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kPluralRules, 'Intl.PluralRules.prototype.selectRange');
  if A[0] = UndefinedValue then
    ThrowTypeError(TMessageTemplate.kInvalid, AsciiString('startRange'), A[0]);
  if A[1] = UndefinedValue then
    ThrowTypeError(TMessageTemplate.kInvalid, AsciiString('endRange'), A[1]);
  First := ToNumberValue(A[0]);
  Second := ToNumberValue(A[1]);
  if IsNaN(First) then
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('startRange'), A[0]);
  if IsNaN(Second) then
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('endRange'), A[1]);
  Result := SelectNumbers(D^, First, Second, True);
end;

end.
