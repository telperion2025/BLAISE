{ blink.unified_heap - finds out in one go which objects of scripts and of the browser are still of use. Takes the place
  of Blink's platform/heap/thread_state.* and V8's src/heap/cppgc-js/, which join two collectors in the same way.
  Written for this port. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  A wrapper leads to its object, and that to its wrapper and to all values that it holds. When a script needs memory
  while it runs, only its own heap is looked through, as Pascal's variables may have objects of the browser that nothing
  else leads to: all of those count as used then. Objects of the browser go only between two tasks. }
unit blink.unified_heap;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

{ both heaps belong together from now on }
procedure JoinHeaps;
{ P is to call MarkValue of v8.heap for values that are only in variables of Pascal }
procedure AddValueRoots(P: TProcedure);
{ between two tasks: if it is worth it }
procedure CollectBothIfNeeded;
{ There is nothing to do for a moment. If half of the way to the next collection is gone, it is done now, so that it does
  not have to be while somebody waits for something. True if it was }
function CollectBothWhenIdle: Boolean;

implementation

uses
  blaise.platform, blink.heap, blink.script_wrappable, v8.heap, v8.isolate, v8.objects, v8.roots;

var
  IsFull: Boolean;
  LastCount: LongInt;
  { whether each collection is written about }
  IsWatched: Boolean;
  { and how many classes are named with it, the largest ones first }
  ClassesToTell: LongInt;
  Others: array of TProcedure;

{ For units that keep values of scripts in plain variables. Whatever is not marked would be freed. }
procedure AddValueRoots(P: TProcedure);
begin
  SetLength(Others, Length(Others) + 1);
  Others[High(Others)] := P;
end;

{ Called when the engine wants to know what is used. If only its own heap is cleaned, every object of Blink counts as
  used, and so do all values that it holds. }
procedure MarkRoots;
var
  P: TProcedure;
begin
  for P in Others do
    P();
  if not IsFull then
    MarkAllScriptValues;
end;

{ The engine has found a wrapper, and the object behind it is used as well. }
procedure MarkEmbedded(Embedded: TTagged);
begin
  if IsFull then
    MarkObject(WrappableAt(SmiValue(Embedded)));
end;

{ Objects of Blink that were found lead to others, and to values of scripts, which the engine then follows; this goes
  back and forth until neither side finds anything new. }
function More: Boolean;
begin
  Result := IsFull and MarkMore;
end;

{ How much is still used, for somebody who looks for a page that never goes. If it cannot be written, as the disk is full,
  the program goes on without it. }
{$push}{$I-}
procedure Tell;
var
  C: TClassCount;
begin
  WriteLn(ErrOutput, 'memory: ', NumberOfHeapObjects, ' objects, ', GetFPCHeapStatus.CurrHeapUsed shr 20, ' MB, ',
    HeapUsed shr 20, ' MB of scripts, ', GetFPCHeapStatus.CurrHeapSize shr 20, ' MB and ', HeapMapped shr 20,
    ' MB from the system');
  if ClassesToTell > 0 then
    for C in CensusOfHeap(ClassesToTell) do
      WriteLn(ErrOutput, '  ', C.Bytes shr 10:7, ' KB in ', C.Count:7, ' ', C.Name);
  Flush(ErrOutput);
  IOResult;
end;
{$pop}

{ Both heaps in one go. Only this can free a listener that holds its element while the element holds the listener. }
procedure Collect;
begin
  { No script runs, so nobody asks for the last exception any more. It knows the page that it is from, and that page
    would stay with all that it has until another script throws something. }
  CaughtException := UndefinedValue;
  ThrownValue := UndefinedValue;
  ThrownFrom := 0;
  IsFull := True;
  BeginMarking;
  CollectGarbage;
  IsFull := False;
  FinishMarking;
  LastCount := CollectionCount;
  Inc(CountOfCollections);
  if IsWatched then
    Tell;
end;

procedure CollectBothIfNeeded;
begin
  { scripts have needed memory twice already, and what goes round through both heaps is still there }
  if CollectionCount >= LastCount + 2 then
    CollectAllGarbage
  else
    CollectGarbageIfNeeded;
end;

function CollectBothWhenIdle: Boolean;
begin
  Result := IsHalfOfLimit or (HeapUsed > HeapUsedBefore + (HeapLimit - HeapUsedBefore) div 2);
  if Result then
    CollectAllGarbage;
end;

{ Only to have the right kind of parameter. }
procedure MarkScript(Value: LongWord);
begin
  MarkValue(Value);
end;

{ 0 if it is no number }
function ValueOf(Text: PAnsiChar): Int64;
var
  Code: LongInt;
begin
  Val(ShortString(RawByteString(Text)), Result, Code);
  if Code <> 0 then Result := 0;
end;

{ Neither of the two units knows the other one. They have variables for what the other side should do, and these are
  filled here. }
procedure JoinHeaps;
begin
  EmbedderHooks.MarkRoots := MarkRoots;
  EmbedderHooks.MarkObject := MarkEmbedded;
  EmbedderHooks.MarkMore := More;
  MarkScriptValue := MarkScript;
  CollectBothHeaps := Collect;
  { This is called for each new page as well, and the rest is known by then. }
  if MemoryOfMachine <> 0 then Exit;
  { for tests on a large computer how it goes on a small one, in megabytes }
  MemoryOfMachine := ValueOf(PlatformEnv('BLAISE_MACHINE')) shl 20;
  if MemoryOfMachine = 0 then MemoryOfMachine := PlatformMemory;
  IsWatched := PlatformEnv('BLAISE_MEMORY') <> nil;
  { 1: only how much; 2: the largest classes as well; 3: all classes }
  case ValueOf(PlatformEnv('BLAISE_MEMORY')) of
    2: ClassesToTell := 25;
    3: ClassesToTell := High(ClassesToTell);
  end;
end;

end.
