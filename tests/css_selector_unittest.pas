{ css_selector_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/css_selector_test.cc. Copyright 2014 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Those that take a style sheet in the original read only the selectors here.
  Left out: Representations, which counts the rules of a sheet. }
unit css_selector_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.atomic_string, blink.qualified_name, blink.css_parser_mode, blink.css_parser_context,
  blink.css_tokenizer, blink.css_selector, blink.css_selector_parser;

{ stands for the rule outside, which & refers to }
type
  TTestParent = class(TNestingParent)
  public
    List: TCSSSelectorList;
    function FirstSelector: PCSSSelector; override;
  end;

  { a selector of two parts, made by hand }
  TTwoSelectors = array[0..1] of TCSSSelector;

function TTestParent.FirstSelector: PCSSSelector;
begin
  Result := List.First;
end;

{ in a rule with the selectors of Parent, if that is not nil }
function Parse(const Text: UnicodeString; NestingType: TCSSNestingType = TCSSNestingType.kNone;
  Parent: TCSSSelectorList = nil; const DefaultNamespace: UnicodeString = '*'): TCSSSelectorList;
var
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
  Rule: TTestParent;
begin
  Options.Context := TCSSParserContext.Create(kHTMLStandardMode);
  Options.Namespaces := TCSSNamespaces.Create;
  Options.Namespaces.Add(NullAtom, TAtomicString.Create(DefaultNamespace));
  Options.NestingType := NestingType;
  if Parent <> nil then
  begin
    Rule := TTestParent.Create;
    Rule.List := Parent;
    Options.ParentRule := Rule;
  end;
  Stream.Init(Text);
  Result := TCSSSelectorList.Create(ParseSelector(Stream, Options));
end;

{ do both count the same when two rules want the same thing? }
procedure ExpectSameSpecificity(const A, B: UnicodeString);
begin
  EXPECT_EQ(Parse(B).First.Specificity, Parse(A).First.Specificity, UTF8Encode(A));
end;

{ does it depend on whether a link was visited? }
function HasLink(const Text: UnicodeString): Boolean;
begin
  Result := Parse(Text).First.HasLinkOrVisited;
end;

{ the strongest one in the list counts }
procedure Specificity_Is;
begin
  ExpectSameSpecificity('.a :is(.b, div.c)', '.a div.c');
  ExpectSameSpecificity('.a :is(.c#d, .e)', '.a .c#d');
  ExpectSameSpecificity(':is(.e+.f, .g>.b, .h)', '.e+.f');
  ExpectSameSpecificity('.a :is(.e+.f, .g>.b, .h#i)', '.a .h#i');
  ExpectSameSpecificity('.a+:is(.b+span.f, :is(.c>.e, .g))', '.a+.b+span.f');
  ExpectSameSpecificity('div > :is(div:where(span:where(.b ~ .c)))', 'div > div');
  ExpectSameSpecificity(':is(.c + .c + .c, .b + .c:not(span), .b + .c + .e)', '.c + .c + .c');
end;

{ :where() counts nothing at all }
procedure Specificity_Where;
begin
  ExpectSameSpecificity('.a :where(.b, div.c)', '.a');
  ExpectSameSpecificity('.a :where(.c#d, .e)', '.a');
  ExpectSameSpecificity(':where(.e+.f, .g>.b, .h)', '*');
  ExpectSameSpecificity('.a :where(.e+.f, .g>.b, .h#i)', '.a');
  ExpectSameSpecificity('div > :where(.b+span.f, :where(.c>.e, .g))', 'div');
  ExpectSameSpecificity('div > :where(div:is(span:is(.b ~ .c)))', 'div');
  ExpectSameSpecificity(':where(.c + .c + .c, .b + .c:not(span), .b + .c + .e)', '*');
end;

{ only what is within it counts, and the part itself }
procedure Specificity_Slotted;
begin
  ExpectSameSpecificity('::slotted(.a)', '.a::first-line');
  ExpectSameSpecificity('::slotted(*)', '::first-line');
end;

{ the host counts like a class, together with what is in the brackets }
procedure Specificity_Host;
begin
  ExpectSameSpecificity(':host', '.host');
  ExpectSameSpecificity(':host(.a)', '.host .a');
  ExpectSameSpecificity(':host(div#a.b)', '.host div#a.b');
end;

{ the same for an element further out }
procedure Specificity_HostContext;
begin
  ExpectSameSpecificity(':host-context(.a)', '.host-context .a');
  ExpectSameSpecificity(':host-context(div#a.b)', '.host-context div#a.b');
end;

{ as strong as the strongest one in the list }
procedure Specificity_Not;
begin
  ExpectSameSpecificity(':not(div)', ':is(div)');
  ExpectSameSpecificity(':not(.a)', ':is(.a)');
  ExpectSameSpecificity(':not(div.a)', ':is(div.a)');
  ExpectSameSpecificity('.a :not(.b, div.c)', '.a :is(.b, div.c)');
  ExpectSameSpecificity('.a :not(.c#d, .e)', '.a :is(.c#d, .e)');
  ExpectSameSpecificity('.a :not(.e+.f, .g>.b, .h#i)', '.a :is(.e+.f, .g>.b, .h#i)');
  ExpectSameSpecificity(':not(.c + .c + .c, .b + .c:not(span), .b + .c + .e)',
    ':is(.c + .c + .c, .b + .c:not(span), .b + .c + .e)');
end;

{ the same for what must be found within the element }
procedure Specificity_Has;
begin
  ExpectSameSpecificity(':has(div)', 'div');
  ExpectSameSpecificity(':has(div)', '* div');
  ExpectSameSpecificity(':has(~ div)', '* ~ div');
  ExpectSameSpecificity(':has(> .a)', '* > .a');
  ExpectSameSpecificity(':has(+ div.a)', '* + div.a');
  ExpectSameSpecificity('.a :has(.b, div.c)', '.a div.c');
  ExpectSameSpecificity('.a :has(.c#d, .e)', '.a .c#d');
  ExpectSameSpecificity(':has(.e+.f, .g>.b, .h)', '.e+.f');
  ExpectSameSpecificity('.a :has(.e+.f, .g>.b, .h#i)', '.a .h#i');
  ExpectSameSpecificity('div > :has(div, div:where(span:where(.b ~ .c)))', 'div > div');
  ExpectSameSpecificity(':has(.c + .c + .c, .b + .c:not(span), .b + .c + .e)', '.c + .c + .c');
end;

{ names alone do not matter, but the state does, however deep it is }
procedure HasLinkOrVisited;
begin
  EXPECT_FALSE(HasLink('tag'));
  EXPECT_FALSE(HasLink('visited'));
  EXPECT_FALSE(HasLink('link'));
  EXPECT_FALSE(HasLink('.a'));
  EXPECT_FALSE(HasLink('#a:is(visited)'));
  EXPECT_FALSE(HasLink(':not(link):hover'));
  EXPECT_FALSE(HasLink(':hover'));
  EXPECT_FALSE(HasLink(':is(:hover)'));
  EXPECT_FALSE(HasLink(':not(:is(:hover))'));
  EXPECT_TRUE(HasLink(':visited'));
  EXPECT_TRUE(HasLink(':link'));
  EXPECT_TRUE(HasLink(':visited:link'));
  EXPECT_TRUE(HasLink(':not(:visited)'));
  EXPECT_TRUE(HasLink(':not(:link)'));
  EXPECT_TRUE(HasLink(':not(:is(:link))'));
  EXPECT_TRUE(HasLink(':is(:link)'));
  EXPECT_TRUE(HasLink(':is(.a, .b, :is(:visited))'));
  EXPECT_TRUE(HasLink('::cue(:visited)'));
  EXPECT_TRUE(HasLink('::cue(:link)'));
  EXPECT_TRUE(HasLink(':host(:link)'));
  EXPECT_TRUE(HasLink(':host-context(:link)'));
end;

{ numbers so large that the calculation must not overflow }
procedure OverflowRareDataMatchNth;
var Selector: TCSSSelector;
begin
  Selector.SetNth(1, -1, nil);
  EXPECT_FALSE(Selector.MatchNth(High(LongInt)));
  Selector.SetNth(1, Low(LongInt), nil);
  EXPECT_FALSE(Selector.MatchNth(0));
  Selector.SetNth(-1, Low(LongInt), nil);
  EXPECT_FALSE(Selector.MatchNth(1));
  Selector.SetNth(Low(LongInt), 10, nil);
  EXPECT_FALSE(Selector.MatchNth(2));
end;

{ the namespace of the page }
procedure CueDefaultNamespace;
var Part: PCSSSelector;
begin
  Part := Parse('video::cue(b)', TCSSNestingType.kNone, nil, 'http://www.w3.org/1999/xhtml').First;
  EXPECT_TRUE(Part.PseudoType = kPseudoCue);
  EXPECT_EQ('b', Part.SelectorList.First.TagQName.LocalName.Text);
  { what is in a subtitle has no namespace }
  EXPECT_EQ('*', Part.SelectorList.First.TagQName.NamespaceURI.Text);
end;

{ a list with nothing in it stays one when it is copied }
procedure CopyInvalidList;
var List: TCSSSelectorList;
begin
  List := TCSSSelectorList.Create(nil);
  EXPECT_FALSE(List.IsValid);
  EXPECT_FALSE(List.Copy.IsValid);
end;

{ so does one with a selector }
procedure CopyValidList;
var List: TCSSSelectorList;
begin
  List := Parse('.a');
  EXPECT_TRUE(List.IsValid);
  EXPECT_TRUE(List.Copy.IsValid);
end;

{ there is no first one }
procedure FirstInInvalidList;
begin
  EXPECT_TRUE(TCSSSelectorList.Create(nil).First = nil);
end;

{ div in :scope, made by hand }
function DivAndScope(Relation: TRelationType; IsImplicit: Boolean): TTwoSelectors;
begin
  Result[0] := TCSSSelector.CreateTag(THTMLTag.kDivTag);
  Result[1] := TCSSSelector.CreatePseudo(TAtomicString.Create('scope'), IsImplicit);
  Result[0].Relation := Relation;
  Result[1].IsLastInComplexSelector := True;
end;

{ what was added by the parser is not written }
procedure ImplicitPseudoDescendant;
var Selector: TTwoSelectors;
begin
  Selector := DivAndScope(kDescendant, True);
  EXPECT_EQ('div', Selector[0].SelectorText);
end;

{ and it does not count }
procedure ImplicitScopeSpecificity;
var Selector: TTwoSelectors;
begin
  Selector := DivAndScope(kChild, True);
  EXPECT_EQ('> div', Selector[0].SelectorText);
  EXPECT_EQ(kTagSpecificity, Selector[0].Specificity);
end;

{ what the author wrote is written and counts }
procedure ExplicitScopeSpecificity;
var Selector: TTwoSelectors;
begin
  Selector := DivAndScope(kChild, False);
  EXPECT_EQ(':scope > div', Selector[0].SelectorText);
  EXPECT_EQ(kTagSpecificity or kClassLikeSpecificity, Selector[0].Specificity);
end;

{ & is replaced by the selector of the rule outside }
procedure SelectorTextExpandingPseudoReferences_Parent;
var A, B: TCSSSelectorList;

  procedure Expect(const Text, Plain, Expanded: UnicodeString; Parent: TCSSSelectorList);
  var Part: PCSSSelector;
  begin
    { both ways to write it }
    Part := Parse(Text, TCSSNestingType.kNesting, Parent).First;
    EXPECT_EQ(Plain, Part.SelectorText);
    EXPECT_EQ(Expanded, Part.SelectorTextExpandingPseudoReferences(0));
  end;

begin
  { a rule in a rule in a rule }
  A := Parse('.a');
  B := Parse('.b', TCSSNestingType.kNesting, A);
  EXPECT_EQ('& .b', B.SelectorsText);
  EXPECT_EQ(':is(.a) .b', B.First.SelectorTextExpandingPseudoReferences(0));
  Expect('.c', '& .c', ':is(:is(.a) .b) .c', B);
  Expect('&.c', '&.c', ':is(:is(.a) .b).c', B);
  Expect('.c:has(&)', '.c:has(&)', '.c:has(:is(:is(.a) .b))', B);
  Expect('.f:has(> &)', '.f:has(> &)', '.f:has(> :is(.d .e))', Parse('.d .e'));
end;

{ :scope is replaced by a name that belongs to one certain rule }
procedure SelectorTextExpandingPseudoReferences_Scope;

  procedure Expect(const Expanded, Text: UnicodeString);
  begin
    EXPECT_EQ(Expanded, Parse(Text).First.SelectorTextExpandingPseudoReferences(42));
  end;

begin
  Expect('.a .b :has(.c)', '.a .b :has(.c)');
  Expect(':-internal-scope-42', ':scope');
  Expect('.a:-internal-scope-42', '.a:scope');
  Expect('.a :-internal-scope-42', '.a :scope');
  Expect(':-internal-scope-42.a', ':scope.a');
  Expect(':is(.a, :-internal-scope-42)', ':is(.a, :scope)');
  Expect(':not(.a, :-internal-scope-42)', ':not(.a, :scope)');
  Expect(':not(.a, :-internal-scope-42):where(:-internal-scope-42, :-internal-scope-42):-internal-scope-42',
    ':not(.a, :scope):where(:scope, :scope):scope');
  Expect(':has(.b:not(:-internal-scope-42 .a *))', ':has(.b:not(:scope .a *))');
end;

{ it was added by the parser, but is written here }
procedure SelectorTextExpandingPseudoReferences_ImplicitScope;
var Part: PCSSSelector;
begin
  Part := Parse('.b', TCSSNestingType.kScope).First;
  EXPECT_EQ('.b', Part.SelectorText);
  EXPECT_EQ(':-internal-scope-99 .b', Part.SelectorTextExpandingPseudoReferences(99));
end;

{ :has() next to :host has to look into the tree of the host }
procedure CheckHasArgumentMatchInShadowTreeFlag;

  { Marks has a letter for each part, from the right compound to the left: + for
    a :has() that looks in the shadow tree, - for one that does not, a dot for
    all others }
  procedure Expect(const Text, Marks: UnicodeString);
  var
    Part: PCSSSelector;
    Got: UnicodeString;
  begin
    Part := Parse(Text).First;
    EXPECT_EQ(Text, Part.SelectorText);
    Got := '';
    while Part <> nil do
    begin
      if Part.PseudoType <> kPseudoHas then Got := Got + '.'
      else if Part.HasArgumentMatchInShadowTree then Got := Got + '+'
      else Got := Got + '-';
      Part := Part.NextSimpleSelector;
    end;
    EXPECT_EQ(Marks, Got, UTF8Encode(Text));
  end;

begin
  Expect(':host:has(.a)', '.+');
  Expect(':has(.a):host', '+.');
  Expect(':host:has(.a):has(.b)', '.++');
  Expect(':has(.a):has(.b):host', '++.');
  Expect(':host:has(.a) .b', '..+');
  Expect(':has(.a):host .b', '.+.');
  Expect(':host:has(.a):has(.b) .c', '..++');
  Expect(':has(.a):has(.b):host .c', '.++.');
  Expect(':host :has(.a)', '-.');
  Expect(':host :has(.a) .b', '.-.');
  Expect(':host:has(.a):host(.b):has(.c):host-context(.d):has(.e) :has(.f)', '-.+.+.+');
  Expect(':has(.a):host:has(.b):host(.c):has(.d):host-context(.e) :has(.f)', '-+.+.+.');
end;

procedure RegisterTests;
begin
  TEST('CSSSelector', 'Specificity_Is', Specificity_Is);
  TEST('CSSSelector', 'Specificity_Where', Specificity_Where);
  TEST('CSSSelector', 'Specificity_Slotted', Specificity_Slotted);
  TEST('CSSSelector', 'Specificity_Host', Specificity_Host);
  TEST('CSSSelector', 'Specificity_HostContext', Specificity_HostContext);
  TEST('CSSSelector', 'Specificity_Not', Specificity_Not);
  TEST('CSSSelector', 'Specificity_Has', Specificity_Has);
  TEST('CSSSelector', 'HasLinkOrVisited', HasLinkOrVisited);
  TEST('CSSSelector', 'OverflowRareDataMatchNth', OverflowRareDataMatchNth);
  TEST('CSSSelector', 'CueDefaultNamespace', CueDefaultNamespace);
  TEST('CSSSelector', 'CopyInvalidList', CopyInvalidList);
  TEST('CSSSelector', 'CopyValidList', CopyValidList);
  TEST('CSSSelector', 'FirstInInvalidList', FirstInInvalidList);
  TEST('CSSSelector', 'ImplicitPseudoDescendant', ImplicitPseudoDescendant);
  TEST('CSSSelector', 'ImplicitScopeSpecificity', ImplicitScopeSpecificity);
  TEST('CSSSelector', 'ExplicitScopeSpecificity', ExplicitScopeSpecificity);
  TEST('CSSSelector', 'SelectorTextExpandingPseudoReferences_Parent', SelectorTextExpandingPseudoReferences_Parent);
  TEST('CSSSelector', 'SelectorTextExpandingPseudoReferences_Scope', SelectorTextExpandingPseudoReferences_Scope);
  TEST('CSSSelector', 'SelectorTextExpandingPseudoReferences_ImplicitScope',
    SelectorTextExpandingPseudoReferences_ImplicitScope);
  TEST('CSSSelector', 'CheckHasArgumentMatchInShadowTreeFlag', CheckHasArgumentMatchInShadowTreeFlag);
end;

end.
