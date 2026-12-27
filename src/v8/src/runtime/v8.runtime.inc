{ Made by tools/v8.py from Chromium 150.0.7871.323, v8/src/runtime/runtime.h.
  Do not change it by hand. }
type
  TRuntimeFunctionId = (
    kArrayIncludes_Slow, kArrayIndexOf, kArrayIsArray, kArraySpeciesConstructor, kGrowArrayElements, kIsArray,
    kNewArray, kNormalizeElements, kTransitionElementsKind, kTransitionElementsKindWithKind, kAtomicsLoad64,
    kAtomicsStore64, kAtomicsAdd, kAtomicsAnd, kAtomicsCompareExchange, kAtomicsExchange,
    kAtomicsNumWaitersForTesting, kAtomicsNumUnresolvedAsyncPromisesForTesting, kAtomicsOr, kAtomicsSub,
    kAtomicsXor, kSetAllowAtomicsWait, kAtomicsLoadSharedStructOrArray, kAtomicsStoreSharedStructOrArray,
    kAtomicsExchangeSharedStructOrArray, kAtomicsCompareExchangeSharedStructOrArray,
    kAtomicsSynchronizationPrimitiveNumWaitersForTesting, kBigIntCompareToNumber, kBigIntCompareToString,
    kBigIntEqualToBigInt, kBigIntEqualToNumber, kBigIntEqualToString, kBigIntExponentiate, kBigIntMaxBits,
    kBigIntToNumber, kBigIntUnaryOp, kToBigInt, kToBigIntConvertNumber, kThrowConstructorNonCallableError,
    kThrowNotSuperConstructor, kThrowStaticPrototypeError, kThrowSuperAlreadyCalledError, kThrowSuperNotCalled,
    kThrowUnsupportedSuperError, kDefineClass, kLoadFromSuper, kLoadKeyedFromSuper, kStoreKeyedToSuper,
    kStoreToSuper, kMapGrow, kMapShrink, kOrderedHashSetGrow, kSetGrow, kSetShrink, kOrderedHashSetShrink, kTheHole,
    kWeakCollectionDelete, kWeakCollectionSet, kOrderedHashMapGrow, kCompileOptimizedOSR,
    kCompileOptimizedOSRFromMaglev, kCompileOptimizedOSRFromMaglevInlined, kLogOrTraceOptimizedOSREntry,
    kCompileLazy, kCompileBaseline, kInstallBaselineCode, kInstallSFICode, kInstantiateAsmJs, kNotifyDeoptimized,
    kObserveNode, kResolvePossiblyDirectEval, kVerifyType, kCheckTurboshaftTypeOf, kFunctionLogNextExecution,
    kOptimizeMaglevEager, kStartMaglevOptimizeJob, kOptimizeTurbofanEager, kStartTurbofanOptimizeJob,
    kMarkLazyDeoptimized, kClearStepping, kCollectGarbage, kDebugAsyncFunctionSuspended, kDebugBreakAtEntry,
    kDebugCollectCoverage, kDebugGetLoadedScriptIds, kDebugOnFunctionCall, kDebugPrepareStepInSuspendedGenerator,
    kDebugPromiseThen, kDebugToggleBlockCoverage, kDebugTogglePreciseCoverage, kFunctionGetInferredName,
    kGetBreakLocations, kGetGeneratorScopeCount, kGetGeneratorScopeDetails, kHandleDebuggerStatement,
    kIsBreakOnException, kIterableForEach, kLiveEditPatchScript, kProfileCreateSnapshotDataBlob, kScheduleBreak,
    kScriptLocationFromLine2, kSetGeneratorScopeVariableValue, kIncBlockCounter, kForInEnumerate, kForInHasProperty,
    kTraceUnoptimizedBytecodeEntry, kTraceUnoptimizedBytecodeExit, kTraceUpdateFeedback, kCall,
    kFunctionGetScriptSource, kFunctionGetScriptId, kFunctionGetScriptSourcePosition, kFunctionGetSourceCode,
    kFunctionIsAPIFunction, kAsyncFunctionAwait, kAsyncFunctionEnter, kAsyncFunctionReject, kAsyncFunctionResolve,
    kAsyncGeneratorAwait, kAsyncGeneratorReject, kAsyncGeneratorResolve, kAsyncGeneratorYieldWithAwait,
    kCreateJSGeneratorObject, kGeneratorClose, kGeneratorGetFunction, kGeneratorGetResumeMode, kFormatList,
    kFormatListToParts, kStringToLowerCaseIntl, kStringToLocaleLowerCase, kStringToUpperCaseIntl, kThrow,
    kThrowTargetNonFunction, kThrowCalledNonCallable, kThrowConstructedNonConstructable,
    kThrowConstructorReturnedNonObject, kThrowInvalidStringLength, kThrowInvalidTypedArrayAlignment,
    kThrowIteratorError, kThrowSpreadArgError, kThrowIteratorResultNotAnObject, kThrowNoAccess,
    kThrowNotConstructor, kThrowPatternAssignmentNonCoercible, kThrowRangeError, kThrowReferenceError,
    kThrowAccessedUninitializedVariable, kVarargStackOverflow, kThrowStackOverflow,
    kThrowSymbolAsyncIteratorInvalid, kThrowSymbolIteratorInvalid, kThrowThrowMethodMissing, kThrowTypeError,
    kThrowTypeErrorIfStrict, kReThrow, kReThrowWithMessage, kAccessCheck, kAllocateByteArray,
    kAllocateInYoungGeneration, kAllocateInOldGeneration, kAllocateInSharedHeap, kAllowDynamicFunction,
    kCreateAsyncFromSyncIterator, kCreateListFromArrayLike, kDoubleToStringWithRadix,
    kFatalProcessOutOfMemoryInAllocateRaw, kFatalProcessOutOfMemoryInvalidArrayLength, kFatalInvalidSize,
    kGetAndResetRuntimeCallStats, kGetAndResetTurboProfilingData, kGetTemplateObject, kIncrementUseCounter,
    kInvalidateStringWrapperToPrimitiveProtector, kBytecodeBudgetInterrupt_Ignition,
    kBytecodeBudgetInterruptWithStackCheck_Ignition, kBytecodeBudgetInterrupt_Sparkplug,
    kBytecodeBudgetInterruptWithStackCheck_Sparkplug, kBytecodeBudgetInterrupt_Maglev,
    kBytecodeBudgetInterruptWithStackCheck_Maglev, kNotifyContextCellStateWillChange, kNewError, kNewReferenceError,
    kNewTypeError, kOrdinaryHasInstance, kPropagateException, kReportMessageFromMicrotask, kRunMicrotaskCallback,
    kPerformMicrotaskCheckpoint, kSharedValueBarrierSlow, kStackGuard, kHandleNoHeapWritesInterrupts,
    kStackGuardWithGap, kTerminateExecution, kTypeof, kUnwindAndFindExceptionHandler,
    kAddLhsIsStringConstantInternalize, kAddRhsIsStringConstantInternalize, kCreateArrayLiteral,
    kCreateObjectLiteral, kSetPrototypeProperties, kCreateRegExpLiteral, kDynamicImportCall, kGetImportMetaObject,
    kGetModuleNamespace, kGetModuleNamespaceExport, kArrayBufferMaxByteLength, kIsSmi, kMaxSmi, kNumberToStringSlow,
    kFloat64ToStringSlow, kStringParseFloat, kStringParseInt, kStringToNumber, kAddAsyncDisposableValue,
    kAddDictionaryProperty, kAddDisposableValue, kAddPrivateBrand, kAllocateHeapNumber,
    kCompleteInobjectSlackTrackingForMap, kCopyDataProperties, kCopyDataPropertiesWithExcludedPropertiesOnStack,
    kCreateDataProperty, kCreateIterResultObject, kCreatePrivateAccessors, kDefineAccessorPropertyUnchecked,
    kDefineKeyedOwnPropertyInLiteral, kDefineGetterPropertyUnchecked, kDefineSetterPropertyUnchecked,
    kDeleteProperty, kDisposeDisposableStack, kGetDerivedMap, kGetFunctionName, kGetOwnPropertyDescriptorObject,
    kGetOwnPropertyKeys, kGetPrivateMember, kGetProperty, kHandleExceptionsInDisposeDisposableStack,
    kHasFastPackedElements, kHasInPrototypeChain, kHasProperty, kInitializeDisposableStack, kInternalSetPrototype,
    kIsJSReceiver, kJSReceiverPreventExtensionsDontThrow, kJSReceiverPreventExtensionsThrow,
    kJSReceiverGetPrototypeOf, kJSReceiverSetPrototypeOfDontThrow, kJSReceiverSetPrototypeOfThrow,
    kLoadPrivateGetter, kLoadPrivateSetter, kNewObject, kObjectCreate, kObjectEntries, kObjectEntriesSkipFastPath,
    kObjectGetOwnPropertyNames, kObjectGetOwnPropertyNamesTryFast, kObjectHasOwnProperty, kHasOwnConstDataProperty,
    kObjectIsExtensible, kObjectKeys, kObjectValues, kObjectValuesSkipFastPath,
    kOptimizeObjectForAddingMultipleProperties, kSetDataProperties, kSetFunctionName, kSetKeyedProperty,
    kDefineObjectOwnProperty, kSetNamedProperty, kSetOwnPropertyIgnoreAttributes, kShrinkNameDictionary,
    kShrinkSwissNameDictionary, kToFastProperties, kToLength, kToName, kToNumber, kToNumeric, kToObject, kToString,
    kTryMigrateInstance, kTryMigrateInstanceAndMarkMapAsMigrationTarget, kSetPrivateMember, kSwissTableAdd,
    kSwissTableAllocate, kSwissTableDelete, kSwissTableDetailsAt, kSwissTableElementsCount, kSwissTableEquals,
    kSwissTableFindEntry, kSwissTableUpdate, kSwissTableValueAt, kSwissTableKeyAt, kAdd, kEqual, kGreaterThan,
    kGreaterThanOrEqual, kLessThan, kLessThanOrEqual, kNotEqual, kStrictEqual, kStrictNotEqual, kReferenceEqual,
    kEnqueueMicrotask, kPromiseHookAfter, kPromiseHookBefore, kPromiseHookInit, kPromiseRejectEventFromStack,
    kPromiseRevokeReject, kRejectPromise, kResolvePromise, kPromiseRejectAfterResolved,
    kPromiseResolveAfterResolved, kConstructSuppressedError, kConstructAggregateErrorHelper,
    kConstructInternalAggregateErrorHelper, kCheckProxyGetSetTrapResult, kCheckProxyHasTrapResult,
    kCheckProxyDeleteTrapResult, kGetPropertyWithReceiver, kIsJSProxy, kJSProxyGetHandler, kJSProxyGetTarget,
    kSetPropertyWithReceiver, kRegExpBuildIndices, kRegExpGrowRegExpMatchInfo, kRegExpExecMultiple,
    kRegExpInitializeAndCompile, kRegExpMatchGlobalAtom, kRegExpReplaceRT, kRegExpSplit, kRegExpStringFromFlags,
    kStringReplaceNonGlobalRegExpWithFunction, kStringSplit, kRegExpExec, kRegExpExperimentalOneshotExec,
    kThrowConstAssignError, kThrowUsingAssignError, kThrowAwaitUsingAssignError, kDeclareEvalFunction,
    kDeclareEvalVar, kDeclareGlobals, kDeclareModuleExports, kDeleteLookupSlot, kLoadLookupSlot,
    kLoadLookupSlotInsideTypeof, kLoadLookupSlotForCall_Baseline, kNewClosure, kNewClosure_Tenured,
    kNewFunctionContext, kNewRestParameter, kNewSloppyArguments, kNewStrictArguments, kPushBlockContext,
    kPushCatchContext, kPushWithContext, kStoreGlobalNoHoleCheckForReplLetOrConst, kStoreLookupSlot_Sloppy,
    kStoreLookupSlot_SloppyHoisting, kStoreLookupSlot_Strict, kShadowRealmWrappedFunctionCreate,
    kShadowRealmImportValue, kShadowRealmThrow, kFlattenString, kGetSubstitution, kInternalizeString, kStringAdd,
    kStringAdd_LhsIsStringConstant_Internalize, kStringAdd_RhsIsStringConstant_Internalize, kStringBuilderConcat,
    kStringCharCodeAt, kStringCodePointAt, kStringCompare, kStringEqual, kStringEscapeQuotes, kStringGreaterThan,
    kStringGreaterThanOrEqual, kStringIsWellFormed, kStringLastIndexOf, kStringLessThan, kStringLessThanOrEqual,
    kStringMaxLength, kStringReplaceOneCharWithString, kStringSubstring, kStringToArray, kStringToWellFormed,
    kCreatePrivateNameSymbol, kCreatePrivateBrandSymbol, kCreatePrivateSymbol, kSymbolDescriptiveString,
    kSymbolIsPrivate, kAbort, kAbortCSADcheck, kAbortJS, kActiveTierIsIgnition, kActiveTierIsSparkplug,
    kActiveTierIsMaglev, kActiveTierIsTurbofan, kAllocateHeapNumberWithValue, kArrayBufferDetachForceWasm,
    kArrayIteratorProtector, kArraySpeciesProtector, kBaselineOsr, kBenchMaglev, kBenchTurbofan,
    kVerifyGetJSBuiltinState, kClearFunctionFeedback, kClearMegamorphicStubCache, kCompleteInobjectSlackTracking,
    kConstructConsString, kConstructDouble, kConstructInternalizedString, kConstructSlicedString,
    kConstructThinString, kCurrentFrameIsTurbofan, kDebugPrint, kDebugPrintCppHeapPointerTable,
    kDebugPrintCppHeapPointerTableFilterTag, kDebugPrintExternalPointerTable,
    kDebugPrintExternalPointerTableFilterTag, kDebugPrintGeneric, kDebugPrintFloat, kDebugPrintPtr, kDebugPrintWord,
    kDebugTrace, kDebugTraceMinimal, kDeoptimizeFunction, kDisableOptimizationFinalization,
    kDisallowCodegenFromStrings, kDisassembleFunction, kEnableCodeLoggingForTesting,
    kEnsureFeedbackVectorForFunction, kFinalizeOptimization, kForceFlush, kMajorGCForCompilerTesting,
    kGetAbstractModuleSource, kGetBytecode, kExhaustInterruptBudget, kGetCallable, kGetFeedback,
    kGetFunctionForCurrentFrame, kGetInitializerFunction, kGetOptimizationStatus, kGetUndetectable,
    kGetWeakCollectionSize, kGlobalPrint, kHasCowElements, kHasDictionaryElements, kHasDoubleElements,
    kHasElementsInALargeObjectSpace, kHasFastElements, kHasFastProperties, kHasFixedBigInt64Elements,
    kHasFixedBigUint64Elements, kHasFixedFloat16Elements, kHasFixedFloat32Elements, kHasFixedFloat64Elements,
    kHasFixedInt16Elements, kHasFixedInt32Elements, kHasFixedInt8Elements, kHasFixedUint16Elements,
    kHasFixedUint32Elements, kHasFixedUint8ClampedElements, kHasFixedUint8Elements, kHasHoleyElements,
    kHasObjectElements, kHasPackedElements, kHasSloppyArgumentsElements, kHasSmiElements, kHasSmiOrObjectElements,
    kHaveSameMap, kHeapObjectVerify, kICsAreEnabled, kInLargeObjectSpace, kInstallBytecode, kInYoungGeneration,
    kIs64Bit, kIsAtomicsWaitAllowed, kIsBeingInterpreted, kIsConcatSpreadableProtector,
    kIsConcurrentRecompilationSupported, kIsDictPropertyConstTrackingEnabled, kIsEfficiencyModeEnabled,
    kIsInPlaceInternalizableString, kIsInternalizedString, kStringToCString, kStringUtf8Value,
    kIsUndefinedDoubleEnabled, kIsMaglevEnabled, kIsSameHeapObject, kIsSharedString, kIsInWritableSharedSpace,
    kIsSparkplugEnabled, kIsTurbofanEnabled, kIsWasmTieringPredictable, kMapIteratorProtector,
    kNeverOptimizeFunction, kNewRegExpWithBacktrackLimit, kNoElementsProtector, kNotifyContextDisposed,
    kSetPriorityBestEffort, kSetPriorityUserVisible, kSetPriorityUserBlocking, kOptimizeMaglevOnNextCall,
    kOptimizeFunctionOnNextCall, kOptimizeOsr, kPrepareFunctionForOptimization, kPretenureAllocationSite,
    kPrintWithNameForAssert, kPromiseSpeciesProtector, kRegExpSpeciesProtector, kRegexpHasBytecode,
    kRegexpHasNativeCode, kRegexpIsUnmodified, kRegexpTypeTag, kRunningInSimulator, kRuntimeEvaluateREPL,
    kScheduleGCInStackCheck, kSerializeDeserializeNow, kSetAllocationTimeout, kSetBatterySaverMode,
    kSetForceSlowPath, kSetIteratorProtector, kSharedGC, kShareObject, kSimulateNewspaceFull, kStringIsFlat,
    kStringIteratorProtector, kStringWrapperToPrimitiveProtector, kSystemBreak, kTakeHeapSnapshot, kTraceEnter,
    kTraceExit, kTurbofanStaticAssert, kTypedArraySpeciesProtector, kWaitForBackgroundOptimization, kDeoptimizeNow,
    kLeakHole, kGetHoleNaNLower, kGetHoleNaNUpper, kGetHoleNaN, kGetUndefinedNaN, kArrayBufferDetach,
    kArrayBufferSetDetachKey, kGrowableSharedArrayBufferByteLength, kTypedArrayCopyElements, kTypedArrayGetBuffer,
    kTypedArraySet, kTypedArraySortFast, kThrowWasmJSPISuspendError, kThrowWasmFXSuspendError, kThrowWasmError,
    kTrapHandlerThrowWasmError, kThrowWasmStackOverflow, kWasmI32AtomicWait, kWasmI64AtomicWait,
    kWasmManagedObjectWait, kWasmWaitqueueNew, kWasmMemoryGrow, kWasmStackGuard, kWasmStackGuardLoop, kWasmThrow,
    kWasmReThrow, kWasmThrowJSTypeError, kWasmThrowTypeError, kWasmThrowRangeError, kWasmThrowDataViewTypeError,
    kWasmThrowDataViewDetachedError, kWasmRefFunc, kWasmInternalFunctionCreateExternal, kWasmFunctionTableGet,
    kWasmFunctionTableSet, kWasmTableInit, kWasmTableCopy, kWasmTableGrow, kWasmTableFill, kWasmJSToWasmObject,
    kWasmWasmToJSObject, kWasmCompileLazy, kWasmAllocateFeedbackVector, kWasmLiftoffDeoptFinish,
    kTierUpJSToWasmWrapper, kIsWasmExternalFunction, kTierUpWasmToJSWrapper, kWasmTriggerTierUp, kWasmDebugBreak,
    kWasmAllocateDescriptorStruct, kWasmArrayCopy, kWasmArrayNewSegment, kWasmArrayInitSegment,
    kWasmAllocateSuspender, kWasmAllocateContinuation, kWasmAllocateBoundContinuation,
    kClearWasmSuspenderResumeField, kWasmCastToSpecialPrimitiveArray, kWasmStringAdd_CheckNone_Shared,
    kWasmStringNewSegmentWtf8, kWasmStringNewWtf8, kWasmStringNewWtf8Array, kWasmStringNewWtf16,
    kWasmStringNewWtf16Array, kWasmStringConst, kWasmStringMeasureUtf8, kWasmStringMeasureWtf8,
    kWasmStringEncodeWtf8, kWasmStringEncodeWtf16, kWasmStringEncodeWtf8Array, kWasmStringToUtf8Array,
    kWasmStringAsWtf8, kWasmStringViewWtf8Encode, kWasmStringViewWtf8Slice, kWasmStringFromCodePoint,
    kWasmStringHash, kWasmSubstring, kWasmSubstringShared, kWasmConfigureAllPrototypes,
    kWasmConfigureAllPrototypesOpt, kDebugCollectWasmCoverage, kWasmTypeAssertionFailed, kBuildRefTypeBitfield,
    kCheckIsOnCentralStack, kCountUnoptimizedWasmToJSWrapper, kDisallowWasmCodegen,
    kEstimateCurrentMemoryConsumption, kFlushLiftoffCode, kFreezeWasmLazyCompilation, kGenerateWasmCompilationHints,
    kGetWasmExceptionTagId, kGetWasmExceptionValues, kGetWasmRecoveredTrapCount, kHasUnoptimizedWasmToJSWrapper,
    kIsAsmWasmCode, kIsLiftoffFunction, kIsTurboFanFunction, kIsUncompiledWasmFunction, kIsWasmCode,
    kIsWasmDebugFunction, kIsWasmPartialOOBWriteNoop, kIsWasmTrapHandlerEnabled, kSetWasmCompileControls,
    kSetWasmInstantiateControls, kWasmArray, kWasmCompiledExportWrappersCount, kWasmDeoptsExecutedCount,
    kWasmDeoptsExecutedForFunction, kWasmEnterDebugging, kWasmGetNumberOfInstances, kWasmLeaveDebugging,
    kWasmNumCodeSpaces, kWasmStruct, kWasmSwitchToTheCentralStackCount, kWasmTierUpFunction, kWasmTraceEnter,
    kWasmTraceExit, kWasmTraceMemory, kWasmTriggerCodeGC, kWasmTraceGlobal, kWasmTriggerTierUpForTesting,
    kWasmTraceBeginExecution, kWasmTraceEndExecution, kJSFinalizationRegistryRegisterWeakCellWithUnregisterToken,
    kJSWeakRefAddToKeptObjects, kDebugBreakOnBytecode, kLoadLookupSlotForCall, kElementsTransitionAndStoreIC_Miss,
    kKeyedLoadIC_Miss, kKeyedStoreIC_Miss, kDefineKeyedOwnIC_Miss, kStoreInArrayLiteralIC_Miss,
    kDefineNamedOwnIC_Slow, kKeyedStoreIC_Slow, kDefineKeyedOwnIC_Slow, kLoadElementWithInterceptor,
    kLoadGlobalIC_Miss, kLoadGlobalIC_Slow, kLoadIC_Miss, kLoadIC_Miss_FromBaseline,
    kPatchLoadICUninitializedBaseline, kGetStringLengthAndUpdateFeedback, kLoadNoFeedbackIC_Miss,
    kLoadWithReceiverIC_Miss, kLoadWithReceiverNoFeedbackIC_Miss, kLoadPropertyPastInterceptor,
    kStoreCallbackProperty, kStoreGlobalIC_Miss, kStoreGlobalICNoFeedback_Miss, kStoreGlobalIC_Slow, kStoreIC_Miss,
    kDefineNamedOwnIC_Miss, kStoreInArrayLiteralIC_Slow, kStorePropertyPastInterceptor, kCloneObjectIC_Slow,
    kCloneObjectIC_Miss, kKeyedHasIC_Miss, kHasElementWithInterceptor, kObjectAssignTryFastcase,
    kInlineIncBlockCounter, kInlineAsyncFunctionAwait, kInlineAsyncFunctionEnter, kInlineAsyncFunctionReject,
    kInlineAsyncFunctionResolve, kInlineAsyncGeneratorAwait, kInlineAsyncGeneratorReject,
    kInlineAsyncGeneratorResolve, kInlineAsyncGeneratorYieldWithAwait, kInlineCreateJSGeneratorObject,
    kInlineGeneratorClose, kInlineGeneratorGetResumeMode, kInlineCreateAsyncFromSyncIterator,
    kInlineAddLhsIsStringConstantInternalize, kInlineAddRhsIsStringConstantInternalize, kInlineGetImportMetaObject,
    kInlineCopyDataProperties, kInlineCopyDataPropertiesWithExcludedPropertiesOnStack, kInlineCreateDataProperty,
    kInlineCreateIterResultObject, kInlineDeoptimizeNow);

const
  { how it is called in a script, behind %. Then how many arguments it has, or -1; and how many results }
  kRuntimeFunctions: array[TRuntimeFunctionId] of TRuntimeFunction = (
    (Name: 'ArrayIncludes_Slow'; ArgumentCount: 3; ResultSize: 1), (Name: 'ArrayIndexOf'; ArgumentCount: 3;
    ResultSize: 1), (Name: 'ArrayIsArray'; ArgumentCount: 1; ResultSize: 1), (Name: 'ArraySpeciesConstructor';
    ArgumentCount: 1; ResultSize: 1), (Name: 'GrowArrayElements'; ArgumentCount: 2; ResultSize: 1), (Name:
    'IsArray'; ArgumentCount: 1; ResultSize: 1), (Name: 'NewArray'; ArgumentCount: -1; ResultSize: 1), (Name:
    'NormalizeElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'TransitionElementsKind'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'TransitionElementsKindWithKind'; ArgumentCount: 2; ResultSize: 1), (Name:
    'AtomicsLoad64'; ArgumentCount: 2; ResultSize: 1), (Name: 'AtomicsStore64'; ArgumentCount: 3; ResultSize: 1),
    (Name: 'AtomicsAdd'; ArgumentCount: 3; ResultSize: 1), (Name: 'AtomicsAnd'; ArgumentCount: 3; ResultSize: 1),
    (Name: 'AtomicsCompareExchange'; ArgumentCount: 4; ResultSize: 1), (Name: 'AtomicsExchange'; ArgumentCount: 3;
    ResultSize: 1), (Name: 'AtomicsNumWaitersForTesting'; ArgumentCount: 2; ResultSize: 1), (Name:
    'AtomicsNumUnresolvedAsyncPromisesForTesting'; ArgumentCount: 2; ResultSize: 1), (Name: 'AtomicsOr';
    ArgumentCount: 3; ResultSize: 1), (Name: 'AtomicsSub'; ArgumentCount: 3; ResultSize: 1), (Name: 'AtomicsXor';
    ArgumentCount: 3; ResultSize: 1), (Name: 'SetAllowAtomicsWait'; ArgumentCount: 1; ResultSize: 1), (Name:
    'AtomicsLoadSharedStructOrArray'; ArgumentCount: 2; ResultSize: 1), (Name: 'AtomicsStoreSharedStructOrArray';
    ArgumentCount: 3; ResultSize: 1), (Name: 'AtomicsExchangeSharedStructOrArray'; ArgumentCount: 3; ResultSize: 1),
    (Name: 'AtomicsCompareExchangeSharedStructOrArray'; ArgumentCount: 4; ResultSize: 1), (Name:
    'AtomicsSynchronizationPrimitiveNumWaitersForTesting'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BigIntCompareToNumber'; ArgumentCount: 3; ResultSize: 1), (Name: 'BigIntCompareToString'; ArgumentCount: 3;
    ResultSize: 1), (Name: 'BigIntEqualToBigInt'; ArgumentCount: 2; ResultSize: 1), (Name: 'BigIntEqualToNumber';
    ArgumentCount: 2; ResultSize: 1), (Name: 'BigIntEqualToString'; ArgumentCount: 2; ResultSize: 1), (Name:
    'BigIntExponentiate'; ArgumentCount: 2; ResultSize: 1), (Name: 'BigIntMaxBits'; ArgumentCount: 0; ResultSize:
    1), (Name: 'BigIntToNumber'; ArgumentCount: 1; ResultSize: 1), (Name: 'BigIntUnaryOp'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'ToBigInt'; ArgumentCount: 1; ResultSize: 1), (Name: 'ToBigIntConvertNumber';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ThrowConstructorNonCallableError'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ThrowNotSuperConstructor'; ArgumentCount: 2; ResultSize: 1), (Name: 'ThrowStaticPrototypeError';
    ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowSuperAlreadyCalledError'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'ThrowSuperNotCalled'; ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowUnsupportedSuperError';
    ArgumentCount: 0; ResultSize: 1), (Name: 'DefineClass'; ArgumentCount: -1; ResultSize: 1), (Name:
    'LoadFromSuper'; ArgumentCount: 3; ResultSize: 1), (Name: 'LoadKeyedFromSuper'; ArgumentCount: 3; ResultSize:
    1), (Name: 'StoreKeyedToSuper'; ArgumentCount: 4; ResultSize: 1), (Name: 'StoreToSuper'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'MapGrow'; ArgumentCount: 1; ResultSize: 1), (Name: 'MapShrink'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'OrderedHashSetGrow'; ArgumentCount: 2; ResultSize: 1), (Name: 'SetGrow'; ArgumentCount:
    1; ResultSize: 1), (Name: 'SetShrink'; ArgumentCount: 1; ResultSize: 1), (Name: 'OrderedHashSetShrink';
    ArgumentCount: 1; ResultSize: 1), (Name: 'TheHole'; ArgumentCount: 0; ResultSize: 1), (Name:
    'WeakCollectionDelete'; ArgumentCount: 3; ResultSize: 1), (Name: 'WeakCollectionSet'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'OrderedHashMapGrow'; ArgumentCount: 2; ResultSize: 1), (Name: 'CompileOptimizedOSR';
    ArgumentCount: 0; ResultSize: 1), (Name: 'CompileOptimizedOSRFromMaglev'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'CompileOptimizedOSRFromMaglevInlined'; ArgumentCount: 2; ResultSize: 1), (Name:
    'LogOrTraceOptimizedOSREntry'; ArgumentCount: 0; ResultSize: 1), (Name: 'CompileLazy'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'CompileBaseline'; ArgumentCount: 1; ResultSize: 1), (Name: 'InstallBaselineCode';
    ArgumentCount: 1; ResultSize: 1), (Name: 'InstallSFICode'; ArgumentCount: 1; ResultSize: 1), (Name:
    'InstantiateAsmJs'; ArgumentCount: 4; ResultSize: 1), (Name: 'NotifyDeoptimized'; ArgumentCount: 0; ResultSize:
    1), (Name: 'ObserveNode'; ArgumentCount: 1; ResultSize: 1), (Name: 'ResolvePossiblyDirectEval'; ArgumentCount:
    6; ResultSize: 1), (Name: 'VerifyType'; ArgumentCount: 1; ResultSize: 1), (Name: 'CheckTurboshaftTypeOf';
    ArgumentCount: 2; ResultSize: 1), (Name: 'FunctionLogNextExecution'; ArgumentCount: 1; ResultSize: 1), (Name:
    'OptimizeMaglevEager'; ArgumentCount: 1; ResultSize: 1), (Name: 'StartMaglevOptimizeJob'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'OptimizeTurbofanEager'; ArgumentCount: 1; ResultSize: 1), (Name:
    'StartTurbofanOptimizeJob'; ArgumentCount: 1; ResultSize: 1), (Name: 'MarkLazyDeoptimized'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'ClearStepping'; ArgumentCount: 0; ResultSize: 1), (Name: 'CollectGarbage';
    ArgumentCount: 1; ResultSize: 1), (Name: 'DebugAsyncFunctionSuspended'; ArgumentCount: 3; ResultSize: 1), (Name:
    'DebugBreakAtEntry'; ArgumentCount: 1; ResultSize: 1), (Name: 'DebugCollectCoverage'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'DebugGetLoadedScriptIds'; ArgumentCount: 0; ResultSize: 1), (Name:
    'DebugOnFunctionCall'; ArgumentCount: 2; ResultSize: 1), (Name: 'DebugPrepareStepInSuspendedGenerator';
    ArgumentCount: 0; ResultSize: 1), (Name: 'DebugPromiseThen'; ArgumentCount: 1; ResultSize: 1), (Name:
    'DebugToggleBlockCoverage'; ArgumentCount: 1; ResultSize: 1), (Name: 'DebugTogglePreciseCoverage';
    ArgumentCount: 1; ResultSize: 1), (Name: 'FunctionGetInferredName'; ArgumentCount: 1; ResultSize: 1), (Name:
    'GetBreakLocations'; ArgumentCount: 1; ResultSize: 1), (Name: 'GetGeneratorScopeCount'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'GetGeneratorScopeDetails'; ArgumentCount: 2; ResultSize: 1), (Name:
    'HandleDebuggerStatement'; ArgumentCount: 0; ResultSize: 1), (Name: 'IsBreakOnException'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'IterableForEach'; ArgumentCount: 2; ResultSize: 1), (Name: 'LiveEditPatchScript';
    ArgumentCount: 2; ResultSize: 1), (Name: 'ProfileCreateSnapshotDataBlob'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'ScheduleBreak'; ArgumentCount: 0; ResultSize: 1), (Name: 'ScriptLocationFromLine2'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'SetGeneratorScopeVariableValue'; ArgumentCount: 4; ResultSize: 1), (Name:
    'IncBlockCounter'; ArgumentCount: 2; ResultSize: 1), (Name: 'ForInEnumerate'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ForInHasProperty'; ArgumentCount: 2; ResultSize: 1), (Name: 'TraceUnoptimizedBytecodeEntry';
    ArgumentCount: 3; ResultSize: 1), (Name: 'TraceUnoptimizedBytecodeExit'; ArgumentCount: 3; ResultSize: 1),
    (Name: 'TraceUpdateFeedback'; ArgumentCount: 3; ResultSize: 1), (Name: 'Call'; ArgumentCount: -1; ResultSize:
    1), (Name: 'FunctionGetScriptSource'; ArgumentCount: 1; ResultSize: 1), (Name: 'FunctionGetScriptId';
    ArgumentCount: 1; ResultSize: 1), (Name: 'FunctionGetScriptSourcePosition'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'FunctionGetSourceCode'; ArgumentCount: 1; ResultSize: 1), (Name: 'FunctionIsAPIFunction'; ArgumentCount:
    1; ResultSize: 1), (Name: 'AsyncFunctionAwait'; ArgumentCount: 2; ResultSize: 1), (Name: 'AsyncFunctionEnter';
    ArgumentCount: 2; ResultSize: 1), (Name: 'AsyncFunctionReject'; ArgumentCount: 2; ResultSize: 1), (Name:
    'AsyncFunctionResolve'; ArgumentCount: 2; ResultSize: 1), (Name: 'AsyncGeneratorAwait'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'AsyncGeneratorReject'; ArgumentCount: 2; ResultSize: 1), (Name: 'AsyncGeneratorResolve';
    ArgumentCount: 3; ResultSize: 1), (Name: 'AsyncGeneratorYieldWithAwait'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'CreateJSGeneratorObject'; ArgumentCount: 2; ResultSize: 1), (Name: 'GeneratorClose'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'GeneratorGetFunction'; ArgumentCount: 1; ResultSize: 1), (Name:
    'GeneratorGetResumeMode'; ArgumentCount: 1; ResultSize: 1), (Name: 'FormatList'; ArgumentCount: 2; ResultSize:
    1), (Name: 'FormatListToParts'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringToLowerCaseIntl'; ArgumentCount:
    1; ResultSize: 1), (Name: 'StringToLocaleLowerCase'; ArgumentCount: 2; ResultSize: 1), (Name:
    'StringToUpperCaseIntl'; ArgumentCount: 1; ResultSize: 1), (Name: 'Throw'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ThrowTargetNonFunction'; ArgumentCount: 2; ResultSize: 1), (Name: 'ThrowCalledNonCallable';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ThrowConstructedNonConstructable'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ThrowConstructorReturnedNonObject'; ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowInvalidStringLength';
    ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowInvalidTypedArrayAlignment'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'ThrowIteratorError'; ArgumentCount: 1; ResultSize: 1), (Name: 'ThrowSpreadArgError'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'ThrowIteratorResultNotAnObject'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ThrowNoAccess'; ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowNotConstructor'; ArgumentCount: 1; ResultSize:
    1), (Name: 'ThrowPatternAssignmentNonCoercible'; ArgumentCount: 1; ResultSize: 1), (Name: 'ThrowRangeError';
    ArgumentCount: -1; ResultSize: 1), (Name: 'ThrowReferenceError'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ThrowAccessedUninitializedVariable'; ArgumentCount: 1; ResultSize: 1), (Name: 'VarargStackOverflow';
    ArgumentCount: -1; ResultSize: 1), (Name: 'ThrowStackOverflow'; ArgumentCount: 0; ResultSize: 1), (Name:
    'ThrowSymbolAsyncIteratorInvalid'; ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowSymbolIteratorInvalid';
    ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowThrowMethodMissing'; ArgumentCount: 0; ResultSize: 1), (Name:
    'ThrowTypeError'; ArgumentCount: -1; ResultSize: 1), (Name: 'ThrowTypeErrorIfStrict'; ArgumentCount: -1;
    ResultSize: 1), (Name: 'ReThrow'; ArgumentCount: 1; ResultSize: 1), (Name: 'ReThrowWithMessage'; ArgumentCount:
    2; ResultSize: 1), (Name: 'AccessCheck'; ArgumentCount: 1; ResultSize: 1), (Name: 'AllocateByteArray';
    ArgumentCount: 1; ResultSize: 1), (Name: 'AllocateInYoungGeneration'; ArgumentCount: 2; ResultSize: 1), (Name:
    'AllocateInOldGeneration'; ArgumentCount: 2; ResultSize: 1), (Name: 'AllocateInSharedHeap'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'AllowDynamicFunction'; ArgumentCount: 1; ResultSize: 1), (Name:
    'CreateAsyncFromSyncIterator'; ArgumentCount: 1; ResultSize: 1), (Name: 'CreateListFromArrayLike';
    ArgumentCount: 1; ResultSize: 1), (Name: 'DoubleToStringWithRadix'; ArgumentCount: 2; ResultSize: 1), (Name:
    'FatalProcessOutOfMemoryInAllocateRaw'; ArgumentCount: 0; ResultSize: 1), (Name:
    'FatalProcessOutOfMemoryInvalidArrayLength'; ArgumentCount: 0; ResultSize: 1), (Name: 'FatalInvalidSize';
    ArgumentCount: 0; ResultSize: 1), (Name: 'GetAndResetRuntimeCallStats'; ArgumentCount: -1; ResultSize: 1),
    (Name: 'GetAndResetTurboProfilingData'; ArgumentCount: 0; ResultSize: 1), (Name: 'GetTemplateObject';
    ArgumentCount: 3; ResultSize: 1), (Name: 'IncrementUseCounter'; ArgumentCount: 1; ResultSize: 1), (Name:
    'InvalidateStringWrapperToPrimitiveProtector'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterrupt_Ignition'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterruptWithStackCheck_Ignition'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterrupt_Sparkplug'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterruptWithStackCheck_Sparkplug'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterrupt_Maglev'; ArgumentCount: 1; ResultSize: 1), (Name:
    'BytecodeBudgetInterruptWithStackCheck_Maglev'; ArgumentCount: 1; ResultSize: 1), (Name:
    'NotifyContextCellStateWillChange'; ArgumentCount: 1; ResultSize: 1), (Name: 'NewError'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'NewReferenceError'; ArgumentCount: 2; ResultSize: 1), (Name: 'NewTypeError';
    ArgumentCount: -1; ResultSize: 1), (Name: 'OrdinaryHasInstance'; ArgumentCount: 2; ResultSize: 1), (Name:
    'PropagateException'; ArgumentCount: 0; ResultSize: 1), (Name: 'ReportMessageFromMicrotask'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'RunMicrotaskCallback'; ArgumentCount: 2; ResultSize: 1), (Name:
    'PerformMicrotaskCheckpoint'; ArgumentCount: 0; ResultSize: 1), (Name: 'SharedValueBarrierSlow'; ArgumentCount:
    1; ResultSize: 1), (Name: 'StackGuard'; ArgumentCount: 0; ResultSize: 1), (Name: 'HandleNoHeapWritesInterrupts';
    ArgumentCount: 0; ResultSize: 1), (Name: 'StackGuardWithGap'; ArgumentCount: 1; ResultSize: 1), (Name:
    'TerminateExecution'; ArgumentCount: 0; ResultSize: 1), (Name: 'Typeof'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'UnwindAndFindExceptionHandler'; ArgumentCount: 0; ResultSize: 1), (Name:
    'AddLhsIsStringConstantInternalize'; ArgumentCount: 4; ResultSize: 1), (Name:
    'AddRhsIsStringConstantInternalize'; ArgumentCount: 4; ResultSize: 1), (Name: 'CreateArrayLiteral';
    ArgumentCount: 4; ResultSize: 1), (Name: 'CreateObjectLiteral'; ArgumentCount: 4; ResultSize: 1), (Name:
    'SetPrototypeProperties'; ArgumentCount: 4; ResultSize: 1), (Name: 'CreateRegExpLiteral'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'DynamicImportCall'; ArgumentCount: -1; ResultSize: 1), (Name: 'GetImportMetaObject';
    ArgumentCount: 0; ResultSize: 1), (Name: 'GetModuleNamespace'; ArgumentCount: 1; ResultSize: 1), (Name:
    'GetModuleNamespaceExport'; ArgumentCount: 2; ResultSize: 1), (Name: 'ArrayBufferMaxByteLength'; ArgumentCount:
    0; ResultSize: 1), (Name: 'IsSmi'; ArgumentCount: 1; ResultSize: 1), (Name: 'MaxSmi'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'NumberToStringSlow'; ArgumentCount: 1; ResultSize: 1), (Name: 'Float64ToStringSlow';
    ArgumentCount: 0; ResultSize: 1), (Name: 'StringParseFloat'; ArgumentCount: 1; ResultSize: 1), (Name:
    'StringParseInt'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringToNumber'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'AddAsyncDisposableValue'; ArgumentCount: 2; ResultSize: 1), (Name: 'AddDictionaryProperty';
    ArgumentCount: 3; ResultSize: 1), (Name: 'AddDisposableValue'; ArgumentCount: 2; ResultSize: 1), (Name:
    'AddPrivateBrand'; ArgumentCount: 4; ResultSize: 1), (Name: 'AllocateHeapNumber'; ArgumentCount: 0; ResultSize:
    1), (Name: 'CompleteInobjectSlackTrackingForMap'; ArgumentCount: 1; ResultSize: 1), (Name: 'CopyDataProperties';
    ArgumentCount: 2; ResultSize: 1), (Name: 'CopyDataPropertiesWithExcludedPropertiesOnStack'; ArgumentCount: -1;
    ResultSize: 1), (Name: 'CreateDataProperty'; ArgumentCount: 3; ResultSize: 1), (Name: 'CreateIterResultObject';
    ArgumentCount: 2; ResultSize: 1), (Name: 'CreatePrivateAccessors'; ArgumentCount: 2; ResultSize: 1), (Name:
    'DefineAccessorPropertyUnchecked'; ArgumentCount: 5; ResultSize: 1), (Name: 'DefineKeyedOwnPropertyInLiteral';
    ArgumentCount: 6; ResultSize: 1), (Name: 'DefineGetterPropertyUnchecked'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'DefineSetterPropertyUnchecked'; ArgumentCount: 4; ResultSize: 1), (Name: 'DeleteProperty';
    ArgumentCount: 3; ResultSize: 1), (Name: 'DisposeDisposableStack'; ArgumentCount: 5; ResultSize: 1), (Name:
    'GetDerivedMap'; ArgumentCount: 2; ResultSize: 1), (Name: 'GetFunctionName'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'GetOwnPropertyDescriptorObject'; ArgumentCount: 2; ResultSize: 1), (Name: 'GetOwnPropertyKeys';
    ArgumentCount: 2; ResultSize: 1), (Name: 'GetPrivateMember'; ArgumentCount: 2; ResultSize: 1), (Name:
    'GetProperty'; ArgumentCount: -1; ResultSize: 1), (Name: 'HandleExceptionsInDisposeDisposableStack';
    ArgumentCount: 3; ResultSize: 1), (Name: 'HasFastPackedElements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasInPrototypeChain'; ArgumentCount: 2; ResultSize: 1), (Name: 'HasProperty'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'InitializeDisposableStack'; ArgumentCount: 0; ResultSize: 1), (Name: 'InternalSetPrototype';
    ArgumentCount: 2; ResultSize: 1), (Name: 'IsJSReceiver'; ArgumentCount: 1; ResultSize: 1), (Name:
    'JSReceiverPreventExtensionsDontThrow'; ArgumentCount: 1; ResultSize: 1), (Name:
    'JSReceiverPreventExtensionsThrow'; ArgumentCount: 1; ResultSize: 1), (Name: 'JSReceiverGetPrototypeOf';
    ArgumentCount: 1; ResultSize: 1), (Name: 'JSReceiverSetPrototypeOfDontThrow'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'JSReceiverSetPrototypeOfThrow'; ArgumentCount: 2; ResultSize: 1), (Name: 'LoadPrivateGetter';
    ArgumentCount: 1; ResultSize: 1), (Name: 'LoadPrivateSetter'; ArgumentCount: 1; ResultSize: 1), (Name:
    'NewObject'; ArgumentCount: 2; ResultSize: 1), (Name: 'ObjectCreate'; ArgumentCount: 2; ResultSize: 1), (Name:
    'ObjectEntries'; ArgumentCount: 1; ResultSize: 1), (Name: 'ObjectEntriesSkipFastPath'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'ObjectGetOwnPropertyNames'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ObjectGetOwnPropertyNamesTryFast'; ArgumentCount: 1; ResultSize: 1), (Name: 'ObjectHasOwnProperty';
    ArgumentCount: 2; ResultSize: 1), (Name: 'HasOwnConstDataProperty'; ArgumentCount: 2; ResultSize: 1), (Name:
    'ObjectIsExtensible'; ArgumentCount: 1; ResultSize: 1), (Name: 'ObjectKeys'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ObjectValues'; ArgumentCount: 1; ResultSize: 1), (Name: 'ObjectValuesSkipFastPath'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'OptimizeObjectForAddingMultipleProperties'; ArgumentCount: 2; ResultSize: 1), (Name:
    'SetDataProperties'; ArgumentCount: 2; ResultSize: 1), (Name: 'SetFunctionName'; ArgumentCount: 2; ResultSize:
    1), (Name: 'SetKeyedProperty'; ArgumentCount: 3; ResultSize: 1), (Name: 'DefineObjectOwnProperty';
    ArgumentCount: 3; ResultSize: 1), (Name: 'SetNamedProperty'; ArgumentCount: 3; ResultSize: 1), (Name:
    'SetOwnPropertyIgnoreAttributes'; ArgumentCount: 4; ResultSize: 1), (Name: 'ShrinkNameDictionary';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ShrinkSwissNameDictionary'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ToFastProperties'; ArgumentCount: 1; ResultSize: 1), (Name: 'ToLength'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'ToName'; ArgumentCount: 1; ResultSize: 1), (Name: 'ToNumber'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ToNumeric'; ArgumentCount: 1; ResultSize: 1), (Name: 'ToObject'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ToString'; ArgumentCount: 1; ResultSize: 1), (Name: 'TryMigrateInstance'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'TryMigrateInstanceAndMarkMapAsMigrationTarget'; ArgumentCount: 1; ResultSize: 1), (Name:
    'SetPrivateMember'; ArgumentCount: 3; ResultSize: 1), (Name: 'SwissTableAdd'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'SwissTableAllocate'; ArgumentCount: 1; ResultSize: 1), (Name: 'SwissTableDelete'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'SwissTableDetailsAt'; ArgumentCount: 2; ResultSize: 1), (Name:
    'SwissTableElementsCount'; ArgumentCount: 1; ResultSize: 1), (Name: 'SwissTableEquals'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'SwissTableFindEntry'; ArgumentCount: 2; ResultSize: 1), (Name: 'SwissTableUpdate';
    ArgumentCount: 4; ResultSize: 1), (Name: 'SwissTableValueAt'; ArgumentCount: 2; ResultSize: 1), (Name:
    'SwissTableKeyAt'; ArgumentCount: 2; ResultSize: 1), (Name: 'Add'; ArgumentCount: 2; ResultSize: 1), (Name:
    'Equal'; ArgumentCount: 2; ResultSize: 1), (Name: 'GreaterThan'; ArgumentCount: 2; ResultSize: 1), (Name:
    'GreaterThanOrEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'LessThan'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'LessThanOrEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'NotEqual'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'StrictEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'StrictNotEqual'; ArgumentCount: 2; ResultSize:
    1), (Name: 'ReferenceEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'EnqueueMicrotask'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'PromiseHookAfter'; ArgumentCount: 1; ResultSize: 1), (Name: 'PromiseHookBefore';
    ArgumentCount: 1; ResultSize: 1), (Name: 'PromiseHookInit'; ArgumentCount: 2; ResultSize: 1), (Name:
    'PromiseRejectEventFromStack'; ArgumentCount: 2; ResultSize: 1), (Name: 'PromiseRevokeReject'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'RejectPromise'; ArgumentCount: 3; ResultSize: 1), (Name: 'ResolvePromise';
    ArgumentCount: 2; ResultSize: 1), (Name: 'PromiseRejectAfterResolved'; ArgumentCount: 2; ResultSize: 1), (Name:
    'PromiseResolveAfterResolved'; ArgumentCount: 2; ResultSize: 1), (Name: 'ConstructSuppressedError';
    ArgumentCount: 3; ResultSize: 1), (Name: 'ConstructAggregateErrorHelper'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'ConstructInternalAggregateErrorHelper'; ArgumentCount: -1; ResultSize: 1), (Name:
    'CheckProxyGetSetTrapResult'; ArgumentCount: 2; ResultSize: 1), (Name: 'CheckProxyHasTrapResult'; ArgumentCount:
    2; ResultSize: 1), (Name: 'CheckProxyDeleteTrapResult'; ArgumentCount: 2; ResultSize: 1), (Name:
    'GetPropertyWithReceiver'; ArgumentCount: 3; ResultSize: 1), (Name: 'IsJSProxy'; ArgumentCount: 1; ResultSize:
    1), (Name: 'JSProxyGetHandler'; ArgumentCount: 1; ResultSize: 1), (Name: 'JSProxyGetTarget'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'SetPropertyWithReceiver'; ArgumentCount: 4; ResultSize: 1), (Name: 'RegExpBuildIndices';
    ArgumentCount: 3; ResultSize: 1), (Name: 'RegExpGrowRegExpMatchInfo'; ArgumentCount: 2; ResultSize: 1), (Name:
    'RegExpExecMultiple'; ArgumentCount: 3; ResultSize: 1), (Name: 'RegExpInitializeAndCompile'; ArgumentCount: 3;
    ResultSize: 1), (Name: 'RegExpMatchGlobalAtom'; ArgumentCount: 3; ResultSize: 1), (Name: 'RegExpReplaceRT';
    ArgumentCount: 3; ResultSize: 1), (Name: 'RegExpSplit'; ArgumentCount: 3; ResultSize: 1), (Name:
    'RegExpStringFromFlags'; ArgumentCount: 1; ResultSize: 1), (Name: 'StringReplaceNonGlobalRegExpWithFunction';
    ArgumentCount: 3; ResultSize: 1), (Name: 'StringSplit'; ArgumentCount: 4; ResultSize: 1), (Name: 'RegExpExec';
    ArgumentCount: 4; ResultSize: 1), (Name: 'RegExpExperimentalOneshotExec'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'ThrowConstAssignError'; ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowUsingAssignError'; ArgumentCount:
    0; ResultSize: 1), (Name: 'ThrowAwaitUsingAssignError'; ArgumentCount: 0; ResultSize: 1), (Name:
    'DeclareEvalFunction'; ArgumentCount: 2; ResultSize: 1), (Name: 'DeclareEvalVar'; ArgumentCount: 1; ResultSize:
    1), (Name: 'DeclareGlobals'; ArgumentCount: 2; ResultSize: 1), (Name: 'DeclareModuleExports'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'DeleteLookupSlot'; ArgumentCount: 1; ResultSize: 1), (Name: 'LoadLookupSlot';
    ArgumentCount: 1; ResultSize: 1), (Name: 'LoadLookupSlotInsideTypeof'; ArgumentCount: 1; ResultSize: 1), (Name:
    'LoadLookupSlotForCall_Baseline'; ArgumentCount: 2; ResultSize: 1), (Name: 'NewClosure'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'NewClosure_Tenured'; ArgumentCount: 2; ResultSize: 1), (Name: 'NewFunctionContext';
    ArgumentCount: 1; ResultSize: 1), (Name: 'NewRestParameter'; ArgumentCount: 1; ResultSize: 1), (Name:
    'NewSloppyArguments'; ArgumentCount: 1; ResultSize: 1), (Name: 'NewStrictArguments'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'PushBlockContext'; ArgumentCount: 1; ResultSize: 1), (Name: 'PushCatchContext';
    ArgumentCount: 2; ResultSize: 1), (Name: 'PushWithContext'; ArgumentCount: 2; ResultSize: 1), (Name:
    'StoreGlobalNoHoleCheckForReplLetOrConst'; ArgumentCount: 2; ResultSize: 1), (Name: 'StoreLookupSlot_Sloppy';
    ArgumentCount: 2; ResultSize: 1), (Name: 'StoreLookupSlot_SloppyHoisting'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'StoreLookupSlot_Strict'; ArgumentCount: 2; ResultSize: 1), (Name: 'ShadowRealmWrappedFunctionCreate';
    ArgumentCount: 2; ResultSize: 1), (Name: 'ShadowRealmImportValue'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ShadowRealmThrow'; ArgumentCount: 2; ResultSize: 1), (Name: 'FlattenString'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'GetSubstitution'; ArgumentCount: 5; ResultSize: 1), (Name: 'InternalizeString'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'StringAdd'; ArgumentCount: 2; ResultSize: 1), (Name:
    'StringAdd_LhsIsStringConstant_Internalize'; ArgumentCount: 4; ResultSize: 1), (Name:
    'StringAdd_RhsIsStringConstant_Internalize'; ArgumentCount: 4; ResultSize: 1), (Name: 'StringBuilderConcat';
    ArgumentCount: 3; ResultSize: 1), (Name: 'StringCharCodeAt'; ArgumentCount: 2; ResultSize: 1), (Name:
    'StringCodePointAt'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringCompare'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'StringEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringEscapeQuotes'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'StringGreaterThan'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringGreaterThanOrEqual';
    ArgumentCount: 2; ResultSize: 1), (Name: 'StringIsWellFormed'; ArgumentCount: 1; ResultSize: 1), (Name:
    'StringLastIndexOf'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringLessThan'; ArgumentCount: 2; ResultSize:
    1), (Name: 'StringLessThanOrEqual'; ArgumentCount: 2; ResultSize: 1), (Name: 'StringMaxLength'; ArgumentCount:
    0; ResultSize: 1), (Name: 'StringReplaceOneCharWithString'; ArgumentCount: 3; ResultSize: 1), (Name:
    'StringSubstring'; ArgumentCount: 3; ResultSize: 1), (Name: 'StringToArray'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'StringToWellFormed'; ArgumentCount: 1; ResultSize: 1), (Name: 'CreatePrivateNameSymbol'; ArgumentCount:
    1; ResultSize: 1), (Name: 'CreatePrivateBrandSymbol'; ArgumentCount: 1; ResultSize: 1), (Name:
    'CreatePrivateSymbol'; ArgumentCount: -1; ResultSize: 1), (Name: 'SymbolDescriptiveString'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'SymbolIsPrivate'; ArgumentCount: 1; ResultSize: 1), (Name: 'Abort'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'AbortCSADcheck'; ArgumentCount: 1; ResultSize: 1), (Name: 'AbortJS'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'ActiveTierIsIgnition'; ArgumentCount: 1; ResultSize: 1), (Name: 'ActiveTierIsSparkplug';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ActiveTierIsMaglev'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ActiveTierIsTurbofan'; ArgumentCount: 1; ResultSize: 1), (Name: 'AllocateHeapNumberWithValue'; ArgumentCount:
    1; ResultSize: 1), (Name: 'ArrayBufferDetachForceWasm'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ArrayIteratorProtector'; ArgumentCount: 0; ResultSize: 1), (Name: 'ArraySpeciesProtector'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'BaselineOsr'; ArgumentCount: -1; ResultSize: 1), (Name: 'BenchMaglev'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'BenchTurbofan'; ArgumentCount: 2; ResultSize: 1), (Name: 'VerifyGetJSBuiltinState';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ClearFunctionFeedback'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ClearMegamorphicStubCache'; ArgumentCount: 0; ResultSize: 1), (Name: 'CompleteInobjectSlackTracking';
    ArgumentCount: 1; ResultSize: 1), (Name: 'ConstructConsString'; ArgumentCount: 2; ResultSize: 1), (Name:
    'ConstructDouble'; ArgumentCount: 2; ResultSize: 1), (Name: 'ConstructInternalizedString'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'ConstructSlicedString'; ArgumentCount: 2; ResultSize: 1), (Name: 'ConstructThinString';
    ArgumentCount: 1; ResultSize: 1), (Name: 'CurrentFrameIsTurbofan'; ArgumentCount: 0; ResultSize: 1), (Name:
    'DebugPrint'; ArgumentCount: -1; ResultSize: 1), (Name: 'DebugPrintCppHeapPointerTable'; ArgumentCount: -1;
    ResultSize: 1), (Name: 'DebugPrintCppHeapPointerTableFilterTag'; ArgumentCount: -1; ResultSize: 1), (Name:
    'DebugPrintExternalPointerTable'; ArgumentCount: -1; ResultSize: 1), (Name:
    'DebugPrintExternalPointerTableFilterTag'; ArgumentCount: -1; ResultSize: 1), (Name: 'DebugPrintGeneric';
    ArgumentCount: -1; ResultSize: 1), (Name: 'DebugPrintFloat'; ArgumentCount: 5; ResultSize: 1), (Name:
    'DebugPrintPtr'; ArgumentCount: 1; ResultSize: 1), (Name: 'DebugPrintWord'; ArgumentCount: 5; ResultSize: 1),
    (Name: 'DebugTrace'; ArgumentCount: 0; ResultSize: 1), (Name: 'DebugTraceMinimal'; ArgumentCount: 0; ResultSize:
    1), (Name: 'DeoptimizeFunction'; ArgumentCount: 1; ResultSize: 1), (Name: 'DisableOptimizationFinalization';
    ArgumentCount: 0; ResultSize: 1), (Name: 'DisallowCodegenFromStrings'; ArgumentCount: 1; ResultSize: 1), (Name:
    'DisassembleFunction'; ArgumentCount: 1; ResultSize: 1), (Name: 'EnableCodeLoggingForTesting'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'EnsureFeedbackVectorForFunction'; ArgumentCount: 1; ResultSize: 1), (Name:
    'FinalizeOptimization'; ArgumentCount: 0; ResultSize: 1), (Name: 'ForceFlush'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'MajorGCForCompilerTesting'; ArgumentCount: 0; ResultSize: 1), (Name: 'GetAbstractModuleSource';
    ArgumentCount: 0; ResultSize: 1), (Name: 'GetBytecode'; ArgumentCount: 1; ResultSize: 1), (Name:
    'ExhaustInterruptBudget'; ArgumentCount: 1; ResultSize: 1), (Name: 'GetCallable'; ArgumentCount: 1; ResultSize:
    1), (Name: 'GetFeedback'; ArgumentCount: 1; ResultSize: 1), (Name: 'GetFunctionForCurrentFrame'; ArgumentCount:
    0; ResultSize: 1), (Name: 'GetInitializerFunction'; ArgumentCount: 1; ResultSize: 1), (Name:
    'GetOptimizationStatus'; ArgumentCount: 1; ResultSize: 1), (Name: 'GetUndetectable'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'GetWeakCollectionSize'; ArgumentCount: 1; ResultSize: 1), (Name: 'GlobalPrint';
    ArgumentCount: -1; ResultSize: 1), (Name: 'HasCowElements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasDictionaryElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasDoubleElements'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'HasElementsInALargeObjectSpace'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasFastElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasFastProperties'; ArgumentCount: 1; ResultSize:
    1), (Name: 'HasFixedBigInt64Elements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedBigUint64Elements';
    ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedFloat16Elements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasFixedFloat32Elements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedFloat64Elements'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'HasFixedInt16Elements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasFixedInt32Elements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedInt8Elements'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'HasFixedUint16Elements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasFixedUint32Elements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedUint8ClampedElements';
    ArgumentCount: 1; ResultSize: 1), (Name: 'HasFixedUint8Elements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasHoleyElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasObjectElements'; ArgumentCount: 1; ResultSize:
    1), (Name: 'HasPackedElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HasSloppyArgumentsElements';
    ArgumentCount: 1; ResultSize: 1), (Name: 'HasSmiElements'; ArgumentCount: 1; ResultSize: 1), (Name:
    'HasSmiOrObjectElements'; ArgumentCount: 1; ResultSize: 1), (Name: 'HaveSameMap'; ArgumentCount: 2; ResultSize:
    1), (Name: 'HeapObjectVerify'; ArgumentCount: 1; ResultSize: 1), (Name: 'ICsAreEnabled'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'InLargeObjectSpace'; ArgumentCount: 1; ResultSize: 1), (Name: 'InstallBytecode';
    ArgumentCount: 2; ResultSize: 1), (Name: 'InYoungGeneration'; ArgumentCount: 1; ResultSize: 1), (Name:
    'Is64Bit'; ArgumentCount: 0; ResultSize: 1), (Name: 'IsAtomicsWaitAllowed'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'IsBeingInterpreted'; ArgumentCount: 0; ResultSize: 1), (Name: 'IsConcatSpreadableProtector';
    ArgumentCount: 0; ResultSize: 1), (Name: 'IsConcurrentRecompilationSupported'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'IsDictPropertyConstTrackingEnabled'; ArgumentCount: 0; ResultSize: 1), (Name: 'IsEfficiencyModeEnabled';
    ArgumentCount: 0; ResultSize: 1), (Name: 'IsInPlaceInternalizableString'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'IsInternalizedString'; ArgumentCount: 1; ResultSize: 1), (Name: 'StringToCString'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'StringUtf8Value'; ArgumentCount: 1; ResultSize: 1), (Name: 'IsUndefinedDoubleEnabled';
    ArgumentCount: 0; ResultSize: 1), (Name: 'IsMaglevEnabled'; ArgumentCount: 0; ResultSize: 1), (Name:
    'IsSameHeapObject'; ArgumentCount: 2; ResultSize: 1), (Name: 'IsSharedString'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'IsInWritableSharedSpace'; ArgumentCount: 1; ResultSize: 1), (Name: 'IsSparkplugEnabled'; ArgumentCount:
    0; ResultSize: 1), (Name: 'IsTurbofanEnabled'; ArgumentCount: 0; ResultSize: 1), (Name:
    'IsWasmTieringPredictable'; ArgumentCount: 0; ResultSize: 1), (Name: 'MapIteratorProtector'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'NeverOptimizeFunction'; ArgumentCount: 1; ResultSize: 1), (Name:
    'NewRegExpWithBacktrackLimit'; ArgumentCount: 3; ResultSize: 1), (Name: 'NoElementsProtector'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'NotifyContextDisposed'; ArgumentCount: 0; ResultSize: 1), (Name:
    'SetPriorityBestEffort'; ArgumentCount: 0; ResultSize: 1), (Name: 'SetPriorityUserVisible'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'SetPriorityUserBlocking'; ArgumentCount: 0; ResultSize: 1), (Name:
    'OptimizeMaglevOnNextCall'; ArgumentCount: -1; ResultSize: 1), (Name: 'OptimizeFunctionOnNextCall';
    ArgumentCount: -1; ResultSize: 1), (Name: 'OptimizeOsr'; ArgumentCount: -1; ResultSize: 1), (Name:
    'PrepareFunctionForOptimization'; ArgumentCount: -1; ResultSize: 1), (Name: 'PretenureAllocationSite';
    ArgumentCount: 1; ResultSize: 1), (Name: 'PrintWithNameForAssert'; ArgumentCount: 2; ResultSize: 1), (Name:
    'PromiseSpeciesProtector'; ArgumentCount: 0; ResultSize: 1), (Name: 'RegExpSpeciesProtector'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'RegexpHasBytecode'; ArgumentCount: 2; ResultSize: 1), (Name: 'RegexpHasNativeCode';
    ArgumentCount: 2; ResultSize: 1), (Name: 'RegexpIsUnmodified'; ArgumentCount: 1; ResultSize: 1), (Name:
    'RegexpTypeTag'; ArgumentCount: 1; ResultSize: 1), (Name: 'RunningInSimulator'; ArgumentCount: 0; ResultSize:
    1), (Name: 'RuntimeEvaluateREPL'; ArgumentCount: 1; ResultSize: 1), (Name: 'ScheduleGCInStackCheck';
    ArgumentCount: 0; ResultSize: 1), (Name: 'SerializeDeserializeNow'; ArgumentCount: 0; ResultSize: 1), (Name:
    'SetAllocationTimeout'; ArgumentCount: -1; ResultSize: 1), (Name: 'SetBatterySaverMode'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'SetForceSlowPath'; ArgumentCount: 1; ResultSize: 1), (Name: 'SetIteratorProtector';
    ArgumentCount: 0; ResultSize: 1), (Name: 'SharedGC'; ArgumentCount: 0; ResultSize: 1), (Name: 'ShareObject';
    ArgumentCount: 1; ResultSize: 1), (Name: 'SimulateNewspaceFull'; ArgumentCount: 0; ResultSize: 1), (Name:
    'StringIsFlat'; ArgumentCount: 1; ResultSize: 1), (Name: 'StringIteratorProtector'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'StringWrapperToPrimitiveProtector'; ArgumentCount: 0; ResultSize: 1), (Name:
    'SystemBreak'; ArgumentCount: 0; ResultSize: 1), (Name: 'TakeHeapSnapshot'; ArgumentCount: -1; ResultSize: 1),
    (Name: 'TraceEnter'; ArgumentCount: 0; ResultSize: 1), (Name: 'TraceExit'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'TurbofanStaticAssert'; ArgumentCount: 1; ResultSize: 1), (Name: 'TypedArraySpeciesProtector';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WaitForBackgroundOptimization'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'DeoptimizeNow'; ArgumentCount: 0; ResultSize: 1), (Name: 'LeakHole'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'GetHoleNaNLower'; ArgumentCount: 0; ResultSize: 1), (Name: 'GetHoleNaNUpper'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'GetHoleNaN'; ArgumentCount: 0; ResultSize: 1), (Name: 'GetUndefinedNaN'; ArgumentCount:
    0; ResultSize: 1), (Name: 'ArrayBufferDetach'; ArgumentCount: -1; ResultSize: 1), (Name:
    'ArrayBufferSetDetachKey'; ArgumentCount: 2; ResultSize: 1), (Name: 'GrowableSharedArrayBufferByteLength';
    ArgumentCount: 1; ResultSize: 1), (Name: 'TypedArrayCopyElements'; ArgumentCount: 3; ResultSize: 1), (Name:
    'TypedArrayGetBuffer'; ArgumentCount: 1; ResultSize: 1), (Name: 'TypedArraySet'; ArgumentCount: 2; ResultSize:
    1), (Name: 'TypedArraySortFast'; ArgumentCount: 1; ResultSize: 1), (Name: 'ThrowWasmJSPISuspendError';
    ArgumentCount: 0; ResultSize: 1), (Name: 'ThrowWasmFXSuspendError'; ArgumentCount: 0; ResultSize: 1), (Name:
    'ThrowWasmError'; ArgumentCount: 1; ResultSize: 1), (Name: 'TrapHandlerThrowWasmError'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'ThrowWasmStackOverflow'; ArgumentCount: 0; ResultSize: 1), (Name: 'WasmI32AtomicWait';
    ArgumentCount: 4; ResultSize: 1), (Name: 'WasmI64AtomicWait'; ArgumentCount: 5; ResultSize: 1), (Name:
    'WasmManagedObjectWait'; ArgumentCount: 5; ResultSize: 1), (Name: 'WasmWaitqueueNew'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'WasmMemoryGrow'; ArgumentCount: 2; ResultSize: 1), (Name: 'WasmStackGuard';
    ArgumentCount: 1; ResultSize: 1), (Name: 'WasmStackGuardLoop'; ArgumentCount: 0; ResultSize: 1), (Name:
    'WasmThrow'; ArgumentCount: 3; ResultSize: 1), (Name: 'WasmReThrow'; ArgumentCount: 1; ResultSize: 1), (Name:
    'WasmThrowJSTypeError'; ArgumentCount: 0; ResultSize: 1), (Name: 'WasmThrowTypeError'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'WasmThrowRangeError'; ArgumentCount: 1; ResultSize: 1), (Name:
    'WasmThrowDataViewTypeError'; ArgumentCount: 2; ResultSize: 1), (Name: 'WasmThrowDataViewDetachedError';
    ArgumentCount: 1; ResultSize: 1), (Name: 'WasmRefFunc'; ArgumentCount: 1; ResultSize: 1), (Name:
    'WasmInternalFunctionCreateExternal'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmFunctionTableGet';
    ArgumentCount: 3; ResultSize: 1), (Name: 'WasmFunctionTableSet'; ArgumentCount: 4; ResultSize: 1), (Name:
    'WasmTableInit'; ArgumentCount: 6; ResultSize: 1), (Name: 'WasmTableCopy'; ArgumentCount: 6; ResultSize: 1),
    (Name: 'WasmTableGrow'; ArgumentCount: 3; ResultSize: 1), (Name: 'WasmTableFill'; ArgumentCount: 5; ResultSize:
    1), (Name: 'WasmJSToWasmObject'; ArgumentCount: 2; ResultSize: 1), (Name: 'WasmWasmToJSObject'; ArgumentCount:
    1; ResultSize: 1), (Name: 'WasmCompileLazy'; ArgumentCount: 2; ResultSize: 1), (Name:
    'WasmAllocateFeedbackVector'; ArgumentCount: 3; ResultSize: 1), (Name: 'WasmLiftoffDeoptFinish'; ArgumentCount:
    1; ResultSize: 1), (Name: 'TierUpJSToWasmWrapper'; ArgumentCount: 1; ResultSize: 1), (Name:
    'IsWasmExternalFunction'; ArgumentCount: 1; ResultSize: 1), (Name: 'TierUpWasmToJSWrapper'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'WasmTriggerTierUp'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmDebugBreak';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WasmAllocateDescriptorStruct'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'WasmArrayCopy'; ArgumentCount: 5; ResultSize: 1), (Name: 'WasmArrayNewSegment'; ArgumentCount: 5;
    ResultSize: 1), (Name: 'WasmArrayInitSegment'; ArgumentCount: 6; ResultSize: 1), (Name: 'WasmAllocateSuspender';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WasmAllocateContinuation'; ArgumentCount: 3; ResultSize: 1), (Name:
    'WasmAllocateBoundContinuation'; ArgumentCount: 3; ResultSize: 1), (Name: 'ClearWasmSuspenderResumeField';
    ArgumentCount: 1; ResultSize: 1), (Name: 'WasmCastToSpecialPrimitiveArray'; ArgumentCount: 2; ResultSize: 1),
    (Name: 'WasmStringAdd_CheckNone_Shared'; ArgumentCount: 2; ResultSize: 1), (Name: 'WasmStringNewSegmentWtf8';
    ArgumentCount: 5; ResultSize: 1), (Name: 'WasmStringNewWtf8'; ArgumentCount: 5; ResultSize: 1), (Name:
    'WasmStringNewWtf8Array'; ArgumentCount: 5; ResultSize: 1), (Name: 'WasmStringNewWtf16'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'WasmStringNewWtf16Array'; ArgumentCount: 4; ResultSize: 1), (Name: 'WasmStringConst';
    ArgumentCount: 2; ResultSize: 1), (Name: 'WasmStringMeasureUtf8'; ArgumentCount: 1; ResultSize: 1), (Name:
    'WasmStringMeasureWtf8'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmStringEncodeWtf8'; ArgumentCount: 5;
    ResultSize: 1), (Name: 'WasmStringEncodeWtf16'; ArgumentCount: 6; ResultSize: 1), (Name:
    'WasmStringEncodeWtf8Array'; ArgumentCount: 4; ResultSize: 1), (Name: 'WasmStringToUtf8Array'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'WasmStringAsWtf8'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmStringViewWtf8Encode';
    ArgumentCount: 7; ResultSize: 1), (Name: 'WasmStringViewWtf8Slice'; ArgumentCount: 3; ResultSize: 1), (Name:
    'WasmStringFromCodePoint'; ArgumentCount: 2; ResultSize: 1), (Name: 'WasmStringHash'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'WasmSubstring'; ArgumentCount: 3; ResultSize: 1), (Name: 'WasmSubstringShared';
    ArgumentCount: 3; ResultSize: 1), (Name: 'WasmConfigureAllPrototypes'; ArgumentCount: 4; ResultSize: 1), (Name:
    'WasmConfigureAllPrototypesOpt'; ArgumentCount: 3; ResultSize: 1), (Name: 'DebugCollectWasmCoverage';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WasmTypeAssertionFailed'; ArgumentCount: 0; ResultSize: 1), (Name:
    'BuildRefTypeBitfield'; ArgumentCount: 2; ResultSize: 1), (Name: 'CheckIsOnCentralStack'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'CountUnoptimizedWasmToJSWrapper'; ArgumentCount: 1; ResultSize: 1), (Name:
    'DisallowWasmCodegen'; ArgumentCount: 1; ResultSize: 1), (Name: 'EstimateCurrentMemoryConsumption';
    ArgumentCount: 0; ResultSize: 1), (Name: 'FlushLiftoffCode'; ArgumentCount: 0; ResultSize: 1), (Name:
    'FreezeWasmLazyCompilation'; ArgumentCount: 1; ResultSize: 1), (Name: 'GenerateWasmCompilationHints';
    ArgumentCount: 1; ResultSize: 1), (Name: 'GetWasmExceptionTagId'; ArgumentCount: 2; ResultSize: 1), (Name:
    'GetWasmExceptionValues'; ArgumentCount: 1; ResultSize: 1), (Name: 'GetWasmRecoveredTrapCount'; ArgumentCount:
    0; ResultSize: 1), (Name: 'HasUnoptimizedWasmToJSWrapper'; ArgumentCount: 1; ResultSize: 1), (Name:
    'IsAsmWasmCode'; ArgumentCount: 1; ResultSize: 1), (Name: 'IsLiftoffFunction'; ArgumentCount: 1; ResultSize: 1),
    (Name: 'IsTurboFanFunction'; ArgumentCount: 1; ResultSize: 1), (Name: 'IsUncompiledWasmFunction'; ArgumentCount:
    1; ResultSize: 1), (Name: 'IsWasmCode'; ArgumentCount: 1; ResultSize: 1), (Name: 'IsWasmDebugFunction';
    ArgumentCount: 1; ResultSize: 1), (Name: 'IsWasmPartialOOBWriteNoop'; ArgumentCount: 0; ResultSize: 1), (Name:
    'IsWasmTrapHandlerEnabled'; ArgumentCount: 0; ResultSize: 1), (Name: 'SetWasmCompileControls'; ArgumentCount: 2;
    ResultSize: 1), (Name: 'SetWasmInstantiateControls'; ArgumentCount: 0; ResultSize: 1), (Name: 'WasmArray';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WasmCompiledExportWrappersCount'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'WasmDeoptsExecutedCount'; ArgumentCount: 0; ResultSize: 1), (Name: 'WasmDeoptsExecutedForFunction';
    ArgumentCount: 1; ResultSize: 1), (Name: 'WasmEnterDebugging'; ArgumentCount: 0; ResultSize: 1), (Name:
    'WasmGetNumberOfInstances'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmLeaveDebugging'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'WasmNumCodeSpaces'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmStruct';
    ArgumentCount: 0; ResultSize: 1), (Name: 'WasmSwitchToTheCentralStackCount'; ArgumentCount: 0; ResultSize: 1),
    (Name: 'WasmTierUpFunction'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmTraceEnter'; ArgumentCount: 0;
    ResultSize: 1), (Name: 'WasmTraceExit'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmTraceMemory';
    ArgumentCount: 1; ResultSize: 1), (Name: 'WasmTriggerCodeGC'; ArgumentCount: 0; ResultSize: 1), (Name:
    'WasmTraceGlobal'; ArgumentCount: 1; ResultSize: 1), (Name: 'WasmTriggerTierUpForTesting'; ArgumentCount: 1;
    ResultSize: 1), (Name: 'WasmTraceBeginExecution'; ArgumentCount: 0; ResultSize: 1), (Name:
    'WasmTraceEndExecution'; ArgumentCount: 0; ResultSize: 1), (Name:
    'JSFinalizationRegistryRegisterWeakCellWithUnregisterToken'; ArgumentCount: 2; ResultSize: 1), (Name:
    'JSWeakRefAddToKeptObjects'; ArgumentCount: 1; ResultSize: 1), (Name: 'DebugBreakOnBytecode'; ArgumentCount: 1;
    ResultSize: 2), (Name: 'LoadLookupSlotForCall'; ArgumentCount: 1; ResultSize: 2), (Name:
    'ElementsTransitionAndStoreIC_Miss'; ArgumentCount: 6; ResultSize: 1), (Name: 'KeyedLoadIC_Miss'; ArgumentCount:
    4; ResultSize: 1), (Name: 'KeyedStoreIC_Miss'; ArgumentCount: 5; ResultSize: 1), (Name: 'DefineKeyedOwnIC_Miss';
    ArgumentCount: 5; ResultSize: 1), (Name: 'StoreInArrayLiteralIC_Miss'; ArgumentCount: 5; ResultSize: 1), (Name:
    'DefineNamedOwnIC_Slow'; ArgumentCount: 3; ResultSize: 1), (Name: 'KeyedStoreIC_Slow'; ArgumentCount: 3;
    ResultSize: 1), (Name: 'DefineKeyedOwnIC_Slow'; ArgumentCount: 3; ResultSize: 1), (Name:
    'LoadElementWithInterceptor'; ArgumentCount: 2; ResultSize: 1), (Name: 'LoadGlobalIC_Miss'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'LoadGlobalIC_Slow'; ArgumentCount: 3; ResultSize: 1), (Name: 'LoadIC_Miss';
    ArgumentCount: 4; ResultSize: 1), (Name: 'LoadIC_Miss_FromBaseline'; ArgumentCount: 4; ResultSize: 1), (Name:
    'PatchLoadICUninitializedBaseline'; ArgumentCount: 4; ResultSize: 1), (Name: 'GetStringLengthAndUpdateFeedback';
    ArgumentCount: 3; ResultSize: 1), (Name: 'LoadNoFeedbackIC_Miss'; ArgumentCount: 4; ResultSize: 1), (Name:
    'LoadWithReceiverIC_Miss'; ArgumentCount: 5; ResultSize: 1), (Name: 'LoadWithReceiverNoFeedbackIC_Miss';
    ArgumentCount: 3; ResultSize: 1), (Name: 'LoadPropertyPastInterceptor'; ArgumentCount: 6; ResultSize: 1), (Name:
    'StoreCallbackProperty'; ArgumentCount: 5; ResultSize: 1), (Name: 'StoreGlobalIC_Miss'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'StoreGlobalICNoFeedback_Miss'; ArgumentCount: 2; ResultSize: 1), (Name:
    'StoreGlobalIC_Slow'; ArgumentCount: 5; ResultSize: 1), (Name: 'StoreIC_Miss'; ArgumentCount: 5; ResultSize: 1),
    (Name: 'DefineNamedOwnIC_Miss'; ArgumentCount: 5; ResultSize: 1), (Name: 'StoreInArrayLiteralIC_Slow';
    ArgumentCount: 5; ResultSize: 1), (Name: 'StorePropertyPastInterceptor'; ArgumentCount: 4; ResultSize: 1),
    (Name: 'CloneObjectIC_Slow'; ArgumentCount: 2; ResultSize: 1), (Name: 'CloneObjectIC_Miss'; ArgumentCount: 4;
    ResultSize: 1), (Name: 'KeyedHasIC_Miss'; ArgumentCount: 4; ResultSize: 1), (Name: 'HasElementWithInterceptor';
    ArgumentCount: 2; ResultSize: 1), (Name: 'ObjectAssignTryFastcase'; ArgumentCount: 2; ResultSize: 1), (Name:
    '_IncBlockCounter'; ArgumentCount: 2; ResultSize: 1), (Name: '_AsyncFunctionAwait'; ArgumentCount: 2;
    ResultSize: 1), (Name: '_AsyncFunctionEnter'; ArgumentCount: 2; ResultSize: 1), (Name: '_AsyncFunctionReject';
    ArgumentCount: 2; ResultSize: 1), (Name: '_AsyncFunctionResolve'; ArgumentCount: 2; ResultSize: 1), (Name:
    '_AsyncGeneratorAwait'; ArgumentCount: 2; ResultSize: 1), (Name: '_AsyncGeneratorReject'; ArgumentCount: 2;
    ResultSize: 1), (Name: '_AsyncGeneratorResolve'; ArgumentCount: 3; ResultSize: 1), (Name:
    '_AsyncGeneratorYieldWithAwait'; ArgumentCount: 2; ResultSize: 1), (Name: '_CreateJSGeneratorObject';
    ArgumentCount: 2; ResultSize: 1), (Name: '_GeneratorClose'; ArgumentCount: 1; ResultSize: 1), (Name:
    '_GeneratorGetResumeMode'; ArgumentCount: 1; ResultSize: 1), (Name: '_CreateAsyncFromSyncIterator';
    ArgumentCount: 1; ResultSize: 1), (Name: '_AddLhsIsStringConstantInternalize'; ArgumentCount: 4; ResultSize: 1),
    (Name: '_AddRhsIsStringConstantInternalize'; ArgumentCount: 4; ResultSize: 1), (Name: '_GetImportMetaObject';
    ArgumentCount: 0; ResultSize: 1), (Name: '_CopyDataProperties'; ArgumentCount: 2; ResultSize: 1), (Name:
    '_CopyDataPropertiesWithExcludedPropertiesOnStack'; ArgumentCount: -1; ResultSize: 1), (Name:
    '_CreateDataProperty'; ArgumentCount: 3; ResultSize: 1), (Name: '_CreateIterResultObject'; ArgumentCount: 2;
    ResultSize: 1), (Name: '_DeoptimizeNow'; ArgumentCount: 0; ResultSize: 1));
