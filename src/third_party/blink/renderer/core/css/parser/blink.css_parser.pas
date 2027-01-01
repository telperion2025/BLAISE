{ blink.css_parser - reads a style sheet, one rule, or the declarations of an
  element. After Chromium 150's
  third_party/blink/renderer/core/css/parser/css_parser.*,
  css/parser/css_parser_impl.* and css/style_scope.cc. Copyright 2014-2025 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - All declarations are read at once, and not when a rule is first needed.
  - Of @page, @position-try, @font-palette-values, @font-feature-values,
    @view-transition and @function only the beginning is read.
  - @charset is only skipped, as it never counted: the kind of characters is
    known before. }
unit blink.css_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.css_tokenizer, blink.css_parser_context, blink.css_property_value_set, blink.css_selector, blink.css_value,
  blink.style_rule;

{ puts the rules of Text into Sheet, which has the context }
procedure ParseStyleSheet(const Text: UnicodeString; Sheet: TStyleSheetContents);
{ that of an element. Context must be in quirks mode if the page is, or if it is no element of HTML }
function ParseInlineStyle(const Text: UnicodeString; Context: TCSSParserContext): TCSSPropertyValueSet;
{ just one. nil if it is wrong, or if there is more. It must be one that may be in every place, or if Parent is given,
  one that may be in a rule. Namespaces may be nil }
function ParseRule(const Text: UnicodeString; Context: TCSSParserContext; Namespaces: TCSSNamespaces = nil;
  NestingType: TCSSNestingType = TCSSNestingType.kNone; Parent: TStyleRule = nil): TStyleRuleBase;
{ what may be between @supports and the brace }
function ParseSupportsCondition(const Text: UnicodeString; Context: TCSSParserContext): Boolean;
{ what is between the parentheses of supports(), a condition or a declaration alone. False if it is neither }
function ConsumeSupportsTest(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out IsSupported: Boolean):
  Boolean;
{ from, to and per cent, up to what is something else. nil if it is wrong }
function ConsumeKeyframeKeyList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TKeyframeOffsets;

{ Is it the same for each element? 1em is not, as it depends on the font. }
function IsComputationallyIndependent(Value: TCSSValue): Boolean;

implementation

uses blink.string_view, blink.atomic_string, blink.string_functions, blink.css_parser_mode, blink.css_value_keywords,
  blink.css_property_names, blink.at_rule_descriptors, blink.css_primitive_value,
  blink.css_image_values, blink.css_unparsed_values, blink.css_syntax_definition, blink.css_property_value,
  blink.container_query, blink.media_query, blink.css_parsing_utils, blink.css_parsing_utils_text,
  blink.css_property_parser, blink.css_variable_parser, blink.css_selector_parser, blink.at_rule_descriptor_parser,
  blink.media_query_parser, blink.css_supports_parser, blink.css_at_rule_id;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;
  A = TCSSAtRuleID;

  { what a block with declarations belongs to }
  TBlockKind = (kStyle, kScope, kKeyframe, kFontFace, kProperty, kCounterStyle);

const
  kConditionalRules = [A.kMedia, A.kSupports, A.kContainer];
  { in a style rule }
  kNestedGroupRules = kConditionalRules + [A.kLayer, A.kScope, A.kStartingStyle, A.kViewTransition];
  kRegularRules = kNestedGroupRules + [A.kFontFace, A.kFontPaletteValues, A.kKeyframes, A.kPage, A.kPositionTry,
    A.kProperty, A.kCounterStyle, A.kWebkitKeyframes, A.kFontFeatureValues, A.kFunction];
  { not in any other rule }
  kTopLevelRules = kRegularRules + [A.kCharset, A.kImport, A.kNamespace];

type
  TCSSParserImpl = class(TCSSSupportsParser)
  private
    { all three may be nil }
    FSheet: TStyleSheetContents;
    FNamespaces: TCSSNamespaces;
    { of the rule that is being read }
    FProperties: TCSSPropertyValues;
    FInNestedStyleRule: Boolean;
    { from First on, which are taken away }
    function TakeProperties(Mode: TCSSParserMode; First: SizeInt = 0): TCSSPropertyValueSet;
    procedure Append(var Rules: TStyleRules; Rule: TStyleRuleBase);
    function SelectorOptions(NestingType: TCSSNestingType; Parent: TStyleRule): TSelectorParserOptions;

    procedure ConsumeErroneousAtRule(var Stream: TCSSParserTokenStream);
    function ConsumeEndWithoutBlock(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeEndWithBlock(var Stream: TCSSParserTokenStream): Boolean;

    { into Rules, or into the sheet if IsTopLevel }
    procedure ConsumeRuleList(var Stream: TCSSParserTokenStream; IsTopLevel: Boolean; NestingType: TCSSNestingType;
      Parent: TStyleRule; var Rules: TStyleRules);
    function ConsumeAtRule(ID: TCSSAtRuleID; var Stream: TCSSParserTokenStream; Allowed: TCSSAtRuleIDs; NestingType:
      TCSSNestingType; Parent: TStyleRule): TStyleRuleBase;
    { with rules in braces }
    function ConsumeGroup(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleRules;

    function ConsumeMediaRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleRuleBase;
    function ConsumeSupportsRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleRuleBase;
    function ConsumeContainerRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
      TStyleRule): TStyleRuleBase;
    function ConsumeLayerRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleRuleBase;
    function ConsumeStyleScope(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleScope;
    function ConsumeScopeRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule):
      TStyleRuleBase;
    function ConsumeImportRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
    function ConsumeNamespaceRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
    { of font-face, counter-style and property }
    function ConsumeDescriptorBlock(var Stream: TCSSParserTokenStream; Kind: TBlockKind; Mode: TCSSParserMode):
      TCSSPropertyValueSet;
    function ConsumeCounterStyleRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
    function ConsumePropertyRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
    function ConsumeKeyframesRule(var Stream: TCSSParserTokenStream; IsVendorPrefixed: Boolean): TStyleRuleBase;
    function ConsumeKeyframe(var Stream: TCSSParserTokenStream): TStyleRuleBase;
    function ConsumeFunctionPrelude(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeOtherRule(var Stream: TCSSParserTokenStream; Kind: TOtherRuleKind; IsValid: Boolean):
      TStyleRuleBase;

    function ConsumeStyleRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule;
      Nested: Boolean; out InvalidRuleError: Boolean): TStyleRule;
    { a style rule if ID is kInvalid }
    function ConsumeNestedRule(ID: TCSSAtRuleID; IsAtRule: Boolean; Kind: TBlockKind; var Stream:
      TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule; out InvalidRuleError: Boolean):
      TStyleRuleBase;
    { the declarations go to FProperties. Those from StartIndex on become a rule of their own before each rule, and at
      the end; -1 for none }
    procedure ConsumeBlockContents(var Stream: TCSSParserTokenStream; Kind: TBlockKind; NestingType: TCSSNestingType;
      Parent: TStyleRule; StartIndex: SizeInt; var Rules: TStyleRules);
    procedure EmitDeclarationsRuleIfNeeded(NestingType: TCSSNestingType; Parent: TStyleRule; StartIndex: SizeInt;
      var Rules: TStyleRules);
    { True if it added anything }
    function ConsumeDeclaration(var Stream: TCSSParserTokenStream; Kind: TBlockKind): Boolean;
    function ConsumeVariableValue(var Stream: TCSSParserTokenStream; const Name: TAtomicString; InKeyframe: Boolean):
      Boolean;
  protected
    function ConsumeSupportsDeclaration(var Stream: TCSSParserTokenStream): Boolean; override;
  public
    constructor Create(Context: TCSSParserContext; Namespaces: TCSSNamespaces; Sheet: TStyleSheetContents = nil);
  end;

{ --- parts of rules --- }

{ "address", url(address) or url("address" ...). False if there is none }
function ConsumeStringOrURI(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Address: UnicodeString;
  out Modifiers: TCSSUrlRequestModifiers): Boolean;
var Token: TCSSParserToken;
begin
  Modifiers.Clear;
  if Stream.Peek.GetType = kStringToken then
  begin
    Address := Stream.ConsumeIncludingWhitespace.Value.ToString;
    Exit(True);
  end;
  Result := (Stream.Peek.GetType in [kUrlToken, kFunctionToken]) and
    ConsumeUrlAsToken(Stream, Context, Token, Modifiers);
  if Result then Address := Token.Value.ToString;
end;

{ such as a.b; nil if there is none }
function ConsumeCascadeLayerName(var Stream: TCSSParserTokenStream): TLayerName;
var State: TCSSParserTokenStream.TState;
begin
  Result := nil;
  while Stream.Peek.GetType = kIdentToken do
  begin
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := TAtomicString.Create(Stream.Consume.Value);
    if not AtDelimiter(Stream.Peek^, '.') then Break;
    State := Stream.Save;
    Stream.Consume;
    if Stream.Peek.GetType <> kIdentToken then
    begin
      Stream.Restore(State);
      Break;
    end;
  end;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

{ A layer without a name has one part, which is the empty name. }
function UnnamedLayer: TLayerName;
begin
  Result := nil;
  SetLength(Result, 1);
end;

{ of @counter-style. Empty if it may not be }
function ConsumeCounterStyleNameInPrelude(var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TAtomicString;
var Name: TCSSCustomIdentValue;
begin
  Result := TAtomicString.Create('');
  { these are not for the page to change }
  if (Context.Mode <> kUASheetMode) and IdentMatches(Stream.Peek.Id, [Kw.kDecimal, Kw.kDisc, Kw.kCircle, Kw.kSquare,
    Kw.kDisclosureOpen, Kw.kDisclosureClosed]) then Exit;
  Name := ConsumeCounterStyleName(Stream, Context);
  if Name <> nil then Result := Name.Value;
end;

{ "from", "to", percentages, or places on the way of a scrolled element such as "entry 20%". nil if one of them is
  wrong. }
function ConsumeKeyframeKeyList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TKeyframeOffsets;
var Key: TKeyframeOffset; Token: PCSSParserToken; Range: TCSSIdentifierValue; Percent: TCSSPrimitiveValue;
begin
  Result := nil;
  while True do
  begin
    Stream.ConsumeWhitespace;
    Token := Stream.Peek;
    Key.RangeName := Kw.kInvalid;
    Key.Offset := 0;
    if Token.GetType = kPercentageToken then
    begin
      if not ((Token.NumericValue >= 0) and (Token.NumericValue <= 100)) then Exit(nil);
      Key.Offset := Token.NumericValue / 100;
      Stream.ConsumeIncludingWhitespace;
    end
    else if ConsumeIfIdent(Stream, 'to') then Key.Offset := 1
    else if not ConsumeIfIdent(Stream, 'from') then
    begin
      Range := ConsumeIdent(Stream, [Kw.kContain, Kw.kCover, Kw.kEntry, Kw.kEntryCrossing, Kw.kExit,
        Kw.kExitCrossing, Kw.kScroll]);
      if Range = nil then Exit(nil);
      Percent := ConsumePercent(Stream, Context, TCSSValueRange.kAll);
      if not (Percent is TCSSNumericLiteralValue) then Exit(nil);
      Key.RangeName := Range.ValueID;
      Key.Offset := TCSSNumericLiteralValue(Percent).DoubleValue / 100;
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Key;
    if Stream.Peek.GetType <> kCommaToken then Exit;
    Stream.Consume;
  end;
end;

{ :where(:scope), which counts for nothing }
function WhereScopeSelector: TCSSSelectorList;
var Inner, Where: TCSSSelectors;
begin
  SetLength(Inner, 1);
  Inner[0] := TCSSSelector.CreatePseudo(TAtomicString.Create('scope'), False);
  Inner[0].IsLastInComplexSelector := True;
  SetLength(Where, 1);
  Where[0].SetWhere(TCSSSelectorList.Create(Inner));
  Where[0].IsScopeContaining := True;
  Where[0].IsLastInComplexSelector := True;
  Result := TCSSSelectorList.Create(Where);
end;

{ does it stay the same, whatever the font, the window and other properties are? }
function IsComputationallyIndependent(Value: TCSSValue): Boolean;
var I: SizeInt;
begin
  if Value is TCSSUnparsedDeclarationValue then
    Exit(not TCSSUnparsedDeclarationValue(Value).Data.NeedsVariableResolution);
  if Value is TCSSPrimitiveValue then Exit(TCSSPrimitiveValue(Value).IsComputationallyIndependent);
  if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      if not IsComputationallyIndependent(TCSSValueList(Value)[I]) then Exit(False);
  Result := True;
end;

{ @charset must be the first, then come @import and then @namespace. Only the statement form of @layer may be among
  them. }
procedure UpdateAllowedRules(Rule: TStyleRuleBase; var Allowed: TCSSAtRuleIDs; var SeenImportOrNamespace: Boolean);
begin
  Exclude(Allowed, A.kCharset);
  if (Rule is TStyleRuleLayerStatement) and not SeenImportOrNamespace then Exit;
  if Rule is TStyleRuleImport then SeenImportOrNamespace := True
  else
  begin
    Exclude(Allowed, A.kImport);
    if Rule is TStyleRuleNamespace then SeenImportOrNamespace := True else Exclude(Allowed, A.kNamespace);
  end;
end;

{ --- TCSSParserImpl --- }

constructor TCSSParserImpl.Create(Context: TCSSParserContext; Namespaces: TCSSNamespaces; Sheet:
  TStyleSheetContents);
begin
  inherited Create(Context);
  FNamespaces := Namespaces;
  FSheet := Sheet;
end;

{ What was read into FProperties from First on, as the declarations of a rule. }
function TCSSParserImpl.TakeProperties(Mode: TCSSParserMode; First: SizeInt): TCSSPropertyValueSet;
begin
  Result := TCSSPropertyValueSet.Create(FProperties, Mode, First);
  FProperties.Shrink(First);
end;

procedure TCSSParserImpl.Append(var Rules: TStyleRules; Rule: TStyleRuleBase);
begin
  SetLength(Rules, Length(Rules) + 1);
  Rules[High(Rules)] := Rule;
end;

{ What the reader of the selectors must know about the rule around them. }
function TCSSParserImpl.SelectorOptions(NestingType: TCSSNestingType; Parent: TStyleRule): TSelectorParserOptions;
begin
  Result.Context := Context;
  Result.Namespaces := FNamespaces;
  Result.NestingType := NestingType;
  Result.ParentRule := Parent;
end;

{ goes on after the block or the semicolon }
procedure TCSSParserImpl.ConsumeErroneousAtRule(var Stream: TCSSParserTokenStream);
var Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Stream.SkipUntilPeekedTypeIs([kLeftBraceToken, kSemicolonToken]);
  if Stream.AtEnd then Exit;
  if Stream.Peek.GetType = kLeftBraceToken then
  begin
    Guard.Enter(Stream);
    Guard.Leave;
  end
  else
    Stream.Consume;
end;

{ For rules that end with a semicolon. With anything else the rule is dropped. }
function TCSSParserImpl.ConsumeEndWithoutBlock(var Stream: TCSSParserTokenStream): Boolean;
begin
  Stream.ConsumeWhitespace;
  if Stream.AtEnd then Exit(True);
  Result := Stream.Peek.GetType = kSemicolonToken;
  if Result then Stream.Consume else ConsumeErroneousAtRule(Stream);
end;

{ For rules that go on with a brace, which is not taken yet. }
function TCSSParserImpl.ConsumeEndWithBlock(var Stream: TCSSParserTokenStream): Boolean;
begin
  Stream.ConsumeWhitespace;
  if Stream.AtEnd then Exit(False);
  Result := Stream.Peek.GetType = kLeftBraceToken;
  if not Result then ConsumeErroneousAtRule(Stream);
end;

{ --- lists of rules --- }

{ All rules of a sheet, or of a group such as @media that is not within a style rule. Each routine for a rule goes to
  its end even if the rule is wrong, and gives nil then: so one mistake costs one rule. }
procedure TCSSParserImpl.ConsumeRuleList(var Stream: TCSSParserTokenStream; IsTopLevel: Boolean; NestingType:
  TCSSNestingType; Parent: TStyleRule; var Rules: TStyleRules);
var
  Allowed: TCSSAtRuleIDs;
  SeenImportOrNamespace, Unused: Boolean;
  Rule: TStyleRuleBase;
begin
  if IsTopLevel then Allowed := kTopLevelRules else Allowed := kRegularRules;
  SeenImportOrNamespace := False;
  while not Stream.AtEnd do
  begin
    case Stream.Peek.GetType of
      kWhitespaceToken:
      begin
        Stream.Consume;
        Continue;
      end;
      kAtKeywordToken:
        Rule := ConsumeAtRule(CssAtRuleID(Stream.ConsumeIncludingWhitespace.Value), Stream, Allowed, NestingType,
          Parent);
    else
      { <!-- and --> are left from when browsers did not know the style element }
      if IsTopLevel and (Stream.Peek.GetType in [kCDOToken, kCDCToken]) then
      begin
        Stream.Consume;
        Continue;
      end;
      Rule := ConsumeStyleRule(Stream, NestingType, Parent, False, Unused);
    end;
    if Rule = nil then Continue;
    UpdateAllowedRules(Rule, Allowed, SeenImportOrNamespace);
    if IsTopLevel then FSheet.ParserAppendRule(Rule) else Append(Rules, Rule);
  end;
end;

{ The @ and the name are gone already. }
function TCSSParserImpl.ConsumeAtRule(ID: TCSSAtRuleID; var Stream: TCSSParserTokenStream; Allowed: TCSSAtRuleIDs;
  NestingType: TCSSNestingType; Parent: TStyleRule): TStyleRuleBase;
var Name: UnicodeString; IsIdent: Boolean; Families: TCSSValue;
begin
  Result := nil;
  { @charset is never right here, as it is no rule }
  if not (ID in Allowed) or (ID = A.kCharset) then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit;
  end;
  Stream.EnsureLookAhead;
  IsIdent := Stream.Peek.GetType = kIdentToken;
  case ID of
    A.kMedia: Result := ConsumeMediaRule(Stream, NestingType, Parent);
    A.kSupports: Result := ConsumeSupportsRule(Stream, NestingType, Parent);
    A.kContainer: Result := ConsumeContainerRule(Stream, NestingType, Parent);
    A.kLayer: Result := ConsumeLayerRule(Stream, NestingType, Parent);
    A.kScope: Result := ConsumeScopeRule(Stream, NestingType, Parent);
    A.kStartingStyle:
      if ConsumeEndWithBlock(Stream) then
        Result := TStyleRuleStartingStyle.Create(ConsumeGroup(Stream, NestingType, Parent));
    A.kFontFace:
      if ConsumeEndWithBlock(Stream) then
      begin
        if FSheet <> nil then FSheet.HasFontFaceRule := True;
        Result := TStyleRuleFontFace.Create(ConsumeDescriptorBlock(Stream, TBlockKind.kFontFace,
          kCSSFontFaceRuleMode));
      end;
    A.kKeyframes, A.kWebkitKeyframes: Result := ConsumeKeyframesRule(Stream, ID = A.kWebkitKeyframes);
    A.kCounterStyle: Result := ConsumeCounterStyleRule(Stream);
    A.kProperty: Result := ConsumePropertyRule(Stream);
    A.kImport: Result := ConsumeImportRule(Stream);
    A.kNamespace: Result := ConsumeNamespaceRule(Stream);
    A.kViewTransition: Result := ConsumeOtherRule(Stream, TOtherRuleKind.kViewTransition, True);
    A.kFunction: Result := ConsumeOtherRule(Stream, TOtherRuleKind.kFunction, ConsumeFunctionPrelude(Stream));
    A.kFontFeatureValues:
    begin
      Families := ConsumeFontFamily(Stream, Context);
      Result := ConsumeOtherRule(Stream, TOtherRuleKind.kFontFeatureValues, Families <> nil);
    end;
    A.kFontPaletteValues:
    begin
      IsIdent := IsDashedIdent(Stream.Peek^);
      if IsIdent then Stream.ConsumeIncludingWhitespace;
      Result := ConsumeOtherRule(Stream, TOtherRuleKind.kFontPaletteValues, IsIdent);
    end;
    A.kPositionTry:
    begin
      Name := '';
      if IsIdent then Name := Stream.ConsumeIncludingWhitespace.Value.ToString;
      IsIdent := StartsWith(Name, '--') or (Context.Mode = kUASheetMode) and StartsWith(Name, '-internal-');
      Result := ConsumeOtherRule(Stream, TOtherRuleKind.kPositionTry, IsIdent);
    end;
    A.kPage:
    begin
      { a name, and at most one of :first, :left and :right }
      if IsIdent then Stream.Consume;
      IsIdent := True;
      if Stream.Peek.GetType = kColonToken then
      begin
        Stream.Consume;
        IsIdent := False;
        for Name in ['first', 'left', 'right'] do
          if not IsIdent and AtIdent(Stream.Peek^, Name) then
          begin
            Stream.Consume;
            IsIdent := True;
          end;
      end;
      Stream.ConsumeWhitespace;
      Result := ConsumeOtherRule(Stream, TOtherRuleKind.kPage, IsIdent);
    end;
  end;
end;

{ --- groups --- }

{ Within a style rule there may also be declarations between the rules. }
function TCSSParserImpl.ConsumeGroup(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRules;
var Guard: TCSSParserTokenStream.TBlockGuard;
begin
  Result := nil;
  Guard.Enter(Stream);
  if NestingType = TCSSNestingType.kNesting then
    ConsumeBlockContents(Stream, TBlockKind.kStyle, NestingType, Parent, 0, Result)
  else
    ConsumeRuleList(Stream, False, NestingType, Parent, Result);
end;

{ The reader of the queries is told to end at the brace or semicolon, so that a mistake in them goes no further. }
function TCSSParserImpl.ConsumeMediaRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRuleBase;
var ToBrace, ToSemicolon: TCSSParserTokenStream.TBoundary; Queries: TMediaQuerySet;
begin
  ToBrace.Enter(Stream, kLeftBraceToken);
  ToSemicolon.Enter(Stream, kSemicolonToken);
  Queries := TMediaQueryParser.ParseMediaQuerySet(Stream);
  ToSemicolon.Leave;
  ToBrace.Leave;
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  if FSheet <> nil then FSheet.HasMediaQueries := True;
  Result := TStyleRuleMedia.Create(Queries, ConsumeGroup(Stream, NestingType, Parent));
end;

{ The condition is worked out here, once: what the browser can do does not change. The rules in it are kept even if it
  is false, since scripts can see them. }
function TCSSParserImpl.ConsumeSupportsRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRuleBase;
var Start, Finish: LongInt; Supported: TSupportsResult; Text: UnicodeString;
begin
  Start := Stream.LookAheadOffset;
  Supported := ConsumeSupportsCondition(Stream);
  if Supported = TSupportsResult.kParseFailure then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  Stream.EnsureLookAhead;
  Finish := Stream.LookAheadOffset;
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  Text := SimplifyWhiteSpace(Stream.StringRangeAt(Start, Finish - Start).ToString);
  Result := TStyleRuleSupports.Create(Text, Supported = TSupportsResult.kSupported,
    ConsumeGroup(Stream, NestingType, Parent));
end;

{ A wrong condition makes the whole rule wrong, which is different from @media. }
function TCSSParserImpl.ConsumeContainerRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRuleBase;
var Queries: TContainerQueries;
begin
  Queries := ParseContainerQuerySet(Stream, Context);
  if Queries = nil then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  Result := TStyleRuleContainer.Create(Queries, ConsumeGroup(Stream, NestingType, Parent));
end;

{ @layer a, b; only says the order. With braces it has rules, and then it may be without a name. }
function TCSSParserImpl.ConsumeLayerRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRuleBase;
var Names: TLayerNames; Name: TLayerName; IsStatement: Boolean;
begin
  Result := nil;
  Names := nil;
  while not Stream.AtEnd and not (Stream.Peek.GetType in [kLeftBraceToken, kSemicolonToken]) do
  begin
    Name := nil;
    if (Names = nil) or ConsumeCommaIncludingWhitespace(Stream) then Name := ConsumeCascadeLayerName(Stream);
    if Name = nil then
    begin
      ConsumeErroneousAtRule(Stream);
      Exit;
    end;
    SetLength(Names, Length(Names) + 1);
    Names[High(Names)] := Name;
  end;
  IsStatement := Stream.AtEnd or (Stream.Peek.GetType = kSemicolonToken);
  if IsStatement and ((Names = nil) or (NestingType = TCSSNestingType.kNesting)) or
    not IsStatement and (Length(Names) > 1) then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit;
  end;
  if IsStatement then
  begin
    if ConsumeEndWithoutBlock(Stream) then Result := TStyleRuleLayerStatement.Create(Names);
    Exit;
  end;
  if not ConsumeEndWithBlock(Stream) then Exit;
  if Names = nil then Name := UnnamedLayer else Name := Names[0];
  Result := TStyleRuleLayerBlock.Create(Name, ConsumeGroup(Stream, NestingType, Parent));
end;

{  }
function TCSSParserImpl.ConsumeStyleScope(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleScope;

  function EnclosedBoundary(Nesting: TCSSNestingType; Around: TStyleRule): TCSSSelectorList;
  var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Selectors: TCSSSelectors;
  begin
    if Stream.Peek.GetType <> kLeftParenthesisToken then Exit(nil);
    Guard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Selectors := ParseScopeBoundary(Stream, SelectorOptions(Nesting, Around));
    if (Selectors = nil) or not Guard.Release then Exit(nil);
    Guard.Leave;
    Stream.ConsumeWhitespace;
    Result := TCSSSelectorList.Create(Selectors);
  end;

var FromRule: TStyleRule; FromList, ToList: TCSSSelectorList; State: TCSSParserTokenStream.TState;
  None: TCSSPropertyValues;
begin
  FromRule := nil;
  FromList := EnclosedBoundary(NestingType, Parent);
  if FromList <> nil then
  begin
    None.Clear;
    { A rule with no declarations, so that a nested & in the scope has something it can stand for. }
    FromRule := TStyleRule.Create(FromList, TCSSPropertyValueSet.Create(None, kHTMLStandardMode));
  end;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  ToList := nil;
  if ConsumeIfIdent(Stream, 'to') then
  begin
    ToList := EnclosedBoundary(TCSSNestingType.kScope, nil);
    if ToList = nil then
    begin
      Stream.EnsureLookAhead;
      Stream.Restore(State);
    end;
  end;
  if (FromRule = nil) and (ToList = nil) then Exit(nil);
  Result := TStyleScope.Create(FromRule, ToList);
end;

function TCSSParserImpl.ConsumeScopeRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule): TStyleRuleBase;
var Scope: TStyleScope; Guard: TCSSParserTokenStream.TBlockGuard; Rules: TStyleRules;
begin
  Scope := ConsumeStyleScope(Stream, NestingType, Parent);
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  if Scope = nil then Scope := TStyleScope.Create(nil, nil);
  Guard.Enter(Stream);
  Rules := nil;
  { & is here :scope, and not the rule that Scope begins with }
  ConsumeBlockContents(Stream, TBlockKind.kScope, TCSSNestingType.kScope, nil, 0, Rules);
  Result := TStyleRuleScope.Create(Scope, Rules);
end;

{ --- other rules --- }

{ @import address layer(a) supports(b) media; }
function TCSSParserImpl.ConsumeImportRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
var
  Address, SupportsText: UnicodeString;
  Modifiers: TCSSUrlRequestModifiers;
  Layer: TLayerName;
  LayerGuard: TCSSParserTokenStream.TRestoringBlockGuard;
  SupportsGuard: TCSSParserTokenStream.TBlockGuard;
  State: TCSSParserTokenStream.TState;
  Start: LongInt;
  HasSupports: Boolean;
  Supported: TSupportsResult;
  Queries: TMediaQuerySet;
  Import: TStyleRuleImport;
begin
  Result := nil;
  if not ConsumeStringOrURI(Stream, Context, Address, Modifiers) then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit;
  end;
  Layer := nil;
  if (Stream.Peek.GetType = kIdentToken) and (Stream.Peek.Id = Kw.kLayer) then
  begin
    Stream.ConsumeIncludingWhitespace;
    Layer := UnnamedLayer;
  end
  else if (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kLayer) then
  begin
    LayerGuard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Layer := ConsumeCascadeLayerName(Stream);
    if (Layer <> nil) and Stream.AtEnd then LayerGuard.Release else Layer := nil;
    LayerGuard.Leave;
  end;
  Stream.ConsumeWhitespace;
  HasSupports := (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kSupports);
  Supported := TSupportsResult.kSupported;
  if HasSupports then
  begin
    SupportsGuard.Enter(Stream);
    Stream.ConsumeWhitespace;
    Stream.EnsureLookAhead;
    Start := Stream.Offset;
    State := Stream.Save;
    { Here a declaration needs no parentheses of its own. }
    if not ((Stream.Peek.GetType = kIdentToken) and ConsumeSupportsDeclaration(Stream)) then
    begin
      Stream.EnsureLookAhead;
      Stream.Restore(State);
      Supported := ConsumeSupportsCondition(Stream);
    end;
    SupportsText := Stream.StringRangeAt(Start, Stream.Offset - Start).ToString;
    SupportsGuard.Leave;
    if Supported = TSupportsResult.kParseFailure then
    begin
      ConsumeErroneousAtRule(Stream);
      Exit;
    end;
  end;
  Stream.ConsumeWhitespace;
  Start := Stream.Offset;
  Stream.SkipUntilPeekedTypeIs([kLeftBraceToken, kSemicolonToken]);
  Queries := TMediaQueryParser.ParseMediaQuerySet(Stream.StringRangeAt(Start, Stream.LookAheadOffset -
    Start).ToString);
  if not ConsumeEndWithoutBlock(Stream) then Exit;
  Import := TStyleRuleImport.Create(Address, Modifiers, Layer, Queries);
  if HasSupports then Import.SetSupports(SupportsText, Supported = TSupportsResult.kSupported);
  Result := Import;
end;

{ @namespace prefix address; where the prefix may be missing. }
function TCSSParserImpl.ConsumeNamespaceRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
var Prefix: TAtomicString; URI: UnicodeString; Modifiers: TCSSUrlRequestModifiers;
begin
  Prefix := TAtomicString.Create('');
  if Stream.Peek.GetType = kIdentToken then
    Prefix := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value);
  if not ConsumeStringOrURI(Stream, Context, URI, Modifiers) or (Modifiers.CssText <> '') then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  if not ConsumeEndWithoutBlock(Stream) then Exit(nil);
  Result := TStyleRuleNamespace.Create(Prefix, TAtomicString.Create(URI));
end;

{ A block that has only declarations, in which other names are known than in a style rule. }
function TCSSParserImpl.ConsumeDescriptorBlock(var Stream: TCSSParserTokenStream; Kind: TBlockKind; Mode:
  TCSSParserMode): TCSSPropertyValueSet;
var Guard: TCSSParserTokenStream.TBlockGuard; None: TStyleRules;
begin
  Guard.Enter(Stream);
  None := nil;
  ConsumeBlockContents(Stream, Kind, TCSSNestingType.kNone, nil, -1, None);
  Result := TakeProperties(Mode);
end;

{ @counter-style name }
function TCSSParserImpl.ConsumeCounterStyleRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
var Name: TAtomicString;
begin
  Name := ConsumeCounterStyleNameInPrelude(Stream, Context);
  if Name.IsEmpty then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  Result := TStyleRuleCounterStyle.Create(Name, ConsumeDescriptorBlock(Stream, TBlockKind.kCounterStyle,
    kCSSCounterStyleRuleMode));
end;

{ @property --name. Without a syntax and an answer for inherits it is wrong, and without a first value too, unless the
  syntax is "*". }
function TCSSParserImpl.ConsumePropertyRule(var Stream: TCSSParserTokenStream): TStyleRuleBase;
var
  Name: TAtomicString;
  Properties: TCSSPropertyValueSet;
  Syntax: TCSSSyntaxDefinition;
  Value, Initial: TCSSValue;
  Inherits_: Boolean;
begin
  if not IsValidVariableName(Stream.Peek^) then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  Name := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value);
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  Properties := ConsumeDescriptorBlock(Stream, TBlockKind.kProperty, kCSSPropertyRuleMode);
  Result := nil;
  Value := Properties.GetPropertyCSSValue(P.kSyntax);
  if (Value = nil) or not TCSSSyntaxDefinition.ParseText(TCSSStringValue(Value).Value, Syntax) then Exit;
  Value := Properties.GetPropertyCSSValue(P.kInherits);
  if Value = nil then Exit;
  Inherits_ := TCSSIdentifierValue(Value).ValueID = Kw.kTrue;
  Value := Properties.GetPropertyCSSValue(P.kInitialValue);
  Initial := nil;
  if Value <> nil then
  begin
    Initial := Syntax.Parse(TCSSUnparsedDeclarationValue(Value).Data.Text, Context);
    { The first value is the same everywhere, so it cannot depend on a font as 1em does. }
    if (Initial = nil) or not IsComputationallyIndependent(Initial) then Exit;
  end
  else if not Syntax.IsUniversal then Exit;
  Result := TStyleRuleProperty.Create(Name, Properties, Syntax, Inherits_, Initial);
end;

{ A name may be in quotes, and then it may even be one of the words that are reserved. }
function TCSSParserImpl.ConsumeKeyframesRule(var Stream: TCSSParserTokenStream; IsVendorPrefixed: Boolean):
  TStyleRuleBase;
var
  Name: TAtomicString;
  IsValid: Boolean;
  Guard: TCSSParserTokenStream.TBlockGuard;
  Rules: TStyleRules;
  Rule: TStyleRuleBase;
begin
  case Stream.Peek.GetType of
    kIdentToken: IsValid := IsCustomIdent(Stream.Peek.Id, [Kw.kNone]);
    kStringToken: IsValid := Stream.Peek.Value.Length > 0;
  else
    IsValid := False;
  end;
  if not IsValid then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  Name := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value);
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  Guard.Enter(Stream);
  Rules := nil;
  while not Stream.AtEnd do
    case Stream.Peek.GetType of
      kWhitespaceToken: Stream.Consume;
      kAtKeywordToken: ConsumeErroneousAtRule(Stream);
    else
      Rule := ConsumeKeyframe(Stream);
      if Rule <> nil then Append(Rules, Rule);
    end;
  Result := TStyleRuleKeyframes.Create(Name, IsVendorPrefixed, Rules);
end;

{ One block of @keyframes. A wrong one is skipped together with its block. }
function TCSSParserImpl.ConsumeKeyframe(var Stream: TCSSParserTokenStream): TStyleRuleBase;
var Keys: TKeyframeOffsets; Guard: TCSSParserTokenStream.TBlockGuard; None: TStyleRules;
begin
  Result := nil;
  Keys := ConsumeKeyframeKeyList(Stream, Context);
  Stream.ConsumeWhitespace;
  if Stream.Peek.GetType <> kLeftBraceToken then
  begin
    Keys := nil;
    Stream.SkipUntilPeekedTypeIs([kLeftBraceToken]);
  end;
  if Stream.AtEnd then Exit;
  Guard.Enter(Stream);
  if Keys = nil then Exit;
  None := nil;
  ConsumeBlockContents(Stream, TBlockKind.kKeyframe, TCSSNestingType.kNone, nil, -1, None);
  Result := TStyleRuleKeyframe.Create(Keys, TakeProperties(kCSSKeyframeRuleMode));
end;

{ What comes before the brace of @function. It is only checked, since this port does not run these functions. }
function TCSSParserImpl.ConsumeFunctionPrelude(var Stream: TCSSParserTokenStream): Boolean;

  { A type in type(), or a single one without it. }
  function FunctionType(out Syntax: TCSSSyntaxDefinition): Boolean;
  var Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  begin
    if (Stream.Peek.GetType = kFunctionToken) and (Stream.Peek.FunctionId = Kw.kType) then
    begin
      Guard.Enter(Stream);
      Stream.ConsumeWhitespace;
      Result := TCSSSyntaxDefinition.Consume(Stream, Syntax) and Guard.Release;
      Guard.Leave;
      Stream.ConsumeWhitespace;
      if Result then Exit;
    end;
    Result := TCSSSyntaxDefinition.ConsumeComponent(Stream, Syntax);
  end;

  { Each has a name that begins with --, perhaps a type, and perhaps a value to use if none is given. }
  function Parameters: Boolean;
  var
    Guard: TCSSParserTokenStream.TBlockGuard;
    Syntax: TCSSSyntaxDefinition;
    HasType, Unused: Boolean;
    Data: TCSSVariableData;
  begin
    Guard.Enter(Stream);
    Stream.ConsumeWhitespace;
    if Stream.AtEnd then Exit(Stream.Peek.GetType = kRightParenthesisToken);
    repeat
      Result := False;
      Stream.ConsumeWhitespace;
      if not IsValidVariableName(Stream.Peek^) then Exit;
      Stream.ConsumeIncludingWhitespace;
      HasType := FunctionType(Syntax);
      if Stream.Peek.GetType = kColonToken then
      begin
        Stream.ConsumeIncludingWhitespace;
        Data := ConsumeUnparsedDeclaration(Stream, Context, [TUnparsedOption.kCommaEnds], Unused);
        if HasType and (Data <> nil) and not Data.NeedsVariableResolution and
          (Syntax.Parse(Data.Text, Context) = nil) then Exit;
      end;
      Result := Stream.Peek.GetType = kRightParenthesisToken;
    until not ConsumeCommaIncludingWhitespace(Stream);
  end;

var Syntax: TCSSSyntaxDefinition;
begin
  if (Stream.Peek.GetType <> kFunctionToken) or not Parameters then Exit(False);
  Stream.ConsumeWhitespace;
  if not ConsumeIfIdent(Stream, 'returns') then Exit(True);
  Result := FunctionType(Syntax);
end;

{  }
function TCSSParserImpl.ConsumeOtherRule(var Stream: TCSSParserTokenStream; Kind: TOtherRuleKind; IsValid: Boolean):
  TStyleRuleBase;
var Guard: TCSSParserTokenStream.TBlockGuard;
begin
  if not IsValid then
  begin
    ConsumeErroneousAtRule(Stream);
    Exit(nil);
  end;
  if not ConsumeEndWithBlock(Stream) then Exit(nil);
  { The block is skipped, as Guard goes to its end. }
  Guard.Enter(Stream);
  Result := TStyleRuleOther.Create(Kind);
end;

{ --- style rules --- }

{ A rule with selectors. Nested says that it is in another block, where it may also turn out to be a declaration. }
function TCSSParserImpl.ConsumeStyleRule(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType; Parent:
  TStyleRule; Nested: Boolean; out InvalidRuleError: Boolean): TStyleRule;
var
  IsAmbiguous: Boolean;
  Options: TSelectorParserOptions;
  Selectors: TCSSSelectors;
  Guard: TCSSParserTokenStream.TBlockGuard;
  Rules: TStyleRules;
begin
  Result := nil;
  InvalidRuleError := False;
  { --x:hover with a block after it is a property that the page made, and no selector }
  IsAmbiguous := StartsCustomPropertyDeclaration(Stream);
  Options := SelectorOptions(NestingType, Parent);
  Options.SemicolonAbortsNestedSelector := Nested;
  Selectors := ConsumeSelector(Stream, Options, nil);
  if Selectors = nil then
  begin
    Stream.EnsureLookAhead;
    if Nested then Stream.SkipUntilPeekedTypeIs([kLeftBraceToken, kSemicolonToken])
    else
      Stream.SkipUntilPeekedTypeIs([kLeftBraceToken]);
  end;
  if Stream.Peek.GetType <> kLeftBraceToken then Exit;
  if IsAmbiguous and Nested then Exit;
  { From here on it is a rule. If it is wrong, Guard skips its block. }
  Guard.Enter(Stream);
  if IsAmbiguous then Exit;
  if Selectors = nil then
  begin
    InvalidRuleError := True;
    Exit;
  end;
  Result := TStyleRule.Create(TCSSSelectorList.Create(Selectors));
  Rules := nil;
  ConsumeBlockContents(Stream, TBlockKind.kStyle, TCSSNestingType.kNesting, Result, -1, Rules);
  Result.ChildRules := Rules;
  Result.Properties := TakeProperties(Context.Mode);
end;

{ The declarations of the rule around it are put aside while this one is read. }
function TCSSParserImpl.ConsumeNestedRule(ID: TCSSAtRuleID; IsAtRule: Boolean; Kind: TBlockKind; var Stream:
  TCSSParserTokenStream; NestingType: TCSSNestingType; Parent: TStyleRule; out InvalidRuleError: Boolean):
  TStyleRuleBase;
var Outer: TCSSPropertyValues; WasInNested: Boolean; Allowed: TCSSAtRuleIDs;
begin
  InvalidRuleError := False;
  Outer := FProperties;
  FProperties := Default(TCSSPropertyValues);
  WasInNested := FInNestedStyleRule;
  if Kind = TBlockKind.kStyle then FInNestedStyleRule := True;
  if IsAtRule then
  begin
    case Kind of
      TBlockKind.kStyle: Allowed := kNestedGroupRules;
      TBlockKind.kScope: if FInNestedStyleRule then Allowed := kNestedGroupRules else Allowed := kRegularRules;
    else
      Allowed := [];
    end;
    Result := ConsumeAtRule(ID, Stream, Allowed, NestingType, Parent);
  end
  else
    Result := ConsumeStyleRule(Stream, NestingType, Parent, True, InvalidRuleError);
  FInNestedStyleRule := WasInNested;
  FProperties := Outer;
end;

{ Declarations that come after a nested rule count as written after it. So they become a rule of their own. }
procedure TCSSParserImpl.EmitDeclarationsRuleIfNeeded(NestingType: TCSSNestingType; Parent: TStyleRule; StartIndex:
  SizeInt; var Rules: TStyleRules);
var Selectors: TCSSSelectorList; Inner: TStyleRule;
begin
  if (StartIndex < 0) or (StartIndex >= FProperties.Count) then Exit;
  if NestingType = TCSSNestingType.kNesting then Selectors := Parent.Selectors else Selectors := WhereScopeSelector;
  Inner := TStyleRule.Create(Selectors, TakeProperties(Context.Mode, StartIndex));
  Append(Rules, TStyleRuleNestedDeclarations.Create(NestingType, Inner));
end;

{ Declarations and rules, in any order. What begins with a name is first tried as a declaration. If that fails, it is
  read again as a rule, since "a:hover" could be either. }
procedure TCSSParserImpl.ConsumeBlockContents(var Stream: TCSSParserTokenStream; Kind: TBlockKind; NestingType:
  TCSSNestingType; Parent: TStyleRule; StartIndex: SizeInt; var Rules: TStyleRules);

  { True if there was one, or if what is there was a wrong one that is skipped }
  function NestedRule(ID: TCSSAtRuleID; IsAtRule: Boolean): Boolean;
  var Child: TStyleRuleBase;
  begin
    Child := ConsumeNestedRule(ID, IsAtRule, Kind, Stream, NestingType, Parent, Result);
    if Child = nil then Exit;
    Result := True;
    if NestingType = TCSSNestingType.kNone then Exit;
    EmitDeclarationsRuleIfNeeded(NestingType, Parent, StartIndex, Rules);
    StartIndex := FProperties.Count;
    Append(Rules, Child);
  end;

  { goes on after the semicolon if there was one }
  function Declaration: Boolean;
  var State: TCSSParserTokenStream.TState; Boundary: TCSSParserTokenStream.TBoundary;
  begin
    State := Stream.Save;
    Boundary.Enter(Stream, kSemicolonToken);
    Result := ConsumeDeclaration(Stream, Kind);
    Boundary.Leave;
    if Result and Stream.AtEnd then Exit;
    if Result or (Stream.Peek.GetType = kSemicolonToken) then
    begin
      Stream.Consume;
      Exit(True);
    end;
    Stream.EnsureLookAhead;
    Stream.Restore(State);
  end;

begin
  while not Stream.AtEnd do
  begin
    case Stream.Peek.GetType of
      kWhitespaceToken, kSemicolonToken:
      begin
        Stream.Consume;
        Continue;
      end;
      kAtKeywordToken:
      begin
        NestedRule(CssAtRuleID(Stream.ConsumeIncludingWhitespace.Value), True);
        Continue;
      end;
      kIdentToken: if Declaration then Continue;
    end;
    if (Stream.Peek.GetType <> kFunctionToken) and (NestingType <> TCSSNestingType.kNone) then
    begin
      if NestedRule(A.kInvalid, False) then Continue;
      Stream.EnsureLookAhead;
    end;
    { neither a declaration nor a rule }
    Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
    if not Stream.AtEnd then Stream.Consume;
  end;
  EmitDeclarationsRuleIfNeeded(NestingType, Parent, StartIndex, Rules);
end;

{ --- declarations --- }

{ name: value. The value ends at the semicolon, for which the caller has set a boundary. }
function TCSSParserImpl.ConsumeDeclaration(var Stream: TCSSParserTokenStream; Kind: TBlockKind): Boolean;
var
  Name: TCSSParserToken;
  Descriptor: TAtRuleDescriptorID;
  ID: TCSSPropertyID;
  Value: TCSSValue;
  Place: TPropertyPlace;
begin
  Name := Stream.ConsumeIncludingWhitespace;
  if Stream.Peek.GetType <> kColonToken then Exit(False);
  Stream.Consume;
  Stream.EnsureLookAhead;
  { These have descriptors, with names of their own. }
  if Kind in [TBlockKind.kFontFace, TBlockKind.kProperty, TBlockKind.kCounterStyle] then
  begin
    Descriptor := Name.ParseAsAtRuleDescriptorID;
    if Descriptor = TAtRuleDescriptorID.kInvalid then Exit(False);
    Stream.ConsumeWhitespace;
    case Kind of
      TBlockKind.kFontFace: Value := ParseFontFaceDescriptor(Descriptor, Stream, Context);
      TBlockKind.kProperty: Value := ParseAtPropertyDescriptor(Descriptor, Stream, Context);
    else
      Value := ParseAtCounterStyleDescriptor(Descriptor, Stream, Context);
    end;
    Result := Value <> nil;
    if Result then FProperties.Add(AtRuleDescriptorIDAsCSSPropertyID(Descriptor), Value);
    Exit;
  end;
  ID := Name.ParseAsUnresolvedCSSPropertyID(Context.Mode);
  Stream.ConsumeWhitespace;
  if ID = P.kInvalid then Exit(False);
  if ID = P.kVariable then
    Exit(ConsumeVariableValue(Stream, TAtomicString.Create(Name.Value), Kind = TBlockKind.kKeyframe));
  if Kind = TBlockKind.kKeyframe then Place := TPropertyPlace.kKeyframe else Place := TPropertyPlace.kStyle;
  Result := ParsePropertyValue(ID, Kind <> TBlockKind.kKeyframe, Stream, Context, FProperties, Place);
end;

{ A custom property. Nothing with !important is allowed in keyframes. }
function TCSSParserImpl.ConsumeVariableValue(var Stream: TCSSParserTokenStream; const Name: TAtomicString;
  InKeyframe: Boolean): Boolean;
var Value: TCSSValue; Data: TCSSVariableData; Options: TUnparsedOptions; IsImportant: Boolean;
begin
  Stream.EnsureLookAhead;
  Value := ConsumeCSSWideKeywordOnly(Stream, not InKeyframe, IsImportant);
  if Value = nil then
  begin
    if InKeyframe then Options := [TUnparsedOption.kAnimationTainted] else Options := [TUnparsedOption.kAllowImportant];
    Data := ConsumeUnparsedDeclaration(Stream, Context, Options, IsImportant);
    if Data = nil then Exit(False);
    Value := TCSSUnparsedDeclarationValue.Create(Data, Context);
  end;
  FProperties.AddCustom(Name, Value, IsImportant);
  Result := True;
end;

{ It is read as usual and then thrown away: only whether it could be read matters. }
function TCSSParserImpl.ConsumeSupportsDeclaration(var Stream: TCSSParserTokenStream): Boolean;
var Before: SizeInt;
begin
  Before := FProperties.Count;
  Result := ConsumeDeclaration(Stream, TBlockKind.kStyle);
  FProperties.Shrink(Before);
end;

{ --- what others call --- }

{ All rules of Text go into Sheet. }
procedure ParseStyleSheet(const Text: UnicodeString; Sheet: TStyleSheetContents);
var Parser: TCSSParserImpl; Stream: TCSSParserTokenStream; None: TStyleRules;
begin
  Stream.Init(Text);
  None := nil;
  Parser := TCSSParserImpl.Create(Sheet.Context, Sheet.Namespaces, Sheet);
  try
    Parser.ConsumeRuleList(Stream, True, TCSSNestingType.kNone, nil, None);
  finally
    Parser.Free;
  end;
end;

{ The attribute style. }
function ParseInlineStyle(const Text: UnicodeString; Context: TCSSParserContext): TCSSPropertyValueSet;
var Parser: TCSSParserImpl; Stream: TCSSParserTokenStream; None: TStyleRules;
begin
  Stream.Init(Text);
  None := nil;
  Parser := TCSSParserImpl.Create(Context, nil);
  try
    Parser.ConsumeBlockContents(Stream, TBlockKind.kStyle, TCSSNestingType.kNone, nil, -1, None);
    Result := Parser.TakeProperties(Context.Mode);
  finally
    Parser.Free;
  end;
end;

{ One rule for insertRule(). nil if it is wrong or if there is more than one. }
function ParseRule(const Text: UnicodeString; Context: TCSSParserContext; Namespaces: TCSSNamespaces; NestingType:
  TCSSNestingType; Parent: TStyleRule): TStyleRuleBase;
var Parser: TCSSParserImpl; Stream: TCSSParserTokenStream; Allowed: TCSSAtRuleIDs; Unused: Boolean;
begin
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  if Stream.AtEnd then Exit(nil);
  if NestingType = TCSSNestingType.kNesting then Allowed := kNestedGroupRules else Allowed := kTopLevelRules;
  Parser := TCSSParserImpl.Create(Context, Namespaces);
  try
    if Stream.Peek.GetType = kAtKeywordToken then
      Result := Parser.ConsumeAtRule(CssAtRuleID(Stream.ConsumeIncludingWhitespace.Value), Stream, Allowed,
        NestingType, Parent)
    else
      Result := Parser.ConsumeStyleRule(Stream, NestingType, Parent, False, Unused);
  finally
    Parser.Free;
  end;
  Stream.ConsumeWhitespace;
  if not Stream.AtEnd then Result := nil;
end;

{ For CSS.supports(). }
function ParseSupportsCondition(const Text: UnicodeString; Context: TCSSParserContext): Boolean;
var Parser: TCSSParserImpl; Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Parser := TCSSParserImpl.Create(Context, nil);
  try
    Result := (Parser.ConsumeSupportsCondition(Stream) = TSupportsResult.kSupported) and Stream.AtEnd;
  finally
    Parser.Free;
  end;
end;

{ For supports() within if(), which takes a declaration without parentheses too. False if it is written wrongly. }
function ConsumeSupportsTest(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out IsSupported: Boolean):
  Boolean;
var
  Parser: TCSSParserImpl;
  State: TCSSParserTokenStream.TState;
  Supported: TSupportsResult;
begin
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Parser := TCSSParserImpl.Create(Context, nil);
  try
    IsSupported := (Stream.Peek.GetType = kIdentToken) and Parser.ConsumeSupportsDeclaration(Stream);
    if IsSupported then Exit(True);
    Stream.EnsureLookAhead;
    Stream.Restore(State);
    Supported := Parser.ConsumeSupportsCondition(Stream);
    IsSupported := Supported = TSupportsResult.kSupported;
    Result := Supported <> TSupportsResult.kParseFailure;
  finally
    Parser.Free;
  end;
end;

end.
