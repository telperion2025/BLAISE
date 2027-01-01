{ wtf_unittest - tests of blink.heap, blink.vector, blink.hash_map,
  blink.optional and blink.atomic_string. Written for this port. Copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE. }
unit wtf_unittest;

{$mode delphi}{$H+}
{$warn 5089 off}{$warn 5090 off}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, blink.heap, blink.vector, blink.hash_map, blink.optional, blink.atomic_string, blink.qualified_name;

{ an object that the collector looks after, with all ways to hold another one }
type
  TThing = class(TGarbageCollected)
    Name: UnicodeString;
    Other: TThing;
    Weak: TThing;
    Many: TVector<TThing>;
    destructor Destroy; override;
    procedure Trace(Visitor: TVisitor); override;
  end;

{ how many the collector has thrown away }
var
  Destroyed: LongInt;

{ only to count }
destructor TThing.Destroy;
begin
  Inc(Destroyed);
  inherited Destroy;
end;

{ tells the collector what this one holds }
procedure TThing.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Other);
  { this one does not keep it alive }
  Visitor.TraceWeak(Weak);
  TraceVector<TThing>(Visitor, Many);
end;

{ not in a procedure, so that they stay when it ends }
var
  Kept: array[0..2] of TPersistent<TThing>;

{ Free Pascal does not initialize an array like this one }
procedure ArrayOfPersistents;
{ what other tests have left }
var Before: SizeInt; I: LongInt;
begin
  CollectAllGarbage;
  Before := NumberOfHeapObjects;
  for I := 0 to 2 do Kept[I].Obj := TThing.Create;
  CollectAllGarbage;
  EXPECT_EQ(Before + 3, NumberOfHeapObjects);
  { nobody has the second one any more }
  Kept[1] := Kept[0];
  CollectAllGarbage;
  EXPECT_EQ(Before + 2, NumberOfHeapObjects);
  for I := 0 to 2 do Kept[I].Obj := nil;
  CollectAllGarbage;
  EXPECT_EQ(Before, NumberOfHeapObjects);
end;

type
  { objects with much memory of their own: one that may go within a task, and one that must wait until the end of it }
  TLargeThing = class(TGarbageCollected)
    Bytes: array of Byte;
    constructor Create;
  end;
  TLayoutThing = class(TLargeThing);

constructor TLargeThing.Create;
begin
  SetLength(Bytes, 2 * 1024 * 1024);
end;

{ in a procedure of its own, so that nothing of them stays on the stack }
procedure MakeLargeThings;
begin
  TLargeThing.Create;
  TLayoutThing.Create;
end;

{ What is thrown away within tasks does not put off the time when all goes that is not used any more. }
procedure SmallAndLargeCollections;
var
  Before, Most: PtrUInt;
  I: LongInt;
  Memory: Int64;
begin
  AddLayoutClasses([TLayoutThing]);
  { on a computer with 1 GB. With more memory it may be more }
  Memory := MemoryOfMachine;
  MemoryOfMachine := 1024 * 1024 * 1024;
  CollectAllGarbage;
  Before := GetFPCHeapStatus.CurrHeapUsed;
  Most := 0;
  for I := 1 to 100 do
  begin
    MakeLargeThings;
    CollectLayoutIfNeeded;
    if GetFPCHeapStatus.CurrHeapUsed > Most then Most := GetFPCHeapStatus.CurrHeapUsed;
    CollectGarbageIfNeeded;
  end;
  { half as much again, or at least 32 MB }
  EXPECT_TRUE(Most < Before + Before div 2 + 48 * 1024 * 1024);
  MemoryOfMachine := Memory;
  CollectAllGarbage;
end;

{ four objects: two that hold each other, one held weakly, one in the list }
procedure MakeRing(var Root: TPersistent<TThing>);
var A, B, C: TThing;
begin
  A := TThing.Create;
  B := TThing.Create;
  C := TThing.Create;
  A.Other := B;
  B.Other := A;
  A.Weak := C;
  A.Many.PushBack(TThing.Create);
  { it is also in its own list }
  A.Many.PushBack(A);
  Root.Obj := A;
end;

{ also objects that hold each other are thrown away, once nobody else has them }
procedure Collects;
var Root, Second: TPersistent<TThing>; Before: SizeInt;
begin
  CollectAllGarbage;
  Before := NumberOfHeapObjects;
  Destroyed := 0;
  MakeRing(Root);
  EXPECT_EQ(Before + 4, NumberOfHeapObjects);
  CollectAllGarbage;
  EXPECT_EQ(1, Destroyed, 'only what is weakly held');
  { the weak one is nil now }
  EXPECT_TRUE(Root.Obj.Weak = nil);
  EXPECT_TRUE(Root.Obj.Other.Other = Root.Obj);
  { a second one that keeps them alive }
  Second := Root;
  Root.Obj := nil;
  CollectAllGarbage;
  EXPECT_EQ(1, Destroyed);
  Second.Obj := nil;
  CollectAllGarbage;
  EXPECT_EQ(4, Destroyed);
  EXPECT_EQ(Before, NumberOfHeapObjects);
end;

{ a list that can grow; a copy of it is a list of its own }
procedure Vectors;
var A, B: TVector<UnicodeString>; I, Sum: LongInt; N: TVector<LongInt>; S: UnicodeString;
begin
  EXPECT_TRUE(A.IsEmpty);
  for I := 0 to 99 do A.PushBack(UnicodeString(Chr(48 + I mod 10)));
  B := A;
  { the first one must stay as it is }
  B[0] := 'changed';
  EXPECT_EQ(UnicodeString('0'), A[0]);
  EXPECT_EQ(UnicodeString('changed'), B[0]);
  { only the last two are left }
  B.EraseAt(0, 98);
  EXPECT_EQ(2, B.Size);
  EXPECT_EQ(UnicodeString('9'), B.Back);
  B.Insert(1, 'x');
  EXPECT_EQ(UnicodeString('x'), B[1]);
  EXPECT_EQ(1, B.Find('x'));
  EXPECT_EQ(kNotFound, B.Find('y'));
  { the last one of ten }
  EXPECT_EQ(93, A.ReverseFind('3'));
  S := '';
  for I := 0 to B.Size - 1 do S := S + B[I];
  EXPECT_EQ(UnicodeString('8x9'), S);
  N := TVector<LongInt>.From([1, 2, 3]);
  Sum := 0;
  for I in N do Inc(Sum, I);
  EXPECT_EQ(6, Sum);
  N.Reverse;
  EXPECT_EQ(3, N.TakeFront);
  { equal if all that is in them is }
  EXPECT_TRUE(N = TVector<LongInt>.From([2, 1]));
end;

{ names and values }
procedure Maps;
var M, Copy_: THashMap<UnicodeString, LongInt>; E: THashMap<UnicodeString, LongInt>.PEntry;
  I, Sum: LongInt; Text: UnicodeString; T: THashSet<TAtomicString>;
begin
  EXPECT_TRUE(M.Find('nothing') = nil);
  for I := 1 to 1000 do
  begin
    Str(I, Text);
    { it was not there before }
    EXPECT_TRUE(M.Insert(Text, I).IsNewEntry);
  end;
  { it was, and the old value stays }
  EXPECT_FALSE(M.Insert('77', 0).IsNewEntry);
  EXPECT_EQ(77, M.At('77'));
  { the copy stays as it is when the first one is changed }
  Copy_ := M;
  for I := 1 to 500 do
  begin
    Str(I * 2, Text);
    EXPECT_TRUE(M.Erase(Text));
  end;
  EXPECT_FALSE(M.Erase('2'));
  EXPECT_EQ(500, M.Size);
  EXPECT_EQ(1000, Copy_.Size);
  EXPECT_EQ(2, Copy_.At('2'));
  Sum := 0;
  for E in M do Inc(Sum, E^.Value);
  EXPECT_EQ(250000, Sum);
  { this one does replace the value }
  M.Set_('1', 5);
  EXPECT_EQ(5, M.At('1'));
  { many come and go, and the table must clear up after them }
  for I := 1 to 3000 do
  begin
    Str(I, Text);
    M.Set_(Text, I);
    M.Erase(Text);
  end;
  EXPECT_EQ(0, M.Size);
  { one with names only }
  EXPECT_TRUE(T.Insert(TAtomicString.Create('div')));
  EXPECT_FALSE(T.Insert(TAtomicString.Create('div')));
  EXPECT_TRUE(T.Contains(TAtomicString.Create('div')));
end;

{ a value that may be missing }
procedure Optionals;
var A, B: TOptional<LongInt>;
begin
  EXPECT_FALSE(A.HasValue);
  { two without a value are equal }
  EXPECT_TRUE(A = B);
  A := 5;
  EXPECT_TRUE(A.HasValue);
  EXPECT_EQ(5, A.Value);
  EXPECT_TRUE(A <> B);
  B := 5;
  EXPECT_TRUE(A = B);
  B.Reset;
  { or else this one }
  EXPECT_EQ(7, B.ValueOr(7));
end;

{ each text is there only once, which makes comparing them quick }
procedure AtomicStrings;
var A, B, C: TAtomicString; Text: UnicodeString; I: LongInt;
begin
  EXPECT_TRUE(A.IsEmpty);
  { put together while it runs, so that it is not the same text from the start }
  Text := 'di';
  A := TAtomicString.Create(Text + 'v');
  B := TAtomicString.Create('div');
  C := TAtomicString.Create('DIV');
  EXPECT_TRUE(A = B);
  EXPECT_TRUE(A <> C);
  EXPECT_TRUE(C.ToAsciiLower = A);
  EXPECT_EQ(UnicodeString('div'), A.Text);
  EXPECT_EQ(3, A.Length);
  { many texts that nobody keeps }
  for I := 1 to 20000 do
  begin
    Str(I, Text);
    C := TAtomicString.Create(Text);
  end;
  EXPECT_TRUE(AtomicStringTableSize < 15000, 'those nobody has are let go');
  EXPECT_TRUE(TAtomicString.Create('div') = A);
end;

procedure RegisterTests;
begin
  TEST('Heap', 'Collects', Collects);
  TEST('Heap', 'ArrayOfPersistents', ArrayOfPersistents);
  TEST('Heap', 'SmallAndLargeCollections', SmallAndLargeCollections);
  TEST('Vector', 'All', Vectors);
  TEST('HashMap', 'All', Maps);
  TEST('Optional', 'All', Optionals);
  TEST('AtomicString', 'All', AtomicStrings);
end;

end.
