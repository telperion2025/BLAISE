{ blink.rule_set - the rules of a style sheet, sorted so that those that may match
  an element are found quickly. After Chromium 150's third_party/blink/
  renderer/core/css/rule_set.*. (C) 1999-2003 Lars Knoll, (C) 2003-2013 Apple
  Inc., (C) 2006 Samuel Weinig, (C) 2006, 2007 Nicholas Shanks, (C) 2007 Alexey
  Proskuryakov, (C) 2007, 2008 Eric Seidel, (C) 2008, 2009 Torch Mobile Inc.,
  (c) 2011 Code Aurora Forum, (C) Research In Motion Limited 2011, (C) 2012
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later,
  see licences/lgpl-2.txt.

  What is different here:
  - Each rule knows its layer, @container and @scope, in place of lists of
    where in the sheet these begin.
  - Only the kinds of rules that Blink looks for by an id, a class, an
    attribute, a tag, a link, the root or a control's part have a place of
    their own.
  - No rule is only for visited links, as none is. Rules in @starting-style
    are left out, as there is nothing yet that moves from one to the other.
  - Which selectors ask about what, to know what to do when something changes,
    is not noted. }
unit blink.rule_set;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.script_wrappable, blink.vector, blink.hash_map, blink.atomic_string, blink.dom,
    blink.css_property_names,
  blink.css_selector, blink.rule_feature_set, blink.selector_filter, blink.container_query, blink.style_rule,
  blink.cascade_layer,
    blink.media_query_evaluator;

type
  { which properties count for a pseudo-element: those with this flag }
  TValidPropertyFilter = (kNoFilter, kCueFilter, kFirstLetterFilter, kFirstLineFilter, kMarkerFilter,
    kHighlightLegacyFilter, kHighlightFilter, kPageContextFilter);

  { one of Queries must be true, and all of Parent }
  TContainerCondition = class(TGarbageCollected)
  private
    FQueries: TContainerQueries;
    FParent: TContainerCondition;
  public
    constructor Create(const Queries: TContainerQueries; Parent: TContainerCondition);
    procedure Trace(Visitor: TVisitor); override;
    property Queries: TContainerQueries read FQueries;
    property Parent: TContainerCondition read FParent;
  end;

  { one selector of a rule }
  TRuleData = record
    Rule: TStyleRule;
    Selector: PCSSSelector;
    Specificity: LongWord;
    { in the sheet }
    Position: LongWord;
    { these are nil if the rule is in none }
    Layer: TCascadeLayer;
    Container: TContainerCondition;
    Scope: TStyleScope;
    ValidPropertyFilter: TValidPropertyFilter;
    { names that must be around the element }
    Around: TIdentifierHashes;
    { it matches all that is found under its key }
    IsCoveredByBucketing: Boolean;
  end;
  PRuleData = ^TRuleData;

  TRuleDataList = class(TGarbageCollected)
  public
    Rules: TVector<TRuleData>;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TRuleMap = THashMap<TAtomicString, TRuleDataList>;
  PRuleMap = ^TRuleMap;

  { a rule that is no style rule }
  TLayeredRule = record
    Rule: TStyleRuleBase;
    Layer: TCascadeLayer;
  end;
  TLayeredRules = TVector<TLayeredRule>;

  TRuleSet = class(TGarbageCollected)
  private
    { the names of tags and attributes are in small letters }
    FIdRules, FClassRules, FAttrRules, FTagRules, FUAShadowPseudoRules: TRuleMap;
    FLinkRules, FRootRules, FUniversalRules, FHostRules, FSlottedRules, FPartRules: TRuleDataList;
    FOtherRules: TLayeredRules;
    FRootLayer: TCascadeLayer;
    FFeatures: TRuleFeatureSet;
    FRuleCount: LongWord;
    procedure AddStyleRule(Rule: TStyleRule; Layer: TCascadeLayer; Container: TContainerCondition; Scope:
      TStyleScope);
    procedure AddRules(const Rules: TStyleRules; Medium: TMediaQueryEvaluator; Layer: TCascadeLayer; Container:
      TContainerCondition; Scope: TStyleScope; Owner: TElement);
    function SubLayer(Layer: TCascadeLayer; const Name: TLayerName): TCascadeLayer;
  public
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    { those whose @media is true, and of the sheets that it imports. Owner is the element that the sheet is in, or
      nil }
    procedure AddRulesFromSheet(Sheet: TStyleSheetContents; Medium: TMediaQueryEvaluator; Owner: TElement = nil;
      Layer: TCascadeLayer = nil);
    { may be nil; else all selectors are told to it. To be set before there are rules }
    property Features: TRuleFeatureSet read FFeatures write FFeatures;
    { of attributes, and of an element that is a link, or the root }
    property IdRules: TRuleMap read FIdRules;
    property ClassRules: TRuleMap read FClassRules;
    property AttrRules: TRuleMap read FAttrRules;
    property TagRules: TRuleMap read FTagRules;
    property UAShadowPseudoRules: TRuleMap read FUAShadowPseudoRules;
    { the same to look at, without the copy that a call of a method of a property makes }
    function IdRuleMap: PRuleMap; inline;
    function ClassRuleMap: PRuleMap; inline;
    function AttrRuleMap: PRuleMap; inline;
    function TagRuleMap: PRuleMap; inline;
    function UAShadowPseudoRuleMap: PRuleMap; inline;
    property LinkRules: TRuleDataList read FLinkRules;
    property RootRules: TRuleDataList read FRootRules;
    { of a style sheet in a shadow tree: for its host, and for what is in its slots; of any: for ::part() }
    property HostRules: TRuleDataList read FHostRules;
    property SlottedRules: TRuleDataList read FSlottedRules;
    property PartRules: TRuleDataList read FPartRules;
    { those that may match any }
    property UniversalRules: TRuleDataList read FUniversalRules;
    { @font-face, @property, @keyframes, @counter-style and their like }
    property OtherRules: TLayeredRules read FOtherRules;
    { nil if there are no layers }
    property RootLayer: TCascadeLayer read FRootLayer;
    property RuleCount: LongWord read FRuleCount;
  end;

  { The rules of many style sheets as if they were one, so that a class has to be looked up once for an element and not
    once for each sheet. Pages that are made of components can have hundreds of sheets, and most have nothing for the
    element. The original has a like thing, which it calls a superruleset. }
  TMergedRules = class(TGarbageCollected)
  public type
    { the lists of all sheets for one name are a chain: Next is the number of the next one, or -1 }
    TPlaced = record
      List: TRuleDataList;
      SheetIndex, Next: LongInt;
    end;
    PPlaced = ^TPlaced;
    { where the chain of a name begins }
    TChains = THashMap<TAtomicString, LongInt>;
    PChains = ^TChains;
  private
    FRuleSets: TVector<TRuleSet>;
    FPlaced: TVector<TPlaced>;
    procedure AddList(var First: LongInt; List: TRuleDataList; SheetIndex: LongInt);
    procedure AddMap(var Chains: TChains; Map: PRuleMap; SheetIndex: LongInt);
  public
    Ids, Classes, Attributes, Tags, UAShadowPseudos: TChains;
    { -1 if there are none }
    Links, Roots, Universals: LongInt;
    constructor Create(const RuleSets: TVector<TRuleSet>);
    procedure Trace(Visitor: TVisitor); override;
    function At(Number: LongInt): PPlaced; inline;
  end;

  { what counts in one shadow tree. It is among the parts of its root }
  TScopeRules = class(TScriptWrappable)
  public
    RuleSets: TVector<TRuleSet>;
    { may be nil }
    LayerMap: TCascadeLayerMap;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ nil if it has none }
function RulesOfScope(Root: TNode): TScopeRules;

implementation

uses blink.qualified_name, blink.string_functions;

{ --- TMergedRules }

procedure TMergedRules.AddList(var First: LongInt; List: TRuleDataList; SheetIndex: LongInt);
var
  Placed: TPlaced;
begin
  if (List = nil) or List.Rules.IsEmpty then Exit;
  Placed.List := List;
  Placed.SheetIndex := SheetIndex;
  Placed.Next := First;
  First := FPlaced.Size;
  FPlaced.PushBack(Placed);
end;

procedure TMergedRules.AddMap(var Chains: TChains; Map: PRuleMap; SheetIndex: LongInt);
var
  Entry: TRuleMap.PEntry;
begin
  for Entry in Map^ do AddList(Chains.Insert(Entry.Key, -1).StoredValue.Value, Entry.Value, SheetIndex);
end;

{ What matches is sorted afterwards, which is quick if it is nearly in order already. So the sheets are taken from the
  last to the first, as each goes to the front of its chain. }
constructor TMergedRules.Create(const RuleSets: TVector<TRuleSet>);
var
  I: LongInt;
  Rules: TRuleSet;
begin
  FRuleSets := RuleSets;
  Links := -1;
  Roots := -1;
  Universals := -1;
  for I := RuleSets.Size - 1 downto 0 do
  begin
    Rules := RuleSets.Peek(I)^;
    AddMap(Ids, Rules.IdRuleMap, I);
    AddMap(Classes, Rules.ClassRuleMap, I);
    AddMap(Attributes, Rules.AttrRuleMap, I);
    AddMap(Tags, Rules.TagRuleMap, I);
    AddMap(UAShadowPseudos, Rules.UAShadowPseudoRuleMap, I);
    AddList(Links, Rules.LinkRules, I);
    AddList(Roots, Rules.RootRules, I);
    AddList(Universals, Rules.UniversalRules, I);
  end;
end;

{ All lists belong to the sheets. }
procedure TMergedRules.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceVector<TRuleSet>(Visitor, FRuleSets);
end;

function TMergedRules.At(Number: LongInt): PPlaced;
begin
  Result := FPlaced.Peek(Number);
end;

{ --- TContainerCondition, TRuleDataList }

procedure TScopeRules.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  TraceVector<TRuleSet>(Visitor, RuleSets);
  Visitor.Trace(LayerMap);
end;

{ They are made by the style engine, and kept with the root of the shadow tree. }
function RulesOfScope(Root: TNode): TScopeRules;
begin
  Result := TScopeRules(Root.Parts['rules']);
end;

{ @container rules can stand in one another; Parent is the one around. }
constructor TContainerCondition.Create(const Queries: TContainerQueries; Parent: TContainerCondition);
begin
  FQueries := Queries;
  FParent := Parent;
end;

procedure TContainerCondition.Trace(Visitor: TVisitor);
var Query: TContainerQuery;
begin
  for Query in FQueries do Visitor.Trace(Query);
  Visitor.Trace(FParent);
end;

procedure TRuleDataList.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to Rules.Size - 1 do
    with Rules.Peek(I)^ do
    begin
      Visitor.Trace(Rule);
      Visitor.Trace(Layer);
      Visitor.Trace(Container);
      Visitor.Trace(Scope);
    end;
end;

{ --- where to look for a rule }

type
  TBucketingValues = record
    Id, ClassName, AttrName, TagName, UAShadowPseudo: TAtomicString;
    PseudoType: TPseudoType;
    IsOfHost, IsSlotted, IsPart: Boolean;
  end;

{ there comes nothing after it that could be of use }
function ShouldStopExtractingAtPseudoElement(PseudoType: TPseudoType): Boolean;
begin
  case PseudoType of
    kPseudoCue, kPseudoFirstLine, kPseudoSelection, kPseudoScrollbar, kPseudoScrollbarButton, kPseudoScrollbarCorner,
    kPseudoScrollbarThumb, kPseudoScrollbarTrack, kPseudoScrollbarTrackPiece, kPseudoSlotted, kPseudoPart,
    kPseudoResizer, kPseudoSearchText, kPseudoTargetText, kPseudoHighlight, kPseudoSpellingError,
    kPseudoGrammarError, kPseudoPlaceholder, kPseudoFileSelectorButton, kPseudoDetailsContent, kPseudoPermissionIcon,
    kPseudoPicker, kPseudoWebKitCustomElement, kPseudoBlinkInternalElement: Result := False;
  else Result := True;
  end;
end;

procedure ExtractBestBucketingValues(Component: PCSSSelector; Scope: TStyleScope; var Values: TBucketingValues);
  forward;

{ Notes what this simple selector asks for. With :is(.a) or a nested & it looks into the brackets too, if there is only
  one selector in there. }
function ExtractBucketingValues(Selector: PCSSSelector; Scope: TStyleScope; var Values: TBucketingValues): Boolean;

  procedure ExtractFrom(List: PCSSSelector; ListScope: TStyleScope);
  begin
    if (List <> nil) and TCSSSelectorList.IsSingleComplexSelector(List) then
      ExtractBucketingValues(List, ListScope, Values);
  end;

begin
  case Selector.Match of
    kId: Values.Id := Selector.Value;
    kClass: Values.ClassName := Selector.Value;
    kTag: Values.TagName := Selector.TagQName.LocalName;
    kPseudoElement, kPseudoClass, kPagePseudoClass:
      begin
        if (Selector.Match = kPseudoElement) and ShouldStopExtractingAtPseudoElement(Selector.PseudoType) then
          Exit(False);
        case Selector.PseudoType of
          kPseudoLink, kPseudoVisited, kPseudoWebkitAnyLink, kPseudoAnyLink, kPseudoRoot:
            Values.PseudoType := Selector.PseudoType;
          kPseudoWebKitCustomElement, kPseudoBlinkInternalElement: Values.UAShadowPseudo := Selector.Value;
          kPseudoPlaceholder: Values.UAShadowPseudo := TAtomicString.Create('placeholder');
          kPseudoDetailsContent: Values.UAShadowPseudo := TAtomicString.Create('details-content');
          kPseudoFileSelectorButton: Values.UAShadowPseudo := TAtomicString.Create('file-selector-button');
          kPseudoPermissionIcon: Values.UAShadowPseudo := TAtomicString.Create('permission-icon');
          kPseudoPicker: Values.UAShadowPseudo := TAtomicString.Create('picker');
          kPseudoHost, kPseudoHostContext: Values.IsOfHost := True;
          kPseudoSlotted: Values.IsSlotted := True;
          kPseudoPart: Values.IsPart := True;
          kPseudoIs, kPseudoWhere, kPseudoParent: ExtractFrom(Selector.SelectorListOrParent, Scope);
          kPseudoScope:
            if (Scope <> nil) and (Scope.From <> nil) then ExtractFrom(Scope.From.FirstSelector, Scope.Parent);
        end;
      end;
    kAttributeSet, kAttributeExact, kAttributeHyphen, kAttributeList, kAttributeContain, kAttributeBegin,
    kAttributeEnd: Values.AttrName := Selector.Attribute.LocalName;
  end;
  Result := True;
end;

{ Goes through the simple selectors that are about the element itself, as .a and .b in "p .a.b". }
procedure ExtractBestBucketingValues(Component: PCSSSelector; Scope: TStyleScope; var Values: TBucketingValues);
begin
  while (Component <> nil) and ExtractBucketingValues(Component, Scope, Values) and
    (Component.Relation = kSubSelector) do
    Component := Component.NextSimpleSelector;
end;

{ Only some properties count for ::first-line, ::marker, ::selection and others. }
function DetermineValidPropertyFilter(Selector: PCSSSelector): TValidPropertyFilter;
begin
  while Selector <> nil do
  begin
    if Selector.Match = kPseudoElement then
      case Selector.PseudoType of
        kPseudoCue: Exit(kCueFilter);
        kPseudoFirstLetter: Exit(kFirstLetterFilter);
        kPseudoFirstLine: Exit(kFirstLineFilter);
        kPseudoMarker: Exit(kMarkerFilter);
        kPseudoSelection, kPseudoTargetText, kPseudoGrammarError, kPseudoSpellingError, kPseudoHighlight,
        kPseudoSearchText: Exit(kHighlightFilter);
      end;
    Selector := Selector.NextSimpleSelector;
  end;
  Result := kNoFilter;
end;

{ --- TRuleSet }

{ The rules of one style sheet, sorted by what an element must have for them to fit. A page may have ten thousand rules,
  but an element only has one id, a few classes and a tag, and only the lists under these are gone through. }
function TRuleSet.IdRuleMap: PRuleMap;
begin
  Result := @FIdRules;
end;

function TRuleSet.ClassRuleMap: PRuleMap;
begin
  Result := @FClassRules;
end;

function TRuleSet.AttrRuleMap: PRuleMap;
begin
  Result := @FAttrRules;
end;

function TRuleSet.TagRuleMap: PRuleMap;
begin
  Result := @FTagRules;
end;

function TRuleSet.UAShadowPseudoRuleMap: PRuleMap;
begin
  Result := @FUAShadowPseudoRules;
end;

constructor TRuleSet.Create;
begin
  FLinkRules := TRuleDataList.Create;
  FRootRules := TRuleDataList.Create;
  FUniversalRules := TRuleDataList.Create;
  FHostRules := TRuleDataList.Create;
  FSlottedRules := TRuleDataList.Create;
  FPartRules := TRuleDataList.Create;
end;

procedure TRuleSet.Trace(Visitor: TVisitor);

  procedure TraceMap(const Map: TRuleMap);
  var Entry: TRuleMap.PEntry;
  begin
    for Entry in Map do Visitor.Trace(Entry.Value);
  end;

var I: SizeInt;
begin
  TraceMap(FIdRules);
  TraceMap(FClassRules);
  TraceMap(FAttrRules);
  TraceMap(FTagRules);
  TraceMap(FUAShadowPseudoRules);
  Visitor.Trace(FLinkRules);
  Visitor.Trace(FRootRules);
  Visitor.Trace(FUniversalRules);
  Visitor.Trace(FHostRules);
  Visitor.Trace(FSlottedRules);
  Visitor.Trace(FPartRules);
  Visitor.Trace(FRootLayer);
  Visitor.Trace(FFeatures);
  for I := 0 to FOtherRules.Size - 1 do
  begin
    Visitor.Trace(FOtherRules[I].Rule);
    Visitor.Trace(FOtherRules[I].Layer);
  end;
end;

{ Under the same key there may be many rules, which stay in the order of the style sheet. }
procedure AddTo(var Map: TRuleMap; const Key: TAtomicString; const Data: TRuleData);
var Added: TRuleMap.TAddResult;
begin
  Added := Map.Insert(Key, nil);
  if Added.IsNewEntry then Added.StoredValue.Value := TRuleDataList.Create;
  Added.StoredValue.Value.Rules.PushBack(Data);
end;

{ For names of tags and attributes. In HTML they are found whatever their case, and the checker looks more closely
  afterwards. }
function LowerCase(const Name: TAtomicString): TAtomicString;
begin
  Result := TAtomicString.Create(ToAsciiLowerString(UnicodeString(Name)));
end;

{ Each of the selectors between commas gets an entry of its own. }
procedure TRuleSet.AddStyleRule(Rule: TStyleRule; Layer: TCascadeLayer; Container: TContainerCondition; Scope:
  TStyleScope);
var
  Data: TRuleData;
  Values: TBucketingValues;
  IsAlone: Boolean;
begin
  if (Rule.Properties = nil) or (Rule.Properties.Count = 0) then Exit;
  Data.Rule := Rule;
  Data.Layer := Layer;
  Data.Container := Container;
  Data.Scope := Scope;
  Data.Selector := Rule.FirstSelector;
  while Data.Selector <> nil do
  begin
    Data.Specificity := Data.Selector.Specificity;
    if FFeatures <> nil then FFeatures.AddSelector(Data.Selector, Scope <> nil);
    Data.Position := FRuleCount;
    Inc(FRuleCount);
    Data.ValidPropertyFilter := DetermineValidPropertyFilter(Data.Selector);
    Values := Default(TBucketingValues);
    Values.PseudoType := kPseudoUnknown;
    ExtractBestBucketingValues(Data.Selector, Scope, Values);
    { For the filter: "nav .a" can only fit if there is a nav somewhere around. }
    Data.Around := CollectIdentifierHashes(Data.Selector);
    IsAlone := Data.Selector.IsLastInComplexSelector and (Scope = nil);
    Data.IsCoveredByBucketing := IsAlone and (Data.Selector.Match in [kId, kClass]);
    { The list is chosen that will be asked for by the fewest elements: an id is rarer than a class, and a class is
      rarer than a tag. }
    if Values.IsPart then FPartRules.Rules.PushBack(Data)
    else if Values.IsSlotted then FSlottedRules.Rules.PushBack(Data)
    else if Values.IsOfHost then FHostRules.Rules.PushBack(Data)
    else if not Values.UAShadowPseudo.IsEmpty then AddTo(FUAShadowPseudoRules, Values.UAShadowPseudo, Data)
    else if not Values.Id.IsEmpty then AddTo(FIdRules, Values.Id, Data)
    else if not Values.ClassName.IsEmpty then AddTo(FClassRules, Values.ClassName, Data)
    else if not Values.AttrName.IsEmpty then AddTo(FAttrRules, LowerCase(Values.AttrName), Data)
    else if Values.PseudoType = kPseudoRoot then FRootRules.Rules.PushBack(Data)
    else if Values.PseudoType <> kPseudoUnknown then FLinkRules.Rules.PushBack(Data)
    else if not Values.TagName.IsEmpty then AddTo(FTagRules, LowerCase(Values.TagName), Data)
    else
    begin
      Data.IsCoveredByBucketing := IsAlone and (Data.Selector.Match = kUniversalTag) and
        (Data.Selector.TagQName = AnyQName);
      FUniversalRules.Rules.PushBack(Data);
    end;
    Data.Selector := TCSSSelectorList.Next(Data.Selector);
  end;
end;

{ Layers are a tree: @layer a.b is b in a. They exist from the first time that they are named, and that order decides
  which one wins. }
function TRuleSet.SubLayer(Layer: TCascadeLayer; const Name: TLayerName): TCascadeLayer;
begin
  if FRootLayer = nil then FRootLayer := TCascadeLayer.Create(TAtomicString.Create(''));
  if Layer = nil then Layer := FRootLayer;
  Result := Layer.GetOrAddSubLayer(Name);
end;

{ Goes into the rules that hold others. What is in an @media or @supports that does not hold is left out here, so nobody
  has to ask about it again; if the window changes its size, all this is done once more. }
procedure TRuleSet.AddRules(const Rules: TStyleRules; Medium: TMediaQueryEvaluator; Layer: TCascadeLayer; Container:
  TContainerCondition; Scope: TStyleScope; Owner: TElement);
var
  Rule: TStyleRuleBase;
  Name: TLayerName;
  Other: TLayeredRule;
begin
  for Rule in Rules do
    if Rule is TStyleRule then
    begin
      AddStyleRule(TStyleRule(Rule), Layer, Container, Scope);
      AddRules(TStyleRule(Rule).ChildRules, Medium, Layer, Container, Scope, Owner);
    end
    else if Rule is TStyleRuleNestedDeclarations then
      AddStyleRule(TStyleRuleNestedDeclarations(Rule).InnerRule, Layer, Container, Scope)
    else if Rule is TStyleRuleMedia then
    begin
      if (TStyleRuleMedia(Rule).MediaQueries = nil) or Medium.Eval(TStyleRuleMedia(Rule).MediaQueries) then
        AddRules(TStyleRuleMedia(Rule).ChildRules, Medium, Layer, Container, Scope, Owner);
    end
    else if Rule is TStyleRuleSupports then
    begin
      if TStyleRuleSupports(Rule).ConditionIsSupported then
        AddRules(TStyleRuleSupports(Rule).ChildRules, Medium, Layer, Container, Scope, Owner);
    end
    else if Rule is TStyleRuleContainer then
      AddRules(TStyleRuleContainer(Rule).ChildRules, Medium, Layer,
        TContainerCondition.Create(TStyleRuleContainer(Rule).Queries, Container), Scope, Owner)
    else if Rule is TStyleRuleLayerBlock then
      AddRules(TStyleRuleLayerBlock(Rule).ChildRules, Medium, SubLayer(Layer, TStyleRuleLayerBlock(Rule).Name),
        Container, Scope, Owner)
    else if Rule is TStyleRuleLayerStatement then
      for Name in TStyleRuleLayerStatement(Rule).Names do SubLayer(Layer, Name)
    else if Rule is TStyleRuleScope then
      AddRules(TStyleRuleScope(Rule).ChildRules, Medium, Layer, Container,
        TStyleRuleScope(Rule).StyleScope.CopyWithParent(Scope, Owner), Owner)
    else if not ((Rule is TStyleRuleStartingStyle) or (Rule is TStyleRuleImport) or
      (Rule is TStyleRuleNamespace)) then
    begin
      Other.Rule := Rule;
      Other.Layer := Layer;
      FOtherRules.PushBack(Other);
    end;
end;

{ The rules of imported sheets come at the place of their @import, which is before all others. }
procedure TRuleSet.AddRulesFromSheet(Sheet: TStyleSheetContents; Medium: TMediaQueryEvaluator; Owner: TElement; Layer:
  TCascadeLayer);
var
  I: SizeInt;
  Import: TStyleRuleImport;
  ImportLayer: TCascadeLayer;
  One: TStyleRules;
begin
  SetLength(One, 1);
  for I := 0 to Sheet.RuleCount - 1 do
    if Sheet[I] is TStyleRuleImport then
    begin
      Import := TStyleRuleImport(Sheet[I]);
      if not Import.IsSupported or (Import.MediaQueries <> nil) and not Medium.Eval(Import.MediaQueries) then
        Continue;
      ImportLayer := Layer;
      { the layer is there even if the sheet is not }
      if Import.Layer <> nil then ImportLayer := SubLayer(Layer, Import.Layer);
      if Import.StyleSheet <> nil then AddRulesFromSheet(Import.StyleSheet, Medium, Owner, ImportLayer);
    end
    else
    begin
      One[0] := Sheet[I];
      AddRules(One, Medium, Layer, nil, nil, Owner);
    end;
end;

end.
