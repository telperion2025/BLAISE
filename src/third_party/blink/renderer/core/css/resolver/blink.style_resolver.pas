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
  - Each style is made anew: none is kept for another element that has the same
    declarations.
  - Between shadow trees !important does not turn the order around, and there are no animations, no rules of the user,
    and no @position-try. }
unit blink.style_resolver;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.vector, blink.computed_style_constants, blink.css_property_names, blink.dom, blink.css_property_value_set,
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

  { It is good for one walk through a document: what it holds may be collected after that }
  TStyleResolver = class
  private
    FSettings: PStyleSettings;
    FRuleSets: TVector<TRuleSet>;
    FLayerMap: TCascadeLayerMap;
    FCascade: TStyleCascade;
    FChecker: TSelectorChecker;
    FFilter: TSelectorFilter;
    FEvaluateContainerQuery: TEvaluateContainerQuery;
    { for which FCascade has the declarations, and how many there are without those of animations }
    FMatchedElement: TElement;
    FMatchedPseudoId: TPseudoId;
    FMatchedCount: SizeInt;
    FAnimated, FTransitioned: TCSSPropertyValueSet;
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
  end;

implementation

uses
  blink.text_direction, blink.css_value_keywords, blink.css_value, blink.css_color_value,
  blink.css_property_value, blink.css_parser_mode, blink.css_parser_context, blink.css_parser,
  blink.css_default_style_sheets, blink.qualified_name, blink.element_language, blink.presentation_attributes,
  blink.style_adjuster, blink.shadow_part_styles, blink.html_srcset_parser, blink.embedded_content;

{ a declaration of only one property }
function SingleDeclaration(ID: TCSSPropertyID; Value: TCSSValue): TCSSPropertyValueSet;
var Values: TCSSPropertyValues;
begin
  Values := Default(TCSSPropertyValues);
  Values.Add(ID, Value);
  Result := TCSSPropertyValueSet.Create(Values, kHTMLStandardMode);
end;

{ TStyleResolver }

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
  else if FRuleSets.Size > 0 then Collector.CollectMatchingRules(FRuleSets, FLayerMap, Element.GetDocument);
  Collector.SortAndTransferMatchedRules(TCascadeOrigin.kAuthor);
  if (Root is TShadowRoot) and Element.HasAttribute(TQualifiedName(kPartAttr)) then
    { Names given by the attribute "part" can be reached from the trees around by ::part(). }
    while Root is TShadowRoot do
    begin
      Root := TShadowRoot(Root).Host.TreeRoot;
      CollectFrom(TContainerNode(Root), TShadowRules.kPartRules);
    end;
end;

{ Finds all declarations that are for this element. Which of them win is only decided afterwards, by the cascade. }
procedure TStyleResolver.MatchAll(Element: TElement; PseudoId: TPseudoId);
var
  Collector: TElementRuleCollector;
  Context: TCSSParserContext;
  Text: UnicodeString;
  Inline_: TCSSPropertyValueSet;
  IsBefore: Boolean;
begin
  Inline_ := nil;
  if (PseudoId = kPseudoIdNone) and Element.HasAttribute(TQualifiedName(kStyleAttr)) then
  begin
    Text := UnicodeString(Element.GetAttribute(TQualifiedName(kStyleAttr)));
    Context := FSettings.ParserContext;
    { what is not HTML knows no quirks }
    if not Element.IsHTMLElement then Context := Context.WithMode(kHTMLStandardMode);
    Inline_ := ParseInlineStyle(Text, Context);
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

function TStyleResolver.StyleForPseudoElement(Element: TElement; PseudoId: TPseudoId; const Surroundings:
  TStyleSurroundings): TComputedStyle;
var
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
  finally
    State.Free;
  end;
end;

end.
