{ blink.html_meta_element - what <meta> says about referrers and about a page that comes by itself. After
  core/html/html_meta_element.cc of Blink, Chromium 150.0.7871.323. Copyright 1999 Lars Knoll and Antti Koivisto, 2001
  Dirk Mueller, 2003, 2010 Apple Inc.; Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt.
  What is different here: the encoding is found by the decoder, the language by element_language. Nothing is done for
  the viewport, client hints and content security policies. }
unit blink.html_meta_element;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

procedure RegisterMetaElements;

implementation

uses
  SysUtils, blink.atomic_string, blink.dom, blink.html_elements, blink.local_frame, blink.names, blink.qualified_name,
  blink.reflection;

type
  THTMLMetaElement = class(THTMLElement)
  private
    procedure Process;
  public
    procedure DidInsertSubtree; override;
    procedure AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean); override;
  end;

{ '' if it means nothing. Only here the old words count, and there may be only one }
function PolicyOf(const Text: UnicodeString): RawByteString;
var
  Word: RawByteString;
begin
  Word := UTF8Encode(LowerCase(Text));
  if Word = 'never' then
    Result := 'no-referrer'
  else if Word = 'always' then
    Result := 'unsafe-url'
  else if Word = 'default' then
    Result := 'strict-origin-when-cross-origin'
  else if Word = 'origin-when-crossorigin' then
    Result := 'origin-when-cross-origin'
  else if Pos(',', Word) > 0 then
    Result := ''
  else
    Result := TakePolicy(Word);
end;

{ Looks at the element whenever something of it changes. A page has many meta elements, and two kinds mean something
  here: how much is told to other sites about where a link was, and to go to another address after some seconds. The
  size of the window (name="viewport") only matters on small screens. }
procedure THTMLMetaElement.Process;
var
  W: TDOMWindow;
  Content: UnicodeString;
  Policy: RawByteString;
begin
  if not IsConnected or IsInShadowTree or not HasAttribute(TQualifiedName(kContentAttr)) then
    Exit;
  W := WindowOf(Self);
  if (W = nil) or not W.IsShown then
    Exit;
  Content := GetAttribute(TQualifiedName(kContentAttr)).Text;
  if SameText(GetAttribute(TQualifiedName(kNameAttr)).Text, 'referrer') then
  begin
    Policy := PolicyOf(Content);
    if Policy <> '' then
      W.ReferrerPolicy := Policy;
  end;
  if SameText(GetAttribute(TQualifiedName(kHttpEquivAttr)).Text, 'refresh') then
    W.Refresh(Content);
end;

{ It only counts once it is in a page. }
procedure THTMLMetaElement.DidInsertSubtree;
begin
  inherited DidInsertSubtree;
  Process;
end;

procedure THTMLMetaElement.AttributeChanged(const Name: TQualifiedName; const Value: TAtomicString; IsNull: Boolean);
begin
  inherited AttributeChanged(Name, Value, IsNull);
  if (Name = kContentAttr) or (Name = kNameAttr) or (Name = kHttpEquivAttr) then
    Process;
end;

procedure RegisterMetaElements;
begin
  HTMLElementClasses[THTMLTag.kMetaTag] := THTMLMetaElement;
end;

end.
