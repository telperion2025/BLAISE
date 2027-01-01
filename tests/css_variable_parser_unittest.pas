{ css_variable_parser_unittest - after Chromium 150's third_party/blink/renderer/
  core/css/parser/css_variable_parser_test.cc, css/css_syntax_definition_test.cc
  and css/css_attr_type_test.cc, with tests for ParsePropertyValue written for
  BLAISE. Copyright 2016-2025 The Chromium Authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: ValidIfTest and InvalidIfTest, as if() is not read yet, and
  StringParserToString and TestEquality, as the other way to read a syntax is
  not here yet. }
unit css_variable_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.css_unit_type, blink.css_parser_mode, blink.css_property_names, blink.css_tokenizer,
  blink.css_parser_context, blink.css_value, blink.css_property_value, blink.css_unparsed_values,
  blink.css_syntax_definition, blink.css_variable_parser, blink.css_property_parser;

const
  { where a var() may stand: a block next to it is not allowed, unless brackets
    are around both }
  kValidReferences: array[0..12] of UnicodeString = (
    'var(--x)', 'A var(--x)', 'var(--x) A', '{ var(--x) }', '{ A var(--x) }', '{ var(--x) A }', '{ var(--x) A',
    '{ var(--x)', '{ var(--x) []', 'var(--x) [{}]', '[{}] var(--x)', 'foo({}) var(--x)', 'var(--x) foo({})');
  kInvalidReferences: array[0..7] of UnicodeString = (
    'var(--x) {}', '{} var(--x)', 'A { var(--x) }', '{ var(--x) } A', '[] { var(--x) }', '{ var(--x) } []',
    '{}{ var(--x) }', '{ var(--x) }{}');
  { attr() with a name, a kind and what is taken if there is none }
  kValidAttrs: array[0..23] of UnicodeString = (
    'attr(p)', 'attr(p,)', 'attr(p type(<string>))', 'attr(p type(<color>))', 'attr(p, type(color))',
    'attr(p type(<color>),)', 'attr(p type(<color> | ident), color)', 'attr(p type(<number>+))',
    'attr(p type(<color>#), red)', 'attr(p px)', 'attr(p raw-string)', 'attr(p number)', 'attr(p type(<color>))',
    'attr(p type(<color> ))', 'attr(p type( <color>))', 'attr(p type(  <color> ))', 'attr(p type(<color>) )',
    'attr(p type(<color>), red, red)', 'attr(p string)', 'attr(p, p, p)', 'attr(a/**/)', 'attr(a/**/, )',
    'attr(a/**/, a)', 'attr(a/* foo */, a)');
  { good in the tests of Chromium, where the flag CSSArgumentGrammar is on, but not in Chromium 150 itself }
  kLaterAttrs: array[0..12] of UnicodeString = (
    'attr(var(--x), attr(data-foo))', 'attr(attr(data-foo))', 'attr(attr(data-foo),)', 'attr(p type(< length>))',
    'attr(p type(<angle> !))', 'attr(p type(<number >))', 'attr(p type(<number> +))',
    'attr(p type(<transform-list>+))', 'attr(p type(!))', 'attr(p <px>)', 'attr(p <string>)',
    'attr(p type(<color>) red)', 'attr(p type(<url>))');
  kInvalidAttrs: array[0..8] of UnicodeString = (
    'attr(!)', 'attr(p !)', 'attr(, p)', 'attr(p;, p)', 'attr()', 'attr(/**/)', 'attr(/* foo */)', 'attr(/**/, a)',
    'attr(/* foo */, a)');
  { only for the browser's own sheet: one value for either way a control can
    look }
  kValidAutoBases: array[0..4] of UnicodeString = (
    '-internal-auto-base(foo, bar)', '-internal-auto-base(inherit, auto)', '-internal-auto-base( 100px ,  200px)',
    '-internal-auto-base(100px,)', '-internal-auto-base(,100px)');
  kInvalidAutoBases: array[0..4] of UnicodeString = (
    '-internal-auto-base()', '-internal-auto-base(100px)', '-internal-auto-base(100px;200px)',
    '-internal-auto-base(foo, bar,)', '-internal-auto-base(foo, bar, baz)');
  { what may stand for any kind of value }
  kUniversalSyntaxes: array[0..4] of UnicodeString = (
    '*', '* ', '*'#13#10, '*'#12, '*'#10#9#13#12);
  { kinds of values as @property has them }
  kValidSyntaxes: array[0..6] of UnicodeString = (
    '<number>+', '<length> | <percentage>#', 'ident | <angle>+ | ident#', '<time> | time', '<angle>', '<number>',
    'ident');
  kInvalidSyntaxes: array[0..9] of UnicodeString = (
    '', '<transform-list>+', '[abc]', ')', '<abc>', '<abc', '+', '< number>', '! ', '<number >');
  { one kind alone, which is all that may stand there }
  kValidComponents: array[0..19] of UnicodeString = (
    'auto', '<angle>', '<color>', '<custom-ident>', '<image>', '<integer>', '<length>', '<length-percentage>',
    '<number>', '<percentage>', '<resolution>', '<string>', '<time>', '<url>', '<transform-function>',
    '<transform-list>', '<angle>+', '<angle>#', '<length>#', '<length>#');
  kInvalidComponents: array[0..7] of UnicodeString = (
    '*', '<angle>++', '<angle>##', '<angle> | <color>', '<length> | auto', 'auto | length', '<transform-list>#',
    '<transform-list>+');
  { units that attr() can add to a number }
  kUnits: array[0..21] of UnicodeString = (
    'em', 'ex', 'cap', 'ch', 'ic', 'rem', 'lh', 'rlh', 'vw', 'vh', 'vi', 'vb', 'vmin', 'vmax', 'deg', 'grad', 'rad',
    'turn', 'ms', 'ms', 'hz', 'khz');
  { the kinds as attr() has them }
  kValidAttrSyntaxes: array[0..7] of UnicodeString = (
    'type(<color>)', 'type(<length> | <percentage>)', 'type(<angle>#)', 'type(<color>+ | <image>#)',
    'type(<color> )', 'type( <color>)', 'type( <color> )', 'type(<length>)   ');
  kInvalidAttrSyntaxes: array[0..4] of UnicodeString = (
    'type(<number >)', 'type(< angle>)', 'type(<length> +)', 'type(<color> !)', 'type(!<color>)');

{ must hold a var(), attr() or env(), and at the right place }
function IsReference(const Text: UnicodeString; Mode: TCSSParserMode = kHTMLStandardMode): Boolean;
var Stream: TCSSParserTokenStream; IsImportant: Boolean;
begin
  Stream.Init(Text);
  Result := ConsumeUnparsedDeclaration(Stream, TCSSParserContext.Create(Mode),
    [TUnparsedOption.kMustContainReference, TUnparsedOption.kRestricted], IsImportant) <> nil;
end;

{ all are good, or none is }
procedure ExpectReferences(const Texts: array of UnicodeString; AreGood: Boolean;
  Mode: TCSSParserMode = kHTMLStandardMode);
const kIsGood: array[Boolean] of UnicodeString = (' is wrong', ' is good');
var Text: UnicodeString;
begin
  for Text in Texts do
    EXPECT_EQ(Text + kIsGood[AreGood], Text + kIsGood[IsReference(Text, Mode)]);
end;

{ --- css_variable_parser_test }

{ the first list, in a usual declaration }
procedure ValidVariableReferenceTest_ConsumeUnparsedDeclaration;
begin
  ExpectReferences(kValidReferences, True);
end;

{ where any value is allowed, a block may stand anywhere }
procedure VariableReferenceTest_ParseUniversalSyntaxValue;
var Text: UnicodeString; Context: TCSSParserContext;
begin
  Context := TCSSParserContext.Create(kHTMLStandardMode);
  for Text in kValidReferences do EXPECT_TRUE(ParseUniversalSyntaxValue(Text, Context, False) <> nil);
  for Text in kInvalidReferences do EXPECT_TRUE(ParseUniversalSyntaxValue(Text, Context, False) <> nil);
end;

procedure InvalidVariableReferenceTest_ConsumeUnparsedDeclaration;
begin
  ExpectReferences(kInvalidReferences, False);
end;

{ the same for a variable of the page's own }
procedure CustomPropertyDeclarationTest_ParseDeclarationValue;
var Text: UnicodeString;
begin
  for Text in kInvalidReferences do
    EXPECT_TRUE(ParseDeclarationValue(Text, False, TCSSParserContext.Create(kHTMLStandardMode)) <> nil);
end;

{ what attr() may look like }
procedure ValidAttrTest_ContainsValidAttr;
begin
  ExpectReferences(kValidAttrs, True);
end;

procedure InvalidAttrTest_ContainsInvalidAttr;
begin
  ExpectReferences(kInvalidAttrs, False);
  ExpectReferences(kLaterAttrs, False);
end;

{ what only the browser itself can use }
procedure ValidAutoBaseTest_ContainsValidFunction;
begin
  ExpectReferences(kValidAutoBases, True, kUASheetMode);
end;

procedure InvalidAutoBaseTest_ContainsInvalidFunction;
begin
  ExpectReferences(kInvalidAutoBases, False, kUASheetMode);
end;

{ --- css_syntax_definition_test }

{ read, and written back as it was }
procedure CSSSyntaxDefinitionTest_StreamParserToString;
var Text: UnicodeString; Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition;
begin
  for Text in kValidSyntaxes do
  begin
    Stream.Init(Text);
    EXPECT_TRUE(TCSSSyntaxDefinition.Consume(Stream, Syntax));
    EXPECT_EQ(Text, Syntax.ToString);
  end;
end;

{ any value: always the same object }
procedure UniversalSyntaxTest_TestSimple;
var Text: UnicodeString; Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition;
begin
  for Text in kUniversalSyntaxes do
  begin
    Stream.Init(Text);
    EXPECT_TRUE(TCSSSyntaxDefinition.Consume(Stream, Syntax));
    EXPECT_TRUE(Syntax = TCSSSyntaxDefinition.Universal);
  end;
end;

{ how far does it read? -1 if it is no syntax, and then nothing may be read }
function OffsetAfter(const Text: UnicodeString): LongInt;
var Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition; IsGood: Boolean;
begin
  Stream.Init(Text);
  IsGood := TCSSSyntaxDefinition.Consume(Stream, Syntax);
  Result := Stream.Offset;
  if IsGood then Exit;
  EXPECT_EQ(0, Result);
  Result := -1;
end;

{ how far was read is what matters here: up to the first thing that does not
  fit }
procedure UniversalSyntaxStreamOffsetTest_TestStreamOffsetAfterConsuming;
var Good, Bad: UnicodeString;
begin
  for Good in kUniversalSyntaxes do
    for Bad in kInvalidSyntaxes do
    begin
      { Chromium makes one character of a line's end before it reads the text }
      if Pos(#13#10, Good) > 0 then Continue;
      EXPECT_EQ(Length(Good), OffsetAfter(Good));
      EXPECT_EQ(-1, OffsetAfter(Bad));
      { * is complete by itself, so the rest is left alone }
      EXPECT_EQ(Length(Good) + 1, OffsetAfter(Good + ' | ' + Bad));
      EXPECT_EQ(Length(Good) + 1, OffsetAfter(Good + ' ' + Bad));
    end;
end;

{ here a wrong part after | makes the whole wrong }
procedure SyntaxStreamOffsetTest_TestStreamOffsetAfterConsuming;
var Good, Bad: UnicodeString;
begin
  for Good in kValidSyntaxes do
    for Bad in kInvalidSyntaxes do
    begin
      EXPECT_EQ(Length(Good), OffsetAfter(Good));
      EXPECT_EQ(-1, OffsetAfter(Good + ' | ' + Bad));
      EXPECT_EQ(Length(Good) + 1, OffsetAfter(Good + ' ' + Bad));
    end;
end;

{ the kinds, and how often each may come }
procedure ExpectComponents(const Text: UnicodeString; const Types: array of TCSSSyntaxType;
  const Repeats: array of TCSSSyntaxRepeat);
var Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition; I: LongInt;
begin
  Stream.Init(Text);
  EXPECT_TRUE(TCSSSyntaxDefinition.Consume(Stream, Syntax));
  EXPECT_EQ(Length(Types), Length(Syntax.Components));
  if Length(Types) <> Length(Syntax.Components) then Exit;
  for I := 0 to High(Types) do
  begin
    EXPECT_TRUE(Syntax.Components[I].SyntaxType = Types[I]);
    EXPECT_TRUE(Syntax.Components[I].Repeat_ = Repeats[I]);
    if Types[I] = TCSSSyntaxType.kIdent then EXPECT_EQ('ident', Syntax.Components[I].Ident)
    else EXPECT_EQ('', Syntax.Components[I].Ident);
  end;
end;

{ a kind alone, with + or #, and a word }
procedure CSSSyntaxDefinitionTest_ConsumeSingleType;
begin
  ExpectComponents('<length>', [TCSSSyntaxType.kLength], [TCSSSyntaxRepeat.kNone]);
end;

procedure CSSSyntaxDefinitionTest_ConsumeSingleTypeWithPlusMultiplier;
begin
  ExpectComponents('<number>+', [TCSSSyntaxType.kNumber], [TCSSSyntaxRepeat.kSpaceSeparated]);
end;

procedure CSSSyntaxDefinitionTest_ConsumeSingleTypeWithHashMultiplier;
begin
  ExpectComponents('<angle>#', [TCSSSyntaxType.kAngle], [TCSSSyntaxRepeat.kCommaSeparated]);
end;

procedure CSSSyntaxDefinitionTest_ConsumeIdentType;
begin
  ExpectComponents('ident+', [TCSSSyntaxType.kIdent], [TCSSSyntaxRepeat.kSpaceSeparated]);
end;

{ several kinds with | between }
procedure CSSSyntaxDefinitionTest_ConsumeMultipleTypes;
begin
  ExpectComponents('ident# | <url> | <length>+',
    [TCSSSyntaxType.kIdent, TCSSSyntaxType.kUrl, TCSSSyntaxType.kLength],
    [TCSSSyntaxRepeat.kCommaSeparated, TCSSSyntaxRepeat.kNone, TCSSSyntaxRepeat.kSpaceSeparated]);
end;

{ one kind must be all there is }
procedure ComponentTest_All;
var Text: UnicodeString; Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition;
begin
  for Text in kValidComponents do
  begin
    Stream.Init(Text);
    EXPECT_TRUE(TCSSSyntaxDefinition.ConsumeComponent(Stream, Syntax));
    EXPECT_EQ(1, Length(Syntax.Components));
    EXPECT_TRUE(Stream.AtEnd);
  end;
  for Text in kInvalidComponents do
  begin
    Stream.Init(Text);
    { either it is wrong, or something is left }
    EXPECT_FALSE(TCSSSyntaxDefinition.ConsumeComponent(Stream, Syntax) and Stream.AtEnd);
  end;
end;

{ written for BLAISE }
procedure CSSSyntaxDefinitionTest_Parse;

  function Parsed(const SyntaxText, Text: UnicodeString): UnicodeString;
  var Stream: TCSSParserTokenStream; Syntax: TCSSSyntaxDefinition; Value: TCSSValue;
  begin
    Stream.Init(SyntaxText);
    EXPECT_TRUE(TCSSSyntaxDefinition.Consume(Stream, Syntax));
    Value := Syntax.Parse(Text, TCSSParserContext.Create(kHTMLQuirksMode));
    if Value = nil then Result := 'nothing' else Result := Value.CssText;
  end;

begin
  { a value must be of the kind that was asked for }
  EXPECT_EQ('1px', Parsed('<length>', ' 1px '));
  { a number without a unit is no length, even in an old page }
  EXPECT_EQ('nothing', Parsed('<length>', '1'));
  EXPECT_EQ('nothing', Parsed('<length>', '1px 2px'));
  EXPECT_EQ('1px 2px', Parsed('<length>+', '1px  2px'));
  EXPECT_EQ('1px, 2px', Parsed('<length>#', '1px,2px'));
  EXPECT_EQ('nothing', Parsed('<length>#', '1px 2px'));
  EXPECT_EQ('nothing', Parsed('<length>#', '1px,'));
  EXPECT_EQ('auto', Parsed('<length> | auto', 'auto'));
  { words must be written exactly so }
  EXPECT_EQ('nothing', Parsed('<length> | auto', 'Auto'));
  EXPECT_EQ('rgb(255, 0, 0)', Parsed('<color>', '#f00'));
  EXPECT_EQ('scale(2) rotate(1deg)', Parsed('<transform-list>', 'scale(2) rotate(1deg)'));
  { any value is kept as text }
  EXPECT_EQ('{ a: b }', Parsed('*', '{ a: b } '));
  { this word has a meaning of its own everywhere }
  EXPECT_EQ('nothing', Parsed('*', 'inherit'));
end;

{ --- css_attr_type_test }

{ a text, a unit, or a kind in type() }
procedure CSSAttrTypeTest_Consume;
var Stream: TCSSParserTokenStream; Attr: TCSSAttrType;
begin
  Stream.Init('raw-string');
  EXPECT_TRUE(TCSSAttrType.Consume(Stream, Attr) and (Attr.Kind = kString) and Stream.AtEnd);
  Stream.Init('number');
  EXPECT_TRUE(TCSSAttrType.Consume(Stream, Attr) and (Attr.Kind = kUnit) and Stream.AtEnd);
  EXPECT_TRUE(Attr.UnitType = TUnitType.kNumber);
  { a wrong one must not take anything }
  Stream.Init('invalid()');
  EXPECT_FALSE(TCSSAttrType.Consume(Stream, Attr));
  EXPECT_EQ(0, Stream.Offset);
  { it may be a unit one day }
  Stream.Init('unknown');
  EXPECT_TRUE(TCSSAttrType.Consume(Stream, Attr) and (Attr.Kind = kUnit) and Stream.AtEnd);
end;

procedure SyntaxTest_ConsumeSyntaxType;
var Text: UnicodeString; Stream: TCSSParserTokenStream; Attr: TCSSAttrType;
begin
  for Text in kValidAttrSyntaxes do
  begin
    Stream.Init(Text);
    EXPECT_TRUE(TCSSAttrType.Consume(Stream, Attr) and (Attr.Kind = kSyntax) and Stream.AtEnd);
  end;
  for Text in kInvalidAttrSyntaxes do
  begin
    Stream.Init(Text);
    EXPECT_FALSE(TCSSAttrType.Consume(Stream, Attr));
    EXPECT_EQ(0, Stream.Offset);
  end;
end;

{ the unit is added to the number in the attribute }
procedure DimensionUnitTypeTest_ParseDimensionUnitType;
var Text: UnicodeString; Stream: TCSSParserTokenStream; Attr: TCSSAttrType; Value: TCSSValue;
  Context: TCSSParserContext;
begin
  Context := TCSSParserContext.Create(kHTMLStandardMode);
  for Text in kUnits do
  begin
    Stream.Init(Text);
    EXPECT_TRUE(TCSSAttrType.Consume(Stream, Attr) and (Attr.Kind = kUnit) and Stream.AtEnd);
    Value := Attr.Parse('3', Context);
    EXPECT_TRUE(Value <> nil);
    if Value <> nil then EXPECT_EQ('3' + Text, Value.CssText);
    { the attribute has a unit already }
    EXPECT_TRUE(Attr.Parse('3px', Context) = nil);
  end;
end;

{ --- written for BLAISE }

procedure CSSPropertyParserTest_PlacesAndImportant;
var Properties: TCSSPropertyValues;

  function Parsed(ID: TCSSPropertyID; const Text: UnicodeString; AllowImportant: Boolean = True;
    Place: TPropertyPlace = TPropertyPlace.kStyle): Boolean;
  var Stream: TCSSParserTokenStream;
  begin
    Properties.Clear;
    { one property that was there before }
    Properties.Add(TCSSPropertyID.kColor, nil);
    Stream.Init(Text);
    Result := ParsePropertyValue(ID, AllowImportant, Stream, TCSSParserContext.Create(kHTMLStandardMode), Properties,
      Place);
    { what was there stays as it is, and nothing is left of what is wrong }
    EXPECT_FALSE(Properties[0].IsImportant);
    if not Result then EXPECT_EQ(1, Properties.Count);
  end;

begin
  { the short form gives two properties, both important }
  EXPECT_TRUE(Parsed(TCSSPropertyID.kOverflow, 'hidden ! IMPORTANT'));
  EXPECT_EQ(3, Properties.Count);
  EXPECT_TRUE(Properties[1].IsImportant and Properties[2].IsImportant);
  EXPECT_TRUE(Properties[1].Shorthand = TCSSPropertyID.kOverflow);
  { !important where it is not allowed, or not written right }
  EXPECT_FALSE(Parsed(TCSSPropertyID.kOverflow, 'hidden !important', False));
  EXPECT_FALSE(Parsed(TCSSPropertyID.kOverflow, 'hidden !importan'));
  EXPECT_FALSE(Parsed(TCSSPropertyID.kOverflow, 'hidden wrong'));
  { one value too many }
  EXPECT_FALSE(Parsed(TCSSPropertyID.kWidth, '1px 2px'));
  { some properties are not allowed in an animation, or for a second try at a
    place }
  EXPECT_TRUE(Parsed(TCSSPropertyID.kWidth, '1px', True, TPropertyPlace.kKeyframe));
  EXPECT_FALSE(Parsed(TCSSPropertyID.kAnimationName, 'a', True, TPropertyPlace.kKeyframe));
  EXPECT_TRUE(Parsed(TCSSPropertyID.kInset, '1px', True, TPropertyPlace.kPositionTry));
  EXPECT_FALSE(Parsed(TCSSPropertyID.kColor, 'red', True, TPropertyPlace.kPositionTry));
  { only a font has this }
  EXPECT_FALSE(Parsed(TCSSPropertyID.kSrc, 'url(a)'));
  { a border puts the picture for it back, but does not say so }
  EXPECT_TRUE(Parsed(TCSSPropertyID.kBorder, '1px solid'));
  EXPECT_TRUE(Properties[Properties.Count - 1].IsImplicit);
  EXPECT_FALSE(Properties[1].IsImplicit);
  { all four sides wait for the variable }
  EXPECT_TRUE(Parsed(TCSSPropertyID.kMargin, 'var(--a) !important'));
  EXPECT_EQ(5, Properties.Count);
  EXPECT_TRUE(Properties[4].IsImportant and (Properties[4].Value is TCSSPendingSubstitutionValue));
end;

{ what is known about a value that is kept as text }
procedure CSSVariableDataTest_Features;
var Data: TCSSVariableData;
begin
  Data := TCSSVariableData.Create('1em 2rem 3lh --f(4px)');
  { which units and functions are in it }
  EXPECT_TRUE(Data.Features = [TVariableDataFeature.kFontUnits, TVariableDataFeature.kRootFontUnits,
    TVariableDataFeature.kLineHeightUnits, TVariableDataFeature.kDashedFunctions]);
  EXPECT_FALSE(Data.NeedsVariableResolution);
  EXPECT_TRUE(TCSSVariableData.Create('a', False, True).NeedsVariableResolution);
  { what is not finished at the end is finished when it is written }
  EXPECT_EQ('a'#$FFFD, TCSSVariableData.Create('a\').Serialize);
  EXPECT_EQ('"a"', TCSSVariableData.Create('"a\').Serialize);
  EXPECT_EQ('url(a'#$FFFD')', TCSSVariableData.Create('url(a\').Serialize);
end;

procedure RegisterTests;
begin
  TEST('ValidVariableReferenceTest', 'ConsumeUnparsedDeclaration',
    ValidVariableReferenceTest_ConsumeUnparsedDeclaration);
  TEST('VariableReferenceTest', 'ParseUniversalSyntaxValue', VariableReferenceTest_ParseUniversalSyntaxValue);
  TEST('InvalidVariableReferenceTest', 'ConsumeUnparsedDeclaration',
    InvalidVariableReferenceTest_ConsumeUnparsedDeclaration);
  TEST('CustomPropertyDeclarationTest', 'ParseDeclarationValue', CustomPropertyDeclarationTest_ParseDeclarationValue);
  TEST('ValidAttrTest', 'ContainsValidAttr', ValidAttrTest_ContainsValidAttr);
  TEST('InvalidAttrTest', 'ContainsInvalidAttr', InvalidAttrTest_ContainsInvalidAttr);
  TEST('ValidAutoBaseTest', 'ContainsValidFunction', ValidAutoBaseTest_ContainsValidFunction);
  TEST('InvalidAutoBaseTest', 'ContainsInvalidFunction', InvalidAutoBaseTest_ContainsInvalidFunction);
  TEST('CSSSyntaxDefinitionTest', 'StreamParserToString', CSSSyntaxDefinitionTest_StreamParserToString);
  TEST('UniversalSyntaxTest', 'TestSimple', UniversalSyntaxTest_TestSimple);
  TEST('UniversalSyntaxStreamOffsetTest', 'TestStreamOffsetAfterConsuming',
    UniversalSyntaxStreamOffsetTest_TestStreamOffsetAfterConsuming);
  TEST('SyntaxStreamOffsetTest', 'TestStreamOffsetAfterConsuming',
    SyntaxStreamOffsetTest_TestStreamOffsetAfterConsuming);
  TEST('CSSSyntaxDefinitionTest', 'ConsumeSingleType', CSSSyntaxDefinitionTest_ConsumeSingleType);
  TEST('CSSSyntaxDefinitionTest', 'ConsumeSingleTypeWithPlusMultiplier',
    CSSSyntaxDefinitionTest_ConsumeSingleTypeWithPlusMultiplier);
  TEST('CSSSyntaxDefinitionTest', 'ConsumeSingleTypeWithHashMultiplier',
    CSSSyntaxDefinitionTest_ConsumeSingleTypeWithHashMultiplier);
  TEST('CSSSyntaxDefinitionTest', 'ConsumeIdentType', CSSSyntaxDefinitionTest_ConsumeIdentType);
  TEST('CSSSyntaxDefinitionTest', 'ConsumeMultipleTypes', CSSSyntaxDefinitionTest_ConsumeMultipleTypes);
  TEST('ComponentTest', 'All', ComponentTest_All);
  TEST('CSSSyntaxDefinitionTest', 'Parse', CSSSyntaxDefinitionTest_Parse);
  TEST('CSSAttrTypeTest', 'Consume', CSSAttrTypeTest_Consume);
  TEST('SyntaxTest', 'ConsumeSyntaxType', SyntaxTest_ConsumeSyntaxType);
  TEST('DimensionUnitTypeTest', 'ParseDimensionUnitType', DimensionUnitTypeTest_ParseDimensionUnitType);
  TEST('CSSPropertyParserTest', 'PlacesAndImportant', CSSPropertyParserTest_PlacesAndImportant);
  TEST('CSSVariableDataTest', 'Features', CSSVariableDataTest_Features);
end;

end.
