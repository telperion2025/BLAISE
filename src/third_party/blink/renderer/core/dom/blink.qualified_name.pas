{ blink.qualified_name - the names of elements and attributes, with their
  namespaces. Ported from core/dom/qualified_name.h, .cc and the *_names files
  that Blink's build makes, Chromium 150.0.7871.323. Copyright (C) 2005, 2006,
  2009 Apple Inc.; Pascal version copyright (c) 2026 Andrew Christison. GNU LGPL 2
  or later, see licences/lgpl-2.txt.

  What is different here:

  - A name is a pointer to its parts, of which there is one of each kind, and
    which stay to the end of the program.
  - The names that Blink knows are numbers: kDivTag, kSVGPathTag, kClassAttr,
    kXLinkHrefAttr. They turn into a TQualifiedName by themselves, and a name
    can be compared with one. The parts of a name hold its number, so that one
    can also use it in a case. }
unit blink.qualified_name;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses blink.atomic_string;

type
  {$i blink.qualified_name_lists.inc}

type
  TXMLAttr = (kXMLUnknownAttr, kXMLLangAttr, kXMLSpaceAttr);
  TXMLNSAttr = (kXMLNSUnknownAttr, kXMLNSXmlnsAttr);

  TNamespaceKind = (kOtherNamespace, kNoNamespace, kHTMLNamespace, kSVGNamespace, kMathMLNamespace,
    kXLinkNamespace, kXMLNamespace, kXMLNSNamespace);

  TQualifiedNameImpl = record
    Prefix, LocalName, NamespaceURI: TAtomicString;
    { as tagName gives it for HTML; empty until it is asked for }
    LocalNameUpper: TAtomicString;
    { in small letters, as style sheets keep it; empty until it is asked for }
    LocalNameLower: TAtomicString;
    Kind: TNamespaceKind;
    { what it is as an element, if its namespace is that one }
    HTMLTag: THTMLTag;
    SVGTag: TSVGTag;
    MathMLTag: TMathMLTag;
    { what it is as an attribute }
    HTMLAttr: THTMLAttr;
    SVGAttr: TSVGAttr;
    MathMLAttr: TMathMLAttr;
    XLinkAttr: TXLinkAttr;
    XMLAttr: TXMLAttr;
    IsStatic: Boolean;
  end;
  PQualifiedNameImpl = ^TQualifiedNameImpl;

  TQualifiedName = record
  private
    FImpl: PQualifiedNameImpl;
    function GetPrefix: TAtomicString; inline;
    function GetLocalName: TAtomicString; inline;
    function GetNamespaceURI: TAtomicString; inline;
  public
    constructor Create(const Prefix, LocalName, NamespaceURI: TAtomicString); overload;
    { in no namespace }
    constructor Create(const LocalName: TAtomicString); overload;
    { the same but for the prefix }
    function Matches(const Other: TQualifiedName): Boolean; inline;
    function HasPrefix: Boolean; inline;
    function LocalNameUpper: TAtomicString;
    function LocalNameLower: TAtomicString;
    function IsNull: Boolean; inline;
    function IsDefinedName: Boolean; inline;
    { with its prefix, if it has one }
    function ToString: UnicodeString;
    class operator Equal(const A, B: TQualifiedName): Boolean; inline;
    class operator NotEqual(const A, B: TQualifiedName): Boolean; inline;
    class operator Implicit(Tag: THTMLTag): TQualifiedName; inline;
    class operator Implicit(Tag: TSVGTag): TQualifiedName; inline;
    class operator Implicit(Tag: TMathMLTag): TQualifiedName; inline;
    class operator Implicit(Attr: THTMLAttr): TQualifiedName; inline;
    class operator Implicit(Attr: TSVGAttr): TQualifiedName; inline;
    class operator Implicit(Attr: TMathMLAttr): TQualifiedName; inline;
    class operator Implicit(Attr: TXLinkAttr): TQualifiedName; inline;
    class operator Implicit(Attr: TXMLAttr): TQualifiedName; inline;
    class operator Implicit(Attr: TXMLNSAttr): TQualifiedName; inline;
    property Prefix: TAtomicString read GetPrefix;
    property LocalName: TAtomicString read GetLocalName;
    property NamespaceURI: TAtomicString read GetNamespaceURI;
    property Impl: PQualifiedNameImpl read FImpl;
  end;

var
  { set when the program starts }
  kXHTMLNamespaceURI, kSVGNamespaceURI, kMathMLNamespaceURI, kXLinkNamespaceURI, kXMLNamespaceURI,
    kXMLNSNamespaceURI: TAtomicString;
  NullAtom, XMLAtom, XMLNSAtom, XLinkAtom, StarAtom: TAtomicString;
  { the names of the numbers }
  HTMLTags: array[THTMLTag] of TQualifiedName;
  SVGTags: array[TSVGTag] of TQualifiedName;
  MathMLTags: array[TMathMLTag] of TQualifiedName;
  HTMLAttrs: array[THTMLAttr] of TQualifiedName;
  SVGAttrs: array[TSVGAttr] of TQualifiedName;
  MathMLAttrs: array[TMathMLAttr] of TQualifiedName;
  XLinkAttrs: array[TXLinkAttr] of TQualifiedName;
  XMLAttrs: array[TXMLAttr] of TQualifiedName;
  XMLNSAttrs: array[TXMLNSAttr] of TQualifiedName;

{ kUnknownTag if HTML has no such element }
function LookupHTMLTag(const LocalName: TAtomicString): THTMLTag;
function NamespaceKindOf(const URI: TAtomicString): TNamespaceKind;

implementation

uses blink.hash_map, blink.vector;

type
  TKey = record
    Prefix, LocalName, NamespaceURI: Pointer;
  end;

var
  { all names there are, by the pointers to their parts }
  Names: THashMap<TKey, PQualifiedNameImpl>;
  HTMLTagsByName: THashMap<TAtomicString, THTMLTag>;

{ A number for each of the known namespaces, for quick comparing. }
function NamespaceKindOf(const URI: TAtomicString): TNamespaceKind;
begin
  if URI.IsEmpty then Result := kNoNamespace
  else if URI = kXHTMLNamespaceURI then Result := kHTMLNamespace
  else if URI = kSVGNamespaceURI then Result := kSVGNamespace
  else if URI = kMathMLNamespaceURI then Result := kMathMLNamespace
  else if URI = kXLinkNamespaceURI then Result := kXLinkNamespace
  else if URI = kXMLNamespaceURI then Result := kXMLNamespace
  else if URI = kXMLNSNamespaceURI then Result := kXMLNSNamespace
  else Result := kOtherNamespace;
end;

{ kUnknownTag if HTML has no such element. }
function LookupHTMLTag(const LocalName: TAtomicString): THTMLTag;
begin
  Result := HTMLTagsByName.At(LocalName);
end;

{ Each combination of the three parts is there once and stays to the end. So two names are the same if they are the same
  pointer. }
function FindImpl(const Prefix, LocalName, NamespaceURI: TAtomicString): PQualifiedNameImpl;
var Key: TKey; Found: THashMap<TKey, PQualifiedNameImpl>.PEntry; Plain: PQualifiedNameImpl;
begin
  Key.Prefix := Pointer(UnicodeString(Prefix));
  Key.LocalName := Pointer(UnicodeString(LocalName));
  Key.NamespaceURI := Pointer(UnicodeString(NamespaceURI));
  Found := Names.Find(Key);
  if Found <> nil then Exit(Found^.Value);
  New(Result);
  Result^ := Default(TQualifiedNameImpl);
  if not Prefix.IsEmpty then
  begin
    { its numbers are those without the prefix }
    Plain := FindImpl(NullAtom, LocalName, NamespaceURI);
    Result^ := Plain^;
    Result^.IsStatic := False;
  end;
  Result^.Prefix := Prefix;
  Result^.LocalName := LocalName;
  Result^.NamespaceURI := NamespaceURI;
  Result^.Kind := NamespaceKindOf(NamespaceURI);
  Names.Insert(Key, Result);
end;

{ --- TQualifiedName --- }

constructor TQualifiedName.Create(const Prefix, LocalName, NamespaceURI: TAtomicString);
begin
  FImpl := FindImpl(Prefix, LocalName, NamespaceURI);
end;

constructor TQualifiedName.Create(const LocalName: TAtomicString);
begin
  FImpl := FindImpl(NullAtom, LocalName, NullAtom);
end;

function TQualifiedName.GetPrefix: TAtomicString;
begin
  Result := FImpl^.Prefix;
end;

function TQualifiedName.GetLocalName: TAtomicString;
begin
  Result := FImpl^.LocalName;
end;

function TQualifiedName.GetNamespaceURI: TAtomicString;
begin
  Result := FImpl^.NamespaceURI;
end;

{ Without looking at the prefix. }
function TQualifiedName.Matches(const Other: TQualifiedName): Boolean;
begin
  Result := (FImpl = Other.FImpl) or
    ((FImpl^.LocalName = Other.FImpl^.LocalName) and (FImpl^.NamespaceURI = Other.FImpl^.NamespaceURI));
end;

function TQualifiedName.HasPrefix: Boolean;
begin
  Result := not FImpl^.Prefix.IsEmpty;
end;

{ In capitals, as tagName returns it. It is made when first asked for. }
function TQualifiedName.LocalNameLower: TAtomicString;
begin
  if FImpl^.LocalNameLower.IsEmpty then FImpl^.LocalNameLower := FImpl^.LocalName.ToAsciiLower;
  Result := FImpl^.LocalNameLower;
end;

function TQualifiedName.LocalNameUpper: TAtomicString;
begin
  if FImpl^.LocalNameUpper.IsEmpty then FImpl^.LocalNameUpper := FImpl^.LocalName.ToAsciiUpper;
  Result := FImpl^.LocalNameUpper;
end;

function TQualifiedName.IsNull: Boolean;
begin
  Result := FImpl = nil;
end;

function TQualifiedName.IsDefinedName: Boolean;
begin
  Result := (FImpl <> nil) and FImpl^.IsStatic;
end;

function TQualifiedName.ToString: UnicodeString;
begin
  Result := LocalName;
  if HasPrefix then Result := Prefix.Text + ':' + Result;
end;

class operator TQualifiedName.Equal(const A, B: TQualifiedName): Boolean;
begin
  Result := A.FImpl = B.FImpl;
end;

class operator TQualifiedName.NotEqual(const A, B: TQualifiedName): Boolean;
begin
  Result := A.FImpl <> B.FImpl;
end;

class operator TQualifiedName.Implicit(Tag: THTMLTag): TQualifiedName;
begin
  Result.FImpl := HTMLTags[Tag].FImpl;
end;

class operator TQualifiedName.Implicit(Tag: TSVGTag): TQualifiedName;
begin
  Result.FImpl := SVGTags[Tag].FImpl;
end;

class operator TQualifiedName.Implicit(Tag: TMathMLTag): TQualifiedName;
begin
  Result.FImpl := MathMLTags[Tag].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: THTMLAttr): TQualifiedName;
begin
  Result.FImpl := HTMLAttrs[Attr].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: TSVGAttr): TQualifiedName;
begin
  Result.FImpl := SVGAttrs[Attr].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: TMathMLAttr): TQualifiedName;
begin
  Result.FImpl := MathMLAttrs[Attr].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: TXLinkAttr): TQualifiedName;
begin
  Result.FImpl := XLinkAttrs[Attr].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: TXMLAttr): TQualifiedName;
begin
  Result.FImpl := XMLAttrs[Attr].FImpl;
end;

class operator TQualifiedName.Implicit(Attr: TXMLNSAttr): TQualifiedName;
begin
  Result.FImpl := XMLNSAttrs[Attr].FImpl;
end;

{ --- the names that are known --- }

{ One of the names that the program itself knows. }
function StaticName(Local: PWideChar; const URI: TAtomicString): TQualifiedName;
begin
  if Local^ = #0 then Result.FImpl := nil
  else
  begin
    Result := TQualifiedName.Create(NullAtom, TAtomicString.Create(UnicodeString(Local)), URI);
    Result.FImpl^.IsStatic := True;
  end;
end;

procedure MakeNames;
var
  Tag: THTMLTag; SVGTag: TSVGTag; MathMLTag: TMathMLTag;
  Attr: THTMLAttr; SVGAttr: TSVGAttr; MathMLAttr: TMathMLAttr; XLinkAttr: TXLinkAttr;
begin
  kXHTMLNamespaceURI := TAtomicString.Create('http://www.w3.org/1999/xhtml');
  kSVGNamespaceURI := TAtomicString.Create('http://www.w3.org/2000/svg');
  kMathMLNamespaceURI := TAtomicString.Create('http://www.w3.org/1998/Math/MathML');
  kXLinkNamespaceURI := TAtomicString.Create('http://www.w3.org/1999/xlink');
  kXMLNamespaceURI := TAtomicString.Create('http://www.w3.org/XML/1998/namespace');
  kXMLNSNamespaceURI := TAtomicString.Create('http://www.w3.org/2000/xmlns/');
  XMLAtom := TAtomicString.Create('xml');
  XMLNSAtom := TAtomicString.Create('xmlns');
  XLinkAtom := TAtomicString.Create('xlink');
  StarAtom := TAtomicString.Create('*');
  for Tag := Succ(kUnknownTag) to High(THTMLTag) do
  begin
    HTMLTags[Tag] := StaticName(kHTMLTagNames[Tag], kXHTMLNamespaceURI);
    HTMLTags[Tag].FImpl^.HTMLTag := Tag;
    HTMLTagsByName.Insert(HTMLTags[Tag].LocalName, Tag);
  end;
  for SVGTag := Succ(Low(TSVGTag)) to High(TSVGTag) do
  begin
    SVGTags[SVGTag] := StaticName(kSVGTagNames[SVGTag], kSVGNamespaceURI);
    SVGTags[SVGTag].FImpl^.SVGTag := SVGTag;
  end;
  for MathMLTag := Succ(Low(TMathMLTag)) to High(TMathMLTag) do
  begin
    MathMLTags[MathMLTag] := StaticName(kMathMLTagNames[MathMLTag], kMathMLNamespaceURI);
    MathMLTags[MathMLTag].FImpl^.MathMLTag := MathMLTag;
  end;
  for Attr := Succ(kUnknownAttr) to High(THTMLAttr) do
  begin
    HTMLAttrs[Attr] := StaticName(kHTMLAttrNames[Attr], NullAtom);
    HTMLAttrs[Attr].FImpl^.HTMLAttr := Attr;
  end;
  for SVGAttr := Succ(Low(TSVGAttr)) to High(TSVGAttr) do
  begin
    SVGAttrs[SVGAttr] := StaticName(kSVGAttrNames[SVGAttr], NullAtom);
    SVGAttrs[SVGAttr].FImpl^.SVGAttr := SVGAttr;
  end;
  for MathMLAttr := Succ(Low(TMathMLAttr)) to High(TMathMLAttr) do
  begin
    MathMLAttrs[MathMLAttr] := StaticName(kMathMLAttrNames[MathMLAttr], NullAtom);
    MathMLAttrs[MathMLAttr].FImpl^.MathMLAttr := MathMLAttr;
  end;
  for XLinkAttr := Succ(Low(TXLinkAttr)) to High(TXLinkAttr) do
  begin
    XLinkAttrs[XLinkAttr] := StaticName(kXLinkAttrNames[XLinkAttr], kXLinkNamespaceURI);
    XLinkAttrs[XLinkAttr].FImpl^.XLinkAttr := XLinkAttr;
  end;
  XMLAttrs[kXMLLangAttr] := StaticName('lang', kXMLNamespaceURI);
  XMLAttrs[kXMLLangAttr].FImpl^.XMLAttr := kXMLLangAttr;
  XMLAttrs[kXMLSpaceAttr] := StaticName('space', kXMLNamespaceURI);
  XMLAttrs[kXMLSpaceAttr].FImpl^.XMLAttr := kXMLSpaceAttr;
  XMLNSAttrs[kXMLNSXmlnsAttr] := StaticName('xmlns', kXMLNSNamespaceURI);
end;

procedure FreeNames;
var E: THashMap<TKey, PQualifiedNameImpl>.PEntry;
begin
  for E in Names do Dispose(E^.Value);
  Names.Clear;
end;

initialization
  MakeNames;
finalization
  FreeNames;
end.
