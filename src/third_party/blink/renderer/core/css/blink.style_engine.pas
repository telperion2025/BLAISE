{ blink.style_engine - finds the style sheets of a document, and gives each
  element its style. After Chromium 150's third_party/blink/renderer/core/css/
  style_engine.*, core/dom/style_element.* and core/html/link_style.*.
  Copyright (C) 1999 Lars Knoll, 1999 Antti Koivisto, 2001 Dirk Mueller,
  2004-2010 Apple Inc., 2006 Alexey Proskuryakov, 2008-2009 Torch Mobile Inc.,
  2010 Nokia Corporation and/or its subsidiary(-ies). LGPL 2 or later, see
  licences/lgpl-2.txt. Pascal version copyright (c) 2026 telperion2025.

  What is different here:
  - It does all anew each time that it is asked, and nothing by itself.
  - A style sheet of a link comes from a function that the program gives, and
    so does a font. Fonts are loaded when the program asks for it, and then
    the styles have to be made anew. }
unit blink.style_engine;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  url.gurl, blink.heap, blink.vector, blink.hash_map, blink.dom, blink.style_rule, blink.rule_set, blink.cascade_layer,
  blink.media_values, blink.media_query_evaluator, blink.media_controls, blink.computed_style,
  blink.style_resolver_state,
  blink.css_font_selector, blink.counter_style, blink.style_resolver, blink.image_resource;

type
  { False if it cannot be had }
  TLoadStyleSheet = function(const Url: TGURL; out Text: UnicodeString): Boolean of object;

  TStyleEngine = class(TGarbageCollected)
  private
    FDocument: TDocument;
    FBaseUrl, FGivenUrl: TGURL;
    FIsQuirky: Boolean;
    FMediaValues: TMediaValues;
    FMedium: TMediaQueryEvaluator;
    FSettings: TStyleSettings;
    FFontSelector: TCSSFontSelector;
    FCounterStyles: TCounterStyleMap;
    FRuleSets: TVector<TRuleSet>;
    FLayerMap: TCascadeLayerMap;
    { of the style sheets that have a title, only those with this one count }
    FPreferredTitle: UnicodeString;
    FOnLoadStyleSheet: TLoadStyleSheet;
    FMayHaveFocus: Boolean;
    FTakesSheetsOfNodes: Boolean;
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
    procedure ReadShadowScopes(Root: TNode);
    procedure RegisterProperties;
    procedure FindFontFaces;
    procedure FindCounterStyles;
    procedure FindLinkColors;
    function IsBrokenImage(Element: TElement): Boolean;
    function DurationOf(const Url: TGURL): Double;
    function InfoOfMedia(Element: TElement): TMediaInfo;
  public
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
    { for more styles, such as those of pseudo-elements. It belongs to the caller, and no garbage may be collected
      while it is there }
    function NewResolver: TStyleResolver;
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

var
  { where scripts run: what an element that has loaded something shows in its controls. False if it does not know }
  InfoOfLiveMedia: function(Element: TElement; out Info: TMediaInfo): Boolean;
  { where scripts run: the picture that an img has now, and how many of its pixels are one of CSS. nil if it knows of
    none }
  LiveImageOf: function(Element: TElement; out Density: Single): TImageResource;

implementation

uses
  SysUtils, blink.text_encoding, blink.autofocus, base.strings.string_view, blink.atomic_string,
  blink.string_functions, blink.string_view,
  blink.color, blink.qualified_name, blink.css_parser_mode, blink.css_parser_context, blink.css_parser,
  blink.media_query, blink.media_query_parser, blink.css_unparsed_values, blink.property_registration, blink.css_value,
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
begin
  Visitor.Trace(FDocument);
  Visitor.Trace(FImages);
  Visitor.Trace(FLayerMap);
  Visitor.Trace(FFontSelector);
  Visitor.Trace(FCounterStyles);
  Visitor.Trace(FSettings.Document);
  Visitor.Trace(FSettings.Registry);
  Visitor.Trace(FSettings.ParserContext);
  Visitor.Trace(FSettings.InitialStyle);
  TraceVector<TRuleSet>(Visitor, FRuleSets);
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

{ @property. Of those of one name the one in the highest layer counts, and then the last }
procedure TStyleEngine.RegisterProperties;
var
  Orders: TVector<Word>;
  Names: TVector<TAtomicString>;
  I, J, Place: SizeInt;
  Rule: TStyleRuleProperty;
  Data: TCSSVariableData;
  Order: Word;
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
    Rules := TRuleSet.Create;
    Result.PushBack(Rules);
    Rules.AddRulesFromSheet(Sheet.Contents, FMedium, Owner);
  end;

var
  Sheet: TCSSStyleSheet;
begin
  Result.Clear;
  for Sheet in SheetsIn(Scope) do Add(Sheet);
  for Sheet in AdoptedSheetsOf(Scope) do Add(Sheet);
  LayerMap := LayerMapOf(Result);
end;

{ Rules of a shadow tree are left at its root, where the resolver finds them once it comes to an element in there. The
  browser's own shadow trees, those of controls, have none. }
procedure TStyleEngine.ReadShadowScopes(Root: TNode);
var
  Node: TNode;
  Rules: TScopeRules;
  Shadow: TShadowRoot;
begin
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Shadow := TElement(Node).ShadowRoot;
      if (Shadow <> nil) and (Shadow.Mode <> TShadowRootMode.kUserAgentMode) then
      begin
        Rules := TScopeRules.Create;
        Shadow.Parts['rules'] := Rules;
        Rules.RuleSets := ReadScope(Shadow, Rules.LayerMap);
        ReadShadowScopes(Shadow);
      end;
    end;
    Node := NextNode(Node, Root);
  end;
end;

{ The first of two steps: which rules are there? To be called after style sheets have changed; RecalcStyle then works
  out what each element looks like. }
procedure TStyleEngine.UpdateActiveStyle;
begin
  FRuleSets.Clear;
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
begin
  Result := TStyleResolver.Create(@FSettings, FRuleSets, FLayerMap);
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

{ The second step: a style for each element, from the root down, because many properties are taken over from the parent.
  The way goes through the flat tree, where the children of a component stand in the slots that they are shown in. }
procedure TStyleEngine.RecalcStyle(IncludingHidden: Boolean);
var
  Resolver: TStyleResolver;

  procedure Recalc(Element: TElement; Surroundings: TStyleSurroundings; IsHidden: Boolean);
  var
    Style: TComputedStyle;
    Child: TNode;
  begin
    Style := Resolver.StyleForElement(Element, Surroundings);
    Element.Style := Style;
    Style.SetIsEnsuredInDisplayNone(IsHidden);
    { in an svg there may be something in there that others ask for }
    IsHidden := IsHidden or (Style.Display = TDisplay.kNone) and not (Element.IsSVGElement and
      (Element.TagQName.Impl.SVGTag in [kSVGGTag, kSVGMarkerTag]));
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
        if IncludingHidden or not IsHidden then Recalc(TElement(Child), Surroundings, IsHidden)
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

begin
  if FDocument.DocumentElement = nil then Exit;
  FindLinkColors;
  BuildShadowTrees(FDocument, IsBrokenImage, InfoOfMedia, FMediaValues.Data.Scripting <> TCSSValueID.kNone,
    FTakesSheetsOfNodes);
  Resolver := NewResolver;
  try
    Recalc(FDocument.DocumentElement, Default(TStyleSurroundings), False);
    if FMayHaveFocus and (FDocument.FocusedElement = nil) then
    begin
      FDocument.FocusedElement := FindAutofocus(FDocument);
      { Now :focus fits for one element and all around it, and they must be looked at once more. }
      if FDocument.FocusedElement <> nil then
        Recalc(FDocument.DocumentElement, Default(TStyleSurroundings), False);
    end;
  finally
    Resolver.Free;
  end;
end;

end.
