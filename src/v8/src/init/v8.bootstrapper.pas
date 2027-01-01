{ v8.bootstrapper - makes what a script finds when it begins: the global object, and all prototypes and functions that
  are built in. After Chromium 150's v8/src/init/bootstrapper.cc. Copyright 2014 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: V8 does this once when it is built, and keeps a picture of the heap. }
unit v8.bootstrapper;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ once, before anything else. What it needs of the heap stays }
procedure InitializeV8;
{ a NATIVE_CONTEXT: what a page has to itself. It becomes the current one. GlobalProxy is the global object that scripts
  see of a page that is no more, if another one takes its place }
function CreateNativeContext(GlobalProxy: TTagged = 0): TTagged;
{ the global object that scripts see has nothing any more }
procedure DetachGlobal(Context: TTagged);
{ and gives it back to one that had it before }
procedure AttachGlobal(Context: TTagged);
{ runs a script in the current page. The result is that of its last statement. It throws }
function RunScript(Source, Name: TTagged): TTagged;

implementation

uses
  v8.builtins, v8.builtins_array, v8.builtins_array_buffer, v8.builtins_async, v8.builtins_callsite,
    v8.builtins_collections,
  v8.builtins_console, v8.builtins_date, v8.builtins_disposable_stack, v8.builtins_error, v8.builtins_function,
    v8.builtins_intl, v8.builtins_iterator,
  v8.builtins_json, v8.builtins_math, v8.builtins_number, v8.builtins_object, v8.builtins_promise,
  v8.builtins_reflect, v8.builtins_regexp, v8.builtins_string, v8.builtins_symbol, v8.builtins_temporal,
    v8.builtins_typed_array,
  v8.builtins_uri, v8.compilation_cache, v8.compiler, v8.contexts, v8.dictionary,
  v8.globals, v8.heap, v8.install, v8.interpreter, v8.isolate, v8.js_objects, v8.map, v8.message_template,
  v8.messages, v8.object_, v8.roots, v8.runtime_scopes, v8.scope_info,
  v8.source_text_module, v8.string_;

var
  IsInitialized: Boolean;

{ These things belong to no page: maps, names that are often needed, and tables. }
procedure InitializeV8;
begin
  if IsInitialized then
    Exit;
  IsInitialized := True;
  InitializeStacks;
  InitializeRoots;
  InitializeMessages;
  InitializeInterpreter;
  InitializeModules;
end;

{ Function.prototype is a function too, and does nothing. }
function EmptyFunction(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
end;

{ For arguments.callee and the like, which strict mode forbids. }
function ThrowRestricted(const A: TArguments): TTagged;
begin
  ThrowTypeError(TMessageTemplate.kStrictPoisonPill);
  Result := 0;
end;

const
  kConstructorFlags = [TMapFlag.kIsExtensible, TMapFlag.kIsCallable, TMapFlag.kIsConstructor];
  kFunctionFlags = [TMapFlag.kIsExtensible, TMapFlag.kIsCallable];

{  }
function FunctionMap(Prototype: TTagged; Flags: TMapFlags; HasPrototype: Boolean; PrototypeAttributes: LongInt):
  TTagged;
begin
  Result := NewMap(TInstanceType.JS_FUNCTION, SizeOf(TJSFunction), 0, Prototype, Flags);
  { Every function has its length and its name, always in this order, and most never have them read. So nothing is
    stored for them. }
  Result := MapWithProperty(Result, Str[sLength], True, kDontEnum or kReadOnly, NewNativeInfo(Str[sLength],
    Ord(TNativeProperty.kFunctionLength)));
  Result := MapWithProperty(Result, Str[sName], True, kDontEnum or kReadOnly, NewNativeInfo(Str[sName],
    Ord(TNativeProperty.kFunctionName)));
  if HasPrototype then
    Result := MapWithProperty(Result, Str[sPrototype], True, PrototypeAttributes, NewNativeInfo(Str[sPrototype],
      Ord(TNativeProperty.kFunctionPrototype)));
end;

{ One map for each kind of function: with or without a prototype, strict or not, async, generator, class. All later
  functions share them. }
procedure MakeFunctionMaps;
var
  Root, P, Generators, AsyncGenerators, Asyncs: TTagged;

  procedure Make(Slot: TNativeSlot; Prototype: TTagged; Flags: TMapFlags; HasPrototype: Boolean;
    PrototypeAttributes: LongInt);
  begin
    SetNative(Slot, FunctionMap(Prototype, Flags, HasPrototype, PrototypeAttributes));
  end;

begin
  Root := Native(TNativeSlot.sObjectPrototype);
  { Function.prototype is a function too }
  P := NewFunctionWithMap(FunctionMap(Root, kFunctionFlags, False, 0), NewSharedFunctionInfo(EmptyString,
    Smi(RegisterBuiltin(EmptyFunction)), TFunctionKind.kNormalFunction), CurrentNativeContext, 0);
  Shared(JSFunction(P).Shared).Flags := [TSharedFlag.kIsStrict, TSharedFlag.kIsNative, TSharedFlag.kHasBeenCompiled];
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sFunctionPrototype, P);
  Generators := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sGeneratorFunctionPrototype, Generators);
  AsyncGenerators := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sAsyncGeneratorFunctionPrototype, AsyncGenerators);
  Asyncs := NewObjectWithPrototype(P);
  SetNative(TNativeSlot.sAsyncFunctionPrototype, Asyncs);

  Make(TNativeSlot.sSloppyFunctionMap, P, kConstructorFlags, True, kDontEnum or kDontDelete);
  Make(TNativeSlot.sStrictFunctionMap, P, kConstructorFlags, True, kDontEnum or kDontDelete);
  Make(TNativeSlot.sClassFunctionMap, P, kConstructorFlags, True, kDontEnum or kDontDelete or kReadOnly);
  Make(TNativeSlot.sBuiltinConstructorMap, P, kConstructorFlags, True, kDontEnum or kDontDelete or kReadOnly);
  Make(TNativeSlot.sBuiltinConstructorWithoutPrototypeMap, P, kConstructorFlags, False, 0);
  Make(TNativeSlot.sBuiltinFunctionMap, P, kFunctionFlags, False, 0);
  Make(TNativeSlot.sSloppyFunctionWithoutPrototypeMap, P, kFunctionFlags, False, 0);
  Make(TNativeSlot.sStrictFunctionWithoutPrototypeMap, P, kFunctionFlags, False, 0);
  Make(TNativeSlot.sAsyncFunctionMap, Asyncs, kFunctionFlags, False, 0);
  Make(TNativeSlot.sGeneratorFunctionMap, Generators, kFunctionFlags, True, kDontEnum or kDontDelete);
  Make(TNativeSlot.sAsyncGeneratorFunctionMap, AsyncGenerators, kFunctionFlags, True, kDontEnum or kDontDelete);
  SetNative(TNativeSlot.sBoundFunctionMap, NewMap(TInstanceType.JS_BOUND_FUNCTION, SizeOf(TJSBoundFunction), 2, P,
    kFunctionFlags));
  SetNative(TNativeSlot.sBoundConstructorMap, NewMap(TInstanceType.JS_BOUND_FUNCTION, SizeOf(TJSBoundFunction), 2, P,
    kConstructorFlags));
  SetNative(TNativeSlot.sProxyMap, NewMap(TInstanceType.JS_PROXY, SizeOf(TJSProxy), 0, NullValue));
  SetNative(TNativeSlot.sProxyCallableMap, NewMap(TInstanceType.JS_PROXY, SizeOf(TJSProxy), 0, NullValue,
    kFunctionFlags));
  SetNative(TNativeSlot.sProxyConstructorMap, NewMap(TInstanceType.JS_PROXY, SizeOf(TJSProxy), 0, NullValue,
    kConstructorFlags));
end;

{ Maps for objects that the engine itself makes over and over, such as the results of iterators and regular expressions.
  With a map that is there already they are made at once. }
procedure MakeOtherMaps;
var
  Root, Map: TTagged;

  function Plain(const Names: array of TRootString; Attributes: LongInt = kNoAttributes): TTagged;
  var
    I: LongInt;
  begin
    Result := NewMap(TInstanceType.JS_OBJECT, kJSObjectHeaderSize, Length(Names), Root);
    for I := 0 to High(Names) do
      Result := MapWithProperty(Result, Str[Names[I]], False, Attributes);
  end;

begin
  Root := Native(TNativeSlot.sObjectPrototype);
  SetNative(TNativeSlot.sObjectNullPrototypeMap, NewMap(TInstanceType.JS_OBJECT, kJSObjectHeaderSize, 4, NullValue));
  SetNative(TNativeSlot.sIteratorResultMap, Plain([sValue, sDone]));
  SetNative(TNativeSlot.sDataDescriptorMap, Plain([sValue, sWritable, sEnumerable, sConfigurable]));
  SetNative(TNativeSlot.sAccessorDescriptorMap, Plain([sGet, sSet, sEnumerable, sConfigurable]));

  Map := NewMap(TInstanceType.JS_MODULE_NAMESPACE, SizeOf(TJSModuleNamespace) - kTaggedSize, 1, NullValue, []);
  SetNative(TNativeSlot.sModuleNamespaceMap, MapWithProperty(Map, Sym[yToStringTag], False, kDontEnum or kReadOnly or
    kDontDelete));

  Map := NewMap(TInstanceType.JS_ARGUMENTS_OBJECT, kJSObjectHeaderSize, 3, Root);
  Map := MapWithProperty(Map, Str[sLength], False, kDontEnum);
  SetNative(TNativeSlot.sSloppyArgumentsMap, MapWithProperty(MapWithProperty(Map, Str[sCallee], False, kDontEnum),
    Sym[yIterator], False, kDontEnum));
  SetNative(TNativeSlot.sStrictArgumentsMap, MapWithProperty(MapWithProperty(Map, Str[sCallee], True, kDontEnum or
    kDontDelete), Sym[yIterator], False, kDontEnum));
end;

{ There are two objects. G holds the names. Scripts only ever see the proxy in front of it, which stays the same when a
  frame gets another page, while G goes with the old one. }
procedure MakeGlobalObject(Proxy: TTagged);
var
  G, Map: TTagged;
begin
  Map := NewMap(TInstanceType.JS_GLOBAL_OBJECT, SizeOf(TJSGlobalObject), 0, Native(TNativeSlot.sObjectPrototype),
    [TMapFlag.kIsExtensible, TMapFlag.kIsDictionaryMap]);
  G := NewJSObjectFromMap(Map);
  JSObject(G).Properties := NewDictionary(TInstanceType.GLOBAL_DICTIONARY, 128);
  PJSGlobalObject(At(G)).NativeContext := CurrentNativeContext;
  MakePrototypeMap(G);
  Map := NewMap(TInstanceType.JS_GLOBAL_PROXY, kJSObjectHeaderSize + kTaggedSize, 0, G, [TMapFlag.kIsExtensible,
    TMapFlag.kIsAccessCheckNeeded]);
  if Proxy = 0 then
    Proxy := NewJSObjectFromMap(Map)
  else
    ReplaceMap(Proxy, Map);
  JSObject(Proxy).Fields[0] := CurrentNativeContext;
  PJSGlobalObject(At(G)).GlobalProxy := Proxy;
  SetNative(TNativeSlot.sGlobalObject, G);
  SetNative(TNativeSlot.sGlobalProxy, Proxy);
end;

procedure AttachGlobal(Context: TTagged);
var
  Proxy: TTagged;
begin
  Proxy := NativeOf(Context, TNativeSlot.sGlobalProxy);
  ReplaceMap(Proxy, NewMap(TInstanceType.JS_GLOBAL_PROXY, kJSObjectHeaderSize + kTaggedSize, 0,
    NativeOf(Context, TNativeSlot.sGlobalObject), [TMapFlag.kIsExtensible, TMapFlag.kIsAccessCheckNeeded]));
  JSObject(Proxy).Fields[0] := Context;
end;

procedure DetachGlobal(Context: TTagged);
begin
  ReplaceMap(NativeOf(Context, TNativeSlot.sGlobalProxy), NewMap(TInstanceType.JS_GLOBAL_PROXY, kJSObjectHeaderSize +
    kTaggedSize, 0, NewObjectWithPrototype(NullValue), [TMapFlag.kIsExtensible, TMapFlag.kIsAccessCheckNeeded]));
end;

{ One function for all, which the standard calls %ThrowTypeError%. }
procedure MakeThrower;
var
  F: TTagged;
begin
  F := NewBuiltinFunction(EmptyString, ThrowRestricted, 0);
  SetIntegrityLevel(F, TIntegrityLevel.kFrozen, TShouldThrow.kThrowOnError);
  SetNative(TNativeSlot.sThrowTypeErrorFunction, F);
  SetNative(TNativeSlot.sStrictArgumentsCallee, NewAccessorPair(F, F));
end;

{ The order matters: whatever a step needs must have been made before. }
function CreateNativeContext(GlobalProxy: TTagged): TTagged;
var
  Root, Map: TTagged;
begin
  Result := NewFixedArrayOf(Ord(TNativeSlot.sLast) + 1, UndefinedValue, TInstanceType.NATIVE_CONTEXT);
  CurrentNativeContext := Result;
  FixedArray(Result).Items[kContextScopeInfo] := EmptyScopeInfo(TScopeType.SCRIPT_SCOPE);
  FixedArray(Result).Items[kContextPrevious] := UndefinedValue;
  SetNative(TNativeSlot.sScriptContexts, NewDictionary(TInstanceType.NAME_DICTIONARY, 8));
  SetNative(TNativeSlot.sObjectLiteralMaps, NewFixedArray(kMaximumLiteralFields + 1));

  Map := NewMap(TInstanceType.JS_OBJECT, kJSObjectHeaderSize, 4, NullValue);
  Root := NewJSObjectFromMap(Map);
  MakePrototypeMap(Root);
  SetNative(TNativeSlot.sObjectPrototype, Root);
  MakeFunctionMaps;
  MakeOtherMaps;
  MakeGlobalObject(GlobalProxy);
  { what `this` is outside of functions: scripts load it as a variable }
  SetNative(TNativeSlot.sScriptContexts, AddName(Native(TNativeSlot.sScriptContexts), InternalizeAscii('this'),
    NewArrayOf([NewArrayOf([Native(TNativeSlot.sGlobalProxy)]), Smi(0), Smi(Ord(TVariableMode.kConst))]), 0));
  MakeThrower;

  MakeIteratorPrototypes;
  InstallObject;
  InstallFunctionFunction;
  InstallGenerators;
  { in the order in which scripts find them }
  InstallArray;
  InstallNumber;
  InstallBoolean;
  InstallString;
  InstallSymbol;
  InstallDate;
  InstallPromise;
  InstallAsync;
  InstallRegExp;
  InstallErrors;
  InstallCallSite;
  InstallValue(Global, 'globalThis', Native(TNativeSlot.sGlobalProxy));
  InstallJSON;
  InstallMath;
  InstallArrayBuffer;
  InstallAtomics;
  InstallTypedArrays;
  InstallDataView;
  InstallMap;
  InstallBigInt;
  InstallSet;
  InstallIterator;
  InstallWeakCollections;
  InstallProxy;
  InstallReflect;
  InstallFinalizationRegistry;
  InstallWeakRef;
  InstallUriFunctions;
  InstallGlobalEval;
  InstallGlobalNumbers;
  InstallConsole;
  InstallIntl;
  InstallTemporal;
  InstallDisposableStacks;
  InstallFloat16Array;
  InstallSharedArrayBuffer;
end;

{  }
function RunScript(Source, Name: TTagged): TTagged;
var
  Info, F, Context: TTagged;
begin
  Info := CompiledScript(Source, Name, 0);
  Context := CurrentNativeContext;
  { let, const and class at the top of a script are seen by all later scripts, but are no properties of the global
    object. They are in a context of their own. }
  if FixedArray(ScopeInfoOf(Shared(Info).ScopeInfo).LocalNames).Length > 0 then
    Context := NewScriptContext(Shared(Info).ScopeInfo);
  F := NewFunction(Info, CurrentNativeContext, 0);
  Result := CallWithContext(F, Native(TNativeSlot.sGlobalProxy), Context);
end;

end.
