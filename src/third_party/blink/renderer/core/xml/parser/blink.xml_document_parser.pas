{ blink.xml_document_parser - reads XML, such as XHTML and files of SVG, into a document. After Chromium 150's
  third_party/blink/renderer/core/xml/parser/xml_document_parser.cc, xml_errors.cc and xhtml_subset.cc, and after what
  these use of third_party/libxml/src/parser.c. Copyright (C) 2000 Peter Kelly, Copyright (C) 2005, 2006, 2008, 2014
  Apple Inc., Copyright (C) 2006 Alexey Proskuryakov, Copyright (C) 2007 Samuel Weinig, Copyright (C) 2008 Nokia
  Corporation, Copyright (C) 2008 Holger Hans Peter Freyther, Copyright (C) 1998-2012 Daniel Veillard; Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt; what is from libxml: MIT, see
  licences/libxml.txt. What is different here:
  - It reads a whole text at once, which is Unicode already, and builds the document itself.
  - A page without any style is not shown as a tree of its elements.
  - No XSLT. A document type is not checked: of it only entities and the values that attributes have by default count.
  - Entities may not grow to more than kMaxExpansion characters. }
unit blink.xml_document_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.dom;

{ What is wrong with the text is told at the top of the document }
function ParseXMLDocument(const Text: UnicodeString): TDocument;
{ the same into a document that is there and empty }
procedure ParseXMLInto(const Text: UnicodeString; Document: TDocument);
{ what is in Text as if it stood in ContextElement. False if it is not well-formed }
function ParseXMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement): Boolean;

var
  { a script has just been read, and is to run now. nil if there are no scripts }
  XMLScriptIsRead: procedure(Script: TElement);

implementation

uses
  Math, SysUtils, blink.atomic_string, blink.attribute, blink.hash_map, blink.html_elements, blink.html_entity_parser,
  blink.qualified_name, blink.string_functions, blink.vector;

const
  { how much may come of entities, and how deep they may be within each other }
  kMaxExpansion = 16 * 1024 * 1024;
  kMaxEntityDepth = 40;
  kMaxTreeDepth = 5000;
  kMaxErrors = 25;
  kReplacementCharacter = #$FFFD;

type
  TErrorKind = (kWarning, kError, kFatal);

  TEntity = record
    Name, Value: UnicodeString;
    { it is in a file of its own, and so is not read }
    IsExternal, IsUnparsed, IsExpanding: Boolean;
  end;

  TOpenElement = record
    Name, Prefix: UnicodeString;
    { of its start tag in the text }
    Start: SizeInt;
    { how many namespaces were known before }
    Namespaces: SizeInt;
    { where its children go }
    Target: TContainerNode;
    Element: TElement;
  end;

  TNamespace = record
    Prefix, Uri: UnicodeString;
  end;

  TRawAttribute = record
    Prefix, Name, Value: UnicodeString;
  end;
  TRawAttributes = array of TRawAttribute;

  { what a document type says about an attribute }
  TDeclaredAttribute = record
    { with their prefixes }
    Element, Attribute, Value: UnicodeString;
    HasValue: Boolean;
    { spaces at its ends and more than one within it do not count }
    IsTokens: Boolean;
  end;

  { The libxml part. Names of methods are those of libxml }
  TXMLParser = class
  private
    FDocument: TDocument;
    { what is read now: the text of the page, or that of an entity }
    FText: UnicodeString;
    FPos: SizeInt;
    { it is wrong, and nothing more is told }
    FDisabled: Boolean;
    FSawError: Boolean;
    { the document said that it is to stop }
    FStopped: Boolean;
    FMessages: UnicodeString;
    FErrorCount, FLastErrorLine, FLastErrorColumn: LongInt;
    FEntities: array of TEntity;
    FEntityOfName: THashMap<TAtomicString, LongInt>;
    FExpanded: SizeInt;
    FDepth: LongInt;
    FDeclared: array of TDeclaredAttribute;
    FNamespaces: TVector<TNamespace>;
    FOpen: TVector<TOpenElement>;
    FHasExternalSubset, FHasPErefs, FIsStandalone, FIsXHTML: Boolean;
    { the text that comes next to its node, which is there already }
    FLeaf: TText;
    FBuffered: UnicodeString;
    { --- errors }
    procedure PlaceOf(Offset: SizeInt; out Line, Column: LongInt);
    { of the start tag that was read last and is still open, for messages }
    function LineOfOpenTag: UnicodeString;
    procedure Report(Kind: TErrorKind; const Message: UnicodeString);
    { after this nothing counts any more }
    procedure Fatal(const Message: UnicodeString);
    procedure NamespaceError(const Message: UnicodeString);
    procedure InsertErrorMessageBlock;
    { --- characters }
    function Peek(Offset: LongInt = 0): WideChar; inline;
    function LooksAt(const Text_: UnicodeString): Boolean;
    function AtEnd: Boolean; inline;
    { False if there were none }
    function SkipBlanks: Boolean;
    function ParseNmtokenFrom(IsName, WithColons: Boolean): UnicodeString;
    function ParseName: UnicodeString;
    function ParseQName(out Prefix: UnicodeString): UnicodeString;
    { 0 if it is wrong }
    function ParseCharRef: LongInt;
    { --- entities }
    function ParseEntityRef: UnicodeString;
    { its place in FEntities, or -1 }
    function LookupEntity(const Name: UnicodeString; InAttribute: Boolean): LongInt;
    function AddEntity(const Name, Value: UnicodeString; IsExternal, IsUnparsed: Boolean): LongInt;
    function MayExpand(Index: LongInt): Boolean;
    procedure HandleUndeclaredEntity(const Name: UnicodeString);
    procedure ParseReference;
    { --- the document type }
    procedure ParseDocTypeDecl;
    procedure ParseInternalSubset;
    procedure ParseEntityDecl;
    function ParseEntityValue: UnicodeString;
    procedure ParseAttributeListDecl;
    procedure ParseOtherDecl;
    function ParseExternalID(out PublicId, Uri: UnicodeString): Boolean;
    function ParseLiteral(out Text_: UnicodeString): Boolean;
    { --- the rest }
    procedure ParseXMLDecl;
    procedure ParsePI;
    procedure ParseComment;
    procedure ParseCDSect;
    procedure ParseCharData;
    function ParseAttValue(IsTokens: Boolean; out Value: UnicodeString): Boolean;
    procedure ExpandInAttribute(Index: LongInt; IsTokens: Boolean; var InSpace: Boolean; var Value: UnicodeString);
    function DeclarationOf(const Element, Attribute: UnicodeString): LongInt;
    { False if there is no uri for it }
    function LookupNamespace(const Prefix: UnicodeString; out Uri: UnicodeString): Boolean;
    procedure PushNamespace(const Prefix, Uri: UnicodeString);
    { False if it cannot go on }
    function ParseStartTag: Boolean;
    procedure ParseEndTag;
    { all that is in the element that is open now }
    procedure ParseContent(MinDepth: SizeInt);
    procedure ParseMisc(MayHaveDocType: Boolean);
    { --- what the document gets }
    function CurrentTarget: TContainerNode;
    procedure UpdateLeafTextNode;
    procedure Characters(const Text_: UnicodeString);
    procedure Append(Node: TNode);
    procedure StartElement(const LocalName, Prefix, Uri: UnicodeString; HasUri: Boolean; FirstNamespace: SizeInt;
      const Attributes: TRawAttributes);
    procedure EndElement;
  public
    constructor Create(Document: TDocument; const Text: UnicodeString);
    procedure Parse;
  end;

{ --- which characters may be in a name }

{ XML knows just these four as white space, one less than HTML (which adds the form feed). }
function IsBlank(C: WideChar): Boolean; inline;
begin
  Result := (C = #32) or (C = #9) or (C = #10) or (C = #13);
end;

{ NameStartChar of XML 1.0, fifth edition. }
function IsNameStart(C: LongInt): Boolean;
begin
  case C of
    Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('_'), $C0..$D6, $D8..$F6, $F8..$2FF, $370..$37D, $37F..$1FFF,
      $200C..$200D, $2070..$218F, $2C00..$2FEF, $3001..$D7FF, $F900..$FDCF, $FDF0..$FFFD, $10000..$EFFFF:
      Result := True;
  else
    Result := False;
  end;
end;

{ NameChar: in the middle of a name there may also be digits, - and accents. }
function IsNameCharacter(C: LongInt): Boolean;
begin
  case C of
    Ord('0')..Ord('9'), Ord('-'), Ord('.'), $B7, $300..$36F, $203F..$2040: Result := True;
  else
    Result := IsNameStart(C);
  end;
end;

{ may it be in a document at all? }
function IsXMLCharacter(C: LongInt): Boolean;
begin
  case C of
    9, 10, 13, $20..$D7FF, $E000..$FFFD, $10000..$10FFFF: Result := True;
  else
    Result := False;
  end;
end;

{ A character beyond the first 65,536 needs two halves in UTF-16. }
function TextOf(C: LongInt): UnicodeString;
begin
  if C < $10000 then
    Result := WideChar(C)
  else
    Result := WideChar($D800 + (C - $10000) shr 10) + WideChar($DC00 + (C - $10000) and $3FF);
end;

{ XML wants every end of a line to reach the program as a single line feed, however the file was written. }
function WithPlainLineEnds(const Text: UnicodeString): UnicodeString;
var
  I, Count: SizeInt;
begin
  if Pos(#13, Text) = 0 then
    Exit(Text);
  SetLength(Result, Length(Text));
  Count := 0;
  for I := 1 to Length(Text) do
  begin
    if (Text[I] = #10) and (I > 1) and (Text[I - 1] = #13) then
      Continue;
    Inc(Count);
    if Text[I] = #13 then
      Result[Count] := #10
    else
      Result[Count] := Text[I];
  end;
  SetLength(Result, Count);
end;

{ --- TXMLParser: errors }

{ A mark of byte order at the beginning is not a part of the text. }
constructor TXMLParser.Create(Document: TDocument; const Text: UnicodeString);
begin
  FDocument := Document;
  FText := WithPlainLineEnds(Text);
  FPos := 1;
  if (FText <> '') and (FText[1] = #$FEFF) then
    Inc(FPos);
  FLastErrorLine := -1;
  FLastErrorColumn := -1;
end;

{ Lines and columns are only counted when a message needs them, which is far quicker than to keep count all the time. }
procedure TXMLParser.PlaceOf(Offset: SizeInt; out Line, Column: LongInt);
var
  I: SizeInt;
begin
  Line := 1;
  Column := 1;
  for I := 1 to Offset - 1 do
    if I > Length(FText) then
      Break
    else if FText[I] = #10 then
    begin
      Inc(Line);
      Column := 1;
    end
    else if (FText[I] < #$DC00) or (FText[I] > #$DFFF) then
      Inc(Column);
end;

function TXMLParser.LineOfOpenTag: UnicodeString;
var
  Line, Column: LongInt;
begin
  PlaceOf(FOpen[FOpen.Size - 1].Start, Line, Column);
  Result := UnicodeString(IntToStr(Line));
end;

{ The messages have the words and the form of libxml, line feeds and all, because pages and tests look at them. }
procedure TXMLParser.Report(Kind: TErrorKind; const Message: UnicodeString);
const
  kNames: array[TErrorKind] of UnicodeString = ('warning', 'error', 'error');
var
  Line, Column: LongInt;
begin
  if FStopped then
    Exit;
  PlaceOf(FPos, Line, Column);
  { of what follows from one mistake only the first is told }
  if (Kind = TErrorKind.kFatal) or
    (FErrorCount < kMaxErrors) and (Line <> FLastErrorLine) and (Column <> FLastErrorColumn) then
  begin
    FMessages := FMessages + kNames[Kind] + ' on line ' + UnicodeString(IntToStr(Line)) + ' at column ' +
      UnicodeString(IntToStr(Column)) + ': ' + Message;
    FLastErrorLine := Line;
    FLastErrorColumn := Column;
    Inc(FErrorCount);
  end;
  if Kind <> TErrorKind.kWarning then
    FSawError := True;
end;

{ Unlike HTML, XML allows no mistakes: what was read so far stays, and nothing more is read. }
procedure TXMLParser.Fatal(const Message: UnicodeString);
begin
  Report(TErrorKind.kError, Message);
  FDisabled := True;
end;

{ A mistake with prefixes is told, but the rest is still read. }
procedure TXMLParser.NamespaceError(const Message: UnicodeString);
begin
  Report(TErrorKind.kError, Message);
end;

{ The pink box at the top of a broken page. The document may have no element yet, or be a drawing, in which a box could
  not be shown; so a page of HTML is put around it. }
procedure TXMLParser.InsertErrorMessageBlock;

  function NewElement(Tag: THTMLTag; Parent: TContainerNode; const Style: UnicodeString = ''): TElement;
  var
    Attributes: TAttributes;
  begin
    Result := FDocument.CreateElement(Tag);
    if Style <> '' then
    begin
      Attributes.PushBack(TAttribute.Create(kStyleAttr, TAtomicString.Create(Style)));
      Result.ParserSetAttributes(Attributes);
    end;
    if Parent <> nil then
      Parent.ParserAppendChild(Result);
  end;

  procedure AddText(Parent: TContainerNode; const Text_: UnicodeString);
  begin
    Parent.ParserAppendChild(TText.Create(FDocument, Text_));
  end;

const
  kReportStyle = 'display: block; white-space: pre; border: 2px solid #c77; padding: 0 1em 0 1em; margin: 1em; ' +
    'background-color: #fdd; color: black';
var
  Root, Whole, Inner, Report_: TElement;
  Attributes: TAttributes;
begin
  Root := FDocument.DocumentElement;
  if Root = nil then
  begin
    Whole := NewElement(kHTMLTag, nil);
    Root := NewElement(kBodyTag, Whole);
    FDocument.ParserAppendChild(Whole);
  end
  else if Root.NamespaceURI = kSVGNamespaceURI then
  begin
    Whole := NewElement(kHTMLTag, nil);
    Inner := NewElement(kStyleTag, NewElement(kHeadTag, Whole));
    AddText(Inner, 'html, body { height: 100% } parsererror + svg { width: 100%; height: 100% }');
    Inner.FinishParsingChildren;
    Inner := NewElement(kBodyTag, Whole);
    FDocument.ParserRemoveChild(Root);
    Inner.ParserAppendChild(Root);
    FDocument.ParserAppendChild(Whole);
    Root := Inner;
  end;
  Report_ := FDocument.CreateElement(TQualifiedName.Create(NullAtom, TAtomicString.Create('parsererror'),
    kXHTMLNamespaceURI));
  Attributes.PushBack(TAttribute.Create(kStyleAttr, TAtomicString.Create(kReportStyle)));
  Report_.ParserSetAttributes(Attributes);
  AddText(NewElement(kH3Tag, Report_), 'This page contains the following errors:');
  AddText(NewElement(kDivTag, Report_, 'font-family:monospace;font-size:12px'), FMessages);
  AddText(NewElement(kH3Tag, Report_), 'Below is a rendering of the page up to the first error.');
  if Root.FirstChild <> nil then
    Root.ParserInsertBefore(Report_, Root.FirstChild)
  else
    Root.ParserAppendChild(Report_);
end;

{ --- TXMLParser: characters }

{ The character here or further on; #0 behind the end, which can never be in the text of a valid document. }
function TXMLParser.Peek(Offset: LongInt): WideChar;
begin
  if FPos + Offset <= Length(FText) then
    Result := FText[FPos + Offset]
  else
    Result := #0;
end;

{ Does the text go on with these characters? Nothing is taken. }
function TXMLParser.LooksAt(const Text_: UnicodeString): Boolean;
var
  I: SizeInt;
begin
  if FPos + Length(Text_) - 1 > Length(FText) then
    Exit(False);
  for I := 1 to Length(Text_) do
    if FText[FPos + I - 1] <> Text_[I] then
      Exit(False);
  Result := True;
end;

function TXMLParser.AtEnd: Boolean;
begin
  Result := FPos > Length(FText);
end;

function TXMLParser.SkipBlanks: Boolean;
var
  Start: SizeInt;
begin
  Start := FPos;
  while (FPos <= Length(FText)) and IsBlank(FText[FPos]) do
    Inc(FPos);
  Result := FPos > Start;
end;

{ also halves of characters are taken together here }
function CodePointAt(const Text: UnicodeString; At: SizeInt; out Size: LongInt): LongInt;
begin
  Size := 1;
  if At > Length(Text) then
    Exit(0);
  Result := Ord(Text[At]);
  if (Result >= $D800) and (Result <= $DBFF) and (At < Length(Text)) and (Text[At + 1] >= #$DC00) and
    (Text[At + 1] <= #$DFFF) then
  begin
    Result := $10000 + (Result - $D800) shl 10 + Ord(Text[At + 1]) - $DC00;
    Size := 2;
  end;
end;

{ A run of the characters of names; with IsName the first one must be able to begin one. Empty if there is none. }
function TXMLParser.ParseNmtokenFrom(IsName, WithColons: Boolean): UnicodeString;
var
  Start: SizeInt;
  C, Size: LongInt;
begin
  Start := FPos;
  repeat
    C := CodePointAt(FText, FPos, Size);
    if not (WithColons and (C = Ord(':'))) then
      if IsName and (FPos = Start) then
      begin
        if not IsNameStart(C) then
          Break;
      end
      else if not IsNameCharacter(C) then
        Break;
    Inc(FPos, Size);
  until False;
  Result := Copy(FText, Start, FPos - Start);
end;

{ With colons, as names of entities and in document types are. }
function TXMLParser.ParseName: UnicodeString;
begin
  Result := ParseNmtokenFrom(True, True);
end;

{ "svg:path" gives the prefix svg and the name path. If there are too many colons, or one at an end, it is a mistake,
  and all of it becomes the name. }
function TXMLParser.ParseQName(out Prefix: UnicodeString): UnicodeString;
var
  Start: SizeInt;
  IsName: Boolean;
begin
  Prefix := '';
  Start := FPos;
  Result := ParseNmtokenFrom(True, False);
  IsName := Result <> '';
  if IsName and (Peek = ':') then
  begin
    Inc(FPos);
    Prefix := Result;
    Result := ParseNmtokenFrom(True, False);
  end;
  if (Result <> '') and (Peek <> ':') then
    Exit;
  Prefix := '';
  if not IsName and (Peek <> ':') then
    Exit('');
  ParseNmtokenFrom(False, True);
  Result := Copy(FText, Start, FPos - Start);
  NamespaceError('Failed to parse QName ''' + Result + ''''#10);
end;

{ &#65; or &#x41;. The number stops to grow above what Unicode has, so that it cannot overflow. }
function TXMLParser.ParseCharRef: LongInt;
var
  Base, Digit: LongInt;
begin
  Result := 0;
  if Peek(2) = 'x' then
  begin
    Base := 16;
    Inc(FPos, 3);
  end
  else
  begin
    Base := 10;
    Inc(FPos, 2);
  end;
  while Peek <> ';' do
  begin
    Digit := -1;
    case Peek of
      '0'..'9': Digit := Ord(Peek) - Ord('0');
      'a'..'f': if Base = 16 then Digit := Ord(Peek) - Ord('a') + 10;
      'A'..'F': if Base = 16 then Digit := Ord(Peek) - Ord('A') + 10;
    end;
    if Digit < 0 then
    begin
      if Base = 16 then
        Fatal('CharRef: invalid hexadecimal value'#10)
      else
        Fatal('CharRef: invalid decimal value'#10);
      Result := 0;
      Break;
    end;
    Result := Result * Base + Digit;
    if Result > $110000 then
      Result := $110000;
    Inc(FPos);
  end;
  if Peek = ';' then
    Inc(FPos);
  if Result >= $110000 then
  begin
    Fatal('xmlParseCharRef: character reference out of bounds'#10);
    Result := Ord(kReplacementCharacter);
  end
  else if not IsXMLCharacter(Result) then
  begin
    Fatal('xmlParseCharRef: invalid xmlChar value ' + UnicodeString(IntToStr(Result)) + #10);
    Result := 0;
  end;
end;

{ --- TXMLParser: entities }

{ &name; gives "name". }
function TXMLParser.ParseEntityRef: UnicodeString;
begin
  Inc(FPos);
  Result := ParseName;
  if Result = '' then
    Fatal('xmlParseEntityRef: no name'#10)
  else if Peek <> ';' then
  begin
    Fatal('EntityRef: expecting '';'''#10);
    Result := '';
  end
  else
    Inc(FPos);
end;

function TXMLParser.AddEntity(const Name, Value: UnicodeString; IsExternal, IsUnparsed: Boolean): LongInt;
begin
  { the first one counts }
  if FEntityOfName.Contains(TAtomicString.Create(Name)) then
    Exit(FEntityOfName.At(TAtomicString.Create(Name)));
  Result := Length(FEntities);
  SetLength(FEntities, Result + 1);
  FEntities[Result].Name := Name;
  FEntities[Result].Value := Value;
  FEntities[Result].IsExternal := IsExternal;
  FEntities[Result].IsUnparsed := IsUnparsed;
  FEntityOfName.Insert(TAtomicString.Create(Name), Result);
end;

{ If the document type has parts in other files, which are not read, then the entity may be declared there. In this case
  it is only a warning. }
procedure TXMLParser.HandleUndeclaredEntity(const Name: UnicodeString);
begin
  if FIsStandalone or not FHasExternalSubset and not FHasPErefs then
    Fatal('Entity ''' + Name + ''' not defined'#10)
  else
    Report(TErrorKind.kWarning, 'Entity ''' + Name + ''' not defined'#10);
end;

{ What an entity stands for. With the document types of XHTML also names such as &nbsp; are known; they are taken from
  the table of HTML. }
function TXMLParser.LookupEntity(const Name: UnicodeString; InAttribute: Boolean): LongInt;
var
  Decoded: TDecodedHTMLEntity;
  Value: UnicodeString;
begin
  if FEntityOfName.Contains(TAtomicString.Create(Name)) then
  begin
    Result := FEntityOfName.At(TAtomicString.Create(Name));
    if FEntities[Result].IsUnparsed then
    begin
      Fatal('Entity reference to unparsed entity ' + Name + #10);
      Result := -1;
    end
    else if FEntities[Result].IsExternal and InAttribute then
    begin
      Fatal('Attribute references external entity ''' + Name + ''''#10);
      Result := -1;
    end;
    Exit;
  end;
  if FIsXHTML and DecodeNamedEntity(Name, Decoded) then
  begin
    SetString(Value, PWideChar(@Decoded.Data[0]), Decoded.Length);
    { it is read again as if it stood there }
    if Value = '&' then
      Value := '&#38;'
    else if Value[1] = '<' then
      Value := '&#60;' + Copy(Value, 2, MaxInt);
    Exit(AddEntity(Name, Value, False, False));
  end;
  HandleUndeclaredEntity(Name);
  Result := -1;
end;

{ The five that XML knows without a declaration. }
function PredefinedEntity(const Name: UnicodeString): UnicodeString;
begin
  if Name = 'lt' then
    Result := '<'
  else if Name = 'gt' then
    Result := '>'
  else if Name = 'amp' then
    Result := '&'
  else if Name = 'quot' then
    Result := '"'
  else if Name = 'apos' then
    Result := ''''
  else
    Result := '';
end;

{ Entities can use each other, and a few lines of them can grow to gigabytes ("billion laughs"). So loops, depth and the
  sum of it all are watched. }
function TXMLParser.MayExpand(Index: LongInt): Boolean;
begin
  Result := False;
  if FEntities[Index].IsExpanding then
    Fatal('Detected an entity reference loop'#10)
  else if FDepth >= kMaxEntityDepth then
    Fatal('Maximum entity nesting depth exceeded')
  else
  begin
    Inc(FExpanded, Length(FEntities[Index].Value) + 20);
    if FExpanded > kMaxExpansion then
      Fatal('Maximum entity amplification factor exceeded, see xmlCtxtSetMaxAmplification.'#10)
    else
      Result := True;
  end;
end;

{ In the text between tags. The text of an entity may have tags in it: so it is read as if it stood here, by putting it
  in the place of the text of the page for a while. Every element that begins in it must end in it. }
procedure TXMLParser.ParseReference;
var
  C, Index: LongInt;
  Name, Value, OuterText: UnicodeString;
  OuterPos, OuterOpen: SizeInt;
begin
  if Peek(1) = '#' then
  begin
    C := ParseCharRef;
    if (C <> 0) and not FDisabled then
      Characters(TextOf(C));
    Exit;
  end;
  Name := ParseEntityRef;
  if Name = '' then
    Exit;
  Value := PredefinedEntity(Name);
  if Value <> '' then
  begin
    Characters(Value);
    Exit;
  end;
  Index := LookupEntity(Name, False);
  if (Index < 0) or FEntities[Index].IsExternal or not MayExpand(Index) then
    Exit;
  OuterText := FText;
  OuterPos := FPos;
  OuterOpen := FOpen.Size;
  FText := FEntities[Index].Value;
  FPos := 1;
  FEntities[Index].IsExpanding := True;
  Inc(FDepth);
  ParseContent(OuterOpen);
  if not FDisabled and not AtEnd then
    Fatal('chunk is not well balanced'#10)
  else if not FDisabled and (FOpen.Size > OuterOpen) then
    Fatal('Premature end of data in tag ' + FOpen[FOpen.Size - 1].Name + ' line ' + LineOfOpenTag + #10);
  Dec(FDepth);
  FEntities[Index].IsExpanding := False;
  FText := OuterText;
  FPos := OuterPos;
end;

{ --- TXMLParser: the document type }

{ A text in quotation marks of either kind. }
function TXMLParser.ParseLiteral(out Text_: UnicodeString): Boolean;
var
  Quote: WideChar;
  Start: SizeInt;
begin
  Text_ := '';
  Quote := Peek;
  if (Quote <> '"') and (Quote <> '''') then
  begin
    Fatal('SystemLiteral " or '' expected'#10);
    Exit(False);
  end;
  Inc(FPos);
  Start := FPos;
  while not AtEnd and (FText[FPos] <> Quote) do
    Inc(FPos);
  Text_ := Copy(FText, Start, FPos - Start);
  Result := not AtEnd;
  if Result then
    Inc(FPos)
  else
    Fatal('Unfinished System or Public ID " or '' expected'#10);
end;

{ False if there is none }
function TXMLParser.ParseExternalID(out PublicId, Uri: UnicodeString): Boolean;
begin
  PublicId := '';
  Uri := '';
  Result := True;
  if LooksAt('SYSTEM') then
  begin
    Inc(FPos, 6);
    if not SkipBlanks then
      Fatal('Space required after ''SYSTEM'''#10);
  end
  else if LooksAt('PUBLIC') then
  begin
    Inc(FPos, 6);
    if not SkipBlanks then
      Fatal('Space required after ''PUBLIC'''#10);
    if not ParseLiteral(PublicId) then
      Fatal('PUBLIC, the Public Identifier is missing'#10);
    { spaces in it are as one }
    PublicId := SimplifyWhiteSpace(PublicId);
    if not SkipBlanks then
      Fatal('Space required after the Public Identifier'#10);
  end
  else
    Exit(False);
  if not ParseLiteral(Uri) then
    Fatal('SYSTEM or PUBLIC, the URI is missing'#10);
end;

{ is it one with which the names of characters of HTML are known? }
function MatchesXHTMLSubsetDTD(const PublicId: UnicodeString): Boolean;
const
  kKnown: array[0..10] of UnicodeString = ('-//W3C//DTD XHTML 1.0 Transitional//EN', '-//W3C//DTD XHTML 1.1//EN',
    '-//W3C//DTD XHTML 1.0 Strict//EN', '-//W3C//DTD XHTML 1.0 Frameset//EN', '-//W3C//DTD XHTML Basic 1.0//EN',
    '-//W3C//DTD XHTML 1.1 plus MathML 2.0//EN', '-//W3C//DTD XHTML 1.1 plus MathML 2.0 plus SVG 1.1//EN',
    '-//W3C//DTD MathML 2.0//EN', '-//WAPFORUM//DTD XHTML Mobile 1.0//EN', '-//WAPFORUM//DTD XHTML Mobile 1.1//EN',
    '-//WAPFORUM//DTD XHTML Mobile 1.2//EN');
var
  Known: UnicodeString;
begin
  for Known in kKnown do
    if PublicId = Known then
      Exit(True);
  Result := False;
end;

{ <!DOCTYPE html PUBLIC "..." "..." [ ... ]>. The files that it names are never loaded; the well-known ones of XHTML
  only tell that the names of HTML's characters may be used. }
procedure TXMLParser.ParseDocTypeDecl;
var
  Name, PublicId, Uri: UnicodeString;
begin
  Inc(FPos, 9);
  if not SkipBlanks then
    Fatal('Space required after ''DOCTYPE'''#10);
  Name := ParseName;
  if Name = '' then
    Fatal('xmlParseDocTypeDecl : no DOCTYPE name !'#10);
  SkipBlanks;
  FHasExternalSubset := ParseExternalID(PublicId, Uri);
  SkipBlanks;
  if not FDisabled then
    Append(TDocumentType.Create(FDocument, Name, PublicId, Uri));
  if (Peek <> '[') and (Peek <> '>') then
    Fatal('DOCTYPE improperly terminated'#10);
  if FDisabled then
    Exit;
  if Peek = '[' then
    ParseInternalSubset
  else
    Inc(FPos);
  if not FDisabled and MatchesXHTMLSubsetDTD(PublicId) then
    FIsXHTML := True;
end;

{ What is between the square brackets. Entities and default values of attributes are kept, all others are only read
  over. }
procedure TXMLParser.ParseInternalSubset;
var
  Name: UnicodeString;
begin
  Inc(FPos);
  SkipBlanks;
  while not FDisabled do
  begin
    if Peek = ']' then
    begin
      Inc(FPos);
      SkipBlanks;
      Break;
    end
    else if LooksAt('<!ENTITY') then
      ParseEntityDecl
    else if LooksAt('<!ATTLIST') then
      ParseAttributeListDecl
    else if LooksAt('<!--') then
      ParseComment
    else if LooksAt('<!ELEMENT') or LooksAt('<!NOTATION') then
      ParseOtherDecl
    else if LooksAt('<?') then
      ParsePI
    else if Peek = '%' then
    begin
      { it could only be in another file, or is not known }
      Inc(FPos);
      Name := ParseName;
      if Name = '' then
        Fatal('PEReference: no name'#10)
      else if Peek <> ';' then
        Fatal('PEReference: expecting '';'''#10)
      else
      begin
        Inc(FPos);
        FHasPErefs := True;
        HandleUndeclaredEntity(Name);
      end;
    end
    else
      Fatal('Content error in the internal subset'#10);
    SkipBlanks;
  end;
  if FDisabled then
    Exit;
  if Peek <> '>' then
    Fatal('DOCTYPE improperly terminated'#10)
  else
    Inc(FPos);
end;

{ References to characters are replaced at once, those to other entities when this one is used. }
function TXMLParser.ParseEntityValue: UnicodeString;
var
  Quote: WideChar;
  Start, After: SizeInt;
  C: LongInt;
begin
  Result := '';
  Quote := Peek;
  Inc(FPos);
  Start := FPos;
  while not AtEnd and (FText[FPos] <> Quote) do
    if FText[FPos] = '&' then
      if Peek(1) = '#' then
      begin
        Result := Result + Copy(FText, Start, FPos - Start);
        C := ParseCharRef;
        if C = 0 then
          Exit;
        Result := Result + TextOf(C);
        Start := FPos;
      end
      else
      begin
        { it stays as it is until it is used }
        After := FPos;
        Inc(FPos);
        if (ParseName = '') or (Peek <> ';') then
        begin
          FPos := After;
          Fatal('EntityValue: ''&'' forbidden except for entities references'#10);
          Exit;
        end;
      end
    else
      Inc(FPos);
  Result := Result + Copy(FText, Start, FPos - Start);
  if AtEnd then
    Fatal('EntityValue: " or '' expected'#10)
  else
    Inc(FPos);
end;

{ <!ENTITY name "text">, or one in another file. Those with a % are for the document type itself, and are not used here.
  }
procedure TXMLParser.ParseEntityDecl;
var
  IsParameter, IsUnparsed: Boolean;
  Name, Value, PublicId, Uri: UnicodeString;
begin
  Inc(FPos, 8);
  if not SkipBlanks then
    Fatal('Space required after ''<!ENTITY'''#10);
  IsParameter := Peek = '%';
  if IsParameter then
  begin
    Inc(FPos);
    if not SkipBlanks then
      Fatal('Space required after ''%'''#10);
  end;
  Name := ParseName;
  if Name = '' then
  begin
    Fatal('xmlParseEntityDecl: no name'#10);
    Exit;
  end;
  if Pos(':', Name) > 0 then
    NamespaceError('colons are forbidden from entities names ''' + Name + ''''#10);
  if not SkipBlanks then
    Fatal('Space required after the entity name'#10);
  if (Peek = '"') or (Peek = '''') then
  begin
    Value := ParseEntityValue;
    if not FDisabled and not IsParameter then
      AddEntity(Name, Value, False, False);
  end
  else
  begin
    if not ParseExternalID(PublicId, Uri) then
      Fatal('Entity value required'#10)
    else if Pos('#', Uri) > 0 then
      Fatal('Fragment not allowed'#10);
    IsUnparsed := False;
    if not IsParameter then
    begin
      if (Peek <> '>') and not SkipBlanks then
        Fatal('Space required before ''NDATA'''#10);
      IsUnparsed := LooksAt('NDATA');
      if IsUnparsed then
      begin
        Inc(FPos, 5);
        if not SkipBlanks then
          Fatal('Space required after ''NDATA'''#10);
        ParseName;
      end;
      if not FDisabled then
        AddEntity(Name, '', True, IsUnparsed);
    end;
  end;
  SkipBlanks;
  if Peek <> '>' then
    Fatal('xmlParseEntityDecl: entity ' + Name + ' not terminated'#10)
  else
    Inc(FPos);
end;

{ What the document type said about this attribute of this element: its place in FDeclared, or -1. }
function TXMLParser.DeclarationOf(const Element, Attribute: UnicodeString): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(FDeclared) do
    if (FDeclared[I].Element = Element) and (FDeclared[I].Attribute = Attribute) then
      Exit(I);
  Result := -1;
end;

{ <!ATTLIST element attribute type default>. Only two things matter to a browser: the default value, and whether spaces
  count (they do in CDATA only). }
procedure TXMLParser.ParseAttributeListDecl;
var
  Item: TDeclaredAttribute;
begin
  Inc(FPos, 9);
  if not SkipBlanks then
    Fatal('Space required after ''<!ATTLIST'''#10);
  Item.Element := ParseName;
  if Item.Element = '' then
  begin
    Fatal('ATTLIST: no name for Element'#10);
    Exit;
  end;
  SkipBlanks;
  while not FDisabled and (Peek <> '>') do
  begin
    Item.Attribute := ParseName;
    if Item.Attribute = '' then
      Fatal('ATTLIST: no name for Attribute'#10)
    else if not SkipBlanks then
      Fatal('Space required after the attribute name'#10);
    if FDisabled then
      Exit;
    { its type: a word, or a list of what it may be }
    Item.IsTokens := not LooksAt('CDATA');
    if LooksAt('NOTATION') then
    begin
      Inc(FPos, 8);
      SkipBlanks;
    end;
    if Peek = '(' then
    begin
      while not AtEnd and (Peek <> ')') do
        Inc(FPos);
      if AtEnd then
        Fatal(''')'' required to finish ATTLIST enumeration'#10)
      else
        Inc(FPos);
    end
    else if ParseName = '' then
      Fatal('''('' required to start ATTLIST enumeration'#10);
    if not FDisabled and not SkipBlanks then
      Fatal('Space required after the attribute type'#10);
    if FDisabled then
      Exit;
    Item.HasValue := False;
    Item.Value := '';
    if LooksAt('#REQUIRED') then
      Inc(FPos, 9)
    else if LooksAt('#IMPLIED') then
      Inc(FPos, 8)
    else
    begin
      if LooksAt('#FIXED') then
      begin
        Inc(FPos, 6);
        if not SkipBlanks then
          Fatal('Space required after ''#FIXED'''#10);
      end;
      Item.HasValue := ParseAttValue(Item.IsTokens, Item.Value);
    end;
    if (Peek <> '>') and not SkipBlanks then
      Fatal('Space required after the attribute default value'#10);
    if FDisabled then
      Exit;
    { The first declaration counts. }
    if DeclarationOf(Item.Element, Item.Attribute) < 0 then
    begin
      SetLength(FDeclared, Length(FDeclared) + 1);
      FDeclared[High(FDeclared)] := Item;
    end;
  end;
  if Peek = '>' then
    Inc(FPos);
end;

{ of an element or a notation, which nobody asks for }
procedure TXMLParser.ParseOtherDecl;
var
  Quote: WideChar;
begin
  Quote := #0;
  while not AtEnd and ((Quote <> #0) or (Peek <> '>')) do
  begin
    if Quote <> #0 then
    begin
      if Peek = Quote then
        Quote := #0;
    end
    else if (Peek = '"') or (Peek = '''') then
      Quote := Peek;
    Inc(FPos);
  end;
  if AtEnd then
    Fatal('Content error in the internal subset'#10)
  else
    Inc(FPos);
end;

{ --- TXMLParser: the rest }

{ <?xml version="1.0" encoding="..." standalone="..."?> }
procedure TXMLParser.ParseXMLDecl;

  { version="1.0", if it is there }
  function Field(const Name: UnicodeString; out Value: UnicodeString): Boolean;
  var
    Quote: WideChar;
    Start: SizeInt;
  begin
    Value := '';
    if not LooksAt(Name) then
      Exit(False);
    Inc(FPos, Length(Name));
    SkipBlanks;
    if Peek <> '=' then
    begin
      Fatal('expected ''='''#10);
      Exit(False);
    end;
    Inc(FPos);
    SkipBlanks;
    Quote := Peek;
    if (Quote <> '"') and (Quote <> '''') then
    begin
      Fatal('String not started expecting '' or "'#10);
      Exit(False);
    end;
    Inc(FPos);
    Start := FPos;
    while not AtEnd and (Peek <> Quote) and (Peek <> '<') and (Peek <> '>') do
      Inc(FPos);
    Value := Copy(FText, Start, FPos - Start);
    Result := Peek = Quote;
    if Result then
      Inc(FPos)
    else
      Fatal('String not closed expecting " or '''#10);
  end;

var
  Value: UnicodeString;
begin
  Inc(FPos, 5);
  SkipBlanks;
  FDocument.HasXMLDeclaration := True;
  if not Field('version', Value) then
  begin
    if not FDisabled then
      Fatal('Malformed declaration expecting version'#10);
  end
  else if Copy(Value, 1, 2) <> '1.' then
    Fatal('Unsupported version ''' + Value + ''''#10);
  FDocument.XMLVersion := Value;
  if not SkipBlanks and (Peek <> '?') then
    Fatal('Blank needed here'#10);
  { in which way it was written: that is known already }
  if Field('encoding', Value) then
    FDocument.XMLEncoding := Value;
  SkipBlanks;
  if Field('standalone', Value) then
    FDocument.XMLStandalone := 1 + Ord(Value = 'yes');
  if FDocument.XMLStandalone > 0 then
    if Value = 'yes' then
      FIsStandalone := True
    else if Value <> 'no' then
      Fatal('standalone accepts only ''yes'' or ''no'''#10);
  SkipBlanks;
  if LooksAt('?>') then
    Inc(FPos, 2)
  else
    Fatal('parsing XML declaration: ''?>'' expected'#10);
end;

{ A processing instruction. Style sheets are asked for with one, which somebody else looks for in the tree. }
procedure TXMLParser.ParsePI;
var
  Target: UnicodeString;
  Start: SizeInt;
  C, Size: LongInt;
begin
  Inc(FPos, 2);
  Target := ParseName;
  if Target = '' then
  begin
    Fatal('xmlParsePI : no target name'#10);
    Exit;
  end;
  if Target = 'xml' then
    Fatal('XML declaration allowed only at the start of the document'#10)
  else if ToAsciiLowerString(Target) = 'xml' then
    Fatal('Invalid PI name'#10)
  else if Pos(':', Target) > 0 then
    NamespaceError('colons are forbidden from PI names ''' + Target + ''''#10);
  if not LooksAt('?>') and not SkipBlanks then
    Fatal('ParsePI: PI ' + Target + ' space expected'#10);
  Start := FPos;
  repeat
    C := CodePointAt(FText, FPos, Size);
    if not IsXMLCharacter(C) or LooksAt('?>') then
      Break;
    Inc(FPos, Size);
  until False;
  if not LooksAt('?>') then
  begin
    Fatal('ParsePI: PI ' + Target + ' never end ...'#10);
    Exit;
  end;
  if not FDisabled then
    Append(TProcessingInstruction.Create(FDocument, Target, Copy(FText, Start, FPos - Start)));
  Inc(FPos, 2);
end;

{ Two hyphens may not stand in a comment, other than in HTML. }
procedure TXMLParser.ParseComment;
var
  Start: SizeInt;
  C, Size: LongInt;
begin
  Inc(FPos, 4);
  Start := FPos;
  while not LooksAt('-->') do
  begin
    if AtEnd then
    begin
      Fatal('Comment not terminated '#10'<!--' + Copy(FText, Start, 50) + #10);
      Exit;
    end;
    C := CodePointAt(FText, FPos, Size);
    if not IsXMLCharacter(C) then
      Fatal('xmlParseComment: invalid xmlChar value ' + UnicodeString(IntToStr(C)) + #10)
    else if LooksAt('--') then
      if FPos = Start then
        Fatal('Double hyphen within comment'#10)
      else
        Fatal('Double hyphen within comment: <!--' + Copy(FText, Start, Min(50, FPos - Start)) + #10);
    if FDisabled then
      Exit;
    Inc(FPos, Size);
  end;
  Append(TComment.Create(FDocument, Copy(FText, Start, FPos - Start)));
  Inc(FPos, 3);
end;

{ <![CDATA[ ... ]]>: no character has a special meaning in there. It becomes a node of its own kind. }
procedure TXMLParser.ParseCDSect;
var
  Start: SizeInt;
  C, Size: LongInt;
begin
  Inc(FPos, 9);
  Start := FPos;
  while not LooksAt(']]>') do
  begin
    C := CodePointAt(FText, FPos, Size);
    if not IsXMLCharacter(C) then
    begin
      Fatal('CData section not finished'#10 + Copy(FText, Start, Min(50, FPos - Start)) + #10);
      Exit;
    end;
    Inc(FPos, Size);
  end;
  Append(TCDATASection.Create(FDocument, Copy(FText, Start, FPos - Start)));
  Inc(FPos, 3);
end;

{ Text up to the next tag or entity. }
procedure TXMLParser.ParseCharData;
var
  Start: SizeInt;
  C, Size: LongInt;
begin
  Start := FPos;
  while not AtEnd and (FText[FPos] <> '<') and (FText[FPos] <> '&') do
  begin
    C := CodePointAt(FText, FPos, Size);
    if not IsXMLCharacter(C) then
    begin
      Characters(Copy(FText, Start, FPos - Start));
      Fatal('PCDATA invalid Char value ' + UnicodeString(IntToStr(C)) + #10);
      Exit;
    end;
    if (C = Ord(']')) and LooksAt(']]>') then
    begin
      Fatal('Sequence '']]>'' not allowed in content'#10);
      Exit;
    end;
    Inc(FPos, Size);
  end;
  Characters(Copy(FText, Start, FPos - Start));
end;

{ Every white space in an attribute becomes a space. If the document type says that it is a list of words, several of
  them become one. }
procedure AddToValue(const Text: UnicodeString; IsTokens: Boolean; var InSpace: Boolean; var Value: UnicodeString);
var
  I: SizeInt;
begin
  for I := 1 to Length(Text) do
    if IsBlank(Text[I]) then
    begin
      if not (IsTokens and InSpace) then
        Value := Value + #32;
      InSpace := True;
    end
    else
    begin
      Value := Value + Text[I];
      InSpace := False;
    end;
end;

{ The same as ParseReference, but there can be no tags in an attribute, so the text is only added to the value. }
procedure TXMLParser.ExpandInAttribute(Index: LongInt; IsTokens: Boolean; var InSpace: Boolean;
  var Value: UnicodeString);
var
  OuterText, Name: UnicodeString;
  OuterPos, Start: SizeInt;
  C, Inner: LongInt;
begin
  if not MayExpand(Index) then
    Exit;
  OuterText := FText;
  OuterPos := FPos;
  FText := FEntities[Index].Value;
  FPos := 1;
  FEntities[Index].IsExpanding := True;
  Inc(FDepth);
  while not AtEnd and not FDisabled do
    if FText[FPos] = '<' then
      Fatal('''<'' in entity ''' + FEntities[Index].Name + ''' is not allowed in attributes values'#10)
    else if FText[FPos] <> '&' then
    begin
      Start := FPos;
      while not AtEnd and (FText[FPos] <> '&') and (FText[FPos] <> '<') do
        Inc(FPos);
      AddToValue(Copy(FText, Start, FPos - Start), IsTokens, InSpace, Value);
    end
    else if Peek(1) = '#' then
    begin
      C := ParseCharRef;
      if C = Ord(' ') then
        AddToValue(#32, IsTokens, InSpace, Value)
      else if C <> 0 then
      begin
        Value := Value + TextOf(C);
        InSpace := False;
      end;
    end
    else
    begin
      Name := ParseEntityRef;
      if Name = '' then
        Break;
      if PredefinedEntity(Name) <> '' then
      begin
        Value := Value + PredefinedEntity(Name);
        InSpace := False;
        Continue;
      end;
      Inner := LookupEntity(Name, True);
      if Inner >= 0 then
        ExpandInAttribute(Inner, IsTokens, InSpace, Value);
    end;
  Dec(FDepth);
  FEntities[Index].IsExpanding := False;
  FText := OuterText;
  FPos := OuterPos;
end;

{ The value with its quotation marks. Unlike in HTML they may not be left out, and < may not be in it. }
function TXMLParser.ParseAttValue(IsTokens: Boolean; out Value: UnicodeString): Boolean;
var
  Quote: WideChar;
  Start: SizeInt;
  Index, C, Size: LongInt;
  InSpace: Boolean;
  Name: UnicodeString;
begin
  Result := False;
  Value := '';
  Quote := Peek;
  if (Quote <> '"') and (Quote <> '''') then
  begin
    Fatal('AttValue: " or '' expected'#10);
    Exit;
  end;
  Inc(FPos);
  InSpace := True;
  while not FDisabled do
  begin
    if AtEnd then
    begin
      Fatal('AttValue: '' expected'#10);
      Exit;
    end;
    C := CodePointAt(FText, FPos, Size);
    if C = Ord(Quote) then
      Break;
    if C = Ord('<') then
      Fatal('Unescaped ''<'' not allowed in attributes values'#10)
    else if not IsXMLCharacter(C) then
      Fatal('invalid character in attribute value'#10)
    else if C <> Ord('&') then
    begin
      { a run of plain characters goes at once }
      Start := FPos;
      while not AtEnd and (FText[FPos] <> Quote) and (FText[FPos] <> '&') and (FText[FPos] <> '<') and
        (FText[FPos] > #32) and ((FText[FPos] < #$D800) or (FText[FPos] in [#$E000..#$FFFD])) do
        Inc(FPos);
      if FPos > Start then
      begin
        Value := Value + Copy(FText, Start, FPos - Start);
        InSpace := False;
      end
      else
      begin
        AddToValue(Copy(FText, FPos, Size), IsTokens, InSpace, Value);
        Inc(FPos, Size);
      end;
    end
    else if Peek(1) = '#' then
    begin
      C := ParseCharRef;
      if C = 0 then
        Exit;
      if C = Ord(' ') then
        AddToValue(#32, IsTokens, InSpace, Value)
      else
      begin
        Value := Value + TextOf(C);
        InSpace := False;
      end;
    end
    else
    begin
      Name := ParseEntityRef;
      if Name = '' then
        Continue;
      if PredefinedEntity(Name) <> '' then
      begin
        Value := Value + PredefinedEntity(Name);
        InSpace := False;
        Continue;
      end;
      Index := LookupEntity(Name, True);
      if Index >= 0 then
        ExpandInAttribute(Index, IsTokens, InSpace, Value);
    end;
  end;
  if FDisabled then
    Exit;
  if IsTokens and InSpace and (Value <> '') then
    SetLength(Value, Length(Value) - 1);
  Inc(FPos);
  Result := True;
end;

{ The declaration that is nearest counts, so they are gone through from the end. An empty address takes a declaration
  back. }
function TXMLParser.LookupNamespace(const Prefix: UnicodeString; out Uri: UnicodeString): Boolean;
var
  I: SizeInt;
begin
  if Prefix = 'xml' then
  begin
    Uri := UnicodeString(kXMLNamespaceURI);
    Exit(True);
  end;
  for I := FNamespaces.Size - 1 downto 0 do
    if FNamespaces[I].Prefix = Prefix then
    begin
      Uri := FNamespaces[I].Uri;
      Exit(Uri <> '');
    end;
  Uri := '';
  Result := False;
end;

procedure TXMLParser.PushNamespace(const Prefix, Uri: UnicodeString);
var
  Item: TNamespace;
begin
  Item.Prefix := Prefix;
  Item.Uri := Uri;
  FNamespaces.PushBack(Item);
end;

{ The name as it is written in the text. }
function WithPrefix(const Prefix, Name: UnicodeString): UnicodeString;
begin
  if Prefix = '' then
    Result := Name
  else
    Result := Prefix + ':' + Name;
end;

{ Reads a start tag with its attributes. The declarations of namespaces may come after the names that use them;
  therefore first all attributes are read, and only then it is worked out what the prefixes mean. }
function TXMLParser.ParseStartTag: Boolean;
const
  kXmlnsUri = 'http://www.w3.org/2000/xmlns/';
  kXmlUri = 'http://www.w3.org/XML/1998/namespace';
var
  LocalName, Prefix, FullName, Uri: UnicodeString;
  Attributes: TRawAttributes;
  Item: TRawAttribute;
  FirstNamespace, Start: SizeInt;
  I, J, Declaration: LongInt;
  HasUri: Boolean;
  Open: TOpenElement;
  UriOf: array of UnicodeString;

  { also one that is a default }
  procedure TakeNamespace(const Name, Value: UnicodeString; IsDefaulted: Boolean);
  var
    K: SizeInt;
  begin
    for K := FirstNamespace to FNamespaces.Size - 1 do
      if FNamespaces[K].Prefix = Name then
      begin
        if not IsDefaulted then
          Fatal('Attribute ' + WithPrefix('xmlns', Name) + ' redefined'#10);
        Exit;
      end;
    PushNamespace(Name, Value);
  end;

begin
  Result := False;
  Start := FPos;
  FirstNamespace := FNamespaces.Size;
  Attributes := nil;
  Inc(FPos);
  LocalName := ParseQName(Prefix);
  if LocalName = '' then
  begin
    Fatal('StartTag: invalid element name'#10);
    Exit;
  end;
  FullName := WithPrefix(Prefix, LocalName);
  SkipBlanks;
  while not FDisabled and (Peek <> '>') and not LooksAt('/>') and not AtEnd do
  begin
    Item.Name := ParseQName(Item.Prefix);
    if Item.Name = '' then
    begin
      Fatal('error parsing attribute name'#10);
      Break;
    end;
    SkipBlanks;
    if Peek <> '=' then
      Fatal('Specification mandates value for attribute ' + Item.Name + #10)
    else
    begin
      Inc(FPos);
      SkipBlanks;
      Declaration := DeclarationOf(FullName, WithPrefix(Item.Prefix, Item.Name));
      if ParseAttValue((Declaration >= 0) and FDeclared[Declaration].IsTokens, Item.Value) then
        if (Item.Prefix = '') and (Item.Name = 'xmlns') then
        begin
          if Item.Value = kXmlUri then
            NamespaceError('xml namespace URI cannot be the default namespace'#10)
          else if Item.Value = kXmlnsUri then
            NamespaceError('reuse of the xmlns namespace name is forbidden'#10)
          else
            TakeNamespace('', Item.Value, False);
        end
        else if Item.Prefix = 'xmlns' then
        begin
          if Item.Name = 'xml' then
          begin
            if Item.Value <> kXmlUri then
              NamespaceError('xml namespace prefix mapped to wrong URI'#10);
          end
          else if Item.Value = kXmlUri then
            NamespaceError('xml namespace URI mapped to wrong prefix'#10)
          else if Item.Name = 'xmlns' then
            NamespaceError('redefinition of the xmlns prefix is forbidden'#10)
          else if Item.Value = kXmlnsUri then
            NamespaceError('reuse of the xmlns namespace name is forbidden'#10)
          else if Item.Value = '' then
            NamespaceError('xmlns:' + Item.Name + ': Empty XML namespace is not allowed'#10)
          else
            TakeNamespace(Item.Name, Item.Value, False);
        end
        else
        begin
          SetLength(Attributes, Length(Attributes) + 1);
          Attributes[High(Attributes)] := Item;
        end;
    end;
    if (Peek = '>') or LooksAt('/>') then
      Break;
    if not SkipBlanks then
      Fatal('attributes construct error'#10);
  end;
  { those that the document type gives it }
  for I := 0 to High(FDeclared) do
    if FDeclared[I].HasValue and (FDeclared[I].Element = FullName) then
    begin
      Item.Name := FDeclared[I].Attribute;
      Item.Prefix := '';
      Item.Value := FDeclared[I].Value;
      J := Pos(':', Item.Name);
      if J > 0 then
      begin
        Item.Prefix := Copy(Item.Name, 1, J - 1);
        Item.Name := Copy(Item.Name, J + 1, MaxInt);
      end;
      if (Item.Prefix = '') and (Item.Name = 'xmlns') then
        TakeNamespace('', Item.Value, True)
      else if Item.Prefix = 'xmlns' then
        TakeNamespace(Item.Name, Item.Value, True)
      else
      begin
        J := 0;
        while (J < Length(Attributes)) and
          ((Attributes[J].Name <> Item.Name) or (Attributes[J].Prefix <> Item.Prefix)) do
          Inc(J);
        if J < Length(Attributes) then
          Continue;
        SetLength(Attributes, Length(Attributes) + 1);
        Attributes[High(Attributes)] := Item;
      end;
    end;
  SetLength(UriOf, Length(Attributes));
  { No attribute may be there twice, also not under two prefixes that stand for the same namespace. }
  for I := 0 to High(Attributes) do
  begin
    if (Attributes[I].Prefix <> '') and not LookupNamespace(Attributes[I].Prefix, UriOf[I]) then
      NamespaceError('Namespace prefix ' + Attributes[I].Prefix + ' for ' + Attributes[I].Name + ' on ' + LocalName +
        ' is not defined'#10);
    for J := 0 to I - 1 do
      if (Attributes[J].Name = Attributes[I].Name) and (UriOf[J] = UriOf[I]) then
        if Attributes[J].Prefix = Attributes[I].Prefix then
          Fatal('Attribute ' + WithPrefix(Attributes[I].Prefix, Attributes[I].Name) + ' redefined'#10)
        else if UriOf[I] <> '' then
          NamespaceError('Namespaced Attribute ' + Attributes[I].Name + ' in ''' + UriOf[I] + ''' redefined'#10);
  end;
  HasUri := LookupNamespace(Prefix, Uri);
  if (Prefix <> '') and not HasUri then
    NamespaceError('Namespace prefix ' + Prefix + ' on ' + LocalName + ' is not defined'#10);
  if FDisabled then
    Exit;
  Open.Name := LocalName;
  Open.Prefix := Prefix;
  Open.Start := Start;
  Open.Namespaces := FirstNamespace;
  Open.Target := nil;
  Open.Element := nil;
  FOpen.PushBack(Open);
  StartElement(LocalName, Prefix, Uri, HasUri, FirstNamespace, Attributes);
  if FStopped then
    Exit;
  if LooksAt('/>') then
  begin
    Inc(FPos, 2);
    EndElement;
  end
  else if Peek = '>' then
    Inc(FPos)
  else
  begin
    Fatal('Couldn''t find end of Start Tag ' + LocalName + #10);
    Exit;
  end;
  Result := True;
end;

{ It must have the very name of the element that was opened last. }
procedure TXMLParser.ParseEndTag;
var
  Name, Expected: UnicodeString;
begin
  Inc(FPos, 2);
  Expected := WithPrefix(FOpen[FOpen.Size - 1].Prefix, FOpen[FOpen.Size - 1].Name);
  Name := ParseName;
  SkipBlanks;
  if Peek <> '>' then
    Fatal('expected ''>'''#10)
  else
    Inc(FPos);
  if Name <> Expected then
  begin
    if Name = '' then
      Name := 'unparsable';
    Fatal('Opening and ending tag mismatch: ' + FOpen[FOpen.Size - 1].Name + ' line ' + LineOfOpenTag + ' and ' +
      Name + #10);
  end;
  if not FDisabled then
    EndElement;
end;

procedure TXMLParser.ParseContent(MinDepth: SizeInt);
begin
  while not FDisabled and not FStopped and not AtEnd do
    if Peek = '&' then
      ParseReference
    else if Peek <> '<' then
      ParseCharData
    else if Peek(1) = '/' then
    begin
      { one that was opened outside }
      if FOpen.Size <= MinDepth then
        Exit;
      ParseEndTag;
      if (FOpen.Size = MinDepth) and (FDepth = 0) then
        Exit;
    end
    else if Peek(1) = '?' then
      ParsePI
    else if LooksAt('<!--') then
      ParseComment
    else if LooksAt('<![CDATA[') then
      ParseCDSect
    else if not ParseStartTag then
      Exit;
end;

{ what may stand before and after the element that all is in }
procedure TXMLParser.ParseMisc(MayHaveDocType: Boolean);
begin
  while not FDisabled do
  begin
    SkipBlanks;
    if LooksAt('<?') then
      ParsePI
    else if LooksAt('<!--') then
      ParseComment
    else if MayHaveDocType and LooksAt('<!DOCTYPE') then
    begin
      ParseDocTypeDecl;
      MayHaveDocType := False;
    end
    else
      Exit;
  end;
end;

{ --- TXMLParser: what the document gets }

{ Where the next node goes. }
function TXMLParser.CurrentTarget: TContainerNode;
begin
  if FOpen.Size = 0 then
    Result := FDocument
  else
    Result := FOpen[FOpen.Size - 1].Target;
end;

{ Puts the text that has been gathered into its node. Text may come in many pieces, around entities for example, and to
  add each of them to the node by itself would be slow. }
procedure TXMLParser.UpdateLeafTextNode;
begin
  if FLeaf <> nil then
    FLeaf.ParserAppendData(FBuffered);
  FBuffered := '';
  FLeaf := nil;
end;

{ The node is put into the tree at once, though still empty, as Blink does. }
procedure TXMLParser.Characters(const Text_: UnicodeString);
begin
  if FStopped or (Text_ = '') then
    Exit;
  if FLeaf = nil then
  begin
    FLeaf := TText.Create(FDocument, '');
    CurrentTarget.ParserAppendChild(FLeaf);
  end;
  FBuffered := FBuffered + Text_;
end;

procedure TXMLParser.Append(Node: TNode);
begin
  if FStopped then
    Exit;
  UpdateLeafTextNode;
  CurrentTarget.ParserAppendChild(Node);
end;

{ Makes the element with its attributes and puts it into the tree. The declarations of namespaces become attributes too.
  }
procedure TXMLParser.StartElement(const LocalName, Prefix, Uri: UnicodeString; HasUri: Boolean;
  FirstNamespace: SizeInt; const Attributes: TRawAttributes);
var
  List: TAttributes;
  I: SizeInt;
  Space: UnicodeString;
  Name: TQualifiedName;
  Element: TElement;
  Open: TOpenElement;
  IsKnown: Boolean;
begin
  UpdateLeafTextNode;
  for I := FirstNamespace to FNamespaces.Size - 1 do
  begin
    if FNamespaces[I].Prefix = '' then
      Name := TQualifiedName.Create(NullAtom, XMLNSAtom, kXMLNSNamespaceURI)
    else
      Name := TQualifiedName.Create(XMLNSAtom, TAtomicString.Create(FNamespaces[I].Prefix), kXMLNSNamespaceURI);
    List.PushBack(TAttribute.Create(Name, TAtomicString.Create(FNamespaces[I].Uri)));
  end;
  IsKnown := True;
  for I := 0 to High(Attributes) do
  begin
    Space := '';
    if Attributes[I].Prefix <> '' then
      IsKnown := LookupNamespace(Attributes[I].Prefix, Space);
    if not IsKnown then
      Break;
    List.PushBack(TAttribute.Create(TQualifiedName.Create(TAtomicString.Create(Attributes[I].Prefix),
      TAtomicString.Create(Attributes[I].Name), TAtomicString.Create(Space)),
      TAtomicString.Create(Attributes[I].Value)));
  end;
  if not IsKnown then
  begin
    { the element is not made, and that is the end }
    FOpen.PopBack;
    InsertErrorMessageBlock;
    FStopped := True;
    Exit;
  end;
  if (Prefix <> '') and not HasUri then
    Name := TQualifiedName.Create(TAtomicString.Create(Prefix + ':' + LocalName))
  else
    Name := TQualifiedName.Create(TAtomicString.Create(Prefix), TAtomicString.Create(LocalName),
      TAtomicString.Create(Uri));
  Open := FOpen[FOpen.Size - 1];
  FOpen.PopBack;
  { what is in a template belongs to another document }
  if FOpen.Size = 0 then
    Element := FDocument.CreateElement(Name)
  else
    Element := CurrentTarget.GetDocument.CreateElement(Name);
  Element.SetFlag(kCreatedByParserFlag);
  Element.ParserSetAttributes(List);
  CurrentTarget.ParserAppendChild(Element);
  Element.BeginParsingChildren;
  Open.Element := Element;
  if Element is THTMLTemplateElement then
    Open.Target := THTMLTemplateElement(Element).Content
  else
    Open.Target := Element;
  FOpen.PushBack(Open);
  if FOpen.Size > kMaxTreeDepth then
  begin
    Report(TErrorKind.kFatal, 'Excessive node nesting.');
    InsertErrorMessageBlock;
    FStopped := True;
  end;
end;

{ The namespaces that were declared in the element are forgotten. A script runs as soon as it is read, as in HTML. }
procedure TXMLParser.EndElement;
var
  Open: TOpenElement;
begin
  UpdateLeafTextNode;
  Open := FOpen[FOpen.Size - 1];
  if Open.Target = Open.Element then
    Open.Element.FinishParsingChildren;
  while FNamespaces.Size > Open.Namespaces do
    FNamespaces.PopBack;
  FOpen.PopBack;
  if Assigned(XMLScriptIsRead) and (Open.Element.HasTagName(kScriptTag) or
    Open.Element.HasTagName(kSVGScriptTag)) then
    XMLScriptIsRead(Open.Element);
end;

{ A document: declaration, document type, one element with everything in it, and maybe comments behind it. }
procedure TXMLParser.Parse;
begin
  if AtEnd then
    Fatal('Document is empty'#10)
  else
  begin
    if LooksAt('<?xml') and IsBlank(Peek(5)) then
      ParseXMLDecl;
    if not FDisabled then
      ParseMisc(True);
    if not FDisabled then
      if Peek <> '<' then
        if AtEnd then
          Fatal('Start tag expected, ''<'' not found'#10)
        else
          Fatal('Start tag expected, ''<'' not found')
      else if ParseStartTag then
      begin
        if FOpen.Size > 0 then
          ParseContent(0);
        if not FDisabled and not FStopped then
          if FOpen.Size > 0 then
          begin
            Fatal('Premature end of data in tag ' + FOpen[FOpen.Size - 1].Name + ' line ' +
              LineOfOpenTag + #10);
            UpdateLeafTextNode;
          end
          else
          begin
            ParseMisc(False);
            if not FDisabled and not AtEnd then
              Fatal('Extra content at the end of the document'#10);
          end;
      end;
  end;
  if FStopped then
    Exit;
  if FSawError then
    InsertErrorMessageBlock
  else
    UpdateLeafTextNode;
end;

{ False if there was an error }
function ParseInto(const Text: UnicodeString; Document: TDocument): Boolean;
var
  Parser: TXMLParser;
begin
  Document.IsXML := True;
  Document.CompatibilityMode := kNoQuirksMode;
  Parser := TXMLParser.Create(Document, Text);
  try
    Parser.Parse;
    Result := not Parser.FSawError and not Parser.FStopped;
  finally
    Parser.Free;
  end;
end;

{ The document gets its nodes while the text is read, up to the first mistake. }
procedure ParseXMLInto(const Text: UnicodeString; Document: TDocument);
begin
  ParseInto(Text, Document);
  Document.FinishedParsing;
end;

function ParseXMLDocument(const Text: UnicodeString): TDocument;
begin
  Result := TDocument.Create;
  ParseXMLInto(Text, Result);
end;

{ For innerHTML in a document of XML. The piece is read as a document of its own; its element around has all namespaces
  that are known where the piece belongs. Only if there is no mistake its nodes are moved. }
function ParseXMLFragment(const Text: UnicodeString; Target: TDocumentFragment; ContextElement: TElement): Boolean;
var
  Around: UnicodeString;
  Seen: array of UnicodeString;
  Element: TElement;
  Document: TDocument;
  Child: TNode;
  I: LongInt;

  function Quoted(const S: UnicodeString): UnicodeString;
  begin
    Result := UnicodeStringReplace(UnicodeStringReplace(UnicodeStringReplace(S, '&', '&amp;', [rfReplaceAll]), '"',
      '&quot;',
      [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]);
  end;

  { the nearest one counts }
  procedure Declare(const Name, Uri: UnicodeString);
  var
    Other: UnicodeString;
  begin
    for Other in Seen do
      if Other = Name then
        Exit;
    Insert(Name, Seen, 0);
    Around := Around + ' ' + Name + '="' + Quoted(Uri) + '"';
  end;

begin
  Around := '<x';
  Seen := nil;
  Element := ContextElement;
  while Element <> nil do
  begin
    if Element.Prefix.IsEmpty then
      Declare('xmlns', Element.NamespaceURI)
    else if Element.Prefix.Text <> 'xml' then
      Declare('xmlns:' + Element.Prefix.Text, Element.NamespaceURI);
    for I := 0 to Element.Attributes.Size - 1 do
      if (Element.Attributes[I].Prefix = XMLNSAtom) and not Element.Attributes[I].Value.IsEmpty then
        Declare('xmlns:' + Element.Attributes[I].LocalName.Text, Element.Attributes[I].Value);
    Element := Element.ParentElement;
  end;
  Document := TDocument.Create;
  Result := ParseInto(Around + '>' + Text + '</x>', Document);
  if not Result then
    Exit;
  while Document.DocumentElement.FirstChild <> nil do
  begin
    Child := Document.DocumentElement.FirstChild;
    Target.ParserAppendChild(Child);
  end;
end;

end.
