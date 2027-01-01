{ selector_query_unittest - do the quick ways of blink.selector_query find the same elements, in the same order, as
  the way that matches every element? Written for this port. Copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE. }
unit selector_query_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, base.rand_util, blink.heap, blink.atomic_string, blink.qualified_name, blink.dom,
  blink.css_selector, blink.selector_query;

const
  { the names that trees and selectors are built from; few enough that the same id comes twice }
  kTags: array[0..5] of UnicodeString = ('div', 'p', 'span', 'a', 'section', 'b');
  kSVGTags: array[0..1] of UnicodeString = ('linearGradient', 'foreignObject');
  kIds: array[0..15] of UnicodeString = ('a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'A', 'B', 'C', 'x', 'y', 'z',
    'id1', 'id2');
  kClasses: array[0..7] of UnicodeString = ('c1', 'c2', 'c3', 'C1', 'big', 'x', 'y', 'z');
  kAttrs: array[0..3] of UnicodeString = ('title', 'type', 'lang', 'data-x');
  kValues: array[0..5] of UnicodeString = ('v1', 'V1', 'v2', 'text', 'TEXT', 'w');

var
  { the elements of the tree that is being built, to pick a root from. No root of the collector, so it is emptied
    before anything is collected }
  Elements: array of TElement;
  ElementCount: LongInt;
  { appends that the tree did not allow }
  FailedAppends: LongInt;

function Rnd(var G: TInsecureRandomGenerator; Range: LongInt): LongInt;
begin
  Result := LongInt(G.RandUint32 mod LongWord(Range));
end;

function Pick(var G: TInsecureRandomGenerator; const Names: array of UnicodeString): UnicodeString;
begin
  Result := Names[Rnd(G, Length(Names))];
end;

{ a new element with a random name, and maybe an id, a class and another attribute }
function MakeElement(var G: TInsecureRandomGenerator; Document: TDocument): TElement;
var
  Name: TQualifiedName;
  Kind: LongInt;
begin
  Kind := Rnd(G, 10);
  if Kind < 6 then
    Name := TQualifiedName.Create(NullAtom, TAtomicString.Create(Pick(G, kTags)), kXHTMLNamespaceURI)
  else if Kind < 8 then
    Name := TQualifiedName.Create(NullAtom, TAtomicString.Create(Pick(G, kSVGTags)), kSVGNamespaceURI)
  else
    Name := TQualifiedName.Create(TAtomicString.Create(Pick(G, kTags)));
  Result := Document.CreateElement(Name);
  if Rnd(G, 3) = 0 then
    Result.SetAttribute(kIdAttr, TAtomicString.Create(Pick(G, kIds)));
  if Rnd(G, 2) = 0 then
    Result.SetAttribute(kClassAttr, TAtomicString.Create(Pick(G, kClasses) + ' ' + Pick(G, kClasses)));
  if Rnd(G, 3) = 0 then
    Result.SetAttribute(TQualifiedName.Create(TAtomicString.Create(Pick(G, kAttrs))),
      TAtomicString.Create(Pick(G, kValues)));
  if ElementCount < Length(Elements) then
  begin
    Elements[ElementCount] := Result;
    Inc(ElementCount);
  end;
end;

{ the children of Parent, and their children, to a depth; now and then a shadow tree of its own }
procedure BuildBelow(var G: TInsecureRandomGenerator; Document: TDocument; Parent: TContainerNode; Depth: LongInt);
var
  I, Count: LongInt;
  Child: TNode;
  Element: TElement;
begin
  Count := 1 + Rnd(G, 4);
  for I := 1 to Count do
  begin
    if Rnd(G, 6) = 0 then
      Child := TText.Create(Document, 'text')
    else
      Child := MakeElement(G, Document);
    if not Parent.AppendChild(Child) then
      Inc(FailedAppends);
    if Child is TElement then
    begin
      Element := TElement(Child);
      if (Rnd(G, 8) = 0) and (Depth < 3) then
        BuildBelow(G, Document, Element.AttachShadow, Depth + 1);
      if Depth < 3 then
        BuildBelow(G, Document, Element, Depth + 1);
    end;
  end;
end;

{ a document with a random tree, and the root to ask: the document, an element of it, a fragment that is not in it,
  a shadow tree, or an element that stands alone }
procedure BuildRound(var G: TInsecureRandomGenerator; out Document: TDocument; out Root: TContainerNode);
var
  Host: TElement;
  Fragment: TDocumentFragment;
begin
  Document := TDocument.Create;
  { one in four pages is an old one, and one in eight is XML }
  if Rnd(G, 4) = 0 then
    Document.CompatibilityMode := kQuirksMode;
  if Rnd(G, 8) = 0 then
    Document.IsXML := True;
  if Length(Elements) < 256 then
    SetLength(Elements, 256);
  ElementCount := 0;
  case Rnd(G, 6) of
    0, 1:
    begin
      Root := Document;
      Host := MakeElement(G, Document);
      if not Document.AppendChild(Host) then
        Inc(FailedAppends);
      BuildBelow(G, Document, Host, 0);
    end;
    2:
    begin
      Host := MakeElement(G, Document);
      if not Document.AppendChild(Host) then
        Inc(FailedAppends);
      BuildBelow(G, Document, Host, 0);
      if ElementCount > 0 then
        Root := Elements[Rnd(G, ElementCount)]
      else
        Root := Document;
    end;
    3:
    begin
      Fragment := TDocumentFragment.Create(Document);
      Root := Fragment;
      BuildBelow(G, Document, Fragment, 0);
    end;
    4:
    begin
      Host := MakeElement(G, Document);
      if not Document.AppendChild(Host) then
        Inc(FailedAppends);
      BuildBelow(G, Document, Host, 0);
      Root := Host.AttachShadow;
      BuildBelow(G, Document, Root, 0);
    end;
    else
    begin
      Root := MakeElement(G, Document);
      BuildBelow(G, Document, Root, 0);
    end;
  end;
end;

{ a compound that can stand on the right of a selector }
function GenRest(var G: TInsecureRandomGenerator): UnicodeString;
begin
  case Rnd(G, 8) of
    0: Result := '.' + Pick(G, kClasses);
    1: Result := Pick(G, kTags);
    2: Result := '[title]';
    3: Result := '[type=' + Pick(G, kValues) + ']';
    4: Result := '#' + Pick(G, kIds);
    5: Result := '.' + Pick(G, kClasses) + '.' + Pick(G, kClasses);
    6: Result := Pick(G, kTags) + '.' + Pick(G, kClasses);
    else Result := ':first-child';
  end;
end;

{ a selector, most of them of the kinds that have a quick way }
function GenSelector(var G: TInsecureRandomGenerator): UnicodeString;
var
  Id: UnicodeString;
begin
  Id := '#' + Pick(G, kIds);
  case Rnd(G, 20) of
    0: Result := Id;
    1: Result := '.' + Pick(G, kClasses);
    2: Result := Pick(G, kTags);
    3: Result := '[title]';
    4: Result := '[type=' + Pick(G, kValues) + ']';
    5: Result := '[lang=' + Pick(G, kValues) + ' i]';
    6: Result := '*';
    7: Result := Id + ' ' + GenRest(G);
    8: Result := Id + ' > ' + GenRest(G);
    9: Result := Id + ' + ' + GenRest(G);
    10: Result := Id + ' ~ ' + GenRest(G);
    11: Result := Id + ' ' + GenRest(G) + ' ' + GenRest(G);
    12: Result := Id + ' > ' + GenRest(G) + ' ' + GenRest(G);
    13: Result := Id + ' ' + GenRest(G) + ' + ' + GenRest(G);
    14: Result := GenRest(G) + ', ' + GenRest(G);
    15: Result := Id + ', ' + GenRest(G);
    16: Result := ':scope > ' + GenRest(G);
    17: Result := ':scope ' + GenRest(G);
    18: Result := GenRest(G) + ':not(' + GenRest(G) + ')';
    else Result := GenRest(G) + ' ' + GenRest(G);
  end;
end;

function SameNodes(const A, B: TNodes): Boolean;
var
  I: LongInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 0 to High(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

{ one round: a random tree and a random selector, asked both ways, for all and for the first only. Everything that is
  made here may go when this procedure ends, so the collector is only called outside it }
procedure RunRound(var G: TInsecureRandomGenerator; var Wrong, WrongOne, Skipped, NonEmpty: LongInt);
var
  Document: TDocument;
  Root: TContainerNode;
  List: TCSSSelectorList;
  Fast, Slow: TNodes;
begin
  BuildRound(G, Document, Root);
  List := SelectorListOf(GenSelector(G), Root.GetDocument);
  if List = nil then
  begin
    Inc(Skipped);
    Exit;
  end;
  Fast := FindAll(Root, List, False);
  Slow := FindAll(Root, List, False, True);
  if not SameNodes(Fast, Slow) then
    Inc(Wrong);
  if Length(Slow) > 0 then
    Inc(NonEmpty);
  Fast := FindAll(Root, List, True);
  Slow := FindAll(Root, List, True, True);
  if not SameNodes(Fast, Slow) then
    Inc(WrongOne);
end;

{ 3000 random trees and selectors, with doubled ids, shadow trees, fragments and pages in quirks mode, must give the
  same elements in the same order both ways, and also for only the first one }
procedure SelectorQueryTest_Random;
const
  kRounds = 3000;
var
  G: TInsecureRandomGenerator;
  Round, Wrong, WrongOne, Skipped, NonEmpty, QuickBefore: LongInt;
begin
  G.ReseedForTesting(32452867);
  Wrong := 0;
  WrongOne := 0;
  Skipped := 0;
  NonEmpty := 0;
  FailedAppends := 0;
  QuickBefore := QuickWayCount;
  for Round := 1 to kRounds do
  begin
    RunRound(G, Wrong, WrongOne, Skipped, NonEmpty);
    if Round mod 200 = 0 then
    begin
      SetLength(Elements, 0);
      CollectAllGarbage;
    end;
  end;
  EXPECT_EQ(0, Wrong);
  EXPECT_EQ(0, WrongOne);
  EXPECT_EQ(0, FailedAppends);
  EXPECT_TRUE(Skipped < kRounds div 4, 'most selectors can be read');
  EXPECT_TRUE(NonEmpty > kRounds div 4, 'the selectors find something');
  EXPECT_TRUE(QuickWayCount - QuickBefore > kRounds div 4, 'the quick ways were taken');
  SetLength(Elements, 0);
  CollectAllGarbage;
end;

{ --- small trees by hand, for each quick way and for each place that must not take one --- }

var
  { the tree that the directed tests ask, and the root they ask from }
  TestDocument: TDocument;
  TestRoot: TContainerNode;
  DirectWrong: LongInt;

{ the selector must give the same elements both ways, and so many of them; ExpectQuick says whether a quick way must
have answered it }
procedure CheckBoth(const Text: UnicodeString; ExpectQuick: Boolean; ExpectCount: LongInt);
var
  List: TCSSSelectorList;
  Before: LongInt;
  Fast, Slow: TNodes;
begin
  List := SelectorListOf(Text, TestRoot.GetDocument);
  EXPECT_TRUE(List <> nil, UTF8Encode(Text));
  if List = nil then
    Exit;
  Before := QuickWayCount;
  Fast := FindAll(TestRoot, List, False);
  Slow := FindAll(TestRoot, List, False, True);
  if not SameNodes(Fast, Slow) then
    Inc(DirectWrong);
  EXPECT_EQ(ExpectCount, Length(Fast), UTF8Encode(Text));
  Fast := FindAll(TestRoot, List, True);
  Slow := FindAll(TestRoot, List, True, True);
  if not SameNodes(Fast, Slow) then
    Inc(DirectWrong);
  { for the first only, one if there is any }
  if ExpectCount = 0 then
    EXPECT_EQ(0, Length(Fast), UTF8Encode(Text))
  else
    EXPECT_EQ(1, Length(Fast), UTF8Encode(Text));
  if ExpectQuick then
    EXPECT_EQ(Before + 2, QuickWayCount, UTF8Encode(Text))
  else
    EXPECT_EQ(Before, QuickWayCount, UTF8Encode(Text));
end;

function NewElement(const Tag, Id, ClassName: UnicodeString): TElement;
begin
  Result := TestDocument.CreateElement(TQualifiedName.Create(NullAtom, TAtomicString.Create(Tag),
    kXHTMLNamespaceURI));
  if Id <> '' then
    Result.SetAttribute(kIdAttr, TAtomicString.Create(Id));
  if ClassName <> '' then
    Result.SetAttribute(kClassAttr, TAtomicString.Create(ClassName));
end;

procedure Add(Parent: TContainerNode; Child: TElement);
begin
  if not Parent.AppendChild(Child) then
    Inc(FailedAppends);
end;

{ a tree with three elements of one id, and selectors for each way. A document takes only one element, so all of the
  tree stands below one root }
procedure SelectorQueryTest_QuickWays;
var
  Page, Outer, P1, C1, P4, Box, S1, C2, S2, P2, P3, C3: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestRoot := TestDocument;
  Page := NewElement('div', '', '');
  Add(TestDocument, Page);
  Outer := NewElement('div', 'outer', '');
  Add(Page, Outer);
  P1 := NewElement('p', 'a', 'x');
  Add(Outer, P1);
  C1 := NewElement('span', '', 'x');
  Add(P1, C1);
  P4 := NewElement('p', '', 'y');
  Add(Outer, P4);
  Box := NewElement('div', '', 'y');
  Add(Outer, Box);
  S1 := NewElement('span', 'b', 'x');
  Add(Box, S1);
  C2 := NewElement('b', '', 'x');
  Add(S1, C2);
  S2 := NewElement('span', 'a', 'y');
  Add(Box, S2);
  P2 := NewElement('p', 'c', '');
  Add(Outer, P2);
  P3 := NewElement('p', 'a', '');
  Add(Page, P3);
  C3 := NewElement('i', '', 'x');
  Add(P3, C3);
  { a lone part, also with three elements of the id }
  CheckBoth('#a', True, 3);
  CheckBoth('.x', True, 5);
  CheckBoth('p', True, 4);
  CheckBoth('[title]', True, 0);
  CheckBoth('[type=text]', True, 0);
  CheckBoth('*', True, 12);
  { one #id further left, and only what is below it }
  CheckBoth('#outer .x', True, 4);
  CheckBoth('#outer > .x', True, 1);
  CheckBoth('#b .x', True, 1);
  CheckBoth('#outer .y .x', True, 2);
  CheckBoth('#missing .x', True, 0);
  { three have the id: the one walk goes below each of them }
  CheckBoth('#a .x', True, 2);
  { for + and ~ every element is asked, as before }
  CheckBoth('#b + .y', False, 1);
  CheckBoth('#b ~ .y', False, 1);
  CheckBoth('#a + .y', False, 1);
  { a tie that no quick way knows, and a list with commas }
  CheckBoth('#outer .x + .y', False, 2);
  CheckBoth('#b, .y', False, 4);
  { :scope means the root }
  CheckBoth(':scope > .x', False, 0);
  TestRoot := Outer;
  CheckBoth(':scope > .x', False, 1);
  { the id is on the root itself, which is not below it, so every element is asked }
  CheckBoth('#outer .x', False, 4);
  CheckBoth('#b .x', True, 1);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ the same id on elements one after the other and one inside the other, with matches inside both, for all and for
  the first only }
procedure SelectorQueryTest_DoubledIds;
var
  Page, A1, M1, A2, M2, A3, M3, B, N: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestRoot := TestDocument;
  Page := NewElement('div', '', '');
  Add(TestDocument, Page);
  { one after the other }
  A1 := NewElement('div', 'dup', '');
  Add(Page, A1);
  M1 := NewElement('p', '', 'x');
  Add(A1, M1);
  A2 := NewElement('div', 'dup', '');
  Add(Page, A2);
  M2 := NewElement('p', '', 'x');
  Add(A2, M2);
  { one inside the other; the inner one has the class too, and matches by the outer one }
  A3 := NewElement('div', 'dup', '');
  Add(Page, A3);
  M3 := NewElement('p', '', 'x');
  Add(A3, M3);
  B := NewElement('span', 'dup', 'x');
  Add(A3, B);
  N := NewElement('b', '', 'x');
  Add(B, N);
  CheckBoth('#dup .x', True, 5);
  CheckBoth('#dup', True, 4);
  { from the outer of the two inside one another: it is not below itself, so every element below it is asked }
  TestRoot := A3;
  CheckBoth('#dup .x', False, 3);
  { from the inner one: the same, and only what is below it can match }
  TestRoot := B;
  CheckBoth('#dup .x', False, 1);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ in quirks mode the case of ids and classes does not matter }
procedure SelectorQueryTest_Quirks;
var
  Page, E1, C1, E2: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestDocument.CompatibilityMode := kQuirksMode;
  TestRoot := TestDocument;
  Page := NewElement('div', '', '');
  Add(TestDocument, Page);
  E1 := NewElement('div', 'A', 'Big');
  Add(Page, E1);
  C1 := NewElement('span', '', 'x');
  Add(E1, C1);
  E2 := NewElement('span', 'a', 'big');
  Add(Page, E2);
  { both have the id, whatever the case }
  CheckBoth('#a', True, 2);
  CheckBoth('#A', True, 2);
  CheckBoth('.big', True, 2);
  CheckBoth('.BIG', True, 2);
  { and so two have it: the one walk goes below both }
  CheckBoth('#a .x', True, 1);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ the same names in a document that is not in quirks mode: the case counts }
procedure SelectorQueryTest_NoQuirks;
var
  Page, E1, C1, E2: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestRoot := TestDocument;
  Page := NewElement('div', '', '');
  Add(TestDocument, Page);
  E1 := NewElement('div', 'A', 'Big');
  Add(Page, E1);
  C1 := NewElement('span', '', 'x');
  Add(E1, C1);
  E2 := NewElement('span', 'a', 'big');
  Add(Page, E2);
  CheckBoth('#a', True, 1);
  CheckBoth('#A', True, 1);
  CheckBoth('.big', True, 1);
  CheckBoth('.BIG', True, 0);
  CheckBoth('#A .x', True, 1);
  { the one with the id has nothing below it }
  CheckBoth('#a .x', True, 0);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ a shadow tree, and the same id in it and outside it }
procedure SelectorQueryTest_Shadow;
var
  Host, Light, Inner, InnerX: TElement;
  Shadow: TShadowRoot;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestRoot := TestDocument;
  Host := NewElement('div', 'h', '');
  Add(TestDocument, Host);
  Light := NewElement('p', '', 'x');
  Add(Host, Light);
  Shadow := Host.AttachShadow;
  Inner := NewElement('span', 'h', '');
  Add(Shadow, Inner);
  InnerX := NewElement('b', '', 'x');
  Add(Shadow, InnerX);
  { from the document the host is the one with the id, and what is below it in the light tree matches }
  CheckBoth('#h .x', True, 1);
  CheckBoth('#h', True, 1);
  { from the shadow tree the element inside it is the one, and the host is not asked for an id }
  TestRoot := Shadow;
  CheckBoth('#h .x', True, 0);
  CheckBoth('#h', True, 1);
  { from the host itself the host is not below the root, so every element is asked }
  TestRoot := Host;
  CheckBoth('#h .x', False, 1);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ a root that is not in the document }
procedure SelectorQueryTest_Fragment;
var
  Fragment: TDocumentFragment;
  F1, F2, Alone, AloneChild, InDoc: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestRoot := TestDocument;
  { the same id in the document and in the fragment }
  InDoc := NewElement('div', 'o', '');
  Add(TestDocument, InDoc);
  Fragment := TDocumentFragment.Create(TestDocument);
  F1 := NewElement('div', 'o', '');
  Add(Fragment, F1);
  F2 := NewElement('p', '', 'x');
  Add(F1, F2);
  Alone := NewElement('div', 'o', '');
  AloneChild := NewElement('p', '', 'x');
  Add(Alone, AloneChild);
  TestRoot := Fragment;
  CheckBoth('#o .x', True, 1);
  CheckBoth('#o', True, 1);
  CheckBoth('#missing .x', True, 0);
  { an element that stands alone: it is not below itself, so every element is asked }
  TestRoot := Alone;
  CheckBoth('#o .x', False, 1);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

{ in a document of XML the case of the names of elements counts }
procedure SelectorQueryTest_XML;
var
  Page, E1, E2: TElement;
begin
  FailedAppends := 0;
  DirectWrong := 0;
  TestDocument := TDocument.Create;
  TestDocument.IsXML := True;
  TestRoot := TestDocument;
  Page := TestDocument.CreateElement(TQualifiedName.Create(TAtomicString.Create('page')));
  Add(TestDocument, Page);
  E1 := TestDocument.CreateElement(TQualifiedName.Create(TAtomicString.Create('Foo')));
  Add(Page, E1);
  E2 := TestDocument.CreateElement(TQualifiedName.Create(TAtomicString.Create('foo')));
  Add(Page, E2);
  CheckBoth('Foo', True, 2);
  CheckBoth('foo', True, 2);
  CheckBoth('FOO', True, 2);
  CheckBoth('*', True, 3);
  EXPECT_EQ(0, DirectWrong);
  EXPECT_EQ(0, FailedAppends);
  CollectAllGarbage;
end;

procedure RegisterTests;
begin
  TEST('SelectorQueryTest', 'Random', SelectorQueryTest_Random);
  TEST('SelectorQueryTest', 'QuickWays', SelectorQueryTest_QuickWays);
  TEST('SelectorQueryTest', 'DoubledIds', SelectorQueryTest_DoubledIds);
  TEST('SelectorQueryTest', 'Quirks', SelectorQueryTest_Quirks);
  TEST('SelectorQueryTest', 'NoQuirks', SelectorQueryTest_NoQuirks);
  TEST('SelectorQueryTest', 'Shadow', SelectorQueryTest_Shadow);
  TEST('SelectorQueryTest', 'Fragment', SelectorQueryTest_Fragment);
  TEST('SelectorQueryTest', 'XML', SelectorQueryTest_XML);
end;

end.
