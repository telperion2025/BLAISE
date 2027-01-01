{ content.frame_tree - all frames of one page of a tab, whichever processes they are in. In place of Chromium 150's
  content/browser/renderer_host/frame_tree.*, frame_tree_node.* and render_frame_proxy_host.*. Copyright 2013 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A page may have frames whose pages are of other sites, and those are in other processes. No process may know what is
  in the pages of another one, but each has to know that the frames are there: scripts count them, and send messages to
  them. So each process tells the browser about its own frames, and the browser makes one tree of all that and gives it
  to the others. What they hear is which frame is in which, the name of each, and whose page is in it, but no address.

  A process is believed only about its own frames. It may say which children they have, as it has the elements of those,
  but not what is in a child that is in another process.

  This unit knows nothing about processes: an owner is only an object that is the same one, or another one. }
unit content.frame_tree;

{$mode delphi}{$H+}

interface

uses
  content.page_channel;

type
  TFrameTree = class;

  TFrameNode = class
  public
    { the same in all processes, see TFrame.Id }
    Id: Int64;
    Tree: TFrameTree;
    { nil for the page itself }
    Parent: TFrameNode;
    Children: array of TFrameNode;
    { what scripts have called the window, and whose page is in it: 'null' if that is nobody }
    Name, Origin: UnicodeString;
    { Only for the browser. '' if it is not known }
    Address: UnicodeString;
    { what the element of the frame and those around it forbid, one bit each }
    Sandbox: LongInt;
    { the room that its element gives it, in pixels of a style sheet }
    Width, Height: LongInt;
    { The process that its page is in. nil if that has ended }
    Owner: TObject;
    { how the browser speaks with the page, if it is another process than that of the page around it. Else nil }
    Place: TObject;
    { who was told to give this frame away, and which message of that kind it was for him, counted from 1 }
    Left: array of record
      By, At_: Int64;
    end;
    { Number of a process that was asked to show here once more what it did before. Or 0 }
    Called: Int64;
    constructor Create(ATree: TFrameTree; AParent: TFrameNode; AId: Int64);
    { all within it go as well }
    destructor Destroy; override;
    function Child(AId: Int64): TFrameNode;
    { is it, or something around it, of this owner? Then a page of that one may send it elsewhere. So may the one that
      was called, whose number is Serial }
    function IsUnder(AOwner: TObject; Serial: Int64): Boolean;
    { how many are around it }
    function Depth: LongInt;
    { how often a page of this address, without what is behind #, is around it }
    function CountAround(const AAddress: UnicodeString): LongInt;
    procedure DropChildren;
    procedure NoteLeft(By, At_: Int64);
    { 0 if he was never told }
    function LeftAt(By: Int64): Int64;
  end;

  TNodeProcedure = procedure(Node: TFrameNode) of object;
  TOriginFunction = function(const Origin: RawByteString): Boolean of object;

  TFrameTree = class
  private
    FGoes: TNodeProcedure;
  public
    Root: TFrameNode;
    { something is another way that other processes should hear }
    IsChanged: Boolean;
    { Goes is called for each one that is about to be freed, first those within it }
    constructor Create(RootId: Int64; Goes: TNodeProcedure);
    destructor Destroy; override;
    function Find(Id: Int64): TFrameNode;
    { What a process says about one of its frames that is not in another one of it, with all of its own below that.
      Serial: the upper half of all numbers that it may give. False if it says something that cannot be }
    function Take(M: TMessageReader; Node: TFrameNode; Owner: TObject; Serial: Int64;
      Allows: TOriginFunction): Boolean;
    { all who have a frame in it, each once }
    function Owners: TArray<TObject>;
    function HasOwner(Owner: TObject): Boolean;
    { the whole tree for this one }
    procedure Write(M: TMessageWriter; Owner: TObject);
  end;

const
  { Far more than any page has. Each is a place in the memory of the browser and of other processes }
  kMostFrames = 5000;
  kDeepestFrame = 60;

{ without # and what is behind it }
function WithoutRef(const Address: UnicodeString): UnicodeString;

implementation

type
  { what a process has said, before any of it is believed }
  TSaid = class
    Id: Int64;
    Name, Origin, Address: UnicodeString;
    Sandbox, Width, Height: LongInt;
    IsLocal: Boolean;
    Children: array of TSaid;
    destructor Destroy; override;
  end;

destructor TSaid.Destroy;
var
  S: TSaid;
begin
  for S in Children do S.Free;
  inherited;
end;

function WithoutRef(const Address: UnicodeString): UnicodeString;
var
  At_: SizeInt;
begin
  At_ := Pos(UnicodeString('#'), Address);
  if At_ = 0 then Result := Address else Result := Copy(Address, 1, At_ - 1);
end;

{ --- TFrameNode --- }

constructor TFrameNode.Create(ATree: TFrameTree; AParent: TFrameNode; AId: Int64);
begin
  inherited Create;
  Tree := ATree;
  Parent := AParent;
  Id := AId;
  Origin := 'null';
  if Parent <> nil then Insert(Self, Parent.Children, Length(Parent.Children));
end;

destructor TFrameNode.Destroy;
var
  I: SizeInt;
begin
  DropChildren;
  if Assigned(Tree.FGoes) then Tree.FGoes(Self);
  if Parent <> nil then
    for I := High(Parent.Children) downto 0 do
      if Parent.Children[I] = Self then Delete(Parent.Children, I, 1);
  inherited;
end;

procedure TFrameNode.DropChildren;
begin
  while Children <> nil do Children[High(Children)].Free;
end;

procedure TFrameNode.NoteLeft(By, At_: Int64);
var
  I: SizeInt;
begin
  I := 0;
  while (I < Length(Left)) and (Left[I].By <> By) do Inc(I);
  if I = Length(Left) then SetLength(Left, I + 1);
  Left[I].By := By;
  Left[I].At_ := At_;
end;

function TFrameNode.LeftAt(By: Int64): Int64;
var
  I: SizeInt;
begin
  Result := 0;
  for I := 0 to High(Left) do
    if Left[I].By = By then Result := Left[I].At_;
end;

function TFrameNode.Child(AId: Int64): TFrameNode;
begin
  for Result in Children do
    if Result.Id = AId then Exit;
  Result := nil;
end;

function TFrameNode.IsUnder(AOwner: TObject; Serial: Int64): Boolean;
var
  Node: TFrameNode;
begin
  Node := Self;
  while (Node <> nil) and (Node.Owner <> AOwner) do Node := Node.Parent;
  Result := (Node <> nil) or (Called = Serial);
end;

function TFrameNode.Depth: LongInt;
var
  Node: TFrameNode;
begin
  Result := 0;
  Node := Parent;
  while Node <> nil do
  begin
    Inc(Result);
    Node := Node.Parent;
  end;
end;

function TFrameNode.CountAround(const AAddress: UnicodeString): LongInt;
var
  Node: TFrameNode;
begin
  Result := 0;
  Node := Parent;
  while Node <> nil do
  begin
    if WithoutRef(Node.Address) = WithoutRef(AAddress) then Inc(Result);
    Node := Node.Parent;
  end;
end;

{ --- TFrameTree --- }

constructor TFrameTree.Create(RootId: Int64; Goes: TNodeProcedure);
begin
  inherited Create;
  FGoes := Goes;
  Root := TFrameNode.Create(Self, nil, RootId);
end;

destructor TFrameTree.Destroy;
begin
  Root.Free;
  inherited;
end;

function TFrameTree.Find(Id: Int64): TFrameNode;

  function Look(Node: TFrameNode): TFrameNode;
  var
    Child: TFrameNode;
  begin
    if Node.Id = Id then Exit(Node);
    for Child in Node.Children do
    begin
      Result := Look(Child);
      if Result <> nil then Exit;
    end;
    Result := nil;
  end;

begin
  Result := Look(Root);
end;

{ First all is read, and only then the tree is touched. }
function TFrameTree.Take(M: TMessageReader; Node: TFrameNode; Owner: TObject; Serial: Int64;
  Allows: TOriginFunction): Boolean;
var
  Count: LongInt;

  procedure Read(S: TSaid; Depth: LongInt);
  var
    Child: TSaid;
    I, Number: LongInt;
  begin
    S.Name := M.Text;
    S.Origin := M.Text;
    S.Address := M.Text;
    if (S.Origin <> 'null') and not Allows(UTF8Encode(S.Origin)) then M.IsBad := True;
    Number := M.Number(kMostFrames);
    Inc(Count, Number);
    if (Count > kMostFrames) or (Depth > kDeepestFrame) then M.IsBad := True;
    for I := 1 to Number do
    begin
      if M.IsBad then Exit;
      Child := TSaid.Create;
      Insert(Child, S.Children, Length(S.Children));
      Child.Id := M.Int;
      Child.Name := M.Text;
      Child.Sandbox := M.Number(High(LongInt));
      Child.Width := M.Number(1000000);
      Child.Height := M.Number(1000000);
      Child.IsLocal := M.Flag;
      if Child.IsLocal then Read(Child, Depth + 1);
    end;
  end;

  { the numbers of new ones have to be its own, and must not be there yet }
  function IsFine(Node: TFrameNode; S: TSaid): Boolean;
  var
    Child: TSaid;
    Inner: TFrameNode;
  begin
    Result := True;
    for Child in S.Children do
    begin
      Inner := Node.Child(Child.Id);
      if Inner = nil then
      begin
        if (Child.Id shr 32 <> Serial) or (Find(Child.Id) <> nil) then Exit(False);
      end
      else if Child.IsLocal and (Inner.Owner = Owner) and not IsFine(Inner, Child) then Exit(False);
    end;
  end;

  procedure Apply(Node: TFrameNode; S: TSaid);
  var
    Child: TSaid;
    Inner: TFrameNode;
    I: LongInt;
    IsThere: Boolean;
  begin
    if (Node.Name <> S.Name) or (Node.Origin <> S.Origin) then IsChanged := True;
    Node.Name := S.Name;
    Node.Origin := S.Origin;
    Node.Address := S.Address;
    for I := High(Node.Children) downto 0 do
    begin
      IsThere := False;
      for Child in S.Children do IsThere := IsThere or (Child.Id = Node.Children[I].Id);
      if IsThere then Continue;
      Node.Children[I].Free;
      IsChanged := True;
    end;
    for Child in S.Children do
    begin
      Inner := Node.Child(Child.Id);
      if Inner = nil then
      begin
        { the same number could be there twice, and the second one is found here }
        Inner := TFrameNode.Create(Self, Node, Child.Id);
        Inner.Owner := Owner;
        Inner.Name := Child.Name;
        IsChanged := True;
      end;
      if Inner.Sandbox <> Child.Sandbox then IsChanged := True;
      Inner.Sandbox := Child.Sandbox;
      { nothing is said as long as nobody needs it }
      if (Child.Width > 0) and (Child.Height > 0) then
      begin
        Inner.Width := Child.Width;
        Inner.Height := Child.Height;
      end;
      { it may have been given to another process, and this one has not heard of that yet }
      if Child.IsLocal and (Inner.Owner = Owner) then Apply(Inner, Child);
    end;
  end;

var
  S: TSaid;
begin
  Count := 0;
  S := TSaid.Create;
  Read(S, 0);
  Result := not M.IsBad and IsFine(Node, S);
  if Result then Apply(Node, S);
  S.Free;
end;

function TFrameTree.Owners: TArray<TObject>;

  procedure Look(Node: TFrameNode);
  var
    Child: TFrameNode;
    O: TObject;
    IsThere: Boolean;
  begin
    IsThere := Node.Owner = nil;
    for O in Result do IsThere := IsThere or (O = Node.Owner);
    if not IsThere then Insert(Node.Owner, Result, Length(Result));
    for Child in Node.Children do Look(Child);
  end;

begin
  Result := nil;
  Look(Root);
end;

function TFrameTree.HasOwner(Owner: TObject): Boolean;
var
  O: TObject;
begin
  Result := False;
  for O in Owners do Result := Result or (O = Owner);
end;

procedure TFrameTree.Write(M: TMessageWriter; Owner: TObject);

  procedure Put(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    M.Int(Node.Id);
    M.Text(Node.Name);
    M.Text(Node.Origin);
    M.Int(Node.Sandbox);
    M.Int(Length(Node.Children));
    for Child in Node.Children do Put(Child);
  end;

begin
  Put(Root);
end;

end.
