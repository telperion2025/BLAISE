{ layout_tree_unittest - tests of blink.layout_tree_builder, blink.layout_object and
  blink.counters_attachment_context. After Chromium 150's third_party/blink/renderer/core/dom/text_test.cc,
  dom/first_letter_pseudo_element_test.cc, layout/layout_inline_test.cc, layout/layout_object_test.cc,
  layout/layout_text_test.cc, layout/layout_block_flow_test.cc and layout/list/list_marker_test.cc. Copyright 2014-2025
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Those named LayoutTreeTest and CountersTest are our own: what is in them is what Chromium's rules for anonymous boxes
  and counters give. Left out is what changes a page that has been laid out, and what asks for places. }
unit layout_tree_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.dom, blink.computed_style_constants, blink.layout_object, layout_test_page;

{ what is in the body }
procedure ExpectTree(const Expected, Html: UnicodeString; const Css: UnicodeString = '');
var
  Child: TLayoutObject;
  Whole: UnicodeString;
begin
  { the page has only these rules }
  LoadPage('<style>' + Css + '</style><body>' + Html);
  Whole := '';
  Child := LayoutObjectOf(LayoutView.Document.Body).FirstChild;
  while Child <> nil do
  begin
    if Whole <> '' then Whole := Whole + ' ';
    Whole := Whole + Tree(Child);
    Child := Child.NextSibling;
  end;
  EXPECT_EQ(Expected, Whole);
end;

{ --- text_test --- }

{ a text of nothing but spaces has a box only where the spaces could be seen }
procedure TextTest_TextLayoutObjectIsNeeded_Whitespace;
begin
  { after nothing in a block; in an inline }
  ExpectTree('DIV:BlockFlow', '<div> </div>');
  ExpectTree('SPAN:Inline(" ")', '<span> </span>');
  { after an inline, a text with a space at its end, a text, a block, a br }
  ExpectTree('I:Inline " " "b"', '<i></i> <!---->b');
  ExpectTree('"a " "b"', 'a <!----> <!---->b');
  ExpectTree('"a" " " "b"', 'a<!----> <!---->b');
  ExpectTree('DIV:BlockFlow DIV:BlockFlow', '<div></div> <div></div>');
  ExpectTree('BR:BR "b"', '<br> <!---->b');
  { a float is as if it were not there }
  ExpectTree('"a " I:BlockFlow "b"', 'a <i></i> <!---->b', 'i { float: left }');
end;

{ here all spaces count }
procedure TextTest_TextLayoutObjectIsNeeded_PreserveNewLine;
begin
  ExpectTree('DIV:BlockFlow(" ")', '<div> </div>', 'div { white-space: pre }');
  ExpectTree('DIV:BlockFlow(" ")', '<div> </div>', 'div { white-space: pre-line }');
  ExpectTree('DIV:BlockFlow(" ")', '<div> </div>', 'div { white-space: pre-wrap }');
end;

{ what is in it is for browsers that do not know the element }
procedure TextTest_TextLayoutObjectIsNeeded_CannotHaveChildren;
begin
  ExpectTree('IFRAME:Replaced', '<iframe>dummy</iframe>');
end;

{ --- anonymous boxes --- }

{ a block takes either only blocks or only text, so the rest goes into boxes without an element }
procedure LayoutTreeTest_BlockAmongInlines;
begin
  ExpectTree('BlockFlow("a") DIV:BlockFlow("b") BlockFlow("c" I:Inline("d"))', 'a<div>b</div>c<i>d</i>');
  { floats go with the inlines around them, but do not make a block by themselves }
  ExpectTree('BlockFlow("a" U:BlockFlow) P:BlockFlow U:BlockFlow P:BlockFlow',
    'a<u></u><p></p><u></u><p></p>', 'u { float: left }');
  ExpectTree('P:BlockFlow BlockFlow(U:BlockFlow "a" U:BlockFlow) P:BlockFlow',
    '<p></p><u></u>a<u></u><p></p>', 'u { float: left }');
end;

{ a block within an inline }
procedure LayoutInlineTest_BlockInInline;
begin
  ExpectTree('SPAN:Inline("a" BlockFlow(DIV:BlockFlow("b") P:BlockFlow) "c")', '<span>a<div>b</div><p></p>c</span>');
end;

{ each child of a flex box or a grid is a block, but spaces between them are nothing }
procedure LayoutBlockFlowTest_NoAnonymousContainer;
begin
  ExpectTree('DIV:FlexibleBox(BlockFlow("a") B:BlockFlow("b") BlockFlow("c "))', '<div>a<b>b</b>c </div>',
    'div { display: flex }');
  ExpectTree('DIV:Grid(B:BlockFlow B:BlockFlow)', '<div> <b></b> <b></b> </div>', 'div { display: grid }');
end;

{ the parts of a table that the page does not have are added }
procedure LayoutTreeTest_TableParts;
begin
  ExpectTree('TABLE:Table(TBODY:TableSection(TR:TableRow(TD:TableCell("a") TD:TableCell)))',
    '<table> <tr> <td>a</td> <td></td> </tr> </table>');
  ExpectTree('Table(TableSection(TableRow(B:TableCell("a") B:TableCell("b"))))', '<b>a</b> <b>b</b>',
    'b { display: table-cell }');
  ExpectTree('I:Inline(Table(TableSection(B:TableRow(TableCell("a")))))', '<i><b>a</b></i>',
    'b { display: table-row }');
  ExpectTree('P:Table(TableSection(TableRow(TableCell("a" I:Inline("b") U:BlockFlow))))', '<p>a<i>b</i><u></u></p>',
    'p { display: table } u { display: inline-block }');
  ExpectTree('P:Table(B:TableCaption TableSection(TableRow(TableCell("x"))) B:TableCaption)',
    '<p><b></b>x<b></b></p>', 'p { display: table } b { display: table-caption }');
  { a column takes nothing but columns }
  ExpectTree('P:Table(B:TableColumn(I:TableColumn))', '<p><b>x<i>y</i><u></u></b></p>',
    'p { display: table } b { display: table-column-group } i { display: table-column }');
end;

{ an element without a box, whose children have some }
procedure LayoutTreeTest_DisplayContents;
begin
  ExpectTree('"a" "b" "c"', 'a<div>b</div>c', 'div { display: contents }');
  { what is inherited from it needs a box that has it }
  ExpectTree('"a" Inline("b") "c"', 'a<div>b</div>c', 'div { display: contents; color: red }');
  ExpectTree('"a" ::before("x") ::after("y")', 'a<div></div>',
    'div { display: contents } div::before { content: "x" } div::after { content: "y" }');
end;

{ what is not to be seen has no box }
procedure LayoutTreeTest_NotRendered;
begin
  ExpectTree('"a"', 'a<b>b</b><script>c</script>', 'b { display: none }');
  ExpectTree('DIV:BlockFlow', '<div>a<b>b</b></div>', 'div { content-visibility: hidden }');
end;

{ a place where a word may be cut, which has an empty text }
procedure LayoutTextTest_WordBreakElement;
begin
  ExpectTree('"foo " "" " bar"', 'foo <wbr> bar');
end;

procedure HTMLNoScriptElementTest_IsShownWithoutScripts;
const
  kHtml = '<body>a<noscript><i>b</i></noscript>';
begin
  ExpectTree('"a" NOSCRIPT:Inline(I:Inline("b"))', 'a<noscript><i>b</i></noscript>');
  { a page with scripts does not show it }
  LoadPage(kHtml, False, True);
  EXPECT_TRUE(LayoutObjectOf(LayoutView.Document.Body).FirstChild.NextSibling = nil, 'with scripts it is not');
end;

{ --- content --- }

{ content that comes from the style sheet }
procedure LayoutTreeTest_Content;
begin
  ExpectTree('P:BlockFlow(::before("ab") "c" ::after("d"))', '<p title=b>c</p>',
    'p::before { content: "a" attr(title) } p::after { content: "d" / "alt" }');
  ExpectTree('P:BlockFlow(::before(""))', '<p></p>', 'p::before { content: "" } p::after { content: none }');
  ExpectTree('P:BlockFlow(::before(Image))', '<p></p>', 'p::before { content: url(a.png) }');
  ExpectTree('P:Image', '<p>a</p>', 'p { content: url(a.png) }');
end;

{ quotation marks, others for those within others }
procedure LayoutTreeTest_Quotes;
begin
  ExpectTree('Q:Inline(::before(Quote("“")) "a" Q:Inline(::before(Quote("‘")) "b" ::after(Quote("’"))) ' +
    '::after(Quote("”")))', '<q>a<q>b</q></q>');
  ExpectTree('P:BlockFlow(::before(Quote("<")) ::after(Quote(">"))) P:BlockFlow(::before(Quote("<")) ' +
    '::after(Quote(">")))', '<p></p><p></p>',
    'p { quotes: "<" ">" } p::before { content: open-quote } p::after { content: close-quote }');
  { close-quote without an open one is nothing }
  ExpectTree('P:BlockFlow(::before(Quote("")))', '<p></p>', 'p::before { content: close-quote }');
end;

{ --- lists --- }

{ what stands before each item of a list }
procedure ListMarkerTest_Kinds;
begin
  ExpectTree('UL:BlockFlow(LI:BlockFlow(::marker("• ") "a"))', '<ul><li>a</ul>');
  ExpectTree('UL:BlockFlow(LI:BlockFlow(::marker("• ") "a"))', '<ul><li>a</ul>', 'ul { list-style: inside }');
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::marker("iv. ") "a") LI:BlockFlow(::marker("v. ")))',
    '<ol start=4><li>a<li></ol>', 'ol { list-style: lower-roman }');
  ExpectTree('LI:BlockFlow LI:BlockFlow(::marker("- "))',
    '<li><li class=b>', 'li { list-style: none } .b { list-style-type: "- " }');
end;

{ a picture, or anything else that the style sheet says }
procedure ListMarkerTest_Image;
begin
  ExpectTree('LI:BlockFlow(::marker(Image))', '<li>', 'li { list-style: none url(a.png) }');
  ExpectTree('LI:BlockFlow(::marker("x" "1"))', '<li>', 'li::marker { content: "x" counter(list-item) }');
  ExpectTree('LI:BlockFlow', '<li>', 'li::marker { content: none }');
end;

{ the number of an item, which the page can change }
procedure ListMarkerTest_Numbers;
begin
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::marker("3. ")) LI:BlockFlow(::marker("2. ")) LI:BlockFlow(::marker("1. ")))',
    '<ol reversed><li><li><li></ol>');
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::marker("1. ")) LI:BlockFlow(::marker("7. ")) ' +
    'DIV:BlockFlow(LI:BlockFlow(::marker("8. "))))', '<ol><li></li><li value=7></li><div><li></div></ol>');
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::marker("1. ") OL:BlockFlow(LI:BlockFlow(::marker("1. ")))) ' +
    'LI:BlockFlow(::marker("2. ")))', '<ol><li><ol><li></ol><li></ol>');
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::marker("5. ")) LI:BlockFlow(::marker("10. ")) LI:BlockFlow(::marker("9. ")))',
    '<ol><li><li class=a><li class=b></ol>',
    'li { counter-increment: list-item 5 } .b { counter-set: list-item 9 }');
  { an inline can be one too, and a pseudo-element }
  ExpectTree('B:Inline(::marker("1. ") "a") B:Inline(::marker("2. ") "b")', '<b>a</b><b>b</b>',
    'b { display: inline list-item; list-style-type: decimal }');
  ExpectTree('P:BlockFlow(::before(::marker("1. ") "x") BlockFlow(::after("y")))', '<p></p>',
    'p::before { display: list-item; content: "x"; list-style-type: decimal } p::after { content: "y" }');
end;

{ --- counters --- }

{ counts lists within lists }
procedure CountersTest_Nesting;
begin
  ExpectTree('OL:BlockFlow(LI:BlockFlow(::before("1")) LI:BlockFlow(BlockFlow(::before("2")) ' +
    'OL:BlockFlow(LI:BlockFlow(::before("2.1")) LI:BlockFlow(::before("2.2")))) LI:BlockFlow(::before("3")))',
    '<ol><li><li><ol><li><li></ol><li></ol>', 'li { counter-increment: n } ol { counter-reset: n; list-style: none } ' +
    'li::before { content: counters(n, ".") }');
end;

{ chapters and their parts }
procedure CountersTest_ScopeOfSiblings;
begin
  { a counter reaches the brothers after it }
  ExpectTree('H1:BlockFlow(::before("1")) H2:BlockFlow(::before("1" "." "1")) H2:BlockFlow(::before("1" "." "2")) ' +
    'H1:BlockFlow(::before("2")) H2:BlockFlow(::before("2" "." "1"))', '<h1></h1><h2></h2><h2></h2><h1></h1><h2></h2>',
    'body { counter-reset: a } h1 { counter-increment: a; counter-reset: b } h2 { counter-increment: b } ' +
    'h1::before { content: counter(a) } h2::before { content: counter(a) "." counter(b) }');
end;

{ a counter with a value, one that was never set, and one with another way to write it }
procedure CountersTest_SetAndStyle;
begin
  ExpectTree('P:BlockFlow(::before("0")) P:BlockFlow(::before("VII")) P:BlockFlow(::before(""))',
    '<p id=a></p><p id=b></p><p id=c></p>', 'p { counter-set: n 7 } #a::before { content: counter(m) } ' +
    '#b::before { content: counter(n, upper-roman) } #c::before { content: counter(n, none) }');
end;

{ what is counted within the element does not count outside of it }
procedure CountersTest_StyleContainment;
begin
  ExpectTree('P:BlockFlow(B:Inline) DIV:BlockFlow(BlockFlow(B:Inline) P:BlockFlow(::before("1"))) ' +
    'P:BlockFlow(::before("1"))',
    '<p class=n><b></b></p><div><b></b><p></p></div><p></p>', 'body { counter-reset: n } b { counter-increment: n } ' +
    'div { contain: style } p:not(.n)::before { content: counter(n) }');
end;

{ --- first_letter_pseudo_element_test --- }

{ the first letter gets a box of its own }
procedure FirstLetterPseudoElementTest_AppendDataToSpace;
begin
  LoadPage('<style>div::first-letter { color: red; }</style><div><b id=sample> <!---->xyz</b></div>');
  EXPECT_EQ(UnicodeString(#10'LayoutInline B id="sample"'#10'  +--LayoutText #text " "'#10 +
    '  +--LayoutInline ::first-letter'#10'  |  +--LayoutTextFragment (anonymous) ("x")'#10 +
    '  +--LayoutTextFragment #text "xyz" ("yz")'#10), ToSimpleLayoutTree(BoxOf('sample')));
end;

{ the first line is in a block without an element, which has no first letter }
procedure FirstLetterPseudoElementTest_EmptySpanOnly;
begin
  ExpectTree('DIV:BlockFlow(P:BlockFlow(B:Inline) BlockFlow("abc"))', '<div><p><b></b></p>abc</div>',
    'p::first-letter { color: red; }');
end;

{ letters that need two code units must not be cut in two }
procedure FirstLetterPseudoElementTest_UnicodePairBreaking;
begin
  ExpectTree('P:BlockFlow(::first-letter("' + #$D800#$DD00'A'#$D800#$DD00#$D800#$DD00 + '") "B")',
    '<p>' + #$D800#$DD00'A'#$D800#$DD00#$D800#$DD00'B' + '</p>', 'p::first-letter { color: red }');
  { with nothing after it there is still a rest }
  ExpectTree('P:BlockFlow(::first-letter("' + #$D83D#$DE31 + '") "")', '<p>' + #$D83D#$DE31 + '</p>',
    'p::first-letter { color: red }');
end;

{ Expected is the text that the first letter comes from }
procedure ExpectFirstLetter(const Html, Expected: UnicodeString);
var Box, Rest: TLayoutObject;
begin
  LoadPage('<style>p::first-letter { color: red }</style><p id=p>' + Html + '</p>');
  Box := BoxOf('p').FirstChild;
  { looks for it in the whole paragraph }
  while (Box <> nil) and (Box.PseudoId <> kPseudoIdFirstLetter) do Box := Box.NextInPreOrder(BoxOf('p'));
  if (Box = nil) or (Expected = '') then
  begin
    EXPECT_TRUE((Box = nil) = (Expected = ''), Html);
    Exit;
  end;
  Rest := Box.NextSibling;
  EXPECT_EQ(Expected, TLayoutTextFragment(Rest).CompleteText);
end;

{ signs before the letter belong to it, but a space between them ends it }
procedure FirstLetterTextTest_All;
begin
  ExpectFirstLetter('F', 'F');
  ExpectFirstLetter(' F', ' F');
  ExpectFirstLetter('.', '');
  ExpectFirstLetter(' ', '');
  ExpectFirstLetter('. F', '');
  ExpectFirstLetter('<span> </span>', '');
  ExpectFirstLetter('<span> F </span>', ' F ');
  ExpectFirstLetter(' <span>.</span>.F', '.');
  ExpectFirstLetter('..<span></span>F', '..');
  ExpectFirstLetter('..<span> </span>F', '');
  ExpectFirstLetter('.<span>.F</span>F', '.');
  ExpectFirstLetter('. <span>F</span>', '');
  ExpectFirstLetter('.<span>..</span>F', '.');
  ExpectFirstLetter('.<span>..</span> F', '');
  ExpectFirstLetter('.<span>..</span>', '');
  ExpectFirstLetter('<span>..</span>F', '..');
  ExpectFirstLetter('<span></span>F', 'F');
  ExpectFirstLetter('<span>   </span>F', 'F');
  ExpectFirstLetter('<span><span>.</span></span><span>F</span>', '.');
  ExpectFirstLetter('<span> <span> </span></span> <span>F</span>', 'F');
  ExpectFirstLetter('<span><span>.</span><span> </span></span><span>F</span>', '');
end;

{ --- the text itself --- }

procedure LayoutTextTest_TransformedText;
begin
  ExpectTree('P:BlockFlow("Hello  World It''s Q&A")', '<p>hello  world it''s q&amp;A</p>',
    'p { text-transform: capitalize }');
  ExpectTree('P:BlockFlow("Ab" I:Inline("cd") " " I:Inline("Ef"))', '<p>ab<i>cd</i> <i>ef</i></p>',
    'p { text-transform: capitalize }');
  { Turkish has two kinds of i, and the German letter becomes two }
  ExpectTree('P:BlockFlow("STRASSE İ")', '<p lang=tr>straße i</p>', 'p { text-transform: uppercase }');
  { passwords }
  ExpectTree('P:BlockFlow("•••")', '<p>abc</p>', 'p { -webkit-text-security: disc }');
end;

{ a box that lies elsewhere does not go on with the word before it }
procedure LayoutTextTest_TransformedTextWithCapitalizationAfterInlineAbsolute;
begin
  ExpectTree('"a" SPAN:BlockFlow("B")', 'a<span>b</span>', 'span { position: absolute; text-transform: capitalize }');
end;

{ --- layout_object_test --- }

{ which box the place of another one is measured from }
procedure LayoutObjectTest_ContainingBlock;
var Body, Root: TLayoutObject;
begin
  { usually the block around it }
  LoadPage('<body><b id=foo style="display: block"></b>');
  Body := LayoutObjectOf(LayoutView.Document.Body);
  Root := LayoutObjectOf(LayoutView.Document.DocumentElement);
  EXPECT_TRUE(LayoutView.ContainingBlock = nil, 'of the view');
  EXPECT_TRUE(Body.ContainingBlock = Root, 'of the body');
  EXPECT_TRUE(Root.ContainingBlock = LayoutView, 'of the root');
  EXPECT_TRUE(BoxOf('foo').ContainingBlock = Body, 'of a block');
  { those that are put somewhere go by the window }
  LoadPage('<body><b id=foo style="position: absolute"></b><b id=bar style="position: fixed"></b>');
  EXPECT_TRUE(BoxOf('foo').ContainingBlock = LayoutView, 'absolute');
  EXPECT_TRUE(BoxOf('bar').ContainingBlock = LayoutView, 'fixed');
  { unless something around them has a place of its own }
  LoadPage('<div id=a style="transform: scale(2)"><b id=b style="position: relative"><i id=c style="position: ' +
    'absolute"></i><i id=d style="position: fixed"></i></b></div>');
  EXPECT_TRUE(BoxOf('c').Container = BoxOf('b'), 'an inline that is relative');
  EXPECT_TRUE(BoxOf('c').ContainingBlock = BoxOf('a'), 'the block around it');
  EXPECT_TRUE(BoxOf('d').ContainingBlock = BoxOf('a'), 'fixed within a transform');
end;

{ what is in a flex box or has a fixed place does not float }
procedure LayoutObjectTest_FloatUnderBlock;
begin
  LoadPage('<style>.f { float: left } #flex { display: flex }</style><div id=a class=f></div>' +
    '<div id=flex><div id=b class=f></div></div><span id=c style="position: absolute" class=f></span>');
  EXPECT_TRUE(BoxOf('a').IsFloating, 'a float');
  EXPECT_FALSE(BoxOf('b').IsFloating, 'in a flex box');
  EXPECT_FALSE(BoxOf('c').IsFloating, 'absolute');
  EXPECT_TRUE(BoxOf('c').IsOutOfFlow, 'absolute');
end;

{ --- the window --- }

{ some styles of the body belong to the whole window }
procedure LayoutTreeTest_PropagatesToViewport;
begin
  LoadPage('<style>body { overflow: hidden; direction: rtl; background: red }</style><body><div id=a></div>');
  EXPECT_FALSE(LayoutObjectOf(LayoutView.Document.Body).HasNonVisibleOverflow);
  EXPECT_FALSE(LayoutView.Style.IsLeftToRight);
  EXPECT_FALSE(LayoutObjectOf(LayoutView.Document.DocumentElement).Style.IsLeftToRight);
  EXPECT_TRUE(LayoutView.HasNonVisibleOverflow, 'the window');
  { but not if the page keeps what is in the root to itself }
  LoadPage('<style>html { contain: paint } body { overflow: hidden; direction: rtl }</style><body>');
  EXPECT_TRUE(LayoutObjectOf(LayoutView.Document.Body).HasNonVisibleOverflow, 'the body');
  EXPECT_TRUE(LayoutView.Style.IsLeftToRight, 'the window');
end;

{ the first line of a block looks different }
procedure LayoutTreeTest_FirstLineStyle;
var Text: TLayoutObject;
begin
  LoadPage('<style>#a::first-line { color: #00ff00 }</style><div id=a><p id=p>x<i id=i>y</i></p><p id=q>z</p></div>');
  EXPECT_EQ(Int64($FF00FF00), Int64(BoxOf('p').FirstLineStyle.CurrentColor.Rgb));
  EXPECT_EQ(Int64($FF00FF00), Int64(BoxOf('i').FirstLineStyle.CurrentColor.Rgb));
  EXPECT_EQ(Int64($FF000000), Int64(BoxOf('q').FirstLineStyle.CurrentColor.Rgb));
  Text := BoxOf('i').FirstChild;
  EXPECT_TRUE(Text.FirstLineStyle = BoxOf('i').FirstLineStyle, 'a text has that of its parent');
end;

procedure RegisterTests;
begin
  TEST('TextTest', 'TextLayoutObjectIsNeeded_Whitespace', TextTest_TextLayoutObjectIsNeeded_Whitespace);
  TEST('TextTest', 'TextLayoutObjectIsNeeded_PreserveNewLine', TextTest_TextLayoutObjectIsNeeded_PreserveNewLine);
  TEST('TextTest', 'TextLayoutObjectIsNeeded_CannotHaveChildren',
    TextTest_TextLayoutObjectIsNeeded_CannotHaveChildren);
  TEST('LayoutTreeTest', 'BlockAmongInlines', LayoutTreeTest_BlockAmongInlines);
  TEST('LayoutInlineTest', 'BlockInInline', LayoutInlineTest_BlockInInline);
  TEST('LayoutBlockFlowTest', 'NoAnonymousContainer', LayoutBlockFlowTest_NoAnonymousContainer);
  TEST('LayoutTreeTest', 'TableParts', LayoutTreeTest_TableParts);
  TEST('LayoutTreeTest', 'DisplayContents', LayoutTreeTest_DisplayContents);
  TEST('LayoutTreeTest', 'NotRendered', LayoutTreeTest_NotRendered);
  TEST('HTMLNoScriptElementTest', 'IsShownWithoutScripts', HTMLNoScriptElementTest_IsShownWithoutScripts);
  TEST('LayoutTextTest', 'WordBreakElement', LayoutTextTest_WordBreakElement);
  TEST('LayoutTreeTest', 'Content', LayoutTreeTest_Content);
  TEST('LayoutTreeTest', 'Quotes', LayoutTreeTest_Quotes);
  TEST('ListMarkerTest', 'Kinds', ListMarkerTest_Kinds);
  TEST('ListMarkerTest', 'Image', ListMarkerTest_Image);
  TEST('ListMarkerTest', 'Numbers', ListMarkerTest_Numbers);
  TEST('CountersTest', 'Nesting', CountersTest_Nesting);
  TEST('CountersTest', 'ScopeOfSiblings', CountersTest_ScopeOfSiblings);
  TEST('CountersTest', 'SetAndStyle', CountersTest_SetAndStyle);
  TEST('CountersTest', 'StyleContainment', CountersTest_StyleContainment);
  TEST('FirstLetterPseudoElementTest', 'AppendDataToSpace', FirstLetterPseudoElementTest_AppendDataToSpace);
  TEST('FirstLetterPseudoElementTest', 'EmptySpanOnly', FirstLetterPseudoElementTest_EmptySpanOnly);
  TEST('FirstLetterPseudoElementTest', 'UnicodePairBreaking', FirstLetterPseudoElementTest_UnicodePairBreaking);
  TEST('FirstLetterTextTest', 'All', FirstLetterTextTest_All);
  TEST('LayoutTextTest', 'TransformedText', LayoutTextTest_TransformedText);
  TEST('LayoutTextTest', 'TransformedTextWithCapitalizationAfterInlineAbsolute',
    LayoutTextTest_TransformedTextWithCapitalizationAfterInlineAbsolute);
  TEST('LayoutObjectTest', 'ContainingBlock', LayoutObjectTest_ContainingBlock);
  TEST('LayoutObjectTest', 'FloatUnderBlock', LayoutObjectTest_FloatUnderBlock);
  TEST('LayoutTreeTest', 'PropagatesToViewport', LayoutTreeTest_PropagatesToViewport);
  TEST('LayoutTreeTest', 'FirstLineStyle', LayoutTreeTest_FirstLineStyle);
end;

end.
