{ html5lib_unittest - runs the tests for reading HTML of the web-platform-tests,
  which come from html5lib. The way a document is written down is that of
  html/syntax/parsing/test.js there. Copyright (c) web-platform-tests
  contributors; Pascal version copyright (c) 2026 telperion2025. BSD licence,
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

procedure RegisterTests;
begin
  TEST('Html5lib', 'ProcessingInstructions', ProcessingInstructions);
  TEST('Html5lib', 'All', All);
end;

end.
