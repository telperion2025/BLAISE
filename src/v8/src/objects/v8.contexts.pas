{ v8.contexts - where variables are that functions share, and all that belongs to one page. After Chromium 150's
  v8/src/objects/contexts.*. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/v8.txt. }
unit v8.contexts;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { of every context: its scope, and the one around it }
  kContextScopeInfo = 0;
  kContextPrevious = 1;
  { the object of a with statement, or the variables that an eval adds. In a catch block it is what was thrown }
  kContextExtension = 2;
  kMinimumContextSlots = 2;

type
  { of NATIVE_CONTEXT. The names of two are known to the bytecode by their numbers }
  TNativeSlot = (sScopeInfo, sPrevious, sExtension, sGlobalObject, sGlobalProxy, sScriptContexts, sSecurityToken,
    sErrorsToThrow, sReflectApply, sReflectConstruct,
    { of prototypes }
    sObjectPrototype, sFunctionPrototype, sArrayPrototype, sStringPrototype, sNumberPrototype, sBooleanPrototype,
    sSymbolPrototype, sBigIntPrototype, sIteratorPrototype, sAsyncIteratorPrototype, sArrayIteratorPrototype,
    sStringIteratorPrototype, sMapIteratorPrototype, sSetIteratorPrototype, sRegExpStringIteratorPrototype,
    sAsyncFromSyncIteratorPrototype, sIteratorHelperPrototype, sWrapForValidIteratorPrototype,
    sGeneratorPrototype, sAsyncGeneratorPrototype, sGeneratorFunctionPrototype, sAsyncFunctionPrototype,
    sAsyncGeneratorFunctionPrototype, sPromisePrototype, sRegExpPrototype, sDatePrototype, sErrorPrototype,
    sMapPrototype, sSetPrototype, sWeakMapPrototype, sWeakSetPrototype, sTypedArrayPrototype, sArrayBufferPrototype,
    sSharedArrayBufferPrototype, sDataViewPrototype, sSegmentsPrototype,
    { of functions }
    sObjectFunction, sFunctionFunction, sArrayFunction, sStringFunction, sNumberFunction, sBooleanFunction,
    sSymbolFunction, sBigIntFunction, sPromiseFunction, sRegExpFunction, sDateFunction, sProxyFunction, sMapFunction,
    sSetFunction, sWeakMapFunction, sWeakSetFunction, sWeakRefFunction, sFinalizationRegistryFunction,
    sTypedArrayFunction, sArrayBufferFunction, sSharedArrayBufferFunction, sDataViewFunction, sGeneratorFunction,
    sAsyncGeneratorFunction, sAsyncFunctionFunction, sIteratorFunction, sDisposableStackFunction,
    sAsyncDisposableStackFunction, sShadowRealmFunction, sSuppressedErrorFunction, sAggregateErrorFunction,
    sErrorFunction, sEvalErrorFunction, sRangeErrorFunction, sReferenceErrorFunction, sSyntaxErrorFunction,
    sTypeErrorFunction, sURIErrorFunction,
    sUint8Array, sInt8Array, sUint16Array, sInt16Array, sUint32Array, sInt32Array, sBigUint64Array, sBigInt64Array,
    sUint8ClampedArray, sFloat32Array, sFloat64Array, sFloat16Array,
    sTemporalDuration, sTemporalInstant, sTemporalPlainDate, sTemporalPlainDateTime, sTemporalPlainMonthDay,
    sTemporalPlainTime, sTemporalPlainYearMonth, sTemporalZonedDateTime,
    { built-in functions that others look for }
    sGlobalEval, sObjectToString, sArrayProtoValues, sArrayIteratorNext, sPromiseThen, sPromiseResolve, sMapSet,
      sMapGet,
    sSetAdd, sWeakMapSet, sWeakSetAdd, sRegExpExec, sStringIteratorNext, sThrowTypeErrorFunction,
      sStrictArgumentsCallee, sErrorToString,
      sPromiseSpecies,
    sFunctionHasInstance, sAsyncFromSyncNext, sGeneratorNext, sPromiseAllResolve, sObjectValueOf,
    { of maps of new objects }
    sSloppyFunctionMap, sStrictFunctionMap, sSloppyFunctionWithoutPrototypeMap, sStrictFunctionWithoutPrototypeMap,
    sClassFunctionMap, sAsyncFunctionMap, sGeneratorFunctionMap, sAsyncGeneratorFunctionMap, sBuiltinFunctionMap,
    sBuiltinConstructorMap, sBuiltinConstructorWithoutPrototypeMap, sBoundFunctionMap, sBoundConstructorMap, sProxyMap,
      sProxyCallableMap,
    sProxyConstructorMap, sSloppyArgumentsMap, sMappedArgumentsMap, sStrictArgumentsMap, sIteratorResultMap,
    sDataDescriptorMap, sAccessorDescriptorMap, sRegExpResultMap, sRegExpResultIndicesMap, sPromiseCapabilityMap,
    sObjectNullPrototypeMap, sArrayIteratorMap, sStringIteratorMap, sMapIteratorMap, sSetIteratorMap,
    sRegExpStringIteratorMap, sAsyncFromSyncIteratorMap, sIteratorHelperMap, sWrapForValidIteratorMap,
    sGeneratorMap, sAsyncGeneratorMap, sAsyncFunctionObjectMap, sModuleNamespaceMap, sRawJSONMap,
    sPromiseAllResolveMap,
    { a FIXED_ARRAY of maps of object literals, from the number of their properties }
    sObjectLiteralMaps,
    { and whatever else there is one of }
    sTemplateObjects, sMathRandomState, sRegExpLastMatchInfo, sRegExpUntouched, sRegExpSpecies,
    { the constructors of Intl, in the order of TIntlKind. Two of them are maps }
    sIntlCollator, sIntlDateTimeFormat, sIntlDisplayNames, sIntlDurationFormat, sIntlListFormat, sIntlLocale,
    sIntlNumberFormat, sIntlPluralRules, sIntlRelativeTimeFormat, sIntlSegmenter, sIntlSegmentsMap,
    sIntlSegmentIteratorMap, sIntlBreakIterator,
    sIntlObject, sEmbedderData, sSymbolRegistry, sTemporalObject, sPrepareStackTrace, sHostDefined, sDynamicImport,
      sExtrasBinding,
    { ACCESSOR_PAIR of the property stack of errors }
    sErrorStackAccessors, sCallSiteFunction, sPromiseAll, sPromiseAllSettled, sPromiseAny, sRegExpReplace,
    { for the browser or the shell: the modules that are loaded }
    sModuleMap, sLast);

const
  { objects literals have room for this many properties at most before the rest gets an array of its own }
  kMaximumLiteralFields = 128;

{ a value of the current page }
function Native(Slot: TNativeSlot): TTagged; inline;
{ a value of the page whose context this is }
function NativeOf(Context: TTagged; Slot: TNativeSlot): TTagged; inline;
procedure SetNative(Slot: TNativeSlot; Value: TTagged); inline;
{ of any context }
function ContextSlot(Context: TTagged; Index: LongInt): PTagged; inline;
function ContextPrevious(Context: TTagged): TTagged; inline;
{ the context of the page around any context }
function NativeContextOf(Context: TTagged): TTagged;

implementation

uses
  v8.isolate;

function Native(Slot: TNativeSlot): TTagged;
begin
  Result := FixedArray(CurrentNativeContext).Items[Ord(Slot)];
end;

{ the numbers of the slots are the places in the array }
function NativeOf(Context: TTagged; Slot: TNativeSlot): TTagged;
begin
  Result := FixedArray(Context).Items[Ord(Slot)];
end;

procedure SetNative(Slot: TNativeSlot; Value: TTagged);
begin
  FixedArray(CurrentNativeContext).Items[Ord(Slot)] := Value;
end;

function ContextSlot(Context: TTagged; Index: LongInt): PTagged;
begin
  Result := @FixedArray(Context).Items[Index];
end;

function ContextPrevious(Context: TTagged): TTagged;
begin
  Result := FixedArray(Context).Items[kContextPrevious];
end;

function NativeContextOf(Context: TTagged): TTagged;
begin
  { go outwards until the outermost one }
  while TypeOf(Context) <> TInstanceType.NATIVE_CONTEXT do
    Context := FixedArray(Context).Items[kContextPrevious];
  Result := Context;
end;

end.
