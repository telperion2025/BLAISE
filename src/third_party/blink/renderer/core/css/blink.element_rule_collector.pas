{ blink.element_rule_collector - finds the rules that match an element, and puts
  them in order. After Chromium 150's third_party/blink/renderer/core/css/
  element_rule_collector.* and resolver/match_result.*, cascade_origin.h.
  (C) 1999-2003 Lars Knoll, (C) 2004, 2005 Allan Sandfeld Jensen, (C) 2003-2013
  Apple Inc., (C) 2006, 2007 Nicholas Shanks, (C) 2007 Alexey Proskuryakov, (C)
  2007, 2008 Eric Seidel, (C) 2008, 2009 Torch Mobile Inc., (c) 2011 Code Aurora
  Forum, (C) Research In Motion Limited 2011, (C) 2012, 2013 Google Inc. Pascal
  version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - There is no list of the rules for developer tools, and no count of which
    are slow.
  - What the style depends on is not noted. }
unit blink.element_rule_collector;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses
  blink.vector, blink.computed_style_constants, blink.dom, blink.css_property_value_set, blink.container_query,
  blink.selector_checker, blink.selector_filter, blink.cascade_layer, blink.rule_set;

type
  { who wrote it. The later wins, but for what is !important }
  TCascadeOrigin = (kNone, kUserAgent, kUser, kAuthorPresentationalHint, kAuthor, kAnimation, kTransition);

  { the declarations of a rule, or others that count for an element }
  TMatchedProperties = record
    Properties: TCSSPropertyValueSet;
    Origin: TCascadeOrigin;
    LayerOrder: Word;
    ValidPropertyFilter: TValidPropertyFilter;
    IsInlineStyle: Boolean;
  end;
  PMatchedProperties = ^TMatchedProperties;

  TMatchResult = record
    { those that win come last, but for what is !important }
    MatchedProperties: TVector<TMatchedProperties>;
    { for which there are rules }
    PseudoElementStyles: TPseudoIdFlags;
  end;
  PMatchResult = ^TMatchResult;

  { which rules of a style sheet in a shadow tree, or for one }
  TShadowRules = (kHostRules, kSlottedRules, kPartRules);

  { is it true for the container that is around the element? }
  TEvaluateContainerQuery = function(Element: TElement; PseudoId: TPseudoId; Query: TContainerQuery): Boolean of
    object;

  TElementRuleCollector = class
  private type
    TMatchedRule = record
      Data: PRuleData;
      LayerOrder: Word;
      Proximity: LongWord;
      SheetIndex: LongInt;
    end;
    PMatchedRule = ^TMatchedRule;
  private
    FElement: TElement;
    FPseudoId: TPseudoId;
    FChecker: TSelectorChecker;
    { what is around the element. It is told of the element only when a rule wants to know }
    FFilter: TSelectorFilter;
    FIsFilterSet: Boolean;
    FResult: PMatchResult;
    FMatchedRules: TVector<TMatchedRule>;
    FEvaluateContainerQuery: TEvaluateContainerQuery;
    FLayerMap: TCascadeLayerMap;
    FScope: TContainerNode;
    FIsHost: Boolean;
    procedure CollectFromList(List: TRuleDataList; SheetIndex: LongInt);
    function ContainerMatches(Condition: TContainerCondition): Boolean;
  public
    { Checker, Filter and Target must stay longer than this object. PseudoId is kPseudoIdNone for the element itself }
    constructor Create(Element: TElement; PseudoId: TPseudoId; Checker: TSelectorChecker; Filter: TSelectorFilter;
      Target: PMatchResult);
    { Scope is nil for the style sheets of the browser, else the document. LayerMap may be nil }
    procedure CollectMatchingRules(const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap; Scope:
      TContainerNode; Merged: TMergedRules = nil);
    { of a scope that the element is not in }
    procedure CollectShadowRules(const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap; Scope: TContainerNode;
      Kind: TShadowRules);
    { of all that was collected since the last time }
    procedure SortAndTransferMatchedRules(Origin: TCascadeOrigin);
    { Properties may be nil. LayerOrder: 0 for what counts less than any rule of its origin }
    procedure AddElementStyleProperties(Properties: TCSSPropertyValueSet; Origin: TCascadeOrigin; IsInlineStyle:
      Boolean = False; LayerOrder: Word = kImplicitOuterLayerOrder);
    { as long as there is none, no container matches }
    property EvaluateContainerQuery: TEvaluateContainerQuery read FEvaluateContainerQuery write
      FEvaluateContainerQuery;
  end;

implementation

uses Math, blink.atomic_string, blink.string_functions, blink.attribute, blink.css_property_names;

{ Finds the rules that are for one element, or for one of its pseudo-elements, and puts them into the order in which
  they count. }
constructor TElementRuleCollector.Create(Element: TElement; PseudoId: TPseudoId; Checker: TSelectorChecker; Filter:
  TSelectorFilter; Target: PMatchResult);
begin
  FElement := Element;
  FPseudoId := PseudoId;
  FChecker := Checker;
  FFilter := Filter;
  FResult := Target;
end;

{ One of the queries between commas must hold, and that for every @container that the rule stands in. }
function TElementRuleCollector.ContainerMatches(Condition: TContainerCondition): Boolean;
var
  Query: TContainerQuery;
  Found: Boolean;
begin
  while Condition <> nil do
  begin
    Found := False;
    for Query in Condition.Queries do
      if not Found and Assigned(FEvaluateContainerQuery) then
        Found := FEvaluateContainerQuery(FElement, FPseudoId, Query);
    if not Found then Exit(False);
    Condition := Condition.Parent;
  end;
  Result := True;
end;

{  }
procedure TElementRuleCollector.CollectFromList(List: TRuleDataList; SheetIndex: LongInt);
var
  I: SizeInt;
  Data: PRuleData;
  Context: TSelectorCheckingContext;
  Match: TSelectorMatchResult;
  Matched: TMatchedRule;
begin
  if (List = nil) or List.Rules.IsEmpty then Exit;
  Context := Default(TSelectorCheckingContext);
  Context.Element := FElement;
  Context.Scope := FScope;
  Context.IsHost := FIsHost;
  Context.PseudoId := FPseudoId;
  for I := 0 to List.Rules.Size - 1 do
  begin
    Data := List.Rules.Peek(I);
    { Tests go from cheap to dear; each of them spares the ones after it. }
    if (FPseudoId <> kPseudoIdNone) and not Data.Selector.MatchesPseudoElement then Continue;
    { most rules want something around the element that is not there }
    if Data.Around.Count > 0 then
    begin
      if not FIsFilterSet then FFilter.SetParent(ParentForFilter(FElement));
      FIsFilterSet := True;
      if FFilter.FastRejects(Data.Around) then Continue;
    end;
    { A selector such as ".a" has nothing left to test: the rule was found under the class a. }
    if Data.IsCoveredByBucketing then
    begin
      Match.DynamicPseudo := kPseudoIdNone;
      Match.Proximity := kNoProximity;
    end
    else
    begin
      Context.Selector := Data.Selector;
      Context.StyleScope := Data.Scope;
      if not FChecker.Match(Context, Match) then Continue;
    end;
    { whether a pseudo-element's own container is right is asked when its style is made }
    if (Data.Container <> nil) and ((FPseudoId <> kPseudoIdNone) or (Match.DynamicPseudo = kPseudoIdNone)) and
      not ContainerMatches(Data.Container) then Continue;
    { The rule is for ::before or the like of this element. It is only noted that there is one; its style is worked out
      if its box is made. }
    if (Match.DynamicPseudo <> kPseudoIdNone) and (FPseudoId = kPseudoIdNone) then
    begin
      if Match.DynamicPseudo > kLastTrackedPublicPseudoId then Continue;
      { without content there is nothing }
      if (Match.DynamicPseudo in [kPseudoIdCheckMark, kPseudoIdBefore, kPseudoIdAfter, kPseudoIdExpandIcon,
        kPseudoIdPickerIcon, kPseudoIdInterestButton]) and
        (Data.Rule.Properties.FindPropertyIndex(TCSSPropertyID.kContent) < 0) then Continue;
      Include(FResult.PseudoElementStyles, Match.DynamicPseudo);
      Continue;
    end;
    Matched.Data := Data;
    if FLayerMap = nil then Matched.LayerOrder := kImplicitOuterLayerOrder
    else Matched.LayerOrder := FLayerMap.GetLayerOrder(Data.Layer);
    Matched.Proximity := Match.Proximity;
    Matched.SheetIndex := SheetIndex;
    FMatchedRules.PushBack(Matched);
  end;
end;

{ Looks only at the lists that could have something for this element: those of its id, its classes, its attributes, its
  tag, and the rules for all. Merged, if it is there, has the same rules as RuleSets. }
procedure TElementRuleCollector.CollectMatchingRules(const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap;
  Scope: TContainerNode; Merged: TMergedRules);
var
  Sheet, I: LongInt;
  Rules: TRuleSet;
  { those of a part of a control have this name, and perhaps a second one }
  Part, Other, Tag: TAtomicString;
  Id: TAtomicString;
  Classes: PClassNames;
  Attributes: PAttributes;
  IsOutside, IsPart, IsFirstInDocument: Boolean;

  procedure CollectNamed(Map: PRuleMap; const Name: TAtomicString); inline;
  var
    Entry: TRuleMap.PEntry;
  begin
    Entry := Map.Find(Name);
    if Entry <> nil then CollectFromList(Entry.Value, Sheet);
  end;

  { the lists of all sheets in a chain }
  procedure CollectChain(Number: LongInt);
  var
    Placed: TMergedRules.PPlaced;
  begin
    while Number >= 0 do
    begin
      Placed := Merged.At(Number);
      CollectFromList(Placed.List, Placed.SheetIndex);
      Number := Placed.Next;
    end;
  end;

  procedure CollectChainOf(Chains: TMergedRules.PChains; const Name: TAtomicString);
  var
    Entry: TMergedRules.TChains.PEntry;
  begin
    Entry := Chains.Find(Name);
    if Entry <> nil then CollectChain(Entry.Value);
  end;

  { the same as the loop below, but once for all sheets }
  procedure CollectMerged;
  var
    I: LongInt;
  begin
    if IsPart then
    begin
      if not Part.IsEmpty then CollectChainOf(@Merged.UAShadowPseudos, Part);
      if not Other.IsEmpty then CollectChainOf(@Merged.UAShadowPseudos, Other);
    end;
    if IsOutside then Exit;
    if not Id.IsEmpty then CollectChainOf(@Merged.Ids, Id);
    for I := 0 to Classes.Size - 1 do
      if Classes.Find(Classes.Peek(I)^) = I then CollectChainOf(@Merged.Classes, Classes.Peek(I)^);
    if not Merged.Attributes.IsEmpty then
      for I := 0 to Attributes.Size - 1 do
        CollectChainOf(@Merged.Attributes, Attributes.Peek(I).Name.LocalNameLower);
    if FElement.IsLink then CollectChain(Merged.Links);
    CollectChainOf(@Merged.Tags, Tag);
    if IsFirstInDocument then CollectChain(Merged.Roots);
    CollectChain(Merged.Universals);
  end;

begin
  FLayerMap := LayerMap;
  FScope := Scope;
  { Everything that is the same for all style sheets is found out only once: there can be hundreds of them. }
  IsPart := FElement.IsInShadowTree;
  if IsPart then
  begin
    Part := FElement.ShadowPseudoId;
    if not Part.IsEmpty then
      { some have a second name, or one with something in brackets }
      if Part.Text = '-webkit-input-placeholder' then Other := TAtomicString.Create('placeholder')
      else if Part.Text = '-webkit-file-upload-button' then Other := TAtomicString.Create('file-selector-button')
      else if Part.Text = 'picker(select)' then Other := TAtomicString.Create('picker');
  end;
  { nothing else of what the page says is about what the browser made }
  IsOutside := (Scope <> nil) and (FElement.TreeRoot <> Scope);
  Id := FElement.IdForStyleResolution;
  Classes := FElement.ClassList;
  Attributes := FElement.AttributeList;
  Tag := FElement.TagQName.LocalNameLower;
  IsFirstInDocument := FElement.ParentNode = FElement.GetDocument;
  if Merged <> nil then
  begin
    CollectMerged;
    Exit;
  end;
  for Sheet := 0 to RuleSets.Size - 1 do
  begin
    Rules := RuleSets.Peek(Sheet)^;
    if IsPart and not Rules.UAShadowPseudoRuleMap.IsEmpty then
    begin
      if not Part.IsEmpty then CollectNamed(Rules.UAShadowPseudoRuleMap, Part);
      if not Other.IsEmpty then CollectNamed(Rules.UAShadowPseudoRuleMap, Other);
    end;
    if IsOutside then Continue;
    if not Id.IsEmpty then CollectNamed(Rules.IdRuleMap, Id);
    if not Rules.ClassRuleMap.IsEmpty then
      for I := 0 to Classes.Size - 1 do
        { twice the same class is no reason to have the rule twice }
        if Classes.Find(Classes.Peek(I)^) = I then CollectNamed(Rules.ClassRuleMap, Classes.Peek(I)^);
    if not Rules.AttrRuleMap.IsEmpty then
      for I := 0 to Attributes.Size - 1 do
        CollectNamed(Rules.AttrRuleMap, Attributes.Peek(I).Name.LocalNameLower);
    if FElement.IsLink then CollectFromList(Rules.LinkRules, Sheet);
    CollectNamed(Rules.TagRuleMap, Tag);
    if IsFirstInDocument then CollectFromList(Rules.RootRules, Sheet);
    CollectFromList(Rules.UniversalRules, Sheet);
  end;
end;

{ :host, ::slotted() and ::part() reach over the border of a shadow tree, and are in lists of their own. }
procedure TElementRuleCollector.CollectShadowRules(const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap;
  Scope: TContainerNode; Kind: TShadowRules);
var
  Sheet: LongInt;
begin
  FLayerMap := LayerMap;
  FScope := Scope;
  FIsHost := Kind = TShadowRules.kHostRules;
  for Sheet := 0 to RuleSets.Size - 1 do
    case Kind of
      TShadowRules.kHostRules: CollectFromList(RuleSets[Sheet].HostRules, Sheet);
      TShadowRules.kSlottedRules: CollectFromList(RuleSets[Sheet].SlottedRules, Sheet);
      TShadowRules.kPartRules: CollectFromList(RuleSets[Sheet].PartRules, Sheet);
    end;
  FIsHost := False;
end;

{ The order of the standard: first layers, then how specific a selector is, then how near its @scope begins, and at last
  where it stands. What comes later wins. }
procedure TElementRuleCollector.SortAndTransferMatchedRules(Origin: TCascadeOrigin);

  function Precedes(const A, B: TMatchedRule): Boolean;
  begin
    if A.LayerOrder <> B.LayerOrder then Exit(A.LayerOrder < B.LayerOrder);
    if A.Data.Specificity <> B.Data.Specificity then Exit(A.Data.Specificity < B.Data.Specificity);
    { who is nearer to the root of its scope comes later }
    if A.Proximity <> B.Proximity then Exit(A.Proximity > B.Proximity);
    if A.SheetIndex <> B.SheetIndex then Exit(A.SheetIndex < B.SheetIndex);
    Result := A.Data.Position < B.Data.Position;
  end;

const
  { so many next to each other are put in order by a simple way }
  kRun = 8;
var
  I, J, Count, Width, Middle, Ende, Left, Right: SizeInt;
  Rule: TMatchedRule;
  Matched: TMatchedProperties;
  A, B, Other: PMatchedRule;
  Helper: TVector<TMatchedRule>;
begin
  Count := FMatchedRules.Size;
  if Count = 0 then Exit;
  A := PMatchedRule(FMatchedRules.Data);
  { Most often there are few, and each is simply put into its place among those before it. }
  I := 0;
  while I < Count do
  begin
    Ende := Min(I + kRun, Count);
    for Left := I + 1 to Ende - 1 do
    begin
      if not Precedes(A[Left], A[Left - 1]) then Continue;
      Rule := A[Left];
      J := Left;
      repeat
        A[J] := A[J - 1];
        Dec(J);
      until (J = I) or not Precedes(Rule, A[J - 1]);
      A[J] := Rule;
    end;
    I := Ende;
  end;
  { On pages with hundreds of sheets there can be hundreds. Then pairs of ordered parts are merged until there is only
    one. }
  if Count > kRun then
  begin
    Helper.Resize(Count);
    B := PMatchedRule(Helper.Data);
    Width := kRun;
    while Width < Count do
    begin
      I := 0;
      while I < Count do
      begin
        Middle := Min(I + Width, Count);
        Ende := Min(I + 2 * Width, Count);
        Left := I;
        Right := Middle;
        for J := I to Ende - 1 do
          if (Left < Middle) and ((Right = Ende) or not Precedes(A[Right], A[Left])) then
          begin
            B[J] := A[Left];
            Inc(Left);
          end
          else
          begin
            B[J] := A[Right];
            Inc(Right);
          end;
        I := Ende;
      end;
      Other := A;
      A := B;
      B := Other;
      Width := Width * 2;
    end;
  end;
  for I := 0 to Count - 1 do
  begin
    Matched.Properties := A[I].Data.Rule.Properties;
    Matched.Origin := Origin;
    Matched.LayerOrder := A[I].LayerOrder;
    Matched.ValidPropertyFilter := A[I].Data.ValidPropertyFilter;
    Matched.IsInlineStyle := False;
    FResult.MatchedProperties.PushBack(Matched);
  end;
  FMatchedRules.Clear;
end;

{ For declarations that are in no rule: the style attribute, and old attributes such as width and bgcolor. }
procedure TElementRuleCollector.AddElementStyleProperties(Properties: TCSSPropertyValueSet; Origin: TCascadeOrigin;
  IsInlineStyle: Boolean; LayerOrder: Word);
var Matched: TMatchedProperties;
begin
  if Properties = nil then Exit;
  Matched.Properties := Properties;
  Matched.Origin := Origin;
  Matched.LayerOrder := LayerOrder;
  Matched.ValidPropertyFilter := kNoFilter;
  Matched.IsInlineStyle := IsInlineStyle;
  FResult.MatchedProperties.PushBack(Matched);
end;

end.
