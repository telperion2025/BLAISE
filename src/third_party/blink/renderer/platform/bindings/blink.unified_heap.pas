{ blink.unified_heap - finds out in one go which objects of scripts and of the browser are still of use. Takes the place
  of Blink's platform/heap/thread_state.* and V8's src/heap/cppgc-js/, which join two collectors in the same way.
  Written for this port. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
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

implementation

uses
  blink.heap, blink.script_wrappable, v8.heap, v8.objects;

var
  IsFull: Boolean;
  LastCount: LongInt;
  Others: array of TProcedure;

procedure AddValueRoots(P: TProcedure);
begin
  SetLength(Others, Length(Others) + 1);
  Others[High(Others)] := P;
end;

procedure MarkRoots;
var
  P: TProcedure;
begin
  for P in Others do
    P();
  if not IsFull then
    MarkAllScriptValues;
end;

procedure MarkEmbedded(Embedded: TTagged);
begin
  if IsFull then
    MarkObject(WrappableAt(SmiValue(Embedded)));
end;

function More: Boolean;
begin
  Result := IsFull and MarkMore;
end;

procedure Collect;
begin
  IsFull := True;
  BeginMarking;
  CollectGarbage;
  IsFull := False;
  FinishMarking;
  LastCount := CollectionCount;
end;

procedure CollectBothIfNeeded;
begin
  { scripts have needed memory twice already, and what goes round through both heaps is still there }
  if CollectionCount >= LastCount + 2 then
    CollectAllGarbage
  else
    CollectGarbageIfNeeded;
end;

procedure MarkScript(Value: LongWord);
begin
  MarkValue(Value);
end;

procedure JoinHeaps;
begin
  EmbedderHooks.MarkRoots := MarkRoots;
  EmbedderHooks.MarkObject := MarkEmbedded;
  EmbedderHooks.MarkMore := More;
  MarkScriptValue := MarkScript;
  CollectBothHeaps := Collect;
end;

end.
