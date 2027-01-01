{ blink.style_cascade - of all declarations that match an element, finds for
  each property the one that wins, puts in what var() and its like stand for,
  and gives it to the style. After Chromium 150's
  third_party/blink/renderer/core/css/resolver/style_cascade.*,
  css/resolver/cascade_map.*, css/resolver/cascade_priority.h,
  css/resolver/cascade_resolver.*, css/resolver/cascade_expansion.* and
  css/resolver/cascade_filter.h. Copyright 2019-2025 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - There are no animations, no shadow trees, no position-try and no @apply.
  - A function that the page made, such as --double(2px), is as one that is
    not declared.
  - What comes from attr() is not marked, so it may be in url().
  - The list of declarations of a property holds all of them, and not one for
    each origin and layer. }
unit blink.style_cascade;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.vector, blink.hash_map, blink.atomic_string, blink.css_property_names, blink.css_property_value,
  blink.css_tokenizer, blink.css_parser_context, blink.css_value, blink.css_unparsed_values, blink.media_query,
  blink.conditional_exp_node, blink.element_rule_collector, blink.style_resolver_state;

type
  { a declaration and how much it counts }
  TCascadePriority = record
    { the greater wins. From the top: origin, is it in style="...", layer, rule and place in the rule }
    Key: QWord;
    Origin: TCascadeOrigin;
    IsImportant, IsApplied: Boolean;
    { numbers in the match result and in the rule }
    Rule, Declaration: LongInt;
    constructor Create(AOrigin: TCascadeOrigin; AIsImportant, IsInlineStyle: Boolean; LayerOrder: Word; ARule,
      ADeclaration: LongInt);
    { without what is within a layer }
    function ForLayerComparison: QWord; inline;
  end;
  PCascadePriority = ^TCascadePriority;

  { the declarations of each property, those that count most first }
  TCascadeMap = class
  private const
    kNone = -1;
  private type
    TEntry = record
      Priority: TCascadePriority;
      Next: LongInt;
    end;
    TCustomMap = THashMap<TAtomicString, LongInt>;
  private
    FEntries: array of TEntry;
    FCount: LongInt;
    FHeads: array[TCSSPropertyID] of LongInt;
    FUsed: array[0..(Ord(High(TCSSPropertyID)) div 64)] of QWord;
    FCustom: TCustomMap;
    procedure Insert(var Head: LongInt; const Priority: TCascadePriority);
    function HeadOf(ID: TCSSPropertyID; const CustomName: TAtomicString): LongInt;
  public
    constructor Create;
    procedure Reset;
    procedure ClearAppliedFlags;
    procedure Add(ID: TCSSPropertyID; const Priority: TCascadePriority); overload;
    procedure Add(const CustomName: TAtomicString; const Priority: TCascadePriority); overload;
    function Has(ID: TCSSPropertyID): Boolean; inline;
    { the first property from ID on that has declarations. kInvalid if there is none }
    function NextUsed(ID: TCSSPropertyID): TCSSPropertyID;
    { These give nil if there is none. CustomName counts if ID is kVariable }
    function Find(ID: TCSSPropertyID): PCascadePriority; overload; inline;
    function Find(ID: TCSSPropertyID; const CustomName: TAtomicString): PCascadePriority; overload;
    { of that origin or a lesser one }
    function FindOrigin(ID: TCSSPropertyID; const CustomName: TAtomicString; Origin: TCascadeOrigin): PCascadePriority;
    { of a lesser layer }
    function FindRevertLayer(ID: TCSSPropertyID; const CustomName: TAtomicString; const From: TCascadePriority):
      PCascadePriority;
    { of the next lesser rule }
    function FindRevertRule(ID: TCSSPropertyID; const CustomName: TAtomicString; const From: TCascadePriority):
      PCascadePriority;
    { of the properties that the page made }
    property Custom: TCustomMap read FCustom;
  end;

  { It may be used again for the next element }
  TStyleCascade = class(TConditionalExpNodeVisitor)
  private type
    TNodeKind = (kProperty, kAttribute);
    { something whose value is being looked for }
    TCycleNode = record
      Kind: TNodeKind;
      ID: TCSSPropertyID;
      Name: TAtomicString;
    end;

    { which properties are left out for now }
    TFilter = record
      Flag: TCSSPropertyFlag;
      { leaves out those with the flag, or those without it }
      RejectsWith: Boolean;
    end;

    { the text of a value while it is put together }
    TTokenSequence = record
      Text: UnicodeString;
      Last, LastNonWhitespace: TCSSParserToken;
      Features: TVariableDataFeatures;
      IsAnimationTainted: Boolean;
      procedure Init;
      procedure AppendToken(const Token: TCSSParserToken; const Original: UnicodeString);
      { These are False if the value becomes too long }
      function Append(const Value: UnicodeString): Boolean;
      function AppendData(Data: TCSSVariableData): Boolean;
      function AppendFallback(const Other: TTokenSequence): Boolean;
      function BuildData: TCSSVariableData;
    end;
  private const
    kNotFound = High(LongInt);
  private
    FMap: TCascadeMap;
    FMatches: TMatchResult;
    FState: TStyleResolverState;
    FFilter: TFilter;
    FHasRejected: Boolean;
    { was a property such as margin-inline-start among them? }
    FDependsOnDirection: Boolean;
    FZoomChanged: Boolean;
    FStack: TVector<TCycleNode>;
    FCycleStart, FCycleEnd: LongInt;
    { what the parts of a shorthand with var() are, for the value that was asked for last }
    FCachedShorthand: TCSSPendingSubstitutionValue;
    FCachedProperties: TCSSPropertyValues;
    FConditionContext: TCSSParserContext;

    function Rejects(ID: TCSSPropertyID): Boolean;
    function DetectCycle(Kind: TNodeKind; ID: TCSSPropertyID; const Name: TAtomicString): Boolean;
    function InCycle: Boolean; inline;
    procedure Lock(Kind: TNodeKind; ID: TCSSPropertyID; const Name: TAtomicString);
    procedure Unlock;

    function ResolveSurrogate(ID: TCSSPropertyID): TCSSPropertyID;
    procedure Collect;
    procedure AddExplicitDefaults;
    procedure ApplyWith(Flag: TCSSPropertyFlag; RejectsWith: Boolean);
    procedure ApplyCascadeAffecting;
    procedure ApplyViewportUnitAffecting;
    procedure ApplyWideOverlapping;
    procedure ApplyRest;
    procedure LookupAndApply(ID: TCSSPropertyID);
    procedure LookupAndApplyCustom(const Name: TAtomicString);
    procedure ApplyDeclaration(ID: TCSSPropertyID; const Name: TAtomicString; Priority: PCascadePriority);

    function ValueAt(Priority: PCascadePriority): TCSSValue;
    function ContextOf(Value: TCSSUnparsedDeclarationValue): TCSSParserContext;
    function RegistrationOf(const Name: TAtomicString): TObject;
    function Resolve(ID: TCSSPropertyID; const Name: TAtomicString; Value: TCSSValue; const Priority:
      TCascadePriority): TCSSValue;
    procedure NoteAuthorStyle(ID: TCSSPropertyID);
    function ResolveSubstitutions(ID: TCSSPropertyID; const Name: TAtomicString; Value: TCSSValue): TCSSValue;
    function ResolveCustomProperty(const Name: TAtomicString; Declaration: TCSSUnparsedDeclarationValue): TCSSValue;
    function ResolveVariableReference(ID: TCSSPropertyID; Value: TCSSUnparsedDeclarationValue): TCSSValue;
    function ResolvePendingSubstitution(ID: TCSSPropertyID; Value: TCSSPendingSubstitutionValue): TCSSValue;
    { nil if it leads nowhere }
    function ResolveVariableData(Data: TCSSVariableData; Context: TCSSParserContext): TCSSVariableData;

    { These add to Target what stands in Stream until Stop. False if it leads nowhere. The guard is around them }
    function ResolveTokens(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Stop: TCSSParserTokenType;
      var Target: TTokenSequence): Boolean;
    function ResolveVar(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target: TTokenSequence):
      Boolean;
    function ResolveEnv(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target: TTokenSequence):
      Boolean;
    function ResolveAttr(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target: TTokenSequence):
      Boolean;
    function ResolveAutoBase(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
      TTokenSequence): Boolean;
    function ResolveIf(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target: TTokenSequence):
      Boolean;
    { Data, or if it is nil what stands after the comma }
    function AppendDataWithFallback(Data: TCSSVariableData; var Stream: TCSSParserTokenStream; Context:
      TCSSParserContext; var Target: TTokenSequence): Boolean;

    { nil if it has none }
    function VariableData(const Name: TAtomicString): TCSSVariableData;
    function DataOf(Style: TObject; const Name: TAtomicString): TCSSVariableData;
    function ResolveLikeVar(const Name: TAtomicString): TCSSVariableData;
    function KeywordData(const Name: TAtomicString; Keyword: TCSSWideKeyword): TCSSVariableData;
    { as the property Name has it after it was computed }
    function ResolveTyped(Data: TCSSVariableData; const Name: TAtomicString): TCSSVariableData;
    { nil if it is no number }
    function CoerceIntoNumericValue(Value: TCSSUnparsedDeclarationValue): TCSSValue;
    function EvaluateStyleFeature(Node: TMediaQueryFeatureExpNode): TKleeneValue;
    function EvaluateIfCondition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    { forgets all that was before }
    procedure Reset;
    { forgets all declarations but the first Count of those that MatchResult has }
    procedure Rewind(Count: SizeInt);
    { of the declaration that has decided about ID. kNone if there was none }
    function OriginOf(ID: TCSSPropertyID): TCascadeOrigin;
    { to be filled before Apply }
    function MatchResult: PMatchResult; inline;
    { sets State.Style }
    procedure Apply(State: TStyleResolverState);
    { for a question in if() }
    function EvaluateFeature(Node: TConditionalExpNode): TKleeneValue; override;
  end;

implementation

uses
  blink.string_view, blink.string_functions, blink.css_value_keywords, blink.css_unit_type, blink.css_parser_mode,
  blink.css_property_value_set, blink.css_primitive_value, blink.css_syntax_definition, blink.css_property_parser,
  blink.css_variable_parser, blink.css_if_parser, blink.css_direction_aware_resolver, blink.media_query_evaluator,
  blink.property_registration, blink.computed_value, blink.computed_style, blink.computed_style_constants,
  blink.selector_checker, blink.rule_set, blink.style_builder, blink.qualified_name, blink.attribute, blink.form_state,
  blink.dom;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

{ --- TCascadePriority }

{ Puts all that decides which declaration wins into one number. What counts most is in the highest bits: the origin,
  then the style attribute, the layer, the rule and at last the place within the rule. }
constructor TCascadePriority.Create(AOrigin: TCascadeOrigin; AIsImportant, IsInlineStyle: Boolean; LayerOrder: Word;
  ARule, ADeclaration: LongInt);
var Origin4, Layer: QWord;
begin
  Origin := AOrigin;
  IsImportant := AIsImportant;
  IsApplied := False;
  Rule := ARule;
  Declaration := ADeclaration;
  Origin4 := Ord(AOrigin);
  Layer := LayerOrder;
  { then the browser wins over the user, the user over the page, and the first layer over the last }
  if AIsImportant then
  begin
    Origin4 := Origin4 xor $F;
    Layer := Layer xor $FFFF;
  end;
  Key := (Origin4 shl 57) or (QWord(Ord(IsInlineStyle)) shl 56) or (Layer shl 40) or (QWord(ARule) shl 20) or
    QWord(ADeclaration);
end;

{ Without the rule and the place in it. }
function TCascadePriority.ForLayerComparison: QWord;
begin
  Result := Key shr 40;
end;

{ --- TCascadeMap }

{ For each property a chain of its declarations, the strongest first. All are kept, since "revert" asks for the next
  one. }
constructor TCascadeMap.Create;
var ID: TCSSPropertyID;
begin
  for ID := Low(FHeads) to High(FHeads) do FHeads[ID] := kNone;
end;

{ Empties only the properties that were used, as this happens for every element. }
procedure TCascadeMap.Reset;
var ID: TCSSPropertyID;
begin
  ID := NextUsed(Low(TCSSPropertyID));
  while ID <> P.kInvalid do
  begin
    FHeads[ID] := kNone;
    if ID = High(TCSSPropertyID) then Break;
    ID := NextUsed(Succ(ID));
  end;
  FillChar(FUsed, SizeOf(FUsed), 0);
  FCustom.Clear;
  FCount := 0;
end;

procedure TCascadeMap.ClearAppliedFlags;
var I: LongInt;
begin
  for I := 0 to FCount - 1 do FEntries[I].Priority.IsApplied := False;
end;

{ Puts the declaration into its place in the chain. }
procedure TCascadeMap.Insert(var Head: LongInt; const Priority: TCascadePriority);
var Before, After: LongInt;
begin
  if FCount = Length(FEntries) then SetLength(FEntries, FCount * 2 + 64);
  Before := kNone;
  After := Head;
  while (After <> kNone) and (FEntries[After].Priority.Key > Priority.Key) do
  begin
    Before := After;
    After := FEntries[After].Next;
  end;
  FEntries[FCount].Priority := Priority;
  FEntries[FCount].Next := After;
  if Before = kNone then Head := FCount else FEntries[Before].Next := FCount;
  Inc(FCount);
end;

procedure TCascadeMap.Add(ID: TCSSPropertyID; const Priority: TCascadePriority);
begin
  { A bit for each property, so that the used ones are found quickly. }
  FUsed[Ord(ID) shr 6] := FUsed[Ord(ID) shr 6] or (QWord(1) shl (Ord(ID) and 63));
  Insert(FHeads[ID], Priority);
end;

procedure TCascadeMap.Add(const CustomName: TAtomicString; const Priority: TCascadePriority);
begin
  Insert(FCustom.Insert(CustomName, kNone).StoredValue.Value, Priority);
end;

function TCascadeMap.Has(ID: TCSSPropertyID): Boolean;
begin
  Result := FHeads[ID] <> kNone;
end;

{ The next property from ID on that has a declaration, or kInvalid. }
function TCascadeMap.NextUsed(ID: TCSSPropertyID): TCSSPropertyID;
var
  Place: LongInt;
  Bits: QWord;
begin
  Place := Ord(ID) shr 6;
  Bits := FUsed[Place] and (High(QWord) shl (Ord(ID) and 63));
  while Bits = 0 do
  begin
    Inc(Place);
    if Place > High(FUsed) then Exit(P.kInvalid);
    Bits := FUsed[Place];
  end;
  Result := TCSSPropertyID(Place * 64 + LongInt(BsfQWord(Bits)));
end;

{ Properties of the page's own, such as --color, are found by name. }
function TCascadeMap.HeadOf(ID: TCSSPropertyID; const CustomName: TAtomicString): LongInt;
var Entry: TCustomMap.PEntry;
begin
  if ID <> P.kVariable then Exit(FHeads[ID]);
  Entry := FCustom.Find(CustomName);
  if Entry = nil then Result := kNone else Result := Entry.Value;
end;

function TCascadeMap.Find(ID: TCSSPropertyID): PCascadePriority;
begin
  if FHeads[ID] = kNone then Result := nil else Result := @FEntries[FHeads[ID]].Priority;
end;

function TCascadeMap.Find(ID: TCSSPropertyID; const CustomName: TAtomicString): PCascadePriority;
var Head: LongInt;
begin
  Head := HeadOf(ID, CustomName);
  if Head = kNone then Result := nil else Result := @FEntries[Head].Priority;
end;

{ For "revert": the strongest one that is not from the page but, say, from the browser. }
function TCascadeMap.FindOrigin(ID: TCSSPropertyID; const CustomName: TAtomicString; Origin: TCascadeOrigin):
  PCascadePriority;
var Place: LongInt;
begin
  Place := HeadOf(ID, CustomName);
  while Place <> kNone do
  begin
    Result := @FEntries[Place].Priority;
    if Result.Origin <= Origin then Exit;
    Place := FEntries[Place].Next;
  end;
  Result := nil;
end;

{ For "revert-layer": the strongest one in a layer below. }
function TCascadeMap.FindRevertLayer(ID: TCSSPropertyID; const CustomName: TAtomicString; const From:
  TCascadePriority): PCascadePriority;
var Place: LongInt;
begin
  Place := HeadOf(ID, CustomName);
  while Place <> kNone do
  begin
    Result := @FEntries[Place].Priority;
    if Result.ForLayerComparison < From.ForLayerComparison then Exit;
    Place := FEntries[Place].Next;
  end;
  Result := nil;
end;

{ For "revert-rule": the strongest one in another rule below. }
function TCascadeMap.FindRevertRule(ID: TCSSPropertyID; const CustomName: TAtomicString; const From:
  TCascadePriority): PCascadePriority;
var Place: LongInt;
begin
  Place := HeadOf(ID, CustomName);
  while Place <> kNone do
  begin
    Result := @FEntries[Place].Priority;
    if (Result.Key < From.Key) and (Result.Rule <> From.Rule) then Exit;
    Place := FEntries[Place].Next;
  end;
  Result := nil;
end;

{ --- TStyleCascade.TTokenSequence }

{ Collects the text of a value while its var() are being replaced. }
procedure TStyleCascade.TTokenSequence.Init;
begin
  Self := Default(TTokenSequence);
  Last := TCSSParserToken.Create(kEOFToken);
  LastNonWhitespace := Last;
end;

{ Between two pieces that would be read as one, a comment is put. So var(--a)var(--b) with 1 and px does not become 1px.
  }
procedure TStyleCascade.TTokenSequence.AppendToken(const Token: TCSSParserToken; const Original: UnicodeString);
begin
  Features := Features + ExtractFeatures(Token);
  if NeedsInsertedComment(Last, Token) then Text := Text + '/**/';
  Last := Token;
  if not (Token.GetType in [kWhitespaceToken, kCommentToken]) then LastNonWhitespace := Token;
  Text := Text + Original;
end;

function TStyleCascade.TTokenSequence.Append(const Value: UnicodeString): Boolean;
var
  Tokenizer: TCSSTokenizer;
  Token: TCSSParserToken;
  IsFirst: Boolean;
begin
  { Variables that contain others several times could grow without end. }
  if Length(Text) + Length(Value) > kMaxVariableLength then Exit(False);
  Tokenizer.Init(Value);
  IsFirst := True;
  while True do
  begin
    Token := Tokenizer.TokenizeSingleWithComments;
    if Token.GetType = kEOFToken then Break;
    Features := Features + ExtractFeatures(Token);
    if IsFirst and NeedsInsertedComment(Last, Token) then Text := Text + '/**/';
    IsFirst := False;
    Last := Token;
    if not (Token.GetType in [kWhitespaceToken, kCommentToken]) then LastNonWhitespace := Token;
  end;
  Text := Text + Value;
  Result := True;
end;

function TStyleCascade.TTokenSequence.AppendData(Data: TCSSVariableData): Boolean;
begin
  Result := Append(Data.Text);
  IsAnimationTainted := IsAnimationTainted or Data.IsAnimationTainted;
end;

{ What stands behind the comma in var(--name, ...). }
function TStyleCascade.TTokenSequence.AppendFallback(const Other: TTokenSequence): Boolean;
var
  Tokenizer: TCSSTokenizer;
  Token: TCSSParserToken;
  Value: UnicodeString;
begin
  if Length(Text) + Length(Other.Text) > kMaxVariableLength then Exit(False);
  if Other.Text = '' then Exit(True);
  Value := StripTrailingWhitespaceAndComments(Other.Text);
  Tokenizer.Init(Value);
  Token := Tokenizer.TokenizeSingleWithComments;
  if NeedsInsertedComment(Last, Token) then Text := Text + '/**/';
  Text := Text + Value;
  Last := Other.LastNonWhitespace;
  LastNonWhitespace := Last;
  IsAnimationTainted := IsAnimationTainted or Other.IsAnimationTainted;
  Features := Features + Other.Features;
  Result := True;
end;

function TStyleCascade.TTokenSequence.BuildData: TCSSVariableData;
begin
  Result := TCSSVariableData.Create(Text, IsAnimationTainted, Features);
end;

{ --- TStyleCascade }

constructor TStyleCascade.Create;
begin
  FMap := TCascadeMap.Create;
end;

destructor TStyleCascade.Destroy;
begin
  FMap.Free;
  inherited Destroy;
end;

procedure TStyleCascade.Rewind(Count: SizeInt);
begin
  FMap.Reset;
  FMatches.MatchedProperties.Shrink(Count);
  FZoomChanged := False;
end;

function TStyleCascade.OriginOf(ID: TCSSPropertyID): TCascadeOrigin;
var
  Priority: PCascadePriority;
begin
  Priority := FMap.Find(ID);
  if Priority = nil then Result := TCascadeOrigin.kNone else Result := Priority.Origin;
end;

procedure TStyleCascade.Reset;
begin
  FMap.Reset;
  FMatches.MatchedProperties.Clear;
  FMatches.PseudoElementStyles := Default(TPseudoIdFlags);
  FZoomChanged := False;
end;

{ Whoever matches the rules puts them in here. }
function TStyleCascade.MatchResult: PMatchResult;
begin
  Result := @FMatches;
end;

{ --- which of them are being looked for }

{ Not all properties are wanted at each pass: the ones for the font come first, for example. }
function TStyleCascade.Rejects(ID: TCSSPropertyID): Boolean;
begin
  Result := (FFilter.Flag in PropertyData(ID).Flags) = FFilter.RejectsWith;
  FHasRejected := FHasRejected or Result;
end;

{ True if this property is being worked out already, further up. Then all that lie in between belong to the circle. }
function TStyleCascade.DetectCycle(Kind: TNodeKind; ID: TCSSPropertyID; const Name: TAtomicString): Boolean;
var
  I: SizeInt;
  Node: ^TCycleNode;
begin
  for I := 0 to FStack.Size - 1 do
  begin
    Node := Pointer(FStack.Peek(I));
    if (Node.Kind = Kind) and (Node.ID = ID) and (Node.Name = Name) then
    begin
      if I < FCycleStart then FCycleStart := I;
      FCycleEnd := FStack.Size;
      Exit(True);
    end;
  end;
  Result := False;
end;

{ Is what is being worked out now part of a circle, such as --a: var(--b) with --b: var(--a)? Between the two marks
  everything on the stack belongs to the circle, and nothing of it has a value. }
function TStyleCascade.InCycle: Boolean;
begin
  Result := (FStack.Size > FCycleStart) and (FStack.Size <= FCycleEnd);
end;

{ Something is being worked out from here on. If it is asked for again before Unlock, there is a circle. }
procedure TStyleCascade.Lock(Kind: TNodeKind; ID: TCSSPropertyID; const Name: TAtomicString);
var Node: TCycleNode;
begin
  Node.Kind := Kind;
  Node.ID := ID;
  Node.Name := Name;
  FStack.PushBack(Node);
end;

{ The top of the stack is done. A circle ends where its first member ends. }
procedure TStyleCascade.Unlock;
begin
  FStack.PopBack;
  if (FCycleEnd <> kNotFound) and (FCycleEnd > FStack.Size) then FCycleEnd := FStack.Size;
  if FCycleEnd <= FCycleStart then
  begin
    FCycleStart := kNotFound;
    FCycleEnd := kNotFound;
  end;
end;

{ --- collecting }

{ margin-inline-start and its like stand for margin-left or another side, depending on the direction of writing. It is
  noted that this was asked, because a later change of the direction then makes it necessary to collect again. }
function TStyleCascade.ResolveSurrogate(ID: TCSSPropertyID): TCSSPropertyID;
begin
  if not IsSurrogate(ID) then Exit(ID);
  FDependsOnDirection := True;
  Result := ResolveSurrogateProperty(ID, FState.Style.WritingMode, FState.Style.Direction);
end;

{ was the element's zoom another one while these were set? }
procedure TStyleCascade.AddExplicitDefaults;
const
  kProperties: array[0..15] of TCSSPropertyID = (TCSSPropertyID.kBorderTopWidth, TCSSPropertyID.kBorderRightWidth,
    TCSSPropertyID.kBorderBottomWidth, TCSSPropertyID.kBorderLeftWidth, TCSSPropertyID.kOutlineWidth,
    TCSSPropertyID.kLetterSpacing, TCSSPropertyID.kLineHeight, TCSSPropertyID.kStrokeDasharray,
    TCSSPropertyID.kStrokeDashoffset, TCSSPropertyID.kTextIndent, TCSSPropertyID.kTextShadow,
    TCSSPropertyID.kTextUnderlineOffset, TCSSPropertyID.kWebkitTextStrokeWidth,
    TCSSPropertyID.kWebkitBorderHorizontalSpacing, TCSSPropertyID.kWebkitBorderVerticalSpacing,
    TCSSPropertyID.kWordSpacing);
var ID: TCSSPropertyID;
begin
  for ID in kProperties do FMap.Add(ID, TCascadePriority.Create(TCascadeOrigin.kNone, False, False, 0, 0, 0));
end;

{ Goes through all rules that match, from the weakest to the strongest, and notes for each property which declaration
  wins. Nothing is worked out yet. That is why a declaration that loses costs almost nothing. }
procedure TStyleCascade.Collect;
var
  I, J: SizeInt;
  Matched: PMatchedProperties;
  Item: TCSSPropertyValue;
  Priority: TCascadePriority;
  Needed: TCSSPropertyFlag;
  IsFiltered: Boolean;
  ID: TCSSPropertyID;

  { Pseudo-elements such as ::first-letter take only some properties. IsFiltered and Needed say which. }
  procedure AddProperty(ID: TCSSPropertyID);
  begin
    if IsFiltered and not (Needed in PropertyData(ID).Flags) then Exit;
    if TCSSPropertyFlag.kVisited in PropertyData(ID).Flags then Exit;
    FMap.Add(ResolveSurrogate(ID), Priority);
  end;

begin
  FMap.Reset;
  FDependsOnDirection := False;
  if FZoomChanged then AddExplicitDefaults;
  for I := 0 to FMatches.MatchedProperties.Size - 1 do
  begin
    Matched := FMatches.MatchedProperties.Peek(I);
    IsFiltered := True;
    Needed := TCSSPropertyFlag.kValidForCue;
    { Which mark must a property have to be allowed here? }
    case Matched.ValidPropertyFilter of
      TValidPropertyFilter.kNoFilter, TValidPropertyFilter.kHighlightLegacyFilter: IsFiltered := False;
      TValidPropertyFilter.kCueFilter: ;
      TValidPropertyFilter.kFirstLetterFilter: Needed := TCSSPropertyFlag.kValidForFirstLetter;
      TValidPropertyFilter.kFirstLineFilter: Needed := TCSSPropertyFlag.kValidForFirstLine;
      TValidPropertyFilter.kMarkerFilter: Needed := TCSSPropertyFlag.kValidForMarker;
      TValidPropertyFilter.kHighlightFilter: Needed := TCSSPropertyFlag.kValidForHighlight;
      TValidPropertyFilter.kPageContextFilter: Needed := TCSSPropertyFlag.kValidForPageContext;
    end;
    for J := 0 to Matched.Properties.Count - 1 do
    begin
      Item := Matched.Properties[J];
      { Origin, importance, layer and place in one number, so that the comparison of two declarations is one of numbers.
        }
      Priority := TCascadePriority.Create(Matched.Origin, Item.IsImportant, Matched.IsInlineStyle, Matched.LayerOrder,
        I, J);
      if Item.ID = P.kVariable then FMap.Add(Item.CustomName, Priority)
      { The property all is written out as all the properties that it sets. }
      else if Item.ID = P.kAll then
      begin
        for ID := kFirstCSSProperty to kLastLonghand do
          if TCSSPropertyFlag.kAffectedByAll in PropertyData(ID).Flags then AddProperty(ID);
      end
      else AddProperty(Item.ID);
    end;
  end;
end;

{ --- applying }

{ Sets all properties of the element that the state belongs to. This is the way in from the style resolver. }
procedure TStyleCascade.Apply(State: TStyleResolverState);
begin
  FState := State;
  FCachedShorthand := nil;
  Collect;
  { properties that set part of what a newer one sets count only if they come later. What was before them is set
    first, and then all of those once more in their order }
  ApplyWith(TCSSPropertyFlag.kLegacyOverlapping, True);
  if FHasRejected then
  begin
    FMap.ClearAppliedFlags;
    ApplyWith(TCSSPropertyFlag.kOverlapping, False);
  end;
  FCachedShorthand := nil;
  FCachedProperties.Clear;
  FState := nil;
end;

{ One round over all winners, in the order that their dependencies ask for: first what the choice of the winners itself
  depends on, then the font, because an em is measured by it, then the height of a line, and the rest at the end. Flag
  and RejectsWith say which properties are passed over in this round. }
procedure TStyleCascade.ApplyWith(Flag: TCSSPropertyFlag; RejectsWith: Boolean);
var ID: TCSSPropertyID;
begin
  FFilter.Flag := Flag;
  FFilter.RejectsWith := RejectsWith;
  FHasRejected := False;
  FStack.Clear;
  FCycleStart := kNotFound;
  FCycleEnd := kNotFound;
  ApplyCascadeAffecting;
  ApplyViewportUnitAffecting;
  { The properties of high priority stand first in the list of all properties. }
  ID := FMap.NextUsed(kFirstHighPriorityCSSProperty);
  while IsHighPriority(ID) do
  begin
    LookupAndApply(ID);
    ID := FMap.NextUsed(Succ(ID));
  end;
  FState.UpdateFont;
  LookupAndApply(P.kLineHeight);
  FState.UpdateLineHeight;
  ApplyWideOverlapping;
  ApplyRest;
end;

{ Direction, writing mode and zoom. When one of them turns out other than it was taken to be, the winners are collected
  once more, because margin-inline-start may now mean another side. }
procedure TStyleCascade.ApplyCascadeAffecting;
var
  Direction, WritingMode: TCSSValueID;
  Zoom: Single;
  IsZoomChanged: Boolean;
begin
  Direction := FState.Style.Direction;
  WritingMode := FState.Style.WritingMode;
  Zoom := FState.Style.EffectiveZoom;
  LookupAndApply(P.kDirection);
  LookupAndApply(P.kWritingMode);
  LookupAndApply(P.kZoom);
  IsZoomChanged := Zoom <> FState.Style.EffectiveZoom;
  if IsZoomChanged then FZoomChanged := True;
  if IsZoomChanged or FDependsOnDirection and ((Direction <> FState.Style.Direction) or
    (WritingMode <> FState.Style.WritingMode)) then Collect;
end;

{ Whether the root element has scrollbars decides how large a vw is, so this has to be known before any length. }
procedure TStyleCascade.ApplyViewportUnitAffecting;
begin
  if not FState.IsRoot or (FState.PseudoId <> TPseudoId.kPseudoIdNone) then Exit;
  LookupAndApply(P.kOverflowX);
  LookupAndApply(P.kOverflowY);
  LookupAndApply(P.kScrollbarGutter);
  LookupAndApply(P.kScrollbarWidth);
end;

{ a newer property that sets all of what several others set }
procedure TStyleCascade.ApplyWideOverlapping;

  { Sets the newer property, if it is there. The result is its priority, or nil if it was not set. }
  function ApplyWide(ID: TCSSPropertyID): PCascadePriority;
  begin
    if Rejects(ID) then Exit(nil);
    Result := FMap.Find(ID);
    if Result <> nil then LookupAndApply(ID);
  end;

  { A narrow one that is weaker than the wide one is marked as done, so that it does not overwrite it later. }
  procedure Skip(ID: TCSSPropertyID; Wide: PCascadePriority);
  var Priority: PCascadePriority;
  begin
    if Wide = nil then Exit;
    Priority := FMap.Find(ID);
    if (Priority <> nil) and (Priority.Key < Wide.Key) then Priority.IsApplied := True;
  end;

var Wide: PCascadePriority;
begin
  Wide := ApplyWide(P.kWebkitBorderImage);
  Skip(P.kBorderImageSource, Wide);
  Skip(P.kBorderImageSlice, Wide);
  Skip(P.kBorderImageWidth, Wide);
  Skip(P.kBorderImageOutset, Wide);
  Skip(P.kBorderImageRepeat, Wide);
  Wide := ApplyWide(P.kPerspectiveOrigin);
  Skip(P.kWebkitPerspectiveOriginX, Wide);
  Skip(P.kWebkitPerspectiveOriginY, Wide);
  Wide := ApplyWide(P.kTransformOrigin);
  Skip(P.kWebkitTransformOriginX, Wide);
  Skip(P.kWebkitTransformOriginY, Wide);
  Skip(P.kWebkitTransformOriginZ, Wide);
  Skip(P.kBaselineSource, ApplyWide(P.kVerticalAlign));
  Skip(P.kBoxDecorationBreak, ApplyWide(P.kWebkitBoxDecorationBreak));
end;

{ Everything else, in the order of the list, and then the custom properties that nobody asked for with var(). }
procedure TStyleCascade.ApplyRest;
var
  ID: TCSSPropertyID;
  Entry: TCascadeMap.TCustomMap.PEntry;
begin
  ID := FMap.NextUsed(Succ(kLastHighPriorityCSSProperty));
  while ID <> P.kInvalid do
  begin
    LookupAndApply(ID);
    ID := FMap.NextUsed(Succ(ID));
  end;
  for Entry in FMap.Custom do LookupAndApplyCustom(Entry.Key);
end;

{ Sets one property if there is a declaration for it and it has not been set yet. }
procedure TStyleCascade.LookupAndApply(ID: TCSSPropertyID);
var Priority: PCascadePriority;
begin
  Priority := FMap.Find(ID);
  if (Priority = nil) or Priority.IsApplied or Rejects(ID) then Exit;
  ApplyDeclaration(ID, Default(TAtomicString), Priority);
end;

{ The same for a custom property such as --main-color. }
procedure TStyleCascade.LookupAndApplyCustom(const Name: TAtomicString);
var Priority: PCascadePriority;
begin
  Priority := FMap.Find(P.kVariable, Name);
  if (Priority = nil) or Priority.IsApplied or Rejects(P.kVariable) then Exit;
  ApplyDeclaration(P.kVariable, Name, Priority);
end;

{ Marked as applied before it is worked out, so that a value which asks for itself does not run for ever. }
procedure TStyleCascade.ApplyDeclaration(ID: TCSSPropertyID; const Name: TAtomicString; Priority: PCascadePriority);
var Value: TCSSValue;
begin
  Priority.IsApplied := True;
  if Priority.Origin = TCascadeOrigin.kNone then Value := TCSSWideKeywordValue.Create(TCSSWideKeyword.kUnset)
  else Value := Resolve(ID, Name, ValueAt(Priority), Priority^);
  if ID = P.kVariable then ApplyCustomProperty(Name, FState, Value)
  else ApplyProperty(ID, FState, Value);
end;

{ --- what a value is }

{ A priority also holds the place of its declaration, as number of the rule and number within the rule. }
function TStyleCascade.ValueAt(Priority: PCascadePriority): TCSSValue;
begin
  Result := FMatches.MatchedProperties.Peek(Priority.Rule).Properties[Priority.Declaration].Value;
end;

{ Where relative addresses count from and which mode the parser was in, for a value that is parsed only now. }
function TStyleCascade.ContextOf(Value: TCSSUnparsedDeclarationValue): TCSSParserContext;
begin
  Result := Value.Context;
  if Result = nil then Result := FState.Settings.ParserContext;
end;

{ a TPropertyRegistration. nil if there is none }
function TStyleCascade.RegistrationOf(const Name: TAtomicString): TObject;
begin
  if FState.Settings.Registry = nil then Result := nil else Result := FState.Settings.Registry.Find(Name);
end;

{ a control that the page has given its own background or border does not look as usual }
procedure TStyleCascade.NoteAuthorStyle(ID: TCSSPropertyID);
var Flags: TCSSPropertyFlags;
begin
  Flags := PropertyData(ID).Flags;
  if TCSSPropertyFlag.kBackground in Flags then FState.Style.SetHasAuthorBackground(True);
  if TCSSPropertyFlag.kBorder in Flags then FState.Style.SetHasAuthorBorder(True);
  if TCSSPropertyFlag.kBorderRadius in Flags then FState.Style.SetHasAuthorBorderRadius(True);
end;

{ The value that really counts: var() and its like are filled in, and revert, revert-layer and revert-rule are followed
  to the declaration that they give way to. That one may be a revert too, hence the call of itself at the end. }
function TStyleCascade.Resolve(ID: TCSSPropertyID; const Name: TAtomicString; Value: TCSSValue; const Priority:
  TCascadePriority): TCSSValue;
var Target: PCascadePriority;
begin
  Result := ResolveSubstitutions(ID, Name, Value);
  if not (Result is TCSSWideKeywordValue) or not (TCSSWideKeywordValue(Result).Keyword in [TCSSWideKeyword.kRevert,
    TCSSWideKeyword.kRevertLayer, TCSSWideKeyword.kRevertRule]) then
  begin
    if Priority.Origin = TCascadeOrigin.kAuthor then NoteAuthorStyle(ID);
    Exit;
  end;
  case TCSSWideKeywordValue(Result).Keyword of
    { Back to what the next weaker origin says: from the page to the user, and from the user to the browser. }
    TCSSWideKeyword.kRevert:
      case Priority.Origin of
        TCascadeOrigin.kUser: Target := FMap.FindOrigin(ID, Name, TCascadeOrigin.kUserAgent);
        TCascadeOrigin.kAuthorPresentationalHint..TCascadeOrigin.kAnimation:
          Target := FMap.FindOrigin(ID, Name, TCascadeOrigin.kUser);
        else Target := nil;
      end;
    TCSSWideKeyword.kRevertLayer: Target := FMap.FindRevertLayer(ID, Name, Priority);
    else Target := FMap.FindRevertRule(ID, Name, Priority);
  end;
  { Nothing weaker is there: as if nothing had been said at all. }
  if (Target = nil) or (Target.Origin = TCascadeOrigin.kNone) then
    Exit(TCSSWideKeywordValue.Create(TCSSWideKeyword.kUnset));
  Result := Resolve(ID, Name, ValueAt(Target), Target^);
end;

{ Values with var() in them were kept as text by the parser. Here they get their real value. }
function TStyleCascade.ResolveSubstitutions(ID: TCSSPropertyID; const Name: TAtomicString; Value: TCSSValue):
  TCSSValue;
begin
  if Value is TCSSUnparsedDeclarationValue then
  begin
    if ID = P.kVariable then Result := ResolveCustomProperty(Name, TCSSUnparsedDeclarationValue(Value))
    else Result := ResolveVariableReference(ID, TCSSUnparsedDeclarationValue(Value));
  end
  else if Value is TCSSPendingSubstitutionValue then
    Result := ResolvePendingSubstitution(ID, TCSSPendingSubstitutionValue(Value))
  else Result := Value;
end;

{ The value of a custom property. It stays text even now, unless the page has registered a syntax for it, and only the
  var() within it are replaced. }
function TStyleCascade.ResolveCustomProperty(const Name: TAtomicString; Declaration: TCSSUnparsedDeclarationValue):
  TCSSValue;
var
  Data: TCSSVariableData;
  Registration: TPropertyRegistration;
  Stream: TCSSParserTokenStream;
  IsImportant: Boolean;
begin
  Lock(TNodeKind.kProperty, P.kVariable, Name);
  Data := Declaration.Data;
  if Data.NeedsVariableResolution then Data := ResolveVariableData(Data, ContextOf(Declaration));
  Registration := TPropertyRegistration(RegistrationOf(Name));
  { an em in it depends on the size of the font, which may depend on this }
  if (Registration <> nil) and (Data <> nil) then
  begin
    if not Registration.Syntax.IsUniversal and ((TVariableDataFeature.kFontUnits in Data.Features) or
      (TVariableDataFeature.kLineHeightUnits in Data.Features) or
      (TVariableDataFeature.kRootFontUnits in Data.Features) and FState.IsRoot) then
      DetectCycle(TNodeKind.kProperty, P.kFontSize, Default(TAtomicString));
    if TVariableDataFeature.kLineHeightUnits in Data.Features then
      DetectCycle(TNodeKind.kProperty, P.kLineHeight, Default(TAtomicString));
  end;
  if InCycle then Result := TCSSCyclicVariableValue.Create
  else if Data = nil then Result := TCSSInvalidVariableValue.Create
  else if Data = Declaration.Data then Result := Declaration
  else
  begin
    Stream.Init(Data.Text);
    Stream.ConsumeWhitespace;
    { What came out may be a word such as inherit, which then has its usual meaning. }
    Result := ConsumeCSSWideKeywordOnly(Stream, False, IsImportant);
    if Result = nil then Result := TCSSUnparsedDeclarationValue.Create(Data, Declaration.Context);
  end;
  Unlock;
end;

{ An ordinary property with var() in its value. The text is put together and parsed as if it had been written so. If
  that fails, the property counts as unset, and not as if the declaration were missing. The standard calls it invalid at
  computed-value time. }
function TStyleCascade.ResolveVariableReference(ID: TCSSPropertyID; Value: TCSSUnparsedDeclarationValue): TCSSValue;
var
  Context: TCSSParserContext;
  Stream, Resolved: TCSSParserTokenStream;
  Sequence: TTokenSequence;
begin
  Lock(TNodeKind.kProperty, ID, Default(TAtomicString));
  Context := ContextOf(Value);
  Sequence.Init;
  Stream.Init(Value.Data.Text);
  Result := nil;
  if ResolveTokens(Stream, Context, kEOFToken, Sequence) then
  begin
    Resolved.Init(Sequence.Text);
    Result := ParseSingleValue(ID, Resolved, Context);
  end;
  if Result = nil then Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kUnset);
  Unlock;
end;

{ A shorthand with var() in it, such as margin: var(--m). Its longhands could not be told apart when it was parsed. It
  is parsed now, once, and the values for all its longhands are kept until the next shorthand. }
function TStyleCascade.ResolvePendingSubstitution(ID: TCSSPropertyID; Value: TCSSPendingSubstitutionValue): TCSSValue;
var
  Context: TCSSParserContext;
  Stream, Resolved: TCSSParserTokenStream;
  Sequence: TTokenSequence;
  I: SizeInt;
  Properties: TCSSPropertyValues;
begin
  Lock(TNodeKind.kProperty, ID, Default(TAtomicString));
  if FCachedShorthand <> Value then
  begin
    Context := ContextOf(Value.Value);
    Sequence.Init;
    Stream.Init(Value.Value.Data.Text);
    Properties := Default(TCSSPropertyValues);
    if ResolveTokens(Stream, Context, kEOFToken, Sequence) then
    begin
      Resolved.Init(Sequence.Text);
      if not ParsePropertyValue(Value.Shorthand, False, Resolved, Context, Properties) then Properties.Clear;
    end;
    { one that goes wrong within a cycle may be right later }
    if Properties.Count = 0 then FCachedShorthand := nil else FCachedShorthand := Value;
    FCachedProperties := Properties;
  end;
  Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kUnset);
  for I := 0 to FCachedProperties.Count - 1 do
    if ResolveSurrogate(FCachedProperties[I].ID) = ID then
    begin
      Result := FCachedProperties[I].Value;
      Break;
    end;
  Unlock;
end;

{ Replaces what is to be replaced in the text of a custom property. nil if that fails. }
function TStyleCascade.ResolveVariableData(Data: TCSSVariableData; Context: TCSSParserContext): TCSSVariableData;
var
  Stream: TCSSParserTokenStream;
  Sequence: TTokenSequence;
begin
  Sequence.Init;
  Sequence.IsAnimationTainted := Data.IsAnimationTainted;
  Sequence.Features := Data.Features - [TVariableDataFeature.kReferences];
  Stream.Init(Data.Text);
  if ResolveTokens(Stream, Context, kEOFToken, Sequence) then Result := Sequence.BuildData else Result := nil;
end;

{ --- what stands for something else }

{ Copies tokens from Stream to Target until Stop, and puts in place of var(), env(), attr() and if() what they stand
  for. It goes on after a failure, so that every circle is found, but the result is False then. }
function TStyleCascade.ResolveTokens(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Stop:
  TCSSParserTokenType; var Target: TTokenSequence): Boolean;

  { The guard makes the end of the function the end of the stream, and leaves the function when it goes away. }
  function ResolveFunction(const Name: TCSSValueID): Boolean;
  var Guard: TCSSParserTokenStream.TBlockGuard;
  begin
    Guard.Enter(Stream);
    case Name of
      Kw.kVar: Result := ResolveVar(Stream, Context, Target);
      Kw.kEnv: Result := ResolveEnv(Stream, Context, Target);
      Kw.kAttr: Result := ResolveAttr(Stream, Context, Target);
      Kw.kIf: Result := ResolveIf(Stream, Context, Target);
      Kw.kInternalAutoBase: Result := ResolveAutoBase(Stream, Context, Target);
      { one that the page made }
      else Result := False;
    end;
  end;

var
  Token: TCSSParserToken;
  Depth, Start: LongInt;
begin
  Result := True;
  Depth := 0;
  while True do
  begin
    Token := Stream.Peek^;
    if Token.GetType = kEOFToken then Break;
    if (Token.GetType = Stop) and (Depth = 0) then Break;
    if Token.GetType = kFunctionToken then
      case Token.FunctionId of
        Kw.kVar, Kw.kEnv, Kw.kAttr, Kw.kIf, Kw.kInternalAutoBase:
          begin
            if not ResolveFunction(Token.FunctionId) then Result := False;
            Continue;
          end;
        else
          if IsDashedFunctionName(Token) then
          begin
            ResolveFunction(Kw.kInvalid);
            Result := False;
            Continue;
          end;
      end;
    { Stop counts only outside of brackets. }
    if Token.GetBlockType = kBlockStart then Inc(Depth)
    else if Token.GetBlockType = kBlockEnd then
    begin
      if Depth = 0 then Break;
      Dec(Depth);
    end;
    Start := Stream.Offset;
    Stream.ConsumeRaw;
    Target.AppendToken(Token, Stream.StringRangeAt(Start, Stream.Offset - Start).ToString);
  end;
end;

{ var(--name, fallback). The property is worked out first, if that has not happened. }
function TStyleCascade.ResolveVar(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
  TTokenSequence): Boolean;
var
  Name: TAtomicString;
  Data: TCSSVariableData;
begin
  Stream.ConsumeWhitespace;
  Name := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value);
  if not DetectCycle(TNodeKind.kProperty, P.kVariable, Name) then LookupAndApplyCustom(Name);
  Data := VariableData(Name);
  if InCycle then Exit(False);
  Result := AppendDataWithFallback(Data, Stream, Context, Target);
end;

{ Data if there is any, else what follows the comma. An empty fallback is allowed and is not the same as none. }
function TStyleCascade.AppendDataWithFallback(Data: TCSSVariableData; var Stream: TCSSParserTokenStream; Context:
  TCSSParserContext; var Target: TTokenSequence): Boolean;
var Fallback: TTokenSequence;
begin
  if Data <> nil then Exit(Target.AppendData(Data));
  if Stream.Peek.GetType <> kCommaToken then Exit(False);
  Stream.Consume;
  Stream.ConsumeWhitespace;
  Fallback.Init;
  Result := ResolveTokens(Stream, Context, kEOFToken, Fallback) and Target.AppendFallback(Fallback);
end;

{ what env() gives where nothing covers the edges of the window. '' if there is no such name }
function EnvironmentVariable(const Name: UnicodeString; IndexCount: LongInt): UnicodeString;
const
  kNames: array[0..13] of UnicodeString = ('safe-area-inset-top', 'safe-area-inset-left', 'safe-area-inset-bottom',
    'safe-area-inset-right', 'safe-area-max-inset-bottom', 'safe-area-max-inset-top', 'safe-area-max-inset-left',
    'safe-area-max-inset-right', 'keyboard-inset-top', 'keyboard-inset-left', 'keyboard-inset-bottom',
    'keyboard-inset-right', 'keyboard-inset-width', 'keyboard-inset-height');
var Known: UnicodeString;
begin
  if IndexCount = 0 then
    for Known in kNames do
      if Name = Known then Exit('0px');
  Result := '';
end;

{ env(name, fallback). Some names take numbers after them, which are counted here only. }
function TStyleCascade.ResolveEnv(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
  TTokenSequence): Boolean;
var
  Name, Value: UnicodeString;
  Count: LongInt;
begin
  Stream.ConsumeWhitespace;
  Name := Stream.ConsumeIncludingWhitespace.Value.ToString;
  Count := 0;
  while Stream.Peek.GetType = kNumberToken do
  begin
    Stream.ConsumeIncludingWhitespaceRaw;
    Inc(Count);
  end;
  Value := EnvironmentVariable(Name, Count);
  if Value <> '' then Exit(Target.Append(Value));
  if Stream.Peek.GetType <> kCommaToken then Exit(False);
  Stream.Consume;
  Stream.ConsumeWhitespace;
  Result := ResolveTokens(Stream, Context, kEOFToken, Target);
end;

{ attr(name type, fallback): the text of an attribute of the element, read as the type says. Without a type it is a
  string. An attribute whose text asks for the same attribute makes a circle too. }
function TStyleCascade.ResolveAttr(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
  TTokenSequence): Boolean;
var
  Name, Found: TAtomicString;
  Attr: TCSSAttrType;
  HasType, HasText: Boolean;
  Attribute: PAttribute;
  Text: UnicodeString;
  Sequence, Fallback: TTokenSequence;
  Inner: TCSSParserTokenStream;
  Value: TCSSValue;
begin
  Stream.ConsumeWhitespace;
  Name := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value);
  HasType := TCSSAttrType.Consume(Stream, Attr);
  if DetectCycle(TNodeKind.kAttribute, P.kInvalid, Name) then Exit(False);
  Lock(TNodeKind.kAttribute, P.kInvalid, Name);
  Found := Name;
  FState.IsForThisElement := True;
  { In HTML the case of an attribute's name does not matter. }
  if FState.Element.IsHTMLElement then Found := Name.ToAsciiLower;
  Attribute := FState.Element.AttributeItem(TQualifiedName.Create(Found));
  HasText := Attribute <> nil;
  if HasText then
  begin
    Text := UnicodeString(Attribute.Value);
    { attr() and var() may be in the attribute too }
    if HasType and (Attr.Kind = kSyntax) then
    begin
      HasText := ParseDeclarationValue(Text, False, Context) <> nil;
      if HasText then
      begin
        Sequence.Init;
        Inner.Init(Text);
        HasText := ResolveTokens(Inner, Context, kEOFToken, Sequence);
        Text := Sequence.Text;
      end;
    end;
  end;
  if InCycle then HasText := False;
  Value := nil;
  if HasText then
    if HasType then Value := Attr.Parse(Text, Context) else Value := TCSSStringValue.Create(Text);
  if Value <> nil then Result := Target.Append(Value.CssText)
  else
  begin
    Fallback.Init;
    if Stream.Peek.GetType = kCommaToken then
    begin
      Stream.Consume;
      Stream.ConsumeWhitespace;
      Result := ResolveTokens(Stream, Context, kEOFToken, Fallback);
    end
    { Without a type and without a fallback an attribute that is missing is the empty string. }
    else Result := not HasType and Fallback.Append(#39#39);
    Result := Result and Target.AppendFallback(Fallback);
  end;
  Unlock;
end;

{ the first value, or the second for an element that the page may give all of its look }
function TStyleCascade.ResolveAutoBase(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
  TTokenSequence): Boolean;
var IsBase, CanBeBase: Boolean;
begin
  if DetectCycle(TNodeKind.kProperty, P.kAppearance, Default(TAtomicString)) then Exit(False);
  LookupAndApply(P.kAppearance);
  CanBeBase := (FState.PseudoId = kPseudoIdNone) and SupportsBaseSelect(FState.Element);
  { what cannot have such looks takes them over from the element that it is in }
  if CanBeBase then IsBase := FState.Style.Keyword(P.kAppearance) = Kw.kBaseSelect
  else IsBase := FState.Style.InBaseAppearance;
  if IsBase then
  begin
    Stream.SkipUntilPeekedTypeIs([kCommaToken]);
    Stream.ConsumeIncludingWhitespace;
  end;
  Stream.ConsumeWhitespace;
  Result := ResolveTokens(Stream, Context, kCommaToken, Target);
end;

{ --- the values of the properties that the page made }

{ The text of a custom property in Style, or its initial value if it was registered with one. nil if it has none. }
function TStyleCascade.DataOf(Style: TObject; const Name: TAtomicString): TCSSVariableData;
var
  Registration: TPropertyRegistration;
  Variable: TStyleVariable;
  IsInherited: Boolean;
begin
  Registration := TPropertyRegistration(RegistrationOf(Name));
  IsInherited := (Registration = nil) or Registration.Inherits_;
  if (Style <> nil) and TComputedStyle(Style).FindVariable(Name, IsInherited, Variable) then Result := Variable.Data
  else if Registration <> nil then Result := Registration.InitialData
  else Result := nil;
end;

{ The same in the style that is being made. }
function TStyleCascade.VariableData(const Name: TAtomicString): TCSSVariableData;
begin
  Result := DataOf(FState.Style, Name);
end;

{ What var(Name) would give, for conditions of if() that name a property. }
function TStyleCascade.ResolveLikeVar(const Name: TAtomicString): TCSSVariableData;
begin
  if not DetectCycle(TNodeKind.kProperty, P.kVariable, Name) then LookupAndApplyCustom(Name);
  Result := VariableData(Name);
  if InCycle then Result := nil;
end;

{ What a custom property would be with initial, inherit or unset, so that a condition can compare with it. }
function TStyleCascade.KeywordData(const Name: TAtomicString; Keyword: TCSSWideKeyword): TCSSVariableData;
var Registration: TPropertyRegistration;
begin
  Registration := TPropertyRegistration(RegistrationOf(Name));
  if Keyword = TCSSWideKeyword.kUnset then
    if (Registration = nil) or Registration.Inherits_ then Keyword := TCSSWideKeyword.kInherit
    else Keyword := TCSSWideKeyword.kInitial;
  case Keyword of
    TCSSWideKeyword.kInitial: Result := DataOf(nil, Name);
    TCSSWideKeyword.kInherit: Result := DataOf(FState.ParentStyle, Name);
    else Result := nil;
  end;
end;

{ A value as its registered syntax computes it, so that 1in and 96px are found to be the same. }
function TStyleCascade.ResolveTyped(Data: TCSSVariableData; const Name: TAtomicString): TCSSVariableData;
var
  Registration: TPropertyRegistration;
  Value: TCSSValue;
  Component: TCSSSyntaxComponent;
  HasColors: Boolean;
begin
  if Data.NeedsVariableResolution then Data := ResolveVariableData(Data, FConditionContext);
  Registration := TPropertyRegistration(RegistrationOf(Name));
  if (Data = nil) or (Registration = nil) or Registration.Syntax.IsUniversal then Exit(Data);
  Value := Registration.Syntax.Parse(Data.Text, FConditionContext);
  if Value = nil then Exit(nil);
  HasColors := False;
  for Component in Registration.Syntax.Components do
    HasColors := HasColors or (Component.SyntaxType = TCSSSyntaxType.kColor);
  Result := TCSSVariableData.Create(FState.Computer.Compute(Value, HasColors).CssText);
end;

{ --- if() }

{ One side of a comparison in a style() condition. The bare name of a custom property stands for its value there. }
function TStyleCascade.CoerceIntoNumericValue(Value: TCSSUnparsedDeclarationValue): TCSSValue;
var
  Data: TCSSVariableData;
  Stream: TCSSParserTokenStream;
  Name: UnicodeString;
begin
  Stream.Init(Value.Data.Text);
  Stream.ConsumeWhitespace;
  Data := Value.Data;
  if (Stream.Peek.GetType = kIdentToken) and IsValidVariableName(Stream.Peek^) then
  begin
    Name := Stream.ConsumeIncludingWhitespace.Value.ToString;
    if Stream.AtEnd then Data := ResolveLikeVar(TAtomicString.Create(Name));
  end;
  if (Data <> nil) and Data.NeedsVariableResolution then Data := ResolveVariableData(Data, FConditionContext);
  if Data = nil then Exit(nil);
  Result := TCSSSyntaxDefinition.Numeric.Parse(Data.Text, FConditionContext);
  if Result is TCSSPrimitiveValue then
    Result := ComputePrimitive(TCSSPrimitiveValue(Result), FState.Unzoomed)
  else Result := nil;
end;

{ A condition style(...) within if(). Either a range, such as style(--a > 10px), or a property alone, which asks whether
  it has a value, or a property with the value that it should have. }
function TStyleCascade.EvaluateStyleFeature(Node: TMediaQueryFeatureExpNode): TKleeneValue;
var
  Reference, Bound: TCSSValue;
  Name: TAtomicString;
  Data, Asked: TCSSVariableData;
begin
  if Node.ReferenceValue <> nil then
  begin
    Result := TKleeneValue.kTrue;
    Reference := CoerceIntoNumericValue(Node.ReferenceValue);
    if Reference = nil then Exit(TKleeneValue.kFalse);
    if Node.Left.IsValid then
    begin
      Bound := CoerceIntoNumericValue(TCSSUnparsedDeclarationValue(Node.Left.Value.Value));
      if Bound = nil then Exit(TKleeneValue.kFalse);
      Result := KleeneAnd(Result, EvalStyleRange(Reference, Bound, ReverseOperator(Node.Left.Op)));
    end;
    if Node.Right.IsValid then
    begin
      Bound := CoerceIntoNumericValue(TCSSUnparsedDeclarationValue(Node.Right.Value.Value));
      if Bound = nil then Exit(TKleeneValue.kFalse);
      Result := KleeneAnd(Result, EvalStyleRange(Reference, Bound, Node.Right.Op));
    end;
    Exit;
  end;
  Result := TKleeneValue.kFalse;
  Name := TAtomicString.Create(Node.Name);
  Data := ResolveLikeVar(Name);
  if InCycle then Exit;
  if not Node.Right.IsValid then
  begin
    if Data <> nil then Result := TKleeneValue.kTrue;
    Exit;
  end;
  Bound := Node.Right.Value.Value;
  if Bound is TCSSWideKeywordValue then
  begin
    if TCSSWideKeywordValue(Bound).Keyword in [TCSSWideKeyword.kRevert, TCSSWideKeyword.kRevertLayer] then Exit;
    Asked := KeywordData(Name, TCSSWideKeywordValue(Bound).Keyword);
    if (Data = nil) and (Asked = nil) then Exit(TKleeneValue.kTrue);
  end
  else Asked := ResolveTyped(TCSSUnparsedDeclarationValue(Bound).Data, Name);
  if (Data <> nil) and (Asked <> nil) and (Data.Text = Asked.Text) then Result := TKleeneValue.kTrue;
end;

function TStyleCascade.EvaluateFeature(Node: TConditionalExpNode): TKleeneValue;
begin
  if Node is TIfTestMedia then
  begin
    if FState.Settings.MediaEvaluator = nil then Exit(TKleeneValue.kFalse);
    Result := TIfTestMedia(Node).Query.Evaluate(FState.Settings.MediaEvaluator);
  end
  else Result := EvaluateStyleFeature(TMediaQueryFeatureExpNode(Node));
end;

{ Reads one condition and its colon and says whether it is true. What cannot be known counts as false. }
function TStyleCascade.EvaluateIfCondition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
var
  Parser: TCSSIfParser;
  Condition: TConditionalExpNode;
  Outer: TCSSParserContext;
begin
  Parser := TCSSIfParser.Create(Context);
  try
    Condition := Parser.ConsumeIfCondition(Stream);
  finally
    Parser.Free;
  end;
  if Condition = nil then Exit(False);
  Stream.ConsumeWhitespace;
  { the colon }
  Stream.ConsumeIncludingWhitespace;
  Outer := FConditionContext;
  FConditionContext := Context;
  Result := Condition.Evaluate(Self) = TKleeneValue.kTrue;
  FConditionContext := Outer;
end;

{ if(condition: value; condition: value; else: value). The value after the first condition that is true counts. If none
  is, the whole declaration fails. }
function TStyleCascade.ResolveIf(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var Target:
  TTokenSequence): Boolean;
var Sequence: TTokenSequence;
begin
  Stream.ConsumeWhitespace;
  while not EvaluateIfCondition(Stream, Context) do
  begin
    Stream.SkipUntilPeekedTypeIs([kSemicolonToken]);
    if Stream.AtEnd then Exit(False);
    Stream.ConsumeIncludingWhitespace;
    if Stream.AtEnd then Exit(False);
  end;
  Sequence.Init;
  Result := ResolveTokens(Stream, Context, kSemicolonToken, Sequence) and Target.Append(Sequence.Text);
  Target.IsAnimationTainted := Target.IsAnimationTainted or Sequence.IsAnimationTainted;
end;

end.
