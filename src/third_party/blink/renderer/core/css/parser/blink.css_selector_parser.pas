{ Reads selectors.
  After Chromium 150's third_party/blink/renderer/core/css/parser/
  css_selector_parser.h and .cc. Copyright 2014-2015 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - The original gives pieces of an array that the caller has; this gives an
    array of its own.
  - It does not count which selectors pages use.
  - Features that this version of Chromium has, but not turned on, are left out:
    :link-to(), :active-navigation(), several languages in :lang(), the s after
    the value of an attribute, and pseudo-elements in :is(). }
unit blink.css_selector_parser;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.vector, blink.optional, blink.atomic_string, blink.css_parser_mode, blink.css_parser_context,
  blink.css_tokenizer, blink.css_selector, blink.computed_style_constants;

type
  { after each selector of a list: where it is in the text }
  TObserveSelector = procedure(Start, Finish: LongInt) of object;

  TSelectorParserOptions = record
    Context: TCSSParserContext;
    { may be nil, if none are known }
    Namespaces: TCSSNamespaces;
    NestingType: TCSSNestingType;
    { of a rule in a rule }
    ParentRule: TNestingParent;
    { for what may be a declaration too: goes only up to the next semicolon }
    SemicolonAbortsNestedSelector: Boolean;
    class operator Initialize(var O: TSelectorParserOptions);
  end;

{ a list of selectors that goes on up to the end; empty if there is anything wrong with it }
function ParseSelector(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions): TCSSSelectors;
{ the same up to a brace. If it is wrong, then the stream is before that }
function ConsumeSelector(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions;
  Observer: TObserveSelector): TCSSSelectors;
{ the start or the end of @scope }
function ParseScopeBoundary(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions): TCSSSelectors;
{ @supports selector(...) }
function SupportsComplexSelector(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
{ An+B, odd or even, without space before it. True if there is one }
function ConsumeANPlusB(var Stream: TCSSParserTokenStream; out A, B: LongInt): Boolean;
{ What getComputedStyle() was asked for: kPseudoIdNone if there is no colon,
  unless it is one of the first four; kPseudoIdInvalid if there is no such
  pseudo-element. Argument is what is in its parentheses }
function ParsePseudoElement(const Text: UnicodeString; out Argument: TAtomicString): TPseudoId;

implementation

uses
  Math, base.numerics.safe_conversions, base.strings.string_view, base.strings.string_number_conversions,
  blink.string_view, blink.string_functions, blink.css_value_keywords, blink.qualified_name;

type
  { what is in a selector }
  TResultFlag = (kContainsPseudo, kContainsComplexSelector, kContainsScopeOrParent);
  TResultFlags = set of TResultFlag;

  { All functions that put parts in FOutput take them away again if they fail,
    and then are False. }
  TSelectorParser = record
  private
    FOptions: TSelectorParserOptions;
    FOutput: TVector<TCSSSelector>;
    FFailedParsing, FDisallowPseudoElements: Boolean;
    { in an argument that takes only a compound }
    FInsideCompoundPseudo: Boolean;
    { the pseudo-element before this in the compound }
    FRestrictingPseudoElement: TPseudoType;
    { a default namespace does not count here: not for a * that nobody wrote, or
      not at all }
    FResistDefaultNamespace, FIgnoreDefaultNamespace: Boolean;
    FIsInsideHasArgument, FFoundHostInCompound: Boolean;
    { then a list with something wrong in it is wrong }
    FInSupportsParsing: Boolean;
    procedure Init(const Options: TSelectorParserOptions);
    function Mode: TCSSParserMode; inline;
    procedure MarkEntireComplexSelector;
    { from Start on, in an array }
    function TakeFrom(Start: SizeInt): TCSSSelectors;
    function TakeListFrom(Start: SizeInt): TCSSSelectorList;
    procedure Reverse(Start: SizeInt);
    { the lists, one inside the parentheses of a pseudo-class: nil if there is
      something wrong. A forgiving one leaves out what is wrong }
    function ConsumeComplexSelectorList(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType;
      var Flags: TResultFlags): Boolean;
    function ConsumeObservedSelectorList(var Stream: TCSSParserTokenStream; Observer: TObserveSelector): Boolean;
    function ConsumeCompoundSelectorList(var Stream: TCSSParserTokenStream;
      var Flags: TResultFlags): TCSSSelectorList;
    function ConsumeNestedSelectorList(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): TCSSSelectorList;
    function ConsumeForgivingNestedSelectorList(var Stream: TCSSParserTokenStream;
      var Flags: TResultFlags): TCSSSelectorList;
    function ConsumeForgivingCompoundSelectorList(var Stream: TCSSParserTokenStream;
      var Flags: TResultFlags): TCSSSelectorList;
    function ConsumeRelativeSelectorList(var Stream: TCSSParserTokenStream;
      var Flags: TResultFlags): TCSSSelectorList;
    procedure AddPlaceholderSelectorIfNeeded(var Stream: TCSSParserTokenStream);
    { one of each }
    function ConsumeNestedRelativeSelector(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType;
      var Flags: TResultFlags): Boolean;
    function ConsumeRelativeSelector(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    function ConsumeComplexSelector(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType;
      var Flags: TResultFlags): Boolean;
    function ConsumePartialComplexSelector(var Stream: TCSSParserTokenStream; var Combinator: TRelationType;
      HasPseudoElement: Boolean; var Flags: TResultFlags): Boolean;
    function ConsumeCompoundSelector(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    function ConsumeCompoundSelectorParts(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    { the tag, and what may come after it in a compound }
    function ConsumeName(var Stream: TCSSParserTokenStream; out Name, Prefix: TAtomicString;
      out HasPrefix: Boolean): Boolean;
    function ConsumeSimpleSelector(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    function ConsumeId(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeClass(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeAttribute(var Stream: TCSSParserTokenStream): Boolean;
    function ConsumeAttributeMatch(var Stream: TCSSParserTokenStream): TMatchType;
    function ConsumeAttributeFlags(var Stream: TCSSParserTokenStream): TAttributeMatchType;
    function ConsumePseudo(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    function ConsumePseudoArguments(var Stream: TCSSParserTokenStream; var Selector: TCSSSelector;
      var Flags: TResultFlags): Boolean;
    function ConsumeNestingParent(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
    function DefaultNamespace: TAtomicString;
    { False if there is no such prefix }
    function DetermineNamespace(const Prefix: TAtomicString; HasPrefix: Boolean; out URI: TAtomicString): Boolean;
    procedure PrependTypeSelectorIfNeeded(const Prefix: TAtomicString; HasPrefix, HasName: Boolean;
      const Name: TAtomicString; Start: SizeInt);
    procedure SplitCompoundAtImplicitCombinator(Start, Count: SizeInt);
  end;

{ What most callers want. }
class operator TSelectorParserOptions.Initialize(var O: TSelectorParserOptions);
begin
  O.Context := nil;
  O.Namespaces := nil;
  O.NestingType := TCSSNestingType.kNone;
  O.ParentRule := nil;
  O.SemicolonAbortsNestedSelector := False;
end;

function AtEndIgnoringWhitespace(var Stream: TCSSParserTokenStream): Boolean;
var SavePoint: TCSSParserSavePoint;
begin
  Stream.EnsureLookAhead;
  SavePoint.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := Stream.AtEnd;
end;

{ A selector ends at the comma before the next one, or at the brace of the rule. }
function AtEndOfComplexSelector(var Stream: TCSSParserTokenStream): Boolean;
begin
  Result := Stream.AtEnd or (Stream.Peek.GetType in [kLeftBraceToken, kCommaToken]);
end;

{ how the compound that begins with this is tied to what comes before it }
function GetImplicitCombinatorForMatching(PseudoType: TPseudoType): TRelationType;
begin
  case PseudoType of
    kPseudoSlotted: Result := kShadowSlot;
    kPseudoWebKitCustomElement, kPseudoBlinkInternalElement, kPseudoCue, kPseudoDetailsContent, kPseudoPlaceholder,
    kPseudoFileSelectorButton, kPseudoPicker, kPseudoPermissionIcon: Result := kUAShadow;
    kPseudoPart: Result := kShadowPart;
  else
    Result := kSubSelector;
  end;
end;

function NeedsImplicitCombinatorForMatching(const Selector: TCSSSelector): Boolean;
begin
  Result := GetImplicitCombinatorForMatching(Selector.PseudoType) <> kSubSelector;
end;

{ nothing that a page has may come after it in another compound }
function RestrictsTheNextCompound(const Part: TCSSSelector; Mode: TCSSParserMode): Boolean;
begin
  Result := (Part.Match = kPseudoElement) and
    not ((Mode = kUASheetMode) and (Part.PseudoType = kPseudoWebKitCustomElement));
end;

{ TSelectorParser }

procedure TSelectorParser.Init(const Options: TSelectorParserOptions);
begin
  FOptions := Options;
  FFailedParsing := False;
  FDisallowPseudoElements := False;
  FInsideCompoundPseudo := False;
  FRestrictingPseudoElement := kPseudoUnknown;
  FResistDefaultNamespace := False;
  FIgnoreDefaultNamespace := False;
  FIsInsideHasArgument := False;
  FFoundHostInCompound := False;
  FInSupportsParsing := False;
end;

function TSelectorParser.Mode: TCSSParserMode;
begin
  Result := FOptions.Context.Mode;
end;

{ Selectors stand one after the other in an array, so the last part of each one is marked. }
procedure TSelectorParser.MarkEntireComplexSelector;
begin
  FOutput.At(FOutput.Size - 1).IsLastInComplexSelector := True;
end;

{ Takes the parts from there to the end out of the output. }
function TSelectorParser.TakeFrom(Start: SizeInt): TCSSSelectors;
var I: SizeInt;
begin
  Result := nil;
  SetLength(Result, FOutput.Size - Start);
  for I := 0 to High(Result) do Result[I] := FOutput[Start + I];
  FOutput.Resize(Start);
end;

function TSelectorParser.TakeListFrom(Start: SizeInt): TCSSSelectorList;
begin
  Result := TCSSSelectorList.Create(TakeFrom(Start));
end;

{ Turns around the parts from Start to the end. }
procedure TSelectorParser.Reverse(Start: SizeInt);
var
  Last: SizeInt;
  Selector: TCSSSelector;
begin
  Last := FOutput.Size - 1;
  while Start < Last do
  begin
    Selector := FOutput[Start];
    FOutput[Start] := FOutput[Last];
    FOutput[Last] := Selector;
    Inc(Start);
    Dec(Last);
  end;
end;

{ Selectors with commas between them. One that is wrong makes all of them wrong. }
function TSelectorParser.ConsumeComplexSelectorList(var Stream: TCSSParserTokenStream;
  NestingType: TCSSNestingType; var Flags: TResultFlags): Boolean;
var Start: SizeInt;
begin
  Start := FOutput.Size;
  Result := ConsumeComplexSelector(Stream, NestingType, Flags);
  while Result and not Stream.AtEnd and (Stream.Peek.GetType = kCommaToken) do
  begin
    Stream.ConsumeIncludingWhitespace;
    Result := ConsumeComplexSelector(Stream, NestingType, Flags);
  end;
  Result := Result and not FFailedParsing;
  if not Result then FOutput.Resize(Start);
end;

{ The selectors of a rule. Observer is told where each one stands in the text, for the developer tools. }
function TSelectorParser.ConsumeObservedSelectorList(var Stream: TCSSParserTokenStream;
  Observer: TObserveSelector): Boolean;
var
  Start: SizeInt;
  TextStart: LongInt;
  Flags: TResultFlags;
  StopsAtSemicolon: Boolean;
begin
  Start := FOutput.Size;
  Flags := [];
  { In a nested rule it may turn out that this was a declaration, which ends with a semicolon. }
  StopsAtSemicolon := FOptions.SemicolonAbortsNestedSelector and (FOptions.NestingType <> TCSSNestingType.kNone);
  repeat
    Stream.EnsureLookAhead;
    TextStart := Stream.LookAheadOffset;
    if not ConsumeComplexSelector(Stream, FOptions.NestingType, Flags) or FFailedParsing or
       not AtEndOfComplexSelector(Stream) then
    begin
      if StopsAtSemicolon then Stream.SkipUntilPeekedTypeIs([kLeftBraceToken, kCommaToken, kSemicolonToken])
      else Stream.SkipUntilPeekedTypeIs([kLeftBraceToken, kCommaToken]);
      FOutput.Resize(Start);
      Exit(False);
    end;
    if Assigned(Observer) then Observer(TextStart, Stream.LookAheadOffset);
    if Stream.AtEnd or (Stream.Peek.GetType = kLeftBraceToken) or
       StopsAtSemicolon and (Stream.Peek.GetType = kSemicolonToken) then
      Exit(True);
    Stream.ConsumeIncludingWhitespace;
  until False;
end;

{ Where no combinators are allowed, as in ::slotted() and :host(). }
function TSelectorParser.ConsumeCompoundSelectorList(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): TCSSSelectorList;
var Start: SizeInt;
begin
  Result := nil;
  Start := FOutput.Size;
  repeat
    if not ConsumeCompoundSelector(Stream, Flags) then
    begin
      FOutput.Resize(Start);
      Exit;
    end;
    Stream.ConsumeWhitespace;
    MarkEntireComplexSelector;
    if Stream.AtEnd or (Stream.Peek.GetType <> kCommaToken) then Break;
    Stream.ConsumeIncludingWhitespace;
  until False;
  if FFailedParsing then FOutput.Resize(Start) else Result := TakeListFrom(Start);
end;

{ What is in the parentheses of :not(). }
function TSelectorParser.ConsumeNestedSelectorList(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): TCSSSelectorList;
var Start: SizeInt;
begin
  if FInsideCompoundPseudo then Exit(ConsumeCompoundSelectorList(Stream, Flags));
  Start := FOutput.Size;
  if ConsumeComplexSelectorList(Stream, TCSSNestingType.kNone, Flags) then Result := TakeListFrom(Start)
  else Result := nil;
end;

{ What is in :is() and :where(). A selector there that a browser does not know is left out, and the others still work. }
function TSelectorParser.ConsumeForgivingNestedSelectorList(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): TCSSSelectorList;
var
  Start, SelectorStart: SizeInt;
  State: TCSSParserTokenStream.TState;
  OldFailedParsing, Good: Boolean;
begin
  if FInsideCompoundPseudo then Exit(ConsumeForgivingCompoundSelectorList(Stream, Flags));
  if FInSupportsParsing then Exit(ConsumeNestedSelectorList(Stream, Flags));
  Start := FOutput.Size;
  while not Stream.AtEnd do
  begin
    OldFailedParsing := FFailedParsing;
    FFailedParsing := False;
    State := Stream.Save;
    SelectorStart := FOutput.Size;
    Good := ConsumeComplexSelector(Stream, TCSSNestingType.kNone, Flags) and not FFailedParsing and
      AtEndOfComplexSelector(Stream);
    FFailedParsing := OldFailedParsing;
    { Back to its beginning, to see if it had an & in it. }
    if not Good then
    begin
      FOutput.Resize(SelectorStart);
      Stream.EnsureLookAhead;
      Stream.Restore(State);
      AddPlaceholderSelectorIfNeeded(Stream);
    end;
    if Stream.Peek.GetType <> kCommaToken then Break;
    Stream.ConsumeIncludingWhitespace;
  end;
  Result := TakeListFrom(Start);
end;

{ The same where only compounds are allowed. }
function TSelectorParser.ConsumeForgivingCompoundSelectorList(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): TCSSSelectorList;
var
  Start, SelectorStart: SizeInt;
  OldFailedParsing, Good: Boolean;
begin
  if FInSupportsParsing then Exit(ConsumeCompoundSelectorList(Stream, Flags));
  Start := FOutput.Size;
  while not Stream.AtEnd do
  begin
    OldFailedParsing := FFailedParsing;
    FFailedParsing := False;
    SelectorStart := FOutput.Size;
    Good := ConsumeCompoundSelector(Stream, Flags);
    Stream.ConsumeWhitespace;
    Good := Good and not FFailedParsing and (Stream.AtEnd or (Stream.Peek.GetType = kCommaToken));
    FFailedParsing := OldFailedParsing;
    if Good then MarkEntireComplexSelector
    else
    begin
      FOutput.Resize(SelectorStart);
      Stream.SkipUntilPeekedTypeIs([kCommaToken]);
    end;
    if not Stream.AtEnd then Stream.ConsumeIncludingWhitespace;
  end;
  Result := TakeListFrom(Start);
end;

{ What is in :has(). Each may begin with a combinator. }
function TSelectorParser.ConsumeRelativeSelectorList(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): TCSSSelectorList;
var
  Start: SizeInt;
  Good: Boolean;
begin
  Start := FOutput.Size;
  Good := ConsumeRelativeSelector(Stream, Flags);
  while Good and not Stream.AtEnd and (Stream.Peek.GetType = kCommaToken) do
  begin
    Stream.ConsumeIncludingWhitespace;
    Good := ConsumeRelativeSelector(Stream, Flags);
  end;
  { not in a compound, and not after a pseudo-element }
  if Good and not FFailedParsing and not FInsideCompoundPseudo and (FRestrictingPseudoElement = kPseudoUnknown) then
    Exit(TakeListFrom(Start));
  FOutput.Resize(Start);
  Result := nil;
end;

{ goes to the comma or the end }
function ConsumeUntilCommaAndFindNestingType(var Stream: TCSSParserTokenStream): TCSSNestingType;
var
  Block: TCSSParserTokenStream.TBlockGuard;
  Token: TCSSParserToken;
  AfterColon: Boolean;

  procedure Add(NestingType: TCSSNestingType);
  begin
    if NestingType > Result then Result := NestingType;
  end;

begin
  Result := TCSSNestingType.kNone;
  AfterColon := False;
  while not Stream.AtEnd do
  begin
    Token := Stream.Peek^;
    if Token.GetBlockType = kBlockStart then
    begin
      Block.Enter(Stream);
      while not Stream.AtEnd do
      begin
        Add(ConsumeUntilCommaAndFindNestingType(Stream));
        if not Stream.AtEnd then Stream.Consume;
      end;
      Block.Leave;
      Continue;
    end;
    if Token.GetType = kCommaToken then Exit;
    if Token.IsDelimiter('&') then Add(TCSSNestingType.kNesting);
    if AfterColon and (Token.GetType = kIdentToken) and EqualIgnoringAsciiCase(Token.Value, 'scope') then
      Add(TCSSNestingType.kScope);
    AfterColon := Token.GetType = kColonToken;
    Stream.Consume;
  end;
end;

{ a selector that is wrong may still say that a rule is nested }
procedure TSelectorParser.AddPlaceholderSelectorIfNeeded(var Stream: TCSSParserTokenStream);
var
  Start: LongInt;
  NestingType: TCSSNestingType;
  Selector: TCSSSelector;
begin
  Stream.EnsureLookAhead;
  Start := Stream.LookAheadOffset;
  NestingType := ConsumeUntilCommaAndFindNestingType(Stream);
  Stream.EnsureLookAhead;
  if NestingType = TCSSNestingType.kNone then Exit;
  Selector.Match := kPseudoClass;
  Selector.SetUnparsedPlaceholder(NestingType,
    TAtomicString.Create(Stream.StringRangeAt(Start, Stream.LookAheadOffset - Start).ToString));
  Selector.IsLastInComplexSelector := True;
  FOutput.PushBack(Selector);
end;

{ the combinator, spaces too; kSubSelector if there is none }
function ConsumeCombinator(var Stream: TCSSParserTokenStream): TRelationType;
begin
  Result := kSubSelector;
  while Stream.Peek.GetType = kWhitespaceToken do
  begin
    Stream.Consume;
    Result := kDescendant;
  end;
  if Stream.Peek.GetType <> kDelimiterToken then Exit;
  case Stream.Peek.Delimiter of
    '+': Result := kDirectAdjacent;
    '~': Result := kIndirectAdjacent;
    '>': Result := kChild;
  else
    Exit;
  end;
  Stream.ConsumeIncludingWhitespace;
end;

{ Does it begin with a combinator? Spaces do not count here. }
function PeekIsCombinator(var Stream: TCSSParserTokenStream): Boolean;
begin
  Stream.ConsumeWhitespace;
  if Stream.Peek.GetType <> kDelimiterToken then Exit(False);
  case Stream.Peek.Delimiter of
    '+', '~', '>': Result := True;
  else
    Result := False;
  end;
end;

{ in :has(): what the element is that has it comes first }
function TSelectorParser.ConsumeRelativeSelector(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): Boolean;
var
  Start: SizeInt;
  Selector: TCSSSelector;
  Combinator: TRelationType;
begin
  Start := FOutput.Size;
  Selector.Match := kPseudoClass;
  Selector.UpdatePseudoType(TAtomicString.Create('-internal-relative-anchor'), False, Mode);
  FOutput.PushBack(Selector);
  Combinator := ConvertRelationToRelative(ConsumeCombinator(Stream));
  Result := ConsumePartialComplexSelector(Stream, Combinator, False, Flags);
  if Result then
  begin
    Reverse(Start);
    MarkEntireComplexSelector;
  end
  else FOutput.Resize(Start);
end;

{ Is there an & or a :scope in it, also within :is() and the like? }
function NestingTypeOfPart(const Part: TCSSSelector): TCSSNestingType;
var
  Inner: PCSSSelector;
  NestingType: TCSSNestingType;
begin
  Result := Part.GetNestingType;
  if (Part.SelectorList = nil) or not Part.SelectorList.IsValid then Exit;
  Inner := Part.SelectorList.First;
  repeat
    NestingType := NestingTypeOfPart(Inner^);
    if NestingType > Result then Result := NestingType;
    if Inner.IsLastInSelectorList or (Result = TCSSNestingType.kNesting) then Exit;
    Inc(Inner);
  until False;
end;

{ the & or :scope that comes before a selector which has none }
function CreateImplicitAnchor(NestingType: TCSSNestingType; ParentRule: TNestingParent): TCSSSelector;
begin
  if NestingType = TCSSNestingType.kNesting then Result := TCSSSelector.CreateParent(ParentRule, True)
  else Result := TCSSSelector.CreatePseudo(TAtomicString.Create('scope'), True);
  Result.IsScopeContaining := True;
end;

{ "> a" in a nested rule, which means "& > a". }
function TSelectorParser.ConsumeNestedRelativeSelector(var Stream: TCSSParserTokenStream;
  NestingType: TCSSNestingType; var Flags: TResultFlags): Boolean;
var
  Start: SizeInt;
  Combinator: TRelationType;
begin
  Start := FOutput.Size;
  FOutput.PushBack(CreateImplicitAnchor(NestingType, FOptions.ParentRule));
  Include(Flags, kContainsScopeOrParent);
  Combinator := ConsumeCombinator(Stream);
  Result := ConsumePartialComplexSelector(Stream, Combinator, False, Flags);
  if Result then
  begin
    Reverse(Start);
    MarkEntireComplexSelector;
  end
  else FOutput.Resize(Start);
end;

{ A compound comes with its parts from left to right, but the last compound is
  to be the first. So all is turned around twice: each compound, and then all. }
function TSelectorParser.ConsumeComplexSelector(var Stream: TCSSParserTokenStream; NestingType: TCSSNestingType;
  var Flags: TResultFlags): Boolean;
var
  Start, I: SizeInt;
  Combinator: TRelationType;
  HasPseudoElement: Boolean;
  Found, OfPart: TCSSNestingType;
begin
  if (NestingType <> TCSSNestingType.kNone) and PeekIsCombinator(Stream) then
    Exit(ConsumeNestedRelativeSelector(Stream, NestingType, Flags));
  Start := FOutput.Size;
  if not ConsumeCompoundSelector(Stream, Flags) then Exit(False);
  Reverse(Start);
  Combinator := ConsumeCombinator(Stream);
  if Combinator <> kSubSelector then
  begin
    Include(Flags, kContainsComplexSelector);
    HasPseudoElement := False;
    for I := Start to FOutput.Size - 1 do
      HasPseudoElement := HasPseudoElement or RestrictsTheNextCompound(FOutput[I], Mode);
    if not ConsumePartialComplexSelector(Stream, Combinator, HasPseudoElement, Flags) then
    begin
      FOutput.Resize(Start);
      Exit(False);
    end;
  end;
  Reverse(Start);
  if NestingType <> TCSSNestingType.kNone then
  begin
    Found := TCSSNestingType.kNone;
    for I := Start to FOutput.Size - 1 do
    begin
      OfPart := NestingTypeOfPart(FOutput[I]);
      if OfPart > Found then Found := OfPart;
    end;
    { A nested selector without & is about what is within the parent: "a" means "& a". }
    if Found < NestingType then
    begin
      FOutput.At(FOutput.Size - 1).Relation := kDescendant;
      FOutput.PushBack(CreateImplicitAnchor(NestingType, FOptions.ParentRule));
      Include(Flags, kContainsScopeOrParent);
    end;
  end;
  MarkEntireComplexSelector;
  Result := True;
end;

{ what comes after a compound and its combinator }
function TSelectorParser.ConsumePartialComplexSelector(var Stream: TCSSParserTokenStream;
  var Combinator: TRelationType; HasPseudoElement: Boolean; var Flags: TResultFlags): Boolean;
var
  Start, I: SizeInt;
  Next: Boolean;
begin
  repeat
    Start := FOutput.Size;
    { spaces at the end are no combinator }
    if not ConsumeCompoundSelector(Stream, Flags) then Exit(Combinator = kDescendant);
    FOutput.At(FOutput.Size - 1).Relation := Combinator;
    Reverse(Start);
    if HasPseudoElement then Exit(False);
    Next := False;
    for I := Start to FOutput.Size - 1 do Next := Next or RestrictsTheNextCompound(FOutput[I], Mode);
    HasPseudoElement := Next;
    Combinator := ConsumeCombinator(Stream);
  until Combinator = kSubSelector;
  Result := True;
end;

{ What may come after ::-webkit-scrollbar and its parts. }
function IsScrollbarPseudoClass(Pseudo: TPseudoType): Boolean;
begin
  case Pseudo of
    kPseudoEnabled, kPseudoDisabled, kPseudoHover, kPseudoActive, kPseudoHorizontal, kPseudoVertical,
    kPseudoDecrement, kPseudoIncrement, kPseudoStart, kPseudoEnd, kPseudoDoubleButton, kPseudoSingleButton,
    kPseudoNoButton, kPseudoCornerPresent, kPseudoWindowInactive: Result := True;
  else
    Result := False;
  end;
end;

{ These depend on what the user does, and make sense for most pseudo-elements. }
function IsUserActionPseudoClass(Pseudo: TPseudoType): Boolean;
begin
  case Pseudo of
    kPseudoHover, kPseudoFocus, kPseudoFocusVisible, kPseudoFocusWithin, kPseudoActive: Result := True;
  else
    Result := False;
  end;
end;

{ A pseudo-element is no element, so only a few pseudo-classes can be true for it. }
function IsPseudoClassValidAfterPseudoElement(Pseudo, PseudoElement: TPseudoType): Boolean;
begin
  case PseudoElement of
    kPseudoResizer, kPseudoScrollbar, kPseudoScrollbarCorner, kPseudoScrollbarButton, kPseudoScrollbarThumb,
    kPseudoScrollbarTrack, kPseudoScrollbarTrackPiece: Result := IsScrollbarPseudoClass(Pseudo);
    kPseudoSelection: Result := Pseudo = kPseudoWindowInactive;
    kPseudoWebKitCustomElement, kPseudoBlinkInternalElement, kPseudoFileSelectorButton:
      Result := IsUserActionPseudoClass(Pseudo);
    kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair,
    kPseudoViewTransitionOld, kPseudoViewTransitionNew: Result := Pseudo = kPseudoOnlyChild;
    kPseudoSearchText: Result := Pseudo = kPseudoCurrent;
    kPseudoScrollMarkerGroup: Result := (Pseudo = kPseudoFocusWithin) or (Pseudo = kPseudoHover);
    kPseudoScrollMarker:
      Result := IsUserActionPseudoClass(Pseudo) or (Pseudo = kPseudoTargetCurrent) or
        (Pseudo = kPseudoTargetBefore) or (Pseudo = kPseudoTargetAfter);
    kPseudoScrollButton:
      Result := IsUserActionPseudoClass(Pseudo) or (Pseudo = kPseudoDisabled) or (Pseudo = kPseudoEnabled);
  else
    Result := False;
  end;
end;

{ May this part come after that pseudo-element? With kPseudoUnknown there is none before it. }
function IsSimpleSelectorValidAfterPseudoElement(const Part: TCSSSelector; PseudoElement: TPseudoType): Boolean;
begin
  case PseudoElement of
    kPseudoUnknown: Exit(True);
    kPseudoColumn: Exit(Part.PseudoType = kPseudoScrollMarker);
    kPseudoAfter, kPseudoBefore: if Part.PseudoType = kPseudoMarker then Exit(True);
    kPseudoSlotted: Exit(Part.IsTreeAbidingPseudoElement);
  end;
  if ((PseudoElement = kPseudoPart) or TCSSSelector.IsElementBacked(PseudoElement)) and Part.IsAllowedAfterPart then
    Exit(True);
  if Part.Match <> kPseudoClass then Exit(False);
  case Part.PseudoType of
    { what is in it is looked at in turn }
    kPseudoIs, kPseudoWhere, kPseudoNot: Result := True;
  else
    Result := IsPseudoClassValidAfterPseudoElement(Part.PseudoType, PseudoElement);
  end;
end;

{ One compound, such as a.b:hover. What was known about the one around it is put back afterwards. }
function TSelectorParser.ConsumeCompoundSelector(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): Boolean;
var
  Start: SizeInt;
  OldRestricting: TPseudoType;
  OldFoundHost, OldIgnore: Boolean;
begin
  Start := FOutput.Size;
  OldRestricting := FRestrictingPseudoElement;
  OldFoundHost := FFoundHostInCompound;
  OldIgnore := FIgnoreDefaultNamespace;
  FFoundHostInCompound := False;
  Result := ConsumeCompoundSelectorParts(Stream, Flags);
  FRestrictingPseudoElement := OldRestricting;
  FFoundHostInCompound := OldFoundHost;
  FIgnoreDefaultNamespace := OldIgnore;
  if not Result then FOutput.Resize(Start);
end;

{  }
function TSelectorParser.ConsumeCompoundSelectorParts(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): Boolean;
var
  Start, I: SizeInt;
  Name, Prefix, URI: TAtomicString;
  HasName, HasPrefix: Boolean;
begin
  Start := FOutput.Size;
  HasName := ConsumeName(Stream, Name, Prefix, HasPrefix);
  if FOptions.Context.IsHTMLDocument then Name := Name.ToAsciiLower;
  { ::slotted(div)::before div }
  if (FRestrictingPseudoElement <> kPseudoUnknown) and HasName then
  begin
    FFailedParsing := True;
    Exit(False);
  end;
  while ConsumeSimpleSelector(Stream, Flags) do
  begin
    if FOutput.Peek(FOutput.Size - 1).Match = kPseudoElement then
      FRestrictingPseudoElement := FOutput.Peek(FOutput.Size - 1).PseudoType;
    FOutput.At(FOutput.Size - 1).Relation := kSubSelector;
  end;
  { :host:has(.a) looks in the shadow tree }
  if FFoundHostInCompound then
    for I := Start to FOutput.Size - 1 do
      if FOutput.Peek(I).PseudoType = kPseudoHas then FOutput.At(I).SetHasArgumentMatchInShadowTree;
  FIgnoreDefaultNamespace := FIgnoreDefaultNamespace or
    FResistDefaultNamespace and not HasName and AtEndIgnoringWhitespace(Stream);
  { Only a name: the most frequent selector there is. }
  if FOutput.Size = Start then
  begin
    if not HasName then Exit(False);
    if not DetermineNamespace(Prefix, HasPrefix, URI) then
    begin
      FFailedParsing := True;
      Exit(False);
    end;
    if URI = DefaultNamespace then
    begin
      Prefix := NullAtom;
      HasPrefix := False;
    end;
    FOutput.PushBack(TCSSSelector.CreateTag(TQualifiedName.Create(Prefix, Name, URI), False,
      HasPrefix and Prefix.IsEmpty));
    Exit(True);
  end;
  PrependTypeSelectorIfNeeded(Prefix, HasPrefix, HasName, Name, Start);
  for I := Start to FOutput.Size - 2 do FOutput.At(I).Relation := kSubSelector;
  SplitCompoundAtImplicitCombinator(Start, FOutput.Size - Start);
  Result := True;
end;

{ One part. Its first token says which kind it is. }
function TSelectorParser.ConsumeSimpleSelector(var Stream: TCSSParserTokenStream;
  var Flags: TResultFlags): Boolean;
var
  Token: PCSSParserToken;
  Mine: TResultFlags;
  Good: Boolean;
begin
  Mine := [];
  Token := Stream.Peek;
  if Token.GetType = kHashToken then Good := ConsumeId(Stream)
  else if Token.IsDelimiter('.') then Good := ConsumeClass(Stream)
  else if Token.GetType = kLeftBracketToken then Good := ConsumeAttribute(Stream)
  else if Token.GetType = kColonToken then
  begin
    Good := ConsumePseudo(Stream, Mine);
    if Good then Include(Mine, kContainsPseudo);
  end
  else if Token.IsDelimiter('&') then Good := ConsumeNestingParent(Stream, Mine)
  else Exit(False);
  { the browser's own style sheet has some that are not valid }
  if not Good or (Mode <> kUASheetMode) and
     not IsSimpleSelectorValidAfterPseudoElement(FOutput.Back, FRestrictingPseudoElement) then
  begin
    FFailedParsing := True;
    Exit(False);
  end;
  if kContainsScopeOrParent in Mine then FOutput.At(FOutput.Size - 1).IsScopeContaining := True;
  Flags := Flags + Mine;
  Result := True;
end;

{ An empty name is *. }
function TSelectorParser.ConsumeName(var Stream: TCSSParserTokenStream; out Name, Prefix: TAtomicString;
  out HasPrefix: Boolean): Boolean;
var SavePoint: TCSSParserSavePoint;
begin
  Name := NullAtom;
  Prefix := NullAtom;
  HasPrefix := False;
  { name, *, prefix|name, *|name or |name. }
  if Stream.Peek.GetType = kIdentToken then Name := TAtomicString.Create(Stream.Consume.Value.ToString)
  else if Stream.Peek.IsDelimiter('*') then
  begin
    Stream.Consume;
    { This is the prefix only if a | follows. }
    Prefix := StarAtom;
  end
  else if not Stream.Peek.IsDelimiter('|') then Exit(False);
  if not Stream.Peek.IsDelimiter('|') then
  begin
    Prefix := NullAtom;
    Exit(True);
  end;
  { In [a|=b] the | belongs to what follows, so it may have to be given back. }
  SavePoint.Enter(Stream);
  Stream.Consume;
  if Prefix.IsEmpty then Prefix := Name;
  Name := NullAtom;
  if Stream.Peek.GetType = kIdentToken then Name := TAtomicString.Create(Stream.Consume.Value.ToString)
  else if Stream.Peek.IsDelimiter('*') then Stream.Consume
  else
  begin
    Prefix := NullAtom;
    Exit(False);
  end;
  SavePoint.Release;
  HasPrefix := True;
  Result := True;
end;

{ In an old page without a doctype, names of ids and classes are the same in capitals and small letters. }
function TSelectorParser.ConsumeId(var Stream: TCSSParserTokenStream): Boolean;
var Selector: TCSSSelector;
begin
  if Stream.Peek.GetHashTokenType <> kHashTokenId then Exit(False);
  Selector.Match := kId;
  Selector.SetValue(TAtomicString.Create(Stream.Consume.Value.ToString), IsQuirksModeBehavior(Mode));
  FOutput.PushBack(Selector);
  Result := True;
end;

function TSelectorParser.ConsumeClass(var Stream: TCSSParserTokenStream): Boolean;
var Selector: TCSSSelector;
begin
  Stream.Consume;
  if Stream.Peek.GetType <> kIdentToken then Exit(False);
  Selector.Match := kClass;
  Selector.SetValue(TAtomicString.Create(Stream.Consume.Value.ToString), IsQuirksModeBehavior(Mode));
  FOutput.PushBack(Selector);
  Result := True;
end;

{ [name], [name=value] or [name=value i]. }
function TSelectorParser.ConsumeAttribute(var Stream: TCSSParserTokenStream): Boolean;
var
  Guard: TCSSParserTokenStream.TBlockGuard;
  Prefix, Name, URI, Value: TAtomicString;
  QName: TQualifiedName;
  MatchType: TMatchType;
  CaseSensitivity: TAttributeMatchType;
  HasPrefix: Boolean;
begin
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if not ConsumeName(Stream, Name, Prefix, HasPrefix) or Name.IsEmpty then Exit(False);
  Stream.ConsumeWhitespace;
  if FOptions.Context.IsHTMLDocument then Name := Name.ToAsciiLower;
  if not HasPrefix then QName := TQualifiedName.Create(Name)
  else if DetermineNamespace(Prefix, HasPrefix, URI) then QName := TQualifiedName.Create(Prefix, Name, URI)
  else Exit(False);
  if Stream.AtEnd then
  begin
    FOutput.PushBack(TCSSSelector.CreateAttribute(QName, TAttributeMatchType.kCaseSensitive));
    Exit(True);
  end;
  MatchType := ConsumeAttributeMatch(Stream);
  if not (Stream.Peek.GetType in [kIdentToken, kStringToken]) then Exit(False);
  Value := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value.ToString);
  CaseSensitivity := ConsumeAttributeFlags(Stream);
  if not Stream.AtEnd then Exit(False);
  FOutput.PushBack(TCSSSelector.CreateAttribute(MatchType, QName, CaseSensitivity, Value));
  Result := True;
end;

{ How the value is compared. }
function TSelectorParser.ConsumeAttributeMatch(var Stream: TCSSParserTokenStream): TMatchType;
begin
  Result := kAttributeExact;
  case Stream.Peek.GetType of
    kIncludeMatchToken: Result := kAttributeList;
    kDashMatchToken: Result := kAttributeHyphen;
    kPrefixMatchToken: Result := kAttributeBegin;
    kSuffixMatchToken: Result := kAttributeEnd;
    kSubstringMatchToken: Result := kAttributeContain;
  else
    if not Stream.Peek.IsDelimiter('=') then
    begin
      FFailedParsing := True;
      Exit;
    end;
  end;
  Stream.ConsumeIncludingWhitespace;
end;

{ i for "capitals and small letters are the same". }
function TSelectorParser.ConsumeAttributeFlags(var Stream: TCSSParserTokenStream): TAttributeMatchType;
begin
  Result := TAttributeMatchType.kCaseSensitive;
  if Stream.Peek.GetType <> kIdentToken then Exit;
  if EqualIgnoringAsciiCase(Stream.ConsumeIncludingWhitespace.Value, 'i') then
    Result := TAttributeMatchType.kCaseInsensitive
  else FFailedParsing := True;
end;

{ :name or ::name, with or without parentheses. }
function TSelectorParser.ConsumePseudo(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
var
  Token: TCSSParserToken;
  Selector: TCSSSelector;
  Guard: TCSSParserTokenStream.TBlockGuard;
  OldDisallow, OldResist, OldIgnore, OldCompound, OldHas: Boolean;
begin
  Stream.Consume;
  if Stream.Peek.GetType = kColonToken then
  begin
    Stream.Consume;
    Selector.Match := kPseudoElement;
  end
  else Selector.Match := kPseudoClass;
  Token := Stream.Peek^;
  if not (Token.GetType in [kIdentToken, kFunctionToken]) then Exit(False);
  Selector.UpdatePseudoType(TAtomicString.Create(Token.Value.ToString), Token.GetType = kFunctionToken, Mode);
  if (Selector.Match = kPseudoElement) and FDisallowPseudoElements then Exit(False);
  { :has() within :has() would take too long, and is not allowed. }
  if FIsInsideHasArgument and (Selector.PseudoType = kPseudoHas) then Exit(False);
  if Token.GetType = kIdentToken then
  begin
    Stream.Consume;
    case Selector.PseudoType of
      kPseudoUnknown: Exit(False);
      kPseudoHost: FFoundHostInCompound := True;
      kPseudoScope: Include(Flags, kContainsScopeOrParent);
    end;
    FOutput.PushBack(Selector);
    Exit(True);
  end;
  if Selector.PseudoType in [kPseudoHost, kPseudoHostContext] then FFoundHostInCompound := True;
  { The rules for what is in the parentheses end with them. }
  OldDisallow := FDisallowPseudoElements;
  OldResist := FResistDefaultNamespace;
  OldIgnore := FIgnoreDefaultNamespace;
  OldCompound := FInsideCompoundPseudo;
  OldHas := FIsInsideHasArgument;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := ConsumePseudoArguments(Stream, Selector, Flags) and Stream.AtEnd;
  Guard.Leave;
  FDisallowPseudoElements := OldDisallow;
  FResistDefaultNamespace := OldResist;
  FIgnoreDefaultNamespace := OldIgnore;
  FInsideCompoundPseudo := OldCompound;
  FIsInsideHasArgument := OldHas;
  if Result then FOutput.PushBack(Selector);
end;

{ a name that is not a word all properties know. The space after it is gone too }
function ConsumeCustomIdent(var Stream: TCSSParserTokenStream; out Ident: TAtomicString): Boolean;
begin
  Result := (Stream.Peek.GetType = kIdentToken) and not IsCSSWideKeyword(Stream.Peek.Id) and
    (Stream.Peek.Id <> TCSSValueID.kDefault);
  if Result then Ident := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value.ToString);
end;

{  }
function TSelectorParser.ConsumePseudoArguments(var Stream: TCSSParserTokenStream; var Selector: TCSSSelector;
  var Flags: TResultFlags): Boolean;
var
  List: TCSSSelectorList;
  Idents: TAtomicStrings;
  Ident: TAtomicString;
  Mine: TResultFlags;
  A, B: LongInt;
  Start: SizeInt;

  function ConsumeIdent: Boolean;
  { The arguments of a function are read until its end. Each kind sets first what is allowed within it. }
  begin
    Result := Stream.Peek.GetType = kIdentToken;
    if Result then Ident := TAtomicString.Create(Stream.ConsumeIncludingWhitespace.Value.ToString);
  end;

begin
  Result := False;
  case Selector.PseudoType of
    kPseudoIs, kPseudoWhere, kPseudoNot:
      begin
        FDisallowPseudoElements := True;
        FResistDefaultNamespace := True;
        if Selector.PseudoType = kPseudoNot then List := ConsumeNestedSelectorList(Stream, Flags)
        else List := ConsumeForgivingNestedSelectorList(Stream, Flags);
        if List = nil then Exit;
        Selector.SetSelectorList(List);
        Result := True;
      end;
    kPseudoHost, kPseudoHostContext, kPseudoAny, kPseudoCue:
      begin
        FDisallowPseudoElements := True;
        FInsideCompoundPseudo := True;
        FIgnoreDefaultNamespace := FIgnoreDefaultNamespace or (Selector.PseudoType = kPseudoCue);
        List := ConsumeCompoundSelectorList(Stream, Flags);
        if (List = nil) or not Stream.AtEnd then Exit;
        if Selector.IsHostPseudoClass and not List.IsSingleComplexSelector then Exit;
        Selector.SetSelectorList(List);
        Result := True;
      end;
    kPseudoHas:
      begin
        FDisallowPseudoElements := True;
        FResistDefaultNamespace := True;
        FIsInsideHasArgument := True;
        Mine := [];
        List := ConsumeRelativeSelectorList(Stream, Mine);
        if (List = nil) or not Stream.AtEnd then Exit;
        Selector.SetSelectorList(List);
        { What the check of :has() can remember for later depends on these two. }
        if kContainsPseudo in Mine then Selector.SetContainsPseudoInsideHasPseudoClass;
        if kContainsComplexSelector in Mine then
          Selector.SetContainsComplexLogicalCombinationsInsideHasPseudoClass;
        Flags := Flags + Mine;
        Result := True;
      end;
    kPseudoPicker, kPseudoDir, kPseudoState, kPseudoHighlight:
      begin
        Result := ConsumeIdent;
        if Result then Selector.SetArgument(Ident);
      end;
    kPseudoPart:
      begin
        repeat
          if not ConsumeIdent then Exit;
          Idents.PushBack(Ident);
        until Stream.AtEnd;
        Selector.SetIdentList(Idents);
        Result := True;
      end;
    kPseudoActiveViewTransitionType:
      begin
        repeat
          if not ConsumeIdent then Exit;
          Idents.PushBack(Ident);
          if Stream.AtEnd then Break;
          if Stream.Peek.GetType <> kCommaToken then Exit;
          Stream.ConsumeIncludingWhitespace;
        until False;
        Selector.SetIdentList(Idents);
        Result := True;
      end;
    kPseudoViewTransitionGroup, kPseudoViewTransitionGroupChildren, kPseudoViewTransitionImagePair,
    kPseudoViewTransitionOld, kPseudoViewTransitionNew:
      begin
        { a name or *, and then classes; only classes is * too }
        if Stream.Peek.IsDelimiter('.') then Idents.PushBack(NullAtom)
        else if Stream.Peek.IsDelimiter('*') then
        begin
          Idents.PushBack(NullAtom);
          Stream.Consume;
        end
        else
        begin
          if not ConsumeCustomIdent(Stream, Ident) then Exit;
          Idents.PushBack(Ident);
        end;
        while not Stream.AtEnd and (Stream.Peek.GetType <> kWhitespaceToken) do
        begin
          if not Stream.Peek.IsDelimiter('.') then Exit;
          Stream.Consume;
          if not ConsumeCustomIdent(Stream, Ident) then Exit;
          Idents.PushBack(Ident);
        end;
        Stream.ConsumeWhitespace;
        Selector.SetIdentList(Idents);
        Result := True;
      end;
    kPseudoSlotted:
      begin
        FDisallowPseudoElements := True;
        FInsideCompoundPseudo := True;
        Start := FOutput.Size;
        if not ConsumeCompoundSelector(Stream, Flags) then Exit;
        Stream.ConsumeWhitespace;
        MarkEntireComplexSelector;
        Selector.SetSelectorList(TakeListFrom(Start));
        Result := True;
      end;
    kPseudoLang:
      begin
        if not ConsumeIdent then Exit;
        Idents.PushBack(Ident);
        Selector.SetArgumentList(Idents);
        Result := True;
      end;
    kPseudoNthChild, kPseudoNthLastChild, kPseudoNthOfType, kPseudoNthLastOfType:
      begin
        if not ConsumeANPlusB(Stream, A, B) then Exit;
        Stream.ConsumeWhitespace;
        List := nil;
        if not Stream.AtEnd then
        begin
          if not (Selector.PseudoType in [kPseudoNthChild, kPseudoNthLastChild]) then Exit;
          { :nth-child(2 of .a) counts only the children that have the class a. }
          if (Stream.Peek.GetType <> kIdentToken) or (Stream.Consume.Value <> 'of') then Exit;
          Stream.ConsumeWhitespace;
          Mine := [];
          Start := FOutput.Size;
          if not ConsumeComplexSelectorList(Stream, TCSSNestingType.kNone, Mine) then Exit;
          List := TakeListFrom(Start);
          Stream.ConsumeWhitespace;
        end;
        Selector.SetNth(A, B, List);
        Result := True;
      end;
    kPseudoScrollButton:
      begin
        if Stream.Peek.IsDelimiter('*') then
        begin
          Selector.SetArgument(StarAtom);
          Stream.ConsumeIncludingWhitespace;
          Exit(True);
        end;
        case Stream.Peek.Id of
          TCSSValueID.kUp, TCSSValueID.kDown, TCSSValueID.kLeft, TCSSValueID.kRight, TCSSValueID.kBlockStart,
          TCSSValueID.kBlockEnd, TCSSValueID.kInlineStart, TCSSValueID.kInlineEnd:
            Result := ConsumeIdent;
        end;
        if Result then Selector.SetArgument(Ident);
      end;
  end;
end;

{ & stands for the selector of the rule around this one. }
function TSelectorParser.ConsumeNestingParent(var Stream: TCSSParserTokenStream; var Flags: TResultFlags): Boolean;
begin
  Stream.Consume;
  FOutput.PushBack(TCSSSelector.CreateParent(FOptions.ParentRule, False));
  { nobody knows what the rule around this will have: all may be }
  Flags := [kContainsScopeOrParent, kContainsPseudo, kContainsComplexSelector];
  Result := True;
end;

{ What @namespace says without a prefix. * is any. }
function TSelectorParser.DefaultNamespace: TAtomicString;
begin
  if (FOptions.Namespaces = nil) or FIgnoreDefaultNamespace then Result := StarAtom
  else Result := FOptions.Namespaces.Default;
end;

{ The address that a prefix stands for. }
function TSelectorParser.DetermineNamespace(const Prefix: TAtomicString; HasPrefix: Boolean;
  out URI: TAtomicString): Boolean;
begin
  Result := True;
  if not HasPrefix then URI := DefaultNamespace
  else if Prefix.IsEmpty then URI := NullAtom
  else if Prefix = StarAtom then URI := StarAtom
  else Result := (FOptions.Namespaces <> nil) and FOptions.Namespaces.Find(Prefix, URI);
end;

{ What is matched must sometimes be said even if nobody wrote it: a default
  namespace is that of .a too, and what is in a shadow tree needs a compound
  before it. }
procedure TSelectorParser.PrependTypeSelectorIfNeeded(const Prefix: TAtomicString; HasPrefix, HasName: Boolean;
  const Name: TAtomicString; Start: SizeInt);
var
  URI, NewPrefix: TAtomicString;
  Tag: TQualifiedName;
  First: TCSSSelector;
  IsHost, HasNewPrefix, IsImplicit: Boolean;
begin
  First := FOutput[Start];
  if not HasName and (DefaultNamespace = StarAtom) and not NeedsImplicitCombinatorForMatching(First) then Exit;
  if not DetermineNamespace(Prefix, HasPrefix, URI) then
  begin
    FFailedParsing := True;
    Exit;
  end;
  HasNewPrefix := HasPrefix and (URI <> DefaultNamespace);
  if HasNewPrefix then NewPrefix := Prefix else NewPrefix := NullAtom;
  Tag := TQualifiedName.Create(NewPrefix, Name, URI);
  { *:host does not match, but :host does }
  IsHost := First.IsHostPseudoClass;
  if IsHost and not HasName and not HasPrefix then Exit;
  if (Tag = AnyQName) and not IsHost and not NeedsImplicitCombinatorForMatching(First) then Exit;
  IsImplicit := not HasNewPrefix and Name.IsEmpty and not IsHost;
  FOutput.Insert(Start, TCSSSelector.CreateTag(Tag, IsImplicit, HasNewPrefix and Prefix.IsEmpty));
end;

{ video::-webkit-controls is two compounds: what is in the shadow tree comes
  first, tied to the other by a combinator that is not written }
procedure TSelectorParser.SplitCompoundAtImplicitCombinator(Start, Count: SizeInt);
var
  I, J: SizeInt;
  Relation: TRelationType;
  Parts: TCSSSelectors;
begin
  for I := 1 to Count - 1 do
  begin
    Relation := GetImplicitCombinatorForMatching(FOutput.Peek(Start + I).PseudoType);
    if Relation = kSubSelector then Continue;
    { what is from I on comes to the front }
    Parts := nil;
    SetLength(Parts, Count);
    for J := 0 to Count - 1 do Parts[J] := FOutput[Start + (I + J) mod Count];
    for J := 0 to Count - 1 do FOutput[Start + J] := Parts[J];
    SplitCompoundAtImplicitCombinator(Start, Count - I);
    FOutput.At(Start + Count - I - 1).Relation := Relation;
    Exit;
  end;
end;

{ for all }

{ All that is there must be selectors. }
function ParseSelector(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions): TCSSSelectors;
var
  Parser: TSelectorParser;
  Flags: TResultFlags;
begin
  Parser.Init(Options);
  Stream.ConsumeWhitespace;
  Flags := [];
  if Parser.ConsumeComplexSelectorList(Stream, Options.NestingType, Flags) and Stream.AtEnd then
    Result := Parser.TakeFrom(0)
  else Result := nil;
end;

{ The selectors at the beginning of a rule. The brace is still there afterwards. }
function ConsumeSelector(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions;
  Observer: TObserveSelector): TCSSSelectors;
var Parser: TSelectorParser;
begin
  Parser.Init(Options);
  Stream.ConsumeWhitespace;
  if Parser.ConsumeObservedSelectorList(Stream, Observer) then Result := Parser.TakeFrom(0) else Result := nil;
end;

{ The selectors of @scope, which are about elements only. }
function ParseScopeBoundary(var Stream: TCSSParserTokenStream; const Options: TSelectorParserOptions): TCSSSelectors;
var
  Parser: TSelectorParser;
  Flags: TResultFlags;
begin
  Parser.Init(Options);
  Parser.FDisallowPseudoElements := True;
  Stream.ConsumeWhitespace;
  Flags := [];
  if Parser.ConsumeComplexSelectorList(Stream, Options.NestingType, Flags) and Stream.AtEnd then
    Result := Parser.TakeFrom(0)
  else Result := nil;
end;

{ ::-webkit- with a name that we do not know is a selector, but not one that @supports is true for }
function IsUnknownWebKitPseudoElement(const Selector: TCSSSelector): Boolean;
const
  kPrefix = '-webkit-';
  { those that there are, after -webkit- }
  kWebKitPseudoElements: array[0..52] of UnicodeString = (
    'calendar-picker-indicator', 'clear-button', 'color-swatch', 'color-swatch-wrapper', 'date-and-time-value',
    'datetime-edit', 'datetime-edit-ampm-field', 'datetime-edit-day-field', 'datetime-edit-fields-wrapper',
    'datetime-edit-hour-field', 'datetime-edit-millisecond-field', 'datetime-edit-minute-field',
    'datetime-edit-month-field', 'datetime-edit-second-field', 'datetime-edit-text', 'datetime-edit-week-field',
    'datetime-edit-year-field', 'file-upload-button', 'inner-spin-button', 'input-placeholder', 'media-controls',
    'media-controls-current-time-display', 'media-controls-enclosure', 'media-controls-fullscreen-button',
    'media-controls-mute-button', 'media-controls-overlay-enclosure', 'media-controls-overlay-play-button',
    'media-controls-panel', 'media-controls-play-button', 'media-controls-timeline',
    'media-controls-timeline-container', 'media-controls-time-remaining-display',
    'media-controls-toggle-closed-captions-button', 'media-controls-volume-slider', 'media-slider-container',
    'media-slider-thumb', 'media-text-track-container', 'media-text-track-display', 'media-text-track-region',
    'media-text-track-region-container', 'meter-bar', 'meter-even-less-good-value', 'meter-inner-element',
    'meter-optimum-value', 'meter-suboptimum-value', 'progress-bar', 'progress-inner-element', 'progress-value',
    'search-cancel-button', 'slider-container', 'slider-runnable-track', 'slider-thumb',
    'textfield-decoration-container');
var
  Name, Known: UnicodeString;
begin
  if Selector.PseudoType <> kPseudoWebKitCustomElement then Exit(False);
  Name := UnicodeString(Selector.Value);
  if Copy(Name, 1, Length(kPrefix)) = kPrefix then
    for Known in kWebKitPseudoElements do
      if Copy(Name, Length(kPrefix) + 1, MaxInt) = Known then Exit(False);
  Result := True;
end;

{ For @supports selector(). Here nothing is forgiven: a selector in :is() that is not known is a no. }
function SupportsComplexSelector(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): Boolean;
var
  Parser: TSelectorParser;
  Options: TSelectorParserOptions;
  Flags: TResultFlags;
  Selector: TCSSSelector;
begin
  Options.Context := Context;
  Parser.Init(Options);
  Parser.FInSupportsParsing := True;
  Stream.ConsumeWhitespace;
  Flags := [];
  Result := Parser.ConsumeComplexSelector(Stream, TCSSNestingType.kNone, Flags) and not Parser.FFailedParsing and
    Stream.AtEnd;
  if Result then
    for Selector in Parser.TakeFrom(0) do
      if IsUnknownWebKitPseudoElement(Selector) then Exit(False);
end;

{ 2n+1. For the tokenizer this is a number with a unit and then a number, and there are many ways to write it: n-3 is a
  single name, for example. So the parts are put together here again. }
function ConsumeANPlusB(var Stream: TCSSParserTokenStream; out A, B: LongInt): Boolean;
var
  Token: TCSSParserToken;
  N: UnicodeString;
  Sign: TNumericSign;
begin
  Result := False;
  A := 0;
  B := 0;
  if Stream.AtEnd or (Stream.Peek.GetBlockType <> kNotBlock) then Exit;
  Token := Stream.Consume^;
  { 5, odd, even }
  if (Token.GetType = kNumberToken) and (Token.GetNumericValueType = kIntegerValueType) then
  begin
    B := saturated_cast<LongInt>(Token.NumericValue);
    Exit(True);
  end;
  if Token.GetType = kIdentToken then
    if EqualIgnoringAsciiCase(Token.Value, 'odd') or EqualIgnoringAsciiCase(Token.Value, 'even') then
    begin
      A := 2;
      B := Ord(EqualIgnoringAsciiCase(Token.Value, 'odd'));
      Exit(True);
    end;
  { up to the n, with -5 perhaps already after it }
  if Token.IsDelimiter('+') and (Stream.Peek.GetType = kIdentToken) then
  begin
    A := 1;
    N := Stream.Consume.Value.ToString;
  end
  else if (Token.GetType = kDimensionToken) and (Token.GetNumericValueType = kIntegerValueType) then
  begin
    A := saturated_cast<LongInt>(Token.NumericValue);
    N := Token.Value.ToString;
  end
  else if Token.GetType = kIdentToken then
  begin
    N := Token.Value.ToString;
    A := 1;
    if StartsWith(N, '-') then
    begin
      A := -1;
      Delete(N, 1, 1);
    end;
  end;
  Stream.ConsumeWhitespace;
  if not StartsWithIgnoringAsciiCase(N, 'n') then Exit;
  if (Length(N) > 1) and (N[2] <> '-') then Exit;
  { n-5 as one name. }
  if Length(N) > 2 then Exit(StringToInt(SV(Copy(N, 2, MaxInt)), B));
  if Length(N) = 1 then Sign := kNoSign else Sign := kMinusSign;
  if (Sign = kNoSign) and (Stream.Peek.GetType = kDelimiterToken) then
    case Stream.ConsumeIncludingWhitespace.Delimiter of
      '+': Sign := kPlusSign;
      '-': Sign := kMinusSign;
    else
      Exit;
    end;
  { 2n alone. }
  if (Sign = kNoSign) and (Stream.Peek.GetType <> kNumberToken) then Exit(True);
  { a number, and only one sign }
  if (Stream.Peek.GetType <> kNumberToken) or (Stream.Peek.GetNumericValueType <> kIntegerValueType) then Exit;
  if (Stream.Peek.GetNumericSign = kNoSign) = (Sign = kNoSign) then Exit;
  B := saturated_cast<LongInt>(Stream.Consume.NumericValue);
  if Sign = kMinusSign then B := -Max(B, -High(LongInt));
  Result := True;
end;

{ What getComputedStyle() and animations take as their second argument, as "::before". Argument is the name in the
  parentheses, if it has some. }
function ParsePseudoElement(const Text: UnicodeString; out Argument: TAtomicString): TPseudoId;
var
  Stream: TCSSParserTokenStream;
  Colons: LongInt;
  Name: TStringView;
  PseudoType: TPseudoType;
  Parser: TSelectorParser;
  Options: TSelectorParserOptions;
  Flags: TResultFlags;
  Idents: TAtomicStrings;
begin
  Argument := NullAtom;
  Stream.Init(Text);
  Colons := 0;
  while (Colons < 2) and (Stream.Peek.GetType = kColonToken) do
  begin
    Stream.Consume;
    Inc(Colons);
  end;
  if Stream.Peek.GetType = kIdentToken then
  begin
    Name := Stream.Consume.Value;
    if Stream.Peek.GetType <> kEOFToken then Exit(kPseudoIdInvalid);
    PseudoType := ParsePseudoType(TAtomicString.Create(ToAsciiLowerString(Name.ToString)), False);
    Result := TCSSSelector.GetPseudoId(PseudoType);
    { these are older than the two colons }
    if Result in [kPseudoIdBefore, kPseudoIdAfter, kPseudoIdFirstLetter, kPseudoIdFirstLine] then Exit;
    if (PseudoType in [kPseudoWebKitCustomElement, kPseudoBlinkInternalElement]) and (Colons = 2) then
      Exit(kPseudoIdNone);
  end;
  if Colons = 1 then Exit(kPseudoIdInvalid);
  if Colons = 0 then Exit(kPseudoIdNone);
  Options.Context := TCSSParserContext.Create(kHTMLStandardMode);
  Parser.Init(Options);
  Stream.Init(Text);
  Flags := [];
  if not Parser.ConsumePseudo(Stream, Flags) or (Parser.FOutput.Size <> 1) or not Stream.AtEnd or
     not Parser.FOutput.Back.MatchesPseudoElement then
    Exit(kPseudoIdInvalid);
  Result := TCSSSelector.GetPseudoId(Parser.FOutput.Back.PseudoType);
  case Result of
    kPseudoIdScrollButton, kPseudoIdHighlight: Argument := Parser.FOutput.Back.Argument;
    kPseudoIdViewTransitionGroup, kPseudoIdViewTransitionGroupChildren, kPseudoIdViewTransitionImagePair,
    kPseudoIdViewTransitionOld, kPseudoIdViewTransitionNew:
      begin
        Idents := Parser.FOutput.Back.IdentList;
        if (Idents.Size <> 1) or Idents[0].IsEmpty then Exit(kPseudoIdInvalid);
        Argument := Idents[0];
      end;
  end;
end;

end.
