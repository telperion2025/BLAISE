{ v8.source_text_module_unittest - tests of modules. After Chromium 150's v8/test/unittests/objects/modules-unittest.cc.
  Copyright 2011 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.
  What is different here: the microtasks are run by hand. What is about the phase source, about scripts that are
  stopped, and about import(), which tests/d8_modules.pas does, is left out. }
unit v8.source_text_module_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, v8.bootstrapper, v8.contexts, v8.dictionary, v8.execution, v8.heap, v8.isolate, v8.js_objects,
  v8.messages, v8.object_, v8.objects, v8.promise, v8.roots, v8.source_text_module, v8.string_;

{ more than any test has }
const
  kMaxKnown = 7;

var
  { the modules that Resolve finds. The collector knows them }
  KnownNames: array[0..kMaxKnown] of PAnsiChar;
  KnownModules: array[0..kMaxKnown] of TTagged;
  KnownCount: LongInt;
  AreRootsKnown: Boolean;

{ no module is known at the start of a test }
procedure Reset;
begin
  InitializeV8;
  CreateNativeContext;
  { only once, as the list stays where it is }
  if not AreRootsKnown then
    RegisterRoots(@KnownModules, Length(KnownModules));
  AreRootsKnown := True;
  KnownCount := 0;
end;

{ a mistake in the source would make the test fail }
function Compile(Source: PAnsiChar; Name: PAnsiChar = 'file.js'): TTagged;
var
  Module: TTagged;

  procedure Run;
  begin
    { only read; nothing runs yet }
    Module := NewSourceTextModule(AsciiString(Source), AsciiString(Name));
  end;

begin
  Module := 0;
  EXPECT_TRUE(TryRun(Run), 'it compiles');
  Result := Module;
end;

{ also instead of one that there is }
procedure Know(Name: PAnsiChar; Module: TTagged);
var
  I: LongInt;
begin
  I := 0;
  while (I < KnownCount) and (KnownNames[I] <> Name) do
    Inc(I);
  if I = KnownCount then
    Inc(KnownCount);
  KnownNames[I] := Name;
  KnownModules[I] := Module;
end;

{ stands for the part of a browser that fetches modules }
function Resolve(Module, Specifier, Attributes: TTagged): TTagged;
var
  I: LongInt;
begin
  for I := 0 to KnownCount - 1 do
    if StringEquals(Specifier, AsciiString(KnownNames[I])) then
      Exit(KnownModules[I]);
  { V8's tests throw this word when something is not found }
  Throw(AsciiString('boom'));
  Result := 0;
end;

{ the specifier is the module }
function CompileSpecifier(Module, Specifier, Attributes: TTagged): TTagged;
begin
  { none are given in these tests }
  EXPECT_EQ(0, FixedArray(Attributes).Length, 'no attributes');
  Result := NewSourceTextModule(Specifier, AsciiString('module.js'));
end;

{ finds all that it imports; no if something is missing }
function Instantiate(Module: TTagged): Boolean;

  procedure Run;
  begin
    InstantiateModule(Module);
  end;

begin
  Result := TryRun(Run);
end;

{ and everything that waits. The promise }
function Evaluate(Module: TTagged): TTagged;
var
  Promise: TTagged;

  procedure Run;
  begin
    Promise := EvaluateModule(Module);
  end;

begin
  Promise := 0;
  EXPECT_TRUE(TryRun(Run), 'it does not throw');
  { what waits only goes on now }
  RunMicrotasks;
  Result := Promise;
end;

function IsText(V: TTagged; Text: PAnsiChar): Boolean;
begin
  Result := IsString(V) and StringEquals(V, AsciiString(Text));
end;

function StatusOf(Module: TTagged): TModuleStatus;
begin
  Result := ModuleOf(Module).Status;
end;

function RunJS(Source: PAnsiChar): TTagged;
begin
  Result := RunScript(AsciiString(Source), AsciiString('test.js'));
end;

{ a module has no value of its own }
procedure CheckFulfilled(Promise: TTagged);
begin
  EXPECT_TRUE(PromiseState(Promise) = TPromiseState.kFulfilled, 'the promise is fulfilled');
  EXPECT_TRUE(PromiseResult(Promise) = UndefinedValue, 'with undefined');
end;

{ the module keeps what was thrown, and the promise is told }
procedure CheckBoom(Module, Promise: TTagged);
begin
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kErrored, 'it failed');
  EXPECT_TRUE(IsText(ModuleOf(Module).Exception, 'boom'), 'with what was thrown');
  EXPECT_TRUE(PromiseState(Promise) = TPromiseState.kRejected, 'the promise is rejected');
  EXPECT_TRUE(PromiseResult(Promise) = ModuleOf(Module).Exception, 'with the same');
end;

{ a module that is not there }
procedure ModuleInstantiationFailures1;
var
  Module, Request: TTagged;

  procedure CheckBoomAtLink;
  begin
    EXPECT_FALSE(Instantiate(Module), 'it is not found');
    EXPECT_TRUE(IsText(CaughtException, 'boom'), 'what the hook throws comes out');
    EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kUnlinked, 'as if nothing was tried');
  end;

  { what a module asks for, and where in the source it does so }
  procedure CheckRequest(Index: LongInt; Specifier: PAnsiChar; Position: LongInt);
  begin
    Request := ModuleRequests(Module).Items[Index];
    EXPECT_TRUE(IsText(FixedArray(Request).Items[0], Specifier), Specifier);
    EXPECT_EQ(0, FixedArray(FixedArray(Request).Items[2]).Length, 'attributes');
    EXPECT_EQ(Position, SmiValue(FixedArray(Request).Items[3]), 'position');
  end;

begin
  { the first one is missing already }
  Reset;
  ResolveModule := Resolve;
  Module := Compile('import ''./foo.js'';'#10'export {} from ''./bar.js'';');
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kUnlinked, 'only compiled');
  EXPECT_EQ(2, ModuleRequests(Module).Length, 'requests');
  CheckRequest(0, './foo.js', 7);
  CheckRequest(1, './bar.js', 34);
  CheckBoomAtLink;
  { the module is found, but not what comes after }
  Module := Compile('import ''./dep1.js'';'#10'export {} from ''./bar.js'';');
  Know('./dep1.js', Compile('', 'dep1.js'));
  CheckBoomAtLink;
end;

var
  { how often ResolveWithAttributes was asked for one with an attribute }
  AttributeCount: LongInt;

{ the first import has an empty list, the second has one attribute }
function ResolveWithAttributes(Module, Specifier, Attributes: TTagged): TTagged;
begin
  Result := Resolve(Module, Specifier, Attributes);
  if StringEquals(Specifier, AsciiString('./foo.js')) then
    EXPECT_EQ(0, FixedArray(Attributes).Length, 'none')
  else
  begin
    { one after the other }
    EXPECT_EQ(2, FixedArray(Attributes).Length, 'a name and a value');
    EXPECT_TRUE(IsText(FixedArray(Attributes).Items[0], 'a'), 'name');
    EXPECT_TRUE(IsText(FixedArray(Attributes).Items[1], 'b'), 'value');
    Inc(AttributeCount);
  end;
end;

{ the words after with, which say what kind of file is meant }
procedure ModuleInstantiationWithImportAttributes;
var
  Module: TTagged;
begin
  Reset;
  ResolveModule := ResolveWithAttributes;
  AttributeCount := 0;
  { each one leaves something behind when it runs }
  Know('./foo.js', Compile('Object.expando = 40', 'foo.js'));
  Know('./bar.js', Compile('Object.expando += 2', 'bar.js'));
  Module := Compile('import ''./foo.js'' with { };'#10'export {} from ''./bar.js'' with { a: ''b'' };');
  EXPECT_TRUE(Instantiate(Module), 'all are found');
  EXPECT_EQ(1, AttributeCount, 'the one with an attribute was asked for');
  CheckFulfilled(Evaluate(Module));
  EXPECT_TRUE(RunJS('Object.expando') = Smi(42), 'both have run');
end;

{ what is wrong with one that is imported }
procedure ModuleInstantiationFailures2;
var
  Root, Dep1, Dep2: TTagged;

  { the first stays unlinked, whatever happens to the others }
  procedure Check(IsBoom: Boolean; Status1: TModuleStatus);
  begin
    EXPECT_FALSE(Instantiate(Root), 'it cannot be linked');
    EXPECT_TRUE(IsText(CaughtException, 'boom') = IsBoom, 'what is thrown');
    EXPECT_TRUE(StatusOf(Root) = TModuleStatus.kUnlinked, 'the first is not linked');
    EXPECT_TRUE(StatusOf(Dep1) = Status1, 'nothing is wrong with this one');
    EXPECT_TRUE(StatusOf(Dep2) = TModuleStatus.kUnlinked, 'here it fails');
  end;

begin
  { the second module is missing something in three ways }
  Reset;
  ResolveModule := Resolve;
  Root := Compile('import ''./dep1.js''; import ''./dep2.js''', 'root1.js');
  Dep1 := Compile('export let x = 42', 'dep1.js');
  Know('./dep1.js', Dep1);
  Dep2 := Compile('import {foo} from ''./dep3.js''', 'dep2.js');
  Know('./dep2.js', Dep2);
  Check(True, TModuleStatus.kUnlinked);
  { it wants something from itself that it does not have }
  Dep2 := Compile('import {foo} from ''./dep2.js''', 'dep2.js');
  Know('./dep2.js', Dep2);
  Check(False, TModuleStatus.kLinked);
  { as at the start again, but the first one is linked by now }
  Dep2 := Compile('import {foo} from ''./dep3.js''', 'dep2.js');
  Know('./dep2.js', Dep2);
  Check(True, TModuleStatus.kLinked);
end;

{ what is imported runs first, in the order it stands there }
procedure ModuleEvaluation;
var
  Module: TTagged;
begin
  Reset;
  ResolveModule := CompileSpecifier;
  Module := Compile('import ''Object.expando = 5'';import ''Object.expando *= 2'';');
  EXPECT_TRUE(Instantiate(Module), 'link');
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kLinked, 'linked');
  CheckFulfilled(Evaluate(Module));
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kEvaluated, 'done');
  EXPECT_TRUE(RunJS('Object.expando') = Smi(10), 'in their order');
end;

{ a module that throws, and is asked twice }
procedure ModuleEvaluationError1;
var
  Module: TTagged;
  I: LongInt;
begin
  Reset;
  ResolveModule := CompileSpecifier;
  Module := Compile('Object.x = (Object.x || 0) + 1; throw ''boom'';');
  EXPECT_TRUE(Instantiate(Module), 'link');
  { it runs once }
  for I := 1 to 2 do
  begin
    CheckBoom(Module, Evaluate(Module));
    EXPECT_TRUE(RunJS('Object.x') = Smi(1), 'it has run once');
  end;
end;

{ a module that failed takes those with it that import it }
procedure ModuleEvaluationError2;
var
  Failure, Dependent: TTagged;
begin
  Reset;
  ResolveModule := Resolve;
  Failure := Compile('throw ''boom'';', 'failure.js');
  Know('./failure.js', Failure);
  EXPECT_TRUE(Instantiate(Failure), 'link');
  CheckBoom(Failure, Evaluate(Failure));
  Dependent := Compile('import ''./failure.js''; export const c = 123;', 'dependent.js');
  EXPECT_TRUE(Instantiate(Dependent), 'link');
  EXPECT_TRUE(StatusOf(Dependent) = TModuleStatus.kLinked, 'it is only seen later');
  CheckBoom(Dependent, Evaluate(Dependent));
  { not a copy }
  EXPECT_TRUE(ModuleOf(Dependent).Exception = ModuleOf(Failure).Exception, 'the same');
end;

{ asked twice, it runs once and gives the same answer }
procedure CheckTwice(Source: PAnsiChar);
var
  Module, Promise: TTagged;
begin
  Module := Compile(Source);
  EXPECT_TRUE(Instantiate(Module), Source);
  Promise := Evaluate(Module);
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kEvaluated, Source);
  CheckFulfilled(Promise);
  EXPECT_TRUE(Evaluate(Module) = Promise, 'the same promise');
end;

{ all kinds of exports, and the empty text }
const
  kSources: array[0..15] of PAnsiChar = (
    '', 'var a = 1', 'import ''42''', 'export * from ''42''', 'export {} from ''42''', 'export {}',
    'var a = 1; export {a}', 'export function foo() {}', 'export class C extends null {}', 'export let a = 1',
    'export default 1', 'export default function foo() {}', 'export default function () {}',
    'export default (function () {})', 'export default class C extends null {}',
    'export default (class C extends null {})');

procedure ModuleEvaluationCompletion1;
var
  I: LongInt;
begin
  Reset;
  ResolveModule := CompileSpecifier;
  for I := 0 to High(kSources) do
    CheckTwice(kSources[I]);
  { a loop, which has a value as a script but not as a module }
  CheckTwice('for (var i = 0; i < 5; ++i) {}');
end;

{ with a text in front, which would be the value of a script }
procedure ModuleEvaluationCompletion2;
var
  I: LongInt;
  Source: RawByteString;
begin
  Reset;
  ResolveModule := CompileSpecifier;
  for I := 0 to High(kSources) do
  begin
    Source := '''gaga''; ' + kSources[I];
    CheckTwice(PAnsiChar(Source));
  end;
end;

{ the object behind import * as; before the module runs, some of its names have no value yet }
procedure ModuleNamespace_;
var
  Module, Namespace, Value: TTagged;

  { reads a name, or calls the function behind it }
  function Get(Name: PAnsiChar; IsCalled: Boolean = False): Boolean;

    procedure Run;
    begin
      Value := GetProperty(Namespace, InternalizeAscii(Name));
      if IsCalled then
        Value := Call(Value, UndefinedValue);
    end;

  begin
    Result := TryRun(Run);
  end;

  procedure CheckValue(Name: PAnsiChar; Expected: TTagged; IsCalled: Boolean = False);
  begin
    EXPECT_TRUE(Get(Name, IsCalled) and (Value = Expected), Name);
  end;

  { let and const cannot be read before their line has run }
  procedure CheckReferenceError(Name: PAnsiChar; IsCalled: Boolean = False);
  begin
    EXPECT_FALSE(Get(Name, IsCalled), Name);
    Value := CaughtException;
    EXPECT_TRUE(MapOf(Value).Prototype =
      GetProperty(Native(TNativeSlot.sReferenceErrorFunction), InternalizeAscii('prototype')), 'a ReferenceError');
  end;

begin
  Reset;
  ResolveModule := CompileSpecifier;
  Module := Compile('import {a, b} from ''export var a = 1; export let b = 2'';' +
    'export function geta() {return a};export function getb() {return b};' +
    'export let radio = 3;export var gaga = 4;');
  EXPECT_TRUE(Instantiate(Module), 'link');
  Namespace := ModuleNamespace(Module);
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kLinked, 'this does not run it');
  { b belongs to a module that has not run, but the names there are not exported by this one }
  CheckValue('a', UndefinedValue);
  CheckValue('b', UndefinedValue);
  { functions work before the module runs, var is undefined and let throws }
  CheckValue('geta', UndefinedValue, True);
  CheckReferenceError('getb', True);
  CheckReferenceError('radio');
  CheckValue('gaga', UndefinedValue);
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kLinked, 'still not');
  Evaluate(Module);
  EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kEvaluated, 'now');
  CheckValue('geta', Smi(1), True);
  CheckValue('getb', Smi(2), True);
  CheckValue('radio', Smi(3));
  CheckValue('gaga', Smi(4));
end;

{ await outside of a function, here or in what is imported }
procedure ModuleEvaluationTopLevelAwait;

  procedure Check(Source: PAnsiChar);
  var
    Module: TTagged;
  begin
    Module := Compile(Source);
    EXPECT_TRUE(Instantiate(Module), Source);
    CheckFulfilled(Evaluate(Module));
    EXPECT_TRUE(StatusOf(Module) = TModuleStatus.kEvaluated, Source);
  end;

begin
  Reset;
  ResolveModule := CompileSpecifier;
  Check('await 42');
  Check('import ''await 42'';');
  Check('import ''42''; import ''await 42'';');
end;

{ what is thrown after the wait }
procedure ModuleEvaluationTopLevelAwaitError;

  procedure Check(Source: PAnsiChar);
  var
    Module: TTagged;
  begin
    Module := Compile(Source);
    EXPECT_TRUE(Instantiate(Module), Source);
    CheckBoom(Module, Evaluate(Module));
  end;

begin
  Reset;
  ResolveModule := CompileSpecifier;
  Check('await 42; throw ''boom'';');
  Check('import ''await 42; throw "boom";'';');
  Check('import ''42''; import ''await 42; throw "boom";'';');
end;

{ does anything wait in this module or in what it imports? }
procedure IsGraphAsyncTopLevelAwait;
var
  Other: TTagged;

  procedure Check(Name, Source: PAnsiChar; IsAsync: Boolean);
  var
    Module: TTagged;
  begin
    Module := Compile(Source, Name);
    Know(Name, Module);
    EXPECT_TRUE(Instantiate(Module), Name);
    EXPECT_TRUE(IsGraphAsync(Module) = IsAsync, Name);
  end;

begin
  Reset;
  ResolveModule := Resolve;
  { the word is enough, it need not run }
  Check('./async_leaf.js', 'await notExecuted();', True);
  Check('./sync_leaf.js', 'notExecuted();', False);
  Check('./import_async.js', 'import ''./async_leaf.js''', True);
  Check('./import_sync.js', 'import ''./sync_leaf.js''', False);
  { a module may import itself }
  Check('./cycle_self.js', 'import ''./cycle_self.js'''#10'import ''./async_leaf.js''', True);
  { two that import each other }
  Other := Compile('import ''./cycle_one.js'''#10'import ''./async_leaf.js''');
  Know('./cycle_two.js', Other);
  Check('./cycle_one.js', 'import ''./cycle_two.js''', True);
  EXPECT_TRUE(IsGraphAsync(Other), 'the other one');
end;

{ V8 has no such test: what comes from a value }
procedure SyntheticModules;
var
  Module: TTagged;
begin
  Reset;
  ResolveModule := Resolve;
  Know('./value', NewSyntheticModule(AsciiString('value'), Smi(21)));
  Module := Compile('import value from ''./value''; import * as all from ''./value'';' +
    'Object.x = value + all.default; Object.y = Object.keys(all).length');
  EXPECT_TRUE(Instantiate(Module), 'link');
  CheckFulfilled(Evaluate(Module));
  EXPECT_TRUE(RunJS('Object.x') = Smi(42), 'both ways');
  EXPECT_TRUE(RunJS('Object.y') = Smi(1), 'and nothing else');
end;

procedure RegisterTests;
begin
  TEST('ModuleTest', 'ModuleInstantiationFailures1', ModuleInstantiationFailures1);
  TEST('ModuleTest', 'ModuleInstantiationWithImportAttributes', ModuleInstantiationWithImportAttributes);
  TEST('ModuleTest', 'ModuleInstantiationFailures2', ModuleInstantiationFailures2);
  TEST('ModuleTest', 'ModuleEvaluation', ModuleEvaluation);
  TEST('ModuleTest', 'ModuleEvaluationError1', ModuleEvaluationError1);
  TEST('ModuleTest', 'ModuleEvaluationError2', ModuleEvaluationError2);
  TEST('ModuleTest', 'ModuleEvaluationCompletion1', ModuleEvaluationCompletion1);
  TEST('ModuleTest', 'ModuleEvaluationCompletion2', ModuleEvaluationCompletion2);
  TEST('ModuleTest', 'ModuleNamespace', ModuleNamespace_);
  TEST('ModuleTest', 'ModuleEvaluationTopLevelAwait', ModuleEvaluationTopLevelAwait);
  TEST('ModuleTest', 'ModuleEvaluationTopLevelAwaitError', ModuleEvaluationTopLevelAwaitError);
  TEST('ModuleTest', 'IsGraphAsyncTopLevelAwait', IsGraphAsyncTopLevelAwait);
  TEST('ModuleTest', 'SyntheticModules', SyntheticModules);
end;

end.
