{ blink.counters_attachment_context - the counters of CSS, as they stand while the boxes of a page are made one after
  the other; and the numbers of list items. After core/css/counters_attachment_context.*, core/style/
  counter_directives.* and core/html/list_item_ordinal.* of Blink, Chromium 150.0.7871.323. Copyright 2022, 2024 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - A list item gets its number when it is made, from the one before it, and not when somebody asks for it.
  - There are no pages to count. }
unit blink.counters_attachment_context;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}

interface

uses blink.heap, blink.hash_map, blink.atomic_string, blink.dom, blink.computed_style, blink.layout_object;

type
  { what a style says of one counter }
  TCounterDirectives = record
    HasReset, HasIncrement, HasSet: Boolean;
    ResetValue, IncrementValue, SetValue: LongInt;
    { reversed(), with no number to begin with }
    function CombinedValue: LongInt;
    class function Of_(Style: TComputedStyle; const Counter: TAtomicString): TCounterDirectives; static;
  end;

  TCountersAttachmentContext = class
  private type
    { Owner is nil where contain: style begins }
    TEntry = record
      Owner: TLayoutObject;
      Value: LongInt;
    end;
    TStack = array of TEntry;
  private
    FNames: TArray<TAtomicString>;
    FStacks: TArray<TStack>;
    FListItem: TAtomicString;
    { by the list: the number of its last item }
    FLastOrdinals: THashMap<TNode, LongInt>;
    function IndexOf(const Name: TAtomicString): SizeInt;
    procedure CreateCounter(Box: TLayoutObject; const Name: TAtomicString; Value: LongInt);
    procedure RemoveStaleCounters(Box: TLayoutObject; const Name: TAtomicString);
    procedure RemoveCounterIfAncestorExists(Box: TLayoutObject; const Name: TAtomicString);
    procedure UpdateCounterValue(Box: TLayoutObject; const Name: TAtomicString; IsSet: Boolean; Value: LongInt);
    procedure MaybeCreateListItemCounter(Box: TLayoutObject);
  public
    constructor Create;
    { a box has been put into the tree, and its children come; and they are all there }
    procedure EnterObject(Box: TLayoutObject);
    procedure LeaveObject(Box: TLayoutObject);
    { from the innermost outwards. At least one }
    function GetCounterValues(Box: TLayoutObject; const Name: TAtomicString; OnlyLast: Boolean): TArray<LongInt>;
    { of a list item that is in the tree, but whose children are not }
    function NextOrdinal(Item: TLayoutObject): LongInt;
    { the same, but only to know it: the next one asked for is still this one }
    function OrdinalOf(Item: TLayoutObject): LongInt;
    { does a style change counters, but for that of lists? }
    class function ChangesCounters(Style: TComputedStyle): Boolean; static;
  end;

{ the list of an item: the nearest, or if there is none the element around it }
function EnclosingList(Item: TLayoutObject): TElement;
{ around a pseudo-element is its element }
function ParentOf(Box: TLayoutObject): TElement;

implementation

uses
  blink.vector, blink.qualified_name, blink.computed_style_constants, blink.css_value, blink.css_values,
  blink.css_primitive_value, blink.layout_style, blink.html_parser_idioms;

const
  { These cannot change a counter. }
  kForbidden = [kPseudoIdFirstLine, kPseudoIdFirstLetter, kPseudoIdBackdrop, kPseudoIdSelection,
    kPseudoIdFirstLineInherited];

{ Kept within what a LongInt can hold. }
function Clamped(Value: Int64): LongInt;
begin
  if Value > High(LongInt) then Result := High(LongInt)
  else if Value < Low(LongInt) then Result := Low(LongInt)
  else Result := Value;
end;

{ TCounterDirectives }

{ What a counter is after reset, increment and set, in this order. A set makes the other two meaningless. }
function TCounterDirectives.CombinedValue: LongInt;
var Sum: Int64;
begin
  if HasSet then Exit(SetValue);
  Sum := 0;
  if HasReset then Inc(Sum, ResetValue);
  if HasIncrement then Inc(Sum, IncrementValue);
  Result := Clamped(Sum);
end;

type
  TFoundCounter = procedure(const Name: TAtomicString; Number: LongInt) is nested;

{ Calls Found for each counter in the value of counter-reset, counter-increment or counter-set. }
procedure ForEachCounter(Value: TCSSValue; Default_: LongInt; Found: TFoundCounter);
var
  I: SizeInt;
  Item: TCSSCounterValue;
begin
  if not (Value is TCSSValueList) then Exit;
  for I := 0 to TCSSValueList(Value).Count - 1 do
  begin
    if not (TCSSValueList(Value)[I] is TCSSCounterValue) then Continue;
    Item := TCSSCounterValue(TCSSValueList(Value)[I]);
    if Item.Value <> nil then Found(Item.Identifier.Value, Item.Value.ComputeInteger(nil))
    else Found(Item.Identifier.Value, Default_);
  end;
end;

{ What a style does to one counter. If a counter is named twice, the last reset counts, but increments add up. }
class function TCounterDirectives.Of_(Style: TComputedStyle; const Counter: TAtomicString): TCounterDirectives;
var Found: TCounterDirectives;

  procedure Reset(const Name: TAtomicString; Number: LongInt);
  begin
    if Name <> Counter then Exit;
    Found.HasReset := True;
    Found.ResetValue := Number;
  end;

  procedure Increment(const Name: TAtomicString; Number: LongInt);
  begin
    if Name <> Counter then Exit;
    Found.HasIncrement := True;
    Found.IncrementValue := Clamped(Int64(Found.IncrementValue) + Number);
  end;

  procedure SetTo(const Name: TAtomicString; Number: LongInt);
  begin
    if Name <> Counter then Exit;
    Found.HasSet := True;
    Found.SetValue := Number;
  end;

begin
  Found := Default(TCounterDirectives);
  ForEachCounter(Style.CounterReset, 0, Reset);
  ForEachCounter(Style.CounterIncrement, 1, Increment);
  ForEachCounter(Style.CounterSet, 0, SetTo);
  Result := Found;
end;

{ all counters that a style has something to say about, each once }
function NamesIn(Style: TComputedStyle): TArray<TAtomicString>;
var Names: TArray<TAtomicString>;

  procedure Add(const Name: TAtomicString; Number: LongInt);
  var I: SizeInt;
  begin
    for I := 0 to High(Names) do
      if Names[I] = Name then Exit;
    Insert(Name, Names, Length(Names));
  end;

begin
  Names := nil;
  ForEachCounter(Style.CounterReset, 0, Add);
  ForEachCounter(Style.CounterIncrement, 0, Add);
  ForEachCounter(Style.CounterSet, 0, Add);
  Result := Names;
end;

{ --- the tree of elements and pseudo-elements --- }

{ around a pseudo-element is its element }
function ParentOf(Box: TLayoutObject): TElement;
begin
  if Box.IsPseudoElement then Result := Box.Element else Result := FlatParentElement(Box.Element);
end;

{ which has a box }
function LayoutParentOf(Box: TLayoutObject): TElement;
begin
  Result := ParentOf(Box);
  while (Result <> nil) and (Result.Style <> nil) and
    (TComputedStyle(Result.Style).Display = TDisplay.kContents) do Result := FlatParentElement(Result);
end;

{ Is Box within this element? }
function IsAncestorOf(Ancestor: TElement; Box: TLayoutObject): Boolean;
var Current: TElement;
begin
  Current := ParentOf(Box);
  while (Current <> nil) and (Current <> Ancestor) do Current := FlatParentElement(Current);
  Result := Current <> nil;
end;

{ --- lists --- }

{ May a list item belong to this element? }
function IsListOwner(Element: TElement): Boolean;
begin
  if Element.LayoutObject = nil then Exit(False);
  Result := (Element.HTMLTag in [kUlTag, kOlTag, kMenuTag]) or LayoutObjectOf(Element).Style.ContainsStyle;
end;

{ the list of an item: the nearest, or if there is none the element around it }
function EnclosingList(Item: TLayoutObject): TElement;
var Current: TElement;
begin
  Result := ParentOf(Item);
  Current := Result;
  while Current <> nil do
  begin
    if IsListOwner(Current) then Exit(Current);
    Current := FlatParentElement(Current);
  end;
end;

function IsReversed(List: TElement): Boolean;
begin
  Result := (List <> nil) and (List.HTMLTag = kOlTag) and List.HasAttribute(TQualifiedName(kReversedAttr));
end;

{ is it display: list-item? Its box may not be there yet }
function IsListItem(Element: TElement): Boolean;
begin
  Result := (Element.Style <> nil) and IsDisplayListItem(TComputedStyle(Element.Style).Display);
end;

{ how many items a list has, without those of lists in it }
function CountItems(List: TElement): LongInt;

  function CountIn(Element: TElement): LongInt;
  var
    Child: TNode;
    Style: TComputedStyle;
  begin
    Result := 0;
    Child := FlatFirstChild(Element);
    while Child <> nil do
    begin
      if Child.IsElementNode and (TElement(Child).Style <> nil) then
      begin
        Style := TComputedStyle(TElement(Child).Style);
        { Lists within count for themselves. One with display: contents is as if it were not there. }
        if (Style.Display <> TDisplay.kNone) and not Style.ContainsStyle and
          (not (TElement(Child).HTMLTag in [kUlTag, kOlTag, kMenuTag]) or (Style.Display = TDisplay.kContents)) then
        begin
          if IsListItem(TElement(Child)) then Inc(Result);
          Inc(Result, CountIn(TElement(Child)));
        end;
      end;
      Child := FlatNextSibling(Child);
    end;
  end;

begin
  Result := CountIn(List);
end;

{ The number of the first item. A reversed list without a start begins with the number of its items. }
function InitialCounter(List: TElement): LongInt;
begin
  if List.HasAttribute(TQualifiedName(kStartAttr)) and
    ParseHTMLInteger(UnicodeString(List.GetAttribute(TQualifiedName(kStartAttr))), Result) then Exit;
  if IsReversed(List) then Result := CountItems(List) else Result := 1;
end;

{ <li value=...> }
function ExplicitValue(Item: TLayoutObject; out Value: LongInt): Boolean;
begin
  Result := not Item.IsPseudoElement and (Item.Element.HTMLTag = kLiTag) and
    Item.Element.HasAttribute(TQualifiedName(kValueAttr)) and
    ParseHTMLInteger(UnicodeString(Item.Element.GetAttribute(TQualifiedName(kValueAttr))), Value);
end;

{ TCountersAttachmentContext }

constructor TCountersAttachmentContext.Create;
begin
  FListItem := TAtomicString.Create('list-item');
end;

{ -1 if there is none }
function TCountersAttachmentContext.IndexOf(const Name: TAtomicString): SizeInt;
begin
  Result := High(FNames);
  while (Result >= 0) and (FNames[Result] <> Name) do Dec(Result);
end;

{ Starts a new counter. Counters of the same name lie on top of each other, the innermost last, and that is what
  counters() lists. }
procedure TCountersAttachmentContext.CreateCounter(Box: TLayoutObject; const Name: TAtomicString; Value: LongInt);
var
  Index: SizeInt;
  Entry: TEntry;
  Last: ^TEntry;
begin
  Entry.Owner := Box;
  Entry.Value := Value;
  Index := IndexOf(Name);
  if Index < 0 then
  begin
    Index := Length(FNames);
    Insert(Name, FNames, Index);
    SetLength(FStacks, Index + 1);
  end;
  { that of a brother comes to its end }
  if FStacks[Index] <> nil then
  begin
    Last := @FStacks[Index][High(FStacks[Index])];
    if (Last^.Owner <> nil) and (LayoutParentOf(Last^.Owner) = LayoutParentOf(Box)) then
    begin
      Last^ := Entry;
      Exit;
    end;
  end;
  Insert(Entry, FStacks[Index], Length(FStacks[Index]));
end;

{ those of elements that are over, and whose parents are }
procedure TCountersAttachmentContext.RemoveStaleCounters(Box: TLayoutObject; const Name: TAtomicString);
var
  Index: SizeInt;
  Last: TEntry;
  Parent: TElement;
begin
  Index := IndexOf(Name);
  if Index < 0 then Exit;
  while FStacks[Index] <> nil do
  begin
    Last := FStacks[Index][High(FStacks[Index])];
    if Last.Owner = nil then Break;
    Parent := LayoutParentOf(Last.Owner);
    if (Parent = nil) or IsAncestorOf(Parent, Box) then Break;
    SetLength(FStacks[Index], High(FStacks[Index]));
  end;
end;

{ On leaving an element, its counter ends if there is one further out that goes on. Without one it stays, for the
  elements that follow can still see it. }
procedure TCountersAttachmentContext.RemoveCounterIfAncestorExists(Box: TLayoutObject; const Name: TAtomicString);
var
  Index, Top: SizeInt;
  Before: TLayoutObject;
  Parent: TElement;
begin
  Index := IndexOf(Name);
  if Index < 0 then Exit;
  Top := High(FStacks[Index]);
  if (Top < 1) or (FStacks[Index][Top].Owner <> Box) then Exit;
  Before := FStacks[Index][Top - 1].Owner;
  if Before = nil then Exit;
  Parent := LayoutParentOf(Before);
  if not Before.IsPseudoElement and IsAncestorOf(Before.Element, Box) or
    (Parent <> nil) and IsAncestorOf(Parent, Box) and (Parent <> LayoutParentOf(Box)) then
    SetLength(FStacks[Index], Top);
end;

{ Changes the innermost counter. If there is none, or none within the last boundary, it is made. }
procedure TCountersAttachmentContext.UpdateCounterValue(Box: TLayoutObject; const Name: TAtomicString; IsSet: Boolean;
  Value: LongInt);
var
  Index: SizeInt;
  Last: ^TEntry;
  Sum: Int64;
begin
  Index := IndexOf(Name);
  if (Index < 0) or (FStacks[Index] = nil) or (FStacks[Index][High(FStacks[Index])].Owner = nil) then
  begin
    CreateCounter(Box, Name, Value);
    Exit;
  end;
  Last := @FStacks[Index][High(FStacks[Index])];
  if IsSet then Last^.Value := Value
  else
  begin
    { too large a step is not made }
    Sum := Int64(Last^.Value) + Value;
    if Sum = Clamped(Sum) then Last^.Value := Sum;
  end;
end;

{ lists count their items without being told }
procedure TCountersAttachmentContext.MaybeCreateListItemCounter(Box: TLayoutObject);
var
  Value: LongInt;
  List: TElement;
begin
  RemoveStaleCounters(Box, FListItem);
  if Box.ListItem <> nil then
  begin
    if ExplicitValue(Box, Value) then CreateCounter(Box, FListItem, Value)
    else
    begin
      if IsReversed(EnclosingList(Box)) then Value := -1 else Value := 1;
      UpdateCounterValue(Box, FListItem, False, Value);
    end;
    Exit;
  end;
  { A list begins one step before its first number, since the first item takes that step. }
  List := Box.Element;
  if List.HTMLTag = kOlTag then
  begin
    if IsReversed(List) then Value := 1 else Value := -1;
    CreateCounter(Box, FListItem, Clamped(Int64(InitialCounter(List)) + Value));
  end
  else if List.HTMLTag in [kUlTag, kMenuTag, kDirTag] then CreateCounter(Box, FListItem, 0);
end;

{ Elements of lists count with "list-item" even if their style does not mention it. }
function GeneratesListItemCounter(Box: TLayoutObject): Boolean;
begin
  Result := not Box.IsPseudoElement and (Box.Element <> nil) and
    (Box.Element.HTMLTag in [kOlTag, kUlTag, kLiTag, kMenuTag, kDirTag]);
end;

{ Is called for each box in the order of the page, before its children. }
procedure TCountersAttachmentContext.EnterObject(Box: TLayoutObject);
var
  Names: TArray<TAtomicString>;
  Directives: TCounterDirectives;
  HasListItem: Boolean;
  Boundary: TEntry;
  I: SizeInt;
begin
  HasListItem := False;
  Names := NamesIn(Box.Style);
  for I := 0 to High(Names) do
  begin
    HasListItem := HasListItem or (Names[I] = FListItem);
    if Box.PseudoId in kForbidden then Continue;
    Directives := TCounterDirectives.Of_(Box.Style, Names[I]);
    RemoveStaleCounters(Box, Names[I]);
    if Directives.HasReset then CreateCounter(Box, Names[I], Directives.CombinedValue)
    else UpdateCounterValue(Box, Names[I], Directives.HasSet, Directives.CombinedValue);
  end;
  if not HasListItem and GeneratesListItemCounter(Box) then MaybeCreateListItemCounter(Box);
  { contain: style. Counters outside cannot be changed from within: an entry without an owner marks the boundary. }
  if Box.Style.ContainsStyle then
  begin
    Boundary := Default(TEntry);
    for I := 0 to High(FStacks) do Insert(Boundary, FStacks[I], Length(FStacks[I]));
  end;
end;

{ Is called after the children of a box. }
procedure TCountersAttachmentContext.LeaveObject(Box: TLayoutObject);
var
  Names: TArray<TAtomicString>;
  HasListItem, IsBoundary: Boolean;
  I: SizeInt;
begin
  { Everything down to the boundary goes, and the boundary too. }
  if Box.Style.ContainsStyle then
    for I := 0 to High(FStacks) do
      while FStacks[I] <> nil do
      begin
        IsBoundary := FStacks[I][High(FStacks[I])].Owner = nil;
        SetLength(FStacks[I], High(FStacks[I]));
        if IsBoundary then Break;
      end;
  HasListItem := False;
  Names := NamesIn(Box.Style);
  for I := 0 to High(Names) do
  begin
    HasListItem := HasListItem or (Names[I] = FListItem);
    if not (Box.PseudoId in kForbidden) and TCounterDirectives.Of_(Box.Style, Names[I]).HasReset then
      RemoveCounterIfAncestorExists(Box, Names[I]);
  end;
  if not HasListItem and GeneratesListItemCounter(Box) then RemoveCounterIfAncestorExists(Box, FListItem);
end;

function TCountersAttachmentContext.GetCounterValues(Box: TLayoutObject; const Name: TAtomicString;
  OnlyLast: Boolean): TArray<LongInt>;
var Index, I: SizeInt;
begin
  Result := nil;
  RemoveStaleCounters(Box, Name);
  Index := IndexOf(Name);
  if Index >= 0 then
    for I := High(FStacks[Index]) downto 0 do
    begin
      if FStacks[Index][I].Owner = nil then Continue;
      Insert(FStacks[Index][I].Value, Result, Length(Result));
      if OnlyLast then Break;
    end;
  if Result = nil then Result := [0];
end;

function TCountersAttachmentContext.OrdinalOf(Item: TLayoutObject): LongInt;
var
  List: TElement;
  Step, Value: LongInt;
  Base: Int64;
  Directives: TCounterDirectives;
begin
  List := EnclosingList(Item);
  if IsReversed(List) then Step := -1 else Step := 1;
  Directives := TCounterDirectives.Of_(Item.Style, FListItem);
  if Directives.HasIncrement then Step := Directives.CombinedValue;
  if Directives.HasSet then Result := Directives.CombinedValue
  else if ExplicitValue(Item, Value) then Result := Value
  else
  begin
    Base := 0;
    if FLastOrdinals.Contains(List) then Base := FLastOrdinals.At(List)
    else if (List <> nil) and (List.HTMLTag = kOlTag) then
      if IsReversed(List) then Base := Int64(InitialCounter(List)) + 1 else Base := Int64(InitialCounter(List)) - 1;
    Result := Clamped(Base + Step);
  end;
end;

function TCountersAttachmentContext.NextOrdinal(Item: TLayoutObject): LongInt;
begin
  Result := OrdinalOf(Item);
  FLastOrdinals.Set_(EnclosingList(Item), Result);
end;

class function TCountersAttachmentContext.ChangesCounters(Style: TComputedStyle): Boolean;
begin
  Result := NamesIn(Style) <> nil;
end;

end.
