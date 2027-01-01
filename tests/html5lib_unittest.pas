{ html5lib_unittest - runs the tests for reading HTML of the web-platform-tests,
  which come from html5lib. The way a document is written down is that of
  html/syntax/parsing/test.js there. Copyright (c) web-platform-tests
  contributors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see licences/web-platform-tests.txt.

  Each test runs with the whole text at once, and then with one character after
  the other, as run_type=uri and write_single do in the original. The latter
  only for documents, as there.

  A few tests are not run; kLeftOut has them. In four, what looks like
  <?name ...> is a comment for the test, but a processing instruction in this
  version of Chromium, as the program itself shows. Four have scripts that
  change the page. Two are for the element selectedcontent, a copy of the chosen
  option. Those six wait until scripts run and until select is there. }
unit html5lib_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.heap, blink.vector, blink.qualified_name, blink.atomic_string, blink.attribute,
  blink.html_document_parser_fastpath,
  blink.dom, blink.html_elements, blink.html_tokenizer, blink.html_document_parser, blink.string_functions;

{ the element that the text would be in, or nothing for a document; the text;
  and the tree that must come out }
type
  THtml5libTest = record
    Name: AnsiString;
    Container: AnsiString;
    Input: AnsiString;
    Tree: AnsiString;
  end;

const
  {$i html5lib_data.inc}

  kLeftOut: array[0..9] of AnsiString = ('html5test-com 12', 'tests1 40', 'tests1 44', 'tests1 47',
    'scripted_adoption01 1', 'scripted_ark 1', 'scripted_webkit01 1', 'scripted_webkit01 2',
    'webkit02 40', 'webkit02 41');

{ the names that the tests use for the kinds of elements and attributes }
function PrefixOf(const Namespace: TAtomicString): UnicodeString;
begin
  case NamespaceKindOf(Namespace) of
    kHTMLNamespace: Result := 'html';
    kSVGNamespace: Result := 'svg';
    kMathMLNamespace: Result := 'math';
    kXLinkNamespace: Result := 'xlink';
    kXMLNamespace: Result := 'xml';
    kXMLNSNamespace: Result := 'xmlns';
  else
    Result := '';
  end;
end;

{ the tree as text, with a line for each node, so that it can be compared }
function Serialize(Root: TNode): UnicodeString;
var Lines: UnicodeString;

  procedure Line(Indent: LongInt; const Text: UnicodeString);
  begin
    if Lines <> '' then Lines := Lines + #10;
    Lines := Lines + '|' + StringOfChar(WideChar(' '), Indent) + Text;
  end;

  { the attributes in the order of their names }
  procedure Attributes(Element: TElement; Indent: LongInt);
  var Names: TVector<UnicodeString>; Values: TVector<UnicodeString>; Name: UnicodeString; I, J: LongInt;
  begin
    for I := 0 to Element.Attributes.Size - 1 do
    begin
      Name := Element.Attributes[I].LocalName;
      if not Element.Attributes[I].NamespaceURI.IsEmpty then
        Name := PrefixOf(Element.Attributes[I].NamespaceURI) + ' ' + Name;
      J := 0;
      { the place before the first name that is larger }
      while (J < Names.Size) and (Names[J] <= Name) do Inc(J);
      Names.Insert(J, Name);
      Values.Insert(J, Element.Attributes[I].Value.Text);
    end;
    for I := 0 to Names.Size - 1 do Line(Indent, Names[I] + '="' + Values[I] + '"');
  end;

  procedure Children(Node: TNode; Indent: LongInt); forward;

  { one node, and all that is in it }
  procedure One(Node: TNode; Indent: LongInt);
  var Doctype: TDocumentType; Name: UnicodeString; Spaces: LongInt;
  begin
    Spaces := Indent - 1;
    if Spaces < 0 then Spaces := 0;
    case Node.GetNodeType of
      kDocumentTypeNode:
        begin
          Doctype := TDocumentType(Node);
          if (Doctype.PublicId <> '') or (Doctype.SystemId <> '') then
            Line(Spaces, '<!DOCTYPE ' + Doctype.Name + ' "' + Doctype.PublicId + '" "' + Doctype.SystemId + '">')
          else Line(Spaces, '<!DOCTYPE ' + Doctype.Name + '>');
        end;
      kDocumentNode, kDocumentFragmentNode: Lines := '#document';
      kCommentNode: Line(Spaces, '<!-- ' + Node.NodeValue + ' -->');
      kTextNode:
        { text that is cut into pieces counts as one }
        if (Node.PreviousSibling <> nil) and Node.PreviousSibling.IsTextNode then
        begin
          SetLength(Lines, Length(Lines) - 1);
          Lines := Lines + Node.NodeValue + '"';
        end
        else Line(Spaces, '"' + Node.NodeValue + '"');
      kElementNode:
        begin
          Name := TElement(Node).LocalName;
          if not Node.IsHTMLElement then Name := PrefixOf(TElement(Node).NamespaceURI) + ' ' + Name;
          Line(Spaces, '<' + Name + '>');
          Attributes(TElement(Node), Indent + 1);
          { what is in a template is kept apart from the page }
          if Node is THTMLTemplateElement then
          begin
            Line(Indent + 1, 'content');
            Children(THTMLTemplateElement(Node).Content, Indent + 2);
          end;
        end;
    end;
    Children(Node, Indent);
  end;

  procedure Children(Node: TNode; Indent: LongInt);
  var Child: TNode;
  begin
    Child := Node.FirstChild;
    while Child <> nil do
    begin
      One(Child, Indent + 2);
      Child := Child.NextSibling;
    end;
  end;

begin
  Lines := '';
  One(Root, 0);
  Result := Lines;
end;

{ the context of a test, such as "td" or "svg desc" }
function ContextElement(Document: TDocument; const Name: UnicodeString): TElement;
var Space: LongInt; Namespace: TAtomicString;
begin
  Space := Pos(' ', Name);
  Namespace := kXHTMLNamespaceURI;
  if Copy(Name, 1, 4) = 'svg ' then Namespace := kSVGNamespaceURI;
  if Copy(Name, 1, 5) = 'math ' then Namespace := kMathMLNamespaceURI;
  Result := Document.CreateElement(TQualifiedName.Create(NullAtom,
    TAtomicString.Create(Copy(Name, Space + 1, Length(Name))), Namespace));
end;

{ all tests from the data file }
procedure All;
var
  I, J: LongInt; Text, Wanted, Got: UnicodeString; Options: THTMLParserOptions; Document: TDocument;
  Parser: THTMLDocumentParser; Fragment: TDocumentFragment; Count: LongInt; LeftOut: Boolean;
begin
  Options.ScriptingFlag := True;
  Count := 0;
  for I := 0 to High(kHtml5libTests) do
  begin
    LeftOut := False;
    { the few that cannot be run yet }
    for J := 0 to High(kLeftOut) do
      if kLeftOut[J] = kHtml5libTests[I].Name then LeftOut := True;
    if LeftOut then Continue;
    Inc(Count);
    Text := UTF8Decode(kHtml5libTests[I].Input);
    Wanted := UTF8Decode(kHtml5libTests[I].Tree);
    { a part of a page, as a script sets it with innerHTML }
    if kHtml5libTests[I].Container <> '' then
    begin
      Document := TDocument.Create;
      Fragment := TDocumentFragment.Create(Document);
      ParseHTMLFragment(Text, Fragment, ContextElement(Document, UTF8Decode(kHtml5libTests[I].Container)), True);
      Got := Serialize(Fragment);
    end
    else
    begin
      { first all of the text at once }
      Got := Serialize(ParseHTMLDocument(Text, True));
      if Got = Wanted then
      begin
        { then letter by letter, which must give the same }
        Document := TDocument.Create;
        Parser := THTMLDocumentParser.Create(Document, Options);
        for J := 1 to Length(Text) do Parser.Append(Text[J]);
        Parser.Finish;
        Got := Serialize(Document);
      end;
    end;
    if Got <> Wanted then
      ADD_FAILURE(kHtml5libTests[I].Name + #10 + kHtml5libTests[I].Input + #10'wanted '#10 +
        kHtml5libTests[I].Tree + #10'got'#10 + UTF8Encode(Got));
  end;
  { to be sure that none was skipped by mistake }
  EXPECT_EQ(Length(kHtml5libTests) - Length(kLeftOut), Count);
  CollectAllGarbage;
end;

{ --- own test --- }

{ the kind of node that this version of Chromium makes of a question mark with a
  name }
procedure ProcessingInstructions;
var Document: TDocument;
begin
  Document := ParseHTMLDocument('<?import namespace="foo"?><p>a<?xml b?>');
  EXPECT_TRUE(Document.FirstChild.GetNodeType = kProcessingInstructionNode);
  EXPECT_EQ(UnicodeString('import'), Document.FirstChild.NodeName);
  EXPECT_EQ(UnicodeString('namespace="foo"'), Document.FirstChild.NodeValue);
  EXPECT_EQ(UnicodeString('?xml b?'), Document.Body.FirstChild.LastChild.NodeValue);
end;

{ The short way for small pieces of HTML must give what the whole parser gives, wherever it does not give up. Many
  thousand pieces are put together by chance, from right and wrong ones, and read in both ways. }
procedure FastPath;
const
  kContexts: array[0..15] of UnicodeString = ('div', 'body', 'ul', 'li', 'select', 'option', 'p', 'span', 'a', 'button',
    'template', 'td', 'h2', 'label', 'form', 'table');
  { these the short way has to be able to read: if it gave up everywhere, the comparison would show nothing }
  kReadable: array[0..11] of UnicodeString = (
    '', 'text', 'a &amp; b &lt;&#x41;&nbsp;& c'#13#10'd', '<div class="a b" id=x hidden>1<br/>2</div>',
    '<li data-id="1" class=""><div class="view"><input class="toggle" type="checkbox" checked><label>x</label>' +
      '<button class="destroy"></button></div><input class="edit" value="x"></li>',
    '<ul><li>1</li> <li>2<ol><li>3</li></ol></li></ul>', '<P Title=''"&quot;"''>x</P >',
    '<a href="?a=1"><div>x</div></a>',
    '<select><option value=1>a</option><option selected>b</option></select>', '<!-- x - y --><h1>1</h1><hr>',
    #10'   <span></span>'#10, '<section><h2>a</h2><img src="a.png" alt=""></section>');
  { and these it must leave to the other }
  kUnreadable: array[0..12] of UnicodeString = ('<div>', '</div>', '<table></table>', '<b><i></b></i>',
    '<p><div></div></p>',
    '<a><b><a></a></b></a>', '<div onclick="x"></div>', '<div a=1 a=2></div>', '<my-tag></my-tag>', '&amp', '<',
    '<button><button></button></button>', '<!-->');
  kPieces: array[0..53] of UnicodeString = ('a', ' ', #10'  ', 'text', '&amp;', '&amp', '&', ' & ', '&#65;',
    '&#x1F600;',
    '&#0;', '&#150;', '&notit;', '&nosuch;', '&bne;', #13, #13#10, '<!-- c -->', '<!--c--!>', '<!---->', '<!x>',
    '<?x?>',
    '</>', '</b>', '</p>', '</br>', '<br>', '<br/>', '<input type=text>', '<img src="x" alt=''"''>', '<hr>', '<tr>',
    '<td>',
    '<form>', '</form>', '<svg/>', '<textarea></textarea>', '<option>', '<li>', '</li>', '<p>', '<button>', '<a>',
    '<h1>',
    '<BR CLASS=x>', '<span', '>', '"', '<', '/', '=', #0, '<b x=1/>', '<template>x</template>');
  kNames: array[0..27] of UnicodeString = ('a', 'b', 'button', 'div', 'Div', 'footer', 'i', 'label', 'li', 'li',
    'option',
    'ol', 'p', 'select', 'span', 'strong', 'ul', 'ul', 'h1', 'h3', 'section', 'em', 'time', 'header', 'table', 'u',
    'font',
    'aside');
  kAttributes: array[0..27] of UnicodeString = ('', '', '', '', ' class="a b"', ' id=x', ' hidden', ' value="a&amp;b"',
    ' href="?a=1&b=2"', ' title="&copy=&copy;"', ' data-x-1=''y"z''', ' A=1 b=2', ' a a', ' onclick="x"', ' is="x"',
    ' contenteditable="true"', ' aria-activedescendant=a1', ' data-a-name-of-thirty-nine-characters-x="1"',
    ' data-a-name-that-is-longer-than-forty-characters="1"',
    ' x="1"y="2"', ' / ', '/', ' x = "1" ', ' x=', ' x="', ' x:y=1', ' x="a'#13#10'b"', ' style="color: red"');

  function Pick(const From: array of UnicodeString): UnicodeString;
  begin
    Result := From[Random(Length(From))];
  end;

  { mostly nested as it should be }
  function Piece(Depth: LongInt): UnicodeString;
  var I: LongInt; Name: UnicodeString;
  begin
    Result := '';
    for I := 0 to Random(4) do
      if (Depth = 0) or (Random(3) = 0) then
      begin
        { text that is fine, or anything }
        if Random(4) > 0 then Result := Result + kPieces[Random(4)] else Result := Result + Pick(kPieces);
      end
      else
      begin
        Name := Pick(kNames);
        Result := Result + '<' + Name + Pick(kAttributes) + '>' + Piece(Depth - 1) + '</' + Name + '>';
      end;
  end;

  { True if the short way read it. Then the other way is gone as well. }
  function Compare(const Text, Context: UnicodeString; InForm: Boolean): Boolean;
  var
    Document: TDocument; Short, Whole: TDocumentFragment; Element: TElement; Options: THTMLParserOptions;
    Parser: THTMLDocumentParser; Got, Wanted: UnicodeString;
  begin
    Document := TDocument.Create;
    Element := ContextElement(Document, Context);
    if InForm then Document.CreateElement(kFormTag).AppendChild(Element);
    Short := TDocumentFragment.Create(Document);
    Result := TryParsingHTMLFragment(Text, Short, Element);
    if not Result then
    begin
      EXPECT_TRUE(Short.FirstChild = nil);
      Exit;
    end;
    Options.ScriptingFlag := True;
    Options.ReadsShadowRoots := False;
    Whole := TDocumentFragment.Create(Document);
    Parser := THTMLDocumentParser.CreateForFragment(Whole, Element, Options);
    Parser.Append(Text);
    Parser.Finish;
    Got := Serialize(Short);
    Wanted := Serialize(Whole);
    if Got <> Wanted then
      ADD_FAILURE(UTF8Encode('in ' + Context + ': ' + Text + #10'wanted '#10 + Wanted + #10'got'#10 + Got));
  end;

const
  kRuns = 60000;
var I, Read: LongInt; Text, Context: UnicodeString;
begin
  for Text in kReadable do
    if not Compare(Text, 'div', False) then ADD_FAILURE(UTF8Encode('not read: ' + Text));
  for Text in kUnreadable do
    if Compare(Text, 'div', False) then ADD_FAILURE(UTF8Encode('read: ' + Text));
  EXPECT_TRUE(Compare('<option>1</option>', 'select', True));
  RandSeed := 1;
  Read := 0;
  for I := 1 to kRuns do
  begin
    Context := Pick(kContexts);
    if Compare(Piece(Random(4)), Context, Random(8) = 0) then Inc(Read);
    if I mod 5000 = 0 then CollectAllGarbage;
  end;
  { as many as that should have been compared }
  EXPECT_TRUE(Read > kRuns div 10);
  CollectAllGarbage;
end;

procedure RegisterTests;
begin
  TEST('Html5lib', 'FastPath', FastPath);
  TEST('Html5lib', 'ProcessingInstructions', ProcessingInstructions);
  TEST('Html5lib', 'All', All);
end;

end.
