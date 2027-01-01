{ blink.session_history - the pages between which one goes back and forward, with those of the frames in them. After
  Chromium 150's content/browser/renderer_host/navigation_controller_impl.*, navigation_entry_impl.*,
  frame_navigation_entry.* and third_party/blink/renderer/core/loader/history_item.*. Copyright 2005, 2006, 2008, 2011
  Apple Inc., 2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/blink-apple.txt and LICENSE.

  What is different here: nothing is kept of what was written into forms. }
unit blink.session_history;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  v8.objects, url.gurl, blink.heap;

type
  { what one frame shows }
  THistoryItem = class(TGarbageCollected)
  public
    Url: TGURL;
    { a copy of what a script gave, or null. It belongs to no page: see TDOMWindow.HistoryState }
    State: TTagged;
    { how its document was got. Two items with the same one are places in the same document }
    Source: TGarbageCollected;
    { where it was scrolled to when it was left }
    HasScroll: Boolean;
    ScrollX, ScrollY: Double;
    { the page itself sees to that when one comes back }
    IsManual: Boolean;
    { of the window, if it lost it when this was left }
    HasName: Boolean;
    Name: UnicodeString;
    { the page itself with all that is in it, if it was kept. nil if it was not }
    Kept: TGarbageCollected;
    { Not 0: what was shown is known to another process, or must be told to one, under this number. The upper half is
      the number of the process that has made it. Then there is no Source here if it was not this process }
    Key: Int64;
    constructor Create(const AUrl: TGURL; AState: TTagged; ASource: TGarbageCollected);
    procedure Trace(Visitor: TVisitor); override;
  end;

  { a frame of an entry, and those in it }
  THistoryNode = class(TGarbageCollected)
  public
    { by which it is known in the one around it }
    Key: UnicodeString;
    Item: THistoryItem;
    Children: array of THistoryNode;
    constructor Create(const AKey: UnicodeString; AItem: THistoryItem);
    procedure Trace(Visitor: TVisitor); override;
    function Copy: THistoryNode;
    { nil if there is none }
    function Child(const AKey: UnicodeString): THistoryNode;
    procedure Put(Node: THistoryNode);
  end;

  { the keys from the topmost frame inwards }
  THistoryPath = array of UnicodeString;

  { All that one can go back and forward to in one page of the browser. Each entry is a tree of the frames as they were
    then. Going back changes only those frames that show something else in the other entry. }
  TSessionHistory = class(TGarbageCollected)
  private
    procedure ReplaceIn(Node: THistoryNode; Old, New_: THistoryItem);
  public
    Entries: array of THistoryNode;
    { Where one is now. }
    Index: LongInt;
    { the one that is on its way, or -1 }
    Pending: LongInt;
    { how often there was a new place. Those after it are gone then, also those that another process has }
    Pushes: LongInt;
    { how many times somebody has said that he goes back or forward, and has not gone yet; and where he will be then }
    CountOfAsked: LongInt;
    Asked: THistoryNode;
    constructor Create(First: THistoryItem);
    procedure Trace(Visitor: TVisitor); override;
    function Count: LongInt;
    { -1 if it is not there any more }
    function IndexOf(Entry: THistoryNode): LongInt;
    { of a frame in the present entry. nil if it is not there }
    function Find(const Path: THistoryPath): THistoryNode;
    { one more entry, in which this frame has another item. What came after the present one is gone }
    procedure Push(const Path: THistoryPath; Item: THistoryItem);
    { wherever there is Old }
    procedure Replace(Old, New_: THistoryItem);
    { throws away pages that were kept, if there are too many: those that are the furthest away }
    procedure ForgetPages;
    { without exception. False if there was none }
    function ForgetAllPages: Boolean;
  end;

var
  { If the program has this much memory already, only the last page stays. It is less on a computer that has little. }
  MuchMemory: Int64 = 512 * 1024 * 1024;

{ so much is in use that old pages should go }
function IsMemoryShort: Boolean;

implementation

uses
  v8.roots;

const
  { as many as Chromium keeps }
  kMostEntries = 50;
  kMostPages = 6;
  { of what the computer has, see MuchMemory }
  kShareOfMemory = 8;

{ --- THistoryItem --- }

constructor THistoryItem.Create(const AUrl: TGURL; AState: TTagged; ASource: TGarbageCollected);
begin
  Url := AUrl;
  State := AState;
  Source := ASource;
end;

procedure THistoryItem.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(State);
  Visitor.Trace(Source);
  Visitor.Trace(Kept);
end;

{ --- THistoryNode --- }

constructor THistoryNode.Create(const AKey: UnicodeString; AItem: THistoryItem);
begin
  Key := AKey;
  Item := AItem;
end;

procedure THistoryNode.Trace(Visitor: TVisitor);
var
  N: THistoryNode;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Item);
  for N in Children do
    Visitor.Trace(N);
end;

{ A new entry begins as a copy of the one before. The items are shared, so what is known about a place counts for all
  entries that have it. }
function THistoryNode.Copy: THistoryNode;
var
  I: LongInt;
begin
  Result := THistoryNode.Create(Key, Item);
  SetLength(Result.Children, Length(Children));
  for I := 0 to High(Children) do
    Result.Children[I] := Children[I].Copy;
end;

function THistoryNode.Child(const AKey: UnicodeString): THistoryNode;
var
  N: THistoryNode;
begin
  for N in Children do
    if N.Key = AKey then
      Exit(N);
  Result := nil;
end;

{ Puts in a frame, or replaces the one of the same key. }
procedure THistoryNode.Put(Node: THistoryNode);
var
  I: LongInt;
begin
  for I := 0 to High(Children) do
    if Children[I].Key = Node.Key then
    begin
      Children[I] := Node;
      Exit;
    end;
  Insert(Node, Children, Length(Children));
end;

{ --- TSessionHistory --- }

{ It begins with the first page. }
constructor TSessionHistory.Create(First: THistoryItem);
begin
  SetLength(Entries, 1);
  Entries[0] := THistoryNode.Create('', First);
  Pending := -1;
end;

procedure TSessionHistory.Trace(Visitor: TVisitor);
var
  N: THistoryNode;
begin
  inherited Trace(Visitor);
  for N in Entries do
    Visitor.Trace(N);
  Visitor.Trace(Asked);
end;

function TSessionHistory.Count: LongInt;
begin
  Result := Length(Entries);
end;

{ Entries may have been thrown away in front, so a number is not good for long. }
function TSessionHistory.IndexOf(Entry: THistoryNode): LongInt;
begin
  Result := High(Entries);
  while (Result >= 0) and (Entries[Result] <> Entry) do
    Dec(Result);
end;

{ Goes along the keys from the topmost frame inwards. }
function TSessionHistory.Find(const Path: THistoryPath): THistoryNode;
var
  S: UnicodeString;
begin
  Result := Entries[Index];
  for S in Path do
    if Result <> nil then
      Result := Result.Child(S);
end;

{ the document of an item is another one: the frames in it are not those of the one before }
procedure Change(Node: THistoryNode; Item: THistoryItem);
begin
  if Node.Item.Source <> Item.Source then
    Node.Children := nil;
  Node.Item := Item;
end;

procedure TSessionHistory.Push(const Path: THistoryPath; Item: THistoryItem);
var
  Entry, Node: THistoryNode;
begin
  Inc(Pushes);
  Entry := Entries[Index].Copy;
  Pending := -1;
  SetLength(Entries, Index + 2);
  Inc(Index);
  Entries[Index] := Entry;
  Node := Find(Path);
  if Node <> nil then
    Change(Node, Item);
  { The oldest one goes. }
  if Length(Entries) > kMostEntries then
  begin
    Delete(Entries, 0, 1);
    Dec(Index);
  end;
end;

{ Looks through a frame and all within it. }
procedure TSessionHistory.ReplaceIn(Node: THistoryNode; Old, New_: THistoryItem);
var
  N: THistoryNode;
begin
  if Node.Item = Old then
    Change(Node, New_);
  for N in Node.Children do
    ReplaceIn(N, Old, New_);
end;

{ The same place may be in several entries, if another frame went on in between. }
procedure TSessionHistory.Replace(Old, New_: THistoryItem);
var
  N: THistoryNode;
begin
  for N in Entries do
    ReplaceIn(N, Old, New_);
end;

function IsMemoryShort: Boolean;
var
  Much: Int64;
begin
  Much := MemoryOfMachine div kShareOfMemory;
  if (Much = 0) or (Much > MuchMemory) then
    Much := MuchMemory;
  Result := Int64(GetFPCHeapStatus.CurrHeapUsed) > Much;
end;

function TSessionHistory.ForgetAllPages: Boolean;
var
  Entry: THistoryNode;
begin
  Result := False;
  for Entry in Entries do
    if Entry.Item.Kept <> nil then
    begin
      Entry.Item.Kept := nil;
      Result := True;
    end;
end;

{ Going from the present entry in both directions, the first few pages may stay. }
procedure TSessionHistory.ForgetPages;
var
  I, Count, Most: LongInt;

  { Counts the page of this entry, if it has one, or throws it away. }
  procedure Look(At_: LongInt);
  begin
    if (At_ < 0) or (At_ > High(Entries)) or (Entries[At_].Item.Kept = nil) then
      Exit;
    Inc(Count);
    if Count > Most then
      Entries[At_].Item.Kept := nil;
  end;

begin
  Count := 0;
  Most := kMostPages;
  if IsMemoryShort then
    Most := 1;
  for I := 1 to High(Entries) do
  begin
    Look(Index - I);
    Look(Index + I);
  end;
end;

end.
