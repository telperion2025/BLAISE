{ v8.source_text_module - modules: finding what they import, running them in order, and import(). After Chromium 150's
  v8/src/objects/module.cc, source-text-module.cc, synthetic-module.cc, v8/src/runtime/runtime-module.cc and parts of
  v8/src/execution/isolate.cc. Copyright 2017 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/v8.txt.
  What is different here: what fails throws, and the modules that wait on the way are a chain. A module that is made
  from a value, as from JSON, can only have that as its export default. The import phases source and defer are left
  out. }
unit v8.source_text_module;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ the order of evaluation: 0 before it begins, 1 once it is over, or a number that says when it began }
const
  kNotAsyncEvaluated = 0;
  kAsyncEvaluateDidFinish = 1;
  kFirstAsyncEvaluationOrdinal = 2;

{ --- what the browser or the shell has to do. Attributes is a list with names and values in turn --- }

var
  { the module that another one means by a name. It throws if there is none }
  ResolveModule: function(Module, Specifier, Attributes: TTagged): TTagged;
  { import(). Referrer is the name of the script. A promise }
  ImportModuleDynamically: function(Referrer, Specifier, Attributes: TTagged): TTagged;
  { puts into import.meta what belongs there }
  InitializeImportMeta: procedure(Module, Meta: TTagged);

function ModuleOf(V: TTagged): PModule; inline;
{ compiles it. It throws SyntaxErrors }
function NewSourceTextModule(Source, Name: TTagged): TTagged;
{ one with a value that is known already, such as JSON }
function NewSyntheticModule(Name, DefaultValue: TTagged): TTagged;
{ what it asks for: a list of [Specifier, phase, Attributes, position] }
function ModuleRequests(Module: TTagged): PFixedArray;

{ It and all that it imports find each other. It throws, and may then be tried again }
procedure InstantiateModule(Module: TTagged);
{ runs it, after all that it imports. A promise }
function EvaluateModule(Module: TTagged): TTagged;
{ the object that import * as name gives. There is one for each module }
function ModuleNamespace(Module: TTagged): TTagged;
{ whether it or one that it needs has an await outside of functions }
function IsGraphAsync(Module: TTagged): Boolean;
{ one that waits for something other than modules, or 0. Then nothing goes on }
function StalledModule(Module: TTagged): TTagged;
{ the error that tells where it waits }
function StalledModuleError(Module: TTagged): TTagged;

{ registers what the bytecode calls. Once, at the start }
procedure InitializeModules;

implementation

uses
  v8.compilation_cache, v8.compiler, v8.contexts, v8.dictionary, v8.execution, v8.frames, v8.globals, v8.interpreter,
    v8.isolate,
  v8.js_objects, v8.message_template, v8.messages, v8.object_, v8.promise, v8.roots, v8.runtime, v8.runtime_functions,
  v8.runtime_scopes, v8.scope_info, v8.string_;

const
  { places in a request }
  kRequestSpecifier = 0;
  kRequestAttributes = 2;

var
  { the number of ContinueModule }
  ExecuteReaction: LongInt;
  NextOrdinal: LongInt = kFirstAsyncEvaluationOrdinal;

function ModuleOf(V: TTagged): PModule;
begin
  Result := At(V);
end;

function IsSourceText(V: TTagged): Boolean; inline;
begin
  Result := MapOf(V).InstanceType = TInstanceType.SOURCE_TEXT_MODULE;
end;

{ one of the five lists of what the parser found }
function InfoList(Module: TTagged; Which: LongInt): PFixedArray;
begin
  Result := FixedArray(FixedArray(ScopeInfoOf(Shared(ModuleOf(Module).Shared_).ScopeInfo).ModuleInfo).Items[Which]);
end;

function ModuleRequests(Module: TTagged): PFixedArray;
begin
  if IsSourceText(Module) then
    Result := InfoList(Module, kModuleRequests)
  else
    Result := FixedArray(EmptyFixedArray);
end;

{ a variable that several modules can share }
function NewCell: TTagged;
begin
  Result := NewStruct(TInstanceType.CELL);
  PFeedbackCell(At(Result)).Value := UndefinedValue;
end;

function HasTopLevelAwait(M: PModule): Boolean; inline;
begin
  Result := TFunctionKind(Shared(M.Shared_).Kind) = TFunctionKind.kModuleWithTopLevelAwait;
end;

function IsAsyncEvaluating(M: PModule): Boolean; inline;
begin
  { it has begun and is not over, because of an await somewhere }
  Result := M.AsyncEvaluationOrdinal >= kFirstAsyncEvaluationOrdinal;
end;

{ --- new ones --- }

{ as it was before linking }
procedure ResetModule(Module: TTagged);
var
  M: PModule;
  List: PFixedArray;
  Count, I: LongInt;
begin
  M := ModuleOf(Module);
  { it is filled during linking }
  M.ExportTable := NewDictionary(TInstanceType.NAME_DICTIONARY, 4);
  M.Status := TModuleStatus.kUnlinked;
  M.DfsIndex := -1;
  M.DfsAncestorIndex := -1;
  M.Below := 0;
  if not IsSourceText(Module) then
    Exit;
  M.Code := 0;
  { the numbers of the cells begin with 1, so the largest one is the count }
  Count := 0;
  List := InfoList(Module, kModuleRegularExports);
  for I := 0 to List.Length - 1 do
    if SmiValue(FixedArray(List.Items[I]).Items[kEntryCellIndex]) > Count then
      Count := SmiValue(FixedArray(List.Items[I]).Items[kEntryCellIndex]);
  { cells for its own variables, for those it imports, and the modules it needs }
  M.RegularExports := NewFixedArray(Count);
  M.RegularImports := NewFixedArray(InfoList(Module, kModuleRegularImports).Length);
  M.Requested := NewFixedArray(InfoList(Module, kModuleRequests).Length);
end;

function NewSourceTextModule(Source, Name: TTagged): TTagged;
var
  Compiled: TTagged;
begin
  { the parser already finds what it imports and exports }
  Compiled := CompiledScript(Source, Name, kScriptIsModule);
  Result := NewStruct(TInstanceType.SOURCE_TEXT_MODULE);
  ModuleOf(Result).Name := Name;
  ModuleOf(Result).Shared_ := Compiled;
  { the modules that wait for this one }
  ModuleOf(Result).AsyncParents := NewArray([]);
  ResetModule(Result);
end;

function NewSyntheticModule(Name, DefaultValue: TTagged): TTagged;
begin
  Result := NewStruct(TInstanceType.SYNTHETIC_MODULE);
  ModuleOf(Result).Name := Name;
  ModuleOf(Result).DefaultValue := DefaultValue;
  ResetModule(Result);
end;

{ --- where an export is --- }

{ a CELL, or an entry, or 0 }
function LookUpExport(Module, Name: TTagged): TTagged;
var
  Entry: LongInt;
begin
  Entry := FindName(ModuleOf(Module).ExportTable, Name);
  if Entry < 0 then
    Result := 0
  else
    Result := FixedArray(ModuleOf(Module).ExportTable).Items[Entry + kEntryValue];
end;

procedure PutExport(Module, Name, Value: TTagged);
var
  Entry: LongInt;
begin
  Entry := FindName(ModuleOf(Module).ExportTable, Name);
  { a new name, or one that gets its cell now }
  if Entry < 0 then
    ModuleOf(Module).ExportTable := AddName(ModuleOf(Module).ExportTable, Name, Value, 0)
  else
    FixedArray(ModuleOf(Module).ExportTable).Items[Entry + kEntryValue] := Value;
end;

function NamespaceCell(Module: TTagged): TTagged;
begin
  Result := ModuleOf(Module).Namespace;
  { the cell is there before the object, as others may need it earlier }
  if Result <> 0 then
    Exit;
  Result := NewCell;
  ModuleOf(Module).Namespace := Result;
end;

{ Once there is a namespace nothing is added }
function AreExportsFinal(Module: TTagged): Boolean;
var
  Cell: TTagged;
begin
  Cell := ModuleOf(Module).Namespace;
  Result := (Cell <> 0) and (PFeedbackCell(At(Cell)).Value <> UndefinedValue);
end;

type
  { what goes to where an error is, and where we have been }
  TResolving = record
    Script: TTagged;
    { the place of the import or export in the text, for the message }
    Start, Stop: LongInt;
    { an array of modules and names in turn }
    Seen: TTagged;
  end;

procedure StartAt(out R: TResolving; Module, Entry: TTagged);
begin
  R.Script := Shared(ModuleOf(Module).Shared_).Script;
  R.Start := SmiValue(FixedArray(Entry).Items[kEntryStart]);
  R.Stop := SmiValue(FixedArray(Entry).Items[kEntryStop]);
  R.Seen := NewArray([]);
end;

{ the same way, but errors are at another place }
function MoveTo(const R: TResolving; Module, Entry: TTagged): TResolving;
begin
  Result := R;
  Result.Script := Shared(ModuleOf(Module).Shared_).Script;
  Result.Start := SmiValue(FixedArray(Entry).Items[kEntryStart]);
  Result.Stop := SmiValue(FixedArray(Entry).Items[kEntryStop]);
end;

{ False if it was there }
function MarkAsSeen(const R: TResolving; Module, Name: TTagged): Boolean;
var
  I: LongInt;
  Items: PFixedArray;
begin
  Items := FixedArray(JSObject(R.Seen).Elements);
  { modules and names are stored in turn }
  I := 0;
  while I < LongInt(ArrayLength(R.Seen)) do
  { the same question a second time means that they go in a circle }
  begin
    if (Items.Items[I] = Module) and (Items.Items[I + 1] = Name) then
      Exit(False);
    Inc(I, 2);
  end;
  ArrayPush(R.Seen, Module);
  ArrayPush(R.Seen, Name);
  Result := True;
end;

procedure ThrowUnresolvable(const R: TResolving; Template: TMessageTemplate; A, B: TTagged);
begin
  { the message points to the line with the import }
  ThrowSyntaxErrorAt(R.Script, R.Start, R.Stop, Template, A, B, kNoArgument);
end;

{ These give a CELL, or 0 if there is none and nothing has to be found }
function ResolveExport(Module, Specifier, Name: TTagged; const R: TResolving; MustResolve: Boolean): TTagged; forward;

{ Name is undefined for the namespace }
function ResolveImport(Module, Name: TTagged; Request: LongInt; const R: TResolving; MustResolve: Boolean): TTagged;
var
  Requested: TTagged;
begin
  { the module was found before }
  Requested := FixedArray(ModuleOf(Module).Requested).Items[Request];
  if Name = UndefinedValue then
    Exit(NamespaceCell(Requested));
  Result := ResolveExport(Requested, FixedArray(ModuleRequests(Module).Items[Request]).Items[kRequestSpecifier], Name,
    R, MustResolve);
end;

function ResolveWithStarExports(Module, Specifier, Name: TTagged; const R: TResolving; MustResolve: Boolean): TTagged;
var
  List: PFixedArray;
  I: LongInt;
  Entry, Cell: TTagged;
begin
  Result := 0;
  { export * leaves out the default export }
  if Name <> Str[sDefault] then
  begin
    { if more than one of them gives the name it has to be the same variable }
    List := InfoList(Module, kModuleSpecialExports);
    for I := 0 to List.Length - 1 do
    begin
      Entry := List.Items[I];
      { one with a name is no export * }
      if FixedArray(Entry).Items[kEntryExportName] <> UndefinedValue then
        Continue;
      Cell := ResolveImport(Module, Name, SmiValue(FixedArray(Entry).Items[kEntryModuleRequest]),
        { it is no error if this one does not have the name }
        MoveTo(R, Module, Entry), False);
      if Cell = 0 then
        Continue;
      if Result = 0 then
        Result := Cell;
      { two modules give different variables under the same name }
      if Result <> Cell then
        ThrowUnresolvable(R, TMessageTemplate.kAmbiguousExport, Specifier, Name);
    end;
    if Result <> 0 then
    begin
      { it is remembered, so that it is found at once the next time }
      if ModuleOf(Module).Status <= TModuleStatus.kLinking then
        PutExport(Module, Name, Result);
      Exit;
    end;
  end;
  if MustResolve then
    ThrowUnresolvable(R, TMessageTemplate.kUnresolvableExport, Specifier, Name);
end;

function ResolveExport(Module, Specifier, Name: TTagged; const R: TResolving; MustResolve: Boolean): TTagged;
begin
  { a long chain of modules must not use up the stack }
  CheckStack;
  Result := LookUpExport(Module, Name);
  { it was resolved before }
  if (Result <> 0) and (TypeOf(Result) = TInstanceType.CELL) then
    Exit;
  if not IsSourceText(Module) then
  begin
    if MustResolve then
      ThrowUnresolvable(R, TMessageTemplate.kUnresolvableExport, Specifier, Name);
    Exit(0);
  end;
  if not MarkAsSeen(R, Module, Name) then
  begin
    if MustResolve then
      ThrowUnresolvable(R, TMessageTemplate.kCyclicModuleDependency, Name, Specifier);
    Exit(0);
  end;
  { it has no such export itself, so look at those with export * }
  if Result = 0 then
    Exit(ResolveWithStarExports(Module, Specifier, Name, R, MustResolve));
  { it comes from another module }
  Result := ResolveImport(Module, FixedArray(Result).Items[kEntryImportName],
    SmiValue(FixedArray(Result).Items[kEntryModuleRequest]), MoveTo(R, Module, Result), MustResolve);
  if Result <> 0 then
    PutExport(Module, Name, Result);
end;

{ --- linking --- }

{ the first step of linking: load all, and make the cells }
procedure PrepareInstantiate(Module: TTagged);
var
  M: PModule;
  List: PFixedArray;
  I, Index: LongInt;
  Entry, Request, Cell: TTagged;
begin
  M := ModuleOf(Module);
  { it was here before. This also ends a circle }
  if M.Status >= TModuleStatus.kPreLinking then
    Exit;
  M.Status := TModuleStatus.kPreLinking;
  CheckStack;
  { this kind has only the default export }
  if not IsSourceText(Module) then
  begin
    PutExport(Module, Str[sDefault], NewCell);
    Exit;
  end;
  List := InfoList(Module, kModuleRequests);
  for I := 0 to List.Length - 1 do
  begin
    Request := List.Items[I];
    { the browser or the shell finds the module }
    FixedArray(M.Requested).Items[I] := ResolveModule(Module, FixedArray(Request).Items[kRequestSpecifier],
      FixedArray(Request).Items[kRequestAttributes]);
  end;
  { the same for all of them }
  for I := 0 to List.Length - 1 do
    PrepareInstantiate(FixedArray(M.Requested).Items[I]);
  { its own variables }
  List := InfoList(Module, kModuleRegularExports);
  for I := 0 to List.Length - 1 do
  begin
    Entry := List.Items[I];
    Index := SmiValue(FixedArray(Entry).Items[kEntryCellIndex]) - 1;
    Cell := FixedArray(M.RegularExports).Items[Index];
    { one variable may be exported under several names, and has one cell }
    if Cell = UndefinedValue then
    begin
      Cell := NewCell;
      FixedArray(M.RegularExports).Items[Index] := Cell;
    end;
    PutExport(Module, FixedArray(Entry).Items[kEntryExportName], Cell);
  end;
  { those of others: for now only where to look }
  List := InfoList(Module, kModuleSpecialExports);
  for I := 0 to List.Length - 1 do
  begin
    Entry := List.Items[I];
    { export * has no name, and comes later }
    if FixedArray(Entry).Items[kEntryExportName] <> UndefinedValue then
      PutExport(Module, FixedArray(Entry).Items[kEntryExportName], Entry);
  end;
end;

{ makes its functions and variables, and stops before the first statement }
procedure RunInitializationCode(Module: TTagged);
var
  M: PModule;
  Context: TTagged;
begin
  M := ModuleOf(Module);
  { the code of a module is a generator. The first call stops before its body }
  Context := NewContext(TInstanceType.MODULE_CONTEXT, Shared(M.Shared_).ScopeInfo, CurrentNativeContext);
  FixedArray(Context).Items[kContextExtension] := Module;
  M.Code := Call(NewFunction(M.Shared_, Context, 0), UndefinedValue);
end;

{ of modules that import each other the first one takes all of them off the chain }
procedure TransitionComponent(Module: TTagged; var Stack: TTagged; NewStatus: TModuleStatus);
var
  M: PModule;
  Other: TTagged;
begin
  { others in the circle are left for the first one of it }
  if ModuleOf(Module).DfsAncestorIndex <> ModuleOf(Module).DfsIndex then
    Exit;
  if NewStatus = TModuleStatus.kLinked then
  begin
    { any of them may throw, and then none is linked }
    Other := Stack;
    RunInitializationCode(Other);
    while Other <> Module do
    begin
      Other := ModuleOf(Other).Below;
      RunInitializationCode(Other);
    end;
  end;
  { take them off down to the first of the circle }
  repeat
    Other := Stack;
    M := ModuleOf(Other);
    Stack := M.Below;
    M.Below := 0;
    if NewStatus = TModuleStatus.kLinked then
      M.Status := NewStatus
    else
    begin
      { all of a circle settle the promise of its first module }
      M.CycleRoot := Module;
      if IsAsyncEvaluating(M) then
        M.Status := TModuleStatus.kEvaluatingAsync
      else
        M.Status := TModuleStatus.kEvaluated;
    end;
  until Other = Module;
end;

{ the second step: every import finds its cell. This finds circles too, with the algorithm of Tarjan }
procedure FinishInstantiate(Module: TTagged; var Stack: TTagged; var DfsIndex: LongInt);
var
  M, Requested: PModule;
  List: PFixedArray;
  I: LongInt;
  Entry: TTagged;
  R: TResolving;
begin
  M := ModuleOf(Module);
  if M.Status >= TModuleStatus.kLinking then
    Exit;
  CheckStack;
  if not IsSourceText(Module) then
  begin
    M.Status := TModuleStatus.kLinked;
    Exit;
  end;
  M.Status := TModuleStatus.kLinking;
  { the number in the order of visiting, and the smallest number that can be reached from here }
  M.DfsIndex := DfsIndex;
  M.DfsAncestorIndex := DfsIndex;
  { the modules on the way are a chain through Below }
  M.Below := Stack;
  Stack := Module;
  Inc(DfsIndex);
  for I := 0 to FixedArray(M.Requested).Length - 1 do
  begin
    FinishInstantiate(FixedArray(M.Requested).Items[I], Stack, DfsIndex);
    Requested := ModuleOf(FixedArray(M.Requested).Items[I]);
    { it is still on the way, so both are in one circle }
    if (Requested.Status = TModuleStatus.kLinking) and (Requested.DfsAncestorIndex < M.DfsAncestorIndex) then
      M.DfsAncestorIndex := Requested.DfsAncestorIndex;
  end;
  List := InfoList(Module, kModuleRegularImports);
  for I := 0 to List.Length - 1 do
  begin
    Entry := List.Items[I];
    { an import that finds nothing is an error }
    StartAt(R, Module, Entry);
    { the numbers of imports are negative }
    FixedArray(M.RegularImports).Items[-SmiValue(FixedArray(Entry).Items[kEntryCellIndex]) - 1] :=
      ResolveImport(Module, FixedArray(Entry).Items[kEntryImportName],
      SmiValue(FixedArray(Entry).Items[kEntryModuleRequest]), R, True);
  end;
  List := InfoList(Module, kModuleSpecialExports);
  for I := 0 to List.Length - 1 do
  begin
    Entry := List.Items[I];
    if FixedArray(Entry).Items[kEntryExportName] = UndefinedValue then
      Continue;
    { names that are passed on have to exist as well }
    StartAt(R, Module, Entry);
    ResolveExport(Module, UndefinedValue, FixedArray(Entry).Items[kEntryExportName], R, True);
  end;
  TransitionComponent(Module, Stack, TModuleStatus.kLinked);
end;

{ back to where it began }
procedure ResetGraph(Module: TTagged);
var
  Requested: TTagged;
  I: LongInt;
begin
  { those that are linked already stay as they are }
  if not (ModuleOf(Module).Status in [TModuleStatus.kPreLinking, TModuleStatus.kLinking]) then
    Exit;
  { remember them, because resetting takes the list away }
  Requested := ModuleOf(Module).Requested;
  ResetModule(Module);
  if not IsSourceText(Module) then
    Exit;
  for I := 0 to FixedArray(Requested).Length - 1 do
    if FixedArray(Requested).Items[I] <> UndefinedValue then
      ResetGraph(FixedArray(Requested).Items[I]);
end;

procedure InstantiateModule(Module: TTagged);
var
  Stack: TTagged;
  DfsIndex: LongInt;

  procedure Link;
  begin
    PrepareInstantiate(Module);
    FinishInstantiate(Module, Stack, DfsIndex);
  end;

begin
  Stack := 0;
  DfsIndex := 0;
  { if anything fails, everything that was begun is undone }
  if TryRun(Link) then
    Exit;
  ResetGraph(Module);
  Rethrow;
end;

{ --- running --- }

procedure InnerEvaluate(Module: TTagged; var Stack: TTagged; var DfsIndex: LongInt); forward;

{ the same error is thrown again for each later attempt }
procedure RecordError(M: PModule; Error: TTagged);
begin
  M.Status := TModuleStatus.kErrored;
  M.Code := 0;
  M.Exception := Error;
end;

{ one without an await }
procedure ExecuteModule(Module: TTagged);
begin
  { the generator goes on from where it stopped }
  ResumeGenerator(ModuleOf(Module).Code, UndefinedValue, 0);
end;

procedure ExecuteAsyncModule(Module: TTagged);
var
  Promise: TTagged;
begin
  { the promise is settled when the code reaches its end }
  Promise := NewPromise;
  Await(Promise, ExecuteReaction, Module);
  PJSGeneratorObject(At(ModuleOf(Module).Code)).PromiseOrQueue := Promise;
  ExecuteModule(Module);
end;

function EvaluateSynthetic(Module: TTagged): TTagged;
var
  Cell: TTagged;
begin
  Result := NewPromise;
  ModuleOf(Module).Promise := Result;
  Cell := LookUpExport(Module, Str[sDefault]);
  { the value was known all along, and only has to go into its cell }
  PFeedbackCell(At(Cell)).Value := ModuleOf(Module).DefaultValue;
  ModuleOf(Module).Status := TModuleStatus.kEvaluated;
  FulfillPromise(Result, UndefinedValue);
end;

function EvaluateModule(Module: TTagged): TTagged;
var
  M: PModule;
  Stack, Error: TTagged;
  DfsIndex: LongInt;

  procedure Run;
  begin
    InnerEvaluate(Module, Stack, DfsIndex);
  end;

begin
  M := ModuleOf(Module);
  { it failed before }
  if M.Status = TModuleStatus.kErrored then
  begin
    if M.Promise <> 0 then
      Exit(M.Promise);
    Result := NewPromise;
    RejectPromise(Result, M.Exception);
    Exit;
  end;
  { it has run, and the first of its circle has the promise }
  if (M.Status >= TModuleStatus.kEvaluatingAsync) and IsSourceText(Module) then
  begin
    Module := M.CycleRoot;
    M := ModuleOf(Module);
  end;
  { import() may ask several times and gets the same promise }
  if M.Promise <> 0 then
    Exit(M.Promise);
  if not IsSourceText(Module) then
    Exit(EvaluateSynthetic(Module));
  Stack := 0;
  DfsIndex := 0;
  Result := NewPromise;
  M.Promise := Result;
  if TryRun(Run) then
  begin
    { all is done, unless some module waits. Then the promise is settled later }
    if not IsAsyncEvaluating(M) then
      FulfillPromise(Result, UndefinedValue);
    Exit;
  end;
  Error := CaughtException;
  RecordError(M, Error);
  { those that were on the way have failed too }
  while Stack <> 0 do
  begin
    RecordError(ModuleOf(Stack), Error);
    Stack := ModuleOf(Stack).Below;
  end;
  if IsTerminating then
    Rethrow;
  RejectPromise(Result, Error);
end;

{ runs what it needs first, in the order in which it is written }
procedure InnerEvaluate(Module: TTagged; var Stack: TTagged; var DfsIndex: LongInt);
var
  M, R: PModule;
  Requested: PFixedArray;
  Other: TTagged;
  I, J: LongInt;
  IsRepeated: Boolean;
begin
  CheckStack;
  M := ModuleOf(Module);
  { it has run, or it is on the way }
  if M.Status in [TModuleStatus.kEvaluating..TModuleStatus.kEvaluated] then
    Exit;
  if M.Status = TModuleStatus.kErrored then
    Throw(M.Exception);
  M.Status := TModuleStatus.kEvaluating;
  M.DfsIndex := DfsIndex;
  M.DfsAncestorIndex := DfsIndex;
  M.PendingAsyncDependencies := 0;
  Inc(DfsIndex);
  M.Below := Stack;
  Stack := Module;
  Requested := FixedArray(M.Requested);
  for I := 0 to Requested.Length - 1 do
  { the same module may be imported in several lines }
  begin
    Other := Requested.Items[I];
    IsRepeated := False;
    for J := 0 to I - 1 do
      IsRepeated := IsRepeated or (Requested.Items[J] = Other);
    if IsRepeated then
      Continue;
    if not IsSourceText(Other) then
    begin
      EvaluateModule(Other);
      Continue;
    end;
    InnerEvaluate(Other, Stack, DfsIndex);
    R := ModuleOf(Other);
    { a circle: it is not finished, and does not have to be }
    if R.Status = TModuleStatus.kEvaluating then
    begin
      if R.DfsAncestorIndex < M.DfsAncestorIndex then
        M.DfsAncestorIndex := R.DfsAncestorIndex;
    end
    else
    begin
      { in a circle the first module stands for all }
      Other := R.CycleRoot;
      R := ModuleOf(Other);
      if R.Status = TModuleStatus.kErrored then
        Throw(R.Exception);
    end;
    { this one has to wait for it }
    if IsAsyncEvaluating(R) then
    begin
      Inc(M.PendingAsyncDependencies);
      ArrayPush(R.AsyncParents, Module);
    end;
  end;
  { the number tells the order in which waiting modules go on }
  if (M.PendingAsyncDependencies > 0) or HasTopLevelAwait(M) then
  begin
    M.AsyncEvaluationOrdinal := NextOrdinal;
    Inc(NextOrdinal);
    { nothing to wait for: begin at once, and stop at the first await }
    if M.PendingAsyncDependencies = 0 then
      ExecuteAsyncModule(Module);
  end
  else
    ExecuteModule(Module);
  TransitionComponent(Module, Stack, TModuleStatus.kEvaluated);
end;

{ --- when one that waited goes on --- }

{ in List come those that need not wait any more, in the order in which they began to }
procedure GatherAvailableAncestors(Module, List: TTagged);
var
  Next, Index, I: LongInt;
  Parents, Parent: TTagged;
  M: PModule;
  Items: PTagged;

  { those whose parents are still to be looked at }
  Work: TTagged;
begin
  Work := NewArray([Module]);
  Next := 0;
  while Next < LongInt(ArrayLength(Work)) do
  begin
    { ask those that wait for this one }
    Parents := ModuleOf(FixedArray(JSObject(Work).Elements).Items[Next]).AsyncParents;
    Inc(Next);
    for Index := LongInt(ArrayLength(Parents)) - 1 downto 0 do
    begin
      Parent := FixedArray(JSObject(Parents).Elements).Items[Index];
      M := ModuleOf(Parent);
      { it failed, or it does not wait any more }
      if (M.Status = TModuleStatus.kErrored) or (M.PendingAsyncDependencies = 0) or
        (ModuleOf(M.CycleRoot).Status = TModuleStatus.kErrored) then
        Continue;
      Dec(M.PendingAsyncDependencies);
      { it still waits for another one }
      if M.PendingAsyncDependencies > 0 then
        Continue;
      ArrayPush(List, Parent);
      { keep the list sorted by the time at which they began }
      Items := @FixedArray(JSObject(List).Elements).Items[0];
      I := LongInt(ArrayLength(List)) - 1;
      while (I > 0) and (ModuleOf(Items[I - 1]).AsyncEvaluationOrdinal > M.AsyncEvaluationOrdinal) do
      begin
        Items[I] := Items[I - 1];
        Dec(I);
      end;
      Items[I] := Parent;
      { it can run at once, so those that wait for it are looked at too }
      if not HasTopLevelAwait(M) then
        ArrayPush(Work, Parent);
    end;
  end;
end;

procedure AsyncModuleRejected(Module, Error: TTagged);
var
  M: PModule;
  I: LongInt;
begin
  M := ModuleOf(Module);
  { an error that is known already }
  if M.Status = TModuleStatus.kErrored then
    Exit;
  RecordError(M, Error);
  M.AsyncEvaluationOrdinal := kAsyncEvaluateDidFinish;
  if M.Promise <> 0 then
    RejectPromise(M.Promise, Error);
  { all that wait for it fail with the same error }
  for I := 0 to LongInt(ArrayLength(M.AsyncParents)) - 1 do
    AsyncModuleRejected(FixedArray(JSObject(M.AsyncParents).Elements).Items[I], Error);
end;

procedure FinishAsync(M: PModule);
begin
  M.AsyncEvaluationOrdinal := kAsyncEvaluateDidFinish;
  M.Status := TModuleStatus.kEvaluated;
  if M.Promise <> 0 then
    FulfillPromise(M.Promise, UndefinedValue);
end;

procedure AsyncModuleFulfilled(Module: TTagged);
var
  List, Other: TTagged;
  I: LongInt;

  procedure Run;
  begin
    ExecuteModule(Other);
  end;

{ the module has reached its end }
begin
  if ModuleOf(Module).Status = TModuleStatus.kErrored then
    Exit;
  FinishAsync(ModuleOf(Module));
  List := NewArray([]);
  { these have waited for it, and now can go on }
  GatherAvailableAncestors(Module, List);
  for I := 0 to LongInt(ArrayLength(List)) - 1 do
  begin
    Other := FixedArray(JSObject(List).Elements).Items[I];
    if ModuleOf(Other).Status = TModuleStatus.kErrored then
      Continue;
    if HasTopLevelAwait(ModuleOf(Other)) then
      ExecuteAsyncModule(Other)
    { one without an await runs to its end right here }
    else if TryRun(Run) then
      FinishAsync(ModuleOf(Other))
    else if IsTerminating then
      Rethrow
    else
      AsyncModuleRejected(Other, CaughtException);
  end;
end;

{ called when the promise of an async module is settled }
procedure ContinueModule(Target, Value: TTagged; IsRejected: Boolean);
begin
  if IsRejected then
    AsyncModuleRejected(Target, Value)
  else
    AsyncModuleFulfilled(Target);
end;

{ --- namespaces --- }

{ adds what comes from export *. Seen is an array of modules }
procedure FetchStarExports(Module, Seen: TTagged);
var
  List, Theirs: PFixedArray;
  I, Index, Known: LongInt;
  Entry, Requested, More, Name, Cell: TTagged;
begin
  { there is a namespace, and nothing can change any more }
  if AreExportsFinal(Module) then
    Exit;
  CheckStack;
  { it is on the way already }
  for I := 0 to LongInt(ArrayLength(Seen)) - 1 do
    if FixedArray(JSObject(Seen).Elements).Items[I] = Module then
      Exit;
  ArrayPush(Seen, Module);
  { names with their CELLs, or with undefined if they are not all the same }
  More := NewDictionary(TInstanceType.NAME_DICTIONARY, 4);
  List := InfoList(Module, kModuleSpecialExports);
  for I := 0 to List.Length - 1 do
  begin
    Entry := List.Items[I];
    if FixedArray(Entry).Items[kEntryExportName] <> UndefinedValue then
      Continue;
    Requested := FixedArray(ModuleOf(Module).Requested).Items[
      SmiValue(FixedArray(Entry).Items[kEntryModuleRequest])];
    { it may have some with export * itself }
    if IsSourceText(Requested) then
      FetchStarExports(Requested, Seen);
    Theirs := FixedArray(ModuleOf(Requested).ExportTable);
    Index := kDictionaryHeader;
    { all names in the table of that module }
    while Index < Theirs.Length do
    begin
      Name := Theirs.Items[Index];
      Cell := Theirs.Items[Index + kEntryValue];
      Inc(Index, kDictionaryEntrySize);
      { free places, the default export, and names that this module has itself }
      if (Name and 1 = 0) or (Name = Str[sDefault]) or
        (LookUpExport(Module, Name) <> 0) then
        Continue;
      Known := FindName(More, Name);
      if Known < 0 then
        More := AddName(More, Name, Cell, 0)
      { two different variables: the name belongs to neither }
      else if FixedArray(More).Items[Known + kEntryValue] <> Cell then
        FixedArray(More).Items[Known + kEntryValue] := UndefinedValue;
    end;
  end;
  { now the names that were clear become exports }
  Index := kDictionaryHeader;
  while Index < FixedArray(More).Length do
  begin
    Name := FixedArray(More).Items[Index];
    Cell := FixedArray(More).Items[Index + kEntryValue];
    Inc(Index, kDictionaryEntrySize);
    if (Name and 1 <> 0) and (Cell <> UndefinedValue) then
      PutExport(Module, Name, Cell);
  end;
end;

{ of a dictionary: numbers first, and then as they compare }
function SortedNames(Dictionary: TTagged): TTagged;
var
  D: PFixedArray;
  Index, Count: LongInt;
  List: TTagged;

  { numbers before names, as in all lists of properties }
  function IsBefore(A, B: TTagged): Boolean;
  var
    KeyA, KeyB: TPropertyKey;
  begin
    KeyA := ToPropertyKey(A);
    KeyB := ToPropertyKey(B);
    if (KeyA.Name = 0) and (KeyB.Name = 0) then
      Exit(KeyA.Index < KeyB.Index);
    if (KeyA.Name = 0) or (KeyB.Name = 0) then
      Exit(KeyA.Name = 0);
    Result := CompareStrings(A, B) < 0;
  end;

  { quicksort. The second part is done in the loop }
  procedure Sort(First, Last: LongInt);
  var
    I, J: LongInt;
    Middle, V: TTagged;
    N: PTagged;
  begin
    N := @FixedArray(List).Items[0];
    while First < Last do
    begin
      I := First;
      J := Last;
      Middle := N[(First + Last) div 2];
      repeat
        while IsBefore(N[I], Middle) do
          Inc(I);
        while IsBefore(Middle, N[J]) do
          Dec(J);
        if I <= J then
        begin
          V := N[I];
          N[I] := N[J];
          N[J] := V;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      Sort(First, J);
      First := I;
    end;
  end;

begin
  { take the names from the table, and then sort them }
  D := FixedArray(Dictionary);
  List := NewFixedArray(DictionaryCount(Dictionary));
  Count := 0;
  Index := kDictionaryHeader;
  while Index < D.Length do
  begin
    if D.Items[Index] and 1 <> 0 then
    begin
      FixedArray(List).Items[Count] := D.Items[Index];
      Inc(Count);
    end;
    Inc(Index, kDictionaryEntrySize);
  end;
  Sort(0, Count - 1);
  Result := List;
end;

function ModuleNamespace(Module: TTagged): TTagged;
var
  Cell: TTagged;
  N: PJSModuleNamespace;
begin
  { there is only one for each module, so ask the cell first }
  Cell := NamespaceCell(Module);
  Result := PFeedbackCell(At(Cell)).Value;
  if Result <> UndefinedValue then
    Exit;
  if IsSourceText(Module) then
    FetchStarExports(Module, NewArray([]));
  Result := NewJSObjectFromMap(Native(TNativeSlot.sModuleNamespaceMap));
  { the names are sorted, as scripts see them in this order }
  N := At(Result);
  N.Module := Module;
  N.ExportTable := ModuleOf(Module).ExportTable;
  N.Names := SortedNames(N.ExportTable);
  N.ToStringTag := AsciiString('Module');
  PFeedbackCell(At(Cell)).Value := Result;
end;

{ --- others --- }

{ asks Module and all that it needs, each once, until Found is not 0. If AsksForStalled it looks for one that waits,
  and else for one with an await }
function SearchGraph(Module: TTagged; AsksForStalled: Boolean): TTagged;
var
  Work, Current, Other: TTagged;
  M: PModule;
  Next, I, J: LongInt;
  IsKnown: Boolean;
begin
  { the list grows while it is read, and nothing is in it twice }
  Work := NewArray([Module]);
  Next := 0;
  while Next < LongInt(ArrayLength(Work)) do
  begin
    Current := FixedArray(JSObject(Work).Elements).Items[Next];
    Inc(Next);
    if not IsSourceText(Current) then
      Continue;
    M := ModuleOf(Current);
    if AsksForStalled then
    begin
      { it has begun and waits for no other module }
      if IsAsyncEvaluating(M) and (M.PendingAsyncDependencies = 0) then
        Exit(Current);
    end
    else if HasTopLevelAwait(M) then
      Exit(Current);
    for I := 0 to FixedArray(M.Requested).Length - 1 do
    begin
      Other := FixedArray(M.Requested).Items[I];
      IsKnown := False;
      for J := 0 to LongInt(ArrayLength(Work)) - 1 do
        IsKnown := IsKnown or (FixedArray(JSObject(Work).Elements).Items[J] = Other);
      if not IsKnown then
        ArrayPush(Work, Other);
    end;
  end;
  Result := 0;
end;

function IsGraphAsync(Module: TTagged): Boolean;
begin
  Result := SearchGraph(Module, False) <> 0;
end;

function StalledModule(Module: TTagged): TTagged;
begin
  Result := SearchGraph(Module, True);
end;

function StalledModuleError(Module: TTagged): TTagged;
var
  M: PModule;
  Position: LongInt;
begin
  M := ModuleOf(Module);
  { where the generator stopped }
  Position := PositionOfOffset(M.Shared_, SmiValue(PJSGeneratorObject(At(M.Code)).Input));
  Result := NewError(TErrorKind.kError, TMessageTemplate.kTopLevelAwaitStalled, kNoArgument, kNoArgument, kNoArgument);
  { the place is kept with the error, so that the message can show the line }
  SetOwnProperty(Result, KeyOfName(Sym[yErrorMessageObject]), NewArrayOf([Shared(M.Shared_).Script, Smi(Position),
    Smi(Position + 1)]), kDontEnum);
end;

{ --- what the bytecode asks for --- }

{ in whose code this is }
function CallingModule: TTagged;
begin
  Result := CallerContext;
  { go outwards to the context of the module, which has the module itself }
  while TypeOf(Result) <> TInstanceType.MODULE_CONTEXT do
    Result := FixedArray(Result).Items[kContextPrevious];
  Result := FixedArray(Result).Items[kContextExtension];
end;

{ import * as name }
function GetModuleNamespace(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ModuleNamespace(FixedArray(ModuleOf(CallingModule).Requested).Items[SmiValue(Args[0])]);
end;

{ import.meta, which is made when it is first used }
function GetImportMetaObject(Args: PTagged; Count: LongInt): TTagged;
var
  Module: TTagged;
begin
  Module := CallingModule;
  Result := ModuleOf(Module).ImportMeta;
  if Result <> 0 then
    Exit;
  Result := NewObjectWithPrototype(NullValue);
  if Assigned(InitializeImportMeta) then
    InitializeImportMeta(Module, Result);
  ModuleOf(Module).ImportMeta := Result;
end;

{ from the second argument of import() }
function AttributesFromArgument(Options: TTagged): TTagged;
var
  Attributes, Keys: TTagged;
  I: LongInt;
  AreStrings: Boolean;
begin
  { no attributes }
  Result := EmptyFixedArray;
  if Options = UndefinedValue then
    Exit;
  if not IsReceiver(Options) then
    ThrowTypeError(TMessageTemplate.kNonObjectImportArgument);
  { the attributes are in the property with }
  Attributes := GetProperty(Options, Str[sWith]);
  if Attributes = UndefinedValue then
    Exit;
  if not IsReceiver(Attributes) then
    ThrowTypeError(TMessageTemplate.kNonObjectAttributesOption);
  { all names and values, in turn }
  Keys := OwnPropertyKeys(Attributes, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]);
  Result := NewFixedArray(FixedArray(Keys).Length * 2);
  AreStrings := True;
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    FixedArray(Result).Items[2 * I] := ToString(FixedArray(Keys).Items[I]);
    FixedArray(Result).Items[2 * I + 1] := GetProperty(Attributes, ToPropertyKey(FixedArray(Keys).Items[I]),
      Attributes);
    AreStrings := AreStrings and IsString(FixedArray(Result).Items[2 * I + 1]);
  end;
  { this is checked after all were read, as the specification says }
  if not AreStrings then
    ThrowTypeError(TMessageTemplate.kNonStringImportAttributeValue);
end;

{ the function, the name, the phase, and maybe options }
function DynamicImportCall(Args: PTagged; Count: LongInt): TTagged;
var
  Specifier, Attributes, Script: TTagged;

  { errors from here on reject the promise, and are not thrown }
  procedure Convert;
  begin
    Specifier := ToString(Args[1]);
    Attributes := EmptyFixedArray;
    if Count > 3 then
      Attributes := AttributesFromArgument(Args[3]);
  end;

begin
  { nobody can load modules }
  if not Assigned(ImportModuleDynamically) then
  begin
    Result := NewPromise;
    RejectPromise(Result, NewError(TErrorKind.kError, TMessageTemplate.kUnsupported, kNoArgument, kNoArgument,
      kNoArgument));
    Exit;
  end;
  if not TryRun(Convert) then
  begin
    if IsTerminating then
      Rethrow;
    Result := NewPromise;
    RejectPromise(Result, CaughtException);
    Exit;
  end;
  { of the script that an eval is in }
  Script := Shared(JSFunction(Args[0]).Shared).Script;
  while (SmiValue(PScript(At(Script)).Flags) and kScriptIsEval <> 0) and (PScript(At(Script)).EvalFromShared <> 0) do
    Script := Shared(PScript(At(Script)).EvalFromShared).Script;
  Result := ImportModuleDynamically(PScript(At(Script)).Name, Specifier, Attributes);
end;

procedure InitializeModules;
begin
  ExecuteReaction := RegisterReaction(ContinueModule);
  RuntimeCode[TRuntimeFunctionId.kGetModuleNamespace] := GetModuleNamespace;
  RuntimeCode[TRuntimeFunctionId.kGetImportMetaObject] := GetImportMetaObject;
  RuntimeCode[TRuntimeFunctionId.kInlineGetImportMetaObject] := GetImportMetaObject;
  RuntimeCode[TRuntimeFunctionId.kDynamicImportCall] := DynamicImportCall;
end;

end.
