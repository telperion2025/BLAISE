{ blink.counter_style - numbers as a list or a counter shows them: with letters,
  with Roman numbers, as a page wants it with @counter-style. After Chromium
  150's third_party/blink/renderer/core/css/counter_style.* and
  counter_style_map.*. Copyright 2020 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: styles are made and resolved when they are asked for,
  and never change after that. speak-as is not there: nothing speaks yet. }
unit blink.counter_style;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.vector, blink.hash_map, blink.atomic_string, blink.css_value, blink.media_values,
  blink.style_rule;

type
  TCounterStyleSystem = (kCyclic, kFixed, kSymbolic, kAlphabetic, kNumeric, kAdditive, kHebrew, kSimpChineseInformal,
    kSimpChineseFormal, kTradChineseInformal, kTradChineseFormal, kKoreanHangulFormal, kKoreanHanjaInformal,
    kKoreanHanjaFormal, kLowerArmenian, kUpperArmenian, kEthiopicNumeric, kUnresolvedExtends);

  TCounterStyleMap = class;

  TCounterStyle = class(TGarbageCollected)
  private type
    TRange = record
      First, Last: LongInt;
    end;
    TIndexes = array of LongInt;
  private
    FRule: TStyleRuleCounterStyle;
    FName: TAtomicString;
    FIsPredefined: Boolean;
    FSystem: TCounterStyleSystem;
    FExtendsName, FFallbackName: TAtomicString;
    FExtended, FFallback: TCounterStyle;
    FIsInFallback: Boolean;
    FFirstSymbolValue: LongInt;
    FSymbols: array of UnicodeString;
    FWeights: array of LongWord;
    FRanges: array of TRange;
    FPrefix, FSuffix, FNegativePrefix, FNegativeSuffix, FPadSymbol: UnicodeString;
    FPadLength: LongInt;
    function RangeContains(Value: LongInt): Boolean;
    function NeedsNegativeSign(Value: LongInt): Boolean;
    { False if it has none for this number }
    function InitialRepresentation(Value: LongInt; out Text: UnicodeString): Boolean;
    function FallbackRepresentation(Value: LongInt): UnicodeString;
    procedure ResolveExtends(Extended: TCounterStyle);
    { nil if the rule does not have the symbols that it needs }
    class function FromRule(Rule: TStyleRuleCounterStyle; Resolver: TMediaValues): TCounterStyle; static;
  public
    procedure Trace(Visitor: TVisitor); override;
    function GenerateRepresentation(Value: LongInt): UnicodeString;
    function GenerateRepresentationWithPrefixAndSuffix(Value: LongInt): UnicodeString;
    { disc, circle, square and the triangles of details: they are drawn, not written }
    function IsPredefinedSymbolMarker: Boolean;
    property Name: TAtomicString read FName;
    property IsPredefined: Boolean read FIsPredefined;
    property System: TCounterStyleSystem read FSystem;
    { nil if it stands by itself }
    property ExtendedStyle: TCounterStyle read FExtended;
    property FallbackStyle: TCounterStyle read FFallback;
    property Prefix: UnicodeString read FPrefix;
    property Suffix: UnicodeString read FSuffix;
  end;

  { those of a page. What it does not have is of the browser }
  TCounterStyleMap = class(TGarbageCollected)
  private type
    TStyles = THashMap<TAtomicString, TCounterStyle>;
  private
    FStyles: TStyles;
    FParent: TCounterStyleMap;
    procedure Resolve(Style: TCounterStyle);
  public
    { Parent is that of the browser, or nil for that one }
    constructor Create(Parent: TCounterStyleMap);
    procedure Trace(Visitor: TVisitor); override;
    { a later one of the same name takes the place of the first }
    procedure Add(Rule: TStyleRuleCounterStyle; Resolver: TMediaValues);
    { nil if there is none }
    function Find(const Name: TAtomicString): TCounterStyle;
    { after all are added }
    procedure ResolveReferences;
  end;

function GetUACounterStyleMap: TCounterStyleMap;
function DecimalCounterStyle: TCounterStyle;

implementation

uses base.strings.string_view, blink.string_view, blink.string_functions, blink.css_property_names,
  blink.css_value_keywords, blink.css_primitive_value, blink.css_parser_mode, blink.css_parser_context,
  blink.css_parser,
  blink.character_break_iterator, blink.ua_counter_style_map;

type
  P = TCSSPropertyID;
  K = TCSSValueID;
  S = TCounterStyleSystem;

const
  { a longer text is not made }
  kCounterLengthLimit = 120;

  kWithSymbols = [S.kCyclic, S.kFixed, S.kSymbolic, S.kAlphabetic, S.kNumeric, S.kAdditive];

{ Those that begin with -internal- are for the style sheet of the browser. }
function SystemOf(Value: TCSSValue): TCounterStyleSystem;
begin
  if Value = nil then Exit(S.kSymbolic);
  if Value is TCSSValuePair then Value := TCSSValuePair(Value).First;
  case TCSSIdentifierValue(Value).ValueID of
    K.kCyclic: Result := S.kCyclic;
    K.kFixed: Result := S.kFixed;
    K.kAlphabetic: Result := S.kAlphabetic;
    K.kNumeric: Result := S.kNumeric;
    K.kAdditive: Result := S.kAdditive;
    K.kInternalHebrew: Result := S.kHebrew;
    K.kInternalSimpChineseInformal: Result := S.kSimpChineseInformal;
    K.kInternalSimpChineseFormal: Result := S.kSimpChineseFormal;
    K.kInternalTradChineseInformal: Result := S.kTradChineseInformal;
    K.kInternalTradChineseFormal: Result := S.kTradChineseFormal;
    K.kInternalKoreanHangulFormal: Result := S.kKoreanHangulFormal;
    K.kInternalKoreanHanjaInformal: Result := S.kKoreanHanjaInformal;
    K.kInternalKoreanHanjaFormal: Result := S.kKoreanHanjaFormal;
    K.kInternalLowerArmenian: Result := S.kLowerArmenian;
    K.kInternalUpperArmenian: Result := S.kUpperArmenian;
    K.kInternalEthiopicNumeric: Result := S.kEthiopicNumeric;
    K.kExtends: Result := S.kUnresolvedExtends;
  else
    Result := S.kSymbolic;
  end;
end;

{ A string or a name; both are used as text. }
function SymbolText(Value: TCSSValue): UnicodeString;
begin
  if Value is TCSSStringValue then Result := TCSSStringValue(Value).Value
  else Result := TCSSCustomIdentValue(Value).Value.Text;
end;

{ --- the systems. Each gives the places of the symbols, or none if it cannot say the number --- }

type
  TIndexes = array of LongInt;

{ The same symbol several times. }
function Repeated(Index, Count: LongInt): TIndexes;
var I: LongInt;
begin
  SetLength(Result, Count);
  for I := 0 to Count - 1 do Result[I] := Index;
end;

{ Begins again after the last symbol; bullets are like that. }
function CyclicAlgorithm(Value, Count: LongInt): TIndexes;
begin
  Value := Value mod Count - 1;
  if Value < 0 then Inc(Value, Count);
  Result := Repeated(Value, 1);
end;

{ Each symbol once. }
function FixedAlgorithm(Value, First, Count: LongInt): TIndexes;
begin
  if (Value < First) or (Int64(Value) - First >= Count) then Exit(nil);
  Result := Repeated(Value - First, 1);
end;

{ a, b, c, aa, bb, cc, aaa and so on. }
function SymbolicAlgorithm(Value: LongWord; Count: LongInt): TIndexes;
var Repetitions: Int64;
begin
  if Value = 0 then Exit(nil);
  Repetitions := (Int64(Value) + Count - 1) div Count;
  if Repetitions > kCounterLengthLimit then Exit(nil);
  Result := Repeated((Value - 1) mod LongWord(Count), Repetitions);
end;

{ Digits, or letters as for the columns of a spreadsheet: a to z, then aa, ab. }
function PositionalAlgorithm(Value: LongWord; Count: LongInt; IsNumeric: Boolean): TIndexes;
begin
  Result := nil;
  if Value = 0 then
  begin
    if IsNumeric then Result := Repeated(0, 1);
    Exit;
  end;
  while Value > 0 do
  begin
    if not IsNumeric then Dec(Value);
    Insert(LongInt(Value mod LongWord(Count)), Result, 0);
    Value := Value div LongWord(Count);
  end;
end;

{ As with Roman numbers: the largest weight as often as it fits, then the next. }
function AdditiveAlgorithm(Value: LongWord; const Weights: array of LongWord): TIndexes;
var I: LongInt; Repetitions: LongWord;
begin
  Result := nil;
  if Value = 0 then
  begin
    if Weights[High(Weights)] = 0 then Result := Repeated(High(Weights), 1);
    Exit;
  end;
  for I := 0 to High(Weights) do
  begin
    if (Value = 0) or (Weights[I] = 0) then Break;
    Repetitions := Value div Weights[I];
    if Int64(Length(Result)) + Repetitions > kCounterLengthLimit then Exit(nil);
    if Repetitions > 0 then Result := Concat(Result, Repeated(I, Repetitions));
    Value := Value mod Weights[I];
  end;
  if Value > 0 then Result := nil;
end;

type
  TCJKLanguage = (kChinese, kKorean);
  Lang = TCJKLanguage;

  { the characters for 10,000 and its powers, each of two; then for 10, 100 and 1,000; then the digits }
  TCJKTable = array[1..19] of Word;

const
  kSecondGroupMarker = 1;
  kSecondDigitMarker = 7;
  kDigit0 = 10;

  kSimpChineseInformalTable: TCJKTable = ($4E07, 0, $4EBF, 0, $4E07, $4EBF, $5341, $767E, $5343, $96F6, $4E00, $4E8C,
    $4E09, $56DB, $4E94, $516D, $4E03, $516B, $4E5D);
  kSimpChineseFormalTable: TCJKTable = ($4E07, 0, $4EBF, 0, $4E07, $4EBF, $62FE, $4F70, $4EDF, $96F6, $58F9, $8D30,
    $53C1, $8086, $4F0D, $9646, $67D2, $634C, $7396);
  kTradChineseInformalTable: TCJKTable = ($842C, 0, $5104, 0, $5146, 0, $5341, $767E, $5343, $96F6, $4E00, $4E8C,
    $4E09, $56DB, $4E94, $516D, $4E03, $516B, $4E5D);
  kTradChineseFormalTable: TCJKTable = ($842C, 0, $5104, 0, $5146, 0, $62FE, $4F70, $4EDF, $96F6, $58F9, $8CB3,
    $53C3, $8086, $4F0D, $9678, $67D2, $634C, $7396);
  kKoreanHangulFormalTable: TCJKTable = ($B9CC, 0, $C5B5, 0, $C870, 0, $C2ED, $BC31, $CC9C, $C601, $C77C, $C774,
    $C0BC, $C0AC, $C624, $C721, $CE60, $D314, $AD6C);
  kKoreanHanjaInformalTable: TCJKTable = ($842C, 0, $5104, 0, $5146, 0, $5341, $767E, $5343, $96F6, $4E00, $4E8C,
    $4E09, $56DB, $4E94, $516D, $4E03, $516B, $4E5D);
  kKoreanHanjaFormalTable: TCJKTable = ($842C, 0, $5104, 0, $5146, 0, $62FE, $767E, $4EDF, $96F6, $58F9, $8CB3,
    $53C3, $56DB, $4E94, $516D, $4E03, $516B, $4E5D);

{ In groups of four digits, each digit with a character for ten, hundred or thousand after it, and each group with one
  for ten thousand and so on. }
function CJKIdeographicAlgorithm(Number: LongWord; const Table: TCJKTable; Language: TCJKLanguage; IsInformal:
  Boolean): UnicodeString;
const
  { four digits, the marker of each but the last, and the two of the group }
  kGroupLength = 9;
var
  { 0 is for nothing }
  Buffer: array[0..4 * kGroupLength - 1] of LongInt;
  Group, I, Digit, Last, A: LongInt;
  GroupValue: LongWord;
  TrailingZero, DropOne: Boolean;

  { A digit with its marker. Several zeros next to each other are written once, and none at the end. }
  procedure PutDigit(Place, Marker: LongInt);
  begin
    DropOne := (Language = Lang.kKorean) and IsInformal and (Digit = 1);
    if ((Digit > 0) and not DropOne) or ((Digit = 0) and not TrailingZero) then
      Buffer[Group + Place] := kDigit0 + Digit;
    TrailingZero := TrailingZero and (Digit = 0);
    if Digit > 0 then Buffer[Group + Place + 1] := Marker;
  end;

begin
  if Number = 0 then Exit(WideChar(Table[kDigit0]));
  FillChar(Buffer, SizeOf(Buffer), 0);
  for I := 0 to 3 do
  begin
    GroupValue := Number mod 10000;
    Number := Number div 10000;
    { from the end }
    Group := (3 - I) * kGroupLength;
    if (GroupValue > 0) and (I > 0) then
    begin
      { as in Chromium, where a group has two characters at the most }
      Buffer[Group + 8] := kSecondGroupMarker + I;
      Buffer[Group + 7] := kSecondGroupMarker - 1 + I;
    end;
    Digit := GroupValue mod 10;
    TrailingZero := (Language = Lang.kChinese) and (Digit = 0);
    if (Digit > 0) and not ((Language = Lang.kKorean) and IsInformal and (Digit = 1) and (I > 0)) then
      Buffer[Group + 6] := kDigit0 + Digit;
    if (Number <> 0) or (GroupValue > 9) then
    begin
      Digit := GroupValue div 10 mod 10;
      PutDigit(4, kSecondDigitMarker);
    end;
    if (Number <> 0) or (GroupValue > 99) then
    begin
      Digit := GroupValue div 100 mod 10;
      PutDigit(2, kSecondDigitMarker + 1);
    end;
    if (Number <> 0) or (GroupValue > 999) then
    begin
      Digit := GroupValue div 1000;
      DropOne := TrailingZero;
      PutDigit(0, kSecondDigitMarker + 2);
      { the last digit does not count for that }
      TrailingZero := DropOne;
      DropOne := False;
    end;
    if TrailingZero and (I > 0) then
    begin
      Buffer[Group + 6] := Buffer[Group + 7];
      Buffer[Group + 7] := Buffer[Group + 8];
      Buffer[Group + 8] := kDigit0;
    end;
    { ten is not one ten }
    if (Language = Lang.kChinese) and IsInformal and (GroupValue < 20) then Buffer[Group + 4] := 0;
    if Number = 0 then Break;
  end;
  Result := '';
  Last := 0;
  for A in Buffer do
  begin
    if A = 0 then Continue;
    if (A <> kDigit0) or ((Language = Lang.kChinese) and (Last <> kDigit0)) then
      if Table[A] <> 0 then
      begin
        Result := Result + WideChar(Table[A]);
        if (Language = Lang.kKorean) and ((A = 1) or (A = 3) or (A = 5)) then Result := Result + ' ';
      end;
    Last := A;
  end;
  if ((Language = Lang.kChinese) and (Last = kDigit0)) or (Result[Length(Result)] = ' ') then
    SetLength(Result, Length(Result) - 1);
end;

{ https://drafts.csswg.org/css-counter-styles-3/#hebrew: letters for hundreds, tens and ones. }
function HebrewAlgorithmUnder1000(Number: LongWord): UnicodeString;
const kTens: array[1..9] of Word = (1497, 1499, 1500, 1502, 1504, 1505, 1506, 1508, 1510);
begin
  Result := StringOfChar(WideChar(1514), Number div 400);
  Number := Number mod 400;
  if Number >= 100 then Result := Result + WideChar(1511 + Number div 100 - 1);
  Number := Number mod 100;
  { the letters for 10 and 5 would be a name of God }
  if (Number = 15) or (Number = 16) then Exit(Result + WideChar(1487 + 9) + WideChar(1487 + Number - 9));
  if Number >= 10 then Result := Result + WideChar(kTens[Number div 10]);
  if Number mod 10 > 0 then Result := Result + WideChar(1487 + Number mod 10);
end;

function HebrewAlgorithm(Number: LongWord): UnicodeString;
begin
  if Number > 999999 then Exit('');
  if Number = 0 then Exit(#$05D0#$05E4#$05E1);
  if Number <= 999 then Exit(HebrewAlgorithmUnder1000(Number));
  Result := HebrewAlgorithmUnder1000(Number div 1000) + #$05F3 + HebrewAlgorithmUnder1000(Number mod 1000);
end;

{ AddCircumflex: ten thousand times as much is written with a mark above the letter. }
function ArmenianAlgorithmUnder10000(Number: LongWord; IsUpper, AddCircumflex: Boolean): UnicodeString;
var Lower: LongWord; Text: UnicodeString;

  procedure Put(Letter: LongWord);
  begin
    Text := Text + WideChar(Letter + Lower);
    if AddCircumflex then Text := Text + #$0302;
  end;

begin
  Text := '';
  if IsUpper then Lower := 0 else Lower := $30;
  if Number div 1000 = 7 then Put($0552)
  else if Number >= 1000 then Put($054C - 1 + Number div 1000);
  if Number div 100 mod 10 > 0 then Put($0543 - 1 + Number div 100 mod 10);
  if Number div 10 mod 10 > 0 then Put($053A - 1 + Number div 10 mod 10);
  if Number mod 10 > 0 then Put($0531 - 1 + Number mod 10);
  Result := Text;
end;

function ArmenianAlgorithm(Number: LongWord; IsUpper: Boolean): UnicodeString;
begin
  if (Number = 0) or (Number > 99999999) then Exit('');
  Result := ArmenianAlgorithmUnder10000(Number div 10000, IsUpper, True) +
    ArmenianAlgorithmUnder10000(Number mod 10000, IsUpper, False);
end;

{ https://drafts.csswg.org/css-counter-styles-3/#ethiopic-numeric-counter-style: in groups of two digits. }
function EthiopicNumericAlgorithm(Value: LongWord): UnicodeString;
var OddGroup: Boolean; GroupValue: LongWord;
begin
  if Value = 0 then Exit('');
  if Value < 10 then Exit(WideChar($1369 + Value - 1));
  Result := '';
  OddGroup := False;
  while Value > 0 do
  begin
    GroupValue := Value mod 100;
    Value := Value div 100;
    if not OddGroup then Result := #$137C + Result
    else if GroupValue > 0 then Result := #$137B + Result;
    if (GroupValue > 1) or ((GroupValue = 1) and (Value > 0) and not OddGroup) then
    begin
      if GroupValue mod 10 > 0 then Result := WideChar($1369 + GroupValue mod 10 - 1) + Result;
      if GroupValue div 10 > 0 then Result := WideChar($1372 + GroupValue div 10 - 1) + Result;
    end;
    OddGroup := not OddGroup;
  end;
  { the mark of the last group says nothing }
  SetLength(Result, Length(Result) - 1);
end;

{ --- TCounterStyle --- }

{ Reads the @counter-style rule. Nil if it says nothing usable. }
class function TCounterStyle.FromRule(Rule: TStyleRuleCounterStyle; Resolver: TMediaValues): TCounterStyle;
var
  Value: TCSSValue;
  List: TCSSValueList;
  I: LongInt;

  function Descriptor(ID: TCSSPropertyID): TCSSValue;
  begin
    Result := Rule.Properties.GetPropertyCSSValue(ID);
  end;

  function NumberOf(From: TCSSValue): LongInt;
  begin
    Result := TCSSPrimitiveValue(From).ComputeInteger(Resolver);
  end;

begin
  Value := Descriptor(P.kSystem);
  Result := TCounterStyle.Create;
  Result.FRule := Rule;
  Result.FName := Rule.Name;
  Result.FSystem := SystemOf(Value);
  { How it is if the rule does not say anything else. }
  Result.FFallbackName := TAtomicString.Create('decimal');
  Result.FSuffix := '. ';
  Result.FNegativePrefix := '-';
  Result.FFirstSymbolValue := 1;
  if Result.FSystem = S.kUnresolvedExtends then
  begin
    if (Descriptor(P.kSymbols) <> nil) or (Descriptor(P.kAdditiveSymbols) <> nil) then Exit(nil);
    Result.FExtendsName := TCSSCustomIdentValue(TCSSValuePair(Value).Second).Value;
  end;
  if (Result.FSystem = S.kFixed) and (Value is TCSSValuePair) then
    Result.FFirstSymbolValue := NumberOf(TCSSValuePair(Value).Second);
  if Result.FSystem in kWithSymbols then
  begin
    if Result.FSystem = S.kAdditive then List := TCSSValueList(Descriptor(P.kAdditiveSymbols))
    else List := TCSSValueList(Descriptor(P.kSymbols));
    if (List = nil) or (List.Count = 0) then Exit(nil);
    if (List.Count = 1) and (Result.FSystem in [S.kAlphabetic, S.kNumeric]) then Exit(nil);
    SetLength(Result.FSymbols, List.Count);
    if Result.FSystem = S.kAdditive then SetLength(Result.FWeights, List.Count);
    for I := 0 to List.Count - 1 do
      if Result.FSystem = S.kAdditive then
      begin
        Result.FWeights[I] := NumberOf(TCSSValuePair(List[I]).First);
        Result.FSymbols[I] := SymbolText(TCSSValuePair(List[I]).Second);
      end
      else Result.FSymbols[I] := SymbolText(List[I]);
  end;
  Value := Descriptor(P.kFallback);
  if Value <> nil then Result.FFallbackName := TCSSCustomIdentValue(Value).Value;
  Value := Descriptor(P.kNegative);
  if Value is TCSSValuePair then
  begin
    Result.FNegativePrefix := SymbolText(TCSSValuePair(Value).First);
    Result.FNegativeSuffix := SymbolText(TCSSValuePair(Value).Second);
  end
  else if Value <> nil then Result.FNegativePrefix := SymbolText(Value);
  Value := Descriptor(P.kPad);
  if Value <> nil then
  begin
    Result.FPadLength := NumberOf(TCSSValuePair(Value).First);
    Result.FPadSymbol := SymbolText(TCSSValuePair(Value).Second);
  end;
  Value := Descriptor(P.kRange);
  if Value is TCSSValueList then
  begin
    List := TCSSValueList(Value);
    SetLength(Result.FRanges, List.Count);
    for I := 0 to List.Count - 1 do
    begin
      { no number is infinite }
      Value := TCSSValuePair(List[I]).First;
      if Value is TCSSIdentifierValue then Result.FRanges[I].First := Low(LongInt)
      else Result.FRanges[I].First := NumberOf(Value);
      Value := TCSSValuePair(List[I]).Second;
      if Value is TCSSIdentifierValue then Result.FRanges[I].Last := High(LongInt)
      else Result.FRanges[I].Last := NumberOf(Value);
    end;
  end;
  Value := Descriptor(P.kPrefix);
  if Value <> nil then Result.FPrefix := SymbolText(Value);
  Value := Descriptor(P.kSuffix);
  if Value <> nil then Result.FSuffix := SymbolText(Value);
end;

procedure TCounterStyle.Trace(Visitor: TVisitor);
begin
  inherited;
  Visitor.Trace(FRule);
  Visitor.Trace(FExtended);
  Visitor.Trace(FFallback);
end;

{ Takes from the other style whatever this one does not say itself. }
procedure TCounterStyle.ResolveExtends(Extended: TCounterStyle);

  function Has(ID: TCSSPropertyID): Boolean;
  begin
    Result := FRule.Properties.GetPropertyCSSValue(ID) <> nil;
  end;

begin
  FExtended := Extended;
  FSystem := Extended.FSystem;
  if FSystem = S.kFixed then FFirstSymbolValue := Extended.FFirstSymbolValue;
  if not Has(P.kFallback) then FFallbackName := Extended.FFallbackName;
  FSymbols := Extended.FSymbols;
  FWeights := Extended.FWeights;
  if not Has(P.kNegative) then
  begin
    FNegativePrefix := Extended.FNegativePrefix;
    FNegativeSuffix := Extended.FNegativeSuffix;
  end;
  if not Has(P.kPad) then
  begin
    FPadLength := Extended.FPadLength;
    FPadSymbol := Extended.FPadSymbol;
  end;
  if not Has(P.kRange) then FRanges := Extended.FRanges;
  if not Has(P.kPrefix) then FPrefix := Extended.FPrefix;
  if not Has(P.kSuffix) then FSuffix := Extended.FSuffix;
end;

{ Which numbers it can write. }
function TCounterStyle.RangeContains(Value: LongInt): Boolean;
var Range: TRange;
begin
  if Length(FRanges) > 0 then
  begin
    for Range in FRanges do
      if (Value >= Range.First) and (Value <= Range.Last) then Exit(True);
    Exit(False);
  end;
  case FSystem of
    S.kSymbolic, S.kAlphabetic, S.kEthiopicNumeric: Result := Value >= 1;
    S.kAdditive: Result := Value >= 0;
    S.kHebrew: Result := (Value >= 0) and (Value <= 999999);
    S.kLowerArmenian, S.kUpperArmenian: Result := (Value >= 1) and (Value <= 99999999);
  else
    Result := True;
  end;
end;

function TCounterStyle.NeedsNegativeSign(Value: LongInt): Boolean;
begin
  Result := (Value < 0) and not (FSystem in [S.kCyclic, S.kFixed]);
end;

{ Without sign and filling. False if it cannot write this number. }
function TCounterStyle.InitialRepresentation(Value: LongInt; out Text: UnicodeString): Boolean;
var
  AbsValue: LongWord;
  Indexes: blink.counter_style.TIndexes;
  I: LongInt;
begin
  Text := '';
  if not RangeContains(Value) then Exit(False);
  AbsValue := Abs(Int64(Value));
  if FSystem in kWithSymbols then
  begin
    case FSystem of
      S.kCyclic: Indexes := CyclicAlgorithm(Value, Length(FSymbols));
      S.kFixed: Indexes := FixedAlgorithm(Value, FFirstSymbolValue, Length(FSymbols));
      S.kSymbolic: Indexes := SymbolicAlgorithm(AbsValue, Length(FSymbols));
      S.kAlphabetic: Indexes := PositionalAlgorithm(AbsValue, Length(FSymbols), False);
      S.kNumeric: Indexes := PositionalAlgorithm(AbsValue, Length(FSymbols), True);
    else
      Indexes := AdditiveAlgorithm(AbsValue, FWeights);
    end;
    for I in Indexes do Text := Text + FSymbols[I];
    Exit(Length(Indexes) > 0);
  end;
  case FSystem of
    S.kHebrew: Text := HebrewAlgorithm(AbsValue);
    S.kSimpChineseInformal:
      Text := CJKIdeographicAlgorithm(AbsValue, kSimpChineseInformalTable, Lang.kChinese, True);
    S.kSimpChineseFormal: Text := CJKIdeographicAlgorithm(AbsValue, kSimpChineseFormalTable, Lang.kChinese, False);
    S.kTradChineseInformal:
      Text := CJKIdeographicAlgorithm(AbsValue, kTradChineseInformalTable, Lang.kChinese, True);
    S.kTradChineseFormal: Text := CJKIdeographicAlgorithm(AbsValue, kTradChineseFormalTable, Lang.kChinese, False);
    S.kKoreanHangulFormal: Text := CJKIdeographicAlgorithm(AbsValue, kKoreanHangulFormalTable, Lang.kKorean, False);
    S.kKoreanHanjaInformal: Text := CJKIdeographicAlgorithm(AbsValue, kKoreanHanjaInformalTable, Lang.kKorean, True);
    S.kKoreanHanjaFormal: Text := CJKIdeographicAlgorithm(AbsValue, kKoreanHanjaFormalTable, Lang.kKorean, False);
    S.kLowerArmenian: Text := ArmenianAlgorithm(AbsValue, False);
    S.kUpperArmenian: Text := ArmenianAlgorithm(AbsValue, True);
    S.kEthiopicNumeric: Text := EthiopicNumericAlgorithm(AbsValue);
  end;
  Result := Text <> '';
end;

{ By the style that is to be used instead. }
function TCounterStyle.FallbackRepresentation(Value: LongInt): UnicodeString;
begin
  { it may be that they ask each other }
  if FIsInFallback or (FFallback = nil) then Exit(DecimalCounterStyle.GenerateRepresentation(Value));
  FIsInFallback := True;
  Result := FFallback.GenerateRepresentation(Value);
  FIsInFallback := False;
end;

{ https://drafts.csswg.org/css-counter-styles-3/#generate-a-counter }
function TCounterStyle.GenerateRepresentation(Value: LongInt): UnicodeString;
var
  Initial: UnicodeString;
  Count: LongInt;
begin
  if (FPadLength > kCounterLengthLimit) or not InitialRepresentation(Value, Initial) then
    Exit(FallbackRepresentation(Value));
  Count := NumGraphemeClusters(SV(Initial));
  if NeedsNegativeSign(Value) then
    Inc(Count, NumGraphemeClusters(SV(FNegativePrefix)) + NumGraphemeClusters(SV(FNegativeSuffix)));
  Result := '';
  if NeedsNegativeSign(Value) then Result := FNegativePrefix;
  for Count := Count to FPadLength - 1 do Result := Result + FPadSymbol;
  Result := Result + Initial;
  if NeedsNegativeSign(Value) then Result := Result + FNegativeSuffix;
end;

function TCounterStyle.GenerateRepresentationWithPrefixAndSuffix(Value: LongInt): UnicodeString;
begin
  Result := FPrefix + GenerateRepresentation(Value) + FSuffix;
end;

{ These are drawn as shapes and not written with a font. }
function TCounterStyle.IsPredefinedSymbolMarker: Boolean;
begin
  Result := FIsPredefined and ((FName.Text = 'disc') or (FName.Text = 'square') or (FName.Text = 'circle') or
    (FName.Text = 'disclosure-open') or (FName.Text = 'disclosure-closed'));
end;

{ --- TCounterStyleMap --- }

{ Parent is the one to look in next, that of the document or of the browser. }
constructor TCounterStyleMap.Create(Parent: TCounterStyleMap);
begin
  FParent := Parent;
end;

procedure TCounterStyleMap.Trace(Visitor: TVisitor);
var Entry: TStyles.PEntry;
begin
  inherited;
  Visitor.Trace(FParent);
  for Entry in FStyles do Visitor.Trace(Entry^.Value);
end;

procedure TCounterStyleMap.Add(Rule: TStyleRuleCounterStyle; Resolver: TMediaValues);
var Style: TCounterStyle;
begin
  Style := TCounterStyle.FromRule(Rule, Resolver);
  if Style <> nil then FStyles.Set_(Rule.Name, Style);
end;

{ In this scope, then outward, at last among those of the browser. }
function TCounterStyleMap.Find(const Name: TAtomicString): TCounterStyle;
var
  Entry: TStyles.PEntry;
  Text: UnicodeString;
  Contents: TStyleSheetContents;
  Values: TMediaValues;
begin
  Entry := FStyles.Find(Name);
  if Entry <> nil then Exit(Entry^.Value);
  if FParent <> nil then Exit(FParent.Find(Name));
  { one of the browser that nobody has asked for yet }
  Text := UACounterStyleText(Name.Text);
  if Text = '' then Exit(nil);
  Contents := TStyleSheetContents.Create(TCSSParserContext.Create(kUASheetMode));
  ParseStyleSheet('@counter-style ' + Name.Text + '{' + Text + '}', Contents);
  Values := TMediaValues.Create(TMediaValuesData.Create(0, 0));
  try
    Result := TCounterStyle.FromRule(TStyleRuleCounterStyle(Contents[0]), Values);
  finally
    Values.Free;
  end;
  Result.FIsPredefined := True;
  FStyles.Set_(Name, Result);
  Resolve(Result);
end;

{ Finds the styles that this one names. }
procedure TCounterStyleMap.Resolve(Style: TCounterStyle);
var
  Chain: array of TCounterStyle;
  Next, Start: TCounterStyle;

  function InChain(Wanted: TCounterStyle): Boolean;
  var Link: TCounterStyle;
  begin
    for Link in Chain do
      if Link = Wanted then Exit(True);
    Result := False;
  end;

begin
  if Style.FSystem = S.kUnresolvedExtends then
  begin
    Chain := [Style];
    Next := Find(Style.FExtendsName);
    while (Next <> nil) and (Next.FSystem = S.kUnresolvedExtends) and not InChain(Next) do
    begin
      Insert(Next, Chain, Length(Chain));
      Next := Find(Next.FExtendsName);
    end;
    if (Next <> nil) and (Next.FSystem = S.kUnresolvedExtends) then
    begin
      { they extend each other: all in the ring are like decimal }
      Start := Next;
      repeat
        Next := Chain[High(Chain)];
        Next.ResolveExtends(DecimalCounterStyle);
        SetLength(Chain, Length(Chain) - 1);
      until Next = Start;
    end;
    if Next = nil then Next := DecimalCounterStyle;
    while Length(Chain) > 0 do
    begin
      Chain[High(Chain)].ResolveExtends(Next);
      Next := Chain[High(Chain)];
      SetLength(Chain, Length(Chain) - 1);
    end;
  end;
  if Style.FFallback = nil then
  begin
    Style.FFallback := Find(Style.FFallbackName);
    if Style.FFallback = nil then Style.FFallback := DecimalCounterStyle;
  end;
end;

procedure TCounterStyleMap.ResolveReferences;
var Entry: TStyles.PEntry;
begin
  for Entry in FStyles do Resolve(Entry^.Value);
end;

var
  UAMap: TPersistent<TCounterStyleMap>;

{ The outermost, common to all pages. }
function GetUACounterStyleMap: TCounterStyleMap;
begin
  if UAMap.Obj = nil then UAMap.Obj := TCounterStyleMap.Create(nil);
  Result := UAMap.Obj;
end;

function DecimalCounterStyle: TCounterStyle;
begin
  Result := GetUACounterStyleMap.Find(TAtomicString.Create('decimal'));
end;

end.
