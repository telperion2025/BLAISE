{ v8.runtime_functions - what bytecode calls by the number of a function. After Chromium 150's
  v8/src/runtime/runtime.cc, runtime-internal.cc, runtime-object.cc, runtime-compiler.cc (eval) and
    runtime-generator.cc. Copyright 2012 the V8
  project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: promises, modules and what using declares add theirs to the table themselves. }
unit v8.runtime_functions;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.runtime;

type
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

type
  TRuntime = TRuntimeFunctionId;

function RunRuntimeFunction(Id: TRuntimeFunctionId; Args: PTagged; Count: LongInt): TTagged;
begin
  if not Assigned(RuntimeCode[Id]) then
    ThrowError(TErrorKind.kError, TMessageTemplate.kUnsupported);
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

function CreatePrivateNameSymbol(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewSymbol(Args[0], kSymbolIsPrivate or kSymbolIsPrivateName);
end;

function CreatePrivateBrandSymbol(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewSymbol(Args[0], kSymbolIsPrivate or kSymbolIsPrivateName or kSymbolIsPrivateBrand);
end;

function CreatePrivateAccessors(Args: PTagged; Count: LongInt): TTagged;
begin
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

function AddPrivateBrand(Args: PTagged; Count: LongInt): TTagged;
var
  P: TOwnProperty;
  Context: TTagged;
  I: LongInt;
begin
  Result := Args[0];
  if GetOwn(Result, KeyOfName(Args[1]), P) then
    ThrowTypeError(TMessageTemplate.kInvalidPrivateBrandReinitialization, Args[1]);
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

procedure DefineUnchecked(Args: PTagged; Getter, Setter: TTagged; Attributes: LongInt; Prefix: PAnsiChar);
var
  Key: TPropertyKey;
begin
  Key := ToPropertyKey(Args[1]);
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

function DefineAccessorPropertyUnchecked(Args: PTagged; Count: LongInt): TTagged;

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

function InternalSetPrototype(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  if IsReceiver(Args[1]) or (Args[1] = NullValue) then
    SetPrototypeOf(Result, Args[1], TShouldThrow.kThrowOnError);
end;

function RuntimeCopyDataProperties(Args: PTagged; Count: LongInt): TTagged;
begin
  CopyDataProperties(Args[0], Args[1], nil, 0, False);
  Result := UndefinedValue;
end;

function CopyDataPropertiesWithExcluded(Args: PTagged; Count: LongInt): TTagged;
begin
  if IsNullOrUndefined(Args[0]) then
    ThrowPatternAssignmentNonCoercible(Args, 1);
  Result := NewPlainObject;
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

function RuntimeDefineClass(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := DefineClass(Args);
end;

function CreateIterResultObject(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewIteratorResult(Args[0], ToBoolean(Args[1]));
end;

{ --- variables --- }

function RuntimeDeclareGlobals(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareGlobals(Args[0], Args[1]);
  Result := UndefinedValue;
end;

function DeclareEvalVar(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareEval(CallerContext, Args[0], UndefinedValue);
  Result := UndefinedValue;
end;

function DeclareEvalFunction(Args: PTagged; Count: LongInt): TTagged;
begin
  DeclareEval(CallerContext, Args[0], Args[1]);
  Result := UndefinedValue;
end;

function RuntimeDeleteLookupSlot(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ToBoolean_(DeleteLookupSlot(CallerContext, Args[0]));
end;

function NewFunctionContext(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewContext(TInstanceType.FUNCTION_CONTEXT, Args[0], CallerContext);
end;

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
    if Items[1] <> TheHoleValue then
      Value := NewFunction(Items[1], CallerContext, FixedArray(EnsureFeedback(Args[1]).Items[0]).Items[
        SmiValue(Items[2])]);
    ModuleCell(CallerContext, SmiValue(Items[0]), 0)^ := Value;
    Inc(I, kDeclarationSize);
  end;
  Result := UndefinedValue;
end;

function NewEvalFunction(Source, Context, Outer: TTagged; IsStrict: Boolean; Position: LongInt): TTagged;
var
  Info, V: TTagged;
begin
  Info := 0;
  if TypeOf(Context) <> TInstanceType.NATIVE_CONTEXT then
    Info := FixedArray(Context).Items[kContextScopeInfo];
  V := CompileEval(Source, Info, Outer, TLanguageMode(Ord(IsStrict)), Position, -1);
  Result := NewFunction(V, Context, 0);
end;

function ResolvePossiblyDirectEval(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  if (Result <> Native(TNativeSlot.sGlobalEval)) or not IsString(Args[1]) then
    Exit;
  Result := NewEvalFunction(Args[1], CallerContext, JSFunction(Args[2]).Shared, Args[3] <> 0, SmiValue(Args[5]));
end;

{ --- generators --- }

procedure SuspendGenerator(Generator: TTagged; Base: PTagged; RegisterCount, SuspendId, Offset: LongInt);
var
  G: PJSGeneratorObject;
  List: PFixedArray;
  I, Skip: LongInt;
begin
  G := At(Generator);
  List := FixedArray(G.ParametersAndRegisters);
  Skip := Shared(JSFunction(G.Function_).Shared).FormalParameterCount;
  for I := 0 to Skip - 1 do
    List.Items[I] := FrameArgument(Base, I);
  Move(Base[0], List.Items[Skip], RegisterCount * kTaggedSize);
  G.Context := Base[kFrameContext];
  G.Continuation := Smi(SuspendId);
  { until it goes on: for messages }
  G.Input := Smi(Offset);
end;

procedure RestoreRegisters(Generator: TTagged; Base: PTagged; RegisterCount: LongInt);
var
  G: PJSGeneratorObject;
begin
  G := At(Generator);
  Move(FixedArray(G.ParametersAndRegisters).Items[Shared(JSFunction(G.Function_).Shared).FormalParameterCount], Base[0],
    RegisterCount * kTaggedSize);
end;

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
  G.ResumeMode := 0;
  G.Continuation := Smi(kGeneratorExecuting);
  G.PromiseOrQueue := UndefinedValue;
  G.IsAwaiting := 0;
  List := NewFixedArray(F.FormalParameterCount + BytecodeOf(JSFunction(Function_).Shared).RegisterCount);
  for I := 0 to F.FormalParameterCount - 1 do
    FixedArray(List).Items[I] := FrameArgument(Base, I);
  G.ParametersAndRegisters := List;
end;

function CreateJSGeneratorObject(Args: PTagged; Count: LongInt): TTagged;
var
  Map: TTagged;
begin
  if TFunctionKind(Shared(JSFunction(Args[0]).Shared).Kind) = TFunctionKind.kModule then
    { nobody sees that one }
    Map := Native(TNativeSlot.sGeneratorMap)
  else
    Map := InitialMap(Args[0]);
  Result := NewJSObjectFromMap(Map);
  InitializeGenerator(Result, Args[0], Args[1], InnermostScriptFrame);
end;

function GeneratorGetResumeMode(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := PJSGeneratorObject(At(Args[0])).ResumeMode;
end;

function GeneratorClose(Args: PTagged; Count: LongInt): TTagged;
begin
  PJSGeneratorObject(At(Args[0])).Continuation := Smi(kGeneratorClosed);
  Result := UndefinedValue;
end;

procedure InitializeRuntimeFunctions;
begin
  PendingMessage := TheHoleValue;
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
