{ blink.css_supports_parser - is what @supports asks for there? After Chromium
  150's third_party/blink/renderer/core/css/parser/css_supports_parser.* and
  css/properties/css_parsing_utils.cc. Copyright 2016-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - The one who reads whole style sheets descends from this, as it takes that
    to read a declaration.
  - blink-feature() knows only the parts of Blink that the style sheets of the
    browser itself ask for. }
unit blink.css_supports_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_value, blink.css_tokenizer, blink.css_parser_context;

type
  TSupportsResult = (kUnsupported, kSupported,
    { and then the rule is wrong }
    kParseFailure);

  TCSSSupportsParser = class
  private
    FContext: TCSSParserContext;
    function ConsumeInParens(var Stream: TCSSParserTokenStream): TSupportsResult;
    function ConsumeFunction(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeDeclarationInParens(var Stream: TCSSParserTokenStream): Boolean;
  protected
    { the name of a property comes next }
    function ConsumeSupportsDeclaration(var Stream: TCSSParserTokenStream): Boolean; virtual; abstract;
  public
    constructor Create(Context: TCSSParserContext);
    function ConsumeSupportsCondition(var Stream: TCSSParserTokenStream): TSupportsResult;
    property Context: TCSSParserContext read FContext;
  end;

{ what a font may be made with, and in which kind of file it may be. nil if there is no such word }
function ConsumeFontTechIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
function ConsumeFontFormatIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
{ which of them we know }
function IsSupportedKeywordTech(ID: TCSSValueID): Boolean;
function IsSupportedKeywordFormat(ID: TCSSValueID): Boolean;

implementation

uses blink.css_parser_mode, blink.css_parsing_utils, blink.css_selector_parser, blink.css_at_rule_id;

type
  Kw = TCSSValueID;

{ All the words that are good in font-tech(). }
function ConsumeFontTechIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kFeaturesOpentype, Kw.kFeaturesAat, Kw.kFeaturesGraphite, Kw.kColorCOLRv0,
    Kw.kColorCOLRv1, Kw.kColorSVG, Kw.kColorSbix, Kw.kColorCBDT, Kw.kVariations, Kw.kPalettes, Kw.kIncremental]);
end;

function ConsumeFontFormatIdent(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kCollection, Kw.kEmbeddedOpentype, Kw.kOpentype, Kw.kTruetype, Kw.kSVG,
    Kw.kWoff, Kw.kWoff2]);
end;

{ Those that this port can really do. SVG glyphs and Graphite are not among them, as in Chromium. }
function IsSupportedKeywordTech(ID: TCSSValueID): Boolean;
begin
  Result := IdentMatches(ID, [Kw.kFeaturesOpentype, Kw.kFeaturesAat, Kw.kColorCOLRv0, Kw.kColorCOLRv1, Kw.kColorSbix,
    Kw.kColorCBDT, Kw.kVariations, Kw.kPalettes, Kw.kAvar2]);
end;

function IsSupportedKeywordFormat(ID: TCSSValueID): Boolean;
begin
  Result := IdentMatches(ID, [Kw.kCollection, Kw.kOpentype, Kw.kTruetype, Kw.kWoff, Kw.kWoff2]);
end;

constructor TCSSSupportsParser.Create(Context: TCSSParserContext);
begin
  FContext := Context;
end;

{ The condition of @supports. Something that is not known is unsupported, which is different from a mistake in how it is
  written. }
function TCSSSupportsParser.ConsumeSupportsCondition(var Stream: TCSSParserTokenStream): TSupportsResult;
var Next: TSupportsResult;
begin
  Stream.ConsumeWhitespace;
  if ConsumeIfIdent(Stream, 'not') then
  begin
    Result := ConsumeInParens(Stream);
    case Result of
      TSupportsResult.kSupported: Result := TSupportsResult.kUnsupported;
      TSupportsResult.kUnsupported: Result := TSupportsResult.kSupported;
    end;
    Exit;
  end;
  Result := ConsumeInParens(Stream);
  { and and or cannot be mixed without parentheses. All parts are read even if the answer is known, to find mistakes. }
  if AtIdent(Stream.Peek^, 'and') then
    while ConsumeIfIdent(Stream, 'and') do
    begin
      Next := ConsumeInParens(Stream);
      if (Next = TSupportsResult.kParseFailure) or (Result = TSupportsResult.kSupported) then Result := Next;
    end
  else
    while ConsumeIfIdent(Stream, 'or') do
    begin
      Next := ConsumeInParens(Stream);
      if (Next = TSupportsResult.kParseFailure) or (Result = TSupportsResult.kUnsupported) then Result := Next;
    end;
end;

{ A condition in parentheses, a function, or a declaration as in (display: grid). }
function TCSSSupportsParser.ConsumeInParens(var Stream: TCSSParserTokenStream): TSupportsResult;
var Guard, Enclosed: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.GetType = kLeftParenthesisToken then
  begin
    Guard.Enter(Stream);
    Result := ConsumeSupportsCondition(Stream);
    if (Result = TSupportsResult.kSupported) and Guard.Release then
    begin
      Guard.Leave;
      Stream.ConsumeWhitespace;
      Exit;
    end;
    Guard.Leave;
  end;
  if ConsumeFunction(Stream) or ConsumeDeclarationInParens(Stream) then Exit(TSupportsResult.kSupported);
  { anything else in parentheses is for later versions of CSS }
  Result := TSupportsResult.kParseFailure;
  if not (Stream.Peek.GetType in [kLeftParenthesisToken, kFunctionToken]) then Exit;
  Enclosed.Enter(Stream);
  ConsumeAnyValue(Stream);
  if not Enclosed.Release then Exit;
  Enclosed.Leave;
  Stream.ConsumeWhitespace;
  Result := TSupportsResult.kUnsupported;
end;

{$I blink.blink_features.inc}

{ selector(), font-tech(), font-format(), at-rule() and named-feature(); blink-feature() in a style sheet of the
  browser }
function TCSSSupportsParser.ConsumeFunction(var Stream: TCSSParserTokenStream): Boolean;
var
  Name: TCSSValueID;
  IsBlinkFeature: Boolean;
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;

  function IsThere: Boolean;
  var
    Word: TCSSIdentifierValue;
    Feature: PWideChar;
  begin
    if IsBlinkFeature then
    begin
      if Stream.Peek.GetType = kIdentToken then
        for Feature in kBlinkFeatures do
          if Stream.Peek.Value = Feature then
          begin
            Stream.ConsumeIncludingWhitespace;
            Exit(True);
          end;
      Exit(False);
    end;
    if Name = Kw.kSelector then Exit(SupportsComplexSelector(Stream, FContext));
    if Name = Kw.kAtRule then
    begin
      if Stream.Peek.GetType <> kAtKeywordToken then Exit(False);
      Exit(not (CssAtRuleID(Stream.ConsumeIncludingWhitespace.Value) in
        [TCSSAtRuleID.kInvalid, TCSSAtRuleID.kCharset]));
    end;
    if Name = Kw.kFontTech then Word := ConsumeFontTechIdent(Stream)
    else if Name = Kw.kFontFormat then Word := ConsumeFontFormatIdent(Stream)
    else Word := ConsumeIdent(Stream);
    if Word = nil then Exit(False);
    if Name = Kw.kFontTech then Result := IsSupportedKeywordTech(Word.ValueID)
    else if Name = Kw.kFontFormat then Result := IsSupportedKeywordFormat(Word.ValueID)
    else Result := Word.ValueID = Kw.kAnchorPositionFollowsTransforms;
  end;

begin
  if Stream.Peek.GetType <> kFunctionToken then Exit(False);
  Name := Stream.Peek.FunctionId;
  IsBlinkFeature := (FContext.Mode = kUASheetMode) and (Stream.Peek.Value = 'blink-feature');
  if not IsBlinkFeature and not IdentMatches(Name, [Kw.kSelector, Kw.kFontTech, Kw.kFontFormat, Kw.kAtRule,
    Kw.kNamedFeature]) then Exit(False);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := IsThere and Guard.Release;
  Guard.Leave;
  if Result then Stream.ConsumeWhitespace;
end;

{ A declaration is supported if it can be read as one. }
function TCSSSupportsParser.ConsumeDeclarationInParens(var Stream: TCSSParserTokenStream): Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.GetType <> kLeftParenthesisToken then Exit(False);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := (Stream.Peek.GetType = kIdentToken) and ConsumeSupportsDeclaration(Stream) and Guard.Release;
  Guard.Leave;
  if Result then Stream.ConsumeWhitespace;
end;

end.
