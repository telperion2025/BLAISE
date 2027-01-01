{ blink.css_style_sheet - style sheets, their rules and lists of media as scripts see them. After Chromium 150's
  third_party/blink/renderer/core/css/css_style_sheet.*, css_rule.*, css_grouping_rule.* and the units for each kind of
  rule, css_rule_list.h, media_list.*, style_sheet_list.*. Copyright (C) 1999-2003 Lars Knoll, 2002-2012 Apple Inc.,
  2006 Samuel Weinig. Pascal version copyright (c) 2026 Andrew Christison. GNU LGPL 2 or later, see LICENSES.

  What is different here:
  - One class is there for all rules. What a script finds in it depends on the rule.
  - document.adoptedStyleSheets is an ordinary array. What is in it is looked at when the page is styled.
  - Of the rules with descriptors, only @font-face lets a script see them one by one. }
unit blink.css_style_sheet;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses
  url.gurl, blink.heap, blink.script_wrappable, blink.v8_binding, blink.dom, blink.style_rule, blink.media_query,
  blink.css_parser_context, blink.css_property_value_set, blink.css_style_declaration;

type
  TCSSRule = class;
  TCSSStyleSheet = class;
  TCSSRules = array of TCSSRule;
  TCSSStyleSheets = array of TCSSStyleSheet;

  { of a style sheet, a rule @media or @import }
  TMediaList = class(TScriptWrappable)
  public
    Sheet: TCSSStyleSheet;
    Rule: TCSSRule;
    constructor Create(ASheet: TCSSStyleSheet; ARule: TCSSRule);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { may be nil }
    function Queries: TMediaQuerySet;
    procedure SetQueries(Value: TMediaQuerySet);
  end;

  TCSSRuleList = class(TScriptWrappable)
  public
    Sheet: TCSSStyleSheet;
    Rule: TCSSRule;
    constructor Create(ASheet: TCSSStyleSheet; ARule: TCSSRule);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Items: TCSSRules;
  end;

  { A rule, or a style sheet, with rules in it. The rules that the parser has made (TStyleRuleBase) are what styling
    works with; the objects here are only made when a script asks for them, one for each rule. Both lists always have
    the same length and order. }
  TRuleParent = class(TScriptWrappable)
  private
    { one for each that somebody has asked for }
    FRules: TCSSRules;
    FList: TCSSRuleList;
    FMedia: TMediaList;
  protected
    function OwnRules: TStyleRules; virtual; abstract;
    procedure SetOwnRules(const Rules: TStyleRules); virtual; abstract;
    function OwnerSheet: TCSSStyleSheet; virtual; abstract;
  public
    procedure Trace(Visitor: TVisitor); override;
    function Rules: TCSSRules;
    function RuleList: TCSSRuleList;
    procedure InsertRule(Rule: TStyleRuleBase; Index: LongInt);
    procedure DeleteRule(Index: LongInt);
    function Media: TMediaList;
  end;

  TCSSRule = class(TRuleParent)
  private
    FStyle: TCSSStyleDeclaration;
    FImported: TCSSStyleSheet;
  protected
    function OwnRules: TStyleRules; override;
    procedure SetOwnRules(const Rules: TStyleRules); override;
    function OwnerSheet: TCSSStyleSheet; override;
  public
    Rule: TStyleRuleBase;
    { nil if it is in none, or not any more }
    Parent: TCSSRule;
    Sheet: TCSSStyleSheet;
    constructor Create(ARule: TStyleRuleBase; AParent: TCSSRule; ASheet: TCSSStyleSheet);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function CssText: UnicodeString;
    { nil if it has none }
    function Declarations: TCSSPropertyValueSet;
    function Style: TCSSStyleDeclaration;
    { of @import }
    function Imported: TCSSStyleSheet;
  end;

  { the declarations of a rule }
  TRuleStyle = class(TCSSStyleDeclaration)
  public
    Rule: TCSSRule;
    constructor Create(ARule: TCSSRule);
    procedure Trace(Visitor: TVisitor); override;
    function Properties: TCSSPropertyValueSet; override;
    procedure Changed; override;
    function Context: TCSSParserContext; override;
    function ParentRule: TScriptWrappable; override;
  end;

  TCSSStyleSheet = class(TRuleParent)
  protected
    function OwnRules: TStyleRules; override;
    procedure SetOwnRules(const Rules: TStyleRules); override;
    function OwnerSheet: TCSSStyleSheet; override;
  public
    Contents: TStyleSheetContents;
    { a style, a link, or an instruction in XML. nil if it has gone }
    OwnerNode: TNode;
    { that imports it }
    OwnerRule: TCSSRule;
    { of one that a script made }
    ConstructorDocument: TDocument;
    MediaQueries: TMediaQuerySet;
    Title: UnicodeString;
    { empty if it has none }
    Href: UnicodeString;
    IsDisabled, IsAlternate: Boolean;
    { it is from elsewhere, so that no script may look at its rules }
    IsClosed: Boolean;
    { of one that a script made: a page or a shadow tree has it, or has had it }
    IsInUse: Boolean;
    constructor Create(AContents: TStyleSheetContents; AOwnerNode: TNode);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { those of a script may not import others }
    procedure ReplaceText(const Text: UnicodeString);
    { does it count, if the page is shown in the style of this name? }
    function CanBeActivated(const Preferred: UnicodeString): Boolean;
  end;

  TStyleSheetList = class(TScriptWrappable)
  public
    { a document or a shadow root }
    Scope: TContainerNode;
    constructor Create(AScope: TContainerNode);
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function Items: TCSSStyleSheets;
  end;

var
  { another one after each change of a style sheet }
  StyleSheetsVersion: Int64 = 1;

{ of a style, a link and so on. nil if it has none now }
function SheetOf(Node: TNode): TCSSStyleSheet;
procedure SetSheetOf(Node: TNode; Sheet: TCSSStyleSheet);
{ those that belong to its elements, in their order }
function SheetsIn(Scope: TContainerNode): TCSSStyleSheets;
{ those that a script gave to it }
function AdoptedSheetsOf(Scope: TContainerNode): TCSSStyleSheets;
{ Has a script changed one of those lists since the last time, as with adoptedStyleSheets.push()? Then that is noted }
procedure NoteAdoptedSheets(Document: TDocument);
{ the context of a style sheet in Document }
function NewSheetContext(Document: TDocument; const Url: TGURL): TCSSParserContext;
{ Says what stands behind the members of all these objects. }
procedure RegisterStyleSheets;

implementation

uses
  v8.objects, v8.roots, v8.string_, v8.js_objects, v8.promise, blink.idl, blink.atomic_string, blink.string_functions,
  blink.qualified_name, blink.css_parser_mode, blink.css_tokenizer, blink.css_parser, blink.css_selector_parser,
  blink.css_selector, blink.css_markup, blink.media_query_parser, blink.style_property_serializer,
  blink.css_property_names, blink.css_property_value, blink.css_value, blink.reflection, blink.conditional_exp_node,
  blink.container_query, blink.local_frame;

type
  { The lists of adopted style sheets that scripts have asked for. They are arrays, and nobody is told when a script puts
    something into one. So all of these are looked at before the styles are worked out. Seen is what was in them. }
  TAskedLists = class(TScriptWrappable)
  public
    Scopes: array of TContainerNode;
    Seen: array of TCSSStyleSheets;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  { is there any at all? }
  HasAskedLists: Boolean;

procedure TAskedLists.Trace(Visitor: TVisitor);
var
  I, J: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Scopes) do
  begin
    Visitor.Trace(Scopes[I]);
    for J := 0 to High(Seen[I]) do Visitor.Trace(Seen[I][J]);
  end;
end;

{ Whoever keeps something that was worked out from style sheets compares this number to see if it still holds. }
procedure NoteChange;
begin
  Inc(StyleSheetsVersion);
end;

{ The rules of Sheet are others. Scripts often make a style sheet first and fill it, and only then use it: until then
  no page looks different. }
procedure NoteChangeOf(Sheet: TCSSStyleSheet);
begin
  if (Sheet = nil) or (Sheet.ConstructorDocument = nil) or Sheet.IsInUse then NoteChange;
end;

{ Other style sheets than before are in the tree that Node is in. Those of a shadow tree only count for that and what
  is shown in it. If its host is in no page, nobody sees anything of it: when it comes into one, all is read. }
procedure NoteSheetsAround(Node: TNode);
var
  Root: TNode;
begin
  Root := Node.TreeRoot;
  if not (Root is TShadowRoot) then NoteChange
  else if Root.IsConnected then TShadowRoot(Root).Host.NoteStyleChange(kShadowSheetsChanged);
end;

{ Old pages without a doctype are read less strictly, which is called quirks mode. }
function NewSheetContext(Document: TDocument; const Url: TGURL): TCSSParserContext;
var
  Mode: TCSSParserMode;
begin
  if Document.InQuirksMode then Mode := kHTMLQuirksMode else Mode := kHTMLStandardMode;
  Result := TCSSParserContext.Create(Mode, not Document.IsXML, Url);
  Result.Charset := UTF8Encode(Document.CharacterSet);
end;

{ TMediaList }

constructor TMediaList.Create(ASheet: TCSSStyleSheet; ARule: TCSSRule);
begin
  inherited Create;
  Sheet := ASheet;
  Rule := ARule;
end;

procedure TMediaList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Sheet);
  Visitor.Trace(Rule);
end;

function TMediaList.IdlInterface: LongInt;
begin
  Result := iMediaList;
end;

{ The list has no queries of its own: it always asks the rule or the style sheet. }
function TMediaList.Queries: TMediaQuerySet;
begin
  if Rule = nil then Result := Sheet.MediaQueries
  else if Rule.Rule is TStyleRuleMedia then Result := TStyleRuleMedia(Rule.Rule).MediaQueries
  else Result := TStyleRuleImport(Rule.Rule).MediaQueries;
end;

procedure TMediaList.SetQueries(Value: TMediaQuerySet);
begin
  if Rule = nil then Sheet.MediaQueries := Value
  else if Rule.Rule is TStyleRuleMedia then TStyleRuleMedia(Rule.Rule).MediaQueries := Value
  else TStyleRuleImport(Rule.Rule).MediaQueries := Value;
  NoteChange;
end;

{ TCSSRuleList }

constructor TCSSRuleList.Create(ASheet: TCSSStyleSheet; ARule: TCSSRule);
begin
  inherited Create;
  Sheet := ASheet;
  Rule := ARule;
end;

procedure TCSSRuleList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Sheet);
  Visitor.Trace(Rule);
end;

function TCSSRuleList.IdlInterface: LongInt;
begin
  Result := iCSSRuleList;
end;

function TCSSRuleList.Items: TCSSRules;
begin
  if Rule <> nil then Result := Rule.Rules else Result := Sheet.Rules;
end;

{ TRuleParent }

procedure TRuleParent.Trace(Visitor: TVisitor);
var
  Each: TCSSRule;
begin
  inherited Trace(Visitor);
  for Each in FRules do Visitor.Trace(Each);
  Visitor.Trace(FList);
  Visitor.Trace(FMedia);
end;

{ Makes the objects at the first call. The same object must come back each time, since scripts may have put something on
  it. }
function TRuleParent.Rules: TCSSRules;
var
  Own: TStyleRules;
  Around: TCSSRule;
  I: SizeInt;
begin
  Own := OwnRules;
  if (FRules = nil) and (Own <> nil) then
  begin
    SetLength(FRules, Length(Own));
    if Self is TCSSRule then Around := TCSSRule(Self) else Around := nil;
    for I := 0 to High(Own) do FRules[I] := TCSSRule.Create(Own[I], Around, OwnerSheet);
  end;
  Result := FRules;
end;

function TRuleParent.RuleList: TCSSRuleList;
begin
  if FList = nil then
    if Self is TCSSRule then FList := TCSSRuleList.Create(nil, TCSSRule(Self))
    else FList := TCSSRuleList.Create(TCSSStyleSheet(Self), nil);
  Result := FList;
end;

{ Puts a rule into both lists. The call of Rules makes sure that the list of objects is there before. }
procedure TRuleParent.InsertRule(Rule: TStyleRuleBase; Index: LongInt);
var
  Own: TStyleRules;
  Around: TCSSRule;
begin
  Rules;
  Own := OwnRules;
  Insert(Rule, Own, Index);
  SetOwnRules(Own);
  if Self is TCSSRule then Around := TCSSRule(Self) else Around := nil;
  Insert(TCSSRule.Create(Rule, Around, OwnerSheet), FRules, Index);
  NoteChangeOf(OwnerSheet);
end;

{ A script may still have the object of the deleted rule. It lives on, but belongs to nothing. }
procedure TRuleParent.DeleteRule(Index: LongInt);
var
  Own: TStyleRules;
begin
  Rules;
  Own := OwnRules;
  Delete(Own, Index, 1);
  SetOwnRules(Own);
  FRules[Index].Parent := nil;
  FRules[Index].Sheet := nil;
  Delete(FRules, Index, 1);
  NoteChangeOf(OwnerSheet);
end;

function TRuleParent.Media: TMediaList;
begin
  if FMedia = nil then
    if Self is TCSSRule then FMedia := TMediaList.Create(nil, TCSSRule(Self))
    else FMedia := TMediaList.Create(TCSSStyleSheet(Self), nil);
  Result := FMedia;
end;

{ TCSSRule }

constructor TCSSRule.Create(ARule: TStyleRuleBase; AParent: TCSSRule; ASheet: TCSSStyleSheet);
begin
  inherited Create;
  Rule := ARule;
  Parent := AParent;
  Sheet := ASheet;
end;

procedure TCSSRule.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Rule);
  Visitor.Trace(Parent);
  Visitor.Trace(Sheet);
  Visitor.Trace(FStyle);
  Visitor.Trace(FImported);
end;

{ Rules of style can have others in them too, since CSS has nesting. }
function TCSSRule.OwnRules: TStyleRules;
begin
  if Rule is TStyleRule then Result := TStyleRule(Rule).ChildRules
  else if Rule is TStyleRuleGroup then Result := TStyleRuleGroup(Rule).ChildRules
  else Result := nil;
end;

procedure TCSSRule.SetOwnRules(const Rules: TStyleRules);
begin
  if Rule is TStyleRule then TStyleRule(Rule).ChildRules := Rules
  else if Rule is TStyleRuleGroup then TStyleRuleGroup(Rule).ChildRules := Rules;
end;

function TCSSRule.OwnerSheet: TCSSStyleSheet;
begin
  Result := Sheet;
end;

{ Here is decided which of the many interfaces a script sees. The order matters where one class comes from another. }
function TCSSRule.IdlInterface: LongInt;
begin
  if Rule is TStyleRule then Result := iCSSStyleRule
  else if Rule is TStyleRuleMedia then Result := iCSSMediaRule
  else if Rule is TStyleRuleSupports then Result := iCSSSupportsRule
  else if Rule is TStyleRuleContainer then Result := iCSSContainerRule
  else if Rule is TStyleRuleLayerBlock then Result := iCSSLayerBlockRule
  else if Rule is TStyleRuleLayerStatement then Result := iCSSLayerStatementRule
  else if Rule is TStyleRuleScope then Result := iCSSScopeRule
  else if Rule is TStyleRuleStartingStyle then Result := iCSSStartingStyleRule
  else if Rule is TStyleRuleFontFace then Result := iCSSFontFaceRule
  else if Rule is TStyleRuleCounterStyle then Result := iCSSCounterStyleRule
  else if Rule is TStyleRuleProperty then Result := iCSSPropertyRule
  else if Rule is TStyleRuleKeyframe then Result := iCSSKeyframeRule
  else if Rule is TStyleRuleKeyframes then Result := iCSSKeyframesRule
  else if Rule is TStyleRuleNamespace then Result := iCSSNamespaceRule
  else if Rule is TStyleRuleImport then Result := iCSSImportRule
  else if Rule is TStyleRuleNestedDeclarations then Result := iCSSNestedDeclarations
  else if Rule is TStyleRuleOther then
    case TStyleRuleOther(Rule).Kind of
      TOtherRuleKind.kPage: Result := iCSSPageRule;
      TOtherRuleKind.kPositionTry: Result := iCSSPositionTryRule;
      TOtherRuleKind.kFontPaletteValues: Result := iCSSFontPaletteValuesRule;
      TOtherRuleKind.kFontFeatureValues: Result := iCSSFontFeatureValuesRule;
      TOtherRuleKind.kViewTransition: Result := iCSSViewTransitionRule;
      else Result := iCSSFunctionRule;
    end
  else Result := iCSSRule;
end;

{ The rule as text, in the form that the standard gives: selector and declarations on one line, and rules with others in
  them on several lines with two spaces before each. }
function TCSSRule.CssText: UnicodeString;
var
  Each: TCSSRule;
  Text, Inner: UnicodeString;
  Set_: TCSSPropertyValueSet;
begin
  Set_ := Declarations;
  if Rule is TStyleRuleNestedDeclarations then Exit(StyleText(Set_));
  Result := Rule.PreludeText;
  { Rules without a block end with a semicolon. }
  if (Rule is TStyleRuleImport) or (Rule is TStyleRuleNamespace) or (Rule is TStyleRuleLayerStatement) then
  begin
    if (Result <> '') and (Result[Length(Result)] <> ';') then Result := Result + ';';
    Exit;
  end;
  if (Rule is TStyleRule) and (TStyleRule(Rule).ChildRules <> nil) then
  begin
    Inner := '';
    for Each in Rules do
    begin
      Text := Each.CssText;
      if Text <> '' then Inner := Inner + #10'  ' + Text;
    end;
    Text := StyleText(Set_);
    if (Text <> '') and (Inner <> '') then Text := #10'  ' + Text;
    if Inner <> '' then Exit(Result + ' {' + Text + Inner + #10'}');
  end;
  if Set_ <> nil then
  begin
    Text := StyleText(Set_);
    if Text <> '' then Text := Text + ' ';
    Exit(Result + ' { ' + Text + '}');
  end;
  if Rule is TStyleRuleOther then Exit(Result + ' { }');
  if Rule is TStyleRuleKeyframes then Result := Result + ' { '#10 else Result := Result + ' {'#10;
  for Each in Rules do
  begin
    Text := Each.CssText;
    if Text <> '' then Result := Result + '  ' + Text + #10;
  end;
  Result := Result + '}';
end;

function TCSSRule.Declarations: TCSSPropertyValueSet;
begin
  if Rule is TStyleRule then Result := TStyleRule(Rule).Properties
  else if Rule is TStyleRuleWithDescriptors then Result := TStyleRuleWithDescriptors(Rule).Properties
  else if Rule is TStyleRuleNestedDeclarations then
    Result := TStyleRuleNestedDeclarations(Rule).InnerRule.Properties
  else Result := nil;
end;

function TCSSRule.Style: TCSSStyleDeclaration;
begin
  if FStyle = nil then FStyle := TRuleStyle.Create(Self);
  Result := FStyle;
end;

{ The style sheet that @import has loaded; nil as long as it has not come. }
function TCSSRule.Imported: TCSSStyleSheet;
begin
  if (FImported = nil) and (Rule is TStyleRuleImport) and (TStyleRuleImport(Rule).StyleSheet <> nil) then
  begin
    FImported := TCSSStyleSheet.Create(TStyleRuleImport(Rule).StyleSheet, nil);
    FImported.OwnerRule := Self;
    FImported.Href := UrlText(FImported.Contents.Context.BaseUrl);
    FImported.MediaQueries := TStyleRuleImport(Rule).MediaQueries;
  end;
  Result := FImported;
end;

{ TRuleStyle }

constructor TRuleStyle.Create(ARule: TCSSRule);
begin
  inherited Create;
  Rule := ARule;
end;

procedure TRuleStyle.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Rule);
end;

function TRuleStyle.Properties: TCSSPropertyValueSet;
begin
  Result := Rule.Declarations;
end;

procedure TRuleStyle.Changed;
begin
  NoteChange;
end;

function TRuleStyle.Context: TCSSParserContext;
begin
  if Rule.Sheet <> nil then Result := Rule.Sheet.Contents.Context
  else Result := TCSSParserContext.Create(kHTMLStandardMode, True);
end;

function TRuleStyle.ParentRule: TScriptWrappable;
begin
  Result := Rule;
end;

{ TCSSStyleSheet }

constructor TCSSStyleSheet.Create(AContents: TStyleSheetContents; AOwnerNode: TNode);
begin
  inherited Create;
  Contents := AContents;
  OwnerNode := AOwnerNode;
end;

procedure TCSSStyleSheet.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Contents);
  Visitor.Trace(OwnerNode);
  Visitor.Trace(OwnerRule);
  Visitor.Trace(ConstructorDocument);
  Visitor.Trace(MediaQueries);
end;

function TCSSStyleSheet.IdlInterface: LongInt;
begin
  Result := iCSSStyleSheet;
end;

function TCSSStyleSheet.OwnRules: TStyleRules;
begin
  Result := Contents.AllRules;
end;

procedure TCSSStyleSheet.SetOwnRules(const Rules: TStyleRules);
begin
  Contents.ReplaceRules(Rules);
end;

function TCSSStyleSheet.OwnerSheet: TCSSStyleSheet;
begin
  Result := Self;
end;

{ For replace() and replaceSync(). The objects of the old rules lose their style sheet, and @import is dropped, as the
  standard wants it. }
procedure TCSSStyleSheet.ReplaceText(const Text: UnicodeString);
var
  Parsed: TStyleSheetContents;
  Kept: TStyleRules;
  I: SizeInt;
  Each: TCSSRule;
begin
  for Each in FRules do Each.Sheet := nil;
  FRules := nil;
  Parsed := TStyleSheetContents.Create(Contents.Context);
  ParseStyleSheet(Text, Parsed);
  Kept := nil;
  for I := 0 to Parsed.RuleCount - 1 do
    if not (Parsed[I] is TStyleRuleImport) then Insert(Parsed[I], Kept, Length(Kept));
  Parsed.ReplaceRules(Kept);
  Contents := Parsed;
  NoteChangeOf(Self);
end;

{ A page can offer several styles to choose from by giving titles to its links: those with the title that was chosen
  count, and those without one always do. In a shadow tree titles mean nothing. }
function TCSSStyleSheet.CanBeActivated(const Preferred: UnicodeString): Boolean;
begin
  if IsDisabled then Exit(False);
  if (OwnerNode <> nil) and OwnerNode.IsInShadowTree and not ((OwnerNode is TElement) and
    (TElement(OwnerNode).HTMLTag = kLinkTag)) then
    Exit(True);
  if (Title <> '') and (Title <> Preferred) then Exit(False);
  Result := not (IsAlternate and (Title = ''));
end;

{ TStyleSheetList }

constructor TStyleSheetList.Create(AScope: TContainerNode);
begin
  inherited Create;
  Scope := AScope;
end;

procedure TStyleSheetList.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Scope);
end;

function TStyleSheetList.IdlInterface: LongInt;
begin
  Result := iStyleSheetList;
end;

function TStyleSheetList.Items: TCSSStyleSheets;
begin
  Result := SheetsIn(Scope);
end;

{ --- of nodes --- }

function SheetOf(Node: TNode): TCSSStyleSheet;
begin
  Result := TCSSStyleSheet(Node.Parts['sheet']);
end;

{ A new style sheet for an element, for example because its text has changed. The old one no longer knows its element. }
procedure SetSheetOf(Node: TNode; Sheet: TCSSStyleSheet);
var
  Old: TCSSStyleSheet;
begin
  Old := SheetOf(Node);
  if Old = Sheet then Exit;
  if Old <> nil then Old.OwnerNode := nil;
  Node.Parts['sheet'] := Sheet;
  NoteSheetsAround(Node);
end;

{ Goes through all nodes of the scope. The array grows in larger steps, because pages can have many. }
function SheetsIn(Scope: TContainerNode): TCSSStyleSheets;
var
  Node: TNode;
  Sheet: TCSSStyleSheet;
  Count: SizeInt;
begin
  Result := nil;
  Count := 0;
  Node := Scope.FirstChild;
  while Node <> nil do
  begin
    if (Node is TProcessingInstruction) or (Node is TElement) and ((TElement(Node).HTMLTag = kStyleTag) or
      (TElement(Node).HTMLTag = kLinkTag) or TElement(Node).IsSVGElement) then
    begin
      Sheet := SheetOf(Node);
      if Sheet <> nil then
      begin
        if Count = Length(Result) then SetLength(Result, Count * 2 + 4);
        Result[Count] := Sheet;
        Inc(Count);
      end;
    end;
    Node := NextNode(Node, Scope);
  end;
  SetLength(Result, Count);
end;

{ --- those that a script gives --- }

{ The array that a script sees as adoptedStyleSheets. A script can change it with push() and the like without telling
  anybody. }
function AdoptedArray(Scope: TContainerNode): TTagged;
var
  Holder: TValueHolder;
begin
  Holder := TValueHolder(Scope.Parts['adopted']);
  if Holder = nil then Result := UndefinedValue else Result := Holder.Value;
end;

{ Reads the style sheets out of an array of JavaScript. False if something else is in it; Sheets has those before that.
  }
function SheetsOfArray(V: TTagged; out Sheets: TCSSStyleSheets): Boolean;
var
  Count, I: LongInt;
  Obj: TScriptWrappable;
begin
  Sheets := nil;
  Count := Trunc(NumberValue(GetProperty(V, InternalizeAscii('length'))));
  SetLength(Sheets, Count);
  Result := True;
  for I := 0 to Count - 1 do
  begin
    Obj := Unwrap(GetElement(V, I));
    if not (Obj is TCSSStyleSheet) then
    begin
      SetLength(Sheets, I);
      Exit(False);
    end;
    Sheets[I] := TCSSStyleSheet(Obj);
  end;
end;

{ What is no style sheet, and all behind it, is left out. }
function AdoptedSheetsOf(Scope: TContainerNode): TCSSStyleSheets;
var
  V: TTagged;
begin
  Result := nil;
  V := AdoptedArray(Scope);
  if V <> UndefinedValue then SheetsOfArray(V, Result);
end;

procedure WatchAdoptedList(Scope: TContainerNode);
var
  Lists: TAskedLists;
  I: SizeInt;
begin
  Lists := TAskedLists(Scope.GetDocument.Parts['askedlists']);
  if Lists = nil then
  begin
    Lists := TAskedLists.Create;
    Scope.GetDocument.Parts['askedlists'] := Lists;
    HasAskedLists := True;
  end;
  for I := 0 to High(Lists.Scopes) do
    if Lists.Scopes[I] = Scope then Exit;
  Insert(Scope, Lists.Scopes, Length(Lists.Scopes));
  Insert(AdoptedSheetsOf(Scope), Lists.Seen, Length(Lists.Seen));
end;

procedure NoteAdoptedSheets(Document: TDocument);
var
  Lists: TAskedLists;
  I, J: SizeInt;
  Now: TCSSStyleSheets;
  IsSame: Boolean;
begin
  if not HasAskedLists then Exit;
  Lists := TAskedLists(Document.Parts['askedlists']);
  if Lists = nil then Exit;
  for I := High(Lists.Scopes) downto 0 do
  begin
    { of a shadow tree that is in the page no more. If it comes back, all its style sheets are read }
    if not Lists.Scopes[I].IsConnected then
    begin
      Delete(Lists.Scopes, I, 1);
      Delete(Lists.Seen, I, 1);
      Continue;
    end;
    Now := AdoptedSheetsOf(Lists.Scopes[I]);
    IsSame := Length(Now) = Length(Lists.Seen[I]);
    if IsSame then
      for J := 0 to High(Now) do
        if Now[J] <> Lists.Seen[I][J] then IsSame := False;
    if IsSame then Continue;
    Lists.Seen[I] := Now;
    NoteSheetsAround(Lists.Scopes[I]);
  end;
end;

{ --- for scripts --- }

function RuleOf(C: TCall): TCSSRule;
begin
  Result := TCSSRule(C.This);
end;

function SheetOfCall(C: TCall): TCSSStyleSheet;
begin
  Result := TCSSStyleSheet(C.This);
end;

procedure GetCssText(C: TCall);
begin
  C.ReturnText(RuleOf(C).CssText);
end;

procedure GetParentRule(C: TCall);
begin
  C.Return(RuleOf(C).Parent);
end;

procedure GetParentSheet(C: TCall);
begin
  C.Return(RuleOf(C).Sheet);
end;

{ The numbers are from the time when there were few kinds of rules. New ones have 0. }
procedure GetRuleType(C: TCall);
begin
  case C.This.IdlInterface of
    iCSSStyleRule: C.ReturnInt(1);
    iCSSImportRule: C.ReturnInt(3);
    iCSSMediaRule: C.ReturnInt(4);
    iCSSFontFaceRule: C.ReturnInt(5);
    iCSSPageRule: C.ReturnInt(6);
    iCSSKeyframesRule: C.ReturnInt(7);
    iCSSKeyframeRule: C.ReturnInt(8);
    iCSSNamespaceRule: C.ReturnInt(10);
    iCSSCounterStyleRule: C.ReturnInt(11);
    iCSSSupportsRule: C.ReturnInt(12);
    iCSSFontFeatureValuesRule: C.ReturnInt(14);
    iCSSViewTransitionRule: C.ReturnInt(15);
    else C.ReturnInt(0);
  end;
end;

procedure GetRuleStyle(C: TCall);
begin
  C.Return(RuleOf(C).Style);
end;

{ False if it is from elsewhere, and says so }
function MayLook(C: TCall; const What: UnicodeString): Boolean;
begin
  Result := not SheetOfCall(C).IsClosed;
  if not Result then C.Throw(TDOMExceptionCode.kSecurityError, What);
end;

procedure GetCssRules(C: TCall);
begin
  if (C.This is TCSSStyleSheet) and not MayLook(C, 'Cannot access rules') then Exit;
  C.Return(TRuleParent(C.This).RuleList);
end;

{ may this rule be there? The order is: names of layers, imports, namespaces, all others }
function MayInsert(const Rules: TStyleRules; Rule: TStyleRuleBase; Index: LongInt; out Code: TDOMExceptionCode):
  Boolean;
var
  I: LongInt;
begin
  Code := TDOMExceptionCode.kHierarchyRequestError;
  if Rule is TStyleRuleImport then
  begin
    for I := 0 to Index - 1 do
      if not (Rules[I] is TStyleRuleImport) and not (Rules[I] is TStyleRuleLayerStatement) then Exit(False);
    Exit(True);
  end;
  if Rule is TStyleRuleNamespace then
  begin
    Code := TDOMExceptionCode.kInvalidStateError;
    for I := 0 to High(Rules) do
      if not (Rules[I] is TStyleRuleImport) and not (Rules[I] is TStyleRuleNamespace) and
        not (Rules[I] is TStyleRuleLayerStatement) then
        Exit(False);
    Exit((Index >= Length(Rules)) or not (Rules[Index] is TStyleRuleImport));
  end;
  for I := Index to High(Rules) do
    if (Rules[I] is TStyleRuleNamespace) or (Rules[I] is TStyleRuleImport) and
      not (Rule is TStyleRuleLayerStatement) then
      Exit(False);
  Result := True;
end;

{ insertRule() of a style sheet. The checks come in the order of the standard, since each has an error of its own. }
procedure InsertIntoSheet(C: TCall; const Text: UnicodeString; Index: Int64);
var
  Sheet: TCSSStyleSheet;
  Rule: TStyleRuleBase;
  Code: TDOMExceptionCode;
begin
  if not MayLook(C, 'Cannot access StyleSheet to insertRule') then Exit;
  Sheet := SheetOfCall(C);
  if Index > Sheet.Contents.RuleCount then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'The index provided (' + NumberText(Index) +
      ') is larger than the maximum index (' + NumberText(Sheet.Contents.RuleCount) + ').');
    Exit;
  end;
  Rule := ParseRule(Text, Sheet.Contents.Context, Sheet.Contents.Namespaces);
  if Rule = nil then
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Failed to parse the rule ''' + Text + '''.')
  else if (Rule is TStyleRuleImport) and (Sheet.ConstructorDocument <> nil) then
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Can''t insert @import rules into a constructed stylesheet.')
  else if not MayInsert(Sheet.Contents.AllRules, Rule, Index, Code) then
    C.Throw(Code, 'Failed to insert the rule.')
  else
  begin
    Sheet.InsertRule(Rule, Index);
    C.ReturnInt(Index);
  end;
end;

{ insertRule() of a rule. Within a rule of style, selectors are relative to it, and bare declarations are allowed too. }
procedure InsertIntoRule(C: TCall);
var
  Rule, Around: TCSSRule;
  New: TStyleRuleBase;
  Parsed: TCSSPropertyValueSet;
  Index: Int64;
  Nesting: TCSSNestingType;
  Context: TCSSParserContext;
  Namespaces: TCSSNamespaces;
begin
  Rule := RuleOf(C);
  Index := C.Int(1);
  if Index > Length(Rule.Rules) then
  begin
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'the index ' + NumberText(Index) +
      ' must be less than or equal to the length of the rule list.');
    Exit;
  end;
  { a rule of style around it }
  Around := Rule;
  while (Around <> nil) and not (Around.Rule is TStyleRule) do Around := Around.Parent;
  Namespaces := nil;
  if Rule.Sheet <> nil then
  begin
    Context := Rule.Sheet.Contents.Context;
    Namespaces := Rule.Sheet.Contents.Namespaces;
  end
  else Context := TCSSParserContext.Create(kHTMLStandardMode, True);
  if Around <> nil then
  begin
    Nesting := TCSSNestingType.kNesting;
    New := ParseRule(C.Text(0), Context, Namespaces, Nesting, TStyleRule(Around.Rule));
    if New = nil then
    begin
      { declarations alone }
      Parsed := ParseInlineStyle(C.Text(0), Context);
      if Parsed.Count > 0 then
        New := TStyleRuleNestedDeclarations.Create(Nesting, TStyleRule.Create(TStyleRule(Around.Rule).Selectors.Copy,
          Parsed));
    end;
  end
  else New := ParseRule(C.Text(0), Context, Namespaces);
  if New = nil then
    C.Throw(TDOMExceptionCode.kSyntaxError, 'the rule ''' + C.Text(0) + ''' is invalid and cannot be parsed.')
  else if New is TStyleRuleNamespace then
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, '''@namespace'' rules cannot be inserted inside a group rule.')
  else if New is TStyleRuleImport then
    C.Throw(TDOMExceptionCode.kHierarchyRequestError, '''@import'' rules cannot be inserted inside a group rule.')
  else
  begin
    Rule.InsertRule(New, Index);
    C.ReturnInt(Index);
  end;
end;

procedure SheetInsertRule(C: TCall);
begin
  InsertIntoSheet(C, C.Text(0), C.Int(1));
end;

{ addRule() of Internet Explorer: a selector and declarations as two texts. It always gives -1. }
procedure SheetAddRule(C: TCall);
var
  Text: UnicodeString;
  Index: Int64;
begin
  Text := C.Text(0) + ' { ' + C.Text(1);
  if C.Text(1) <> '' then Text := Text + ' ';
  if C.Has(2) then Index := C.Int(2) else Index := SheetOfCall(C).Contents.RuleCount;
  InsertIntoSheet(C, Text + '}', Index);
  C.ReturnInt(-1);
end;

{ A namespace cannot be deleted once there are rules that may use it. }
procedure SheetDeleteRule(C: TCall);
var
  Rules: TStyleRules;
  Each: TStyleRuleBase;
  Index: Int64;
begin
  if not MayLook(C, 'Cannot access StyleSheet to deleteRule') then Exit;
  Rules := SheetOfCall(C).Contents.AllRules;
  Index := C.Int(0);
  if Index >= Length(Rules) then
  begin
    if Rules = nil then C.Throw(TDOMExceptionCode.kIndexSizeError, 'Style sheet is empty (length 0).')
    else
      C.Throw(TDOMExceptionCode.kIndexSizeError, 'The index provided (' + NumberText(Index) +
        ') is larger than the maximum index (' + NumberText(High(Rules)) + ').');
    Exit;
  end;
  if Rules[Index] is TStyleRuleNamespace then
    for Each in Rules do
      if not (Each is TStyleRuleImport) and not (Each is TStyleRuleNamespace) and
        not (Each is TStyleRuleLayerStatement) then
      begin
        C.Throw(TDOMExceptionCode.kInvalidStateError, 'Failed to delete rule');
        Exit;
      end;
  SheetOfCall(C).DeleteRule(Index);
end;

procedure RuleDeleteRule(C: TCall);
begin
  if C.Int(0) >= Length(RuleOf(C).Rules) then
    C.Throw(TDOMExceptionCode.kIndexSizeError, 'the index ' + NumberText(C.Int(0)) +
      ' is greated than the length of the rule list.')
  else RuleOf(C).DeleteRule(C.Int(0));
end;

{ new CSSStyleSheet(...), which can only be used through adoptedStyleSheets. }
procedure NewSheet(C: TCall);
var
  Document: TDocument;
  Sheet: TCSSStyleSheet;
  Url: TGURL;
  Field: PIdlValue;
begin
  Document := WindowOfRealm(C.Realm).Document;
  Url := BaseUrl(Document);
  Field := nil;
  if C.Has(0) then Field := C.Args[0].Field('baseURL');
  if (Field <> nil) and not Field.IsNull then
  begin
    Url := CompleteUrl(Document, Field.Text);
    if not Url.IsValid then
    begin
      C.Throw(TDOMExceptionCode.kNotAllowedError, 'The ''baseURL'' provided in CSSStyleSheetInit is invalid.');
      Exit;
    end;
  end;
  Sheet := TCSSStyleSheet.Create(TStyleSheetContents.Create(NewSheetContext(Document, Url)), nil);
  Sheet.ConstructorDocument := Document;
  if C.Has(0) then
  begin
    Field := C.Args[0].Field('media');
    if Field <> nil then
      if Field.Obj is TMediaList then Sheet.MediaQueries := TMediaList(Field.Obj).Queries
      else Sheet.MediaQueries := TMediaQueryParser.ParseMediaQuerySet(Field.Text);
    Sheet.IsDisabled := C.Args[0].FieldFlag('disabled');
    Sheet.IsAlternate := C.Args[0].FieldFlag('alternate');
  end;
  C.Return(Sheet);
end;

procedure ReplaceSync(C: TCall);
begin
  if SheetOfCall(C).ConstructorDocument = nil then
    C.Throw(TDOMExceptionCode.kNotAllowedError, 'Can''t call replaceSync on non-constructed CSSStyleSheets.')
  else SheetOfCall(C).ReplaceText(C.Text(0));
end;

{ The same as replaceSync, but it gives a promise. Since @import is ignored there is nothing to wait for, and the
  promise is fulfilled at once. }
procedure Replace(C: TCall);
var
  Promise: TTagged;
begin
  if SheetOfCall(C).ConstructorDocument = nil then
  begin
    C.Throw(TDOMExceptionCode.kNotAllowedError, 'Can''t call replace on non-constructed CSSStyleSheets.');
    Exit;
  end;
  SheetOfCall(C).ReplaceText(C.Text(0));
  Promise := NewPromise;
  C.ReturnValue(Promise);
  ResolvePromise(Promise, C.Realm.Wrap(C.This));
end;

procedure GetOwnerRule(C: TCall);
begin
  C.Return(SheetOfCall(C).OwnerRule);
end;

procedure GetSheetType(C: TCall);
begin
  C.ReturnText('text/css');
end;

procedure GetSheetHref(C: TCall);
begin
  C.ReturnTextOrNull(SheetOfCall(C).Href, SheetOfCall(C).Href = '');
end;

procedure GetOwnerNode(C: TCall);
begin
  C.Return(SheetOfCall(C).OwnerNode);
end;

procedure GetParentOfSheet(C: TCall);
begin
  if SheetOfCall(C).OwnerRule = nil then C.ReturnNull else C.Return(SheetOfCall(C).OwnerRule.Sheet);
end;

procedure GetSheetTitle(C: TCall);
begin
  C.ReturnTextOrNull(SheetOfCall(C).Title, SheetOfCall(C).Title = '');
end;

procedure GetMedia(C: TCall);
begin
  C.Return(TRuleParent(C.This).Media);
end;

procedure GetSheetDisabled(C: TCall);
begin
  C.ReturnFlag(SheetOfCall(C).IsDisabled);
end;

procedure SetSheetDisabled(C: TCall);
begin
  SheetOfCall(C).IsDisabled := C.Flag(0);
  NoteChange;
end;

{ --- lists --- }

procedure ListLength(C: TCall);
begin
  C.ReturnInt(Length(TCSSRuleList(C.This).Items));
end;

{ IsMissing says to the caller that there is no such property, as opposed to one that is null. }
procedure ListItem(C: TCall);
var
  Items: TCSSRules;
begin
  Items := TCSSRuleList(C.This).Items;
  if C.Int(0) < Length(Items) then C.Return(Items[C.Int(0)])
  else
  begin
    C.IsMissing := True;
    C.ReturnNull;
  end;
end;

function CountRules(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TCSSRuleList(Obj).Items);
end;

procedure SheetsLength(C: TCall);
begin
  C.ReturnInt(Length(TStyleSheetList(C.This).Items));
end;

procedure SheetsItem(C: TCall);
var
  Items: TCSSStyleSheets;
begin
  Items := TStyleSheetList(C.This).Items;
  if C.Int(0) < Length(Items) then C.Return(Items[C.Int(0)])
  else
  begin
    C.IsMissing := True;
    C.ReturnNull;
  end;
end;

function CountSheets(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TStyleSheetList(Obj).Items);
end;

{ by the id of its style element }
procedure SheetByName(C: TCall);
var
  Each: TCSSStyleSheet;
begin
  for Each in TStyleSheetList(C.This).Items do
    if (Each.OwnerNode is TElement) and (TElement(Each.OwnerNode).HTMLTag = kStyleTag) and
      (UnicodeString(TElement(Each.OwnerNode).GetAttribute(TQualifiedName(kIdAttr))) = C.Text(0)) and
      (C.Text(0) <> '') then
    begin
      C.Return(Each);
      Exit;
    end;
  C.IsMissing := True;
end;

{ The list is made once and then kept with the document or the shadow root. }
procedure GetSheets(C: TCall);
var
  List: TScriptWrappable;
begin
  List := TNode(C.This).Parts['styleSheets'];
  if List = nil then
  begin
    List := TStyleSheetList.Create(TContainerNode(C.This));
    TNode(C.This).Parts['styleSheets'] := List;
  end;
  C.Return(List);
end;

{ adoptedStyleSheets = [...]. The values are copied into a new array, after all of them have been checked. }
procedure SetAdopted(C: TCall);
var
  Sheets: TCSSStyleSheets;
  Each: TCSSStyleSheet;
  Copy_: TTagged;
  Scope: TContainerNode;
begin
  Scope := TContainerNode(C.This);
  if not SheetsOfArray(C.Value(0), Sheets) then
  begin
    C.ThrowType('Failed to convert value to ''CSSStyleSheet''.');
    Exit;
  end;
  for Each in Sheets do
    if Each.ConstructorDocument = nil then
    begin
      C.Throw(TDOMExceptionCode.kNotAllowedError, 'Can''t adopt non-constructed stylesheets.');
      Exit;
    end
    else if Each.ConstructorDocument <> Scope.GetDocument then
    begin
      C.Throw(TDOMExceptionCode.kNotAllowedError, 'Sharing constructed stylesheets in multiple documents is not ' +
        'allowed');
      Exit;
    end;
  Copy_ := NewArray([]);
  Scope.Parts['adopted'] := TValueHolder.Create(Copy_);
  for Each in Sheets do ArrayPush(Copy_, C.Realm.Wrap(Each));
  NoteSheetsAround(Scope);
end;

procedure GetAdopted(C: TCall);
var
  V: TTagged;
begin
  V := AdoptedArray(TContainerNode(C.This));
  if V = UndefinedValue then
  begin
    V := NewArray([]);
    TNode(C.This).Parts['adopted'] := TValueHolder.Create(V);
  end;
  WatchAdoptedList(TContainerNode(C.This));
  C.ReturnValue(V);
end;

{ --- lists of media --- }

procedure GetMediaText(C: TCall);
var
  Queries: TMediaQuerySet;
begin
  Queries := TMediaList(C.This).Queries;
  if Queries = nil then C.ReturnText('') else C.ReturnText(Queries.MediaText);
end;

procedure SetMediaText(C: TCall);
begin
  TMediaList(C.This).SetQueries(TMediaQueryParser.ParseMediaQuerySet(C.Text(0)));
end;

{ An empty list if there are no queries. }
function MediaOf(Obj: TScriptWrappable): TMediaQueries;
begin
  if TMediaList(Obj).Queries = nil then Result := nil else Result := TMediaList(Obj).Queries.Queries;
end;

procedure GetMediaLength(C: TCall);
begin
  C.ReturnInt(Length(MediaOf(C.This)));
end;

function CountMedia(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(MediaOf(Obj));
end;

procedure MediaItem(C: TCall);
var
  Queries: TMediaQueries;
begin
  Queries := MediaOf(C.This);
  if C.Int(0) < Length(Queries) then C.ReturnText(Queries[C.Int(0)].CssText)
  else
  begin
    C.IsMissing := True;
    C.ReturnNull;
  end;
end;

{ the one query in Text, or nil }
function OneQuery(const Text: UnicodeString): TMediaQuery;
var
  Parsed: TMediaQuerySet;
begin
  Parsed := TMediaQueryParser.ParseMediaQuerySet(Text);
  if Length(Parsed.Queries) = 1 then Result := Parsed.Queries[0] else Result := nil;
end;

{ Adds a query if it is not there yet. }
procedure AppendMedium(C: TCall);
var
  New, Each: TMediaQuery;
  Queries: TMediaQueries;
begin
  New := OneQuery(C.Text(0));
  if New = nil then Exit;
  Queries := Copy(MediaOf(C.This));
  for Each in Queries do
    if Each.CssText = New.CssText then Exit;
  Insert(New, Queries, Length(Queries));
  TMediaList(C.This).SetQueries(TMediaQuerySet.Create(Queries));
end;

{ Takes out all that read the same. }
procedure DeleteMedium(C: TCall);
var
  Old: TMediaQuery;
  Queries: TMediaQueries;
  I: SizeInt;
  WasFound: Boolean;
begin
  Old := OneQuery(C.Text(0));
  if Old = nil then Exit;
  Queries := Copy(MediaOf(C.This));
  WasFound := False;
  for I := High(Queries) downto 0 do
    if Queries[I].CssText = Old.CssText then
    begin
      Delete(Queries, I, 1);
      WasFound := True;
    end;
  if WasFound then TMediaList(C.This).SetQueries(TMediaQuerySet.Create(Queries))
  else C.Throw(TDOMExceptionCode.kNotFoundError, 'Failed to delete ''' + C.Text(0) + '''.');
end;

{ --- the kinds of rules --- }

procedure GetSelectorText(C: TCall);
begin
  C.ReturnText(RuleOf(C).Rule.PreludeText);
end;

{ A text that is no selector is ignored without an error. }
procedure SetSelectorText(C: TCall);
var
  Rule, Around: TCSSRule;
  Options: TSelectorParserOptions;
  Stream: TCSSParserTokenStream;
  Selectors: TCSSSelectors;
begin
  Rule := RuleOf(C);
  Options.Context := Rule.Style.Context;
  if Rule.Sheet <> nil then Options.Namespaces := Rule.Sheet.Contents.Namespaces;
  Around := Rule.Parent;
  while (Around <> nil) and not (Around.Rule is TStyleRule) do Around := Around.Parent;
  if Around <> nil then
  begin
    Options.NestingType := TCSSNestingType.kNesting;
    Options.ParentRule := TStyleRule(Around.Rule);
  end;
  Stream.Init(C.Text(0));
  Selectors := ParseSelector(Stream, Options);
  if Selectors = nil then Exit;
  TStyleRule(Rule.Rule).Selectors := TCSSSelectorList.Create(Selectors);
  NoteChange;
end;

{ without the name of the rule and the space behind it }
function AfterName(const Prelude: UnicodeString): UnicodeString;
var
  At: SizeInt;
begin
  At := Pos(' ', Prelude);
  if At = 0 then Result := '' else Result := Copy(Prelude, At + 1, MaxInt);
end;

procedure GetConditionText(C: TCall);
begin
  C.ReturnText(AfterName(RuleOf(C).Rule.PreludeText));
end;

{ Only if the rule has one query; with several there is no single answer. }
procedure GetContainerName(C: TCall);
var
  Queries: TContainerQueries;
begin
  Queries := TStyleRuleContainer(RuleOf(C).Rule).Queries;
  if Length(Queries) = 1 then C.ReturnText(SerializeIdentifier(UnicodeString(Queries[0].Name))) else C.ReturnText('');
end;

procedure GetContainerQuery(C: TCall);
var
  Queries: TContainerQueries;
begin
  Queries := TStyleRuleContainer(RuleOf(C).Rule).Queries;
  if (Length(Queries) = 1) and (Queries[0].Query <> nil) then C.ReturnText(Queries[0].Query.Serialize)
  else C.ReturnText('');
end;

procedure GetKeyText(C: TCall);
begin
  C.ReturnText(RuleOf(C).Rule.PreludeText);
end;

{ Reads "from", "to" and percentages with commas between them. nil if it is anything else. }
function KeysOf(const Text: UnicodeString): TKeyframeOffsets;
var
  Stream: TCSSParserTokenStream;
begin
  Stream.Init(Text);
  Stream.ConsumeWhitespace;
  Result := ConsumeKeyframeKeyList(Stream, TCSSParserContext.Create(kHTMLStandardMode, True));
  if not Stream.AtEnd then Result := nil;
end;

procedure SetKeyText(C: TCall);
var
  Keys: TKeyframeOffsets;
begin
  Keys := KeysOf(C.Text(0));
  if Keys = nil then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'The key ''' + C.Text(0) + ''' is invalid and cannot be parsed');
    Exit;
  end;
  TStyleRuleKeyframe(RuleOf(C).Rule).Keys := Keys;
  NoteChange;
end;

procedure GetKeyframesName(C: TCall);
begin
  C.ReturnText(UnicodeString(TStyleRuleKeyframes(RuleOf(C).Rule).Name));
end;

procedure SetKeyframesName(C: TCall);
begin
  TStyleRuleKeyframes(RuleOf(C).Rule).Name := TAtomicString.Create(C.Text(0));
  NoteChange;
end;

procedure GetKeyframesLength(C: TCall);
begin
  C.ReturnInt(Length(RuleOf(C).Rules));
end;

function CountKeyframes(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TCSSRule(Obj).Rules);
end;

{ A rule @keyframes can be used like an array of its frames. }
procedure KeyframeItem(C: TCall);
begin
  if C.Int(0) < Length(RuleOf(C).Rules) then C.Return(RuleOf(C).Rules[C.Int(0)]) else C.IsMissing := True;
end;

{ the last with these keys. -1 if there is none }
function KeyframeWith(C: TCall): LongInt;
var
  Wanted, Keys: TKeyframeOffsets;
  Rules: TCSSRules;
  I: LongInt;
  IsSame: Boolean;
begin
  Rules := RuleOf(C).Rules;
  Wanted := KeysOf(C.Text(0));
  if Wanted = nil then Exit(-1);
  for Result := High(Rules) downto 0 do
  begin
    Keys := TStyleRuleKeyframe(Rules[Result].Rule).Keys;
    if Length(Keys) <> Length(Wanted) then Continue;
    IsSame := True;
    for I := 0 to High(Keys) do
      if (Keys[I].Offset <> Wanted[I].Offset) or (Keys[I].RangeName <> Wanted[I].RangeName) then IsSame := False;
    if IsSame then Exit;
  end;
  Result := -1;
end;

procedure FindRule(C: TCall);
var
  I: LongInt;
begin
  I := KeyframeWith(C);
  if I < 0 then C.ReturnNull else C.Return(RuleOf(C).Rules[I]);
end;

procedure DeleteKeyframe(C: TCall);
var
  I: LongInt;
begin
  I := KeyframeWith(C);
  if I >= 0 then RuleOf(C).DeleteRule(I);
end;

{ A frame can only be parsed within @keyframes, so one is put around the text. }
procedure AppendRule(C: TCall);
var
  Parsed: TStyleRuleBase;
begin
  Parsed := ParseRule('@keyframes a {' + C.Text(0) + '}', RuleOf(C).Style.Context);
  if (Parsed is TStyleRuleKeyframes) and (Length(TStyleRuleKeyframes(Parsed).ChildRules) = 1) then
    RuleOf(C).InsertRule(TStyleRuleKeyframes(Parsed).ChildRules[0], Length(RuleOf(C).Rules));
end;

procedure GetImportHref(C: TCall);
begin
  C.ReturnText(TStyleRuleImport(RuleOf(C).Rule).Href);
end;

procedure GetImportedSheet(C: TCall);
begin
  C.Return(RuleOf(C).Imported);
end;

procedure GetImportLayer(C: TCall);
var
  Rule: TStyleRuleImport;
begin
  Rule := TStyleRuleImport(RuleOf(C).Rule);
  C.ReturnTextOrNull(LayerNameText(Rule.Layer), Rule.Layer = nil);
end;

procedure GetImportSupports(C: TCall);
var
  Rule: TStyleRuleImport;
begin
  Rule := TStyleRuleImport(RuleOf(C).Rule);
  C.ReturnTextOrNull(Rule.SupportsText, not Rule.HasSupports);
end;

procedure GetLayerName(C: TCall);
begin
  C.ReturnText(LayerNameText(TStyleRuleLayerBlock(RuleOf(C).Rule).Name));
end;

procedure GetLayerNames(C: TCall);
var
  Names: TLayerNames;
  Texts: array of UnicodeString;
  I: LongInt;
begin
  Names := TStyleRuleLayerStatement(RuleOf(C).Rule).Names;
  SetLength(Texts, Length(Names));
  for I := 0 to High(Names) do Texts[I] := LayerNameText(Names[I]);
  C.ReturnTexts(Texts);
end;

procedure GetNamespaceUri(C: TCall);
begin
  C.ReturnText(UnicodeString(TStyleRuleNamespace(RuleOf(C).Rule).URI));
end;

procedure GetPrefix(C: TCall);
begin
  C.ReturnText(UnicodeString(TStyleRuleNamespace(RuleOf(C).Rule).Prefix));
end;

{ One procedure for all attributes of @property. Which one is asked for is in C.Member. }
procedure GetPropertyRule(C: TCall);
var
  Rule: TStyleRuleProperty;
  ID: TCSSPropertyID;
begin
  Rule := TStyleRuleProperty(RuleOf(C).Rule);
  case C.Member.Code of
    CSSPropertyRule_name: C.ReturnText(UnicodeString(Rule.Name));
    CSSPropertyRule_inherits: C.ReturnFlag(Rule.Inherits_);
    CSSPropertyRule_syntax:
      if Rule.Properties.GetPropertyCSSValue(TCSSPropertyID.kSyntax) is TCSSStringValue then
        C.ReturnText(TCSSStringValue(Rule.Properties.GetPropertyCSSValue(TCSSPropertyID.kSyntax)).Value)
      else C.ReturnText('');
    else
    begin
      ID := TCSSPropertyID.kInitialValue;
      C.ReturnTextOrNull(PropertyValueText(Rule.Properties, ID), Rule.Properties.FindPropertyIndex(ID) < 0);
    end;
  end;
end;

{ The attributes of @counter-style are the texts of its descriptors. }
procedure GetCounterStyle(C: TCall);
var
  Rule: TStyleRuleCounterStyle;
begin
  Rule := TStyleRuleCounterStyle(RuleOf(C).Rule);
  case C.Member.Code of
    CSSCounterStyleRule_name: C.ReturnText(UnicodeString(Rule.Name));
    CSSCounterStyleRule_additiveSymbols: C.ReturnText(PropertyValueText(Rule.Properties,
      TCSSPropertyID.kAdditiveSymbols));
    CSSCounterStyleRule_speakAs: C.ReturnText(PropertyValueText(Rule.Properties, TCSSPropertyID.kSpeakAs));
    else C.ReturnText(PropertyValueText(Rule.Properties, CssPropertyID(UnicodeString(C.Member.Name))));
  end;
end;

{ start and end of @scope: selectors, or null. }
procedure GetScopeEnd(C: TCall);
var
  Scope: TStyleScope;
begin
  Scope := TStyleRuleScope(RuleOf(C).Rule).StyleScope;
  if C.Member.Code = CSSScopeRule_start then
    if Scope.From = nil then C.ReturnNull else C.ReturnText(Scope.From.PreludeText)
  else if Scope.To_ = nil then C.ReturnNull
  else C.ReturnText(TStyleRule.Create(Scope.To_).PreludeText);
end;

procedure RegisterStyleSheets;
const
  kCounterParts: array[0..10] of LongInt = (CSSCounterStyleRule_name, CSSCounterStyleRule_system,
    CSSCounterStyleRule_symbols, CSSCounterStyleRule_additiveSymbols, CSSCounterStyleRule_negative,
    CSSCounterStyleRule_prefix, CSSCounterStyleRule_suffix, CSSCounterStyleRule_range, CSSCounterStyleRule_pad,
    CSSCounterStyleRule_speakAs, CSSCounterStyleRule_fallback);
var
  S: PSpecialHandlers;
  Code: LongInt;
begin
  Getter(CSSRule_cssText, GetCssText);
  Getter(CSSRule_parentRule, GetParentRule);
  Getter(CSSRule_parentStyleSheet, GetParentSheet);
  Getter(CSSRule_type, GetRuleType);
  Attribute(CSSStyleRule_selectorText, GetSelectorText, SetSelectorText);
  Getter(CSSStyleRule_style, GetRuleStyle);
  Getter(CSSStyleRule_cssRules, GetCssRules);
  Method(CSSStyleRule_insertRule, InsertIntoRule);
  Method(CSSStyleRule_deleteRule, RuleDeleteRule);
  Getter(CSSGroupingRule_cssRules, GetCssRules);
  Method(CSSGroupingRule_insertRule, InsertIntoRule);
  Method(CSSGroupingRule_deleteRule, RuleDeleteRule);
  Getter(CSSConditionRule_conditionText, GetConditionText);
  Getter(CSSMediaRule_media, GetMedia);
  Getter(CSSContainerRule_containerName, GetContainerName);
  Getter(CSSContainerRule_containerQuery, GetContainerQuery);
  Attribute(CSSKeyframeRule_keyText, GetKeyText, SetKeyText);
  Getter(CSSKeyframeRule_style, GetRuleStyle);
  Attribute(CSSKeyframesRule_name, GetKeyframesName, SetKeyframesName);
  Getter(CSSKeyframesRule_cssRules, GetCssRules);
  Getter(CSSKeyframesRule_length, GetKeyframesLength);
  Method(CSSKeyframesRule_appendRule, AppendRule);
  Method(CSSKeyframesRule_deleteRule, DeleteKeyframe);
  Method(CSSKeyframesRule_findRule, FindRule);
  Getter(CSSFontFaceRule_style, GetRuleStyle);
  Getter(CSSNestedDeclarations_style, GetRuleStyle);
  Getter(CSSImportRule_href, GetImportHref);
  Getter(CSSImportRule_media, GetMedia);
  Getter(CSSImportRule_styleSheet, GetImportedSheet);
  Getter(CSSImportRule_layerName, GetImportLayer);
  Getter(CSSImportRule_supportsText, GetImportSupports);
  Getter(CSSLayerBlockRule_name, GetLayerName);
  Getter(CSSLayerStatementRule_nameList, GetLayerNames);
  Getter(CSSNamespaceRule_namespaceURI, GetNamespaceUri);
  Getter(CSSNamespaceRule_prefix, GetPrefix);
  Getter(CSSPropertyRule_name, GetPropertyRule);
  Getter(CSSPropertyRule_syntax, GetPropertyRule);
  Getter(CSSPropertyRule_inherits, GetPropertyRule);
  Getter(CSSPropertyRule_initialValue, GetPropertyRule);
  for Code in kCounterParts do Getter(Code, GetCounterStyle);
  Getter(CSSScopeRule_start, GetScopeEnd);
  Getter(CSSScopeRule_end, GetScopeEnd);
  S := SpecialHandlers(iCSSKeyframesRule);
  S.Length := CountKeyframes;
  S.Item := KeyframeItem;
  ShowInterface(iCSSSupportsRule);
  ShowInterface(iCSSStartingStyleRule);
  ShowInterface(iCSSPageRule);

  Method(CSSStyleSheet_constructor, NewSheet);
  Getter(CSSStyleSheet_cssRules, GetCssRules);
  Getter(CSSStyleSheet_rules, GetCssRules);
  Getter(CSSStyleSheet_ownerRule, GetOwnerRule);
  Method(CSSStyleSheet_insertRule, SheetInsertRule);
  Method(CSSStyleSheet_deleteRule, SheetDeleteRule);
  Method(CSSStyleSheet_removeRule, SheetDeleteRule);
  Method(CSSStyleSheet_addRule, SheetAddRule);
  Method(CSSStyleSheet_replace, Replace);
  Method(CSSStyleSheet_replaceSync, ReplaceSync);
  Getter(StyleSheet_type, GetSheetType);
  Getter(StyleSheet_href, GetSheetHref);
  Getter(StyleSheet_ownerNode, GetOwnerNode);
  Getter(StyleSheet_parentStyleSheet, GetParentOfSheet);
  Getter(StyleSheet_title, GetSheetTitle);
  Getter(StyleSheet_media, GetMedia);
  Attribute(StyleSheet_disabled, GetSheetDisabled, SetSheetDisabled);

  Getter(CSSRuleList_length, ListLength);
  Method(CSSRuleList_item, ListItem);
  S := SpecialHandlers(iCSSRuleList);
  S.Length := CountRules;
  S.Item := ListItem;
  Getter(StyleSheetList_length, SheetsLength);
  Method(StyleSheetList_item, SheetsItem);
  S := SpecialHandlers(iStyleSheetList);
  S.Length := CountSheets;
  S.Item := SheetsItem;
  S.Named := SheetByName;
  Getter(DocumentOrShadowRoot_styleSheets, GetSheets);
  Attribute(DocumentOrShadowRoot_adoptedStyleSheets, GetAdopted, SetAdopted);

  Attribute(MediaList_mediaText, GetMediaText, SetMediaText);
  Getter(MediaList_length, GetMediaLength);
  Method(MediaList_item, MediaItem);
  Method(MediaList_appendMedium, AppendMedium);
  Method(MediaList_deleteMedium, DeleteMedium);
  S := SpecialHandlers(iMediaList);
  S.Length := CountMedia;
  S.Item := MediaItem;
end;

end.
