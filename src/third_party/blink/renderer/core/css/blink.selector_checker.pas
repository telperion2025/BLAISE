{ blink.selector_checker - does a selector match an element? After Chromium 150's
  third_party/blink/renderer/core/css/selector_checker.*, nth_index_cache.*
  and style_scope_frame.* (C) 1999-2004 Lars Knoll, Antti Koivisto, Dirk
  Mueller and Allan Sandfeld Jensen, (C) 2004-2014 Apple Inc., (C) 2006, 2007
  Alexey Proskuryakov and Nikolas Zimmermann, (C) 2007, 2008 Eric Seidel, (C)
  2009, 2011 Google Inc., (C) Research In Motion Limited 2011. Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Nothing is visited, playing or shown on all of the screen. What an element
    is affected by, to know when to ask again, is not noted.
  - ::part() knows no exportparts.
  - A pseudo-element of a pseudo-element, such as ::before::marker, does not
    match yet. Neither do the parts of scroll bars.
  - :has() looks at all elements that may match, and keeps nothing of what it
    found. }
unit blink.selector_checker;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses
  blink.heap, blink.vector, blink.hash_map, blink.atomic_string, blink.dom, blink.computed_style_constants,
  blink.css_selector, blink.style_rule;

const
  { how far a rule in @scope is from its element, if it is in none }
  kNoProximity = High(LongWord);

type
  TSelectorCheckingContext = record
    Selector: PCSSSelector;
    Element: TElement;
    { where the style sheet is from: nil for that of the browser, else the document or a shadow root. What :scope is,
      and & without a
      rule around it }
    Scope: TContainerNode;
    { if the rule is in @scope }
    StyleScope: TStyleScope;
    { that we want to have the style of; else kPseudoIdNone }
    PseudoId: TPseudoId;
    { of :has() }
    RelativeAnchor: TElement;
    { these are for the checker. Subject is the element whose style we want }
    Subject: TElement;
    PreviouslyMatchedPseudoElement: TPseudoId;
    IsSubSelector, IsNotRightmost, IsInNestedSelector, IsInsideHas: Boolean;
    { Element is the host of the shadow tree that the style sheet is in: only :host and its like find it }
    IsHost: Boolean;
  end;

  TSelectorMatchResult = record
    { the pseudo-element that the selector is for. If one did not ask for one, it tells that there is a rule for it }
    DynamicPseudo: TPseudoId;
    { how many elements there are up to where the scope begins }
    Proximity: LongWord;
  end;

  TScopeActivation = record
    { where it begins }
    Root: TContainerNode;
    Proximity: LongWord;
  end;
  TScopeActivations = TVector<TScopeActivation>;

  { It keeps what it finds out about places in the tree, so it is only good as long as the tree does not change. }
  TSelectorChecker = class
  private type
    TMatchStatus = (kSelectorMatches, kSelectorFailsLocally, kSelectorFailsAllSiblings, kSelectorFailsCompletely);
    TNthKind = (kFromFirst, kFromLast, kOfTypeFromFirst, kOfTypeFromLast);
    TScopeMap = THashMap<TElement, TScopeActivations>;
  private
    FNth: array[TNthKind] of THashMap<TElement, LongInt>;
    FActivations: THashMap<TStyleScope, TScopeMap>;
    function MatchSelector(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult;
      IsHasChecked: Boolean = False): TMatchStatus;
    function MatchForSubSelector(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult):
      TMatchStatus;
    function MatchForRelation(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult): TMatchStatus;
    function MatchForScopeActivation(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult):
      TMatchStatus;
    function CheckOne(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult): Boolean;
    function CheckPseudoClass(const Context: TSelectorCheckingContext): Boolean;
    function CheckPseudoElement(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult): Boolean;
    function CheckHas(const Context: TSelectorCheckingContext): Boolean;
    function CheckScope(const Context: TSelectorCheckingContext): Boolean;
    function CheckHost(const Context: TSelectorCheckingContext): Boolean;
    function MatchesAnyInList(const Context: TSelectorCheckingContext; List: PCSSSelector): Boolean;
    function NthIndex(Element: TElement; Kind: TNthKind): LongInt;
    { counts only those that match the selectors of :nth-child(... of ...) }
    function NthIndexOf(const Context: TSelectorCheckingContext; FromLast: Boolean): LongInt;
    function CalculateActivations(Element: TElement; StyleScope: TStyleScope; const Outer: TScopeActivations):
      TScopeActivations;
    function EnsureActivations(Element: TElement; StyleScope: TStyleScope; Scope: TContainerNode): TScopeActivations;
    function MatchesWithScope(Element: TElement; List: PCSSSelector; Scope: TContainerNode): Boolean;
  public
    function Match(const Context: TSelectorCheckingContext; out Match: TSelectorMatchResult): Boolean; overload;
    function Match(const Context: TSelectorCheckingContext): Boolean; overload;
  end;

{ as matches() of a script does }
function ElementMatches(Element: TElement; Selectors: TCSSSelectorList): Boolean;

var
  { where scripts run: whether a film or sound is playing, seeking and so on }
  MatchesMediaState: function(Element: TElement; Pseudo: TPseudoType): Boolean;

{ has the element an attribute that a selector such as [name=value] asks for? }
function AnyAttributeMatches(Element: TElement; Selector: PCSSSelector): Boolean;

implementation

uses
  blink.qualified_name, blink.attribute, blink.string_functions, blink.text_direction, blink.element_language,
  blink.computed_style, blink.form_state, blink.shadow_elements;

{ Whether a selector fits this element depends on what stands beside it. So when a child comes or goes there, the styles
  of all of them must be looked at again. }
procedure NoteSiblings(Element: TElement); inline;
begin
  if Element.ParentNode <> nil then Element.ParentNode.SetFlag(kChildrenAffectedBySiblingsFlag);
end;

{ --- languages --- }

{ words of 1 to 8 letters or digits with a - between them. The first has only letters }
function IsValidLanguage(const Text: UnicodeString; AllowWildcards: Boolean): Boolean;
var
  I, First, Len: SizeInt;
  IsFirst: Boolean;
begin
  if Text = '' then Exit(False);
  I := 1;
  IsFirst := True;
  while I <= Length(Text) do
  begin
    First := I;
    while (I <= Length(Text)) and (Text[I] <> '-') do Inc(I);
    Len := I - First;
    if Len = 0 then Exit(False);
    if (Len = 1) and (Text[First] = '*') then
    begin
      if not AllowWildcards then Exit(False);
    end
    else
    begin
      if Len > 8 then Exit(False);
      while First < I do
      begin
        if not IsAsciiAlpha(Text[First]) and (IsFirst or not IsAsciiDigit(Text[First])) then Exit(False);
        Inc(First);
      end;
    end;
    IsFirst := False;
    if I = Length(Text) then Exit(False);
    Inc(I);
  end;
  Result := True;
end;

{ --- attributes --- }

{ [type="A" i] and a few attributes of HTML that never cared about case. }
function MatchesCase(const A, B: UnicodeString; IgnoreCase: Boolean): Boolean; inline;
begin
  if IgnoreCase then Result := EqualIgnoringAsciiCase(A, B) else Result := A = B;
end;

{ is Part one of the words of Text? }
function ContainsWord(const Text, Part: UnicodeString; IgnoreCase: Boolean): Boolean;
var I, First: SizeInt;
begin
  if Part = '' then Exit(False);
  I := 1;
  while I <= Length(Text) do
  begin
    while (I <= Length(Text)) and IsHTMLSpace(Text[I]) do Inc(I);
    First := I;
    while (I <= Length(Text)) and not IsHTMLSpace(Text[I]) do Inc(I);
    if (I - First = Length(Part)) and MatchesCase(Copy(Text, First, I - First), Part, IgnoreCase) then Exit(True);
  end;
  Result := False;
end;

{ does Part stand in Text behind so many characters? }
function HasAt(const Text: UnicodeString; Index: SizeInt; const Part: UnicodeString; IgnoreCase: Boolean): Boolean;
begin
  if Length(Text) - Index < Length(Part) then Exit(False);
  if IgnoreCase then Exit(MatchesCase(Copy(Text, Index + 1, Length(Part)), Part, True));
  Result := (Part = '') or (CompareByte(Text[Index + 1], Part[1], Length(Part) * SizeOf(WideChar)) = 0);
end;

function AttributeValueMatches(const Value, Wanted: UnicodeString; Match: TMatchType; IgnoreCase: Boolean): Boolean;
begin
  case Match of
    kAttributeExact: Result := MatchesCase(Value, Wanted, IgnoreCase);
    kAttributeSet: Result := True;
    kAttributeList: Result := ContainsWord(Value, Wanted, IgnoreCase);
    kAttributeContain:
      if Wanted = '' then Result := False
      else if IgnoreCase then Result := ContainsIgnoringAsciiCase(Value, Wanted)
      else Result := Pos(Wanted, Value) > 0;
    kAttributeBegin: Result := (Wanted <> '') and HasAt(Value, 0, Wanted, IgnoreCase);
    kAttributeEnd: Result := (Wanted <> '') and (Length(Value) >= Length(Wanted)) and
      HasAt(Value, Length(Value) - Length(Wanted), Wanted, IgnoreCase);
    kAttributeHyphen: Result := HasAt(Value, 0, Wanted, IgnoreCase) and
      ((Length(Value) = Length(Wanted)) or (Value[Length(Wanted) + 1] = '-'));
    else Result := False;
  end;
end;

{ apart from the next one, as texts are copied here }
function AttributeTextMatches(const Text: TAtomicString; Selector: PCSSSelector; IgnoreCase: Boolean): Boolean;
begin
  Result := AttributeValueMatches(Text, Selector.Value, Selector.Match, IgnoreCase);
end;

{ also apart: is it the same name but for its namespace, which may be *, or for its capital letters? SVG elements in
  HTML have some attributes with those }
function OtherNameMatches(Element: TElement; Item: PAttribute; Name: PQualifiedNameImpl): Boolean;
begin
  if (Name^.NamespaceURI <> StarAtom) and (Name^.NamespaceURI <> Item.Name.Impl^.NamespaceURI) then Exit(False);
  Result := (Item.Name.Impl^.LocalName = Name^.LocalName) or
    (not Element.IsHTMLElement and EqualIgnoringAsciiCase(Item.Name.Impl^.LocalName.Text, Name^.LocalName.Text));
end;

{ This is asked of each element of a page when a script looks for one with a certain attribute, and most do not have it.
  So names are compared as pointers, and nothing is copied. }
function AnyAttributeMatches(Element: TElement; Selector: PCSSSelector): Boolean;
var
  Name: PQualifiedNameImpl;
  Item: PAttribute;
  IgnoreCase: Boolean;
  I: SizeInt;
begin
  Name := Selector.AttributeImpl;
  for I := 0 to Element.AttributeList^.Size - 1 do
  begin
    Item := Element.AttributeList^.Peek(I);
    if Item.Name.Impl <> Name then
    begin
      if (Item.Name.Impl^.LocalName <> Name^.LocalName) and Element.IsHTMLElement then Continue;
      if not OtherNameMatches(Element, Item, Name) then Continue;
    end;
    if Selector.Match = kAttributeSet then Exit(True);
    IgnoreCase := (Selector.AttributeMatch = TAttributeMatchType.kCaseInsensitive) or
      Selector.LegacyCaseInsensitiveMatch;
    if (Selector.Match = kAttributeExact) and not IgnoreCase then
    begin
      if Selector.HasValue(Item.Value) then Exit(True);
    end
    else if AttributeTextMatches(Item.Value, Selector, IgnoreCase) then Exit(True);
    if Name^.NamespaceURI <> StarAtom then Exit(False);
  end;
  Result := False;
end;

{ --- elements --- }

function NamespaceMatches(Element: TElement; const Name: TQualifiedName): Boolean; inline;
begin
  { compared where they are, as a copy of a string has to be counted }
  Result := (Name.Impl^.NamespaceURI = StarAtom) or (Name.Impl^.NamespaceURI = Element.TagQName.Impl^.NamespaceURI);
end;

{ apart, as it copies the names }
function IsSameInCapitals(Element: TElement; const Name: TQualifiedName): Boolean;
begin
  Result := Element.TagQName.LocalNameUpper = Name.LocalNameUpper;
end;

function MatchesTagName(Element: TElement; const Name: TQualifiedName): Boolean;
begin
  { the names of SVG that have capital letters are written in small ones in selectors }
  Result := ((Element.TagQName.Impl^.LocalName = Name.Impl^.LocalName) or
    (not Element.IsHTMLElement and IsSameInCapitals(Element, Name))) and
    NamespaceMatches(Element, Name);
end;

{ Classes are atoms: two of them are the same if their addresses are, so this is only a few comparisons of numbers. }
function HasClass(Element: TElement; Selector: PCSSSelector): Boolean;
var I: SizeInt;
begin
  for I := 0 to Element.ClassList^.Size - 1 do
    if Selector.HasValue(Element.ClassList^.Peek(I)^) then Exit(True);
  Result := False;
end;

{ apart, as the id is copied }
function HasId(Element: TElement; Selector: PCSSSelector): Boolean;
var
  Id: TAtomicString;
begin
  Id := Element.IdForStyleResolution;
  Result := not Id.IsEmpty and Selector.HasValue(Id);
end;

function IsSameType(A, B: TElement): Boolean; inline;
begin
  Result := (A.TagQName.Impl^.LocalName = B.TagQName.Impl^.LocalName) and
    (A.TagQName.Impl^.NamespaceURI = B.TagQName.Impl^.NamespaceURI);
end;

{ :empty: comments do not count, but a single space does. }
function IsEmptyElement(Element: TElement): Boolean;
var Node: TNode;
begin
  Node := Element.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode or (Node.IsTextNode and (TText(Node).Length > 0)) then Exit(False);
    Node := Node.NextSibling;
  end;
  Result := True;
end;

{ an element with the name of one that a script may make is not defined until it does so }
function IsDefined(Element: TElement): Boolean;
const
  { names with a - that are of SVG and MathML }
  kNotCustom: array[0..7] of UnicodeString = ('annotation-xml', 'color-profile', 'font-face', 'font-face-src',
    'font-face-uri', 'font-face-format', 'font-face-name', 'missing-glyph');
var
  Name, Other: UnicodeString;
begin
  if not Element.IsHTMLElement then Exit(True);
  if Element.HTMLTag <> kUnknownTag then Exit(not Element.HasAttribute(kIsAttr));
  Name := Element.LocalName;
  if (Pos('-', Name) < 2) or not IsAsciiLower(Name[1]) or HasAsciiUpper(Name) then Exit(True);
  for Other in kNotCustom do
    if Name = Other then Exit(True);
  Result := False;
end;

function IsMedia(Element: TElement): Boolean; inline;
begin
  Result := Element.HTMLTag in [kAudioTag, kVideoTag];
end;

{ :lang(de) also finds de-AT, but not den: the range must end at a -. }
function CheckLanguage(Element: TElement; const Ranges: TAtomicStrings): Boolean;
var
  Language: TAtomicString;
  Range: UnicodeString;
begin
  ComputeInheritedLanguage(Element, Language);
  if Language.IsEmpty or not IsValidLanguage(Language, False) then Exit(False);
  Range := Ranges[0];
  Result := StartsWithIgnoringAsciiCase(Language, Range) and
    ((Language.Length = Length(Range)) or (Language.Text[Length(Range) + 1] = '-'));
end;

function CheckDirection(Element: TElement; const Direction: UnicodeString): Boolean;
begin
  if EqualIgnoringAsciiCase(Direction, 'ltr') then Result := DirectionalityOf(Element) = TTextDirection.kLtr
  else if EqualIgnoringAsciiCase(Direction, 'rtl') then Result := DirectionalityOf(Element) = TTextDirection.kRtl
  else Result := False;
end;

{ --- TSelectorChecker --- }

{ A selector is read from right to left: "nav > a.on" first looks at the element itself (a.on), and only if that fits at
  what is around it. Most selectors fail at the first step, so this is quick. }
function TSelectorChecker.Match(const Context: TSelectorCheckingContext; out Match: TSelectorMatchResult): Boolean;
var First: TSelectorCheckingContext;
begin
  Match := Default(TSelectorMatchResult);
  Match.Proximity := kNoProximity;
  First := Context;
  if First.Subject = nil then First.Subject := First.Element;
  Result := MatchSelector(First, Match) = kSelectorMatches;
end;

function TSelectorChecker.Match(const Context: TSelectorCheckingContext): Boolean;
var Ignored: TSelectorMatchResult;
begin
  Result := Match(Context, Ignored);
end;

{ The heart of it. Checks one simple selector (such as .on), then goes on to the next on the left: MatchForSubSelector
  if it is about the same element, MatchForRelation if there is a space, > , + or ~ between them. IsHasChecked: this one
  is a :has() that the caller looks after, so that only the rest is to be checked. }
function TSelectorChecker.MatchSelector(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult;
  IsHasChecked: Boolean): TMatchStatus;
var
  OneResult, Before: TSelectorMatchResult;
  Pseudo: TPseudoId;
  IsHas: Boolean;
begin
  if (Context.StyleScope <> nil) and
    (Context.Selector.IsScopeContaining or Context.Selector.IsLastInComplexSelector) then
    Exit(MatchForScopeActivation(Context, Match));

  { :has() comes last, when everything else fits. It is the most work, as it looks through all that is in the element.
    And an element that has been asked for it has to be looked at again after changes in it, so few should be asked. }
  IsHas := (Context.Selector.Match = kPseudoClass) and (Context.Selector.PseudoType = kPseudoHas);
  if IsHas and not IsHasChecked then
  begin
    Before := Match;
    OneResult := Match;
    Result := MatchSelector(Context, Match, True);
    if (Result = kSelectorMatches) and not CheckOne(Context, OneResult) then
    begin
      Match := Before;
      Result := kSelectorFailsLocally;
    end;
    Exit;
  end;

  { Rules are kept sorted by id, class or tag. If the rule was found under the class "on", there is no need to check
    again that the element has it. }
  if not IsHas and not (Context.Selector.IsCoveredByBucketing and not Context.IsSubSelector) then
  begin
    OneResult := Match;
    OneResult.DynamicPseudo := kPseudoIdNone;
    if not CheckOne(Context, OneResult) then Exit(kSelectorFailsLocally);
    if OneResult.DynamicPseudo <> kPseudoIdNone then
      Match.DynamicPseudo := OneResult.DynamicPseudo;
  end;
  if (Context.Selector.IsLastInComplexSelector or
    not (Context.Selector.Relation in [kSubSelector, kPseudoChild])) and
    { The rightmost part has been read. We want the style of ::before, but this selector is not for it. }
    (Context.PseudoId <> kPseudoIdNone) and (Context.PseudoId <> Match.DynamicPseudo) then
    Exit(kSelectorFailsCompletely);
  if Context.Selector.IsLastInComplexSelector then Exit(kSelectorMatches);
  if Context.Selector.Relation = kSubSelector then Exit(MatchForSubSelector(Context, Match));
  { What is further to the left is about other elements. Their pseudo-elements must not get mixed up with ours. }
  Pseudo := Match.DynamicPseudo;
  Match.DynamicPseudo := kPseudoIdNone;
  Result := MatchForRelation(Context, Match);
  Match.DynamicPseudo := Pseudo;
end;

{ On to the next simple selector for the same element, as from .on to a in "a.on". }
function TSelectorChecker.MatchForSubSelector(const Context: TSelectorCheckingContext;
  var Match: TSelectorMatchResult): TMatchStatus;
var Next: TSelectorCheckingContext;
begin
  Next := Context;
  Next.Selector := Context.Selector.NextSimpleSelector;
  Next.PreviouslyMatchedPseudoElement := Match.DynamicPseudo;
  Next.IsSubSelector := True;
  Result := MatchSelector(Next, Match);
end;

{ A rule in @scope is tried once for each element that a scope begins at, since :scope means something else each time. }
function TSelectorChecker.MatchForScopeActivation(const Context: TSelectorCheckingContext;
  var Match: TSelectorMatchResult): TMatchStatus;
var
  Next: TSelectorCheckingContext;
  Activations: TScopeActivations;
  I: SizeInt;
begin
  Activations := EnsureActivations(Context.Subject, Context.StyleScope, Context.Scope);
  if Activations.IsEmpty then Exit(kSelectorFailsCompletely);
  Next := Context;
  Next.IsSubSelector := True;
  Next.StyleScope := nil;
  { the nearest first }
  for I := Activations.Size - 1 downto 0 do
  begin
    Next.Scope := Activations[I].Root;
    if MatchSelector(Next, Match) = kSelectorMatches then
    begin
      Match.Proximity := Activations[I].Proximity;
      Exit(kSelectorMatches);
    end;
  end;
  Result := kSelectorFailsLocally;
end;

{ The element is fine; now for those around it. The answers other than "matches" tell how far there is any sense in
  looking on: kSelectorFailsLocally only rules out this place, kSelectorFailsAllSiblings also all before it under the
  same parent, and kSelectorFailsCompletely everything. That keeps selectors with many spaces from trying each
  combination. }
function TSelectorChecker.MatchForRelation(const Context: TSelectorCheckingContext;
  var Match: TSelectorMatchResult): TMatchStatus;
var
  Next: TSelectorCheckingContext;

  { to what is around the element; for a style sheet in a shadow tree also to the host of that }
  procedure GoUp;
  var
    Parent: TContainerNode;
  begin
    Parent := Next.Element.ParentNode;
    if Next.IsHost then Next.Element := nil
    else if (Parent is TShadowRoot) and (Parent = Context.Scope) then
    begin
      Next.Element := TShadowRoot(Parent).Host;
      Next.IsHost := True;
    end
    else Next.Element := Next.Element.ParentElement;
  end;

begin
  Next := Context;
  Next.Selector := Context.Selector.NextSimpleSelector;
  Next.IsNotRightmost := True;
  Next.IsSubSelector := False;
  Next.PseudoId := kPseudoIdNone;
  Next.PreviouslyMatchedPseudoElement := kPseudoIdNone;
  case Context.Selector.Relation of
    kDescendant, kRelativeDescendant:
    begin
      GoUp;
      while Next.Element <> nil do
      begin
        Result := MatchSelector(Next, Match);
        if Result in [kSelectorMatches, kSelectorFailsCompletely] then Exit;
        GoUp;
      end;
      Result := kSelectorFailsCompletely;
    end;
    kChild, kRelativeChild:
    begin
      GoUp;
      if Next.Element = nil then Exit(kSelectorFailsCompletely);
      Result := MatchSelector(Next, Match);
      if Result = kSelectorFailsLocally then Result := kSelectorFailsAllSiblings;
    end;
    kDirectAdjacent, kRelativeDirectAdjacent:
    begin
      NoteSiblings(Context.Element);
      Next.Element := PreviousElementSibling(Next.Element);
      if Next.Element = nil then Exit(kSelectorFailsAllSiblings);
      Result := MatchSelector(Next, Match);
    end;
    kIndirectAdjacent, kRelativeIndirectAdjacent:
    begin
      NoteSiblings(Context.Element);
      Next.Element := PreviousElementSibling(Next.Element);
      while Next.Element <> nil do
      begin
        Result := MatchSelector(Next, Match);
        if Result in [kSelectorMatches, kSelectorFailsAllSiblings, kSelectorFailsCompletely] then Exit;
        Next.Element := PreviousElementSibling(Next.Element);
      end;
      Result := kSelectorFailsAllSiblings;
    end;
    { From a part of a control, such as the text of a placeholder, out to the control itself. }
    kUAShadow:
    begin
      Next.Element := Next.Element.ShadowHost;
      { a page does not reach the parts of the parts }
      if (Next.Element = nil) or (Context.Scope <> nil) and (Next.Element.TreeRoot <> Context.Scope) and
        not ((Context.Scope is TShadowRoot) and (TShadowRoot(Context.Scope).Host = Next.Element)) then
        Exit(kSelectorFailsCompletely);
      Next.IsHost := (Context.Scope <> nil) and (Next.Element.TreeRoot <> Context.Scope);
      Result := MatchSelector(Next, Match);
    end;
    kShadowSlot:
    begin
      { to the slot in the tree of the style sheet }
      Next.Element := Next.Element.AssignedSlot;
      while (Next.Element <> nil) and (Next.Element.TreeRoot <> Context.Scope) do
        Next.Element := Next.Element.AssignedSlot;
      if Next.Element = nil then Exit(kSelectorFailsCompletely);
      Result := MatchSelector(Next, Match);
    end;
    kShadowPart:
    begin
      Next.Element := Next.Element.ShadowHost;
      if Next.Element = nil then Exit(kSelectorFailsCompletely);
      if Next.Element.TreeRoot <> Context.Scope then
      begin
        { :host::part() }
        if not (Context.Scope is TShadowRoot) or (TShadowRoot(Context.Scope).Host <> Next.Element) then
          Exit(kSelectorFailsCompletely);
        Next.IsHost := True;
      end;
      Result := MatchSelector(Next, Match);
    end;
    else Result := kSelectorFailsCompletely;
  end;
end;

{ Does this single simple selector fit? For the host of a shadow tree the style sheets inside can only use :host and its
  like: the host belongs to the tree outside. }
function TSelectorChecker.CheckOne(const Context: TSelectorCheckingContext; var Match: TSelectorMatchResult):
  Boolean;
begin
  if Context.IsHost and not ((Context.Selector.Match = kPseudoClass) and (Context.Selector.PseudoType in [kPseudoHost,
    kPseudoHostContext, kPseudoIs, kPseudoWhere, kPseudoAny, kPseudoNot, kPseudoHas, kPseudoParent])) and
    (Context.Selector.Match <> kPseudoElement) then
    Exit(False);
  case Context.Selector.Match of
    kTag: Result := MatchesTagName(Context.Element, Context.Selector.TagQName);
    kUniversalTag: Result := NamespaceMatches(Context.Element, Context.Selector.TagQName);
    kClass: Result := HasClass(Context.Element, Context.Selector);
    kId: Result := HasId(Context.Element, Context.Selector);
    kPseudoClass: Result := CheckPseudoClass(Context);
    kPseudoElement: Result := CheckPseudoElement(Context, Match);
    else Result := Context.Selector.IsAttributeSelector and AnyAttributeMatches(Context.Element, Context.Selector);
  end;
end;

{ For :is(), :not(), :where() and all others with a list in brackets: one that fits is enough. }
function TSelectorChecker.MatchesAnyInList(const Context: TSelectorCheckingContext; List: PCSSSelector): Boolean;
var
  Sub: TSelectorCheckingContext;
  Ignored: TSelectorMatchResult;
begin
  Sub := Context;
  Sub.Selector := List;
  Sub.IsSubSelector := True;
  Sub.IsInNestedSelector := True;
  Sub.PseudoId := kPseudoIdNone;
  while Sub.Selector <> nil do
  begin
    if Match(Sub, Ignored) then Exit(True);
    Sub.Selector := TCSSSelectorList.Next(Sub.Selector);
  end;
  Result := False;
end;

{ :has() turns the question around: from the element down to those that may fit the argument. So it depends on the first
  relation in the argument where to look, for example only among the children for :has(> img). }
function TSelectorChecker.CheckHas(const Context: TSelectorCheckingContext): Boolean;
var
  Sub: TSelectorCheckingContext;
  Leftmost: TRelationType;
  IsCompound: Boolean;

  { of the last compound. IsCompound: is it the only one? }
  procedure FindRelation(Selector: PCSSSelector);
  begin
    IsCompound := True;
    while Selector.Relation < kRelativeDescendant do
    begin
      if Selector.Relation <> kSubSelector then IsCompound := False;
      Selector := Selector.NextSimpleSelector;
      if Selector = nil then
      begin
        Leftmost := kRelativeDescendant;
        Exit;
      end;
    end;
    Leftmost := Selector.Relation;
  end;

  function Check(Element: TElement): Boolean;
  var Ignored: TSelectorMatchResult;
  begin
    Sub.Element := Element;
    Result := Match(Sub, Ignored);
  end;

  function CheckDescendants(Element: TElement): Boolean;
  var Node: TElement;
  begin
    Node := NextElement(Element, Element);
    while Node <> nil do
    begin
      if Check(Node) then Exit(True);
      Node := NextElement(Node, Element);
    end;
    Result := False;
  end;

var Node: TElement;
begin
  { :has() in :has() is wrong, but may come from & }
  if Context.IsInsideHas then Exit(False);
  Sub := Default(TSelectorCheckingContext);
  Sub.Scope := Context.Scope;
  Sub.RelativeAnchor := Context.Element;
  Sub.IsInsideHas := True;
  Sub.Selector := Context.Selector.SelectorList.First;
  while Sub.Selector <> nil do
  begin
    FindRelation(Sub.Selector);
    { remembered, so that blink.style_engine knows which elements later changes matter for }
    if not (Leftmost in [kRelativeDirectAdjacent, kRelativeIndirectAdjacent]) then
      Context.Element.SetFlag(kAskedForHasFlag)
    else if Context.Element.ParentNode <> nil then
    begin
      Context.Element.SetFlag(kAskedForFollowingFlag);
      Context.Element.ParentNode.SetFlag(kChildAskedForFollowingFlag);
    end;
    case Leftmost of
      kRelativeDescendant: if CheckDescendants(Context.Element) then Exit(True);
      kRelativeChild:
        if not IsCompound then
        begin
          if CheckDescendants(Context.Element) then Exit(True);
        end
        else
        begin
          Node := Context.Element.FirstElementChild;
          while Node <> nil do
          begin
            if Check(Node) then Exit(True);
            Node := NextElementSibling(Node);
          end;
        end;
      else
        Node := NextElementSibling(Context.Element);
        while Node <> nil do
        begin
          if Check(Node) or (not IsCompound and CheckDescendants(Node)) then Exit(True);
          { For + only the very next one counts. }
          if IsCompound and (Leftmost = kRelativeDirectAdjacent) then Break;
          Node := NextElementSibling(Node);
        end;
    end;
    Sub.Selector := TCSSSelectorList.Next(Sub.Selector);
  end;
  Result := False;
end;

{ What is in the brackets is about the host as an element of the tree outside. :host-context() also tries everything
  above the host, through all shadow trees. }
function TSelectorChecker.CheckHost(const Context: TSelectorCheckingContext): Boolean;
var
  List: PCSSSelector;
  Sub: TSelectorCheckingContext;
begin
  if not (Context.Scope is TShadowRoot) or (TShadowRoot(Context.Scope).Host <> Context.Element) then Exit(False);
  if Context.Selector.SelectorList = nil then Exit(True);
  List := Context.Selector.SelectorList.First;
  Sub := Context;
  Sub.IsHost := False;
  Sub.Scope := Context.Element.ContainingShadowRoot;
  if Sub.Scope = nil then Sub.Scope := Context.Element.GetDocument;
  Result := MatchesAnyInList(Sub, List);
  if Context.Selector.PseudoType = kPseudoHost then Exit;
  while not Result do
  begin
    if Sub.Element.AssignedSlot <> nil then Sub.Element := Sub.Element.AssignedSlot
    else if Sub.Element.ParentElement <> nil then Sub.Element := Sub.Element.ParentElement
    else Sub.Element := Sub.Element.ShadowHost;
    if Sub.Element = nil then Exit;
    Result := MatchesAnyInList(Sub, List);
  end;
end;

{ :scope. Without @scope that is the root of the page, the same as :root. }
function TSelectorChecker.CheckScope(const Context: TSelectorCheckingContext): Boolean;
begin
  if Context.Scope = nil then Result := False
  else if Context.Scope.IsElementNode then Result := Context.Scope = Context.Element
  else Result := Context.Element = Context.Element.GetDocument.DocumentElement;
end;

{ The number of the element among its siblings, for :nth-child() and the like. All siblings get their number at the same
  time, because they will be asked next; otherwise a list with a thousand lines would be gone through a thousand times.
  }
function TSelectorChecker.NthIndex(Element: TElement; Kind: TNthKind): LongInt;
var
  Found: THashMap<TElement, LongInt>.PEntry;
  Sibling: TElement;
  Count: LongInt;
begin
  Found := FNth[Kind].Find(Element);
  if Found <> nil then Exit(Found.Value);
  { the numbers of all of them }
  if Kind in [kFromFirst, kOfTypeFromFirst] then
  begin
    Sibling := Element;
    while PreviousElementSibling(Sibling) <> nil do Sibling := PreviousElementSibling(Sibling);
  end
  else
  begin
    Sibling := Element;
    while NextElementSibling(Sibling) <> nil do Sibling := NextElementSibling(Sibling);
  end;
  Count := 0;
  Result := 0;
  while Sibling <> nil do
  begin
    if (Kind in [kFromFirst, kFromLast]) or IsSameType(Sibling, Element) then
    begin
      Inc(Count);
      FNth[Kind].Set_(Sibling, Count);
      if Sibling = Element then Result := Count;
    end;
    if Kind in [kFromFirst, kOfTypeFromFirst] then Sibling := NextElementSibling(Sibling)
    else Sibling := PreviousElementSibling(Sibling);
  end;
end;

{ Here the numbers depend on the selectors in the brackets, so nothing is kept. }
function TSelectorChecker.NthIndexOf(const Context: TSelectorCheckingContext; FromLast: Boolean): LongInt;
var Sibling: TSelectorCheckingContext;
begin
  Result := 1;
  Sibling := Context;
  repeat
    if FromLast then Sibling.Element := NextElementSibling(Sibling.Element)
    else Sibling.Element := PreviousElementSibling(Sibling.Element);
    if Sibling.Element = nil then Exit;
    if MatchesAnyInList(Sibling, Context.Selector.SelectorList.First) then Inc(Result);
  until False;
end;

{ is Other the element, or something in it as it is shown? }
function IsUnder(Element, Other: TElement): Boolean;
begin
  while (Other <> nil) and (Other <> Element) do Other := FlatParentElement(Other);
  Result := Other <> nil;
end;

{ one that passes the focus on has it when something in it has }
function HasFocus(Element: TElement): Boolean;
var Focused: TElement;
begin
  Focused := Element.GetDocument.FocusedElement;
  if Focused = nil then Exit(False);
  Result := (Focused = Element) or (Element.AuthorShadowRoot <> nil) and
    Element.AuthorShadowRoot.DelegatesFocus and Element.AuthorShadowRoot.ShadowIncludes(Focused) or
    { of an input for a date it is one of its fields }
    (Element is TShadowPartElement) and TShadowPartElement(Element).IsCurrent and (Element.ShadowHost = Focused);
end;

{ One line for each pseudo-class. Those that are not here, among them all that Chromium reads but that never apply here,
  do not fit. }
function TSelectorChecker.CheckPseudoClass(const Context: TSelectorCheckingContext): Boolean;
var
  Selector: PCSSSelector;
  Element, Host: TElement;
  List: PCSSSelector;
begin
  Selector := Context.Selector;
  Element := Context.Element;
  Result := False;
  if Selector.IsChildIndexedSelector then NoteSiblings(Element);
  case Selector.PseudoType of
    kPseudoNot: Result := not MatchesAnyInList(Context, Selector.SelectorList.First);
    kPseudoHost, kPseudoHostContext: Result := CheckHost(Context);
    kPseudoIs, kPseudoWhere, kPseudoAny: Result := MatchesAnyInList(Context, Selector.SelectorListOrParent);
    { The & of nested rules: the selectors of the rule around it, or :scope if there is none. }
    kPseudoParent:
    begin
      List := Selector.SelectorListOrParent;
      if List = nil then Result := CheckScope(Context) else Result := MatchesAnyInList(Context, List);
    end;
    kPseudoScope: Result := CheckScope(Context);
    kPseudoHas: Result := CheckHas(Context);
    kPseudoRelativeAnchor: Result := Context.RelativeAnchor = Element;

    kPseudoTarget: Result := Element = Element.GetDocument.CSSTarget;
    { the element remembers that it was asked: only then the page has to be looked at again when the mouse moves }
    kPseudoHover:
    begin
      Element.SetFlag(kAffectedByHoverFlag);
      Result := IsUnder(Element, Element.GetDocument.HoverElement);
    end;
    kPseudoActive:
    begin
      Element.SetFlag(kAffectedByActiveFlag);
      Result := IsUnder(Element, Element.GetDocument.ActiveElement);
    end;
    { Nothing to remember here: only the element with the focus, and the hosts of the shadow trees that it is in, can have
      another answer, and the document looks after those itself. }
    kPseudoFocus, kPseudoFocusVisible:
      Result := HasFocus(Element) and
        ((Selector.PseudoType = kPseudoFocus) or not Element.GetDocument.HidesFocus);
    kPseudoFocusWithin:
    begin
      Element.SetFlag(kAffectedByFocusFlag);
      Host := Element.GetDocument.FocusedElement;
      while (Host <> nil) and (Host <> Element) do Host := FlatParentElement(Host);
      Result := Host <> nil;
    end;
    kPseudoRoot: Result := Element = Element.GetDocument.DocumentElement;
    kPseudoEmpty:
    begin
      Element.SetFlag(kAffectedByEmptyFlag);
      Result := IsEmptyElement(Element);
    end;
    kPseudoFirstChild: Result := PreviousElementSibling(Element) = nil;
    kPseudoLastChild: Result := NextElementSibling(Element) = nil;
    kPseudoOnlyChild: Result := (PreviousElementSibling(Element) = nil) and (NextElementSibling(Element) = nil);
    kPseudoFirstOfType: Result := NthIndex(Element, kOfTypeFromFirst) = 1;
    kPseudoLastOfType: Result := NthIndex(Element, kOfTypeFromLast) = 1;
    kPseudoOnlyOfType: Result := (NthIndex(Element, kOfTypeFromFirst) = 1) and
      (NthIndex(Element, kOfTypeFromLast) = 1);
    kPseudoNthChild, kPseudoNthLastChild:
      if Selector.SelectorList <> nil then
        Result := MatchesAnyInList(Context, Selector.SelectorList.First) and
          Selector.MatchNth(NthIndexOf(Context, Selector.PseudoType = kPseudoNthLastChild))
      else if Selector.PseudoType = kPseudoNthChild then Result := Selector.MatchNth(NthIndex(Element, kFromFirst))
      else Result := Selector.MatchNth(NthIndex(Element, kFromLast));
    kPseudoNthOfType: Result := Selector.MatchNth(NthIndex(Element, kOfTypeFromFirst));
    kPseudoNthLastOfType: Result := Selector.MatchNth(NthIndex(Element, kOfTypeFromLast));

    kPseudoAnyLink, kPseudoWebkitAnyLink, kPseudoLink: Result := Element.IsLink;
    kPseudoLang: Result := CheckLanguage(Element, Selector.ArgumentList);
    kPseudoDir: Result := CheckDirection(Element, Selector.Argument);
    kPseudoDefined: Result := IsDefined(Element);
    kPseudoIsHtml: Result := True;

    kPseudoEnabled: Result := IsEnabled(Element);
    kPseudoDisabled: Result := IsDisabled(Element);
    kPseudoChecked: Result := IsChecked(Element) or IsSelected(Element);
    kPseudoIndeterminate: Result := IsIndeterminate(Element);
    kPseudoDefault: Result := IsDefaultControl(Element);
    kPseudoRequired: Result := IsRequiredControl(Element);
    kPseudoOptional: Result := IsOptionalControl(Element);
    kPseudoReadOnly: Result := Element.IsHTMLElement and not IsReadWrite(Element);
    kPseudoReadWrite: Result := IsReadWrite(Element);
    kPseudoPlaceholderShown: Result := IsPlaceholderShown(Element);
    kPseudoValid: Result := CanBeValidated(Element) and IsValid(Element);
    kPseudoInvalid: Result := CanBeValidated(Element) and not IsValid(Element);
    kPseudoInRange: Result := IsInRange(Element);
    kPseudoOutOfRange: Result := IsOutOfRange(Element);
    kPseudoTextField: Result := IsTextField(Element);
    kPseudoListBox: Result := (Element.HTMLTag = kSelectTag) and not IsMenuList(Element);
    kPseudoHasDatalist: Result := HasDatalist(Element);
    kPseudoHostHasNonAutoAppearance:
    begin
      Host := Element.ShadowHost;
      Result := (Host <> nil) and (Host.Style <> nil) and
        (TComputedStyle(Host.Style).EffectiveAppearance <> TAppearance.kNoAppearance);
    end;
    kPseudoSelectHasSlottedButton:
      if (Element.HTMLTag = kSelectTag) and IsMenuList(Element) then
      begin
        Host := Element.FirstElementChild;
        Result := (Host <> nil) and (Host.HTMLTag = kButtonTag);
      end;

    kPseudoModal: Result := Element.IsModal;
    kPseudoPopoverOpen, kPseudoPopoverInTopLayer: Result := Element.IsPopoverShown;
    kPseudoDialogInTopLayer: Result := Element.IsModal;
    kPseudoOpen: Result := (Element.HTMLTag in [kDetailsTag, kDialogTag]) and Element.HasAttribute(kOpenAttr);
    kPseudoPlaying, kPseudoSeeking, kPseudoBuffering, kPseudoStalled:
      Result := IsMedia(Element) and Assigned(MatchesMediaState) and MatchesMediaState(Element, Selector.PseudoType);
    kPseudoPaused: Result := IsMedia(Element) and (not Assigned(MatchesMediaState) or
      MatchesMediaState(Element, kPseudoPaused));
    { Without scripts no media ever play, so the attribute is all there is to know. }
    kPseudoMuted:
      if Assigned(MatchesMediaState) then Result := IsMedia(Element) and MatchesMediaState(Element, kPseudoMuted)
      else Result := IsMedia(Element) and Element.HasAttribute(kMutedAttr);
  end;
end;

{ There are two kinds. Some pseudo-elements are real elements in the shadow tree of a control, slot or component, and
  can be compared like others. The rest, such as ::before, have no element; then this always fits and tells in Match
  which one the rule is for. }
function TSelectorChecker.CheckPseudoElement(const Context: TSelectorCheckingContext;
  var Match: TSelectorMatchResult): Boolean;

  { is it that part of a shadow tree? }
  function IsPart(const Name: UnicodeString): Boolean;
  begin
    Result := Context.Element.IsInShadowTree and (Context.Element.ShadowPseudoId.Text = Name);
  end;

  function IsSlottedIn(Scope: TNode): Boolean;
  var
    Slot: TElement;
  begin
    Slot := Context.Element.AssignedSlot;
    while (Slot <> nil) and (Slot.TreeRoot <> Scope) do Slot := Slot.AssignedSlot;
    Result := Slot <> nil;
  end;

  { for what is in the brackets: that is about an element of another tree }
  function OfOutside: TSelectorCheckingContext;
  begin
    Result := Context;
    Result.Scope := Context.Element.ContainingShadowRoot;
    if Result.Scope = nil then Result.Scope := Context.Element.GetDocument;
  end;

  { all that are named }
  function HasParts: Boolean;
  var
    Names: TAtomicStrings;
    Own: UnicodeString;
    I: SizeInt;
  begin
    Own := ' ' + SimplifyWhiteSpace(UnicodeString(Context.Element.GetAttribute(TQualifiedName(kPartAttr)))) + ' ';
    Names := Context.Selector.IdentList;
    for I := 0 to Names.Size - 1 do
      if Pos(' ' + UnicodeString(Names[I]) + ' ', Own) = 0 then Exit(False);
    Result := True;
  end;

begin
  if Context.IsInNestedSelector then Exit(False);
  case Context.Selector.PseudoType of
    kPseudoSlotted: Exit((Context.Scope is TShadowRoot) and IsSlottedIn(Context.Scope) and
      MatchesAnyInList(OfOutside, Context.Selector.SelectorList.First));
    kPseudoPart: Exit((Context.Element.TreeRoot <> Context.Scope) and HasParts);
    kPseudoFileSelectorButton: Exit(IsPart('-webkit-file-upload-button'));
    kPseudoPicker: Exit((Context.Selector.Argument.Text = 'select') and IsPart('picker(select)'));
    kPseudoPlaceholder: Exit(IsPart('-webkit-input-placeholder'));
    kPseudoDetailsContent: Exit(IsPart('details-content'));
    kPseudoPermissionIcon: Exit(IsPart('permission-icon'));
    kPseudoWebKitCustomElement, kPseudoBlinkInternalElement:
      Exit(Context.Element.IsInShadowTree and (Context.Element.ShadowPseudoId = Context.Selector.Value));
    { what comes from films and from changes of page }
    kPseudoCue,
    kPseudoViewTransition, kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren,
    kPseudoViewTransitionImagePair, kPseudoViewTransitionOld, kPseudoViewTransitionNew, kPseudoScrollbarButton,
    kPseudoScrollbarCorner, kPseudoScrollbarThumb, kPseudoScrollbarTrack, kPseudoScrollbarTrackPiece,
    kPseudoOverscrollAreaParent: Exit(False);
  end;
  Match.DynamicPseudo := TCSSSelector.GetPseudoId(Context.Selector.PseudoType);
  { of two one after the other the first is not there yet }
  Result := Context.PreviouslyMatchedPseudoElement = kPseudoIdNone;
end;

{ --- @scope --- }

{ For the two lists of selectors of "@scope (from) to (to)". }
function TSelectorChecker.MatchesWithScope(Element: TElement; List: PCSSSelector; Scope: TContainerNode): Boolean;
var Context: TSelectorCheckingContext;
begin
  Context := Default(TSelectorCheckingContext);
  Context.Element := Element;
  Context.Scope := Scope;
  Context.Selector := List;
  while Context.Selector <> nil do
  begin
    if Match(Context) then Exit(True);
    Context.Selector := TCSSSelectorList.Next(Context.Selector);
  end;
  Result := False;
end;

{ At which elements around this one does the scope begin, and how far away are they? What was found for the parent is
  taken over with one more step of distance, unless the scope ends at this element; then come those that begin here. The
  result is kept for each element, so all of a page only costs one visit per element. }
function TSelectorChecker.CalculateActivations(Element: TElement; StyleScope: TStyleScope;
  const Outer: TScopeActivations): TScopeActivations;

  function IsLimit(const Activation: TScopeActivation): Boolean;
  begin
    Result := (StyleScope.To_ <> nil) and MatchesWithScope(Element, StyleScope.To_.First, Activation.Root);
  end;

var
  OfParent: TScopeActivations;
  Activation: TScopeActivation;
  Map: TScopeMap;
  Found: TScopeMap.PEntry;
  Above: TElement;
  IsRoot: Boolean;
  I: SizeInt;
begin
  Map := FActivations.At(StyleScope);
  Found := Map.Find(Element);
  if Found <> nil then Exit(Found.Value);
  Result := Default(TScopeActivations);
  if not Outer.IsEmpty then
  begin
    Above := Element.ParentElement;
    if Above = nil then Above := Element.ShadowHost;
    if (TNode(Element) <> Outer[0].Root) and (Above <> nil) then
    begin
      OfParent := CalculateActivations(Above, StyleScope, Outer);
      for I := 0 to OfParent.Size - 1 do
      begin
        Activation := OfParent[I];
        if IsLimit(Activation) then Continue;
        Inc(Activation.Proximity);
        Result.PushBack(Activation);
      end;
    end;
    for I := 0 to Outer.Size - 1 do
    begin
      if StyleScope.From <> nil then
        IsRoot := MatchesWithScope(Element, StyleScope.From.FirstSelector, Outer[I].Root)
      else IsRoot := StyleScope.ImplicitRoot = Element;
      if not IsRoot then Continue;
      Activation.Root := Element;
      Activation.Proximity := 0;
      if not IsLimit(Activation) then Result.PushBack(Activation);
      Break;
    end;
  end;
  Map := FActivations.At(StyleScope);
  Map.Set_(Element, Result);
  FActivations.Set_(StyleScope, Map);
end;

{ Scopes can be nested: an inner one begins only within the outer one. Without a parent the whole tree of the style
  sheet is the outer one, at a distance that is further than any other. }
function TSelectorChecker.EnsureActivations(Element: TElement; StyleScope: TStyleScope; Scope: TContainerNode):
  TScopeActivations;
var
  Outer: TScopeActivations;
  Activation: TScopeActivation;
begin
  if StyleScope.Parent <> nil then Outer := EnsureActivations(Element, StyleScope.Parent, Scope)
  else
  begin
    Activation.Root := Scope;
    Activation.Proximity := kNoProximity;
    Outer.PushBack(Activation);
  end;
  Result := CalculateActivations(Element, StyleScope, Outer);
end;

function ElementMatches(Element: TElement; Selectors: TCSSSelectorList): Boolean;
var
  Checker: TSelectorChecker;
  Context: TSelectorCheckingContext;
begin
  Checker := TSelectorChecker.Create;
  try
    Context := Default(TSelectorCheckingContext);
    Context.Element := Element;
    Context.Scope := Element;
    Context.Selector := Selectors.First;
    Result := True;
    while Context.Selector <> nil do
    begin
      if Checker.Match(Context) then Exit;
      Context.Selector := TCSSSelectorList.Next(Context.Selector);
    end;
    Result := False;
  finally
    Checker.Free;
  end;
end;

end.
