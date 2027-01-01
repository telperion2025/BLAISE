{ blink.selector_filter - says quickly that a rule cannot match an element,
  because nothing around the element has a name
  that the rule wants there. After Chromium 150's third_party/blink/renderer/core/css/selector_filter.*. Copyright (C)
  1999 Lars Knoll, 2004-2011 Apple Inc., 2010, 2011 Google Inc. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2
  or later, see licences/lgpl-2.txt.

  How it works: the names of all elements around the one that is looked at are in a Bloom filter,
    which is a set that may
  say yes where no is right, but never the other way round. Of a selector such as ".menu li a" the names left of the
  last space are known when the style sheet is read. If one of them is not in the filter, there is no need to look at
  the document at all.

  What is different here:
  - The hashes are those of the characters, as the address of an interned string is not good for ever.
  - Whoever asks says which element the filter is to be for. It keeps what it can of the last one.
  - The arguments of :scope are not looked at. }
unit blink.selector_filter;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  blink.dom, blink.css_selector;

const
  { More names than these make it no better. }
  kMaximumIdentifierCount = 4;

type
  { What a selector wants around an element. }
  TIdentifierHashes = record
    Count: LongInt;
    Items: array[0..kMaximumIdentifierCount - 1] of Word;
  end;

  TSelectorFilter = class
  private
    { the elements in the filter, from the outermost inwards, and how long FSetBits was before each }
    FParents: array of TElement;
    FMarks: array of LongInt;
    FCount: LongInt;
    { which bits are set, in the order in which that was done }
    FSetBits: array of Word;
    FBitCount: LongInt;
    FFilter: array[0..127] of QWord;
    procedure Push(Element: TElement);
    procedure Pop;
    procedure Add(Hash: LongWord);
  public
    { From now on it is about what is in Parent, which may be nil. The document must not change meanwhile. }
    procedure SetParent(Parent: TElement);
    { True: no element in Parent can match. False: nobody knows. }
    function FastRejects(const Hashes: TIdentifierHashes): Boolean;
  end;

{ The names that the whole of a selector wants around the element that it is about. }
function CollectIdentifierHashes(Selector: PCSSSelector): TIdentifierHashes;
{ The element that this one is in, as a filter wants it. nil if there is none }
function ParentForFilter(Element: TElement): TElement;

implementation

uses
  blink.atomic_string, blink.qualified_name;

const
  kFilterMask = 8191;
  { So that a class and an id with the same name are different. }
  kTagNameSalt = 13;
  kIdSalt = 17;
  kClassSalt = 19;
  kAttributeSalt = 23;

{ Capitals count like small letters. So it does not matter whether a page takes them for the same. }
function HashOf(const Name: TAtomicString; Salt: LongWord): LongWord;
var
  P: PWideChar;
  C, I: LongWord;
begin
  Result := LongWord(2166136261) * Salt;
  P := PWideChar(Name.Text);
  for I := 1 to Name.Length do
  begin
    C := Ord(P^);
    if (C >= Ord('A')) and (C <= Ord('Z')) then
      Inc(C, 32);
    Result := (Result xor C) * 16777619;
    Inc(P);
  end;
  Result := (Result xor (Result shr 13)) and kFilterMask;
end;

{ The names of classes and the id are looked at by themselves. That there is a style says nothing. }
function IsExcludedAttribute(const Name: TQualifiedName): Boolean;
begin
  Result := (Name = kClassAttr) or (Name = kIdAttr) or (Name = kStyleAttr);
end;

{ --- of selectors --- }

procedure CollectCompound(Selector: PCSSSelector; Relation: TRelationType; var Hashes: TIdentifierHashes); forward;

{ The names in one simple selector. }
procedure CollectSimple(Selector: PCSSSelector; var Hashes: TIdentifierHashes);

  procedure Add(const Name: TAtomicString; Salt: LongWord);
  begin
    if Name.IsEmpty or (Hashes.Count = kMaximumIdentifierCount) then
      Exit;
    Hashes.Items[Hashes.Count] := HashOf(Name, Salt);
    Inc(Hashes.Count);
  end;

var
  List: PCSSSelector;
begin
  case Selector.Match of
    kId: Add(Selector.Value, kIdSalt);
    kClass: Add(Selector.Value, kClassSalt);
    kTag: Add(Selector.TagQName.LocalName, kTagNameSalt);
    kAttributeExact, kAttributeSet, kAttributeHyphen, kAttributeList, kAttributeContain, kAttributeBegin,
      kAttributeEnd:
      if not IsExcludedAttribute(Selector.Attribute) then
        Add(Selector.Attribute.LocalName, kAttributeSalt);
    kPseudoClass:
      if Selector.PseudoType in [kPseudoIs, kPseudoWhere, kPseudoParent] then
      begin
        List := Selector.SelectorListOrParent;
        { Of several it could be any, so none of their names has to be there. }
        if (List <> nil) and (TCSSSelectorList.Next(List) = nil) then
          CollectCompound(List, kDescendant, Hashes);
      end;
  end;
end;

{ Goes to the left through the rest of a complex selector. Relation is how its first part is related to what is right of
  it. Brothers of an element are not around it, so what is said about them is left out. }
procedure CollectCompound(Selector: PCSSSelector; Relation: TRelationType; var Hashes: TIdentifierHashes);
var
  IsSkipping: Boolean;
begin
  IsSkipping := True;
  while (Selector <> nil) and (Hashes.Count < kMaximumIdentifierCount) do
  begin
    case Relation of
      kSubSelector: ;
      kShadowSlot, kDescendant, kChild, kUAShadow, kShadowPart: IsSkipping := False;
    else
      IsSkipping := True;
    end;
    if not IsSkipping then
      CollectSimple(Selector, Hashes);
    Relation := Selector.Relation;
    Selector := Selector.NextSimpleSelector;
  end;
end;

function CollectIdentifierHashes(Selector: PCSSSelector): TIdentifierHashes;
begin
  Result := Default(TIdentifierHashes);
  CollectCompound(Selector.NextSimpleSelector, Selector.Relation, Result);
end;

{ An element that is shown in a slot is also in what is around that. All that a selector can ask for is on this way: the
  parents, the slots and the hosts of shadow trees. One whose host has no slot for it has only its parents. }
function ParentForFilter(Element: TElement): TElement;
begin
  Result := FlatParentElement(Element);
  if Result = nil then
    Result := Element.ParentElement;
end;

{ --- TSelectorFilter --- }

procedure TSelectorFilter.Add(Hash: LongWord);
begin
  if FFilter[Hash shr 6] and (QWord(1) shl (Hash and 63)) <> 0 then
    Exit;
  FFilter[Hash shr 6] := FFilter[Hash shr 6] or (QWord(1) shl (Hash and 63));
  if FBitCount = Length(FSetBits) then
    SetLength(FSetBits, 2 * FBitCount + 64);
  FSetBits[FBitCount] := Hash;
  Inc(FBitCount);
end;

{ The names of one more element, which is in the last one. }
procedure TSelectorFilter.Push(Element: TElement);
var
  I: SizeInt;
begin
  if FCount = Length(FParents) then
  begin
    SetLength(FParents, 2 * FCount + 32);
    SetLength(FMarks, 2 * FCount + 32);
  end;
  FParents[FCount] := Element;
  FMarks[FCount] := FBitCount;
  Inc(FCount);
  Add(HashOf(Element.TagQName.LocalName, kTagNameSalt));
  if not Element.IdForStyleResolution.IsEmpty then
    Add(HashOf(Element.IdForStyleResolution, kIdSalt));
  for I := 0 to Element.ClassList^.Size - 1 do
    Add(HashOf(Element.ClassList^.Peek(I)^, kClassSalt));
  for I := 0 to Element.AttributeList^.Size - 1 do
    if not IsExcludedAttribute(Element.AttributeList^.Peek(I)^.Name) then
      Add(HashOf(Element.AttributeList^.Peek(I)^.Name.LocalName, kAttributeSalt));
end;

{ Takes away what the last one has added. }
procedure TSelectorFilter.Pop;
var
  Hash: LongWord;
begin
  Dec(FCount);
  while FBitCount > FMarks[FCount] do
  begin
    Dec(FBitCount);
    Hash := FSetBits[FBitCount];
    FFilter[Hash shr 6] := FFilter[Hash shr 6] and not (QWord(1) shl (Hash and 63));
  end;
end;

procedure TSelectorFilter.SetParent(Parent: TElement);

  { Pops until the last one is Element or around it, and pushes what is missing. }
  procedure Reach(Element: TElement);
  var
    I: LongInt;
    Outer: TElement;
  begin
    { mostly it is there already, or next to it }
    for I := FCount - 1 downto 0 do
      if FParents[I] = Element then
      begin
        while FCount > I + 1 do
          Pop;
        Exit;
      end;
    Outer := ParentForFilter(Element);
    if Outer <> nil then
      Reach(Outer)
    else
      while FCount > 0 do
        Pop;
    Push(Element);
  end;

begin
  if (FCount > 0) and (FParents[FCount - 1] = Parent) then
    Exit;
  if Parent <> nil then
    Reach(Parent)
  else
    while FCount > 0 do
      Pop;
end;

function TSelectorFilter.FastRejects(const Hashes: TIdentifierHashes): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Hashes.Count - 1 do
    if FFilter[Hashes.Items[I] shr 6] and (QWord(1) shl (Hashes.Items[I] and 63)) = 0 then
      Exit(True);
  Result := False;
end;

end.
