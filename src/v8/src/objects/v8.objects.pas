{ v8.objects - how values and objects lie in memory. After Chromium 150's v8/src/objects/*.h, instance-type.h, smi.h,
  tagged.h, map.h, js-objects.h, contexts.h and others. Copyright 2012 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  A value is a word of 32 bits: a whole number of 31 bits, whose lowest bit is 0, or the address of an object with 1
  added. All objects are below 4 GB; with V8_CAGE_BASE defined they are in 4 GB from CageBase on instead.
  What is different here:
  - Objects do not move, so that Pascal code may keep them in ordinary variables, and addresses can be hashes.
  - Only two kinds of elements are fast: any values, and those of typed arrays. Numbers with a fraction are objects.
  - Objects of a script have nothing but values in them. Whatever is raw is in an object of its own. }
unit v8.objects;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$packrecords c}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.elements_kind;

type
  TTagged = type LongWord;
  PTagged = ^TTagged;

const
  kTaggedSize = 4;
  kHeapObjectTag = 1;
  { the largest number an element of an array may have is one less }
  kMaxUInt32 = High(LongWord);
  { an array of so many more than there are is one whose length is not known }
  kAny = $FFFFFFF;
  kMaxSafeInteger = 9007199254740991.0;

type
  { The order matters to the functions below: strings, then other names, then what else a script can hold that is no
    object, then what it never sees, then its objects. The lowest bit of a string is 1 if its characters have two
    bytes }
  TInstanceType = (
    INTERNALIZED_ONE_BYTE_STRING, INTERNALIZED_TWO_BYTE_STRING, SEQ_ONE_BYTE_STRING, SEQ_TWO_BYTE_STRING,
    CONS_ONE_BYTE_STRING, CONS_TWO_BYTE_STRING, SLICED_ONE_BYTE_STRING, SLICED_TWO_BYTE_STRING,
    { it became another one, which is there only once }
    THIN_ONE_BYTE_STRING, THIN_TWO_BYTE_STRING,
    SYMBOL, HEAP_NUMBER, BIGINT, ODDBALL,
    MAP, FIXED_ARRAY, BYTE_ARRAY, NAME_DICTIONARY, GLOBAL_DICTIONARY, NUMBER_DICTIONARY, ORDERED_HASH_TABLE,
    EPHEMERON_TABLE, PROPERTY_CELL, FEEDBACK_CELL, CELL, ACCESSOR_PAIR, ACCESSOR_INFO, DESCRIPTOR_ARRAY,
    TRANSITION_ARRAY, PROTOTYPE_INFO, ENUM_CACHE, SCRIPT, SHARED_FUNCTION_INFO, SCOPE_INFO, BYTECODE_ARRAY,
    FEEDBACK_VECTOR, SLOPPY_ARGUMENTS_ELEMENTS, FOREIGN, WEAK_CELL,
    ARRAY_BOILERPLATE_DESCRIPTION, OBJECT_BOILERPLATE_DESCRIPTION, CLASS_BOILERPLATE, REG_EXP_BOILERPLATE_DESCRIPTION,
    TEMPLATE_OBJECT_DESCRIPTION, PROMISE_CAPABILITY, PROMISE_REACTION, MICROTASK, ASYNC_GENERATOR_REQUEST,
    SOURCE_TEXT_MODULE, SYNTHETIC_MODULE, MODULE_REQUEST, REG_EXP_DATA, IC_HANDLER, STACK_TRACE, STRUCT,
    { contexts }
    NATIVE_CONTEXT, SCRIPT_CONTEXT, MODULE_CONTEXT, FUNCTION_CONTEXT, EVAL_CONTEXT, BLOCK_CONTEXT, CATCH_CONTEXT,
    WITH_CONTEXT,
    { objects of scripts. The first two have ways of their own for everything }
    JS_PROXY, JS_MODULE_NAMESPACE, JS_GLOBAL_PROXY, JS_GLOBAL_OBJECT, JS_PRIMITIVE_WRAPPER, JS_ARRAY,
    JS_ARGUMENTS_OBJECT, JS_TYPED_ARRAY,
    { of the browser too, but one that has more than its properties: a list, or Window by the names in it }
    JS_SPECIAL_API_OBJECT,
    { from here on nothing is special about properties }
    JS_OBJECT, JS_ERROR, JS_DATE, JS_REG_EXP, JS_PROMISE, JS_MAP, JS_SET, JS_WEAK_MAP, JS_WEAK_SET, JS_WEAK_REF,
    JS_FINALIZATION_REGISTRY, JS_ARRAY_BUFFER, JS_SHARED_ARRAY_BUFFER, JS_DATA_VIEW, JS_GENERATOR_OBJECT,
    JS_ASYNC_FUNCTION_OBJECT, JS_ASYNC_GENERATOR_OBJECT, JS_ARRAY_ITERATOR, JS_STRING_ITERATOR, JS_MAP_ITERATOR,
    JS_SET_ITERATOR, JS_REG_EXP_STRING_ITERATOR, JS_ASYNC_FROM_SYNC_ITERATOR, JS_ITERATOR_HELPER,
    JS_WRAP_FOR_VALID_ITERATOR, JS_SYNC_DISPOSABLE_STACK, JS_ASYNC_DISPOSABLE_STACK, JS_RAW_JSON, JS_SHADOW_REALM,
    JS_TEMPORAL_DURATION, JS_TEMPORAL_INSTANT, JS_TEMPORAL_PLAIN_DATE, JS_TEMPORAL_PLAIN_DATE_TIME,
    JS_TEMPORAL_PLAIN_MONTH_DAY, JS_TEMPORAL_PLAIN_TIME, JS_TEMPORAL_PLAIN_YEAR_MONTH, JS_TEMPORAL_ZONED_DATE_TIME,
    JS_INTL_OBJECT,
    { an object of the browser }
    JS_API_OBJECT,
    { those that can be called }
    JS_BOUND_FUNCTION, JS_FUNCTION);

const
  FIRST_NONSTRING = TInstanceType.SYMBOL;
  FIRST_CONTEXT = TInstanceType.NATIVE_CONTEXT;
  LAST_CONTEXT = TInstanceType.WITH_CONTEXT;
  FIRST_JS_RECEIVER = TInstanceType.JS_PROXY;
  LAST_SPECIAL_RECEIVER = TInstanceType.JS_SPECIAL_API_OBJECT;

type
  { what of an object the garbage collector looks at }
  TVisitorKind = (
    { TaggedStart up to TaggedEnd of its map }
    kFixed,
    { Length values behind the header }
    kArray,
    { TaggedEnd as in kFixed, and what it says is not enough to keep }
    kWeakCell, kEphemeronTable,
    { as in kFixed, and it belongs to an object of the other heap: see EmbedderHooks in v8.heap }
    kApiObject);

  TMapFlag = (kIsCallable, kIsConstructor, kIsExtensible, kIsDictionaryMap, kIsUndetectable, kIsPrototypeMap,
    { an object with this map is the prototype of another one that a cache knows of }
    kIsUsedByCaches,
    { it has Symbol.toStringTag or the like, or toString cannot be sure }
    kMayHaveInterestingProperties, kHasPrototypeSlot, kIsAccessCheckNeeded, kHasNamedInterceptor,
    kHasIndexedInterceptor);
  TMapFlags = set of TMapFlag;

  PMap = ^TMap;
  TMap = record
    Map: TTagged;
    Prototype: TTagged;
    { the function whose objects have it, or the map that it grew from }
    ConstructorOrBackPointer: TTagged;
    Descriptors: TTagged;
    { TRANSITION_ARRAY, or 0 }
    Transitions: TTagged;
    { of an object that is a prototype: a PROTOTYPE_INFO, or 0 }
    PrototypeInfo: TTagged;
    NativeContext: TTagged;
    { in bytes. 0 if it is not the same for all. It must stay the first one that is no value }
    InstanceSize: Word;
    TaggedStart, TaggedEnd: Word;
    { where in the object properties begin, in bytes, and how many it has room for }
    InObjectOffset, InObjectCount: Word;
    OwnDescriptorCount: Word;
    { fields that are in use, in the object and in its property array }
    FieldCount: Word;
    InstanceType: TInstanceType;
    Visitor: TVisitorKind;
    ElementsKind: TElementsKind;
    Flags: TMapFlags;
  end;

  POddball = ^TOddball;
  TOddball = record
    Map: TTagged;
    ToNumber: TTagged;
    ToString: TTagged;
    TypeOf: TTagged;
  end;

  PHeapNumber = ^THeapNumber;
  THeapNumber = record
    Map: TTagged;
    Padding: LongWord;
    Value: Double;
  end;

  { digits of 32 bits, the lowest first. The highest is not 0 }
  PBigInt = ^TBigInt;
  TBigInt = record
    Map: TTagged;
    Length: LongInt;
    IsNegative: LongBool;
    Digits: array[0..kAny] of LongWord;
  end;

  { of strings and symbols }
  PName = ^TName;
  TName = record
    Map: TTagged;
    { 0 if it is not known yet. The lowest bit is 1 if it is, and the next one if the string is the number of an element
      of an array }
    Hash: LongWord;
  end;

  PSymbol = ^TSymbol;
  TSymbol = record
    Map: TTagged;
    Hash: LongWord;
    { bits: see kSymbolIs... }
    Flags: LongWord;
    Description: TTagged;
  end;

  PString = ^TString;
  TString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
  end;

  POneByteString = ^TOneByteString;
  TOneByteString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
    Chars: array[0..kAny] of Byte;
  end;

  PTwoByteString = ^TTwoByteString;
  TTwoByteString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
    Chars: array[0..kAny] of WideChar;
  end;

  PConsString = ^TConsString;
  TConsString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
    { once it is written out in one piece the second one is empty }
    First, Second: TTagged;
  end;

  PSlicedString = ^TSlicedString;
  TSlicedString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
    { a whole one }
    Parent: TTagged;
    { a small number }
    Offset: TTagged;
  end;

  PThinString = ^TThinString;
  TThinString = record
    Map: TTagged;
    Hash: LongWord;
    Length: LongInt;
    Actual: TTagged;
  end;

  { also of contexts, hash tables, feedback vectors and others }
  PFixedArray = ^TFixedArray;
  TFixedArray = record
    Map: TTagged;
    Length: LongInt;
    Items: array[0..kAny] of TTagged;
  end;

  PByteArray = ^TByteArray;
  TByteArray = record
    Map: TTagged;
    Length: LongInt;
    Bytes: array[0..kAny] of Byte;
  end;

  { of a variable that is a property of the global object }
  PPropertyCell = ^TPropertyCell;
  TPropertyCell = record
    Map: TTagged;
    Name, Value, Details: TTagged;
  end;

  { also CELL }
  PFeedbackCell = ^TFeedbackCell;
  TFeedbackCell = record
    Map: TTagged;
    Value: TTagged;
  end;

  { null if there is none }
  PAccessorPair = ^TAccessorPair;
  TAccessorPair = record
    Map: TTagged;
    Getter, Setter: TTagged;
  end;

  { a property that looks like one with a value, but is read and written by functions of Pascal }
  PAccessorInfo = ^TAccessorInfo;
  TAccessorInfo = record
    Map: TTagged;
    Name: TTagged;
    { a small number: which functions }
    Id: TTagged;
  end;

  PPrototypeInfo = ^TPrototypeInfo;
  TPrototypeInfo = record
    Map: TTagged;
    { the map of objects that Object.create makes with it, or 0 }
    ObjectCreateMap: TTagged;
  end;

  PScript = ^TScript;
  TScript = record
    Map: TTagged;
    Source, Name, Id: TTagged;
    { a FIXED_ARRAY with where each line ends, or 0 until it is asked for }
    LineEnds: TTagged;
    { from the numbers of its functions to SHARED_FUNCTION_INFO }
    SharedFunctions: TTagged;
    SourceUrl, SourceMappingUrl: TTagged;
    { of an eval: where it was called }
    EvalFromShared, EvalFromPosition: TTagged;
    LineOffset, ColumnOffset: TTagged;
    { by which the browser knows it }
    HostDefinedOptions: TTagged;
    { the arguments of a function that is made from its body, or 0 }
    WrappedArguments: TTagged;
    { small numbers: bits }
    Flags: TTagged;
  end;

  TSharedFlag = (kIsStrict, kIsNative, kIsToplevel, kIsAnonymousExpression, kHasDuplicateParameters,
    kClassScopeHasPrivateBrand, kRequiresInstanceMembersInitializer, kHasStaticPrivateMethodsOrAccessors,
    kNameShouldPrintAsAnonymous, kIsEval, kHasSimpleParameters, kPrivateNameLookupSkipsOuterClass,
    kHasBeenCompiled, kIsHoistedInContext, kIsApiFunction);
  TSharedFlags = set of TSharedFlag;

  PSharedFunctionInfo = ^TSharedFunctionInfo;
  TSharedFunctionInfo = record
    Map: TTagged;
    { empty if it has none. The other one is what it was given to }
    Name, InferredName: TTagged;
    { BYTECODE_ARRAY, or the number of a built-in function as a small number, or 0 if it is not compiled yet }
    FunctionData: TTagged;
    { its own if it is compiled, or else 0 }
    ScopeInfo: TTagged;
    { of the scope around it, or 0 }
    OuterScopeInfo: TTagged;
    { SCRIPT, or 0 }
    Script: TTagged;
    { a BYTE_ARRAY with the kinds of places for feedback }
    FeedbackMetadata: TTagged;
    { of a class: what its members and theirs become, or 0 }
    Extra: TTagged;
    StartPosition, EndPosition, FunctionTokenPosition: LongInt;
    LiteralId: LongInt;
    { what .length says, and how many the frame has room for, without the receiver }
    Length, FormalParameterCount: Word;
    ExpectedPropertyCount: Word;
    ClosureCount: Word;
    { TFunctionKind and TFunctionSyntaxKind }
    Kind, SyntaxKind: Byte;
    Flags: TSharedFlags;
  end;

  PScopeInfo = ^TScopeInfoRecord;
  TScopeInfoRecord = record
    Map: TTagged;
    { SCOPE_INFO, or 0 }
    Outer: TTagged;
    { FIXED_ARRAYs of the variables in its context: names, and small numbers with their modes }
    LocalNames, LocalInfos: TTagged;
    { of the function, and where it is within itself }
    FunctionName, InferredName: TTagged;
    SavedClassVariable: TTagged;
    { of a module: what V8 calls SourceTextModuleInfo, and three values for each variable }
    ModuleInfo, ModuleVariables: TTagged;
    StartPosition, EndPosition, EvalPosition: LongInt;
    ReceiverContextSlot, FunctionContextSlot, SavedClassVariableIndex, ContextLength: LongInt;
    ParameterCount: LongInt;
    ScopeType, FunctionKind: Byte;
    { bits: see v8.scope_info }
    Flags: Word;
  end;

  PBytecodeArray = ^TBytecodeArray;
  TBytecodeArray = record
    Map: TTagged;
    Constants: TTagged;
    { BYTE_ARRAYs: THandlerEntry, and what V8 packs positions into }
    Handlers, Positions: TTagged;
    Length: LongInt;
    RegisterCount: LongInt;
    ParameterCount: Word;
    { -2147483648 if there is none }
    NewTargetOrGenerator: LongInt;
    { of v8.baseline_compiler: how often it has run, where its machine code is or 0, and whether that still counts }
    Heat: LongInt;
    Machine: LongWord;
    Round: LongInt;
    { a TQuickCall }
    QuickCall: LongInt;
    Bytes: array[0..kAny] of Byte;
  end;

  PHandlerEntry = ^THandlerEntry;
  THandlerEntry = record
    Start, Stop, Target, Context: LongInt;
    Prediction: LongInt;
  end;

  { something outside of the heap. When the object goes, what is there is given back }
  PForeign = ^TForeign;
  TForeign = record
    Map: TTagged;
    { which function gives it back }
    Kind: LongInt;
    Address: Pointer;
    { in bytes }
    Size: PtrUInt;
  end;

  PWeakCell = ^TWeakCell;
  TWeakCell = record
    Map: TTagged;
    Registry, Holdings, Next, Previous: TTagged;
    { these do not keep them alive. undefined once they are gone }
    Target, UnregisterToken: TTagged;
  end;

  { the first ones are small numbers, the others depend on them }
  PMicrotask = ^TMicrotask;
  TMicrotask = record
    Map: TTagged;
    Kind: TTagged;
    Context, Callable, Argument, PromiseOrCapability, Then_: TTagged;
  end;

  PPromiseCapability = ^TPromiseCapability;
  TPromiseCapability = record
    Map: TTagged;
    Promise, Resolve, Reject: TTagged;
  end;

  PPromiseReaction = ^TPromiseReaction;
  TPromiseReaction = record
    Map: TTagged;
    Next, FulfillHandler, RejectHandler, PromiseOrCapability, Context: TTagged;
  end;

  PStruct = ^TStruct;
  TStruct = record
    Map: TTagged;
    Fields: array[0..kAny] of TTagged;
  end;

  { --- objects of scripts --- }

  PJSObject = ^TJSObject;
  TJSObject = record
    Map: TTagged;
    { FIXED_ARRAY, NAME_DICTIONARY or GLOBAL_DICTIONARY }
    Properties: TTagged;
    { FIXED_ARRAY, NUMBER_DICTIONARY or SLOPPY_ARGUMENTS_ELEMENTS }
    Elements: TTagged;
    { what there is more depends on its type. Then come its properties }
    Fields: array[0..kAny] of TTagged;
  end;

  PJSProxy = ^TJSProxy;
  TJSProxy = record
    Map, Properties, Elements: TTagged;
    { null once it is revoked }
    Handler, Target: TTagged;
  end;

  PJSModuleNamespace = ^TJSModuleNamespace;
  TJSModuleNamespace = record
    Map, Properties, Elements: TTagged;
    Module: TTagged;
    { from names to cells, and the names in order }
    ExportTable, Names: TTagged;
    { Symbol.toStringTag }
    ToStringTag: TTagged;
  end;

  TModuleStatus = (kUnlinked, kPreLinking, kLinking, kLinked, kEvaluating, kEvaluatingAsync, kEvaluated, kErrored);

  { SOURCE_TEXT_MODULE and SYNTHETIC_MODULE. The first two are lists of CELLs: v8.runtime_scopes knows them }
  PModule = ^TModule;
  TModule = record
    Map: TTagged;
    RegularExports, RegularImports: TTagged;
    { NAME_DICTIONARY from names to CELLs, or to entries of what a module has, until it is known where that is }
    ExportTable: TTagged;
    { a CELL with the namespace, which is undefined until somebody wants it. Or 0 }
    Namespace: TTagged;
    { why it failed }
    Exception: TTagged;
    { settled when it has run. 0 if nobody asked for this module itself }
    Promise: TTagged;
    Name: TTagged;
    { SHARED_FUNCTION_INFO, and from linking on its generator }
    Shared_, Code: TTagged;
    { the modules that it imports from, in the order of its requests }
    Requested: TTagged;
    { import.meta, or 0 }
    ImportMeta: TTagged;
    { the first one of those that import each other }
    CycleRoot: TTagged;
    { an array: those that wait until this one has run }
    AsyncParents: TTagged;
    { of a SYNTHETIC_MODULE: its export default }
    DefaultValue: TTagged;
    { the next one in the chain of those on the way }
    Below: TTagged;
    Status: TModuleStatus;
    DfsIndex, DfsAncestorIndex: LongInt;
    PendingAsyncDependencies: LongInt;
    { when it began to wait, among all; or one of the two numbers below }
    AsyncEvaluationOrdinal: LongInt;
  end;

  { the global object is its prototype }
  PJSGlobalObject = ^TJSGlobalObject;
  TJSGlobalObject = record
    Map, Properties, Elements: TTagged;
    NativeContext: TTagged;
    GlobalProxy: TTagged;
  end;

  { of the browser. If it can be called, that is a call of CallHandler }
  PJSApiObject = ^TJSApiObject;
  TJSApiObject = record
    Map, Properties, Elements: TTagged;
    CallHandler: TTagged;
    { a small number: which object of the browser it stands for }
    Embedded: TTagged;
  end;

  { also of dates, and of whatever has one value }
  PJSPrimitiveWrapper = ^TJSPrimitiveWrapper;
  TJSPrimitiveWrapper = record
    Map, Properties, Elements: TTagged;
    Value: TTagged;
  end;

  PJSArray = ^TJSArray;
  TJSArray = record
    Map, Properties, Elements: TTagged;
    { a number }
    Length: TTagged;
  end;

  PJSFunction = ^TJSFunction;
  TJSFunction = record
    Map, Properties, Elements: TTagged;
    Shared, Context: TTagged;
    { its value is a FEEDBACK_VECTOR, or 0 before the first call }
    FeedbackCell: TTagged;
    { the value of its property prototype, or the map of the objects that it makes, which has it, or the hole }
    PrototypeOrInitialMap: TTagged;
  end;

  PJSBoundFunction = ^TJSBoundFunction;
  TJSBoundFunction = record
    Map, Properties, Elements: TTagged;
    Target, BoundThis, BoundArguments: TTagged;
  end;

  PJSRegExp = ^TJSRegExp;
  TJSRegExp = record
    Map, Properties, Elements: TTagged;
    { REG_EXP_DATA }
    Data: TTagged;
    Source, Flags: TTagged;
    { its first property }
    LastIndex: TTagged;
  end;

  { of ORDERED_HASH_TABLE or EPHEMERON_TABLE }
  PJSCollection = ^TJSCollection;
  TJSCollection = record
    Map, Properties, Elements: TTagged;
    Table: TTagged;
  end;

  { DisposableStack and AsyncDisposableStack }
  PJSDisposableStack = ^TJSDisposableStack;
  TJSDisposableStack = record
    Map, Properties, Elements: TTagged;
    { a FIXED_ARRAY, of which Count are used: see v8.builtins_disposable_stack }
    Resources, Count, Flags: TTagged;
    { what was thrown so far, or the hole }
    Error: TTagged;
  end;

  PJSCollectionIterator = ^TJSCollectionIterator;
  TJSCollectionIterator = record
    Map, Properties, Elements: TTagged;
    Table: TTagged;
    Index, Kind: TTagged;
  end;

  PJSFinalizationRegistry = ^TJSFinalizationRegistry;
  TJSFinalizationRegistry = record
    Map, Properties, Elements: TTagged;
    NativeContext, Cleanup: TTagged;
    { lists of WEAK_CELL, or undefined }
    ActiveCells, ClearedCells: TTagged;
    IsScheduled: TTagged;
  end;

  { also JS_SHARED_ARRAY_BUFFER }
  PJSArrayBuffer = ^TJSArrayBuffer;
  TJSArrayBuffer = record
    Map, Properties, Elements: TTagged;
    { FOREIGN, or 0 if it has none or lost it }
    Store: TTagged;
    ByteLength, MaxByteLength: TTagged;
    DetachKey: TTagged;
    { bits, as a small number: see kBufferIs... }
    Flags: TTagged;
  end;

  { also JS_DATA_VIEW }
  PJSTypedArray = ^TJSTypedArray;
  TJSTypedArray = record
    Map, Properties, Elements: TTagged;
    Buffer: TTagged;
    { Length is counted in elements, and is undefined if it follows that of the buffer }
    ByteOffset, ByteLength, Length: TTagged;
  end;

  PJSPromise = ^TJSPromise;
  TJSPromise = record
    Map, Properties, Elements: TTagged;
    { a list of PROMISE_REACTION, or its value }
    ReactionsOrResult: TTagged;
    { bits, as a small number: see v8.promise }
    Flags: TTagged;
  end;

  PJSGeneratorObject = ^TJSGeneratorObject;
  TJSGeneratorObject = record
    Map, Properties, Elements: TTagged;
    Function_, Context, Receiver: TTagged;
    { what it is given when it goes on. Until then where it waits }
    Input: TTagged;
    ResumeMode: TTagged;
    { kGeneratorExecuting, kGeneratorClosed, or where it goes on }
    Continuation: TTagged;
    ParametersAndRegisters: TTagged;
    { of an asynchronous function: what it returned. Of an asynchronous generator: a list of ASYNC_GENERATOR_REQUEST }
    PromiseOrQueue: TTagged;
    IsAwaiting: TTagged;
  end;

  PJSArrayIterator = ^TJSArrayIterator;
  TJSArrayIterator = record
    Map, Properties, Elements: TTagged;
    { undefined once it is at the end }
    Iterated: TTagged;
    NextIndex: TTagged;
    Kind: TTagged;
  end;

const
  kMaxStringLength = 536870888;

  kFixedArrayHeaderSize = 8;
  kByteArrayHeaderSize = 8;
  kStringHeaderSize = 12;
  kJSObjectHeaderSize = 12;
  kBigIntHeaderSize = 12;

  { of a hash }
  kHashIsKnown = 1;
  kHashIsIndex = 2;
  { above these the hash itself or, if it is one, the number }
  kHashShift = 2;

  { of symbols }
  kSymbolIsPrivate = 1;
  { # and a name }
  kSymbolIsPrivateName = 2;
  kSymbolIsPrivateBrand = 4;
  kSymbolIsWellKnown = 8;
  { made by Symbol.for }
  kSymbolIsInRegistry = 16;
  kSymbolIsInteresting = 32;

  kBufferIsDetachable = 1;
  kBufferWasDetached = 2;
  kBufferIsShared = 4;
  kBufferIsResizable = 8;
  kBufferIsImmutable = 16;

  kGeneratorExecuting = -2;
  kGeneratorClosed = -1;

  kNoNewTargetRegister = Low(LongInt);

{$ifdef V8_CAGE_BASE}
var
  CageBase: PByte;
{$endif}

{ --- small numbers --- }

function IsSmi(V: TTagged): Boolean; inline;
function AreSmis(A, B: TTagged): Boolean; inline;
function SmiValue(V: TTagged): LongInt; inline;
{ of a number that fits }
const
  { nothing at all, not even undefined: for arguments of messages }
  kNoArgument = TTagged(1);

function Smi(Value: LongInt): TTagged; inline;
function IsValidSmi(Value: Int64): Boolean; inline;

{ --- objects --- }

function At(V: TTagged): Pointer; inline;
function TaggedOf(P: Pointer): TTagged; inline;
function MapOf(V: TTagged): PMap; inline;
{ of an object, not of a small number }
function TypeOf(V: TTagged): TInstanceType; inline;
{ this one asks both }
function HasType(V: TTagged; InstanceType: TInstanceType): Boolean; inline;

{ the first three may be asked of any value }
function IsString(V: TTagged): Boolean; inline;
function IsName(V: TTagged): Boolean; inline;
function IsReceiver(V: TTagged): Boolean; inline;
function IsSymbol(V: TTagged): Boolean; inline;
function IsNumber(V: TTagged): Boolean; inline;
function IsHeapNumber(V: TTagged): Boolean; inline;
function IsBigInt(V: TTagged): Boolean; inline;
function IsCallable(V: TTagged): Boolean; inline;
function IsConstructor(V: TTagged): Boolean; inline;
function IsJSFunction(V: TTagged): Boolean; inline;
function IsJSArray(V: TTagged): Boolean; inline;
function IsContextType(InstanceType: TInstanceType): Boolean; inline;
function IsUniqueName(V: TTagged): Boolean; inline;
function IsInternalized(InstanceType: TInstanceType): Boolean; inline;

{ of a small number or HEAP_NUMBER }
function NumberValue(V: TTagged): Double; inline;

function FixedArray(V: TTagged): PFixedArray; inline;
function JSObject(V: TTagged): PJSObject; inline;
function JSFunction(V: TTagged): PJSFunction; inline;
function Shared(V: TTagged): PSharedFunctionInfo; inline;
function StringLength(V: TTagged): LongInt; inline;
{ where the values of a map's type begin }
function ObjectField(V: TTagged; Offset: LongInt): PTagged; inline;

implementation

{ Every value of JavaScript takes 32 bits. If the lowest one is 0, the others are a whole number of 31 bits. If it is 1,
  they are the address of an object, which itself is always a multiple of 8. }
function IsSmi(V: TTagged): Boolean;
begin
  Result := V and 1 = 0;
end;

function AreSmis(A, B: TTagged): Boolean;
begin
  Result := (A or B) and 1 = 0;
end;

{ An arithmetic shift, which keeps the sign. }
function SmiValue(V: TTagged): LongInt;
begin
  Result := SarLongint(LongInt(V), 1);
end;

function Smi(Value: LongInt): TTagged;
begin
  Result := TTagged(LongWord(Value) shl 1);
end;

function IsValidSmi(Value: Int64): Boolean;
begin
  Result := (Value >= -1073741824) and (Value <= 1073741823);
end;

{ From a value to the object in memory. }
function At(V: TTagged): Pointer;
begin
  {$ifdef V8_CAGE_BASE}
  Result := CageBase + (LongWord(V) - 1);
  {$else}
  Result := Pointer(PtrUInt(V) - 1);
  {$endif}
end;

function TaggedOf(P: Pointer): TTagged;
begin
  {$ifdef V8_CAGE_BASE}
  Result := TTagged(LongWord(PByte(P) - CageBase) + 1);
  {$else}
  Result := TTagged(LongWord(PtrUInt(P)) + 1);
  {$endif}
end;

{ The first word of every object is its map, which says what kind it is and where its fields are. }
function MapOf(V: TTagged): PMap;
begin
  Result := At(PTagged(At(V))^);
end;

function TypeOf(V: TTagged): TInstanceType;
begin
  Result := MapOf(V).InstanceType;
end;

function HasType(V: TTagged; InstanceType: TInstanceType): Boolean;
begin
  Result := (V and 1 <> 0) and (MapOf(V).InstanceType = InstanceType);
end;

{ The numbers of the kinds are in such an order that one comparison is enough: all strings come first, and all objects
  that a script can have properties on come last. }
function IsString(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (MapOf(V).InstanceType < FIRST_NONSTRING);
end;

function IsName(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (MapOf(V).InstanceType <= TInstanceType.SYMBOL);
end;

function IsReceiver(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (MapOf(V).InstanceType >= FIRST_JS_RECEIVER);
end;

function IsSymbol(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.SYMBOL);
end;

function IsNumber(V: TTagged): Boolean;
begin
  Result := (V and 1 = 0) or (MapOf(V).InstanceType = TInstanceType.HEAP_NUMBER);
end;

function IsHeapNumber(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.HEAP_NUMBER);
end;

function IsBigInt(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.BIGINT);
end;

function IsCallable(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (TMapFlag.kIsCallable in MapOf(V).Flags);
end;

function IsConstructor(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (TMapFlag.kIsConstructor in MapOf(V).Flags);
end;

function IsJSFunction(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.JS_FUNCTION);
end;

function IsJSArray(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.JS_ARRAY);
end;

function IsContextType(InstanceType: TInstanceType): Boolean;
begin
  Result := (InstanceType >= FIRST_CONTEXT) and (InstanceType <= LAST_CONTEXT);
end;

{ Of each internalized string there is only one, so two of them are equal exactly if they are at the same address. }
function IsInternalized(InstanceType: TInstanceType): Boolean;
begin
  Result := InstanceType <= TInstanceType.INTERNALIZED_TWO_BYTE_STRING;
end;

function IsUniqueName(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (IsInternalized(TypeOf(V)) or (TypeOf(V) = TInstanceType.SYMBOL));
end;

{ Fractions and large numbers are objects with a Double in them. }
function NumberValue(V: TTagged): Double;
begin
  if V and 1 = 0 then
    Result := SmiValue(V)
  else
    Result := PHeapNumber(At(V)).Value;
end;

function FixedArray(V: TTagged): PFixedArray;
begin
  Result := At(V);
end;

function JSObject(V: TTagged): PJSObject;
begin
  Result := At(V);
end;

function JSFunction(V: TTagged): PJSFunction;
begin
  Result := At(V);
end;

function Shared(V: TTagged): PSharedFunctionInfo;
begin
  Result := At(V);
end;

function StringLength(V: TTagged): LongInt;
begin
  Result := PString(At(V)).Length;
end;

{ Offset is in bytes from the beginning of the object. }
function ObjectField(V: TTagged; Offset: LongInt): PTagged;
begin
  Result := PTagged(PByte(At(V)) + Offset);
end;

end.
