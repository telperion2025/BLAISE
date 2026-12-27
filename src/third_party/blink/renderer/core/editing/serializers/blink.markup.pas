{ blink.markup - a tree as text, in HTML or in XML. After core/editing/serializers/markup_accumulator.* and
  markup_formatter.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2004-2012 Apple Inc., 2009, 2010 Google Inc. BSD
  licence, see licences/blink-apple.txt. Pascal version copyright (c) 2026 telperion2025. }
unit blink.markup;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.dom;

type
  TShadowRootInclusion = record
    { those that say serializable }
    AnySerializable: Boolean;
    Roots: array of TShadowRoot;
  end;

{ innerHTML with ChildrenOnly, and otherwise outerHTML }
function HTMLOf(Node: TNode; ChildrenOnly: Boolean): UnicodeString; overload;
function HTMLOf(Node: TNode; ChildrenOnly: Boolean; const Inclusion: TShadowRootInclusion): UnicodeString; overload;
function XMLOf(Node: TNode; ChildrenOnly: Boolean): UnicodeString;
{ an element of HTML that has no end, such as br }
function CannotHaveEndTag(Element: TElement): Boolean;

implementation

uses
  SysUtils, blink.atomic_string, blink.qualified_name, blink.attribute, blink.literal_buffer, blink.html_elements;

type
  TEntity = (kAmp, kLt, kGt, kQuot, kNbsp, kTab, kLineFeed, kCarriageReturn);
  TEntities = set of TEntity;

const
  kEntityCharacters: array[TEntity] of WideChar = ('&', '<', '>', '"', #160, #9, #10, #13);
  kEntityTexts: array[TEntity] of UnicodeString = ('&amp;', '&lt;', '&gt;', '&quot;', '&nbsp;', '&#9;', '&#10;',
    '&#13;');
  kInText = [TEntity.kAmp, TEntity.kLt, TEntity.kGt];
  kInAttribute = kInText + [TEntity.kQuot, TEntity.kTab, TEntity.kLineFeed, TEntity.kCarriageReturn];
  kInHTMLText = kInText + [TEntity.kNbsp];
  kInHTMLAttribute = kInHTMLText + [TEntity.kQuot];

type
  TPrefix = record
    Prefix, NamespaceURI: UnicodeString;
  end;

  TWriter = record
    Text: TLiteralBuffer;
    IsHTML: Boolean;
    Inclusion: TShadowRootInclusion;
    { of XML: those of the elements around come first }
    Prefixes: array of TPrefix;
    { what has no prefix }
    ContextNamespace: UnicodeString;
    NextPrefix: LongInt;
    procedure AddEscaped(const S: UnicodeString; Entities: TEntities);
    procedure AddAttribute(const Prefix, Name, Value: UnicodeString);
    function NamespaceOf(const Prefix: UnicodeString): UnicodeString;
    procedure AddPrefix(const Prefix, URI: UnicodeString);
    function PreferredPrefix(const URI, Preferred: UnicodeString): UnicodeString;
    function NewPrefix(const URI: UnicodeString): UnicodeString;
    procedure OpenTag(const Prefix, Name: UnicodeString);
    procedure AddXMLAttribute(const A: TAttribute);
    { which prefix the end has }
    function StartXML(Element: TElement): UnicodeString;
    procedure StartHTML(Element: TElement);
    procedure WriteShadowTree(Root: TShadowRoot);
    procedure WriteChildren(Node: TNode);
    procedure Write(Node: TNode; ChildrenOnly: Boolean);
  end;

function CannotHaveEndTag(Element: TElement): Boolean;
begin
  Result := Element.HTMLTag in [THTMLTag.kAreaTag, THTMLTag.kBaseTag, THTMLTag.kBasefontTag, THTMLTag.kBgsoundTag,
    THTMLTag.kBrTag, THTMLTag.kColTag, THTMLTag.kEmbedTag, THTMLTag.kFrameTag, THTMLTag.kHrTag, THTMLTag.kImgTag,
    THTMLTag.kInputTag, THTMLTag.kKeygenTag, THTMLTag.kLinkTag, THTMLTag.kMetaTag, THTMLTag.kParamTag,
    THTMLTag.kSourceTag, THTMLTag.kTrackTag, THTMLTag.kWbrTag];
end;

function IsNamespaceDeclaration(const A: TAttribute): Boolean; inline;
begin
  Result := A.Prefix.IsEmpty and (A.LocalName = XMLNSAtom);
end;

procedure TWriter.AddEscaped(const S: UnicodeString; Entities: TEntities);
var
  I, Done: LongInt;
  E: TEntity;
begin
  Done := 1;
  if Entities <> [] then
    for I := 1 to Length(S) do
      if (S[I] <= '>') or (S[I] = #160) then
        for E in Entities do
          if S[I] = kEntityCharacters[E] then
          begin
            Text.AddChars(@S[Done], I - Done);
            Text.Append(kEntityTexts[E]);
            Done := I + 1;
            Break;
          end;
  if Done <= Length(S) then
    Text.AddChars(@S[Done], Length(S) - Done + 1);
end;

procedure TWriter.AddAttribute(const Prefix, Name, Value: UnicodeString);
begin
  Text.AddChar(' ');
  if Prefix <> '' then
  begin
    Text.Append(Prefix);
    Text.AddChar(':');
  end;
  Text.Append(Name);
  Text.Append('="');
  if IsHTML then
    AddEscaped(Value, kInHTMLAttribute)
  else
    AddEscaped(Value, kInAttribute);
  Text.AddChar('"');
end;

procedure TWriter.OpenTag(const Prefix, Name: UnicodeString);
begin
  Text.AddChar('<');
  if Prefix <> '' then
  begin
    Text.Append(Prefix);
    Text.AddChar(':');
  end;
  Text.Append(Name);
end;

{ --- the prefixes of XML --- }

function TWriter.NamespaceOf(const Prefix: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := High(Prefixes) downto 0 do
    if Prefixes[I].Prefix = Prefix then
      Exit(Prefixes[I].NamespaceURI);
end;

procedure TWriter.AddPrefix(const Prefix, URI: UnicodeString);
var
  P: TPrefix;
begin
  P.Prefix := Prefix;
  P.NamespaceURI := URI;
  Insert(P, Prefixes, Length(Prefixes));
end;

{ '' if there is none }
function TWriter.PreferredPrefix(const URI, Preferred: UnicodeString): UnicodeString;
var
  Used: UnicodeString;
  I: LongInt;
begin
  Used := NamespaceOf(Preferred);
  if (Preferred <> '') and (Used = URI) and (Used <> '') then
    Exit(Preferred);
  for I := High(Prefixes) downto 0 do
    if (Prefixes[I].NamespaceURI = URI) and (NamespaceOf(Prefixes[I].Prefix) = URI) then
      Exit(Prefixes[I].Prefix);
  if Used = '' then
    Result := Preferred
  else
    Result := '';
end;

function TWriter.NewPrefix(const URI: UnicodeString): UnicodeString;
begin
  repeat
    Result := UnicodeString('ns' + IntToStr(NextPrefix));
    Inc(NextPrefix);
  until NamespaceOf(Result) = '';
  AddPrefix(Result, URI);
end;

procedure TWriter.AddXMLAttribute(const A: TAttribute);
var
  URI, Prefix: UnicodeString;
begin
  URI := A.NamespaceURI;
  if URI = '' then
  begin
    AddAttribute('', A.LocalName, A.Value);
    Exit;
  end;
  Prefix := PreferredPrefix(URI, A.Prefix);
  if URI = kXMLNSNamespaceURI.Text then
  begin
    if A.Prefix.IsEmpty and (A.LocalName <> XMLNSAtom) then
      Prefix := 'xmlns';
  end
  else if (Prefix = '') or (NamespaceOf(Prefix) <> URI) then
    if (Prefix = '') or (NamespaceOf(Prefix) <> '') then
    begin
      Prefix := NewPrefix(URI);
      AddAttribute('xmlns', Prefix, URI);
    end
    else
    begin
      AddPrefix(Prefix, URI);
      AddAttribute('xmlns', Prefix, URI);
    end;
  AddAttribute(Prefix, A.LocalName, A.Value);
end;

function TWriter.StartXML(Element: TElement): UnicodeString;
var
  A: TAttribute;
  I: LongInt;
  HasDefault, Ignores: Boolean;
  Default_, URI, Candidate, Inherited_: UnicodeString;

  procedure TakeDefault;
  begin
    if HasDefault then
      ContextNamespace := Default_;
  end;

begin
  HasDefault := False;
  Default_ := '';
  Ignores := False;
  for I := 0 to Element.Attributes.Size - 1 do
  begin
    A := Element.Attributes[I];
    { also one that is in no namespace, but looks like this }
    if A.LocalName = XMLNSAtom then
    begin
      HasDefault := True;
      Default_ := A.Value;
    end
    else if A.Prefix = XMLNSAtom then
      AddPrefix(A.LocalName, A.Value);
  end;
  Inherited_ := ContextNamespace;
  URI := Element.NamespaceURI;
  if Inherited_ = URI then
  begin
    Ignores := HasDefault;
    Result := '';
    OpenTag('', Element.LocalName);
  end
  else
  begin
    Result := Element.Prefix;
    Candidate := '';
    if (URI <> '') and ((Result <> '') or not HasDefault or (URI <> Default_)) then
      Candidate := PreferredPrefix(URI, Result);
    if (Candidate <> '') and (NamespaceOf(Candidate) <> '') then
    begin
      OpenTag(Candidate, Element.LocalName);
      Result := Candidate;
      if Default_ <> kXMLNamespaceURI.Text then
        TakeDefault;
    end
    else if Result <> '' then
    begin
      if Element.GetAttribute('xmlns:' + Result) <> NullAtom then
        Result := NewPrefix(URI)
      else
        AddPrefix(Result, URI);
      OpenTag(Result, Element.LocalName);
      AddAttribute('xmlns', Result, URI);
      TakeDefault;
    end
    else
    begin
      Ignores := not HasDefault or (Default_ <> URI);
      ContextNamespace := URI;
      OpenTag('', Element.LocalName);
      if Ignores then
        AddAttribute('', 'xmlns', URI);
    end;
  end;
  for I := 0 to Element.Attributes.Size - 1 do
  begin
    A := Element.Attributes[I];
    if not Ignores or not (IsNamespaceDeclaration(A) and (A.NamespaceURI = kXMLNSNamespaceURI)) or
      (A.Value.Text = URI) then
      AddXMLAttribute(A);
  end;
  if (Element.FirstChild = nil) and (not Element.IsHTMLElement or CannotHaveEndTag(Element)) then
  begin
    if Element.IsHTMLElement then
      Text.AddChar(' ');
    Text.AddChar('/');
  end;
  Text.AddChar('>');
end;

{ --- HTML --- }

function HTMLPrefix(const A: TAttribute): UnicodeString;
begin
  if A.NamespaceURI = kXMLNSNamespaceURI then
  begin
    if A.Prefix.IsEmpty and (A.LocalName <> XMLNSAtom) then
      Exit('xmlns');
  end
  else if A.NamespaceURI = kXMLNamespaceURI then
    Exit('xml')
  else if A.NamespaceURI = kXLinkNamespaceURI then
    Exit('xlink');
  Result := A.Prefix;
end;

procedure TWriter.StartHTML(Element: TElement);
var
  I: LongInt;
begin
  OpenTag(Element.Prefix, Element.LocalName);
  if not Element.IsValue.IsEmpty and not Element.HasAttribute(THTMLAttr.kIsAttr) then
    AddAttribute('', 'is', Element.IsValue);
  for I := 0 to Element.Attributes.Size - 1 do
    AddAttribute(HTMLPrefix(Element.Attributes[I]), Element.Attributes[I].LocalName, Element.Attributes[I].Value);
  Text.AddChar('>');
end;

procedure TWriter.WriteShadowTree(Root: TShadowRoot);
var
  Fits: Boolean;
  Other: TShadowRoot;
begin
  if Root = nil then
    Exit;
  Fits := Inclusion.AnySerializable and Root.IsSerializable;
  for Other in Inclusion.Roots do
    if Other = Root then
      Fits := True;
  if not Fits then
    Exit;
  if Root.Mode = TShadowRootMode.kOpenMode then
    Text.Append('<template shadowrootmode="open"')
  else
    Text.Append('<template shadowrootmode="closed"');
  if Root.DelegatesFocus then
    Text.Append(' shadowrootdelegatesfocus=""');
  if Root.IsSerializable then
    Text.Append(' shadowrootserializable=""');
  if Root.IsClonable then
    Text.Append(' shadowrootclonable=""');
  if Root.KeepsRegistryNull then
    Text.Append(' shadowrootcustomelementregistry=""');
  Text.AddChar('>');
  WriteChildren(Root);
  Text.Append('</template>');
end;

{ --- both --- }

procedure TWriter.WriteChildren(Node: TNode);
var
  Child: TNode;
begin
  if (Node is THTMLTemplateElement) and (THTMLTemplateElement(Node).Content <> nil) then
    Node := THTMLTemplateElement(Node).Content;
  Child := Node.FirstChild;
  while Child <> nil do
  begin
    Write(Child, False);
    Child := Child.NextSibling;
  end;
end;

{ what is in these is written as it is }
function IsRaw(Element: TElement): Boolean;
begin
  if Element = nil then
    Exit(False);
  if Element.HTMLTag = THTMLTag.kNoscriptTag then
    Exit(Element.GetDocument.Window <> nil);
  Result := Element.HTMLTag in [THTMLTag.kScriptTag, THTMLTag.kStyleTag, THTMLTag.kXmpTag, THTMLTag.kIframeTag,
    THTMLTag.kPlaintextTag, THTMLTag.kNoembedTag, THTMLTag.kNoframesTag];
end;

procedure TWriter.Write(Node: TNode; ChildrenOnly: Boolean);
var
  Element: TElement;
  Doctype: TDocumentType;
  Prefix, SavedNamespace: UnicodeString;
  SavedCount: LongInt;
begin
  if Node.IsElementNode then
  begin
    Element := TElement(Node);
    SavedCount := Length(Prefixes);
    SavedNamespace := ContextNamespace;
    Prefix := '';
    if not ChildrenOnly then
      if IsHTML then
      begin
        StartHTML(Element);
        Prefix := Element.Prefix;
      end
      else
        Prefix := StartXML(Element);
    if not (IsHTML and CannotHaveEndTag(Element)) then
    begin
      if IsHTML then
        WriteShadowTree(Element.AuthorShadowRoot);
      WriteChildren(Element);
      if not ChildrenOnly and (IsHTML or (Element.FirstChild <> nil) or (Element.IsHTMLElement and not
        CannotHaveEndTag(Element))) then
      begin
        Text.Append('</');
        if Prefix <> '' then
        begin
          Text.Append(Prefix);
          Text.AddChar(':');
        end;
        Text.Append(Element.LocalName);
        Text.AddChar('>');
      end;
    end;
    SetLength(Prefixes, SavedCount);
    ContextNamespace := SavedNamespace;
    Exit;
  end;
  if not ChildrenOnly then
    case Node.GetNodeType of
      TNodeType.kTextNode, TNodeType.kCdataSectionNode:
        if not IsHTML and (Node.GetNodeType = TNodeType.kCdataSectionNode) then
        begin
          Text.Append('<![CDATA[');
          Text.Append(TText(Node).Data);
          Text.Append(']]>');
        end
        else if not IsHTML then
          AddEscaped(TText(Node).Data, kInText)
        else if IsRaw(Node.ParentElement) then
          Text.Append(TText(Node).Data)
        else
          AddEscaped(TText(Node).Data, kInHTMLText);
      TNodeType.kAttributeNode:
        AddEscaped(TAttr(Node).Value, kInAttribute);
      TNodeType.kCommentNode:
        begin
          Text.Append('<!--');
          Text.Append(TComment(Node).Data);
          Text.Append('-->');
        end;
      TNodeType.kProcessingInstructionNode:
        begin
          Text.Append('<?');
          Text.Append(TProcessingInstruction(Node).Target);
          Text.AddChar(' ');
          Text.Append(TProcessingInstruction(Node).Data);
          Text.Append('?>');
        end;
      TNodeType.kDocumentTypeNode:
        begin
          Doctype := TDocumentType(Node);
          if Doctype.Name <> '' then
          begin
            Text.Append('<!DOCTYPE ');
            Text.Append(Doctype.Name);
            if Doctype.PublicId <> '' then
            begin
              Text.Append(' PUBLIC "' + Doctype.PublicId + '"');
              if Doctype.SystemId <> '' then
                Text.Append(' "' + Doctype.SystemId + '"');
            end
            else if Doctype.SystemId <> '' then
              Text.Append(' SYSTEM "' + Doctype.SystemId + '"');
            Text.AddChar('>');
          end;
        end;
      TNodeType.kDocumentNode:
        if TDocument(Node).HasXMLDeclaration then
        begin
          Text.Append('<?xml version="' + TDocument(Node).XMLVersion);
          if TDocument(Node).XMLEncoding <> '' then
            Text.Append('" encoding="' + TDocument(Node).XMLEncoding);
          if TDocument(Node).XMLStandalone = 1 then
            Text.Append('" standalone="no')
          else if TDocument(Node).XMLStandalone = 2 then
            Text.Append('" standalone="yes');
          Text.Append('"?>');
        end;
    end;
  WriteChildren(Node);
end;

function HTMLOf(Node: TNode; ChildrenOnly: Boolean; const Inclusion: TShadowRootInclusion): UnicodeString;
var
  W: TWriter;
begin
  W.IsHTML := True;
  W.Inclusion := Inclusion;
  if (Node is TShadowRoot) and ChildrenOnly then
    W.WriteChildren(Node)
  else
    W.Write(Node, ChildrenOnly);
  Result := W.Text.AsString;
end;

function HTMLOf(Node: TNode; ChildrenOnly: Boolean): UnicodeString;
var
  None: TShadowRootInclusion;
begin
  None.AnySerializable := False;
  None.Roots := nil;
  Result := HTMLOf(Node, ChildrenOnly, None);
end;

function XMLOf(Node: TNode; ChildrenOnly: Boolean): UnicodeString;
var
  W: TWriter;
begin
  W.IsHTML := False;
  W.Inclusion.AnySerializable := False;
  W.NextPrefix := 1;
  W.AddPrefix('xml', kXMLNamespaceURI);
  W.Write(Node, ChildrenOnly);
  Result := W.Text.AsString;
end;

end.
