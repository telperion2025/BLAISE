{ blink.style_engine - finds the style sheets of a document, and gives each
  element its style. After Chromium 150's third_party/blink/renderer/core/css/
  style_engine.*, core/dom/style_element.* and core/html/link_style.*.
  Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2001 Dirk Mueller,
  2004-2010 Apple Inc., 2006 Alexey Proskuryakov, 2008-2009 Torch Mobile Inc.,
  2010 Nokia Corporation and/or its subsidiary(-ies). LGPL 2 or later, see
  licences/lgpl-2.txt. Pascal version copyright (c) 2026 Andrew Christison.

  What is different here:
  - It does all anew each time that it is asked, and nothing by itself.
  - A style sheet of a link comes from a function that the program gives, and
    so does a font. Fonts are loaded when the program asks for it, and then
    the styles have to be made anew. }
unit blink.style_engine;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.vector, blink.hash_map, blink.dom, blink.style_rule, blink.rule_feature_set,
    blink.rule_set, blink.cascade_layer,
  blink.media_values, blink.media_query_evaluator, blink.media_controls, blink.computed_style,
  blink.style_resolver_state, blink.computed_style_constants, blink.css_property_names, blink.css_value,
  blink.atomic_string,
  blink.css_font_selector, blink.counter_style, blink.style_resolver, blink.image_resource;

type
  { False if it cannot be had }
  TLoadStyleSheet = function(const Url: TGURL; out Text: UnicodeString): Boolean of object;

  TStyleEngine = class(TGarbageCollected)
  private type
    TStylesOfElements = THashMap<TElement, TComputedStyle>;
  private
    { those that the elements had before all of them get new ones }
    FOldStyles: TStylesOfElements;
    FDocument: TDocument;
    FBaseUrl, FGivenUrl: TGURL;
    FIsQuirky: Boolean;
    FMediaValues: TMediaValues;
    FMedium: TMediaQueryEvaluator;
    FSettings: TStyleSettings;
    FFontSelector: TCSSFontSelector;
    FCounterStyles: TCounterStyleMap;
    FRuleSets: TVector<TRuleSet>;
    { all of them in one; nil until somebody asks for it }
    FMergedRules: TMergedRules;
    FLayerMap: TCascadeLayerMap;
    { of the style sheets that have a title, only those with this one count }
    FPreferredTitle: UnicodeString;
    { how far each name in the selectors reaches; of a live page only }
    FFeatures: TRuleFeatureSet;
    FStyleCache: TStyleCache;
    { by its contents, the rules of each style sheet that scripts have given to shadow trees. Many share one }
    FSharedRules: THashMap<TStyleSheetContents, TRuleSet>;
    FOnLoadStyleSheet: TLoadStyleSheet;
    FMayHaveFocus: Boolean;
    FTakesSheetsOfNodes, FIsPicture: Boolean;
    FImages: TImageLoader;
    { by address: how long it is. Less than 0 if it is no sound }
    FDurations: THashMap<RawByteString, Double>;
    function NewSheet(const Url: TGURL): TStyleSheetContents;
    function Parse(const Text: UnicodeString; const Url: TGURL): TStyleSheetContents;
    procedure LoadImports(Sheet: TStyleSheetContents; const Above: TVector<UnicodeString>);
    procedure AddSheet(Sheet: TStyleSheetContents; Owner: TElement);
    procedure AddSheetOf(Element: TElement);
    procedure AddSheetOfInstruction(Instruction: TProcessingInstruction);
    procedure FindSheets(Node: TNode);
    function ReadScope(Scope: TContainerNode; out LayerMap: TCascadeLayerMap): TVector<TRuleSet>;
    { the rules of one shadow tree, and of all those that are within Root or belong to it }
    procedure ReadShadowScope(Shadow: TShadowRoot);
    procedure ReadShadowScopes(Root: TNode);
    procedure RegisterProperties;
    procedure FindFontFaces;
    procedure FindCounterStyles;
    procedure FindLinkColors;
    function IsBrokenImage(Element: TElement): Boolean;
    function DurationOf(const Url: TGURL): Double;
    function InfoOfMedia(Element: TElement): TMediaInfo;
    procedure RecalcTree(Resolver: TStyleResolver; Element: TElement; Surroundings: TStyleSurroundings;
      IsHidden, IncludingHidden: Boolean);
  public
    { Elements that the last recalculation has taken out of the flow, or put back into it. Whoever wants to know reads
      it right then: it is emptied at once, and keeps nothing alive }
    PlacedAnew: array of TElement;
    { BaseUrl is that of the document }
    constructor Create(Document: TDocument; const BaseUrl: TGURL; const Media: TMediaValuesData);
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
    { of an attribute. Spaces around it do not count }
    function CompleteUrl(const Text: UnicodeString): TGURL;
    { reads the style sheets of the page, in the order in which they are there }
    procedure UpdateActiveStyle;
    { gives a style to every element. What is within display: none gets one only if IncludingHidden }
    procedure RecalcStyle(IncludingHidden: Boolean = False);
    { The same, but only for what the changes noted in the document can have reached. False if nobody can tell, and then
      RecalcStyle must follow. The style sheets are still the same }
    function RecalcChanged: Boolean;
    { for more styles, such as those of pseudo-elements. It belongs to the caller, and no garbage may be collected
      while it is there }
    function NewResolver: TStyleResolver;
    { To be called before the elements lose their styles: transitions go from what an element had to what it gets }
    procedure KeepOldStyles;
    { once all have new ones }
    procedure DropOldStyles;
    { writes a computed value into a style that is in use }
    procedure ChangeStyle(Style: TComputedStyle; Element: TElement; PseudoId: TPseudoId; ID: TCSSPropertyID;
      Value: TCSSValue);
    { The @keyframes of this name for an element: those of its shadow tree, of the one that it is the host of, or of the
      page. nil if there are none }
    function FindKeyframes(const Name: TAtomicString; Element: TElement): TStyleRuleKeyframes;
    { what an img, input, object, embed or video shows. Broken if it has none. Density: how many of its pixels are
      one of CSS }
    function ImageOf(Element: TElement; out Density: Single): TImageResource; overload;
    function ImageOf(Element: TElement): TImageResource; overload;
    property Images: TImageLoader read FImages write FImages;
    property Medium: TMediaQueryEvaluator read FMedium;
    { the page is not in another one, so that something in it may have the focus }
    property MayHaveFocus: Boolean read FMayHaveFocus write FMayHaveFocus;
    { of a live page: the style sheets are those that its elements have loaded, and that scripts have changed }
    property TakesSheetsOfNodes: Boolean read FTakesSheetsOfNodes write FTakesSheetsOfNodes;
    { of a picture made with SVG, in which style sheets may move something }
    property IsPicture: Boolean read FIsPicture write FIsPicture;
    property Document: TDocument read FDocument;
    property BaseUrl: TGURL read FBaseUrl;
    { as it was created }
    property GivenUrl: TGURL read FGivenUrl;
    property IsQuirky: Boolean read FIsQuirky;
    property OnLoadStyleSheet: TLoadStyleSheet read FOnLoadStyleSheet write FOnLoadStyleSheet;
    { its Loader loads the fonts of the page }
    property FontSelector: TCSSFontSelector read FFontSelector;
    { with those of @counter-style }
    property CounterStyles: TCounterStyleMap read FCounterStyles;
    property Settings: TStyleSettings read FSettings;
    property MediaValues: TMediaValues read FMediaValues;
  end;

{ nil if it has none yet }
function StyleOf(Element: TElement): TComputedStyle; inline;

type
  { Base is the style of Element, or of its pseudo-element, as the rules say. Old is that of the last time, or nil. The
    result is what it has at this moment, which is Base itself if nothing in it is moving }
  TAnimateStyle = function(Engine: TStyleEngine; Resolver: TStyleResolver; Element: TElement; PseudoId: TPseudoId;
    Old, Base: TComputedStyle; const Surroundings: TStyleSurroundings): TComputedStyle;

var
  { where scripts run: the animations and transitions of the page }
  AnimateStyle: TAnimateStyle;
  { where scripts run: what an element that has loaded something shows in its controls. False if it does not know }
  InfoOfLiveMedia: function(Element: TElement; out Info: TMediaInfo): Boolean;
  { where scripts run: the picture that an img has now, and how many of its pixels are one of CSS. nil if it knows of
    none }
  LiveImageOf: function(Element: TElement; out Density: Single): TImageResource;

implementation

uses
  SysUtils, blink.form_state, blink.element_language, blink.text_encoding, blink.autofocus, base.strings.string_view,
  blink.string_functions, blink.string_view,
  blink.color, blink.qualified_name, blink.css_parser_mode, blink.css_parser_context, blink.css_parser,
  blink.media_query, blink.media_query_parser, blink.css_unparsed_values, blink.property_registration,
  blink.html_parser_idioms, blink.presentation_attributes, blink.style_color, blink.style_builder, blink.shadow_trees,
  blink.html_srcset_parser, blink.embedded_content, blink.css_value_keywords,
  blink.media_resource, blink.network_utils, blink.css_style_sheet, media.mpeg_audio;

function StyleOf(Element: TElement): TComputedStyle;
begin
  Result := TComputedStyle(Element.Style);
end;

{ TStyleEngine }

{ the page can say itself what its addresses begin with }
function BaseUrlOf(Document: TDocument; const Url: TGURL): TGURL;
var
  Element: TElement;
  Text: UnicodeString;
begin
  Result := Url;
  Element := NextElement(Document);
  while (Element <> nil) and not ((Element.HTMLTag = kBaseTag) and Element.HasAttribute(kHrefAttr)) do
    Element := NextElement(Element);
  if Element = nil then Exit;
  Text := StripLeadingAndTrailingHTMLSpaces(Element.GetAttribute(TQualifiedName(kHrefAttr)).Text);
  if Text = '' then Exit;
  Result := Url.Resolve(SV(Text));
  if Result.IsEmpty or Result.SchemeIs('data') or Result.SchemeIs('javascript') then Result := Url;
end;

{ Media are the size of the window and all the rest that media queries ask for. This object belongs to one document as
  long as that is shown, and is created once more when its base address or such media change. }
constructor TStyleEngine.Create(Document: TDocument; const BaseUrl: TGURL; const Media: TMediaValuesData);
var
  Data: TMediaValuesData;
  Mode: TCSSParserMode;
begin
  FDocument := Document;
  FMayHaveFocus := True;
  FGivenUrl := BaseUrl;
  FBaseUrl := BaseUrlOf(Document, BaseUrl);
  FIsQuirky := Document.InQuirksMode;
  Data := Media;
  Data.StrictMode := not Document.InQuirksMode;
  FMediaValues := TMediaValues.Create(Data);
  FMedium := TMediaQueryEvaluator.Create(FMediaValues);
  FSettings := TStyleSettings.Create(Document, Data.ViewportWidth, Data.ViewportHeight);
  FSettings.MediaEvaluator := FMedium;
  FImages := TImageLoader.Create;
  FStyleCache := TStyleCache.Create;
  FFontSelector := TCSSFontSelector.Create;
  FSettings.FontSelector := FFontSelector;
  if Document.InQuirksMode then Mode := kHTMLQuirksMode else Mode := kHTMLStandardMode;
  FSettings.ParserContext := TCSSParserContext.Create(Mode, not Document.IsXML, FBaseUrl);
  FSettings.ParserContext.Charset := UTF8Encode(Document.CharacterSet);
  { What an element would look like if no rule were there for it. }
  FSettings.InitialStyle := CreateInitialStyle(FSettings);
end;

destructor TStyleEngine.Destroy;
begin
  FMedium.Free;
  FMediaValues.Free;
  inherited;
end;

{ An address in the page is meant to begin where the page is, or where its base element says. The part after the
  question mark is written in the encoding of the page. }
function TStyleEngine.CompleteUrl(const Text: UnicodeString): TGURL;
begin
  Result := ResolveIn(FBaseUrl, StripLeadingAndTrailingHTMLSpaces(Text), UTF8Encode(FDocument.CharacterSet));
end;

{ FSettings is a record and does not trace itself, so its objects are named one by one. }
procedure TStyleEngine.Trace(Visitor: TVisitor);
var
  Shared: THashMap<TStyleSheetContents, TRuleSet>.PEntry;
  Entry: TStylesOfElements.PEntry;
begin
  for Entry in FOldStyles do
  begin
    Visitor.Trace(Entry.Key);
    Visitor.Trace(Entry.Value);
  end;
  Visitor.Trace(FDocument);
  Visitor.Trace(FImages);
  Visitor.Trace(FLayerMap);
  Visitor.Trace(FFeatures);
  Visitor.Trace(FFontSelector);
  Visitor.Trace(FCounterStyles);
  Visitor.Trace(FSettings.Document);
  Visitor.Trace(FSettings.Registry);
  Visitor.Trace(FSettings.ParserContext);
  Visitor.Trace(FSettings.InitialStyle);
  TraceVector<TRuleSet>(Visitor, FRuleSets);
  Visitor.Trace(FMergedRules);
  Visitor.Trace(FStyleCache);
  for Shared in FSharedRules do
  begin
    Visitor.Trace(Shared.Key);
    Visitor.Trace(Shared.Value);
  end;
end;

{ --- style sheets }

{ An empty style sheet whose addresses begin with its own, not with that of the page. }
function TStyleEngine.NewSheet(const Url: TGURL): TStyleSheetContents;
begin
  Result := TStyleSheetContents.Create(
    TCSSParserContext.Create(FSettings.ParserContext.Mode, not FDocument.IsXML, Url));
end;

{ Reads the text of a style sheet and, before its own rules can count, all that it imports. }
function TStyleEngine.Parse(const Text: UnicodeString; const Url: TGURL): TStyleSheetContents;
var Above: TVector<UnicodeString>;
begin
  Result := NewSheet(Url);
  ParseStyleSheet(Text, Result);
  Above.PushBack(UnicodeString(Url.Spec));
  LoadImports(Result, Above);
end;

{ Above: the addresses of the style sheets around it, which it may not import again }
procedure TStyleEngine.LoadImports(Sheet: TStyleSheetContents; const Above: TVector<UnicodeString>);
var
  I: SizeInt;
  Import: TStyleRuleImport;
  Url: TGURL;
  Text: UnicodeString;
  Below: TVector<UnicodeString>;
begin
  if not Assigned(FOnLoadStyleSheet) then Exit;
  for I := 0 to Sheet.RuleCount - 1 do
  begin
    if not (Sheet[I] is TStyleRuleImport) then Continue;
    Import := TStyleRuleImport(Sheet[I]);
    if not Import.IsSupported then Continue;
    Url := Sheet.Context.BaseUrl.Resolve(SV(Import.Href));
    if not Url.IsValid or (Above.Find(UnicodeString(Url.Spec)) >= 0) or not FOnLoadStyleSheet(Url, Text) then
      Continue;
    Import.StyleSheet := NewSheet(Url);
    ParseStyleSheet(Text, Import.StyleSheet);
    Below := Above;
    Below.PushBack(UnicodeString(Url.Spec));
    LoadImports(Import.StyleSheet, Below);
  end;
end;

{ Sorts the rules of a style sheet by id, class and tag, so that later each element is only compared with the few that
  could fit. Rules in an @media that does not fit now are left out here already. }
procedure TStyleEngine.AddSheet(Sheet: TStyleSheetContents; Owner: TElement);
var Rules: TRuleSet;
begin
  Rules := TRuleSet.Create;
  Rules.AddRulesFromSheet(Sheet, FMedium, Owner);
  FRuleSets.PushBack(Rules);
end;

{ Only for documents without scripts, such as those in the tests of layout. In a live page the elements style and link
  load their sheets themselves. }
procedure TStyleEngine.AddSheetOf(Element: TElement);

  function Value(const Name: TQualifiedName): UnicodeString;
  begin
    Result := UnicodeString(Element.GetAttribute(Name));
  end;

  { is it for another choice than the one that the page begins with? }
  function IsAlternate(const Title: UnicodeString): Boolean;
  begin
    if Title = '' then Exit(False);
    { The first title that is found is the choice that the page begins with. }
    if FPreferredTitle = '' then FPreferredTitle := Title;
    Result := Title <> FPreferredTitle;
  end;

  function MediaMatch: Boolean;
  begin
    Result := not Element.HasAttribute(TQualifiedName(kMediaAttr)) or
      FMedium.Eval(TMediaQueryParser.ParseMediaQuerySet(Value(TQualifiedName(kMediaAttr))));
  end;

  function HasWord(const Text, Wanted: UnicodeString): Boolean;
  begin
    Result := Pos(' ' + Wanted + ' ', ' ' + ToAsciiLowerString(SimplifyWhiteSpace(Text)) + ' ') > 0;
  end;

  function OwnText: UnicodeString;
  var Child: TNode;
  begin
    Result := '';
    Child := Element.FirstChild;
    while Child <> nil do
    begin
      if Child.IsTextNode then Result := Result + Child.NodeValue;
      Child := Child.NextSibling;
    end;
  end;

var
  Kind, Text: UnicodeString;
  Url: TGURL;
begin
  Kind := Value(TQualifiedName(kTypeAttr));
  if Element.HTMLTag = kLinkTag then
  begin
    if not HasWord(Value(TQualifiedName(kRelAttr)), 'stylesheet') or
      Element.HasAttribute(TQualifiedName(kDisabledAttr)) or (Value(TQualifiedName(kHrefAttr)) = '') or
      not Assigned(FOnLoadStyleSheet) then Exit;
    Kind := ToAsciiLowerString(StripLeadingAndTrailingHTMLSpaces(Kind));
    if (Kind <> '') and (Pos('text/css', Kind) <> 1) then Exit;
    Text := Value(TQualifiedName(kTitleAttr));
    if HasWord(Value(TQualifiedName(kRelAttr)), 'alternate') then
    begin
      if (Text = '') or (Text <> FPreferredTitle) then Exit;
    end
    else if IsAlternate(Text) then Exit;
    if not MediaMatch then Exit;
    Url := CompleteUrl(Value(TQualifiedName(kHrefAttr)));
    if Url.IsValid and FOnLoadStyleSheet(Url, Text) then AddSheet(Parse(Text, Url), Element);
  end
  else if (Element.HTMLTag = kStyleTag) or Element.IsSVGElement and (Element.TagQName.Impl.SVGTag = kSVGStyleTag) then
  begin
    if (Kind <> '') and (ToAsciiLowerString(Kind) <> 'text/css') then Exit;
    if Element.IsHTMLElement and IsAlternate(Value(TQualifiedName(kTitleAttr))) or not MediaMatch then Exit;
    AddSheet(Parse(OwnText, FBaseUrl), Element);
  end;
end;

{ <?xml-stylesheet href="..."?> }
procedure TStyleEngine.AddSheetOfInstruction(Instruction: TProcessingInstruction);

  { attributes are written as in a tag }
  function Value(const Name: UnicodeString): UnicodeString;
  var
    At, Finish: SizeInt;
    Data, Found: UnicodeString;
  begin
    Data := Instruction.Data;
    At := 1;
    repeat
      while (At <= Length(Data)) and IsHTMLSpace(Data[At]) do Inc(At);
      Finish := At;
      while (Finish <= Length(Data)) and (Data[Finish] <> '=') and not IsHTMLSpace(Data[Finish]) do Inc(Finish);
      Found := Copy(Data, At, Finish - At);
      At := Finish;
      while (At <= Length(Data)) and (IsHTMLSpace(Data[At]) or (Data[At] = '=')) do Inc(At);
      if (At > Length(Data)) or (Data[At] <> '"') and (Data[At] <> '''') then Exit('');
      Finish := At + 1;
      while (Finish <= Length(Data)) and (Data[Finish] <> Data[At]) do Inc(Finish);
      if Found = Name then
        Exit(UnicodeStringReplace(Copy(Data, At + 1, Finish - At - 1), '&amp;', '&', [rfReplaceAll]));
      At := Finish + 1;
    until False;
  end;

var
  Kind, Text, Title: UnicodeString;
  Url: TGURL;
begin
  if (Instruction.Target <> 'xml-stylesheet') or not Assigned(FOnLoadStyleSheet) then Exit;
  Kind := Value('type');
  if (Kind <> '') and (Kind <> 'text/css') then Exit;
  Title := Value('title');
  if Value('alternate') = 'yes' then
  begin
    if (Title = '') or (Title <> FPreferredTitle) then Exit;
  end
  else if Title <> '' then
  begin
    if FPreferredTitle = '' then FPreferredTitle := Title;
    if Title <> FPreferredTitle then Exit;
  end;
  if (Value('media') <> '') and not FMedium.Eval(TMediaQueryParser.ParseMediaQuerySet(Value('media'))) then Exit;
  Url := CompleteUrl(Value('href'));
  if Url.IsValid and FOnLoadStyleSheet(Url, Text) then AddSheet(Parse(Text, Url), nil);
end;

{ Goes through the tree in the order of the text, since of two equal rules the later one wins. }
procedure TStyleEngine.FindSheets(Node: TNode);
begin
  Node := Node.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      AddSheetOf(TElement(Node));
      FindSheets(Node);
    end
    else if (Node is TProcessingInstruction) and FDocument.IsXML and (Node.ParentNode = FDocument) then
      AddSheetOfInstruction(TProcessingInstruction(Node));
    Node := Node.NextSibling;
  end;
end;

{ @property and CSS.registerProperty(). Of those rules of one name the one in the highest layer counts, and then the last }
procedure TStyleEngine.RegisterProperties;
var
  Orders: TVector<Word>;
  Names: TVector<TAtomicString>;
  I, J, Place: SizeInt;
  Rule: TStyleRuleProperty;
  Data: TCSSVariableData;
  Order: Word;
  Registered: TPropertyRegistry.TMap.PEntry;
begin
  FSettings.Registry := TPropertyRegistry.Create;
  for I := 0 to FRuleSets.Size - 1 do
    for J := 0 to FRuleSets[I].OtherRules.Size - 1 do
    begin
      if not (FRuleSets[I].OtherRules[J].Rule is TStyleRuleProperty) then Continue;
      Rule := TStyleRuleProperty(FRuleSets[I].OtherRules[J].Rule);
      Order := kImplicitOuterLayerOrder;
      if FLayerMap <> nil then Order := FLayerMap.GetLayerOrder(FRuleSets[I].OtherRules[J].Layer);
      Place := Names.Find(Rule.Name);
      if Place >= 0 then
      begin
        if Order < Orders[Place] then Continue;
        Orders[Place] := Order;
      end
      else
      begin
        Names.PushBack(Rule.Name);
        Orders.PushBack(Order);
      end;
      Data := nil;
      if Rule.Initial <> nil then Data := TCSSVariableData.Create(Rule.Initial.CssText);
      FSettings.Registry.Declare(Rule.Name, TPropertyRegistration.Create(Rule.Syntax, Rule.Inherits_, Rule.Initial,
        Data));
    end;
  { those of scripts count more than any rule }
  if FDocument.ScriptProperties <> nil then
    for Registered in TPropertyRegistry(FDocument.ScriptProperties).Registrations do
      FSettings.Registry.Declare(Registered.Key, Registered.Value);
end;

{ @font-face }
procedure TStyleEngine.FindFontFaces;
var I, J: SizeInt; Order: Word;
begin
  FFontSelector.Clear;
  for I := 0 to FRuleSets.Size - 1 do
    for J := 0 to FRuleSets[I].OtherRules.Size - 1 do
    begin
      if not (FRuleSets[I].OtherRules[J].Rule is TStyleRuleFontFace) then Continue;
      Order := kImplicitOuterLayerOrder;
      if FLayerMap <> nil then Order := FLayerMap.GetLayerOrder(FRuleSets[I].OtherRules[J].Layer);
      FFontSelector.AddRule(TStyleRuleFontFace(FRuleSets[I].OtherRules[J].Rule), Order, FMediaValues);
    end;
  FFontSelector.AddAdded;
end;

{ @counter-style }
procedure TStyleEngine.FindCounterStyles;
var
  Orders: THashMap<TAtomicString, Word>;
  I, J: SizeInt;
  Order: Word;
  Rule: TStyleRuleCounterStyle;
begin
  FCounterStyles := TCounterStyleMap.Create(GetUACounterStyleMap);
  for I := 0 to FRuleSets.Size - 1 do
    for J := 0 to FRuleSets[I].OtherRules.Size - 1 do
    begin
      if not (FRuleSets[I].OtherRules[J].Rule is TStyleRuleCounterStyle) then Continue;
      Rule := TStyleRuleCounterStyle(FRuleSets[I].OtherRules[J].Rule);
      Order := kImplicitOuterLayerOrder;
      if FLayerMap <> nil then Order := FLayerMap.GetLayerOrder(FRuleSets[I].OtherRules[J].Layer);
      if Orders.Contains(Rule.Name) and (Orders.At(Rule.Name) > Order) then Continue;
      Orders.Set_(Rule.Name, Order);
      FCounterStyles.Add(Rule, FMediaValues);
    end;
  FCounterStyles.ResolveReferences;
end;

{ nil if there are no layers }
function LayerMapOf(const RuleSets: TVector<TRuleSet>): TCascadeLayerMap;
var
  Layers: TVector<TCascadeLayer>;
  I: SizeInt;
begin
  for I := 0 to RuleSets.Size - 1 do
    if RuleSets[I].RootLayer <> nil then Layers.PushBack(RuleSets[I].RootLayer);
  if Layers.Size > 0 then Result := TCascadeLayerMap.Create(Layers) else Result := nil;
end;

{ Every document and every shadow tree has its own style sheets, whose rules do not reach into the others. }
function TStyleEngine.ReadScope(Scope: TContainerNode; out LayerMap: TCascadeLayerMap): TVector<TRuleSet>;

  procedure Add(Sheet: TCSSStyleSheet);
  var
    Rules: TRuleSet;
    Owner: TElement;
  begin
    if (Sheet.Title <> '') and (FPreferredTitle = '') and not Sheet.IsAlternate then FPreferredTitle := Sheet.Title;
    if not Sheet.CanBeActivated(FPreferredTitle) then Exit;
    if (Sheet.MediaQueries <> nil) and not FMedium.Eval(Sheet.MediaQueries) then Exit;
    Owner := nil;
    if Sheet.OwnerNode is TElement then Owner := TElement(Sheet.OwnerNode);
    if (Owner = nil) and FSharedRules.Contains(Sheet.Contents) then
    begin
      Result.PushBack(FSharedRules.At(Sheet.Contents));
      Exit;
    end;
    Rules := TRuleSet.Create;
    Rules.Features := FFeatures;
    Result.PushBack(Rules);
    Rules.AddRulesFromSheet(Sheet.Contents, FMedium, Owner);
    { With an owner the same rules may mean something else, as @scope can begin there. }
    if Owner = nil then FSharedRules.Set_(Sheet.Contents, Rules);
  end;

var
  Sheet: TCSSStyleSheet;
begin
  Result.Clear;
  for Sheet in SheetsIn(Scope) do Add(Sheet);
  for Sheet in AdoptedSheetsOf(Scope) do
  begin
    Sheet.IsInUse := True;
    Add(Sheet);
  end;
  LayerMap := LayerMapOf(Result);
end;

{ Rules of a shadow tree are left at its root, where the resolver finds them once it comes to an element in there. The
  browser's own shadow trees, those of controls, have none. }
procedure TStyleEngine.ReadShadowScope(Shadow: TShadowRoot);
var
  Rules: TScopeRules;
begin
  Rules := TScopeRules.Create;
  Shadow.Parts['rules'] := Rules;
  Rules.RuleSets := ReadScope(Shadow, Rules.LayerMap);
end;

procedure TStyleEngine.ReadShadowScopes(Root: TNode);
var
  Node: TNode;
begin
  Node := Root;
  while Node <> nil do
  begin
    if Node.IsElementNode and (TElement(Node).AuthorShadowRoot <> nil) then
    begin
      ReadShadowScope(TElement(Node).AuthorShadowRoot);
      ReadShadowScopes(TElement(Node).AuthorShadowRoot);
    end;
    Node := NextNode(Node, Root);
  end;
end;

{ The first of two steps: which rules are there? To be called after style sheets have changed; RecalcStyle then works
  out what each element looks like. }
procedure TStyleEngine.UpdateActiveStyle;
begin
  FRuleSets.Clear;
  FMergedRules := nil;
  FSharedRules.Clear;
  FStyleCache.Clear;
  FFeatures := nil;
  if FTakesSheetsOfNodes then FFeatures := TRuleFeatureSet.Create;
  FLayerMap := nil;
  FPreferredTitle := '';
  if FTakesSheetsOfNodes then
  begin
    FRuleSets := ReadScope(FDocument, FLayerMap);
    ReadShadowScopes(FDocument);
  end
  else
  begin
    FindSheets(FDocument);
    FLayerMap := LayerMapOf(FRuleSets);
  end;
  RegisterProperties;
  FindFontFaces;
  FindCounterStyles;
end;

{ --- styles }

{ <body link=... alink=... vlink=...> }
procedure TStyleEngine.FindLinkColors;
var Body: TElement;

  function ColorOf(const Name: TQualifiedName; out Color: TColor): Boolean;
  begin
    Result := ParseLegacyColor(UnicodeString(Body.GetAttribute(Name)), Color);
  end;

var Color: TColor;
begin
  FSettings.LinkColors := Default(TTextLinkColors);
  Body := FDocument.Body;
  if (Body = nil) or (Body.HTMLTag <> kBodyTag) then Exit;
  if ColorOf(TQualifiedName(kLinkAttr), Color) then FSettings.LinkColors.Link := Color;
  if ColorOf(TQualifiedName(kVlinkAttr), Color) then FSettings.LinkColors.VisitedLink := Color;
  if ColorOf(TQualifiedName(kAlinkAttr), Color) then FSettings.LinkColors.ActiveLink := Color;
end;

function TStyleEngine.NewResolver: TStyleResolver;
const
  { with fewer sheets it is as quick to look into each }
  kEnoughSheets = 3;
begin
  if (FMergedRules = nil) and (FRuleSets.Size >= kEnoughSheets) then FMergedRules := TMergedRules.Create(FRuleSets);
  Result := TStyleResolver.Create(@FSettings, FRuleSets, FLayerMap);
  Result.Merged := FMergedRules;
  Result.Cache := FStyleCache;
end;

{ In a live page the picture that has been loaded; else the choice is made here, from srcset, sizes and the elements
  source around it. }
function TStyleEngine.ImageOf(Element: TElement; out Density: Single): TImageResource;
var
  Source: TImageSource;
  Url: UnicodeString;
begin
  Density := 1;
  if Element.HTMLTag = kImgTag then
  begin
    if Assigned(LiveImageOf) then
    begin
      Result := LiveImageOf(Element, Density);
      if Result <> nil then Exit;
    end;
    Source := SourceOfImage(Element, FSettings.ParserContext, FMedium);
    Density := Source.Candidate.Density;
    Url := Source.Candidate.Url;
  end
  else Url := EmbeddedUrl(Element);
  { without an address it is not the page itself }
  Url := StripLeadingAndTrailingHTMLSpaces(Url);
  if Url = '' then Result := FImages.Load(Default(TGURL)) else Result := FImages.Load(CompleteUrl(Url));
end;

function TStyleEngine.ImageOf(Element: TElement): TImageResource;
var Density: Single;
begin
  Result := ImageOf(Element, Density);
end;

{ An img without its picture shows the text of "alt" instead, for which it gets a shadow tree. }
function TStyleEngine.IsBrokenImage(Element: TElement): Boolean;
begin
  Result := ImageOf(Element).IsBroken;
end;

{ Reads the whole file to add up its frames; so the answer is kept. }
function TStyleEngine.DurationOf(const Url: TGURL): Double;
var
  Data: TBytes;
  IsThere: Boolean;
begin
  if FDurations.Contains(Url.Spec) then Exit(FDurations.At(Url.Spec));
  Data := nil;
  if Url.SchemeIs('data') then IsThere := ReadDataUrl(Url, Data)
  else IsThere := Assigned(FImages.OnLoadImage) and FImages.OnLoadImage(Url, Data);
  if not IsThere or not MpegAudioDuration(Data, Result) then Result := -1;
  FDurations.Insert(Url.Spec, Result);
end;

{ What the controls of audio and video show in a page without scripts: the first source that can be read counts. }
function TStyleEngine.InfoOfMedia(Element: TElement): TMediaInfo;
var
  Address: UnicodeString;
  Addresses: TVector<UnicodeString>;
  Url: TGURL;
  Duration: Double;
begin
  Result := NoMedia;
  if Assigned(InfoOfLiveMedia) and InfoOfLiveMedia(Element, Result) then Exit;
  Addresses := AddressesOfMedia(Element, FMedium);
  for Address in Addresses do
  begin
    Url := CompleteUrl(Address);
    if not Url.IsValid then Continue;
    if PreloadOf(Element) = TMediaPreload.kNone then
    begin
      Result.State := TMediaState.kNotLoaded;
      Exit;
    end;
    Duration := DurationOf(Url);
    if Duration < 0 then Continue;
    Result.State := TMediaState.kStopped;
    Result.HasAudio := True;
    Result.Duration := Duration;
    Exit;
  end;
end;

{ is nothing in it to be seen? In an svg there may be something in there that others ask for }
function HidesChildren(Element: TElement; Style: TComputedStyle): Boolean;
begin
  Result := (Style.Display = TDisplay.kNone) and not (Element.IsSVGElement and
    (Element.TagQName.Impl.SVGTag in [kSVGGTag, kSVGMarkerTag]));
end;

{ Whether the text and the children of an element are only that. In a few they are rules, or what a control shows, and
  with dir="auto" they decide about the direction of all around them. }
function CanChangeWithin(Element: TElement): Boolean;
begin
  if IsWithinAutoDirection(Element) then Exit(False);
  Result := not (Element.HTMLTag in [kStyleTag, kTextareaTag, kOptionTag, kOptgroupTag, kSelectTag, kDatalistTag,
    kDetailsTag, kObjectTag, kPictureTag, kVideoTag, kAudioTag, kFieldsetTag]) and
    not (Element.IsSVGElement and (Element.TagQName.Impl.SVGTag = kSVGStyleTag));
end;

{ Element and all in it, as it is shown: the children of a component stand in the slots that they are shown in. The
  style around it is there already. }
procedure TStyleEngine.RecalcTree(Resolver: TStyleResolver; Element: TElement; Surroundings: TStyleSurroundings;
  IsHidden, IncludingHidden: Boolean);
var
  Style, Old: TComputedStyle;
  Child: TNode;
begin
  Resolver.IsHidden := IsHidden;
  Style := Resolver.StyleForElement(Element, Surroundings);
  Style.SetIsEnsuredInDisplayNone(IsHidden);
  if (FTakesSheetsOfNodes or FIsPicture) and Assigned(AnimateStyle) then
  begin
    Old := StyleOf(Element);
    if (Old = nil) and (FOldStyles.Size > 0) and FOldStyles.Contains(Element) then Old := FOldStyles.At(Element);
    if (Old <> nil) and (Old.HasOutOfFlowPosition <> Style.HasOutOfFlowPosition) and not IsHidden then
      Insert(Element, PlacedAnew, Length(PlacedAnew));
    Style := AnimateStyle(Self, Resolver, Element, kPseudoIdNone, Old, Style, Surroundings);
    Style.SetIsEnsuredInDisplayNone(IsHidden);
  end;
  Element.Style := Style;
  Element.SetFlag(kNeedsBoxFlag);
  IsHidden := IsHidden or HidesChildren(Element, Style);
  if Surroundings.RootStyle = nil then Surroundings.RootStyle := Style;
  Surroundings.ParentStyle := Style;
  { With "display: contents" an element has no box. For its children the box around it is the parent, which decides
    for example whether they are flex items. }
  if Style.Display <> TDisplay.kContents then
  begin
    Surroundings.LayoutParent := Element;
    Surroundings.LayoutParentStyle := Style;
  end;
  Child := FlatFirstChild(Element);
  while Child <> nil do
  begin
    if Child.IsElementNode then
      if IncludingHidden or not IsHidden then
        RecalcTree(Resolver, TElement(Child), Surroundings, IsHidden, IncludingHidden)
      else TElement(Child).Style := nil;
    Child := FlatNextSibling(Child);
  end;
  if Element.ShadowRoot = nil then Exit;
  { what has no place in its shadow tree }
  Child := Element.FirstChild;
  while Child <> nil do
  begin
    if Child.IsElementNode and (Child.AssignedSlot = nil) then TElement(Child).Style := nil;
    Child := Child.NextSibling;
  end;
end;

{ The second step: a style for each element, from the root down, because many properties are taken over from the
  parent. }
procedure TStyleEngine.RecalcStyle(IncludingHidden: Boolean);
var
  Resolver: TStyleResolver;
begin
  if FDocument.DocumentElement = nil then Exit;
  FindLinkColors;
  { fonts may have come }
  FStyleCache.Clear;
  BuildShadowTrees(FDocument, IsBrokenImage, InfoOfMedia, FMediaValues.Data.Scripting <> TCSSValueID.kNone,
    FTakesSheetsOfNodes);
  Resolver := NewResolver;
  try
    RecalcTree(Resolver, FDocument.DocumentElement, Default(TStyleSurroundings), False, IncludingHidden);
    if FMayHaveFocus and (FDocument.FocusedElement = nil) then
    begin
      FDocument.FocusedElement := FindAutofocus(FDocument);
      { Now :focus fits for one element and all around it, and they must be looked at once more. }
      if FDocument.FocusedElement <> nil then
        RecalcTree(Resolver, FDocument.DocumentElement, Default(TStyleSurroundings), False, IncludingHidden);
    end;
  finally
    Resolver.Free;
  end;
end;

{ An element that has just come into the page had no style there, also if it was in it before. }
procedure ForgetNewcomers(Document: TDocument);
var
  Root, Node: TNode;
  I: SizeInt;
begin
  for I := 0 to Document.StyleChangeCount - 1 do
  begin
    if Document.StyleChanges[I].Kind <> kNodeInserted then Continue;
    Root := Document.StyleChanges[I].Other;
    Node := Root;
    while Node <> nil do
    begin
      if Node.IsElementNode then TElement(Node).Style := nil;
      Node := NextNodeInShadow(Node, Root);
    end;
  end;
end;

procedure TStyleEngine.KeepOldStyles;

  procedure Keep(Root: TNode);
  var
    Node: TNode;
  begin
    Node := Root;
    while Node <> nil do
    begin
      if Node.IsElementNode then
      begin
        if TElement(Node).Style <> nil then FOldStyles.Set_(TElement(Node), StyleOf(TElement(Node)));
        if TElement(Node).ShadowRoot <> nil then Keep(TElement(Node).ShadowRoot);
      end;
      Node := NextNode(Node, Root);
    end;
  end;

begin
  FOldStyles.Clear;
  ForgetNewcomers(FDocument);
  Keep(FDocument);
end;

procedure TStyleEngine.DropOldStyles;
begin
  FOldStyles.Clear;
end;

procedure TStyleEngine.ChangeStyle(Style: TComputedStyle; Element: TElement; PseudoId: TPseudoId; ID: TCSSPropertyID;
  Value: TCSSValue);
var
  State: TStyleResolverState;
begin
  State := TStyleResolverState.Create(@FSettings, Element, PseudoId, FSettings.InitialStyle, FSettings.InitialStyle,
    FSettings.InitialStyle);
  try
    State.Style := Style;
    ApplyProperty(ID, State, Value);
  finally
    State.Free;
  end;
end;

function TStyleEngine.FindKeyframes(const Name: TAtomicString; Element: TElement): TStyleRuleKeyframes;

  { of two with the same name the one in the stronger layer counts, and of these the last }
  function Find(const RuleSets: TVector<TRuleSet>; LayerMap: TCascadeLayerMap): TStyleRuleKeyframes;
  var
    I, J: SizeInt;
    Order, Best: Word;
    Rule: TStyleRuleBase;
  begin
    Result := nil;
    Best := 0;
    for I := 0 to RuleSets.Size - 1 do
      for J := 0 to RuleSets[I].OtherRules.Size - 1 do
      begin
        Rule := RuleSets[I].OtherRules[J].Rule;
        if not (Rule is TStyleRuleKeyframes) or (TStyleRuleKeyframes(Rule).Name <> Name) then Continue;
        Order := kImplicitOuterLayerOrder;
        if LayerMap <> nil then Order := LayerMap.GetLayerOrder(RuleSets[I].OtherRules[J].Layer);
        if (Result <> nil) and (Order < Best) then Continue;
        Best := Order;
        Result := TStyleRuleKeyframes(Rule);
      end;
  end;

  function FindIn(Root: TNode): TStyleRuleKeyframes;
  var
    Rules: TScopeRules;
  begin
    Result := nil;
    if not (Root is TShadowRoot) then Exit;
    Rules := TScopeRules(TShadowRoot(Root).Parts['rules']);
    if Rules <> nil then Result := Find(Rules.RuleSets, Rules.LayerMap);
  end;

var
  Root: TNode;
begin
  Result := nil;
  if Element.ShadowRoot <> nil then Result := FindIn(Element.ShadowRoot);
  Root := Element;
  while (Result = nil) and (Root <> nil) do
  begin
    while Root.ParentNode <> nil do Root := Root.ParentNode;
    if not (Root is TShadowRoot) then Break;
    Result := FindIn(Root);
    Root := TShadowRoot(Root).Host;
  end;
  if Result = nil then Result := Find(FRuleSets, FLayerMap);
end;

{ --- after a change }

{ Attributes that matter only for selectors, and for attr() of the element itself. Others, such as dir or type, can mean
  something for elements elsewhere. OfState says that the attribute also decides about a pseudo-class of the element,
  such as :link or :disabled. AreFormsPlain: no rule asks whether a control is valid, which its form would know too. }
function IsPlainAttribute(Element: TElement; const Name: TQualifiedName; AreFormsPlain: Boolean;
  out OfState: Boolean): Boolean;
var
  Text: UnicodeString;
begin
  OfState := False;
  Text := Name.LocalName.Text;
  if (Copy(Text, 1, 5) = 'data-') or (Copy(Text, 1, 5) = 'aria-') or (Text = 'style') or (Text = 'class') or
    (Text = 'id') or (Text = 'title') or (Text = 'role') or (Text = 'hidden') or (Text = 'tabindex') then Exit(True);
  { with an address it is a link }
  if Text = 'href' then
  begin
    OfState := True;
    Exit((Element.HTMLTag in [kATag, kAreaTag]) or Element.IsSVGElement);
  end;
  case Element.HTMLTag of
    { a picture, or the shape of one }
    kImgTag:
      Exit((Text = 'src') or (Text = 'srcset') or (Text = 'alt') or (Text = 'width') or (Text = 'height'));
    { the element itself is all that shows them. Without a value a progress bar is :indeterminate }
    kProgressTag:
    begin
      OfState := True;
      Exit((Text = 'value') or (Text = 'max'));
    end;
    kCanvasTag: Exit((Text = 'width') or (Text = 'height'));
    kIframeTag: Exit((Text = 'src') or (Text = 'width') or (Text = 'height') or (Text = 'name'));
    kInputTag, kTextareaTag, kSelectTag, kButtonTag:
    begin
      OfState := True;
      Exit(AreFormsPlain and ((Text = 'disabled') or (Text = 'readonly') or (Text = 'placeholder') or
        (Text = 'autocomplete') or (Text = 'maxlength')));
    end;
  end;
  Result := Element.IsSVGElement and (Element.TagQName.Impl.SVGTag <> kSVGStyleTag) and
    not ((Text = 'lang') or (Text = 'xml:lang') or (Text = 'part') or (Text = 'slot') or (Text = 'media'));
end;

{ False if something in here means more than its own style: it brings rules, or decides what others show. }
function IsPlainTree(Root: TNode; AreFormsPlain: Boolean): Boolean;
const
  kOthers = [kStyleTag, kLinkTag, kBaseTag, kMetaTag, kObjectTag, kBodyTag, kHtmlTag, kFrameTag,
    kFramesetTag];
  { These know their form, and it knows them. }
  kOfForms = [kFormTag, kFieldsetTag, kInputTag, kTextareaTag, kSelectTag, kOptionTag, kOptgroupTag, kButtonTag,
    kLabelTag, kOutputTag];
var
  Node: TNode;
  Element: TElement;
begin
  { the first one in a fieldset is not disabled together with it; the first one in a <details> is what stays to be seen }
  if (Root is TElement) and (TElement(Root).HTMLTag in [kLegendTag, kSummaryTag]) then Exit(False);
  Node := Root;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Element := TElement(Node);
      if (Element.HTMLTag in kOthers) or Element.HasAttribute(kAutofocusAttr) or
        Element.IsSVGElement and (Element.TagQName.Impl.SVGTag = kSVGStyleTag) then Exit(False);
      if (Element.HTMLTag in kOfForms) and not AreFormsPlain then Exit(False);
      { it can take the choice away from others of its name }
      if (Element.HTMLTag = kInputTag) and (GetInputType(Element) = kRadio) then Exit(False);
    end;
    Node := NextNode(Node, Root);
  end;
  Result := True;
end;

{ What has changed since the styles were worked out is known one by one. So only those elements get a new one whose
  style can depend on it. False if that may be all of them; then nothing has been done. }
function TStyleEngine.RecalcChanged: Boolean;
var
  Changed: array of TElement;
  Count: SizeInt;
  Reach: TReach;
  Resolver: TStyleResolver;
  Element: TElement;
  I: SizeInt;

  procedure Add(Element: TElement);
  begin
    if Element.GetFlag(kNeedsStyleFlag) then Exit;
    Element.SetFlag(kNeedsStyleFlag);
    if Count = Length(Changed) then SetLength(Changed, Count * 2 + 16);
    Changed[Count] := Element;
    Inc(Count);
  end;

  { False if it is more than elements in one parent }
  function AddAround(Element: TElement; Reach: TReach): Boolean;
  begin
    Result := Reach <> TReach.kPage;
    case Reach of
      TReach.kElement: Add(Element);
      TReach.kSiblings:
        if Element.ParentNode is TElement then Add(TElement(Element.ParentNode))
        else if Element.ParentNode is TShadowRoot then Add(TShadowRoot(Element.ParentNode).Host)
        else Result := False;
    end;
  end;

  { does no rule ask for :invalid and the like? }
  function AreFormsPlain: Boolean;
  begin
    Result := (FFeatures.ReachOfState(TStateKind.kValidityState, False) = TReach.kNothing) and
      (FFeatures.ReachOfState(TStateKind.kValidityState, True) = TReach.kNothing);
  end;

  { Something in Parent has changed that :has() asks for. So all those get new styles that were asked for :has() and can
    have found it: everything around it, and what stands beside that. OfInner, OfFollowing: for :has(p), for :has(+ p) }
  function AddAsked(Parent: TNode; OfInner, OfFollowing: Boolean): Boolean;
  var
    Child: TNode;
  begin
    Result := True;
    while Result and (Parent <> nil) do
    begin
      if OfFollowing and Parent.GetFlag(kChildAskedForFollowingFlag) then
      begin
        Child := Parent.FirstChild;
        while Result and (Child <> nil) do
        begin
          if Child.GetFlag(kAskedForFollowingFlag) then Result := AddAround(TElement(Child), FFeatures.ReachOfHas);
          Child := Child.NextSibling;
        end;
      end;
      if OfInner and Result and Parent.GetFlag(kAskedForHasFlag) then
        Result := AddAround(TElement(Parent), FFeatures.ReachOfHas);
      if Parent is TShadowRoot then Parent := TShadowRoot(Parent).Host else Parent := Parent.ParentNode;
    end;
  end;

  function OfAttribute(const Change: TStyleChange): Boolean;
  var
    Element: TElement;
    Reach: TReach;
    Name: TAtomicString;
    HasState: Boolean;

    procedure AtLeast(Other: TReach);
    begin
      if Other > Reach then Reach := Other;
    end;

    procedure LookAt(InHas: Boolean);
    begin
      Reach := FFeatures.ReachOfAttribute(Name, InHas);
      if Name.Text = 'class' then AtLeast(FFeatures.ReachOfClasses(Change.Old, Change.New, InHas))
      else if Name.Text = 'id' then
      begin
        AtLeast(FFeatures.ReachOfId(Change.Old, InHas));
        AtLeast(FFeatures.ReachOfId(Change.New, InHas));
      end;
      if HasState then AtLeast(FFeatures.ReachOfState(TStateKind.kOtherState, InHas));
    end;

  begin
    Element := TElement(Change.Node);
    if not IsPlainAttribute(Element, Change.Name, AreFormsPlain, HasState) then Exit(False);
    Name := Change.Name.LocalName;
    LookAt(True);
    if (Reach <> TReach.kNothing) and not AddAsked(Element.ParentNode, True, True) then Exit(False);
    LookAt(False);
    { also for attr(), and what the attribute itself says of the style }
    if Name.Text <> 'class' then AtLeast(TReach.kElement);
    Result := AddAround(Element, Reach);
  end;

  { is there anything in the tree that comes or goes that a :has() asks for? }
  function MattersForHas(Root: TNode): Boolean;
  var
    Node: TNode;
  begin
    Node := Root;
    while Node <> nil do
    begin
      if Node.IsElementNode and FFeatures.MattersForHas(TElement(Node)) then Exit(True);
      Node := NextNode(Node, Root);
    end;
    Result := False;
  end;

  { a pseudo-class may have another answer for Node }
  function OfState(Node: TNode; Kind: TStateKind): Boolean;
  var
    Reach: TReach;
  begin
    if (FFeatures.ReachOfState(Kind, True) <> TReach.kNothing) and not AddAsked(Node.ParentNode, True, True) then
      Exit(False);
    Reach := FFeatures.ReachOfState(Kind, False);
    if Reach = TReach.kNothing then Reach := TReach.kElement;
    Result := AddAround(TElement(Node), Reach);
  end;

  { of the text in Parent, or of its children }
  function OfEmptiness(Parent: TElement): Boolean;
  begin
    Result := not Parent.GetFlag(kAffectedByEmptyFlag) or OfState(Parent, TStateKind.kEmptyState);
  end;

  function OfChildren(const Change: TStyleChange): Boolean;
  var
    Parent: TElement;
    IsAsked: Boolean;
  begin
    if Change.Node is TElement then Parent := TElement(Change.Node)
    { that of a shadow tree itself }
    else if (Change.Node is TShadowRoot) and (TShadowRoot(Change.Node).Host.AuthorShadowRoot = Change.Node) then
      Parent := TShadowRoot(Change.Node).Host
    else Exit(False);
    { The parent shows something of its children itself. }
    if not IsPlainTree(Change.Other, AreFormsPlain) or not CanChangeWithin(Parent) then Exit(False);
    { shadow trees that have come with it }
    if (Change.Kind = kNodeInserted) and Change.Other.IsConnected then ReadShadowScopes(Change.Other);
    { :has(p) or :has(+ p) somewhere further out may ask for something that has come or gone }
    IsAsked := Change.Other.IsElementNode and MattersForHas(Change.Other);
    if Change.Other.IsElementNode and not AddAsked(Change.Node, IsAsked or FFeatures.AsksForAny(False),
      IsAsked or FFeatures.AsksForAny(True)) then Exit(False);
    if not OfEmptiness(Parent) then Exit(False);
    { the children are shown in other places, or not at all }
    if (Change.Node = Parent) and (Parent.AuthorShadowRoot <> nil) then Add(Parent)
    else if Change.Other.IsElementNode and Change.Node.GetFlag(kChildrenAffectedBySiblingsFlag) then Add(Parent)
    else if (Change.Kind = kNodeInserted) and (Change.Other is TElement) and Change.Other.IsConnected then
      Add(TElement(Change.Other));
    Result := True;
  end;

  { The box of the element is not right any more, and those around it have to be laid out again. They are found by both
    trees, as something may be shown elsewhere than it stands. }
  procedure NoteBox(Node: TNode);
  var
    Around: TNode;
  begin
    Node.SetFlag(kNeedsBoxFlag);
    Around := Node;
    while Around <> nil do
    begin
      Around.SetFlag(kNeedsBoxWithinFlag);
      if Around is TShadowRoot then Around := TShadowRoot(Around).Host else Around := Around.ParentNode;
    end;
    if not (Node is TElement) then Exit;
    Around := FlatParentElement(TElement(Node));
    while Around <> nil do
    begin
      Around.SetFlag(kNeedsBoxWithinFlag);
      Around := FlatParentElement(TElement(Around));
    end;
  end;

  { the style sheets in the shadow tree of an element, or what is in its slots }
  function OfShadow(Host: TElement; SheetsToo: Boolean): Boolean;
  begin
    Result := Host.AuthorShadowRoot <> nil;
    if not Result then Exit;
    if SheetsToo then ReadShadowScope(Host.AuthorShadowRoot);
    Add(Host);
  end;

  { what is in it is another text, or there are other children }
  procedure NoteContent(const Change: TStyleChange);
  begin
    if not Change.Node.IsConnected then Exit;
    if Change.Kind in [kNodeInserted, kNodeRemoved] then NoteBox(Change.Node)
    else if (Change.Kind = kTextChanged) and (Change.Node.ParentNode <> nil) then NoteBox(Change.Node.ParentNode);
  end;

  function IsKnown(const Change: TStyleChange): Boolean;
  begin
    { What has gone since does not matter any more; that it went is a change of its own. }
    if not Change.Node.IsConnected then Exit(True);
    case Change.Kind of
      kAttributeChanged: Result := OfAttribute(Change);
      kNodeInserted, kNodeRemoved: Result := OfChildren(Change);
      kTextChanged:
        Result := (Change.Node.ParentNode is TElement) and CanChangeWithin(TElement(Change.Node.ParentNode)) and
          OfEmptiness(TElement(Change.Node.ParentNode));
      kHoverChanged: Result := OfState(Change.Node, TStateKind.kHoverState);
      kActiveChanged: Result := OfState(Change.Node, TStateKind.kActiveState);
      kFocusChanged: Result := OfState(Change.Node, TStateKind.kFocusState);
      { Whether it is valid counts for the form as well. }
      kValueChanged: Result := AreFormsPlain and OfState(Change.Node, TStateKind.kOtherState);
      kContentChanged, kAnimationChanged: Result := AddAround(TElement(Change.Node), TReach.kElement);
      kSlotsChanged, kShadowSheetsChanged:
        Result := OfShadow(TElement(Change.Node), Change.Kind = kShadowSheetsChanged);
    end;
  end;

  { is something around it on the list too? Then it gets its style together with that }
  function IsWithinOther(Element: TElement): Boolean;
  begin
    repeat
      Element := FlatParentElement(Element);
    until (Element = nil) or Element.GetFlag(kNeedsStyleFlag);
    Result := Element <> nil;
  end;

  procedure Recalc(Element: TElement);
  var
    Around: TStyleSurroundings;
    Parent: TElement;
    Style: TComputedStyle;
    IsHidden: Boolean;
  begin
    Parent := FlatParentElement(Element);
    { It is not shown anywhere, as a component has no place for it. }
    if (Parent = nil) or (Parent.Style = nil) then
    begin
      Element.Style := nil;
      Exit;
    end;
    BuildShadowTrees(FDocument, IsBrokenImage, InfoOfMedia, FMediaValues.Data.Scripting <> TCSSValueID.kNone,
      FTakesSheetsOfNodes, Element);
    Style := StyleOf(Parent);
    Around := Default(TStyleSurroundings);
    Around.RootStyle := StyleOf(FDocument.DocumentElement);
    Around.ParentStyle := Style;
    IsHidden := Style.IsEnsuredInDisplayNone or HidesChildren(Parent, Style);
    while (Parent <> nil) and (StyleOf(Parent).Display = TDisplay.kContents) do Parent := FlatParentElement(Parent);
    if Parent <> nil then
    begin
      Around.LayoutParent := Parent;
      Around.LayoutParentStyle := StyleOf(Parent);
    end;
    RecalcTree(Resolver, Element, Around, IsHidden, True);
  end;

begin
  Changed := nil;
  Count := 0;
  Result := (FFeatures <> nil) and (FDocument.DocumentElement <> nil) and (FDocument.DocumentElement.Style <> nil);
  if Result then ForgetNewcomers(FDocument);
  I := 0;
  while Result and (I < FDocument.StyleChangeCount) do
  begin
    Result := IsKnown(FDocument.StyleChanges[I]);
    Inc(I);
  end;
  for I := 0 to Count - 1 do
    if Changed[I] = FDocument.DocumentElement then Result := False;
  if Result then
    for I := 0 to FDocument.StyleChangeCount - 1 do NoteContent(FDocument.StyleChanges[I]);
  if Result and (Count > 0) then
  begin
    Resolver := NewResolver;
    try
      for I := 0 to Count - 1 do
      begin
        Element := Changed[I];
        if IsWithinOther(Element) then Continue;
        Recalc(Element);
        NoteBox(Element);
      end;
    finally
      Resolver.Free;
    end;
  end;
  for I := 0 to Count - 1 do Changed[I].SetFlag(kNeedsStyleFlag, False);
end;

end.
