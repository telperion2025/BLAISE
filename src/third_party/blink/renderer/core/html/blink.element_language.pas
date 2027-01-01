{ blink.element_language - in which language an element is, and which way its
  text runs, as the attributes lang and dir say. After Chromium 150's
  third_party/blink/renderer/core/dom/element.* (ComputeInheritedLanguage,
  ResolveAutoDirectionality) and core/html/html_element.*. (C) 1999-2001 Lars
  Knoll, Antti Koivisto and Dirk Mueller, (C) 2004-2014 Apple Inc., (C) 2007
  David Smith. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - Both are worked out each time that one asks. }
unit blink.element_language;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.atomic_string, blink.text_direction, blink.dom;

{ False if nothing says which it is; empty if it says that it is not known }
function ComputeInheritedLanguage(Element: TElement; out Language: TAtomicString): Boolean;
{ the direction that dir gives to it, or to what is around it }
var
  { once an element with dir="auto" has been asked for its direction, texts matter for more than themselves }
  HasSeenAutoDirection: Boolean;

function DirectionalityOf(Element: TElement): TTextDirection;
{ Is Element, or something around it, an element with dir="auto" or a <bdi>? Then a text that comes or goes in Element
  may turn all of that around. }
function IsWithinAutoDirection(Element: TElement): Boolean;
{ does the element itself say so? auto is found out from its text }
function GetOwnDirection(Element: TElement; out Direction: TTextDirection): Boolean;

implementation

uses blink.qualified_name, blink.attribute, blink.string_functions, blink.form_state;

{ of <meta http-equiv="content-language">. The last one counts }
function DocumentLanguage(Document: TDocument; out Language: TAtomicString): Boolean;
var
  Element: TElement;
  Text: UnicodeString;
  I, Last: SizeInt;
begin
  Result := False;
  Element := NextElement(Document);
  while Element <> nil do
  begin
    if (Element.HTMLTag = kMetaTag) and Element.HasAttribute(kContentAttr) and EqualIgnoringAsciiCase(
      Element.GetAttribute(TQualifiedName(kHttpEquivAttr)), 'content-language') then
    begin
      Text := Element.GetAttribute(TQualifiedName(kContentAttr));
      { a list of languages is not one }
      if Pos(',', Text) = 0 then
      begin
        I := 1;
        while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
        Last := I;
        while (Last <= Length(Text)) and not IsHTMLSpace(Text[Last]) do Inc(Last);
        if Last > I then
        begin
          Language := TAtomicString.Create(Copy(Text, I, Last - I));
          Result := True;
        end;
      end;
    end;
    Element := NextElement(Element);
  end;
end;

{ The language of an element: that of the nearest one around it with a lang attribute, or else of the page. xml:lang
  goes before lang. }
function ComputeInheritedLanguage(Element: TElement; out Language: TAtomicString): Boolean;
var
  Item: PAttribute;
  Node: TElement;
begin
  Language := NullAtom;
  Node := Element;
  while Node <> nil do
  begin
    Item := Node.AttributeItem(kXMLLangAttr);
    if (Item = nil) and (Node.IsHTMLElement or Node.IsSVGElement) then Item := Node.AttributeItem(kLangAttr);
    if Item <> nil then
    begin
      Language := Item.Value;
      Exit(True);
    end;
    { Out of a shadow tree it goes on with the element that the tree belongs to. }
    if Node.ParentNode is TShadowRoot then Node := TShadowRoot(Node.ParentNode).Host
    else Node := Node.ParentElement;
  end;
  Result := Element.IsConnected and DocumentLanguage(Element.GetDocument, Language);
end;

type
  TDirAttribute = (kNoDir, kDirLtr, kDirRtl, kDirAuto);

{ What the dir attribute says. Anything unknown is as if it were not there. }
function GetDirAttribute(Element: TElement): TDirAttribute;
var
  Item: PAttribute;
  Value: UnicodeString;
begin
  if not Element.IsHTMLElement then Exit(kNoDir);
  Item := Element.AttributeItem(kDirAttr);
  if Item = nil then Exit(kNoDir);
  Value := Item.Value;
  if EqualIgnoringAsciiCase(Value, 'ltr') then Result := kDirLtr
  else if EqualIgnoringAsciiCase(Value, 'rtl') then Result := kDirRtl
  else if EqualIgnoringAsciiCase(Value, 'auto') then Result := kDirAuto
  else Result := kNoDir;
end;

{ from the text in it, but for what has a direction of its own }
function ResolveAuto(Element: TElement): TTextDirection;
var
  Node: TNode;
  Child: TElement;
begin
  Result := TTextDirection.kLtr;
  if (Element.HTMLTag = kTextareaTag) or ((Element.HTMLTag = kInputTag) and
    (GetInputType(Element) in [kText, kHidden, kSearch, kTel, kUrl, kEmail, kPassword, kSubmit, kReset, kButton])) then
  begin
    { In a field for text what the user typed decides. }
    BaseDirectionForString(ControlValue(Element), Result);
    Exit;
  end;
  Node := NextNode(Element, Element);
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Child := TElement(Node);
      if (Child.HTMLTag in [kBdiTag, kScriptTag, kStyleTag, kTextareaTag]) or (GetDirAttribute(Child) <> kNoDir) then
      begin
        Node := NextNodeSkippingChildren(Node, Element);
        Continue;
      end;
    end
    { The first letter with a direction decides. }
    else if Node.IsTextNode and BaseDirectionForString(Node.NodeValue, Result) then Exit;
    Node := NextNode(Node, Element);
  end;
end;

{ False if the element says nothing about its direction and so takes that of its parent. A <bdi> always looks at its
  text. }
function GetOwnDirection(Element: TElement; out Direction: TTextDirection): Boolean;
var Dir: TDirAttribute;
begin
  Result := True;
  Direction := TTextDirection.kLtr;
  Dir := GetDirAttribute(Element);
  if (Dir = kNoDir) and (Element.HTMLTag = kBdiTag) then Dir := kDirAuto;
  case Dir of
    kDirRtl: Direction := TTextDirection.kRtl;
    kDirAuto:
    begin
      HasSeenAutoDirection := True;
      Direction := ResolveAuto(Element);
    end;
    { a telephone number runs from left to right }
    kNoDir: Result := (Element.HTMLTag = kInputTag) and (GetInputType(Element) = kTel);
  end;
end;

{ What the :dir() selector asks for. }
function DirectionalityOf(Element: TElement): TTextDirection;
begin
  while Element <> nil do
  begin
    if GetOwnDirection(Element, Result) then Exit;
    if Element.ParentNode is TShadowRoot then Element := TShadowRoot(Element.ParentNode).Host
    else Element := Element.ParentElement;
  end;
  Result := TTextDirection.kLtr;
end;

function IsWithinAutoDirection(Element: TElement): Boolean;
begin
  Result := False;
  { almost no page has any }
  if not HasSeenAutoDirection then Exit;
  while Element <> nil do
  begin
    if (Element.HTMLTag = kBdiTag) or (GetDirAttribute(Element) = kDirAuto) then Exit(True);
    if Element.ParentNode is TShadowRoot then Element := TShadowRoot(Element.ParentNode).Host
    else Element := Element.ParentElement;
  end;
end;

end.
