{ blink.css_parsing_utils_text - reads the values of properties for fonts, text,
  counters and content. After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.h and .cc
  and css/parser/font_variant_*_parser.*. Copyright 2016-2024 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - The parts of font-variant-alternates are functions with a list of names,
    not a class of their own.
  - text-overflow with a string and full-width in text-transform are
    experiments, and are left out. }
unit blink.css_parsing_utils_text;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_primitive_value,
  blink.css_parsing_utils;

{ --- fonts }
{ a string, or words with one space between them; not serif and its like }
function ConsumeFamilyName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontFamily(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk):
  TCSSValue;
function ConsumeFontSizeAdjust(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ in @font-face these three take a range too }
function ConsumeFontStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontStretch(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontWeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ only the words, as in font }
function ConsumeFontStretchKeywordOnly(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontPalette(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ font-feature-settings }
function ConsumeFontFeatureSettings(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontVariationSettings(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFontLanguageOverride(var Stream: TCSSParserTokenStream): TCSSValue;

type
  TWordGroups = array of TCSSValueIDs;

  { reads words, of each group at most one, as they come }
  TFontVariantWords = record
  private
    FGroups: TWordGroups;
    FFound: array of TCSSValue;
    FAsWritten: Boolean;
    FList: TCSSValueList;
  public
    { AsWritten: the order stays. Else it is that of the groups }
    procedure Init(const Groups: TWordGroups; AsWritten: Boolean);
    function ConsumeOne(var Stream: TCSSParserTokenStream): Boolean;
    { nil if there were none }
    function Value: TCSSValueList;
  end;

  { the same for the functions of font-variant-alternates }
  TFontVariantAlternates = record
  private
    FFound: array[0..6] of TCSSValue;
  public
    procedure Init;
    function ConsumeOne(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
    function Value: TCSSValueList;
  end;

function FontVariantLigatureWords: TWordGroups;
function FontVariantNumericWords: TWordGroups;
function FontVariantEastAsianWords: TWordGroups;

function ConsumeFontVariantWords(var Stream: TCSSParserTokenStream; const Groups: TWordGroups; AsWritten: Boolean):
  TCSSValue;
function ConsumeFontVariantAlternates(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeLineHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeMathDepth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- text }
function ConsumeSpacing(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTextBoxEdge(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextDecorationLine(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextTransform(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextIndent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTextUnderlinePosition(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextEmphasisPosition(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextEmphasisStyle(var Stream: TCSSParserTokenStream): TCSSValue;
function ConsumeTextFit(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeHyphenateLimitChars(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeInitialLetter(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeQuotes(var Stream: TCSSParserTokenStream): TCSSValue;

{ --- counters and content }
{ the name of a kind of numbering, such as decimal }
function ConsumeCounterStyleName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSCustomIdentValue;
{ of counter-reset and its kind }
function ConsumeCounters(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultValue: LongInt):
  TCSSValue;
function ConsumeContent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

implementation

uses blink.string_functions, blink.atomic_string, blink.css_unit_type, blink.css_parser_mode, blink.color,
  blink.css_values, blink.css_parsing_utils_images,
  blink.ua_counter_style_map;

type
  Kw = TCSSValueID;

const
  kAll = TCSSValueRange.kAll;
  kNonNegative = TCSSValueRange.kNonNegative;

{ if it is only a number: is it outside of these? }
function IsLiteralOutside(Value: TCSSPrimitiveValue; Lowest, Highest: Double): Boolean;
begin
  Result := (Value is TCSSNumericLiteralValue) and
    ((TCSSNumericLiteralValue(Value).DoubleValue < Lowest) or (TCSSNumericLiteralValue(Value).DoubleValue > Highest));
end;

{ Within @font-face a property describes a font file. There it may have two values, which say from where to where a
  variable font can go. }
function IsFontFace(Context: TCSSParserContext): Boolean;
begin
  Result := Context.Mode = kCSSFontFaceRuleMode;
end;

{ --- fonts }

{ A name in quotes, or several words without, such as Times New Roman, which are joined with single spaces. }
function ConsumeFamilyName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Name: UnicodeString; First: TCSSValueID; Count: LongInt;
begin
  if Stream.Peek.GetType = kStringToken then
    Exit(TCSSFontFamilyValue.Create(TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value)));
  First := Stream.Peek.Id;
  Name := '';
  Count := 0;
  while Stream.Peek.GetType = kIdentToken do
  begin
    if Count > 0 then Name := Name + ' ';
    Name := Name + Stream.ConsumeIncludingWhitespace.Value.ToString;
    Inc(Count);
  end;
  if (Count = 0) or (Count = 1) and not IsCustomIdent(First) then Exit(nil);
  Result := TCSSFontFamilyValue.Create(TAtomicString.Create(Name));
end;

{ A generic family such as serif, or a name. }
function ConsumeFamily(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdentRange(Stream, Kw.kSerif, Kw.kMath);
  if Result = nil then Result := ConsumeFamilyName(Stream, Context);
end;

function ConsumeFontFamily(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeCommaSeparatedList(@ConsumeFamily, Stream, Context);
end;

{ A step such as large, math for formulas, or a length. In quirks mode a number without a unit is taken as pixels. }
function ConsumeFontSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk):
  TCSSValue;
begin
  Result := ConsumeIdentRange(Stream, Kw.kXxSmall, Kw.kWebkitXxxLarge);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kMath]);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative, Unitless);
end;

{ The measure ex-height is the usual one, so it is not kept. }
function ConsumeFontSizeAdjust(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Metric: TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Metric := ConsumeIdent(Stream, [Kw.kExHeight, Kw.kCapHeight, Kw.kChWidth, Kw.kIcWidth, Kw.kIcHeight]);
  Result := ConsumeNumber(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kFromFont]);
  if (Result <> nil) and (Metric <> nil) and (Metric.ValueID <> Kw.kExHeight) then
    Result := TCSSValuePair.Create(Metric, Result, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

{ oblique may have an angle after it. A calc() cannot be checked here and is cut later. }
function ConsumeFontStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Start, Finish: TCSSPrimitiveValue;

  { oblique 0deg is the same as normal. }
  function IsZero(Angle: TCSSPrimitiveValue): Boolean;
  begin
    Result := (Angle = nil) or (Angle is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(
      Angle).DoubleValue = 0);
  end;

begin
  Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kItalic]);
  if (Result = nil) and IsFontFace(Context) then Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  Result := ConsumeIdent(Stream, [Kw.kOblique]);
  if Result = nil then Exit;
  Start := ConsumeAngle(Stream, Context);
  if Start = nil then Exit;
  if IsLiteralOutside(Start, -90, 90) then Exit(nil);
  Finish := nil;
  if IsFontFace(Context) and not Stream.AtEnd then
  begin
    Finish := ConsumeAngle(Stream, Context);
    if (Finish = nil) or IsLiteralOutside(Finish, -90, 90) then Exit(nil);
  end;
  if IsZero(Start) and IsZero(Finish) then Result := TCSSIdentifierValue.Create(Kw.kNormal)
  else Result := TCSSFontStyleRangeValue.Create(Start, Finish);
end;

{ The shorthand font takes only the words, because a percentage there would be the size. }
function ConsumeFontStretchKeywordOnly(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result = nil then Result := ConsumeIdentRange(Stream, Kw.kUltraCondensed, Kw.kUltraExpanded);
  if (Result = nil) and IsFontFace(Context) then Result := ConsumeIdent(Stream, [Kw.kAuto]);
end;

function ConsumeFontStretch(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Finish: TCSSValue;
begin
  Result := ConsumeFontStretchKeywordOnly(Stream, Context);
  if Result <> nil then Exit;
  Result := ConsumePercent(Stream, Context, kNonNegative);
  if (Result = nil) or not IsFontFace(Context) or Stream.AtEnd then Exit;
  Finish := ConsumePercent(Stream, Context, kNonNegative);
  if Finish = nil then Result := nil else Result := TCSSValueList.SpaceSeparatedOf([Result, Finish]);
end;

{ bold, bolder and so on, or a number from 1 to 1000. }
function ConsumeFontWeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Finish: TCSSValue;

  function Number: TCSSPrimitiveValue;
  begin
    Result := ConsumeNumber(Stream, Context, kNonNegative);
    if IsLiteralOutside(Result, 1, 1000) then Result := nil;
  end;

begin
  if IsFontFace(Context) then Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kBold, Kw.kAuto])
  else Result := ConsumeIdentRange(Stream, Kw.kNormal, Kw.kLighter);
  if Result <> nil then Exit;
  { it is still there for what comes next in font }
  if (Stream.Peek.GetType = kNumberToken) and
    ((Stream.Peek.NumericValue < 1) or (Stream.Peek.NumericValue > 1000)) then Exit;
  Result := Number;
  if (Result = nil) or not IsFontFace(Context) or Stream.AtEnd then Exit;
  Finish := Number;
  if Finish = nil then Result := nil else Result := TCSSValueList.SpaceSeparatedOf([Result, Finish]);
end;

{ palette-mix(in oklch, normal 30%, --mine), much as color-mix() does it with two colours. }
function ConsumePaletteMix(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  Space: TColorSpace;
  Method: THueInterpolationMethod;
  Palettes: array[0..1] of TCSSValue;
  Percentages: array[0..1] of TCSSPrimitiveValue;
  I: LongInt;

  function IsZero(Value: TCSSPrimitiveValue): Boolean;
  begin
    Result := (Value is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(Value).DoubleValue = 0);
  end;

begin
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if not ConsumeColorInterpolationSpace(Stream, Space, Method) then Exit;
  for I := 0 to 1 do
  begin
    if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
    Palettes[I] := ConsumeFontPalette(Stream, Context);
    { The percentage may stand before or after the palette. }
    Percentages[I] := ConsumePercent(Stream, Context, kAll);
    if Palettes[I] = nil then Palettes[I] := ConsumeFontPalette(Stream, Context);
    if (Palettes[I] = nil) or IsLiteralOutside(Percentages[I], 0, 100) then Exit;
  end;
  if IsZero(Percentages[0]) and IsZero(Percentages[1]) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSPaletteMixValue.Create(Palettes[0], Palettes[1], Percentages[0], Percentages[1], Space, Method);
end;

{ Which of the palettes in a font with colours is taken. }
function ConsumeFontPalette(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kLight, Kw.kDark]);
  if Result <> nil then Exit;
  if Stream.Peek.FunctionId = Kw.kPaletteMix then Result := ConsumePaletteMix(Stream, Context)
  else Result := ConsumeDashedIdent(Stream);
end;

{ A tag has four letters. Without a value, or with on, a feature has the value 1. An axis needs a number. }
function ConsumeTagAndValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsVariation: Boolean):
  TCSSValue;
var Tag: TAtomicString; Text: UnicodeString; C: WideChar; Value: TCSSPrimitiveValue; Switch: TCSSIdentifierValue;
begin
  if (Stream.Peek.GetType <> kStringToken) or (Stream.Peek.Value.Length <> 4) then Exit(nil);
  Text := Stream.ConsumeIncludingWhitespace.Value.ToString;
  for C in Text do
    if (C < #$20) or (C > #$7E) then Exit(nil);
  Tag := TAtomicString.Create(Text);
  if IsVariation then Value := ConsumeNumber(Stream, Context, kAll) else Value := ConsumeInteger(Stream, Context);
  if (Value = nil) and IsVariation and not IsFontFace(Context) then Exit(nil);
  if Value = nil then
  begin
    Switch := ConsumeIdent(Stream, [Kw.kOn, Kw.kOff]);
    Value := TCSSNumericLiteralValue.Create(Ord((Switch = nil) or (Switch.ValueID = Kw.kOn)), TUnitType.kNumber);
  end;
  if IsVariation then Result := TCSSFontVariationValue.Create(Tag, Value)
  else Result := TCSSFontFeatureValue.Create(Tag, Value);
end;

{ Without the third parameter, as the reader of lists wants it. }
function ConsumeFeatureTag(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeTagAndValue(Stream, Context, False);
end;

function ConsumeVariationTag(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeTagAndValue(Stream, Context, True);
end;

function ConsumeFontFeatureSettings(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result = nil then Result := ConsumeCommaSeparatedList(@ConsumeFeatureTag, Stream, Context);
end;

function ConsumeFontVariationSettings(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result = nil then Result := ConsumeCommaSeparatedList(@ConsumeVariationTag, Stream, Context);
end;

{ A language system of OpenType, for example "SRB" for Serbian forms of letters. }
function ConsumeFontLanguageOverride(var Stream: TCSSParserTokenStream): TCSSValue;
const kMaxLength = 4;
var Language: TCSSStringValue; Text: UnicodeString; C: WideChar;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result <> nil then Exit;
  Language := ConsumeString(Stream);
  if (Language = nil) or (Length(Language.Value) > kMaxLength) then Exit;
  Text := Language.Value;
  while (Text <> '') and IsHTMLSpace(Text[Length(Text)]) do SetLength(Text, Length(Text) - 1);
  for C in Text do
    if C > #$7F then Exit;
  if Text <> '' then Result := TCSSStringValue.Create(Text);
end;

{ TFontVariantWords }

{ Groups: of the words in one group only one may be there. AsWritten: do they keep the order of the page, or that of the
  groups? }
procedure TFontVariantWords.Init(const Groups: TWordGroups; AsWritten: Boolean);
begin
  FGroups := Groups;
  FFound := nil;
  SetLength(FFound, Length(Groups));
  FAsWritten := AsWritten;
  FList := TCSSValueList.CreateSpaceSeparated;
end;

{ Reads one word that belongs to a group not used so far. }
function TFontVariantWords.ConsumeOne(var Stream: TCSSParserTokenStream): Boolean;
var I: SizeInt;
begin
  for I := 0 to High(FGroups) do
    if FFound[I] = nil then
    begin
      FFound[I] := ConsumeIdent(Stream, FGroups[I]);
      if FFound[I] = nil then Continue;
      FList.Append(FFound[I]);
      Exit(True);
    end;
  Result := False;
end;

{ nil if there was none. }
function TFontVariantWords.Value: TCSSValueList;
begin
  if FList.Count = 0 then Exit(nil);
  if FAsWritten then Result := FList else Result := TCSSValueList.SpaceSeparatedOf(FFound);
end;

{ The groups of words for each of the properties. }
function FontVariantLigatureWords: TWordGroups;
begin
  Result := [
    [Kw.kNoCommonLigatures, Kw.kCommonLigatures],
    [Kw.kNoDiscretionaryLigatures, Kw.kDiscretionaryLigatures],
    [Kw.kNoHistoricalLigatures, Kw.kHistoricalLigatures],
    [Kw.kNoContextual, Kw.kContextual]];
end;

function FontVariantNumericWords: TWordGroups;
begin
  Result := [
    [Kw.kLiningNums, Kw.kOldstyleNums],
    [Kw.kProportionalNums, Kw.kTabularNums],
    [Kw.kDiagonalFractions, Kw.kStackedFractions],
    [Kw.kOrdinal],
    [Kw.kSlashedZero]];
end;

function FontVariantEastAsianWords: TWordGroups;
begin
  Result := [
    [Kw.kJis78, Kw.kJis83, Kw.kJis90, Kw.kJis04, Kw.kSimplified, Kw.kTraditional],
    [Kw.kFullWidth, Kw.kProportionalWidth],
    [Kw.kRuby]];
end;

{ All words of one of these properties. }
function ConsumeFontVariantWords(var Stream: TCSSParserTokenStream; const Groups: TWordGroups; AsWritten: Boolean):
  TCSSValue;
var Words: TFontVariantWords;
begin
  Words.Init(Groups, AsWritten);
  while Words.ConsumeOne(Stream) do ;
  Result := Words.Value;
end;

function ConsumeAlternateName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeCustomIdent(Stream);
end;

{  }
function ConsumeAlternate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSFunctionValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; ID: TCSSValueID; Names: TCSSValueList; I: SizeInt;
begin
  Result := nil;
  ID := Stream.Peek.FunctionId;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Names := ConsumeCommaSeparatedList(@ConsumeAlternateName, Stream, Context);
  if (Names = nil) or not Stream.AtEnd then Exit;
  { Only these two can take several names. }
  if (Names.Count > 1) and (ID <> Kw.kStyleset) and (ID <> Kw.kCharacterVariant) then Exit;
  Guard.Release;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSFunctionValue.Create(ID);
  for I := 0 to Names.Count - 1 do Result.Append(Names[I]);
end;

{ TFontVariantAlternates }

procedure TFontVariantAlternates.Init;
begin
  FillChar(FFound, SizeOf(FFound), 0);
end;

{ Reads one word or function. False if nothing fits. }
function TFontVariantAlternates.ConsumeOne(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
const
  { in the order in which they are written }
  Kinds: array[0..6] of TCSSValueID = (Kw.kStylistic, Kw.kHistoricalForms, Kw.kStyleset, Kw.kCharacterVariant,
    Kw.kSwash,
    Kw.kOrnaments, Kw.kAnnotation);
var I: LongInt;
begin
  for I := 0 to High(Kinds) do
  begin
    { only this one may come again }
    if (Kinds[I] = Kw.kHistoricalForms) and (ConsumeIdent(Stream, [Kw.kHistoricalForms]) <> nil) then
    begin
      FFound[I] := TCSSIdentifierValue.Create(Kw.kHistoricalForms);
      Exit(True);
    end;
    if FFound[I] <> nil then Continue;
    if Kinds[I] = Kw.kHistoricalForms then Continue;
    if Stream.Peek.FunctionId = Kinds[I] then FFound[I] := ConsumeAlternate(Stream, Context);
    if FFound[I] <> nil then Exit(True);
  end;
  Result := False;
end;

function TFontVariantAlternates.Value: TCSSValueList;
begin
  Result := TCSSValueList.SpaceSeparatedOf(FFound);
  if Result.Count = 0 then Result := nil;
end;

{ All of them, in any order. }
function ConsumeFontVariantAlternates(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Alternates: TFontVariantAlternates;
begin
  Alternates.Init;
  while Alternates.ConsumeOne(Stream, Context) do ;
  Result := Alternates.Value;
end;

{ A plain number counts times the size of the font, and is inherited as that number. }
function ConsumeLineHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result = nil then Result := ConsumeNumber(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
end;

{ auto-add, a number, or add(n). }
function ConsumeMathDepth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TBlockGuard; Value: TCSSValue; Sum: TCSSFunctionValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAutoAdd]);
  if Result = nil then Result := ConsumeInteger(Stream, Context);
  if (Result <> nil) or (Stream.Peek.FunctionId <> Kw.kAdd) then Exit;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Value := ConsumeInteger(Stream, Context);
  if not Stream.AtEnd then Value := nil;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  if Value = nil then Exit;
  Sum := TCSSFunctionValue.Create(Kw.kAdd);
  Sum.Append(Value);
  Result := Sum;
end;

{ --- text }

{ For letter-spacing and word-spacing. }
function ConsumeSpacing(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kAll, TUnitlessQuirk.kAllow);
end;

{ Which height of the letters counts as the upper and which as the lower edge. }
function ConsumeTextBoxEdge(var Stream: TCSSParserTokenStream): TCSSValue;
var State: TCSSParserTokenStream.TState; Over, Under: TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Over := ConsumeIdent(Stream, [Kw.kText, Kw.kCap, Kw.kEx]);
  if Over = nil then Exit;
  Under := ConsumeIdent(Stream, [Kw.kText, Kw.kAlphabetic]);
  { cap and ex do not say what is below, but text does }
  if Over.ValueID = Kw.kText then
  begin
    if (Under = nil) or (Under.ValueID = Kw.kText) then Exit(Over);
  end
  else if Under = nil then
  begin
    Stream.Restore(State);
    Exit;
  end;
  Result := TCSSValueList.SpaceSeparatedOf([Over, Under]);
end;

{ none, one of the two words for errors, or any of the four kinds of lines together. }
function ConsumeTextDecorationLine(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  if Stream.Peek.Id = Kw.kNone then Exit(ConsumeIdent(Stream));
  if PeekedIdentMatches(Stream, [Kw.kSpellingError, Kw.kGrammarError]) then
    Exit(TCSSValueList.SpaceSeparatedOf([ConsumeIdent(Stream)]));
  Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kUnderline], [Kw.kOverline], [Kw.kLineThrough], [Kw.kBlink]]);
end;

function ConsumeTextTransform(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Result := ConsumeIdent(Stream, [Kw.kMathAuto, Kw.kCapitalize, Kw.kUppercase, Kw.kLowercase]);
  if Result <> nil then Result := TCSSValueList.SpaceSeparatedOf([Result]);
end;

{ A length, and before or after it hanging and each-line in any order. }
function ConsumeTextIndent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Length, Hanging, EachLine: TCSSValue;

  procedure ReadWords;
  begin
    if Hanging = nil then Hanging := ConsumeIdent(Stream, [Kw.kHanging]);
    if EachLine = nil then EachLine := ConsumeIdent(Stream, [Kw.kEachLine]);
    if Hanging = nil then Hanging := ConsumeIdent(Stream, [Kw.kHanging]);
  end;

begin
  Hanging := nil;
  EachLine := nil;
  ReadWords;
  Length := ConsumeLengthOrPercent(Stream, Context, kAll, TUnitlessQuirk.kAllow);
  if Length = nil then Exit(nil);
  ReadWords;
  if (Hanging = nil) and (EachLine = nil) then Exit(Length);
  Result := TCSSValueList.SpaceSeparatedOf([Length, Hanging, EachLine]);
end;

{ One word of each group at most. }
function ConsumeTextUnderlinePosition(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result = nil then
    Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kFromFont, Kw.kUnder], [Kw.kLeft, Kw.kRight]]);
end;

function ConsumeTextEmphasisPosition(var Stream: TCSSParserTokenStream): TCSSValue;
var Words: TCSSValueList;
begin
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kOver, Kw.kUnder], [Kw.kRight, Kw.kLeft]]);
  Result := Words;
  { left or right alone is not enough }
  if (Words <> nil) and not IdentMatches(TCSSIdentifierValue(Words[0]).ValueID, [Kw.kOver, Kw.kUnder]) then
    Result := nil;
end;

{ The marks beside East Asian text: a string, or a form that is filled or open. }
function ConsumeTextEmphasisStyle(var Stream: TCSSParserTokenStream): TCSSValue;
var Words: TCSSValueList;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeString(Stream);
  if Result <> nil then Exit;
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kFilled, Kw.kOpen],
    [Kw.kDot, Kw.kCircle, Kw.kDoubleCircle, Kw.kTriangle, Kw.kSesame]]);
  if (Words <> nil) and (Words.Count = 1) then Result := Words[0] else Result := Words;
end;

{ Whether text is made larger or smaller to fill its lines, and how far that may go. }
function ConsumeTextFit(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Kind, Target, Limit: TCSSValue;
begin
  Kind := ConsumeIdent(Stream, [Kw.kNone, Kw.kGrow, Kw.kShrink]);
  if Kind = nil then Exit(nil);
  Target := ConsumeIdent(Stream, [Kw.kConsistent, Kw.kPerLine, Kw.kPerLineAll]);
  Limit := ConsumePercent(Stream, Context, kNonNegative);
  Result := TCSSValueList.SpaceSeparatedOf([Kind, Target, Limit]);
end;

{ Up to three numbers: letters of the word, before the hyphen and after it. }
function ConsumeHyphenateLimitChars(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var List: TCSSValueList; Value: TCSSValue;
begin
  List := TCSSValueList.CreateSpaceSeparated;
  while not Stream.AtEnd and (List.Count < 3) do
  begin
    Value := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kPositiveInteger);
    if Value = nil then Value := ConsumeIdent(Stream, [Kw.kAuto]);
    if Value = nil then Break;
    List.Append(Value);
  end;
  if List.Count = 0 then Result := nil else Result := List;
end;

{ How many lines high a first letter is, and how far down it sinks. }
function ConsumeInitialLetter(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Size: TCSSPrimitiveValue; Sink: TCSSValue; WordIsFirst: Boolean;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result <> nil then Exit;
  Sink := ConsumeIdent(Stream, [Kw.kDrop, Kw.kRaise]);
  WordIsFirst := Sink <> nil;
  Size := ConsumeNumber(Stream, Context, kNonNegative);
  if (Size = nil) or IsLiteralOutside(Size, 1, 1e308) then Exit;
  if not WordIsFirst then
  begin
    Sink := ConsumeIdent(Stream, [Kw.kDrop, Kw.kRaise]);
    if Sink = nil then Sink := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kPositiveInteger);
  end;
  Result := TCSSValueList.SpaceSeparatedOf([Size, Sink]);
end;

{ Pairs of quotation marks, the outer pair first. }
function ConsumeQuotes(var Stream: TCSSParserTokenStream): TCSSValue;
var List: TCSSValueList; Mark: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kNone]);
  if Result <> nil then Exit;
  List := TCSSValueList.CreateSpaceSeparated;
  repeat
    Mark := ConsumeString(Stream);
    if Mark <> nil then List.Append(Mark);
  until Mark = nil;
  { an opening and a closing one each }
  if (List.Count > 0) and not Odd(List.Count) then Result := List;
end;

{ --- counters and content }

{ The name of a counter style, which need not exist yet. }
function ConsumeCounterStyleName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSCustomIdentValue;
var Lower: UnicodeString;
begin
  Result := ConsumeCustomIdent(Stream, [Kw.kNone]);
  if (Result = nil) or (Context.Mode = kUASheetMode) then Exit;
  { those that the browser knows are the same in capitals }
  Lower := ToAsciiLowerString(UnicodeString(Result.Value));
  if (Lower <> UnicodeString(Result.Value)) and IsUACounterStyleName(Lower) then
    Result := TCSSCustomIdentValue.Create(TAtomicString.Create(Lower));
end;

{ Names of counters with a number each. DefaultValue is taken where there is none: 1 for counter-increment, 0 for
  counter-reset. }
function ConsumeCounters(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultValue: LongInt):
  TCSSValue;
var List: TCSSValueList; Name: TCSSCustomIdentValue; Value: TCSSPrimitiveValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  List := TCSSValueList.CreateSpaceSeparated;
  repeat
    Name := ConsumeCustomIdent(Stream, [Kw.kNone]);
    if Name = nil then Break;
    Value := ConsumeInteger(Stream, Context);
    if Value = nil then Value := TCSSNumericLiteralValue.Create(DefaultValue, TUnitType.kInteger);
    List.Append(TCSSCounterValue.Create(Name, Value, False));
  until Stream.AtEnd;
  if List.Count > 0 then Result := List;
end;

{ counter(name, style) or counters(name, "separator", style), as it stands in content. }
function ConsumeCounterContent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; IsCounters: Boolean; Name, Style: TCSSCustomIdentValue;
  Separator: TCSSStringValue;
begin
  Result := nil;
  if not (Stream.Peek.GetType = kFunctionToken) or
    not IdentMatches(Stream.Peek.FunctionId, [Kw.kCounter, Kw.kCounters]) then Exit;
  IsCounters := Stream.Peek.FunctionId = Kw.kCounters;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Name := ConsumeCustomIdent(Stream);
  if Name = nil then Exit;
  if IsCounters then
  begin
    if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
    Separator := ConsumeString(Stream);
    if Separator = nil then Exit;
  end
  else Separator := TCSSStringValue.Create('');
  if not ConsumeCommaIncludingWhitespace(Stream) then Style := TCSSCustomIdentValue.Create(TAtomicString.Create(
    'decimal'))
  else if ConsumeIdent(Stream, [Kw.kNone]) <> nil then Style := TCSSCustomIdentValue.Create(TAtomicString.Create(
    'none'))
  else Style := ConsumeCounterStyleName(Stream, Context);
  if (Style = nil) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSCounterContentValue.Create(Name, Style, Separator);
end;

{ What ::before and its like show: strings, pictures, counters and quotation marks, one after the other. Behind a slash
  follows what is read aloud in the place of all that. The value always is a list with a slash, whose second part may be
  missing. }
function ConsumeContent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Values, AltValues, Both: TCSSValueList; Value: TCSSValue; HasAltText: Boolean;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone, Kw.kNormal]);
  if Result <> nil then Exit;
  Values := TCSSValueList.CreateSpaceSeparated;
  HasAltText := False;
  repeat
    Value := ConsumeImage(Stream, Context);
    if Value = nil then
      Value := ConsumeIdent(Stream, [Kw.kOpenQuote, Kw.kCloseQuote, Kw.kNoOpenQuote, Kw.kNoCloseQuote]);
    if Value = nil then Value := ConsumeString(Stream);
    if Value = nil then Value := ConsumeCounterContent(Stream, Context);
    if Value <> nil then Values.Append(Value)
    else
    begin
      HasAltText := ConsumeSlashIncludingWhitespace(Stream);
      Break;
    end;
  until Stream.AtEnd;
  if Values.Count = 0 then Exit;
  Both := TCSSValueList.CreateSlashSeparated;
  Both.Append(Values);
  if HasAltText then
  begin
    AltValues := TCSSValueList.CreateSpaceSeparated;
    repeat
      Value := ConsumeCounterContent(Stream, Context);
      if Value = nil then Value := ConsumeString(Stream);
      if Value = nil then Break;
      AltValues.Append(Value);
    until Stream.AtEnd;
    if AltValues.Count = 0 then Exit;
    Both.Append(AltValues);
  end;
  Result := Both;
end;

end.
