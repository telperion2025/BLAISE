{ A short way to read small pieces of HTML.

  Pages made by scripts set innerHTML again and again, mostly with a few ordinary elements that are nested as they
  should
  be. The parser for whole pages (blink.html_document_parser) has to be ready for anything: it cuts the text into
  tokens,
  copies them, keeps lists of open elements, and sorts out what is in the wrong place. This one goes through the text
  once and makes the elements as it meets them. It knows few elements, and no mistakes at all. As soon as it meets
  something else, it gives up, takes back what it made, and the other parser reads the text from the beginning. So both
  have to give the same tree wherever this one does not give up; a test compares them.

  Ported from third_party/blink/renderer/core/html/parser/html_document_parser_fastpath.cc and .h of Chromium
  150.0.7871.323. Copyright 2022 The Chromium Authors; Pascal version copyright (c) 2027 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - the original makes one function for each element from templates. Here one function reads them all, and a table says
    what may be in each
  - more elements are known here: headings, sections, td as what is around the text, and some others. Comments are known
    too, and so are templates as what is around the text
  - a button within a button is left to the other parser, which closes the first one. The original nests them
  - forms around the text are looked up once, and controls are told, so that one can read within a form as well
  - a single & before a space is a plain character, and need not be left to the other parser
  - nothing is counted for statistics }
unit blink.html_document_parser_fastpath;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.dom;

{ True if the text was read, and Target has what is in it. Otherwise Target is empty as before. Target must be a
  fragment
  that is not in a page. }
function TryParsingHTMLFragment(const Source: UnicodeString; Target: TDocumentFragment;
  ContextElement: TElement): Boolean;

implementation

uses blink.atomic_string, blink.qualified_name, blink.attribute, blink.html_entity_parser, blink.html_elements,
  blink.html_construction_site;

type
  { what may be in an element }
  TContent = (
    { nothing, and there is no end tag }
    kVoidContent,
    { text and what goes with it, such as span }
    kPhrasingContent,
    { that and blocks }
    kFlowContent,
    { only li, and text }
    kListContent,
    { only option, and text }
    kOptionsContent,
    { only text }
    kTextContent);

  TTagInfo = record
    Name: UnicodeString;
    Tag: THTMLTag;
    Content: TContent;
    { it may be within a span or a paragraph }
    IsPhrasing: Boolean;
  end;
  PTagInfo = ^TTagInfo;

  { What of the elements around matters. A second one of these closes the first, which only the other parser knows. }
  TInside = set of (kInsideA, kInsideLi, kInsideButton);

const
  kTagCount = 46;
  kTags: array[0..kTagCount - 1] of TTagInfo = (
    (Name: 'a'; Tag: kATag; Content: kFlowContent; IsPhrasing: True),
    (Name: 'abbr'; Tag: kAbbrTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'article'; Tag: kArticleTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'aside'; Tag: kAsideTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'b'; Tag: kBTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'br'; Tag: kBrTag; Content: kVoidContent; IsPhrasing: True),
    (Name: 'button'; Tag: kButtonTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'cite'; Tag: kCiteTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'code'; Tag: kCodeTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'div'; Tag: kDivTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'em'; Tag: kEmTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'figcaption'; Tag: kFigcaptionTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'figure'; Tag: kFigureTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'footer'; Tag: kFooterTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'h1'; Tag: kH1Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'h2'; Tag: kH2Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'h3'; Tag: kH3Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'h4'; Tag: kH4Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'h5'; Tag: kH5Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'h6'; Tag: kH6Tag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 'header'; Tag: kHeaderTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'hr'; Tag: kHrTag; Content: kVoidContent; IsPhrasing: False),
    (Name: 'i'; Tag: kITag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'img'; Tag: kImgTag; Content: kVoidContent; IsPhrasing: True),
    (Name: 'input'; Tag: kInputTag; Content: kVoidContent; IsPhrasing: True),
    (Name: 'kbd'; Tag: kKbdTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'label'; Tag: kLabelTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'li'; Tag: kLiTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'main'; Tag: kMainTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'mark'; Tag: kMarkTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'nav'; Tag: kNavTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'ol'; Tag: kOlTag; Content: kListContent; IsPhrasing: False),
    { only within a select, see below }
    (Name: 'option'; Tag: kOptionTag; Content: kTextContent; IsPhrasing: False),
    (Name: 'p'; Tag: kPTag; Content: kPhrasingContent; IsPhrasing: False),
    (Name: 's'; Tag: kSTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'section'; Tag: kSectionTag; Content: kFlowContent; IsPhrasing: False),
    (Name: 'select'; Tag: kSelectTag; Content: kOptionsContent; IsPhrasing: True),
    (Name: 'small'; Tag: kSmallTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'span'; Tag: kSpanTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'strong'; Tag: kStrongTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'sub'; Tag: kSubTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'sup'; Tag: kSupTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'time'; Tag: kTimeTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'u'; Tag: kUTag; Content: kPhrasingContent; IsPhrasing: True),
    (Name: 'ul'; Tag: kUlTag; Content: kListContent; IsPhrasing: False),
    (Name: 'var'; Tag: kVarTag; Content: kPhrasingContent; IsPhrasing: True));

  { Where the text may stand besides in those of the table. In all of these the other parser begins by the rules for the
    body of a page. }
  kOtherContexts = [kBodyTag, kTdTag, kThTag, kTemplateTag];
  kLongestTag = 10;
  kTagPlaces = 256;
  { must be a power of two }
  kNamePlaces = 256;

type
  TFastPathParser = record
    { the next character, and the end. There is always a #0 after the last one }
    P, Ende: PWideChar;
    Failed: Boolean;
    Depth: LongInt;
    Document: TDocument;
    Form: TElement;
    procedure Fail; inline;
    procedure SkipWhitespace; inline;
    function ScanTagName: PTagInfo;
    function ScanReference(var Target: PWideChar): Boolean;
    function ScanEscaped(Last: PWideChar): UnicodeString;
    function ScanText: UnicodeString;
    function ScanValue: TAtomicString;
    procedure ParseAttributes(Element: TElement);
    procedure ParseComment(Parent: TContainerNode);
    procedure ParseElement(Parent: TContainerNode; Content: TContent; Inside: TInside);
    procedure ParseChildren(Parent: TContainerNode; Content: TContent; Inside: TInside);
  end;

var
  { the numbers of the tags in the table, plus one, each at the place that its letters give or the next free one }
  TagPlaces: array[0..kTagPlaces - 1] of Byte;
  TagPlacesAreFilled: Boolean;
  { Names of attributes that were met last, by their letters. Pages use a few names again and again, and to look one up
    among all names takes two hashes. }
  NamePlaces: array[0..kNamePlaces - 1] of TQualifiedName;

function IsSpace(C: WideChar): Boolean; inline;
begin
  Result := (C = ' ') or (C = #10) or (C = #9) or (C = #13) or (C = #12);
end;

function PlaceOfTag(Name: PWideChar; Len: SizeInt): LongInt; inline;
begin
  Result := (Ord(Name[0]) * 7 + Ord(Name[Len - 1]) * 31 + Len) and (kTagPlaces - 1);
end;

procedure FillTagPlaces;
var I, Place: LongInt;
begin
  for I := 0 to kTagCount - 1 do
  begin
    Place := PlaceOfTag(PWideChar(kTags[I].Name), Length(kTags[I].Name));
    while TagPlaces[Place] <> 0 do Place := (Place + 1) and (kTagPlaces - 1);
    TagPlaces[Place] := I + 1;
  end;
  TagPlacesAreFilled := True;
end;

{ nil if it is none that is known here }
function FindTag(Name: PWideChar; Len: SizeInt): PTagInfo;
var Place: LongInt;
begin
  Place := PlaceOfTag(Name, Len);
  while TagPlaces[Place] <> 0 do
  begin
    Result := @kTags[TagPlaces[Place] - 1];
    if (Length(Result^.Name) = Len) and (CompareWord(Pointer(Result^.Name)^, Name^, Len) = 0) then Exit;
    Place := (Place + 1) and (kTagPlaces - 1);
  end;
  Result := nil;
end;

{ From here on nothing that is read counts. All loops end when this is set. }
procedure TFastPathParser.Fail;
begin
  Failed := True;
end;

procedure TFastPathParser.SkipWhitespace;
begin
  while IsSpace(P^) do Inc(P);
end;

{ Reads the name of a tag and the spaces after it. nil if it is not known. }
function TFastPathParser.ScanTagName: PTagInfo;
var Name: array[0..kLongestTag - 1] of WideChar; Len: LongInt; C: WideChar;
begin
  Result := nil;
  Len := 0;
  repeat
    C := P^;
    if (C >= 'A') and (C <= 'Z') then C := WideChar(Ord(C) + 32)
    { digits are for the headings }
    else if not ((C >= 'a') and (C <= 'z') or (C >= '1') and (C <= '6') and (Len > 0)) then Break;
    if Len = kLongestTag then Exit;
    Name[Len] := C;
    Inc(Len);
    Inc(P);
  until False;
  if (Len = 0) or not ((P^ = '>') or (P^ = '/') or IsSpace(P^)) then Exit;
  SkipWhitespace;
  Result := FindTag(@Name[0], Len);
end;

{ At an ampersand. Puts what it stands for to Target. False if that is not a plain case: names without a semicolon have
  many rules. }
function TFastPathParser.ScanReference(var Target: PWideChar): Boolean;
const
  kMaxLength = 20;
var
  Start: PWideChar; Len, I, Value, Digit: LongInt; Name: UnicodeString; Entity: TDecodedHTMLEntity; C: WideChar;
begin
  Inc(P);
  { as in "this & that" }
  if IsSpace(P^) then
  begin
    Target^ := '&';
    Inc(Target);
    Exit(True);
  end;
  Start := P;
  while (P^ <> ';') and (P^ <> #0) and (P - Start <= kMaxLength) do Inc(P);
  if P^ <> ';' then Exit(False);
  Len := P - Start;
  Inc(P);
  if Len < 2 then Exit(False);
  Entity.Length := 0;
  if Start[0] = '#' then
  begin
    Value := 0;
    if (Start[1] = 'x') or (Start[1] = 'X') then
    begin
      if Len = 2 then Exit(False);
      for I := 2 to Len - 1 do
      begin
        C := Start[I];
        if (C >= '0') and (C <= '9') then Digit := Ord(C) - Ord('0')
        else if (C >= 'a') and (C <= 'f') then Digit := Ord(C) - Ord('a') + 10
        else if (C >= 'A') and (C <= 'F') then Digit := Ord(C) - Ord('A') + 10
        else Exit(False);
        Value := Value * 16 + Digit;
        if Value > $10FFFF then Exit(False);
      end;
    end
    else
      for I := 1 to Len - 1 do
      begin
        C := Start[I];
        if (C < '0') or (C > '9') then Exit(False);
        Value := Value * 10 + Ord(C) - Ord('0');
        if Value > $10FFFF then Exit(False);
      end;
    AppendLegalEntityFor(Value, Entity);
  end
  else if (Len = 2) and (Start[1] = 't') and (Start[0] = 'l') then Entity.Append(Ord('<'))
  else if (Len = 2) and (Start[1] = 't') and (Start[0] = 'g') then Entity.Append(Ord('>'))
  else if (Len = 3) and (Start[0] = 'a') and (Start[1] = 'm') and (Start[2] = 'p') then Entity.Append(Ord('&'))
  else
  begin
    SetString(Name, Start, Len);
    if not DecodeNamedEntity(Name, Entity) then Exit(False);
  end;
  for I := 0 to Entity.Length - 1 do
  begin
    Target^ := Entity.Data[I];
    Inc(Target);
  end;
  Result := True;
end;

{ The characters up to Last, in which there are references or the line ends of Windows. What it stands for is never
  longer than the reference itself. }
function TFastPathParser.ScanEscaped(Last: PWideChar): UnicodeString;
var Target: PWideChar;
begin
  SetLength(Result, Last - P);
  Target := Pointer(Result);
  while P < Last do
    case P^ of
      '&':
        { one that reaches beyond the end is none }
        if not ScanReference(Target) or (P > Last) then
        begin
          Fail;
          Exit('');
        end;
      #13:
        begin
          Inc(P);
          if P^ = #10 then Inc(P);
          Target^ := #10;
          Inc(Target);
        end;
    else
      Target^ := P^;
      Inc(Target);
      Inc(P);
    end;
  SetLength(Result, Target - PWideChar(Pointer(Result)));
end;

{ The text up to the next tag. }
function TFastPathParser.ScanText: UnicodeString;
var Start, Q: PWideChar; IsEscaped: Boolean;
begin
  Result := '';
  Start := P;
  Q := P;
  IsEscaped := False;
  while Q^ <> '<' do
  begin
    if Q^ <= '&' then
      if (Q^ = '&') or (Q^ = #13) then IsEscaped := True
      else if Q^ = #0 then
      begin
        if Q = Ende then Break;
        { a #0 in the text }
        Fail;
        Exit;
      end;
    Inc(Q);
  end;
  { longer ones are cut into several }
  if Q - Start >= TText.kDefaultLengthLimit then
  begin
    Fail;
    Exit;
  end;
  if Q = Start then Exit;
  if IsEscaped then Exit(ScanEscaped(Q));
  SetString(Result, Start, Q - Start);
  P := Q;
end;

{ What comes after the = of an attribute. }
function TFastPathParser.ScanValue: TAtomicString;
var Quote: WideChar; Start, Q: PWideChar; IsEscaped: Boolean;
begin
  Result := NullAtom;
  SkipWhitespace;
  Quote := P^;
  if (Quote = '"') or (Quote = '''') then
  begin
    Inc(P);
    Start := P;
    Q := P;
    IsEscaped := False;
    while Q^ <> Quote do
    begin
      if Q^ <= '&' then
        if (Q^ = '&') or (Q^ = #13) then IsEscaped := True
        else if Q^ = #0 then
        begin
          Fail;
          Exit;
        end;
      Inc(Q);
    end;
    if IsEscaped then Result := TAtomicString.Create(ScanEscaped(Q))
    else Result := TAtomicString.Create(Start, Q - Start);
    P := Q + 1;
    Exit;
  end;
  Start := P;
  while (P^ >= 'a') and (P^ <= 'z') or (P^ >= 'A') and (P^ <= 'Z') or (P^ >= '0') and (P^ <= '9') or (P^ = '_') or
    (P^ = '-') do Inc(P);
  if (P^ <> '>') and not IsSpace(P^) then
  begin
    Fail;
    Exit;
  end;
  Result := TAtomicString.Create(Start, P - Start);
end;

{ The name of an attribute from its letters, which are small ones. }
function AttributeName(Name: PWideChar; Len: SizeInt): TQualifiedName;
var Code: LongWord; I: SizeInt; Place: ^TQualifiedName;
begin
  { long names run over the 32 bits, which does no harm to a hash }
  {$push}{$Q-}{$R-}
  Code := LongWord(Len);
  for I := 0 to Len - 1 do Code := LongWord(Code * 5 + Ord(Name[I]));
  {$pop}
  Place := @NamePlaces[(Code xor (Code shr 8)) and (kNamePlaces - 1)];
  if not Place^.IsNull and (Place^.LocalName.Length = Len) and
    (CompareWord(Pointer(Place^.LocalName.Text)^, Name^, Len) = 0) then Exit(Place^);
  Result := TQualifiedName.Create(TAtomicString.Create(Name, Len));
  Place^ := Result;
end;

{ Reads the rest of a start tag. }
procedure TFastPathParser.ParseAttributes(Element: TElement);
const
  kLongestName = 40;
var
  Name: array[0..kLongestName - 1] of WideChar; Len: LongInt; C: WideChar; Attributes: TAttributes;
  QName: TQualifiedName; Value: TAtomicString; I: SizeInt;
begin
  { most often there are none }
  if P^ = '>' then
  begin
    Inc(P);
    Element.ParserSetAttributes(Attributes);
    Exit;
  end;
  repeat
    Len := 0;
    repeat
      C := P^;
      if (C >= 'A') and (C <= 'Z') then C := WideChar(Ord(C) + 32)
      else if not ((C >= 'a') and (C <= 'z') or (C = '-') or (C >= '0') and (C <= '9')) then Break;
      if Len = kLongestName then
      begin
        Fail;
        Exit;
      end;
      Name[Len] := C;
      Inc(Len);
      Inc(P);
    until False;
    if Len = 0 then
    begin
      if P^ = '/' then
      begin
        Inc(P);
        SkipWhitespace;
      end;
      if P^ <> '>' then
      begin
        Fail;
        Exit;
      end;
      Inc(P);
      Break;
    end;
    { onclick and the like make listeners, and "is" may make an element that a script has defined }
    if (Len > 2) and (Name[0] = 'o') and (Name[1] = 'n') or (Len = 2) and (Name[0] = 'i') and (Name[1] = 's') then
    begin
      Fail;
      Exit;
    end;
    SkipWhitespace;
    Value := NullAtom;
    if P^ = '=' then
    begin
      Inc(P);
      Value := ScanValue;
      if Failed then Exit;
      SkipWhitespace;
    end;
    QName := AttributeName(@Name[0], Len);
    { the element would have to know that one was there twice }
    for I := 0 to Attributes.Size - 1 do
      if Attributes.Peek(I)^.Name = QName then
      begin
        Fail;
        Exit;
      end;
    Attributes.PushBack(TAttribute.Create(QName, Value));
  until False;
  Element.ParserSetAttributes(Attributes);
end;

{ Behind the < of a comment. Those with one of the many mistakes one can make in a comment are left to the other
  parser. }
procedure TFastPathParser.ParseComment(Parent: TContainerNode);
var Start: PWideChar; Data: UnicodeString;
begin
  if (P[1] <> '-') or (P[2] <> '-') or (P[3] = '>') or (P[3] = '-') and (P[4] = '>') then
  begin
    Fail;
    Exit;
  end;
  Inc(P, 3);
  Start := P;
  while not ((P^ = '-') and (P[1] = '-') and (P[2] = '>')) do
  begin
    if (P^ = #0) or (P^ = #13) or (P^ = '-') and (P[1] = '-') and (P[2] = '!') then
    begin
      Fail;
      Exit;
    end;
    Inc(P);
  end;
  SetString(Data, Start, P - Start);
  Inc(P, 3);
  Parent.ParserAppendChild(TComment.Create(Document, Data));
end;

{ Behind the < of a start tag. Reads the element with all that is in it. It is put into its parent at once, as the other
  parser does it, since some elements look at what is around them when they arrive. }
procedure TFastPathParser.ParseElement(Parent: TContainerNode; Content: TContent; Inside: TInside);
var Info, Closing: PTagInfo; Element: TElement; Inner: TContent;
begin
  Info := ScanTagName;
  if Info = nil then
  begin
    Fail;
    Exit;
  end;
  Inner := Info^.Content;
  { May it be here? }
  case Content of
    kFlowContent: if Info^.Tag = kOptionTag then Fail;
    kPhrasingContent: if not Info^.IsPhrasing then Fail;
    kListContent: if Info^.Tag <> kLiTag then Fail;
    kOptionsContent: if Info^.Tag <> kOptionTag then Fail;
  else
    Fail;
  end;
  case Info^.Tag of
    kATag:
      begin
        if kInsideA in Inside then Fail;
        Include(Inside, kInsideA);
        { a link can have blocks in it, if what it is in can }
        if Content = kPhrasingContent then Inner := kPhrasingContent;
      end;
    kLiTag:
      begin
        { a list in between separates them }
        if (kInsideLi in Inside) and (Content <> kListContent) then Fail;
        Include(Inside, kInsideLi);
      end;
    kButtonTag:
      begin
        if kInsideButton in Inside then Fail;
        Include(Inside, kInsideButton);
      end;
  end;
  if Failed then Exit;
  Element := Document.CreateElement(Info^.Tag);
  Element.SetFlag(kCreatedByParserFlag);
  if (Form <> nil) and Element.IsFormAssociated then Element.AssociateWithForm(Form);
  ParseAttributes(Element);
  if Failed then Exit;
  Parent.ParserAppendChild(Element);
  Element.BeginParsingChildren;
  if Inner <> kVoidContent then
  begin
    ParseChildren(Element, Inner, Inside);
    { now there must be its end tag }
    if Failed or (P = Ende) then
    begin
      Fail;
      Exit;
    end;
    Inc(P);
    Closing := ScanTagName;
    if (Closing <> Info) or (P^ <> '>') then
    begin
      Fail;
      Exit;
    end;
    Inc(P);
  end;
  Element.FinishParsingChildren;
end;

{ Reads until the end or to the / of an end tag. }
procedure TFastPathParser.ParseChildren(Parent: TContainerNode; Content: TContent; Inside: TInside);
var Text: UnicodeString;
begin
  repeat
    if P^ <> '<' then
    begin
      Text := ScanText;
      if Failed then Exit;
      if Text <> '' then Parent.ParserAppendChild(TText.Create(Document, Text));
      if P = Ende then Exit;
    end;
    Inc(P);
    if P^ = '/' then Exit;
    if P^ = '!' then ParseComment(Parent)
    else
    begin
      Inc(Depth);
      if Depth = kMaximumHTMLParserDOMTreeDepth then
      begin
        Fail;
        Exit;
      end;
      ParseElement(Parent, Content, Inside);
      Dec(Depth);
    end;
  until Failed;
end;

{ How text is read that stands in such an element. False if this cannot be done here. }
function ContentOfContext(Element: TElement; out Content: TContent): Boolean;
var I: LongInt;
begin
  Content := kFlowContent;
  if not Element.IsHTMLElement then Exit(False);
  if Element.HTMLTag in kOtherContexts then Exit(True);
  for I := 0 to kTagCount - 1 do
    if kTags[I].Tag = Element.HTMLTag then
    begin
      { What is around the text is not among the open elements of the other parser. So even in a span there may be
        anything. }
      if kTags[I].Content >= kOptionsContent then Content := kTags[I].Content;
      Exit(kTags[I].Content <> kVoidContent);
    end;
  Result := False;
end;

function TryParsingHTMLFragment(const Source: UnicodeString; Target: TDocumentFragment;
  ContextElement: TElement): Boolean;
var Parser: TFastPathParser; Content: TContent; Node: TNode;
begin
  if not ContentOfContext(ContextElement, Content) then Exit(False);
  if Source = '' then Exit(True);
  if not TagPlacesAreFilled then FillTagPlaces;
  Parser.P := PWideChar(Source);
  Parser.Ende := Parser.P + Length(Source);
  Parser.Failed := False;
  Parser.Depth := 0;
  Parser.Document := Target.GetDocument;
  Parser.Form := nil;
  if not ContextElement.GetDocument.IsTemplateDocument then
  begin
    { controls that are read into a form belong to it }
    Node := ContextElement;
    while (Node <> nil) and not Node.HasTagName(kFormTag) do Node := Node.ParentNode;
    Parser.Form := TElement(Node);
  end;
  Parser.ParseChildren(Target, Content, []);
  { an end tag too many, or a #0 }
  Result := not Parser.Failed and (Parser.P = Parser.Ende);
  if not Result then Target.RemoveChildren;
end;

end.
