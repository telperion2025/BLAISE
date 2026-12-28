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
    use them. Strings and arrays go by themselves.
  - Scripts have a heap of their own, and objects here may hold values of it:
    see blink.unified_heap, which marks both in one go. }
unit blink.heap;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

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
    FOnlyValues: Boolean;
  public
    { Obj may be nil }
    procedure Trace(Obj: TGarbageCollected);
    { Field is a field of a class that descends from TGarbageCollected }
    procedure TraceWeak(var Field);
    { of a script: a TTagged of v8.objects, or 0 }
    procedure TraceValue(Value: LongWord); inline;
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

{ --- for a collector of both heaps --- }

var
  { does the work of CollectAllGarbage. nil if there are no scripts }
  CollectBothHeaps: procedure;
  MarkScriptValue: procedure(Value: LongWord);

{ between these two all is marked that Obj and the like lead to; then the rest goes. MarkMore is False if there is
  nothing left to look at }
procedure BeginMarking;
procedure MarkObject(Obj: TGarbageCollected);
function MarkMore: Boolean;
procedure FinishMarking;
{ calls MarkScriptValue for all values that any object holds, whether it is still used or not }
procedure MarkAllScriptValues;

{ only for TPersistent }
procedure LinkRoot(Persistent: Pointer);
procedure UnlinkRoot(Persistent: Pointer);

implementation

uses SysUtils;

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
  { of all memory that Pascal has given out }
  LimitOfAll: PtrUInt;

const
  kSmallestLimit = 4 * 1024 * 1024;
  { the same for all memory that Pascal has given out }
  kSmallestGrowth = 32 * 1024 * 1024;

{ Roots are where marking begins. They form a list in both directions, so that one can leave it at once wherever it
  stands. }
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

{ Called by Create before the constructor. Every object is in one long list, by which the sweeper finds them again. }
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

{ Each class overrides this and names all fields that hold other objects. To forget one is the worst mistake that can be
  made here: the object goes while it is still used. }
procedure TGarbageCollected.Trace(Visitor: TVisitor);
begin
end;

{ --- TVisitor --- }

{ Marks the object, and puts it on a list instead of going into it at once. Otherwise a long chain, such as thousands of
  siblings, would use up the stack. }
procedure TVisitor.Trace(Obj: TGarbageCollected);
begin
  if (Obj = nil) or Obj.FMarked or FOnlyValues then Exit;
  Obj.FMarked := True;
  if FCount = Length(FWaiting) then SetLength(FWaiting, FCount * 2 + 256);
  FWaiting[FCount] := Obj;
  Inc(FCount);
end;

{ Only remembers where the field is. Whether its object is still there is known at the end. }
procedure TVisitor.TraceWeak(var Field);
begin
  if (TGarbageCollected(Field) = nil) or FOnlyValues then Exit;
  if FWeakCount = Length(FWeak) then SetLength(FWeak, FWeakCount * 2 + 64);
  FWeak[FWeakCount] := @Field;
  Inc(FWeakCount);
end;

{ Values of scripts are in the heap of the engine, which has to mark them itself. }
procedure TVisitor.TraceValue(Value: LongWord);
begin
  if Value <> 0 then MarkScriptValue(Value);
end;

{ --- TPersistent --- }

{ A root is linked and unlinked by itself, as the compiler calls these for every variable and field of such a type. }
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

var
  Marker: TVisitor;

{ First what the roots hold; MarkMore then follows from there. }
procedure BeginMarking;
var Root: PRoot;
begin
  Marker := TVisitor.Create;
  Root := Roots;
  while Root <> nil do
  begin
    Marker.Trace(Root^.Obj);
    Root := Root^.Next;
  end;
end;

procedure MarkObject(Obj: TGarbageCollected);
begin
  if Marker <> nil then Marker.Trace(Obj);
end;

{ Takes objects off the list and lets them name what they hold, until the list is empty. }
function MarkMore: Boolean;
begin
  Result := (Marker <> nil) and (Marker.FCount > 0);
  if not Result then Exit;
  while Marker.FCount > 0 do
  begin
    Dec(Marker.FCount);
    Marker.FWaiting[Marker.FCount].Trace(Marker);
  end;
end;

procedure MarkAllScriptValues;
var Visitor: TVisitor; Obj: TGarbageCollected;
begin
  Visitor := TVisitor.Create;
  Visitor.FOnlyValues := True;
  Obj := Heap;
  while Obj <> nil do
  begin
    Obj.Trace(Visitor);
    Obj := Obj.FNextInHeap;
  end;
  Visitor.Free;
end;

{ Everything that is not marked goes. The list is built anew without the dead ones before the first Destroy is called. }
procedure FinishMarking;
var I: SizeInt; Obj, Next, Last, Dead: TGarbageCollected; Bytes: SizeInt;
begin
  for I := 0 to Marker.FWeakCount - 1 do
    if not Marker.FWeak[I]^.FMarked then Marker.FWeak[I]^ := nil;
  FreeAndNil(Marker);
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
  { The next time is when as much has been added again as is there now. So the work stays in proportion to what is made,
    however large the page is. }
  if Bytes > kSmallestLimit then Limit := Bytes else Limit := kSmallestLimit;
  Bytes := GetFPCHeapStatus.CurrHeapUsed;
  if Bytes div 2 > kSmallestGrowth then LimitOfAll := Bytes + Bytes div 2 else LimitOfAll := Bytes + kSmallestGrowth;
end;

procedure CollectAllGarbage;
begin
  if Assigned(CollectBothHeaps) then
  begin
    CollectBothHeaps();
    Exit;
  end;
  BeginMarking;
  while MarkMore do ;
  FinishMarking;
end;

procedure CollectGarbageIfNeeded;
begin
  { An object may be small and yet have much memory of its own, such as the pixels of a picture or the text of a file.
    So all that is in use counts as well. }
  if (Allocated > Limit) or (GetFPCHeapStatus.CurrHeapUsed > LimitOfAll) then CollectAllGarbage;
end;

function NumberOfHeapObjects: SizeInt;
begin
  Result := HeapObjects;
end;

initialization
  Limit := kSmallestLimit;
  LimitOfAll := kSmallestGrowth;
end.
