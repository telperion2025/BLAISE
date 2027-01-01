{ blink.style_rule - the rules of a style sheet, and the style sheet that has
  them. After Chromium 150's third_party/blink/renderer/core/css/style_rule.*,
  style_rule_import.*, style_rule_keyframe.*, style_rule_namespace.*,
  style_rule_nested_declarations.*, style_rule_counter_style.*,
  style_rule_font_palette_values.*, style_scope.*, style_sheet_contents.*, and
  the text before the brace of css_import_rule.cc and its like. (C) 1999-2003
  Lars Knoll, (C) 2002-2013 Apple Inc., (C) 2006 Samuel Weinig, (C) 2011-2025
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence and LGPL 2 or later, see LICENSE and licences/lgpl-2.txt.

  What is different here:
  - All properties are read at once, and not when they are first needed.
  - What does nothing on a page that stands still, or not yet, is only known
    by its kind: see TStyleRuleOther.
  - Who uses a style sheet and what has been loaded are not known here.
    Nothing can be changed yet, as there are no scripts. }
unit blink.style_rule;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.dom, blink.css_value_keywords, blink.css_property_names,
  blink.css_parser_context, blink.css_value, blink.css_image_values, blink.css_syntax_definition,
  blink.css_property_value_set,
  blink.css_selector, blink.media_query, blink.container_query;

type
  TStyleRuleBase = class(TNestingParent)
  public
    { only a style rule has selectors }
    function FirstSelector: PCSSSelector; override;
    { as a script sees it, up to the brace or the semicolon }
    function PreludeText: UnicodeString; virtual; abstract;
  end;

  TStyleRules = array of TStyleRuleBase;

  TStyleRule = class(TStyleRuleBase)
  private
    FSelectors: TCSSSelectorList;
    FProperties: TCSSPropertyValueSet;
    FChildRules: TStyleRules;
  public
    { Properties and ChildRules may be set later, as those point to this rule }
    constructor Create(Selectors: TCSSSelectorList; Properties: TCSSPropertyValueSet = nil);
    procedure Trace(Visitor: TVisitor); override;
    function FirstSelector: PCSSSelector; override;
    function PreludeText: UnicodeString; override;
    property Selectors: TCSSSelectorList read FSelectors write FSelectors;
    property Properties: TCSSPropertyValueSet read FProperties write FProperties;
    { those within it, in their order }
    property ChildRules: TStyleRules read FChildRules write FChildRules;
  end;

  { declarations of a rule that come after a rule in it, or that are in a group within it }
  TStyleRuleNestedDeclarations = class(TStyleRuleBase)
  private
    FNestingType: TCSSNestingType;
    FInnerRule: TStyleRule;
  public
    constructor Create(NestingType: TCSSNestingType; InnerRule: TStyleRule);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    property NestingType: TCSSNestingType read FNestingType;
    { with the selectors of the rule around it, or :where(:scope) }
    property InnerRule: TStyleRule read FInnerRule;
  end;

  { with other rules in it }
  TStyleRuleGroup = class(TStyleRuleBase)
  private
    FChildRules: TStyleRules;
  public
    constructor Create(const ChildRules: TStyleRules);
    procedure Trace(Visitor: TVisitor); override;
    property ChildRules: TStyleRules read FChildRules write FChildRules;
  end;

  TStyleRuleMedia = class(TStyleRuleGroup)
  private
    FMediaQueries: TMediaQuerySet;
  public
    constructor Create(MediaQueries: TMediaQuerySet; const ChildRules: TStyleRules);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    property MediaQueries: TMediaQuerySet read FMediaQueries write FMediaQueries;
  end;

  TStyleRuleSupports = class(TStyleRuleGroup)
  private
    FConditionText: UnicodeString;
    FConditionIsSupported: Boolean;
  public
    constructor Create(const ConditionText: UnicodeString; ConditionIsSupported: Boolean; const ChildRules:
      TStyleRules);
    function PreludeText: UnicodeString; override;
    property ConditionText: UnicodeString read FConditionText;
    property ConditionIsSupported: Boolean read FConditionIsSupported;
  end;

  TStyleRuleContainer = class(TStyleRuleGroup)
  private
    FQueries: TContainerQueries;
  public
    constructor Create(const Queries: TContainerQueries; const ChildRules: TStyleRules);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    { one of them must be true }
    property Queries: TContainerQueries read FQueries;
  end;

  { such as a.b; one empty part for a layer without a name }
  TLayerName = array of TAtomicString;
  TLayerNames = array of TLayerName;

  TStyleRuleLayerBlock = class(TStyleRuleGroup)
  private
    FName: TLayerName;
  public
    constructor Create(const Name: TLayerName; const ChildRules: TStyleRules);
    function PreludeText: UnicodeString; override;
    property Name: TLayerName read FName;
  end;

  { sets the order of layers }
  TStyleRuleLayerStatement = class(TStyleRuleBase)
  private
    FNames: TLayerNames;
  public
    constructor Create(const Names: TLayerNames);
    function PreludeText: UnicodeString; override;
    property Names: TLayerNames read FNames;
  end;

  { from where to where the rules in @scope go }
  TStyleScope = class(TGarbageCollected)
  private
    FFrom: TStyleRule;
    FTo: TCSSSelectorList;
    FParent: TStyleScope;
    FImplicitRoot: TElement;
  public
    { both may be nil: then it begins at the element that the style sheet is in }
    constructor Create(AFrom: TStyleRule; ATo: TCSSSelectorList);
    { the same in another one, or in none, and in a style sheet that is in the element ImplicitRoot }
    function CopyWithParent(Parent: TStyleScope; ImplicitRoot: TElement): TStyleScope;
    procedure Trace(Visitor: TVisitor); override;
    function IsImplicit: Boolean;
    property From: TStyleRule read FFrom;
    property To_: TCSSSelectorList read FTo;
    property Parent: TStyleScope read FParent;
    property ImplicitRoot: TElement read FImplicitRoot;
  end;

  TStyleRuleScope = class(TStyleRuleGroup)
  private
    FStyleScope: TStyleScope;
  public
    constructor Create(StyleScope: TStyleScope; const ChildRules: TStyleRules);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    property StyleScope: TStyleScope read FStyleScope;
  end;

  { for an element that was not there before }
  TStyleRuleStartingStyle = class(TStyleRuleGroup)
  public
    function PreludeText: UnicodeString; override;
  end;

  { with descriptors, which are kept as properties }
  TStyleRuleWithDescriptors = class(TStyleRuleBase)
  private
    FProperties: TCSSPropertyValueSet;
  public
    constructor Create(Properties: TCSSPropertyValueSet);
    procedure Trace(Visitor: TVisitor); override;
    property Properties: TCSSPropertyValueSet read FProperties;
  end;

  TStyleRuleFontFace = class(TStyleRuleWithDescriptors)
  public
    function PreludeText: UnicodeString; override;
  end;

  TStyleRuleCounterStyle = class(TStyleRuleWithDescriptors)
  private
    FName: TAtomicString;
  public
    constructor Create(const Name: TAtomicString; Properties: TCSSPropertyValueSet);
    function PreludeText: UnicodeString; override;
    property Name: TAtomicString read FName;
  end;

  { of a property that the page makes }
  TStyleRuleProperty = class(TStyleRuleWithDescriptors)
  private
    FName: TAtomicString;
    FSyntax: TCSSSyntaxDefinition;
    FInherits: Boolean;
    FInitial: TCSSValue;
  public
    { Initial may be nil if Syntax is universal }
    constructor Create(const Name: TAtomicString; Properties: TCSSPropertyValueSet; const Syntax:
      TCSSSyntaxDefinition; Inherits_: Boolean; Initial: TCSSValue);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    property Name: TAtomicString read FName;
    property Syntax: TCSSSyntaxDefinition read FSyntax;
    property Inherits_: Boolean read FInherits;
    property Initial: TCSSValue read FInitial;
  end;

  { where in an animation. RangeName is that of a part of scrolling, else kInvalid }
  TKeyframeOffset = record
    RangeName: TCSSValueID;
    { 0 to 1, but of a range it may be outside of that }
    Offset: Double;
  end;
  TKeyframeOffsets = array of TKeyframeOffset;

  TStyleRuleKeyframe = class(TStyleRuleWithDescriptors)
  private
    FKeys: TKeyframeOffsets;
  public
    constructor Create(const Keys: TKeyframeOffsets; Properties: TCSSPropertyValueSet);
    function PreludeText: UnicodeString; override;
    property Keys: TKeyframeOffsets read FKeys write FKeys;
  end;

  TStyleRuleKeyframes = class(TStyleRuleGroup)
  private
    FName: TAtomicString;
    FIsVendorPrefixed: Boolean;
  public
    constructor Create(const Name: TAtomicString; IsVendorPrefixed: Boolean; const Keyframes: TStyleRules);
    function PreludeText: UnicodeString; override;
    property Name: TAtomicString read FName write FName;
    property IsVendorPrefixed: Boolean read FIsVendorPrefixed;
  end;

  TStyleRuleNamespace = class(TStyleRuleBase)
  private
    FPrefix, FURI: TAtomicString;
  public
    { an empty prefix is that of all names without one }
    constructor Create(const Prefix, URI: TAtomicString);
    function PreludeText: UnicodeString; override;
    property Prefix: TAtomicString read FPrefix;
    property URI: TAtomicString read FURI;
  end;

  TStyleSheetContents = class;

  TStyleRuleImport = class(TStyleRuleBase)
  private
    FHref: UnicodeString;
    FModifiers: TCSSUrlRequestModifiers;
    FLayer: TLayerName;
    FHasSupports, FIsSupported: Boolean;
    FSupportsText: UnicodeString;
    FMediaQueries: TMediaQuerySet;
    FStyleSheet: TStyleSheetContents;
  public
    constructor Create(const Href: UnicodeString; const Modifiers: TCSSUrlRequestModifiers; const Layer:
      TLayerName; MediaQueries: TMediaQuerySet);
    { with supports(...) }
    procedure SetSupports(const Text: UnicodeString; IsSupported: Boolean);
    procedure Trace(Visitor: TVisitor); override;
    function PreludeText: UnicodeString; override;
    { as it is written }
    property Href: UnicodeString read FHref;
    { nil if it is in none }
    property Layer: TLayerName read FLayer;
    { else it is not to be loaded }
    property IsSupported: Boolean read FIsSupported;
    property HasSupports: Boolean read FHasSupports;
    property SupportsText: UnicodeString read FSupportsText;
    property MediaQueries: TMediaQuerySet read FMediaQueries write FMediaQueries;
    { nil as long as it is not loaded }
    property StyleSheet: TStyleSheetContents read FStyleSheet write FStyleSheet;
  end;

  TOtherRuleKind = (kPage, kPositionTry, kFontPaletteValues, kFontFeatureValues, kViewTransition, kFunction);

  { one that is right as far as its beginning goes, and is not looked at any further }
  TStyleRuleOther = class(TStyleRuleBase)
  private
    FKind: TOtherRuleKind;
  public
    constructor Create(Kind: TOtherRuleKind);
    { only the name of the rule }
    function PreludeText: UnicodeString; override;
    property Kind: TOtherRuleKind read FKind;
  end;

  TStyleSheetContents = class(TGarbageCollected)
  private
    FContext: TCSSParserContext;
    FNamespaces: TCSSNamespaces;
    FRules: TStyleRules;
    FCount: SizeInt;
    FHasMediaQueries, FHasFontFaceRule: Boolean;
    function GetRule(Index: SizeInt): TStyleRuleBase; inline;
  public
    constructor Create(Context: TCSSParserContext);
    procedure Trace(Visitor: TVisitor); override;
    procedure ParserAppendRule(Rule: TStyleRuleBase);
    { all of them, and others in their place }
    function AllRules: TStyleRules;
    procedure ReplaceRules(const Rules: TStyleRules);
    property Context: TCSSParserContext read FContext;
    property Namespaces: TCSSNamespaces read FNamespaces;
    { in the order of the text: @layer names, @import, @namespace, all others }
    property Rules[Index: SizeInt]: TStyleRuleBase read GetRule; default;
    property RuleCount: SizeInt read FCount;
    property HasMediaQueries: Boolean read FHasMediaQueries write FHasMediaQueries;
    property HasFontFaceRule: Boolean read FHasFontFaceRule write FHasFontFaceRule;
  end;

function LayerNameText(const Name: TLayerName): UnicodeString;

implementation

uses blink.css_markup, blink.css_primitive_value, blink.css_unit_type;

procedure TraceRules(Visitor: TVisitor; const Rules: TStyleRules);
var I: SizeInt;
begin
  for I := 0 to High(Rules) do Visitor.Trace(Rules[I]);
end;

{ A name of several parts, as in @layer base.buttons. One without a name has an empty part, which nobody can write. }
function LayerNameText(const Name: TLayerName): UnicodeString;
var I: SizeInt;
begin
  Result := '';
  for I := 0 to High(Name) do
  begin
    if I > 0 then Result := Result + '.';
    if not Name[I].IsEmpty then SerializeIdentifier(UnicodeString(Name[I]), Result);
  end;
end;

{ All texts are made anew from what was understood, and always written in the same way, as scripts expect it from
  cssText. }
function SerializeURI(const Address: UnicodeString; const Modifiers: UnicodeString = ''): UnicodeString;
begin
  Result := 'url(' + SerializeString(Address) + Modifiers + ')';
end;

function WithIdentifier(const Before: UnicodeString; const Name: TAtomicString): UnicodeString;
begin
  Result := Before;
  SerializeIdentifier(UnicodeString(Name), Result);
end;

{ --- TStyleRuleBase --- }

{ Only ordinary rules have selectors. }
function TStyleRuleBase.FirstSelector: PCSSSelector;
begin
  Result := nil;
end;

{ --- TStyleRule --- }

constructor TStyleRule.Create(Selectors: TCSSSelectorList; Properties: TCSSPropertyValueSet);
begin
  FSelectors := Selectors;
  FProperties := Properties;
end;

{ The heap has to know what a rule holds, or it would be thrown away. }
procedure TStyleRule.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FSelectors);
  Visitor.Trace(FProperties);
  TraceRules(Visitor, FChildRules);
end;

function TStyleRule.FirstSelector: PCSSSelector;
begin
  Result := FSelectors.First;
end;

function TStyleRule.PreludeText: UnicodeString;
begin
  Result := FSelectors.SelectorsText;
end;

{ --- TStyleRuleNestedDeclarations --- }

{ Declarations that come after a nested rule, such as a "color: red" at the end of a rule that has others in it. They
  form a rule of their own, so that the order stays right. }
constructor TStyleRuleNestedDeclarations.Create(NestingType: TCSSNestingType; InnerRule: TStyleRule);
begin
  FNestingType := NestingType;
  FInnerRule := InnerRule;
end;

procedure TStyleRuleNestedDeclarations.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FInnerRule);
end;

function TStyleRuleNestedDeclarations.PreludeText: UnicodeString;
begin
  Result := '';
end;

{ --- TStyleRuleGroup and those that descend from it --- }

constructor TStyleRuleGroup.Create(const ChildRules: TStyleRules);
begin
  FChildRules := ChildRules;
end;

procedure TStyleRuleGroup.Trace(Visitor: TVisitor);
begin
  TraceRules(Visitor, FChildRules);
end;

constructor TStyleRuleMedia.Create(MediaQueries: TMediaQuerySet; const ChildRules: TStyleRules);
begin
  inherited Create(ChildRules);
  FMediaQueries := MediaQueries;
end;

procedure TStyleRuleMedia.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FMediaQueries);
end;

function TStyleRuleMedia.PreludeText: UnicodeString;
begin
  Result := '@media ' + FMediaQueries.MediaText;
end;

{ The answer is known when the sheet is read, and never changes. }
constructor TStyleRuleSupports.Create(const ConditionText: UnicodeString; ConditionIsSupported: Boolean; const
  ChildRules: TStyleRules);
begin
  inherited Create(ChildRules);
  FConditionText := ConditionText;
  FConditionIsSupported := ConditionIsSupported;
end;

function TStyleRuleSupports.PreludeText: UnicodeString;
begin
  Result := '@supports ' + FConditionText;
end;

constructor TStyleRuleContainer.Create(const Queries: TContainerQueries; const ChildRules: TStyleRules);
begin
  inherited Create(ChildRules);
  FQueries := Queries;
end;

procedure TStyleRuleContainer.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(FQueries) do Visitor.Trace(FQueries[I]);
end;

function TStyleRuleContainer.PreludeText: UnicodeString;
begin
  Result := '@container ' + ContainerQueriesText(FQueries);
end;

constructor TStyleRuleLayerBlock.Create(const Name: TLayerName; const ChildRules: TStyleRules);
begin
  inherited Create(ChildRules);
  FName := Name;
end;

function TStyleRuleLayerBlock.PreludeText: UnicodeString;
var Text: UnicodeString;
begin
  Text := LayerNameText(FName);
  Result := '@layer';
  if Text <> '' then Result := Result + ' ' + Text;
end;

constructor TStyleRuleScope.Create(StyleScope: TStyleScope; const ChildRules: TStyleRules);
begin
  inherited Create(ChildRules);
  FStyleScope := StyleScope;
end;

procedure TStyleRuleScope.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FStyleScope);
end;

{ @scope (.card) to (.content): from the one, and not into the other. }
function TStyleRuleScope.PreludeText: UnicodeString;
begin
  Result := '@scope';
  if FStyleScope.From <> nil then Result := Result + ' (' + FStyleScope.From.PreludeText + ')';
  if FStyleScope.To_ <> nil then Result := Result + ' to (' + FStyleScope.To_.SelectorsText + ')';
end;

function TStyleRuleStartingStyle.PreludeText: UnicodeString;
begin
  Result := '@starting-style';
end;

constructor TStyleRuleKeyframes.Create(const Name: TAtomicString; IsVendorPrefixed: Boolean; const Keyframes:
  TStyleRules);
begin
  inherited Create(Keyframes);
  FName := Name;
  FIsVendorPrefixed := IsVendorPrefixed;
end;

function TStyleRuleKeyframes.PreludeText: UnicodeString;
begin
  if FIsVendorPrefixed then Result := WithIdentifier('@-webkit-keyframes ', FName)
  else
    Result := WithIdentifier('@keyframes ', FName);
end;

{ --- TStyleScope --- }

constructor TStyleScope.Create(AFrom: TStyleRule; ATo: TCSSSelectorList);
begin
  FFrom := AFrom;
  FTo := ATo;
end;

procedure TStyleScope.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FFrom);
  Visitor.Trace(FTo);
  Visitor.Trace(FParent);
  Visitor.Trace(FImplicitRoot);
end;

{ A @scope in a @scope only counts within the outer one. ImplicitRoot is the element that a style sheet without a start
  is for, which is the one around its <style>. }
function TStyleScope.CopyWithParent(Parent: TStyleScope; ImplicitRoot: TElement): TStyleScope;
begin
  Result := TStyleScope.Create(FFrom, FTo);
  Result.FParent := Parent;
  Result.FImplicitRoot := ImplicitRoot;
end;

function TStyleScope.IsImplicit: Boolean;
begin
  Result := FFrom = nil;
end;

{ --- TStyleRuleLayerStatement --- }

constructor TStyleRuleLayerStatement.Create(const Names: TLayerNames);
begin
  FNames := Names;
end;

function TStyleRuleLayerStatement.PreludeText: UnicodeString;
var I: SizeInt;
begin
  Result := '@layer ' + LayerNameText(FNames[0]);
  for I := 1 to High(FNames) do Result := Result + ', ' + LayerNameText(FNames[I]);
end;

{ --- TStyleRuleWithDescriptors and those that descend from it --- }

constructor TStyleRuleWithDescriptors.Create(Properties: TCSSPropertyValueSet);
begin
  FProperties := Properties;
end;

procedure TStyleRuleWithDescriptors.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FProperties);
end;

function TStyleRuleFontFace.PreludeText: UnicodeString;
begin
  Result := '@font-face';
end;

constructor TStyleRuleCounterStyle.Create(const Name: TAtomicString; Properties: TCSSPropertyValueSet);
begin
  inherited Create(Properties);
  FName := Name;
end;

function TStyleRuleCounterStyle.PreludeText: UnicodeString;
begin
  Result := WithIdentifier('@counter-style ', FName);
end;

constructor TStyleRuleProperty.Create(const Name: TAtomicString; Properties: TCSSPropertyValueSet; const Syntax:
  TCSSSyntaxDefinition; Inherits_: Boolean; Initial: TCSSValue);
begin
  inherited Create(Properties);
  FName := Name;
  FSyntax := Syntax;
  FInherits := Inherits_;
  FInitial := Initial;
end;

procedure TStyleRuleProperty.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FInitial);
end;

function TStyleRuleProperty.PreludeText: UnicodeString;
begin
  Result := WithIdentifier('@property ', FName);
end;

constructor TStyleRuleKeyframe.Create(const Keys: TKeyframeOffsets; Properties: TCSSPropertyValueSet);
begin
  inherited Create(Properties);
  FKeys := Keys;
end;

{ "from" and "to" become 0% and 100%. }
function TStyleRuleKeyframe.PreludeText: UnicodeString;
var Key: TKeyframeOffset;
begin
  Result := '';
  for Key in FKeys do
  begin
    if Result <> '' then Result := Result + ', ';
    if Key.RangeName <> TCSSValueID.kInvalid then Result := Result + kCSSValueNames[Key.RangeName] + ' ';
    Result := Result + TCSSNumericLiteralValue.Create(Key.Offset * 100, TUnitType.kNumber).CssText + '%';
  end;
end;

{ --- TStyleRuleNamespace --- }

constructor TStyleRuleNamespace.Create(const Prefix, URI: TAtomicString);
begin
  FPrefix := Prefix;
  FURI := URI;
end;

function TStyleRuleNamespace.PreludeText: UnicodeString;
begin
  Result := '@namespace ';
  if not FPrefix.IsEmpty then Result := WithIdentifier(Result, FPrefix) + ' ';
  Result := Result + SerializeURI(UnicodeString(FURI));
end;

{ --- TStyleRuleImport --- }

{ The sheet itself comes later: it still has to be fetched. }
constructor TStyleRuleImport.Create(const Href: UnicodeString; const Modifiers: TCSSUrlRequestModifiers; const
  Layer: TLayerName; MediaQueries: TMediaQuerySet);
begin
  FHref := Href;
  FModifiers := Modifiers;
  FLayer := Layer;
  FMediaQueries := MediaQueries;
  FIsSupported := True;
end;

procedure TStyleRuleImport.SetSupports(const Text: UnicodeString; IsSupported: Boolean);
begin
  FHasSupports := True;
  FSupportsText := Text;
  FIsSupported := IsSupported;
end;

procedure TStyleRuleImport.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FMediaQueries);
  Visitor.Trace(FStyleSheet);
end;

function TStyleRuleImport.PreludeText: UnicodeString;
var Text: UnicodeString;
begin
  Result := '@import ' + SerializeURI(FHref, FModifiers.CssText);
  if FLayer <> nil then
  begin
    Result := Result + ' layer';
    Text := LayerNameText(FLayer);
    if Text <> '' then Result := Result + '(' + Text + ')';
  end;
  if FHasSupports then Result := Result + ' supports(' + FSupportsText + ')';
  Text := FMediaQueries.MediaText;
  if Text <> '' then Result := Result + ' ' + Text;
end;

{ --- TStyleRuleOther --- }

{ Rules that are read and kept, but have no effect here. }
constructor TStyleRuleOther.Create(Kind: TOtherRuleKind);
begin
  FKind := Kind;
end;

function TStyleRuleOther.PreludeText: UnicodeString;
const
  kNames: array[TOtherRuleKind] of UnicodeString = ('@page', '@position-try', '@font-palette-values',
    '@font-feature-values', '@view-transition', '@function');
begin
  Result := kNames[FKind];
end;

{ --- TStyleSheetContents --- }

constructor TStyleSheetContents.Create(Context: TCSSParserContext);
begin
  FContext := Context;
  FNamespaces := TCSSNamespaces.Create;
end;

procedure TStyleSheetContents.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(FContext);
  Visitor.Trace(FNamespaces);
  TraceRules(Visitor, FRules);
end;

function TStyleSheetContents.GetRule(Index: SizeInt): TStyleRuleBase;
begin
  Result := FRules[Index];
end;

{ FRules may be longer than what it holds. }
function TStyleSheetContents.AllRules: TStyleRules;
begin
  Result := Copy(FRules, 0, FCount);
end;

{ For insertRule and deleteRule: all the rest is worked out again from the new list. }
procedure TStyleSheetContents.ReplaceRules(const Rules: TStyleRules);
var
  Rule: TStyleRuleBase;
begin
  FRules := Copy(Rules);
  FCount := Length(FRules);
  FHasMediaQueries := False;
  FHasFontFaceRule := False;
  for Rule in FRules do
  begin
    if Rule is TStyleRuleMedia then FHasMediaQueries := True;
    if (Rule is TStyleRuleFontFace) or (Rule is TStyleRuleGroup) then FHasFontFaceRule := True;
  end;
end;

{ Makes room for twice as many whenever it is full, so that a sheet with ten thousand rules is not copied ten thousand
  times. }
procedure TStyleSheetContents.ParserAppendRule(Rule: TStyleRuleBase);
begin
  if Rule is TStyleRuleNamespace then
    FNamespaces.Add(TStyleRuleNamespace(Rule).Prefix, TStyleRuleNamespace(Rule).URI);
  if Rule is TStyleRuleImport then FHasMediaQueries := True;
  if FCount = Length(FRules) then SetLength(FRules, FCount * 2 + 8);
  FRules[FCount] := Rule;
  Inc(FCount);
end;

end.
