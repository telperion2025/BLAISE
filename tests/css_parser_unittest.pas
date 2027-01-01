{ css_parser_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/parser/css_parser_impl_test.cc, parser/css_supports_parser_test.cc,
  css_syntax_string_parser_test.cc, container_query_test.cc,
  css_property_value_set_test.cc and property_registration_test.cc, with
  tests written for BLAISE of rules that those have no test for.
  Copyright 2014-2023 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here: rules are compared as text, see Dump.

  Left out: the tests of where a rule is in the text, which is for the tools of
  developers; those of what is inside @font-palette-values,
  @font-feature-values and @function, which is not kept yet; those of
  features that are off in this version, such as @custom-media; those that
  match a page or change rules, which come with the styles and with scripts. }
unit css_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.atomic_string, blink.css_property_names, blink.css_parser_mode, blink.css_parser_context,
  blink.css_syntax_definition, blink.css_tokenizer, blink.css_variable_parser,
  blink.css_value, blink.css_property_value, blink.css_property_value_set, blink.css_selector, blink.container_query,
  blink.style_rule, blink.css_parser, blink.css_unparsed_values, media_query_unittest;

const
  { conditions of @supports: true, not true, and not readable }
  kSupportsSupported: array[0..19] of UnicodeString = (
    'not (asdf:red)', '(color:red) and (color:green)', '(color:red) and (color:green) and (not (asdf:color))',
    '(color:red) or (color:asdf)', '(color:asdf) or (color:green)', '(color:red) or (color:green) or (asdf:color)',
    '(color:asdf) or (color:ghjk) or (not (asdf:color))', '(color:red)', '(not (asdf:red))',
    '(( (color:gjhk) or (color:red) ))', '(( ((color:gjhk)) or (color:blue) ))', '(color:red)and (color:green)',
    '(color:red)or (color:green)', 'selector(div)or (color:green)', 'selector(div)and (color:green)', '(--x:red)',
    '(--x:red) and (color:green)', '(--x:red) or (color:asdf)', 'not ((color:gjhk) or (color:asdf))',
    '(display: none) and ( (display: none) )');
  kSupportsUnsupported: array[0..13] of UnicodeString = (
    '(not (color:red))', '(color:red) and (asdf:green)', '(asdf:red) and (asdf:green)',
    '(color:red) and (color:green) and (asdf:color)', '(asdf:red) or (asdf:green)',
    '(color:asdf1) or (color:asdf2) or (asdf:asdf2)', '(color:asdf)', 'asdf(1)', 'asdf()',
    '(not ( (color:gjhk) or (color:red) ))', '(not ( ((color:gjhk)) or (color:blue) ))', 'test(1)',
    '(color:ghjk) or (color:asdf)', '(color:ghjk) or asdf(1)');
  kSupportsParseFailure: array[0..14] of UnicodeString = (
    'nay (color:red)', '(not (color:red)])', '(color]asdf)', '#test', 'test', '', ')', 'color:red)', 'color:red',
    'asdf', '(display: none) and (display: block) or (display: inline)',
    'not (display: deadbeef) and (display: block)', '(margin: 0) and (display: inline) or (width:1em)',
    '(left:0) and(top:0)', '(left:0) or(top:0)');
  { selectors that are known, and those that are not }
  kSelectorGood: array[0..21] of UnicodeString = (
    'selector(*)', 'selector(*:hover)', 'selector(:hover)', 'selector(::before)', 'selector(div)', 'selector(div',
    'selector(.a)', 'selector(#a)', 'selector(div.a)', 'selector(div a)', 'selector(a > div)', 'selector(a ~ div)',
    'selector(a + div)', 'selector(*|a)', 'selector(a + div#test)', 'selector(a + div#test::before)',
    'selector(a.cls:hover)', 'selector(a.cls::before)', 'selector(div::-webkit-clear-button)', 'selector(:is(.a))',
    'selector(:where(.a))', 'selector(:has(.a))');
  kSelectorBad: array[0..39] of UnicodeString = (
    'selector(div::-webkit-asdf)', 'selector(a + div::-webkit-asdf)', 'selector(div.cls::-webkit-asdf)',
    'selector(div.~cls)', 'selector(div. ~cls)', 'selector(div .~ cls)', 'selector(div$ cls)', 'selector(div $cls)',
    'selector(div $ cls)', 'selector(unknown|a)', 'selector(a::asdf)', 'selector(a:asdf)', 'selector(a, body)',
    'selector(*:asdf)', 'selector(*::asdf)', 'selector(:asdf)', 'selector(::asdf)', 'selector(:is())',
    'selector(:where())', 'selector(:not())', 'selector(:is(:foo))', 'selector(:is(:has(:foo)))',
    'selector(:where(:foo))', 'selector(:where(:has(:foo)))', 'selector(:has(:foo))', 'selector(:has(:is(:foo)))',
    'selector(:has(.a, :is(:foo)))', 'selector(:has(.a, .b, :is(:foo)))', 'selector(:is(.a, :foo))',
    'selector(:where(.a, :foo))', 'selector(:has(.a, :foo))', 'selector(:has(.a, .b, :foo))',
    'selector(:has(:has(.a)))', 'selector(:has(:is(:has(.a))))', 'selector(:has(:is(:has(.a), .b)))',
    'selector(:has(.a, :has(.b)))', 'selector(:has(.a, .b, :has(.c)))', 'selector(:host(:is(:foo)))',
    'selector(:host(:has(.a)))', 'selector(::part(foo):has(.a)))');
  { declarations that a browser knows, and those that it does not }
  kDeclarationGood: array[0..9] of UnicodeString = (
    '(color:red)', '(color:    red)', '(color   : red)', '(color   :red)', '( color:red )', '(--x:red)',
    '(--x:'#9'red) ', '(--x:'#9'red) '#9' ', '(color:green !important)', '(color:red');
  kDeclarationBad: array[0..5] of UnicodeString = (
    '(color:asdf)', '(asdf)', '(color)', '(color:)', '(', '()');
  { could mean something one day, or could never be right }
  kEnclosedGood: array[0..9] of UnicodeString = (
    '(asdf)', '( asdf )', '(3)', 'max(1, 2)', 'asdf(1, 2)', 'asdf(1, 2)'#9, '()', '( )', '(as;df)', '(as ! df)');
  kEnclosedBad: array[0..3] of UnicodeString = (
    '(asdf})', '(asd]f)', '("as'#10'df")', '(url(as''df))');
  { rules for a box of a certain size, and those that are wrong or ask for
    something else }
  kContainerGood: array[0..10] of UnicodeString = (
    '@container (width) {}', '@container (min-width: 0px) {}', '@container (max-width: 0px) {}',
    '@container (height) {}', '@container (min-height: 0px) {}', '@container (max-height: 0px) {}',
    '@container (aspect-ratio) {}', '@container (min-aspect-ratio: 1/2) {}', '@container (max-aspect-ratio: 1/2) {}',
    '@container (orientation: portrait) {}', '@container test_name (orientation: portrait) {}');
  kContainerBad: array[0..13] of UnicodeString = (
    '@container 100px {}', '@container calc(1) {}', '@container {}', '@container (min-width: 300px) nonsense {}',
    '@container size(width) {}', '@container (color) {}', '@container test_name (color) {}',
    '@container (color-index) {}', '@container (color-index >= 1) {}', '@container (grid) {}',
    '@container (resolution: 150dpi) {}', '@container (resolution: calc(6x / 3)) {}', '@container size(width) {}',
    '@container test_name size(width) {}');
  { these are written back just as they were }
  kContainerSame: array[0..11] of UnicodeString = (
    '(min-width: 300px)', '(max-width: 500px)', '(not (max-width: 500px))',
    '((max-width: 500px) and (max-height: 500px))', '((max-width: 500px) or (max-height: 500px))', '(width < 300px)',
    'somename not (width)', '(width) and (height)', '(width) or (height)', 'test_name (width) or (height)',
    'test_name ((max-width: 500px) or (max-height: 500px))', 'test_name');
  { kinds of values for @property that are written wrongly }
  kSyntaxBad: array[0..35] of UnicodeString = (
    '< length>', '<length >', '<'#9'length >', '<', '>', '<>', '< >', '<length', '<\61>', ' <\61> ', '<unsupported>',
    '<lengths>', '-foo', '007', 'initial', 'inherit', 'unset', 'default', 'revert', '|<color>', #12'|  <color>',
    'a||b', 'a|  |b', 'a|'#9'|b', '|', 'foo|', 'foo||', '<length>*', '<length>?', '<length> +', '<color>'#9'#',
    'foo #', 'foo{4}', '<length>+#', '<transform-list>#', '<transform-list>+');

{ the rules of a modern page }
function StandardContext: TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
end;

{ each declaration as name:value, with a ! if it is important }
function PropertiesText(Properties: TCSSPropertyValueSet): UnicodeString;
var
  I: SizeInt;
  Item: TCSSPropertyValue;
begin
  Result := '';
  for I := 0 to Properties.Count - 1 do
  begin
    Item := Properties[I];
    if Item.ID = TCSSPropertyID.kVariable then Result := Result + UnicodeString(Item.CustomName)
    else Result := Result + GetCSSPropertyName(Item.ID);
    Result := Result + ':' + Item.Value.CssText;
    if Item.IsImportant then Result := Result + '!';
    Result := Result + ';';
  end;
end;

{ the beginning of the rule, then in square brackets its declarations, then the rules in it. Declarations without
  a rule of their own are such with nothing before the bracket }
function Dump(Rule: TStyleRuleBase): UnicodeString;
var
  Children: TStyleRules;
  Child: TStyleRuleBase;
begin
  if Rule = nil then Exit('nil');
  Children := nil;
  if Rule is TStyleRuleNestedDeclarations then
    Exit('[' + PropertiesText(TStyleRuleNestedDeclarations(Rule).InnerRule.Properties) + ']');
  Result := Rule.PreludeText + '[';
  if Rule is TStyleRule then
  begin
    Result := Result + PropertiesText(TStyleRule(Rule).Properties);
    Children := TStyleRule(Rule).ChildRules;
  end
  else if Rule is TStyleRuleGroup then Children := TStyleRuleGroup(Rule).ChildRules
  else if Rule is TStyleRuleWithDescriptors then
    Result := Result + PropertiesText(TStyleRuleWithDescriptors(Rule).Properties);
  for Child in Children do Result := Result + Dump(Child);
  Result := Result + ']';
end;

{ all rules of a sheet, one after the other }
function DumpSheet(const Text: UnicodeString): UnicodeString;
var
  Sheet: TStyleSheetContents;
  I: SizeInt;
begin
  Sheet := TStyleSheetContents.Create(StandardContext);
  ParseStyleSheet(Text, Sheet);
  Result := '';
  for I := 0 to Sheet.RuleCount - 1 do Result := Result + Dump(Sheet[I]);
end;

function DumpRule(const Text: UnicodeString): UnicodeString;
begin
  Result := Dump(ParseRule(Text, StandardContext));
end;

{ rules within a rule, with & for the element of the outer one }
procedure CSSParserImplTest_Nesting;
begin
  EXPECT_EQ('.element[color:green;&.other[color:red;margin-left:10px;]]',
    DumpSheet('.element { color: green; &.other { color: red; margin-left: 10px; }}'));
  EXPECT_EQ('.element[color:green;.outer &[color:red;]]',
    DumpSheet('.element { color: green;  .outer & { color: red; }}'));
  EXPECT_EQ('.element[color:green;& .outer, & .outer2[color:red;]]',
    DumpSheet('.element { color: green; .outer, .outer2 { color: red; }}'));
  EXPECT_EQ('.element[color:green;& > .inner[color:red;]]',
    DumpSheet('.element { color: green; > .inner { color: red; }}'));
  EXPECT_EQ('&.element[color:orchid;]', DumpSheet('&.element { color: orchid; }'));
  EXPECT_EQ('div[& p:hover[]]', DumpSheet('div { p:hover { } }'));
  { declarations after a rule }
  EXPECT_EQ('div[color:red;& p[][color:blue;]]', DumpSheet('div { color: red; p { } color: blue }'));
end;

{ the first declaration is broken, but the next ones must not be lost }
procedure CSSParserImplTest_ErrorRecoveryEatsOnlyFirstDeclaration;
begin
  EXPECT_EQ('.element[background-color:plum;accent-color:hotpink;]',
    DumpSheet('.element {: color: orchid; background-color: plum; accent-color: hotpink; }'));
end;

{ an empty selector once made the browser crash }
procedure CSSParserImplTest_NestedEmptySelectorCrash;
begin
  EXPECT_EQ('y[& :is()[]]', DumpSheet('y{ :is() {} }'));
end;

{ declarations that stand directly in the @media belong to the outer rule }
procedure CSSParserImplTest_NestedRulesInsideMediaQueries;
begin
  EXPECT_EQ('.element[color:green;@media (width < 1000px)[[color:navy;font-size:12px;]& + #foo[color:red;]]]',
    DumpSheet('.element { color: green; @media (width < 1000px) { color: navy; font-size: 12px; ' +
    '& + #foo { color: red; } } }'));
end;

{ a value that is kept as text, with or without !important at its end }
procedure CSSParserImplTest_ConsumeUnparsedDeclaration;
type
  TCase = record
    Input, Output: UnicodeString;
    IsImportant: Boolean;
  end;
const
  kError = 'error';
  kCases: array[0..11] of TCase = (
    (Input: ''; Output: ''; IsImportant: False), (Input: '!important'; Output: ''; IsImportant: True),
    (Input: ' !important'; Output: ''; IsImportant: True), (Input: '!'; Output: kError; IsImportant: False),
    (Input: '1px'; Output: '1px'; IsImportant: False), (Input: '2px!important'; Output: '2px'; IsImportant: True),
    (Input: '3px !important'; Output: '3px'; IsImportant: True),
    (Input: '4px ! important'; Output: '4px'; IsImportant: True),
    (Input: '5px !important '; Output: '5px'; IsImportant: True),
    (Input: '6px !!important'; Output: kError; IsImportant: True),
    (Input: '7px !important !important'; Output: kError; IsImportant: True),
    (Input: '8px important'; Output: '8px important'; IsImportant: False));
var
  Test: TCase;
  Stream: TCSSParserTokenStream;
  Data: TCSSVariableData;
  IsImportant: Boolean;
begin
  { with nil the text could not be read }
  for Test in kCases do
  begin
    Stream.Init(Test.Input);
    Data := ConsumeUnparsedDeclaration(Stream, StandardContext, [TUnparsedOption.kAllowImportant,
      TUnparsedOption.kRestricted], IsImportant);
    if Data = nil then EXPECT_EQ(Test.Output, UnicodeString(kError), Test.Input)
    else
    begin
      EXPECT_EQ(Test.Output, Data.Text, Test.Input);
      EXPECT_EQ(Test.IsImportant, IsImportant, Test.Input);
    end;
  end;
end;

{ names of layers that are wrong, which makes the whole rule wrong }
procedure CSSParserImplTest_InvalidLayerRules;
const
  kCases: array[0..12] of UnicodeString = (
    '@layer foo, bar { }', '@layer ;', '@layer foo, , bar;', '@layer foo.bar. { }', '@layer foo.bar.;',
    '@layer .foo.bar { }', '@layer .foo.bar;', '@layer foo. bar { }', '@layer foo. bar;', '@layer foo bar { }',
    '@layer foo bar;', '@layer foo/bar { }', '@layer foo/bar;');
var Text: UnicodeString;
begin
  for Text in kCases do EXPECT_EQ('nil', DumpRule(Text), Text);
end;

{ layers with a block, and those that only fix the order }
procedure CSSParserImplTest_LayerRules;
var
  Block: TStyleRuleLayerBlock;
  Statement: TStyleRuleLayerStatement;
begin
  EXPECT_EQ('@layer foo[]', DumpRule('@layer foo { }'));
  Block := ParseRule('@layer { }', StandardContext) as TStyleRuleLayerBlock;
  { no name is one empty name }
  EXPECT_EQ(1, Length(Block.Name));
  EXPECT_TRUE(Block.Name[0].IsEmpty);
  Block := ParseRule('@layer foo.bar { }', StandardContext) as TStyleRuleLayerBlock;
  EXPECT_EQ(2, Length(Block.Name));
  EXPECT_EQ('foo', UnicodeString(Block.Name[0]));
  EXPECT_EQ('bar', UnicodeString(Block.Name[1]));
  EXPECT_EQ('@layer foo[]', DumpRule('@layer foo;'));
  EXPECT_EQ('@layer foo, bar[]', DumpRule('@layer foo, bar;'));
  Statement := ParseRule('@layer foo, bar.baz;', StandardContext) as TStyleRuleLayerStatement;
  { two layers, of which the second has a name in two parts }
  EXPECT_EQ(2, Length(Statement.Names));
  EXPECT_EQ(1, Length(Statement.Names[0]));
  EXPECT_EQ(2, Length(Statement.Names[1]));
  EXPECT_EQ('baz', UnicodeString(Statement.Names[1][1]));
  EXPECT_EQ('@layer foo[@layer bar[]]', DumpRule('@layer foo { @layer bar { } }'));
  EXPECT_EQ('@layer foo[@layer bar, baz[]]', DumpRule('@layer foo { @layer bar, baz; }'));
  EXPECT_EQ('@layer[@layer foo[]@layer bar[]]', DumpRule('@layer { @layer foo; @layer bar { } }'));
end;

procedure CSSParserImplTest_LayeredImportRules;

  { none, or the layer, and then the media queries }
  function Layer(const Text: UnicodeString): UnicodeString;
  var Rule: TStyleRuleImport;
  begin
    Rule := ParseRule('@import url(foo.css) ' + Text + ';', StandardContext) as TStyleRuleImport;
    if Rule.Layer = nil then Exit('none');
    Result := '[' + LayerNameText(Rule.Layer) + ']' + Rule.MediaQueries.MediaText;
  end;

begin
  { an empty name between the brackets is a layer without a name }
  EXPECT_EQ('[]', Layer('layer'));
  EXPECT_EQ('[bar]', Layer('layer(bar)'));
  EXPECT_EQ('[bar.baz]', Layer('layer(bar.baz)'));
  EXPECT_EQ('none', Layer('layer()'));
  EXPECT_EQ('none', Layer('layer(bar, baz)'));
  EXPECT_EQ('none', Layer('layer(bar.baz.)'));
  { what cannot be read as a layer is read as a media query }
  EXPECT_EQ('[]not all', Layer('layer layer'));
  EXPECT_EQ('[]layer(bar)', Layer('layer layer(bar)'));
  EXPECT_EQ('[bar]not all', Layer('layer(bar) layer'));
end;

{ a sheet that is only loaded if the browser can do something }
procedure CSSParserImplTest_ImportRulesWithSupports;

  function Import(const Text: UnicodeString): TStyleRuleImport;
  begin
    Result := ParseRule('@import url(foo.css) ' + Text + ';', StandardContext) as TStyleRuleImport;
  end;

begin
  EXPECT_TRUE(Import('layer(bar.baz) supports(display: block)').IsSupported);
  EXPECT_TRUE(Import('supports(display: block)').IsSupported);
  EXPECT_TRUE(Import('  supports((display: block) and (color: green))').IsSupported);
  EXPECT_FALSE(Import('supports((foo: bar) and (color: green))').IsSupported);
  { an empty condition makes the whole rule wrong }
  EXPECT_TRUE(Import('supports())') = nil);
  EXPECT_TRUE(Import('supports(color: green) (width >= 0px)').IsSupported);
  EXPECT_EQ('(width >= 0px)', Import('supports(color: green) (width >= 0px)').MediaQueries.MediaText);
end;

{ @import and @namespace count only near the top, and only layers may come
  before them }
procedure CSSParserImplTest_OrderOfRules;
begin
  EXPECT_EQ('@layer foo[]@import url("bar.css") layer(bar)[]@namespace url("http://www.w3.org/1999/xhtml")[]' +
    '@layer baz[]@layer qux[]', DumpSheet('@layer foo; @import url(bar.css) layer(bar); ' +
    '@namespace url(http://www.w3.org/1999/xhtml); @layer baz; @layer qux { }'));
  EXPECT_EQ('@layer foo[]@import url("bar.css") layer(bar)[]@layer baz[]',
    DumpSheet('@layer foo; @import url(bar.css) layer(bar); @layer baz; @import url(qux.css);'));
  EXPECT_EQ('@layer foo[]@import url("bar.css") layer(bar)[]@layer baz[]',
    DumpSheet('@layer foo; @import url(bar.css) layer(bar); @layer baz; ' +
    '@namespace url(http://www.w3.org/1999/xhtml);'));
  EXPECT_EQ('.element[color:green;]@layer foo, bar[]', DumpSheet('.element { color: green; } @layer foo, bar;'));
end;

{ --x:hover could be the name of a variable or of an element }
procedure CSSParserImplTest_CustomPropertyAmbiguity;
begin
  { not a rule, though it has a block }
  EXPECT_EQ('p[]', DumpSheet('--x:hover { } p {}'));
  EXPECT_EQ('div[--x:hover { };color:red;]', DumpSheet('div { --x:hover { }; color: red }'));
end;

{ the rule outside is needed to know what & means }
procedure CSSParserImplTest_ParseNestedRule;
var Outer: TStyleRule;
begin
  Outer := ParseRule('.a{}', StandardContext) as TStyleRule;
  EXPECT_TRUE(Outer <> nil);
  EXPECT_EQ('&[]', Dump(ParseRule('&{}', StandardContext, nil, TCSSNestingType.kNesting, Outer)));
  EXPECT_TRUE((ParseRule('&{}', StandardContext, nil, TCSSNestingType.kNesting, Outer) as TStyleRule).
    FirstSelector.ParentRule = Outer);
end;

{ the other rules that start with an @ }
procedure CSSParserImplTest_OtherRules;
begin
  EXPECT_EQ('@keyframes a[0%[left:0px;]50%, 100%[left:1px;]]',
    { more than 100% is left out }
    DumpRule('@keyframes a { from { left: 0 } 50%, to { left: 1px } 101% { left: 2px } }'));
  { !important is not for a key frame }
  EXPECT_EQ('@keyframes a[0%[left:0px;]]', DumpRule('@keyframes a { 0% { left: 0; top: 0 !important } }'));
  { this name has another meaning }
  EXPECT_EQ('nil', DumpRule('@keyframes none { }'));
  EXPECT_EQ('@counter-style a[symbols:"x" "y";]', DumpRule('@counter-style a { symbols: "x" "y" }'));
  { the browser's own style cannot be changed }
  EXPECT_EQ('nil', DumpRule('@counter-style decimal { symbols: "x" }'));
  { what is no part of a font is left out }
  EXPECT_EQ('@font-face[font-family:a;src:url("b.woff") format("woff");unicode-range:U+30-3F;]',
    DumpRule('@font-face { font-family: a; src: url(b.woff) format(woff); unicode-range: U+3?; color: red }'));
  EXPECT_EQ('@scope (.a) to (.b)[p[color:red;]]', DumpRule('@scope (.a) to (.b) { p { color: red } }'));
  EXPECT_EQ('@starting-style[p[]]', DumpRule('@starting-style { p { } }'));
  EXPECT_EQ('p[]', DumpSheet('@unknown a { p {} } @unknown; @charset "x"; p {}'));
  { a namespace that is not known makes the rule wrong }
  EXPECT_EQ('@namespace a url("b")[]a|p[]', DumpSheet('@namespace a "b"; a|p {} c|p {}'));
end;

{ the three lists from above, as rules in a sheet }
procedure CSSSupportsParserTest_AtSupportsCondition;

  procedure Check(const Cases: array of UnicodeString; const Expected: UnicodeString);
  var
    Text, Got: UnicodeString;
    Rule: TStyleRuleBase;
  begin
    for Text in Cases do
    begin
      Rule := ParseRule('@supports ' + Text + ' {}', StandardContext);
      if Rule = nil then Got := 'wrong'
      else if (Rule as TStyleRuleSupports).ConditionIsSupported then Got := 'yes'
      else Got := 'no';
      EXPECT_EQ(Expected, Got, Text);
    end;
  end;

begin
  Check(kSupportsSupported, 'yes');
  Check(kSupportsUnsupported, 'no');
  Check(kSupportsParseFailure, 'wrong');
  { right, but in no way that we know }
  Check(kEnclosedGood, 'no');
  Check(kEnclosedBad, 'wrong');
end;

{ the same as a script asks for it }
procedure CSSSupportsParserTest_WindowCSSSupportsCondition;

  procedure Check(const Cases: array of UnicodeString; Expected: Boolean);
  var Text: UnicodeString;
  begin
    for Text in Cases do EXPECT_EQ(Expected, ParseSupportsCondition(Text, StandardContext), Text);
  end;

begin
  Check(kSelectorGood, True);
  Check(kSelectorBad, False);
  Check(kDeclarationGood, True);
  Check(kDeclarationBad, False);
  Check(kSupportsSupported, True);
  Check(kSupportsUnsupported, False);
  { a script may leave the outermost parentheses out, but it has to add them itself }
  EXPECT_FALSE(ParseSupportsCondition('color:red', StandardContext));
end;

{ * stands for any value at all }
procedure CSSSyntaxStringParserTest_UniversalDescriptor;
const kCases: array[0..4] of UnicodeString = ('*', ' * ', #13'*'#13#10, #12'*'#12, ' '#10#9#13#12'*');
var
  Text: UnicodeString;
  Syntax: TCSSSyntaxDefinition;
begin
  for Text in kCases do
  begin
    EXPECT_TRUE(TCSSSyntaxDefinition.ParseText(Text, Syntax));
    EXPECT_TRUE(Syntax.IsUniversal);
    EXPECT_TRUE(Syntax = TCSSSyntaxDefinition.Universal);
  end;
end;

{ which kinds of values there are, and how they are written }
procedure CSSSyntaxStringParserTest_Components;

  { each with a letter for how often it may come }
  procedure Check(const Text, Expected: UnicodeString);
  const kRepeats: array[TCSSSyntaxRepeat] of UnicodeString = ('', '+', '#');
  var
    Syntax: TCSSSyntaxDefinition;
    Component: TCSSSyntaxComponent;
    Got, Name: UnicodeString;
  begin
    Got := '';
    if not TCSSSyntaxDefinition.ParseText(Text, Syntax) then Got := 'wrong'
    else
      for Component in Syntax.Components do
      begin
        if Component.SyntaxType = TCSSSyntaxType.kIdent then Name := '"' + Component.Ident + '"'
        else Str(Component.SyntaxType, Name);
        if Got <> '' then Got := Got + ' ';
        Got := Got + Name + kRepeats[Component.Repeat_];
      end;
    EXPECT_EQ(Expected, Got, Text);
  end;

var Text: UnicodeString;
begin
  { one kind each }
  Check('<length>', 'kLength');
  Check('<number>', 'kNumber');
  Check('<percentage>', 'kPercentage');
  Check('<length-percentage>', 'kLengthPercentage');
  Check('<color>', 'kColor');
  Check('<image>', 'kImage');
  Check('<url>', 'kUrl');
  Check('<integer>', 'kInteger');
  Check('<angle>', 'kAngle');
  Check('<time>', 'kTime');
  Check('<resolution>', 'kResolution');
  Check('<transform-function>', 'kTransformFunction');
  Check('<transform-list>', 'kTransformList');
  Check('<custom-ident>', 'kCustomIdent');
  { spaces around it do not matter }
  Check(' <number>', 'kNumber');
  Check(#13#10'<number>', 'kNumber');
  Check('  '#9' <number>', 'kNumber');
  Check('<number> ', 'kNumber');
  Check('<number>'#10, 'kNumber');
  Check('<number>'#13#10, 'kNumber');
  Check(#12'<number>'#12, 'kNumber');
  { a word that stands for itself }
  Check('foo', '"foo"');
  Check(' foo', '"foo"');
  Check('foo ', '"foo"');
  Check(#9#13'foo ', '"foo"');
  Check('_foo ', '"_foo"');
  Check('foo-bar', '"foo-bar"');
  { letters that are written as numbers }
  Check('\61 b\63', '"abc"');
  Check('\61z\63', '"azc"');
  { one of several }
  Check('<length> | <color>', 'kLength kColor');
  Check('<integer> | foo | <color>', 'kInteger "foo" kColor');
  Check('a|\62|c', '"a" "b" "c"');
  Check('<length>|<color>', 'kLength kColor');
  Check('a|<color>|b', '"a" kColor "b"');
  Check('a'#9#10'|  <color>'#13#10'  |  b ', '"a" kColor "b"');
  { + is a list with spaces, and # one with commas }
  Check('<length>+', 'kLength+');
  Check('<color>#', 'kColor#');
  Check('foo#', '"foo"#');
  Check('<length>+ | <color>#', 'kLength+ kColor#');
  Check('<length>+ | <color> | foo#', 'kLength+ kColor "foo"#');
  for Text in kSyntaxBad do Check(Text, 'wrong');
end;

{ conditions about the size of the box around an element }
procedure ContainerQueryTest_PreludeParsing;

  { nil if it is wrong, or if part of it is not known }
  function Parse(const Text: UnicodeString): UnicodeString;
  var
    Rule: TStyleRuleBase;
    Query: TContainerQuery;
  begin
    Rule := ParseRule(Text, StandardContext);
    if Rule = nil then Exit('nil');
    for Query in (Rule as TStyleRuleContainer).Queries do
      if (Query.Query <> nil) and not IsKnown(Query.Query) then Exit('nil');
    Result := Rule.PreludeText;
  end;

var Text: UnicodeString;
begin
  for Text in kContainerSame do EXPECT_EQ('@container ' + Text, Parse('@container ' + Text + ' {}'), Text);
  for Text in kContainerGood do EXPECT_TRUE(Parse(Text) <> 'nil', Text);
  for Text in kContainerBad do EXPECT_EQ('nil', Parse(Text), Text);
  EXPECT_EQ('@container a, b (width > 1px)[]', DumpRule('@container a, b (width > 1px) {}'));
end;

{ the rules within it are read as usual }
procedure ContainerQueryTest_RuleParsing;
begin
  EXPECT_EQ('@container test_name (min-width: 100px)[div[width:100px;]span[height:100px;]]',
    DumpRule('@container test_name (min-width: 100px) { div { width: 100px; } span { height: 100px; } }'));
end;

{ a later declaration replaces an earlier one, and goes to the end }
procedure CSSPropertyValueSetTest_Properties;
var
  Style: TCSSPropertyValueSet;
begin
  Style := ParseInlineStyle('color: red; --x:foo; --y:foo; margin: 1px; margin-top: 2px; --x: bar', StandardContext);
  EXPECT_EQ('color:red;--y:foo;margin-right:1px;margin-bottom:1px;margin-left:1px;margin-top:2px;--x:bar;',
    PropertiesText(Style));
  EXPECT_EQ(6, Style.FindPropertyIndex(TAtomicString.Create('--x')));
  EXPECT_EQ(-1, Style.FindPropertyIndex(TAtomicString.Create('--z')));
  EXPECT_EQ('2px', Style.GetPropertyCSSValue(TCSSPropertyID.kMarginTop).CssText);
  EXPECT_TRUE(Style.GetPropertyCSSValue(TCSSPropertyID.kPaddingTop) = nil);
  { the one with !important stays, and so does its place }
  Style := ParseInlineStyle('color: red !important; top: 0; color: blue', StandardContext);
  EXPECT_EQ('red', Style.GetPropertyCSSValue(TCSSPropertyID.kColor).CssText);
  EXPECT_EQ(2, Style.Count);
end;

{ src belongs to a font, not to an element }
procedure CSSPropertyParserTest_DropFontfaceDescriptor;
begin
  EXPECT_EQ('', PropertiesText(ParseInlineStyle('src: url(blah)', StandardContext)));
  EXPECT_EQ('', PropertiesText(ParseInlineStyle('src: inherit', StandardContext)));
  EXPECT_EQ('', PropertiesText(ParseInlineStyle('src: var(--dummy)', StandardContext)));
end;

{ the first value must be known without looking at anything else }
procedure PropertyRegistrationTest_VarInInitialValue;

  function Declare(const Syntax, Initial: UnicodeString): Boolean;
  begin
    Result := ParseRule('@property --a { syntax: "' + Syntax + '"; initial-value: ' + Initial +
      '; inherits: false }', StandardContext) <> nil;
  end;

begin
  EXPECT_TRUE(Declare('<length>', '0px'));
  EXPECT_FALSE(Declare('<length>', 'var(--x)'));
  EXPECT_FALSE(Declare('<length>', '1em'));
  EXPECT_TRUE(Declare('*', '0px'));
  EXPECT_FALSE(Declare('*', 'var(--x)'));
end;

procedure RegisterTests;
begin
  TEST('CSSParserImplTest', 'Nesting', CSSParserImplTest_Nesting);
  TEST('CSSParserImplTest', 'ErrorRecoveryEatsOnlyFirstDeclaration',
    CSSParserImplTest_ErrorRecoveryEatsOnlyFirstDeclaration);
  TEST('CSSParserImplTest', 'NestedEmptySelectorCrash', CSSParserImplTest_NestedEmptySelectorCrash);
  TEST('CSSParserImplTest', 'NestedRulesInsideMediaQueries', CSSParserImplTest_NestedRulesInsideMediaQueries);
  TEST('CSSParserImplTest', 'ConsumeUnparsedDeclaration', CSSParserImplTest_ConsumeUnparsedDeclaration);
  TEST('CSSParserImplTest', 'InvalidLayerRules', CSSParserImplTest_InvalidLayerRules);
  TEST('CSSParserImplTest', 'LayerRules', CSSParserImplTest_LayerRules);
  TEST('CSSParserImplTest', 'LayeredImportRules', CSSParserImplTest_LayeredImportRules);
  TEST('CSSParserImplTest', 'ImportRulesWithSupports', CSSParserImplTest_ImportRulesWithSupports);
  TEST('CSSParserImplTest', 'OrderOfRules', CSSParserImplTest_OrderOfRules);
  TEST('CSSParserImplTest', 'CustomPropertyAmbiguity', CSSParserImplTest_CustomPropertyAmbiguity);
  TEST('CSSParserImplTest', 'ParseNestedRule', CSSParserImplTest_ParseNestedRule);
  TEST('CSSParserImplTest', 'OtherRules', CSSParserImplTest_OtherRules);
  TEST('CSSSupportsParserTest', 'AtSupportsCondition', CSSSupportsParserTest_AtSupportsCondition);
  TEST('CSSSupportsParserTest', 'WindowCSSSupportsCondition', CSSSupportsParserTest_WindowCSSSupportsCondition);
  TEST('CSSSyntaxStringParserTest', 'UniversalDescriptor', CSSSyntaxStringParserTest_UniversalDescriptor);
  TEST('CSSSyntaxStringParserTest', 'Components', CSSSyntaxStringParserTest_Components);
  TEST('ContainerQueryTest', 'PreludeParsing', ContainerQueryTest_PreludeParsing);
  TEST('ContainerQueryTest', 'RuleParsing', ContainerQueryTest_RuleParsing);
  TEST('CSSPropertyValueSetTest', 'Properties', CSSPropertyValueSetTest_Properties);
  TEST('CSSPropertyParserTest', 'DropFontfaceDescriptor', CSSPropertyParserTest_DropFontfaceDescriptor);
  TEST('PropertyRegistrationTest', 'VarInInitialValue', PropertyRegistrationTest_VarInInitialValue);
end;

end.
