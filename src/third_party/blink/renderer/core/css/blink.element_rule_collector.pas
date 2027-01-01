{ blink.element_rule_collector - finds the rules that match an element, and puts
  them in order. After Chromium 150's third_party/blink/renderer/core/css/
  element_rule_collector.* and resolver/match_result.*, cascade_origin.h.
  (C) 1999-2003 Lars Knoll, (C) 2004, 2005 Allan Sandfeld Jensen, (C) 2003-2013
  Apple Inc., (C) 2006, 2007 Nicholas Shanks, (C) 2007 Alexey Proskuryakov, (C)
  2007, 2008 Eric Seidel, (C) 2008, 2009 Torch Mobile Inc., (c) 2011 Code Aurora
  Forum, (C) Research In Motion Limited 2011, (C) 2012, 2013 Google Inc. Pascal
  version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - There is no list of the rules for developer tools, and no count of which
    are slow.
  - What the style depends on is not noted.
  - When a rule is added to those that match, what decides its order is packed
    into two QWords, as plain expressions, and the key is compared with the
    one before it as it is added. The list is sorted by comparing those
    numbers, or not sorted at all when they are in order already. When one
    value does not fit into the keys, the whole list is sorted by comparing
    the values themselves, as it was before. }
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

  { What decides where a rule stands among the rules that match an element: the order of its layer, how specific
    its selector is, how near the root of its @scope it is, the number of its style sheet, and its position in
    that sheet. Plain values, so that no pointer has to be read to compare two rules. }
  TRuleOrder = record
    LayerOrder: Word;
    Specificity: LongWord;
    Proximity: LongWord;
    SheetIndex: LongInt;
    Position: LongWord;
  end;

  { One rule in a list that is sorted the present way, by comparing the values themselves: what decides its order,
    and the place it had in the list before sorting. }
  TRuleOrderEntry = record
    Order: TRuleOrder;
    Index: SizeInt;
  end;

  { One rule in a list that is sorted the quick way: what decides its order, packed into two QWords, and the place
    it had in the list before sorting. }
  TRuleKey = record
    Key1, Key2: QWord;
    Index: SizeInt;
  end;

  TElementRuleCollector = class
  private type
    TMatchedRule = record
      Data: PRuleData;
      { the proximity itself, for the way that is fallen back to: the keys hold it only when they fit }
      Proximity: LongWord;
      { what decides where the rule stands, packed as the rule was added. The layer is in the top 16 bits of Key1
        and the sheet and the position in Key2 whatever happened, so the record needs no fields for them }
      Key1, Key2: QWord;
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
    { whether every rule added since the last sort fits into the two keys, and whether the keys are in order
      already. Both are told as each rule is added, so that the sort needs no pass of its own, and they begin
      again with the next list }
    FAllKeysFit: Boolean;
    FKeysInOrder: Boolean;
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

const
  { The greatest specificity and proximity that fit into the bits that the two keys have for them. When one rule
    has a greater value, the whole list is sorted the present way instead. }
  kMaxPackedSpecificity = $FFFFFF;
  kMaxPackedProximity = $FFFFFE;

{ Do the specificity and the proximity fit into the bits that the two keys have for them? This is the one test
  for what does not fit; the layer, the sheet and the position always fit. }
function RuleKeysFit(Specificity, Proximity: LongWord): Boolean; inline;

{ The proximity turned round, for when RuleKeysFit says that it fits: what stands in no @scope becomes 0, and any
  other value p becomes $FFFFFF - p. }
function TurnedProximity(Proximity: LongWord): LongWord; inline;

{ The part of the first key that the layer order makes: its 16 bits at the top. }
function LayerPartOf(LayerOrder: Word): QWord; inline;

{ The part of the first key that the specificity and the turned proximity make: 24 bits each, under the layer.
  Called only when RuleKeysFit says that both fit. }
function SpecPartOf(Specificity, Turned: LongWord): QWord; inline;

{ The part of the second key that the sheet makes: its 32 bits at the top, with the sign turned round, so that
  comparing the keys as unsigned numbers gives the signed order of the sheets. }
function SheetPartOf(SheetIndex: LongInt): QWord; inline;

{ Sorts the entries stably by Key1 and then Key2. Afterwards Keys[I].Index says which entry of the list before
  sorting stands at I. One pass finds out whether the entries are in order already, and then nothing is moved. No
  memory is taken while the list is short. }
procedure SortRuleKeys(var Keys: array of TRuleKey);

{ Sorts the entries by insertion at once, without the merging code and without a helper array, for when the list
  is short. Stable, like SortRuleKeys, and Keys[I].Index tells afterwards which entry stood at I. }
procedure SortSmallRuleKeys(var Keys: array of TRuleKey);

{ Sorts the entries stably the present way, by comparing the five values themselves. This is what a whole list is
  sorted by when one value does not fit into the two keys. }
procedure SortRuleOrderEntries(var Entries: array of TRuleOrderEntry);

implementation

uses Math, blink.atomic_string, blink.string_functions, blink.attribute, blink.css_property_names;

type
  PRuleKey = ^TRuleKey;
  PRuleOrderEntry = ^TRuleOrderEntry;

{ What decides the order of a rule is packed into two keys as the rule is added, so that comparing two rules is
  one or two comparisons of numbers. The values, their types and the highest each of them can take:

  The layer order is a Word, from TCascadeLayerMap.GetLayerOrder, or kImplicitOuterLayerOrder for a rule in no
  layer. Its highest value is High(Word) = 65535, which kImplicitOuterLayerOrder is, so all 16 bits are needed,
  and all 16 are there: they are the top of the first key.

  Specificity is a LongWord in TRuleData. Each of its three parts, of ids, of classes and of elements, has 8 bits,
  and TCSSSelector.Specificity saturates a part at 255 instead of letting it run over into the next; but a selector
  such as :nth-child() adds the greatest specificity of its list to its own, and that sum can carry into the next
  part, so no bound smaller than the type's own can be proved. 24 bits are given to it, under the layer, and
  RuleKeysFit lets only values up to $FFFFFF through.

  Proximity is a LongWord, from TSelectorMatchResult. For a rule in @scope it counts how many ancestors lie
  between the element and the root of the scope, 0 at the root and one more for each level (Inc in
  TSelectorChecker.CalculateActivations), so it is bounded by the depth of the tree; kNoProximity = High(LongWord)
  is kept for what stands in no @scope. It is turned round, because what is nearer to the root comes later:
  kNoProximity, the greatest value of all, becomes 0, and any other value p becomes $FFFFFF - p, which stays
  above 0 only while p <= $FFFFFE. RuleKeysFit lets only those through, so 24 bits hold it, in the lowest bits of
  the first key. The proximity itself is also kept in TMatchedRule, because when it does not fit the key cannot
  give it back, and the way that is fallen back to needs it.

  SheetIndex is a LongInt, the number of the style sheet that the rule stands in. All 32 bits are kept, with the
  highest turned round (xor $80000000), so that the unsigned comparison of the keys gives the same order as the
  signed comparison of the numbers: they are the top of the second key.

  Position is a LongWord in TRuleData, the number of the rule in its sheet (FRuleCount in blink.rule_set). All 32
  bits are kept, in the lowest bits of the second key.

  The first key is the layer part or the specificity part, which is 16 + 24 + 24 = 64 bits; the second is the
  sheet part or the position, which is 32 + 32 = 64 bits. The layer, the sheet and the position always fit, so
  their parts are made whatever RuleKeysFit says, and the first key keeps the layer even when a value does not
  fit, because the result needs the layer of every rule. No shift and no addition can run over: every part is
  bounded, by its type or by RuleKeysFit, to the bits that are there for it before it is shifted, and the parts
  are joined with or, which only sets bits that are 0 in the others. Comparing the two keys as unsigned numbers
  gives exactly the order of the standard. }

{ One test for what does not fit. }
function RuleKeysFit(Specificity, Proximity: LongWord): Boolean; inline;
begin
  Result := (Specificity <= kMaxPackedSpecificity) and
    ((Proximity = kNoProximity) or (Proximity <= kMaxPackedProximity));
end;

{ Called only when RuleKeysFit says that the proximity fits. }
function TurnedProximity(Proximity: LongWord): LongWord; inline;
const
  { the greatest value that the 24 bits for the proximity turned round hold }
  kTurnedMax = $FFFFFF;
begin
  if Proximity = kNoProximity then Result := 0 else Result := kTurnedMax - Proximity;
end;

function LayerPartOf(LayerOrder: Word): QWord; inline;
begin
  Result := QWord(LayerOrder) shl 48;
end;

{ Called only when RuleKeysFit says that both fit, so neither part runs over into the layer. }
function SpecPartOf(Specificity, Turned: LongWord): QWord; inline;
begin
  Result := (QWord(Specificity) shl 24) or QWord(Turned);
end;

function SheetPartOf(SheetIndex: LongInt): QWord; inline;
begin
  Result := QWord(LongWord(SheetIndex) xor LongWord($80000000)) shl 32;
end;

{ Does the first pair of keys come before the second? }
function KeysPrecede(Key1A, Key2A, Key1B, Key2B: QWord): Boolean; inline;
begin
  if Key1A <> Key1B then Exit(Key1A < Key1B);
  Result := Key2A < Key2B;
end;

{ The present way of comparing two rules: first the layer, then how specific the selector is, then how near the
  root of its @scope the rule is, where what is nearer comes later, then the sheet, and at last the position in
  it. }
function OrderPrecedes(const A, B: TRuleOrder): Boolean; inline;
begin
  if A.LayerOrder <> B.LayerOrder then Exit(A.LayerOrder < B.LayerOrder);
  if A.Specificity <> B.Specificity then Exit(A.Specificity < B.Specificity);
  if A.Proximity <> B.Proximity then Exit(A.Proximity > B.Proximity);
  if A.SheetIndex <> B.SheetIndex then Exit(A.SheetIndex < B.SheetIndex);
  Result := A.Position < B.Position;
end;

{ Sorts the entries stably by Key1 and then Key2. One pass finds out whether they are in order already, and then
  nothing is moved and no memory is taken. Otherwise each run of a few is put into order among those before it,
  and then pairs of ordered parts are merged until there is only one; the helper that the merging needs is on the
  stack while the list is short. }
procedure SortRuleKeys(var Keys: array of TRuleKey);
const
  { so many next to each other are put in order by a simple way }
  kRun = 8;
  { so many entries the helper is kept on the stack for }
  kOnStack = 64;
var
  Count, I, J, Width, Middle, Ende, Left, Right: SizeInt;
  Entry: TRuleKey;
  StackHelper: array[0..kOnStack - 1] of TRuleKey;
  Helper: array of TRuleKey;
  A, B, Other: PRuleKey;
  InOrder: Boolean;
begin
  Count := Length(Keys);
  if Count < 2 then Exit;
  A := @Keys[0];
  InOrder := True;
  for I := 1 to Count - 1 do
    if KeysPrecede(A[I].Key1, A[I].Key2, A[I - 1].Key1, A[I - 1].Key2) then
    begin
      InOrder := False;
      Break;
    end;
  if InOrder then Exit;
  I := 0;
  while I < Count do
  begin
    Ende := Min(I + kRun, Count);
    for Left := I + 1 to Ende - 1 do
    begin
      if not KeysPrecede(A[Left].Key1, A[Left].Key2, A[Left - 1].Key1, A[Left - 1].Key2) then Continue;
      Entry := A[Left];
      J := Left;
      repeat
        A[J] := A[J - 1];
        Dec(J);
      until (J = I) or not KeysPrecede(Entry.Key1, Entry.Key2, A[J - 1].Key1, A[J - 1].Key2);
      A[J] := Entry;
    end;
    I := Ende;
  end;
  if Count > kRun then
  begin
    if Count <= kOnStack then B := @StackHelper[0]
    else
    begin
      SetLength(Helper, Count);
      B := @Helper[0];
    end;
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
          if (Left < Middle) and ((Right = Ende) or
            not KeysPrecede(A[Right].Key1, A[Right].Key2, A[Left].Key1, A[Left].Key2)) then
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
    { the last pass may have left the order in the helper }
    if A <> @Keys[0] then Move(A[0], Keys[0], Count * SizeOf(TRuleKey));
  end;
end;

{ Insertion at once, without the merging code and without a helper array. }
procedure SortSmallRuleKeys(var Keys: array of TRuleKey);
var
  I, J: SizeInt;
  Entry: TRuleKey;
begin
  for I := 1 to High(Keys) do
  begin
    if not KeysPrecede(Keys[I].Key1, Keys[I].Key2, Keys[I - 1].Key1, Keys[I - 1].Key2) then Continue;
    Entry := Keys[I];
    J := I;
    repeat
      Keys[J] := Keys[J - 1];
      Dec(J);
    until (J = 0) or not KeysPrecede(Entry.Key1, Entry.Key2, Keys[J - 1].Key1, Keys[J - 1].Key2);
    Keys[J] := Entry;
  end;
end;

{ Sorts the entries stably the present way, by comparing the five values themselves, as the list was sorted before
  the keys were kept. The same passes as in SortRuleKeys. }
procedure SortRuleOrderEntries(var Entries: array of TRuleOrderEntry);
const
  { so many next to each other are put in order by a simple way }
  kRun = 8;
  { so many entries the helper is kept on the stack for }
  kOnStack = 64;
var
  Count, I, J, Width, Middle, Ende, Left, Right: SizeInt;
  Entry: TRuleOrderEntry;
  StackHelper: array[0..kOnStack - 1] of TRuleOrderEntry;
  Helper: array of TRuleOrderEntry;
  A, B, Other: PRuleOrderEntry;
  InOrder: Boolean;
begin
  Count := Length(Entries);
  if Count < 2 then Exit;
  A := @Entries[0];
  InOrder := True;
  for I := 1 to Count - 1 do
    if OrderPrecedes(A[I].Order, A[I - 1].Order) then
    begin
      InOrder := False;
      Break;
    end;
  if InOrder then Exit;
  I := 0;
  while I < Count do
  begin
    Ende := Min(I + kRun, Count);
    for Left := I + 1 to Ende - 1 do
    begin
      if not OrderPrecedes(A[Left].Order, A[Left - 1].Order) then Continue;
      Entry := A[Left];
      J := Left;
      repeat
        A[J] := A[J - 1];
        Dec(J);
      until (J = I) or not OrderPrecedes(Entry.Order, A[J - 1].Order);
      A[J] := Entry;
    end;
    I := Ende;
  end;
  if Count > kRun then
  begin
    if Count <= kOnStack then B := @StackHelper[0]
    else
    begin
      SetLength(Helper, Count);
      B := @Helper[0];
    end;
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
          if (Left < Middle) and ((Right = Ende) or not OrderPrecedes(A[Right].Order, A[Left].Order)) then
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
    { the last pass may have left the order in the helper }
    if A <> @Entries[0] then Move(A[0], Entries[0], Count * SizeOf(TRuleOrderEntry));
  end;
end;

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
  FAllKeysFit := True;
  FKeysInOrder := True;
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
  LayerPart, SheetPart, Key1, Key2: QWord;
  Spec, Prox: LongWord;
  LastLayer: TCascadeLayer;
  LastLayerPart: QWord;
  Last: PMatchedRule;
begin
  if (List = nil) or List.Rules.IsEmpty then Exit;
  Context := Default(TSelectorCheckingContext);
  Context.Element := FElement;
  Context.Scope := FScope;
  Context.IsHost := FIsHost;
  Context.PseudoId := FPseudoId;
  { the sheet is the same for every rule of this list, so its part of the second key is made once before the loop }
  SheetPart := SheetPartOf(SheetIndex);
  { with no layer map every rule stands in no layer, so its part of the first key is made once too }
  if FLayerMap = nil then LayerPart := LayerPartOf(kImplicitOuterLayerOrder);
  { GetLayerOrder of no layer is kImplicitOuterLayerOrder, which is what the last part begins with }
  LastLayer := nil;
  LastLayerPart := LayerPartOf(kImplicitOuterLayerOrder);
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
    { each value is read once, into a local }
    Spec := Data.Specificity;
    Prox := Match.Proximity;
    Matched.Proximity := Prox;
    if FLayerMap <> nil then
      { many rules of a list stand in the same layer, so the layer of the last one is remembered }
      if Data.Layer = LastLayer then LayerPart := LastLayerPart
      else
      begin
        LayerPart := LayerPartOf(FLayerMap.GetLayerOrder(Data.Layer));
        LastLayer := Data.Layer;
        LastLayerPart := LayerPart;
      end;
    Key2 := SheetPart or QWord(Data.Position);
    if RuleKeysFit(Spec, Prox) then
    begin
      Key1 := LayerPart or SpecPartOf(Spec, TurnedProximity(Prox));
      { the key is compared with the one before it, so that the sort needs no pass of its own }
      if FAllKeysFit and (FMatchedRules.Size > 0) then
      begin
        Last := FMatchedRules.Peek(FMatchedRules.Size - 1);
        if (Key1 < Last^.Key1) or ((Key1 = Last^.Key1) and (Key2 < Last^.Key2)) then
          FKeysInOrder := False;
      end;
    end
    else
    begin
      { the layer always fits and is needed for the result, so it is kept whatever happens }
      Key1 := LayerPart;
      FAllKeysFit := False;
    end;
    Matched.Key1 := Key1;
    Matched.Key2 := Key2;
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

{ The order of the standard: first layers, then how specific a selector is, then how near its @scope begins, and at
  last where it stands. What comes later wins. What decides it was packed into two keys as each rule was added,
  and each key was compared with the one before it then, so the sort needs no pass of its own: when every key fits
  and they are in order already, nothing is moved. When one value does not fit, the whole list is sorted the
  present way, by comparing the values themselves. }
procedure TElementRuleCollector.SortAndTransferMatchedRules(Origin: TCascadeOrigin);
var
  I, Count: SizeInt;
  A: PMatchedRule;

  { puts the rule that stood at Source into the result }
  procedure Transfer(Source: SizeInt);
  var Matched: TMatchedProperties;
  begin
    Matched.Properties := A[Source].Data.Rule.Properties;
    Matched.Origin := Origin;
    { the layer is in the top 16 bits of the first key, whatever happened when the rule was added }
    Matched.LayerOrder := Word(A[Source].Key1 >> 48);
    Matched.ValidPropertyFilter := A[Source].Data.ValidPropertyFilter;
    Matched.IsInlineStyle := False;
    FResult.MatchedProperties.PushBack(Matched);
  end;

  { few rules: small entries on the stack, and insertion at once, without the merging code }
  procedure SortFew;
  var
    I: SizeInt;
    Small: array[0..7] of TRuleKey;
    R: PMatchedRule;
    W: PRuleKey;
  begin
    R := A;
    W := @Small[0];
    for I := 0 to Count - 1 do
    begin
      W^.Key1 := R^.Key1;
      W^.Key2 := R^.Key2;
      W^.Index := I;
      Inc(R);
      Inc(W);
    end;
    SortSmallRuleKeys(Small[0..Count - 1]);
    for I := 0 to Count - 1 do Transfer(Small[I].Index);
  end;

  { more rules: small entries of key and index, and not the whole records }
  procedure SortMany;
  var
    I: SizeInt;
    StackKeys: array[0..63] of TRuleKey;
    Keys: array of TRuleKey;
    PKeys: PRuleKey;
    R: PMatchedRule;
    W: PRuleKey;
  begin
    if Count <= 64 then PKeys := @StackKeys[0]
    else
    begin
      SetLength(Keys, Count);
      PKeys := @Keys[0];
    end;
    R := A;
    W := PKeys;
    for I := 0 to Count - 1 do
    begin
      W^.Key1 := R^.Key1;
      W^.Key2 := R^.Key2;
      W^.Index := I;
      Inc(R);
      Inc(W);
    end;
    SortRuleKeys(PKeys[0..Count - 1]);
    for I := 0 to Count - 1 do Transfer(PKeys[I].Index);
  end;

  { one value did not fit into the two keys, so the whole list is sorted the present way. The layer, the sheet and
    the position are gotten back from the keys, which always hold them; the specificity and the position are also
    in the data of the rule, and the proximity is kept in the record }
  procedure SortFallback;
  var
    I: SizeInt;
    StackEntries: array[0..63] of TRuleOrderEntry;
    Entries: array of TRuleOrderEntry;
    PEntries: PRuleOrderEntry;
  begin
    if Count <= 64 then PEntries := @StackEntries[0]
    else
    begin
      SetLength(Entries, Count);
      PEntries := @Entries[0];
    end;
    for I := 0 to Count - 1 do
    begin
      PEntries[I].Order.LayerOrder := Word(A[I].Key1 >> 48);
      PEntries[I].Order.Specificity := A[I].Data.Specificity;
      PEntries[I].Order.Proximity := A[I].Proximity;
      PEntries[I].Order.SheetIndex := LongInt(LongWord(A[I].Key2 >> 32) xor LongWord($80000000));
      PEntries[I].Order.Position := LongWord(A[I].Key2);
      PEntries[I].Index := I;
    end;
    SortRuleOrderEntries(PEntries[0..Count - 1]);
    for I := 0 to Count - 1 do Transfer(PEntries[I].Index);
  end;

begin
  Count := FMatchedRules.Size;
  if Count = 0 then Exit;
  A := PMatchedRule(FMatchedRules.Data);
  if FAllKeysFit and FKeysInOrder then
    { nothing is moved }
    for I := 0 to Count - 1 do Transfer(I)
  else if FAllKeysFit then
  begin
    if Count <= 8 then SortFew else SortMany;
  end
  else
    SortFallback;
  FMatchedRules.Clear;
  { the next list begins with no rule in it }
  FAllKeysFit := True;
  FKeysInOrder := True;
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
