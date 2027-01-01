{ style_cascade_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/resolver/style_cascade_test.cc. Copyright 2019-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Left out are the tests of animations and transitions, of anchors, of
  @function, of var() in the name for attr() (switched off in Chromium 150), of env() (no names are known yet), of the colours of visited links,
  of text-size-adjust on phones, and those that look at the insides of the
  cascade. }
unit style_cascade_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.heap, blink.vector, blink.atomic_string, blink.string_view, blink.qualified_name, blink.dom,
  blink.html_document_parser, blink.css_property_names, blink.css_parser_mode,
  blink.css_parser_context, blink.css_parser, blink.css_syntax_definition, blink.css_unparsed_values, blink.css_value,
  blink.css_primitive_value, blink.media_values, blink.media_query_evaluator, blink.computed_style_constants,
  blink.computed_style, blink.property_registration, blink.cascade_layer, blink.element_rule_collector,
  blink.style_resolver_state, blink.style_builder, blink.style_cascade, blink.computed_style_text;

type
  { a cascade whose declarations come from the test }
  TTestCascade = class
  private
    FCascade: TStyleCascade;
    FState: TStyleResolverState;
    FElement: TElement;
    FParent, FStyle: TComputedStyle;
  public
    constructor Create(Element: TElement; Parent: TComputedStyle);
    destructor Destroy; override;
    procedure Add(const Block: UnicodeString; Origin: TCascadeOrigin = TCascadeOrigin.kAuthor; LayerOrder: Word =
      kImplicitOuterLayerOrder; IsInlineStyle: Boolean = False);
    procedure Apply;
    procedure Reset;
    function ComputedValue(const Name: UnicodeString): UnicodeString;
    property State: TStyleResolverState read FState;
    property Style: TComputedStyle read FStyle;
  end;

{ all of a test share the page }
var
  Settings: TStyleSettings;
  TestDocument: TDocument;
  RootStyle: TComputedStyle;
  Cascades: array of TTestCascade;

{ frees the cascades of the test before }
procedure FinishTest;
var Cascade: TTestCascade;
begin
  for Cascade in Cascades do Cascade.Free;
  Cascades := nil;
end;

function FindElement(const Id: UnicodeString): TElement;
begin
  Result := NextElement(TestDocument);
  while (Result <> nil) and (Result.IdForStyleResolution <> TAtomicString.Create(Id)) do Result := NextElement(Result);
end;

{ makes a new page, but keeps the properties that were registered }
procedure SetBody(const Html: UnicodeString);
var
  Registry: TPropertyRegistry;
  Data: TMediaValuesData;
begin
  Registry := Settings.Registry;
  TestDocument := ParseHTMLDocument('<!DOCTYPE html><body>' + Html);
  Settings := TStyleSettings.Create(TestDocument, 800, 600);
  if Registry = nil then Registry := TPropertyRegistry.Create;
  Settings.Registry := Registry;
  Settings.ParserContext := TCSSParserContext.Create(kHTMLStandardMode, True);
  Data := TMediaValuesData.Create(800, 600);
  Settings.MediaEvaluator := TMediaQueryEvaluator.Create(TMediaValues.Create(Data));
  Settings.InitialStyle := CreateInitialStyle(Settings);
  RootStyle := Settings.InitialStyle;
end;

{ an empty page, and no registered properties }
procedure StartTest;
begin
  FinishTest;
  Settings.Registry := nil;
  SetBody('');
end;

{ for the body, if nothing else is asked for }
function NewCascade(Parent: TComputedStyle = nil; Element: TElement = nil): TTestCascade;
begin
  if Element = nil then Element := TestDocument.Body;
  Result := TTestCascade.Create(Element, Parent);
  SetLength(Cascades, Length(Cascades) + 1);
  Cascades[High(Cascades)] := Result;
end;

{ of the document element }
procedure SetRootFont(const Size: UnicodeString);
var Cascade: TTestCascade;
begin
  Cascade := NewCascade(nil, TestDocument.DocumentElement);
  Cascade.Add('font-size: ' + Size);
  Cascade.Apply;
  RootStyle := Cascade.Style;
end;

{ for attr(), which reads it in a style sheet }
procedure SetRootAttribute(const Name, Value: UnicodeString);
begin
  TestDocument.DocumentElement.SetAttribute(TQualifiedName.Create(TAtomicString.Create(Name)),
    TAtomicString.Create(Value));
end;

{ #0 for no initial value }
procedure RegisterProperty(const Name, Syntax, InitialValue: UnicodeString; IsInherited: Boolean);
var
  Definition: TCSSSyntaxDefinition;
  Data: TCSSVariableData;
  Value: TCSSValue;
begin
  TCSSSyntaxDefinition.ParseText(Syntax, Definition);
  Data := nil;
  Value := nil;
  if InitialValue <> #0 then
  begin
    Data := TCSSVariableData.Create(InitialValue);
    Value := Definition.Parse(InitialValue, Settings.ParserContext);
  end;
  Settings.Registry.Declare(TAtomicString.Create(Name),
    TPropertyRegistration.Create(Definition, IsInherited, Value, Data));
end;

{ TTestCascade }

constructor TTestCascade.Create(Element: TElement; Parent: TComputedStyle);
begin
  FElement := Element;
  FParent := Parent;
  if FParent = nil then FParent := Settings.InitialStyle;
  FCascade := TStyleCascade.Create;
  Reset;
end;

destructor TTestCascade.Destroy;
begin
  FCascade.Free;
  FState.Free;
  inherited Destroy;
end;

{ begins again with the values of the parent }
procedure TTestCascade.Reset;
begin
  FCascade.Reset;
  FState.Free;
  FStyle := TComputedStyle.CreateInheriting(FParent, Settings.InitialStyle);
  { the root has no parent that it could take rem from }
  if FElement = TestDocument.DocumentElement then
    FState := TStyleResolverState.Create(@Settings, FElement, kPseudoIdNone, nil, FParent, nil)
  else FState := TStyleResolverState.Create(@Settings, FElement, kPseudoIdNone, FParent, FParent, RootStyle);
  FState.Style := FStyle;
end;

{ as if a rule with this block fitted the element }
procedure TTestCascade.Add(const Block: UnicodeString; Origin: TCascadeOrigin; LayerOrder: Word; IsInlineStyle:
  Boolean);
var
  Matched: TMatchedProperties;
  Context: TCSSParserContext;
begin
  Context := Settings.ParserContext;
  { the browser's own style sheet may say more than others }
  if Origin = TCascadeOrigin.kUserAgent then Context := Context.WithMode(kUASheetMode);
  Matched := Default(TMatchedProperties);
  Matched.Properties := ParseInlineStyle(Block, Context);
  Matched.Origin := Origin;
  Matched.LayerOrder := LayerOrder;
  Matched.IsInlineStyle := IsInlineStyle;
  FCascade.MatchResult.MatchedProperties.PushBack(Matched);
end;

procedure TTestCascade.Apply;
begin
  FCascade.Apply(FState);
end;

{ a normal property, or one with two dashes in front }
function TTestCascade.ComputedValue(const Name: UnicodeString): UnicodeString;
var
  Variable: TStyleVariable;
  Registration: TPropertyRegistration;
begin
  if Copy(Name, 1, 2) <> '--' then Exit(ComputedStyleText(FStyle, CssPropertyID(Name)));
  Registration := Settings.Registry.Find(TAtomicString.Create(Name));
  Result := '';
  { the element has it, or got it from its parent }
  if FStyle.FindVariable(TAtomicString.Create(Name), (Registration = nil) or Registration.Inherits_, Variable) then
  begin
    if Variable.Value <> nil then Result := Variable.Value.CssText
    else if Variable.Data <> nil then Result := Variable.Data.Text;
  end
  { otherwise the value from the registration }
  else if (Registration <> nil) and (Registration.InitialValue <> nil) then
    Result := Registration.InitialValue.CssText
  else if (Registration <> nil) and (Registration.InitialData <> nil) then Result := Registration.InitialData.Text;
end;

{ the author of the page wins over the browser }
procedure StyleCascadeTest_ApplySingle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width: 1px', TCascadeOrigin.kUserAgent);
  C.Add('width: 2px', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('2px', C.ComputedValue('width'));
end;

{ but not where the browser says that it is important }
procedure StyleCascadeTest_ApplyImportance;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:1px !important', TCascadeOrigin.kUserAgent);
  C.Add('width:2px', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('width'));
end;

{ all sets everything }
procedure StyleCascadeTest_ApplyAll;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:1px', TCascadeOrigin.kUserAgent);
  C.Add('height:1px', TCascadeOrigin.kUserAgent);
  C.Add('all:initial', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('width'));
  EXPECT_EQ('auto', C.ComputedValue('height'));
end;

{ except what is important }
procedure StyleCascadeTest_ApplyAllImportance;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('opacity:0.5', TCascadeOrigin.kUserAgent);
  C.Add('display:block !important', TCascadeOrigin.kUserAgent);
  C.Add('all:initial', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('1', C.ComputedValue('opacity'));
  EXPECT_EQ('block', C.ComputedValue('display'));
end;

procedure StyleCascadeTest_ApplyAllWithPhysicalLonghands;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:1px', TCascadeOrigin.kUserAgent);
  C.Add('height:1px !important', TCascadeOrigin.kUserAgent);
  C.Add('all:initial', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('width'));
  EXPECT_EQ('1px', C.ComputedValue('height'));
end;

{ blanks around the value do not count }
procedure StyleCascadeTest_ApplyCustomProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x:  10px ');
  C.Add('--y: nope');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--x'));
  EXPECT_EQ('nope', C.ComputedValue('--y'));
end;

{ the order does not matter, whether it is used before or after }
procedure StyleCascadeTest_ApplyCustomPropertyVar;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: yes and var(--y)');
  C.Add('--y: no');
  C.Apply;
  EXPECT_EQ('yes and no', C.ComputedValue('--x'));
  EXPECT_EQ('no', C.ComputedValue('--y'));
  C := NewCascade;
  C.Add('--y: no');
  C.Add('--x: yes and var(--y)');
  C.Apply;
  EXPECT_EQ('yes and no', C.ComputedValue('--x'));
  EXPECT_EQ('no', C.ComputedValue('--y'));
end;

{ without a value for y there is none for x either }
procedure StyleCascadeTest_InvalidVarReferenceCauseInvalidVariable;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: nope var(--y)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_ApplyCustomPropertyFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: yes and var(--y,no)');
  C.Apply;
  EXPECT_EQ('yes and no', C.ComputedValue('--x'));
end;

{ the fallback must fit the kind of x, and does }
procedure StyleCascadeTest_RegisteredPropertyFallback;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: var(--y,10px)');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--x'));
end;

{ but nobody asks whether it fits when it is not needed }
procedure StyleCascadeTest_TypeAgnosticFallback;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: 10px');
  C.Add('--y: var(--x,foo)');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--y'));
end;

procedure StyleCascadeTest_VarInFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: one var(--z,two var(--y))');
  C.Add('--y: three');
  C.Apply;
  EXPECT_EQ('one two three', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_VarReferenceInNormalProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: 10px');
  C.Add('width: var(--x)');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
end;

procedure StyleCascadeTest_MultipleVarRefs;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: var(--y) bar var(--y)');
  C.Add('--y: foo');
  C.Apply;
  EXPECT_EQ('foo bar foo', C.ComputedValue('--x'));
end;

{ inches become pixels, as the kind is known }
procedure StyleCascadeTest_RegisteredPropertyComputedValue;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: 1in');
  C.Apply;
  EXPECT_EQ('96px', C.ComputedValue('--x'));
end;

{ a color is no length, so it is as if nothing was said }
procedure StyleCascadeTest_RegisteredPropertySyntaxErrorCausesInitial;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '10px', False);
  C := NewCascade;
  C.Add('--x: #fefefe');
  C.Add('--y: var(--x)');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--x'));
  EXPECT_EQ('10px', C.ComputedValue('--y'));
end;

procedure StyleCascadeTest_RegisteredPropertySubstitution;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: 1in');
  C.Add('--y: var(--x)');
  C.Apply;
  EXPECT_EQ('96px', C.ComputedValue('--y'));
end;

{ calculated, although there is one without a kind between them }
procedure StyleCascadeTest_RegisteredPropertyChain;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  RegisterProperty('--z', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: 1in');
  C.Add('--y: var(--x)');
  C.Add('--z: calc(var(--y) + 1in)');
  C.Apply;
  EXPECT_EQ('96px', C.ComputedValue('--x'));
  EXPECT_EQ('96px', C.ComputedValue('--y'));
  EXPECT_EQ('192px', C.ComputedValue('--z'));
end;

{ one property that stands for four }
procedure StyleCascadeTest_BasicShorthand;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin: 1px 2px 3px 4px');
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('margin-top'));
  EXPECT_EQ('2px', C.ComputedValue('margin-right'));
  EXPECT_EQ('3px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('4px', C.ComputedValue('margin-left'));
end;

{ it can only be taken apart when the value is known }
procedure StyleCascadeTest_BasicVarShorthand;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin: 1px var(--x) 3px 4px');
  C.Add('--x: 2px');
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('margin-top'));
  EXPECT_EQ('2px', C.ComputedValue('margin-right'));
  EXPECT_EQ('3px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('4px', C.ComputedValue('margin-left'));
end;

{ what comes later wins, also over a part of it }
procedure StyleCascadeTest_ApplyingPendingSubstitutionFirst;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin: 1px var(--x) 3px 4px');
  C.Add('--x: 2px');
  C.Add('margin-right: 5px');
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('margin-top'));
  EXPECT_EQ('5px', C.ComputedValue('margin-right'));
  EXPECT_EQ('3px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('4px', C.ComputedValue('margin-left'));
end;

procedure StyleCascadeTest_ApplyingPendingSubstitutionLast;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin-right: 5px');
  C.Add('margin: 1px var(--x) 3px 4px');
  C.Add('--x: 2px');
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('margin-top'));
  EXPECT_EQ('2px', C.ComputedValue('margin-right'));
  EXPECT_EQ('3px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('4px', C.ComputedValue('margin-left'));
end;

{ which side is the first one depends on the direction }
procedure StyleCascadeTest_PendingSubstitutionInLogicalShorthand;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin-inline:var(--x)');
  C.Add('--x:10px 20px');
  C.Add('direction:rtl');
  C.Apply;
  EXPECT_EQ('20px', C.ComputedValue('margin-left'));
  EXPECT_EQ('10px', C.ComputedValue('margin-right'));
end;

{ if they need each other neither has a value }
procedure StyleCascadeTest_BasicCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: foo');
  C.Add('--b: bar');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--a'));
  EXPECT_EQ('bar', C.ComputedValue('--b'));
  C.Reset;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
end;

procedure StyleCascadeTest_SelfCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: foo');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--a'));
  C.Reset;
  C.Add('--a: var(--a)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
end;

{ x is unknown, so the fallback is used, and that is a itself }
procedure StyleCascadeTest_SelfCycleInFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--x, var(--a))');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
end;

{ not used, so there is no circle }
procedure StyleCascadeTest_SelfCycleInUnusedFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b, var(--a))');
  C.Add('--b: 10px');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--a'));
  EXPECT_EQ('10px', C.ComputedValue('--b'));
end;

procedure StyleCascadeTest_LongCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--c)');
  C.Add('--c: var(--d)');
  C.Add('--d: var(--e)');
  C.Add('--e: var(--a)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('', C.ComputedValue('--c'));
  EXPECT_EQ('', C.ComputedValue('--d'));
  EXPECT_EQ('', C.ComputedValue('--e'));
end;

{ what needs the circle has no value, but is not in it }
procedure StyleCascadeTest_PartialCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Add('--c: bar var(--d) var(--a)');
  C.Add('--d: foo');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('', C.ComputedValue('--c'));
  EXPECT_EQ('foo', C.ComputedValue('--d'));
end;

procedure StyleCascadeTest_VarCycleViaFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--x, var(--a))');
  C.Add('--c: var(--a)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('', C.ComputedValue('--c'));
end;

{ for c, a has simply no value, and so its fallback is used }
procedure StyleCascadeTest_FallbackTriggeredByCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Add('--c: var(--a,foo)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('foo', C.ComputedValue('--c'));
end;

{ those that are registered get their initial value }
procedure StyleCascadeTest_RegisteredCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--a', '<length>', '0px', False);
  RegisterProperty('--b', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--a'));
  EXPECT_EQ('0px', C.ComputedValue('--b'));
end;

{ but not if any value is allowed, as then nothing can be calculated }
procedure StyleCascadeTest_UniversalSyntaxCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--a', '*', 'foo', False);
  RegisterProperty('--b', '*', 'bar', False);
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
end;

{ each as its own kind says }
procedure StyleCascadeTest_PartiallyRegisteredCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--a', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
end;

{ they have a value, so the fallbacks are not used }
procedure StyleCascadeTest_ReferencedRegisteredCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--a', '<length>', '0px', False);
  RegisterProperty('--b', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Add('--c: var(--a,1px)');
  C.Add('--d: var(--b,2px)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--a'));
  EXPECT_EQ('0px', C.ComputedValue('--b'));
  EXPECT_EQ('0px', C.ComputedValue('--c'));
  EXPECT_EQ('0px', C.ComputedValue('--d'));
end;

{ within a circle a fallback does not help }
procedure StyleCascadeTest_CycleStillInvalidWithFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b,red)');
  C.Add('--b: var(--a,red)');
  C.Add('--c: var(--a,green)');
  C.Add('--d: var(--b,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('green', C.ComputedValue('--c'));
  EXPECT_EQ('green', C.ComputedValue('--d'));
end;

procedure StyleCascadeTest_CycleInFallbackStillInvalid;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b,red)');
  C.Add('--b: var(--x,var(--a))');
  C.Add('--c: var(--a,green)');
  C.Add('--d: var(--b,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('green', C.ComputedValue('--c'));
  EXPECT_EQ('green', C.ComputedValue('--d'));
end;

{ two circles with c in both }
procedure StyleCascadeTest_CycleMultiple;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--c, red)');
  C.Add('--b: var(--c, red)');
  C.Add('--c: var(--a, blue) var(--b, blue)');
  C.Add('--d: var(--a,green)');
  C.Add('--e: var(--b,green)');
  C.Add('--f: var(--c,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('', C.ComputedValue('--c'));
  EXPECT_EQ('green', C.ComputedValue('--d'));
  EXPECT_EQ('green', C.ComputedValue('--e'));
  EXPECT_EQ('green', C.ComputedValue('--f'));
end;

procedure StyleCascadeTest_CycleMultipleFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b, red)');
  C.Add('--b: var(--a, var(--c, red))');
  C.Add('--c: var(--b, pink)');
  C.Add('--d: var(--a,green)');
  C.Add('--e: var(--b,green)');
  C.Add('--f: var(--c,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('pink', C.ComputedValue('--c'));
  EXPECT_EQ('green', C.ComputedValue('--d'));
  EXPECT_EQ('green', C.ComputedValue('--e'));
  EXPECT_EQ('pink', C.ComputedValue('--f'));
end;

{ what a fallback says is not looked at if it is not needed }
procedure StyleCascadeTest_CycleMultipleUnusedFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: pink');
  C.Add('--b: var(--c, red)');
  C.Add('--c: var(--a, var(--b, red) var(--d, red))');
  C.Add('--d: var(--c, red)');
  C.Add('--e: var(--b,red)');
  C.Add('--f: var(--c,red)');
  C.Add('--g: var(--d,red)');
  C.Apply;
  EXPECT_EQ('pink', C.ComputedValue('--b'));
  EXPECT_EQ('pink', C.ComputedValue('--c'));
  EXPECT_EQ('pink', C.ComputedValue('--d'));
  EXPECT_EQ('pink', C.ComputedValue('--e'));
  EXPECT_EQ('pink', C.ComputedValue('--f'));
  EXPECT_EQ('pink', C.ComputedValue('--g'));
end;

procedure StyleCascadeTest_CycleReferencedFromStandardProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Add('color:var(--a,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('rgb(0, 128, 0)', C.ComputedValue('color'));
end;

procedure StyleCascadeTest_CycleReferencedFromShorthand;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: var(--b)');
  C.Add('--b: var(--a)');
  C.Add('background: var(--a,green)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--a'));
  EXPECT_EQ('', C.ComputedValue('--b'));
  EXPECT_EQ('rgb(0, 128, 0)', C.ComputedValue('background-color'));
end;

{ an attribute that names itself }
procedure StyleCascadeTest_CycleAttrSimple;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', 'attr(data-foo)');
  C.Reset;
  C.Add('--x: attr(data-foo type(*))');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

{ the attribute goes back to the property }
procedure StyleCascadeTest_CycleMultipleAttr;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', 'attr(data-bar type(*))');
  SetRootAttribute('data-bar', 'var(--x)');
  C.Reset;
  C.Add('--x: attr(data-foo type(*))');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_CycleAttrUseFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', 'var(--x)');
  C.Reset;
  C.Add('--x: attr(data-foo type(*), abc)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_CycleAttrNotUsedFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', '3');
  SetRootAttribute('data-bar', 'attr(data-foo type(*))');
  C.Reset;
  C.Add('--x: attr(data-foo type(*), attr(data-bar type(*))');
  C.Apply;
  EXPECT_EQ('3', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_CycleAttrWithVar;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', 'var(--x)');
  C.Reset;
  C.Add('--x: attr(data-foo type(*), abc)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

{ this is not how the kind is written }
procedure StyleCascadeTest_AttrInvalidArgumentGrammar;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  SetRootAttribute('data-foo', 'abc');
  C.Reset;
  C.Add('--x: attr(data-foo string)');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_AttrArgumentGrammarCycle;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade(nil, TestDocument.DocumentElement);
  C.Reset;
  C.Add('--x: attr(var(--x))');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

{ em depends on the size of the letters, which must be known before }
procedure StyleCascadeTest_EmUnit;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('font-size: 10px');
  C.Add('width: 10em');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('width'));
end;

procedure StyleCascadeTest_EmUnitCustomProperty;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('font-size: 10px');
  C.Add('--x: 10em');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('--x'));
end;

{ not registered, so x is only text, and em is that of the parent }
procedure StyleCascadeTest_EmUnitNonCycle;
var C, Parent: TTestCascade;
begin
  StartTest;
  Parent := NewCascade;
  Parent.Add('font-size: 10px');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  C.Add('font-size: var(--x)');
  C.Add('--x: 10em');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('font-size'));
end;

{ registered, so x needs the size of the letters, and that needs x }
procedure StyleCascadeTest_EmUnitCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('font-size: var(--x)');
  C.Add('--x: 10em');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_SubstitutingEmCycles;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('font-size: var(--x)');
  C.Add('--x: 10em');
  C.Add('--y: var(--x)');
  C.Add('--z: var(--x,1px)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--y'));
  EXPECT_EQ('0px', C.ComputedValue('--z'));
end;

{ rem depends on the root }
procedure StyleCascadeTest_RemUnit;
var C: TTestCascade;
begin
  StartTest;
  SetRootFont('10px');
  C := NewCascade;
  C.Add('width: 10rem');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('width'));
end;

procedure StyleCascadeTest_RemUnitCustomProperty;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  SetRootFont('10px');
  C := NewCascade;
  C.Add('--x: 10rem');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_RemUnitInFontSize;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  SetRootFont('10px');
  C := NewCascade;
  C.Add('font-size: 1rem');
  C.Add('--x: 10rem');
  C.Apply;
  EXPECT_EQ('100px', C.ComputedValue('--x'));
end;

{ for the root itself rem is a circle }
procedure StyleCascadeTest_RemUnitInRootFontSizeCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade(nil, TestDocument.DocumentElement);
  C.Add('font-size: var(--x)');
  C.Add('--x: 1rem');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
end;

{ as if nothing had been said, not even by the parent }
procedure StyleCascadeTest_Initial;
var C, Parent: TTestCascade;
begin
  StartTest;
  Parent := NewCascade;
  Parent.Add('--x: foo');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  C.Add('--y: foo');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--x'));
  EXPECT_EQ('foo', C.ComputedValue('--y'));
  C.Reset;
  C.Add('--x: initial');
  C.Add('--y: initial');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
  EXPECT_EQ('', C.ComputedValue('--y'));
end;

{ as the parent has it }
procedure StyleCascadeTest_Inherit;
var C, Parent: TTestCascade;
begin
  StartTest;
  Parent := NewCascade;
  Parent.Add('--x: foo');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  EXPECT_EQ('foo', C.ComputedValue('--x'));
  C.Add('--x: bar');
  C.Apply;
  EXPECT_EQ('bar', C.ComputedValue('--x'));
  C.Reset;
  C.Add('--x: inherit');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--x'));
end;

{ like inherit for those that are inherited, and like initial for the others }
procedure StyleCascadeTest_Unset;
var C, Parent: TTestCascade;
begin
  StartTest;
  Parent := NewCascade;
  Parent.Add('--x: foo');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  EXPECT_EQ('foo', C.ComputedValue('--x'));
  C.Add('--x: bar');
  C.Apply;
  EXPECT_EQ('bar', C.ComputedValue('--x'));
  C.Reset;
  C.Add('--x: unset');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--x'));
end;

{ goes back to what was said before by those who count less }
procedure StyleCascadeTest_RevertUA;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('display:block', TCascadeOrigin.kUserAgent);
  C.Add('display:revert', TCascadeOrigin.kUserAgent);
  C.Add('display:block', TCascadeOrigin.kUser);
  C.Add('display:revert', TCascadeOrigin.kUser);
  C.Add('display:block', TCascadeOrigin.kAuthor);
  C.Add('display:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('inline', C.ComputedValue('display'));
end;

{ the user goes back to the browser, and the author to the user }
procedure StyleCascadeTest_RevertStandardProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('left:10px', TCascadeOrigin.kUserAgent);
  C.Add('right:10px', TCascadeOrigin.kUserAgent);
  C.Add('right:20px', TCascadeOrigin.kUser);
  C.Add('right:revert', TCascadeOrigin.kUser);
  C.Add('top:20px', TCascadeOrigin.kUser);
  C.Add('bottom:20px', TCascadeOrigin.kUser);
  C.Add('bottom:30px', TCascadeOrigin.kAuthor);
  C.Add('bottom:revert', TCascadeOrigin.kAuthor);
  C.Add('left:30px', TCascadeOrigin.kAuthor);
  C.Add('left:revert', TCascadeOrigin.kAuthor);
  C.Add('right:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('20px', C.ComputedValue('top'));
  EXPECT_EQ('10px', C.ComputedValue('right'));
  EXPECT_EQ('20px', C.ComputedValue('bottom'));
  EXPECT_EQ('10px', C.ComputedValue('left'));
end;

{ with nothing to go back to, it has no value }
procedure StyleCascadeTest_RevertCustomProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x:10px', TCascadeOrigin.kUser);
  C.Add('--y:fail', TCascadeOrigin.kAuthor);
  C.Add('--x:revert', TCascadeOrigin.kAuthor);
  C.Add('--y:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--x'));
  EXPECT_EQ('', C.ComputedValue('--y'));
end;

{ over two of them }
procedure StyleCascadeTest_RevertChain;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:10px', TCascadeOrigin.kUserAgent);
  C.Add('width:revert', TCascadeOrigin.kUser);
  C.Add('--x:revert', TCascadeOrigin.kUser);
  C.Add('width:revert', TCascadeOrigin.kAuthor);
  C.Add('--x:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_RevertFromAuthorToUA;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:10px', TCascadeOrigin.kUserAgent);
  C.Add('height:10px', TCascadeOrigin.kUserAgent);
  C.Add('width:20px', TCascadeOrigin.kAuthor);
  C.Add('height:20px', TCascadeOrigin.kAuthor);
  C.Add('width:revert', TCascadeOrigin.kAuthor);
  C.Add('height:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('10px', C.ComputedValue('height'));
end;

{ nobody else says anything, so it is the initial value }
procedure StyleCascadeTest_RevertInitialFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('width:20px', TCascadeOrigin.kAuthor);
  C.Add('width:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('width'));
end;

{ or that of the parent, for a color }
procedure StyleCascadeTest_RevertInheritedFallback;
var C, Parent: TTestCascade;
begin
  StartTest;
  Parent := NewCascade;
  Parent.Add('color: red');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  EXPECT_EQ('rgb(255, 0, 0)', C.ComputedValue('color'));
  C.Add('color:black', TCascadeOrigin.kAuthor);
  C.Add('color:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('rgb(255, 0, 0)', C.ComputedValue('color'));
end;

procedure StyleCascadeTest_RevertRegistered;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x:20px', TCascadeOrigin.kUser);
  C.Add('--x:100px', TCascadeOrigin.kAuthor);
  C.Add('--x:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('20px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_RevertRegisteredInitialFallback;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x:20px', TCascadeOrigin.kAuthor);
  C.Add('--x:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_RevertRegisteredInheritedFallback;
var C, Parent: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', True);
  Parent := NewCascade;
  Parent.Add('--x: 1px');
  Parent.Apply;
  C := NewCascade(Parent.Style);
  EXPECT_EQ('1px', C.ComputedValue('--x'));
  C.Add('--x:100px', TCascadeOrigin.kAuthor);
  C.Add('--x:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('1px', C.ComputedValue('--x'));
end;

{ the browser says it with other names than the author, but they mean the same side }
procedure StyleCascadeTest_RevertUASurrogate;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:10px', TCascadeOrigin.kUserAgent);
  C.Add('min-inline-size:11px', TCascadeOrigin.kUserAgent);
  C.Add('height:12px', TCascadeOrigin.kUserAgent);
  C.Add('min-height:13px', TCascadeOrigin.kUserAgent);
  C.Add('margin-left:14px', TCascadeOrigin.kUserAgent);
  C.Add('padding-left:15px', TCascadeOrigin.kUserAgent);
  C.Add('margin-inline-start:16px', TCascadeOrigin.kUserAgent);
  C.Add('padding-inline-start:17px', TCascadeOrigin.kUserAgent);
  C.Add('margin-inline-end:18px', TCascadeOrigin.kUserAgent);
  C.Add('padding-inline-end:19px', TCascadeOrigin.kUserAgent);
  C.Add('margin-right:20px', TCascadeOrigin.kUserAgent);
  C.Add('padding-right:21px', TCascadeOrigin.kUserAgent);
  C.Add('width:100px', TCascadeOrigin.kAuthor);
  C.Add('height:101px', TCascadeOrigin.kAuthor);
  C.Add('margin:102px', TCascadeOrigin.kAuthor);
  C.Add('padding:103px', TCascadeOrigin.kAuthor);
  C.Add('min-width:104px', TCascadeOrigin.kAuthor);
  C.Add('min-height:105px', TCascadeOrigin.kAuthor);
  C.Add('width:revert', TCascadeOrigin.kAuthor);
  C.Add('height:revert', TCascadeOrigin.kAuthor);
  C.Add('margin-left:revert', TCascadeOrigin.kAuthor);
  C.Add('margin-right:revert', TCascadeOrigin.kAuthor);
  C.Add('min-inline-size:revert', TCascadeOrigin.kAuthor);
  C.Add('min-block-size:revert', TCascadeOrigin.kAuthor);
  C.Add('padding-inline-start:revert', TCascadeOrigin.kAuthor);
  C.Add('padding-inline-end:revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('12px', C.ComputedValue('height'));
  EXPECT_EQ('11px', C.ComputedValue('min-width'));
  EXPECT_EQ('13px', C.ComputedValue('min-height'));
  EXPECT_EQ('102px', C.ComputedValue('margin-top'));
  EXPECT_EQ('20px', C.ComputedValue('margin-right'));
  EXPECT_EQ('102px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('16px', C.ComputedValue('margin-left'));
  EXPECT_EQ('103px', C.ComputedValue('padding-top'));
  EXPECT_EQ('21px', C.ComputedValue('padding-right'));
  EXPECT_EQ('103px', C.ComputedValue('padding-bottom'));
  EXPECT_EQ('17px', C.ComputedValue('padding-left'));
  EXPECT_EQ('10px', C.ComputedValue('inline-size'));
  EXPECT_EQ('12px', C.ComputedValue('block-size'));
  EXPECT_EQ('11px', C.ComputedValue('min-inline-size'));
  EXPECT_EQ('13px', C.ComputedValue('min-block-size'));
  EXPECT_EQ('102px', C.ComputedValue('margin-block-start'));
  EXPECT_EQ('20px', C.ComputedValue('margin-inline-end'));
  EXPECT_EQ('102px', C.ComputedValue('margin-block-end'));
  EXPECT_EQ('16px', C.ComputedValue('margin-inline-start'));
  EXPECT_EQ('103px', C.ComputedValue('padding-block-start'));
  EXPECT_EQ('21px', C.ComputedValue('padding-inline-end'));
  EXPECT_EQ('103px', C.ComputedValue('padding-block-end'));
  EXPECT_EQ('17px', C.ComputedValue('padding-inline-start'));
end;

{ important ones go back too, and count more than what comes later }
procedure StyleCascadeTest_RevertWithImportantPhysical;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:10px', TCascadeOrigin.kUserAgent);
  C.Add('block-size:11px', TCascadeOrigin.kUserAgent);
  C.Add('width:100px', TCascadeOrigin.kAuthor);
  C.Add('height:101px', TCascadeOrigin.kAuthor);
  C.Add('width:revert !important', TCascadeOrigin.kAuthor);
  C.Add('inline-size:101px', TCascadeOrigin.kAuthor);
  C.Add('block-size:102px', TCascadeOrigin.kAuthor);
  C.Add('height:revert !important', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('11px', C.ComputedValue('height'));
  EXPECT_EQ('10px', C.ComputedValue('inline-size'));
  EXPECT_EQ('11px', C.ComputedValue('block-size'));
end;

procedure StyleCascadeTest_RevertWithImportantLogical;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:10px', TCascadeOrigin.kUserAgent);
  C.Add('block-size:11px', TCascadeOrigin.kUserAgent);
  C.Add('inline-size:revert !important', TCascadeOrigin.kAuthor);
  C.Add('width:100px', TCascadeOrigin.kAuthor);
  C.Add('height:101px', TCascadeOrigin.kAuthor);
  C.Add('block-size:revert !important', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('11px', C.ComputedValue('height'));
  EXPECT_EQ('10px', C.ComputedValue('inline-size'));
  EXPECT_EQ('11px', C.ComputedValue('block-size'));
end;

{ over all three, with both kinds of names }
procedure StyleCascadeTest_RevertSurrogateChain;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:revert', TCascadeOrigin.kUserAgent);
  C.Add('block-size:10px', TCascadeOrigin.kUserAgent);
  C.Add('min-inline-size:11px', TCascadeOrigin.kUserAgent);
  C.Add('min-block-size:12px', TCascadeOrigin.kUserAgent);
  C.Add('margin-inline:13px', TCascadeOrigin.kUserAgent);
  C.Add('margin-block:14px', TCascadeOrigin.kUserAgent);
  C.Add('margin-top:revert', TCascadeOrigin.kUserAgent);
  C.Add('margin-left:15px', TCascadeOrigin.kUserAgent);
  C.Add('margin-bottom:16px', TCascadeOrigin.kUserAgent);
  C.Add('margin-block-end:17px', TCascadeOrigin.kUserAgent);
  C.Add('inline-size:101px', TCascadeOrigin.kUser);
  C.Add('block-size:102px', TCascadeOrigin.kUser);
  C.Add('width:revert', TCascadeOrigin.kUser);
  C.Add('height:revert', TCascadeOrigin.kUser);
  C.Add('min-inline-size:103px', TCascadeOrigin.kUser);
  C.Add('min-block-size:104px', TCascadeOrigin.kUser);
  C.Add('margin:105px', TCascadeOrigin.kUser);
  C.Add('margin-block-start:revert', TCascadeOrigin.kUser);
  C.Add('margin-inline-start:106px', TCascadeOrigin.kUser);
  C.Add('margin-block-end:revert', TCascadeOrigin.kUser);
  C.Add('margin-right:107px', TCascadeOrigin.kUser);
  C.Add('inline-size:revert', TCascadeOrigin.kAuthor);
  C.Add('block-size:revert', TCascadeOrigin.kAuthor);
  C.Add('min-inline-size:revert', TCascadeOrigin.kAuthor);
  C.Add('min-block-size:1001px', TCascadeOrigin.kAuthor);
  C.Add('margin:1002px', TCascadeOrigin.kAuthor);
  C.Add('margin-top:revert', TCascadeOrigin.kAuthor);
  C.Add('margin-left:1003px', TCascadeOrigin.kAuthor);
  C.Add('margin-bottom:1004px', TCascadeOrigin.kAuthor);
  C.Add('margin-right:1005px', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('width'));
  EXPECT_EQ('10px', C.ComputedValue('height'));
  EXPECT_EQ('103px', C.ComputedValue('min-width'));
  EXPECT_EQ('1001px', C.ComputedValue('min-height'));
  EXPECT_EQ('0px', C.ComputedValue('margin-top'));
  EXPECT_EQ('1005px', C.ComputedValue('margin-right'));
  EXPECT_EQ('1004px', C.ComputedValue('margin-bottom'));
  EXPECT_EQ('1003px', C.ComputedValue('margin-left'));
end;

{ these words mean something even when they come from a fallback }
procedure StyleCascadeTest_CSSWideKeywordsInFallbacks;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('display:var(--u,initial)');
  C.Add('margin:var(--u,initial)');
  C.Apply;
  EXPECT_EQ('inline', C.ComputedValue('display'));
  C := NewCascade;
  C.Add('display:var(--u,inherit)');
  C.Add('margin:var(--u,inherit)');
  C.Apply;
  EXPECT_EQ('inline', C.ComputedValue('display'));
  C := NewCascade;
  C.Add('display:var(--u,unset)');
  C.Add('margin:var(--u,unset)');
  C.Apply;
  EXPECT_EQ('inline', C.ComputedValue('display'));
  C := NewCascade;
  C.Add('display:var(--u,revert)');
  C.Add('margin:var(--u,revert)');
  C.Apply;
  EXPECT_EQ('inline', C.ComputedValue('display'));
end;

{ has a value though nobody set it }
procedure StyleCascadeTest_RegisteredInitial;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_SubstituteRegisteredImplicitInitialValue;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '13px', False);
  C := NewCascade;
  C.Add('--y:  var(--x) ');
  C.Apply;
  EXPECT_EQ('13px', C.ComputedValue('--x'));
  EXPECT_EQ('13px', C.ComputedValue('--y'));
end;

procedure StyleCascadeTest_SubstituteRegisteredUniversal;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '*', 'foo', False);
  C := NewCascade;
  C.Add('--x: bar');
  C.Add('--y: var(--x)');
  C.Apply;
  EXPECT_EQ('bar', C.ComputedValue('--x'));
  EXPECT_EQ('bar', C.ComputedValue('--y'));
end;

{ any value is allowed, and no initial one is there }
procedure StyleCascadeTest_SubstituteRegisteredUniversalInvalid;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '*', #0, False);
  C := NewCascade;
  C.Add('--y:  var(--x) ');
  C.Apply;
  EXPECT_EQ('', C.ComputedValue('--x'));
  EXPECT_EQ('', C.ComputedValue('--y'));
end;

procedure StyleCascadeTest_SubstituteRegisteredUniversalInitial;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '*', 'foo', False);
  C := NewCascade;
  C.Add('--y:  var(--x) ');
  C.Apply;
  EXPECT_EQ('foo', C.ComputedValue('--x'));
  EXPECT_EQ('foo', C.ComputedValue('--y'));
end;

{ the word initial means the one from the registration }
procedure StyleCascadeTest_RegisteredExplicitInitial;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('--x: 10px');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('--x'));
  C.Reset;
  C.Add('--x: initial');
  C.Add('--y: var(--x)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
  EXPECT_EQ('0px', C.ComputedValue('--y'));
end;

{ not inherited, unless it is said }
procedure StyleCascadeTest_RegisteredExplicitInherit;
var C, Parent: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  Parent := NewCascade;
  Parent.Add('--x: 15px');
  Parent.Apply;
  EXPECT_EQ('15px', Parent.ComputedValue('--x'));
  C := NewCascade(Parent.Style);
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
  C.Reset;
  C.Add('--x: inherit');
  C.Add('--y: var(--x)');
  C.Apply;
  EXPECT_EQ('15px', C.ComputedValue('--x'));
  EXPECT_EQ('15px', C.ComputedValue('--y'));
end;

{ one that is inherited and one that is not }
procedure StyleCascadeTest_RegisteredExplicitUnset;
var C, Parent: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  RegisterProperty('--y', '<length>', '0px', True);
  Parent := NewCascade;
  Parent.Add('--x: 15px');
  Parent.Add('--y: 15px');
  Parent.Apply;
  EXPECT_EQ('15px', Parent.ComputedValue('--x'));
  EXPECT_EQ('15px', Parent.ComputedValue('--y'));
  C := NewCascade(Parent.Style);
  C.Add('--x: 2px');
  C.Add('--y: 2px');
  C.Apply;
  EXPECT_EQ('2px', C.ComputedValue('--x'));
  EXPECT_EQ('2px', C.ComputedValue('--y'));
  C.Reset;
  C.Add('--x: unset');
  C.Add('--y: unset');
  C.Add('--z: var(--x) var(--y)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
  EXPECT_EQ('15px', C.ComputedValue('--y'));
  EXPECT_EQ('0px 15px', C.ComputedValue('--z'));
end;

{ nobody knows that name, so the fallback counts }
procedure StyleCascadeTest_EnvMissingNestedVar;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x: rgb(0, 0, 0)');
  C.Add('background-color: env(missing, var(--x))');
  C.Apply;
  EXPECT_EQ('rgb(0, 0, 0)', C.ComputedValue('--x'));
  EXPECT_EQ('rgb(0, 0, 0)', C.ComputedValue('background-color'));
end;

procedure StyleCascadeTest_EnvMissingNestedVarFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('background-color: env(missing, var(--missing, blue))');
  C.Apply;
  EXPECT_EQ('rgb(0, 0, 255)', C.ComputedValue('background-color'));
end;

procedure StyleCascadeTest_EnvMissingFallback;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('background-color: env(missing, blue)');
  C.Apply;
  EXPECT_EQ('rgb(0, 0, 255)', C.ComputedValue('background-color'));
end;

{ zoom must be known before all lengths }
procedure StyleCascadeTest_ZoomCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('zoom:200%', TCascadeOrigin.kUserAgent);
  C.Add('zoom:normal', TCascadeOrigin.kUserAgent);
  C.Apply;
  EXPECT_DOUBLE_EQ(1.0, C.Style.EffectiveZoom);
end;

procedure StyleCascadeTest_ZoomVsAll;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('zoom:200%', TCascadeOrigin.kUserAgent);
  C.Add('all:initial');
  C.Apply;
  EXPECT_DOUBLE_EQ(1.0, C.Style.EffectiveZoom);
end;

procedure StyleCascadeTest_ZoomReversedCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('zoom:normal', TCascadeOrigin.kUserAgent);
  C.Add('zoom:200%', TCascadeOrigin.kUserAgent);
  C.Apply;
  EXPECT_DOUBLE_EQ(2.0, C.Style.EffectiveZoom);
end;

procedure StyleCascadeTest_ZoomImportant;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('zoom:200% !important', TCascadeOrigin.kUserAgent);
  C.Add('zoom:normal', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_DOUBLE_EQ(2.0, C.Style.EffectiveZoom);
end;

{ an old name for the same property, and the later one wins }
procedure StyleCascadeTest_WritingModeCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('writing-mode: vertical-lr');
  C.Add('-webkit-writing-mode: vertical-rl');
  C.Apply;
  EXPECT_EQ('vertical-rl', C.ComputedValue('writing-mode'));
  EXPECT_EQ('vertical-rl', C.ComputedValue('-webkit-writing-mode'));
end;

procedure StyleCascadeTest_WritingModeReversedCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-writing-mode: vertical-rl');
  C.Add('writing-mode: vertical-lr');
  C.Apply;
  EXPECT_EQ('vertical-lr', C.ComputedValue('writing-mode'));
  EXPECT_EQ('vertical-lr', C.ComputedValue('-webkit-writing-mode'));
end;

{ the important one, under whichever name }
procedure StyleCascadeTest_WritingModePriority;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('writing-mode:vertical-lr !important', TCascadeOrigin.kAuthor);
  C.Add('-webkit-writing-mode:vertical-rl', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('vertical-lr', C.ComputedValue('writing-mode'));
  EXPECT_EQ('vertical-lr', C.ComputedValue('-webkit-writing-mode'));
end;

{ the old name has other words for the same }
procedure StyleCascadeTest_RubyPositionCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('ruby-position: over');
  C.Add('-webkit-ruby-position: after');
  C.Apply;
  EXPECT_EQ('under', C.ComputedValue('ruby-position'));
  EXPECT_EQ('after', C.ComputedValue('-webkit-ruby-position'));
end;

procedure StyleCascadeTest_RubyPositionReverseCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-ruby-position: after');
  C.Add('ruby-position: over');
  C.Apply;
  EXPECT_EQ('over', C.ComputedValue('ruby-position'));
  EXPECT_EQ('before', C.ComputedValue('-webkit-ruby-position'));
end;

procedure StyleCascadeTest_TextOrientationPriority;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('text-orientation:upright !important');
  C.Add('-webkit-text-orientation:sideways');
  C.Apply;
  EXPECT_EQ('upright', C.ComputedValue('text-orientation'));
  EXPECT_EQ('upright', C.ComputedValue('-webkit-text-orientation'));
end;

procedure StyleCascadeTest_TextOrientationRevert;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('text-orientation:upright', TCascadeOrigin.kUserAgent);
  C.Add('-webkit-text-orientation:mixed');
  C.Add('-webkit-text-orientation:revert');
  C.Apply;
  EXPECT_EQ('upright', C.ComputedValue('text-orientation'));
  EXPECT_EQ('upright', C.ComputedValue('-webkit-text-orientation'));
end;

{ and it gives back the word it was given }
procedure StyleCascadeTest_TextOrientationLegacyKeyword;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-text-orientation:vertical-right');
  C.Apply;
  EXPECT_EQ('mixed', C.ComputedValue('text-orientation'));
  EXPECT_EQ('vertical-right', C.ComputedValue('-webkit-text-orientation'));
end;

{ the old one sets all five at once }
procedure StyleCascadeTest_WebkitBorderImageCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-border-image: linear-gradient(rgb(0, 0, 0), rgb(0, 128, 0)) round 40 / 10px / 20px',
    TCascadeOrigin.kAuthor);
  C.Add('border-image-source: linear-gradient(rgb(0, 0, 0), rgb(0, 200, 0))', TCascadeOrigin.kAuthor);
  C.Add('border-image-slice: 20', TCascadeOrigin.kAuthor);
  C.Add('border-image-width: 6px', TCascadeOrigin.kAuthor);
  C.Add('border-image-outset: 4px', TCascadeOrigin.kAuthor);
  C.Add('border-image-repeat: space', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('linear-gradient(rgb(0, 0, 0), rgb(0, 200, 0))', C.ComputedValue('border-image-source'));
  EXPECT_EQ('20', C.ComputedValue('border-image-slice'));
  EXPECT_EQ('6px', C.ComputedValue('border-image-width'));
  EXPECT_EQ('4px', C.ComputedValue('border-image-outset'));
  EXPECT_EQ('space', C.ComputedValue('border-image-repeat'));
end;

procedure StyleCascadeTest_WebkitBorderImageReverseCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('border-image-source: linear-gradient(rgb(0, 0, 0), rgb(0, 200, 0))', TCascadeOrigin.kAuthor);
  C.Add('border-image-slice: 20', TCascadeOrigin.kAuthor);
  C.Add('border-image-width: 6px', TCascadeOrigin.kAuthor);
  C.Add('border-image-outset: 4px', TCascadeOrigin.kAuthor);
  C.Add('border-image-repeat: space', TCascadeOrigin.kAuthor);
  C.Add('-webkit-border-image: linear-gradient(rgb(0, 0, 0), rgb(0, 128, 0)) round 40 / 10px / 20px',
    TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('linear-gradient(rgb(0, 0, 0), rgb(0, 128, 0))', C.ComputedValue('border-image-source'));
  EXPECT_EQ('40 fill', C.ComputedValue('border-image-slice'));
  EXPECT_EQ('10px', C.ComputedValue('border-image-width'));
  EXPECT_EQ('20px', C.ComputedValue('border-image-outset'));
  EXPECT_EQ('round', C.ComputedValue('border-image-repeat'));
end;

{ only those before it are written over }
procedure StyleCascadeTest_WebkitBorderImageMixedOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('border-image-source: linear-gradient(rgb(0, 0, 0), rgb(0, 200, 0))', TCascadeOrigin.kAuthor);
  C.Add('border-image-width: 6px', TCascadeOrigin.kAuthor);
  C.Add('-webkit-border-image: linear-gradient(rgb(0, 0, 0), rgb(0, 128, 0)) round 40 / 10px / 20px',
    TCascadeOrigin.kAuthor);
  C.Add('border-image-slice: 20', TCascadeOrigin.kAuthor);
  C.Add('border-image-outset: 4px', TCascadeOrigin.kAuthor);
  C.Add('border-image-repeat: space', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_EQ('linear-gradient(rgb(0, 0, 0), rgb(0, 128, 0))', C.ComputedValue('border-image-source'));
  EXPECT_EQ('20', C.ComputedValue('border-image-slice'));
  EXPECT_EQ('10px', C.ComputedValue('border-image-width'));
  EXPECT_EQ('4px', C.ComputedValue('border-image-outset'));
  EXPECT_EQ('space', C.ComputedValue('border-image-repeat'));
end;

{ the old ones set only one part of the new one }
procedure StyleCascadeTest_WebkitPerspectiveOriginCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-perspective-origin-x:10px');
  C.Add('-webkit-perspective-origin-y:20px');
  C.Add('perspective-origin:30px 40px');
  C.Apply;
  EXPECT_EQ('30px 40px', C.ComputedValue('perspective-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-y'));
end;

procedure StyleCascadeTest_WebkitPerspectiveOriginReverseCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('perspective-origin:30px 40px');
  C.Add('-webkit-perspective-origin-x:10px');
  C.Add('-webkit-perspective-origin-y:20px');
  C.Apply;
  EXPECT_EQ('10px 20px', C.ComputedValue('perspective-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-y'));
end;

{ so the parts can come from both }
procedure StyleCascadeTest_WebkitPerspectiveOriginMixedCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-perspective-origin-x:10px');
  C.Add('perspective-origin:30px 40px');
  C.Add('-webkit-perspective-origin-y:20px');
  C.Apply;
  EXPECT_EQ('30px 20px', C.ComputedValue('perspective-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-y'));
end;

procedure StyleCascadeTest_WebkitPerspectiveOriginRevert;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-perspective-origin-x:10px');
  C.Add('perspective-origin:30px 40px');
  C.Add('-webkit-perspective-origin-y:20px');
  C.Apply;
  EXPECT_EQ('30px 20px', C.ComputedValue('perspective-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-perspective-origin-y'));
end;

procedure StyleCascadeTest_WebkitTransformOriginCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-transform-origin-x:10px');
  C.Add('-webkit-transform-origin-y:20px');
  C.Add('-webkit-transform-origin-z:30px');
  C.Add('transform-origin:40px 50px 60px');
  C.Apply;
  EXPECT_EQ('40px 50px 60px', C.ComputedValue('transform-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-y'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-z'));
end;

procedure StyleCascadeTest_WebkitTransformOriginReverseCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('transform-origin:40px 50px 60px');
  C.Add('-webkit-transform-origin-x:10px');
  C.Add('-webkit-transform-origin-y:20px');
  C.Add('-webkit-transform-origin-z:30px');
  C.Apply;
  EXPECT_EQ('10px 20px 30px', C.ComputedValue('transform-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-y'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-z'));
end;

procedure StyleCascadeTest_WebkitTransformOriginMixedCascadeOrder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-transform-origin-x:10px');
  C.Add('transform-origin:40px 50px 60px');
  C.Add('-webkit-transform-origin-y:20px');
  C.Add('-webkit-transform-origin-z:30px');
  C.Apply;
  EXPECT_EQ('40px 20px 30px', C.ComputedValue('transform-origin'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-x'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-y'));
  EXPECT_EQ('', C.ComputedValue('-webkit-transform-origin-z'));
end;

{ vertical-align sets this one too }
procedure StyleCascadeTest_VerticalAlignBaselineSource;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('vertical-align: top');
  C.Add('baseline-source: first');
  C.Apply;
  EXPECT_EQ('top', C.ComputedValue('vertical-align'));
  EXPECT_EQ('first', C.ComputedValue('baseline-source'));
end;

procedure StyleCascadeTest_VerticalAlignBaselineSourceReversed;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('baseline-source: first');
  C.Add('vertical-align: top');
  C.Apply;
  EXPECT_EQ('top', C.ComputedValue('vertical-align'));
  EXPECT_EQ('auto', C.ComputedValue('baseline-source'));
end;

procedure StyleCascadeTest_WebkitBoxDecorationBreakOverlap;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-box-decoration-break: slice');
  C.Add('box-decoration-break: clone');
  C.Apply;
  EXPECT_EQ('clone', C.ComputedValue('box-decoration-break'));
  EXPECT_EQ('clone', C.ComputedValue('-webkit-box-decoration-break'));
end;

procedure StyleCascadeTest_WebkitBoxDecorationBreakOverlapReverse;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('box-decoration-break: slice');
  C.Add('-webkit-box-decoration-break: clone');
  C.Apply;
  EXPECT_EQ('clone', C.ComputedValue('box-decoration-break'));
  EXPECT_EQ('clone', C.ComputedValue('-webkit-box-decoration-break'));
end;

{ from left to right, if nothing else is said }
procedure StyleCascadeTest_InitialDirection;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin-inline-start:10px');
  C.Add('margin-inline-end:20px');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('margin-left'));
  EXPECT_EQ('20px', C.ComputedValue('margin-right'));
end;

{ from right to left }
procedure StyleCascadeTest_NonInitialDirection;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('margin-inline-start:10px');
  C.Add('margin-inline-end:20px');
  C.Add('direction:rtl');
  C.Apply;
  EXPECT_EQ('20px', C.ComputedValue('margin-left'));
  EXPECT_EQ('10px', C.ComputedValue('margin-right'));
end;

procedure StyleCascadeTest_InitialWritingMode;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:10px');
  C.Add('block-size:20px');
  C.Apply;
  EXPECT_EQ('10px', C.ComputedValue('width'));
  EXPECT_EQ('20px', C.ComputedValue('height'));
end;

{ lines from top to bottom, so width and height change places }
procedure StyleCascadeTest_NonInitialWritingMode;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('inline-size:10px');
  C.Add('block-size:20px');
  C.Add('writing-mode:vertical-lr');
  C.Apply;
  EXPECT_EQ('20px', C.ComputedValue('width'));
  EXPECT_EQ('10px', C.ComputedValue('height'));
end;

{ a button that the author has painted no longer looks like one of the system }
procedure StyleCascadeTest_HasAuthorBorderLogical;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-appearance: button', TCascadeOrigin.kUserAgent);
  C.Add('border-block-start-color: red', TCascadeOrigin.kUserAgent);
  C.Add('border-block-start-color: green', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_TRUE(C.Style.HasAuthorBorder);
end;

{ what the browser and the user say does not count for that }
procedure StyleCascadeTest_NoAuthorBackgroundOrBorder;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-appearance: button', TCascadeOrigin.kUserAgent);
  C.Add('background-color: red', TCascadeOrigin.kUserAgent);
  C.Add('border-left-color: green', TCascadeOrigin.kUserAgent);
  C.Add('background-clip: padding-box', TCascadeOrigin.kUser);
  C.Add('border-right-color: green', TCascadeOrigin.kUser);
  C.Apply;
  EXPECT_FALSE(C.Style.HasAuthorBackground);
  EXPECT_FALSE(C.Style.HasAuthorBorder);
end;

{ nor what the author took back }
procedure StyleCascadeTest_AuthorBackgroundRevert;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-appearance: button', TCascadeOrigin.kUserAgent);
  C.Add('background-color: red', TCascadeOrigin.kUserAgent);
  C.Add('background-color: revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_FALSE(C.Style.HasAuthorBackground);
end;

procedure StyleCascadeTest_AuthorBorderRevert;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-appearance: button', TCascadeOrigin.kUserAgent);
  C.Add('border-top-color: red', TCascadeOrigin.kUserAgent);
  C.Add('border-top-color: revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_FALSE(C.Style.HasAuthorBorder);
end;

procedure StyleCascadeTest_AuthorBorderRevertLogical;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('-webkit-appearance: button', TCascadeOrigin.kUserAgent);
  C.Add('border-block-start-color: red', TCascadeOrigin.kUserAgent);
  C.Add('border-block-start-color: revert', TCascadeOrigin.kAuthor);
  C.Apply;
  EXPECT_FALSE(C.Style.HasAuthorBorder);
end;

{ characters written as numbers }
procedure StyleCascadeTest_UnicodeEscapeInCustomProperty;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--a: "\65e5\672c"');
  C.Add('content: var(--a)');
  C.Apply;
  EXPECT_EQ('"日本"', C.ComputedValue('content'));
end;

{ anchor() does not work here, and there is nothing behind it }
procedure StyleCascadeTest_RevertToAnchorInvalid;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('top:anchor(top)', TCascadeOrigin.kUser);
  C.Add('top:revert');
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('top'));
end;

procedure StyleCascadeTest_RevertLayerToAnchorInvalid;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('top:anchor(top)', TCascadeOrigin.kAuthor, 1);
  C.Add('top:revert-layer', TCascadeOrigin.kAuthor, 2);
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('top'));
end;

procedure StyleCascadeTest_VarInAnchorInvalid;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x:top');
  C.Add('top:anchor(var(--x))');
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('top'));
end;

procedure StyleCascadeTest_RevertToVarAnchorInvalid;
var C: TTestCascade;
begin
  StartTest;
  C := NewCascade;
  C.Add('--x:top', TCascadeOrigin.kUser);
  C.Add('top:anchor(var(--x))', TCascadeOrigin.kUser);
  C.Add('top:revert');
  C.Apply;
  EXPECT_EQ('auto', C.ComputedValue('top'));
end;

{ lh is the height of a line, which is a circle for the height of a line }
procedure StyleCascadeTest_LhUnitCycle;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('line-height: var(--x)');
  C.Add('--x: 10lh');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--x'));
end;

procedure StyleCascadeTest_SubstitutingLhCycles;
var C: TTestCascade;
begin
  StartTest;
  RegisterProperty('--x', '<length>', '0px', False);
  C := NewCascade;
  C.Add('line-height: var(--x)');
  C.Add('--x: 10lh');
  C.Add('--y: var(--x)');
  C.Add('--z: var(--x,1px)');
  C.Apply;
  EXPECT_EQ('0px', C.ComputedValue('--y'));
  EXPECT_EQ('0px', C.ComputedValue('--z'));
end;

procedure RegisterTests;
begin
  TEST('StyleCascadeTest', 'ApplySingle', StyleCascadeTest_ApplySingle);
  TEST('StyleCascadeTest', 'ApplyImportance', StyleCascadeTest_ApplyImportance);
  TEST('StyleCascadeTest', 'ApplyAll', StyleCascadeTest_ApplyAll);
  TEST('StyleCascadeTest', 'ApplyAllImportance', StyleCascadeTest_ApplyAllImportance);
  TEST('StyleCascadeTest', 'ApplyAllWithPhysicalLonghands', StyleCascadeTest_ApplyAllWithPhysicalLonghands);
  TEST('StyleCascadeTest', 'ApplyCustomProperty', StyleCascadeTest_ApplyCustomProperty);
  TEST('StyleCascadeTest', 'ApplyCustomPropertyVar', StyleCascadeTest_ApplyCustomPropertyVar);
  TEST('StyleCascadeTest', 'InvalidVarReferenceCauseInvalidVariable', StyleCascadeTest_InvalidVarReferenceCauseInvalidVariable);
  TEST('StyleCascadeTest', 'ApplyCustomPropertyFallback', StyleCascadeTest_ApplyCustomPropertyFallback);
  TEST('StyleCascadeTest', 'RegisteredPropertyFallback', StyleCascadeTest_RegisteredPropertyFallback);
  TEST('StyleCascadeTest', 'TypeAgnosticFallback', StyleCascadeTest_TypeAgnosticFallback);
  TEST('StyleCascadeTest', 'VarInFallback', StyleCascadeTest_VarInFallback);
  TEST('StyleCascadeTest', 'VarReferenceInNormalProperty', StyleCascadeTest_VarReferenceInNormalProperty);
  TEST('StyleCascadeTest', 'MultipleVarRefs', StyleCascadeTest_MultipleVarRefs);
  TEST('StyleCascadeTest', 'RegisteredPropertyComputedValue', StyleCascadeTest_RegisteredPropertyComputedValue);
  TEST('StyleCascadeTest', 'RegisteredPropertySyntaxErrorCausesInitial', StyleCascadeTest_RegisteredPropertySyntaxErrorCausesInitial);
  TEST('StyleCascadeTest', 'RegisteredPropertySubstitution', StyleCascadeTest_RegisteredPropertySubstitution);
  TEST('StyleCascadeTest', 'RegisteredPropertyChain', StyleCascadeTest_RegisteredPropertyChain);
  TEST('StyleCascadeTest', 'BasicShorthand', StyleCascadeTest_BasicShorthand);
  TEST('StyleCascadeTest', 'BasicVarShorthand', StyleCascadeTest_BasicVarShorthand);
  TEST('StyleCascadeTest', 'ApplyingPendingSubstitutionFirst', StyleCascadeTest_ApplyingPendingSubstitutionFirst);
  TEST('StyleCascadeTest', 'ApplyingPendingSubstitutionLast', StyleCascadeTest_ApplyingPendingSubstitutionLast);
  TEST('StyleCascadeTest', 'PendingSubstitutionInLogicalShorthand', StyleCascadeTest_PendingSubstitutionInLogicalShorthand);
  TEST('StyleCascadeTest', 'BasicCycle', StyleCascadeTest_BasicCycle);
  TEST('StyleCascadeTest', 'SelfCycle', StyleCascadeTest_SelfCycle);
  TEST('StyleCascadeTest', 'SelfCycleInFallback', StyleCascadeTest_SelfCycleInFallback);
  TEST('StyleCascadeTest', 'SelfCycleInUnusedFallback', StyleCascadeTest_SelfCycleInUnusedFallback);
  TEST('StyleCascadeTest', 'LongCycle', StyleCascadeTest_LongCycle);
  TEST('StyleCascadeTest', 'PartialCycle', StyleCascadeTest_PartialCycle);
  TEST('StyleCascadeTest', 'VarCycleViaFallback', StyleCascadeTest_VarCycleViaFallback);
  TEST('StyleCascadeTest', 'FallbackTriggeredByCycle', StyleCascadeTest_FallbackTriggeredByCycle);
  TEST('StyleCascadeTest', 'RegisteredCycle', StyleCascadeTest_RegisteredCycle);
  TEST('StyleCascadeTest', 'UniversalSyntaxCycle', StyleCascadeTest_UniversalSyntaxCycle);
  TEST('StyleCascadeTest', 'PartiallyRegisteredCycle', StyleCascadeTest_PartiallyRegisteredCycle);
  TEST('StyleCascadeTest', 'ReferencedRegisteredCycle', StyleCascadeTest_ReferencedRegisteredCycle);
  TEST('StyleCascadeTest', 'CycleStillInvalidWithFallback', StyleCascadeTest_CycleStillInvalidWithFallback);
  TEST('StyleCascadeTest', 'CycleInFallbackStillInvalid', StyleCascadeTest_CycleInFallbackStillInvalid);
  TEST('StyleCascadeTest', 'CycleMultiple', StyleCascadeTest_CycleMultiple);
  TEST('StyleCascadeTest', 'CycleMultipleFallback', StyleCascadeTest_CycleMultipleFallback);
  TEST('StyleCascadeTest', 'CycleMultipleUnusedFallback', StyleCascadeTest_CycleMultipleUnusedFallback);
  TEST('StyleCascadeTest', 'CycleReferencedFromStandardProperty', StyleCascadeTest_CycleReferencedFromStandardProperty);
  TEST('StyleCascadeTest', 'CycleReferencedFromShorthand', StyleCascadeTest_CycleReferencedFromShorthand);
  TEST('StyleCascadeTest', 'CycleAttrSimple', StyleCascadeTest_CycleAttrSimple);
  TEST('StyleCascadeTest', 'CycleMultipleAttr', StyleCascadeTest_CycleMultipleAttr);
  TEST('StyleCascadeTest', 'CycleAttrUseFallback', StyleCascadeTest_CycleAttrUseFallback);
  TEST('StyleCascadeTest', 'CycleAttrNotUsedFallback', StyleCascadeTest_CycleAttrNotUsedFallback);
  TEST('StyleCascadeTest', 'CycleAttrWithVar', StyleCascadeTest_CycleAttrWithVar);
  TEST('StyleCascadeTest', 'AttrInvalidArgumentGrammar', StyleCascadeTest_AttrInvalidArgumentGrammar);
  TEST('StyleCascadeTest', 'AttrArgumentGrammarCycle', StyleCascadeTest_AttrArgumentGrammarCycle);
  TEST('StyleCascadeTest', 'EmUnit', StyleCascadeTest_EmUnit);
  TEST('StyleCascadeTest', 'EmUnitCustomProperty', StyleCascadeTest_EmUnitCustomProperty);
  TEST('StyleCascadeTest', 'EmUnitNonCycle', StyleCascadeTest_EmUnitNonCycle);
  TEST('StyleCascadeTest', 'EmUnitCycle', StyleCascadeTest_EmUnitCycle);
  TEST('StyleCascadeTest', 'SubstitutingEmCycles', StyleCascadeTest_SubstitutingEmCycles);
  TEST('StyleCascadeTest', 'RemUnit', StyleCascadeTest_RemUnit);
  TEST('StyleCascadeTest', 'RemUnitCustomProperty', StyleCascadeTest_RemUnitCustomProperty);
  TEST('StyleCascadeTest', 'RemUnitInFontSize', StyleCascadeTest_RemUnitInFontSize);
  TEST('StyleCascadeTest', 'RemUnitInRootFontSizeCycle', StyleCascadeTest_RemUnitInRootFontSizeCycle);
  TEST('StyleCascadeTest', 'Initial', StyleCascadeTest_Initial);
  TEST('StyleCascadeTest', 'Inherit', StyleCascadeTest_Inherit);
  TEST('StyleCascadeTest', 'Unset', StyleCascadeTest_Unset);
  TEST('StyleCascadeTest', 'RevertUA', StyleCascadeTest_RevertUA);
  TEST('StyleCascadeTest', 'RevertStandardProperty', StyleCascadeTest_RevertStandardProperty);
  TEST('StyleCascadeTest', 'RevertCustomProperty', StyleCascadeTest_RevertCustomProperty);
  TEST('StyleCascadeTest', 'RevertChain', StyleCascadeTest_RevertChain);
  TEST('StyleCascadeTest', 'RevertFromAuthorToUA', StyleCascadeTest_RevertFromAuthorToUA);
  TEST('StyleCascadeTest', 'RevertInitialFallback', StyleCascadeTest_RevertInitialFallback);
  TEST('StyleCascadeTest', 'RevertInheritedFallback', StyleCascadeTest_RevertInheritedFallback);
  TEST('StyleCascadeTest', 'RevertRegistered', StyleCascadeTest_RevertRegistered);
  TEST('StyleCascadeTest', 'RevertRegisteredInitialFallback', StyleCascadeTest_RevertRegisteredInitialFallback);
  TEST('StyleCascadeTest', 'RevertRegisteredInheritedFallback', StyleCascadeTest_RevertRegisteredInheritedFallback);
  TEST('StyleCascadeTest', 'RevertUASurrogate', StyleCascadeTest_RevertUASurrogate);
  TEST('StyleCascadeTest', 'RevertWithImportantPhysical', StyleCascadeTest_RevertWithImportantPhysical);
  TEST('StyleCascadeTest', 'RevertWithImportantLogical', StyleCascadeTest_RevertWithImportantLogical);
  TEST('StyleCascadeTest', 'RevertSurrogateChain', StyleCascadeTest_RevertSurrogateChain);
  TEST('StyleCascadeTest', 'CSSWideKeywordsInFallbacks', StyleCascadeTest_CSSWideKeywordsInFallbacks);
  TEST('StyleCascadeTest', 'RegisteredInitial', StyleCascadeTest_RegisteredInitial);
  TEST('StyleCascadeTest', 'SubstituteRegisteredImplicitInitialValue', StyleCascadeTest_SubstituteRegisteredImplicitInitialValue);
  TEST('StyleCascadeTest', 'SubstituteRegisteredUniversal', StyleCascadeTest_SubstituteRegisteredUniversal);
  TEST('StyleCascadeTest', 'SubstituteRegisteredUniversalInvalid', StyleCascadeTest_SubstituteRegisteredUniversalInvalid);
  TEST('StyleCascadeTest', 'SubstituteRegisteredUniversalInitial', StyleCascadeTest_SubstituteRegisteredUniversalInitial);
  TEST('StyleCascadeTest', 'RegisteredExplicitInitial', StyleCascadeTest_RegisteredExplicitInitial);
  TEST('StyleCascadeTest', 'RegisteredExplicitInherit', StyleCascadeTest_RegisteredExplicitInherit);
  TEST('StyleCascadeTest', 'RegisteredExplicitUnset', StyleCascadeTest_RegisteredExplicitUnset);
  TEST('StyleCascadeTest', 'EnvMissingNestedVar', StyleCascadeTest_EnvMissingNestedVar);
  TEST('StyleCascadeTest', 'EnvMissingNestedVarFallback', StyleCascadeTest_EnvMissingNestedVarFallback);
  TEST('StyleCascadeTest', 'EnvMissingFallback', StyleCascadeTest_EnvMissingFallback);
  TEST('StyleCascadeTest', 'ZoomCascadeOrder', StyleCascadeTest_ZoomCascadeOrder);
  TEST('StyleCascadeTest', 'ZoomVsAll', StyleCascadeTest_ZoomVsAll);
  TEST('StyleCascadeTest', 'ZoomReversedCascadeOrder', StyleCascadeTest_ZoomReversedCascadeOrder);
  TEST('StyleCascadeTest', 'ZoomImportant', StyleCascadeTest_ZoomImportant);
  TEST('StyleCascadeTest', 'WritingModeCascadeOrder', StyleCascadeTest_WritingModeCascadeOrder);
  TEST('StyleCascadeTest', 'WritingModeReversedCascadeOrder', StyleCascadeTest_WritingModeReversedCascadeOrder);
  TEST('StyleCascadeTest', 'WritingModePriority', StyleCascadeTest_WritingModePriority);
  TEST('StyleCascadeTest', 'RubyPositionCascadeOrder', StyleCascadeTest_RubyPositionCascadeOrder);
  TEST('StyleCascadeTest', 'RubyPositionReverseCascadeOrder', StyleCascadeTest_RubyPositionReverseCascadeOrder);
  TEST('StyleCascadeTest', 'TextOrientationPriority', StyleCascadeTest_TextOrientationPriority);
  TEST('StyleCascadeTest', 'TextOrientationRevert', StyleCascadeTest_TextOrientationRevert);
  TEST('StyleCascadeTest', 'TextOrientationLegacyKeyword', StyleCascadeTest_TextOrientationLegacyKeyword);
  TEST('StyleCascadeTest', 'WebkitBorderImageCascadeOrder', StyleCascadeTest_WebkitBorderImageCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitBorderImageReverseCascadeOrder', StyleCascadeTest_WebkitBorderImageReverseCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitBorderImageMixedOrder', StyleCascadeTest_WebkitBorderImageMixedOrder);
  TEST('StyleCascadeTest', 'WebkitPerspectiveOriginCascadeOrder', StyleCascadeTest_WebkitPerspectiveOriginCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitPerspectiveOriginReverseCascadeOrder', StyleCascadeTest_WebkitPerspectiveOriginReverseCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitPerspectiveOriginMixedCascadeOrder', StyleCascadeTest_WebkitPerspectiveOriginMixedCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitPerspectiveOriginRevert', StyleCascadeTest_WebkitPerspectiveOriginRevert);
  TEST('StyleCascadeTest', 'WebkitTransformOriginCascadeOrder', StyleCascadeTest_WebkitTransformOriginCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitTransformOriginReverseCascadeOrder', StyleCascadeTest_WebkitTransformOriginReverseCascadeOrder);
  TEST('StyleCascadeTest', 'WebkitTransformOriginMixedCascadeOrder', StyleCascadeTest_WebkitTransformOriginMixedCascadeOrder);
  TEST('StyleCascadeTest', 'VerticalAlignBaselineSource', StyleCascadeTest_VerticalAlignBaselineSource);
  TEST('StyleCascadeTest', 'VerticalAlignBaselineSourceReversed', StyleCascadeTest_VerticalAlignBaselineSourceReversed);
  TEST('StyleCascadeTest', 'WebkitBoxDecorationBreakOverlap', StyleCascadeTest_WebkitBoxDecorationBreakOverlap);
  TEST('StyleCascadeTest', 'WebkitBoxDecorationBreakOverlapReverse', StyleCascadeTest_WebkitBoxDecorationBreakOverlapReverse);
  TEST('StyleCascadeTest', 'InitialDirection', StyleCascadeTest_InitialDirection);
  TEST('StyleCascadeTest', 'NonInitialDirection', StyleCascadeTest_NonInitialDirection);
  TEST('StyleCascadeTest', 'InitialWritingMode', StyleCascadeTest_InitialWritingMode);
  TEST('StyleCascadeTest', 'NonInitialWritingMode', StyleCascadeTest_NonInitialWritingMode);
  TEST('StyleCascadeTest', 'HasAuthorBorderLogical', StyleCascadeTest_HasAuthorBorderLogical);
  TEST('StyleCascadeTest', 'NoAuthorBackgroundOrBorder', StyleCascadeTest_NoAuthorBackgroundOrBorder);
  TEST('StyleCascadeTest', 'AuthorBackgroundRevert', StyleCascadeTest_AuthorBackgroundRevert);
  TEST('StyleCascadeTest', 'AuthorBorderRevert', StyleCascadeTest_AuthorBorderRevert);
  TEST('StyleCascadeTest', 'AuthorBorderRevertLogical', StyleCascadeTest_AuthorBorderRevertLogical);
  TEST('StyleCascadeTest', 'UnicodeEscapeInCustomProperty', StyleCascadeTest_UnicodeEscapeInCustomProperty);
  TEST('StyleCascadeTest', 'RevertToAnchorInvalid', StyleCascadeTest_RevertToAnchorInvalid);
  TEST('StyleCascadeTest', 'RevertLayerToAnchorInvalid', StyleCascadeTest_RevertLayerToAnchorInvalid);
  TEST('StyleCascadeTest', 'VarInAnchorInvalid', StyleCascadeTest_VarInAnchorInvalid);
  TEST('StyleCascadeTest', 'RevertToVarAnchorInvalid', StyleCascadeTest_RevertToVarAnchorInvalid);
  TEST('StyleCascadeTest', 'LhUnitCycle', StyleCascadeTest_LhUnitCycle);
  TEST('StyleCascadeTest', 'SubstitutingLhCycles', StyleCascadeTest_SubstitutingLhCycles);
end;

{ those of the last test }
finalization
  FinishTest;
end.
