{ v8.runtime_functions - what bytecode calls by the number of a function. After Chromium 150's
  v8/src/runtime/runtime.cc, runtime-internal.cc, runtime-object.cc, runtime-compiler.cc (eval) and
    runtime-generator.cc. Copyright 2012 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: promises, modules and what using declares add theirs to the table themselves. }
unit v8.runtime_functions;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.runtime;

type
  { Args are the registers of the call, one behind the other. Count is how many there are }
  TRuntimeCode = function(Args: PTagged; Count: LongInt): TTagged;

var
  { nil for those that nobody wrote }
  RuntimeCode: array[TRuntimeFunctionId] of TRuntimeCode;
  { what V8 knows about an error while a finally runs. Nothing here looks at it }
  PendingMessage: TTagged;

function RunRuntimeFunction(Id: TRuntimeFunctionId; Args: PTagged; Count: LongInt): TTagged;

{ --- generators. Base is the frame --- }

procedure SuspendGenerator(Generator: TTagged; Base: PTagged; RegisterCount, SuspendId, Offset: LongInt);
procedure RestoreRegisters(Generator: TTagged; Base: PTagged; RegisterCount: LongInt);
{ of a function that runs, before its first line }
procedure InitializeGenerator(Generator, Function_, Receiver: TTagged; Base: PTagged);

{ what eval compiles, as a function without arguments }
function NewEvalFunction(Source, Context, Outer: TTagged; IsStrict: Boolean; Position: LongInt): TTagged;

procedure InitializeRuntimeFunctions;

implementation

uses
  v8.compiler, v8.contexts, v8.dictionary, v8.frames, v8.globals, v8.heap, v8.isolate, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.runtime_literals, v8.runtime_scopes, v8.scope_info,
  v8.string_, v8.token;

{ a short name for the table at the end }
type
  TRuntime = TRuntimeFunctionId;

function RunRuntimeFunction(Id: TRuntimeFunctionId; Args: PTagged; Count: LongInt): TTagged;
begin
  { V8 has more of them than are written here }
  if not Assigned(RuntimeCode[Id]) then
    ThrowError(TErrorKind.kError, TMessageTemplate.kUnsupported);
  { the table is filled by the units that have the functions }
  Result := RuntimeCode[Id](Args, Count);
end;

{ --- errors --- }

function ThrowConstAssignError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kConstAssign);
  Result := 0;
end;

function ThrowUsingAssignError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kUsingAssign);
  Result := 0;
end;

function ThrowAwaitUsingAssignError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kAwaitUsingAssign);
  Result := 0;
end;

function ThrowIteratorResultNotAnObject(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kIteratorResultNotAnObject, Args[0]);
  Result := 0;
end;

function ThrowPatternAssignmentNonCoercible(Args: PTagged; Count: LongInt): TTagged;
begin
  { a pattern takes something from undefined or null: the same error as for a property }
  ThrowLoadFromNullish(Args[0], 0);
  Result := 0;
end;

function RuntimeThrowIteratorError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowNotIterable(Args[0]);
  Result := 0;
end;

function RuntimeThrowSpreadArgError(Args: PTagged; Count: LongInt): TTagged;
begin
  { which of the messages it is comes from the bytecode }
  ThrowSpreadArgError(TMessageTemplate(SmiValue(Args[0])), Args[1]);
  Result := 0;
end;

function RuntimeThrowCalledNonCallable(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowCalledNonCallable(Args[0]);
  Result := 0;
end;

function ThrowStaticPrototypeError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kStaticPrototype);
  Result := 0;
end;

function ThrowSymbolAsyncIteratorInvalid(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kSymbolAsyncIteratorInvalid);
  Result := 0;
end;

function ThrowSymbolIteratorInvalid(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kSymbolIteratorInvalid);
  Result := 0;
end;

function ThrowThrowMethodMissing(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kThrowMethodMissing);
  Result := 0;
end;

function ThrowUnsupportedSuperError(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kUnsupportedSuper);
  Result := 0;
end;

{ these three only make the error. The bytecode throws it afterwards }
function RuntimeNewError(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewError(TErrorKind.kError, TMessageTemplate(SmiValue(Args[0])), Args[1]);
end;

function RuntimeNewTypeError(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewError(TErrorKind.kTypeError, TMessageTemplate(SmiValue(Args[0])), Args[1]);
end;

function RuntimeNewReferenceError(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewError(TErrorKind.kReferenceError, TMessageTemplate(SmiValue(Args[0])), Args[1]);
end;

{ --- names with # --- }

{ each run of a class makes new symbols, so that two classes from the same text do not see each other's
  names }
function CreatePrivateNameSymbol(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewSymbol(Args[0], kSymbolIsPrivate or kSymbolIsPrivateName);
end;

function CreatePrivateBrandSymbol(Args: PTagged; Count: LongInt): TTagged;
begin
  { a brand marks the objects of a class that has private methods }
  Result := NewSymbol(Args[0], kSymbolIsPrivate or kSymbolIsPrivateName or kSymbolIsPrivateBrand);
end;

function CreatePrivateAccessors(Args: PTagged; Count: LongInt): TTagged;
begin
  { a getter and a setter with the same private name are kept as one value }
  Result := NewAccessorPair(Args[0], Args[1]);
end;

function LoadPrivateGetter(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := PAccessorPair(At(Args[0])).Getter;
end;

function LoadPrivateSetter(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := PAccessorPair(At(Args[0])).Setter;
end;

{ puts the brand of a class on a new object }
function AddPrivateBrand(Args: PTagged; Count: LongInt): TTagged;
var
  P: TOwnProperty;
  Context: TTagged;
  I: LongInt;
begin
  Result := Args[0];
  { the constructor ran twice for one object }
  if GetOwn(Result, KeyOfName(Args[1]), P) then
    ThrowTypeError(TMessageTemplate.kInvalidPrivateBrandReinitialization, Args[1]);
  { the brand's value is the context of the class: messages and the debugger find it by that }
  Context := Args[2];
  for I := 1 to SmiValue(Args[3]) do
    Context := FixedArray(Context).Items[kContextPrevious];
  AddProperty(Result, KeyOfName(Args[1]), Context, kDontEnum or kDontDelete or kReadOnly);
end;

{ --- properties --- }

function RuntimeSetFunctionName(Args: PTagged; Count: LongInt): TTagged;
begin
  SetFunctionName(Args[0], Args[1]);
  Result := Args[0];
end;

{ for getters and setters with names that are calculated }
procedure DefineUnchecked(Args: PTagged; Getter, Setter: TTagged; Attributes: LongInt; Prefix: PAnsiChar);
var
  Key: TPropertyKey;
begin
  Key := ToPropertyKey(Args[1]);
  { a function without a name is called get x or set x }
  if (Prefix <> nil) and (StringLength(FunctionName(Args[2])) = 0) then
    SetFunctionName(Args[2], KeyToValue(Key), Prefix);
  DefineAccessor(Args[0], Key, Getter, Setter, Attributes);
end;

function DefineGetterPropertyUnchecked(Args: PTagged; Count: LongInt): TTagged;
begin
  DefineUnchecked(Args, Args[2], 0, SmiValue(Args[3]), 'get');
  Result := UndefinedValue;
end;

function DefineSetterPropertyUnchecked(Args: PTagged; Count: LongInt): TTagged;
begin
  DefineUnchecked(Args, 0, Args[2], SmiValue(Args[3]), 'set');
  Result := UndefinedValue;
end;

{ both at once. One of them may be missing }
function DefineAccessorPropertyUnchecked(Args: PTagged; Count: LongInt): TTagged;

  { null stands for the one that is missing }
  function OrNothing(V: TTagged): TTagged;
  begin
    if IsReceiver(V) then
      Result := V
    else
      Result := 0;
  end;

begin
  DefineUnchecked(Args, OrNothing(Args[2]), OrNothing(Args[3]), SmiValue(Args[4]), nil);
  Result := UndefinedValue;
end;

{ for __proto__: in a literal. Values that are neither objects nor null are ignored, as the standard
  wants }
function InternalSetPrototype(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  if IsReceiver(Args[1]) or (Args[1] = NullValue) then
    SetPrototypeOf(Result, Args[1], TShouldThrow.kThrowOnError);
end;

{ for ...source in a literal }
function RuntimeCopyDataProperties(Args: PTagged; Count: LongInt): TTagged;
begin
  CopyDataProperties(Args[0], Args[1], nil, 0, False);
  Result := UndefinedValue;
end;

{ for the rest of a pattern, as in a, ...rest = source: all but the names that were taken already }
function CopyDataPropertiesWithExcluded(Args: PTagged; Count: LongInt): TTagged;
begin
  if IsNullOrUndefined(Args[0]) then
    { there is nothing to be taken from these }
    ThrowPatternAssignmentNonCoercible(Args, 1);
  Result := NewPlainObject;
  { the first argument is the source, the others are the names }
  CopyDataProperties(Result, Args[0], Args + 1, Count - 1, False);
end;

function RuntimeLoadFromSuper(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := LoadFromSuper(Args[0], Args[1], Args[2]);
end;

function RuntimeStoreToSuper(Args: PTagged; Count: LongInt): TTagged;
begin
  StoreToSuper(Args[0], Args[1], Args[2], Args[3]);
  Result := Args[3];
end;

{ the work is in v8.runtime_literals }
function RuntimeDefineClass(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := DefineClass(Args);
end;

function CreateIterResultObject(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewIteratorResult(Args[0], ToBoolean(Args[1]));
end;

{ --- variables --- }

{ variables and functions at the top of a script }
function RuntimeDeclareGlobals(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareGlobals(Args[0], Args[1]);
  Result := UndefinedValue;
end;

{ var in the text of a sloppy eval: it goes to the function around it }
function DeclareEvalVar(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareEval(CallerContext, Args[0], UndefinedValue);
  Result := UndefinedValue;
end;

{ a function in such a text has a value at once }
function DeclareEvalFunction(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareEval(CallerContext, Args[0], Args[1]);
  Result := UndefinedValue;
end;

{ delete x, where x is only a name }
function RuntimeDeleteLookupSlot(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ToBoolean_(DeleteLookupSlot(CallerContext, Args[0]));
end;

function NewFunctionContext(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewContext(TInstanceType.FUNCTION_CONTEXT, Args[0], CallerContext);
end;

{ what a module exports has a cell of its own, which other modules look at too }
function DeclareModuleExports(Args: PTagged; Count: LongInt): TTagged;
var
  I: LongInt;
  Items: PTagged;
  Value: TTagged;
begin
  I := 0;
  while I < FixedArray(Args[0]).Length do
  begin
    Items := @FixedArray(Args[0]).Items[I];
    Value := TheHoleValue;
    { functions can be called before the module runs. All others are the hole until then }
    if Items[1] <> TheHoleValue then
      Value := NewFunction(Items[1], CallerContext, FixedArray(EnsureFeedback(Args[1]).Items[0]).Items[
        SmiValue(Items[2])]);
    ModuleCell(CallerContext, SmiValue(Items[0]), 0)^ := Value;
    Inc(I, kDeclarationSize);
  end;
  Result := UndefinedValue;
end;

{ finds the scope around the call, so that the text can use the variables there }
function NewEvalFunction(Source, Context, Outer: TTagged; IsStrict: Boolean; Position: LongInt): TTagged;
var
  Info, V: TTagged;
begin
  { at the top there is no scope that must be known }
  Info := 0;
  if TypeOf(Context) <> TInstanceType.NATIVE_CONTEXT then
    Info := FixedArray(Context).Items[kContextScopeInfo];
  { -1, as there are no parameters: only the function constructor has those }
  V := CompileEval(Source, Info, Outer, TLanguageMode(Ord(IsStrict)), Position, -1);
  Result := NewFunction(V, Context, 0);
end;

{ eval(x) by name: only if eval is still the original one does the text see the variables here }
function ResolvePossiblyDirectEval(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  { anything else is a normal call, and eval gives back what is no string }
  if (Result <> Native(TNativeSlot.sGlobalEval)) or not IsString(Args[1]) then
    Exit;
  Result := NewEvalFunction(Args[1], CallerContext, JSFunction(Args[2]).Shared, Args[3] <> 0, SmiValue(Args[5]));
end;

{ --- generators --- }

{ parameters first, and then the registers }
procedure SuspendGenerator(Generator: TTagged; Base: PTagged; RegisterCount, SuspendId, Offset: LongInt);
var
  G: PJSGeneratorObject;
  List: PFixedArray;
  I, Skip: LongInt;
begin
  G := At(Generator);
  { made once, when the generator began, and used each time }
  List := FixedArray(G.ParametersAndRegisters);
  Skip := Shared(JSFunction(G.Function_).Shared).FormalParameterCount;
  { on the stack the arguments go downwards, so they are copied one by one }
  for I := 0 to Skip - 1 do
    List.Items[I] := FrameArgument(Base, I);
  Move(Base[0], List.Items[Skip], RegisterCount * kTaggedSize);
  G.Context := Base[kFrameContext];
  { at which of its yields it goes on }
  G.Continuation := Smi(SuspendId);
  { until it goes on: for messages }
  G.Input := Smi(Offset);
end;

{ the arguments are not needed: they were put on the stack when it was called again }
procedure RestoreRegisters(Generator: TTagged; Base: PTagged; RegisterCount: LongInt);
var
  G: PJSGeneratorObject;
begin
  G := At(Generator);
  Move(FixedArray(G.ParametersAndRegisters).Items[Shared(JSFunction(G.Function_).Shared).FormalParameterCount], Base[0],
    RegisterCount * kTaggedSize);
end;

{ fills the new object before the first line runs }
procedure InitializeGenerator(Generator, Function_, Receiver: TTagged; Base: PTagged);
var
  G: PJSGeneratorObject;
  F: PSharedFunctionInfo;
  List: TTagged;
  I: LongInt;
begin
  G := At(Generator);
  F := Shared(JSFunction(Function_).Shared);
  G.Function_ := Function_;
  G.Context := Base[kFrameContext];
  G.Receiver := Receiver;
  G.Input := UndefinedValue;
  { how it goes on: next, throw or return }
  G.ResumeMode := 0;
  { it is running, so nobody may call next }
  G.Continuation := Smi(kGeneratorExecuting);
  G.PromiseOrQueue := UndefinedValue;
  { only asynchronous ones use the two }
  G.IsAwaiting := 0;
  { room for all that will ever be put away }
  List := NewFixedArray(F.FormalParameterCount + BytecodeOf(JSFunction(Function_).Shared).RegisterCount);
  for I := 0 to F.FormalParameterCount - 1 do
    FixedArray(List).Items[I] := FrameArgument(Base, I);
  G.ParametersAndRegisters := List;
end;

{ the bytecode of each generator begins with this }
function CreateJSGeneratorObject(Args: PTagged; Count: LongInt): TTagged;
var
  Map: TTagged;
begin
  if TFunctionKind(Shared(JSFunction(Args[0]).Shared).Kind) = TFunctionKind.kModule then
    { nobody sees that one }
    Map := Native(TNativeSlot.sGeneratorMap)
  else
    { the prototype comes from the property prototype of the function }
    Map := InitialMap(Args[0]);
  Result := NewJSObjectFromMap(Map);
  InitializeGenerator(Result, Args[0], Args[1], InnermostScriptFrame);
end;

{ the bytecode asks this after each yield, and jumps to what it means }
function GeneratorGetResumeMode(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := PJSGeneratorObject(At(Args[0])).ResumeMode;
end;

{ nothing can go on after that }
function GeneratorClose(Args: PTagged; Count: LongInt): TTagged;
begin
  PJSGeneratorObject(At(Args[0])).Continuation := Smi(kGeneratorClosed);
  Result := UndefinedValue;
end;

{ those that are missing here throw kUnsupported when a script gets there }
procedure InitializeRuntimeFunctions;
begin
  PendingMessage := TheHoleValue;
  { the collector must see it, as an error may be in it }
  RegisterRoots(@PendingMessage, 1);
  RuntimeCode[TRuntime.kThrowConstAssignError] := ThrowConstAssignError;
  RuntimeCode[TRuntime.kThrowUsingAssignError] := ThrowUsingAssignError;
  RuntimeCode[TRuntime.kThrowAwaitUsingAssignError] := ThrowAwaitUsingAssignError;
  RuntimeCode[TRuntime.kThrowIteratorResultNotAnObject] := ThrowIteratorResultNotAnObject;
  RuntimeCode[TRuntime.kThrowPatternAssignmentNonCoercible] := ThrowPatternAssignmentNonCoercible;
  RuntimeCode[TRuntime.kThrowStaticPrototypeError] := ThrowStaticPrototypeError;
  RuntimeCode[TRuntime.kThrowSymbolAsyncIteratorInvalid] := ThrowSymbolAsyncIteratorInvalid;
  RuntimeCode[TRuntime.kThrowIteratorError] := RuntimeThrowIteratorError;
  RuntimeCode[TRuntime.kThrowSpreadArgError] := RuntimeThrowSpreadArgError;
  RuntimeCode[TRuntime.kThrowCalledNonCallable] := RuntimeThrowCalledNonCallable;
  RuntimeCode[TRuntime.kThrowSymbolIteratorInvalid] := ThrowSymbolIteratorInvalid;
  RuntimeCode[TRuntime.kThrowThrowMethodMissing] := ThrowThrowMethodMissing;
  RuntimeCode[TRuntime.kThrowUnsupportedSuperError] := ThrowUnsupportedSuperError;
  RuntimeCode[TRuntime.kNewError] := RuntimeNewError;
  RuntimeCode[TRuntime.kNewTypeError] := RuntimeNewTypeError;
  RuntimeCode[TRuntime.kNewReferenceError] := RuntimeNewReferenceError;
  RuntimeCode[TRuntime.kCreatePrivateNameSymbol] := CreatePrivateNameSymbol;
  RuntimeCode[TRuntime.kCreatePrivateBrandSymbol] := CreatePrivateBrandSymbol;
  RuntimeCode[TRuntime.kCreatePrivateAccessors] := CreatePrivateAccessors;
  RuntimeCode[TRuntime.kLoadPrivateGetter] := LoadPrivateGetter;
  RuntimeCode[TRuntime.kLoadPrivateSetter] := LoadPrivateSetter;
  RuntimeCode[TRuntime.kAddPrivateBrand] := AddPrivateBrand;
  RuntimeCode[TRuntime.kSetFunctionName] := RuntimeSetFunctionName;
  RuntimeCode[TRuntime.kDefineGetterPropertyUnchecked] := DefineGetterPropertyUnchecked;
  RuntimeCode[TRuntime.kDefineSetterPropertyUnchecked] := DefineSetterPropertyUnchecked;
  RuntimeCode[TRuntime.kDefineAccessorPropertyUnchecked] := DefineAccessorPropertyUnchecked;
  RuntimeCode[TRuntime.kInternalSetPrototype] := InternalSetPrototype;
  RuntimeCode[TRuntime.kInlineCopyDataProperties] := RuntimeCopyDataProperties;
  RuntimeCode[TRuntime.kInlineCopyDataPropertiesWithExcludedPropertiesOnStack] := CopyDataPropertiesWithExcluded;
  RuntimeCode[TRuntime.kLoadFromSuper] := RuntimeLoadFromSuper;
  RuntimeCode[TRuntime.kLoadKeyedFromSuper] := RuntimeLoadFromSuper;
  RuntimeCode[TRuntime.kStoreToSuper] := RuntimeStoreToSuper;
  RuntimeCode[TRuntime.kStoreKeyedToSuper] := RuntimeStoreToSuper;
  RuntimeCode[TRuntime.kDefineClass] := RuntimeDefineClass;
  RuntimeCode[TRuntime.kInlineCreateIterResultObject] := CreateIterResultObject;
  RuntimeCode[TRuntime.kDeclareGlobals] := RuntimeDeclareGlobals;
  RuntimeCode[TRuntime.kDeclareEvalVar] := DeclareEvalVar;
  RuntimeCode[TRuntime.kDeclareEvalFunction] := DeclareEvalFunction;
  RuntimeCode[TRuntime.kDeleteLookupSlot] := RuntimeDeleteLookupSlot;
  RuntimeCode[TRuntime.kNewFunctionContext] := NewFunctionContext;
  RuntimeCode[TRuntime.kDeclareModuleExports] := DeclareModuleExports;
  RuntimeCode[TRuntime.kResolvePossiblyDirectEval] := ResolvePossiblyDirectEval;
  RuntimeCode[TRuntime.kInlineCreateJSGeneratorObject] := CreateJSGeneratorObject;
  RuntimeCode[TRuntime.kInlineGeneratorGetResumeMode] := GeneratorGetResumeMode;
  RuntimeCode[TRuntime.kInlineGeneratorClose] := GeneratorClose;
end;

end.
