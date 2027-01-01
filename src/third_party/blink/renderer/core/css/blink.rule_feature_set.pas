{ blink.rule_feature_set - which names the selectors of a page ask for, and how far a change of one of them can reach.
  With this, after a script has changed a class, only a few elements need a new style and not the whole page. After
  Chromium 150's third_party/blink/renderer/core/css/rule_feature_set.* and core/css/invalidation/.
  Copyright (C) 1999 Lars Knoll, 2003-2011 Apple Inc., 2012-2014 Google Inc., the Chromium Authors and others.
  Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  Take the rule ".open > .menu + p". If the class "open" comes to an element or leaves it, the rule may now fit for
  something in that element, but never for anything outside. If "menu" does, it may fit for one of the siblings. And if
  it were ".page:has(.open)", anything around the element may have to change. These are the three steps of TReach.

  What is different here:
  - Chromium remembers for each name which classes and tags the elements have that it could matter for, and gives only
    those a new style. Here all in the element are looked at again, as a style is inherited anyway. }
unit blink.rule_feature_set;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.atomic_string, blink.hash_map, blink.css_selector, blink.dom;

type
  TReach = (kNothing,
    { the element and all in it, also in the shadow trees there }
    kElement,
    { its siblings too }
    kSiblings,
    kPage);

  { a kind of pseudo-class. Those of one kind change together }
  TStateKind = (kHoverState, kActiveState,
    { :focus, :focus-visible and :focus-within }
    kFocusState, kEmptyState,
    { :valid and all others that also say something of a form when one of its controls changes }
    kValidityState,
    { everything else that a control can be: :checked, :disabled, :placeholder-shown }
    kOtherState);

  { what selectors ask for: classes, ids and the names of attributes, and the states of elements }
  TAskedNames = record
    Classes, Ids, Attributes: THashMap<TAtomicString, TReach>;
    States: array[TStateKind] of TReach;
  end;

  TRuleFeatureSet = class(TGarbageCollected)
  private
    { False: outside of :has(). True: in its brackets, where the reach is always the page }
    FNames: array[Boolean] of TAskedNames;
    { the names of tags within :has() }
    FTagsInHas: THashMap<TAtomicString, TReach>;
    { There is a :has() that any change to the tree may matter for, such as :has(:first-child). True: one that begins with
      + or ~ and so asks for what follows, such as :has(+ p). }
    FHasAsksForAny: array[Boolean] of Boolean;
    { whose style depends on an element with :has(): only what is in it, or what follows it too }
    FReachOfHas: TReach;
    { does the :has() that is being read begin with + or ~? }
    FAsksForFollowing: Boolean;
    { the lowest reach of all names, since @scope may ask for them }
    FLeast: TReach;
    procedure AddCompounds(Selector: PCSSSelector; OfFirst: TReach; IsInHas: Boolean);
    procedure AddList(List: PCSSSelector; OfFirst: TReach; IsInHas: Boolean);
    procedure AddHas(List: PCSSSelector);
    function LeastOf(InHas: Boolean): TReach;
  public
    procedure AddSelector(Selector: PCSSSelector; HasScope: Boolean);
    { InHas: what is asked for in the brackets of :has(). The answer is then kNothing or kPage, and what it means is that
      the elements that were asked for :has() need new styles. }
    function ReachOfClass(const Name: TAtomicString; InHas: Boolean): TReach;
    function ReachOfId(const Name: TAtomicString; InHas: Boolean): TReach;
    function ReachOfAttribute(const Name: TAtomicString; InHas: Boolean): TReach;
    { of a class or list of classes that has become another one }
    function ReachOfClasses(const Old, New: TAtomicString; InHas: Boolean): TReach;
    function ReachOfState(Kind: TStateKind; InHas: Boolean): TReach;
    { does a :has() ask for something that this element has? Then a style may change when it comes or goes }
    function MattersForHas(Element: TElement): Boolean;
    { does the same go for any element? }
    function AsksForAny(OfFollowing: Boolean): Boolean;
    function ReachOfHas: TReach;
  end;

implementation

uses blink.string_functions, blink.qualified_name, blink.attribute;

{ The names are kept in small letters, as in pages without a doctype capitals do not matter. That a name is taken for
  another one is no harm: something is only looked at that need not be. }
function Small(const Name: TAtomicString): TAtomicString;
begin
  Result := TAtomicString.Create(ToAsciiLowerString(Name.Text));
end;

procedure Raise_(var Map: THashMap<TAtomicString, TReach>; const Name: TAtomicString; Reach: TReach);
var
  Key: TAtomicString;
begin
  Key := Small(Name);
  if not Map.Contains(Key) or (Map.At(Key) < Reach) then Map.Set_(Key, Reach);
end;

function KindOf(PseudoType: TPseudoType): TStateKind;
begin
  case PseudoType of
    kPseudoHover: Result := TStateKind.kHoverState;
    kPseudoActive: Result := TStateKind.kActiveState;
    kPseudoFocus, kPseudoFocusVisible, kPseudoFocusWithin: Result := TStateKind.kFocusState;
    kPseudoEmpty: Result := TStateKind.kEmptyState;
    kPseudoValid, kPseudoInvalid, kPseudoUserValid, kPseudoUserInvalid, kPseudoDefault:
      Result := TStateKind.kValidityState;
  else
    Result := TStateKind.kOtherState;
  end;
end;

{ does any selector in the list have more than one compound? }
function HasCombinator(List: PCSSSelector): Boolean;
var
  Part: PCSSSelector;
begin
  Result := True;
  while List <> nil do
  begin
    Part := List;
    while Part <> nil do
    begin
      if Part.Relation <> kSubSelector then Exit;
      Part := Part.NextSimpleSelector;
    end;
    List := TCSSSelectorList.Next(List);
  end;
  Result := False;
end;

{ Each of the complex selectors in the brackets of :is() and its like. }
procedure TRuleFeatureSet.AddList(List: PCSSSelector; OfFirst: TReach; IsInHas: Boolean);
begin
  while List <> nil do
  begin
    AddCompounds(List, OfFirst, IsInHas);
    List := TCSSSelectorList.Next(List);
  end;
end;

{ Each of those in the brackets of :has(). The relation that it begins with is found at its left end. }
procedure TRuleFeatureSet.AddHas(List: PCSSSelector);
var
  Part: PCSSSelector;
begin
  while List <> nil do
  begin
    Part := List;
    while (Part.NextSimpleSelector <> nil) and (Part.Relation < kRelativeDescendant) do Part := Part.NextSimpleSelector;
    FAsksForFollowing := Part.Relation in [kRelativeDirectAdjacent, kRelativeIndirectAdjacent];
    AddCompounds(List, TReach.kPage, True);
    FAsksForFollowing := False;
    List := TCSSSelectorList.Next(List);
  end;
end;

{ Goes through a selector from the right to the left, as it is stored. What stands between a compound and the one on its
  right says how far a change of the compound reaches. OfFirst: how far the one at the right end does, which is more
  than the element itself if all this is within the brackets of another one. }
procedure TRuleFeatureSet.AddCompounds(Selector: PCSSSelector; OfFirst: TReach; IsInHas: Boolean);
var
  Reach: TReach;
  Kind: TStateKind;
  { has the compound a name by which one can tell whether an element may fit? }
  IsNamed: Boolean;
begin
  Reach := OfFirst;
  IsNamed := False;
  while Selector <> nil do
  begin
    case Selector.Match of
      TMatchType.kTag:
      begin
        if IsInHas then Raise_(FTagsInHas, Selector.TagQName.LocalName, TReach.kPage);
        IsNamed := True;
      end;
      TMatchType.kId:
      begin
        Raise_(FNames[IsInHas].Ids, Selector.Value, Reach);
        IsNamed := True;
      end;
      TMatchType.kClass:
      begin
        Raise_(FNames[IsInHas].Classes, Selector.Value, Reach);
        IsNamed := True;
      end;
      TMatchType.kAttributeExact..TMatchType.kAttributeEnd:
      begin
        Raise_(FNames[IsInHas].Attributes, Selector.Attribute.LocalName, Reach);
        IsNamed := True;
      end;
      TMatchType.kPseudoClass, TMatchType.kPseudoElement:
        case Selector.PseudoType of
          kPseudoHas:
          begin
            if not IsInHas and (FReachOfHas < Reach) then FReachOfHas := Reach;
            if Selector.SelectorList <> nil then AddHas(Selector.SelectorList.First);
          end;
          kPseudoNthChild, kPseudoNthLastChild:
          begin
            if IsInHas then FHasAsksForAny[FAsksForFollowing] := True;
            if Selector.SelectorList <> nil then
              if Reach < TReach.kSiblings then AddList(Selector.SelectorList.First, TReach.kSiblings, IsInHas)
              else AddList(Selector.SelectorList.First, Reach, IsInHas);
          end;
          { the place among the siblings: others come and go
            without having a name that is asked for }
          kPseudoFirstChild, kPseudoLastChild, kPseudoOnlyChild, kPseudoFirstOfType, kPseudoLastOfType,
          kPseudoOnlyOfType, kPseudoNthOfType, kPseudoNthLastOfType:
            if IsInHas then FHasAsksForAny[FAsksForFollowing] := True;
          { it stands at the left end within :has() for the element that has it }
          kPseudoRelativeAnchor: IsNamed := True;
        else
          if Selector.SelectorListOrParent <> nil then
          begin
            AddList(Selector.SelectorListOrParent, Reach, IsInHas);
            { In :has(:is(.a .b)) the .a may also stand around the element that is asked, or be it. }
            if IsInHas and (FLeast < TReach.kSiblings) and HasCombinator(Selector.SelectorListOrParent) then
              FLeast := TReach.kSiblings;
          end;
          Kind := KindOf(Selector.PseudoType);
          if IsInHas and (Kind = TStateKind.kEmptyState) then FHasAsksForAny[FAsksForFollowing] := True;
          if FNames[IsInHas].States[Kind] < Reach then FNames[IsInHas].States[Kind] := Reach;
        end;
    end;
    if (Selector.Relation <> kSubSelector) or (Selector.NextSimpleSelector = nil) then
    begin
      { :has(* > img) and :has(+ p): nobody can say by names alone what matters }
      if IsInHas and (not IsNamed or (Selector.Relation in [kDirectAdjacent, kIndirectAdjacent,
        kRelativeDirectAdjacent, kRelativeIndirectAdjacent])) then FHasAsksForAny[FAsksForFollowing] := True;
      IsNamed := False;
      if IsInHas then Reach := TReach.kPage
      else if Selector.Relation in [kDirectAdjacent, kIndirectAdjacent] then Reach := TReach.kSiblings
      else Reach := TReach.kElement;
    end;
    Selector := Selector.NextSimpleSelector;
  end;
end;

procedure TRuleFeatureSet.AddSelector(Selector: PCSSSelector; HasScope: Boolean);
begin
  { What is in the brackets of @scope is not read here. It can be any selector, so any name may matter anywhere. }
  if HasScope then FLeast := TReach.kPage;
  AddCompounds(Selector, TReach.kElement, False);
end;

function Look(const Map: THashMap<TAtomicString, TReach>; const Name: TAtomicString; Least: TReach): TReach;
var
  Key: TAtomicString;
begin
  Result := Least;
  Key := Small(Name);
  if Map.Contains(Key) and (Map.At(Key) > Result) then Result := Map.At(Key);
end;

{ @scope counts as asking from outside }
function TRuleFeatureSet.LeastOf(InHas: Boolean): TReach;
begin
  if InHas then Result := TReach.kNothing else Result := FLeast;
end;

function TRuleFeatureSet.ReachOfClass(const Name: TAtomicString; InHas: Boolean): TReach;
begin
  Result := Look(FNames[InHas].Classes, Name, LeastOf(InHas));
end;

function TRuleFeatureSet.ReachOfId(const Name: TAtomicString; InHas: Boolean): TReach;
begin
  Result := Look(FNames[InHas].Ids, Name, LeastOf(InHas));
end;

function TRuleFeatureSet.ReachOfAttribute(const Name: TAtomicString; InHas: Boolean): TReach;
begin
  Result := Look(FNames[InHas].Attributes, Name, LeastOf(InHas));
end;

{ the words of a text, with exactly one space around each }
function WordsOf(const Text: TAtomicString): UnicodeString;
begin
  Result := ' ' + SimplifyWhiteSpace(Text.Text) + ' ';
end;

function TRuleFeatureSet.ReachOfClasses(const Old, New: TAtomicString; InHas: Boolean): TReach;
var
  Before, After: UnicodeString;

  { of those in Words that are not in Others }
  procedure LookAt(const Words, Others: UnicodeString);
  var
    Start, Stop: SizeInt;
    Name: UnicodeString;
    Reach: TReach;
  begin
    Start := 2;
    while Start <= Length(Words) do
    begin
      Stop := Start;
      while Words[Stop] <> ' ' do Inc(Stop);
      Name := Copy(Words, Start, Stop - Start);
      if (Name <> '') and (Pos(' ' + Name + ' ', Others) = 0) then
      begin
        Reach := ReachOfClass(TAtomicString.Create(Name), InHas);
        if Reach > Result then Result := Reach;
      end;
      Start := Stop + 1;
    end;
  end;

begin
  { there may be a rule with [class*="..."] }
  Result := ReachOfAttribute(TAtomicString.Create('class'), InHas);
  { If no selector names a class there is no need to take the words apart. This is so for :has() in most pages. }
  if FNames[InHas].Classes.IsEmpty then Exit;
  Before := WordsOf(Old);
  After := WordsOf(New);
  LookAt(Before, After);
  LookAt(After, Before);
end;

function TRuleFeatureSet.ReachOfState(Kind: TStateKind; InHas: Boolean): TReach;
begin
  Result := FNames[InHas].States[Kind];
  if LeastOf(InHas) > Result then Result := LeastOf(InHas);
end;

function TRuleFeatureSet.AsksForAny(OfFollowing: Boolean): Boolean;
begin
  Result := FHasAsksForAny[OfFollowing];
end;

function TRuleFeatureSet.ReachOfHas: TReach;
begin
  Result := FReachOfHas;
  if FLeast > Result then Result := FLeast;
end;

function TRuleFeatureSet.MattersForHas(Element: TElement): Boolean;
var
  I: SizeInt;
  Name: TAtomicString;
begin
  { Each element that comes or goes is looked at here, and most pages have no :has() at all. }
  if FTagsInHas.IsEmpty and FNames[True].Classes.IsEmpty and FNames[True].Ids.IsEmpty and
    FNames[True].Attributes.IsEmpty then Exit(False);
  if FTagsInHas.Contains(Small(Element.LocalName)) then Exit(True);
  Result := False;
  for I := 0 to Element.AttributeList^.Size - 1 do
  begin
    Name := Element.Attributes[I].Name.LocalName;
    if ReachOfAttribute(Name, True) = TReach.kPage then Exit(True);
    if (Name.Text = 'class') and (ReachOfClasses(TAtomicString.Create(''), Element.Attributes[I].Value, True) =
      TReach.kPage) then Exit(True);
    if (Name.Text = 'id') and (ReachOfId(Element.Attributes[I].Value, True) = TReach.kPage) then Exit(True);
  end;
end;

end.
