{ v8.js_duration_format - Intl.DurationFormat: a length of time such as 1 hr, 5 min or 1:05:00, in a language. After
  Chromium 150's v8/src/objects/js-duration-format.cc. Copyright 2023 the V8 project authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: the values of a duration come through DurationReader, which v8.builtins_temporal sets, so that
  this unit does not need to know Temporal. }
unit v8.js_duration_format;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.builtins, v8.objects;

type
  { in the order in which they are written }
  TDurationUnit = (kYears, kMonths, kWeeks, kDays, kHours, kMinutes, kSeconds, kMilliseconds, kMicroseconds,
    kNanoseconds);
  { how much there is of each. Either none is below 0 or none is above it }
  TDurationRecord = array[TDurationUnit] of Double;
  { reads an object like the ones Temporal.Duration.from takes, or a text such as PT5M. Throws if V is neither }
  TDurationReader = procedure(V: TTagged; out D: TDurationRecord);

var
  { v8.builtins_temporal sets it when Temporal is installed }
  DurationReader: TDurationReader;

function DurationFormatConstructor(const A: TArguments): TTagged;
function DurationFormatResolvedOptions(const A: TArguments): TTagged;
function DurationFormatFormat(const A: TArguments): TTagged;
function DurationFormatFormatToParts(const A: TArguments): TTagged;
{ toLocaleString of a Temporal.Duration }
function DurationToLocaleText(Duration, Locales, Options: TTagged): TTagged;

implementation

uses
  icu.decimal_quantity, icu.listformatter, icu.number_format, icu.uloc, icu.uresbund, v8.contexts, v8.intl_objects,
    v8.isolate,
  v8.js_number_format, v8.js_objects, v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.DurationFormat';
  kStyles: array[0..3] of PAnsiChar = ('long', 'short', 'narrow', 'digital');
  kDisplays: array[0..1] of PAnsiChar = ('auto', 'always');
  { these are the names of TFieldStyle. The last is called numeric too, but a page cannot ask for it }
  kFieldStyles: array[0..5] of PAnsiChar = ('long', 'short', 'narrow', 'numeric', '2-digit', 'numeric');
  kUnits: array[TDurationUnit] of PAnsiChar = ('years', 'months', 'weeks', 'days', 'hours', 'minutes', 'seconds',
    'milliseconds', 'microseconds', 'nanoseconds');
  kDisplayOptions: array[TDurationUnit] of PAnsiChar = ('yearsDisplay', 'monthsDisplay', 'weeksDisplay', 'daysDisplay',
    'hoursDisplay', 'minutesDisplay', 'secondsDisplay', 'millisecondsDisplay', 'microsecondsDisplay',
    'nanosecondsDisplay');
  { for the names in the parts and in the data of ICU }
  kSingular: array[TDurationUnit] of PAnsiChar = ('year', 'month', 'week', 'day', 'hour', 'minute', 'second',
    'millisecond', 'microsecond', 'nanosecond');
  { fractionalDigits was not given }
  kNoDigits = -1;

type
  TDurationStyle = (kLong, kShort, kNarrow, kDigital);
  { kFractional belongs to the digits behind the point of the unit before it }
  TFieldStyle = (kLong, kShort, kNarrow, kNumeric, k2Digit, kFractional);
  TUnitOptions = record
    Style: TFieldStyle;
    { without it a unit is left out if there is nothing of it }
    IsAlways: Boolean;
  end;

  PDurationFormatData = ^TDurationFormatData;
  TDurationFormatData = record
    { its header is that of the whole }
    Number: TNumberFormatData;
    Style: TDurationStyle;
    { between hours, minutes and seconds }
    Separator: WideChar;
    Units: array[TDurationUnit] of TUnitOptions;
    FractionalDigits: ShortInt;
  end;

{ --- the options --- }

{ GetSeparator: only four characters are known, and everything else becomes a colon }
function SeparatorFor(const D: TNumberFormatData): WideChar;
var
  Symbols: TResource;
  Found: UnicodeString;
begin
  { ICU looks only in the first table there is, and not in those of the languages that this one comes from }
  Symbols := FindResource('', D.Header.DataName, 'NumberElements/' + D.NumberingSystem + '/symbols');
  Found := '';
  if Symbols.Exists and Symbols.Get('timeSeparator').Exists then
    Found := Symbols.Get('timeSeparator').Text;
  Result := ':';
  if (Length(Found) = 1) and ((Found[1] = '.') or (Found[1] = #$FF1A) or (Found[1] = #$066B)) then
    Result := Found[1];
end;

{ GetDurationUnitOptions. Previous is the style of the unit before this one }
function ReadUnitOptions(Options: TTagged; U: TDurationUnit; Base: TDurationStyle; HasPrevious: Boolean;
  Previous: TFieldStyle): TUnitOptions;
const
  { how many of kFieldStyles a page may choose for this unit }
  kAllowed: array[TDurationUnit] of LongInt = (3, 3, 3, 3, 5, 5, 5, 4, 4, 4);
  kAbsent = -2;

  { V8 says only that an object is not valid, and shows it }
  procedure Fail;
  begin
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('object'), Options);
  end;

var
  Style, Display: LongInt;
  IsAlways, FollowsDigits: Boolean;
begin
  Style := GetStringOption(Options, kUnits[U], kName, Slice(kFieldStyles, kAllowed[U]), kAbsent);
  FollowsDigits := HasPrevious and (Previous in [TFieldStyle.kNumeric, TFieldStyle.k2Digit]);
  { a unit that the page has named is always shown }
  IsAlways := True;
  if Style = kAbsent then
  begin
    if Base = TDurationStyle.kDigital then
    begin
      { a clock shows 0:00:00, but nothing larger or smaller }
      IsAlways := U in [TDurationUnit.kHours..TDurationUnit.kSeconds];
      if U >= TDurationUnit.kHours then
        Style := Ord(TFieldStyle.kNumeric)
      else
        Style := Ord(TFieldStyle.kShort);
    end
    else if FollowsDigits or (HasPrevious and (Previous = TFieldStyle.kFractional)) then
    begin
      { behind a number without a name there can only be more numbers }
      IsAlways := U in [TDurationUnit.kMinutes, TDurationUnit.kSeconds];
      Style := Ord(TFieldStyle.kNumeric);
    end
    else
    begin
      IsAlways := False;
      Style := Ord(Base);
    end;
  end;
  if (Style = Ord(TFieldStyle.kNumeric)) and (U >= TDurationUnit.kMilliseconds) then
  begin
    { less than a second is written behind the point of the seconds }
    Style := Ord(TFieldStyle.kFractional);
    IsAlways := False;
  end;
  Display := GetStringOption(Options, kDisplayOptions[U], kName, kDisplays, Ord(IsAlways));
  { digits behind a point cannot be asked to stay }
  if (Display = 1) and (Style = Ord(TFieldStyle.kFractional)) then
    Fail;
  { after digits behind the point there can only be more of them }
  if HasPrevious and (Previous = TFieldStyle.kFractional) and (Style <> Ord(TFieldStyle.kFractional)) then
    Fail;
  if FollowsDigits then
  begin
    { 5: and then a word would make no sense }
    if Style < Ord(TFieldStyle.kNumeric) then
      Fail;
    if U in [TDurationUnit.kMinutes, TDurationUnit.kSeconds] then
      Style := Ord(TFieldStyle.k2Digit);
  end;
  Result.Style := TFieldStyle(Style);
  Result.IsAlways := Display = 1;
end;

{ Service is for messages }
procedure InitDurationFormat(Locales, Input: TTagged; Service: PAnsiChar; out D: TDurationFormatData);
var
  Requested, Options: TTagged;
  Plain: TNumberFormatData;
  Numbers: TIntlWord;
  R: TResolvedLocale;
  U: TDurationUnit;
  Previous: TFieldStyle;
begin
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(Locales);
  Options := GetOptionsObject(Input);
  ReadLocaleMatcher(Options, Service);
  GetWordOption(Options, 'numberingSystem', Numbers);
  ResolveNumbers(Requested, Numbers, TIntlKind.kDurationFormat, R, D.Number);
  { the numbers have no wishes of their own }
  SetPlainNumber(D.Number.Header.DataName, D.Number.NumberingSystem, Plain);
  Plain.Header := D.Number.Header;
  D.Number := Plain;
  D.Separator := SeparatorFor(Plain);
  D.Style := TDurationStyle(GetStringOption(Options, 'style', Service, kStyles, Ord(TDurationStyle.kShort)));
  Previous := TFieldStyle.kShort;
  for U := Low(U) to High(U) do
  begin
    D.Units[U] := ReadUnitOptions(Options, U, D.Style, U <> Low(U), Previous);
    Previous := D.Units[U].Style;
  end;
  D.FractionalDigits := GetNumberOption(Options, 'fractionalDigits', 0, 9, kNoDigits);
end;

function DurationFormatConstructor(const A: TArguments): TTagged;
var
  Map: TTagged;
  D: TDurationFormatData;
begin
  Map := MapForNew(A, kName, True);
  InitDurationFormat(A[0], A[1], kName, D);
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

function DurationFormatResolvedOptions(const A: TArguments): TTagged;
var
  D: PDurationFormatData;
  U: TDurationUnit;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDurationFormat, 'Intl.DurationFormat.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Number.Header.Locale);
  AddText(Result, 'numberingSystem', D.Number.NumberingSystem);
  AddText(Result, 'style', kStyles[Ord(D.Style)]);
  for U := Low(U) to High(U) do
  begin
    AddText(Result, kUnits[U], kFieldStyles[Ord(D.Units[U].Style)]);
    AddText(Result, kDisplayOptions[U], kDisplays[Ord(D.Units[U].IsAlways)]);
  end;
  if D.FractionalDigits <> kNoDigits then
    AddValue(Result, 'fractionalDigits', NewNumberFromInt(D.FractionalDigits));
end;

{ --- the text --- }

type
  { one number, with its name if it has one }
  TPiece = record
    { the separator stands before it, and it belongs to the thing before it }
    IsJoined: Boolean;
    Unit_: TDurationUnit;
    Text: TFieldText;
  end;

  { what makes the pieces. None of this throws }
  TWriter = record
    Format: PDurationFormatData;
    Values: TDurationRecord;
    { only the first number has a sign }
    NeedsSign, IsNegative: Boolean;
    Pieces: array of TPiece;
    procedure Add(U: TDurationUnit; const N: TNumberFormatData; const Q: TDecimalQuantity; MayJoin: Boolean);
    function OptionsFor(U: TDurationUnit; Style: TFieldStyle): TNumberFormatData;
    procedure AddNumber(U: TDurationUnit; MayJoin, IsRequired: Boolean);
    procedure AddFractional(U: TDurationUnit);
    function NeedsMinutes: Boolean;
    procedure Run;
  end;

{ Output and FormattedToParts }
procedure TWriter.Add(U: TDurationUnit; const N: TNumberFormatData; const Q: TDecimalQuantity; MayJoin: Boolean);
var
  I: SizeInt;
begin
  I := Length(Pieces);
  SetLength(Pieces, I + 1);
  Pieces[I].IsJoined := MayJoin and (I > 0);
  Pieces[I].Unit_ := U;
  Pieces[I].Text := FormatterFor(N).Format(Q);
end;

{ how to write numbers in this style }
function TWriter.OptionsFor(U: TDurationUnit; Style: TFieldStyle): TNumberFormatData;
const
  kWidths: array[TFieldStyle.kLong..TFieldStyle.kNarrow] of TWidth = (TWidth.kLong, TWidth.kShort, TWidth.kNarrow);
begin
  Result := Format.Number;
  Result.Header.Kind := TIntlKind.kNumberFormat;
  if not NeedsSign then
    Result.Sign := TSignDisplay.kNever;
  if Style <= TFieldStyle.kNarrow then
  begin
    Result.Style := TNumberStyle.kUnit;
    Result.Unit_ := kSingular[U];
    Result.Width := kWidths[Style];
    Exit;
  end;
  Result.Grouping := TGrouping.kOff;
  if Style = TFieldStyle.k2Digit then
    Result.Digits.MinInteger := 2;
end;

{ OutputLongShortNarrowNumericOr2Digit: a whole number }
procedure TWriter.AddNumber(U: TDurationUnit; MayJoin, IsRequired: Boolean);
var
  Q: TDecimalQuantity;
  Style: TFieldStyle;
  N: TNumberFormatData;
begin
  Style := Format.Units[U].Style;
  if (Values[U] = 0) and not Format.Units[U].IsAlways and not (IsRequired and (Style = TFieldStyle.k2Digit)) then
    Exit;
  QuantityOfDouble(Values[U], Q);
  { -0 hours, 5 minutes }
  if NeedsSign and (Values[U] = 0) and IsNegative then
    Q.IsNegative := True;
  N := OptionsFor(U, Style);
  NeedsSign := False;
  Add(U, N, Q, MayJoin and (Style >= TFieldStyle.kNumeric));
end;

{ as the processors of PCs turn numbers into 64 bits: those that do not fit become the smallest }
function Truncated(X: Double): Int64;
begin
  if (X >= -9223372036854775808.0) and (X < 9223372036854775808.0) then
    Result := Trunc(X)
  else
    Result := System.Low(Int64);
end;

{ OutputFractional: a number with everything that is smaller behind its point }
procedure TWriter.AddFractional(U: TDurationUnit);
var
  Smaller: TDurationUnit;
  Q: TDecimalQuantity;
  N: TNumberFormatData;
  Whole, Rest, Factor: Int64;
  Sum: Double;
  Power: LongInt;
  Digits, Behind: RawByteString;
begin
  { the smaller units in nanoseconds, added up from the smallest }
  Sum := 0;
  Factor := 1;
  Power := 0;
  for Smaller := High(Smaller) downto Succ(U) do
  begin
    Sum := Sum + Values[Smaller] * Double(Factor);
    Factor := Factor * 1000;
    Inc(Power, 3);
  end;
  Rest := Truncated(Sum);
  Whole := Truncated(Values[U] + Double(Rest div Factor));
  Rest := Rest mod Factor;
  if (Whole = 0) and (Rest = 0) and not Format.Units[U].IsAlways then
    Exit;
  N := OptionsFor(U, Format.Units[U].Style);
  N.Digits.Rounding := Ord(TRounding.kTrunc);
  N.Digits.MaxFraction := 9;
  if Format.FractionalDigits <> kNoDigits then
  begin
    N.Digits.MinFraction := Format.FractionalDigits;
    N.Digits.MaxFraction := Format.FractionalDigits;
  end;
  if System.Abs(Whole) < High(Int64) div Factor - 1 then
    System.Str(Rest + Whole * Factor, Digits)
  else
  begin
    { too large for 64 bits, so the digits are put together as text }
    System.Str(Whole, Digits);
    System.Str(System.Abs(Rest), Behind);
    Digits := Digits + StringOfChar('0', Power - Length(Behind)) + Behind;
  end;
  Q.Parse(Digits);
  Q.Adjust(-Power);
  Add(U, N, Q, Format.Units[U].Style >= TFieldStyle.kNumeric);
end;

{ DisplayRequired: between hours and seconds that are digits the minutes stay, as in 1:00:05 }
function TWriter.NeedsMinutes: Boolean;
var
  U: TDurationUnit;
begin
  Result := False;
  if not (Format.Units[TDurationUnit.kHours].Style in [TFieldStyle.kNumeric, TFieldStyle.k2Digit]) then
    Exit;
  if not Format.Units[TDurationUnit.kHours].IsAlways and (Values[TDurationUnit.kHours] = 0) then
    Exit;
  if Format.Units[TDurationUnit.kSeconds].IsAlways then
    Exit(True);
  for U := TDurationUnit.kSeconds to High(U) do
    if Values[U] <> 0 then
      Exit(True);
end;

{ DurationRecordToListOfFormattedNumber }
procedure TWriter.Run;
var
  U: TDurationUnit;
begin
  Pieces := nil;
  NeedsSign := True;
  IsNegative := False;
  for U := Low(U) to High(U) do
    if Values[U] < 0 then
      IsNegative := True;
  for U := Low(U) to High(U) do
  begin
    { if the next smaller unit is only digits behind a point, this is the last number }
    if (U in [TDurationUnit.kSeconds..TDurationUnit.kMicroseconds]) and
      (Format.Units[Succ(U)].Style = TFieldStyle.kFractional) then
    begin
      AddFractional(U);
      Break;
    end;
    case U of
      { only behind hours that are digits too }
      TDurationUnit.kMinutes: AddNumber(U, Format.Units[TDurationUnit.kHours].Style in [TFieldStyle.kNumeric,
        TFieldStyle.k2Digit], NeedsMinutes);
      TDurationUnit.kSeconds: AddNumber(U, True, False);
    else
      AddNumber(U, False, False);
    end;
  end;
end;

{ the numbers, and the things that they make, which a list puts between literals }
procedure WriteDuration(var W: TWriter; out List: TParts);
const
  kListWidths: array[TDurationStyle] of TListWidth = (TListWidth.kWide, TListWidth.kShort, TListWidth.kNarrow,
    TListWidth.kShort);
var
  Items: array of UnicodeString;
  F: TListFormatter;
  I, Count: SizeInt;
begin
  W.Run;
  Items := nil;
  SetLength(Items, Length(W.Pieces));
  Count := 0;
  for I := 0 to High(W.Pieces) do
    if W.Pieces[I].IsJoined then
      Items[Count - 1] := Items[Count - 1] + W.Format.Separator + W.Pieces[I].Text.Text
    else
    begin
      Items[Count] := W.Pieces[I].Text.Text;
      Inc(Count);
    end;
  SetLength(Items, Count);
  F.Open(W.Format.Number.Header.DataName, TListKind.kUnits, kListWidths[W.Format.Style]);
  List := F.Format(Items);
end;

function DurationText(D: PDurationFormatData; const Values: TDurationRecord): TTagged;
var
  W: TWriter;
  List: TParts;
begin
  W.Format := D;
  W.Values := Values;
  WriteDuration(W, List);
  Result := StringFromUnicode(JoinParts(List));
end;

{ FormattedListToJSArray }
function DurationParts(D: PDurationFormatData; const Values: TDurationRecord): TTagged;
var
  W: TWriter;
  List, Parts: TParts;
  Found, Part: TTagged;
  I, J, Next: SizeInt;
  Count: LongInt;

  procedure Add(V: TTagged);
  begin
    if Count = FixedArray(Found).Length then
      Found := CopyFixedArray(Found, Count, 2 * Count);
    FixedArray(Found).Items[Count] := V;
    Inc(Count);
  end;

begin
  W.Format := D;
  W.Values := Values;
  WriteDuration(W, List);
  Found := NewFixedArray(16);
  Count := 0;
  Next := 0;
  for I := 0 to High(List) do
  begin
    if List[I].Field <> TField.kElement then
    begin
      Add(NewPart('literal', List[I].Text));
      Continue;
    end;
    { an element is one number and those joined to it }
    repeat
      if W.Pieces[Next].IsJoined then
        Add(NewPart('literal', D.Separator));
      Parts := PartsOf(W.Pieces[Next].Text);
      for J := 0 to High(Parts) do
      begin
        Part := NewPart(NameOfField(Parts[J].Field), Parts[J].Text);
        { spaces belong to the unit too }
        AddText(Part, 'unit', kSingular[W.Pieces[Next].Unit_]);
        Add(Part);
      end;
      Inc(Next);
    until (Next = Length(W.Pieces)) or not W.Pieces[Next].IsJoined;
  end;
  Result := NewArrayWithElements(CopyFixedArray(Found, Count, Count), Count);
end;

function DurationFormatFormat(const A: TArguments): TTagged;
var
  D: PDurationFormatData;
  Values: TDurationRecord;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDurationFormat, 'Intl.DurationFormat.prototype.format');
  DurationReader(A[0], Values);
  Result := DurationText(D, Values);
end;

function DurationFormatFormatToParts(const A: TArguments): TTagged;
var
  D: PDurationFormatData;
  Values: TDurationRecord;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDurationFormat, 'Intl.DurationFormat.prototype.formatToParts');
  DurationReader(A[0], Values);
  Result := DurationParts(D, Values);
end;

function DurationToLocaleText(Duration, Locales, Options: TTagged): TTagged;
var
  D: TDurationFormatData;
  Values: TDurationRecord;
begin
  InitDurationFormat(Locales, Options, 'Temporal.Duration.prototype.toLocaleString', D);
  DurationReader(Duration, Values);
  Result := DurationText(@D, Values);
end;

end.
