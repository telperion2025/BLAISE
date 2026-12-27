{ blink.selector_query - what querySelector(), matches() and closest() find. After core/css/selector_query.* and
  core/dom/container_node.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2011, 2013 Apple Inc., 2014 Samsung
  Electronics. BSD licence, see licences/blink-apple.txt. Pascal version copyright (c) 2026 telperion2025.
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

procedure TCache.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kKept - 1 do
    Visitor.Trace(Lists[I]);
end;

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
  Kind := Ord(not Document.IsXML) + Ord(Document.InQuirksMode) * 2;
  Place := Length(Text);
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

function MatchesSelectors(Element: TElement; List: TCSSSelectorList; Scope: TContainerNode): Boolean;
var
  Checker: TSelectorChecker;
begin
  Checker := TSelectorChecker.Create;
  Result := Matches(Checker, Element, List, Scope);
  Checker.Free;
end;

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

function FindAll(Root: TContainerNode; List: TCSSSelectorList; OnlyOne: Boolean): TNodes;
var
  Checker: TSelectorChecker;
  Element: TElement;
  Used: LongInt;
  Id: TAtomicString;
  First: PCSSSelector;
begin
  Result := nil;
  Used := 0;
  Id := NullAtom;
  First := List.First;
  if List.IsSingleComplexSelector and (First.NextSimpleSelector = nil) and (First.Match = TMatchType.kId) and not
    Root.GetDocument.InQuirksMode then
    Id := First.Value;
  Checker := TSelectorChecker.Create;
  Element := NextElement(Root, Root);
  while Element <> nil do
  begin
    if (Id.IsEmpty or (Element.GetIdAttribute = Id)) and Matches(Checker, Element, List, Root) then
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
