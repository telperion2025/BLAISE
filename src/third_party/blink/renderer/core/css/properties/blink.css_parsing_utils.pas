{ blink.css_parsing_utils - reads the parts that values of properties are made
  of: words, numbers, lengths, addresses and colours. After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.h and .cc
  and css_color_function_parser.h and .cc. Copyright 2016-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - The original is one file of 9,000 lines. Pictures, shapes and what only a
    few properties have are in units of their own.
  - random(), ident(), alpha(), anchor() and attr() are left out: experiments,
    or for later.
  - Nothing is counted, so angles and the like take a Boolean for whether 0
    may have no unit. }
unit blink.css_parsing_utils;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_unit_type, blink.css_tokenizer, blink.css_parser_mode,
  blink.css_parser_context,
  blink.css_math_expression_node_parser, blink.css_value, blink.css_primitive_value, blink.css_color_value,
  blink.css_image_values, blink.color;

{ Each of these reads one thing and the white space after it, or gives nil or
  False. Then the stream is where it was, unless a comment says otherwise. }

type
  TCSSValueIDs = array of TCSSValueID;
  { may a length be without a unit, as in old pages? }
  TUnitlessQuirk = (kAllow, kForbid);
  { may there be calc-size(), and of what? }
  TAllowCalcSize = (kAllowWithAuto, kAllowWithoutAuto, kAllowWithAutoAndContent, kForbid);
  { which colours are good? kAbsolute: those that are the same everywhere, so not currentcolor or canvas }
  TColorParserContext = (kAll, kAbsolute, kNoElementNoProperty);

  TConsumeFunction = function(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- words }
function ConsumeIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue; overload;
{ one of these }
function ConsumeIdent(var Stream: TCSSParserTokenStream; const IDs: array of TCSSValueID): TCSSIdentifierValue;
  overload;
function ConsumeIdentRange(var Stream: TCSSParserTokenStream; Lower, Upper: TCSSValueID): TCSSIdentifierValue;
{ such as "layout size": of each group at most one word, in any order. nil if there is none. The list has them in the
  order of the groups, unless AsWritten }
function ConsumeWordsInAnyOrder(var Stream: TCSSParserTokenStream; const Groups: array of TCSSValueIDs;
  AsWritten: Boolean = False): TCSSValueList;
function IdentMatches(ID: TCSSValueID; const IDs: array of TCSSValueID): Boolean;
function PeekedIdentMatches(var Stream: TCSSParserTokenStream; const IDs: array of TCSSValueID): Boolean;
{ initial, inherit, unset, revert and so on }
function ConsumeCSSWideKeyword(var Stream: TCSSParserTokenStream): TCSSValue;
function IsCustomIdent(ID: TCSSValueID): Boolean; overload;
{ and none of these }
function IsCustomIdent(ID: TCSSValueID; const Excluded: array of TCSSValueID): Boolean; overload;
{ a name that the page made }
function ConsumeCustomIdent(var Stream: TCSSParserTokenStream): TCSSCustomIdentValue; overload;
function ConsumeCustomIdent(var Stream: TCSSParserTokenStream; const Excluded: array of TCSSValueID):
  TCSSCustomIdentValue; overload;
{ one that begins with -- }
function ConsumeDashedIdent(var Stream: TCSSParserTokenStream): TCSSCustomIdentValue;
function IsDashedIdent(const Token: TCSSParserToken): Boolean;
function ConsumeString(var Stream: TCSSParserTokenStream): TCSSStringValue;
function AtIdent(const Token: TCSSParserToken; const Ident: UnicodeString): Boolean;
function ConsumeIfIdent(var Stream: TCSSParserTokenStream; const Ident: UnicodeString): Boolean;

{ --- signs and lists }
function AtDelimiter(const Token: TCSSParserToken; C: WideChar): Boolean;
function ConsumeIfDelimiter(var Stream: TCSSParserTokenStream; C: WideChar): Boolean;
function ConsumeSlashIncludingWhitespace(var Stream: TCSSParserTokenStream): Boolean;
{ what is read before an error stays read }
function ConsumeCommaSeparatedList(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext): TCSSValueList;
function ConsumeSpaceSeparatedList(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext): TCSSValueList;
{ up to what cannot be in any value, such as a bracket without a partner }
procedure ConsumeAnyValue(var Stream: TCSSParserTokenStream);
function ConsumeAnyComponentValue(var Stream: TCSSParserTokenStream): Boolean;
{ gives the sides that were left out: the bottom is as the top, and left as right }
procedure Complete4Sides(var Side: array of TCSSValue);

{ --- numbers }
{ calc() and its kind, if it comes to one of these }
function ConsumeCalculation(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Categories: TCalculationResultCategories; Flags: TMathParsingFlags = [TMathParsingFlag.kAllowPercent];
  const Channels: TCSSColorChannelMap = nil): TCSSMathFunctionValue;
function ConsumeInteger(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; MinimumValue: Double = -1e308;
  IsPercentageAllowed: Boolean = True): TCSSPrimitiveValue;
function ConsumePositiveInteger(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
{ calc() may come to a fraction, which is rounded later }
function ConsumeIntegerOrNumberCalc(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Range: TCSSValueRange): TCSSPrimitiveValue;
function ConsumeNumber(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
function ConsumeLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Unitless: TUnitlessQuirk = TUnitlessQuirk.kForbid): TCSSPrimitiveValue;
function ConsumePercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
{ 50% becomes 0.5 }
function ConsumeNumberOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
function ConsumeAlphaValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
function ConsumeLengthOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Unitless: TUnitlessQuirk = TUnitlessQuirk.kForbid; AllowCalcSize: TAllowCalcSize = TAllowCalcSize.kForbid):
  TCSSPrimitiveValue;
{ of SVG: a number is a length too }
function ConsumeSVGGeometryPropertyLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Range: TCSSValueRange): TCSSPrimitiveValue;
function ConsumeAngle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UnitlessZero: Boolean = False):
  TCSSPrimitiveValue;
function ConsumeTime(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
function ConsumeResolution(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
{ 16 / 9, or one number }
function ConsumeRatio(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeLineWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk):
  TCSSValue;

{ --- addresses }
{ the address, as a word or a string; False if there is none, and then the stream may be anywhere }
function ConsumeUrlAsToken(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Token: TCSSParserToken;
  out Modifiers: TCSSUrlRequestModifiers): Boolean;
function CollectUrlData(const Url: UnicodeString; const Modifiers: TCSSUrlRequestModifiers;
  Context: TCSSParserContext): TCSSUrlData;
function ConsumeUrl(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSURIValue;

{ --- colours }
function ConsumeColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Allowed: TColorParserContext = TColorParserContext.kAll): TCSSValue; overload;
{ in old pages also without the # }
function ConsumeColorMaybeQuirky(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ "in oklch longer hue". False if it is wrong; the space is kNone if there is none }
function ConsumeColorInterpolationSpace(var Stream: TCSSParserTokenStream; out Space: TColorSpace;
  out Method: THueInterpolationMethod): Boolean;
{ light-dark() of what Consume reads }
function ConsumeLightDark(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TCSSValue;
function IsColorKeyword(ID: TCSSValueID): Boolean;
function IsSystemColorIncludingDeprecated(ID: TCSSValueID): Boolean;
function IsSystemColor(ID: TCSSValueID): Boolean;

implementation

uses url.gurl, Math, base.strings.string_view, blink.string_view, blink.atomic_string, blink.string_functions,
  blink.optional, blink.css_length_resolver, blink.css_values;

{ --- words }

{ All the functions of this file work the same way: they read a value and the spaces after it, or they read nothing and
  give nil. }
function ConsumeIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit(nil);
  Result := TCSSIdentifierValue.Create(Stream.ConsumeIncludingWhitespace.Id);
end;

{ Is the word one of these? }
function IdentMatches(ID: TCSSValueID; const IDs: array of TCSSValueID): Boolean;
var I: SizeInt;
begin
  for I := 0 to High(IDs) do if IDs[I] = ID then Exit(True);
  Result := False;
end;

{ Is the next token one of these words? It stays where it is. }
function PeekedIdentMatches(var Stream: TCSSParserTokenStream; const IDs: array of TCSSValueID): Boolean;
begin
  Result := (Stream.Peek.GetType = kIdentToken) and IdentMatches(Stream.Peek.Id, IDs);
end;

function ConsumeIdent(var Stream: TCSSParserTokenStream; const IDs: array of TCSSValueID): TCSSIdentifierValue;
begin
  if PeekedIdentMatches(Stream, IDs) then Result := ConsumeIdent(Stream) else Result := nil;
end;

{ At most one word of each group. AsWritten: in the order of the page, else in that of the groups. }
function ConsumeWordsInAnyOrder(var Stream: TCSSParserTokenStream; const Groups: array of TCSSValueIDs;
  AsWritten: Boolean): TCSSValueList;
var Found: array of TCSSValue; I: SizeInt; Word: TCSSValue;
begin
  SetLength(Found, Length(Groups));
  Result := TCSSValueList.CreateSpaceSeparated;
  repeat
    Word := nil;
    for I := 0 to High(Groups) do
      if Found[I] = nil then
      begin
        Word := ConsumeIdent(Stream, Groups[I]);
        Found[I] := Word;
        if Word <> nil then Break;
      end;
    if (Word <> nil) and AsWritten then Result.Append(Word);
  until Word = nil;
  if not AsWritten then Result := TCSSValueList.SpaceSeparatedOf(Found);
  if Result.Count = 0 then Result := nil;
end;

{ Any word that stands between two others in the list of all words, which is sorted so that this makes sense. }
function ConsumeIdentRange(var Stream: TCSSParserTokenStream; Lower, Upper: TCSSValueID): TCSSIdentifierValue;
begin
  if (Stream.Peek.Id < Lower) or (Stream.Peek.Id > Upper) then Result := nil else Result := ConsumeIdent(Stream);
end;

{ initial, inherit and the others that every property takes. }
function ConsumeCSSWideKeyword(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  if not IsCSSWideKeyword(Stream.Peek.Id) then Exit(nil);
  case Stream.ConsumeIncludingWhitespace.Id of
    TCSSValueID.kInitial: Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kInitial);
    TCSSValueID.kInherit: Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kInherit);
    TCSSValueID.kUnset: Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kUnset);
    TCSSValueID.kRevert: Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kRevert);
    TCSSValueID.kRevertLayer: Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kRevertLayer);
    else Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kRevertRule);
  end;
end;

{ May a page give this name to something of its own? The words that every property takes may not be used. }
function IsCustomIdent(ID: TCSSValueID): Boolean;
begin
  Result := not IsCSSWideKeyword(ID) and (ID <> TCSSValueID.kDefault);
end;

function IsCustomIdent(ID: TCSSValueID; const Excluded: array of TCSSValueID): Boolean;
begin
  Result := IsCustomIdent(ID) and not IdentMatches(ID, Excluded);
end;

function ConsumeCustomIdent(var Stream: TCSSParserTokenStream): TCSSCustomIdentValue;
begin
  Result := ConsumeCustomIdent(Stream, []);
end;

function ConsumeCustomIdent(var Stream: TCSSParserTokenStream; const Excluded: array of TCSSValueID):
  TCSSCustomIdentValue;
begin
  if (Stream.Peek.GetType <> kIdentToken) or not IsCustomIdent(Stream.Peek.Id, Excluded) then Exit(nil);
  Result := TCSSCustomIdentValue.Create(TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value));
end;

function IsDashedIdent(const Token: TCSSParserToken): Boolean;
begin
  Result := (Token.GetType = kIdentToken) and (Token.Value.Length >= 2) and (Token.Value[0] = '-') and
    (Token.Value[1] = '-');
end;

{ A name that begins with two hyphens. }
function ConsumeDashedIdent(var Stream: TCSSParserTokenStream): TCSSCustomIdentValue;
begin
  if IsDashedIdent(Stream.Peek^) then Result := ConsumeCustomIdent(Stream) else Result := nil;
end;

function ConsumeString(var Stream: TCSSParserTokenStream): TCSSStringValue;
begin
  if Stream.Peek.GetType <> kStringToken then Exit(nil);
  Result := TCSSStringValue.Create(Stream.ConsumeIncludingWhitespace.Value.ToString);
end;

{ A word that is not in the list of known ones, by its text. }
function AtIdent(const Token: TCSSParserToken; const Ident: UnicodeString): Boolean;
begin
  Result := (Token.GetType = kIdentToken) and EqualIgnoringAsciiCase(Token.Value.ToString, Ident);
end;

function ConsumeIfIdent(var Stream: TCSSParserTokenStream; const Ident: UnicodeString): Boolean;
begin
  Result := AtIdent(Stream.Peek^, Ident);
  if Result then Stream.ConsumeIncludingWhitespace;
end;

{ --- signs and lists }

function AtDelimiter(const Token: TCSSParserToken; C: WideChar): Boolean;
begin
  Result := Token.IsDelimiter(C);
end;

function ConsumeIfDelimiter(var Stream: TCSSParserTokenStream; C: WideChar): Boolean;
begin
  Result := Stream.Peek.IsDelimiter(C);
  if Result then Stream.ConsumeIncludingWhitespace;
end;

function ConsumeSlashIncludingWhitespace(var Stream: TCSSParserTokenStream): Boolean;
begin
  Result := ConsumeIfDelimiter(Stream, '/');
end;

{ At least one value, and after each comma another one. }
function ConsumeCommaSeparatedList(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext): TCSSValueList;
var Value: TCSSValue;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kComma);
  repeat
    Value := Consume(Stream, Context);
    if Value = nil then Exit(nil);
    Result.Append(Value);
  until not ConsumeCommaIncludingWhitespace(Stream);
end;

{ As many values as there are, but at least one. }
function ConsumeSpaceSeparatedList(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext): TCSSValueList;
var Value: TCSSValue;
begin
  Result := TCSSValueList.Create(TCSSValueListSeparator.kSpace);
  repeat
    Value := Consume(Stream, Context);
    if Value = nil then Break;
    Result.Append(Value);
  until Stream.AtEnd;
  if Result.Count = 0 then Result := nil;
end;

{ Tokens that can never be in a value: a bracket without its other half, and strings or addresses that went wrong. }
function IsTokenAllowedForAnyValue(const Token: TCSSParserToken): Boolean;
begin
  case Token.GetType of
    kBadStringToken, kEOFToken, kBadUrlToken: Result := False;
    kRightParenthesisToken, kRightBracketToken, kRightBraceToken: Result := Token.GetBlockType = kBlockEnd;
    else Result := True;
  end;
end;

{ One token, or one pair of brackets with all that is in it, whatever it means. }
function ConsumeAnyComponentValue(var Stream: TCSSParserTokenStream): Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.GetBlockType = kBlockStart then
  begin
    Guard.Enter(Stream);
    ConsumeAnyValue(Stream);
    Result := Guard.Release;
    Guard.Leave;
    Exit;
  end;
  Result := IsTokenAllowedForAnyValue(Stream.Peek^);
  if Result then Stream.Consume;
end;

{ As many of them as there are. }
procedure ConsumeAnyValue(var Stream: TCSSParserTokenStream);
begin
  while not Stream.AtEnd do
    if not ConsumeAnyComponentValue(Stream) then Exit;
end;

{ top, right, bottom, left: what is missing is taken from the side across, and the right side from the top. }
procedure Complete4Sides(var Side: array of TCSSValue);
begin
  if Side[1] = nil then Side[1] := Side[0];
  if Side[2] = nil then Side[2] := Side[0];
  if Side[3] = nil then Side[3] := Side[1];
end;

{ --- numbers }

{ calc(), min(), clamp() and the other functions that calculate. Categories: which kinds of results are good here.
  Channels: the names of the parts of a colour that may be used in the calculation. }
function ConsumeCalculation(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Categories: TCalculationResultCategories; Flags: TMathParsingFlags;
  const Channels: TCSSColorChannelMap): TCSSMathFunctionValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; FunctionID: TCSSValueID;
begin
  if Stream.Peek.GetType <> kFunctionToken then Exit(nil);
  FunctionID := Stream.Peek.FunctionId;
  if not IsSupportedMathFunction(FunctionID) then Exit(nil);
  if Context.InElementContext then Include(Flags, TMathParsingFlag.kInElementContext);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := TCSSMathFunctionValue.Create(ParseMathFunction(FunctionID, Stream, Flags, Channels), Range);
  if (Result <> nil) and not (Result.Category in Categories) then Result := nil;
  if (Result <> nil) and not Guard.Release then Result := nil;
  Guard.Leave;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

const kOnlyNumbers = [TCalculationResultCategory.kCalcNumber];

{ the number that comes next, as it is }
function TakeNumber(var Stream: TCSSParserTokenStream; UnitType: TUnitType): TCSSPrimitiveValue;
begin
  Result := TCSSNumericLiteralValue.Create(Stream.ConsumeIncludingWhitespace.NumericValue, UnitType);
end;

{ A whole number. 1.0 is none, although its value is whole. }
function ConsumeInteger(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; MinimumValue: Double;
  IsPercentageAllowed: Boolean): TCSSPrimitiveValue;
var Token: PCSSParserToken; Range: TCSSValueRange; Flags: TMathParsingFlags;
begin
  Token := Stream.Peek;
  if Token.GetType = kNumberToken then
  begin
    if (Token.GetNumericValueType = kNumberValueType) or (Token.NumericValue < MinimumValue) then Exit(nil);
    Exit(TakeNumber(Stream, TUnitType.kInteger));
  end;
  Range := TCSSValueRange.kInteger;
  if MinimumValue = 0 then Range := TCSSValueRange.kNonNegativeInteger
  else if MinimumValue = 1 then Range := TCSSValueRange.kPositiveInteger;
  Flags := [];
  if IsPercentageAllowed then Flags := [TMathParsingFlag.kAllowPercent];
  Result := ConsumeCalculation(Stream, Context, Range, kOnlyNumbers, Flags);
end;

{ From 1 on. }
function ConsumePositiveInteger(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
begin
  Result := ConsumeInteger(Stream, Context, 1);
end;

{ The same, but a calc() whose result is not whole is good too and is rounded later. }
function ConsumeIntegerOrNumberCalc(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Range: TCSSValueRange): TCSSPrimitiveValue;
var Minimum: Double;
begin
  case Range of
    TCSSValueRange.kPositiveInteger: Minimum := 1;
    TCSSValueRange.kNonNegativeInteger: Minimum := 0;
    else Minimum := -1e308;
  end;
  Result := ConsumeInteger(Stream, Context, Minimum);
  if Result = nil then
    Result := ConsumeCalculation(Stream, Context, Range, [TCalculationResultCategory.kCalcNumber]);
end;

{ A number without a unit. }
function ConsumeNumber(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if Token.GetType <> kNumberToken then Exit(ConsumeCalculation(Stream, Context, Range, kOnlyNumbers));
  if (Range = TCSSValueRange.kNonNegative) and (Token.NumericValue < 0) then Exit(nil);
  Result := TakeNumber(Stream, Token.GetUnitType);
end;

{ A length. Without a unit only 0 is good, except in quirks mode, where some properties take pixels then, and in the
  attributes of SVG. }
function ConsumeLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Unitless: TUnitlessQuirk): TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if (Token.GetType in [kDimensionToken, kNumberToken]) and (Range = TCSSValueRange.kNonNegative) and
    (Token.NumericValue < 0) then
    Exit(nil);
  if Token.GetType = kDimensionToken then
  begin
    if (UnitCategory(Token.GetUnitType) <> TCalculationResultCategory.kCalcLength) and
      ((Token.GetUnitType <> TUnitType.kQuirkyEms) or (Context.Mode <> kUASheetMode)) then
      Exit(nil);
    Exit(TakeNumber(Stream, Token.GetUnitType));
  end;
  if Token.GetType = kNumberToken then
  begin
    if Context.Mode = kSVGAttributeMode then Exit(TakeNumber(Stream, TUnitType.kUserUnits));
    if (Token.NumericValue <> 0) and ((Context.Mode <> kHTMLQuirksMode) or (Unitless = TUnitlessQuirk.kForbid)) then
      Exit(nil);
    Exit(TakeNumber(Stream, TUnitType.kPixels));
  end;
  if Context.Mode = kSVGAttributeMode then Exit(nil);
  Result := ConsumeCalculation(Stream, Context, Range, [TCalculationResultCategory.kCalcLength]);
end;

{ A percentage. }
function ConsumePercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if Token.GetType <> kPercentageToken then
    Exit(ConsumeCalculation(Stream, Context, Range, [TCalculationResultCategory.kCalcPercent]));
  if (Range = TCSSValueRange.kNonNegative) and (Token.NumericValue < 0) then Exit(nil);
  Result := TakeNumber(Stream, TUnitType.kPercentage);
end;

{ A percentage becomes a number here, so that 50% is 0.5. }
function ConsumeNumberOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
begin
  Result := ConsumeNumber(Stream, Context, Range);
  if Result <> nil then Exit;
  Result := ConsumePercent(Stream, Context, Range);
  if Result is TCSSNumericLiteralValue then
    Result := TCSSNumericLiteralValue.Create(ClampCSSDouble(TCSSNumericLiteralValue(Result).DoubleValue) / 100,
      TUnitType.kNumber);
end;

{ How opaque something is. }
function ConsumeAlphaValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
begin
  Result := ConsumeNumberOrPercent(Stream, Context, TCSSValueRange.kAll);
end;

{ AllowCalcSize: is calc-size() good, which can calculate with auto and its like? }
function ConsumeLengthOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange;
  Unitless: TUnitlessQuirk; AllowCalcSize: TAllowCalcSize): TCSSPrimitiveValue;
var Flags: TMathParsingFlags; Categories: TCalculationResultCategories;
begin
  case Stream.Peek.GetType of
    kDimensionToken, kNumberToken: Exit(ConsumeLength(Stream, Context, Range, Unitless));
    kPercentageToken: Exit(ConsumePercent(Stream, Context, Range));
  end;
  Flags := [TMathParsingFlag.kAllowPercent];
  if AllowCalcSize <> TAllowCalcSize.kForbid then Include(Flags, TMathParsingFlag.kAllowCalcSize);
  if AllowCalcSize in [TAllowCalcSize.kAllowWithAuto, TAllowCalcSize.kAllowWithAutoAndContent] then
    Include(Flags, TMathParsingFlag.kAllowAutoInCalcSize);
  if AllowCalcSize = TAllowCalcSize.kAllowWithAutoAndContent then
    Include(Flags, TMathParsingFlag.kAllowContentInCalcSize);
  Categories := [TCalculationResultCategory.kCalcLength, TCalculationResultCategory.kCalcPercent,
    TCalculationResultCategory.kCalcLengthFunction];
  if Context.Mode = kSVGAttributeMode then Include(Categories, TCalculationResultCategory.kCalcNumber);
  Result := ConsumeCalculation(Stream, Context, Range, Categories, Flags);
end;

{ x, r and so on are properties as well as attributes, and are read as attributes in both cases. }
function ConsumeSVGGeometryPropertyLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Range: TCSSValueRange): TCSSPrimitiveValue;
begin
  Result := ConsumeLengthOrPercent(Stream, Context.WithMode(kSVGAttributeMode), Range);
end;

{ UnitlessZero: some older properties take 0 without a unit. }
function ConsumeAngle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UnitlessZero: Boolean):
  TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if (Token.GetType = kDimensionToken) and
    (UnitCategory(Token.GetUnitType) = TCalculationResultCategory.kCalcAngle) then
    Exit(TakeNumber(Stream, Token.GetUnitType));
  if UnitlessZero and (Token.GetType = kNumberToken) and (Token.NumericValue = 0) then
    Exit(TakeNumber(Stream, TUnitType.kDegrees));
  Result := ConsumeCalculation(Stream, Context, TCSSValueRange.kAll, [TCalculationResultCategory.kCalcAngle], []);
end;

{ Seconds or milliseconds. Even 0 needs a unit. }
function ConsumeTime(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Range: TCSSValueRange):
  TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if Token.GetType <> kDimensionToken then
    Exit(ConsumeCalculation(Stream, Context, Range, [TCalculationResultCategory.kCalcTime], []));
  if (Range = TCSSValueRange.kNonNegative) and (Token.NumericValue < 0) or
    (UnitCategory(Token.GetUnitType) <> TCalculationResultCategory.kCalcTime) then
    Exit(nil);
  Result := TakeNumber(Stream, Token.GetUnitType);
end;

{ How dense the points are: 2x, 192dpi. }
function ConsumeResolution(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
var Token: PCSSParserToken;
begin
  Token := Stream.Peek;
  if Token.GetType <> kDimensionToken then
    Exit(ConsumeCalculation(Stream, Context, TCSSValueRange.kNonNegative,
      [TCalculationResultCategory.kCalcResolution], []));
  if (UnitCategory(Token.GetUnitType) <> TCalculationResultCategory.kCalcResolution) or (Token.NumericValue < 0) then
    Exit(nil);
  Result := TakeNumber(Stream, Token.GetUnitType);
end;

{ 16 / 9. A single number is one to 1. }
function ConsumeRatio(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var First, Second: TCSSPrimitiveValue; State: TCSSParserTokenStream.TState;
begin
  Stream.EnsureLookAhead;
  State := Stream.Save;
  First := ConsumeNumber(Stream, Context, TCSSValueRange.kNonNegative);
  if First = nil then Exit(nil);
  if ConsumeSlashIncludingWhitespace(Stream) then
  begin
    Second := ConsumeNumber(Stream, Context, TCSSValueRange.kNonNegative);
    if Second = nil then
    begin
      Stream.Restore(State);
      Exit(nil);
    end;
  end
  else Second := TCSSNumericLiteralValue.Create(1, TUnitType.kInteger);
  Result := TCSSRatioValue.Create(First, Second);
end;

{ The width of a border. }
function ConsumeLineWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk):
  TCSSValue;
begin
  Result := ConsumeIdent(Stream, [TCSSValueID.kThin, TCSSValueID.kMedium, TCSSValueID.kThick]);
  if Result = nil then Result := ConsumeLength(Stream, Context, TCSSValueRange.kNonNegative, Unitless);
end;

{ --- addresses }

{ url("a.png" cross-origin(anonymous)). What is behind the string says how the file is asked for. }
function ConsumeUrlRequestModifiers(var Stream: TCSSParserTokenStream; out Modifiers: TCSSUrlRequestModifiers):
  Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Seen: array of UnicodeString; ID: TCSSValueID; Good: Boolean;

  { each unknown one may come once }
  function IsNew(const Name: UnicodeString): Boolean;
  var S: UnicodeString;
  begin
    for S in Seen do if S = Name then Exit(False);
    SetLength(Seen, Length(Seen) + 1);
    Seen[High(Seen)] := Name;
    Result := True;
  end;

begin
  Modifiers.Clear;
  Seen := nil;
  Result := False;
  while not Stream.AtEnd do
  begin
    ID := Stream.Peek.FunctionId;
    if IdentMatches(ID, [TCSSValueID.kCrossOrigin, TCSSValueID.kIntegrity, TCSSValueID.kReferrerPolicy]) then
    begin
      Guard.Enter(Stream);
      Stream.ConsumeWhitespace;
      if ID = TCSSValueID.kCrossOrigin then
      begin
        Good := (Modifiers.CrossOrigin = TCSSValueID.kInvalid) and
          PeekedIdentMatches(Stream, [TCSSValueID.kAnonymous, TCSSValueID.kUseCredentials]);
        if Good then Modifiers.CrossOrigin := Stream.Peek.Id;
      end
      else if ID = TCSSValueID.kIntegrity then
      begin
        Good := not Modifiers.HasIntegrity and (Stream.Peek.GetType = kStringToken);
        Modifiers.HasIntegrity := True;
        if Good then Modifiers.Integrity := Stream.Peek.Value.ToString;
      end
      else
      begin
        Good := (Modifiers.ReferrerPolicy = TCSSValueID.kInvalid) and PeekedIdentMatches(Stream,
          [TCSSValueID.kNoReferrer, TCSSValueID.kNoReferrerWhenDowngrade, TCSSValueID.kSameOrigin, TCSSValueID.kOrigin,
          TCSSValueID.kStrictOrigin, TCSSValueID.kOriginWhenCrossOrigin, TCSSValueID.kStrictOriginWhenCrossOrigin,
          TCSSValueID.kUnsafeUrl]);
        if Good then Modifiers.ReferrerPolicy := Stream.Peek.Id;
      end;
      if Good then
      begin
        Stream.ConsumeIncludingWhitespace;
        Good := Guard.Release;
      end;
      Guard.Leave;
      if not Good then Exit;
    end
    else if Stream.Peek.GetType = kFunctionToken then
    begin
      if not IsNew(Stream.Peek.Value.ToString + '(') then Exit;
      Guard.Enter(Stream);
      Stream.SkipUntilPeekedTypeIs;
      Guard.Release;
      Guard.Leave;
    end
    else if Stream.Peek.GetType = kIdentToken then
    begin
      if not IsNew(Stream.Peek.Value.ToString) then Exit;
      Stream.ConsumeIncludingWhitespace;
    end
    else Exit;
    Stream.ConsumeWhitespace;
  end;
  Result := True;
end;

{ url(a.png) is a single token. url("a.png") is a function with a string in it. }
function ConsumeUrlAsToken(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Token: TCSSParserToken;
  out Modifiers: TCSSUrlRequestModifiers): Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  Modifiers.Clear;
  Token := Stream.Peek^;
  if Token.GetType = kUrlToken then
  begin
    Stream.ConsumeIncludingWhitespace;
    Exit(True);
  end;
  if Token.FunctionId <> TCSSValueID.kUrl then Exit(False);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  { with a string: without one it is a token of its own }
  Result := Stream.Peek.GetType = kStringToken;
  if Result then
  begin
    Token := Stream.ConsumeIncludingWhitespace;
    Result := (Stream.AtEnd or ConsumeUrlRequestModifiers(Stream, Modifiers)) and Guard.Release;
  end;
  Guard.Leave;
  if Result then Stream.ConsumeWhitespace;
end;

{ Makes the address absolute, and notes whether it points into the page itself. }
function CollectUrlData(const Url: UnicodeString; const Modifiers: TCSSUrlRequestModifiers;
  Context: TCSSParserContext): TCSSUrlData;
var
  Absolute: TGURL;
begin
  Result.UnresolvedUrl := TAtomicString.Create(Url);
  Result.ResolvedUrl := TAtomicString.Create(Context.CompleteNonEmptyUrl(Url));
  Result.IsLocal := (Url <> '') and (Url[1] = '#');
  if not Result.IsLocal and (Pos('#', Url) > 0) then
  begin
    { of the page, but written in another way }
    Absolute := Context.BaseUrl.Resolve(SV(Url));
    if Absolute.IsValid and Absolute.EqualsIgnoringRef(Context.BaseUrl) then
    begin
      Result.IsLocal := True;
      Result.UnresolvedUrl := TAtomicString.Create('#' + UnicodeString(Absolute.Ref));
    end;
  end;
  { Someone may have smuggled in a tag that is not closed, so that the page after it becomes a part of the address and
    is sent away. Such addresses are not fetched later. }
  Result.IsPotentiallyDanglingMarkup := (Pos('<', Url) > 0) and ((Pos(#10, Url) > 0) or (Pos(#13, Url) > 0) or
    (Pos(#9, Url) > 0));
  Result.Modifiers := Modifiers;
end;

function ConsumeUrl(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSURIValue;
var Token: TCSSParserToken; Modifiers: TCSSUrlRequestModifiers;
begin
  if not ConsumeUrlAsToken(Stream, Context, Token, Modifiers) then Exit(nil);
  Result := TCSSURIValue.Create(CollectUrlData(Token.Value.ToString, Modifiers, Context));
end;

{ --- colours }

{ The names of colours and the colours of the system follow each other in the list of words. }
function IsColorKeyword(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= TCSSValueID.kAqua) and (ID <= TCSSValueID.kInternalCurrentSearchTextColor) or
    (ID >= TCSSValueID.kAliceblue) and (ID <= TCSSValueID.kYellowgreen) or (ID = TCSSValueID.kMenu);
end;

{ Colours whose value depends on the system and on whether it is dark. }
function IsSystemColorIncludingDeprecated(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= TCSSValueID.kActiveborder) and (ID <= TCSSValueID.kWindowtext) or (ID = TCSSValueID.kMenu);
end;

{ Those of them that the standard still knows. }
function IsSystemColor(ID: TCSSValueID): Boolean;
begin
  case ID of
    TCSSValueID.kAccentcolor, TCSSValueID.kAccentcolortext, TCSSValueID.kActivetext, TCSSValueID.kButtonborder,
    TCSSValueID.kButtonface, TCSSValueID.kButtontext, TCSSValueID.kCanvas, TCSSValueID.kCanvastext, TCSSValueID.kField,
    TCSSValueID.kFieldtext, TCSSValueID.kGraytext, TCSSValueID.kHighlight, TCSSValueID.kHighlighttext,
    TCSSValueID.kInternalGrammarErrorColor, TCSSValueID.kInternalSpellingErrorColor, TCSSValueID.kInternalSearchColor,
    TCSSValueID.kInternalSearchTextColor, TCSSValueID.kInternalCurrentSearchColor,
    TCSSValueID.kInternalCurrentSearchTextColor, TCSSValueID.kLinktext, TCSSValueID.kMark, TCSSValueID.kMarktext,
    TCSSValueID.kSelecteditem, TCSSValueID.kSelecteditemtext, TCSSValueID.kVisitedtext: Result := True;
    else Result := False;
  end;
end;

{ The colour space that color() names with its first word. }
function SpaceFromWord(ID: TCSSValueID): TColorSpace;
begin
  case ID of
    TCSSValueID.kSRGB: Result := TColorSpace.kSRGB;
    TCSSValueID.kRec2020: Result := TColorSpace.kRec2020;
    TCSSValueID.kSRGBLinear: Result := TColorSpace.kSRGBLinear;
    TCSSValueID.kDisplayP3: Result := TColorSpace.kDisplayP3;
    TCSSValueID.kDisplayP3Linear: Result := TColorSpace.kDisplayP3Linear;
    TCSSValueID.kA98Rgb: Result := TColorSpace.kA98RGB;
    TCSSValueID.kProphotoRgb: Result := TColorSpace.kProPhotoRGB;
    TCSSValueID.kXyzD50: Result := TColorSpace.kXYZD50;
    TCSSValueID.kXyz, TCSSValueID.kXyzD65: Result := TColorSpace.kXYZD65;
    else Result := TColorSpace.kNone;
  end;
end;

{ The colour space that belongs to a function. }
function SpaceFromFunction(ID: TCSSValueID): TColorSpace;
begin
  case ID of
    TCSSValueID.kRgb, TCSSValueID.kRgba: Result := TColorSpace.kSRGBLegacy;
    TCSSValueID.kHsl, TCSSValueID.kHsla: Result := TColorSpace.kHSL;
    TCSSValueID.kHwb: Result := TColorSpace.kHWB;
    TCSSValueID.kLab: Result := TColorSpace.kLab;
    TCSSValueID.kOklab: Result := TColorSpace.kOklab;
    TCSSValueID.kLch: Result := TColorSpace.kLch;
    TCSSValueID.kOklch: Result := TColorSpace.kOklch;
    else Result := TColorSpace.kNone;
  end;
end;

{ in oklch longer hue: in which space colours are mixed, and which way round the hue goes. Space stays kNone if nothing
  is there. False only if it is wrong. }
function ConsumeColorInterpolationSpace(var Stream: TCSSParserTokenStream; out Space: TColorSpace;
  out Method: THueInterpolationMethod): Boolean;
var HasMethod: Boolean;
begin
  Space := TColorSpace.kNone;
  Method := THueInterpolationMethod.kShorter;
  if ConsumeIdent(Stream, [TCSSValueID.kIn]) = nil then Exit(True);
  Space := SpaceFromWord(Stream.Peek.Id);
  if Space = TColorSpace.kNone then Space := SpaceFromFunction(Stream.Peek.Id);
  if (Space in [TColorSpace.kNone, TColorSpace.kSRGBLegacy]) or
    IdentMatches(Stream.Peek.Id, [TCSSValueID.kHsla]) then
    Exit(False);
  ConsumeIdent(Stream);
  if not (Space in [TColorSpace.kHSL, TColorSpace.kHWB, TColorSpace.kLch, TColorSpace.kOklch]) then Exit(True);
  HasMethod := True;
  case Stream.Peek.Id of
    TCSSValueID.kShorter: ;
    TCSSValueID.kLonger: Method := THueInterpolationMethod.kLonger;
    TCSSValueID.kDecreasing: Method := THueInterpolationMethod.kDecreasing;
    TCSSValueID.kIncreasing: Method := THueInterpolationMethod.kIncreasing;
    else HasMethod := False;
  end;
  if HasMethod then ConsumeIdent(Stream);
  Result := not HasMethod or (ConsumeIdent(Stream, [TCSSValueID.kHue]) <> nil);
end;

{ may Value be in a colour like this? nil may }
function IsAllowedValue(Value: TCSSValue; Allowed: TColorParserContext): Boolean;
begin
  Result := (Allowed = TColorParserContext.kAll) or not (Value is TCSSPrimitiveValue) or
    not TCSSPrimitiveValue(Value).IsElementDependent;
end;

{ Is it known without knowing the element? }
function IsLiteralPercentage(Value: TCSSPrimitiveValue; out Number: Double): Boolean;
begin
  Result := Value is TCSSNumericLiteralValue;
  if Result then Number := TCSSNumericLiteralValue(Value).DoubleValue else Number := 0;
end;

{ within the parentheses, as the next ones too }
function ColorMixArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Allowed: TColorParserContext): TCSSValue;

  { One of the two colours, with how much of it is taken. }
  function Part(out Color: TCSSValue; out Percentage: TCSSPrimitiveValue): Boolean;
  var Number: Double;
  begin
    { in any order }
    Color := ConsumeColor(Stream, Context, Allowed);
    Percentage := ConsumePercent(Stream, Context, TCSSValueRange.kAll);
    if not IsAllowedValue(Percentage, Allowed) then Exit(False);
    if Color = nil then Color := ConsumeColor(Stream, Context, Allowed);
    Result := (Color <> nil) and
      not (IsLiteralPercentage(Percentage, Number) and ((Number < 0) or (Number > 100)));
  end;

var Color1, Color2: TCSSValue; P1, P2: TCSSPrimitiveValue; Space: TColorSpace; Method: THueInterpolationMethod;
  N1, N2: Double;
begin
  if not ConsumeColorInterpolationSpace(Stream, Space, Method) then Exit(nil);
  if Space = TColorSpace.kNone then Space := TColorSpace.kOklab
  else if not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  if not Part(Color1, P1) or not ConsumeCommaIncludingWhitespace(Stream) or not Part(Color2, P2) then Exit(nil);
  if IsLiteralPercentage(P1, N1) and IsLiteralPercentage(P2, N2) and (N1 = 0) and (N2 = 0) then Exit(nil);
  Result := TCSSColorMixValue.Create(Color1, Color2, P1, P2, Space, Method);
end;

{ Black or white, whichever can be read better on the colour. }
function ContrastColorArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Allowed: TColorParserContext): TCSSValue;
begin
  Result := ConsumeColor(Stream, Context, Allowed);
  if Result <> nil then Result := TCSSContrastColorValue.Create(Result);
end;

{ is its number known now? In these spaces a calc() is kept, even if it is }
function ChannelIsResolvable(Channel: TCSSValue; Space: TColorSpace): Boolean;
begin
  if (Channel is TCSSIdentifierValue) or (Channel is TCSSNumericLiteralValue) then Exit(True);
  if Space in [TColorSpace.kLab, TColorSpace.kOklab, TColorSpace.kLch, TColorSpace.kOklch] then Exit(False);
  Result := (Channel is TCSSMathFunctionValue) and
    (TCSSMathFunctionValue(Channel).ExpressionNode is TCSSMathExpressionNumericLiteral);
end;

{ The number of a channel, for which ChannelIsResolvable was True. }
function NumericLiteral(Value: TCSSValue): TCSSNumericLiteralValue;
begin
  if Value is TCSSMathFunctionValue then
    Result := TCSSMathExpressionNumericLiteral(TCSSMathFunctionValue(Value).ExpressionNode).Value
  else Result := TCSSNumericLiteralValue(Value);
end;

{ rgb() and all of its kind }
function ColorFunctionArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  FunctionID: TCSSValueID; Allowed: TColorParserContext): TCSSValue;
const kAll = TCSSValueRange.kAll;
var Space: TColorSpace; Metadata: TColorFunctionMetadata; Origin, Alpha: TCSSValue; HasNone: Boolean;
  Channels: array[0..2] of TCSSValue; Types: TColorChannelTypes; AlphaType: TColorChannelType;
  ChannelMap: TCSSColorChannelMap;

  { Only after from: oklch(from red l c calc(h + 30)). }
  function RelativeChannel(Categories: TCalculationResultCategories): TCSSValue;
  var I: LongInt;
  begin
    if Stream.Peek.GetType = kFunctionToken then
      Exit(ConsumeCalculation(Stream, Context, kAll, Categories, [TMathParsingFlag.kAllowPercent], ChannelMap));
    if Stream.Peek.GetType = kIdentToken then
      for I := 0 to High(ChannelMap) do
        if ChannelMap[I].ID = Stream.Peek.Id then Exit(ConsumeIdent(Stream));
    Result := nil;
  end;

  { One of the three parts of a colour, or its alpha. ChannelType says in which way it was written. }
  function Channel(IsHue: Boolean; out Value: TCSSValue; out ChannelType: TColorChannelType): Boolean;
  begin
    ChannelType := TColorChannelType.kNone;
    Value := ConsumeIdent(Stream, [TCSSValueID.kNone]);
    if Value <> nil then
    begin
      HasNone := True;
      Exit(True);
    end;
    ChannelType := TColorChannelType.kNumber;
    if IsHue then Value := ConsumeAngle(Stream, Context);
    if Value = nil then Value := ConsumeNumber(Stream, Context, kAll);
    if (Value = nil) and not IsHue then
    begin
      ChannelType := TColorChannelType.kPercentage;
      Value := ConsumePercent(Stream, Context, kAll);
    end;
    if (Value = nil) and (Origin <> nil) then
    begin
      ChannelType := TColorChannelType.kRelative;
      if IsHue then
        Value := RelativeChannel([TCalculationResultCategory.kCalcNumber, TCalculationResultCategory.kCalcAngle])
      else
        Value := RelativeChannel([TCalculationResultCategory.kCalcNumber, TCalculationResultCategory.kCalcPercent]);
    end;
    Result := (Value <> nil) and IsAllowedValue(Value, Allowed);
  end;

  { There is no none and no mixing of numbers and percentages there. }
  function LegacyIsRight: Boolean;
  begin
    if (Origin <> nil) or HasNone then Exit(False);
    case Space of
      TColorSpace.kSRGBLegacy: Result := (Types[0] = Types[1]) and (Types[1] = Types[2]);
      TColorSpace.kHSL:
        Result := (Types[1] <> TColorChannelType.kNumber) and (Types[2] <> TColorChannelType.kNumber);
      else Result := False;
    end;
  end;

  { nil for none. }
  function Primitive(Value: TCSSValue): TCSSPrimitiveValue;
  begin
    if Value is TCSSPrimitiveValue then Result := TCSSPrimitiveValue(Value) else Result := nil;
  end;

var I: LongInt; IsLegacy, HasAlpha: Boolean; Numbers: TColorChannels; AlphaNumber: TOptional<Double>;
  Literal: TCSSNumericLiteralValue;
begin
  Result := nil;
  Origin := nil;
  HasNone := False;
  if ConsumeIdent(Stream, [TCSSValueID.kFrom]) <> nil then
  begin
    Origin := ConsumeColor(Stream, Context, Allowed);
    if Origin = nil then Exit;
  end;
  if FunctionID = TCSSValueID.kColor then
  begin
    if Stream.Peek.GetType <> kIdentToken then Exit;
    Space := SpaceFromWord(Stream.ConsumeIncludingWhitespace.Id);
  end
  else Space := SpaceFromFunction(FunctionID);
  if Space = TColorSpace.kNone then Exit;
  Metadata := MetadataForColorSpace(Space);
  if Origin <> nil then
  begin
    SetLength(ChannelMap, 4);
    for I := 0 to 3 do
    begin
      if I < 3 then ChannelMap[I].ID := Metadata.ChannelName[I] else ChannelMap[I].ID := TCSSValueID.kAlpha;
      ChannelMap[I].HasValue := False;
    end;
  end;

  if not Channel(ColorChannelIsHue(Space, 0), Channels[0], Types[0]) then Exit;
  { The first comma decides: with one it is the old way, and all others must be there too. }
  IsLegacy := ConsumeCommaIncludingWhitespace(Stream);
  if not Channel(ColorChannelIsHue(Space, 1), Channels[1], Types[1]) or
    (ConsumeCommaIncludingWhitespace(Stream) <> IsLegacy) or
    not Channel(ColorChannelIsHue(Space, 2), Channels[2], Types[2]) then
    Exit;
  if IsLegacy then HasAlpha := ConsumeCommaIncludingWhitespace(Stream)
  else HasAlpha := ConsumeSlashIncludingWhitespace(Stream);
  Alpha := nil;
  AlphaType := TColorChannelType.kNumber;
  if HasAlpha and not Channel(False, Alpha, AlphaType) or not Stream.AtEnd or IsLegacy and not LegacyIsRight then Exit;

  { A colour made from another one is worked out when the style is computed. }
  if Origin <> nil then
    Exit(TCSSRelativeColorValue.Create(Origin, Space, Channels[0], Channels[1], Channels[2], Alpha));
  if not (ChannelIsResolvable(Channels[0], Space) and ChannelIsResolvable(Channels[1], Space) and
    ChannelIsResolvable(Channels[2], Space) and ((Alpha = nil) or ChannelIsResolvable(Alpha, Space))) then
  begin
    if Alpha = nil then Alpha := TCSSNumericLiteralValue.Create(1, TUnitType.kNumber);
    Exit(TCSSUnresolvedColorValue.Create(Space, Primitive(Channels[0]), Primitive(Channels[1]), Primitive(Channels[2]),
      Types, Primitive(Alpha), AlphaType));
  end;
  { From here on all numbers are known, and the colour can be made at once. }
  for I := 0 to 2 do
  begin
    if Types[I] = TColorChannelType.kNone then Continue;
    Literal := NumericLiteral(Channels[I]);
    if Types[I] = TColorChannelType.kPercentage then
      Numbers[I] := ClampCSSDouble(Literal.DoubleValue) / 100 * Metadata.ChannelPercentage[I]
    else if Literal.IsAngle then Numbers[I] := Literal.ComputeDegrees(nil)
    else Numbers[I] := Literal.DoubleValue;
  end;
  if Alpha = nil then AlphaNumber := 1.0
  else if AlphaType <> TColorChannelType.kNone then
  begin
    Literal := NumericLiteral(Alpha);
    if AlphaType = TColorChannelType.kPercentage then
      AlphaNumber := EnsureRange(ClampCSSDouble(Literal.DoubleValue) / 100, 0.0, 1.0)
    else AlphaNumber := EnsureRange(ClampCSSDouble(Literal.DoubleValue), 0.0, 1.0);
  end;
  MakePerColorSpaceAdjustments(False, IsLegacy, Space, Numbers, AlphaNumber);
  Result := TCSSColor.Create(ColorFromChannels(Space, Numbers, AlphaNumber));
end;

{ #rrggbb and the shorter ways. AcceptQuirkyColors: old pages may leave out the number sign. }
function ConsumeHexColor(var Stream: TCSSParserTokenStream; AcceptQuirkyColors: Boolean): TCSSValue;
var Token: PCSSParserToken; Color: TColor; Digits: UnicodeString;
begin
  Token := Stream.Peek;
  if Token.GetType = kHashToken then
  begin
    if not TColor.ParseHexColor(Token.Value, Color) then Exit(nil);
  end
  else if AcceptQuirkyColors and (Token.GetType in [kNumberToken, kDimensionToken, kIdentToken]) then
  begin
    { 000001 is a number, and 0000ff one with a unit }
    if Token.GetType = kIdentToken then Digits := Token.Value.ToString
    else
    begin
      if (Token.GetNumericValueType <> kIntegerValueType) or (Token.NumericValue < 0) or
        (Token.NumericValue >= 1000000) then
        Exit(nil);
      Str(Trunc(Token.NumericValue), Digits);
      if Token.GetType = kDimensionToken then Digits := Digits + Token.Value.ToString;
      while Length(Digits) < 6 do Digits := '0' + Digits;
    end;
    if (Length(Digits) <> 3) and (Length(Digits) <> 6) or
      not TColor.ParseHexColor(TStringView.Create(Digits), Color) then
      Exit(nil);
  end
  else Exit(nil);
  Stream.ConsumeIncludingWhitespace;
  Result := TCSSColor.Create(Color);
end;

{ One value for a light and one for a dark page. }
function LightDarkArguments(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext): TCSSValue;
var Light, Dark: TCSSValue;
begin
  Light := Consume(Stream, Context);
  if (Light = nil) or not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  Dark := Consume(Stream, Context);
  if Dark = nil then Exit(nil);
  Result := TCSSLightDarkValuePair.Create(Light, Dark);
end;

{ light-dark(white, black), for whatever kind of value Consume reads. }
function ConsumeLightDark(Consume: TConsumeFunction; var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.FunctionId <> TCSSValueID.kLightDark then Exit(nil);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := LightDarkArguments(Consume, Stream, Context);
  if (Result <> nil) and not Guard.Release then Result := nil;
  Guard.Leave;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

{ Without the last parameter, so that it can be handed over. }
function ConsumeAnyColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeColor(Stream, Context);
end;

{ A colour for a place where there is no element, such as in a <canvas>. }
function ConsumeElementlessColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeColor(Stream, Context, TColorParserContext.kNoElementNoProperty);
end;

{ All the ways to say a colour. Allowed says how much it may depend on the element. }
function ConsumeColorInternal(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  AcceptQuirkyColors: Boolean; Allowed: TColorParserContext): TCSSValue;
var ID: TCSSValueID; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.GetType = kFunctionToken then
  begin
    ID := Stream.Peek.FunctionId;
    case ID of
      TCSSValueID.kLightDark:
        case Allowed of
          TColorParserContext.kAll: Exit(ConsumeLightDark(@ConsumeAnyColor, Stream, Context));
          TColorParserContext.kNoElementNoProperty:
            Exit(ConsumeLightDark(@ConsumeElementlessColor, Stream, Context));
          else Exit(nil);
        end;
      TCSSValueID.kColorMix, TCSSValueID.kContrastColor, TCSSValueID.kColor, TCSSValueID.kRgb, TCSSValueID.kRgba,
      TCSSValueID.kHsl, TCSSValueID.kHsla, TCSSValueID.kHwb, TCSSValueID.kLab, TCSSValueID.kLch, TCSSValueID.kOklab,
      TCSSValueID.kOklch: ;
      else Exit(nil);
    end;
    Guard.Enter(Stream);
    Stream.ConsumeWhitespace;
    if ID = TCSSValueID.kColorMix then Result := ColorMixArguments(Stream, Context, Allowed)
    else if ID = TCSSValueID.kContrastColor then Result := ContrastColorArguments(Stream, Context, Allowed)
    else Result := ColorFunctionArguments(Stream, Context, ID, Allowed);
    if (Result <> nil) and not Guard.Release then Result := nil;
    Guard.Leave;
    if Result <> nil then Stream.ConsumeWhitespace;
    Exit;
  end;
  ID := Stream.Peek.Id;
  if IsColorKeyword(ID) then
  begin
    if not IsValueAllowedInMode(ID, Context.Mode) or (Allowed = TColorParserContext.kAbsolute) and
      ((ID = TCSSValueID.kCurrentcolor) or IsSystemColorIncludingDeprecated(ID) or IsSystemColor(ID)) then
      Exit(nil);
    Exit(ConsumeIdent(Stream));
  end;
  Result := ConsumeHexColor(Stream, AcceptQuirkyColors);
end;

function ConsumeColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Allowed: TColorParserContext): TCSSValue;
begin
  Result := ConsumeColorInternal(Stream, Context, False, Allowed);
end;

{ For the few properties that take colours without a number sign in quirks mode. }
function ConsumeColorMaybeQuirky(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeColorInternal(Stream, Context, IsQuirksModeBehavior(Context.Mode), TColorParserContext.kAll);
end;

end.
