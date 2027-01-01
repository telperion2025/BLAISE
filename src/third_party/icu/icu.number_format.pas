{ icu.number_format - numbers as people write them in their languages: with currencies and units, short or with powers
  of ten, and from one number to another. After number_formatimpl.cpp, number_patternstring.cpp,
  number_patternmodifier.cpp, number_modifiers.cpp, number_affixutils.cpp, number_compact.cpp, number_grouping.cpp,
  number_rounding.cpp, number_scientific.cpp, number_longnames.cpp, numrange_impl.cpp, formatted_string_builder.cpp,
  formattedval_sbimpl.cpp, dcfmtsym.cpp and ucurr.cpp of ICU 78.3. Copyright (c) 1996 and later Unicode, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here:
  - It has the options that Intl.NumberFormat has, and no others.
  - The chain of small objects that each change one thing is one procedure, Prepare. }
unit icu.number_format;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.decimal_quantity, icu.plurrule, icu.uloc;

type
  { what a character of the result belongs to. Those from kElement on are for lists, times and dates }
  TField = (kLiteral, kInteger, kFraction, kDecimal, kGroup, kCurrency, kPercent, kMinus, kPlus, kExponentSymbol,
    kExponentSign, kExponent, kCompact, kUnit, kApproximately, kElement, kEra, kYear, kRelatedYear, kYearName, kMonth,
    kWeekday, kDay, kDayPeriod, kHour, kMinute, kSecond, kFractionalSecond, kTimeZoneName);

  { to which number of a range it belongs }
  TSource = (kShared, kStart, kEnd);

  { FormattedStringBuilder: a text that knows what each of its characters is }
  TFieldText = record
    Text: UnicodeString;
    { one byte for each character: Ord of its field, and Ord of its source }
    Fields, Sources: RawByteString;
    procedure Clear;
    function Length: SizeInt; inline;
    { Position counts from 0 }
    procedure Insert(Position: SizeInt; const S: UnicodeString; Field: TField);
    procedure InsertText(Position: SizeInt; const T: TFieldText);
    procedure Append(const S: UnicodeString; Field: TField);
    procedure AppendText(const T: TFieldText);
    { all of it belongs to this source }
    procedure Mark(Start, Count: SizeInt; Source: TSource);
  end;

  { characters in a row that belong together }
  TPart = record
    Field: TField;
    Source: TSource;
    Text: UnicodeString;
  end;
  TParts = array of TPart;

  TNumberStyle = (kDecimal, kPercent, kCurrency, kUnit);
  TWidth = (kShort, kNarrow, kLong, kCode);
  TNotation = (kStandard, kScientific, kEngineering, kCompact);
  TGrouping = (kOff, kMin2, kAuto, kAlways);
  TSignDisplay = (kAuto, kNever, kAlways, kExceptZero, kNegative);
  TRoundingType = (kFraction, kSignificant, kMorePrecision, kLessPrecision);

  TNumberOptions = record
    { the name of the language in the data, as in de_AT }
    Locale: RawByteString;
    { as in latn }
    NumberingSystem: RawByteString;
    Style: TNumberStyle;
    { three large letters }
    Currency: RawByteString;
    { of the currency or the unit. kLong is its full name }
    Width: TWidth;
    IsAccounting: Boolean;
    { as in kilometer or kilometer-per-hour }
    Unit_: RawByteString;
    Notation: TNotation;
    IsCompactLong: Boolean;
    Grouping: TGrouping;
    Sign: TSignDisplay;
    MinInteger, MinFraction, MaxFraction, MinSignificant, MaxSignificant: LongInt;
    RoundingType: TRoundingType;
    { this is what Intl does for compact numbers without any other wish: two digits, but all those before the point }
    Rounding: TRounding;
    RoundingIncrement: LongInt;
    StripsZeros: Boolean;
    { the plain one: up to three digits behind the point }
    procedure SetDefaults(const ALocale, ANumberingSystem: RawByteString);
  end;

  { the text before and behind a number }
  TAffixes = record
    Prefix, Suffix: TFieldText;
    { whether a currency that is a word needs a space, as in USD 5 }
    HasSpacing: Boolean;
    { whether the number is not written, as in the Italian mille }
    HidesNumber: Boolean;
    procedure Clear;
    function CodePoints: LongInt;
    function Equals(const Other: TAffixes): Boolean;
    { puts it around these characters, and says how many are new }
    function Apply(var T: TFieldText; Start, Count: SizeInt): SizeInt;
  end;

  TSymbols = record
    Decimal, Group, MoneyDecimal, MoneyGroup, Minus, Plus, Percent, Exponential, Infinity, NaN, Approximately:
      UnicodeString;
    Digits: array[0..9] of UnicodeString;
  end;

  { a number that is ready to be written }
  TPrepared = record
    Quantity: TDecimalQuantity;
    Inner, Middle, Outer: TAffixes;
    { for a long name: which form of it }
    Form: TPluralForm;
    { which pattern of the compact ones }
    Pattern: UnicodeString;
    IsNegative: Boolean;
  end;

  TNumberFormatter = class
  private
    FOptions: TNumberOptions;
    FSymbols: TSymbols;
    FRules: TPluralRules;
    { of the usual pattern, and of the one with an approximate sign }
    FPattern: UnicodeString;
    { how many digits are in the first group, in the others, and how many there must be before the first }
    FGroup1, FGroup2, FMinGroup: LongInt;
    { what is shown for the currency }
    FCurrencySymbol: UnicodeString;
    { for each form of a word: the pattern with the name of the unit }
    FHasLongNames: Boolean;
    FLongNames: array[TPluralForm] of UnicodeString;
    { compact patterns by the power of ten, and 6 for exactly 0 and 7 for exactly 1 }
    FCompact: array[0..20, 0..7] of UnicodeString;
    FCompactExists: array[0..20, 0..7] of Boolean;
    FMultipliers: array[0..20] of LongInt;
    FLargest: LongInt;
    procedure LoadSymbols;
    procedure LoadCompact;
    procedure LoadGrouping;
    procedure LoadLongNames;
    function UnitPatterns(const Name: RawByteString; out Patterns: array of UnicodeString; out PerUnit: UnicodeString):
      Boolean;
    function CompoundPattern(const Name: RawByteString): UnicodeString;
    procedure Round(var Q: TDecimalQuantity);
    function MultiplierFor(Magnitude: LongInt): LongInt;
    function ChooseMultiplier(var Q: TDecimalQuantity): LongInt;
    procedure AffixesOf(const Pattern: UnicodeString; const Q: TDecimalQuantity; IsApproximate: Boolean;
      Literal: TField; out A: TAffixes);
    procedure Unescape(const Affix: UnicodeString; Literal: TField; var T: TFieldText);
    procedure Prepare(const Number: TDecimalQuantity; IsApproximate: Boolean; out P: TPrepared);
    function LongName(Form: TPluralForm): TAffixes;
    procedure WriteDigits(const Q: TDecimalQuantity; var T: TFieldText);
  public
    constructor Create(const Options: TNumberOptions);
    function Format(const Number: TDecimalQuantity): TFieldText;
    { from one number to another, or about one number if both look the same }
    function FormatRange(const First, Second: TDecimalQuantity): TFieldText;
    { the number as it is shown, for the plural forms }
    function Rounded(const Number: TDecimalQuantity): TDecimalQuantity;
    property Options: TNumberOptions read FOptions;
    property Symbols: TSymbols read FSymbols;
  end;

{ the text in pieces, each of one kind. Spaces at the ends of a piece are literals }
function PartsOf(const T: TFieldText): TParts;
{ T without anything else }
function PlainText(const S: UnicodeString; Field: TField): TFieldText;

{ whether it is one of the 45 units that Intl knows }
function IsSimpleUnit(const Name: RawByteString): Boolean;
function SimpleUnitCount: LongInt;
{ they are in order }
function SimpleUnitName(Index: LongInt): RawByteString;
{ how many digits behind the point are usual }
function CurrencyDigits(const Currency: RawByteString): LongInt;
{ '' if there is none. The symbol is the code itself if there is no other }
function CurrencyName(const Locale, Currency: RawByteString; Width: TWidth): UnicodeString;
{ the numbering system of a language: default, or native, traditional and finance. '' if there is none }
function NumberingSystemOf(const Locale, Kind: RawByteString): RawByteString;
{ the numbering system for L: the one that its keyword nu says, or the usual one }
function NumbersOf(const L: TLocale): RawByteString;
{ what stands before the fraction }
function DecimalSeparatorOf(const L: TLocale): UnicodeString;
{ whether there is one with this name and digits from 0 to 9 }
function IsNumberingSystem(const Name: RawByteString): Boolean;
{ the ten digits }
function DigitsOf(const NumberingSystem: RawByteString): UnicodeString;
{ puts the arguments where their numbers stand in braces }
function FillPattern(const Pattern: UnicodeString; const Arguments: array of UnicodeString): UnicodeString;

implementation

uses
  icu.uchar, icu.uresbund;

{ --- texts with fields --- }

procedure TFieldText.Clear;
begin
  Text := '';
  Fields := '';
  Sources := '';
end;

function TFieldText.Length: SizeInt;
begin
  Result := System.Length(Text);
end;

procedure TFieldText.Insert(Position: SizeInt; const S: UnicodeString; Field: TField);
var
  Row: RawByteString;
begin
  if S = '' then
    Exit;
  System.Insert(S, Text, Position + 1);
  Row := '';
  SetLength(Row, System.Length(S));
  FillChar(Row[1], System.Length(Row), Ord(Field));
  System.Insert(Row, Fields, Position + 1);
  FillChar(Row[1], System.Length(Row), Ord(TSource.kShared));
  System.Insert(Row, Sources, Position + 1);
end;

procedure TFieldText.InsertText(Position: SizeInt; const T: TFieldText);
begin
  System.Insert(T.Text, Text, Position + 1);
  System.Insert(T.Fields, Fields, Position + 1);
  System.Insert(T.Sources, Sources, Position + 1);
end;

procedure TFieldText.Append(const S: UnicodeString; Field: TField);
begin
  Insert(Length, S, Field);
end;

procedure TFieldText.AppendText(const T: TFieldText);
begin
  InsertText(Length, T);
end;

procedure TFieldText.Mark(Start, Count: SizeInt; Source: TSource);
begin
  if Count > 0 then
  begin
    { it may share its memory with another text }
    UniqueString(Sources);
    FillChar(Sources[Start + 1], Count, Ord(Source));
  end;
end;

function PlainText(const S: UnicodeString; Field: TField): TFieldText;
begin
  Result.Clear;
  Result.Append(S, Field);
end;

{ what does not count at the ends of a piece: white space, and what cannot be seen }
function IsIgnorable(C: WideChar): Boolean;
begin
  case Ord(C) of
    9..13, 32, $85, $A0, $AD, $34F, $61C, $1680, $180B..$180F, $2000..$200F, $2028..$202F, $205F..$206F, $3000,
      $FEFF: Result := True;
  else
    Result := False;
  end;
end;

function PartsOf(const T: TFieldText): TParts;
var
  { Starts is where the last piece begins }
  I, First, Last, Starts: SizeInt;
  Field: TField;

  procedure Add(Start, Count: SizeInt; F: TField);
  var
    P: ^TPart;
    J: SizeInt;
  begin
    if Count <= 0 then
      Exit;
    { literals in a row are one, also if they were left over from different pieces }
    if (F = TField.kLiteral) and (Result <> nil) and (Result[High(Result)].Field = F) then
      Inc(Count, System.Length(Result[High(Result)].Text))
    else
    begin
      SetLength(Result, System.Length(Result) + 1);
      Starts := Start;
    end;
    P := @Result[High(Result)];
    P.Field := F;
    P.Text := System.Copy(T.Text, Starts, Count);
    { it belongs to one number only if all of it does }
    P.Source := TSource(Ord(T.Sources[Starts]));
    for J := Starts to Starts + Count - 1 do
      if Ord(T.Sources[J]) <> Ord(P.Source) then
        P.Source := TSource.kShared;
  end;

begin
  Result := nil;
  Starts := 1;
  I := 1;
  while I <= T.Length do
  begin
    First := I;
    Field := TField(Ord(T.Fields[I]));
    while (I <= T.Length) and (T.Fields[I] = T.Fields[First]) do
      Inc(I);
    Last := I - 1;
    if Field in [TField.kLiteral, TField.kGroup, TField.kElement] then
    begin
      Add(First, Last - First + 1, Field);
      Continue;
    end;
    while (Last >= First) and IsIgnorable(T.Text[Last]) do
      Dec(Last);
    if Last < First then
    begin
      Add(First, I - First, TField.kLiteral);
      Continue;
    end;
    while IsIgnorable(T.Text[First]) do
    begin
      Add(First, 1, TField.kLiteral);
      Inc(First);
    end;
    Add(First, Last - First + 1, Field);
    Add(Last + 1, I - Last - 1, TField.kLiteral);
  end;
end;

{ SimpleFormatter: with '' for a quote, and quotes around braces that are only braces }
function FillPattern(const Pattern: UnicodeString; const Arguments: array of UnicodeString): UnicodeString;
var
  I: SizeInt;
  InQuotes: Boolean;
begin
  Result := '';
  InQuotes := False;
  I := 1;
  while I <= System.Length(Pattern) do
  begin
    if Pattern[I] = '''' then
    begin
      if (I < System.Length(Pattern)) and (Pattern[I + 1] = '''') then
      begin
        Result := Result + '''';
        Inc(I, 2);
        Continue;
      end;
      if InQuotes or (I < System.Length(Pattern)) and ((Pattern[I + 1] = '{') or (Pattern[I + 1] = '}')) then
      begin
        InQuotes := not InQuotes;
        Inc(I);
        Continue;
      end;
    end
    else if not InQuotes and (Pattern[I] = '{') and (I + 2 <= System.Length(Pattern)) and (Pattern[I + 2] = '}') and
      (Ord(Pattern[I + 1]) - 48 <= High(Arguments)) then
    begin
      Result := Result + Arguments[Ord(Pattern[I + 1]) - 48];
      Inc(I, 3);
      Continue;
    end;
    Result := Result + Pattern[I];
    Inc(I);
  end;
end;

{ --- TAffixes --- }

procedure TAffixes.Clear;
begin
  Prefix.Clear;
  Suffix.Clear;
  HasSpacing := False;
  HidesNumber := False;
end;

function TAffixes.CodePoints: LongInt;
var
  I: SizeInt;
begin
  Result := Prefix.Length + Suffix.Length;
  { two units may be one character }
  for I := 1 to Prefix.Length do
    if (Prefix.Text[I] >= #$DC00) and (Prefix.Text[I] <= #$DFFF) then
      Dec(Result);
  for I := 1 to Suffix.Length do
    if (Suffix.Text[I] >= #$DC00) and (Suffix.Text[I] <= #$DFFF) then
      Dec(Result);
end;

function TAffixes.Equals(const Other: TAffixes): Boolean;
begin
  Result := (Prefix.Text = Other.Prefix.Text) and (Prefix.Fields = Other.Prefix.Fields) and
    (Suffix.Text = Other.Suffix.Text) and (Suffix.Fields = Other.Suffix.Fields);
end;

{ the character that begins or ends here, which may be two units }
function CodePointAt(const S: UnicodeString; Index: SizeInt): LongWord;
begin
  Result := Ord(S[Index]);
  if (Result and $FC00 = $D800) and (Index < System.Length(S)) then
    Result := (Result - $D800) shl 10 + Ord(S[Index + 1]) - $DC00 + $10000
  else if (Result and $FC00 = $DC00) and (Index > 1) then
    Result := (LongWord(Ord(S[Index - 1])) - $D800) shl 10 + Result - $DC00 + $10000;
end;

{ whether a currency ends in something that may not touch a digit: neither a sign nor a space }
function IsWordLike(C: LongWord): Boolean;
begin
  Result := not (u_charType(C) in [TCharCategory.MathSymbol..TCharCategory.OtherSymbol,
    TCharCategory.SpaceSeparator..TCharCategory.ParagraphSeparator]);
end;

function IsDigit(C: LongWord): Boolean;
begin
  Result := u_charType(C) = TCharCategory.DecimalDigitNumber;
end;

function TAffixes.Apply(var T: TFieldText; Start, Count: SizeInt): SizeInt;
var
  Before: SizeInt;
begin
  Before := T.Length;
  if HidesNumber then
  begin
    System.Delete(T.Text, Start + 1, Count);
    System.Delete(T.Fields, Start + 1, Count);
    System.Delete(T.Sources, Start + 1, Count);
    Count := 0;
  end;
  { CurrencySpacingEnabledModifier: USD 5, but $5 }
  if HasSpacing and (Suffix.Length > 0) and (Count > 0) and (TField(Ord(Suffix.Fields[1])) = TField.kCurrency) and
    IsWordLike(CodePointAt(Suffix.Text, 1)) and IsDigit(CodePointAt(T.Text, Start + Count)) then
  begin
    T.Insert(Start + Count, #$A0, TField.kLiteral);
    T.InsertText(Start + Count + 1, Suffix);
  end
  else
    T.InsertText(Start + Count, Suffix);
  if HasSpacing and (Prefix.Length > 0) and (Count > 0) and
    (TField(Ord(Prefix.Fields[Prefix.Length])) = TField.kCurrency) and
    IsWordLike(CodePointAt(Prefix.Text, Prefix.Length)) and IsDigit(CodePointAt(T.Text, Start + 1)) then
    T.Insert(Start, #$A0, TField.kLiteral);
  T.InsertText(Start, Prefix);
  Result := T.Length - Before;
end;

{ --- numbering systems and currencies --- }

function NumberingSystemOf(const Locale, Kind: RawByteString): RawByteString;
begin
  Result := AsciiText(FindText('', Locale, 'NumberElements/' + Kind));
end;

function SystemData(const Name: RawByteString): TResource; inline;
begin
  Result := RootOf(OpenBundle('', 'numberingSystems')).Get('numberingSystems').Get(Name);
end;

function IsNumberingSystem(const Name: RawByteString): Boolean;
var
  Data: TResource;
begin
  Data := SystemData(Name);
  { others, such as Roman numbers, are made by rules }
  Result := Data.Exists and (Data.Get('algorithmic').Int = 0) and (Data.Get('radix').Int = 10);
end;

function DigitsOf(const NumberingSystem: RawByteString): UnicodeString;
begin
  Result := '';
  if IsNumberingSystem(NumberingSystem) then
    Result := SystemData(NumberingSystem).Get('desc').Text;
  if Result = '' then
    Result := '0123456789';
end;

function CurrencyDigits(const Currency: RawByteString): LongInt;
var
  Meta: TResource;
begin
  Meta := RootOf(OpenBundle('curr', 'supplementalData')).Get('CurrencyMeta');
  if Meta.Get(Currency).Exists then
    Result := Meta.Get(Currency).IntAt(0)
  else
    Result := Meta.Get('DEFAULT').IntAt(0);
end;

function CurrencyName(const Locale, Currency: RawByteString; Width: TWidth): UnicodeString;
begin
  Result := '';
  case Width of
    TWidth.kCode: Exit(WideText(Currency));
    TWidth.kLong: Exit(FindText('curr', Locale, 'Currencies/' + Currency + '/1'));
    TWidth.kNarrow: Result := FindText('curr', Locale, 'Currencies%narrow/' + Currency);
  end;
  if Result = '' then
    Result := FindText('curr', Locale, 'Currencies/' + Currency + '/0');
  if Result = '' then
    Result := WideText(Currency);
end;

{ --- patterns --- }

{ where the part with the digits is: from First to Last. What is in quotes does not count }
procedure FindDigits(const Pattern: UnicodeString; out First, Last: SizeInt);
var
  I: SizeInt;
  InQuotes: Boolean;
begin
  First := 0;
  Last := 0;
  InQuotes := False;
  for I := 1 to System.Length(Pattern) do
    if Pattern[I] = '''' then
      InQuotes := not InQuotes
    else if not InQuotes and ((Pattern[I] >= '0') and (Pattern[I] <= '9') or (Pattern[I] = '#') or
      (Pattern[I] = '@') or (First > 0) and ((Pattern[I] = ',') or (Pattern[I] = '.')) or
      (First > 0) and (Pattern[I] = 'E')) then
    begin
      if First = 0 then
        First := I;
      Last := I;
    end
    else if First > 0 then
      Break;
end;

{ the two halves of a pattern: for positive and for negative numbers. The second is '' if there is none }
procedure SplitPattern(const Pattern: UnicodeString; out Positive, Negative: UnicodeString);
var
  I: SizeInt;
  InQuotes: Boolean;
begin
  InQuotes := False;
  for I := 1 to System.Length(Pattern) do
    if Pattern[I] = '''' then
      InQuotes := not InQuotes
    else if (Pattern[I] = ';') and not InQuotes then
    begin
      Positive := System.Copy(Pattern, 1, I - 1);
      Negative := System.Copy(Pattern, I + 1, System.Length(Pattern));
      Exit;
    end;
  Positive := Pattern;
  Negative := '';
end;

{ whether this sign is there outside of quotes }
function HasSign(const Affix: UnicodeString; Sign: WideChar): Boolean;
var
  I: SizeInt;
  InQuotes: Boolean;
begin
  InQuotes := False;
  for I := 1 to System.Length(Affix) do
    if Affix[I] = '''' then
      InQuotes := not InQuotes
    else if (Affix[I] = Sign) and not InQuotes then
      Exit(True);
  Result := False;
end;

{ AffixUtils::unescape: signs become what the language has for them }
procedure TNumberFormatter.Unescape(const Affix: UnicodeString; Literal: TField; var T: TFieldText);
var
  I: SizeInt;
  InQuotes: Boolean;
begin
  InQuotes := False;
  I := 1;
  while I <= System.Length(Affix) do
  begin
    if Affix[I] = '''' then
    begin
      if (I < System.Length(Affix)) and (Affix[I + 1] = '''') then
      begin
        T.Append('''', Literal);
        Inc(I);
      end
      else
        InQuotes := not InQuotes;
    end
    else if InQuotes then
      T.Append(Affix[I], Literal)
    else
      case Affix[I] of
        '-': T.Append(FSymbols.Minus, TField.kMinus);
        '+': T.Append(FSymbols.Plus, TField.kPlus);
        '%': T.Append(FSymbols.Percent, TField.kPercent);
        '~': T.Append(FSymbols.Approximately, TField.kApproximately);
        #$A4:
          begin
            { two of them stand for the code }
            if (I < System.Length(Affix)) and (Affix[I + 1] = #$A4) then
            begin
              T.Append(WideText(FOptions.Currency), TField.kCurrency);
              Inc(I);
            end
            else
              T.Append(FCurrencySymbol, TField.kCurrency);
          end;
      else
        T.Append(Affix[I], Literal);
      end;
    Inc(I);
  end;
end;

type
  { how a sign is shown }
  TSignType = (kPositive, kWithPlus, kNegative);

function SignTypeOf(Display: TSignDisplay; const Q: TDecimalQuantity): TSignType;
begin
  Result := TSignType.kPositive;
  case Display of
    TSignDisplay.kAuto:
      if Q.IsNegative then
        Result := TSignType.kNegative;
    TSignDisplay.kAlways:
      if Q.IsNegative then
        Result := TSignType.kNegative
      else
        Result := TSignType.kWithPlus;
    TSignDisplay.kExceptZero:
      if not Q.IsZero then
        if Q.IsNegative then
          Result := TSignType.kNegative
        else
          Result := TSignType.kWithPlus;
    TSignDisplay.kNegative:
      if Q.IsNegative and not Q.IsZero then
        Result := TSignType.kNegative;
  end;
end;

{ PatternStringUtils::patternInfoToStringBuilder: what is before and behind the digits in a pattern, with the sign }
procedure TNumberFormatter.AffixesOf(const Pattern: UnicodeString; const Q: TDecimalQuantity; IsApproximate: Boolean;
  Literal: TField; out A: TAffixes);
var
  Positive, Negative, Half, Before, Behind, Signs: UnicodeString;
  First, Last: SizeInt;
  Sign: TSignType;
  UsesNegative, PlusForMinus: Boolean;

  { puts Signs where a minus sign is }
  function WithSigns(const Affix: UnicodeString): UnicodeString;
  var
    I: SizeInt;
    InQuotes: Boolean;
  begin
    Result := '';
    InQuotes := False;
    for I := 1 to System.Length(Affix) do
    begin
      if Affix[I] = '''' then
        InQuotes := not InQuotes;
      if (Affix[I] = '-') and not InQuotes then
        Result := Result + Signs
      else
        Result := Result + Affix[I];
    end;
  end;

begin
  A.Clear;
  A.HasSpacing := True;
  SplitPattern(Pattern, Positive, Negative);
  Sign := SignTypeOf(FOptions.Sign, Q);
  PlusForMinus := (Sign = TSignType.kWithPlus) and not HasSign(Positive, '+');
  UsesNegative := (Negative <> '') and ((Sign = TSignType.kNegative) or HasSign(Negative, '-') and
    (PlusForMinus or IsApproximate));
  Signs := '-';
  if IsApproximate then
  begin
    if PlusForMinus then
      Signs := '~+'
    else if Sign = TSignType.kNegative then
      Signs := '~-'
    else
      Signs := '~';
  end
  else if PlusForMinus then
    Signs := '+';
  Half := Positive;
  if UsesNegative then
    Half := Negative;
  FindDigits(Half, First, Last);
  if First = 0 then
  begin
    { only words, as Somali has them for a thousand }
    Before := Half;
    Behind := '';
    A.HidesNumber := True;
  end
  else
  begin
    Before := System.Copy(Half, 1, First - 1);
    Behind := System.Copy(Half, Last + 1, System.Length(Half));
  end;
  if not UsesNegative and ((Sign = TSignType.kNegative) or PlusForMinus or IsApproximate) then
    Before := '-' + Before;
  Unescape(WithSigns(Before), Literal, A.Prefix);
  Unescape(WithSigns(Behind), Literal, A.Suffix);
end;

{ --- what a language has --- }

procedure TNumberOptions.SetDefaults(const ALocale, ANumberingSystem: RawByteString);
begin
  Locale := ALocale;
  NumberingSystem := ANumberingSystem;
  Style := TNumberStyle.kDecimal;
  Currency := '';
  Width := TWidth.kShort;
  IsAccounting := False;
  Unit_ := '';
  Notation := TNotation.kStandard;
  IsCompactLong := False;
  Grouping := TGrouping.kAuto;
  Sign := TSignDisplay.kAuto;
  MinInteger := 1;
  MinFraction := 0;
  MaxFraction := 3;
  MinSignificant := 0;
  MaxSignificant := 0;
  RoundingType := TRoundingType.kFraction;
  Rounding := TRounding.kHalfExpand;
  RoundingIncrement := 1;
  StripsZeros := False;
end;

{ something of the numbering system, or of the usual one }
function NumberElement(const Options: TNumberOptions; const Path: RawByteString): UnicodeString;
begin
  Result := FindText('', Options.Locale, 'NumberElements/' + Options.NumberingSystem + '/' + Path);
  if (Result = '') and (Options.NumberingSystem <> 'latn') then
    Result := FindText('', Options.Locale, 'NumberElements/latn/' + Path);
end;

function NumbersOf(const L: TLocale): RawByteString;
begin
  if not L.Keyword('nu', Result) or not IsNumberingSystem(Result) then
    Result := NumberingSystemOf(L.DataName, 'default');
end;

function DecimalSeparatorOf(const L: TLocale): UnicodeString;
var
  Options: TNumberOptions;
begin
  Options.SetDefaults(L.DataName, NumbersOf(L));
  Result := NumberElement(Options, 'symbols/decimal');
end;

procedure TNumberFormatter.LoadSymbols;
var
  Digits: UnicodeString;
  I, At, Size: LongInt;
  Special: TResource;

  function Symbol(const Name: RawByteString): UnicodeString;
  begin
    Result := NumberElement(FOptions, 'symbols/' + Name);
  end;

begin
  FSymbols.Decimal := Symbol('decimal');
  FSymbols.Group := Symbol('group');
  FSymbols.MoneyDecimal := Symbol('currencyDecimal');
  if FSymbols.MoneyDecimal = '' then
    FSymbols.MoneyDecimal := FSymbols.Decimal;
  FSymbols.MoneyGroup := Symbol('currencyGroup');
  if FSymbols.MoneyGroup = '' then
    FSymbols.MoneyGroup := FSymbols.Group;
  FSymbols.Minus := Symbol('minusSign');
  FSymbols.Plus := Symbol('plusSign');
  FSymbols.Percent := Symbol('percentSign');
  FSymbols.Exponential := Symbol('exponential');
  FSymbols.Infinity := Symbol('infinity');
  FSymbols.NaN := Symbol('nan');
  FSymbols.Approximately := Symbol('approximatelySign');
  Digits := DigitsOf(FOptions.NumberingSystem);
  At := 1;
  for I := 0 to 9 do
  begin
    { a digit may be two units }
    Size := 1;
    if Ord(Digits[At]) and $FC00 = $D800 then
      Size := 2;
    FSymbols.Digits[I] := System.Copy(Digits, At, Size);
    Inc(At, Size);
  end;
  if FOptions.Style <> TNumberStyle.kCurrency then
    Exit;
  FCurrencySymbol := CurrencyName(FOptions.Locale, FOptions.Currency, FOptions.Width);
  { some currencies have separators of their own }
  Special := FindResource('curr', FOptions.Locale, 'Currencies/' + FOptions.Currency);
  if Special.Count > 2 then
  begin
    Special := Special.Item(2);
    FPattern := Special.Item(0).Text;
    FSymbols.MoneyDecimal := Special.Item(1).Text;
    FSymbols.MoneyGroup := Special.Item(2).Text;
  end;
end;

procedure TNumberFormatter.LoadGrouping;
var
  Positive, Negative: UnicodeString;
  First, Last, I: SizeInt;
  { of the last three commas }
  Sizes: array[1..3] of LongInt;
  MinDigits: UnicodeString;
begin
  FGroup1 := 0;
  FGroup2 := 0;
  FMinGroup := 1;
  if FOptions.Grouping = TGrouping.kOff then
    Exit;
  MinDigits := FindText('', FOptions.Locale, 'NumberElements/minimumGroupingDigits');
  if (System.Length(MinDigits) = 1) and (FOptions.Grouping <> TGrouping.kAlways) then
    FMinGroup := Ord(MinDigits[1]) - 48;
  if (FOptions.Grouping = TGrouping.kMin2) and (FMinGroup < 2) then
    FMinGroup := 2;
  SplitPattern(FPattern, Positive, Negative);
  FindDigits(Positive, First, Last);
  Sizes[1] := 0;
  Sizes[2] := -1;
  Sizes[3] := -1;
  for I := First to Last do
    case Positive[I] of
      ',':
        begin
          Sizes[3] := Sizes[2];
          Sizes[2] := Sizes[1];
          Sizes[1] := 0;
        end;
      '.', 'E': Break;
    else
      Inc(Sizes[1]);
    end;
  if Sizes[2] = -1 then
  begin
    { there is no comma at all }
    if FOptions.Grouping <> TGrouping.kAlways then
      Exit;
    Sizes[1] := 3;
  end;
  FGroup1 := Sizes[1];
  FGroup2 := Sizes[1];
  if Sizes[3] <> -1 then
    FGroup2 := Sizes[2];
end;

procedure TNumberFormatter.LoadCompact;
var
  Kind: RawByteString;
  IsMoney: Boolean;

  { False if there is nothing }
  function Load(const System_, Length_: RawByteString): Boolean;
  var
    Tables: TResources;
    Table, Row: TResource;
    I, J, K, Magnitude, Column, Zeros, Start: LongInt;
    Text: UnicodeString;
    Form: TPluralForm;
  begin
    Tables := FindTables('', FOptions.Locale, 'NumberElements/' + System_ + '/' + Length_ + '/' + Kind);
    Result := False;
    for I := 0 to High(Tables) do
    begin
      Table := Tables[I];
      for J := 0 to Table.Count - 1 do
      begin
        { its name is a power of ten }
        Magnitude := System.Length(Table.Key(J)) - 1;
        if Magnitude > 20 then
          Continue;
        Row := Table.Item(J);
        for K := 0 to Row.Count - 1 do
        begin
          if Row.Key(K) = '0' then
            Column := 6
          else if Row.Key(K) = '1' then
            Column := 7
          else if PluralFormOf(Row.Key(K), Form) then
            Column := Ord(Form)
          else
            Continue;
          if FCompactExists[Magnitude, Column] then
            Continue;
          Text := Row.Item(K).Text;
          FCompactExists[Magnitude, Column] := True;
          FCompact[Magnitude, Column] := Text;
          { 0 alone means that the number is written as always }
          if Text = '0' then
          begin
            FCompact[Magnitude, Column] := '';
            Continue;
          end;
          if FMultipliers[Magnitude] <> 0 then
            Continue;
          Start := 1;
          while (Start <= System.Length(Text)) and (Text[Start] <> '0') do
            Inc(Start);
          Zeros := 0;
          while (Start + Zeros <= System.Length(Text)) and (Text[Start + Zeros] = '0') do
            Inc(Zeros);
          if Zeros > 0 then
            FMultipliers[Magnitude] := Zeros - Magnitude - 1;
        end;
        if Magnitude > FLargest then
          FLargest := Magnitude;
        Result := True;
      end;
    end;
  end;

begin
  IsMoney := (FOptions.Style = TNumberStyle.kCurrency) and (FOptions.Width <> TWidth.kLong);
  Kind := 'decimalFormat';
  if IsMoney then
    Kind := 'currencyFormat';
  FLargest := 0;
  if FOptions.IsCompactLong then
    if Load(FOptions.NumberingSystem, 'patternsLong') or (FOptions.NumberingSystem <> 'latn') and
      Load('latn', 'patternsLong') then
      Exit;
  if not Load(FOptions.NumberingSystem, 'patternsShort') then
    Load('latn', 'patternsShort');
end;

{ --- names of units and currencies --- }

function WidthSuffix(Width: TWidth): RawByteString;
begin
  case Width of
    TWidth.kNarrow: Result := 'Narrow';
    TWidth.kLong: Result := '';
  else
    Result := 'Short';
  end;
end;

function TNumberFormatter.CompoundPattern(const Name: RawByteString): UnicodeString;
begin
  Result := FindText('unit', FOptions.Locale, 'units' + WidthSuffix(FOptions.Width) + '/compound/' + Name);
  if Result = '' then
    Result := FindText('unit', FOptions.Locale, 'unitsShort/compound/' + Name);
end;

const
  { in which group of units each is that Intl knows }
  kUnitTypes: array[0..44] of record
    Name, Group: RawByteString;
  end = ((Name: 'acre'; Group: 'area'), (Name: 'bit'; Group: 'digital'), (Name: 'byte'; Group: 'digital'),
    (Name: 'celsius'; Group: 'temperature'), (Name: 'centimeter'; Group: 'length'), (Name: 'day'; Group: 'duration'),
    (Name: 'degree'; Group: 'angle'), (Name: 'fahrenheit'; Group: 'temperature'),
    (Name: 'fluid-ounce'; Group: 'volume'), (Name: 'foot'; Group: 'length'), (Name: 'gallon'; Group: 'volume'),
    (Name: 'gigabit'; Group: 'digital'), (Name: 'gigabyte'; Group: 'digital'), (Name: 'gram'; Group: 'mass'),
    (Name: 'hectare'; Group: 'area'), (Name: 'hour'; Group: 'duration'), (Name: 'inch'; Group: 'length'),
    (Name: 'kilobit'; Group: 'digital'), (Name: 'kilobyte'; Group: 'digital'), (Name: 'kilogram'; Group: 'mass'),
    (Name: 'kilometer'; Group: 'length'), (Name: 'liter'; Group: 'volume'), (Name: 'megabit'; Group: 'digital'),
    (Name: 'megabyte'; Group: 'digital'), (Name: 'meter'; Group: 'length'), (Name: 'microsecond'; Group: 'duration'),
    (Name: 'mile'; Group: 'length'), (Name: 'mile-scandinavian'; Group: 'length'),
    (Name: 'milliliter'; Group: 'volume'), (Name: 'millimeter'; Group: 'length'),
    (Name: 'millisecond'; Group: 'duration'), (Name: 'minute'; Group: 'duration'), (Name: 'month'; Group: 'duration'),
    (Name: 'nanosecond'; Group: 'duration'), (Name: 'ounce'; Group: 'mass'), (Name: 'percent'; Group: 'concentr'),
    (Name: 'petabyte'; Group: 'digital'), (Name: 'pound'; Group: 'mass'), (Name: 'second'; Group: 'duration'),
    (Name: 'stone'; Group: 'mass'), (Name: 'terabit'; Group: 'digital'), (Name: 'terabyte'; Group: 'digital'),
    (Name: 'week'; Group: 'duration'), (Name: 'yard'; Group: 'length'), (Name: 'year'; Group: 'duration'));

  { and the pairs of them that have a name of their own }
  kPairTypes: array[0..4] of record
    Name, Group: RawByteString;
  end = ((Name: 'kilometer-per-hour'; Group: 'speed'), (Name: 'liter-per-kilometer'; Group: 'consumption'),
    (Name: 'meter-per-second'; Group: 'speed'), (Name: 'mile-per-gallon'; Group: 'consumption'),
    (Name: 'mile-per-hour'; Group: 'speed'));

function GroupOfUnit(const Name: RawByteString): RawByteString;
var
  I: LongInt;
begin
  for I := 0 to High(kUnitTypes) do
    if kUnitTypes[I].Name = Name then
      Exit(kUnitTypes[I].Group);
  for I := 0 to High(kPairTypes) do
    if kPairTypes[I].Name = Name then
      Exit(kPairTypes[I].Group);
  Result := '';
end;

function SimpleUnitCount: LongInt;
begin
  Result := Length(kUnitTypes);
end;

function SimpleUnitName(Index: LongInt): RawByteString;
begin
  Result := kUnitTypes[Index].Name;
end;

function IsSimpleUnit(const Name: RawByteString): Boolean;
begin
  Result := (System.Pos('-per-', Name) = 0) and (GroupOfUnit(Name) <> '');
end;

{ getMeasureData: its patterns, one for each form of a word, as in: 0 miles. False if there are none }
function TNumberFormatter.UnitPatterns(const Name: RawByteString; out Patterns: array of UnicodeString;
  out PerUnit: UnicodeString): Boolean;
var
  Tables: TResources;
  I, J: LongInt;
  Path: RawByteString;
  Form: TPluralForm;
begin
  for I := 0 to High(Patterns) do
    Patterns[I] := '';
  PerUnit := '';
  Path := GroupOfUnit(Name);
  Result := False;
  if Path = '' then
    Exit;
  Path := 'units' + WidthSuffix(FOptions.Width) + '/' + Path + '/' + Name;
  Tables := FindTables('unit', FOptions.Locale, Path);
  for I := 0 to High(Tables) do
    for J := 0 to Tables[I].Count - 1 do
      if PluralFormOf(Tables[I].Key(J), Form) then
      begin
        if Patterns[Ord(Form)] = '' then
          Patterns[Ord(Form)] := Tables[I].Item(J).Text;
        Result := True;
      end
      else if (Tables[I].Key(J) = 'per') and (PerUnit = '') then
        PerUnit := Tables[I].Item(J).Text;
end;

{ without spaces at the ends. Marks for the direction stay }
function Trimmed(const S: UnicodeString): UnicodeString;

  function IsWhiteSpace(C: WideChar): Boolean;
  begin
    Result := (C >= #9) and (C <= #13) or
      (u_charType(Ord(C)) in [TCharCategory.SpaceSeparator..TCharCategory.ParagraphSeparator]);
  end;

var
  First, Last: SizeInt;
begin
  First := 1;
  Last := System.Length(S);
  while (First <= Last) and IsWhiteSpace(S[First]) do
    Inc(First);
  while (Last >= First) and IsWhiteSpace(S[Last]) do
    Dec(Last);
  Result := System.Copy(S, First, Last - First + 1);
end;

procedure TNumberFormatter.LoadLongNames;
var
  Patterns, Below: array[0..5] of UnicodeString;
  PerUnit, Ignored: UnicodeString;
  Form: TPluralForm;
  Split: SizeInt;
  Tables: TResources;
  I: LongInt;

  { the pattern for this form, or for all others }
  function WithForm(const List: array of UnicodeString; F: TPluralForm): UnicodeString;
  begin
    Result := List[Ord(F)];
    if Result = '' then
      Result := List[Ord(TPluralForm.kOther)];
  end;

begin
  if FOptions.Style = TNumberStyle.kCurrency then
  begin
    if FOptions.Width <> TWidth.kLong then
      Exit;
    FHasLongNames := True;
    Tables := FindTables('curr', FOptions.Locale, 'CurrencyUnitPatterns');
    for Form := Low(TPluralForm) to High(TPluralForm) do
    begin
      PerUnit := '';
      for I := 0 to High(Tables) do
        if PerUnit = '' then
          PerUnit := Tables[I].Get(kPluralNames[Form]).Text;
      FLongNames[Form] := PerUnit;
    end;
    for Form := Low(TPluralForm) to High(TPluralForm) do
    begin
      if FLongNames[Form] = '' then
        FLongNames[Form] := FLongNames[TPluralForm.kOther];
      { the name in this form }
      PerUnit := FindText('curr', FOptions.Locale, 'CurrencyPlurals/' + FOptions.Currency + '/' +
        kPluralNames[Form]);
      if PerUnit = '' then
        PerUnit := FindText('curr', FOptions.Locale, 'CurrencyPlurals/' + FOptions.Currency + '/other');
      if PerUnit = '' then
        PerUnit := CurrencyName(FOptions.Locale, FOptions.Currency, TWidth.kLong);
      if PerUnit = '' then
        PerUnit := WideText(FOptions.Currency);
      if Form <> TPluralForm.kOther then
        FLongNames[Form] := FillPattern(FLongNames[Form], ['{0}', PerUnit])
      else
        Ignored := PerUnit;
    end;
    FLongNames[TPluralForm.kOther] := FillPattern(FLongNames[TPluralForm.kOther], ['{0}', Ignored]);
    Exit;
  end;
  if FOptions.Style = TNumberStyle.kPercent then
  begin
    { a percent sign is no unit, unless the number is a short one }
    if FOptions.Notation <> TNotation.kCompact then
      Exit;
    FOptions.Unit_ := 'percent';
  end
  else if FOptions.Style <> TNumberStyle.kUnit then
    Exit
  { V8 forgets the second unit then }
  else if ((FOptions.Unit_ = 'percent') or (System.Pos('percent-per-', FOptions.Unit_) = 1)) and
    (FOptions.Width <> TWidth.kLong) and
    (FOptions.Notation <> TNotation.kCompact) then
    Exit;
  FHasLongNames := True;
  if not UnitPatterns(FOptions.Unit_, Patterns, Ignored) then
  begin
    { two units: for the second one there may be a pattern such as 0/h, and otherwise the two are put together }
    Split := System.Pos('-per-', FOptions.Unit_);
    UnitPatterns(System.Copy(FOptions.Unit_, 1, Split - 1), Patterns, Ignored);
    UnitPatterns(System.Copy(FOptions.Unit_, Split + 5, 255), Below, PerUnit);
    if PerUnit = '' then
      PerUnit := FillPattern(CompoundPattern('per'), ['{0}', Trimmed(FillPattern(WithForm(Below, TPluralForm.kOne),
        ['']))]);
    for Form := Low(TPluralForm) to High(TPluralForm) do
      FLongNames[Form] := FillPattern(PerUnit, [WithForm(Patterns, Form)]);
    Exit;
  end;
  for Form := Low(TPluralForm) to High(TPluralForm) do
    FLongNames[Form] := WithForm(Patterns, Form);
end;

{ --- the formatter --- }

constructor TNumberFormatter.Create(const Options: TNumberOptions);
var
  Name: RawByteString;
begin
  inherited Create;
  FOptions := Options;
  FPattern := '';
  LoadSymbols;
  FRules.Open(FOptions.Locale, False);
  LoadLongNames;
  if (FPattern = '') or FHasLongNames then
  begin
    Name := 'decimalFormat';
    if not FHasLongNames then
      case FOptions.Style of
        TNumberStyle.kPercent, TNumberStyle.kUnit: Name := 'percentFormat';
        TNumberStyle.kCurrency:
          if FOptions.IsAccounting then
            Name := 'accountingFormat'
          else
            Name := 'currencyFormat';
      end;
    FPattern := NumberElement(FOptions, 'patterns/' + Name);
  end;
  LoadGrouping;
  if FOptions.Notation = TNotation.kCompact then
    LoadCompact;
end;

{ RoundingImpl::apply }
procedure TNumberFormatter.Round(var Q: TDecimalQuantity);
var
  Position1, Position2, Position, Show1, Show2, Upper, MinFraction: LongInt;

  function First: LongInt;
  begin
    Result := 0;
    if not Q.IsZero then
      Result := Q.Magnitude;
  end;

begin
  if Q.Kind <> TQuantityKind.kFinite then
    Exit;
  MinFraction := 0;
  if FOptions.RoundingIncrement <> 1 then
  begin
    Q.RoundToIncrement(FOptions.RoundingIncrement, -FOptions.MaxFraction, FOptions.Rounding);
    MinFraction := FOptions.MinFraction;
  end
  else
    case FOptions.RoundingType of
      TRoundingType.kFraction:
        begin
          Q.RoundToMagnitude(-FOptions.MaxFraction, FOptions.Rounding);
          MinFraction := FOptions.MinFraction;
        end;
      TRoundingType.kSignificant:
        begin
          Q.RoundToMagnitude(First - FOptions.MaxSignificant + 1, FOptions.Rounding);
          MinFraction := FOptions.MinSignificant - 1 - First;
        end;
    else
      { both ways, and then the one that shows more or fewer digits }
      Position1 := -FOptions.MaxFraction;
      Position2 := First - FOptions.MaxSignificant + 1;
      if (FOptions.RoundingType = TRoundingType.kMorePrecision) = (Position1 < Position2) then
        Position := Position1
      else
        Position := Position2;
      if not Q.IsZero then
      begin
        Upper := Q.Magnitude;
        Q.RoundToMagnitude(Position, FOptions.Rounding);
        { 9.9 has become 10 }
        if not Q.IsZero and (Q.Magnitude <> Upper) and (Position1 = Position2) then
          Inc(Position2);
      end;
      Show1 := FOptions.MinFraction;
      Show2 := FOptions.MinSignificant - 1 - First;
      if (FOptions.RoundingType = TRoundingType.kMorePrecision) = (Position2 <= Position1) then
        MinFraction := Show2
      else
        MinFraction := Show1;
    end;
  if MinFraction < 0 then
    MinFraction := 0;
  if FOptions.StripsZeros and Q.IsInteger then
    Exit;
  Q.MinFraction := MinFraction;
end;

{ how many digits further the point has to go }
function TNumberFormatter.MultiplierFor(Magnitude: LongInt): LongInt;
begin
  case FOptions.Notation of
    TNotation.kScientific: Result := -Magnitude;
    { powers of ten that are multiples of three }
    TNotation.kEngineering: Result := (Magnitude mod 3 + 3) mod 3 - Magnitude;
  else
    if Magnitude < 0 then
      Exit(0);
    if Magnitude > FLargest then
      Magnitude := FLargest;
    Result := FMultipliers[Magnitude];
  end;
end;

{ RoundingImpl::chooseMultiplierAndApply: rounding can make 999.9 a thousand, and then it is another power of ten }
function TNumberFormatter.ChooseMultiplier(var Q: TDecimalQuantity): LongInt;
var
  Magnitude, Other: LongInt;
begin
  Magnitude := Q.Magnitude;
  Result := MultiplierFor(Magnitude);
  Q.Adjust(Result);
  Round(Q);
  if Q.IsZero or (Q.Magnitude = Magnitude + Result) then
    Exit;
  Other := MultiplierFor(Magnitude + 1);
  if Other = Result then
    Exit;
  Q.Adjust(Other - Result);
  Round(Q);
  Result := Other;
end;

{ what is shown for a power of ten: E-7 }
procedure WriteExponent(const S: TSymbols; Exponent: LongInt; var T: TFieldText);
var
  Digits: UnicodeString;
  N: LongInt;
begin
  T.Append(S.Exponential, TField.kExponentSymbol);
  if Exponent < 0 then
    T.Append(S.Minus, TField.kExponentSign);
  N := Abs(Exponent);
  Digits := '';
  repeat
    Digits := S.Digits[N mod 10] + Digits;
    N := N div 10;
  until N = 0;
  T.Append(Digits, TField.kExponent);
end;

{ what stands around the place of the number in a pattern with a name }
function TNumberFormatter.LongName(Form: TPluralForm): TAffixes;
var
  Pattern: UnicodeString;
  Split: SizeInt;
  Field: TField;
begin
  Result.Clear;
  if not FHasLongNames then
    Exit;
  Field := TField.kUnit;
  if FOptions.Style = TNumberStyle.kCurrency then
    Field := TField.kCurrency;
  Pattern := FLongNames[Form];
  Split := System.Pos('{0}', Pattern);
  if Split = 0 then
  begin
    { a word that says how many there are, such as the Arabic one for one hour }
    Result.HidesNumber := True;
    Result.Prefix := PlainText(Pattern, Field);
    Exit;
  end;
  Result.Prefix := PlainText(System.Copy(Pattern, 1, Split - 1), Field);
  Result.Suffix := PlainText(System.Copy(Pattern, Split + 3, System.Length(Pattern)), Field);
end;

procedure TNumberFormatter.Prepare(const Number: TDecimalQuantity; IsApproximate: Boolean; out P: TPrepared);
var
  Q, Shown: TDecimalQuantity;
  IsRounded, HasMiddle: Boolean;
  Magnitude, Multiplier, Column: LongInt;
  Pattern: UnicodeString;
begin
  Q := Number;
  if FOptions.Style = TNumberStyle.kPercent then
    Q.Adjust(2);
  P.Inner.Clear;
  P.Outer.Clear;
  P.Pattern := '';
  P.Form := TPluralForm.kOther;
  IsRounded := False;
  HasMiddle := False;
  if (FOptions.Notation in [TNotation.kScientific, TNotation.kEngineering]) and
    (Q.Kind = TQuantityKind.kFinite) then
  begin
    Multiplier := 0;
    if Q.IsZero then
      Round(Q)
    else
      Multiplier := ChooseMultiplier(Q);
    WriteExponent(FSymbols, -Multiplier, P.Inner.Suffix);
    Q.Exponent := -Multiplier;
    IsRounded := True;
  end;
  if FHasLongNames then
  begin
    { with the digits that will be shown }
    Shown := Q;
    if not IsRounded then
      Round(Shown);
    P.Form := FRules.Select(Shown);
  end;
  if FOptions.Notation = TNotation.kCompact then
  begin
    Magnitude := 0;
    Multiplier := 0;
    if Q.IsZero then
      Round(Q)
    else if Q.Kind = TQuantityKind.kFinite then
    begin
      Multiplier := ChooseMultiplier(Q);
      { also what has become zero stays zero millions }
      if not Q.IsZero then
        Magnitude := Q.Magnitude;
      Dec(Magnitude, Multiplier);
    end;
    IsRounded := True;
    Pattern := '';
    if (Magnitude >= 0) and (Q.Kind = TQuantityKind.kFinite) then
    begin
      if Magnitude > FLargest then
        Magnitude := FLargest;
      Column := -1;
      { some languages have a word for exactly one thousand }
      if Q.IsInteger and (Q.IsZero or not Q.IsNegative and (Q.Magnitude = 0) and (Q.DigitAt(0) = 1)) then
        if FCompactExists[Magnitude, 6 + Q.ToInt64] then
          Column := 6 + Q.ToInt64;
      if Column < 0 then
      begin
        Column := Ord(FRules.Select(Q));
        if not FCompactExists[Magnitude, Column] then
          Column := Ord(TPluralForm.kOther);
      end;
      Pattern := FCompact[Magnitude, Column];
    end;
    if Pattern <> '' then
    begin
      P.Pattern := Pattern;
      HasMiddle := True;
      AffixesOf(Pattern, Q, IsApproximate, TField.kCompact, P.Middle);
    end;
    Q.Exponent := -Multiplier;
  end;
  if not IsRounded then
    Round(Q);
  if not HasMiddle then
    AffixesOf(FPattern, Q, IsApproximate, TField.kLiteral, P.Middle);
  P.Outer := LongName(P.Form);
  if FOptions.MinInteger > Q.MinInteger then
    Q.MinInteger := FOptions.MinInteger;
  P.IsNegative := Q.IsNegative;
  P.Quantity := Q;
end;

{ writeNumber: only the digits and what is between them }
procedure TNumberFormatter.WriteDigits(const Q: TDecimalQuantity; var T: TFieldText);
var
  I, Upper: LongInt;
  Decimal, Group: UnicodeString;
begin
  case Q.Kind of
    TQuantityKind.kInfinity:
      begin
        T.Append(FSymbols.Infinity, TField.kInteger);
        Exit;
      end;
    TQuantityKind.kNaN:
      begin
        T.Append(FSymbols.NaN, TField.kInteger);
        Exit;
      end;
  end;
  Decimal := FSymbols.Decimal;
  Group := FSymbols.Group;
  if FOptions.Style = TNumberStyle.kCurrency then
  begin
    Decimal := FSymbols.MoneyDecimal;
    Group := FSymbols.MoneyGroup;
  end;
  Upper := Q.UpperDisplay;
  for I := Upper downto 0 do
  begin
    T.Append(FSymbols.Digits[Q.DigitAt(I)], TField.kInteger);
    { a separator belongs behind this digit if whole groups follow }
    if (FGroup1 > 0) and (I >= FGroup1) and ((I - FGroup1) mod FGroup2 = 0) and (Upper - FGroup1 + 1 >= FMinGroup) then
      T.Append(Group, TField.kGroup);
  end;
  if Q.LowerDisplay >= 0 then
    Exit;
  T.Append(Decimal, TField.kDecimal);
  for I := -1 downto Q.LowerDisplay do
    T.Append(FSymbols.Digits[Q.DigitAt(I)], TField.kFraction);
end;

function TNumberFormatter.Rounded(const Number: TDecimalQuantity): TDecimalQuantity;
var
  P: TPrepared;
begin
  Prepare(Number, False, P);
  Result := P.Quantity;
end;

function TNumberFormatter.Format(const Number: TDecimalQuantity): TFieldText;
var
  P: TPrepared;
begin
  Prepare(Number, False, P);
  Result.Clear;
  WriteDigits(P.Quantity, Result);
  P.Inner.Apply(Result, 0, Result.Length);
  P.Middle.Apply(Result, 0, Result.Length);
  P.Outer.Apply(Result, 0, Result.Length);
end;

function IsSpace(C: WideChar): Boolean; inline;
begin
  { Pattern_White_Space, which has no spaces that do not break }
  Result := (C = ' ') or (C >= #9) and (C <= #13) or (C = #$85) or (C = #$200E) or (C = #$200F) or (C = #$2028) or
    (C = #$2029);
end;

function TNumberFormatter.FormatRange(const First, Second: TDecimalQuantity): TFieldText;
var
  P1, P2: TPrepared;
  Between, Pattern: UnicodeString;
  Text2: TFieldText;
  JoinsMiddle, Repeats: Boolean;
  Split, Length1, Length2, Start: SizeInt;
begin
  Prepare(First, False, P1);
  Prepare(Second, False, P2);
  Result.Clear;
  if (P1.Quantity.Equals(P2.Quantity) or First.IsZero and Second.IsZero) and P1.Inner.Equals(P2.Inner) and
    P1.Middle.Equals(P2.Middle) then
  begin
    { formatApproximately }
    Prepare(First, True, P1);
    WriteDigits(P1.Quantity, Result);
    P1.Inner.Apply(Result, 0, Result.Length);
    P1.Middle.Apply(Result, 0, Result.Length);
    P1.Outer.Apply(Result, 0, Result.Length);
    Exit;
  end;
  Pattern := NumberElement(FOptions, 'miscPatterns/range');
  if Pattern = '' then
    Pattern := '{0}' + #$2013 + '{1}';
  Split := System.Pos('{1}', Pattern);
  Between := System.Copy(Pattern, 4, Split - 4);
  { what both have alike is written only once, if it is more than one character. A name of a unit always is }
  JoinsMiddle := P1.Middle.Equals(P2.Middle) and (P1.Middle.CodePoints > 1);
  Repeats := (P1.Inner.CodePoints > 0) or not JoinsMiddle and (P1.Middle.CodePoints > 0);
  if Repeats then
  begin
    if not IsSpace(Between[1]) then
      Between := ' ' + Between;
    if not IsSpace(Between[System.Length(Between)]) then
      Between := Between + ' ';
  end;
  WriteDigits(P1.Quantity, Result);
  P1.Inner.Apply(Result, 0, Result.Length);
  Text2.Clear;
  WriteDigits(P2.Quantity, Text2);
  P2.Inner.Apply(Text2, 0, Text2.Length);
  if not JoinsMiddle then
  begin
    P1.Middle.Apply(Result, 0, Result.Length);
    P2.Middle.Apply(Text2, 0, Text2.Length);
  end;
  Length1 := Result.Length;
  Length2 := Text2.Length;
  Result.Append(Between, TField.kLiteral);
  Result.AppendText(Text2);
  Start := 0;
  if JoinsMiddle then
  begin
    P1.Middle.Apply(Result, 0, Result.Length);
    Start := P1.Middle.Prefix.Length;
  end;
  { the name in the form for all that is between the two. It goes behind the text that was put before the number, as in
    the original }
  P1.Outer := LongName(FRules.SelectRange(P1.Form, P2.Form));
  P1.Outer.Apply(Result, Start, Result.Length - Start);
  Inc(Start, P1.Outer.Prefix.Length);
  { the original does not count a space that was added behind a currency, and pages can see that }
  Result.Mark(Start, Length1, TSource.kStart);
  Result.Mark(Start + Length1 + System.Length(Between), Length2, TSource.kEnd);
end;

end.
