{ blink.selector_query - what querySelector(), matches() and closest() find. After core/css/selector_query.* and
  core/dom/container_node.* of Blink, Chromium 150.0.7871.323. Copyright (C) 2011, 2013 Apple Inc., 2014 Samsung
  Electronics. BSD licence, see licences/blink-apple.txt. Pascal version copyright (c) 2026 telperion2025.
  What is different here: there is no table of the ids of a tree, so getElementById goes through the nodes, and so
  do the quick ways below. A lone #id, .class, tag or [attribute] is compared with each element directly, each kind
  in its own short loop. When the leftmost compound of a selector is one #id and all the ties are a space or >, one
  walk below the root does it: outside an element with the id only the ids are compared, below one every condition
  is asked, and nothing is counted, so doubled ids, the order of the document and stopping at the first come by
  themselves. Where a quick way is not certainly right, every element below the root is matched, as before. }
unit blink.selector_query;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.css_selector, blink.dom;

{ nil if it is none. Those that somebody asked for lately are kept }
function SelectorListOf(const Text: UnicodeString; Document: TDocument): TCSSSelectorList;
{ all below Root, or only the first. Slow asks for the way that matches every element, which the test compares
  the quick ways with }
function FindAll(Root: TContainerNode; List: TCSSSelectorList; OnlyOne: Boolean; Slow: Boolean = False): TNodes;
{ Scope is what :scope means }
function MatchesSelectors(Element: TElement; List: TCSSSelectorList; Scope: TContainerNode): Boolean;
{ the element itself, or the nearest one above it }
function ClosestElement(Element: TElement; List: TCSSSelectorList): TElement;
{ how often a quick way answered a query since the program began; the test reads it to know that they were tried }
function QuickWayCount: LongInt;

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
  { how often a quick way answered a query; read with QuickWayCount }
  QuickWays: LongInt;

{ Lists of selectors live on the heap, so the cache has to hold on to them. }
procedure TCache.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to kKept - 1 do
    Visitor.Trace(Lists[I]);
end;

{ how often a quick way answered a query since the program began }
function QuickWayCount: LongInt;
begin
  Result := QuickWays;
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

{ The next node below Within in the order of the document, or nil when Node was the last one below it. The loops
  share this step; it is inline, so that they call nothing for each node. }
function Step(Node, Within: TNode): TNode; inline;
begin
  Result := Node.FirstChild;
  if Result <> nil then
    Exit;
  Result := Node;
  while (Result <> nil) and (Result <> Within) and (Result.NextSibling = nil) do
    Result := Result.ParentNode;
  if (Result = nil) or (Result = Within) then
    Result := nil
  else
    Result := Result.NextSibling;
end;

{ The way that asks about every element below Root: the key first, when there is one, and then the checker with every
  condition. Root is what :scope means. }
function WalkUsual(Root: TContainerNode; List: TCSSSelectorList; Key: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Checker: TSelectorChecker;
  Node: TNode;
  Element: TElement;
  Fit: Boolean;
  Used: LongInt;
begin
  Checker := TSelectorChecker.Create;
  Result := nil;
  Used := 0;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Element := TElement(Node);
      Fit := ((Key = nil) or MayFit(Element, Key)) and Matches(Checker, Element, List, Root);
      if Fit then
      begin
        if Used = Length(Result) then
          SetLength(Result, Used * 2 + 4);
        Result[Used] := Element;
        Inc(Used);
        if OnlyOne then
          Break;
      end;
    end;
    Node := Step(Node, Root);
  end;
  SetLength(Result, Used);
  Checker.Free;
end;

{ --- the quick ways --- }

{ The comparisons here are those of the checker in blink.selector_checker, which keeps them to itself. They must stay
  the same as its, because a quick way takes the place of its call for the elements it looks at. }

{ A lone #id: the value is taken out of the selector once, and only the id of each element is compared with it. In
  quirks mode both are kept in small letters, so this one comparison is right in every mode. }
function WalkId(Root: TContainerNode; Part: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Node: TNode;
  Wanted, Id: TAtomicString;
  Used: LongInt;
begin
  Result := nil;
  Used := 0;
  Wanted := Part.Value;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Id := TElement(Node).IdForStyleResolution;
      if not Id.IsEmpty and (Id = Wanted) then
      begin
        if Used = Length(Result) then
          SetLength(Result, Used * 2 + 4);
        Result[Used] := Node;
        Inc(Used);
        if OnlyOne then
          Break;
      end;
    end;
    Node := Step(Node, Root);
  end;
  SetLength(Result, Used);
  Inc(QuickWays);
end;

{ A lone .class: the value once, and then the classes of each element. }
function WalkClass(Root: TContainerNode; Part: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Node: TNode;
  Classes: PClassNames;
  Wanted: TAtomicString;
  I: SizeInt;
  Fit: Boolean;
  Used: LongInt;
begin
  Result := nil;
  Used := 0;
  Wanted := Part.Value;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Classes := TElement(Node).ClassList;
      Fit := False;
      for I := 0 to Classes^.Size - 1 do
        if Classes^.Peek(I)^ = Wanted then
        begin
          Fit := True;
          Break;
        end;
      if Fit then
      begin
        if Used = Length(Result) then
          SetLength(Result, Used * 2 + 4);
        Result[Used] := Node;
        Inc(Used);
        if OnlyOne then
          Break;
      end;
    end;
    Node := Step(Node, Root);
  end;
  SetLength(Result, Used);
  Inc(QuickWays);
end;

{ A lone tag: the names are taken out of the selector once. What is not an HTML element is also compared in capitals,
  so that the SVG names with capitals in them, which a selector writes in small letters, fit. }
function WalkTag(Root: TContainerNode; Part: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Node: TNode;
  Name: TQualifiedName;
  WantedLocal, WantedUpper, WantedNS: TAtomicString;
  StarNS: Boolean;
  Element: TElement;
  Fit: Boolean;
  Used: LongInt;
begin
  Result := nil;
  Used := 0;
  Name := Part.TagQName;
  WantedLocal := Name.Impl^.LocalName;
  WantedUpper := Name.LocalNameUpper;
  WantedNS := Name.Impl^.NamespaceURI;
  StarNS := WantedNS = StarAtom;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Element := TElement(Node);
      Fit := ((Element.TagQName.Impl^.LocalName = WantedLocal) or
        (not Element.IsHTMLElement and (Element.TagQName.LocalNameUpper = WantedUpper))) and
        (StarNS or (Element.TagQName.Impl^.NamespaceURI = WantedNS));
      if Fit then
      begin
        if Used = Length(Result) then
          SetLength(Result, Used * 2 + 4);
        Result[Used] := Node;
        Inc(Used);
        if OnlyOne then
          Break;
      end;
    end;
    Node := Step(Node, Root);
  end;
  SetLength(Result, Used);
  Inc(QuickWays);
end;

{ A lone * or [attribute]: what it is is decided once before the loop. * asks only after the namespace; an attribute
  asks the comparison of the checker, which also knows the values that ignore case. }
function WalkRest(Root: TContainerNode; Part: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Node: TNode;
  Element: TElement;
  WantedNS: TAtomicString;
  StarNS, Universal, Fit: Boolean;
  Used: LongInt;
begin
  Result := nil;
  Used := 0;
  Universal := Part.Match = TMatchType.kUniversalTag;
  WantedNS := Default(TAtomicString);
  StarNS := False;
  if Universal then
  begin
    WantedNS := Part.TagQName.Impl^.NamespaceURI;
    StarNS := WantedNS = StarAtom;
  end;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Element := TElement(Node);
      if Universal then
        Fit := StarNS or (Element.TagQName.Impl^.NamespaceURI = WantedNS)
      else
        Fit := AnyAttributeMatches(Element, Part);
      if Fit then
      begin
        if Used = Length(Result) then
          SetLength(Result, Used * 2 + 4);
        Result[Used] := Node;
        Inc(Used);
        if OnlyOne then
          Break;
      end;
    end;
    Node := Step(Node, Root);
  end;
  SetLength(Result, Used);
  Inc(QuickWays);
end;

{ True if Root itself or one of the elements above it has the id that Part asks for. A shadow root has no parent, so
  the host of a shadow tree is not among them, and the checker never asks the host for an id either: when its walk
  reaches the host, the host counts as the host of the tree, and an id does not fit that. }
function IdAtOrAbove(Root: TContainerNode; Part: PCSSSelector): Boolean;
var
  Node: TNode;
  Wanted, Id: TAtomicString;
begin
  Wanted := Part.Value;
  Node := Root;
  while Node <> nil do
  begin
    if Node.IsElementNode then
    begin
      Id := TElement(Node).IdForStyleResolution;
      if not Id.IsEmpty and (Id = Wanted) then
        Exit(True);
    end;
    Node := Node.ParentNode;
  end;
  Result := False;
end;

{ One walk below Root for a selector whose leftmost compound is one #id and whose ties are all a space or >, when
  neither Root nor an element above it has that id. Outside an element with the id only the id of each element is
  compared. When one has it, the walk goes through what is below it and asks there as usual, the key and then the
  checker with every condition, and after its last descendant it goes on comparing ids. An element inside with the
  same id needs nothing special: it and what is below it are asked as they come, and the checker finds the id above
  them. The element with the id is itself never asked, because the walk begins below the outermost one, and nothing
  above it has the id. So doubled ids, the order of the document, no doubles and stopping at the first all come by
  themselves, and nothing is counted. }
function WalkById(Root: TContainerNode; List: TCSSSelectorList; Key, Part: PCSSSelector; OnlyOne: Boolean): TNodes;
var
  Checker: TSelectorChecker;
  Node, Next: TNode;
  E, Element: TElement;
  Wanted, Id: TAtomicString;
  Fit: Boolean;
  Used: LongInt;
begin
  Result := nil;
  Used := 0;
  Checker := nil;
  E := nil;
  Wanted := Part.Value;
  Node := Root.FirstChild;
  while Node <> nil do
  begin
    if E = nil then
    begin
      { outside an element with the id: only the id is compared }
      if Node.IsElementNode then
      begin
        Id := TElement(Node).IdForStyleResolution;
        if not Id.IsEmpty and (Id = Wanted) and (Node.FirstChild <> nil) then
          E := TElement(Node);
      end;
      Node := Step(Node, Root);
    end
    else
    begin
      { below E: the key, and then every condition }
      if Node.IsElementNode then
      begin
        Element := TElement(Node);
        if Checker = nil then
          Checker := TSelectorChecker.Create;
        Fit := ((Key = nil) or MayFit(Element, Key)) and Matches(Checker, Element, List, Root);
        if Fit then
        begin
          if Used = Length(Result) then
            SetLength(Result, Used * 2 + 4);
          Result[Used] := Element;
          Inc(Used);
          if OnlyOne then
            Break;
        end;
      end;
      Next := Step(Node, E);
      if Next = nil then
      begin
        { the last descendant of E is done; on outside, after it }
        E := nil;
        Node := Step(Node, Root);
      end
      else
        Node := Next;
    end;
  end;
  SetLength(Result, Used);
  if Checker <> nil then
    Checker.Free;
  Inc(QuickWays);
end;

{ What the quick ways see in one complex selector, read from the right to the left. }
type
  TSelectorShape = record
    { the leftmost part }
    Last: PCSSSelector;
    { how many parts there are, and where the compound of the leftmost part begins }
    Parts, Leftmost: LongInt;
    { how many ties there are between the compounds }
    Ties: LongInt;
    { all the ties are a space or > }
    OnlyUp: Boolean;
    { a tie that no quick way knows, or a part that the rule set has already asked for }
    Bad: Boolean;
  end;

{ False if the list has more than one complex selector. Leftmost = Parts - 1 says that the leftmost compound is one
  part. OnlyUp says that the walk of the checker only goes up from the element that is asked about. }
function ShapeOf(List: TCSSSelectorList; out Shape: TSelectorShape): Boolean;
var
  Part, Prev: PCSSSelector;
  Rel: TRelationType;
begin
  Shape := Default(TSelectorShape);
  Shape.OnlyUp := True;
  if not List.IsSingleComplexSelector then
    Exit(False);
  Part := List.First;
  Prev := nil;
  while Part <> nil do
  begin
    if Part.IsCoveredByBucketing then
      Shape.Bad := True;
    if Prev <> nil then
    begin
      Rel := Prev.Relation;
      if Rel <> TRelationType.kSubSelector then
      begin
        { a new compound begins at this part; Rel is how the walk of the checker moves on to it }
        Shape.Leftmost := Shape.Parts;
        Inc(Shape.Ties);
        if not (Rel in [TRelationType.kDescendant, TRelationType.kChild]) then
          Shape.OnlyUp := False;
        if not (Rel in [TRelationType.kDescendant, TRelationType.kChild, TRelationType.kDirectAdjacent,
          TRelationType.kIndirectAdjacent]) then
          Shape.Bad := True;
      end;
    end;
    Prev := Part;
    Shape.Last := Part;
    Inc(Shape.Parts);
    Part := Part.NextSimpleSelector;
  end;
  Result := True;
end;

{ querySelector() and querySelectorAll(): goes through the tree in the order of the text of the page, and so gives what
  it finds in that order. Most questions need not ask the checker about every element. A lone #id, .class, tag or
  [attribute] is compared with each element directly, in the short loop of its kind. When the leftmost compound is one
  #id and all the ties are a space or >, one walk below Root does it, as WalkById describes. Where a quick way is not
  certainly right, every element below Root is asked, as before. Slow asks for that way in every case, for the test. }
function FindAll(Root: TContainerNode; List: TCSSSelectorList; OnlyOne: Boolean; Slow: Boolean): TNodes;
var
  Shape: TSelectorShape;
  Key, Part: PCSSSelector;
begin
  Result := nil;
  if (List = nil) or not List.IsValid then
    Exit;
  if not Slow and ShapeOf(List, Shape) and not Shape.Bad then
  begin
    Part := Shape.Last;
    { a lone part: the short loop of its kind, and no checker is needed }
    if (Shape.Ties = 0) and (Shape.Parts = 1) then
      case Part.Match of
        TMatchType.kId: Exit(WalkId(Root, Part, OnlyOne));
        TMatchType.kClass: Exit(WalkClass(Root, Part, OnlyOne));
        TMatchType.kTag: Exit(WalkTag(Root, Part, OnlyOne));
        TMatchType.kUniversalTag, TMatchType.kAttributeExact, TMatchType.kAttributeSet,
          TMatchType.kAttributeHyphen, TMatchType.kAttributeList, TMatchType.kAttributeContain,
          TMatchType.kAttributeBegin, TMatchType.kAttributeEnd:
          Exit(WalkRest(Root, Part, OnlyOne));
      end;
    { the leftmost compound is one #id, and all the ties are a space or > }
    if (Shape.Ties > 0) and (Shape.Leftmost = Shape.Parts - 1) and
      (Part.Match = TMatchType.kId) and Shape.OnlyUp then
    begin
      Key := KeyOf(List.First, Root.GetDocument.InQuirksMode);
      if IdAtOrAbove(Root, Part) then
        { Root or an element above it has the id, so anything below Root can match }
        Exit(WalkUsual(Root, List, Key, OnlyOne))
      else
        Exit(WalkById(Root, List, Key, Part, OnlyOne));
    end;
  end;
  { the way that asks every element below Root }
  Key := nil;
  if not Slow and List.IsSingleComplexSelector then
    Key := KeyOf(List.First, Root.GetDocument.InQuirksMode);
  Result := WalkUsual(Root, List, Key, OnlyOne);
end;

end.
