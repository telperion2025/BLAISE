{ v8.intl_objects - what the services of Intl have in common: how they choose a language, and how they keep what they
  were made with. After Chromium 150's v8/src/objects/intl-objects.h and .cc. Copyright 2013 the V8 project authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here:
  - An object of Intl has a list of two values: bytes with everything it was made with, and one value more, such as the
    function that its property format gives. What the original keeps in it, the formatter of ICU, is made when it is
    needed and found again by these bytes. So nothing has to be freed when the object goes.
  - Procedures that may throw have no strings of Pascal, because nobody would free them. }
unit v8.intl_objects;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

uses
  icu.number_format, icu.uloc, v8.builtins, v8.contexts, v8.objects;

type
  { in the order of the slots in the native context }
  TIntlKind = (kCollator, kDateTimeFormat, kDisplayNames, kDurationFormat, kListFormat, kLocale, kNumberFormat,
    kPluralRules, kRelativeTimeFormat, kSegmenter, kSegments, kSegmentIterator,
    kBreakIterator);

  TIntlTag = string[127];
  { a value of a keyword of a language, such as gregory }
  TIntlWord = string[23];

  { the bytes of every object begin with this }
  PIntlHeader = ^TIntlHeader;
  TIntlHeader = record
    Kind: TIntlKind;
    { the tag that resolvedOptions shows }
    Locale: TIntlTag;
    { how the files with the data are named }
    DataName: string[63];
  end;

  { the keywords that a service cares about }
  TIntlKey = (kCalendar, kCollation, kHourCycle, kCaseFirst, kNumeric, kNumbers, kLineBreak);
  TIntlKeys = set of TIntlKey;

  { which language was chosen, and those of its keywords that are known, or '' }
  TResolvedLocale = record
    Locale: TIntlTag;
    DataName: string[63];
    Values: array[TIntlKey] of TIntlWord;
  end;

  { SetNumberFormatDigitOptions }
  TDigitOptions = record
    MinInteger, MinFraction, MaxFraction, MinSignificant, MaxSignificant, Increment: SmallInt;
    RoundingType: TRoundingType;
    { in the order of TRounding }
    Rounding: Byte;
    StripsZeros: Boolean;
    { as it was asked for }
    HasPriority: Boolean;
  end;

const
  { these are the names of TRounding }
  kRoundingModes: array[0..8] of PAnsiChar = ('ceil', 'floor', 'expand', 'trunc', 'halfCeil', 'halfFloor',
    'halfExpand', 'halfTrunc', 'halfEven');
  kNotations: array[0..3] of PAnsiChar = ('standard', 'scientific', 'engineering', 'compact');
  kShortAndLong: array[0..1] of PAnsiChar = ('short', 'long');

var
  { the language of the browser }
  DefaultLocale: RawByteString = 'en-US';

{ --- objects --- }

{ Data begins with a TIntlHeader }
function NewIntlObject(Map: TTagged; const Data; Size: LongInt): TTagged;
function IsIntl(V: TTagged; Kind: TIntlKind): Boolean;
{ the bytes }
function IntlData(V: TTagged): Pointer; inline;
{ the one value more }
function IntlExtra(V: TTagged): PTagged; inline;
{ the bytes of the receiver. Throws if it is something else }
function CheckIntl(V: TTagged; Kind: TIntlKind; Method: PAnsiChar): Pointer;
{ the map for new objects. Throws if new is needed and was not there }
function MapForNew(const A: TArguments; Name: PAnsiChar; NeedsNew: Boolean): TTagged;
{ of an object that was perhaps made by calling the constructor without new }
function UnwrapIntl(V: TTagged; Kind: TIntlKind; Method: PAnsiChar): TTagged;
{ the same for the constructor itself, when Format is made }
function WrapIntl(const A: TArguments; Kind: TIntlKind; Name: PAnsiChar; Format: TTagged): TTagged;

{ --- languages --- }

{ CanonicalizeLocaleList: a FIXED_ARRAY of strings. Throws for what is no language }
function CanonicalizeLocaleList(Locales: TTagged): TTagged;
{ ValidateAndCanonicalizeUnicodeLocaleId. Throws }
function CanonicalizeTag(V: TTagged): TTagged;
{ reads the option localeMatcher, about which nothing is done }
procedure ReadLocaleMatcher(Options: TTagged; Method: PAnsiChar);
procedure ResolveLocale(Requested: TTagged; Data: TLocaleData; Keys: TIntlKeys; out R: TResolvedLocale);
{ takes a keyword away again, because an option says something else }
procedure DropKeyword(var R: TResolvedLocale; Key: TIntlKey);
{ adds one, because an option asks for it }
procedure SetKeyword(var R: TResolvedLocale; Key: TIntlKey; const Value: TIntlWord);
{ the function supportedLocalesOf of a service }
function SupportedLocalesOf(const A: TArguments; Data: TLocaleData; Method: PAnsiChar): TTagged;
{ whether there are data for them. '' is no }
function IsKnownCalendar(const Name: TIntlWord): Boolean;
function IsKnownNumbers(const Name: TIntlWord): Boolean;
{ whether a language has this order for words. DataName is that of the language }
function IsKnownCollation(const DataName, Name: RawByteString): Boolean;
{ the present name for the value of a keyword }
function CanonicalWord(const Key: ShortString; const Name: TIntlWord): TIntlWord;
procedure SetHeader(var H: TIntlHeader; Kind: TIntlKind; const R: TResolvedLocale);

{ --- options --- }

{ of 3 to 8 letters and digits, or more of them. '' if there is none. Throws }
procedure GetWordOption(Options: TTagged; Name: PAnsiChar; out Word_: TIntlWord);
procedure GetDigitOptions(Options: TTagged; MinFraction, MaxFraction: LongInt; IsCompact: Boolean; Method: PAnsiChar;
  out D: TDigitOptions);
procedure SetNumberDigits(const D: TDigitOptions; var O: TNumberOptions);

{ --- results --- }

procedure AddText(V: TTagged; Name: PAnsiChar; const Text: ShortString); overload;
procedure AddText(V: TTagged; Name: PAnsiChar; Text: PAnsiChar); overload;
procedure AddValue(V: TTagged; Name: PAnsiChar; Value: TTagged); overload;
procedure AddValue(V: TTagged; Name: PAnsiChar; Value: LongInt); overload;
{ the last four properties of resolvedOptions that have to do with digits }
procedure AddRounding(V: TTagged; const D: TDigitOptions);
{ an object with a type and a value }
function NewPart(Type_: PAnsiChar; const Value: UnicodeString): TTagged;
{ an array of Count parts, which are filled in with SetPart }
function NewParts(Count: LongInt): TTagged;
procedure SetPart(Parts: TTagged; Index: LongInt; Part: TTagged);

implementation

uses
  icu.decimal_quantity, icu.uresbund, v8.dictionary, v8.heap, v8.isolate, v8.js_objects, v8.map, v8.message_template,
    v8.object_, v8.option_utils, v8.roots,
  v8.string_;

{ --- objects --- }

function NewIntlObject(Map: TTagged; const Data; Size: LongInt): TTagged;
var
  Bytes: TTagged;
begin
  Bytes := NewByteArray(Size);
  Move(Data, PByteArray(At(Bytes)).Bytes, Size);
  Bytes := NewArrayOf([Bytes, UndefinedValue]);
  Result := NewJSObjectFromMap(Map);
  PJSPrimitiveWrapper(At(Result)).Value := Bytes;
end;

function IntlData(V: TTagged): Pointer;
begin
  Result := @PByteArray(At(FixedArray(PJSPrimitiveWrapper(At(V)).Value).Items[0])).Bytes;
end;

function IntlExtra(V: TTagged): PTagged;
begin
  Result := @FixedArray(PJSPrimitiveWrapper(At(V)).Value).Items[1];
end;

function IsIntl(V: TTagged; Kind: TIntlKind): Boolean;
begin
  Result := not IsSmi(V) and (TypeOf(V) = TInstanceType.JS_INTL_OBJECT) and
    (PIntlHeader(IntlData(V)).Kind = Kind);
end;

function CheckIntl(V: TTagged; Kind: TIntlKind; Method: PAnsiChar): Pointer;
begin
  if not IsIntl(V, Kind) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
  Result := IntlData(V);
end;

function MapForNew(const A: TArguments; Name: PAnsiChar; NeedsNew: Boolean): TTagged;
begin
  if A.IsConstructCall then
    Exit(DerivedMap(A.Callee, A.NewTarget));
  if NeedsNew then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, AsciiString(Name));
  Result := InitialMap(A.Callee);
end;

function ConstructorOf(Kind: TIntlKind): TTagged; inline;
begin
  Result := Native(TNativeSlot(Ord(TNativeSlot.sIntlCollator) + Ord(Kind)));
end;

function UnwrapIntl(V: TTagged; Kind: TIntlKind; Method: PAnsiChar): TTagged;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
  Result := V;
  if not IsIntl(V, Kind) and OrdinaryHasInstance(ConstructorOf(Kind), V) then
    Result := GetProperty(V, KeyOfName(Sym[yIntlFallback]), V);
  if not IsIntl(Result, Kind) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
end;

function WrapIntl(const A: TArguments; Kind: TIntlKind; Name: PAnsiChar; Format: TTagged): TTagged;
var
  D: TPropertyDescriptor;
begin
  Result := Format;
  if A.IsConstructCall or not OrdinaryHasInstance(ConstructorOf(Kind), A.Receiver) then
    Exit;
  { Intl.NumberFormat.call(Object.create(Intl.NumberFormat.prototype)), as it was usual before there were classes }
  if not IsReceiver(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Name), A.Receiver);
  D.SetData(Format, kReadOnly or kDontEnum or kDontDelete);
  DefineOwnProperty(A.Receiver, KeyOfName(Sym[yIntlFallback]), D, TShouldThrow.kThrowOnError);
  Result := A.Receiver;
end;

{ --- languages --- }

{ False if it is none. This cannot throw, so it may have strings }
function Canonicalize(V: TTagged; out Tag: TTagged): Boolean;
var
  L: TLocale;
  Text: RawByteString;
begin
  Text := ToUtf8(V);
  Result := ParseLocale(Text, L);
  if not Result then
    Exit;
  CanonicalizeLocale(L);
  Tag := StringFromUtf8(L.Tag);
end;

function CanonicalizeTag(V: TTagged): TTagged;
begin
  if not IsString(V) and not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kLanguageID);
  V := v8.object_.ToString(V);
  if not Canonicalize(V, Result) then
    ThrowRangeError(TMessageTemplate.kInvalidLanguageTag, V);
end;

{ of a value, which may be an Intl.Locale }
function TagOf(V: TTagged): TTagged;
begin
  if IsIntl(V, TIntlKind.kLocale) then
    Result := IntlExtra(V)^
  else
    Result := CanonicalizeTag(V);
end;

function CanonicalizeLocaleList(Locales: TTagged): TTagged;
var
  Seen, Value, Tag: TTagged;
  Length, K: Double;
  Count, I: LongInt;
  Key: TPropertyKey;
  IsNew: Boolean;
begin
  if Locales = UndefinedValue then
    Exit(NewFixedArray(0));
  if IsString(Locales) or IsIntl(Locales, TIntlKind.kLocale) then
    Exit(NewArrayOf([TagOf(Locales)]));
  Locales := ToObject(Locales);
  Length := LengthOfArrayLike(Locales);
  Seen := NewFixedArray(4);
  Count := 0;
  K := 0;
  while K < Length do
  begin
    Key := KeyOfNumber(K);
    K := K + 1;
    if not HasProperty(Locales, Key) then
      Continue;
    Value := GetProperty(Locales, Key, Locales);
    Tag := TagOf(Value);
    { each only once }
    IsNew := True;
    for I := 0 to Count - 1 do
      if StringEquals(FixedArray(Seen).Items[I], Tag) then
        IsNew := False;
    if not IsNew then
      Continue;
    if Count = FixedArray(Seen).Length then
      Seen := CopyFixedArray(Seen, Count, 2 * Count);
    FixedArray(Seen).Items[Count] := Tag;
    Inc(Count);
  end;
  Result := NewFixedArray(Count);
  for I := 0 to Count - 1 do
    FixedArray(Result).Items[I] := FixedArray(Seen).Items[I];
end;

procedure ReadLocaleMatcher(Options: TTagged; Method: PAnsiChar);
begin
  GetStringOption(Options, 'localeMatcher', Method, ['best fit', 'lookup'], 0);
end;

const
  kKeyNames: array[TIntlKey] of string[2] = ('ca', 'co', 'hc', 'kf', 'kn', 'nu', 'lb');

function IsOneOf(const S: RawByteString; const List: array of RawByteString): Boolean;
var
  Item: RawByteString;
begin
  for Item in List do
    if Item = S then
      Exit(True);
  Result := False;
end;

{ whether this order of words exists for the language }
function IsCollation(const DataName, Value: RawByteString): Boolean;
var
  Table: TResource;
  I: LongInt;
begin
  Result := False;
  if IsOneOf(Value, ['standard', 'search']) then
    Exit;
  for Table in FindTables('coll', DataName, 'collations') do
    for I := 0 to Table.Count - 1 do
      if CanonicalType('co', Table.Key(I)) = Value then
        Exit(True);
end;

function IsCalendar(const Value: RawByteString): Boolean;
begin
  Result := IsOneOf(Value, ['gregory', 'japanese', 'buddhist', 'roc', 'persian', 'islamic-civil', 'islamic-tbla',
    'islamic-umalqura', 'hebrew', 'chinese', 'indian', 'coptic', 'ethiopic', 'ethioaa', 'iso8601', 'dangi', 'islamic',
      'islamic-rgsa']);
end;

function IsKnownValue(Key: TIntlKey; const DataName, Value: RawByteString): Boolean;
begin
  case Key of
    TIntlKey.kCalendar: Result := IsCalendar(Value);
    TIntlKey.kCollation: Result := IsCollation(DataName, Value);
    TIntlKey.kHourCycle: Result := IsOneOf(Value, ['h11', 'h12', 'h23', 'h24']);
    TIntlKey.kCaseFirst: Result := IsOneOf(Value, ['upper', 'lower', 'false']);
    TIntlKey.kNumeric: Result := IsOneOf(Value, ['true', 'false']);
    TIntlKey.kNumbers: Result := IsNumberingSystem(Value);
  else
    Result := IsOneOf(Value, ['strict', 'normal', 'loose']);
  end;
end;

function IsKnownCalendar(const Name: TIntlWord): Boolean;
begin
  Result := IsCalendar(Name);
end;

function IsKnownNumbers(const Name: TIntlWord): Boolean;
begin
  Result := IsNumberingSystem(Name);
end;

function IsKnownCollation(const DataName, Name: RawByteString): Boolean;
begin
  Result := (Name <> '') and IsCollation(DataName, Name);
end;

function CanonicalWord(const Key: ShortString; const Name: TIntlWord): TIntlWord;
begin
  Result := CanonicalType(Key, Name);
end;

procedure ResolveLocale(Requested: TTagged; Data: TLocaleData; Keys: TIntlKeys; out R: TResolvedLocale);
var
  L, Found: TLocale;
  I: LongInt;
  Tag, Best, Value: RawByteString;
  Key: TIntlKey;
begin
  FillChar(R, SizeOf(R), 0);
  Best := '';
  for I := 0 to FixedArray(Requested).Length - 1 do
  begin
    Tag := ToUtf8(FixedArray(Requested).Items[I]);
    ParseLocale(Tag, L);
    { only its keywords are taken over, and no other extensions }
    Best := BestAvailableLocale(L.BaseName, Data);
    if Best <> '' then
      Break;
  end;
  if Best = '' then
  begin
    Best := DefaultLocale;
    L.Clear;
  end;
  ParseLocale(Best, Found);
  R.DataName := Found.DataName;
  for Key := Low(TIntlKey) to High(TIntlKey) do
  begin
    if not (Key in Keys) or not L.Keyword(kKeyNames[Key], Value) then
      Continue;
    { a key alone means yes }
    if Value = '' then
      Value := 'true';
    if not IsKnownValue(Key, R.DataName, Value) then
      Continue;
    R.Values[Key] := Value;
    if Value = 'true' then
      Value := '';
    Found.SetKeyword(kKeyNames[Key], Value);
  end;
  { this one always stays, as it is another language for ICU }
  if L.Keyword('va', Value) and (Value = 'posix') then
  begin
    Found.SetKeyword('va', Value);
    if R.DataName = 'en_US' then
      R.DataName := 'en_US_POSIX';
  end;
  R.Locale := Found.Tag;
end;

procedure DropKeyword(var R: TResolvedLocale; Key: TIntlKey);
var
  L: TLocale;
begin
  ParseLocale(R.Locale, L);
  L.RemoveKeyword(kKeyNames[Key]);
  R.Locale := L.Tag;
  R.Values[Key] := '';
end;

procedure SetKeyword(var R: TResolvedLocale; Key: TIntlKey; const Value: TIntlWord);
var
  L: TLocale;
begin
  ParseLocale(R.Locale, L);
  L.SetKeyword(kKeyNames[Key], Value);
  R.Locale := L.Tag;
  R.Values[Key] := Value;
end;

{ those of the list for which there are data }
function KeepSupported(Requested: TTagged; Data: TLocaleData): TTagged;
var
  L: TLocale;
  I, Count: LongInt;
begin
  Count := 0;
  for I := 0 to FixedArray(Requested).Length - 1 do
  begin
    ParseLocale(ToUtf8(FixedArray(Requested).Items[I]), L);
    if BestAvailableLocale(L.BaseName, Data) = '' then
      Continue;
    FixedArray(Requested).Items[Count] := FixedArray(Requested).Items[I];
    Inc(Count);
  end;
  Result := NewArrayWithElements(Requested, Count);
end;

function SupportedLocalesOf(const A: TArguments; Data: TLocaleData; Method: PAnsiChar): TTagged;
var
  Requested: TTagged;
begin
  Requested := CanonicalizeLocaleList(A[0]);
  ReadLocaleMatcher(CoerceOptionsToObject(A[1], Method), Method);
  Result := KeepSupported(Requested, Data);
end;

procedure SetHeader(var H: TIntlHeader; Kind: TIntlKind; const R: TResolvedLocale);
begin
  H.Kind := Kind;
  H.Locale := R.Locale;
  H.DataName := R.DataName;
end;

{ --- options --- }

{ whether a string is one or more groups of 3 to 8 letters and digits }
function ReadWord(V: TTagged; out Word_: TIntlWord): Boolean;
var
  Text: RawByteString;
begin
  Text := ToUtf8(V);
  Result := IsTypeSequence(Text);
  Text := LowerAscii(Text);
  { none that is known is longer }
  Word_ := System.Copy(Text, 1, High(Word_));
end;

procedure GetWordOption(Options: TTagged; Name: PAnsiChar; out Word_: TIntlWord);
var
  V: TTagged;
begin
  Word_ := '';
  V := GetStringOption(Options, Name);
  if V = UndefinedValue then
    Exit;
  if not ReadWord(V, Word_) then
    ThrowRangeError(TMessageTemplate.kInvalid, InternalizeAscii(Name), V);
end;

procedure GetDigitOptions(Options: TTagged; MinFraction, MaxFraction: LongInt; IsCompact: Boolean; Method: PAnsiChar;
  out D: TDigitOptions);
const
  kIncrements: array[0..14] of SmallInt = (1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000, 2000, 2500, 5000);
var
  MinFractionValue, MaxFractionValue, MinSignificantValue, MaxSignificantValue: TTagged;
  I, Priority, First, Last: LongInt;
  IsGood, HasSignificant, HasFraction, NeedsSignificant, NeedsFraction: Boolean;
begin
  FillChar(D, SizeOf(D), 0);
  D.MinInteger := GetNumberOption(Options, 'minimumIntegerDigits', 1, 21, 1);
  { these are only looked at later, but a page can see in which order they are read }
  MinFractionValue := GetOption(Options, 'minimumFractionDigits');
  MaxFractionValue := GetOption(Options, 'maximumFractionDigits');
  MinSignificantValue := GetOption(Options, 'minimumSignificantDigits');
  MaxSignificantValue := GetOption(Options, 'maximumSignificantDigits');
  D.Increment := GetNumberOption(Options, 'roundingIncrement', 1, 5000, 1);
  IsGood := False;
  for I := 0 to High(kIncrements) do
    if kIncrements[I] = D.Increment then
      IsGood := True;
  if not IsGood then
    ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, InternalizeAscii('roundingIncrement'));
  D.Rounding := GetStringOption(Options, 'roundingMode', Method, kRoundingModes, Ord(TRounding.kHalfExpand));
  Priority := GetStringOption(Options, 'roundingPriority', Method, ['auto', 'morePrecision', 'lessPrecision'], 0);
  D.HasPriority := Priority <> 0;
  D.StripsZeros := GetStringOption(Options, 'trailingZeroDisplay', Method, ['auto', 'stripIfInteger'], 0) = 1;
  HasSignificant := (MinSignificantValue <> UndefinedValue) or (MaxSignificantValue <> UndefinedValue);
  HasFraction := (MinFractionValue <> UndefinedValue) or (MaxFractionValue <> UndefinedValue);
  NeedsSignificant := True;
  NeedsFraction := True;
  if Priority = 0 then
  begin
    NeedsSignificant := HasSignificant;
    NeedsFraction := not HasSignificant and (HasFraction or not IsCompact);
  end;
  if NeedsSignificant then
  begin
    D.MinSignificant := 1;
    D.MaxSignificant := 21;
    if HasSignificant then
    begin
      D.MinSignificant := DefaultNumberOption(MinSignificantValue, 1, 21, 1, 'minimumSignificantDigits');
      D.MaxSignificant := DefaultNumberOption(MaxSignificantValue, D.MinSignificant, 21, 21,
        'maximumSignificantDigits');
    end;
  end;
  if NeedsFraction then
  begin
    First := MinFraction;
    Last := MaxFraction;
    if HasFraction then
    begin
      First := DefaultNumberOption(MinFractionValue, 0, 100, -1, 'minimumFractionDigits');
      Last := DefaultNumberOption(MaxFractionValue, 0, 100, -1, 'maximumFractionDigits');
      if First < 0 then
      begin
        First := MinFraction;
        if Last < First then
          First := Last;
      end
      else if Last < 0 then
      begin
        Last := MaxFraction;
        if First > Last then
          Last := First;
      end
      else if First > Last then
        ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, InternalizeAscii('maximumFractionDigits'));
    end;
    D.MinFraction := First;
    D.MaxFraction := Last;
  end;
  if not NeedsSignificant and not NeedsFraction then
  begin
    { a short number: two digits, but all of those before the point }
    D.MinSignificant := 1;
    D.MaxSignificant := 2;
    D.RoundingType := TRoundingType.kMorePrecision;
  end
  else if Priority = 1 then
    D.RoundingType := TRoundingType.kMorePrecision
  else if Priority = 2 then
    D.RoundingType := TRoundingType.kLessPrecision
  else if HasSignificant then
    D.RoundingType := TRoundingType.kSignificant;
  if D.Increment = 1 then
    Exit;
  if D.RoundingType <> TRoundingType.kFraction then
    ThrowTypeError(TMessageTemplate.kBadRoundingType);
  if D.MinFraction <> D.MaxFraction then
    ThrowRangeError(TMessageTemplate.kPropertyValueOutOfRange, InternalizeAscii('maximumFractionDigits'));
end;

procedure SetNumberDigits(const D: TDigitOptions; var O: TNumberOptions);
begin
  O.MinInteger := D.MinInteger;
  O.MinFraction := D.MinFraction;
  O.MaxFraction := D.MaxFraction;
  O.MinSignificant := D.MinSignificant;
  O.MaxSignificant := D.MaxSignificant;
  O.RoundingType := D.RoundingType;
  O.Rounding := TRounding(D.Rounding);
  O.RoundingIncrement := D.Increment;
  O.StripsZeros := D.StripsZeros;
end;

{ --- results --- }

procedure AddValue(V: TTagged; Name: PAnsiChar; Value: TTagged);
begin
  CreateDataProperty(V, KeyOfName(InternalizeAscii(Name)), Value, TShouldThrow.kDontThrow);
end;

procedure AddValue(V: TTagged; Name: PAnsiChar; Value: LongInt);
begin
  AddValue(V, Name, Smi(Value));
end;

procedure AddText(V: TTagged; Name: PAnsiChar; const Text: ShortString);
begin
  AddValue(V, Name, NewOneByteString(@Text[1], Length(Text)));
end;

procedure AddText(V: TTagged; Name: PAnsiChar; Text: PAnsiChar);
begin
  AddValue(V, Name, InternalizeAscii(Text));
end;

procedure AddRounding(V: TTagged; const D: TDigitOptions);
begin
  AddValue(V, 'roundingIncrement', D.Increment);
  AddText(V, 'roundingMode', kRoundingModes[D.Rounding]);
  case D.RoundingType of
    TRoundingType.kMorePrecision: AddText(V, 'roundingPriority', PAnsiChar('morePrecision'));
    TRoundingType.kLessPrecision: AddText(V, 'roundingPriority', PAnsiChar('lessPrecision'));
  else
    AddText(V, 'roundingPriority', PAnsiChar('auto'));
  end;
  if D.StripsZeros then
    AddText(V, 'trailingZeroDisplay', PAnsiChar('stripIfInteger'))
  else
    AddText(V, 'trailingZeroDisplay', PAnsiChar('auto'));
end;

function NewPart(Type_: PAnsiChar; const Value: UnicodeString): TTagged;
begin
  Result := NewPlainObject;
  AddText(Result, 'type', Type_);
  AddValue(Result, 'value', StringFromUnicode(Value));
end;

function NewParts(Count: LongInt): TTagged;
begin
  Result := NewArrayWithElements(NewFixedArray(Count), Count);
end;

procedure SetPart(Parts: TTagged; Index: LongInt; Part: TTagged);
begin
  FixedArray(JSObject(Parts).Elements).Items[Index] := Part;
end;

end.
