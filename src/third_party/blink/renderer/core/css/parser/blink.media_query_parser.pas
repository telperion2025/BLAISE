{ blink.media_query_parser - reads the media queries of @media, and what
  @container asks. After Chromium 150's
  third_party/blink/renderer/core/css/parser/media_query_parser.*,
  css/parser/container_query_parser.* and css/media_query_exp.cc. Copyright
  (C) 2005, 2006 Kimmo Kinnunen, (C) 2010 Nokia Corporation and/or its
  subsidiary(-ies), (C) 2013-2022 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - anchored(fallback: ...) has only none yet. }
unit blink.media_query_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.atomic_string, blink.css_tokenizer, blink.css_parser_context, blink.conditional_exp_node,
  blink.conditional_parser, blink.media_query;

type
  { where a feature is asked for, which decides what may be }
  TFeaturePlace = (kMedia, kContainerSize, kStyle, kScrollState, kAnchored);

  TMediaQueryParser = class(TConditionalParser)
  private
    FContext: TCSSParserContext;
    function ConsumeQuery(var Stream: TCSSParserTokenStream): TMediaQuery;
  protected
    function ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
    function ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
  public
    constructor Create;
    { what is in the parentheses. nil, wherever the stream is, if it is wrong or not all }
    function ConsumeFeature(var Stream: TCSSParserTokenStream; Place: TFeaturePlace): TConditionalExpNode;
    { never nil: a query that is wrong becomes "not all" }
    class function ParseMediaQuerySet(var Stream: TCSSParserTokenStream): TMediaQuerySet; overload; static;
    class function ParseMediaQuerySet(const Text: UnicodeString): TMediaQuerySet; overload; static;
    { only one, without a type, as in sizes= of an image }
    class function ParseMediaCondition(var Stream: TCSSParserTokenStream): TMediaQuerySet; static;
  end;

  { without the name }
  TContainerQueryParser = class(TConditionalParser)
  private
    FFeatures: TMediaQueryParser;
  protected
    function ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
    function ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
  public
    constructor Create;
    destructor Destroy; override;
    { nil if it is wrong }
    class function ParseCondition(var Stream: TCSSParserTokenStream): TConditionalExpNode; overload; static;
    class function ParseCondition(const Text: UnicodeString): TConditionalExpNode; overload; static;
    { style(...), which is next in the stream }
    class function ParseStyleFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; static;
  end;

implementation

uses blink.string_view, blink.string_functions, blink.css_value_keywords, blink.css_parser_mode, blink.css_value,
  blink.css_unit_type, blink.css_primitive_value, blink.css_unparsed_values, blink.css_parsing_utils,
  blink.css_variable_parser;

type
  Kw = TCSSValueID;
  F = TMediaFeature;

const
  kLengthFeatures = [F.kHeight, F.kWidth, F.kBlockSize, F.kInlineSize, F.kDeviceHeight, F.kDeviceWidth];
  kIntegerFeatures = [F.kColor, F.kColorIndex, F.kMonochrome, F.kHorizontalViewportSegments,
    F.kVerticalViewportSegments];
  kRatioFeatures = [F.kAspectRatio, F.kDeviceAspectRatio];
  kSizeFeatures = [F.kWidth, F.kHeight, F.kInlineSize, F.kBlockSize, F.kAspectRatio, F.kOrientation];
  kScrollStateFeatures = [F.kStuck, F.kSnapped, F.kScrollable, F.kScrolled];

{ Can this feature be asked about here? A container has a size and a scroll position, but no colours for example. }
function IsAllowed(Feature: TMediaFeature; Place: TFeaturePlace): Boolean;
begin
  case Place of
    TFeaturePlace.kMedia:
      Result := not (Feature in [F.kInlineSize, F.kBlockSize, F.kCustomProperty] + kScrollStateFeatures);
    TFeaturePlace.kContainerSize: Result := Feature in kSizeFeatures;
    TFeaturePlace.kStyle: Result := Feature = F.kCustomProperty;
    TFeaturePlace.kScrollState: Result := Feature in kScrollStateFeatures;
  else
    Result := Feature = F.kFallback;
  end;
end;

{ as (color) }
function IsAllowedWithoutValue(Feature: TMediaFeature; Prefix: TMediaFeaturePrefix; Place: TFeaturePlace): Boolean;
begin
  if Prefix <> TMediaFeaturePrefix.kNone then Exit(False);
  Result := (Place <> TFeaturePlace.kMedia) or not (Feature in [F.kUnknown, F.kDynamicRange, F.kFallback]);
end;

{ as (color > 0) }
function IsRangeTypeFeature(Feature: TMediaFeature; Prefix: TMediaFeaturePrefix; Place: TFeaturePlace): Boolean;
begin
  if Prefix <> TMediaFeaturePrefix.kNone then Exit(False);
  case Place of
    TFeaturePlace.kMedia:
      Result := Feature in kLengthFeatures + kIntegerFeatures + kRatioFeatures + [F.kResolution,
        F.kDevicePixelRatio];
    TFeaturePlace.kContainerSize: Result := Feature in kSizeFeatures;
  else
    Result := False;
  end;
end;

{ Which words does a feature take as its value? }
function FeatureWithValidIdent(Feature: TMediaFeature; ID: TCSSValueID): Boolean;

  function OneOf(const IDs: array of TCSSValueID): Boolean;
  begin
    Result := IdentMatches(ID, IDs);
  end;

begin
  case Feature of
    F.kDisplayMode: Result := OneOf([Kw.kFullscreen, Kw.kUnframed, Kw.kStandalone, Kw.kMinimalUi,
      Kw.kWindowControlsOverlay, Kw.kBrowser, Kw.kTabbed, Kw.kPictureInPicture]);
    F.kOrientation: Result := OneOf([Kw.kPortrait, Kw.kLandscape]);
    F.kPointer, F.kAnyPointer: Result := OneOf([Kw.kNone, Kw.kCoarse, Kw.kFine]);
    F.kHover, F.kAnyHover: Result := OneOf([Kw.kNone, Kw.kHover]);
    F.kScan: Result := OneOf([Kw.kInterlace, Kw.kProgressive]);
    F.kColorGamut: Result := OneOf([Kw.kSRGB, Kw.kP3, Kw.kRec2020]);
    F.kPrefersColorScheme: Result := OneOf([Kw.kDark, Kw.kLight]);
    F.kPrefersContrast: Result := OneOf([Kw.kNoPreference, Kw.kMore, Kw.kLess, Kw.kCustom]);
    F.kPrefersReducedMotion, F.kPrefersReducedTransparency: Result := OneOf([Kw.kNoPreference, Kw.kReduce]);
    F.kDynamicRange: Result := OneOf([Kw.kStandard, Kw.kHigh]);
    F.kForcedColors: Result := OneOf([Kw.kNone, Kw.kActive]);
    F.kDevicePosture: Result := OneOf([Kw.kContinuous, Kw.kFolded]);
    F.kOverflowInline: Result := OneOf([Kw.kNone, Kw.kScroll]);
    F.kOverflowBlock: Result := OneOf([Kw.kNone, Kw.kScroll, Kw.kPaged]);
    F.kUpdate: Result := OneOf([Kw.kNone, Kw.kFast, Kw.kSlow]);
    F.kScripting: Result := OneOf([Kw.kEnabled, Kw.kInitialOnly, Kw.kNone]);
    F.kSnapped: Result := OneOf([Kw.kNone, Kw.kBlock, Kw.kInline, Kw.kX, Kw.kY, Kw.kBoth]);
    F.kStuck: Result := OneOf([Kw.kNone, Kw.kTop, Kw.kLeft, Kw.kBottom, Kw.kRight, Kw.kBlockStart, Kw.kBlockEnd,
      Kw.kInlineStart, Kw.kInlineEnd]);
    F.kScrollable, F.kScrolled: Result := OneOf([Kw.kNone, Kw.kTop, Kw.kLeft, Kw.kBottom, Kw.kRight,
      Kw.kBlockStart, Kw.kBlockEnd, Kw.kInlineStart, Kw.kInlineEnd, Kw.kBlock, Kw.kInline, Kw.kX, Kw.kY]);
    F.kFallback: Result := ID = Kw.kNone;
  else
    Result := False;
  end;
end;

{ is it known, and that number? }
function IsKnownAs(Value: TCSSPrimitiveValue; Number: Double): Boolean;
var Known: Double;
begin
  Result := Value.GetValueIfKnown(Known) and (Known = Number);
end;

{ Is it below 0, as far as that is known now? }
function IsKnownNegative(Value: TCSSPrimitiveValue): Boolean;
var Known: Double;
begin
  Result := Value.GetValueIfKnown(Known) and (Known < 0);
end;

{ Does this kind of number fit the feature? }
function FeatureTakesNumber(Feature: TMediaFeature; Value: TCSSPrimitiveValue): Boolean;
var Known: Double;
begin
  if Feature in kIntegerFeatures then Exit(Value.IsInteger);
  if Feature in kLengthFeatures then Exit(Value.IsLength or (Value.IsNumber and IsKnownAs(Value, 0)));
  case Feature of
    F.kTransform3d, F.kDevicePixelRatio: Result := Value.IsNumber;
    F.kGrid: Result := Value.IsInteger and (not Value.GetValueIfKnown(Known) or (Known = 0) or (Known = 1));
    F.kResolution: Result := Value.IsResolution and not IsKnownNegative(Value);
  else
    Result := False;
  end;
end;

{  }
function ConsumeValue(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Feature: TMediaFeature;
  Place: TFeaturePlace; out Value: TMediaQueryExpValue): Boolean;
var
  Custom: TCSSValue;
  Number, Denominator: TCSSPrimitiveValue;
  Ident: TCSSIdentifierValue;
  IsImportant: Boolean;
begin
  Result := False;
  if Feature = F.kCustomProperty then
  begin
    Custom := ConsumeCustomDeclaration(Stream, Context, False, IsImportant);
    if Custom = nil then Exit;
    while not Stream.AtEnd do Stream.Consume;
    Value := TMediaQueryExpValue.Create(Custom);
    Exit(True);
  end;
  Number := ConsumeInteger(Stream, Context);
  if (Number = nil) and not (Feature in kIntegerFeatures) then
    Number := ConsumeNumber(Stream, Context, TCSSValueRange.kAll);
  if Number = nil then Number := ConsumeLength(Stream, Context, TCSSValueRange.kAll);
  if Number = nil then Number := ConsumeResolution(Stream, Context);
  if Number = nil then
  begin
    Ident := ConsumeIdent(Stream);
    if (Ident = nil) or not FeatureWithValidIdent(Feature, Ident.ValueID) then Exit;
    Value := TMediaQueryExpValue.Create(Ident);
    Exit(True);
  end;
  { there is no element for a media query }
  if (Place = TFeaturePlace.kMedia) and Number.IsElementDependent then Exit;
  { Only a ratio has a second number after a slash. }
  if not (Feature in kRatioFeatures) then
  begin
    if not FeatureTakesNumber(Feature, Number) then Exit;
    Value := TMediaQueryExpValue.Create(Number);
    Exit(True);
  end;
  if IsKnownNegative(Number) then Exit;
  if ConsumeSlashIncludingWhitespace(Stream) then
  begin
    Denominator := ConsumeNumber(Stream, Context, TCSSValueRange.kNonNegative);
    if Denominator = nil then Exit;
    { 0/0 is 1/0 }
    if IsKnownAs(Number, 0) and IsKnownAs(Denominator, 0) then
      Number := TCSSNumericLiteralValue.Create(1, TUnitType.kNumber);
  end
  else
    Denominator := TCSSNumericLiteralValue.Create(1, TUnitType.kNumber);
  Value := TMediaQueryExpValue.Create(Number, Denominator);
  Result := True;
end;

{ Is it the first sign of <, <=, >, >= or =? }
function IsComparisonDelimiter(const Token: TCSSParserToken): Boolean;
begin
  Result := (Token.GetType = kDelimiterToken) and
    ((Token.Delimiter = '<') or (Token.Delimiter = '>') or (Token.Delimiter = '='));
end;

{ Reads one of these operators. There may be no space between < and =. }
function ConsumeComparison(var Stream: TCSSParserTokenStream): TMediaQueryOperator;
var First: WideChar;
begin
  if not IsComparisonDelimiter(Stream.Peek^) then Exit(TMediaQueryOperator.kNone);
  First := Stream.Peek.Delimiter;
  Stream.Consume;
  if First = '=' then Result := TMediaQueryOperator.kEq
  else if First = '<' then Result := TMediaQueryOperator.kLt
  else
    Result := TMediaQueryOperator.kGt;
  if (First <> '=') and ConsumeIfDelimiter(Stream, '=') then
    { from kLt to kLe, and from kGt to kGe }
    Inc(Result)
  else
    Stream.ConsumeWhitespace;
end;

{ Looks for the operator behind a value that cannot be read yet, because the feature that says how comes after it. }
procedure SkipUntilComparisonOrColon(var Stream: TCSSParserTokenStream);
begin
  while not Stream.AtEnd do
  begin
    Stream.SkipUntilPeekedTypeIs([kDelimiterToken, kColonToken]);
    if Stream.AtEnd or (Stream.Peek.GetType = kColonToken) or IsComparisonDelimiter(Stream.Peek^) then Exit;
    Stream.Consume;
  end;
end;

{ '' if there is no name, or none that may be here; then nothing is read }
function ConsumeAllowedName(var Stream: TCSSParserTokenStream; Place: TFeaturePlace; out Feature: TMediaFeature;
  out Prefix: TMediaFeaturePrefix): UnicodeString;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit('');
  Result := Stream.Peek.Value.ToString;
  if Place <> TFeaturePlace.kStyle then Result := ToAsciiLowerString(Result);
  Feature := MediaFeatureOf(Result, Prefix);
  if not IsAllowed(Feature, Place) then Exit('');
  Stream.ConsumeIncludingWhitespace;
end;

{ the same for one that may be compared }
function ConsumeRangeFeatureName(var Stream: TCSSParserTokenStream; Place: TFeaturePlace; out Feature:
  TMediaFeature): UnicodeString;
var Prefix: TMediaFeaturePrefix;
begin
  Result := ConsumeAllowedName(Stream, Place, Feature, Prefix);
  if (Result <> '') and not IsRangeTypeFeature(Feature, Prefix, Place) then Result := '';
end;

{ up to an operator }
function ConsumeUnparsed(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSUnparsedDeclarationValue;
var Start: LongInt; Text: UnicodeString;
begin
  Stream.EnsureLookAhead;
  Start := Stream.LookAheadOffset;
  while not Stream.AtEnd do
  begin
    Stream.SkipUntilPeekedTypeIs([kDelimiterToken]);
    if Stream.AtEnd or IsComparisonDelimiter(Stream.Peek^) then Break;
    Stream.Consume;
  end;
  Stream.EnsureLookAhead;
  Text := Stream.StringRangeAt(Start, Stream.LookAheadOffset - Start).ToString;
  if Text = '' then Result := nil else Result := ParseDeclarationValue(Text, False, Context);
end;

{ style(1em < --size < 20em). All sides stay text here, since custom properties have no fixed kind. }
function ConsumeStyleFeatureRange(var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TConditionalExpNode;
var
  Value1, Value2, Value3: TCSSUnparsedDeclarationValue;
  Op1, Op2: TMediaQueryOperator;
  Right: TMediaQueryExpComparison;
begin
  Value1 := ConsumeUnparsed(Stream, Context);
  if (Value1 = nil) or Stream.AtEnd then Exit(nil);
  Op1 := ConsumeComparison(Stream);
  if Op1 = TMediaQueryOperator.kNone then Exit(nil);
  Value2 := ConsumeUnparsed(Stream, Context);
  if Value2 = nil then Exit(nil);
  if not Stream.AtEnd then
  begin
    Op2 := ConsumeComparison(Stream);
    if (Op2 = TMediaQueryOperator.kNone) or (Abs(Ord(Op2) - Ord(Op1)) > 1) then Exit(nil);
    Value3 := ConsumeUnparsed(Stream, Context);
    if (Value3 = nil) or not Stream.AtEnd then Exit(nil);
    Right := TMediaQueryExpComparison.Create(TMediaQueryExpValue.Create(Value3), Op2);
  end;
  Result := TMediaQueryFeatureExpNode.Create(Value2,
    TMediaQueryExpComparison.Create(TMediaQueryExpValue.Create(Value1), Op1), Right);
end;

{ 1 < x < 3 makes sense, and 1 < x > 3 does not. }
function GoTogether(A, B: TMediaQueryOperator): Boolean;
const
  kLess = [TMediaQueryOperator.kLt, TMediaQueryOperator.kLe];
  kGreater = [TMediaQueryOperator.kGt, TMediaQueryOperator.kGe];
begin
  Result := ((A in kLess) and (B in kLess)) or ((A in kGreater) and (B in kGreater));
end;

{ --- TMediaQueryParser --- }

{ Queries are always read in the strict way, even in old pages. }
constructor TMediaQueryParser.Create;
begin
  FContext := TCSSParserContext.Create(kHTMLStandardMode);
end;

{ One question in brackets. There are four ways to write it, which are tried one after the other from the same place. }
function TMediaQueryParser.ConsumeFeature(var Stream: TCSSParserTokenStream; Place: TFeaturePlace):
  TConditionalExpNode;
var
  Start, AfterName: TCSSParserTokenStream.TState;
  Name: UnicodeString;
  Feature: TMediaFeature;
  Prefix: TMediaFeaturePrefix;
  Value1, Value2: TMediaQueryExpValue;
  None: TMediaQueryExpComparison;
  Op1, Op2: TMediaQueryOperator;
  AfterValue1: LongInt;
begin
  Stream.EnsureLookAhead;
  Start := Stream.Save;
  Name := ConsumeAllowedName(Stream, Place, Feature, Prefix);
  if Name <> '' then
  begin
    { (color) }
    if Stream.AtEnd and IsAllowedWithoutValue(Feature, Prefix, Place) then
      Exit(TMediaQueryFeatureExpNode.Create(Name, None, None));
    { (color: 1) }
    if Stream.Peek.GetType = kColonToken then
    begin
      Stream.ConsumeIncludingWhitespace;
      if ConsumeValue(Stream, FContext, Feature, Place, Value1) and Stream.AtEnd then
        Exit(TMediaQueryFeatureExpNode.Create(Name, None,
          TMediaQueryExpComparison.Create(Value1, TMediaQueryOperator.kNone)));
    end;
  end;
  Stream.Restore(Start);
  if Place = TFeaturePlace.kStyle then Exit(ConsumeStyleFeatureRange(Stream, FContext));

  { (color > 1) }
  Name := ConsumeRangeFeatureName(Stream, Place, Feature);
  if (Name <> '') and not Stream.AtEnd then
  begin
    Op1 := ConsumeComparison(Stream);
    if (Op1 <> TMediaQueryOperator.kNone) and ConsumeValue(Stream, FContext, Feature, Place, Value1) and
      Stream.AtEnd then
      Exit(TMediaQueryFeatureExpNode.Create(Name, None, TMediaQueryExpComparison.Create(Value1, Op1)));
  end;
  Stream.Restore(Start);

  { (1 < color) or (1 < color < 3): how to read the value depends on the name }
  Result := nil;
  SkipUntilComparisonOrColon(Stream);
  if Stream.AtEnd then Exit;
  AfterValue1 := Stream.LookAheadOffset;
  Op1 := ConsumeComparison(Stream);
  if Op1 = TMediaQueryOperator.kNone then Exit;
  Name := ConsumeRangeFeatureName(Stream, Place, Feature);
  if Name = '' then Exit;
  Stream.EnsureLookAhead;
  AfterName := Stream.Save;
  Stream.Restore(Start);
  if not ConsumeValue(Stream, FContext, Feature, Place, Value1) then Exit;
  Stream.EnsureLookAhead;
  if Stream.LookAheadOffset <> AfterValue1 then Exit;
  Stream.Restore(AfterName);
  if Stream.AtEnd then
    Exit(TMediaQueryFeatureExpNode.Create(Name, TMediaQueryExpComparison.Create(Value1, Op1), None));
  Op2 := ConsumeComparison(Stream);
  if not GoTogether(Op1, Op2) then Exit;
  if not ConsumeValue(Stream, FContext, Feature, Place, Value2) then Exit;
  Result := TMediaQueryFeatureExpNode.Create(Name, TMediaQueryExpComparison.Create(Value1, Op1),
    TMediaQueryExpComparison.Create(Value2, Op2));
end;

{ What TConditionalParser calls for something in brackets. It takes care of not, and and or itself. }
function TMediaQueryParser.ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Stream.ConsumeWhitespace;
  Result := ConsumeFeature(Stream, TFeaturePlace.kMedia);
  if Result <> nil then Stream.ConsumeWhitespace;
end;

{ There are no functions in media queries. }
function TMediaQueryParser.ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Result := nil;
end;

{ such as print. '' if there is none }
function ConsumeType(var Stream: TCSSParserTokenStream): UnicodeString;
const
  kReserved: array[0..4] of UnicodeString = ('not', 'and', 'or', 'only', 'layer');
var
  Word: UnicodeString;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit('');
  for Word in kReserved do
    if AtIdent(Stream.Peek^, Word) then Exit('');
  Result := Stream.ConsumeIncludingWhitespace.Value.ToString;
end;

{ Either "print and (color)" or only conditions. The word or is allowed in the second way alone. }
function TMediaQueryParser.ConsumeQuery(var Stream: TCSSParserTokenStream): TMediaQuery;
var
  State: TCSSParserTokenStream.TState;
  Restrictor: TMediaQueryRestrictor;
  MediaType: UnicodeString;
  Node: TConditionalExpNode;
begin
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Restrictor := TMediaQueryRestrictor.kNone;
  if ConsumeIfIdent(Stream, 'not') then Restrictor := TMediaQueryRestrictor.kNot
  else if ConsumeIfIdent(Stream, 'only') then Restrictor := TMediaQueryRestrictor.kOnly;
  MediaType := ConsumeType(Stream);
  Node := nil;
  if MediaType <> '' then
  begin
    if ConsumeIfIdent(Stream, 'and') then
    begin
      Node := ConsumeCondition(Stream, False);
      if Node = nil then Exit(nil);
    end;
    Exit(TMediaQuery.Create(Restrictor, MediaType, Node));
  end;
  Stream.Restore(State);
  Node := ConsumeCondition(Stream);
  if Node = nil then Exit(nil);
  Result := TMediaQuery.Create(TMediaQueryRestrictor.kNone, 'all', Node);
end;

{ Several queries with commas between them, of which one must be true. One that is not good is taken as "not all", so
  that the others still count. }
class function TMediaQueryParser.ParseMediaQuerySet(var Stream: TCSSParserTokenStream): TMediaQuerySet;
var
  Parser: TMediaQueryParser;
  Queries: TMediaQueries;
  Query: TMediaQuery;
begin
  Queries := nil;
  Stream.ConsumeWhitespace;
  if Stream.AtEnd then Exit(TMediaQuerySet.Create(nil));
  Parser := TMediaQueryParser.Create;
  try
    repeat
      Query := Parser.ConsumeQuery(Stream);
      if (Query = nil) or not (Stream.AtEnd or (Stream.Peek.GetType = kCommaToken)) then
        Query := TMediaQuery.CreateNotAll;
      SetLength(Queries, Length(Queries) + 1);
      Queries[High(Queries)] := Query;
      Stream.SkipUntilPeekedTypeIs([kCommaToken]);
    until not ConsumeCommaIncludingWhitespace(Stream);
  finally
    Parser.Free;
  end;
  Result := TMediaQuerySet.Create(Queries);
end;

class function TMediaQueryParser.ParseMediaQuerySet(const Text: UnicodeString): TMediaQuerySet;
var Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Result := ParseMediaQuerySet(Stream);
end;

{ A query without a type, as in the attribute sizes. }
class function TMediaQueryParser.ParseMediaCondition(var Stream: TCSSParserTokenStream): TMediaQuerySet;
var
  Parser: TMediaQueryParser;
  Node: TConditionalExpNode;
  Query: TMediaQuery;
begin
  Stream.ConsumeWhitespace;
  if Stream.AtEnd then Exit(TMediaQuerySet.Create(nil));
  Parser := TMediaQueryParser.Create;
  try
    Node := Parser.ConsumeCondition(Stream);
  finally
    Parser.Free;
  end;
  if Node = nil then Query := TMediaQuery.CreateNotAll
  else
    Query := TMediaQuery.Create(TMediaQueryRestrictor.kNone, 'all', Node);
  Result := TMediaQuerySet.Create([Query]);
end;

{ --- TContainerQueryParser --- }

type
  { what is in a function such as style(): questions of one place, joined with not, and and or }
  TFeatureQueryParser = class(TConditionalParser)
  protected
    FFeatures: TMediaQueryParser;
    FPlace: TFeaturePlace;
    function ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
    function ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode; override;
  end;

{ One question in brackets, of the kind that the function around it is for. }
function TFeatureQueryParser.ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Result := FFeatures.ConsumeFeature(Stream, FPlace);
end;

function TFeatureQueryParser.ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Result := nil;
end;

constructor TContainerQueryParser.Create;
begin
  FFeatures := TMediaQueryParser.Create;
end;

destructor TContainerQueryParser.Destroy;
begin
  FFeatures.Free;
  inherited Destroy;
end;

{ In brackets alone it is about the size of the container. }
function TContainerQueryParser.ConsumeLeaf(var Stream: TCSSParserTokenStream): TConditionalExpNode;
begin
  Stream.ConsumeWhitespace;
  Result := FFeatures.ConsumeFeature(Stream, TFeaturePlace.kContainerSize);
  if (Result <> nil) and not Stream.AtEnd then Result := nil;
end;

{ style(), scroll-state() and anchored(). In them may be a single question without brackets of its own, or several. }
function TContainerQueryParser.ConsumeFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  State: TCSSParserTokenStream.TState;
  Place: TFeaturePlace;
  Name: UnicodeString;
  Inner: TFeatureQueryParser;
begin
  case Stream.Peek.FunctionId of
    Kw.kStyle: Place := TFeaturePlace.kStyle;
    Kw.kScrollState: Place := TFeaturePlace.kScrollState;
    Kw.kAnchored: Place := TFeaturePlace.kAnchored;
  else
    Exit(nil);
  end;
  Name := GetCSSValueName(Stream.Peek.FunctionId);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Result := FFeatures.ConsumeFeature(Stream, Place);
  if Result = nil then
  begin
    Stream.Restore(State);
    Inner := TFeatureQueryParser.Create;
    try
      Inner.FFeatures := FFeatures;
      Inner.FPlace := Place;
      Result := Inner.ConsumeCondition(Stream);
    finally
      Inner.Free;
    end;
  end;
  if Result = nil then Exit;
  Guard.Release;
  Guard.Leave;
  Result := TConditionalExpNode.MakeFunction(Result, Name);
end;

{ The condition of an @container rule. }
class function TContainerQueryParser.ParseCondition(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var Parser: TContainerQueryParser;
begin
  Stream.ConsumeWhitespace;
  Parser := TContainerQueryParser.Create;
  try
    Result := Parser.ConsumeCondition(Stream);
  finally
    Parser.Free;
  end;
end;

{ A single style(), as in if(). }
class function TContainerQueryParser.ParseStyleFunction(var Stream: TCSSParserTokenStream): TConditionalExpNode;
var Parser: TContainerQueryParser;
begin
  Parser := TContainerQueryParser.Create;
  try
    Result := Parser.ConsumeFunction(Stream);
  finally
    Parser.Free;
  end;
end;

class function TContainerQueryParser.ParseCondition(const Text: UnicodeString): TConditionalExpNode;
var Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Result := ParseCondition(Stream);
  if not Stream.AtEnd then Result := nil;
end;

end.
