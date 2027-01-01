{ selector_checker_unittest - matches the selectors in tests/selectors against
  the elements of the pages there, and compares it with what Chromium 150 finds.
  See tools/selector_matching.py. And tests for what a page cannot ask: those
  of @scope are after Chromium 150's third_party/blink/renderer/core/css/
  selector_checker_test.cc. Copyright 2014-2023 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit selector_checker_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.atomic_string, blink.dom, blink.html_document_parser, blink.css_parser_mode,
  blink.css_parser_context, blink.css_tokenizer, blink.computed_style_constants, blink.css_selector,
  blink.css_selector_parser, blink.style_rule, blink.css_parser, blink.selector_checker, blink.selector_filter;

{ a selector, and which elements Chromium finds with it }
type
  TSelectorTest = record
    Selector: AnsiString;
    { for each page }
    Answers: array[0..2] of AnsiString;
  end;

const
  {$i selector_matching_data.inc}

{ reads selectors as they stand in a style sheet }
function ParseList(const Text: UnicodeString; Mode: TCSSParserMode): TCSSSelectorList;
var
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
begin
  Stream.Init(Text);
  Options.Context := TCSSParserContext.Create(Mode, True);
  Result := TCSSSelectorList.Create(ParseSelector(Stream, Options));
end;

{ the numbers of the elements that match, with spaces between them. The filter may not say of any of them that it cannot
  match }
function MatchingElements(Document: TDocument; const Selector: UnicodeString; Checker: TSelectorChecker; Filter:
  TSelectorFilter): UnicodeString;
var
  List: TCSSSelectorList;
  Context: TSelectorCheckingContext;
  Number: LongInt;
begin
  { old pages do not look at capitals in names }
  if Document.InQuirksMode then List := ParseList(Selector, kHTMLQuirksMode)
  else List := ParseList(Selector, kHTMLStandardMode);
  if not List.IsValid then Exit('-');
  Result := '';
  Number := 0;
  Context := Default(TSelectorCheckingContext);
  { the document is what :scope means here }
  Context.Scope := Document;
  Context.Element := NextElement(Document);
  while Context.Element <> nil do
  begin
    Context.Selector := List.First;
    while Context.Selector <> nil do
    begin
      { selectors for parts like ::before match no element }
      if not Context.Selector.MatchesPseudoElement and Checker.Match(Context) then
      begin
        Filter.SetParent(ParentForFilter(Context.Element));
        EXPECT_FALSE(Filter.FastRejects(CollectIdentifierHashes(Context.Selector)), Selector);
        if Result <> '' then Result := Result + ' ';
        Result := Result + UnicodeString(IntToStr(Number));
        { one of the selectors is enough }
        Break;
      end;
      Context.Selector := TCSSSelectorList.Next(Context.Selector);
    end;
    Inc(Number);
    Context.Element := NextElement(Context.Element);
  end;
end;

{ each selector on each page }
procedure SelectorCheckerTest_AsChromium;
var
  Page: LongInt;
  Document: TDocument;
  Checker: TSelectorChecker;
  Filter: TSelectorFilter;
  Test: TSelectorTest;
begin
  for Page := 0 to High(kPages) do
  begin
    Document := ParseHTMLDocument(UTF8Decode(kPages[Page]));
    Checker := TSelectorChecker.Create;
    Filter := TSelectorFilter.Create;
    try
      for Test in kSelectorTests do
        EXPECT_EQ(UTF8Decode(Test.Answers[Page]), MatchingElements(Document, UTF8Decode(Test.Selector), Checker,
          Filter),
          IntToStr(Page) + ' ' + Test.Selector);
    finally
      Filter.Free;
      Checker.Free;
    end;
  end;
end;

{ --- the filter, after Blink's selector_filter_test.cc --- }

{ How many names must be around an element that the selector matches. }
function Around(const Selector: UnicodeString): LongInt;
begin
  Result := CollectIdentifierHashes(ParseList(Selector, kHTMLStandardMode).First).Count;
end;

procedure SelectorFilterTest_Around;
begin
  { what the element itself has is not around it }
  EXPECT_EQ(0, Around('.a#b[c]'));
  EXPECT_EQ(0, Around('* .a'));
  EXPECT_EQ(2, Around('div.b .a'));
  EXPECT_EQ(3, Around('#x > [y] .z > .a'));
  { brothers are not either, but what is around them is }
  EXPECT_EQ(0, Around('.b + .c ~ .a'));
  EXPECT_EQ(1, Around('.x .b + .c ~ .a'));
  { of several it can be any }
  EXPECT_EQ(2, Around(':is(.b.c) .a'));
  EXPECT_EQ(1, Around(':where(.b) .a'));
  EXPECT_EQ(0, Around(':is(.b, .c) .a'));
  EXPECT_EQ(0, Around(':not(.b) :has(.c) .a'));
  { these are looked at by themselves }
  EXPECT_EQ(0, Around('[class] [id] [style] .a'));
  { no more than four }
  EXPECT_EQ(4, Around('.b .c .d .e .f .a'));
end;

{ One filter for several places of a document, as when the styles of all elements are made. }
procedure SelectorFilterTest_Moves;
var
  Document: TDocument;
  Filter: TSelectorFilter;

  { Does it let the selector through for the element with this id? }
  function MayMatch(const Id, Selector: UnicodeString): Boolean;
  begin
    Filter.SetParent(ParentForFilter(Document.GetElementById(TAtomicString.Create(Id))));
    Result := not Filter.FastRejects(CollectIdentifierHashes(ParseList(Selector, kHTMLStandardMode).First));
  end;

begin
  Document := ParseHTMLDocument('<!DOCTYPE html><div class="One"><p id=a><b id=b></b></p></div>' +
    '<ul title=x><li id=c><i id=d></i></li></ul>');
  Filter := TSelectorFilter.Create;
  try
    EXPECT_TRUE(MayMatch('b', '.One > p b'));
    { an old page takes small letters for the same, so the filter does it always }
    EXPECT_TRUE(MayMatch('b', '.one #a b'));
    EXPECT_FALSE(MayMatch('b', 'ul b'));
    EXPECT_FALSE(MayMatch('a', 'p p'));
    EXPECT_TRUE(MayMatch('d', '[title] li i'));
    EXPECT_FALSE(MayMatch('d', '.one i'));
    { an id is no class }
    EXPECT_FALSE(MayMatch('d', '.c i'));
    EXPECT_TRUE(MayMatch('b', 'body .one b'));
  finally
    Filter.Free;
  end;
end;

{ the elements that the first rule in @scope matches, by their id, with how far they are from its root }
function InScope(const Page, Rule: UnicodeString): UnicodeString;
var
  Document: TDocument;
  Checker: TSelectorChecker;
  Scope, Outer: TStyleRuleScope;
  Context: TSelectorCheckingContext;
  Match: TSelectorMatchResult;
begin
  { the first rule of the style sheet }
  Document := ParseHTMLDocument('<!DOCTYPE html>' + Page);
  Scope := ParseRule(Rule, TCSSParserContext.Create(kHTMLStandardMode, True)) as TStyleRuleScope;
  Context := Default(TSelectorCheckingContext);
  Context.StyleScope := Scope.StyleScope.CopyWithParent(nil, Document.Body);
  { one @scope can stand in another }
  while Scope.ChildRules[0] is TStyleRuleScope do
  begin
    Outer := Scope;
    Scope := Outer.ChildRules[0] as TStyleRuleScope;
    Context.StyleScope := Scope.StyleScope.CopyWithParent(Context.StyleScope, Document.Body);
  end;
  Context.Scope := Document;
  Context.Selector := Scope.ChildRules[0].FirstSelector;
  Context.Element := NextElement(Document);
  Checker := TSelectorChecker.Create;
  Result := '';
  while Context.Element <> nil do
  begin
    if Checker.Match(Context, Match) then
      { the id and how far it is }
      Result := Result + UnicodeString(Context.Element.GetIdAttribute) + UnicodeString(IntToStr(Match.Proximity)) + ' ';
    Context.Element := NextElement(Context.Element);
  end;
  Checker.Free;
end;

{ which elements are found within a part of the page }
procedure SelectorCheckerTest_Scope;
const
  kPage = '<div id=a class=a><div id=b class=b><div id=c class=a><p id=d class=c></p></div></div></div><p id=e></p>';
begin
  EXPECT_EQ('d1 ', InScope(kPage, '@scope (.a) { p { } }'));
  EXPECT_EQ('a0 c0 ', InScope(kPage, '@scope (.a) { :scope { } }'));
  EXPECT_EQ('d1 ', InScope(kPage, '@scope (.a) { :scope > p { } }'));
  { & means the same here }
  EXPECT_EQ('d1 ', InScope(kPage, '@scope (.a) { & > p { } }'));
  EXPECT_EQ('', InScope(kPage, '@scope (.b) { :scope > p { } }'));
  EXPECT_EQ('d2 ', InScope(kPage, '@scope (.b) { .a p { } }'));
  { up to a limit, which is not in it }
  EXPECT_EQ('b1 ', InScope(kPage, '@scope (#a) to (.a) { div { } :scope { } }'));
  EXPECT_EQ('', InScope(kPage, '@scope (.b) to (p) { p { } }'));
  EXPECT_EQ('b1 c2 ', InScope(kPage, '@scope (#a) to (:scope > .b > .a > p) { div:not(:scope) { } }'));
  { without a beginning it is the element that the style sheet is in }
  EXPECT_EQ('d4 e1 ', InScope(kPage, '@scope { p { } }'));
  { one in the other }
  EXPECT_EQ('d1 ', InScope(kPage, '@scope (.b) { @scope (.a) { p { } } }'));
  EXPECT_EQ('', InScope(kPage, '@scope (.b) { @scope (#a) { p { } } }'));
  EXPECT_EQ('c0 ', InScope(kPage, '@scope (.b) { @scope (:scope > .a) { :scope { } } }'));
end;

{ parts of an element that the page does not name }
procedure SelectorCheckerTest_PseudoElements;
var
  Element: TElement;
  Checker: TSelectorChecker;

  { None: which one is there a rule for? }
  function Match(const Selector: UnicodeString; PseudoId: TPseudoId; out Found: TPseudoId): Boolean;
  var
    Context: TSelectorCheckingContext;
    Match: TSelectorMatchResult;
  begin
    Context := Default(TSelectorCheckingContext);
    Context.Element := Element;
    Context.PseudoId := PseudoId;
    Context.Selector := ParseList(Selector, kHTMLStandardMode).First;
    Result := Checker.Match(Context, Match);
    Found := Match.DynamicPseudo;
  end;

var Found: TPseudoId;
begin
  Element := ParseHTMLDocument('<p class=a></p>').Body.FirstElementChild;
  Checker := TSelectorChecker.Create;
  { asks for the element itself }
  EXPECT_TRUE(Match('p', kPseudoIdNone, Found));
  EXPECT_EQ(Ord(kPseudoIdNone), Ord(Found));
  EXPECT_FALSE(Match('p', kPseudoIdBefore, Found));
  { the element matches, and has a rule for such a part }
  EXPECT_TRUE(Match('body > p.a::before', kPseudoIdNone, Found));
  EXPECT_EQ(Ord(kPseudoIdBefore), Ord(Found));
  EXPECT_TRUE(Match('body > p.a::before', kPseudoIdBefore, Found));
  EXPECT_FALSE(Match('body > p.a::before', kPseudoIdAfter, Found));
  EXPECT_FALSE(Match('div::before', kPseudoIdBefore, Found));
  EXPECT_TRUE(Match('::first-line', kPseudoIdFirstLine, Found));
  { a part of a part, and not of the element }
  EXPECT_FALSE(Match('p::before::marker', kPseudoIdMarker, Found));
  Checker.Free;
end;

procedure RegisterTests;
begin
  TEST('SelectorCheckerTest', 'AsChromium', SelectorCheckerTest_AsChromium);
  TEST('SelectorFilterTest', 'Around', SelectorFilterTest_Around);
  TEST('SelectorFilterTest', 'Moves', SelectorFilterTest_Moves);
  TEST('SelectorCheckerTest', 'Scope', SelectorCheckerTest_Scope);
  TEST('SelectorCheckerTest', 'PseudoElements', SelectorCheckerTest_PseudoElements);
end;

end.
