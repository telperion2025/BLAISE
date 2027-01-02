{ blink.style_resolver - the style of an element: finds all declarations that
  count for it, lets the cascade choose, and corrects what comes out. After
  Chromium 150's third_party/blink/renderer/core/css/resolver/
  style_resolver.*. Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto,
  2004-2011 Apple Inc., 2006 Alexey Proskuryakov, 2006 Samuel Weinig, 2007
  Alexey Proskuryakov and Nicholas Shanks, 2007-2008 Torch Mobile Inc., 2008
  Eric Seidel, 2011 Andreas Kling, 2012 Google Inc. All rights reserved. LGPL 2
  or later, see licences/lgpl-2.txt. Pascal version copyright (c) 2026
  telperion2025.

  What is different here:
  - Chromium keeps what the cascade has made from some declarations, and copies that for another element with the same
    ones. Here two elements can have the same style as one object, if they agree in all that it was made from.
  - Between shadow trees !important does not turn the order around, and there are no animations, no rules of the user,
    and no @position-try. }
unit blink.style_resolver;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses
  blink.heap, blink.vector, blink.qualified_name, blink.computed_style_constants, blink.css_property_names, blink.dom,
  blink.css_property_value_set,
  blink.selector_checker,
    blink.selector_filter,
  blink.cascade_layer, blink.rule_set, blink.element_rule_collector, blink.computed_style,
  blink.style_resolver_state, blink.style_cascade;

type
  { of the elements around the one that is asked for. Each may be nil }
  TStyleSurroundings = record
    { from which it inherits }
    ParentStyle: TComputedStyle;
    { the nearest that is not display: contents }
    LayoutParent: TElement;
    LayoutParentStyle: TComputedStyle;
    { of the document element }
    RootStyle: TComputedStyle;
  end;

  { Styles that elements can share, for example those of the items of a list: they have the same parent, or parents with
    one style, and the same rules are for them. Then the style of the first is that of all. It also saves work further
    down, as the children have the same parent style again.

    There is one place for each hash, and a newer style takes the place of an older one. All that a style is made from
    has to be compared, so whoever makes one from something else must set IsForThisElement of TStyleResolverState. }
  TStyleCache = class(TGarbageCollected)
  private const
    kPlaces = 4096;
  private type
    TEntry = record
      Hash: LongWord;
      Name: PQualifiedNameImpl;
      ParentStyle, LayoutParentStyle, RootStyle, Style: TComputedStyle;
      PseudoId: TPseudoId;
      IsLink, IsHidden: Boolean;
      { of an input element: its type, from 1 on. 0 for all others }
      InputType: Byte;
      PseudoElementStyles: TPseudoIdFlags;
      Matched: array of TMatchedProperties;
    end;
    PEntry = ^TEntry;
  private
    FEntries: array[0..kPlaces - 1] of TEntry;
  public
    procedure Trace(Visitor: TVisitor); override;
    { after a change of a style sheet or of the window }
    procedure Clear;
  end;

  { It is good for one walk through a document: what it holds may be collected after that }
  TStyleResolver = class
  private
    FSettings: PStyleSettings;
    FRuleSets: TVector<TRuleSet>;
    FLayerMap: TCascadeLayerMap;
    FMerged: TMergedRules;
    FCascade: TStyleCascade;
    FChecker: TSelectorChecker;
    FFilter: TSelectorFilter;
    FEvaluateContainerQuery: TEvaluateContainerQuery;
    { for which FCascade has the declarations, and how many there are without those of animations }
    FMatchedElement: TElement;
    FMatchedPseudoId: TPseudoId;
    FMatchedCount: SizeInt;
    FAnimated, FTransitioned: TCSSPropertyValueSet;
    FCache: TStyleCache;
    FIsHidden: Boolean;
    { what a style of Element is asked for with. False if it may not be shared }
    function KeyOf(Element: TElement; PseudoId: TPseudoId; const Surroundings: TStyleSurroundings;
      out Key: TStyleCache.TEntry): Boolean;
    function FindShared(var Key: TStyleCache.TEntry): TComputedStyle;
    procedure MatchUARules(Element: TElement; PseudoId: TPseudoId; Collector: TElementRuleCollector);
    procedure MatchPresentationalHints(Element: TElement; Collector: TElementRuleCollector);
    procedure MatchAuthorRules(Element: TElement; Collector: TElementRuleCollector);
    procedure MatchAll(Element: TElement; PseudoId: TPseudoId);
    procedure AddAnimated(Properties: TCSSPropertyValueSet; Origin: TCascadeOrigin);
  public
    { RuleSets and LayerMap are those of the page. LayerMap may be nil }
    constructor Create(Settings: PStyleSettings; const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap);
    destructor Destroy; override;
    function StyleForElement(Element: TElement; const Surroundings: TStyleSurroundings): TComputedStyle;
    { of a pseudo-element of Element, whose style is the ParentStyle in Surroundings. nil if there are no rules for
      it }
    function StyleForPseudoElement(Element: TElement; PseudoId: TPseudoId; const Surroundings: TStyleSurroundings):
      TComputedStyle;
    { The same with what animations and transitions say, of which each may be nil. If the last style was of the same
      element, its rules need not be found once more }
    function StyleWithAnimations(Element: TElement; PseudoId: TPseudoId; const Surroundings: TStyleSurroundings;
      Animated, Transitioned: TCSSPropertyValueSet): TComputedStyle;
    { of the last style: did an animation or a transition decide about ID? }
    function IsWonByAnimation(ID: TCSSPropertyID): Boolean;
    property EvaluateContainerQuery: TEvaluateContainerQuery read FEvaluateContainerQuery write
      FEvaluateContainerQuery;
    { nil, or all RuleSets in one, which has to stay longer than this }
    property Merged: TMergedRules read FMerged write FMerged;
    { nil, or where styles are kept for others }
    property Cache: TStyleCache read FCache write FCache;
    { are the elements that are asked for now within something that is not shown? }
    property IsHidden: Boolean read FIsHidden write FIsHidden;
  end;

implementation

uses
  blink.atomic_string, blink.string_functions, blink.text_direction, blink.css_value_keywords, blink.css_value,
  blink.css_color_value,
  blink.css_property_value, blink.css_parser_mode, blink.css_parser_context, blink.css_parser,
  blink.css_default_style_sheets, blink.element_language, blink.presentation_attributes,
  blink.style_adjuster, blink.shadow_elements, blink.shadow_part_styles, blink.html_srcset_parser,
  blink.embedded_content, blink.form_state;

{ a declaration of only one property }
function SingleDeclaration(ID: TCSSPropertyID; Value: TCSSValue): TCSSPropertyValueSet;
var Values: TCSSPropertyValues;
begin
  Values := Default(TCSSPropertyValues);
  Values.Add(ID, Value);
  Result := TCSSPropertyValueSet.Create(Values, kHTMLStandardMode);
end;

{ --- TStyleCache }

procedure TStyleCache.Trace(Visitor: TVisitor);
var
  I, J: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kPlaces - 1 do
  begin
    if FEntries[I].Style = nil then Continue;
    Visitor.Trace(FEntries[I].ParentStyle);
    Visitor.Trace(FEntries[I].LayoutParentStyle);
    Visitor.Trace(FEntries[I].RootStyle);
    Visitor.Trace(FEntries[I].Style);
    { they are compared by where they are, so nothing else may come to that place }
    for J := 0 to High(FEntries[I].Matched) do Visitor.Trace(FEntries[I].Matched[J].Properties);
  end;
end;

procedure TStyleCache.Clear;
var
  I: LongInt;
begin
  for I := 0 to kPlaces - 1 do
  begin
    FEntries[I].Style := nil;
    FEntries[I].Matched := nil;
  end;
end;

{ --- TStyleResolver }

{ It lives as long as styles are given to one document, or to one element that a script asks for. The filter in it is
  told about each element that the walk goes into, and rules out most rules with a space in them at once. }
constructor TStyleResolver.Create(Settings: PStyleSettings; const RuleSets: TVector<TRuleSet>; LayerMap:
  TCascadeLayerMap);
begin
  FSettings := Settings;
  FRuleSets := RuleSets;
  FLayerMap := LayerMap;
  FCascade := TStyleCascade.Create;
  FChecker := TSelectorChecker.Create;
  FFilter := TSelectorFilter.Create;
end;

destructor TStyleResolver.Destroy;
begin
  FFilter.Free;
  FChecker.Free;
  FCascade.Free;
  inherited;
end;

{ is it one of the buttons and such of a film or a sound? }
function IsInMediaControls(Element: TElement): Boolean;
begin
  while Element.IsInShadowTree do
  begin
    Element := Element.ShadowHost;
    if Element.HTMLTag in [kAudioTag, kVideoTag] then Exit(True);
  end;
  Result := False;
end;

{ The style sheets of the browser itself: they make a heading large and a table a table. }
procedure TStyleResolver.MatchUARules(Element: TElement; PseudoId: TPseudoId; Collector: TElementRuleCollector);
var Sheets: TVector<TRuleSet>;
begin
  if Element.IsHTMLElement then Sheets.PushBack(UserAgentRules(TUserAgentSheet.kHTMLSheet))
  else if Element.IsSVGElement then Sheets.PushBack(UserAgentRules(TUserAgentSheet.kSVGSheet))
  else if Element.IsMathMLElement then Sheets.PushBack(UserAgentRules(TUserAgentSheet.kMathMLSheet));
  if Element.GetDocument.InQuirksMode then Sheets.PushBack(UserAgentRules(TUserAgentSheet.kQuirksSheet));
  if PseudoId in [kPseudoIdMarker, kPseudoIdScrollMarker, kPseudoIdScrollButton..kPseudoIdScrollButtonBlockEnd] then
    Sheets.PushBack(UserAgentRules(TUserAgentSheet.kPseudoElementSheet));
  if Sheets.Size > 0 then
  begin
    Collector.CollectMatchingRules(Sheets, nil, nil);
    Collector.SortAndTransferMatchedRules(TCascadeOrigin.kUserAgent);
  end;
  if not IsInMediaControls(Element) then Exit;
  { these win against the others, however specific those are }
  Sheets.Clear;
  Sheets.PushBack(UserAgentRules(TUserAgentSheet.kMediaControlsSheet));
  Collector.CollectMatchingRules(Sheets, nil, nil);
  Collector.SortAndTransferMatchedRules(TCascadeOrigin.kUserAgent);
end;

{ Old attributes that say how something looks, such as width="100" or bgcolor. They win against the browser's own style
  sheets, and any rule of the page wins against them. }
procedure TStyleResolver.MatchPresentationalHints(Element: TElement; Collector: TElementRuleCollector);
var
  Word: TCSSValueID;
  Source: TElement;
begin
  Collector.AddElementStyleProperties(PresentationAttributeStyle(Element, FSettings.ParserContext),
    TCascadeOrigin.kAuthorPresentationalHint);
  Collector.AddElementStyleProperties(AdditionalPresentationAttributeStyle(Element),
    TCascadeOrigin.kAuthorPresentationalHint);
  if (Element.HTMLTag = kImgTag) and (Element.ParentElement <> nil) and
    (Element.ParentElement.HTMLTag = kPictureTag) and (FSettings.MediaEvaluator <> nil) then
  begin
    { In a picture element the size comes from the source that was chosen. }
    Source := SourceOfImage(Element, FSettings.ParserContext, FSettings.MediaEvaluator).Element;
    if Source <> nil then
      Collector.AddElementStyleProperties(SizeStyleOfSource(Source), TCascadeOrigin.kAuthorPresentationalHint);
  end;
  { dir="auto": the first letter that has a direction decides. }
  if Element.IsHTMLElement and HasDirectionAuto(Element) then
  begin
    if DirectionalityOf(Element) = TTextDirection.kLtr then Word := TCSSValueID.kLtr else Word := TCSSValueID.kRtl;
    Collector.AddElementStyleProperties(SingleDeclaration(TCSSPropertyID.kDirection,
      TCSSIdentifierValue.Create(Word)), TCascadeOrigin.kAuthorPresentationalHint);
  end;
end;

{  }
procedure TStyleResolver.MatchAuthorRules(Element: TElement; Collector: TElementRuleCollector);

  procedure CollectFrom(Root: TContainerNode; Kind: TShadowRules);
  var
    Rules: TScopeRules;
  begin
    if Root is TShadowRoot then
    begin
      Rules := RulesOfScope(Root);
      if Rules = nil then Exit;
      Collector.CollectShadowRules(Rules.RuleSets, Rules.LayerMap, Root, Kind);
    end
    else Collector.CollectShadowRules(FRuleSets, FLayerMap, Root, Kind);
    Collector.SortAndTransferMatchedRules(TCascadeOrigin.kAuthor);
  end;

var
  Slot: TElement;
  Root: TNode;
  Rules: TScopeRules;
begin
  if Element.ShadowRoot <> nil then CollectFrom(Element.ShadowRoot, TShadowRules.kHostRules);
  Slot := Element.AssignedSlot;
  { A slot may itself be put into the slot of another component; each of the trees on the way may have a say. }
  while Slot <> nil do
  begin
    CollectFrom(TContainerNode(Slot.TreeRoot), TShadowRules.kSlottedRules);
    Slot := Slot.AssignedSlot;
  end;
  { what is within a control belongs to where the control is }
  Root := Element.TreeRoot;
  while (Root is TShadowRoot) and (TShadowRoot(Root).Mode = TShadowRootMode.kUserAgentMode) do
    Root := TShadowRoot(Root).Host.TreeRoot;
  if Root is TShadowRoot then
  begin
    Rules := RulesOfScope(Root);
    if Rules <> nil then
      Collector.CollectMatchingRules(Rules.RuleSets, Rules.LayerMap, TContainerNode(Root));
  end
  else if FRuleSets.Size > 0 then 
    Collector.CollectMatchingRules(FRuleSets, FLayerMap, Element.GetDocument, FMerged);
  Collector.SortAndTransferMatchedRules(TCascadeOrigin.kAuthor);
  if (Root is TShadowRoot) and Element.HasAttribute(TQualifiedName(kPartAttr)) then
    { Names given by the attribute "part" can be reached from the trees around by ::part(). }
    while Root is TShadowRoot do
    begin
      Root := TShadowRoot(Root).Host.TreeRoot;
      CollectFrom(TContainerNode(Root), TShadowRules.kPartRules);
    end;
end;

const
  kKeptTexts = 256;

type
  { What was read from style attributes last. Lists often have the same one on each of their elements, which then can
    also share one style, see FindShared. }
  TKeptInlineStyles = class(TGarbageCollected)
  public
    Places: array[0..kKeptTexts - 1] of record
      Text: TAtomicString;
      Mode: TCSSParserMode;
      Style: TCSSPropertyValueSet;
    end;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  KeptInlineStyles: TPersistent<TKeptInlineStyles>;

procedure TKeptInlineStyles.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kKeptTexts - 1 do Visitor.Trace(Places[I].Style);
end;

{ The declarations of a style attribute. }
function InlineStyleOf(const Text: TAtomicString; Context: TCSSParserContext): TCSSPropertyValueSet;
var
  Place: LongInt;
begin
  if KeptInlineStyles.Obj = nil then KeptInlineStyles.Obj := TKeptInlineStyles.Create;
  {$push}{$Q-}{$R-}
  Place := LongWord(LongWord(PtrUInt(Pointer(Text.Text)) shr 4) * LongWord($9E3779B1)) shr 24;
  {$pop}
  with KeptInlineStyles.Obj do
    if (Places[Place].Text = Text) and (Places[Place].Mode = Context.Mode) and (Places[Place].Style <> nil) then
      Exit(Places[Place].Style);
  Result := ParseInlineStyle(Text, Context);
  { addresses in it are completed by the document }
  if Pos('(', Text.Text) > 0 then
    if (Pos('url', ToAsciiLowerString(Text.Text)) > 0) or (Pos('image', ToAsciiLowerString(Text.Text)) > 0) then Exit;
  KeptInlineStyles.Obj.Places[Place].Text := Text;
  KeptInlineStyles.Obj.Places[Place].Mode := Context.Mode;
  KeptInlineStyles.Obj.Places[Place].Style := Result;
end;

{ Finds all declarations that are for this element. Which of them win is only decided afterwards, by the cascade. }
procedure TStyleResolver.MatchAll(Element: TElement; PseudoId: TPseudoId);
var
  Collector: TElementRuleCollector;
  Context: TCSSParserContext;
  Inline_: TCSSPropertyValueSet;
  IsBefore: Boolean;
begin
  Inline_ := nil;
  if (PseudoId = kPseudoIdNone) and Element.HasAttribute(TQualifiedName(kStyleAttr)) then
  begin
    Context := FSettings.ParserContext;
    { what is not HTML knows no quirks }
    if not Element.IsHTMLElement then Context := Context.WithMode(kHTMLStandardMode);
    Inline_ := InlineStyleOf(Element.GetAttribute(TQualifiedName(kStyleAttr)), Context);
  end;
  Collector := TElementRuleCollector.Create(Element, PseudoId, FChecker, FFilter, FCascade.MatchResult);
  try
    Collector.EvaluateContainerQuery := FEvaluateContainerQuery;
    if (PseudoId = kPseudoIdNone) and (Element = Element.GetDocument.DocumentElement) then
      { The root begins with the color of the system, which is a light one if the page has asked for a dark scheme. }
      Collector.AddElementStyleProperties(SingleDeclaration(TCSSPropertyID.kColor, TCSSInitialColorValue.Create),
        TCascadeOrigin.kUserAgent);
    MatchUARules(Element, PseudoId, Collector);
    if PseudoId = kPseudoIdNone then MatchPresentationalHints(Element, Collector);
    { what the page says about a part with a name of its own counts more than what the browser wrote there }
    IsBefore := Element.IsInShadowTree and not Element.ShadowPseudoId.IsEmpty and
      (Element.ShadowPseudoId.Text[1] <> '-');
    if IsBefore then Collector.AddElementStyleProperties(Inline_, TCascadeOrigin.kAuthor, False, 0);
    MatchAuthorRules(Element, Collector);
    if not IsBefore then Collector.AddElementStyleProperties(Inline_, TCascadeOrigin.kAuthor, True);
  finally
    Collector.Free;
  end;
end;

{ An element is the simple case of a pseudo-element. }
function TStyleResolver.StyleForElement(Element: TElement; const Surroundings: TStyleSurroundings): TComputedStyle;
begin
  Result := StyleForPseudoElement(Element, kPseudoIdNone, Surroundings);
end;

{ For ::before and the like nil means that no rule is there for it, and then it does not exist. }
procedure TStyleResolver.AddAnimated(Properties: TCSSPropertyValueSet; Origin: TCascadeOrigin);
var
  Matched: TMatchedProperties;
begin
  if Properties = nil then Exit;
  Matched := Default(TMatchedProperties);
  Matched.Properties := Properties;
  Matched.Origin := Origin;
  FCascade.MatchResult.MatchedProperties.PushBack(Matched);
end;

function TStyleResolver.StyleWithAnimations(Element: TElement; PseudoId: TPseudoId; const Surroundings:
  TStyleSurroundings; Animated, Transitioned: TCSSPropertyValueSet): TComputedStyle;
begin
  FAnimated := Animated;
  FTransitioned := Transitioned;
  try
    Result := StyleForPseudoElement(Element, PseudoId, Surroundings);
  finally
    FAnimated := nil;
    FTransitioned := nil;
  end;
end;

function TStyleResolver.IsWonByAnimation(ID: TCSSPropertyID): Boolean;
begin
  Result := FCascade.OriginOf(ID) in [TCascadeOrigin.kAnimation, TCascadeOrigin.kTransition];
end;

{ Most elements look as their rules say. Controls also look at their type or their value, the first element is an
  exception in some ways, and the parts that controls consist of ask what they belong to.

  Of an input element, blink.style_adjuster and blink.shadow_part_styles ask for nothing but its type, so those of one
  type share, such as the check boxes of a long list. An exception is the one that shows a picture, as it may have to
  show a text instead. }
function TStyleResolver.KeyOf(Element: TElement; PseudoId: TPseudoId; const Surroundings: TStyleSurroundings;
  out Key: TStyleCache.TEntry): Boolean;
const
  kOwnWays = [kSelectTag, kOptionTag, kOptgroupTag, kTextareaTag, kImgTag, kVideoTag, kAudioTag, kMeterTag,
    kProgressTag, kHtmlTag, kBodyTag, kObjectTag, kEmbedTag, kIframeTag, kFrameTag];
var
  InputType: TInputType;
begin
  Result := (FCache <> nil) and (FAnimated = nil) and (FTransitioned = nil) and (Surroundings.ParentStyle <> nil) and
    not (Element.HTMLTag in kOwnWays) and not Element.IsMathMLElement and not (Element is TShadowPartElement);
  if not Result then Exit;
  Key.InputType := 0;
  if Element.HTMLTag = kInputTag then
  begin
    InputType := GetInputType(Element);
    if InputType = TInputType.kImage then Exit(False);
    Key.InputType := Ord(InputType) + 1;
  end;
  Key.Name := Element.TagQName.Impl;
  Key.ParentStyle := Surroundings.ParentStyle;
  Key.LayoutParentStyle := Surroundings.LayoutParentStyle;
  Key.RootStyle := Surroundings.RootStyle;
  Key.PseudoId := PseudoId;
  Key.IsLink := Element.IsLink;
  Key.IsHidden := FIsHidden;
  Key.PseudoElementStyles := FCascade.MatchResult.PseudoElementStyles;
end;

{ nil if there is none. Then Key has the hash with which it can be put there }
function TStyleResolver.FindShared(var Key: TStyleCache.TEntry): TComputedStyle;
var
  Matched: PMatchedProperties;
  Count, I: SizeInt;
  Entry: TStyleCache.PEntry;

  procedure Mix(Value: PtrUInt); inline;
  begin
    {$push}{$Q-}{$R-}
    Key.Hash := (Key.Hash xor LongWord(Value shr 4) xor LongWord(Value shr 36)) * 16777619;
    {$pop}
  end;

begin
  Result := nil;
  Count := FCascade.MatchResult.MatchedProperties.Size;
  Matched := PMatchedProperties(FCascade.MatchResult.MatchedProperties.Data);
  Key.Hash := 2166136261;
  Mix(PtrUInt(Pointer(Key.ParentStyle)));
  Mix(PtrUInt(Key.Name));
  Mix(Ord(Key.PseudoId) shl 4);
  Mix(Key.InputType shl 4);
  for I := 0 to Count - 1 do Mix(PtrUInt(Pointer(Matched[I].Properties)));
  Key.Hash := Key.Hash xor Key.Hash shr 15;
  Entry := @FCache.FEntries[Key.Hash mod TStyleCache.kPlaces];
  if (Entry.Style = nil) or (Entry.Hash <> Key.Hash) or (Entry.ParentStyle <> Key.ParentStyle) or
    (Entry.LayoutParentStyle <> Key.LayoutParentStyle) or (Entry.RootStyle <> Key.RootStyle) or
    (Entry.InputType <> Key.InputType) or
    (Entry.Name <> Key.Name) or (Entry.PseudoId <> Key.PseudoId) or (Entry.IsLink <> Key.IsLink) or
    (Entry.IsHidden <> Key.IsHidden) or (Length(Entry.Matched) <> Count) or
    (Entry.PseudoElementStyles <> Key.PseudoElementStyles) then Exit;
  for I := 0 to Count - 1 do
    if (Entry.Matched[I].Properties <> Matched[I].Properties) or (Entry.Matched[I].Origin <> Matched[I].Origin) or
      (Entry.Matched[I].LayerOrder <> Matched[I].LayerOrder) or
      (Entry.Matched[I].ValidPropertyFilter <> Matched[I].ValidPropertyFilter) or
      (Entry.Matched[I].IsInlineStyle <> Matched[I].IsInlineStyle) then Exit;
  Result := Entry.Style;
end;

function TStyleResolver.StyleForPseudoElement(Element: TElement; PseudoId: TPseudoId; const Surroundings:
  TStyleSurroundings): TComputedStyle;
var
  MayShare: Boolean;
  Key: TStyleCache.TEntry;
  I: SizeInt;
  State: TStyleResolverState;
  Parent, LayoutParent: TComputedStyle;
begin
  if PseudoId = kPseudoIdNone then
  begin
    Result := CustomStyleForPart(Element, FSettings.InitialStyle);
    if Result <> nil then Exit;
  end;
  if (FAnimated <> nil) or (FTransitioned <> nil) then
  begin
    { the rules are those of the last time, and only what animations say is new }
    if (FMatchedElement = Element) and (FMatchedPseudoId = PseudoId) then
      FCascade.Rewind(FMatchedCount)
    else
    begin
      FCascade.Reset;
      MatchAll(Element, PseudoId);
    end;
  end
  else
  begin
    FCascade.Reset;
    MatchAll(Element, PseudoId);
  end;
  FMatchedElement := Element;
  FMatchedPseudoId := PseudoId;
  FMatchedCount := FCascade.MatchResult.MatchedProperties.Size;
  AddAnimated(FAnimated, TCascadeOrigin.kAnimation);
  AddAnimated(FTransitioned, TCascadeOrigin.kTransition);
  if (PseudoId <> kPseudoIdNone) and (FCascade.MatchResult.MatchedProperties.Size = 0) then Exit(nil);
  MayShare := KeyOf(Element, PseudoId, Surroundings, Key);
  if MayShare then
  begin
    Result := FindShared(Key);
    if Result <> nil then Exit;
  end;
  Parent := Surroundings.ParentStyle;
  if Parent = nil then Parent := FSettings.InitialStyle;
  LayoutParent := Surroundings.LayoutParentStyle;
  if LayoutParent = nil then LayoutParent := FSettings.InitialStyle;
  { All that is inherited is there from the beginning; the declarations change what they are about. }
  Result := TComputedStyle.CreateInheriting(Parent, FSettings.InitialStyle);
  Result.SetStyleType(PseudoId);
  if (PseudoId = kPseudoIdNone) and Element.IsLink then
  begin
    Result.SetIsLink(True);
    Result.SetIsInsideLink(True);
  end;
  State := TStyleResolverState.Create(FSettings, Element, PseudoId, Parent, LayoutParent,
    Surroundings.RootStyle);
  try
    State.Style := Result;
    FCascade.Apply(State);
    Result.SetOriginalDisplay(Result.Display);
    { Some values depend on each other: what floats is a block, for example. }
    AdjustComputedStyle(State, Surroundings.LayoutParent);
    State.FinishFont;
    if PseudoId = kPseudoIdNone then AdjustStyleOfControl(Element, Result, FSettings.InitialStyle);
    Result.SetPseudoElementStyles(FCascade.MatchResult.PseudoElementStyles);
    { what quirks mode gives to a table }
    if (PseudoId = kPseudoIdNone) and (Element.HTMLTag = kBodyTag) then
      FSettings.LinkColors.Text := Result.CurrentColor;
    MayShare := MayShare and not State.IsForThisElement;
  finally
    State.Free;
  end;
  if not MayShare then Exit;
  Key.Style := Result;
  SetLength(Key.Matched, FMatchedCount);
  for I := 0 to FMatchedCount - 1 do Key.Matched[I] := FCascade.MatchResult.MatchedProperties.Peek(I)^;
  FCache.FEntries[Key.Hash mod TStyleCache.kPlaces] := Key;
end;

end.
