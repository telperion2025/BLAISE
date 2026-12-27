{ v8.runtime_test - the functions with a % in front that V8's own tests call, as in %HaveSameMap(a, b). After Chromium
  150's v8/src/runtime/runtime-test.cc, runtime-futex.cc and runtime-typedarray.cc. Copyright 2014 the V8 project
  authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: there is no compiler that makes machine code of scripts, so what is said to one does nothing,
  as in V8 with --jitless. The functions that ask for protectors and the like, which are only there for the compilers,
  are missing, and throw. }
unit v8.runtime_test;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

{ scripts may call them if AllowNativesSyntax is set before they are read }
procedure InitializeRuntimeTestFunctions;

implementation

uses
  v8.builtins, v8.builtins_array_buffer, v8.contexts, v8.dictionary, v8.elements_kind, v8.execution, v8.frames, v8.heap,
  v8.install, v8.map,
  v8.isolate, v8.js_array_buffer, v8.js_objects, v8.message_template, v8.messages, v8.object_, v8.objects, v8.promise,
  v8.roots, v8.runtime, v8.runtime_functions, v8.string_;

type
  TRuntime = TRuntimeFunctionId;

function Boolean_(Value: Boolean): TTagged; inline;
begin
  if Value then
    Result := TrueValue
  else
    Result := FalseValue;
end;

{ --- what does nothing --- }

function DoNothing(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := UndefinedValue;
end;

function GiveArgument(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
end;

function GiveTrue(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := TrueValue;
end;

function GiveFalse(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := FalseValue;
end;

{ --- functions --- }

const
  kStatusIsFunction = 1;
  kStatusNeverOptimize = 2;
  kStatusInterpreted = 1 shl 6;
  kStatusIsExecuting = 1 shl 10;
  kStatusLiteMode = 1 shl 12;
  kStatusTopmostFrameIsInterpreted = 1 shl 15;
  kStatusIsLazy = 1 shl 17;

function GetOptimizationStatus(Args: PTagged; Count: LongInt): TTagged;
var
  Status: LongInt;
  Data: TTagged;
  It: TFrameIterator;
begin
  Status := kStatusLiteMode or kStatusNeverOptimize;
  if HasType(Args[0], TInstanceType.JS_FUNCTION) then
  begin
    Status := Status or kStatusIsFunction;
    Data := PSharedFunctionInfo(At(PJSFunction(At(Args[0])).Shared)).FunctionData;
    if Data = 0 then
      Status := Status or kStatusIsLazy
    else if not IsSmi(Data) then
      Status := Status or kStatusInterpreted;
    It.Init;
    while not It.IsDone do
    begin
      if It.Function_ = Args[0] then
      begin
        Status := Status or kStatusIsExecuting or kStatusTopmostFrameIsInterpreted;
        Break;
      end;
      It.Advance;
    end;
  end;
  Result := Smi(Status);
end;

function GetFunctionForCurrentFrame(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := InnermostScriptFrame[kFrameClosure];
end;

{ --- elements --- }

const
  kMaxFastArrayLength = 32 * 1024 * 1024;

{ what V8 would call the elements that an object has now. There, the kind of an array is part of its map and only
  becomes
  more general; here arrays are all alike, so it is found by looking }
function ElementsKind(V: TTagged): TElementsKind;
var
  Store: PFixedArray;
  I, Length: LongInt;
  Item: TTagged;
  IsHoley, HasNumbers, HasObjects: Boolean;
begin
  if not IsReceiver(V) then
    Exit(TElementsKind.NO_ELEMENTS);
  Result := MapOf(V).ElementsKind;
  if Result > TElementsKind.HOLEY_DOUBLE_ELEMENTS then
    Exit;
  Store := FixedArray(JSObject(V).Elements);
  if HasType(JSObject(V).Elements, TInstanceType.NUMBER_DICTIONARY) or
    (HasType(V, TInstanceType.JS_ARRAY) and (ArrayLength(V) > kMaxFastArrayLength)) then
    Exit(TElementsKind.DICTIONARY_ELEMENTS);
  Length := Store.Length;
  if HasType(V, TInstanceType.JS_ARRAY) and (ArrayLength(V) < LongWord(Length)) then
    Length := ArrayLength(V);
  { behind the elements an object has room for more, as a holey array has }
  IsHoley := not HasType(V, TInstanceType.JS_ARRAY) or (ArrayLength(V) > LongWord(Length));
  HasNumbers := False;
  HasObjects := False;
  for I := 0 to Length - 1 do
  begin
    Item := Store.Items[I];
    if Item = TheHoleValue then
      IsHoley := True
    else if not IsSmi(Item) then
      if TypeOf(Item) = TInstanceType.HEAP_NUMBER then
        HasNumbers := True
      else
        HasObjects := True;
  end;
  if HasObjects then
    Result := TElementsKind.PACKED_ELEMENTS
  else if HasNumbers then
    Result := TElementsKind.PACKED_DOUBLE_ELEMENTS
  else
    Result := TElementsKind.PACKED_SMI_ELEMENTS;
  if IsHoley then
    Result := GetHoleyElementsKind(Result);
end;

function HasFastElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsFastElementsKind(ElementsKind(Args[0])));
end;

function HasSmiElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsSmiElementsKind(ElementsKind(Args[0])));
end;

function HasObjectElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(ElementsKind(Args[0]) in [TElementsKind.PACKED_ELEMENTS, TElementsKind.HOLEY_ELEMENTS]);
end;

function HasSmiOrObjectElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(ElementsKind(Args[0]) in [TElementsKind.PACKED_SMI_ELEMENTS..TElementsKind.HOLEY_ELEMENTS]);
end;

function HasDoubleElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsDoubleElementsKind(ElementsKind(Args[0])));
end;

function HasHoleyElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsHoleyElementsKind(ElementsKind(Args[0])));
end;

function HasPackedElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(not IsHoleyElementsKind(ElementsKind(Args[0])));
end;

function HasFastPackedElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsFastElementsKind(ElementsKind(Args[0])) and not IsHoleyElementsKind(ElementsKind(Args[0])));
end;

function HasDictionaryElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(ElementsKind(Args[0]) = TElementsKind.DICTIONARY_ELEMENTS);
end;

function HasSloppyArgumentsElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(ElementsKind(Args[0]) in [TElementsKind.FAST_SLOPPY_ARGUMENTS_ELEMENTS,
    TElementsKind.SLOW_SLOPPY_ARGUMENTS_ELEMENTS]);
end;

{ the kind for which HasFixed...Elements asks: of V8's functions there is one for each }
function HasKind(Args: PTagged; Kind: TElementsKind): TTagged; inline;
begin
  Result := Boolean_(ElementsKind(Args[0]) = Kind);
end;

function HasFixedUint8Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.UINT8_ELEMENTS);
end;

function HasFixedInt8Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.INT8_ELEMENTS);
end;

function HasFixedUint16Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.UINT16_ELEMENTS);
end;

function HasFixedInt16Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.INT16_ELEMENTS);
end;

function HasFixedUint32Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.UINT32_ELEMENTS);
end;

function HasFixedInt32Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.INT32_ELEMENTS);
end;

function HasFixedBigUint64Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.BIGUINT64_ELEMENTS);
end;

function HasFixedBigInt64Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.BIGINT64_ELEMENTS);
end;

function HasFixedUint8ClampedElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.UINT8_CLAMPED_ELEMENTS);
end;

function HasFixedFloat16Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.FLOAT16_ELEMENTS);
end;

function HasFixedFloat32Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.FLOAT32_ELEMENTS);
end;

function HasFixedFloat64Elements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := HasKind(Args, TElementsKind.FLOAT64_ELEMENTS);
end;

function RuntimeNormalizeElements(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  if ElementsKind(Result) <= TElementsKind.HOLEY_FROZEN_ELEMENTS then
    NormalizeElements(Result);
end;

{ --- objects --- }

function HasFastProperties(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsReceiver(Args[0]) and not HasType(Args[0], TInstanceType.JS_MODULE_NAMESPACE) and not
    (TMapFlag.kIsDictionaryMap in MapOf(Args[0]).Flags));
end;

function HaveSameMap(Args: PTagged; Count: LongInt): TTagged;
begin
  { of V8's namespaces each has its own }
  Result := Boolean_((MapOf(Args[0]) = MapOf(Args[1])) and ((Args[0] = Args[1]) or
    not HasType(Args[0], TInstanceType.JS_MODULE_NAMESPACE)));
end;

function RuntimeIsSmi(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsSmi(Args[0]));
end;

function MaxSmi(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Smi(1 shl 30 - 1);
end;

function RuntimeIsArray(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(HasType(Args[0], TInstanceType.JS_ARRAY));
end;

function RuntimeIsJSReceiver(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsReceiver(Args[0]));
end;

function ReferenceEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(Args[0] = Args[1]);
end;

{ a new one, even if a small number would do }
function AllocateHeapNumberWithValue(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewHeapNumber(ToNumberValue(Args[0]));
end;

function AllocateHeapNumber(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewHeapNumber(0);
end;

function GeneratorGetFunction(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := PJSGeneratorObject(At(Args[0])).Function_;
end;

function CreatePrivateSymbol(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := UndefinedValue;
  if Count > 0 then
    Result := Args[0];
  Result := NewSymbol(Result, kSymbolIsPrivate);
end;

function SymbolIsPrivate(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(PSymbol(At(Args[0])).Flags and kSymbolIsPrivate <> 0);
end;

{ --- strings --- }

function IsInternalizedString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(IsInternalized(TypeOf(Args[0])));
end;

function InternalizeString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Internalize(Args[0]);
end;

{ it stays one string that points to another }
function ConstructThinString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[0];
  if not IsInternalized(TypeOf(Result)) then
    Internalize(Result);
end;

function ConstructConsString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Concat(Args[0], Args[1]);
end;

function ConstructSlicedString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := SubString(Args[0], SmiValue(Args[1]), StringLength(Args[0]));
end;

function FlattenString(Args: PTagged; Count: LongInt): TTagged;
begin
  Chars(Args[0]);
  Result := Args[0];
end;

function StringMaxLength(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Smi(kMaxStringLength);
end;

function StringLessThan(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(CompareStrings(Args[0], Args[1]) < 0);
end;

{ --- buffers --- }

function ArrayBufferDetach(Args: PTagged; Count: LongInt): TTagged;
begin
  if (Count < 1) or not HasType(Args[0], TInstanceType.JS_ARRAY_BUFFER) then
    ThrowTypeError(TMessageTemplate.kNotTypedArray);
  DetachBuffer(Args[0]);
  Result := UndefinedValue;
end;

function ArrayBufferMaxByteLength(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewNumber(kMaximumAnywhere);
end;

function AtomicsNumWaiters(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Smi(CountWaiters(TypedArrayData(Args[0]) + SmiValue(Args[1]) * ElementSize(KindOf(Args[0])), False));
end;

function AtomicsNumUnresolved(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Smi(CountWaiters(TypedArrayData(Args[0]) + SmiValue(Args[1]) * ElementSize(KindOf(Args[0])), True));
end;

function SetAllowAtomicsWait(Args: PTagged; Count: LongInt): TTagged;
begin
  AllowAtomicsWait := Args[0] = TrueValue;
  Result := UndefinedValue;
end;

{ --- what operators do --- }

function RuntimeToNumber(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ToNumber(Args[0]);
end;

function RuntimeToLength(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewNumber(ToLength(Args[0]));
end;

function RuntimeToName(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ToPrimitive(Args[0], TPrimitiveHint.kString);
  if not HasType(Result, TInstanceType.SYMBOL) then
    Result := ToString(Result);
end;

function RuntimeToString(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ToString(Args[0]);
end;

function RuntimeTypeof(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := ObjectTypeOf(Args[0]);
end;

function RuntimeStringAdd(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Concat(Args[0], Args[1]);
end;

function RuntimeEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(LooseEquals(Args[0], Args[1]));
end;

function RuntimeNotEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(not LooseEquals(Args[0], Args[1]));
end;

function RuntimeStrictEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(StrictEquals(Args[0], Args[1]));
end;

function RuntimeStrictNotEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(not StrictEquals(Args[0], Args[1]));
end;

function RuntimeLessThan(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(CompareValues(Args[0], Args[1]) = kLess);
end;

function RuntimeGreaterThan(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(CompareValues(Args[0], Args[1]) = kGreater);
end;

function RuntimeLessThanOrEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(CompareValues(Args[0], Args[1]) in [Byte(kLess), kEqual]);
end;

function RuntimeGreaterThanOrEqual(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Boolean_(CompareValues(Args[0], Args[1]) in [kEqual, kGreater]);
end;

function RuntimeGetProperty(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := GetV(Args[0], ToPropertyKey(Args[1]));
end;

function RuntimeSetKeyedProperty(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[2];
  SetProperty(ToObject(Args[0]), ToPropertyKey(Args[1]), Result, Args[0], TShouldThrow.kThrowOnError);
end;

function DefineObjectOwnProperty(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := Args[2];
  CreateDataProperty(Args[0], ToPropertyKey(Args[1]), Result, TShouldThrow.kThrowOnError);
end;

{ a function, the receiver, and arguments }
function RuntimeCall(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := CallFunction(Args[0], Args[1], @Args[2], Count - 2);
end;

{ --- and others --- }

function RuntimeCollectGarbage(Args: PTagged; Count: LongInt): TTagged;
begin
  CollectGarbage;
  Result := UndefinedValue;
end;

function PerformMicrotaskCheckpoint(Args: PTagged; Count: LongInt): TTagged;
begin
  RunMicrotasks;
  Result := UndefinedValue;
end;

function EnqueueMicrotask_(Args: PTagged; Count: LongInt): TTagged;
begin
  EnqueueMicrotask(Args[0]);
  Result := UndefinedValue;
end;

function RuntimeThrowStackOverflow(Args: PTagged; Count: LongInt): TTagged;
begin
  ThrowRangeError(TMessageTemplate.kStackOverflow);
  Result := 0;
end;

var
  ReturnNullId, CallByNameId: LongInt;

{ an object of the browser that can be called }
function NewCallable(Code: LongInt; Data: TTagged; Flags: TMapFlags): TTagged;
var
  F: TTagged;
begin
  Result := NewJSObjectFromMap(NewMap(TInstanceType.JS_API_OBJECT, SizeOf(TJSApiObject), 0,
    Native(TNativeSlot.sObjectPrototype), Flags + [TMapFlag.kIsExtensible, TMapFlag.kIsCallable]));
  F := NewBuiltinClosure(Code, EmptyString, 0, 1);
  ClosureSlot(F, 0)^ := Data;
  PJSApiObject(At(Result)).CallHandler := F;
end;

function ReturnNull(const A: TArguments): TTagged;
begin
  Result := NullValue;
end;

function GetUndetectable(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewCallable(ReturnNullId, UndefinedValue, [TMapFlag.kIsUndetectable]);
end;

function CallByName(const A: TArguments): TTagged;
var
  F: TTagged;
begin
  F := GetProperty(Global, KeyOfName(ClosureSlot(A.Callee, 0)^), Global);
  Result := CallFunction(F, UndefinedValue, A.Items, A.Count);
end;

{ whose calls go to the function with this name in the global object }
function GetCallable(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewCallable(CallByNameId, Args[0], []);
end;

procedure InitializeRuntimeTestFunctions;

  procedure Set_(const Ids: array of TRuntime; Code: TRuntimeCode);
  var
    I: LongInt;
  begin
    for I := 0 to High(Ids) do
      RuntimeCode[Ids[I]] := Code;
  end;

begin
  Set_([TRuntime.kPrepareFunctionForOptimization, TRuntime.kOptimizeFunctionOnNextCall,
    TRuntime.kOptimizeMaglevOnNextCall, TRuntime.kNeverOptimizeFunction, TRuntime.kDeoptimizeFunction,
    TRuntime.kOptimizeOsr, TRuntime.kBaselineOsr, TRuntime.kCompileBaseline, TRuntime.kEnsureFeedbackVectorForFunction,
    TRuntime.kClearFunctionFeedback, TRuntime.kDeoptimizeNow, TRuntime.kSetAllocationTimeout,
    TRuntime.kFinalizeOptimization, TRuntime.kDisableOptimizationFinalization,
    TRuntime.kWaitForBackgroundOptimization, TRuntime.kSimulateNewspaceFull, TRuntime.kTurbofanStaticAssert,
    TRuntime.kNotifyContextDisposed, TRuntime.kDebugPrint, TRuntime.kDebugTraceMinimal, TRuntime.kForceFlush,
    TRuntime.kSetForceSlowPath, TRuntime.kSetBatterySaverMode, TRuntime.kSetPriorityBestEffort,
    TRuntime.kSetPriorityUserBlocking, TRuntime.kSetPriorityUserVisible,
    TRuntime.kCompleteInobjectSlackTracking, TRuntime.kClearMegamorphicStubCache], DoNothing);
  Set_([TRuntime.kOptimizeObjectForAddingMultipleProperties, TRuntime.kToFastProperties, TRuntime.kVerifyType],
    GiveArgument);
  Set_([TRuntime.kHeapObjectVerify, TRuntime.kIs64Bit, TRuntime.kIsBeingInterpreted, TRuntime.kICsAreEnabled,
    TRuntime.kActiveTierIsIgnition], GiveTrue);
  Set_([TRuntime.kIsAsmWasmCode, TRuntime.kIsTurbofanEnabled, TRuntime.kIsMaglevEnabled, TRuntime.kIsSparkplugEnabled,
    TRuntime.kActiveTierIsSparkplug, TRuntime.kActiveTierIsMaglev, TRuntime.kActiveTierIsTurbofan,
    TRuntime.kCurrentFrameIsTurbofan, TRuntime.kIsConcurrentRecompilationSupported,
    TRuntime.kIsDictPropertyConstTrackingEnabled, TRuntime.kIsUndefinedDoubleEnabled, TRuntime.kIsSharedString,
    TRuntime.kIsInWritableSharedSpace, TRuntime.kInYoungGeneration, TRuntime.kInLargeObjectSpace,
    TRuntime.kRunningInSimulator, TRuntime.kIsEfficiencyModeEnabled, TRuntime.kPretenureAllocationSite,
    TRuntime.kRegexpHasBytecode, TRuntime.kRegexpHasNativeCode], GiveFalse);
  ReturnNullId := RegisterBuiltin(ReturnNull);
  CallByNameId := RegisterBuiltin(CallByName);
  RuntimeCode[TRuntime.kGetUndetectable] := GetUndetectable;
  RuntimeCode[TRuntime.kGetCallable] := GetCallable;
  RuntimeCode[TRuntime.kGetOptimizationStatus] := GetOptimizationStatus;
  RuntimeCode[TRuntime.kGetFunctionForCurrentFrame] := GetFunctionForCurrentFrame;
  RuntimeCode[TRuntime.kHasFastElements] := HasFastElements;
  RuntimeCode[TRuntime.kHasSmiElements] := HasSmiElements;
  RuntimeCode[TRuntime.kHasObjectElements] := HasObjectElements;
  RuntimeCode[TRuntime.kHasSmiOrObjectElements] := HasSmiOrObjectElements;
  RuntimeCode[TRuntime.kHasDoubleElements] := HasDoubleElements;
  RuntimeCode[TRuntime.kHasHoleyElements] := HasHoleyElements;
  RuntimeCode[TRuntime.kHasPackedElements] := HasPackedElements;
  RuntimeCode[TRuntime.kHasFastPackedElements] := HasFastPackedElements;
  RuntimeCode[TRuntime.kHasDictionaryElements] := HasDictionaryElements;
  RuntimeCode[TRuntime.kHasSloppyArgumentsElements] := HasSloppyArgumentsElements;
  RuntimeCode[TRuntime.kHasFixedUint8Elements] := HasFixedUint8Elements;
  RuntimeCode[TRuntime.kHasFixedInt8Elements] := HasFixedInt8Elements;
  RuntimeCode[TRuntime.kHasFixedUint16Elements] := HasFixedUint16Elements;
  RuntimeCode[TRuntime.kHasFixedInt16Elements] := HasFixedInt16Elements;
  RuntimeCode[TRuntime.kHasFixedUint32Elements] := HasFixedUint32Elements;
  RuntimeCode[TRuntime.kHasFixedInt32Elements] := HasFixedInt32Elements;
  RuntimeCode[TRuntime.kHasFixedBigUint64Elements] := HasFixedBigUint64Elements;
  RuntimeCode[TRuntime.kHasFixedBigInt64Elements] := HasFixedBigInt64Elements;
  RuntimeCode[TRuntime.kHasFixedUint8ClampedElements] := HasFixedUint8ClampedElements;
  RuntimeCode[TRuntime.kHasFixedFloat16Elements] := HasFixedFloat16Elements;
  RuntimeCode[TRuntime.kHasFixedFloat32Elements] := HasFixedFloat32Elements;
  RuntimeCode[TRuntime.kHasFixedFloat64Elements] := HasFixedFloat64Elements;
  RuntimeCode[TRuntime.kNormalizeElements] := RuntimeNormalizeElements;
  RuntimeCode[TRuntime.kHasFastProperties] := HasFastProperties;
  RuntimeCode[TRuntime.kHaveSameMap] := HaveSameMap;
  RuntimeCode[TRuntime.kIsSmi] := RuntimeIsSmi;
  RuntimeCode[TRuntime.kMaxSmi] := MaxSmi;
  RuntimeCode[TRuntime.kIsArray] := RuntimeIsArray;
  RuntimeCode[TRuntime.kIsJSReceiver] := RuntimeIsJSReceiver;
  RuntimeCode[TRuntime.kReferenceEqual] := ReferenceEqual;
  RuntimeCode[TRuntime.kIsSameHeapObject] := ReferenceEqual;
  RuntimeCode[TRuntime.kAllocateHeapNumberWithValue] := AllocateHeapNumberWithValue;
  RuntimeCode[TRuntime.kAllocateHeapNumber] := AllocateHeapNumber;
  RuntimeCode[TRuntime.kGeneratorGetFunction] := GeneratorGetFunction;
  RuntimeCode[TRuntime.kCreatePrivateSymbol] := CreatePrivateSymbol;
  RuntimeCode[TRuntime.kSymbolIsPrivate] := SymbolIsPrivate;
  RuntimeCode[TRuntime.kIsInternalizedString] := IsInternalizedString;
  RuntimeCode[TRuntime.kInternalizeString] := InternalizeString;
  RuntimeCode[TRuntime.kConstructInternalizedString] := InternalizeString;
  RuntimeCode[TRuntime.kConstructThinString] := ConstructThinString;
  RuntimeCode[TRuntime.kConstructConsString] := ConstructConsString;
  RuntimeCode[TRuntime.kConstructSlicedString] := ConstructSlicedString;
  RuntimeCode[TRuntime.kFlattenString] := FlattenString;
  RuntimeCode[TRuntime.kStringMaxLength] := StringMaxLength;
  RuntimeCode[TRuntime.kStringLessThan] := StringLessThan;
  RuntimeCode[TRuntime.kArrayBufferDetach] := ArrayBufferDetach;
  RuntimeCode[TRuntime.kArrayBufferMaxByteLength] := ArrayBufferMaxByteLength;
  RuntimeCode[TRuntime.kAtomicsNumWaitersForTesting] := AtomicsNumWaiters;
  RuntimeCode[TRuntime.kAtomicsNumUnresolvedAsyncPromisesForTesting] := AtomicsNumUnresolved;
  RuntimeCode[TRuntime.kSetAllowAtomicsWait] := SetAllowAtomicsWait;
  RuntimeCode[TRuntime.kToNumber] := RuntimeToNumber;
  RuntimeCode[TRuntime.kToLength] := RuntimeToLength;
  RuntimeCode[TRuntime.kToName] := RuntimeToName;
  RuntimeCode[TRuntime.kToString] := RuntimeToString;
  RuntimeCode[TRuntime.kTypeof] := RuntimeTypeof;
  RuntimeCode[TRuntime.kStringAdd] := RuntimeStringAdd;
  RuntimeCode[TRuntime.kEqual] := RuntimeEqual;
  RuntimeCode[TRuntime.kNotEqual] := RuntimeNotEqual;
  RuntimeCode[TRuntime.kStrictEqual] := RuntimeStrictEqual;
  RuntimeCode[TRuntime.kStrictNotEqual] := RuntimeStrictNotEqual;
  RuntimeCode[TRuntime.kLessThan] := RuntimeLessThan;
  RuntimeCode[TRuntime.kGreaterThan] := RuntimeGreaterThan;
  RuntimeCode[TRuntime.kLessThanOrEqual] := RuntimeLessThanOrEqual;
  RuntimeCode[TRuntime.kGreaterThanOrEqual] := RuntimeGreaterThanOrEqual;
  RuntimeCode[TRuntime.kGetProperty] := RuntimeGetProperty;
  RuntimeCode[TRuntime.kSetKeyedProperty] := RuntimeSetKeyedProperty;
  RuntimeCode[TRuntime.kDefineObjectOwnProperty] := DefineObjectOwnProperty;
  RuntimeCode[TRuntime.kCall] := RuntimeCall;
  RuntimeCode[TRuntime.kCollectGarbage] := RuntimeCollectGarbage;
  RuntimeCode[TRuntime.kMajorGCForCompilerTesting] := RuntimeCollectGarbage;
  RuntimeCode[TRuntime.kSharedGC] := RuntimeCollectGarbage;
  RuntimeCode[TRuntime.kPerformMicrotaskCheckpoint] := PerformMicrotaskCheckpoint;
  RuntimeCode[TRuntime.kEnqueueMicrotask] := EnqueueMicrotask_;
  RuntimeCode[TRuntime.kThrowStackOverflow] := RuntimeThrowStackOverflow;
end;

end.
