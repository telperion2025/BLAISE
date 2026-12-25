{ blink.heap - objects that are freed once nothing leads to them any more. Takes
  the place of platform/heap/ of Blink, Chromium 150.0.7871.323, which is a
  front for V8's collector, Oilpan. Written for this port.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  As there: a class that is collected descends from TGarbageCollected and names
  in Trace all the objects it refers to. What is reached from a TPersistent
  stays. Rings of objects are no trouble.

  What is different here:

  - Objects do not move, and are marked and swept in one go.
  - Variables on the stack hold nothing. So it is only collected between two
    tasks, by CollectGarbageIfNeeded, or where one knows that nothing is held:
    never within a call of a method of such an object.
  - Member<T> is a plain field. A field that must not hold its object is
    given to TraceWeak, and becomes nil when the object goes.
  - In Destroy other collected objects may be gone already, so it must not
    use them. Strings and arrays go by themselves. }
unit blink.heap;

{$mode delphi}{$H+}{$pointermath on}

interface

type
  TVisitor = class;

  TGarbageCollected = class
  private
    FNextInHeap: TGarbageCollected;
    FMarked: Boolean;
  public
    class function NewInstance: TObject; override;
    procedure FreeInstance; override;
    procedure Trace(Visitor: TVisitor); virtual;
  end;

  TVisitor = class
  private
    FWaiting: array of TGarbageCollected;
    FCount: SizeInt;
    FWeak: array of ^TGarbageCollected;
    FWeakCount: SizeInt;
    procedure Run;
  public
    { Obj may be nil }
    procedure Trace(Obj: TGarbageCollected);
    { Field is a field of a class that descends from TGarbageCollected }
    procedure TraceWeak(var Field);
  end;

  { holds its object from outside of the heap }
  TPersistent<T: TGarbageCollected> = record
  private type
    PSelf = ^TPersistent<T>;
  private
    FObject: TGarbageCollected;
    FPrevious, FNext: Pointer;
    { Free Pascal runs no Initialize for a variable of a unit or program that is an array of these: such a one is all
      zeros, and becomes a root when first something is put in it }
    FLinked: Boolean;
    function Get: T; inline;
    { not inline: its @Self would then not be the place of the variable }
    procedure Put(Value: T);
  public
    class operator Initialize(var P: TPersistent<T>);
    class operator Finalize(var P: TPersistent<T>);
    class operator AddRef(var P: TPersistent<T>);
    class operator Copy(constref Source: TPersistent<T>; var Dest: TPersistent<T>);
    property Obj: T read Get write Put;
  end;

{ frees all that is not reached }
procedure CollectAllGarbage;
{ the same, if so much has been made since the last time that it is worth it }
procedure CollectGarbageIfNeeded;
function NumberOfHeapObjects: SizeInt;

{ only for TPersistent }
procedure LinkRoot(Persistent: Pointer);
procedure UnlinkRoot(Persistent: Pointer);

implementation

type
  { the beginning of every TPersistent }
  PRoot = ^TRoot;
  TRoot = record
    Obj: TGarbageCollected;
    Previous, Next: PRoot;
  end;

var
  Heap: TGarbageCollected;
  HeapObjects: SizeInt;
  Roots: PRoot;
  Allocated, Limit: SizeInt;

const
  kSmallestLimit = 4 * 1024 * 1024;

procedure LinkRoot(Persistent: Pointer);
var Root: PRoot absolute Persistent;
begin
  Root^.Previous := nil;
  Root^.Next := Roots;
  if Roots <> nil then Roots^.Previous := Root;
  Roots := Root;
end;

procedure UnlinkRoot(Persistent: Pointer);
var Root: PRoot absolute Persistent;
begin
  if Root^.Previous <> nil then Root^.Previous^.Next := Root^.Next else Roots := Root^.Next;
  if Root^.Next <> nil then Root^.Next^.Previous := Root^.Previous;
end;

{ --- TGarbageCollected --- }

class function TGarbageCollected.NewInstance: TObject;
var Obj: TGarbageCollected;
begin
  Result := inherited NewInstance;
  Obj := TGarbageCollected(Result);
  Obj.FNextInHeap := Heap;
  Heap := Obj;
  Inc(HeapObjects);
  Inc(Allocated, InstanceSize);
end;

procedure TGarbageCollected.FreeInstance;
var P: ^TGarbageCollected;
begin
  { only a constructor that failed gets here with the object still in the list }
  P := @Heap;
  if P^ = Self then
  begin
    Heap := FNextInHeap;
    Dec(HeapObjects);
  end;
  inherited FreeInstance;
end;

procedure TGarbageCollected.Trace(Visitor: TVisitor);
begin
end;

{ --- TVisitor --- }

procedure TVisitor.Trace(Obj: TGarbageCollected);
begin
  if (Obj = nil) or Obj.FMarked then Exit;
  Obj.FMarked := True;
  if FCount = Length(FWaiting) then SetLength(FWaiting, FCount * 2 + 256);
  FWaiting[FCount] := Obj;
  Inc(FCount);
end;

procedure TVisitor.TraceWeak(var Field);
begin
  if TGarbageCollected(Field) = nil then Exit;
  if FWeakCount = Length(FWeak) then SetLength(FWeak, FWeakCount * 2 + 64);
  FWeak[FWeakCount] := @Field;
  Inc(FWeakCount);
end;

procedure TVisitor.Run;
var Root: PRoot; I: SizeInt;
begin
  Root := Roots;
  while Root <> nil do
  begin
    Trace(Root^.Obj);
    Root := Root^.Next;
  end;
  while FCount > 0 do
  begin
    Dec(FCount);
    FWaiting[FCount].Trace(Self);
  end;
  for I := 0 to FWeakCount - 1 do
    if not FWeak[I]^.FMarked then FWeak[I]^ := nil;
end;

{ --- TPersistent --- }

class operator TPersistent<T>.Initialize(var P: TPersistent<T>);
begin
  P.FObject := nil;
  LinkRoot(@P);
  P.FLinked := True;
end;

class operator TPersistent<T>.Finalize(var P: TPersistent<T>);
begin
  if P.FLinked then UnlinkRoot(@P);
  P.FLinked := False;
end;

class operator TPersistent<T>.AddRef(var P: TPersistent<T>);
begin
  LinkRoot(@P);
  P.FLinked := True;
end;

class operator TPersistent<T>.Copy(constref Source: TPersistent<T>; var Dest: TPersistent<T>);
begin
  Dest.Obj := T(Source.FObject);
end;

function TPersistent<T>.Get: T;
begin
  Result := T(FObject);
end;

procedure TPersistent<T>.Put(Value: T);
begin
  if not FLinked then
  begin
    LinkRoot(@Self);
    FLinked := True;
  end;
  FObject := Value;
end;

{ --- the collector --- }

procedure CollectAllGarbage;
var Visitor: TVisitor; Obj, Next, Last, Dead: TGarbageCollected; Bytes: SizeInt;
begin
  Visitor := TVisitor.Create;
  Visitor.Run;
  Visitor.Free;
  { first take them all out, as Destroy may make new ones }
  Obj := Heap;
  Heap := nil;
  Last := nil;
  Dead := nil;
  Bytes := 0;
  while Obj <> nil do
  begin
    Next := Obj.FNextInHeap;
    if Obj.FMarked then
    begin
      Obj.FMarked := False;
      Obj.FNextInHeap := nil;
      if Last = nil then Heap := Obj else Last.FNextInHeap := Obj;
      Last := Obj;
      Inc(Bytes, Obj.InstanceSize);
    end
    else
    begin
      Obj.FNextInHeap := Dead;
      Dead := Obj;
    end;
    Obj := Next;
  end;
  while Dead <> nil do
  begin
    Next := Dead.FNextInHeap;
    Dec(HeapObjects);
    Dead.Destroy;
    Dead := Next;
  end;
  Allocated := 0;
  if Bytes > kSmallestLimit then Limit := Bytes else Limit := kSmallestLimit;
end;

procedure CollectGarbageIfNeeded;
begin
  if Allocated > Limit then CollectAllGarbage;
end;

function NumberOfHeapObjects: SizeInt;
begin
  Result := HeapObjects;
end;

initialization
  Limit := kSmallestLimit;
end.
