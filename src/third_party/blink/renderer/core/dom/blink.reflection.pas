{ blink.reflection - properties of elements that are their attributes. After bindings/scripts/bind_gen/interface.py and
  what core/dom/element.* has for it, of Blink, Chromium 150.0.7871.323. Copyright (C) 1999 Lars Knoll, 1999 Antti
  Koivisto, 2001 Peter Kelly, 2001 Dirk Mueller, 2003-2014 Apple Inc., 2020 The Chromium Authors and others. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt. }
unit blink.reflection;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  url.gurl, blink.qualified_name, blink.script_wrappable, blink.dom;

{ what addresses in the document begin at }
function BaseUrl(Document: TDocument): TGURL;
{ not valid if it cannot be one }
function CompleteUrl(Document: TDocument; const Text: UnicodeString): TGURL;
{ The same for the newer functions of scripts: other characters count as UTF-8 there, whatever the page is written in. }
function CompleteUrlUtf8(Document: TDocument; const Text: UnicodeString): TGURL;
function UrlText(const Url: TGURL): UnicodeString; inline;
{ of an attribute with an address, as a script sees it }
function UrlAttribute(Element: TElement; const Name: TQualifiedName): UnicodeString;
procedure SetBooleanAttribute(Element: TElement; const Name: TQualifiedName; Value: Boolean);
procedure SetText(Element: TElement; const Name: TQualifiedName; const Value: UnicodeString);
function IntAttribute(Element: TElement; const Name: TQualifiedName; Fallback: LongInt = 0): LongInt;
{ a whole number that is not negative, or Fallback }
function UnsignedAttribute(Element: TElement; const Name: TQualifiedName; Fallback: LongInt = 0): LongInt;
procedure SetInt(Element: TElement; const Name: TQualifiedName; Value: Int64);
{ those above $7FFFFFFF become Fallback }
procedure SetUnsigned(Element: TElement; const Name: TQualifiedName; Value: Int64; Fallback: LongInt = 0);
{ as JavaScript writes a number }
function NumberText(Value: Double): UnicodeString;
{ the element that an attribute names, or that a script gave it }
function ElementAttribute(Element: TElement; const Name: TQualifiedName): TElement;
procedure SetElementAttribute(Element: TElement; const Name: TQualifiedName; Other: TElement);
procedure RegisterReflection;

const
  { a part of an element that has the attributes of ElementInternals: the one to which those belong }
  kStandsFor = 'stands for';

var
  { that element, of an ElementInternals }
  AttributesOfInternals: function(Obj: TScriptWrappable): TElement;

implementation

uses
  base.strings.string_view, v8.objects, v8.isolate, v8.js_objects, v8.object_, v8.roots, v8.string_, blink.heap,
    blink.atomic_string,
  blink.string_functions, blink.text_encoding, blink.html_parser_idioms, blink.idl, blink.v8_binding;

type
  { which elements a script gave an attribute }
  TElementArray = class(TScriptWrappable)
  public
    Elements: TNodes;
    { the array that a script got }
    Value: TTagged;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ The garbage collector finds the elements and the array this way. }
procedure TElementArray.Trace(Visitor: TVisitor);
var
  E: TNode;
begin
  inherited Trace(Visitor);
  for E in Elements do
    Visitor.Trace(E);
  Visitor.TraceValue(Value);
end;

{ --- addresses --- }

{ The address of the document, or that of its first element base. }
function BaseUrl(Document: TDocument): TGURL;
var
  Base: TElement;
  Text: UnicodeString;
  Other: TGURL;
begin
  Result := GURL(Document.Url);
  { A page without an address of its own, such as about:blank, uses that of the page that made it. }
  if (Document.BaseUrl <> '') and (Result.IsAboutBlank or Result.IsAboutSrcdoc) then
    Result := GURL(Document.BaseUrl);
  Base := Document.FirstBase;
  if Base = nil then
    Exit;
  Text := StripLeadingAndTrailingHTMLSpaces(Base.GetAttribute(THTMLAttr.kHrefAttr));
  Other := Result.Resolve(SV(Text));
  { These two would be of no use as a beginning, and dangerous. }
  if Other.IsValid and not Other.SchemeIs('data') and not Other.SchemeIs('javascript') then
    Result := Other;
end;

{ Any address in the page, from whatever is written there. Behind the question mark characters are encoded as in the
  document. }
function CompleteUrl(Document: TDocument; const Text: UnicodeString): TGURL;
begin
  Result := ResolveIn(BaseUrl(Document), Text, UTF8Encode(Document.CharacterSet));
end;

function CompleteUrlUtf8(Document: TDocument; const Text: UnicodeString): TGURL;
begin
  Result := ResolveIn(BaseUrl(Document), Text, 'UTF-8');
end;

function UrlText(const Url: TGURL): UnicodeString;
begin
  Result := UTF8Decode(Url.PossiblyInvalidSpec);
end;

{ If it cannot be an address, a script sees what is written there. }
function UrlAttribute(Element: TElement; const Name: TQualifiedName): UnicodeString;
var
  Url: TGURL;
begin
  Result := StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(Name));
  Url := CompleteUrl(Element.GetDocument, Result);
  if Url.IsValid then
    Result := UrlText(Url);
end;

{ --- simple ones --- }

{ Such an attribute counts by being there. Its value is empty. }
procedure SetBooleanAttribute(Element: TElement; const Name: TQualifiedName; Value: Boolean);
begin
  if Value then
    Element.SetAttribute(Name, NullAtom)
  else
    Element.RemoveAttribute(Name);
end;

procedure SetText(Element: TElement; const Name: TQualifiedName; const Value: UnicodeString);
begin
  Element.SetAttribute(Name, TAtomicString.Create(Value));
end;

{ The number at the beginning of the text, as HTML reads it: "12px" is 12. }
function IntAttribute(Element: TElement; const Name: TQualifiedName; Fallback: LongInt): LongInt;
begin
  if not ParseHTMLInteger(Element.GetAttribute(Name), Result) then
    Result := Fallback;
end;

function UnsignedAttribute(Element: TElement; const Name: TQualifiedName; Fallback: LongInt): LongInt;
begin
  if not ParseHTMLInteger(Element.GetAttribute(Name), Result) or (Result < 0) then
    Result := Fallback;
end;

procedure SetInt(Element: TElement; const Name: TQualifiedName; Value: Int64);
var
  S: ShortString;
begin
  System.Str(Value, S);
  SetText(Element, Name, UnicodeString(AnsiString(S)));
end;

procedure SetUnsigned(Element: TElement; const Name: TQualifiedName; Value: Int64; Fallback: LongInt);
begin
  if (Value > MaxInt) or (Value < 0) then
    Value := Fallback;
  SetInt(Element, Name, Value);
end;

{ JavaScript has its own rules for how many digits are written, so it is asked. }
function NumberText(Value: Double): UnicodeString;
begin
  Result := ToUnicodeString(ToString(NewNumber(Value)));
end;

{ --- elements --- }

{ The element whose attributes these are. ElementInternals has attributes for an element, too. }
function OwnerOf(Obj: TScriptWrappable): TElement;
begin
  if Obj is TElement then
    Exit(TElement(Obj));
  Result := AttributesOfInternals(Obj);
end;

{ The element itself, or the one for which it only keeps attributes. }
function Place(Element: TNode): TNode;
begin
  Result := TNode(Element.Parts[kStandsFor]);
  if Result = nil then
    Result := Element;
end;

{ An attribute may name elements in the same tree, or in one around that. Those in a shadow tree of another element are
  not given away. }
function IsInScope(Element, Other: TNode): Boolean;
var
  Root: TNode;
begin
  Root := Place(Element).TreeRoot;
  { Out of one shadow tree after the other. }
  while Root <> Other.TreeRoot do
  begin
    if not (Root is TShadowRoot) then
      Exit(False);
    Root := TShadowRoot(Root).Host.TreeRoot;
  end;
  Result := True;
end;

{ Where the element keeps what a script gave it for this attribute. }
function PartName(const Name: TQualifiedName): UnicodeString; inline;
begin
  Result := 'elements ' + Name.LocalName.Text;
end;

{ The first element with this id in the same tree. The tree need not be in a page. }
function FindId(Element: TElement; const Id: UnicodeString): TElement;
var
  Root: TNode;
begin
  Root := Place(Element).TreeRoot;
  if (Id = '') or not (Root is TContainerNode) then
    Exit(nil);
  if (Root is TElement) and (TElement(Root).GetIdAttribute.Text = Id) then
    Exit(TElement(Root));
  Result := TContainerNode(Root).GetElementById(TAtomicString.Create(Id));
end;

{ What a script gave counts more than the text of the attribute, but only as long as the element may be seen from here.
  }
function ElementAttribute(Element: TElement; const Name: TQualifiedName): TElement;
var
  Given: TElementArray;
begin
  Given := TElementArray(Element.Parts[PartName(Name)]);
  if Given <> nil then
  begin
    Result := TElement(Given.Elements[0]);
    if not IsInScope(Element, Result) then
      Result := nil;
  end
  else
    Result := FindId(Element, Element.GetAttribute(Name));
end;

{ Such an element has no name, so the attribute becomes empty. Setting it has forgotten what was there before, which is
  why that is done first. }
procedure SetElementAttribute(Element: TElement; const Name: TQualifiedName; Other: TElement);
var
  Given: TElementArray;
begin
  if Other = nil then
  begin
    Element.RemoveAttribute(Name);
    Exit;
  end;
  Element.SetAttribute(Name, NullAtom);
  Given := TElementArray.Create;
  SetLength(Given.Elements, 1);
  Given.Elements[0] := Other;
  Element.Parts[PartName(Name)] := Given;
end;

{ aria-labeledby is as good as aria-labelledby }
function SpelledName(Element: TElement; const Name: TQualifiedName): TQualifiedName;
begin
  Result := Name;
  if (Name.LocalName.Text = 'aria-labelledby') and not Element.HasAttribute(Name) then
    Result := TQualifiedName.Create(TAtomicString.Create('aria-labeledby'));
end;

{ Gives a script the list of elements that an attribute names. The same array as before is given if nothing has changed.
  }
procedure GetElements(C: TCall; Element: TElement; const Name: TQualifiedName);
var
  Given, Cached: TElementArray;
  Found: TNodes;
  E: TNode;
  Text, Id: UnicodeString;
  Objects: array of TScriptWrappable;
  I: LongInt;
  IsSame: Boolean;
  List: TTagged;

  { A script may not change it, as that would do nothing. }
  procedure Freeze;
  begin
    SetIntegrityLevel(List, TIntegrityLevel.kFrozen, TShouldThrow.kDontThrow);
  end;

begin
  Found := nil;
  Given := TElementArray(Element.Parts[PartName(Name)]);
  { What a script gave, without those that cannot be seen from here now. }
  if Given <> nil then
  begin
    for E in Given.Elements do
      if IsInScope(Element, E) then
        Insert(E, Found, Length(Found));
  end
  else
  begin
    { No attribute, no list. }
    if not Element.HasAttribute(SpelledName(Element, Name)) then
    begin
      Element.Parts['cached ' + Name.LocalName.Text] := nil;
      C.ReturnNull;
      Exit;
    end;
    { A list of ids with spaces between them. Those that name nothing are left out. }
    Text := SimplifyWhiteSpace(Element.GetAttribute(SpelledName(Element, Name))) + ' ';
    while Pos(' ', Text) > 0 do
    begin
      Id := Copy(Text, 1, Pos(' ', Text) - 1);
      Delete(Text, 1, Length(Id) + 1);
      E := FindId(Element, Id);
      if E <> nil then
        Insert(E, Found, Length(Found));
    end;
  end;
  { Is it the same as last time? }
  Cached := TElementArray(Element.Parts['cached ' + Name.LocalName.Text]);
  IsSame := (Cached <> nil) and (Length(Cached.Elements) = Length(Found));
  if IsSame then
    for I := 0 to High(Found) do
      if Found[I] <> Cached.Elements[I] then
        IsSame := False;
  if not IsSame then
  begin
    Cached := TElementArray.Create;
    Cached.Elements := Found;
    SetLength(Objects, Length(Found));
    for I := 0 to High(Found) do
      Objects[I] := Found[I];
    List := ArrayOfObjects(C.Realm, Objects);
    RunInRealm(C.Realm, Freeze);
    Cached.Value := List;
    Element.Parts['cached ' + Name.LocalName.Text] := Cached;
  end;
  C.ReturnValue(Cached.Value);
end;

{ A script gives a list of elements. Each counts once. }
procedure SetElements(C: TCall; Element: TElement; const Name: TQualifiedName);
var
  Given: TElementArray;
  I, J: LongInt;
  IsNew: Boolean;
  E: TNode;
begin
  if C.IsNull(0) then
  begin
    Element.RemoveAttribute(Name);
    Exit;
  end;
  Element.SetAttribute(Name, NullAtom);
  Given := TElementArray.Create;
  for I := 0 to High(C.Args[0].Items) do
  begin
    E := TNode(C.Args[0].Items[I].Obj);
    IsNew := True;
    for J := 0 to High(Given.Elements) do
      if Given.Elements[J] = E then
        IsNew := False;
    if IsNew then
      Insert(E, Given.Elements, Length(Given.Elements));
  end;
  Element.Parts[PartName(Name)] := Given;
end;

{ --- by the tables --- }

{ The name of the attribute, as the tables have it. }
function NameOf(const R: TIdlReflection): TQualifiedName;
begin
  Result := TQualifiedName.Create(TAtomicString.Create(UnicodeString(AnsiString(R.Attribute))));
end;

{ The answer for all properties for which the tables say that they are an attribute. The type of the property says how
  the text is to be read. }
procedure GetReflected(C: TCall; const R: TIdlReflection; const T: TIdlType);
var
  Element: TElement;
  Name: TQualifiedName;
  Text: UnicodeString;
  I: LongInt;
  IsMissing: Boolean;

  { A word from the tables. nil is null if the type allows it, and else an empty text. }
  procedure ReturnWord(P: PAnsiChar);
  begin
    if P = nil then
      C.ReturnTextOrNull('', T.Flags and kIdlNullable <> 0)
    else
      C.ReturnText(UnicodeString(AnsiString(P)));
  end;

begin
  Element := OwnerOf(C.This);
  Name := NameOf(R);
  case TIdlKind(T.Kind) of
    TIdlKind.kBoolean:
      C.ReturnFlag(Element.HasAttribute(Name));
    TIdlKind.kLong:
      C.ReturnInt(IntAttribute(Element, Name));
    TIdlKind.kUnsignedLong:
      C.ReturnInt(UnsignedAttribute(Element, Name));
    TIdlKind.kDouble, TIdlKind.kFloat:
      C.ReturnNumber(ParseHTMLFloatingPointNumber(Element.GetAttribute(Name), 0));
    TIdlKind.kInterface:
      C.Return(ElementAttribute(Element, Name));
    TIdlKind.kFrozenArray, TIdlKind.kSequence:
      GetElements(C, Element, Name);
  else
    { All others are texts. First those that are addresses. }
    if R.Flags and kIdlReflectUrl <> 0 then
    begin
      C.ReturnText(UrlAttribute(Element, Name));
      Exit;
    end;
    IsMissing := not Element.HasAttribute(Name);
    Text := Element.GetAttribute(Name);
    { Most are given as they are. }
    if (R.Count = 0) and (R.Flags and (kIdlReflectMissing or kIdlReflectInvalid or kIdlReflectEmpty) = 0) then
    begin
      C.ReturnTextOrNull(Text, IsMissing and (T.Flags and kIdlNullable <> 0));
      Exit;
    end;
    { The rest allow only a few words. The tables say what counts if the attribute is missing, empty, or something else.
      }
    Text := ToAsciiLowerString(Text);
    if IsMissing and (R.Flags and kIdlReflectMissing <> 0) then
      ReturnWord(R.Missing)
    else if IsMissing and (T.Flags and kIdlNullable <> 0) then
      C.ReturnNull
    else if (Text = '') and (R.Flags and kIdlReflectEmpty <> 0) then
      ReturnWord(R.Empty)
    else
    begin
      { Is it one of the words that are allowed? }
      for I := R.First to R.First + R.Count - 1 do
        if UnicodeString(AnsiString(kIdlWords[I])) = Text then
        begin
          C.ReturnText(Text);
          Exit;
        end;
      if R.Flags and kIdlReflectInvalid <> 0 then
        ReturnWord(R.Invalid)
      else
        ReturnWord(nil);
    end;
  end;
end;

{ The other way round. A text is taken as it is, even if it is none of the words that are allowed. }
procedure SetReflected(C: TCall; const R: TIdlReflection; const T: TIdlType);
var
  Element: TElement;
  Name: TQualifiedName;
begin
  Element := OwnerOf(C.This);
  Name := NameOf(R);
  case TIdlKind(T.Kind) of
    TIdlKind.kBoolean:
      SetBooleanAttribute(Element, Name, C.Flag(0));
    TIdlKind.kLong:
      SetInt(Element, Name, C.Int(0));
    TIdlKind.kUnsignedLong:
      SetUnsigned(Element, Name, C.Int(0));
    TIdlKind.kDouble, TIdlKind.kFloat:
      SetText(Element, Name, NumberText(C.Number(0)));
    TIdlKind.kInterface:
      SetElementAttribute(Element, Name, TElement(C.Obj(0)));
    TIdlKind.kFrozenArray, TIdlKind.kSequence:
      SetElements(C, Element, Name);
  else
    if (T.Flags and kIdlNullable <> 0) and C.IsNull(0) then
      Element.RemoveAttribute(Name)
    else
      SetText(Element, Name, C.Text(0));
  end;
end;

{ The bindings call these for each property that has no function of its own. }
procedure RegisterReflection;
begin
  ReflectGet := GetReflected;
  ReflectSet := SetReflected;
end;

end.
