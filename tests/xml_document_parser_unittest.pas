{ xml_document_parser_unittest - what comes of texts in XML, right and wrong ones. What is expected is what DOMParser
  of Chromium 150 makes of them. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit xml_document_parser_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.atomic_string, blink.attribute, blink.dom, blink.qualified_name,
  blink.xml_document_parser;

{ as in JSON, as far as it is needed here }
function Quoted(const Text: UnicodeString): UnicodeString;
begin
  Result := UnicodeStringReplace(Text, '"', '\"', [rfReplaceAll]);
  Result := '"' + UnicodeStringReplace(Result, #10, '\n', [rfReplaceAll]) + '"';
end;

{ prefix, name and the end of the namespace }
function NameOf(const Name: TQualifiedName): UnicodeString;
var
  Space: UnicodeString;
begin
  Result := UnicodeString(Name.Prefix);
  if Name.Prefix.IsEmpty then
    Result := 'null';
  Space := UnicodeString(Name.NamespaceURI);
  { only what stands after the last slash }
  while Pos('/', Space) > 0 do
    Delete(Space, 1, Pos('/', Space));
  Result := Result + '|' + UnicodeString(Name.LocalName) + '|' + Space;
end;

{ all that is in Parent. Of a message about an error only what is wrong }
function Written(Parent: TNode): UnicodeString;
var
  Child: TNode;
  Attribute: TAttribute;
begin
  Result := '';
  Child := Parent.FirstChild;
  while Child <> nil do
  begin
    { each kind of node has a sign of its own in front }
    case Child.GetNodeType of
      kElementNode:
        if TElement(Child).LocalName.Text = 'parsererror' then
          Result := Result + '{' + Child.FirstChild.NextSibling.TextContent + '}'
        else
        begin
          Result := Result + '<' + NameOf(TElement(Child).TagQName);
          for Attribute in TElement(Child).Attributes do
            Result := Result + ' ' + NameOf(Attribute.Name) + '=' + Quoted(UnicodeString(Attribute.Value));
          Result := Result + '>' + Written(Child) + '</>';
        end;
      kTextNode: Result := Result + Quoted(Child.NodeValue);
      kCdataSectionNode: Result := Result + 'C' + Quoted(Child.NodeValue);
      kCommentNode: Result := Result + '!' + Quoted(Child.NodeValue);
      kProcessingInstructionNode: Result := Result + '?' + Child.NodeName + Quoted(Child.NodeValue);
      kDocumentTypeNode: Result := Result + 'D' + Child.NodeName;
    end;
    Child := Child.NextSibling;
  end;
end;

{ a text goes in, its tree comes out }
function TreeOf(const Text: UnicodeString): UnicodeString;
begin
  Result := Written(ParseXMLDocument(Text));
end;

{ an attribute, an element without anything in it, and signs that are written as numbers }
procedure Simple;
begin
  EXPECT_EQ('<null|a| null|b|="1">"x"<null|c|></>"<AB"</>',
    TreeOf('<?xml version="1.0"?><a b="1">x<c/>&lt;&#65;&#x42;</a>'));
end;

{ names from different lists, with a prefix or without }
procedure Namespaces;
begin
  EXPECT_EQ('<null|s|svg null|xmlns|="http://www.w3.org/2000/svg" xmlns|x|="http://www.w3.org/1999/xlink">' +
    '<null|u|svg x|href|xlink="#a"></><null|n| null|xmlns|=""></><x|k|xlink></></>',
    TreeOf('<s xmlns="http://www.w3.org/2000/svg" xmlns:x="http://www.w3.org/1999/xlink"><u x:href="#a"/>' +
      '<n xmlns=""/><x:k/></s>'));
end;

{ a short name for a piece of text, which may have elements in it and other short names }
procedure Entities;
begin
  EXPECT_EQ('Dr<null|r| null|t|="&">"x"<null|b|></>"yx"<null|b|></>"y"</>',
    TreeOf('<!DOCTYPE r [<!ENTITY a "x<b/>y"><!ENTITY c "&a;&a;">]><r t="&#38;">&c;</r>'));
end;

{ blanks go away or stay, as the list of attributes at the start says }
procedure AttributeNormalised;
begin
  EXPECT_EQ('Dr<null|r| null|e|="p q" null|f|="a  b" null|d|="z"></>',
    TreeOf('<!DOCTYPE r [<!ATTLIST r d CDATA "z" e NMTOKENS #IMPLIED>]><r e="  p'#9' q " f="a'#10#9'b"/>'));
end;

{ names for signs that only XHTML knows }
procedure XHTMLEntities;
begin
  EXPECT_EQ('Dhtml<null|html|xhtml null|xmlns|="http://www.w3.org/1999/xhtml"><null|body|xhtml>"'#$00A0#$00A9#$20AC'"</></>',
    TreeOf('<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN" "x"><html xmlns="http://www.w3.org/1999/xhtml">' +
      '<body>&nbsp;&copy;&euro;</body></html>'));
end;

{ what is in CDATA is only text }
procedure CDataAndComments;
begin
  EXPECT_EQ('<null|r|>!" c "C"<&]"?p"some data"</>',
    TreeOf('<r><!-- c --><![CDATA[<&]]]><?p some data?></r>'));
end;

{ the ends of lines of all systems become the same }
procedure NewLines;
begin
  EXPECT_EQ('<null|r|>"a\nb\nc"</>',
    TreeOf('<r>a'#13#10'b'#13'c</r>'));
end;

{ what was read before the mistake stays, and the message stands in front of it }
procedure NotClosed;
begin
  EXPECT_EQ('<null|html|xhtml><null|head|xhtml><null|style|xhtml>' +
    '"html, body { height: 100% } parsererror + svg { width: 100%; height: 100% }"</></><null|body|xhtml>' +
    '{error on line 1 at column 54: Opening and ending tag mismatch: rect line 1 and g'#10'}<null|svg|svg nul' +
    'l|xmlns|="http://www.w3.org/2000/svg"><null|g|svg><null|rect|svg></></></></></>',
    TreeOf('<svg xmlns="http://www.w3.org/2000/svg"><g><rect></g></svg>'));
end;

{ only a few names are known without a list }
procedure UnknownEntity;
begin
  EXPECT_EQ('<null|r|>{error on line 1 at column 8: Entity ''b'' not defined'#10'}""</>',
    TreeOf('<r>a&b;c</r>'));
end;

{ there may be only one element on the outside }
procedure TwoRoots;
begin
  EXPECT_EQ('<null|r|>{error on line 1 at column 5: Extra content at the end of the document'#10'}</>',
    TreeOf('<r/><s/>'));
end;

{ the quotation marks are missing; HTML would allow that }
procedure BadAttribute;
begin
  EXPECT_EQ('<null|html|xhtml><null|body|xhtml>{error on line 1 at column 6: AttValue: " or '' expected'#10'}</></>',
    TreeOf('<r a=b/>'));
end;

{ HTML would take the first one }
procedure SameAttributeTwice;
begin
  EXPECT_EQ('<null|html|xhtml><null|body|xhtml>{error on line 1 at column 15: Attribute a redefined'#10'}</></>',
    TreeOf('<r a="1" a="2"/>'));
end;

{ a prefix that nobody has explained }
procedure UnknownPrefix;
begin
  EXPECT_EQ('<null|r|>{error on line 1 at column 8: Namespace prefix p on q is not defined'#10'}<null|p:q|></></>',
    TreeOf('<r><p:q/></r>'));
end;

{ it must be written as a name there }
procedure LessThanInAttribute;
begin
  EXPECT_EQ('<null|html|xhtml><null|body|xhtml>' +
    '{error on line 1 at column 7: Unescaped ''<'' not allowed in attributes values'#10'}</></>',
    TreeOf('<r a="<"/>'));
end;

{ no text at all }
procedure NothingThere;
begin
  EXPECT_EQ('<null|html|xhtml><null|body|xhtml>{error on line 1 at column 1: Document is empty'#10'}</></>',
    TreeOf(''));
end;

{ the text ends before the elements do }
procedure EndsEarly;
begin
  EXPECT_EQ('<null|r|>{error on line 1 at column 11: Premature end of data in tag s line 1'#10'}<null|s|>"text"</></>',
    TreeOf('<r><s>text'));
end;

procedure RegisterTests;
begin
  TEST('XMLDocumentParserTest', 'Simple', Simple);
  TEST('XMLDocumentParserTest', 'Namespaces', Namespaces);
  TEST('XMLDocumentParserTest', 'Entities', Entities);
  TEST('XMLDocumentParserTest', 'AttributeNormalised', AttributeNormalised);
  TEST('XMLDocumentParserTest', 'XHTMLEntities', XHTMLEntities);
  TEST('XMLDocumentParserTest', 'CDataAndComments', CDataAndComments);
  TEST('XMLDocumentParserTest', 'NewLines', NewLines);
  TEST('XMLDocumentParserTest', 'NotClosed', NotClosed);
  TEST('XMLDocumentParserTest', 'UnknownEntity', UnknownEntity);
  TEST('XMLDocumentParserTest', 'TwoRoots', TwoRoots);
  TEST('XMLDocumentParserTest', 'BadAttribute', BadAttribute);
  TEST('XMLDocumentParserTest', 'SameAttributeTwice', SameAttributeTwice);
  TEST('XMLDocumentParserTest', 'UnknownPrefix', UnknownPrefix);
  TEST('XMLDocumentParserTest', 'LessThanInAttribute', LessThanInAttribute);
  TEST('XMLDocumentParserTest', 'NothingThere', NothingThere);
  TEST('XMLDocumentParserTest', 'EndsEarly', EndsEarly);
end;

end.
