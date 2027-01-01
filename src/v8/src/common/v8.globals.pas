{ v8.globals - kinds of variables, scopes and functions. After Chromium 150's v8/src/common/globals.h,
  v8/src/objects/function-kind.h, function-syntax-kind.h, include/v8-callbacks.h. Copyright 2012 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: only what is needed so far is there. }
unit v8.globals;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

const
  kNoSourcePosition = -1;
  kFunctionLiteralIdTopLevel = 0;
  { of a call, the receiver among them }
  kMaxArguments = (1 shl 16) - 10;
  { numbers with a sign that have 31 bits }
  kSmiMaxValue = (1 shl 30) - 1;
  kSmiMinValue = -1 shl 30;

type
  { whether several scripts may declare the same let, as in the console }
  TREPLMode = (kYes, kNo);
  { is a lookup for the function of a block, that sloppy mode also makes a var of? }
  TLookupHoistingMode = (kNormal, kLegacySloppy);
  { import source, import defer, and the usual one }
  TModuleImportPhase = (kSource, kDefer, kEvaluation);
  TCreateArgumentsType = (kMappedArguments, kUnmappedArguments, kRestParameter);

  { all up to MODULE_SCOPE are the outermost of a script }
  TScopeType = (SCRIPT_SCOPE, REPL_MODE_SCOPE, EVAL_SCOPE, MODULE_SCOPE, CLASS_SCOPE, FUNCTION_SCOPE, CATCH_SCOPE,
    BLOCK_SCOPE, WITH_SCOPE, SHADOW_REALM_SCOPE);

  { the order matters to the functions below }
  TVariableMode = (kLet, kConst, kUsing, kAwaitUsing, kVar,
    { made by the parser }
    kTemporary,
    { where it is will be known only when the script runs. The second would be global if no eval declares it, the third
      a certain variable }
    kDynamic, kDynamicGlobal, kDynamicLocal,
    kPrivateMethod, kPrivateSetterOnly, kPrivateGetterOnly, kPrivateGetterAndSetter);

  { what is special about a variable }
  TVariableKind = (NORMAL_VARIABLE, PARAMETER_VARIABLE, THIS_VARIABLE, SLOPPY_BLOCK_FUNCTION_VARIABLE,
    SLOPPY_FUNCTION_NAME_VARIABLE);

  { where it lives: a global property, an argument, a register, a context, by its name, or in a cell of a
    module }
  TVariableLocation = (UNALLOCATED, PARAMETER, LOCAL, CONTEXT, LOOKUP, MODULE, REPL_GLOBAL);

  { is there a time when it exists, but has no value yet? }
  TInitializationFlag = (kNeedsInitialization, kCreatedInitialized);
  TIsStaticFlag = (kNotStatic, kStatic);
  { one that never gets another value may be kept more simply }
  TMaybeAssignedFlag = (kNotAssigned, kMaybeAssigned);
  { must it be asked whether a variable has its first value yet? }
  THoleCheckMode = (kRequired, kElided);

  { what an exception that is thrown within try will come to, as far as is known }
  TCatchPrediction = (UNCAUGHT, CAUGHT, PROMISE, ASYNC_AWAIT, UNCAUGHT_ASYNC_AWAIT);

  { the order matters to the functions below }
  TFunctionKind = (kNormalFunction, kModule, kModuleWithTopLevelAwait, kBaseConstructor, kDefaultBaseConstructor,
    kDefaultDerivedConstructor, kDerivedConstructor, kGetterFunction, kStaticGetterFunction, kSetterFunction,
    kStaticSetterFunction, kArrowFunction, kAsyncArrowFunction, kAsyncFunction, kAsyncConciseMethod,
    kStaticAsyncConciseMethod, kAsyncConciseGeneratorMethod, kStaticAsyncConciseGeneratorMethod,
    kAsyncGeneratorFunction, kGeneratorFunction, kConciseGeneratorMethod, kStaticConciseGeneratorMethod,
    kConciseMethod, kStaticConciseMethod, kClassMembersInitializerFunction,
    kClassMembersInitializerFunctionPrecededByStatic, kClassStaticInitializerFunction,
    kClassStaticInitializerFunctionPrecededByMember, kInvalid);

  { how it stands in the text }
  TFunctionSyntaxKind = (kAnonymousExpression, kNamedExpression, kDeclaration, kAccessorOrMethod, kWrapped);

const
  { as V8 prints them, for the tests }
  kScopeTypeNames: array[TScopeType] of string = ('SCRIPT_SCOPE', 'REPL_MODE_SCOPE', 'EVAL_SCOPE', 'MODULE_SCOPE',
    'CLASS_SCOPE', 'FUNCTION_SCOPE', 'CATCH_SCOPE', 'BLOCK_SCOPE', 'WITH_SCOPE', 'SHADOW_REALM_SCOPE');
  kVariableModeNames: array[TVariableMode] of string = ('LET', 'CONST', 'USING', 'AWAIT_USING', 'VAR', 'TEMPORARY',
    'DYNAMIC', 'DYNAMIC_GLOBAL', 'DYNAMIC_LOCAL', 'PRIVATE_METHOD', 'PRIVATE_SETTER_ONLY', 'PRIVATE_GETTER_ONLY',
    'PRIVATE_GETTER_AND_SETTER');

function IsDynamicVariableMode(Mode: TVariableMode): Boolean; inline;
function IsDeclaredVariableMode(Mode: TVariableMode): Boolean; inline;
function IsLexicalVariableMode(Mode: TVariableMode): Boolean; inline;
function IsImmutableLexicalVariableMode(Mode: TVariableMode): Boolean; inline;
function IsPrivateMethodOrAccessorVariableMode(Mode: TVariableMode): Boolean; inline;

{ these ask for ranges, since the kinds are in that order for them }
function IsArrowFunction(Kind: TFunctionKind): Boolean; inline;
function IsModule(Kind: TFunctionKind): Boolean; inline;
function IsAsyncGeneratorFunction(Kind: TFunctionKind): Boolean; inline;
{ the asynchronous ones too }
function IsGeneratorFunction(Kind: TFunctionKind): Boolean; inline;
{ generators too }
function IsAsyncFunction(Kind: TFunctionKind): Boolean; inline;
function IsResumableFunction(Kind: TFunctionKind): Boolean; inline;
function IsConciseMethod(Kind: TFunctionKind): Boolean; inline;
function IsGetterFunction(Kind: TFunctionKind): Boolean; inline;
function IsSetterFunction(Kind: TFunctionKind): Boolean; inline;
function IsAccessorFunction(Kind: TFunctionKind): Boolean; inline;
function IsDefaultConstructor(Kind: TFunctionKind): Boolean; inline;
function IsBaseConstructor(Kind: TFunctionKind): Boolean; inline;
function IsDerivedConstructor(Kind: TFunctionKind): Boolean; inline;
function IsClassConstructor(Kind: TFunctionKind): Boolean; inline;
function IsClassInitializerFunction(Kind: TFunctionKind): Boolean; inline;
function IsClassStaticInitializerFunction(Kind: TFunctionKind): Boolean; inline;
function IsConstructable(Kind: TFunctionKind): Boolean; inline;
function IsStrictFunctionWithoutPrototype(Kind: TFunctionKind): Boolean; inline;
function IsStatic(Kind: TFunctionKind): Boolean; inline;
function BindsSuper(Kind: TFunctionKind): Boolean; inline;
{ without k. An asynchronous module is called AsyncModule }
function FunctionKindName(Kind: TFunctionKind): string;

implementation

type
  TKind = TFunctionKind;

function IsDynamicVariableMode(Mode: TVariableMode): Boolean;
begin
  Result := (Mode >= TVariableMode.kDynamic) and (Mode <= TVariableMode.kDynamicLocal);
end;

function IsDeclaredVariableMode(Mode: TVariableMode): Boolean;
begin
  Result := Mode <= TVariableMode.kVar;
end;

function IsLexicalVariableMode(Mode: TVariableMode): Boolean;
begin
  Result := Mode <= TVariableMode.kAwaitUsing;
end;

function IsImmutableLexicalVariableMode(Mode: TVariableMode): Boolean;
begin
  Result := (Mode >= TVariableMode.kConst) and (Mode <= TVariableMode.kAwaitUsing);
end;

function IsPrivateMethodOrAccessorVariableMode(Mode: TVariableMode): Boolean;
begin
  Result := Mode >= TVariableMode.kPrivateMethod;
end;

function IsArrowFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kArrowFunction) and (Kind <= TKind.kAsyncArrowFunction);
end;

function IsModule(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kModule) and (Kind <= TKind.kModuleWithTopLevelAwait);
end;

function IsAsyncGeneratorFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kAsyncConciseGeneratorMethod) and (Kind <= TKind.kAsyncGeneratorFunction);
end;

function IsGeneratorFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kAsyncConciseGeneratorMethod) and (Kind <= TKind.kStaticConciseGeneratorMethod);
end;

function IsAsyncFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kAsyncArrowFunction) and (Kind <= TKind.kAsyncGeneratorFunction);
end;

{ one that can stop in the middle and go on later }
function IsResumableFunction(Kind: TFunctionKind): Boolean;
begin
  Result := IsGeneratorFunction(Kind) or IsAsyncFunction(Kind) or IsModule(Kind);
end;

function IsConciseMethod(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kAsyncConciseMethod) and (Kind <= TKind.kStaticAsyncConciseGeneratorMethod) or
    (Kind >= TKind.kConciseGeneratorMethod) and (Kind <= TKind.kClassStaticInitializerFunctionPrecededByMember);
end;

function IsGetterFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kGetterFunction) and (Kind <= TKind.kStaticGetterFunction);
end;

function IsSetterFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kSetterFunction) and (Kind <= TKind.kStaticSetterFunction);
end;

function IsAccessorFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kGetterFunction) and (Kind <= TKind.kStaticSetterFunction);
end;

function IsDefaultConstructor(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kDefaultBaseConstructor) and (Kind <= TKind.kDefaultDerivedConstructor);
end;

function IsBaseConstructor(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kBaseConstructor) and (Kind <= TKind.kDefaultBaseConstructor);
end;

function IsDerivedConstructor(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kDefaultDerivedConstructor) and (Kind <= TKind.kDerivedConstructor);
end;

function IsClassConstructor(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kBaseConstructor) and (Kind <= TKind.kDerivedConstructor);
end;

function IsClassInitializerFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kClassMembersInitializerFunction) and
    (Kind <= TKind.kClassStaticInitializerFunctionPrecededByMember);
end;

function IsClassStaticInitializerFunction(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kClassStaticInitializerFunction) and
    (Kind <= TKind.kClassStaticInitializerFunctionPrecededByMember);
end;

{ those that new accepts }
function IsConstructable(Kind: TFunctionKind): Boolean;
begin
  Result := Kind <= TKind.kDerivedConstructor;
end;

{ no new, so there is no property prototype }
function IsStrictFunctionWithoutPrototype(Kind: TFunctionKind): Boolean;
begin
  Result := (Kind >= TKind.kGetterFunction) and (Kind <= TKind.kAsyncArrowFunction) or IsConciseMethod(Kind);
end;

function IsStatic(Kind: TFunctionKind): Boolean;
begin
  Result := Kind in [TKind.kStaticGetterFunction, TKind.kStaticSetterFunction, TKind.kStaticConciseMethod,
    TKind.kStaticConciseGeneratorMethod, TKind.kStaticAsyncConciseMethod, TKind.kStaticAsyncConciseGeneratorMethod,
    TKind.kClassStaticInitializerFunction, TKind.kClassStaticInitializerFunctionPrecededByMember];
end;

{ where super may stand }
function BindsSuper(Kind: TFunctionKind): Boolean;
begin
  Result := IsConciseMethod(Kind) or IsAccessorFunction(Kind) or IsClassConstructor(Kind);
end;

{ as V8 writes them in its own tests }
function FunctionKindName(Kind: TFunctionKind): string;
begin
  if Kind = TKind.kModuleWithTopLevelAwait then
    Exit('AsyncModule');
  Str(Kind, Result);
  { the k in front }
  Delete(Result, 1, 1);
end;

end.
