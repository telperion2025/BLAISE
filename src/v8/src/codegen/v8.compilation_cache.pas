{ v8.compilation_cache - scripts that were compiled before, so that a page that is opened again has them at once. After
  Chromium 150's v8/src/codegen/compilation-cache.*, the part for whole scripts and modules. Copyright 2011 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: V8 looks a script up by a hash of its text and drops it when its functions have not run for
  some time. This is a short list, the last used one first. Nearly all entries already differ in the length of the text,
  so there is no hash, and it is the size of all texts together that is limited. }
unit v8.compilation_cache;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}

interface

uses
  v8.objects;

var
  { of all texts that are kept, in characters. Whoever knows how much memory there is may change it }
  CompilationCacheLimit: LongInt = 16 shl 20;

{ SHARED_FUNCTION_INFO of the script or, with kScriptIsModule in Flags, of the module. Nothing in it belongs to a page,
  so all pages can use it at the same time. Throws a SyntaxError if there is one: such a text is not kept }
function CompiledScript(Source, Name: TTagged; Flags: LongInt): TTagged;
{ when memory is short }
procedure ClearCompilationCache;

implementation

uses
  v8.compiler, v8.heap, v8.roots, v8.string_;

const
  { more than one page has, and still quickly looked through }
  kMostScripts = 256;

var
  { Those that are not in use are 0. The collector knows about all of them }
  Entries: array[0..kMostScripts - 1] of TTagged;
  Count: LongInt;
  { of all texts }
  Used: Int64;
  IsRegistered: Boolean;

{ the script that a function belongs to }
function ScriptOf(Shared: TTagged): PScript; inline;
begin
  Result := At(PSharedFunctionInfo(At(Shared)).Script);
end;

{ Two scripts with the same text may differ in what they see as their address, and by it in what they import. }
function Fits(Entry, Source, Name: TTagged; Flags: LongInt): Boolean;
var
  S: PScript;
begin
  S := ScriptOf(Entry);
  Result := (StringLength(S.Source) = StringLength(Source)) and (SmiValue(S.Flags) = Flags) and
    StringEquals(S.Name, Name) and StringEquals(S.Source, Source);
end;

procedure RemoveLast;
begin
  Dec(Count);
  Dec(Used, StringLength(ScriptOf(Entries[Count]).Source));
  Entries[Count] := 0;
end;

procedure ClearCompilationCache;
begin
  while Count > 0 do
    RemoveLast;
end;

{ Compiled becomes the first in the list. From is where it is now, or where there is room for it }
procedure PutFirst(Compiled: TTagged; From: LongInt);
begin
  Move(Entries[0], Entries[1], From * SizeOf(TTagged));
  Entries[0] := Compiled;
end;

function CompiledScript(Source, Name: TTagged; Flags: LongInt): TTagged;
var
  I, Size: LongInt;
begin
  if not IsRegistered then
  begin
    IsRegistered := True;
    RegisterRoots(@Entries[0], kMostScripts);
  end;
  for I := 0 to Count - 1 do
    if Fits(Entries[I], Source, Name, Flags) then
    begin
      Result := Entries[I];
      PutFirst(Result, I);
      Exit;
    end;
  Result := CompileScript(NewScript(Source, Name, Flags));
  { Tests change AllIsStrict from one script to the next. A script without text is as quickly compiled as found, and a
    very large one would push out all others. }
  Size := StringLength(Source);
  if (Result = 0) or AllIsStrict or (Size = 0) or (Size > CompilationCacheLimit div 2) then
    Exit;
  while (Count = kMostScripts) or (Count > 0) and (Used + Size > CompilationCacheLimit) do
    RemoveLast;
  PutFirst(Result, Count);
  Inc(Count);
  Inc(Used, Size);
end;

end.
