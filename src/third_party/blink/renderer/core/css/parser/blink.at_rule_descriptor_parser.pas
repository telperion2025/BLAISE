{ blink.at_rule_descriptor_parser - reads what may be in @font-face, @counter-
  style and @property. After Chromium 150's
  third_party/blink/renderer/core/css/parser/at_rule_descriptor_parser.*,
  css/parser/at_rule_counter_style_descriptor_parser.cc and
  css/properties/css_parsing_utils.cc. Copyright 2016-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - What the other rules may have comes with these rules. }
unit blink.at_rule_descriptor_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value, blink.css_tokenizer, blink.css_parser_context, blink.at_rule_descriptors;

{ All up to the end of the stream, or nil }
function ParseFontFaceDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
function ParseAtCounterStyleDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
function ParseAtPropertyDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;

implementation

uses blink.string_view, blink.string_functions, blink.css_parser_mode, blink.css_value_keywords,
  blink.css_primitive_value, blink.css_unit_type, blink.css_values, blink.css_image_values, blink.css_font_face_values,
  blink.css_unparsed_values, blink.css_syntax_definition, blink.media_values, blink.css_parsing_utils,
  blink.css_parsing_utils_text, blink.css_supports_parser, blink.css_variable_parser;

type
  Kw = TCSSValueID;

{ --- @font-face --- }

{ font-variant, as it was in CSS 2.1 }
function ConsumeFontVariantList(var Stream: TCSSParserTokenStream): TCSSValue;
var List: TCSSValueList; Word: TCSSValue;
begin
  List := TCSSValueList.CreateCommaSeparated;
  repeat
    if Stream.Peek.Id = Kw.kAll then
    begin
      if List.Count > 0 then Exit(nil);
      Exit(ConsumeIdent(Stream));
    end;
    Word := ConsumeIdent(Stream, [Kw.kNormal, Kw.kSmallCaps]);
    if Word <> nil then List.Append(Word);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if List.Count = 0 then List := nil;
  Result := List;
end;

{ The characters that a font is for. U+ is a token of its own only while Enable is there. }
function ConsumeUnicodeRange(var Stream: TCSSParserTokenStream): TCSSValue;
var
  List: TCSSValueList;
  Enable: TCSSParserTokenStream.TEnableUnicodeRanges;
  Token: TCSSParserToken;
begin
  List := TCSSValueList.CreateCommaSeparated;
  Enable.Enter(Stream, True);
  repeat
    if Stream.Peek.GetType <> kUnicodeRangeToken then Exit(nil);
    Token := Stream.ConsumeIncludingWhitespace;
    if (Token.UnicodeRangeStart > Token.UnicodeRangeEnd) or (Token.UnicodeRangeEnd > $10FFFF) then Exit(nil);
    List.Append(TCSSUnicodeRangeValue.Create(Token.UnicodeRangeStart, Token.UnicodeRangeEnd));
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := List;
end;

{ A few old names in quotes are good as well as the words. }
function IsSupportedFontFormat(const Format: UnicodeString): Boolean;
var Name: UnicodeString;
begin
  for Name in ['woff-variations', 'truetype-variations', 'opentype-variations', 'woff2-variations'] do
    if EqualIgnoringAsciiCase(Format, Name) then Exit(True);
  Result := IsSupportedKeywordFormat(CssValueKeywordID(TStringView.Create(Format)));
end;

{ format() of a font. False if this browser cannot read such a font: then it is not even fetched. }
function ConsumeFormat(var Stream: TCSSParserTokenStream; Value: TCSSFontFaceSrcValue): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; Word: TCSSValue; Format: UnicodeString;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if Stream.Peek.GetType = kStringToken then Format := ConsumeString(Stream).Value
  else
  begin
    Word := ConsumeFontFormatIdent(Stream);
    if Word = nil then Exit(False);
    Format := Word.CssText;
  end;
  Value.Format := Format;
  Result := IsSupportedFontFormat(Format) and Stream.AtEnd;
end;

{ tech(). It must be able to do all of them. }
function ConsumeTechnologies(var Stream: TCSSParserTokenStream; Value: TCSSFontFaceSrcValue): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; Word: TCSSIdentifierValue;
begin
  Result := False;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  repeat
    Word := ConsumeFontTechIdent(Stream);
    if Word = nil then Exit;
    if not Stream.AtEnd and (Stream.Peek.GetType <> kCommaToken) then Exit;
    if not IsSupportedKeywordTech(Word.ValueID) then Exit;
    Value.AppendTechnology(Word.ValueID);
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := True;
end;

{ A font at an address. }
function ConsumeSrcUri(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSFontFaceSrcValue;
var Uri: TCSSURIValue;
begin
  Uri := ConsumeUrl(Stream, Context);
  if Uri = nil then Exit(nil);
  Result := TCSSFontFaceSrcValue.Create(Uri);
  if (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kFormat) then
  begin
    if not ConsumeFormat(Stream, Result) then Exit(nil);
    Stream.ConsumeWhitespace;
  end;
  if (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kTech) then
    if not ConsumeTechnologies(Stream, Result) then Exit(nil);
end;

{ A font that may be installed on this computer. }
function ConsumeSrcLocal(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSFontFaceSrcValue;
var Guard: TCSSParserTokenStream.TBlockGuard; Family: TCSSValue;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Family := ConsumeFamilyName(Stream, Context);
  if (Family = nil) or not Stream.AtEnd then Exit(nil);
  Result := TCSSFontFaceSrcValue.CreateLocal(TCSSFontFamilyValue(Family).Value);
end;

{ one that is wrong is left out }
function ConsumeSrc(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var List: TCSSValueList; Value: TCSSFontFaceSrcValue;
begin
  List := TCSSValueList.CreateCommaSeparated;
  repeat
    if (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kLocal) then
      Value := ConsumeSrcLocal(Stream, Context)
    else
      Value := ConsumeSrcUri(Stream, Context);
    Stream.ConsumeWhitespace;
    if (Value <> nil) and (Stream.AtEnd or (Stream.Peek.GetType = kCommaToken)) then List.Append(Value)
    else
      Stream.SkipUntilPeekedTypeIs([kCommaToken]);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if List.Count = 0 then List := nil;
  Result := List;
end;

{ The value of a descriptor of @font-face. }
function ParseFontFaceDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
begin
  Stream.ConsumeWhitespace;
  Context := Context.WithMode(kCSSFontFaceRuleMode);
  Result := nil;
  case ID of
    TAtRuleDescriptorID.kFontFamily:
      { serif and the like without quotes stand for a font of the system, and cannot be defined. }
      if ConsumeIdentRange(Stream, Kw.kSerif, Kw.kMath) = nil then Result := ConsumeFamilyName(Stream, Context);
    TAtRuleDescriptorID.kSrc: Result := ConsumeSrc(Stream, Context);
    TAtRuleDescriptorID.kUnicodeRange: Result := ConsumeUnicodeRange(Stream);
    TAtRuleDescriptorID.kFontDisplay:
      Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kBlock, Kw.kSwap, Kw.kFallback, Kw.kOptional]);
    TAtRuleDescriptorID.kFontStretch: Result := ConsumeFontStretch(Stream, Context);
    TAtRuleDescriptorID.kFontStyle: Result := ConsumeFontStyle(Stream, Context);
    TAtRuleDescriptorID.kFontWeight: Result := ConsumeFontWeight(Stream, Context);
    TAtRuleDescriptorID.kFontVariant: Result := ConsumeFontVariantList(Stream);
    TAtRuleDescriptorID.kFontFeatureSettings: Result := ConsumeFontFeatureSettings(Stream, Context);
    TAtRuleDescriptorID.kFontVariationSettings: Result := ConsumeFontVariationSettings(Stream, Context);
    TAtRuleDescriptorID.kAscentOverride, TAtRuleDescriptorID.kDescentOverride, TAtRuleDescriptorID.kLineGapOverride:
    begin
      Result := ConsumeIdent(Stream, [Kw.kNormal]);
      if Result = nil then Result := ConsumePercent(Stream, Context, TCSSValueRange.kNonNegative);
    end;
    TAtRuleDescriptorID.kSizeAdjust: Result := ConsumePercent(Stream, Context, TCSSValueRange.kNonNegative);
  end;
  if not Stream.AtEnd then Result := nil;
end;

{ --- @counter-style --- }

{ What is shown for a number: a text in quotes or a name. }
function ConsumeSymbol(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeString(Stream);
  if Result = nil then Result := ConsumeCustomIdent(Stream);
end;

function Pair(First, Second: TCSSValue): TCSSValue;
begin
  Result := TCSSValuePair.Create(First, Second, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

{ How numbers are made out of the symbols. }
function ConsumeSystem(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Word: TCSSValue; Number: TCSSPrimitiveValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kCyclic, Kw.kSymbolic, Kw.kAlphabetic, Kw.kNumeric, Kw.kAdditive]);
  if Result <> nil then Exit;
  Word := ConsumeIdent(Stream, [Kw.kFixed]);
  if Word <> nil then
  begin
    Number := ConsumeInteger(Stream, Context);
    if Number = nil then Number := TCSSNumericLiteralValue.Create(1, TUnitType.kInteger);
    if Number.IsElementDependent then Exit(nil);
    Exit(Pair(Word, Number));
  end;
  Word := ConsumeIdent(Stream, [Kw.kExtends]);
  if Word <> nil then
  begin
    Result := ConsumeCounterStyleName(Stream, Context);
    if Result <> nil then Result := Pair(Word, Result);
    Exit;
  end;
  if Context.Mode = kUASheetMode then
    Result := ConsumeIdent(Stream, [Kw.kInternalHebrew, Kw.kInternalSimpChineseInformal,
      Kw.kInternalSimpChineseFormal, Kw.kInternalTradChineseInformal, Kw.kInternalTradChineseFormal,
      Kw.kInternalKoreanHangulFormal, Kw.kInternalKoreanHanjaInformal, Kw.kInternalKoreanHanjaFormal,
      Kw.kInternalLowerArmenian, Kw.kInternalUpperArmenian, Kw.kInternalEthiopicNumeric]);
end;

{ What comes before a number below 0, and perhaps after it. }
function ConsumeNegative(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var After: TCSSValue;
begin
  Result := ConsumeSymbol(Stream, Context);
  if (Result = nil) or Stream.AtEnd then Exit;
  After := ConsumeSymbol(Stream, Context);
  if After = nil then Exit(nil);
  Result := Pair(Result, After);
end;

{ A calc() may depend on the size of the window }
function IntegerOf(Value: TCSSValue): LongInt;
var MediaValues: TMediaValues;
begin
  MediaValues := TMediaValues.Create(TMediaValuesData.Create(0, 0));
  try
    Result := TCSSPrimitiveValue(Value).ComputeInteger(MediaValues);
  finally
    MediaValues.Free;
  end;
end;

{ For which numbers this style is meant. }
function ConsumeRange(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

  { One end of a range, or infinite. }
  function Bound: TCSSValue;
  var Number: TCSSPrimitiveValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kInfinite]);
    if Result <> nil then Exit;
    Number := ConsumeInteger(Stream, Context);
    if (Number <> nil) and not Number.IsElementDependent then Result := Number;
  end;

var List: TCSSValueList; Lower, Upper: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  List := TCSSValueList.CreateCommaSeparated;
  repeat
    Lower := Bound;
    if Lower = nil then Exit;
    Upper := Bound;
    if Upper = nil then Exit;
    if (Lower is TCSSPrimitiveValue) and (Upper is TCSSPrimitiveValue) and (IntegerOf(Lower) > IntegerOf(Upper)) then
      Exit;
    List.Append(Pair(Lower, Upper));
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := List;
end;

{ a number that is not negative and a symbol, in any order }
function ConsumeNumberAndSymbol(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Number:
  TCSSPrimitiveValue): TCSSValue;
var Symbol: TCSSValue;
begin
  Result := nil;
  Number := ConsumeInteger(Stream, Context, 0);
  Symbol := ConsumeSymbol(Stream, Context);
  if Number = nil then Number := ConsumeInteger(Stream, Context, 0);
  if (Number = nil) or (Symbol = nil) or Number.IsElementDependent then Exit;
  Result := Pair(Number, Symbol);
end;

{ All symbols, from the first number on. }
function ConsumeSymbols(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var List: TCSSValueList; Symbol: TCSSValue;
begin
  List := TCSSValueList.CreateSpaceSeparated;
  while not Stream.AtEnd do
  begin
    Symbol := ConsumeSymbol(Stream, Context);
    if Symbol = nil then Exit(nil);
    List.Append(Symbol);
  end;
  if List.Count = 0 then List := nil;
  Result := List;
end;

{ For systems like the Roman numbers: symbols that are added up, each with what it is worth. }
function ConsumeAdditiveSymbols(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var List: TCSSValueList; Item: TCSSValue; Number, Last: TCSSPrimitiveValue;
begin
  List := TCSSValueList.CreateCommaSeparated;
  Last := nil;
  repeat
    Item := ConsumeNumberAndSymbol(Stream, Context, Number);
    if Item = nil then Exit(nil);
    { from the greatest to the smallest }
    if (Last <> nil) and (IntegerOf(Number) >= IntegerOf(Last)) then Exit(nil);
    Last := Number;
    List.Append(Item);
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := List;
end;

{ The value of a descriptor of @counter-style. }
function ParseAtCounterStyleDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
var Unused: TCSSPrimitiveValue;
begin
  Stream.ConsumeWhitespace;
  Result := nil;
  case ID of
    TAtRuleDescriptorID.kSystem: Result := ConsumeSystem(Stream, Context);
    TAtRuleDescriptorID.kNegative: Result := ConsumeNegative(Stream, Context);
    TAtRuleDescriptorID.kPrefix, TAtRuleDescriptorID.kSuffix: Result := ConsumeSymbol(Stream, Context);
    TAtRuleDescriptorID.kRange: Result := ConsumeRange(Stream, Context);
    TAtRuleDescriptorID.kPad: Result := ConsumeNumberAndSymbol(Stream, Context, Unused);
    TAtRuleDescriptorID.kFallback: Result := ConsumeCounterStyleName(Stream, Context);
    TAtRuleDescriptorID.kSymbols: Result := ConsumeSymbols(Stream, Context);
    TAtRuleDescriptorID.kAdditiveSymbols: Result := ConsumeAdditiveSymbols(Stream, Context);
    TAtRuleDescriptorID.kSpeakAs:
    begin
      Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kBullets, Kw.kNumbers, Kw.kWords]);
      if Result = nil then Result := ConsumeCounterStyleName(Stream, Context);
    end;
  end;
  if not Stream.AtEnd then Result := nil;
end;

{ --- @property --- }

{ The value of a descriptor of @property. The first value is kept as text, since the syntax may only come after it. }
function ParseAtPropertyDescriptor(ID: TAtRuleDescriptorID; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext): TCSSValue;
var Data: TCSSVariableData; Syntax: TCSSSyntaxDefinition; Unused: Boolean;
begin
  Result := nil;
  case ID of
    TAtRuleDescriptorID.kInitialValue:
    begin
      Data := ConsumeUnparsedDeclaration(Stream, Context, [], Unused);
      if Data <> nil then Result := TCSSUnparsedDeclarationValue.Create(Data, Context);
      Exit;
    end;
    TAtRuleDescriptorID.kSyntax:
    begin
      Stream.ConsumeWhitespace;
      Result := ConsumeString(Stream);
      if (Result <> nil) and not TCSSSyntaxDefinition.ParseText(TCSSStringValue(Result).Value, Syntax) then
        Result := nil;
    end;
    TAtRuleDescriptorID.kInherits:
    begin
      Stream.ConsumeWhitespace;
      Result := ConsumeIdent(Stream, [Kw.kTrue, Kw.kFalse]);
    end;
  end;
  if (Result = nil) or not Stream.AtEnd then
  begin
    Stream.SkipUntilPeekedTypeIs;
    Result := nil;
  end;
end;

end.
