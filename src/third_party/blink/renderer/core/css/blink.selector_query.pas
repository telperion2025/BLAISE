{ blink.selector_query - what querySelector(), matches() and closest() find. After core/css/selector_query.* and
  core/dom/container_node.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2011, 2013 Apple Inc., 2014 Samsung
  Electronics. BSD licence, see licences/blink-apple.txt. Pascal version copyright (c) 2026 Andrew Christison.
  What is different here: only a single class, name or id is searched in a faster way. }
unit blink.selector_query;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.css_selector, blink.dom;

{ nil if it is none. Those that somebody asked for lately are kept }
function SelectorListOf(const Text: UnicodeString; Document: TDocument): TCSSSelectorList;
{ all below Root, or only the first }
function FindAll(Root: TContainerNode; List: TCSSSelectorList; OnlyOne: Boolean): TNodes;
{ Scope is what :scope means }
function MatchesSelectors(Element: TElement; List: TCSSSelectorList; Scope: TContainerNode): Boolean;
{ the element itself, or the nearest one above it }
function ClosestElement(Element: TElement; List: TCSSSelectorList): TElement;

implementation

uses
  blink.heap, blink.atomic_string, blink.qualified_name, blink.css_parser_mode, blink.css_parser_context,
  blink.css_tokenizer, blink.css_selector_parser, blink.selector_checker, blink.computed_style_constants;

const
  kKept = 256;

type
  TCache = class(TGarbageCollected)
  public
    Texts: array[0..kKept - 1] of UnicodeString;
    Lists: array[0..kKept - 1] of TCSSSelectorList;
    { of a page in HTML, and in quirks mode }
    Kinds: array[0..kKept - 1] of Byte;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  Cache: TPersistent<TCache>;

{ Lists of selectors live on the heap, so the cache has to hold on to them. }
procedure TCache.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kKept - 1 do
    Visitor.Trace(Lists[I]);
end;

{ Scripts ask with the same few texts over and over. So the parsed selectors are kept in a table with one place for each
  hash; a newer text just takes the place of an older one. }
function SelectorListOf(const Text: UnicodeString; Document: TDocument): TCSSSelectorList;
var
  Kind: Byte;
  I: LongInt;
  Place: LongWord;
  Stream: TCSSParserTokenStream;
  Options: TSelectorParserOptions;
  Mode: TCSSParserMode;
begin
  if Cache.Obj = nil then
    Cache.Obj := TCache.Create;
  { The same text can mean different things: in HTML the names of elements are compared without regard to case, and in
    quirks mode those of classes and ids too. }
  Kind := Ord(not Document.IsXML) + Ord(Document.InQuirksMode) * 2;
  Place := Length(Text);
  { The hash may overflow; that is a part of it. }
  {$push}{$Q-}{$R-}
  for I := 1 to Length(Text) do
    Place := Place * 31 + Ord(Text[I]);
  {$pop}
  Place := Place mod kKept;
  if (Cache.Obj.Lists[Place] <> nil) and (Cache.Obj.Kinds[Place] = Kind) and (Cache.Obj.Texts[Place] = Text) then
    Exit(Cache.Obj.Lists[Place]);
  if Document.InQuirksMode then
    Mode := kHTMLQuirksMode
  else
    Mode := kHTMLStandardMode;
  Stream.Init(Text);
  Options.Context := TCSSParserContext.Create(Mode, not Document.IsXML);
  Result := TCSSSelectorList.Create(ParseSelector(Stream, Options));
  if not Result.IsValid then
    Exit(nil);
  Cache.Obj.Lists[Place] := Result;
  Cache.Obj.Texts[Place] := Text;
  Cache.Obj.Kinds[Place] := Kind;
end;

{ True if one of the selectors in the list, which are separated by commas, fits the element. }
function Matches(Checker: TSelectorChecker; Element: TElement; List: TCSSSelectorList; Scope: TContainerNode): Boolean;
var
  Context: TSelectorCheckingContext;
begin
  Context := Default(TSelectorCheckingContext);
  Context.Element := Element;
  Context.Scope := Scope;
  Context.Selector := List.First;
  while Context.Selector <> nil do
  begin
    if Checker.Match(Context) then
      Exit(True);
    Context.Selector := TCSSSelectorList.Next(Context.Selector);
  end;
  Result := False;
end;

{ Element.matches(). The checker remembers things about the tree, therefore it only lives as long as this call. }
function MatchesSelectors(Element: TElement; List: TCSSSelectorList; Scope: TContainerNode): Boolean;
var
  Checker: TSelectorChecker;
begin
  Checker := TSelectorChecker.Create;
  Result := Matches(Checker, Element, List, Scope);
  Checker.Free;
end;

{ Element.closest(): :scope means the element where the search begins, on every step of the way up. }
function ClosestElement(Element: TElement; List: TCSSSelectorList): TElement;
var
  Checker: TSelectorChecker;
begin
  Checker := TSelectorChecker.Create;
  Result := Element;
  while (Result <> nil) and not Matches(Checker, Result, List, Element) do
    Result := Result.ParentElement;
  Checker.Free;
end;

{ Of what the last part of a selector asks, that which the fewest elements have: an id, a class or an attribute. nil if
  it has none of them. In quirks mode the case of ids and classes does not matter, so they cannot be compared the short
  way. }
function KeyOf(Part: PCSSSelector; IsQuirky: Boolean): PCSSSelector;
begin
  Result := nil;
  repeat
    case Part.Match of
      TMatchType.kId: if not IsQuirky then Exit(Part);
      TMatchType.kClass: if not IsQuirky then Result := Part;
      else if Part.IsAttributeSelector and (Result = nil) then Result := Part;
    end;
    if Part.IsLastInComplexSelector or (Part.Relation <> TRelationType.kSubSelector) then Exit;
    Part := Part.NextSimpleSelector;
  until Part = nil;
end;

{ False if the element has not got that. Nothing is copied here, as this is asked of every element of the page. }
function MayFit(Element: TElement; Key: PCSSSelector): Boolean;
var
  I: SizeInt;
begin
  case Key.Match of
    TMatchType.kClass:
    begin
      for I := 0 to Element.ClassList^.Size - 1 do
        if Key.HasValue(Element.ClassList^.Peek(I)^) then Exit(True);
      Exit(False);
    end;
    TMatchType.kId: Result := Key.HasValue(Element.IdForStyleResolution);
    else Result := AnyAttributeMatches(Element, Key);
  end;
end;

{ querySelector() and querySelectorAll(): goes through the tree in the order of the text of the page, and so gives what
  it finds in that order. }
function FindAll(Root: TContainerNode; List: TCSSSelectorList; OnlyOne: Boolean): TNodes;
var
  Checker: TSelectorChecker;
  Element: TElement;
  Used: LongInt;
  Key: PCSSSelector;
begin
  Result := nil;
  Used := 0;
  { Most elements do not fit, and mostly one can see that at once. }
  Key := nil;
  if List.IsSingleComplexSelector then Key := KeyOf(List.First, Root.GetDocument.InQuirksMode);
  Checker := TSelectorChecker.Create;
  Element := NextElement(Root, Root);
  while Element <> nil do
  begin
    if ((Key = nil) or MayFit(Element, Key)) and Matches(Checker, Element, List, Root) then
    begin
      if Used = Length(Result) then
        SetLength(Result, Used * 2 + 4);
      Result[Used] := Element;
      Inc(Used);
      if OnlyOne then
        Break;
    end;
    Element := NextElement(Element, Root);
  end;
  SetLength(Result, Used);
  Checker.Free;
end;

end.
